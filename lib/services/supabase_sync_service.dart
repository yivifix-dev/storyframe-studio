import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/storyboard_models.dart';

String _encodeLocalProjectsJson(List<Map<String, dynamic>> rawProjects) {
  return jsonEncode(rawProjects);
}

enum SyncStorageMode { localOnly, cloudSync }

enum SyncStatusState { localOnly, idle, syncing, synced, error }

class SupabaseConfig {
  final String url;
  final String anonKey;
  final SyncStorageMode mode;

  const SupabaseConfig({
    required this.url,
    required this.anonKey,
    required this.mode,
  });

  bool get isConfigured =>
      url.trim().startsWith('https://') && anonKey.trim().length > 20;

  SupabaseConfig copyWith({
    String? url,
    String? anonKey,
    SyncStorageMode? mode,
  }) {
    return SupabaseConfig(
      url: url ?? this.url,
      anonKey: anonKey ?? this.anonKey,
      mode: mode ?? this.mode,
    );
  }
}

class SupabaseSyncService {
  static const _kProjectsKey = 'storyframe_projects_v1';
  static const _kSupabaseUrlKey = 'storyframe_supabase_url';
  static const _kSupabaseAnonKey = 'storyframe_supabase_anon_key';
  static const _kSyncModeKey = 'storyframe_sync_mode';
  static const String mediaBucket = 'storyboard-media';

  // Optional compile-time configuration via --dart-define
  static const String envSupabaseUrl =
      String.fromEnvironment('SUPABASE_URL', defaultValue: '');
  static const String envSupabaseAnonKey =
      String.fromEnvironment('SUPABASE_ANON_KEY', defaultValue: '');

  SharedPreferences? _prefs;
  bool _isSavingLocal = false;
  List<StoryboardProject>? _queuedLocalProjects;

  SupabaseClient? _client;
  SupabaseConfig _config = const SupabaseConfig(
    url: '',
    anonKey: '',
    mode: SyncStorageMode.localOnly,
  );

  SupabaseConfig get config => _config;
  bool get isCloudConnected =>
      _client != null &&
      _config.isConfigured &&
      _config.mode == SyncStorageMode.cloudSync;

  Future<SharedPreferences> _getPrefs() async {
    return _prefs ??= await SharedPreferences.getInstance();
  }

  /// Loads saved Supabase connection settings (or compile-time --dart-define)
  /// and initializes a SupabaseClient if configured.
  Future<SupabaseConfig> loadConfig() async {
    final prefs = await _getPrefs();
    final savedUrl = prefs.getString(_kSupabaseUrlKey) ?? '';
    final savedKey = prefs.getString(_kSupabaseAnonKey) ?? '';
    final savedMode = prefs.getString(_kSyncModeKey);

    final url = savedUrl.isNotEmpty ? savedUrl : envSupabaseUrl;
    final key = savedKey.isNotEmpty ? savedKey : envSupabaseAnonKey;

    final mode = savedMode == 'cloud' ||
            (savedMode == null && url.isNotEmpty && key.isNotEmpty)
        ? SyncStorageMode.cloudSync
        : SyncStorageMode.localOnly;

    _config = SupabaseConfig(url: url, anonKey: key, mode: mode);
    _rebuildClient();
    return _config;
  }

  Future<void> saveConfig(SupabaseConfig next) async {
    _config = next;
    final prefs = await _getPrefs();
    await prefs.setString(_kSupabaseUrlKey, next.url.trim());
    await prefs.setString(_kSupabaseAnonKey, next.anonKey.trim());
    await prefs.setString(
      _kSyncModeKey,
      next.mode == SyncStorageMode.cloudSync ? 'cloud' : 'local',
    );
    _rebuildClient();
  }

  void _rebuildClient() {
    if (_config.isConfigured) {
      _client = SupabaseClient(_config.url.trim(), _config.anonKey.trim());
    } else {
      _client = null;
    }
  }

