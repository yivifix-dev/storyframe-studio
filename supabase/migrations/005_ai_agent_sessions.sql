-- Migration 005: Persistent AI Agent Sessions (Ideas, Critic evaluations, Logs, Tokens & Seed Prompt)
-- Run in Supabase -> SQL Editor if you already created sb_episodes in an earlier version.

alter table public.sb_episodes
  add column if not exists ai_sessions_json jsonb not null default '[]'::jsonb,
  add column if not exists active_ai_session_id text;
