enum AgentStageId {
  ideator,
  critic,
  screenwriter,
  storyboardDirector,
  keyframeArtist,
}

enum AgentStepStatus {
  idle,
  running,
  waitingApproval,
  completed,
  error,
}

enum AiProviderType {
  gemini,
  openAiCompatible,
  anthropic,
}

extension AiProviderTypeX on AiProviderType {
  String get displayName => switch (this) {
        AiProviderType.gemini => 'Google Gemini (AI Studio)',
        AiProviderType.openAiCompatible => 'OpenAI / OpenRouter / Compatible',
        AiProviderType.anthropic => 'Anthropic Claude',
      };

  String get shortLabel => switch (this) {
        AiProviderType.gemini => 'Gemini',
        AiProviderType.openAiCompatible => 'OpenAI API',
        AiProviderType.anthropic => 'Claude',
      };

  String get defaultBaseUrl => switch (this) {
        AiProviderType.gemini =>
          'https://generativelanguage.googleapis.com/v1beta',
        AiProviderType.openAiCompatible => 'https://api.openai.com/v1',
        AiProviderType.anthropic => 'https://api.anthropic.com/v1',
      };

  bool get supportsImageGeneration => switch (this) {
        AiProviderType.gemini => true,
        AiProviderType.openAiCompatible => true,
        AiProviderType.anthropic => false,
      };
}

class AiApiProfile {
  final String id;
  final String name;
  final AiProviderType provider;
  final String apiKey;
  final String baseUrl;
  final String notes;
  final List<String> discoveredModels;

  const AiApiProfile({
    required this.id,
    required this.name,
    required this.provider,
    this.apiKey = '',
    this.baseUrl = '',
    this.notes = '',
    this.discoveredModels = const [],
  });

  bool get hasApiKey => apiKey.trim().length >= 8;

  String get effectiveBaseUrl {
    final trimmed = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    if (trimmed.isNotEmpty) return trimmed;
    return provider.defaultBaseUrl;
  }

  AiApiProfile copyWith({
    String? name,
    AiProviderType? provider,
    String? apiKey,
    String? baseUrl,
    String? notes,
    List<String>? discoveredModels,
  }) {
    return AiApiProfile(
      id: id,
      name: name ?? this.name,
      provider: provider ?? this.provider,
      apiKey: apiKey ?? this.apiKey,
      baseUrl: baseUrl ?? this.baseUrl,
      notes: notes ?? this.notes,
      discoveredModels: discoveredModels ?? this.discoveredModels,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'provider': provider.name,
        'api_key': apiKey,
        'base_url': baseUrl,
        'notes': notes,
        'discovered_models': discoveredModels,
      };

  factory AiApiProfile.fromMap(Map<String, dynamic> map) {
    final provName = (map['provider'] ?? 'gemini').toString();
    final prov = AiProviderType.values.firstWhere(
      (p) => p.name == provName,
      orElse: () => AiProviderType.gemini,
    );
    final rawDiscovered = map['discovered_models'];
    return AiApiProfile(
      id: (map['id'] ?? '').toString(),
      name: (map['name'] ?? prov.displayName).toString(),
      provider: prov,
      apiKey: (map['api_key'] ?? '').toString(),
      baseUrl: (map['base_url'] ?? '').toString(),
      notes: (map['notes'] ?? '').toString(),
      discoveredModels: rawDiscovered is List
          ? rawDiscovered.map((e) => e.toString()).toList()
          : const [],
    );
  }
}

class AgentModelAssignment {
  final String profileId;
  final String model;

  const AgentModelAssignment({
    required this.profileId,
    required this.model,
  });

  AgentModelAssignment copyWith({
    String? profileId,
    String? model,
  }) {
    return AgentModelAssignment(
      profileId: profileId ?? this.profileId,
      model: model ?? this.model,
    );
  }

  Map<String, dynamic> toMap() => {
        'profile_id': profileId,
        'model': model,
      };

