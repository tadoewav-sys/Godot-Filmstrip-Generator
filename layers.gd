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
		"travel_x": 0, "travel_y": 0, "turn": 0}
