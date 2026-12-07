extends RefCounted
const SimulatorConfig := preload("res://SimulatorConfig.gd")
const SimulatorSystem := preload("res://SimulatorSystem.gd")

const SIZE_BANDS = [0.55, 0.83, 0.95, 1.0]

static func size_band(pointer: float) -> int:
	for i in SIZE_BANDS.size() - 1:
		if pointer < SIZE_BANDS[i]: return i
	return SIZE_BANDS.size() - 1

static func forge_quality(work: Dictionary) -> int:
	return maxi(1, work.get("legacyOffset", 4 * work.forgeUpgradeLevel) + work.forgeStep)

static func forge_rates(work: Dictionary) -> Array[float]:
	var i := int(work.forgeStep)
	var success: float = [95,85,80,75,65,55,30,12][i]
	var unchanged: float = [5,12,15,18,25,10,15,20][i]
	var destroy: float = [0,0,0,0,0,3,7,10][i]
	if i >= 4:
		var diff := clampf(work.get("legacyDifference", work.blank.stage - (2 * work.forgeUpgradeLevel + 1)), -10, 10)
		success = minf(success * (1 + 0.2 * diff), 100 - unchanged - destroy) if diff > 0 else success * (1 + 0.05 * diff)
	return [success, unchanged, maxf(0, 100 - success - unchanged - destroy), destroy]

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
