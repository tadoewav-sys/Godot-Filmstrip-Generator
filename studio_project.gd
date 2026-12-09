extends RefCounted
## The project format uses Godot variants with object decoding disabled.

const Layers = preload("res://layers.gd")
const MAGIC := "FSTR"
const VERSION := 1
const MAX_PROJECT_BYTES := 96 * 1024 * 1024
const MAX_IMAGE_BYTES := 16 * 1024 * 1024
const MAX_IMAGE_SIDE := 2048
const MAX_IMAGE_PIXELS := 32 * 1024 * 1024

static func read_png(path: String) -> ImageTexture:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > MAX_IMAGE_BYTES:
		return null
	return decode_png(file.get_buffer(file.get_length()))

static func decode_png(bytes: PackedByteArray) -> ImageTexture:
	if bytes.size() < 24 or bytes.size() > MAX_IMAGE_BYTES or bytes.slice(0, 8).hex_encode() != "89504e470d0a1a0a":
		return null
	var header := StreamPeerBuffer.new()
	header.big_endian = true
	header.data_array = bytes.slice(16, 24)
	var width := header.get_u32()
	var height := header.get_u32()
	if mini(width, height) <= 0 or maxi(width, height) > MAX_IMAGE_SIDE:
		return null
	var image := Image.new()
	if image.load_png_from_buffer(bytes) != OK or image.get_size() != Vector2i(width, height):
		return null
	var texture := ImageTexture.create_from_image(image)
	texture.set_meta("source_png", bytes)
	return texture

static func save_file(path: String, state: Dictionary) -> Error:
	var payload := state.duplicate(true)
	var assets := []
	var ids := {}
	var image_pixels := 0
	for control in payload.stacks:
		for layer in control:
			if layer.role != "image":
				continue
			var texture: ImageTexture = layer.texture
			if not ids.has(texture):
				image_pixels += texture.get_width() * texture.get_height()
				if image_pixels > MAX_IMAGE_PIXELS:
					return ERR_OUT_OF_MEMORY
				ids[texture] = assets.size()
				assets.append(texture.get_meta("source_png"))
			layer.asset = ids[texture]
			layer.erase("texture")
	payload.images = assets
	payload.version = VERSION
	var bytes := var_to_bytes(payload)
	if bytes.size() + MAGIC.length() > MAX_PROJECT_BYTES:
		return ERR_OUT_OF_MEMORY
	# Write next to the destination so renaming is atomic on the same filesystem.
	var pending := path + ".%d.%d.tmp" % [OS.get_process_id(), Time.get_ticks_usec()]
	var file := FileAccess.open(pending, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_buffer(MAGIC.to_ascii_buffer())
	file.store_buffer(bytes)
	file.flush()
	var error := file.get_error()
	file.close()
	if error == OK:
		error = DirAccess.rename_absolute(pending, path)
	if error != OK:
		DirAccess.remove_absolute(pending)
	return error

static func load_file(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > MAX_PROJECT_BYTES:
		return {}
	if file.get_buffer(MAGIC.length()).get_string_from_ascii() != MAGIC:
		return {}
	var data = bytes_to_var(file.get_buffer(file.get_length() - file.get_position()))
	if not data is Dictionary or data.get("version") != VERSION:
		return {}
	return validate(data)

static func validate(data: Dictionary) -> Dictionary:
	const CONTROL_COUNT := 6
	var settings = data.get("settings")
	var stacks = data.get("stacks")
	var counts = data.get("counts")
	var images = data.get("images")
	if not settings is Dictionary or not stacks is Array or stacks.size() != CONTROL_COUNT:
		return {}
	if not counts is Array or counts.size() != CONTROL_COUNT or not images is Array or images.size() > CONTROL_COUNT * Layers.MAX_LAYERS:
		return {}
	var textures: Dictionary = {}
	var image_pixels := 0
	var clean_stacks := []
	for kind in CONTROL_COUNT:
		if not in_range(counts[kind], 2, 256) or (kind >= 4 and counts[kind] != 2):
			return {}
		var stack = stacks[kind]
		if not stack is Array or stack.size() > Layers.MAX_LAYERS:
			return {}
		var clean_stack: Array[Dictionary] = []
		var roles := ["circle", "rectangle", "line", "image"]
		for layer in Layers.defaults(kind):
			roles.append(layer.role)
		for layer in stack:
			if not layer is Dictionary or not roles.has(layer.get("role")):
				return {}
			var clean := validate_layer(layer)
			if clean.is_empty():
				return {}
			if clean.role == "image":
				var id = layer.get("asset")
				if not in_range(id, 0, images.size() - 1) or not images[id] is PackedByteArray:
					return {}
				if not textures.has(id):
					var texture := decode_png(images[id])
					if texture == null:
						return {}
					image_pixels += texture.get_width() * texture.get_height()
					if image_pixels > MAX_IMAGE_PIXELS:
						return {}
					textures[id] = texture
				clean.texture = textures[id]
			clean_stack.append(clean)
		clean_stacks.append(clean_stack)
	var limits := {"kind": [0, 5], "width": [16, 1024], "height": [16, 1024], "sweep": [30, 360], "layout": [0, 2]}
	var clean_settings := {}
	for key in limits:
		if not in_range(settings.get(key), limits[key][0], limits[key][1]):
			return {}
		clean_settings[key] = settings[key]
	for key in ["ticks", "transparent", "reverse", "accent", "body"]:
		if typeof(settings.get(key)) != (TYPE_COLOR if key in ["accent", "body"] else TYPE_BOOL):
			return {}
		clean_settings[key] = settings[key]
	return {"settings": clean_settings, "stacks": clean_stacks, "counts": counts}

static func validate_layer(layer: Dictionary) -> Dictionary:
	if not layer.get("name") is String:
		return {}
	var clean := Layers.make(layer.name.left(40), layer.role)
	for key in ["visible", "custom_color", "color"]:
		if typeof(layer.get(key)) != typeof(clean[key]):
			return {}
		clean[key] = layer[key]
	var limits := {"x": 1024, "y": 1024, "rotation": 360, "travel_x": 1024,
		"travel_y": 1024, "turn": 1080, "pivot_x": 2048, "pivot_y": 2048}
	for key in limits:
		if not in_range(layer.get(key, 0), -limits[key], limits[key]):
			return {}
		clean[key] = layer.get(key, 0)
	for key in ["opacity", "scale"]:
		if not valid_pose_field(layer.get(key), key):
			return {}
		clean[key] = layer[key]
	var keys = layer.get("keys", [])
	if not keys is Array or keys.size() > Layers.MAX_KEYS:
		return {}
	var last := -1
	for key in keys:
		if not key is Dictionary or not in_range(key.get("at"), last + 1, Layers.KEY_RANGE) or not in_range(key.get("ease"), 0, 2):
			return {}
		var clean_key := {"at": key.at, "ease": key.ease}
		for field in Layers.POSE_FIELDS:
			if not valid_pose_field(key.get(field), field):
				return {}
			clean_key[field] = key[field]
		clean.keys.append(clean_key)
		last = key.at
	return clean

static func valid_pose_field(value: Variant, field: String) -> bool:
	if not (value is int or value is float) or not is_finite(value):
		return false
	match field:
		"scale": return value >= 5 and value <= 400
		"opacity": return value >= 0 and value <= 100
		"rotation": return absf(value) <= 1440
	return absf(value) <= 2048

static func in_range(value: Variant, low: int, high: int) -> bool:
	return value is int and value >= low and value <= high
