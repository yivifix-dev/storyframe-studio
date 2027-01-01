import 'dart:convert';

import 'agent_models.dart';

class AspectPreset {
  final String code;
  final String label;
  final double ratio;
  final int canvasWidth;
  final int canvasHeight;
  final String aiHint;

  const AspectPreset({
    required this.code,
    required this.label,
    required this.ratio,
    required this.canvasWidth,
    required this.canvasHeight,
    required this.aiHint,
  });

  static const List<AspectPreset> all = [
    AspectPreset(
      code: '21:9',
      label: '21:9 Panorámica',
      ratio: 21 / 9,
      canvasWidth: 945,
      canvasHeight: 405,
      aiHint: '21:9 anamorphic widescreen cinema frame',
    ),
    AspectPreset(
      code: '16:9',
      label: '16:9 Rectangular',
      ratio: 16 / 9,
      canvasWidth: 800,
      canvasHeight: 450,
      aiHint: '16:9 standard horizontal HD frame',
    ),
    AspectPreset(
      code: '4:3',
      label: '4:3 Clásica',
      ratio: 4 / 3,
      canvasWidth: 720,
      canvasHeight: 540,
      aiHint: '4:3 classic academy ratio frame',
    ),
    AspectPreset(
      code: '1:1',
      label: '1:1 Cuadrada',
      ratio: 1.0,
      canvasWidth: 600,
      canvasHeight: 600,
      aiHint: '1:1 square centered composition',
    ),
    AspectPreset(
      code: '3:4',
      label: '3:4 Vertical Cómic',
      ratio: 3 / 4,
      canvasWidth: 540,
      canvasHeight: 720,
      aiHint: '3:4 vertical editorial portrait frame',
    ),
    AspectPreset(
      code: '9:16',
      label: '9:16 Reels / Shorts',
      ratio: 9 / 16,
      canvasWidth: 450,
      canvasHeight: 800,
      aiHint: '9:16 vertical mobile cinema frame',
    ),
  ];

  static AspectPreset fromCode(String code) {
    return all.firstWhere(
      (p) => p.code == code,
      orElse: () => all[1], // 16:9 default
    );
  }
}

class StoryConstants {
  static const List<String> shotTypes = [
    'Plano General (PG)',
    'Plano Entero (PE)',
    'Plano Americano (PA)',
    'Plano Medio (PM)',
    'Primer Plano (PP)',
    'Primerísimo PP (PPP)',
    'Plano Detalle (PD)',
    'Cenital',
    'Contrapicado',
    'POV (Subjetivo)',
  ];

  static const List<String> cameraMoves = [
    'Fijo',
    'Push-in (Acercamiento)',
    'Pull-out (Alejamiento)',
    'Paneo Izq → Der',
    'Paneo Der → Izq',
    'Tilt Up / Down',
    'Tracking / Seguimiento',
    'Cámara en mano',
    'Zoom rápido',
  ];

  static const List<String> transitions = [
    'Corte directo',
    'Corte en acción',
    'Fundido a negro',
    'Disolvencia',
    'Barrido (Whip pan)',
  ];

  static const List<String> sceneStatuses = [
    '1. Guión',
    '2. Keyframe',
    '3. Video IA',
    '4. Aprobado',
  ];

  static const List<String> aiVideoTools = [
    'Blender 3D Roblox (EEVEE)',
    'Híbrido (Blender → Video IA)',
    'Veo 3 / Flow (I2V)',
    'Kling 2.x (Start→End)',
    'Runway Gen-4 (I2V)',
    'Sora 2 (T2V/I2V)',
    'Hailuo / MiniMax',
    'Luma Ray / Keyframes',
    'Seedance / ComfyUI',
    'Agente IA Multi-Paso',
  ];

  static const Map<String, String> robloxAccessories = {
    'none': 'Sin accesorio',
    'aviator_goggles': 'Casco Aviador + Gafas',
    'officer_cap': 'Gorra Inspector + Lentes',
    'hair_parted': 'Cabello corto peinado',
    'hair_spiky': 'Cabello puntiagudo',
    'hair_bob': 'Cabello corto / Bob',
    'cap': 'Gorra',
    'beanie': 'Gorro de invierno',
    'crown': 'Corona dorada',
    'wizard_hat': 'Sombrero de mago',
    'helmet': 'Casco futurista',
    'glasses': 'Gafas / Lentes',
  };

  static const Map<String, String> robloxOutfitStyles = {
    'casual': 'Casual / Camiseta',
    'suit_tie': 'Traje con corbata (Inspector)',
    'clerk_shirt': 'Camisa de oficina + Gafete',
  };

  static const Map<String, String> robloxHandProps = {
    'none': 'Sin objeto en mano',
    'clipboard': 'Portapapeles',
    'stamp': 'Sello de oficina',
  };

  static const Map<String, String> robloxChestEmblems = {
    'none': 'Sin emblema',
    'paper_plane': 'Avión de papel',
    'star': 'Estrella',
    'bolt': 'Rayo',
    'shield': 'Escudo',
  };

  static const Map<String, String> robloxBackAccessories = {
    'none': 'Ninguno',
    'backpack': 'Mochila',
    'cape': 'Capa',
    'scarf': 'Bufanda',
  };

  static const Map<String, String> robloxActions = {
    'auto': 'Automático (según guión)',
    'idle': 'Quieto / Respirando',
    'walk': 'Caminar',
    'run': 'Correr',
    'talk': 'Hablar / Gesticular',
    'scared': 'Asustado / Temblando',
    'jump': 'Saltar',
    'point': 'Señalar',
    'celebrate': 'Celebrar',
    'wave': 'Saludar',
    'sit': 'Sentado',
  };

  static const Map<String, String> robloxExpressions = {
    'auto': 'Automática (según guión)',
    'happy': 'Feliz / Sonrisa clásica',
    'talking': 'Hablando / Entusiasmado',
    'surprised': 'Sorprendido',
    'scared': 'Asustado / Pánico',
    'determined': 'Serio / Decidido',
    'angry': 'Enojado',
    'sad': 'Triste / Preocupado',
    'neutral': 'Neutral',
  };

  static const Map<String, String> robloxEnvironments = {
    'auto': 'Automático (según descripción)',
    'soyvoly_town': 'Pueblo SoyVoly (Casas + Voxel)',
    'ice_city': 'Ciudad de Hielo',
    'city_street': 'Ciudad Urbana Roblox',
    'night_neon': 'Calle Nocturna / Neón',
    'rooftop': 'Azotea / Torre Nocturna',
    'park_forest': 'Parque / Bosque',
    'interior_room': 'Interior / Habitación',
    'balloon_city': 'Ciudad de Globos',
    'studio_clean': 'Estudio Limpio (3 luces)',
  };

  static const List<String> robloxSkinPresets = [
    '#F4C997',
    '#E8B48A',
    '#D8A175',
    '#A8724B',
    '#6B4226',
    '#BAE6FD',
    '#94A3B8',
  ];

  static const List<String> robloxOutfitPresets = [
    '#2563EB',
    '#DC2626',
    '#10B981',
    '#F59E0B',
    '#7C3AED',
    '#EC4899',
    '#334155',
    '#1E293B',
    '#E2E8F0',
    '#0F172A',
  ];

  static const List<String> paletteHexes = [
    '#2563EB',
    '#DC2626',
    '#059669',
    '#D97706',
    '#7C3AED',
    '#0891B2',
    '#BE185D',
  ];

  static const List<String> aiComplexities = [
    'Montaje rápido',
    'Normal',
    'Hero Shot IA',
  ];

  static const List<String> actPaletteHexes = [
    '#2563EB', // Acto I - Azul
    '#0891B2', // Acto II - Cian
    '#D97706', // Acto III - Ámbar
    '#DC2626', // Acto IV - Rojo tensión
    '#7C3AED', // Acto V - Violeta clímax
    '#059669', // Extra
  ];

  static const List<String> catchphraseCategories = [
    'Apertura / Gancho',
    'Muletilla / Diálogo',
    'Remate cómico',
    'Gag recurrente',
  ];

  static String romanNumeral(int n) {
    const romans = ['I', 'II', 'III', 'IV', 'V', 'VI', 'VII', 'VIII', 'IX', 'X'];
    if (n >= 1 && n <= romans.length) return romans[n - 1];
    return '$n';
  }
}

Map<String, dynamic> _parseJsonMap(dynamic raw) {
  if (raw is Map<String, dynamic>) return Map<String, dynamic>.from(raw);
  if (raw is Map) {
    return raw.map((k, v) => MapEntry(k.toString(), v));
  }
  if (raw is String && raw.trim().isNotEmpty) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return decoded.map((k, v) => MapEntry(k.toString(), v));
      }
    } catch (_) {}
  }
  return const {};
}

class StoryCharacter {
  final String id;
  final String projectId;
  final String name;
  final String role;
  final String triggerTag;
  final String appearancePrompt; // Estado base / apariencia canónica neutra
  final String personalityNotes;
  final String mutableTraitsHint; // Adaptabilidad / variaciones temporales permitidas por trama
  final String colorHex;
  final String? referenceImageUrl;
  final Map<String, dynamic> blender3dConfig;
  final int sortOrder;

  const StoryCharacter({
    required this.id,
    required this.projectId,
    required this.name,
    this.role = '',
    this.triggerTag = '',
    this.appearancePrompt = '',
    this.personalityNotes = '',
    this.mutableTraitsHint = '',
    this.colorHex = '#2563EB',
    this.referenceImageUrl,
    this.blender3dConfig = const {},
    this.sortOrder = 0,
  });

