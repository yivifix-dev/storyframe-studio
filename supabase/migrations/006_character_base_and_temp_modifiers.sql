-- Migration 006: Character Base State Adaptability & Scene Temporary Plot Modifiers
-- Run in Supabase -> SQL Editor if you already created sb_characters / sb_scenes earlier.

alter table public.sb_characters
  add column if not exists mutable_traits_hint text not null default '';

alter table public.sb_scenes
  add column if not exists temporary_modifiers text not null default '';
