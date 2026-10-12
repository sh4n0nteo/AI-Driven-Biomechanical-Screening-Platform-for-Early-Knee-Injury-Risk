import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../design_system/theme.dart';
import '../l10n/strings.dart';
import 'router.dart';
import 'theme_mode.dart';

class ScreeningApp extends ConsumerStatefulWidget {
  const ScreeningApp({super.key});

  @override
  ConsumerState<ScreeningApp> createState() => _ScreeningAppState();
}

class _ScreeningAppState extends ConsumerState<ScreeningApp> {
  late final GoRouter _router = buildRouter();

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    title: S.productName,
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light(),
    darkTheme: AppTheme.dark(),
    themeMode: ref.watch(themeModeProvider),
    themeAnimationDuration: Duration.zero,
    routerConfig: _router,
  );
}
