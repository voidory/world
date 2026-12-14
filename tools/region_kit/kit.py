"""Shared helpers for the region's buildings, built in Blender from code.

    blender -b -P tools/region_kit/build.py -- [name ...]

Conventions (as tools/props): metres; Blender Z-up, turned Y-up on export;
the front faces Blender +Y (Godot -Z); origin on the ground at the centre of
the footprint, matching RegionModels.SIZES.

Unlike the furniture, the region's models carry no materials: each part's
colour (sRGB) goes into the vertex colour, and its alpha names the surface
for the models shader (assets/shaders/models.gdshader), which draws the
detail in world space. The alpha is a surface kind in eighths: 1 plain,
7/8 dressed stone, 6/8 brick, 5/8 roof tiles, 4/8 thatch, 3/8 leaded
glass, 2/8 boards, 1/8 slate, 0 leaves.
"""

import math

import bmesh
import bpy
from mathutils import Vector

PLAIN, STONE, BRICK, TILES, THATCH, GLASS, BOARDS, SLATE, LEAVES = 1.0, 0.875, 0.75, 0.625, 0.5, 0.375, 0.25, 0.125, 0.0

# name: (sRGB colour, surface)
SURFACES = {
    "brick": ((0.6, 0.29, 0.21), BRICK),
    "brick_dark": ((0.42, 0.22, 0.17), BRICK),
    "thatch": ((0.6, 0.5, 0.31), THATCH),
    "thatch_old": ((0.44, 0.4, 0.31), THATCH),
    "limewash": ((0.86, 0.84, 0.77), BRICK),
    "soil": ((0.3, 0.23, 0.17), PLAIN),
    "shell": ((0.84, 0.81, 0.72), PLAIN),
    "box": ((0.2, 0.33, 0.18), LEAVES),
    "hornbeam": ((0.26, 0.38, 0.2), LEAVES),
    "flowers": ((0.75, 0.45, 0.5), PLAIN),
    "net": ((0.24, 0.22, 0.2), PLAIN),
    "ridge": ((0.36, 0.31, 0.25), PLAIN),
    "tar": ((0.17, 0.17, 0.16), BOARDS),
    "green": ((0.18, 0.33, 0.25), BOARDS),
    "green_plain": ((0.18, 0.33, 0.25), PLAIN),
    "brick_buff": ((0.76, 0.63, 0.43), BRICK),
    "tiles": ((0.62, 0.3, 0.19), TILES),
    "tiles_blue": ((0.25, 0.28, 0.31), TILES),
    "frame": ((0.9, 0.87, 0.78), PLAIN),
    "glass": ((0.1, 0.13, 0.16), GLASS),
    "stone": ((0.74, 0.71, 0.64), STONE),
    "stone_trim": ((0.8, 0.77, 0.7), PLAIN),
    "oxblood": ((0.4, 0.13, 0.1), BOARDS),
    "copper": ((0.72, 0.46, 0.26), PLAIN),
    "logs": ((0.5, 0.38, 0.26), PLAIN),
    "stone_dark": ((0.58, 0.56, 0.52), STONE),
    "slate": ((0.3, 0.32, 0.36), SLATE),
    "copper_green": ((0.38, 0.6, 0.52), PLAIN),
    "gilt": ((0.8, 0.62, 0.25), PLAIN),
    "canvas": ((0.86, 0.82, 0.72), PLAIN),
    "dark": ((0.08, 0.08, 0.09), PLAIN),
    "bark": ((0.33, 0.29, 0.24), PLAIN),
    "bark_pale": ((0.45, 0.42, 0.36), PLAIN),
    "leaf": ((0.3, 0.44, 0.22), LEAVES),
    "leaf_dark": ((0.2, 0.32, 0.18), LEAVES),
    "leaf_light": ((0.4, 0.52, 0.26), LEAVES),
    "leaf_willow": ((0.48, 0.56, 0.4), LEAVES),
    "leaf_fir": ((0.16, 0.26, 0.17), LEAVES),
    "fruit_red": ((0.66, 0.2, 0.12), PLAIN),
    "iron": ((0.14, 0.14, 0.15), PLAIN),
    "wood": ((0.45, 0.33, 0.22), BOARDS),
    "wood_old": ((0.36, 0.31, 0.26), BOARDS),
    "rope": ((0.22, 0.2, 0.17), PLAIN),
    "grass": ((0.36, 0.5, 0.26), PLAIN),
}


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


