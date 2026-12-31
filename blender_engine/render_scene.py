"""
StoryFrame Studio — Headless Blender 3D Render Engine (Roblox Style)
Compatible with Blender 4.0 - 5.x (Windows, macOS, Linux).

Usage:
  blender --background --python render_scene.py -- \
    --job path/to/job.json \
    --mode preview|video|episode|blend_only \
    --output path/to/output.png|.mp4|.blend \
    --engine auto|eevee|cycles \
    --quality fast|medium|high
"""

import argparse
import json
import math
import os
import re
import subprocess
import sys
import tempfile

import bpy
from mathutils import Vector

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

from roblox_character import build_roblox_character, animate_roblox_character
from roblox_environments import build_environment


# ---------------------------------------------------------------------------
# Argument Parsing (handles Blender's `--` separator)
# ---------------------------------------------------------------------------

def parse_args():
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1:]
    else:
        argv = []

    p = argparse.ArgumentParser(description="StoryFrame Studio Blender 3D Engine")
    p.add_argument("--job", required=True, help="Path to scene or episode job JSON")
    p.add_argument(
        "--mode",
        default="preview",
        choices=["preview", "video", "episode", "blend_only"],
        help="Render mode",
    )
    p.add_argument("--output", required=True, help="Output file path (.png, .mp4, or .blend)")
    p.add_argument("--engine", default="auto", choices=["auto", "eevee", "cycles"])
    p.add_argument("--quality", default="fast", choices=["fast", "medium", "high"])
    p.add_argument("--fps", type=int, default=24)
    p.add_argument("--save-blend", default="", help="Optional path to also save .blend file")
    return p.parse_args(argv)


# ---------------------------------------------------------------------------
# Scene Reset & Render Settings (Blender 4.0 - 5.x safe)
# ---------------------------------------------------------------------------

def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def _available_engines():
    return set(bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items.keys())


def resolve_render_engine(requested="auto"):
    avail = _available_engines()
    eevee_id = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in avail else "BLENDER_EEVEE"

    if requested == "cycles":
        return "CYCLES"
    if requested == "eevee":
        return eevee_id

    # Auto mode: use EEVEE on Windows/macOS (fast GPU viewport), or if DISPLAY is available on Linux.
    # In headless Linux servers without DISPLAY, Cycles CPU is guaranteed to work without OpenGL crash.
    if sys.platform.startswith("linux") and not os.environ.get("DISPLAY"):
        return "CYCLES"
    return eevee_id


