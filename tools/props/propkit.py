"""Shared helpers for building period furniture in Blender from code.

Run a piece script with Blender headless, e.g.

    blender -b -P tools/props/build.py -- spaanse_stoel

Conventions:
- Metres. Blender is Z-up; the glTF exporter turns that into Godot's Y-up.
- The front of a piece faces Blender +Y, which becomes Godot -Z (forward).
- The origin is on the floor at the centre of the footprint.
- Material names are LookMaterials shader names (walnut, leather, brass...).
  The game replaces them with its own toy shaders on load, so colours set
  here only matter for previews.
"""

import math

import bmesh
import bpy
from mathutils import Matrix, Vector


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _mats.clear()


_mats = {}


def material(name):
    if name not in _mats:
        m = bpy.data.materials.new(name)
        _mats[name] = m
    return _mats[name]


class Piece:
    """Collects parts (one Blender object each) and joins them at the end."""

    def __init__(self, name):
        self.name = name
        self.parts = []

    # -- low level ---------------------------------------------------------

    def _obj_from_bm(self, bm, mat, smooth=True, angle=40.0):
        me = bpy.data.meshes.new(f"{self.name}_{len(self.parts)}")
        bm.normal_update()
        bm.to_mesh(me)
        bm.free()
        for p in me.polygons:
            p.use_smooth = smooth
        if hasattr(me, "use_auto_smooth"):
            me.use_auto_smooth = True
            me.auto_smooth_angle = math.radians(angle)
        me.materials.append(material(mat))
        ob = bpy.data.objects.new(me.name, me)
        bpy.context.scene.collection.objects.link(ob)
        self.parts.append(ob)
        return ob

    def mesh(self, verts, faces, mat, smooth=True, angle=40.0, uvs=None):
        bm = bmesh.new()
        bv = [bm.verts.new(v) for v in verts]
        for f in faces:
            try:
                bm.faces.new([bv[i] for i in f])
            except ValueError:
                pass
        bm.verts.index_update()
        if uvs is not None:
            uvl = bm.loops.layers.uv.new()
            for face in bm.faces:
                for loop in face.loops:
                    loop[uvl].uv = uvs[loop.vert.index]
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        return self._obj_from_bm(bm, mat, smooth, angle)

    # -- primitives --------------------------------------------------------

    def box(self, a, b, mat, bevel=0.004, segments=2, angle=40.0):
        """Axis-aligned box from corner a to corner b, edges rounded by bevel."""
        a, b = Vector(a), Vector(b)
        size = b - a
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        bmesh.ops.scale(bm, vec=size, verts=bm.verts)
        bmesh.ops.translate(bm, vec=(a + b) * 0.5, verts=bm.verts)
        r = min(bevel, min(size) * 0.45)
        if r > 0.0005:
            bmesh.ops.bevel(bm, geom=list(bm.edges), offset=r, segments=segments,
                            profile=0.5, affect="EDGES", clamp_overlap=True)
        _box_uv(bm)
        return self._obj_from_bm(bm, mat, True, angle)

    def lathe(self, profile, mat, base=(0, 0, 0), axis="Z", seg=24, cap=True, rmod=None):
        """Turn a profile [(radius, height), ...] about an axis.

        The profile runs bottom to top. Radii of 0 close the ends. axis is
        "Z" (upright), "X" or "Y" (lying down, the profile height running
        along +axis). rmod(angle, height) -> factor shapes the radius
        around the turning: gadroons, flutes, lobes.
        """
        verts, faces, uvs = [], [], []
        n = len(profile)
        for i, (r, h) in enumerate(profile):
            for k in range(seg):
                t = k / seg * math.tau
                rr = r * (rmod(t, h) if rmod else 1.0)
                verts.append((rr * math.cos(t), rr * math.sin(t), h))
                uvs.append((k / seg, i / max(n - 1, 1)))
        for i in range(n - 1):
            for k in range(seg):
                k2 = (k + 1) % seg
                a, b = i * seg + k, i * seg + k2
                c, d = (i + 1) * seg + k2, (i + 1) * seg + k
                faces.append((a, b, c, d))
        if cap:
            if profile[0][0] > 1e-6:
                faces.append(tuple(reversed(range(seg))))
            if profile[-1][0] > 1e-6:
                faces.append(tuple((n - 1) * seg + k for k in range(seg)))
        rot = {"Z": Matrix.Identity(3),
               "X": Matrix.Rotation(math.radians(90), 3, "Y"),
               "Y": Matrix.Rotation(math.radians(-90), 3, "X")}[axis]
        base = Vector(base)
        verts = [tuple(rot @ Vector(v) + base) for v in verts]
        ob = self.mesh(verts, faces, mat, True, 60.0, uvs)
        _weld(ob)
        return ob

    def nails(self, points, mat="brass", r=0.0065, h=0.004):
        """Domed upholstery nails at points, heads facing along normal (z up
        unless points are (pos, normal) pairs)."""
        verts, faces = [], []
        seg, rings = 10, 3
        for p in points:
            if isinstance(p[0], (tuple, list, Vector)):
                pos, nrm = Vector(p[0]), Vector(p[1]).normalized()
            else:
                pos, nrm = Vector(p), Vector((0, 0, 1))
            rot = nrm.to_track_quat("Z", "Y").to_matrix()
            base = len(verts)
            for j in range(rings + 1):
                phi = j / rings * math.pi * 0.5
                for k in range(seg):
                    t = k / seg * math.tau
                    v = Vector((r * math.cos(phi) * math.cos(t), r * math.cos(phi) * math.sin(t), h * math.sin(phi)))
                    verts.append(tuple(rot @ v + pos))
            for j in range(rings):
                for k in range(seg):
                    k2 = (k + 1) % seg
                    faces.append((base + j * seg + k, base + j * seg + k2,
                                  base + (j + 1) * seg + k2, base + (j + 1) * seg + k))
        return self.mesh(verts, faces, mat, True, 80.0)

    def grid(self, fn, nu, nv, mat, thickness=0.0, smooth=True, uv_unit=0.4, uv_norm=False):
        """A surface from fn(u, v) -> (x, y, z) over u, v in [0, 1],
        optionally given thickness (solidified along its normals).

        UVs follow distance along the surface, one UV unit per uv_unit
        metres, so patterns keep their size however the surface stretches
        (the toy shaders were tuned on 0.4 m panels). With uv_norm, UVs run
        0..1 across the surface instead (for pictures, maps, carpets: whole
        designs that must fit the piece)."""
        verts, uvs = [], []
        for j in range(nv + 1):
            for i in range(nu + 1):
                verts.append(fn(i / nu, j / nv))
        # Arc length along each grid line, in metres.
        acc_u = [[0.0] * (nu + 1) for _ in range(nv + 1)]
        acc_v = [[0.0] * (nu + 1) for _ in range(nv + 1)]
        V = [Vector(p) for p in verts]
        for j in range(nv + 1):
            for i in range(1, nu + 1):
                k = j * (nu + 1) + i
                acc_u[j][i] = acc_u[j][i - 1] + (V[k] - V[k - 1]).length
        for i in range(nu + 1):
            for j in range(1, nv + 1):
                k = j * (nu + 1) + i
                acc_v[j][i] = acc_v[j - 1][i] + (V[k] - V[k - nu - 1]).length
        for j in range(nv + 1):
            for i in range(nu + 1):
                if uv_norm:
                    uvs.append((acc_u[j][i] / max(acc_u[j][nu], 1e-9), acc_v[j][i] / max(acc_v[nv][i], 1e-9)))
                else:
                    uvs.append((acc_u[j][i] / uv_unit, acc_v[j][i] / uv_unit))
        faces = []
        for j in range(nv):
            for i in range(nu):
                a = j * (nu + 1) + i
                faces.append((a, a + 1, a + nu + 2, a + nu + 1))
        ob = self.mesh(verts, faces, mat, smooth, 50.0, uvs)
        if thickness > 0.0:
            bm = bmesh.new()
            bm.from_mesh(ob.data)
            bmesh.ops.solidify(bm, geom=list(bm.faces), thickness=thickness)
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            bm.to_mesh(ob.data)
            bm.free()
            for p in ob.data.polygons:
                p.use_smooth = smooth
        return ob

    def quad(self, a, b, c, d, mat, uvs=((0, 0), (1, 0), (1, 1), (0, 1)), thickness=0.0):
        """A flat four-cornered panel a-b-c-d (counter-clockwise seen from
        its front) with 0..1 UVs, for things whose shader draws a whole
        design: keyboards, pierced lids, labels."""
        ob = self.mesh([a, b, c, d], [(0, 1, 2, 3)], mat, False, 30.0, list(uvs))
        if thickness > 0.0:
            bm = bmesh.new()
            bm.from_mesh(ob.data)
            bmesh.ops.solidify(bm, geom=list(bm.faces), thickness=thickness)
            bm.to_mesh(ob.data)
            bm.free()
        return ob

    def tube(self, points, r, mat, seg=10, cap=True, smooth=True):
        """A round tube along a 3D polyline (bent rod, wire, handle). r may
        be a number or a list with one radius per point."""
        pts = [Vector(q) for q in points]
        n = len(pts)
        rs = r if isinstance(r, (list, tuple)) else [r] * n
        tans = []
        for i in range(n):
            a = pts[max(i - 1, 0)]
            b = pts[min(i + 1, n - 1)]
            tans.append((b - a).normalized())
        # Parallel transport, so the rings don't twist.
        up = Vector((0, 0, 1)) if abs(tans[0].z) < 0.9 else Vector((1, 0, 0))
        nrm = tans[0].cross(up).normalized()
        verts, faces = [], []
        for i in range(n):
            if i > 0:
                nrm = (nrm - tans[i] * nrm.dot(tans[i])).normalized()
            bin_ = tans[i].cross(nrm)
            for k in range(seg):
                t = k / seg * math.tau
                verts.append(tuple(pts[i] + (nrm * math.cos(t) + bin_ * math.sin(t)) * rs[i]))
        for i in range(n - 1):
            for k in range(seg):
                k2 = (k + 1) % seg
                faces.append((i * seg + k, i * seg + k2, (i + 1) * seg + k2, (i + 1) * seg + k))
        if cap:
            faces.append(tuple(reversed(range(seg))))
            faces.append(tuple((n - 1) * seg + k for k in range(seg)))
        return self.mesh(verts, faces, mat, smooth, 70.0)

    def sweep(self, path, profile, mat, closed=False, xform=None, smooth=False, angle=35.0, hmod=None, step=0.0):
        """A moulding: the profile [(out, h), ...] carried along a path of
        (a, b) points in a plane. `out` pushes along the path's left-hand
        normal (outwards for a path running anticlockwise round an object
        seen from above), `h` along the plane's normal. Corners are mitred.
        The profile is closed back to its first point, so the result is a
        solid. xform (a 4x4 Matrix) places the plane; default is the XY
        plane (h = height), for cornices and plinths."""
        P = [Vector((q[0], q[1])) for q in path]
        if step > 0.0:
            # Subdivide straight runs, for ripple mouldings (hmod).
            Q = []
            segs = len(P) if closed else len(P) - 1
            for i in range(segs):
                a0, a1 = P[i], P[(i + 1) % len(P)]
                m = max(1, round((a1 - a0).length / step))
                Q += [a0.lerp(a1, j / m) for j in range(m)]
            if not closed:
                Q.append(P[-1])
            P = Q
        n = len(P)
        arc = [0.0]
        for i in range(1, n):
            arc.append(arc[-1] + (P[i] - P[i - 1]).length)
        miters = []
        for i in range(n):
            if closed:
                d0 = (P[i] - P[i - 1]).normalized()
                d1 = (P[(i + 1) % n] - P[i]).normalized()
            else:
                d0 = (P[i] - P[max(i - 1, 0)]).normalized() if i > 0 else (P[1] - P[0]).normalized()
                d1 = (P[min(i + 1, n - 1)] - P[i]).normalized() if i < n - 1 else d0
            n0 = Vector((-d0.y, d0.x))
            n1 = Vector((-d1.y, d1.x))
            m = (n0 + n1).normalized()
            miters.append(m / max(m.dot(n0), 0.2))
        M = xform if xform is not None else Matrix.Identity(4)
        m_ = len(profile)
        verts, faces = [], []
        for i in range(n):
            for k, (out, h) in enumerate(profile):
                q = P[i] + miters[i] * out
                if hmod is not None:
                    h += hmod(arc[i], k)
                verts.append(tuple(M @ Vector((q.x, q.y, h))))
        rows = n if closed else n - 1
        for i in range(rows):
            i2 = (i + 1) % n
            for k in range(m_):
                k2 = (k + 1) % m_
                faces.append((i * m_ + k, i * m_ + k2, i2 * m_ + k2, i2 * m_ + k))
        if not closed:
            faces.append(tuple(range(m_)))
            faces.append(tuple(reversed(range((n - 1) * m_, n * m_))))
        ob = self.mesh(verts, faces, mat, smooth, angle)
        _box_uv_ob(ob)
        return ob

    # -- output ------------------------------------------------------------

    def finish(self, path):
        """Join every part into one object and export it as glTF binary."""
        bpy.ops.object.select_all(action="DESELECT")
        for ob in self.parts:
            ob.select_set(True)
        bpy.context.view_layer.objects.active = self.parts[0]
        bpy.ops.object.join()
        ob = bpy.context.view_layer.objects.active
        _bake_wear(ob)
        ob.name = self.name
        ob.data.name = self.name
        tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True,
                                  export_apply=True, export_yup=True, export_normals=True,
                                  export_materials="EXPORT", export_texcoords=True,
                                  export_colors=True)
        return tris


