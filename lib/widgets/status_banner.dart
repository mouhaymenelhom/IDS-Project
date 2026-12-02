import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../controllers/dashboard_controller.dart';
import '../theme/app_theme.dart';

/// Shows Live / Replay / Idle, backend connection state and the controls to start/stop a source.
class StatusBanner extends ConsumerStatefulWidget {
  const StatusBanner({super.key});
  @override
  ConsumerState<StatusBanner> createState() => _StatusBannerState();
}

class _StatusBannerState extends ConsumerState<StatusBanner> {
  double _speed = 50;
  static const _speeds = [5.0, 20.0, 50.0, 100.0, 250.0, 500.0, 1000.0];

  Future<void> _askInterface() async {
    final ctrl = TextEditingController();
    final iface = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.card,
        title: const Text('Start live capture'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text(
            'Network interface name as NFStream/Npcap expects it (Windows example: \\Device\\NPF_{GUID}; '
            'Linux example: eth0). Requires admin/root privileges for the backend.',
            style: TextStyle(color: AppColors.muted, fontSize: 12),
          ),
          const SizedBox(height: 12),
          TextField(controller: ctrl, autofocus: true, decoration: const InputDecoration(labelText: 'Interface')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('Start')),
        ],
      ),
    );
    if (iface != null && iface.isNotEmpty) {
      ref.read(dashboardControllerProvider.notifier).startLive(iface);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(dashboardControllerProvider);
    final ctrl = ref.read(dashboardControllerProvider.notifier);
    final mode = s.status?.mode ?? 'idle';
    final detail = s.status?.detail ?? const {};
    final color = mode == 'live' ? AppColors.critical : mode == 'replay' ? AppColors.accent : AppColors.muted;
    String info = '';
    if (mode == 'replay') {
      info = '${detail['position'] ?? 0} / ${detail['total'] ?? 0} flows @ ${detail['speed'] ?? ''}/s';
    } else if (mode == 'live') {
      info = '${detail['interface'] ?? ''} · ${detail['flows'] ?? 0} flows';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Wrap(
        spacing: 16,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            Text('SOURCE: ${mode.toUpperCase()}', style: TextStyle(fontWeight: FontWeight.w700, color: color)),
            if (info.isNotEmpty) ...[
              const SizedBox(width: 10),
              Text(info, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
            ],
          ]),
          Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.wifi_tethering, size: 16, color: s.wsConnected ? AppColors.normal : AppColors.critical),
            const SizedBox(width: 6),
            Text(s.wsConnected ? 'Real-time link connected' : 'Real-time link offline',
                style: const TextStyle(color: AppColors.muted, fontSize: 12)),
          ]),
          if (mode == 'idle') ...[
            DropdownButton<double>(
              value: _speed,
              underline: const SizedBox.shrink(),
              dropdownColor: AppColors.card,
              items: [for (final v in _speeds) DropdownMenuItem(value: v, child: Text('${v.toInt()} flows/s'))],
              onChanged: (v) => setState(() => _speed = v ?? _speed),
            ),
            FilledButton.icon(
              onPressed: () => ctrl.startReplay(_speed),
              icon: const Icon(Icons.play_arrow, size: 18),
              label: const Text('Start replay'),
            ),
            OutlinedButton.icon(
              onPressed: _askInterface,
              icon: const Icon(Icons.sensors, size: 18),
              label: const Text('Start live'),
            ),
          ],
          if (mode == 'replay') ...[
            DropdownButton<double>(
              value: _speeds.contains(_speed) ? _speed : 50,
              underline: const SizedBox.shrink(),
              dropdownColor: AppColors.card,
              items: [for (final v in _speeds) DropdownMenuItem(value: v, child: Text('${v.toInt()} flows/s'))],
              onChanged: (v) {
                setState(() => _speed = v ?? _speed);
                ctrl.startReplay(_speed); // backend updates the speed of a running replay
              },
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: AppColors.critical),
              onPressed: ctrl.stopReplay,
              icon: const Icon(Icons.stop, size: 18),
              label: const Text('Stop replay'),
            ),
          ],
          if (mode == 'live')
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: AppColors.critical),
              onPressed: ctrl.stopLive,
              icon: const Icon(Icons.stop, size: 18),
              label: const Text('Stop live'),
            ),
        ],
      ),
    );
  }
}
