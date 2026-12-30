import 'package:flutter/material.dart';

import '../models/agent_models.dart';
import '../state/studio_controller.dart';

class GeminiConfigDialog extends StatefulWidget {
  final StudioController controller;

  const GeminiConfigDialog({super.key, required this.controller});

  @override
  State<GeminiConfigDialog> createState() => _GeminiConfigDialogState();
}

class _GeminiConfigDialogState extends State<GeminiConfigDialog> {
  late TextEditingController _apiKeyCtrl;
  late TextEditingController _fastCtrl;
  late TextEditingController _writerCtrl;
  late TextEditingController _imageCtrl;
  late TextEditingController _budgetCtrl;
  late bool _pauseBetweenSteps;
  late List<String> _discoveredModels;
  bool _obscureKey = true;
  bool _testing = false;
  String? _statusMsg;
  bool _statusIsError = false;

  @override
  void initState() {
    super.initState();
    final cfg = widget.controller.geminiConfig;
    _apiKeyCtrl = TextEditingController(text: cfg.apiKey);
    _fastCtrl = TextEditingController(text: cfg.fastModel);
    _writerCtrl = TextEditingController(text: cfg.writerModel);
    _imageCtrl = TextEditingController(text: cfg.imageModel);
    _budgetCtrl = TextEditingController(text: cfg.tokenBudgetLimit.toString());
    _pauseBetweenSteps = cfg.pauseBetweenSteps;
    _discoveredModels = List<String>.from(cfg.discoveredModels);
  }

  @override
  void dispose() {
    _apiKeyCtrl.dispose();
    _fastCtrl.dispose();
    _writerCtrl.dispose();
    _imageCtrl.dispose();
    _budgetCtrl.dispose();
    super.dispose();
  }

