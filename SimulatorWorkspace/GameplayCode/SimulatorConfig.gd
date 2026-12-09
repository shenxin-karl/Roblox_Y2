extends RefCounted

const System := preload("res://SimulatorSystem.gd")

var _entries: Dictionary


func _init(data: Dictionary) -> void:
	_entries = data.duplicate(true)


func has(key: String) -> bool:
	return _entries.has(key)


func get_entry(key: String) -> Variant:
	var entry: Variant = _entries.get(key)
	return entry.duplicate(true) if entry is Dictionary or entry is Array else entry


func get_number(key: String, fallback: float = 0.0) -> float:
	var entry: Variant = _entries.get(key)
	if entry is Dictionary and entry.get("kind") == "number":
		entry = entry.get("value")
	if (entry is float or entry is int) and is_finite(float(entry)):
		return float(entry)
	return fallback


func sample_curve(key: String, x: Variant) -> Variant:
	return System.sample_curve(_entries.get(key), x, _entries, [key])


func sample_curve_group(key: String, x: Variant) -> Variant:
	return System.sample_curve_group(_entries.get(key), x)


func sample_curve_group_column(key: String, column: String, x: Variant) -> Variant:
	return System.sample_curve_group_column(_entries.get(key), column, x)


func sample_curve_group_column_formula(key: String, column: String, x: Variant) -> Variant:
	return System.sample_curve_group_column_formula(_entries.get(key), column, x)


func build_lottery_curve_distribution(key: String) -> Variant:
	return System.build_lottery_curve_distribution(_entries.get(key))


func sample_lottery_curve_probability(key: String, prize_id: Variant) -> Variant:
	return System.sample_lottery_curve_probability(_entries.get(key), prize_id)


func sample_lottery_curve_prize(key: String, random_float_01: Callable) -> Variant:
	return System.sample_lottery_curve_prize(_entries.get(key), random_float_01)
