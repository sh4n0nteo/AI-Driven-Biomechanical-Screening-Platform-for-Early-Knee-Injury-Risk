import 'package:go_router/go_router.dart';

import '../design_system/tokens.dart';
import '../features/design_system_gallery/gallery_page.dart';

/// Route paths. Hash URLs (Flutter's web default) are kept so the static
/// build works on any file server without rewrite rules.
abstract final class Routes {
  static const home = '/';
  static const designSystem = '/design-system';
}

// Phase 1: only the gallery exists, so Home redirects to it. Phase 3 adds the
// shell and screens.
GoRouter buildRouter() => GoRouter(
  initialLocation: Routes.designSystem,
  routes: [
    GoRoute(path: Routes.home, redirect: (_, _) => Routes.designSystem),
    GoRoute(
      path: Routes.designSystem,
      builder: (_, state) => GalleryPage(
        initialAccent: AccentScheme.values.asNameMap()[state.uri.queryParameters['accent']],
        initialInstrument: switch (state.uri.queryParameters['details']) {
          'instrument' => true,
          'clean' => false,
          _ => null,
        },
      ),
    ),
  ],
);
