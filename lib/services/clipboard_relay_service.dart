import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:pasteboard/pasteboard.dart';
import 'package:url_launcher/url_launcher.dart';

class ClipboardImageData {
  final Uint8List bytes;
  final String extension;
  final String mimeType;
  final String fingerprint;

  const ClipboardImageData({
    required this.bytes,
    required this.extension,
    required this.mimeType,
    required this.fingerprint,
  });
}

/// Cross-platform desktop clipboard image reader using native `pasteboard`.
/// Supports both copied image bitmaps (e.g. Right-click -> "Copy image" in Chrome/Edge)
/// and copied image files (e.g. Ctrl+C on a .png/.jpg/.webp in File Explorer).
class ClipboardImageHelper {
  static Future<ClipboardImageData?> Function()? readImageOverride;
  static Future<void> Function(String text)? writeTextOverride;
  static Future<bool> Function(Uri uri)? launchUrlOverride;

  static const Set<String> _imageExtensions = {
    'png',
    'jpg',
    'jpeg',
    'webp',
    'bmp',
    'gif',
  };

  static Future<void> writeText(String text) async {
    if (writeTextOverride != null) {
      await writeTextOverride!(text);
      return;
    }
    await Clipboard.setData(ClipboardData(text: text));
  }

  static Future<bool> openUrl(Uri uri) async {
    if (launchUrlOverride != null) {
      return await launchUrlOverride!(uri);
    }
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  static Future<ClipboardImageData?> readImage() async {
    if (readImageOverride != null) {
      return await readImageOverride!();
    }
    try {
      final rawBytes = await Pasteboard.image;
      if (rawBytes != null && rawBytes.isNotEmpty) {
        final detected = detectImageFormat(rawBytes);
        return ClipboardImageData(
          bytes: rawBytes,
          extension: detected.extension,
          mimeType: detected.mimeType,
          fingerprint: computeFingerprint(rawBytes),
        );
      }

      if (!kIsWeb) {
        final files = await Pasteboard.files();
        for (final path in files) {
          final clean = path.trim();
          if (clean.isEmpty) continue;
          final dot = clean.lastIndexOf('.');
          if (dot < 0 || dot >= clean.length - 1) continue;
          final ext = clean.substring(dot + 1).toLowerCase();
          if (!_imageExtensions.contains(ext)) continue;
          final f = File(clean);
          if (!await f.exists()) continue;
          final bytes = await f.readAsBytes();
          if (bytes.isEmpty) continue;
          final detected = detectImageFormat(bytes, fallbackExt: ext);
          return ClipboardImageData(
            bytes: bytes,
            extension: detected.extension,
            mimeType: detected.mimeType,
            fingerprint: computeFingerprint(bytes),
          );
        }
      }
    } catch (_) {
      // Clipboard may be briefly locked by another app on Windows; ignore and retry next tick.
    }
    return null;
  }

  static ({String extension, String mimeType}) detectImageFormat(
    Uint8List bytes, {
    String fallbackExt = 'png',
  }) {
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return (extension: 'png', mimeType: 'image/png');
    }
    if (bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF) {
      return (extension: 'jpg', mimeType: 'image/jpeg');
    }
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return (extension: 'webp', mimeType: 'image/webp');
    }
    if (bytes.length >= 2 && bytes[0] == 0x42 && bytes[1] == 0x4D) {
      return (extension: 'bmp', mimeType: 'image/bmp');
    }
    final normalized = fallbackExt.toLowerCase();
    return switch (normalized) {
      'jpg' || 'jpeg' => (extension: 'jpg', mimeType: 'image/jpeg'),
      'webp' => (extension: 'webp', mimeType: 'image/webp'),
      'gif' => (extension: 'gif', mimeType: 'image/gif'),
      _ => (extension: 'png', mimeType: 'image/png'),
    };
  }

  /// Fast deterministic fingerprint (FNV-1a over sampled bytes + total length)
  /// so the watcher never re-imports the same clipboard image twice.
  static String computeFingerprint(Uint8List bytes) {
    int hash = 0x811c9dc5;
    final len = bytes.length;
    final step = len > 4096 ? len ~/ 1024 : 1;
    for (int i = 0; i < len; i += step) {
      hash ^= bytes[i];
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    // Always include tail bytes for extra sensitivity
    final tailStart = len > 32 ? len - 32 : 0;
    for (int i = tailStart; i < len; i++) {
      hash ^= bytes[i];
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return '${len}_$hash';
  }
}

typedef ScenePromptResolver = ({
  String prompt,
  String sceneLabel,
  String geminiUrl,
})? Function(String sceneId);

typedef SceneImageSaver = Future<void> Function(
  String sceneId,
  Uint8List bytes, {
  required String extension,
  required String contentType,
});

/// Semi-automated Copy/Paste Relay Queue for Gemini App (@Estilo) subscription workflow ($0 API cost).
/// Copies scene #1's prompt -> listens for copied image in OS clipboard -> attaches it automatically
/// to scene #1 -> advances to scene #2 and copies scene #2's prompt to clipboard automatically.
class GeminiRelayController extends ChangeNotifier {
  final ScenePromptResolver resolvePrompt;
  final SceneImageSaver saveSceneImage;
  final Duration pollInterval;

  GeminiRelayController({
    required this.resolvePrompt,
    required this.saveSceneImage,
    this.pollInterval = const Duration(milliseconds: 900),
  });

  bool _isActive = false;
  bool _autoListen = true;
  bool _isPolling = false;
  bool _isDisposed = false;
  List<String> _queueSceneIds = const [];
  int _currentIndex = 0;
  int _completedCount = 0;
  String? _lastCapturedSceneId;
  String? _lastImageFingerprint;
  String _statusMessage = '';
  Timer? _pollTimer;

  bool get isActive => _isActive;
  bool get autoListen => _autoListen;
  List<String> get queueSceneIds => _queueSceneIds;
  int get currentIndex => _currentIndex;
  int get totalCount => _queueSceneIds.length;
  int get completedCount => _completedCount;
  String? get lastCapturedSceneId => _lastCapturedSceneId;
  String get statusMessage => _statusMessage;

  String? get currentSceneId =>
      (_isActive && _currentIndex >= 0 && _currentIndex < _queueSceneIds.length)
          ? _queueSceneIds[_currentIndex]
          : null;

  String get currentSceneLabel {
    final id = currentSceneId;
    if (id == null) return '';
    return resolvePrompt(id)?.sceneLabel ?? '';
  }

  Future<void> startQueue({
    required List<String> sceneIds,
    bool openGeminiWeb = true,
  }) async {
    if (sceneIds.isEmpty) {
      _statusMessage = 'No hay escenas en la cola.';
      _notify();
      return;
    }

    // Snapshot any image already in clipboard BEFORE starting so we don't accidentally
    // import an old screenshot into scene #1.
    final existing = await ClipboardImageHelper.readImage();
    _lastImageFingerprint = existing?.fingerprint;

    _queueSceneIds = List<String>.from(sceneIds);
    _currentIndex = 0;
    _completedCount = 0;
    _lastCapturedSceneId = null;
    _isActive = true;

    final copied = await _copyCurrentScenePrompt(openBrowser: openGeminiWeb);
    if (!copied) {
      stopQueue();
      return;
    }

    final label = currentSceneLabel;
    _statusMessage = _autoListen
        ? '📋 Prompt de $label copiado. Pega (Ctrl+V) en Gemini y haz clic derecho → "Copiar imagen" para guardarla y pasar automáticamente a la siguiente.'
        : '📋 Prompt de $label copiado. Cuando copies la imagen en Gemini, pulsa "Pegar imagen".';
    _restartTimer();
    _notify();
  }

  Future<bool> _copyCurrentScenePrompt({bool openBrowser = false}) async {
    final id = currentSceneId;
    if (id == null) return false;
    final resolved = resolvePrompt(id);
    if (resolved == null) return false;
    await ClipboardImageHelper.writeText(resolved.prompt);
    if (openBrowser && resolved.geminiUrl.isNotEmpty) {
      try {
        await ClipboardImageHelper.openUrl(Uri.parse(resolved.geminiUrl));
      } catch (_) {
        // Non-fatal if browser launch fails in headless/test environments.
      }
    }
    return true;
  }

  Future<void> recopyCurrentPrompt({bool openBrowser = false}) async {
    if (!_isActive) return;
    final ok = await _copyCurrentScenePrompt(openBrowser: openBrowser);
    if (ok) {
      _statusMessage =
          '📋 Prompt de $currentSceneLabel copiado nuevamente. Pega con Ctrl+V en Gemini.';
      _notify();
    }
  }

  Future<void> skipCurrentScene() async {
    if (!_isActive || _queueSceneIds.isEmpty) return;
    if (_currentIndex + 1 >= _queueSceneIds.length) {
      _finishQueue();
      return;
    }
    _currentIndex++;
    await _copyCurrentScenePrompt(openBrowser: false);
    _statusMessage =
        '⏭️ Saltaste a $currentSceneLabel · Prompt copiado automáticamente (pega Ctrl+V en Gemini).';
    _notify();
  }

  Future<void> previousScene() async {
    if (!_isActive || _currentIndex <= 0) return;
    _currentIndex--;
    await _copyCurrentScenePrompt(openBrowser: false);
    _statusMessage =
        '⏮️ Regresaste a $currentSceneLabel · Prompt copiado automáticamente.';
    _notify();
  }

  void setAutoListen(bool enabled) {
    _autoListen = enabled;
    if (_isActive) {
      _restartTimer();
      _statusMessage = enabled
          ? '🟢 Escucha automática activada para $currentSceneLabel. Al hacer "Copiar imagen" en Gemini se pegará sola.'
          : '⏸️ Escucha automática en pausa. Usa el botón "Pegar imagen" cuando copies la imagen.';
    }
    _notify();
  }

  void stopQueue({String? reason}) {
    _pollTimer?.cancel();
    _pollTimer = null;
    _isActive = false;
    if (reason != null) {
      _statusMessage = reason;
    } else if (_completedCount > 0) {
      _statusMessage =
          'Cola detenida · $_completedCount escena(s) guardadas en tu Storyboard.';
    } else {
      _statusMessage = '';
    }
    _notify();
  }

  void clearStatusBanner() {
    if (!_isActive) {
      _statusMessage = '';
      _notify();
    }
  }

  /// Checks clipboard once and, if a new image is present, attaches it to the active queue scene
  /// and automatically advances + copies the next scene's prompt.
  Future<bool> checkClipboardNow({bool forceIgnoreDuplicate = false}) async {
    if (!_isActive || _isPolling) return false;
    final targetId = currentSceneId;
    if (targetId == null) return false;

    _isPolling = true;
    try {
      final img = await ClipboardImageHelper.readImage();
      if (img == null || img.bytes.isEmpty) return false;
      if (!forceIgnoreDuplicate && img.fingerprint == _lastImageFingerprint) {
        return false;
      }

      _lastImageFingerprint = img.fingerprint;
      final savedLabel = currentSceneLabel;

      await saveSceneImage(
        targetId,
        img.bytes,
        extension: img.extension,
        contentType: img.mimeType,
      );

      _completedCount++;
      _lastCapturedSceneId = targetId;

      if (_currentIndex + 1 < _queueSceneIds.length) {
        _currentIndex++;
        await _copyCurrentScenePrompt(openBrowser: false);
        _statusMessage =
            '✅ $savedLabel guardada · 📋 Prompt de $currentSceneLabel copiado automáticamente — vuelve a Gemini y pulsa Ctrl+V';
        _notify();
      } else {
        _finishQueue();
      }
      return true;
    } finally {
      _isPolling = false;
    }
  }

  void _finishQueue() {
    _pollTimer?.cancel();
    _pollTimer = null;
    _isActive = false;
    _statusMessage =
        '🎉 ¡Cola completada! $_completedCount escena(s) pegadas automáticamente en tu Storyboard.';
    _notify();
  }

  void _restartTimer() {
    _pollTimer?.cancel();
    _pollTimer = null;
    if (_isActive && _autoListen) {
      _pollTimer = Timer.periodic(pollInterval, (_) {
        unawaited(checkClipboardNow());
      });
    }
  }

  void _notify() {
    if (!_isDisposed) notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _pollTimer?.cancel();
    _pollTimer = null;
    super.dispose();
  }
}
