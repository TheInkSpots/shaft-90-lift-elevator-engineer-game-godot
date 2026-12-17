class_name WaitHeatmapChart
extends Control

## Floor-by-floor Wait-Time Heatmap exposing starved floors.
## Draws Avg Wait bar, Peak Wait whisker/bar, SLA threshold line, and served/abandoned stats.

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

	var cfg := engine.config
	var floors := cfg.floors
	var pad_l := 48.0
	var pad_r := 92.0
	var pad_t := 34.0
	var pad_b := 30.0
	var plot := Rect2(pad_l, pad_t, maxf(60.0, size.x - pad_l - pad_r), maxf(60.0, size.y - pad_t - pad_b))

	draw_string(_font, Vector2(10.0, 18.0), "FLOOR-BY-FLOOR WAIT-TIME HEATMAP (STARVATION DETECTOR)", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, ThemeFactory.COL_AMBER)

	var max_scale := maxf(cfg.sla_max_wait_sec * 1.25, maxf(engine.max_wait_sec * 1.1, 45.0))
	var row_h := plot.size.y / float(floors)

	# SLA vertical guide lines
	var avg_x := plot.position.x + (cfg.sla_avg_wait_sec / max_scale) * plot.size.x
	var max_x := plot.position.x + (cfg.sla_max_wait_sec / max_scale) * plot.size.x
	draw_line(Vector2(avg_x, plot.position.y), Vector2(avg_x, plot.end.y), Color(0.31, 0.80, 0.77, 0.5), 1.0)
	draw_string(_font, Vector2(avg_x - 22.0, pad_t - 4.0), "AVG SLA", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, ThemeFactory.COL_TEAL)
	draw_line(Vector2(max_x, plot.position.y), Vector2(max_x, plot.end.y), Color(0.91, 0.36, 0.36, 0.75), 1.5)
	draw_string(_font, Vector2(max_x - 22.0, pad_t - 4.0), "MAX SLA", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, ThemeFactory.COL_RED)

	for fl in range(1, floors + 1):
		var y_top := plot.position.y + float(floors - fl) * row_h
		var fs: Dictionary = engine.floor_stats.get(fl, {"wait_sum": 0.0, "wait_max": 0.0, "served": 0, "abandoned": 0})
		var served := int(fs["served"])
		var aban := int(fs["abandoned"])
		var avg_w := float(fs["wait_sum"]) / float(served) if served > 0 else 0.0
		var peak_w := float(fs["wait_max"])

		# Subtle alternating row bg
		if fl % 2 == 0:
			draw_rect(Rect2(plot.position.x, y_top, plot.size.x, row_h), Color(1, 1, 1, 0.02))

		# Floor label
		if row_h >= 10.0 or fl == 1 or fl == floors or fl % 5 == 0:
			var fcol := ThemeFactory.COL_AMBER if (fl == cfg.vip_floor or fl == cfg.sky_lobby_floor) else ThemeFactory.COL_TEXT_DIM
			draw_string(_font, Vector2(8.0, y_top + minf(row_h - 1.0, row_h * 0.78)), "F%02d" % fl, HORIZONTAL_ALIGNMENT_LEFT, -1, clampi(int(row_h * 0.7), 8, 10), fcol)

		# Peak Wait bar (translucent heat color)
		var peak_w_px := clampf(peak_w / max_scale, 0.0, 1.0) * plot.size.x
		var heat_col := ThemeFactory.COL_GREEN if peak_w < cfg.sla_max_wait_sec * 0.6 else (ThemeFactory.COL_AMBER if peak_w <= cfg.sla_max_wait_sec else ThemeFactory.COL_RED)
		if peak_w_px > 1.0:
			draw_rect(Rect2(plot.position.x, y_top + 1.0, peak_w_px, maxf(2.0, row_h - 2.0)), Color(heat_col.r, heat_col.g, heat_col.b, 0.28))
			draw_line(Vector2(plot.position.x + peak_w_px, y_top + 1.0), Vector2(plot.position.x + peak_w_px, y_top + row_h - 1.0), heat_col, 2.0)

		# Avg Wait solid bar
		var avg_w_px := clampf(avg_w / max_scale, 0.0, 1.0) * plot.size.x
		if avg_w_px > 1.0:
			draw_rect(Rect2(plot.position.x, y_top + maxf(1.0, row_h * 0.22), avg_w_px, maxf(2.0, row_h * 0.56)), heat_col)

		# Right-side readout when space permits
		if row_h >= 11.0 and (served > 0 or peak_w > 0.1 or aban > 0):
			var info := "%.0fs / %.0fs" % [avg_w, peak_w]
			if aban > 0:
				info += " !%d" % aban
			draw_string(_font, Vector2(plot.end.x + 6.0, y_top + row_h * 0.78), info, HORIZONTAL_ALIGNMENT_LEFT, int(pad_r - 8.0), 9, ThemeFactory.COL_RED if aban > 0 else ThemeFactory.COL_TEXT_DIM)

	draw_rect(plot, ThemeFactory.COL_BORDER, false, 1.0)
	draw_string(_font, Vector2(pad_l, size.y - 8.0), "Solid bar = Avg Wait | Shaded extent + tick = Peak Wait | Right = Avg / Peak (!Abandoned)", HORIZONTAL_ALIGNMENT_LEFT, int(size.x - pad_l - 8.0), 10, ThemeFactory.COL_TEXT_DIM)
