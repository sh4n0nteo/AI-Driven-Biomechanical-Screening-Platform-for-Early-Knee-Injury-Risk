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
/// Along a run's flow (new screening, processing, results, report) the two
/// slide 12 px instead of rising: forward enters from the right, back from the
/// left (D-033). Every other move, nav-rail jumps included, is a fade-through.
///
/// [ownLeave]: the page fades itself out (the processing screen, which must
/// keep showing its own exit under the result, D-033).
Page<void> _page(BuildContext context, GoRouterState state, Widget child, {bool ownLeave = false}) {
  _moveTo(state.uri.path);
  return _transitionPage(context, state, child, ownLeave);
}

Page<void> _transitionPage(BuildContext context, GoRouterState state, Widget child, bool ownLeave) =>
    CustomTransitionPage(
      key: state.pageKey,
      child: child,
      // Zero under reduced motion, so no transition clock runs either.
      transitionDuration: context.motion(Motion.base),
      reverseTransitionDuration: Duration.zero,
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        if (context.reduceMotion) return child;
        final enter = animation.drive(
          CurveTween(curve: const Interval(routeHandover, 1, curve: Motion.standard)),
        );
        final leave = ownLeave
            ? kAlwaysDismissedAnimation
            : secondaryAnimation.drive(
                CurveTween(curve: const Interval(0, routeHandover, curve: Motion.exit)),
              );
        // Read when the transition builds: the direction of the latest move, which
        // is the one both the entering and the leaving page are animating.
        final dir = _flowStep;
        Offset at(double inT, double outT) => dir == 0
            ? Offset(0, (1 - inT) * Space.x2)
            : Offset(dir * Space.x3 * (1 - inT) - dir * Space.x3 * outT, 0);
        return FadeTransition(
          opacity: ReverseAnimation(leave),
          child: FadeTransition(
            opacity: enter,
            child: AnimatedBuilder(
              animation: Listenable.merge([enter, leave]),
              builder: (_, child) => Transform.translate(offset: at(enter.value, leave.value), child: child),
              child: child,
            ),
          ),
        );
      },
    );

/// A run's flow, in order (D-033); null off it.
int? _flowIndex(String path) => switch (path) {
  Routes.newScreening => 0,
  Routes.processing => 1,
  _ when path.startsWith('${Routes.results}/') => path.endsWith('/report') ? 3 : 2,
  _ => null,
};

String? _lastPath;

/// +1 forward along the flow, -1 back, 0 anything else (a fade-through).
int _flowStep = 0;

/// Records a move to [path] (called as its page is built; a rebuild of the
/// same page is not a move).
void _moveTo(String path) {
  if (path == _lastPath) return;
  final from = _lastPath == null ? null : _flowIndex(_lastPath!);
  final to = _flowIndex(path);
  _flowStep = from == null || to == null || from == to ? 0 : (to > from ? 1 : -1);
  _lastPath = path;
}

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
        GoRoute(path: Routes.home, pageBuilder: (c, s) => _page(c, s, const HomePage())),
        GoRoute(path: Routes.newScreening, pageBuilder: (c, s) => _page(c, s, const NewScreeningPage())),
        GoRoute(
          path: Routes.processing,
          pageBuilder: (c, s) => _page(c, s, const ProcessingPage(), ownLeave: true),
        ),
        GoRoute(
          path: '${Routes.results}/:id',
          pageBuilder: (c, s) {
            final fromRun = s.extra == Routes.fromRun;
            final page = ResultsPage(id: s.pathParameters['id']!, reveal: fromRun);
            if (fromRun) {
              _moveTo(s.uri.path);
              return _handOff(s, page);
            }
            return _page(c, s, page);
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
