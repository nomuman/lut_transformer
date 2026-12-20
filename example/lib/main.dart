import 'dart:io';
import 'package:flutter/material.dart';
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:lut_transformer/lut_transformer.dart';
import 'package:image_picker/image_picker.dart';
import 'package:saver_gallery/saver_gallery.dart';
import 'package:video_player/video_player.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  String _platformVersion = 'Unknown';
  XFile? _pickedVideoFile;
  File? _transformedVideoFile;
  VideoPlayerController? _videoPlayerController;
  double _currentProgress = 0.0;
  String? _progressMessage;
  bool _isProcessing = false;
  String? _errorMessage;
  bool _isDownloading = false;
  String? _downloadMessage;
  bool _flipHorizontally = false;
  double _lutIntensity = 1.0;

  @override
  void initState() {
    super.initState();
    _initPlatformState();
  }

  @override
  void dispose() {
    _videoPlayerController?.dispose();
    super.dispose();
  }

  Future<void> _initPlatformState() async {
    String platformVersion;
    try {
      platformVersion =
          await LutTransformer.getPlatformVersion() ??
          'Unknown platform version';
    } on PlatformException {
      platformVersion = 'Failed to get platform version.';
    }

    if (!mounted) return;

    setState(() {
      _platformVersion = platformVersion;
    });
  }

  Future<void> _pickVideo() async {
    setState(() {
      _pickedVideoFile = null;
      _transformedVideoFile = null;
      _videoPlayerController?.dispose();
      _videoPlayerController = null;
      _errorMessage = null;
      _progressMessage = null;
      _currentProgress = 0.0;
      _downloadMessage = null;
    });

    final ImagePicker picker = ImagePicker();
    final video = await picker.pickVideo(source: ImageSource.gallery);

    if (mounted && video != null) {
      setState(() {
        _pickedVideoFile = video;
      });
      _initializeVideoPlayer(File(video.path));
    }
  }

  Future<void> _transformVideo() async {
    if (_pickedVideoFile == null) {
      setState(() {
        _errorMessage = '動画が選択されていません。';
      });
      return;
    }

    setState(() {
      _isProcessing = true;
      _transformedVideoFile = null;
      _videoPlayerController?.dispose();
      _videoPlayerController = null;
      _errorMessage = null;
      _progressMessage = '準備中...';
      _currentProgress = 0.0;
      _downloadMessage = null;
    });

    try {
      final stream = LutTransformer.transformVideo(
        File(_pickedVideoFile!.path),
        lutAsset: 'assets/luts/sample.cube',
        lutIntensity: _lutIntensity,
        flipHorizontally: _flipHorizontally,
      );

      await for (final event in stream) {
        if (!mounted) return;
        setState(() {
          _currentProgress = event.progress;
          if (event.error != null) {
            _errorMessage = '動画の加工中にエラーが発生しました: ${event.error!}';
            _progressMessage = 'エラーが発生しました';
            _isProcessing = false;
          } else if (event.outputPath != null) {
            _transformedVideoFile = File(event.outputPath!);
            _progressMessage = '加工が完了しました！';
            _isProcessing = false;
            _initializeVideoPlayer(File(event.outputPath!));
          } else {
            _progressMessage =
                '動画を加工中... (${(_currentProgress * 100).toStringAsFixed(0)}%)';
          }
        });
        if (event.error != null || event.outputPath != null) {
          break;
        }
      }
    } on PlatformException catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = '動画の加工に失敗しました: ${e.message}';
        _isProcessing = false;
        _progressMessage = 'エラーが発生しました';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isProcessing = false;
        _errorMessage = '予期せぬエラーが発生しました: $e';
        _progressMessage = 'エラーが発生しました';
      });
    }
  }

  Future<void> _downloadVideo() async {
    if (_transformedVideoFile == null) {
      setState(() {
        _downloadMessage = 'ダウンロードする加工済み動画がありません。';
      });
      return;
    }

    setState(() {
      _isDownloading = true;
      _downloadMessage = null;
    });

    try {
      final result = await SaverGallery.saveFile(
        filePath: _transformedVideoFile!.path,
        fileName: 'transformed_${DateTime.now().millisecondsSinceEpoch}.mp4',
        skipIfExists: false,
      );
      if (!mounted) return;
      if (result.isSuccess) {
        setState(() {
          _downloadMessage = '動画をギャラリーに保存しました。';
        });
      } else {
        setState(() {
          _downloadMessage = '動画の保存に失敗しました。';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _downloadMessage = '動画の保存中にエラーが発生しました: $e';
      });
    } finally {
      if (mounted) setState(() => _isDownloading = false);
    }
  }

  Future<void> _initializeVideoPlayer(File videoFile) async {
    final player = VideoPlayerController.file(videoFile);
    _videoPlayerController = player;
    try {
      await player.initialize();
      if (!mounted || player != _videoPlayerController) return;
      setState(() {});
      await player.play();
    } catch (_) {
      if (!mounted || player != _videoPlayerController) return;
      setState(() => _errorMessage = 'この動画を再生できませんでした。');
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        appBar: AppBar(title: const Text('LUT Transformer Example')),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Running on: $_platformVersion\n',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 20),
              _buildVideoSelectionSection(),
              const SizedBox(height: 20),
              _buildVideoTransformationSection(),
              const SizedBox(height: 20),
              _buildVideoPlayerSection(),
              if (_errorMessage != null)
                Padding(
                  padding: const EdgeInsets.only(top: 20),
                  child: Text(
                    'エラー: $_errorMessage',
                    style: const TextStyle(color: Colors.red),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildVideoSelectionSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('1. 動画を選択', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 10),
        ElevatedButton(
          onPressed: _isProcessing || _isDownloading ? null : _pickVideo,
          child: const Text('動画を選択'),
        ),
        if (_pickedVideoFile != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text('選択された動画: ${_pickedVideoFile!.path.split('/').last}'),
          ),
      ],
    );
  }

  Widget _buildVideoTransformationSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('2. 動画を加工', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 10),
        Row(
          children: [
            ElevatedButton(
              onPressed:
                  _pickedVideoFile != null && !_isProcessing && !_isDownloading
                  ? _transformVideo
                  : null,
              child: _isProcessing
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2.0,
                      ),
                    )
                  : const Text('動画を加工 (LUT適用)'),
            ),
            const SizedBox(width: 10),
            Text('左右反転:'),
            Switch(
              value: _flipHorizontally,
              onChanged: (value) {
                setState(() {
                  _flipHorizontally = value;
                });
              },
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text('LUT強度: ${(_lutIntensity * 100).toStringAsFixed(0)}%'),
        Slider(
          value: _lutIntensity,
          min: 0.0,
          max: 1.0,
          divisions: 100,
          label: '${(_lutIntensity * 100).toStringAsFixed(0)}%',
          onChanged: (double value) {
            setState(() {
              _lutIntensity = value;
            });
          },
        ),
        if (_isProcessing)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Column(
              children: [
                LinearProgressIndicator(value: _currentProgress),
                const SizedBox(height: 5),
                Text(_progressMessage ?? '動画を加工中...'),
              ],
            ),
          ),
        if (_transformedVideoFile != null) ...[
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              '加工済み動画: ${_transformedVideoFile!.path.split('/').last}',
            ),
          ),
          const SizedBox(height: 10),
          _buildDownloadButton(),
        ],
        if (_downloadMessage != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(_downloadMessage!),
          ),
      ],
    );
  }

  Widget _buildDownloadButton() {
    return ElevatedButton(
      onPressed: _transformedVideoFile != null && !_isDownloading
          ? _downloadVideo
          : null,
      child: _isDownloading
          ? const CircularProgressIndicator(color: Colors.white)
          : const Text('加工済み動画をダウンロード'),
    );
  }

  Widget _buildVideoPlayerSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('3. 動画を再生', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 10),
        if (_videoPlayerController != null &&
            _videoPlayerController!.value.isInitialized)
          AspectRatio(
            aspectRatio: _videoPlayerController!.value.aspectRatio,
            child: VideoPlayer(_videoPlayerController!),
          )
        else if (_pickedVideoFile != null || _transformedVideoFile != null)
          const Center(child: CircularProgressIndicator())
        else
          const Text('動画を再生するには、まず動画を選択して加工してください。'),
      ],
    );
  }
}
