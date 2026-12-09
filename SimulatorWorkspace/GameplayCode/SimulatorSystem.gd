extends RefCounted

const NUMBER_UNITS := [[1e36, "涧"], [1e32, "沟"], [1e28, "穰"], [1e24, "秭"],
	[1e20, "垓"], [1e16, "京"], [1e12, "兆"], [1e8, "亿"], [1e4, "万"]]


static func number_to_text(value: Variant = null) -> String:
	var number := float(value) if _finite(value) else 0.0
	for unit in NUMBER_UNITS:
		if absf(number) >= unit[0]:
			return _fixed_two(number / unit[0]) + unit[1]
	return _fixed_two(number)


static func format_number_unit(value: Variant = null) -> String:
	return number_to_text(value)


static func sample_curve(curve: Variant, x: Variant, entries: Dictionary = {}, path: Array = []) -> Variant:
	if not curve is Dictionary or curve.get("kind") != "curve":
		return _error("Curve.kind 必须是 curve。")
	var input: Variant = curve.get("input")
	if not input is Dictionary or not input.get("key") is String or input.key.strip_edges().is_empty():
		return _error("Curve.input.key 必须是非空字符串。")
	var normalized: Variant = _normalize_input(x, input)
	if normalized == null:
		return null
	var formula: Variant = curve.get("formula")
	if formula is Dictionary and formula.get("kind") == "Reference":
		return _sample_curve_reference(formula, normalized, entries, path)
	return _evaluate(formula, normalized)


static func _sample_curve_reference(formula: Dictionary, x: Variant, entries: Dictionary, path: Array) -> Variant:
	var source: Variant = formula.get("source")
	if not source is Dictionary or not source.get("configKey") is String:
		return _error("Reference.source 必须指定来源曲线键。")
	var key: String = source.configKey
	if key in path:
		return _error("曲线引用形成循环：%s" % str(path + [key]))
	var curve: Variant = entries.get(key)
	if not curve is Dictionary or not curve.get("input") is Dictionary:
		return _error("Reference 来源曲线不存在或无效：%s" % key)
	var mapping: Variant = formula.get("sampleAt")
	var level: Variant = x if mapping == null else mapping.get(str(int(x))) if mapping is Dictionary else null
	if not _integer(level):
		return _error("Reference.sampleAt 缺少等级 %s 的有效映射。" % x)
	var input: Dictionary = curve.input
	if not input.has("min") and not input.has("max") and level < 0:
		return _error("Reference 的取价等级 %s 超出来源 %s 的范围。" % [level, key])
	var value: Variant
	if curve.get("kind") == "curve" and not source.has("columnKey"):
		value = sample_curve(curve, level, entries, path + [key])
	elif curve.get("kind") == "curveGroup" and source.get("columnKey") is String:
		value = sample_curve_group_column(curve, source.columnKey, level)
	else:
		return _error("Reference 来源曲线类型或列无效：%s" % key)
	if value == null:
		return null
	var multiply: Variant = formula.get("multiply", 1)
	var divide: Variant = formula.get("divide", 1)
	var offset: Variant = formula.get("offset", 0)
	if not _finite(multiply) or not _finite(divide) or not _finite(offset) or divide == 0 or (formula.has("divide") and formula.has("multiply")):
		return _error("Reference 的倍率、除数或偏移无效。")
	return _rounded(float(value) * float(multiply) / float(divide) + float(offset), formula.get("rounding", "none"))


static func sample_curve_formula(formula: Variant, x: Variant, options: Dictionary = {}) -> Variant:
	var normalized: Variant = _normalize_input(x, {"rounding": options.get("inputRounding", "none")})
	return null if normalized == null else _evaluate(formula, normalized)


static func sample_curve_group(group: Variant, x: Variant) -> Variant:
	var normalized: Variant = _group_input(group, x)
	if normalized == null:
		return null
	var values := {}
	for column in group.columns:
		if not column is Dictionary or not column.get("key") is String:
			return _error("CurveGroup 列必须包含 key。")
		var input: Variant = column.get("input", {})
		if not input is Dictionary:
			return _error("CurveGroup 列输入必须是对象。")
		var source: Variant = input.get("source", "groupInput")
		var formula: Variant = column.get("formula")
		var sample_input: Variant = normalized
		if source == "column":
			var key: Variant = input.get("key")
			if not values.has(key):
				return _error("CurveGroup 列 %s 只能依赖存在的前置列。" % column.key)
			sample_input = values[key]
		elif source != "groupInput":
			return _error("CurveGroup 列输入来源无效。")
		var result: Variant
		if formula is Dictionary and formula.get("kind") == "LotteryProbability":
			result = sample_lottery_curve_probability(formula.get("distribution"), sample_input)
		elif source == "column":
			result = sample_curve_formula(formula, sample_input, {"inputRounding": group.input.get("rounding", "none")})
		else:
			result = _evaluate(formula, sample_input)
		if result == null:
			return null
		values[column.key] = result
	return {"x": normalized, "values": values}


