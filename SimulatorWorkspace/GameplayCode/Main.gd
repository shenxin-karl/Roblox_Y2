extends Node3D
const Rules = preload("res://Rules.gd")
const LANES = [-6.0,-3.2,-0.4]
const COLORS = ["a66e48","ced8e4","f9bd48","60caef","f26249","a776ff","43eecc","f692cf"]
var state
var config: Dictionary
var player := Node3D.new()
var animations: AnimationPlayer
var carried: MeshInstance3D
var slot_pads := []
var camera := Camera3D.new()
var cart := Node3D.new()
var slot_tops := []
var weapon_labels := []
var ore_labels := []
var workshop_preview: MeshInstance3D
var crystal_mesh := ArrayMesh.new()
var hammer := Node3D.new()
var riding := false
var returning := false
var lane := 1
var gaps: Array
var rail_nodes := Node3D.new()
var last_speed := -1.0
var points := []
var ore_nodes := []
var slot_nodes := []
var gates := []
var guards := []
var drops := []
var game_hud
var previous_mode := "third-person"
var panel := VBoxContainer.new()
var hud := Label.new()
var prompt := Button.new()
var audio := AudioStreamPlayer.new()
var palette := {}
var cube := BoxMesh.new()
var target := {}
var panel_name := ""
var next_ui := 0.0
var cooldown := 0.0
var mining := {}
var hammer_time := 0.0
var collected_slot := -1
var jump_speed := 0.0
var yaw := 0.0
var orbit_yaw := 0.0
var orbit_beta := 1.12
var orbit_radius := 13.0
var first_yaw := 0.0
var first_pitch := 0.0
var shift_lock_enabled := false
var mode := "third-person"
var feedback := ""
var current_slot := 0
var time := 0.0

func setup(project_state, c: Dictionary) -> void:
	state = project_state
	config = c
	state.config = c

func material(color: String) -> StandardMaterial3D:
	if not palette.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(color)
		mat.roughness = 0.62
		mat.metallic_specular = 0.12
		palette[color] = mat
	return palette[color]

func box(parent: Node3D, pos: Vector3, size: Vector3, color: String, mesh: Mesh = null) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh if mesh else cube
	node.material_override = material(color)
	parent.add_child(node)
	node.position = pos
	node.scale = size
	return node

func build_crystal_mesh() -> void:
	var faces := SurfaceTool.new()
	faces.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring := [Vector3.RIGHT,Vector3.BACK,Vector3.LEFT,Vector3.FORWARD]
	for i in 4:
		var a:Vector3=ring[i]
		var b:Vector3=ring[(i+1)%4]
		for triangle in [[Vector3.UP,a,b],[Vector3.DOWN,b,a]]:
			var normal:Vector3=(triangle[0]+a+b).normalized()
			for vertex in triangle:
				faces.set_normal(normal)
				faces.add_vertex(vertex*sqrt(2.0))
	faces.commit(crystal_mesh)

func sign_at(pos: Vector3, title: String, tint := "e6f1fd") -> Label3D:
	var label := Label3D.new()
	label.text = title
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = 0.012
	label.modulate=Color(tint)
	label.visibility_range_begin=5
	label.visibility_range_end=42
	label.position = pos
	add_child(label)
	return label

func station(kind: String, pos: Vector3, title: String, color: String) -> void:
	sign_at(pos+Vector3.UP*(2.35 if kind=="upgrade" else 2.75),title,color)
	points.append({"kind":kind,"pos":pos,"title":title})

