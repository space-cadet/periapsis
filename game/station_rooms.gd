extends RefCounted

const LABELS := {
	"cargo": "Cargo bay",
	"atrium": "Atrium",
	"corridor": "East corridor",
	"lab": "Research lab",
	"upper_passage": "Upper passage",
}

const HEADERS := {
	"cargo": "04   /   CARGO LAB",
	"atrium": "01   /   ATRIUM",
	"corridor": "02   /   EAST CORRIDOR",
	"lab": "03   /   RESEARCH LAB",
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
	return "lab"

static func room_label(id: String) -> String:
	return str(LABELS.get(id, "Atrium"))

static func room_header(id: String) -> String:
	return str(HEADERS.get(id, "01   /   ATRIUM"))
