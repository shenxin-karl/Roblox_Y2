extends RefCounted
const SimulatorConfig := preload("res://SimulatorConfig.gd")
const SimulatorSystem := preload("res://SimulatorSystem.gd")
const Rules = preload("res://Rules.gd")
var data: Dictionary
var config: SimulatorConfig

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
	var strength: float = config.sample_curve_group_column("mineGateCurves","requiredStrength",stage)
	if strength > data.strengthLevel: return
	spot.health = spot.get("health",config.sample_curve_group_column("mineGateCurves","oreHealth",stage)) - strength - 1
	if spot.health <= 0:
		data.carriedOre = {"id":data.nextItemId,"stage":stage,"mutation":spot.mutation}
		data.nextItemId += 1
		data.mines[stage-1][index] = {"refillAt":Time.get_unix_time_from_system()*1000+config.get_number("mineRefillSeconds")*1000}

func smelt(index: int) -> void:
	if not data.smelting:
		if index >= 0 and index < data.ores.size():
			data.smelting = {"ore":data.ores.pop_at(index),"pointer":randf(),"direction":1,"result":null}
	elif not data.smelting.result:
		var job: Dictionary = data.smelting
		var low := 100 + 50 * Rules.size_band(job.pointer)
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
	weapon.merge({"quality":Rules.forge_quality(f),"level":1,"broken":broken})
	data.forged = weapon
	data.forging = null

func hammer() -> String:
	var f = data.forging
	if not f: return ""
	var rates := Rules.forge_rates(f)
	var roll := randf()*100
	if roll < rates[0]:
		f.forgeStep += 1
		if f.forgeStep==8: finish()
		return "forge-success"
	if roll < rates[0]+rates[1]: return "hammer"
	if roll < 100-rates[3]:
		finish(true)
		return "forge-damage"
	data.forging = null
	return "forge-break"

func weapon_quality_income(quality: int) -> float:
	# Saved weapons can exceed the current quality range. Keep evaluating the formula for them.
	return SimulatorSystem.sample_curve_formula(config.get_entry("swordQualityIncomeCurve").formula,quality)

func income(w: Dictionary) -> float:
	return weapon_quality_income(w.quality) * config.sample_curve_group_column("mutationCurves","incomeMultiplier",w.mutation+1) * (1+(w.size-100)/400.0) * config.sample_curve_group_column("swordUpgradeCurves","levelMultiplier",w.level) * config.sample_curve_group_column("incomeUpgradeCurves","effect",data.incomeLevel) * config.sample_curve_group_column("paidMultiplierCurves","multiplier",config.get_number("initialPaidMultiplierTier"))

func pay(cost: float) -> bool:
	if not is_finite(cost) or cost < 0 or cost > data.coins: return false
	data.coins -= cost
	return true

func player_upgrade_limit(kind: String) -> int:
	var group: Dictionary = config.get_entry(kind+"UpgradeCurves")
	var limit: int = group.input.max
	if kind in ["speed","forging"]:
		limit = mini(limit,mini(config.get_entry("forgingUpgradeCurves").input.max,1+floori((config.get_entry("swordQualityIncomeCurve").input.get("max",100000)-8)/4.0)))
	return limit

func player_upgrade_cost(kind: String) -> float:
	var level: int = data[kind+"Level"]
	if level >= player_upgrade_limit(kind): return INF
	if kind=="speed": return roundf(config.sample_curve_group_column("forgingUpgradeCurves","upgradeCost",maxi(1,level))/2.0)
	return config.sample_curve_group_column(kind+"UpgradeCurves","upgradeCost",level+1 if kind=="strength" else level)

func upgrade_player(kind: String) -> void:
	if pay(player_upgrade_cost(kind)): data[kind+"Level"] += 1

func weapon_upgrade_cost(w: Dictionary) -> float:
	if w.level >= config.get_entry("swordUpgradeCurves").input.get("max",INF): return INF
	return maxf(1,floorf(weapon_quality_income(w.quality)*config.sample_curve_group_column("swordUpgradeCurves","upgradeCost",w.level)))

func upgrade_weapon(w: Dictionary, all: bool) -> void:
	while pay(weapon_upgrade_cost(w)):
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
		var period: float = config.get_number("miningRefreshInterval")*1000
		data.mineRefreshAt += (floor((now-data.mineRefreshAt)/period)+1)*period
	else:
		for stage in mini(data.openedThrough,data.mines.size()):
			var spots: Array = data.mines[stage]
			for i in spots.size():
				if spots[i].get("refillAt",INF)<=now: spots[i]={"mutation":0}
