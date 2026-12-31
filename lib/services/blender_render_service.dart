import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/storyboard_models.dart';
import 'blender_io_stub.dart'
    if (dart.library.io) 'blender_io_real.dart' as blender_io;

export 'blender_io_stub.dart'
    if (dart.library.io) 'blender_io_real.dart' show BlenderExecResult;

class BlenderConfig {
  final String executablePath;
  final String engine; // 'auto' | 'eevee' | 'cycles'
  final String quality; // 'fast' | 'medium' | 'high'
  final int fps;
  final String outputDir;
  final String detectedVersion;

  const BlenderConfig({
    this.executablePath = '',
    this.engine = 'auto',
    this.quality = 'fast',
    this.fps = 24,
    this.outputDir = '',
    this.detectedVersion = '',
  });

  bool get isReady =>
      executablePath.trim().isNotEmpty && detectedVersion.trim().isNotEmpty;

  BlenderConfig copyWith({
    String? executablePath,
    String? engine,
    String? quality,
    int? fps,
    String? outputDir,
    String? detectedVersion,
  }) {
    return BlenderConfig(
      executablePath: executablePath ?? this.executablePath,
      engine: engine ?? this.engine,
      quality: quality ?? this.quality,
      fps: fps ?? this.fps,
      outputDir: outputDir ?? this.outputDir,
      detectedVersion: detectedVersion ?? this.detectedVersion,
    );
  }
}

class BlenderRenderProgress {
  final bool active;
  final String mode; // 'preview' | 'video' | 'episode' | 'blend_only'
  final String jobTitle;
  final String phase; // 'starting' | 'scene' | 'assembling'
  final int currentScene;
  final int totalScenes;
  final String sceneTitle;
  final int currentFrame;
  final int totalFrames;
  final bool isPaused;
  final bool isCancelling;
  final int activeElapsedSeconds;
  final String lastLogLine;

  const BlenderRenderProgress({
    this.active = false,
    this.mode = '',
    this.jobTitle = '',
    this.phase = 'starting',
    this.currentScene = 0,
    this.totalScenes = 1,
    this.sceneTitle = '',
    this.currentFrame = 0,
    this.totalFrames = 0,
    this.isPaused = false,
    this.isCancelling = false,
    this.activeElapsedSeconds = 0,
    this.lastLogLine = '',
  });

  double? get fraction {
    if (!active) return null;
    if (mode == 'episode') {
      final totSc = totalScenes > 0 ? totalScenes : 1;
      if (phase == 'starting') return 0.02;
      if (phase == 'assembling') {
        final asmFrac =
            totalFrames > 0 ? (currentFrame / totalFrames).clamp(0.0, 1.0) : 0.0;
        return (0.92 + asmFrac * 0.08).clamp(0.0, 1.0);
      }
      final scIdx = (currentScene - 1).clamp(0, totSc);
      final frameFrac =
          totalFrames > 0 ? (currentFrame / totalFrames).clamp(0.0, 1.0) : 0.0;
      return (((scIdx + frameFrac) / totSc) * 0.92).clamp(0.02, 0.92);
    }
    if (mode == 'video') {
      if (totalFrames <= 0) return null;
      return (currentFrame / totalFrames).clamp(0.0, 1.0);
    }
    if (mode == 'preview') {
      if (phase == 'starting') return null;
      return currentFrame > 0 ? 0.95 : 0.35;
    }
    return null;
  }

  int get percent => ((fraction ?? 0.0) * 100).round().clamp(0, 100);

  int? get etaSeconds {
    final f = fraction;
    if (!active || f == null || f < 0.03 || activeElapsedSeconds < 3) {
      return null;
    }
    if (f >= 0.995) return 0;
    final totalEst = activeElapsedSeconds / f;
    return (totalEst - activeElapsedSeconds).round().clamp(0, 36000);
  }

  static String formatClock(int seconds) {
    final s = seconds < 0 ? 0 : seconds;
    final h = s ~/ 3600;
    final m = (s % 3600) ~/ 60;
    final rem = s % 60;
    final mm = m.toString().padLeft(2, '0');
    final ss = rem.toString().padLeft(2, '0');
    if (h > 0) {
      return '$h:$mm:$ss';
    }
    return '$mm:$ss';
  }

