import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../models/alert.dart';
import '../theme/app_theme.dart';
import 'alert_detail.dart';
import 'panel.dart';

/// Geographical attack map (flutter_map + OpenStreetMap). Only alerts with real GeoIP coordinates are shown.
class AttackMap extends StatefulWidget {
  const AttackMap({super.key, required this.markers, this.height = 420});
  final List<Alert> markers;
  final double height;

  @override
  State<AttackMap> createState() => _AttackMapState();
}

class _AttackMapState extends State<AttackMap> {
  Alert? _selected;

  @override
  Widget build(BuildContext context) {
    final geo = widget.markers.where((a) => a.hasLocation).toList();
    return Panel(
      title: 'Geographical attack map (${geo.length} geolocated alerts)',
      padding: const EdgeInsets.all(12),
      child: SizedBox(
        height: widget.height,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Stack(children: [
            FlutterMap(
              options: MapOptions(
                initialCenter: LatLng(25, 10),
                initialZoom: 1.6,
                minZoom: 1,
                maxZoom: 14,
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.example.nids_dashboard',
                ),
                MarkerLayer(markers: [
                  for (final a in geo)
                    Marker(
                      point: LatLng(a.lat!, a.lon!),
                      width: 22,
                      height: 22,
                      child: GestureDetector(
                        onTap: () => setState(() => _selected = a),
                        child: Container(
                          decoration: BoxDecoration(
                            color: AppColors.severity(a.severity).withAlpha(200),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 1.5),
                          ),
                        ),
                      ),
                    ),
                ]),
                RichAttributionWidget(attributions: [TextSourceAttribution('© OpenStreetMap contributors')]),
              ],
            ),
            if (geo.isEmpty)
              Positioned.fill(
                child: IgnorePointer(
                  child: Container(
                    color: Colors.black.withAlpha(110),
                    alignment: Alignment.center,
                    padding: const EdgeInsets.all(24),
                    child: const Text(
                      'No geolocated alerts yet.\nMarkers appear only for public source IPs resolved by the '
                      'offline GeoLite2 database (private IPs and flows without IP data are never plotted).',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.text),
                    ),
                  ),
                ),
              ),
            if (_selected != null)
              Positioned(
                left: 8,
                right: 8,
                bottom: 8,
                child: Container(
                  constraints: const BoxConstraints(maxHeight: 230),
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: AlertDetail(alert: _selected!, onClose: () => setState(() => _selected = null)),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}
