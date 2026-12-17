class_name PassengerState
extends RefCounted

## Lightweight RefCounted passenger state (no Node overhead for hundreds of pax).

enum Status {
	PRESSING,   # Just arrived & actively pressing hall call button (animated)
	WAITING,    # Waiting in queue on floor
	BOARDING,   # Stepping into open car
	RIDING,     # Inside elevator car
	EXITING,    # Stepping out onto destination floor (visual feedback)
	DELIVERED,  # Completed journey
	ABANDONED,  # Patience expired before boarding
}

var id: int = 0
var spawn_time: float = 0.0
var board_time: float = -1.0
var deliver_time: float = -1.0
var origin_floor: int = 1
var current_floor: int = 1
var dest_floor: int = 2
var final_dest_floor: int = 2 # Used for Sky Lobby 2-stage journeys
var direction: int = 1 # 1 = UP, -1 = DOWN
var weight_kg: float = 75.0
var patience_sec: float = 110.0
var status: int = Status.PRESSING
var assigned_car: int = -1
var car_id: int = -1
var is_vip: bool = false
var is_cargo: bool = false
var is_transfer: bool = false
var pressed_both_buttons: bool = false
var press_anim_timer: float = 1.6
var exit_anim_timer: float = 0.0
var queue_slot: int = 0
var color_tint: Color = Color("#dde3ea")


func get_wait_time(now: float) -> float:
	if board_time >= 0.0:
		return board_time - spawn_time
	return maxf(0.0, now - spawn_time)


func get_patience_ratio(now: float) -> float:
	if patience_sec <= 0.0:
		return 0.0
	return clampf(get_wait_time(now) / patience_sec, 0.0, 1.0)
