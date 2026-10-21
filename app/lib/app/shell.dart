import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../design_system/design_system.dart';
import '../domain/domain.dart';
import '../features/run/run_controller.dart';
import '../features/runtime/runtime_drawer.dart';
import '../features/shared/presentation.dart';
import '../l10n/strings.dart';
import 'routes.dart';
import 'session.dart';
import 'theme_mode.dart';

class _NavItem {
  const _NavItem(this.label, this.icon, this.path);

  final String label;
  final IconData icon;
  final String path;
}

const _navItems = [
  _NavItem(S.navHome, AppIcons.home, Routes.home),
  _NavItem(S.navNewScreening, AppIcons.newScreening, Routes.newScreening),
  _NavItem(S.navSession, AppIcons.session, Routes.session),
  _NavItem(S.navMethodology, AppIcons.methodology, Routes.methodology),
];

/// Persistent frame around every screen: nav rail, top bar, backdrop, and
/// the Runtime details drawer (Ctrl/Cmd + . from anywhere).
class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.location, required this.child, this.resultId});

  final String location;
  final String? resultId;

  /// The nav rail's sliding active indicator (tests find it by this).
  static const navIndicatorKey = ValueKey('nav-indicator');
  final Widget child;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  final _scaffold = GlobalKey<ScaffoldState>();

  void _toggleRuntime() {
    final s = _scaffold.currentState;
    if (s == null) return;
    s.isEndDrawerOpen ? s.closeEndDrawer() : s.openEndDrawer();
  }

  @override
  Widget build(BuildContext context) {
    final location = widget.location;
    final resultId = widget.resultId;
    final child = widget.child;
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < Layout.compact;
    final wide = width >= Layout.expanded;
    final p = context.palette;

    final content = Column(
      children: [
        _TopBar(location: location, resultId: resultId, showMenu: compact, onRuntime: _toggleRuntime),
        Expanded(
          child: Stack(
            children: [
              const Positioned.fill(child: PageBackdrop()),
              child,
            ],
          ),
        ),
      ],
    );

    // Ctrl + . (Cmd + . on macOS) toggles the drawer. Bound here so it works
    // whichever control has focus, the player included.
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.period, control: true): _toggleRuntime,
        const SingleActivator(LogicalKeyboardKey.period, meta: true): _toggleRuntime,
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          key: _scaffold,
          backgroundColor: p.bg,
          drawer: compact ? Drawer(child: _NavList(location: location, wide: true, inDrawer: true)) : null,
          endDrawer: const RuntimeDrawer(),
          body: compact
              ? content
              : Row(
                  children: [
                    _NavList(location: location, wide: wide),
                    Expanded(child: content),
                  ],
                ),
        ),
      ),
    );
  }
}

class _ProductMark extends StatelessWidget {
  const _ProductMark({required this.showName});

  final bool showName;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(color: p.accent, borderRadius: BorderRadius.circular(Radii.control)),
          child: Icon(AppIcons.activity, size: 15, color: p.onAccent),
        ),
        if (showName) ...[
          const SizedBox(width: Space.x2 + 2),
          Text(S.productName, style: TypeScale.bodyStrong.copyWith(color: p.textPrimary)),
        ],
      ],
    );
  }
}

class _NavList extends StatelessWidget {
  const _NavList({required this.location, required this.wide, this.inDrawer = false});

  final String location;
  final bool wide;
  final bool inDrawer;

