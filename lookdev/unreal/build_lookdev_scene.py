"""Rebuild the Godot look-development scene in Unreal Engine 5 (5.4 or later).

Untested: written without access to Unreal. Expect to fix small API
differences; every step prints what it did, and failures are reported, not fatal.

How to run:
  1. Make a new Blank project (Games > Blank, Blueprint, no starter content).
  2. Enable the "Python Editor Script Plugin" (Edit > Plugins) and restart.
  3. Copy this folder (build_lookdev_scene.py and scene.json) somewhere local.
  4. Window > Output Log, switch the input box from "Cmd" to "Python", and run:
         exec(open(r"C:/path/to/build_lookdev_scene.py").read())
     It creates /Game/Lookdev/Lookdev (a new level), the materials and the scene.
  5. Pilot the camera "Cam_day" or "Cam_street" (right-click it in the
     Outliner > Pilot). Call set_time("night") in the Python console for the
     candle-lit version, set_time("day") to go back.

The materials here are flat colours, to compare lighting fairly with the
Godot "flat" and "pbr" renders. Unreal's strength is materials: swap in
Megascans surfaces (free on Fab) for plaster, brick, wood, marble and
tiles to see what it can really do. Toon shading is not included: in Unreal
it needs a post-process or Substrate material, which is a project of its own.

Coordinates: scene.json is Godot's (metres, Y up, right-handed). Unreal is
centimetres, Z up, left-handed; swapping Y and Z converts between them.
"""

import json
import math
import os

import unreal

HERE = os.path.dirname(os.path.abspath(__file__)) if "__file__" in globals() else os.getcwd()
SCENE = os.path.join(HERE, "scene.json")
FOLDER = "/Game/Lookdev"

ROUGH_METAL = {
    "marble": (0.15, 0.0), "delft": (0.12, 0.0), "brass": (0.25, 1.0), "gilt": (0.35, 1.0),
    "ebony": (0.3, 0.0), "wood": (0.55, 0.0), "planks": (0.7, 0.0), "cream": (0.6, 0.0),
    "green_paint": (0.5, 0.0), "wax": (0.4, 0.0), "water": (0.04, 0.0), "glass": (0.05, 0.0),
}

shapes = {
    "box": "/Engine/BasicShapes/Cube.Cube",
    "quad": "/Engine/BasicShapes/Plane.Plane",
    "plane": "/Engine/BasicShapes/Plane.Plane",
    "sphere": "/Engine/BasicShapes/Sphere.Sphere",
    "cylinder": "/Engine/BasicShapes/Cylinder.Cylinder",
}

actors = unreal.get_editor_subsystem(unreal.EditorActorSubsystem)
levels = unreal.get_editor_subsystem(unreal.LevelEditorSubsystem)
assets = unreal.AssetToolsHelpers.get_asset_tools()
mel = unreal.MaterialEditingLibrary


def ue_vec(v, scale=100.0):
    """Godot (x, y, z) in metres -> Unreal (x, z, y) in centimetres."""
    return unreal.Vector(v[0] * scale, v[2] * scale, v[1] * scale)


def mat_mul(a, b):
    return [[sum(a[i][k] * b[k][j] for k in range(3)) for j in range(3)] for i in range(3)]


SWAP = [[1, 0, 0], [0, 0, 1], [0, 1, 0]]
RX_M90 = [[1, 0, 0], [0, 0, 1], [0, -1, 0]]  # turns a +Z-facing plane to face +Y


def to_rotator(m):
    """Rotation matrix (acting on column vectors) -> unreal.Rotator, via a quaternion."""
    tr = m[0][0] + m[1][1] + m[2][2]
    if tr > 0:
        s = math.sqrt(tr + 1.0) * 2
        w, x, y, z = 0.25 * s, (m[2][1] - m[1][2]) / s, (m[0][2] - m[2][0]) / s, (m[1][0] - m[0][1]) / s
    elif m[0][0] > m[1][1] and m[0][0] > m[2][2]:
        s = math.sqrt(1.0 + m[0][0] - m[1][1] - m[2][2]) * 2
        w, x, y, z = (m[2][1] - m[1][2]) / s, 0.25 * s, (m[0][1] + m[1][0]) / s, (m[0][2] + m[2][0]) / s
    elif m[1][1] > m[2][2]:
        s = math.sqrt(1.0 + m[1][1] - m[0][0] - m[2][2]) * 2
        w, x, y, z = (m[0][2] - m[2][0]) / s, (m[0][1] + m[1][0]) / s, 0.25 * s, (m[1][2] + m[2][1]) / s
    else:
        s = math.sqrt(1.0 + m[2][2] - m[0][0] - m[1][1]) * 2
        w, x, y, z = (m[1][0] - m[0][1]) / s, (m[0][2] + m[2][0]) / s, (m[1][2] + m[2][1]) / s, 0.25 * s
    return unreal.Quat(x, y, z, w).rotator()


