import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../controllers/auth_controller.dart';
import '../controllers/dashboard_controller.dart';
import '../models/stats.dart';
import '../theme/app_theme.dart';
import '../widgets/attack_map.dart';
import '../widgets/distribution_charts.dart';
import '../widgets/kpi_card.dart';
import '../widgets/ml_metrics_panel.dart';
import '../widgets/recent_alerts_feed.dart';
import '../widgets/status_banner.dart';
import '../widgets/traffic_chart.dart';
import 'alerts_view.dart';

/// SCREEN 2 - Main SOC dashboard (KPIs, charts, feed, ML metrics, integrated map).
class DashboardView extends ConsumerWidget {
  const DashboardView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(dashboardControllerProvider);
    final stats = s.stats ?? Stats.empty();
    final nf = NumberFormat.decimalPattern();

    final kpis = <Widget>[
      KpiCard(label: 'Total processed flows', value: nf.format(stats.totalProcessed), color: AppColors.accent, icon: Icons.stream),
      KpiCard(label: 'Total alerts', value: nf.format(stats.totalAlerts), color: AppColors.high, icon: Icons.notifications_active_outlined),
      KpiCard(label: 'Normal traffic', value: nf.format(stats.normal), color: AppColors.normal, icon: Icons.check_circle_outline),
      KpiCard(label: 'Malicious traffic', value: nf.format(stats.malicious), color: AppColors.critical, icon: Icons.warning_amber_rounded),
      KpiCard(label: 'Critical alerts', value: nf.format(stats.critical), color: AppColors.critical, icon: Icons.error_outline),
      KpiCard(
        label: 'Detection rate (labeled flows)',
        value: stats.detectionRate == null ? 'N/A' : '${(stats.detectionRate! * 100).toStringAsFixed(1)}%',
        color: AppColors.accent,
        icon: Icons.radar,
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Row(children: [
          Icon(Icons.shield_outlined, color: AppColors.accent),
          SizedBox(width: 10),
          Text('NIDS · SOC Dashboard', style: TextStyle(fontWeight: FontWeight.w700)),
        ]),
        actions: [
          TextButton.icon(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AlertsView())),
            icon: const Icon(Icons.manage_search),
            label: const Text('Investigation'),
          ),
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => ref.read(dashboardControllerProvider.notifier).refreshAll(),
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'Sign out (${ref.watch(authControllerProvider).profile?.displayName ?? ''})',
            onPressed: () => ref.read(authControllerProvider.notifier).logout(),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: s.loading
          ? const Center(child: CircularProgressIndicator())
          : LayoutBuilder(builder: (context, c) {
              final wide = c.maxWidth >= 1000;
              final kpiCols = c.maxWidth >= 1100 ? 6 : c.maxWidth >= 700 ? 3 : 2;
              const gap = 12.0;
              final kpiWidth = (c.maxWidth - 32 - gap * (kpiCols - 1)) / kpiCols;

              final map = AttackMap(markers: s.markers, height: wide ? 440 : 340);
              final feed = RecentAlertsFeed(alerts: s.recent, height: wide ? 440 : 320);
              final traffic = TrafficChart(points: stats.timeline, bucketSeconds: 5);
              final cats = CategoryDistribution(items: stats.byCategory);
              final sev = SeverityDistribution(items: stats.bySeverity);

              return RefreshIndicator(
                onRefresh: () => ref.read(dashboardControllerProvider.notifier).refreshAll(),
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (s.error != null) _ErrorBar(s.error!, () => ref.read(dashboardControllerProvider.notifier).dismissError()),
                    const StatusBanner(),
                    const SizedBox(height: gap),
                    Wrap(spacing: gap, runSpacing: gap, children: [for (final k in kpis) SizedBox(width: kpiWidth, child: k)]),
                    const SizedBox(height: gap),
                    if (wide) ...[
                      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Expanded(flex: 2, child: map),
                        const SizedBox(width: gap),
                        Expanded(child: feed),
                      ]),
                      const SizedBox(height: gap),
                      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Expanded(flex: 2, child: traffic),
                        const SizedBox(width: gap),
                        Expanded(child: cats),
                      ]),
                      const SizedBox(height: gap),
                      sev,
                    ] else ...[
                      map,
                      const SizedBox(height: gap),
                      traffic,
                      const SizedBox(height: gap),
                      cats,
                      const SizedBox(height: gap),
                      sev,
                      const SizedBox(height: gap),
                      feed,
                    ],
                    const SizedBox(height: gap),
                    MlMetricsPanel(metrics: s.metrics, missing: s.metricsMissing),
                  ]),
                ),
              );
            }),
    );
  }
}

class _ErrorBar extends StatelessWidget {
  const _ErrorBar(this.message, this.onClose);
  final String message;
  final VoidCallback onClose;
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.critical.withAlpha(30),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.critical.withAlpha(120)),
        ),
        child: Row(children: [
          const Icon(Icons.error_outline, color: AppColors.critical, size: 18),
          const SizedBox(width: 8),
          Expanded(child: Text(message, style: const TextStyle(color: AppColors.critical, fontSize: 13))),
          IconButton(onPressed: onClose, icon: const Icon(Icons.close, size: 18)),
        ]),
      );
}
