extends Control

const Artwork = preload("res://artwork.gd")
const Layers = preload("res://layers.gd")
const LayerPanel = preload("res://layer_panel.gd")
const KeyframePanel = preload("res://keyframe_panel.gd")
const StudioProject = preload("res://studio_project.gd")
const AUTOSAVE := "user://filmstrip-recovery.filmstrip"
const HISTORY_LIMIT := 80
const Stage = preload("res://stage.gd")
const TYPES = ["Knob", "Slider", "Fader", "Meter", "Button", "Toggle"]
const DESCRIPTIONS = ["Rotary control", "Horizontal track", "Vertical track", "LED level", "Momentary control", "Two-state switch"]
const INK = Color("#e6edf8")
const MUTED = Color("#93a3bc")
const ACCENT = Color("#70efd2")
const PANEL = Color("#171e2b")
const EDGE = Color("#2a3447")

var config := {"kind": 0, "width": 128, "height": 128, "frames": 61, "sweep": 270, "ticks": true,
	"accent": Color("#70efd2"), "body": Color("#323c50"), "transparent": true, "layout": 0, "reverse": false}
var layer_stacks: Array = []
var layer_panel: VBoxContainer
var keyframe_panel: VBoxContainer
var inspector_fields: Dictionary = {}
var project_path := ""
var autosave_timer: Timer
var open_project_dialog: FileDialog
var save_project_dialog: FileDialog
var import_dialog: FileDialog
var discard_dialog: ConfirmationDialog
var undo_button: Button
var redo_button: Button
var undo_stack: Array[Dictionary] = []
var redo_stack: Array[Dictionary] = []
var blank_project: Dictionary
var current_edit: Dictionary
var saved_edit: Dictionary
var pending_path := ""
var last_edit_key := ""
var last_edit_time := 0

var frame_counts := [61, 61, 61, 17, 2, 2]
var frame_index := 39
var playing := false
var elapsed := 0.0
var exporting := false
var selected_path := ""

var preview: Control
var scrubber: HSlider
var play_button: Button
var frame_readout: Label
var title: Label
var metadata: Label
var dimensions: Label
var status: Label
var strip_scroll: ScrollContainer
var thumbnails: HBoxContainer
var choices: Array[Button] = []
var thumbnail_buttons: Array[Button] = []
var frame_count: SpinBox
var sweep_field: Control
var tick_field: Control
var save_dialog: FileDialog
var export_button: Button

func _ready() -> void:
	get_window().min_size = Vector2i(940, 720)
	get_tree().auto_accept_quit = false
	theme = make_theme()
	for kind in TYPES.size():
		layer_stacks.append(Layers.defaults(kind))
	config.layers = layer_stacks[0]
	build()
	current_edit = capture_document()
	blank_project = current_edit
	saved_edit = current_edit
	refresh_history_buttons()
	refresh()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if not records_match(current_edit, saved_edit) and autosave_project() != OK:
			return
		get_tree().quit()

