import 'dart:async';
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
  Process? _process;
  bool _paused = false;
  bool _cancelled = false;

  bool get isActive => _process != null;
  bool get isPaused => _paused;
  bool get isCancelled => _cancelled;

  void attach(Process proc) {
    _process = proc;
    _paused = false;
    _cancelled = false;
  }

  void detach() {
    _process = null;
    _paused = false;
  }

  Future<bool> _winSuspendOrResume(int pid, {required bool suspend}) async {
    final fn = suspend ? 'NtSuspendProcess' : 'NtResumeProcess';
    final psScript = '''
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class SFProcCtrl {
  [DllImport("kernel32.dll", SetLastError=true)]
  public static extern IntPtr OpenProcess(uint access, bool inherit, int pid);
  [DllImport("kernel32.dll", SetLastError=true)]
  public static extern bool CloseHandle(IntPtr h);
  [DllImport("ntdll.dll")]
  public static extern int NtSuspendProcess(IntPtr h);
  [DllImport("ntdll.dll")]
  public static extern int NtResumeProcess(IntPtr h);
}
"@
\$h = [SFProcCtrl]::OpenProcess(0x0800, \$false, $pid)
if (\$h -eq [IntPtr]::Zero) { exit 2 }
\$r = [SFProcCtrl]::$fn(\$h)
[void][SFProcCtrl]::CloseHandle(\$h)
exit \$r
''';
    try {
      final res = await Process.run(
        'powershell',
        ['-NoProfile', '-NonInteractive', '-Command', psScript],
      );
      return res.exitCode == 0;
    } catch (_) {
      return false;
    }
  }

  Future<bool> pause() async {
    final proc = _process;
    if (proc == null || _paused || _cancelled) return false;
    bool ok = false;
    if (Platform.isWindows) {
      ok = await _winSuspendOrResume(proc.pid, suspend: true);
    } else {
      ok = Process.killPid(proc.pid, ProcessSignal.sigstop);
    }
    if (ok) _paused = true;
    return ok;
  }

  Future<bool> resume() async {
    final proc = _process;
    if (proc == null || !_paused) return false;
    bool ok = false;
    if (Platform.isWindows) {
      ok = await _winSuspendOrResume(proc.pid, suspend: false);
    } else {
      ok = Process.killPid(proc.pid, ProcessSignal.sigcont);
    }
    if (ok) _paused = false;
    return ok;
  }

  Future<bool> cancel() async {
    final proc = _process;
    if (proc == null) return false;
    _cancelled = true;
    _paused = false;
    try {
      if (Platform.isWindows) {
        final res = await Process.run(
          'taskkill',
          ['/PID', '${proc.pid}', '/T', '/F'],
        );
        return res.exitCode == 0 || proc.kill(ProcessSignal.sigkill);
      } else {
        // Ensure a suspended Unix process wakes up and exits immediately.
        Process.killPid(proc.pid, ProcessSignal.sigcont);
        return proc.kill(ProcessSignal.sigkill);
      }
    } catch (_) {
      return proc.kill();
    }
  }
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
  void Function(String line)? onOutputLine,
  BlenderProcessControl? control,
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

  final stdoutLines = <String>[];
  final stderrLines = <String>[];
  const maxStoredLines = 400;

  try {
    final proc = await Process.start(
      blenderExecutable,
      args,
      environment: const {'PYTHONUNBUFFERED': '1'},
    );
    control?.attach(proc);

    final outDone = Completer<void>();
    final errDone = Completer<void>();

    proc.stdout
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .listen(
          (line) {
            if (stdoutLines.length >= maxStoredLines) {
              stdoutLines.removeAt(0);
            }
            stdoutLines.add(line);
            onOutputLine?.call(line);
          },
          onDone: () {
            if (!outDone.isCompleted) outDone.complete();
          },
          onError: (_) {
            if (!outDone.isCompleted) outDone.complete();
          },
        );

    proc.stderr
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .listen(
          (line) {
            if (stderrLines.length >= maxStoredLines) {
              stderrLines.removeAt(0);
            }
            stderrLines.add(line);
          },
          onDone: () {
            if (!errDone.isCompleted) errDone.complete();
          },
          onError: (_) {
            if (!errDone.isCompleted) errDone.complete();
          },
        );

    final exitCode = await proc.exitCode;
    await Future.wait([outDone.future, errDone.future]);

    final wasCancelled = control?.isCancelled ?? false;
    final exists = !wasCancelled && await outFile.exists();
    Uint8List? bytes;
    if (readOutputBytes && exists) {
      bytes = await outFile.readAsBytes();
    }
    return BlenderExecResult(
      ok: !wasCancelled &&
          exitCode == 0 &&
          exists &&
          (bytes == null || bytes.isNotEmpty),
      exitCode: exitCode,
      stdoutText: stdoutLines.join('\n'),
      stderrText: wasCancelled
          ? 'Renderizado cancelado por el usuario.'
          : stderrLines.join('\n'),
      outputFilePath: exists ? outFile.path : null,
      outputBytes: bytes,
      cancelled: wasCancelled,
    );
  } catch (e) {
    return BlenderExecResult(
      ok: false,
      exitCode: -1,
      stderrText: 'Error ejecutando Blender: $e',
    );
  } finally {
    control?.detach();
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

Future<BlenderExecResult> runBlenderPreviewScript({
  required String blenderExecutable,
  required String renderSceneScriptPath,
  required String scriptName,
  required Map<String, dynamic> payload,
  required String outputPngPath,
  void Function(String line)? onOutputLine,
}) async {
  final scriptFile = File(
    '${File(renderSceneScriptPath).parent.path}${Platform.pathSeparator}$scriptName',
  );
  final tmpDir = await getTemporaryDirectory();
  final stamp = DateTime.now().millisecondsSinceEpoch;
  final payloadFile = File(
    '${tmpDir.path}${Platform.pathSeparator}sf_char_preview_$stamp.json',
  );
  await payloadFile.writeAsString(
    const JsonEncoder.withIndent('  ').convert(payload),
    flush: true,
  );

  final outFile = File(outputPngPath);
  if (!await outFile.parent.exists()) {
    await outFile.parent.create(recursive: true);
  }

  final stdoutLines = <String>[];
  final stderrLines = <String>[];
  try {
    final proc = await Process.start(
      blenderExecutable,
      [
        '--background',
        '--python-exit-code',
        '1',
        '--python',
        scriptFile.path,
        '--',
        payloadFile.path,
      ],
      environment: const {'PYTHONUNBUFFERED': '1'},
    );
    final outSub = proc.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((line) {
      stdoutLines.add(line);
      onOutputLine?.call(line);
    });
    final errSub = proc.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((line) {
      stderrLines.add(line);
    });

    final exitCode = await proc.exitCode;
    await outSub.cancel();
    await errSub.cancel();
    final ok = exitCode == 0 && await outFile.exists();
    final bytes = ok ? await outFile.readAsBytes() : null;
    return BlenderExecResult(
      ok: ok,
      exitCode: exitCode,
      stdoutText: stdoutLines.join('\n'),
      stderrText: stderrLines.join('\n'),
      outputFilePath: ok ? outFile.path : null,
      outputBytes: bytes,
    );
  } catch (e) {
    return BlenderExecResult(
      ok: false,
      exitCode: -1,
      stdoutText: stdoutLines.join('\n'),
      stderrText: '$e\n${stderrLines.join('\n')}',
    );
  } finally {
    try {
      if (await payloadFile.exists()) await payloadFile.delete();
    } catch (_) {}
  }
}

Future<void> writeTextFileToPath(String path, String content) async {
  final file = File(path);
  if (!await file.parent.exists()) {
    await file.parent.create(recursive: true);
  }
  await file.writeAsString(content, flush: true);
}

Future<Uint8List?> readBinaryFileBytes(String path) async {
  final file = File(path);
  if (!await file.exists()) return null;
  return file.readAsBytes();
}

String filePathToUriString(String path) => Uri.file(path).toString();

