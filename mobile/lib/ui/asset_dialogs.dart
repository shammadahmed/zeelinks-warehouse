import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';

import 'icons.dart';

import '../data/api.dart';
import '../data/models.dart';
import 'common.dart';

class AssetActionResult {
  const AssetActionResult(this.asset, {this.deleted = false});
  final Asset asset;
  final bool deleted;
}

class AssetFormDialog extends StatefulWidget {
  const AssetFormDialog({
    required this.api,
    required this.categories,
    this.asset,
    super.key,
  });
  final WarehouseApi api;
  final List<String> categories;
  final Asset? asset;
  @override
  State<AssetFormDialog> createState() => _AssetFormDialogState();
}

class _AssetFormDialogState extends State<AssetFormDialog> {
  final form = GlobalKey<FormState>();
  final assetId = TextEditingController();
  final customCategory = TextEditingController();
  final idFocus = FocusNode();
  final customFocus = FocusNode();
  final picker = ImagePicker();
  String category = '', filename = '';
  Uint8List? photo;
  ApiError? error;
  Map<String, String> fields = {};
  bool busy = false, picking = false;
  bool get editing => widget.asset != null;
  @override
  void initState() {
    super.initState();
    assetId.text = widget.asset?.assetId ?? '';
    category = widget.asset?.category ?? '';
    recoverPhoto();
  }

  @override
  void dispose() {
    assetId.dispose();
    customCategory.dispose();
    idFocus.dispose();
    customFocus.dispose();
    super.dispose();
  }

  Future<void> recoverPhoto() async {
    try {
      final lost = await picker.retrieveLostData();
      if (lost.files?.isNotEmpty ?? false) {
        await choose(lost.files!.first);
      } else if (lost.exception != null && mounted) {
        setState(
          () => error = const ApiError(
            'The photograph could not be recovered. Please choose it again.',
          ),
        );
      }
    } catch (_) {
      /* Recovery is optional when no picker is pending. */
    }
  }

  Future<void> choose(XFile file) async {
    final extension = file.name.split('.').last.toLowerCase();
    if (!['jpg', 'jpeg', 'png', 'webp'].contains(extension)) {
      if (mounted) {
        setState(() {
          error = const ApiError(
            'Choose a JPG, PNG, or WebP photograph.',
            code: 'INVALID_PHOTO',
          );
          fields['photo'] = error!.message;
        });
      }
      return;
    }
    if (await file.length() > 8 * 1024 * 1024) {
      if (mounted) {
        setState(() {
          error = const ApiError(
            'Photograph must be 8 MB or smaller.',
            code: 'PHOTO_TOO_LARGE',
          );
          fields['photo'] = error!.message;
        });
      }
      return;
    }
    final bytes = await file.readAsBytes();
    if (mounted) {
      setState(() {
        photo = bytes;
        filename = file.name;
        fields.remove('photo');
        error = null;
      });
    }
  }