func card(color: Color, border: Color = EDGE, radius: int = 10, padding: int = 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_content_margin(side, padding)
	return style

func make_theme() -> Theme:
	var result := Theme.new()
	result.default_font_size = 14
	result.set_color("font_color", "Label", INK)
	for type in ["Button", "OptionButton", "CheckButton", "LineEdit", "ColorPickerButton"]:
		result.set_color("font_color", type, INK)
		result.set_color("font_hover_color", type, INK)
		result.set_color("font_pressed_color", type, ACCENT)
		result.set_color("font_hover_pressed_color", type, ACCENT)
	for type in ["Button", "OptionButton", "ColorPickerButton"]:
		result.set_stylebox("normal", type, card(Color("#202a3b"), EDGE, 7, 7))
		result.set_stylebox("hover", type, card(Color("#2a374b"), Color("#465a73"), 7, 7))
		result.set_stylebox("pressed", type, card(Color("#1b3539"), Color("#43897e"), 7, 7))
		var focus := card(Color.TRANSPARENT, ACCENT, 7)
		focus.draw_center = false
		result.set_stylebox("focus", type, focus)
	result.set_stylebox("normal", "LineEdit", card(Color("#101723"), EDGE, 7, 7))
	result.set_stylebox("slider", "HSlider", card(Color("#29364a"), Color("#29364a"), 3, 3))
	result.set_stylebox("grabber_area", "HSlider", card(ACCENT, ACCENT, 3, 3))
	result.set_stylebox("grabber_area_highlight", "HSlider", card(ACCENT, ACCENT, 3, 3))
	result.set_stylebox("panel", "ItemList", card(Color("#101723"), EDGE, 7, 5))
	result.set_stylebox("selected", "ItemList", card(Color("#1b3539"), Color("#43897e"), 5, 5))
	result.set_stylebox("selected_focus", "ItemList", card(Color("#1b3539"), ACCENT, 5, 5))
	result.set_color("font_color", "ItemList", INK)
	result.set_color("font_selected_color", "ItemList", ACCENT)
	result.set_stylebox("panel", "TabContainer", StyleBoxEmpty.new())
	result.set_stylebox("tab_selected", "TabContainer", card(Color("#1b3539"), Color("#43897e"), 6, 7))
	result.set_stylebox("tab_unselected", "TabContainer", card(Color("#202a3b"), EDGE, 6, 7))
	result.set_color("font_selected_color", "TabContainer", ACCENT)
	result.set_color("font_unselected_color", "TabContainer", MUTED)
	return result

func caption(copy: String, font_size: int = 14, color: Color = INK) -> Label:
	var label := Label.new()
	label.text = copy
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label

func stack(parent: Node, gap: int = 8) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", gap)
	parent.add_child(column)
	return column

func row(parent: Node, gap: int = 8) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", gap)
	parent.add_child(line)
	return line

func spacer(parent: Node) -> void:
	var space := Control.new()
	space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(space)

func section(parent: Node, copy: String) -> void:
	parent.add_child(caption(copy, 12, MUTED))

func build() -> void:
	var background := PanelContainer.new()
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.add_theme_stylebox_override("panel", card(Color("#101521"), Color("#101521"), 0, 18))
	add_child(background)
	var shell := stack(background, 13)
	var header := row(shell, 13)
	var mark := PanelContainer.new()
	mark.custom_minimum_size = Vector2(44, 44)
	mark.add_theme_stylebox_override("panel", card(Color("#19353a"), Color("#2c5857"), 10))
	header.add_child(mark)
	var glyph := caption("▥", 24, ACCENT)
	glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mark.add_child(glyph)
	var brand := stack(header, 1)
	brand.add_child(caption("Filmstrip Studio", 22))
	brand.add_child(caption("UI sprite sheet generator", 12, MUTED))
	spacer(header)
	build_project_toolbar(header)
	export_button = Button.new()
	export_button.text = "↓  Export PNG"
	export_button.custom_minimum_size = Vector2(138, 42)
	for state in ["normal", "hover", "pressed"]:
		export_button.add_theme_stylebox_override(state, card(ACCENT if state == "normal" else Color("#9ff8e4"), ACCENT, 8, 10))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		export_button.add_theme_color_override(state, Color("#112727"))
	header.add_child(export_button)
	export_button.pressed.connect(ask_export)
	var workspace := row(shell, 13)
	workspace.size_flags_vertical = Control.SIZE_EXPAND_FILL
	build_library(workspace)
	build_preview(workspace)
	build_inspector(workspace)
	var footer := row(shell)
	status = caption("Ready", 12, ACCENT)
	footer.add_child(status)
	spacer(footer)
	dimensions = caption("", 12, MUTED)
	footer.add_child(dimensions)
	save_dialog = FileDialog.new()
	save_dialog.title = "Export filmstrip"
	save_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	save_dialog.access = FileDialog.ACCESS_FILESYSTEM
	save_dialog.filters = PackedStringArray(["*.png ; PNG image"])
	save_dialog.file_selected.connect(export_png)
	add_child(save_dialog)

func sidebar(parent: Node, width: int) -> ScrollContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = width
	panel.add_theme_stylebox_override("panel", card(PANEL, EDGE, 10, 12))
	parent.add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	return scroll

func build_library(parent: Node) -> void:
	var column := stack(sidebar(parent, 191), 9)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	section(column, "CONTROL LIBRARY")
	for index in TYPES.size():
		var choice := Button.new()
		choice.toggle_mode = true
		choice.custom_minimum_size.y = 53
		choice.tooltip_text = TYPES[index]
		column.add_child(choice)
		choices.append(choice)
		choice.pressed.connect(select_type.bind(index))
		var content := HBoxContainer.new()
		content.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		content.offset_left = 5
		choice.add_child(content)
		var icon := Artwork.new()
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.custom_minimum_size.x = 45
		var appearance := config.duplicate()
		appearance.kind = index
		appearance.erase("layers")
		icon.display(appearance, 0.67)
		content.add_child(icon)
		var nameplate := stack(content, 0)
		nameplate.alignment = BoxContainer.ALIGNMENT_CENTER
		nameplate.mouse_filter = Control.MOUSE_FILTER_IGNORE
		nameplate.add_child(caption(TYPES[index], 14))
		nameplate.add_child(caption(DESCRIPTIONS[index], 11, MUTED))

func build_preview(parent: Node) -> void:
	var main := stack(parent, 10)
	main.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var toolbar := row(main)
	title = caption("", 21)
	toolbar.add_child(title)
	spacer(toolbar)
	metadata = caption("", 12, MUTED)
	toolbar.add_child(metadata)

	var canvas := Stage.new()
	canvas.custom_minimum_size.y = 280
	canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	canvas.add_theme_stylebox_override("panel", card(Color("#131b29"), EDGE, 9))
	main.add_child(canvas)
	preview = Artwork.new()
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	preview.offset_left = -143
	preview.offset_top = -143
	preview.offset_right = 143
	preview.offset_bottom = 143
	canvas.add_child(preview)
	var badge := caption("LIVE PREVIEW", 11, ACCENT)
	badge.position = Vector2(14, 12)
	canvas.add_child(badge)

	var transport := row(main, 10)
	play_button = Button.new()
	play_button.text = "Play"
	play_button.tooltip_text = "Play or pause the preview"
	play_button.custom_minimum_size = Vector2(62, 34)
	play_button.pressed.connect(func(): set_playing(not playing))
	transport.add_child(play_button)
	scrubber = HSlider.new()
	scrubber.scrollable = false
	scrubber.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scrubber.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	scrubber.value_changed.connect(scrub)
	transport.add_child(scrubber)
	frame_readout = caption("", 12, MUTED)
	frame_readout.custom_minimum_size.x = 113
	frame_readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	transport.add_child(frame_readout)

	var strip_panel := PanelContainer.new()
	strip_panel.add_theme_stylebox_override("panel", card(PANEL, EDGE, 9, 10))
	main.add_child(strip_panel)
	var strip := stack(strip_panel, 8)
	var strip_header := row(strip)
	section(strip_header, "FILMSTRIP")
	spacer(strip_header)
	strip_header.add_child(caption("Select a frame", 12, MUTED))
	strip_scroll = ScrollContainer.new()
	strip_scroll.custom_minimum_size.y = 88
	strip_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	strip.add_child(strip_scroll)
	thumbnails = row(strip_scroll, 6)

func number(parent: Node, label: String, key: String, minimum: int, maximum: int) -> SpinBox:
	var group := stack(parent, 4)
	group.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	group.add_child(caption(label, 12, MUTED))
	var field := SpinBox.new()
	field.min_value = minimum
	field.max_value = maximum
	field.value = config[key]
	field.value_changed.connect(func(value: float): change(key, int(value)))
	inspector_fields[key] = field
	group.add_child(field)
	return field

func checkbox(parent: Node, label: String, key: String) -> CheckButton:
	var field := CheckButton.new()
	field.text = label
	field.button_pressed = config[key]
	field.toggled.connect(func(value: bool): change(key, value))
	inspector_fields[key] = field
	parent.add_child(field)
	return field

func color_field(parent: Node, label: String, key: String) -> void:
	var group := row(parent)
	group.add_child(caption(label, 13))
	spacer(group)
	var picker := ColorPickerButton.new()
	picker.custom_minimum_size = Vector2(62, 28)
	picker.color = config[key]
	picker.edit_alpha = false
	picker.color_changed.connect(func(value: Color): change(key, value))
	inspector_fields[key] = picker
	group.add_child(picker)

func build_inspector(parent: Node) -> void:
	var sidebar_scroll := sidebar(parent, 280)
	var sidebar_card := sidebar_scroll.get_parent()
	sidebar_card.remove_child(sidebar_scroll)
	var tabs := TabContainer.new()
	sidebar_card.add_child(tabs)
	sidebar_scroll.name = "Settings"
	tabs.add_child(sidebar_scroll)
	var layer_scroll := ScrollContainer.new()
	layer_scroll.name = "Layers"
	layer_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(layer_scroll)
	layer_panel = LayerPanel.new()
	layer_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layer_scroll.add_child(layer_panel)
	layer_panel.artwork_changed.connect(refresh)
	layer_panel.reset_requested.connect(reset_layers)
	layer_panel.edit_recorded.connect(record_edit)
	layer_panel.png_requested.connect(func(): import_dialog.popup_centered_ratio(0.75))
	var keyframe_scroll := ScrollContainer.new()
	keyframe_scroll.name = "Keyframes"
	keyframe_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(keyframe_scroll)
	keyframe_panel = KeyframePanel.new()
	keyframe_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	keyframe_scroll.add_child(keyframe_panel)
	layer_panel.selection_changed.connect(update_layer_selection)
	keyframe_panel.seek_requested.connect(seek_control_value)
	keyframe_panel.changed.connect(func():
		set_playing(false)
		record_edit("")
		refresh())
	layer_panel.show_stack(config.layers)
	var column := stack(sidebar_scroll, 9)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	section(column, "APPEARANCE")
	color_field(column, "Accent", "accent")
	color_field(column, "Body", "body")
	sweep_field = number(column, "Knob sweep (°)", "sweep", 30, 360).get_parent()
	tick_field = checkbox(column, "Show tick marks", "ticks")
	column.add_child(HSeparator.new())
	section(column, "FRAME SETTINGS")
	var sizes := row(column)
	number(sizes, "Width (px)", "width", 16, 1024)
	number(sizes, "Height (px)", "height", 16, 1024)
	frame_count = number(column, "Frame count", "frames", 2, 256)
	checkbox(column, "Transparent PNG", "transparent")
	column.add_child(HSeparator.new())
	section(column, "EXPORT LAYOUT")
	var layout := OptionButton.new()
	for option in ["Vertical strip", "Horizontal strip", "Compact grid"]:
		layout.add_item(option)
	layout.item_selected.connect(func(index: int): change("layout", index))
	column.add_child(layout)
	inspector_fields.layout = layout
	checkbox(column, "Reverse frame order", "reverse")

func select_type(index: int) -> void:
	if config.kind == index:
		choices[index].set_pressed_no_signal(true)
		return
	set_playing(false)
	config.kind = index
	current_edit = capture_document()
	config.layers = layer_stacks[index]
	layer_panel.show_stack(config.layers)
	config.frames = frame_counts[index]
	frame_count.set_value_no_signal(config.frames)
	frame_count.editable = index < 4
	frame_index = 0 if index >= 4 else roundi((config.frames - 1) * 0.65)
	refresh()

func reset_layers() -> void:
	layer_stacks[config.kind] = Layers.defaults(config.kind)
	config.layers = layer_stacks[config.kind]
	layer_panel.show_stack(config.layers)
	record_edit("")
	refresh()

func change(key: String, value: Variant) -> void:
	config[key] = value
	if key == "frames":
		frame_counts[config.kind] = value
		frame_index = mini(frame_index, config.frames - 1)
	record_edit("setting_" + key)
	refresh()

func normalized(index: int, settings: Dictionary) -> float:
	var progress := float(index) / float(settings.frames - 1)
	return 1.0 - progress if settings.reverse else progress

func refresh() -> void:
	title.text = TYPES[config.kind] + " preview"
	metadata.text = "%d × %d px  •  %d frames" % [config.width, config.height, config.frames]
	sweep_field.visible = config.kind == 0
	tick_field.visible = config.kind < 4
	for index in choices.size():
		choices[index].set_pressed_no_signal(index == config.kind)
	scrubber.max_value = config.frames - 1
	var grid := sheet_cells(config)
	dimensions.text = "PNG  •  %d × %d px" % [grid.x * config.width, grid.y * config.height]
	if thumbnail_buttons.size() != config.frames:
		rebuild_strip()
	for index in thumbnail_buttons.size():
		thumbnail_buttons[index].get_child(0).get_child(0).display(config, normalized(index, config))
	show_frame(frame_index)

func rebuild_strip() -> void:
	for child in thumbnails.get_children():
		thumbnails.remove_child(child)
		child.queue_free()
	thumbnail_buttons.clear()
	for index in config.frames:
		var tile := Button.new()
		tile.toggle_mode = true
		tile.custom_minimum_size = Vector2(60, 74)
		tile.tooltip_text = "Frame %d" % (index + 1)
		tile.pressed.connect(scrub.bind(float(index)))
		thumbnails.add_child(tile)
		thumbnail_buttons.append(tile)
		var content := VBoxContainer.new()
		content.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		content.add_theme_constant_override("separation", 0)
		tile.add_child(content)
		var thumbnail := Artwork.new()
		thumbnail.mouse_filter = Control.MOUSE_FILTER_IGNORE
		thumbnail.size_flags_vertical = Control.SIZE_EXPAND_FILL
		content.add_child(thumbnail)
		var index_label := caption("%02d" % (index + 1), 11, MUTED)
		index_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		content.add_child(index_label)

func scrub(position: float) -> void:
	set_playing(false)
	show_frame(roundi(position))

func show_frame(index: int) -> void:
	if frame_index < thumbnail_buttons.size():
		thumbnail_buttons[frame_index].set_pressed_no_signal(false)
	frame_index = clampi(index, 0, config.frames - 1)
	scrubber.set_value_no_signal(frame_index)
	var position := normalized(frame_index, config)
	preview.display(config, position)
	keyframe_panel.update_playhead(position)
	frame_readout.text = "Frame %02d / %02d" % [frame_index + 1, config.frames]
	if frame_index < thumbnail_buttons.size():
		thumbnail_buttons[frame_index].set_pressed_no_signal(true)
		keep_frame_visible.call_deferred()

func keep_frame_visible() -> void:
	strip_scroll.ensure_control_visible(thumbnail_buttons[frame_index])

func set_playing(value: bool) -> void:
	playing = value
	elapsed = 0.0
	play_button.text = "Pause" if value else "Play"

func _process(delta: float) -> void:
	if not playing:
		return
	elapsed += delta * 24.0
	if elapsed >= 1.0:
		var step := int(elapsed)
		elapsed -= step
		show_frame((frame_index + step) % int(config.frames))

func sheet_cells(settings: Dictionary) -> Vector2i:
	var count: int = settings.frames
	match settings.layout:
		0: return Vector2i(1, count)
		1: return Vector2i(count, 1)
	var columns := ceili(sqrt(count * float(settings.height) / settings.width))
	columns = clampi(columns, 1, count)
	return Vector2i(columns, ceili(float(count) / columns))

func ask_export() -> void:
	save_dialog.current_file = TYPES[config.kind].to_lower() + "-filmstrip.png"
	if not selected_path.is_empty():
		save_dialog.current_dir = selected_path
	save_dialog.popup_centered_ratio(0.75)

func export_png(path: String) -> void:
	if exporting:
		return
	var snapshot := config.duplicate(true)
	var cells := sheet_cells(snapshot)
	var frame_size := Vector2i(snapshot.width, snapshot.height)
	var sheet_size := cells * frame_size
	if maxi(sheet_size.x, sheet_size.y) > 32768 or sheet_size.x * sheet_size.y > 32 * 1024 * 1024:
		status.text = "Sheet too large. Reduce frame size or count, or use a compact grid."
		return
	if path.get_extension().to_lower() != "png":
		path += ".png"
	selected_path = path.get_base_dir()
	exporting = true
	export_button.disabled = true
	var sheet := Image.create(sheet_size.x, sheet_size.y, false, Image.FORMAT_RGBA8)
	var target := SubViewport.new()
	target.size = frame_size
	target.transparent_bg = true
	target.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var sprite := Artwork.new()
	sprite.fill_frame = true
	sprite.size = Vector2(frame_size)
	target.add_child(sprite)
	add_child(target)
	for index in snapshot.frames:
		if index % 8 == 0:
			status.text = "Rendering frame %d of %d…" % [index + 1, snapshot.frames]
		sprite.display(snapshot, normalized(index, snapshot))
		target.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		var image := target.get_texture().get_image()
		image.convert(Image.FORMAT_RGBA8)
		var destination := Vector2i(index % cells.x, floori(float(index) / cells.x)) * frame_size
		sheet.blit_rect(image, Rect2i(Vector2i.ZERO, frame_size), destination)
	target.queue_free()
	var error := sheet.save_png(path)
	status.text = "Saved " + path.get_file() if error == OK else "Export failed (%s)" % error_string(error)
	export_button.disabled = false
	exporting = false

func build_project_toolbar(header: HBoxContainer) -> void:
	var file := MenuButton.new()
	file.text = "Project"
	file.add_theme_stylebox_override("normal", card(Color("#202a3b"), EDGE, 7, 7))
	file.add_theme_stylebox_override("hover", card(Color("#2a374b"), Color("#465a73"), 7, 7))
	header.add_child(file)
	var menu := file.get_popup()
	for label in ["Open…", "Save", "Save as…", "Recover autosave…", "New project"]:
		menu.add_item(label)
	menu.id_pressed.connect(project_action)
	file.about_to_popup.connect(func(): menu.set_item_disabled(3, not FileAccess.file_exists(AUTOSAVE)))
	undo_button = toolbar_button(header, "Undo", undo_edit)
	redo_button = toolbar_button(header, "Redo", redo_edit)
	for button in [undo_button, redo_button]:
		button.focus_mode = Control.FOCUS_NONE

	open_project_dialog = file_dialog("Open project", FileDialog.FILE_MODE_OPEN_FILE, "*.filmstrip ; Filmstrip Studio project")
	open_project_dialog.file_selected.connect(ask_open_project)
	save_project_dialog = file_dialog("Save project", FileDialog.FILE_MODE_SAVE_FILE, "*.filmstrip ; Filmstrip Studio project")
	save_project_dialog.file_selected.connect(save_project)
	import_dialog = file_dialog("Import PNG layer", FileDialog.FILE_MODE_OPEN_FILE, "*.png ; PNG image")
	import_dialog.file_selected.connect(import_png)
	discard_dialog = ConfirmationDialog.new()
	discard_dialog.title = "Switch projects?"
	discard_dialog.dialog_text = "Discard unsaved changes in the current project?"
	discard_dialog.ok_button_text = "Discard changes"
	discard_dialog.confirmed.connect(func(): open_or_create_project(pending_path))
	add_child(discard_dialog)

	autosave_timer = Timer.new()
	autosave_timer.one_shot = true
	autosave_timer.wait_time = 2.0
	autosave_timer.timeout.connect(autosave_project)
	add_child(autosave_timer)

func toolbar_button(parent: HBoxContainer, label: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = label
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

func file_dialog(title_text: String, mode: FileDialog.FileMode, filter: String) -> FileDialog:
	var dialog := FileDialog.new()
	dialog.title = title_text
	dialog.file_mode = mode
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.filters = PackedStringArray([filter])
	dialog.current_dir = OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	add_child(dialog)
	return dialog

func project_action(id: int) -> void:
	match id:
		0: open_project_dialog.popup_centered_ratio(0.75)
		1:
			if project_path.is_empty():
				project_action(2)
			else:
				save_project(project_path)
		2:
			save_project_dialog.current_file = "Untitled.filmstrip" if project_path.is_empty() else project_path.get_file()
			save_project_dialog.popup_centered_ratio(0.75)
		3: ask_open_project(AUTOSAVE)
		4: ask_open_project("")

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or not event.is_command_or_control_pressed():
		return
	match event.keycode:
		KEY_Z:
			if event.shift_pressed:
				redo_edit()
			else:
				undo_edit()
		KEY_Y: redo_edit()
		KEY_S: project_action(2 if event.shift_pressed else 1)
		KEY_O: project_action(0)
		KEY_N: project_action(4)
		_: return
	get_viewport().set_input_as_handled()

func capture_document() -> Dictionary:
	var settings := config.duplicate()
	settings.erase("layers")
	settings.erase("frames")
	return {"settings": settings, "stacks": layer_stacks.duplicate(true), "counts": frame_counts.duplicate()}

func records_match(first: Dictionary, second: Dictionary) -> bool:
	# Control selection is saved for convenience and is independent of document edits.
	var first_settings: Dictionary = first.settings.duplicate()
	var second_settings: Dictionary = second.settings.duplicate()
	first_settings.erase("kind")
	second_settings.erase("kind")
	return first_settings == second_settings and first.stacks == second.stacks and first.counts == second.counts

func record_edit(key: String) -> void:
	var next := capture_document()
	if records_match(next, current_edit):
		return
	var now := Time.get_ticks_msec()
	if key.is_empty() or key != last_edit_key or now - last_edit_time > 450:
		undo_stack.append(current_edit)
		if undo_stack.size() > HISTORY_LIMIT:
			undo_stack.pop_front()
	last_edit_key = key
	last_edit_time = now
	redo_stack.clear()
	current_edit = next
	refresh_history_buttons()
	autosave_timer.start()

func apply_document(state: Dictionary) -> void:
	set_playing(false)
	var previous_kind: int = config.kind
	var previous_layer: int = layer_panel.selected
	config = state.settings.duplicate()
	layer_stacks = state.stacks.duplicate(true)
	frame_counts.assign(state.counts)
	config.layers = layer_stacks[config.kind]
	config.frames = frame_counts[config.kind]
	frame_count.editable = config.kind < 4
	layer_panel.show_stack(config.layers, previous_layer if previous_kind == config.kind else -1)
	for key in inspector_fields:
		var field: Control = inspector_fields[key]
		if field is SpinBox:
			field.set_value_no_signal(config[key])
		elif field is CheckButton:
			field.set_pressed_no_signal(config[key])
		elif field is ColorPickerButton:
			field.color = config[key]
		else:
			field.select(config[key])
	frame_index = clampi(frame_index, 0, config.frames - 1)
	current_edit = capture_document()
	last_edit_key = ""
	refresh_history_buttons()
	refresh()

func refresh_history_buttons() -> void:
	undo_button.disabled = undo_stack.is_empty()
	redo_button.disabled = redo_stack.is_empty()
	var label := project_path.get_file() if not project_path.is_empty() else "Untitled"
	get_window().title = "Filmstrip Studio · " + label + ("" if records_match(current_edit, saved_edit) else " *")

func undo_edit() -> void:
	if undo_stack.is_empty():
		return
	redo_stack.append(current_edit)
	apply_document(undo_stack.pop_back())
	autosave_timer.start()

func redo_edit() -> void:
	if redo_stack.is_empty():
		return
	undo_stack.append(current_edit)
	apply_document(redo_stack.pop_back())
	autosave_timer.start()

func save_project(path: String) -> void:
	if path.get_extension().to_lower() != "filmstrip":
		path += ".filmstrip"
	var state := capture_document()
	var result := StudioProject.save_file(path, state)
	if result != OK:
		status.text = "Project save failed (%s)" % error_string(result)
		return
	project_path = path
	saved_edit = state
	last_edit_key = ""
	refresh_history_buttons()
	status.text = "Saved project " + path.get_file()

func ask_open_project(path: String) -> void:
	if records_match(current_edit, saved_edit):
		open_or_create_project(path)
	else:
		pending_path = path
		discard_dialog.popup_centered()

func open_or_create_project(path: String) -> void:
	if not path.is_empty():
		open_project(path)
		return
	autosave_timer.stop()
	undo_stack.clear()
	redo_stack.clear()
	project_path = ""
	frame_index = 39
	apply_document(blank_project)
	saved_edit = current_edit
	refresh_history_buttons()
	status.text = "New project"

func open_project(path: String) -> void:
	var state := StudioProject.load_file(path)
	if state.is_empty():
		status.text = "Could not open the Filmstrip project."
		return
	autosave_timer.stop()
	undo_stack.clear()
	redo_stack.clear()
	project_path = "" if path == AUTOSAVE else path
	apply_document(state)
	saved_edit = current_edit if path != AUTOSAVE else blank_project
	refresh_history_buttons()
	status.text = "Recovered autosave" if path == AUTOSAVE else "Opened project " + path.get_file()

func autosave_project() -> Error:
	var result := StudioProject.save_file(AUTOSAVE, capture_document())
	if result != OK:
		status.text = "Autosave failed (%s)" % error_string(result)
	return result

func import_png(path: String) -> void:
	var texture := StudioProject.read_png(path)
	if texture == null:
		status.text = "Unable to import PNG. Maximum size is 2048 × 2048 pixels and 16 MiB."
		return
	layer_panel.add_image(path.get_file().get_basename(), texture)
	status.text = "Imported " + path.get_file()

func update_layer_selection(layer: Dictionary) -> void:
	if not is_same(layer, keyframe_panel.layer):
		last_edit_key = ""
	keyframe_panel.show_layer(layer)

func seek_control_value(position: float) -> void:
	var output_position := 1.0 - position if config.reverse else position
	scrub(output_position * (config.frames - 1))
