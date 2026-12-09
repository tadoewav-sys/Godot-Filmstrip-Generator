extends VBoxContainer

signal artwork_changed
signal selection_changed(layer: Dictionary)
signal edit_recorded(key: String)
signal png_requested
signal reset_requested

const Layers = preload("res://layers.gd")
const MAX_LAYERS := Layers.MAX_LAYERS

var layers: Array[Dictionary]
var selected := -1
var list: ItemList
var properties: VBoxContainer
var name_field: LineEdit
var visible_field: CheckButton
var tint_field: CheckButton
var color_picker: ColorPickerButton
var numeric_fields: Dictionary = {}
var front_button: Button
var back_button: Button
var duplicate_button: Button
var delete_button: Button
var add_menu: MenuButton
var pivot_fields: HBoxContainer
var reset_dialog: ConfirmationDialog

func _ready() -> void:
	add_theme_constant_override("separation", 7)
	var header := Label.new()
	header.text = "LAYERS · FRONT TO BACK"
	header.add_theme_font_size_override("font_size", 12)
	add_child(header)

	list = ItemList.new()
	list.custom_minimum_size.y = 142
	list.item_selected.connect(func(index: int): select(layers.size() - 1 - index))
	add_child(list)

	var toolbar := HBoxContainer.new()
	add_child(toolbar)
	add_menu = MenuButton.new()
	add_menu.text = "+ Add"
	toolbar.add_child(add_menu)
	for shape in ["Circle", "Rectangle", "Line"]:
		add_menu.get_popup().add_item(shape)
	add_menu.get_popup().add_separator()
	add_menu.get_popup().add_item("Import PNG…", 10)
	add_menu.get_popup().id_pressed.connect(func(id: int):
		if id == 10:
			png_requested.emit()
		else:
			add_shape(id))
	front_button = action(toolbar, "↑", "Bring forward", move_layer.bind(1))
	back_button = action(toolbar, "↓", "Send backward", move_layer.bind(-1))
	duplicate_button = action(toolbar, "⧉", "Duplicate selected layer", duplicate_layer)
	delete_button = action(toolbar, "×", "Delete selected layer", delete_layer)

	properties = VBoxContainer.new()
	add_child(properties)
	name_field = LineEdit.new()
	name_field.placeholder_text = "Layer name"
	name_field.max_length = 40
	name_field.text_changed.connect(rename_layer)
	properties.add_child(name_field)
	visible_field = checkbox("Visible", "visible")
	var palette := HBoxContainer.new()
	properties.add_child(palette)
	tint_field = checkbox("Custom color", "custom_color", palette)
	color_picker = ColorPickerButton.new()
	color_picker.custom_minimum_size = Vector2(50, 29)
	color_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	color_picker.edit_alpha = false
	color_picker.color_changed.connect(func(color: Color): update_layer("color", color))
	palette.add_child(color_picker)

	var appearance := pair()
	number(appearance, "Opacity (%)", "opacity", 0, 100)
	number(appearance, "Scale (%)", "scale", 5, 400)
	var offset := pair()
	number(offset, "X offset (px)", "x", -1024, 1024)
	number(offset, "Y offset (px)", "y", -1024, 1024)
	number(properties, "Rotation (°)", "rotation", -360, 360)
	pivot_fields = pair()
	number(pivot_fields, "Pivot X (px)", "pivot_x", -2048, 2048)
	number(pivot_fields, "Pivot Y (px)", "pivot_y", -2048, 2048)
	var motion := Label.new()
	motion.text = "MOTION OVER FRAME RANGE"
	motion.add_theme_font_size_override("font_size", 12)
	properties.add_child(motion)
	var travel := pair()
	number(travel, "X travel (px)", "travel_x", -1024, 1024)
	number(travel, "Y travel (px)", "travel_y", -1024, 1024)
	number(properties, "Extra rotation (°)", "turn", -1080, 1080)
	action(self, "Restore default layers…", "Restore the original layer stack for this control",
		func(): reset_dialog.popup_centered())
	reset_dialog = ConfirmationDialog.new()
	reset_dialog.title = "Restore default layers"
	reset_dialog.dialog_text = "Replace this control's layer stack with its defaults?"
	reset_dialog.confirmed.connect(func(): reset_requested.emit())
	add_child(reset_dialog)

