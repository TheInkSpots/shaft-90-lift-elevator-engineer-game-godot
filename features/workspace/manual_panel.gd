class_name ManualPanel
extends VBoxContainer

## Tab 4: Contract Specification Memo (SHENZHEN I/O paper sheet) + Searchable Technical Manual.

var _memo_from_lbl: Label
var _memo_subj_lbl: Label
var _memo_body_lbl: Label
var _sla_lbl: Label
var _search_edit: LineEdit
var _manual_rt: RichTextLabel

const MANUAL_SECTIONS: Array[Dictionary] = [
	{
		"title": "1. KINEMATICS & TRAVEL PHYSICS",
		"body": "Each floor spans 3.6m. Cars accelerate at 1.2–1.8 m/s² up to rated max speed, then brake smoothly using d = v² / (2a). Short 1-floor hops spend most of their time accelerating and opening/closing doors, creating disproportionate time and kWh overhead."
	},
	{
		"title": "2. DOOR MECHANICS & IR SENSOR RE-TRIGGER",
		"body": "Doors require 1.4s to open/close plus dwell time (2.2s base + 0.65s per passenger). In Mode 2 (Engineer), latecomers arriving while doors are closing trigger the infrared light-curtain sensor, re-opening the doors and extending dwell."
	},
	{
		"title": "3. COUNTERWEIGHT ENERGY MODEL (kWh)",
		"body": "Every traction shaft uses a counterweight balanced to Cabin + 50% Rated Load. Moving a half-full car consumes the LEAST energy! Moving an empty car (deadheading) or a 100% full car creates maximum counterweight imbalance and motor draw."
	},
	{
		"title": "4. SCHEDULING ALGORITHMS (PEDAGOGICAL GUIDE)",
		"body": "• FCFS: First-Come, First-Served. Fair per arrival but causes wild shaft ping-ponging.\n• NEAREST: Lowest immediate distance; risks starving quiet top/bottom floors.\n• SCAN: Classic Elevator Algorithm—sweeps full shaft up, then down.\n• LOOK: Improved SCAN—reverses immediately when no calls remain ahead.\n• ZONING: Restricting cars to Low/High bands prevents elevator bunching.\n• ANTI-STARVATION: Overrides normal sorting when a floor's wait exceeds threshold."
	},
	{
		"title": "5. MODE 2 CONTROLLER API REFERENCE",
		"body": "Hooks:\n• export function onHallCall(call, building)\n• export function onCarIdle(car, building)\n• export function onTick(building)  [optional, every 0.5s]\n\n`call` fields: floor, direction (1/-1), timestamp, waitSec, targetFloor (-1 unless DCS), isVip, weightKg\n`car` fields: id, label, floor, exactFloor, direction, velocity, loadKg, maxLoadKg, loadRatio, queueSize, stops, targetFloor, minFloor, maxFloor, isIdle, isAvailable, isOffline, isCodeBlue, passengerCount, destinations, energyKwh\n`car` methods: queueStop(fl), prioritizeStop(fl), moveTo(fl), clearQueue(), canServe(fl)\n`building` fields: simSec, clockSec, progress (0..1), floors, cars[], calls[], dcsEnabled, powerCap, activeMotors, vipFloor, skyLobbyFloor\n\nWatchdog Sandbox: Each hook call has a strict 3,500-op CPU budget. Infinite loops halt cleanly with a Watchdog Fault."
	},
]


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 8)

	# Diegetic SHENZHEN I/O Paper Memo Sheet
	var memo_panel := PanelContainer.new()
	memo_panel.add_theme_stylebox_override("panel", ThemeFactory.make_paper_memo_style())
	add_child(memo_panel)

	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 4)
	memo_panel.add_child(mv)

	_memo_subj_lbl = Label.new()
	_memo_subj_lbl.add_theme_font_size_override("font_size", 14)
	_memo_subj_lbl.add_theme_color_override("font_color", ThemeFactory.COL_PAPER_INK)
	mv.add_child(_memo_subj_lbl)

	_memo_from_lbl = Label.new()
	_memo_from_lbl.add_theme_font_size_override("font_size", 11)
	_memo_from_lbl.add_theme_color_override("font_color", Color("#4c545e"))
	mv.add_child(_memo_from_lbl)

	_memo_body_lbl = Label.new()
	_memo_body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_memo_body_lbl.add_theme_font_size_override("font_size", 12)
	_memo_body_lbl.add_theme_color_override("font_color", ThemeFactory.COL_PAPER_INK)
	mv.add_child(_memo_body_lbl)

	_sla_lbl = Label.new()
	_sla_lbl.add_theme_font_size_override("font_size", 11)
	_sla_lbl.add_theme_color_override("font_color", Color("#7d3b0b"))
	mv.add_child(_sla_lbl)

	# Searchable Technical Manual
	var srow := HBoxContainer.new()
	add_child(srow)
	var slbl := Label.new()
	slbl.text = "TECHNICAL MANUAL SEARCH:"
	slbl.add_theme_color_override("font_color", ThemeFactory.COL_AMBER)
	srow.add_child(slbl)

	_search_edit = LineEdit.new()
	_search_edit.placeholder_text = "Filter (e.g., energy, DCS, onHallCall, watchdog, SCAN)..."
	_search_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search_edit.text_changed.connect(_refresh_manual)
	srow.add_child(_search_edit)

	var manual_panel := PanelContainer.new()
	manual_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	manual_panel.add_theme_stylebox_override("panel", ThemeFactory.make_inset_panel_style(ThemeFactory.COL_BORDER))
	add_child(manual_panel)

	_manual_rt = RichTextLabel.new()
	_manual_rt.bbcode_enabled = true
	_manual_rt.selection_enabled = true
	_manual_rt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_manual_rt.size_flags_vertical = Control.SIZE_EXPAND_FILL
	manual_panel.add_child(_manual_rt)

	_refresh_manual("")


func bind_contract(cfg: LevelConfig) -> void:
	_memo_subj_lbl.text = cfg.memo_subject
	_memo_from_lbl.text = "FROM: %s  |  SITE: %s (%d Floors, %d Shafts)  |  CONCEPT: %s" % [
		cfg.memo_from, cfg.building_type, cfg.floors, cfg.cars, cfg.core_problem
	]
	_memo_body_lbl.text = cfg.memo_body
	var vip_txt := " | VIP < %ds" % int(cfg.sla_vip_max_wait_sec) if cfg.sla_vip_max_wait_sec > 0.0 else ""
	var dcs_txt := " | DCS: ON" if cfg.dcs_enabled else ""
	var pwr_txt := " | MOTOR CAP: %d" % cfg.power_cap_motors if cfg.power_cap_motors > 0 else ""
	_sla_lbl.text = "CONTRACT SLA: Max Wait <= %ds | Avg Wait <= %ds | Abandoned <= %d%s%s%s" % [
		int(cfg.sla_max_wait_sec), int(cfg.sla_avg_wait_sec), cfg.sla_max_abandoned, vip_txt, dcs_txt, pwr_txt
	]


func _refresh_manual(query: String) -> void:
	var q := query.strip_edges().to_lower()
	var parts: Array[String] = []
	for sec in MANUAL_SECTIONS:
		var t := str(sec["title"])
		var b := str(sec["body"])
		if q.is_empty() or t.to_lower().contains(q) or b.to_lower().contains(q):
			parts.append("[color=#f0a830][b]%s[/b][/color]\n%s" % [t, b])
	if parts.is_empty():
		_manual_rt.text = "[color=#8b97a6]No manual sections match '%s'.[/color]" % query
	else:
		_manual_rt.text = "\n\n".join(parts)
