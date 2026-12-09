extends VBoxContainer

signal changed
signal seek_requested(position: float)

const Layers = preload("res://layers.gd")
const TRACK_INK := Color("#64738b")
const TRACK_ACCENT := Color("#70efd2")

var layer: Dictionary
var current_position := 0.0
var selected := -1
var track: Control
var track_label: Label
var playhead_label: Label
var key_menu: OptionButton
var add_button: Button
var delete_button: Button
var fields: VBoxContainer
var position_field: SpinBox
var easing: OptionButton
var numeric: Dictionary = {}

func _ready() -> void:
	add_theme_constant_override("separation", 8)
	track_label = Label.new()
	track_label.clip_text = true
	add_child(track_label)
	track = Control.new()
	track.custom_minimum_size.y = 37
	track.tooltip_text = "Click to scrub. Click a diamond to edit its keyframe."
	track.draw.connect(draw_track)
	track.gui_input.connect(track_input)
	add_child(track)
	playhead_label = Label.new()
	playhead_label.add_theme_font_size_override("font_size", 12)
	add_child(playhead_label)
	update_playhead(current_position)
	var actions := HBoxContainer.new()
	add_child(actions)
	add_button = button(actions, "+ Key at playhead", add_key)
	delete_button = button(actions, "Delete", delete_key)
	key_menu = OptionButton.new()
	key_menu.item_selected.connect(select_key.bind(true))
	add_child(key_menu)

	fields = VBoxContainer.new()
	add_child(fields)
	position_field = field(fields, "Key position (%)", 0, 100, 0.01)
	position_field.value_changed.connect(move_key)
	var xy := HBoxContainer.new()
	fields.add_child(xy)
	pose_field(xy, "X (px)", "x", -2048, 2048)
	pose_field(xy, "Y (px)", "y", -2048, 2048)
	pose_field(fields, "Rotation (°)", "rotation", -1440, 1440)
	var appearance := HBoxContainer.new()
	fields.add_child(appearance)
	pose_field(appearance, "Scale (%)", "scale", 5, 400)
	pose_field(appearance, "Opacity (%)", "opacity", 0, 100)
	var caption := Label.new()
	caption.text = "Interpolation to next key"
	fields.add_child(caption)
	easing = OptionButton.new()
	for option in ["Linear", "Ease in/out", "Hold"]:
		easing.add_item(option)
	easing.item_selected.connect(func(index: int): update_key("ease", index))
	fields.add_child(easing)
	show_layer({})

func button(parent: Control, text: String, callback: Callable) -> Button:
	var item := Button.new()
	item.text = text
	item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	item.pressed.connect(callback)
	parent.add_child(item)
	return item

func field(parent: Control, label: String, minimum: float, maximum: float, step: float) -> SpinBox:
	var group := VBoxContainer.new()
	group.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(group)
	var title := Label.new()
	title.text = label
	title.add_theme_font_size_override("font_size", 12)
	group.add_child(title)
	var spin := SpinBox.new()
	spin.min_value = minimum
	spin.max_value = maximum
	spin.step = step
	group.add_child(spin)
	return spin

func pose_field(parent: Control, caption: String, key: String, low: float, high: float) -> void:
	var spin := field(parent, caption, low, high, 0.01)
	numeric[key] = spin
	spin.value_changed.connect(func(value: float): update_key(key, value))

func update_playhead(position: float) -> void:
	current_position = position
	playhead_label.text = "Playhead %.2f%%" % (position * 100.0)
	track.queue_redraw()

func show_layer(next_layer: Dictionary) -> void:
	var same := is_same(layer, next_layer)
	layer = next_layer
	if not layer.is_empty() and not layer.has("keys"):
		layer.keys = []
	var count: int = layer.get("keys", []).size()
	selected = clampi(selected if same else 0, 0, count - 1) if count > 0 else -1
	track_label.text = "Select a layer in Layers" if layer.is_empty() else ("Keyframes · " + layer.name)
	reload_keys()

