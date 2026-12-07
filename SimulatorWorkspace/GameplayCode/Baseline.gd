extends RefCounted
const Rules = preload("res://Rules.gd")

func create(c: Dictionary) -> Dictionary:
	var slots := []
	for i in 30: slots.append({"unlocked":i<c.initialUnlockedSlotCount.value,"weapon":null,"cash":0})
	return {"version":7,"view":{"position":[0,0,-16],"yaw":0,"camera":"third-person","cartX":-3.2,"cartZ":14},
		"nextItemId":1,"ores":[],"carriedOre":null,"droppedOres":[],"openedThrough":1,"speedLevel":0,
		"mines":Rules.mines(c),"mineRefreshAt":Time.get_unix_time_from_system()*1000+c.miningRefreshInterval.value*1000,
		"strengthLevel":0,"forgingLevel":1,"smelting":null,"blanks":[],"forging":null,"forged":null,"weapons":[],
		"slots":slots,"incomeLevel":1,"coins":0}
