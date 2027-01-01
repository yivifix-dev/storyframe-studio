import 'package:flutter/material.dart';
import 'models/storyboard_models.dart';
import 'services/supabase_sync_service.dart';
import 'state/studio_controller.dart';
import 'widgets/agents_control_view.dart';
import 'widgets/blender_config_dialog.dart';
import 'widgets/blender_render_progress_banner.dart';
import 'widgets/character_creator_view.dart';
import 'widgets/gemini_config_dialog.dart';
import 'widgets/gemini_relay_banner.dart';
import 'widgets/procedural_sketch_art.dart';
import 'widgets/project_bible_view.dart';
import 'widgets/script_ai_view.dart';
import 'widgets/script_workspace_view.dart';
import 'widgets/storyboard_board_view.dart';
import 'widgets/storyboard_sheet_view.dart';
import 'widgets/supabase_sync_dialog.dart';
import 'widgets/timeline_animatic_view.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const StoryFrameApp());
}

class StoryFrameApp extends StatefulWidget {
  const StoryFrameApp({super.key});

  @override
  State<StoryFrameApp> createState() => _StoryFrameAppState();
}

class _StoryFrameAppState extends State<StoryFrameApp>
    with WidgetsBindingObserver {
  final StudioController _controller = StudioController();
  ThemeMode _themeMode = ThemeMode.light;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller.initialize();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _controller.flushAllBeforeExit();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF1E3A5F);
    return MaterialApp(
      title: 'StoryFrame Studio — Storyboard, Guión & IA',
      debugShowCheckedModeBanner: false,
      themeMode: _themeMode,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: seed,
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: const Color(0xFFF4F4F1),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF60A5FA),
          brightness: Brightness.dark,
        ),
      ),
      home: StudioShell(
        controller: _controller,
        themeMode: _themeMode,
        onToggleTheme: () => setState(() {
          _themeMode =
              _themeMode == ThemeMode.light ? ThemeMode.dark : ThemeMode.light;
        }),
      ),
    );
  }
}

class StudioShell extends StatelessWidget {
  final StudioController controller;
  final ThemeMode themeMode;
  final VoidCallback onToggleTheme;

  const StudioShell({
    super.key,
    required this.controller,
    required this.themeMode,
    required this.onToggleTheme,
  });