class Model:
    """Collects parts, each with a surface name, and exports them joined."""

    def __init__(self, name):
        self.name = name
        self.parts = []

    def _ob(self, bm, surface, smooth=False):
        me = bpy.data.meshes.new(f"{self.name}_{len(self.parts)}")
        bm.normal_update()
        bm.to_mesh(me)
        bm.free()
        for p in me.polygons:
            p.use_smooth = smooth
        ob = bpy.data.objects.new(me.name, me)
        ob["surface"] = surface
        bpy.context.scene.collection.objects.link(ob)
        self.parts.append(ob)
        return ob

    def box(self, a, b, surface, bevel=0.03, segments=1):
        a, b = Vector(a), Vector(b)
        size = b - a
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        bmesh.ops.scale(bm, vec=size, verts=bm.verts)
        bmesh.ops.translate(bm, vec=(a + b) * 0.5, verts=bm.verts)
        r = min(bevel, min(size) * 0.45)
        if r > 0.002:
            bmesh.ops.bevel(bm, geom=list(bm.edges), offset=r, segments=segments,
                            profile=0.5, affect="EDGES", clamp_overlap=True)
        return self._ob(bm, surface)

    def mesh(self, verts, faces, surface, smooth=False):
        bm = bmesh.new()
        bv = [bm.verts.new(v) for v in verts]
        for f in faces:
            try:
                bm.faces.new([bv[i] for i in f])
            except ValueError:
                pass
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        return self._ob(bm, surface, smooth)

    def prism(self, poly, y0, y1, surface, bevel=0.02):
        """A polygon in the XZ plane (a gable, say) extruded from y0 to y1."""
        n = len(poly)
        verts = [(x, y0, z) for x, z in poly] + [(x, y1, z) for x, z in poly]
        faces = [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))]
        faces += [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
        ob = self.mesh(verts, faces, surface)
        if bevel > 0:
            self.bevel(ob, bevel, 1)
        return ob

    def beam(self, a, b, w, h, surface, up=(0, 0, 1)):
        """A rectangular beam from a to b, w wide and h deep (h along up)."""
        a, b = Vector(a), Vector(b)
        d = (b - a).normalized()
        u = Vector(up)
        s = d.cross(u).normalized() * (w * 0.5)
        u = s.cross(d).normalized() * (h * 0.5)
        c = [a - s - u, a + s - u, a + s + u, a - s + u]
        c += [p + (b - a) for p in c]
        faces = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
        return self.mesh([tuple(p) for p in c], faces, surface)

    @staticmethod
    def solidify(ob, thickness, offset=-1.0):
        m = ob.modifiers.new("solid", "SOLIDIFY")
        m.thickness = thickness
        m.offset = offset
        m.use_even_offset = True
        _apply(ob, m)

    @staticmethod
    def bevel(ob, width, segments=2):
        m = ob.modifiers.new("bevel", "BEVEL")
        m.width = width
        m.segments = segments
        m.limit_method = "ANGLE"
        m.angle_limit = math.radians(30)
        m.harden_normals = False
        _apply(ob, m)

    def lathe(self, profile, surface, centre=(0, 0, 0), seg=16, smooth=True, phase=0.0, rmod=None):
        """Turn a profile [(radius, z), ...] (bottom to top) about the
        vertical through centre. A radius of 0 closes that end. rmod(k, r)
        may change each ring's radius per segment k, for rough edges."""
        cx, cy, cz = centre
        verts = []
        rings = []
        for r, z in profile:
            if r <= 1e-6:
                rings.append([len(verts)])
                verts.append((cx, cy, cz + z))
                continue
            ring = []
            for k in range(seg):
                a = phase + 2 * math.pi * k / seg
                rr = rmod(k, r) if rmod else r
                ring.append(len(verts))
                verts.append((cx + math.cos(a) * rr, cy + math.sin(a) * rr, cz + z))
            rings.append(ring)
        faces = []
        for a, b in zip(rings, rings[1:]):
            if len(a) == 1 and len(b) == 1:
                continue
            if len(a) == 1:
                faces += [(a[0], b[k], b[(k + 1) % seg]) for k in range(seg)]
            elif len(b) == 1:
                faces += [(a[k], a[(k + 1) % seg], b[0]) for k in range(seg)]
            else:
                faces += [(a[k], a[(k + 1) % seg], b[(k + 1) % seg], b[k]) for k in range(seg)]
        return self.mesh(verts, faces, surface, smooth)

    def extrude(self, poly, z0, z1, surface, bevel=0.02):
        """A polygon in the XY plane (a plan) extruded from z0 up to z1."""
        n = len(poly)
        verts = [(x, y, z0) for x, y in poly] + [(x, y, z1) for x, y in poly]
        faces = [tuple(range(n - 1, -1, -1)), tuple(range(n, 2 * n))]
        faces += [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
        ob = self.mesh(verts, faces, surface)
        if bevel > 0:
            self.bevel(ob, bevel, 1)
        return ob

    def limb(self, a, b, r0, r1, surface, seg=6):
        """A tapering round limb (a trunk, a branch) from a to b."""
        from mathutils import Matrix
        a, b = Vector(a), Vector(b)
        d = b - a
        start = len(self.parts)
        self.lathe([(r0, 0.0), (r1, d.length)], surface, seg=seg, smooth=True)
        q = Vector((0, 0, 1)).rotation_difference(d.normalized())
        self.parts[start].data.transform(Matrix.Translation(a) @ q.to_matrix().to_4x4())
        return self.parts[start]

    def blob(self, c, r, surface, subdiv=2, rough=0.25, seed=0, sprays=0, spray=0.9, shape=0, core=0.72):
        """A lumpy ball (a leaf cluster, say): an icosphere scaled to radii r
        and pushed in and out by noise, smooth shaded. With sprays, also that
        many leaf cards round it, tilted like shingles and two-sided: their
        UVs run 0..1 across each card, offset by shape in u (0 broad leaves,
        1 narrow willow leaves) for the shader to draw a sprig of leaves on
        and cut away the rest; their normals point out from the cluster's
        middle, so a crown is lit as one mass."""
        import random
        from mathutils import noise
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=1.0)
        off = Vector((seed * 3.1, seed * 1.7, seed * 2.3))
        core = core if sprays else 1.0     # with cards, they make the surface
        for v in bm.verts:
            d = v.co.normalized()
            k = (1.0 + rough * noise.noise(d * 1.8 + off)) * core
            v.co = Vector((d.x * r[0] * k + c[0], d.y * r[1] * k + c[1], d.z * r[2] * k + c[2]))
        ob = self._ob(bm, surface, True)
        if sprays:
            rnd = random.Random(int(seed * 1000) + 1)
            bm = bmesh.new()
            uvl = bm.loops.layers.uv.new("UVMap")
            normals = []
            for _ in range(sprays):
                d = Vector((rnd.gauss(0, 1), rnd.gauss(0, 1), rnd.gauss(0, 1) + 0.25)).normalized()
                k = 1.0 + rough * noise.noise(d * 1.8 + off)
                p = Vector((d.x * r[0], d.y * r[1], d.z * r[2])) * k * rnd.uniform(0.72, 0.95) + Vector(c)
                t1 = d.orthogonal().normalized()
                t2 = d.cross(t1)
                a = rnd.random() * math.tau
                u = t1 * math.cos(a) + t2 * math.sin(a)
                tilt = math.radians(rnd.uniform(30, 60))
                w = (d.cross(u) * math.cos(tilt) + d * math.sin(tilt)).normalized()
                L = spray * rnd.uniform(0.8, 1.2)
                # The card: its stem (v) runs outward from the cluster.
                q = [p - u * L * 0.5 - w * L * 0.2, p + u * L * 0.5 - w * L * 0.2,
                     p + u * L * 0.5 + w * L * 0.8, p - u * L * 0.5 + w * L * 0.8]
                uvs = [(shape + 0.01, 0.01), (shape + 0.99, 0.01), (shape + 0.99, 0.99), (shape + 0.01, 0.99)]
                n = (d * 0.8 + w * 0.2).normalized()
                for order in ((0, 1, 2, 3), (3, 2, 1, 0)):
                    f = bm.faces.new([bm.verts.new(q[i]) for i in order])
                    for loop, i in zip(f.loops, order):
                        loop[uvl].uv = uvs[i]
                    normals.append(n)
            cards = self._ob(bm, surface, True)
            me = cards.data
            me.use_auto_smooth = True
            me.normals_split_custom_set([tuple(normals[p.index]) for p in me.polygons for _ in p.loop_indices])
        return ob

    def turn(self, start, angle, origin=(0, 0, 0), axis="Z"):
        """Turn every part made since index start about an axis through
        origin (the vertical by default) by angle (radians)."""
        from mathutils import Matrix
        m = Matrix.Translation(origin) @ Matrix.Rotation(angle, 4, axis) @ Matrix.Translation(Vector(origin) * -1)
        for ob in self.parts[start:]:
            ob.data.transform(m)

    def window(self, x, y, z0, w, h, face=1, shutters=True, cross=True):
        """A cross window in a wall facing +Y (face=1) or -Y (face=-1) at
        y: a white frame proud of the wall, dark panes, the cross; green
        shutters open flat either side."""
        f = face
        t = 0.06
        self.box((x - w / 2, y, z0), (x + w / 2, y + f * t, z0 + h), "glass", 0.0) if f > 0 else \
            self.box((x - w / 2, y + f * t, z0), (x + w / 2, y, z0 + h), "glass", 0.0)
        y0, y1 = sorted((y, y + f * (t + 0.05)))
        fw = 0.09
        for a, b in [((x - w / 2 - fw, z0 - fw), (x + w / 2 + fw, z0)), ((x - w / 2 - fw, z0 + h), (x + w / 2 + fw, z0 + h + fw)),
                     ((x - w / 2 - fw, z0), (x - w / 2, z0 + h)), ((x + w / 2, z0), (x + w / 2 + fw, z0 + h))]:
            self.box((a[0], y0, a[1]), (b[0], y1, b[1]), "frame", 0.01)
        if cross:
            self.box((x - 0.04, y0, z0), (x + 0.04, y1, z0 + h), "frame", 0.0)
            zt = z0 + h * 0.62
            self.box((x - w / 2, y0, zt - 0.04), (x + w / 2, y1, zt + 0.04), "frame", 0.0)
        if shutters:
            sy0, sy1 = sorted((y, y + f * 0.05))
            for s in (-1, 1):
                xa = x + s * (w / 2 + fw)
                self.box((min(xa, xa + s * w / 2), sy0, z0), (max(xa, xa + s * w / 2), sy1, z0 + h * 0.6), "green", 0.01)

    def side_window(self, x, y, z0, w, h, face=1):
        """The same in a wall facing +X (face=1) or -X: built facing +Y,
        then turned."""
        start = len(self.parts)
        self.window(0.0, 0.0, z0, w, h, 1, False)
        for ob in self.parts[start:]:
            ob.rotation_euler = (0, 0, -math.pi / 2 * face)
            ob.location = (x, y, 0)
            _apply_transform(ob)

    def finish(self, path):
        """Vertex colours from each part's surface, join, export as glTF.
        Every part takes auto smooth at 180 degrees, which changes no
        shading, so the leaf cards' own normals survive the join."""
        for ob in self.parts:
            if not ob.data.has_custom_normals:
                ob.data.use_auto_smooth = True
                ob.data.auto_smooth_angle = math.pi
            if "UVMap" not in ob.data.uv_layers and any("UVMap" in p.data.uv_layers for p in self.parts):
                ob.data.uv_layers.new(name="UVMap", do_init=False)
        for ob in self.parts:
            col, kind = SURFACES[ob["surface"]]
            attr = ob.data.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
            lin = [_lin(c) for c in col]
            for i in range(len(attr.data)):
                attr.data[i].color = (lin[0], lin[1], lin[2], kind)
        bpy.ops.object.select_all(action="DESELECT")
        for ob in self.parts:
            ob.select_set(True)
        bpy.context.view_layer.objects.active = self.parts[0]
        bpy.ops.object.join()
        ob = bpy.context.view_layer.objects.active
        ob.name = self.name
        ob.data.name = self.name
        tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True,
                                  export_apply=True, export_yup=True, export_normals=True,
                                  export_materials="NONE", export_colors=True)
        return tris


def _lin(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def _apply(ob, mod):
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.modifier_apply(modifier=mod.name)
    ob.select_set(False)


def _apply_transform(ob):
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    ob.select_set(False)