func _ready() -> void:
	# Keep the Babylon map and save coordinates. In Godot forward is -Z.
	scale.z=-1
	game_hud=get_meta("gameplay_hud")
	game_hud.get_camera=func(): return mode=="first-person"
	game_hud.toggle_camera=func():
		if mode=="first-person": mode=previous_mode
		else:
			previous_mode=mode
			mode="first-person"
			first_yaw=yaw
			first_pitch=0
	game_hud.get_shift=func(): return shift_lock_enabled
	game_hud.toggle_shift=func(): shift_lock_enabled=not shift_lock_enabled
	game_hud.get_overhead=func(): return mode=="top-down"
	game_hud.toggle_overhead=func():
		mode="third-person" if mode=="top-down" else "top-down"
		previous_mode=mode
	game_hud.panel_changed.connect(func(value): panel_name=value; clear_panel())
	add_child(player)
	var avatar = load("res://assets/Barbarian.glb").instantiate()
	player.add_child(avatar)
	var meshes = avatar.find_children("*","MeshInstance3D",true,false)
	var bounds: AABB
	for mesh in meshes:
		var local: AABB = (avatar.global_transform.affine_inverse()*mesh.global_transform)*mesh.get_aabb()
		bounds=local if not bounds.has_volume() else bounds.merge(local)
	if bounds.size.y>0:
		avatar.scale=Vector3.ONE*1.74/bounds.size.y
		avatar.position.y=-bounds.position.y*avatar.scale.y
	animations=avatar.find_child("AnimationPlayer",true,false)
	build_crystal_mesh()
	carried=box(player,Vector3.UP*2.55,Vector3.ONE*0.4,COLORS[0],crystal_mesh)
	add_child(camera)
	camera.top_level=true
	camera.transform=Transform3D.IDENTITY
	camera.fov = rad_to_deg(0.8)
	add_child(preload("res://Daylight.tscn").instantiate())
	box(self,Vector3(0,-0.32,-16),Vector3(46,0.64,70),"29384a")
	box(self,Vector3(0,-0.17,-33),Vector3(35,0.4,28),"43586b")
	box(self,Vector3(0,-0.12,-16),Vector3(7,0.28,9),"43586b")
	for edge in [-19.7,19.7]:
		for z in range(-46,15,4):
			box(self,Vector3(edge,0.5,z),Vector3(0.65,1,3.8),"354659")
			box(self,Vector3(edge,0.8,z-1.85),Vector3(0.8,1.6,0.55),"557589")
	for i in 8:
		for edge in [-3.3,3.3]: box(self,Vector3(edge,0.045,-12-i*1.18),Vector3(0.22,0.09,0.62),"62c5c2")
	sign_at(Vector3(0,2.7,-29.5),"武器槽位")
	sign_at(Vector3(0,2.6,14),"基地 · 矿车站","72dccc")
	sign_at(Vector3(0,3.2,-25.5),"个人基地","b1d9f5")
	station("smelt",Vector3(-5.5,0,-23.5),"熔炉","ffb271")
	box(self,Vector3(-5.5,0.23,-23.5),Vector3(3.15,0.46,2.65),"6e4f3b")
	box(self,Vector3(-5.5,0.96,-23.5),Vector3(2.45,1.55,1.65),"cb7546")
	box(self,Vector3(-5.5,1.03,-22.65),Vector3(1.25,0.78,0.15),"f6b34e")
	box(self,Vector3(-5.5,1.03,-22.57),Vector3(1,0.57,0.13),"612e27")
	box(self,Vector3(-6.2,1.91,-23.92),Vector3(0.65,0.65,0.66),"925137")
	station("forge",Vector3(5.5,0,-23.5),"锻造台","ded5ff")
	box(self,Vector3(5.5,0.22,-23.5),Vector3(3.15,0.44,2.65),"565477")
	box(self,Vector3(5.5,0.62,-23.5),Vector3(1.17,0.9,1.08),"565875")
	box(self,Vector3(5.5,1.11,-23.5),Vector3(2.2,0.38,1.27),"a594cf")
	add_child(hammer)
	hammer.position=Vector3(6.25,1.88,-23.5)
	box(hammer,Vector3.ZERO,Vector3(0.57,0.42,0.48),"d4cef5")
	box(hammer,Vector3(0,-0.38,0),Vector3(0.14,0.65,0.14),"69515b")
	workshop_preview=box(self,Vector3.ZERO,Vector3(0.48,0.72,0.48),COLORS[0])
	workshop_preview.hide()
	station("upgrade",Vector3(-7,0,-14),"玩家升级","bdf7e3")
	box(self,Vector3(-7,0.15,-14),Vector3(3.5,0.3,2.8),"478b80")
	for i in 30:
		var pos := Vector3((i%10-4.5)*3.05,0,-31-6*floori(i/10.0))
		slot_pads.append(box(self,pos+Vector3(0,0.065,1.34),Vector3(1.28,0.13,0.89),"527364"))
		box(self,pos+Vector3.UP*0.17,Vector3(2.12,0.34,1.55),"56b2aa" if i%10>=8 else "658ba7")
		slot_tops.append(box(self,pos+Vector3.UP*0.35,Vector3(1.92,0.12,1.37),"728fa8"))
		sign_at(pos+Vector3(0,0.85,0.78),str(i+1)+(" 安全" if i%10>=8 else ""))
		slot_nodes.append(box(self,pos+Vector3.UP,Vector3(0.5,0.66,0.5),"e9d19b"))
		var stats:=sign_at(pos+Vector3.UP*2,"","fff1cb")
		stats.visibility_range_begin=0
		stats.pixel_size=0.006
		weapon_labels.append(stats)
		points.append({"kind":"slot","index":i,"pos":pos,"title":"武器槽 %d"%(i+1)})
	add_child(cart)
	cart.position=Vector3(-3.2,0.55,14)
	box(cart,Vector3.DOWN*0.2,Vector3(1.64,0.3,2.25),"544338")
	for x in [-0.83,0.83]:
		box(cart,Vector3(x,0.08,0),Vector3(0.16,0.5,2.25),"ab7949")
		for z in [-0.72,0.72]: box(cart,Vector3(x,-0.35,z),Vector3(0.23,0.35,0.42),"2c3036")
	for z in [-1.05,1.05]: box(cart,Vector3(0,0.06,z),Vector3(1.65,0.45,0.16),"ab7949")
	add_child(rail_nodes)
	var stages:=int(config.mineGateCurves.input.max)
	var track_end:=24+36*stages
	var middle:float=(track_end+19)*0.5
	box(self,Vector3(15.7,-0.32,middle),Vector3(29.4,0.64,track_end-19),"35495b")
	for x in [-7.4,31.4]:
		box(self,Vector3(x,2.7,middle),Vector3(0.58,5.4,track_end-19),"294153")
	box(self,Vector3(12,2.7,track_end),Vector3(38.8,5.4,0.55),"294153")
	for i in stages:
		var z := Rules.gate_z(i+1)
		box(self,Vector3(15.9,0.025,z+16),Vector3(29,0.05,29),"387e75")
		box(self,Vector3(15.9,0.035,z+16),Vector3(19.28,0.07,19.28),"d59a62")
		box(self,Vector3(15.9,0.045,z+16),Vector3(19,0.09,19),"564539")
		if i>0: sign_at(Vector3(-3.2,5.9,z),"矿车力量 %d 级"%(15*i),"fff1cb")
		gates.append(box(self,Vector3(12,2.6,z),Vector3(38.8,5.6,0.8),"695147"))
		sign_at(Vector3(15.9,2.15,z+7.2),"刷矿区","ffb58a")
		box(self,Vector3(2.45,0.027,z+16),Vector3(2.9,0.054,4.6),"65878a")
		sign_at(Vector3(3.9,2.4,z+18.4),"第 %d 站 · 安全区"%(i+1),"72dccc")
		for rock in [Vector3(7.8,0.8,7),Vector3(10,0.5,12),Vector3(19.5,0.75,22),Vector3(21.8,0.6,13.5)]:
			box(self,Vector3(1.4+rock.x,rock.y*0.23,z+1.5+rock.z),Vector3(1.15,0.58,0.87)*rock.y,"82766b",crystal_mesh).rotation.y=rock.x
		var guard:=Node3D.new()
		add_child(guard)
		guard.position=Vector3(16,1,z+16)
		box(guard,Vector3.DOWN*0.35,Vector3(1.15,1.30,0.86),"734048")
		box(guard,Vector3(0,0.39,0.05),Vector3(0.89,0.66,0.77),"a65655")
		for x in [-0.22,0.22]: box(guard,Vector3(x,0.44,0.45),Vector3(0.17,0.12,0.08),"f7bf69")
		guards.append(guard)
		var count := int(config.miningSpawnCount.value)
		for j in count:
			var pos := Vector3(6.4+(j%5+0.5)*3.8,0.5,z+6.5+(floori(j/5.0)+0.5)*19/ceilf(count/5.0))
			var ore := box(self,pos,Vector3(1,1.28,1)*0.68,COLORS[0],crystal_mesh)
			ore.rotation=Vector3(0.12,j*0.8,0.18)
			ore_nodes.append({"node":ore,"stage":i+1,"index":j})
			points.append({"kind":"ore","stage":i+1,"index":j,"pos":pos,"title":"采矿"})
	add_child(audio)
	var music:=AudioStreamPlayer.new()
	music.stream=load("res://assets/audio/workshop.wav")
	music.volume_db=linear_to_db(0.29)
	add_child(music)
	music.finished.connect(music.play)
	music.play()
	hud.position = Vector2(14,14)
	add_child(hud)
	add_child(panel)
	panel.position = Vector2(14,105)
	add_child(prompt)
	prompt.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	prompt.offset_left=14
	prompt.offset_top=-105
	prompt.offset_bottom=-65
	prompt.pressed.connect(interact)
	add_child_ui_hint()

