class_name PolicyPanel
extends ScrollContainer

## Mode 1: Dispatch Console (Layman / Policy Mode).
## Tactile 1990s switchboard UI with Strategy selector, Behavioral Modifiers,
## Time-of-Day 3-block scheduler, Per-Car Zone Splits, and the "Inspect Underlying Logic" bridge.

signal policy_changed(policy: PolicyConfig)
signal inspect_logic_requested()
signal fork_to_engineer_requested(generated_code: String)

var _policy: PolicyConfig = PolicyConfig.new()
var _config: LevelConfig = null
var _updating_ui: bool = false

var _strat_buttons: Dictionary = {}
var _idle_buttons: Dictionary = {}
var _full_bypass_chk: CheckButton
var _vip_chk: CheckButton
var _starve_chk: CheckButton
var _starve_slider: HSlider
var _starve_val_lbl: Label
var _tod_chk: CheckButton
var _tod_container: VBoxContainer
var _tod_strat_opts: Array[OptionButton] = []
var _tod_idle_opts: Array[OptionButton] = []
var _zones_box: VBoxContainer
var _inspect_preview: PanelContainer
var _inspect_code: TextEdit


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED

	var root_v := VBoxContainer.new()
	root_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_v.add_theme_constant_override("separation", 10)
	add_child(root_v)

	# 1. Core Strategy Selector
	var strat_card := _make_section(root_v, "1. CORE SCHEDULING ALGORITHM (ONE-CLICK DISPATCH RELAY)")
	var strat_row := HBoxContainer.new()
	strat_card.add_child(strat_row)
	var strat_tips := {
		"FCFS": "First-Come, First-Served\nSimple queue order; high travel & wait.",
		"NEAREST": "Nearest Car\nDispatches closest car; fast locally, can starve edges.",
		"SCAN": "SCAN (Elevator Sweep)\nSweeps up and down in direction; fair & predictable.",
		"LOOK": "LOOK (Smart Reverse)\nReverses once no calls remain ahead; optimal baseline.",
	}
	for s in PolicyConfig.STRATEGIES:
		var btn := Button.new()
		btn.text = s
		btn.toggle_mode = true
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.tooltip_text = strat_tips.get(s, "")
		btn.pressed.connect(_on_strategy_selected.bind(s))
		strat_row.add_child(btn)
		_strat_buttons[s] = btn

	var strat_desc := Label.new()
	strat_desc.text = "FCFS = arrival order  |  NEAREST = closest car  |  SCAN = full sweep  |  LOOK = reverse when clear ahead"
	strat_desc.add_theme_font_size_override("font_size", 11)
	strat_desc.add_theme_color_override("font_color", ThemeFactory.COL_TEXT_DIM)
	strat_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	strat_card.add_child(strat_desc)

	# 2. Behavioral Modifiers
	var mod_card := _make_section(root_v, "2. BEHAVIORAL MODIFIERS & SAFETY OVERRIDES")

	var idle_row := HBoxContainer.new()
	mod_card.add_child(idle_row)
	var idle_lbl := Label.new()
	idle_lbl.text = "IDLE PARKING:"
	idle_lbl.custom_minimum_size = Vector2(115, 0)
	idle_row.add_child(idle_lbl)
	var idle_labels := {"STAY": "Stay Put (Low kWh)", "LOBBY": "Return to Lobby", "SPREAD": "Spread Evenly"}
	for m in PolicyConfig.IDLE_MODES:
		var btn := Button.new()
		btn.text = idle_labels[m]
		btn.toggle_mode = true
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(_on_idle_selected.bind(m))
		idle_row.add_child(btn)
		_idle_buttons[m] = btn

	var sw_row := HBoxContainer.new()
	mod_card.add_child(sw_row)
	_full_bypass_chk = CheckButton.new()
	_full_bypass_chk.text = "Full-Car Bypass (skip hall calls when full)"
	_full_bypass_chk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_full_bypass_chk.toggled.connect(func(v: bool) -> void:
		if _updating_ui: return
		_policy.full_car_bypass = v
		_emit_changed()
	)
	sw_row.add_child(_full_bypass_chk)

	_vip_chk = CheckButton.new()
	_vip_chk.text = "VIP Express Priority"
	_vip_chk.toggled.connect(func(v: bool) -> void:
		if _updating_ui: return
		_policy.vip_priority = v
		_emit_changed()
	)
	sw_row.add_child(_vip_chk)

	var starve_row := HBoxContainer.new()
	mod_card.add_child(starve_row)
	_starve_chk = CheckButton.new()
	_starve_chk.text = "Anti-Starvation:"
	_starve_chk.toggled.connect(func(v: bool) -> void:
		if _updating_ui: return
		_policy.anti_starvation_enabled = v
		_starve_slider.editable = v
		_emit_changed()
	)
	starve_row.add_child(_starve_chk)

	_starve_slider = HSlider.new()
	_starve_slider.min_value = 30.0
	_starve_slider.max_value = 180.0
	_starve_slider.step = 5.0
	_starve_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_starve_slider.value_changed.connect(func(v: float) -> void:
		if _updating_ui: return
		_policy.anti_starvation_sec = v
		_starve_val_lbl.text = "%ds" % int(v)
		_emit_changed()
	)
	starve_row.add_child(_starve_slider)

	_starve_val_lbl = Label.new()
	_starve_val_lbl.custom_minimum_size = Vector2(44, 0)
	_starve_val_lbl.add_theme_color_override("font_color", ThemeFactory.COL_AMBER)
	starve_row.add_child(_starve_val_lbl)

	# 3. Time-of-Day 3-Block Scheduler
	var tod_card := _make_section(root_v, "3. TIME-OF-DAY POLICY SCHEDULER (MORNING / MIDDAY / EVENING)")
	_tod_chk = CheckButton.new()
	_tod_chk.text = "Enable Automatic 3-Block Time-of-Day Swapping"
	_tod_chk.toggled.connect(func(v: bool) -> void:
		if _updating_ui: return
		_policy.tod_enabled = v
		_tod_container.visible = v
		_emit_changed()
	)
	tod_card.add_child(_tod_chk)

	_tod_container = VBoxContainer.new()
	_tod_container.visible = false
	tod_card.add_child(_tod_container)
	var block_names := ["MORNING (0-33%)", "MIDDAY (33-66%)", "EVENING (66-100%)"]
	for bi in range(3):
		var brow := HBoxContainer.new()
		_tod_container.add_child(brow)
		var blbl := Label.new()
		blbl.text = block_names[bi]
		blbl.custom_minimum_size = Vector2(138, 0)
		blbl.add_theme_color_override("font_color", ThemeFactory.COL_TEAL)
		brow.add_child(blbl)

		var s_opt := OptionButton.new()
		for s in PolicyConfig.STRATEGIES:
			s_opt.add_item(s)
		s_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s_opt.item_selected.connect(_on_tod_changed.bind(bi))
		brow.add_child(s_opt)
		_tod_strat_opts.append(s_opt)

		var i_opt := OptionButton.new()
		for m in PolicyConfig.IDLE_MODES:
			i_opt.add_item("Idle: " + m)
		i_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		i_opt.item_selected.connect(_on_tod_changed.bind(bi))
		brow.add_child(i_opt)
		_tod_idle_opts.append(i_opt)

	# 4. Spatial Partitioning (Per-Car Zone Split)
	var zone_card := _make_section(root_v, "4. SHAFT ZONE SPLIT (SPATIAL PARTITIONING)")
	var preset_row := HBoxContainer.new()
	zone_card.add_child(preset_row)
	var plbl := Label.new()
	plbl.text = "QUICK SPLIT:"
	preset_row.add_child(plbl)
	for preset_key in [["ALL", "All Floors"], ["LOW_HIGH", "Low / High Split"], ["EQUAL_BANDS", "Equal Bands"]]:
		var pb := Button.new()
		pb.text = preset_key[1]
		pb.pressed.connect(func() -> void:
			if _config == null: return
			_policy.apply_auto_zone_split(_config, preset_key[0])
			_rebuild_zone_rows()
			_emit_changed()
		)
		preset_row.add_child(pb)

	_zones_box = VBoxContainer.new()
	zone_card.add_child(_zones_box)

	# 5. The Bridge: Inspect Underlying Logic
	var bridge_card := _make_section(root_v, "5. THE BRIDGE — INSPECT UNDERLYING CONTROLLER LOGIC")
	var brow2 := HBoxContainer.new()
	bridge_card.add_child(brow2)

	var inspect_btn := Button.new()
	inspect_btn.text = "INSPECT GENERATED CODE ▼"
	inspect_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inspect_btn.pressed.connect(func() -> void:
		_refresh_inspect_preview()
		_inspect_preview.visible = not _inspect_preview.visible
		inspect_logic_requested.emit()
	)
	brow2.add_child(inspect_btn)

	var fork_btn := Button.new()
	fork_btn.text = "FORK TO MODE 2 IDE →"
	fork_btn.add_theme_color_override("font_color", ThemeFactory.COL_AMBER)
	fork_btn.pressed.connect(func() -> void:
		if _config != null:
			fork_to_engineer_requested.emit(_policy.generate_mode2_code(_config))
	)
	brow2.add_child(fork_btn)

	_inspect_preview = PanelContainer.new()
	_inspect_preview.visible = false
	_inspect_preview.add_theme_stylebox_override("panel", ThemeFactory.make_inset_panel_style(ThemeFactory.COL_TEAL))
	bridge_card.add_child(_inspect_preview)

	_inspect_code = TextEdit.new()
	_inspect_code.editable = false
	_inspect_code.custom_minimum_size = Vector2(0, 210)
	_inspect_code.add_theme_font_size_override("font_size", 11)
	_inspect_preview.add_child(_inspect_code)


