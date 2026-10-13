import 'package:flutter/material.dart';

import '../../design_system/design_system.dart';
import '../../domain/domain.dart';
import '../../l10n/strings.dart';
import 'clip_source.dart';
import 'webcam.dart';

/// Records the front view with the device camera: permission, live preview,
/// a 3 s countdown, recording (stops at the maximum clip length), then
/// "Use this clip". The camera is released when the panel goes away.
class WebcamPanel extends StatefulWidget {
  const WebcamPanel({super.key, required this.twoView, required this.onUse, required this.onUploadInstead});

  /// Two-view capture still needs the side view uploaded.
  final bool twoView;
  final ValueChanged<PickedClip> onUse;
  final VoidCallback onUploadInstead;

  @override
  State<WebcamPanel> createState() => _WebcamPanelState();
}

class _WebcamPanelState extends State<WebcamPanel> {
  late final WebcamRecorder _cam = createWebcamRecorder()..addListener(_changed);

  void _changed() => setState(() {});

  @override
  void dispose() {
    _cam
      ..removeListener(_changed)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final status = _cam.status;

    if (status == WebcamStatus.denied || status == WebcamStatus.unavailable) {
      final denied = status == WebcamStatus.denied;
      return EmptyState(
        icon: AppIcons.cameraOff,
        title: denied ? S.webcamDeniedTitle : S.webcamUnavailableTitle,
        body: denied ? S.webcamDeniedBody : S.webcamUnavailableBody,
        action: Wrap(
          spacing: Space.x3,
          runSpacing: Space.x2,
          alignment: WrapAlignment.center,
          children: [
            if (denied) AppButton(label: S.tryAgain, leadingIcon: AppIcons.retry, onPressed: _cam.open),
            AppButton.primary(
              label: S.webcamUploadInstead,
              leadingIcon: AppIcons.upload,
              onPressed: widget.onUploadInstead,
            ),
          ],
        ),
      );
    }

    final showPreview = status != WebcamStatus.idle && status != WebcamStatus.requesting;
    final clip = _cam.clip;
    final secs = (_cam.elapsed.inMilliseconds / 1000).toStringAsFixed(1);

    final preview = AspectRatio(
      aspectRatio: 16 / 9,
      child: Container(
        decoration: BoxDecoration(
          color: p.subtle,
          border: Border.all(color: p.border),
          borderRadius: BorderRadius.circular(Radii.control),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (showPreview)
              HtmlElementView(viewType: _cam.viewType)
            else
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(AppIcons.camera, size: 28, color: p.textSecondary),
                    const SizedBox(height: Space.x2),
                    Text(
                      status == WebcamStatus.requesting ? S.webcamRequesting : S.webcamFraming,
                      style: TypeScale.small.copyWith(color: p.textSecondary),
                    ),
                  ],
                ),
              ),
            if (status == WebcamStatus.countdown)
              Center(
                child: Container(
                  width: 96,
                  height: 96,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: p.overlayScrim, shape: BoxShape.circle),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      '${_cam.countdown}',
                      style: TypeScale.display.tabular.copyWith(color: p.inverseText, fontSize: 48),
                    ),
                  ),
                ),
              ),
            if (status == WebcamStatus.recording)
              Positioned(
                left: Space.x3,
                top: Space.x3,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: Space.x2, vertical: Space.x1),
                  color: p.inverseBg,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(color: p.inverseText, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: Space.x2),
                      Text(
                        '${S.webcamRecDot} $secs s',
                        style: TypeScale.monoLabel.tabular.copyWith(color: p.inverseText),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );

    final controls = switch (status) {
      WebcamStatus.idle || WebcamStatus.requesting => [
        AppButton.primary(
          label: S.webcamTurnOn,
          leadingIcon: AppIcons.camera,
          onPressed: status == WebcamStatus.requesting ? null : _cam.open,
        ),
      ],
      WebcamStatus.live => [
        AppButton.primary(label: S.webcamRecord, leadingIcon: AppIcons.play, onPressed: _cam.record),
        AppButton.ghost(label: S.webcamTurnOff, leadingIcon: AppIcons.cameraOff, onPressed: _cam.close),
      ],
      WebcamStatus.countdown => [AppButton(label: S.webcamCancelCountdown, onPressed: _cam.stop)],
      WebcamStatus.recording => [
        AppButton.primary(label: S.webcamStop, leadingIcon: AppIcons.pause, onPressed: _cam.stop),
        Text(S.webcamRecording(secs), style: TypeScale.small.tabular.copyWith(color: p.textSecondary)),
      ],
      WebcamStatus.recorded => [
        AppButton.primary(
          label: S.webcamUseClip,
          leadingIcon: AppIcons.check,
          onPressed: clip == null
              ? null
              : () {
                  widget.onUse(clip);
                  _cam.close();
                },
        ),
        AppButton(label: S.webcamRecordAgain, leadingIcon: AppIcons.retry, onPressed: _cam.discard),
      ],
      WebcamStatus.denied || WebcamStatus.unavailable => const <Widget>[],
    };

    String detail(PickedClip c) => [
      if (c.width != null && c.height != null) ' · ${c.width}×${c.height}',
      if (c.fps != null) ' · ${c.fps!.round()} ${S.unitFps}',
    ].join();

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (status == WebcamStatus.idle) ...[
            Text(S.webcamIdleTitle, style: TypeScale.title.copyWith(color: p.textPrimary)),
            const SizedBox(height: Space.x1),
            Text(S.webcamIdleBody, style: TypeScale.body.copyWith(color: p.textSecondary)),
            const SizedBox(height: Space.x4),
          ],
          ConstrainedBox(constraints: const BoxConstraints(maxWidth: 720), child: preview),
          const SizedBox(height: Space.x4),
          if (status == WebcamStatus.recorded && clip != null) ...[
            Row(
              children: [
                Icon(AppIcons.film, size: 16, color: p.textSecondary),
                const SizedBox(width: Space.x2),
                Expanded(
                  child: Text(
                    S.webcamClipReady(clip.durationSeconds?.toStringAsFixed(1) ?? secs, detail(clip)),
                    style: TypeScale.body.tabular.copyWith(color: p.textPrimary),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Space.x3),
          ],
          Wrap(
            spacing: Space.x3,
            runSpacing: Space.x2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: controls,
          ),
          const SizedBox(height: Space.x3),
          Text(
            S.webcamMaxNote(maxClipSeconds.round()),
            style: TypeScale.caption.copyWith(color: p.textSecondary),
          ),
          if (widget.twoView) ...[const SizedBox(height: Space.x4), const Callout(body: S.webcamTwoViewNote)],
          const SizedBox(height: Space.x4),
          const InlineBanner(text: S.webcamPrivacy),
        ],
      ),
    );
  }
}
