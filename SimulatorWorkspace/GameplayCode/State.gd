extends RefCounted
const SimulatorConfig := preload("res://SimulatorConfig.gd")
const SimulatorSystem := preload("res://SimulatorSystem.gd")
const Rules = preload("res://Rules.gd")
var data: Dictionary
var config: SimulatorConfig

func restore(saved: Variant) -> bool:
	if not saved is Dictionary or (saved.get("version") != 7 and saved.get("version") != 8): return false
	for key in data:
		if key in ["freeUpgrades","upgradeExpenses"] and not saved.has(key): continue
		if not saved.has(key): return false
		if data[key] is Array and not saved[key] is Array: return false
		if typeof(data[key]) in [TYPE_INT,TYPE_FLOAT] and typeof(saved[key]) not in [TYPE_INT,TYPE_FLOAT]: return false
	if not saved.get("freeUpgrades",false) is bool: return false
	for expense in saved.get("upgradeExpenses",[]):
		if not expense is Dictionary or expense.get("kind") not in ["income","forging","strength"]: return false
		for field in ["level","price","paid"]:
			var value: Variant = expense.get(field)
			if typeof(value) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(value) or value < 0: return false
	if not saved.view is Dictionary: return false
	if not saved.view.get("position") is Array or saved.view.position.size()!=3: return false
	if not saved.view.has_all(["yaw","camera"]) or saved.openedThrough<1 or saved.openedThrough>saved.mines.size(): return false
	var mine_count: int = data.mines.size()
	if saved.mines.size()<mine_count or (saved.version==8 and saved.mines.size()!=mine_count): return false
	for i in mine_count:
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
	var restored: Dictionary = saved.duplicate(true)
	if not restored.has("freeUpgrades"): restored.freeUpgrades = false
	if not restored.has("upgradeExpenses"): restored.upgradeExpenses = []
	restored.mines.resize(mine_count)
	restored.openedThrough = mini(restored.openedThrough, mine_count)
	restored.erase("speedLevel")
	while restored.slots.size() > data.slots.size():
		var removed: Dictionary = restored.slots.pop_back()
		if removed.weapon: restored.weapons.append(removed.weapon)
		restored.coins += removed.cash
	while restored.slots.size() < data.slots.size():
		restored.slots.append(data.slots[restored.slots.size()].duplicate(true))
	if restored.forging != null:
		var work = restored.forging
		if not work is Dictionary or not valid_item(work.get("blank"),["size"]): return false
		if not work.has("quality"):
			if not work.has_all(["forgeUpgradeLevel","forgeStep"]): return false
			# Preserve the earned quality and the level captured when the blank was inserted.
			var offset: int = work.get("legacyOffset", 4 * work.forgeUpgradeLevel)
			restored.forging = {
				"blank": work.blank, "forgeLevel": int(work.forgeUpgradeLevel) + 1,
				"quality": maxi(1, offset + int(work.forgeStep)),
			}
		elif not work.has("forgeLevel"): return false
	data = restored
	return true

func valid_item(item: Variant, fields: Array) -> bool:
	return item is Dictionary and item.has_all(["id","stage","mutation"]+fields)

func mine_damage(required_strength: int) -> int:
	return required_strength + 1

func hit(stage: int, index: int) -> void:
	var spot: Dictionary = data.mines[stage-1][index]
	if data.carriedOre or not spot.has("mutation") or stage > data.openedThrough: return
	var strength: int = config.sample_curve_group_column("mineGateCurves","requiredStrength",stage)
	if strength > data.strengthLevel: return
	spot.health = spot.get("health",config.sample_curve_group_column("mineGateCurves","oreHealth",stage)) - mine_damage(strength)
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
		data.forging = {"blank":data.blanks.pop_at(index),"forgeLevel":data.forgingLevel,"quality":1,"hammered":false}

func finish(broken := false) -> void:
	var f = data.forging
	if not f: return
	var weapon: Dictionary = f.blank.duplicate()
	weapon.merge({"quality":f.quality,"level":1,"broken":broken})
	data.forged = weapon
	data.forging = null

