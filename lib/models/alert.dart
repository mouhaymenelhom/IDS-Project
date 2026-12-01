class Alert {
  Alert({
    required this.id,
    required this.timestamp,
    this.srcIp,
    this.dstIp,
    this.srcPort,
    this.dstPort,
    this.protocol,
    required this.attackCat,
    required this.confidence,
    required this.severity,
    this.source,
    this.trueCategory,
    this.country,
    this.city,
    this.lat,
    this.lon,
    this.features = const {},
  });

  final String id;
  final DateTime timestamp;
  final String? srcIp, dstIp, protocol, source, trueCategory, country, city;
  final int? srcPort, dstPort;
  final String attackCat, severity;
  final double confidence;
  final double? lat, lon;
  final Map<String, dynamic> features;

  bool get hasLocation => lat != null && lon != null;

  factory Alert.fromJson(Map<String, dynamic> j) {
    final geo = j['geo'] as Map<String, dynamic>?;
    final loc = geo?['location'] as Map<String, dynamic>?;
    return Alert(
      id: (j['id'] ?? '').toString(),
      timestamp: DateTime.tryParse((j['timestamp'] ?? '').toString())?.toLocal() ?? DateTime.now(),
      srcIp: j['src_ip'] as String?,
      dstIp: j['dst_ip'] as String?,
      srcPort: (j['src_port'] as num?)?.toInt(),
      dstPort: (j['dst_port'] as num?)?.toInt(),
      protocol: j['protocol'] as String?,
      attackCat: (j['attack_cat'] ?? 'unknown').toString(),
      confidence: (j['confidence'] as num?)?.toDouble() ?? 0,
      severity: (j['severity'] ?? 'low').toString(),
      source: j['source'] as String?,
      trueCategory: j['true_category'] as String?,
      country: geo?['country'] as String?,
      city: geo?['city'] as String?,
      lat: (loc?['lat'] as num?)?.toDouble(),
      lon: (loc?['lon'] as num?)?.toDouble(),
      features: (j['features'] as Map<String, dynamic>?) ?? const {},
    );
  }
}

class AlertPage {
  AlertPage(this.items, this.total);
  final List<Alert> items;
  final int total;
}