  StoryCharacter copyWith({
    String? name,
    String? role,
    String? triggerTag,
    String? appearancePrompt,
    String? personalityNotes,
    String? mutableTraitsHint,
    String? colorHex,
    String? referenceImageUrl,
    bool clearReferenceImage = false,
    Map<String, dynamic>? blender3dConfig,
    int? sortOrder,
  }) {
    return StoryCharacter(
      id: id,
      projectId: projectId,
      name: name ?? this.name,
      role: role ?? this.role,
      triggerTag: triggerTag ?? this.triggerTag,
      appearancePrompt: appearancePrompt ?? this.appearancePrompt,
      personalityNotes: personalityNotes ?? this.personalityNotes,
      mutableTraitsHint: mutableTraitsHint ?? this.mutableTraitsHint,
      colorHex: colorHex ?? this.colorHex,
      referenceImageUrl:
          clearReferenceImage ? null : (referenceImageUrl ?? this.referenceImageUrl),
      blender3dConfig: blender3dConfig ?? this.blender3dConfig,
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'project_id': projectId,
        'name': name,
        'role': role,
        'trigger_tag': triggerTag,
        'appearance_prompt': appearancePrompt,
        'personality_notes': personalityNotes,
        'mutable_traits_hint': mutableTraitsHint,
        'color_hex': colorHex,
        'reference_image_url': referenceImageUrl,
        'sort_order': sortOrder,
      };

  Map<String, dynamic> toLocalMap() => {
        ...toMap(),
        if (blender3dConfig.isNotEmpty) 'blender_3d_config': blender3dConfig,
      };

  factory StoryCharacter.fromMap(Map<String, dynamic> map) => StoryCharacter(
        id: map['id'] as String,
        projectId: map['project_id'] as String,
        name: (map['name'] ?? '') as String,
        role: (map['role'] ?? '') as String,
        triggerTag: (map['trigger_tag'] ?? '') as String,
        appearancePrompt: (map['appearance_prompt'] ?? '') as String,
        personalityNotes: (map['personality_notes'] ?? '') as String,
        mutableTraitsHint: (map['mutable_traits_hint'] ?? '') as String,
        colorHex: (map['color_hex'] ?? '#2563EB') as String,
        referenceImageUrl: map['reference_image_url'] as String?,
        blender3dConfig: _parseJsonMap(map['blender_3d_config']),
        sortOrder: (map['sort_order'] as num?)?.toInt() ?? 0,
      );
}

class StoryLocation {
  final String id;
  final String projectId;
  final String name;
  final String triggerTag;
  final String visualDescription;
  final String lightingMood;
  final String? referenceImageUrl;
  final Map<String, dynamic> blender3dConfig;
  final int sortOrder;

  const StoryLocation({
    required this.id,
    required this.projectId,
    required this.name,
    this.triggerTag = '',
    this.visualDescription = '',
    this.lightingMood = '',
    this.referenceImageUrl,
    this.blender3dConfig = const {},
    this.sortOrder = 0,
  });

  StoryLocation copyWith({
    String? name,
    String? triggerTag,
    String? visualDescription,
    String? lightingMood,
    String? referenceImageUrl,
    bool clearReferenceImage = false,
    Map<String, dynamic>? blender3dConfig,
    int? sortOrder,
  }) {
    return StoryLocation(
      id: id,
      projectId: projectId,
      name: name ?? this.name,
      triggerTag: triggerTag ?? this.triggerTag,
      visualDescription: visualDescription ?? this.visualDescription,
      lightingMood: lightingMood ?? this.lightingMood,
      referenceImageUrl:
          clearReferenceImage ? null : (referenceImageUrl ?? this.referenceImageUrl),
      blender3dConfig: blender3dConfig ?? this.blender3dConfig,
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'project_id': projectId,
        'name': name,
        'trigger_tag': triggerTag,
        'visual_description': visualDescription,
        'lighting_mood': lightingMood,
        'reference_image_url': referenceImageUrl,
        'sort_order': sortOrder,
      };

  Map<String, dynamic> toLocalMap() => {
        ...toMap(),
        if (blender3dConfig.isNotEmpty) 'blender_3d_config': blender3dConfig,
      };

  factory StoryLocation.fromMap(Map<String, dynamic> map) => StoryLocation(
        id: map['id'] as String,
        projectId: map['project_id'] as String,
        name: (map['name'] ?? '') as String,
        triggerTag: (map['trigger_tag'] ?? '') as String,
        visualDescription: (map['visual_description'] ?? '') as String,
        lightingMood: (map['lighting_mood'] ?? '') as String,
        referenceImageUrl: map['reference_image_url'] as String?,
        blender3dConfig: _parseJsonMap(map['blender_3d_config']),
        sortOrder: (map['sort_order'] as num?)?.toInt() ?? 0,
      );
}

class StoryProp {
  final String id;
  final String projectId;
  final String name;
  final String triggerTag;
  final String visualDescription;
  final String? referenceImageUrl;
  final int sortOrder;

  const StoryProp({
    required this.id,
    required this.projectId,
    required this.name,
    this.triggerTag = '',
    this.visualDescription = '',
    this.referenceImageUrl,
    this.sortOrder = 0,
  });

  StoryProp copyWith({
    String? name,
    String? triggerTag,
    String? visualDescription,
    String? referenceImageUrl,
    bool clearReferenceImage = false,
    int? sortOrder,
  }) {
    return StoryProp(
      id: id,
      projectId: projectId,
      name: name ?? this.name,
      triggerTag: triggerTag ?? this.triggerTag,
      visualDescription: visualDescription ?? this.visualDescription,
      referenceImageUrl:
          clearReferenceImage ? null : (referenceImageUrl ?? this.referenceImageUrl),
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'project_id': projectId,
        'name': name,
        'trigger_tag': triggerTag,
        'visual_description': visualDescription,
        'reference_image_url': referenceImageUrl,
        'sort_order': sortOrder,
      };

  factory StoryProp.fromMap(Map<String, dynamic> map) => StoryProp(
        id: map['id'] as String,
        projectId: map['project_id'] as String,
        name: (map['name'] ?? '') as String,
        triggerTag: (map['trigger_tag'] ?? '') as String,
        visualDescription: (map['visual_description'] ?? '') as String,
        referenceImageUrl: map['reference_image_url'] as String?,
        sortOrder: (map['sort_order'] as num?)?.toInt() ?? 0,
      );
}

class SceneAudioTrack {
  final String id;
  final String sceneId;
  final String projectId;
  final String name;
  final String trackType; // 'voz' | 'sfx' | 'musica'
  final double durationSec;
  final String? storagePath;
  final String audioUrl; // Supabase public URL or data:audio/... URI

  const SceneAudioTrack({
    required this.id,
    required this.sceneId,
    required this.projectId,
    required this.name,
    this.trackType = 'voz',
    this.durationSec = 0,
    this.storagePath,
    this.audioUrl = '',
  });

  SceneAudioTrack copyWith({
    String? name,
    String? trackType,
    double? durationSec,
    String? storagePath,
    String? audioUrl,
  }) {
    return SceneAudioTrack(
      id: id,
      sceneId: sceneId,
      projectId: projectId,
      name: name ?? this.name,
      trackType: trackType ?? this.trackType,
      durationSec: durationSec ?? this.durationSec,
      storagePath: storagePath ?? this.storagePath,
      audioUrl: audioUrl ?? this.audioUrl,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'scene_id': sceneId,
        'project_id': projectId,
        'name': name,
        'track_type': trackType,
        'duration_sec': durationSec,
        'storage_path': storagePath,
        'audio_url': audioUrl,
      };

  factory SceneAudioTrack.fromMap(Map<String, dynamic> map) => SceneAudioTrack(
        id: map['id'] as String,
        sceneId: map['scene_id'] as String,
        projectId: map['project_id'] as String,
        name: (map['name'] ?? 'Audio') as String,
        trackType: (map['track_type'] ?? 'voz') as String,
        durationSec: (map['duration_sec'] as num?)?.toDouble() ?? 0.0,
        storagePath: map['storage_path'] as String?,
        audioUrl: (map['audio_url'] ?? '') as String,
      );
}

class StoryScene {
  final String id;
  final String episodeId;
  final String projectId;
  final int position;
  final String title;
  final String aspectRatio;
  final int colSpan;
  final String? imageUrl; // Keyframe Inicial (AI generated / uploaded / sketch)
  final String? endFrameImageUrl; // Keyframe Final opcional (Start->End I2V)
  final String targetAiTool; // Veo 3, Kling, Runway, Sora, Agente IA...
  final String aiSeed; // Seed / Reference ID for consistency
  final String imagePromptNotes; // Extra framing/composition directives for image gen
  final String videoMotionNotes; // Extra physics/motion directives for video gen
  final String contextText;
  final String narrativeScript;
  final String dialogueText;
  final String continuityNote;
  final String temporaryModifiers; // Cambios temporales de apariencia/estado por trama (suciedad, vejez, disfraz, golpes)
  final String negativePrompt;
  final String customAiPrompt;
  final String? locationId;
  final String shotType;
  final String cameraMove;
  final String lens;
  final String transition;
  final double durationSec;
  final String status;
  final String? actId;
  final String? beatId;
  final List<String> characterIds;
  final List<String> propIds;
  final List<SceneAudioTrack> audioTracks;
  final Map<String, dynamic> blender3dConfig;

