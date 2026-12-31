import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/agent_models.dart';
import '../models/storyboard_models.dart';

class GeminiJsonResult {
  final dynamic data;
  final String rawText;
  final TokenUsage usage;
  final String modelUsed;

  const GeminiJsonResult({
    required this.data,
    required this.rawText,
    required this.usage,
    this.modelUsed = '',
  });
}

class GeminiImageResult {
  final Uint8List bytes;
  final String mimeType;
  final String extension;
  final TokenUsage usage;
  final String caption;

  const GeminiImageResult({
    required this.bytes,
    required this.mimeType,
    required this.extension,
    required this.usage,
    this.caption = '',
  });
}

class GeminiReferenceImage {
  final String label;
  final String imageUrl;
  final bool isStyleReference;

  const GeminiReferenceImage({
    required this.label,
    required this.imageUrl,
    this.isStyleReference = false,
  });
}

class GeminiService {
  static const _kApiKey = 'storyframe_gemini_api_key';
  static const _kFastModel = 'storyframe_gemini_fast_model';
  static const _kWriterModel = 'storyframe_gemini_writer_model';
  static const _kImageModel = 'storyframe_gemini_image_model';
  static const _kPauseSteps = 'storyframe_gemini_pause_steps';
  static const _kTokenLimit = 'storyframe_gemini_token_limit';
  static const _kDiscoveredModels = 'storyframe_gemini_discovered_models';
  static const _kProfilesJson = 'storyframe_ai_profiles_v1';
  static const _kStageRoutesJson = 'storyframe_ai_stage_routes_v1';

  GeminiConfig _config = const GeminiConfig();
  GeminiConfig get config => _config;
  bool get isConfigured => _config.hasApiKey;

