import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../models/agent_models.dart';
import '../models/storyboard_models.dart';
import 'ai_prompt_assistant.dart';
import 'gemini_service.dart';

/// Coordinates the 5 specialized Gemini AI Agents inside StoryFrame Studio:
/// 1. Ideator (Showrunner)
/// 2. Critic / Viability Analyst
/// 3. Episodic Screenwriter (5-Act Structure + Escaleta + Literary Script)
/// 4. Storyboard Director (Act-by-Act Scene Sequencer)
/// 5. Keyframe Artist (Multimodal Image Gen with Turnaround 360° References)
class AgentOrchestrator extends ChangeNotifier {
  final GeminiService gemini;
  final Uuid _uuid = const Uuid();

  final Map<AgentStageId, AgentStepStatus> _statuses = {
    for (final s in AgentStageId.values) s: AgentStepStatus.idle,
  };

  List<AiAgentSession> _sessions = [];
  String? _activeSessionId;
  String _currentProjectId = '';
  String _currentEpisodeId = '';
  String _seedPrompt = '';

  /// Invoked whenever AI session data changes so StudioController persists it
  /// into the active StoryEpisode (local storage + Supabase).
  void Function(
    List<AiAgentSession> sessions,
    String? activeSessionId, {
    bool immediateSave,
  })? onSessionsChanged;

  List<EpisodeIdea> _ideas = [];
  final List<AgentRunLogEntry> _logs = [];
  TokenUsage _sessionUsage = const TokenUsage();
  String _currentActivity = 'Listo para ejecutar agentes Gemini.';
  bool _isBatchRunning = false;
  bool _cancelRequested = false;
  int _imageProgressDone = 0;
  int _imageProgressTotal = 0;

  AgentOrchestrator(this.gemini);

  Map<AgentStageId, AgentStepStatus> get statuses => Map.unmodifiable(_statuses);
  AgentStepStatus statusOf(AgentStageId stage) =>
      _statuses[stage] ?? AgentStepStatus.idle;
  List<AiAgentSession> get sessions => List.unmodifiable(_sessions);
  String? get activeSessionId => _activeSessionId;
  String get currentEpisodeId => _currentEpisodeId;
  String get seedPrompt => _seedPrompt;

  AiAgentSession? get activeSession {
    if (_activeSessionId == null) return null;
    for (final s in _sessions) {
      if (s.id == _activeSessionId) return s;
    }
    return null;
  }

  List<EpisodeIdea> get ideas => List.unmodifiable(_ideas);
  List<AgentRunLogEntry> get logs => List.unmodifiable(_logs);
  TokenUsage get sessionUsage => _sessionUsage;
  String get currentActivity => _currentActivity;
  bool get isAnyRunning =>
      _statuses.values.any((s) => s == AgentStepStatus.running) ||
      _isBatchRunning;
  int get imageProgressDone => _imageProgressDone;
  int get imageProgressTotal => _imageProgressTotal;

  // ---------------------------------------------------------------------------
  // AI SESSIONS MANAGEMENT (PERSISTENT PER EPISODE)
  // ---------------------------------------------------------------------------
  void loadForEpisode(StoryEpisode episode) {
    _currentProjectId = episode.projectId;
    _currentEpisodeId = episode.id;
    _sessions = List<AiAgentSession>.from(episode.aiSessions);

    String? targetId = episode.activeAiSessionId;
    if (targetId == null || !_sessions.any((s) => s.id == targetId)) {
      targetId = _sessions.isNotEmpty ? _sessions.first.id : null;
    }
    _activeSessionId = targetId;
    _applySessionToWorkingState(activeSession);
    notifyListeners();
  }

  void _applySessionToWorkingState(AiAgentSession? session) {
    for (final s in AgentStageId.values) {
      final restored = session?.statuses[s] ?? AgentStepStatus.idle;
      _statuses[s] =
          restored == AgentStepStatus.running ? AgentStepStatus.idle : restored;
    }
    _ideas = session != null ? List<EpisodeIdea>.from(session.ideas) : [];
    _logs
      ..clear()
      ..addAll(session?.logs ?? const []);
    _sessionUsage = session?.usage ?? const TokenUsage();
    _seedPrompt = session?.seedPrompt ?? '';
    if (session != null &&
        (session.ideas.isNotEmpty || session.logs.isNotEmpty)) {
      _currentActivity =
          'Sesión "${session.title}" cargada (${session.ideas.length} ideas · ${session.usage.totalTokens} tokens).';
    } else if (session != null) {
      _currentActivity = 'Sesión "${session.title}" lista para ejecutar agentes.';
    } else {
      _currentActivity = 'Listo para ejecutar agentes Gemini.';
    }
  }

  int _nextSessionNumber() {
    int n = _sessions.length + 1;
    while (_sessions.any((s) => s.title.trim() == 'Sesión #$n')) {
      n++;
    }
    return n;
  }

  AiAgentSession _ensureActiveSession() {
    final existing = activeSession;
    if (existing != null) return existing;
    final now = DateTime.now();
    final created = AiAgentSession(
      id: _uuid.v4(),
      projectId: _currentProjectId,
      episodeId: _currentEpisodeId,
      title: 'Sesión #${_nextSessionNumber()}',
      createdAt: now,
      updatedAt: now,
      seedPrompt: _seedPrompt,
      statuses: Map<AgentStageId, AgentStepStatus>.from(_statuses),
      ideas: List<EpisodeIdea>.from(_ideas),
      logs: List<AgentRunLogEntry>.from(_logs),
      usage: _sessionUsage,
    );
    _sessions = [..._sessions, created];
    _activeSessionId = created.id;
    return created;
  }

  void _persistCurrentSession({bool immediateSave = true}) {
    final current = _ensureActiveSession();
    final updated = current.copyWith(
      updatedAt: DateTime.now(),
      seedPrompt: _seedPrompt,
      statuses: Map<AgentStageId, AgentStepStatus>.from(_statuses),
      ideas: List<EpisodeIdea>.from(_ideas),
      logs: List<AgentRunLogEntry>.from(_logs),
      usage: _sessionUsage,
    );
    _sessions =
        _sessions.map((s) => s.id == updated.id ? updated : s).toList();
    onSessionsChanged?.call(
      List<AiAgentSession>.from(_sessions),
      _activeSessionId,
      immediateSave: immediateSave,
    );
  }

  AiAgentSession createNewSession({String? title}) {
    final now = DateTime.now();
    final cleanTitle = (title != null && title.trim().isNotEmpty)
        ? title.trim()
        : 'Sesión #${_nextSessionNumber()}';
    final created = AiAgentSession(
      id: _uuid.v4(),
      projectId: _currentProjectId,
      episodeId: _currentEpisodeId,
      title: cleanTitle,
      createdAt: now,
      updatedAt: now,
      statuses: AiAgentSession.defaultStatuses(),
    );
    _sessions = [..._sessions, created];
    _activeSessionId = created.id;
    _applySessionToWorkingState(created);
    onSessionsChanged?.call(
      List<AiAgentSession>.from(_sessions),
      _activeSessionId,
      immediateSave: true,
    );
    notifyListeners();
    return created;
  }