  Future<void> _testConnection() async {
    setState(() {
      _testing = true;
      _statusMsg = null;
      _statusIsError = false;
    });
    try {
      final models = await widget.controller.geminiService
          .testAndListModels(apiKeyOverride: _apiKeyCtrl.text);
      if (mounted) {
        setState(() {
          _discoveredModels = models;
          _statusMsg =
              'Conexión exitosa con Google Gemini API (${models.length} modelos disponibles en tu API Key).';
          _statusIsError = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _statusMsg = e.toString().replaceFirst('Exception: ', '');
          _statusIsError = true;
        });
      }
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<void> _save() async {
    final limit = int.tryParse(_budgetCtrl.text.trim()) ?? 100000;
    await widget.controller.updateGeminiConfig(
      GeminiConfig(
        apiKey: _apiKeyCtrl.text.trim(),
        fastModel: _fastCtrl.text.trim().isEmpty
            ? GeminiConfig.recommendedFastModels.first
            : _fastCtrl.text.trim(),
        writerModel: _writerCtrl.text.trim().isEmpty
            ? GeminiConfig.recommendedWriterModels.first
            : _writerCtrl.text.trim(),
        imageModel: _imageCtrl.text.trim().isEmpty
            ? GeminiConfig.recommendedImageModels.first
            : _imageCtrl.text.trim(),
        pauseBetweenSteps: _pauseBetweenSteps,
        tokenBudgetLimit: limit.clamp(5000, 10000000),
        discoveredModels: _discoveredModels,
      ),
    );
    if (mounted) Navigator.of(context).pop();
  }

  Widget _modelPickerField({
    required String label,
    required String helper,
    required TextEditingController ctrl,
    required List<String> presets,
  }) {
    final allSuggestions = <String>{
      ...presets,
      ..._discoveredModels.where(
        (m) => label.toLowerCase().contains('imagen')
            ? m.contains('image')
            : !m.contains('tts') && !m.contains('embedding'),
      ),
    }.take(8).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: ctrl,
          decoration: InputDecoration(
            labelText: label,
            helperText: helper,
            border: const OutlineInputBorder(),
            isDense: true,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: allSuggestions.map((m) {
            final selected = ctrl.text.trim() == m;
            return ChoiceChip(
              visualDensity: VisualDensity.compact,
              label: Text(m, style: const TextStyle(fontSize: 11)),
              selected: selected,
              onSelected: (_) => setState(() => ctrl.text = m),
            );
          }).toList(),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Dialog(
      insetPadding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 660, maxHeight: 780),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
              child: Row(
                children: [
                  Icon(Icons.auto_awesome, color: cs.primary),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Conexión API de Google Gemini (Agentes IA)',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w800),
                        ),
                        Text(
                          'Tu API Key se guarda únicamente de forma local en tu dispositivo (nunca se sube a Supabase).',
                          style: TextStyle(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      key: const Key('input_gemini_api_key'),
                      controller: _apiKeyCtrl,
                      obscureText: _obscureKey,
                      decoration: InputDecoration(
                        labelText: 'Gemini API Key (Google AI Studio)',
                        hintText: 'AIzaSy...',
                        border: const OutlineInputBorder(),
                        prefixIcon: const Icon(Icons.vpn_key_outlined),
                        suffixIcon: IconButton(
                          tooltip: _obscureKey ? 'Mostrar' : 'Ocultar',
                          onPressed: () =>
                              setState(() => _obscureKey = !_obscureKey),
                          icon: Icon(_obscureKey
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        FilledButton.tonalIcon(
                          onPressed: _testing ? null : _testConnection,
                          icon: _testing
                              ? const SizedBox(
                                  width: 15,
                                  height: 15,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.wifi_tethering, size: 17),
                          label: const Text('Probar y detectar modelos'),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Obtén tu clave en aistudio.google.com/apikey',
                            style: TextStyle(
                                fontSize: 12, color: cs.onSurfaceVariant),
                          ),
                        ),
                      ],
                    ),
                    if (_statusMsg != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: _statusIsError
                              ? cs.errorContainer
                              : const Color(0xFF059669).withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          _statusMsg!,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: _statusIsError
                                ? cs.onErrorContainer
                                : const Color(0xFF047857),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    const Text(
                      'Enrutamiento de Modelos (Ahorro inteligente de tokens)',
                      style:
                          TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                    ),
                    const SizedBox(height: 10),
                    _modelPickerField(
                      label: 'Modelo rápido (Agente 1 Ideador y Agente 2 Crítico)',
                      helper:
                          'Ideal usar Flash-Lite para lluvia de ideas y puntuación con mínimo gasto.',
                      ctrl: _fastCtrl,
                      presets: GeminiConfig.recommendedFastModels,
                    ),
                    const SizedBox(height: 14),
                    _modelPickerField(
                      label:
                          'Modelo creativo (Agente 3 Guionista 5 Actos y Agente 4 Director Storyboard)',
                      helper:
                          'Mejor razonamiento narrativo y continuidad visual sin alucinaciones.',
                      ctrl: _writerCtrl,
                      presets: GeminiConfig.recommendedWriterModels,
                    ),
                    const SizedBox(height: 14),
                    _modelPickerField(
                      label:
                          'Modelo de Imagen multimodal (Agente 5 Artista de Keyframes)',
                      helper:
                          'Acepta tus Hojas de Personaje (Turnaround 360°) y escenarios como referencia directa.',
                      ctrl: _imageCtrl,
                      presets: GeminiConfig.recommendedImageModels,
                    ),
                    const SizedBox(height: 18),
                    const Divider(),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Pausar entre agentes para tu aprobación',
                        style: TextStyle(
                            fontWeight: FontWeight.w600, fontSize: 13.5),
                      ),
                      subtitle: const Text(
                        'Evita gastar tokens o generar imágenes sobre ideas/guiones que aún no apruebas.',
                        style: TextStyle(fontSize: 12),
                      ),
                      value: _pauseBetweenSteps,
                      onChanged: (v) => setState(() => _pauseBetweenSteps = v),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: 260,
                      child: TextField(
                        controller: _budgetCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Alerta de presupuesto (tokens/sesión)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancelar'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: _save,
                    icon: const Icon(Icons.save_outlined, size: 17),
                    label: const Text('Guardar configuración Gemini'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
