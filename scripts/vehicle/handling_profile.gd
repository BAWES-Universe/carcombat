extends Resource
class_name HandlingProfile

## Rocket League-style movement for one car body: the jump, dodge, air control, sticky-wheel,
## steering-curve and recovery numbers. Engine, grip, suspension, Heat and nitro stay in CarTuning
## (config/car_tuning.tres). A car without a profile uses these defaults, so a heavier or lighter
## car later is just another .tres. Sources and unit conversions: docs/handling-research.md.
##
## Unit mapping: RL lengths are uu (1 uu = 1 cm). Our car is ~3.1x an Octane, so RL distances and
## speeds are multiplied by LENGTH_SCALE (3.12 = our 44 m/s drive cap / RL 14.1 m/s). Times and
## angular rates are kept 1:1 (RL runs 120 Hz, we run 60 Hz; per-tick factors are converted).

@export var length_scale := 3.12         ## our metres per RL metre (car size / speed scale)

@export_group("Steering curve")
## Turn radius (m) at standstill and at the drive cap, interpolated along RL's piecewise curvature.
## RL: 1.45 m and 6.45 m (x3.12 -> 4.5 m / 20 m). Yaw rate ~= v / r.
@export var steer_curvature_scale := 1.0   ## 1.0 = RL curvature, <1 = wider turns
@export var steer_rate_max := 3.2          ## rad/s cap on the target yaw rate (RL tops out ~2.2-2.6)
@export var powerslide_yaw_mult := 1.45    ## powerslide lets the tail swing past the grip curve
@export var coast_decel := 5.0            ## m/s^2 with no throttle (RL 525 uu/s^2 = 16 m/s^2 scaled; trimmed so combat keeps momentum)
@export var straighten_rate := 9.0         ## 1/s: yaw rate bleeds off this fast with no steer (RL: instant)

@export_group("Sticky wheels")
@export var sticky_accel := 5.0            ## m/s^2 into the surface while any wheel touches (RL 325 uu/s^2 = g/2)
@export var wall_stick_accel := 10.5       ## extra m/s^2 into steep surfaces (> wall_angle) so walls/banks hold
@export var wall_angle_deg := 40.0
@export var air_gravity_mult := 1.6        ## gravity x this with no wheels down (RL g = 650 uu/s^2 ~ 2x ours, scaled)

@export_group("Jump")
@export var jump_impulse := 5.0            ## m/s along car up on press (RL 292 uu/s)
@export var jump_hold_accel := 25.0        ## m/s^2 while held (RL 1458 uu/s^2) ...
@export var jump_hold_max := 0.2           ## ... for up to this long (RL 0.2 s; min 3 ticks)
@export var double_jump_impulse := 5.0     ## second jump with no stick input (RL 292 uu/s)
@export var second_jump_window := 1.25     ## s after the hold ends (RL 1.25 s -> 1.45 s with full hold)
@export var sticky_off_after_jump := 0.05  ## s sticky force is suppressed after a jump (RL 3 ticks)

@export_group("Dodge / flip")
@export var dodge_deadzone := 0.5          ## stick magnitude that turns the second jump into a dodge (RL default 0.5-0.7)
@export var dodge_impulse := 14.0          ## m/s horizontal, in stick direction (RL 500 uu/s x scale, trimmed)
@export var dodge_back_mult := 1.07        ## RL backflips are ~533 vs 500 uu/s
@export var dodge_spin := 5.5              ## rad/s flip rotation (RL max angular velocity 5.5 rad/s)
@export var dodge_time := 0.65             ## s the flip owns the car's rotation (RL 0.65 s)
@export var dodge_zcancel_start := 0.15    ## s before vertical speed is damped (RL 18 ticks)
@export var dodge_zcancel_tick120 := 0.65  ## vertical speed kept per 120 Hz tick once damping starts (RL 35%/tick)

@export_group("Air control")
## RL angular accelerations (rad/s^2) and damping (1/s). Pitch/yaw damping switches off at full
## input, roll damping is always on (samuelpmish/RLUtilities aerial_control notes).
@export var air_pitch_accel := 12.46
@export var air_yaw_accel := 9.11
@export var air_roll_accel := 38.34
@export var air_pitch_damp := 2.80
@export var air_yaw_damp := 1.89
@export var air_roll_damp := 4.47
@export var air_max_spin := 5.5            ## rad/s
@export var air_throttle_accel := 2.0      ## m/s^2 (RL 66.7 uu/s^2: throttle works a little in the air)
@export var air_boost_mult := 1.067        ## RL air boost 1058 vs ground 992 uu/s^2

@export_group("Landing and recovery")
@export var land_assist_range := 3.2       ## m below the car where the auto-land assist kicks in
@export var land_assist_max_deg := 100.0   ## won't fight a car further off than this (that's a turtle)
@export var land_assist_rate := 7.0        ## 1/s rotation correction toward the surface normal
@export var recover_lift := 6.5            ## m/s up on a one-tap turtle recovery
@export var recover_spin := 7.5            ## rad/s roll that turns the car back onto its wheels
@export var auto_recover_s := 1.5          ## bots: s stuck on the roof/side before the car rights itself
@export var player_auto_recover_s := 3.0   ## player: longer, because one tap of jump does it now
