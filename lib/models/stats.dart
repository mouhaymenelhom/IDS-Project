class KeyCount {
  KeyCount(this.key, this.count);
  final String key;
  final int count;
}

class TimelinePoint {
  TimelinePoint(this.t, this.processed, this.malicious);
  final DateTime t;
  final int processed, malicious;
}

class EngineStatus {
  EngineStatus(this.mode, this.detail);
  final String mode; // idle | replay | live
  final Map<String, dynamic> detail;

  factory EngineStatus.fromJson(Map<String, dynamic> j) =>
      EngineStatus((j['mode'] ?? 'idle').toString(), (j['detail'] as Map<String, dynamic>?) ?? const {});

  static EngineStatus idle() => EngineStatus('idle', const {});
}

class Stats {
  Stats({
    required this.totalProcessed,
    required this.totalAlerts,
    required this.normal,
    required this.malicious,
    required this.critical,
    required this.detectionRate,
    required this.byCategory,
    required this.bySeverity,
    required this.timeline,
  });

  final int totalProcessed, totalAlerts, normal, malicious, critical;
  final double? detectionRate; // null when no ground truth is available (live traffic)
  final List<KeyCount> byCategory, bySeverity;
  final List<TimelinePoint> timeline;

  static Stats empty() => Stats(
      totalProcessed: 0, totalAlerts: 0, normal: 0, malicious: 0, critical: 0,
      detectionRate: null, byCategory: const [], bySeverity: const [], timeline: const []);

  factory Stats.fromJson(Map<String, dynamic> j) {
    List<KeyCount> kc(dynamic l) =>
        (l as List? ?? []).map((e) => KeyCount(e['key'].toString(), (e['count'] as num).toInt())).toList();
    return Stats(
      totalProcessed: (j['total_processed'] as num? ?? 0).toInt(),
      totalAlerts: (j['total_alerts'] as num? ?? 0).toInt(),
      normal: (j['normal'] as num? ?? 0).toInt(),
      malicious: (j['malicious'] as num? ?? 0).toInt(),
      critical: (j['critical_alerts'] as num? ?? 0).toInt(),
      detectionRate: (j['detection_rate'] as num?)?.toDouble(),
      byCategory: kc(j['by_category']),
      bySeverity: kc(j['by_severity']),
      timeline: (j['timeline'] as List? ?? [])
          .map((e) => TimelinePoint(DateTime.parse(e['t'].toString()).toLocal(),
              (e['processed'] as num).toInt(), (e['malicious'] as num).toInt()))
          .toList(),
    );
  }
}
