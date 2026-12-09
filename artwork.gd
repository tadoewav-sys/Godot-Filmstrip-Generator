extends Control
## Shared vector artwork for the live canvas, thumbnails, and PNG renderer.

const Layers = preload("res://layers.gd")

var paint: Dictionary
var paint_opacity := 100.0
var settings: Dictionary = {}
var value := 0.0
var fill_frame := false

var frame_clip: Control
var surface: Control
var scale_factor := 0.0

func _ready() -> void:
	frame_clip = Control.new()
	frame_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame_clip.clip_contents = true
	add_child(frame_clip)
	surface = Control.new()
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	surface.draw.connect(draw_frame)
	frame_clip.add_child(surface)
	resized.connect(layout_frame)
	layout_frame()

func display(config: Dictionary, position_value: float) -> void:
	settings = config
	value = position_value
	if is_node_ready():
		layout_frame()

func layout_frame() -> void:
	if settings.is_empty():
		return
	var frame := Vector2(settings.width, settings.height)
	var bounds := size if fill_frame else size - Vector2.ONE * 12.0
	scale_factor = maxf(0.0, minf(bounds.x / frame.x, bounds.y / frame.y))
	frame_clip.size = frame * scale_factor
	frame_clip.position = (size - frame_clip.size) / 2.0
	surface.size = frame_clip.size
	surface.queue_redraw()

func draw_frame() -> void:
	if scale_factor <= 0.0:
		return
	if not settings.transparent:
		surface.draw_rect(Rect2(Vector2.ZERO, frame_clip.size), Color("#121620"))
	var unit := minf(settings.width, settings.height) / 100.0
	var layers: Array = settings.layers if settings.has("layers") else Layers.defaults(settings.kind)
	for layer in layers:
		if not layer.visible:
			continue
		var pose := Layers.pose(layer, value)
		if pose.opacity <= 0.0:
			continue
		paint = layer
		paint_opacity = pose.opacity
		var offset := Vector2(pose.x, pose.y)
		var pixels: float = scale_factor * pose.scale / 100.0
		var origin := frame_clip.size / 2.0 + offset * scale_factor
		if layer.role == "image":
			var pivot := Vector2(layer.pivot_x, layer.pivot_y)
			var texture: ImageTexture = layer.texture
			surface.draw_set_transform(origin + pivot * scale_factor, deg_to_rad(pose.rotation), Vector2.ONE * pixels)
			surface.draw_texture(texture, -texture.get_size() / 2.0 - pivot, tone(Color.WHITE))
		else:
			surface.draw_set_transform(origin, deg_to_rad(pose.rotation), Vector2.ONE * unit * pixels)
			draw_layer(layer.role)

func tone(base: Color) -> Color:
	var color: Color = paint.color if paint.custom_color else base
	color.a *= paint_opacity / 100.0
	return color

func rounded(rect: Rect2, radius: int, color: Color, border: Color = Color.TRANSPARENT) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = tone(color)
	box.border_color = tone(border) if border.a > 0.0 else border
	box.set_border_width_all(0 if border.a == 0.0 else 1)
	box.set_corner_radius_all(radius)
	box.corner_detail = 12
	surface.draw_style_box(box, rect)

func draw_layer(role: String) -> void:
	var accent: Color = settings.accent
	var body: Color = settings.body
	match role:
		"circle":
			surface.draw_circle(Vector2.ZERO, 12.0, tone(accent), true, -1.0, true)
		"rectangle":
			rounded(Rect2(-18, -10, 36, 20), 3, accent)
		"line":
			surface.draw_line(Vector2(-18, 0), Vector2(18, 0), tone(accent), 2.0, true)
		_:
			match settings.kind:
				0: knob(role, accent, body)
				1, 2: rail(role, accent, body, settings.kind == 2)
				3: meter(role, accent, body)
				4: push_button(role, accent, body)
				5: toggle(role, accent, body)