  Future<void> pick() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: Colors.white,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(WarehouseIcons.image),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
            ListTile(
              leading: const Icon(WarehouseIcons.camera),
              title: const Text('Take a photograph'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(WarehouseIcons.x),
              title: const Text('Cancel'),
              onTap: () => Navigator.pop(context),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;
    setState(() => picking = true);
    try {
      final file = await picker.pickImage(source: source);
      if (file != null) await choose(file);
    } catch (_) {
      if (mounted) {
        setState(
          () => error = const ApiError(
            'Could not open the camera or photo library. Check its permissions and try again.',
            code: 'PHOTO_PICKER_ERROR',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => picking = false);
    }
  }

  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    if (photo == null && !editing) {
      setState(() {
        error = const ApiError('Add a photograph before saving this asset.');
        fields['photo'] = error!.message;
      });
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      error = null;
      fields = {};
    });
    try {
      final result = await widget.api.saveAsset(
        id: widget.asset?.id,
        assetId: assetId.text,
        category: category == '__custom' ? customCategory.text : category,
        photo: photo,
        filename: filename.isEmpty ? 'asset.jpg' : filename,
      );
      if (mounted) Navigator.pop(context, result);
    } catch (failure) {
      if (mounted) {
        setState(() {
          error = displayError(failure);
          fields = error!.fields.map((key, value) => MapEntry(key, value));
          busy = false;
        });
        if (fields.containsKey('assetId')) {
          idFocus.requestFocus();
        } else if (fields.containsKey('category') && category == '__custom') {
          customFocus.requestFocus();
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final categories = {
      ...[
        'Equipment',
        'Electronics',
        'Furniture',
        'Tools',
        'Vehicles',
        'Other',
      ],
      ...widget.categories,
      if (editing) widget.asset!.category,
    }.toList()..sort();
    return DialogFrame(
      title: editing ? 'Edit asset' : 'Register an asset',
      subtitle: editing
          ? 'Update the details or replace the photograph.'
          : 'Enter the asset details and upload a photograph.',
      busy: busy || picking,
      actions: [
        OutlinedButton(
          onPressed: busy || picking ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: busy || picking ? null : save,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                editing ? WarehouseIcons.save : WarehouseIcons.plus,
                size: 17,
              ),
              const SizedBox(width: 7),
              Text(
                busy
                    ? 'Saving asset…'
                    : editing
                    ? 'Save changes'
                    : 'Save asset',
              ),
            ],
          ),
        ),
      ],
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Asset ID *',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 8),
              TextFormField(
                key: const Key('asset-id'),
                controller: assetId,
                focusNode: idFocus,
                enabled: !busy && !picking,
                maxLength: 80,
                decoration: InputDecoration(
                  hintText: 'e.g. WH-0042',
                  counterText: '',
                  errorText: fields['assetId'],
                ),
                onChanged: (_) => setState(() => fields.remove('assetId')),
                validator: (value) {
                  if (value == null ||
                      !RegExp(r'^[A-Za-z0-9][A-Za-z0-9 ._/\-]{0,79}$')
                          .hasMatch(value.trim())) {
                    return 'Start with a letter or number. Use letters, numbers, spaces, dots, dashes, slashes, or underscores.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 7),
              const Text(
                'The unique identification number on your asset.',
                style: TextStyle(fontSize: 11, color: muted, height: 1.6),
              ),
              const SizedBox(height: 18),
              const Text(
                'Category *',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                key: ValueKey('category-$category'),
                initialValue: category.isEmpty ? null : category,
                isExpanded: true,
                icon: const Icon(WarehouseIcons.chevronDown, size: 16),
                decoration: InputDecoration(
                  hintText: 'Select a category',
                  errorText: category != '__custom' ? fields['category'] : null,
                ),
                items: [
                  for (final value in categories)
                    DropdownMenuItem(
                      value: value,
                      child: Text(value, overflow: TextOverflow.ellipsis),
                    ),
                  const DropdownMenuItem(
                    value: '__custom',
                    child: Text('Add a new category…'),
                  ),
                ],
                onChanged: busy || picking
                    ? null
                    : (value) => setState(() {
                        category = value ?? '';
                        fields.remove('category');
                      }),
                validator: (value) => value == null || value.isEmpty
                    ? 'Choose a category.'
                    : null,
              ),
              if (category == '__custom') ...[
                const SizedBox(height: 18),
                const Text('New category *'),
                const SizedBox(height: 8),
                TextFormField(
                  key: const Key('custom-category'),
                  controller: customCategory,
                  focusNode: customFocus,
                  enabled: !busy && !picking,
                  maxLength: 60,
                  decoration: InputDecoration(
                    hintText: 'e.g. Safety equipment',
                    counterText: '',
                    errorText: fields['category'],
                  ),
                  onChanged: (_) => setState(() => fields.remove('category')),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Enter a category.'
                      : null,
                ),
              ],
              const SizedBox(height: 22),
              Text(
                'Asset photograph${editing ? '' : ' *'}',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 9),
              InkWell(
                onTap: busy || picking ? null : pick,
                child: Semantics(
                  button: true,
                  label: 'Upload asset photograph',
                  child: Container(
                    height: 195,
                    decoration: BoxDecoration(
                      color: const Color(0xfff8fafc),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                        color: fields.containsKey('photo')
                            ? danger
                            : const Color(0xffb7c4d2),
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: photo == null && !editing
                        ? const Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                WarehouseIcons.upload,
                                size: 25,
                                color: primary,
                              ),
                              SizedBox(height: 13),
                              Text(
                                'Tap to upload a photograph',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              SizedBox(height: 8),
                              Text(
                                'JPG, PNG or WebP · up to 8 MB',
                                style: TextStyle(fontSize: 12, color: muted),
                              ),
                              SizedBox(height: 8),
                              Text(
                                'Choose from your phone or take a photo.',
                                style: TextStyle(fontSize: 11, color: muted),
                              ),
                            ],
                          )
                        : Stack(
                            fit: StackFit.expand,
                            children: [
                              if (photo != null)
                                Image.memory(
                                  photo!,
                                  fit: BoxFit.contain,
                                  errorBuilder: (_, _, _) => const Center(
                                    child: Text(
                                      'Photograph preview unavailable',
                                    ),
                                  ),
                                )
                              else
                                AssetPhoto(
                                  api: widget.api,
                                  path: widget.asset!.photoUrl,
                                  fit: BoxFit.contain,
                                ),
                              Align(
                                alignment: Alignment.bottomCenter,
                                child: Container(
                                  margin: const EdgeInsets.only(bottom: 12),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 7,
                                  ),
                                  color: Colors.white,
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        WarehouseIcons.imagePlus,
                                        size: 17,
                                        color: primary,
                                      ),
                                      SizedBox(width: 6),
                                      Text(
                                        'Change photograph',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: primary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
              ),
              if (fields['photo'] != null)
                Padding(
                  padding: const EdgeInsets.only(top: 7),
                  child: Text(
                    fields['photo']!,
                    style: const TextStyle(fontSize: 12, color: danger),
                  ),
                ),
              if (photo != null)
                Row(
                  children: [
                    const Icon(
                      WarehouseIcons.checkCircle,
                      size: 16,
                      color: Color(0xff526d51),
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        filename,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                    Text(
                      '${(photo!.length / 1024 / 1024).toStringAsFixed(2)} MB',
                      style: const TextStyle(fontSize: 11, color: muted),
                    ),
                    IconButton(
                      tooltip: 'Remove photograph',
                      onPressed: busy
                          ? null
                          : () => setState(() => photo = null),
                      icon: const Icon(WarehouseIcons.x, size: 16),
                    ),
                  ],
                ),
              if (editing && photo == null)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    'Keep the current photograph, or upload a new image to replace it.',
                    style: TextStyle(fontSize: 11, color: muted),
                  ),
                ),
              Container(
                margin: const EdgeInsets.symmetric(vertical: 20),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xfff3f6fa),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      WarehouseIcons.clock,
                      size: 18,
                      color: Color(0xff63778f),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            editing
                                ? 'Original registration date'
                                : 'Date and time are recorded automatically',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: Color(0xff415670),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            editing
                                ? '${dateText(widget.asset!.createdAt)} at ${timeText(widget.asset!.createdAt)}. Editing keeps this timestamp.'
                                : 'The server timestamps your record when you save it.',
                            style: const TextStyle(
                              fontSize: 11,
                              color: muted,
                              height: 1.7,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              ErrorNotice(error),
            ],
          ),
        ),
      ),
    );
  }
}

class AssetDetailDialog extends StatefulWidget {
  const AssetDetailDialog({
    required this.api,
    required this.id,
    required this.categories,
    this.onChanged,
    super.key,
  });
  final WarehouseApi api;
  final int id;
  final List<String> categories;
  final void Function(Asset asset, bool deleted)? onChanged;
  @override
  State<AssetDetailDialog> createState() => _AssetDetailDialogState();
}

class _AssetDetailDialogState extends State<AssetDetailDialog> {
  Asset? asset;
  ApiError? error;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      error = null;
      asset = null;
    });
    try {
      final result = await widget.api.getAsset(widget.id);
      if (mounted) setState(() => asset = result);
    } catch (failure) {
      if (mounted) setState(() => error = displayError(failure));
    }
  }

  Future<void> edit() async {
    final updated = await showDialog<Asset>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AssetFormDialog(
        api: widget.api,
        asset: asset,
        categories: widget.categories,
      ),
    );
    if (updated != null && mounted) {
      widget.api.clearPhotoCache();
      setState(() => asset = updated);
      widget.onChanged?.call(updated, false);
    }
  }

