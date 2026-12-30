import 'dart:async';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/storyboard_models.dart';
import '../services/ai_prompt_assistant.dart';
import '../state/studio_controller.dart';
import 'blender_config_dialog.dart';
import 'gemini_config_dialog.dart';
import 'procedural_sketch_art.dart';
import 'sketch_canvas_dialog.dart';

class SceneScriptAiDialog extends StatefulWidget {
  final StudioController controller;
  final String sceneId;

  const SceneScriptAiDialog({
    super.key,
    required this.controller,
    required this.sceneId,
  });

  @override
  State<SceneScriptAiDialog> createState() => _SceneScriptAiDialogState();
}

class _SceneScriptAiDialogState extends State<SceneScriptAiDialog> {
  late TextEditingController _titleCtrl;
  late TextEditingController _contextCtrl;
  late TextEditingController _narrativeCtrl;
  late TextEditingController _dialogueCtrl;
  late TextEditingController _continuityCtrl;
  late TextEditingController _tempModCtrl;
  late TextEditingController _negativeCtrl;
  late TextEditingController _imageNotesCtrl;
  late TextEditingController _videoNotesCtrl;
  late TextEditingController _seedCtrl;
  late TextEditingController _lensCtrl;
  late TextEditingController _durationCtrl;

  Timer? _textDebounceTimer;
  bool _hasPendingTextEdits = false;
  bool _generatingGeminiImage = false;
  AiPromptFormat _promptFormat = AiPromptFormat.videoMotion;

