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

# 以上一档末价为基底，用曲线权重分配每级涨价。
static func strength_upgrade_cost(config: SimulatorConfig, level: int) -> float:
	var target_stage := 2
	while level >= config.sample_curve_group_column("mineGateCurves", "requiredStrength", target_stage):
		target_stage += 2
	var interval_size := 15
	var interval_weights: Array[float] = []
	for offset in range(interval_size):
		interval_weights.append(maxf(0.0, config.sample_curve("strengthUpgradeWeightCurve", offset)))
	var price := 0.0
	var start: int = config.get_entry("strengthUpgradeCurves").input.min
	for stage in range(2, target_stage + 1, 2):
		var end: int = config.sample_curve_group_column("mineGateCurves", "requiredStrength", stage)
		var total: float = config.sample_curve("strengthUpgradePriceCurve", stage >> 1)
		var steps := end - start
		var base_price := price if price * steps <= total else 0.0
		var remaining := total - base_price * steps
		var priced_level := level if stage == target_stage else end - 1
		var accumulated_weight := 0.0
		var weight_total := 0.0
		var weight_before := 0.0
		var current_weight := 0.0
		for from_level in range(start, end):
			accumulated_weight += interval_weights[from_level % interval_size]
			weight_total += accumulated_weight
			if from_level < priced_level: weight_before += accumulated_weight
			if from_level == priced_level: current_weight = accumulated_weight
		if weight_total == 0.0:
			weight_total = steps
			weight_before = priced_level - start
			current_weight = 1.0
		price = base_price + roundf(remaining * ((weight_before + current_weight) / weight_total)) - roundf(remaining * (weight_before / weight_total))
		start = end
	return price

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