  Future<void> delete() async {
    final removed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => DeleteAssetDialog(api: widget.api, asset: asset!),
    );
    if (removed == true && mounted) {
      widget.api.clearPhotoCache();
      widget.onChanged?.call(asset!, true);
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) => DialogFrame(
    title: asset?.assetId ?? 'Asset details',
    subtitle: 'Registration details and photograph.',
    actions: asset == null
        ? null
        : [
            OutlinedButton(
              onPressed: delete,
              style: OutlinedButton.styleFrom(foregroundColor: danger),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(WarehouseIcons.trash2, size: 16),
                  SizedBox(width: 6),
                  Text('Delete'),
                ],
              ),
            ),
            OutlinedButton(
              onPressed: edit,
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(WarehouseIcons.pencil, size: 16),
                  SizedBox(width: 6),
                  Text('Edit'),
                ],
              ),
            ),
            OutlinedButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => Dialog.fullscreen(
                  backgroundColor: Colors.black,
                  child: SafeArea(
                    child: Column(
                      children: [
                        Align(
                          alignment: Alignment.centerRight,
                          child: IconButton(
                            tooltip: 'Close photograph',
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(
                              WarehouseIcons.x,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        Expanded(
                          child: InteractiveViewer(
                            child: AssetPhoto(
                              api: widget.api,
                              path: asset!.photoUrl,
                              fit: BoxFit.contain,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              child: const Text('Open photograph'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Done'),
            ),
          ],
    child: error != null
        ? Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                ErrorNotice(error),
                OutlinedButton(onPressed: load, child: const Text('Try again')),
              ],
            ),
          )
        : asset == null
        ? const Busy(label: 'Loading asset…')
        : Column(
            children: [
              SizedBox(
                height: 240,
                child: AssetPhoto(
                  api: widget.api,
                  path: asset!.photoUrl,
                  fit: BoxFit.contain,
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: CategoryBadge(asset!.category),
                          ),
                        ),
                        const Icon(
                          WarehouseIcons.checkCircle,
                          size: 15,
                          color: Color(0xff567750),
                        ),
                        const SizedBox(width: 5),
                        const Text(
                          'Recorded',
                          style: TextStyle(
                            fontSize: 12,
                            color: Color(0xff567750),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    for (final values in [
                      [
                        'Asset identification',
                        asset!.assetId,
                        'Category',
                        asset!.category,
                      ],
                      [
                        'Date registered',
                        dateText(asset!.createdAt),
                        'Time registered',
                        timeText(asset!.createdAt),
                      ],
                      [
                        'Entry source',
                        asset!.source == 'automated'
                            ? 'Automated system'
                            : 'Manual entry',
                        'Record number',
                        '#${asset!.id.toString().padLeft(4, '0')}',
                      ],
                    ])
                      Padding(
                        padding: const EdgeInsets.only(bottom: 20),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: recordValue(values[0], values[1])),
                            const SizedBox(width: 14),
                            Expanded(child: recordValue(values[2], values[3])),
                          ],
                        ),
                      ),
                    const Divider(height: 1),
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Times shown in ${DateTime.now().timeZoneName}.\nServer timestamp: ${asset!.createdAt.toUtc().toIso8601String()}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: muted,
                          height: 1.8,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
  );
  Widget recordValue(String label, String value) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: const TextStyle(fontSize: 12, color: muted)),
      const SizedBox(height: 7),
      Text(value, style: const TextStyle(fontSize: 13)),
    ],
  );
}

class DeleteAssetDialog extends StatefulWidget {
  const DeleteAssetDialog({required this.api, required this.asset, super.key});
  final WarehouseApi api;
  final Asset asset;
  @override
  State<DeleteAssetDialog> createState() => _DeleteAssetDialogState();
}

class _DeleteAssetDialogState extends State<DeleteAssetDialog> {
  bool busy = false;
  ApiError? error;
  Future<void> remove() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.api.deleteAsset(widget.asset.id);
      if (mounted) Navigator.pop(context, true);
    } catch (failure) {
      if (mounted) {
        setState(() {
          busy = false;
          error = displayError(failure);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => DialogFrame(
    title: 'Delete asset?',
    busy: busy,
    actions: [
      OutlinedButton(
        autofocus: true,
        onPressed: busy ? null : () => Navigator.pop(context, false),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: busy ? null : remove,
        style: FilledButton.styleFrom(backgroundColor: danger),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(WarehouseIcons.trash2, size: 17),
            const SizedBox(width: 7),
            Text(busy ? 'Deleting…' : 'Delete asset'),
          ],
        ),
      ),
    ],
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(
              children: [
                const TextSpan(text: 'Delete '),
                TextSpan(
                  text: widget.asset.assetId,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const TextSpan(text: ' from the warehouse?'),
              ],
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'This permanently removes the record and its photograph. This action cannot be undone.',
            style: TextStyle(fontSize: 13, color: muted, height: 1.7),
          ),
          const SizedBox(height: 16),
          ErrorNotice(error),
        ],
      ),
    ),
  );
}