  factory AgentModelAssignment.fromMap(Map<String, dynamic> map) {
    return AgentModelAssignment(
      profileId: (map['profile_id'] ?? '').toString(),
      model: (map['model'] ?? '').toString(),
    );
  }
}

class GeminiConfig {
  static const List<String> recommendedFastModels = [
    'gemini-3.5-flash-lite',
    'gemini-2.5-flash-lite',
    'gemini-2.5-flash',
    'gemini-3.8-flash',
  ];

  static const List<String> recommendedWriterModels = [
    'gemini-3.8-flash',
    'gemini-3.5-flash-lite',
    'gemini-2.5-pro',
    'gemini-4-neon',
  ];

  static const List<String> recommendedImageModels = [
    'gemini-nano-banana-3',
    'gemini-3.1-flash-lite-image',
    'gemini-2.5-flash-image',
    'gemini-3-pro-image-preview',
  ];

  static const List<String> recommendedOpenAiTextModels = [
    'gpt-5-mini',
    'gpt-4.1-mini',
    'gpt-4.1',
    'deepseek-chat',
  ];

  static const List<String> recommendedOpenAiImageModels = [
    'gpt-image-1',
    'dall-e-3',
  ];

  static const List<String> recommendedAnthropicModels = [
    'claude-sonnet-4-5',
    'claude-haiku-4-5',
  ];

  final String apiKey;
  final String fastModel;
  final String writerModel;
  final String imageModel;
  final bool pauseBetweenSteps;
  final int tokenBudgetLimit;
  final List<String> discoveredModels;
  final List<AiApiProfile> profiles;
  final Map<AgentStageId, AgentModelAssignment> stageAssignments;

  const GeminiConfig({
    this.apiKey = '',
    this.fastModel = 'gemini-3.5-flash-lite',
    this.writerModel = 'gemini-3.8-flash',
    this.imageModel = 'gemini-nano-banana-3',
    this.pauseBetweenSteps = true,
    this.tokenBudgetLimit = 100000,
    this.discoveredModels = const [],
    this.profiles = const [],
    this.stageAssignments = const {},
  });

  List<AiApiProfile> get configuredProfiles =>
      profiles.where((p) => p.hasApiKey).toList();

  bool get hasApiKey =>
      configuredProfiles.isNotEmpty || apiKey.trim().length >= 16;

  AiApiProfile? findProfile(String? id) {
    if (id == null || id.isEmpty) return null;
    for (final p in profiles) {
      if (p.id == id) return p;
    }
    return null;
  }

  String defaultModelForStage(
    AgentStageId stage, {
    AiProviderType provider = AiProviderType.gemini,
  }) {
    if (provider == AiProviderType.openAiCompatible) {
      return stage == AgentStageId.keyframeArtist
          ? recommendedOpenAiImageModels.first
          : recommendedOpenAiTextModels.first;
    }
    if (provider == AiProviderType.anthropic) {
      return recommendedAnthropicModels.first;
    }
    return switch (stage) {
      AgentStageId.ideator || AgentStageId.critic => fastModel,
      AgentStageId.screenwriter ||
      AgentStageId.storyboardDirector =>
        writerModel,
      AgentStageId.keyframeArtist => imageModel,
    };
  }

