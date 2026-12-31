import 'dart:async';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/storyboard_models.dart';
import '../services/ai_prompt_assistant.dart';
import '../state/studio_controller.dart';
import 'blender_config_dialog.dart';
import 'procedural_sketch_art.dart';
import 'scene_script_ai_sheet.dart';
import 'sketch_canvas_dialog.dart';

class StoryboardBoardView extends StatelessWidget {
  final StudioController controller;

  const StoryboardBoardView({super.key, required this.controller});

  Future<void> _renderEpisodeVideo(BuildContext context) async {
    if (!controller.blenderConfig.isReady) {
      await showDialog(
        context: context,
        builder: (_) => BlenderConfigDialog(controller: controller),
      );
      if (!controller.blenderConfig.isReady) return;
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Renderizando episodio completo en Blender 3D (EEVEE)... Puedes ver el progreso en la barra.',
        ),
      ),
    );
    final res = await controller.renderEpisodeVideoWithBlender();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 7),
        content: Text(
          res.cancelled
              ? '⏹ Renderizado cancelado por el usuario.'
              : (res.ok
                  ? '✅ Video MP4 del episodio guardado: ${res.outputFilePath}'
                  : '❌ Error en Blender: ${res.stderrText.isNotEmpty ? res.stderrText : "código ${res.exitCode}"}'),
        ),
        action: res.ok && res.outputFilePath != null
            ? SnackBarAction(
                label: 'Abrir carpeta',
                onPressed: () => controller.blenderService
                    .revealPathInExplorer(res.outputFilePath!),
              )
            : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final proj = controller.activeProject;
    final ep = controller.activeEpisode;
    final scenes = controller.visibleScenes;
    final cs = Theme.of(context).colorScheme;
    final blenderBusy = controller.blenderService.isRenderingEpisode;
    final blenderProg = controller.blenderService.progress;

    return Column(
      children: [
        // Board Controls Bar
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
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
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Ep. ${ep.episodeNumber}: ${ep.title}',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Chip(
                    visualDensity: VisualDensity.compact,
                    label: Text(
                      '${scenes.length} escenas · ${formatDurationShort(ep.totalDurationSec)}',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  // Render Full Episode Video in Blender
                  FilledButton.icon(
                    key: const Key('btn_board_render_episode_blender'),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFEA580C),
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: scenes.isEmpty || blenderBusy
                        ? null
                        : () => _renderEpisodeVideo(context),
                    icon: blenderBusy
                        ? (blenderProg.isPaused
                            ? const Icon(Icons.pause, size: 15)
                            : const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              ))
                        : const Icon(Icons.movie_creation_outlined, size: 16),
                    label: Text(
                      blenderBusy
                          ? (blenderProg.isPaused
                              ? 'Pausado (${blenderProg.percent}%)'
                              : 'Renderizando ${blenderProg.percent}%...')
                          : 'Render Episodio MP4 (Blender)',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  // Grid columns selector
                  DropdownButton<int>(
                    value: ep.gridColumns.clamp(2, 4),
                    isDense: true,
                    underline: const SizedBox.shrink(),
                    items: const [
                      DropdownMenuItem(value: 2, child: Text('2 columnas')),
                      DropdownMenuItem(value: 3, child: Text('3 columnas')),
                      DropdownMenuItem(value: 4, child: Text('4 columnas')),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        controller.updateActiveEpisode(
                          ep.copyWith(gridColumns: v),
                        );
                      }
                    },
                  ),
                  // Default aspect ratio for new scenes
                  DropdownButton<String>(
                    value: AspectPreset.all.any((a) => a.code == proj.defaultAspectRatio)
                        ? proj.defaultAspectRatio
                        : '16:9',
                    isDense: true,
                    underline: const SizedBox.shrink(),
                    items: AspectPreset.all
                        .map((p) => DropdownMenuItem(
                              value: p.code,
                              child: Text('Nueva: ${p.label}',
                                  style: const TextStyle(fontSize: 12.5)),
                            ))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) {
                        controller.updateActiveProject(
                          proj.copyWith(defaultAspectRatio: v),
                        );
                      }
                    },
                  ),
                  FilterChip(
                    visualDensity: VisualDensity.compact,
                    label: const Text('Tercios', style: TextStyle(fontSize: 12)),
                    selected: controller.showRuleOfThirds,
                    onSelected: (_) => controller.toggleRuleOfThirds(),
                  ),
                ],
              ),
            ],
          ),
        ),

        // Act Filter Strip (when episode has 5-Act / episodic structure)
        if (ep.acts.isNotEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            decoration: BoxDecoration(
              color: cs.surface,
              border: Border(bottom: BorderSide(color: cs.outlineVariant)),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  Text(
                    'Filtrar por Acto:',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    visualDensity: VisualDensity.compact,
                    label: const Text('Todos', style: TextStyle(fontSize: 11.5)),
                    selected: controller.filterActId == null,
                    onSelected: (_) {
                      if (controller.filterActId != null) {
                        controller.setFilterAct(controller.filterActId);
                      }
                    },
                  ),
                  const SizedBox(width: 6),
                  ...ep.acts.map((act) {
                    final active = controller.filterActId == act.id;
                    final accent = parseHexColor(act.colorHex);
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        visualDensity: VisualDensity.compact,
                        avatar: CircleAvatar(
                          radius: 5,
                          backgroundColor: accent,
                        ),
                        label: Text(act.shortLabel,
                            style: const TextStyle(fontSize: 11.5)),
                        selected: active,
                        onSelected: (_) => controller.setFilterAct(act.id),
                      ),
                    );
                  }),
                ],
              ),
            ),
          )
        else
          // Subtle instruction strip
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            color: cs.surfaceContainerHighest.withValues(alpha: 0.3),
            child: Text(
              'Arrastra cualquier escena desde ⋮⋮ sobre otra viñeta para cambiarla de lugar (se renumeran automáticamente). Usa el selector de proporción y "2 Cols" para mezclar viñetas rectangulares y cuadradas.',
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
            ),
          ),

        // Main Responsive Mixed-Width Grid (supports 1-col & 2-col wide rectangular cards!)
        Expanded(
          child: scenes.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.movie_creation_outlined, size: 48),
                      const SizedBox(height: 10),
                      const Text(
                        'No hay escenas en esta vista',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                      ),
                      const SizedBox(height: 8),
                      FilledButton.icon(
                        onPressed: () => controller.addScene(),
                        icon: const Icon(Icons.add),
                        label: const Text('Crear primera escena'),
                      ),
                    ],
                  ),
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    const spacing = 14.0;
                    const pad = 16.0;
                    final usableW = (constraints.maxWidth - pad * 2).clamp(280.0, 4000.0);

                    int cols = ep.gridColumns.clamp(2, 4);
                    if (usableW < 640) {
                      cols = 1;
                    } else if (usableW < 1020 && cols > 2) {
                      cols = 2;
                    }

                    final singleW = (usableW - spacing * (cols - 1)) / cols;
                    final doubleW = cols >= 2 ? (singleW * 2 + spacing) : singleW;

                    return SingleChildScrollView(
                      padding: const EdgeInsets.all(pad),
                      child: Wrap(
                        spacing: spacing,
                        runSpacing: spacing,
                        children: scenes.map((scene) {
                          final cardW =
                              (scene.colSpan >= 2 && cols >= 2) ? doubleW : singleW;
                          return SizedBox(
                            width: cardW,
                            child: _StoryboardSceneCard(
                              key: ValueKey(scene.id),
                              controller: controller,
                              scene: scene,
                            ),
                          );
                        }).toList(),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _StoryboardSceneCard extends StatefulWidget {
  final StudioController controller;
  final StoryScene scene;

  const _StoryboardSceneCard({
    super.key,
    required this.controller,
    required this.scene,
  });

  @override
  State<_StoryboardSceneCard> createState() => _StoryboardSceneCardState();
}

class _StoryboardSceneCardState extends State<_StoryboardSceneCard> {
  late TextEditingController _contextCtrl;
  Timer? _contextDebounceTimer;
  bool _hasPendingContextEdit = false;
  bool _isDropHovered = false;

  void _onControllerFlush() => _flushContextEdit(immediateSave: true);

  @override
  void initState() {
    super.initState();
    _contextCtrl = TextEditingController(text: widget.scene.contextText);
    widget.controller.registerEditorFlusher(_onControllerFlush);
  }

  @override
  void didUpdateWidget(covariant _StoryboardSceneCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_hasPendingContextEdit &&
        widget.scene.contextText != _contextCtrl.text) {
      _contextCtrl.text = widget.scene.contextText;
    }
  }

  @override
  void dispose() {
    widget.controller.unregisterEditorFlusher(_onControllerFlush);
    _contextDebounceTimer?.cancel();
    _contextCtrl.dispose();
    super.dispose();
  }

  void _scheduleContextSync() {
    _hasPendingContextEdit = true;
    _contextDebounceTimer?.cancel();
    _contextDebounceTimer = Timer(
      const Duration(milliseconds: 250),
      () => _flushContextEdit(immediateSave: false),
    );
  }

  void _flushContextEdit({bool immediateSave = false}) {
    _contextDebounceTimer?.cancel();
    _contextDebounceTimer = null;
    if (!_hasPendingContextEdit) return;
    _hasPendingContextEdit = false;
    widget.controller.updateScene(
      widget.scene.copyWith(contextText: _contextCtrl.text),
      immediateSave: immediateSave,
    );
  }

  Future<void> _openSketch() async {
    _flushContextEdit(immediateSave: false);
    final pngBytes = await showDialog<Uint8List>(
      context: context,
      builder: (_) => SketchCanvasDialog(
        scene: widget.scene,
        sceneNumber: widget.scene.position + 1,
      ),
    );
    if (pngBytes != null) {
      await widget.controller.setSceneImageBytes(widget.scene.id, pngBytes);
    }
  }

  Future<void> _uploadImage() async {
    final files = await FilePicker.pickFiles(type: FileType.image);
    if (files.isEmpty) return;
    final f = files.first;
    final bytes = await f.xFile.readAsBytes();
    if (bytes.isEmpty) return;
    final ext = (f.extension ?? 'png').toLowerCase();
    final mime = ext == 'jpg' || ext == 'jpeg'
        ? 'image/jpeg'
        : (ext == 'webp' ? 'image/webp' : 'image/png');
    await widget.controller.setSceneImageBytes(
      widget.scene.id,
      bytes,
      extension: ext,
      contentType: mime,
    );
  }

  Future<void> _uploadAudio() async {
    final files = await FilePicker.pickFiles(type: FileType.audio);
    if (files.isEmpty) return;
    final f = files.first;
    final bytes = await f.xFile.readAsBytes();
    if (bytes.isEmpty) return;
    final ext = (f.extension ?? 'mp3').toLowerCase();
    final mime = ext == 'wav'
        ? 'audio/wav'
        : (ext == 'ogg' ? 'audio/ogg' : (ext == 'm4a' ? 'audio/mp4' : 'audio/mpeg'));
    await widget.controller.attachAudioBytesToScene(
      sceneId: widget.scene.id,
      bytes: bytes,
      name: f.name.replaceAll(RegExp(r'\.[^.]+$'), ''),
      trackType: 'sfx',
      extension: ext,
      contentType: mime,
    );
  }

  void _openScriptAiModal() {
    _flushContextEdit(immediateSave: true);
    showDialog(
      context: context,
      builder: (_) => SceneScriptAiDialog(
        controller: widget.controller,
        sceneId: widget.scene.id,
      ),
    );
  }

  void _quickCopyPrompt(AiPromptFormat format) {
    _flushContextEdit(immediateSave: true);
    final proj = widget.controller.activeProject;
    final ep = widget.controller.activeEpisode;
    final latestScene = ep.scenes.firstWhere(
      (s) => s.id == widget.scene.id,
      orElse: () => widget.scene,
    );
    final prev = widget.controller.getPreviousScene(latestScene);
    final prompt = AiPromptAssistant.buildMasterPrompt(
      project: proj,
      episode: ep,
      scene: latestScene,
      previousScene: prev,
      format: format,
    );
    final label = format == AiPromptFormat.imageKeyframe
        ? 'Prompt de IMAGEN (Keyframe)'
        : (format == AiPromptFormat.aiAgentSpec
            ? 'Paquete JSON para AGENTE IA'
            : 'Prompt de VIDEO IA');
    Clipboard.setData(ClipboardData(text: prompt));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '$label de Escena #${(widget.scene.position + 1).toString().padLeft(2, '0')} copiado.',
        ),
      ),
    );
  }

  Future<bool> _ensureBlenderReady() async {
    if (widget.controller.blenderConfig.isReady) return true;
    await showDialog(
      context: context,
      builder: (_) => BlenderConfigDialog(controller: widget.controller),
    );
    return widget.controller.blenderConfig.isReady;
  }

  Future<void> _renderBlenderPreview() async {
    _flushContextEdit(immediateSave: true);
    if (!await _ensureBlenderReady()) return;
    final res =
        await widget.controller.renderScenePreviewWithBlender(widget.scene.id);
    if (!mounted) return;
    final numStr = (widget.scene.position + 1).toString().padLeft(2, '0');
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          res.cancelled
              ? '⏹ Renderizado cancelado por el usuario.'
              : (res.ok
                  ? '✅ Preview 3D de Escena #$numStr renderizado y cargado al Storyboard.'
                  : '❌ Error en Blender: ${res.stderrText.isNotEmpty ? res.stderrText : "código ${res.exitCode}"}'),
        ),
      ),
    );
  }

  Future<void> _renderBlenderVideoClip() async {
    _flushContextEdit(immediateSave: true);
    if (!await _ensureBlenderReady()) return;
    if (!mounted) return;
    final numStr = (widget.scene.position + 1).toString().padLeft(2, '0');
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Renderizando clip MP4 de Escena #$numStr en Blender 3D...',
        ),
      ),
    );
    final res =
        await widget.controller.renderSceneVideoWithBlender(widget.scene.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 6),
        content: Text(
          res.cancelled
              ? '⏹ Renderizado de Escena #$numStr cancelado.'
              : (res.ok
                  ? '✅ Clip MP4 de Escena #$numStr listo: ${res.outputFilePath}'
                  : '❌ Error en Blender: ${res.stderrText.isNotEmpty ? res.stderrText : "código ${res.exitCode}"}'),
        ),
        action: res.ok && res.outputFilePath != null
            ? SnackBarAction(
                label: 'Abrir carpeta',
                onPressed: () => widget.controller.blenderService
                    .revealPathInExplorer(res.outputFilePath!),
              )
            : null,
      ),
    );
  }

  Future<void> _openInBlenderGui() async {
    _flushContextEdit(immediateSave: true);
    if (!await _ensureBlenderReady()) return;
    final res = await widget.controller.openSceneInBlenderGui(widget.scene.id);
    if (!mounted) return;
    if (!res.ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'No se pudo abrir en Blender: ${res.stderrText.isNotEmpty ? res.stderrText : "código ${res.exitCode}"}',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final scene = widget.scene;
    final proj = widget.controller.activeProject;
    final prev = widget.controller.getPreviousScene(scene);
    final preset = AspectPreset.fromCode(scene.aspectRatio);
    final numStr = (scene.position + 1).toString().padLeft(2, '0');
    final location = proj.findLocation(scene.locationId);
    final report = AiPromptAssistant.evaluateContext(
      project: proj,
      scene: scene,
      previousScene: prev,
    );
    final isRecordingThis =
        widget.controller.audioService.recordingSceneId == scene.id;
    final hasEndFrame =
        scene.endFrameImageUrl != null && scene.endFrameImageUrl!.isNotEmpty;

    final cardContent = Card(
      elevation: _isDropHovered ? 6 : 1,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: _isDropHovered ? cs.primary : cs.outlineVariant,
          width: _isDropHovered ? 2.5 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // TOP BAR: Drag Handle + Scene Number + Title + Duration + Move
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
            child: Row(
              children: [
                Draggable<String>(
                  data: scene.id,
                  feedback: Material(
                    elevation: 10,
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      width: 240,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: cs.primaryContainer,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: cs.primary, width: 2),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.drag_indicator, color: cs.primary),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '#$numStr · ${scene.title}',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: cs.onPrimaryContainer,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  child: Tooltip(
                    message: 'Arrastra para cambiar esta escena de lugar',
                    child: MouseRegion(
                      cursor: SystemMouseCursors.grab,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Icon(
                          Icons.drag_indicator,
                          size: 18,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ),

                // Scene Number Badge
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: cs.primary,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '#$numStr',
                    style: TextStyle(
                      color: cs.onPrimary,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
                const SizedBox(width: 8),

                // Title
                Expanded(
                  child: InkWell(
                    onTap: _openScriptAiModal,
                    child: Text(
                      scene.title.isEmpty ? 'Escena #$numStr' : scene.title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),

                // Duration chip
                InkWell(
                  onTap: _openScriptAiModal,
                  borderRadius: BorderRadius.circular(6),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: cs.surface,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: cs.outlineVariant),
                    ),
                    child: Text(
                      '${scene.durationSec.toStringAsFixed(scene.durationSec == scene.durationSec.roundToDouble() ? 0 : 1)}s',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),

                // Quick reorder arrows
                IconButton(
                  tooltip: 'Mover antes',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                  onPressed: scene.position == 0
                      ? null
                      : () => widget.controller.moveSceneByDelta(scene.id, -1),
                  icon: const Icon(Icons.chevron_left, size: 18),
                ),
                IconButton(
                  tooltip: 'Mover después',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                  onPressed: () =>
                      widget.controller.moveSceneByDelta(scene.id, 1),
                  icon: const Icon(Icons.chevron_right, size: 18),
                ),
              ],
            ),
          ),

          // CONFIGURABLE ASPECT RATIO VIÑETA (AI KEYFRAME VIEWPORT)
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Container(
                decoration: BoxDecoration(
                  border: Border.all(color: cs.outlineVariant),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: AspectRatio(
                  aspectRatio: preset.ratio,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      SceneVisualFrame(
                        imageUrl: scene.imageUrl,
                        sceneNumber: scene.position + 1,
                        aspectCode: scene.aspectRatio,
                        showThirds: widget.controller.showRuleOfThirds,
                      ),
                      // Top-left shot, camera & AI stage pills
                      Positioned(
                        top: 8,
                        left: 8,
                        child: Wrap(
                          spacing: 4,
                          runSpacing: 4,
                          children: [
                            _overlayPill(scene.shotType.replaceAll('Plano ', ''),
                                Colors.black.withValues(alpha: 0.72)),
                            if (scene.cameraMove != 'Fijo')
                              _overlayPill(scene.cameraMove.split(' ').first,
                                  const Color(0xCCDC2626)),
                            if (hasEndFrame)
                              _overlayPill(
                                  'Start→End', const Color(0xCC059669)),
                          ],
                        ),
                      ),
                      // Top-right aspect ratio badge
                      Positioned(
                        top: 8,
                        right: 8,
                        child: _overlayPill(
                          '${scene.aspectRatio}${scene.colSpan >= 2 ? " · 2x" : ""}',
                          Colors.black.withValues(alpha: 0.68),
                        ),
                      ),
                      // Bottom floating AI-First action bar (Keyframe first, Sketch optional)
                      Positioned(
                        left: 8,
                        right: 8,
                        bottom: 8,
                        child: Wrap(
                          spacing: 5,
                          runSpacing: 4,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Wrap(
                              spacing: 5,
                              runSpacing: 4,
                              children: [
                                _frameActionBtn(
                                  icon: Icons.add_photo_alternate_outlined,
                                  label: 'Keyframe',
                                  onTap: _uploadImage,
                                ),
                                _frameActionBtn(
                                  icon: Icons.draw_outlined,
                                  label: 'Boceto',
                                  onTap: _openSketch,
                                ),
                                _frameActionBtn(
                                  icon: widget.controller.blenderService
                                          .isSceneRendering(scene.id)
                                      ? Icons.hourglass_top_rounded
                                      : Icons.view_in_ar_rounded,
                                  label: widget.controller.blenderService
                                          .isSceneRendering(scene.id)
                                      ? '3D...'
                                      : 'Render 3D',
                                  color: const Color(0xDDEA580C),
                                  onTap: widget.controller.blenderService
                                          .isSceneRendering(scene.id)
                                      ? () {}
                                      : _renderBlenderPreview,
                                ),
                              ],
                            ),
                            _frameActionBtn(
                              icon: Icons.auto_awesome,
                              label: 'IA ${report.score}%',
                              color: report.score >= 85
                                  ? const Color(0xDD059669)
                                  : (report.score >= 60
                                      ? const Color(0xDDD97706)
                                      : const Color(0xDDDC2626)),
                              onTap: _openScriptAiModal,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // AI PIPELINE STATUS, ACT & TOOL STRIP
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 4),
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (widget.controller.activeEpisode.findAct(scene.actId)
                    case final linkedAct?)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: parseHexColor(linkedAct.colorHex)
                          .withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: parseHexColor(linkedAct.colorHex)
                            .withValues(alpha: 0.45),
                      ),
                    ),
                    child: Text(
                      linkedAct.shortLabel,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: parseHexColor(linkedAct.colorHex),
                      ),
                    ),
                  ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: cs.primaryContainer.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    scene.status,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: cs.onPrimaryContainer,
                    ),
                  ),
                ),
                if (scene.temporaryModifiers.trim().isNotEmpty)
                  Tooltip(
                    message:
                        'Modificador temporal de trama:\n${scene.temporaryModifiers.trim()}',
                    child: InkWell(
                      onTap: _openScriptAiModal,
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFFD97706).withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color:
                                const Color(0xFFD97706).withValues(alpha: 0.45),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.auto_fix_high_outlined,
                              size: 11,
                              color: Color(0xFFB45309),
                            ),
                            const SizedBox(width: 3),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 130),
                              child: Text(
                                scene.temporaryModifiers.trim(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFFB45309),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                Text(
                  scene.targetAiTool,
                  style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
                ),
              ],
            ),
          ),

          // DIMENSION & AI QUICK-COPY STRIP
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Wrap(
                  spacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    DropdownButton<String>(
                      value: AspectPreset.all.any((a) => a.code == scene.aspectRatio)
                          ? scene.aspectRatio
                          : '16:9',
                      isDense: true,
                      underline: const SizedBox.shrink(),
                      style: TextStyle(fontSize: 12, color: cs.onSurface),
                      items: AspectPreset.all
                          .map((p) => DropdownMenuItem(
                                value: p.code,
                                child: Text(p.code,
                                    style: const TextStyle(fontSize: 12)),
                              ))
                          .toList(),
                      onChanged: (val) {
                        if (val == null) return;
                        final nextSpan = val == '21:9'
                            ? 2
                            : (['1:1', '3:4', '9:16'].contains(val)
                                ? 1
                                : scene.colSpan);
                        widget.controller.updateScene(
                          scene.copyWith(aspectRatio: val, colSpan: nextSpan),
                        );
                      },
                    ),
                    InkWell(
                      onTap: () => widget.controller.updateScene(
                        scene.copyWith(colSpan: scene.colSpan >= 2 ? 1 : 2),
                      ),
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          color: scene.colSpan >= 2
                              ? cs.primaryContainer
                              : cs.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          scene.colSpan >= 2 ? '⬌ 2 Cols' : '▭ 1 Col',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: scene.colSpan >= 2
                                ? cs.onPrimaryContainer
                                : cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Renderizar clip MP4 en Blender 3D',
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints(minWidth: 28, minHeight: 28),
                      onPressed: widget.controller.blenderService
                              .isSceneRendering(scene.id)
                          ? null
                          : _renderBlenderVideoClip,
                      icon: const Icon(
                        Icons.video_camera_back_outlined,
                        size: 17,
                        color: Color(0xFFEA580C),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Abrir escena .blend en Blender',
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints(minWidth: 28, minHeight: 28),
                      onPressed: widget.controller.blenderService
                              .isSceneRendering(scene.id)
                          ? null
                          : _openInBlenderGui,
                      icon: const Icon(Icons.view_in_ar_outlined, size: 17),
                    ),
                    IconButton(
                      tooltip: 'Copiar Prompt de IMAGEN (Keyframe)',
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints(minWidth: 28, minHeight: 28),
                      onPressed: () =>
                          _quickCopyPrompt(AiPromptFormat.imageKeyframe),
                      icon: const Icon(Icons.photo_filter_outlined, size: 17),
                    ),
                    IconButton(
                      tooltip: 'Copiar Prompt de VIDEO IA',
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints(minWidth: 28, minHeight: 28),
                      onPressed: () =>
                          _quickCopyPrompt(AiPromptFormat.videoMotion),
                      icon: const Icon(Icons.movie_filter_outlined, size: 17),
                    ),
                    IconButton(
                      tooltip: 'Duplicar escena',
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints(minWidth: 28, minHeight: 28),
                      onPressed: () =>
                          widget.controller.duplicateScene(scene.id),
                      icon: const Icon(Icons.control_point_duplicate, size: 17),
                    ),
                    IconButton(
                      tooltip: 'Eliminar escena',
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints(minWidth: 28, minHeight: 28),
                      onPressed: () => widget.controller.deleteScene(scene.id),
                      icon: Icon(Icons.delete_outline,
                          size: 17, color: cs.error),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // CONTEXT TEXT BELOW THE VIÑETA
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 4, 10, 6),
            child: TextField(
              controller: _contextCtrl,
              maxLines: 3,
              minLines: 2,
              style: const TextStyle(fontSize: 12.5, height: 1.35),
              decoration: InputDecoration(
                hintText: 'Contexto de lo que ocurre en esta escena...',
                isDense: true,
                contentPadding: const EdgeInsets.all(8),
                filled: true,
                fillColor: cs.surfaceContainerLowest,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: cs.outlineVariant),
                ),
              ),
              onChanged: (_) => _scheduleContextSync(),
            ),
          ),

          // DIALOGUE QUOTE BAR
          if (scene.dialogueText.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
              child: Container(
                padding: const EdgeInsets.only(left: 8, top: 2, bottom: 2),
                decoration: BoxDecoration(
                  border: Border(left: BorderSide(color: cs.primary, width: 2.5)),
                ),
                child: Text(
                  scene.dialogueText,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontStyle: FontStyle.italic,
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ),
            ),

          // CHARACTERS + LOCATION PILLS
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Wrap(
              spacing: 5,
              runSpacing: 4,
              children: [
                if (location != null)
                  _metaBadge(
                    icon: Icons.landscape_outlined,
                    label: location.name,
                    cs: cs,
                  ),
                ...scene.characterIds.map((cid) {
                  final ch = proj.findCharacter(cid);
                  if (ch == null) return const SizedBox.shrink();
                  return Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: cs.surfaceContainerHighest.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: cs.outlineVariant),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: parseHexColor(ch.colorHex),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(ch.name, style: const TextStyle(fontSize: 11.5)),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),

          // AUDIO TRACKS + VOICE RECORDER FOOTER
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: cs.outlineVariant)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (scene.audioTracks.isNotEmpty) ...[
                  ...scene.audioTracks.map((track) {
                    final playing =
                        widget.controller.audioService.playingTrackId == track.id;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 5),
                      padding:
                          const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: cs.surfaceContainerHighest.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          InkWell(
                            onTap: () => widget.controller
                                .toggleAudioTrackPlayback(track),
                            child: Icon(
                              playing ? Icons.stop_circle : Icons.play_circle,
                              size: 18,
                              color: cs.primary,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              track.name,
                              style: const TextStyle(fontSize: 12),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (track.durationSec > 0)
                            Text(
                              formatDurationShort(track.durationSec),
                              style: TextStyle(
                                fontSize: 11,
                                fontFamily: 'monospace',
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          const SizedBox(width: 4),
                          InkWell(
                            onTap: () => widget.controller
                                .deleteAudioTrack(scene.id, track.id),
                            child: Icon(Icons.close,
                                size: 15, color: cs.onSurfaceVariant),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        if (isRecordingThis)
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: cs.error,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4),
                              visualDensity: VisualDensity.compact,
                            ),
                            onPressed: () =>
                                widget.controller.stopVoiceRecordingAndAttach(),
                            icon: const Icon(Icons.stop, size: 14),
                            label: Text(
                              formatDurationShort(widget.controller.audioService
                                  .currentRecordingSeconds),
                              style: const TextStyle(fontSize: 11.5),
                            ),
                          )
                        else
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 9, vertical: 4),
                              visualDensity: VisualDensity.compact,
                            ),
                            onPressed: () async {
                              final ok = await widget.controller
                                  .startVoiceRecording(scene.id);
                              if (!ok && context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Micrófono no disponible o permiso denegado. Usa el botón de Audio para subir un archivo.',
                                    ),
                                  ),
                                );
                              }
                            },
                            icon: const Icon(Icons.mic_none, size: 14),
                            label: const Text('Voz',
                                style: TextStyle(fontSize: 11.5)),
                          ),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 9, vertical: 4),
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: _uploadAudio,
                          icon:
                              const Icon(Icons.music_note_outlined, size: 14),
                          label: const Text('Audio',
                              style: TextStyle(fontSize: 11.5)),
                        ),
                      ],
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: _openScriptAiModal,
                      child: const Text('Guión & IA →',
                          style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return DragTarget<String>(
      onWillAcceptWithDetails: (details) => details.data != scene.id,
      onMove: (_) {
        if (!_isDropHovered) setState(() => _isDropHovered = true);
      },
      onLeave: (_) {
        if (_isDropHovered) setState(() => _isDropHovered = false);
      },
      onAcceptWithDetails: (details) {
        setState(() => _isDropHovered = false);
        widget.controller.reorderSceneByIds(details.data, scene.id);
      },
      builder: (context, _, _) => cardContent,
    );
  }

  Widget _overlayPill(String text, Color bg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _frameActionBtn({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    Color? color,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: color ?? Colors.black.withValues(alpha: 0.76),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: Colors.white),
            const SizedBox(width: 4),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _metaBadge({
    required IconData icon,
    required String label,
    required ColorScheme cs,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: cs.secondaryContainer.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: cs.onSecondaryContainer),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(fontSize: 11.5, color: cs.onSecondaryContainer),
          ),
        ],
      ),
    );
  }
}
