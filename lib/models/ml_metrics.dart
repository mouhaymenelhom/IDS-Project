class MlMetrics {
  MlMetrics(this.raw);
  final Map<String, dynamic> raw;

  double _n(dynamic v) => (v as num?)?.toDouble() ?? 0;

  String get profile => (raw['profile'] ?? '').toString();
  String get evaluatedOn => (raw['evaluated_on'] ?? '').toString();
  double get accuracy => _n(raw['accuracy']);
  double get macroPrecision => _n(raw['macro']?['precision']);
  double get macroRecall => _n(raw['macro']?['recall']);
  double get macroF1 => _n(raw['macro']?['f1']);
  double get weightedPrecision => _n(raw['weighted']?['precision']);
  double get weightedRecall => _n(raw['weighted']?['recall']);
  double get weightedF1 => _n(raw['weighted']?['f1']);
  double get latencyMs => _n(raw['latency']?['single_flow_ms_mean']);
  double get throughput => _n(raw['latency']?['throughput_flows_per_s']);
  int get testRows => (raw['dataset']?['test_rows'] as num?)?.toInt() ?? 0;
  List<String> get labels => (raw['labels'] as List? ?? []).map((e) => e.toString()).toList();
  List<List<int>> get confusion => (raw['confusion_matrix'] as List? ?? [])
      .map((r) => (r as List).map((v) => (v as num).toInt()).toList())
      .toList();

  double f1For(String label) => _n(raw['per_class']?[label]?['f1-score']);
  double precisionFor(String label) => _n(raw['per_class']?[label]?['precision']);
  double recallFor(String label) => _n(raw['per_class']?[label]?['recall']);
  int supportFor(String label) => (raw['per_class']?[label]?['support'] as num?)?.toInt() ?? 0;
}
