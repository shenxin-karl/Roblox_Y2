extends RefCounted
const SimulatorConfig := preload("res://SimulatorConfig.gd")
const Rules = preload("res://Rules.gd")

func create(c: SimulatorConfig) -> Dictionary:
	var slots := []
	for i in int(c.get_entry("slotUnlockCurve").input.max):
		slots.append({"unlocked":i<c.get_number("initialUnlockedSlotCount"),"weapon":null,"cash":0})
	return {"version":7,"view":{"position":[0,0,-16],"yaw":0,"camera":"third-person","cartX":-3.2,"cartZ":14},
		"nextItemId":1,"ores":[],"carriedOre":null,"droppedOres":[],"openedThrough":1,"speedLevel":c.get_entry("speedUpgradeCurves").input.min,
		"mines":Rules.mines(c),"mineRefreshAt":Time.get_unix_time_from_system()*1000+c.get_number("miningRefreshInterval")*1000,
		"strengthLevel":c.get_entry("strengthUpgradeCurves").input.min,"forgingLevel":c.get_entry("forgingUpgradeCurves").input.min,
		"smelting":null,"blanks":[],"forging":null,"forged":null,"weapons":[],
		"slots":slots,"incomeLevel":c.get_entry("incomeUpgradeCurves").input.min,"coins":c.get_number("initialCoins")}
