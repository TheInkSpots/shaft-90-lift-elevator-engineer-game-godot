class_name ParetoHistogramModal
extends PanelContainer

## Zachtronics-style Verification & 3-Axis Global Pareto Histogram Modal.
## Displays all 4 Verification Pass results + 3 distribution histograms:
## 1. Average Wait Time (s)
## 2. Peak / Max Wait Time (s)
## 3. Total Energy Consumed (kWh)

signal closed()
signal next_contract_requested()

var _title_lbl: Label
var _status_lbl: Label
var _passes_box: VBoxContainer
var _hist_box: HBoxContainer
var _next_btn: Button
var _close_btn: Button


func _ready() -> void:
	visible = false
	custom_minimum_size = Vector2(780, 480)
	var sb := ThemeFactory.make_inset_panel_style(ThemeFactory.COL_AMBER)
	sb.bg_color = Color("#181d24")
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	add_theme_stylebox_override("panel", sb)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 10)
	add_child(root_v)

	_title_lbl = Label.new()
	_title_lbl.add_theme_font_size_override("font_size", 18)
	_title_lbl.add_theme_color_override("font_color", ThemeFactory.COL_AMBER)
	root_v.add_child(_title_lbl)

	_status_lbl = Label.new()
	_status_lbl.add_theme_font_size_override("font_size", 13)
	root_v.add_child(_status_lbl)

	root_v.add_child(HSeparator.new())

	_passes_box = VBoxContainer.new()
	_passes_box.add_theme_constant_override("separation", 4)
	root_v.add_child(_passes_box)

	root_v.add_child(HSeparator.new())

	var hist_hdr := Label.new()
	hist_hdr.text = "GLOBAL PARETO HISTOGRAMS (MODE TIER COMPARISON — LOWER IS BETTER)"
	hist_hdr.add_theme_font_size_override("font_size", 11)
	hist_hdr.add_theme_color_override("font_color", ThemeFactory.COL_TEAL)
	root_v.add_child(hist_hdr)

	_hist_box = HBoxContainer.new()
	_hist_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_hist_box.add_theme_constant_override("separation", 10)
	root_v.add_child(_hist_box)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_END
	root_v.add_child(btn_row)

	_close_btn = Button.new()
	_close_btn.text = "RETURN TO WORKSPACE"
	_close_btn.pressed.connect(func() -> void:
		visible = false
		closed.emit()
	)
	btn_row.add_child(_close_btn)

	_next_btn = Button.new()
	_next_btn.text = "NEXT CONTRACT →"
	_next_btn.pressed.connect(func() -> void:
		visible = false
		next_contract_requested.emit()
	)
	btn_row.add_child(_next_btn)


func show_results(cfg: LevelConfig, mode: int, result: Dictionary) -> void:
	for c in _passes_box.get_children():
		c.queue_free()
	for c in _hist_box.get_children():
		c.queue_free()

	var passed := bool(result.get("all_passed", false))
	var mode_str := "MODE 1: DISPATCH CONSOLE" if mode == SimulationEngine.PlayMode.LAYMAN else "MODE 2: CONTROLLER IDE"
	_title_lbl.text = "VERIFICATION REPORT // %s: %s [%s]" % [cfg.id, cfg.title.to_upper(), mode_str]

	if passed:
		_status_lbl.text = "✓ ALL 4 VERIFICATION PASSES CLEARED SLA — CONTRACT SIGNED OFF"
		_status_lbl.add_theme_color_override("font_color", ThemeFactory.COL_GREEN)
	else:
		var err := str(result.get("error", ""))
		_status_lbl.text = "✕ VERIFICATION FAILED: %s" % (err if not err.is_empty() else "One or more seeds violated SLA thresholds")
		_status_lbl.add_theme_color_override("font_color", ThemeFactory.COL_RED)

	var passes: Array = result.get("passes", [])
	for p in passes:
		var row := Label.new()
		var ok := bool(p.get("passed", false))
		row.text = "  [%s] Pass %d (%s): Avg %.1fs | Max %.1fs | Energy %.2f kWh | Abandoned %d | Delivered %d/%d" % [
			"PASS" if ok else "FAIL",
			int(p.get("pass_index", 1)),
			str(p.get("name", "")),
			float(p.get("avg_wait", 0.0)),
			float(p.get("max_wait", 0.0)),
			float(p.get("energy_kwh", 0.0)),
			int(p.get("abandoned", 0)),
			int(p.get("delivered", 0)),
			int(p.get("total_pax", 0)),
		]
		row.add_theme_color_override("font_color", ThemeFactory.COL_GREEN if ok else ThemeFactory.COL_RED)
		_passes_box.add_child(row)

	# 3 Pareto Histograms
	var avg_val := float(result.get("avg_wait", 0.0))
	var max_val := float(result.get("max_wait", 0.0))
	var eng_val := float(result.get("energy_kwh", 0.0))

	_hist_box.add_child(_HistogramWidget.new("AVERAGE WAIT (s)", avg_val, cfg.bench_avg_wait.x, cfg.bench_avg_wait.y, "s", cfg.base_seed + 11))
	_hist_box.add_child(_HistogramWidget.new("PEAK / MAX WAIT (s)", max_val, cfg.bench_max_wait.x, cfg.bench_max_wait.y, "s", cfg.base_seed + 23))
	_hist_box.add_child(_HistogramWidget.new("TOTAL ENERGY (kWh)", eng_val, cfg.bench_energy_kwh.x, cfg.bench_energy_kwh.y, "kWh", cfg.base_seed + 37))

	_next_btn.visible = passed and cfg.id != "CUSTOM" and cfg.id != "4-4"
	visible = true
	_close_btn.grab_focus()


