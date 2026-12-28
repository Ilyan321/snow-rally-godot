extends Control
# GTA/Google-style map: zones, roads, icons, heading arrow. North=-Z up.
var car_pos := Vector3.ZERO
var car_heading := 0.0
var markers: Array = []
var home_pos := Vector3(82, 0, 232)
var full_map := false
const CHALLENGES := [Vector3(40,0,120),Vector3(390,0,60),Vector3(-210,0,60),Vector3(-370,0,60),Vector3(430,0,220),Vector3(-330,0,-250),Vector3(0,0,-330),Vector3(120,0,-430),Vector3(-390,0,-360),Vector3(40,0,430)]
const VIEWPOINTS := [Vector3(0,0,-520),Vector3(-520,0,-60),Vector3(520,0,60),Vector3(-390,0,-430)]

func _p(w: Vector3, c: Vector2, s: float) -> Vector2:
	return c + Vector2(w.x, w.z) * s

func _poly(pts: Array, c: Vector2, s: float, col: Color, w: float) -> void:
	for i in range(pts.size() - 1):
		draw_line(_p(pts[i], c, s), _p(pts[i+1], c, s), col, w, true)

func _draw() -> void:
	var c := size * 0.5
	var s := size.x / 1350.0
	var road := Color(0.88,0.86,0.78,0.95)
	var edge := Color(0.16,0.18,0.20,0.9)
	var gold := Color(0.85,0.68,0.28)
	var ivory := Color(0.96,0.94,0.89)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.78,0.84,0.90,0.96))
	draw_circle(_p(Vector3(-370,0,60),c,s), 205.0*s, Color(0.42,0.66,0.82,0.95))
	draw_circle(_p(Vector3(390,0,170),c,s), 235.0*s, Color(0.14,0.30,0.20,0.75))
	draw_circle(_p(Vector3(-390,0,-360),c,s), 150.0*s, Color(0.48,0.46,0.42,0.8))
	draw_circle(_p(Vector3(0,0,0),c,s), 190.0*s, Color(0.90,0.88,0.80,0.55))
	draw_circle(_p(Vector3(0,0,-430),c,s), 170.0*s, Color(0.55,0.62,0.72,0.55))
	var ring: Array = []
	for i in 49:
		var a := TAU * float(i) / 48.0
		ring.append(Vector3(cos(a)*470.0, 0, sin(a)*470.0))
	_poly(ring, c, s, edge, maxf(size.x*0.018, 3.0))
	_poly(ring, c, s, road, maxf(size.x*0.012, 2.0))
	var roads := [[Vector3(40,0,-330),Vector3(40,0,430)],[Vector3(-370,0,60),Vector3(40,0,60),Vector3(390,0,60)],[Vector3(-210,0,-260),Vector3(-210,0,430)],[Vector3(-260,0,430),Vector3(470,0,430)],[Vector3(40,0,232),Vector3(82,0,232)],[Vector3(390,0,60),Vector3(430,0,170),Vector3(390,0,300),Vector3(320,0,360)],[Vector3(40,0,-160),Vector3(0,0,-330),Vector3(90,0,-400),Vector3(-30,0,-460),Vector3(80,0,-520)],[Vector3(-210,0,-160),Vector3(-330,0,-250),Vector3(-390,0,-360)],[Vector3(40,0,120),Vector3(-60,0,60),Vector3(-60,0,-60),Vector3(40,0,-60)]]
	for r in roads:
		_poly(r, c, s, edge, maxf(size.x*0.016, 2.6))
		_poly(r, c, s, road, maxf(size.x*0.011, 1.8))
	if markers.size() > 0:
		draw_line(_p(car_pos,c,s), _p(markers[0],c,s), gold, 3.0, true)
		draw_circle(_p(markers[0],c,s), 6.0, gold)
		draw_arc(_p(markers[0],c,s), 10.0, 0, TAU, 24, gold, 2.0, true)
	for v in VIEWPOINTS:
		var q := _p(v, c, s)
		draw_colored_polygon(PackedVector2Array([q+Vector2(0,-5),q+Vector2(5,0),q+Vector2(0,5),q+Vector2(-5,0)]), ivory)
	for ch in CHALLENGES:
		var q := _p(ch, c, s)
		draw_line(q+Vector2(0,5), q+Vector2(0,-6), Color(0.1,0.1,0.1), 2.0)
		draw_colored_polygon(PackedVector2Array([q+Vector2(0,-6),q+Vector2(8,-3.5),q+Vector2(0,-1)]), gold)
	var h := _p(home_pos, c, s)
	draw_rect(Rect2(h+Vector2(-6,-1), Vector2(12,9)), ivory)
	draw_colored_polygon(PackedVector2Array([h+Vector2(-8,-1),h+Vector2(0,-9),h+Vector2(8,-1)]), Color(0.55,0.25,0.16))
	draw_rect(Rect2(h+Vector2(-2,2), Vector2(4,6)), gold)
	if full_map:
		var font := get_theme_default_font()
		var labels := [["VILLAGE",Vector3(-40,0,-120)],["FROZEN LAKE",Vector3(-430,0,60)],["PINE FOREST",Vector3(330,0,170)],["QUARRY",Vector3(-450,0,-360)],["MOUNTAIN PASS",Vector3(-60,0,-440)],["SOUTH SHORE",Vector3(-60,0,395)],["HOME",home_pos+Vector3(20,0,-16)]]
		for item in labels:
			var q := _p(item[1], c, s)
			draw_string(font, q+Vector2(1,1), item[0], HORIZONTAL_ALIGNMENT_LEFT, 200, 17, Color(0,0,0,0.6))
			draw_string(font, q, item[0], HORIZONTAL_ALIGNMENT_LEFT, 200, 17, Color(0.12,0.14,0.16))
	var p := _p(car_pos, c, s)
	var dir := Vector2(-sin(car_heading), -cos(car_heading))
	if dir.length() < 0.01:
		dir = Vector2(0,-1)
	dir = dir.normalized()
	var side := Vector2(-dir.y, dir.x)
	var arrow := PackedVector2Array([p+dir*11.0, p-dir*7.0+side*6.0, p-dir*3.5, p-dir*7.0-side*6.0])
	draw_colored_polygon(arrow, ivory)
	draw_polyline(PackedVector2Array([arrow[0],arrow[1],arrow[2],arrow[3],arrow[0]]), gold, 2.0, true)
	draw_circle(Vector2(size.x-18,18), 12.0, Color(0.08,0.10,0.12,0.85))
	draw_string(get_theme_default_font(), Vector2(size.x-23,24), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, gold)
	draw_rect(Rect2(Vector2.ZERO,size), Color(0.08,0.10,0.12,0.95), false, 3.0)
	draw_rect(Rect2(Vector2(3,3),size-Vector2(6,6)), gold, false, 1.5)
