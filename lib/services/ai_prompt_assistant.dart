import 'dart:convert';
import '../models/storyboard_models.dart';

/// Cuatro salidas especializadas para producción real con herramientas y agentes de IA:
/// 1. `imageKeyframe`: Prompt optimizado para generar el Keyframe Inicial (Midjourney, Flux, Nano Banana, Imagen).
/// 2. `geminiStyleApp`: Prompt limpio y directo para pegar en la app de Gemini usando tu Estilo @ personalizado (Nano Banana 3).
/// 3. `videoMotion`: Prompt optimizado para animar la escena en Video IA (Veo, Kling, Runway, Sora, Hailuo, Luma).
/// 4. `aiAgentSpec`: Paquete estructurado JSON con Biblia + Continuidad + Escena para Agentes de IA orquestadores.
enum AiPromptFormat {
  imageKeyframe,
  geminiStyleApp,
  videoMotion,
  aiAgentSpec,
  blender3dSpec,
}

class PromptContextCheck {
  final String key;
  final String label;
  final bool passed;
  final String advice;
  final bool critical;

  const PromptContextCheck({
    required this.key,
    required this.label,
    required this.passed,
    required this.advice,
    this.critical = false,
  });
}

class PromptReadinessReport {
  final int score; // 0..100
  final List<PromptContextCheck> checks;

  const PromptReadinessReport({
    required this.score,
    required this.checks,
  });

  List<PromptContextCheck> get missing =>
      checks.where((c) => !c.passed).toList();

  String get readinessLabel {
    if (score >= 85) return 'Listo para IA';
    if (score >= 60) return 'Contexto parcial';
    return 'Riesgo de alucinación';
  }
}

