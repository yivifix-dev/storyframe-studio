import 'dart:async';
import 'package:flutter/material.dart';
import '../models/storyboard_models.dart';
import '../state/studio_controller.dart';
import 'procedural_sketch_art.dart';
import 'scene_script_ai_sheet.dart';

class TimelineAnimaticView extends StatelessWidget {
  final StudioController controller;

  const TimelineAnimaticView({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final ep = controller.activeEpisode;
    final scenes = controller.visibleScenes;
    final cs = Theme.of(context).colorScheme;

    double cursor = 0;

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
                    'Línea de Tiempo y Animatic — Ep. ${ep.episodeNumber}: ${ep.title}',
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 15),
                  ),
                  Text(
                    'Duración total: ${formatDurationShort(ep.totalDurationSec)} · ${scenes.length} escenas · ${ep.totalAudioCount} pistas de audio',
                    style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                  ),
                ],
              ),
              FilledButton.icon(
                onPressed: scenes.isEmpty
                    ? null
                    : () => showDialog(
                          context: context,
                          builder: (_) => AnimaticPlayerDialog(
                            controller: controller,
                            scenes: scenes,
                          ),
                        ),
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('Reproducir Animatic'),
              ),
            ],
          ),
        ),
        Expanded(
          child: scenes.isEmpty
              ? const Center(child: Text('No hay escenas en la línea de tiempo.'))
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Proportional visual timeline bar
                      Card(
                        margin: EdgeInsets.zero,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(color: cs.outlineVariant),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Pista Visual (ancho proporcional a la duración en segundos)',
                                style: TextStyle(
                                    fontWeight: FontWeight.w700, fontSize: 13),
                              ),
                              const SizedBox(height: 10),
                              SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: scenes.map((s) {
                                    final w =
                                        (s.durationSec * 36).clamp(120.0, 360.0);
                                    final numStr = (s.position + 1)
                                        .toString()
                                        .padLeft(2, '0');
                                    return Container(
                                      width: w,
                                      margin: const EdgeInsets.only(right: 8),
                                      child: InkWell(
                                        onTap: () => showDialog(
                                          context: context,
                                          builder: (_) => SceneScriptAiDialog(
                                            controller: controller,
                                            sceneId: s.id,
                                          ),
                                        ),
                                        borderRadius: BorderRadius.circular(10),
                                        child: Container(
                                          decoration: BoxDecoration(
                                            borderRadius:
                                                BorderRadius.circular(10),
                                            border: Border.all(
                                                color: cs.outlineVariant),
                                            color: cs.surface,
                                          ),
                                          clipBehavior: Clip.antiAlias,
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              SizedBox(
                                                height: 76,
                                                child: Stack(
                                                  fit: StackFit.expand,
                                                  children: [
                                                    SceneVisualFrame(
                                                      imageUrl: s.imageUrl,
                                                      sceneNumber:
                                                          s.position + 1,
                                                      aspectCode: s.aspectRatio,
                                                    ),
                                                    Positioned(
                                                      top: 4,
                                                      left: 4,
                                                      child: Container(
                                                        padding:
                                                            const EdgeInsets
                                                                .symmetric(
                                                                horizontal: 6,
                                                                vertical: 2),
                                                        decoration:
                                                            BoxDecoration(
                                                          color: cs.primary,
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(5),
                                                        ),
                                                        child: Text(
                                                          '#$numStr',
                                                          style: TextStyle(
                                                            color: cs.onPrimary,
                                                            fontSize: 11,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                    Positioned(
                                                      bottom: 4,
                                                      right: 4,
                                                      child: Container(
                                                        padding:
                                                            const EdgeInsets
                                                                .symmetric(
                                                                horizontal: 6,
                                                                vertical: 2),
                                                        decoration:
                                                            BoxDecoration(
                                                          color: Colors.black
                                                              .withValues(
                                                                  alpha: 0.72),
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(5),
                                                        ),
                                                        child: Text(
                                                          '${s.durationSec}s',
                                                          style:
                                                              const TextStyle(
                                                            color: Colors.white,
                                                            fontSize: 11,
                                                            fontFamily:
                                                                'monospace',
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              Padding(
                                                padding:
                                                    const EdgeInsets.all(6),
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      s.title,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: const TextStyle(
                                                          fontSize: 12,
                                                          fontWeight:
                                                              FontWeight.w600),
                                                    ),
                                                    const SizedBox(height: 2),
                                                    Text(
                                                      s.audioTracks.isEmpty
                                                          ? 'Sin audio'
                                                          : '🎙️ ${s.audioTracks.length} pista(s)',
                                                      style: TextStyle(
                                                        fontSize: 11,
                                                        color: s.audioTracks
                                                                .isEmpty
                                                            ? cs.onSurfaceVariant
                                                            : cs.primary,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Timing breakdown table
                      Card(
                        margin: EdgeInsets.zero,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(color: cs.outlineVariant),
                        ),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: DataTable(
                            columns: const [
                              DataColumn(label: Text('#')),
                              DataColumn(label: Text('Escena')),
                              DataColumn(label: Text('Código de tiempo')),
                              DataColumn(label: Text('Duración')),
                              DataColumn(label: Text('Formato')),
                              DataColumn(label: Text('Audio / Voz')),
                            ],
                            rows: scenes.map((s) {
                              final start = formatDurationShort(cursor);
                              cursor += s.durationSec;
                              final end = formatDurationShort(cursor);
                              final numStr =
                                  (s.position + 1).toString().padLeft(2, '0');
                              return DataRow(cells: [
                                DataCell(Text('#$numStr',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontFamily: 'monospace'))),
                                DataCell(Text(s.title)),
                                DataCell(Text('$start → $end',
                                    style: const TextStyle(
                                        fontFamily: 'monospace'))),
                                DataCell(Text('${s.durationSec}s')),
                                DataCell(Text(s.aspectRatio)),
                                DataCell(
                                  s.audioTracks.isEmpty
                                      ? TextButton(
                                          onPressed: () => showDialog(
                                            context: context,
                                            builder: (_) => SceneScriptAiDialog(
                                              controller: controller,
                                              sceneId: s.id,
                                            ),
                                          ),
                                          child: const Text('+ Añadir audio'),
                                        )
                                      : Wrap(
                                          spacing: 6,
                                          children: s.audioTracks
                                              .map((t) => ActionChip(
                                                    visualDensity:
                                                        VisualDensity.compact,
                                                    avatar: Icon(
                                                      controller.audioService
                                                                  .playingTrackId ==
                                                              t.id
                                                          ? Icons.stop
                                                          : Icons.play_arrow,
                                                      size: 16,
                                                    ),
                                                    label: Text(t.name,
                                                        style: const TextStyle(
                                                            fontSize: 12)),
                                                    onPressed: () => controller
                                                        .toggleAudioTrackPlayback(
                                                            t),
                                                  ))
                                              .toList(),
                                        ),
                                ),
                              ]);
                            }).toList(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

class AnimaticPlayerDialog extends StatefulWidget {
  final StudioController controller;
  final List<StoryScene> scenes;

  const AnimaticPlayerDialog({
    super.key,
    required this.controller,
    required this.scenes,
  });

  @override
  State<AnimaticPlayerDialog> createState() => _AnimaticPlayerDialogState();
}

class _AnimaticPlayerDialogState extends State<AnimaticPlayerDialog> {
  int _index = 0;
  double _elapsedInScene = 0;
  bool _playing = true;
  bool _loop = false;
  bool _muted = false;
  Timer? _tick;

  double get _totalDuration =>
      widget.scenes.fold<double>(0, (sum, s) => sum + s.durationSec);

  double get _globalElapsed {
    double sum = 0;
    for (int i = 0; i < _index; i++) {
      sum += widget.scenes[i].durationSec;
    }
    return (sum + _elapsedInScene).clamp(0.0, _totalDuration);
  }

  @override
  void initState() {
    super.initState();
    _loadScene(0);
    _startTicker();
  }

  void _loadScene(int nextIndex) {
    widget.controller.audioService.stopPlayback();
    _index = nextIndex.clamp(0, widget.scenes.length - 1);
    _elapsedInScene = 0;
    final scene = widget.scenes[_index];
    if (_playing && !_muted && scene.audioTracks.isNotEmpty) {
      widget.controller.audioService.playRawUrl(scene.audioTracks.first.audioUrl);
    }
  }

  void _startTicker() {
    _tick?.cancel();
    _tick = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (!_playing || !mounted) return;
      setState(() {
        _elapsedInScene += 0.1;
        final curDur = widget.scenes[_index].durationSec.clamp(0.5, 600.0);
        if (_elapsedInScene >= curDur) {
          if (_index < widget.scenes.length - 1) {
            _loadScene(_index + 1);
          } else if (_loop) {
            _loadScene(0);
          } else {
            _playing = false;
            _elapsedInScene = curDur;
            widget.controller.audioService.stopPlayback();
          }
        }
      });
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    widget.controller.audioService.stopPlayback();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final scene = widget.scenes[_index];
    final preset = AspectPreset.fromCode(scene.aspectRatio);
    final numStr = (scene.position + 1).toString().padLeft(2, '0');
    final progress = _totalDuration > 0 ? (_globalElapsed / _totalDuration) : 0.0;

    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 880, maxHeight: 740),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  const Icon(Icons.play_circle_outline),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Reproductor Animatic — Escena ${_index + 1} / ${widget.scenes.length} (#$numStr · ${scene.shotType})',
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 14),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Center(
                        child: AspectRatio(
                          aspectRatio: preset.ratio,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                SceneVisualFrame(
                                  imageUrl: scene.imageUrl,
                                  sceneNumber: scene.position + 1,
                                  aspectCode: scene.aspectRatio,
                                ),
                                Positioned(
                                  top: 10,
                                  left: 10,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: cs.primary,
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                    child: Text(
                                      '#$numStr',
                                      style: TextStyle(
                                        color: cs.onPrimary,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      scene.title,
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 15),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      scene.contextText,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
                    ),
                    if (scene.dialogueText.trim().isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: cs.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(8),
                          border: Border(
                              left: BorderSide(color: cs.primary, width: 3)),
                        ),
                        child: Text(
                          scene.dialogueText,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              fontStyle: FontStyle.italic, fontSize: 13),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  LinearProgressIndicator(
                    value: progress.clamp(0.0, 1.0),
                    minHeight: 6,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            onPressed: _index > 0
                                ? () => setState(() => _loadScene(_index - 1))
                                : null,
                            icon: const Icon(Icons.skip_previous),
                          ),
                          FilledButton.icon(
                            onPressed: () {
                              setState(() {
                                _playing = !_playing;
                                if (_playing &&
                                    _index == widget.scenes.length - 1 &&
                                    _elapsedInScene >=
                                        widget.scenes[_index].durationSec) {
                                  _loadScene(0);
                                } else if (!_playing) {
                                  widget.controller.audioService.stopPlayback();
                                }
                              });
                            },
                            icon: Icon(
                                _playing ? Icons.pause : Icons.play_arrow),
                            label: Text(_playing ? 'Pausar' : 'Reproducir'),
                          ),
                          IconButton(
                            onPressed: _index < widget.scenes.length - 1
                                ? () => setState(() => _loadScene(_index + 1))
                                : null,
                            icon: const Icon(Icons.skip_next),
                          ),
                        ],
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${formatDurationShort(_globalElapsed)} / ${formatDurationShort(_totalDuration)}',
                            style: const TextStyle(
                                fontFamily: 'monospace', fontSize: 12.5),
                          ),
                          const SizedBox(width: 12),
                          FilterChip(
                            label: const Text('Repetir'),
                            selected: _loop,
                            onSelected: (v) => setState(() => _loop = v),
                          ),
                          const SizedBox(width: 6),
                          FilterChip(
                            label: const Text('Silenciar'),
                            selected: _muted,
                            onSelected: (v) {
                              setState(() => _muted = v);
                              if (v) {
                                widget.controller.audioService.stopPlayback();
                              }
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
