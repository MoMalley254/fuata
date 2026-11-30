import 'package:flutter/material.dart';

import 'placeholder_tab_screen.dart';

/// Placeholder so the Activity strip's "More" button (#160) has somewhere
/// real to go. Issue #161 replaces the body; the route and name stay.
class PeriodDetailsScreen extends StatelessWidget {
  const PeriodDetailsScreen({super.key});

  @override
  Widget build(BuildContext context) => const PlaceholderTabScreen(
    title: 'Period details',
    emoji: '📅',
    message: 'Everything about the days you picked, in one place.',
    issueRef: '#161',
  );
}
