import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/storyboard_models.dart';
import '../state/studio_controller.dart';
import 'gemini_config_dialog.dart';
import 'procedural_sketch_art.dart';
import 'scene_script_ai_sheet.dart';

enum _ScriptSubView { actsOutline, literaryScript, storyboardBridge }

class ScriptWorkspaceView extends StatefulWidget {
  final StudioController controller;

  const ScriptWorkspaceView({super.key, required this.controller});

  @override
  State<ScriptWorkspaceView> createState() => _ScriptWorkspaceViewState();
}

class _ScriptWorkspaceViewState extends State<ScriptWorkspaceView> {
  _ScriptSubView _subView = _ScriptSubView.actsOutline;
  bool _kanbanColumns = true;
  bool _readingMode = false;
  String? _busyActId;

  Future<void> _editActDialog(StoryAct act) async {
    final titleCtrl = TextEditingController(text: act.title);
    final fnCtrl = TextEditingController(text: act.dramaticFunction);
    final objCtrl = TextEditingController(text: act.objective);
    final hookCtrl = TextEditingController(text: act.cliffhangerHook);
    final durCtrl =
        TextEditingController(text: act.targetDurationSec.round().toString());
    String complexity = StoryConstants.aiComplexities.contains(act.aiComplexity)
        ? act.aiComplexity
        : 'Normal';
    String colorHex = act.colorHex;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text('Editar ${act.shortLabel}'),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 500,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Título del Acto',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: fnCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Función dramática',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: objCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Objetivo de este acto',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: hookCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText:
                          'Giro / Gancho de cierre del acto (Cliffhanger)',
                      hintText:
                          'Ej. Giro menor que obliga a seguir viendo o puerta abierta al siguiente capítulo...',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: durCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Duración meta (seg)',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: complexity,
                          decoration: const InputDecoration(
                            labelText: 'Complejidad visual IA',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          items: StoryConstants.aiComplexities
                              .map((c) => DropdownMenuItem(
                                    value: c,
                                    child: Text(c,
                                        style: const TextStyle(fontSize: 13)),
                                  ))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setLocal(() => complexity = v);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    children: StoryConstants.actPaletteHexes.map((hex) {
                      final active = hex == colorHex;
                      return InkWell(
                        onTap: () => setLocal(() => colorHex = hex),
                        child: Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            color: parseHexColor(hex),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: active ? Colors.black : Colors.transparent,
                              width: 2.5,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () {
                final dur =
                    double.tryParse(durCtrl.text.trim()) ?? act.targetDurationSec;
                widget.controller.updateAct(
                  act.copyWith(
                    title: titleCtrl.text.trim().isEmpty
                        ? act.title
                        : titleCtrl.text.trim(),
                    dramaticFunction: fnCtrl.text.trim(),
                    objective: objCtrl.text.trim(),
                    cliffhangerHook: hookCtrl.text.trim(),
                    targetDurationSec: dur.clamp(5.0, 600.0),
                    aiComplexity: complexity,
                    colorHex: colorHex,
                  ),
                );
                Navigator.of(ctx).pop();
              },
              child: const Text('Guardar Acto'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editBeatDialog(StoryAct act, StoryBeat beat) async {
    final proj = widget.controller.activeProject;
    final titleCtrl = TextEditingController(text: beat.title);
    final summaryCtrl = TextEditingController(text: beat.actionSummary);
    final proseCtrl = TextEditingController(text: beat.narrativeProse);
    final dialogCtrl = TextEditingController(text: beat.dialogueText);
    final sfxCtrl = TextEditingController(text: beat.sfxNotes);
    final twistCtrl = TextEditingController(text: beat.twistOrEmotion);
    final tempModCtrl = TextEditingController(text: beat.temporaryModifiers);
    final durCtrl = TextEditingController(
      text: beat.estimatedDurationSec.round().toString(),
    );
    String complexity = StoryConstants.aiComplexities.contains(beat.aiComplexity)
        ? beat.aiComplexity
        : 'Normal';
    String? locationId = proj.locations.any((l) => l.id == beat.locationId)
        ? beat.locationId
        : null;
    final selectedChars = List<String>.from(beat.characterIds);

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text('${act.shortLabel} · Editar Beat'),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 600,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextField(
                          controller: titleCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Título del Beat',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 1,
                        child: TextField(
                          controller: durCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Duración (s)',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String?>(
                          initialValue: locationId,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Escenario (Biblia)',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          items: [
                            const DropdownMenuItem<String?>(
                              value: null,
                              child: Text('Sin escenario fijo'),
                            ),
                            ...proj.locations.map((l) => DropdownMenuItem(
                                  value: l.id,
                                  child: Text(l.name,
                                      overflow: TextOverflow.ellipsis),
                                )),
                          ],
                          onChanged: (v) => setLocal(() => locationId = v),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: complexity,
                          decoration: const InputDecoration(
                            labelText: 'Nivel IA / Presupuesto',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          items: StoryConstants.aiComplexities
                              .map((c) => DropdownMenuItem(
                                    value: c,
                                    child: Text(c,
                                        style: const TextStyle(fontSize: 13)),
                                  ))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setLocal(() => complexity = v);
                          },
                        ),
                      ),
                    ],
                  ),
                  if (proj.characters.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    const Text(
                      'Personajes en este Beat',
                      style:
                          TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: proj.characters.map((c) {
                        final on = selectedChars.contains(c.id);
                        return FilterChip(
                          visualDensity: VisualDensity.compact,
                          avatar: CircleAvatar(
                            radius: 5,
                            backgroundColor: parseHexColor(c.colorHex),
                          ),
                          label: Text(c.name, style: const TextStyle(fontSize: 12)),
                          selected: on,
                          onSelected: (v) => setLocal(() {
                            if (v && !selectedChars.contains(c.id)) {
                              selectedChars.add(c.id);
                            } else {
                              selectedChars.remove(c.id);
                            }
                          }),
                        );
                      }).toList(),
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextField(
                    controller: summaryCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Escaleta (qué ocurre en 1-2 frases)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: proseCtrl,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      labelText:
                          'Guión Literario / Tratamiento (acción visual e intención)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (proj.activeCatchphrases.isNotEmpty) ...[
                    const Text(
                      'Insertar muletilla / fórmula de la Biblia:',
                      style:
                          TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: proj.activeCatchphrases.map((cp) {
                        return ActionChip(
                          visualDensity: VisualDensity.compact,
                          avatar: Icon(
                            cp.isRequiredPerEpisode
                                ? Icons.star_rounded
                                : Icons.format_quote,
                            size: 14,
                          ),
                          label: Text(
                            cp.phrase,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11),
                          ),
                          onPressed: () {
                            final current = dialogCtrl.text.trim();
                            dialogCtrl.text = current.isEmpty
                                ? cp.phrase
                                : '$current\n${cp.phrase}';
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 8),
                  ],
                  TextField(
                    controller: dialogCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Diálogos / Voz en off',
                      hintText: 'PERSONAJE: Línea de diálogo...',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: twistCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Emoción / Micro-giro',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: sfxCtrl,
                          decoration: const InputDecoration(
                            labelText: 'SFX / Música',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    key: const Key('input_beat_temp_modifiers'),
                    controller: tempModCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText:
                          'Modificadores temporales de personajes en este Beat (opcional)',
                      hintText:
                          'Ej. Voly envejecido temporalmente / manchado de lodo / con disfraz (vacío = estado base)',
                      prefixIcon: Icon(Icons.auto_fix_high_outlined, size: 18),
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () {
                final dur = double.tryParse(durCtrl.text.trim()) ??
                    beat.estimatedDurationSec;
                widget.controller.updateBeat(
                  beat.copyWith(
                    title: titleCtrl.text.trim().isEmpty
                        ? beat.title
                        : titleCtrl.text.trim(),
                    actionSummary: summaryCtrl.text.trim(),
                    narrativeProse: proseCtrl.text.trim(),
                    dialogueText: dialogCtrl.text.trim(),
                    sfxNotes: sfxCtrl.text.trim(),
                    twistOrEmotion: twistCtrl.text.trim(),
                    temporaryModifiers: tempModCtrl.text.trim(),
                    estimatedDurationSec: dur.clamp(2.0, 120.0),
                    aiComplexity: complexity,
                    locationId: locationId,
                    clearLocation: locationId == null,
                    characterIds: selectedChars,
                  ),
                );
                Navigator.of(ctx).pop();
              },
              child: const Text('Guardar Beat'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _regenerateSingleActWithGemini(StoryAct act) async {
    if (!widget.controller.geminiService.isConfigured) {
      await showDialog(
        context: context,
        builder: (_) => GeminiConfigDialog(controller: widget.controller),
      );
      if (!widget.controller.geminiService.isConfigured) return;
    }

    setState(() => _busyActId = act.id);
    try {
      final result = await widget.controller.agents.runScreenwriter(
        project: widget.controller.activeProject,
        episode: widget.controller.activeEpisode,
        singleActToRegenerate: act,
      );
      widget.controller.applyAgentScreenplay(
        generatedActs: result.acts,
        continuitySummary: result.continuitySummary,
        replacedSingleAct: act,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${act.shortLabel} reescrito con Gemini (${result.acts.first.beats.length} beats).',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error Gemini: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busyActId = null);
    }
  }

  Future<void> _editContinuitySummaryDialog(StoryEpisode ep) async {
    final ideaCtrl = TextEditingController(text: ep.episodeIdeaNotes);
    final summaryCtrl = TextEditingController(text: ep.continuitySummary);
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Memoria Compacta — Ep. ${ep.episodeNumber}'),
        content: SizedBox(
          width: 540,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: ideaCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Premisa / Idea aprobada del episodio',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: summaryCtrl,
                maxLines: 5,
                decoration: const InputDecoration(
                  labelText:
                      'Resumen rodante de continuidad (~120 palabras para el próximo episodio)',
                  hintText:
                      'Qué ocurrió, qué cambió en los personajes y qué puerta quedó abierta...',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              widget.controller.updateActiveEpisode(
                ep.copyWith(
                  episodeIdeaNotes: ideaCtrl.text.trim(),
                  continuitySummary: summaryCtrl.text.trim(),
                ),
              );
              Navigator.of(ctx).pop();
            },
            child: const Text('Guardar memoria'),
          ),
        ],
      ),
    );
  }

  String _compileFullScreenplayText(StoryboardProject proj, StoryEpisode ep) {
    final b = StringBuffer();
    b.writeln('=================================================');
    b.writeln('PROYECTO: ${proj.title}');
    b.writeln('EPISODIO ${ep.episodeNumber}: ${ep.title}');
    if (ep.episodeIdeaNotes.trim().isNotEmpty) {
      b.writeln('PREMISA: ${ep.episodeIdeaNotes.trim()}');
    }
    b.writeln('=================================================\n');

    final sortedActs = List<StoryAct>.from(ep.acts)
      ..sort((a, b) => a.actNumber.compareTo(b.actNumber));

    for (final act in sortedActs) {
      b.writeln(
          '### ${act.title.toUpperCase()} (${formatDurationShort(act.actualDurationSec)} / Meta ${formatDurationShort(act.targetDurationSec)}) ###');
      if (act.objective.isNotEmpty) {
        b.writeln('Objetivo: ${act.objective}');
      }
      b.writeln('');
      for (int i = 0; i < act.beats.length; i++) {
        final beat = act.beats[i];
        final loc = proj.findLocation(beat.locationId);
        b.writeln(
            '${act.actNumber}.${i + 1} ${beat.title.toUpperCase()}${loc != null ? " — ${loc.name}" : ""} [${beat.estimatedDurationSec.round()}s]');
        if (beat.narrativeProse.isNotEmpty) {
          b.writeln(beat.narrativeProse);
        } else if (beat.actionSummary.isNotEmpty) {
          b.writeln(beat.actionSummary);
        }
        if (beat.dialogueText.isNotEmpty) {
          b.writeln('  DIÁLOGO / VOZ: ${beat.dialogueText}');
        }
        if (beat.sfxNotes.isNotEmpty) {
          b.writeln('  [SFX: ${beat.sfxNotes}]');
        }
        b.writeln('');
      }
      if (act.cliffhangerHook.isNotEmpty) {
        b.writeln('>>> GIRO / GANCHO DE CIERRE: ${act.cliffhangerHook}\n');
      }
    }
    return b.toString().trim();
  }

  Future<void> _showCatchphrasesChecklistDialog(
    StoryboardProject proj,
    StoryEpisode ep,
  ) async {
    final active = proj.activeCatchphrases;
    final corpus = ep.combinedNarrativeCorpus;
    await showDialog(
      context: context,
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        return AlertDialog(
          title: const Text('Identidad Verbal del Episodio'),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 520,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Verifica qué muletillas, fórmulas o gags de tu Biblia ya aparecen en al menos 1 Beat o Escena de Ep. ${ep.episodeNumber}.',
                    style:
                        TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
                  ),
                  const SizedBox(height: 12),
                  ...active.map((cp) {
                    final included = cp.matchesText(corpus);
                    final color = included
                        ? const Color(0xFF059669)
                        : (cp.isRequiredPerEpisode
                            ? const Color(0xFFD97706)
                            : cs.onSurfaceVariant);
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: cs.surfaceContainerLowest,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: included
                              ? const Color(0xFF059669).withValues(alpha: 0.5)
                              : cs.outlineVariant,
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            included
                                ? Icons.check_circle
                                : (cp.isRequiredPerEpisode
                                    ? Icons.warning_amber_rounded
                                    : Icons.radio_button_unchecked),
                            size: 18,
                            color: color,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '«${cp.phrase}»',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13),
                                ),
                                Text(
                                  '${cp.category} · ${cp.isRequiredPerEpisode ? "Obligatoria" : "Opcional"}${cp.usageNote.isNotEmpty ? " · ${cp.usageNote}" : ""}',
                                  style: TextStyle(
                                      fontSize: 11.5,
                                      color: cs.onSurfaceVariant),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Copiar frase',
                            visualDensity: VisualDensity.compact,
                            onPressed: () {
                              Clipboard.setData(ClipboardData(text: cp.phrase));
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content:
                                      Text('Copiada: «${cp.phrase}»'),
                                ),
                              );
                            },
                            icon: const Icon(Icons.copy, size: 16),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                widget.controller.setTab(StudioTab.bible);
              },
              child: const Text('Editar en Biblia'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cerrar'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final proj = widget.controller.activeProject;
    final ep = widget.controller.activeEpisode;
    final acts = List<StoryAct>.from(ep.acts)
      ..sort((a, b) => a.actNumber.compareTo(b.actNumber));

    final activeCatchphrases = proj.activeCatchphrases;
    final requiredCatchphrases =
        activeCatchphrases.where((c) => c.isRequiredPerEpisode).toList();
    final corpus = activeCatchphrases.isEmpty ? '' : ep.combinedNarrativeCorpus;
    final matchedRequired =
        requiredCatchphrases.where((c) => c.matchesText(corpus)).length;
    final matchedAll =
        activeCatchphrases.where((c) => c.matchesText(corpus)).length;
    final allReqMet = requiredCatchphrases.isEmpty ||
        matchedRequired >= requiredCatchphrases.length;

    return Column(
      children: [
        // TOP TOOLBAR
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
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SegmentedButton<_ScriptSubView>(
                    showSelectedIcon: false,
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                    ),
                    segments: const [
                      ButtonSegment(
                        value: _ScriptSubView.actsOutline,
                        icon: Icon(Icons.view_column_outlined, size: 15),
                        label: Text('Actos y Escaleta'),
                      ),
                      ButtonSegment(
                        value: _ScriptSubView.literaryScript,
                        icon: Icon(Icons.article_outlined, size: 15),
                        label: Text('Guión Literario'),
                      ),
                      ButtonSegment(
                        value: _ScriptSubView.storyboardBridge,
                        icon: Icon(Icons.account_tree_outlined, size: 15),
                        label: Text('Puente a Storyboard'),
                      ),
                    ],
                    selected: {_subView},
                    onSelectionChanged: (s) =>
                        setState(() => _subView = s.first),
                  ),
                  Chip(
                    visualDensity: VisualDensity.compact,
                    label: Text(
                      '${acts.length} actos · ${ep.totalBeatsCount} beats · ${formatDurationShort(ep.totalActualBeatsDurationSec)} / ${formatDurationShort(ep.totalTargetActsDurationSec)}',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  if (activeCatchphrases.isNotEmpty)
                    ActionChip(
                      key: const Key('chip_catchphrases_status'),
                      visualDensity: VisualDensity.compact,
                      avatar: Icon(
                        allReqMet
                            ? Icons.check_circle_outline
                            : Icons.format_quote_rounded,
                        size: 16,
                        color: allReqMet
                            ? const Color(0xFF059669)
                            : const Color(0xFFD97706),
                      ),
                      label: Text(
                        requiredCatchphrases.isNotEmpty
                            ? 'Muletillas: $matchedRequired/${requiredCatchphrases.length}'
                            : 'Muletillas: $matchedAll/${activeCatchphrases.length}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: allReqMet
                              ? const Color(0xFF059669)
                              : const Color(0xFFD97706),
                        ),
                      ),
                      onPressed: () =>
                          _showCatchphrasesChecklistDialog(proj, ep),
                    ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (_subView == _ScriptSubView.actsOutline) ...[
                    FilterChip(
                      visualDensity: VisualDensity.compact,
                      avatar: Icon(
                        _kanbanColumns
                            ? Icons.view_week_outlined
                            : Icons.view_agenda_outlined,
                        size: 15,
                      ),
                      label: Text(
                        _kanbanColumns ? 'Columnas' : 'Lista vertical',
                        style: const TextStyle(fontSize: 12),
                      ),
                      selected: _kanbanColumns,
                      onSelected: (_) =>
                          setState(() => _kanbanColumns = !_kanbanColumns),
                    ),
                    PopupMenuButton<int>(
                      tooltip: 'Cargar plantilla de actos',
                      onSelected: (count) =>
                          widget.controller.applyActTemplate(count),
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                          value: 5,
                          child: Text('Plantilla 5 Actos (Episódico TV · Recomendada)'),
                        ),
                        PopupMenuItem(
                          value: 4,
                          child: Text('Plantilla 4 Actos (Arco expandido)'),
                        ),
                        PopupMenuItem(
                          value: 3,
                          child: Text('Plantilla 3 Actos (Clásica / Corto)'),
                        ),
                      ],
                      child: OutlinedButton.icon(
                        onPressed: null,
                        icon: const Icon(Icons.auto_fix_high, size: 15),
                        label: const Text('Plantilla Actos',
                            style: TextStyle(fontSize: 12)),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => widget.controller.addAct(),
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text('Nuevo Acto',
                          style: TextStyle(fontSize: 12)),
                    ),
                  ],
                  if (_subView == _ScriptSubView.literaryScript) ...[
                    FilledButton.tonalIcon(
                      key: const Key('btn_toggle_script_reading_mode'),
                      onPressed: () =>
                          setState(() => _readingMode = !_readingMode),
                      icon: Icon(
                        _readingMode
                            ? Icons.edit_note_outlined
                            : Icons.chrome_reader_mode_outlined,
                        size: 16,
                      ),
                      label: Text(
                        _readingMode ? 'Modo Edición' : 'Modo Lectura',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () {
                        final text = _compileFullScreenplayText(proj, ep);
                        Clipboard.setData(ClipboardData(text: text));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Guión literario completo copiado al portapapeles.',
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.copy_all, size: 16),
                      label: const Text('Copiar Libreto',
                          style: TextStyle(fontSize: 12)),
                    ),
                  ],
                  OutlinedButton.icon(
                    onPressed: () => _editContinuitySummaryDialog(ep),
                    icon: const Icon(Icons.memory_outlined, size: 16),
                    label: const Text('Memoria Ep.',
                        style: TextStyle(fontSize: 12)),
                  ),
                  FilledButton.icon(
                    onPressed: () =>
                        widget.controller.setTab(StudioTab.agents),
                    icon: const Icon(Icons.smart_toy_outlined, size: 16),
                    label: const Text('Agentes Gemini',
                        style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
            ],
          ),
        ),

        // EMPTY ACTS PROMPT
        if (acts.isEmpty)
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Card(
                  margin: const EdgeInsets.all(24),
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.auto_stories_outlined,
                            size: 48, color: cs.primary),
                        const SizedBox(height: 12),
                        const Text(
                          'Estructura tu episodio por Actos y Escaleta',
                          style: TextStyle(
                              fontSize: 17, fontWeight: FontWeight.w800),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Acto I presenta conflicto y subtramas · Actos II, III y IV elevan tensión con giros/cliffhangers menores · Acto V entrega el clímax y puerta abierta al siguiente capítulo.',
                          style: TextStyle(
                              fontSize: 13, color: cs.onSurfaceVariant),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 16),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          alignment: WrapAlignment.center,
                          children: [
                            FilledButton.icon(
                              key: const Key('btn_apply_5_acts'),
                              onPressed: () =>
                                  widget.controller.applyActTemplate(5),
                              icon: const Icon(Icons.layers_outlined, size: 18),
                              label: const Text('Crear Estructura de 5 Actos'),
                            ),
                            OutlinedButton(
                              onPressed: () =>
                                  widget.controller.applyActTemplate(4),
                              child: const Text('4 Actos'),
                            ),
                            OutlinedButton(
                              onPressed: () =>
                                  widget.controller.applyActTemplate(3),
                              child: const Text('3 Actos'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          )
        else
          Expanded(
            child: switch (_subView) {
              _ScriptSubView.actsOutline =>
                _buildActsOutlineView(context, proj, ep, acts),
              _ScriptSubView.literaryScript =>
                _buildLiteraryScriptView(context, proj, ep, acts),
              _ScriptSubView.storyboardBridge =>
                _buildStoryboardBridgeView(context, proj, ep, acts),
            },
          ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // SUB-VIEW 1: ACTS & ESCALETA (KANBAN COLUMNS OR VERTICAL STACK)
  // ---------------------------------------------------------------------------
  Widget _buildActsOutlineView(
    BuildContext context,
    StoryboardProject proj,
    StoryEpisode ep,
    List<StoryAct> acts,
  ) {
    if (_kanbanColumns) {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: acts
              .map(
                (act) => Container(
                  width: 330,
                  margin: const EdgeInsets.only(right: 14),
                  child: _buildActCard(context, proj, ep, act, isColumn: true),
                ),
              )
              .toList(),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: acts.length,
      separatorBuilder: (_, _) => const SizedBox(height: 14),
      itemBuilder: (context, idx) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1080),
          child: _buildActCard(context, proj, ep, acts[idx], isColumn: false),
        ),
      ),
    );
  }

  Widget _buildActCard(
    BuildContext context,
    StoryboardProject proj,
    StoryEpisode ep,
    StoryAct act, {
    required bool isColumn,
  }) {
    final cs = Theme.of(context).colorScheme;
    final accent = parseHexColor(act.colorHex);
    final progress = act.targetDurationSec > 0
        ? (act.actualDurationSec / act.targetDurationSec).clamp(0.0, 1.5)
        : 0.0;
    final isOverBudget = act.actualDurationSec > act.targetDurationSec * 1.15;
    final isBusy = _busyActId == act.id;

    return DragTarget<({String fromActId, String beatId})>(
      onAcceptWithDetails: (details) {
        widget.controller.moveBeat(
          fromActId: details.data.fromActId,
          beatId: details.data.beatId,
          toActId: act.id,
        );
      },
      builder: (context, candidateData, _) {
        final isHovering = candidateData.isNotEmpty;
        return Card(
          margin: EdgeInsets.zero,
          elevation: isHovering ? 5 : 1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
              color: isHovering ? accent : cs.outlineVariant,
              width: isHovering ? 2.2 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Accent top strip
              Container(height: 5, color: accent),
              // Act Header
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 8, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: accent.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                      color: accent.withValues(alpha: 0.45)),
                                ),
                                child: Text(
                                  act.shortLabel,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: accent,
                                  ),
                                ),
                              ),
                              _complexityPill(act.aiComplexity, cs),
                            ],
                          ),
                        ),
                        if (isBusy)
                          const Padding(
                            padding: EdgeInsets.all(6),
                            child: SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          )
                        else
                          IconButton(
                            tooltip:
                                'Reescribir solo este acto con Gemini (bajo consumo de tokens)',
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                                minWidth: 28, minHeight: 28),
                            icon: Icon(Icons.auto_awesome,
                                size: 16, color: cs.primary),
                            onPressed: () =>
                                _regenerateSingleActWithGemini(act),
                          ),
                        IconButton(
                          tooltip: 'Editar Acto',
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints:
                              const BoxConstraints(minWidth: 28, minHeight: 28),
                          icon: const Icon(Icons.edit_outlined, size: 16),
                          onPressed: () => _editActDialog(act),
                        ),
                        IconButton(
                          tooltip: 'Eliminar Acto',
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints:
                              const BoxConstraints(minWidth: 28, minHeight: 28),
                          icon: Icon(Icons.delete_outline,
                              size: 16, color: cs.error),
                          onPressed: () => widget.controller.deleteAct(act.id),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      act.title,
                      style: const TextStyle(
                          fontWeight: FontWeight.w800, fontSize: 14),
                    ),
                    if (act.dramaticFunction.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        act.dramaticFunction,
                        style: TextStyle(
                            fontSize: 12, color: cs.onSurfaceVariant),
                      ),
                    ],
                    const SizedBox(height: 8),
                    // Time budget progress bar
                    Wrap(
                      spacing: 8,
                      runSpacing: 2,
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        Text(
                          'Ritmo: ${formatDurationShort(act.actualDurationSec)} / ${formatDurationShort(act.targetDurationSec)}',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.w600,
                            color: isOverBudget ? cs.error : cs.onSurfaceVariant,
                          ),
                        ),
                        Text(
                          '${act.beats.length} beat(s)',
                          style: TextStyle(
                              fontSize: 11.5, color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: progress.clamp(0.0, 1.0),
                        minHeight: 5,
                        color: isOverBudget ? cs.error : accent,
                        backgroundColor: cs.surfaceContainerHighest,
                      ),
                    ),
                  ],
                ),
              ),

              const Divider(height: 1),

              // Beats List (scrollable when in Kanban column mode)
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: isColumn ? 430 : 1200,
                ),
                child: act.beats.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(14),
                        child: Text(
                          'Sin beats en este acto todavía. Añade puntos de acción (Escaleta) o arrastra un beat aquí.',
                          style: TextStyle(
                              fontSize: 12, color: cs.onSurfaceVariant),
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        physics: isColumn
                            ? const ClampingScrollPhysics()
                            : const NeverScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(10),
                        itemCount: act.beats.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (ctx, bIdx) => _buildBeatCard(
                          ctx,
                          proj,
                          ep,
                          act,
                          act.beats[bIdx],
                          bIdx,
                          accent,
                        ),
                      ),
              ),

              // Cliffhanger / Closing Hook Box
              if (act.cliffhangerHook.isNotEmpty)
                Container(
                  margin: const EdgeInsets.fromLTRB(10, 2, 10, 8),
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: accent.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.bolt, size: 15, color: accent),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          'Gancho de cierre: ${act.cliffhangerHook}',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: cs.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

              // Add Beat Footer
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () {
                    final created = widget.controller.addBeat(act.id);
                    _editBeatDialog(act, created);
                  },
                  icon: const Icon(Icons.add, size: 15),
                  label: const Text('Añadir Beat a Escaleta',
                      style: TextStyle(fontSize: 12)),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBeatCard(
    BuildContext context,
    StoryboardProject proj,
    StoryEpisode ep,
    StoryAct act,
    StoryBeat beat,
    int index,
    Color accent,
  ) {
    final cs = Theme.of(context).colorScheme;
    final linkedScenes =
        ep.scenes.where((s) => s.beatId == beat.id).toList();
    final loc = proj.findLocation(beat.locationId);

    final tile = Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Draggable<({String fromActId, String beatId})>(
                data: (fromActId: act.id, beatId: beat.id),
                feedback: Material(
                  elevation: 8,
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    width: 240,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: cs.primaryContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '${act.actNumber}.${index + 1} ${beat.title}',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: cs.onPrimaryContainer,
                      ),
                    ),
                  ),
                ),
                child: MouseRegion(
                  cursor: SystemMouseCursors.grab,
                  child: Icon(Icons.drag_indicator,
                      size: 16, color: cs.onSurfaceVariant),
                ),
              ),
              const SizedBox(width: 4),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Text(
                  '${act.actNumber}.${index + 1}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 10.5,
                    fontFamily: 'monospace',
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: InkWell(
                  onTap: () => _editBeatDialog(act, beat),
                  child: Text(
                    beat.title,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 12.5),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              Text(
                '${beat.estimatedDurationSec.round()}s',
                style: TextStyle(
                  fontSize: 11,
                  fontFamily: 'monospace',
                  color: cs.onSurfaceVariant,
                ),
              ),
            ],
          ),
          if (beat.actionSummary.isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(
              beat.actionSummary,
              style: const TextStyle(fontSize: 12, height: 1.3),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          if (beat.dialogueText.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              '“${beat.dialogueText}”',
              style: TextStyle(
                fontSize: 11.5,
                fontStyle: FontStyle.italic,
                color: cs.onSurfaceVariant,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          const SizedBox(height: 6),
          Wrap(
            spacing: 5,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _complexityPill(beat.aiComplexity, cs),
              if (loc != null)
                Text(
                  '📍 ${loc.name}',
                  style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                ),
              ...beat.characterIds.map((cid) {
                final ch = proj.findCharacter(cid);
                if (ch == null) return const SizedBox.shrink();
                return Tooltip(
                  message: ch.name,
                  child: Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: parseHexColor(ch.colorHex),
                      shape: BoxShape.circle,
                    ),
                  ),
                );
              }),
              if (linkedScenes.isNotEmpty)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: const Color(0xFF059669).withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${linkedScenes.length} viñeta(s)',
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF059669),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              TextButton.icon(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                ),
                onPressed: () {
                  final sc = widget.controller.createSceneFromBeat(act, beat);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'Escena #${(sc.position + 1).toString().padLeft(2, '0')} creada en el Storyboard desde "${beat.title}".',
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.view_quilt_outlined, size: 14),
                label: const Text('→ Storyboard',
                    style: TextStyle(fontSize: 11.5)),
              ),
              const Spacer(),
              IconButton(
                tooltip: 'Subir',
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
                onPressed: index == 0
                    ? null
                    : () => widget.controller.moveBeat(
                          fromActId: act.id,
                          beatId: beat.id,
                          toActId: act.id,
                          toIndex: index - 1,
                        ),
                icon: const Icon(Icons.arrow_upward, size: 15),
              ),
              IconButton(
                tooltip: 'Bajar',
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
                onPressed: index >= act.beats.length - 1
                    ? null
                    : () => widget.controller.moveBeat(
                          fromActId: act.id,
                          beatId: beat.id,
                          toActId: act.id,
                          toIndex: index + 1,
                        ),
                icon: const Icon(Icons.arrow_downward, size: 15),
              ),
              IconButton(
                tooltip: 'Editar Beat y Guión Literario',
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
                onPressed: () => _editBeatDialog(act, beat),
                icon: const Icon(Icons.edit_outlined, size: 15),
              ),
              IconButton(
                tooltip: 'Eliminar Beat',
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
                onPressed: () =>
                    widget.controller.deleteBeat(act.id, beat.id),
                icon: Icon(Icons.delete_outline, size: 15, color: cs.error),
              ),
            ],
          ),
        ],
      ),
    );

    return tile;
  }

  // ---------------------------------------------------------------------------
  // SUB-VIEW 2: LITERARY SCRIPT / TREATMENT (CONTINUOUS DOCUMENT + READING MODE)
  // ---------------------------------------------------------------------------
  Widget _buildLiteraryScriptView(
    BuildContext context,
    StoryboardProject proj,
    StoryEpisode ep,
    List<StoryAct> acts,
  ) {
    final cs = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: Card(
            margin: EdgeInsets.zero,
            color: cs.surface,
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'EPISODIO ${ep.episodeNumber} · ${ep.title.toUpperCase()}',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.4,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${proj.title} · ${acts.length} Actos · Duración estimada: ${formatDurationShort(ep.totalActualBeatsDurationSec)}',
                    style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
                  ),
                  if (ep.episodeIdeaNotes.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: cs.surfaceContainerHighest.withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        'Premisa: ${ep.episodeIdeaNotes}',
                        style: const TextStyle(fontSize: 13, height: 1.45),
                      ),
                    ),
                  ],
                  const SizedBox(height: 22),
                  ...acts.map((act) {
                    final accent = parseHexColor(act.colorHex);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: 0.12),
                              border: Border(
                                left: BorderSide(color: accent, width: 4),
                              ),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    act.title.toUpperCase(),
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 14,
                                      color: accent,
                                    ),
                                  ),
                                ),
                                if (!_readingMode)
                                  TextButton.icon(
                                    onPressed: () {
                                      final b = widget.controller.addBeat(act.id);
                                      _editBeatDialog(act, b);
                                    },
                                    icon: const Icon(Icons.add, size: 15),
                                    label: const Text('+ Beat'),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          if (act.beats.isEmpty)
                            Text(
                              '(Sin beats escritos en este acto todavía)',
                              style: TextStyle(
                                fontStyle: FontStyle.italic,
                                color: cs.onSurfaceVariant,
                              ),
                            )
                          else
                            ...act.beats.asMap().entries.map((entry) {
                              final idx = entry.key;
                              final beat = entry.value;
                              final loc = proj.findLocation(beat.locationId);
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 16),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            '${act.actNumber}.${idx + 1} ${beat.title.toUpperCase()}${loc != null ? " — ${loc.name.toUpperCase()}" : ""}',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 13,
                                              letterSpacing: 0.3,
                                            ),
                                          ),
                                        ),
                                        if (!_readingMode)
                                          IconButton(
                                            tooltip: 'Editar este bloque',
                                            visualDensity:
                                                VisualDensity.compact,
                                            onPressed: () =>
                                                _editBeatDialog(act, beat),
                                            icon: const Icon(
                                                Icons.edit_outlined,
                                                size: 16),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      beat.narrativeProse.isNotEmpty
                                          ? beat.narrativeProse
                                          : (beat.actionSummary.isNotEmpty
                                              ? beat.actionSummary
                                              : 'Sin texto literario aún.'),
                                      style: const TextStyle(
                                        fontSize: 14,
                                        height: 1.6,
                                      ),
                                    ),
                                    if (beat.dialogueText.isNotEmpty) ...[
                                      const SizedBox(height: 8),
                                      Container(
                                        width: double.infinity,
                                        margin: const EdgeInsets.symmetric(
                                            horizontal: 20),
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 14, vertical: 8),
                                        decoration: BoxDecoration(
                                          border: Border(
                                            left: BorderSide(
                                                color: cs.primary, width: 3),
                                          ),
                                          color: cs.surfaceContainerHighest
                                              .withValues(alpha: 0.3),
                                        ),
                                        child: Text(
                                          beat.dialogueText,
                                          style: const TextStyle(
                                            fontSize: 13.5,
                                            fontStyle: FontStyle.italic,
                                            height: 1.5,
                                          ),
                                        ),
                                      ),
                                    ],
                                    if (!_readingMode &&
                                        beat.sfxNotes.isNotEmpty) ...[
                                      const SizedBox(height: 6),
                                      Text(
                                        '🔊 SFX / Música: ${beat.sfxNotes}',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: cs.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              );
                            }),
                          if (act.cliffhangerHook.isNotEmpty)
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: cs.surfaceContainerHighest
                                    .withValues(alpha: 0.45),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '⚡ Cierre / Gancho de ${act.shortLabel}: ${act.cliffhangerHook}',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // SUB-VIEW 3: BRIDGE FROM SCRIPT BEATS TO STORYBOARD SCENES
  // ---------------------------------------------------------------------------
  Widget _buildStoryboardBridgeView(
    BuildContext context,
    StoryboardProject proj,
    StoryEpisode ep,
    List<StoryAct> acts,
  ) {
    final cs = Theme.of(context).colorScheme;
    final linkedBeatIds =
        ep.scenes.map((s) => s.beatId).whereType<String>().toSet();
    final totalBeats = ep.totalBeatsCount;
    final missingCount = acts.fold<int>(
      0,
      (sum, a) =>
          sum + a.beats.where((b) => !linkedBeatIds.contains(b.id)).length,
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.all(18),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Puente Guión → Storyboard (Shotlist modular)',
                            style: TextStyle(
                                fontWeight: FontWeight.w800, fontSize: 15),
                          ),
                          Text(
                            '$totalBeats beats totales · $missingCount sin viñeta asignada · ${ep.scenes.length} escenas en el tablero',
                            style: TextStyle(
                                fontSize: 12.5, color: cs.onSurfaceVariant),
                          ),
                        ],
                      ),
                      Wrap(
                        spacing: 8,
                        children: [
                          FilledButton.icon(
                            onPressed: missingCount == 0
                                ? null
                                : () {
                                    final added = widget.controller
                                        .generateMissingScenesFromBeats();
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Se crearon $added viñeta(s) en el Storyboard desde tus beats pendientes.',
                                        ),
                                      ),
                                    );
                                  },
                            icon: const Icon(Icons.playlist_add, size: 17),
                            label: Text('Crear $missingCount viñetas faltantes'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () =>
                                widget.controller.setTab(StudioTab.board),
                            icon: const Icon(Icons.grid_view_outlined, size: 16),
                            label: const Text('Ir al Tablero'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              ...acts.map((act) {
                final accent = parseHexColor(act.colorHex);
                return Card(
                  margin: const EdgeInsets.only(bottom: 14),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(
                                color: accent,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                act.title,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800, fontSize: 14),
                              ),
                            ),
                          ],
                        ),
                        const Divider(height: 16),
                        if (act.beats.isEmpty)
                          Text(
                            'Añade beats en "Actos y Escaleta" para vincularlos a viñetas.',
                            style: TextStyle(
                                fontSize: 12.5, color: cs.onSurfaceVariant),
                          )
                        else
                          ...act.beats.asMap().entries.map((entry) {
                            final bIdx = entry.key;
                            final beat = entry.value;
                            final scenes = ep.scenes
                                .where((s) => s.beatId == beat.id)
                                .toList()
                              ..sort(
                                  (a, b) => a.position.compareTo(b.position));

                            return Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: cs.surfaceContainerLowest,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: cs.outlineVariant),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    flex: 5,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Beat ${act.actNumber}.${bIdx + 1} · ${beat.title}',
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 13),
                                        ),
                                        if (beat.actionSummary.isNotEmpty)
                                          Text(
                                            beat.actionSummary,
                                            style: TextStyle(
                                                fontSize: 12,
                                                color: cs.onSurfaceVariant),
                                          ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    flex: 6,
                                    child: Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        ...scenes.map((sc) => ActionChip(
                                              visualDensity:
                                                  VisualDensity.compact,
                                              avatar: CircleAvatar(
                                                backgroundColor: accent,
                                                child: Text(
                                                  '${sc.position + 1}',
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                                ),
                                              ),
                                              label: Text(
                                                '${sc.title} (${sc.aspectRatio})',
                                                style: const TextStyle(
                                                    fontSize: 11.5),
                                              ),
                                              onPressed: () => showDialog(
                                                context: context,
                                                builder: (_) =>
                                                    SceneScriptAiDialog(
                                                  controller: widget.controller,
                                                  sceneId: sc.id,
                                                ),
                                              ),
                                            )),
                                        OutlinedButton.icon(
                                          style: OutlinedButton.styleFrom(
                                            visualDensity:
                                                VisualDensity.compact,
                                          ),
                                          onPressed: () => widget.controller
                                              .createSceneFromBeat(act, beat),
                                          icon: const Icon(Icons.add, size: 14),
                                          label: const Text('Viñeta',
                                              style: TextStyle(fontSize: 11.5)),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                      ],
                    ),
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  Widget _complexityPill(String complexity, ColorScheme cs) {
    final Color c = complexity == 'Hero Shot IA'
        ? const Color(0xFFDC2626)
        : (complexity == 'Montaje rápido'
            ? const Color(0xFF059669)
            : cs.primary);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        complexity,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: c,
        ),
      ),
    );
  }
}
