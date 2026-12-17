class_name ShaftCanvas
extends Control

## Live architectural cross-section of the elevator bank.
## Clearly renders:
## - People WAITING (color-coded by patience: green -> amber -> flashing red)
## - People PRESSING hall call buttons (raised arm + pulse ripple + glowing UP/DOWN lanterns)
## - People INSIDE the elevator cabin (silhouettes + destination floor tags + live weight bar)
## - People EXITING the elevator (walking out to the right with green delivery checkmark)
## - Cables, counterweights, sliding doors, zone brackets, Code Blue / Maintenance / Brownout states.

const CAR_COLORS: Array[Color] = [
	Color("#f0a830"), Color("#4ecdc4"), Color("#68d391"), Color("#f687b3"),
	Color("#63b3ed"), Color("#fc8181"), Color("#d6bcfa"), Color("#fbd38d"),
	Color("#81e6d9"), Color("#feb2b2"),
]

var engine: SimulationEngine = null
var _hover_pos: Vector2 = Vector2(-1, -1)
var _pulse_time: float = 0.0
var _font: Font = null

# Cached layout metrics for hover hit-testing
var _floor_h: float = 28.0
var _shaft_left: float = 150.0
var _shaft_w: float = 54.0
var _shaft_gap: float = 8.0
var _top_pad: float = 42.0
var _bottom_pad: float = 40.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	clip_contents = true
	_font = ThemeDB.fallback_font


func set_engine(sim_engine: SimulationEngine) -> void:
	engine = sim_engine
	queue_redraw()


