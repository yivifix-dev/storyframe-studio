"""
StoryFrame Studio — Modular Roblox-Style 3D Character Builder & Animator for Blender.
Compatible with Blender 4.0 - 5.x using only Blender built-in Python (bpy, mathutils).
"""

import math
import os
import bpy
import bmesh
from mathutils import Vector, Euler


# ---------------------------------------------------------------------------
# Color & Material Helpers
# ---------------------------------------------------------------------------

def hex_to_rgba(hex_str, default=(0.22, 0.45, 0.88, 1.0)):
    if not hex_str or not isinstance(hex_str, str):
        return default
    s = hex_str.strip().lstrip("#")
    if len(s) == 3:
        s = "".join(c * 2 for c in s)
    if len(s) != 6:
        return default
    try:
        r = int(s[0:2], 16) / 255.0
        g = int(s[2:4], 16) / 255.0
        b = int(s[4:6], 16) / 255.0
        # Convert sRGB to linear for Blender Principled BSDF
        def srgb_to_lin(c):
            return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
        return (srgb_to_lin(r), srgb_to_lin(g), srgb_to_lin(b), 1.0)
    except Exception:
        return default


def make_plastic_material(name, rgba, roughness=0.34, metallic=0.0, coat=0.22, emission=0.0):
    mat = bpy.data.materials.new(name=name)
    if hasattr(mat, "use_nodes") and not mat.use_nodes:
        mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = rgba
        bsdf.inputs["Roughness"].default_value = roughness
        bsdf.inputs["Metallic"].default_value = metallic
        if "Coat Weight" in bsdf.inputs:
            bsdf.inputs["Coat Weight"].default_value = coat
        if "Coat Roughness" in bsdf.inputs:
            bsdf.inputs["Coat Roughness"].default_value = 0.18
        if "Specular IOR Level" in bsdf.inputs:
            bsdf.inputs["Specular IOR Level"].default_value = 0.52
        if emission > 0.0 and "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = rgba
            bsdf.inputs["Emission Strength"].default_value = emission
    return mat


def _infer_palette_from_text(char_data):
    """Infers sensible Roblox colors from explicit config or text prompts."""
    rb = char_data.get("roblox") or {}
    text = (
        f"{char_data.get('name', '')} "
        f"{char_data.get('role', '')} "
        f"{char_data.get('base_canonical_appearance', '')} "
        f"{char_data.get('appearance_prompt', '')}"
    ).lower()

    accent = char_data.get("color_hex") or "#2563EB"

    skin = rb.get("skin_hex") or "#F4C997"
    if not rb.get("skin_hex"):
        if any(k in text for k in ("dron", "robot", "androide", "metálic", "aluminio")):
            skin = "#94A3B8"
        elif any(k in text for k in ("hielo", "nieve", "congelad", "fantasma")):
            skin = "#BAE6FD"
        elif any(k in text for k in ("moren", "latino", "latina", "broncead")):
            skin = "#D8A175"
        elif any(k in text for k in ("oscur", "afro")):
            skin = "#8D5524"

    shirt = rb.get("shirt_hex") or ""
    if not shirt:
        if any(k in text for k in ("negro", "carbón", "oscuro", "impermeable gris")):
            shirt = "#334155"
        elif any(k in text for k in ("verde", "oliva", "militar", "bosque")):
            shirt = "#3F6212"
        elif any(k in text for k in ("rojo", "carmesí", "bombero", "dragón")):
            shirt = "#DC2626"
        elif any(k in text for k in ("amarillo", "dorado", "ámbar")):
            shirt = "#EAB308"
        elif any(k in text for k in ("morado", "violeta", "mago", "hechicero")):
            shirt = "#7C3AED"
        elif any(k in text for k in ("blanco", "nieve", "doctor", "astronauta")):
            shirt = "#E2E8F0"
        elif any(k in text for k in ("rosa", "fucsia")):
            shirt = "#EC4899"
        else:
            shirt = accent

    pants = rb.get("pants_hex") or "#1E293B"
    if not rb.get("pants_hex"):
        if "jean" in text or "mezclilla" in text or "vaquero" in text:
            pants = "#1D4ED8"
        elif "marrón" in text or "café" in text:
            pants = "#78350F"

    shoes = rb.get("shoes_hex") or "#0F172A"
    accessory = rb.get("accessory") or ""
    if not accessory:
        if any(k in text for k in ("mago", "hechicero", "brujo")):
            accessory = "wizard_hat"
        elif any(k in text for k in ("rey", "reina", "príncipe", "alcalde", "corona")):
            accessory = "crown"
        elif any(k in text for k in ("casco", "astronauta", "guerrero", "caballero")):
            accessory = "helmet"
        elif any(k in text for k in ("gorro", "frío", "hielo", "nieve", "invierno")):
            accessory = "beanie"
        elif any(k in text for k in ("gorra", "piloto", "aviador", "repartidor")):
            accessory = "cap"
        elif any(k in text for k in ("cabello negro corto", "ondulado", "mujer", "chica", "niña")):
            accessory = "hair_bob"
        elif any(k in text for k in ("gafas", "lentes", "anteojos")):
            accessory = "glasses"
        else:
            accessory = "hair_spiky"

    accessory_hex = rb.get("accessory_hex") or ""
    if not accessory_hex:
        if accessory == "crown":
            accessory_hex = "#FACC15"
        elif accessory in ("hair_bob", "hair_spiky"):
            if "rubio" in text or "dorado" in text:
                accessory_hex = "#D97706"
            elif "rojo" in text or "pelirroj" in text:
                accessory_hex = "#B91C1C"
            elif "blanco" in text or "cano" in text or "abuel" in text:
                accessory_hex = "#CBD5E1"
            elif "castaño" in text or "café" in text:
                accessory_hex = "#5C3A21"
            else:
                accessory_hex = "#18181B"
        else:
            accessory_hex = accent

    extra_prop = rb.get("back_accessory") or ""
    if not extra_prop:
        if "mochila" in text:
            extra_prop = "backpack"
        elif "capa" in text:
            extra_prop = "cape"
        elif "bufanda" in text:
            extra_prop = "scarf"

    return {
        "skin_hex": skin,
        "shirt_hex": shirt,
        "pants_hex": pants,
        "shoes_hex": shoes,
        "accessory": accessory,
        "accessory_hex": accessory_hex,
        "back_accessory": extra_prop,
        "is_drone": any(k in text for k in ("dron", "drone", "esférico")) and not rb.get("force_humanoid"),
    }


