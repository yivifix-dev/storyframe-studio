import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../models/agent_models.dart';
import '../state/studio_controller.dart';

class GeminiConfigDialog extends StatefulWidget {
  final StudioController controller;

  const GeminiConfigDialog({super.key, required this.controller});

  @override
  State<GeminiConfigDialog> createState() => _GeminiConfigDialogState();
}

class _GeminiConfigDialogState extends State<GeminiConfigDialog>
    with SingleTickerProviderStateMixin {
  final Uuid _uuid = const Uuid();
  late TabController _tabCtrl;

  late List<AiApiProfile> _profiles;
  late Map<AgentStageId, AgentModelAssignment> _routes;
  late Map<AgentStageId, TextEditingController> _modelCtrls;
  late TextEditingController _budgetCtrl;
  late bool _pauseBetweenSteps;

  String? _editingProfileId;
  late TextEditingController _profNameCtrl;
  late TextEditingController _profKeyCtrl;
  late TextEditingController _profUrlCtrl;
  late TextEditingController _profNotesCtrl;
  AiProviderType _profProvider = AiProviderType.gemini;
  bool _obscureKey = true;
  bool _testing = false;
  String? _statusMsg;
  bool _statusIsError = false;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 2, vsync: this);
    final cfg = widget.controller.geminiConfig;

    _profiles = List<AiApiProfile>.from(cfg.profiles);
    if (_profiles.isEmpty) {
      _profiles = [
        AiApiProfile(
          id: 'gemini_primary',
          name: 'Gemini Principal (Gratis / AI Studio)',
          provider: AiProviderType.gemini,
          apiKey: cfg.apiKey,
          discoveredModels: cfg.discoveredModels,
        ),
      ];
    }

    _routes = {};
    _modelCtrls = {};
    for (final stage in AgentStageId.values) {
      final existing = cfg.stageAssignments[stage];
      final fallbackProfileId = _profiles.first.id;
      final profileId = (existing != null &&
              _profiles.any((p) => p.id == existing.profileId))
          ? existing.profileId
          : fallbackProfileId;
      final prof = _profiles.firstWhere((p) => p.id == profileId);
      final model = (existing != null && existing.model.trim().isNotEmpty)
          ? existing.model.trim()
          : cfg.defaultModelForStage(stage, provider: prof.provider);
      _routes[stage] = AgentModelAssignment(profileId: profileId, model: model);
      _modelCtrls[stage] = TextEditingController(text: model);
    }

    _budgetCtrl = TextEditingController(text: cfg.tokenBudgetLimit.toString());
    _pauseBetweenSteps = cfg.pauseBetweenSteps;

    _profNameCtrl = TextEditingController();
    _profKeyCtrl = TextEditingController();
    _profUrlCtrl = TextEditingController();
    _profNotesCtrl = TextEditingController();
    _selectProfileForEdit(_profiles.first);
  }

  void _selectProfileForEdit(AiApiProfile p) {
    _editingProfileId = p.id;
    _profNameCtrl.text = p.name;
    _profKeyCtrl.text = p.apiKey;
    _profUrlCtrl.text = p.baseUrl;
    _profNotesCtrl.text = p.notes;
    _profProvider = p.provider;
    _statusMsg = null;
    _statusIsError = false;
  }

  void _commitCurrentProfileEdits() {
    if (_editingProfileId == null) return;
    final idx = _profiles.indexWhere((p) => p.id == _editingProfileId);
    if (idx < 0) return;
    final cur = _profiles[idx];
    _profiles[idx] = cur.copyWith(
      name: _profNameCtrl.text.trim().isEmpty
          ? cur.name
          : _profNameCtrl.text.trim(),
      provider: _profProvider,
      apiKey: _profKeyCtrl.text.trim(),
      baseUrl: _profUrlCtrl.text.trim(),
      notes: _profNotesCtrl.text.trim(),
    );
  }

  void _addPresetProfile({
    required String name,
    required AiProviderType provider,
    String baseUrl = '',
    String notes = '',
    bool assignToKeyframeArtist = false,
  }) {
    _commitCurrentProfileEdits();
    final created = AiApiProfile(
      id: _uuid.v4(),
      name: name,
      provider: provider,
      baseUrl: baseUrl,
      notes: notes,
    );
    setState(() {
      _profiles = [..._profiles, created];
      _selectProfileForEdit(created);
      if (assignToKeyframeArtist) {
        const defaultImg = 'gemini-nano-banana-3';
        _routes[AgentStageId.keyframeArtist] = AgentModelAssignment(
          profileId: created.id,
          model: defaultImg,
        );
        _modelCtrls[AgentStageId.keyframeArtist]?.text = defaultImg;
        _statusMsg =
            'Perfil "$name" creado y asignado al Agente 5 (Artista Keyframes · Nano Banana). Pega aquí tu API Key paga y pulsa "Probar y detectar modelos".';
        _statusIsError = false;
      }
    });
  }

  void _deleteProfile(String profileId) {
    if (_profiles.length <= 1) return;
    _commitCurrentProfileEdits();
    final remaining = _profiles.where((p) => p.id != profileId).toList();
    final fallback = remaining.first;
    setState(() {
      _profiles = remaining;
      for (final stage in AgentStageId.values) {
        if (_routes[stage]?.profileId == profileId) {
          final nextModel = widget.controller.geminiConfig
              .defaultModelForStage(stage, provider: fallback.provider);
          _routes[stage] = AgentModelAssignment(
            profileId: fallback.id,
            model: nextModel,
          );
          _modelCtrls[stage]?.text = nextModel;
        }
      }
      if (_editingProfileId == profileId) {
        _selectProfileForEdit(fallback);
      }
    });
  }

  Future<void> _testActiveProfile() async {
    _commitCurrentProfileEdits();
    final idx = _profiles.indexWhere((p) => p.id == _editingProfileId);
    if (idx < 0) return;
    final target = _profiles[idx];

    setState(() {
      _testing = true;
      _statusMsg = null;
      _statusIsError = false;
    });
    try {
      final models = await widget.controller.geminiService
          .testAndListModelsForProfile(target);
      if (!mounted) return;
      setState(() {
        _profiles[idx] = target.copyWith(discoveredModels: models);
        final imageCount = models
            .where((m) =>
                m.toLowerCase().contains('image') ||
                m.toLowerCase().contains('banana') ||
                m.toLowerCase().contains('imagen'))
            .length;
        _statusMsg =
            'Conexión exitosa con "${target.name}" (${models.length} modelos detectados${imageCount > 0 ? ", $imageCount de imagen / Nano Banana" : ""}).';
        _statusIsError = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusMsg = e.toString().replaceFirst('Exception: ', '');
        _statusIsError = true;
      });
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<void> _save() async {
    _commitCurrentProfileEdits();
    final finalRoutes = <AgentStageId, AgentModelAssignment>{};
    for (final stage in AgentStageId.values) {
      final cur = _routes[stage]!;
      final typedModel = _modelCtrls[stage]?.text.trim() ?? '';
      final prof = _profiles
          .where((p) => p.id == cur.profileId)
          .firstOrNull ?? _profiles.first;
      final model = typedModel.isNotEmpty
          ? typedModel
          : widget.controller.geminiConfig
              .defaultModelForStage(stage, provider: prof.provider);
      finalRoutes[stage] = AgentModelAssignment(
        profileId: prof.id,
        model: model,
      );
    }

    final firstGemini = _profiles
        .where((p) => p.provider == AiProviderType.gemini && p.hasApiKey)
        .firstOrNull;
    final limit = int.tryParse(_budgetCtrl.text.trim()) ?? 100000;

    await widget.controller.updateGeminiConfig(
      GeminiConfig(
        apiKey: firstGemini?.apiKey ?? '',
        fastModel: finalRoutes[AgentStageId.ideator]?.model ??
            GeminiConfig.recommendedFastModels.first,
        writerModel: finalRoutes[AgentStageId.screenwriter]?.model ??
            GeminiConfig.recommendedWriterModels.first,
        imageModel: finalRoutes[AgentStageId.keyframeArtist]?.model ??
            GeminiConfig.recommendedImageModels.first,
        pauseBetweenSteps: _pauseBetweenSteps,
        tokenBudgetLimit: limit.clamp(5000, 10000000),
        discoveredModels: firstGemini?.discoveredModels ?? const [],
        profiles: _profiles,
        stageAssignments: finalRoutes,
      ),
    );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _budgetCtrl.dispose();
    _profNameCtrl.dispose();
    _profKeyCtrl.dispose();
    _profUrlCtrl.dispose();
    _profNotesCtrl.dispose();
    for (final c in _modelCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  List<String> _suggestedModelsFor(AiApiProfile prof, AgentStageId stage) {
    final isImage = stage == AgentStageId.keyframeArtist;
    final basePresets = switch (prof.provider) {
      AiProviderType.gemini => isImage
          ? GeminiConfig.recommendedImageModels
          : (stage == AgentStageId.ideator || stage == AgentStageId.critic
              ? GeminiConfig.recommendedFastModels
              : GeminiConfig.recommendedWriterModels),
      AiProviderType.openAiCompatible => isImage
          ? GeminiConfig.recommendedOpenAiImageModels
          : GeminiConfig.recommendedOpenAiTextModels,
      AiProviderType.anthropic => GeminiConfig.recommendedAnthropicModels,
    };

    final discovered = prof.discoveredModels.where((m) {
      final low = m.toLowerCase();
      if (isImage) {
        return low.contains('image') ||
            low.contains('banana') ||
            low.contains('imagen') ||
            low.contains('dall-e');
      }
      return !low.contains('tts') &&
          !low.contains('embedding') &&
          !low.contains('whisper');
    });

    return <String>{...basePresets, ...discovered}.take(10).toList();
  }

  String _stageTitle(AgentStageId stage) => switch (stage) {
        AgentStageId.ideator => 'Agente 1 · Ideador (Showrunner)',
        AgentStageId.critic => 'Agente 2 · Crítico y Viabilidad IA',
        AgentStageId.screenwriter => 'Agente 3 · Guionista (5 Actos)',
        AgentStageId.storyboardDirector => 'Agente 4 · Director Storyboard',
        AgentStageId.keyframeArtist =>
          'Agente 5 · Artista Keyframes (Nano Banana / Imagen)',
      };

  String _stageHint(AgentStageId stage) => switch (stage) {
        AgentStageId.ideator =>
          'Ideal modelo rápido o gratis (ej. Gemini Flash-Lite) para lluvia de ideas.',
        AgentStageId.critic =>
          'Evalúa retención, cliffhangers y viabilidad visual en Video IA.',
        AgentStageId.screenwriter =>
          'Escribe los 5 actos, escaleta y guión literario con tu Biblia.',
        AgentStageId.storyboardDirector =>
          'Secuencia cada acto en viñetas con continuidad visual y cámara.',
        AgentStageId.keyframeArtist =>
          'Asigna aquí tu API Paga de Gemini con Nano Banana (o OpenAI Images) para generar Keyframes con tus Turnarounds y Estilo.',
      };

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Dialog(
      insetPadding: const EdgeInsets.all(18),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820, maxHeight: 820),
        child: Column(
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
              child: Row(
                children: [
                  Icon(Icons.hub_outlined, color: cs.primary),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Centro de APIs IA y Enrutamiento por Agente',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w800),
                        ),
                        Text(
                          'Vincula varias APIs (ej. Gemini Gratis + Gemini Paga Nano Banana + OpenAI/OpenRouter/Claude) y decide qué API usa cada agente. Todas las claves se guardan solo localmente en tu PC.',
                          style: TextStyle(fontSize: 11.5),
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

            TabBar(
              controller: _tabCtrl,
              tabs: [
                Tab(
                  key: const Key('tab_ai_profiles'),
                  icon: const Icon(Icons.vpn_key_outlined, size: 17),
                  text: 'Mis APIs Vinculadas (${_profiles.length})',
                ),
                const Tab(
                  key: Key('tab_ai_agent_routes'),
                  icon: Icon(Icons.alt_route_rounded, size: 17),
                  text: 'Rutas por Agente (1–5)',
                ),
              ],
            ),

            Expanded(
              child: TabBarView(
                controller: _tabCtrl,
                children: [
                  _buildProfilesTab(context),
                  _buildRoutesTab(context),
                ],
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
                    key: const Key('btn_save_ai_config'),
                    onPressed: _save,
                    icon: const Icon(Icons.save_outlined, size: 17),
                    label: const Text('Guardar APIs y Rutas'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProfilesTab(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final activeProfile = _profiles
        .where((p) => p.id == _editingProfileId)
        .firstOrNull;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Quick Add Bar
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                key: const Key('btn_add_gemini_paid_nano'),
                onPressed: () => _addPresetProfile(
                  name: 'Gemini Paga (Nano Banana)',
                  provider: AiProviderType.gemini,
                  notes: 'API Key con facturación para imágenes Nano Banana',
                  assignToKeyframeArtist: true,
                ),
                icon: const Icon(Icons.auto_awesome, size: 16),
                label: const Text('+ Gemini Paga (Nano Banana)'),
              ),
              OutlinedButton.icon(
                key: const Key('btn_add_gemini_profile'),
                onPressed: () => _addPresetProfile(
                  name: 'Gemini #${_profiles.length + 1}',
                  provider: AiProviderType.gemini,
                ),
                icon: const Icon(Icons.add, size: 16),
                label: const Text('+ Otra API Gemini'),
              ),
              OutlinedButton.icon(
                key: const Key('btn_add_openai_profile'),
                onPressed: () => _addPresetProfile(
                  name: 'OpenAI / OpenRouter',
                  provider: AiProviderType.openAiCompatible,
                  baseUrl: 'https://api.openai.com/v1',
                ),
                icon: const Icon(Icons.hub_outlined, size: 16),
                label: const Text('+ OpenAI / OpenRouter / DeepSeek'),
              ),
              OutlinedButton.icon(
                key: const Key('btn_add_claude_profile'),
                onPressed: () => _addPresetProfile(
                  name: 'Anthropic Claude',
                  provider: AiProviderType.anthropic,
                  baseUrl: 'https://api.anthropic.com/v1',
                ),
                icon: const Icon(Icons.psychology_outlined, size: 16),
                label: const Text('+ Claude'),
              ),
            ],
          ),

          const SizedBox(height: 14),

          // Profiles Selector Strip
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _profiles.map((p) {
              final selected = p.id == _editingProfileId;
              final connected = p.hasApiKey;
              return InputChip(
                selected: selected,
                avatar: Icon(
                  connected ? Icons.check_circle : Icons.key_off_outlined,
                  size: 16,
                  color: connected
                      ? const Color(0xFF059669)
                      : const Color(0xFFD97706),
                ),
                label: Text(
                  '${p.name} (${p.provider.shortLabel})',
                  style: const TextStyle(fontSize: 12),
                ),
                onPressed: () {
                  _commitCurrentProfileEdits();
                  setState(() => _selectProfileForEdit(p));
                },
                onDeleted:
                    _profiles.length > 1 ? () => _deleteProfile(p.id) : null,
              );
            }).toList(),
          ),

          const SizedBox(height: 14),

          // Selected Profile Editor Card
          if (activeProfile != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: cs.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: cs.outlineVariant),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextField(
                          key: const Key('input_profile_name'),
                          controller: _profNameCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Nombre del perfil API',
                            hintText: 'Ej. Gemini Paga (Nano Banana)',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          onChanged: (_) => _commitCurrentProfileEdits(),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 3,
                        child: DropdownButtonFormField<AiProviderType>(
                          initialValue: _profProvider,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Proveedor',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          items: AiProviderType.values
                              .map(
                                (prov) => DropdownMenuItem(
                                  value: prov,
                                  child: Text(
                                    prov.displayName,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12.5),
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v == null) return;
                            setState(() {
                              _profProvider = v;
                              if (_profUrlCtrl.text.trim().isEmpty ||
                                  AiProviderType.values.any((p) =>
                                      p.defaultBaseUrl ==
                                      _profUrlCtrl.text.trim())) {
                                _profUrlCtrl.text = v == AiProviderType.gemini
                                    ? ''
                                    : v.defaultBaseUrl;
                              }
                              _commitCurrentProfileEdits();
                            });
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    key: const Key('input_gemini_api_key'),
                    controller: _profKeyCtrl,
                    obscureText: _obscureKey,
                    decoration: InputDecoration(
                      labelText: _profProvider == AiProviderType.gemini
                          ? 'Gemini API Key (Google AI Studio — Gratis o Paga)'
                          : 'API Key del proveedor',
                      hintText: _profProvider == AiProviderType.gemini
                          ? 'AIzaSy...'
                          : 'sk-...',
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
                    onChanged: (_) => _commitCurrentProfileEdits(),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _profUrlCtrl,
                          decoration: InputDecoration(
                            labelText: 'Endpoint Base URL (opcional)',
                            hintText: _profProvider.defaultBaseUrl,
                            border: const OutlineInputBorder(),
                            isDense: true,
                          ),
                          onChanged: (_) => _commitCurrentProfileEdits(),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _profNotesCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Nota (ej. Plan gratis / Plan pago)',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          onChanged: (_) => _commitCurrentProfileEdits(),
                        ),
                      ),
                    ],
                  ),
                  if (_profProvider == AiProviderType.openAiCompatible) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        ActionChip(
                          visualDensity: VisualDensity.compact,
                          label: const Text('OpenAI', style: TextStyle(fontSize: 11)),
                          onPressed: () => setState(() {
                            _profUrlCtrl.text = 'https://api.openai.com/v1';
                            _commitCurrentProfileEdits();
                          }),
                        ),
                        ActionChip(
                          visualDensity: VisualDensity.compact,
                          label:
                              const Text('OpenRouter', style: TextStyle(fontSize: 11)),
                          onPressed: () => setState(() {
                            _profUrlCtrl.text = 'https://openrouter.ai/api/v1';
                            _commitCurrentProfileEdits();
                          }),
                        ),
                        ActionChip(
                          visualDensity: VisualDensity.compact,
                          label:
                              const Text('DeepSeek', style: TextStyle(fontSize: 11)),
                          onPressed: () => setState(() {
                            _profUrlCtrl.text = 'https://api.deepseek.com/v1';
                            _commitCurrentProfileEdits();
                          }),
                        ),
                        ActionChip(
                          visualDensity: VisualDensity.compact,
                          label: const Text('Groq', style: TextStyle(fontSize: 11)),
                          onPressed: () => setState(() {
                            _profUrlCtrl.text =
                                'https://api.groq.com/openai/v1';
                            _commitCurrentProfileEdits();
                          }),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      FilledButton.tonalIcon(
                        key: const Key('btn_test_ai_profile'),
                        onPressed: _testing ? null : _testActiveProfile,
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
                      if (activeProfile.discoveredModels.isNotEmpty)
                        Text(
                          '${activeProfile.discoveredModels.length} modelos guardados en este perfil',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: cs.onSurfaceVariant,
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
                          fontSize: 12,
                          color: _statusIsError
                              ? cs.onErrorContainer
                              : const Color(0xFF047857),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),

          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: cs.primaryContainer.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: cs.primary.withValues(alpha: 0.3)),
            ),
            child: const Text(
              '💡 Tip para Nano Banana (API Paga): crea el perfil "+ Gemini Paga (Nano Banana)", pega tu API Key con facturación activa de Google AI Studio, pulsa "Probar y detectar modelos" y verifica en la pestaña "Rutas por Agente (1–5)" que el Agente 5 apunte a ese perfil con el modelo Nano Banana.',
              style: TextStyle(fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRoutesTab(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ...AgentStageId.values.map((stage) {
            final route = _routes[stage]!;
            final selectedProfile = _profiles
                    .where((p) => p.id == route.profileId)
                    .firstOrNull ??
                _profiles.first;
            final ctrl = _modelCtrls[stage]!;
            final suggestions = _suggestedModelsFor(selectedProfile, stage);
            final isImgStage = stage == AgentStageId.keyframeArtist;

            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(
                  color: isImgStage
                      ? cs.primary.withValues(alpha: 0.45)
                      : cs.outlineVariant,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _stageTitle(stage),
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _stageHint(stage),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 10),
                    LayoutBuilder(
                      builder: (ctx, c) {
                        final wide = c.maxWidth >= 500;
                        final apiDrop = DropdownButtonFormField<String>(
                          key: Key('dropdown_route_profile_${stage.name}'),
                          initialValue: selectedProfile.id,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'API asignada',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          items: _profiles
                              .map(
                                (p) => DropdownMenuItem(
                                  value: p.id,
                                  child: Text(
                                    '${p.name} (${p.provider.shortLabel})${p.hasApiKey ? "" : " · sin clave"}',
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (nextProfId) {
                            if (nextProfId == null) return;
                            final nextProf = _profiles
                                .firstWhere((p) => p.id == nextProfId);
                            setState(() {
                              final nextModel =
                                  nextProf.provider != selectedProfile.provider
                                      ? widget.controller.geminiConfig
                                          .defaultModelForStage(
                                          stage,
                                          provider: nextProf.provider,
                                        )
                                      : ctrl.text.trim();
                              _routes[stage] = AgentModelAssignment(
                                profileId: nextProfId,
                                model: nextModel,
                              );
                              ctrl.text = nextModel;
                            });
                          },
                        );
                        final modelField = TextField(
                          key: Key('input_route_model_${stage.name}'),
                          controller: ctrl,
                          decoration: const InputDecoration(
                            labelText: 'Modelo exacto',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          onChanged: (v) {
                            _routes[stage] = route.copyWith(model: v.trim());
                          },
                        );
                        if (wide) {
                          return Row(
                            children: [
                              Expanded(flex: 5, child: apiDrop),
                              const SizedBox(width: 10),
                              Expanded(flex: 5, child: modelField),
                            ],
                          );
                        }
                        return Column(
                          children: [
                            apiDrop,
                            const SizedBox(height: 8),
                            modelField,
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: suggestions.map((m) {
                        final isPicked = ctrl.text.trim() == m;
                        return ChoiceChip(
                          visualDensity: VisualDensity.compact,
                          label: Text(m, style: const TextStyle(fontSize: 11)),
                          selected: isPicked,
                          onSelected: (_) => setState(() {
                            ctrl.text = m;
                            _routes[stage] = route.copyWith(model: m);
                          }),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
            );
          }),

          const Divider(),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Pausar entre agentes para tu aprobación',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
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
    );
  }
}
