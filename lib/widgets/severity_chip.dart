import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class SeverityChip extends StatelessWidget {
  const SeverityChip(this.severity, {super.key});
  final String severity;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.severity(severity);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: c.withAlpha(40),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.withAlpha(140)),
      ),
      child: Text(severity.toUpperCase(),
          style: TextStyle(color: c, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.5)),
    );
  }
}