func reload_keys() -> void:
	var keys: Array = layer.get("keys", [])
	key_menu.clear()
	if keys.is_empty():
		key_menu.add_item("No keyframes")
	for key in keys:
		key_menu.add_item("%.2f%%" % (key.at / 100.0))
	key_menu.disabled = keys.is_empty()
	add_button.disabled = layer.is_empty()
	select_key(selected, false)

func select_key(index: int, seek: bool = false) -> void:
	selected = index
	fields.visible = index >= 0
	delete_button.disabled = index < 0
	key_menu.select(index if index >= 0 else (0 if key_menu.disabled else -1))
	if index >= 0:
		var key: Dictionary = layer.keys[index]
		position_field.set_value_no_signal(key.at / 100.0)
		for name in numeric:
			numeric[name].set_value_no_signal(key[name])
		easing.select(key.ease)
		if seek:
			seek_requested.emit(key.at / float(Layers.KEY_RANGE))
	track.queue_redraw()

func add_key() -> void:
	var at := roundi(current_position * Layers.KEY_RANGE)
	var keys: Array = layer.keys
	for index in keys.size():
		if keys[index].at == at:
			select_key(index)
			return
	if keys.size() >= Layers.MAX_KEYS:
		track_label.text = "Keyframe limit reached"
		return
	var key := Layers.pose(layer, current_position).duplicate()
	key.at = at
	key.ease = 0
	keys.append(key)
	sort_and_select(key)
	changed.emit()

func move_key(percent: float) -> void:
	var key: Dictionary = layer.keys[selected]
	var position := roundi(percent * 100.0)
	for other in layer.keys:
		if not is_same(key, other) and other.at == position:
			position_field.set_value_no_signal(key.at / 100.0)
			return
	key.at = position
	sort_and_select(key)
	seek_requested.emit(position / float(Layers.KEY_RANGE))
	changed.emit()

func sort_and_select(key: Dictionary) -> void:
	layer.keys.sort_custom(func(left: Dictionary, right: Dictionary): return left.at < right.at)
	selected = layer.keys.find(key)
	reload_keys()

func delete_key() -> void:
	layer.keys.remove_at(selected)
	selected = mini(selected, layer.keys.size() - 1)
	reload_keys()
	changed.emit()

func update_key(name: String, value: Variant) -> void:
	layer.keys[selected][name] = value
	changed.emit()

func track_x(position: float) -> float:
	return lerpf(10.0, track.size.x - 10.0, position)

func draw_track() -> void:
	var middle := track.size.y / 2.0
	track.draw_line(Vector2(10, middle), Vector2(track.size.x - 10, middle), TRACK_INK, 1.0)
	for index in 5:
		var x := track_x(index / 4.0)
		track.draw_line(Vector2(x, middle - 4), Vector2(x, middle + 4), TRACK_INK)
	var playhead := track_x(current_position)
	track.draw_line(Vector2(playhead, 0), Vector2(playhead, track.size.y), TRACK_ACCENT, 2.0)
	var keys: Array = layer.get("keys", [])
	for index in keys.size():
		var x := track_x(keys[index].at / float(Layers.KEY_RANGE))
		var points := PackedVector2Array([Vector2(x - 5, middle), Vector2(x, middle - 5),
			Vector2(x + 5, middle), Vector2(x, middle + 5)])
		track.draw_colored_polygon(points, TRACK_ACCENT if index == selected else Color.WHITE)

func track_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT or not event.pressed:
		return
	var keys: Array = layer.get("keys", [])
	var nearest := -1
	var distance := 7.0
	for index in keys.size():
		var gap := absf(track_x(keys[index].at / float(Layers.KEY_RANGE)) - event.position.x)
		if gap < distance:
			distance = gap
			nearest = index
	if nearest >= 0:
		select_key(nearest, true)
	else:
		seek_requested.emit(clampf(inverse_lerp(10.0, track.size.x - 10.0, event.position.x), 0.0, 1.0))
	track.accept_event()
