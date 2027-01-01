"""
StoryFrame Studio — Modular Roblox-Style 3D Environment & Lighting Builder for Blender.
Generates stylized blocky 3D sets (Ice City, Urban Street, Night Neon, Rooftop, Park,
Interior, Balloon City, Clean Studio) or loads custom .blend/.glb sets.
"""

import math
import os
import random
import bpy
import bmesh
from mathutils import Euler

from roblox_character import hex_to_rgba, make_plastic_material


def _add_box(name, size, loc, col, mat, bevel=0.04, rot=(0, 0, 0)):
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co.x *= size[0]
        v.co.y *= size[1]
        v.co.z *= size[2]
    if bevel > 0:
        bmesh.ops.bevel(
            bm,
            geom=list(bm.edges),
            offset=min(bevel, min(size) * 0.25),
            segments=2,
            affect="EDGES",
            clamp_overlap=True,
        )
    bm.to_mesh(mesh)
    bm.free()
    for p in mesh.polygons:
        p.use_smooth = True
    obj = bpy.data.objects.new(name, mesh)
    obj.location = loc
    obj.rotation_euler = rot
    obj.data.materials.append(mat)
    col.objects.link(obj)
    return obj


def _add_cylinder(name, radius, depth, loc, col, mat, segments=18):
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_cone(
        bm, cap_ends=True, segments=segments, radius1=radius, radius2=radius, depth=depth
    )
    bm.to_mesh(mesh)
    bm.free()
    for p in mesh.polygons:
        p.use_smooth = True
    obj = bpy.data.objects.new(name, mesh)
    obj.location = loc
    obj.data.materials.append(mat)
    col.objects.link(obj)
    return obj


def _setup_world_sky(scene, horizon_hex, zenith_hex, strength=1.1):
    world = bpy.data.worlds.new("StoryFrameWorld")
    scene.world = world
    if hasattr(world, "use_nodes") and not world.use_nodes:
        world.use_nodes = True
    nt = world.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputWorld")
    bg = nt.nodes.new("ShaderNodeBackground")
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    tex_coord = nt.nodes.new("ShaderNodeTexCoord")

    ramp.color_ramp.elements[0].position = 0.0
    ramp.color_ramp.elements[0].color = hex_to_rgba(horizon_hex)
    ramp.color_ramp.elements[1].position = 0.65
    ramp.color_ramp.elements[1].color = hex_to_rgba(zenith_hex)

    bg.inputs["Strength"].default_value = strength

    nt.links.new(tex_coord.outputs["Generated"], sep.inputs["Vector"])
    nt.links.new(sep.outputs["Z"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], bg.inputs["Color"])
    nt.links.new(bg.outputs["Background"], out.inputs["Surface"])


def _add_light(name, light_type, energy, color_hex, loc, rot_deg, col, size=2.0):
    ldata = bpy.data.lights.new(name=name, type=light_type)
    ldata.energy = energy
    rgba = hex_to_rgba(color_hex)
    ldata.color = (rgba[0], rgba[1], rgba[2])
    if light_type == "AREA" and hasattr(ldata, "size"):
        ldata.size = size
    elif light_type == "SUN" and hasattr(ldata, "angle"):
        ldata.angle = math.radians(3.0)
    elif light_type == "POINT" and hasattr(ldata, "shadow_soft_size"):
        ldata.shadow_soft_size = 0.35
    lobj = bpy.data.objects.new(name=name, object_data=ldata)
    lobj.location = loc
    lobj.rotation_euler = Euler(tuple(math.radians(a) for a in rot_deg), "XYZ")
    col.objects.link(lobj)
    return lobj


def _add_blocky_tree(prefix, x, y, col, trunk_mat, leaf_mat, scale=1.0):
    _add_box(f"{prefix}_Trunk", (0.45 * scale, 0.45 * scale, 2.2 * scale), (x, y, 1.1 * scale), col, trunk_mat, 0.04)
    _add_box(f"{prefix}_Leaf1", (2.1 * scale, 2.1 * scale, 1.6 * scale), (x, y, 2.7 * scale), col, leaf_mat, 0.09)
    _add_box(f"{prefix}_Leaf2", (1.4 * scale, 1.4 * scale, 1.1 * scale), (x, y, 3.8 * scale), col, leaf_mat, 0.08)


