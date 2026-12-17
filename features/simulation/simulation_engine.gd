class_name SimulationEngine
extends RefCounted

## Fixed-timestep, deterministic elevator bank simulation engine.
## Drives both Mode 1 (Dispatch Console Policy) and Mode 2 (ControllerVM sandbox),
## records Space-Time trajectories and Floor Wait-Time Heatmaps, and executes
## 4-pass verification + Pareto histogram evaluation.

enum PlayMode {
	LAYMAN = 0,
	ENGINEER = 1,
}

const FIXED_DT := 0.1
const SPACE_TIME_SAMPLE_INTERVAL := 1.0

var config: LevelConfig
var mode: int = PlayMode.LAYMAN
var policy: PolicyConfig = PolicyConfig.new()
var vm: ControllerVM = ControllerVM.new()
var code_source: String = ""

# Runtime simulation state
var seed_offset: int = 0
var sim_time: float = 0.0
var is_finished: bool = false
var cars: Array[ElevatorCar] = []
var all_passengers: Array[PassengerState] = []
var active_passengers: Array[PassengerState] = []
var exiting_passengers: Array[PassengerState] = []
var scheduled_spawns: Array[PassengerState] = []
var _next_spawn_idx: int = 0

# Hall call lanterns per floor: floor (1..N) -> {up: bool, down: bool, up_since: float, down_since: float}
var hall_calls: Dictionary = {}
var ghost_calls: Dictionary = {} # floor -> {dir: int, expires: float}

# KPI & Telemetry
var delivered_count: int = 0
var abandoned_count: int = 0
var total_wait_sec: float = 0.0
var max_wait_sec: float = 0.0
var max_vip_wait_sec: float = 0.0
var total_energy_kwh: float = 0.0
var active_accelerating_motors: int = 0
var sla_violations: Array[Dictionary] = []
var first_sla_violation_time: float = -1.0

# Analytics Buffers
# space_time_tracks[car_idx] = Array of Vector2(sim_time, exact_floor)
var space_time_tracks: Array = []
var space_time_call_dots: Array = [] # Array of {t, floor, dir}
var _next_sample_time: float = 0.0

# Per-floor wait stats: floor -> {wait_sum, wait_max, served, abandoned}
var floor_stats: Dictionary = {}

# One-frame event flags for UI audio cues
var frame_events: Dictionary = {
	"chime": false,
	"door": false,
	"alarm": false,
}


func setup(level_cfg: LevelConfig, play_mode: int, pol: PolicyConfig, code: String, p_seed_offset: int = 0) -> void:
	config = level_cfg
	mode = play_mode
	policy = pol.duplicate_policy() if pol != null else PolicyConfig.new()
	policy.ensure_zones_for_level(config)
	code_source = code
	seed_offset = p_seed_offset

	if mode == PlayMode.ENGINEER:
		if code_source.strip_edges().is_empty():
			code_source = policy.generate_mode2_code(config)
		vm.compile(code_source)

	reset()


func reset() -> void:
	sim_time = 0.0
	is_finished = false
	delivered_count = 0
	abandoned_count = 0
	total_wait_sec = 0.0
	max_wait_sec = 0.0
	max_vip_wait_sec = 0.0
	total_energy_kwh = 0.0
	active_accelerating_motors = 0
	sla_violations.clear()
	first_sla_violation_time = -1.0
	all_passengers.clear()
	active_passengers.clear()
	exiting_passengers.clear()
	scheduled_spawns.clear()
	_next_spawn_idx = 0
	hall_calls.clear()
	ghost_calls.clear()
	space_time_tracks.clear()
	space_time_call_dots.clear()
	floor_stats.clear()
	_next_sample_time = 0.0

	for fl in range(1, config.floors + 1):
		hall_calls[fl] = {"up": false, "down": false, "up_since": -1.0, "down_since": -1.0}
		floor_stats[fl] = {"wait_sum": 0.0, "wait_max": 0.0, "served": 0, "abandoned": 0}

	cars.clear()
	policy.ensure_zones_for_level(config)
	for i in range(config.cars):
		var c := ElevatorCar.new()
		c.id = i
		c.label = char(65 + i) # A, B, C...
		c.floor_height_m = config.floor_height_m
		c.max_speed_mps = config.car_max_speed_mps
		c.accel_mps2 = config.car_accel_mps2
		c.max_load_kg = config.car_max_load_kg
		c.door_open_sec = config.door_open_sec
		c.door_dwell_sec = config.door_dwell_sec
		c.boarding_sec_per_pax = config.boarding_sec_per_pax

		var z: Dictionary = policy.car_zones[i] if i < policy.car_zones.size() else {"min_floor": 1, "max_floor": config.floors}
		c.min_floor = clampi(int(z.get("min_floor", 1)), 1, config.floors)
		c.max_floor = clampi(int(z.get("max_floor", config.floors)), c.min_floor, config.floors)

		if config.sky_lobby_floor > 0 and i < config.express_car_count:
			c.express_floors = [1, config.sky_lobby_floor]
			c.lobby_floor = 1
			c.min_floor = 1
			c.max_floor = config.sky_lobby_floor
			c.max_speed_mps = config.car_max_speed_mps * 1.35
			c.position_m = 0.0
		elif config.sky_lobby_floor > 0:
			c.lobby_floor = config.sky_lobby_floor
			c.min_floor = maxi(c.min_floor, config.sky_lobby_floor)
			c.position_m = float(c.lobby_floor - 1) * c.floor_height_m
		else:
			c.lobby_floor = 1
			c.position_m = 0.0

		cars.append(c)
		space_time_tracks.append([Vector2(0.0, c.get_exact_floor())])

	_generate_deterministic_traffic()

	if mode == PlayMode.ENGINEER:
		vm.compile(code_source)


