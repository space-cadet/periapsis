extends RefCounted

# Jolt-baked 3-floor whole-station AStarGrid2D navigator with capsule clearance,
# dynamic door passability, multi-floor portal-graph Dijkstra over stairs, and
# supercover Bresenham string-pulling. All internal coordinates are Atrium local (`DOCK` space).
const CELL := 0.50
const CLEAR_RADIUS := 0.44
const CLEAR_HEIGHT := 1.30
const CLEAR_CENTER_Y := 0.97
const DOOR_IDS := ["dock_door", "corridor_door", "lab_door", "gallery_door"]

const FLOOR_SPECS := [
	{
		"y": 0.0,
		"ox": -19.5,
		"oz": -14.5,
		"w": 171,
		"h": 114,
		"rects": [
			Rect2(-19.5, -14.5, 39.8, 29.8),  # Window Garden + Atrium
			Rect2(-8.6, 14.5, 17.2, 28.5),    # Cargo Bay
			Rect2(19.5, 7.0, 13.0, 4.0),      # East Corridor
			Rect2(31.8, -12.0, 16.5, 24.0),   # Research Lab
			Rect2(47.8, -11.5, 18.2, 20.0),   # Dynamics Chamber 05
		],
	},
	{
		"y": 4.0,
		"ox": 5.0,
		"oz": -14.0,
		"w": 80,
		"h": 17,
		"rects": [
			Rect2(5.0, -14.0, 15.2, 8.2),     # Atrium Gallery
			Rect2(19.5, -11.0, 13.0, 4.0),    # Upper Passage
			Rect2(31.8, -12.2, 12.5, 6.4),    # Lab Mezzanine
		],
	},
	{
		"y": 2.0,
		"ox": -8.0,
		"oz": 34.0,
		"w": 33,
		"h": 16,
		"rects": [
			Rect2(-8.0, 34.0, 16.2, 8.0),     # Cargo Bay Mezzanine & Catwalk
		],
	},
]

const STAIR_LINKS := [
	{
		"a_floor": 0,
		"a_pos": Vector3(11.0, 0.0, 4.35),
		"b_floor": 1,
		"b_pos": Vector3(11.0, 4.0, -6.35),
		"cost": 11.5,
		"box": Rect2(7.7, -6.3, 6.6, 10.6),
	},
	{
		"a_floor": 0,
		"a_pos": Vector3(42.0, 0.0, 4.35),
		"b_floor": 1,
		"b_pos": Vector3(42.0, 4.0, -6.35),
		"cost": 11.5,
		"box": Rect2(40.1, -6.3, 3.8, 10.6),
	},
	{
		"a_floor": 0,
		"a_pos": Vector3(5.0, 0.0, 29.15),
		"b_floor": 2,
		"b_pos": Vector3(5.0, 2.0, 34.85),
		"cost": 6.5,
		"box": Rect2(3.2, 29.2, 3.6, 5.6),
	},
]

const DOOR_REGIONS := {
	"dock_door": {
		"floor": 0,
		"min": Vector2(-0.60, 14.4),
		"max": Vector2(0.60, 15.2),
		"wall_min": Vector2(-2.2, 14.4),
		"wall_max": Vector2(2.2, 15.2),
	},
	"corridor_door": {
		"floor": 0,
		"min": Vector2(19.55, 8.40),
		"max": Vector2(20.45, 9.60),
		"wall_min": Vector2(19.55, 7.1),
		"wall_max": Vector2(20.45, 10.9),
	},
	"lab_door": {
		"floor": 0,
		"min": Vector2(31.55, 8.40),
		"max": Vector2(32.45, 9.60),
		"wall_min": Vector2(31.55, 7.1),
		"wall_max": Vector2(32.45, 10.9),
	},
	"gallery_door": {
		"floor": 1,
		"min": Vector2(19.55, -9.60),
		"max": Vector2(20.45, -8.40),
		"wall_min": Vector2(19.55, -10.9),
		"wall_max": Vector2(20.45, -7.1),
	},
}

var world_node: Node3D = null
var dock_xform := Transform3D.IDENTITY
var dock_inv := Transform3D.IDENTITY
var grids: Array[AStarGrid2D] = []
var baked := false
var bake_ms := 0.0
var _door_cells := {}
var _door_sig := -1
var _fallback_ref: Node3D = null

