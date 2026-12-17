class_name StartMenu
extends Control

## Diegetic SHAFT-90 Starting Menu & Contract Inbox.
## Features prominent Mode 1 (Layman) vs. Mode 2 (Engineer) selection,
## Act 1-4 Contract Inbox with completion status, paper memo preview,
## Custom Level Builder, and Base64 Share Import.

signal launch_contract(config: LevelConfig, mode: int)
signal import_payload_received(payload: Dictionary)

var _selected_mode: int = SimulationEngine.PlayMode.LAYMAN
var _contracts: Array[LevelConfig] = []
var _selected_contract: LevelConfig = null
var _act_filter: int = 0 # 0 = ALL, 1..4 = specific Act

var _mode1_btn: Button
var _mode2_btn: Button
var _mode_desc_lbl: Label
var _contract_list_box: VBoxContainer
var _act_buttons: Array[Button] = []
var _memo_subj: Label
var _memo_meta: Label
var _memo_body: Label
var _memo_sla: Label
var _memo_best: Label
var _launch_btn: Button
var _builder_modal: CustomBuilderModal
var _share_modal: ShareModal
var _modal_backdrop: ColorRect


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_contracts = CampaignCatalog.get_all_contracts()
	_selected_contract = _contracts[0]
	_build_ui()
	_refresh_mode_ui()
	_rebuild_contract_list()
	_refresh_preview()
	_launch_btn.grab_focus()


