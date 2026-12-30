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

  const GeminiJsonResult({
    required this.data,
    required this.rawText,
    required this.usage,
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
  static const _baseUrl = 'https://generativelanguage.googleapis.com/v1beta';

  static const _kApiKey = 'storyframe_gemini_api_key';
  static const _kFastModel = 'storyframe_gemini_fast_model';
  static const _kWriterModel = 'storyframe_gemini_writer_model';
  static const _kImageModel = 'storyframe_gemini_image_model';
  static const _kPauseSteps = 'storyframe_gemini_pause_steps';
  static const _kTokenLimit = 'storyframe_gemini_token_limit';
  static const _kDiscoveredModels = 'storyframe_gemini_discovered_models';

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

    _config = GeminiConfig(
      apiKey: apiKey,
      fastModel: fast,
      writerModel: writer,
      imageModel: img,
      pauseBetweenSteps: pause,
      tokenBudgetLimit: limit,
      discoveredModels: discovered,
    );
    return _config;
  }

  Future<void> saveConfig(GeminiConfig next) async {
    _config = next;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kApiKey, next.apiKey.trim());
    await prefs.setString(_kFastModel, next.fastModel.trim());
    await prefs.setString(_kWriterModel, next.writerModel.trim());
    await prefs.setString(_kImageModel, next.imageModel.trim());
    await prefs.setBool(_kPauseSteps, next.pauseBetweenSteps);
    await prefs.setInt(_kTokenLimit, next.tokenBudgetLimit);
    await prefs.setStringList(_kDiscoveredModels, next.discoveredModels);
  }

  // ---------------------------------------------------------------------------
  // TEST CONNECTION & DISCOVER LIVE MODELS ON USER'S API KEY
  // ---------------------------------------------------------------------------
  Future<List<String>> testAndListModels({String? apiKeyOverride}) async {
    final key = (apiKeyOverride ?? _config.apiKey).trim();
    if (key.length < 16) {
      throw Exception('Ingresa una Gemini API Key válida de Google AI Studio.');
    }

    final uri = Uri.parse('$_baseUrl/models?pageSize=100');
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
      final methods = (item['supportedGenerationMethods'] as List?) ?? const [];
      if (!methods.contains('generateContent')) continue;
      final fullName = (item['name'] ?? '').toString();
      final shortName = fullName.startsWith('models/')
          ? fullName.substring('models/'.length)
          : fullName;
      if (shortName.contains('gemini')) {
        names.add(shortName);
      }
    }
    names.sort();
    return names;
  }

  // ---------------------------------------------------------------------------
  // STRICT JSON GENERATION (LOW TOKENS, ZERO CHIT-CHAT)
  // ---------------------------------------------------------------------------
  Future<GeminiJsonResult> generateJson({
    required String model,
    required String systemInstruction,
    required String userPrompt,
    double temperature = 0.65,
  }) async {
    final key = _config.apiKey.trim();
    if (key.length < 16) {
      throw Exception(
        'Configura tu Gemini API Key primero en el botón "Gemini API".',
      );
    }

    final cleanModel = model.trim().replaceFirst('models/', '');
    final uri = Uri.parse('$_baseUrl/models/$cleanModel:generateContent');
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
      },
    };

    late http.Response resp;
    for (int attempt = 0; attempt < 3; attempt++) {
      resp = await http
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'x-goog-api-key': key,
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 120));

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
    return GeminiJsonResult(data: parsedJson, rawText: rawText, usage: usage);
  }

  // ---------------------------------------------------------------------------
  // MULTIMODAL KEYFRAME IMAGE GENERATION (WITH TURNAROUND 360° REFERENCES)
  // ---------------------------------------------------------------------------
  Future<GeminiImageResult> generateKeyframeImage({
    required String model,
    required String prompt,
    required String aspectRatio,
    List<GeminiReferenceImage> referenceImages = const [],
  }) async {
    final key = _config.apiKey.trim();
    if (key.length < 16) {
      throw Exception(
        'Configura tu Gemini API Key primero en el botón "Gemini API".',
      );
    }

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
    final uri = Uri.parse('$_baseUrl/models/$cleanModel:generateContent');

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

    var resp = await sendReq(includeImageConfig: true);
    if (resp.statusCode == 400 &&
        resp.body.toLowerCase().contains('imageconfig')) {
      resp = await sendReq(includeImageConfig: false);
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
      final inline = (p['inlineData'] ?? p['inline_data']) as Map<String, dynamic>?;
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
        'El modelo "$cleanModel" respondió texto sin imagen. Verifica usar un modelo de imagen como gemini-3.1-flash-lite-image, gemini-2.5-flash-image o gemini-3-pro-image-preview.',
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