func bind_state(cfg: LevelConfig, pol: PolicyConfig) -> void:
	_config = cfg
	_policy = pol.duplicate_policy()
	_policy.ensure_zones_for_level(cfg)
	_sync_ui()


func get_policy() -> PolicyConfig:
	return _policy.duplicate_policy()


func _sync_ui() -> void:
	_updating_ui = true
	for s in _strat_buttons.keys():
		(_strat_buttons[s] as Button).button_pressed = (_policy.strategy == s)
	for m in _idle_buttons.keys():
		(_idle_buttons[m] as Button).button_pressed = (_policy.idle_parking == m)
	_full_bypass_chk.button_pressed = _policy.full_car_bypass
	_vip_chk.button_pressed = _policy.vip_priority
	_starve_chk.button_pressed = _policy.anti_starvation_enabled
	_starve_slider.editable = _policy.anti_starvation_enabled
	_starve_slider.value = _policy.anti_starvation_sec
	_starve_val_lbl.text = "%ds" % int(_policy.anti_starvation_sec)
	_tod_chk.button_pressed = _policy.tod_enabled
	_tod_container.visible = _policy.tod_enabled
	for bi in range(3):
		var blk: Dictionary = _policy.tod_blocks[bi]
		var si := PolicyConfig.STRATEGIES.find(str(blk.get("strategy", "LOOK")))
		var ii := PolicyConfig.IDLE_MODES.find(str(blk.get("idle_parking", "LOBBY")))
		_tod_strat_opts[bi].select(maxi(0, si))
		_tod_idle_opts[bi].select(maxi(0, ii))
	_rebuild_zone_rows()
	if _inspect_preview.visible:
		_refresh_inspect_preview()
	_updating_ui = false