func add_child_ui_hint() -> void:
	var backdrop:=StyleBoxFlat.new()
	backdrop.bg_color=Color("#131e30f2")
	backdrop.border_color=Color("#496579")
	backdrop.set_border_width_all(1)
	backdrop.set_corner_radius_all(12)
	backdrop.content_margin_left=10
	backdrop.content_margin_right=10
	hud.add_theme_stylebox_override("normal",backdrop)
	hud.add_theme_font_size_override("font_size",13)
	hud.add_theme_color_override("font_color",Color("#86dcd1"))
	hud.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	hud.custom_minimum_size=Vector2(296,68)

func rebuild_track(speed: float) -> void:
	for child in rail_nodes.get_children(): child.queue_free()
	var count := int(config.mineGateCurves.input.max)
	gaps = Rules.gaps(count,speed)
	for track in 3:
		var start := 12.0
		for gap in gaps+[{"lane":track,"start":24+count*36,"end":24+count*36}]:
			if gap.lane != track: continue
			var length: float = gap.start-start
			if length>0:
				var bed_start:=maxf(start,19)
				if gap.start>bed_start:
					box(rail_nodes,Vector3(LANES[track],-0.32,(bed_start+gap.start)/2),Vector3(2.8,0.64,gap.start-bed_start),"35495b")
				for edge in [-0.7,0.7]: box(rail_nodes,Vector3(LANES[track]+edge,0.09,start+length/2),Vector3(0.14,0.16,length),"a5b5c0")
				if gap.start!=gap.end:
					for edge in [gap.start-0.13,gap.end+0.13]:
						box(rail_nodes,Vector3(LANES[track],0.1,edge),Vector3(2.7,0.2,0.26),"f6a451")
				for sleeper in ceili(length/2.4):
					box(rail_nodes,Vector3(LANES[track],0.04,start+0.35+sleeper*2.4),Vector3(2.1,0.08,0.25),"6f5242")
			start=gap.end
	last_speed=speed