  String get stageLabel {
    if (isCancelling) return 'Cancelando proceso de Blender...';
    if (isPaused) {
      if (mode == 'episode' && phase == 'assembling') {
        return 'Pausado · Ensamblando MP4 ($currentFrame/$totalFrames frames)';
      }
      if (currentScene > 0 && totalScenes > 1) {
        return 'Pausado · Escena $currentScene/$totalScenes (Frame $currentFrame/$totalFrames)';
      }
      if (totalFrames > 0) {
        return 'Pausado · Frame $currentFrame/$totalFrames';
      }
      return 'Pausado · CPU libre';
    }
    if (phase == 'starting') {
      return mode == 'episode'
          ? 'Iniciando Blender y preparando $totalScenes escenas...'
          : 'Iniciando Blender 3D...';
    }
    if (phase == 'assembling') {
      return totalFrames > 0
          ? 'Ensamblando episodio MP4 final · Frame $currentFrame/$totalFrames'
          : 'Ensamblando clips en el MP4 final...';
    }
    final titleSuffix = sceneTitle.isNotEmpty ? ' ("$sceneTitle")' : '';
    if (mode == 'episode') {
      final framePart =
          totalFrames > 0 ? ' · Frame $currentFrame/$totalFrames' : '';
      return 'Escena $currentScene/$totalScenes$titleSuffix$framePart';
    }
    if (mode == 'video') {
      return totalFrames > 0
          ? 'Renderizando clip$titleSuffix · Frame $currentFrame/$totalFrames'
          : 'Renderizando clip$titleSuffix...';
    }
    return 'Renderizando preview PNG$titleSuffix...';
  }

  BlenderRenderProgress copyWith({
    bool? active,
    String? mode,
    String? jobTitle,
    String? phase,
    int? currentScene,
    int? totalScenes,
    String? sceneTitle,
    int? currentFrame,
    int? totalFrames,
    bool? isPaused,
    bool? isCancelling,
    int? activeElapsedSeconds,
    String? lastLogLine,
  }) {
    return BlenderRenderProgress(
      active: active ?? this.active,
      mode: mode ?? this.mode,
      jobTitle: jobTitle ?? this.jobTitle,
      phase: phase ?? this.phase,
      currentScene: currentScene ?? this.currentScene,
      totalScenes: totalScenes ?? this.totalScenes,
      sceneTitle: sceneTitle ?? this.sceneTitle,
      currentFrame: currentFrame ?? this.currentFrame,
      totalFrames: totalFrames ?? this.totalFrames,
      isPaused: isPaused ?? this.isPaused,
      isCancelling: isCancelling ?? this.isCancelling,
      activeElapsedSeconds: activeElapsedSeconds ?? this.activeElapsedSeconds,
      lastLogLine: lastLogLine ?? this.lastLogLine,
    );
  }