  bool _selected(String path) => path == Routes.home ? location == Routes.home : location.startsWith(path);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      width: wide ? Layout.navRailWide : Layout.navRailNarrow,
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(right: BorderSide(color: p.border)),
      ),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: Layout.topBarHeight,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: wide ? Space.x5 : 0),
                child: Align(
                  alignment: wide ? Alignment.centerLeft : Alignment.center,
                  child: _ProductMark(showName: wide),
                ),
              ),
            ),
            Divider(color: p.border),
            const SizedBox(height: Space.x3),
            Stack(
              children: [
                // One active indicator that slides to the selected item
                // (D-033), rather than each item fading its own in and out.
                if (_navItems.indexWhere((i) => _selected(i.path)) case final at when at >= 0)
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(end: at.toDouble()),
                      duration: context.motion(Motion.base),
                      curve: Motion.standard,
                      builder: (_, i, child) =>
                          Transform.translate(offset: Offset(0, i * _NavButton.pitch), child: child),
                      child: Container(
                        key: AppShell.navIndicatorKey,
                        height: _NavButton.height,
                        margin: EdgeInsets.symmetric(horizontal: _NavButton.inset(wide), vertical: 2),
                        child: CustomPaint(
                          foregroundPainter: AccentBarPainter(color: p.accentText),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: p.subtle,
                              borderRadius: BorderRadius.circular(Radii.control),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final item in _navItems)
                      _NavButton(
                        item: item,
                        wide: wide,
                        selected: _selected(item.path),
                        onTap: () {
                          if (inDrawer) {
                            Navigator.of(context).pop();
                          }
                          context.go(item.path);
                        },
                      ),
                  ],
                ),
              ],
            ),
            const Spacer(),
            if (wide)
              Padding(
                padding: const EdgeInsets.all(Space.x5),
                child: Text(S.privacyStatement, style: TypeScale.caption.copyWith(color: p.textSecondary)),
              ),
          ],
        ),
      ),
    );
  }
}

class _NavButton extends StatefulWidget {
  const _NavButton({required this.item, required this.wide, required this.selected, required this.onTap});

  final _NavItem item;
  final bool wide;
  final bool selected;
  final VoidCallback onTap;

  static const double height = 36;

  /// One item's height plus its vertical margins: the indicator's step.
  static const double pitch = height + 4;
  static double inset(bool wide) => wide ? Space.x3 : Space.x3 - 2;

  @override
  State<_NavButton> createState() => _NavButtonState();
}

class _NavButtonState extends State<_NavButton> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final active = widget.selected;
    final fg = active || _hovered ? p.textPrimary : p.textSecondary;
    // The selected fill and accent bar are the rail's sliding indicator.
    Widget tile = AnimatedContainer(
      duration: context.motion(Motion.fast),
      height: _NavButton.height,
      margin: EdgeInsets.symmetric(horizontal: _NavButton.inset(widget.wide), vertical: 2),
      padding: EdgeInsets.symmetric(horizontal: widget.wide ? Space.x3 : 0),
      decoration: BoxDecoration(
        color: !active && _hovered ? p.subtle : Colors.transparent,
        borderRadius: BorderRadius.circular(Radii.control),
        border: Border.all(color: _focused ? p.focusRing : Colors.transparent, width: Borders.focusRing),
      ),
      child: Row(
        mainAxisAlignment: widget.wide ? MainAxisAlignment.start : MainAxisAlignment.center,
        children: [
          Icon(widget.item.icon, size: 18, color: fg),
          if (widget.wide) ...[
            const SizedBox(width: Space.x3),
            Text(
              widget.item.label,
              style: (active ? TypeScale.bodyStrong : TypeScale.body).copyWith(color: fg),
            ),
          ],
        ],
      ),
    );
    tile = FocusableActionDetector(
      mouseCursor: SystemMouseCursors.click,
      onShowHoverHighlight: (v) => setState(() => _hovered = v),
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onTap())},
      child: GestureDetector(onTap: widget.onTap, child: tile),
    );
    // One announcement: the label stands in for the tile's own text, which
    // would otherwise be read again ("Session Session").
    tile = Semantics(
      button: true,
      selected: active,
      label: widget.item.label,
      excludeSemantics: true,
      child: tile,
    );
    return widget.wide ? tile : Tooltip(message: widget.item.label, child: tile);
  }
}