# ---------------------------------------------------------------------------
# Procedural Expressive Roblox Face Texture Generator (No external deps!)
# ---------------------------------------------------------------------------

def _draw_disk(buf, w, h, cx, cy, r, rgba):
    x0 = max(0, int(cx - r - 1))
    x1 = min(w - 1, int(cx + r + 1))
    y0 = max(0, int(cy - r - 1))
    y1 = min(h - 1, int(cy + r + 1))
    r2 = r * r
    for y in range(y0, y1 + 1):
        dy = y - cy
        for x in range(x0, x1 + 1):
            dx = x - cx
            if dx * dx + dy * dy <= r2:
                idx = (y * w + x) * 4
                buf[idx:idx + 4] = rgba


def _draw_ellipse(buf, w, h, cx, cy, rx, ry, rgba):
    x0 = max(0, int(cx - rx - 1))
    x1 = min(w - 1, int(cx + rx + 1))
    y0 = max(0, int(cy - ry - 1))
    y1 = min(h - 1, int(cy + ry + 1))
    for y in range(y0, y1 + 1):
        ny = (y - cy) / max(ry, 1e-4)
        for x in range(x0, x1 + 1):
            nx = (x - cx) / max(rx, 1e-4)
            if nx * nx + ny * ny <= 1.0:
                idx = (y * w + x) * 4
                buf[idx:idx + 4] = rgba


def _draw_line(buf, w, h, x0, y0, x1, y1, thickness, rgba):
    steps = max(int(math.hypot(x1 - x0, y1 - y0) * 1.5), 1)
    for i in range(steps + 1):
        t = i / steps
        x = x0 + (x1 - x0) * t
        y = y0 + (y1 - y0) * t
        _draw_disk(buf, w, h, x, y, thickness, rgba)


def _draw_arc(buf, w, h, cx, cy, rx, ry, start_deg, end_deg, thickness, rgba):
    steps = max(int(abs(end_deg - start_deg) * 1.2), 16)
    for i in range(steps + 1):
        ang = math.radians(start_deg + (end_deg - start_deg) * (i / steps))
        x = cx + math.cos(ang) * rx
        y = cy + math.sin(ang) * ry
        _draw_disk(buf, w, h, x, y, thickness, rgba)