  /// Parses structured `STORYFRAME_PROGRESS|...` lines or native Blender `Fra:N` output.
  BlenderRenderProgress applyOutputLine(String rawLine) {
    final line = rawLine.trim();
    if (line.isEmpty) return this;

    if (line.startsWith('STORYFRAME_PROGRESS|')) {
      final kv = <String, String>{};
      for (final token in line.split('|').skip(1)) {
        final eq = token.indexOf('=');
        if (eq > 0) {
          kv[token.substring(0, eq).trim()] = token.substring(eq + 1).trim();
        }
      }
      final p = kv['phase'] ?? '';
      final sc = int.tryParse(kv['scene'] ?? '') ?? currentScene;
      final totSc = int.tryParse(kv['total_scenes'] ?? '') ?? totalScenes;
      final fr = int.tryParse(kv['frame'] ?? '');
      final totFr = int.tryParse(kv['total_frames'] ?? '') ?? totalFrames;
      final title = kv['title'] ?? sceneTitle;

      if (p == 'scene_start') {
        return copyWith(
          phase: 'scene',
          currentScene: sc,
          totalScenes: totSc > 0 ? totSc : totalScenes,
          sceneTitle: title,
          currentFrame: 0,
          totalFrames: totFr,
          lastLogLine: line,
        );
      }
      if (p == 'frame') {
        return copyWith(
          phase: 'scene',
          currentScene: sc,
          totalScenes: totSc > 0 ? totSc : totalScenes,
          currentFrame: fr ?? currentFrame,
          totalFrames: totFr > 0 ? totFr : totalFrames,
          lastLogLine: line,
        );
      }
      if (p == 'assembling') {
        return copyWith(
          phase: 'assembling',
          currentScene: totSc > 0 ? totSc : totalScenes,
          totalScenes: totSc > 0 ? totSc : totalScenes,
          currentFrame: 0,
          totalFrames: totFr,
          lastLogLine: line,
        );
      }
      if (p == 'assembling_frame') {
        return copyWith(
          phase: 'assembling',
          currentFrame: fr ?? currentFrame,
          totalFrames: totFr > 0 ? totFr : totalFrames,
          lastLogLine: line,
        );
      }
    }

    // Fallback: native Blender stdout line e.g. "Fra:45 Mem:128.4M ..."
    final fraMatch = RegExp(r'\bFra:(\d+)\b').firstMatch(line);
    if (fraMatch != null) {
      final fNum = int.tryParse(fraMatch.group(1) ?? '');
      if (fNum != null && totalFrames > 0) {
        final clamped = fNum.clamp(0, totalFrames);
        if (clamped >= currentFrame) {
          return copyWith(currentFrame: clamped, lastLogLine: line);
        }
      }
    }

    return this;
  }
}

class BlenderRenderService extends ChangeNotifier {
  static const _kExeKey = 'storyframe_blender_exe_v1';
  static const _kEngineKey = 'storyframe_blender_engine_v1';
  static const _kQualityKey = 'storyframe_blender_quality_v1';
  static const _kFpsKey = 'storyframe_blender_fps_v1';
  static const _kOutDirKey = 'storyframe_blender_outdir_v1';

  BlenderConfig _config = const BlenderConfig();
  final Set<String> _renderingSceneIds = {};
  bool _isRenderingEpisode = false;
  bool _isInstallingBlender = false;
  String _lastStatusMessage = '';
  String? _lastRenderedVideoPath;
  BlenderRenderProgress _progress = const BlenderRenderProgress();
  final blender_io.BlenderProcessControl _processControl =
      blender_io.BlenderProcessControl();
  Timer? _elapsedTimer;

  BlenderConfig get config => _config;
  bool get isDesktopSupported => blender_io.isBlenderDesktopSupported;
  bool get isWindows => blender_io.isWindowsPlatform;
  bool get isRenderingEpisode => _isRenderingEpisode;
  bool get isInstallingBlender => _isInstallingBlender;
  bool get isAnyRendering => _renderingSceneIds.isNotEmpty || _isRenderingEpisode;
  String get lastStatusMessage => _lastStatusMessage;
  String? get lastRenderedVideoPath => _lastRenderedVideoPath;
  BlenderRenderProgress get progress => _progress;
  bool get isPaused => _progress.isPaused;
  bool get canPauseResume => _progress.active && _processControl.isActive;

  bool isSceneRendering(String sceneId) => _renderingSceneIds.contains(sceneId);

