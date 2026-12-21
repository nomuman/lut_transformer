import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import 'controls.dart' show replaceExport;
import 'editor.dart';
import 'preview_lut.dart';

class VideoPreview extends StatelessWidget {
  const VideoPreview({super.key, required this.editor, required this.lut});
  final PreviewLut? lut;
  final Editor editor;

  @override
  Widget build(BuildContext context) {
    final player = editor.player;
    final palette = Theme.of(context).colorScheme;
    final side = editor.side ?? editor.shortSide;
    final source = editor.sourceSize;
    final compared = editor.output != null;
    final height = math.min(360.0, MediaQuery.sizeOf(context).height * .39);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (compared)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: false, label: Text('変換前')),
                ButtonSegment(value: true, label: Text('変換後')),
              ],
              selected: {editor.showsOutput},
              onSelectionChanged: editor.busy
                  ? null
                  : (values) => editor.compare(values.first),
            ),
          ),
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: ColoredBox(
            color: const Color(0xff080a0c),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: height),
              child: AspectRatio(
                aspectRatio: compared ? 1 : player?.value.aspectRatio ?? 16 / 9,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (player != null)
                      Center(
                        child: AspectRatio(
                          aspectRatio: compared ? 1 : player.value.aspectRatio,
                          child: GestureDetector(
                            onTap: editor.busy ? null : editor.playPause,
                            excludeFromSemantics: true,
                            child: _Frame(
                              player: player,
                              cut: compared,
                              lut: compared ? null : lut,
                              plan: editor.plan,
                              mirror: editor.mirror && !compared,
                            ),
                          ),
                        ),
                      ),
                    if (editor.stage == Stage.opening)
                      const Center(
                        child: CircularProgressIndicator(
                          semanticsLabel: '動画を開いています',
                        ),
                      ),
                    if (player == null && editor.stage == Stage.idle)
                      Center(
                        child: TextButton.icon(
                          onPressed: editor.sample,
                          icon: const Icon(Icons.replay),
                          label: const Text('サンプルを開く'),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (player != null) ...[
          _Transport(key: ObjectKey(player), editor: editor, player: player),
          Wrap(
            spacing: 10,
            runSpacing: 5,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                editor.isSample ? 'サンプル · 海沿いの電車' : '選択した動画',
                style: TextStyle(color: palette.onSurfaceVariant, fontSize: 13),
              ),
              Text(
                '${source.width.round()} × ${source.height.round()}  →  $side × $side',
                style: TextStyle(
                  color: palette.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  fontSize: 13,
                ),
              ),
              if (!editor.isSample)
                TextButton(
                  onPressed: editor.busy
                      ? null
                      : () => replaceExport(context, editor, editor.sample),
                  child: const Text('サンプルに戻す'),
                ),
            ],
          ),
        ],
        const SizedBox(height: 14),
      ],
    );
  }
}

class _Frame extends StatelessWidget {
  const _Frame({
    required this.player,
    required this.cut,
    required this.mirror,
    required this.lut,
    required this.plan,
  });
  final PreviewLut? lut;
  final ExportPlan plan;
  final VideoPlayerController player;
  final bool cut;
  final bool mirror;
  @override
  Widget build(BuildContext context) {
    Widget content = Transform.flip(flipX: mirror, child: VideoPlayer(player));
    final preview = lut;
    if (preview != null && plan.asset != null) {
      content = ImageFiltered(
        imageFilter: preview.filter(plan.look, plan.intensity),
        child: content,
      );
    }
    if (cut) {
      return ClipRect(
        child: FittedBox(
          fit: BoxFit.cover,
          child: SizedBox.fromSize(size: player.value.size, child: content),
        ),
      );
    }
    return CustomPaint(foregroundPainter: const _CropGuide(), child: content);
  }
}