func hammer() -> String:
	if not data.forging: return ""
	var work: Dictionary = data.forging
	var limits := Rules.forge_limits(config, work.forgeLevel)
	if work.quality >= limits.cap:
		finish()
		return "forge-success"
	var rates := Rules.forge_rates(config, work, limits.base)
	var first := not bool(work.get("hammered", true))
	var previous_quality := int(work.quality)
	work.hammered = true
	var roll := randf() * 100
	var unchanged_cutoff: float = rates.success + rates.unchanged
	var result := _resolve_hammer(work, limits, rates, roll, unchanged_cutoff)
	var labels := {"forge-success":"升品","lucky":"幸运升品","multi":"多重升品","hammer":"不变","forge-break":"消失","forge-damage":"破损"}
	var remaining: String = "无" if result == "forge-break" else str(int(work.quality))
	print("[锻造] ID=%s 矿石=%d 锻造等级=%d 首锤=%s 品质=%d→%s 随机数=%.9f 升品[0,%.6f) 不变[%.6f,%.6f) 消失[%.6f,%.6f) 破损[%.6f,100] 结果=%s" % [
		work.blank.get("id", "-"), work.blank.stage, work.forgeLevel, "是" if first else "否", previous_quality, remaining, roll,
		rates.success, rates.success, unchanged_cutoff, unchanged_cutoff, unchanged_cutoff + rates.destroy, unchanged_cutoff + rates.destroy, labels[result]])
	return result

func _resolve_hammer(work: Dictionary, limits: Dictionary, rates: Dictionary, roll: float, unchanged_cutoff: float) -> String:
	if rates.success == 100 or roll < rates.success:
		if roll < rates.lucky:
			work.quality = rates.threshold + Rules.lucky_offset(config)
			return "lucky"
		roll -= rates.lucky
		for gain in rates.gains:
			if roll < rates.gains[gain]:
				work.quality += gain
				return "multi"
			roll -= rates.gains[gain]
		work.quality += 1
		if work.quality == limits.cap:
			finish()
		return "forge-success"
	if roll < unchanged_cutoff: return "hammer"
	if roll < unchanged_cutoff + rates.destroy:
		data.forging = null
		return "forge-break"
	finish(true)
	return "forge-damage"

func weapon_quality_income(quality: int) -> float:
	# Saved weapons can exceed the current quality range. Keep evaluating the formula for them.
	return SimulatorSystem.sample_curve_formula(config.get_entry("swordQualityIncomeCurve").formula,quality)

func income(w: Dictionary) -> float:
	return weapon_quality_income(w.quality) * config.sample_curve_group_column("mutationCurves","incomeMultiplier",w.mutation+1) * (1+(w.size-100)/config.get_number("swordSizeIncomeStepPercent")) * config.sample_curve_group_column("swordUpgradeCurves","levelMultiplier",w.level) * config.sample_curve_group_column("incomeUpgradeCurves","effect",data.incomeLevel) * config.sample_curve_group_column("paidMultiplierCurves","multiplier",config.get_number("initialPaidMultiplierTier"))

func pay(cost: float) -> bool:
	if not is_finite(cost) or cost < 0 or cost > data.coins: return false
	data.coins -= cost
	return true

func player_upgrade_limit(kind: String) -> int:
	var group: Dictionary = config.get_entry("forgeQualityCurves" if kind=="forging" else kind+"UpgradeCurves")
	var limit: int = group.input.max
	if kind != "strength":
		var price_key := "incomeUpgradePriceCurve" if kind=="income" else "forgeUpgradePriceCurve"
		limit = mini(limit, int(config.get_entry(price_key).input.max) + 1)
	return limit

func player_upgrade_lock(kind: String) -> int:
	var strength_tier := 1
	while strength_tier < config.get_entry("mineGateCurves").input.max:
		if data.strengthLevel < config.sample_curve_group_column("mineGateCurves","requiredStrength",strength_tier+1):
			break
		strength_tier += 1
	var tier: int = strength_tier if kind=="strength" else data[kind+"Level"]
	return tier if tier > min(strength_tier, data.forgingLevel, data.incomeLevel) else 0

func player_upgrade_cost(kind: String) -> float:
	var level: int = data[kind+"Level"]
	if level >= player_upgrade_limit(kind) or player_upgrade_lock(kind) > 0: return INF
	if kind=="strength": return Rules.strength_upgrade_cost(config,level)
	return config.sample_curve("incomeUpgradePriceCurve" if kind=="income" else "forgeUpgradePriceCurve",level)

func carry_upgrade_price(tier: int) -> float:
	return config.sample_curve("carryUpgradePriceCurve",tier)

func upgrade_charge(price: float) -> float:
	return 0.0 if data.freeUpgrades and is_finite(price) and price >= 0 else price

func upgrade_player(kind: String) -> void:
	var price := player_upgrade_cost(kind)
	var paid := upgrade_charge(price)
	if pay(paid):
		data[kind+"Level"] += 1
		data.upgradeExpenses.append({"kind":kind,"level":data[kind+"Level"],"price":price,"paid":paid})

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