  const StoryScene({
    required this.id,
    required this.episodeId,
    required this.projectId,
    required this.position,
    this.title = '',
    this.aspectRatio = '16:9',
    this.colSpan = 1,
    this.imageUrl,
    this.endFrameImageUrl,
    this.targetAiTool = 'Veo 3 / Flow (I2V)',
    this.aiSeed = '',
    this.imagePromptNotes = '',
    this.videoMotionNotes = '',
    this.contextText = '',
    this.narrativeScript = '',
    this.dialogueText = '',
    this.continuityNote = '',
    this.temporaryModifiers = '',
    this.negativePrompt = '',
    this.customAiPrompt = '',
    this.locationId,
    this.shotType = 'Plano Medio (PM)',
    this.cameraMove = 'Fijo',
    this.lens = '35mm',
    this.transition = 'Corte directo',
    this.durationSec = 5.0,
    this.status = '1. Guión',
    this.actId,
    this.beatId,
    this.characterIds = const [],
    this.propIds = const [],
    this.audioTracks = const [],
    this.blender3dConfig = const {},
  });

  StoryScene copyWith({
    String? episodeId,
    int? position,
    String? title,
    String? aspectRatio,
    int? colSpan,
    String? imageUrl,
    bool clearImage = false,
    String? endFrameImageUrl,
    bool clearEndFrame = false,
    String? targetAiTool,
    String? aiSeed,
    String? imagePromptNotes,
    String? videoMotionNotes,
    String? contextText,
    String? narrativeScript,
    String? dialogueText,
    String? continuityNote,
    String? temporaryModifiers,
    String? negativePrompt,
    String? customAiPrompt,
    String? locationId,
    bool clearLocation = false,
    String? shotType,
    String? cameraMove,
    String? lens,
    String? transition,
    double? durationSec,
    String? status,
    String? actId,
    bool clearAct = false,
    String? beatId,
    bool clearBeat = false,
    List<String>? characterIds,
    List<String>? propIds,
    List<SceneAudioTrack>? audioTracks,
    Map<String, dynamic>? blender3dConfig,
  }) {
    return StoryScene(
      id: id,
      episodeId: episodeId ?? this.episodeId,
      projectId: projectId,
      position: position ?? this.position,
      title: title ?? this.title,
      aspectRatio: aspectRatio ?? this.aspectRatio,
      colSpan: colSpan ?? this.colSpan,
      imageUrl: clearImage ? null : (imageUrl ?? this.imageUrl),
      endFrameImageUrl:
          clearEndFrame ? null : (endFrameImageUrl ?? this.endFrameImageUrl),
      targetAiTool: targetAiTool ?? this.targetAiTool,
      aiSeed: aiSeed ?? this.aiSeed,
      imagePromptNotes: imagePromptNotes ?? this.imagePromptNotes,
      videoMotionNotes: videoMotionNotes ?? this.videoMotionNotes,
      contextText: contextText ?? this.contextText,
      narrativeScript: narrativeScript ?? this.narrativeScript,
      dialogueText: dialogueText ?? this.dialogueText,
      continuityNote: continuityNote ?? this.continuityNote,
      temporaryModifiers: temporaryModifiers ?? this.temporaryModifiers,
      negativePrompt: negativePrompt ?? this.negativePrompt,
      customAiPrompt: customAiPrompt ?? this.customAiPrompt,
      locationId: clearLocation ? null : (locationId ?? this.locationId),
      shotType: shotType ?? this.shotType,
      cameraMove: cameraMove ?? this.cameraMove,
      lens: lens ?? this.lens,
      transition: transition ?? this.transition,
      durationSec: durationSec ?? this.durationSec,
      status: status ?? this.status,
      actId: clearAct ? null : (actId ?? this.actId),
      beatId: clearBeat ? null : (beatId ?? this.beatId),
      characterIds: characterIds ?? this.characterIds,
      propIds: propIds ?? this.propIds,
      audioTracks: audioTracks ?? this.audioTracks,
      blender3dConfig: blender3dConfig ?? this.blender3dConfig,
    );
  }

  Map<String, dynamic> toSupabaseRow() => {
        'id': id,
        'episode_id': episodeId,
        'project_id': projectId,
        'position': position,
        'title': title,
        'aspect_ratio': aspectRatio,
        'col_span': colSpan,
        'image_url': imageUrl,
        'end_frame_image_url': endFrameImageUrl,
        'target_ai_tool': targetAiTool,
        'ai_seed': aiSeed,
        'image_prompt_notes': imagePromptNotes,
        'video_motion_notes': videoMotionNotes,
        'context_text': contextText,
        'narrative_script': narrativeScript,
        'dialogue_text': dialogueText,
        'continuity_note': continuityNote,
        'temporary_modifiers': temporaryModifiers,
        'negative_prompt': negativePrompt,
        'custom_ai_prompt': customAiPrompt,
        'location_id': locationId,
        'shot_type': shotType,
        'camera_move': cameraMove,
        'lens': lens,
        'transition': transition,
        'duration_sec': durationSec,
        'status': status,
        'act_id': actId,
        'beat_id': beatId,
        'character_ids': characterIds,
        'prop_ids': propIds,
      };

  Map<String, dynamic> toLocalMap() => {
        ...toSupabaseRow(),
        'audio_tracks': audioTracks.map((t) => t.toMap()).toList(),
        if (blender3dConfig.isNotEmpty) 'blender_3d_config': blender3dConfig,
      };

  factory StoryScene.fromMap(
    Map<String, dynamic> map, {
    List<SceneAudioTrack>? externalTracks,
  }) {
    List<String> parseStringList(dynamic raw) {
      if (raw is List) {
        return raw.map((e) => e.toString()).toList();
      }
      if (raw is String && raw.isNotEmpty) {
        try {
          final decoded = jsonDecode(raw);
          if (decoded is List) return decoded.map((e) => e.toString()).toList();
        } catch (_) {}
      }
      return [];
    }

    final rawTracks = map['audio_tracks'];
    final parsedTracks = externalTracks ??
        (rawTracks is List
            ? rawTracks
                .whereType<Map<String, dynamic>>()
                .map(SceneAudioTrack.fromMap)
                .toList()
            : <SceneAudioTrack>[]);

    return StoryScene(
      id: map['id'] as String,
      episodeId: map['episode_id'] as String,
      projectId: map['project_id'] as String,
      position: (map['position'] as num?)?.toInt() ?? 0,
      title: (map['title'] ?? '') as String,
      aspectRatio: (map['aspect_ratio'] ?? '16:9') as String,
      colSpan: (map['col_span'] as num?)?.toInt() ?? 1,
      imageUrl: map['image_url'] as String?,
      endFrameImageUrl: map['end_frame_image_url'] as String?,
      targetAiTool: (map['target_ai_tool'] ?? 'Veo 3 / Flow (I2V)') as String,
      aiSeed: (map['ai_seed'] ?? '') as String,
      imagePromptNotes: (map['image_prompt_notes'] ?? '') as String,
      videoMotionNotes: (map['video_motion_notes'] ?? '') as String,
      contextText: (map['context_text'] ?? '') as String,
      narrativeScript: (map['narrative_script'] ?? '') as String,
      dialogueText: (map['dialogue_text'] ?? '') as String,
      continuityNote: (map['continuity_note'] ?? '') as String,
      temporaryModifiers: (map['temporary_modifiers'] ?? '') as String,
      negativePrompt: (map['negative_prompt'] ?? '') as String,
      customAiPrompt: (map['custom_ai_prompt'] ?? '') as String,
      locationId: map['location_id'] as String?,
      shotType: (map['shot_type'] ?? 'Plano Medio (PM)') as String,
      cameraMove: (map['camera_move'] ?? 'Fijo') as String,
      lens: (map['lens'] ?? '35mm') as String,
      transition: (map['transition'] ?? 'Corte directo') as String,
      durationSec: (map['duration_sec'] as num?)?.toDouble() ?? 5.0,
      status: (map['status'] ?? '1. Guión') as String,
      actId: map['act_id'] as String?,
      beatId: map['beat_id'] as String?,
      characterIds: parseStringList(map['character_ids']),
      propIds: parseStringList(map['prop_ids']),
      audioTracks: parsedTracks,
      blender3dConfig: _parseJsonMap(map['blender_3d_config']),
    );
  }
}

class StoryBeat {
  final String id;
  final String actId;
  final String episodeId;
  final String projectId;
  final int position;
  final String title;
  final String actionSummary; // Escaleta / Beat Sheet
  final String narrativeProse; // Guión literario / Tratamiento
  final String dialogueText; // Diálogos / Voz en off
  final String sfxNotes; // Sonido / Música / SFX
  final String twistOrEmotion; // Giro o emoción clave del beat
  final String temporaryModifiers; // Variaciones temporales de personajes en este beat
  final double estimatedDurationSec;
  final String aiComplexity; // Montaje rápido | Normal | Hero Shot IA
  final String? locationId;
  final List<String> characterIds;
  final List<String> propIds;

  const StoryBeat({
    required this.id,
    required this.actId,
    required this.episodeId,
    required this.projectId,
    required this.position,
    this.title = '',
    this.actionSummary = '',
    this.narrativeProse = '',
    this.dialogueText = '',
    this.sfxNotes = '',
    this.twistOrEmotion = '',
    this.temporaryModifiers = '',
    this.estimatedDurationSec = 8.0,
    this.aiComplexity = 'Normal',
    this.locationId,
    this.characterIds = const [],
    this.propIds = const [],
  });