def _bake_wear(ob):
    """Vertex colour for the toy shaders: red = 1 - edge wear. Convex edges
    and corners (where hands and feet rub) get wear, flat faces none."""
    me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.normal_update()
    conv = {}
    for v in bm.verts:
        c = 0.0
        for e in v.link_edges:
            if len(e.link_faces) == 2:
                f0, f1 = e.link_faces
                ang = f0.normal.angle(f1.normal, 0.0)
                # convex if the other face's centre lies behind this face
                d = (f1.calc_center_median() - f0.calc_center_median()).dot(f0.normal)
                if d < 0:
                    c = max(c, min(ang / 1.2, 1.0))
        conv[v.index] = c
    # Spread once so wear covers the whole rounded bevel, not one vertex.
    smooth = {}
    for v in bm.verts:
        vals = [conv[v.index]] + [conv[e.other_vert(v).index] for e in v.link_edges]
        smooth[v.index] = max(conv[v.index], sum(vals) / len(vals))
    attr = me.color_attributes.new("Color", "BYTE_COLOR", "POINT")
    for i, val in smooth.items():
        w = min(1.0, val * 1.3)
        attr.data[i].color = (1.0 - w, 1.0, 1.0, 1.0)
    bm.free()


def _box_uv(bm):
    """Planar UVs per face by dominant normal, in metres."""
    uvl = bm.loops.layers.uv.new()
    bm.normal_update()
    for f in bm.faces:
        n = f.normal
        ax = max(range(3), key=lambda i: abs(n[i]))
        u, v = [(1, 2), (0, 2), (0, 1)][ax]
        for loop in f.loops:
            co = loop.vert.co
            loop[uvl].uv = (co[u], co[v])


def _box_uv_ob(ob):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    if bm.loops.layers.uv:
        bm.loops.layers.uv.remove(bm.loops.layers.uv[0])
    _box_uv(bm)
    bm.to_mesh(ob.data)
    bm.free()


def _weld(ob, dist=1e-6):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=dist)
    bm.to_mesh(ob.data)
    bm.free()


def line(a, b, step):
    """Points from a to b about step apart, ends included."""
    a, b = Vector(a), Vector(b)
    n = max(1, round((b - a).length / step))
    return [tuple(a.lerp(b, i / n)) for i in range(n + 1)]