  /// Resolves the exact API Profile and Model assigned to [stage],
  /// seamlessly falling back to the legacy single Gemini API key if needed.
  ({AiApiProfile? profile, String model}) resolveStage(AgentStageId stage) {
    final assigned = stageAssignments[stage];
    AiApiProfile? profile = findProfile(assigned?.profileId);

    if (profile == null || !profile.hasApiKey) {
      // Fallback: for image stage prefer a provider that supports images
      if (stage == AgentStageId.keyframeArtist) {
        profile = configuredProfiles
                .where((p) => p.provider.supportsImageGeneration)
                .firstOrNull ??
            configuredProfiles.firstOrNull;
      } else {
        profile = configuredProfiles.firstOrNull;
      }
    }

    if (profile == null && apiKey.trim().length >= 16) {
      profile = AiApiProfile(
        id: 'gemini_legacy',
        name: 'Gemini Principal',
        provider: AiProviderType.gemini,
        apiKey: apiKey.trim(),
        discoveredModels: discoveredModels,
      );
    }

    final resolvedModel = (assigned != null && assigned.model.trim().isNotEmpty)
        ? assigned.model.trim()
        : defaultModelForStage(
            stage,
            provider: profile?.provider ?? AiProviderType.gemini,
          );

    return (profile: profile, model: resolvedModel);
  }

  bool isStageConfigured(AgentStageId stage) {
    final r = resolveStage(stage);
    return r.profile != null && r.profile!.hasApiKey;
  }

  String stageRouteSummary(AgentStageId stage) {
    final r = resolveStage(stage);
    if (r.profile == null) return r.model;
    return '${r.profile!.name} · ${r.model}';
  }

  GeminiConfig copyWith({
    String? apiKey,
    String? fastModel,
    String? writerModel,
    String? imageModel,
    bool? pauseBetweenSteps,
    int? tokenBudgetLimit,
    List<String>? discoveredModels,
    List<AiApiProfile>? profiles,
    Map<AgentStageId, AgentModelAssignment>? stageAssignments,
  }) {
    return GeminiConfig(
      apiKey: apiKey ?? this.apiKey,
      fastModel: fastModel ?? this.fastModel,
      writerModel: writerModel ?? this.writerModel,
      imageModel: imageModel ?? this.imageModel,
      pauseBetweenSteps: pauseBetweenSteps ?? this.pauseBetweenSteps,
      tokenBudgetLimit: tokenBudgetLimit ?? this.tokenBudgetLimit,
      discoveredModels: discoveredModels ?? this.discoveredModels,
      profiles: profiles ?? this.profiles,
      stageAssignments: stageAssignments ?? this.stageAssignments,
    );
  }
}

class EpisodeIdea {
  final String id;
  final String title;
  final String premise;
  final String mainConflict;
  final String hookTwist;
  final int? criticScore;
  final String criticNotes;
  final String aiFeasibility;
  final bool recommended;
  final bool selected;

  const EpisodeIdea({
    required this.id,
    required this.title,
    required this.premise,
    this.mainConflict = '',
    this.hookTwist = '',
    this.criticScore,
    this.criticNotes = '',
    this.aiFeasibility = '',
    this.recommended = false,
    this.selected = false,
  });

  EpisodeIdea copyWith({
    String? title,
    String? premise,
    String? mainConflict,
    String? hookTwist,
    int? criticScore,
    String? criticNotes,
    String? aiFeasibility,
    bool? recommended,
    bool? selected,
  }) {
    return EpisodeIdea(
      id: id,
      title: title ?? this.title,
      premise: premise ?? this.premise,
      mainConflict: mainConflict ?? this.mainConflict,
      hookTwist: hookTwist ?? this.hookTwist,
      criticScore: criticScore ?? this.criticScore,
      criticNotes: criticNotes ?? this.criticNotes,
      aiFeasibility: aiFeasibility ?? this.aiFeasibility,
      recommended: recommended ?? this.recommended,
      selected: selected ?? this.selected,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'title': title,
        'premise': premise,
        'main_conflict': mainConflict,
        'hook_twist': hookTwist,
        'critic_score': criticScore,
        'critic_notes': criticNotes,
        'ai_feasibility': aiFeasibility,
        'recommended': recommended,
        'selected': selected,
      };

  factory EpisodeIdea.fromMap(Map<String, dynamic> map) {
    return EpisodeIdea(
      id: (map['id'] ?? '').toString(),
      title: (map['title'] ?? '').toString(),
      premise: (map['premise'] ?? '').toString(),
      mainConflict: (map['main_conflict'] ?? '').toString(),
      hookTwist: (map['hook_twist'] ?? '').toString(),
      criticScore: (map['critic_score'] as num?)?.toInt(),
      criticNotes: (map['critic_notes'] ?? '').toString(),
      aiFeasibility: (map['ai_feasibility'] ?? '').toString(),
      recommended: map['recommended'] == true,
      selected: map['selected'] == true,
    );
  }
}

class TokenUsage {
  final int inputTokens;
  final int outputTokens;
  final int cachedTokens;

