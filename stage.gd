extends Panel
## Editor grid. Export uses only the shared artwork node.

func _ready() -> void:
	resized.connect(queue_redraw)

func _draw() -> void:
	var center := size / 2.0
	var grid_color := Color("#2a3445")
	for x in range(19, int(size.x), 19):
		for y in range(19, int(size.y), 19):
			draw_circle(Vector2(x, y), 0.85, grid_color)
	var half_guide := minf(154.0, minf(size.x, size.y) / 2.0 - 32.0)
	if half_guide <= 0.0:
		return
	draw_line(Vector2(0, center.y), Vector2(size.x, center.y), Color("#293347"))
	draw_line(Vector2(center.x, 0), Vector2(center.x, size.y), Color("#293347"))
	draw_rect(Rect2(center - Vector2.ONE * half_guide, Vector2.ONE * 2.0 * half_guide), grid_color, false)
	for x in [-1.0, 1.0]:
		for y in [-1.0, 1.0]:
			var corner := center + Vector2(x, y) * half_guide
			draw_line(corner, corner - Vector2(x * 11, 0), Color("#72819a"), 1.5)
			draw_line(corner, corner - Vector2(0, y * 11), Color("#72819a"), 1.5)