func setup(root_node: Node3D, dock: Transform3D):
	world_node = root_node
	dock_xform = dock
	dock_inv = dock.affine_inverse()

func _basis_xform() -> Transform3D:
	if is_instance_valid(world_node):
		return world_node.global_transform * dock_xform
	if is_instance_valid(_fallback_ref):
		return _fallback_ref.global_transform
	return dock_xform

func to_world(atrium_pos: Vector3) -> Vector3:
	return _basis_xform() * atrium_pos

func to_atrium(world_pos: Vector3) -> Vector3:
	return _basis_xform().affine_inverse() * world_pos

func _space_node() -> Node3D:
	if is_instance_valid(world_node):
		return world_node
	return _fallback_ref

func _cell_to_local(floor_idx: int, c: Vector2i) -> Vector3:
	var spec: Dictionary = FLOOR_SPECS[floor_idx]
	return Vector3(
		float(spec.ox) + (float(c.x) + 0.5) * CELL,
		float(spec.y),
		float(spec.oz) + (float(c.y) + 0.5) * CELL
	)

func _local_to_cell(floor_idx: int, p: Vector3) -> Vector2i:
	var spec: Dictionary = FLOOR_SPECS[floor_idx]
	var ix := clampi(floori((p.x - float(spec.ox)) / CELL), 0, int(spec.w) - 1)
	var iz := clampi(floori((p.z - float(spec.oz)) / CELL), 0, int(spec.h) - 1)
	return Vector2i(ix, iz)

func _in_floor_rects(floor_idx: int, x: float, z: float) -> bool:
	var pt := Vector2(x, z)
	for rect in FLOOR_SPECS[floor_idx].rects:
		if (rect as Rect2).has_point(pt):
			return true
	return false

func floor_for_pos(p: Vector3) -> int:
	if p.y >= 3.1:
		return 1
	if p.y >= 1.2 and p.z >= 33.0:
		return 2
	return 0

func detect_stair_link(p: Vector3) -> int:
	if p.y <= 0.25 or p.y >= 3.75:
		return -1
	var pt := Vector2(p.x, p.z)
	for i in STAIR_LINKS.size():
		var link: Dictionary = STAIR_LINKS[i]
		if (link.box as Rect2).has_point(pt):
			if i == 2 and p.y >= 1.85:
				continue
			return i
	return -1

func is_walkable_surface(world_hit_pos: Vector3, allow_upper_deck: bool) -> bool:
	var a := to_atrium(world_hit_pos)
	if a.y <= 0.18:
		return true
	if not allow_upper_deck:
		return false
	if a.y >= 3.80 and a.y <= 4.25:
		return true
	if a.y >= 1.80 and a.y <= 2.25 and a.z >= 33.8:
		return true
	if a.y >= 0.0 and a.y <= 4.25:
		var pt := Vector2(a.x, a.z)
		for link in STAIR_LINKS:
			if (link.box as Rect2).has_point(pt):
				return true
	return false

func door_signature(doors) -> int:
	if doors == null:
		return 0
	var sig := 0
	for i in DOOR_IDS.size():
		if not doors.is_passable(DOOR_IDS[i]):
			sig |= 1 << i
	return sig