func _process(delta: float) -> void:
	_pulse_time += delta
	if engine != null:
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_hover_pos = event.position
		queue_redraw()


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	draw_rect(rect, ThemeFactory.COL_BG_INSET)
	draw_rect(rect, ThemeFactory.COL_BORDER, false, 1.0)

	if engine == null or engine.config == null:
		draw_string(_font, Vector2(20, 40), "NO ACTIVE BUILDING CONTRACT", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, ThemeFactory.COL_TEXT_DIM)
		return

	var cfg := engine.config
	var floors := cfg.floors
	var car_count := cfg.cars

	# Compute responsive layout
	_top_pad = 44.0
	_bottom_pad = 42.0
	var avail_h := maxf(120.0, size.y - _top_pad - _bottom_pad)
	_floor_h = avail_h / float(floors)

	var left_queue_w := clampf(size.x * 0.30, 96.0, 165.0)
	var right_exit_w := clampf(size.x * 0.14, 52.0, 90.0)
	_shaft_left = left_queue_w
	var shafts_total_w := maxf(80.0, size.x - left_queue_w - right_exit_w - 10.0)
	_shaft_gap = 6.0 if car_count <= 6 else 3.0
	_shaft_w = clampf((shafts_total_w - _shaft_gap * float(car_count - 1)) / float(car_count), 20.0, 68.0)

	# Re-center shaft bank slightly if narrow
	var actual_bank_w := _shaft_w * float(car_count) + _shaft_gap * float(car_count - 1)
	var exit_x := _shaft_left + actual_bank_w + 8.0

	# Header bar
	_draw_header_strip(cfg, actual_bank_w)

	# 1. Floor slabs, labels, special floor bands, and hall call panels
	for fl in range(1, floors + 1):
		var y_bot := _floor_to_bottom_y(fl, floors)
		var y_top := y_bot - _floor_h

		# Alternating subtle floor shading
		if fl % 2 == 0:
			draw_rect(Rect2(2.0, y_top, size.x - 4.0, _floor_h), Color(1, 1, 1, 0.02))

		# Special floor tinting
		if fl == 1:
			draw_rect(Rect2(2.0, y_top, size.x - 4.0, _floor_h), Color(0.31, 0.80, 0.77, 0.07))
		elif cfg.sky_lobby_floor > 0 and fl == cfg.sky_lobby_floor:
			draw_rect(Rect2(2.0, y_top, size.x - 4.0, _floor_h), Color(0.94, 0.66, 0.19, 0.12))
		elif cfg.vip_floor > 0 and fl == cfg.vip_floor:
			draw_rect(Rect2(2.0, y_top, size.x - 4.0, _floor_h), Color(0.94, 0.75, 0.19, 0.14))

		# Floor slab line
		draw_line(Vector2(4.0, y_bot), Vector2(size.x - 4.0, y_bot), Color("#2c3440"), 1.0)

		# Floor label (thin out slightly on 40-60F towers so text never collides)
		var show_label := _floor_h >= 12.0 or fl == 1 or fl == floors or fl == cfg.sky_lobby_floor or fl == cfg.vip_floor or (fl % 5 == 0)
		if show_label:
			var fl_str := "F%02d" % fl
			var fl_col := ThemeFactory.COL_TEXT_DIM
			if fl == 1:
				fl_str = "F01 LBY"
				fl_col = ThemeFactory.COL_TEAL
			elif cfg.sky_lobby_floor > 0 and fl == cfg.sky_lobby_floor:
				fl_str = "F%02d SKY" % fl
				fl_col = ThemeFactory.COL_AMBER
			elif cfg.vip_floor > 0 and fl == cfg.vip_floor:
				fl_str = "F%02d VIP" % fl
				fl_col = ThemeFactory.COL_AMBER
			var font_sz := clampi(int(_floor_h * 0.55), 8, 11)
			draw_string(_font, Vector2(6.0, y_bot - maxf(2.0, (_floor_h - float(font_sz)) * 0.35)), fl_str, HORIZONTAL_ALIGNMENT_LEFT, -1, font_sz, fl_col)

		# Hall Call Panel lanterns right beside Shaft A
		var hc: Dictionary = engine.hall_calls.get(fl, {"up": false, "down": false})
		var btn_x := _shaft_left - 13.0
		var mid_y := (y_top + y_bot) * 0.5
		var r := clampf(_floor_h * 0.17, 2.0, 4.5)
		if fl < floors:
			var up_col := ThemeFactory.COL_TEAL if hc["up"] else Color("#2f3844")
			_draw_triangle(Vector2(btn_x, mid_y - r * 1.1), r, true, up_col)
			if hc["up"]:
				draw_circle(Vector2(btn_x, mid_y - r * 1.1), r * 1.5, Color(0.31, 0.80, 0.77, 0.25))
		if fl > 1:
			var dn_col := ThemeFactory.COL_AMBER if hc["down"] else Color("#2f3844")
			_draw_triangle(Vector2(btn_x, mid_y + r * 1.1), r, false, dn_col)
			if hc["down"]:
				draw_circle(Vector2(btn_x, mid_y + r * 1.1), r * 1.5, Color(0.94, 0.66, 0.19, 0.25))

	# 2. Shaft columns, zone brackets, counterweights, cables, and cars
	var shaft_top_y := _top_pad
	var shaft_bot_y := _top_pad + avail_h
	for i in range(car_count):
		var c := engine.cars[i]
		var sx := _shaft_left + float(i) * (_shaft_w + _shaft_gap)
		var col := CAR_COLORS[i % CAR_COLORS.size()]

		# Shaft well background
		draw_rect(Rect2(sx, shaft_top_y, _shaft_w, avail_h), Color("#0d1014"))
		draw_rect(Rect2(sx, shaft_top_y, _shaft_w, avail_h), Color("#2a323e"), false, 1.0)

		# Guide rails
		draw_line(Vector2(sx + 3.0, shaft_top_y), Vector2(sx + 3.0, shaft_bot_y), Color("#1e252e"), 1.0)
		draw_line(Vector2(sx + _shaft_w - 3.0, shaft_top_y), Vector2(sx + _shaft_w - 3.0, shaft_bot_y), Color("#1e252e"), 1.0)

		# Zone bracket along left inner rail
		var z_top := _floor_to_bottom_y(c.max_floor, floors) - _floor_h
		var z_bot := _floor_to_bottom_y(c.min_floor, floors)
		draw_line(Vector2(sx + 1.5, z_top), Vector2(sx + 1.5, z_bot), Color(col.r, col.g, col.b, 0.55), 2.0)

		# Shaft header badge (Car ID + motor LED + zone)
		var hdr_rect := Rect2(sx, 22.0, _shaft_w, 19.0)
		var hdr_bg := Color("#232933")
		if c.is_code_blue:
			hdr_bg = Color("#6b1b1b") if int(_pulse_time * 6.0) % 2 == 0 else Color("#3b1515")
		elif c.is_offline:
			hdr_bg = Color("#2b2318")
		elif c.power_throttled:
			hdr_bg = Color("#4a3412")
		draw_rect(hdr_rect, hdr_bg)
		draw_rect(hdr_rect, col if not c.is_offline else ThemeFactory.COL_RED, false, 1.0)

		var badge_txt := c.label
		if _shaft_w >= 44.0:
			if not c.express_floors.is_empty():
				badge_txt = "%s EXP" % c.label
			elif c.is_code_blue:
				badge_txt = "%s CB!" % c.label
			elif c.is_offline:
				badge_txt = "%s OFF" % c.label
			else:
				badge_txt = "%s %d-%d" % [c.label, c.min_floor, c.max_floor]
		draw_string(_font, Vector2(sx + 3.0, 35.0), badge_txt, HORIZONTAL_ALIGNMENT_LEFT, int(_shaft_w - 6.0), 9, col if not c.is_offline else ThemeFactory.COL_RED)

		# Motor LED dot on top right of header
		var led_col := Color("#3a4350")
		if c.is_offline:
			led_col = ThemeFactory.COL_RED
		elif c.power_throttled:
			led_col = ThemeFactory.COL_AMBER
		elif c.is_accelerating:
			led_col = ThemeFactory.COL_GREEN
		draw_circle(Vector2(sx + _shaft_w - 5.0, 27.0), 2.5, led_col)

		# Offline shaft hatching
		if c.is_offline:
			draw_rect(Rect2(sx + 1.0, shaft_top_y, _shaft_w - 2.0, avail_h), Color(0.85, 0.25, 0.25, 0.08))
			draw_line(Vector2(sx + 2.0, shaft_top_y), Vector2(sx + _shaft_w - 2.0, shaft_bot_y), Color(0.85, 0.25, 0.25, 0.25), 1.0)

		# Queued stop markers inside shaft
		for qf in c.stop_queue:
			var qy := _floor_to_bottom_y(qf, floors) - _floor_h * 0.5
			draw_rect(Rect2(sx + _shaft_w - 6.0, qy - 2.0, 4.0, 4.0), Color(col.r, col.g, col.b, 0.7))
		if c.target_floor > 0:
			var ty := _floor_to_bottom_y(c.target_floor, floors) - _floor_h * 0.5
			draw_circle(Vector2(sx + _shaft_w - 4.0, ty), 3.0, col)

		# Car exact vertical position
		var exact_fl := c.get_exact_floor()
		var car_h := clampf(_floor_h - 2.0, 8.0, 42.0)
		var car_bot_y := _exact_floor_to_bottom_y(exact_fl, floors)
		var car_top_y := car_bot_y - car_h
		var car_rect := Rect2(sx + 3.0, car_top_y, _shaft_w - 6.0, car_h)

		# Counterweight (moves opposite to car)
		var norm_pos := (exact_fl - 1.0) / maxf(1.0, float(floors - 1))
		var cw_y := lerpf(shaft_top_y + 4.0, shaft_bot_y - 12.0, norm_pos)
		draw_rect(Rect2(sx + _shaft_w - 6.0, cw_y, 3.0, 10.0), Color("#465261"))

		# Suspension cable from top sheave to car roof
		draw_line(Vector2(sx + _shaft_w * 0.5, shaft_top_y), Vector2(sx + _shaft_w * 0.5, car_top_y), Color("#4b5868"), 1.0)

		# Elevator car body
		var car_bg := Color("#232d38") if c.door_state == ElevatorCar.DoorState.CLOSED else Color("#2f3c42")
		if c.is_code_blue:
			car_bg = Color("#5a1d1d")
		elif c.is_offline:
			car_bg = Color("#241c1c")
		draw_rect(car_rect, car_bg)
		draw_rect(car_rect, col, false, 1.5)

		# Warm interior glow when doors open
		if c.door_progress > 0.05:
			var open_w := (car_rect.size.x - 2.0) * c.door_progress
			var open_x := car_rect.position.x + (car_rect.size.x - open_w) * 0.5
			draw_rect(Rect2(open_x, car_rect.position.y + 1.0, open_w, car_rect.size.y - 4.0), Color(0.95, 0.85, 0.55, 0.22 * c.door_progress))

		# Draw passengers INSIDE the elevator cabin!
		var rider_count := c.passengers.size()
		if rider_count > 0:
			var max_draw := mini(rider_count, maxi(1, int((car_rect.size.x - 4.0) / 6.0)))
			var spacing := (car_rect.size.x - 6.0) / float(maxi(1, max_draw))
			var fig_h := clampf(car_rect.size.y * 0.55, 5.0, 14.0)
			for r_idx in range(max_draw):
				var rp: PassengerState = c.passengers[r_idx]
				var px := car_rect.position.x + 4.0 + (float(r_idx) + 0.5) * spacing
				var py := car_rect.position.y + car_rect.size.y - 4.0
				_draw_person_silhouette(Vector2(px, py), fig_h, rp.color_tint, rp.is_vip, rp.is_cargo, false)
			# Destination tag summary on cabin when tall enough
			if car_rect.size.y >= 18.0 and _shaft_w >= 34.0:
				var first_rider: PassengerState = c.passengers[0]
				var first_dest: int = first_rider.dest_floor
				var dest_txt := "%d→%d" % [rider_count, first_dest] if rider_count > 1 else "→%d" % first_dest
				draw_string(_font, Vector2(car_rect.position.x + 2.0, car_rect.position.y + 9.0), dest_txt, HORIZONTAL_ALIGNMENT_LEFT, int(car_rect.size.x - 4.0), 8, Color("#fff3d1"))

		# Sliding doors overlay (bi-parting panels from edges)
		var door_panel_w := (car_rect.size.x * 0.5) * (1.0 - c.door_progress)
		if door_panel_w > 1.0:
			var door_col := Color(0.32, 0.39, 0.47, 0.55)
			draw_rect(Rect2(car_rect.position.x + 1.0, car_rect.position.y + 1.0, door_panel_w - 1.0, car_rect.size.y - 4.0), door_col)
			draw_rect(Rect2(car_rect.position.x + car_rect.size.x - door_panel_w, car_rect.position.y + 1.0, door_panel_w - 1.0, car_rect.size.y - 4.0), door_col)

		# Live Load Weight Bar along bottom of cabin
		var load_ratio := c.get_load_ratio()
		var load_col := ThemeFactory.COL_GREEN if load_ratio < 0.65 else (ThemeFactory.COL_AMBER if load_ratio < 0.92 else ThemeFactory.COL_RED)
		draw_rect(Rect2(car_rect.position.x + 1.0, car_rect.position.y + car_rect.size.y - 3.0, (car_rect.size.x - 2.0) * load_ratio, 2.5), load_col)

		# Direction arrow above cabin
		if c.direction != 0 and car_rect.size.y >= 12.0:
			var arr_str := "▲" if c.direction > 0 else "▼"
			draw_string(_font, Vector2(car_rect.position.x + car_rect.size.x - 9.0, car_rect.position.y + 9.0), arr_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, col)

	# 3. WAITING & PRESSING passengers on each floor (Left of shafts)
	var waiting_by_floor: Dictionary = {}
	for p in engine.active_passengers:
		if p.status == PassengerState.Status.WAITING or p.status == PassengerState.Status.PRESSING:
			if not waiting_by_floor.has(p.origin_floor):
				waiting_by_floor[p.origin_floor] = []
			waiting_by_floor[p.origin_floor].append(p)

	for fl in waiting_by_floor.keys():
		var list: Array = waiting_by_floor[fl]
		var y_bot := _floor_to_bottom_y(int(fl), floors)
		var fig_h := clampf(_floor_h * 0.66, 6.0, 18.0)
		var step_x := clampf(fig_h * 0.62, 6.0, 11.0)
		var start_x := _shaft_left - 24.0
		var max_visible := maxi(1, int((start_x - 44.0) / step_x))

		for idx in range(mini(list.size(), max_visible)):
			var p: PassengerState = list[idx]
			var px := start_x - float(idx) * step_x
			var pr := p.get_patience_ratio(engine.sim_time)
			var pcol := _patience_color(pr)
			var is_pressing := p.status == PassengerState.Status.PRESSING

			_draw_person_silhouette(Vector2(px, y_bot - 2.0), fig_h, pcol, p.is_vip, p.is_cargo, is_pressing)

			# Button-press ripple ring + micro indicator!
			if is_pressing:
				var ring_r := 3.0 + fmod(_pulse_time * 14.0, 7.0)
				draw_arc(Vector2(_shaft_left - 13.0, y_bot - fig_h * 0.65), ring_r, 0.0, TAU, 12, ThemeFactory.COL_AMBER, 1.2)

			# Patience bar under waiting passenger
			draw_rect(Rect2(px - 3.0, y_bot - 2.0, 6.0 * (1.0 - pr), 1.8), pcol)

			# DCS destination badge above first waiting person
			if idx == 0 and cfg.dcs_enabled and _floor_h >= 16.0:
				draw_string(_font, Vector2(px - 10.0, y_bot - fig_h - 1.0), "→%d" % p.dest_floor, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, ThemeFactory.COL_TEAL)

		if list.size() > max_visible:
			var overflow := list.size() - max_visible
			draw_string(_font, Vector2(40.0, y_bot - 3.0), "+%d" % overflow, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, ThemeFactory.COL_AMBER)

	# 4. EXITING passengers walking off onto their destination floor (Right of shafts)
	for ep in engine.exiting_passengers:
		var y_bot := _floor_to_bottom_y(ep.dest_floor, floors)
		var fig_h := clampf(_floor_h * 0.64, 6.0, 17.0)
		var t_prog := 1.0 - clampf(ep.exit_anim_timer / 2.4, 0.0, 1.0)
		var px := exit_x + t_prog * maxf(24.0, size.x - exit_x - 16.0)
		var alpha := clampf(1.0 - maxf(0.0, t_prog - 0.55) * 2.2, 0.0, 1.0)
		var col := Color(ThemeFactory.COL_GREEN.r, ThemeFactory.COL_GREEN.g, ThemeFactory.COL_GREEN.b, alpha)
		_draw_person_silhouette(Vector2(px, y_bot - 2.0), fig_h, col, ep.is_vip, ep.is_cargo, false)
		if _floor_h >= 13.0 and t_prog < 0.7:
			draw_string(_font, Vector2(px + 3.0, y_bot - fig_h), "✓", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, col)

	# 5. Legend & Hover Inspector Footer
	_draw_footer_strip(cfg, floors, car_count)


