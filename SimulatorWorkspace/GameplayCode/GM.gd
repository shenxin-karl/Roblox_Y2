extends RefCounted
const SimulatorConfig := preload("res://SimulatorConfig.gd")

func commands(c: SimulatorConfig) -> Array:
	return [
		{"id":"setStrengthLevel","label":"设置矿车力量等级","params":{"level":{"label":"等级","defaultValue":c.sample_curve_group_column("mineGateCurves","requiredStrength",c.get_entry("mineGateCurves").input.max)}}},
		{"id":"setFreeUpgrades","label":"免费升级","params":{"enabled":{"label":"启用","defaultValue":true}}},
	]

func execute(id: String, params: Dictionary, state, c: SimulatorConfig) -> String:
	if id == "setFreeUpgrades":
		if not params.get("enabled") is bool: return "请选择是否启用免费升级。"
		state.data.freeUpgrades = params.enabled
		return ""
	var level = params.get("level")
	var limits: Dictionary = c.get_entry("strengthUpgradeCurves").input
	if id != "setStrengthLevel" or typeof(level) not in [TYPE_INT,TYPE_FLOAT] or level != floor(level) or level < limits.min or level > limits.max:
		return "力量等级超出范围。"
	state.data.strengthLevel = int(level)
	return ""