func apply_live_policy(pol: PolicyConfig) -> void:
	policy = pol.duplicate_policy()
	policy.ensure_zones_for_level(config)
	for i in range(cars.size()):
		if config.sky_lobby_floor > 0 and i < config.express_car_count:
			continue
		var z: Dictionary = policy.car_zones[i]
		cars[i].min_floor = clampi(int(z.get("min_floor", 1)), 1, config.floors)
		cars[i].max_floor = clampi(int(z.get("max_floor", config.floors)), cars[i].min_floor, config.floors)
		if config.sky_lobby_floor > 0:
			cars[i].min_floor = maxi(cars[i].min_floor, config.sky_lobby_floor)


func step_seconds(seconds: float) -> void:
	frame_events["chime"] = false
	frame_events["door"] = false
	frame_events["alarm"] = false
	var steps := maxi(1, int(round(seconds / FIXED_DT)))
	for _s in range(steps):
		if is_finished:
			break
		if mode == PlayMode.ENGINEER and (not vm.compile_error.is_empty() or vm.watchdog_fault):
			break
		_tick(FIXED_DT)


func _tick(dt: float) -> void:
	sim_time += dt
	if mode == PlayMode.ENGINEER:
		vm.reset_tick_budget()

	# 1. Special building events (Code Blue, Maintenance windows)
	_update_building_events()

	# 2. Spawn scheduled passengers whose spawn_time <= sim_time
	var new_calls_this_tick: Array[PassengerState] = []
	while _next_spawn_idx < scheduled_spawns.size() and scheduled_spawns[_next_spawn_idx].spawn_time <= sim_time:
		var pax := scheduled_spawns[_next_spawn_idx]
		_next_spawn_idx += 1
		active_passengers.append(pax)
		_register_hall_call(pax)
		new_calls_this_tick.append(pax)
		if space_time_call_dots.size() < 600:
			space_time_call_dots.append({"t": sim_time, "floor": pax.origin_floor, "dir": pax.direction})

	# 3. Update passenger timers (button press animation, patience / abandonment, exiting walk-off)
	_update_passengers(dt)

	# 4. Dispatch new hall calls
	for pax in new_calls_this_tick:
		_dispatch_hall_call(pax)

	# 5. Periodic anti-starvation & idle car hooks (every 0.5s)
	var half_sec_tick := int(floor(sim_time / 0.5)) != int(floor((sim_time - dt) / 0.5))
	if half_sec_tick:
		_run_periodic_dispatch()

	# 6. Step car physics with optional Brownout concurrent-motor power cap
	var accel_budget := config.power_cap_motors if config.power_cap_motors > 0 else 999
	var accel_used := 0
	total_energy_kwh = 0.0
	for c in cars:
		var can_accel := accel_used < accel_budget
		c.step_physics(dt, can_accel, mode == PlayMode.ENGINEER)
		if c.is_accelerating:
			accel_used += 1
		if c.just_arrived:
			frame_events["chime"] = true
		if c.just_opened_doors:
			frame_events["door"] = true
			_handle_car_boarding_and_alighting(c)
		elif c.door_state == ElevatorCar.DoorState.OPEN or c.door_state == ElevatorCar.DoorState.CLOSING:
			# Latecomer IR door re-trigger check while open/closing
			_handle_latecomers(c)
		total_energy_kwh += c.energy_kwh
	active_accelerating_motors = accel_used

	# 7. Refresh hall call lamps
	_refresh_hall_lamps()

	# 8. Record Space-Time trajectory samples
	if sim_time >= _next_sample_time:
		_next_sample_time += SPACE_TIME_SAMPLE_INTERVAL
		for i in range(cars.size()):
			space_time_tracks[i].append(Vector2(sim_time, cars[i].get_exact_floor()))

	# 9. Completion check: all scheduled spawns delivered/abandoned after duration_sec
	if sim_time >= config.duration_sec and _next_spawn_idx >= scheduled_spawns.size():
		if active_passengers.is_empty():
			is_finished = true
		elif sim_time >= config.duration_sec + 180.0:
			# Hard overtime cap so broken controllers still terminate deterministically
			is_finished = true


func _update_building_events() -> void:
	# Code Blue lockouts (Hospital 3-1)
	var code_blue_active := false
	var cb_target := -1
	for ev in config.code_blue_times:
		var st := float(ev.get("start", 0.0))
		var dur := float(ev.get("duration", 30.0))
		if sim_time >= st and sim_time < st + dur:
			code_blue_active = true
			cb_target = int(ev.get("target_floor", 10))
			break
	if cars.size() > 0:
		var cb_car := cars[cars.size() - 1]
		if code_blue_active and not cb_car.is_code_blue:
			cb_car.is_code_blue = true
			cb_car.code_blue_target = cb_target
			cb_car.door_state = ElevatorCar.DoorState.CLOSED
			cb_car.door_progress = 0.0
			frame_events["alarm"] = true
		elif not code_blue_active and cb_car.is_code_blue:
			cb_car.is_code_blue = false
			cb_car.code_blue_target = -1
			cb_car.door_state = ElevatorCar.DoorState.CLOSED

	# Maintenance outages (4-1): stop boarding new pax, drop off onboard riders, then lock offline
	for c in cars:
		c.is_offline = false
		c.is_draining = false
	for ev in config.maintenance_events:
		var ci := int(ev.get("car_index", 0))
		var st := float(ev.get("start", 0.0))
		var dur := float(ev.get("duration", 60.0))
		if ci >= 0 and ci < cars.size() and sim_time >= st and sim_time < st + dur:
			if cars[ci].passengers.is_empty():
				cars[ci].is_offline = true
				cars[ci].stop_queue.clear()
				cars[ci].target_floor = -1
			else:
				cars[ci].is_draining = true
				cars[ci].clear_queue()


