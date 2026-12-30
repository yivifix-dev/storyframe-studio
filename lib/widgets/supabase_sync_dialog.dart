import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/supabase_sync_service.dart';
import '../state/studio_controller.dart';

class SupabaseSyncDialog extends StatefulWidget {
  final StudioController controller;

  const SupabaseSyncDialog({super.key, required this.controller});

  @override
  State<SupabaseSyncDialog> createState() => _SupabaseSyncDialogState();
}

class _SupabaseSyncDialogState extends State<SupabaseSyncDialog> {
  late TextEditingController _urlCtrl;
  late TextEditingController _keyCtrl;
  late SyncStorageMode _mode;
  bool _busy = false;
  String? _statusMessage;
  bool _statusIsError = false;

  @override
  void initState() {
    super.initState();
    final cfg = widget.controller.supabaseConfig;
    _urlCtrl = TextEditingController(text: cfg.url);
    _keyCtrl = TextEditingController(text: cfg.anonKey);
    _mode = cfg.mode;
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _keyCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveSettings() async {
    await widget.controller.updateSupabaseConfig(
      SupabaseConfig(
        url: _urlCtrl.text.trim(),
        anonKey: _keyCtrl.text.trim(),
        mode: _mode,
      ),
    );
    if (!mounted) return;
    setState(() {
      _statusIsError = false;
      _statusMessage = _mode == SyncStorageMode.cloudSync
          ? 'Configuración guardada (Sincronización con Supabase activa).'
          : 'Modo local activado (datos guardados en tu dispositivo).';
    });
  }

  Future<void> _testConnection() async {
    setState(() {
      _busy = true;
      _statusMessage = null;
    });
    try {
      final msg = await widget.controller.syncService.testConnection(
        url: _urlCtrl.text,
        anonKey: _keyCtrl.text,
      );
      if (!mounted) return;
      setState(() {
        _statusIsError = false;
        _statusMessage = msg;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusIsError = true;
        _statusMessage =
            'No se pudo conectar. Verifica URL, Anon Key y que hayas ejecutado el SQL en tu nuevo proyecto Supabase.\nDetalle: $e';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pushToCloud() async {
    await _saveSettings();
    setState(() {
      _busy = true;
      _statusMessage = null;
    });
    try {
      final msg = await widget.controller.pushAllProjectsToSupabase();
      if (!mounted) return;
      setState(() {
        _statusIsError = false;
        _statusMessage = msg;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusIsError = true;
        _statusMessage = 'Error al subir a Supabase: $e';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pullFromCloud() async {
    await _saveSettings();
    setState(() {
      _busy = true;
      _statusMessage = null;
    });
    try {
      final msg = await widget.controller.pullProjectsFromSupabase();
      if (!mounted) return;
      setState(() {
        _statusIsError = false;
        _statusMessage = msg;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusIsError = true;
        _statusMessage = 'Error al descargar desde Supabase: $e';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Icon(Icons.cloud_sync_outlined, color: cs.primary),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Sincronización Local y Nube (Supabase)',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Tu app personal funciona 100% offline en el dispositivo y se sincroniza automáticamente con tu proyecto de Supabase cuando activas el modo Nube.',
                style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: 16),

              // Mode Selector
              SegmentedButton<SyncStorageMode>(
                segments: const [
                  ButtonSegment(
                    value: SyncStorageMode.localOnly,
                    icon: Icon(Icons.smartphone_outlined, size: 18),
                    label: Text('Solo Local (Dispositivo)'),
                  ),
                  ButtonSegment(
                    value: SyncStorageMode.cloudSync,
                    icon: Icon(Icons.cloud_done_outlined, size: 18),
                    label: Text('Local + Nube Supabase'),
                  ),
                ],
                selected: {_mode},
                onSelectionChanged: (s) => setState(() => _mode = s.first),
              ),
              const SizedBox(height: 16),

              // Credentials
              TextField(
                controller: _urlCtrl,
                decoration: const InputDecoration(
                  labelText: 'Supabase Project URL',
                  hintText: 'https://tu-proyecto.supabase.co',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.link),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _keyCtrl,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Supabase Anon / Publishable Key',
                  hintText: 'eyJhbGciOi... o sb_publishable_...',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.key_outlined),
                ),
              ),
              const SizedBox(height: 14),

              // Action buttons
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: _busy ? null : _saveSettings,
                    icon: const Icon(Icons.save_outlined, size: 16),
                    label: const Text('Guardar modo'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _testConnection,
                    icon: const Icon(Icons.wifi_tethering, size: 16),
                    label: const Text('Probar conexión'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: _busy ? null : _pushToCloud,
                    icon: const Icon(Icons.cloud_upload_outlined, size: 16),
                    label: const Text('Subir a Supabase'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: _busy ? null : _pullFromCloud,
                    icon: const Icon(Icons.cloud_download_outlined, size: 16),
                    label: const Text('Traer de Supabase'),
                  ),
                ],
              ),

              if (_busy) ...[
                const SizedBox(height: 12),
                const LinearProgressIndicator(),
              ],

              if (_statusMessage != null) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _statusIsError
                        ? cs.errorContainer
                        : cs.primaryContainer.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    _statusMessage!,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: _statusIsError
                          ? cs.onErrorContainer
                          : cs.onPrimaryContainer,
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 18),
              const Divider(),
              const SizedBox(height: 10),

              // Step-by-step SQL copy helper for brand-new Supabase project
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      '¿Nuevo proyecto en Supabase? Copia el SQL en 1 clic:',
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () {
                      Clipboard.setData(
                        const ClipboardData(
                          text: SupabaseSyncService.setupSqlSnippet,
                        ),
                      );
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'SQL copiado. Pégalo en Supabase → SQL Editor → Run.',
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.copy, size: 15),
                    label: const Text('Copiar SQL'),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Crea las tablas sb_projects, sb_characters, sb_locations, sb_props, sb_episodes, sb_scenes, sb_audio_tracks y el bucket público storyboard-media (también guardado en supabase/migrations/001_storyboard_schema.sql).',
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
