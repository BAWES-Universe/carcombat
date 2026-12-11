extends Resource
class_name CarTuning

## Every car tunable lives here so it can be edited in-game, saved to a text resource, committed
## to git, and reloaded without touching code. Saved at res://config/car_tuning.tres.

@export_group("Engine")
@export var max_speed := 44.0
@export var accel_force := 32500.0
@export var reverse_force := 12000.0
@export var brake_force := 32000.0
@export var drag_coeff := 0.3

@export_group("Steering")
@export var turn_rate := 9.0
@export var grip_rate := 12.0
@export var drift_grip_mult := 0.30
@export var handbrake_grip_mult := 0.12
@export var drift_slip_threshold := 4.5
@export var drift_min_speed := 7.0

@export_group("Suspension")
@export var rest_length := 0.30
@export var stiffness := 46000.0
@export var damping := 3900.0
@export var wheel_radius := 0.38

@export_group("Heat")
@export var heat_max := 100.0
@export var heat_drift_rate := 26.0
@export var heat_speed_rate := 0.0
@export var heat_air_rate := 20.0
@export var heat_decay := 11.0
@export var heat_hit_gain := 2.5
@export var heat_hold_time := 1.2
@export var heat_cap_bleed := 6.0

@export_group("Nitro")
@export var nitro_force := 24000.0
@export var nitro_heat_cost := 33.3
@export var nitro_speed_mult := 1.4


## Property names that the dev overlay is allowed to edit, in display order.
static func editable() -> Array:
	return [
		"max_speed", "accel_force", "brake_force", "drag_coeff",
		"turn_rate", "grip_rate", "drift_grip_mult", "handbrake_grip_mult",
		"drift_slip_threshold", "drift_min_speed",
		"rest_length", "stiffness", "damping", "wheel_radius",
		"heat_drift_rate", "heat_air_rate", "heat_decay",
		"heat_hit_gain", "heat_hold_time", "heat_cap_bleed",
		"nitro_force", "nitro_heat_cost", "nitro_speed_mult",
	]


## Slider ranges per property: [min, max, step]
static func range_for(prop: String) -> Array:
	match prop:
		"max_speed": return [20.0, 90.0, 1.0]
		"accel_force": return [5000.0, 80000.0, 500.0]
		"brake_force": return [5000.0, 60000.0, 500.0]
		"drag_coeff": return [0.0, 3.0, 0.05]
		"turn_rate": return [1.0, 10.0, 0.1]
		"grip_rate": return [1.0, 16.0, 0.1]
		"drift_grip_mult": return [0.0, 1.0, 0.01]
		"handbrake_grip_mult": return [0.0, 1.0, 0.01]
		"drift_slip_threshold": return [1.0, 20.0, 0.5]
		"drift_min_speed": return [1.0, 25.0, 0.5]
		"rest_length": return [0.1, 1.2, 0.01]
		"stiffness": return [10000.0, 120000.0, 1000.0]
		"damping": return [500.0, 12000.0, 100.0]
		"wheel_radius": return [0.2, 0.8, 0.01]
		"heat_drift_rate": return [0.0, 80.0, 1.0]
		"heat_air_rate": return [0.0, 80.0, 1.0]
		"heat_decay": return [0.0, 60.0, 1.0]
		"heat_hit_gain": return [0.0, 20.0, 0.5]
		"heat_hold_time": return [0.0, 5.0, 0.1]
		"heat_cap_bleed": return [0.0, 30.0, 0.5]
		"nitro_force": return [0.0, 40000.0, 500.0]
		"nitro_heat_cost": return [0.0, 100.0, 1.0]
		"nitro_speed_mult": return [1.0, 2.0, 0.05]
	return [0.0, 10.0, 0.1]
