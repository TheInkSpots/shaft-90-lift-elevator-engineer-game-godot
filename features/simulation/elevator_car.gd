class_name ElevatorCar
extends RefCounted

## Models a single elevator car with real-world kinematics, sliding doors,
## IR door re-triggers, counterweight energy physics, and zone/lockout constraints.

enum DoorState {
	CLOSED,
	OPENING,
	OPEN,
	CLOSING,
}

var id: int = 0
var label: String = "A"

# Kinematics (1-indexed floor space & physical meters)
var floor_height_m: float = 3.6
var position_m: float = 0.0 # 0.0 == Floor 1
var velocity_mps: float = 0.0
var accel_mps2: float = 1.2
var max_speed_mps: float = 3.2
var direction: int = 0 # -1 down, 0 idle, 1 up
var is_accelerating: bool = false
var power_throttled: bool = false # True when held by Brownout motor cap

# Door mechanics
var door_state: int = DoorState.CLOSED
var door_progress: float = 0.0 # 0.0 = closed, 1.0 = fully open
var door_timer: float = 0.0
var door_open_sec: float = 1.4
var door_dwell_sec: float = 2.2
var boarding_sec_per_pax: float = 0.65
var ir_retrigger_count: int = 0

# Load & capacity
var max_load_kg: float = 640.0
var load_kg: float = 0.0
var passengers: Array = [] # Array[PassengerState]

# Stop queue (1-indexed floors)
var stop_queue: Array[int] = []
var target_floor: int = -1
var min_floor: int = 1
var max_floor: int = 10
var lobby_floor: int = 1 # Zoned cars always connect back to their lobby (F1 or Sky Lobby)
var express_floors: Array[int] = [] # Non-empty => car ONLY serves these floors (e.g. [1, 20])

# Operational status
var is_code_blue: bool = false
var code_blue_target: int = -1
var is_offline: bool = false
var is_draining: bool = false
var energy_kwh: float = 0.0
var stops_made: int = 0
var distance_traveled_m: float = 0.0
var idle_sec: float = 0.0

# Events emitted via callback flags during tick
var just_arrived: bool = false
var just_opened_doors: bool = false


func get_exact_floor() -> float:
	return (position_m / floor_height_m) + 1.0


func get_nearest_floor() -> int:
	return int(round(get_exact_floor()))


func is_idle() -> bool:
	return (
		not is_offline
		and not is_code_blue
		and door_state == DoorState.CLOSED
		and absf(velocity_mps) < 0.01
		and target_floor == -1
		and stop_queue.is_empty()
		and passengers.is_empty()
	)


func is_available() -> bool:
	return not is_offline and not is_code_blue and not is_draining


func can_serve_floor(fl: int) -> bool:
	if not is_available():
		return false
	if not express_floors.is_empty():
		return fl in express_floors
	if fl == lobby_floor:
		return true
	return fl >= min_floor and fl <= max_floor


func _clamp_floor(fl: int) -> int:
	if not express_floors.is_empty():
		return fl if (fl in express_floors) else express_floors[0]
	if fl == lobby_floor:
		return fl
	return clampi(fl, min_floor, max_floor)


func has_capacity_for(weight: float) -> bool:
	return load_kg + weight <= max_load_kg + 0.01


func get_load_ratio() -> float:
	if max_load_kg <= 0.0:
		return 0.0
	return clampf(load_kg / max_load_kg, 0.0, 1.0)


