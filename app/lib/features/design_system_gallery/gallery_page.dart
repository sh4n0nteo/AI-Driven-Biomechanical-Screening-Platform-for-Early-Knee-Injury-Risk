import 'package:flutter/material.dart';

import '../../design_system/contrast.dart';
import '../../design_system/design_system.dart';
import '../../l10n/strings.dart';

enum _GalleryMode { light, dark, sideBySide }

/// /design-system: every token and component in every state, rendered from
/// the same tokens in light and dark. Used for review and thesis figures.
class GalleryPage extends StatefulWidget {
  const GalleryPage({super.key, this.initialAccent});

  /// From `/design-system?accent=steel`, so each variant has a shareable URL.
  final AccentScheme? initialAccent;

  @override
  State<GalleryPage> createState() => _GalleryPageState();
}

class _GalleryPageState extends State<GalleryPage> {
  _GalleryMode? _mode;
  late AccentScheme _accent = widget.initialAccent ?? appAccent;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final platformDark = Theme.of(context).brightness == Brightness.dark;
    final mode =
        _mode ??
        (width >= Layout.expanded
            ? _GalleryMode.sideBySide
            : (platformDark ? _GalleryMode.dark : _GalleryMode.light));

    Widget themed(ThemeData theme) => Theme(
      data: theme,
      child: Builder(
        builder: (context) => ColoredBox(color: context.palette.bg, child: const _GalleryContent()),
      ),
    );

    final body = switch (mode) {
      _GalleryMode.light => themed(AppTheme.light(_accent)),
      _GalleryMode.dark => themed(AppTheme.dark(_accent)),
      _GalleryMode.sideBySide => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: themed(AppTheme.light(_accent))),
          Expanded(child: themed(AppTheme.dark(_accent))),
        ],
      ),
    };

    final p = context.palette;
    return Scaffold(
      body: Column(
        children: [
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: p.surface,
              border: Border(bottom: BorderSide(color: p.border)),
            ),
            padding: const EdgeInsets.symmetric(horizontal: Space.x6, vertical: Space.x4),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              runSpacing: Space.x3,
              spacing: Space.x4,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(S.galleryTitle, style: TypeScale.h1.copyWith(color: p.textPrimary)),
                    const SizedBox(height: Space.x1),
                    Text(S.gallerySubtitle, style: TypeScale.body.copyWith(color: p.textSecondary)),
                    const SizedBox(height: Space.x2),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: Text(
                        '${S.galleryAccent}: ${switch (_accent) {
                          AccentScheme.monochrome => S.accentMonochromeNote,
                          AccentScheme.steel => S.accentSteelNote,
                          AccentScheme.orange => S.accentOrangeNote,
                        }}',
                        style: TypeScale.small.copyWith(color: p.textSecondary),
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: Space.x3,
                  runSpacing: Space.x2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const DemoDataPill(),
                    SegmentedControl<AccentScheme>(
                      options: AccentScheme.values,
                      selected: _accent,
                      onChanged: (a) => setState(() => _accent = a),
                      labelOf: (a) => switch (a) {
                        AccentScheme.monochrome => S.accentMonochrome,
                        AccentScheme.steel => S.accentSteel,
                        AccentScheme.orange => S.accentOrange,
                      },
                    ),
                    SegmentedControl<_GalleryMode>(
                      // Side by side needs room for two columns.
                      options: width >= Layout.compact
                          ? _GalleryMode.values
                          : const [_GalleryMode.light, _GalleryMode.dark],
                      selected: mode,
                      onChanged: (m) => setState(() => _mode = m),
                      labelOf: (m) => switch (m) {
                        _GalleryMode.light => S.themeLight,
                        _GalleryMode.dark => S.themeDark,
                        _GalleryMode.sideBySide => S.themeSideBySide,
                      },
                      iconOf: (m) => switch (m) {
                        _GalleryMode.light => AppIcons.sun,
                        _GalleryMode.dark => AppIcons.moon,
                        _GalleryMode.sideBySide => AppIcons.panel,
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(child: SingleChildScrollView(child: body)),
        ],
      ),
    );
  }
}