def look_rotator(frm, to):
    d = [to[i] - frm[i] for i in range(3)]
    horiz = math.hypot(d[0], d[1])
    return unreal.Rotator(roll=0.0, pitch=math.degrees(math.atan2(d[2], horiz)), yaw=math.degrees(math.atan2(d[1], d[0])))


def base_materials():
    """One opaque and one translucent parent material with colour/roughness/metal/emissive parameters."""
    out = {}
    for name, translucent in (("M_LookOpaque", False), ("M_LookGlass", True)):
        path = FOLDER + "/" + name
        if unreal.EditorAssetLibrary.does_asset_exist(path):
            out[translucent] = unreal.EditorAssetLibrary.load_asset(path)
            continue
        m = assets.create_asset(name, FOLDER, unreal.Material, unreal.MaterialFactoryNew())
        col = mel.create_material_expression(m, unreal.MaterialExpressionVectorParameter, -600, 0)
        col.set_editor_property("parameter_name", "BaseColor")
        rough = mel.create_material_expression(m, unreal.MaterialExpressionScalarParameter, -600, 200)
        rough.set_editor_property("parameter_name", "Roughness")
        metal = mel.create_material_expression(m, unreal.MaterialExpressionScalarParameter, -600, 300)
        metal.set_editor_property("parameter_name", "Metallic")
        emis = mel.create_material_expression(m, unreal.MaterialExpressionScalarParameter, -600, 400)
        emis.set_editor_property("parameter_name", "Emissive")
        mul = mel.create_material_expression(m, unreal.MaterialExpressionMultiply, -300, 400)
        mel.connect_material_expressions(col, "", mul, "A")
        mel.connect_material_expressions(emis, "", mul, "B")
        mel.connect_material_property(col, "", unreal.MaterialProperty.MP_BASE_COLOR)
        mel.connect_material_property(rough, "", unreal.MaterialProperty.MP_ROUGHNESS)
        mel.connect_material_property(metal, "", unreal.MaterialProperty.MP_METALLIC)
        mel.connect_material_property(mul, "", unreal.MaterialProperty.MP_EMISSIVE_COLOR)
        if translucent:
            m.set_editor_property("blend_mode", unreal.BlendMode.BLEND_TRANSLUCENT)
            op = mel.create_material_expression(m, unreal.MaterialExpressionScalarParameter, -600, 500)
            op.set_editor_property("parameter_name", "Opacity")
            mel.connect_material_property(op, "", unreal.MaterialProperty.MP_OPACITY)
        mel.recompile_material(m)
        out[translucent] = m
    return out


def make_instances(palette):
    parents = base_materials()
    out = {}
    for name, rgb in palette.items():
        path = "%s/MI_%s" % (FOLDER, name)
        if unreal.EditorAssetLibrary.does_asset_exist(path):
            out[name] = unreal.EditorAssetLibrary.load_asset(path)
            continue
        mi = assets.create_asset("MI_" + name, FOLDER, unreal.MaterialInstanceConstant, unreal.MaterialInstanceConstantFactoryNew())
        mel.set_material_instance_parent(mi, parents[name == "glass"])
        mel.set_material_instance_vector_parameter_value(mi, "BaseColor", unreal.LinearColor(rgb[0], rgb[1], rgb[2], 1.0))
        r, m = ROUGH_METAL.get(name, (0.85, 0.0))
        mel.set_material_instance_scalar_parameter_value(mi, "Roughness", r)
        mel.set_material_instance_scalar_parameter_value(mi, "Metallic", m)
        mel.set_material_instance_scalar_parameter_value(mi, "Emissive", 20.0 if name == "flame" else 0.0)
        if name == "glass":
            mel.set_material_instance_scalar_parameter_value(mi, "Opacity", 0.2)
        out[name] = mi
    return out


def spawn_mesh(item, mats, meshes):
    b = item["basis"]  # Godot basis columns: x axis, y axis, z axis
    g = [[b[0], b[3], b[6]], [b[1], b[4], b[7]], [b[2], b[5], b[8]]]
    m = mat_mul(mat_mul(SWAP, g), SWAP)
    shape = item["shape"]
    s = item["size"]
    if shape == "box":
        scale = unreal.Vector(s[0], s[2], s[1])
    elif shape == "quad":
        m = mat_mul(m, RX_M90)
        scale = unreal.Vector(s[0], s[1], 1.0)
    elif shape == "plane":
        scale = unreal.Vector(s[0], s[1], 1.0)
    elif shape == "sphere":
        scale = unreal.Vector(s[0] * 2, s[0] * 2, s[1])
    else:  # cylinder
        scale = unreal.Vector(s[0] * 2, s[0] * 2, s[1])
    loc = ue_vec(item["origin"])
    a = actors.spawn_actor_from_class(unreal.StaticMeshActor, loc, to_rotator(m))
    a.set_actor_scale3d(scale)
    comp = a.static_mesh_component
    comp.set_static_mesh(meshes[shape])
    mat = mats.get(item["material"])
    if mat:
        comp.set_material(0, mat)
    if not item.get("shadow", True):
        comp.set_cast_shadow(False)
    a.set_folder_path("Lookdev/Meshes")
    return a


