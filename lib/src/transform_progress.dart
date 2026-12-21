/// An export finishes with [outputPath] or [error]. Progress can reach 1
/// before the file is ready.
class TransformProgress {
  final double progress;
  final String? outputPath;
  final Object? error;

  TransformProgress({required this.progress, this.outputPath, this.error});
}
