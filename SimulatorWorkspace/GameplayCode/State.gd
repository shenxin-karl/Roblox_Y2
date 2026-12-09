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
		var limits := Rules.forge_limits(config, data.forgingLevel)
		data.forging = {"blank":data.blanks.pop_at(index),"forgeLevel":data.forgingLevel,"quality":limits.start}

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
	var roll := randf() * 100
	var unchanged_cutoff: float = rates.success + rates.unchanged
	if roll < rates.success:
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
		limit = mini(limit, int(config.get_entry("upgradePriceCurves").input.max))
	return limit

func player_upgrade_cost(kind: String) -> float:
	var level: int = data[kind+"Level"]
	if level >= player_upgrade_limit(kind): return INF
	if kind=="strength": return Rules.strength_upgrade_cost(config,level)
	return config.sample_curve_group_column("upgradePriceCurves","incomePrice" if kind=="income" else "forgingPrice",level+1)

func carry_upgrade_price(tier: int) -> Variant:
	var pricing: Dictionary = config.sample_curve_group("carryUpgradePricing",tier).values
	var base_input: Dictionary = config.get_entry("upgradePriceCurves").input
	var level: float = pricing.baseLevel
	if not is_finite(level) or level != floorf(level) or level < base_input.min or level > base_input.max:
		return null
	return roundf(config.sample_curve_group_column("upgradePriceCurves","basePrice",level)*pricing.priceMultiplier)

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