class _TopBar extends ConsumerWidget {
  const _TopBar({
    required this.location,
    required this.resultId,
    required this.showMenu,
    required this.onRuntime,
  });

  final String location;
  final String? resultId;
  final bool showMenu;
  final VoidCallback onRuntime;

  String _title() {
    if (location.startsWith(Routes.newScreening)) return S.newTitle;
    if (location.startsWith(Routes.processing)) return S.processingTitle;
    if (location.startsWith(Routes.session)) return S.navSession;
    if (location.startsWith(Routes.methodology)) return S.navMethodology;
    return S.navHome;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final result = resultId == null ? null : ref.watch(sessionProvider.notifier).byId(resultId!);
    // Per run (D-027 1): only a demo result, or a demo run in progress, is demo data.
    final run = ref.watch(runControllerProvider);
    final isDemo =
        result?.provenance.isDemo ?? (location.startsWith(Routes.processing) && (run?.input.isDemo ?? false));
    final compact = MediaQuery.sizeOf(context).width < Layout.compact;

    return Container(
      height: Layout.topBarHeight,
      padding: const EdgeInsets.symmetric(horizontal: Space.x4),
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(bottom: BorderSide(color: p.border)),
      ),
      child: Row(
        children: [
          if (showMenu) ...[
            AppIconButton(
              icon: AppIcons.menu,
              tooltip: S.navMenu,
              onPressed: () => Scaffold.of(context).openDrawer(),
            ),
            const SizedBox(width: Space.x2),
          ],
          Expanded(
            child: result == null
                ? Text(_title(), style: TypeScale.bodyStrong.copyWith(color: p.textPrimary))
                : Row(
                    children: [
                      Flexible(
                        child: Text(
                          '${S.trialContext(result.id)} · ${trialLabel(result)}',
                          style: TypeScale.bodyStrong.copyWith(color: p.textPrimary),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (!compact) ...[
                        const SizedBox(width: Space.x3),
                        AppChip(
                          label: S.captureName(result.config),
                          icon: AppIcons.camera,
                          tooltip: result.config == CaptureConfig.singleViewFrontal ? S.singleViewNote : null,
                        ),
                      ],
                    ],
                  ),
          ),
          // The results page's main action, beside the trial it belongs to.
          // Too narrow on a phone: there the results page shows it instead.
          if (result != null && !compact && !location.endsWith('/report')) ...[
            AppButton(
              label: S.reportOpen,
              leadingIcon: AppIcons.report,
              size: AppButtonSize.small,
              onPressed: () => context.go(Routes.reportFor(result.id)),
            ),
            const SizedBox(width: Space.x3),
          ],
          if (isDemo) ...[const DemoDataPill(), const SizedBox(width: Space.x3)],
          if (!compact) ...[const OnDeviceBadge(), const SizedBox(width: Space.x3)],
          AppIconButton(
            icon: AppIcons.runtime,
            tooltip: S.runtimeTooltip(S.runtimeShortcut),
            onPressed: onRuntime,
          ),
          const SizedBox(width: Space.x1),
          AppIconButton(
            icon: Theme.of(context).brightness == Brightness.dark ? AppIcons.sun : AppIcons.moon,
            tooltip: S.toggleTheme,
            onPressed: () => ref.read(themeModeProvider.notifier).toggle(Theme.of(context).brightness),
          ),
        ],
      ),
    );
  }
}

/// Standard scrolling page body: max content width, gutters, and a
/// transparent background so the shell's backdrop shows behind it.
class ShellPage extends StatelessWidget {
  const ShellPage({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final gutter = width < Layout.compact ? Space.x4 : Space.x8;
    return SingleChildScrollView(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: Layout.contentMaxWidth),
          child: Padding(padding: EdgeInsets.fromLTRB(gutter, Space.x8, gutter, Space.x12), child: child),
        ),
      ),
    );
  }
}
