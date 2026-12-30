import 'dart:async';

import 'package:flutter/material.dart';

import '../models/agent_models.dart';
import '../models/storyboard_models.dart';
import '../state/studio_controller.dart';
import 'gemini_config_dialog.dart';
import 'procedural_sketch_art.dart';

class AgentsControlView extends StatefulWidget {
  final StudioController controller;

  const AgentsControlView({super.key, required this.controller});

  @override
  State<AgentsControlView> createState() => _AgentsControlViewState();
}

class _AgentsControlViewState extends State<AgentsControlView> {
  final TextEditingController _seedIdeaCtrl = TextEditingController();
  Timer? _seedDebounceTimer;
  String? _syncedSessionKey;
  AgentStageId _focusedStage = AgentStageId.ideator;
  String? _selectedActForStoryboard; // null = all acts
  bool _replaceExistingScenes = false;

  @override
  void initState() {
    super.initState();
    widget.controller.registerEditorFlusher(_flushSeedPrompt);
    _syncSeedFromOrchestrator();
  }

  void _syncSeedFromOrchestrator() {
    final ep = widget.controller.activeEpisode;
    final agents = widget.controller.agents;
    final key = '${ep.id}::${agents.activeSessionId ?? 'none'}';
    if (_syncedSessionKey == key) return;
    _syncedSessionKey = key;
    if (_seedIdeaCtrl.text != agents.seedPrompt) {
      _seedIdeaCtrl.text = agents.seedPrompt;
    }
  }

  void _flushSeedPrompt() {
    if (_seedDebounceTimer != null) {
      _seedDebounceTimer?.cancel();
      _seedDebounceTimer = null;
      widget.controller.agents.updateSeedPrompt(
        _seedIdeaCtrl.text,
        immediateSave: true,
      );
    }
  }

  void _onSeedPromptChanged(String value) {
    _seedDebounceTimer?.cancel();
    _seedDebounceTimer = Timer(const Duration(milliseconds: 250), () {
      _seedDebounceTimer = null;
      widget.controller.agents.updateSeedPrompt(value, immediateSave: false);
    });
  }

  @override
  void dispose() {
    _flushSeedPrompt();
    widget.controller.unregisterEditorFlusher(_flushSeedPrompt);
    _seedDebounceTimer?.cancel();
    _seedIdeaCtrl.dispose();
    super.dispose();
  }

  Future<bool> _ensureGeminiConfigured() async {
    if (widget.controller.geminiService.isConfigured) return true;
    await showDialog(
      context: context,
      builder: (_) => GeminiConfigDialog(controller: widget.controller),
    );
    return widget.controller.geminiService.isConfigured;
  }