def create_face_image(expression="happy", custom_face_path=None):
    if custom_face_path and os.path.isfile(custom_face_path):
        try:
            img = bpy.data.images.load(custom_face_path, check_existing=True)
            return img
        except Exception:
            pass

    expr = (expression or "happy").strip().lower()
    img_name = f"RobloxFace_{expr}"
    if img_name in bpy.data.images:
        return bpy.data.images[img_name]

    w, h = 256, 256
    buf = [0.0] * (w * h * 4)

    black = [0.02, 0.02, 0.03, 1.0]
    white = [1.0, 1.0, 1.0, 1.0]
    tongue = [0.85, 0.15, 0.20, 1.0]
    blush = [0.95, 0.35, 0.40, 0.45]
    sweat = [0.30, 0.78, 1.0, 0.90]

    # Note: Blender image pixel y=0 is bottom, y=255 is top
    eye_y = 148
    lx, rx = 92, 164

    if expr in ("scared", "surprised", "shock"):
        # Big expressive eyes with white sclera
        _draw_ellipse(buf, w, h, lx, eye_y, 20, 24, white)
        _draw_ellipse(buf, w, h, rx, eye_y, 20, 24, white)
        _draw_disk(buf, w, h, lx, eye_y, 10, black)
        _draw_disk(buf, w, h, rx, eye_y, 10, black)
        _draw_disk(buf, w, h, lx - 4, eye_y + 5, 4, white)
        _draw_disk(buf, w, h, rx - 4, eye_y + 5, 4, white)
        # Raised eyebrows
        _draw_arc(buf, w, h, lx, 184, 22, 10, 20, 160, 4.5, black)
        _draw_arc(buf, w, h, rx, 184, 22, 10, 20, 160, 4.5, black)
        if expr == "scared":
            # Open panicked mouth + sweat drop
            _draw_ellipse(buf, w, h, 128, 86, 26, 20, black)
            _draw_ellipse(buf, w, h, 128, 76, 16, 8, tongue)
            _draw_ellipse(buf, w, h, 206, 174, 8, 14, sweat)
        else:
            # 'O' surprised mouth
            _draw_ellipse(buf, w, h, 128, 88, 17, 22, black)
            _draw_ellipse(buf, w, h, 128, 78, 9, 7, tongue)

    elif expr in ("angry", "determined", "serious"):
        # Focused eyes
        _draw_ellipse(buf, w, h, lx, eye_y - 2, 13, 17, black)
        _draw_ellipse(buf, w, h, rx, eye_y - 2, 13, 17, black)
        _draw_disk(buf, w, h, lx - 4, eye_y + 5, 4.5, white)
        _draw_disk(buf, w, h, rx - 4, eye_y + 5, 4.5, white)
        # Angled fierce eyebrows
        _draw_line(buf, w, h, lx - 22, 186, lx + 20, 172, 5.5, black)
        _draw_line(buf, w, h, rx + 22, 186, rx - 20, 172, 5.5, black)
        if expr == "angry":
            _draw_arc(buf, w, h, 128, 74, 30, 18, 25, 155, 5.5, black)
        else:
            # Confident/determined smirk
            _draw_line(buf, w, h, 102, 92, 154, 96, 5.0, black)

    elif expr in ("sad", "worried"):
        _draw_ellipse(buf, w, h, lx, eye_y - 4, 13, 16, black)
        _draw_ellipse(buf, w, h, rx, eye_y - 4, 13, 16, black)
        _draw_disk(buf, w, h, lx - 3, eye_y + 2, 4.5, white)
        _draw_disk(buf, w, h, rx - 3, eye_y + 2, 4.5, white)
        # Drooping sad eyebrows
        _draw_line(buf, w, h, lx - 22, 170, lx + 18, 186, 4.5, black)
        _draw_line(buf, w, h, rx + 22, 170, rx - 18, 186, 4.5, black)
        # Frown
        _draw_arc(buf, w, h, 128, 72, 28, 16, 20, 160, 5.0, black)

    elif expr in ("talking", "excited"):
        _draw_ellipse(buf, w, h, lx, eye_y, 13, 18, black)
        _draw_ellipse(buf, w, h, rx, eye_y, 13, 18, black)
        _draw_disk(buf, w, h, lx - 4, eye_y + 6, 4.5, white)
        _draw_disk(buf, w, h, rx - 4, eye_y + 6, 4.5, white)
        _draw_arc(buf, w, h, lx, 178, 18, 8, 25, 155, 4.0, black)
        _draw_arc(buf, w, h, rx, 178, 18, 8, 25, 155, 4.0, black)
        # Open smiling talking mouth
        _draw_ellipse(buf, w, h, 128, 88, 26, 17, black)
        _draw_ellipse(buf, w, h, 128, 78, 15, 7, tongue)

    elif expr == "neutral":
        _draw_ellipse(buf, w, h, lx, eye_y, 12, 16, black)
        _draw_ellipse(buf, w, h, rx, eye_y, 12, 16, black)
        _draw_disk(buf, w, h, lx - 3, eye_y + 5, 4.0, white)
        _draw_disk(buf, w, h, rx - 3, eye_y + 5, 4.0, white)
        _draw_arc(buf, w, h, 128, 102, 26, 14, 215, 325, 4.8, black)

    else:
        # Classic joyful Roblox smile ("happy")
        _draw_ellipse(buf, w, h, lx, eye_y, 13, 19, black)
        _draw_ellipse(buf, w, h, rx, eye_y, 13, 19, black)
        _draw_disk(buf, w, h, lx - 4, eye_y + 6, 4.5, white)
        _draw_disk(buf, w, h, rx - 4, eye_y + 6, 4.5, white)
        # Subtle rosy cheeks
        _draw_ellipse(buf, w, h, 66, 118, 14, 8, blush)
        _draw_ellipse(buf, w, h, 190, 118, 14, 8, blush)
        # Classic wide smile arc
        _draw_arc(buf, w, h, 128, 112, 34, 26, 205, 335, 5.8, black)

    img = bpy.data.images.new(name=img_name, width=w, height=h, alpha=True)
    img.pixels.foreach_set(buf)
    img.pack()
    return img