func ensure_baked(ref_node: Node3D = null, doors = null, pilot: Node3D = null) -> bool:
	if ref_node != null and not is_instance_valid(world_node):
		_fallback_ref = ref_node
	if baked:
		_sync_doors(doors)
		return true
	var sn := _space_node()
	if sn == null or not sn.is_inside_tree() or Engine.get_physics_frames() < 1:
		return false
	var t0 := Time.get_ticks_usec()
	var space := sn.get_world_3d().direct_space_state
	var excl: Array[RID] = []
	if is_instance_valid(pilot) and pilot is CollisionObject3D:
		excl.append((pilot as CollisionObject3D).get_rid())
	if doors != null and doors.get("doors") != null:
		for id in doors.doors:
			var d: Dictionary = doors.doors[id]
			if d.has("col_l") and is_instance_valid(d.col_l):
				excl.append(d.col_l.get_rid())
			if d.has("col_r") and is_instance_valid(d.col_r):
				excl.append(d.col_r.get_rid())

	var box := BoxShape3D.new()
	box.size = Vector3(CLEAR_RADIUS * 1.90, CLEAR_HEIGHT, CLEAR_RADIUS * 1.90)
	var shape_q := PhysicsShapeQueryParameters3D.new()
	shape_q.shape = box
	shape_q.collision_mask = 1
	shape_q.exclude = excl
	shape_q.collide_with_areas = false

	var ray_q := PhysicsRayQueryParameters3D.new()
	ray_q.collision_mask = 1
	ray_q.exclude = excl
	ray_q.collide_with_areas = false

	grids.clear()
	for fi in FLOOR_SPECS.size():
		var spec: Dictionary = FLOOR_SPECS[fi]
		var w := int(spec.w)
		var h := int(spec.h)
		var fy := float(spec.y)
		var ox := float(spec.ox)
		var oz := float(spec.oz)
		var grid := AStarGrid2D.new()
		grid.region = Rect2i(0, 0, w, h)
		grid.cell_size = Vector2(CELL, CELL)
		grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
		grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
		grid.update()
		for ix in w:
			var lx := ox + (float(ix) + 0.5) * CELL
			for iz in h:
				var lz := oz + (float(iz) + 0.5) * CELL
				if not _in_floor_rects(fi, lx, lz):
					grid.set_point_solid(Vector2i(ix, iz), true)
					continue
				var wg := to_world(Vector3(lx, fy, lz))
				ray_q.from = wg + Vector3.UP * 0.25
				ray_q.to = wg - Vector3.UP * 0.25
				var hit := space.intersect_ray(ray_q)
				if hit.is_empty() or float(hit.normal.y) <= 0.70 or absf(to_atrium(hit.position).y - fy) > 0.18:
					grid.set_point_solid(Vector2i(ix, iz), true)
					continue
				shape_q.transform = Transform3D(Basis.IDENTITY, wg + Vector3.UP * CLEAR_CENTER_Y)
				if not space.intersect_shape(shape_q, 1).is_empty():
					grid.set_point_solid(Vector2i(ix, iz), true)
		grids.append(grid)

	# Block ONLY the wall-plane door pocket bands permanently and record ONLY walkable center-throat
	# cells so paths always thread through the open leaf gap (never grazing retracted door leaves).
	_door_cells.clear()
	for id in DOOR_REGIONS:
		var reg: Dictionary = DOOR_REGIONS[id]
		var fi := int(reg.floor)
		var grid: AStarGrid2D = grids[fi]
		var min_v: Vector2 = reg.min
		var max_v: Vector2 = reg.max
		var wmin: Vector2 = reg.wall_min
		var wmax: Vector2 = reg.wall_max
		var fc0 := _local_to_cell(fi, Vector3(wmin.x, 0.0, wmin.y))
		var fc1 := _local_to_cell(fi, Vector3(wmax.x, 0.0, wmax.y))
		var cells: Array[Vector2i] = []
		for ix in range(mini(fc0.x, fc1.x), maxi(fc0.x, fc1.x) + 1):
			for iz in range(mini(fc0.y, fc1.y), maxi(fc0.y, fc1.y) + 1):
				var cv := Vector2i(ix, iz)
				if not grid.is_in_boundsv(cv) or grid.is_point_solid(cv):
					continue
				var cp := _cell_to_local(fi, cv)
				if cp.x < wmin.x or cp.x > wmax.x or cp.z < wmin.y or cp.z > wmax.y:
					continue
				if cp.x >= min_v.x and cp.x <= max_v.x and cp.z >= min_v.y and cp.z <= max_v.y:
					cells.append(cv)
				else:
					grid.set_point_solid(cv, true)
		_door_cells[id] = {"floor": fi, "cells": cells}

	baked = true
	_door_sig = -1
	_sync_doors(doors)
	bake_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	return true

func _sync_doors(doors):
	if not baked or doors == null:
		return
	var sig := door_signature(doors)
	if sig == _door_sig:
		return
	_door_sig = sig
	for i in DOOR_IDS.size():
		var id: String = DOOR_IDS[i]
		if not _door_cells.has(id):
			continue
		var entry: Dictionary = _door_cells[id]
		var grid: AStarGrid2D = grids[int(entry.floor)]
		var blocked := ((sig & (1 << i)) != 0)
		for cell in entry.cells:
			if grid.is_in_boundsv(cell):
				grid.set_point_solid(cell, blocked)

