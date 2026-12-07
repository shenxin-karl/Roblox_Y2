extends RefCounted
const Rules = preload("res://Rules.gd")

func commands(c: Dictionary) -> Array:
	return [{"id":"setStrengthLevel","label":"设置矿车力量等级","params":{"level":{"label":"等级","defaultValue":Rules.curve(c.mineGateCurves,"requiredStrength",c.mineGateCurves.input.max)}}}]

func execute(id: String, params: Dictionary, state, c: Dictionary) -> String:
	var level = params.get("level")
	if id != "setStrengthLevel" or typeof(level) not in [TYPE_INT,TYPE_FLOAT] or level != floor(level) or level < 0 or level > c.strengthUpgradeCurves.input.max:
		return "力量等级超出范围。"
	state.data.strengthLevel = int(level)
	return ""