def make_face_decal_material(name, expression="happy", custom_face_path=None):
    mat = bpy.data.materials.new(name=name)
    if hasattr(mat, "use_nodes") and not mat.use_nodes:
        mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = create_face_image(expression, custom_face_path)
    tex.extension = "CLIP"

    bsdf.inputs["Roughness"].default_value = 0.25
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.35

    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(tex.outputs["Alpha"], bsdf.inputs["Alpha"])
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    # Ensure alpha transparency works in EEVEE 4.0 and 4.2+
    if hasattr(mat, "blend_method"):
        mat.blend_method = "BLEND"
    if hasattr(mat, "shadow_method"):
        mat.shadow_method = "NONE"
    return mat


# ---------------------------------------------------------------------------
# Geometry Primitives
# ---------------------------------------------------------------------------

def _add_beveled_box(name, size, location, collection, material, bevel_width=0.032):
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co.x *= size[0]
        v.co.y *= size[1]
        v.co.z *= size[2]
    bmesh.ops.bevel(
        bm,
        geom=list(bm.edges),
        offset=min(bevel_width, min(size) * 0.28),
        segments=3,
        affect="EDGES",
        clamp_overlap=True,
    )
    bm.to_mesh(mesh)
    bm.free()

    for poly in mesh.polygons:
        poly.use_smooth = True

    obj = bpy.data.objects.new(name, mesh)
    obj.location = location
    obj.data.materials.append(material)
    collection.objects.link(obj)
    return obj


def _add_roblox_head(name, radius, height, location, collection, material):
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_cone(
        bm,
        cap_ends=True,
        cap_tris=False,
        segments=28,
        radius1=radius,
        radius2=radius,
        depth=height,
    )
    top_bot_edges = [
        e for e in bm.edges
        if abs(e.verts[0].co.z - e.verts[1].co.z) < 1e-4
    ]
    bmesh.ops.bevel(
        bm,
        geom=top_bot_edges,
        offset=radius * 0.34,
        segments=4,
        affect="EDGES",
        clamp_overlap=True,
    )
    bm.to_mesh(mesh)
    bm.free()

    for poly in mesh.polygons:
        poly.use_smooth = True

    obj = bpy.data.objects.new(name, mesh)
    obj.location = location
    obj.data.materials.append(material)
    collection.objects.link(obj)
    return obj


def _add_curved_face_plate(name, radius, height, location, collection, material):
    """Curved decal sheet hugging the front (-Y) of the Roblox cylinder head."""
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")

    cols = 14
    rows = 10
    arc_half = math.radians(56.0)
    r = radius + 0.005
    h_span = height * 0.84

    grid = []
    for row in range(rows + 1):
        v_frac = row / rows
        z = (v_frac - 0.5) * h_span
        row_verts = []
        for col in range(cols + 1):
            u_frac = col / cols
            # Front of character faces -Y; left-to-right from viewer's perspective is -X to +X
            ang = -arc_half + u_frac * (2.0 * arc_half)
            x = math.sin(ang) * r
            y = -math.cos(ang) * r
            row_verts.append(bm.verts.new((x, y, z)))
        grid.append(row_verts)

    for row in range(rows):
        for col in range(cols):
            v00 = grid[row][col]
            v10 = grid[row][col + 1]
            v11 = grid[row + 1][col + 1]
            v01 = grid[row + 1][col]
            face = bm.faces.new((v00, v10, v11, v01))
            face.smooth = True
            uvs = [
                (col / cols, row / rows),
                ((col + 1) / cols, row / rows),
                ((col + 1) / cols, (row + 1) / rows),
                (col / cols, (row + 1) / rows),
            ]
            for loop, uv in zip(face.loops, uvs):
                loop[uv_layer].uv = uv

    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new(name, mesh)
    obj.location = location
    obj.data.materials.append(material)
    collection.objects.link(obj)
    return obj


def _make_empty(name, location, collection, parent=None):
    emp = bpy.data.objects.new(name, None)
    emp.location = location
    collection.objects.link(emp)
    if parent:
        emp.parent = parent
    return emp