func _nearest_walkable(
	grid: AStarGrid2D,
	floor_idx: int,
	start: Vector2i,
	orig_local: Vector3,
	space: PhysicsDirectSpaceState3D,
	excl: Array[RID],
	max_r := 5
) -> Vector2i:
	if not grid.is_point_solid(start):
		return start
	var fy := float(FLOOR_SPECS[floor_idx].y)
	var ray_from := to_world(Vector3(orig_local.x, fy + 0.9, orig_local.z))
	var best_clear := Vector2i(-1, -1)
	var best_clear_d := INF
	var best_any := Vector2i(-1, -1)
	var best_any_d := INF
	for r in range(1, max_r + 1):
		for dx in range(-r, r + 1):
			for dz in range(-r, r + 1):
				if abs(dx) != r and abs(dz) != r:
					continue
				var c := Vector2i(start.x + dx, start.y + dz)
				if not grid.is_in_boundsv(c) or grid.is_point_solid(c):
					continue
				var d := float(dx * dx + dz * dz)
				if r <= 2 and d < best_any_d:
					best_any_d = d
					best_any = c
				if space != null:
					var cp := _cell_to_local(floor_idx, c)
					var q := PhysicsRayQueryParameters3D.create(ray_from, to_world(Vector3(cp.x, fy + 0.9, cp.z)), 1, excl)
					q.collide_with_areas = false
					if not space.intersect_ray(q).is_empty():
						continue
				if d < best_clear_d:
					best_clear_d = d
					best_clear = c
		if best_clear.x >= 0:
			return best_clear
	return best_any

func _has_clear_corridor(grid: AStarGrid2D, a: Vector2i, b: Vector2i) -> bool:
	var x0 := a.x
	var y0 := a.y
	var x1 := b.x
	var y1 := b.y
	var dx := absi(x1 - x0)
	var dy := absi(y1 - y0)
	var sx := 1 if x0 < x1 else -1
	var sy := 1 if y0 < y1 else -1
	var err := dx - dy
	var cx := x0
	var cy := y0
	while true:
		if not grid.is_in_boundsv(Vector2i(cx, cy)) or grid.is_point_solid(Vector2i(cx, cy)):
			return false
		if cx == x1 and cy == y1:
			break
		var e2 := err * 2
		var step_x := e2 > -dy
		var step_y := e2 < dx
		if step_x and step_y:
			# Supercover: check both orthogonal corner cells so paths never clip furniture edges
			if not grid.is_in_boundsv(Vector2i(cx + sx, cy)) or grid.is_point_solid(Vector2i(cx + sx, cy)):
				return false
			if not grid.is_in_boundsv(Vector2i(cx, cy + sy)) or grid.is_point_solid(Vector2i(cx, cy + sy)):
				return false
			err += dx - dy
			cx += sx
			cy += sy
		elif step_x:
			err -= dy
			cx += sx
		else:
			err += dx
			cy += sy
	return true

func _polyline_length(start_pt: Vector3, pts: Array[Vector3]) -> float:
	var total := 0.0
	var prev := start_pt
	for p in pts:
		total += Vector2(p.x - prev.x, p.z - prev.z).length()
		prev = p
	return total

