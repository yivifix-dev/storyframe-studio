import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';

class BlenderExecResult {
  final bool ok;
  final int exitCode;
  final String stdoutText;
  final String stderrText;
  final String? outputFilePath;
  final Uint8List? outputBytes;

  const BlenderExecResult({
    required this.ok,
    required this.exitCode,
    this.stdoutText = '',
    this.stderrText = '',
    this.outputFilePath,
    this.outputBytes,
  });
}

bool get isBlenderDesktopSupported =>
    Platform.isWindows || Platform.isMacOS || Platform.isLinux;

bool get isWindowsPlatform => Platform.isWindows;

bool get isRunningInTest => Platform.environment.containsKey('FLUTTER_TEST');

Future<String?> autoDetectBlenderExecutable() async {
  if (Platform.isWindows) {
    // 1. Check standard Windows installation directories (newest version first)
    final roots = <String>[
      r'C:\Program Files\Blender Foundation',
      r'C:\Program Files (x86)\Blender Foundation',
      if (Platform.environment['LOCALAPPDATA'] != null)
        '${Platform.environment['LOCALAPPDATA']}\\Programs\\Blender Foundation',
    ];
    final candidates = <File>[];
    for (final root in roots) {
      final dir = Directory(root);
      if (await dir.exists()) {
        await for (final entity in dir.list(followLinks: false)) {
          if (entity is Directory) {
            final exe = File('${entity.path}\\blender.exe');
            if (await exe.exists()) {
              candidates.add(exe);
            }
          }
        }
      }
    }
    if (candidates.isNotEmpty) {
      candidates.sort((a, b) => b.path.compareTo(a.path));
      return candidates.first.path;
    }

    // 2. Fallback: check Windows PATH via `where blender`
    try {
      final res = await Process.run('where', ['blender']);
      if (res.exitCode == 0) {
        final lines = res.stdout
            .toString()
            .split(RegExp(r'\r?\n'))
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList();
        if (lines.isNotEmpty) return lines.first;
      }
    } catch (_) {}
    return null;
  }

  if (Platform.isMacOS) {
    const macDefault = '/Applications/Blender.app/Contents/MacOS/Blender';
    if (await File(macDefault).exists()) return macDefault;
  }

  // Linux / macOS PATH lookup
  try {
    final res = await Process.run('which', ['blender']);
    if (res.exitCode == 0) {
      final found = res.stdout.toString().trim();
      if (found.isNotEmpty) return found;
    }
  } catch (_) {}

  for (final p in const ['/usr/bin/blender', '/usr/local/bin/blender', '/snap/bin/blender']) {
    if (await File(p).exists()) return p;
  }
  return null;
}

Future<String?> probeBlenderVersion(String executablePath) async {
  final exe = executablePath.trim();
  if (exe.isEmpty) return null;
  try {
    final res = await Process.run(exe, ['--version']);
    if (res.exitCode != 0) return null;
    final firstLine = res.stdout
        .toString()
        .split(RegExp(r'\r?\n'))
        .map((e) => e.trim())
        .firstWhere((e) => e.isNotEmpty, orElse: () => '');
    return firstLine.isNotEmpty ? firstLine : 'Blender OK';
  } catch (_) {
    return null;
  }
}

Future<BlenderExecResult> installBlenderViaWinget() async {
  if (!Platform.isWindows) {
    return const BlenderExecResult(
      ok: false,
      exitCode: -1,
      stderrText: 'La instalación automática con winget solo aplica en Windows.',
    );
  }
  try {
    final res = await Process.run(
      'winget',
      [
        'install',
        '-e',
        '--id',
        'BlenderFoundation.Blender',
        '--accept-package-agreements',
        '--accept-source-agreements',
      ],
      runInShell: true,
    );
    return BlenderExecResult(
      ok: res.exitCode == 0,
      exitCode: res.exitCode,
      stdoutText: res.stdout.toString(),
      stderrText: res.stderr.toString(),
    );
  } catch (e) {
    return BlenderExecResult(
      ok: false,
      exitCode: -1,
      stderrText: 'No se pudo ejecutar winget: $e',
    );
  }
}