  Future<void> _showNewProjectDialog(BuildContext context) async {
    final ctrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nuevo Proyecto de Storyboard'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Nombre del proyecto / serie / película',
            hintText: 'Ej. Crónicas de Marte',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              controller.createNewProject(ctrl.text);
              Navigator.of(ctx).pop();
            },
            child: const Text('Crear Proyecto'),
          ),
        ],
      ),
    );
  }

  Future<void> _showNewEpisodeDialog(BuildContext context) async {
    final titleCtrl = TextEditingController();
    final synCtrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nuevo Episodio'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Título del episodio',
                  hintText: 'Ej. El Escape Subterráneo',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: synCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Sinopsis del episodio (opcional)',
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
              controller.addEpisode(titleCtrl.text, synopsis: synCtrl.text);
              Navigator.of(ctx).pop();
            },
            child: const Text('Crear Episodio'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        if (controller.isLoading) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final cs = Theme.of(context).colorScheme;
        final proj = controller.activeProject;
        final ep = controller.activeEpisode;
        final screenW = MediaQuery.of(context).size.width;
        final showPermanentLeft = screenW >= 1024;
        final showRightRail = screenW >= 1340 &&
            controller.activeTab == StudioTab.board &&
            controller.showRightBibleRail;

        return Scaffold(
          drawer: showPermanentLeft
              ? null
              : Drawer(
                  child: SafeArea(child: _buildLeftSidebar(context, proj, ep)),
                ),
          appBar: AppBar(
            elevation: 0,
            scrolledUnderElevation: 1,
            titleSpacing: showPermanentLeft ? 8 : 4,
            title: Row(
              children: [
                if (showPermanentLeft) ...[
                  IconButton(
                    key: const Key('btn_toggle_left_sidebar'),
                    tooltip: controller.showLeftSidebar
                        ? 'Minimizar panel de proyecto hacia la izquierda'
                        : 'Expandir panel de proyecto',
                    onPressed: controller.toggleLeftSidebar,
                    icon: Icon(
                      controller.showLeftSidebar
                          ? Icons.menu_open
                          : Icons.menu,
                    ),
                  ),
                  const SizedBox(width: 4),
                ],
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: cs.primary,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(Icons.view_quilt_outlined,
                      color: cs.onPrimary, size: 19),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        proj.title,
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w800),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        'StoryFrame · Ep. ${ep.episodeNumber}: ${ep.title}',
                        style: TextStyle(
                            fontSize: 11.5, color: cs.onSurfaceVariant),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            actions: [
              // Blender 3D Roblox Engine Quick Config Button
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: OutlinedButton.icon(
                  key: const Key('btn_topbar_blender_3d'),
                  onPressed: () => showDialog(
                    context: context,
                    builder: (_) => BlenderConfigDialog(controller: controller),
                  ),
                  icon: Icon(
                    Icons.view_in_ar_rounded,
                    size: 16,
                    color: controller.blenderConfig.isReady
                        ? const Color(0xFF059669)
                        : const Color(0xFFEA580C),
                  ),
                  label: Text(
                    screenW >= 1080
                        ? (controller.blenderConfig.isReady
                            ? 'Blender OK'
                            : 'Blender 3D')
                        : '3D',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ),
              const SizedBox(width: 6),

              // Gemini API Quick Config Button
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: OutlinedButton.icon(
                  key: const Key('btn_topbar_gemini_api'),
                  onPressed: () => showDialog(
                    context: context,
                    builder: (_) => GeminiConfigDialog(controller: controller),
                  ),
                  icon: Icon(
                    Icons.auto_awesome,
                    size: 15,
                    color: controller.geminiConfig.hasApiKey
                        ? const Color(0xFF059669)
                        : cs.primary,
                  ),
                  label: Text(
                    screenW >= 1080
                        ? (controller.geminiConfig.hasApiKey
                            ? 'Gemini OK'
                            : 'Gemini API')
                        : 'Gemini',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ),
              const SizedBox(width: 6),

              // Supabase Cloud / Local Sync Status Button
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: OutlinedButton.icon(
                  onPressed: () => showDialog(
                    context: context,
                    builder: (_) => SupabaseSyncDialog(controller: controller),
                  ),
                  icon: Icon(
                    controller.syncState == SyncStatusState.synced
                        ? Icons.cloud_done_outlined
                        : (controller.syncState == SyncStatusState.syncing
                            ? Icons.sync
                            : (controller.syncState == SyncStatusState.error
                                ? Icons.cloud_off_outlined
                                : Icons.smartphone_outlined)),
                    size: 16,
                    color: controller.syncState == SyncStatusState.synced
                        ? const Color(0xFF059669)
                        : (controller.syncState == SyncStatusState.error
                            ? cs.error
                            : cs.primary),
                  ),
                  label: Text(
                    screenW >= 960
                        ? (controller.syncState == SyncStatusState.synced
                            ? 'Supabase'
                            : 'Local / Nube')
                        : 'Sync',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ),
              const SizedBox(width: 6),

              // Play Animatic Quick Action
              if (screenW >= 640)
                FilledButton.tonalIcon(
                  onPressed: controller.visibleScenes.isEmpty
                      ? null
                      : () => showDialog(
                            context: context,
                            builder: (_) => AnimaticPlayerDialog(
                              controller: controller,
                              scenes: controller.visibleScenes,
                            ),
                          ),
                  icon: const Icon(Icons.play_arrow_rounded, size: 18),
                  label: Text(
                    formatDurationShort(ep.totalDurationSec),
                    style: const TextStyle(
                        fontFamily: 'monospace', fontSize: 12.5),
                  ),
                ),
              const SizedBox(width: 6),

              // Add Scene Primary CTA
              FilledButton.icon(
                onPressed: () => controller.addScene(),
                icon: const Icon(Icons.add, size: 18),
                label: Text(screenW >= 640 ? 'Nueva Escena' : 'Escena'),
              ),
              const SizedBox(width: 4),

              IconButton(
                tooltip: 'Cambiar tema claro/oscuro',
                onPressed: onToggleTheme,
                icon: Icon(
                  themeMode == ThemeMode.light
                      ? Icons.dark_mode_outlined
                      : Icons.light_mode_outlined,
                ),
              ),
              if (screenW >= 1340 && controller.activeTab == StudioTab.board)
                IconButton(
                  tooltip: 'Mostrar/ocultar panel de Biblia rápida',
                  onPressed: controller.toggleRightBibleRail,
                  icon: Icon(
                    controller.showRightBibleRail
                        ? Icons.view_sidebar
                        : Icons.view_sidebar_outlined,
                  ),
                ),
              const SizedBox(width: 6),
            ],
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(46),
              child: Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(color: cs.outlineVariant),
                    bottom: BorderSide(color: cs.outlineVariant),
                  ),
                ),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SegmentedButton<StudioTab>(
                    showSelectedIcon: false,
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                    ),
                    segments: const [
                      ButtonSegment(
                        value: StudioTab.board,
                        icon: Icon(Icons.grid_view_outlined, size: 15),
                        label: Text('Tablero Storyboard'),
                      ),
                      ButtonSegment(
                        value: StudioTab.sheet,
                        icon: Icon(Icons.view_module_outlined, size: 15),
                        label: Text('Lámina (Hoja)'),
                      ),
                      ButtonSegment(
                        value: StudioTab.script,
                        icon: Icon(Icons.auto_stories_outlined, size: 15),
                        label: Text('Guión (5 Actos)'),
                      ),
                      ButtonSegment(
                        value: StudioTab.agents,
                        icon: Icon(Icons.hub_outlined, size: 15),
                        label: Text('Agentes IA'),
                      ),
                      ButtonSegment(
                        value: StudioTab.scriptAi,
                        icon: Icon(Icons.auto_awesome_outlined, size: 15),
                        label: Text('Prompts IA'),
                      ),
                      ButtonSegment(
                        value: StudioTab.bible,
                        icon: Icon(Icons.menu_book_outlined, size: 15),
                        label: Text('Biblia del Proyecto'),
                      ),
                      ButtonSegment(
                        value: StudioTab.characters,
                        icon: Icon(Icons.accessibility_new_outlined, size: 15),
                        label: Text('Personajes 3D'),
                      ),
                      ButtonSegment(
                        value: StudioTab.timeline,
                        icon: Icon(Icons.timeline_outlined, size: 15),
                        label: Text('Línea de Tiempo'),
                      ),
                    ],
                    selected: {controller.activeTab},
                    onSelectionChanged: (s) => controller.setTab(s.first),
                  ),
                ),
              ),
            ),
          ),
          body: Row(
            children: [
              if (showPermanentLeft)
                AnimatedSize(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.centerLeft,
                  child: controller.showLeftSidebar
                      ? SizedBox(
                          key: const ValueKey('left_sidebar_expanded'),
                          width: 268,
                          child: Material(
                            color: cs.surface,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                border: Border(
                                    right: BorderSide(color: cs.outlineVariant)),
                              ),
                              child: _buildLeftSidebar(context, proj, ep,
                                  canCollapse: true),
                            ),
                          ),
                        )
                      : SizedBox(
                          key: const ValueKey('left_sidebar_collapsed'),
                          width: 48,
                          child: Material(
                            color: cs.surface,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                border: Border(
                                    right: BorderSide(color: cs.outlineVariant)),
                              ),
                              child: _buildCollapsedLeftRail(context, proj, ep),
                            ),
                          ),
                        ),
                ),
              Expanded(
                child: Column(
                  children: [
                    GeminiRelayStatusBar(controller: controller),
                    BlenderRenderProgressBanner(controller: controller),
                    Expanded(child: _buildActiveView()),
                  ],
                ),
              ),
              if (showRightRail)
                SizedBox(
                  width: 280,
                  child: Material(
                    color: cs.surface,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        border:
                            Border(left: BorderSide(color: cs.outlineVariant)),
                      ),
                      child: _buildRightReferenceRail(context, proj),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildActiveView() {
    switch (controller.activeTab) {
      case StudioTab.board:
        return StoryboardBoardView(controller: controller);
      case StudioTab.sheet:
        return StoryboardSheetView(controller: controller);
      case StudioTab.script:
        return ScriptWorkspaceView(controller: controller);
      case StudioTab.agents:
        return AgentsControlView(controller: controller);
      case StudioTab.scriptAi:
        return ScriptAiView(controller: controller);
      case StudioTab.bible:
        return ProjectBibleView(controller: controller);
      case StudioTab.characters:
        return CharacterCreatorView(controller: controller);
      case StudioTab.timeline:
        return TimelineAnimaticView(controller: controller);
    }
  }

  Widget _buildCollapsedLeftRail(
    BuildContext context,
    StoryboardProject proj,
    StoryEpisode activeEp,
  ) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      children: [
        const SizedBox(height: 6),
        IconButton(
          key: const Key('btn_expand_left_sidebar'),
          tooltip: 'Expandir árbol de proyecto y episodios',
          onPressed: controller.toggleLeftSidebar,
          icon: const Icon(Icons.keyboard_double_arrow_right, size: 20),
        ),
        const Divider(height: 8),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(vertical: 6),
            itemCount: proj.episodes.length,
            itemBuilder: (context, idx) {
              final e = proj.episodes[idx];
              final selected = e.id == activeEp.id;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Tooltip(
                  message:
                      'Ep. ${e.episodeNumber}: ${e.title} (${e.scenes.length} esc.)',
                  child: Center(
                    child: InkWell(
                      onTap: () => controller.selectEpisode(e.id),
                      borderRadius: BorderRadius.circular(16),
                      child: CircleAvatar(
                        radius: 15,
                        backgroundColor:
                            selected ? cs.primary : cs.surfaceContainerHighest,
                        foregroundColor:
                            selected ? cs.onPrimary : cs.onSurfaceVariant,
                        child: Text(
                          '${e.episodeNumber}',
                          style: const TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        IconButton(
          tooltip: 'Nuevo episodio',
          onPressed: () => _showNewEpisodeDialog(context),
          icon: const Icon(Icons.add_circle_outline, size: 20),
        ),
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _buildLeftSidebar(
    BuildContext context,
    StoryboardProject proj,
    StoryEpisode activeEp, {
    bool canCollapse = false,
  }) {
    final cs = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // PROJECTS SELECTOR HEADER
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 6, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'PROYECTO',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                    ),
                    onPressed: () => _showNewProjectDialog(context),
                    icon: const Icon(Icons.add, size: 15),
                    label: const Text('Nuevo', style: TextStyle(fontSize: 12)),
                  ),
                  if (canCollapse)
                    IconButton(
                      key: const Key('btn_collapse_left_sidebar'),
                      tooltip: 'Minimizar panel hacia la izquierda',
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints(minWidth: 28, minHeight: 28),
                      onPressed: controller.toggleLeftSidebar,
                      icon: const Icon(Icons.keyboard_double_arrow_left,
                          size: 18),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              DropdownButtonFormField<String>(
                initialValue: proj.id,
                isExpanded: true,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  isDense: true,
                  contentPadding:
                      EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                ),
                items: controller.projects
                    .map((p) => DropdownMenuItem(
                          value: p.id,
                          child: Text(
                            p.title,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontWeight: FontWeight.w600, fontSize: 13),
                          ),
                        ))
                    .toList(),
                onChanged: (id) {
                  if (id != null) controller.selectProject(id);
                },
              ),
            ],
          ),
        ),
        const Divider(height: 1),

        // EPISODES LIST
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'EPISODIOS (${proj.episodes.length})',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: () => _showNewEpisodeDialog(context),
                icon: const Icon(Icons.add, size: 14),
                label: const Text('Ep.', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            itemCount: proj.episodes.length,
            itemBuilder: (context, idx) {
              final e = proj.episodes[idx];
              final selected = e.id == activeEp.id;
              return Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Material(
                  color: selected ? cs.primaryContainer : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    dense: true,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                    onTap: () => controller.selectEpisode(e.id),
                    leading: CircleAvatar(
                      radius: 13,
                      backgroundColor:
                          selected ? cs.primary : cs.surfaceContainerHighest,
                      foregroundColor:
                          selected ? cs.onPrimary : cs.onSurfaceVariant,
                      child: Text(
                        '${e.episodeNumber}',
                        style: const TextStyle(
                            fontSize: 11.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                    title: Text(
                      e.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                    subtitle: Text(
                      '${e.scenes.length} esc. · ${formatDurationShort(e.totalDurationSec)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    trailing: proj.episodes.length > 1
                        ? IconButton(
                            tooltip: 'Eliminar episodio',
                            icon: Icon(Icons.delete_outline,
                                size: 16, color: cs.onSurfaceVariant),
                            onPressed: () => controller.deleteEpisode(e.id),
                          )
                        : null,
                  ),
                ),
              );
            },
          ),
        ),

        const Divider(height: 1),

        // QUICK CHARACTER FILTER
        Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'FILTRAR PERSONAJE',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                  if (controller.filterCharacterId != null)
                    InkWell(
                      onTap: () => controller.setFilterCharacter(null),
                      child: Text(
                        'Limpiar',
                        style: TextStyle(fontSize: 11.5, color: cs.primary),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: proj.characters.map((c) {
                  final active = controller.filterCharacterId == c.id;
                  return FilterChip(
                    visualDensity: VisualDensity.compact,
                    avatar: CircleAvatar(
                      backgroundColor: parseHexColor(c.colorHex),
                      radius: 6,
                    ),
                    label: Text(c.name, style: const TextStyle(fontSize: 12)),
                    selected: active,
                    onSelected: (_) => controller.setFilterCharacter(c.id),
                  );
                }).toList(),
              ),
            ],
          ),
        ),

        // PROJECT TOTALS FOOTER
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest.withValues(alpha: 0.35),
            border: Border(top: BorderSide(color: cs.outlineVariant)),
          ),
          child: Column(
            children: [
              _statRow('Escenas proyecto', '${proj.totalScenes}'),
              const SizedBox(height: 4),
              _statRow('Duración total',
                  formatDurationShort(proj.totalDurationSec)),
              const SizedBox(height: 4),
              _statRow('Biblia (P / E / O)',
                  '${proj.characters.length} / ${proj.locations.length} / ${proj.props.length}'),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildRightReferenceRail(
    BuildContext context,
    StoryboardProject proj,
  ) {
    final cs = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'BIBLIA RÁPIDA',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.7,
                  color: cs.onSurfaceVariant,
                ),
              ),
            ),
            TextButton(
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 6),
              ),
              onPressed: () => controller.setTab(StudioTab.bible),
              child: const Text('Editar', style: TextStyle(fontSize: 12)),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (proj.visualStyle.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: cs.primaryContainer.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Estilo Global IA',
                    style:
                        TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                const SizedBox(height: 3),
                Text(proj.visualStyle, style: const TextStyle(fontSize: 11.5)),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],

        Text(
          'Personajes (${proj.characters.length})',
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
        ),
        const SizedBox(height: 6),
        ...proj.characters.map((c) => Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: cs.outlineVariant),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CircleAvatar(
                        radius: 13,
                        backgroundColor: parseHexColor(c.colorHex),
                        foregroundColor: Colors.white,
                        child: Text(
                          c.name.isNotEmpty ? c.name[0].toUpperCase() : '?',
                          style: const TextStyle(
                              fontSize: 11, fontWeight: FontWeight.w700),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(c.name,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12.5)),
                            if (c.role.isNotEmpty)
                              Text(c.role,
                                  style: TextStyle(
                                      fontSize: 11,
                                      color: cs.onSurfaceVariant)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (c.referenceImageUrl != null &&
                      c.referenceImageUrl!.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    InkWell(
                      onTap: () => showReferenceLightbox(
                        context,
                        title: 'Turnaround / Hoja de Personaje — ${c.name}',
                        subtitle: c.role,
                        imageUrl: c.referenceImageUrl!,
                      ),
                      borderRadius: BorderRadius.circular(8),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: AspectRatio(
                          aspectRatio: 16 / 9,
                          child: SceneVisualFrame(
                            imageUrl: c.referenceImageUrl,
                            sceneNumber: 1,
                            aspectCode: '16:9',
                            fit: BoxFit.contain,
                            backgroundColor: const Color(0xFFF3F3F1),
                          ),
                        ),
                      ),
                    ),
                  ],
                  if (c.appearancePrompt.isNotEmpty) ...[
                    const SizedBox(height: 5),
                    Text(
                      c.appearancePrompt,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11),
                    ),
                  ],
                ],
              ),
            )),
        const SizedBox(height: 10),
        Text(
          'Escenarios (${proj.locations.length})',
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
        ),
        const SizedBox(height: 6),
        ...proj.locations.map((l) => Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: cs.outlineVariant),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('📍 ${l.name}',
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 12)),
                  if (l.lightingMood.isNotEmpty)
                    Text(l.lightingMood,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 11, color: cs.onSurfaceVariant)),
                ],
              ),
            )),
        const SizedBox(height: 10),
        Text(
          'Objetos / Props (${proj.props.length})',
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: proj.props
              .map((p) => Chip(
                    visualDensity: VisualDensity.compact,
                    label: Text(p.name, style: const TextStyle(fontSize: 11.5)),
                  ))
              .toList(),
        ),
      ],
    );
  }

  Widget _statRow(String label, String value) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11.5),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          value,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            fontFamily: 'monospace',
          ),
        ),
      ],
    );
  }
}
