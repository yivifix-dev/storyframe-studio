import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/storyboard_models.dart';
import '../services/ai_prompt_assistant.dart';
import '../state/studio_controller.dart';
import 'procedural_sketch_art.dart';
import 'scene_script_ai_sheet.dart';

class ScriptAiView extends StatefulWidget {
  final StudioController controller;

  const ScriptAiView({super.key, required this.controller});

  @override
  State<ScriptAiView> createState() => _ScriptAiViewState();
}

class _ScriptAiViewState extends State<ScriptAiView> {
  AiPromptFormat _format = AiPromptFormat.geminiStyleApp;

  Future<void> _copyAndOpenGemini(
    BuildContext context,
    StoryboardProject proj,
    StoryEpisode ep,
    StoryScene scene,
    StoryScene? prev,
    String numStr,
  ) async {
    final geminiPrompt = AiPromptAssistant.buildMasterPrompt(
      project: proj,
      episode: ep,
      scene: scene,
      previousScene: prev,
      format: AiPromptFormat.geminiStyleApp,
    );
    await Clipboard.setData(ClipboardData(text: geminiPrompt));
    final uri = Uri.parse(proj.resolvedGeminiStyleUrl);
    await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!context.mounted) return;
    final tagLabel = proj.normalizedGeminiStyleHandle.isNotEmpty
        ? ' (${proj.normalizedGeminiStyleHandle})'
        : '';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Prompt de Escena #$numStr$tagLabel copiado. Pega con Ctrl+V en Gemini App.',
        ),
      ),
    );
  }

  Future<void> _pasteClipboardToScene(
    BuildContext context,
    StoryScene scene,
    String numStr,
  ) async {
    final ok = await widget.controller.pasteClipboardImageToScene(scene.id);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? '✅ Imagen pegada del portapapeles en Escena #$numStr.'
              : 'No se detectó una imagen en el portapapeles. En Gemini haz clic derecho → "Copiar imagen" y pulsa aquí.',
        ),
      ),
    );
  }

  Future<void> _startRelayQueue(
    BuildContext context, {
    String? startFromSceneId,
  }) async {
    final count = await widget.controller.startGeminiAppRelayQueue(
      onlyMissing: startFromSceneId == null,
      startFromSceneId: startFromSceneId,
      openGeminiWeb: true,
    );
    if (!context.mounted) return;
    if (count == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No hay escenas disponibles para iniciar la cola.'),
        ),
      );
    }
  }

  void _copyFullEpisodePrompts(BuildContext context) {
    final proj = widget.controller.activeProject;
    final ep = widget.controller.activeEpisode;
    final scenes = widget.controller.visibleScenes;
    final buf = StringBuffer();
    buf.writeln('##################################################');
    buf.writeln('PROYECTO: ${proj.title}');
    buf.writeln('EPISODIO ${ep.episodeNumber}: ${ep.title}');
    buf.writeln('DURACIÓN TOTAL: ${formatDurationShort(ep.totalDurationSec)}');
    buf.writeln('##################################################\n');

    for (int i = 0; i < scenes.length; i++) {
      final prev = i > 0 ? scenes[i - 1] : null;
      buf.writeln(AiPromptAssistant.buildMasterPrompt(
        project: proj,
        episode: ep,
        scene: scenes[i],
        previousScene: prev,
        format: _format,
      ));
      buf.writeln('\n--------------------------------------------------\n');
    }
    Clipboard.setData(ClipboardData(text: buf.toString()));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Paquete completo de ${scenes.length} escenas de "${ep.title}" copiado al portapapeles.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final proj = widget.controller.activeProject;
    final ep = widget.controller.activeEpisode;
    final scenes = widget.controller.visibleScenes;
    final cs = Theme.of(context).colorScheme;
    final styleTag = proj.normalizedGeminiStyleHandle;

    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          decoration: BoxDecoration(
            color: cs.surfaceContainerLowest,
            border: Border(bottom: BorderSide(color: cs.outlineVariant)),
          ),
          child: Wrap(
            spacing: 12,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Guión, Prompts IA y Paquete para Agentes — Ep. ${ep.episodeNumber}: ${ep.title}',
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                  ),
                  Text(
                    styleTag.isNotEmpty
                        ? 'Estilo Gemini App activo: $styleTag · Activa la Cola Rápida para copiar prompts y pegar imágenes en automático desde tu suscripción AI Pro.'
                        : 'Activa la Cola Rápida Gemini App (auto copiar/pegar) o cambia entre Imagen IA, Video IA y JSON.',
                    style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                  ),
                ],
              ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ChoiceChip(
                    key: const Key('chip_format_gemini_style'),
                    label: Text(
                      styleTag.isNotEmpty
                          ? 'Gemini $styleTag'
                          : 'Gemini @Estilo',
                      style: const TextStyle(fontSize: 12),
                    ),
                    selected: _format == AiPromptFormat.geminiStyleApp,
                    onSelected: (_) =>
                        setState(() => _format = AiPromptFormat.geminiStyleApp),
                  ),
                  ChoiceChip(
                    label: const Text('Imagen IA', style: TextStyle(fontSize: 12)),
                    selected: _format == AiPromptFormat.imageKeyframe,
                    onSelected: (_) =>
                        setState(() => _format = AiPromptFormat.imageKeyframe),
                  ),
                  ChoiceChip(
                    label: const Text('Video IA', style: TextStyle(fontSize: 12)),
                    selected: _format == AiPromptFormat.videoMotion,
                    onSelected: (_) =>
                        setState(() => _format = AiPromptFormat.videoMotion),
                  ),
                  ChoiceChip(
                    label:
                        const Text('Agente JSON', style: TextStyle(fontSize: 12)),
                    selected: _format == AiPromptFormat.aiAgentSpec,
                    onSelected: (_) =>
                        setState(() => _format = AiPromptFormat.aiAgentSpec),
                  ),
                  ChoiceChip(
                    key: const Key('chip_format_blender_3d'),
                    label: const Text('Blender 3D',
                        style: TextStyle(fontSize: 12)),
                    selected: _format == AiPromptFormat.blender3dSpec,
                    onSelected: (_) =>
                        setState(() => _format = AiPromptFormat.blender3dSpec),
                  ),
                  const SizedBox(width: 4),
                  FilledButton.icon(
                    key: const Key('btn_start_gemini_relay_queue'),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF059669),
                    ),
                    onPressed: scenes.isEmpty
                        ? null
                        : () => _startRelayQueue(context),
                    icon: const Icon(Icons.bolt_rounded, size: 17),
                    label: const Text('Cola Rápida Gemini (Auto Copiar/Pegar)'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed:
                        scenes.isEmpty ? null : () => _copyFullEpisodePrompts(context),
                    icon: const Icon(Icons.copy_all, size: 17),
                    label: const Text('Copiar todo el episodio'),
                  ),
                  OutlinedButton.icon(
                    onPressed: scenes.isEmpty
                        ? null
                        : () {
                            final jsonStr = widget.controller
                                .exportEpisodeBlenderManifestJson();
                            Clipboard.setData(ClipboardData(text: jsonStr));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Manifiesto JSON 3D (Blender) del episodio copiado al portapapeles.',
                                ),
                              ),
                            );
                          },
                    icon: const Icon(Icons.view_in_ar_rounded, size: 16),
                    label: const Text('JSON 3D Episodio'),
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: scenes.isEmpty
              ? const Center(child: Text('No hay escenas en este episodio aún.'))
              : ListView.separated(
                  padding: const EdgeInsets.all(18),
                  itemCount: scenes.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 14),
                  itemBuilder: (context, idx) {
                    final scene = scenes[idx];
                    final prev = widget.controller.getPreviousScene(scene);
                    final report = AiPromptAssistant.evaluateContext(
                      project: proj,
                      scene: scene,
                      previousScene: prev,
                    );
                    final prompt = AiPromptAssistant.buildMasterPrompt(
                      project: proj,
                      episode: ep,
                      scene: scene,
                      previousScene: prev,
                      format: _format,
                    );
                    final loc = proj.findLocation(scene.locationId);
                    final numStr = (scene.position + 1).toString().padLeft(2, '0');
                    final scoreColor = report.score >= 85
                        ? const Color(0xFF059669)
                        : (report.score >= 60
                            ? const Color(0xFFD97706)
                            : cs.error);

                    return Card(
                      margin: EdgeInsets.zero,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(color: cs.outlineVariant),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Scene Header
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 9, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: cs.primary,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    '#$numStr',
                                    style: TextStyle(
                                      color: cs.onPrimary,
                                      fontWeight: FontWeight.w800,
                                      fontFamily: 'monospace',
                                    ),
                                  ),
                                ),
                                Text(
                                  scene.title,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700, fontSize: 15),
                                ),
                                if (loc != null)
                                  Chip(
                                    visualDensity: VisualDensity.compact,
                                    label: Text(loc.name,
                                        style: const TextStyle(fontSize: 12)),
                                  ),
                                Chip(
                                  visualDensity: VisualDensity.compact,
                                  label: Text(
                                    '${scene.shotType} · ${scene.aspectRatio} · ${scene.durationSec}s',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: scoreColor.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    'Contexto IA ${report.score}% · ${report.readinessLabel}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: scoreColor,
                                    ),
                                  ),
                                ),
                              ],
                            ),

                            const SizedBox(height: 12),

                            // Thumbnail + Narrative & Prompt Preview
                            LayoutBuilder(
                              builder: (context, c) {
                                final wide = c.maxWidth > 720;
                                final leftCol = Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        SizedBox(
                                          width: 130,
                                          child: ClipRRect(
                                            borderRadius: BorderRadius.circular(8),
                                            child: AspectRatio(
                                              aspectRatio: AspectPreset.fromCode(
                                                      scene.aspectRatio)
                                                  .ratio
                                                  .clamp(0.8, 2.2),
                                              child: SceneVisualFrame(
                                                imageUrl: scene.imageUrl,
                                                sceneNumber: scene.position + 1,
                                                aspectCode: scene.aspectRatio,
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              const Text('Narrativa / Guión:',
                                                  style: TextStyle(
                                                      fontWeight: FontWeight.w700,
                                                      fontSize: 12.5)),
                                              const SizedBox(height: 4),
                                              Text(
                                                scene.narrativeScript.isNotEmpty
                                                    ? scene.narrativeScript
                                                    : scene.contextText,
                                                style: const TextStyle(fontSize: 13),
                                              ),
                                              if (scene.dialogueText.isNotEmpty) ...[
                                                const SizedBox(height: 6),
                                                Text(
                                                  scene.dialogueText,
                                                  style: TextStyle(
                                                    fontSize: 12.5,
                                                    fontStyle: FontStyle.italic,
                                                    color: cs.onSurfaceVariant,
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (report.missing.isNotEmpty) ...[
                                      const SizedBox(height: 10),
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 6,
                                        children: report.missing
                                            .map((m) => Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                          horizontal: 8,
                                                          vertical: 4),
                                                  decoration: BoxDecoration(
                                                    color: const Color(0x1FD97706),
                                                    borderRadius:
                                                        BorderRadius.circular(8),
                                                  ),
                                                  child: Text(
                                                    '⚠️ Falta: ${m.label}',
                                                    style: const TextStyle(
                                                        fontSize: 11.5),
                                                  ),
                                                ))
                                            .toList(),
                                      ),
                                    ],
                                    const SizedBox(height: 10),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 6,
                                      children: [
                                        FilledButton.icon(
                                          onPressed: () {
                                            Clipboard.setData(
                                                ClipboardData(text: prompt));
                                            ScaffoldMessenger.of(context)
                                                .showSnackBar(
                                              SnackBar(
                                                content: Text(
                                                    'Prompt de Escena #$numStr copiado al portapapeles.'),
                                              ),
                                            );
                                          },
                                          icon: const Icon(Icons.copy, size: 16),
                                          label: const Text('Copiar Prompt'),
                                        ),
                                        FilledButton.tonalIcon(
                                          key: Key('btn_copy_open_gemini_app_$idx'),
                                          onPressed: () => _copyAndOpenGemini(
                                            context,
                                            proj,
                                            ep,
                                            scene,
                                            prev,
                                            numStr,
                                          ),
                                          icon: const Icon(
                                              Icons.open_in_new_rounded,
                                              size: 16),
                                          label: Text(
                                            styleTag.isNotEmpty
                                                ? 'Copiar y abrir Gemini ($styleTag)'
                                                : 'Copiar y abrir Gemini',
                                          ),
                                        ),
                                        FilledButton.tonalIcon(
                                          key: Key('btn_paste_clipboard_scene_$idx'),
                                          onPressed: () => _pasteClipboardToScene(
                                            context,
                                            scene,
                                            numStr,
                                          ),
                                          icon: const Icon(
                                            Icons.content_paste_go,
                                            size: 16,
                                          ),
                                          label: const Text('Pegar imagen'),
                                        ),
                                        OutlinedButton.icon(
                                          onPressed: () => _startRelayQueue(
                                            context,
                                            startFromSceneId: scene.id,
                                          ),
                                          icon: const Icon(
                                            Icons.bolt_rounded,
                                            size: 16,
                                          ),
                                          label: const Text('Cola desde aquí'),
                                        ),
                                        OutlinedButton.icon(
                                          onPressed: () => showDialog(
                                            context: context,
                                            builder: (_) => SceneScriptAiDialog(
                                              controller: widget.controller,
                                              sceneId: scene.id,
                                            ),
                                          ),
                                          icon: const Icon(Icons.edit_outlined,
                                              size: 16),
                                          label: const Text('Editar escena y guión'),
                                        ),
                                      ],
                                    ),
                                  ],
                                );

                                final rightPromptBox = Container(
                                  constraints: const BoxConstraints(maxHeight: 220),
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: cs.surfaceContainerLowest,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: cs.outlineVariant),
                                  ),
                                  child: SingleChildScrollView(
                                    child: SelectableText(
                                      prompt,
                                      style: const TextStyle(
                                        fontFamily: 'monospace',
                                        fontSize: 11.5,
                                        height: 1.4,
                                      ),
                                    ),
                                  ),
                                );

                                if (wide) {
                                  return Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Expanded(flex: 6, child: leftCol),
                                      const SizedBox(width: 14),
                                      Expanded(flex: 5, child: rightPromptBox),
                                    ],
                                  );
                                }
                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    leftCol,
                                    const SizedBox(height: 12),
                                    rightPromptBox,
                                  ],
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