class _GalleryContent extends StatelessWidget {
  const _GalleryContent();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.all(Space.x6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Section(S.gallerySectionColour, _ColourSection()),
        _Section(S.gallerySectionType, _TypeSection()),
        _Section(S.gallerySectionSpacing, _SpacingSection()),
        _Section(S.gallerySectionIcons, _IconSection()),
        _Section(S.gallerySectionButtons, _ButtonSection()),
        _Section(S.gallerySectionChips, _ChipSection()),
        _Section(S.gallerySectionVerdict, _VerdictSection()),
        _Section(S.gallerySectionStats, _StatSection()),
        _Section(S.gallerySectionCards, _CardSection()),
        _Section(S.gallerySectionAttribution, _AttributionSection()),
        _Section(S.gallerySectionLess, _LessSection()),
        _Section(S.gallerySectionStepper, _StepperSection()),
        _Section(S.gallerySectionEmpty, _EmptySection()),
        _Section(S.gallerySectionFeedback, _FeedbackSection()),
        _Section(S.gallerySectionControls, _ControlSection()),
      ],
    ),
  );
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.child);

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Space.x8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: TypeScale.h2.copyWith(color: context.palette.textPrimary)),
        ),
        const SizedBox(height: Space.x3),
        child,
      ],
    ),
  );
}

/// Caption above a group of specimens.
class _Caption extends StatelessWidget {
  const _Caption(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Space.x2),
    child: SectionLabel(text),
  );
}

// -----------------------------------------------------------------------------
// Colour
// -----------------------------------------------------------------------------

class _ColourSection extends StatelessWidget {
  const _ColourSection();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _Caption(S.gallerySectionNeutrals),
          Wrap(
            spacing: Space.x3,
            runSpacing: Space.x3,
            children: [
              _Swatch('bg', p.bg),
              _Swatch('surface', p.surface),
              _Swatch('subtle', p.subtle),
              _Swatch('border', p.border),
              _Swatch('border-strong', p.borderStrong),
              _Swatch('text-primary', p.textPrimary, against: p.surface),
              _Swatch('text-secondary', p.textSecondary, against: p.surface),
              _Swatch('text-tertiary', p.textTertiary, against: p.surface),
            ],
          ),
          const SizedBox(height: Space.x5),
          const _Caption(S.gallerySectionBrand),
          Wrap(
            spacing: Space.x3,
            runSpacing: Space.x3,
            children: [
              _Swatch('ink', p.ink, against: p.surface),
              _Swatch('accent', p.accent, against: p.surface),
              _Swatch('accent-text', p.accentText, against: p.surface),
              _Swatch('accent-subtle', p.accentSubtle),
              _Swatch('focus-ring', p.focusRing, against: p.surface),
            ],
          ),
          const SizedBox(height: Space.x5),
          const _Caption(S.gallerySectionSemantic),
          Wrap(
            spacing: Space.x3,
            runSpacing: Space.x3,
            children: [
              _PairSwatch('elevated', p.elevatedFg, p.elevatedBg, p.elevatedBorder),
              _PairSwatch('typical', p.typicalFg, p.typicalBg, p.typicalBorder),
              _PairSwatch(
                'insufficient',
                p.insufficientFg,
                p.insufficientBg,
                p.insufficientBorder,
                dashed: true,
              ),
              _PairSwatch('system-error', p.errorFg, p.errorBg, p.errorBorder),
            ],
          ),
        ],
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch(this.name, this.color, {this.against});

  final String name;
  final Color color;

  /// When set, shows the contrast ratio of [color] on this background.
  final Color? against;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SizedBox(
      width: 112,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 40,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(Radii.control),
              border: Border.all(color: p.border),
            ),
          ),
          const SizedBox(height: Space.x1 + 2),
          Text(name, style: TypeScale.smallStrong.copyWith(color: p.textPrimary)),
          Text(hexOf(color), style: TypeScale.caption.tabular.copyWith(color: p.textSecondary)),
          if (against != null)
            Text(
              '${contrastRatio(color, against!).toStringAsFixed(1)}:1',
              style: TypeScale.caption.tabular.copyWith(color: p.textSecondary),
            ),
        ],
      ),
    );
  }
}