func _register_hall_call(pax: PassengerState) -> void:
	var hc: Dictionary = hall_calls[pax.origin_floor]
	if pax.direction > 0:
		if not hc["up"]:
			hc["up"] = true
			hc["up_since"] = sim_time
	else:
		if not hc["down"]:
			hc["down"] = true
			hc["down_since"] = sim_time

	if pax.pressed_both_buttons:
		# Adversarial dual-press creates a phantom opposite call too
		if pax.direction > 0 and not hc["down"] and pax.origin_floor > 1:
			hc["down"] = true
			hc["down_since"] = sim_time
			ghost_calls["%d_-1" % pax.origin_floor] = {"floor": pax.origin_floor, "dir": -1, "expires": sim_time + 28.0}
		elif pax.direction < 0 and not hc["up"] and pax.origin_floor < config.floors:
			hc["up"] = true
			hc["up_since"] = sim_time
			ghost_calls["%d_1" % pax.origin_floor] = {"floor": pax.origin_floor, "dir": 1, "expires": sim_time + 28.0}


func _update_passengers(dt: float) -> void:
	# Update exiting walk-off visuals
	var keep_exiting: Array[PassengerState] = []
	for ep in exiting_passengers:
		ep.exit_anim_timer -= dt
		if ep.exit_anim_timer > 0.0:
			keep_exiting.append(ep)
	exiting_passengers = keep_exiting

	# Update waiting/pressing passengers
	var still_active: Array[PassengerState] = []
	var queue_counts: Dictionary = {}
	for pax in active_passengers:
		if pax.status == PassengerState.Status.PRESSING:
			pax.press_anim_timer -= dt
			if pax.press_anim_timer <= 0.0:
				pax.status = PassengerState.Status.WAITING

		if pax.status == PassengerState.Status.WAITING or pax.status == PassengerState.Status.PRESSING:
			var fl := pax.origin_floor
			var slot := int(queue_counts.get(fl, 0))
			pax.queue_slot = slot
			queue_counts[fl] = slot + 1

			var wait := pax.get_wait_time(sim_time)
			if wait > max_wait_sec:
				max_wait_sec = wait
			if pax.is_vip and wait > max_vip_wait_sec:
				max_vip_wait_sec = wait
			var fs: Dictionary = floor_stats[fl]
			if wait > float(fs["wait_max"]):
				fs["wait_max"] = wait

			# Check SLA violations
			if wait > config.sla_max_wait_sec and first_sla_violation_time < 0.0:
				_record_sla_violation("MAX WAIT EXCEEDED (%.0fs > %.0fs) on Floor %d" % [wait, config.sla_max_wait_sec, fl])
			if pax.is_vip and config.sla_vip_max_wait_sec > 0.0 and wait > config.sla_vip_max_wait_sec:
				if first_sla_violation_time < 0.0:
					_record_sla_violation("VIP WAIT EXCEEDED (%.0fs > %.0fs) on Floor %d" % [wait, config.sla_vip_max_wait_sec, fl])

			# Patience expiration -> ABANDONED
			if wait >= pax.patience_sec:
				pax.status = PassengerState.Status.ABANDONED
				abandoned_count += 1
				fs["abandoned"] = int(fs["abandoned"]) + 1
				if abandoned_count > config.sla_max_abandoned:
					_record_sla_violation("PASSENGER ABANDONED QUEUE on Floor %d (total: %d)" % [fl, abandoned_count])
				continue

		still_active.append(pax)
	active_passengers = still_active


func _record_sla_violation(reason: String) -> void:
	if first_sla_violation_time < 0.0:
		first_sla_violation_time = sim_time
	if sla_violations.size() < 20:
		sla_violations.append({"time": sim_time, "reason": reason})
	frame_events["alarm"] = true


func _handle_car_boarding_and_alighting(car: ElevatorCar) -> void:
	var fl := car.get_nearest_floor()

	# Clear any phantom ghost call at this floor
	ghost_calls.erase("%d_1" % fl)
	ghost_calls.erase("%d_-1" % fl)

	# 1. Alight passengers whose destination is this floor
	var remaining_riders: Array = []
	var alighted := 0
	for p in car.passengers:
		if p.dest_floor == fl:
			alighted += 1
			car.load_kg = maxf(0.0, car.load_kg - p.weight_kg)
			p.car_id = -1
			# Check if this is a Sky Lobby transfer passenger!
			if p.is_transfer and fl == config.sky_lobby_floor and p.final_dest_floor != fl:
				p.is_transfer = false
				p.origin_floor = fl
				p.current_floor = fl
				p.dest_floor = p.final_dest_floor
				p.direction = 1 if p.dest_floor > fl else -1
				p.status = PassengerState.Status.PRESSING
				p.press_anim_timer = 1.2
				p.spawn_time = sim_time
				p.board_time = -1.0
				_register_hall_call(p)
				_dispatch_hall_call(p)
			else:
				p.status = PassengerState.Status.EXITING
				p.deliver_time = sim_time
				p.exit_anim_timer = 2.4
				delivered_count += 1
				active_passengers.erase(p)
				exiting_passengers.append(p)
		else:
			remaining_riders.append(p)
	car.passengers = remaining_riders

	# 2. Board waiting passengers on this floor who can ride this car
	var boarded := _board_waiting_at_floor(car, fl)
	car.door_timer = maxf(car.door_dwell_sec, float(alighted + boarded) * car.boarding_sec_per_pax + 0.8)


