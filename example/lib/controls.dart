import 'package:flutter/material.dart';

import 'editor.dart';

Future<void> replaceExport(
  BuildContext context,
  Editor editor,
  Future<void> Function() action, {
  bool exporting = false,
}) async {
  if (editor.hasUnsavedExport) {
    final proceed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('未保存の動画があります'),
        content: Text(
          exporting ? '書き出すと、前に変換した動画を置き換えます。' : '別の動画を開くと、変換した動画には戻れません。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('戻る'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(exporting ? '書き出す' : '保存せず進む'),
          ),
        ],
      ),
    );
    if (proceed != true || !context.mounted) return;
  }
  await action();
}

class ExportControls extends StatelessWidget {
  const ExportControls({
    super.key,
    required this.editor,
    required this.liveColor,
  });
  final bool liveColor;
  final Editor editor;
  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme;
    final source = editor.sourceSize;
    final strength = (editor.intensity * 100).round();
    final original = editor.look == Look.original;
    final inactive = editor.busy || editor.source == null;
    final compact = MediaQuery.textScalerOf(context).scale(14) > 19;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 1),
        if (editor.canRestore)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: editor.restoreExport,
              icon: const Icon(Icons.undo),
              label: const Text('前の書き出しに戻る'),
            ),
          ),
        Row(
          children: [
            Expanded(
              child: Wrap(
                spacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (editor.isSample)
                    Text(
                      'サンプル',
                      style: TextStyle(
                        color: color.onSurfaceVariant,
                        fontSize: 13,
                      ),
                    )
                  else
                    TextButton(
                      onPressed: inactive
                          ? null
                          : () => replaceExport(context, editor, editor.sample),
                      child: const Text('サンプルに戻す'),
                    ),
                  Text(
                    '${source.width.round()} × ${source.height.round()}',
                    semanticsLabel:
                        '元の動画 ${source.width.round()} × ${source.height.round()} ピクセル',
                    style: TextStyle(
                      color: color.onSurfaceVariant,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: '初期設定に戻す',
              icon: const Icon(Icons.restart_alt),
              onPressed: editor.canReset ? editor.reset : null,
            ),
          ],
        ),
        Semantics(
          label: '色合い',
          container: true,
          child: SegmentedButton<Look>(
            direction: compact ? Axis.vertical : Axis.horizontal,
            style: SegmentedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
              minimumSize: const Size(0, 48),
            ),
            segments: [
              for (final look in Look.values)
                ButtonSegment(value: look, label: Text(look.label)),
            ],
            selected: {editor.look},
            onSelectionChanged: inactive
                ? null
                : (values) => editor.setLook(values.single),
          ),
        ),

        if (!liveColor && editor.output == null && !original && strength > 0)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              '色は書き出し後に確認できます。',
              style: TextStyle(fontSize: 13, color: color.onSurfaceVariant),
            ),
          ),
        if (!original)
          Row(
            children: [
              const Text('強さ'),
              Expanded(
                child: Semantics(
                  label: '色の強さ',
                  child: Slider(
                    value: editor.intensity,
                    divisions: 100,
                    label: '$strength%',
                    onChanged: inactive ? null : editor.setStrength,
                    semanticFormatterCallback: (v) => '${(v * 100).round()}%',
                  ),
                ),
              ),
              Text(
                '$strength%',
                style: TextStyle(
                  color: color.primary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        const Divider(height: 24),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('左右反転', style: TextStyle(fontSize: 15)),
          value: editor.mirror,
          onChanged: inactive ? null : editor.setMirror,
        ),
        SizedBox(height: compact ? 10 : 2),
        if (editor.source != null)
          LayoutBuilder(
            builder: (context, box) {
              final selector = DropdownButtonHideUnderline(
                child: DropdownButton<int>(
                  isExpanded: true,
                  icon: const Icon(Icons.expand_more),
                  alignment: Alignment.centerRight,
                  borderRadius: BorderRadius.circular(12),
                  dropdownColor: color.surfaceContainer,
                  value: editor.side ?? editor.shortSide,
                  style: TextStyle(color: color.onSurface, fontSize: 15),
                  items: [
                    for (final side in {editor.shortSide, 1080, 720, 480, 320})
                      if (side <= editor.shortSide)
                        DropdownMenuItem(
                          value: side,
                          alignment: AlignmentDirectional.centerEnd,
                          child: Text(
                            '$side × $side px',
                            semanticsLabel: side == editor.shortSide
                                ? '$side × $side ピクセル、元の動画の短辺'
                                : null,
                          ),
                        ),
                  ],
                  onChanged: inactive
                      ? null
                      : (value) => editor.setSide(
                          value == editor.shortSide ? null : value,
                        ),
                ),
              );
              const label = Text('出力サイズ', style: TextStyle(fontSize: 15));
              if (compact || box.maxWidth < 300) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [label, selector],
                );
              }
              return Row(
                children: [
                  label,
                  const SizedBox(width: 8),
                  Expanded(child: selector),
                ],
              );
            },
          ),
        const SizedBox(height: 10),
      ],
    );
  }
}

class ExportAction extends StatelessWidget {
  const ExportAction({super.key, required this.editor});
  final Editor editor;

  @override
  Widget build(BuildContext context) {
    final busy = editor.busy;
    final exporting =
        editor.stage == Stage.exporting || editor.stage == Stage.canceling;
    final hasOutput = editor.output != null;
    final saving = editor.stage == Stage.saving;
    final progress = editor.progress;
    final scheme = Theme.of(context).colorScheme;
    final label = saving
        ? '保存中'
        : hasOutput
        ? editor.showsOutput
              ? '写真に保存'
              : '変換後を写真に保存'
        : '正方形で書き出す';
    final message = editor.message;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (message != null)
              Semantics(
                liveRegion: true,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    message,
                    style: TextStyle(color: scheme.onSurface, fontSize: 13),
                  ),
                ),
              ),
            if (exporting)
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          editor.stage == Stage.canceling
                              ? '中止しています'
                              : progress > 0
                              ? '書き出し中  ${(progress * 100).floor()}%'
                              : '書き出し中',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 8),
                        LinearProgressIndicator(
                          value: progress > 0 ? progress : null,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  TextButton(
                    onPressed: editor.stage == Stage.exporting
                        ? editor.cancel
                        : null,
                    child: const Text('中止'),
                  ),
                ],
              )
            else if (editor.source == null)
              FilledButton.icon(
                onPressed: busy ? null : editor.pick,
                icon: const Icon(Icons.video_library_outlined),
                label: Text(busy ? '読み込み中' : '動画を選ぶ'),
              )
            else if (editor.saved)
              Semantics(
                liveRegion: true,
                label: '写真に保存しました',
                excludeSemantics: true,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 54),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.check_circle_outline,
                        color: Color(0xff89c2c9),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '保存済み',
                        style: TextStyle(
                          color: scheme.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              FilledButton.icon(
                onPressed: busy
                    ? null
                    : hasOutput
                    ? editor.save
                    : () => replaceExport(
                        context,
                        editor,
                        editor.export,
                        exporting: true,
                      ),
                icon: Icon(
                  hasOutput
                      ? Icons.save_alt_rounded
                      : Icons.crop_square_rounded,
                ),
                label: Text(label),
              ),
          ],
        ),
      ),
    );
  }
}