class _HistogramWidget extends Control:
	var title: String
	var player_val: float
	var mean_val: float
	var spread_val: float
	var unit_str: String
	var bins: PackedFloat32Array = PackedFloat32Array()
	var min_x: float
	var max_x: float
	var percentile: int = 50
	var _font: Font

	func _init(t: String, pv: float, mean: float, spread: float, u: String, seed_v: int) -> void:
		title = t
		player_val = pv
		mean_val = mean
		spread_val = maxf(0.1, spread)
		unit_str = u
		_font = ThemeDB.fallback_font
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		custom_minimum_size = Vector2(220, 175)

		min_x = maxf(0.05, mean_val - spread_val * 2.2)
		max_x = maxf(mean_val + spread_val * 2.4, player_val * 1.12)
		var n_bins := 16
		bins.resize(n_bins)
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_v
		var total_w := 0.0
		var better_w := 0.0
		for i in range(n_bins):
			var center := lerpf(min_x, max_x, (float(i) + 0.5) / float(n_bins))
			var z := (center - mean_val) / spread_val
			var h := exp(-0.5 * z * z) * rng.randf_range(0.84, 1.16)
			# Bimodal hint for realistic Zachtronics Pareto curve
			var z2 := (center - (mean_val * 0.72)) / (spread_val * 0.55)
			h += 0.35 * exp(-0.5 * z2 * z2)
			bins[i] = h
			total_w += h
			if center >= player_val:
				better_w += h
		percentile = clampi(int(round((better_w / maxf(0.001, total_w)) * 100.0)), 1, 99)

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), ThemeFactory.COL_BG_INSET)
		draw_rect(Rect2(Vector2.ZERO, size), ThemeFactory.COL_BORDER, false, 1.0)
		draw_string(_font, Vector2(8.0, 16.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, ThemeFactory.COL_TEXT)
		var val_str := "YOU: %.2f %s (Top %d%%)" % [player_val, unit_str, maxi(1, 100 - percentile)]
		draw_string(_font, Vector2(8.0, 31.0), val_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, ThemeFactory.COL_AMBER)

		var plot := Rect2(10.0, 42.0, size.x - 20.0, size.y - 64.0)
		var max_h := 0.001
		for b in bins:
			max_h = maxf(max_h, b)

		var bw := plot.size.x / float(bins.size())
		var p_norm := clampf((player_val - min_x) / maxf(0.001, max_x - min_x), 0.0, 1.0)
		var p_bin := clampi(int(p_norm * float(bins.size())), 0, bins.size() - 1)

		for i in range(bins.size()):
			var bh := (bins[i] / max_h) * (plot.size.y - 6.0)
			var col := ThemeFactory.COL_AMBER if i == p_bin else Color("#3c4b5e")
			draw_rect(Rect2(plot.position.x + float(i) * bw + 1.0, plot.end.y - bh, maxf(2.0, bw - 2.0), bh), col)

		var px := plot.position.x + p_norm * plot.size.x
		draw_line(Vector2(px, plot.position.y), Vector2(px, plot.end.y), ThemeFactory.COL_AMBER, 2.0)
		draw_line(Vector2(plot.position.x, plot.end.y), Vector2(plot.end.x, plot.end.y), ThemeFactory.COL_BORDER, 1.0)
		draw_string(_font, Vector2(plot.position.x, size.y - 6.0), "%.1f" % min_x, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, ThemeFactory.COL_TEXT_DIM)
		draw_string(_font, Vector2(plot.end.x - 32.0, size.y - 6.0), "%.1f" % max_x, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, ThemeFactory.COL_TEXT_DIM)
