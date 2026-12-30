-- ============================================================================
-- StoryFrame Studio — Incremental Migration 003
-- Adds 5-Act Episodic Script Structure, Beats (Escaleta & Literary Script),
-- Rolling Episode Continuity Memory, and Act/Beat linking on Storyboard Scenes.
-- Safe to run on existing Supabase projects (uses IF NOT EXISTS).
-- ============================================================================

alter table public.sb_projects
  add column if not exists narrative_style_guide text not null default '',
  add column if not exists target_episode_duration_sec numeric not null default 120.0,
  add column if not exists default_act_count integer not null default 5;

alter table public.sb_episodes
  add column if not exists episode_idea_notes text not null default '',
  add column if not exists continuity_summary text not null default '',
  add column if not exists acts_json jsonb not null default '[]'::jsonb;

alter table public.sb_scenes
  add column if not exists act_id text,
  add column if not exists beat_id text;
