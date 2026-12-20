extends Resource

@export_group("Run")
@export_range(0, 2147483647) var run_seed := 723

@export_group("Conveyor")
## Back-to-front depth across the belt in metres.
@export_range(1, 50) var belt_width := 12.0
## Left-to-right travel distance in metres. Divide by belt speed for transit time.
@export_range(1, 80) var belt_length := 18.0
@export_range(0.25, 12) var belt_speed := 2.45
@export_range(0.1, 4) var spawn_interval := 0.72
@export_range(0, 1) var cluster_chance := 0.55
@export_subgroup("Fallback weights (use Encounters for normal play)")
@export_range(0, 100) var bird_weight := 40
@export_range(0, 100) var donkey_weight := 47
@export_range(0, 100) var turtle_weight := 13

@export_group("Bat")
@export_range(0.05, 3, 0.001) var swing_interval := 0.65 / 1.15
@export_range(0.01, 1) var tracking_response := 0.12
@export_range(0.1, 8) var impact_radius := 2.15
@export_range(0.1, 30) var max_damage := 3.0
@export_range(0.01, 1) var edge_fraction := 0.20
@export_range(0.25, 10) var power := 1.0

@export_group("Piñatas")
# Historical standalone fixtures only. Gameplay reads Catalogue > Actors.
@export_storage var bird_hp := 0.5
@export_storage var donkey_hp := 4.0
@export_storage var turtle_hp := 6.0
@export_range(0, 1) var spawn_health_exponent := 0.5

@export_group("Feedback")
@export var candy_count := Vector2i(15, 30)
@export var candy_lifetime := Vector2(1.0, 2.0)
@export_range(0, 1) var shake_limit_m := 0.15
@export_range(0, 1) var shake_m_per_excess := 0.035
@export_range(0.01, 1) var shake_duration := 0.16
@export_range(0, 1) var at_risk_fraction := 0.10

func damage_at(distance_m: float) -> float:
	if distance_m > impact_radius or distance_m < 0:
		return 0.0
	return max_damage * power * lerpf(1.0, edge_fraction, distance_m / impact_radius)

func spawn_health(base_hp: float) -> float:
	return base_hp * pow(power, spawn_health_exponent)