func capture_state() -> void:
	var pos := player.position if not riding else dismount_position()
	state.data.view={"position":[pos.x,pos.y,pos.z],"yaw":yaw,"camera":mode,"cartX":cart.position.x,"cartZ":cart.position.z}
	state.data.view.merge({"orbitYaw":orbit_yaw,"orbitBeta":orbit_beta,"orbitRadius":orbit_radius,"firstYaw":first_yaw,"firstPitch":first_pitch})

func apply_state() -> void:
	var view: Dictionary = state.data.view
	var pos: Array = view.position
	player.position=Vector3(pos[0],pos[1],pos[2])
	yaw=view.yaw
	orbit_yaw=view.get("orbitYaw",0.0)
	orbit_beta=clampf(view.get("orbitBeta",1.12),0.02,PI-0.02)
	orbit_radius=clampf(view.get("orbitRadius",13.0),5,13)
	first_yaw=view.get("firstYaw",yaw)
	first_pitch=clampf(view.get("firstPitch",0.0),-1.55,1.55)
	mode=view.camera
	cart.position=Vector3(view.get("cartX",-3.2),0.55,view.get("cartZ",14))
	lane=clampi(roundi((cart.position.x+6)/2.8),0,2)
	riding=false
	returning=false
	panel_name=""
	if game_hud.opened!="": game_hud.show_panel("")
	mining.clear()
	hammer_time=0
	clear_panel()
	refresh_world()
	update_camera()

func sound(id: String) -> void:
	for ext in ["mp3","wav"]:
		var file: String = "res://assets/audio/"+id+"."+ext
		if ResourceLoader.exists(file):
			audio.stream=load(file)
			audio.play()
			break

func clear_panel() -> void:
	for child in panel.get_children():
		panel.remove_child(child)
		child.queue_free()

func choice(title: String, action: Callable) -> void:
	var b:=Button.new()
	b.text=title
	b.pressed.connect(func(): action.call(); refresh_panel())
	panel.add_child(b)