def _attach_head_accessory(acc_type, head_joint, head_center_z, col, mat, prefix):
    acc = (acc_type or "none").strip().lower()
    if acc in ("", "none"):
        return

    if acc == "cap":
        dome = _add_roblox_head(
            f"{prefix}_CapDome", 0.295, 0.22, (0, 0, head_center_z + 0.19), col, mat
        )
        dome.parent = head_joint
        visor = _add_beveled_box(
            f"{prefix}_CapVisor", (0.46, 0.30, 0.055), (0, -0.25, head_center_z + 0.11), col, mat, 0.015
        )
        visor.parent = head_joint

    elif acc == "beanie":
        dome = _add_roblox_head(
            f"{prefix}_Beanie", 0.30, 0.28, (0, 0, head_center_z + 0.20), col, mat
        )
        dome.parent = head_joint
        rim = _add_roblox_head(
            f"{prefix}_BeanieRim", 0.315, 0.10, (0, 0, head_center_z + 0.12), col, mat
        )
        rim.parent = head_joint
        pom = _add_beveled_box(
            f"{prefix}_BeaniePom", (0.14, 0.14, 0.14), (0, 0, head_center_z + 0.38), col, mat, 0.05
        )
        pom.parent = head_joint

    elif acc == "wizard_hat":
        brim = _add_roblox_head(
            f"{prefix}_WizBrim", 0.48, 0.06, (0, 0, head_center_z + 0.23), col, mat
        )
        brim.parent = head_joint
        mesh = bpy.data.meshes.new(f"{prefix}_WizCone")
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, segments=16, radius1=0.28, radius2=0.03, depth=0.62)
        bm.to_mesh(mesh)
        bm.free()
        for p in mesh.polygons:
            p.use_smooth = True
        cone = bpy.data.objects.new(f"{prefix}_WizCone", mesh)
        cone.location = (0, 0.02, head_center_z + 0.54)
        cone.rotation_euler = (math.radians(-8), 0, 0)
        cone.data.materials.append(mat)
        col.objects.link(cone)
        cone.parent = head_joint

    elif acc == "crown":
        gold = make_plastic_material(f"{prefix}_CrownGold", hex_to_rgba("#FACC15"), roughness=0.22, metallic=0.75)
        band = _add_roblox_head(
            f"{prefix}_CrownBand", 0.29, 0.12, (0, 0, head_center_z + 0.24), col, gold
        )
        band.parent = head_joint
        for i in range(6):
            ang = i * (math.pi * 2 / 6)
            spike = _add_beveled_box(
                f"{prefix}_CrownSpike_{i}",
                (0.08, 0.08, 0.14),
                (math.sin(ang) * 0.24, math.cos(ang) * 0.24, head_center_z + 0.34),
                col,
                gold,
                0.015,
            )
            spike.parent = head_joint

    elif acc == "helmet":
        shell = _add_roblox_head(
            f"{prefix}_Helmet", 0.33, 0.44, (0, 0.02, head_center_z + 0.08), col, mat
        )
        shell.parent = head_joint
        visor_mat = make_plastic_material(f"{prefix}_Visor", hex_to_rgba("#38BDF8"), roughness=0.12, metallic=0.25, emission=0.35)
        visor = _add_beveled_box(
            f"{prefix}_HelmetVisor", (0.48, 0.12, 0.16), (0, -0.30, head_center_z + 0.04), col, visor_mat, 0.02
        )
        visor.parent = head_joint

    elif acc == "hair_bob":
        top = _add_beveled_box(
            f"{prefix}_HairTop", (0.60, 0.58, 0.22), (0, 0.02, head_center_z + 0.21), col, mat, 0.06
        )
        top.parent = head_joint
        back = _add_beveled_box(
            f"{prefix}_HairBack", (0.60, 0.24, 0.54), (0, 0.21, head_center_z + 0.02), col, mat, 0.05
        )
        back.parent = head_joint
        for side, sx in (("L", -0.27), ("R", 0.27)):
            lock = _add_beveled_box(
                f"{prefix}_HairSide_{side}", (0.12, 0.36, 0.48), (sx, 0.06, head_center_z + 0.01), col, mat, 0.03
            )
            lock.parent = head_joint

    elif acc == "hair_spiky":
        top = _add_beveled_box(
            f"{prefix}_HairBase", (0.58, 0.56, 0.18), (0, 0.02, head_center_z + 0.22), col, mat, 0.05
        )
        top.parent = head_joint
        for idx, (ox, oy, oz, rot) in enumerate([
            (-0.14, -0.10, 0.34, (0.3, -0.2, 0.1)),
            (0.0, -0.14, 0.36, (0.4, 0.0, 0.0)),
            (0.15, -0.08, 0.33, (0.25, 0.25, -0.1)),
            (-0.08, 0.12, 0.34, (-0.3, -0.15, 0.0)),
            (0.10, 0.12, 0.33, (-0.25, 0.15, 0.0)),
        ]):
            spike = _add_beveled_box(
                f"{prefix}_HairSpike_{idx}", (0.16, 0.16, 0.18), (ox, oy, head_center_z + oz), col, mat, 0.04
            )
            spike.rotation_euler = rot
            spike.parent = head_joint

    elif acc == "glasses":
        frame_mat = make_plastic_material(f"{prefix}_GlassesFrame", hex_to_rgba("#111827"), roughness=0.25, metallic=0.6)
        for side, sx in (("L", -0.11), ("R", 0.11)):
            lens = _add_beveled_box(
                f"{prefix}_Glass_{side}", (0.16, 0.04, 0.11), (sx, -0.29, head_center_z + 0.03), col, frame_mat, 0.01
            )
            lens.parent = head_joint
        bridge = _add_beveled_box(
            f"{prefix}_GlassBridge", (0.10, 0.035, 0.03), (0, -0.29, head_center_z + 0.04), col, frame_mat, 0.006
        )
        bridge.parent = head_joint


