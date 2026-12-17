class_name TerminalShell
extends Control

## Main 16:9 SHAFT-90 Building Management Terminal Workstation.
## Wires Deterministic Transport Controls, Live KPI Strip, 4 Solution Slots,
## Left Live Shaft Cross-Section (42%), Right Tabbed Workspace (58%),
## 4-Pass Verification & Pareto Histogram Modal, and Share/Import.

signal return_to_inbox()
signal load_next_contract(next_id: String, mode: int)

var engine: SimulationEngine = SimulationEngine.new()
var current_config: LevelConfig = null
var current_mode: int = SimulationEngine.PlayMode.LAYMAN
var current_slot: int = 0
var current_policy: PolicyConfig = PolicyConfig.new()
var current_code: String = ""

var _sim_speed: float = 0.0 # 0 = paused, 1, 10, 100
var _sim_accum: float = 0.0

# Top bar UI
var _contract_lbl: Label
var _mode_btn: Button
var _slot_btns: Array[Button] = []
var _sfx_btn: Button
var _speed_btns: Dictionary = {}

# KPI labels
var _kpi_clock: Label
var _kpi_pax: Label
var _kpi_avg: Label
var _kpi_max: Label
var _kpi_aban: Label
var _kpi_energy: Label
var _kpi_sla: Label

# Workspace components
var _shaft_canvas: ShaftCanvas
var _right_tabs: TabContainer
var _controller_host: VBoxContainer
var _policy_panel: PolicyPanel
var _code_ide_panel: CodeIdePanel
var _space_time_chart: SpaceTimeChart
var _heatmap_chart: WaitHeatmapChart
var _manual_panel: ManualPanel

# Modals
var _modal_backdrop: ColorRect
var _pareto_modal: ParetoHistogramModal
var _share_modal: ShareModal


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()


func open_contract(cfg: LevelConfig, play_mode: int, initial_slot: int = 0) -> void:
	current_config = cfg
	current_mode = play_mode
	current_slot = clampi(initial_slot, 0, SaveManager.NUM_SLOTS - 1)
	_load_slot_into_workspace(current_slot, true)
	_set_speed(1.0) # Playable in 10 seconds — jump straight into live building simulation!


func apply_imported_payload(payload: Dictionary) -> void:
	var kind := str(payload.get("kind", "solution"))
	if kind == "custom_level" and payload.has("level"):
		var cfg := LevelConfig.from_dict(payload["level"])
		open_contract(cfg, current_mode, 0)
		return
	if payload.has("level_id"):
		var lid := str(payload["level_id"])
		if lid != "CUSTOM":
			current_config = CampaignCatalog.get_contract_by_id(lid)
	if payload.has("mode"):
		current_mode = int(payload["mode"])
	if payload.has("policy") and payload["policy"] is Dictionary:
		current_policy = PolicyConfig.from_dict(payload["policy"])
	if payload.has("code"):
		current_code = str(payload["code"])
	_sync_workspace_and_reset()
	_save_current_slot()