func _handle_latecomers(car: ElevatorCar) -> void:
	var fl := car.get_nearest_floor()
	var boarded := _board_waiting_at_floor(car, fl)
	if boarded > 0 and mode == PlayMode.ENGINEER:
		car.trigger_ir_door_hold(float(boarded) * car.boarding_sec_per_pax + 0.6)


func _board_waiting_at_floor(car: ElevatorCar, fl: int) -> int:
	if not car.is_available():
		return 0
	var boarded := 0
	for p in active_passengers:
		if p.origin_floor != fl:
			continue
		if p.status != PassengerState.Status.WAITING and p.status != PassengerState.Status.PRESSING:
			continue
		if not car.can_serve_floor(p.dest_floor):
			continue
		if not car.has_capacity_for(p.weight_kg):
			continue
		# Board!
		p.status = PassengerState.Status.RIDING
		p.board_time = sim_time
		p.car_id = car.id
		car.passengers.append(p)
		car.load_kg += p.weight_kg

		var wait := p.get_wait_time(sim_time)
		total_wait_sec += wait
		if wait > max_wait_sec:
			max_wait_sec = wait
		if p.is_vip and wait > max_vip_wait_sec:
			max_vip_wait_sec = wait
		var fs: Dictionary = floor_stats[fl]
		fs["wait_sum"] = float(fs["wait_sum"]) + wait
		fs["served"] = int(fs["served"]) + 1
		if wait > float(fs["wait_max"]):
			fs["wait_max"] = wait

		var sort_m := "look" if policy.strategy in ["SCAN", "LOOK"] else "none"
		car.queue_stop(p.dest_floor, sort_m)
		boarded += 1
	return boarded


func _refresh_hall_lamps() -> void:
	var has_up: Dictionary = {}
	var has_down: Dictionary = {}
	for p in active_passengers:
		if p.status == PassengerState.Status.WAITING or p.status == PassengerState.Status.PRESSING:
			if p.direction > 0:
				has_up[p.origin_floor] = true
			else:
				has_down[p.origin_floor] = true

	# Expire ghost calls
	var expired_keys: Array[String] = []
	for k in ghost_calls.keys():
		var g: Dictionary = ghost_calls[k]
		if sim_time >= float(g["expires"]):
			expired_keys.append(k)
		else:
			if int(g["dir"]) > 0:
				has_up[int(g["floor"])] = true
			else:
				has_down[int(g["floor"])] = true
	for k in expired_keys:
		ghost_calls.erase(k)

	for fl in range(1, config.floors + 1):
		var hc: Dictionary = hall_calls[fl]
		if not has_up.has(fl):
			hc["up"] = false
			hc["up_since"] = -1.0
		if not has_down.has(fl):
			hc["down"] = false
			hc["down_since"] = -1.0


func _dispatch_hall_call(pax: PassengerState) -> void:
	if mode == PlayMode.ENGINEER:
		if vm.has_hook("onHallCall"):
			var call_obj := {
				"floor": pax.origin_floor,
				"direction": pax.direction,
				"timestamp": pax.spawn_time,
				"waitSec": pax.get_wait_time(sim_time),
				"targetFloor": pax.dest_floor if config.dcs_enabled else -1,
				"isVip": pax.is_vip,
				"weightKg": pax.weight_kg,
			}
			vm.call_hook("onHallCall", [call_obj, _build_vm_building_api()])
		return

	# Mode 1: Policy Dispatcher
	var prog := clampf(sim_time / maxf(1.0, config.duration_sec), 0.0, 1.0)
	var strat := policy.get_active_strategy(prog)
	var best_car := _select_car_for_policy(pax.origin_floor, pax.direction, pax.dest_floor, pax.weight_kg, strat)
	if best_car != null:
		pax.assigned_car = best_car.id
		var sort_mode := "look" if strat in ["SCAN", "LOOK"] else "none"
		if pax.is_vip and policy.vip_priority:
			best_car.prioritize_stop(pax.origin_floor)
		else:
			best_car.queue_stop(pax.origin_floor, sort_mode)


func _run_periodic_dispatch() -> void:
	if mode == PlayMode.ENGINEER:
		var building_api := _build_vm_building_api()
		if vm.has_hook("onTick"):
			vm.call_hook("onTick", [building_api])
		if vm.has_hook("onCarIdle"):
			for c in cars:
				if c.is_idle():
					vm.call_hook("onCarIdle", [_wrap_car_for_vm(c), building_api])
		# Also re-dispatch any stranded waiting call not in any car's queue
		for fl in range(1, config.floors + 1):
			var hc: Dictionary = hall_calls[fl]
			if (hc["up"] or hc["down"]) and not _any_car_heading_to(fl):
				var waiting_p := _find_oldest_waiting_at(fl)
				if waiting_p != null and vm.has_hook("onHallCall"):
					var call_obj := {
						"floor": fl,
						"direction": waiting_p.direction,
						"timestamp": waiting_p.spawn_time,
						"waitSec": waiting_p.get_wait_time(sim_time),
						"targetFloor": waiting_p.dest_floor if config.dcs_enabled else -1,
						"isVip": waiting_p.is_vip,
						"weightKg": waiting_p.weight_kg,
					}
					vm.call_hook("onHallCall", [call_obj, building_api])
		return

	# Mode 1 periodic checks:
	var prog := clampf(sim_time / maxf(1.0, config.duration_sec), 0.0, 1.0)
	var strat := policy.get_active_strategy(prog)
	var idle_mode := policy.get_active_idle_parking(prog)
	var sort_mode := "look" if strat in ["SCAN", "LOOK"] else "none"

	# 1. Anti-starvation override & capacity-aware orphaned hall call recovery
	for fl in range(1, config.floors + 1):
		var oldest := _find_oldest_waiting_at(fl)
		if oldest == null:
			continue
		var wait := oldest.get_wait_time(sim_time)
		var starved := policy.anti_starvation_enabled and wait >= policy.anti_starvation_sec
		var vip_urgent := oldest.is_vip and policy.vip_priority and wait >= 6.0
		var needs_more_cap := _floor_needs_additional_car(fl)
		if (starved or vip_urgent) and not _any_car_directly_targeting(fl):
			var c := _select_car_for_policy(fl, oldest.direction, oldest.dest_floor, oldest.weight_kg, "NEAREST", true)
			if c != null:
				c.prioritize_stop(fl)
		elif needs_more_cap:
			var c := _select_car_for_policy(fl, oldest.direction, oldest.dest_floor, oldest.weight_kg, strat, true)
			if c != null:
				c.queue_stop(fl, sort_mode)

	# 2. Idle car parking
	for c in cars:
		if not c.is_idle() or c.idle_sec < 2.0:
			continue
		match idle_mode:
			"LOBBY":
				if c.get_nearest_floor() != c.lobby_floor:
					c.move_to(c.lobby_floor)
			"SPREAD":
				var span := c.max_floor - c.min_floor
				var home := c.min_floor + int(round(float(c.id * span) / float(maxi(1, cars.size() - 1))))
				if not c.express_floors.is_empty():
					home = c.express_floors[c.id % c.express_floors.size()]
				if abs(c.get_nearest_floor() - home) >= 2:
					c.move_to(home)
			"STAY":
				pass