def _attach_back_accessory(back_type, torso_joint, col, mat, prefix):
    bt = (back_type or "none").strip().lower()
    if bt == "backpack":
        pack = _add_beveled_box(
            f"{prefix}_Backpack", (0.44, 0.22, 0.50), (0, 0.25, 0.37), col, mat, 0.04
        )
        pack.parent = torso_joint
    elif bt == "cape":
        cape = _add_beveled_box(
            f"{prefix}_Cape", (0.58, 0.05, 0.96), (0, 0.20, 0.24), col, mat, 0.015
        )
        cape.rotation_euler = (math.radians(9), 0, 0)
        cape.parent = torso_joint
    elif bt == "scarf":
        scarf = _add_beveled_box(
            f"{prefix}_Scarf", (0.56, 0.38, 0.12), (0, 0.0, 0.72), col, mat, 0.035
        )
        scarf.parent = torso_joint
        tail = _add_beveled_box(
            f"{prefix}_ScarfTail", (0.14, 0.08, 0.38), (0.16, -0.18, 0.52), col, mat, 0.02
        )
        tail.parent = torso_joint


# ---------------------------------------------------------------------------
# Public Character Builder
# ---------------------------------------------------------------------------

def build_roblox_character(char_data, collection, location=(0.0, 0.0, 0.0), rotation_z=0.0, expression="happy"):
    """
    Creates a modular Roblox-style character rig or imports custom asset_path.
    Returns dict with joint references for animation.
    """
    name = char_data.get("name") or "Personaje"
    safe_prefix = "".join(c if c.isalnum() else "_" for c in name)[:24] or "Char"
    rb = char_data.get("roblox") or {}
    asset_path = rb.get("asset_path") or char_data.get("asset_path") or ""

    # 1. Optional custom .blend / .glb override
    if asset_path and os.path.isfile(asset_path):
        root = _make_empty(f"{safe_prefix}_Root", location, collection)
        root.rotation_euler = (0.0, 0.0, rotation_z)
        ext = os.path.splitext(asset_path)[1].lower()
        before = set(bpy.data.objects)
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
            imported = [o for o in bpy.data.objects if o not in before]
            for obj in imported:
                if obj.parent is None:
                    obj.parent = root
            if imported:
                return {
                    "name": name,
                    "root": root,
                    "is_custom": True,
                    "is_drone": False,
                    "head_world_z": 1.75,
                }
        except Exception as exc:
            print(f"[StoryFrame Blender] Custom asset import failed for {name}: {exc}")

    # 2. Procedural Roblox R6 Character (or Floating Sci-Fi Drone)
    palette = _infer_palette_from_text(char_data)
    root = _make_empty(f"{safe_prefix}_Root", location, collection)
    root.rotation_euler = (0.0, 0.0, rotation_z)

    if palette["is_drone"]:
        body_mat = make_plastic_material(f"{safe_prefix}_Metal", hex_to_rgba("#64748B"), roughness=0.28, metallic=0.65)
        eye_mat = make_plastic_material(f"{safe_prefix}_EyeGlow", hex_to_rgba("#06B6D4"), roughness=0.1, emission=4.0)
        body = _make_empty(f"{safe_prefix}_DroneBody", (0, 0, 1.95), collection, root)
        shell = _add_roblox_head(f"{safe_prefix}_Shell", 0.36, 0.24, (0, 0, 0), collection, body_mat)
        shell.parent = body
        eye = _add_beveled_box(f"{safe_prefix}_Eye", (0.18, 0.14, 0.12), (0, -0.34, 0), collection, eye_mat, 0.03)
        eye.parent = body
        for side, sx in (("L", -0.44), ("R", 0.44)):
            rotor = _add_beveled_box(f"{safe_prefix}_Rotor_{side}", (0.18, 0.18, 0.08), (sx, 0, 0.04), collection, body_mat, 0.02)
            rotor.parent = body
        return {
            "name": name,
            "root": root,
            "hips": body,
            "torso": body,
            "head": body,
            "is_drone": True,
            "is_custom": False,
            "head_world_z": 1.95,
        }

    skin_mat = make_plastic_material(f"{safe_prefix}_Skin", hex_to_rgba(palette["skin_hex"]), roughness=0.35, coat=0.18)
    shirt_mat = make_plastic_material(f"{safe_prefix}_Shirt", hex_to_rgba(palette["shirt_hex"]), roughness=0.38, coat=0.15)
    pants_mat = make_plastic_material(f"{safe_prefix}_Pants", hex_to_rgba(palette["pants_hex"]), roughness=0.42, coat=0.10)
    shoes_mat = make_plastic_material(f"{safe_prefix}_Shoes", hex_to_rgba(palette["shoes_hex"]), roughness=0.30, coat=0.20)
    acc_mat = make_plastic_material(f"{safe_prefix}_Acc", hex_to_rgba(palette["accessory_hex"]), roughness=0.32, coat=0.25)

    # Joint hierarchy (feet rest at Z = 0.0)
    hips = _make_empty(f"{safe_prefix}_Hips", (0.0, 0.0, 0.78), collection, root)
    torso = _make_empty(f"{safe_prefix}_TorsoJoint", (0.0, 0.0, 0.0), collection, hips)
    head_joint = _make_empty(f"{safe_prefix}_HeadJoint", (0.0, 0.0, 0.73), collection, torso)
    arm_l_joint = _make_empty(f"{safe_prefix}_ArmLJoint", (-0.42, 0.0, 0.66), collection, torso)
    arm_r_joint = _make_empty(f"{safe_prefix}_ArmRJoint", (0.42, 0.0, 0.66), collection, torso)
    leg_l_joint = _make_empty(f"{safe_prefix}_LegLJoint", (-0.15, 0.0, 0.0), collection, hips)
    leg_r_joint = _make_empty(f"{safe_prefix}_LegRJoint", (0.15, 0.0, 0.0), collection, hips)

    # Torso mesh
    torso_mesh = _add_beveled_box(f"{safe_prefix}_Torso", (0.58, 0.30, 0.74), (0, 0, 0.37), collection, shirt_mat)
    torso_mesh.parent = torso

    # Arms (sleeve upper + skin hand lower)
    for side, joint in (("L", arm_l_joint), ("R", arm_r_joint)):
        arm_upper = _add_beveled_box(f"{safe_prefix}_ArmUpper_{side}", (0.22, 0.24, 0.44), (0, 0, -0.20), collection, shirt_mat, 0.03)
        arm_upper.parent = joint
        hand = _add_beveled_box(f"{safe_prefix}_Hand_{side}", (0.21, 0.23, 0.28), (0, 0, -0.54), collection, skin_mat, 0.03)
        hand.parent = joint

    # Legs (pants + shoes)
    for side, joint in (("L", leg_l_joint), ("R", leg_r_joint)):
        leg = _add_beveled_box(f"{safe_prefix}_Leg_{side}", (0.25, 0.27, 0.62), (0, 0, -0.31), collection, pants_mat, 0.03)
        leg.parent = joint
        shoe = _add_beveled_box(f"{safe_prefix}_Shoe_{side}", (0.26, 0.31, 0.16), (0, -0.02, -0.70), collection, shoes_mat, 0.025)
        shoe.parent = joint

    # Head + Expressive Face Decal
    head_center_z = 0.24
    head_mesh = _add_roblox_head(f"{safe_prefix}_Head", 0.275, 0.50, (0, 0, head_center_z), collection, skin_mat)
    head_mesh.parent = head_joint

    custom_face_path = rb.get("face_image_path") or None
    face_mat = make_face_decal_material(f"{safe_prefix}_FaceMat", expression=expression, custom_face_path=custom_face_path)
    face_plate = _add_curved_face_plate(f"{safe_prefix}_Face", 0.275, 0.50, (0, 0, head_center_z), collection, face_mat)
    face_plate.parent = head_joint

    # Head & Back Accessories
    _attach_head_accessory(palette["accessory"], head_joint, head_center_z, collection, acc_mat, safe_prefix)
    _attach_back_accessory(palette["back_accessory"], torso, collection, acc_mat, safe_prefix)

    return {
        "name": name,
        "root": root,
        "hips": hips,
        "torso": torso,
        "head": head_joint,
        "arm_l": arm_l_joint,
        "arm_r": arm_r_joint,
        "leg_l": leg_l_joint,
        "leg_r": leg_r_joint,
        "is_drone": False,
        "is_custom": False,
        "head_world_z": 1.80,
    }


