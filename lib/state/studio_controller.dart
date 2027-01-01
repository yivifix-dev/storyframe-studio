import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../models/agent_models.dart';
import '../models/storyboard_models.dart';
import '../services/agent_orchestrator.dart';
import '../services/ai_prompt_assistant.dart';
import '../services/audio_service.dart';
import '../services/blender_render_service.dart';
import '../services/clipboard_relay_service.dart';
import '../services/gemini_service.dart';
import '../services/seed_data.dart';
import '../services/supabase_sync_service.dart';

enum StudioTab { board, sheet, script, agents, scriptAi, bible, characters, timeline }

class StudioController extends ChangeNotifier {
  final SupabaseSyncService syncService = SupabaseSyncService();
  final StudioAudioService audioService = StudioAudioService();
  final GeminiService geminiService = GeminiService();
  final BlenderRenderService blenderService = BlenderRenderService();
  late final AgentOrchestrator agents = AgentOrchestrator(geminiService);
  late final GeminiRelayController geminiRelay = GeminiRelayController(
    resolvePrompt: _resolveScenePromptForRelay,
    saveSceneImage: (
      sceneId,
      bytes, {
      required extension,
      required contentType,
    }) =>
        setSceneImageBytes(
      sceneId,
      bytes,
      extension: extension,
      contentType: contentType,
    ),
  );
  final Uuid _uuid = const Uuid();

  StudioController() {
    agents.onSessionsChanged = _handleAgentSessionsChanged;
    blenderService.addListener(_onBlenderChanged);
  }

  void _onBlenderChanged() {
    if (!_isDisposed) notifyListeners();
  }

  List<StoryboardProject> _projects = [];
  String? _activeProjectId;
  String? _activeEpisodeId;
  String? _filterCharacterId;
  String? _filterActId;
  StudioTab _activeTab = StudioTab.board;
  bool _showRuleOfThirds = false;
  bool _showLeftSidebar = true;
  bool _showRightBibleRail = true;
  bool _showSheetCaptions = true;
  bool _isLoading = true;

  SyncStatusState _syncState = SyncStatusState.localOnly;
  String _syncMessage = 'Guardado local en el dispositivo';
  Timer? _autoSyncTimer;
  Timer? _localSaveTimer;
  bool _hasUnsavedLocalChanges = false;
  bool _isDisposed = false;
  DateTime? _lastSavedAt;
  final Set<VoidCallback> _editorFlushers = {};
  Timer? _recordingTickTimer;

  List<StoryboardProject> get projects => _projects;
  StudioTab get activeTab => _activeTab;
  bool get showRuleOfThirds => _showRuleOfThirds;
  bool get showLeftSidebar => _showLeftSidebar;
  bool get showRightBibleRail => _showRightBibleRail;
  bool get showSheetCaptions => _showSheetCaptions;
  bool get isLoading => _isLoading;
  bool get isDisposed => _isDisposed;
  bool get hasUnsavedChanges => _hasUnsavedLocalChanges;
  DateTime? get lastSavedAt => _lastSavedAt;
  String? get filterCharacterId => _filterCharacterId;
  String? get filterActId => _filterActId;
  SyncStatusState get syncState => _syncState;
  String get syncMessage => _syncMessage;
  SupabaseConfig get supabaseConfig => syncService.config;
  GeminiConfig get geminiConfig => geminiService.config;

  void registerEditorFlusher(VoidCallback flusher) {
    _editorFlushers.add(flusher);
  }

  void unregisterEditorFlusher(VoidCallback flusher) {
    _editorFlushers.remove(flusher);
  }

  void _flushActiveEditors() {
    for (final fn in List<VoidCallback>.from(_editorFlushers)) {
      fn();
    }
  }

  Future<void> saveNow() async {
    _flushActiveEditors();
    _localSaveTimer?.cancel();
    _localSaveTimer = null;
    _hasUnsavedLocalChanges = false;
    await syncService.saveLocalProjects(_projects);
    _lastSavedAt = DateTime.now();
    if (!syncService.isCloudConnected) {
      _syncMessage = 'Guardado local';
    }
    if (!_isDisposed) notifyListeners();
  }

  void flushAllBeforeExit() {
    _flushActiveEditors();
    flushPendingLocalSave();
  }

  StoryboardProject get activeProject {
    if (_projects.isEmpty) {
      final demo = SeedData.createDemoProject();
      _projects = [demo];
      _activeProjectId = demo.id;
    }
    return _projects.firstWhere(
      (p) => p.id == _activeProjectId,
      orElse: () => _projects.first,
    );
  }

  StoryEpisode get activeEpisode {
    final proj = activeProject;
    if (proj.episodes.isEmpty) {
      final epId = _uuid.v4();
      final ep = StoryEpisode(
        id: epId,
        projectId: proj.id,
        episodeNumber: 1,
        title: 'Episodio 1',
        acts: StoryAct.buildTemplate(
          episodeId: epId,
          projectId: proj.id,
          nextId: _uuid.v4,
          actCount: proj.defaultActCount,
          totalDurationSec: proj.targetEpisodeDurationSec,
        ),
      );
      _replaceProject(proj.copyWith(episodes: [ep]));
      _activeEpisodeId = ep.id;
      return ep;
    }
    return proj.episodes.firstWhere(
      (e) => e.id == _activeEpisodeId,
      orElse: () => proj.episodes.first,
    );
  }

  List<StoryScene> get visibleScenes {
    var scenes = List<StoryScene>.from(activeEpisode.scenes)
      ..sort((a, b) => a.position.compareTo(b.position));
    if (_filterCharacterId != null) {
      scenes = scenes
          .where((s) => s.characterIds.contains(_filterCharacterId))
          .toList();
    }
    if (_filterActId != null) {
      scenes = scenes.where((s) => s.actId == _filterActId).toList();
    }
    return scenes;
  }

  StoryScene? getPreviousScene(StoryScene scene) {
    final ordered = List<StoryScene>.from(activeEpisode.scenes)
      ..sort((a, b) => a.position.compareTo(b.position));
    final idx = ordered.indexWhere((s) => s.id == scene.id);
    if (idx <= 0) return null;
    return ordered[idx - 1];
  }

