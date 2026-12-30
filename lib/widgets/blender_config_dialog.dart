import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/blender_render_service.dart';
import '../state/studio_controller.dart';

class BlenderConfigDialog extends StatefulWidget {
  final StudioController controller;

  const BlenderConfigDialog({super.key, required this.controller});

  @override
  State<BlenderConfigDialog> createState() => _BlenderConfigDialogState();
}

class _BlenderConfigDialogState extends State<BlenderConfigDialog> {
  late TextEditingController _exeCtrl;
  late TextEditingController _outDirCtrl;
  late String _engine;
  late String _quality;
  late int _fps;
  bool _busy = false;
  String? _statusMsg;
  bool _statusIsError = false;

  BlenderRenderService get _service => widget.controller.blenderService;

  @override
  void initState() {
    super.initState();
    final cfg = _service.config;
    _exeCtrl = TextEditingController(text: cfg.executablePath);
    _outDirCtrl = TextEditingController(text: cfg.outputDir);
    _engine = cfg.engine;
    _quality = cfg.quality;
    _fps = cfg.fps;
  }

  @override
  void dispose() {
    _exeCtrl.dispose();
    _outDirCtrl.dispose();
    super.dispose();
  }

  Future<void> _autoDetect() async {
    setState(() {
      _busy = true;
      _statusMsg = 'Buscando Blender en tu equipo...';
      _statusIsError = false;
    });
    final found = await _service.autoDetectAndVerify();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _exeCtrl.text = _service.config.executablePath;
      if (found != null) {
        _statusMsg = 'Detectado: $found';
        _statusIsError = false;
      } else {
        _statusMsg =
            'No se encontró Blender instalado aún. Usa el botón "Instalar Blender en Windows" o descárgalo gratis desde blender.org.';
        _statusIsError = true;
      }
    });
  }

  Future<void> _installWindows() async {
    setState(() {
      _busy = true;
      _statusMsg =
          'Instalando Blender oficial con Windows winget (puede tardar 1–2 minutos)...';
      _statusIsError = false;
    });
    final res = await _service.installBlenderOnWindows();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _exeCtrl.text = _service.config.executablePath;
      _statusIsError = !res.ok;
      _statusMsg = res.ok
          ? (_service.config.isReady
              ? '¡Blender instalado y listo! (${_service.config.detectedVersion})'
              : 'Instalación finalizada. Pulsa "Auto-detectar" para confirmar la ruta.')
          : 'No se pudo completar vía winget. Puedes abrir blender.org/download e instalar el .msi en 1 minuto.\n${res.stderrText}';
    });
  }

  Future<void> _pickBlenderExe() async {
    final files = await FilePicker.pickFiles(
      dialogTitle: 'Seleccionar ejecutable de Blender (blender.exe)',
    );
    if (files.isEmpty) return;
    final path = files.first.path;
    if (path != null && path.isNotEmpty) {
      setState(() => _exeCtrl.text = path);
    }
  }

  Future<void> _pickOutputFolder() async {
    final uri = await FilePicker.pickDirectory(
      dialogTitle: 'Carpeta donde guardar previews PNG y videos MP4',
    );
    if (uri != null) {
      final dir = uri.scheme == 'file' ? uri.toFilePath() : uri.toString();
      if (dir.isNotEmpty) {
        setState(() => _outDirCtrl.text = dir);
      }
    }
  }

  Future<void> _saveAndTest() async {
    setState(() {
      _busy = true;
      _statusMsg = 'Guardando y verificando Blender...';
      _statusIsError = false;
    });
    await _service.saveConfig(
      _service.config.copyWith(
        executablePath: _exeCtrl.text.trim(),
        engine: _engine,
        quality: _quality,
        fps: _fps,
        outputDir: _outDirCtrl.text.trim(),
      ),
    );
    if (!mounted) return;
    final ready = _service.config.isReady;
    setState(() {
      _busy = false;
      _statusIsError = !ready;
      _statusMsg = ready
          ? 'Listo para renderizar: ${_service.config.detectedVersion}'
          : 'Ruta guardada, pero no se pudo ejecutar Blender en esa ruta.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final cfg = _service.config;
    final desktop = _service.isDesktopSupported;

    return AlertDialog(
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: const Color(0xFFEA580C).withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(
              Icons.view_in_ar_rounded,
              color: Color(0xFFEA580C),
              size: 20,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Motor Blender 3D (Estilo Roblox)',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
                Text(
                  'Render de Previews PNG y Videos MP4 en segundos sin créditos IA',
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w400),
                ),
              ],
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: SizedBox(
          width: 560,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Status Banner
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: cfg.isReady
                      ? const Color(0xFF059669).withValues(alpha: 0.10)
                      : const Color(0xFFD97706).withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: cfg.isReady
                        ? const Color(0xFF059669).withValues(alpha: 0.35)
                        : const Color(0xFFD97706).withValues(alpha: 0.40),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      cfg.isReady
                          ? Icons.check_circle_outline
                          : Icons.info_outline,
                      color: cfg.isReady
                          ? const Color(0xFF059669)
                          : const Color(0xFFB45309),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        !desktop
                            ? 'Estás en modo Web. Para renderizar localmente con Blender ejecuta StoryFrame Studio en Windows Desktop (o exporta el JSON 3D desde la pestaña Prompts IA).'
                            : (cfg.isReady
                                ? 'Conectado: ${cfg.detectedVersion}\nListo para generar Previews PNG y Videos MP4 directo desde el Storyboard.'
                                : 'Blender no detectado todavía en este equipo. Puedes instalarlo gratis con 1 clic abajo (Windows) o descargarlo de blender.org.'),
                        style: const TextStyle(fontSize: 12.5, height: 1.35),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Quick Install / Detect Actions
              if (desktop) ...[
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (_service.isWindows && !cfg.isReady)
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFEA580C),
                        ),
                        onPressed: _busy ? null : _installWindows,
                        icon: const Icon(Icons.download_for_offline_outlined,
                            size: 17),
                        label: const Text('Instalar Blender en Windows (winget)'),
                      ),
                    FilledButton.tonalIcon(
                      onPressed: _busy ? null : _autoDetect,
                      icon: const Icon(Icons.search_rounded, size: 17),
                      label: const Text('Auto-detectar Blender'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => launchUrl(
                        Uri.parse('https://www.blender.org/download/'),
                        mode: LaunchMode.externalApplication,
                      ),
                      icon: const Icon(Icons.open_in_new, size: 15),
                      label: const Text('Descargar de blender.org'),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
              ],

              // Executable Path
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _exeCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Ruta del ejecutable de Blender',
                        hintText:
                            r'C:\Program Files\Blender Foundation\Blender 4.3\blender.exe',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  if (desktop) ...[
                    const SizedBox(width: 8),
                    IconButton.outlined(
                      tooltip: 'Buscar blender.exe',
                      onPressed: _busy ? null : _pickBlenderExe,
                      icon: const Icon(Icons.folder_open_outlined, size: 19),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),

              // Output Renders Directory
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _outDirCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Carpeta de salida (Previews PNG y Videos MP4)',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  if (desktop) ...[
                    const SizedBox(width: 8),
                    IconButton.outlined(
                      tooltip: 'Elegir carpeta de salida',
                      onPressed: _busy ? null : _pickOutputFolder,
                      icon: const Icon(Icons.create_new_folder_outlined,
                          size: 19),
                    ),
                    if (_outDirCtrl.text.trim().isNotEmpty)
                      IconButton.outlined(
                        tooltip: 'Abrir carpeta en el Explorador',
                        onPressed: () =>
                            _service.revealPathInExplorer(_outDirCtrl.text.trim()),
                        icon: const Icon(Icons.launch_rounded, size: 18),
                      ),
                  ],
                ],
              ),
              const SizedBox(height: 14),

              // Render Engine, Quality & FPS
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _engine,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Motor de Render',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'auto',
                          child: Text('Auto (EEVEE rápido)',
                              style: TextStyle(fontSize: 12.5)),
                        ),
                        DropdownMenuItem(
                          value: 'eevee',
                          child: Text('EEVEE (Tiempo real)',
                              style: TextStyle(fontSize: 12.5)),
                        ),
                        DropdownMenuItem(
                          value: 'cycles',
                          child: Text('Cycles (Raytracing)',
                              style: TextStyle(fontSize: 12.5)),
                        ),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _engine = v);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _quality,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Calidad / Velocidad',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'fast',
                          child: Text('Rápido (540p)',
                              style: TextStyle(fontSize: 12.5)),
                        ),
                        DropdownMenuItem(
                          value: 'medium',
                          child: Text('Medio (720p+)',
                              style: TextStyle(fontSize: 12.5)),
                        ),
                        DropdownMenuItem(
                          value: 'high',
                          child: Text('Alto (1080p HD)',
                              style: TextStyle(fontSize: 12.5)),
                        ),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _quality = v);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 96,
                    child: DropdownButtonFormField<int>(
                      initialValue: _fps,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'FPS',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: const [
                        DropdownMenuItem(value: 24, child: Text('24 fps')),
                        DropdownMenuItem(value: 30, child: Text('30 fps')),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _fps = v);
                      },
                    ),
                  ),
                ],
              ),

              if (_busy) ...[
                const SizedBox(height: 12),
                const LinearProgressIndicator(),
              ],
              if (_statusMsg != null) ...[
                const SizedBox(height: 10),
                Text(
                  _statusMsg!,
                  style: TextStyle(
                    fontSize: 12,
                    color: _statusIsError ? cs.error : const Color(0xFF059669),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Cerrar'),
        ),
        FilledButton.icon(
          onPressed: _busy ? null : _saveAndTest,
          icon: const Icon(Icons.check, size: 17),
          label: const Text('Guardar y Probar'),
        ),
      ],
    );
  }
}