func find_path_on_floor(floor_idx: int, from_local: Vector3, to_local: Vector3, pilot: Node3D = null) -> Array[Vector3]:
	if not baked or floor_idx < 0 or floor_idx >= grids.size():
		return []
	var grid: AStarGrid2D = grids[floor_idx]
	var fy := float(FLOOR_SPECS[floor_idx].y)
	var sn := _space_node()
	var space := sn.get_world_3d().direct_space_state if (sn != null and sn.is_inside_tree()) else null
	var excl: Array[RID] = []
	if is_instance_valid(pilot) and pilot is CollisionObject3D:
		excl.append((pilot as CollisionObject3D).get_rid())

	var raw_s := _local_to_cell(floor_idx, from_local)
	var raw_e := _local_to_cell(floor_idx, to_local)
	var s_cell := _nearest_walkable(grid, floor_idx, raw_s, from_local, space, excl, 5)
	var e_cell := _nearest_walkable(grid, floor_idx, raw_e, to_local, space, excl, 5)
	if s_cell.x < 0 or e_cell.x < 0:
		return []
	var goal_exact := Vector3(to_local.x, fy, to_local.z)
	if s_cell == e_cell:
		return [goal_exact if not grid.is_point_solid(raw_e) else _cell_to_local(floor_idx, e_cell)]
	if not grid.is_point_solid(raw_s) and not grid.is_point_solid(raw_e) and _has_clear_corridor(grid, s_cell, e_cell):
		return [goal_exact]

	var pts: Array[Vector2i] = grid.get_id_path(s_cell, e_cell)
	if pts.is_empty():
		return []

	var smoothed: Array[Vector2i] = [pts[0]]
	var anchor := 0
	while anchor < pts.size() - 1:
		var furthest := pts.size() - 1
		while furthest > anchor + 1 and not _has_clear_corridor(grid, pts[anchor], pts[furthest]):
			furthest -= 1
		smoothed.append(pts[furthest])
		anchor = furthest

	var out: Array[Vector3] = []
	for i in smoothed.size():
		var wp := _cell_to_local(floor_idx, smoothed[i])
		if i == 0 and Vector2(wp.x - from_local.x, wp.z - from_local.z).length() < 0.45 and smoothed.size() > 1:
			continue
		out.append(wp)

	if not out.is_empty() and not grid.is_point_solid(raw_e):
		var last_c: Vector2i = smoothed[-1]
		if last_c == raw_e or _has_clear_corridor(grid, last_c, raw_e):
			out[-1] = goal_exact
	return out

