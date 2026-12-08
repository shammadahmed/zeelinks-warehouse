import 'dart:typed_data';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import 'icons.dart';

import '../data/api.dart';

const primary = Color(0xff174b85);
const background = Color(0xfff5f6f8);
const ink = Color(0xff242b33);
const muted = Color(0xff657180);
const line = Color(0xffdfe4e9);
const danger = Color(0xffb6382b);

String dateText(DateTime value) =>
    DateFormat('dd MMM yyyy').format(value.toLocal());
String timeText(DateTime value) => DateFormat.jm().format(value.toLocal());
ApiError displayError(Object error) => error is ApiError
    ? error
    : const ApiError(
        'Something went wrong. Please try again.',
        code: 'CLIENT_ERROR',
      );

ThemeData warehouseTheme() => ThemeData(
  useMaterial3: true,
  fontFamily: 'DM Sans',
  colorScheme: ColorScheme.fromSeed(
    seedColor: primary,
    primary: primary,
    surface: Colors.white,
  ),
  scaffoldBackgroundColor: background,
  textTheme: const TextTheme(
    bodyMedium: TextStyle(fontSize: 14, color: ink),
    bodySmall: TextStyle(fontSize: 11, color: muted),
  ),
  dividerColor: line,
  inputDecorationTheme: InputDecorationTheme(
    isDense: true,
    contentPadding: const EdgeInsets.all(12),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(4),
      borderSide: const BorderSide(color: line),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(4),
      borderSide: const BorderSide(color: line),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(4),
      borderSide: const BorderSide(color: primary, width: 2),
    ),
    errorMaxLines: 3,
  ),
  filledButtonTheme: FilledButtonThemeData(
    style: FilledButton.styleFrom(
      backgroundColor: primary,
      foregroundColor: Colors.white,
      textStyle: const TextStyle(
        fontFamily: 'DM Sans',
        fontSize: 13,
        fontWeight: FontWeight.w500,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      minimumSize: const Size(0, 38),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    ),
  ),
  outlinedButtonTheme: OutlinedButtonThemeData(
    style: OutlinedButton.styleFrom(
      foregroundColor: const Color(0xff364352),
      side: const BorderSide(color: line),
      textStyle: const TextStyle(
        fontFamily: 'DM Sans',
        fontSize: 13,
        fontWeight: FontWeight.w500,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      minimumSize: const Size(0, 38),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    ),
  ),
  snackBarTheme: SnackBarThemeData(
    backgroundColor: const Color(0xfff5faf3),
    contentTextStyle: const TextStyle(
      fontFamily: 'DM Sans',
      color: Color(0xff496741),
    ),
    behavior: SnackBarBehavior.floating,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(4),
      side: const BorderSide(color: Color(0xffcbdac8)),
    ),
  ),
);

class Brand extends StatelessWidget {
  const Brand({this.compact = false, super.key});
  final bool compact;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Image.asset(
        'assets/logo.png',
        width: compact ? 36 : 44,
        height: compact ? 36 : 44,
        fit: BoxFit.contain,
        semanticLabel: 'Zee Links',
      ),
      const SizedBox(width: 9),
      Flexible(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Zee links',
              style: TextStyle(
                fontSize: compact ? 18 : 20,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 2),
            const Text(
              'Warehouse',
              style: TextStyle(fontSize: 11, color: muted),
            ),
          ],
        ),
      ),
    ],
  );
}

class ErrorNotice extends StatelessWidget {
  const ErrorNotice(this.error, {super.key});
  final ApiError? error;
  @override
  Widget build(BuildContext context) {
    if (error == null) return const SizedBox.shrink();
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        margin: const EdgeInsets.only(bottom: 16),
        decoration: BoxDecoration(
          color: const Color(0xfffff4f2),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: const Color(0xffeccbc6)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              error!.message,
              style: const TextStyle(
                color: Color(0xffa44336),
                fontSize: 13,
                height: 1.6,
              ),
            ),
            if (error!.requestId != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Request reference: ${error!.requestId}',
                  style: const TextStyle(
                    fontSize: 10,
                    color: Color(0xffa44336),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class Busy extends StatelessWidget {
  const Busy({this.label = 'Loading assets', super.key});
  final String label;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 48),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        const SizedBox(width: 12),
        Text(label, style: const TextStyle(color: muted, fontSize: 13)),
      ],
    ),
  );
}

class CategoryBadge extends StatelessWidget {
  const CategoryBadge(this.category, {this.onPhoto = false, super.key});
  final String category;
  final bool onPhoto;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
    decoration: BoxDecoration(
      color: onPhoto ? Colors.white : const Color(0xffedf3fa),
      borderRadius: BorderRadius.circular(3),
    ),
    child: Text(
      category,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: onPhoto ? 10 : 12,
        color: const Color(0xff46617f),
      ),
    ),
  );
}

class AssetPhoto extends StatefulWidget {
  const AssetPhoto({
    required this.api,
    required this.path,
    this.fit = BoxFit.cover,
    super.key,
  });
  final WarehouseApi api;
  final String path;
  final BoxFit fit;
  @override
  State<AssetPhoto> createState() => _AssetPhotoState();
}

class _AssetPhotoState extends State<AssetPhoto> {
  late Future<Uint8List> photo;
  @override
  void initState() {
    super.initState();
    photo = widget.api.loadPhoto(widget.path);
  }

  @override
  void didUpdateWidget(AssetPhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path || oldWidget.api != widget.api) {
      photo = widget.api.loadPhoto(widget.path);
    }
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xfff0f2f4),
    child: FutureBuilder<Uint8List>(
      future: photo,
      builder: (context, snapshot) {
        if (snapshot.hasData) {
          return Image.memory(
            snapshot.data!,
            fit: widget.fit,
            width: double.infinity,
            height: double.infinity,
            errorBuilder: (_, _, _) => const Center(
              child: Text(
                'Photograph unavailable',
                style: TextStyle(fontSize: 11, color: muted),
              ),
            ),
          );
        }
        if (snapshot.hasError) {
          return Center(
            child: IconButton(
              tooltip: 'Retry photograph',
              icon: const Icon(
                WarehouseIcons.refreshCw,
                size: 20,
                color: muted,
              ),
              onPressed: () => setState(() {
                widget.api.clearPhotoCache();
                photo = widget.api.loadPhoto(widget.path);
              }),
            ),
          );
        }
        return const Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        );
      },
    ),
  );
}

class DialogFrame extends StatelessWidget {
  const DialogFrame({
    required this.title,
    required this.child,
    this.subtitle,
    this.busy = false,
    this.actions,
    super.key,
  });
  final String title;
  final String? subtitle;
  final Widget child;
  final bool busy;
  final List<Widget>? actions;
  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: Dialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      insetPadding: const EdgeInsets.all(14),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 600,
          maxHeight: math.max(
            180.0,
            MediaQuery.sizeOf(context).height -
                MediaQuery.viewInsetsOf(context).bottom -
                48,
          ),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'WAREHOUSE',
                            style: TextStyle(fontSize: 11, color: muted),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            title,
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (subtitle != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text(
                                subtitle!,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: muted,
                                  height: 1.6,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close dialog',
                      icon: const Icon(WarehouseIcons.x, size: 20),
                      onPressed: busy
                          ? null
                          : () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              child,
              if (actions != null) ...[
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 16,
                  ),
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 10,
                    runSpacing: 10,
                    children: actions!,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}