  StoryBeat copyWith({
    String? actId,
    int? position,
    String? title,
    String? actionSummary,
    String? narrativeProse,
    String? dialogueText,
    String? sfxNotes,
    String? twistOrEmotion,
    String? temporaryModifiers,
    double? estimatedDurationSec,
    String? aiComplexity,
    String? locationId,
    bool clearLocation = false,
    List<String>? characterIds,
    List<String>? propIds,
  }) {
    return StoryBeat(
      id: id,
      actId: actId ?? this.actId,
      episodeId: episodeId,
      projectId: projectId,
      position: position ?? this.position,
      title: title ?? this.title,
      actionSummary: actionSummary ?? this.actionSummary,
      narrativeProse: narrativeProse ?? this.narrativeProse,
      dialogueText: dialogueText ?? this.dialogueText,
      sfxNotes: sfxNotes ?? this.sfxNotes,
      twistOrEmotion: twistOrEmotion ?? this.twistOrEmotion,
      temporaryModifiers: temporaryModifiers ?? this.temporaryModifiers,
      estimatedDurationSec: estimatedDurationSec ?? this.estimatedDurationSec,
      aiComplexity: aiComplexity ?? this.aiComplexity,
      locationId: clearLocation ? null : (locationId ?? this.locationId),
      characterIds: characterIds ?? this.characterIds,
      propIds: propIds ?? this.propIds,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'act_id': actId,
        'episode_id': episodeId,
        'project_id': projectId,
        'position': position,
        'title': title,
        'action_summary': actionSummary,
        'narrative_prose': narrativeProse,
        'dialogue_text': dialogueText,
        'sfx_notes': sfxNotes,
        'twist_or_emotion': twistOrEmotion,
        'temporary_modifiers': temporaryModifiers,
        'estimated_duration_sec': estimatedDurationSec,
        'ai_complexity': aiComplexity,
        'location_id': locationId,
        'character_ids': characterIds,
        'prop_ids': propIds,
      };

  factory StoryBeat.fromMap(Map<String, dynamic> map) {
    List<String> parseStrings(dynamic raw) {
      if (raw is List) return raw.map((e) => e.toString()).toList();
      return [];
    }

    return StoryBeat(
      id: (map['id'] ?? '') as String,
      actId: (map['act_id'] ?? '') as String,
      episodeId: (map['episode_id'] ?? '') as String,
      projectId: (map['project_id'] ?? '') as String,
      position: (map['position'] as num?)?.toInt() ?? 0,
      title: (map['title'] ?? '') as String,
      actionSummary: (map['action_summary'] ?? '') as String,
      narrativeProse: (map['narrative_prose'] ?? '') as String,
      dialogueText: (map['dialogue_text'] ?? '') as String,
      sfxNotes: (map['sfx_notes'] ?? '') as String,
      twistOrEmotion: (map['twist_or_emotion'] ?? '') as String,
      temporaryModifiers: (map['temporary_modifiers'] ?? '') as String,
      estimatedDurationSec:
          (map['estimated_duration_sec'] as num?)?.toDouble() ?? 8.0,
      aiComplexity: (map['ai_complexity'] ?? 'Normal') as String,
      locationId: map['location_id'] as String?,
      characterIds: parseStrings(map['character_ids']),
      propIds: parseStrings(map['prop_ids']),
    );
  }
}

class StoryAct {
  final String id;
  final String episodeId;
  final String projectId;
  final int actNumber;
  final String title;
  final String dramaticFunction;
  final String objective;
  final String cliffhangerHook; // Giro o gancho de cierre del acto
  final double targetDurationSec;
  final String aiComplexity; // Montaje rápido | Normal | Hero Shot IA
  final String colorHex;
  final List<StoryBeat> beats;

  const StoryAct({
    required this.id,
    required this.episodeId,
    required this.projectId,
    required this.actNumber,
    required this.title,
    this.dramaticFunction = '',
    this.objective = '',
    this.cliffhangerHook = '',
    this.targetDurationSec = 24.0,
    this.aiComplexity = 'Normal',
    this.colorHex = '#2563EB',
    this.beats = const [],
  });

  double get actualDurationSec =>
      beats.fold<double>(0, (sum, b) => sum + b.estimatedDurationSec);

  String get shortLabel => 'Acto ${StoryConstants.romanNumeral(actNumber)}';

  StoryAct copyWith({
    int? actNumber,
    String? title,
    String? dramaticFunction,
    String? objective,
    String? cliffhangerHook,
    double? targetDurationSec,
    String? aiComplexity,
    String? colorHex,
    List<StoryBeat>? beats,
  }) {
    return StoryAct(
      id: id,
      episodeId: episodeId,
      projectId: projectId,
      actNumber: actNumber ?? this.actNumber,
      title: title ?? this.title,
      dramaticFunction: dramaticFunction ?? this.dramaticFunction,
      objective: objective ?? this.objective,
      cliffhangerHook: cliffhangerHook ?? this.cliffhangerHook,
      targetDurationSec: targetDurationSec ?? this.targetDurationSec,
      aiComplexity: aiComplexity ?? this.aiComplexity,
      colorHex: colorHex ?? this.colorHex,
      beats: beats ?? this.beats,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'episode_id': episodeId,
        'project_id': projectId,
        'act_number': actNumber,
        'title': title,
        'dramatic_function': dramaticFunction,
        'objective': objective,
        'cliffhanger_hook': cliffhangerHook,
        'target_duration_sec': targetDurationSec,
        'ai_complexity': aiComplexity,
        'color_hex': colorHex,
        'beats': beats.map((b) => b.toMap()).toList(),
      };

  factory StoryAct.fromMap(Map<String, dynamic> map) {
    final rawBeats = map['beats'];
    final parsedBeats = rawBeats is List
        ? rawBeats
            .whereType<Map<String, dynamic>>()
            .map(StoryBeat.fromMap)
            .toList()
        : <StoryBeat>[];
    parsedBeats.sort((a, b) => a.position.compareTo(b.position));
    final numVal = (map['act_number'] as num?)?.toInt() ?? 1;
    return StoryAct(
      id: (map['id'] ?? '') as String,
      episodeId: (map['episode_id'] ?? '') as String,
      projectId: (map['project_id'] ?? '') as String,
      actNumber: numVal,
      title: (map['title'] ?? 'Acto ${StoryConstants.romanNumeral(numVal)}')
          as String,
      dramaticFunction: (map['dramatic_function'] ?? '') as String,
      objective: (map['objective'] ?? '') as String,
      cliffhangerHook: (map['cliffhanger_hook'] ?? '') as String,
      targetDurationSec:
          (map['target_duration_sec'] as num?)?.toDouble() ?? 24.0,
      aiComplexity: (map['ai_complexity'] ?? 'Normal') as String,
      colorHex: (map['color_hex'] ??
              StoryConstants.actPaletteHexes[
                  (numVal - 1) % StoryConstants.actPaletteHexes.length])
          as String,
      beats: parsedBeats,
    );
  }

  /// Builds the user's preferred 5-Act episodic TV structure (or 4-Act / 3-Act).
  static List<StoryAct> buildTemplate({
    required String episodeId,
    required String projectId,
    required String Function() nextId,
    int actCount = 5,
    double totalDurationSec = 120.0,
  }) {
    final perAct = (totalDurationSec / actCount).clamp(10.0, 300.0);
    if (actCount == 3) {
      return [
        StoryAct(
          id: nextId(),
          episodeId: episodeId,
          projectId: projectId,
          actNumber: 1,
          title: 'Acto I · Planteamiento',
          dramaticFunction: 'Presenta el mundo, la regla y el detonante',
          objective: 'Establecer conflicto principal y objetivo inmediato.',
          cliffhangerHook: 'El protagonista acepta el reto o cruza el umbral.',
          targetDurationSec: perAct,
          aiComplexity: 'Normal',
          colorHex: StoryConstants.actPaletteHexes[0],
        ),
        StoryAct(
          id: nextId(),
          episodeId: episodeId,
          projectId: projectId,
          actNumber: 2,
          title: 'Acto II · Confrontación y Escalada',
          dramaticFunction: 'Pruebas, obstáculos crecientes y punto bajo',
          objective: 'Complicar los problemas y subir la tensión.',
          cliffhangerHook: 'Giro que obliga a una decisión desesperada.',
          targetDurationSec: perAct,
          aiComplexity: 'Montaje rápido',
          colorHex: StoryConstants.actPaletteHexes[2],
        ),
        StoryAct(
          id: nextId(),
          episodeId: episodeId,
          projectId: projectId,
          actNumber: 3,
          title: 'Acto III · Clímax y Cierre',
          dramaticFunction: 'Clímax del episodio y gancho final',
          objective: 'Resolver la trama y abrir puerta al siguiente capítulo.',
          cliffhangerHook: 'Puerta abierta / gancho para el próximo episodio.',
          targetDurationSec: perAct,
          aiComplexity: 'Hero Shot IA',
          colorHex: StoryConstants.actPaletteHexes[4],
        ),
      ];
    }
    if (actCount == 4) {
      return [
        StoryAct(
          id: nextId(),
          episodeId: episodeId,
          projectId: projectId,
          actNumber: 1,
          title: 'Acto I · Regla y Presentación',
          dramaticFunction: 'Presenta el conflicto principal y las subtramas',
          objective: 'Enganchar rápido y plantar las reglas del episodio.',
          cliffhangerHook: 'Primer desvío inesperado que activa la acción.',
          targetDurationSec: perAct,
          aiComplexity: 'Normal',
          colorHex: StoryConstants.actPaletteHexes[0],
        ),
        StoryAct(
          id: nextId(),
          episodeId: episodeId,
          projectId: projectId,
          actNumber: 2,
          title: 'Acto II · Presión y Complicación',
          dramaticFunction: 'Pruebas, obstáculos y escalada del conflicto',
          objective: 'Complicar la situación de los personajes.',
          cliffhangerHook: 'Giro o cliffhanger menor que eleva la tensión.',
          targetDurationSec: perAct,
          aiComplexity: 'Montaje rápido',
          colorHex: StoryConstants.actPaletteHexes[1],
        ),
        StoryAct(
          id: nextId(),
          episodeId: episodeId,
          projectId: projectId,
          actNumber: 3,
          title: 'Acto III · Colapso y Revelación',
          dramaticFunction: 'Crisis máxima y descubrimiento clave',
          objective: 'Forzar la caída y revelar la verdad o habilidad clave.',
          cliffhangerHook: 'Punto de no retorno hacia el clímax.',
          targetDurationSec: perAct,
          aiComplexity: 'Hero Shot IA',
          colorHex: StoryConstants.actPaletteHexes[3],
        ),
        StoryAct(
          id: nextId(),
          episodeId: episodeId,
          projectId: projectId,
          actNumber: 4,
          title: 'Acto IV · Clímax y Puerta Abierta',
          dramaticFunction: 'Resolución semanal y gancho al siguiente capítulo',
          objective: 'Cerrar con impacto emocional/cómico y dejar gancho.',
          cliffhangerHook: 'Puerta abierta para el siguiente episodio.',
          targetDurationSec: perAct,
          aiComplexity: 'Hero Shot IA',
          colorHex: StoryConstants.actPaletteHexes[4],
        ),
      ];
    }

    // Default: 5-Act Episodic TV Structure
    return [
      StoryAct(
        id: nextId(),
        episodeId: episodeId,
        projectId: projectId,
        actNumber: 1,
        title: 'Acto I · Conflicto y Subtramas',
        dramaticFunction:
            'Presenta el conflicto principal del episodio y pone en marcha las subtramas.',
        objective: 'Enganchar en los primeros segundos y plantear el reto.',
        cliffhangerHook: 'Detonante que obliga a actuar sin marcha atrás.',
        targetDurationSec: perAct,
        aiComplexity: 'Normal',
        colorHex: StoryConstants.actPaletteHexes[0],
      ),
      StoryAct(
        id: nextId(),
        episodeId: episodeId,
        projectId: projectId,
        actNumber: 2,
        title: 'Acto II · Desarrollo y Primer Obstáculo',
        dramaticFunction:
            'Desarrolla la investigación/pruebas y empieza a complicar a los personajes.',
        objective: 'Mostrar los primeros intentos y sus consecuencias.',
        cliffhangerHook:
            'Giro o cliffhanger menor que complica el plan inicial.',
        targetDurationSec: perAct,
        aiComplexity: 'Montaje rápido',
        colorHex: StoryConstants.actPaletteHexes[1],
      ),
      StoryAct(
        id: nextId(),
        episodeId: episodeId,
        projectId: projectId,
        actNumber: 3,
        title: 'Acto III · Escalada y Punto Medio',
        dramaticFunction:
            'Complica los problemas de los personajes, cruza subtramas y eleva la tensión.',
        objective: 'Cambiar las reglas del juego a mitad del episodio.',
        cliffhangerHook:
            'Segundo giro o cliffhanger menor que obliga a seguir viendo.',
        targetDurationSec: perAct,
        aiComplexity: 'Normal',
        colorHex: StoryConstants.actPaletteHexes[2],
      ),
      StoryAct(
        id: nextId(),
        episodeId: episodeId,
        projectId: projectId,
        actNumber: 4,
        title: 'Acto IV · Crisis y Tensión Máxima',
        dramaticFunction:
            'Lleva el conflicto al límite antes del clímax; todo parece fallar.',
        objective: 'Forzar el punto más alto de tensión o riesgo.',
        cliffhangerHook:
            'Gran giro / cliffhanger que lanza directo al clímax final.',
        targetDurationSec: perAct,
        aiComplexity: 'Hero Shot IA',
        colorHex: StoryConstants.actPaletteHexes[3],
      ),
      StoryAct(
        id: nextId(),
        episodeId: episodeId,
        projectId: projectId,
        actNumber: 5,
        title: 'Acto V · Clímax, Resolución y Puerta Abierta',
        dramaticFunction:
            'Contiene el clímax del episodio, resuelve la trama semanal y deja gancho al siguiente capítulo.',
        objective: 'Entregar el clímax memorable y sembrar el próximo episodio.',
        cliffhangerHook:
            'Puerta abierta / revelación final para el siguiente capítulo.',
        targetDurationSec: perAct,
        aiComplexity: 'Hero Shot IA',
        colorHex: StoryConstants.actPaletteHexes[4],
      ),
    ];
  }
}

class StoryEpisode {
  final String id;
  final String projectId;
  final int episodeNumber;
  final String title;
  final String synopsis;
  final String episodeIdeaNotes;
  final String continuitySummary; // Compact rolling memory (~150 words) for AI agents
  final int gridColumns;
  final List<StoryAct> acts;
  final List<StoryScene> scenes;
  final List<AiAgentSession> aiSessions;
  final String? activeAiSessionId;