func refresh_progress() -> void:
	_rebuild_contract_list()
	_refresh_preview()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = ThemeFactory.COL_BG_DARK
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	add_child(margin)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 10)
	margin.add_child(root_v)

	# 1. Diegetic Terminal Banner
	var hdr_panel := PanelContainer.new()
	hdr_panel.add_theme_stylebox_override("panel", ThemeFactory.make_inset_panel_style(ThemeFactory.COL_AMBER_DIM))
	root_v.add_child(hdr_panel)

	var hdr_row := HBoxContainer.new()
	hdr_panel.add_child(hdr_row)

	var title_v := VBoxContainer.new()
	title_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_row.add_child(title_v)

	var t_lbl := Label.new()
	t_lbl.text = "SHAFT-90 // VERTICAL TRANSPORTATION SYSTEMS TERMINAL"
	t_lbl.add_theme_font_size_override("font_size", 20)
	t_lbl.add_theme_color_override("font_color", ThemeFactory.COL_AMBER)
	title_v.add_child(t_lbl)

	var sub_lbl := Label.new()
	sub_lbl.text = "OPEN-ENDED ELEVATOR SCHEDULING & RESOURCE-ALLOCATION WORKSTATION  •  16 CONTRACTS ACROSS 4 ACTS"
	sub_lbl.add_theme_font_size_override("font_size", 11)
	sub_lbl.add_theme_color_override("font_color", ThemeFactory.COL_TEXT_DIM)
	title_v.add_child(sub_lbl)

	var util_row := HBoxContainer.new()
	hdr_row.add_child(util_row)

	var builder_btn := Button.new()
	builder_btn.text = "+ CUSTOM LEVEL BUILDER"
	builder_btn.pressed.connect(func() -> void:
		_open_modal(_builder_modal)
	)
	util_row.add_child(builder_btn)

	var import_btn := Button.new()
	import_btn.text = "IMPORT SHARE CODE"
	import_btn.pressed.connect(func() -> void:
		_share_modal.open_with_payload({"kind": "info", "app": "SHAFT-90"})
		_open_modal(_share_modal)
	)
	util_row.add_child(import_btn)

	# 2. Prominent 2-Mode Selector (Layman vs. Engineer)
	var mode_panel := PanelContainer.new()
	mode_panel.add_theme_stylebox_override("panel", ThemeFactory.make_inset_panel_style(ThemeFactory.COL_BORDER_BRIGHT))
	root_v.add_child(mode_panel)

	var mode_v := VBoxContainer.new()
	mode_v.add_theme_constant_override("separation", 6)
	mode_panel.add_child(mode_v)

	var mode_hdr := Label.new()
	mode_hdr.text = "SELECT OPERATOR MODE (PLAYABLE ON ALL 16 CONTRACTS — SEPARATE PARETO TIERS)"
	mode_hdr.add_theme_font_size_override("font_size", 11)
	mode_hdr.add_theme_color_override("font_color", ThemeFactory.COL_TEAL)
	mode_v.add_child(mode_hdr)

	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 10)
	mode_v.add_child(mode_row)

	_mode1_btn = Button.new()
	_mode1_btn.text = "MODE 1: DISPATCH CONSOLE  [LAYMAN / POLICY SWITCHBOARD]"
	_mode1_btn.toggle_mode = true
	_mode1_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mode1_btn.custom_minimum_size = Vector2(0, 38)
	_mode1_btn.pressed.connect(func() -> void:
		_selected_mode = SimulationEngine.PlayMode.LAYMAN
		_play_click()
		_refresh_mode_ui()
		_rebuild_contract_list()
		_refresh_preview()
	)
	mode_row.add_child(_mode1_btn)

	_mode2_btn = Button.new()
	_mode2_btn.text = "MODE 2: CONTROLLER IDE  [ENGINEER / REAL-WORLD CODE]"
	_mode2_btn.toggle_mode = true
	_mode2_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mode2_btn.custom_minimum_size = Vector2(0, 38)
	_mode2_btn.pressed.connect(func() -> void:
		_selected_mode = SimulationEngine.PlayMode.ENGINEER
		_play_click()
		_refresh_mode_ui()
		_rebuild_contract_list()
		_refresh_preview()
	)
	mode_row.add_child(_mode2_btn)

	_mode_desc_lbl = Label.new()
	_mode_desc_lbl.add_theme_font_size_override("font_size", 11)
	_mode_desc_lbl.add_theme_color_override("font_color", ThemeFactory.COL_TEXT_DIM)
	mode_v.add_child(_mode_desc_lbl)

	# 3. Split Body: Left Contract Inbox | Right Paper Spec Preview
	var body_h := HBoxContainer.new()
	body_h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_h.add_theme_constant_override("separation", 12)
	root_v.add_child(body_h)

	# Left Inbox Panel
	var inbox_panel := PanelContainer.new()
	inbox_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inbox_panel.size_flags_stretch_ratio = 1.15
	body_h.add_child(inbox_panel)

	var inbox_v := VBoxContainer.new()
	inbox_panel.add_child(inbox_v)

	var act_row := HBoxContainer.new()
	inbox_v.add_child(act_row)
	var act_names := ["ALL (16)", "ACT 1: BASICS", "ACT 2: ZONING", "ACT 3: SYSTEMS", "ACT 4: CAPSTONE"]
	for i in range(act_names.size()):
		var ab := Button.new()
		ab.text = act_names[i]
		ab.toggle_mode = true
		ab.button_pressed = (i == 0)
		ab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ab.pressed.connect(_on_act_filter.bind(i))
		act_row.add_child(ab)
		_act_buttons.append(ab)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	inbox_v.add_child(scroll)

	_contract_list_box = VBoxContainer.new()
	_contract_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_contract_list_box.add_theme_constant_override("separation", 4)
	scroll.add_child(_contract_list_box)

	# Right Contract Spec Sheet & Launch Panel
	var right_v := VBoxContainer.new()
	right_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_v.size_flags_stretch_ratio = 0.85
	right_v.add_theme_constant_override("separation", 10)
	body_h.add_child(right_v)

	var paper := PanelContainer.new()
	paper.size_flags_vertical = Control.SIZE_EXPAND_FILL
	paper.add_theme_stylebox_override("panel", ThemeFactory.make_paper_memo_style())
	right_v.add_child(paper)

	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 8)
	paper.add_child(pv)

	_memo_subj = Label.new()
	_memo_subj.add_theme_font_size_override("font_size", 15)
	_memo_subj.add_theme_color_override("font_color", ThemeFactory.COL_PAPER_INK)
	_memo_subj.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pv.add_child(_memo_subj)

	_memo_meta = Label.new()
	_memo_meta.add_theme_font_size_override("font_size", 11)
	_memo_meta.add_theme_color_override("font_color", Color("#4a535e"))
	_memo_meta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pv.add_child(_memo_meta)

	pv.add_child(HSeparator.new())

	_memo_body = Label.new()
	_memo_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_memo_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_memo_body.add_theme_font_size_override("font_size", 13)
	_memo_body.add_theme_color_override("font_color", ThemeFactory.COL_PAPER_INK)
	pv.add_child(_memo_body)

	_memo_sla = Label.new()
	_memo_sla.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_memo_sla.add_theme_font_size_override("font_size", 12)
	_memo_sla.add_theme_color_override("font_color", Color("#7d3b0b"))
	pv.add_child(_memo_sla)

	_memo_best = Label.new()
	_memo_best.add_theme_font_size_override("font_size", 11)
	_memo_best.add_theme_color_override("font_color", Color("#1b5e38"))
	pv.add_child(_memo_best)

	_launch_btn = Button.new()
	_launch_btn.text = "▶ OPEN CONTRACT IN TERMINAL"
	_launch_btn.custom_minimum_size = Vector2(0, 48)
	_launch_btn.add_theme_font_size_override("font_size", 15)
	_launch_btn.add_theme_color_override("font_color", ThemeFactory.COL_AMBER)
	_launch_btn.pressed.connect(func() -> void:
		_play_click()
		if _selected_contract != null:
			launch_contract.emit(_selected_contract, _selected_mode)
	)
	right_v.add_child(_launch_btn)

	# Modals Layer
	_modal_backdrop = ColorRect.new()
	_modal_backdrop.color = Color(0.05, 0.06, 0.08, 0.72)
	_modal_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_modal_backdrop.visible = false
	add_child(_modal_backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_modal_backdrop.add_child(center)

	_builder_modal = CustomBuilderModal.new()
	_builder_modal.closed.connect(_close_modals)
	_builder_modal.level_created.connect(func(cfg: LevelConfig) -> void:
		_close_modals()
		launch_contract.emit(cfg, _selected_mode)
	)
	center.add_child(_builder_modal)

	_share_modal = ShareModal.new()
	_share_modal.closed.connect(_close_modals)
	_share_modal.payload_imported.connect(func(payload: Dictionary) -> void:
		_close_modals()
		import_payload_received.emit(payload)
	)
	center.add_child(_share_modal)


func _open_modal(modal: Control) -> void:
	_builder_modal.visible = false
	_share_modal.visible = false
	_modal_backdrop.visible = true
	modal.visible = true


func _close_modals() -> void:
	_modal_backdrop.visible = false
	_builder_modal.visible = false
	_share_modal.visible = false
	_launch_btn.grab_focus()


func _on_act_filter(act_idx: int) -> void:
	_act_filter = act_idx
	for i in range(_act_buttons.size()):
		_act_buttons[i].button_pressed = (i == act_idx)
	_play_click()
	_rebuild_contract_list()


func _refresh_mode_ui() -> void:
	var is_m1 := _selected_mode == SimulationEngine.PlayMode.LAYMAN
	_mode1_btn.button_pressed = is_m1
	_mode2_btn.button_pressed = not is_m1
	if is_m1:
		_mode_desc_lbl.text = "MODE 1 (LAYMAN): Tactile electromechanical switches (FCFS / NEAREST / SCAN / LOOK), Idle Parking, Zone Splits, Anti-Starvation & 'Inspect Underlying Logic' bridge."
	else:
		_mode_desc_lbl.text = "MODE 2 (ENGINEER): Full kinematics, IR door sensor re-triggers, counterweight energy physics, DCS destination data & live sandboxed JS/TS Controller IDE with Watchdog."


func _rebuild_contract_list() -> void:
	for c in _contract_list_box.get_children():
		c.queue_free()

	for cfg in _contracts:
		if _act_filter > 0 and cfg.act != _act_filter:
			continue
		var prog := SaveManager.get_progress(cfg.id, _selected_mode)
		var cleared := bool(prog.get("cleared", false))
		var mark := "✓" if cleared else "○"
		var tags := ""
		if cfg.dcs_enabled: tags += " [DCS]"
		if cfg.vip_floor > 0: tags += " [VIP]"
		if cfg.sky_lobby_floor > 0: tags += " [SKY]"
		if cfg.power_cap_motors > 0: tags += " [PWR]"
		if not cfg.code_blue_times.is_empty(): tags += " [MED]"
		if not cfg.maintenance_events.is_empty(): tags += " [OUTAGE]"

		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.toggle_mode = true
		btn.button_pressed = (_selected_contract != null and _selected_contract.id == cfg.id)
		btn.text = " %s  %s  %-20s  |  %2dF / %2dC  |  %s%s" % [
			mark, cfg.id, cfg.title, cfg.floors, cfg.cars, cfg.building_type, tags
		]
		if cleared:
			btn.add_theme_color_override("font_color", ThemeFactory.COL_GREEN)
		btn.pressed.connect(func() -> void:
			_selected_contract = cfg
			_play_click()
			_rebuild_contract_list()
			_refresh_preview()
		)
		_contract_list_box.add_child(btn)


func _refresh_preview() -> void:
	if _selected_contract == null:
		return
	var cfg := _selected_contract
	_memo_subj.text = cfg.memo_subject
	_memo_meta.text = "FROM: %s\nBUILDING: %s  •  %d Floors  •  %d Elevators\nCONCEPT: %s" % [
		cfg.memo_from, cfg.building_type, cfg.floors, cfg.cars, cfg.core_problem
	]
	_memo_body.text = cfg.memo_body
	var vip_txt := " | VIP < %ds" % int(cfg.sla_vip_max_wait_sec) if cfg.sla_vip_max_wait_sec > 0.0 else ""
	_memo_sla.text = "TARGET SLA: Max Wait <= %ds  |  Avg Wait <= %ds  |  Abandoned <= %d%s" % [
		int(cfg.sla_max_wait_sec), int(cfg.sla_avg_wait_sec), cfg.sla_max_abandoned, vip_txt
	]

	var prog := SaveManager.get_progress(cfg.id, _selected_mode)
	if bool(prog.get("cleared", false)):
		_memo_best.text = "BEST RECORD (THIS MODE): Avg %.1fs  |  Max %.1fs  |  Energy %.2f kWh" % [
			float(prog.get("best_avg_wait", 0.0)),
			float(prog.get("best_max_wait", 0.0)),
			float(prog.get("best_energy", 0.0)),
		]
	else:
		_memo_best.text = "STATUS: UNVERIFIED IN THIS MODE — PASS ALL 4 SEEDS TO SIGN OFF"


func _play_click() -> void:
	if has_node("/root/GlobalEventBus"):
		get_node("/root/GlobalEventBus").sfx_requested.emit(&"button")
