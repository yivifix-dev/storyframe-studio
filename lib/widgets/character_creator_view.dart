import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/storyboard_models.dart';
import '../services/blender_render_service.dart';
import '../state/studio_controller.dart';

class CharacterCreatorView extends StatefulWidget {
  final StudioController controller;

  const CharacterCreatorView({super.key, required this.controller});

  @override
  State<CharacterCreatorView> createState() => _CharacterCreatorViewState();
}

class _CharacterCreatorViewState extends State<CharacterCreatorView> {
  String? _selectedCharId;
  final Map<String, CharacterPreviewResult> _previewsByCharId = {};
  bool _rendering = false;
  String? _statusMsg;

  final _nameCtrl = TextEditingController();
  final _roleCtrl = TextEditingController();
  final _promptCtrl = TextEditingController();
  final _assetPathCtrl = TextEditingController();
  String? _loadedCharId;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _roleCtrl.dispose();
    _promptCtrl.dispose();
    _assetPathCtrl.dispose();
    super.dispose();
  }

  StoryCharacter? _resolveSelected(List<StoryCharacter> chars) {
    if (chars.isEmpty) return null;
    if (_selectedCharId != null) {
      for (final c in chars) {
        if (c.id == _selectedCharId) return c;
      }
    }
    _selectedCharId = chars.first.id;
    return chars.first;
  }

  void _syncControllersIfNeeded(StoryCharacter? char) {
    if (char == null) return;
    if (_loadedCharId == char.id) return;
    _loadedCharId = char.id;
    _nameCtrl.text = char.name;
    _roleCtrl.text = char.role;
    _promptCtrl.text = char.appearancePrompt;
    _assetPathCtrl.text =
        (char.blender3dConfig['asset_path'] as String?) ?? '';
  }

  void _updateConfig(StoryCharacter char, Map<String, dynamic> patch) {
    final nextCfg = Map<String, dynamic>.from(char.blender3dConfig)
      ..addAll(patch);
    widget.controller.updateCharacter(char.copyWith(blender3dConfig: nextCfg));
  }

  void _saveTextFields(StoryCharacter char) {
    final nextCfg = Map<String, dynamic>.from(char.blender3dConfig);
    final ap = _assetPathCtrl.text.trim();
    if (ap.isEmpty) {
      nextCfg.remove('asset_path');
    } else {
      nextCfg['asset_path'] = ap;
    }
    widget.controller.updateCharacter(
      char.copyWith(
        name: _nameCtrl.text.trim().isEmpty ? char.name : _nameCtrl.text.trim(),
        role: _roleCtrl.text.trim(),
        appearancePrompt: _promptCtrl.text.trim(),
        blender3dConfig: nextCfg,
      ),
    );
    setState(() => _statusMsg = 'Diseño de "${char.name}" guardado.');
  }

  Future<void> _pickCustomAsset(StoryCharacter char) async {
    final files = await FilePicker.pickFiles(
      dialogTitle: 'Seleccionar modelo 3D (.glb, .gltf, .blend, .fbx)',
      type: FileType.custom,
      allowedExtensions: const ['glb', 'gltf', 'blend', 'fbx'],
    );
    if (files.isEmpty) return;
    final path = files.first.path;
    if (path == null || path.isEmpty) return;
    _assetPathCtrl.text = path;
    _updateConfig(char, {'asset_path': path});
    setState(() => _statusMsg = 'Modelo personalizado vinculado: $path');
  }

  Future<void> _renderPreview(StoryCharacter char) async {
    _saveTextFields(char);
    final fresh = widget.controller.activeProject.characters.firstWhere(
      (c) => c.id == char.id,
      orElse: () => char,
    );
    setState(() {
      _rendering = true;
      _statusMsg = 'Iniciando Blender para ${fresh.name}...';
    });
    final res = await widget.controller.blenderService.renderCharacterPreview(
      fresh,
      onStatus: (msg) {
        if (mounted) setState(() => _statusMsg = msg);
      },
    );
    if (!mounted) return;
    setState(() {
      _rendering = false;
      if (res.ok) {
        _previewsByCharId[fresh.id] = res;
        _statusMsg = 'Vista previa 3D generada correctamente.';
      } else {
        _statusMsg = res.errorMessage ?? 'Error al generar vista previa 3D.';
      }
    });
  }

  Future<void> _openViewerLink(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _copyLink(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Link del modelo 3D copiado al portapapeles')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final proj = widget.controller.activeProject;
    final chars = proj.characters;
    final selected = _resolveSelected(chars);
    _syncControllersIfNeeded(selected);

    return Row(
      children: [
        // 1. Left character selector list
        SizedBox(
          width: 240,
          child: Material(
            color: cs.surface,
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border(right: BorderSide(color: cs.outlineVariant)),
              ),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 10, 10),
                    child: Row(
                      children: [
                        const Icon(Icons.accessibility_new, size: 18),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'Personajes 3D',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        FilledButton.tonalIcon(
                          key: const ValueKey('btn_new_character_3d'),
                          onPressed: () {
                            final created = widget.controller.addCharacter(
                              name: 'Nuevo Personaje ${chars.length + 1}',
                              role: 'Personaje',
                            );
                            setState(() {
                              _selectedCharId = created.id;
                              _loadedCharId = null;
                            });
                          },
                          icon: const Icon(Icons.add, size: 16),
                          label: const Text('Nuevo'),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: chars.isEmpty
                        ? const Center(
                            child: Padding(
                              padding: EdgeInsets.all(16),
                              child: Text(
                                'No hay personajes todavía. Pulsa "Nuevo" para diseñar uno.',
                                textAlign: TextAlign.center,
                              ),
                            ),
                          )
                        : ListView.builder(
                            itemCount: chars.length,
                            itemBuilder: (context, i) {
                              final c = chars[i];
                              final isSel = selected?.id == c.id;
                              final acc = (c.blender3dConfig['accessory']
                                      as String?) ??
                                  'auto';
                              return ListTile(
                                selected: isSel,
                                leading: CircleAvatar(
                                  radius: 12,
                                  backgroundColor: _parseHex(
                                    (c.blender3dConfig['shirt_hex']
                                            as String?) ??
                                        c.colorHex,
                                  ),
                                ),
                                title: Text(
                                  c.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                subtitle: Text(
                                  '${c.role.isEmpty ? "Personaje" : c.role} · $acc',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11),
                                ),
                                onTap: () => setState(() {
                                  _selectedCharId = c.id;
                                  _loadedCharId = null;
                                }),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),

        // 2. Center designer controls + 3. Right Blender 3D preview & link
        Expanded(
          child: selected == null
              ? const Center(child: Text('Selecciona o crea un personaje.'))
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final wide = constraints.maxWidth >= 900;
                    final designer = _buildDesignerPane(context, selected);
                    final preview = _buildPreviewPane(context, selected);
                    if (wide) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 5, child: designer),
                          VerticalDivider(width: 1, color: cs.outlineVariant),
                          Expanded(flex: 6, child: preview),
                        ],
                      );
                    }
                    return SingleChildScrollView(
                      child: Column(
                        children: [
                          designer,
                          const Divider(height: 1),
                          preview,
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildDesignerPane(BuildContext context, StoryCharacter char) {
    final rb = char.blender3dConfig;
    final skinHex = (rb['skin_hex'] as String?) ?? '#F4C997';
    final shirtHex = (rb['shirt_hex'] as String?) ?? char.colorHex;
    final chestBandHex = (rb['chest_band_hex'] as String?) ?? '';
    final chestEmblem = StoryConstants.robloxChestEmblems.containsKey(
      rb['chest_emblem'],
    )
        ? rb['chest_emblem'] as String
        : 'none';
    final sleeveLowHex = (rb['sleeve_lower_hex'] as String?) ?? '';
    final watchHex = (rb['wrist_watch_hex'] as String?) ?? '';
    final pantsHex = (rb['pants_hex'] as String?) ?? '#1E2022';
    final shoesHex = (rb['shoes_hex'] as String?) ?? '#DC2626';
    final acc = StoryConstants.robloxAccessories.containsKey(rb['accessory'])
        ? rb['accessory'] as String
        : 'none';
    final accHex = (rb['accessory_hex'] as String?) ?? '#6B4226';
    final backAcc = StoryConstants.robloxBackAccessories.containsKey(
      rb['back_accessory'],
    )
        ? rb['back_accessory'] as String
        : 'none';
    final expr = StoryConstants.robloxExpressions.containsKey(rb['expression'])
        ? rb['expression'] as String
        : 'happy';
    final outfitStyle =
        StoryConstants.robloxOutfitStyles.containsKey(rb['outfit_style'])
            ? rb['outfit_style'] as String
            : 'casual';
    final handProp = StoryConstants.robloxHandProps.containsKey(rb['hand_prop'])
        ? rb['hand_prop'] as String
        : 'none';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text(
                'Diseñador 3D de Personaje',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              ),
              OutlinedButton.icon(
                onPressed: () {
                  _updateConfig(char, {
                    'outfit_style': 'casual',
                    'hand_prop': 'none',
                    'skin_hex': '#F4C997',
                    'shirt_hex': '#00B8E6',
                    'chest_band_hex': '#EAB308',
                    'chest_emblem': 'paper_plane',
                    'sleeve_lower_hex': '#1F2937',
                    'wrist_watch_hex': '#D9F93B',
                    'pants_hex': '#1E2022',
                    'shoes_hex': '#DC2626',
                    'shoe_sole_hex': '#F8FAFC',
                    'accessory': 'aviator_goggles',
                    'accessory_hex': '#6B4226',
                    'expression': 'happy',
                  });
                },
                icon: const Icon(Icons.auto_fix_high, size: 16),
                label: const Text('Aviador Pro'),
              ),
              OutlinedButton.icon(
                onPressed: () {
                  _updateConfig(char, {
                    'outfit_style': 'suit_tie',
                    'hand_prop': 'clipboard',
                    'skin_hex': '#F4C997',
                    'shirt_hex': '#283546',
                    'chest_band_hex': '',
                    'chest_emblem': 'none',
                    'sleeve_lower_hex': '',
                    'wrist_watch_hex': '',
                    'pants_hex': '#1E2229',
                    'shoes_hex': '#181A1F',
                    'shoe_sole_hex': '#181A1F',
                    'accessory': 'officer_cap',
                    'accessory_hex': '#233042',
                    'expression': 'determined',
                  });
                },
                icon: const Icon(Icons.badge_outlined, size: 16),
                label: const Text('Inspector Pro'),
              ),
              OutlinedButton.icon(
                onPressed: () {
                  _updateConfig(char, {
                    'outfit_style': 'clerk_shirt',
                    'hand_prop': 'stamp',
                    'skin_hex': '#F4C997',
                    'shirt_hex': '#CBD5E1',
                    'chest_band_hex': '',
                    'chest_emblem': 'none',
                    'sleeve_lower_hex': '',
                    'wrist_watch_hex': '',
                    'pants_hex': '#374151',
                    'shoes_hex': '#1F242B',
                    'shoe_sole_hex': '#1F242B',
                    'accessory': 'hair_parted',
                    'accessory_hex': '#5C3A21',
                    'expression': 'neutral',
                  });
                },
                icon: const Icon(Icons.work_outline, size: 16),
                label: const Text('Oficinista'),
              ),
              FilledButton.icon(
                onPressed: () => _saveTextFields(char),
                icon: const Icon(Icons.save_outlined, size: 16),
                label: const Text('Guardar'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nombre del personaje',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _roleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Rol',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _promptCtrl,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Descripción visual / Prompt canónico',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 16),
          _colorRow(
            'Piel',
            skinHex,
            StoryConstants.robloxSkinPresets,
            (hex) => _updateConfig(char, {'skin_hex': hex}),
          ),
          _colorRow(
            'Camisa',
            shirtHex,
            ['#00B8E6', ...StoryConstants.robloxOutfitPresets],
            (hex) => _updateConfig(char, {'shirt_hex': hex}),
          ),
          _colorRow(
            'Banda en pecho (opcional)',
            chestBandHex.isEmpty ? '#00000000' : chestBandHex,
            ['', '#EAB308', '#FACC15', '#EF4444', '#FFFFFF', '#0F172A'],
            (hex) => _updateConfig(char, {'chest_band_hex': hex}),
            allowEmpty: true,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: chestEmblem,
                  decoration: const InputDecoration(
                    labelText: 'Emblema en el pecho',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: StoryConstants.robloxChestEmblems.entries
                      .map((e) =>
                          DropdownMenuItem(value: e.key, child: Text(e.value)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) _updateConfig(char, {'chest_emblem': v});
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: expr,
                  decoration: const InputDecoration(
                    labelText: 'Expresión facial',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: StoryConstants.robloxExpressions.entries
                      .map((e) =>
                          DropdownMenuItem(value: e.key, child: Text(e.value)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) _updateConfig(char, {'expression': v});
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: outfitStyle,
                  decoration: const InputDecoration(
                    labelText: 'Estilo de ropa',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: StoryConstants.robloxOutfitStyles.entries
                      .map((e) =>
                          DropdownMenuItem(value: e.key, child: Text(e.value)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) _updateConfig(char, {'outfit_style': v});
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: handProp,
                  decoration: const InputDecoration(
                    labelText: 'Objeto en mano',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: StoryConstants.robloxHandProps.entries
                      .map((e) =>
                          DropdownMenuItem(value: e.key, child: Text(e.value)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) _updateConfig(char, {'hand_prop': v});
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _colorRow(
            'Mangas 2 tonos (antebrazo)',
            sleeveLowHex,
            ['', '#1F2937', '#0F172A', '#FFFFFF', '#DC2626', '#EAB308'],
            (hex) => _updateConfig(char, {'sleeve_lower_hex': hex}),
            allowEmpty: true,
          ),
          _colorRow(
            'Reloj en muñeca',
            watchHex,
            ['', '#D9F93B', '#38BDF8', '#F97316', '#FFFFFF'],
            (hex) => _updateConfig(char, {'wrist_watch_hex': hex}),
            allowEmpty: true,
          ),
          _colorRow(
            'Pantalón',
            pantsHex,
            ['#1E2022', '#1D4ED8', '#334155', '#78350F', '#0F172A'],
            (hex) => _updateConfig(char, {'pants_hex': hex}),
          ),
          _colorRow(
            'Tenis / Zapatos (con suela blanca)',
            shoesHex,
            ['#DC2626', '#0F172A', '#2563EB', '#EAB308', '#FFFFFF'],
            (hex) => _updateConfig(char, {'shoes_hex': hex}),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: acc,
                  decoration: const InputDecoration(
                    labelText: 'Accesorio cabeza',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: StoryConstants.robloxAccessories.entries
                      .map((e) =>
                          DropdownMenuItem(value: e.key, child: Text(e.value)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) _updateConfig(char, {'accessory': v});
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: backAcc,
                  decoration: const InputDecoration(
                    labelText: 'Accesorio espalda',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: StoryConstants.robloxBackAccessories.entries
                      .map((e) =>
                          DropdownMenuItem(value: e.key, child: Text(e.value)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) _updateConfig(char, {'back_accessory': v});
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _colorRow(
            'Color del accesorio',
            accHex,
            ['#6B4226', '#18181B', '#FACC15', '#2563EB', '#DC2626', '#E2E8F0'],
            (hex) => _updateConfig(char, {'accessory_hex': hex}),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _assetPathCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Modelo 3D personalizado (.glb / .blend)',
                    hintText: 'Vacío = usa el muñeco Blender de arriba',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () => _pickCustomAsset(char),
                icon: const Icon(Icons.folder_open, size: 16),
                label: const Text('Elegir archivo'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPreviewPane(BuildContext context, StoryCharacter char) {
    final cs = Theme.of(context).colorScheme;
    final preview = _previewsByCharId[char.id];

    return Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.view_in_ar_outlined, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Previsualización Blender 3D — ${char.name}',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              FilledButton.icon(
                key: const ValueKey('btn_render_character_preview'),
                onPressed: _rendering ? null : () => _renderPreview(char),
                icon: _rendering
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.camera_alt_outlined, size: 17),
                label: Text(_rendering ? 'Renderizando...' : 'Renderizar Vista 3D'),
              ),
            ],
          ),
          if (_statusMsg != null) ...[
            const SizedBox(height: 8),
            Text(
              _statusMsg!,
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
            ),
          ],
          const SizedBox(height: 14),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: cs.outlineVariant),
              ),
              clipBehavior: Clip.antiAlias,
              child: preview?.pngBytes != null
                  ? InteractiveViewer(
                      child: Image.memory(
                        preview!.pngBytes!,
                        fit: BoxFit.contain,
                      ),
                    )
                  : Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.person_pin_circle_outlined,
                              size: 56,
                              color: cs.primary.withValues(alpha: 0.7),
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              'Pulsa "Renderizar Vista 3D" para que Blender dibuje la hoja de personaje (Frente, 3/4 y Espalda) y genere el link interactivo 360°.',
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    ),
            ),
          ),
          if (preview != null && preview.ok) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: cs.surfaceContainerLow,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: cs.outlineVariant),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Link del Visor 3D Interactivo (360°) y Archivos:',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
                  ),
                  const SizedBox(height: 6),
                  if (preview.viewerUrl != null)
                    SelectableText(
                      preview.viewerUrl!,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: cs.primary,
                        fontFamily: 'monospace',
                      ),
                    ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (preview.viewerUrl != null)
                        FilledButton.tonalIcon(
                          key: const ValueKey('btn_open_character_3d_link'),
                          onPressed: () => _openViewerLink(preview.viewerUrl!),
                          icon: const Icon(Icons.open_in_browser, size: 16),
                          label: const Text('Abrir Visor 3D (Link)'),
                        ),
                      if (preview.viewerUrl != null)
                        OutlinedButton.icon(
                          onPressed: () => _copyLink(preview.viewerUrl!),
                          icon: const Icon(Icons.copy, size: 15),
                          label: const Text('Copiar Link'),
                        ),
                      if (preview.blendPath != null)
                        OutlinedButton.icon(
                          onPressed: () => widget.controller.blenderService
                              .openFileInBlender(preview.blendPath!),
                          icon: const Icon(Icons.view_in_ar, size: 15),
                          label: const Text('Abrir en Blender'),
                        ),
                      if (preview.blendPath != null || preview.pngPath != null)
                        OutlinedButton.icon(
                          onPressed: () => widget.controller.blenderService
                              .revealPathInExplorer(
                            preview.blendPath ?? preview.pngPath!,
                          ),
                          icon: const Icon(Icons.folder_open, size: 15),
                          label: const Text('Ver .glb / .blend'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _colorRow(
    String label,
    String currentHex,
    List<String> presets,
    ValueChanged<String> onSelect, {
    bool allowEmpty = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          SizedBox(
            width: 175,
            child: Text(label, style: const TextStyle(fontSize: 12.5)),
          ),
          Expanded(
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: presets.map((hex) {
                final selected = hex.toUpperCase() == currentHex.toUpperCase() ||
                    (allowEmpty && hex.isEmpty && currentHex.isEmpty);
                return InkWell(
                  onTap: () => onSelect(hex),
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: hex.isEmpty ? Colors.transparent : _parseHex(hex),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: selected
                            ? Theme.of(context).colorScheme.primary
                            : Colors.grey.shade500,
                        width: selected ? 2.5 : 1,
                      ),
                    ),
                    child: hex.isEmpty
                        ? const Icon(Icons.block, size: 14)
                        : null,
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Color _parseHex(String hex) {
    final cleaned = hex.trim().replaceAll('#', '');
    if (cleaned.length == 6) {
      return Color(int.parse('FF$cleaned', radix: 16));
    }
    return const Color(0xFF2563EB);
  }
}