func queue_stop(fl: int, sort_mode: String = "none") -> void:
	if is_offline or is_code_blue:
		return
	if not express_floors.is_empty() and not (fl in express_floors):
		return
	var clamped := _clamp_floor(fl)
	if clamped == target_floor:
		return
	# In SCAN/LOOK mode, insert intermediate stops ahead of current target_floor
	# if the car has sufficient braking distance to stop smoothly on the way!
	if (sort_mode == "scan" or sort_mode == "look") and target_floor != -1 and door_state == DoorState.CLOSED:
		var cur_fl := get_exact_floor()
		var brake_floors := ((velocity_mps * velocity_mps) / (2.0 * maxf(0.2, accel_mps2))) / floor_height_m + 0.15
		if target_floor > cur_fl and float(clamped) >= cur_fl + brake_floors and clamped < target_floor:
			if not (target_floor in stop_queue):
				stop_queue.append(target_floor)
			target_floor = clamped
			_sort_queue_directional()
			return
		elif target_floor < cur_fl and float(clamped) <= cur_fl - brake_floors and clamped > target_floor:
			if not (target_floor in stop_queue):
				stop_queue.append(target_floor)
			target_floor = clamped
			_sort_queue_directional()
			return
	if clamped in stop_queue:
		return
	stop_queue.append(clamped)
	if sort_mode == "scan" or sort_mode == "look":
		_sort_queue_directional()


func move_to(fl: int) -> void:
	if is_offline or is_code_blue:
		return
	if not express_floors.is_empty() and not (fl in express_floors):
		return
	var clamped := _clamp_floor(fl)
	if clamped == get_nearest_floor() and absf(velocity_mps) < 0.05 and door_state == DoorState.CLOSED:
		return
	if target_floor == -1 and stop_queue.is_empty():
		target_floor = clamped
	elif not (clamped in stop_queue) and clamped != target_floor:
		stop_queue.append(clamped)


func prioritize_stop(fl: int) -> void:
	if is_offline or is_code_blue:
		return
	if not express_floors.is_empty() and not (fl in express_floors):
		return
	var clamped := _clamp_floor(fl)
	stop_queue.erase(clamped)
	if target_floor != -1 and target_floor != clamped:
		if not (target_floor in stop_queue):
			stop_queue.push_front(target_floor)
	target_floor = clamped


func clear_queue() -> void:
	if is_code_blue:
		return
	# Keep floors of passengers currently inside the car so nobody is trapped!
	var kept: Array[int] = []
	for p in passengers:
		if not (p.dest_floor in kept):
			kept.append(p.dest_floor)
	stop_queue = kept
	if target_floor != -1 and not (target_floor in kept):
		target_floor = -1 if kept.is_empty() else kept.pop_front()


func _sort_queue_directional() -> void:
	if stop_queue.size() <= 1:
		return
	var cur := get_exact_floor()
	var dir := direction
	if dir == 0:
		if target_floor != -1:
			dir = 1 if float(target_floor) >= cur else -1
		else:
			dir = 1 if float(stop_queue[0]) >= cur else -1
	var ahead: Array[int] = []
	var behind: Array[int] = []
	for f in stop_queue:
		if (dir >= 0 and float(f) >= cur - 0.1) or (dir < 0 and float(f) <= cur + 0.1):
			ahead.append(f)
		else:
			behind.append(f)
	if dir >= 0:
		ahead.sort()
		behind.sort()
		behind.reverse()
	else:
		ahead.sort()
		ahead.reverse()
		behind.sort()
	stop_queue.clear()
	for f in ahead:
		stop_queue.append(f)
	for f in behind:
		stop_queue.append(f)