  const TokenUsage({
    this.inputTokens = 0,
    this.outputTokens = 0,
    this.cachedTokens = 0,
  });

  int get totalTokens => inputTokens + outputTokens;

  TokenUsage operator +(TokenUsage other) => TokenUsage(
        inputTokens: inputTokens + other.inputTokens,
        outputTokens: outputTokens + other.outputTokens,
        cachedTokens: cachedTokens + other.cachedTokens,
      );

  Map<String, dynamic> toMap() => {
        'input_tokens': inputTokens,
        'output_tokens': outputTokens,
        'cached_tokens': cachedTokens,
      };

  factory TokenUsage.fromMap(Map<String, dynamic> map) {
    return TokenUsage(
      inputTokens: (map['input_tokens'] as num?)?.toInt() ?? 0,
      outputTokens: (map['output_tokens'] as num?)?.toInt() ?? 0,
      cachedTokens: (map['cached_tokens'] as num?)?.toInt() ?? 0,
    );
  }
}

class AgentRunLogEntry {
  final DateTime timestamp;
  final AgentStageId stage;
  final String agentLabel;
  final String modelUsed;
  final String message;
  final TokenUsage usage;
  final String? contextSnapshot;
  final bool isError;

  const AgentRunLogEntry({
    required this.timestamp,
    required this.stage,
    required this.agentLabel,
    required this.modelUsed,
    required this.message,
    this.usage = const TokenUsage(),
    this.contextSnapshot,
    this.isError = false,
  });

  Map<String, dynamic> toMap() {
    String? trimmedContext = contextSnapshot;
    if (trimmedContext != null && trimmedContext.length > 12000) {
      trimmedContext = '${trimmedContext.substring(0, 12000)}\n... [truncado]';
    }
    return {
      'timestamp': timestamp.toIso8601String(),
      'stage': stage.name,
      'agent_label': agentLabel,
      'model_used': modelUsed,
      'message': message,
      'usage': usage.toMap(),
      'context_snapshot': trimmedContext,
      'is_error': isError,
    };
  }

  factory AgentRunLogEntry.fromMap(Map<String, dynamic> map) {
    final stageName = (map['stage'] ?? '').toString();
    final parsedStage = AgentStageId.values.firstWhere(
      (s) => s.name == stageName,
      orElse: () => AgentStageId.ideator,
    );
    final rawUsage = map['usage'];
    return AgentRunLogEntry(
      timestamp: DateTime.tryParse((map['timestamp'] ?? '').toString()) ??
          DateTime.now(),
      stage: parsedStage,
      agentLabel: (map['agent_label'] ?? '').toString(),
      modelUsed: (map['model_used'] ?? '').toString(),
      message: (map['message'] ?? '').toString(),
      usage: rawUsage is Map<String, dynamic>
          ? TokenUsage.fromMap(rawUsage)
          : const TokenUsage(),
      contextSnapshot: map['context_snapshot']?.toString(),
      isError: map['is_error'] == true,
    );
  }
}

/// Persistent AI Agent working session attached to an episode.
/// Stores all generated ideas, critic evaluations, stage statuses, activity
/// logs, seed prompt, and cumulative token usage so nothing is lost on restart.
class AiAgentSession {
  final String id;
  final String projectId;
  final String episodeId;
  final String title;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String seedPrompt;
  final Map<AgentStageId, AgentStepStatus> statuses;
  final List<EpisodeIdea> ideas;
  final List<AgentRunLogEntry> logs;
  final TokenUsage usage;

