import 'dart:async';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../models/storyboard_models.dart';
import '../state/studio_controller.dart';
import 'procedural_sketch_art.dart';

class ProjectBibleView extends StatefulWidget {
  final StudioController controller;

  const ProjectBibleView({super.key, required this.controller});

  @override
  State<ProjectBibleView> createState() => _ProjectBibleViewState();
}

class _ProjectBibleViewState extends State<ProjectBibleView> {
  late TextEditingController _styleCtrl;
  late TextEditingController _geminiStyleHandleCtrl;
  late TextEditingController _geminiStyleUrlCtrl;
  late TextEditingController _paletteCtrl;
  late TextEditingController _rulesCtrl;
  late TextEditingController _notesCtrl;
  late TextEditingController _narrativeStyleCtrl;
  late TextEditingController _targetDurCtrl;
  String? _loadedProjId;
  Timer? _globalDebounceTimer;
  bool _hasPendingGlobalEdits = false;

  void _onControllerFlush() => _flushGlobalSync(immediateSave: true);

  @override
  void initState() {
    super.initState();
    _styleCtrl = TextEditingController();
    _geminiStyleHandleCtrl = TextEditingController();
    _geminiStyleUrlCtrl = TextEditingController();
    _paletteCtrl = TextEditingController();
    _rulesCtrl = TextEditingController();
    _notesCtrl = TextEditingController();
    _narrativeStyleCtrl = TextEditingController();
    _targetDurCtrl = TextEditingController();
    _syncFromProject();
    widget.controller.registerEditorFlusher(_onControllerFlush);
  }

  void _syncFromProject() {
    final p = widget.controller.activeProject;
    if (_loadedProjId == p.id) return;
    _globalDebounceTimer?.cancel();
    _globalDebounceTimer = null;
    _hasPendingGlobalEdits = false;
    _loadedProjId = p.id;
    _styleCtrl.text = p.visualStyle;
    _geminiStyleHandleCtrl.text = p.geminiStyleHandle;
    _geminiStyleUrlCtrl.text = p.geminiStyleUrl;
    _paletteCtrl.text = p.colorPalette;
    _rulesCtrl.text = p.globalConsistencyRules;
    _notesCtrl.text = p.directorNotes;
    _narrativeStyleCtrl.text = p.narrativeStyleGuide;
    _targetDurCtrl.text = p.targetEpisodeDurationSec.round().toString();
  }

  void _scheduleGlobalSync() {
    final wasDirty = _hasPendingGlobalEdits;
    _hasPendingGlobalEdits = true;
    if (!wasDirty && mounted) setState(() {});
    _globalDebounceTimer?.cancel();
    _globalDebounceTimer = Timer(
      const Duration(milliseconds: 250),
      () => _flushGlobalSync(immediateSave: false),
    );
  }

  void _flushGlobalSync({bool immediateSave = false}) {
    _globalDebounceTimer?.cancel();
    _globalDebounceTimer = null;
    if (!_hasPendingGlobalEdits) {
      if (immediateSave) widget.controller.flushPendingLocalSave();
      return;
    }
    _hasPendingGlobalEdits = false;
    final proj = widget.controller.activeProject;
    if (_loadedProjId != null && proj.id != _loadedProjId) return;
    final parsedDur = double.tryParse(_targetDurCtrl.text.trim());
    widget.controller.updateActiveProject(
      proj.copyWith(
        visualStyle: _styleCtrl.text,
        geminiStyleHandle: _geminiStyleHandleCtrl.text.trim(),
        geminiStyleUrl: _geminiStyleUrlCtrl.text.trim(),
        colorPalette: _paletteCtrl.text,
        globalConsistencyRules: _rulesCtrl.text,
        directorNotes: _notesCtrl.text,
        narrativeStyleGuide: _narrativeStyleCtrl.text,
        targetEpisodeDurationSec: (parsedDur != null && parsedDur >= 15)
            ? parsedDur
            : proj.targetEpisodeDurationSec,
      ),
      immediateSave: immediateSave,
    );
  }

  @override
  void dispose() {
    widget.controller.unregisterEditorFlusher(_onControllerFlush);
    _globalDebounceTimer?.cancel();
    _styleCtrl.dispose();
    _geminiStyleHandleCtrl.dispose();
    _geminiStyleUrlCtrl.dispose();
    _paletteCtrl.dispose();
    _rulesCtrl.dispose();
    _notesCtrl.dispose();
    _narrativeStyleCtrl.dispose();
    _targetDurCtrl.dispose();
    super.dispose();
  }