func _select_car_for_policy(floor_num: int, dir: int, dest_floor: int, pax_weight: float, strat: String, prefer_unassigned: bool = false) -> ElevatorCar:
	var candidates: Array[ElevatorCar] = []
	for c in cars:
		if not c.can_serve_floor(floor_num):
			continue
		if dest_floor > 0 and not c.can_serve_floor(dest_floor):
			continue
		candidates.append(c)

	if candidates.is_empty():
		for c in cars:
			if c.can_serve_floor(floor_num):
				candidates.append(c)
	if candidates.is_empty():
		return null

	if policy.full_car_bypass:
		var with_room: Array[ElevatorCar] = []
		for c in candidates:
			if c.has_capacity_for(pax_weight):
				with_room.append(c)
		if with_room.is_empty():
			# All candidate cars are full — let them drop off current riders first!
			return null
		candidates = with_room

	# Avoid double-dispatching UNLESS floor queue exceeds existing assigned cars' free capacity
	if not prefer_unassigned and not _floor_needs_additional_car(floor_num):
		for c in candidates:
			if (c.target_floor == floor_num or floor_num in c.stop_queue) and c.has_capacity_for(pax_weight):
				return c
	elif prefer_unassigned:
		var fresh: Array[ElevatorCar] = []
		for c in candidates:
			if c.target_floor != floor_num and not (floor_num in c.stop_queue):
				fresh.append(c)
		if not fresh.is_empty():
			candidates = fresh

	var best: ElevatorCar = null
	var best_score := 1e9
	for c in candidates:
		var dist := absf(c.get_exact_floor() - float(floor_num))
		var q_len := float(c.stop_queue.size() + (1 if c.target_floor != -1 else 0))
		var score := dist
		match strat:
			"FCFS":
				score = q_len * 18.0 + dist * 0.4 + (0.0 if c.is_idle() else 8.0)
			"NEAREST":
				score = dist + q_len * 3.5
			"SCAN":
				var same_dir := c.direction == 0 or c.direction == dir
				var ahead := c.direction == 0 or (c.direction > 0 and float(floor_num) >= c.get_exact_floor()) or (c.direction < 0 and float(floor_num) <= c.get_exact_floor())
				score = dist + (0.0 if (same_dir and ahead) else 18.0) + q_len * 3.0
			"LOOK":
				var same_dir := c.direction == 0 or c.direction == dir
				var ahead := c.direction == 0 or (c.direction > 0 and float(floor_num) >= c.get_exact_floor()) or (c.direction < 0 and float(floor_num) <= c.get_exact_floor())
				score = dist + (0.0 if (same_dir and ahead) else 11.0) + q_len * 2.4
				# DCS destination clustering bonus when enabled!
				if config.dcs_enabled and dest_floor > 0:
					for rider in c.passengers:
						if abs(rider.dest_floor - dest_floor) <= 2:
							score -= 4.0
							break
		if not c.has_capacity_for(pax_weight):
			score += 45.0
		if score < best_score:
			best_score = score
			best = c
	return best


func _any_car_heading_to(fl: int) -> bool:
	for c in cars:
		if not c.is_available():
			continue
		if c.target_floor == fl or fl in c.stop_queue:
			return true
		if c.door_state != ElevatorCar.DoorState.CLOSED and c.get_nearest_floor() == fl:
			return true
	return false


func _any_car_directly_targeting(fl: int) -> bool:
	for c in cars:
		if not c.is_available():
			continue
		if c.target_floor == fl:
			return true
		if c.door_state != ElevatorCar.DoorState.CLOSED and c.get_nearest_floor() == fl:
			return true
	return false


func _floor_needs_additional_car(fl: int) -> bool:
	var waiting_weight := 0.0
	for p in active_passengers:
		if p.origin_floor == fl and (p.status == PassengerState.Status.WAITING or p.status == PassengerState.Status.PRESSING):
			waiting_weight += p.weight_kg
	if waiting_weight <= 0.0:
		return false
	var incoming_cap := 0.0
	for c in cars:
		if not c.is_available() or not c.can_serve_floor(fl):
			continue
		var heading := c.target_floor == fl or (fl in c.stop_queue) or (c.door_state != ElevatorCar.DoorState.CLOSED and c.get_nearest_floor() == fl)
		if heading:
			incoming_cap += maxf(0.0, c.max_load_kg - c.load_kg)
	return waiting_weight > incoming_cap + 1.0