class _PairSwatch extends StatelessWidget {
  const _PairSwatch(this.name, this.fg, this.bg, this.border, {this.dashed = false});

  final String name;
  final Color fg;
  final Color bg;
  final Color border;
  final bool dashed;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final tile = Container(
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(Radii.control),
        border: dashed ? null : Border.all(color: border),
      ),
      child: Text(S.gallerySwatchSample, style: TypeScale.bodyStrong.copyWith(color: fg)),
    );
    return SizedBox(
      width: 148,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (dashed)
            CustomPaint(
              foregroundPainter: DashedBorderPainter(color: border),
              child: tile,
            )
          else
            tile,
          const SizedBox(height: Space.x1 + 2),
          Text(name, style: TypeScale.smallStrong.copyWith(color: p.textPrimary)),
          Text(
            '${hexOf(fg)} on ${hexOf(bg)}',
            style: TypeScale.caption.tabular.copyWith(color: p.textSecondary),
          ),
          Text(
            '${contrastRatio(fg, bg).toStringAsFixed(1)}:1',
            style: TypeScale.caption.tabular.copyWith(color: p.textSecondary),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Type, spacing, icons
// -----------------------------------------------------------------------------

class _TypeSection extends StatelessWidget {
  const _TypeSection();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final specimens = <(String, TextStyle, String)>[
      ('display', TypeScale.display, '32 / 40  600  -0.02em'),
      ('h1', TypeScale.h1, '24 / 32  600  -0.017em'),
      ('h2', TypeScale.h2, '20 / 28  600  -0.0125em'),
      ('title', TypeScale.title, '16 / 24  600'),
      ('body-large', TypeScale.bodyLarge, '16 / 24  400'),
      ('body', TypeScale.body, '14 / 20  400'),
      ('body-strong', TypeScale.bodyStrong, '14 / 20  500'),
      ('small', TypeScale.small, '13 / 18  400'),
      ('caption', TypeScale.caption, '12 / 16  400'),
      ('label', TypeScale.label, '12 / 16  500  +0.04em  uppercase'),
      ('mono', TypeScale.mono, '13 / 18  400  runtime panel only'),
    ];
    return AppCard(
      child: Column(
        children: [
          for (final (name, style, spec) in specimens)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: Space.x2),
              child: LayoutBuilder(
                builder: (context, c) {
                  final sample = Text(
                    name == 'label' ? S.galleryTypeSample.toUpperCase() : S.galleryTypeSample,
                    style: style.copyWith(color: p.textPrimary),
                  );
                  final meta = Text(
                    '$name  $spec',
                    style: TypeScale.caption.tabular.copyWith(color: p.textSecondary),
                  );
                  if (c.maxWidth < 560) {
                    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [meta, sample]);
                  }
                  return Row(
                    children: [
                      SizedBox(
                        width: 104,
                        child: Text(name, style: TypeScale.caption.copyWith(color: p.textSecondary)),
                      ),
                      Expanded(child: sample),
                      const SizedBox(width: Space.x3),
                      Text(spec, style: TypeScale.caption.tabular.copyWith(color: p.textSecondary)),
                    ],
                  );
                },
              ),
            ),
          const Divider(height: Space.x6),
          Row(
            children: [
              SizedBox(
                width: 104,
                child: Text(
                  S.galleryTabular,
                  style: TypeScale.caption.tabular.copyWith(color: p.textSecondary),
                ),
              ),
              const Expanded(
                child: Wrap(
                  spacing: Space.x6,
                  children: [
                    MeasureText(value: '11.1', unit: S.unitDegrees),
                    MeasureText(value: '24.3', unit: S.unitDegrees),
                    MeasureText(value: '38.0', unit: S.unitCm),
                    MeasureText(value: '148', unit: S.unitFrames),
                    MeasureText(value: '8.4', unit: S.unitSeconds),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SpacingSection extends StatelessWidget {
  const _SpacingSection();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    const steps = [
      Space.x1,
      Space.x2,
      Space.x3,
      Space.x4,
      Space.x5,
      Space.x6,
      Space.x8,
      Space.x10,
      Space.x12,
      Space.x16,
    ];
    return AppCard(
      child: Wrap(
        spacing: Space.x10,
        runSpacing: Space.x6,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final s in steps)
                Padding(
                  padding: const EdgeInsets.only(bottom: Space.x1 + 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 32,
                        child: Text(
                          s.toStringAsFixed(0),
                          style: TypeScale.caption.tabular.copyWith(color: p.textSecondary),
                        ),
                      ),
                      Container(width: s * 3, height: 8, color: p.accent.withValues(alpha: 0.7)),
                    ],
                  ),
                ),
            ],
          ),
          Wrap(
            spacing: 0,
            runSpacing: Space.x3,
            children: [
              for (final (label, r) in [
                (S.galleryRadiusControl, Radii.control),
                (S.galleryRadiusCard, Radii.card),
              ]) ...[
                Column(
                  children: [
                    Container(
                      width: 72,
                      height: 56,
                      decoration: BoxDecoration(
                        color: p.surface,
                        borderRadius: BorderRadius.circular(r),
                        border: Border.all(color: p.borderStrong),
                      ),
                    ),
                    const SizedBox(height: Space.x1 + 2),
                    Text(label, style: TypeScale.caption.tabular.copyWith(color: p.textSecondary)),
                  ],
                ),
                const SizedBox(width: Space.x4),
              ],
              Column(
                children: [
                  Container(
                    width: 72,
                    height: 56,
                    decoration: BoxDecoration(
                      color: p.surface,
                      borderRadius: BorderRadius.circular(Radii.card),
                      border: Border.all(color: p.border),
                      boxShadow: [BoxShadow(color: p.shadow, blurRadius: 16, offset: const Offset(0, 6))],
                    ),
                  ),
                  const SizedBox(height: Space.x1 + 2),
                  Text(
                    S.galleryOverlayShadow,
                    style: TypeScale.caption.tabular.copyWith(color: p.textSecondary),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _IconSection extends StatelessWidget {
  const _IconSection();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    const icons = <(String, IconData)>[
      ('home', AppIcons.home),
      ('new', AppIcons.newScreening),
      ('session', AppIcons.session),
      ('methodology', AppIcons.methodology),
      ('report', AppIcons.report),
      ('runtime', AppIcons.runtime),
      ('elevated', AppIcons.elevated),
      ('typical', AppIcons.typical),
      ('insufficient', AppIcons.insufficient),
      ('not measurable', AppIcons.lessNotMeasurable),
      ('on-device', AppIcons.onDevice),
      ('upload', AppIcons.upload),
      ('video', AppIcons.video),
      ('camera', AppIcons.camera),
      ('person', AppIcons.person),
      ('play', AppIcons.play),
      ('pause', AppIcons.pause),
      ('step back', AppIcons.stepBack),
      ('step fwd', AppIcons.stepForward),
      ('print', AppIcons.print),
      ('download', AppIcons.download),
      ('retry', AppIcons.retry),
      ('timer', AppIcons.timer),
      ('cpu', AppIcons.cpu),
    ];
    return AppCard(
      child: Wrap(
        spacing: Space.x2,
        runSpacing: Space.x4,
        children: [
          for (final (name, icon) in icons)
            SizedBox(
              width: 76,
              child: Column(
                children: [
                  Icon(icon, size: 20, color: p.textPrimary),
                  const SizedBox(height: Space.x1 + 2),
                  Text(
                    name,
                    style: TypeScale.caption.tabular.copyWith(color: p.textSecondary),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Components
// -----------------------------------------------------------------------------

/// Pins a button into a given interaction state so it can be reviewed
/// statically.
class _PinnedButton extends StatefulWidget {
  const _PinnedButton({required this.states, required this.builder});

  final Set<WidgetState> states;
  final Widget Function(WidgetStatesController) builder;

  @override
  State<_PinnedButton> createState() => _PinnedButtonState();
}

class _PinnedButtonState extends State<_PinnedButton> {
  final _controller = WidgetStatesController();

  @override
  void initState() {
    super.initState();
    // Applied after the button's own initState has reset its states.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      for (final s in widget.states) {
        _controller.update(s, true);
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(_controller);
}

class _ButtonSection extends StatelessWidget {
  const _ButtonSection();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget rowLabel(String t) => SizedBox(
      width: 88,
      child: Text(t, style: TypeScale.caption.tabular.copyWith(color: p.textSecondary)),
    );

    Widget variantRow(String name, AppButtonVariant v, {IconData? icon}) => Padding(
      padding: const EdgeInsets.only(bottom: Space.x3),
      child: Row(
        children: [
          rowLabel(name),
          Expanded(
            child: Wrap(
              spacing: Space.x3,
              runSpacing: Space.x2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                AppButton(label: S.startScreening, variant: v, leadingIcon: icon, onPressed: () {}),
                _PinnedButton(
                  states: const {WidgetState.hovered},
                  builder: (c) =>
                      AppButton(label: S.galleryHover, variant: v, onPressed: () {}, statesController: c),
                ),
                _PinnedButton(
                  states: const {WidgetState.focused},
                  builder: (c) =>
                      AppButton(label: S.galleryFocus, variant: v, onPressed: () {}, statesController: c),
                ),
                AppButton(label: S.galleryStateDisabled, variant: v, onPressed: null),
                AppButton(label: S.gallerySmall, variant: v, size: AppButtonSize.small, onPressed: () {}),
              ],
            ),
          ),
        ],
      ),
    );

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          variantRow(S.galleryPrimary, AppButtonVariant.primary, icon: AppIcons.newScreening),
          variantRow(S.gallerySecondary, AppButtonVariant.secondary, icon: AppIcons.upload),
          variantRow(S.galleryGhost, AppButtonVariant.ghost, icon: AppIcons.retry),
          Row(
            children: [
              rowLabel(S.galleryIcon),
              AppIconButton(icon: AppIcons.sun, tooltip: S.themeLight, onPressed: () {}),
              const SizedBox(width: Space.x2),
              AppIconButton(
                icon: AppIcons.runtime,
                tooltip: S.gallerySelected,
                selected: true,
                onPressed: () {},
              ),
              const SizedBox(width: Space.x2),
              const AppIconButton(icon: AppIcons.print, tooltip: S.galleryStateDisabled, onPressed: null),
            ],
          ),
        ],
      ),
    );
  }
}

class _ChipSection extends StatelessWidget {
  const _ChipSection();

  @override
  Widget build(BuildContext context) => AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: Space.x3,
          runSpacing: Space.x3,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const AppChip(label: S.captureTwoView, icon: AppIcons.camera),
            const AppChip(label: S.captureSingleView, icon: AppIcons.camera, tooltip: S.singleViewNote),
            AppChip(label: S.gallerySelectable, onTap: () {}),
            AppChip(label: S.gallerySelected, selected: true, onTap: () {}),
            const AppChip(label: S.lessEstimated, dense: true),
            const AppChip(label: S.illustrative, dense: true),
          ],
        ),
        const SizedBox(height: Space.x4),
        const Wrap(
          spacing: Space.x5,
          runSpacing: Space.x3,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            DemoDataPill(),
            OnDeviceBadge(),
            ShortcutHint(label: S.galleryKeyboard, keys: S.galleryKeysPlayer),
            ShortcutHint(keys: S.galleryKeysRuntime),
          ],
        ),
        const SizedBox(height: Space.x4),
        Wrap(
          spacing: Space.x6,
          runSpacing: Space.x3,
          children: [
            const ConfidenceBand(level: ConfidenceLevel.low),
            const ConfidenceBand(level: ConfidenceLevel.moderate),
            ConfidenceBand(level: ConfidenceLevel.high, scoreTooltip: S.calibratedScoreTooltip('0.81')),
          ],
        ),
      ],
    ),
  );
}

class _VerdictSection extends StatelessWidget {
  const _VerdictSection();

  @override
  Widget build(BuildContext context) => AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final size in VerdictBadgeSize.values) ...[
          Wrap(
            spacing: Space.x3,
            runSpacing: Space.x3,
            children: [for (final tone in RiskTone.values) VerdictBadge(tone: tone, size: size)],
          ),
          const SizedBox(height: Space.x4),
        ],
      ],
    ),
  );
}

class _StatSection extends StatelessWidget {
  const _StatSection();

  @override
  Widget build(BuildContext context) => const AppCard(
    child: Wrap(
      spacing: Space.x10,
      runSpacing: Space.x5,
      children: [
        Stat(
          label: S.sampleStatKneeFlexion,
          value: '18.6',
          unit: S.unitDegrees,
          caption: S.galleryStatCaption,
          size: StatSize.large,
        ),
        Stat(label: S.sampleStatFppa, value: '14.2', unit: S.unitDegrees, caption: 'Left'),
        Stat(label: S.sampleStatStance, value: '0.82', unit: S.unitShoulderWidth),
        Stat(label: S.sampleStatFrames, value: '148', unit: '/ 150'),
      ],
    ),
  );
}

class _CardSection extends StatelessWidget {
  const _CardSection();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final body = Text(S.galleryCardBody, style: TypeScale.body.copyWith(color: p.textSecondary));
    return LayoutBuilder(
      builder: (context, c) {
        final cards = [
          AppCard(title: S.galleryCardTitle, trailing: const OnDeviceBadge(), child: body),
          AppCard(tone: AppCardTone.subtle, title: S.galleryCardTitle, child: body),
          AppCard(title: S.galleryInteractive, onTap: () {}, child: body),
        ];
        if (c.maxWidth < 900) {
          return Column(
            children: [
              for (final card in cards)
                Padding(
                  padding: const EdgeInsets.only(bottom: Space.x3),
                  child: card,
                ),
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < cards.length; i++) ...[
              if (i > 0) const SizedBox(width: Space.x3),
              Expanded(child: cards[i]),
            ],
          ],
        );
      },
    );
  }
}

class _AttributionSection extends StatelessWidget {
  const _AttributionSection();

  @override
  Widget build(BuildContext context) {
    const rows = [
      (S.sampleDriverValgus, '14.2', '°', 0.62),
      (S.sampleDriverFlexion, '18.6', '°', 0.48),
      (S.sampleDriverStance, '0.82', '× shoulder', 0.31),
      (S.sampleDriverTrunk, '9.4', '°', -0.18),
    ];
    return AppCard(
      title: S.driversTitle,
      trailing: const AttributionLegend(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < rows.length; i++)
            AttributionRow(
              rank: i + 1,
              sentence: rows[i].$1,
              value: rows[i].$2,
              unit: rows[i].$3,
              attribution: rows[i].$4,
              maxAbsAttribution: 0.62,
              onTap: () {},
            ),
          const SizedBox(height: Space.x4),
          const _Caption(S.galleryNarrow),
          const SizedBox(
            width: 420,
            child: AttributionRow(
              sentence: S.sampleDriverValgus,
              value: '14.2',
              unit: S.unitDegrees,
              attribution: 0.62,
              maxAbsAttribution: 0.62,
            ),
          ),
        ],
      ),
    );
  }
}

class _LessSection extends StatelessWidget {
  const _LessSection();

  @override
  Widget build(BuildContext context) => AppCard(
    title: S.lessGroupInitialContact,
    subtitle: S.lessScoreLine(6),
    child: Column(
      children: [
        LessItemRow(
          number: 1,
          name: S.lessItems[0],
          state: LessRowState.flagged,
          points: 1,
          frame: 61,
          onTap: () {},
        ),
        LessItemRow(
          number: 5,
          name: S.lessItems[4],
          state: LessRowState.flagged,
          points: 1,
          frame: 61,
          onTap: () {},
          selected: true,
        ),
        LessItemRow(number: 3, name: S.lessItems[2], state: LessRowState.notFlagged, frame: 61, onTap: () {}),
        LessItemRow(number: 2, name: S.lessItems[1], state: LessRowState.notMeasurable),
        LessItemRow(
          number: 12,
          name: S.lessItems[11],
          state: LessRowState.notFlagged,
          estimated: true,
          frame: 79,
          onTap: () {},
        ),
        LessItemRow(
          number: 16,
          name: S.lessItems[15],
          state: LessRowState.flagged,
          points: 2,
          frame: 79,
          onTap: () {},
        ),
      ],
    ),
  );
}

class _StepperSection extends StatelessWidget {
  const _StepperSection();

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      const running = AppStepper(
        steps: [
          StepData(title: S.stageValidate, status: StepStatus.done, elapsedMs: 212),
          StepData(title: S.stagePose, status: StepStatus.done, elapsedMs: 5120),
          StepData(title: S.stageEvents, status: StepStatus.active, progress: 0.45),
          StepData(title: S.stageKinematics, status: StepStatus.pending),
          StepData(title: S.stageScore, status: StepStatus.pending),
          StepData(title: S.stageExplain, status: StepStatus.pending),
        ],
      );
      const failed = AppStepper(
        steps: [
          StepData(title: S.stageValidate, status: StepStatus.done, elapsedMs: 198),
          StepData(title: S.stagePose, status: StepStatus.failed, detail: S.galleryStepFailedDetail),
          StepData(title: S.stageEvents, status: StepStatus.pending),
        ],
      );
      final cards = [const AppCard(child: running), const AppCard(child: failed)];
      if (c.maxWidth < 640) {
        return Column(
          children: [
            cards[0],
            const SizedBox(height: Space.x3),
            cards[1],
          ],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: cards[0]),
          const SizedBox(width: Space.x3),
          Expanded(child: cards[1]),
        ],
      );
    },
  );
}

