class_name CustomBuilderModal
extends PanelContainer

## Custom Level Builder Modal:
## Configure floor count, car count, arrival rate, DCS/VIP/Power-Cap options,
## draw a custom 12-bucket passenger arrival curve, and launch or export as Base64 share token.

signal level_created(config: LevelConfig)
signal closed()

var _title_edit: LineEdit
var _floors_spin: SpinBox
var _cars_spin: SpinBox
var _rate_spin: SpinBox
var _sla_spin: SpinBox
var _dcs_chk: CheckButton
var _pwr_spin: SpinBox
var _curve_editor: _ArrivalCurveCanvas
var _share_out: LineEdit


func _ready() -> void:
	visible = false
	custom_minimum_size = Vector2(640, 440)
	var sb := ThemeFactory.make_inset_panel_style(ThemeFactory.COL_TEAL)
	sb.bg_color = Color("#181d24")
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	add_theme_stylebox_override("panel", sb)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	add_child(v)

	var hdr := Label.new()
	hdr.text = "CUSTOM BUILDING CONTRACT BUILDER"
	hdr.add_theme_font_size_override("font_size", 16)
	hdr.add_theme_color_override("font_color", ThemeFactory.COL_TEAL)
	v.add_child(hdr)

	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 6)
	v.add_child(grid)

	grid.add_child(_lbl("Building Name:"))
	_title_edit = LineEdit.new()
	_title_edit.text = "Custom Tower"
	_title_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(_title_edit)

	grid.add_child(_lbl("Floors (4-60):"))
	_floors_spin = SpinBox.new()
	_floors_spin.min_value = 4
	_floors_spin.max_value = 60
	_floors_spin.value = 16
	grid.add_child(_floors_spin)

	grid.add_child(_lbl("Elevators (1-10):"))
	_cars_spin = SpinBox.new()
	_cars_spin.min_value = 1
	_cars_spin.max_value = 10
	_cars_spin.value = 3
	grid.add_child(_cars_spin)

	grid.add_child(_lbl("Base Pax/Min:"))
	_rate_spin = SpinBox.new()
	_rate_spin.min_value = 4
	_rate_spin.max_value = 60
	_rate_spin.value = 18
	grid.add_child(_rate_spin)

	grid.add_child(_lbl("SLA Max Wait (s):"))
	_sla_spin = SpinBox.new()
	_sla_spin.min_value = 30
	_sla_spin.max_value = 180
	_sla_spin.value = 85
	grid.add_child(_sla_spin)

	grid.add_child(_lbl("Motor Power Cap (0=Off):"))
	_pwr_spin = SpinBox.new()
	_pwr_spin.min_value = 0
	_pwr_spin.max_value = 6
	_pwr_spin.value = 0
	grid.add_child(_pwr_spin)

	_dcs_chk = CheckButton.new()
	_dcs_chk.text = "Enable Destination Control System (DCS Keypads)"
	v.add_child(_dcs_chk)

	var clbl := Label.new()
	clbl.text = "PASSENGER ARRIVAL CURVE (Click or drag bars to sculpt rush waves):"
	clbl.add_theme_font_size_override("font_size", 11)
	clbl.add_theme_color_override("font_color", ThemeFactory.COL_AMBER)
	v.add_child(clbl)

	_curve_editor = _ArrivalCurveCanvas.new()
	_curve_editor.custom_minimum_size = Vector2(0, 130)
	v.add_child(_curve_editor)

	var srow := HBoxContainer.new()
	v.add_child(srow)
	var exp_btn := Button.new()
	exp_btn.text = "EXPORT CHALLENGE CODE"
	exp_btn.pressed.connect(func() -> void:
		var cfg := _build_config()
		var tok := SaveManager.encode_share_payload({"kind": "custom_level", "level": cfg.to_dict()})
		_share_out.text = tok
		DisplayServer.clipboard_set(tok)
	)
	srow.add_child(exp_btn)
	_share_out = LineEdit.new()
	_share_out.editable = false
	_share_out.placeholder_text = "Click Export to generate shareable Base64 challenge string..."
	_share_out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	srow.add_child(_share_out)

	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_END
	v.add_child(btns)

	var cancel_btn := Button.new()
	cancel_btn.text = "CANCEL"
	cancel_btn.pressed.connect(func() -> void:
		visible = false
		closed.emit()
	)
	btns.add_child(cancel_btn)

	var play_btn := Button.new()
	play_btn.text = "▶ LAUNCH CUSTOM CONTRACT"
	play_btn.add_theme_color_override("font_color", ThemeFactory.COL_GREEN)
	play_btn.pressed.connect(func() -> void:
		visible = false
		level_created.emit(_build_config())
	)
	btns.add_child(play_btn)


