import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:storyframe_studio/main.dart';
import 'package:storyframe_studio/models/agent_models.dart';
import 'package:storyframe_studio/models/storyboard_models.dart';
import 'package:storyframe_studio/services/ai_prompt_assistant.dart';
import 'package:storyframe_studio/services/blender_render_service.dart';
import 'package:storyframe_studio/services/clipboard_relay_service.dart';
import 'package:storyframe_studio/services/gemini_service.dart';
import 'package:storyframe_studio/services/seed_data.dart';
import 'package:storyframe_studio/state/studio_controller.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ClipboardImageHelper.readImageOverride = null;
    ClipboardImageHelper.writeTextOverride = null;
    ClipboardImageHelper.launchUrlOverride = null;
  });

  tearDown(() {
    ClipboardImageHelper.readImageOverride = null;
    ClipboardImageHelper.writeTextOverride = null;
    ClipboardImageHelper.launchUrlOverride = null;
  });

  test('AiPromptAssistant generates Image Keyframe, Video Motion, and AI Agent JSON prompts', () {
    final project = SeedData.createDemoProject();
    final episode = project.episodes.first;
    final scene1 = episode.scenes[0];
    final scene2 = episode.scenes[1];

    final report = AiPromptAssistant.evaluateContext(
      project: project,
      scene: scene2,
      previousScene: scene1,
    );
    expect(report.score, greaterThanOrEqualTo(85));

    // 1. Image Keyframe prompt
    final imagePrompt = AiPromptAssistant.buildMasterPrompt(
      project: project,
      episode: episode,
      scene: scene2,
      previousScene: scene1,
      format: AiPromptFormat.imageKeyframe,
    );
    expect(imagePrompt, contains('KEYFRAME INICIAL'));
    expect(imagePrompt, contains('@Elena_Ref'));
    expect(imagePrompt, contains('cicatriz fina en la ceja izquierda'));
    expect(imagePrompt, contains('Avenida Sector 4'));

    // 2. Video Motion prompt (I2V)
    final videoPrompt = AiPromptAssistant.buildMasterPrompt(
      project: project,
      episode: episode,
      scene: scene2,
      previousScene: scene1,
      format: AiPromptFormat.videoMotion,
    );
    expect(videoPrompt, contains('PROMPT DE VIDEO IA'));
    expect(videoPrompt, contains('[CONTINUIDAD OBLIGATORIA CON ESCENA ANTERIOR]'));
    expect(videoPrompt, contains('[GUARDRAILS ANTI-ALUCINACIÓN / ANTI-MORPHING]'));

    // 3. AI Agent JSON packet
    final agentJson = AiPromptAssistant.buildMasterPrompt(
      project: project,
      episode: episode,
      scene: scene2,
      previousScene: scene1,
      format: AiPromptFormat.aiAgentSpec,
    );
    final decoded = jsonDecode(agentJson) as Map<String, dynamic>;
    expect(decoded['schema'], equals('storyframe.ai_video_agent_packet.v2'));
    expect(decoded['project_bible']['title'], equals('El Último Mensajero'));
    expect(decoded['scene']['locked_characters'], isNotEmpty);
    expect(decoded['scene']['continuity_bridge_from_previous'], isNotEmpty);
  });

  test('StudioController reorders scenes and renumbers automatically', () async {
    final ctrl = StudioController();
    await ctrl.initialize();

    final ep = ctrl.activeEpisode;
    final firstId = ep.scenes[0].id;
    final secondId = ep.scenes[1].id;

    ctrl.reorderSceneByIds(firstId, secondId);
    final updatedScenes = ctrl.activeEpisode.scenes;

    expect(updatedScenes[0].id, equals(secondId));
    expect(updatedScenes[0].position, equals(0));
    expect(updatedScenes[1].id, equals(firstId));
    expect(updatedScenes[1].position, equals(1));

    ctrl.dispose();
  });

  testWidgets('StoryFrameApp renders AI-First storyboard studio UI', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const StoryFrameApp());
    await tester.pumpAndSettle();

    expect(find.text('El Último Mensajero'), findsWidgets);
    expect(find.text('Nueva Escena'), findsOneWidget);
    expect(find.text('#01'), findsOneWidget);
    expect(find.text('Keyframe'), findsWidgets);

    // Minimize left project sidebar toward the left and expand it back
    expect(find.byKey(const Key('btn_collapse_left_sidebar')), findsOneWidget);
    await tester.tap(find.byKey(const Key('btn_collapse_left_sidebar')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('btn_expand_left_sidebar')), findsOneWidget);
    await tester.tap(find.byKey(const Key('btn_expand_left_sidebar')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('btn_collapse_left_sidebar')), findsOneWidget);

    // Switch to new Lámina (Hoja) workspace and verify caption toggle button
    await tester.tap(find.text('Lámina (Hoja)'));
    await tester.pumpAndSettle();

    expect(find.text('Ocultar textos'), findsOneWidget);
    expect(find.textContaining('1. Plano general panorámico'), findsOneWidget);

    await tester.tap(find.byKey(const Key('btn_toggle_sheet_captions')));
    await tester.pumpAndSettle();

    expect(find.text('Ver textos'), findsOneWidget);
    expect(find.textContaining('1. Plano general panorámico'), findsNothing);

    // Switch to Biblia del Proyecto and verify Turnaround Sheet uploader in Nuevo Personaje dialog
    final bibleTab = find.text('Biblia del Proyecto');
    await tester.ensureVisible(bibleTab);
    await tester.pumpAndSettle();
    await tester.tap(bibleTab);
    await tester.pumpAndSettle();

    final newCharBtn = find.text('Nuevo Personaje');
    await tester.ensureVisible(newCharBtn);
    await tester.pumpAndSettle();
    await tester.tap(newCharBtn);
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Hoja de Personaje / Turnaround Sheet'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('btn_pick_turnaround_sheet')), findsOneWidget);
    expect(find.byKey(const Key('input_char_mutable_traits')), findsOneWidget);

    // Close Nuevo Personaje dialog
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();

    // Add a required Verbal Identity catchphrase in Biblia del Proyecto
    final addCpBtn = find.byKey(const Key('btn_add_catchphrase'));
    await tester.ensureVisible(addCpBtn);
    await tester.pumpAndSettle();
    await tester.tap(addCpBtn);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('input_catchphrase_phrase')),
      'En este pueblo, [regla absurda]...',
    );
    await tester.tap(find.byKey(const Key('btn_save_catchphrase')));
    await tester.pumpAndSettle();
    expect(find.text('«En este pueblo, [regla absurda]...»'), findsOneWidget);

    // Switch to Guión (5 Actos) separate tab and create 5-Act episodic structure
    final scriptTab = find.text('Guión (5 Actos)');
    await tester.ensureVisible(scriptTab);
    await tester.pumpAndSettle();
    await tester.tap(scriptTab);
    await tester.pumpAndSettle();

    // Verify Verbal Identity compliance pill appears in Guión toolbar
    expect(find.byKey(const Key('chip_catchphrases_status')), findsOneWidget);
    expect(find.text('Muletillas: 0/1'), findsOneWidget);

    expect(find.byKey(const Key('btn_apply_5_acts')), findsOneWidget);
    await tester.tap(find.byKey(const Key('btn_apply_5_acts')));
    await tester.pumpAndSettle();

    expect(find.text('Acto I'), findsOneWidget);
    expect(find.text('Acto V'), findsOneWidget);

    // Switch to Guión Literario and toggle Modo Lectura
    await tester.tap(find.text('Guión Literario'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('btn_toggle_script_reading_mode')), findsOneWidget);

    // Switch to Agentes IA (Gemini) tab and open Gemini API config dialog
    final agentsTab = find.text('Agentes IA');
    await tester.ensureVisible(agentsTab);
    await tester.pumpAndSettle();
    await tester.tap(agentsTab);
    await tester.pumpAndSettle();

    expect(find.textContaining('Sala de Control — 5 Agentes Gemini'), findsOneWidget);
    expect(find.byKey(const Key('btn_new_ai_session')), findsOneWidget);

    // Create two AI sessions and verify dropdown switcher appears without overflow
    await tester.tap(find.byKey(const Key('btn_new_ai_session')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('dropdown_ai_sessions')), findsOneWidget);
    expect(find.byKey(const Key('btn_rename_ai_session')), findsOneWidget);
    expect(find.byKey(const Key('btn_delete_ai_session')), findsOneWidget);

    await tester.tap(find.byKey(const Key('btn_new_ai_session')));
    await tester.pumpAndSettle();
    expect(find.text('Sesión #2 · 0 ideas · 0 tk'), findsOneWidget);

    expect(find.byKey(const Key('btn_open_gemini_config')), findsOneWidget);
    await tester.tap(find.byKey(const Key('btn_open_gemini_config')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('input_gemini_api_key')), findsOneWidget);
    expect(find.byKey(const Key('btn_add_gemini_paid_nano')), findsOneWidget);
    await tester.tap(find.byKey(const Key('btn_add_gemini_paid_nano')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('tab_ai_agent_routes')), findsOneWidget);
    await tester.tap(find.byKey(const Key('tab_ai_agent_routes')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('dropdown_route_profile_keyframeArtist')), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();

    // Verify Prompts IA is accessible as its own separate tab with Gemini @Estilo + Auto Copy/Paste Relay controls
    ClipboardImageHelper.readImageOverride = () async => null;
    ClipboardImageHelper.writeTextOverride = (_) async {};
    ClipboardImageHelper.launchUrlOverride = (_) async => true;

    final promptsTab = find.text('Prompts IA');
    await tester.ensureVisible(promptsTab);
    await tester.pumpAndSettle();
    await tester.tap(promptsTab);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('chip_format_gemini_style')), findsOneWidget);
    expect(find.byKey(const Key('btn_copy_open_gemini_app_0')), findsOneWidget);
    expect(find.byKey(const Key('btn_paste_clipboard_scene_0')), findsOneWidget);
    expect(find.byKey(const Key('btn_start_gemini_relay_queue')), findsOneWidget);

    await tester.tap(find.byKey(const Key('btn_start_gemini_relay_queue')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('banner_gemini_relay_status')), findsOneWidget);
    expect(find.byKey(const Key('btn_relay_paste_now')), findsOneWidget);
    await tester.tap(find.byKey(const Key('btn_relay_stop')));
    await tester.pumpAndSettle();
  });

  test('AiAgentSession persists proposals, seed prompt, and multiple sessions across restarts', () async {
    final ctrl1 = StudioController();
    await ctrl1.initialize();

    final s1 = ctrl1.agents.createNewSession(title: 'Lluvia Portal Ep01');
    ctrl1.agents.updateSeedPrompt('Voly despierta sin memoria en Pueblo Gravedad', immediateSave: true);
    ctrl1.agents.setManualIdea(
      'El Pueblo Donde Nadie Puede Subir',
      'Todos flotan hacia arriba menos Voly, que solo planea hacia abajo.',
    );

    final s2 = ctrl1.agents.createNewSession(title: 'Alternativa Comedia');
    ctrl1.agents.setManualIdea(
      'El Alcalde Sin Sombra',
      'En este pueblo todos tienen sombra parlante excepto Voly.',
    );

    // Switch back to Session 1 and force flush to SharedPreferences
    ctrl1.agents.selectSession(s1.id);
    await ctrl1.saveNow();
    ctrl1.dispose();

    // Simulate closing and reopening the desktop app
    final ctrl2 = StudioController();
    await ctrl2.initialize();

    expect(ctrl2.agents.sessions.length, equals(2));
    expect(ctrl2.agents.activeSessionId, equals(s1.id));
    expect(ctrl2.agents.activeSession?.title, equals('Lluvia Portal Ep01'));
    expect(ctrl2.agents.seedPrompt, contains('Pueblo Gravedad'));
    expect(ctrl2.agents.ideas.length, equals(1));
    expect(ctrl2.agents.ideas.first.title, equals('El Pueblo Donde Nadie Puede Subir'));

    // Switching to Session 2 restores its distinct proposals
    ctrl2.agents.selectSession(s2.id);
    expect(ctrl2.agents.activeSession?.title, equals('Alternativa Comedia'));
    expect(ctrl2.agents.ideas.first.title, equals('El Alcalde Sin Sombra'));

    ctrl2.dispose();
  });

  test('StoryCatchphrase matches exact phrases and bracketed narrative formulas', () {
    const formula = StoryCatchphrase(
      id: 'cp-1',
      projectId: 'p-1',
      phrase: 'En este pueblo, [regla absurda]… menos yo',
      category: 'Apertura / Gancho',
      usageNote: 'Tono seco',
      isRequiredPerEpisode: true,
    );
    expect(
      formula.matchesText('En este pueblo nadie puede parpadear, menos yo.'),
      isTrue,
    );
    expect(
      formula.matchesText('Hoy vamos al parque a caminar.'),
      isFalse,
    );

    final base = SeedData.createDemoProject();
    final withCp = base.copyWith(catchphrases: [formula]);
    final compact = GeminiService.buildCompactBible(withCp);
    expect(compact, contains('IDENTIDAD VERBAL'));
    expect(compact, contains('OBLIGATORIA'));
    expect(compact, contains('En este pueblo'));
  });

  test('Character Base State + Temporary Plot Modifiers flow from Bible & Beats to Scenes and AI Prompts', () async {
    final ctrl = StudioController();
    await ctrl.initialize();

    final baseChar = ctrl.activeProject.characters.first.copyWith(
      mutableTraitsHint:
          'Puede envejecer, ensuciarse o usar disfraces temporales según el pueblo y volver a su estado base.',
    );
    ctrl.updateCharacter(baseChar);

    final compactBible = GeminiService.buildCompactBible(ctrl.activeProject);
    expect(compactBible, contains('ESTADO BASE CANÓNICO'));
    expect(compactBible, contains('Adaptabilidad por trama: Puede envejecer'));

    ctrl.applyActTemplate(5);
    final act1 = ctrl.activeEpisode.acts.first;
    final beat = ctrl.addBeat(act1.id, title: 'Caída al charco del tiempo');
    final updatedBeat = beat.copyWith(
      characterIds: [baseChar.id],
      temporaryModifiers: 'Envejecido 60 años y cubierto de lodo',
    );
    ctrl.updateBeat(updatedBeat);

    final createdScene = ctrl.createSceneFromBeat(
      ctrl.activeEpisode.acts.first,
      updatedBeat,
    );
    expect(
      createdScene.temporaryModifiers,
      equals('Envejecido 60 años y cubierto de lodo'),
    );

    final keyframePrompt = AiPromptAssistant.buildMasterPrompt(
      project: ctrl.activeProject,
      episode: ctrl.activeEpisode,
      scene: createdScene,
      format: AiPromptFormat.imageKeyframe,
    );
    expect(keyframePrompt, contains('ESTADO BASE CANÓNICO'));
    expect(
      keyframePrompt,
      contains('[MODIFICADORES TEMPORALES DE TRAMA EN ESTA ESCENA'),
    );
    expect(keyframePrompt, contains('Envejecido 60 años y cubierto de lodo'));

    final agentJson = AiPromptAssistant.buildMasterPrompt(
      project: ctrl.activeProject,
      episode: ctrl.activeEpisode,
      scene: createdScene,
      format: AiPromptFormat.aiAgentSpec,
    );
    final decoded = jsonDecode(agentJson) as Map<String, dynamic>;
    expect(
      decoded['scene']['temporary_character_modifiers'],
      equals('Envejecido 60 años y cubierto de lodo'),
    );
    expect(
      (decoded['scene']['locked_characters'] as List).first['plot_adaptability_hint'],
      contains('Puede envejecer'),
    );

    ctrl.dispose();
  });

  test('Gemini App Custom Style (@handle) & Style Reference Image serialize and build clean Nano Banana 3 prompts', () async {
    final ctrl1 = StudioController();
    await ctrl1.initialize();

    ctrl1.updateActiveProject(
      ctrl1.activeProject.copyWith(
        geminiStyleHandle: 'bloques_mate_soyvoly',
        geminiStyleUrl: 'https://gemini.google.com/library/styles',
        styleReferenceImageUrl: 'https://example.com/style_ref.png',
      ),
    );
    expect(ctrl1.activeProject.normalizedGeminiStyleHandle, equals('@bloques_mate_soyvoly'));
    expect(ctrl1.activeProject.resolvedGeminiStyleUrl, equals('https://gemini.google.com/library/styles'));

    final scene = ctrl1.activeEpisode.scenes.first.copyWith(
      temporaryModifiers: 'Voly con la ropa manchada de lodo',
    );
    final prompt = AiPromptAssistant.buildMasterPrompt(
      project: ctrl1.activeProject,
      episode: ctrl1.activeEpisode,
      scene: scene,
      format: AiPromptFormat.geminiStyleApp,
    );
    expect(prompt.startsWith('@bloques_mate_soyvoly '), isTrue);
    expect(prompt, contains('MODIFICADORES TEMPORALES EN ESTA ESCENA'));
    expect(prompt, contains('Voly con la ropa manchada de lodo'));

    await ctrl1.saveNow();
    ctrl1.dispose();

    // Verify persistence across app restart
    final ctrl2 = StudioController();
    await ctrl2.initialize();
    expect(ctrl2.activeProject.normalizedGeminiStyleHandle, equals('@bloques_mate_soyvoly'));
    expect(ctrl2.activeProject.styleReferenceImageUrl, equals('https://example.com/style_ref.png'));
    ctrl2.dispose();
  });

  test('Multi-API profiles auto-migrate legacy Gemini key and persist per-agent routing', () async {
    // 1. Legacy single Gemini key auto-migration
    SharedPreferences.setMockInitialValues({
      'storyframe_gemini_api_key': 'AIzaSyLegacyTestKey1234567890',
    });
    final legacyService = GeminiService();
    final migrated = await legacyService.loadConfig();
    expect(migrated.profiles.length, equals(1));
    expect(migrated.profiles.first.id, equals('gemini_primary'));
    expect(migrated.profiles.first.apiKey, equals('AIzaSyLegacyTestKey1234567890'));
    for (final stage in AgentStageId.values) {
      final resolved = migrated.resolveStage(stage);
      expect(resolved.profile?.id, equals('gemini_primary'));
      expect(resolved.profile?.apiKey, equals('AIzaSyLegacyTestKey1234567890'));
    }

    // 2. Save 3 distinct API profiles + per-agent routing
    const freeProfile = AiApiProfile(
      id: 'prof_gemini_free',
      name: 'Gemini Gratis',
      provider: AiProviderType.gemini,
      apiKey: 'AIzaSyFreeKey0000000000000001',
      discoveredModels: ['gemini-3.5-flash-lite', 'gemini-3.8-flash'],
    );
    const paidNanoProfile = AiApiProfile(
      id: 'prof_gemini_paid_nano',
      name: 'Gemini Paga (Nano Banana)',
      provider: AiProviderType.gemini,
      apiKey: 'AIzaSyPaidKey9999999999999999',
      discoveredModels: ['gemini-nano-banana-3', 'gemini-3.1-flash-lite-image'],
    );
    const openRouterProfile = AiApiProfile(
      id: 'prof_openrouter',
      name: 'OpenRouter',
      provider: AiProviderType.openAiCompatible,
      apiKey: 'sk-or-v1-testkey1234567890',
      baseUrl: 'https://openrouter.ai/api/v1',
      discoveredModels: ['openai/gpt-5-mini', 'anthropic/claude-sonnet-4-5'],
    );

    final multiConfig = GeminiConfig(
      apiKey: freeProfile.apiKey,
      profiles: const [freeProfile, paidNanoProfile, openRouterProfile],
      stageAssignments: const {
        AgentStageId.ideator: AgentModelAssignment(
          profileId: 'prof_gemini_free',
          model: 'gemini-3.5-flash-lite',
        ),
        AgentStageId.critic: AgentModelAssignment(
          profileId: 'prof_gemini_free',
          model: 'gemini-3.5-flash-lite',
        ),
        AgentStageId.screenwriter: AgentModelAssignment(
          profileId: 'prof_openrouter',
          model: 'anthropic/claude-sonnet-4-5',
        ),
        AgentStageId.storyboardDirector: AgentModelAssignment(
          profileId: 'prof_openrouter',
          model: 'openai/gpt-5-mini',
        ),
        AgentStageId.keyframeArtist: AgentModelAssignment(
          profileId: 'prof_gemini_paid_nano',
          model: 'gemini-nano-banana-3',
        ),
      },
      pauseBetweenSteps: true,
      tokenBudgetLimit: 150000,
    );

    await legacyService.saveConfig(multiConfig);

    // 3. Reload from SharedPreferences in a fresh GeminiService instance
    final reloadedService = GeminiService();
    final reloaded = await reloadedService.loadConfig();

    expect(reloaded.profiles.length, equals(3));
    expect(reloaded.configuredProfiles.length, equals(3));
    expect(reloaded.tokenBudgetLimit, equals(150000));

    final r1 = reloaded.resolveStage(AgentStageId.ideator);
    expect(r1.profile?.id, equals('prof_gemini_free'));
    expect(r1.model, equals('gemini-3.5-flash-lite'));

    final r3 = reloaded.resolveStage(AgentStageId.screenwriter);
    expect(r3.profile?.id, equals('prof_openrouter'));
    expect(r3.profile?.provider, equals(AiProviderType.openAiCompatible));
    expect(r3.profile?.effectiveBaseUrl, equals('https://openrouter.ai/api/v1'));
    expect(r3.model, equals('anthropic/claude-sonnet-4-5'));

    final r4 = reloaded.resolveStage(AgentStageId.storyboardDirector);
    expect(r4.profile?.id, equals('prof_openrouter'));
    expect(r4.model, equals('openai/gpt-5-mini'));

    final r5 = reloaded.resolveStage(AgentStageId.keyframeArtist);
    expect(r5.profile?.id, equals('prof_gemini_paid_nano'));
    expect(r5.profile?.apiKey, equals('AIzaSyPaidKey9999999999999999'));
    expect(r5.model, equals('gemini-nano-banana-3'));
    expect(
      reloaded.stageRouteSummary(AgentStageId.keyframeArtist),
      equals('Gemini Paga (Nano Banana) · gemini-nano-banana-3'),
    );
  });

  test('GeminiRelayController auto-captures clipboard images, prevents duplicates, and auto-copies next prompt', () async {
    final ctrl = StudioController();
    await ctrl.initialize();
    ctrl.updateActiveProject(
      ctrl.activeProject.copyWith(geminiStyleHandle: '@bloques_mate_soyvoly'),
    );

    final scenes = List<StoryScene>.from(ctrl.visibleScenes)
      ..sort((a, b) => a.position.compareTo(b.position));
    final firstTwo = scenes.take(2).toList();
    expect(firstTwo.length, equals(2));

    // Pre-existing stale image already in clipboard before starting queue
    final staleBytes = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 1, 1, 1]);
    final img1Bytes = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 10, 20, 30, 40]);
    final img2Bytes = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 50, 60, 70, 80]);

    ClipboardImageData? fakeClipboardImage = ClipboardImageData(
      bytes: staleBytes,
      extension: 'png',
      mimeType: 'image/png',
      fingerprint: ClipboardImageHelper.computeFingerprint(staleBytes),
    );
    final copiedPrompts = <String>[];
    final openedUrls = <Uri>[];

    ClipboardImageHelper.readImageOverride = () async => fakeClipboardImage;
    ClipboardImageHelper.writeTextOverride = (t) async => copiedPrompts.add(t);
    ClipboardImageHelper.launchUrlOverride = (u) async {
      openedUrls.add(u);
      return true;
    };

    await ctrl.geminiRelay.startQueue(
      sceneIds: firstTwo.map((s) => s.id).toList(),
      openGeminiWeb: true,
    );

    expect(ctrl.geminiRelay.isActive, isTrue);
    expect(openedUrls.length, equals(1));
    expect(copiedPrompts.length, equals(1));
    expect(copiedPrompts.first.startsWith('@bloques_mate_soyvoly '), isTrue);

    // Polling with stale clipboard image must NOT capture anything
    expect(await ctrl.geminiRelay.checkClipboardNow(), isFalse);
    expect(ctrl.geminiRelay.completedCount, equals(0));

    // User right-clicks -> "Copy image" on Gemini result #1
    fakeClipboardImage = ClipboardImageData(
      bytes: img1Bytes,
      extension: 'png',
      mimeType: 'image/png',
      fingerprint: ClipboardImageHelper.computeFingerprint(img1Bytes),
    );
    expect(await ctrl.geminiRelay.checkClipboardNow(), isTrue);
    expect(ctrl.geminiRelay.completedCount, equals(1));
    expect(ctrl.geminiRelay.currentSceneId, equals(firstTwo[1].id));
    // Scene #2 prompt must have been copied automatically
    expect(copiedPrompts.length, equals(2));
    expect(copiedPrompts[1], isNot(equals(copiedPrompts[0])));
    final updatedScene1 = ctrl.activeEpisode.scenes.firstWhere((s) => s.id == firstTwo[0].id);
    expect(updatedScene1.imageUrl, startsWith('data:image/png;base64,'));

    // Re-polling while same image #1 is still in clipboard must NOT double-capture into Scene #2
    expect(await ctrl.geminiRelay.checkClipboardNow(), isFalse);
    expect(ctrl.geminiRelay.completedCount, equals(1));

    // User right-clicks -> "Copy image" on Gemini result #2
    fakeClipboardImage = ClipboardImageData(
      bytes: img2Bytes,
      extension: 'jpg',
      mimeType: 'image/jpeg',
      fingerprint: ClipboardImageHelper.computeFingerprint(img2Bytes),
    );
    expect(await ctrl.geminiRelay.checkClipboardNow(), isTrue);
    expect(ctrl.geminiRelay.completedCount, equals(2));
    expect(ctrl.geminiRelay.isActive, isFalse);
    final updatedScene2 = ctrl.activeEpisode.scenes.firstWhere((s) => s.id == firstTwo[1].id);
    expect(updatedScene2.imageUrl, startsWith('data:image/jpeg;base64,'));

    ctrl.dispose();
  });

  test('Blender 3D Roblox config persists locally and generates valid JSON job spec', () {
    final base = SeedData.createDemoProject();
    final char0 = base.characters.first.copyWith(
      blender3dConfig: const {
        'skin_hex': '#F4C997',
        'shirt_hex': '#2563EB',
        'accessory': 'beanie',
      },
    );
    final loc0 = base.locations.first.copyWith(
      blender3dConfig: const {'environment_preset': 'ice_city'},
    );
    final scene0 = base.episodes.first.scenes.first.copyWith(
      blender3dConfig: const {'action': 'talk', 'expression': 'surprised'},
    );

    final updated = base.copyWith(
      characters: [char0, ...base.characters.skip(1)],
      locations: [loc0, ...base.locations.skip(1)],
      episodes: [
        base.episodes.first.copyWith(
          scenes: [scene0, ...base.episodes.first.scenes.skip(1)],
        ),
        ...base.episodes.skip(1),
      ],
    );

    // Local roundtrip preserves blender3dConfig
    final restored = StoryboardProject.fromMap(updated.toLocalMap());
    expect(restored.characters.first.blender3dConfig['accessory'], equals('beanie'));
    expect(restored.locations.first.blender3dConfig['environment_preset'], equals('ice_city'));
    expect(restored.episodes.first.scenes.first.blender3dConfig['action'], equals('talk'));

    // Supabase rows remain backward-compatible (no unknown columns)
    expect(char0.toMap().containsKey('blender_3d_config'), isFalse);
    expect(loc0.toMap().containsKey('blender_3d_config'), isFalse);
    expect(scene0.toSupabaseRow().containsKey('blender_3d_config'), isFalse);

    // AiPromptFormat.blender3dSpec builds valid JSON
    final specStr = AiPromptAssistant.buildMasterPrompt(
      project: restored,
      episode: restored.episodes.first,
      scene: restored.episodes.first.scenes.first,
      format: AiPromptFormat.blender3dSpec,
    );
    final decoded = jsonDecode(specStr) as Map<String, dynamic>;
    expect(decoded['schema'], equals('storyframe.blender_roblox_job.v1'));
    expect(decoded['scene']['locked_location']['environment_preset'], equals('ice_city'));
    expect(decoded['scene']['roblox_3d']['action'], equals('talk'));
  });

  test('ViralFormulas and StoryInspirations persist locally and inject into AI Agents Compact Bible', () async {
    final ctrl = StudioController();
    await ctrl.initialize();

    final formulaPresets = ViralFormula.builtInPresets(
      projectId: ctrl.activeProject.id,
      nextId: () => 'preset-f',
    );
    final inspPresets = StoryInspiration.builtInPresets(
      projectId: ctrl.activeProject.id,
      nextId: () => 'preset-i',
    );

    final f3Parts = ctrl.addViralFormulaFromPreset(formulaPresets.first);
    final sharkboy = ctrl.addInspirationFromPreset(inspPresets.first);

    // Compact Bible for AI Agents includes both active formula & inspiration
    final compact = GeminiService.buildCompactBible(ctrl.activeProject);
    expect(compact, contains('FÓRMULAS VIRALES ACTIVAS'));
    expect(compact, contains('Un Mundo'));
    expect(compact, contains('Una Norma'));
    expect(compact, contains('Un Peligro'));
    expect(compact, contains('INSPIRACIONES Y REFERENTES'));
    expect(compact, contains('Sharkboy y Lavagirl'));

    // Roundtrip local persistence
    final restored = StoryboardProject.fromMap(ctrl.activeProject.toLocalMap());
    expect(restored.viralFormulas.length, equals(1));
    expect(restored.viralFormulas.first.parts.length, equals(3));
    expect(restored.inspirations.length, equals(1));
    expect(restored.inspirations.first.title, contains('Sharkboy y Lavagirl'));

    // Supabase row remains backward-compatible
    expect(ctrl.activeProject.toSupabaseRow().containsKey('viral_formulas'), isFalse);
    expect(ctrl.activeProject.toSupabaseRow().containsKey('inspirations'), isFalse);

    // Pausing removes them from Compact Bible
    ctrl.toggleViralFormulaActive(f3Parts.id);
    ctrl.toggleInspirationActive(sharkboy.id);
    final compactPaused = GeminiService.buildCompactBible(ctrl.activeProject);
    expect(compactPaused, isNot(contains('FÓRMULAS VIRALES ACTIVAS')));
    expect(compactPaused, isNot(contains('INSPIRACIONES Y REFERENTES')));

    ctrl.dispose();
  });

  test('GeminiService.buildGeminiTextFallbacks filters non-text models and prioritizes healthy fallbacks', () {
    const profile = AiApiProfile(
      id: 'p1',
      name: 'Gemini Principal',
      provider: AiProviderType.gemini,
      apiKey: 'AIzaSyTestFallbackKey123456',
      discoveredModels: [
        'gemini-2.5-flash-image',
        'gemini-nano-banana-3',
        'gemini-2.5-flash',
        'gemini-3.5-flash-lite',
        'gemini-embedding-001',
        'gemini-2.5-pro',
        'veo-3.0-generate',
      ],
    );

    final fallbacks = GeminiService.buildGeminiTextFallbacks(
      profile,
      'models/gemini-3.8-flash',
    );
    expect(fallbacks.first, equals('gemini-3.8-flash'));
    expect(fallbacks, contains('gemini-3.5-flash-lite'));
    expect(fallbacks, contains('gemini-2.5-flash'));
    expect(fallbacks, isNot(contains('gemini-2.5-flash-image')));
    expect(fallbacks, isNot(contains('gemini-nano-banana-3')));
    expect(fallbacks, isNot(contains('gemini-embedding-001')));
    expect(fallbacks, isNot(contains('veo-3.0-generate')));
    expect(fallbacks.length, lessThanOrEqualTo(5));
  });

  test('BlenderRenderProgress parses live Blender progress markers, calculates percent and ETA', () {
    var prog = const BlenderRenderProgress(
      active: true,
      mode: 'episode',
      jobTitle: 'Ep. 1',
      totalScenes: 10,
      activeElapsedSeconds: 60,
    );

    prog = prog.applyOutputLine(
      'STORYFRAME_PROGRESS|phase=scene_start|scene=5|total_scenes=10|total_frames=100|title=La Ley',
    );
    expect(prog.phase, equals('scene'));
    expect(prog.currentScene, equals(5));
    expect(prog.sceneTitle, equals('La Ley'));

    prog = prog.applyOutputLine(
      'STORYFRAME_PROGRESS|phase=frame|scene=5|total_scenes=10|frame=50|total_frames=100',
    );
    // 4.5 / 10 scenes * 92% = ~41%
    expect(prog.percent, inInclusiveRange(40, 43));
    expect(prog.etaSeconds, isNotNull);
    expect(prog.etaSeconds!, greaterThan(60));
    expect(prog.stageLabel, contains('Escena 5/10'));
    expect(prog.stageLabel, contains('Frame 50/100'));

    prog = prog.applyOutputLine(
      'STORYFRAME_PROGRESS|phase=assembling|scene=10|total_scenes=10|total_frames=1000',
    );
    prog = prog.applyOutputLine(
      'STORYFRAME_PROGRESS|phase=assembling_frame|scene=10|total_scenes=10|frame=500|total_frames=1000',
    );
    expect(prog.phase, equals('assembling'));
    expect(prog.percent, equals(96));
    expect(BlenderRenderProgress.formatClock(125), equals('02:05'));
    expect(BlenderRenderProgress.formatClock(3661), equals('1:01:01'));
  });

  test('Character 3D constants and self-contained 3D HTML viewer generation', () {
    expect(StoryConstants.robloxAccessories.containsKey('aviator_goggles'), isTrue);
    expect(StoryConstants.robloxChestEmblems.containsKey('paper_plane'), isTrue);

    final html = BlenderRenderService.buildCharacterViewerHtml(
      characterName: 'Voly <Test>',
      role: 'Protagonista',
      glbBytes: Uint8List.fromList([1, 2, 3, 4]),
      pngBytes: Uint8List.fromList([5, 6, 7]),
    );
    expect(html, contains('Voly &lt;Test&gt;'));
    expect(html, contains('<model-viewer'));
    expect(html, contains('data:model/gltf-binary;base64,'));
    expect(html, contains('data:image/png;base64,'));
  });

  testWidgets('Personajes 3D tab opens CharacterCreatorView with preview & create controls', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const StoryFrameApp());
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Personajes 3D'));
    await tester.tap(find.text('Personajes 3D'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('btn_new_character_3d')), findsOneWidget);
    expect(find.byKey(const ValueKey('btn_render_character_preview')), findsOneWidget);
    expect(find.text('Diseñador 3D de Personaje'), findsOneWidget);
  });
}
