extends RefCounted

# Templates are ordered back to front. A clear color override uses the original palette.
static func defaults(kind: int) -> Array[Dictionary]:
	match kind:
		0: return [make("Ticks", "knob_ticks"), make("Arc track", "knob_track"),
			make("Progress arc", "knob_fill"), make("Shadow", "knob_shadow"),
			make("Cap", "knob_cap"), make("Indicator", "knob_indicator")]
		1, 2: return [make("Ticks", "rail_ticks"), make("Track", "rail_track"),
			make("Fill", "rail_fill"), make("Handle", "rail_handle"), make("Handle mark", "rail_mark")]
		3: return [make("Housing", "meter_body"), make("Unlit segments", "meter_unlit"),
			make("Lit segments", "meter_lit"), make("Ticks", "meter_ticks")]
		4: return [make("Housing", "button_body"), make("Face", "button_face"), make("Power icon", "button_icon")]
		5: return [make("Track", "toggle_track"), make("Thumb shadow", "toggle_shadow"), make("Thumb", "toggle_thumb")]
	return []

static func make(label: String, role: String, color: Color = Color.WHITE, custom_color := false) -> Dictionary:
	return {"name": label, "role": role, "visible": true, "color": color, "custom_color": custom_color,
		"opacity": 100, "scale": 100, "x": 0, "y": 0, "rotation": 0,
		"travel_x": 0, "travel_y": 0, "turn": 0, "pivot_x": 0, "pivot_y": 0, "keys": []}

const MAX_LAYERS := 32
const KEY_RANGE := 10000
const MAX_KEYS := 256
const POSE_FIELDS := ["x", "y", "rotation", "scale", "opacity"]

# Keys are stored in ascending order. The simple motion fields supply implicit endpoints.
static func pose(layer: Dictionary, value: float) -> Dictionary:
	var start := base_pose(layer, 0.0)
	var keys: Array = layer.get("keys", [])
	if keys.is_empty():
		return base_pose(layer, value)
	var cursor := value * KEY_RANGE
	for next in keys:
		if cursor < next.at:
			return interpolate(start, next, cursor)
		start = next
	return interpolate(start, base_pose(layer, 1.0), cursor)

static func base_pose(layer: Dictionary, value: float) -> Dictionary:
	return {"at": roundi(value * KEY_RANGE), "ease": 0,
		"x": layer.x + layer.travel_x * value, "y": layer.y + layer.travel_y * value,
		"rotation": layer.rotation + layer.turn * value, "scale": layer.scale, "opacity": layer.opacity}

static func interpolate(start: Dictionary, end: Dictionary, cursor: float) -> Dictionary:
	if cursor <= start.at:
		return start
	if cursor >= end.at:
		return end
	var weight := inverse_lerp(start.at, end.at, cursor)
	match start.ease:
		1: weight = smoothstep(0.0, 1.0, weight)
		2: return start
	var result := {}
	for field in POSE_FIELDS:
		result[field] = lerpf(start[field], end[field], weight)
	return result