# ---------------------------------------------------------------------------
# Procedural Roblox Animator
# ---------------------------------------------------------------------------

def _key(obj, data_path, frame):
    obj.keyframe_insert(data_path=data_path, frame=frame)


def animate_roblox_character(rig, action, frame_start, frame_end, fps=30, start_pos=None, end_pos=None):
    """Applies clean stylized Roblox keyframe animation across [frame_start, frame_end]."""
    act = (action or "idle").strip().lower()
    root = rig["root"]

    if start_pos is not None:
        root.location = Vector(start_pos)
        _key(root, "location", frame_start)
    if end_pos is not None:
        root.location = Vector(end_pos)
        _key(root, "location", frame_end)
        # Restore to start_pos for initial pose calculation
        if start_pos is not None:
            root.location = Vector(start_pos)

    if rig.get("is_custom"):
        return

    total_frames = max(1, frame_end - frame_start)
    step = max(2, int(fps / 6))  # ~5-6 keyframes per second for crisp stylized motion
    frames = list(range(frame_start, frame_end + 1, step))
    if frames[-1] != frame_end:
        frames.append(frame_end)

    if rig.get("is_drone"):
        hips = rig["hips"]
        for f in frames:
            t = (f - frame_start) / max(fps, 1)
            hips.location.z = 1.95 + math.sin(t * 2.8) * 0.14
            hips.rotation_euler = (math.sin(t * 1.6) * 0.08, math.cos(t * 1.3) * 0.08, math.sin(t * 0.9) * 0.25)
            _key(hips, "location", f)
            _key(hips, "rotation_euler", f)
        return

    hips = rig["hips"]
    torso = rig["torso"]
    head = rig["head"]
    arm_l = rig["arm_l"]
    arm_r = rig["arm_r"]
    leg_l = rig["leg_l"]
    leg_r = rig["leg_r"]

    for f in frames:
        t = (f - frame_start) / max(fps, 1)
        u = (f - frame_start) / total_frames

        # Defaults
        hip_z = 0.78
        torso_rot = [0.0, 0.0, 0.0]
        head_rot = [0.0, 0.0, 0.0]
        arm_l_rot = [0.0, 0.06, 0.0]
        arm_r_rot = [0.0, -0.06, 0.0]
        leg_l_rot = [0.0, 0.0, 0.0]
        leg_r_rot = [0.0, 0.0, 0.0]

        if act == "walk":
            phase = t * 6.5
            swing = math.sin(phase) * 0.58
            hip_z = 0.78 + abs(math.cos(phase)) * 0.055
            torso_rot[0] = 0.06
            head_rot[2] = math.sin(phase * 0.5) * 0.08
            arm_l_rot[0] = swing
            arm_r_rot[0] = -swing
            leg_l_rot[0] = -swing
            leg_r_rot[0] = swing

        elif act == "run":
            phase = t * 11.5
            swing = math.sin(phase) * 0.95
            hip_z = 0.78 + abs(math.cos(phase)) * 0.11
            torso_rot[0] = 0.24
            head_rot[0] = -0.14
            arm_l_rot[0] = swing
            arm_r_rot[0] = -swing
            leg_l_rot[0] = -swing
            leg_r_rot[0] = swing

        elif act == "talk":
            hip_z = 0.78 + math.sin(t * 5.0) * 0.025
            torso_rot[2] = math.sin(t * 2.2) * 0.09
            head_rot[0] = math.sin(t * 6.2) * 0.10
            head_rot[2] = math.sin(t * 2.6) * 0.16
            arm_l_rot = [0.55 + math.sin(t * 5.5) * 0.32, 0.18, 0.15]
            arm_r_rot = [0.65 + math.cos(t * 6.0) * 0.35, -0.18, -0.15]

        elif act == "scared":
            jitter = math.sin(t * 26.0) * 0.06
            hip_z = 0.72 + abs(math.sin(t * 14.0)) * 0.04
            torso_rot = [-0.14, jitter, 0.0]
            head_rot = [-0.10, 0.0, jitter * 1.8]
            arm_l_rot = [2.35 + jitter, 0.32, -0.25]
            arm_r_rot = [2.35 - jitter, -0.32, 0.25]
            leg_l_rot[0] = -0.18
            leg_r_rot[0] = 0.18

        elif act == "jump":
            cycle = (t * 1.4) % 1.0
            if cycle < 0.2:
                hip_z = 0.66
                torso_rot[0] = 0.20
            elif cycle < 0.75:
                air = math.sin(((cycle - 0.2) / 0.55) * math.pi)
                hip_z = 0.78 + air * 0.72
                arm_l_rot = [2.5 * air, 0.28, 0.0]
                arm_r_rot = [2.5 * air, -0.28, 0.0]
                leg_l_rot[0] = 0.35 * air
                leg_r_rot[0] = -0.25 * air
            else:
                hip_z = 0.74

        elif act == "point":
            hip_z = 0.78 + math.sin(t * 2.5) * 0.02
            torso_rot = [0.10, 0.0, -0.18]
            head_rot = [0.0, 0.0, 0.14]
            arm_r_rot = [1.48 + math.sin(t * 4.0) * 0.08, -0.12, 0.0]
            arm_l_rot = [-0.15, 0.12, 0.0]

        elif act == "celebrate":
            phase = t * 8.0
            hip_z = 0.78 + abs(math.sin(phase)) * 0.24
            arm_l_rot = [2.75 + math.sin(phase) * 0.25, 0.35, 0.0]
            arm_r_rot = [2.75 + math.cos(phase) * 0.25, -0.35, 0.0]
            head_rot[2] = math.sin(phase * 0.5) * 0.20

        elif act == "wave":
            hip_z = 0.78 + math.sin(t * 3.0) * 0.02
            head_rot[2] = 0.12
            arm_r_rot = [2.45, -0.35 + math.sin(t * 9.0) * 0.32, 0.0]

        elif act == "sit":
            hip_z = 0.50
            torso_rot[0] = -0.06
            leg_l_rot[0] = 1.45
            leg_r_rot[0] = 1.45
            arm_l_rot[0] = 0.35
            arm_r_rot[0] = 0.35

        else:
            # Idle
            hip_z = 0.78 + math.sin(t * 2.4) * 0.02
            torso_rot[2] = math.sin(t * 1.1) * 0.05
            head_rot[2] = math.sin(t * 1.4 + u) * 0.14
            arm_l_rot = [math.sin(t * 2.0) * 0.08, 0.08, 0.0]
            arm_r_rot = [-math.sin(t * 2.0) * 0.08, -0.08, 0.0]

        hips.location.z = hip_z
        torso.rotation_euler = Euler(torso_rot, "XYZ")
        head.rotation_euler = Euler(head_rot, "XYZ")
        arm_l.rotation_euler = Euler(arm_l_rot, "XYZ")
        arm_r.rotation_euler = Euler(arm_r_rot, "XYZ")
        leg_l.rotation_euler = Euler(leg_l_rot, "XYZ")
        leg_r.rotation_euler = Euler(leg_r_rot, "XYZ")

        for obj in (hips,):
            _key(obj, "location", f)
        for obj in (torso, head, arm_l, arm_r, leg_l, leg_r):
            _key(obj, "rotation_euler", f)