func _draw_header_strip(cfg: LevelConfig, bank_w: float) -> void:
	draw_rect(Rect2(1.0, 1.0, size.x - 2.0, 20.0), Color("#181d24"))
	draw_string(_font, Vector2(8.0, 15.0), "WAITING / HALL CALLS", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, ThemeFactory.COL_TEXT_DIM)
	draw_string(_font, Vector2(_shaft_left, 15.0), "SHAFTS (%dF / %dC)" % [cfg.floors, cfg.cars], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, ThemeFactory.COL_AMBER)
	var exit_lbl_x := _shaft_left + bank_w + 8.0
	if exit_lbl_x < size.x - 36.0:
		draw_string(_font, Vector2(exit_lbl_x, 15.0), "EXIT", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, ThemeFactory.COL_GREEN)
	if cfg.power_cap_motors > 0:
		var ptxt := "PWR %d/%d" % [engine.active_accelerating_motors, cfg.power_cap_motors]
		var pcol := ThemeFactory.COL_RED if engine.active_accelerating_motors >= cfg.power_cap_motors else ThemeFactory.COL_TEAL
		draw_string(_font, Vector2(size.x - 68.0, 15.0), ptxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, pcol)


func _draw_footer_strip(cfg: LevelConfig, floors: int, car_count: int) -> void:
	var fy := size.y - _bottom_pad + 4.0
	draw_rect(Rect2(1.0, fy, size.x - 2.0, _bottom_pad - 5.0), Color("#181d24"))
	draw_line(Vector2(1.0, fy), Vector2(size.x - 1.0, fy), ThemeFactory.COL_BORDER, 1.0)

	var inspect_text := _get_hover_telemetry(floors, car_count)
	if inspect_text.is_empty():
		inspect_text = "WAIT: [GRN] Calm [AMB] Impatient [RED] Critical | [▲▼] Call [✓] Exit | Hover to inspect"
		draw_string(_font, Vector2(8.0, fy + 16.0), inspect_text, HORIZONTAL_ALIGNMENT_LEFT, int(size.x - 16.0), 10, ThemeFactory.COL_TEXT_DIM)
		var sub := "ACTIVE: %d waiting/riding  |  DCS: %s  |  MOTORS: %d" % [
			engine.active_passengers.size(),
			"ON" if cfg.dcs_enabled else "OFF",
			engine.active_accelerating_motors
		]
		draw_string(_font, Vector2(8.0, fy + 30.0), sub, HORIZONTAL_ALIGNMENT_LEFT, int(size.x - 16.0), 10, ThemeFactory.COL_TEAL)
	else:
		draw_string(_font, Vector2(8.0, fy + 18.0), inspect_text, HORIZONTAL_ALIGNMENT_LEFT, int(size.x - 16.0), 11, ThemeFactory.COL_AMBER)
		draw_string(_font, Vector2(8.0, fy + 32.0), "LIVE TELEMETRY INSPECTOR", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, ThemeFactory.COL_TEXT_DIM)