  // ---------------------------------------------------------------------------
  // LOCAL STORAGE (Offline-First on Web, Android, iOS, Desktop)
  // ---------------------------------------------------------------------------
  Future<List<StoryboardProject>> loadLocalProjects() async {
    final prefs = await _getPrefs();
    final raw = prefs.getString(_kProjectsKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map<String, dynamic>>()
            .map((m) => StoryboardProject.fromMap(m))
            .toList();
      }
    } catch (_) {}
    return [];
  }

  bool _hasLargeEmbeddedMedia(List<StoryboardProject> projects) {
    int embeddedChars = 0;
    void inspect(String? url) {
      if (url != null && url.startsWith('data:')) {
        embeddedChars += url.length;
      }
    }

    for (final p in projects) {
      for (final c in p.characters) {
        inspect(c.referenceImageUrl);
      }
      for (final l in p.locations) {
        inspect(l.referenceImageUrl);
      }
      for (final pr in p.props) {
        inspect(pr.referenceImageUrl);
      }
      for (final ep in p.episodes) {
        for (final s in ep.scenes) {
          inspect(s.imageUrl);
          inspect(s.endFrameImageUrl);
          for (final a in s.audioTracks) {
            inspect(a.audioUrl);
          }
        }
      }
      if (embeddedChars > 65536) return true;
    }
    return embeddedChars > 65536;
  }

  Future<void> saveLocalProjects(List<StoryboardProject> projects) async {
    // Coalesce overlapping disk writes: if a save is already running, queue only
    // the latest snapshot so the UI never piles up redundant JSON serializations.
    if (_isSavingLocal) {
      _queuedLocalProjects = List<StoryboardProject>.from(projects);
      return;
    }
    _isSavingLocal = true;
    List<StoryboardProject>? current = List<StoryboardProject>.from(projects);
    try {
      final prefs = await _getPrefs();
      while (current != null) {
        final maps = current.map((p) => p.toLocalMap()).toList();
        final payload = (!kIsWeb && _hasLargeEmbeddedMedia(current))
            ? await compute(_encodeLocalProjectsJson, maps)
            : jsonEncode(maps);
        await prefs.setString(_kProjectsKey, payload);
        current = _queuedLocalProjects;
        _queuedLocalProjects = null;
      }
    } finally {
      _isSavingLocal = false;
    }
  }

  // ---------------------------------------------------------------------------
  // SUPABASE CLOUD SYNC (PostgreSQL + Storage)
  // ---------------------------------------------------------------------------
  Future<String> testConnection({String? url, String? anonKey}) async {
    final testUrl = (url ?? _config.url).trim();
    final testKey = (anonKey ?? _config.anonKey).trim();
    if (!testUrl.startsWith('https://') || testKey.length < 20) {
      throw Exception('Ingresa una URL (https://...) y Anon Key válidos.');
    }
    final probe = SupabaseClient(testUrl, testKey);
    final res = await probe.from('sb_projects').select('id').limit(1);
    return 'Conexión exitosa con Supabase (${res.length} proyectos detectados).';
  }

  /// Uploads binary media (sketch PNG, photo, or recorded audio) to Supabase
  /// Storage bucket `storyboard-media` if cloud mode is active, otherwise
  /// returns a local base64 `data:` URI so offline work always succeeds.
  Future<String> storeMedia({
    required Uint8List bytes,
    required String relativePath,
    required String contentType,
  }) async {
    if (isCloudConnected && _client != null) {
      try {
        await _client!.storage.from(mediaBucket).uploadBinary(
              relativePath,
              bytes,
              fileOptions: FileOptions(
                contentType: contentType,
                upsert: true,
              ),
            );
        return _client!.storage.from(mediaBucket).getPublicUrl(relativePath);
      } catch (_) {
        // Graceful offline fallback if network/bucket fails
      }
    }
    return 'data:$contentType;base64,${base64Encode(bytes)}';
  }

  /// Pushes a complete project hierarchy cleanly to Supabase (upsert).
  Future<void> pushProjectToCloud(StoryboardProject project) async {
    if (!isCloudConnected || _client == null) return;
    final db = _client!;

    // 1. Project root
    await db.from('sb_projects').upsert(project.toSupabaseRow());

    // 2. Bible: Characters, Locations, Props
    if (project.characters.isNotEmpty) {
      await db
          .from('sb_characters')
          .upsert(project.characters.map((c) => c.toMap()).toList());
    }
    await _pruneMissingIds(
      db,
      'sb_characters',
      'project_id',
      project.id,
      project.characters.map((c) => c.id).toSet(),
    );

    if (project.locations.isNotEmpty) {
      await db
          .from('sb_locations')
          .upsert(project.locations.map((l) => l.toMap()).toList());
    }
    await _pruneMissingIds(
      db,
      'sb_locations',
      'project_id',
      project.id,
      project.locations.map((l) => l.id).toSet(),
    );

    if (project.props.isNotEmpty) {
      await db
          .from('sb_props')
          .upsert(project.props.map((p) => p.toMap()).toList());
    }
    await _pruneMissingIds(
      db,
      'sb_props',
      'project_id',
      project.id,
      project.props.map((p) => p.id).toSet(),
    );

    // 3. Episodes
    if (project.episodes.isNotEmpty) {
      await db
          .from('sb_episodes')
          .upsert(project.episodes.map((e) => e.toSupabaseRow()).toList());
    }
    await _pruneMissingIds(
      db,
      'sb_episodes',
      'project_id',
      project.id,
      project.episodes.map((e) => e.id).toSet(),
    );

    // 4. Scenes
    final allScenes = project.episodes.expand((e) => e.scenes).toList();
    if (allScenes.isNotEmpty) {
      await db
          .from('sb_scenes')
          .upsert(allScenes.map((s) => s.toSupabaseRow()).toList());
    }
    await _pruneMissingIds(
      db,
      'sb_scenes',
      'project_id',
      project.id,
      allScenes.map((s) => s.id).toSet(),
    );

    // 5. Audio Tracks
    final allTracks = allScenes.expand((s) => s.audioTracks).toList();
    if (allTracks.isNotEmpty) {
      await db
          .from('sb_audio_tracks')
          .upsert(allTracks.map((t) => t.toMap()).toList());
    }
    await _pruneMissingIds(
      db,
      'sb_audio_tracks',
      'project_id',
      project.id,
      allTracks.map((t) => t.id).toSet(),
    );
  }

  Future<void> deleteProjectFromCloud(String projectId) async {
    if (!isCloudConnected || _client == null) return;
    await _client!.from('sb_projects').delete().eq('id', projectId);
  }

  Future<void> _pruneMissingIds(
    SupabaseClient db,
    String table,
    String parentColumn,
    String parentId,
    Set<String> keepIds,
  ) async {
    final existing = await db.from(table).select('id').eq(parentColumn, parentId);
    final toDelete = <String>[];
    for (final row in existing) {
      final id = row['id'] as String?;
      if (id != null && !keepIds.contains(id)) {
        toDelete.add(id);
      }
    }
    if (toDelete.isNotEmpty) {
      await db.from(table).delete().inFilter('id', toDelete);
    }
  }

  /// Pulls all projects and their full nested trees from Supabase.
  Future<List<StoryboardProject>> pullAllFromCloud() async {
    if (_client == null || !_config.isConfigured) {
      throw Exception('Configura tu URL y Anon Key de Supabase primero.');
    }
    final db = _client!;

    final projRows =
        await db.from('sb_projects').select().order('created_at', ascending: true);
    if (projRows.isEmpty) return [];

    final charRows =
        await db.from('sb_characters').select().order('sort_order', ascending: true);
    final locRows =
        await db.from('sb_locations').select().order('sort_order', ascending: true);
    final propRows =
        await db.from('sb_props').select().order('sort_order', ascending: true);
    final epRows = await db
        .from('sb_episodes')
        .select()
        .order('episode_number', ascending: true);
    final sceneRows =
        await db.from('sb_scenes').select().order('position', ascending: true);
    final audioRows =
        await db.from('sb_audio_tracks').select().order('created_at', ascending: true);

    final audioByScene = <String, List<SceneAudioTrack>>{};
    for (final r in audioRows) {
      final t = SceneAudioTrack.fromMap(r);
      audioByScene.putIfAbsent(t.sceneId, () => []).add(t);
    }

    final scenesByEpisode = <String, List<StoryScene>>{};
    for (final r in sceneRows) {
      final sid = r['id'] as String;
      final s = StoryScene.fromMap(r, externalTracks: audioByScene[sid] ?? []);
      scenesByEpisode.putIfAbsent(s.episodeId, () => []).add(s);
    }

    final episodesByProject = <String, List<StoryEpisode>>{};
    for (final r in epRows) {
      final eid = r['id'] as String;
      final e =
          StoryEpisode.fromMap(r, externalScenes: scenesByEpisode[eid] ?? []);
      episodesByProject.putIfAbsent(e.projectId, () => []).add(e);
    }

    final charsByProject = <String, List<StoryCharacter>>{};
    for (final r in charRows) {
      final c = StoryCharacter.fromMap(r);
      charsByProject.putIfAbsent(c.projectId, () => []).add(c);
    }

    final locsByProject = <String, List<StoryLocation>>{};
    for (final r in locRows) {
      final l = StoryLocation.fromMap(r);
      locsByProject.putIfAbsent(l.projectId, () => []).add(l);
    }

    final propsByProject = <String, List<StoryProp>>{};
    for (final r in propRows) {
      final p = StoryProp.fromMap(r);
      propsByProject.putIfAbsent(p.projectId, () => []).add(p);
    }

    return projRows.map((r) {
      final pid = r['id'] as String;
      return StoryboardProject.fromMap(
        r,
        externalCharacters: charsByProject[pid] ?? [],
        externalLocations: locsByProject[pid] ?? [],
        externalProps: propsByProject[pid] ?? [],
        externalEpisodes: episodesByProject[pid] ?? [],
      );
    }).toList();
  }

  /// Copyable SQL script for setting up a brand-new Supabase project in 1 step.
  static const String setupSqlSnippet = '''
-- Ejecutar en Supabase -> SQL Editor -> New Query
create extension if not exists "pgcrypto";

create table if not exists public.sb_projects (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  subtitle text not null default '',
  visual_style text not null default '',
  gemini_style_handle text not null default '',
  gemini_style_url text not null default '',
  style_reference_image_url text,
  color_palette text not null default '',
  global_consistency_rules text not null default '',
  director_notes text not null default '',
  narrative_style_guide text not null default '',
  target_episode_duration_sec numeric not null default 120.0,
  default_act_count integer not null default 5,
  catchphrases_json jsonb not null default '[]'::jsonb,
  default_aspect_ratio text not null default '16:9',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.sb_characters (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.sb_projects(id) on delete cascade,
  name text not null,
  role text not null default '',
  trigger_tag text not null default '',
  appearance_prompt text not null default '',
  personality_notes text not null default '',
  mutable_traits_hint text not null default '',
  color_hex text not null default '#2563EB',
  reference_image_url text,
  sort_order integer not null default 0,
  updated_at timestamptz not null default now()
);

create table if not exists public.sb_locations (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.sb_projects(id) on delete cascade,
  name text not null,
  trigger_tag text not null default '',
  visual_description text not null default '',
  lighting_mood text not null default '',
  reference_image_url text,
  sort_order integer not null default 0,
  updated_at timestamptz not null default now()
);

create table if not exists public.sb_props (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.sb_projects(id) on delete cascade,
  name text not null,
  trigger_tag text not null default '',
  visual_description text not null default '',
  reference_image_url text,
  sort_order integer not null default 0,
  updated_at timestamptz not null default now()
);

create table if not exists public.sb_episodes (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.sb_projects(id) on delete cascade,
  episode_number integer not null default 1,
  title text not null,
  synopsis text not null default '',
  episode_idea_notes text not null default '',
  continuity_summary text not null default '',
  acts_json jsonb not null default '[]'::jsonb,
  ai_sessions_json jsonb not null default '[]'::jsonb,
  active_ai_session_id text,
  grid_columns integer not null default 3,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.sb_scenes (
  id uuid primary key default gen_random_uuid(),
  episode_id uuid not null references public.sb_episodes(id) on delete cascade,
  project_id uuid not null references public.sb_projects(id) on delete cascade,
  position integer not null default 0,
  title text not null default '',
  act_id text,
  beat_id text,
  aspect_ratio text not null default '16:9',
  col_span integer not null default 1,
  image_url text,
  end_frame_image_url text,
  target_ai_tool text not null default 'Veo 3 / Flow (I2V)',
  ai_seed text not null default '',
  image_prompt_notes text not null default '',
  video_motion_notes text not null default '',
  context_text text not null default '',
  narrative_script text not null default '',
  dialogue_text text not null default '',
  continuity_note text not null default '',
  temporary_modifiers text not null default '',
  negative_prompt text not null default '',
  custom_ai_prompt text not null default '',
  location_id uuid references public.sb_locations(id) on delete set null,
  shot_type text not null default 'Plano Medio (PM)',
  camera_move text not null default 'Fijo',
  lens text not null default '35mm',
  transition text not null default 'Corte directo',
  duration_sec double precision not null default 5.0,
  status text not null default '1. Guión',
  character_ids jsonb not null default '[]'::jsonb,
  prop_ids jsonb not null default '[]'::jsonb,
  updated_at timestamptz not null default now()
);

create table if not exists public.sb_audio_tracks (
  id uuid primary key default gen_random_uuid(),
  scene_id uuid not null references public.sb_scenes(id) on delete cascade,
  project_id uuid not null references public.sb_projects(id) on delete cascade,
  name text not null,
  track_type text not null default 'voz',
  duration_sec double precision not null default 0,
  storage_path text,
  audio_url text not null default '',
  created_at timestamptz not null default now()
);

insert into storage.buckets (id, name, public)
values ('storyboard-media', 'storyboard-media', true)
on conflict (id) do nothing;

do \$\$
declare tbl text;
begin
  foreach tbl in array array[
    'sb_projects','sb_characters','sb_locations','sb_props',
    'sb_episodes','sb_scenes','sb_audio_tracks'
  ] loop
    execute format('alter table public.%I enable row level security;', tbl);
    execute format('drop policy if exists "personal_full_access_%I" on public.%I;', tbl, tbl);
    execute format('create policy "personal_full_access_%I" on public.%I for all to anon, authenticated using (true) with check (true);', tbl, tbl);
  end loop;
end \$\$;

drop policy if exists "personal_media_all" on storage.objects;
create policy "personal_media_all" on storage.objects
  for all to anon, authenticated
  using (bucket_id = 'storyboard-media')
  with check (bucket_id = 'storyboard-media');
''';
}
