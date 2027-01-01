import 'dart:typed_data';

class BlenderExecResult {
  final bool ok;
  final int exitCode;
  final String stdoutText;
  final String stderrText;
  final String? outputFilePath;
  final Uint8List? outputBytes;
  final bool cancelled;

  const BlenderExecResult({
    required this.ok,
    required this.exitCode,
    this.stdoutText = '',
    this.stderrText = '',
    this.outputFilePath,
    this.outputBytes,
    this.cancelled = false,
  });
}

class BlenderProcessControl {
  bool get isActive => false;
  bool get isPaused => false;
  bool get isCancelled => false;

  Future<bool> pause() async => false;
  Future<bool> resume() async => false;
  Future<bool> cancel() async => false;
}

bool get isBlenderDesktopSupported => false;

bool get isWindowsPlatform => false;

bool get isRunningInTest => false;

Future<String?> autoDetectBlenderExecutable() async => null;

Future<String?> probeBlenderVersion(String executablePath) async => null;

Future<BlenderExecResult> installBlenderViaWinget() async =>
    const BlenderExecResult(
      ok: false,
      exitCode: -1,
      stderrText: 'La instalación local de Blender solo está disponible en Windows Desktop.',
    );

Future<String> ensureEngineScriptsOnDisk(
  Map<String, String> bundledScripts,
) async {
  throw UnsupportedError('Blender local solo está disponible en Desktop (Windows/macOS/Linux).');
}

Future<String> resolveDefaultOutputDirectory() async => '';

Future<BlenderExecResult> runBlenderJob({
  required String blenderExecutable,
  required String scriptPath,
  required Map<String, dynamic> jobPayload,
  required String mode,
  required String outputFilePath,
  required String engine,
  required String quality,
  required int fps,
  bool readOutputBytes = false,
  String? saveBlendPath,
  void Function(String line)? onOutputLine,
  BlenderProcessControl? control,
}) async {
  return const BlenderExecResult(
    ok: false,
    exitCode: -1,
    stderrText:
        'Renderizar con Blender local requiere ejecutar StoryFrame Studio en Desktop (Windows, macOS o Linux). En Web puedes exportar el JSON del episodio.',
  );
}

Future<bool> launchBlenderGuiWithFile(
  String blenderExecutable,
  String blendFilePath,
) async =>
    false;

Future<bool> revealFileInExplorer(String path) async => false;

Future<String?> materializeAudioTrackToFile({
  required String audioUrl,
  required String targetPath,
}) async =>
    null;

Future<BlenderExecResult> runBlenderPreviewScript({
  required String blenderExecutable,
  required String renderSceneScriptPath,
  required String scriptName,
  required Map<String, dynamic> payload,
  required String outputPngPath,
  void Function(String line)? onOutputLine,
}) async =>
    const BlenderExecResult(
      ok: false,
      exitCode: -1,
      stderrText: 'La vista previa 3D con Blender solo está disponible en Desktop.',
    );

Future<void> writeTextFileToPath(String path, String content) async {}

Future<Uint8List?> readBinaryFileBytes(String path) async => null;

String filePathToUriString(String path) => path;
