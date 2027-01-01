---
name: roblox-character-designer
description: Design, analyze, and convert 2D turnaround character sheets (front/3-4/back) into high-detail Roblox-style 3D rigs for StoryFrame Studio and Blender, including voxel headgear, two-tone sleeves, chest emblems, multi-part sneakers, and Blockbench/GLB workflows.
---

# Roblox 3D Character Designer (StoryFrame Studio)

Use this skill whenever the user uploads a character sheet, asks to design a 3D character for StoryFrame Studio, or wants Blender's character quality to match a 2D reference.

## 1. Visual Breakdown Checklist (From 2D Sheet → 3D Config)
When analyzing a 2D turnaround image (front, 3/4, back):
1. **Material Finish:** Aim for matte toy vinyl (`roughness: 0.42-0.52`, `coat: 0.04-0.08`) with crisp small bevels (`0.012-0.025`), never glossy mirror plastic.
2. **Head & Headgear:**
   - Extract skin tone (`skin_hex`), expression (`happy`, `determined`, etc.), and headgear type (`aviator_goggles`, `cap`, `beanie`, `crown`, `wizard_hat`, `helmet`, `glasses`, `hair_spiky`, `hair_bob`).
   - If the reference has custom voxel/stepped headgear not yet in `blender_engine/roblox_character.py`, add a dedicated multi-part builder branch in `_attach_head_accessory`.
3. **Torso & Sleeves:**
   - Extract `shirt_hex`, horizontal `chest_band_hex`, `chest_emblem` (`paper_plane`, `star`, `bolt`, `shield`, or `shirt_decal_path`), `sleeve_lower_hex` for two-tone sleeves, and `wrist_watch_hex`.
4. **Legs & Sneakers:**
   - Extract `pants_hex` (with back pockets on rear view) and `shoes_hex` + `shoe_sole_hex` (multi-part sneaker: white rubber sole + white toe cap + colored upper + laces).

## 2. Free Workflows for Even Higher Detail
- **Workflow A (Built-in Procedural Rig):** Configure parameters in the **Personajes 3D** tab and click **Renderizar Vista 3D** to generate a 3-view turnaround PNG + `.glb` + `.blend` + interactive 360° HTML viewer link.
- **Workflow B (Blockbench — Free & Open-Source):** Model custom voxel hats/characters in Blockbench, export `.glb`, and attach it in **Personajes 3D** (`asset_path`).
- **Workflow C (Gemini Sheet → Decal Projection):** Crop custom face/shirt decals as PNG and link via `face_image_path` / `shirt_decal_path`.