  const StoryEpisode({
    required this.id,
    required this.projectId,
    required this.episodeNumber,
    required this.title,
    this.synopsis = '',
    this.episodeIdeaNotes = '',
    this.continuitySummary = '',
    this.gridColumns = 3,
    this.acts = const [],
    this.scenes = const [],
    this.aiSessions = const [],
    this.activeAiSessionId,
  });

  double get totalDurationSec =>
      scenes.fold<double>(0, (sum, s) => sum + s.durationSec);

  double get totalTargetActsDurationSec =>
      acts.fold<double>(0, (sum, a) => sum + a.targetDurationSec);

  double get totalActualBeatsDurationSec =>
      acts.fold<double>(0, (sum, a) => sum + a.actualDurationSec);

  int get totalBeatsCount =>
      acts.fold<int>(0, (sum, a) => sum + a.beats.length);

  int get totalAudioCount =>
      scenes.fold<int>(0, (sum, s) => sum + s.audioTracks.length);

  StoryAct? findAct(String? actId) {
    if (actId == null) return null;
    for (final a in acts) {
      if (a.id == actId) return a;
    }
    return null;
  }

  StoryBeat? findBeat(String? beatId) {
    if (beatId == null) return null;
    for (final a in acts) {
      for (final b in a.beats) {
        if (b.id == beatId) return b;
      }
    }
    return null;
  }

  StoryEpisode copyWith({
    int? episodeNumber,
    String? title,
    String? synopsis,
    String? episodeIdeaNotes,
    String? continuitySummary,
    int? gridColumns,
    List<StoryAct>? acts,
    List<StoryScene>? scenes,
    List<AiAgentSession>? aiSessions,
    String? activeAiSessionId,
    bool clearActiveAiSession = false,
  }) {
    return StoryEpisode(
      id: id,
      projectId: projectId,
      episodeNumber: episodeNumber ?? this.episodeNumber,
      title: title ?? this.title,
      synopsis: synopsis ?? this.synopsis,
      episodeIdeaNotes: episodeIdeaNotes ?? this.episodeIdeaNotes,
      continuitySummary: continuitySummary ?? this.continuitySummary,
      gridColumns: gridColumns ?? this.gridColumns,
      acts: acts ?? this.acts,
      scenes: scenes ?? this.scenes,
      aiSessions: aiSessions ?? this.aiSessions,
      activeAiSessionId: clearActiveAiSession
          ? null
          : (activeAiSessionId ?? this.activeAiSessionId),
    );
  }

  String get combinedNarrativeCorpus {
    final b = StringBuffer();
    b.writeln(title);
    b.writeln(synopsis);
    b.writeln(episodeIdeaNotes);
    for (final a in acts) {
      b.writeln(a.title);
      b.writeln(a.objective);
      b.writeln(a.cliffhangerHook);
      for (final beat in a.beats) {
        b.writeln(beat.title);
        b.writeln(beat.actionSummary);
        b.writeln(beat.narrativeProse);
        b.writeln(beat.dialogueText);
        b.writeln(beat.twistOrEmotion);
      }
    }
    for (final s in scenes) {
      b.writeln(s.title);
      b.writeln(s.contextText);
      b.writeln(s.narrativeScript);
      b.writeln(s.dialogueText);
    }
    return b.toString();
  }

  Map<String, dynamic> toSupabaseRow() => {
        'id': id,
        'project_id': projectId,
        'episode_number': episodeNumber,
        'title': title,
        'synopsis': synopsis,
        'episode_idea_notes': episodeIdeaNotes,
        'continuity_summary': continuitySummary,
        'grid_columns': gridColumns,
        'acts_json': acts.map((a) => a.toMap()).toList(),
        'ai_sessions_json': aiSessions.map((s) => s.toMap()).toList(),
        'active_ai_session_id': activeAiSessionId,
      };

  Map<String, dynamic> toLocalMap() => {
        ...toSupabaseRow(),
        'scenes': scenes.map((s) => s.toLocalMap()).toList(),
      };

