import 'dart:math' as math;

/// Number of output frames needed to display each source frame for its
/// [delaysMs] duration at [fps].
///
/// Video encoders produce constant-frame-rate output, so per-frame timing has
/// to be expressed by repeating each image. Every source frame is shown for
/// at least one output frame.
List<int> videoFrameRepeatCounts(List<int> delaysMs, double fps) {
  final framesPerMillisecond = fps / 1000.0;
  return [
    for (final delayMs in delaysMs)
      math.max(1, (delayMs * framesPerMillisecond).round()),
  ];
}
