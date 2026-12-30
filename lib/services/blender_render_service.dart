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

  BlenderConfig get config => _config;
  bool get isDesktopSupported => blender_io.isBlenderDesktopSupported;
  bool get isWindows => blender_io.isWindowsPlatform;
  bool get isRenderingEpisode => _isRenderingEpisode;
  bool get isInstallingBlender => _isInstallingBlender;
  bool get isAnyRendering => _renderingSceneIds.isNotEmpty || _isRenderingEpisode;
  String get lastStatusMessage => _lastStatusMessage;
  String? get lastRenderedVideoPath => _lastRenderedVideoPath;

  bool isSceneRendering(String sceneId) => _renderingSceneIds.contains(sceneId);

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

    _renderingSceneIds.add(scene.id);
    _lastStatusMessage =
        'Renderizando Preview 3D de Escena #${scene.position + 1} en Blender...';
    notifyListeners();

    try {
      final scriptPath = await _prepareEngineScripts();
      final outDir = _config.outputDir.isNotEmpty
          ? _config.outputDir
          : await blender_io.resolveDefaultOutputDirectory();
      final slug = _sanitizeSlug(episode.title, 'ep${episode.episodeNumber}');
      final numStr = (scene.position + 1).toString().padLeft(2, '0');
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
      );

      _lastStatusMessage = res.ok
          ? 'Preview 3D listo para Escena #$numStr.'
          : 'Error en Blender: ${_shortError(res)}';
      return res;
    } finally {
      _renderingSceneIds.remove(scene.id);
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

    _renderingSceneIds.add(scene.id);
    _lastStatusMessage =
        'Renderizando Video MP4 de Escena #${scene.position + 1} en Blender...';
    notifyListeners();

    try {
      final scriptPath = await _prepareEngineScripts();
      final outDir = _config.outputDir.isNotEmpty
          ? _config.outputDir
          : await blender_io.resolveDefaultOutputDirectory();
      final slug = _sanitizeSlug(episode.title, 'ep${episode.episodeNumber}');
      final numStr = (scene.position + 1).toString().padLeft(2, '0');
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
      );

      if (res.ok && res.outputFilePath != null) {
        _lastRenderedVideoPath = res.outputFilePath;
        _lastStatusMessage = 'Clip MP4 guardado en ${res.outputFilePath}';
      } else {
        _lastStatusMessage = 'Error renderizando video: ${_shortError(res)}';
      }
      return res;
    } finally {
      _renderingSceneIds.remove(scene.id);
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
    notifyListeners();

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
      );

      if (res.ok && res.outputFilePath != null) {
        _lastRenderedVideoPath = res.outputFilePath;
        _lastStatusMessage = 'Episodio MP4 listo: ${res.outputFilePath}';
      } else {
        _lastStatusMessage = 'Error renderizando episodio: ${_shortError(res)}';
      }
      return res;
    } finally {
      _isRenderingEpisode = false;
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
