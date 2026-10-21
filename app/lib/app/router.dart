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
///
/// [ownLeave]: the page fades itself out (the processing screen, which must
/// keep showing its own exit under the result, D-033).
Page<void> _page(GoRouterState state, Widget child, {bool ownLeave = false}) => CustomTransitionPage(
  key: state.pageKey,
  child: child,
  transitionDuration: Motion.base,
  reverseTransitionDuration: Duration.zero,
  transitionsBuilder: (context, animation, secondaryAnimation, child) {
    if (context.reduceMotion) return child;
    final enter = animation.drive(CurveTween(curve: const Interval(routeHandover, 1, curve: Motion.standard)));
    final leave = ownLeave
        ? kAlwaysDismissedAnimation
        : secondaryAnimation.drive(CurveTween(curve: const Interval(0, routeHandover, curve: Motion.exit)));
    return FadeTransition(
      opacity: ReverseAnimation(leave),
      child: FadeTransition(
        opacity: enter,
        child: AnimatedBuilder(
          animation: enter,
          builder: (_, child) => Transform.translate(offset: Offset(0, (1 - enter.value) * Space.x2), child: child),
          child: child,
        ),
      ),
    );
  },
);

/// A run handing over to its result (D-033). The result arrives at 40% of the
/// processing screen's exit and reveals itself; this route adds no motion and
/// only keeps the processing screen mounted underneath for the rest of its
/// exit, so the two overlap rather than cut.
Page<void> _handOff(GoRouterState state, Widget child) => CustomTransitionPage(
  key: state.pageKey,
  child: child,
  transitionDuration: Motion.base * (1 - routeHandover),
  reverseTransitionDuration: Duration.zero,
  transitionsBuilder: (_, _, _, child) => child,
);

GoRouter buildRouter() => GoRouter(
  initialLocation: Routes.home,
  routes: [
    ShellRoute(
      builder: (context, state, child) =>
          AppShell(location: state.uri.path, resultId: state.pathParameters['id'], child: child),
      routes: [
        GoRoute(path: Routes.home, pageBuilder: (_, s) => _page(s, const HomePage())),
        GoRoute(path: Routes.newScreening, pageBuilder: (_, s) => _page(s, const NewScreeningPage())),
        GoRoute(path: Routes.processing, pageBuilder: (_, s) => _page(s, const ProcessingPage(), ownLeave: true)),
        GoRoute(
          path: '${Routes.results}/:id',
          pageBuilder: (_, s) {
            final fromRun = s.extra == Routes.fromRun;
            final page = ResultsPage(id: s.pathParameters['id']!, reveal: fromRun);
            return fromRun ? _handOff(s, page) : _page(s, page);
          },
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
