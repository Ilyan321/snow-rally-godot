extends Control
var car_pos := Vector3.ZERO
var car_heading := 0.0
var markers: Array = []

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.08, 0.10, 0.12, 0.82))
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.85, 0.68, 0.28, 0.9), false, 2.0)
	var centre := size * 0.5
	var scale_factor := size.x / 1250.0
	# Roads
	draw_line(centre + Vector2(40, -210) * scale_factor, centre + Vector2(40, 210) * scale_factor, Color(0.75, 0.78, 0.80), 3)
	draw_line(centre + Vector2(-210, 0) * scale_factor, centre + Vector2(210, 0) * scale_factor, Color(0.75, 0.78, 0.80), 3)
	draw_arc(centre, 330.0 * scale_factor, 0, TAU, 48, Color(0.65, 0.68, 0.70), 2)
	# Lake
	draw_circle(centre + Vector2(-370, 60) * scale_factor, 190.0 * scale_factor, Color(0.45, 0.65, 0.78, 0.8))
	# Forest
	draw_circle(centre + Vector2(390, 170) * scale_factor, 235.0 * scale_factor, Color(0.16, 0.32, 0.22, 0.55))
	if markers.size() > 0:
		draw_line(centre + Vector2(car_pos.x, car_pos.z) * scale_factor, centre + Vector2(markers[0].x, markers[0].z) * scale_factor, Color(0.85, 0.68, 0.28), 3)
	for m in markers:
		draw_circle(centre + Vector2(m.x, m.z) * scale_factor, 4, Color(0.85, 0.68, 0.28))
	var p := centre + Vector2(car_pos.x, car_pos.z) * scale_factor
	var dir := Vector2(sin(car_heading), cos(car_heading))
	draw_circle(p, 5, Color(0.96, 0.94, 0.89))
	draw_line(p, p + dir * 11.0, Color(0.85, 0.68, 0.28), 3)
	draw_string(get_theme_default_font(), Vector2(8, 18), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.85, 0.72, 0.42))