func action(parent: Node, text: String, hint: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.tooltip_text = hint
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

func checkbox(text: String, key: String, parent: Node = null) -> CheckButton:
	var button := CheckButton.new()
	button.text = text
	button.toggled.connect(func(enabled: bool): update_layer(key, enabled))
	(properties if parent == null else parent).add_child(button)
	return button

func pair() -> HBoxContainer:
	var fields := HBoxContainer.new()
	properties.add_child(fields)
	return fields

func number(parent: Node, caption: String, key: String, minimum: int, maximum: int) -> void:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(column)
	var label := Label.new()
	label.text = caption
	label.add_theme_font_size_override("font_size", 12)
	column.add_child(label)
	var field := SpinBox.new()
	field.min_value = minimum
	field.max_value = maximum
	field.value_changed.connect(func(value: float): update_layer(key, int(value)))
	column.add_child(field)
	numeric_fields[key] = field

func show_stack(stack: Array[Dictionary], index: int = -1) -> void:
	layers = stack
	select(clampi(index if index >= 0 else layers.size() - 1, -1, layers.size() - 1))

func select(index: int) -> void:
	selected = index
	rebuild_list()
	var has_selection := selected >= 0
	properties.visible = has_selection
	add_menu.disabled = layers.size() >= MAX_LAYERS
	front_button.disabled = not has_selection or selected == layers.size() - 1
	back_button.disabled = not has_selection or selected == 0
	duplicate_button.disabled = not has_selection or add_menu.disabled
	delete_button.disabled = not has_selection
	if not has_selection:
		selection_changed.emit({})
		return
	var layer := layers[selected]
	name_field.text = layer.name
	visible_field.set_pressed_no_signal(layer.visible)
	tint_field.set_pressed_no_signal(layer.custom_color)
	color_picker.color = layer.color
	color_picker.disabled = not layer.custom_color
	for key in numeric_fields:
		numeric_fields[key].set_value_no_signal(layer.get(key, 0))
	pivot_fields.visible = layer.role == "image"
	selection_changed.emit(layer)

func item_text(layer: Dictionary) -> String:
	var label: String = layer.name if not layer.name.strip_edges().is_empty() else "Untitled layer"
	return label if layer.visible else label + " (hidden)"

func rebuild_list() -> void:
	list.clear()
	for index in range(layers.size() - 1, -1, -1):
		list.add_item(item_text(layers[index]))
	if selected >= 0:
		list.select(layers.size() - 1 - selected)
		list.ensure_current_is_visible()

func rename_layer(new_name: String) -> void:
	layers[selected].name = new_name
	list.set_item_text(layers.size() - 1 - selected, item_text(layers[selected]))
	selection_changed.emit(layers[selected])
	edit_recorded.emit("layer_name")

func update_layer(key: String, value: Variant) -> void:
	layers[selected][key] = value
	if key == "visible":
		list.set_item_text(layers.size() - 1 - selected, item_text(layers[selected]))
	if key == "custom_color":
		color_picker.disabled = not value
	edit_recorded.emit("layer_" + key)
	artwork_changed.emit()

func add_shape(id: int) -> void:
	var shape: String = ["Circle", "Rectangle", "Line"][id]
	insert_layer(Layers.make(shape, shape.to_lower()))

func add_image(label: String, texture: ImageTexture) -> void:
	var layer := Layers.make(label.left(40), "image")
	layer.texture = texture
	insert_layer(layer)

func insert_layer(layer: Dictionary) -> void:
	if layers.size() >= MAX_LAYERS:
		return
	layers.insert(selected + 1, layer)
	select(selected + 1)
	edit_recorded.emit("")
	artwork_changed.emit()

func move_layer(direction: int) -> void:
	var target := selected + direction
	var layer := layers.pop_at(selected) as Dictionary
	layers.insert(target, layer)
	select(target)
	edit_recorded.emit("")
	artwork_changed.emit()

func duplicate_layer() -> void:
	var copy := layers[selected].duplicate(true)
	copy.name = (copy.name + " copy").left(40)
	layers.insert(selected + 1, copy)
	select(selected + 1)
	edit_recorded.emit("")
	artwork_changed.emit()

func delete_layer() -> void:
	layers.remove_at(selected)
	select(mini(selected, layers.size() - 1))
	edit_recorded.emit("")
	artwork_changed.emit()