func _find_oldest_waiting_at(fl: int) -> PassengerState:
	var oldest: PassengerState = null
	for p in active_passengers:
		if p.origin_floor != fl:
			continue
		if p.status != PassengerState.Status.WAITING and p.status != PassengerState.Status.PRESSING:
			continue
		if oldest == null or p.spawn_time < oldest.spawn_time:
			oldest = p
	return oldest


func _build_vm_building_api() -> Dictionary:
	var vm_cars: Array = []
	for c in cars:
		vm_cars.append(_wrap_car_for_vm(c))
	var vm_calls: Array = []
	for fl in range(1, config.floors + 1):
		var hc: Dictionary = hall_calls[fl]
		if hc["up"]:
			var p := _find_oldest_waiting_at(fl)
			vm_calls.append({
				"floor": fl, "direction": 1, "timestamp": hc["up_since"],
				"waitSec": maxf(0.0, sim_time - float(hc["up_since"])),
				"targetFloor": p.dest_floor if (p != null and config.dcs_enabled) else -1,
				"isVip": fl == config.vip_floor,
			})
		if hc["down"]:
			var p := _find_oldest_waiting_at(fl)
			vm_calls.append({
				"floor": fl, "direction": -1, "timestamp": hc["down_since"],
				"waitSec": maxf(0.0, sim_time - float(hc["down_since"])),
				"targetFloor": p.dest_floor if (p != null and config.dcs_enabled) else -1,
				"isVip": fl == config.vip_floor,
			})
	return {
		"simSec": sim_time,
		"clockSec": config.start_clock_sec + sim_time * config.time_scale_display,
		"progress": clampf(sim_time / maxf(1.0, config.duration_sec), 0.0, 1.0),
		"floors": config.floors,
		"cars": vm_cars,
		"calls": vm_calls,
		"dcsEnabled": config.dcs_enabled,
		"powerCap": config.power_cap_motors,
		"activeMotors": active_accelerating_motors,
		"vipFloor": config.vip_floor,
		"skyLobbyFloor": config.sky_lobby_floor,
	}


func _wrap_car_for_vm(c: ElevatorCar) -> Dictionary:
	var dests: Array = []
	for p in c.passengers:
		if not (p.dest_floor in dests):
			dests.append(p.dest_floor)
	return {
		"id": c.id,
		"label": c.label,
		"floor": c.get_nearest_floor(),
		"exactFloor": c.get_exact_floor(),
		"direction": c.direction,
		"velocity": c.velocity_mps,
		"loadKg": c.load_kg,
		"maxLoadKg": c.max_load_kg,
		"loadRatio": c.get_load_ratio(),
		"queueSize": c.stop_queue.size() + (1 if c.target_floor != -1 else 0),
		"stops": c.stop_queue.duplicate(),
		"targetFloor": c.target_floor,
		"minFloor": c.min_floor,
		"maxFloor": c.max_floor,
		"isIdle": c.is_idle(),
		"isAvailable": c.is_available(),
		"isOffline": c.is_offline,
		"isCodeBlue": c.is_code_blue,
		"passengerCount": c.passengers.size(),
		"destinations": dests,
		"energyKwh": c.energy_kwh,
		"queueStop": func(fl: Variant) -> void: c.queue_stop(int(fl), "look"),
		"prioritizeStop": func(fl: Variant) -> void: c.prioritize_stop(int(fl)),
		"moveTo": func(fl: Variant) -> void: c.move_to(int(fl)),
		"clearQueue": func() -> void: c.clear_queue(),
		"canServe": func(fl: Variant) -> bool: return c.can_serve_floor(int(fl)),
	}


# ==============================================================================
# DETERMINISTIC SEEDED PASSENGER GENERATOR
# ==============================================================================

func _generate_deterministic_traffic() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(config.base_seed) + seed_offset * 7919
	var pax_id := 1
	var t := 2.0
	var rate_scale := 1.0 + float(seed_offset) * 0.04 # Subtle stress perturbation on hidden passes

	# Special step-wave profile (2-4 Shift Change)
	if config.traffic_profile == "step_waves":
		var wave_times: Array[float] = [18.0, 95.0, 175.0, 245.0]
		for wt in wave_times:
			var shift := rng.randf_range(-4.0, 4.0) if seed_offset > 0 else 0.0
			var burst_count := 16 + (seed_offset % 3) * 2
			for _b in range(burst_count):
				var st := maxf(2.0, wt + shift + rng.randf_range(0.0, 9.0))
				if st < config.duration_sec - 12.0:
					var orig := 1 if rng.randf() < 0.5 else rng.randi_range(2, config.floors)
					var dest := rng.randi_range(2, config.floors) if orig == 1 else 1
					scheduled_spawns.append(_create_passenger(pax_id, st, orig, dest, rng))
					pax_id += 1
		# Light background arrivals between waves
		while t < config.duration_sec - 10.0:
			t += rng.randf_range(6.0, 14.0)
			if t >= config.duration_sec - 10.0:
				break
			var pair := _pick_origin_dest(rng, t / config.duration_sec)
			scheduled_spawns.append(_create_passenger(pax_id, t, pair.x, pair.y, rng))
			pax_id += 1
		scheduled_spawns.sort_custom(func(a: PassengerState, b: PassengerState) -> bool: return a.spawn_time < b.spawn_time)
		all_passengers = scheduled_spawns.duplicate()
		return

	# Standard non-homogeneous Poisson arrival generator
	while t < config.duration_sec - 8.0:
		var prog := clampf(t / maxf(1.0, config.duration_sec), 0.0, 1.0)
		var local_rate := _get_rate_multiplier(prog) * config.base_pax_rate_per_min * rate_scale
		var mean_gap := 60.0 / maxf(1.0, local_rate)
		var u := maxf(0.001, rng.randf())
		var gap := -log(u) * mean_gap
		t += clampf(gap, 0.35, 22.0)
		if t >= config.duration_sec - 8.0:
			break
		var pair := _pick_origin_dest(rng, prog)
		scheduled_spawns.append(_create_passenger(pax_id, t, pair.x, pair.y, rng))
		pax_id += 1

	# Ensure VIP penthouse gets guaranteed periodic calls in VIP contracts
	if config.vip_floor > 0:
		var vt := 28.0 + float(seed_offset) * 5.0
		while vt < config.duration_sec - 25.0:
			var vip_dest := 1 if rng.randf() < 0.8 else rng.randi_range(2, config.floors - 1)
			var vp := _create_passenger(pax_id, vt, config.vip_floor, vip_dest, rng)
			vp.is_vip = true
			scheduled_spawns.append(vp)
			pax_id += 1
			vt += rng.randf_range(48.0, 68.0)

	scheduled_spawns.sort_custom(func(a: PassengerState, b: PassengerState) -> bool: return a.spawn_time < b.spawn_time)
	all_passengers = scheduled_spawns.duplicate()