static func sample_curve_group_column(group: Variant, column_key: String, x: Variant) -> Variant:
	var result: Variant = sample_curve_group(group, x)
	if result == null:
		return null
	if not result.values.has(column_key):
		return _error("CurveGroup 未找到列：%s" % column_key)
	return result.values[column_key]


static func sample_curve_group_column_formula(group: Variant, column_key: String, x: Variant) -> Variant:
	var normalized: Variant = _group_input(group, x)
	if normalized == null:
		return null
	for column in group.columns:
		if column is Dictionary and column.get("key") == column_key:
			var formula: Variant = column.get("formula")
			if formula is Dictionary and formula.get("kind") == "LotteryProbability":
				return sample_lottery_curve_probability(formula.get("distribution"), normalized)
			return _evaluate(formula, normalized)
	return _error("CurveGroup 未找到列：%s" % column_key)


static func build_lottery_curve_distribution(curve: Variant) -> Variant:
	var distribution: Variant = curve
	if curve is Dictionary and curve.get("kind") == "lottery":
		distribution = curve.get("distribution")
	if not distribution is Dictionary or distribution.get("kind") != "GeometricDecay":
		return _error("LotteryCurve.distribution 必须是 GeometricDecay。")
	var count: Variant = distribution.get("prizeCount")
	var ratio: Variant = distribution.get("r")
	if not _integer(count) or count < 1:
		return _error("LotteryCurve.distribution.prizeCount 必须是正整数。")
	if not _finite(ratio) or ratio <= 0 or ratio > 1:
		return _error("LotteryCurve.distribution.r 必须大于 0 且小于等于 1。")
	var entries := []
	var total_weight := 0.0
	for index in range(int(count)):
		var weight := pow(float(ratio), index)
		entries.append({"prizeId": index + 1, "probability": weight})
		total_weight += weight
	for entry in entries:
		entry.probability /= total_weight
	return entries


static func sample_lottery_curve_probability(curve: Variant, prize_id: Variant) -> Variant:
	var entries: Variant = build_lottery_curve_distribution(curve)
	if entries == null:
		return null
	if not _integer(prize_id) or prize_id < 1 or prize_id > entries.size():
		return _error("LotteryCurve 输入奖品 ID 必须是 1..%s 的整数。" % entries.size())
	return entries[int(prize_id) - 1].probability


static func sample_lottery_curve_prize(curve: Variant, random_float_01: Callable) -> Variant:
	var entries: Variant = build_lottery_curve_distribution(curve)
	if entries == null:
		return null
	var roll: Variant = random_float_01.call() if random_float_01.is_valid() else null
	if not _finite(roll) or roll < 0 or roll > 1:
		return _error("抽奖随机函数必须返回 [0, 1] 内的有限数字。")
	var cumulative := 0.0
	for entry in entries:
		cumulative += entry.probability
		if roll < cumulative:
			return entry.prizeId
	return entries.back().prizeId


static func _fixed_two(value: float) -> String:
	if absf(value) >= 1e21:
		return String.num_scientific(value)
	var absolute := absf(value)
	var whole := floorf(absolute)
	var fraction := absolute - whole
	var scaled := fraction * 100.0
	var cents := floori(scaled)
	var midpoint := cents + 0.5
	if scaled == midpoint:
		# Compare the unrounded product to the midpoint using its two parts.
		var high := floorf(fraction * 65536.0) / 65536.0
		if (fraction - high) * 100.0 >= midpoint - high * 100.0:
			cents += 1
	elif scaled > midpoint:
		cents += 1
	return "%s%s.%02d" % ["-" if value < 0 else "", String.num(whole + (1 if cents == 100 else 0), 0), cents % 100]


static func _finite(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))


