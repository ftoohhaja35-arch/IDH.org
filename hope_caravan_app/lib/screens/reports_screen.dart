import 'package:flutter/material.dart';

import 'donor_insight_panel.dart';

class ReportsScreen extends StatelessWidget {
  const ReportsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: const [
        DonorInsightPanel(),
      ],
    );
  }
}
