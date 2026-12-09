extends RefCounted
const SimulatorConfig := preload("res://SimulatorConfig.gd")
const SimulatorSystem := preload("res://SimulatorSystem.gd")

const SIZE_BANDS = [0.55, 0.83, 0.95, 1.0]

static func size_band(pointer: float) -> int:
	for i in SIZE_BANDS.size() - 1:
		if pointer < SIZE_BANDS[i]: return i
	return SIZE_BANDS.size() - 1

static func forge_limits(config: SimulatorConfig, level: int) -> Dictionary:
	var values: Dictionary = config.sample_curve_group("forgeQualityCurves", level).values
	return {"base": int(values.qualityBase), "start": maxi(1, int(values.qualityBase)), "cap": int(values.qualityCap)}

static func forge_rates(config: SimulatorConfig, work: Dictionary, quality_base: int) -> Dictionary:
	var step := maxi(1, int(work.quality) - quality_base)
	var base: Dictionary = config.sample_curve_group("forgeHammerCurves", step).values
	var gap: int = 2 * work.forgeLevel - work.blank.stage
	var adjustment: float = config.sample_curve("forgeBlankAdjustmentCurve", gap)
	var success := clampf(base.success + adjustment, config.get_number("forgeMinSuccess"), 100 - base.unchanged - base.destroy)
	return {
		"success": success,
		"unchanged": base.unchanged,
		"destroy": base.destroy,
		"broken": 100 - success - base.unchanged - base.destroy,
	}

static func mines(config: SimulatorConfig) -> Array:
	var distribution: Dictionary = config.get_entry("mutationCurves").columns[0].formula.distribution
	var rng := RandomNumberGenerator.new()
	var result := []
	for i in int(config.get_entry("mineGateCurves").input.max):
		var spots := []
		for j in int(config.get_number("miningSpawnCount")):
			var prize_id: int = SimulatorSystem.sample_lottery_curve_prize(distribution, rng.randf)
			spots.append({"mutation":prize_id - 1})
		result.append(spots)
	return result

# Keep the existing 32-unit mine footprint for the design's 160-stud mine.
const TRACK_UNITS_PER_STUD := 0.2
const CART_BASE_Z := 14.0
const MINE_HALF_LENGTH := 16.0

static func gate_z(config: SimulatorConfig, stage: int) -> float:
	var distance: float = config.sample_curve_group_column("mineGateCurves", "stationDistance", stage)
	return CART_BASE_Z + distance * TRACK_UNITS_PER_STUD - MINE_HALF_LENGTH

static func cart_speed(config: SimulatorConfig, strength: int) -> float:
	return config.sample_curve_group_column("strengthUpgradeCurves", "cartSpeed", strength)

static func strength_upgrade_cost(config: SimulatorConfig, level: int) -> float:
	var stage := 2
	while level >= config.sample_curve_group_column("mineGateCurves", "requiredStrength", stage):
		stage += 2
	var tier := stage >> 1
	var start: int = config.get_entry("strengthUpgradeCurves").input.min if tier == 1 else config.sample_curve_group_column("mineGateCurves", "requiredStrength", stage - 2)
	var end: int = config.sample_curve_group_column("mineGateCurves", "requiredStrength", stage)
	var total: float = config.sample_curve_group_column("upgradePriceCurves", "strengthTotal", tier)
	var bought := level - start
	var steps := end - start
	return roundf(total * (bought + 1) / steps) - roundf(total * bought / steps)

static func gaps(gates: PackedFloat64Array, speed: float) -> Array:
	var result := []
	var next := gates[0] + 0.6 + speed * 0.35
	for gate in gates:
		for interval in [Vector2(4.8,9.8),Vector2(22,28)]:
			var center := maxf(gate+interval.x,next)
			if center > gate+interval.y: continue
			result.append({"lane":[1,2,0][result.size()%3],"start":center-2.2,"end":center+2.2})
			next = center + speed*2.65
	return result
