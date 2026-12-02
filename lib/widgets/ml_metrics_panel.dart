import 'package:flutter/material.dart';

import '../models/ml_metrics.dart';
import '../theme/app_theme.dart';
import 'panel.dart';

/// Shows ONLY values read from backend/models/metrics.json (real evaluation on the test CSV).
class MlMetricsPanel extends StatelessWidget {
  const MlMetricsPanel({super.key, required this.metrics, required this.missing});
  final MlMetrics? metrics;
  final bool missing;

  @override
  Widget build(BuildContext context) {
    if (metrics == null) {
      return Panel(
        title: 'AI model performance',
        child: EmptyNote(missing
            ? 'No evaluation results found. Run backend/train_model.py to train and evaluate the model.'
            : 'Loading...'),
      );
    }
    final m = metrics!;
    String pct(double v) => '${(v * 100).toStringAsFixed(2)}%';
    return Panel(
      title: 'AI model performance',
      trailing: Text('${m.profile} profile · ${m.evaluatedOn} (${m.testRows} flows)',
          style: const TextStyle(fontSize: 11, color: AppColors.muted)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 10, runSpacing: 10, children: [
          _Metric('Accuracy', pct(m.accuracy)),
          _Metric('Macro precision', pct(m.macroPrecision)),
          _Metric('Macro recall', pct(m.macroRecall)),
          _Metric('Macro F1', pct(m.macroF1)),
          _Metric('Weighted F1', pct(m.weightedF1)),
          _Metric('Latency', '${m.latencyMs.toStringAsFixed(2)} ms/flow'),
        ]),
        const SizedBox(height: 16),
        const Text('Per-class (precision / recall / F1 / support)',
            style: TextStyle(color: AppColors.muted, fontSize: 12)),
        const SizedBox(height: 6),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            headingRowHeight: 32,
            dataRowMinHeight: 28,
            dataRowMaxHeight: 32,
            columnSpacing: 24,
            columns: const [
              DataColumn(label: Text('Class')),
              DataColumn(label: Text('Precision'), numeric: true),
              DataColumn(label: Text('Recall'), numeric: true),
              DataColumn(label: Text('F1'), numeric: true),
              DataColumn(label: Text('Support'), numeric: true),
            ],
            rows: [
              for (final l in m.labels)
                DataRow(cells: [
                  DataCell(Text(l)),
                  DataCell(Text(pct(m.precisionFor(l)))),
                  DataCell(Text(pct(m.recallFor(l)))),
                  DataCell(Text(pct(m.f1For(l)))),
                  DataCell(Text('${m.supportFor(l)}')),
                ]),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const Text('Confusion matrix (rows = actual, columns = predicted)',
            style: TextStyle(color: AppColors.muted, fontSize: 12)),
        const SizedBox(height: 6),
        _ConfusionMatrix(labels: m.labels, matrix: m.confusion),
      ]),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric(this.label, this.value);
  final String label, value;
  @override
  Widget build(BuildContext context) => Container(
        width: 150,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 11)),
          const SizedBox(height: 4),
          Text(value, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        ]),
      );
}

class _ConfusionMatrix extends StatelessWidget {
  const _ConfusionMatrix({required this.labels, required this.matrix});
  final List<String> labels;
  final List<List<int>> matrix;

  @override
  Widget build(BuildContext context) {
    if (matrix.isEmpty) return const SizedBox.shrink();
    const cell = 52.0;
    String short(String s) => s.length > 6 ? s.substring(0, 6) : s;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Column(children: [
        Row(children: [
          const SizedBox(width: 64),
          for (final l in labels)
            SizedBox(width: cell, child: Center(child: Text(short(l), style: const TextStyle(fontSize: 10, color: AppColors.muted)))),
        ]),
        for (var r = 0; r < matrix.length; r++)
          Row(children: [
            SizedBox(width: 64, child: Text(short(labels[r]), style: const TextStyle(fontSize: 10, color: AppColors.muted))),
            for (var c = 0; c < matrix[r].length; c++)
              Builder(builder: (_) {
                final rowSum = matrix[r].fold<int>(0, (a, b) => a + b);
                final frac = rowSum == 0 ? 0.0 : matrix[r][c] / rowSum;
                final color = r == c ? AppColors.normal : AppColors.critical;
                return Container(
                  width: cell - 2,
                  height: 26,
                  margin: const EdgeInsets.all(1),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: color.withAlpha((frac * 200).round().clamp(0, 200)),
                    borderRadius: BorderRadius.circular(3),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Text('${matrix[r][c]}', style: const TextStyle(fontSize: 10)),
                );
              }),
          ]),
      ]),
    );
  }
}
