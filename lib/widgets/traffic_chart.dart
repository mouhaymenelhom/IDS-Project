import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/stats.dart';
import '../theme/app_theme.dart';
import 'panel.dart';

class TrafficChart extends StatelessWidget {
  const TrafficChart({super.key, required this.points, required this.bucketSeconds});
  final List<TimelinePoint> points;
  final int bucketSeconds;

  @override
  Widget build(BuildContext context) {
    return Panel(
      title: 'Real-time traffic activity (flows per ${bucketSeconds}s)',
      trailing: const Row(mainAxisSize: MainAxisSize.min, children: [
        _Legend(AppColors.accent, 'Processed'),
        SizedBox(width: 12),
        _Legend(AppColors.critical, 'Malicious'),
      ]),
      child: SizedBox(
        height: 220,
        child: points.length < 2
            ? const EmptyNote('No traffic processed yet. Start a replay or live capture.')
            : LineChart(LineChartData(
                minY: 0,
                gridData: const FlGridData(show: true, drawVerticalLine: false),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 40)),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 24,
                      interval: (points.length / 4).clamp(1, 1000).toDouble(),
                      getTitlesWidget: (v, meta) {
                        final i = v.toInt();
                        if (i < 0 || i >= points.length) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(DateFormat.Hms().format(points[i].t),
                              style: const TextStyle(fontSize: 10, color: AppColors.muted)),
                        );
                      },
                    ),
                  ),
                ),
                lineBarsData: [
                  _line([for (var i = 0; i < points.length; i++) FlSpot(i.toDouble(), points[i].processed.toDouble())],
                      AppColors.accent, true),
                  _line([for (var i = 0; i < points.length; i++) FlSpot(i.toDouble(), points[i].malicious.toDouble())],
                      AppColors.critical, false),
                ],
              )),
      ),
    );
  }

  LineChartBarData _line(List<FlSpot> spots, Color c, bool fill) => LineChartBarData(
        spots: spots,
        isCurved: true,
        color: c,
        barWidth: 2,
        dotData: const FlDotData(show: false),
        belowBarData: BarAreaData(show: fill, color: c.withAlpha(30)),
      );
}

class _Legend extends StatelessWidget {
  const _Legend(this.color, this.label);
  final Color color;
  final String label;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 11, color: AppColors.muted)),
      ]);
}