func _get_hover_telemetry(floors: int, car_count: int) -> String:
	if _hover_pos.x < 0.0 or _hover_pos.y < _top_pad or _hover_pos.y > size.y - _bottom_pad:
		return ""
	# Check if hovering over a shaft/car
	for i in range(car_count):
		var sx := _shaft_left + float(i) * (_shaft_w + _shaft_gap)
		if _hover_pos.x >= sx and _hover_pos.x <= sx + _shaft_w:
			var c := engine.cars[i]
			var status_s := "OFFLINE" if c.is_offline else ("CODE BLUE" if c.is_code_blue else ("THROTTLED" if c.power_throttled else ("IDLE" if c.is_idle() else ("UP" if c.direction > 0 else "DOWN"))))
			return "CAR %s [%s] | Fl %.1f | Vel %.1f m/s | Load %d/%d kg (%d pax) | Q:%s | Zone F%d-F%d" % [
				c.label, status_s, c.get_exact_floor(), c.velocity_mps,
				int(c.load_kg), int(c.max_load_kg), c.passengers.size(),
				str(c.stop_queue), c.min_floor, c.max_floor
			]
	# Otherwise floor inspection
	var fl_from_top := int((_hover_pos.y - _top_pad) / maxf(1.0, _floor_h))
	var fl := clampi(floors - fl_from_top, 1, floors)
	var wait_cnt := 0
	var max_w := 0.0
	for p in engine.active_passengers:
		if p.origin_floor == fl and (p.status == PassengerState.Status.WAITING or p.status == PassengerState.Status.PRESSING):
			wait_cnt += 1
			max_w = maxf(max_w, p.get_wait_time(engine.sim_time))
	var fs: Dictionary = engine.floor_stats.get(fl, {"served": 0, "abandoned": 0, "wait_max": 0.0})
	return "FLOOR %02d | Waiting: %d (longest %.1fs) | Total Served: %d | Peak Wait: %.1fs | Abandoned: %d" % [
		fl, wait_cnt, max_w, int(fs["served"]), float(fs["wait_max"]), int(fs["abandoned"])
	]