_candles = []
_sun = None
_sky = None


def set_time(which="day"):
    """Switch between daylight and candle light."""
    if _sun:
        _sun.light_component.set_visibility(which == "day")
    for c in _candles:
        c.light_component.set_visibility(which == "night")
    if _sky:
        _sky.light_component.set_intensity(1.0 if which == "day" else 0.05)
    print("time:", which)


def build():
    global _sun, _sky
    with open(SCENE) as f:
        data = json.load(f)
    levels.new_level(FOLDER + "/Lookdev")
    mats = make_instances(data["palette"])
    meshes = {k: unreal.EditorAssetLibrary.load_asset(v) for k, v in shapes.items()}
    n = 0
    for item in data["meshes"]:
        try:
            spawn_mesh(item, mats, meshes)
            n += 1
        except Exception as e:  # keep going; report what failed
            print("mesh failed:", item.get("shape"), item.get("material"), e)
    print("spawned %d meshes" % n)

    # Sun, sky and atmosphere: Lumen picks these up for GI and reflections.
    d = data["sun_direction"]
    sd = [d[0], d[2], d[1]]
    _sun = actors.spawn_actor_from_class(unreal.DirectionalLight, unreal.Vector(0, 0, 1000), look_rotator([0, 0, 0], sd))
    lc = _sun.light_component
    lc.set_intensity(10.0)
    lc.set_light_color(unreal.LinearColor(1.0, 0.93, 0.8, 1.0))
    lc.set_editor_property("atmosphere_sun_light", True)
    lc.set_editor_property("cast_shadows", True)
    actors.spawn_actor_from_class(unreal.SkyAtmosphere, unreal.Vector(0, 0, 0))
    _sky = actors.spawn_actor_from_class(unreal.SkyLight, unreal.Vector(0, 0, 500))
    _sky.light_component.set_editor_property("real_time_capture", True)
    _sky.light_component.set_editor_property("mobility", unreal.ComponentMobility.MOVABLE)
    fog = actors.spawn_actor_from_class(unreal.ExponentialHeightFog, unreal.Vector(0, 0, 0))
    fc = fog.get_component_by_class(unreal.ExponentialHeightFogComponent)
    fc.set_editor_property("fog_density", 0.002)
    fc.set_editor_property("volumetric_fog", True)
    try:
        rf = data["room_fog"]
        lf = actors.spawn_actor_from_class(unreal.LocalFogVolume, ue_vec(rf["centre"]))
        lf.set_actor_scale3d(unreal.Vector(rf["size"][0] / 2, rf["size"][2] / 2, rf["size"][1] / 2))
    except Exception as e:
        print("local fog volume skipped:", e)

    # Post-process: Lumen GI and reflections, fixed exposure for fair comparison.
    pp = actors.spawn_actor_from_class(unreal.PostProcessVolume, unreal.Vector(0, 0, 0))
    pp.set_editor_property("unbound", True)
    st = pp.get_editor_property("settings")
    try:
        st.set_editor_property("override_dynamic_global_illumination_method", True)
        st.set_editor_property("dynamic_global_illumination_method", unreal.DynamicGlobalIlluminationMethod.LUMEN)
        st.set_editor_property("override_reflection_method", True)
        st.set_editor_property("reflection_method", unreal.ReflectionMethod.LUMEN)
    except Exception as e:
        print("post-process GI settings skipped:", e)
    pp.set_editor_property("settings", st)

    # Candles (off until set_time("night")).
    for c in data["candles"]:
        p = actors.spawn_actor_from_class(unreal.PointLight, ue_vec(c["position"]))
        plc = p.light_component
        plc.set_intensity(8.0)
        plc.set_light_color(unreal.LinearColor(c["color"][0], c["color"][1], c["color"][2], 1.0))
        plc.set_editor_property("attenuation_radius", c["range"] * 100.0)
        plc.set_visibility(False)
        _candles.append(p)

    for name, cam in data["cameras"].items():
        frm = [cam["position"][0], cam["position"][2], cam["position"][1]]
        to = [cam["target"][0], cam["target"][2], cam["target"][1]]
        a = actors.spawn_actor_from_class(unreal.CineCameraActor, ue_vec(cam["position"]), look_rotator(frm, to))
        a.set_actor_label("Cam_" + name)
    print("Lookdev scene built. Pilot Cam_day or Cam_street; set_time('night') for candles.")


build()
