-- ============================================================================
-- StoryFrame Studio — Incremental Migration 004
-- Adds Verbal Identity (Catchphrases, Narrative Formulas & Recurring Gags)
-- to sb_projects as JSONB. Safe to run on existing Supabase projects.
-- ============================================================================

alter table public.sb_projects
  add column if not exists catchphrases_json jsonb not null default '[]'::jsonb;