  Future<void> initialize() async {
    _isLoading = true;
    notifyListeners();

    await Future.wait([
      syncService.loadConfig(),
      geminiService.loadConfig(),
      blenderService.loadConfig(),
    ]);
    final local = await syncService.loadLocalProjects();

    if (local.isNotEmpty) {
      _projects = local;
    } else if (syncService.isCloudConnected) {
      try {
        final cloud = await syncService.pullAllFromCloud();
        if (cloud.isNotEmpty) {
          _projects = cloud;
          await syncService.saveLocalProjects(_projects);
        }
      } catch (_) {}
    }

    if (_projects.isEmpty) {
      _projects = [SeedData.createDemoProject()];
      await syncService.saveLocalProjects(_projects);
    }

    _activeProjectId = _projects.first.id;
    _activeEpisodeId = _projects.first.episodes.isNotEmpty
        ? _projects.first.episodes.first.id
        : null;

    _syncState = syncService.isCloudConnected
        ? SyncStatusState.synced
        : SyncStatusState.localOnly;
    _syncMessage = syncService.isCloudConnected
        ? 'Conectado a Supabase'
        : 'Modo local (sin nube)';
    _lastSavedAt = DateTime.now();
    _isLoading = false;
    agents.loadForEpisode(activeEpisode);
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // NAVIGATION & UI PREFERENCES
  // ---------------------------------------------------------------------------
  void setTab(StudioTab tab) {
    if (_activeTab == tab) return;
    _flushActiveEditors();
    flushPendingLocalSave();
    _activeTab = tab;
    notifyListeners();
  }

  void toggleRuleOfThirds() {
    _showRuleOfThirds = !_showRuleOfThirds;
    notifyListeners();
  }

  void toggleLeftSidebar() {
    _showLeftSidebar = !_showLeftSidebar;
    notifyListeners();
  }

  void toggleRightBibleRail() {
    _showRightBibleRail = !_showRightBibleRail;
    notifyListeners();
  }

  void toggleSheetCaptions() {
    _showSheetCaptions = !_showSheetCaptions;
    notifyListeners();
  }

  void setFilterCharacter(String? charId) {
    _filterCharacterId = _filterCharacterId == charId ? null : charId;
    notifyListeners();
  }

  void setFilterAct(String? actId) {
    _filterActId = _filterActId == actId ? null : actId;
    notifyListeners();
  }

  void selectProject(String projectId) {
    if (geminiRelay.isActive) geminiRelay.stopQueue();
    _flushActiveEditors();
    flushPendingLocalSave();
    _activeProjectId = projectId;
    _filterCharacterId = null;
    _filterActId = null;
    final proj = activeProject;
    _activeEpisodeId =
        proj.episodes.isNotEmpty ? proj.episodes.first.id : null;
    agents.loadForEpisode(activeEpisode);
    notifyListeners();
  }

  void selectEpisode(String episodeId) {
    if (geminiRelay.isActive) geminiRelay.stopQueue();
    _flushActiveEditors();
    flushPendingLocalSave();
    _activeEpisodeId = episodeId;
    _filterCharacterId = null;
    _filterActId = null;
    agents.loadForEpisode(activeEpisode);
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // PROJECT CRUD
  // ---------------------------------------------------------------------------
  void createNewProject(String title, {bool demo = false}) {
    final created = demo
        ? SeedData.createDemoProject()
        : SeedData.createBlankProject(
            title: title.trim().isEmpty ? 'Nuevo Proyecto' : title.trim(),
          );
    _projects = [..._projects, created];
    _activeProjectId = created.id;
    _activeEpisodeId =
        created.episodes.isNotEmpty ? created.episodes.first.id : null;
    _filterCharacterId = null;
    _filterActId = null;
    agents.loadForEpisode(activeEpisode);
    _persistAndSync(created);
  }

  void updateActiveProject(
    StoryboardProject updated, {
    bool immediateSave = true,
  }) {
    _replaceProject(updated);
    _persistAndSync(updated, immediateSave: immediateSave);
  }

  Future<void> deleteActiveProject() async {
    if (_projects.length <= 1) return;
    final toRemove = activeProject.id;
    _projects = _projects.where((p) => p.id != toRemove).toList();
    _activeProjectId = _projects.first.id;
    _activeEpisodeId = _projects.first.episodes.isNotEmpty
        ? _projects.first.episodes.first.id
        : null;
    agents.loadForEpisode(activeEpisode);
    await syncService.saveLocalProjects(_projects);
    notifyListeners();
    if (syncService.isCloudConnected) {
      try {
        await syncService.deleteProjectFromCloud(toRemove);
      } catch (_) {}
    }
  }

  // ---------------------------------------------------------------------------
  // EPISODE CRUD
  // ---------------------------------------------------------------------------
  void addEpisode(String title, {String synopsis = ''}) {
    final proj = activeProject;
    final nextNum = proj.episodes.isEmpty
        ? 1
        : (proj.episodes
                .map((e) => e.episodeNumber)
                .reduce((a, b) => a > b ? a : b) +
            1);
    final epId = _uuid.v4();
    final acts = StoryAct.buildTemplate(
      episodeId: epId,
      projectId: proj.id,
      nextId: _uuid.v4,
      actCount: proj.defaultActCount,
      totalDurationSec: proj.targetEpisodeDurationSec,
    );
    final firstScene = StoryScene(
      id: _uuid.v4(),
      episodeId: epId,
      projectId: proj.id,
      position: 0,
      title: 'Escena de apertura',
      aspectRatio: proj.defaultAspectRatio,
      colSpan: proj.defaultAspectRatio == '21:9' ? 2 : 1,
      locationId: proj.locations.isNotEmpty ? proj.locations.first.id : null,
      contextText: 'Describe visualmente cómo abre este episodio...',
      durationSec: 5.0,
      actId: acts.isNotEmpty ? acts.first.id : null,
    );
    final ep = StoryEpisode(
      id: epId,
      projectId: proj.id,
      episodeNumber: nextNum,
      title: title.trim().isEmpty ? 'Episodio $nextNum' : title.trim(),
      synopsis: synopsis.trim(),
      acts: acts,
      scenes: [firstScene],
    );
    final updated = proj.copyWith(episodes: [...proj.episodes, ep]);
    _replaceProject(updated);
    _activeEpisodeId = ep.id;
    agents.loadForEpisode(ep);
    _persistAndSync(updated);
  }

  void updateActiveEpisode(
    StoryEpisode updatedEp, {
    bool immediateSave = true,
  }) {
    final proj = activeProject;
    final nextEps =
        proj.episodes.map((e) => e.id == updatedEp.id ? updatedEp : e).toList();
    final updatedProj = proj.copyWith(episodes: nextEps);
    _replaceProject(updatedProj);
    _persistAndSync(updatedProj, immediateSave: immediateSave);
  }

  void deleteEpisode(String episodeId) {
    final proj = activeProject;
    if (proj.episodes.length <= 1) return;
    final remaining = proj.episodes.where((e) => e.id != episodeId).toList();
    final renumbered = <StoryEpisode>[];
    for (int i = 0; i < remaining.length; i++) {
      renumbered.add(remaining[i].copyWith(episodeNumber: i + 1));
    }
    final updatedProj = proj.copyWith(episodes: renumbered);
    _replaceProject(updatedProj);
    if (_activeEpisodeId == episodeId) {
      _activeEpisodeId = renumbered.first.id;
    }
    agents.loadForEpisode(activeEpisode);
    _persistAndSync(updatedProj);
  }

  // ---------------------------------------------------------------------------
  // BIBLE: CHARACTERS, LOCATIONS, PROPS
  // ---------------------------------------------------------------------------
  StoryCharacter addCharacter({
    required String name,
    String role = 'Personaje',
    String appearancePrompt = '',
  }) {
    final proj = activeProject;
    final colorHex = StoryConstants
        .paletteHexes[proj.characters.length % StoryConstants.paletteHexes.length];
    final created = StoryCharacter(
      id: _uuid.v4(),
      projectId: proj.id,
      name: name.trim().isEmpty
          ? 'Personaje ${proj.characters.length + 1}'
          : name.trim(),
      role: role,
      appearancePrompt: appearancePrompt,
      colorHex: colorHex,
      sortOrder: proj.characters.length,
    );
    updateActiveProject(
      proj.copyWith(characters: [...proj.characters, created]),
    );
    return created;
  }

  void updateCharacter(StoryCharacter updated) {
    final proj = activeProject;
    final next = proj.characters
        .map((c) => c.id == updated.id ? updated : c)
        .toList();
    updateActiveProject(proj.copyWith(characters: next));
  }

  void deleteCharacter(String charId) {
    final proj = activeProject;
    final nextChars = proj.characters.where((c) => c.id != charId).toList();
    final nextEps = proj.episodes
        .map((ep) => ep.copyWith(
              scenes: ep.scenes
                  .map((s) => s.copyWith(
                        characterIds:
                            s.characterIds.where((id) => id != charId).toList(),
                      ))
                  .toList(),
            ))
        .toList();
    if (_filterCharacterId == charId) _filterCharacterId = null;
    updateActiveProject(proj.copyWith(characters: nextChars, episodes: nextEps));
  }

  StoryLocation addLocation({
    required String name,
    String visualDescription = '',
    String lightingMood = '',
  }) {
    final proj = activeProject;
    final created = StoryLocation(
      id: _uuid.v4(),
      projectId: proj.id,
      name: name.trim().isEmpty
          ? 'Escenario ${proj.locations.length + 1}'
          : name.trim(),
      visualDescription: visualDescription,
      lightingMood: lightingMood,
      sortOrder: proj.locations.length,
    );
    updateActiveProject(proj.copyWith(locations: [...proj.locations, created]));
    return created;
  }

  void updateLocation(StoryLocation updated) {
    final proj = activeProject;
    final next =
        proj.locations.map((l) => l.id == updated.id ? updated : l).toList();
    updateActiveProject(proj.copyWith(locations: next));
  }

  void deleteLocation(String locId) {
    final proj = activeProject;
    final nextLocs = proj.locations.where((l) => l.id != locId).toList();
    final nextEps = proj.episodes
        .map((ep) => ep.copyWith(
              scenes: ep.scenes
                  .map((s) =>
                      s.locationId == locId ? s.copyWith(clearLocation: true) : s)
                  .toList(),
            ))
        .toList();
    updateActiveProject(proj.copyWith(locations: nextLocs, episodes: nextEps));
  }

  StoryProp addProp({
    required String name,
    String visualDescription = '',
  }) {
    final proj = activeProject;
    final created = StoryProp(
      id: _uuid.v4(),
      projectId: proj.id,
      name: name.trim().isEmpty
          ? 'Objeto ${proj.props.length + 1}'
          : name.trim(),
      visualDescription: visualDescription,
      sortOrder: proj.props.length,
    );
    updateActiveProject(proj.copyWith(props: [...proj.props, created]));
    return created;
  }

  void updateProp(StoryProp updated) {
    final proj = activeProject;
    final next =
        proj.props.map((p) => p.id == updated.id ? updated : p).toList();
    updateActiveProject(proj.copyWith(props: next));
  }

  void deleteProp(String propId) {
    final proj = activeProject;
    final nextProps = proj.props.where((p) => p.id != propId).toList();
    final nextEps = proj.episodes
        .map((ep) => ep.copyWith(
              scenes: ep.scenes
                  .map((s) => s.copyWith(
                        propIds: s.propIds.where((id) => id != propId).toList(),
                      ))
                  .toList(),
            ))
        .toList();
    updateActiveProject(proj.copyWith(props: nextProps, episodes: nextEps));
  }

  StoryCatchphrase addCatchphrase({
    required String phrase,
    String category = 'Muletilla / Diálogo',
    String usageNote = '',
    String? characterId,
    bool isRequiredPerEpisode = true,
    bool isActive = true,
  }) {
    final proj = activeProject;
    final created = StoryCatchphrase(
      id: _uuid.v4(),
      projectId: proj.id,
      phrase: phrase.trim(),
      category: category,
      usageNote: usageNote.trim(),
      characterId: characterId,
      isRequiredPerEpisode: isRequiredPerEpisode,
      isActive: isActive,
      sortOrder: proj.catchphrases.length,
    );
    updateActiveProject(
      proj.copyWith(catchphrases: [...proj.catchphrases, created]),
    );
    return created;
  }

  void updateCatchphrase(StoryCatchphrase updated) {
    final proj = activeProject;
    final next = proj.catchphrases
        .map((c) => c.id == updated.id ? updated : c)
        .toList();
    updateActiveProject(proj.copyWith(catchphrases: next));
  }

  void toggleCatchphraseActive(String catchphraseId) {
    final proj = activeProject;
    final next = proj.catchphrases
        .map((c) => c.id == catchphraseId ? c.copyWith(isActive: !c.isActive) : c)
        .toList();
    updateActiveProject(proj.copyWith(catchphrases: next));
  }

  void deleteCatchphrase(String catchphraseId) {
    final proj = activeProject;
    final remaining =
        proj.catchphrases.where((c) => c.id != catchphraseId).toList();
    final reindexed = [
      for (int i = 0; i < remaining.length; i++)
        remaining[i].copyWith(sortOrder: i),
    ];
    updateActiveProject(proj.copyWith(catchphrases: reindexed));
  }

  // ---------------------------------------------------------------------------
  // VIRAL FORMULAS & CREATIVE INSPIRATIONS (BIBLE FOR AI AGENTS)
  // ---------------------------------------------------------------------------
  ViralFormula addViralFormula({
    required String name,
    String openingHook = '',
    List<ViralFormulaPart> parts = const [],
    String pacingAndRules = '',
    bool isActive = true,
  }) {
    final proj = activeProject;
    final created = ViralFormula(
      id: _uuid.v4(),
      projectId: proj.id,
      name: name.trim().isEmpty ? 'Nueva Fórmula Viral' : name.trim(),
      openingHook: openingHook.trim(),
      parts: parts,
      pacingAndRules: pacingAndRules.trim(),
      isActive: isActive,
      sortOrder: proj.viralFormulas.length,
    );
    updateActiveProject(
      proj.copyWith(viralFormulas: [...proj.viralFormulas, created]),
    );
    return created;
  }

  ViralFormula addViralFormulaFromPreset(ViralFormula preset) {
    return addViralFormula(
      name: preset.name,
      openingHook: preset.openingHook,
      parts: preset.parts,
      pacingAndRules: preset.pacingAndRules,
      isActive: true,
    );
  }

  void updateViralFormula(ViralFormula updated) {
    final proj = activeProject;
    final next = proj.viralFormulas
        .map((f) => f.id == updated.id ? updated : f)
        .toList();
    updateActiveProject(proj.copyWith(viralFormulas: next));
  }

  void toggleViralFormulaActive(String formulaId) {
    final proj = activeProject;
    final next = proj.viralFormulas
        .map((f) => f.id == formulaId ? f.copyWith(isActive: !f.isActive) : f)
        .toList();
    updateActiveProject(proj.copyWith(viralFormulas: next));
  }

  void deleteViralFormula(String formulaId) {
    final proj = activeProject;
    final remaining =
        proj.viralFormulas.where((f) => f.id != formulaId).toList();
    final reindexed = [
      for (int i = 0; i < remaining.length; i++)
        remaining[i].copyWith(sortOrder: i),
    ];
    updateActiveProject(proj.copyWith(viralFormulas: reindexed));
  }

  StoryInspiration addInspiration({
    required String title,
    String category = 'Película',
    String pacingNotes = '',
    String toneAndWorldNotes = '',
    String avoidNotes = '',
    bool isActive = true,
  }) {
    final proj = activeProject;
    final created = StoryInspiration(
      id: _uuid.v4(),
      projectId: proj.id,
      title: title.trim().isEmpty ? 'Nueva Inspiración' : title.trim(),
      category: category,
      pacingNotes: pacingNotes.trim(),
      toneAndWorldNotes: toneAndWorldNotes.trim(),
      avoidNotes: avoidNotes.trim(),
      isActive: isActive,
      sortOrder: proj.inspirations.length,
    );
    updateActiveProject(
      proj.copyWith(inspirations: [...proj.inspirations, created]),
    );
    return created;
  }

  StoryInspiration addInspirationFromPreset(StoryInspiration preset) {
    return addInspiration(
      title: preset.title,
      category: preset.category,
      pacingNotes: preset.pacingNotes,
      toneAndWorldNotes: preset.toneAndWorldNotes,
      avoidNotes: preset.avoidNotes,
      isActive: true,
    );
  }

  void updateInspiration(StoryInspiration updated) {
    final proj = activeProject;
    final next = proj.inspirations
        .map((i) => i.id == updated.id ? updated : i)
        .toList();
    updateActiveProject(proj.copyWith(inspirations: next));
  }

  void toggleInspirationActive(String inspirationId) {
    final proj = activeProject;
    final next = proj.inspirations
        .map((i) => i.id == inspirationId ? i.copyWith(isActive: !i.isActive) : i)
        .toList();
    updateActiveProject(proj.copyWith(inspirations: next));
  }

  void deleteInspiration(String inspirationId) {
    final proj = activeProject;
    final remaining =
        proj.inspirations.where((i) => i.id != inspirationId).toList();
    final reindexed = [
      for (int i = 0; i < remaining.length; i++)
        remaining[i].copyWith(sortOrder: i),
    ];
    updateActiveProject(proj.copyWith(inspirations: reindexed));
  }

  // ---------------------------------------------------------------------------
  // SCENES: CREATE, REORDER (DRAG & DROP), CONFIGURE DIMENSIONS, MEDIA, AUDIO
  // ---------------------------------------------------------------------------
  StoryScene addScene({String? aspectRatio}) {
    final proj = activeProject;
    final ep = activeEpisode;
    final ratio = aspectRatio ?? proj.defaultAspectRatio;
    final nextPos = ep.scenes.length;
    final prev = ep.scenes.isNotEmpty ? ep.scenes.last : null;

    final created = StoryScene(
      id: _uuid.v4(),
      episodeId: ep.id,
      projectId: proj.id,
      position: nextPos,
      title: 'Escena ${nextPos + 1}',
      aspectRatio: ratio,
      colSpan: ratio == '21:9' ? 2 : 1,
      locationId: prev?.locationId ??
          (proj.locations.isNotEmpty ? proj.locations.first.id : null),
      characterIds: _filterCharacterId != null
          ? [_filterCharacterId!]
          : (prev != null ? List<String>.from(prev.characterIds) : []),
      durationSec: 5.0,
    );

    final nextScenes = _renumberScenes([...ep.scenes, created]);
    updateActiveEpisode(ep.copyWith(scenes: nextScenes));
    return created;
  }

  void updateScene(StoryScene updated, {bool immediateSave = true}) {
    final ep = activeEpisode;
    final nextScenes =
        ep.scenes.map((s) => s.id == updated.id ? updated : s).toList();
    updateActiveEpisode(
      ep.copyWith(scenes: nextScenes),
      immediateSave: immediateSave,
    );
  }

  void duplicateScene(String sceneId) {
    final ep = activeEpisode;
    final idx = ep.scenes.indexWhere((s) => s.id == sceneId);
    if (idx < 0) return;
    final src = ep.scenes[idx];
    final copyId = _uuid.v4();
    final duplicated = StoryScene(
      id: copyId,
      episodeId: src.episodeId,
      projectId: src.projectId,
      position: idx + 1,
      title: '${src.title} (copia)',
      aspectRatio: src.aspectRatio,
      colSpan: src.colSpan,
      imageUrl: src.imageUrl,
      contextText: src.contextText,
      narrativeScript: src.narrativeScript,
      dialogueText: src.dialogueText,
      continuityNote: src.continuityNote,
      temporaryModifiers: src.temporaryModifiers,
      negativePrompt: src.negativePrompt,
      customAiPrompt: src.customAiPrompt,
      locationId: src.locationId,
      shotType: src.shotType,
      cameraMove: src.cameraMove,
      lens: src.lens,
      transition: src.transition,
      durationSec: src.durationSec,
      status: src.status,
      characterIds: List<String>.from(src.characterIds),
      propIds: List<String>.from(src.propIds),
      audioTracks: const [],
    );
    final list = List<StoryScene>.from(ep.scenes)..insert(idx + 1, duplicated);
    updateActiveEpisode(ep.copyWith(scenes: _renumberScenes(list)));
  }

  void deleteScene(String sceneId) {
    final ep = activeEpisode;
    final list = ep.scenes.where((s) => s.id != sceneId).toList();
    updateActiveEpisode(ep.copyWith(scenes: _renumberScenes(list)));
  }

  /// Drag & drop reorder by scene IDs (automatically renumbers #01, #02...)
  void reorderSceneByIds(String draggedId, String targetId) {
    if (draggedId == targetId) return;
    final ep = activeEpisode;
    final ordered = List<StoryScene>.from(ep.scenes)
      ..sort((a, b) => a.position.compareTo(b.position));
    final fromIdx = ordered.indexWhere((s) => s.id == draggedId);
    final toIdx = ordered.indexWhere((s) => s.id == targetId);
    if (fromIdx < 0 || toIdx < 0 || fromIdx == toIdx) return;

    final moved = ordered.removeAt(fromIdx);
    ordered.insert(toIdx, moved);
    updateActiveEpisode(ep.copyWith(scenes: _renumberScenes(ordered)));
  }

  void moveSceneByDelta(String sceneId, int delta) {
    final ep = activeEpisode;
    final ordered = List<StoryScene>.from(ep.scenes)
      ..sort((a, b) => a.position.compareTo(b.position));
    final idx = ordered.indexWhere((s) => s.id == sceneId);
    final dest = idx + delta;
    if (idx < 0 || dest < 0 || dest >= ordered.length) return;
    final moved = ordered.removeAt(idx);
    ordered.insert(dest, moved);
    updateActiveEpisode(ep.copyWith(scenes: _renumberScenes(ordered)));
  }

  Future<void> setSceneImageBytes(
    String sceneId,
    Uint8List bytes, {
    String extension = 'png',
    String contentType = 'image/png',
  }) async {
    final proj = activeProject;
    final ep = activeEpisode;
    final idx = ep.scenes.indexWhere((s) => s.id == sceneId);
    if (idx < 0) return;

    final path = 'projects/${proj.id}/scenes/${sceneId}_start.$extension';
    final url = await syncService.storeMedia(
      bytes: bytes,
      relativePath: path,
      contentType: contentType,
    );
    final current = ep.scenes[idx];
    final nextStatus = current.status == '1. Guión' ? '2. Keyframe' : current.status;
    updateScene(current.copyWith(imageUrl: url, status: nextStatus));
  }

  Future<void> setSceneEndFrameBytes(
    String sceneId,
    Uint8List bytes, {
    String extension = 'png',
    String contentType = 'image/png',
  }) async {
    final proj = activeProject;
    final ep = activeEpisode;
    final idx = ep.scenes.indexWhere((s) => s.id == sceneId);
    if (idx < 0) return;

    final path = 'projects/${proj.id}/scenes/${sceneId}_end.$extension';
    final url = await syncService.storeMedia(
      bytes: bytes,
      relativePath: path,
      contentType: contentType,
    );
    updateScene(ep.scenes[idx].copyWith(endFrameImageUrl: url));
  }

  ({String prompt, String sceneLabel, String geminiUrl})?
      _resolveScenePromptForRelay(String sceneId) {
    final proj = activeProject;
    final ep = activeEpisode;
    StoryScene? scene;
    for (final s in ep.scenes) {
      if (s.id == sceneId) {
        scene = s;
        break;
      }
    }
    if (scene == null) return null;
    final prev = getPreviousScene(scene);
    final prompt = AiPromptAssistant.buildMasterPrompt(
      project: proj,
      episode: ep,
      scene: scene,
      previousScene: prev,
      format: AiPromptFormat.geminiStyleApp,
    );
    final numStr = (scene.position + 1).toString().padLeft(2, '0');
    return (
      prompt: prompt,
      sceneLabel: 'Escena #$numStr · ${scene.title}',
      geminiUrl: proj.resolvedGeminiStyleUrl,
    );
  }

  /// Reads an image (bitmap or copied image file) directly from the OS clipboard
  /// and saves it to [sceneId] as Start Frame or End Frame.
  Future<bool> pasteClipboardImageToScene(
    String sceneId, {
    bool isEndFrame = false,
  }) async {
    final img = await ClipboardImageHelper.readImage();
    if (img == null || img.bytes.isEmpty) return false;
    if (isEndFrame) {
      await setSceneEndFrameBytes(
        sceneId,
        img.bytes,
        extension: img.extension,
        contentType: img.mimeType,
      );
    } else {
      await setSceneImageBytes(
        sceneId,
        img.bytes,
        extension: img.extension,
        contentType: img.mimeType,
      );
    }
    return true;
  }

  /// Starts the automated Copy/Paste Relay Queue for Gemini App (@Estilo) subscription ($0 API cost).
  /// When [startFromSceneId] is provided, queues from that scene onward.
  /// When [onlyMissing] is true (and [startFromSceneId] is null), queues only scenes without a custom keyframe;
  /// if all scenes already have one, falls back to all visible scenes in order.
  Future<int> startGeminiAppRelayQueue({
    bool onlyMissing = true,
    String? startFromSceneId,
    bool openGeminiWeb = true,
  }) async {
    final ordered = List<StoryScene>.from(visibleScenes)
      ..sort((a, b) => a.position.compareTo(b.position));
    if (ordered.isEmpty) return 0;

    List<StoryScene> queue;
    if (startFromSceneId != null) {
      final idx = ordered.indexWhere((s) => s.id == startFromSceneId);
      queue = idx >= 0 ? ordered.sublist(idx) : ordered;
    } else if (onlyMissing) {
      final missing = ordered
          .where((s) =>
              s.imageUrl == null ||
              s.imageUrl!.isEmpty ||
              s.imageUrl!.startsWith('preset:'))
          .toList();
      queue = missing.isNotEmpty ? missing : ordered;
    } else {
      queue = ordered;
    }

    await geminiRelay.startQueue(
      sceneIds: queue.map((s) => s.id).toList(),
      openGeminiWeb: openGeminiWeb,
    );
    return queue.length;
  }

  Future<void> setCharacterRefImageBytes(
    String charId,
    Uint8List bytes, {
    String extension = 'png',
    String contentType = 'image/png',
  }) async {
    final proj = activeProject;
    final ch = proj.findCharacter(charId);
    if (ch == null) return;
    final path = 'projects/${proj.id}/bible/char_$charId.$extension';
    final url = await syncService.storeMedia(
      bytes: bytes,
      relativePath: path,
      contentType: contentType,
    );
    updateCharacter(ch.copyWith(referenceImageUrl: url));
  }

  Future<void> setLocationRefImageBytes(
    String locId,
    Uint8List bytes, {
    String extension = 'png',
    String contentType = 'image/png',
  }) async {
    final proj = activeProject;
    final loc = proj.findLocation(locId);
    if (loc == null) return;
    final path = 'projects/${proj.id}/bible/loc_$locId.$extension';
    final url = await syncService.storeMedia(
      bytes: bytes,
      relativePath: path,
      contentType: contentType,
    );
    updateLocation(loc.copyWith(referenceImageUrl: url));
  }

  Future<void> setPropRefImageBytes(
    String propId,
    Uint8List bytes, {
    String extension = 'png',
    String contentType = 'image/png',
  }) async {
    final proj = activeProject;
    final pr = proj.findProp(propId);
    if (pr == null) return;
    final path = 'projects/${proj.id}/bible/prop_$propId.$extension';
    final url = await syncService.storeMedia(
      bytes: bytes,
      relativePath: path,
      contentType: contentType,
    );
    updateProp(pr.copyWith(referenceImageUrl: url));
  }

  Future<void> setProjectStyleRefImageBytes(
    Uint8List bytes, {
    String extension = 'png',
    String contentType = 'image/png',
  }) async {
    final proj = activeProject;
    final path = 'projects/${proj.id}/bible/style_ref.$extension';
    final url = await syncService.storeMedia(
      bytes: bytes,
      relativePath: path,
      contentType: contentType,
    );
    updateActiveProject(proj.copyWith(styleReferenceImageUrl: url));
  }

  void clearProjectStyleRefImage() {
    updateActiveProject(
      activeProject.copyWith(clearStyleReferenceImage: true),
    );
  }

  // ---------------------------------------------------------------------------
  // AUDIO RECORDING & UPLOAD
  // ---------------------------------------------------------------------------
  Future<bool> startVoiceRecording(String sceneId) async {
    final ok = await audioService.startRecording(sceneId);
    if (ok) {
      _recordingTickTimer?.cancel();
      _recordingTickTimer = Timer.periodic(
        const Duration(milliseconds: 250),
        (_) => notifyListeners(),
      );
      notifyListeners();
    }
    return ok;
  }

  Future<SceneAudioTrack?> stopVoiceRecordingAndAttach() async {
    final targetSceneId = audioService.recordingSceneId;
    _recordingTickTimer?.cancel();
    _recordingTickTimer = null;
    final result = await audioService.stopRecording();
    notifyListeners();
    if (targetSceneId == null || result == null) return null;

    return attachAudioBytesToScene(
      sceneId: targetSceneId,
      bytes: result.bytes,
      name: 'Nota de voz',
      trackType: 'voz',
      extension: result.extension,
      contentType: result.mimeType,
      durationSec: result.durationSec,
    );
  }

  Future<SceneAudioTrack?> attachAudioBytesToScene({
    required String sceneId,
    required Uint8List bytes,
    required String name,
    String trackType = 'sfx',
    String extension = 'mp3',
    String contentType = 'audio/mpeg',
    double durationSec = 0,
  }) async {
    final proj = activeProject;
    final ep = activeEpisode;
    final idx = ep.scenes.indexWhere((s) => s.id == sceneId);
    if (idx < 0) return null;

    final scene = ep.scenes[idx];
    final trackId = _uuid.v4();
    final storagePath = 'projects/${proj.id}/audio/$trackId.$extension';
    final url = await syncService.storeMedia(
      bytes: bytes,
      relativePath: storagePath,
      contentType: contentType,
    );

    final trackLabel = name == 'Nota de voz'
        ? 'Nota de voz ${scene.audioTracks.length + 1}'
        : name;

    final track = SceneAudioTrack(
      id: trackId,
      sceneId: scene.id,
      projectId: proj.id,
      name: trackLabel,
      trackType: trackType,
      durationSec: durationSec,
      storagePath: storagePath,
      audioUrl: url,
    );

    updateScene(scene.copyWith(audioTracks: [...scene.audioTracks, track]));
    return track;
  }

  void deleteAudioTrack(String sceneId, String trackId) {
    final ep = activeEpisode;
    final idx = ep.scenes.indexWhere((s) => s.id == sceneId);
    if (idx < 0) return;
    if (audioService.playingTrackId == trackId) {
      audioService.stopPlayback();
    }
    final scene = ep.scenes[idx];
    updateScene(
      scene.copyWith(
        audioTracks: scene.audioTracks.where((t) => t.id != trackId).toList(),
      ),
    );
  }

  Future<void> toggleAudioTrackPlayback(SceneAudioTrack track) async {
    await audioService.togglePlay(
      trackId: track.id,
      audioUrl: track.audioUrl,
      onStateChanged: notifyListeners,
    );
  }

  // ---------------------------------------------------------------------------
  // SCRIPT WORKSPACE: ACTS, ESCALETA (BEATS) & BRIDGE TO STORYBOARD
  // ---------------------------------------------------------------------------
  void applyActTemplate(int actCount, {bool replaceExisting = true}) {
    final proj = activeProject;
    final ep = activeEpisode;
    if (!replaceExisting && ep.acts.isNotEmpty) return;
    final generated = StoryAct.buildTemplate(
      episodeId: ep.id,
      projectId: proj.id,
      nextId: _uuid.v4,
      actCount: actCount,
      totalDurationSec: proj.targetEpisodeDurationSec,
    );
    updateActiveEpisode(ep.copyWith(acts: generated));
  }

  StoryAct addAct({String? title}) {
    final proj = activeProject;
    final ep = activeEpisode;
    final nextNum = ep.acts.length + 1;
    final created = StoryAct(
      id: _uuid.v4(),
      episodeId: ep.id,
      projectId: proj.id,
      actNumber: nextNum,
      title: (title != null && title.trim().isNotEmpty)
          ? title.trim()
          : 'Acto ${StoryConstants.romanNumeral(nextNum)}',
      dramaticFunction: 'Bloque dramático del episodio',
      targetDurationSec: 24.0,
      colorHex: StoryConstants
          .actPaletteHexes[(nextNum - 1) % StoryConstants.actPaletteHexes.length],
    );
    updateActiveEpisode(ep.copyWith(acts: [...ep.acts, created]));
    return created;
  }

  void updateAct(StoryAct updated, {bool immediateSave = true}) {
    final ep = activeEpisode;
    final nextActs =
        ep.acts.map((a) => a.id == updated.id ? updated : a).toList();
    updateActiveEpisode(
      ep.copyWith(acts: nextActs),
      immediateSave: immediateSave,
    );
  }

  void deleteAct(String actId) {
    final ep = activeEpisode;
    final remaining = ep.acts.where((a) => a.id != actId).toList();
    final renumbered = <StoryAct>[];
    for (int i = 0; i < remaining.length; i++) {
      renumbered.add(remaining[i].copyWith(actNumber: i + 1));
    }
    final nextScenes = ep.scenes
        .map((s) => s.actId == actId ? s.copyWith(clearAct: true, clearBeat: true) : s)
        .toList();
    if (_filterActId == actId) _filterActId = null;
    updateActiveEpisode(ep.copyWith(acts: renumbered, scenes: nextScenes));
  }

  StoryBeat addBeat(
    String actId, {
    String title = '',
    String actionSummary = '',
  }) {
    final proj = activeProject;
    final ep = activeEpisode;
    final act = ep.findAct(actId);
    if (act == null) {
      throw StateError('Acto no encontrado');
    }
    final nextPos = act.beats.length;
    final created = StoryBeat(
      id: _uuid.v4(),
      actId: act.id,
      episodeId: ep.id,
      projectId: proj.id,
      position: nextPos,
      title: title.trim().isEmpty ? 'Beat ${act.actNumber}.${nextPos + 1}' : title.trim(),
      actionSummary: actionSummary,
      estimatedDurationSec: 8.0,
      aiComplexity: act.aiComplexity,
      locationId: proj.locations.isNotEmpty ? proj.locations.first.id : null,
    );
    updateAct(act.copyWith(beats: [...act.beats, created]));
    return created;
  }

  void updateBeat(StoryBeat updated, {bool immediateSave = true}) {
    final ep = activeEpisode;
    final nextActs = ep.acts.map((act) {
      if (act.id != updated.actId) return act;
      final nextBeats =
          act.beats.map((b) => b.id == updated.id ? updated : b).toList();
      return act.copyWith(beats: nextBeats);
    }).toList();
    updateActiveEpisode(
      ep.copyWith(acts: nextActs),
      immediateSave: immediateSave,
    );
  }

  void deleteBeat(String actId, String beatId) {
    final ep = activeEpisode;
    final nextActs = ep.acts.map((act) {
      if (act.id != actId) return act;
      final remaining = act.beats.where((b) => b.id != beatId).toList();
      final renumbered = <StoryBeat>[];
      for (int i = 0; i < remaining.length; i++) {
        renumbered.add(remaining[i].copyWith(position: i));
      }
      return act.copyWith(beats: renumbered);
    }).toList();
    final nextScenes = ep.scenes
        .map((s) => s.beatId == beatId ? s.copyWith(clearBeat: true) : s)
        .toList();
    updateActiveEpisode(ep.copyWith(acts: nextActs, scenes: nextScenes));
  }

  void moveBeat({
    required String fromActId,
    required String beatId,
    required String toActId,
    int? toIndex,
  }) {
    final ep = activeEpisode;
    final fromAct = ep.findAct(fromActId);
    final toAct = ep.findAct(toActId);
    if (fromAct == null || toAct == null) return;

    final beatIdx = fromAct.beats.indexWhere((b) => b.id == beatId);
    if (beatIdx < 0) return;
    final moving = fromAct.beats[beatIdx];

    List<StoryBeat> renumberBeats(List<StoryBeat> list, String targetActId) {
      return [
        for (int i = 0; i < list.length; i++)
          list[i].copyWith(actId: targetActId, position: i),
      ];
    }

    final nextActs = ep.acts.map((act) {
      if (fromActId == toActId && act.id == fromActId) {
        final copy = List<StoryBeat>.from(act.beats);
        final item = copy.removeAt(beatIdx);
        final dest = (toIndex ?? copy.length).clamp(0, copy.length);
        copy.insert(dest, item);
        return act.copyWith(beats: renumberBeats(copy, act.id));
      }
      if (act.id == fromActId) {
        final copy = act.beats.where((b) => b.id != beatId).toList();
        return act.copyWith(beats: renumberBeats(copy, act.id));
      }
      if (act.id == toActId) {
        final copy = List<StoryBeat>.from(act.beats);
        final dest = (toIndex ?? copy.length).clamp(0, copy.length);
        copy.insert(dest, moving.copyWith(actId: toActId));
        return act.copyWith(beats: renumberBeats(copy, act.id));
      }
      return act;
    }).toList();

    final nextScenes = ep.scenes
        .map((s) => s.beatId == beatId ? s.copyWith(actId: toActId) : s)
        .toList();
    updateActiveEpisode(ep.copyWith(acts: nextActs, scenes: nextScenes));
  }

  /// Creates a Storyboard scene pre-populated and linked to a specific Act & Beat.
  StoryScene createSceneFromBeat(StoryAct act, StoryBeat beat) {
    final proj = activeProject;
    final ep = activeEpisode;
    final created = StoryScene(
      id: _uuid.v4(),
      episodeId: ep.id,
      projectId: proj.id,
      position: ep.scenes.length,
      title: beat.title.isNotEmpty ? beat.title : '${act.shortLabel} · Escena',
      aspectRatio: proj.defaultAspectRatio,
      colSpan: proj.defaultAspectRatio == '21:9' ? 2 : 1,
      contextText: beat.actionSummary.isNotEmpty
          ? beat.actionSummary
          : beat.narrativeProse,
      narrativeScript: beat.narrativeProse.isNotEmpty
          ? beat.narrativeProse
          : beat.actionSummary,
      dialogueText: beat.dialogueText,
      continuityNote: beat.twistOrEmotion.isNotEmpty
          ? 'Emoción/giro del beat: ${beat.twistOrEmotion}'
          : '',
      temporaryModifiers: beat.temporaryModifiers,
      durationSec: beat.estimatedDurationSec.clamp(2.0, 20.0),
      locationId: beat.locationId ??
          (proj.locations.isNotEmpty ? proj.locations.first.id : null),
      characterIds: List<String>.from(beat.characterIds),
      propIds: List<String>.from(beat.propIds),
      actId: act.id,
      beatId: beat.id,
    );
    updateActiveEpisode(
      ep.copyWith(scenes: _renumberScenes([...ep.scenes, created])),
    );
    return created;
  }

  /// Converts all beats that do not yet have any linked Storyboard scene.
  int generateMissingScenesFromBeats() {
    final proj = activeProject;
    final ep = activeEpisode;
    final linkedBeatIds = ep.scenes
        .map((s) => s.beatId)
        .whereType<String>()
        .toSet();
    final added = <StoryScene>[];
    final sortedActs = List<StoryAct>.from(ep.acts)
      ..sort((a, b) => a.actNumber.compareTo(b.actNumber));

    for (final act in sortedActs) {
      final sortedBeats = List<StoryBeat>.from(act.beats)
        ..sort((a, b) => a.position.compareTo(b.position));
      for (final beat in sortedBeats) {
        if (linkedBeatIds.contains(beat.id)) continue;
        added.add(
          StoryScene(
            id: _uuid.v4(),
            episodeId: ep.id,
            projectId: proj.id,
            position: ep.scenes.length + added.length,
            title: beat.title.isNotEmpty ? beat.title : '${act.shortLabel} · Escena',
            aspectRatio: proj.defaultAspectRatio,
            colSpan: proj.defaultAspectRatio == '21:9' ? 2 : 1,
            contextText: beat.actionSummary.isNotEmpty
                ? beat.actionSummary
                : beat.narrativeProse,
            narrativeScript: beat.narrativeProse.isNotEmpty
                ? beat.narrativeProse
                : beat.actionSummary,
            dialogueText: beat.dialogueText,
            continuityNote: beat.twistOrEmotion.isNotEmpty
                ? 'Emoción/giro del beat: ${beat.twistOrEmotion}'
                : '',
            temporaryModifiers: beat.temporaryModifiers,
            durationSec: beat.estimatedDurationSec.clamp(2.0, 20.0),
            locationId: beat.locationId ??
                (proj.locations.isNotEmpty ? proj.locations.first.id : null),
            characterIds: List<String>.from(beat.characterIds),
            propIds: List<String>.from(beat.propIds),
            actId: act.id,
            beatId: beat.id,
          ),
        );
      }
    }

    if (added.isNotEmpty) {
      updateActiveEpisode(
        ep.copyWith(scenes: _renumberScenes([...ep.scenes, ...added])),
      );
    }
    return added.length;
  }

  // ---------------------------------------------------------------------------
  // GEMINI API CONFIG & AGENT RESULT APPLICATORS
  // ---------------------------------------------------------------------------
  Future<void> updateGeminiConfig(GeminiConfig nextConfig) async {
    await geminiService.saveConfig(nextConfig);
    notifyListeners();
  }

  void applyAgentScreenplay({
    required List<StoryAct> generatedActs,
    String? continuitySummary,
    String? episodeTitle,
    String? episodeIdeaNotes,
    StoryAct? replacedSingleAct,
  }) {
    final ep = activeEpisode;
    List<StoryAct> finalActs;
    if (replacedSingleAct != null && generatedActs.isNotEmpty) {
      final replacement = generatedActs.first;
      finalActs = ep.acts
          .map((a) => a.id == replacedSingleAct.id ? replacement : a)
          .toList();
    } else {
      finalActs = generatedActs;
    }

    updateActiveEpisode(
      ep.copyWith(
        title: (episodeTitle != null && episodeTitle.trim().isNotEmpty)
            ? episodeTitle.trim()
            : ep.title,
        episodeIdeaNotes: episodeIdeaNotes ?? ep.episodeIdeaNotes,
        continuitySummary:
            (continuitySummary != null && continuitySummary.trim().isNotEmpty)
                ? continuitySummary.trim()
                : ep.continuitySummary,
        acts: finalActs,
      ),
    );
  }

  void applyAgentStoryboardScenes(
    List<StoryScene> generatedScenes, {
    bool replaceExisting = false,
    String? replaceActId,
  }) {
    final ep = activeEpisode;
    List<StoryScene> next;
    if (replaceExisting) {
      next = generatedScenes;
    } else if (replaceActId != null) {
      next = [
        ...ep.scenes.where((s) => s.actId != replaceActId),
        ...generatedScenes,
      ];
    } else {
      next = [...ep.scenes, ...generatedScenes];
    }
    updateActiveEpisode(ep.copyWith(scenes: _renumberScenes(next)));
  }

  Future<void> generateSceneKeyframeWithGemini(String sceneId) async {
    final proj = activeProject;
    final ep = activeEpisode;
    final scene = ep.scenes.firstWhere((s) => s.id == sceneId);
    final prev = getPreviousScene(scene);
    final imgRes = await agents.generateSceneKeyframe(
      project: proj,
      episode: ep,
      scene: scene,
      previousScene: prev,
    );
    await setSceneImageBytes(
      scene.id,
      imgRes.bytes,
      extension: imgRes.extension,
      contentType: imgRes.mimeType,
    );
  }

  void _handleAgentSessionsChanged(
    List<AiAgentSession> sessions,
    String? activeSessionId, {
    bool immediateSave = true,
  }) {
    if (_projects.isEmpty || _isLoading) return;
    final targetEpId = agents.currentEpisodeId;
    if (targetEpId.isEmpty) {
      final ep = activeEpisode;
      updateActiveEpisode(
        ep.copyWith(
          aiSessions: sessions,
          activeAiSessionId: activeSessionId,
          clearActiveAiSession: activeSessionId == null,
        ),
        immediateSave: immediateSave,
      );
      return;
    }

    for (final proj in _projects) {
      final epIdx = proj.episodes.indexWhere((e) => e.id == targetEpId);
      if (epIdx >= 0) {
        final targetEp = proj.episodes[epIdx];
        final updatedEp = targetEp.copyWith(
          aiSessions: sessions,
          activeAiSessionId: activeSessionId,
          clearActiveAiSession: activeSessionId == null,
        );
        final nextEps = proj.episodes
            .map((e) => e.id == updatedEp.id ? updatedEp : e)
            .toList();
        final updatedProj = proj.copyWith(episodes: nextEps);
        _replaceProject(updatedProj);
        _persistAndSync(updatedProj, immediateSave: immediateSave);
        return;
      }
    }
  }

  // ---------------------------------------------------------------------------
  // CLOUD SYNC ACTIONS
  // ---------------------------------------------------------------------------
  Future<void> updateSupabaseConfig(SupabaseConfig nextConfig) async {
    await syncService.saveConfig(nextConfig);
    if (syncService.isCloudConnected) {
      _syncState = SyncStatusState.idle;
      _syncMessage = 'Conectado a Supabase';
    } else {
      _syncState = SyncStatusState.localOnly;
      _syncMessage = 'Modo local en el dispositivo';
    }
    notifyListeners();
  }

  Future<String> pushAllProjectsToSupabase() async {
    if (!syncService.isCloudConnected) {
      throw Exception('Activa el modo Nube y configura tu proyecto Supabase primero.');
    }
    _syncState = SyncStatusState.syncing;
    _syncMessage = 'Subiendo proyectos a Supabase...';
    notifyListeners();
    try {
      for (final p in _projects) {
        await syncService.pushProjectToCloud(p);
      }
      _syncState = SyncStatusState.synced;
      _syncMessage = 'Sincronizado con Supabase';
      notifyListeners();
      return 'Se sincronizaron ${_projects.length} proyecto(s) con Supabase.';
    } catch (e) {
      _syncState = SyncStatusState.error;
      _syncMessage = 'Error al subir a Supabase';
      notifyListeners();
      rethrow;
    }
  }

  Future<String> pullProjectsFromSupabase() async {
    _syncState = SyncStatusState.syncing;
    _syncMessage = 'Descargando desde Supabase...';
    notifyListeners();
    try {
      final cloudProjects = await syncService.pullAllFromCloud();
      if (cloudProjects.isNotEmpty) {
        _projects = cloudProjects;
        _activeProjectId = _projects.first.id;
        _activeEpisodeId = _projects.first.episodes.isNotEmpty
            ? _projects.first.episodes.first.id
            : null;
        agents.loadForEpisode(activeEpisode);
        await syncService.saveLocalProjects(_projects);
      }
      _syncState = SyncStatusState.synced;
      _syncMessage = 'Sincronizado desde Supabase';
      notifyListeners();
      return cloudProjects.isEmpty
          ? 'Tu proyecto Supabase aún no tiene registros. Usa "Subir a Supabase" para enviar los datos locales.'
          : 'Se cargaron ${cloudProjects.length} proyecto(s) desde Supabase.';
    } catch (e) {
      _syncState = SyncStatusState.error;
      _syncMessage = 'Error al leer Supabase';
      notifyListeners();
      rethrow;
    }
  }

  // ---------------------------------------------------------------------------
  // INTERNAL HELPERS
  // ---------------------------------------------------------------------------
  List<StoryScene> _renumberScenes(List<StoryScene> scenes) {
    final res = <StoryScene>[];
    for (int i = 0; i < scenes.length; i++) {
      res.add(scenes[i].copyWith(position: i));
    }
    return res;
  }

  void _replaceProject(StoryboardProject updated) {
    _projects =
        _projects.map((p) => p.id == updated.id ? updated : p).toList();
  }

  void flushPendingLocalSave() {
    if (!_hasUnsavedLocalChanges) return;
    _localSaveTimer?.cancel();
    _localSaveTimer = null;
    _hasUnsavedLocalChanges = false;
    syncService.saveLocalProjects(_projects).then((_) {
      _lastSavedAt = DateTime.now();
      if (!_isDisposed) notifyListeners();
    });
  }

  void _persistAndSync(
    StoryboardProject changedProject, {
    bool immediateSave = true,
  }) {
    if (!syncService.isCloudConnected) {
      _syncState = SyncStatusState.localOnly;
      _syncMessage = immediateSave ? 'Guardado local' : 'Guardando...';
    } else {
      _syncState = SyncStatusState.syncing;
      _syncMessage = 'Sincronizando...';
    }

    if (immediateSave) {
      _localSaveTimer?.cancel();
      _localSaveTimer = null;
      _hasUnsavedLocalChanges = false;
      notifyListeners();
      syncService.saveLocalProjects(_projects).then((_) {
        _lastSavedAt = DateTime.now();
        if (!syncService.isCloudConnected) {
          _syncMessage = 'Guardado local';
        }
        if (!_isDisposed) notifyListeners();
      });
    } else {
      _hasUnsavedLocalChanges = true;
      notifyListeners();
      _localSaveTimer?.cancel();
      _localSaveTimer = Timer(const Duration(milliseconds: 650), () {
        _hasUnsavedLocalChanges = false;
        syncService.saveLocalProjects(_projects).then((_) {
          _lastSavedAt = DateTime.now();
          if (!syncService.isCloudConnected) {
            _syncMessage = 'Guardado local';
          }
          if (!_isDisposed) notifyListeners();
        });
      });
    }

    if (!syncService.isCloudConnected) return;

    _autoSyncTimer?.cancel();
    _autoSyncTimer = Timer(const Duration(milliseconds: 1200), () async {
      try {
        await syncService.pushProjectToCloud(changedProject);
        _syncState = SyncStatusState.synced;
        _syncMessage = 'Sincronizado con Supabase';
      } catch (_) {
        _syncState = SyncStatusState.error;
        _syncMessage = 'Guardado local (sin conexión nube)';
      }
      if (!_isDisposed) notifyListeners();
    });
  }

  // ---------------------------------------------------------------------------
  // BLENDER 3D ROBLOX RENDER ACTIONS (DESKTOP)
  // ---------------------------------------------------------------------------
  BlenderConfig get blenderConfig => blenderService.config;

  Future<BlenderExecResult> renderScenePreviewWithBlender(String sceneId) async {
    _flushActiveEditors();
    final ep = activeEpisode;
    final scene = ep.scenes.where((s) => s.id == sceneId).firstOrNull;
    if (scene == null) {
      return const BlenderExecResult(
        ok: false,
        exitCode: -1,
        stderrText: 'Escena no encontrada.',
      );
    }

    final res = await blenderService.renderScenePreview(
      project: activeProject,
      episode: ep,
      scene: scene,
    );

    if (res.ok && res.outputBytes != null && res.outputBytes!.isNotEmpty) {
      await setSceneImageBytes(
        scene.id,
        res.outputBytes!,
        extension: 'png',
        contentType: 'image/png',
      );
    }
    return res;
  }

  Future<int> renderAllMissingPreviewsWithBlender() async {
    _flushActiveEditors();
    final scenes = visibleScenes;
    int rendered = 0;
    for (final scene in scenes) {
      final hasRealImg = scene.imageUrl != null &&
          scene.imageUrl!.isNotEmpty &&
          !scene.imageUrl!.startsWith('preset:');
      if (hasRealImg) continue;
      final res = await renderScenePreviewWithBlender(scene.id);
      if (res.ok) {
        rendered++;
      } else {
        break;
      }
    }
    return rendered;
  }

  Future<BlenderExecResult> renderSceneVideoWithBlender(String sceneId) async {
    _flushActiveEditors();
    final ep = activeEpisode;
    final scene = ep.scenes.where((s) => s.id == sceneId).firstOrNull;
    if (scene == null) {
      return const BlenderExecResult(
        ok: false,
        exitCode: -1,
        stderrText: 'Escena no encontrada.',
      );
    }
    return blenderService.renderSceneVideo(
      project: activeProject,
      episode: ep,
      scene: scene,
    );
  }

  Future<BlenderExecResult> renderEpisodeVideoWithBlender() async {
    _flushActiveEditors();
    return blenderService.renderEpisodeVideo(
      project: activeProject,
      episode: activeEpisode,
    );
  }

  Future<BlenderExecResult> openSceneInBlenderGui(String sceneId) async {
    _flushActiveEditors();
    final ep = activeEpisode;
    final scene = ep.scenes.where((s) => s.id == sceneId).firstOrNull;
    if (scene == null) {
      return const BlenderExecResult(
        ok: false,
        exitCode: -1,
        stderrText: 'Escena no encontrada.',
      );
    }
    return blenderService.openSceneInBlender(
      project: activeProject,
      episode: ep,
      scene: scene,
    );
  }

  String exportEpisodeBlenderManifestJson() {
    _flushActiveEditors();
    return blenderService.buildEpisodeManifestJson(
      project: activeProject,
      episode: activeEpisode,
    );
  }

  @override
  void dispose() {
    _isDisposed = true;
    _localSaveTimer?.cancel();
    _autoSyncTimer?.cancel();
    _recordingTickTimer?.cancel();
    _editorFlushers.clear();
    blenderService.removeListener(_onBlenderChanged);
    blenderService.dispose();
    geminiRelay.dispose();
    agents.dispose();
    audioService.dispose();
    super.dispose();
  }
}
