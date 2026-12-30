-- =============================================================================
-- Migración 002: Flujo AI-First (Keyframes Inicial/Final, Herramienta IA,
-- Trigger Tags de Biblia y Notas separadas para Imagen vs Video)
-- =============================================================================

alter table public.sb_characters
  add column if not exists trigger_tag text not null default '';

alter table public.sb_locations
  add column if not exists trigger_tag text not null default '';

alter table public.sb_props
  add column if not exists trigger_tag text not null default '';

alter table public.sb_scenes
  add column if not exists end_frame_image_url text,
  add column if not exists target_ai_tool text not null default 'Veo / Kling (I2V)',
  add column if not exists ai_seed text not null default '',
  add column if not exists image_prompt_notes text not null default '',
  add column if not exists video_motion_notes text not null default '';