  const AiAgentSession({
    required this.id,
    required this.projectId,
    required this.episodeId,
    required this.title,
    required this.createdAt,
    required this.updatedAt,
    this.seedPrompt = '',
    this.statuses = const {},
    this.ideas = const [],
    this.logs = const [],
    this.usage = const TokenUsage(),
  });

  static Map<AgentStageId, AgentStepStatus> defaultStatuses() => {
        for (final s in AgentStageId.values) s: AgentStepStatus.idle,
      };

  AiAgentSession copyWith({
    String? title,
    DateTime? updatedAt,
    String? seedPrompt,
    Map<AgentStageId, AgentStepStatus>? statuses,
    List<EpisodeIdea>? ideas,
    List<AgentRunLogEntry>? logs,
    TokenUsage? usage,
  }) {
    return AiAgentSession(
      id: id,
      projectId: projectId,
      episodeId: episodeId,
      title: title ?? this.title,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      seedPrompt: seedPrompt ?? this.seedPrompt,
      statuses: statuses ?? this.statuses,
      ideas: ideas ?? this.ideas,
      logs: logs ?? this.logs,
      usage: usage ?? this.usage,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'project_id': projectId,
        'episode_id': episodeId,
        'title': title,
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
        'seed_prompt': seedPrompt,
        'statuses': {
          for (final entry in statuses.entries)
            entry.key.name: entry.value == AgentStepStatus.running
                ? AgentStepStatus.idle.name
                : entry.value.name,
        },
        'ideas': ideas.map((i) => i.toMap()).toList(),
        'logs': logs.take(100).map((l) => l.toMap()).toList(),
        'usage': usage.toMap(),
      };

  factory AiAgentSession.fromMap(Map<String, dynamic> map) {
    final parsedStatuses = defaultStatuses();
    final rawStatuses = map['statuses'];
    if (rawStatuses is Map) {
      for (final entry in rawStatuses.entries) {
        final stage = AgentStageId.values
            .where((s) => s.name == entry.key.toString())
            .firstOrNull;
        if (stage == null) continue;
        final statusVal = AgentStepStatus.values
            .where((st) => st.name == entry.value.toString())
            .firstOrNull;
        if (statusVal != null) {
          // Never restore a stale running spinner from disk
          parsedStatuses[stage] = statusVal == AgentStepStatus.running
              ? AgentStepStatus.idle
              : statusVal;
        }
      }
    }

    final rawIdeas = map['ideas'];
    final parsedIdeas = rawIdeas is List
        ? rawIdeas
            .whereType<Map<String, dynamic>>()
            .map(EpisodeIdea.fromMap)
            .toList()
        : <EpisodeIdea>[];

    final rawLogs = map['logs'];
    final parsedLogs = rawLogs is List
        ? rawLogs
            .whereType<Map<String, dynamic>>()
            .map(AgentRunLogEntry.fromMap)
            .toList()
        : <AgentRunLogEntry>[];

    final rawUsage = map['usage'];
    final now = DateTime.now();

    return AiAgentSession(
      id: (map['id'] ?? '').toString(),
      projectId: (map['project_id'] ?? '').toString(),
      episodeId: (map['episode_id'] ?? '').toString(),
      title: (map['title'] ?? 'Sesión IA').toString(),
      createdAt:
          DateTime.tryParse((map['created_at'] ?? '').toString()) ?? now,
      updatedAt:
          DateTime.tryParse((map['updated_at'] ?? '').toString()) ?? now,
      seedPrompt: (map['seed_prompt'] ?? '').toString(),
      statuses: parsedStatuses,
      ideas: parsedIdeas,
      logs: parsedLogs,
      usage: rawUsage is Map<String, dynamic>
          ? TokenUsage.fromMap(rawUsage)
          : const TokenUsage(),
    );
  }
}