func _get_rate_multiplier(prog: float) -> float:
	if config.traffic_profile == "custom" and not config.custom_arrival_curve.is_empty():
		var n := config.custom_arrival_curve.size()
		var idx := clampi(int(floor(prog * float(n))), 0, n - 1)
		return 0.25 + float(config.custom_arrival_curve[idx]) * 1.9
	match config.traffic_profile:
		"up_peak", "up_peak_extreme":
			return 2.1 if (prog > 0.15 and prog < 0.65) else 0.55
		"lunch_two_way":
			return 1.8 if (prog > 0.2 and prog < 0.75) else 0.65
		"midday_surge":
			return 1.9 if (prog > 0.25 and prog < 0.7) else 0.7
		"diurnal_24h":
			if prog < 0.25: return 1.55 # 05:00 checkout
			if prog < 0.50: return 0.95 # 12:00 cleaning
			if prog < 0.80: return 1.65 # 18:00 check-in
			return 0.35 # 02:00 quiet
		"spire_capstone":
			return 1.7 if (prog > 0.12 and prog < 0.82) else 0.65
		_:
			return 1.0


func _pick_origin_dest(rng: RandomNumberGenerator, prog: float) -> Vector2i:
	var fl := config.floors
	var orig := 1
	var dest := 2

	match config.traffic_profile:
		"hotel_checkout":
			if rng.randf() < 0.65:
				orig = rng.randi_range(2, fl)
				dest = 1
			else:
				orig = rng.randi_range(1, fl)
				dest = rng.randi_range(1, fl)
		"up_peak", "up_peak_extreme":
			if rng.randf() < 0.84:
				orig = 1
				dest = rng.randi_range(2, fl)
			else:
				orig = rng.randi_range(2, fl)
				dest = 1
		"lunch_two_way":
			if rng.randf() < 0.5:
				orig = rng.randi_range(3, fl)
				dest = 2
			else:
				orig = 2
				dest = rng.randi_range(3, fl)
		"dead_zones":
			var high_band := rng.randf() < 0.52
			var band_floor := rng.randi_range(maxi(2, fl - 4), fl) if high_band else rng.randi_range(2, mini(5, fl))
			if rng.randf() < 0.55:
				orig = 1
				dest = band_floor
			else:
				orig = band_floor
				dest = 1
		"sky_lobby", "spire_capstone":
			var sl := config.sky_lobby_floor
			var roll := rng.randf()
			if roll < 0.55:
				orig = 1
				dest = rng.randi_range(sl + 1, fl)
			elif roll < 0.82:
				orig = rng.randi_range(sl + 1, fl)
				dest = 1
			else:
				orig = rng.randi_range(sl, fl)
				dest = rng.randi_range(sl, fl)
		"diurnal_24h":
			if prog < 0.30: # Morning checkout down-peak
				orig = rng.randi_range(2, fl)
				dest = 1
			elif prog < 0.55: # Midday inter-floor
				orig = rng.randi_range(1, fl)
				dest = rng.randi_range(1, fl)
			elif prog < 0.85: # Evening check-in up-peak
				orig = 1
				dest = rng.randi_range(2, fl)
			else:
				orig = rng.randi_range(1, fl)
				dest = rng.randi_range(1, fl)
		_:
			if rng.randf() < 0.45:
				orig = 1
				dest = rng.randi_range(2, fl)
			elif rng.randf() < 0.75:
				orig = rng.randi_range(2, fl)
				dest = 1
			else:
				orig = rng.randi_range(1, fl)
				dest = rng.randi_range(1, fl)

	if orig == dest:
		dest = 1 if orig > 1 else mini(fl, 2)
	return Vector2i(clampi(orig, 1, fl), clampi(dest, 1, fl))