def resolve_resolution(aspect_ratio, quality="fast", mode="preview"):
    aspect_map = {
        "9:16": (1080, 1920),
        "16:9": (1920, 1080),
        "1:1": (1080, 1080),
        "4:3": (1440, 1080),
        "3:4": (1080, 1440),
        "21:9": (1920, 822),
    }
    w, h = aspect_map.get(str(aspect_ratio or "9:16").strip(), (1080, 1920))

    scale = 1.0
    if mode == "preview":
        scale = 0.50 if quality == "fast" else (0.67 if quality == "medium" else 0.85)
    else:
        scale = 0.50 if quality == "fast" else (0.75 if quality == "medium" else 1.0)

    rw = max(320, int((w * scale) // 2) * 2)
    rh = max(320, int((h * scale) // 2) * 2)
    return rw, rh


def configure_render(scene, aspect_ratio, engine_req="auto", quality="fast", mode="preview", fps=24):
    engine_id = resolve_render_engine(engine_req)
    scene.render.engine = engine_id

    rw, rh = resolve_resolution(aspect_ratio, quality=quality, mode=mode)
    scene.render.resolution_x = rw
    scene.render.resolution_y = rh
    scene.render.resolution_percentage = 100
    scene.render.fps = max(12, min(60, int(fps)))

    if engine_id in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
        if hasattr(scene, "eevee"):
            eevee = scene.eevee
            if hasattr(eevee, "taa_render_samples"):
                eevee.taa_render_samples = 16 if quality == "fast" else (32 if quality == "medium" else 64)
            if hasattr(eevee, "use_bloom"):
                eevee.use_bloom = True
            if hasattr(eevee, "use_gtao"):
                eevee.use_gtao = True
    else:
        scene.cycles.device = "CPU"
        scene.cycles.samples = 12 if quality == "fast" else (24 if quality == "medium" else 48)
        scene.cycles.use_adaptive_sampling = True
        if hasattr(scene.cycles, "use_denoising"):
            # Some Linux/minimal Blender builds compile without OpenImageDenoiser.
            scene.cycles.use_denoising = False
            try:
                if hasattr(scene.cycles, "denoiser"):
                    dn_items = set(
                        scene.cycles.bl_rna.properties["denoiser"].enum_items.keys()
                    )
                    if "OPENIMAGEDENOISE" in dn_items and not sys.platform.startswith("linux"):
                        scene.cycles.denoiser = "OPENIMAGEDENOISE"
                        scene.cycles.use_denoising = True
            except Exception:
                scene.cycles.use_denoising = False
        scene.cycles.max_bounces = 4
        scene.cycles.diffuse_bounces = 2
        scene.cycles.glossy_bounces = 2

    # Clean vibrant color management
    try:
        vt_items = set(
            scene.view_settings.bl_rna.properties["view_transform"].enum_items.keys()
        )
        if "AgX" in vt_items:
            scene.view_settings.view_transform = "AgX"
        elif "Filmic" in vt_items:
            scene.view_settings.view_transform = "Filmic"
        else:
            scene.view_settings.view_transform = "Standard"
    except Exception:
        pass
    scene.view_settings.exposure = -0.15

    return engine_id


# ---------------------------------------------------------------------------
# Smart Action / Expression Inference & Camera Direction
# ---------------------------------------------------------------------------

def infer_action_and_expression(scene_data, char_index=0):
    rb = scene_data.get("roblox_3d") or {}
    explicit_action = (rb.get("action") or "").strip().lower()
    explicit_expr = (rb.get("expression") or "").strip().lower()

    text = (
        f"{scene_data.get('title', '')} "
        f"{scene_data.get('narrative_script', '')} "
        f"{scene_data.get('visual_context', '')} "
        f"{scene_data.get('dialogue_and_sfx', '')} "
        f"{scene_data.get('temporary_character_modifiers', '')}"
    ).lower()

    action = explicit_action
    if not action or action == "auto":
        if any(k in text for k in ("corre", "corriendo", "huye", "escapa", "persigue", "run")):
            action = "run"
        elif any(k in text for k in ("asust", "miedo", "pánico", "terror", "grita", "sorprend")):
            action = "scared"
        elif any(k in text for k in ("salta", "saltando", "brinca", "jump")):
            action = "jump"
        elif any(k in text for k in ("señala", "apunta", "mira allí", "point")):
            action = "point"
        elif any(k in text for k in ("celebra", "festeja", "gana", "victoria")):
            action = "celebrate"
        elif any(k in text for k in ("saluda", "hola", "adiós", "wave")):
            action = "wave"
        elif any(k in text for k in ("camina", "caminando", "avanza", "cruza", "walk")):
            action = "walk"
        elif scene_data.get("dialogue_and_sfx", "").strip():
            action = "talk" if char_index == 0 else "idle"
        else:
            action = "idle"

    expr = explicit_expr
    if not expr or expr == "auto":
        if any(k in text for k in ("asust", "miedo", "pánico", "terror", "peligro")):
            expr = "scared"
        elif any(k in text for k in ("sorprend", "impact", "qué?!", "increíble", "giro")):
            expr = "surprised"
        elif any(k in text for k in ("enoj", "furia", "molest", "grita", "discute")):
            expr = "angry"
        elif any(k in text for k in ("triste", "llora", "perdido", "solo")):
            expr = "sad"
        elif any(k in text for k in ("decidid", "serio", "alerta", "tensión", "vigil")):
            expr = "determined"
        elif scene_data.get("dialogue_and_sfx", "").strip():
            expr = "talking"
        else:
            expr = "happy"

    return action, expr


def parse_lens_mm(lens_str):
    m = re.search(r"(\d+(?:\.\d+)?)", str(lens_str or "35"))
    if m:
        val = float(m.group(1))
        return max(14.0, min(150.0, val))
    return 35.0


def setup_camera(scene, collection, scene_data, lead_pos, lead_head_z, frame_start, frame_end):
    cam_info = scene_data.get("camera") or {}
    shot_type = str(cam_info.get("shot_type") or "Plano Medio (PM)").lower()
    camera_move = str(cam_info.get("movement") or "Fijo").lower()
    lens_mm = parse_lens_mm(cam_info.get("lens") or "35mm")

    cam_data = bpy.data.cameras.new("StoryFrameCamera")
    cam_data.lens = lens_mm
    cam_data.clip_start = 0.05
    cam_data.clip_end = 250.0
    cam_obj = bpy.data.objects.new("StoryFrameCamera", cam_data)
    collection.objects.link(cam_obj)
    scene.camera = cam_obj

    # Target point on character
    target = bpy.data.objects.new("CameraTarget", None)
    collection.objects.link(target)

    # Determine framing distance and height from shot_type
    dist = 4.6
    cam_z = 1.45
    target_z = 1.35
    side_x = 0.45

    if "general" in shot_type or "(pg)" in shot_type:
        dist, cam_z, target_z, side_x = 8.2, 2.35, 1.35, 1.1
    elif "entero" in shot_type or "(pe)" in shot_type:
        dist, cam_z, target_z, side_x = 5.8, 1.45, 1.10, 0.55
    elif "americano" in shot_type or "(pa)" in shot_type:
        dist, cam_z, target_z, side_x = 4.6, 1.35, 1.25, 0.45
    elif "primerísimo" in shot_type or "(ppp)" in shot_type:
        dist, cam_z, target_z, side_x = 1.55, lead_head_z + 0.04, lead_head_z + 0.02, 0.12
    elif "primer plano" in shot_type or "(pp)" in shot_type:
        dist, cam_z, target_z, side_x = 2.35, lead_head_z - 0.05, lead_head_z - 0.04, 0.22
    elif "detalle" in shot_type or "(pd)" in shot_type:
        dist, cam_z, target_z, side_x = 1.85, 1.20, 1.15, 0.30
    elif "cenital" in shot_type:
        dist, cam_z, target_z, side_x = 2.4, 6.2, 1.0, 0.0
    elif "contrapicado" in shot_type:
        dist, cam_z, target_z, side_x = 3.9, 0.55, 1.65, 0.45
    elif "pov" in shot_type:
        dist, cam_z, target_z, side_x = 2.8, lead_head_z, lead_head_z, 0.0

    # Vertical 9:16 needs slightly more breathing room for wide shots
    aspect = str(scene_data.get("aspect_ratio") or "9:16")
    if aspect.startswith("9:16") and dist >= 4.0:
        dist *= 1.15

    base_target = Vector((lead_pos.x, lead_pos.y, target_z))
    base_cam = Vector((lead_pos.x + side_x, lead_pos.y - dist, cam_z))

    # Track-To constraint so the camera always keeps the subject framed cleanly
    track = cam_obj.constraints.new(type="TRACK_TO")
    track.target = target
    track.track_axis = "TRACK_NEGATIVE_Z"
    track.up_axis = "UP_Y"

    start_cam = base_cam.copy()
    end_cam = base_cam.copy()
    start_target = base_target.copy()
    end_target = base_target.copy()

    if "push-in" in camera_move or "acercamiento" in camera_move:
        start_cam = base_cam + Vector((0, -0.9, 0.12))
        end_cam = base_cam + Vector((0, dist * 0.28, -0.05))
    elif "pull-out" in camera_move or "alejamiento" in camera_move:
        start_cam = base_cam + Vector((0, dist * 0.22, -0.05))
        end_cam = base_cam + Vector((0, -1.35, 0.25))
    elif "izq" in camera_move and "der" in camera_move:
        if camera_move.find("izq") < camera_move.find("der"):
            start_cam.x -= 1.35
            end_cam.x += 1.35
        else:
            start_cam.x += 1.35
            end_cam.x -= 1.35
    elif "tilt" in camera_move:
        start_target.z -= 0.45
        end_target.z += 0.55
    elif "tracking" in camera_move or "seguimiento" in camera_move:
        start_cam = base_cam + Vector((-0.7, -0.4, 0.0))
        end_cam = base_cam + Vector((0.7, 0.9, 0.05))
        end_target.y += 1.1
    elif "zoom" in camera_move:
        cam_data.lens = max(18.0, lens_mm * 0.85)
        cam_data.keyframe_insert(data_path="lens", frame=frame_start)
        cam_data.lens = min(135.0, lens_mm * 1.45)
        cam_data.keyframe_insert(data_path="lens", frame=frame_end)
    elif "mano" in camera_move:
        # Subtle handheld micro-shake
        steps = max(4, (frame_end - frame_start) // 8)
        for i in range(steps + 1):
            f = int(frame_start + (frame_end - frame_start) * (i / steps))
            cam_obj.location = base_cam + Vector((
                math.sin(i * 1.9) * 0.09,
                math.cos(i * 1.4) * 0.06,
                math.sin(i * 2.3) * 0.07,
            ))
            cam_obj.keyframe_insert(data_path="location", frame=f)
        target.location = base_target
        target.keyframe_insert(data_path="location", frame=frame_start)
        return cam_obj

    cam_obj.location = start_cam
    cam_obj.keyframe_insert(data_path="location", frame=frame_start)
    cam_obj.location = end_cam
    cam_obj.keyframe_insert(data_path="location", frame=frame_end)

    target.location = start_target
    target.keyframe_insert(data_path="location", frame=frame_start)
    target.location = end_target
    target.keyframe_insert(data_path="location", frame=frame_end)
    return cam_obj


# ---------------------------------------------------------------------------
# Single Scene Builder & Renderer
# ---------------------------------------------------------------------------

def build_scene_from_job(scene_data, engine_req="auto", quality="fast", mode="preview", fps=24):
    clear_scene()
    scene = bpy.context.scene

    env_col = bpy.data.collections.new("Environment")
    char_col = bpy.data.collections.new("Characters")
    cam_col = bpy.data.collections.new("Camera")
    scene.collection.children.link(env_col)
    scene.collection.children.link(char_col)
    scene.collection.children.link(cam_col)

    duration = float(scene_data.get("duration_seconds") or 4.0)
    duration = max(1.0, min(60.0, duration))
    frame_start = 1
    frame_end = max(12, int(round(duration * fps)))
    scene.frame_start = frame_start
    scene.frame_end = frame_end

    used_engine = configure_render(
        scene,
        aspect_ratio=scene_data.get("aspect_ratio") or "9:16",
        engine_req=engine_req,
        quality=quality,
        mode=mode,
        fps=fps,
    )

    # 1. Build 3D Environment
    loc_data = scene_data.get("locked_location") or {}
    used_env = build_environment(scene, loc_data, scene_data, env_col)

    # 2. Build & Animate Characters
    chars = scene_data.get("locked_characters") or []
    if not chars:
        # Fallback placeholder Roblox hero so empty scenes still look alive in preview
        chars = [{
            "name": "Protagonista",
            "color_hex": "#2563EB",
            "base_canonical_appearance": "Personaje Roblox con gorro azul",
        }]

    rigs = []
    count = len(chars)
    for i, cdata in enumerate(chars):
        action, expr = infer_action_and_expression(scene_data, char_index=i)
        # Position characters cleanly across the street / stage
        if count == 1:
            x0, y0, rot_z = 0.0, 0.0, 0.0
        elif count == 2:
            x0 = -0.85 if i == 0 else 0.85
            y0 = 0.0 if i == 0 else 0.45
            rot_z = math.radians(-18 if i == 0 else 18)
        else:
            x0 = (i - (count - 1) / 2.0) * 1.35
            y0 = (i % 2) * 0.6
            rot_z = math.radians(-x0 * 10.0)

        start_pos = (x0, y0, 0.0)
        end_pos = start_pos
        if action == "walk":
            end_pos = (x0, y0 - 1.35, 0.0)
            start_pos = (x0, y0 + 1.15, 0.0)
        elif action == "run":
            end_pos = (x0, y0 - 2.2, 0.0)
            start_pos = (x0, y0 + 1.8, 0.0)

        rig = build_roblox_character(
            cdata, char_col, location=start_pos, rotation_z=rot_z, expression=expr
        )
        animate_roblox_character(
            rig,
            action=action,
            frame_start=frame_start,
            frame_end=frame_end,
            fps=fps,
            start_pos=start_pos,
            end_pos=end_pos,
        )
        rigs.append(rig)

    lead = rigs[0]
    lead_pos = Vector(lead["root"].location)
    lead_head_z = float(lead.get("head_world_z") or 1.80)

    shot_lower = str((scene_data.get("camera") or {}).get("shot_type") or "").lower()
    is_closeup = any(k in shot_lower for k in ("primer plano", "(pp)", "primerísimo", "(ppp)", "detalle", "(pd)"))
    if len(rigs) > 1 and not is_closeup:
        avg_pos = sum((Vector(r["root"].location) for r in rigs), Vector((0.0, 0.0, 0.0))) / len(rigs)
        focus_pos = avg_pos
    else:
        focus_pos = lead_pos

    # 3. Setup & Animate Camera
    setup_camera(scene, cam_col, scene_data, focus_pos, lead_head_z, frame_start, frame_end)

    # Set preview frame to 40% of the clip (shows mid-action pose nicely)
    mid_frame = max(frame_start, min(frame_end, int(frame_start + (frame_end - frame_start) * 0.40)))
    scene.frame_set(mid_frame)
    return scene, used_engine, used_env, mid_frame


def _vse_strips(seq):
    """Blender 5.0+ renamed sequence_editor.sequences -> sequence_editor.strips."""
    return seq.strips if hasattr(seq, "strips") else seq.sequences


def _strip_duration(strip, fallback=1):
    val = getattr(strip, "frame_final_duration", None)
    if val is None:
        val = getattr(strip, "duration", None)
    try:
        return max(1, int(val)) if val is not None else max(1, int(fallback))
    except Exception:
        return max(1, int(fallback))


def _trim_strip_end(strip, end_frame):
    try:
        if hasattr(strip, "frame_final_end") and strip.frame_final_end > end_frame:
            strip.frame_final_end = end_frame
        elif hasattr(strip, "right_handle") and strip.right_handle > end_frame:
            strip.right_handle = end_frame
    except Exception:
        pass


def _emit_progress(phase, **kwargs):
    parts = [f"STORYFRAME_PROGRESS|phase={phase}"]
    for k, v in kwargs.items():
        clean_v = str(v).replace("|", " ").replace("\r", " ").replace("\n", " ").strip()
        parts.append(f"{k}={clean_v}")
    print("|".join(parts), flush=True)


def _run_render_with_progress(render_fn, progress_meta=None):
    """Wraps bpy.ops.render.render with a render_post handler emitting flushed frame progress."""
    if not progress_meta:
        render_fn()
        return

    phase = progress_meta.get("phase", "frame")
    scene_num = int(progress_meta.get("scene", 1))
    total_scenes = int(progress_meta.get("total_scenes", 1))
    total_frames = max(1, int(progress_meta.get("total_frames", 1)))
    frame_start = int(progress_meta.get("frame_start", 1))
    counter = {"done": 0}

    def _on_render_post(scene, depsgraph=None):
        counter["done"] += 1
        cur_frame = max(1, int(getattr(scene, "frame_current", frame_start)) - frame_start + 1)
        cur_frame = min(total_frames, max(cur_frame, counter["done"]))
        _emit_progress(
            phase,
            scene=scene_num,
            total_scenes=total_scenes,
            frame=cur_frame,
            total_frames=total_frames,
        )

    handlers = bpy.app.handlers.render_post
    handlers.append(_on_render_post)
    try:
        render_fn()
    finally:
        if _on_render_post in handlers:
            handlers.remove(_on_render_post)


def _render_scene_to_png(scene, output_path, frame_num, progress_meta=None):
    os.makedirs(os.path.dirname(os.path.abspath(output_path)), exist_ok=True)
    img_settings = scene.render.image_settings
    if hasattr(img_settings, "media_type"):
        img_settings.media_type = "IMAGE"
    img_settings.file_format = "PNG"
    img_settings.color_mode = "RGBA"
    scene.render.filepath = output_path
    scene.frame_set(frame_num)
    _run_render_with_progress(
        lambda: bpy.ops.render.render(write_still=True),
        progress_meta=progress_meta,
    )


def _render_scene_to_mp4(scene, output_path, progress_meta=None):
    os.makedirs(os.path.dirname(os.path.abspath(output_path)), exist_ok=True)
    img_settings = scene.render.image_settings
    if hasattr(img_settings, "media_type"):
        # Blender 5.0+: selecting media_type = "VIDEO" switches output to FFmpeg video.
        img_settings.media_type = "VIDEO"
        try:
            avail_fmt = set(
                img_settings.bl_rna.properties["file_format"].enum_items.keys()
            )
            if "FFMPEG" in avail_fmt:
                img_settings.file_format = "FFMPEG"
        except Exception:
            pass
    else:
        # Blender 4.x
        img_settings.file_format = "FFMPEG"

    scene.render.ffmpeg.format = "MPEG4"
    scene.render.ffmpeg.codec = "H264"
    try:
        scene.render.ffmpeg.constant_rate_factor = "MEDIUM"
    except Exception:
        pass
    try:
        scene.render.ffmpeg.ffmpeg_preset = "REALTIME"
    except Exception:
        pass
    try:
        scene.render.ffmpeg.audio_codec = "AAC"
    except Exception:
        pass
    scene.render.filepath = output_path
    _run_render_with_progress(
        lambda: bpy.ops.render.render(animation=True),
        progress_meta=progress_meta,
    )


def _attach_scene_audio_to_vse(scene, audio_files, start_frame, end_frame):
    if not audio_files:
        return
    if not scene.sequence_editor:
        scene.sequence_editor_create()
    seq = scene.sequence_editor
    strips = _vse_strips(seq)
    ch = 3
    for af in audio_files:
        path = af.get("path") if isinstance(af, dict) else str(af)
        if path and os.path.isfile(path):
            try:
                strip = strips.new_sound(
                    name=os.path.basename(path)[:32],
                    filepath=path,
                    channel=ch,
                    frame_start=start_frame,
                )
                _trim_strip_end(strip, end_frame)
                ch += 1
            except Exception as exc:
                print(f"[StoryFrame Blender] Audio attach skipped ({path}): {exc}", flush=True)


def render_episode_job(job_data, output_path, engine_req="auto", quality="fast", fps=24):
    scenes_list = job_data.get("scenes") or []
    if not scenes_list:
        raise RuntimeError("No scenes provided in episode job JSON.")

    total_scenes = len(scenes_list)
    tmp_dir = tempfile.mkdtemp(prefix="storyframe_ep_")
    clip_entries = []

    for idx, sc_data in enumerate(scenes_list):
        clip_path = os.path.join(tmp_dir, f"scene_{idx + 1:02d}.mp4")
        sc_title = str(sc_data.get("title") or f"Escena {idx + 1}")[:48]
        print(
            f"[StoryFrame Blender] Rendering scene {idx + 1}/{total_scenes} -> {clip_path}",
            flush=True,
        )
        sc, used_engine, used_env, _ = build_scene_from_job(
            sc_data, engine_req=engine_req, quality=quality, mode="video", fps=fps
        )
        total_frames = max(1, sc.frame_end - sc.frame_start + 1)
        _emit_progress(
            "scene_start",
            scene=idx + 1,
            total_scenes=total_scenes,
            total_frames=total_frames,
            title=sc_title,
        )
        _attach_scene_audio_to_vse(
            sc,
            sc_data.get("audio_files") or [],
            sc.frame_start,
            sc.frame_end,
        )
        _render_scene_to_mp4(
            sc,
            clip_path,
            progress_meta={
                "phase": "frame",
                "scene": idx + 1,
                "total_scenes": total_scenes,
                "total_frames": total_frames,
                "frame_start": sc.frame_start,
            },
        )
        clip_entries.append((clip_path, sc_data, total_frames))

    # Assemble all scene clips into final episode MP4 using Blender's Video Sequence Editor (VSE)
    print(f"[StoryFrame Blender] Assembling {len(clip_entries)} clips into {output_path}", flush=True)
    clear_scene()
    vse_scene = bpy.context.scene
    first_aspect = scenes_list[0].get("aspect_ratio") or "9:16"
    rw, rh = resolve_resolution(first_aspect, quality=quality, mode="video")
    vse_scene.render.resolution_x = rw
    vse_scene.render.resolution_y = rh
    vse_scene.render.resolution_percentage = 100
    vse_scene.render.fps = fps
    # Keep colors faithful when concatenating already tone-mapped clips
    try:
        vse_scene.view_settings.view_transform = "Standard"
        vse_scene.view_settings.exposure = 0.0
    except Exception:
        pass
    vse_scene.sequence_editor_create()
    seq = vse_scene.sequence_editor
    strips = _vse_strips(seq)

    cursor = 1
    for idx, (clip_path, sc_data, dur_frames) in enumerate(clip_entries):
        if not os.path.isfile(clip_path):
            continue
        movie = strips.new_movie(
            name=f"Clip_{idx + 1:02d}",
            filepath=clip_path,
            channel=1,
            frame_start=cursor,
        )
        clip_len = _strip_duration(movie, dur_frames)
        _attach_scene_audio_to_vse(
            vse_scene,
            sc_data.get("audio_files") or [],
            cursor,
            cursor + clip_len,
        )
        cursor += clip_len

    vse_scene.frame_start = 1
    vse_scene.frame_end = max(1, cursor - 1)
    vse_scene.render.use_sequencer = True
    total_vse_frames = max(1, vse_scene.frame_end - vse_scene.frame_start + 1)
    _emit_progress(
        "assembling",
        scene=total_scenes,
        total_scenes=total_scenes,
        total_frames=total_vse_frames,
    )
    _render_scene_to_mp4(
        vse_scene,
        output_path,
        progress_meta={
            "phase": "assembling_frame",
            "scene": total_scenes,
            "total_scenes": total_scenes,
            "total_frames": total_vse_frames,
            "frame_start": vse_scene.frame_start,
        },
    )
    return len(clip_entries)


# ---------------------------------------------------------------------------
# Entrypoint
# ---------------------------------------------------------------------------

def main():
    args = parse_args()
    with open(args.job, "r", encoding="utf-8") as f:
        job_data = json.load(f)

    if args.mode == "episode":
        count = render_episode_job(
            job_data,
            output_path=args.output,
            engine_req=args.engine,
            quality=args.quality,
            fps=args.fps,
        )
        print(f"STORYFRAME_OK|mode=episode|clips={count}|output={args.output}", flush=True)
        return

    scene_data = job_data.get("scene") if "scene" in job_data else job_data
    sc_title = str(scene_data.get("title") or "Escena")[:48]
    sc, used_engine, used_env, mid_frame = build_scene_from_job(
        scene_data,
        engine_req=args.engine,
        quality=args.quality,
        mode=args.mode,
        fps=args.fps,
    )

    if args.save_blend:
        os.makedirs(os.path.dirname(os.path.abspath(args.save_blend)), exist_ok=True)
        bpy.ops.wm.save_as_mainfile(filepath=args.save_blend)

    if args.mode == "blend_only":
        os.makedirs(os.path.dirname(os.path.abspath(args.output)), exist_ok=True)
        bpy.ops.wm.save_as_mainfile(filepath=args.output)
        print(f"STORYFRAME_OK|mode=blend_only|engine={used_engine}|env={used_env}|output={args.output}", flush=True)
    elif args.mode == "preview":
        _emit_progress("scene_start", scene=1, total_scenes=1, total_frames=1, title=sc_title)
        _render_scene_to_png(
            sc,
            args.output,
            mid_frame,
            progress_meta={"phase": "frame", "scene": 1, "total_scenes": 1, "total_frames": 1, "frame_start": mid_frame},
        )
        print(f"STORYFRAME_OK|mode=preview|engine={used_engine}|env={used_env}|output={args.output}", flush=True)
    elif args.mode == "video":
        total_frames = max(1, sc.frame_end - sc.frame_start + 1)
        _emit_progress("scene_start", scene=1, total_scenes=1, total_frames=total_frames, title=sc_title)
        _attach_scene_audio_to_vse(
            sc,
            scene_data.get("audio_files") or [],
            sc.frame_start,
            sc.frame_end,
        )
        _render_scene_to_mp4(
            sc,
            args.output,
            progress_meta={
                "phase": "frame",
                "scene": 1,
                "total_scenes": 1,
                "total_frames": total_frames,
                "frame_start": sc.frame_start,
            },
        )
        print(f"STORYFRAME_OK|mode=video|engine={used_engine}|env={used_env}|output={args.output}", flush=True)


if __name__ == "__main__":
    main()