func _rebuild_zone_rows() -> void:
	for c in _zones_box.get_children():
		c.queue_free()
	if _config == null:
		return
	for i in range(_config.cars):
		var z: Dictionary = _policy.car_zones[i]
		var is_exp := _config.sky_lobby_floor > 0 and i < _config.express_car_count
		var row := HBoxContainer.new()
		_zones_box.add_child(row)

		var lbl := Label.new()
		lbl.text = "CAR %s" % char(65 + i)
		lbl.custom_minimum_size = Vector2(54, 0)
		lbl.add_theme_color_override("font_color", ShaftCanvas.CAR_COLORS[i % ShaftCanvas.CAR_COLORS.size()])
		row.add_child(lbl)

		if is_exp:
			var exp_lbl := Label.new()
			exp_lbl.text = "LOCKED EXPRESS SHUTTLE: Floor 1 ⇄ Floor %d (Sky Lobby)" % _config.sky_lobby_floor
			exp_lbl.add_theme_color_override("font_color", ThemeFactory.COL_AMBER)
			row.add_child(exp_lbl)
			continue

		var min_lbl := Label.new()
		min_lbl.text = "Min F:"
		row.add_child(min_lbl)

		var min_spin := SpinBox.new()
		min_spin.min_value = _config.sky_lobby_floor if _config.sky_lobby_floor > 0 else 1
		min_spin.max_value = _config.floors
		min_spin.value = int(z.get("min_floor", 1))
		min_spin.value_changed.connect(_on_zone_spin_changed.bind(i, "min_floor"))
		row.add_child(min_spin)

		var max_lbl := Label.new()
		max_lbl.text = "Max F:"
		row.add_child(max_lbl)

		var max_spin := SpinBox.new()
		max_spin.min_value = _config.sky_lobby_floor if _config.sky_lobby_floor > 0 else 1
		max_spin.max_value = _config.floors
		max_spin.value = int(z.get("max_floor", _config.floors))
		max_spin.value_changed.connect(_on_zone_spin_changed.bind(i, "max_floor"))
		row.add_child(max_spin)


