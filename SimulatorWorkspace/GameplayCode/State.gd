extends RefCounted
const Rules = preload("res://Rules.gd")
var data: Dictionary
var config: Dictionary

func restore(saved: Variant) -> bool:
	if not saved is Dictionary or saved.get("version") != 7: return false
	for key in data:
		if not saved.has(key): return false
		if data[key] is Array and not saved[key] is Array: return false
		if typeof(data[key]) in [TYPE_INT,TYPE_FLOAT] and typeof(saved[key]) not in [TYPE_INT,TYPE_FLOAT]: return false
	if saved.slots.size()!=30 or not saved.view is Dictionary: return false
	if not saved.view.get("position") is Array or saved.view.position.size()!=3: return false
	if not saved.view.has_all(["yaw","camera"]) or saved.openedThrough<1 or saved.openedThrough>saved.mines.size(): return false
	if saved.mines.size()!=data.mines.size(): return false
	for i in saved.mines.size():
		if not saved.mines[i] is Array or saved.mines[i].size()!=data.mines[i].size(): return false
		for spot in saved.mines[i]:
			if not spot is Dictionary or not (spot.has("refillAt") or spot.has("mutation") and spot.mutation>=0 and spot.mutation<8): return false
	for slot in saved.slots:
		if not slot is Dictionary or not slot.has_all(["weapon","unlocked","cash"]): return false
		if slot.weapon!=null and not valid_item(slot.weapon,["size","quality","level"]): return false
	for item in saved.ores:
		if not valid_item(item,[]): return false
	for item in saved.blanks:
		if not valid_item(item,["size"]): return false
	for item in saved.weapons:
		if not valid_item(item,["size","quality","level"]): return false
	data = saved.duplicate(true)
	return true

func valid_item(item: Variant, fields: Array) -> bool:
	return item is Dictionary and item.has_all(["id","stage","mutation"]+fields)

func hit(stage: int, index: int) -> void:
	var spot: Dictionary = data.mines[stage-1][index]
	if data.carriedOre or not spot.has("mutation") or stage > data.openedThrough: return
	var strength := Rules.curve(config.mineGateCurves,"requiredStrength",stage)
	if strength > data.strengthLevel: return
	spot.health = spot.get("health",Rules.curve(config.mineGateCurves,"oreHealth",stage)) - strength - 1
	if spot.health <= 0:
		data.carriedOre = {"id":data.nextItemId,"stage":stage,"mutation":spot.mutation}
		data.nextItemId += 1
		data.mines[stage-1][index] = {"refillAt":Time.get_unix_time_from_system()*1000+config.mineRefillSeconds.value*1000}

func smelt(index: int) -> void:
	if not data.smelting:
		if index >= 0 and index < data.ores.size():
			data.smelting = {"ore":data.ores.pop_at(index),"pointer":randf(),"direction":1,"result":null}
	elif not data.smelting.result:
		var job: Dictionary = data.smelting
		var low := 100 if job.pointer < 0.55 else (150 if job.pointer < 0.83 else (200 if job.pointer < 0.95 else 250))
		job.result = job.ore.duplicate()
		job.result.size = randi_range(low,300 if low==250 else low+49)
	else:
		data.blanks.append(data.smelting.result)
		data.smelting = null

func forge(index: int) -> void:
	if data.forged:
		data.weapons.append(data.forged)
		data.forged = null
	elif not data.forging and index >= 0 and index < data.blanks.size():
		data.forging = {"blank":data.blanks.pop_at(index),"forgeUpgradeLevel":data.forgingLevel-1,"forgeStep":0}

func finish(broken := false) -> void:
	var f = data.forging
	if not f: return
	var weapon: Dictionary = f.blank.duplicate()
	weapon.merge({"quality":maxi(1,f.get("legacyOffset",4*f.forgeUpgradeLevel)+f.forgeStep),"level":1,"broken":broken})
	data.forged = weapon
	data.forging = null

func hammer() -> String:
	var f = data.forging
	if not f: return ""
	var i := int(f.forgeStep)
	var success: float = [95,85,80,75,65,55,30,12][i]
	var unchanged: float = [5,12,15,18,25,10,15,20][i]
	var destroy: float = [0,0,0,0,0,3,7,10][i]
	if i>=4:
		var diff := clampf(f.get("legacyDifference",f.blank.stage-(2*f.forgeUpgradeLevel+1)),-10,10)
		success = minf(success*(1+0.2*diff),100-unchanged-destroy) if diff>0 else success*(1+0.05*diff)
	var roll := randf()*100
	if roll < success:
		f.forgeStep += 1
		if f.forgeStep==8: finish()
		return "forge-success"
	if roll < success+unchanged: return "hammer"
	if roll < 100-destroy:
		finish(true)
		return "forge-damage"
	data.forging = null
	return "forge-break"

func income(w: Dictionary) -> float:
	return Rules.sample(config.swordQualityIncomeCurve.formula,w.quality) * Rules.curve(config.mutationCurves,"incomeMultiplier",w.mutation+1) * (1+(w.size-100)/400.0) * Rules.curve(config.swordUpgradeCurves,"levelMultiplier",w.level) * Rules.curve(config.incomeUpgradeCurves,"effect",data.incomeLevel) * Rules.curve(config.paidMultiplierCurves,"multiplier",config.initialPaidMultiplierTier.value)

func pay(cost: float) -> bool:
	if not is_finite(cost) or cost < 0 or cost > data.coins: return false
	data.coins -= cost
	return true

func upgrade_player(kind: String) -> void:
	var key := kind+"Level"
	var level: int = data[key]
	var group: Dictionary = config[kind+"UpgradeCurves"]
	var limit: int = group.input.max
	if kind in ["speed","forging"]:
		limit = mini(limit,mini(config.forgingUpgradeCurves.input.max,1+floori((config.swordQualityIncomeCurve.input.get("max",100000)-8)/4.0)))
	if level >= limit: return
	var cost := roundf(Rules.curve(config.forgingUpgradeCurves,"upgradeCost",maxi(1,level))/2.0) if kind=="speed" else Rules.curve(group,"upgradeCost",level+1 if kind=="strength" else level)
	if pay(cost): data[key] += 1

func upgrade_weapon(w: Dictionary, all: bool) -> void:
	while w.level < config.swordUpgradeCurves.input.get("max",INF):
		var cost := maxf(1,floorf(Rules.sample(config.swordQualityIncomeCurve.formula,w.quality)*Rules.curve(config.swordUpgradeCurves,"upgradeCost",w.level)))
		if not pay(cost): break
		w.level += 1
		if not all: break

func tick(dt: float) -> void:
	var job = data.smelting
	if job and not job.result:
		var phase := fmod((job.pointer if job.direction==1 else 2-job.pointer)+dt/2,2.0)
		job.direction = 1 if phase<1 else -1
		job.pointer = phase if phase<=1 else 2-phase
	for slot in data.slots:
		if slot.weapon: slot.cash += income(slot.weapon)*dt
	var now := Time.get_unix_time_from_system()*1000
	if now >= data.mineRefreshAt:
		data.mines = Rules.mines(config)
		var period: float = config.miningRefreshInterval.value*1000
		data.mineRefreshAt += (floor((now-data.mineRefreshAt)/period)+1)*period
	else:
		for stage in mini(data.openedThrough,data.mines.size()):
			var spots: Array = data.mines[stage]
			for i in spots.size():
				if spots[i].get("refillAt",INF)<=now: spots[i]={"mutation":0}