class _CropGuide extends CustomPainter {
  const _CropGuide();
  @override
  void paint(Canvas canvas, Size size) {
    final frame = Offset.zero & size;
    final rect = Rect.fromCenter(
      center: frame.center,
      width: size.shortestSide,
      height: size.shortestSide,
    );
    final shade = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(frame)
      ..addRect(rect);
    canvas.drawPath(shade, Paint()..color = const Color(0x87000000));
    final outline = rect.deflate(1.5);
    canvas.drawRect(
      outline,
      Paint()
        ..color = const Color(0x88ffffff)
        ..style = PaintingStyle.stroke,
    );
    final corners = Paint()
      ..strokeWidth = 2.25
      ..color = Colors.white;
    for (final dx in [-1, 1]) {
      for (final dy in [-1, 1]) {
        final start =
            outline.center +
            Offset(dx * outline.width / 2, dy * outline.height / 2);
        canvas.drawLine(start, start - Offset(dx * 16, 0), corners);
        canvas.drawLine(start, start - Offset(0, dy * 16), corners);
      }
    }
  }

  @override
  bool shouldRepaint(_CropGuide oldDelegate) => false;
}

String playbackTime(Duration duration) {
  String two(int n) => n.toString().padLeft(2, '0');
  final hours = duration.inHours;
  final minutes = duration.inMinutes.remainder(60);
  final seconds = duration.inSeconds.remainder(60);
  return '${hours == 0 ? '' : '$hours:'}${two(minutes)}:${two(seconds)}';
}

class _Transport extends StatefulWidget {
  const _Transport({super.key, required this.editor, required this.player});
  final Editor editor;
  final VideoPlayerController player;
  @override
  State<_Transport> createState() => _TransportState();
}

class _TransportState extends State<_Transport> {
  double? dragging;

  @override
  Widget build(BuildContext context) {
    final editor = widget.editor;
    final color = Theme.of(context).colorScheme;
    return ValueListenableBuilder(
      valueListenable: widget.player,
      builder: (context, VideoPlayerValue value, child) {
        if (value.hasError) {
          return const Padding(
            padding: EdgeInsets.all(12),
            child: Text('再生できません。ほかの動画をお試しください。'),
          );
        }
        final end = math.max(1, value.duration.inMilliseconds);
        final current =
            dragging ?? value.position.inMilliseconds.clamp(0, end).toDouble();
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              IconButton(
                tooltip: value.isPlaying ? '一時停止' : '再生',
                onPressed: editor.busy ? null : editor.playPause,
                icon: Icon(
                  value.isPlaying
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                  size: 30,
                ),
              ),
              Expanded(
                child: Semantics(
                  label: '再生位置',
                  child: Slider(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 14,
                    ),
                    value: current,
                    max: end.toDouble(),
                    semanticFormatterCallback: (v) =>
                        playbackTime(Duration(milliseconds: v.round())),
                    onChangeStart: editor.busy
                        ? null
                        : (_) {
                            if (value.isPlaying) editor.playPause();
                          },
                    onChanged: editor.busy
                        ? null
                        : (v) => setState(() => dragging = v),
                    onChangeEnd: editor.busy
                        ? null
                        : (v) async {
                            await editor.seek(
                              Duration(milliseconds: v.round()),
                            );
                            if (mounted) setState(() => dragging = null);
                          },
                  ),
                ),
              ),
              const SizedBox(width: 4),
              _PlaybackTime(
                position: Duration(milliseconds: current.round()),
                duration: value.duration,
                color: color.onSurfaceVariant,
              ),
              IconButton(
                tooltip: editor.muted ? '音を出す' : '消音',
                onPressed: editor.busy ? null : editor.toggleSound,
                icon: Icon(
                  editor.muted
                      ? Icons.volume_off_outlined
                      : Icons.volume_up_outlined,
                  size: 21,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _PlaybackTime extends StatelessWidget {
  const _PlaybackTime({
    required this.position,
    required this.duration,
    required this.color,
  });
  final Duration position;
  final Duration duration;
  final Color color;
  @override
  Widget build(BuildContext context) {
    final compact =
        MediaQuery.sizeOf(context).width < 370 ||
        MediaQuery.textScalerOf(context).scale(12) > 16 ||
        duration.inHours > 0;
    return Text(
      compact
          ? playbackTime(position)
          : '${playbackTime(position)} / ${playbackTime(duration)}',
      semanticsLabel: '${playbackTime(duration)} のうち ${playbackTime(position)}',
      style: TextStyle(
        color: color,
        fontSize: 12,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}