func plan_path(from_atrium: Vector3, to_atrium: Vector3, doors = null, pilot: Node3D = null) -> Array[Vector3]:
	if not ensure_baked(world_node, doors, pilot):
		return []
	var s_stair := detect_stair_link(from_atrium)
	var g_stair := detect_stair_link(to_atrium)
	var sf := floor_for_pos(from_atrium)
	var gf := floor_for_pos(to_atrium)

	# Fast path: same floor, neither endpoint mid-stair
	if s_stair < 0 and g_stair < 0 and sf == gf:
		var direct := find_path_on_floor(sf, from_atrium, to_atrium, pilot)
		if not direct.is_empty():
			return direct

	# Both endpoints on the exact same staircase flight
	if s_stair >= 0 and s_stair == g_stair:
		return [to_atrium]

	# Portal-graph Dijkstra: 0 = START, 1 = GOAL, 2+2*i = link[i].a, 3+2*i = link[i].b
	var n_links := STAIR_LINKS.size()
	var n_nodes := 2 + n_links * 2
	var node_floor: Array[int] = [sf, gf]
	var node_pos: Array[Vector3] = [from_atrium, to_atrium]
	for link in STAIR_LINKS:
		node_floor.append(int(link.a_floor))
		node_pos.append(link.a_pos)
		node_floor.append(int(link.b_floor))
		node_pos.append(link.b_pos)

	var adj: Array = []
	for _i in n_nodes:
		adj.append([])

	# Stair link edges (bidirectional)
	for i in n_links:
		var ia := 2 + i * 2
		var ib := ia + 1
		var link: Dictionary = STAIR_LINKS[i]
		var c := float(link.cost)
		var leg_ab: Array[Vector3] = [link.b_pos]
		var leg_ba: Array[Vector3] = [link.a_pos]
		adj[ia].append({"to": ib, "cost": c, "leg": leg_ab})
		adj[ib].append({"to": ia, "cost": c, "leg": leg_ba})

	# START edges
	if s_stair >= 0:
		var sa := 2 + s_stair * 2
		var sb := sa + 1
		var la: Vector3 = STAIR_LINKS[s_stair].a_pos
		var lb: Vector3 = STAIR_LINKS[s_stair].b_pos
		var leg_sa: Array[Vector3] = [la]
		var leg_sb: Array[Vector3] = [lb]
		adj[0].append({"to": sa, "cost": from_atrium.distance_to(la), "leg": leg_sa})
		adj[0].append({"to": sb, "cost": from_atrium.distance_to(lb), "leg": leg_sb})
	else:
		for p_idx in range(2, n_nodes):
			if node_floor[p_idx] == sf:
				var leg := find_path_on_floor(sf, from_atrium, node_pos[p_idx], pilot)
				if not leg.is_empty():
					adj[0].append({"to": p_idx, "cost": _polyline_length(from_atrium, leg), "leg": leg})
		if sf == gf and g_stair < 0:
			var leg_g := find_path_on_floor(sf, from_atrium, to_atrium, pilot)
			if not leg_g.is_empty():
				adj[0].append({"to": 1, "cost": _polyline_length(from_atrium, leg_g), "leg": leg_g})

	# GOAL edges
	if g_stair >= 0:
		var ga := 2 + g_stair * 2
		var gb := ga + 1
		var gla: Vector3 = STAIR_LINKS[g_stair].a_pos
		var glb: Vector3 = STAIR_LINKS[g_stair].b_pos
		var leg_ga: Array[Vector3] = [to_atrium]
		var leg_gb: Array[Vector3] = [to_atrium]
		adj[ga].append({"to": 1, "cost": gla.distance_to(to_atrium), "leg": leg_ga})
		adj[gb].append({"to": 1, "cost": glb.distance_to(to_atrium), "leg": leg_gb})
	else:
		for p_idx in range(2, n_nodes):
			if node_floor[p_idx] == gf:
				var leg := find_path_on_floor(gf, node_pos[p_idx], to_atrium, pilot)
				if not leg.is_empty():
					adj[p_idx].append({"to": 1, "cost": _polyline_length(node_pos[p_idx], leg), "leg": leg})

	# Same-floor portal-to-portal edges
	for u in range(2, n_nodes):
		for v in range(u + 1, n_nodes):
			if node_floor[u] != node_floor[v]:
				continue
			var leg_uv := find_path_on_floor(node_floor[u], node_pos[u], node_pos[v], pilot)
			if not leg_uv.is_empty():
				var cost_uv := _polyline_length(node_pos[u], leg_uv)
				adj[u].append({"to": v, "cost": cost_uv, "leg": leg_uv})
				var leg_vu: Array[Vector3] = []
				for k in range(leg_uv.size() - 2, -1, -1):
					leg_vu.append(leg_uv[k])
				leg_vu.append(node_pos[u])
				adj[v].append({"to": u, "cost": cost_uv, "leg": leg_vu})

	var dist: Array[float] = []
	var prev: Array[int] = []
	var prev_leg: Array = []
	var used: Array[bool] = []
	for _i in n_nodes:
		dist.append(INF)
		prev.append(-1)
		prev_leg.append([])
		used.append(false)
	dist[0] = 0.0

	for _step in n_nodes:
		var u := -1
		var best := INF
		for i in n_nodes:
			if not used[i] and dist[i] < best:
				best = dist[i]
				u = i
		if u < 0 or u == 1:
			break
		used[u] = true
		for edge in adj[u]:
			var v := int(edge.to)
			var cand := dist[u] + float(edge.cost)
			if cand < dist[v]:
				dist[v] = cand
				prev[v] = u
				prev_leg[v] = edge.leg

	if dist[1] == INF:
		return []

	var chain: Array = []
	var cur := 1
	while cur != 0 and cur >= 0:
		chain.push_front(prev_leg[cur])
		cur = prev[cur]

	var out: Array[Vector3] = []
	for leg in chain:
		for wp in leg:
			if out.is_empty() or out[-1].distance_to(wp) >= 0.20:
				out.append(wp)
	return out

func plan_path_world(from_global: Vector3, to_global: Vector3, doors = null, pilot: Node3D = null) -> Array[Vector3]:
	var local_path := plan_path(to_atrium(from_global), to_atrium(to_global), doors, pilot)
	var out: Array[Vector3] = []
	for pt in local_path:
		out.append(to_world(pt))
	return out

func find_path(ref_node: Node3D, from_local: Vector3, to_local: Vector3, doors = null, pilot: Node3D = null) -> Array[Vector3]:
	if ref_node != null and not is_instance_valid(world_node):
		_fallback_ref = ref_node
	return plan_path(from_local, to_local, doors, pilot)