func refresh_panel() -> void:
	clear_panel()
	var d: Dictionary=state.data
	match panel_name:
		"smelt":
			var text := "放入矿石" if not d.smelting else ("领取剑胚" if d.smelting.result else "出炉 · 锁定体型")
			choice(text,func(): state.smelt(selected_index("ores")); sound("smelt"))
		"forge":
			if d.forging:
				choice("敲打",func(): if hammer_time<=0: hammer_time=0.8; sound("hammer"))
				choice("完成武器",func(): if hammer_time<=0: state.finish())
			else: choice("收下武器" if d.forged else "放入剑胚",func(): state.forge(selected_index("blanks")))
		"slot":
			var slot: Dictionary=d.slots[current_slot]
			if not slot.unlocked:
				choice("解锁槽位",func(): if state.pay(Rules.sample(config.slotUnlockCurve.formula,current_slot+1)): slot.unlocked=true)
			else:
				choice("摆放选中武器",func():
					var i:=selected_index("weapons")
					if i<0: return
					var w=d.weapons.pop_at(i)
					if slot.weapon: d.weapons.append(slot.weapon)
					slot.weapon=w)
				if slot.weapon:
					choice("取回武器",func(): d.weapons.append(slot.weapon); slot.weapon=null)
					choice("升级",func(): state.upgrade_weapon(slot.weapon,false))
					choice("一键升级",func(): state.upgrade_weapon(slot.weapon,true))
				choice("领取收益",func(): var amount=floor(slot.cash); d.coins+=amount; slot.cash-=amount; sound("collect"))
		"upgrade":
			for kind in ["income","forging","strength","speed"]:
				var title: String={"income":"收益","forging":"锻造","strength":"矿车力量","speed":"矿车速度"}[kind]
				choice("%s · 等级 %s"%[title,d[kind+"Level"]],func(): state.upgrade_player(kind); sound("upgrade"))
	if panel_name!="": choice("关闭",func(): panel_name="")

func selected_index(group: String) -> int:
	var list: Array=state.data[group]
	for i in list.size():
		if str(int(list[i].id))==game_hud.selected_id: return i
	return -1 if list.is_empty() else 0

func deliver() -> void:
	if state.data.carriedOre:
		state.data.ores.append(state.data.carriedOre)
		state.data.carriedOre=null
		sound("collect")

func dismount_position() -> Vector3:
	var pos:=Vector3(cart.position.x+1.4,0,cart.position.z)
	if absf(pos.z-19)<0.825: pos.z=18.175 if pos.z<19 else 19.825
	for gap in gaps:
		if absf(pos.x-LANES[gap.lane])<1.4 and pos.z>=gap.start and pos.z<=gap.end:
			pos.z=gap.start-0.55 if pos.z-gap.start<gap.end-pos.z else gap.end+0.55
			break
	return pos

func interact() -> void:
	if riding:
		riding=false
		returning=false
		player.position=dismount_position()
		if cart.position.z<=16: deliver()
		return
	if target.is_empty(): return
	match target.kind:
		"cart":
			riding=true
			panel_name=""
			yaw=0
			orbit_yaw=0
			first_yaw=0
			first_pitch=0
		"ore":
			if not state.data.carriedOre and mining.is_empty():
				mining=target.duplicate()
				mining.batch=state.data.mineRefreshAt
				cooldown=config.mineHitSeconds.value
		"drop":
			if not state.data.carriedOre:
				state.data.carriedOre=state.data.droppedOres.pop_at(target.index).ore
		_:
			panel_name=target.kind
			current_slot=target.get("index",0)
	refresh_panel()

func update_work(dt: float) -> void:
	if hammer_time>0:
		hammer_time=maxf(0,hammer_time-dt)
		if hammer_time==0 and state.data.forging:
			sound(state.hammer())
			refresh_panel()
	if mining.is_empty(): return
	if panel_name!="" or riding or state.data.mineRefreshAt!=mining.batch or player.position.distance_to(mining.pos)>2.1:
		mining.clear()
		return
	cooldown-=dt
	while cooldown<=0:
		state.hit(mining.stage,mining.index)
		if state.data.carriedOre or not state.data.mines[mining.stage-1][mining.index].has("mutation"):
			sound("forge-damage")
			mining.clear()
			return
		sound("stone")
		cooldown+=config.mineHitSeconds.value

func pointer_lock_policy() -> String:
	if panel_name!="": return ""
	if mode=="first-person": return "click"
	if mode=="third-person" and shift_lock_enabled: return "shift"
	return ""

func _unhandled_input(event: InputEvent) -> void:
	if panel_name=="" and event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_RIGHT or get_meta("pointer_locked",false)):
		if mode=="third-person":
			orbit_yaw+=event.relative.x*0.004
			orbit_beta=clampf(orbit_beta-event.relative.y*0.004,0.02,PI-0.02)
		elif mode=="first-person":
			first_yaw+=event.relative.x*0.004
			first_pitch=clampf(first_pitch-event.relative.y*0.004,-1.55,1.55)
	if panel_name=="" and mode=="third-person" and event is InputEventMouseButton and event.pressed:
		if event.button_index==MOUSE_BUTTON_WHEEL_UP: orbit_radius=maxf(5,orbit_radius-1)
		if event.button_index==MOUSE_BUTTON_WHEEL_DOWN: orbit_radius=minf(13,orbit_radius+1)
	if not event is InputEventKey or not event.pressed or event.echo: return
	match event.keycode:
		KEY_E: interact()
		KEY_SPACE: if not riding and player.position.y<=0.02: jump_speed=6.0
		KEY_A,KEY_LEFT: if riding: lane=maxi(0,lane-1)
		KEY_D,KEY_RIGHT: if riding: lane=mini(2,lane+1)
		KEY_R: if riding: returning=true

