// ignore_for_file: avoid_web_libraries_in_flutter

import 'dart:typed_data';

import 'package:ffmpeg_wasm/ffmpeg_wasm.dart';
import 'package:flutter/foundation.dart' show debugPrint;

import 'video_export_timing.dart';

// ---------------------------------------------------------------------------
// ffmpeg.wasm instance — loading the WASM binary is expensive (~24 MB
// download + compilation), so it is kept for the duration of one export.
// The single-threaded core cannot reliably execute more than one command per
// loaded instance, so the instance is discarded after each encode and a fresh
// one is created for the next export.
//
// The single-threaded core is served from the app's own web/ffmpeg folder.
// It does not require SharedArrayBuffer, so GitHub Pages works without the
// Cross-Origin-Opener-Policy / Cross-Origin-Embedder-Policy headers.
// ---------------------------------------------------------------------------
FFmpeg? _ffmpeg;
String? _ffmpegLoadError;

Future<FFmpeg?> _getFfmpeg() async {
  if (_ffmpeg != null) return _ffmpeg;

  try {
    final corePath = Uri.base.resolve('ffmpeg/ffmpeg-core.js').toString();
    final ffmpeg = createFFmpeg(
      CreateFFmpegParam(log: false, corePath: corePath, mainName: 'main'),
    );
    await ffmpeg.load();
    _ffmpeg = ffmpeg;
    _ffmpegLoadError = null;
    return ffmpeg;
  } catch (e) {
    debugPrint('ffmpeg.wasm: failed to load — $e');
    _ffmpegLoadError = '$e';
    return null;
  }
}

void _releaseFfmpeg() {
  final ffmpeg = _ffmpeg;
  _ffmpeg = null;
  try {
    ffmpeg?.exit();
  } catch (e) {
    debugPrint('ffmpeg.wasm: failed to release — $e');
  }
}

// ---------------------------------------------------------------------------
// Public entry point
// ---------------------------------------------------------------------------

/// Web path: encodes PNG frames to MP4 video using ffmpeg.wasm.
///
/// Returns a record with `bytes` set on success, or `error` on failure.
Future<({Uint8List? bytes, String? error})> encodeVideoWeb(
  List<Uint8List> pngFrames,
  List<int> delaysMs,
  double fps,
) async {
  if (pngFrames.isEmpty) {
    return (bytes: null, error: 'No frames to encode.');
  }

  if (delaysMs.length != pngFrames.length) {
    return (bytes: null, error: 'Frame count and delay count do not match.');
  }

  final ffmpeg = await _getFfmpeg();
  if (ffmpeg == null) {
    final detail = _ffmpegLoadError ?? 'unknown reason';
    return (bytes: null, error: 'ffmpeg.wasm failed to load: $detail');
  }

  // Capture ffmpeg's own error output so we can surface it when something
  // goes wrong instead of just saying "empty file".
  final stderrLines = <String>[];
  ffmpeg.setLogger((logger) {
    if (logger.type == 'fferr') {
      stderrLines.add(logger.message);
    }
  });

  try {
    // Repeat each frame according to its display duration so the encoder
    // produces a constant-frame-rate video with the intended timing.
    final repeatCounts = videoFrameRepeatCounts(delaysMs, fps);
    final fileNames = <String>[];
    var outputFrameIndex = 0;
    for (var frameIndex = 0; frameIndex < pngFrames.length; frameIndex++) {
      for (
        var repetition = 0;
        repetition < repeatCounts[frameIndex];
        repetition++
      ) {
        outputFrameIndex++;
        final name = 'frame_${outputFrameIndex.toString().padLeft(4, '0')}.png';
        ffmpeg.writeFile(name, pngFrames[frameIndex]);
        fileNames.add(name);
      }
    }

    // Encode an image sequence → H.264 MP4.
    // `-vf pad=...` ensures even dimensions (required by libx264).
    // NOTE: runCommand splits by spaces and passes tokens directly to ffmpeg
    // (no shell).  Do NOT add shell-style quoting around filter arguments.
    final fpsValue = fps.toString();
    await ffmpeg.runCommand(
      '-y -framerate $fpsValue -i frame_%04d.png '
      '-c:v libx264 -pix_fmt yuv420p '
      '-vf pad=ceil(iw/2)*2:ceil(ih/2)*2 '
      '-r $fpsValue '
      'output.mp4',
    );

    // Read the output file.
    final output = ffmpeg.readFile('output.mp4');

    // Clean up MEMFS to free memory.
    for (final name in fileNames) {
      ffmpeg.unlink(name);
    }
    ffmpeg.unlink('output.mp4');

    if (output.isEmpty) {
      final detail = stderrLines.isNotEmpty
          ? stderrLines.join('; ')
          : 'ffmpeg produced no output (no stderr captured)';
      return (bytes: null, error: 'ffmpeg.wasm: $detail');
    }
    return (bytes: output, error: null);
  } catch (e, st) {
    debugPrint('ffmpeg.wasm encode error: $e\n$st');
    final detail = stderrLines.isNotEmpty
        ? '${stderrLines.join('; ')} ($e)'
        : '$e';
    return (bytes: null, error: 'ffmpeg.wasm: $detail');
  } finally {
    _releaseFfmpeg();
  }
}