  factory StoryEpisode.fromMap(
    Map<String, dynamic> map, {
    List<StoryScene>? externalScenes,
  }) {
    final rawScenes = map['scenes'];
    final parsedScenes = externalScenes ??
        (rawScenes is List
            ? rawScenes
                .whereType<Map<String, dynamic>>()
                .map(StoryScene.fromMap)
                .toList()
            : <StoryScene>[]);
    parsedScenes.sort((a, b) => a.position.compareTo(b.position));

    dynamic rawActs = map['acts_json'] ?? map['acts'];
    if (rawActs is String && rawActs.isNotEmpty) {
      try {
        rawActs = jsonDecode(rawActs);
      } catch (_) {
        rawActs = null;
      }
    }
    final parsedActs = rawActs is List
        ? rawActs
            .whereType<Map<String, dynamic>>()
            .map(StoryAct.fromMap)
            .toList()
        : <StoryAct>[];
    parsedActs.sort((a, b) => a.actNumber.compareTo(b.actNumber));

    dynamic rawSessions = map['ai_sessions_json'] ?? map['ai_sessions'];
    if (rawSessions is String && rawSessions.isNotEmpty) {
      try {
        rawSessions = jsonDecode(rawSessions);
      } catch (_) {
        rawSessions = null;
      }
    }
    final parsedSessions = rawSessions is List
        ? rawSessions
            .whereType<Map<String, dynamic>>()
            .map(AiAgentSession.fromMap)
            .toList()
        : <AiAgentSession>[];

    final rawActiveSessionId = map['active_ai_session_id']?.toString();
    final validActiveSessionId = (rawActiveSessionId != null &&
            parsedSessions.any((s) => s.id == rawActiveSessionId))
        ? rawActiveSessionId
        : (parsedSessions.isNotEmpty ? parsedSessions.first.id : null);

    return StoryEpisode(
      id: map['id'] as String,
      projectId: map['project_id'] as String,
      episodeNumber: (map['episode_number'] as num?)?.toInt() ?? 1,
      title: (map['title'] ?? 'Episodio') as String,
      synopsis: (map['synopsis'] ?? '') as String,
      episodeIdeaNotes: (map['episode_idea_notes'] ?? '') as String,
      continuitySummary: (map['continuity_summary'] ?? '') as String,
      gridColumns: (map['grid_columns'] as num?)?.toInt() ?? 3,
      acts: parsedActs,
      scenes: parsedScenes,
      aiSessions: parsedSessions,
      activeAiSessionId: validActiveSessionId,
    );
  }
}

class StoryCatchphrase {
  final String id;
  final String projectId;
  final String phrase; // Literal phrase or bracketed formula e.g. "En este pueblo, [regla]..."
  final String category; // Apertura / Gancho | Muletilla / Diálogo | Remate cómico | Gag recurrente
  final String usageNote; // Delivery/tone note
  final String? characterId; // Optional associated character
  final bool isRequiredPerEpisode; // Must appear in at least 1 scene per episode
  final bool isActive;
  final int sortOrder;

  const StoryCatchphrase({
    required this.id,
    required this.projectId,
    required this.phrase,
    this.category = 'Muletilla / Diálogo',
    this.usageNote = '',
    this.characterId,
    this.isRequiredPerEpisode = true,
    this.isActive = true,
    this.sortOrder = 0,
  });

  StoryCatchphrase copyWith({
    String? phrase,
    String? category,
    String? usageNote,
    String? characterId,
    bool clearCharacter = false,
    bool? isRequiredPerEpisode,
    bool? isActive,
    int? sortOrder,
  }) {
    return StoryCatchphrase(
      id: id,
      projectId: projectId,
      phrase: phrase ?? this.phrase,
      category: category ?? this.category,
      usageNote: usageNote ?? this.usageNote,
      characterId: clearCharacter ? null : (characterId ?? this.characterId),
      isRequiredPerEpisode: isRequiredPerEpisode ?? this.isRequiredPerEpisode,
      isActive: isActive ?? this.isActive,
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }

  /// Normalizes Spanish accents/punctuation and checks whether this phrase or
  /// bracketed formula template (e.g. `«En este pueblo, [regla absurda]…»`)
  /// appears inside [corpus].
  bool matchesText(String corpus) {
    final normCorpus = _normalizeForMatch(corpus);
    if (normCorpus.isEmpty) return false;

    final raw = phrase.trim();
    if (raw.isEmpty) return false;

    // Split on bracketed placeholders like `[regla absurda]`
    final segments = raw
        .split(RegExp(r'\[[^\]]*\]'))
        .map(_normalizeForMatch)
        .where((s) => s.length >= 3)
        .toList();

    if (segments.isEmpty) {
      final fallback = _normalizeForMatch(raw);
      return fallback.length >= 2 && normCorpus.contains(fallback);
    }
    return segments.every(normCorpus.contains);
  }

  static String _normalizeForMatch(String input) {
    var s = input.toLowerCase();
    const map = {
      'á': 'a',
      'é': 'e',
      'í': 'i',
      'ó': 'o',
      'ú': 'u',
      'ü': 'u',
      'ñ': 'n',
    };
    map.forEach((k, v) => s = s.replaceAll(k, v));
    s = s.replaceAll(RegExp(r'[^a-z0-9\s]'), ' ');
    return s.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'project_id': projectId,
        'phrase': phrase,
        'category': category,
        'usage_note': usageNote,
        'character_id': characterId,
        'is_required_per_episode': isRequiredPerEpisode,
        'is_active': isActive,
        'sort_order': sortOrder,
      };

  factory StoryCatchphrase.fromMap(Map<String, dynamic> map) => StoryCatchphrase(
        id: (map['id'] ?? '') as String,
        projectId: (map['project_id'] ?? '') as String,
        phrase: (map['phrase'] ?? '') as String,
        category: (map['category'] ?? 'Muletilla / Diálogo') as String,
        usageNote: (map['usage_note'] ?? '') as String,
        characterId: map['character_id'] as String?,
        isRequiredPerEpisode: (map['is_required_per_episode'] as bool?) ?? true,
        isActive: (map['is_active'] as bool?) ?? true,
        sortOrder: (map['sort_order'] as num?)?.toInt() ?? 0,
      );
}

class ViralFormulaPart {
  final String label;
  final String description;

  const ViralFormulaPart({
    required this.label,
    required this.description,
  });

  ViralFormulaPart copyWith({String? label, String? description}) {
    return ViralFormulaPart(
      label: label ?? this.label,
      description: description ?? this.description,
    );
  }

  Map<String, dynamic> toMap() => {
        'label': label,
        'description': description,
      };

  factory ViralFormulaPart.fromMap(Map<String, dynamic> map) =>
      ViralFormulaPart(
        label: (map['label'] ?? '') as String,
        description: (map['description'] ?? '') as String,
      );
}

class ViralFormula {
  final String id;
  final String projectId;
  final String name;
  final String openingHook;
  final List<ViralFormulaPart> parts;
  final String pacingAndRules;
  final bool isActive;
  final int sortOrder;

  const ViralFormula({
    required this.id,
    required this.projectId,
    required this.name,
    this.openingHook = '',
    this.parts = const [],
    this.pacingAndRules = '',
    this.isActive = true,
    this.sortOrder = 0,
  });

