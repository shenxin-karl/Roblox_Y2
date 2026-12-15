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
	var level := int(work.forgeLevel)
	var mine := int(work.blank.stage)
	var stage := ceili(mine / 2.0)
	var blank := forge_limits(config, stage)
	var threshold := mini(blank.start, maxi(1, quality_base))
	var quality := int(work.quality)
	if quality < threshold:
		var lucky := 0.0 if work.get("hammered", true) else config.get_number("luckyFirstStrikePercent")
		var row: Dictionary = config.sample_curve_group("forgeMultiCurves", mini(level, 5)).values
		var gains := {}
		for gain in [2, 4, 6, 8, 10]:
			if quality + gain >= threshold: break
			gains[gain] = (100 - lucky) * row["gain%d" % gain] / 100.0
		return {"success":100, "lucky":lucky, "gains":gains, "threshold":threshold,
			"unchanged":0, "destroy":0, "broken":0}

	# 按冲档起点到最后一锤的进度插值，旧矿的冲档区间可能更长。
	var last_quality: int = forge_limits(config, level).cap - 1
	var last_step: int = config.get_entry("forgeHammerCurves").input.max
	var risk_step := float(quality - threshold) * last_step / (last_quality - threshold)
	var step := maxi(0, quality - quality_base)
	var base: Dictionary = config.sample_curve_group("forgeHammerCurves", step).values
	var low: float = config.sample_curve_group_column("forgeHammerCurves", "destroy", floori(risk_step))
	var high: float = config.sample_curve_group_column("forgeHammerCurves", "destroy", ceili(risk_step))
	var destroy := lerpf(low, high, risk_step - floorf(risk_step))
	var reference := mini(mine, 2 * level)
	var center := mini(blank.base, quality_base) + config.get_number("forgeOddGain" if reference % 2 else "forgeEvenGain")
	var weight: float = config.sample_curve("forgeRateCurve", clampf(quality - center, -3, 2))
	var rate: float = weight * (100 - base.unchanged) / 100.0
	if quality + 1 > blank.cap:
		rate = maxf(config.get_number("forgeOverMin"), rate * pow(config.get_number("forgeDecay") / 100, level - stage))
	else:
		var bonus := config.get_number("forgeBlankBonus")
		if stage >= level:
			bonus = clampf((mine - 2 * level) * bonus, 0, config.get_number("forgeBonusCap"))
		rate = maxf(config.get_number("forgeMinSuccess"), rate + bonus)
	var available: float = 100 - base.unchanged - destroy
	var adjusted := minf(rate, available - config.get_number("forgeMinBroken"))
	var success := minf(config.get_number("forgeMaxSuccess"), adjusted)
	return {"success":success, "lucky":0, "gains":{}, "unchanged":base.unchanged + (adjusted - success),
		"destroy":destroy, "broken":available - adjusted}

static func lucky_offset(config: SimulatorConfig) -> int:
	var first := int(config.get_number("luckyForgeMinQualityOffset"))
	var last := int(config.get_number("luckyForgeMaxQualityOffset"))
	var weights := PackedFloat32Array()
	for offset in range(first, last + 1):
		weights.append(config.sample_curve("luckyForgeOffsetWeightCurve", offset))
	return first + RandomNumberGenerator.new().rand_weighted(weights)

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

# 价格按配置缓存，矿区门槛不参与分档。
static var _price_config: SimulatorConfig
static var _strength_prices: PackedFloat64Array

static func strength_upgrade_cost(config: SimulatorConfig, level: int) -> float:
	var limits: Dictionary = config.get_entry("strengthUpgradeCurves").input
	if config != _price_config:
		var curve: Dictionary = config.get_entry("strengthUpgradePriceCurve").input
		var totals := PackedFloat64Array()
		for tier in range(int(curve.min), int(curve.max) + 1):
			totals.append(config.sample_curve("strengthUpgradePriceCurve", tier))
		_strength_prices = _build_prices(totals, int(limits.max - limits.min))
		_price_config = config
	if _strength_prices.is_empty():
		return INF
	return _strength_prices[level - int(limits.min)]

static func _build_prices(totals: PackedFloat64Array, count: int) -> PackedFloat64Array:
	if count <= 0 or count % totals.size() != 0:
		push_error("力量升级次数须能等分到各档")
		return PackedFloat64Array()
	var n := int(count / float(totals.size()))
	var units := PackedFloat64Array()
	var extras := PackedFloat64Array()
	var means := PackedFloat64Array()
	var x := PackedFloat64Array()
	for total in totals:
		if not is_finite(total) or total <= 0 or total != floorf(total):
			push_error("力量预算须为正整数")
			return PackedFloat64Array()
		var unit := 1.0
		while total / unit >= 9007199254740992.0:
			unit *= 2.0
		units.append(unit)
		extras.append(total / unit - n * (n + 1) * 0.5)
		var mean := log(total / n)
		means.append(mean)
		for j in n:
			x.append(mean)

	# 与数值模拟一致，最小化相邻对数涨幅之差并逐档修正预算。
	var y := x.duplicate()
	var z := x.duplicate()
	var weights := x.duplicate()
	for step in mini(12000, 6 * n * n + 100):
		for i in count:
			z[i] = y[i]
		for i in range(1, count - 1):
			var d := (y[i-1] - 2*y[i] + y[i+1]) / 16
			z[i-1] -= d
			z[i] += 2*d
			z[i+1] -= d
		for i in range(1, count):
			var diff := (z[i-1] + log(1.0 + exp(-z[i-1])) - z[i]) / 2
			if diff > 0:
				z[i-1] -= diff
				z[i] += diff
		for k in totals.size():
			var mean := means[k]
			var limit := mean + log(n)
			var sum := 0.0
			var squares := 0.0
			for i in range(k*n, (k+1)*n):
				z[i] = clampf(z[i], 0, limit)
				var w := exp(z[i] - mean)
				weights[i] = w
				sum += w
				squares += w*w
			var error := log(sum / n)
			for i in range(k*n, (k+1)*n):
				z[i] -= error * weights[i] * sum / squares
		var momentum := minf(0.99, step / (step + 3.0))
		for i in count:
			y[i] = z[i] + momentum * (z[i] - x[i])
		var swap := x
		x = z
		z = swap

	# 按各档可精确表示的单位结算，给下一档首笔保留空间。
	var prices := PackedFloat64Array()
	var last := 0.0
	for k in totals.size():
		var unit := units[k]
		var grid := pow(2.0, maxf(0, floorf(means[k] / log(2.0)) - 28))
		var left := extras[k]
		var cap := left
		if k + 1 < totals.size():
			cap = ceilf((floorf(extras[k+1] / n) + 1) * units[k+1] / unit) - 1 - n
		var q := floorf(last / unit)
		if q > floorf(left / n) or cap < ceilf(left / n):
			push_error("力量预算无法递增，检查第 %d 档及相邻档" % (k+1))
			return PackedFloat64Array()
		for j in range(1, n+1):
			var m := n - j + 1
			var target := roundf(exp(x[k*n+j-1]) / grid) * grid / unit - j
			q = maxf(maxf(q, left - (m-1)*cap), minf(target, floorf(left / m)))
			last = (j + q) * unit
			prices.append(last)
			left -= q
	return prices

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