  StoryScene? _findScene() {
    for (final s in widget.controller.activeEpisode.scenes) {
      if (s.id == widget.sceneId) return s;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    final s = _findScene()!;
    _titleCtrl = TextEditingController(text: s.title);
    _contextCtrl = TextEditingController(text: s.contextText);
    _narrativeCtrl = TextEditingController(text: s.narrativeScript);
    _dialogueCtrl = TextEditingController(text: s.dialogueText);
    _continuityCtrl = TextEditingController(text: s.continuityNote);
    _tempModCtrl = TextEditingController(text: s.temporaryModifiers);
    _negativeCtrl = TextEditingController(text: s.negativePrompt);
    _imageNotesCtrl = TextEditingController(text: s.imagePromptNotes);
    _videoNotesCtrl = TextEditingController(text: s.videoMotionNotes);
    _seedCtrl = TextEditingController(text: s.aiSeed);
    _lensCtrl = TextEditingController(text: s.lens);
    _durationCtrl = TextEditingController(text: s.durationSec.toString());
  }

  @override
  void dispose() {
    _textDebounceTimer?.cancel();
    _titleCtrl.dispose();
    _contextCtrl.dispose();
    _narrativeCtrl.dispose();
    _dialogueCtrl.dispose();
    _continuityCtrl.dispose();
    _tempModCtrl.dispose();
    _negativeCtrl.dispose();
    _imageNotesCtrl.dispose();
    _videoNotesCtrl.dispose();
    _seedCtrl.dispose();
    _lensCtrl.dispose();
    _durationCtrl.dispose();
    super.dispose();
  }

  StoryScene _applyTextFieldsToScene(StoryScene s) {
    final parsedDur = double.tryParse(_durationCtrl.text.replaceAll(',', '.'));
    return s.copyWith(
      title: _titleCtrl.text,
      contextText: _contextCtrl.text,
      narrativeScript: _narrativeCtrl.text,
      dialogueText: _dialogueCtrl.text,
      continuityNote: _continuityCtrl.text,
      temporaryModifiers: _tempModCtrl.text,
      negativePrompt: _negativeCtrl.text,
      imagePromptNotes: _imageNotesCtrl.text,
      videoMotionNotes: _videoNotesCtrl.text,
      aiSeed: _seedCtrl.text,
      lens: _lensCtrl.text,
      durationSec:
          (parsedDur != null && parsedDur >= 0.5) ? parsedDur : s.durationSec,
    );
  }

  void _scheduleTextSync() {
    _hasPendingTextEdits = true;
    _textDebounceTimer?.cancel();
    _textDebounceTimer = Timer(
      const Duration(milliseconds: 220),
      () => _flushTextEdits(immediateSave: false),
    );
  }

  void _flushTextEdits({bool immediateSave = false}) {
    _textDebounceTimer?.cancel();
    _textDebounceTimer = null;
    if (!_hasPendingTextEdits) {
      if (immediateSave) widget.controller.flushPendingLocalSave();
      return;
    }
    _hasPendingTextEdits = false;
    final current = _findScene();
    if (current == null) return;
    widget.controller.updateScene(
      _applyTextFieldsToScene(current),
      immediateSave: immediateSave,
    );
  }

  void _patchScene(StoryScene Function(StoryScene s) updater) {
    _textDebounceTimer?.cancel();
    _textDebounceTimer = null;
    final current = _findScene();
    if (current == null) return;
    final base =
        _hasPendingTextEdits ? _applyTextFieldsToScene(current) : current;
    _hasPendingTextEdits = false;
    widget.controller.updateScene(updater(base), immediateSave: true);
  }

  Future<void> _pickImage(StoryScene scene, {bool isEndFrame = false}) async {
    final files = await FilePicker.pickFiles(type: FileType.image);
    if (files.isEmpty) return;
    final file = files.first;
    final bytes = await file.xFile.readAsBytes();
    if (bytes.isEmpty) return;
    final ext = (file.extension ?? 'png').toLowerCase();
    final mime = ext == 'jpg' || ext == 'jpeg'
        ? 'image/jpeg'
        : (ext == 'webp' ? 'image/webp' : 'image/png');
    if (isEndFrame) {
      await widget.controller.setSceneEndFrameBytes(
        scene.id,
        bytes,
        extension: ext,
        contentType: mime,
      );
    } else {
      await widget.controller.setSceneImageBytes(
        scene.id,
        bytes,
        extension: ext,
        contentType: mime,
      );
    }
  }

  Future<void> _pasteImageFromClipboard(
    StoryScene scene, {
    bool isEndFrame = false,
  }) async {
    final ok = await widget.controller.pasteClipboardImageToScene(
      scene.id,
      isEndFrame: isEndFrame,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? (isEndFrame
                  ? '✅ Frame Final pegado desde el portapapeles.'
                  : '✅ Keyframe pegado desde el portapapeles.')
              : 'No se encontró ninguna imagen en el portapapeles. Haz clic derecho → "Copiar imagen" en Gemini primero.',
        ),
      ),
    );
  }

  Future<void> _pickAudio(StoryScene scene) async {
    final files = await FilePicker.pickFiles(type: FileType.audio);
    if (files.isEmpty) return;
    final file = files.first;
    final bytes = await file.xFile.readAsBytes();
    if (bytes.isEmpty) return;
    final ext = (file.extension ?? 'mp3').toLowerCase();
    final mime = ext == 'wav'
        ? 'audio/wav'
        : (ext == 'ogg' ? 'audio/ogg' : (ext == 'm4a' ? 'audio/mp4' : 'audio/mpeg'));
    await widget.controller.attachAudioBytesToScene(
      sceneId: scene.id,
      bytes: bytes,
      name: file.name.replaceAll(RegExp(r'\.[^.]+$'), ''),
      trackType: 'sfx',
      extension: ext,
      contentType: mime,
    );
  }

  Future<void> _openSketch(StoryScene scene) async {
    final pngBytes = await showDialog<Uint8List>(
      context: context,
      builder: (_) => SketchCanvasDialog(
        scene: scene,
        sceneNumber: scene.position + 1,
      ),
    );
    if (pngBytes != null) {
      await widget.controller.setSceneImageBytes(scene.id, pngBytes);
    }
  }

  Future<void> _generateKeyframeWithGemini(StoryScene scene) async {
    _flushTextEdits(immediateSave: true);
    if (!widget.controller.geminiService.isConfigured) {
      await showDialog(
        context: context,
        builder: (_) => GeminiConfigDialog(controller: widget.controller),
      );
      if (!widget.controller.geminiService.isConfigured) return;
    }

    setState(() => _generatingGeminiImage = true);
    try {
      await widget.controller.generateSceneKeyframeWithGemini(scene.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Keyframe generado con Gemini para Escena #${(scene.position + 1).toString().padLeft(2, '0')}.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceFirst('Exception: ', '')),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _generatingGeminiImage = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final scene = _findScene();
        if (scene == null) {
          return const SizedBox.shrink();
        }
        final proj = widget.controller.activeProject;
        final ep = widget.controller.activeEpisode;
        final prevScene = widget.controller.getPreviousScene(scene);
        final report = AiPromptAssistant.evaluateContext(
          project: proj,
          scene: scene,
          previousScene: prevScene,
        );
        final generatedPrompt = AiPromptAssistant.buildMasterPrompt(
          project: proj,
          episode: ep,
          scene: scene,
          previousScene: prevScene,
          format: _promptFormat,
        );

        final cs = Theme.of(context).colorScheme;
        final numStr = (scene.position + 1).toString().padLeft(2, '0');
        final isWide = MediaQuery.of(context).size.width >= 960;

        return PopScope(
          onPopInvokedWithResult: (_, _) =>
              _flushTextEdits(immediateSave: true),
          child: Dialog(
          insetPadding: const EdgeInsets.all(14),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1220, maxHeight: 840),
            child: Column(
              children: [
                // Top Bar
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: cs.primary,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'ESCENA #$numStr',
                          style: TextStyle(
                            color: cs.onPrimary,
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Estudio de Producción IA (Keyframes, Guión & Agentes) — ${ep.title}',
                          style: const TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w700),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      _ReadinessBadge(score: report.score),
                      const SizedBox(width: 8),
                      IconButton(
                        onPressed: () {
                          _flushTextEdits(immediateSave: true);
                          Navigator.of(context).pop();
                        },
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),

                // Main Split Body
                Expanded(
                  child: isWide
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              flex: 6,
                              child: _buildEditorForm(
                                  context, proj, scene, prevScene),
                            ),
                            const VerticalDivider(width: 1),
                            Expanded(
                              flex: 5,
                              child: _buildAiAssistantPane(
                                  context, report, generatedPrompt, numStr),
                            ),
                          ],
                        )
                      : DefaultTabController(
                          length: 2,
                          child: Column(
                            children: [
                              const TabBar(
                                tabs: [
                                  Tab(text: 'Keyframes, Guión y Audio'),
                                  Tab(text: 'Prompts IA y Agentes'),
                                ],
                              ),
                              Expanded(
                                child: TabBarView(
                                  children: [
                                    _buildEditorForm(
                                        context, proj, scene, prevScene),
                                    _buildAiAssistantPane(
                                        context, report, generatedPrompt, numStr),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                ),
              ],
            ),
          ),
          ),
        );
      },
    );
  }

  Widget _buildEditorForm(
    BuildContext context,
    StoryboardProject proj,
    StoryScene scene,
    StoryScene? prevScene,
  ) {
    final cs = Theme.of(context).colorScheme;
    final preset = AspectPreset.fromCode(scene.aspectRatio);
    final isRecordingThis =
        widget.controller.audioService.recordingSceneId == scene.id;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // START FRAME + OPTIONAL END FRAME (AI I2V WORKFLOW)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHighest.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: cs.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Keyframes de Generación IA (Frame Inicial y Frame Final opcional para I2V)',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Start Frame
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('1. Frame Inicial (Start Frame)',
                              style: TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: AspectRatio(
                              aspectRatio: preset.ratio.clamp(0.8, 2.2),
                              child: SceneVisualFrame(
                                imageUrl: scene.imageUrl,
                                sceneNumber: scene.position + 1,
                                aspectCode: scene.aspectRatio,
                                showThirds: widget.controller.showRuleOfThirds,
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              FilledButton.tonalIcon(
                                style: FilledButton.styleFrom(
                                    visualDensity: VisualDensity.compact),
                                onPressed: () =>
                                    _pickImage(scene, isEndFrame: false),
                                icon: const Icon(
                                    Icons.add_photo_alternate_outlined,
                                    size: 15),
                                label: const Text('Subir Keyframe',
                                    style: TextStyle(fontSize: 12)),
                              ),
                              FilledButton.tonalIcon(
                                key: const Key('btn_paste_start_frame'),
                                style: FilledButton.styleFrom(
                                    visualDensity: VisualDensity.compact),
                                onPressed: () => _pasteImageFromClipboard(
                                  scene,
                                  isEndFrame: false,
                                ),
                                icon: const Icon(Icons.content_paste_go,
                                    size: 15),
                                label: const Text('Pegar imagen',
                                    style: TextStyle(fontSize: 12)),
                              ),
                              FilledButton.icon(
                                style: FilledButton.styleFrom(
                                    visualDensity: VisualDensity.compact),
                                onPressed: _generatingGeminiImage
                                    ? null
                                    : () => _generateKeyframeWithGemini(scene),
                                icon: _generatingGeminiImage
                                    ? const SizedBox(
                                        width: 13,
                                        height: 13,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2),
                                      )
                                    : const Icon(Icons.auto_awesome, size: 14),
                                label: Text(
                                  _generatingGeminiImage
                                      ? 'Generando...'
                                      : 'Generar Gemini',
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                    visualDensity: VisualDensity.compact),
                                onPressed: () => _openSketch(scene),
                                icon: const Icon(Icons.draw_outlined, size: 14),
                                label: const Text('Boceto opcional',
                                    style: TextStyle(fontSize: 12)),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    // End Frame (optional for Kling / Veo / Luma Start->End)
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('2. Frame Final (Opcional · Start→End)',
                              style: TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: AspectRatio(
                              aspectRatio: preset.ratio.clamp(0.8, 2.2),
                              child: scene.endFrameImageUrl != null &&
                                      scene.endFrameImageUrl!.isNotEmpty
                                  ? SceneVisualFrame(
                                      imageUrl: scene.endFrameImageUrl,
                                      sceneNumber: scene.position + 1,
                                      aspectCode: scene.aspectRatio,
                                    )
                                  : Container(
                                      color: cs.surfaceContainerLowest,
                                      alignment: Alignment.center,
                                      padding: const EdgeInsets.all(10),
                                      child: Text(
                                        'Opcional: sube el frame final para controlar el cierre exacto en Kling, Veo o Luma.',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                            fontSize: 11.5,
                                            color: cs.onSurfaceVariant),
                                      ),
                                    ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                    visualDensity: VisualDensity.compact),
                                onPressed: () =>
                                    _pickImage(scene, isEndFrame: true),
                                icon: const Icon(Icons.upload_outlined, size: 15),
                                label: const Text('Subir Frame Final',
                                    style: TextStyle(fontSize: 12)),
                              ),
                              OutlinedButton.icon(
                                key: const Key('btn_paste_end_frame'),
                                style: OutlinedButton.styleFrom(
                                    visualDensity: VisualDensity.compact),
                                onPressed: () => _pasteImageFromClipboard(
                                  scene,
                                  isEndFrame: true,
                                ),
                                icon: const Icon(Icons.content_paste_go,
                                    size: 15),
                                label: const Text('Pegar imagen',
                                    style: TextStyle(fontSize: 12)),
                              ),
                              if (scene.endFrameImageUrl != null &&
                                  scene.endFrameImageUrl!.isNotEmpty)
                                IconButton(
                                  tooltip: 'Quitar Frame Final',
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () => _patchScene(
                                      (s) => s.copyWith(clearEndFrame: true)),
                                  icon: Icon(Icons.delete_outline,
                                      size: 16, color: cs.error),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // BLENDER 3D ROBLOX DIRECTOR & RENDER CARD
          Builder(
            builder: (context) {
              final rb = scene.blender3dConfig;
              final rawAction = (rb['action'] ?? 'auto').toString();
              final actionVal = StoryConstants.robloxActions.containsKey(rawAction)
                  ? rawAction
                  : 'auto';
              final rawExpr = (rb['expression'] ?? 'auto').toString();
              final exprVal = StoryConstants.robloxExpressions.containsKey(rawExpr)
                  ? rawExpr
                  : 'auto';
              final isRendering =
                  widget.controller.blenderService.isSceneRendering(scene.id);

              Future<bool> ensureBlender() async {
                if (widget.controller.blenderConfig.isReady) return true;
                await showDialog(
                  context: context,
                  builder: (_) =>
                      BlenderConfigDialog(controller: widget.controller),
                );
                return widget.controller.blenderConfig.isReady;
              }

              return Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFEA580C).withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFFEA580C).withValues(alpha: 0.30),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.view_in_ar_rounded,
                            size: 18, color: Color(0xFFEA580C)),
                        const SizedBox(width: 6),
                        const Expanded(
                          child: Text(
                            'Motor Blender 3D Roblox (Acción, Expresión y Render)',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        if (isRendering)
                          const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: actionVal,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Animación / Pose 3D',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                            items: StoryConstants.robloxActions.entries
                                .map((e) => DropdownMenuItem(
                                      value: e.key,
                                      child: Text(e.value,
                                          overflow: TextOverflow.ellipsis,
                                          style:
                                              const TextStyle(fontSize: 12)),
                                    ))
                                .toList(),
                            onChanged: (v) {
                              if (v == null) return;
                              _patchScene((s) => s.copyWith(
                                    blender3dConfig: {
                                      ...s.blender3dConfig,
                                      'action': v,
                                    },
                                  ));
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: exprVal,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Expresión facial 3D',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                            items: StoryConstants.robloxExpressions.entries
                                .map((e) => DropdownMenuItem(
                                      value: e.key,
                                      child: Text(e.value,
                                          overflow: TextOverflow.ellipsis,
                                          style:
                                              const TextStyle(fontSize: 12)),
                                    ))
                                .toList(),
                            onChanged: (v) {
                              if (v == null) return;
                              _patchScene((s) => s.copyWith(
                                    blender3dConfig: {
                                      ...s.blender3dConfig,
                                      'expression': v,
                                    },
                                  ));
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFFEA580C),
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: isRendering
                              ? null
                              : () async {
                                  _flushTextEdits(immediateSave: true);
                                  if (!await ensureBlender()) return;
                                  final res = await widget.controller
                                      .renderScenePreviewWithBlender(scene.id);
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        res.ok
                                            ? '✅ Preview PNG renderizado en Blender y cargado al Keyframe.'
                                            : '❌ Error en Blender: ${res.stderrText}',
                                      ),
                                    ),
                                  );
                                },
                          icon: const Icon(Icons.camera_alt_outlined, size: 15),
                          label: const Text('Render Preview en Blender',
                              style: TextStyle(fontSize: 12)),
                        ),
                        FilledButton.tonalIcon(
                          style: FilledButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: isRendering
                              ? null
                              : () async {
                                  _flushTextEdits(immediateSave: true);
                                  if (!await ensureBlender()) return;
                                  final res = await widget.controller
                                      .renderSceneVideoWithBlender(scene.id);
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      duration: const Duration(seconds: 6),
                                      content: Text(
                                        res.ok
                                            ? '✅ Clip MP4 guardado: ${res.outputFilePath}'
                                            : '❌ Error en Blender: ${res.stderrText}',
                                      ),
                                      action: res.ok &&
                                              res.outputFilePath != null
                                          ? SnackBarAction(
                                              label: 'Abrir carpeta',
                                              onPressed: () => widget
                                                  .controller.blenderService
                                                  .revealPathInExplorer(
                                                      res.outputFilePath!),
                                            )
                                          : null,
                                    ),
                                  );
                                },
                          icon: const Icon(Icons.movie_outlined, size: 15),
                          label: const Text('Render Clip MP4',
                              style: TextStyle(fontSize: 12)),
                        ),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: isRendering
                              ? null
                              : () async {
                                  _flushTextEdits(immediateSave: true);
                                  if (!await ensureBlender()) return;
                                  await widget.controller
                                      .openSceneInBlenderGui(scene.id);
                                },
                          icon: const Icon(Icons.open_in_new, size: 15),
                          label: const Text('Abrir .blend',
                              style: TextStyle(fontSize: 12)),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),

          const SizedBox(height: 14),

          // Title + AI Pipeline Tool & Status
          TextField(
            controller: _titleCtrl,
            decoration: const InputDecoration(
              labelText: 'Título de la escena',
              border: OutlineInputBorder(),
              isDense: true,
            ),
            onChanged: (_) => _scheduleTextSync(),
          ),
          const SizedBox(height: 10),

          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              SizedBox(
                width: 210,
                child: DropdownButtonFormField<String>(
                  initialValue: StoryConstants.aiVideoTools
                          .contains(scene.targetAiTool)
                      ? scene.targetAiTool
                      : StoryConstants.aiVideoTools.first,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Herramienta IA destino',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: StoryConstants.aiVideoTools
                      .map((t) => DropdownMenuItem(
                            value: t,
                            child: Text(t,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12.5)),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      _patchScene((s) => s.copyWith(targetAiTool: v));
                    }
                  },
                ),
              ),
              SizedBox(
                width: 150,
                child: DropdownButtonFormField<String>(
                  initialValue: StoryConstants.sceneStatuses
                          .contains(scene.status)
                      ? scene.status
                      : StoryConstants.sceneStatuses.first,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Estado pipeline',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: StoryConstants.sceneStatuses
                      .map((st) => DropdownMenuItem(
                            value: st,
                            child: Text(st, style: const TextStyle(fontSize: 12.5)),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) _patchScene((s) => s.copyWith(status: v));
                  },
                ),
              ),
              SizedBox(
                width: 140,
                child: TextField(
                  controller: _seedCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Seed / Ref ID',
                    hintText: 'ej. 42981',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (_) => _scheduleTextSync(),
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // Aspect Ratio + Column Span
          const Text(
            'Dimensión de la viñeta',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              ...AspectPreset.all.map((p) {
                final selected = scene.aspectRatio == p.code;
                return ChoiceChip(
                  label: Text(p.code, style: const TextStyle(fontSize: 12)),
                  selected: selected,
                  onSelected: (_) {
                    final autoSpan = p.code == '21:9'
                        ? 2
                        : (['1:1', '3:4', '9:16'].contains(p.code)
                            ? 1
                            : scene.colSpan);
                    _patchScene((s) => s.copyWith(
                          aspectRatio: p.code,
                          colSpan: autoSpan,
                        ));
                  },
                );
              }),
              ChoiceChip(
                label: Text(scene.colSpan >= 2 ? '⬌ 2 Cols' : '▭ 1 Col',
                    style: const TextStyle(fontSize: 12)),
                selected: scene.colSpan >= 2,
                onSelected: (_) => _patchScene(
                    (s) => s.copyWith(colSpan: s.colSpan >= 2 ? 1 : 2)),
              ),
            ],
          ),

          const SizedBox(height: 14),

          // Cinematography & Timing Row
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              SizedBox(
                width: 110,
                child: TextField(
                  controller: _durationCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Duración (s)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (_) => _scheduleTextSync(),
                ),
              ),
              SizedBox(
                width: 185,
                child: DropdownButtonFormField<String>(
                  initialValue: StoryConstants.shotTypes.contains(scene.shotType)
                      ? scene.shotType
                      : StoryConstants.shotTypes.first,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Tipo de plano',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: StoryConstants.shotTypes
                      .map((t) => DropdownMenuItem(
                          value: t,
                          child: Text(t,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12.5))))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) _patchScene((s) => s.copyWith(shotType: v));
                  },
                ),
              ),
              SizedBox(
                width: 185,
                child: DropdownButtonFormField<String>(
                  initialValue:
                      StoryConstants.cameraMoves.contains(scene.cameraMove)
                          ? scene.cameraMove
                          : StoryConstants.cameraMoves.first,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Movimiento cámara',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: StoryConstants.cameraMoves
                      .map((m) => DropdownMenuItem(
                          value: m,
                          child: Text(m,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12.5))))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      _patchScene((s) => s.copyWith(cameraMove: v));
                    }
                  },
                ),
              ),
              SizedBox(
                width: 130,
                child: TextField(
                  controller: _lensCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Lente',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (_) => _scheduleTextSync(),
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Context Anchors from Project Bible (Location, Characters, Props)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHighest.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: cs.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Anclas de Continuidad (desde la Biblia del Proyecto)',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String?>(
                  initialValue: proj.locations.any((l) => l.id == scene.locationId)
                      ? scene.locationId
                      : null,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Escenario / Locación fija',
                    border: OutlineInputBorder(),
                    isDense: true,
                    prefixIcon: Icon(Icons.landscape_outlined, size: 18),
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('Sin escenario asignado'),
                    ),
                    ...proj.locations.map(
                      (l) => DropdownMenuItem<String?>(
                        value: l.id,
                        child: Text(
                          '${l.name}${l.triggerTag.isNotEmpty ? " (${l.triggerTag})" : ""}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                  onChanged: (val) {
                    if (val == null) {
                      _patchScene((s) => s.copyWith(clearLocation: true));
                    } else {
                      _patchScene((s) => s.copyWith(locationId: val));
                    }
                  },
                ),
                const SizedBox(height: 10),
                const Text(
                  'Personajes participantes (parten de su Estado Base en la Biblia; añade abajo modificadores si la trama los altera)',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: proj.characters.map((c) {
                    final selected = scene.characterIds.contains(c.id);
                    return FilterChip(
                      avatar: CircleAvatar(
                        backgroundColor: parseHexColor(c.colorHex),
                        radius: 6,
                      ),
                      label: Text(
                        '${c.name}${c.triggerTag.isNotEmpty ? " (${c.triggerTag})" : ""}',
                        style: const TextStyle(fontSize: 12),
                      ),
                      selected: selected,
                      onSelected: (on) {
                        final list = List<String>.from(scene.characterIds);
                        if (on && !list.contains(c.id)) {
                          list.add(c.id);
                        } else {
                          list.remove(c.id);
                        }
                        _patchScene((s) => s.copyWith(characterIds: list));
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('input_scene_temp_modifiers'),
                  controller: _tempModCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText:
                        'Modificadores temporales de personajes en esta escena (opcional)',
                    hintText:
                        'Ej. Voly envejecido 60 años y con la ropa manchada de lodo (vacío = estado base normal)',
                    prefixIcon: Icon(Icons.auto_fix_high_outlined, size: 18),
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (_) => _scheduleTextSync(),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    ...[
                      'Sucio / manchado de lodo',
                      'Envejecido temporalmente',
                      'Disfraz / ropa temporal',
                      'Golpe / chichón en la cabeza',
                      'Efecto / poder temporal del episodio',
                    ].map(
                      (preset) => ActionChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(preset, style: const TextStyle(fontSize: 11)),
                        onPressed: () {
                          final cur = _tempModCtrl.text.trim();
                          _tempModCtrl.text =
                              cur.isEmpty ? preset : '$cur; $preset';
                          _patchScene(
                            (s) => s.copyWith(
                              temporaryModifiers: _tempModCtrl.text,
                            ),
                          );
                        },
                      ),
                    ),
                    if (_tempModCtrl.text.trim().isNotEmpty)
                      ActionChip(
                        visualDensity: VisualDensity.compact,
                        avatar: const Icon(Icons.restart_alt, size: 14),
                        label: const Text(
                          'Volver a estado base',
                          style: TextStyle(fontSize: 11),
                        ),
                        onPressed: () {
                          _tempModCtrl.clear();
                          _patchScene(
                            (s) => s.copyWith(temporaryModifiers: ''),
                          );
                        },
                      ),
                  ],
                ),
                if (proj.props.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  const Text(
                    'Objetos / Props presentes en el plano',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: proj.props.map((p) {
                      final selected = scene.propIds.contains(p.id);
                      return FilterChip(
                        label: Text(p.name, style: const TextStyle(fontSize: 12)),
                        selected: selected,
                        onSelected: (on) {
                          final list = List<String>.from(scene.propIds);
                          if (on && !list.contains(p.id)) {
                            list.add(p.id);
                          } else {
                            list.remove(p.id);
                          }
                          _patchScene((s) => s.copyWith(propIds: list));
                        },
                      );
                    }).toList(),
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Previous Scene Continuity Reference Banner
          if (prevScene != null) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: cs.secondaryContainer.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: cs.outlineVariant),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '🔗 Referencia automática de Escena anterior (#${(prevScene.position + 1).toString().padLeft(2, '0')} · ${prevScene.title})',
                    style: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    prevScene.contextText.isNotEmpty
                        ? prevScene.contextText
                        : prevScene.narrativeScript,
                    style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                  ),
                  if (prevScene.temporaryModifiers.trim().isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '✨ Estado temporal previo: ${prevScene.temporaryModifiers.trim()}',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFB45309),
                          ),
                        ),
                        if (_tempModCtrl.text.trim() !=
                            prevScene.temporaryModifiers.trim())
                          ActionChip(
                            visualDensity: VisualDensity.compact,
                            avatar: const Icon(Icons.copy_all_outlined, size: 14),
                            label: const Text(
                              'Mantener en esta escena',
                              style: TextStyle(fontSize: 11),
                            ),
                            onPressed: () {
                              _tempModCtrl.text =
                                  prevScene.temporaryModifiers.trim();
                              _patchScene(
                                (s) => s.copyWith(
                                  temporaryModifiers: _tempModCtrl.text,
                                ),
                              );
                            },
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],

          TextField(
            controller: _contextCtrl,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Contexto visual (aparece debajo de la viñeta)',
              border: OutlineInputBorder(),
            ),
            onChanged: (_) => _scheduleTextSync(),
          ),
          const SizedBox(height: 12),

          TextField(
            controller: _narrativeCtrl,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'Guión y Narrativa paso a paso (INICIO → DESARROLLO → CIERRE)',
              border: OutlineInputBorder(),
            ),
            onChanged: (_) => _scheduleTextSync(),
          ),
          const SizedBox(height: 12),

          // Separate Image vs Video Motion directives!
          TextField(
            controller: _imageNotesCtrl,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Directivas de Composición para Imagen IA (Keyframe)',
              hintText:
                  'Ej. Encuadre simétrico, profundidad de campo corta, personaje en tercio izquierdo...',
              border: OutlineInputBorder(),
            ),
            onChanged: (_) => _scheduleTextSync(),
          ),
          const SizedBox(height: 12),

          TextField(
            controller: _videoNotesCtrl,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Directivas de Movimiento y Física para Video IA (I2V)',
              hintText:
                  'Ej. Caminar realista, viento moviendo abrigo, micro-expresión sutil sin deformar rostro...',
              border: OutlineInputBorder(),
            ),
            onChanged: (_) => _scheduleTextSync(),
          ),
          const SizedBox(height: 12),

          TextField(
            controller: _dialogueCtrl,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Diálogo / Voz en Off / Indicación de Sonido (SFX)',
              border: OutlineInputBorder(),
            ),
            onChanged: (_) => _scheduleTextSync(),
          ),
          const SizedBox(height: 12),

          TextField(
            controller: _continuityCtrl,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Nota de continuidad desde la escena anterior',
              border: OutlineInputBorder(),
            ),
            onChanged: (_) => _scheduleTextSync(),
          ),
          const SizedBox(height: 12),

          TextField(
            controller: _negativeCtrl,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Restricciones anti-alucinación / Prompt negativo de esta escena',
              border: OutlineInputBorder(),
            ),
            onChanged: (_) => _scheduleTextSync(),
          ),
          const SizedBox(height: 16),

          // Audio & Voice Notes section
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHighest.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: cs.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Pistas de Audio y Notas de Voz de orientación',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (isRecordingThis)
                      FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: cs.error),
                        onPressed: () =>
                            widget.controller.stopVoiceRecordingAndAttach(),
                        icon: const Icon(Icons.stop, size: 16),
                        label: Text(
                          'Detener (${formatDurationShort(widget.controller.audioService.currentRecordingSeconds)})',
                        ),
                      )
                    else
                      FilledButton.tonalIcon(
                        onPressed: () async {
                          final ok = await widget.controller
                              .startVoiceRecording(scene.id);
                          if (!ok && context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Permiso de micrófono no disponible. Puedes subir un archivo de audio.',
                                ),
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.mic_none, size: 16),
                        label: const Text('Grabar voz'),
                      ),
                    OutlinedButton.icon(
                      onPressed: () => _pickAudio(scene),
                      icon: const Icon(Icons.audio_file_outlined, size: 16),
                      label: const Text('Subir pista de audio'),
                    ),
                  ],
                ),
                if (scene.audioTracks.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  ...scene.audioTracks.map((t) {
                    final playing =
                        widget.controller.audioService.playingTrackId == t.id;
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: IconButton(
                        onPressed: () =>
                            widget.controller.toggleAudioTrackPlayback(t),
                        icon: Icon(playing
                            ? Icons.stop_circle_outlined
                            : Icons.play_circle_outline),
                      ),
                      title: Text(t.name, style: const TextStyle(fontSize: 13)),
                      subtitle: Text(
                        '${t.trackType.toUpperCase()}${t.durationSec > 0 ? " · ${formatDurationShort(t.durationSec)}" : ""}',
                        style: const TextStyle(fontSize: 11.5),
                      ),
                      trailing: IconButton(
                        onPressed: () =>
                            widget.controller.deleteAudioTrack(scene.id, t.id),
                        icon: Icon(Icons.delete_outline,
                            size: 18, color: cs.error),
                      ),
                    );
                  }),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAiAssistantPane(
    BuildContext context,
    PromptReadinessReport report,
    String generatedPrompt,
    String numStr,
  ) {
    final cs = Theme.of(context).colorScheme;
    final proj = widget.controller.activeProject;
    final styleTag = proj.normalizedGeminiStyleHandle;
    final copyBtnLabel = switch (_promptFormat) {
      AiPromptFormat.geminiStyleApp =>
        styleTag.isNotEmpty ? 'Copiar Prompt Gemini ($styleTag)' : 'Copiar Prompt Gemini @Estilo',
      AiPromptFormat.imageKeyframe => 'Copiar Prompt de IMAGEN (Keyframe)',
      AiPromptFormat.aiAgentSpec => 'Copiar Paquete JSON para AGENTE IA',
      AiPromptFormat.blender3dSpec => 'Copiar Especificación JSON para BLENDER 3D',
      AiPromptFormat.videoMotion => 'Copiar Prompt de VIDEO IA',
    };

    return Container(
      color: cs.surfaceContainerLowest,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.auto_awesome, color: cs.primary, size: 20),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Prompts Especializados + Gemini @Estilo',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Elige Gemini @Estilo para pegar directo en Gemini App con tu suscripción, o genera prompts de Keyframe, Video IA (I2V), JSON y Blender 3D.',
            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 12),

          // Checklist Box
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: cs.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: cs.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Salud anti-alucinación: ${report.score}% (${report.readinessLabel})',
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 12.5),
                ),
                const SizedBox(height: 6),
                LinearProgressIndicator(
                  value: report.score / 100.0,
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(4),
                  color: report.score >= 85
                      ? const Color(0xFF059669)
                      : (report.score >= 60
                          ? const Color(0xFFD97706)
                          : cs.error),
                ),
                const SizedBox(height: 8),
                ...report.checks.map((c) => Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            c.passed
                                ? Icons.check_circle_outline
                                : Icons.warning_amber_rounded,
                            size: 15,
                            color: c.passed
                                ? const Color(0xFF059669)
                                : const Color(0xFFD97706),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(c.label,
                                    style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600)),
                                if (!c.passed)
                                  Text(
                                    c.advice,
                                    style: TextStyle(
                                        fontSize: 11.5,
                                        color: cs.onSurfaceVariant),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    )),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // Specialized AI & 3D Prompt Outputs
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              ChoiceChip(
                visualDensity: VisualDensity.compact,
                label: Text(
                  styleTag.isNotEmpty ? 'Gemini $styleTag' : 'Gemini @Estilo',
                  style: const TextStyle(fontSize: 11.5),
                ),
                selected: _promptFormat == AiPromptFormat.geminiStyleApp,
                onSelected: (_) =>
                    setState(() => _promptFormat = AiPromptFormat.geminiStyleApp),
              ),
              ChoiceChip(
                visualDensity: VisualDensity.compact,
                label: const Text('Imagen IA', style: TextStyle(fontSize: 11.5)),
                selected: _promptFormat == AiPromptFormat.imageKeyframe,
                onSelected: (_) =>
                    setState(() => _promptFormat = AiPromptFormat.imageKeyframe),
              ),
              ChoiceChip(
                visualDensity: VisualDensity.compact,
                label: const Text('Video IA', style: TextStyle(fontSize: 11.5)),
                selected: _promptFormat == AiPromptFormat.videoMotion,
                onSelected: (_) =>
                    setState(() => _promptFormat = AiPromptFormat.videoMotion),
              ),
              ChoiceChip(
                visualDensity: VisualDensity.compact,
                label:
                    const Text('Agente JSON', style: TextStyle(fontSize: 11.5)),
                selected: _promptFormat == AiPromptFormat.aiAgentSpec,
                onSelected: (_) =>
                    setState(() => _promptFormat = AiPromptFormat.aiAgentSpec),
              ),
              ChoiceChip(
                visualDensity: VisualDensity.compact,
                label:
                    const Text('Blender 3D', style: TextStyle(fontSize: 11.5)),
                selected: _promptFormat == AiPromptFormat.blender3dSpec,
                onSelected: (_) =>
                    setState(() => _promptFormat = AiPromptFormat.blender3dSpec),
              ),
            ],
          ),

          const SizedBox(height: 10),

          // Generated Prompt Preview
          Expanded(
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: cs.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: cs.outlineVariant),
              ),
              child: SingleChildScrollView(
                child: SelectableText(
                  generatedPrompt,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12,
                    height: 1.45,
                  ),
                ),
              ),
            ),
          ),

          const SizedBox(height: 10),

          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () {
                _flushTextEdits(immediateSave: true);
                final latestScene = _findScene();
                final latestPrompt = latestScene != null
                    ? AiPromptAssistant.buildMasterPrompt(
                        project: widget.controller.activeProject,
                        episode: widget.controller.activeEpisode,
                        scene: latestScene,
                        previousScene:
                            widget.controller.getPreviousScene(latestScene),
                        format: _promptFormat,
                      )
                    : generatedPrompt;
                Clipboard.setData(ClipboardData(text: latestPrompt));
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      '$copyBtnLabel de Escena #$numStr copiado al portapapeles.',
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.copy_all, size: 18),
              label: Text(copyBtnLabel),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton.tonalIcon(
              key: const Key('btn_scene_copy_open_gemini'),
              onPressed: () async {
                _flushTextEdits(immediateSave: true);
                final latestScene = _findScene();
                final latestProj = widget.controller.activeProject;
                final geminiPrompt = latestScene != null
                    ? AiPromptAssistant.buildMasterPrompt(
                        project: latestProj,
                        episode: widget.controller.activeEpisode,
                        scene: latestScene,
                        previousScene:
                            widget.controller.getPreviousScene(latestScene),
                        format: AiPromptFormat.geminiStyleApp,
                      )
                    : generatedPrompt;
                await Clipboard.setData(ClipboardData(text: geminiPrompt));
                await launchUrl(
                  Uri.parse(latestProj.resolvedGeminiStyleUrl),
                  mode: LaunchMode.externalApplication,
                );
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      'Prompt Gemini @Estilo de Escena #$numStr copiado. Pega con Ctrl+V en Gemini App.',
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.open_in_new_rounded, size: 17),
              label: Text(
                styleTag.isNotEmpty
                    ? 'Copiar y abrir Gemini ($styleTag)'
                    : 'Copiar y abrir Gemini App',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReadinessBadge extends StatelessWidget {
  final int score;

  const _ReadinessBadge({required this.score});

  @override
  Widget build(BuildContext context) {
    final Color bg = score >= 85
        ? const Color(0xFF059669)
        : (score >= 60 ? const Color(0xFFD97706) : const Color(0xFFDC2626));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: bg.withValues(alpha: 0.5)),
      ),
      child: Text(
        'Contexto IA: $score%',
        style: TextStyle(
          color: bg,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
      ),
    );
  }
}