func drive(dt: float, speed: float) -> void:
	var dir:=int(Input.is_physical_key_pressed(KEY_W))-int(Input.is_physical_key_pressed(KEY_S))
	if returning:
		dir=-1
		for gap in gaps:
			if gap.lane==lane and gap.start<=cart.position.z and gap.end>=cart.position.z-speed*0.65:
				lane=2 if lane==1 else 1
				dir=0
				break
	var z:=clampf(cart.position.z+dir*speed*dt,14,22.6+36*state.data.mines.size())
	var x:=move_toward(cart.position.x,LANES[lane],15*dt)
	var stage:int=state.data.openedThrough+1
	if stage<=state.data.mines.size() and z>=Rules.gate_z(stage)-1.55:
		if state.data.strengthLevel>=Rules.curve(config.mineGateCurves,"requiredStrength",stage): state.data.openedThrough=stage
		else: z=Rules.gate_z(stage)-1.55; feedback="矿车力量不足"
	for gap in gaps:
		if maxf(z,cart.position.z)<gap.start or minf(z,cart.position.z)>gap.end: continue
		var a:=0.0
		var b:=1.0
		if z!=cart.position.z:
			a=clampf((gap.start-cart.position.z)/(z-cart.position.z),0,1)
			b=clampf((gap.end-cart.position.z)/(z-cart.position.z),0,1)
		var xa:=lerpf(cart.position.x,x,a)
		var xb:=lerpf(cart.position.x,x,b)
		if maxf(xa,xb)>LANES[gap.lane]-1.4 and minf(xa,xb)<LANES[gap.lane]+1.4:
			riding=false
			returning=false
			state.data.carriedOre=null
			player.position=Vector3(0,0,-16)
			cart.position=Vector3(-3.2,0.55,14)
			lane=1
			feedback="断轨坠落，已返回基地"
			return
	cart.position=Vector3(x,0.55,z)
	player.position=cart.position+Vector3.UP*0.55
	if returning and z<=14: interact()

func update_camera() -> void:
	player.visible=mode!="first-person"
	player.rotation.y=yaw
	if mode=="first-person":
		camera.position=to_global(player.position+Vector3.UP*1.57)
		var forward:=Vector3(0,sin(first_pitch),cos(first_pitch)).rotated(Vector3.UP,first_yaw)
		camera.look_at(camera.position+global_transform.basis*forward)
	else:
		var top:=mode=="top-down"
		var beta:=0.14 if top else orbit_beta
		var offset:=Vector3(0,cos(beta),-sin(beta))*(19.0 if top else orbit_radius)
		var target_pos:=player.position+Vector3.UP
		camera.position=to_global(target_pos+offset.rotated(Vector3.UP,0.0 if top else orbit_yaw))
		camera.look_at(to_global(target_pos))