  void selectSession(String sessionId) {
    if (_activeSessionId == sessionId) return;
    final target = _sessions.where((s) => s.id == sessionId).firstOrNull;
    if (target == null) return;
    _activeSessionId = target.id;
    _applySessionToWorkingState(target);
    onSessionsChanged?.call(
      List<AiAgentSession>.from(_sessions),
      _activeSessionId,
      immediateSave: true,
    );
    notifyListeners();
  }

  void renameSession(String sessionId, String newTitle) {
    final trimmed = newTitle.trim();
    if (trimmed.isEmpty) return;
    bool changed = false;
    _sessions = _sessions.map((s) {
      if (s.id != sessionId) return s;
      changed = true;
      return s.copyWith(title: trimmed, updatedAt: DateTime.now());
    }).toList();
    if (!changed) return;
    onSessionsChanged?.call(
      List<AiAgentSession>.from(_sessions),
      _activeSessionId,
      immediateSave: true,
    );
    notifyListeners();
  }

  void deleteSession(String sessionId) {
    if (!_sessions.any((s) => s.id == sessionId)) return;
    _sessions = _sessions.where((s) => s.id != sessionId).toList();
    if (_activeSessionId == sessionId) {
      _activeSessionId = _sessions.isNotEmpty ? _sessions.last.id : null;
      _applySessionToWorkingState(activeSession);
    }
    onSessionsChanged?.call(
      List<AiAgentSession>.from(_sessions),
      _activeSessionId,
      immediateSave: true,
    );
    notifyListeners();
  }

  void updateSeedPrompt(String prompt, {bool immediateSave = false}) {
    if (_seedPrompt == prompt) return;
    final hadSession = _activeSessionId != null;
    _seedPrompt = prompt;
    if (!hadSession && prompt.trim().isEmpty) return;
    _persistCurrentSession(immediateSave: immediateSave);
    if (!hadSession) {
      notifyListeners();
    }
  }

  EpisodeIdea? get selectedIdea {
    for (final idea in _ideas) {
      if (idea.selected) return idea;
    }
    return _ideas.isNotEmpty ? _ideas.first : null;
  }

  void selectIdea(String ideaId) {
    _ideas = _ideas
        .map((i) => i.copyWith(selected: i.id == ideaId))
        .toList();
    _persistCurrentSession(immediateSave: true);
    notifyListeners();
  }

  void setManualIdea(String title, String premise) {
    final manual = EpisodeIdea(
      id: _uuid.v4(),
      title: title.trim().isEmpty ? 'Idea personalizada' : title.trim(),
      premise: premise.trim(),
      recommended: true,
      selected: true,
    );
    _ideas = [
      manual,
      ..._ideas.map((i) => i.copyWith(selected: false)),
    ];
    _statuses[AgentStageId.ideator] = AgentStepStatus.completed;
    _statuses[AgentStageId.critic] = AgentStepStatus.completed;
    _persistCurrentSession(immediateSave: true);
    notifyListeners();
  }

  void requestCancelBatch() {
    _cancelRequested = true;
    _currentActivity = 'Deteniendo ejecución al terminar el paso actual...';
    notifyListeners();
  }

  void clearLogsAndUsage() {
    _logs.clear();
    _sessionUsage = const TokenUsage();
    _currentActivity = 'Historial y contador de tokens reiniciados.';
    if (_activeSessionId != null) {
      _persistCurrentSession(immediateSave: true);
    }
    notifyListeners();
  }

