import 'package:flutter/material.dart';

import '../app/shell.dart';
import '../design_system/design_system.dart';
import '../l10n/strings.dart';

/// Temporary body for routes built in the next phase (Session, Methodology).
class PlaceholderPage extends StatelessWidget {
  const PlaceholderPage({super.key});

  @override
  Widget build(BuildContext context) => const ShellPage(
    child: EmptyState(icon: AppIcons.workflow, title: S.comingNextBuild, body: S.comingNextBuildBody),
  );
}
