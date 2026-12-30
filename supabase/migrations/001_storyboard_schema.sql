-- =============================================================================
-- StoryFrame Studio — Esquema Completo de Supabase (Storyboard + Guión + IA)
-- App personal sin registro obligatorio (con RLS preparada para escalar a Auth)
-- =============================================================================

create extension if not exists "pgcrypto";

-- -----------------------------------------------------------------------------
-- 1. PROYECTOS (Nivel raíz: estilo visual global y reglas anti-alucinación)
-- -----------------------------------------------------------------------------
create table if not exists public.sb_projects (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  subtitle text not null default '',
  visual_style text not null default '',
  color_palette text not null default '',
  global_consistency_rules text not null default '',
  director_notes text not null default '',
  default_aspect_ratio text not null default '16:9',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- -----------------------------------------------------------------------------
-- 2. BIBLIA DEL PROYECTO: PERSONAJES, ESCENARIOS Y OBJETOS
--    Compartidos entre todos los episodios para mantener continuidad en IA
-- -----------------------------------------------------------------------------
create table if not exists public.sb_characters (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.sb_projects(id) on delete cascade,
  name text not null,
  role text not null default '',
  trigger_tag text not null default '',
  appearance_prompt text not null default '',
  personality_notes text not null default '',
  color_hex text not null default '#2563EB',
  reference_image_url text,
  sort_order integer not null default 0,
  updated_at timestamptz not null default now()
);

create index if not exists idx_sb_characters_project on public.sb_characters(project_id, sort_order);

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

create index if not exists idx_sb_locations_project on public.sb_locations(project_id, sort_order);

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

create index if not exists idx_sb_props_project on public.sb_props(project_id, sort_order);

-- -----------------------------------------------------------------------------
-- 3. EPISODIOS (Cada proyecto puede tener múltiples episodios con su Storyboard)
-- -----------------------------------------------------------------------------
create table if not exists public.sb_episodes (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.sb_projects(id) on delete cascade,
  episode_number integer not null default 1,
  title text not null,
  synopsis text not null default '',
  grid_columns integer not null default 3,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_sb_episodes_project on public.sb_episodes(project_id, episode_number);

-- -----------------------------------------------------------------------------
-- 4. ESCENAS / VIÑETAS DEL STORYBOARD
-- -----------------------------------------------------------------------------
create table if not exists public.sb_scenes (
  id uuid primary key default gen_random_uuid(),
  episode_id uuid not null references public.sb_episodes(id) on delete cascade,
  project_id uuid not null references public.sb_projects(id) on delete cascade,
  position integer not null default 0,
  title text not null default '',
  aspect_ratio text not null default '16:9',
  col_span integer not null default 1,
  image_url text,
  end_frame_image_url text,
  target_ai_tool text not null default 'Veo / Kling (I2V)',
  ai_seed text not null default '',
  image_prompt_notes text not null default '',
  video_motion_notes text not null default '',
  context_text text not null default '',
  narrative_script text not null default '',
  dialogue_text text not null default '',
  continuity_note text not null default '',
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

create index if not exists idx_sb_scenes_episode on public.sb_scenes(episode_id, position);
create index if not exists idx_sb_scenes_project on public.sb_scenes(project_id);

-- -----------------------------------------------------------------------------
-- 5. PISTAS DE AUDIO Y GRABACIONES DE VOZ POR ESCENA
-- -----------------------------------------------------------------------------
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

create index if not exists idx_sb_audio_scene on public.sb_audio_tracks(scene_id);

-- -----------------------------------------------------------------------------
-- 6. TRIGGER AUTOMÁTICO DE updated_at
-- -----------------------------------------------------------------------------
create or replace function public.sb_touch_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

do $$
declare
  tbl text;
begin
  foreach tbl in array array[
    'sb_projects', 'sb_characters', 'sb_locations', 'sb_props', 'sb_episodes', 'sb_scenes'
  ]
  loop
    execute format('drop trigger if exists trg_%I_updated_at on public.%I;', tbl, tbl);
    execute format(
      'create trigger trg_%I_updated_at before update on public.%I for each row execute function public.sb_touch_updated_at();',
      tbl, tbl
    );
  end loop;
end $$;

-- -----------------------------------------------------------------------------
-- 7. BUCKET DE STORAGE PARA BOCETOS, IMÁGENES DE REFERENCIA Y AUDIO/VOZ
-- -----------------------------------------------------------------------------
insert into storage.buckets (id, name, public)
values ('storyboard-media', 'storyboard-media', true)
on conflict (id) do nothing;

-- -----------------------------------------------------------------------------
-- 8. POLÍTICAS RLS (Modo App Personal sin Login)
--    NOTA: Si en el futuro activas Supabase Auth, reemplaza "using (true)"
--    por "using (auth.uid() = owner_id)".
-- -----------------------------------------------------------------------------
do $$
declare
  tbl text;
begin
  foreach tbl in array array[
    'sb_projects', 'sb_characters', 'sb_locations', 'sb_props',
    'sb_episodes', 'sb_scenes', 'sb_audio_tracks'
  ]
  loop
    execute format('alter table public.%I enable row level security;', tbl);
    execute format('drop policy if exists "personal_full_access_%I" on public.%I;', tbl, tbl);
    execute format(
      'create policy "personal_full_access_%I" on public.%I for all to anon, authenticated using (true) with check (true);',
      tbl, tbl
    );
  end loop;
end $$;

-- Políticas de Storage para el bucket storyboard-media
drop policy if exists "personal_media_select" on storage.objects;
create policy "personal_media_select"
  on storage.objects for select
  to anon, authenticated
  using (bucket_id = 'storyboard-media');

drop policy if exists "personal_media_insert" on storage.objects;
create policy "personal_media_insert"
  on storage.objects for insert
  to anon, authenticated
  with check (bucket_id = 'storyboard-media');

drop policy if exists "personal_media_update" on storage.objects;
create policy "personal_media_update"
  on storage.objects for update
  to anon, authenticated
  using (bucket_id = 'storyboard-media')
  with check (bucket_id = 'storyboard-media');

drop policy if exists "personal_media_delete" on storage.objects;
create policy "personal_media_delete"
  on storage.objects for delete
  to anon, authenticated
  using (bucket_id = 'storyboard-media');