  ViralFormula copyWith({
    String? name,
    String? openingHook,
    List<ViralFormulaPart>? parts,
    String? pacingAndRules,
    bool? isActive,
    int? sortOrder,
  }) {
    return ViralFormula(
      id: id,
      projectId: projectId,
      name: name ?? this.name,
      openingHook: openingHook ?? this.openingHook,
      parts: parts ?? this.parts,
      pacingAndRules: pacingAndRules ?? this.pacingAndRules,
      isActive: isActive ?? this.isActive,
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'project_id': projectId,
        'name': name,
        'opening_hook': openingHook,
        'parts': parts.map((p) => p.toMap()).toList(),
        'pacing_and_rules': pacingAndRules,
        'is_active': isActive,
        'sort_order': sortOrder,
      };

  factory ViralFormula.fromMap(Map<String, dynamic> map) {
    final rawParts = map['parts'];
    final parsedParts = rawParts is List
        ? rawParts
            .whereType<Map>()
            .map((m) => ViralFormulaPart.fromMap(
                m.map((k, v) => MapEntry(k.toString(), v))))
            .toList()
        : <ViralFormulaPart>[];

    return ViralFormula(
      id: (map['id'] ?? '') as String,
      projectId: (map['project_id'] ?? '') as String,
      name: (map['name'] ?? '') as String,
      openingHook: (map['opening_hook'] ?? '') as String,
      parts: parsedParts,
      pacingAndRules: (map['pacing_and_rules'] ?? '') as String,
      isActive: (map['is_active'] as bool?) ?? true,
      sortOrder: (map['sort_order'] as num?)?.toInt() ?? 0,
    );
  }

  static List<ViralFormula> builtInPresets({
    required String projectId,
    required String Function() nextId,
  }) =>
      [
        ViralFormula(
          id: nextId(),
          projectId: projectId,
          name: 'Fórmula de 3 Partes: Un Mundo · Una Norma · Un Peligro',
          openingHook:
              'En este [pueblo / ciudad / mundo / escuela], nunca [regla absurda o estricta]...',
          parts: const [
            ViralFormulaPart(
              label: '1. Un Mundo',
              description:
                  'Presenta de inmediato un escenario reconocible con un giro visual o fantástico único (pueblo, ciudad, escuela o planeta con identidad propia).',
            ),
            ViralFormulaPart(
              label: '2. Una Norma',
              description:
                  'Establece una regla rara, absurda o estricta que todos deben obedecer sin excepción desde el segundo 1.',
            ),
            ViralFormulaPart(
              label: '3. Un Peligro',
              description:
                  'Desata una sola amenaza concreta (un monstruo, guardián o consecuencia espectacular) cuando alguien rompe la norma, escalando hasta un giro o remate memorable.',
            ),
          ],
          pacingAndRules:
              'Gancho inmediato en los primeros 3 segundos ("En este pueblo/ciudad/mundo/escuela..."). Un solo peligro principal para mantener el foco. Cierre con giro inesperado o pregunta compartible.',
          isActive: true,
          sortOrder: 0,
        ),
        ViralFormula(
          id: nextId(),
          projectId: projectId,
          name: 'Aura Reel Épico (~70s / ~80 palabras + Drop)',
          openingHook: 'En este pueblo nadie se atreve a...',
          parts: const [
            ViralFormulaPart(
              label: '1. Gancho + Regla (0–10s)',
              description:
                  'Frase ultra corta que plantea la regla imposible y presenta al protagonista con 1 objeto gracioso o inesperado.',
            ),
            ViralFormulaPart(
              label: '2. Amenaza / Choque (10–35s)',
              description:
                  'Un único monstruo o rival subestima al héroe y rompe la calma con tensión creciente.',
            ),
            ViralFormulaPart(
              label: '3. Clímax en Slow-Mo + Drop (35–60s)',
              description:
                  'Pausa dramática, silencio visual y golpe épico en cámara lenta sincronizado con el drop musical y VFX de aura.',
            ),
            ViralFormulaPart(
              label: '4. Remate Compartible (60–70s)',
              description:
                  'Última línea seca o cómica que invita a comentar o esperar la parte 2.',
            ),
          ],
          pacingAndRules:
              'Máximo ~80–90 palabras en total (1 palabra por segundo aprox.). Deja pausas visuales sin diálogo para cámara lenta, gestos y efectos.',
          isActive: true,
          sortOrder: 1,
        ),
        ViralFormula(
          id: nextId(),
          projectId: projectId,
          name: '¿Qué pasaría si...? (Escalada en 3 Niveles)',
          openingHook: '¿Qué pasaría si hoy despertaras con [regla o poder imposible]?',
          parts: const [
            ViralFormulaPart(
              label: '1. Nivel 1 — Curioso / Divertido',
              description:
                  'El protagonista prueba la regla en una situación cotidiana pequeña y parece genial o graciosa.',
            ),
            ViralFormulaPart(
              label: '2. Nivel 2 — Caos Creciente',
              description:
                  'La regla se sale de control y afecta a la escuela, ciudad o amigos con consecuencias cómicas/tensas.',
            ),
            ViralFormulaPart(
              label: '3. Nivel 3 — Giro Final Imposible',
              description:
                  'Lleva la premisa al extremo máximo y cierra con una revelación que cambia todo.',
            ),
          ],
          pacingAndRules:
              'Escala la intensidad cada 15–20 segundos. Cada nivel debe verse visualmente más grande que el anterior.',
          isActive: true,
          sortOrder: 2,
        ),
      ];
}

class StoryInspiration {
  final String id;
  final String projectId;
  final String title;
  final String category; // Película | Serie / Animación | Canal Viral | Videojuego | Libro / Cómic
  final String pacingNotes; // Qué tomar de su ritmo y energía
  final String toneAndWorldNotes; // Qué tomar de su tono, humor y construcción de mundo
  final String avoidNotes; // Qué NO copiar (originalidad)
  final bool isActive;
  final int sortOrder;

  const StoryInspiration({
    required this.id,
    required this.projectId,
    required this.title,
    this.category = 'Película',
    this.pacingNotes = '',
    this.toneAndWorldNotes = '',
    this.avoidNotes = '',
    this.isActive = true,
    this.sortOrder = 0,
  });

  static const List<String> categories = [
    'Película',
    'Serie / Animación',
    'Canal Viral',
    'Videojuego',
    'Libro / Cómic',
    'Otro',
  ];

  StoryInspiration copyWith({
    String? title,
    String? category,
    String? pacingNotes,
    String? toneAndWorldNotes,
    String? avoidNotes,
    bool? isActive,
    int? sortOrder,
  }) {
    return StoryInspiration(
      id: id,
      projectId: projectId,
      title: title ?? this.title,
      category: category ?? this.category,
      pacingNotes: pacingNotes ?? this.pacingNotes,
      toneAndWorldNotes: toneAndWorldNotes ?? this.toneAndWorldNotes,
      avoidNotes: avoidNotes ?? this.avoidNotes,
      isActive: isActive ?? this.isActive,
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'project_id': projectId,
        'title': title,
        'category': category,
        'pacing_notes': pacingNotes,
        'tone_and_world_notes': toneAndWorldNotes,
        'avoid_notes': avoidNotes,
        'is_active': isActive,
        'sort_order': sortOrder,
      };

  factory StoryInspiration.fromMap(Map<String, dynamic> map) => StoryInspiration(
        id: (map['id'] ?? '') as String,
        projectId: (map['project_id'] ?? '') as String,
        title: (map['title'] ?? '') as String,
        category: (map['category'] ?? 'Película') as String,
        pacingNotes: (map['pacing_notes'] ?? '') as String,
        toneAndWorldNotes: (map['tone_and_world_notes'] ?? '') as String,
        avoidNotes: (map['avoid_notes'] ?? '') as String,
        isActive: (map['is_active'] as bool?) ?? true,
        sortOrder: (map['sort_order'] as num?)?.toInt() ?? 0,
      );

  static List<StoryInspiration> builtInPresets({
    required String projectId,
    required String Function() nextId,
  }) =>
      [
        StoryInspiration(
          id: nextId(),
          projectId: projectId,
          title: 'Las Aventuras de Sharkboy y Lavagirl (2005)',
          category: 'Película',
          pacingNotes:
              'Ritmo frenético, juguetón y aventurero de acción-comedia infantil: cada pocos segundos ocurre un obstáculo nuevo, un truco visual o un gag absurdo; cero escenas lentas o discursos largos.',
          toneAndWorldNotes:
              'Mundos de imaginación infantil tomados 100% en serio (paisajes literales de ensueño tipo ríos de leche y galletas o montañas rusas imposibles), protagonistas con habilidades contrastantes, objetos mágicos/simbólicos y villanos teatrales, exagerados y cómicos (aptos para todo público, nunca terror oscuro).',
          avoidNotes:
              'No copiar nombres, trajes ni personajes de la película; absorber únicamente su energía vertiginosa, creatividad desbordada y corazón aventurero.',
          isActive: true,
          sortOrder: 0,
        ),
        StoryInspiration(
          id: nextId(),
          projectId: projectId,
          title: 'Gravity Falls / Hora de Aventura',
          category: 'Serie / Animación',
          pacingNotes:
              'Cortes ágiles con humor rápido, remates visuales inesperados y misterio creciente que recompensa prestar atención a detalles del fondo.',
          toneAndWorldNotes:
              'Pueblo lleno de reglas raras y criaturas absurdas que los personajes tratan como algo cotidiano, mezclando comedia ligera con giros ingeniosos.',
          avoidNotes:
              'Mantener personajes y mitología 100% originales de la Biblia del proyecto.',
          isActive: true,
          sortOrder: 1,
        ),
        StoryInspiration(
          id: nextId(),
          projectId: projectId,
          title: 'Cortos de Pixar',
          category: 'Película',
          pacingNotes:
              'Narrativa visual cristalina: se entiende el objetivo y el problema en 5 segundos sin sobre-explicar; progresión de 3 intentos con remate emotivo o cómico.',
          toneAndWorldNotes:
              'Expresiones exageradas y comedia física clara incluso sin audio, con personajes entrañables y un giro tierno o sorprendente.',
          avoidNotes:
              'Evitar diálogos expositivos largos; priorizar "mostrar en lugar de explicar".',
          isActive: true,
          sortOrder: 2,
        ),
        StoryInspiration(
          id: nextId(),
          projectId: projectId,
          title: 'Shorts Virales Roblox ("In This Town" / Nuko)',
          category: 'Canal Viral',
          pacingNotes:
              'Gancho en el segundo 1, escenas de 2.5 a 5 segundos con movimiento constante de cámara, pausas dramáticas antes del giro y cierre rápido en loop o suspenso.',
          toneAndWorldNotes:
              'Estética colorida estilizada de bloques, reglas surrealistas fáciles de entender al instante y humor directo para TikTok/Shorts/Reels.',
          avoidNotes:
              'No copiar historias ni ciudades exactas de otros canales; usar la estructura con mundos y reglas propias.',
          isActive: true,
          sortOrder: 3,
        ),
      ];
}

class StoryboardProject {
  final String id;
  final String title;
  final String subtitle;
  final String visualStyle;
  final String geminiStyleHandle; // Ej. @bloques_mate_soyvoly (Gemini App Custom Style)
  final String geminiStyleUrl; // URL opcional al estilo/app de Gemini
  final String? styleReferenceImageUrl; // Imagen de referencia visual de estilo para Agente 5
  final String colorPalette;
  final String globalConsistencyRules;
  final String directorNotes;
  final String narrativeStyleGuide; // Estilo narrativo episódico compartido
  final double targetEpisodeDurationSec;
  final int defaultActCount; // 5 actos por defecto
  final String defaultAspectRatio;
  final List<StoryCharacter> characters;
  final List<StoryLocation> locations;
  final List<StoryProp> props;
  final List<StoryCatchphrase> catchphrases;
  final List<ViralFormula> viralFormulas;
  final List<StoryInspiration> inspirations;
  final List<StoryEpisode> episodes;

