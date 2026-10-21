import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../design_system/design_system.dart';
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

/// Screens change with a fade-through (D-031): the outgoing screen fades out
/// over the first 40% of Motion.base, then the incoming one fades in and
/// rises 8px. Flutter keeps the old page under the new one until the
/// transition ends, and shell pages are transparent, so without the fade-out
/// the two would show through each other. Transform and opacity only; under
/// reduced motion there is no transition at all.
Page<void> _page(BuildContext context, GoRouterState state, Widget child) => CustomTransitionPage(
  key: state.pageKey,
  child: child,
  // Zero under reduced motion, so no transition clock runs either.
  transitionDuration: context.motion(Motion.base),
  reverseTransitionDuration: Duration.zero,
  transitionsBuilder: (context, animation, secondaryAnimation, child) {
    if (context.reduceMotion) return child;
    final enter = animation.drive(CurveTween(curve: const Interval(_handover, 1, curve: Motion.standard)));
    final leave = secondaryAnimation.drive(
      CurveTween(curve: const Interval(0, _handover, curve: Motion.exit)),
    );
    return FadeTransition(
      opacity: ReverseAnimation(leave),
      child: FadeTransition(
        opacity: enter,
        child: AnimatedBuilder(
          animation: enter,
          builder: (_, child) =>
              Transform.translate(offset: Offset(0, (1 - enter.value) * Space.x2), child: child),
          child: child,
        ),
      ),
    );
  },
);

/// Where in a route transition the old screen is gone and the new one starts.
const double _handover = 0.4;

/// A run handing over to its result: the results screen reveals itself
/// (D-031), so the route adds nothing and the two never stack.
Page<void> _handOff(GoRouterState state, Widget child) => NoTransitionPage(key: state.pageKey, child: child);

GoRouter buildRouter() => GoRouter(
  initialLocation: Routes.home,
  routes: [
    ShellRoute(
      builder: (context, state, child) =>
          AppShell(location: state.uri.path, resultId: state.pathParameters['id'], child: child),
      routes: [
        GoRoute(path: Routes.home, pageBuilder: (c, s) => _page(c, s, const HomePage())),
        GoRoute(path: Routes.newScreening, pageBuilder: (c, s) => _page(c, s, const NewScreeningPage())),
        GoRoute(path: Routes.processing, pageBuilder: (c, s) => _page(c, s, const ProcessingPage())),
        GoRoute(
          path: '${Routes.results}/:id',
          pageBuilder: (c, s) {
            final fromRun = s.extra == Routes.fromRun;
            final page = ResultsPage(id: s.pathParameters['id']!, reveal: fromRun);
            return fromRun ? _handOff(s, page) : _page(c, s, page);
          },
        ),
        GoRoute(
          path: '${Routes.results}/:id/report',
          pageBuilder: (c, s) => _page(c, s, ReportPage(id: s.pathParameters['id']!)),
        ),
        GoRoute(path: Routes.session, pageBuilder: (c, s) => _page(c, s, const SessionPage())),
        GoRoute(path: Routes.methodology, pageBuilder: (c, s) => _page(c, s, const MethodologyPage())),
      ],
    ),
    GoRoute(path: Routes.designSystem, builder: (_, _) => const GalleryPage()),
    GoRoute(
      path: Routes.devPose,
      builder: (_, s) => PoseDevPage(delegate: s.uri.queryParameters['delegate']),
    ),
  ],
);
