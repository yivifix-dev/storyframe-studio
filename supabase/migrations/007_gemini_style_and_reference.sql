-- Migration 007: Gemini App Custom Style Handle (@style), Style URL, and Visual Style Reference Image
-- Run in Supabase -> SQL Editor if you already created sb_projects in an earlier version.

alter table public.sb_projects
  add column if not exists gemini_style_handle text not null default '',
  add column if not exists gemini_style_url text not null default '',
  add column if not exists style_reference_image_url text;
