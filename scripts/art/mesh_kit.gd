class_name MeshKit
extends RefCounted
## Procedural meshes for furniture and props that boxes can't fake: turned
## wood and metal (lathe), bent rods (tubes), cushions and fruit
## (superellipsoids), and cloth (a carpet draped over a table, pleated
## valances and curtains). All return ArrayMesh with smooth normals and UVs.


## Surface of revolution around +Y. profile: [Vector2(radius, y)] from bottom
## to top. A radius of 0 closes the end. UV: u around, v along the profile.
static func lathe(profile: PackedVector2Array, seg := 20, arc := TAU) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := profile.size()
	# Arc length for v.
	var acc := PackedFloat32Array([0.0])
	for i in range(1, n):
		acc.append(acc[i - 1] + profile[i].distance_to(profile[i - 1]))
	var total := maxf(acc[n - 1], 1e-5)
	var grid := []
	for i in n:
		var row := []
		for k in seg + 1:
			var a := arc * k / seg
			row.append(Vector3(cos(a) * profile[i].x, profile[i].y, sin(a) * profile[i].x))
		grid.append(row)
	for i in n - 1:
		for k in seg:
			var a: Vector3 = grid[i][k]
			var b: Vector3 = grid[i][k + 1]
			var c: Vector3 = grid[i + 1][k]
			var d: Vector3 = grid[i + 1][k + 1]
			var ua := float(k) / seg
			var ub := float(k + 1) / seg
			var va := acc[i] / total
			var vb := acc[i + 1] / total
			_tri(st, a, b, c, Vector2(ua, va), Vector2(ub, va), Vector2(ua, vb))
			_tri(st, b, d, c, Vector2(ub, va), Vector2(ub, vb), Vector2(ua, vb))
	st.generate_normals()
	return st.commit()


## Adds one triangle. Godot's front faces are clockwise as seen: callers order
## corners so that (b - a).cross(c - a) points into the solid.
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ua: Vector2, ub: Vector2, uc: Vector2) -> void:
	st.set_uv(ua)
	st.add_vertex(a)
	st.set_uv(ub)
	st.add_vertex(b)
	st.set_uv(uc)
	st.add_vertex(c)


## A round rod swept along a polyline (S-arms of a chandelier, curtain rods,
## cage wires). Ends are left open; they are small and usually hidden.
static func tube(points: PackedVector3Array, radius: float, seg := 8) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := points.size()
	var rings := []
	var up := Vector3.UP
	for i in n:
		var t: Vector3
		if i == 0:
			t = points[1] - points[0]
		elif i == n - 1:
			t = points[n - 1] - points[n - 2]
		else:
			t = points[i + 1] - points[i - 1]
		t = t.normalized()
		if absf(t.dot(up)) > 0.95:
			up = Vector3.RIGHT
		var x := t.cross(up).normalized()
		var y := x.cross(t).normalized()
		up = y
		var ring := []
		for k in seg + 1:
			var a := TAU * k / seg
			ring.append(points[i] + (x * cos(a) + y * sin(a)) * radius)
		rings.append(ring)
	for i in n - 1:
		for k in seg:
			var a: Vector3 = rings[i][k]
			var b: Vector3 = rings[i][k + 1]
			var c: Vector3 = rings[i + 1][k]
			var d: Vector3 = rings[i + 1][k + 1]
			var uv := Vector2(float(k) / seg, float(i) / (n - 1))
			_tri(st, a, b, c, uv, uv, uv)
			_tri(st, b, d, c, uv, uv, uv)
	st.generate_normals()
	return st.commit()