  void _showError(Object e) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(e.toString().replaceFirst('Exception: ', '')),
        backgroundColor: Theme.of(context).colorScheme.error,
      ),
    );
  }

  Future<void> _runAgent1Ideator() async {
    if (!await _ensureGeminiConfigured()) return;
    _flushSeedPrompt();
    setState(() => _focusedStage = AgentStageId.ideator);
    try {
      await widget.controller.agents.runIdeator(
        project: widget.controller.activeProject,
        episode: widget.controller.activeEpisode,
        seedPrompt: _seedIdeaCtrl.text,
      );
      if (!widget.controller.geminiConfig.pauseBetweenSteps && mounted) {
        await _runAgent2Critic();
      }
    } catch (e) {
      _showError(e);
    }
  }

  Future<void> _runAgent2Critic() async {
    if (!await _ensureGeminiConfigured()) return;
    setState(() => _focusedStage = AgentStageId.critic);
    try {
      await widget.controller.agents.runCritic(
        project: widget.controller.activeProject,
      );
    } catch (e) {
      _showError(e);
    }
  }

  Future<void> _runAgent3Screenwriter() async {
    if (!await _ensureGeminiConfigured()) return;
    setState(() => _focusedStage = AgentStageId.screenwriter);
    try {
      final idea = widget.controller.agents.selectedIdea;
      final res = await widget.controller.agents.runScreenwriter(
        project: widget.controller.activeProject,
        episode: widget.controller.activeEpisode,
      );
      widget.controller.applyAgentScreenplay(
        generatedActs: res.acts,
        continuitySummary: res.continuitySummary,
        episodeTitle: res.episodeTitle,
        episodeIdeaNotes: idea != null
            ? '${idea.title}: ${idea.premise}'
            : widget.controller.activeEpisode.episodeIdeaNotes,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Guión en ${res.acts.length} Actos guardado en la pestaña "Guión (5 Actos)".',
            ),
          ),
        );
      }
    } catch (e) {
      _showError(e);
    }
  }

  Future<void> _runAgent4StoryboardDirector() async {
    if (!await _ensureGeminiConfigured()) return;
    setState(() => _focusedStage = AgentStageId.storyboardDirector);
    try {
      final ep = widget.controller.activeEpisode;
      final onlyAct = _selectedActForStoryboard != null
          ? ep.findAct(_selectedActForStoryboard)
          : null;
      final created = await widget.controller.agents.runStoryboardDirector(
        project: widget.controller.activeProject,
        episode: ep,
        onlyForAct: onlyAct,
      );
      if (created.isNotEmpty) {
        widget.controller.applyAgentStoryboardScenes(
          created,
          replaceExisting: onlyAct == null && _replaceExistingScenes,
          replaceActId:
              onlyAct != null && _replaceExistingScenes ? onlyAct.id : null,
        );
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Se agregaron ${created.length} viñetas al Tablero Storyboard.',
            ),
          ),
        );
      }
    } catch (e) {
      _showError(e);
    }
  }

  Future<void> _runAgent5SingleScene(StoryScene scene) async {
    if (!await _ensureGeminiConfigured()) return;
    setState(() => _focusedStage = AgentStageId.keyframeArtist);
    try {
      await widget.controller.generateSceneKeyframeWithGemini(scene.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Keyframe generado para Escena #${(scene.position + 1).toString().padLeft(2, '0')}.',
            ),
          ),
        );
      }
    } catch (e) {
      _showError(e);
    }
  }

  Future<void> _runAgent5MissingBatch() async {
    if (!await _ensureGeminiConfigured()) return;
    setState(() => _focusedStage = AgentStageId.keyframeArtist);
    final ep = widget.controller.activeEpisode;
    final missing = ep.scenes
        .where((s) =>
            s.imageUrl == null ||
            s.imageUrl!.isEmpty ||
            s.imageUrl!.startsWith('preset:'))
        .toList()
      ..sort((a, b) => a.position.compareTo(b.position));

    if (missing.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Todas las escenas de este episodio ya tienen Keyframe generado o subido.',
            ),
          ),
        );
      }
      return;
    }

    try {
      final count = await widget.controller.agents.runKeyframeBatch(
        project: widget.controller.activeProject,
        episode: ep,
        scenesToGenerate: missing,
        onImageReady: (scene, imgRes) async {
          await widget.controller.setSceneImageBytes(
            scene.id,
            imgRes.bytes,
            extension: imgRes.extension,
            contentType: imgRes.mimeType,
          );
        },
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Agente 5 generó $count Keyframe(s) en tu Storyboard.'),
          ),
        );
      }
    } catch (e) {
      _showError(e);
    }
  }

  String _formatSessionTime(DateTime dt) {
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  Future<void> _showRenameSessionDialog(AiAgentSession session) async {
    final ctrl = TextEditingController(text: session.title);
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Renombrar sesión de IA'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Nombre de la sesión',
            hintText: 'Ej. Propuestas comedia portal · v2',
            border: OutlineInputBorder(),
          ),
          onSubmitted: (v) => Navigator.of(ctx).pop(v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (newName != null && newName.trim().isNotEmpty) {
      widget.controller.agents.renameSession(session.id, newName);
    }
  }

  Future<void> _confirmDeleteSession(AiAgentSession session) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar sesión de IA'),
        content: Text(
          '¿Eliminar "${session.title}" (${session.ideas.length} ideas y ${session.logs.length} registros)?\n\nEsto NO borra el guión ni el storyboard que ya hayas guardado en el episodio.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      widget.controller.agents.deleteSession(session.id);
    }
  }

  Widget _buildSessionsBar(BuildContext context, StoryEpisode ep) {
    final cs = Theme.of(context).colorScheme;
    final agents = widget.controller.agents;
    final sessions = agents.sessions;
    final active = agents.activeSession;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: cs.surface,
        border: Border(bottom: BorderSide(color: cs.outlineVariant)),
      ),
      child: Wrap(
        spacing: 10,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.history_edu_outlined, size: 17, color: cs.primary),
                  const SizedBox(width: 6),
                  Text(
                    'Sesiones de IA (Ep.${ep.episodeNumber}):',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              if (sessions.isEmpty)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: cs.outlineVariant),
                  ),
                  child: Text(
                    'Sesión inicial (se guardará automáticamente al generar)',
                    style:
                        TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
                  ),
                )
              else
                Container(
                  constraints: const BoxConstraints(maxWidth: 320, minWidth: 200),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerLowest,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: cs.outlineVariant),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      key: const Key('dropdown_ai_sessions'),
                      value: active?.id,
                      isExpanded: true,
                      isDense: true,
                      style: TextStyle(
                        fontSize: 12,
                        color: cs.onSurface,
                        fontWeight: FontWeight.w600,
                      ),
                      items: sessions
                          .map(
                            (s) => DropdownMenuItem<String>(
                              value: s.id,
                              child: Text(
                                '${s.title} · ${s.ideas.length} ideas · ${s.usage.totalTokens} tk',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: agents.isAnyRunning
                          ? null
                          : (val) {
                              if (val == null) return;
                              _flushSeedPrompt();
                              agents.selectSession(val);
                            },
                    ),
                  ),
                ),
              FilledButton.tonalIcon(
                key: const Key('btn_new_ai_session'),
                onPressed: agents.isAnyRunning
                    ? null
                    : () {
                        _flushSeedPrompt();
                        agents.createNewSession();
                        setState(() => _focusedStage = AgentStageId.ideator);
                      },
                icon: const Icon(Icons.add, size: 15),
                label: const Text(
                  'Nueva Sesión',
                  style: TextStyle(fontSize: 11.5),
                ),
              ),
              if (active != null) ...[
                IconButton(
                  key: const Key('btn_rename_ai_session'),
                  tooltip: 'Renombrar sesión',
                  visualDensity: VisualDensity.compact,
                  onPressed: agents.isAnyRunning
                      ? null
                      : () => _showRenameSessionDialog(active),
                  icon: const Icon(Icons.edit_outlined, size: 17),
                ),
                IconButton(
                  key: const Key('btn_delete_ai_session'),
                  tooltip: 'Eliminar sesión',
                  visualDensity: VisualDensity.compact,
                  onPressed: agents.isAnyRunning
                      ? null
                      : () => _confirmDeleteSession(active),
                  icon: Icon(Icons.delete_outline, size: 17, color: cs.error),
                ),
              ],
            ],
          ),
          if (active != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFF059669).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: const Color(0xFF059669).withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.cloud_done_outlined,
                    size: 14,
                    color: Color(0xFF059669),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    'Sesión guardada (${_formatSessionTime(active.updatedAt)})',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF059669),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final agents = widget.controller.agents;
    return AnimatedBuilder(
      animation: agents,
      builder: (context, _) {
        _syncSeedFromOrchestrator();
        final cs = Theme.of(context).colorScheme;
        final proj = widget.controller.activeProject;
        final ep = widget.controller.activeEpisode;
        final cfg = widget.controller.geminiConfig;
        final usage = agents.sessionUsage;
        final budgetPct = cfg.tokenBudgetLimit > 0
            ? (usage.totalTokens / cfg.tokenBudgetLimit).clamp(0.0, 1.0)
            : 0.0;
        final isWide = MediaQuery.of(context).size.width >= 1080;

        return Column(
          children: [
            // MISSION CONTROL TOP BAR
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: cs.surfaceContainerLowest,
                border: Border(bottom: BorderSide(color: cs.outlineVariant)),
              ),
              child: Wrap(
                spacing: 12,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.hub_outlined, color: cs.primary, size: 20),
                      const SizedBox(width: 8),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Sala de Control — 5 Agentes Gemini',
                            style: TextStyle(
                                fontWeight: FontWeight.w800, fontSize: 14.5),
                          ),
                          Text(
                            agents.currentActivity,
                            style: TextStyle(
                                fontSize: 11.5, color: cs.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      // Real-time token gauge
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: cs.surface,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: budgetPct >= 0.85
                                ? cs.error
                                : cs.outlineVariant,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.token_outlined,
                                size: 15,
                                color: budgetPct >= 0.85
                                    ? cs.error
                                    : cs.primary),
                            const SizedBox(width: 6),
                            Text(
                              'Tokens: ${usage.totalTokens} (In ${usage.inputTokens} · Out ${usage.outputTokens}${usage.cachedTokens > 0 ? " · Caché ${usage.cachedTokens}" : ""})',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontFamily: 'monospace',
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (agents.isAnyRunning)
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                              backgroundColor: cs.error),
                          onPressed: agents.requestCancelBatch,
                          icon: const Icon(Icons.stop, size: 16),
                          label: const Text('Detener'),
                        ),
                      OutlinedButton.icon(
                        key: const Key('btn_open_gemini_config'),
                        onPressed: () => showDialog(
                          context: context,
                          builder: (_) =>
                              GeminiConfigDialog(controller: widget.controller),
                        ),
                        icon: Icon(
                          cfg.hasApiKey
                              ? Icons.check_circle_outline
                              : Icons.vpn_key_outlined,
                          size: 16,
                          color: cfg.hasApiKey
                              ? const Color(0xFF059669)
                              : const Color(0xFFD97706),
                        ),
                        label: Text(
                          cfg.hasApiKey
                              ? 'APIs IA (${cfg.configuredProfiles.isNotEmpty ? cfg.configuredProfiles.length : 1} conectada${(cfg.configuredProfiles.length > 1) ? "s" : ""})'
                              : 'Configurar APIs IA',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // PERSISTENT AI SESSIONS BAR
            _buildSessionsBar(context, ep),

            // 5-AGENT PIPELINE STEPPER
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              color: cs.surfaceContainerHighest.withValues(alpha: 0.25),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _agentStagePill(
                      stage: AgentStageId.ideator,
                      number: '1',
                      title: 'Ideador',
                      subtitle: cfg.stageRouteSummary(AgentStageId.ideator),
                      status: agents.statusOf(AgentStageId.ideator),
                    ),
                    _arrow(cs),
                    _agentStagePill(
                      stage: AgentStageId.critic,
                      number: '2',
                      title: 'Crítico',
                      subtitle: cfg.stageRouteSummary(AgentStageId.critic),
                      status: agents.statusOf(AgentStageId.critic),
                    ),
                    _arrow(cs),
                    _agentStagePill(
                      stage: AgentStageId.screenwriter,
                      number: '3',
                      title: 'Guionista 5 Actos',
                      subtitle:
                          cfg.stageRouteSummary(AgentStageId.screenwriter),
                      status: agents.statusOf(AgentStageId.screenwriter),
                    ),
                    _arrow(cs),
                    _agentStagePill(
                      stage: AgentStageId.storyboardDirector,
                      number: '4',
                      title: 'Dir. Storyboard',
                      subtitle: cfg
                          .stageRouteSummary(AgentStageId.storyboardDirector),
                      status: agents.statusOf(AgentStageId.storyboardDirector),
                    ),
                    _arrow(cs),
                    _agentStagePill(
                      stage: AgentStageId.keyframeArtist,
                      number: '5',
                      title: 'Artista Keyframes',
                      subtitle:
                          cfg.stageRouteSummary(AgentStageId.keyframeArtist),
                      status: agents.statusOf(AgentStageId.keyframeArtist),
                    ),
                  ],
                ),
              ),
            ),

            // MAIN SPLIT BODY: STAGE WORKSPACE (LEFT) + LIVE MONITOR LOG (RIGHT)
            Expanded(
              child: isWide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          flex: 6,
                          child: _buildFocusedStagePanel(context, proj, ep),
                        ),
                        const VerticalDivider(width: 1),
                        Expanded(
                          flex: 4,
                          child: _buildLiveMonitorPane(context),
                        ),
                      ],
                    )
                  : SingleChildScrollView(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        children: [
                          _buildFocusedStagePanel(context, proj, ep),
                          const SizedBox(height: 14),
                          SizedBox(
                            height: 360,
                            child: _buildLiveMonitorPane(context),
                          ),
                        ],
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _arrow(ColorScheme cs) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Icon(Icons.arrow_forward_rounded,
            size: 16, color: cs.onSurfaceVariant),
      );

  Widget _agentStagePill({
    required AgentStageId stage,
    required String number,
    required String title,
    required String subtitle,
    required AgentStepStatus status,
  }) {
    final cs = Theme.of(context).colorScheme;
    final focused = _focusedStage == stage;
    final Color statusColor = switch (status) {
      AgentStepStatus.running => cs.primary,
      AgentStepStatus.waitingApproval => const Color(0xFFD97706),
      AgentStepStatus.completed => const Color(0xFF059669),
      AgentStepStatus.error => cs.error,
      AgentStepStatus.idle => cs.outline,
    };

    return InkWell(
      onTap: () => setState(() => _focusedStage = stage),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 190,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: focused ? cs.primaryContainer.withValues(alpha: 0.55) : cs.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: focused ? cs.primary : cs.outlineVariant,
            width: focused ? 1.8 : 1,
          ),
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 13,
              backgroundColor: statusColor,
              child: status == AgentStepStatus.running
                  ? const SizedBox(
                      width: 12,
                      height: 12,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      number,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 12.5),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 10.5,
                      color: cs.onSurfaceVariant,
                      fontFamily: 'monospace',
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFocusedStagePanel(
    BuildContext context,
    StoryboardProject proj,
    StoryEpisode ep,
  ) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(18),
      child: switch (_focusedStage) {
        AgentStageId.ideator || AgentStageId.critic =>
          _buildIdeationAndCriticPanel(context, proj, ep),
        AgentStageId.screenwriter =>
          _buildScreenwriterPanel(context, proj, ep),
        AgentStageId.storyboardDirector =>
          _buildStoryboardDirectorPanel(context, proj, ep),
        AgentStageId.keyframeArtist =>
          _buildKeyframeArtistPanel(context, proj, ep),
      },
    );
  }

  // ---------------------------------------------------------------------------
  // STAGE 1 & 2: IDEATOR + CRITIC (HUMAN APPROVAL GATE)
  // ---------------------------------------------------------------------------
  Widget _buildIdeationAndCriticPanel(
    BuildContext context,
    StoryboardProject proj,
    StoryEpisode ep,
  ) {
    final cs = Theme.of(context).colorScheme;
    final agents = widget.controller.agents;
    final ideas = agents.ideas;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Agentes 1 y 2 — Ideación y Análisis de Viabilidad',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Text(
          'Leen tu Biblia compacta + resúmenes de episodios anteriores (bajo consumo de tokens) para proponer 5 ideas sin repetir tramas y recomendar las 2 mejores.',
          style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
        ),
        const SizedBox(height: 14),
        TextField(
          key: const Key('field_ai_seed_prompt'),
          controller: _seedIdeaCtrl,
          onChanged: _onSeedPromptChanged,
          maxLines: 2,
          decoration: const InputDecoration(
            labelText: 'Tema, premisa o dirección opcional para este episodio',
            hintText:
                'Ej. Quiero un episodio cómico donde el protagonista descubre un límite absurdo de su poder...',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: agents.isAnyRunning ? null : _runAgent1Ideator,
              icon: const Icon(Icons.lightbulb_outline, size: 17),
              label: const Text('1. Generar Ideas (Agente 1)'),
            ),
            FilledButton.tonalIcon(
              onPressed: (agents.isAnyRunning || ideas.isEmpty)
                  ? null
                  : _runAgent2Critic,
              icon: const Icon(Icons.fact_check_outlined, size: 17),
              label: const Text('2. Analizar y Recomendar (Agente 2)'),
            ),
            if (ideas.isNotEmpty)
              OutlinedButton.icon(
                onPressed: agents.isAnyRunning ? null : _runAgent3Screenwriter,
                icon: const Icon(Icons.arrow_forward, size: 16),
                label: const Text('Aprobar idea y pasar al Guionista →'),
              ),
          ],
        ),
        const SizedBox(height: 16),
        if (ideas.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHighest.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: cs.outlineVariant),
            ),
            child: Text(
              'Aún no hay ideas generadas en esta sesión. Presiona "1. Generar Ideas" o pasa directo al Agente 3 si ya tienes la premisa en tu episodio.',
              style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
            ),
          )
        else
          ...ideas.map((idea) {
            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(
                  color: idea.selected ? cs.primary : cs.outlineVariant,
                  width: idea.selected ? 2 : 1,
                ),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => agents.selectIdea(idea.id),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            idea.selected
                                ? Icons.radio_button_checked
                                : Icons.radio_button_off,
                            size: 18,
                            color: idea.selected ? cs.primary : cs.outline,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              idea.title,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w800, fontSize: 14),
                            ),
                          ),
                          if (idea.recommended)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFF059669)
                                    .withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Text(
                                '★ Recomendada',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF059669),
                                ),
                              ),
                            ),
                          if (idea.criticScore != null) ...[
                            const SizedBox(width: 6),
                            Chip(
                              visualDensity: VisualDensity.compact,
                              label: Text(
                                '${idea.criticScore}/100',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800, fontSize: 11.5),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(idea.premise, style: const TextStyle(fontSize: 13)),
                      if (idea.mainConflict.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Conflicto: ${idea.mainConflict}',
                          style: TextStyle(
                              fontSize: 12, color: cs.onSurfaceVariant),
                        ),
                      ],
                      if (idea.hookTwist.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          'Giro / Gancho: ${idea.hookTwist}',
                          style: TextStyle(
                              fontSize: 12, color: cs.onSurfaceVariant),
                        ),
                      ],
                      if (idea.criticNotes.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: cs.surfaceContainerHighest
                                .withValues(alpha: 0.4),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Análisis Agente 2: ${idea.criticNotes}',
                                style: const TextStyle(fontSize: 12),
                              ),
                              if (idea.aiFeasibility.isNotEmpty)
                                Text(
                                  'Viabilidad Video IA: ${idea.aiFeasibility}',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: cs.primary,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // STAGE 3: EPISODIC SCREENWRITER (5 ACTS + ESCALETA + LITERARY SCRIPT)
  // ---------------------------------------------------------------------------
  Widget _buildScreenwriterPanel(
    BuildContext context,
    StoryboardProject proj,
    StoryEpisode ep,
  ) {
    final cs = Theme.of(context).colorScheme;
    final agents = widget.controller.agents;
    final chosen = agents.selectedIdea;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Agente 3 — Guionista Episódico (Estructura en 5 Actos)',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Text(
          'Construye los ${proj.defaultActCount} actos con sus giros/cliffhangers menores, Escaleta de Beats, Guión Literario, diálogos y actualiza la Memoria Rodante del episodio.',
          style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
        ),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: cs.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Idea base que recibirá el Guionista:',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
              ),
              const SizedBox(height: 4),
              Text(
                chosen != null
                    ? '${chosen.title} — ${chosen.premise}'
                    : (ep.episodeIdeaNotes.isNotEmpty
                        ? ep.episodeIdeaNotes
                        : 'Ep.${ep.episodeNumber} "${ep.title}": ${ep.synopsis.isEmpty ? "Usa el estilo de la Biblia" : ep.synopsis}'),
                style: const TextStyle(fontSize: 12.5),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: agents.isAnyRunning ? null : _runAgent3Screenwriter,
              icon: const Icon(Icons.auto_stories_outlined, size: 17),
              label: Text('3. Escribir Guión (${proj.defaultActCount} Actos)'),
            ),
            OutlinedButton.icon(
              onPressed: () => widget.controller.setTab(StudioTab.script),
              icon: const Icon(Icons.open_in_new, size: 16),
              label: const Text('Abrir pestaña Guión (5 Actos)'),
            ),
            if (ep.acts.isNotEmpty)
              FilledButton.tonalIcon(
                onPressed: () =>
                    setState(() => _focusedStage = AgentStageId.storyboardDirector),
                icon: const Icon(Icons.arrow_forward, size: 16),
                label: const Text('Aprobar Guión y pasar a Storyboard →'),
              ),
          ],
        ),
        const SizedBox(height: 16),
        if (ep.continuitySummary.isNotEmpty) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFF059669).withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                  color: const Color(0xFF059669).withValues(alpha: 0.35)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '🧠 Memoria Compacta guardada para el próximo episodio:',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                ),
                const SizedBox(height: 4),
                Text(ep.continuitySummary, style: const TextStyle(fontSize: 12.5)),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        ...ep.acts.map((act) {
          final accent = parseHexColor(act.colorHex);
          return Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              dense: true,
              leading: CircleAvatar(
                radius: 14,
                backgroundColor: accent,
                child: Text(
                  StoryConstants.romanNumeral(act.actNumber),
                  style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 11),
                ),
              ),
              title: Text(act.title,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(
                '${act.beats.length} beat(s) · Gancho: ${act.cliffhangerHook}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          );
        }),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // STAGE 4: STORYBOARD DIRECTOR (ACT-BY-ACT SEQUENCER)
  // ---------------------------------------------------------------------------
  Widget _buildStoryboardDirectorPanel(
    BuildContext context,
    StoryboardProject proj,
    StoryEpisode ep,
  ) {
    final cs = Theme.of(context).colorScheme;
    final agents = widget.controller.agents;
    final acts = List<StoryAct>.from(ep.acts)
      ..sort((a, b) => a.actNumber.compareTo(b.actNumber));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Agente 4 — Director de Storyboard (Secuenciador por Actos)',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Text(
          'Procesa Acto por Acto (llevando solo el puente de continuidad de la última escena anterior) para crear viñetas con planos, cámara, duración y personajes bloqueados sin alucinar.',
          style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 280,
              child: DropdownButtonFormField<String?>(
                initialValue:
                    acts.any((a) => a.id == _selectedActForStoryboard)
                        ? _selectedActForStoryboard
                        : null,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Alcance de secuenciación',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                items: [
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text('Todos los Actos (${acts.length})'),
                  ),
                  ...acts.map((a) => DropdownMenuItem<String?>(
                        value: a.id,
                        child: Text('Solo ${a.title}',
                            overflow: TextOverflow.ellipsis),
                      )),
                ],
                onChanged: (v) =>
                    setState(() => _selectedActForStoryboard = v),
              ),
            ),
            FilterChip(
              label: const Text('Reemplazar escenas existentes',
                  style: TextStyle(fontSize: 12)),
              selected: _replaceExistingScenes,
              onSelected: (v) => setState(() => _replaceExistingScenes = v),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: agents.isAnyRunning || acts.isEmpty
                  ? null
                  : _runAgent4StoryboardDirector,
              icon: const Icon(Icons.view_quilt_outlined, size: 17),
              label: const Text('4. Construir Secuencia en Storyboard'),
            ),
            OutlinedButton.icon(
              onPressed: () => widget.controller.setTab(StudioTab.board),
              icon: const Icon(Icons.grid_view_outlined, size: 16),
              label: Text('Ver Tablero (${ep.scenes.length} escenas)'),
            ),
            if (ep.scenes.isNotEmpty)
              FilledButton.tonalIcon(
                onPressed: () =>
                    setState(() => _focusedStage = AgentStageId.keyframeArtist),
                icon: const Icon(Icons.arrow_forward, size: 16),
                label: const Text('Aprobar Storyboard y generar Imágenes →'),
              ),
          ],
        ),
        const SizedBox(height: 16),
        if (acts.isEmpty)
          Text(
            'Aún no hay actos definidos en este episodio. Ve al Agente 3 o crea los 5 actos en la pestaña "Guión (5 Actos)".',
            style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
          )
        else
          Text(
            'Escenas actuales en el episodio: ${ep.scenes.length} (${formatDurationShort(ep.totalDurationSec)}).',
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // STAGE 5: KEYFRAME ARTIST (MULTIMODAL IMAGE GEN + TURNAROUND 360° REFS)
  // ---------------------------------------------------------------------------
  Widget _buildKeyframeArtistPanel(
    BuildContext context,
    StoryboardProject proj,
    StoryEpisode ep,
  ) {
    final cs = Theme.of(context).colorScheme;
    final agents = widget.controller.agents;
    final scenes = List<StoryScene>.from(ep.scenes)
      ..sort((a, b) => a.position.compareTo(b.position));
    final missingCount = scenes
        .where((s) =>
            s.imageUrl == null ||
            s.imageUrl!.isEmpty ||
            s.imageUrl!.startsWith('preset:'))
        .length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Agente 5 — Artista de Keyframes (con Hojas de Personaje 360°)',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Text(
          'Adjunta automáticamente la Hoja de Personaje / Turnaround 360° de los personajes presentes en cada escena + la referencia del escenario para mantener consistencia visual real.',
          style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: agents.isAnyRunning || missingCount == 0
                  ? null
                  : _runAgent5MissingBatch,
              icon: const Icon(Icons.auto_awesome, size: 17),
              label: Text('Generar $missingCount Keyframe(s) vía API'),
            ),
            FilledButton.tonalIcon(
              key: const Key('btn_agent5_gemini_relay'),
              onPressed: scenes.isEmpty
                  ? null
                  : () async {
                      await widget.controller.startGeminiAppRelayQueue(
                        onlyMissing: true,
                        openGeminiWeb: true,
                      );
                    },
              icon: const Icon(Icons.bolt_rounded, size: 17),
              label: const Text('Cola Rápida Gemini App (\$0 · Auto Copiar/Pegar)'),
            ),
            OutlinedButton.icon(
              onPressed: () => widget.controller.setTab(StudioTab.sheet),
              icon: const Icon(Icons.view_module_outlined, size: 16),
              label: const Text('Ver en Lámina (Hoja)'),
            ),
          ],
        ),
        if (agents.imageProgressTotal > 0 && agents.isAnyRunning) ...[
          const SizedBox(height: 12),
          LinearProgressIndicator(
            value: agents.imageProgressDone / agents.imageProgressTotal,
          ),
          const SizedBox(height: 4),
          Text(
            'Progreso del lote: ${agents.imageProgressDone} / ${agents.imageProgressTotal} imágenes...',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ],
        const SizedBox(height: 14),
        ...scenes.map((sc) {
          final numStr = (sc.position + 1).toString().padLeft(2, '0');
          final hasCustomImg = sc.imageUrl != null &&
              sc.imageUrl!.isNotEmpty &&
              !sc.imageUrl!.startsWith('preset:');
          final turnaroundCount = sc.characterIds.where((cid) {
            final c = proj.findCharacter(cid);
            return c?.referenceImageUrl != null &&
                c!.referenceImageUrl!.isNotEmpty;
          }).length;

          return Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Row(
                children: [
                  SizedBox(
                    width: 88,
                    height: 54,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: SceneVisualFrame(
                        imageUrl: sc.imageUrl,
                        sceneNumber: sc.position + 1,
                        aspectCode: sc.aspectRatio,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '#$numStr · ${sc.title} (${sc.aspectRatio})',
                          style: const TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 13),
                        ),
                        Text(
                          sc.contextText.isNotEmpty
                              ? sc.contextText
                              : 'Sin contexto visual',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 11.5, color: cs.onSurfaceVariant),
                        ),
                        Text(
                          turnaroundCount > 0
                              ? '✓ Adjuntará $turnaroundCount Hoja(s) Turnaround 360°'
                              : 'Solo texto (sube Turnaround en Biblia para máxima fidelidad)',
                          style: TextStyle(
                            fontSize: 11,
                            color: turnaroundCount > 0
                                ? const Color(0xFF059669)
                                : cs.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    tooltip: 'Pegar imagen del portapapeles en #$numStr',
                    visualDensity: VisualDensity.compact,
                    onPressed: () async {
                      final ok = await widget.controller
                          .pasteClipboardImageToScene(sc.id);
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            ok
                                ? '✅ Imagen pegada en Escena #$numStr.'
                                : 'No hay imagen en el portapapeles. En Gemini haz clic derecho → "Copiar imagen".',
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.content_paste_go, size: 18),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: agents.isAnyRunning
                        ? null
                        : () => _runAgent5SingleScene(sc),
                    icon: Icon(
                      hasCustomImg ? Icons.refresh : Icons.brush_outlined,
                      size: 15,
                    ),
                    label: Text(
                      hasCustomImg ? 'Regenerar' : 'Generar',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // RIGHT PANEL: LIVE ACTIVITY MONITOR & CONTEXT INSPECTOR
  // ---------------------------------------------------------------------------
  Widget _buildLiveMonitorPane(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final agents = widget.controller.agents;
    final logs = agents.logs;

    return Container(
      color: cs.surfaceContainerLowest,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 8, 8),
            child: Row(
              children: [
                Icon(Icons.monitor_heart_outlined,
                    size: 18, color: cs.primary),
                const SizedBox(width: 6),
                const Expanded(
                  child: Text(
                    'Monitor en Vivo y Trazabilidad',
                    style:
                        TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                  ),
                ),
                if (logs.isNotEmpty)
                  TextButton(
                    onPressed: agents.clearLogsAndUsage,
                    child: const Text('Limpiar', style: TextStyle(fontSize: 12)),
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: logs.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text(
                        'Aquí verás en tiempo real qué está haciendo cada agente, qué modelo Gemini usó, cuántos tokens gastó y el contexto exacto enviado (para verificar que no delire ni desperdicie tokens).',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 12.5, color: cs.onSurfaceVariant),
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(12),
                    itemCount: logs.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, idx) {
                      final entry = logs[idx];
                      final hh =
                          entry.timestamp.hour.toString().padLeft(2, '0');
                      final mm =
                          entry.timestamp.minute.toString().padLeft(2, '0');
                      final ss =
                          entry.timestamp.second.toString().padLeft(2, '0');
                      return Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: entry.isError
                              ? cs.errorContainer.withValues(alpha: 0.45)
                              : cs.surface,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: entry.isError
                                ? cs.error
                                : cs.outlineVariant,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    entry.agentLabel,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12,
                                      color: entry.isError
                                          ? cs.error
                                          : cs.primary,
                                    ),
                                  ),
                                ),
                                Text(
                                  '$hh:$mm:$ss',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontFamily: 'monospace',
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              entry.message,
                              style: const TextStyle(fontSize: 12),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Modelo: ${entry.modelUsed} · Tokens: ${entry.usage.totalTokens} (In ${entry.usage.inputTokens} / Out ${entry.usage.outputTokens})',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontFamily: 'monospace',
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                            if (entry.contextSnapshot != null &&
                                entry.contextSnapshot!.isNotEmpty)
                              ExpansionTile(
                                tilePadding: EdgeInsets.zero,
                                childrenPadding: const EdgeInsets.only(top: 6),
                                dense: true,
                                title: const Text(
                                  'Ver contexto compacto enviado',
                                  style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600),
                                ),
                                children: [
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: cs.surfaceContainerHighest
                                          .withValues(alpha: 0.45),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: SelectableText(
                                      entry.contextSnapshot!,
                                      style: const TextStyle(
                                        fontFamily: 'monospace',
                                        fontSize: 10.5,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