  const StoryboardProject({
    required this.id,
    required this.title,
    this.subtitle = '',
    this.visualStyle = '',
    this.geminiStyleHandle = '',
    this.geminiStyleUrl = '',
    this.styleReferenceImageUrl,
    this.colorPalette = '',
    this.globalConsistencyRules = '',
    this.directorNotes = '',
    this.narrativeStyleGuide =
        'Estructura episódica en 5 Actos: Acto I plantea conflicto y subtramas; Actos II, III y IV complican el problema con un giro/cliffhanger menor al final de cada acto; Acto V resuelve el clímax semanal y deja puerta abierta al siguiente episodio.',
    this.targetEpisodeDurationSec = 120.0,
    this.defaultActCount = 5,
    this.defaultAspectRatio = '16:9',
    this.characters = const [],
    this.locations = const [],
    this.props = const [],
    this.catchphrases = const [],
    this.viralFormulas = const [],
    this.inspirations = const [],
    this.episodes = const [],
  });

  String get normalizedGeminiStyleHandle {
    final trimmed = geminiStyleHandle.trim();
    if (trimmed.isEmpty) return '';
    return trimmed.startsWith('@') ? trimmed : '@$trimmed';
  }

  String get resolvedGeminiStyleUrl {
    final trimmed = geminiStyleUrl.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    return 'https://gemini.google.com/app';
  }

  int get totalScenes => episodes.fold<int>(0, (sum, e) => sum + e.scenes.length);

  double get totalDurationSec =>
      episodes.fold<double>(0, (sum, e) => sum + e.totalDurationSec);

  List<StoryCatchphrase> get activeCatchphrases =>
      catchphrases.where((c) => c.isActive).toList();

  List<ViralFormula> get activeViralFormulas =>
      viralFormulas.where((f) => f.isActive).toList();

  List<StoryInspiration> get activeInspirations =>
      inspirations.where((i) => i.isActive).toList();

  StoryCharacter? findCharacter(String id) {
    for (final c in characters) {
      if (c.id == id) return c;
    }
    return null;
  }

  StoryLocation? findLocation(String? id) {
    if (id == null) return null;
    for (final l in locations) {
      if (l.id == id) return l;
    }
    return null;
  }

  StoryProp? findProp(String id) {
    for (final p in props) {
      if (p.id == id) return p;
    }
    return null;
  }

  StoryboardProject copyWith({
    String? title,
    String? subtitle,
    String? visualStyle,
    String? geminiStyleHandle,
    String? geminiStyleUrl,
    String? styleReferenceImageUrl,
    bool clearStyleReferenceImage = false,
    String? colorPalette,
    String? globalConsistencyRules,
    String? directorNotes,
    String? narrativeStyleGuide,
    double? targetEpisodeDurationSec,
    int? defaultActCount,
    String? defaultAspectRatio,
    List<StoryCharacter>? characters,
    List<StoryLocation>? locations,
    List<StoryProp>? props,
    List<StoryCatchphrase>? catchphrases,
    List<ViralFormula>? viralFormulas,
    List<StoryInspiration>? inspirations,
    List<StoryEpisode>? episodes,
  }) {
    return StoryboardProject(
      id: id,
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      visualStyle: visualStyle ?? this.visualStyle,
      geminiStyleHandle: geminiStyleHandle ?? this.geminiStyleHandle,
      geminiStyleUrl: geminiStyleUrl ?? this.geminiStyleUrl,
      styleReferenceImageUrl: clearStyleReferenceImage
          ? null
          : (styleReferenceImageUrl ?? this.styleReferenceImageUrl),
      colorPalette: colorPalette ?? this.colorPalette,
      globalConsistencyRules:
          globalConsistencyRules ?? this.globalConsistencyRules,
      directorNotes: directorNotes ?? this.directorNotes,
      narrativeStyleGuide: narrativeStyleGuide ?? this.narrativeStyleGuide,
      targetEpisodeDurationSec:
          targetEpisodeDurationSec ?? this.targetEpisodeDurationSec,
      defaultActCount: defaultActCount ?? this.defaultActCount,
      defaultAspectRatio: defaultAspectRatio ?? this.defaultAspectRatio,
      characters: characters ?? this.characters,
      locations: locations ?? this.locations,
      props: props ?? this.props,
      catchphrases: catchphrases ?? this.catchphrases,
      viralFormulas: viralFormulas ?? this.viralFormulas,
      inspirations: inspirations ?? this.inspirations,
      episodes: episodes ?? this.episodes,
    );
  }

  Map<String, dynamic> toSupabaseRow() => {
        'id': id,
        'title': title,
        'subtitle': subtitle,
        'visual_style': visualStyle,
        'gemini_style_handle': geminiStyleHandle,
        'gemini_style_url': geminiStyleUrl,
        'style_reference_image_url': styleReferenceImageUrl,
        'color_palette': colorPalette,
        'global_consistency_rules': globalConsistencyRules,
        'director_notes': directorNotes,
        'narrative_style_guide': narrativeStyleGuide,
        'target_episode_duration_sec': targetEpisodeDurationSec,
        'default_act_count': defaultActCount,
        'default_aspect_ratio': defaultAspectRatio,
        'catchphrases_json': catchphrases.map((c) => c.toMap()).toList(),
      };

  Map<String, dynamic> toLocalMap() => {
        ...toSupabaseRow(),
        'characters': characters.map((c) => c.toLocalMap()).toList(),
        'locations': locations.map((l) => l.toLocalMap()).toList(),
        'props': props.map((p) => p.toMap()).toList(),
        if (viralFormulas.isNotEmpty)
          'viral_formulas': viralFormulas.map((f) => f.toMap()).toList(),
        if (inspirations.isNotEmpty)
          'inspirations': inspirations.map((i) => i.toMap()).toList(),
        'episodes': episodes.map((e) => e.toLocalMap()).toList(),
      };

  factory StoryboardProject.fromMap(
    Map<String, dynamic> map, {
    List<StoryCharacter>? externalCharacters,
    List<StoryLocation>? externalLocations,
    List<StoryProp>? externalProps,
    List<StoryEpisode>? externalEpisodes,
  }) {
    List<T> parseList<T>(dynamic raw, T Function(Map<String, dynamic>) fn) {
      if (raw is List) {
        return raw.whereType<Map<String, dynamic>>().map(fn).toList();
      }
      return [];
    }

    final chars = externalCharacters ??
        parseList(map['characters'], StoryCharacter.fromMap);
    final locs = externalLocations ??
        parseList(map['locations'], StoryLocation.fromMap);
    final prps = externalProps ?? parseList(map['props'], StoryProp.fromMap);
    final eps = externalEpisodes ??
        parseList(map['episodes'], (m) => StoryEpisode.fromMap(m));
    eps.sort((a, b) => a.episodeNumber.compareTo(b.episodeNumber));

    dynamic rawCatch = map['catchphrases_json'] ?? map['catchphrases'];
    if (rawCatch is String && rawCatch.isNotEmpty) {
      try {
        rawCatch = jsonDecode(rawCatch);
      } catch (_) {
        rawCatch = null;
      }
    }
    final parsedCatch = parseList(rawCatch, StoryCatchphrase.fromMap);
    parsedCatch.sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

    dynamic rawFormulas = map['viral_formulas_json'] ?? map['viral_formulas'];
    if (rawFormulas is String && rawFormulas.isNotEmpty) {
      try {
        rawFormulas = jsonDecode(rawFormulas);
      } catch (_) {
        rawFormulas = null;
      }
    }
    final parsedFormulas = parseList(rawFormulas, ViralFormula.fromMap);
    parsedFormulas.sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

    dynamic rawInsp = map['inspirations_json'] ?? map['inspirations'];
    if (rawInsp is String && rawInsp.isNotEmpty) {
      try {
        rawInsp = jsonDecode(rawInsp);
      } catch (_) {
        rawInsp = null;
      }
    }
    final parsedInsp = parseList(rawInsp, StoryInspiration.fromMap);
    parsedInsp.sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

    return StoryboardProject(
      id: map['id'] as String,
      title: (map['title'] ?? 'Proyecto sin título') as String,
      subtitle: (map['subtitle'] ?? '') as String,
      visualStyle: (map['visual_style'] ?? '') as String,
      geminiStyleHandle: (map['gemini_style_handle'] ?? '') as String,
      geminiStyleUrl: (map['gemini_style_url'] ?? '') as String,
      styleReferenceImageUrl: map['style_reference_image_url'] as String?,
      colorPalette: (map['color_palette'] ?? '') as String,
      globalConsistencyRules: (map['global_consistency_rules'] ?? '') as String,
      directorNotes: (map['director_notes'] ?? '') as String,
      narrativeStyleGuide: (map['narrative_style_guide'] ??
              'Estructura episódica en 5 Actos: Acto I plantea conflicto y subtramas; Actos II, III y IV complican el problema con un giro/cliffhanger menor al final de cada acto; Acto V resuelve el clímax semanal y deja puerta abierta al siguiente episodio.')
          as String,
      targetEpisodeDurationSec:
          (map['target_episode_duration_sec'] as num?)?.toDouble() ?? 120.0,
      defaultActCount: (map['default_act_count'] as num?)?.toInt() ?? 5,
      defaultAspectRatio: (map['default_aspect_ratio'] ?? '16:9') as String,
      characters: chars,
      locations: locs,
      props: prps,
      catchphrases: parsedCatch,
      viralFormulas: parsedFormulas,
      inspirations: parsedInsp,
      episodes: eps,
    );
  }
}

String formatDurationShort(double totalSeconds) {
  final clamped = totalSeconds < 0 ? 0.0 : totalSeconds;
  final mins = clamped ~/ 60;
  final secs = (clamped % 60).floor();
  final tenths = ((clamped - clamped.floor()) * 10).round();
  final mm = mins.toString().padLeft(2, '0');
  final ss = secs.toString().padLeft(2, '0');
  if (tenths > 0 && tenths < 10) return '$mm:$ss.$tenths';
  return '$mm:$ss';
}
