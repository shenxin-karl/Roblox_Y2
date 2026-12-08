extends RefCounted
const SimulatorConfig := preload("res://SimulatorConfig.gd")
const SimulatorSystem := preload("res://SimulatorSystem.gd")

const SIZE_BANDS = [0.55, 0.83, 0.95, 1.0]

static func size_band(pointer: float) -> int:
	for i in SIZE_BANDS.size() - 1:
		if pointer < SIZE_BANDS[i]: return i
	return SIZE_BANDS.size() - 1

static func forge_limits(config: SimulatorConfig, work: Dictionary) -> Dictionary:
	var level: int = work.forgeLevel
	var blank_stage := ceili(work.blank.stage / 2.0)
	var matched: Dictionary = config.sample_curve_group("forgeQualityCurves", mini(level, blank_stage)).values
	var cap: int = config.sample_curve_group_column("forgeQualityCurves", "qualityCap", level)
	if blank_stage < level:
		cap = mini(cap, matched.expectedMax)
	return {"cap": cap, "luckyStop": int(matched.expectedMin)}

static func forge_rates(config: SimulatorConfig, work: Dictionary, lucky_stop: int) -> Dictionary:
	var base: Dictionary = config.sample_curve_group("forgeHammerCurves", work.quality).values
	var blank_level: int = work.blank.stage
	var recommended_max: int = 2 * work.forgeLevel
	var below := maxi(0, recommended_max - 1 - blank_level)
	var above := maxi(0, blank_level - recommended_max)
	var success: float = base.success - below * config.get_number("forgeLowBlankPenalty") + above * config.get_number("forgeHighBlankBonus")
	success = clampf(success, 0, 100 - base.unchanged - base.destroy)
	var lucky := config.get_number("forgeLuckyChance") if work.quality < lucky_stop else 0.0
	var ordinary := 1.0 - lucky / 100.0
	return {
		"lucky": lucky,
		"success": ordinary * success,
		"unchanged": ordinary * base.unchanged,
		"destroy": ordinary * base.destroy,
		"broken": ordinary * maxf(0, 100 - success - base.unchanged - base.destroy),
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

static func gate_z(stage: int) -> float:
	return 28.0 + (stage - 1) * 36

static func gaps(count: int, speed: float) -> Array:
	var result := []
	var next := gate_z(1) + 0.6 + speed * 0.35
	for stage in range(1,count+1):
		var gate := gate_z(stage)
		for interval in [Vector2(4.8,9.8),Vector2(22,28)]:
			var center := maxf(gate+interval.x,next)
			if center > gate+interval.y: continue
			result.append({"lane":[1,2,0][result.size()%3],"start":center-2.2,"end":center+2.2})
			next = center + speed*2.65
	return result