  Future<void> _editCatchphraseDialog([StoryCatchphrase? existing]) async {
    final proj = widget.controller.activeProject;
    final phraseCtrl = TextEditingController(text: existing?.phrase ?? '');
    final noteCtrl = TextEditingController(text: existing?.usageNote ?? '');
    String category = StoryConstants.catchphraseCategories
            .contains(existing?.category)
        ? existing!.category
        : StoryConstants.catchphraseCategories.first;
    String? characterId = proj.characters.any((c) => c.id == existing?.characterId)
        ? existing?.characterId
        : null;
    bool isRequired = existing?.isRequiredPerEpisode ?? true;
    bool isActive = existing?.isActive ?? true;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(existing == null
              ? 'Nueva Muletilla / Fórmula Narrativa'
              : 'Editar Muletilla / Fórmula'),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 520,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    key: const Key('input_catchphrase_phrase'),
                    controller: phraseCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Frase, muletilla o plantilla con [huecos]',
                      hintText:
                          'Ej. «En este pueblo, [regla absurda]…» o «Bajar sí, subir no»',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: category,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Categoría / Momento ideal',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          items: StoryConstants.catchphraseCategories
                              .map((c) => DropdownMenuItem(
                                    value: c,
                                    child: Text(c,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 13)),
                                  ))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setLocal(() => category = v);
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String?>(
                          initialValue: characterId,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Personaje (opcional)',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          items: [
                            const DropdownMenuItem<String?>(
                              value: null,
                              child: Text('Cualquiera / Narrador',
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 13)),
                            ),
                            ...proj.characters.map((ch) => DropdownMenuItem(
                                  value: ch.id,
                                  child: Text(ch.name,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 13)),
                                )),
                          ],
                          onChanged: (v) => setLocal(() => characterId = v),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: noteCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Nota de tono / intención / cómo variarla',
                      hintText:
                          'Ej. Decirlo en tono seco sin dramatizar; variar el remate para no cansar.',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text(
                      'Obligatoria en cada episodio (mín. 1 escena)',
                      style:
                          TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                    subtitle: const Text(
                      'Los Agentes Gemini y el verificador de Guión exigirán incluirla al menos 1 vez.',
                      style: TextStyle(fontSize: 11.5),
                    ),
                    value: isRequired,
                    onChanged: (v) => setLocal(() => isRequired = v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text(
                      'Activa',
                      style:
                          TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                    subtitle: const Text(
                      'Desactívala temporalmente si quieres pausarla sin borrarla.',
                      style: TextStyle(fontSize: 11.5),
                    ),
                    value: isActive,
                    onChanged: (v) => setLocal(() => isActive = v),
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
              key: const Key('btn_save_catchphrase'),
              onPressed: () {
                if (phraseCtrl.text.trim().isEmpty) return;
                if (existing == null) {
                  widget.controller.addCatchphrase(
                    phrase: phraseCtrl.text,
                    category: category,
                    usageNote: noteCtrl.text,
                    characterId: characterId,
                    isRequiredPerEpisode: isRequired,
                    isActive: isActive,
                  );
                } else {
                  widget.controller.updateCatchphrase(
                    existing.copyWith(
                      phrase: phraseCtrl.text.trim(),
                      category: category,
                      usageNote: noteCtrl.text.trim(),
                      characterId: characterId,
                      clearCharacter: characterId == null,
                      isRequiredPerEpisode: isRequired,
                      isActive: isActive,
                    ),
                  );
                }
                Navigator.of(ctx).pop();
              },
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editViralFormulaDialog([ViralFormula? existing]) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final hookCtrl = TextEditingController(text: existing?.openingHook ?? '');
    final pacingCtrl =
        TextEditingController(text: existing?.pacingAndRules ?? '');
    bool isActive = existing?.isActive ?? true;

    final initialParts = (existing != null && existing.parts.isNotEmpty)
        ? existing.parts
        : const [
            ViralFormulaPart(
              label: '1. Un Mundo',
              description:
                  'Presenta el pueblo, ciudad, mundo o escuela con su rasgo único.',
            ),
            ViralFormulaPart(
              label: '2. Una Norma',
              description:
                  'Define la regla absurda o estricta que todos deben cumplir.',
            ),
            ViralFormulaPart(
              label: '3. Un Peligro',
              description:
                  'Qué amenaza concreta se desata si alguien rompe la norma.',
            ),
          ];

    final partRows = initialParts
        .map((p) => (
              label: TextEditingController(text: p.label),
              desc: TextEditingController(text: p.description),
            ))
        .toList();

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(existing == null
              ? 'Nueva Fórmula Viral de Video'
              : 'Editar Fórmula Viral'),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 560,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    key: const Key('input_viral_formula_name'),
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Nombre de la fórmula viral',
                      hintText:
                          'Ej. Fórmula de 3 Partes: Un Mundo · Una Norma · Un Peligro',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: hookCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Gancho / Frase de apertura (primeros 3s)',
                      hintText:
                          'Ej. En este [pueblo / ciudad / mundo / escuela], nunca [regla]...',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Bloques / Partes de la fórmula:',
                        style: TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 13),
                      ),
                      TextButton.icon(
                        onPressed: () {
                          setLocal(() {
                            partRows.add((
                              label: TextEditingController(
                                  text: '${partRows.length + 1}. Nueva Parte'),
                              desc: TextEditingController(),
                            ));
                          });
                        },
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text('Añadir parte'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ...partRows.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final row = entry.value;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        border: Border.all(
                            color: Theme.of(ctx).colorScheme.outlineVariant),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: row.label,
                                  decoration: const InputDecoration(
                                    labelText: 'Nombre de la parte',
                                    isDense: true,
                                    border: OutlineInputBorder(),
                                  ),
                                  style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600),
                                ),
                              ),
                              if (partRows.length > 1) ...[
                                const SizedBox(width: 6),
                                IconButton(
                                  tooltip: 'Quitar parte',
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () =>
                                      setLocal(() => partRows.removeAt(idx)),
                                  icon: Icon(Icons.delete_outline,
                                      size: 18,
                                      color: Theme.of(ctx).colorScheme.error),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 6),
                          TextField(
                            controller: row.desc,
                            maxLines: 2,
                            decoration: const InputDecoration(
                              labelText: 'Qué debe ocurrir en esta parte',
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                            style: const TextStyle(fontSize: 12),
                          ),
                        ],
                      ),
                    );
                  }),
                  const SizedBox(height: 8),
                  TextField(
                    controller: pacingCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Reglas de ritmo / duración / cierre',
                      hintText:
                          'Ej. Gancho en 3s, 1 solo peligro principal, giro final compartible.',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 6),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text(
                      'Activa para los Agentes IA',
                      style:
                          TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                    subtitle: const Text(
                      'Los Agentes 1, 2, 3 y 4 estructurarán el episodio siguiendo esta fórmula.',
                      style: TextStyle(fontSize: 11.5),
                    ),
                    value: isActive,
                    onChanged: (v) => setLocal(() => isActive = v),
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
                final parts = partRows
                    .where((r) =>
                        r.label.text.trim().isNotEmpty ||
                        r.desc.text.trim().isNotEmpty)
                    .map((r) => ViralFormulaPart(
                          label: r.label.text.trim().isEmpty
                              ? 'Parte'
                              : r.label.text.trim(),
                          description: r.desc.text.trim(),
                        ))
                    .toList();
                if (existing == null) {
                  widget.controller.addViralFormula(
                    name: nameCtrl.text,
                    openingHook: hookCtrl.text,
                    parts: parts,
                    pacingAndRules: pacingCtrl.text,
                    isActive: isActive,
                  );
                } else {
                  widget.controller.updateViralFormula(
                    existing.copyWith(
                      name: nameCtrl.text.trim().isEmpty
                          ? existing.name
                          : nameCtrl.text.trim(),
                      openingHook: hookCtrl.text.trim(),
                      parts: parts,
                      pacingAndRules: pacingCtrl.text.trim(),
                      isActive: isActive,
                    ),
                  );
                }
                Navigator.of(ctx).pop();
              },
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editInspirationDialog([StoryInspiration? existing]) async {
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final pacingCtrl = TextEditingController(text: existing?.pacingNotes ?? '');
    final toneCtrl =
        TextEditingController(text: existing?.toneAndWorldNotes ?? '');
    final avoidCtrl = TextEditingController(text: existing?.avoidNotes ?? '');
    String category = StoryInspiration.categories.contains(existing?.category)
        ? existing!.category
        : StoryInspiration.categories.first;
    bool isActive = existing?.isActive ?? true;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(existing == null
              ? 'Nueva Inspiración / Referente'
              : 'Editar Inspiración'),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 540,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextField(
                          key: const Key('input_inspiration_title'),
                          controller: titleCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Obra, película, serie o canal referente',
                            hintText:
                                'Ej. Las Aventuras de Sharkboy y Lavagirl',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: DropdownButtonFormField<String>(
                          initialValue: category,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Tipo',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          items: StoryInspiration.categories
                              .map((c) => DropdownMenuItem(
                                    value: c,
                                    child: Text(c,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 12.5)),
                                  ))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setLocal(() => category = v);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: pacingCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Qué tomar de su RITMO y energía',
                      hintText:
                          'Ej. Ritmo frenético de aventura infantil, obstáculos nuevos cada pocos segundos, cero pausas aburridas...',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: toneCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Qué tomar de su TONO, humor y mundo',
                      hintText:
                          'Ej. Mundos imaginarios literales (tipo Planeta Drool), héroes con poderes opuestos, villano cómico teatral...',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: avoidCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Qué NO copiar (límites de originalidad)',
                      hintText:
                          'Ej. No copiar personajes ni nombres con copyright; solo absorber su ritmo y chispa creativa.',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 6),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text(
                      'Activa para los Agentes IA',
                      style:
                          TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                    subtitle: const Text(
                      'Los Agentes de Guión, Crítica y Storyboard imitarán este ritmo y energía.',
                      style: TextStyle(fontSize: 11.5),
                    ),
                    value: isActive,
                    onChanged: (v) => setLocal(() => isActive = v),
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
                if (existing == null) {
                  widget.controller.addInspiration(
                    title: titleCtrl.text,
                    category: category,
                    pacingNotes: pacingCtrl.text,
                    toneAndWorldNotes: toneCtrl.text,
                    avoidNotes: avoidCtrl.text,
                    isActive: isActive,
                  );
                } else {
                  widget.controller.updateInspiration(
                    existing.copyWith(
                      title: titleCtrl.text.trim().isEmpty
                          ? existing.title
                          : titleCtrl.text.trim(),
                      category: category,
                      pacingNotes: pacingCtrl.text.trim(),
                      toneAndWorldNotes: toneCtrl.text.trim(),
                      avoidNotes: avoidCtrl.text.trim(),
                      isActive: isActive,
                    ),
                  );
                }
                Navigator.of(ctx).pop();
              },
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _uploadRefImage(
    Future<void> Function(
      Uint8List bytes, {
      String extension,
      String contentType,
    }) onLoaded,
  ) async {
    final files = await FilePicker.pickFiles(type: FileType.image);
    if (files.isEmpty) return;
    final f = files.first;
    final bytes = await f.xFile.readAsBytes();
    if (bytes.isEmpty) return;
    final ext = (f.extension ?? 'png').toLowerCase();
    final mime = ext == 'jpg' || ext == 'jpeg'
        ? 'image/jpeg'
        : (ext == 'webp' ? 'image/webp' : 'image/png');
    await onLoaded(bytes, extension: ext, contentType: mime);
  }

  Future<void> _editCharacterDialog([StoryCharacter? existing]) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final roleCtrl = TextEditingController(text: existing?.role ?? '');
    final tagCtrl = TextEditingController(text: existing?.triggerTag ?? '');
    final appCtrl =
        TextEditingController(text: existing?.appearancePrompt ?? '');
    final persCtrl =
        TextEditingController(text: existing?.personalityNotes ?? '');
    final mutableCtrl =
        TextEditingController(text: existing?.mutableTraitsHint ?? '');
    String selectedColor = existing?.colorHex ??
        StoryConstants.paletteHexes[
            widget.controller.activeProject.characters.length %
                StoryConstants.paletteHexes.length];

    // Blender 3D Roblox appearance state
    final existing3d = existing?.blender3dConfig ?? const {};
    String rbSkin = (existing3d['skin_hex'] ?? '#F4C997').toString();
    String rbShirt = (existing3d['shirt_hex'] ?? selectedColor).toString();
    String rbPants = (existing3d['pants_hex'] ?? '#1E293B').toString();
    String rbAccessory = (existing3d['accessory'] ?? 'hair_spiky').toString();
    if (!StoryConstants.robloxAccessories.containsKey(rbAccessory)) {
      rbAccessory = 'hair_spiky';
    }
    String rbBackAcc = (existing3d['back_accessory'] ?? 'none').toString();
    if (!StoryConstants.robloxBackAccessories.containsKey(rbBackAcc)) {
      rbBackAcc = 'none';
    }
    final rbAssetCtrl = TextEditingController(
      text: (existing3d['asset_path'] ?? '').toString(),
    );

    // Turnaround / Character Sheet state inside the creation/edit modal
    String? existingSheetUrl = existing?.referenceImageUrl;
    Uint8List? pendingSheetBytes;
    String pendingSheetExt = 'png';
    String pendingSheetMime = 'image/png';
    bool removedExistingSheet = false;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final cs = Theme.of(ctx).colorScheme;
          final hasSheet = pendingSheetBytes != null ||
              (!removedExistingSheet &&
                  existingSheetUrl != null &&
                  existingSheetUrl.isNotEmpty);

          Future<void> pickTurnaroundSheet() async {
            final files = await FilePicker.pickFiles(type: FileType.image);
            if (files.isEmpty) return;
            final f = files.first;
            final bytes = await f.xFile.readAsBytes();
            if (bytes.isEmpty) return;
            final ext = (f.extension ?? 'png').toLowerCase();
            final mime = ext == 'jpg' || ext == 'jpeg'
                ? 'image/jpeg'
                : (ext == 'webp' ? 'image/webp' : 'image/png');
            setLocal(() {
              pendingSheetBytes = bytes;
              pendingSheetExt = ext;
              pendingSheetMime = mime;
              removedExistingSheet = false;
            });
          }

          return AlertDialog(
            title: Text(existing == null
                ? 'Nuevo Personaje (Estado Base)'
                : 'Editar ${existing.name} (Estado Base)'),
            content: SingleChildScrollView(
              child: SizedBox(
                width: 540,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: cs.primaryContainer.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                            color: cs.primary.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.auto_fix_high_outlined,
                              size: 16, color: cs.primary),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Esta ficha define el Estado Base (neutro) del personaje para evitar que la IA delire. Si un episodio requiere cambios temporales (envejecer, ensuciarse, disfraz, golpes o efectos), se aplicarán como Modificadores Temporales en cada escena y luego volverá a esta base.',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: cs.onSurface,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Nombre del personaje',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: roleCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Rol',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: tagCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Tag / Token IA',
                              hintText: 'ej. @Voly',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // CHARACTER SHEET / TURNAROUND SHEET (360° / MODEL SHEET)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: cs.surfaceContainerHighest.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: cs.outlineVariant),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.accessibility_new_outlined,
                                  size: 18, color: cs.primary),
                              const SizedBox(width: 6),
                              const Expanded(
                                child: Text(
                                  'Hoja de Personaje / Turnaround Sheet (360° · Estado Base)',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Sube la hoja de giro (frontal, 3/4, perfil, espalda) en su estado normal/neutro. Los agentes la usarán como identidad base y aplicarán encima cualquier modificador temporal de la escena.',
                            style: TextStyle(
                                fontSize: 11.5, color: cs.onSurfaceVariant),
                          ),
                          const SizedBox(height: 10),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: AspectRatio(
                              aspectRatio: 16 / 9,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF3F3F1),
                                  border: Border.all(color: cs.outlineVariant),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: pendingSheetBytes != null
                                    ? Image.memory(
                                        pendingSheetBytes!,
                                        fit: BoxFit.contain,
                                      )
                                    : (!removedExistingSheet &&
                                            existingSheetUrl != null &&
                                            existingSheetUrl.isNotEmpty)
                                        ? SceneVisualFrame(
                                            imageUrl: existingSheetUrl,
                                            sceneNumber: 1,
                                            aspectCode: '16:9',
                                            fit: BoxFit.contain,
                                            backgroundColor:
                                                const Color(0xFFF3F3F1),
                                          )
                                        : InkWell(
                                            onTap: pickTurnaroundSheet,
                                            child: Center(
                                              child: Column(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    Icons
                                                        .add_photo_alternate_outlined,
                                                    size: 32,
                                                    color: cs.primary,
                                                  ),
                                                  const SizedBox(height: 6),
                                                  const Text(
                                                    'Haz clic para subir Turnaround / Character Sheet',
                                                    style: TextStyle(
                                                      fontSize: 12.5,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color: Color(0xFF44403C),
                                                    ),
                                                  ),
                                                  const SizedBox(height: 2),
                                                  const Text(
                                                    'PNG, JPG o WebP · Vista completa sin recortes',
                                                    style: TextStyle(
                                                      fontSize: 11,
                                                      color: Color(0xFF78716C),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              FilledButton.tonalIcon(
                                key: const Key('btn_pick_turnaround_sheet'),
                                style: FilledButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                ),
                                onPressed: pickTurnaroundSheet,
                                icon: const Icon(
                                    Icons.add_photo_alternate_outlined,
                                    size: 16),
                                label: Text(
                                  hasSheet
                                      ? 'Cambiar Hoja de Personaje'
                                      : 'Subir Turnaround / Character Sheet',
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                              if (hasSheet)
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                  ),
                                  onPressed: () => setLocal(() {
                                    pendingSheetBytes = null;
                                    removedExistingSheet = true;
                                  }),
                                  icon: Icon(Icons.delete_outline,
                                      size: 15, color: cs.error),
                                  label: Text(
                                    'Quitar imagen',
                                    style: TextStyle(
                                        fontSize: 12, color: cs.error),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 12),
                    TextField(
                      controller: appCtrl,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        labelText:
                            'Apariencia física y vestuario BASE (Estado neutro · Clave IA)',
                        hintText:
                            'Rostro, silueta, peinado, proporciones y vestuario habitual de referencia. La IA mantendrá esta identidad base y aplicará cambios temporales si la trama de una escena lo exige...',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: persCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Personalidad / Lore / Expresiones base',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      key: const Key('input_char_mutable_traits'),
                      controller: mutableCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText:
                            'Adaptabilidad / variaciones permitidas por trama (opcional)',
                        hintText:
                            'Ej. Puede envejecer, ensuciarse, cambiar de ropa o ganar poderes temporales según el episodio, volviendo siempre a su estado base...',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text('Color identificador:',
                        style: TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      children: StoryConstants.paletteHexes.map((hex) {
                        final active = hex == selectedColor;
                        return GestureDetector(
                          onTap: () => setLocal(() => selectedColor = hex),
                          child: Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: parseHexColor(hex),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color:
                                    active ? Colors.black : Colors.transparent,
                                width: 3,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 14),
                    // BLENDER 3D ROBLOX APPEARANCE PANEL
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEA580C).withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: const Color(0xFFEA580C).withValues(alpha: 0.30),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.view_in_ar_rounded,
                                  size: 16, color: Color(0xFFEA580C)),
                              SizedBox(width: 6),
                              Text(
                                'Apariencia 3D Roblox (Blender)',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          const Text('Tono de piel:',
                              style: TextStyle(fontSize: 11.5)),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 6,
                            children: StoryConstants.robloxSkinPresets
                                .map((hex) => GestureDetector(
                                      onTap: () => setLocal(() => rbSkin = hex),
                                      child: Container(
                                        width: 22,
                                        height: 22,
                                        decoration: BoxDecoration(
                                          color: parseHexColor(hex),
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: rbSkin == hex
                                                ? Colors.black
                                                : Colors.black26,
                                            width: rbSkin == hex ? 2.5 : 1,
                                          ),
                                        ),
                                      ),
                                    ))
                                .toList(),
                          ),
                          const SizedBox(height: 8),
                          const Text('Camisa / Torso:',
                              style: TextStyle(fontSize: 11.5)),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 6,
                            children: StoryConstants.robloxOutfitPresets
                                .map((hex) => GestureDetector(
                                      onTap: () =>
                                          setLocal(() => rbShirt = hex),
                                      child: Container(
                                        width: 22,
                                        height: 22,
                                        decoration: BoxDecoration(
                                          color: parseHexColor(hex),
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: rbShirt == hex
                                                ? Colors.black
                                                : Colors.black26,
                                            width: rbShirt == hex ? 2.5 : 1,
                                          ),
                                        ),
                                      ),
                                    ))
                                .toList(),
                          ),
                          const SizedBox(height: 8),
                          const Text('Pantalón / Piernas:',
                              style: TextStyle(fontSize: 11.5)),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 6,
                            children: StoryConstants.robloxOutfitPresets
                                .map((hex) => GestureDetector(
                                      onTap: () =>
                                          setLocal(() => rbPants = hex),
                                      child: Container(
                                        width: 22,
                                        height: 22,
                                        decoration: BoxDecoration(
                                          color: parseHexColor(hex),
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: rbPants == hex
                                                ? Colors.black
                                                : Colors.black26,
                                            width: rbPants == hex ? 2.5 : 1,
                                          ),
                                        ),
                                      ),
                                    ))
                                .toList(),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: DropdownButtonFormField<String>(
                                  initialValue: rbAccessory,
                                  isExpanded: true,
                                  decoration: const InputDecoration(
                                    labelText: 'Cabeza / Pelo',
                                    border: OutlineInputBorder(),
                                    isDense: true,
                                  ),
                                  items: StoryConstants.robloxAccessories.entries
                                      .map((e) => DropdownMenuItem(
                                            value: e.key,
                                            child: Text(e.value,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                    fontSize: 12)),
                                          ))
                                      .toList(),
                                  onChanged: (v) {
                                    if (v != null) {
                                      setLocal(() => rbAccessory = v);
                                    }
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: DropdownButtonFormField<String>(
                                  initialValue: rbBackAcc,
                                  isExpanded: true,
                                  decoration: const InputDecoration(
                                    labelText: 'Accesorio extra',
                                    border: OutlineInputBorder(),
                                    isDense: true,
                                  ),
                                  items: StoryConstants
                                      .robloxBackAccessories.entries
                                      .map((e) => DropdownMenuItem(
                                            value: e.key,
                                            child: Text(e.value,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                    fontSize: 12)),
                                          ))
                                      .toList(),
                                  onChanged: (v) {
                                    if (v != null) {
                                      setLocal(() => rbBackAcc = v);
                                    }
                                  },
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: rbAssetCtrl,
                            decoration: const InputDecoration(
                              labelText:
                                  'Modelo 3D propio opcional (.blend / .glb)',
                              hintText:
                                  'Vacío = genera muñeco Roblox automático',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                            style: const TextStyle(fontSize: 12),
                          ),
                        ],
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
                onPressed: () async {
                  final next3d = <String, dynamic>{
                    'skin_hex': rbSkin,
                    'shirt_hex': rbShirt,
                    'pants_hex': rbPants,
                    'shoes_hex': '#0F172A',
                    'accessory': rbAccessory,
                    'accessory_hex': selectedColor,
                    'back_accessory': rbBackAcc,
                    if (rbAssetCtrl.text.trim().isNotEmpty)
                      'asset_path': rbAssetCtrl.text.trim(),
                  };
                  late String targetCharId;
                  if (existing == null) {
                    final created = widget.controller.addCharacter(
                      name: nameCtrl.text,
                      role: roleCtrl.text,
                      appearancePrompt: appCtrl.text,
                    );
                    targetCharId = created.id;
                    widget.controller.updateCharacter(created.copyWith(
                      triggerTag: tagCtrl.text.trim(),
                      personalityNotes: persCtrl.text,
                      mutableTraitsHint: mutableCtrl.text.trim(),
                      colorHex: selectedColor,
                      blender3dConfig: next3d,
                    ));
                  } else {
                    targetCharId = existing.id;
                    widget.controller.updateCharacter(existing.copyWith(
                      name: nameCtrl.text.trim().isEmpty
                          ? existing.name
                          : nameCtrl.text.trim(),
                      role: roleCtrl.text,
                      triggerTag: tagCtrl.text.trim(),
                      appearancePrompt: appCtrl.text,
                      personalityNotes: persCtrl.text,
                      mutableTraitsHint: mutableCtrl.text.trim(),
                      colorHex: selectedColor,
                      blender3dConfig: next3d,
                      clearReferenceImage:
                          removedExistingSheet && pendingSheetBytes == null,
                    ));
                  }

                  if (pendingSheetBytes != null) {
                    await widget.controller.setCharacterRefImageBytes(
                      targetCharId,
                      pendingSheetBytes!,
                      extension: pendingSheetExt,
                      contentType: pendingSheetMime,
                    );
                  }
                  if (ctx.mounted) Navigator.of(ctx).pop();
                },
                child: const Text('Guardar'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _editLocationDialog([StoryLocation? existing]) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final tagCtrl = TextEditingController(text: existing?.triggerTag ?? '');
    final descCtrl =
        TextEditingController(text: existing?.visualDescription ?? '');
    final lightCtrl = TextEditingController(text: existing?.lightingMood ?? '');
    final existing3d = existing?.blender3dConfig ?? const {};
    String envPreset =
        (existing3d['environment_preset'] ?? 'auto').toString();
    if (!StoryConstants.robloxEnvironments.containsKey(envPreset)) {
      envPreset = 'auto';
    }
    final envAssetCtrl = TextEditingController(
      text: (existing3d['asset_path'] ?? '').toString(),
    );

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title:
              Text(existing == null ? 'Nuevo Escenario' : 'Editar Escenario'),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 480,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Nombre del escenario / locación',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: tagCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Tag / Token IA (opcional)',
                      hintText: 'ej. @Set_AvenidaSector4',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: descCtrl,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      labelText:
                          'Descripción visual fija (arquitectura, fondo, clima)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: lightCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Iluminación y atmósfera',
                      hintText:
                          'Ej. Atardecer nublado azulado con reflejos cálidos...',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: envPreset,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Mundo 3D Roblox (Blender)',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: StoryConstants.robloxEnvironments.entries
                        .map((e) => DropdownMenuItem(
                              value: e.key,
                              child: Text(e.value,
                                  style: const TextStyle(fontSize: 12.5)),
                            ))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setLocal(() => envPreset = v);
                    },
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: envAssetCtrl,
                    decoration: const InputDecoration(
                      labelText:
                          'Escenario .blend / .glb propio (opcional)',
                      hintText: 'Vacío = construye el mundo Roblox automático',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    style: const TextStyle(fontSize: 12),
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
                final next3d = <String, dynamic>{
                  'environment_preset': envPreset,
                  if (envAssetCtrl.text.trim().isNotEmpty)
                    'asset_path': envAssetCtrl.text.trim(),
                };
                if (existing == null) {
                  final created = widget.controller.addLocation(
                    name: nameCtrl.text,
                    visualDescription: descCtrl.text,
                    lightingMood: lightCtrl.text,
                  );
                  widget.controller.updateLocation(
                    created.copyWith(
                      triggerTag: tagCtrl.text.trim(),
                      blender3dConfig: next3d,
                    ),
                  );
                } else {
                  widget.controller.updateLocation(existing.copyWith(
                    name: nameCtrl.text.trim().isEmpty
                        ? existing.name
                        : nameCtrl.text.trim(),
                    triggerTag: tagCtrl.text.trim(),
                    visualDescription: descCtrl.text,
                    lightingMood: lightCtrl.text,
                    blender3dConfig: next3d,
                  ));
                }
                Navigator.of(ctx).pop();
              },
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editPropDialog([StoryProp? existing]) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final tagCtrl = TextEditingController(text: existing?.triggerTag ?? '');
    final descCtrl =
        TextEditingController(text: existing?.visualDescription ?? '');

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'Nuevo Objeto / Prop' : 'Editar Objeto'),
        content: SizedBox(
          width: 460,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nombre del objeto',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: tagCtrl,
                decoration: const InputDecoration(
                  labelText: 'Tag / Token IA (opcional)',
                  hintText: 'ej. @Prop_CapsulaCian',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: descCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText:
                      'Descripción física exacta (material, tamaño, color)',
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
              if (existing == null) {
                final created = widget.controller.addProp(
                  name: nameCtrl.text,
                  visualDescription: descCtrl.text,
                );
                if (tagCtrl.text.trim().isNotEmpty) {
                  widget.controller.updateProp(
                    created.copyWith(triggerTag: tagCtrl.text.trim()),
                  );
                }
              } else {
                widget.controller.updateProp(existing.copyWith(
                  name: nameCtrl.text.trim().isEmpty
                      ? existing.name
                      : nameCtrl.text.trim(),
                  triggerTag: tagCtrl.text.trim(),
                  visualDescription: descCtrl.text,
                ));
              }
              Navigator.of(ctx).pop();
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    _syncFromProject();
    final proj = widget.controller.activeProject;
    final cs = Theme.of(context).colorScheme;
    final isDirty = _hasPendingGlobalEdits || widget.controller.hasUnsavedChanges;
    final savedAt = widget.controller.lastSavedAt;
    final savedTime = savedAt == null
        ? ''
        : ' (${savedAt.hour.toString().padLeft(2, '0')}:${savedAt.minute.toString().padLeft(2, '0')}:${savedAt.second.toString().padLeft(2, '0')})';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Live Save Status & Explicit Save CTA Bar
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 14),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: isDirty
                      ? const Color(0xFFD97706).withValues(alpha: 0.1)
                      : const Color(0xFF059669).withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isDirty
                        ? const Color(0xFFD97706).withValues(alpha: 0.45)
                        : const Color(0xFF059669).withValues(alpha: 0.35),
                  ),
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
                        Icon(
                          isDirty
                              ? Icons.pending_outlined
                              : Icons.check_circle_outline,
                          size: 18,
                          color: isDirty
                              ? const Color(0xFFD97706)
                              : const Color(0xFF059669),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          isDirty
                              ? 'Guardando cambios de la Biblia...'
                              : 'Biblia guardada en el dispositivo$savedTime',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: isDirty
                                ? const Color(0xFFB45309)
                                : const Color(0xFF047857),
                          ),
                        ),
                      ],
                    ),
                    FilledButton.tonalIcon(
                      key: const Key('btn_save_bible_now'),
                      style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () async {
                        await widget.controller.saveNow();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                '✓ Biblia del Proyecto guardada en el dispositivo.',
                              ),
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.save_outlined, size: 16),
                      label: const Text('Guardar Biblia ahora',
                          style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
              ),

              // Global Style & Consistency Guardrails Card
              Card(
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
                      Row(
                        children: [
                          Icon(Icons.auto_awesome, color: cs.primary),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'ADN Visual y Reglas Globales de "${proj.title}"',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 16),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Estos parámetros se comparten automáticamente en TODOS los episodios y se inyectan en cada prompt de IA para evitar pérdida de contexto.',
                        style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _styleCtrl,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'Estilo visual global del proyecto',
                          hintText:
                              'Ej. Cine 35mm realista, anime clásico 90s, animación 3D estilizada...',
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (_) => _scheduleGlobalSync(),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _paletteCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Paleta cromática fija',
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (_) => _scheduleGlobalSync(),
                      ),
                      const SizedBox(height: 14),

                      // GEMINI APP CUSTOM STYLE (@TAG) + STYLE REFERENCE IMAGE (NANO BANANA 3)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: cs.primaryContainer.withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: cs.primary.withValues(alpha: 0.32)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.auto_awesome_outlined,
                                    size: 18, color: cs.primary),
                                const SizedBox(width: 6),
                                const Expanded(
                                  child: Text(
                                    'Estilo de Gemini App (@estilo) + Referencia Visual de Estilo',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Conecta tu estilo personalizado de Gemini (ej. @bloques_mate_soyvoly) para copiar y pegar prompts con tu suscripción en 1 clic, y sube tu imagen de referencia de estilo para que el Agente 5 (API) replique las mismas texturas e iluminación.',
                              style: TextStyle(
                                  fontSize: 11.5, color: cs.onSurfaceVariant),
                            ),
                            const SizedBox(height: 10),
                            LayoutBuilder(
                              builder: (context, c) {
                                final wide = c.maxWidth >= 560;
                                final handleField = TextField(
                                  key: const Key('input_gemini_style_handle'),
                                  controller: _geminiStyleHandleCtrl,
                                  decoration: const InputDecoration(
                                    labelText:
                                        'Tag de Estilo en Gemini App (@estilo)',
                                    hintText: 'ej. @bloques_mate_soyvoly',
                                    prefixIcon: Icon(Icons.alternate_email,
                                        size: 17),
                                    border: OutlineInputBorder(),
                                    isDense: true,
                                  ),
                                  onChanged: (_) => _scheduleGlobalSync(),
                                );
                                final urlField = TextField(
                                  key: const Key('input_gemini_style_url'),
                                  controller: _geminiStyleUrlCtrl,
                                  decoration: const InputDecoration(
                                    labelText:
                                        'Enlace a tu Estilo o Gemini App (opcional)',
                                    hintText: 'https://gemini.google.com/app',
                                    prefixIcon:
                                        Icon(Icons.open_in_new, size: 17),
                                    border: OutlineInputBorder(),
                                    isDense: true,
                                  ),
                                  onChanged: (_) => _scheduleGlobalSync(),
                                );
                                if (wide) {
                                  return Row(
                                    children: [
                                      Expanded(flex: 5, child: handleField),
                                      const SizedBox(width: 10),
                                      Expanded(flex: 6, child: urlField),
                                    ],
                                  );
                                }
                                return Column(
                                  children: [
                                    handleField,
                                    const SizedBox(height: 8),
                                    urlField,
                                  ],
                                );
                              },
                            ),
                            const SizedBox(height: 12),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(
                                  width: 210,
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: AspectRatio(
                                      aspectRatio: 16 / 9,
                                      child: Container(
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFF3F3F1),
                                          border: Border.all(
                                              color: cs.outlineVariant),
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                        child: proj.styleReferenceImageUrl !=
                                                    null &&
                                                proj.styleReferenceImageUrl!
                                                    .isNotEmpty
                                            ? InkWell(
                                                onTap: () =>
                                                    showReferenceLightbox(
                                                  context,
                                                  title:
                                                      'Referencia de Estilo — ${proj.normalizedGeminiStyleHandle.isNotEmpty ? proj.normalizedGeminiStyleHandle : proj.title}',
                                                  subtitle:
                                                      'Usada por el Agente 5 (API) para replicar texturas, acabado mate e iluminación.',
                                                  imageUrl: proj
                                                      .styleReferenceImageUrl!,
                                                ),
                                                child: SceneVisualFrame(
                                                  imageUrl: proj
                                                      .styleReferenceImageUrl,
                                                  sceneNumber: 1,
                                                  aspectCode: '16:9',
                                                  fit: BoxFit.contain,
                                                  backgroundColor:
                                                      const Color(0xFFF3F3F1),
                                                ),
                                              )
                                            : Center(
                                                child: Column(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Icon(
                                                      Icons
                                                          .palette_outlined,
                                                      size: 24,
                                                      color: cs.primary,
                                                    ),
                                                    const SizedBox(height: 4),
                                                    Text(
                                                      'Sin imagen de estilo',
                                                      style: TextStyle(
                                                        fontSize: 11,
                                                        color: cs
                                                            .onSurfaceVariant,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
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
                                      const Text(
                                        'Imagen de Referencia de Estilo (Agente 5 · Nano Banana)',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        'Sube la imagen muestra de tu estilo (texturas, materiales, luz). Cuando generes Keyframes con el Agente 5, se enviará como referencia de estilo junto al Turnaround 360°.',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: cs.onSurfaceVariant,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 6,
                                        children: [
                                          FilledButton.tonalIcon(
                                            key: const Key(
                                                'btn_upload_style_ref'),
                                            style: FilledButton.styleFrom(
                                              visualDensity:
                                                  VisualDensity.compact,
                                            ),
                                            onPressed: () => _uploadRefImage(
                                              (bytes,
                                                      {extension = 'png',
                                                      contentType =
                                                          'image/png'}) =>
                                                  widget.controller
                                                      .setProjectStyleRefImageBytes(
                                                bytes,
                                                extension: extension,
                                                contentType: contentType,
                                              ),
                                            ),
                                            icon: const Icon(
                                                Icons
                                                    .add_photo_alternate_outlined,
                                                size: 15),
                                            label: Text(
                                              proj.styleReferenceImageUrl !=
                                                          null &&
                                                      proj
                                                          .styleReferenceImageUrl!
                                                          .isNotEmpty
                                                  ? 'Cambiar imagen de estilo'
                                                  : 'Subir imagen de estilo',
                                              style:
                                                  const TextStyle(fontSize: 12),
                                            ),
                                          ),
                                          if (proj.styleReferenceImageUrl !=
                                                  null &&
                                              proj.styleReferenceImageUrl!
                                                  .isNotEmpty)
                                            OutlinedButton.icon(
                                              style: OutlinedButton.styleFrom(
                                                visualDensity:
                                                    VisualDensity.compact,
                                              ),
                                              onPressed: widget.controller
                                                  .clearProjectStyleRefImage,
                                              icon: Icon(Icons.delete_outline,
                                                  size: 15, color: cs.error),
                                              label: Text(
                                                'Quitar',
                                                style: TextStyle(
                                                    fontSize: 12,
                                                    color: cs.error),
                                              ),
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
                      TextField(
                        controller: _rulesCtrl,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'Reglas globales anti-alucinación (Prompt negativo base)',
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (_) => _scheduleGlobalSync(),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _notesCtrl,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          labelText: 'Notas generales de dirección, ritmo y sonido',
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (_) => _scheduleGlobalSync(),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // EPISODIC NARRATIVE STYLE GUIDE (5-ACT TEMPLATE + GEMINI AGENTS MOLD)
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.auto_stories_outlined, color: cs.primary),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'Estilo Narrativo Episódico (Molde para Guión y Agentes Gemini)',
                              style: TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 15),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Define la estructura de actos por defecto (ej. 5 Actos televisivos con cliffhangers menores), el tono y la duración meta para que cada episodio nuevo y el Agente Guionista sigan tu molde.',
                        style: TextStyle(
                            fontSize: 12.5, color: cs.onSurfaceVariant),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 12,
                        runSpacing: 10,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          SizedBox(
                            width: 260,
                            child: DropdownButtonFormField<int>(
                              initialValue: [3, 4, 5].contains(proj.defaultActCount)
                                  ? proj.defaultActCount
                                  : 5,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Estructura de Actos por defecto',
                                border: OutlineInputBorder(),
                                isDense: true,
                              ),
                              items: const [
                                DropdownMenuItem(
                                    value: 5,
                                    child: Text(
                                      '5 Actos (Episódico TV)',
                                      overflow: TextOverflow.ellipsis,
                                    )),
                                DropdownMenuItem(
                                    value: 4,
                                    child: Text(
                                      '4 Actos (Arco expandido)',
                                      overflow: TextOverflow.ellipsis,
                                    )),
                                DropdownMenuItem(
                                    value: 3,
                                    child: Text(
                                      '3 Actos (Clásica / Corto)',
                                      overflow: TextOverflow.ellipsis,
                                    )),
                              ],
                              onChanged: (v) {
                                if (v != null) {
                                  _flushGlobalSync(immediateSave: false);
                                  widget.controller.updateActiveProject(
                                    widget.controller.activeProject
                                        .copyWith(defaultActCount: v),
                                  );
                                }
                              },
                            ),
                          ),
                          SizedBox(
                            width: 190,
                            child: TextField(
                              controller: _targetDurCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Duración meta / episodio (s)',
                                border: OutlineInputBorder(),
                                isDense: true,
                              ),
                              onChanged: (_) => _scheduleGlobalSync(),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _narrativeStyleCtrl,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          labelText:
                              'Reglas narrativas, tono, ritmo y uso de cliffhangers',
                          hintText:
                              'Ej. Comedia absurda ágil, Acto I presenta la regla, Actos II-IV escalan con giros breves, Acto V cierra con ironía y gancho...',
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (_) => _scheduleGlobalSync(),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // VERBAL IDENTITY: CATCHPHRASES, NARRATIVE FORMULAS & RECURRING GAGS
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.format_quote_rounded,
                                  color: cs.primary),
                              const SizedBox(width: 8),
                              const Text(
                                'Identidad Verbal: Muletillas, Fórmulas y Gags',
                                style: TextStyle(
                                    fontWeight: FontWeight.w700, fontSize: 15),
                              ),
                            ],
                          ),
                          FilledButton.tonalIcon(
                            key: const Key('btn_add_catchphrase'),
                            onPressed: () => _editCatchphraseDialog(),
                            icon: const Icon(Icons.add, size: 16),
                            label: const Text('Nueva Muletilla / Fórmula',
                                style: TextStyle(fontSize: 12.5)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Define frases recurrentes, plantillas con [huecos] (ej. «En este pueblo, [regla absurda]…») o remates cómicos. Las marcadas como obligatorias se verifican en Guión y se inyectan en los Agentes Gemini para aparecer en al menos 1 escena por episodio.',
                        style: TextStyle(
                            fontSize: 12.5, color: cs.onSurfaceVariant),
                      ),
                      const SizedBox(height: 12),
                      if (proj.catchphrases.isEmpty)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: cs.surfaceContainerHighest
                                .withValues(alpha: 0.35),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: cs.outlineVariant),
                          ),
                          child: Text(
                            'Sin muletillas ni fórmulas registradas todavía. Usa "+ Nueva Muletilla / Fórmula" para dar voz propia a tu serie.',
                            style: TextStyle(
                                fontSize: 12.5, color: cs.onSurfaceVariant),
                          ),
                        )
                      else
                        Column(
                          children: proj.catchphrases.map((cp) {
                            final linkedChar = cp.characterId != null
                                ? proj.findCharacter(cp.characterId!)
                                : null;
                            return Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: cp.isActive
                                    ? cs.surfaceContainerLowest
                                    : cs.surfaceContainerHighest
                                        .withValues(alpha: 0.35),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: cp.isActive && cp.isRequiredPerEpisode
                                      ? cs.primary.withValues(alpha: 0.45)
                                      : cs.outlineVariant,
                                ),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '«${cp.phrase}»',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 13.5,
                                            decoration: cp.isActive
                                                ? null
                                                : TextDecoration.lineThrough,
                                            color: cp.isActive
                                                ? cs.onSurface
                                                : cs.onSurfaceVariant,
                                          ),
                                        ),
                                        const SizedBox(height: 5),
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 4,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: [
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 7,
                                                      vertical: 2),
                                              decoration: BoxDecoration(
                                                color: cs.secondaryContainer,
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                              child: Text(
                                                cp.category,
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w700,
                                                  color:
                                                      cs.onSecondaryContainer,
                                                ),
                                              ),
                                            ),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 7,
                                                      vertical: 2),
                                              decoration: BoxDecoration(
                                                color: cp.isRequiredPerEpisode
                                                    ? const Color(0xFF059669)
                                                        .withValues(alpha: 0.14)
                                                    : cs.surfaceContainerHighest,
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                              child: Text(
                                                cp.isRequiredPerEpisode
                                                    ? '★ Obligatoria (mín. 1 escena)'
                                                    : 'Opcional / Rotativa',
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w700,
                                                  color: cp.isRequiredPerEpisode
                                                      ? const Color(0xFF059669)
                                                      : cs.onSurfaceVariant,
                                                ),
                                              ),
                                            ),
                                            if (linkedChar != null)
                                              Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  CircleAvatar(
                                                    radius: 4.5,
                                                    backgroundColor:
                                                        parseHexColor(
                                                            linkedChar
                                                                .colorHex),
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    linkedChar.name,
                                                    style: TextStyle(
                                                      fontSize: 11.5,
                                                      color:
                                                          cs.onSurfaceVariant,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                          ],
                                        ),
                                        if (cp.usageNote.isNotEmpty) ...[
                                          const SizedBox(height: 4),
                                          Text(
                                            'Tono / uso: ${cp.usageNote}',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: cs.onSurfaceVariant,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Switch(
                                        value: cp.isActive,
                                        onChanged: (_) => widget.controller
                                            .toggleCatchphraseActive(cp.id),
                                      ),
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          IconButton(
                                            tooltip: 'Editar',
                                            visualDensity:
                                                VisualDensity.compact,
                                            padding: EdgeInsets.zero,
                                            constraints: const BoxConstraints(
                                                minWidth: 28, minHeight: 28),
                                            onPressed: () =>
                                                _editCatchphraseDialog(cp),
                                            icon: const Icon(
                                                Icons.edit_outlined,
                                                size: 16),
                                          ),
                                          IconButton(
                                            tooltip: 'Eliminar',
                                            visualDensity:
                                                VisualDensity.compact,
                                            padding: EdgeInsets.zero,
                                            constraints: const BoxConstraints(
                                                minWidth: 28, minHeight: 28),
                                            onPressed: () => widget.controller
                                                .deleteCatchphrase(cp.id),
                                            icon: Icon(Icons.delete_outline,
                                                size: 16, color: cs.error),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // VIRAL FORMULAS SECTION (FOR AI AGENTS)
              Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: cs.outlineVariant),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.bolt_rounded,
                                  color: Color(0xFFD97706)),
                              const SizedBox(width: 8),
                              const Text(
                                'Fórmulas Virales de Video (Para Agentes IA)',
                                style: TextStyle(
                                    fontWeight: FontWeight.w700, fontSize: 15),
                              ),
                            ],
                          ),
                          FilledButton.tonalIcon(
                            key: const Key('btn_add_viral_formula'),
                            onPressed: () => _editViralFormulaDialog(),
                            icon: const Icon(Icons.add, size: 16),
                            label: const Text('Nueva Fórmula Viral',
                                style: TextStyle(fontSize: 12.5)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Define estructuras virales probadas (ej. Un Mundo · Una Norma · Un Peligro). Si descubres otra fórmula viral, agrégala aquí y activa o pausa las que quieres que obedezcan los Agentes IA.',
                        style: TextStyle(
                            fontSize: 12.5, color: cs.onSurfaceVariant),
                      ),
                      const SizedBox(height: 10),
                      // 1-click Viral Formula Presets
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'Plantillas 1-clic:',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                          ...ViralFormula.builtInPresets(
                            projectId: proj.id,
                            nextId: () => '',
                          ).map((preset) {
                            final alreadyAdded = proj.viralFormulas.any(
                              (f) =>
                                  f.name.trim().toLowerCase() ==
                                  preset.name.trim().toLowerCase(),
                            );
                            return ActionChip(
                              visualDensity: VisualDensity.compact,
                              avatar: Icon(
                                alreadyAdded
                                    ? Icons.check_circle_outline
                                    : Icons.add_circle_outline,
                                size: 15,
                                color: alreadyAdded
                                    ? const Color(0xFF059669)
                                    : const Color(0xFFD97706),
                              ),
                              label: Text(
                                preset.name.split(':').first,
                                style: const TextStyle(fontSize: 11.5),
                              ),
                              onPressed: () {
                                widget.controller
                                    .addViralFormulaFromPreset(preset);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Fórmula "${preset.name}" añadida y activada para los Agentes IA.',
                                    ),
                                  ),
                                );
                              },
                            );
                          }),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (proj.viralFormulas.isEmpty)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: cs.surfaceContainerHighest
                                .withValues(alpha: 0.35),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: cs.outlineVariant),
                          ),
                          child: Text(
                            'Aún no hay fórmulas virales en este proyecto. Pulsa una plantilla rápida arriba (ej. "Fórmula de 3 Partes") o crea la tuya con "+ Nueva Fórmula Viral".',
                            style: TextStyle(
                                fontSize: 12.5, color: cs.onSurfaceVariant),
                          ),
                        )
                      else
                        Column(
                          children: proj.viralFormulas.map((formula) {
                            return Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: formula.isActive
                                    ? const Color(0xFFD97706)
                                        .withValues(alpha: 0.06)
                                    : cs.surfaceContainerHighest
                                        .withValues(alpha: 0.35),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: formula.isActive
                                      ? const Color(0xFFD97706)
                                          .withValues(alpha: 0.45)
                                      : cs.outlineVariant,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          formula.name,
                                          style: TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 13.5,
                                            decoration: formula.isActive
                                                ? null
                                                : TextDecoration.lineThrough,
                                          ),
                                        ),
                                      ),
                                      Switch(
                                        value: formula.isActive,
                                        onChanged: (_) => widget.controller
                                            .toggleViralFormulaActive(
                                                formula.id),
                                      ),
                                      IconButton(
                                        tooltip: 'Editar fórmula',
                                        visualDensity: VisualDensity.compact,
                                        onPressed: () =>
                                            _editViralFormulaDialog(formula),
                                        icon: const Icon(Icons.edit_outlined,
                                            size: 16),
                                      ),
                                      IconButton(
                                        tooltip: 'Eliminar fórmula',
                                        visualDensity: VisualDensity.compact,
                                        onPressed: () => widget.controller
                                            .deleteViralFormula(formula.id),
                                        icon: Icon(Icons.delete_outline,
                                            size: 16, color: cs.error),
                                      ),
                                    ],
                                  ),
                                  if (formula.openingHook.trim().isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: cs.surface,
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(
                                            color: cs.outlineVariant),
                                      ),
                                      child: Text(
                                        'Gancho: «${formula.openingHook.trim()}»',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                  if (formula.parts.isNotEmpty) ...[
                                    const SizedBox(height: 8),
                                    ...formula.parts.map((part) => Padding(
                                          padding:
                                              const EdgeInsets.only(bottom: 4),
                                          child: Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        horizontal: 6,
                                                        vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: const Color(0xFFD97706)
                                                      .withValues(alpha: 0.14),
                                                  borderRadius:
                                                      BorderRadius.circular(5),
                                                ),
                                                child: Text(
                                                  part.label,
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w700,
                                                    color: Color(0xFFB45309),
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Text(
                                                  part.description,
                                                  style: const TextStyle(
                                                      fontSize: 12),
                                                ),
                                              ),
                                            ],
                                          ),
                                        )),
                                  ],
                                  if (formula.pacingAndRules
                                      .trim()
                                      .isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      'Ritmo: ${formula.pacingAndRules.trim()}',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: cs.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // CREATIVE INSPIRATIONS & REFERENCES SECTION (PACING, TONE, WORLD)
              Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: cs.outlineVariant),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.movie_filter_rounded,
                                  color: Color(0xFF7C3AED)),
                              const SizedBox(width: 8),
                              const Text(
                                'Inspiraciones y Referentes (Ritmo, Tono y Universo)',
                                style: TextStyle(
                                    fontWeight: FontWeight.w700, fontSize: 15),
                              ),
                            ],
                          ),
                          FilledButton.tonalIcon(
                            key: const Key('btn_add_inspiration'),
                            onPressed: () => _editInspirationDialog(),
                            icon: const Icon(Icons.add, size: 16),
                            label: const Text('Nueva Inspiración',
                                style: TextStyle(fontSize: 12.5)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Indica películas, series o canales de donde se inspira tu proyecto (ej. el ritmo aventurero e imaginación de Sharkboy y Lavagirl). Los Agentes IA adoptarán esa energía y velocidad de cortes manteniendo personajes originales.',
                        style: TextStyle(
                            fontSize: 12.5, color: cs.onSurfaceVariant),
                      ),
                      const SizedBox(height: 10),
                      // 1-click Inspiration Presets
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'Referentes 1-clic:',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                          ...StoryInspiration.builtInPresets(
                            projectId: proj.id,
                            nextId: () => '',
                          ).map((preset) {
                            final alreadyAdded = proj.inspirations.any(
                              (i) =>
                                  i.title.trim().toLowerCase() ==
                                  preset.title.trim().toLowerCase(),
                            );
                            return ActionChip(
                              visualDensity: VisualDensity.compact,
                              avatar: Icon(
                                alreadyAdded
                                    ? Icons.check_circle_outline
                                    : Icons.add_circle_outline,
                                size: 15,
                                color: alreadyAdded
                                    ? const Color(0xFF059669)
                                    : const Color(0xFF7C3AED),
                              ),
                              label: Text(
                                preset.title.replaceAll('Las Aventuras de ', ''),
                                style: const TextStyle(fontSize: 11.5),
                              ),
                              onPressed: () {
                                widget.controller
                                    .addInspirationFromPreset(preset);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Inspiración "${preset.title}" añadida y activada para los Agentes IA.',
                                    ),
                                  ),
                                );
                              },
                            );
                          }),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (proj.inspirations.isEmpty)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: cs.surfaceContainerHighest
                                .withValues(alpha: 0.35),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: cs.outlineVariant),
                          ),
                          child: Text(
                            'Sin referentes activos aún. Agrega "Sharkboy y Lavagirl" con 1 clic arriba o registra cualquier película/serie que inspire el ritmo de tus videos.',
                            style: TextStyle(
                                fontSize: 12.5, color: cs.onSurfaceVariant),
                          ),
                        )
                      else
                        Column(
                          children: proj.inspirations.map((ins) {
                            return Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: ins.isActive
                                    ? const Color(0xFF7C3AED)
                                        .withValues(alpha: 0.06)
                                    : cs.surfaceContainerHighest
                                        .withValues(alpha: 0.35),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: ins.isActive
                                      ? const Color(0xFF7C3AED)
                                          .withValues(alpha: 0.45)
                                      : cs.outlineVariant,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 7, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF7C3AED)
                                              .withValues(alpha: 0.14),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          ins.category,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: Color(0xFF6D28D9),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          ins.title,
                                          style: TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 13.5,
                                            decoration: ins.isActive
                                                ? null
                                                : TextDecoration.lineThrough,
                                          ),
                                        ),
                                      ),
                                      Switch(
                                        value: ins.isActive,
                                        onChanged: (_) => widget.controller
                                            .toggleInspirationActive(ins.id),
                                      ),
                                      IconButton(
                                        tooltip: 'Editar inspiración',
                                        visualDensity: VisualDensity.compact,
                                        onPressed: () =>
                                            _editInspirationDialog(ins),
                                        icon: const Icon(Icons.edit_outlined,
                                            size: 16),
                                      ),
                                      IconButton(
                                        tooltip: 'Eliminar inspiración',
                                        visualDensity: VisualDensity.compact,
                                        onPressed: () => widget.controller
                                            .deleteInspiration(ins.id),
                                        icon: Icon(Icons.delete_outline,
                                            size: 16, color: cs.error),
                                      ),
                                    ],
                                  ),
                                  if (ins.pacingNotes.trim().isNotEmpty) ...[
                                    const SizedBox(height: 6),
                                    Text(
                                      'Ritmo: ${ins.pacingNotes.trim()}',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ],
                                  if (ins.toneAndWorldNotes
                                      .trim()
                                      .isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      'Tono / Mundo: ${ins.toneAndWorldNotes.trim()}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: cs.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                  if (ins.avoidNotes.trim().isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      'Originalidad: ${ins.avoidNotes.trim()}',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontStyle: FontStyle.italic,
                                        color: cs.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 22),

              // CHARACTERS SECTION
              Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Personajes del Proyecto (Estado Base)',
                          style: TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 16),
                        ),
                        Text(
                          'Define aquí el Estado Base (neutro) de cada personaje. Los cambios pasajeros de un episodio (suciedad, vejez, disfraces, golpes) se aplican como Modificadores Temporales en cada escena sin perder su identidad.',
                          style: TextStyle(fontSize: 12.5),
                        ),
                      ],
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: () => _editCharacterDialog(),
                    icon: const Icon(Icons.person_add_outlined, size: 17),
                    label: const Text('Nuevo Personaje'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: proj.characters.map((c) {
                  final color = parseHexColor(c.colorHex);
                  final count = proj.episodes
                      .expand((e) => e.scenes)
                      .where((s) => s.characterIds.contains(c.id))
                      .length;
                  final hasSheet = c.referenceImageUrl != null &&
                      c.referenceImageUrl!.isNotEmpty;
                  return SizedBox(
                    width: 356,
                    child: Card(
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
                            Row(
                              children: [
                                CircleAvatar(
                                  backgroundColor: color,
                                  foregroundColor: Colors.white,
                                  radius: 18,
                                  child: Text(
                                    c.name.isNotEmpty
                                        ? c.name
                                            .substring(
                                                0, c.name.length >= 2 ? 2 : 1)
                                            .toUpperCase()
                                        : '?',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 12),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Wrap(
                                        spacing: 6,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          Text(c.name,
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 14)),
                                          if (c.triggerTag.isNotEmpty)
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 6,
                                                      vertical: 1),
                                              decoration: BoxDecoration(
                                                color: cs.primaryContainer,
                                                borderRadius:
                                                    BorderRadius.circular(5),
                                              ),
                                              child: Text(
                                                c.triggerTag,
                                                style: TextStyle(
                                                  fontFamily: 'monospace',
                                                  fontSize: 11,
                                                  color: cs.onPrimaryContainer,
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                      Text(
                                        '${c.role} · $count escena(s)',
                                        style: TextStyle(
                                            fontSize: 12,
                                            color: cs.onSurfaceVariant),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip:
                                      'Subir Hoja de Personaje / Turnaround Sheet',
                                  onPressed: () => _uploadRefImage(
                                    (bytes,
                                            {extension = 'png',
                                            contentType = 'image/png'}) =>
                                        widget.controller
                                            .setCharacterRefImageBytes(
                                      c.id,
                                      bytes,
                                      extension: extension,
                                      contentType: contentType,
                                    ),
                                  ),
                                  icon: const Icon(
                                      Icons.add_photo_alternate_outlined,
                                      size: 18),
                                ),
                                IconButton(
                                  onPressed: () => _editCharacterDialog(c),
                                  icon:
                                      const Icon(Icons.edit_outlined, size: 18),
                                ),
                                IconButton(
                                  onPressed: () =>
                                      widget.controller.deleteCharacter(c.id),
                                  icon: Icon(Icons.delete_outline,
                                      size: 18, color: cs.error),
                                ),
                              ],
                            ),
                            if (hasSheet) ...[
                              const SizedBox(height: 10),
                              InkWell(
                                onTap: () => showReferenceLightbox(
                                  context,
                                  title:
                                      'Turnaround / Character Sheet — ${c.name}',
                                  subtitle:
                                      '${c.role}${c.triggerTag.isNotEmpty ? " · ${c.triggerTag}" : ""}',
                                  imageUrl: c.referenceImageUrl!,
                                ),
                                borderRadius: BorderRadius.circular(10),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: AspectRatio(
                                    aspectRatio: 16 / 9,
                                    child: Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        SceneVisualFrame(
                                          imageUrl: c.referenceImageUrl,
                                          sceneNumber: 1,
                                          aspectCode: '16:9',
                                          fit: BoxFit.contain,
                                          backgroundColor:
                                              const Color(0xFFF3F3F1),
                                        ),
                                        Positioned(
                                          top: 6,
                                          left: 6,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 7, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: Colors.black
                                                  .withValues(alpha: 0.7),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: const Text(
                                              'Turnaround / Model Sheet',
                                              style: TextStyle(
                                                color: Colors.white,
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                        ),
                                        Positioned(
                                          bottom: 6,
                                          right: 6,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 6, vertical: 3),
                                            decoration: BoxDecoration(
                                              color: Colors.black
                                                  .withValues(alpha: 0.72),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: const Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(Icons.zoom_in,
                                                    size: 13,
                                                    color: Colors.white),
                                                SizedBox(width: 3),
                                                Text(
                                                  'Ampliar',
                                                  style: TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 10.5,
                                                    fontWeight: FontWeight.w600,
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
                              ),
                            ],
                            const SizedBox(height: 10),
                            Text(
                              c.appearancePrompt.isNotEmpty
                                  ? 'Estado base: ${c.appearancePrompt}'
                                  : '⚠️ Falta descripción visual base para IA.',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: c.appearancePrompt.isNotEmpty
                                    ? cs.onSurface
                                    : cs.error,
                              ),
                            ),
                            if (c.mutableTraitsHint.trim().isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 6),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFD97706)
                                      .withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: const Color(0xFFD97706)
                                        .withValues(alpha: 0.3),
                                  ),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Icon(
                                      Icons.auto_fix_high_outlined,
                                      size: 14,
                                      color: Color(0xFFB45309),
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        'Adaptable por trama: ${c.mutableTraitsHint.trim()}',
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          color: Color(0xFF92400E),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),

              const SizedBox(height: 24),

              // LOCATIONS & PROPS SIDE BY SIDE
              LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth > 760;
                  final locCard = _buildLocationsSection(proj, cs);
                  final propCard = _buildPropsSection(proj, cs);
                  if (wide) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: locCard),
                        const SizedBox(width: 16),
                        Expanded(child: propCard),
                      ],
                    );
                  }
                  return Column(
                    children: [
                      locCard,
                      const SizedBox(height: 16),
                      propCard,
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLocationsSection(StoryboardProject proj, ColorScheme cs) {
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
            Row(
              children: [
                const Icon(Icons.landscape_outlined, size: 20),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text('Escenarios / Locaciones',
                      style:
                          TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => _editLocationDialog(),
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('Escenario'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (proj.locations.isEmpty)
              Text(
                'Agrega los escenarios recurrentes de tu proyecto para mantener el mismo fondo e iluminación.',
                style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
              )
            else
              ...proj.locations.map(
                (l) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: l.referenceImageUrl != null &&
                          l.referenceImageUrl!.isNotEmpty
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: SizedBox(
                            width: 48,
                            height: 36,
                            child: SceneVisualFrame(
                              imageUrl: l.referenceImageUrl,
                              sceneNumber: 1,
                              aspectCode: '16:9',
                            ),
                          ),
                        )
                      : null,
                  title: Wrap(
                    spacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(l.name,
                          style: const TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 13.5)),
                      if (l.triggerTag.isNotEmpty)
                        Text(
                          l.triggerTag,
                          style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11,
                              color: cs.primary),
                        ),
                    ],
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (l.visualDescription.isNotEmpty)
                        Text(l.visualDescription,
                            style: const TextStyle(fontSize: 12)),
                      if (l.lightingMood.isNotEmpty)
                        Text(
                          'Luz: ${l.lightingMood}',
                          style: TextStyle(
                              fontSize: 11.5, color: cs.onSurfaceVariant),
                        ),
                    ],
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Subir foto de referencia del escenario',
                        onPressed: () => _uploadRefImage(
                          (bytes,
                                  {extension = 'png',
                                  contentType = 'image/png'}) =>
                              widget.controller.setLocationRefImageBytes(
                            l.id,
                            bytes,
                            extension: extension,
                            contentType: contentType,
                          ),
                        ),
                        icon: const Icon(Icons.add_photo_alternate_outlined,
                            size: 18),
                      ),
                      IconButton(
                        onPressed: () => _editLocationDialog(l),
                        icon: const Icon(Icons.edit_outlined, size: 18),
                      ),
                      IconButton(
                        onPressed: () => widget.controller.deleteLocation(l.id),
                        icon: Icon(Icons.delete_outline,
                            size: 18, color: cs.error),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildPropsSection(StoryboardProject proj, ColorScheme cs) {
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
            Row(
              children: [
                const Icon(Icons.inventory_2_outlined, size: 20),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text('Objetos / Props Clave',
                      style:
                          TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => _editPropDialog(),
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('Objeto'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (proj.props.isEmpty)
              Text(
                'Agrega objetos clave (cápsulas, armas, cartas, vehículos) para que la IA mantenga su diseño exacto.',
                style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
              )
            else
              ...proj.props.map(
                (p) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: p.referenceImageUrl != null &&
                          p.referenceImageUrl!.isNotEmpty
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: SizedBox(
                            width: 40,
                            height: 40,
                            child: SceneVisualFrame(
                              imageUrl: p.referenceImageUrl,
                              sceneNumber: 1,
                              aspectCode: '1:1',
                            ),
                          ),
                        )
                      : null,
                  title: Wrap(
                    spacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(p.name,
                          style: const TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 13.5)),
                      if (p.triggerTag.isNotEmpty)
                        Text(
                          p.triggerTag,
                          style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11,
                              color: cs.primary),
                        ),
                    ],
                  ),
                  subtitle: p.visualDescription.isNotEmpty
                      ? Text(p.visualDescription,
                          style: const TextStyle(fontSize: 12))
                      : null,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Subir foto de referencia del objeto',
                        onPressed: () => _uploadRefImage(
                          (bytes,
                                  {extension = 'png',
                                  contentType = 'image/png'}) =>
                              widget.controller.setPropRefImageBytes(
                            p.id,
                            bytes,
                            extension: extension,
                            contentType: contentType,
                          ),
                        ),
                        icon: const Icon(Icons.add_photo_alternate_outlined,
                            size: 18),
                      ),
                      IconButton(
                        onPressed: () => _editPropDialog(p),
                        icon: const Icon(Icons.edit_outlined, size: 18),
                      ),
                      IconButton(
                        onPressed: () => widget.controller.deleteProp(p.id),
                        icon: Icon(Icons.delete_outline,
                            size: 18, color: cs.error),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