func _on_zone_spin_changed(val: float, car_idx: int, field: String) -> void:
	if _updating_ui or car_idx >= _policy.car_zones.size():
		return
	_policy.car_zones[car_idx][field] = int(val)
	var lo := int(_policy.car_zones[car_idx]["min_floor"])
	var hi := int(_policy.car_zones[car_idx]["max_floor"])
	if lo > hi:
		if field == "min_floor":
			_policy.car_zones[car_idx]["max_floor"] = lo
		else:
			_policy.car_zones[car_idx]["min_floor"] = hi
	_emit_changed()


func _on_strategy_selected(s: String) -> void:
	if _updating_ui:
		return
	_policy.strategy = s
	_sync_ui()
	_emit_changed()


func _on_idle_selected(m: String) -> void:
	if _updating_ui:
		return
	_policy.idle_parking = m
	_sync_ui()
	_emit_changed()


func _on_tod_changed(_idx: int, block_idx: int) -> void:
	if _updating_ui:
		return
	_policy.tod_blocks[block_idx]["strategy"] = PolicyConfig.STRATEGIES[_tod_strat_opts[block_idx].selected]
	_policy.tod_blocks[block_idx]["idle_parking"] = PolicyConfig.IDLE_MODES[_tod_idle_opts[block_idx].selected]
	_emit_changed()


func _refresh_inspect_preview() -> void:
	if _config != null:
		_inspect_code.text = _policy.generate_mode2_code(_config)


func _emit_changed() -> void:
	if _inspect_preview.visible:
		_refresh_inspect_preview()
	if has_node("/root/GlobalEventBus"):
		get_node("/root/GlobalEventBus").sfx_requested.emit(&"switch")
	policy_changed.emit(_policy.duplicate_policy())


func _make_section(parent: VBoxContainer, title: String) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", ThemeFactory.make_inset_panel_style(ThemeFactory.COL_BORDER))
	parent.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	panel.add_child(vb)
	var lbl := Label.new()
	lbl.text = title
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", ThemeFactory.COL_AMBER)
	vb.add_child(lbl)
	return vb