func _floor_to_bottom_y(fl: int, total_floors: int) -> float:
	return _top_pad + float(total_floors - fl + 1) * _floor_h


func _exact_floor_to_bottom_y(exact_fl: float, total_floors: int) -> float:
	return _top_pad + (float(total_floors) - exact_fl + 1.0) * _floor_h


func _patience_color(ratio: float) -> Color:
	if ratio < 0.45:
		return ThemeFactory.COL_GREEN
	if ratio < 0.75:
		return ThemeFactory.COL_AMBER
	# Flashing red when critical!
	return ThemeFactory.COL_RED if int(_pulse_time * 7.0) % 2 == 0 else Color("#ff9f9f")


func _draw_person_silhouette(feet_pos: Vector2, h: float, col: Color, is_vip: bool, is_cargo: bool, raising_arm: bool) -> void:
	var head_r := maxf(1.4, h * 0.17)
	var body_h := h * 0.48
	var leg_h := h * 0.30
	var head_pos := Vector2(feet_pos.x, feet_pos.y - leg_h - body_h - head_r)

	# Head
	draw_circle(head_pos, head_r, col)
	if is_vip:
		draw_circle(head_pos + Vector2(0, -head_r - 1.5), 1.6, Color("#ffd700"))
	# Torso
	draw_rect(Rect2(feet_pos.x - head_r * 0.85, feet_pos.y - leg_h - body_h, head_r * 1.7, body_h), col)
	# Legs
	draw_line(Vector2(feet_pos.x - head_r * 0.4, feet_pos.y - leg_h), Vector2(feet_pos.x - head_r * 0.5, feet_pos.y), col, 1.2)
	draw_line(Vector2(feet_pos.x + head_r * 0.4, feet_pos.y - leg_h), Vector2(feet_pos.x + head_r * 0.5, feet_pos.y), col, 1.2)
	# Raised arm pressing hall button!
	if raising_arm:
		var shoulder := Vector2(feet_pos.x + head_r * 0.7, feet_pos.y - leg_h - body_h * 0.75)
		draw_line(shoulder, shoulder + Vector2(head_r * 2.4, -head_r * 0.8), ThemeFactory.COL_AMBER, 1.5)
	# Cargo box for freight levels
	if is_cargo:
		draw_rect(Rect2(feet_pos.x - head_r * 1.6, feet_pos.y - leg_h - body_h * 0.65, head_r * 1.3, head_r * 1.3), ThemeFactory.COL_AMBER)


func _draw_triangle(center: Vector2, radius: float, point_up: bool, col: Color) -> void:
	var pts: PackedVector2Array
	if point_up:
		pts = PackedVector2Array([
			center + Vector2(0.0, -radius),
			center + Vector2(-radius, radius),
			center + Vector2(radius, radius),
		])
	else:
		pts = PackedVector2Array([
			center + Vector2(0.0, radius),
			center + Vector2(-radius, -radius),
			center + Vector2(radius, -radius),
		])
	draw_colored_polygon(pts, col)
