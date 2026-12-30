import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:storyframe_studio/main.dart';
import 'package:storyframe_studio/services/ai_prompt_assistant.dart';
import 'package:storyframe_studio/services/seed_data.dart';
import 'package:storyframe_studio/state/studio_controller.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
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
  });
}