  Future<GeminiConfig> loadConfig() async {
    final prefs = await SharedPreferences.getInstance();
    final apiKey = prefs.getString(_kApiKey) ?? '';
    final fast =
        prefs.getString(_kFastModel) ?? GeminiConfig.recommendedFastModels.first;
    final writer = prefs.getString(_kWriterModel) ??
        GeminiConfig.recommendedWriterModels.first;
    final img = prefs.getString(_kImageModel) ??
        GeminiConfig.recommendedImageModels.first;
    final pause = prefs.getBool(_kPauseSteps) ?? true;
    final limit = prefs.getInt(_kTokenLimit) ?? 100000;
    final discovered = prefs.getStringList(_kDiscoveredModels) ?? const [];

    List<AiApiProfile> profiles = [];
    final rawProfiles = prefs.getString(_kProfilesJson);
    if (rawProfiles != null && rawProfiles.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawProfiles);
        if (decoded is List) {
          profiles = decoded
              .whereType<Map<String, dynamic>>()
              .map(AiApiProfile.fromMap)
              .where((p) => p.id.isNotEmpty)
              .toList();
        }
      } catch (_) {}
    }

    final stageAssignments = <AgentStageId, AgentModelAssignment>{};
    final rawRoutes = prefs.getString(_kStageRoutesJson);
    if (rawRoutes != null && rawRoutes.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawRoutes);
        if (decoded is Map) {
          for (final entry in decoded.entries) {
            final stage = AgentStageId.values
                .where((s) => s.name == entry.key.toString())
                .firstOrNull;
            if (stage == null || entry.value is! Map<String, dynamic>) continue;
            stageAssignments[stage] = AgentModelAssignment.fromMap(
              entry.value as Map<String, dynamic>,
            );
          }
        }
      } catch (_) {}
    }

    // Automatic seamless migration from single legacy Gemini API Key
    if (profiles.isEmpty && apiKey.trim().isNotEmpty) {
      final primary = AiApiProfile(
        id: 'gemini_primary',
        name: 'Gemini Principal',
        provider: AiProviderType.gemini,
        apiKey: apiKey.trim(),
        notes: 'Migrado automáticamente desde tu configuración previa',
        discoveredModels: discovered,
      );
      profiles = [primary];
      for (final stage in AgentStageId.values) {
        final m = switch (stage) {
          AgentStageId.ideator || AgentStageId.critic => fast,
          AgentStageId.screenwriter ||
          AgentStageId.storyboardDirector =>
            writer,
          AgentStageId.keyframeArtist => img,
        };
        stageAssignments[stage] = AgentModelAssignment(
          profileId: primary.id,
          model: m,
        );
      }
    }

    _config = GeminiConfig(
      apiKey: apiKey,
      fastModel: fast,
      writerModel: writer,
      imageModel: img,
      pauseBetweenSteps: pause,
      tokenBudgetLimit: limit,
      discoveredModels: discovered,
      profiles: profiles,
      stageAssignments: stageAssignments,
    );
    return _config;
  }

  Future<void> saveConfig(GeminiConfig next) async {
    // Keep legacy apiKey synced with first Gemini profile for backwards compatibility
    final firstGemini = next.profiles
        .where((p) => p.provider == AiProviderType.gemini && p.hasApiKey)
        .firstOrNull;
    final syncedLegacyKey = next.apiKey.trim().isNotEmpty
        ? next.apiKey.trim()
        : (firstGemini?.apiKey.trim() ?? '');

    final normalized = next.copyWith(apiKey: syncedLegacyKey);
    _config = normalized;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kApiKey, normalized.apiKey.trim());
    await prefs.setString(_kFastModel, normalized.fastModel.trim());
    await prefs.setString(_kWriterModel, normalized.writerModel.trim());
    await prefs.setString(_kImageModel, normalized.imageModel.trim());
    await prefs.setBool(_kPauseSteps, normalized.pauseBetweenSteps);
    await prefs.setInt(_kTokenLimit, normalized.tokenBudgetLimit);
    await prefs.setStringList(_kDiscoveredModels, normalized.discoveredModels);
    await prefs.setString(
      _kProfilesJson,
      jsonEncode(normalized.profiles.map((p) => p.toMap()).toList()),
    );
    await prefs.setString(
      _kStageRoutesJson,
      jsonEncode({
        for (final entry in normalized.stageAssignments.entries)
          entry.key.name: entry.value.toMap(),
      }),
    );
  }

  // ---------------------------------------------------------------------------
  // TEST CONNECTION & DISCOVER LIVE MODELS FOR ANY API PROFILE
  // ---------------------------------------------------------------------------
  Future<List<String>> testAndListModels({String? apiKeyOverride}) async {
    final key = (apiKeyOverride ?? _config.apiKey).trim();
    return testAndListModelsForProfile(
      AiApiProfile(
        id: 'test',
        name: 'Gemini',
        provider: AiProviderType.gemini,
        apiKey: key,
      ),
    );
  }

  Future<List<String>> testAndListModelsForProfile(AiApiProfile profile) async {
    final key = profile.apiKey.trim();
    if (key.length < 8) {
      throw Exception('Ingresa una API Key válida para "${profile.name}".');
    }

    switch (profile.provider) {
      case AiProviderType.gemini:
        final uri = Uri.parse('${profile.effectiveBaseUrl}/models?pageSize=100');
        final resp = await http
            .get(
              uri,
              headers: {
                'x-goog-api-key': key,
                'Accept': 'application/json',
              },
            )
            .timeout(const Duration(seconds: 25));

        if (resp.statusCode != 200) {
          throw Exception(_extractApiError(resp.body, resp.statusCode));
        }

        final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
        final rawModels = (decoded['models'] as List?) ?? const [];
        final names = <String>[];
        for (final item in rawModels) {
          if (item is! Map<String, dynamic>) continue;
          final methods =
              (item['supportedGenerationMethods'] as List?) ?? const [];
          if (!methods.contains('generateContent') &&
              !methods.contains('predict')) {
            continue;
          }
          final fullName = (item['name'] ?? '').toString();
          final shortName = fullName.startsWith('models/')
              ? fullName.substring('models/'.length)
              : fullName;
          final lower = shortName.toLowerCase();
          if (lower.contains('gemini') ||
              lower.contains('banana') ||
              lower.contains('imagen')) {
            names.add(shortName);
          }
        }
        names.sort();
        return names;

      case AiProviderType.openAiCompatible:
        final uri = Uri.parse('${profile.effectiveBaseUrl}/models');
        final resp = await http
            .get(
              uri,
              headers: {
                'Authorization': 'Bearer $key',
                'Accept': 'application/json',
              },
            )
            .timeout(const Duration(seconds: 25));

        if (resp.statusCode != 200) {
          throw Exception(_extractApiError(resp.body, resp.statusCode));
        }
        final decoded = jsonDecode(resp.body);
        final list = decoded is Map<String, dynamic>
            ? (decoded['data'] as List?) ?? const []
            : const [];
        final names = <String>[];
        for (final item in list) {
          if (item is Map<String, dynamic> && item['id'] != null) {
            names.add(item['id'].toString());
          }
        }
        names.sort();
        return names;

      case AiProviderType.anthropic:
        final uri = Uri.parse('${profile.effectiveBaseUrl}/models');
        final resp = await http
            .get(
              uri,
              headers: {
                'x-api-key': key,
                'anthropic-version': '2023-06-01',
                'Accept': 'application/json',
              },
            )
            .timeout(const Duration(seconds: 25));

        if (resp.statusCode == 200) {
          final decoded = jsonDecode(resp.body);
          final list = decoded is Map<String, dynamic>
              ? (decoded['data'] as List?) ?? const []
              : const [];
          final names = <String>[];
          for (final item in list) {
            if (item is Map<String, dynamic> && item['id'] != null) {
              names.add(item['id'].toString());
            }
          }
          if (names.isNotEmpty) {
            names.sort();
            return names;
          }
          return GeminiConfig.recommendedAnthropicModels;
        }
        throw Exception(_extractApiError(resp.body, resp.statusCode));
    }
  }

  AiApiProfile _requireProfile(AiApiProfile? explicit) {
    if (explicit != null && explicit.hasApiKey) return explicit;
    final first = _config.configuredProfiles.firstOrNull;
    if (first != null) return first;
    if (_config.apiKey.trim().length >= 16) {
      return AiApiProfile(
        id: 'gemini_legacy',
        name: 'Gemini Principal',
        provider: AiProviderType.gemini,
        apiKey: _config.apiKey.trim(),
      );
    }
    throw Exception(
      'Configura al menos una API Key en el botón "APIs IA" antes de ejecutar los agentes.',
    );
  }

  // ---------------------------------------------------------------------------
  // STRICT JSON GENERATION (MULTI-PROVIDER: GEMINI, OPENAI-COMPAT, ANTHROPIC)
  // ---------------------------------------------------------------------------
  Future<GeminiJsonResult> generateJson({
    required String model,
    required String systemInstruction,
    required String userPrompt,
    double temperature = 0.65,
    AiApiProfile? profile,
  }) async {
    final resolvedProfile = _requireProfile(profile);
    switch (resolvedProfile.provider) {
      case AiProviderType.gemini:
        return _generateJsonGemini(
          profile: resolvedProfile,
          model: model,
          systemInstruction: systemInstruction,
          userPrompt: userPrompt,
          temperature: temperature,
        );
      case AiProviderType.openAiCompatible:
        return _generateJsonOpenAiCompatible(
          profile: resolvedProfile,
          model: model,
          systemInstruction: systemInstruction,
          userPrompt: userPrompt,
          temperature: temperature,
        );
      case AiProviderType.anthropic:
        return _generateJsonAnthropic(
          profile: resolvedProfile,
          model: model,
          systemInstruction: systemInstruction,
          userPrompt: userPrompt,
          temperature: temperature,
        );
    }
  }

  static List<String> buildGeminiTextFallbacks(
    AiApiProfile profile,
    String primaryModel,
  ) {
    final cleanPrimary = primaryModel.trim().replaceFirst('models/', '');
    final result = <String>[if (cleanPrimary.isNotEmpty) cleanPrimary];

    bool isUsableTextModel(String m) {
      final low = m.toLowerCase();
      if (!low.startsWith('gemini-')) return false;
      if (low.contains('image') ||
          low.contains('imagen') ||
          low.contains('veo') ||
          low.contains('embedding') ||
          low.contains('tts') ||
          low.contains('live') ||
          low.contains('banana') ||
          low.contains('lyria') ||
          low.contains('aqa') ||
          low.contains('robotics') ||
          low.contains('computer-use')) {
        return false;
      }
      return true;
    }

    // Known real Gemini text models ordered by speed & high Free Tier stability
    const preferredOrder = <String>[
      'gemini-3.5-flash-lite',
      'gemini-2.5-flash',
      'gemini-2.5-flash-lite',
      'gemini-3.8-flash',
      'gemini-2.5-pro',
    ];

    final discoveredClean = profile.discoveredModels
        .map((m) => m.trim().replaceFirst('models/', ''))
        .where(isUsableTextModel)
        .toList();

    // 1) If the profile has discovered live models, prioritize known reliable ones present there
    if (discoveredClean.isNotEmpty) {
      for (final m in preferredOrder) {
        if (discoveredClean.contains(m) && !result.contains(m)) {
          result.add(m);
        }
      }
      // Then any other fast flash/lite discovered models
      for (final m in discoveredClean) {
        final low = m.toLowerCase();
        if ((low.contains('flash') || low.contains('lite')) &&
            !result.contains(m)) {
          result.add(m);
        }
      }
    }

    // 2) Fill remaining fallback slots with known real Gemini text models
    for (final m in preferredOrder) {
      if (!result.contains(m)) result.add(m);
    }

    return result.take(5).toList();
  }

  Future<GeminiJsonResult> _generateJsonGemini({
    required AiApiProfile profile,
    required String model,
    required String systemInstruction,
    required String userPrompt,
    required double temperature,
  }) async {
    final key = profile.apiKey.trim();
    final candidatesModels = buildGeminiTextFallbacks(profile, model);
    final body = {
      'systemInstruction': {
        'parts': [
          {'text': systemInstruction},
        ],
      },
      'contents': [
        {
          'role': 'user',
          'parts': [
            {'text': userPrompt},
          ],
        },
      ],
      'generationConfig': {
        'temperature': temperature,
        'responseMimeType': 'application/json',
        'maxOutputTokens': 8192,
      },
    };
    final encodedBody = jsonEncode(body);

    Object? lastError;

    for (int mIdx = 0; mIdx < candidatesModels.length; mIdx++) {
      final candidateModel = candidatesModels[mIdx];
      final uri = Uri.parse(
        '${profile.effectiveBaseUrl}/models/$candidateModel:generateContent',
      );
      final maxAttempts = mIdx == 0 ? 2 : 1;

      for (int attempt = 0; attempt < maxAttempts; attempt++) {
        try {
          final resp = await http
              .post(
                uri,
                headers: {
                  'Content-Type': 'application/json',
                  'x-goog-api-key': key,
                },
                body: encodedBody,
              )
              .timeout(const Duration(seconds: 75));

          if (resp.statusCode == 200) {
            final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
            final usage = _parseUsage(decoded['usageMetadata']);
            final candidates = (decoded['candidates'] as List?) ?? const [];
            if (candidates.isEmpty) {
              throw Exception('Gemini no devolvió candidatos de respuesta.');
            }
            final first = candidates.first as Map<String, dynamic>;
            final content = first['content'] as Map<String, dynamic>?;
            final parts = (content?['parts'] as List?) ?? const [];

            final buffer = StringBuffer();
            for (final part in parts) {
              if (part is Map<String, dynamic>) {
                if (part['thought'] == true) continue;
                final text = part['text'];
                if (text is String) buffer.write(text);
              }
            }

            final rawText = buffer.toString().trim();
            if (rawText.isEmpty) {
              throw Exception('Gemini devolvió una respuesta vacía.');
            }

            final parsedJson = _decodeLenientJson(rawText);
            return GeminiJsonResult(
              data: parsedJson,
              rawText: rawText,
              usage: usage,
              modelUsed: candidateModel,
            );
          }

          final code = resp.statusCode;
          lastError = Exception(_extractApiError(resp.body, code));

          // Non-recoverable auth / bad request errors should fail fast
          if (code == 400 || code == 401 || code == 403) {
            if (mIdx == 0 && code == 403 && candidatesModels.length > 1) {
              // Model-specific 403 (e.g. paid-only model on free tier): try fallback!
              break;
            }
            throw lastError;
          }

          // Model not found (404) -> jump straight to next fallback model
          if (code == 404) break;

          // Transient high-demand (503/429/500/502/504): retry once then fallback
          final isTransient =
              code == 503 || code == 429 || code == 500 || code == 502 || code == 504;
          if (!isTransient) throw lastError;

          if (attempt + 1 < maxAttempts) {
            await Future.delayed(Duration(seconds: 2 * (attempt + 1)));
          }
        } on TimeoutException catch (e) {
          lastError = TimeoutException(
            'Tiempo agotado (75s) esperando a $candidateModel. Reintentando con modelo más rápido...',
            e.duration,
          );
          if (attempt + 1 < maxAttempts) {
            await Future.delayed(const Duration(seconds: 2));
          }
        }
      }
    }

    throw lastError ?? Exception('Error desconocido al consultar Gemini API.');
  }

  Future<GeminiJsonResult> _generateJsonOpenAiCompatible({
    required AiApiProfile profile,
    required String model,
    required String systemInstruction,
    required String userPrompt,
    required double temperature,
  }) async {
    final key = profile.apiKey.trim();
    final uri = Uri.parse('${profile.effectiveBaseUrl}/chat/completions');

    Future<http.Response> send({required bool withJsonFormat}) {
      final body = <String, dynamic>{
        'model': model.trim(),
        'temperature': temperature,
        'messages': [
          {'role': 'system', 'content': systemInstruction},
          {'role': 'user', 'content': userPrompt},
        ],
        if (withJsonFormat) 'response_format': {'type': 'json_object'},
      };
      return http
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $key',
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 120));
    }

    late http.Response resp;
    bool useJsonFormat = true;
    for (int attempt = 0; attempt < 3; attempt++) {
      resp = await send(withJsonFormat: useJsonFormat);
      if (resp.statusCode == 400 &&
          useJsonFormat &&
          resp.body.toLowerCase().contains('response_format')) {
        useJsonFormat = false;
        resp = await send(withJsonFormat: false);
      }
      if (resp.statusCode == 200) break;
      final isTransient = resp.statusCode == 503 || resp.statusCode == 429;
      if (!isTransient || attempt == 2) break;
      await Future.delayed(Duration(seconds: 2 * (attempt + 1)));
    }

    if (resp.statusCode != 200) {
      throw Exception(_extractApiError(resp.body, resp.statusCode));
    }

    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    final rawUsage = decoded['usage'];
    final usage = rawUsage is Map<String, dynamic>
        ? TokenUsage(
            inputTokens: (rawUsage['prompt_tokens'] as num?)?.toInt() ?? 0,
            outputTokens: (rawUsage['completion_tokens'] as num?)?.toInt() ?? 0,
          )
        : const TokenUsage();

    final choices = (decoded['choices'] as List?) ?? const [];
    if (choices.isEmpty) {
      throw Exception('${profile.name} no devolvió respuesta.');
    }
    final message = (choices.first as Map<String, dynamic>)['message']
        as Map<String, dynamic>?;
    final rawText = (message?['content'] ?? '').toString().trim();
    if (rawText.isEmpty) {
      throw Exception('${profile.name} devolvió una respuesta vacía.');
    }
    final parsedJson = _decodeLenientJson(rawText);
    return GeminiJsonResult(data: parsedJson, rawText: rawText, usage: usage);
  }

  Future<GeminiJsonResult> _generateJsonAnthropic({
    required AiApiProfile profile,
    required String model,
    required String systemInstruction,
    required String userPrompt,
    required double temperature,
  }) async {
    final key = profile.apiKey.trim();
    final uri = Uri.parse('${profile.effectiveBaseUrl}/messages');
    final body = {
      'model': model.trim(),
      'max_tokens': 4096,
      'temperature': temperature,
      'system': systemInstruction,
      'messages': [
        {'role': 'user', 'content': userPrompt},
      ],
    };

    late http.Response resp;
    for (int attempt = 0; attempt < 3; attempt++) {
      resp = await http
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'x-api-key': key,
              'anthropic-version': '2023-06-01',
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 120));

      if (resp.statusCode == 200) break;
      final isTransient = resp.statusCode == 529 ||
          resp.statusCode == 503 ||
          resp.statusCode == 429;
      if (!isTransient || attempt == 2) break;
      await Future.delayed(Duration(seconds: 2 * (attempt + 1)));
    }

    if (resp.statusCode != 200) {
      throw Exception(_extractApiError(resp.body, resp.statusCode));
    }

    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    final rawUsage = decoded['usage'];
    final usage = rawUsage is Map<String, dynamic>
        ? TokenUsage(
            inputTokens: (rawUsage['input_tokens'] as num?)?.toInt() ?? 0,
            outputTokens: (rawUsage['output_tokens'] as num?)?.toInt() ?? 0,
          )
        : const TokenUsage();

    final contentList = (decoded['content'] as List?) ?? const [];
    final buf = StringBuffer();
    for (final block in contentList) {
      if (block is Map<String, dynamic> && block['text'] is String) {
        buf.write(block['text']);
      }
    }
    final rawText = buf.toString().trim();
    if (rawText.isEmpty) {
      throw Exception('${profile.name} devolvió una respuesta vacía.');
    }
    final parsedJson = _decodeLenientJson(rawText);
    return GeminiJsonResult(data: parsedJson, rawText: rawText, usage: usage);
  }

  // ---------------------------------------------------------------------------
  // MULTIMODAL KEYFRAME IMAGE GENERATION (GEMINI NANO BANANA + OPENAI IMAGES)
  // ---------------------------------------------------------------------------
  Future<GeminiImageResult> generateKeyframeImage({
    required String model,
    required String prompt,
    required String aspectRatio,
    List<GeminiReferenceImage> referenceImages = const [],
    AiApiProfile? profile,
  }) async {
    final resolvedProfile = _requireProfile(profile);

    if (resolvedProfile.provider == AiProviderType.anthropic) {
      throw Exception(
        'Anthropic Claude no genera imágenes directamente. En "APIs IA → Rutas por Agente", asigna al Agente 5 un perfil de Google Gemini (Nano Banana) o OpenAI Images.',
      );
    }

    if (resolvedProfile.provider == AiProviderType.openAiCompatible) {
      return _generateImageOpenAiCompatible(
        profile: resolvedProfile,
        model: model,
        prompt: prompt,
        aspectRatio: aspectRatio,
      );
    }

    final key = resolvedProfile.apiKey.trim();
    final parts = <Map<String, dynamic>>[];

    // Attach up to 4 visual references (Style Ref + Turnaround Sheets 360° + Location ref)
    int attachedCount = 0;
    for (final ref in referenceImages) {
      if (attachedCount >= 4) break;
      final inline = await _resolveImageAsInlineData(ref.imageUrl);
      if (inline != null) {
        final caption = ref.isStyleReference
            ? 'IMAGEN DE REFERENCIA DE ESTILO VISUAL (${ref.label}): replica ÚNICAMENTE el estilo artístico, acabado de materiales, texturas, iluminación y paleta cromática de esta imagen (NO copies literalmente los personajes ni la composición de esta imagen; usa la acción y personajes indicados en el prompt):'
            : 'IMAGEN DE REFERENCIA BASE (${ref.label}): representa el ESTADO BASE / IDENTIDAD CANÓNICA. Mantén reconocible su rostro, silueta, proporciones y estilo, pero aplica fielmente cualquier MODIFICADOR TEMPORAL indicado en la escena (ej. suciedad, envejecimiento, disfraz, heridas, clima o efectos):';
        parts.add({'text': caption});
        parts.add({'inlineData': inline});
        attachedCount++;
      }
    }

    parts.add({'text': prompt});

    final cleanModel = model.trim().replaceFirst('models/', '');
    final uri = Uri.parse(
      '${resolvedProfile.effectiveBaseUrl}/models/$cleanModel:generateContent',
    );

    Future<http.Response> sendReq({required bool includeImageConfig}) {
      final genConfig = <String, dynamic>{
        'responseModalities': ['TEXT', 'IMAGE'],
      };
      if (includeImageConfig &&
          const ['1:1', '16:9', '9:16', '4:3', '3:4', '21:9']
              .contains(aspectRatio)) {
        genConfig['imageConfig'] = {'aspectRatio': aspectRatio};
      }
      return http
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'x-goog-api-key': key,
            },
            body: jsonEncode({
              'contents': [
                {'role': 'user', 'parts': parts},
              ],
              'generationConfig': genConfig,
            }),
          )
          .timeout(const Duration(seconds: 120));
    }

    late http.Response resp;
    bool useImgCfg = true;
    for (int attempt = 0; attempt < 3; attempt++) {
      resp = await sendReq(includeImageConfig: useImgCfg);
      if (resp.statusCode == 400 &&
          useImgCfg &&
          resp.body.toLowerCase().contains('imageconfig')) {
        useImgCfg = false;
        resp = await sendReq(includeImageConfig: false);
      }
      if (resp.statusCode == 200) break;
      final isTransient = resp.statusCode == 503 || resp.statusCode == 429;
      if (!isTransient || attempt == 2) break;
      await Future.delayed(Duration(seconds: 2 * (attempt + 1)));
    }

    if (resp.statusCode != 200) {
      throw Exception(_extractApiError(resp.body, resp.statusCode));
    }

    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    final usage = _parseUsage(decoded['usageMetadata']);
    final candidates = (decoded['candidates'] as List?) ?? const [];
    if (candidates.isEmpty) {
      throw Exception('El modelo visual no devolvió ninguna imagen.');
    }

    final first = candidates.first as Map<String, dynamic>;
    final content = first['content'] as Map<String, dynamic>?;
    final respParts = (content?['parts'] as List?) ?? const [];

    String? base64Img;
    String mime = 'image/png';
    final captionBuf = StringBuffer();

    for (final p in respParts) {
      if (p is! Map<String, dynamic>) continue;
      if (p['thought'] == true) continue;
      final inline =
          (p['inlineData'] ?? p['inline_data']) as Map<String, dynamic>?;
      if (inline != null && inline['data'] is String) {
        base64Img = inline['data'] as String;
        mime = (inline['mimeType'] ?? inline['mime_type'] ?? 'image/png')
            .toString();
      } else if (p['text'] is String) {
        captionBuf.write(p['text']);
      }
    }

    if (base64Img == null || base64Img.isEmpty) {
      throw Exception(
        'El modelo "$cleanModel" respondió texto sin imagen. Verifica usar un modelo de imagen Nano Banana (ej. gemini-nano-banana-3, gemini-3.1-flash-lite-image o gemini-2.5-flash-image).',
      );
    }

    final bytes = base64Decode(base64Img);
    final ext = mime.contains('jpeg') || mime.contains('jpg')
        ? 'jpg'
        : (mime.contains('webp') ? 'webp' : 'png');

    return GeminiImageResult(
      bytes: bytes,
      mimeType: mime,
      extension: ext,
      usage: usage,
      caption: captionBuf.toString().trim(),
    );
  }

  Future<GeminiImageResult> _generateImageOpenAiCompatible({
    required AiApiProfile profile,
    required String model,
    required String prompt,
    required String aspectRatio,
  }) async {
    final key = profile.apiKey.trim();
    final uri = Uri.parse('${profile.effectiveBaseUrl}/images/generations');
    final size = switch (aspectRatio) {
      '9:16' || '3:4' => '1024x1536',
      '1:1' => '1024x1024',
      _ => '1536x1024',
    };
    final body = {
      'model': model.trim(),
      'prompt': prompt,
      'size': size,
      'n': 1,
    };
    final resp = await http
        .post(
          uri,
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $key',
          },
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 120));

    if (resp.statusCode != 200) {
      throw Exception(_extractApiError(resp.body, resp.statusCode));
    }
    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    final dataList = (decoded['data'] as List?) ?? const [];
    if (dataList.isEmpty || dataList.first is! Map<String, dynamic>) {
      throw Exception('${profile.name} no devolvió ninguna imagen.');
    }
    final item = dataList.first as Map<String, dynamic>;
    Uint8List? bytes;
    if (item['b64_json'] is String && (item['b64_json'] as String).isNotEmpty) {
      bytes = base64Decode(item['b64_json'] as String);
    } else if (item['url'] is String && (item['url'] as String).isNotEmpty) {
      final dl = await http
          .get(Uri.parse(item['url'] as String))
          .timeout(const Duration(seconds: 30));
      if (dl.statusCode == 200 && dl.bodyBytes.isNotEmpty) {
        bytes = dl.bodyBytes;
      }
    }
    if (bytes == null || bytes.isEmpty) {
      throw Exception('No se pudo descargar la imagen generada por ${profile.name}.');
    }
    return GeminiImageResult(
      bytes: bytes,
      mimeType: 'image/png',
      extension: 'png',
      usage: const TokenUsage(),
      caption: (item['revised_prompt'] ?? '').toString(),
    );
  }

  // ---------------------------------------------------------------------------
  // 3-LAYER COMPACT CONTEXT BUILDERS (ANTI-HALLUCINATION + LOW TOKENS)
  // ---------------------------------------------------------------------------

  /// Layer 1: Ultra-compact Project Bible (~250–450 tokens)
  static String buildCompactBible(StoryboardProject project) {
    final b = StringBuffer();
    b.writeln('PROYECTO: ${project.title}');
    if (project.visualStyle.trim().isNotEmpty) {
      b.writeln('ESTILO VISUAL: ${project.visualStyle.trim()}');
    }
    if (project.colorPalette.trim().isNotEmpty) {
      b.writeln('PALETA: ${project.colorPalette.trim()}');
    }
    if (project.narrativeStyleGuide.trim().isNotEmpty) {
      b.writeln('ESTILO NARRATIVO EPISÓDICO: ${project.narrativeStyleGuide.trim()}');
    }
    b.writeln(
      'ESTRUCTURA OBJETIVO: ${project.defaultActCount} actos · Duración meta: ${project.targetEpisodeDurationSec.round()}s · Aspecto base: ${project.defaultAspectRatio}',
    );
    if (project.globalConsistencyRules.trim().isNotEmpty) {
      b.writeln('REGLAS ANTI-ALUCINACIÓN: ${project.globalConsistencyRules.trim()}');
    }
    if (project.directorNotes.trim().isNotEmpty) {
      b.writeln('DIRECCIÓN, RITMO Y SONIDO: ${project.directorNotes.trim()}');
    }

    if (project.characters.isNotEmpty) {
      b.writeln(
          'PERSONAJES — ESTADO BASE CANÓNICO (referencia neutra; puede adaptarse temporalmente si la trama exige suciedad, vejez, disfraz, golpes o efectos y volver a su estado base después):');
      for (final c in project.characters) {
        final tag = c.triggerTag.isNotEmpty ? ' [${c.triggerTag}]' : '';
        final pers = c.personalityNotes.trim().isNotEmpty
            ? ' · Personalidad/Lore: ${c.personalityNotes.trim()}'
            : '';
        final mut = c.mutableTraitsHint.trim().isNotEmpty
            ? ' · Adaptabilidad por trama: ${c.mutableTraitsHint.trim()}'
            : '';
        b.writeln(
          '- id="${c.id}" | ${c.name}$tag (${c.role}) · Estado base: ${c.appearancePrompt}$pers$mut',
        );
      }
    }
    if (project.locations.isNotEmpty) {
      b.writeln('ESCENARIOS (ID | Nombre | Visual):');
      for (final l in project.locations) {
        b.writeln(
          '- id="${l.id}" | ${l.name}: ${l.visualDescription}${l.lightingMood.isNotEmpty ? " · Luz: ${l.lightingMood}" : ""}',
        );
      }
    }
    if (project.props.isNotEmpty) {
      b.writeln('OBJETOS/PROPS (ID | Nombre):');
      for (final p in project.props) {
        b.writeln('- id="${p.id}" | ${p.name}: ${p.visualDescription}');
      }
    }
    final activeCps = project.activeCatchphrases;
    if (activeCps.isNotEmpty) {
      b.writeln(
          'IDENTIDAD VERBAL (MULETILLAS, FÓRMULAS Y GAGS — adapta los [huecos] al capítulo sin sonar repetitivo):');
      for (final cp in activeCps) {
        final ch = cp.characterId != null
            ? project.findCharacter(cp.characterId!)
            : null;
        final reqTag =
            cp.isRequiredPerEpisode ? 'OBLIGATORIA mín. 1 escena' : 'Opcional/Rotativa';
        final who = ch != null ? ' · ${ch.name}' : '';
        final note = cp.usageNote.isNotEmpty ? ' · Tono: ${cp.usageNote}' : '';
        b.writeln('- [$reqTag | ${cp.category}$who] «${cp.phrase}»$note');
      }
    }
    final activeFormulas = project.activeViralFormulas;
    if (activeFormulas.isNotEmpty) {
      b.writeln(
          'FÓRMULAS VIRALES ACTIVAS (ESTRUCTURA OBLIGATORIA PARA LOS AGENTES):');
      for (final f in activeFormulas) {
        b.writeln('- FÓRMULA: ${f.name}');
        if (f.openingHook.trim().isNotEmpty) {
          b.writeln('  · Gancho / Apertura: «${f.openingHook.trim()}»');
        }
        if (f.parts.isNotEmpty) {
          final partsLine = f.parts
              .map((p) => p.description.trim().isNotEmpty
                  ? '${p.label}: ${p.description.trim()}'
                  : p.label)
              .join(' | ');
          b.writeln('  · Bloques obligatorios: $partsLine');
        }
        if (f.pacingAndRules.trim().isNotEmpty) {
          b.writeln('  · Reglas de ritmo: ${f.pacingAndRules.trim()}');
        }
      }
    }
    final activeInsp = project.activeInspirations;
    if (activeInsp.isNotEmpty) {
      b.writeln(
          'INSPIRACIONES Y REFERENTES (ADOPTA SU RITMO, ENERGÍA Y TONO SIN COPIAR PERSONAJES NI MARCAS):');
      for (final ins in activeInsp) {
        b.writeln('- [${ins.category}] ${ins.title}');
        if (ins.pacingNotes.trim().isNotEmpty) {
          b.writeln('  · Ritmo y energía: ${ins.pacingNotes.trim()}');
        }
        if (ins.toneAndWorldNotes.trim().isNotEmpty) {
          b.writeln('  · Tono, humor y mundo: ${ins.toneAndWorldNotes.trim()}');
        }
        if (ins.avoidNotes.trim().isNotEmpty) {
          b.writeln('  · Originalidad (NO copiar): ${ins.avoidNotes.trim()}');
        }
      }
    }
    return b.toString().trim();
  }

  /// Layer 2: Compact Rolling Memory of Previous Episodes (NOT full scripts!)
  static String buildRollingEpisodesMemory(
    StoryboardProject project,
    StoryEpisode currentEpisode,
  ) {
    final prevEps = project.episodes
        .where((e) =>
            e.id != currentEpisode.id &&
            e.episodeNumber < currentEpisode.episodeNumber)
        .toList()
      ..sort((a, b) => a.episodeNumber.compareTo(b.episodeNumber));

    if (prevEps.isEmpty) {
      return 'Sin episodios previos (este es el primer episodio / piloto).';
    }

    final b = StringBuffer();
    b.writeln('MEMORIA COMPACTA DE EPISODIOS ANTERIORES:');
    for (final ep in prevEps) {
      final summary = ep.continuitySummary.trim().isNotEmpty
          ? ep.continuitySummary.trim()
          : (ep.synopsis.trim().isNotEmpty
              ? ep.synopsis.trim()
              : 'Sin resumen registrado.');
      b.writeln('- Ep.${ep.episodeNumber} "${ep.title}": $summary');
    }
    return b.toString().trim();
  }

  // ---------------------------------------------------------------------------
  // INTERNAL HELPERS
  // ---------------------------------------------------------------------------
  Future<Map<String, dynamic>?> _resolveImageAsInlineData(String url) async {
    if (url.startsWith('data:image/')) {
      final comma = url.indexOf(',');
      if (comma <= 0) return null;
      final header = url.substring(5, comma); // e.g. image/png;base64
      final mime = header.split(';').first;
      final b64 = url.substring(comma + 1);
      return {'mimeType': mime, 'data': b64};
    }
    if (url.startsWith('http://') || url.startsWith('https://')) {
      try {
        final resp =
            await http.get(Uri.parse(url)).timeout(const Duration(seconds: 20));
        if (resp.statusCode == 200 && resp.bodyBytes.isNotEmpty) {
          final ct = resp.headers['content-type'] ?? 'image/png';
          final mime = ct.split(';').first.trim();
          return {
            'mimeType': mime.startsWith('image/') ? mime : 'image/png',
            'data': base64Encode(resp.bodyBytes),
          };
        }
      } catch (_) {}
    }
    return null;
  }

  TokenUsage _parseUsage(dynamic raw) {
    if (raw is! Map<String, dynamic>) return const TokenUsage();
    return TokenUsage(
      inputTokens: (raw['promptTokenCount'] as num?)?.toInt() ?? 0,
      outputTokens: (raw['candidatesTokenCount'] as num?)?.toInt() ?? 0,
      cachedTokens: (raw['cachedContentTokenCount'] as num?)?.toInt() ?? 0,
    );
  }

  dynamic _decodeLenientJson(String raw) {
    var cleaned = raw.trim();
    if (cleaned.startsWith('```')) {
      final firstNewline = cleaned.indexOf('\n');
      if (firstNewline > 0) {
        cleaned = cleaned.substring(firstNewline + 1);
      }
      if (cleaned.endsWith('```')) {
        cleaned = cleaned.substring(0, cleaned.length - 3);
      }
      cleaned = cleaned.trim();
    }
    return jsonDecode(cleaned);
  }

  String _extractApiError(String body, int statusCode) {
    try {
      final map = jsonDecode(body);
      if (map is Map<String, dynamic> && map['error'] is Map<String, dynamic>) {
        final msg = map['error']['message']?.toString();
        if (msg != null && msg.isNotEmpty) {
          return 'Gemini API ($statusCode): $msg';
        }
      }
    } catch (_) {}
    return 'Gemini API devolvió error HTTP $statusCode.';
  }
}