/// Asistente Anti-Alucinación y Generador de Prompts Especializados para:
/// - Generación de Keyframes (Imagen IA)
/// - Generación de Video (Image-to-Video / Text-to-Video)
/// - Orquestación con Agentes de IA (JSON estructurado con cadena de continuidad)
class AiPromptAssistant {
  static PromptReadinessReport evaluateContext({
    required StoryboardProject project,
    required StoryScene scene,
    StoryScene? previousScene,
  }) {
    final checks = <PromptContextCheck>[];

    // 1. Estilo visual global
    final hasStyle = project.visualStyle.trim().isNotEmpty;
    checks.add(PromptContextCheck(
      key: 'style',
      label: 'Estilo visual y paleta global del proyecto',
      passed: hasStyle,
      critical: true,
      advice:
          'Define el estilo visual en la Biblia del Proyecto para que la IA mantenga la misma estética en cada escena.',
    ));

    // 2. Escenario + iluminación
    final location = project.findLocation(scene.locationId);
    final hasLocation =
        location != null && location.visualDescription.trim().isNotEmpty;
    checks.add(PromptContextCheck(
      key: 'location',
      label: 'Escenario e iluminación bloqueados',
      passed: hasLocation,
      critical: true,
      advice: location == null
          ? 'Asigna un escenario de la Biblia o la IA inventará un fondo diferente en cada generación.'
          : 'Completa la descripción visual del escenario "${location.name}" en la Biblia.',
    ));

    // 3. Personajes con apariencia invariable
    final chars = scene.characterIds
        .map(project.findCharacter)
        .whereType<StoryCharacter>()
        .toList();
    final charsWithDesc =
        chars.where((c) => c.appearancePrompt.trim().isNotEmpty).length;
    final charsOk = chars.isEmpty || charsWithDesc == chars.length;
    checks.add(PromptContextCheck(
      key: 'characters',
      label: chars.isEmpty
          ? 'Escena sin personajes (plano ambiental)'
          : 'Apariencia invariable de personajes ($charsWithDesc/${chars.length})',
      passed: charsOk,
      critical: true,
      advice:
          'Completa la descripción física y vestuario invariable de cada personaje en la Biblia para evitar cambios de rostro/ropa.',
    ));

    // 4. Narrativa / acción concreta
    final actionBody = scene.narrativeScript.trim().isNotEmpty
        ? scene.narrativeScript
        : scene.contextText;
    final hasAction = actionBody.trim().length >= 20;
    checks.add(PromptContextCheck(
      key: 'action',
      label: 'Narrativa y movimiento claros para el clip',
      passed: hasAction,
      critical: true,
      advice:
          'Describe el movimiento (Inicio → Desarrollo → Cierre) para que el generador de video no improvise acciones.',
    ));

    // 5. Continuidad con escena anterior
    final needsContinuity = previousScene != null;
    final explicitContinuity =
        !needsContinuity || scene.continuityNote.trim().isNotEmpty;
    final prevLabel =
        previousScene != null ? '#${previousScene.position + 1}' : 'anterior';
    checks.add(PromptContextCheck(
      key: 'continuity',
      label: needsContinuity
          ? 'Puente de continuidad desde la escena $prevLabel'
          : 'Primera escena del episodio (establecimiento)',
      passed: explicitContinuity,
      critical: false,
      advice:
          'Añade una nota explícita de continuidad (clima, vestuario, posición de cámara/objetos) desde la escena $prevLabel.',
    ));

    // 6. Reglas anti-alucinación / prompt negativo
    final hasGuardrails = project.globalConsistencyRules.trim().isNotEmpty ||
        scene.negativePrompt.trim().isNotEmpty;
    checks.add(PromptContextCheck(
      key: 'negative',
      label: 'Reglas anti-alucinación / prompt negativo',
      passed: hasGuardrails,
      critical: false,
      advice:
          'Incluye restricciones negativas (sin morphing, sin texto en pantalla, manos anatómicas correctas).',
    ));

    // 7. Objetos clave vinculados
    final props = scene.propIds
        .map(project.findProp)
        .whereType<StoryProp>()
        .toList();
    final propsWithDesc =
        props.where((p) => p.visualDescription.trim().isNotEmpty).length;
    final propsOk = props.isEmpty || propsWithDesc == props.length;
    checks.add(PromptContextCheck(
      key: 'props',
      label: props.isEmpty
          ? 'Objetos / Props (opcional)'
          : 'Descripción exacta de objetos ($propsWithDesc/${props.length})',
      passed: propsOk,
      critical: false,
      advice:
          'Describe material, tamaño y color de los objetos asignados en la Biblia.',
    ));

    int totalWeight = 0;
    int earnedWeight = 0;
    for (final c in checks) {
      final w = c.critical ? 20 : 10;
      totalWeight += w;
      if (c.passed) earnedWeight += w;
    }
    final score =
        totalWeight == 0 ? 100 : ((earnedWeight / totalWeight) * 100).round();
    return PromptReadinessReport(score: score, checks: checks);
  }

