import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/alert.dart';
import '../theme/app_theme.dart';
import 'severity_chip.dart';

class AlertDetail extends StatelessWidget {
  const AlertDetail({super.key, required this.alert, this.onClose});
  final Alert alert;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final a = alert;
    final loc = [a.city, a.country].whereType<String>().join(', ');
    Widget row(String k, String? v) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 130, child: Text(k, style: const TextStyle(color: AppColors.muted, fontSize: 12))),
            Expanded(child: SelectableText(v ?? '—', style: const TextStyle(fontSize: 13))),
          ]),
        );
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(a.attackCat, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700))),
          SeverityChip(a.severity),
          if (onClose != null) IconButton(onPressed: onClose, icon: const Icon(Icons.close)),
        ]),
        const SizedBox(height: 8),
        row('Alert ID', a.id),
        row('Timestamp', DateFormat('yyyy-MM-dd HH:mm:ss').format(a.timestamp)),
        row('Source', '${a.srcIp ?? 'n/a'}${a.srcPort != null ? ':${a.srcPort}' : ''}'),
        row('Destination', '${a.dstIp ?? 'n/a'}${a.dstPort != null ? ':${a.dstPort}' : ''}'),
        row('Protocol', a.protocol?.toUpperCase()),
        row('Confidence', '${(a.confidence * 100).toStringAsFixed(1)}%'),
        row('Traffic source', a.source),
        if (a.trueCategory != null) row('Dataset label', a.trueCategory),
        row('Location', loc.isEmpty ? 'Not available (private IP, no IP in data, or GeoIP DB missing)' : loc),
        if (a.hasLocation) row('Coordinates', '${a.lat!.toStringAsFixed(4)}, ${a.lon!.toStringAsFixed(4)}'),
        const SizedBox(height: 12),
        const Text('Flow features sent to the model', style: TextStyle(color: AppColors.muted, fontSize: 12)),
        const SizedBox(height: 6),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.border),
          ),
          child: a.features.isEmpty
              ? const Text('—')
              : SelectableText(
                  a.features.entries.map((e) => '${e.key}: ${e.value ?? 'null'}').join('\n'),
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
        ),
      ]),
    );
  }
}