def _add_lamp_post(prefix, x, y, col, pole_mat, glow_mat, add_point_light=True, light_hex="#FEF08A"):
    _add_box(f"{prefix}_Pole", (0.16, 0.16, 4.2), (x, y, 2.1), col, pole_mat, 0.02)
    _add_box(f"{prefix}_Head", (0.55, 0.55, 0.42), (x, y, 4.35), col, glow_mat, 0.05)
    if add_point_light:
        _add_light(f"{prefix}_Light", "POINT", 160.0, light_hex, (x, y, 4.05), (0, 0, 0), col)


def _infer_preset(loc_data, scene_data):
    preset = (loc_data.get("environment_preset") or "").strip().lower()
    if preset and preset != "auto":
        return preset
    text = (
        f"{loc_data.get('name', '')} "
        f"{loc_data.get('visual_description', '')} "
        f"{loc_data.get('lighting_mood', '')} "
        f"{scene_data.get('title', '')} "
        f"{scene_data.get('visual_context', '')}"
    ).lower()

    if any(k in text for k in ("hielo", "nieve", "congel", "glaciar", "invierno", "ice")):
        return "ice_city"
    if any(k in text for k in ("globo", "balloon", "circo", "fiesta")):
        return "balloon_city"
    if any(k in text for k in ("azotea", "techo", "torre", "rooftop", "rascacielo")):
        return "rooftop"
    if any(k in text for k in ("neón", "neon", "cyber", "futurist", "lluvia", "sector", "noche")):
        return "night_neon"
    if any(k in text for k in ("bosque", "parque", "árbol", "jardín", "campo", "selva", "montaña")):
        return "park_forest"
    if any(k in text for k in ("habitación", "cuarto", "oficina", "interior", "cocina", "aula", "casa por dentro")):
        return "interior_room"
    if any(k in text for k in ("estudio", "blanco", "fondo neutro")):
        return "studio_clean"
    if any(k in text for k in ("pueblo", "plaza", "vecindario", "suburb", "soyvoly", "casa", "ayuntamiento", "escuela")):
        return "soyvoly_town"
    return "soyvoly_town"