func _create_passenger(pid: int, spawn_t: float, orig: int, dest: int, rng: RandomNumberGenerator) -> PassengerState:
	var p := PassengerState.new()
	p.id = pid
	p.spawn_time = spawn_t
	p.origin_floor = orig
	p.current_floor = orig
	p.dest_floor = dest
	p.final_dest_floor = dest
	p.weight_kg = config.pax_weight_kg * rng.randf_range(0.92, 1.08)
	p.is_cargo = config.pax_weight_kg >= 200.0
	p.is_vip = (config.vip_floor > 0 and orig == config.vip_floor)
	p.patience_sec = config.pax_patience_sec * rng.randf_range(0.95, 1.08)
	p.pressed_both_buttons = config.adversarial_dual_press_prob > 0.0 and rng.randf() < config.adversarial_dual_press_prob

	# Sky Lobby 2-stage routing: if going between Floor 1 and > Sky Lobby, stop at Sky Lobby first!
	if config.sky_lobby_floor > 0:
		if orig == 1 and dest > config.sky_lobby_floor:
			p.dest_floor = config.sky_lobby_floor
			p.final_dest_floor = dest
			p.is_transfer = true
		elif orig > config.sky_lobby_floor and dest == 1:
			p.dest_floor = config.sky_lobby_floor
			p.final_dest_floor = 1
			p.is_transfer = true

	p.direction = 1 if p.dest_floor > p.origin_floor else -1
	var palette: Array[Color] = [
		Color("#7ed6df"), Color("#e0e6ed"), Color("#f6e58d"),
		Color("#ffbe76"), Color("#badc58"), Color("#c7ecee")
	]
	p.color_tint = Color("#f0a830") if p.is_vip else palette[pid % palette.size()]
	return p


# ==============================================================================
# METRICS & 4-PASS DETERMINISTIC VERIFICATION
# ==============================================================================

func get_avg_wait() -> float:
	if delivered_count == 0 and active_passengers.is_empty():
		return 0.0
	var sum_w := total_wait_sec
	var count := delivered_count
	for p in active_passengers:
		if p.status == PassengerState.Status.WAITING or p.status == PassengerState.Status.PRESSING:
			sum_w += p.get_wait_time(sim_time)
			count += 1
	return sum_w / float(maxi(1, count))


func get_sla_passed() -> bool:
	if mode == PlayMode.ENGINEER and (not vm.compile_error.is_empty() or vm.watchdog_fault):
		return false
	if abandoned_count > config.sla_max_abandoned:
		return false
	if max_wait_sec > config.sla_max_wait_sec:
		return false
	if get_avg_wait() > config.sla_avg_wait_sec:
		return false
	if config.sla_vip_max_wait_sec > 0.0 and max_vip_wait_sec > config.sla_vip_max_wait_sec:
		return false
	return true


func get_formatted_clock() -> String:
	var clock_s := int(config.start_clock_sec + sim_time * config.time_scale_display)
	var hh := (clock_s / 3600) % 24
	var mm := (clock_s / 60) % 60
	var ss := clock_s % 60
	return "%02d:%02d:%02d" % [hh, mm, ss]


func get_metrics_snapshot() -> Dictionary:
	return {
		"sim_time": sim_time,
		"clock": get_formatted_clock(),
		"delivered": delivered_count,
		"total_pax": scheduled_spawns.size(),
		"abandoned": abandoned_count,
		"avg_wait": get_avg_wait(),
		"max_wait": max_wait_sec,
		"max_vip_wait": max_vip_wait_sec,
		"energy_kwh": total_energy_kwh,
		"sla_passed": get_sla_passed(),
		"violations": sla_violations.size(),
	}


## Runs all 4 Verification Passes (1 Nominal + 3 Hidden Stress Seeds) deterministically!
static func run_four_pass_verification(
	level_cfg: LevelConfig,
	play_mode: int,
	pol: PolicyConfig,
	code: String
) -> Dictionary:
	var passes: Array[Dictionary] = []
	var all_passed := true
	var sum_avg := 0.0
	var worst_max := 0.0
	var sum_energy := 0.0
	var total_abandoned := 0
	var err_msg := ""

	for pass_idx in range(4):
		var eng := SimulationEngine.new()
		eng.setup(level_cfg, play_mode, pol, code, pass_idx)
		if play_mode == PlayMode.ENGINEER and not eng.vm.compile_error.is_empty():
			return {
				"all_passed": false,
				"error": eng.vm.compile_error,
				"passes": [],
			}
		var max_steps := int((level_cfg.duration_sec + 185.0) / FIXED_DT)
		for _i in range(max_steps):
			if eng.is_finished:
				break
			if play_mode == PlayMode.ENGINEER and eng.vm.watchdog_fault:
				err_msg = eng.vm.runtime_error
				break
			eng._tick(FIXED_DT)

		var snap := eng.get_metrics_snapshot()
		var p_ok: bool = bool(snap["sla_passed"]) and err_msg.is_empty()
		if not p_ok:
			all_passed = false
		sum_avg += float(snap["avg_wait"])
		worst_max = maxf(worst_max, float(snap["max_wait"]))
		sum_energy += float(snap["energy_kwh"])
		total_abandoned += int(snap["abandoned"])
		passes.append({
			"pass_index": pass_idx + 1,
			"name": "Nominal Schedule" if pass_idx == 0 else "Hidden Stress Seed #%d" % pass_idx,
			"passed": p_ok,
			"avg_wait": float(snap["avg_wait"]),
			"max_wait": float(snap["max_wait"]),
			"energy_kwh": float(snap["energy_kwh"]),
			"abandoned": int(snap["abandoned"]),
			"delivered": int(snap["delivered"]),
			"total_pax": int(snap["total_pax"]),
			"error": err_msg,
		})
		if not err_msg.is_empty():
			break

	var count := maxi(1, passes.size())
	return {
		"all_passed": all_passed,
		"error": err_msg,
		"passes": passes,
		"avg_wait": sum_avg / float(count),
		"max_wait": worst_max,
		"energy_kwh": sum_energy / float(count),
		"abandoned": total_abandoned,
	}
