extends RefCounted

const LABELS := {
	"cargo": "Cargo bay",
	"atrium": "Atrium",
	"corridor": "East corridor",
	"lab": "Research lab",
	"chamber": "Dynamics chamber",
	"upper_passage": "Upper passage",
}

const ADJACENCY := {
	"cargo": {"atrium": "dock_door"},
	"atrium": {"cargo": "dock_door", "corridor": "corridor_door", "upper_passage": "gallery_door"},
	"corridor": {"atrium": "corridor_door", "lab": "lab_door"},
	"lab": {"corridor": "lab_door", "upper_passage": null, "chamber": null},
	"chamber": {"lab": null},
	"upper_passage": {"atrium": "gallery_door", "lab": null},
}

const STATION_BOUNDS_MIN := Vector3(-19.4, 0.0, -14.4)
const STATION_BOUNDS_MAX := Vector3(65.6, 14.5, 42.6)

const HEADERS := {
	"cargo": "04   /   CARGO LAB",
	"atrium": "01   /   ATRIUM",
	"corridor": "02   /   EAST CORRIDOR",
	"lab": "03   /   RESEARCH LAB",
	"chamber": "05   /   DYNAMICS CHAMBER",
	"upper_passage": "02   /   UPPER PASSAGE",
}

static func room_at(world_pos: Vector3, dock: Transform3D) -> String:
	if world_pos.z < 14.0:
		return "cargo"
	var p: Vector3 = dock.affine_inverse() * world_pos
	if p.x < 20.0:
		return "atrium"
	if p.x < 32.0:
		return "upper_passage" if p.y >= 3.4 else "corridor"
	if p.x >= 48.0:
		return "chamber"
	return "lab"

static func room_label(id: String) -> String:
	return str(LABELS.get(id, "Atrium"))

static func room_header(id: String) -> String:
	return str(HEADERS.get(id, "01   /   ATRIUM"))