func _build_config() -> LevelConfig:
	var cfg := LevelConfig.new()
	cfg.id = "CUSTOM"
	cfg.act = 0
	cfg.title = _title_edit.text.strip_edges() if not _title_edit.text.strip_edges().is_empty() else "Custom Tower"
	cfg.building_type = "Custom Architect Spec"
	cfg.memo_subject = "CUSTOM CONTRACT: " + cfg.title.to_upper()
	cfg.memo_body = "Custom building specification generated inside the SHAFT-90 Level Builder."
	cfg.core_problem = "Custom Arrival Curve"
	cfg.floors = int(_floors_spin.value)
	cfg.cars = int(_cars_spin.value)
	cfg.base_pax_rate_per_min = float(_rate_spin.value)
	cfg.sla_max_wait_sec = float(_sla_spin.value)
	cfg.sla_avg_wait_sec = cfg.sla_max_wait_sec * 0.42
	cfg.pax_patience_sec = cfg.sla_max_wait_sec + 20.0
	cfg.dcs_enabled = _dcs_chk.button_pressed
	cfg.power_cap_motors = int(_pwr_spin.value)
	cfg.car_max_speed_mps = clampf(2.8 + float(cfg.floors) * 0.12, 3.0, 9.5)
	cfg.traffic_profile = "custom"
	cfg.custom_arrival_curve = _curve_editor.buckets.duplicate()
	return cfg


func _lbl(txt: String) -> Label:
	var l := Label.new()
	l.text = txt
	return l


class _ArrivalCurveCanvas extends Control:
	var buckets: Array = [0.25, 0.45, 0.85, 0.95, 0.65, 0.4, 0.5, 0.75, 0.9, 0.6, 0.35, 0.2]
	var _dragging: bool = false
	var _font: Font

	func _init() -> void:
		_font = ThemeDB.fallback_font
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			_dragging = event.pressed
			if _dragging:
				_paint(event.position)
		elif event is InputEventMouseMotion and _dragging:
			_paint(event.position)

	func _paint(pos: Vector2) -> void:
		var idx := clampi(int((pos.x / maxf(1.0, size.x)) * float(buckets.size())), 0, buckets.size() - 1)
		var val := clampf(1.0 - (pos.y / maxf(1.0, size.y)), 0.05, 1.0)
		buckets[idx] = snappedf(val, 0.05)
		queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), ThemeFactory.COL_BG_INSET)
		draw_rect(Rect2(Vector2.ZERO, size), ThemeFactory.COL_BORDER, false, 1.0)
		var bw := size.x / float(buckets.size())
		for i in range(buckets.size()):
			var h := float(buckets[i]) * (size.y - 18.0)
			var r := Rect2(float(i) * bw + 3.0, size.y - h - 14.0, maxf(4.0, bw - 6.0), h)
			draw_rect(r, ThemeFactory.COL_AMBER)
			draw_string(_font, Vector2(float(i) * bw + 6.0, size.y - 3.0), "T%d" % (i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, ThemeFactory.COL_TEXT_DIM)
