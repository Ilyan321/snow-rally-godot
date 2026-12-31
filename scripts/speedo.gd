extends Control
# Batch 13 HUD speedometer: flat dark dial, ivory ticks/numbers, gold
# progress arc + needle, digital km/h and surface name in the lower
# half. Solid colours only (no gradients/glow). Redraws are throttled
# to ~15 Hz and only when the shown speed or surface actually changes,
# so a parked car costs zero redraws and driving costs one small
# canvas item, same as the two labels it replaced.

const MAX_KMH := 200.0
const START_DEG := 150.0  # lower-left, sweeps 240 deg through the top;
const SWEEP_DEG := 240.0  # wider bottom gap keeps 0/200 clear of the digits
const REDLINE_KMH := 160.0

const PANEL := Color(0.07, 0.09, 0.11, 0.78)
const IVORY := Color(0.96, 0.94, 0.89)
const MUTED := Color(0.96, 0.94, 0.89, 0.45)
const GOLD := Color(0.85, 0.68, 0.28)
const GOLD_SOFT := Color(0.85, 0.68, 0.28, 0.85)
const REDLINE := Color(0.72, 0.30, 0.22, 0.80)

var _shown_kmh := 0.0
var _surface := "Packed road"
var _drawn_kmh := -1.0
var _drawn_int := -1
var _drawn_surface := ""
var _since_redraw := 1.0
var test_kmh := -1.0  # --speedo=87 screenshot hook, holds the needle


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


# Called every frame from main; cheap when nothing changed.
func set_state(kmh: float, surface: String, delta: float) -> void:
	if test_kmh >= 0.0:
		kmh = test_kmh
	_surface = surface
	# Needle eases toward the real speed so it sweeps like a dial
	# instead of snapping with every physics tick.
	_shown_kmh = lerpf(_shown_kmh, kmh, 1.0 - exp(-10.0 * delta))
	if absf(_shown_kmh - kmh) < 0.05:
		_shown_kmh = kmh
	_since_redraw += delta
	var dirty := absf(_shown_kmh - _drawn_kmh) >= 0.6 \
		or int(kmh) != _drawn_int \
		or _surface != _drawn_surface
	if dirty and _since_redraw >= 1.0 / 15.0:
		_since_redraw = 0.0
		queue_redraw()


func _angle_for(kmh: float) -> float:
	return deg_to_rad(START_DEG + SWEEP_DEG * clampf(kmh / MAX_KMH, 0.0, 1.0))


func _draw() -> void:
	_drawn_kmh = _shown_kmh
	_drawn_int = int(_shown_kmh)
	_drawn_surface = _surface
	var font := get_theme_default_font()
	var centre := Vector2(size.x * 0.5, size.y * 0.5 - 6.0)
	var radius := minf(size.x, size.y) * 0.5 - 4.0
	# Solid dark disc with a thin gold rim.
	draw_circle(centre, radius, PANEL)
	draw_arc(centre, radius - 1.0, 0.0, TAU, 72, Color(GOLD, 0.55), 2.0, true)
	draw_arc(centre, radius - 9.0, 0.0, TAU, 72, Color(IVORY, 0.10), 1.0, true)
	# Track arc, redline segment, then gold progress over the top.
	var arc_r := radius - 17.0
	draw_arc(centre, arc_r, _angle_for(0.0), _angle_for(MAX_KMH), 64,
		Color(IVORY, 0.16), 7.0, true)
	draw_arc(centre, arc_r, _angle_for(REDLINE_KMH), _angle_for(MAX_KMH), 16,
		REDLINE, 7.0, true)
	if _shown_kmh > 0.5:
		draw_arc(centre, arc_r, _angle_for(0.0), _angle_for(_shown_kmh), 64,
			GOLD, 7.0, true)
	# Ticks every 10, numbers every 20.
	for kmh in range(0, int(MAX_KMH) + 1, 10):
		var major := kmh % 20 == 0
		var dir := Vector2.from_angle(_angle_for(float(kmh)))
		var outer := centre + dir * (radius - 27.0)
		var inner := centre + dir * (radius - (39.0 if major else 34.0))
		var tick_col := REDLINE if kmh >= int(REDLINE_KMH) else (IVORY if major else MUTED)
		draw_line(inner, outer, tick_col, 2.0 if major else 1.0, true)
		if major:
			var num_pos := centre + dir * (radius - 52.0)
			draw_string(font, num_pos + Vector2(-20.0, 5.0), str(kmh),
				HORIZONTAL_ALIGNMENT_CENTER, 40.0, 13,
				REDLINE if kmh >= int(REDLINE_KMH) else IVORY)
	# Needle with a short tail, gold hub.
	var needle_dir := Vector2.from_angle(_angle_for(_shown_kmh))
	draw_line(centre - needle_dir * 12.0, centre + needle_dir * (radius - 43.0),
		IVORY, 3.0, true)
	draw_circle(centre, 9.0, GOLD)
	draw_circle(centre, 4.0, PANEL)
	# Digital speed + unit, centred as one group under the hub.
	var digits := str(int(roundf(_shown_kmh)))
	var digits_w := font.get_string_size(digits, HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x
	var unit_w := font.get_string_size("km/h", HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	var group_x := centre.x - (digits_w + 5.0 + unit_w) * 0.5
	draw_string(font, Vector2(group_x, centre.y + 58.0), digits,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 34, IVORY)
	draw_string(font, Vector2(group_x + digits_w + 5.0, centre.y + 58.0), "km/h",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 14, MUTED)
	# Surface name under the digits (batch 9 readout, now on the dial).
	draw_string(font, Vector2(centre.x - 70.0, centre.y + 82.0), _surface,
		HORIZONTAL_ALIGNMENT_CENTER, 140.0, 15, GOLD_SOFT)
