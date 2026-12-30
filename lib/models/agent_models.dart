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
    'gemini-3.1-flash-lite-image',
    'gemini-2.5-flash-image',
    'gemini-3-pro-image-preview',
  ];

  final String apiKey;
  final String fastModel;
  final String writerModel;
  final String imageModel;
  final bool pauseBetweenSteps;
  final int tokenBudgetLimit;
  final List<String> discoveredModels;

  const GeminiConfig({
    this.apiKey = '',
    this.fastModel = 'gemini-3.5-flash-lite',
    this.writerModel = 'gemini-3.8-flash',
    this.imageModel = 'gemini-3.1-flash-lite-image',
    this.pauseBetweenSteps = true,
    this.tokenBudgetLimit = 100000,
    this.discoveredModels = const [],
  });

  bool get hasApiKey => apiKey.trim().length >= 16;

  GeminiConfig copyWith({
    String? apiKey,
    String? fastModel,
    String? writerModel,
    String? imageModel,
    bool? pauseBetweenSteps,
    int? tokenBudgetLimit,
    List<String>? discoveredModels,
  }) {
    return GeminiConfig(
      apiKey: apiKey ?? this.apiKey,
      fastModel: fastModel ?? this.fastModel,
      writerModel: writerModel ?? this.writerModel,
      imageModel: imageModel ?? this.imageModel,
      pauseBetweenSteps: pauseBetweenSteps ?? this.pauseBetweenSteps,
      tokenBudgetLimit: tokenBudgetLimit ?? this.tokenBudgetLimit,
      discoveredModels: discoveredModels ?? this.discoveredModels,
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
}