func refresh_world() -> void:
	var d: Dictionary=state.data
	var entries: Array=[]
	for group in ["ores","blanks","weapons"]:
		for item in d[group]:
			var mutation: String=["普通","银质","黄金","冰霜","烈焰","星界","钻石","彩虹"][int(item.mutation)]
			var multiplier:=Rules.curve(config.mutationCurves,"incomeMultiplier",item.mutation+1)
			var variant_text:="%s ×%s"%[mutation,String.num(multiplier,2).trim_suffix(".0")]
			var entry:={"id":str(int(item.id))}
			match group:
				"ores":
					entry.merge({"name":"矿%d · %s"%[item.stage,variant_text],"slotText":"矿%d\n%s"%[item.stage,variant_text],"description":"在个人基地的熔炉制成剑胚。","attributes":{"矿石等级":int(item.stage),"变异":variant_text}})
				"blanks":
					entry.merge({"name":"%d 级剑胚"%item.stage,"slotText":"剑胚\n体型 %d%%\n%s"%[item.size,variant_text],"attributes":{"体型":"%d%%"%item.size,"变异":variant_text,"等级":int(item.stage)}})
				"weapons":
					var rate:=String.num(state.income(item),2).trim_suffix(".0")
					entry.merge({"name":"武器 · 品质 %d"%item.quality,"slotText":"品质 %d\n%s/秒\n%s\n体型 %d%%"%[item.quality,rate,variant_text,item.size],"attributes":{"品质":int(item.quality),"每秒收益":rate+" 金币/秒","变异":variant_text,"体型":"%d%%"%item.size,"等级":int(item.level),"破损":"是" if item.broken else "否"}})
			entries.append(entry)
	game_hud.set_items(entries)
	var labels_used:=0
	for item in ore_nodes:
		var spot: Dictionary=d.mines[item.stage-1][item.index]
		item.node.visible=item.stage<=d.openedThrough and spot.has("mutation")
		if item.node.visible:
			var color: String=COLORS[int(spot.mutation)]
			item.node.material_override=material(color)
			if player.position.distance_squared_to(item.node.position)<=121:
				if labels_used==ore_labels.size():
					var label:=sign_at(Vector3.ZERO,"")
					label.visibility_range_begin=0
					label.pixel_size=0.006
					ore_labels.append(label)
				var label:Label3D=ore_labels[labels_used]
				var hp:=Rules.curve(config.mineGateCurves,"oreHealth",item.stage)
				label.position=item.node.position+Vector3.UP*1.05
				label.text="矿%d · %s ×%s\n血量 %d/%d"%[item.stage,["普通","银质","黄金","冰霜","烈焰","星界","钻石","彩虹"][int(spot.mutation)],Rules.curve(config.mutationCurves,"incomeMultiplier",spot.mutation+1),spot.get("health",hp),hp]
				label.modulate=Color("fff1cb" if spot.mutation==0 else color)
				label.show()
				labels_used+=1
	for i in range(labels_used,ore_labels.size()): ore_labels[i].hide()
	for i in gates.size(): gates[i].visible=i+1>d.openedThrough
	for i in slot_nodes.size():
		slot_nodes[i].visible=d.slots[i].weapon!=null
		slot_tops[i].material_override=material("728fa8" if d.slots[i].unlocked else "393c51")
		slot_pads[i].material_override=material("57d47a" if d.slots[i].cash>=1 else "527364")
		var weapon=d.slots[i].weapon
		weapon_labels[i].visible=weapon!=null
		if weapon:
			var size:float=weapon.size/100.0
			slot_nodes[i].material_override=material(COLORS[int(weapon.mutation)])
			slot_nodes[i].scale=Vector3(0.5,0.66,0.5)*size
			slot_nodes[i].position.y=0.45+0.33*size
			weapon_labels[i].position.y=1.03+0.66*size
			weapon_labels[i].text="Q.%d · Lv.%d · %d%%\n%s/秒"%[weapon.quality,weapon.level,weapon.size,snappedf(state.income(weapon),0.01)]
	var job=d.forging.blank if d.forging else d.forged
	var bench:=Vector3(5.5,0,-23.5)
	if panel_name=="smelt" and d.smelting:
		job=d.smelting.result if d.smelting.result else d.smelting.ore
		bench.x=-5.5
	workshop_preview.visible=job!=null
	if job:
		var size:float=job.get("size",90)
		workshop_preview.position=bench+Vector3.UP*(1.35+size*0.004)
		workshop_preview.scale=Vector3(0.48,0.72,0.48)*size/100.0
		workshop_preview.material_override=material(COLORS[int(job.mutation)])
	carried.visible=d.carriedOre!=null
	if d.carriedOre: carried.material_override=material(COLORS[int(d.carriedOre.mutation)])
	while drops.size()>d.droppedOres.size(): drops.pop_back().queue_free()
	while drops.size()<d.droppedOres.size(): drops.append(box(self,Vector3.ZERO,Vector3.ONE*0.46,COLORS[0],crystal_mesh))
	for i in drops.size():
		var p:Array=d.droppedOres[i].position
		drops[i].position=Vector3(p[0],0.4,p[2])
		drops[i].material_override=material(COLORS[int(d.droppedOres[i].ore.mutation)])
	var choices:=points.duplicate()
	choices.append({"kind":"cart","pos":cart.position,"title":"上矿车"})
	for i in drops.size(): choices.append({"kind":"drop","index":i,"pos":drops[i].position,"title":"拾取矿石"})
	target={}
	var distance:=3.4
	for point in choices:
		if point.kind=="ore" and (point.stage>d.openedThrough or not d.mines[point.stage-1][point.index].has("mutation")): continue
		var dist:=player.position.distance_to(point.pos)
		if point.kind=="ore" and dist>2.1: continue
		if point.kind=="slot" and dist>1.85: continue
		if dist<distance: target=point; distance=dist
	var entered := -1
	if not riding:
		for i in slot_pads.size():
			if player.position.distance_to(slot_pads[i].position)<=0.67:
				entered=i
				break
	if entered>=0 and entered!=collected_slot:
		var amount:=floori(d.slots[entered].cash)
		d.slots[entered].cash-=amount
		d.coins+=amount
		if amount>0: sound("collect")
	collected_slot=entered
	prompt.visible=riding or (not target.is_empty() and panel_name=="")
	prompt.text="E 下车 · R 自动返程" if riding else "E "+str(target.get("title",""))
	var status: String=" · 手持矿石" if d.carriedOre else ""
	if d.smelting and not d.smelting.result: status+=" · 熔炼指针 %d%%"%roundi(100*d.smelting.pointer)
	if d.forging: status+=" · 锻造 %s/8"%d.forging.forgeStep
	var income_rate:=Rules.curve(config.incomeUpgradeCurves,"effect",d.incomeLevel)
	hud.text="矿车力量 %d · 矿车速度 %d · 锻造 %d · 收益 ×%s\n已开放 %d 个矿区 · 金币 %d%s\n%s"%[d.strengthLevel,d.speedLevel,d.forgingLevel,String.num(income_rate,2),d.openedThrough,floori(d.coins),status,feedback if feedback!="" else "WASD 移动 · 右键转视角 · E 交互"]