static func _integer(value: Variant) -> bool:
	return _finite(value) and floorf(float(value)) == float(value)


static func _error(message: String) -> Variant:
	push_error(message)
	return null


static func _rounded(value: float, mode: Variant) -> Variant:
	match mode:
		"none": return value
		"floor": return floorf(value)
		"ceil": return ceilf(value)
		"round":
			var lower := floorf(value)
			return lower + 1.0 if value - lower >= 0.5 else lower
	return _error("曲线取整仅支持 floor、ceil、round 或 none。")


static func _normalize_input(x: Variant, input: Dictionary) -> Variant:
	var minimum: Variant = input.get("min")
	var maximum: Variant = input.get("max")
	if (input.has("min") and not _integer(minimum)) or (input.has("max") and not _integer(maximum)):
		return _error("Curve.input.min 和 max 必须是有限整数。")
	if minimum != null and maximum != null and minimum > maximum:
		return _error("Curve.input.min 必须小于或等于 max。")
	if not _finite(x):
		return _error("Curve 输入必须是有限整数。")
	var value := float(x) if minimum != null or maximum != null else maxf(0.0, float(x))
	var normalized: Variant = _rounded(value, input.get("rounding", "none"))
	if normalized == null:
		return null
	if not _integer(normalized):
		return _error("Curve 输入取整后必须是有限整数。")
	if minimum != null and normalized < minimum:
		return _error("Curve.input.min: 输入 %s 小于下限 %s。" % [normalized, minimum])
	if maximum != null and normalized > maximum:
		return _error("Curve.input.max: 输入 %s 大于上限 %s。" % [normalized, maximum])
	return normalized


static func _group_input(group: Variant, x: Variant) -> Variant:
	if not group is Dictionary or group.get("kind") != "curveGroup":
		return _error("CurveGroup.kind 必须是 curveGroup。")
	if not group.get("columns") is Array or group.columns.is_empty():
		return _error("CurveGroup.columns 必须至少包含一列。")
	if not group.get("input") is Dictionary:
		return _error("CurveGroup.input 必须是对象。")
	return _normalize_input(x, group.input)


static func _evaluate(formula: Variant, x: float) -> Variant:
	if not formula is Dictionary or formula.get("kind") not in ["Power", "BaseExp"]:
		return _error("Curve.formula.kind 必须是 Power 或 BaseExp。")
	if not _finite(formula.get("base")):
		return _error("Curve.formula.base 必须是有限数字。")
	var multiplier: Variant = _parameter(formula.get("multiplier"), x, "multiplier")
	var power: Variant = _parameter(formula.get("power"), x, "power")
	if multiplier == null or power == null:
		return null
	var factor := pow(float(power), x) if formula.kind == "BaseExp" else pow(x, float(power))
	return _rounded(formula.base + factor * multiplier, formula.get("rounding", "none"))


static func _parameter(parameter: Variant, x: float, field: String) -> Variant:
	if parameter is Dictionary and parameter.get("kind") == "constant" and _finite(parameter.get("value")):
		return float(parameter.value)
	if not parameter is Dictionary or parameter.get("kind") != "linear" or not parameter.get("ranges") is Array or parameter.ranges.is_empty():
		return _error("Curve.formula.%s 必须是有效的 constant 或 linear 参数。" % field)
	var previous: Variant = null
	var sampled: Variant = null
	for segment in parameter.ranges:
		if not segment is Dictionary or not _integer(segment.get("fromInput")) or not _integer(segment.get("toInput")) or not _finite(segment.get("fromValue")) or not _finite(segment.get("toValue")):
			return _error("Curve.formula.%s.ranges 包含无效边界或数值。" % field)
		if segment.fromInput > segment.toInput or (previous != null and segment.fromInput <= previous.toInput) or (segment.fromInput == segment.toInput and segment.fromValue != segment.toValue):
			return _error("Curve.formula.%s.ranges 必须递增且不重叠，单点范围的两端值必须相同。" % field)
		if sampled == null:
			if x < segment.fromInput:
				sampled = segment.fromValue if previous == null else previous.toValue
			elif x <= segment.toInput:
				var progress: float = 0.0 if segment.fromInput == segment.toInput else (x - segment.fromInput) / (segment.toInput - segment.fromInput)
				sampled = lerpf(segment.fromValue, segment.toValue, progress)
		previous = segment
	return float(previous.toValue if sampled == null else sampled)
