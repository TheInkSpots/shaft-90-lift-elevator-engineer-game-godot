class_name SpaceTimeChart
extends Control

## Authentic vertical-transportation engineering Space-Time Diagram:
## Y-axis = Floor (1..N), X-axis = Simulation Time (seconds).
## Plots every elevator car's trajectory as a colored polyline, hall call dots,
## and SLA violation vertical lines—immediately exposing car bunching and empty deadhead trips!

var engine: SimulationEngine = null
var _font: Font = null


func _ready() -> void:
	_font = ThemeDB.fallback_font
	clip_contents = true


func set_engine(sim_engine: SimulationEngine) -> void:
	engine = sim_engine
	queue_redraw()


func _process(_delta: float) -> void:
	if engine != null and is_visible_in_tree():
		queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), ThemeFactory.COL_BG_INSET)
	draw_rect(Rect2(Vector2.ZERO, size), ThemeFactory.COL_BORDER, false, 1.0)

	if engine == null or engine.config == null:
		return

	var pad_l := 48.0
	var pad_r := 18.0
	var pad_t := 34.0
	var pad_b := 36.0
	var plot := Rect2(pad_l, pad_t, maxf(40.0, size.x - pad_l - pad_r), maxf(40.0, size.y - pad_t - pad_b))

	var floors := engine.config.floors
	var max_t := maxf(60.0, maxf(engine.config.duration_sec, engine.sim_time + 5.0))

	# Title & Car Legend
	draw_string(_font, Vector2(10.0, 18.0), "SPACE-TIME TRAJECTORY DIAGRAM (FLOOR vs. TIME)", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, ThemeFactory.COL_AMBER)
	var lx := size.x - 12.0
	for i in range(engine.cars.size() - 1, -1, -1):
		var col := ShaftCanvas.CAR_COLORS[i % ShaftCanvas.CAR_COLORS.size()]
		var tag := "CAR %s" % engine.cars[i].label
		lx -= 44.0
		if lx > 290.0:
			draw_rect(Rect2(lx, 10.0, 8.0, 8.0), col)
			draw_string(_font, Vector2(lx + 11.0, 18.0), engine.cars[i].label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, col)

	# Grid lines (Horizontal floors)
	var floor_step := 1 if floors <= 12 else (2 if floors <= 24 else 5)
	for fl in range(1, floors + 1):
		if fl == 1 or fl == floors or fl % floor_step == 0:
			var y := _floor_to_y(float(fl), floors, plot)
			draw_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), Color("#232a34"), 1.0)
			draw_string(_font, Vector2(8.0, y + 4.0), "F%02d" % fl, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, ThemeFactory.COL_TEXT_DIM)

	# Grid lines (Vertical time ticks)
	var t_step := 30.0 if max_t <= 320.0 else 60.0
	var t_val := 0.0
	while t_val <= max_t:
		var x := _time_to_x(t_val, max_t, plot)
		draw_line(Vector2(x, plot.position.y), Vector2(x, plot.end.y), Color("#232a34"), 1.0)
		draw_string(_font, Vector2(x - 10.0, plot.end.y + 14.0), "%ds" % int(t_val), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, ThemeFactory.COL_TEXT_DIM)
		t_val += t_step

	# Plot border
	draw_rect(plot, ThemeFactory.COL_BORDER, false, 1.0)

	# Hall call arrival markers (subtle teal/amber dots)
	for dot in engine.space_time_call_dots:
		var dx := _time_to_x(float(dot["t"]), max_t, plot)
		var dy := _floor_to_y(float(dot["floor"]), floors, plot)
		var dcol := Color(0.31, 0.80, 0.77, 0.35) if int(dot["dir"]) > 0 else Color(0.94, 0.66, 0.19, 0.35)
		draw_circle(Vector2(dx, dy), 2.0, dcol)

	# SLA Violation vertical markers
	for v in engine.sla_violations:
		var vx := _time_to_x(float(v["time"]), max_t, plot)
		draw_line(Vector2(vx, plot.position.y), Vector2(vx, plot.end.y), Color(0.91, 0.36, 0.36, 0.65), 1.5)

	# Car trajectories
	for i in range(engine.space_time_tracks.size()):
		var track: Array = engine.space_time_tracks[i]
		if track.size() < 2:
			continue
		var col := ShaftCanvas.CAR_COLORS[i % ShaftCanvas.CAR_COLORS.size()]
		var pts := PackedVector2Array()
		pts.resize(track.size())
		for k in range(track.size()):
			var pt: Vector2 = track[k]
			pts[k] = Vector2(_time_to_x(pt.x, max_t, plot), _floor_to_y(pt.y, floors, plot))
		draw_polyline(pts, col, 1.8, true)

	# Playhead vertical cursor
	var cur_x := _time_to_x(engine.sim_time, max_t, plot)
	draw_line(Vector2(cur_x, plot.position.y), Vector2(cur_x, plot.end.y), Color(1, 1, 1, 0.35), 1.0)

	draw_string(_font, Vector2(pad_l, size.y - 6.0), "TIP: Parallel overlapping lines = Elevator Bunching. Long steep slopes with no stops = Empty Deadhead Trips.", HORIZONTAL_ALIGNMENT_LEFT, int(size.x - pad_l - 8.0), 10, ThemeFactory.COL_TEXT_DIM)


func _time_to_x(t: float, max_t: float, plot: Rect2) -> float:
	return plot.position.x + clampf(t / maxf(1.0, max_t), 0.0, 1.0) * plot.size.x


func _floor_to_y(fl: float, floors: int, plot: Rect2) -> float:
	var norm := (fl - 1.0) / maxf(1.0, float(floors - 1))
	return plot.end.y - clampf(norm, 0.0, 1.0) * plot.size.y
