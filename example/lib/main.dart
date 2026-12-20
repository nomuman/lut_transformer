import 'dart:async';

import 'package:flutter/material.dart';

import 'controls.dart';
import 'editor.dart';
import 'preview.dart';

void main() => runApp(const LutExample());

const _canvas = Color(0xff121416);
const _accent = Color(0xffffb574);

class LutExample extends StatelessWidget {
  const LutExample({super.key, this.media});
  final LocalMedia? media;

  @override
  Widget build(BuildContext context) {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: _accent,
          brightness: Brightness.dark,
        ).copyWith(
          primary: _accent,
          onPrimary: const Color(0xff291704),
          surface: _canvas,
          onSurface: const Color(0xfff5f5f2),
          onSurfaceVariant: const Color(0xffb9bdc2),
          surfaceContainer: const Color(0xff222629),
          outline: const Color(0xff767b80),
          outlineVariant: const Color(0xff363b40),
        );
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'LUT Transformer',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: scheme,
        scaffoldBackgroundColor: _canvas,
        splashFactory: InkRipple.splashFactory,
        dividerColor: scheme.outlineVariant,
        sliderTheme: const SliderThemeData(
          trackHeight: 3,
          thumbShape: RoundSliderThumbShape(enabledThumbRadius: 8),
          overlayShape: RoundSliderOverlayShape(overlayRadius: 20),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 54),
            textStyle: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        ),
      ),
      home: _Workspace(media: media ?? LocalMedia()),
    );
  }
}

class _Workspace extends StatefulWidget {
  const _Workspace({required this.media});
  final LocalMedia media;
  @override
  State<_Workspace> createState() => _WorkspaceState();
}

class _WorkspaceState extends State<_Workspace> {
  late final Editor editor;
  final scroll = ScrollController();
  late final AppLifecycleListener lifecycle;
  bool wasShowingOutput = false;

  @override
  void initState() {
    super.initState();
    editor = Editor(widget.media)..addListener(_changed);
    lifecycle = AppLifecycleListener(
      onInactive: () {
        if (editor.player?.value.isPlaying ?? false) {
          unawaited(editor.playPause());
        }
      },
    );
    unawaited(editor.start());
  }

  void _changed() {
    if (!mounted) return;
    if (editor.showsOutput && !wasShowingOutput && scroll.hasClients) {
      scroll.jumpTo(0);
    }
    wasShowingOutput = editor.showsOutput;
    setState(() {});
  }

  @override
  void dispose() {
    lifecycle.dispose();
    editor.removeListener(_changed);
    editor.dispose();
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 760;
    final source = VideoPreview(editor: editor);
    final controls = ExportControls(editor: editor);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: wide ? 1080 : 580),
            child: Column(
              children: [
                _Header(editor: editor),
                Expanded(
                  child: SingleChildScrollView(
                    controller: scroll,
                    padding: EdgeInsets.symmetric(
                      horizontal: wide ? 28 : 18,
                      vertical: 8,
                    ),
                    child: wide
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(flex: 6, child: source),
                              const SizedBox(width: 32),
                              Expanded(flex: 5, child: controls),
                            ],
                          )
                        : Column(children: [source, controls]),
                  ),
                ),
                ExportAction(editor: editor),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.editor});
  final Editor editor;
  @override
  Widget build(BuildContext context) {
    final compact =
        MediaQuery.sizeOf(context).width < 365 ||
        MediaQuery.textScalerOf(context).scale(16) > 20;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 6, 9, 6),
      child: Row(
        children: [
          const _Mark(),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'LUT Transformer',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: compact ? 17 : 20,
                letterSpacing: -.6,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (compact)
            IconButton(
              tooltip: '動画を選ぶ',
              onPressed: editor.busy ? null : editor.pick,
              icon: const Icon(Icons.video_library_outlined),
            )
          else
            TextButton.icon(
              onPressed: editor.busy ? null : editor.pick,
              icon: const Icon(Icons.video_library_outlined, size: 20),
              label: const Text('動画を選ぶ'),
            ),
        ],
      ),
    );
  }
}

class _Mark extends StatelessWidget {
  const _Mark();
  @override
  Widget build(BuildContext context) {
    return Transform(
      transform: Matrix4.skewX(-.19),
      alignment: Alignment.center,
      child: Row(
        children: [
          for (final color in const [
            Color(0xff89c2c9),
            Color(0xfff7edcd),
            _accent,
          ])
            Container(
              width: 6,
              height: 21,
              margin: const EdgeInsets.only(right: 2),
              color: color,
            ),
        ],
      ),
    );
  }
}
