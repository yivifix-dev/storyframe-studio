import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../models/storyboard_models.dart';
import '../state/studio_controller.dart';
import 'procedural_sketch_art.dart';
import 'scene_script_ai_sheet.dart';

/// Espacio de trabajo tipo Lámina / Hoja de Storyboard (Contact Sheet):
/// - Muestra todos los recuadros juntos en un mismo espacio limpio.
/// - Círculo en la esquina superior izquierda de cada recuadro con el número de escena.
/// - Texto de contexto debajo de cada cuadro con botón para mostrarlo u ocultarlo.
/// - Drag & drop para reordenar escenas y clic para editar/subir Keyframe o Prompts IA.
class StoryboardSheetView extends StatefulWidget {
  final StudioController controller;

  const StoryboardSheetView({super.key, required this.controller});

  @override
  State<StoryboardSheetView> createState() => _StoryboardSheetViewState();
}

class _StoryboardSheetViewState extends State<StoryboardSheetView> {
  int _columns = 5;
  bool _uniformAspect = true;
  bool _showAllEpisodes = false;

  Future<void> _quickUploadKeyframe(StoryScene scene) async {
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
      scene.id,
      bytes,
      extension: ext,
      contentType: mime,
    );
  }

  List<_SheetEntry> _collectEntries() {
    final proj = widget.controller.activeProject;
    final filterChar = widget.controller.filterCharacterId;

    if (!_showAllEpisodes) {
      final ep = widget.controller.activeEpisode;
      final scenes = widget.controller.visibleScenes;
      return scenes
          .map((s) => _SheetEntry(
                episode: ep,
                scene: s,
                displayNumber: s.position + 1,
                canReorder: true,
              ))
          .toList();
    }

    final entries = <_SheetEntry>[];
    int runningNum = 1;
    for (final ep in proj.episodes) {
      final ordered = List<StoryScene>.from(ep.scenes)
        ..sort((a, b) => a.position.compareTo(b.position));
      for (final s in ordered) {
        if (filterChar != null && !s.characterIds.contains(filterChar)) {
          continue;
        }
        entries.add(_SheetEntry(
          episode: ep,
          scene: s,
          displayNumber: runningNum++,
          canReorder: false,
        ));
      }
    }
    return entries;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final proj = widget.controller.activeProject;
    final ep = widget.controller.activeEpisode;
    final showCaptions = widget.controller.showSheetCaptions;
    final entries = _collectEntries();

    // Clean neutral sheet canvas inspired by classic storyboard boards
    final sheetBg = isDark ? const Color(0xFF1A1B1E) : const Color(0xFFE7E7E4);

    return Column(
      children: [
        // SHEET WORKSPACE TOOLBAR
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: cs.surface,
            border: Border(bottom: BorderSide(color: cs.outlineVariant)),
          ),
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.view_module_outlined, size: 19),
                  const SizedBox(width: 8),
                  Text(
                    _showAllEpisodes
                        ? 'Lámina completa · ${proj.title}'
                        : 'Lámina · Ep. ${ep.episodeNumber}: ${ep.title}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14.5,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: cs.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${entries.length} cuadros',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  // EXPLICIT BUTTON TO SHOW OR HIDE CAPTIONS UNDER FRAMES
                  FilledButton.tonalIcon(
                    key: const Key('btn_toggle_sheet_captions'),
                    onPressed: widget.controller.toggleSheetCaptions,
                    icon: Icon(
                      showCaptions
                          ? Icons.subtitles_outlined
                          : Icons.subtitles_off_outlined,
                      size: 17,
                    ),
                    label: Text(
                      showCaptions ? 'Ocultar textos' : 'Ver textos',
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  ),

                  // Scope: Active Episode vs All Episodes
                  SegmentedButton<bool>(
                    showSelectedIcon: false,
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                    ),
                    segments: const [
                      ButtonSegment(
                        value: false,
                        label: Text('Episodio', style: TextStyle(fontSize: 12)),
                      ),
                      ButtonSegment(
                        value: true,
                        label: Text('Todo el proyecto',
                            style: TextStyle(fontSize: 12)),
                      ),
                    ],
                    selected: {_showAllEpisodes},
                    onSelectionChanged: (s) =>
                        setState(() => _showAllEpisodes = s.first),
                  ),

                  // Uniform 16:9 sheet vs Real aspect ratio per frame
                  FilterChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(
                      _uniformAspect ? 'Cuadros 16:9' : 'Proporción real',
                      style: const TextStyle(fontSize: 12),
                    ),
                    selected: !_uniformAspect,
                    onSelected: (_) =>
                        setState(() => _uniformAspect = !_uniformAspect),
                  ),

                  // Columns per row (3..6)
                  DropdownButton<int>(
                    value: _columns,
                    isDense: true,
                    underline: const SizedBox.shrink(),
                    items: const [
                      DropdownMenuItem(value: 3, child: Text('3 por fila')),
                      DropdownMenuItem(value: 4, child: Text('4 por fila')),
                      DropdownMenuItem(value: 5, child: Text('5 por fila')),
                      DropdownMenuItem(value: 6, child: Text('6 por fila')),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _columns = v);
                    },
                  ),
                ],
              ),
            ],
          ),
        ),

        // UNIFIED STORYBOARD CONTACT SHEET CANVAS
        Expanded(
          child: Container(
            width: double.infinity,
            color: sheetBg,
            child: LayoutBuilder(
              builder: (context, constraints) {
                const pad = 28.0;
                const hGap = 24.0;
                const vGap = 24.0;
                final usableW =
                    (constraints.maxWidth - pad * 2).clamp(240.0, 4000.0);

                int cols = _columns;
                if (usableW < 520) {
                  cols = 2;
                } else if (usableW < 820 && cols > 3) {
                  cols = 3;
                } else if (usableW < 1100 && cols > 4) {
                  cols = 4;
                }

                final singleW = (usableW - hGap * (cols - 1)) / cols;
                final doubleW = cols >= 2 ? (singleW * 2 + hGap) : singleW;

                return SingleChildScrollView(
                  padding: const EdgeInsets.all(pad),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: hGap,
                        runSpacing: vGap,
                        crossAxisAlignment: WrapCrossAlignment.start,
                        children: [
                          ...entries.map((entry) {
                            final useWide = !_uniformAspect &&
                                entry.scene.colSpan >= 2 &&
                                cols >= 2;
                            final tileW = useWide ? doubleW : singleW;
                            return SizedBox(
                              width: tileW,
                              child: _SheetPanelTile(
                                key: ValueKey('sheet_${entry.scene.id}'),
                                entry: entry,
                                showCaption: showCaptions,
                                uniformAspect: _uniformAspect,
                                showEpisodeBadge: _showAllEpisodes,
                                showThirds: widget.controller.showRuleOfThirds,
                                onTapOpen: () {
                                  if (_showAllEpisodes &&
                                      entry.episode.id !=
                                          widget.controller.activeEpisode.id) {
                                    widget.controller
                                        .selectEpisode(entry.episode.id);
                                  }
                                  showDialog(
                                    context: context,
                                    builder: (_) => SceneScriptAiDialog(
                                      controller: widget.controller,
                                      sceneId: entry.scene.id,
                                    ),
                                  );
                                },
                                onQuickUpload: () {
                                  if (_showAllEpisodes &&
                                      entry.episode.id !=
                                          widget.controller.activeEpisode.id) {
                                    widget.controller
                                        .selectEpisode(entry.episode.id);
                                  }
                                  _quickUploadKeyframe(entry.scene);
                                },
                                onDropReorder: (draggedId) {
                                  if (entry.canReorder) {
                                    widget.controller.reorderSceneByIds(
                                      draggedId,
                                      entry.scene.id,
                                    );
                                  }
                                },
                              ),
                            );
                          }),

                          // Quick "+ Nueva escena" sheet card at the end
                          SizedBox(
                            width: singleW,
                            child: _AddSceneSheetTile(
                              onTap: () => widget.controller.addScene(),
                            ),
                          ),
                        ],
                      ),

                      // Classic bottom-right title stamp (like "STORYBOARD" stamp in reference!)
                      const SizedBox(height: 32),
                      Align(
                        alignment: Alignment.centerRight,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              'STORYBOARD',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 2.2,
                                color: isDark
                                    ? Colors.white70
                                    : const Color(0xFF1C1917),
                              ),
                            ),
                            Text(
                              proj.title.toUpperCase(),
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.4,
                                color: isDark
                                    ? Colors.white54
                                    : const Color(0xFF57534E),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _SheetEntry {
  final StoryEpisode episode;
  final StoryScene scene;
  final int displayNumber;
  final bool canReorder;

  const _SheetEntry({
    required this.episode,
    required this.scene,
    required this.displayNumber,
    required this.canReorder,
  });
}

class _SheetPanelTile extends StatefulWidget {
  final _SheetEntry entry;
  final bool showCaption;
  final bool uniformAspect;
  final bool showEpisodeBadge;
  final bool showThirds;
  final VoidCallback onTapOpen;
  final VoidCallback onQuickUpload;
  final ValueChanged<String> onDropReorder;

  const _SheetPanelTile({
    super.key,
    required this.entry,
    required this.showCaption,
    required this.uniformAspect,
    required this.showEpisodeBadge,
    required this.showThirds,
    required this.onTapOpen,
    required this.onQuickUpload,
    required this.onDropReorder,
  });

  @override
  State<_SheetPanelTile> createState() => _SheetPanelTileState();
}

class _SheetPanelTileState extends State<_SheetPanelTile> {
  bool _hovered = false;
  bool _dropHovered = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scene = widget.entry.scene;
    final numLabel = '${widget.entry.displayNumber}';
    final ratio = widget.uniformAspect
        ? (16 / 9)
        : AspectPreset.fromCode(scene.aspectRatio).ratio;

    final borderColor = _dropHovered
        ? cs.primary
        : (isDark ? const Color(0xFF52525B) : const Color(0xFF27272A));
    final circleBg = isDark ? const Color(0xFF27272A) : Colors.white;
    final circleText = isDark ? Colors.white : const Color(0xFF18181B);
    final captionText = scene.contextText.trim().isNotEmpty
        ? scene.contextText.trim()
        : (scene.title.trim().isNotEmpty
            ? scene.title.trim()
            : 'Escena $numLabel');

    final tileBody = MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // FRAME WITH OVERLAPPING TOP-LEFT CIRCLE NUMBER BADGE (EXACT REFERENCE STYLE!)
          Padding(
            padding: const EdgeInsets.only(top: 10, left: 10),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                GestureDetector(
                  onTap: widget.onTapOpen,
                  child: Container(
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: borderColor,
                        width: _dropHovered ? 2.5 : 1.3,
                      ),
                      boxShadow: _hovered
                          ? const [
                              BoxShadow(
                                color: Color(0x22000000),
                                blurRadius: 10,
                                offset: Offset(0, 4),
                              ),
                            ]
                          : null,
                    ),
                    child: AspectRatio(
                      aspectRatio: ratio,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          SceneVisualFrame(
                            imageUrl: scene.imageUrl,
                            sceneNumber: widget.entry.displayNumber,
                            aspectCode: scene.aspectRatio,
                            showThirds: widget.showThirds,
                          ),
                          if (widget.showEpisodeBadge)
                            Positioned(
                              top: 5,
                              right: 5,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 5, vertical: 1),
                                color: Colors.black.withValues(alpha: 0.65),
                                child: Text(
                                  'Ep.${widget.entry.episode.episodeNumber}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          // Subtle hover actions (invisible when resting so sheet stays ultra-clean)
                          if (_hovered)
                            Positioned(
                              right: 6,
                              bottom: 6,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _miniHoverBtn(
                                    icon: Icons.add_photo_alternate_outlined,
                                    tooltip: 'Subir Keyframe',
                                    onTap: widget.onQuickUpload,
                                  ),
                                  const SizedBox(width: 4),
                                  _miniHoverBtn(
                                    icon: Icons.auto_awesome,
                                    tooltip: 'Abrir Guión & Prompts IA',
                                    onTap: widget.onTapOpen,
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),

                // TOP-LEFT NUMBERED CIRCLE OVERLAPPING THE CORNER
                Positioned(
                  top: -12,
                  left: -12,
                  child: Tooltip(
                    message: widget.entry.canReorder
                        ? 'Escena $numLabel — Arrastra para cambiar de lugar'
                        : 'Escena $numLabel (Ep. ${widget.entry.episode.episodeNumber})',
                    child: Container(
                      width: 28,
                      height: 28,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: circleBg,
                        shape: BoxShape.circle,
                        border: Border.all(color: borderColor, width: 1.5),
                      ),
                      child: Text(
                        numLabel,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: circleText,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // OPTIONAL CAPTION TEXT UNDERNEATH EACH FRAME
          if (widget.showCaption)
            Padding(
              padding: const EdgeInsets.only(left: 10, top: 7),
              child: InkWell(
                onTap: widget.onTapOpen,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$numLabel. $captionText',
                      key: Key('sheet_caption_${scene.id}'),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.32,
                        fontWeight: FontWeight.w500,
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.88)
                            : const Color(0xFF1C1917),
                      ),
                    ),
                    if (scene.durationSec > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          '${scene.shotType.replaceAll("Plano ", "")} · ${scene.durationSec.toStringAsFixed(scene.durationSec == scene.durationSec.roundToDouble() ? 0 : 1)}s',
                          style: TextStyle(
                            fontSize: 10.5,
                            color: isDark
                                ? Colors.white54
                                : const Color(0xFF57534E),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );

    if (!widget.entry.canReorder) return tileBody;

    return DragTarget<String>(
      onWillAcceptWithDetails: (d) => d.data != scene.id,
      onMove: (_) {
        if (!_dropHovered) setState(() => _dropHovered = true);
      },
      onLeave: (_) {
        if (_dropHovered) setState(() => _dropHovered = false);
      },
      onAcceptWithDetails: (d) {
        setState(() => _dropHovered = false);
        widget.onDropReorder(d.data);
      },
      builder: (context, _, _) => Draggable<String>(
        data: scene.id,
        feedback: Material(
          elevation: 10,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            width: 190,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: cs.primaryContainer,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: cs.primary, width: 2),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 12,
                  backgroundColor: cs.primary,
                  foregroundColor: cs.onPrimary,
                  child: Text(numLabel,
                      style: const TextStyle(
                          fontSize: 11, fontWeight: FontWeight.w800)),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    scene.title.isEmpty ? 'Escena $numLabel' : scene.title,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                      color: cs.onPrimaryContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        childWhenDragging: Opacity(opacity: 0.35, child: tileBody),
        child: tileBody,
      ),
    );
  }

  Widget _miniHoverBtn({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.78),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Icon(icon, size: 14, color: Colors.white),
        ),
      ),
    );
  }
}

class _AddSceneSheetTile extends StatelessWidget {
  final VoidCallback onTap;

  const _AddSceneSheetTile({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = isDark ? Colors.white60 : const Color(0xFF57534E);
    return Padding(
      padding: const EdgeInsets.only(top: 10, left: 10),
      child: InkWell(
        onTap: onTap,
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: Container(
            decoration: BoxDecoration(
              border: Border.all(
                color: fg.withValues(alpha: 0.45),
                width: 1.2,
              ),
              color: isDark
                  ? Colors.white.withValues(alpha: 0.04)
                  : Colors.white.withValues(alpha: 0.45),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.add_circle_outline, size: 24, color: fg),
                const SizedBox(height: 4),
                Text(
                  'Añadir cuadro',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: fg,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
