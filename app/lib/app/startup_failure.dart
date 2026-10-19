import 'package:flutter/material.dart';

import '../design_system/design_system.dart';
import '../l10n/strings.dart';

/// Shown instead of the app when a bundled file fails its check at start-up
/// (a malformed rule file, or a model whose SHA-256 does not match, D-022).
/// The app still refuses to run; this only says so, instead of leaving the
/// tab blank, and names the file problem for whoever is setting up the demo.
class StartupFailure extends StatelessWidget {
  const StartupFailure({super.key, required this.error});

  final Object error;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: S.productName,
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light(),
    darkTheme: AppTheme.dark(),
    home: Builder(
      builder: (context) {
        final p = context.palette;
        return Scaffold(
          backgroundColor: p.bg,
          body: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(Space.x6),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    EmptyState(
                      icon: AppIcons.systemError,
                      title: S.startupFailedTitle,
                      body: S.startupFailedBody,
                    ),
                    const SizedBox(height: Space.x4),
                    SelectableText('$error', style: TypeScale.mono.copyWith(color: p.textSecondary)),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}
