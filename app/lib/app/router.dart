import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../features/capture/new_screening_page.dart';
import '../features/design_system_gallery/gallery_page.dart';
import '../features/dev/pose_dev_page.dart';
import '../features/home/home_page.dart';
import '../features/methodology/methodology_page.dart';
import '../features/processing/processing_page.dart';
import '../features/report/report_page.dart';
import '../features/results/results_page.dart';
import '../features/session/session_page.dart';
import 'routes.dart';
import 'shell.dart';

export 'routes.dart';

/// Screens swap with a short fade; no slide, no bounce.
Page<void> _page(GoRouterState state, Widget child) => NoTransitionPage(key: state.pageKey, child: child);

GoRouter buildRouter() => GoRouter(
  initialLocation: Routes.home,
  routes: [
    ShellRoute(
      builder: (context, state, child) =>
          AppShell(location: state.uri.path, resultId: state.pathParameters['id'], child: child),
      routes: [
        GoRoute(path: Routes.home, pageBuilder: (_, s) => _page(s, const HomePage())),
        GoRoute(path: Routes.newScreening, pageBuilder: (_, s) => _page(s, const NewScreeningPage())),
        GoRoute(path: Routes.processing, pageBuilder: (_, s) => _page(s, const ProcessingPage())),
        GoRoute(
          path: '${Routes.results}/:id',
          pageBuilder: (_, s) =>
              _page(s, ResultsPage(id: s.pathParameters['id']!, reveal: s.extra == Routes.fromRun)),
        ),
        GoRoute(
          path: '${Routes.results}/:id/report',
          pageBuilder: (_, s) => _page(s, ReportPage(id: s.pathParameters['id']!)),
        ),
        GoRoute(path: Routes.session, pageBuilder: (_, s) => _page(s, const SessionPage())),
        GoRoute(path: Routes.methodology, pageBuilder: (_, s) => _page(s, const MethodologyPage())),
      ],
    ),
    GoRoute(path: Routes.designSystem, builder: (_, _) => const GalleryPage()),
    GoRoute(
      path: Routes.devPose,
      builder: (_, s) => PoseDevPage(delegate: s.uri.queryParameters['delegate']),
    ),
  ],
);