func knob(role: String, accent: Color, body: Color) -> void:
	var sweep := deg_to_rad(settings.sweep)
	var start := PI / 2.0 + (TAU - sweep) / 2.0
	var angle := start + sweep * value
	match role:
		"knob_ticks":
			if settings.ticks:
				for index in range(21):
					var direction := Vector2.from_angle(start + sweep * index / 20.0)
					var outer := 46.0 if index % 5 == 0 else 44.5
					surface.draw_line(direction * 42.0, direction * outer, tone(Color("#687384")), 0.7, true)
		"knob_track":
			surface.draw_arc(Vector2.ZERO, 37.5, start, start + sweep, 110, tone(Color("#303949")), 2.0, true)
		"knob_fill":
			if value > 0.0:
				surface.draw_arc(Vector2.ZERO, 37.5, start, angle, 110, tone(accent), 2.0, true)
		"knob_shadow":
			surface.draw_circle(Vector2(0, 2), 33.0, tone(Color("#080a11")), true, -1.0, true)
		"knob_cap":
			surface.draw_circle(Vector2.ZERO, 32.0, tone(body.lightened(0.18)), true, -1.0, true)
			surface.draw_circle(Vector2.ZERO, 30.8, tone(body.darkened(0.2)), true, -1.0, true)
			for radius in range(29, 0, -1):
				surface.draw_circle(Vector2(0, -1.4), float(radius), tone(body.lightened(0.12 * (30 - radius) / 30.0)), true, -1.0, true)
			surface.draw_arc(Vector2.ZERO, 30.0, PI + 0.35, TAU - 0.35, 70, tone(body.lightened(0.32)), 0.7, true)
		"knob_indicator":
			var direction := Vector2.from_angle(angle)
			surface.draw_line(direction * 18.0, direction * 26.0, tone(accent), 2.4, true)
			surface.draw_circle(direction * 26.0, 1.2, tone(accent), true, -1.0, true)

func rail(role: String, accent: Color, body: Color, vertical: bool) -> void:
	var direction := Vector2.UP if vertical else Vector2.RIGHT
	var position := direction * lerpf(-33.0, 33.0, value)
	match role:
		"rail_ticks":
			if settings.ticks:
				var cross := direction.orthogonal()
				for index in range(11):
					var base := direction * lerpf(-33.0, 33.0, index / 10.0)
					surface.draw_line(base + cross * 10.0, base + cross * (14.0 if index % 5 == 0 else 12.0), tone(Color("#687384")), 0.8, true)
		"rail_track":
			var track := Rect2(-4, -38, 8, 76) if vertical else Rect2(-38, -4, 76, 8)
			rounded(track, 4, Color("#0a0d15"), Color("#3d485a"))
		"rail_fill":
			if value > 0.0:
				surface.draw_line(direction * -33.0, position, tone(accent), 2.0, true)
		"rail_handle":
			if vertical:
				rounded(Rect2(position + Vector2(-15, -9), Vector2(30, 18)), 4, body, body.lightened(0.35))
			else:
				surface.draw_circle(position, 8.5, tone(body.lightened(0.4)), true, -1.0, true)
				surface.draw_circle(position, 7.3, tone(body), true, -1.0, true)
		"rail_mark":
			if vertical:
				surface.draw_line(position + Vector2(-9, 0), position + Vector2(9, 0), tone(accent), 1.4, true)
			else:
				surface.draw_circle(position, 2.4, tone(accent), true, -1.0, true)

func meter(role: String, accent: Color, body: Color) -> void:
	var active := roundi(value * 16)
	match role:
		"meter_body":
			rounded(Rect2(-14, -44, 28, 88), 7, body.darkened(0.6), body.lightened(0.2))
		"meter_unlit", "meter_lit":
			var lit := role == "meter_lit"
			for index in range(active if lit else 16):
				var color := body.lightened(0.08)
				if lit:
					color = accent if index < 12 else Color("#fbd078").lerp(Color("#ff7467"), (index - 12) / 3.0)
				rounded(Rect2(-9, 35 - index * 4.9, 18, 3.2), 1, color)
		"meter_ticks":
			if settings.ticks:
				for index in range(0, 16, 5):
					var y := 36.6 - index * 4.9
					surface.draw_line(Vector2(18, y), Vector2(23, y), tone(Color("#687384")), 0.8, true)

func push_button(role: String, accent: Color, body: Color) -> void:
	match role:
		"button_body":
			rounded(Rect2(-33, -22, 66, 46), 11, Color("#080a11"), body.lightened(0.2))
		"button_face":
			rounded(Rect2(-30, -20 + 2 * value, 60, 40), 9, body.lerp(accent.darkened(0.78), value), body.lightened(0.35).lerp(accent, value))
		"button_icon":
			var light := tone(body.lightened(0.65).lerp(accent, value))
			surface.draw_arc(Vector2(0, 1), 8.5, -0.92, PI + 0.92, 32, light, 1.6, true)
			surface.draw_line(Vector2(0, -12), Vector2(0, -1), light, 1.8, true)

func toggle(role: String, accent: Color, body: Color) -> void:
	var center := Vector2(lerpf(-17, 17, value), 0)
	match role:
		"toggle_track":
			rounded(Rect2(-34, -17, 68, 34), 17, body.darkened(0.5).lerp(accent.darkened(0.62), value), body.lightened(0.22).lerp(accent, value))
		"toggle_shadow":
			surface.draw_circle(center + Vector2(0, 1), 13.5, tone(Color("#111520")), true, -1.0, true)
		"toggle_thumb":
			surface.draw_circle(center, 12.5, tone(body.lightened(0.58).lerp(accent, value)), true, -1.0, true)
