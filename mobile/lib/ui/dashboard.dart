import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'icons.dart';

import '../data/api.dart';
import '../data/models.dart';
import 'common.dart';
import 'asset_dialogs.dart';

class Dashboard extends StatefulWidget {
  const Dashboard({required this.api, super.key});
  final WarehouseApi api;
  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> {
  final search = TextEditingController();
  final scroll = ScrollController();
  Timer? debounce;
  String query = '', category = '', sort = 'newest';
  int page = 1, _request = 0;
  bool grid = true, loading = true, loggingOut = false;
  AssetPage? data;
  ApiError? error, logoutError;
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    debounce?.cancel();
    search.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<void> load() async {
    final request = ++_request;
    if (mounted) {
      setState(() {
        loading = true;
        error = null;
      });
    }
    try {
      final result = await widget.api.listAssets(
        query: query,
        category: category,
        sort: sort,
        page: page,
      );
      if (!mounted || request != _request) return;
      if (result.total > 0 && result.totalPages < page) {
        page = result.totalPages;
        await load();
        return;
      }
      setState(() {
        data = result;
        loading = false;
      });
    } catch (failure) {
      if (mounted && request == _request) {
        setState(() {
          error = displayError(failure);
          loading = false;
        });
      }
    }
  }

  void reset() {
    debounce?.cancel();
    search.clear();
    query = category = '';
    page = 1;
  }

  Future<void> logout() async {
    setState(() {
      loggingOut = true;
      logoutError = null;
    });
    try {
      await widget.api.logout();
    } catch (failure) {
      if (mounted) setState(() => logoutError = displayError(failure));
    } finally {
      if (mounted) setState(() => loggingOut = false);
    }
  }

  void notify(String message) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(
              WarehouseIcons.checkCircle,
              size: 18,
              color: Color(0xff496741),
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(message)),
          ],
        ),
        duration: const Duration(seconds: 5),
        showCloseIcon: true,
      ),
    );
  }

  Future<void> add() async {
    final result = await showDialog<Asset>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AssetFormDialog(
        api: widget.api,
        categories: data?.categories.map((c) => c.category).toList() ?? [],
      ),
    );
    if (result != null && mounted) {
      reset();
      sort = 'newest';
      notify('${result.assetId} has been registered.');
      await load();
    }
  }

  Future<void> details(Asset asset) async {
    await showDialog<void>(
      context: context,
      builder: (_) => AssetDetailDialog(
        api: widget.api,
        id: asset.id,
        categories: data?.categories.map((c) => c.category).toList() ?? [],
        onChanged: (updated, deleted) {
          if (!mounted) return;
          reset();
          notify(
            '${updated.assetId} has been ${deleted ? 'deleted' : 'updated'}.',
          );
          load();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return Scaffold(
      floatingActionButton: FloatingActionButton(
        key: const Key('add-asset-fab'),
        tooltip: 'Add asset',
        backgroundColor: primary,
        foregroundColor: Colors.white,
        elevation: 0,
        shape: const CircleBorder(),
        onPressed: loggingOut ? null : add,
        child: const Icon(WarehouseIcons.plus, size: 26),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: load,
          child: SingleChildScrollView(
            controller: scroll,
            physics: const AlwaysScrollableScrollPhysics(),
            child: Column(
              children: [
                Container(
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(
                      top: BorderSide(color: primary, width: 4),
                      bottom: BorderSide(color: line),
                    ),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1200),
                    child: Row(
                      children: [
                        const Expanded(child: Brand(compact: true)),
                        PopupMenuButton<String>(
                          tooltip: 'Account menu',
                          enabled: !loggingOut,
                          icon: const Icon(
                            WarehouseIcons.moreVertical,
                            color: muted,
                          ),
                          onSelected: (_) => logout(),
                          itemBuilder: (_) => [
                            PopupMenuItem<String>(
                              value: 'sign-out',
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(WarehouseIcons.logOut, size: 18),
                                  const SizedBox(width: 12),
                                  const Text('Sign out'),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1200),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                    child: Column(
                      children: [
                        ErrorNotice(logoutError),
                        summary(),
                        const SizedBox(height: 16),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            border: Border.all(color: line),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              LayoutBuilder(
                                builder: (context, constraints) => Wrap(
                                  alignment: WrapAlignment.spaceBetween,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 12,
                                  runSpacing: 8,
                                  children: [
                                    ConstrainedBox(
                                      constraints: BoxConstraints(
                                        maxWidth: constraints.maxWidth,
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Flexible(
                                            child: Text(
                                              'All assets',
                                              style: TextStyle(
                                                fontSize: 17,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 9),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 7,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color: const Color(0xffedf1f5),
                                              borderRadius:
                                                  BorderRadius.circular(3),
                                            ),
                                            child: Text(
                                              '${data?.total ?? '—'}',
                                              style: const TextStyle(
                                                fontSize: 12,
                                                color: muted,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Container(
                                      decoration: BoxDecoration(
                                        border: Border.all(color: line),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          viewButton(
                                            WarehouseIcons.layoutGrid,
                                            'Grid view',
                                            true,
                                          ),
                                          viewButton(
                                            WarehouseIcons.list,
                                            'List view',
                                            false,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 14),
                              TextField(
                                controller: search,
                                maxLength: 80,
                                key: const Key('asset-search'),
                                style: const TextStyle(fontSize: 13),
                                decoration: InputDecoration(
                                  hintText: 'Search by Asset ID…',
                                  counterText: '',
                                  prefixIcon: const Icon(
                                    WarehouseIcons.search,
                                    size: 18,
                                    color: muted,
                                  ),
                                  suffixIcon: search.text.isEmpty
                                      ? null
                                      : IconButton(
                                          tooltip: 'Clear search',
                                          icon: const Icon(
                                            WarehouseIcons.x,
                                            size: 15,
                                          ),
                                          onPressed: () {
                                            debounce?.cancel();
                                            search.clear();
                                            query = '';
                                            page = 1;
                                            load();
                                          },
                                        ),
                                ),
                                onChanged: (value) {
                                  setState(() {});
                                  debounce?.cancel();
                                  debounce = Timer(
                                    const Duration(milliseconds: 250),
                                    () {
                                      query = value.trim();
                                      page = 1;
                                      load();
                                    },
                                  );
                                },
                              ),
                              const SizedBox(height: 10),
                              LayoutBuilder(
                                builder: (context, constraints) {
                                  final textScale =
                                      MediaQuery.textScalerOf(context)
                                          .scale(12) /
                                      12;
                                  final filterWidth =
                                      constraints.maxWidth < 290 * textScale
                                      ? constraints.maxWidth
                                      : (constraints.maxWidth - 10) / 2;
                                  return Wrap(
                                    spacing: 10,
                                    runSpacing: 10,
                                    children: [
                                      SizedBox(
                                        width: filterWidth,
                                        child: DropdownButtonFormField<String>(
                                          initialValue: category,
                                          key: ValueKey('filter-$category'),
                                          isExpanded: true,
                                          style: const TextStyle(
                                            fontFamily: 'DM Sans',
                                            fontSize: 12,
                                            color: ink,
                                          ),
                                          icon: const Icon(
                                            WarehouseIcons.chevronDown,
                                            size: 15,
                                          ),
                                          items: [
                                            const DropdownMenuItem(
                                              value: '',
                                              child: Text('All categories'),
                                            ),
                                            if (category.isNotEmpty &&
                                                !(data?.categories.any(
                                                      (item) =>
                                                          item.category ==
                                                          category,
                                                    ) ??
                                                    false))
                                              DropdownMenuItem(
                                                value: category,
                                                child: Text('$category (0)'),
                                              ),
                                            for (final item
                                                in data?.categories ??
                                                    <CategoryCount>[])
                                              DropdownMenuItem(
                                                value: item.category,
                                                child: Text(
                                                  '${item.category} (${item.count})',
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              ),
                                          ],
                                          onChanged: (value) {
                                            category = value ?? '';
                                            page = 1;
                                            load();
                                          },
                                        ),
                                      ),
                                      SizedBox(
                                        width: filterWidth,
                                        child: DropdownButtonFormField<String>(
                                          initialValue: sort,
                                          key: ValueKey('sort-$sort'),
                                          isExpanded: true,
                                          style: const TextStyle(
                                            fontFamily: 'DM Sans',
                                            fontSize: 12,
                                            color: ink,
                                          ),
                                          icon: const Icon(
                                            WarehouseIcons.chevronDown,
                                            size: 15,
                                          ),
                                          items: const [
                                            DropdownMenuItem(
                                              value: 'newest',
                                              child: Text('Newest first'),
                                            ),
                                            DropdownMenuItem(
                                              value: 'oldest',
                                              child: Text('Oldest first'),
                                            ),
                                          ],
                                          onChanged: (value) {
                                            sort = value ?? 'newest';
                                            page = 1;
                                            load();
                                          },
                                        ),
                                      ),
                                    ],
                                  );
                                },
                              ),
                              if (query.isNotEmpty || category.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 12),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          'Results ${query.isNotEmpty ? 'for “$query”' : ''} ${category.isNotEmpty ? 'in $category' : ''}',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: muted,
                                          ),
                                        ),
                                      ),
                                      TextButton(
                                        onPressed: () {
                                          reset();
                                          load();
                                        },
                                        child: const Text(
                                          'Clear filters',
                                          style: TextStyle(fontSize: 12),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              const SizedBox(height: 20),
                              if (error != null) ...[
                                const Text(
                                  'We couldn’t reach the register',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontSize: 20),
                                ),
                                const SizedBox(height: 12),
                                ErrorNotice(error),
                                Center(
                                  child: OutlinedButton(
                                    onPressed: load,
                                    child: const Text('Try again'),
                                  ),
                                ),
                              ] else if (loading)
                                const Busy()
                              else if (data!.items.isEmpty)
                                emptyState()
                              else if (grid)
                                assetGrid(width)
                              else
                                assetTable(),
                              if (data != null &&
                                  !loading &&
                                  error == null &&
                                  data!.total > 0) ...[
                                const SizedBox(height: 22),
                                const Divider(height: 1),
                                const SizedBox(height: 18),
                                Wrap(
                                  alignment: WrapAlignment.spaceBetween,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 12,
                                  runSpacing: 12,
                                  children: [
                                    Text(
                                      'Showing ${(page - 1) * data!.limit + 1}–${(page * data!.limit).clamp(0, data!.total)} of ${data!.total} assets',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: muted,
                                      ),
                                    ),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IconButton(
                                          tooltip: 'Previous page',
                                          icon: const Icon(
                                            WarehouseIcons.arrowLeft,
                                            size: 16,
                                          ),
                                          onPressed: page <= 1
                                              ? null
                                              : () {
                                                  page--;
                                                  load();
                                                },
                                        ),
                                        Text(
                                          'Page $page of ${data!.totalPages}',
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: muted,
                                          ),
                                        ),
                                        IconButton(
                                          tooltip: 'Next page',
                                          icon: const Icon(
                                            WarehouseIcons.arrowRight,
                                            size: 16,
                                          ),
                                          onPressed: page >= data!.totalPages
                                              ? null
                                              : () {
                                                  page++;
                                                  load();
                                                },
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),
                        const Text(
                          'Zee Links · Asset Management',
                          style: TextStyle(fontSize: 12, color: muted),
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
    );
  }

  Widget summary() {
    final stats = [
      ('Total assets', data?.totalAssets),
      ('Categories', data?.totalCategories),
      ('Today', data?.addedToday),
    ];
    const labelStyle = TextStyle(
      fontFamily: 'DM Sans',
      fontSize: 11,
      color: muted,
    );
    final scaler = MediaQuery.textScalerOf(context);
    final labelWidths = stats.map((stat) {
      final painter = TextPainter(
        text: TextSpan(text: stat.$1, style: labelStyle),
        textDirection: Directionality.of(context),
        textScaler: scaler,
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    });
    final minimumWidth = labelWidths.reduce((a, b) => a > b ? a : b) + 24;
    Widget value(int? count, {bool compact = false}) => Text(
      '${count ?? '—'}',
      style: TextStyle(
        fontSize: compact ? 18 : 22,
        fontWeight: FontWeight.w600,
        color: ink,
      ),
    );
    Widget label(String title) => Tooltip(
      message: title == 'Today'
          ? 'Assets registered today, based on UTC'
          : title,
      child: Text(title, style: labelStyle),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final stacked = constraints.maxWidth / 3 < minimumWidth;
        return Container(
          key: const Key('asset-summary'),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: line),
            borderRadius: BorderRadius.circular(6),
          ),
          child: stacked
              ? Column(
                  children: [
                    for (var i = 0; i < stats.length; i++) ...[
                      if (i > 0)
                        const Divider(height: 1, indent: 14, endIndent: 14),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 6,
                        ),
                        child: Row(
                          children: [
                            Expanded(child: label(stats[i].$1)),
                            const SizedBox(width: 12),
                            value(stats[i].$2, compact: true),
                          ],
                        ),
                      ),
                    ],
                  ],
                )
              : Row(
                  children: [
                    for (final stat in stats)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 12,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              value(stat.$2),
                              const SizedBox(height: 4),
                              label(stat.$1),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
        );
      },
    );
  }

  Widget viewButton(IconData icon, String label, bool choice) => Container(
    color: grid == choice ? const Color(0xffedf3fa) : Colors.white,
    child: IconButton(
      tooltip: label,
      isSelected: grid == choice,
      icon: Icon(icon, size: 17, color: grid == choice ? primary : muted),
      onPressed: () => setState(() => grid = choice),
    ),
  );
  Widget emptyState() => Padding(
    padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 12),
    child: Column(
      children: [
        const Icon(WarehouseIcons.box, size: 32, color: Color(0xff7a8ea3)),
        const SizedBox(height: 16),
        Text(
          query.isNotEmpty || category.isNotEmpty
              ? 'No matching assets'
              : 'No assets registered',
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 10),
        Text(
          query.isNotEmpty || category.isNotEmpty
              ? 'Try another Asset ID or clear your filters to see all records.'
              : 'Add an Asset ID, category, and photograph to create a record.',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 13, color: muted, height: 1.7),
        ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: () {
            if (query.isNotEmpty || category.isNotEmpty) {
              reset();
              load();
            } else {
              add();
            }
          },
          child: Text(
            query.isNotEmpty || category.isNotEmpty
                ? 'Clear filters'
                : 'Add asset',
          ),
        ),
      ],
    ),
  );
  Widget assetGrid(double width) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = width <= 380
          ? 1
          : width > 1400
          ? 4
          : width > 900
          ? 3
          : 2;
      final photoHeight = width <= 380
          ? 200.0
          : width <= 640
          ? 145.0
          : 190.0;
      return GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          mainAxisExtent:
              photoHeight +
              89 * MediaQuery.textScalerOf(context).scale(14) / 14,
        ),
        itemCount: data!.items.length,
        itemBuilder: (context, index) {
          final asset = data!.items[index];
          return Material(
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4),
              side: const BorderSide(color: line),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => details(asset),
              child: Semantics(
                button: true,
                label: 'View ${asset.assetId}',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: photoHeight,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          AssetPhoto(api: widget.api, path: asset.photoUrl),
                          Positioned(
                            top: 8,
                            left: 8,
                            right: 8,
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: CategoryBadge(
                                asset.category,
                                onPhoto: true,
                              ),
                            ),
                          ),
                          Positioned(
                            bottom: 8,
                            right: 8,
                            child: Container(
                              padding: const EdgeInsets.all(5),
                              color: Colors.white,
                              child: const Icon(
                                WarehouseIcons.arrowUpRight,
                                size: 18,
                                color: primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            asset.assetId,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 4,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              const Icon(
                                WarehouseIcons.clock,
                                size: 11,
                                color: muted,
                              ),
                              Text(
                                dateText(asset.createdAt),
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: muted,
                                ),
                              ),
                              Text(
                                timeText(asset.createdAt),
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: muted,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    },
  );
  Widget assetTable() => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: DataTable(
      headingRowColor: const WidgetStatePropertyAll(Color(0xfff5f7f9)),
      headingTextStyle: const TextStyle(
        fontFamily: 'DM Sans',
        fontSize: 12,
        color: muted,
      ),
      dataTextStyle: const TextStyle(
        fontFamily: 'DM Sans',
        fontSize: 13,
        color: ink,
      ),
      columnSpacing: 20,
      dataRowMinHeight: 68,
      dataRowMaxHeight: 76,
      columns: const [
        DataColumn(label: Text('Asset')),
        DataColumn(label: Text('Category')),
        DataColumn(label: Text('Date registered')),
        DataColumn(label: Text('Source')),
        DataColumn(label: Text('')),
      ],
      rows: [
        for (final asset in data!.items)
          DataRow(
            cells: [
              DataCell(
                Row(
                  children: [
                    SizedBox(
                      width: 48,
                      height: 44,
                      child: AssetPhoto(api: widget.api, path: asset.photoUrl),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 120,
                      child: Text(
                        asset.assetId,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                onTap: () => details(asset),
              ),
              DataCell(CategoryBadge(asset.category)),
              DataCell(
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(dateText(asset.createdAt)),
                    const SizedBox(height: 5),
                    Text(
                      timeText(asset.createdAt),
                      style: const TextStyle(fontSize: 11, color: muted),
                    ),
                  ],
                ),
              ),
              DataCell(
                Text(asset.source == 'automated' ? 'Automated' : 'Manual'),
              ),
              DataCell(
                IconButton(
                  tooltip: 'View ${asset.assetId}',
                  icon: const Icon(WarehouseIcons.arrowUpRight, size: 18),
                  onPressed: () => details(asset),
                ),
              ),
            ],
          ),
      ],
    ),
  );
}