  void _startProgress({
    required String mode,
    required String jobTitle,
    int totalScenes = 1,
    int totalFrames = 0,
    String sceneTitle = '',
  }) {
    _elapsedTimer?.cancel();
    _progress = BlenderRenderProgress(
      active: true,
      mode: mode,
      jobTitle: jobTitle,
      phase: 'starting',
      currentScene: totalScenes > 0 ? 1 : 0,
      totalScenes: totalScenes,
      sceneTitle: sceneTitle,
      currentFrame: 0,
      totalFrames: totalFrames,
      isPaused: false,
      isCancelling: false,
      activeElapsedSeconds: 0,
    );
    _elapsedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_progress.active && !_progress.isPaused) {
        _progress = _progress.copyWith(
          activeElapsedSeconds: _progress.activeElapsedSeconds + 1,
        );
        notifyListeners();
      }
    });
    notifyListeners();
  }

  void _handleBlenderOutputLine(String line) {
    final next = _progress.applyOutputLine(line);
    if (!identical(next, _progress)) {
      _progress = next;
      _lastStatusMessage = _progress.stageLabel;
      notifyListeners();
    }
  }

  void _stopProgress() {
    _elapsedTimer?.cancel();
    _elapsedTimer = null;
    _progress = const BlenderRenderProgress();
  }

  Future<bool> pauseRender() async {
    if (!_progress.active || _progress.isPaused || _progress.isCancelling) {
      return false;
    }
    final ok = await _processControl.pause();
    if (ok) {
      _progress = _progress.copyWith(isPaused: true);
      _lastStatusMessage = _progress.stageLabel;
      notifyListeners();
    }
    return ok;
  }

  Future<bool> resumeRender() async {
    if (!_progress.active || !_progress.isPaused || _progress.isCancelling) {
      return false;
    }
    final ok = await _processControl.resume();
    if (ok) {
      _progress = _progress.copyWith(isPaused: false);
      _lastStatusMessage = _progress.stageLabel;
      notifyListeners();
    }
    return ok;
  }

  Future<bool> cancelRender() async {
    if (!_progress.active || _progress.isCancelling) return false;
    _progress = _progress.copyWith(isCancelling: true, isPaused: false);
    _lastStatusMessage = 'Cancelando renderizado en Blender...';
    notifyListeners();
    return _processControl.cancel();
  }

  @override
  void dispose() {
    _elapsedTimer?.cancel();
    if (_processControl.isActive) {
      _processControl.cancel();
    }
    super.dispose();
  }

  Future<void> loadConfig() async {
    final prefs = await SharedPreferences.getInstance();
    var exe = prefs.getString(_kExeKey) ?? '';
    final engine = prefs.getString(_kEngineKey) ?? 'auto';
    final quality = prefs.getString(_kQualityKey) ?? 'fast';
    final fps = prefs.getInt(_kFpsKey) ?? 24;
    var outDir = prefs.getString(_kOutDirKey) ?? '';

    if (isDesktopSupported && !blender_io.isRunningInTest && outDir.isEmpty) {
      try {
        outDir = await blender_io.resolveDefaultOutputDirectory();
      } catch (_) {}
    }

    String version = '';
    if (isDesktopSupported && !blender_io.isRunningInTest) {
      try {
        if (exe.isEmpty) {
          final detected = await blender_io.autoDetectBlenderExecutable();
          if (detected != null && detected.isNotEmpty) {
            exe = detected;
            await prefs.setString(_kExeKey, exe);
          }
        }
        if (exe.isNotEmpty) {
          version = await blender_io.probeBlenderVersion(exe) ?? '';
        }
      } catch (_) {}
    }

    _config = BlenderConfig(
      executablePath: exe,
      engine: engine,
      quality: quality,
      fps: fps,
      outputDir: outDir,
      detectedVersion: version,
    );
    notifyListeners();
  }

  Future<void> saveConfig(BlenderConfig next) async {
    final prefs = await SharedPreferences.getInstance();
    var version = next.detectedVersion;
    if (isDesktopSupported && next.executablePath.trim().isNotEmpty) {
      version = await blender_io.probeBlenderVersion(next.executablePath) ?? '';
    } else if (next.executablePath.trim().isEmpty) {
      version = '';
    }
    _config = next.copyWith(detectedVersion: version);
    await prefs.setString(_kExeKey, _config.executablePath.trim());
    await prefs.setString(_kEngineKey, _config.engine);
    await prefs.setString(_kQualityKey, _config.quality);
    await prefs.setInt(_kFpsKey, _config.fps);
    await prefs.setString(_kOutDirKey, _config.outputDir.trim());
    notifyListeners();
  }

  Future<String?> autoDetectAndVerify() async {
    if (!isDesktopSupported) return null;
    final found = await blender_io.autoDetectBlenderExecutable();
    if (found == null || found.isEmpty) {
      _config = _config.copyWith(detectedVersion: '');
      notifyListeners();
      return null;
    }
    final ver = await blender_io.probeBlenderVersion(found) ?? '';
    await saveConfig(
      _config.copyWith(executablePath: found, detectedVersion: ver),
    );
    return ver.isNotEmpty ? '$ver ($found)' : null;
  }

  Future<blender_io.BlenderExecResult> installBlenderOnWindows() async {
    _isInstallingBlender = true;
    _lastStatusMessage = 'Instalando Blender oficial vía Windows winget...';
    notifyListeners();
    try {
      final res = await blender_io.installBlenderViaWinget();
      if (res.ok) {
        final detected = await autoDetectAndVerify();
        _lastStatusMessage = detected != null
            ? 'Blender instalado y detectado: $detected'
            : 'Blender instalado. Pulsa "Auto-detectar" si aún no aparece.';
      } else {
        _lastStatusMessage = res.stderrText.isNotEmpty
            ? res.stderrText
            : 'No se pudo instalar automáticamente con winget.';
      }
      return res;
    } finally {
      _isInstallingBlender = false;
      notifyListeners();
    }
  }

  Future<String> _prepareEngineScripts() async {
    final renderPy = await rootBundle.loadString('blender_engine/render_scene.py');
    final charPy = await rootBundle.loadString('blender_engine/roblox_character.py');
    final envPy = await rootBundle.loadString('blender_engine/roblox_environments.py');
    return blender_io.ensureEngineScriptsOnDisk({
      'render_scene.py': renderPy,
      'roblox_character.py': charPy,
      'roblox_environments.py': envPy,
    });
  }

  String _sanitizeSlug(String raw, String fallback) {
    final cleaned = raw
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    if (cleaned.isEmpty) return fallback;
    return cleaned.length > 32 ? cleaned.substring(0, 32) : cleaned;
  }

  String _joinPath(String dir, String file) {
    final sep = isWindows ? '\\' : '/';
    if (dir.endsWith('\\') || dir.endsWith('/')) return '$dir$file';
    return '$dir$sep$file';
  }

  Future<List<Map<String, dynamic>>> _materializeAudioTracks(
    StoryScene scene,
    String baseDir,
  ) async {
    final out = <Map<String, dynamic>>[];
    for (int i = 0; i < scene.audioTracks.length; i++) {
      final track = scene.audioTracks[i];
      if (track.audioUrl.trim().isEmpty) continue;
      final ext = track.audioUrl.contains('wav')
          ? 'wav'
          : (track.audioUrl.contains('mp3') || track.audioUrl.contains('mpeg')
              ? 'mp3'
              : 'm4a');
      final target = _joinPath(
        baseDir,
        'audio_${scene.id.substring(0, 6)}_$i.$ext',
      );
      final path = await blender_io.materializeAudioTrackToFile(
        audioUrl: track.audioUrl,
        targetPath: target,
      );
      if (path != null) {
        out.add({'name': track.name, 'type': track.trackType, 'path': path});
      }
    }
    return out;
  }

  /// Builds a deterministic Blender 3D Roblox job map for a single scene.
  Map<String, dynamic> buildScenePayload({
    required StoryboardProject project,
    required StoryEpisode episode,
    required StoryScene scene,
    List<Map<String, dynamic>> audioFiles = const [],
  }) {
    final loc = project.findLocation(scene.locationId);
    final chars = scene.characterIds
        .map(project.findCharacter)
        .whereType<StoryCharacter>()
        .toList();
    final props = scene.propIds
        .map(project.findProp)
        .whereType<StoryProp>()
        .toList();

    return {
      'schema': 'storyframe.blender_roblox_job.v1',
      'project_title': project.title,
      'episode_number': episode.episodeNumber,
      'episode_title': episode.title,
      'scene': {
        'id': scene.id,
        'position': scene.position,
        'title': scene.title,
        'aspect_ratio': scene.aspectRatio,
        'duration_seconds': scene.durationSec,
        'camera': {
          'shot_type': scene.shotType,
          'movement': scene.cameraMove,
          'lens': scene.lens,
          'transition_out': scene.transition,
        },
        if (loc != null)
          'locked_location': {
            'name': loc.name,
            'trigger_tag': loc.triggerTag,
            'visual_description': loc.visualDescription,
            'lighting_mood': loc.lightingMood,
            'environment_preset': loc.blender3dConfig['environment_preset'] ?? 'auto',
            if ((loc.blender3dConfig['asset_path'] ?? '').toString().isNotEmpty)
              'asset_path': loc.blender3dConfig['asset_path'],
          },
        'locked_characters': chars
            .map((c) => {
                  'name': c.name,
                  'trigger_tag': c.triggerTag,
                  'role': c.role,
                  'color_hex': c.colorHex,
                  'base_canonical_appearance': c.appearancePrompt,
                  'roblox': c.blender3dConfig,
                })
            .toList(),
        'locked_props': props
            .map((p) => {
                  'name': p.name,
                  'visual_description': p.visualDescription,
                })
            .toList(),
        'roblox_3d': scene.blender3dConfig,
        'narrative_script': scene.narrativeScript,
        'visual_context': scene.contextText,
        'dialogue_and_sfx': scene.dialogueText,
        'temporary_character_modifiers': scene.temporaryModifiers,
        if (audioFiles.isNotEmpty) 'audio_files': audioFiles,
      },
    };
  }

  /// Builds a full-episode Blender 3D manifest JSON string (usable locally or by external AI agents).
  String buildEpisodeManifestJson({
    required StoryboardProject project,
    required StoryEpisode episode,
  }) {
    final ordered = List<StoryScene>.from(episode.scenes)
      ..sort((a, b) => a.position.compareTo(b.position));
    final payload = {
      'schema': 'storyframe.blender_roblox_episode.v1',
      'project': {
        'title': project.title,
        'visual_style': project.visualStyle,
        'color_palette': project.colorPalette,
      },
      'episode': {
        'number': episode.episodeNumber,
        'title': episode.title,
        'synopsis': episode.synopsis,
        'total_duration_seconds': episode.totalDurationSec,
      },
      'scenes': ordered
          .map((s) => buildScenePayload(
                project: project,
                episode: episode,
                scene: s,
              )['scene'])
          .toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  Future<blender_io.BlenderExecResult> renderScenePreview({
    required StoryboardProject project,
    required StoryEpisode episode,
    required StoryScene scene,
  }) async {
    if (!isDesktopSupported) {
      return const blender_io.BlenderExecResult(
        ok: false,
        exitCode: -1,
        stderrText:
            'Renderizar en Blender local funciona en la app de escritorio (Windows/macOS/Linux).',
      );
    }
    if (!_config.isReady) {
      await autoDetectAndVerify();
      if (!_config.isReady) {
        return const blender_io.BlenderExecResult(
          ok: false,
          exitCode: -1,
          stderrText:
              'Blender no está configurado o instalado. Abre "Blender 3D" en la barra superior para instalarlo o detectarlo.',
        );
      }
    }

    final numStr = (scene.position + 1).toString().padLeft(2, '0');
    _renderingSceneIds.add(scene.id);
    _lastStatusMessage =
        'Renderizando Preview 3D de Escena #$numStr en Blender...';
    _startProgress(
      mode: 'preview',
      jobTitle: 'Preview 3D · Escena #$numStr',
      totalScenes: 1,
      totalFrames: 1,
      sceneTitle: scene.title,
    );

    try {
      final scriptPath = await _prepareEngineScripts();
      final outDir = _config.outputDir.isNotEmpty
          ? _config.outputDir
          : await blender_io.resolveDefaultOutputDirectory();
      final slug = _sanitizeSlug(episode.title, 'ep${episode.episodeNumber}');
      final pngPath = _joinPath(
        outDir,
        '${slug}_scene_${numStr}_preview.png',
      );

      final payload = buildScenePayload(
        project: project,
        episode: episode,
        scene: scene,
      );

      final res = await blender_io.runBlenderJob(
        blenderExecutable: _config.executablePath,
        scriptPath: scriptPath,
        jobPayload: payload,
        mode: 'preview',
        outputFilePath: pngPath,
        engine: _config.engine,
        quality: _config.quality,
        fps: _config.fps,
        readOutputBytes: true,
        onOutputLine: _handleBlenderOutputLine,
        control: _processControl,
      );

      _lastStatusMessage = res.cancelled
          ? 'Renderizado cancelado por el usuario.'
          : (res.ok
              ? 'Preview 3D listo para Escena #$numStr.'
              : 'Error en Blender: ${_shortError(res)}');
      return res;
    } finally {
      _renderingSceneIds.remove(scene.id);
      _stopProgress();
      notifyListeners();
    }
  }

  Future<blender_io.BlenderExecResult> renderSceneVideo({
    required StoryboardProject project,
    required StoryEpisode episode,
    required StoryScene scene,
  }) async {
    if (!isDesktopSupported || !_config.isReady) {
      return const blender_io.BlenderExecResult(
        ok: false,
        exitCode: -1,
        stderrText: 'Configura o instala Blender primero desde el botón "Blender 3D".',
      );
    }

    final numStr = (scene.position + 1).toString().padLeft(2, '0');
    final estFrames = (scene.durationSec * _config.fps).round().clamp(12, 3600);
    _renderingSceneIds.add(scene.id);
    _lastStatusMessage =
        'Renderizando Video MP4 de Escena #$numStr en Blender...';
    _startProgress(
      mode: 'video',
      jobTitle: 'Clip MP4 · Escena #$numStr',
      totalScenes: 1,
      totalFrames: estFrames,
      sceneTitle: scene.title,
    );

    try {
      final scriptPath = await _prepareEngineScripts();
      final outDir = _config.outputDir.isNotEmpty
          ? _config.outputDir
          : await blender_io.resolveDefaultOutputDirectory();
      final slug = _sanitizeSlug(episode.title, 'ep${episode.episodeNumber}');
      final mp4Path = _joinPath(outDir, '${slug}_scene_$numStr.mp4');
      final audioDir = _joinPath(outDir, '_audio_cache');
      final audioFiles = await _materializeAudioTracks(scene, audioDir);

      final payload = buildScenePayload(
        project: project,
        episode: episode,
        scene: scene,
        audioFiles: audioFiles,
      );

      final res = await blender_io.runBlenderJob(
        blenderExecutable: _config.executablePath,
        scriptPath: scriptPath,
        jobPayload: payload,
        mode: 'video',
        outputFilePath: mp4Path,
        engine: _config.engine,
        quality: _config.quality,
        fps: _config.fps,
        onOutputLine: _handleBlenderOutputLine,
        control: _processControl,
      );

      if (res.cancelled) {
        _lastStatusMessage = 'Renderizado de clip cancelado por el usuario.';
      } else if (res.ok && res.outputFilePath != null) {
        _lastRenderedVideoPath = res.outputFilePath;
        _lastStatusMessage = 'Clip MP4 guardado en ${res.outputFilePath}';
      } else {
        _lastStatusMessage = 'Error renderizando video: ${_shortError(res)}';
      }
      return res;
    } finally {
      _renderingSceneIds.remove(scene.id);
      _stopProgress();
      notifyListeners();
    }
  }

  Future<blender_io.BlenderExecResult> renderEpisodeVideo({
    required StoryboardProject project,
    required StoryEpisode episode,
  }) async {
    if (!isDesktopSupported || !_config.isReady) {
      return const blender_io.BlenderExecResult(
        ok: false,
        exitCode: -1,
        stderrText: 'Configura o instala Blender primero desde el botón "Blender 3D".',
      );
    }
    final ordered = List<StoryScene>.from(episode.scenes)
      ..sort((a, b) => a.position.compareTo(b.position));
    if (ordered.isEmpty) {
      return const blender_io.BlenderExecResult(
        ok: false,
        exitCode: -1,
        stderrText: 'El episodio no tiene escenas para renderizar.',
      );
    }

    _isRenderingEpisode = true;
    _lastStatusMessage =
        'Renderizando episodio completo (${ordered.length} escenas) en Blender...';
    _startProgress(
      mode: 'episode',
      jobTitle: 'Ep. ${episode.episodeNumber}: ${episode.title}',
      totalScenes: ordered.length,
      totalFrames:
          (ordered.first.durationSec * _config.fps).round().clamp(12, 3600),
      sceneTitle: ordered.first.title,
    );

    try {
      final scriptPath = await _prepareEngineScripts();
      final outDir = _config.outputDir.isNotEmpty
          ? _config.outputDir
          : await blender_io.resolveDefaultOutputDirectory();
      final slug = _sanitizeSlug(episode.title, 'ep${episode.episodeNumber}');
      final mp4Path = _joinPath(
        outDir,
        'ep${episode.episodeNumber}_${slug}_roblox3d.mp4',
      );
      final audioDir = _joinPath(outDir, '_audio_cache');

      final scenePayloads = <Map<String, dynamic>>[];
      for (final sc in ordered) {
        final audioFiles = await _materializeAudioTracks(sc, audioDir);
        final sp = buildScenePayload(
          project: project,
          episode: episode,
          scene: sc,
          audioFiles: audioFiles,
        );
        scenePayloads.add(sp['scene'] as Map<String, dynamic>);
      }

      final res = await blender_io.runBlenderJob(
        blenderExecutable: _config.executablePath,
        scriptPath: scriptPath,
        jobPayload: {
          'schema': 'storyframe.blender_roblox_episode.v1',
          'episode_title': episode.title,
          'scenes': scenePayloads,
        },
        mode: 'episode',
        outputFilePath: mp4Path,
        engine: _config.engine,
        quality: _config.quality,
        fps: _config.fps,
        onOutputLine: _handleBlenderOutputLine,
        control: _processControl,
      );

      if (res.cancelled) {
        _lastStatusMessage = 'Renderizado del episodio cancelado por el usuario.';
      } else if (res.ok && res.outputFilePath != null) {
        _lastRenderedVideoPath = res.outputFilePath;
        _lastStatusMessage = 'Episodio MP4 listo: ${res.outputFilePath}';
      } else {
        _lastStatusMessage = 'Error renderizando episodio: ${_shortError(res)}';
      }
      return res;
    } finally {
      _isRenderingEpisode = false;
      _stopProgress();
      notifyListeners();
    }
  }

  Future<blender_io.BlenderExecResult> openSceneInBlender({
    required StoryboardProject project,
    required StoryEpisode episode,
    required StoryScene scene,
  }) async {
    if (!isDesktopSupported || !_config.isReady) {
      return const blender_io.BlenderExecResult(
        ok: false,
        exitCode: -1,
        stderrText: 'Configura o instala Blender primero desde el botón "Blender 3D".',
      );
    }

    _renderingSceneIds.add(scene.id);
    _lastStatusMessage = 'Preparando archivo .blend para abrir en Blender...';
    notifyListeners();

    try {
      final scriptPath = await _prepareEngineScripts();
      final outDir = _config.outputDir.isNotEmpty
          ? _config.outputDir
          : await blender_io.resolveDefaultOutputDirectory();
      final slug = _sanitizeSlug(episode.title, 'ep${episode.episodeNumber}');
      final numStr = (scene.position + 1).toString().padLeft(2, '0');
      final blendPath = _joinPath(outDir, '${slug}_scene_$numStr.blend');

      final payload = buildScenePayload(
        project: project,
        episode: episode,
        scene: scene,
      );

      final res = await blender_io.runBlenderJob(
        blenderExecutable: _config.executablePath,
        scriptPath: scriptPath,
        jobPayload: payload,
        mode: 'blend_only',
        outputFilePath: blendPath,
        engine: _config.engine,
        quality: _config.quality,
        fps: _config.fps,
      );

      if (res.ok && res.outputFilePath != null) {
        await blender_io.launchBlenderGuiWithFile(
          _config.executablePath,
          res.outputFilePath!,
        );
        _lastStatusMessage = 'Abierto en Blender: ${res.outputFilePath}';
      }
      return res;
    } finally {
      _renderingSceneIds.remove(scene.id);
      notifyListeners();
    }
  }

  Future<bool> revealPathInExplorer(String path) =>
      blender_io.revealFileInExplorer(path);

  String _shortError(blender_io.BlenderExecResult res) {
    final raw = res.stderrText.trim().isNotEmpty
        ? res.stderrText.trim()
        : res.stdoutText.trim();
    if (raw.isEmpty) return 'Código de salida ${res.exitCode}';
    final lines = raw.split(RegExp(r'\r?\n')).where((l) => l.trim().isNotEmpty).toList();
    return lines.isEmpty ? 'Código ${res.exitCode}' : lines.last;
  }
}
