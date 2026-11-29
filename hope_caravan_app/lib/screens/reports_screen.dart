import 'package:flutter/material.dart';

import '../widgets/hope_chrome.dart';
import 'donor_insight_panel.dart';

class ReportsScreen extends StatelessWidget {
  const ReportsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ModuleFrame(
      titleEn: 'Donor insights',
      titleAr: 'رؤى الممول',
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: const [
          DonorInsightPanel(),
        ],
      ),
    );
  }
}