def build_environment(scene, loc_data, scene_data, collection):
    """Builds the stylized Roblox 3D set and lighting for the scene."""
    loc_data = loc_data or {}
    asset_path = loc_data.get("asset_path") or ""

    if asset_path and os.path.isfile(asset_path):
        ext = os.path.splitext(asset_path)[1].lower()
        try:
            if ext in (".glb", ".gltf"):
                bpy.ops.import_scene.gltf(filepath=asset_path)
            elif ext == ".fbx":
                bpy.ops.import_scene.fbx(filepath=asset_path)
            elif ext == ".blend":
                with bpy.data.libraries.load(asset_path, link=False) as (data_from, data_to):
                    data_to.objects = data_from.objects
                for obj in data_to.objects:
                    if obj is not None:
                        collection.objects.link(obj)
            _setup_world_sky(scene, "#93C5FD", "#1D4ED8", strength=1.0)
            _add_light("KeySun", "SUN", 3.5, "#FFF7ED", (8, -8, 14), (48, 12, 28), collection)
            return "custom_asset"
        except Exception as exc:
            print(f"[StoryFrame Blender] Environment import failed: {exc}")

    preset = _infer_preset(loc_data, scene_data)
    rng = random.Random(hash(loc_data.get("name", preset)) & 0xFFFFFFFF)

    # ---- PRESET 1: ICE CITY (Ciudad de Hielo — estilo viral Nuko) ----
    if preset == "ice_city":
        _setup_world_sky(scene, "#BAE6FD", "#0284C7", strength=1.15)
        _add_light("IceSun", "SUN", 3.6, "#E0F2FE", (10, -10, 15), (45, 10, 30), collection)
        _add_light("WarmFill", "AREA", 240.0, "#FDE68A", (-5, -6, 6), (55, 0, -35), collection, size=5.0)

        snow_mat = make_plastic_material("SnowGround", hex_to_rgba("#F0F9FF"), roughness=0.45, coat=0.3)
        ice_road = make_plastic_material("IceRoad", hex_to_rgba("#7DD3FC"), roughness=0.14, coat=0.75)
        ice_b1 = make_plastic_material("IceBlock1", hex_to_rgba("#38BDF8"), roughness=0.18, coat=0.8)
        ice_b2 = make_plastic_material("IceBlock2", hex_to_rgba("#0EA5E9"), roughness=0.22, coat=0.75)
        ice_win = make_plastic_material("IceWin", hex_to_rgba("#FEF08A"), roughness=0.15, emission=2.6)
        pole_mat = make_plastic_material("IcePole", hex_to_rgba("#1E3A5F"), roughness=0.35, metallic=0.4)

        _add_box("SnowBase", (56, 56, 0.4), (0, 6, -0.2), collection, snow_mat, 0.02)
        _add_box("IceMainRoad", (6.5, 52, 0.08), (0, 6, 0.02), collection, ice_road, 0.02)

        for side in (-1, 1):
            for idx, y in enumerate((-4, 3, 10, 17, 24)):
                h = rng.uniform(5.5, 12.5)
                w = rng.uniform(3.6, 5.0)
                mat = ice_b1 if idx % 2 == 0 else ice_b2
                bx = side * (6.2 + rng.uniform(0.0, 0.8))
                _add_box(f"IceBldg_{side}_{idx}", (w, 5.2, h), (bx, y, h * 0.5), collection, mat, 0.14)
                # Glowing warm windows facing the street
                for wz in range(2, int(h) - 1, 2):
                    _add_box(
                        f"IceWin_{side}_{idx}_{wz}",
                        (0.12, 2.2, 0.8),
                        (bx - side * (w * 0.5 + 0.02), y, wz),
                        collection,
                        ice_win,
                        0.02,
                    )
            _add_lamp_post(f"IceLamp_{side}_1", side * 3.8, 2.5, collection, pole_mat, ice_win, True, "#FDE68A")
            _add_lamp_post(f"IceLamp_{side}_2", side * 3.8, 12.0, collection, pole_mat, ice_win, False)

        # Ice crystals in background
        for i, (cx, cy, ch) in enumerate([(-2.8, 16, 2.4), (3.1, 18, 3.0), (0.0, 26, 7.5)]):
            _add_box(f"IceCrystal_{i}", (1.3, 1.3, ch), (cx, cy, ch * 0.45), collection, ice_b1, 0.08, (0.15, 0.12, 0.4 * i))

    # ---- PRESET 2: NIGHT NEON / SCI-FI STREET ----
    elif preset == "night_neon":
        _setup_world_sky(scene, "#1E293B", "#020617", strength=0.75)
        _add_light("MoonKey", "SUN", 1.8, "#93C5FD", (10, -10, 18), (50, 15, 35), collection)
        _add_light("CyanRim", "AREA", 320.0, "#06B6D4", (4.5, 4.0, 5.0), (60, 0, 140), collection, size=4.0)
        _add_light("AmberFill", "AREA", 240.0, "#F59E0B", (-4.5, -5.0, 4.5), (55, 0, -45), collection, size=4.0)

        asphalt = make_plastic_material("WetAsphalt", hex_to_rgba("#1E293B"), roughness=0.18, coat=0.70)
        sidewalk = make_plastic_material("Sidewalk", hex_to_rgba("#334155"), roughness=0.55)
        bldg_dark = make_plastic_material("DarkBldg", hex_to_rgba("#0F172A"), roughness=0.45)
        bldg_mid = make_plastic_material("MidBldg", hex_to_rgba("#1E293B"), roughness=0.42)
        neon_cyan = make_plastic_material("NeonCyan", hex_to_rgba("#22D3EE"), roughness=0.1, emission=4.5)
        neon_amber = make_plastic_material("NeonAmber", hex_to_rgba("#F59E0B"), roughness=0.1, emission=3.8)
        stripe_mat = make_plastic_material("RoadStripe", hex_to_rgba("#94A3B8"), roughness=0.4)

        _add_box("AsphaltRoad", (52, 60, 0.4), (0, 10, -0.2), collection, asphalt, 0.01)
        for side in (-1, 1):
            _add_box(f"Sidewalk_{side}", (6.0, 56, 0.16), (side * 6.0, 10, 0.08), collection, sidewalk, 0.03)
        for sy in range(-4, 28, 4):
            _add_box(f"Stripe_{sy}", (0.28, 1.8, 0.02), (0, sy, 0.01), collection, stripe_mat, 0.0)

        for side in (-1, 1):
            for idx, y in enumerate((-2, 5, 12, 19, 26)):
                h = rng.uniform(7.5, 15.0)
                w = rng.uniform(4.0, 5.2)
                mat = bldg_dark if idx % 2 == 0 else bldg_mid
                bx = side * 7.2
                _add_box(f"SciBldg_{side}_{idx}", (w, 5.6, h), (bx, y, h * 0.5), collection, mat, 0.08)
                sign_mat = neon_cyan if (idx + (0 if side < 0 else 1)) % 2 == 0 else neon_amber
                _add_box(
                    f"NeonSign_{side}_{idx}",
                    (0.18, 2.4, 0.9),
                    (bx - side * (w * 0.5 + 0.12), y, 3.8 + (idx % 3) * 1.6),
                    collection,
                    sign_mat,
                    0.03,
                )
            _add_lamp_post(f"NightLamp_{side}", side * 3.4, 3.0, collection, bldg_mid, neon_cyan, True, "#38BDF8")
            _add_lamp_post(f"NightLamp2_{side}", side * 3.4, 13.0, collection, bldg_mid, neon_amber, True, "#F59E0B")

    # ---- PRESET 3: ROOFTOP (Azotea Torre) ----
    elif preset == "rooftop":
        _setup_world_sky(scene, "#1E3A5F", "#020617", strength=0.85)
        _add_light("MoonSun", "SUN", 2.4, "#DBEAFE", (8, 12, 16), (-50, 15, 25), collection)
        _add_light("RoofFill", "AREA", 220.0, "#60A5FA", (-4, -6, 5), (55, 0, -35), collection, size=5.0)

        concrete = make_plastic_material("RoofConcrete", hex_to_rgba("#475569"), roughness=0.65)
        wall_mat = make_plastic_material("RoofWall", hex_to_rgba("#334155"), roughness=0.55)
        metal_mat = make_plastic_material("DuctMetal", hex_to_rgba("#94A3B8"), roughness=0.32, metallic=0.6)
        moon_mat = make_plastic_material("FullMoon", hex_to_rgba("#F8FAFC"), roughness=0.1, emission=5.0)
        sky_bldg = make_plastic_material("SkylineBldg", hex_to_rgba("#0F172A"), roughness=0.5)
        win_glow = make_plastic_material("SkyWin", hex_to_rgba("#FDE047"), roughness=0.1, emission=2.2)

        _add_box("RoofDeck", (16, 16, 0.5), (0, 2, -0.25), collection, concrete, 0.04)
        _add_box("ParapetBack", (16, 0.5, 1.0), (0, 9.8, 0.5), collection, wall_mat, 0.04)
        _add_box("ParapetLeft", (0.5, 16, 1.0), (-7.8, 2, 0.5), collection, wall_mat, 0.04)
        _add_box("ParapetRight", (0.5, 16, 1.0), (7.8, 2, 0.5), collection, wall_mat, 0.04)
        _add_box("ACUnit1", (2.0, 1.4, 1.3), (-4.5, 6.2, 0.65), collection, metal_mat, 0.05)
        _add_box("Antenna", (0.15, 0.15, 5.5), (5.5, 7.5, 2.75), collection, metal_mat, 0.02)

        # Distant city skyline & giant full moon
        _add_cylinder("GiantMoon", 3.2, 0.4, (0, 38, 12), collection, moon_mat, 28)
        for i, bx in enumerate((-18, -11, -5, 4, 11, 18)):
            bh = rng.uniform(10.0, 20.0)
            _add_box(f"Skyline_{i}", (4.5, 4.5, bh), (bx, 28 + (i % 2) * 4, bh * 0.5 - 6.0), collection, sky_bldg, 0.05)
            _add_box(f"SkyWin_{i}", (2.4, 0.2, 1.0), (bx, 25.6 + (i % 2) * 4, 3.0 + (i % 3) * 2.2), collection, win_glow, 0.02)

    # ---- PRESET 4: PARK / FOREST ----
    elif preset == "park_forest":
        _setup_world_sky(scene, "#BAE6FD", "#3B82F6", strength=1.2)
        _add_light("ParkSun", "SUN", 4.0, "#FEF3C7", (12, -10, 16), (44, 12, 32), collection)
        _add_light("SkyFill", "AREA", 180.0, "#BFDBFE", (-6, -6, 7), (50, 0, -40), collection, size=6.0)

        grass = make_plastic_material("RobloxGrass", hex_to_rgba("#22C55E"), roughness=0.58)
        path_mat = make_plastic_material("StonePath", hex_to_rgba("#D6D3D1"), roughness=0.65)
        trunk_mat = make_plastic_material("TreeTrunk", hex_to_rgba("#78350F"), roughness=0.62)
        leaf1 = make_plastic_material("LeafGreen1", hex_to_rgba("#16A34A"), roughness=0.50)
        leaf2 = make_plastic_material("LeafGreen2", hex_to_rgba("#4ADE80"), roughness=0.50)
        cloud_mat = make_plastic_material("BlockCloud", hex_to_rgba("#FFFFFF"), roughness=0.8)

        _add_box("GrassPlane", (64, 64, 0.4), (0, 8, -0.2), collection, grass, 0.02)
        _add_box("Path", (3.6, 54, 0.06), (0, 8, 0.01), collection, path_mat, 0.02)

        for idx, (tx, ty, sc) in enumerate([
            (-4.2, 3.5, 1.0), (4.5, 4.2, 1.15), (-5.5, 10.5, 1.25),
            (5.2, 11.5, 0.95), (-3.8, 17.5, 1.3), (4.0, 18.0, 1.1),
            (-8.5, 7.0, 1.2), (8.8, 8.5, 1.3), (0.5, 23.0, 1.4),
        ]):
            _add_blocky_tree(f"Tree_{idx}", tx, ty, collection, trunk_mat, leaf1 if idx % 2 == 0 else leaf2, sc)

        for ci, (cx, cy, cz) in enumerate([(-6, 20, 10), (5, 24, 11.5), (0, 30, 13)]):
            _add_box(f"Cloud_{ci}", (4.5, 2.2, 1.1), (cx, cy, cz), collection, cloud_mat, 0.25)

    # ---- PRESET 5: INTERIOR ROOM ----
    elif preset == "interior_room":
        _setup_world_sky(scene, "#E0F2FE", "#60A5FA", strength=0.8)
        _add_light("RoomLamp", "AREA", 360.0, "#FEF3C7", (0, 1.5, 4.4), (0, 0, 0), collection, size=3.5)
        _add_light("WindowKey", "AREA", 260.0, "#DBEAFE", (4.5, 1.5, 2.8), (65, 0, 90), collection, size=2.5)

        wood = make_plastic_material("WoodFloor", hex_to_rgba("#B45309"), roughness=0.42, coat=0.2)
        wall = make_plastic_material("RoomWall", hex_to_rgba("#F1F5F9"), roughness=0.65)
        trim = make_plastic_material("RoomTrim", hex_to_rgba("#3B82F6"), roughness=0.40)
        desk_mat = make_plastic_material("DeskWood", hex_to_rgba("#78350F"), roughness=0.45)

        _add_box("Floor", (12, 12, 0.3), (0, 2, -0.15), collection, wood, 0.02)
        _add_box("BackWall", (12, 0.3, 5.5), (0, 7.5, 2.75), collection, wall, 0.02)
        _add_box("LeftWall", (0.3, 12, 5.5), (-5.8, 2, 2.75), collection, wall, 0.02)
        _add_box("RightWall", (0.3, 12, 5.5), (5.8, 2, 2.75), collection, wall, 0.02)
        _add_box("AccentStripe", (11.6, 0.12, 0.35), (0, 7.3, 1.2), collection, trim, 0.02)
        _add_box("TableTop", (2.4, 1.2, 0.14), (2.2, 4.8, 0.95), collection, desk_mat, 0.03)
        for lx in (1.2, 3.2):
            for ly in (4.3, 5.3):
                _add_box(f"TableLeg_{lx}_{ly}", (0.12, 0.12, 0.9), (lx, ly, 0.45), collection, desk_mat, 0.01)

    # ---- PRESET 6: BALLOON CITY (Ciudad de Globos) ----
    elif preset == "balloon_city":
        _setup_world_sky(scene, "#FDE68A", "#38BDF8", strength=1.2)
        _add_light("BrightSun", "SUN", 4.0, "#FFFBEB", (10, -10, 16), (45, 10, 30), collection)
        ground = make_plastic_material("PlazaTile", hex_to_rgba("#E2E8F0"), roughness=0.45)
        _add_box("Plaza", (56, 56, 0.4), (0, 8, -0.2), collection, ground, 0.02)
        palette = ["#EF4444", "#F59E0B", "#10B981", "#3B82F6", "#EC4899", "#8B5CF6"]
        for i, col_hex in enumerate(palette):
            bmat = make_plastic_material(f"BalloonHouse_{i}", hex_to_rgba(col_hex), roughness=0.30, coat=0.35)
            side = -1 if i % 2 == 0 else 1
            y = 1.0 + (i // 2) * 7.0
            _add_box(f"House_{i}", (4.2, 4.6, 5.0 + (i % 3) * 1.4), (side * 6.5, y, 2.8), collection, bmat, 0.14)
        for bi in range(14):
            bmat = make_plastic_material(f"Balloon_{bi}", hex_to_rgba(palette[bi % len(palette)]), roughness=0.18, coat=0.6)
            bx = rng.uniform(-7.0, 7.0)
            by = rng.uniform(4.0, 20.0)
            bz = rng.uniform(4.0, 10.5)
            _add_cylinder(f"BalloonOrb_{bi}", 0.72, 1.1, (bx, by, bz), collection, bmat, 18)

    # ---- PRESET 7: STUDIO CLEAN ----
    elif preset == "studio_clean":
        _setup_world_sky(scene, "#E2E8F0", "#94A3B8", strength=1.05)
        _add_light("KeyArea", "AREA", 420.0, "#FFFFFF", (4.5, -5.0, 5.5), (52, 0, 38), collection, size=4.0)
        _add_light("FillArea", "AREA", 220.0, "#DBEAFE", (-5.0, -4.0, 4.0), (55, 0, -48), collection, size=5.0)
        _add_light("RimArea", "AREA", 300.0, "#FDE68A", (0.0, 5.5, 4.5), (65, 0, 180), collection, size=3.5)
        floor_mat = make_plastic_material("StudioFloor", hex_to_rgba("#F8FAFC"), roughness=0.35, coat=0.15)
        _add_box("StudioFloor", (28, 28, 0.2), (0, 2, -0.1), collection, floor_mat, 0.02)

    # ---- PRESET 7B: SOYVOLY TOWN (Matte Voxel Town & Brick Rowhouses) ----
    elif preset == "soyvoly_town":
        _setup_world_sky(scene, "#E5F2F8", "#9ECAE8", strength=1.05)
        _add_light("TownSun", "SUN", 3.4, "#FFFDF5", (12, -12, 18), (46, 12, 32), collection)
        _add_light("TownFill", "AREA", 240.0, "#E0F2FE", (-8, -8, 10), (55, 0, -40), collection, size=7.0)

        road_mat = make_plastic_material("TownRoad", hex_to_rgba("#7C8288"), roughness=0.72, coat=0.02)
        sidewalk_mat = make_plastic_material("TownSidewalk", hex_to_rgba("#D6DBE0"), roughness=0.68, coat=0.02)
        grass_mat = make_plastic_material("TownGrass", hex_to_rgba("#82A458"), roughness=0.78, coat=0.0)
        white_paint = make_plastic_material("TownPaint", hex_to_rgba("#F8FAFC"), roughness=0.55, coat=0.02)
        dark_win = make_plastic_material("TownDarkWin", hex_to_rgba("#27303A"), roughness=0.22, coat=0.35)
        wood_mat = make_plastic_material("TownWood", hex_to_rgba("#B07C4F"), roughness=0.65, coat=0.02)
        trunk_mat = make_plastic_material("TownTrunk", hex_to_rgba("#6E4B32"), roughness=0.70, coat=0.0)
        leaf_mat = make_plastic_material("TownLeaf", hex_to_rgba("#5C8E3E"), roughness=0.65, coat=0.02)
        lamp_pole = make_plastic_material("TownLampPole", hex_to_rgba("#25292E"), roughness=0.45, metallic=0.3)
        lamp_glow = make_plastic_material("TownLampGlow", hex_to_rgba("#FEF08A"), roughness=0.2, emission=2.2)

        # Ground, lawns, road & crossroad
        _add_box("TownGrassBase", (80, 90, 0.4), (0, 14, -0.22), collection, grass_mat, 0.0)
        _add_box("TownMainRoad", (6.8, 72, 0.08), (0, 14, 0.0), collection, road_mat, 0.01)
        _add_box("TownCrossRoad", (52, 6.2, 0.08), (0, 6.0, 0.0), collection, road_mat, 0.01)
        for side in (-1, 1):
            _add_box(f"TownWalk_{side}", (2.4, 72, 0.14), (side * 4.6, 14, 0.05), collection, sidewalk_mat, 0.02)

        # Dashed center lines & zebra crosswalks
        for sy in range(-8, 34, 3):
            if abs(sy - 6) > 3:
                _add_box(f"TownDash_{sy}", (0.22, 1.3, 0.02), (0, sy, 0.045), collection, white_paint, 0.0)
        for cx in (-2.4, -1.6, -0.8, 0.0, 0.8, 1.6, 2.4):
            _add_box(f"CrossN_{cx}", (0.42, 1.8, 0.02), (cx, 1.8, 0.045), collection, white_paint, 0.0)
            _add_box(f"CrossS_{cx}", (0.42, 1.8, 0.02), (cx, 10.2, 0.045), collection, white_paint, 0.0)

        # Colorful brick townhouses on the right (+X)
        townhouse_hexes = ["#C9684B", "#DDA74F", "#6B8BA4", "#C9684B", "#DFD5C5"]
        roof_trim_mat = make_plastic_material("TownRoofTrim", hex_to_rgba("#C8C2B8"), roughness=0.60)
        for idx, y in enumerate((11.5, 16.5, 21.5, 26.5, 31.5)):
            tmat = make_plastic_material(f"RowHouse_{idx}", hex_to_rgba(townhouse_hexes[idx % len(townhouse_hexes)]), roughness=0.62, coat=0.02)
            _add_box(f"RowBody_{idx}", (5.2, 4.9, 6.2), (9.2, y, 3.1), collection, tmat, 0.04)
            _add_box(f"RowCornice_{idx}", (5.4, 5.0, 0.45), (9.2, y, 6.3), collection, roof_trim_mat, 0.03)
            _add_box(f"RowSteps_{idx}", (1.1, 1.2, 0.65), (6.1, y - 1.2, 0.32), collection, sidewalk_mat, 0.02)
            for wz in (2.0, 4.3):
                for wy_off in (-1.3, 0.0, 1.3):
                    _add_box(f"RowWinF_{idx}_{wz}_{wy_off}", (0.16, 0.78, 1.05), (6.58, y + wy_off, wz), collection, white_paint, 0.01)
                    _add_box(f"RowWinG_{idx}_{wz}_{wy_off}", (0.18, 0.56, 0.84), (6.55, y + wy_off, wz), collection, dark_win, 0.01)

        # Suburban house on the left (-X) with wooden picket fence
        sub_mat = make_plastic_material("SubHouse", hex_to_rgba("#D8B67A"), roughness=0.62, coat=0.02)
        sub_roof = make_plastic_material("SubRoof", hex_to_rgba("#8D6748"), roughness=0.65, coat=0.02)
        _add_box("SubBody", (5.6, 6.2, 3.6), (-9.4, 15.0, 1.8), collection, sub_mat, 0.04)
        for step, (rw, rh, rz) in enumerate(((6.2, 6.8, 0.55), (4.6, 6.8, 0.55), (2.8, 6.8, 0.55))):
            _add_box(f"SubRoof_{step}", (rw, rh, 0.55), (-9.4, 15.0, 3.85 + step * 0.52), collection, sub_roof, 0.03)
        _add_box("SubFenceFront", (0.14, 7.6, 0.85), (-6.0, 15.0, 0.42), collection, wood_mat, 0.01)

        # Town Hall with clock tower at the end of the avenue
        hall_mat = make_plastic_material("HallStone", hex_to_rgba("#E4D8C5"), roughness=0.62)
        _add_box("TownHallBody", (12.0, 6.0, 6.2), (0, 40.0, 3.1), collection, hall_mat, 0.05)
        _add_box("TownHallRoof", (12.4, 6.4, 0.9), (0, 40.0, 6.6), collection, sub_roof, 0.04)
        _add_box("TownClockTower", (3.0, 3.0, 3.6), (0, 39.2, 8.6), collection, hall_mat, 0.04)
        _add_box("TownClockFace", (1.2, 0.15, 1.2), (0, 37.65, 9.0), collection, white_paint, 0.02)

        # Voxel trees, streetlamps & voxel clouds
        for side in (-1, 1):
            for ty in (0.5, 12.0, 22.0):
                _add_blocky_tree(f"TownTree_{side}_{ty}", side * 5.2, ty, collection, trunk_mat, leaf_mat, 0.95)
            for ly in (-2.0, 11.2, 20.5):
                _add_lamp_post(f"TownLamp_{side}_{ly}", side * 3.7, ly, collection, lamp_pole, lamp_glow, False)

        for ci, (cx, cy, cz) in enumerate(((-9, 34, 13), (10, 36, 14), (0, 44, 15))):
            _add_box(f"VoxelCloudA_{ci}", (4.2, 1.6, 1.0), (cx, cy, cz), collection, white_paint, 0.03)
            _add_box(f"VoxelCloudB_{ci}", (2.4, 1.4, 0.8), (cx + 0.3, cy, cz + 0.7), collection, white_paint, 0.03)

    # ---- PRESET 8 (Default): COLORFUL ROBLOX CITY STREET ----
    else:
        _setup_world_sky(scene, "#BAE6FD", "#2563EB", strength=1.18)
        _add_light("CitySun", "SUN", 4.0, "#FFFBEB", (12, -10, 16), (44, 14, 30), collection)
        _add_light("CityFill", "AREA", 180.0, "#DBEAFE", (-6, -6, 6), (55, 0, -42), collection, size=5.0)

        road = make_plastic_material("RoadGray", hex_to_rgba("#334155"), roughness=0.52)
        sidewalk = make_plastic_material("SidewalkLight", hex_to_rgba("#CBD5E1"), roughness=0.55)
        stripe = make_plastic_material("YellowStripe", hex_to_rgba("#FACC15"), roughness=0.38)
        win_mat = make_plastic_material("DayWindow", hex_to_rgba("#E0F2FE"), roughness=0.12, coat=0.8)
        trunk_mat = make_plastic_material("CityTrunk", hex_to_rgba("#78350F"), roughness=0.6)
        leaf_mat = make_plastic_material("CityLeaf", hex_to_rgba("#22C55E"), roughness=0.5)
        pole_mat = make_plastic_material("CityPole", hex_to_rgba("#475569"), roughness=0.35, metallic=0.5)

        bldg_colors = ["#EF4444", "#3B82F6", "#F59E0B", "#10B981", "#8B5CF6", "#EC4899"]

        _add_box("RoadBase", (60, 60, 0.4), (0, 10, -0.2), collection, road, 0.01)
        for side in (-1, 1):
            _add_box(f"Sidewalk_{side}", (6.5, 58, 0.16), (side * 6.4, 10, 0.08), collection, sidewalk, 0.03)
        for sy in range(-4, 28, 4):
            _add_box(f"RoadStripe_{sy}", (0.28, 1.9, 0.02), (0, sy, 0.01), collection, stripe, 0.0)

        for side in (-1, 1):
            for idx, y in enumerate((-2, 5, 12, 19, 26)):
                h = rng.uniform(6.0, 13.0)
                w = rng.uniform(4.0, 5.0)
                c_hex = bldg_colors[(idx + (0 if side < 0 else 2)) % len(bldg_colors)]
                bmat = make_plastic_material(f"CityBldg_{side}_{idx}", hex_to_rgba(c_hex), roughness=0.38, coat=0.15)
                bx = side * 7.6
                _add_box(f"Bldg_{side}_{idx}", (w, 5.4, h), (bx, y, h * 0.5), collection, bmat, 0.10)
                for wz in range(2, int(h) - 1, 2):
                    _add_box(
                        f"BldgWin_{side}_{idx}_{wz}",
                        (0.14, 2.4, 0.85),
                        (bx - side * (w * 0.5 + 0.02), y, wz),
                        collection,
                        win_mat,
                        0.02,
                    )
            _add_blocky_tree(f"CityTree_{side}", side * 4.2, 8.0, collection, trunk_mat, leaf_mat, 0.85)
            _add_lamp_post(f"CityLamp_{side}", side * 3.6, 2.5, collection, pole_mat, win_mat, False)

    return preset