Future<String> ensureEngineScriptsOnDisk(
  Map<String, String> bundledScripts,
) async {
  // Always sync latest bundled engine scripts to app support directory so both
  // debug runs and standalone Windows .exe builds work reliably.
  final support = await getApplicationSupportDirectory();
  final engineDir = Directory(
    '${support.path}${Platform.pathSeparator}blender_engine',
  );
  if (!await engineDir.exists()) {
    await engineDir.create(recursive: true);
  }
  for (final entry in bundledScripts.entries) {
    final target = File(
      '${engineDir.path}${Platform.pathSeparator}${entry.key}',
    );
    await target.writeAsString(entry.value, flush: true);
  }
  return '${engineDir.path}${Platform.pathSeparator}render_scene.py';
}

Future<String> resolveDefaultOutputDirectory() async {
  final docs = await getApplicationDocumentsDirectory();
  final outDir = Directory(
    '${docs.path}${Platform.pathSeparator}StoryFrameStudio_Renders',
  );
  if (!await outDir.exists()) {
    await outDir.create(recursive: true);
  }
  return outDir.path;
}

Future<String?> materializeAudioTrackToFile({
  required String audioUrl,
  required String targetPath,
}) async {
  final trimmed = audioUrl.trim();
  if (trimmed.isEmpty) return null;
  if (trimmed.startsWith('data:')) {
    final comma = trimmed.indexOf(',');
    if (comma < 0) return null;
    try {
      final bytes = base64Decode(trimmed.substring(comma + 1));
      final f = File(targetPath);
      await f.parent.create(recursive: true);
      await f.writeAsBytes(bytes, flush: true);
      return f.path;
    } catch (_) {
      return null;
    }
  }
  final localFile = File(trimmed);
  if (await localFile.exists()) return localFile.path;
  return null;
}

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
}) async {
  final tmpDir = await getTemporaryDirectory();
  final stamp = DateTime.now().millisecondsSinceEpoch;
  final jobFile = File(
    '${tmpDir.path}${Platform.pathSeparator}sf_blender_job_$stamp.json',
  );
  await jobFile.writeAsString(
    const JsonEncoder.withIndent('  ').convert(jobPayload),
    flush: true,
  );

  final outFile = File(outputFilePath);
  if (!await outFile.parent.exists()) {
    await outFile.parent.create(recursive: true);
  }

  final args = <String>[
    '--background',
    '--python-exit-code',
    '1',
    '--python',
    scriptPath,
    '--',
    '--job',
    jobFile.path,
    '--mode',
    mode,
    '--output',
    outFile.path,
    '--engine',
    engine,
    '--quality',
    quality,
    '--fps',
    fps.toString(),
    if (saveBlendPath != null && saveBlendPath.trim().isNotEmpty) ...[
      '--save-blend',
      saveBlendPath.trim(),
    ],
  ];

  try {
    final res = await Process.run(blenderExecutable, args);
    final stdoutStr = res.stdout.toString();
    final stderrStr = res.stderr.toString();
    final exists = await outFile.exists();
    Uint8List? bytes;
    if (readOutputBytes && exists) {
      bytes = await outFile.readAsBytes();
    }
    return BlenderExecResult(
      ok: res.exitCode == 0 && exists && (bytes == null || bytes.isNotEmpty),
      exitCode: res.exitCode,
      stdoutText: stdoutStr,
      stderrText: stderrStr,
      outputFilePath: exists ? outFile.path : null,
      outputBytes: bytes,
    );
  } catch (e) {
    return BlenderExecResult(
      ok: false,
      exitCode: -1,
      stderrText: 'Error ejecutando Blender: $e',
    );
  } finally {
    try {
      if (await jobFile.exists()) await jobFile.delete();
    } catch (_) {}
  }
}

Future<bool> launchBlenderGuiWithFile(
  String blenderExecutable,
  String blendFilePath,
) async {
  try {
    await Process.start(
      blenderExecutable,
      [blendFilePath],
      mode: ProcessStartMode.detached,
    );
    return true;
  } catch (_) {
    return false;
  }
}

Future<bool> revealFileInExplorer(String path) async {
  try {
    if (Platform.isWindows) {
      final isFile = await File(path).exists();
      await Process.start(
        'explorer.exe',
        isFile ? ['/select,', path] : [path],
        mode: ProcessStartMode.detached,
      );
      return true;
    } else if (Platform.isMacOS) {
      await Process.start('open', ['-R', path], mode: ProcessStartMode.detached);
      return true;
    } else if (Platform.isLinux) {
      final dir = await File(path).exists() ? File(path).parent.path : path;
      await Process.start('xdg-open', [dir], mode: ProcessStartMode.detached);
      return true;
    }
  } catch (_) {}
  return false;
}
