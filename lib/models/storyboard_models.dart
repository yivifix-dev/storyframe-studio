import 'dart:convert';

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
    'Veo 3 / Flow (I2V)',
    'Kling 2.x (Start→End)',
    'Runway Gen-4 (I2V)',
    'Sora 2 (T2V/I2V)',
    'Hailuo / MiniMax',
    'Luma Ray / Keyframes',
    'Seedance / ComfyUI',
    'Agente IA Multi-Paso',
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
}

class StoryCharacter {
  final String id;
  final String projectId;
  final String name;
  final String role;
  final String triggerTag;
  final String appearancePrompt;
  final String personalityNotes;
  final String colorHex;
  final String? referenceImageUrl;
  final int sortOrder;

  const StoryCharacter({
    required this.id,
    required this.projectId,
    required this.name,
    this.role = '',
    this.triggerTag = '',
    this.appearancePrompt = '',
    this.personalityNotes = '',
    this.colorHex = '#2563EB',
    this.referenceImageUrl,
    this.sortOrder = 0,
  });

  StoryCharacter copyWith({
    String? name,
    String? role,
    String? triggerTag,
    String? appearancePrompt,
    String? personalityNotes,
    String? colorHex,
    String? referenceImageUrl,
    bool clearReferenceImage = false,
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
      colorHex: colorHex ?? this.colorHex,
      referenceImageUrl:
          clearReferenceImage ? null : (referenceImageUrl ?? this.referenceImageUrl),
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
        'color_hex': colorHex,
        'reference_image_url': referenceImageUrl,
        'sort_order': sortOrder,
      };

  factory StoryCharacter.fromMap(Map<String, dynamic> map) => StoryCharacter(
        id: map['id'] as String,
        projectId: map['project_id'] as String,
        name: (map['name'] ?? '') as String,
        role: (map['role'] ?? '') as String,
        triggerTag: (map['trigger_tag'] ?? '') as String,
        appearancePrompt: (map['appearance_prompt'] ?? '') as String,
        personalityNotes: (map['personality_notes'] ?? '') as String,
        colorHex: (map['color_hex'] ?? '#2563EB') as String,
        referenceImageUrl: map['reference_image_url'] as String?,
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
  final int sortOrder;

  const StoryLocation({
    required this.id,
    required this.projectId,
    required this.name,
    this.triggerTag = '',
    this.visualDescription = '',
    this.lightingMood = '',
    this.referenceImageUrl,
    this.sortOrder = 0,
  });

  StoryLocation copyWith({
    String? name,
    String? triggerTag,
    String? visualDescription,
    String? lightingMood,
    String? referenceImageUrl,
    bool clearReferenceImage = false,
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

  factory StoryLocation.fromMap(Map<String, dynamic> map) => StoryLocation(
        id: map['id'] as String,
        projectId: map['project_id'] as String,
        name: (map['name'] ?? '') as String,
        triggerTag: (map['trigger_tag'] ?? '') as String,
        visualDescription: (map['visual_description'] ?? '') as String,
        lightingMood: (map['lighting_mood'] ?? '') as String,
        referenceImageUrl: map['reference_image_url'] as String?,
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
  final String negativePrompt;
  final String customAiPrompt;
  final String? locationId;
  final String shotType;
  final String cameraMove;
  final String lens;
  final String transition;
  final double durationSec;
  final String status;
  final List<String> characterIds;
  final List<String> propIds;
  final List<SceneAudioTrack> audioTracks;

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
    this.negativePrompt = '',
    this.customAiPrompt = '',
    this.locationId,
    this.shotType = 'Plano Medio (PM)',
    this.cameraMove = 'Fijo',
    this.lens = '35mm',
    this.transition = 'Corte directo',
    this.durationSec = 5.0,
    this.status = '1. Guión',
    this.characterIds = const [],
    this.propIds = const [],
    this.audioTracks = const [],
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
    List<String>? characterIds,
    List<String>? propIds,
    List<SceneAudioTrack>? audioTracks,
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
      negativePrompt: negativePrompt ?? this.negativePrompt,
      customAiPrompt: customAiPrompt ?? this.customAiPrompt,
      locationId: clearLocation ? null : (locationId ?? this.locationId),
      shotType: shotType ?? this.shotType,
      cameraMove: cameraMove ?? this.cameraMove,
      lens: lens ?? this.lens,
      transition: transition ?? this.transition,
      durationSec: durationSec ?? this.durationSec,
      status: status ?? this.status,
      characterIds: characterIds ?? this.characterIds,
      propIds: propIds ?? this.propIds,
      audioTracks: audioTracks ?? this.audioTracks,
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
        'negative_prompt': negativePrompt,
        'custom_ai_prompt': customAiPrompt,
        'location_id': locationId,
        'shot_type': shotType,
        'camera_move': cameraMove,
        'lens': lens,
        'transition': transition,
        'duration_sec': durationSec,
        'status': status,
        'character_ids': characterIds,
        'prop_ids': propIds,
      };

  Map<String, dynamic> toLocalMap() => {
        ...toSupabaseRow(),
        'audio_tracks': audioTracks.map((t) => t.toMap()).toList(),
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
      negativePrompt: (map['negative_prompt'] ?? '') as String,
      customAiPrompt: (map['custom_ai_prompt'] ?? '') as String,
      locationId: map['location_id'] as String?,
      shotType: (map['shot_type'] ?? 'Plano Medio (PM)') as String,
      cameraMove: (map['camera_move'] ?? 'Fijo') as String,
      lens: (map['lens'] ?? '35mm') as String,
      transition: (map['transition'] ?? 'Corte directo') as String,
      durationSec: (map['duration_sec'] as num?)?.toDouble() ?? 5.0,
      status: (map['status'] ?? '1. Guión') as String,
      characterIds: parseStringList(map['character_ids']),
      propIds: parseStringList(map['prop_ids']),
      audioTracks: parsedTracks,
    );
  }
}

class StoryEpisode {
  final String id;
  final String projectId;
  final int episodeNumber;
  final String title;
  final String synopsis;
  final int gridColumns;
  final List<StoryScene> scenes;

  const StoryEpisode({
    required this.id,
    required this.projectId,
    required this.episodeNumber,
    required this.title,
    this.synopsis = '',
    this.gridColumns = 3,
    this.scenes = const [],
  });

  double get totalDurationSec =>
      scenes.fold<double>(0, (sum, s) => sum + s.durationSec);

  int get totalAudioCount =>
      scenes.fold<int>(0, (sum, s) => sum + s.audioTracks.length);

  StoryEpisode copyWith({
    int? episodeNumber,
    String? title,
    String? synopsis,
    int? gridColumns,
    List<StoryScene>? scenes,
  }) {
    return StoryEpisode(
      id: id,
      projectId: projectId,
      episodeNumber: episodeNumber ?? this.episodeNumber,
      title: title ?? this.title,
      synopsis: synopsis ?? this.synopsis,
      gridColumns: gridColumns ?? this.gridColumns,
      scenes: scenes ?? this.scenes,
    );
  }

  Map<String, dynamic> toSupabaseRow() => {
        'id': id,
        'project_id': projectId,
        'episode_number': episodeNumber,
        'title': title,
        'synopsis': synopsis,
        'grid_columns': gridColumns,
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

    return StoryEpisode(
      id: map['id'] as String,
      projectId: map['project_id'] as String,
      episodeNumber: (map['episode_number'] as num?)?.toInt() ?? 1,
      title: (map['title'] ?? 'Episodio') as String,
      synopsis: (map['synopsis'] ?? '') as String,
      gridColumns: (map['grid_columns'] as num?)?.toInt() ?? 3,
      scenes: parsedScenes,
    );
  }
}

class StoryboardProject {
  final String id;
  final String title;
  final String subtitle;
  final String visualStyle;
  final String colorPalette;
  final String globalConsistencyRules;
  final String directorNotes;
  final String defaultAspectRatio;
  final List<StoryCharacter> characters;
  final List<StoryLocation> locations;
  final List<StoryProp> props;
  final List<StoryEpisode> episodes;

  const StoryboardProject({
    required this.id,
    required this.title,
    this.subtitle = '',
    this.visualStyle = '',
    this.colorPalette = '',
    this.globalConsistencyRules = '',
    this.directorNotes = '',
    this.defaultAspectRatio = '16:9',
    this.characters = const [],
    this.locations = const [],
    this.props = const [],
    this.episodes = const [],
  });

  int get totalScenes => episodes.fold<int>(0, (sum, e) => sum + e.scenes.length);

  double get totalDurationSec =>
      episodes.fold<double>(0, (sum, e) => sum + e.totalDurationSec);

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
    String? colorPalette,
    String? globalConsistencyRules,
    String? directorNotes,
    String? defaultAspectRatio,
    List<StoryCharacter>? characters,
    List<StoryLocation>? locations,
    List<StoryProp>? props,
    List<StoryEpisode>? episodes,
  }) {
    return StoryboardProject(
      id: id,
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      visualStyle: visualStyle ?? this.visualStyle,
      colorPalette: colorPalette ?? this.colorPalette,
      globalConsistencyRules:
          globalConsistencyRules ?? this.globalConsistencyRules,
      directorNotes: directorNotes ?? this.directorNotes,
      defaultAspectRatio: defaultAspectRatio ?? this.defaultAspectRatio,
      characters: characters ?? this.characters,
      locations: locations ?? this.locations,
      props: props ?? this.props,
      episodes: episodes ?? this.episodes,
    );
  }

  Map<String, dynamic> toSupabaseRow() => {
        'id': id,
        'title': title,
        'subtitle': subtitle,
        'visual_style': visualStyle,
        'color_palette': colorPalette,
        'global_consistency_rules': globalConsistencyRules,
        'director_notes': directorNotes,
        'default_aspect_ratio': defaultAspectRatio,
      };

  Map<String, dynamic> toLocalMap() => {
        ...toSupabaseRow(),
        'characters': characters.map((c) => c.toMap()).toList(),
        'locations': locations.map((l) => l.toMap()).toList(),
        'props': props.map((p) => p.toMap()).toList(),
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

    return StoryboardProject(
      id: map['id'] as String,
      title: (map['title'] ?? 'Proyecto sin título') as String,
      subtitle: (map['subtitle'] ?? '') as String,
      visualStyle: (map['visual_style'] ?? '') as String,
      colorPalette: (map['color_palette'] ?? '') as String,
      globalConsistencyRules: (map['global_consistency_rules'] ?? '') as String,
      directorNotes: (map['director_notes'] ?? '') as String,
      defaultAspectRatio: (map['default_aspect_ratio'] ?? '16:9') as String,
      characters: chars,
      locations: locs,
      props: prps,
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