func _physics_process(dt: float) -> void:
	var d: Dictionary=state.data
	var last_position:=player.position
	state.tick(dt)
	time+=dt
	update_work(dt)
	var swing:=sin(PI*clampf(hammer_time/0.8,0,1))
	hammer.position.y=1.88-0.50*swing
	hammer.rotation.z=-1.22*swing
	var speed:=Rules.curve(config.speedUpgradeCurves,"effect",d.speedLevel)
	if speed!=last_speed: rebuild_track(speed)
	if riding and panel_name=="": drive(dt,speed)
	elif panel_name=="":
		var right:=int(Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT))-int(Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT))
		var forward:=int(Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP))-int(Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN))
		var motion:=Vector3(right,0,forward)
		var heading:=first_yaw if mode=="first-person" else (0.0 if mode=="top-down" else orbit_yaw)
		var direction:=motion.normalized().rotated(Vector3.UP,heading)
		if direction!=Vector3.ZERO: yaw=atan2(direction.x,direction.z)
		player.position+=direction*dt*(4.32 if d.carriedOre else 7.2)
		# The original entrance barrier admits the cart; walking stays on its current side.
		if last_position.z<19: player.position.z=minf(player.position.z,18.4)
		else: player.position.z=maxf(player.position.z,19.6)
		player.position.x=clampf(player.position.x,-6.8 if player.position.z>19 else -19.0,30.8 if player.position.z>19 else 19.0)
		player.position.z=clampf(player.position.z,-50.6,minf(23.4+36*d.mines.size(),Rules.gate_z(mini(d.openedThrough+1,d.mines.size()+1))-1.6))
		jump_speed-=18*dt
		player.position.y=maxf(0,player.position.y+jump_speed*dt)
		if player.position.y<=0: jump_speed=0
		if player.position.z<16 and d.carriedOre: deliver()
	for i in guards.size():
		var guard:Node3D=guards[i]
		var origin:=Vector3(16,1,Rules.gate_z(i+1)+16)
		var p:=player.position
		var inside:=not riding and absf(p.x-origin.x)<9.5 and absf(p.z-origin.z)<9.5
		guard.visible=absf(p.z-origin.z)<90
		var goal:=Vector3(p.x,1,p.z) if inside else origin+Vector3(sin(time*0.4)*6,0,cos(time*0.4)*6)
		var direction:=goal-guard.position
		if direction.length_squared()>0.0001: guard.rotation.y=atan2(direction.x,direction.z)
		guard.position=guard.position.move_toward(goal,dt*(1.8 if inside else 1.4))
		if inside and p.y<1.65 and Vector2(guard.position.x-p.x,guard.position.z-p.z).length()<1.2:
			if d.carriedOre: d.droppedOres.append({"ore":d.carriedOre,"position":[p.x,0,p.z]}); d.carriedOre=null
			player.position.x=origin.x-11
			feedback="被守卫弹开"
	update_camera()
	if animations:
		var clip: StringName = "Jump_Full_Short" if player.position.y>0.1 and not riding else ("Walking_B" if not riding and last_position.distance_squared_to(player.position)>0.00001 else "Idle_A")
		if animations.current_animation!=clip and animations.has_animation(clip):
			animations.get_animation(clip).loop_mode=Animation.LOOP_LINEAR
			animations.play(clip,0.15)
	next_ui-=dt
	if next_ui<=0: refresh_world(); next_ui=0.12