func _process(delta: float) -> void:
	if current_config == null or not is_visible_in_tree():
		return
	if _sim_speed > 0.0 and not engine.is_finished:
		# Cap frame catch-up to keep 100x warp responsive on web & desktop
		var step_dt := minf(delta, 0.05) * _sim_speed
		_sim_accum += step_dt
		var max_per_frame := 20.0 if _sim_speed >= 50.0 else 4.0
		var to_run := minf(_sim_accum, max_per_frame)
		if to_run >= SimulationEngine.FIXED_DT:
			_sim_accum -= to_run
			engine.step_seconds(to_run)
			_play_engine_audio()
			if current_mode == SimulationEngine.PlayMode.ENGINEER and engine.vm.watchdog_fault:
				_set_speed(0.0)
				_emit_sfx(&"error")
	_refresh_kpi_strip()
	if current_mode == SimulationEngine.PlayMode.ENGINEER:
		_code_ide_panel.update_vm_status(engine.vm)


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = ThemeFactory.COL_BG_DARK
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var outer := MarginContainer.new()
	outer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	outer.add_theme_constant_override("margin_left", 8)
	outer.add_theme_constant_override("margin_right", 8)
	outer.add_theme_constant_override("margin_top", 6)
	outer.add_theme_constant_override("margin_bottom", 6)
	add_child(outer)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 6)
	outer.add_child(root_v)

	# =========================================================================
	# ROW 1: SHELL HEADER + MODE SWITCH + 4 SOLUTION SLOTS + VERIFY + SHARE
	# =========================================================================
	var shell_panel := PanelContainer.new()
	shell_panel.add_theme_stylebox_override("panel", ThemeFactory.make_inset_panel_style(ThemeFactory.COL_BORDER))
	root_v.add_child(shell_panel)

	var top1 := HBoxContainer.new()
	top1.add_theme_constant_override("separation", 6)
	shell_panel.add_child(top1)

	var back_btn := Button.new()
	back_btn.text = "← INBOX"
	back_btn.pressed.connect(func() -> void:
		_save_current_slot()
		_set_speed(0.0)
		_emit_sfx(&"button")
		return_to_inbox.emit()
	)
	top1.add_child(back_btn)

	_contract_lbl = Label.new()
	_contract_lbl.text = "SHAFT-90"
	_contract_lbl.add_theme_font_size_override("font_size", 14)
	_contract_lbl.add_theme_color_override("font_color", ThemeFactory.COL_AMBER)
	_contract_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_contract_lbl.clip_text = true
	top1.add_child(_contract_lbl)

	_mode_btn = Button.new()
	_mode_btn.text = "MODE 1: CONSOLE"
	_mode_btn.tooltip_text = "Switch between Mode 1 (Layman Dispatch Console) and Mode 2 (Engineer Controller IDE)"
	_mode_btn.pressed.connect(_on_toggle_mode)
	top1.add_child(_mode_btn)

	top1.add_child(VSeparator.new())

	# 4 Solution Slot Tabs
	for i in range(SaveManager.NUM_SLOTS):
		var sb := Button.new()
		sb.text = "S%d" % (i + 1)
		sb.tooltip_text = "Solution Slot %d (auto-saved per contract)" % (i + 1)
		sb.toggle_mode = true
		sb.pressed.connect(_on_slot_selected.bind(i))
		top1.add_child(sb)
		_slot_btns.append(sb)

	top1.add_child(VSeparator.new())

	var verify_btn := Button.new()
	verify_btn.text = "✓ VERIFY (4 PASSES)"
	verify_btn.add_theme_color_override("font_color", ThemeFactory.COL_GREEN)
	verify_btn.pressed.connect(_on_run_verification)
	top1.add_child(verify_btn)

	var share_btn := Button.new()
	share_btn.text = "SHARE"
	share_btn.pressed.connect(_on_open_share)
	top1.add_child(share_btn)

	_sfx_btn = Button.new()
	_sfx_btn.text = "SFX: ON"
	_sfx_btn.pressed.connect(_on_toggle_sfx)
	top1.add_child(_sfx_btn)

	# =========================================================================
	# ROW 2: DETERMINISTIC TRANSPORT BAR + LIVE KPI TELEMETRY STRIP
	# =========================================================================
	var trans_panel := PanelContainer.new()
	trans_panel.add_theme_stylebox_override("panel", ThemeFactory.make_inset_panel_style(ThemeFactory.COL_BORDER))
	root_v.add_child(trans_panel)

	var top2 := HBoxContainer.new()
	top2.add_theme_constant_override("separation", 6)
	trans_panel.add_child(top2)

	var reset_btn := Button.new()
	reset_btn.text = "⏮ RESET"
	reset_btn.pressed.connect(func() -> void:
		_emit_sfx(&"button")
		engine.reset()
		_sim_accum = 0.0
		_refresh_kpi_strip()
	)
	top2.add_child(reset_btn)

	var step_btn := Button.new()
	step_btn.text = "⏭ +1s"
	step_btn.tooltip_text = "Deterministic single-second step"
	step_btn.pressed.connect(func() -> void:
		_emit_sfx(&"button")
		_set_speed(0.0)
		engine.step_seconds(1.0)
		_refresh_kpi_strip()
	)
	top2.add_child(step_btn)

	for pair in [[0.0, "⏸"], [1.0, "▶ 1×"], [10.0, "⏩ 10×"], [100.0, "⚡ 100×"]]:
		var spd: float = pair[0]
		var b := Button.new()
		b.text = pair[1]
		b.toggle_mode = true
		b.pressed.connect(func() -> void:
			_emit_sfx(&"button")
			_set_speed(spd)
		)
		top2.add_child(b)
		_speed_btns[spd] = b

	var skip_btn := Button.new()
	skip_btn.text = "⚠ SKIP TO SLA FAIL"
	skip_btn.tooltip_text = "Fast-forward deterministically until the first SLA violation or completion"
	skip_btn.pressed.connect(_on_skip_to_sla_violation)
	top2.add_child(skip_btn)

	top2.add_child(VSeparator.new())

	# Live KPI Strip
	var kpi_row := HBoxContainer.new()
	kpi_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	kpi_row.add_theme_constant_override("separation", 10)
	top2.add_child(kpi_row)

	_kpi_clock = _add_kpi_label(kpi_row, "08:00:00", ThemeFactory.COL_AMBER)
	_kpi_pax = _add_kpi_label(kpi_row, "PAX 0/0", ThemeFactory.COL_TEXT)
	_kpi_avg = _add_kpi_label(kpi_row, "AVG 0.0s", ThemeFactory.COL_TEAL)
	_kpi_max = _add_kpi_label(kpi_row, "MAX 0.0s", ThemeFactory.COL_TEAL)
	_kpi_aban = _add_kpi_label(kpi_row, "ABAN 0", ThemeFactory.COL_GREEN)
	_kpi_energy = _add_kpi_label(kpi_row, "0.00 kWh", ThemeFactory.COL_TEXT)
	_kpi_sla = _add_kpi_label(kpi_row, "SLA OK", ThemeFactory.COL_GREEN)

	# =========================================================================
	# MAIN WORKSPACE: LEFT SHAFT CROSS-SECTION (42%) | RIGHT TABBED WORKSPACE (58%)
	# =========================================================================
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 8)
	root_v.add_child(split)

	_shaft_canvas = ShaftCanvas.new()
	_shaft_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_shaft_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_shaft_canvas.size_flags_stretch_ratio = 0.42
	split.add_child(_shaft_canvas)

	_right_tabs = TabContainer.new()
	_right_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_right_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_right_tabs.size_flags_stretch_ratio = 0.58
	split.add_child(_right_tabs)

	# Tab 1: Controller (hosts PolicyPanel or CodeIdePanel)
	_controller_host = VBoxContainer.new()
	_controller_host.name = "CONTROLLER"
	_controller_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_controller_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_right_tabs.add_child(_controller_host)

	_policy_panel = PolicyPanel.new()
	_policy_panel.policy_changed.connect(_on_policy_changed)
	_policy_panel.fork_to_engineer_requested.connect(_on_fork_to_engineer)
	_controller_host.add_child(_policy_panel)

	_code_ide_panel = CodeIdePanel.new()
	_code_ide_panel.code_applied.connect(_on_code_applied)
	_controller_host.add_child(_code_ide_panel)

	# Tab 2: Space-Time Diagram
	_space_time_chart = SpaceTimeChart.new()
	_space_time_chart.name = "SPACE-TIME"
	_right_tabs.add_child(_space_time_chart)

	# Tab 3: Wait-Time Heatmap
	_heatmap_chart = WaitHeatmapChart.new()
	_heatmap_chart.name = "WAIT HEATMAP"
	_right_tabs.add_child(_heatmap_chart)

	# Tab 4: Contract Spec & Manual
	_manual_panel = ManualPanel.new()
	_manual_panel.name = "SPEC & MANUAL"
	_right_tabs.add_child(_manual_panel)

	# =========================================================================
	# MODAL OVERLAY LAYER
	# =========================================================================
	_modal_backdrop = ColorRect.new()
	_modal_backdrop.color = Color(0.05, 0.06, 0.08, 0.74)
	_modal_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_modal_backdrop.visible = false
	add_child(_modal_backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_modal_backdrop.add_child(center)

	_pareto_modal = ParetoHistogramModal.new()
	_pareto_modal.closed.connect(_close_modals)
	_pareto_modal.next_contract_requested.connect(_on_next_contract)
	center.add_child(_pareto_modal)

	_share_modal = ShareModal.new()
	_share_modal.closed.connect(_close_modals)
	_share_modal.payload_imported.connect(func(p: Dictionary) -> void:
		_close_modals()
		apply_imported_payload(p)
	)
	center.add_child(_share_modal)


func _load_slot_into_workspace(slot_idx: int, keep_requested_mode: bool = false) -> void:
	current_slot = clampi(slot_idx, 0, SaveManager.NUM_SLOTS - 1)
	var saved := SaveManager.load_slot(current_config.id, current_slot)
	if not saved.is_empty():
		if not keep_requested_mode:
			current_mode = int(saved.get("mode", current_mode))
		current_policy = PolicyConfig.from_dict(saved.get("policy", {}))
		current_code = str(saved.get("code", ""))
	else:
		current_policy = PolicyConfig.new()
		current_policy.ensure_zones_for_level(current_config)
		current_code = current_policy.generate_mode2_code(current_config)

	if current_code.strip_edges().is_empty():
		current_code = current_policy.generate_mode2_code(current_config)

	_sync_workspace_and_reset()


func _sync_workspace_and_reset() -> void:
	if current_config == null:
		return
	current_policy.ensure_zones_for_level(current_config)
	_contract_lbl.text = "%s: %s  [%dF / %dC]" % [
		current_config.id, current_config.title.to_upper(), current_config.floors, current_config.cars
	]
	var is_m1 := current_mode == SimulationEngine.PlayMode.LAYMAN
	_mode_btn.text = "MODE 1: CONSOLE ⇄" if is_m1 else "MODE 2: IDE ⇄"
	_mode_btn.add_theme_color_override("font_color", ThemeFactory.COL_AMBER if is_m1 else ThemeFactory.COL_TEAL)

	for i in range(_slot_btns.size()):
		_slot_btns[i].button_pressed = (i == current_slot)

	_policy_panel.visible = is_m1
	_code_ide_panel.visible = not is_m1
	_policy_panel.bind_state(current_config, current_policy)
	_code_ide_panel.bind_context(current_config, current_policy, current_code)
	_manual_panel.bind_contract(current_config)

	engine.setup(current_config, current_mode, current_policy, current_code, 0)
	_shaft_canvas.set_engine(engine)
	_space_time_chart.set_engine(engine)
	_heatmap_chart.set_engine(engine)
	if not is_m1:
		_code_ide_panel.update_vm_status(engine.vm)
	_refresh_kpi_strip()


func _save_current_slot() -> void:
	if current_config == null:
		return
	if current_mode == SimulationEngine.PlayMode.ENGINEER:
		current_code = _code_ide_panel.get_code_text()
	SaveManager.save_slot(current_config.id, current_slot, current_mode, current_policy.to_dict(), current_code)


func _on_policy_changed(pol: PolicyConfig) -> void:
	current_policy = pol
	engine.apply_live_policy(current_policy)
	_save_current_slot()


func _on_fork_to_engineer(generated_code: String) -> void:
	_emit_sfx(&"switch")
	current_code = generated_code
	current_mode = SimulationEngine.PlayMode.ENGINEER
	_sync_workspace_and_reset()
	_save_current_slot()


func _on_code_applied(code_text: String) -> void:
	current_code = code_text
	engine.setup(current_config, current_mode, current_policy, current_code, 0)
	_code_ide_panel.update_vm_status(engine.vm)
	_save_current_slot()
	if engine.vm.compile_error.is_empty():
		_emit_sfx(&"button")
		_set_speed(1.0)
	else:
		_emit_sfx(&"error")
		_set_speed(0.0)


func _on_toggle_mode() -> void:
	_save_current_slot()
	_emit_sfx(&"switch")
	if current_mode == SimulationEngine.PlayMode.LAYMAN:
		current_mode = SimulationEngine.PlayMode.ENGINEER
		if current_code.strip_edges().is_empty():
			current_code = current_policy.generate_mode2_code(current_config)
	else:
		current_mode = SimulationEngine.PlayMode.LAYMAN
	_sync_workspace_and_reset()


func _on_slot_selected(slot_idx: int) -> void:
	if slot_idx == current_slot:
		_slot_btns[slot_idx].button_pressed = true
		return
	_save_current_slot()
	_emit_sfx(&"button")
	_load_slot_into_workspace(slot_idx, false)


func _on_skip_to_sla_violation() -> void:
	_emit_sfx(&"button")
	_set_speed(0.0)
	if engine.is_finished:
		engine.reset()
	var prev_v := engine.sla_violations.size()
	var guard := 0
	while not engine.is_finished and guard < 6000:
		engine.step_seconds(0.5)
		guard += 1
		if engine.sla_violations.size() > prev_v:
			_emit_sfx(&"alarm")
			break
		if current_mode == SimulationEngine.PlayMode.ENGINEER and engine.vm.watchdog_fault:
			_emit_sfx(&"error")
			break
	_refresh_kpi_strip()
	if current_mode == SimulationEngine.PlayMode.ENGINEER:
		_code_ide_panel.update_vm_status(engine.vm)


func _on_run_verification() -> void:
	_save_current_slot()
	_set_speed(0.0)
	var res := SimulationEngine.run_four_pass_verification(current_config, current_mode, current_policy, current_code)
	if bool(res.get("all_passed", false)):
		_emit_sfx(&"pass")
		SaveManager.record_completion(
			current_config.id,
			current_mode,
			float(res.get("avg_wait", 0.0)),
			float(res.get("max_wait", 0.0)),
			float(res.get("energy_kwh", 0.0))
		)
	else:
		_emit_sfx(&"alarm")
	_pareto_modal.show_results(current_config, current_mode, res)
	_open_modal(_pareto_modal)


func _on_open_share() -> void:
	_save_current_slot()
	var payload := {
		"kind": "solution",
		"level_id": current_config.id,
		"mode": current_mode,
		"policy": current_policy.to_dict(),
		"code": current_code,
	}
	_share_modal.open_with_payload(payload)
	_open_modal(_share_modal)


func _on_next_contract() -> void:
	_close_modals()
	var all_c := CampaignCatalog.get_all_contracts()
	for i in range(all_c.size() - 1):
		if all_c[i].id == current_config.id:
			load_next_contract.emit(all_c[i + 1].id, current_mode)
			return


func _on_toggle_sfx() -> void:
	if has_node("/root/SfxSynth"):
		var sfx := get_node("/root/SfxSynth")
		var next_mute := not bool(sfx.is_muted())
		sfx.set_muted(next_mute)
		_sfx_btn.text = "SFX: OFF" if next_mute else "SFX: ON"


func _set_speed(spd: float) -> void:
	_sim_speed = spd
	for k in _speed_btns.keys():
		(_speed_btns[k] as Button).button_pressed = is_equal_approx(float(k), spd)


func _refresh_kpi_strip() -> void:
	if engine == null or engine.config == null:
		return
	var snap := engine.get_metrics_snapshot()
	var cfg := engine.config
	_kpi_clock.text = str(snap["clock"])
	_kpi_pax.text = "PAX %d/%d" % [int(snap["delivered"]), int(snap["total_pax"])]

	var avg_w := float(snap["avg_wait"])
	_kpi_avg.text = "AVG %.1fs" % avg_w
	_kpi_avg.add_theme_color_override("font_color", ThemeFactory.COL_GREEN if avg_w <= cfg.sla_avg_wait_sec else ThemeFactory.COL_RED)

	var max_w := float(snap["max_wait"])
	_kpi_max.text = "MAX %.1fs" % max_w
	_kpi_max.add_theme_color_override("font_color", ThemeFactory.COL_GREEN if max_w <= cfg.sla_max_wait_sec * 0.8 else (ThemeFactory.COL_AMBER if max_w <= cfg.sla_max_wait_sec else ThemeFactory.COL_RED))

	var aban := int(snap["abandoned"])
	_kpi_aban.text = "ABAN %d" % aban
	_kpi_aban.add_theme_color_override("font_color", ThemeFactory.COL_GREEN if aban <= cfg.sla_max_abandoned else ThemeFactory.COL_RED)

	_kpi_energy.text = "%.2f kWh" % float(snap["energy_kwh"])

	if engine.is_finished:
		if bool(snap["sla_passed"]):
			_kpi_sla.text = "PASS ✓"
			_kpi_sla.add_theme_color_override("font_color", ThemeFactory.COL_GREEN)
		else:
			_kpi_sla.text = "SLA FAIL ✕"
			_kpi_sla.add_theme_color_override("font_color", ThemeFactory.COL_RED)
	elif not bool(snap["sla_passed"]):
		_kpi_sla.text = "SLA BREACH!"
		_kpi_sla.add_theme_color_override("font_color", ThemeFactory.COL_RED)
	else:
		_kpi_sla.text = "SLA NOMINAL"
		_kpi_sla.add_theme_color_override("font_color", ThemeFactory.COL_GREEN)


func _play_engine_audio() -> void:
	# Avoid audio spam during 100x warp
	if _sim_speed >= 50.0:
		return
	if engine.frame_events.get("alarm", false):
		_emit_sfx(&"alarm")
	elif engine.frame_events.get("chime", false):
		_emit_sfx(&"chime")
	elif engine.frame_events.get("door", false):
		_emit_sfx(&"door")


func _open_modal(m: Control) -> void:
	_pareto_modal.visible = false
	_share_modal.visible = false
	_modal_backdrop.visible = true
	m.visible = true


func _close_modals() -> void:
	_modal_backdrop.visible = false
	_pareto_modal.visible = false
	_share_modal.visible = false


func _add_kpi_label(parent: HBoxContainer, txt: String, col: Color) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_color", col)
	parent.add_child(l)
	return l


func _emit_sfx(sfx_name: StringName) -> void:
	if has_node("/root/GlobalEventBus"):
		get_node("/root/GlobalEventBus").sfx_requested.emit(sfx_name)
