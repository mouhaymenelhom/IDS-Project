import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../models/stats.dart';
import '../theme/app_theme.dart';
import 'panel.dart';

class CategoryDistribution extends StatelessWidget {
  const CategoryDistribution({super.key, required this.items});
  final List<KeyCount> items;

  @override
  Widget build(BuildContext context) {
    final total = items.fold<int>(0, (a, b) => a + b.count);
    return Panel(
      title: 'Attack category distribution',
      child: total == 0
          ? const EmptyNote('No alerts yet.', height: 200)
          : Column(children: [
              SizedBox(
                height: 170,
                child: PieChart(PieChartData(
                  sectionsSpace: 2,
                  centerSpaceRadius: 36,
                  sections: [
                    for (var i = 0; i < items.length; i++)
                      PieChartSectionData(
                        value: items[i].count.toDouble(),
                        color: AppColors.palette[i % AppColors.palette.length],
                        radius: 48,
                        showTitle: false,
                      ),
                  ],
                )),
              ),
              const SizedBox(height: 12),
              Wrap(spacing: 12, runSpacing: 6, children: [
                for (var i = 0; i < items.length; i++)
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                            color: AppColors.palette[i % AppColors.palette.length], borderRadius: BorderRadius.circular(2))),
                    const SizedBox(width: 4),
                    Text('${items[i].key} (${items[i].count})',
                        style: const TextStyle(fontSize: 11, color: AppColors.muted)),
                  ]),
              ]),
            ]),
    );
  }
}

class SeverityDistribution extends StatelessWidget {
  const SeverityDistribution({super.key, required this.items});
  final List<KeyCount> items;

  @override
  Widget build(BuildContext context) {
    final maxV = items.fold<int>(0, (a, b) => b.count > a ? b.count : a);
    return Panel(
      title: 'Severity distribution',
      child: SizedBox(
        height: 180,
        child: maxV == 0
            ? const EmptyNote('No alerts yet.')
            : BarChart(BarChartData(
                maxY: maxV * 1.15,
                gridData: const FlGridData(show: true, drawVerticalLine: false),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 40)),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      getTitlesWidget: (v, meta) {
                        final i = v.toInt();
                        if (i < 0 || i >= items.length) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(items[i].key, style: const TextStyle(fontSize: 11, color: AppColors.muted)),
                        );
                      },
                    ),
                  ),
                ),
                barGroups: [
                  for (var i = 0; i < items.length; i++)
                    BarChartGroupData(x: i, barRods: [
                      BarChartRodData(
                        toY: items[i].count.toDouble(),
                        color: AppColors.severity(items[i].key),
                        width: 28,
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                      ),
                    ]),
                ],
              )),
      ),
    );
  }
}
