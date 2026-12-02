import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/alert.dart';
import '../theme/app_theme.dart';
import 'panel.dart';
import 'severity_chip.dart';

class RecentAlertsFeed extends StatelessWidget {
  const RecentAlertsFeed({super.key, required this.alerts, this.height = 420});
  final List<Alert> alerts;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Panel(
      title: 'Recent alerts (live feed)',
      child: SizedBox(
        height: height,
        child: alerts.isEmpty
            ? const EmptyNote('No alerts yet.')
            : ListView.separated(
                itemCount: alerts.length,
                separatorBuilder: (_, __) => const Divider(height: 1, color: AppColors.border),
                itemBuilder: (_, i) {
                  final a = alerts[i];
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(children: [
                      SeverityChip(a.severity),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(a.attackCat, style: const TextStyle(fontWeight: FontWeight.w600)),
                          Text(
                            '${a.srcIp ?? 'n/a'} → ${a.dstIp ?? 'n/a'} · ${(a.confidence * 100).toStringAsFixed(0)}%',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: AppColors.muted, fontSize: 12),
                          ),
                        ]),
                      ),
                      Text(DateFormat.Hms().format(a.timestamp),
                          style: const TextStyle(color: AppColors.muted, fontSize: 11)),
                    ]),
                  );
                },
              ),
      ),
    );
  }
}