class _EmptySection extends StatelessWidget {
  const _EmptySection();

  @override
  Widget build(BuildContext context) => EmptyState(
    icon: AppIcons.session,
    title: S.emptySessionTitle,
    body: S.emptySessionBody,
    action: AppButton.primary(label: S.startScreening, leadingIcon: AppIcons.newScreening, onPressed: () {}),
  );
}

class _FeedbackSection extends StatelessWidget {
  const _FeedbackSection();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Disclaimer(),
      const SizedBox(height: Space.x3),
      const Callout(tone: CalloutTone.info, body: S.galleryInfoBody),
      const SizedBox(height: Space.x3),
      Callout(
        tone: CalloutTone.systemError,
        title: S.gallerySystemError,
        body: S.gallerySystemErrorBody,
        actions: [
          AppButton(
            label: S.tryAgain,
            leadingIcon: AppIcons.retry,
            size: AppButtonSize.small,
            onPressed: () {},
          ),
          AppButton.ghost(label: S.useDemoTrial, size: AppButtonSize.small, onPressed: () {}),
        ],
      ),
      const SizedBox(height: Space.x3),
      const InlineBanner(text: S.sessionNotSaved),
      const SizedBox(height: Space.x3),
      const AppCard(
        title: S.galleryStateLoading,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SkeletonBox(width: 220, height: 20),
            SizedBox(height: Space.x3),
            SkeletonBox(height: 12),
            SizedBox(height: Space.x2),
            SkeletonBox(height: 12),
            SizedBox(height: Space.x2),
            SkeletonBox(width: 280, height: 12),
            SizedBox(height: Space.x4),
            SkeletonBox(height: 120, radius: Radii.card),
          ],
        ),
      ),
    ],
  );
}

class _ControlSection extends StatefulWidget {
  const _ControlSection();

  @override
  State<_ControlSection> createState() => _ControlSectionState();
}

class _ControlSectionState extends State<_ControlSection> {
  bool _twoView = true;

  @override
  Widget build(BuildContext context) => AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SegmentedControl<bool>(
          options: const [true, false],
          selected: _twoView,
          onChanged: (v) => setState(() => _twoView = v),
          labelOf: (v) => v ? S.captureTwoView : S.captureSingleView,
          iconOf: (_) => AppIcons.camera,
        ),
        const SizedBox(height: Space.x4),
        const SizedBox(
          width: 320,
          child: TextField(decoration: InputDecoration(hintText: S.galleryTrialLabelHint)),
        ),
      ],
    ),
  );
}
