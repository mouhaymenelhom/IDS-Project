import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../controllers/alerts_controller.dart';
import '../controllers/dashboard_controller.dart';
import '../models/alert.dart';
import '../theme/app_theme.dart';
import '../widgets/alert_detail.dart';
import '../widgets/panel.dart';
import '../widgets/severity_chip.dart';

/// SCREEN 3 - Attack investigation (search, filter, sort, select, details).
class AlertsView extends ConsumerStatefulWidget {
  const AlertsView({super.key});
  @override
  ConsumerState<AlertsView> createState() => _AlertsViewState();
}

class _AlertsViewState extends ConsumerState<AlertsView> {
  final _search = TextEditingController();
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onSearch(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () => ref.read(alertsControllerProvider.notifier).setQuery(v.trim()));
  }

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(alertsControllerProvider);
    final ctrl = ref.read(alertsControllerProvider.notifier);
    final categories = ref.watch(dashboardControllerProvider.select((d) => d.stats?.byCategory.map((e) => e.key).toList() ?? <String>[]));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Attack investigation'),
        actions: [IconButton(tooltip: 'Reload', onPressed: ctrl.load, icon: const Icon(Icons.refresh))],
      ),
      body: LayoutBuilder(builder: (context, c) {
        final wide = c.maxWidth >= 1000;
        final list = _buildList(st, ctrl, wide);
        return Padding(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            _filters(st, ctrl, categories),
            const SizedBox(height: 12),
            Expanded(
              child: wide
                  ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(flex: 3, child: list),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: Container(
                          decoration: BoxDecoration(
                            color: AppColors.card,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: st.selected == null
                              ? const EmptyNote('Select an alert to see its details.', height: 200)
                              : AlertDetail(alert: st.selected!, onClose: () => ctrl.select(null)),
                        ),
                      ),
                    ])
                  : list,
            ),
          ]),
        );
      }),
    );
  }

  Widget _filters(AlertsState st, AlertsController ctrl, List<String> categories) {
    return Wrap(spacing: 12, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
      SizedBox(
        width: 300,
        child: TextField(
          controller: _search,
          onChanged: _onSearch,
          decoration: const InputDecoration(
            hintText: 'Search IP, category, protocol, country...',
            prefixIcon: Icon(Icons.search),
            isDense: true,
          ),
        ),
      ),
      _drop<String?>('Category', st.category, [null, ...categories], ctrl.setCategory),
      _drop<String?>('Severity', st.severity, const [null, 'critical', 'high', 'medium', 'low'], ctrl.setSeverity),
      _drop<String>('Sort by', st.sortBy, const ['timestamp', 'confidence', 'severity_rank', 'attack_cat', 'src_ip'],
          (v) => ctrl.setSort(v ?? 'timestamp')),
      IconButton.outlined(
        tooltip: st.descending ? 'Descending' : 'Ascending',
        onPressed: ctrl.toggleOrder,
        icon: Icon(st.descending ? Icons.arrow_downward : Icons.arrow_upward),
      ),
    ]);
  }

  Widget _drop<T>(String label, T value, List<T> items, void Function(T?) onChanged) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Text('$label: ', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
      DropdownButton<T>(
        value: value,
        underline: const SizedBox.shrink(),
        dropdownColor: AppColors.card,
        items: [for (final i in items) DropdownMenuItem<T>(value: i, child: Text(i == null ? 'All' : i.toString()))],
        onChanged: onChanged,
      ),
    ]);
  }

  Widget _buildList(AlertsState st, AlertsController ctrl, bool wide) {
    final df = DateFormat('MM-dd HH:mm:ss');
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(children: [
          if (st.loading) const LinearProgressIndicator(minHeight: 2),
          if (st.error != null)
            Padding(padding: const EdgeInsets.all(8), child: Text(st.error!, style: const TextStyle(color: AppColors.critical))),
          Expanded(
            child: st.items.isEmpty && !st.loading
                ? const EmptyNote('No alerts match the current filters.', height: 160)
                : ListView.separated(
                    itemCount: st.items.length,
                    separatorBuilder: (_, __) => const Divider(height: 1, color: AppColors.border),
                    itemBuilder: (_, i) {
                      final a = st.items[i];
                      final selected = st.selected?.id == a.id;
                      return InkWell(
                        onTap: () {
                          ctrl.select(a);
                          if (!wide) _showSheet(a);
                        },
                        child: Container(
                          color: selected ? AppColors.accent.withAlpha(30) : null,
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                          child: wide ? _wideRow(a, df) : _narrowRow(a, df),
                        ),
                      );
                    },
                  ),
          ),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            Text('${st.total} alerts · page ${st.page}/${st.pages}', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
            IconButton(onPressed: st.page > 1 ? () => ctrl.setPage(st.page - 1) : null, icon: const Icon(Icons.chevron_left)),
            IconButton(onPressed: st.page < st.pages ? () => ctrl.setPage(st.page + 1) : null, icon: const Icon(Icons.chevron_right)),
          ]),
        ]),
    );
  }

  Widget _wideRow(Alert a, DateFormat df) => Row(children: [
        SizedBox(width: 110, child: Text(df.format(a.timestamp), style: const TextStyle(fontSize: 12, color: AppColors.muted))),
        SizedBox(width: 90, child: SeverityChip(a.severity)),
        Expanded(flex: 2, child: Text(a.attackCat, style: const TextStyle(fontWeight: FontWeight.w600))),
        Expanded(flex: 3, child: Text('${a.srcIp ?? 'n/a'} → ${a.dstIp ?? 'n/a'}', overflow: TextOverflow.ellipsis)),
        SizedBox(width: 56, child: Text((a.protocol ?? '').toUpperCase(), style: const TextStyle(fontSize: 12))),
        SizedBox(width: 56, child: Text('${(a.confidence * 100).toStringAsFixed(0)}%', textAlign: TextAlign.right)),
      ]);

  Widget _narrowRow(Alert a, DateFormat df) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          SeverityChip(a.severity),
          const SizedBox(width: 8),
          Expanded(child: Text(a.attackCat, style: const TextStyle(fontWeight: FontWeight.w600))),
          Text('${(a.confidence * 100).toStringAsFixed(0)}%'),
        ]),
        const SizedBox(height: 4),
        Text('${a.srcIp ?? 'n/a'} → ${a.dstIp ?? 'n/a'} · ${(a.protocol ?? '').toUpperCase()} · ${df.format(a.timestamp)}',
            style: const TextStyle(fontSize: 12, color: AppColors.muted)),
      ]);

  void _showSheet(Alert a) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      builder: (ctx) => SizedBox(
        height: MediaQuery.of(ctx).size.height * 0.75,
        child: AlertDetail(alert: a, onClose: () => Navigator.pop(ctx)),
      ),
    );
  }
}