func step_physics(dt: float, allow_accelerate: bool, sim_mode_engineer: bool) -> void:
	just_arrived = false
	just_opened_doors = false
	is_accelerating = false
	power_throttled = false

	if is_offline:
		velocity_mps = 0.0
		return

	# Code Blue emergency override
	if is_code_blue and code_blue_target > 0:
		target_floor = code_blue_target
		stop_queue.clear()

	# Handle door state machine
	if door_state != DoorState.CLOSED:
		velocity_mps = 0.0
		idle_sec = 0.0
		match door_state:
			DoorState.OPENING:
				door_progress = minf(1.0, door_progress + dt / maxf(0.2, door_open_sec))
				if door_progress >= 1.0:
					door_state = DoorState.OPEN
					door_timer = door_dwell_sec
					just_opened_doors = true
			DoorState.OPEN:
				door_timer -= dt
				if door_timer <= 0.0:
					door_state = DoorState.CLOSING
			DoorState.CLOSING:
				door_progress = maxf(0.0, door_progress - dt / maxf(0.2, door_open_sec))
				if door_progress <= 0.0:
					door_state = DoorState.CLOSED
					# Standby door motor energy
					energy_kwh += 0.0004
		return

	# Select next target if none
	if target_floor == -1:
		if not stop_queue.is_empty():
			target_floor = stop_queue.pop_front()
		else:
			velocity_mps = 0.0
			direction = 0
			idle_sec += dt
			# Standby controller draw
			energy_kwh += 0.00002 * dt
			return

	idle_sec = 0.0
	var target_m := float(target_floor - 1) * floor_height_m
	var diff_m := target_m - position_m
	var dist_m := absf(diff_m)

	# Arrived check
	if dist_m <= 0.04 and absf(velocity_mps) <= 0.35:
		position_m = target_m
		velocity_mps = 0.0
		stops_made += 1
		just_arrived = true
		var arrived_fl := target_floor
		target_floor = -1
		if stop_queue.is_empty() and passengers.is_empty():
			direction = 0
		if not is_code_blue:
			door_state = DoorState.OPENING
			door_progress = 0.0
		else:
			# Code Blue holds on target floor until released
			if arrived_fl == code_blue_target:
				door_state = DoorState.OPEN
				door_progress = 1.0
				door_timer = 1.0
		return

	var desired_dir := 1 if diff_m > 0.0 else -1
	direction = desired_dir

	# Kinematic braking distance d = v^2 / (2 * a)
	var eff_accel := accel_mps2 if sim_mode_engineer else accel_mps2 * 1.15
	var stop_dist := (velocity_mps * velocity_mps) / (2.0 * maxf(0.2, eff_accel))
	var moving_toward := (velocity_mps * float(desired_dir)) >= -0.01

	var prev_vel := velocity_mps
	if moving_toward and dist_m > stop_dist + 0.08:
		# Want to accelerate or cruise
		if absf(velocity_mps) < max_speed_mps - 0.01:
			if allow_accelerate or absf(velocity_mps) > 0.15:
				is_accelerating = true
				velocity_mps += float(desired_dir) * eff_accel * dt
				velocity_mps = clampf(velocity_mps, -max_speed_mps, max_speed_mps)
			else:
				# Held at floor by brownout power cap
				power_throttled = true
				velocity_mps = 0.0
	else:
		# Decelerate smoothly to target
		var decel_step := eff_accel * 1.15 * dt
		if absf(velocity_mps) <= decel_step:
			velocity_mps = float(desired_dir) * minf(dist_m / maxf(dt, 0.01), 0.3)
		else:
			velocity_mps -= signf(velocity_mps) * decel_step

	var step_m := velocity_mps * dt
	# Prevent overshooting when very close
	if absf(step_m) > dist_m and signf(step_m) == signf(diff_m):
		step_m = diff_m
		velocity_mps = 0.0

	position_m += step_m
	distance_traveled_m += absf(step_m)

	# Counterweight Energy Model:
	# Counterweight balances cabin + 50% rated load.
	# Moving half-full uses minimal work; empty or overloaded uses much more!
	var imbalance_kg := absf(load_kg - max_load_kg * 0.5)
	var accel_mag := absf(velocity_mps - prev_vel) / maxf(dt, 0.001)
	var total_moving_mass := 900.0 + load_kg # cabin + counterweight inertia
	var mech_power_w := (imbalance_kg * 9.81 * absf(velocity_mps)) + (total_moving_mass * accel_mag * absf(velocity_mps) * 0.35) + 420.0
	# Convert Watt-seconds to kWh (divide by 3,600,000), scaled slightly for readable KPI numbers
	energy_kwh += (mech_power_w * dt) / 3600000.0 * 1.45


func trigger_ir_door_hold(extra_sec: float = 1.1) -> void:
	if door_state == DoorState.CLOSING:
		door_state = DoorState.OPENING
		ir_retrigger_count += 1
	elif door_state == DoorState.OPEN:
		door_timer = maxf(door_timer, extra_sec)