  void _log({
    required AgentStageId stage,
    required String agentLabel,
    required String modelUsed,
    required String message,
    TokenUsage usage = const TokenUsage(),
    String? contextSnapshot,
    bool isError = false,
  }) {
    _sessionUsage = _sessionUsage + usage;
    _logs.insert(
      0,
      AgentRunLogEntry(
        timestamp: DateTime.now(),
        stage: stage,
        agentLabel: agentLabel,
        modelUsed: modelUsed,
        message: message,
        usage: usage,
        contextSnapshot: contextSnapshot,
        isError: isError,
      ),
    );
    if (_logs.length > 100) {
      _logs.removeRange(100, _logs.length);
    }
    _persistCurrentSession(immediateSave: true);
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // AGENT 1: IDEATOR (SHOWRUNNER)
  // ---------------------------------------------------------------------------
  Future<List<EpisodeIdea>> runIdeator({
    required StoryboardProject project,
    required StoryEpisode episode,
    String seedPrompt = '',
  }) async {
    const stage = AgentStageId.ideator;
    final route = gemini.config.resolveStage(stage);
    final model = route.model;
    final modelTag =
        route.profile != null ? '${route.profile!.name} · $model' : model;
    _currentProjectId = project.id;
    _currentEpisodeId = episode.id;
    _seedPrompt = seedPrompt;
    _ensureActiveSession();
    _statuses[stage] = AgentStepStatus.running;
    _currentActivity =
        'Agente 1 (Ideador) generando propuestas vía ${route.profile?.name ?? "API"}...';
    notifyListeners();

    final compactBible = GeminiService.buildCompactBible(project);
    final memory = GeminiService.buildRollingEpisodesMemory(project, episode);
    final hasOpeningFormulas = project.activeCatchphrases
        .any((c) => c.category == 'Apertura / Gancho');
    final formulaHint = hasOpeningFormulas
        ? '\nAprovecha las fórmulas de "Apertura / Gancho" definidas en la Identidad Verbal de la Biblia (adaptando los [huecos] al conflicto del capítulo sin copiar literal).'
        : '';
    final viralFormulaHint = project.activeViralFormulas.isNotEmpty
        ? '\nOBLIGATORIO — FÓRMULAS VIRALES ACTIVAS: Cada idea propuesta debe estructurarse explícitamente siguiendo las Fórmulas Virales activas en la Biblia (cumpliendo cada bloque — por ejemplo: Un Mundo, Una Norma, Un Peligro — y adaptando su gancho de apertura).'
        : '';
    final inspHint = project.activeInspirations.isNotEmpty
        ? '\nINSPIRACIONES ACTIVAS: Canaliza el ritmo, la energía y la imaginación de las Inspiraciones/Referentes activos en la Biblia (sin copiar nombres ni personajes con derechos de autor).'
        : '';
    final userPrompt = '''
$compactBible

$memory

EPISODIO ACTUAL: Ep.${episode.episodeNumber} "${episode.title}"
PETICIÓN / SEMILLA DEL CREADOR: ${seedPrompt.trim().isEmpty ? 'Propón 5 ideas frescas y adictivas coherentes con la Biblia y sin repetir episodios previos.' : seedPrompt.trim()}$formulaHint$viralFormulaHint$inspHint

Devuelve ÚNICAMENTE JSON válido con este formato exacto:
{
  "ideas": [
    {
      "title": "Título breve",
      "premise": "Premisa de 2 frases claras",
      "main_conflict": "Conflicto principal",
      "hook_twist": "Giro principal o gancho final"
    }
  ]
}
''';

    try {
      final res = await gemini.generateJson(
        model: model,
        profile: route.profile,
        systemInstruction:
            'Eres un Showrunner experto en series episódicas para animación y video IA. Responde en español, conciso, creativo y estrictamente fiel a la Biblia del proyecto. Devuelve SOLO JSON.',
        userPrompt: userPrompt,
        temperature: 0.8,
      );

      final map = res.data as Map<String, dynamic>;
      final rawList = (map['ideas'] as List?) ?? const [];
      final parsed = <EpisodeIdea>[];
      for (int i = 0; i < rawList.length; i++) {
        final item = rawList[i];
        if (item is! Map<String, dynamic>) continue;
        parsed.add(
          EpisodeIdea(
            id: _uuid.v4(),
            title: (item['title'] ?? 'Idea ${i + 1}').toString(),
            premise: (item['premise'] ?? '').toString(),
            mainConflict: (item['main_conflict'] ?? '').toString(),
            hookTwist: (item['hook_twist'] ?? '').toString(),
            selected: i == 0,
          ),
        );
      }

      _ideas = parsed;
      _statuses[stage] = AgentStepStatus.completed;
      _currentActivity = 'Agente 1 generó ${parsed.length} ideas.';
      _log(
        stage: stage,
        agentLabel: 'Agente 1 · Ideador',
        modelUsed: modelTag,
        message: 'Generó ${parsed.length} propuestas para Ep.${episode.episodeNumber}.',
        usage: res.usage,
        contextSnapshot: userPrompt,
      );
      return parsed;
    } catch (e) {
      _statuses[stage] = AgentStepStatus.error;
      _currentActivity = 'Error en Agente 1 (Ideador): $e';
      _log(
        stage: stage,
        agentLabel: 'Agente 1 · Ideador',
        modelUsed: modelTag,
        message: e.toString(),
        contextSnapshot: userPrompt,
        isError: true,
      );
      rethrow;
    }
  }

  // ---------------------------------------------------------------------------
  // AGENT 2: CRITIC / VIABILITY ANALYST
  // ---------------------------------------------------------------------------
  Future<List<EpisodeIdea>> runCritic({
    required StoryboardProject project,
  }) async {
    if (_ideas.isEmpty) {
      throw Exception('Ejecuta primero el Agente 1 (Ideador) para tener ideas que analizar.');
    }
    const stage = AgentStageId.critic;
    final route = gemini.config.resolveStage(stage);
    final model = route.model;
    final modelTag =
        route.profile != null ? '${route.profile!.name} · $model' : model;
    _statuses[stage] = AgentStepStatus.running;
    _currentActivity =
        'Agente 2 (Crítico) evaluando retención vía ${route.profile?.name ?? "API"}...';
    notifyListeners();

    final compactBible = GeminiService.buildCompactBible(project);
    final ideasJson = _ideas
        .asMap()
        .entries
        .map((e) => {
              'index': e.key,
              'title': e.value.title,
              'premise': e.value.premise,
              'main_conflict': e.value.mainConflict,
              'hook_twist': e.value.hookTwist,
            })
        .toList();

    final userPrompt = '''
$compactBible

IDEAS A EVALUAR:
${ideasJson.map((m) => '#${m['index']}: ${m['title']} — ${m['premise']} | Conflicto: ${m['main_conflict']} | Giro: ${m['hook_twist']}').join('\n')}

Evalúa cada idea (0-100) según: gancho inicial, cumplimiento de las Fórmulas Virales activas en la Biblia (ej. Un Mundo / Una Norma / Un Peligro), sintonía con el ritmo y energía de las Inspiraciones/Referentes activos, ritmo para actos con cliffhangers, aprovechamiento natural de la Identidad Verbal (sin sonar forzado), coherencia y viabilidad visual en 3D/Video IA. Marca las 2 mejores con "recommended": true.
Devuelve SOLO JSON exacto:
{
  "evaluations": [
    {
      "index": 0,
      "score": 92,
      "recommended": true,
      "ai_feasibility": "Alta / Media / Compleja + razón breve",
      "critique": "Pros y contras concisos en 2 líneas"
    }
  ]
}
''';

    try {
      final res = await gemini.generateJson(
        model: model,
        profile: route.profile,
        systemInstruction:
            'Eres un Analista de Guión y Productor de Video IA estricto y objetivo. Evalúa ideas en español con criterio comercial y técnico. Devuelve SOLO JSON.',
        userPrompt: userPrompt,
        temperature: 0.35,
      );

      final map = res.data as Map<String, dynamic>;
      final evals = (map['evaluations'] as List?) ?? const [];
      final updated = List<EpisodeIdea>.from(_ideas);

      for (final ev in evals) {
        if (ev is! Map<String, dynamic>) continue;
        final idx = (ev['index'] as num?)?.toInt() ?? -1;
        if (idx < 0 || idx >= updated.length) continue;
        updated[idx] = updated[idx].copyWith(
          criticScore: (ev['score'] as num?)?.toInt(),
          recommended: ev['recommended'] == true,
          aiFeasibility: (ev['ai_feasibility'] ?? '').toString(),
          criticNotes: (ev['critique'] ?? '').toString(),
        );
      }

      // Auto-select top scored idea
      updated.sort((a, b) => (b.criticScore ?? 0).compareTo(a.criticScore ?? 0));
      _ideas = updated
          .asMap()
          .entries
          .map((e) => e.value.copyWith(selected: e.key == 0))
          .toList();

      _statuses[stage] = gemini.config.pauseBetweenSteps
          ? AgentStepStatus.waitingApproval
          : AgentStepStatus.completed;
      _currentActivity =
          'Agente 2 evaluó ${_ideas.length} ideas. Mejor recomendada: "${_ideas.first.title}".';
      _log(
        stage: stage,
        agentLabel: 'Agente 2 · Crítico',
        modelUsed: modelTag,
        message:
            'Recomendó "${_ideas.first.title}" (${_ideas.first.criticScore ?? 0}/100). Esperando selección del director.',
        usage: res.usage,
        contextSnapshot: userPrompt,
      );
      return _ideas;
    } catch (e) {
      _statuses[stage] = AgentStepStatus.error;
      _currentActivity = 'Error en Agente 2 (Crítico): $e';
      _log(
        stage: stage,
        agentLabel: 'Agente 2 · Crítico',
        modelUsed: modelTag,
        message: e.toString(),
        contextSnapshot: userPrompt,
        isError: true,
      );
      rethrow;
    }
  }

  // ---------------------------------------------------------------------------
  // AGENT 3: EPISODIC SCREENWRITER (2-PHASE FAST ACT-BY-ACT GENERATION)
  // ---------------------------------------------------------------------------
  StoryAct _parseActFromMap({
    required Map<String, dynamic> aMap,
    required int fallbackActNum,
    required String? forcedActId,
    required StoryEpisode episode,
    required StoryboardProject project,
    required Set<String> validCharIds,
    required Set<String> validLocIds,
  }) {
    final actNum = (aMap['act_number'] as num?)?.toInt() ?? fallbackActNum;
    final actId = forcedActId ?? _uuid.v4();
    final rawBeats = (aMap['beats'] as List?) ?? const [];
    final parsedBeats = <StoryBeat>[];
    for (int bIdx = 0; bIdx < rawBeats.length; bIdx++) {
      final bMap = rawBeats[bIdx];
      if (bMap is! Map<String, dynamic>) continue;
      final locRaw = bMap['location_id']?.toString();
      final charsRaw = ((bMap['character_ids'] as List?) ?? const [])
          .map((e) => e.toString())
          .where(validCharIds.contains)
          .toList();
      final comp = (bMap['ai_complexity'] ?? 'Normal').toString();
      parsedBeats.add(
        StoryBeat(
          id: _uuid.v4(),
          actId: actId,
          episodeId: episode.id,
          projectId: project.id,
          position: bIdx,
          title: (bMap['title'] ?? 'Beat ${bIdx + 1}').toString(),
          actionSummary: (bMap['action_summary'] ?? '').toString(),
          narrativeProse: (bMap['narrative_prose'] ?? '').toString(),
          dialogueText: (bMap['dialogue_text'] ?? '').toString(),
          sfxNotes: (bMap['sfx_notes'] ?? '').toString(),
          twistOrEmotion: (bMap['twist_or_emotion'] ?? '').toString(),
          temporaryModifiers: (bMap['temporary_modifiers'] ?? '').toString(),
          estimatedDurationSec:
              ((bMap['estimated_duration_sec'] as num?)?.toDouble() ?? 8.0)
                  .clamp(2.0, 60.0),
          aiComplexity: StoryConstants.aiComplexities.contains(comp)
              ? comp
              : 'Normal',
          locationId:
              (locRaw != null && validLocIds.contains(locRaw)) ? locRaw : null,
          characterIds: charsRaw,
        ),
      );
    }

    final actComp = (aMap['ai_complexity'] ?? 'Normal').toString();
    return StoryAct(
      id: actId,
      episodeId: episode.id,
      projectId: project.id,
      actNumber: actNum,
      title: (aMap['title'] ?? 'Acto ${StoryConstants.romanNumeral(actNum)}')
          .toString(),
      dramaticFunction: (aMap['dramatic_function'] ?? '').toString(),
      objective: (aMap['objective'] ?? '').toString(),
      cliffhangerHook: (aMap['cliffhanger_hook'] ?? '').toString(),
      targetDurationSec:
          ((aMap['target_duration_sec'] as num?)?.toDouble() ?? 24.0)
              .clamp(8.0, 300.0),
      aiComplexity: StoryConstants.aiComplexities.contains(actComp)
          ? actComp
          : 'Normal',
      colorHex: StoryConstants.actPaletteHexes[
          (actNum - 1) % StoryConstants.actPaletteHexes.length],
      beats: parsedBeats,
    );
  }

  Future<({List<StoryAct> acts, String continuitySummary, String episodeTitle})>
      runScreenwriter({
    required StoryboardProject project,
    required StoryEpisode episode,
    String? customIdeaSummary,
    StoryAct? singleActToRegenerate,
  }) async {
    const stage = AgentStageId.screenwriter;
    final route = gemini.config.resolveStage(stage);
    final model = route.model;
    final profileLabel = route.profile?.name ?? 'API';
    String effectiveModelTag =
        route.profile != null ? '${route.profile!.name} · $model' : model;
    _statuses[stage] = AgentStepStatus.running;
    _cancelRequested = false;
    _currentActivity = singleActToRegenerate != null
        ? 'Agente 3 (Guionista) reescribiendo ${singleActToRegenerate.shortLabel} vía $profileLabel...'
        : 'Agente 3 (Guionista) armando escaleta de ${project.defaultActCount} Actos vía $profileLabel...';
    notifyListeners();

    final compactBible = GeminiService.buildCompactBible(project);
    final memory = GeminiService.buildRollingEpisodesMemory(project, episode);
    final chosen = selectedIdea;
    final ideaBlock = (customIdeaSummary != null && customIdeaSummary.trim().isNotEmpty)
        ? customIdeaSummary.trim()
        : (chosen != null
            ? 'Título: ${chosen.title}\nPremisa: ${chosen.premise}\nConflicto: ${chosen.mainConflict}\nGiro: ${chosen.hookTwist}'
            : (episode.episodeIdeaNotes.trim().isNotEmpty
                ? episode.episodeIdeaNotes.trim()
                : 'Episodio "${episode.title}": ${episode.synopsis}'));

    final actCount = project.defaultActCount.clamp(3, 6);
    final requiredCps = project.activeCatchphrases
        .where((c) => c.isRequiredPerEpisode)
        .toList();
    final verbalRule = requiredCps.isNotEmpty
        ? '\nREGLA DE IDENTIDAD VERBAL: Integra de forma natural en el diálogo o voz en off las frases/fórmulas OBLIGATORIAS de la Biblia (adaptando [huecos], sin repetirlas en todas las escenas).'
        : '';
    final viralFormulaRule = project.activeViralFormulas.isNotEmpty
        ? '\nREGLA DE FÓRMULA VIRAL ACTIVA: Abre el Acto I usando/adaptando el Gancho de Apertura de la Fórmula Viral activa (ej. "En este pueblo/ciudad/mundo/escuela...") y desarrolla TODOS los bloques de la fórmula (ej. Un Mundo → Una Norma → Un Peligro) respetando sus reglas de ritmo.'
        : '';
    final inspRule = project.activeInspirations.isNotEmpty
        ? '\nREGLA DE RITMO E INSPIRACIÓN: Adopta el pacing, energía, nivel de aventura y tono de las Inspiraciones activas en la Biblia, manteniendo personajes e historia 100% originales.'
        : '';

    final validCharIds = project.characters.map((c) => c.id).toSet();
    final validLocIds = project.locations.map((l) => l.id).toSet();
    const systemPrompt =
        'Eres un Guionista Jefe de series episódicas animadas y video 3D/IA. Escribes en español con ritmo visual cinematográfico, diálogos ágiles y cero relleno. Respetas la Biblia del Proyecto y manejas variaciones temporales de personajes con coherencia. Devuelve SOLO JSON válido y conciso.';

    String lastPromptSnapshot = '';

    try {
      // -----------------------------------------------------------------------
      // MODE A: SINGLE-ACT REWRITE (1 fast compact call)
      // -----------------------------------------------------------------------
      if (singleActToRegenerate != null) {
        final singlePrompt = '''
$compactBible

$memory

IDEA APROBADA DEL EPISODIO:
$ideaBlock

MODO REGENERACIÓN DE UN SOLO ACTO:
Reescribe ÚNICAMENTE el Acto ${singleActToRegenerate.actNumber} ("${singleActToRegenerate.title}") con 2 a 3 beats concretos (Escaleta + Guión literario + Diálogo + SFX).$viralFormulaRule$inspRule

Usa ÚNICAMENTE los character_ids y location_id exactos listados en la Biblia.
REGLA DE ESTADO BASE Y MODIFICADORES TEMPORALES: Si la trama exige una variación pasajera (suciedad, disfraz, golpe, efecto temporal), regístrala en "temporary_modifiers" (si está normal, déjalo "").
Devuelve SOLO JSON válido:
{
  "episode_title": "${episode.title}",
  "continuity_summary": "${episode.continuitySummary}",
  "acts": [
    {
      "act_number": ${singleActToRegenerate.actNumber},
      "title": "Acto ${StoryConstants.romanNumeral(singleActToRegenerate.actNumber)} · Nombre evocador",
      "dramatic_function": "Función dramática del acto",
      "objective": "Objetivo concreto",
      "cliffhanger_hook": "Giro o gancho de cierre",
      "target_duration_sec": ${singleActToRegenerate.targetDurationSec.round()},
      "ai_complexity": "Normal",
      "beats": [
        {
          "title": "Título corto",
          "action_summary": "Escaleta en 1-2 frases",
          "narrative_prose": "Desarrollo visual concreto (2-3 frases)",
          "dialogue_text": "PERSONAJE: Línea de diálogo o V.O.",
          "sfx_notes": "SFX / Música",
          "twist_or_emotion": "Emoción o micro-giro",
          "temporary_modifiers": "",
          "estimated_duration_sec": 8,
          "ai_complexity": "Normal",
          "location_id": null,
          "character_ids": []
        }
      ]
    }
  ]
}
''';
        lastPromptSnapshot = singlePrompt;

        final res = await gemini.generateJson(
          model: model,
          profile: route.profile,
          systemInstruction: systemPrompt,
          userPrompt: singlePrompt,
          temperature: 0.72,
        );
        if (res.modelUsed.isNotEmpty) {
          effectiveModelTag = route.profile != null
              ? '${route.profile!.name} · ${res.modelUsed}'
              : res.modelUsed;
        }
        final map = res.data as Map<String, dynamic>;
        final rawActs = (map['acts'] as List?) ?? const [];
        final parsedActs = rawActs
            .whereType<Map<String, dynamic>>()
            .map((aMap) => _parseActFromMap(
                  aMap: aMap,
                  fallbackActNum: singleActToRegenerate.actNumber,
                  forcedActId: singleActToRegenerate.id,
                  episode: episode,
                  project: project,
                  validCharIds: validCharIds,
                  validLocIds: validLocIds,
                ))
            .toList();
        if (parsedActs.isEmpty) {
          throw Exception('El Guionista no devolvió un acto válido.');
        }

        _statuses[stage] = gemini.config.pauseBetweenSteps
            ? AgentStepStatus.waitingApproval
            : AgentStepStatus.completed;
        _statuses[AgentStageId.critic] = AgentStepStatus.completed;
        _currentActivity =
            'Agente 3 actualizó ${singleActToRegenerate.shortLabel} (${parsedActs.first.beats.length} beats).';
        _log(
          stage: stage,
          agentLabel: 'Agente 3 · Guionista 5 Actos',
          modelUsed: effectiveModelTag,
          message: _currentActivity,
          usage: res.usage,
          contextSnapshot: singlePrompt,
        );

        return (
          acts: parsedActs,
          continuitySummary:
              (map['continuity_summary'] ?? episode.continuitySummary)
                  .toString()
                  .trim(),
          episodeTitle:
              (map['episode_title'] ?? episode.title).toString().trim(),
        );
      }

      // -----------------------------------------------------------------------
      // MODE B: FULL EPISODE — PHASE 1 (FAST OUTLINE) + PHASE 2 (ACT-BY-ACT)
      // Keeps every HTTP call compact (~6-15s) to prevent 120s timeouts!
      // -----------------------------------------------------------------------
      final perActSec =
          (project.targetEpisodeDurationSec / actCount).round().clamp(10, 90);
      final outlinePrompt = '''
$compactBible

$memory

IDEA APROBADA DEL EPISODIO:
$ideaBlock

FASE 1 — ESCALETA MAESTRA EN $actCount ACTOS (RÁPIDA Y COMPACTA, SIN BEATS AÚN):
- Acto I: Plantea el mundo/conflicto principal y arranca con gancho fuerte.
- Actos intermedios: Complican el problema con obstáculos y giros/cliffhangers cortos.
- Acto $actCount: Clímax del episodio, resolución y remate/gancho final.$verbalRule$viralFormulaRule$inspRule

Devuelve SOLO JSON válido:
{
  "episode_title": "Título sugerido del episodio",
  "continuity_summary": "Resumen compacto (máx 100 palabras) de qué ocurre y el gancho final",
  "acts": [
    {
      "act_number": 1,
      "title": "Acto I · Nombre evocador",
      "dramatic_function": "Función dramática en 1 frase",
      "objective": "Objetivo concreto en 1-2 frases",
      "cliffhanger_hook": "Giro o gancho de cierre del acto",
      "target_duration_sec": $perActSec,
      "ai_complexity": "Normal"
    }
  ]
}
''';
      lastPromptSnapshot = outlinePrompt;

      final outlineRes = await gemini.generateJson(
        model: model,
        profile: route.profile,
        systemInstruction: systemPrompt,
        userPrompt: outlinePrompt,
        temperature: 0.72,
      );
      TokenUsage totalUsage = outlineRes.usage;
      String workingModel =
          outlineRes.modelUsed.isNotEmpty ? outlineRes.modelUsed : model;
      effectiveModelTag = route.profile != null
          ? '${route.profile!.name} · $workingModel'
          : workingModel;

      final outlineMap = outlineRes.data as Map<String, dynamic>;
      final rawOutlineActs = (outlineMap['acts'] as List?) ?? const [];
      if (rawOutlineActs.isEmpty) {
        throw Exception('El Guionista no devolvió la escaleta de actos.');
      }

      final epTitle =
          (outlineMap['episode_title'] ?? episode.title).toString().trim();
      final summary =
          (outlineMap['continuity_summary'] ?? '').toString().trim();

      final outlineRecap = rawOutlineActs
          .whereType<Map<String, dynamic>>()
          .map((a) =>
              'Acto ${a['act_number']}: ${a['title']} — Objetivo: ${a['objective']} | Giro: ${a['cliffhanger_hook']}')
          .join('\n');

      // Phase 2: Write Beats Act-by-Act (fast compact calls + live UI progress)
      final parsedActs = <StoryAct>[];
      final previousActsRecap = <String>[];

      for (int i = 0; i < rawOutlineActs.length; i++) {
        if (_cancelRequested) break;
        final rawAct = rawOutlineActs[i];
        if (rawAct is! Map<String, dynamic>) continue;
        final actNum = (rawAct['act_number'] as num?)?.toInt() ?? (i + 1);
        final actLabel = 'Acto ${StoryConstants.romanNumeral(actNum)}';

        _currentActivity =
            'Agente 3 (Guionista) escribiendo $actLabel (${i + 1}/${rawOutlineActs.length}) vía $workingModel...';
        notifyListeners();

        final prevContext = previousActsRecap.isEmpty
            ? 'Inicio absoluto del episodio.'
            : previousActsRecap.join('\n');

        final actPrompt = '''
$compactBible

EPISODIO: "$epTitle"
ESCALETA GENERAL DEL EPISODIO:
$outlineRecap

LO QUE ACABA DE OCURRIR EN ACTOS ANTERIORES:
$prevContext

ESCRIBE ÚNICAMENTE LOS BEATS (2 a 3 beats concretos) DEL ACTO $actNum:
- Título: ${rawAct['title']}
- Función dramática: ${rawAct['dramatic_function']}
- Objetivo: ${rawAct['objective']}
- Gancho de cierre: ${rawAct['cliffhanger_hook']}
- Duración meta: ${rawAct['target_duration_sec'] ?? perActSec}s
${actNum == 1 ? viralFormulaRule : ''}$verbalRule$inspRule

Usa ÚNICAMENTE los character_ids y location_id exactos de la Biblia.
Mantén "narrative_prose" visual y ágil (2-3 frases por beat) y "temporary_modifiers" vacío "" si los personajes están en estado base.
Devuelve SOLO JSON válido:
{
  "beats": [
    {
      "title": "Título corto del beat",
      "action_summary": "Escaleta en 1 frase",
      "narrative_prose": "Acción visual cinematográfica (2-3 frases)",
      "dialogue_text": "PERSONAJE: Diálogo corto o Voz en off",
      "sfx_notes": "SFX / Música",
      "twist_or_emotion": "Emoción o micro-giro",
      "temporary_modifiers": "",
      "estimated_duration_sec": 8,
      "ai_complexity": "Normal",
      "location_id": null,
      "character_ids": []
    }
  ]
}
''';
        lastPromptSnapshot = actPrompt;

        final actRes = await gemini.generateJson(
          model: workingModel,
          profile: route.profile,
          systemInstruction: systemPrompt,
          userPrompt: actPrompt,
          temperature: 0.72,
        );
        totalUsage = totalUsage + actRes.usage;
        if (actRes.modelUsed.isNotEmpty) {
          workingModel = actRes.modelUsed;
          effectiveModelTag = route.profile != null
              ? '${route.profile!.name} · $workingModel'
              : workingModel;
        }

        final actData = actRes.data as Map<String, dynamic>;
        final mergedActMap = <String, dynamic>{
          ...rawAct,
          'beats': (actData['beats'] as List?) ?? const [],
        };

        final builtAct = _parseActFromMap(
          aMap: mergedActMap,
          fallbackActNum: actNum,
          forcedActId: null,
          episode: episode,
          project: project,
          validCharIds: validCharIds,
          validLocIds: validLocIds,
        );
        parsedActs.add(builtAct);

        final beatTitles = builtAct.beats
            .map((b) => '${b.title}: ${b.actionSummary}')
            .join(' -> ');
        previousActsRecap.add('$actLabel: $beatTitles');
      }

      if (parsedActs.isEmpty) {
        if (_cancelRequested) {
          throw Exception('Generación detenida por el usuario.');
        }
        throw Exception('El Guionista no devolvió actos válidos.');
      }

      _statuses[stage] = gemini.config.pauseBetweenSteps
          ? AgentStepStatus.waitingApproval
          : AgentStepStatus.completed;
      _statuses[AgentStageId.critic] = AgentStepStatus.completed;
      final totalBeats =
          parsedActs.fold<int>(0, (s, a) => s + a.beats.length);
      _currentActivity = _cancelRequested
          ? 'Agente 3 detenido (${parsedActs.length}/${rawOutlineActs.length} actos y $totalBeats beats guardados).'
          : 'Agente 3 generó ${parsedActs.length} actos y $totalBeats beats.';

      _log(
        stage: stage,
        agentLabel: 'Agente 3 · Guionista 5 Actos',
        modelUsed: effectiveModelTag,
        message: _currentActivity,
        usage: totalUsage,
        contextSnapshot: outlinePrompt,
      );

      return (
        acts: parsedActs,
        continuitySummary: summary,
        episodeTitle: epTitle.isEmpty ? episode.title : epTitle,
      );
    } catch (e) {
      _statuses[stage] = AgentStepStatus.error;
      _currentActivity = 'Error en Agente 3 (Guionista): $e';
      _log(
        stage: stage,
        agentLabel: 'Agente 3 · Guionista 5 Actos',
        modelUsed: effectiveModelTag,
        message: e.toString(),
        contextSnapshot: lastPromptSnapshot,
        isError: true,
      );
      rethrow;
    } finally {
      notifyListeners();
    }
  }

  // ---------------------------------------------------------------------------
  // AGENT 4: STORYBOARD DIRECTOR (ACT-BY-ACT SCENE SEQUENCER — LOW TOKENS!)
  // ---------------------------------------------------------------------------
  Future<List<StoryScene>> runStoryboardDirector({
    required StoryboardProject project,
    required StoryEpisode episode,
    StoryAct? onlyForAct,
  }) async {
    final targetActs = onlyForAct != null
        ? [onlyForAct]
        : List<StoryAct>.from(episode.acts)
      ..sort((a, b) => a.actNumber.compareTo(b.actNumber));

    if (targetActs.isEmpty) {
      throw Exception(
        'Crea o genera primero los Actos y Beats en la pestaña "Guión (5 Actos)".',
      );
    }

    const stage = AgentStageId.storyboardDirector;
    final route = gemini.config.resolveStage(stage);
    final model = route.model;
    final modelTag =
        route.profile != null ? '${route.profile!.name} · $model' : model;
    _statuses[stage] = AgentStepStatus.running;
    _isBatchRunning = true;
    _cancelRequested = false;
    notifyListeners();

    final compactBible = GeminiService.buildCompactBible(project);
    final validCharIds = project.characters.map((c) => c.id).toSet();
    final validLocIds = project.locations.map((l) => l.id).toSet();
    final validPropIds = project.props.map((p) => p.id).toSet();

    final createdScenes = <StoryScene>[];
    String lastSceneBridge = episode.scenes.isNotEmpty
        ? 'Última escena previa: "${episode.scenes.last.title}" — ${episode.scenes.last.contextText}'
        : 'Inicio absoluto del episodio.';

    try {
      for (final act in targetActs) {
        if (_cancelRequested) break;
        _currentActivity =
            'Agente 4 (Director Storyboard) planificando ${act.shortLabel} vía ${route.profile?.name ?? "API"}...';
        notifyListeners();

        final beatsBlock = act.beats.isEmpty
            ? '- (Sin beats detallados; usa el objetivo del acto: ${act.objective})'
            : act.beats
                .asMap()
                .entries
                .map((e) =>
                    'Beat ${e.key + 1} (id="${e.value.id}") "${e.value.title}" [${e.value.estimatedDurationSec.round()}s, ${e.value.aiComplexity}]:\n'
                    '  Escaleta: ${e.value.actionSummary}\n'
                    '  Narrativa: ${e.value.narrativeProse}\n'
                    '  Diálogo: ${e.value.dialogueText}\n'
                    '  SFX: ${e.value.sfxNotes}'
                    '${e.value.temporaryModifiers.trim().isNotEmpty ? "\n  Modificadores temporales de personajes: ${e.value.temporaryModifiers.trim()}" : ""}')
                .join('\n');

        final userPrompt = '''
$compactBible

CONTINUIDAD DESDE ESCENA ANTERIOR:
$lastSceneBridge

ACTO A SECUENCIAR EN STORYBOARD:
${act.title} (${act.dramaticFunction})
Objetivo: ${act.objective}
Gancho de cierre: ${act.cliffhangerHook}
Duración meta del acto: ${act.targetDurationSec.round()}s

BEATS DE ESTE ACTO:
$beatsBlock

Convierte este acto en la mejor secuencia cinematográfica de escenas/planos (entre 2 y 5 escenas) para producción con generadores de Imagen y Video IA.
Reglas:
- Cada escena dura entre 3 y 8 segundos (ideal para clips I2V).
- Usa shot_type de esta lista: ${StoryConstants.shotTypes.join(', ')}.
- Usa camera_move de esta lista: ${StoryConstants.cameraMoves.join(', ')}.
- Usa aspect_ratio de esta lista: 21:9, 16:9, 4:3, 1:1, 3:4, 9:16 (predeterminado: ${project.defaultAspectRatio}).
- Incluye "beat_id" exacto cuando la escena venga de un beat.
- RITMO E INSPIRACIONES: Ajusta la duración de cada plano, el dinamismo de cámara y la energía visual al ritmo de las Fórmulas Virales e Inspiraciones activas en la Biblia (si la inspiración es ágil/aventurera, prioriza cortes dinámicos de 2.5–4.5s y acción visual constante).
- ESTADO BASE vs MODIFICADORES TEMPORALES: Usa la ficha de cada personaje como estado base. Si la trama o el beat introduce un cambio pasajero (suciedad, envejecimiento, disfraz, golpe/chichón, efecto/poder temporal), rellena "temporary_modifiers" y mantén esa continuidad en escenas siguientes hasta que el personaje vuelva a su estado base (entonces déjalo vacío "").

Devuelve SOLO JSON válido:
{
  "scenes": [
    {
      "beat_id": null,
      "title": "Título breve del plano",
      "aspect_ratio": "${project.defaultAspectRatio}",
      "col_span": 1,
      "duration_sec": 5,
      "shot_type": "Plano Medio (PM)",
      "camera_move": "Push-in (Acercamiento)",
      "lens": "35mm",
      "transition": "Corte directo",
      "location_id": null,
      "character_ids": [],
      "prop_ids": [],
      "context_text": "Descripción visual corta (aparece debajo de la viñeta)",
      "narrative_script": "INICIO -> DESARROLLO -> CIERRE del clip",
      "dialogue_text": "Diálogo o voz en off si aplica",
      "continuity_note": "Cómo enlaza exactamente con el plano anterior",
      "temporary_modifiers": "Vacío '' si están en estado base, o variación visual temporal activa en este plano",
      "image_prompt_notes": "Encuadre, luz y composición estática para Keyframe",
      "video_motion_notes": "Movimiento físico y cámara para Video IA (I2V)"
    }
  ]
}
''';

        final res = await gemini.generateJson(
          model: model,
          profile: route.profile,
          systemInstruction:
              'Eres un Director de Fotografía y Storyboard especializado en animación con IA (Veo, Kling, Runway, Nano Banana). Diseñas secuencias claras, sin saltos de eje y con continuidad visual impecable (incluyendo variaciones temporales de personajes según la trama). Responde en español y devuelve SOLO JSON.',
          userPrompt: userPrompt,
          temperature: 0.55,
        );

        final map = res.data as Map<String, dynamic>;
        final rawScenes = (map['scenes'] as List?) ?? const [];
        int actScenesCount = 0;

        for (final sMap in rawScenes) {
          if (sMap is! Map<String, dynamic>) continue;
          final shot = (sMap['shot_type'] ?? 'Plano Medio (PM)').toString();
          final cam = (sMap['camera_move'] ?? 'Fijo').toString();
          final trans = (sMap['transition'] ?? 'Corte directo').toString();
          final ratio = (sMap['aspect_ratio'] ?? project.defaultAspectRatio)
              .toString();
          final validRatio = AspectPreset.all.any((a) => a.code == ratio)
              ? ratio
              : project.defaultAspectRatio;
          final locRaw = sMap['location_id']?.toString();
          final beatRaw = sMap['beat_id']?.toString();
          final charIds = ((sMap['character_ids'] as List?) ?? const [])
              .map((e) => e.toString())
              .where(validCharIds.contains)
              .toList();
          final propIds = ((sMap['prop_ids'] as List?) ?? const [])
              .map((e) => e.toString())
              .where(validPropIds.contains)
              .toList();

          final matchedBeatId =
              (beatRaw != null && act.beats.any((b) => b.id == beatRaw))
                  ? beatRaw
                  : (act.beats.isNotEmpty ? act.beats.first.id : null);
          final rawTempMod = (sMap['temporary_modifiers'] ?? '').toString().trim();
          final fallbackBeatMod = matchedBeatId != null
              ? act.beats
                  .where((b) => b.id == matchedBeatId)
                  .map((b) => b.temporaryModifiers.trim())
                  .firstOrNull ??
                  ''
              : '';
          final finalTempMod =
              rawTempMod.isNotEmpty ? rawTempMod : fallbackBeatMod;

          final scene = StoryScene(
            id: _uuid.v4(),
            episodeId: episode.id,
            projectId: project.id,
            position: createdScenes.length,
            title: (sMap['title'] ?? 'Escena ${createdScenes.length + 1}')
                .toString(),
            aspectRatio: validRatio,
            colSpan: validRatio == '21:9'
                ? 2
                : (((sMap['col_span'] as num?)?.toInt() ?? 1).clamp(1, 2)),
            durationSec: ((sMap['duration_sec'] as num?)?.toDouble() ?? 5.0)
                .clamp(1.0, 30.0),
            shotType: StoryConstants.shotTypes.contains(shot)
                ? shot
                : 'Plano Medio (PM)',
            cameraMove:
                StoryConstants.cameraMoves.contains(cam) ? cam : 'Fijo',
            lens: (sMap['lens'] ?? '35mm').toString(),
            transition: StoryConstants.transitions.contains(trans)
                ? trans
                : 'Corte directo',
            locationId:
                (locRaw != null && validLocIds.contains(locRaw)) ? locRaw : null,
            characterIds: charIds,
            propIds: propIds,
            contextText: (sMap['context_text'] ?? '').toString(),
            narrativeScript: (sMap['narrative_script'] ?? '').toString(),
            dialogueText: (sMap['dialogue_text'] ?? '').toString(),
            continuityNote: (sMap['continuity_note'] ?? '').toString(),
            temporaryModifiers: finalTempMod,
            imagePromptNotes: (sMap['image_prompt_notes'] ?? '').toString(),
            videoMotionNotes: (sMap['video_motion_notes'] ?? '').toString(),
            actId: act.id,
            beatId: matchedBeatId,
          );
          createdScenes.add(scene);
          actScenesCount++;
          final modBridge = scene.temporaryModifiers.trim().isNotEmpty
              ? ' | Modificadores temporales activos: ${scene.temporaryModifiers.trim()}'
              : '';
          lastSceneBridge =
              'Última escena (${act.shortLabel}): "${scene.title}" — ${scene.contextText} (${scene.shotType}, ${scene.cameraMove})$modBridge.';
        }

        _log(
          stage: stage,
          agentLabel: 'Agente 4 · Director Storyboard',
          modelUsed: modelTag,
          message:
              '${act.shortLabel}: diseñó $actScenesCount viñetas enlazadas con continuidad.',
          usage: res.usage,
          contextSnapshot: userPrompt,
        );
      }

      _statuses[stage] = gemini.config.pauseBetweenSteps
          ? AgentStepStatus.waitingApproval
          : AgentStepStatus.completed;
      _statuses[AgentStageId.screenwriter] = AgentStepStatus.completed;
      _currentActivity =
          'Agente 4 creó ${createdScenes.length} escenas listas en el Storyboard.';
      _persistCurrentSession(immediateSave: true);
      return createdScenes;
    } catch (e) {
      _statuses[stage] = AgentStepStatus.error;
      _currentActivity = 'Error en Agente 4 (Director Storyboard): $e';
      _log(
        stage: stage,
        agentLabel: 'Agente 4 · Director Storyboard',
        modelUsed: modelTag,
        message: e.toString(),
        isError: true,
      );
      rethrow;
    } finally {
      _isBatchRunning = false;
      _cancelRequested = false;
      notifyListeners();
    }
  }

  // ---------------------------------------------------------------------------
  // AGENT 5: KEYFRAME ARTIST (MULTIMODAL IMAGE GEN + TURNAROUND 360° REFS)
  // ---------------------------------------------------------------------------
  Future<GeminiImageResult> generateSceneKeyframe({
    required StoryboardProject project,
    required StoryEpisode episode,
    required StoryScene scene,
    StoryScene? previousScene,
  }) async {
    const stage = AgentStageId.keyframeArtist;
    final route = gemini.config.resolveStage(stage);
    final model = route.model;
    final modelTag =
        route.profile != null ? '${route.profile!.name} · $model' : model;
    final wasBatch = _isBatchRunning;
    _statuses[stage] = AgentStepStatus.running;
    _currentActivity =
        'Agente 5 (Artista Keyframes) generando Escena #${(scene.position + 1).toString().padLeft(2, '0')} vía ${route.profile?.name ?? "API"}...';
    notifyListeners();

    // Build filtered multimodal references: Project Visual Style Ref + Turnaround Sheets 360° + Location ref!
    final refs = <GeminiReferenceImage>[];
    if (project.styleReferenceImageUrl != null &&
        project.styleReferenceImageUrl!.isNotEmpty) {
      final styleName = project.normalizedGeminiStyleHandle.isNotEmpty
          ? project.normalizedGeminiStyleHandle
          : project.title;
      refs.add(
        GeminiReferenceImage(
          label: 'Estilo Visual de la Serie ($styleName)',
          imageUrl: project.styleReferenceImageUrl!,
          isStyleReference: true,
        ),
      );
    }
    for (final cid in scene.characterIds) {
      final ch = project.findCharacter(cid);
      if (ch != null &&
          ch.referenceImageUrl != null &&
          ch.referenceImageUrl!.isNotEmpty) {
        refs.add(
          GeminiReferenceImage(
            label: 'Estado Base / Turnaround 360° de ${ch.name}',
            imageUrl: ch.referenceImageUrl!,
          ),
        );
      }
    }
    final loc = project.findLocation(scene.locationId);
    if (loc != null &&
        loc.referenceImageUrl != null &&
        loc.referenceImageUrl!.isNotEmpty) {
      refs.add(
        GeminiReferenceImage(
          label: 'Escenario base: ${loc.name}',
          imageUrl: loc.referenceImageUrl!,
        ),
      );
    }

    final prompt = AiPromptAssistant.buildMasterPrompt(
      project: project,
      episode: episode,
      scene: scene,
      previousScene: previousScene,
      format: AiPromptFormat.imageKeyframe,
    );

    final modDirective = scene.temporaryModifiers.trim().isNotEmpty
        ? 'IMPORTANTE — MODIFICADORES TEMPORALES DE TRAMA ACTIVOS: aplica sobre la identidad base del Turnaround estos cambios temporales exactos: ${scene.temporaryModifiers.trim()}. El personaje debe seguir siendo claramente reconocible como el mismo, pero mostrando estas alteraciones.'
        : 'Usa las imágenes de referencia adjuntas (Hoja de Personaje / Turnaround 360°) como ESTADO BASE canónico manteniendo reconocible rostro, silueta, proporciones y estilo, adaptando expresiones, postura o efectos físicos que describa la escena.';

    final conciseImagePrompt = '''
Genera UN SOLO FOTOGRÁMA (Keyframe cinematográfico limpio, sin texto ni viñetas divididas ni subtítulos) en relación de aspecto ${scene.aspectRatio}.
$modDirective

$prompt
''';

    try {
      final imgRes = await gemini.generateKeyframeImage(
        model: model,
        profile: route.profile,
        prompt: conciseImagePrompt,
        aspectRatio: scene.aspectRatio,
        referenceImages: refs,
      );

      if (!wasBatch) {
        _statuses[stage] = AgentStepStatus.completed;
        _statuses[AgentStageId.storyboardDirector] = AgentStepStatus.completed;
        _currentActivity =
            'Keyframe generado para Escena #${(scene.position + 1).toString().padLeft(2, '0')} (${refs.length} refs visuales usadas).';
      }

      _log(
        stage: stage,
        agentLabel: 'Agente 5 · Artista Keyframes',
        modelUsed: modelTag,
        message:
            'Escena #${(scene.position + 1).toString().padLeft(2, '0')} ("${scene.title}") generada usando ${refs.length} ref(s) de Estilo/Turnaround/Escenario.',
        usage: imgRes.usage,
        contextSnapshot: conciseImagePrompt,
      );
      return imgRes;
    } catch (e) {
      _statuses[stage] = AgentStepStatus.error;
      _currentActivity =
          'Error en Agente 5 (Escena #${(scene.position + 1).toString().padLeft(2, '0')}): $e';
      _log(
        stage: stage,
        agentLabel: 'Agente 5 · Artista Keyframes',
        modelUsed: modelTag,
        message: e.toString(),
        contextSnapshot: conciseImagePrompt,
        isError: true,
      );
      rethrow;
    }
  }

  Future<int> runKeyframeBatch({
    required StoryboardProject project,
    required StoryEpisode episode,
    required List<StoryScene> scenesToGenerate,
    required Future<void> Function(StoryScene scene, GeminiImageResult result)
        onImageReady,
  }) async {
    if (scenesToGenerate.isEmpty) return 0;
    const stage = AgentStageId.keyframeArtist;
    _isBatchRunning = true;
    _cancelRequested = false;
    _imageProgressDone = 0;
    _imageProgressTotal = scenesToGenerate.length;
    _statuses[stage] = AgentStepStatus.running;
    notifyListeners();

    int successCount = 0;
    final ordered = List<StoryScene>.from(episode.scenes)
      ..sort((a, b) => a.position.compareTo(b.position));

    try {
      for (final scene in scenesToGenerate) {
        if (_cancelRequested) break;
        final idx = ordered.indexWhere((s) => s.id == scene.id);
        final prev = idx > 0 ? ordered[idx - 1] : null;
        final res = await generateSceneKeyframe(
          project: project,
          episode: episode,
          scene: scene,
          previousScene: prev,
        );
        await onImageReady(scene, res);
        successCount++;
        _imageProgressDone = successCount;
        notifyListeners();
      }
      _statuses[stage] = AgentStepStatus.completed;
      _currentActivity = _cancelRequested
          ? 'Lote detenido por el usuario ($successCount/$_imageProgressTotal imágenes generadas).'
          : 'Lote completado: $successCount keyframes generados.';
      _persistCurrentSession(immediateSave: true);
      return successCount;
    } finally {
      _isBatchRunning = false;
      _cancelRequested = false;
      notifyListeners();
    }
  }
}
