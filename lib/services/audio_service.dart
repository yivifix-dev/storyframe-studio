import 'dart:async';
import 'dart:convert';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import 'audio_io_stub.dart' if (dart.library.io) 'audio_io_real.dart' as io_helper;

class RecordedAudioResult {
  final Uint8List bytes;
  final String mimeType;
  final String extension;
  final double durationSec;

  const RecordedAudioResult({
    required this.bytes,
    required this.mimeType,
    required this.extension,
    required this.durationSec,
  });
}

class StudioAudioService {
  AudioRecorder? _recorder;
  AudioPlayer? _player;

  String? _recordingSceneId;
  DateTime? _recordingStartedAt;
  String? _playingTrackId;
  StreamSubscription<void>? _completeSub;

  AudioRecorder _ensureRecorder() => _recorder ??= AudioRecorder();
  AudioPlayer _ensurePlayer() => _player ??= AudioPlayer();

  String? get recordingSceneId => _recordingSceneId;
  String? get playingTrackId => _playingTrackId;

  double get currentRecordingSeconds {
    if (_recordingStartedAt == null) return 0;
    return DateTime.now().difference(_recordingStartedAt!).inMilliseconds / 1000.0;
  }

  Future<bool> startRecording(String sceneId) async {
    final rec = _ensureRecorder();
    final hasPerm = await rec.hasPermission();
    if (!hasPerm) return false;

    String path = '';
    if (!kIsWeb) {
      final dir = await getTemporaryDirectory();
      path = '${dir.path}/sf_voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
    }

    final config = kIsWeb
        ? const RecordConfig(encoder: AudioEncoder.opus)
        : const RecordConfig(encoder: AudioEncoder.aacLc);

    await rec.start(config, path: path);
    _recordingSceneId = sceneId;
    _recordingStartedAt = DateTime.now();
    return true;
  }

  Future<RecordedAudioResult?> stopRecording() async {
    if (_recordingSceneId == null || _recorder == null) return null;
    final dur = currentRecordingSeconds;
    final path = await _recorder!.stop();
    _recordingSceneId = null;
    _recordingStartedAt = null;
    if (path == null || path.isEmpty) return null;

    Uint8List? bytes;
    if (kIsWeb) {
      final response = await http.get(Uri.parse(path));
      if (response.statusCode == 200) {
        bytes = response.bodyBytes;
      }
    } else {
      bytes = await io_helper.readFileBytes(path);
    }

    if (bytes == null || bytes.isEmpty) return null;
    return RecordedAudioResult(
      bytes: bytes,
      mimeType: kIsWeb ? 'audio/webm' : 'audio/mp4',
      extension: kIsWeb ? 'webm' : 'm4a',
      durationSec: dur < 0.5 ? 1.0 : double.parse(dur.toStringAsFixed(1)),
    );
  }

  Future<void> togglePlay({
    required String trackId,
    required String audioUrl,
    required VoidCallback onStateChanged,
  }) async {
    if (_playingTrackId == trackId) {
      await stopPlayback();
      onStateChanged();
      return;
    }

    await stopPlayback();
    final player = _ensurePlayer();
    _playingTrackId = trackId;
    onStateChanged();

    await _completeSub?.cancel();
    _completeSub = player.onPlayerComplete.listen((_) {
      _playingTrackId = null;
      onStateChanged();
    });

    try {
      if (audioUrl.startsWith('data:')) {
        final commaIdx = audioUrl.indexOf(',');
        if (commaIdx > 0) {
          final bytes = base64Decode(audioUrl.substring(commaIdx + 1));
          await player.play(BytesSource(bytes));
        }
      } else if (audioUrl.startsWith('http://') || audioUrl.startsWith('https://')) {
        await player.play(UrlSource(audioUrl));
      } else {
        _playingTrackId = null;
        onStateChanged();
      }
    } catch (_) {
      _playingTrackId = null;
      onStateChanged();
    }
  }

  Future<void> playRawUrl(String audioUrl) async {
    await stopPlayback();
    final player = _ensurePlayer();
    try {
      if (audioUrl.startsWith('data:')) {
        final commaIdx = audioUrl.indexOf(',');
        if (commaIdx > 0) {
          final bytes = base64Decode(audioUrl.substring(commaIdx + 1));
          await player.play(BytesSource(bytes));
        }
      } else if (audioUrl.startsWith('http://') || audioUrl.startsWith('https://')) {
        await player.play(UrlSource(audioUrl));
      }
    } catch (_) {}
  }

  Future<void> stopPlayback() async {
    _playingTrackId = null;
    if (_player == null) return;
    try {
      await _player!.stop();
    } catch (_) {}
  }

  void dispose() {
    _completeSub?.cancel();
    try {
      _player?.dispose();
    } catch (_) {}
    try {
      _recorder?.dispose();
    } catch (_) {}
  }
}
