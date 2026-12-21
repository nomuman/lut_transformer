import 'package:flutter/material.dart';

import 'editor.dart';

class ExportControls extends StatelessWidget {
  const ExportControls({super.key, required this.editor});
  final Editor editor;
  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme;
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
              child: Text(
                '色合い',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            TextButton(
              onPressed: editor.canReset ? editor.reset : null,
              child: const Text('初期設定に戻す'),
            ),
          ],
        ),
        if (compact)
          for (final look in Look.values)
            _Option(look: look, editor: editor, enabled: !inactive)
        else
          Row(
            children: [
              for (final look in Look.values) ...[
                if (look != Look.values.first) const SizedBox(width: 7),
                Expanded(
                  child: _Option(
                    look: look,
                    editor: editor,
                    enabled: !inactive,
                  ),
                ),
              ],
            ],
          ),
        Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 8),
          child: Text(
            editor.output != null
                ? '色合いを変えると、もう一度書き出せます。'
                : original || strength == 0
                ? '元の色で書き出します。'
                : '色は書き出し後に確認できます。',
            style: TextStyle(fontSize: 13, color: color.onSurfaceVariant),
          ),
        ),
        if (!original)
          Row(
            children: [
              const Text('強さ'),
              Expanded(
                child: Slider(
                  value: editor.intensity,
                  divisions: 100,
                  label: '$strength%',
                  onChanged: inactive ? null : editor.setStrength,
                  semanticFormatterCallback: (v) => '${(v * 100).round()}%',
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
        Row(
          children: [
            const Expanded(child: Text('左右反転', style: TextStyle(fontSize: 15))),
            Switch(
              value: editor.mirror,
              onChanged: inactive ? null : editor.setMirror,
            ),
          ],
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
                            side == editor.shortSide
                                ? '短辺のまま（$side px）'
                                : '$side × $side px',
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

class _Option extends StatelessWidget {
  const _Option({
    required this.look,
    required this.editor,
    required this.enabled,
  });
  final Look look;
  final Editor editor;
  final bool enabled;
  @override
  Widget build(BuildContext context) {
    final selected = editor.look == look;
    final scheme = Theme.of(context).colorScheme;
    final swatch = switch (look) {
      Look.coast => const [
        Color(0xffffe3a3),
        Color(0xffeb9051),
        Color(0xff147682),
      ],
      Look.mono => const [
        Color(0xfff0f2f2),
        Color(0xffa0a4a7),
        Color(0xff53575a),
      ],
      Look.original => const [
        Color(0xff9aceda),
        Color(0xfff5ce97),
        Color(0xffbc5030),
      ],
    };
    return Semantics(
      selected: selected,
      button: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Material(
          color: selected ? const Color(0xff3a2c22) : scheme.surfaceContainer,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(9),
            side: BorderSide(
              color: selected ? scheme.primary : scheme.outlineVariant,
              width: selected ? 1.5 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: enabled ? () => editor.setLook(look) : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ClipOval(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final color in swatch)
                          ColoredBox(
                            color: color,
                            child: const SizedBox(width: 9, height: 27),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    look.label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected ? scheme.primary : scheme.onSurface,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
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
        ? '写真に保存'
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
                    : editor.export,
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
