{{flutter_js}}
{{flutter_build_config}}

// Hard rule 1: zero third-party requests at runtime.
// The engine fetches fallback fonts for glyphs the bundled fonts lack, by
// default from Google's font CDN. Pointing it at a same-origin path means a
// missing glyph can never leave this origin (and the CSP blocks it anyway).
_flutter.loader.load({
  config: {
    fontFallbackBaseUrl: 'assets/fallback-fonts/',
  },
});