## Superellipsoid with half-extents `size`: e near 0 is boxy, 1 is an
## ellipsoid. e_v shapes the profile top to bottom, e_h around. Cushions use
## (0.25, 0.25); fruit ~1; a squashed lemon adds `tip` (pointed ends on x).
static func blob(size: Vector3, e_v := 1.0, e_h := 1.0, seg := 20, tip := 0.0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := seg / 2
	var grid := []
	for i in rings + 1:
		var phi := -PI * 0.5 + PI * i / rings
		var row := []
		for k in seg + 1:
			var th := -PI + TAU * k / seg
			var cp := _sp(cos(phi), e_v)
			var p := Vector3(cp * _sp(cos(th), e_h) * size.x, _sp(sin(phi), e_v) * size.y, cp * _sp(sin(th), e_h) * size.z)
			if tip > 0.0:
				# Pull the ends on x into nipples, like a lemon.
				var r := 1.0 - absf(p.x) / size.x
				p.x *= 1.0 + tip * pow(maxf(1.0 - r * 6.0, 0.0), 2.0)
			row.append(p)
		grid.append(row)
	for i in rings:
		for k in seg:
			var a: Vector3 = grid[i][k]
			var b: Vector3 = grid[i][k + 1]
			var c: Vector3 = grid[i + 1][k]
			var d: Vector3 = grid[i + 1][k + 1]
			var uv := Vector2(float(k) / seg, float(i) / rings)
			_tri(st, a, b, c, uv, uv, uv)
			_tri(st, b, d, c, uv, uv, uv)
	st.generate_normals()
	return st.commit()


static func _sp(x: float, e: float) -> float:
	return signf(x) * pow(absf(x), e)


## A cloth (a Turkish carpet as a table cover) laid over a rectangular top
## of half-size `top` at height `h`, with `cloth` half-size, hanging with
## folds and pooling on the floor. Centred on the origin; the top is y = h.
static func drape(top: Vector2, h: float, cloth: Vector2, res := 72, folds := 7.0, seed := 1) -> ArrayMesh:
	return _grid_mesh(drape_points(top, h, cloth, res, folds, seed), true)


## The drape's grid of points. A heavy wool carpet: it rolls over the table
## edge on a generous radius, hangs in irregular folds that deepen towards the
## corners (where the surplus cloth gathers into deep cones), and its weight
## makes it pool and buckle on the floor.
static func drape_points(top: Vector2, h: float, cloth: Vector2, res := 72, folds := 7.0, seed := 1) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var phase := [rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU]
	var nx := res
	var nz := int(res * cloth.y / cloth.x)
	var pts := []
	for j in nz + 1:
		var row := []
		for i in nx + 1:
			var u := float(i) / nx
			var v := float(j) / nz
			var flat := Vector2((u * 2.0 - 1.0) * cloth.x, (v * 2.0 - 1.0) * cloth.y)
			var over := Vector2(maxf(absf(flat.x) - top.x, 0.0), maxf(absf(flat.y) - top.y, 0.0))
			var d := over.length()
			var p := Vector3(flat.x, h, flat.y)
			if d > 0.0:
				var edge := Vector2(clampf(flat.x, -top.x, top.x), clampf(flat.y, -top.y, top.y))
				var dir := (flat - edge) / d
				var bend := 0.06
				var out := minf(d, bend * 0.7)
				var drop := maxf(d - bend * 0.5, 0.0)
				var along := edge.x * dir.y - edge.y * dir.x
				var corner := clampf(minf(over.x, over.y) * 5.0, 0.0, 1.0)
				# Folds: irregular (three incommensurate waves), deeper with the
				# drop and much deeper at the corners.
				var amp := minf(drop, 0.55) * 0.11 * (1.0 + corner * 2.5)
				var wav := sin(along * folds + phase[0]) + 0.55 * sin(along * folds * 2.17 + phase[1]) + 0.3 * sin(along * folds * 0.53 + phase[3])
				out += amp * (0.55 + 0.45 * wav) + corner * drop * 0.32
				# The hem is not level: heavy cloth sags unevenly.
				drop *= 1.0 + 0.04 * sin(along * 2.3 + phase[2])
				p = Vector3(edge.x + dir.x * out, h - drop, edge.y + dir.y * out)
				var side := Vector2(-dir.y, dir.x)
				var sw := amp * 0.6 * cos(along * folds + phase[2])
				p.x += side.x * sw
				p.z += side.y * sw
				if p.y < 0.008:
					# Pool on the floor: the rest slides outwards and buckles.
					var extra := 0.008 - p.y
					var buckle := absf(sin(along * folds * 0.8 + phase[1])) * minf(extra, 0.18) * 0.22
					p.y = 0.008 + buckle + extra * 0.015
					p.x += dir.x * extra * 0.85
					p.z += dir.y * extra * 0.85
			row.append(p)
		pts.append(row)
	return pts


## Knotted fringe on the two short (warp) ends of a drape: bundled warp
## threads, each a thin strand continuing the cloth outwards, knotted at the
## root. `pts` from drape_points.
static func fringe(pts: Array, length := 0.06, every := 2) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nz: int = pts.size() - 1
	var nx: int = pts[0].size() - 1
	for end in [[0, 1], [nx, nx - 1]]:
		for j in range(0, nz + 1, every):
			var p0: Vector3 = pts[j][end[0]]
			var p1: Vector3 = pts[j][end[1]]
			var dir := (p0 - p1).normalized()
			var jn := mini(j + 1, nz)
			var jp := maxi(j - 1, 0)
			var across: Vector3 = (pts[jn][end[0]] - pts[jp][end[0]]).normalized()
			if p0.y < 0.03:
				# Lying on the floor: strands spread flat and splay a little.
				dir = Vector3(dir.x, 0.0, dir.z).normalized()
			var hw := 0.0022
			var l := length * (0.85 + 0.3 * fposmod(sin(j * 12.9898) * 43758.5, 1.0))
			var tip := p0 + dir * l + across * 0.004 * sin(j * 1.7)
			var a := p0 - across * hw
			var b := p0 + across * hw
			var c := tip - across * hw * 0.7
			var d := tip + across * hw * 0.7
			var up := dir.cross(across).normalized()
			if p0.y < 0.03:
				a.y += 0.002; b.y += 0.002; c.y += 0.002; d.y += 0.002
			_tri(st, a, b, c, Vector2(0, 0), Vector2(1, 0), Vector2(0, 1))
			_tri(st, b, d, c, Vector2(1, 0), Vector2(1, 1), Vector2(0, 1))
			# Knot: a short thicker band near the root.
			var k0 := p0 + dir * 0.008
			var k1 := p0 + dir * 0.014
			var kw := hw * 1.8
			var ka := k0 - across * kw + up * 0.0015
			var kb := k0 + across * kw + up * 0.0015
			var kc := k1 - across * kw + up * 0.0015
			var kd := k1 + across * kw + up * 0.0015
			_tri(st, ka, kb, kc, Vector2(0, 0), Vector2(1, 0), Vector2(0, 1))
			_tri(st, kb, kd, kc, Vector2(1, 0), Vector2(1, 1), Vector2(0, 1))
	st.generate_normals()
	return st.commit()


## A pleated hanging cloth in the XY plane facing -Z: width w, drop h from
## y = 0 down, pleats of depth `depth`. hem > 0 scallops the bottom edge
## (a mantel valance); gather > 0 bunches it towards x = 0 (a drawn curtain).
static func pleats(w: float, h: float, depth: float, count: float, hem := 0.0, gather := 0.0, res := 64) -> ArrayMesh:
	var pts := []
	var ny := maxi(4, int(res * h / maxf(w, h)))
	for j in ny + 1:
		var v := float(j) / ny
		var row := []
		for i in res + 1:
			var u := float(i) / res
			var x := u * w
			if gather > 0.0:
				x = w * pow(u, 1.0 + gather * (1.0 - v * 0.6))
			var y := -v * h
			var z := sin(u * count * TAU) * depth * (0.7 + 0.3 * v)
			if hem > 0.0 and j == ny:
				y += (0.5 - 0.5 * cos(u * count * TAU)) * hem
			row.append(Vector3(x, y, z))
		pts.append(row)
	return _grid_mesh(pts, false)


static func _grid_mesh(pts: Array, flip: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nz: int = pts.size() - 1
	var nx: int = pts[0].size() - 1
	for j in nz:
		for i in nx:
			var a: Vector3 = pts[j][i]
			var b: Vector3 = pts[j][i + 1]
			var c: Vector3 = pts[j + 1][i]
			var d: Vector3 = pts[j + 1][i + 1]
			var ua := Vector2(float(i) / nx, float(j) / nz)
			var ub := Vector2(float(i + 1) / nx, float(j) / nz)
			var uc := Vector2(float(i) / nx, float(j + 1) / nz)
			var ud := Vector2(float(i + 1) / nx, float(j + 1) / nz)
			if flip:
				_tri(st, a, b, c, ua, ub, uc)
				_tri(st, b, d, c, ub, ud, uc)
			else:
				_tri(st, a, c, b, ua, uc, ub)
				_tri(st, b, c, d, ub, uc, ud)
	st.generate_normals()
	return st.commit()


## A flat ribbon through points, `sides[i]` giving the half-width vector at
## each point (a lemon peel). Seen from both sides with a double-sided material.
static func ribbon(points: PackedVector3Array, sides: PackedVector3Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in points.size() - 1:
		var a := points[i] - sides[i]
		var b := points[i] + sides[i]
		var c := points[i + 1] - sides[i + 1]
		var d := points[i + 1] + sides[i + 1]
		var v0 := float(i) / (points.size() - 1)
		var v1 := float(i + 1) / (points.size() - 1)
		_tri(st, a, b, c, Vector2(0, v0), Vector2(1, v0), Vector2(0, v1))
		_tri(st, b, d, c, Vector2(1, v0), Vector2(1, v1), Vector2(0, v1))
	st.generate_normals()
	return st.commit()


## A prism: polygon `poly` (in the XY plane, any winding) extruded from
## z = -depth/2 to depth/2, flat shaded. Corbels, mouldings, brackets.
static func extrude(poly: PackedVector2Array, depth: float) -> ArrayMesh:
	return _extrude(poly, depth).commit()


## The same as arrays, making no Mesh (safe on a worker thread).
static func extrude_arrays(poly: PackedVector2Array, depth: float) -> Array:
	return _extrude(poly, depth).commit_to_arrays()


static func _extrude(poly: PackedVector2Array, depth: float) -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var area := 0.0
	for i in poly.size():
		var p := poly[i]
		var q := poly[(i + 1) % poly.size()]
		area += p.x * q.y - q.x * p.y
	var ccw := area > 0.0
	var tris := Geometry2D.triangulate_polygon(poly)
	var hz := depth * 0.5
	for k in range(0, tris.size(), 3):
		var a := poly[tris[k]]
		var b := poly[tris[k + 1]]
		var c := poly[tris[k + 2]]
		solid_tri(st, Vector3(a.x, a.y, hz), Vector3(b.x, b.y, hz), Vector3(c.x, c.y, hz), Vector3(0, 0, 1))
		solid_tri(st, Vector3(a.x, a.y, -hz), Vector3(b.x, b.y, -hz), Vector3(c.x, c.y, -hz), Vector3(0, 0, -1))
	for i in poly.size():
		var p := poly[i]
		var q := poly[(i + 1) % poly.size()]
		var e := q - p
		var n2 := Vector2(e.y, -e.x).normalized() if ccw else Vector2(-e.y, e.x).normalized()
		var n := Vector3(n2.x, n2.y, 0)
		var a := Vector3(p.x, p.y, -hz)
		var b := Vector3(q.x, q.y, -hz)
		var c := Vector3(p.x, p.y, hz)
		var d := Vector3(q.x, q.y, hz)
		solid_tri(st, a, b, c, n)
		solid_tri(st, b, d, c, n)
	return st


## A box whose top face is smaller than its bottom (a chimney hood): corners
## given as min/max at the bottom (y0) and top (y1). Flat shaded.
static func frustum(b0: Vector2, b1: Vector2, t0: Vector2, t1: Vector2, y0: float, y1: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lo := [Vector3(b0.x, y0, b0.y), Vector3(b1.x, y0, b0.y), Vector3(b1.x, y0, b1.y), Vector3(b0.x, y0, b1.y)]
	var hi := [Vector3(t0.x, y1, t0.y), Vector3(t1.x, y1, t0.y), Vector3(t1.x, y1, t1.y), Vector3(t0.x, y1, t1.y)]
	var centre := Vector3((b0.x + b1.x + t0.x + t1.x) * 0.25, (y0 + y1) * 0.5, (b0.y + b1.y + t0.y + t1.y) * 0.25)
	var faces := [[lo[0], lo[1], lo[2], lo[3]], [hi[0], hi[1], hi[2], hi[3]]]
	for i in 4:
		faces.append([lo[i], lo[(i + 1) % 4], hi[(i + 1) % 4], hi[i]])
	for f in faces:
		var a: Vector3 = f[0]
		var b: Vector3 = f[1]
		var c: Vector3 = f[2]
		var d: Vector3 = f[3]
		var n := (b - a).cross(c - a).normalized()
		if n.dot((a + b + c + d) * 0.25 - centre) < 0.0:
			n = -n
		solid_tri(st, a, b, c, n)
		solid_tri(st, a, c, d, n)
	return st.commit()


## One flat-shaded triangle facing `n`, wound for Godot whatever the order.
static func solid_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
	if (b - a).cross(c - a).dot(n) > 0.0:
		var t := b
		b = c
		c = t
	for p in [a, b, c]:
		st.set_normal(n)
		st.set_uv(Vector2(p.x + p.z, p.y))
		st.add_vertex(p)