  /// Generates the requested specialized AI prompt:
  /// - `AiPromptFormat.imageKeyframe`: Static Start/End Keyframe Image Prompt
  /// - `AiPromptFormat.videoMotion`: Image-to-Video / Motion Prompt
  /// - `AiPromptFormat.aiAgentSpec`: Full JSON Context Packet for AI Agents
  static String buildMasterPrompt({
    required StoryboardProject project,
    required StoryEpisode episode,
    required StoryScene scene,
    StoryScene? previousScene,
    AiPromptFormat format = AiPromptFormat.videoMotion,
  }) {
    final preset = AspectPreset.fromCode(scene.aspectRatio);
    final location = project.findLocation(scene.locationId);
    final chars = scene.characterIds
        .map(project.findCharacter)
        .whereType<StoryCharacter>()
        .toList();
    final props = scene.propIds
        .map(project.findProp)
        .whereType<StoryProp>()
        .toList();

    final sceneNum = (scene.position + 1).toString().padLeft(2, '0');
    final continuityBridge = _resolveContinuityBridge(scene, previousScene);
    final actionNarrative = scene.narrativeScript.trim().isNotEmpty
        ? scene.narrativeScript.trim()
        : scene.contextText.trim();
    final hasStartFrame = scene.imageUrl != null &&
        scene.imageUrl!.isNotEmpty &&
        !scene.imageUrl!.startsWith('preset:');
    final hasEndFrame =
        scene.endFrameImageUrl != null && scene.endFrameImageUrl!.isNotEmpty;

    final guardrails = <String>[
      if (project.globalConsistencyRules.trim().isNotEmpty)
        project.globalConsistencyRules.trim(),
      if (scene.negativePrompt.trim().isNotEmpty) scene.negativePrompt.trim(),
      if (project.globalConsistencyRules.trim().isEmpty &&
          scene.negativePrompt.trim().isEmpty)
        'Mantener la identidad base reconocible de cada personaje según su ficha/Turnaround, aplicando únicamente los modificadores temporales indicados en la escena (y volviendo al estado base si no hay modificadores). Sin texto, sin marcas de agua, sin morphing involuntario ni objetos no descritos.',
    ].join(' ');

    // -------------------------------------------------------------------------
    // FORMAT 0: GEMINI APP (@ESTILO PERSONALIZADO — NANO BANANA 3)
    // Prompt natural, limpio y listo para pegar directo en gemini.google.com
    // -------------------------------------------------------------------------
    if (format == AiPromptFormat.geminiStyleApp) {
      final styleHandle = project.normalizedGeminiStyleHandle;
      final buf = StringBuffer();
      final prefix = styleHandle.isNotEmpty ? '$styleHandle ' : '';
      buf.writeln(
        '${prefix}Genera UN SOLO fotograma cinematográfico limpio (sin texto, sin subtítulos ni viñetas divididas) en formato ${preset.code}.',
      );
      buf.writeln(
        'Encuadre y plano: ${scene.shotType}, lente ${scene.lens} (Escena #$sceneNum · ${scene.title.isNotEmpty ? scene.title : episode.title}).',
      );

      if (styleHandle.isEmpty && project.visualStyle.trim().isNotEmpty) {
        buf.writeln('Estilo visual: ${project.visualStyle.trim()}');
      }
      if (project.colorPalette.trim().isNotEmpty) {
        buf.writeln('Paleta de color: ${project.colorPalette.trim()}');
      }

      if (location != null) {
        final light = location.lightingMood.trim().isNotEmpty
            ? ' · Iluminación: ${location.lightingMood.trim()}'
            : '';
        final desc = location.visualDescription.trim().isNotEmpty
            ? ': ${location.visualDescription.trim()}'
            : '';
        buf.writeln('Escenario: ${location.name}$desc$light');
      }

      if (chars.isNotEmpty) {
        buf.writeln('Personajes (identidad base reconocible):');
        for (final c in chars) {
          final tag = c.triggerTag.isNotEmpty ? ' (${c.triggerTag})' : '';
          final desc = c.appearancePrompt.trim().isNotEmpty
              ? c.appearancePrompt.trim()
              : c.role;
          buf.writeln('- ${c.name}$tag: $desc');
        }
      }

      if (scene.temporaryModifiers.trim().isNotEmpty) {
        buf.writeln(
          'MODIFICADORES TEMPORALES EN ESTA ESCENA (aplicar sobre el estado base del personaje): ${scene.temporaryModifiers.trim()}',
        );
      }

      if (props.isNotEmpty) {
        final propsLine = props
            .map((p) => p.visualDescription.trim().isNotEmpty
                ? '${p.name} (${p.visualDescription.trim()})'
                : p.name)
            .join('; ');
        buf.writeln('Objetos en cuadro: $propsLine');
      }

      final visualAction = <String>[
        if (scene.imagePromptNotes.trim().isNotEmpty)
          scene.imagePromptNotes.trim(),
        if (scene.contextText.trim().isNotEmpty) scene.contextText.trim(),
        if (scene.contextText.trim().isEmpty && actionNarrative.isNotEmpty)
          actionNarrative,
      ].join(' ');
      if (visualAction.isNotEmpty) {
        buf.writeln('Composición y acción del fotograma: $visualAction');
      }

      if (continuityBridge.isNotEmpty) {
        buf.writeln('Continuidad con escena anterior: $continuityBridge');
      }

      buf.writeln('Restricciones: $guardrails');
      return buf.toString().trim();
    }

    // -------------------------------------------------------------------------
    // FORMAT 1: PROMPT DE IMAGEN IA (KEYFRAME INICIAL — Midjourney/Flux/Imagen)
    // -------------------------------------------------------------------------
    if (format == AiPromptFormat.imageKeyframe) {
      final buf = StringBuffer();
      buf.writeln(
          '=== PROMPT DE IMAGEN IA (KEYFRAME INICIAL) · ESCENA #$sceneNum ===');
      buf.writeln(
          'Proyecto: ${project.title} | Ep. ${episode.episodeNumber}: ${episode.title}');
      buf.writeln(
          'Formato: ${preset.code} (${preset.aiHint}) | Plano: ${scene.shotType} | Lente: ${scene.lens}');
      if (project.normalizedGeminiStyleHandle.isNotEmpty) {
        buf.writeln('Estilo Gemini App: ${project.normalizedGeminiStyleHandle}');
      }
      if (scene.aiSeed.trim().isNotEmpty) {
        buf.writeln('Seed / Ref de estilo: ${scene.aiSeed.trim()}');
      }
      buf.writeln();

      buf.writeln('[ESTILO VISUAL Y FOTOGRAFÍA FIJA]');
      buf.writeln(project.visualStyle.trim().isNotEmpty
          ? project.visualStyle.trim()
          : 'Fotograma cinematográfico de alta fidelidad, composición nítida sin desenfoque de movimiento.');
      if (project.colorPalette.trim().isNotEmpty) {
        buf.writeln('Paleta cromática: ${project.colorPalette.trim()}');
      }
      buf.writeln();

      buf.writeln('[ESCENARIO E ILUMINACIÓN DEL KEYFRAME]');
      if (location != null) {
        final tag =
            location.triggerTag.isNotEmpty ? ' (${location.triggerTag})' : '';
        buf.writeln('${location.name}$tag: ${location.visualDescription.trim()}');
        if (location.lightingMood.trim().isNotEmpty) {
          buf.writeln('Iluminación: ${location.lightingMood.trim()}');
        }
      } else {
        buf.writeln('(Asigna un escenario en la escena para fijar el fondo)');
      }
      buf.writeln();

      if (chars.isNotEmpty) {
        buf.writeln(
            '[SUJETOS / PERSONAJES — ESTADO BASE CANÓNICO (ADAPTABLE POR TRAMA)]');
        for (final c in chars) {
          final tag = c.triggerTag.isNotEmpty ? ' [${c.triggerTag}]' : '';
          final refHint = c.referenceImageUrl != null &&
                  c.referenceImageUrl!.isNotEmpty
              ? ' (Turnaround / Character Sheet 360° como identidad base)'
              : '';
          final mutHint = c.mutableTraitsHint.trim().isNotEmpty
              ? ' | Adaptabilidad: ${c.mutableTraitsHint.trim()}'
              : '';
          buf.writeln(
              '- ${c.name}$tag$refHint: ${c.appearancePrompt.trim().isNotEmpty ? c.appearancePrompt.trim() : c.role}$mutHint');
        }
        buf.writeln();
      }

      if (scene.temporaryModifiers.trim().isNotEmpty) {
        buf.writeln('[MODIFICADORES TEMPORALES DE TRAMA EN ESTA ESCENA — APLICAR SOBRE EL ESTADO BASE]');
        buf.writeln(scene.temporaryModifiers.trim());
        buf.writeln();
      }

      if (props.isNotEmpty) {
        buf.writeln('[OBJETOS / PROPS EN CUADRO]');
        for (final p in props) {
          final tag = p.triggerTag.isNotEmpty ? ' [${p.triggerTag}]' : '';
          buf.writeln('- ${p.name}$tag: ${p.visualDescription.trim()}');
        }
        buf.writeln();
      }

      buf.writeln('[COMPOSICIÓN EXACTA DEL FRAME INICIAL]');
      if (scene.imagePromptNotes.trim().isNotEmpty) {
        buf.writeln(scene.imagePromptNotes.trim());
      }
      if (scene.contextText.trim().isNotEmpty) {
        buf.writeln('Pose y encuadre: ${scene.contextText.trim()}');
      }
      if (continuityBridge.isNotEmpty) {
        buf.writeln('Continuidad visual requerida: $continuityBridge');
      }
      buf.writeln();

      buf.writeln('[PROMPT NEGATIVO / RESTRICCIONES DE IMAGEN]');
      buf.writeln(
          '$guardrails Sin motion blur excesivo, sin cortes de extremidades no deseados, sin rostros duplicados.');
      return buf.toString().trim();
    }

    // -------------------------------------------------------------------------
    // FORMAT 2: PAQUETE JSON PARA AGENTES DE IA ORQUESTADORES
    // -------------------------------------------------------------------------
    if (format == AiPromptFormat.aiAgentSpec) {
      final payload = {
        'schema': 'storyframe.ai_video_agent_packet.v2',
        'agent_instructions':
            'Actúa como director de continuidad audiovisual. Usa los atributos base de project_bible como identidad canónica (sin inventar personajes ajenos), pero aplica fielmente cualquier temporary_character_modifiers exigido por la trama de esta escena y regresa al estado base cuando no haya modificadores.',
        'project_bible': {
          'title': project.title,
          'visual_style': project.visualStyle,
          if (project.normalizedGeminiStyleHandle.isNotEmpty)
            'gemini_style_handle': project.normalizedGeminiStyleHandle,
          'has_style_reference_image':
              project.styleReferenceImageUrl != null &&
                  project.styleReferenceImageUrl!.isNotEmpty,
          'color_palette': project.colorPalette,
          'global_consistency_rules': project.globalConsistencyRules,
        },
        'episode': {
          'number': episode.episodeNumber,
          'title': episode.title,
          'synopsis': episode.synopsis,
        },
        'scene': {
          'number': '#$sceneNum',
          'position_index': scene.position,
          'title': scene.title,
          'status': scene.status,
          'target_ai_tool': scene.targetAiTool,
          if (scene.aiSeed.trim().isNotEmpty) 'seed_or_ref': scene.aiSeed.trim(),
          'aspect_ratio': '${preset.code} (${preset.aiHint})',
          'duration_seconds': scene.durationSec,
          'keyframes': {
            'has_start_frame_attached': hasStartFrame,
            'has_end_frame_attached': hasEndFrame,
            'mode': hasStartFrame && hasEndFrame
                ? 'start_to_end_keyframe_i2v'
                : (hasStartFrame ? 'image_to_video' : 'text_to_video_or_generate_keyframe_first'),
          },
          'camera': {
            'shot_type': scene.shotType,
            'movement': scene.cameraMove,
            'lens': scene.lens,
            'transition_out': scene.transition,
          },
          if (continuityBridge.isNotEmpty)
            'continuity_bridge_from_previous': continuityBridge,
          if (scene.temporaryModifiers.trim().isNotEmpty)
            'temporary_character_modifiers': scene.temporaryModifiers.trim(),
          if (location != null)
            'locked_location': {
              'name': location.name,
              if (location.triggerTag.isNotEmpty)
                'trigger_tag': location.triggerTag,
              'visual_description': location.visualDescription,
              'lighting_mood': location.lightingMood,
              'has_reference_image': location.referenceImageUrl != null,
            },
          'locked_characters': chars
              .map((c) => {
                    'name': c.name,
                    if (c.triggerTag.isNotEmpty) 'trigger_tag': c.triggerTag,
                    'role': c.role,
                    'base_canonical_appearance': c.appearancePrompt,
                    if (c.mutableTraitsHint.trim().isNotEmpty)
                      'plot_adaptability_hint': c.mutableTraitsHint.trim(),
                    'has_reference_image': c.referenceImageUrl != null,
                  })
              .toList(),
          'locked_props': props
              .map((p) => {
                    'name': p.name,
                    if (p.triggerTag.isNotEmpty) 'trigger_tag': p.triggerTag,
                    'visual_description': p.visualDescription,
                  })
              .toList(),
          'image_keyframe_directives': scene.imagePromptNotes,
          'video_motion_directives': scene.videoMotionNotes,
          'narrative_script': actionNarrative,
          'visual_context': scene.contextText,
          'dialogue_and_sfx': scene.dialogueText,
          if (project.activeCatchphrases
              .where((cp) => cp.matchesText(
                  '${scene.title} ${scene.contextText} $actionNarrative ${scene.dialogueText}'))
              .isNotEmpty)
            'matched_verbal_identity': project.activeCatchphrases
                .where((cp) => cp.matchesText(
                    '${scene.title} ${scene.contextText} $actionNarrative ${scene.dialogueText}'))
                .map((cp) => {
                      'phrase': cp.phrase,
                      'category': cp.category,
                      if (cp.usageNote.isNotEmpty) 'delivery_note': cp.usageNote,
                    })
                .toList(),
          'attached_audio_cues': scene.audioTracks
              .map((t) => {
                    'name': t.name,
                    'type': t.trackType,
                    'duration_sec': t.durationSec,
                  })
              .toList(),
          'anti_hallucination_rules': guardrails,
        },
      };
      return const JsonEncoder.withIndent('  ').convert(payload);
    }

    // -------------------------------------------------------------------------
    // FORMAT 2B: ESPECIFICACIÓN BLENDER 3D ROBLOX (render_scene.py / Agentes)
    // -------------------------------------------------------------------------
    if (format == AiPromptFormat.blender3dSpec) {
      final payload = {
        'schema': 'storyframe.blender_roblox_job.v1',
        'blender_command':
            'blender --background --python blender_engine/render_scene.py -- --job scene_$sceneNum.json --mode video --output scene_$sceneNum.mp4',
        'project_title': project.title,
        'episode_number': episode.episodeNumber,
        'episode_title': episode.title,
        'scene': {
          'number': '#$sceneNum',
          'title': scene.title,
          'aspect_ratio': preset.code,
          'duration_seconds': scene.durationSec,
          'camera': {
            'shot_type': scene.shotType,
            'movement': scene.cameraMove,
            'lens': scene.lens,
            'transition_out': scene.transition,
          },
          if (location != null)
            'locked_location': {
              'name': location.name,
              'environment_preset':
                  location.blender3dConfig['environment_preset'] ?? 'auto',
              'visual_description': location.visualDescription,
              'lighting_mood': location.lightingMood,
              if ((location.blender3dConfig['asset_path'] ?? '')
                  .toString()
                  .isNotEmpty)
                'asset_path': location.blender3dConfig['asset_path'],
            },
          'locked_characters': chars
              .map((c) => {
                    'name': c.name,
                    'color_hex': c.colorHex,
                    'base_canonical_appearance': c.appearancePrompt,
                    'roblox': c.blender3dConfig,
                  })
              .toList(),
          'roblox_3d': scene.blender3dConfig,
          'narrative_script': actionNarrative,
          'visual_context': scene.contextText,
          'dialogue_and_sfx': scene.dialogueText,
          if (scene.temporaryModifiers.trim().isNotEmpty)
            'temporary_character_modifiers': scene.temporaryModifiers.trim(),
        },
      };
      return const JsonEncoder.withIndent('  ').convert(payload);
    }

    // -------------------------------------------------------------------------
    // FORMAT 3 (Default): PROMPT DE VIDEO IA (I2V / T2V — Veo, Kling, Runway, Sora)
    // -------------------------------------------------------------------------
    final buf = StringBuffer();
    buf.writeln(
        '=== PROMPT DE VIDEO IA (${scene.targetAiTool.toUpperCase()}) · ESCENA #$sceneNum ===');
    buf.writeln(
        'Proyecto: ${project.title} | Ep. ${episode.episodeNumber}: ${episode.title} — ${scene.title}');
    buf.writeln(
        'Modo recomendado: ${hasStartFrame && hasEndFrame ? "Start Frame → End Frame (I2V)" : (hasStartFrame ? "Image-to-Video desde Keyframe Inicial" : "Text-to-Video / Generar Keyframe primero")}');
    buf.writeln(
        'Formato: ${preset.code} | Duración: ${scene.durationSec.toStringAsFixed(1)}s | Plano: ${scene.shotType} | Lente: ${scene.lens}');
    if (scene.aiSeed.trim().isNotEmpty) {
      buf.writeln('Seed / Ref: ${scene.aiSeed.trim()}');
    }
    buf.writeln();

    buf.writeln('[MOVIMIENTO DE CÁMARA Y ACCIÓN DEL CLIP (${scene.durationSec.toStringAsFixed(1)}s)]');
    buf.writeln('Cámara: ${scene.cameraMove} (Salida: ${scene.transition}).');
    if (actionNarrative.isNotEmpty) {
      buf.writeln('Narrativa paso a paso: $actionNarrative');
    }
    if (scene.videoMotionNotes.trim().isNotEmpty) {
      buf.writeln('Física y micro-movimiento: ${scene.videoMotionNotes.trim()}');
    }
    final matchedSceneCps = project.activeCatchphrases
        .where((cp) =>
            cp.usageNote.isNotEmpty &&
            cp.matchesText(
                '${scene.title} ${scene.contextText} $actionNarrative ${scene.dialogueText}'))
        .toList();
    if (matchedSceneCps.isNotEmpty) {
      for (final cp in matchedSceneCps) {
        buf.writeln('Tono de muletilla («${cp.phrase}»): ${cp.usageNote}');
      }
    }
    buf.writeln();

    if (continuityBridge.isNotEmpty) {
      buf.writeln('[CONTINUIDAD OBLIGATORIA CON ESCENA ANTERIOR]');
      buf.writeln(continuityBridge);
      buf.writeln();
    }

    if (scene.temporaryModifiers.trim().isNotEmpty) {
      buf.writeln('[MODIFICADORES TEMPORALES DE TRAMA EN ESTA ESCENA]');
      buf.writeln(scene.temporaryModifiers.trim());
      buf.writeln();
    }

    buf.writeln('[ESTILO, ESCENARIO E IDENTIDAD BASE DE PERSONAJES]');
    if (project.visualStyle.trim().isNotEmpty) {
      buf.writeln('Estilo: ${project.visualStyle.trim()}');
    }
    if (location != null) {
      buf.writeln(
          'Escenario (${location.name}): ${location.visualDescription.trim()} · Luz: ${location.lightingMood.trim()}');
    }
    for (final c in chars) {
      final tag = c.triggerTag.isNotEmpty ? ' [${c.triggerTag}]' : '';
      final mut = c.mutableTraitsHint.trim().isNotEmpty
          ? ' (Adaptabilidad: ${c.mutableTraitsHint.trim()})'
          : '';
      buf.writeln(
          '- Personaje ${c.name}$tag [Base]: ${c.appearancePrompt.trim().isNotEmpty ? c.appearancePrompt.trim() : c.role}$mut');
    }
    for (final p in props) {
      buf.writeln('- Objeto ${p.name}: ${p.visualDescription.trim()}');
    }
    buf.writeln();

    if (scene.dialogueText.trim().isNotEmpty) {
      buf.writeln('[AUDIO / DIÁLOGO / SFX SINCRONIZADO]');
      buf.writeln(scene.dialogueText.trim());
      buf.writeln();
    }

    buf.writeln('[GUARDRAILS ANTI-ALUCINACIÓN / ANTI-MORPHING]');
    buf.writeln(
        '$guardrails Mantener coherencia temporal cuadro a cuadro, física realista y cero deformación involuntaria de rostro/manos durante el movimiento.');

    return buf.toString().trim();
  }

  static String _resolveContinuityBridge(
    StoryScene scene,
    StoryScene? previousScene,
  ) {
    final parts = <String>[];
    if (previousScene != null) {
      final prevNum = (previousScene.position + 1).toString().padLeft(2, '0');
      final prevSummary = previousScene.contextText.trim().isNotEmpty
          ? previousScene.contextText.trim()
          : previousScene.title;
      final prevMod = previousScene.temporaryModifiers.trim().isNotEmpty
          ? ' [Estado temporal previo: ${previousScene.temporaryModifiers.trim()}]'
          : '';
      parts.add('Viene directamente de Escena #$prevNum ("$prevSummary")$prevMod.');
    }
    if (scene.continuityNote.trim().isNotEmpty) {
      parts.add(scene.continuityNote.trim());
    }
    return parts.join(' ');
  }
}
