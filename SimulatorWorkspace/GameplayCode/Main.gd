extends Node3D
const SimulatorConfig := preload("res://SimulatorConfig.gd")
const SimulatorSystem := preload("res://SimulatorSystem.gd")
const Rules = preload("res://Rules.gd")
const InteractionPoint3D := preload("res://Simulator/InteractionPoint3D.gd")
const UpgradePanel := preload("res://Simulator/WorldPanel3D.tscn")
const UpgradeButtons := preload("res://SlotUpgradeButtons.tscn")
const WorkshopPanel = preload("res://WorkshopPanel.gd")
const LANES = [-6.0,-3.2,-0.4]
const COLORS = ["a66e48","ced8e4","f9bd48","60caef","f26249","a776ff","43eecc","f692cf"]
const MUTATIONS = ["普通","银质","黄金","冰霜","烈焰","星界","钻石","彩虹"]
const DEVICE_PANELS = ["smelt","forge","slot","upgrade"]
const PLAYER_UPGRADE_TITLES = {"income":"收益","forging":"锻造","strength":"矿车力量"}
const UPGRADE_SIGN_RANGE := 42.0
const SOUND_LEVELS = {
	"hammer": 0.55, "hammer-alt": 0.52, "forge-success": 0.48,
	"lucky": 0.48, "multi": 0.48,
	"forge-damage": 0.5, "forge-break": 0.5, "equip": 0.4,
	"smelt": 0.38, "upgrade": 0.45, "stone": 0.45, "collect": 0.34,
	"add-money": 0.6,
}
const MUSIC_LEVEL = 0.2
var state
var config: SimulatorConfig
var player := Node3D.new()
var animations: AnimationPlayer
var carried: MeshInstance3D
var slot_pads := []
var camera := Camera3D.new()
var cart := Node3D.new()
var slot_tops := []
var slot_upgrade_signs: Array[Node3D] = []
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
var extra_slot_depth := 0.0
var interaction_points: Array[InteractionPoint3D] = []
var ore_nodes := []
var slot_nodes := []
var gates := []
var gate_positions := PackedFloat64Array()
var track_end := 0.0
var guards := []
var drops := []
var game_hud
var previous_mode := "third-person"
var panel := WorkshopPanel.new()
var hud := Label.new()
var hud_hint := Label.new()
var notice := Label.new()
var expenses_button := Button.new()
var expenses_panel := PanelContainer.new()
var expenses_list := RichTextLabel.new()
var cart_exit := Button.new()
var cart_return := Button.new()
var audio := AudioStreamPlayer.new()
var music := AudioStreamPlayer.new()
var effects_volume := 100.0
var music_volume := 100.0
var sound_level := 1.0
var palette := {}
var cube := BoxMesh.new()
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
var feedback_until := 0.0
var current_slot := 0
var device_position := Vector3.ZERO
var device_distance := 0.0
var time := 0.0

func setup(project_state, c: SimulatorConfig) -> void:
	state = project_state
	config = c
	state.config = c
	for stage in range(1, int(c.get_entry("mineGateCurves").input.max) + 1):
		gate_positions.append(Rules.gate_z(c, stage))
	track_end = gate_positions[-1] + 2.0 * Rules.MINE_HALF_LENGTH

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
	add_interaction(self,pos,{"kind":kind,"title":title})

func add_interaction(parent: Node3D, pos: Vector3, data: Dictionary) -> InteractionPoint3D:
	var point := InteractionPoint3D.new()
	point.position=pos
	point.action_text=data.title
	point.activation_distance=interaction_distance(data.kind)
	point.set_meta("interaction",data)
	point.triggered.connect(func(_player: Node3D): interact())
	parent.add_child(point)
	interaction_points.append(point)
	return point

func add_slot_upgrade_sign(pos: Vector3, index: int) -> void:
	var sign = UpgradePanel.instantiate()
	sign.ui_scene=UpgradeButtons
	sign.panel_size=Vector2(2.33,0.39)
	sign.resolution=Vector2i(466,78)
	sign.allow_captured_mouse=true
	sign.transparent_background=true
	sign.top_level=true
	sign.transform=Transform3D(Basis(Vector3.UP,PI),to_global(pos+Vector3(0,1.05,2.08)))
	sign.hide()
	add_child(sign)
	sign.ui.get_node("Single").pressed.connect(upgrade_slot_from_sign.bind(index,false))
	sign.ui.get_node("All").pressed.connect(upgrade_slot_from_sign.bind(index,true))
	slot_upgrade_signs.append(sign)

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
	game_hud.panel_changed.connect(on_hud_panel_changed)
	player.add_to_group(&"player")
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
	add_child(preload("res://Simulator/Daylight.tscn").instantiate())
	extra_slot_depth = maxf(0, 6 * (ceili(state.data.slots.size() / 10.0) - 3))
	box(self,Vector3(0,-0.32,-16-extra_slot_depth/2),Vector3(46,0.64,70+extra_slot_depth),"29384a")
	box(self,Vector3(0,-0.17,-33-extra_slot_depth/2),Vector3(35,0.4,28+extra_slot_depth),"43586b")
	box(self,Vector3(0,-0.12,-16),Vector3(7,0.28,9),"43586b")
	for edge in [-19.7,19.7]:
		for z in range(-46-int(extra_slot_depth),15,4):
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
	for i in state.data.slots.size():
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
		add_slot_upgrade_sign(pos,i)
		add_interaction(self,pos,{"kind":"slot","index":i,"title":"武器槽 %d"%(i+1)})
	add_child(cart)
	cart.position=Vector3(-3.2,0.55,14)
	add_interaction(cart,Vector3.ZERO,{"kind":"cart","title":"上矿车"})
	box(cart,Vector3.DOWN*0.2,Vector3(1.64,0.3,2.25),"544338")
	for x in [-0.83,0.83]:
		box(cart,Vector3(x,0.08,0),Vector3(0.16,0.5,2.25),"ab7949")
		for z in [-0.72,0.72]: box(cart,Vector3(x,-0.35,z),Vector3(0.23,0.35,0.42),"2c3036")
	for z in [-1.05,1.05]: box(cart,Vector3(0,0.06,z),Vector3(1.65,0.45,0.16),"ab7949")
	add_child(rail_nodes)
	var stages := gate_positions.size()
	var middle:float=(track_end+19)*0.5
	box(self,Vector3(15.7,-0.32,middle),Vector3(29.4,0.64,track_end-19),"35495b")
	for x in [-7.4,31.4]:
		box(self,Vector3(x,2.7,middle),Vector3(0.58,5.4,track_end-19),"294153")
	box(self,Vector3(12,2.7,track_end),Vector3(38.8,5.4,0.55),"294153")
	for i in stages:
		var z := gate_positions[i]
		box(self,Vector3(15.9,0.025,z+16),Vector3(29,0.05,29),"387e75")
		box(self,Vector3(15.9,0.035,z+16),Vector3(19.28,0.07,19.28),"d59a62")
		box(self,Vector3(15.9,0.045,z+16),Vector3(19,0.09,19),"564539")
		if i>0:
			var required_strength: int = config.sample_curve_group_column("mineGateCurves","requiredStrength",i+1)
			sign_at(Vector3(-3.2,5.9,z),"第 %d 矿区 · 矿车力量 %d 级"%[i+1,required_strength],"fff1cb")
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
		var count := int(config.get_number("miningSpawnCount"))
		for j in count:
			var pos := Vector3(6.4+(j%5+0.5)*3.8,0.5,z+6.5+(floori(j/5.0)+0.5)*19/ceilf(count/5.0))
			var ore := box(self,pos,Vector3(1,1.28,1)*0.68,COLORS[0],crystal_mesh)
			ore.rotation=Vector3(0.12,j*0.8,0.18)
			var point := add_interaction(self,pos,{"kind":"ore","stage":i+1,"index":j,"title":"采矿"})
			point.enabled=false
			ore_nodes.append({"node":ore,"stage":i+1,"index":j,"interaction":point})
	add_child(audio)
	var music_stream: AudioStreamOggVorbis = preload("res://assets/audio/vivaldi-spring.ogg").duplicate()
	music_stream.loop=true
	music.stream=music_stream
	music.volume_linear=MUSIC_LEVEL
	add_child(music)
	music.play()
	var overlay := CanvasLayer.new()
	add_child(overlay)
	overlay.add_child(hud)
	overlay.add_child(panel)
	overlay.add_child(cart_exit)
	overlay.add_child(cart_return)
	overlay.add_child(notice)
	cart_exit.text="下车 · E"
	cart_exit.position=Vector2(14,100)
	cart_exit.size=Vector2(132,29)
	cart_exit.pressed.connect(interact)
	cart_return.text="一键返程"
	cart_return.position=Vector2(154,100)
	cart_return.size=Vector2(132,29)
	cart_return.pressed.connect(start_return)
	for button in [cart_exit,cart_return]:
		button.focus_mode=Control.FOCUS_NONE
	add_child_ui_hint()
	add_upgrade_expenses_ui(overlay)
	get_viewport().size_changed.connect(layout_status)
	layout_status()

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
	hud.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	hud.mouse_filter=Control.MOUSE_FILTER_IGNORE
	hud.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	hud.vertical_alignment=VERTICAL_ALIGNMENT_TOP
	backdrop.content_margin_top=6
	hud.custom_minimum_size.y=78
	hud.position=Vector2(14,14)
	hud.add_child(hud_hint)
	hud_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	hud_hint.offset_top=-24
	hud_hint.offset_bottom=-4
	hud_hint.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	hud_hint.add_theme_font_size_override("font_size",12)
	hud_hint.add_theme_color_override("font_color",Color("#b4c9d9"))
	hud_hint.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	notice.position=Vector2(16,136)
	notice.add_theme_color_override("font_color",Color("#ffd382"))
	notice.add_theme_color_override("font_outline_color",Color("#101c2a"))
	notice.add_theme_constant_override("outline_size",5)
	notice.mouse_filter=Control.MOUSE_FILTER_IGNORE

func layout_status() -> void:
	var width := get_viewport().get_visible_rect().size.x
	hud.size.x=minf(352,maxf(1,width-28))
	expenses_button.offset_top=14 if width>=538 else 162
	expenses_button.offset_bottom=expenses_button.offset_top+32

func add_upgrade_expenses_ui(overlay: CanvasLayer) -> void:
	overlay.add_child(expenses_button)
	expenses_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	expenses_button.offset_right=-14
	expenses_button.offset_left=-158
	expenses_button.text="升级花销 · L"
	expenses_button.focus_mode=Control.FOCUS_NONE
	expenses_button.pressed.connect(toggle_upgrade_expenses)
	overlay.add_child(expenses_panel)
	expenses_panel.anchor_left=0.12
	expenses_panel.anchor_right=0.88
	expenses_panel.anchor_top=0.18
	expenses_panel.anchor_bottom=0.82
	var backdrop: StyleBoxFlat = hud.get_theme_stylebox("normal").duplicate()
	for side in [SIDE_LEFT,SIDE_RIGHT,SIDE_TOP,SIDE_BOTTOM]:
		backdrop.set_content_margin(side,14)
	expenses_panel.add_theme_stylebox_override("panel",backdrop)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation",8)
	expenses_panel.add_child(body)
	var heading := Label.new()
	heading.text="升级花销"
	heading.add_theme_font_size_override("font_size",19)
	body.add_child(heading)
	expenses_list.size_flags_vertical=Control.SIZE_EXPAND_FILL
	expenses_list.selection_enabled=true
	expenses_list.add_theme_constant_override("line_separation",6)
	body.add_child(expenses_list)
	var close := Button.new()
	close.text="关闭"
	close.focus_mode=Control.FOCUS_NONE
	close.pressed.connect(leave_device)
	body.add_child(close)
	expenses_panel.hide()

func toggle_upgrade_expenses() -> void:
	if game_hud.opened!="": return
	if expenses_panel.visible:
		leave_device()
		return
	panel_name="upgradeExpenses"
	panel.hide()
	var rows := PackedStringArray()
	var expenses: Array = state.data.upgradeExpenses
	for i in range(expenses.size()-1,-1,-1):
		var entry: Dictionary = expenses[i]
		rows.append("%s升至 %d 级  ·  原价 %s  ·  实付 %s 金币" % [PLAYER_UPGRADE_TITLES[entry.kind],entry.level,
			SimulatorSystem.number_to_text(entry.price),SimulatorSystem.number_to_text(entry.paid)])
	expenses_list.text="\n".join(rows) if not rows.is_empty() else "暂无升级记录。"
	expenses_list.scroll_to_line(0)
	expenses_button.hide()
	expenses_panel.show()

func notify(message: String, result: String = "") -> void:
	if result in ["lucky", "multi"]:
		notice.add_theme_color_override("font_color", Color("#ffed65" if result == "lucky" else "#69f5ff"))
		notice.add_theme_font_size_override("font_size", 24)
	else:
		notice.add_theme_color_override("font_color", Color("#ffd382"))
		notice.remove_theme_font_size_override("font_size")
	feedback=message
	feedback_until=time+3.5

func rebuild_track(speed: float) -> void:
	for child in rail_nodes.get_children(): child.queue_free()
	gaps = Rules.gaps(gate_positions,speed)
	for track in 3:
		var start := 12.0
		for gap in gaps+[{"lane":track,"start":track_end,"end":track_end}]:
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

func migrate_track_z(z: float) -> float:
	if z < 28.0:
		return z
	var old_stage := floori((z - 28.0) / 36.0)
	var stage := mini(old_stage, gate_positions.size() - 1)
	return minf(track_end - 1.4, gate_positions[stage] + fposmod(z - 28.0, 36.0))

func apply_state() -> void:
	if state.data.version == 7:
		var saved_view: Dictionary = state.data.view
		saved_view.position[2] = migrate_track_z(saved_view.position[2])
		saved_view.cartZ = migrate_track_z(saved_view.get("cartZ", Rules.CART_BASE_Z))
		for drop in state.data.droppedOres:
			drop.position[2] = migrate_track_z(drop.position[2])
		state.data.version = 8
	var strength_limits: Dictionary = config.get_entry("strengthUpgradeCurves").input
	state.data.strengthLevel = clampi(state.data.strengthLevel, strength_limits.min, strength_limits.max)
	if state.data.forging:
		var work: Dictionary = state.data.forging
		var limits := Rules.forge_limits(config, work.forgeLevel)
		work.quality = maxi(work.quality, 1)
		if work.quality >= limits.cap:
			state.finish()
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
	feedback_until=0
	panel.hide()
	expenses_panel.hide()
	expenses_button.show()
	refresh_world()
	update_camera()

func sound(id: String) -> void:
	for ext in ["mp3","wav"]:
		var file: String = "res://assets/audio/"+id+"."+ext
		if ResourceLoader.exists(file):
			audio.stream=load(file)
			sound_level=SOUND_LEVELS.get(id,1.0)
			audio.volume_linear=sound_level*effects_volume/100.0
			audio.play()
			break

func on_hud_panel_changed(value: String) -> void:
	panel_name=value
	panel.hide()
	expenses_panel.hide()
	expenses_button.visible=value==""
	if value!="settings": return
	var content: VBoxContainer=game_hud.content
	var settings_rows:=content.get_children()
	var scroll:=ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	content.add_child(scroll)
	content.move_child(scroll,1)
	var options:=VBoxContainer.new()
	options.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scroll.add_child(options)
	for i in range(1,settings_rows.size()-1):
		settings_rows[i].reparent(options,false)
	add_volume_slider(options,"音效",effects_volume,func(volume: float):
		effects_volume=volume
		audio.volume_linear=sound_level*volume/100.0)
	add_volume_slider(options,"音乐",music_volume,func(volume: float):
		music_volume=volume
		music.volume_linear=MUSIC_LEVEL*volume/100.0)
	game_hud.layout()

func add_volume_slider(content: VBoxContainer, title: String, initial: float, on_change: Callable) -> void:
	var row:=HBoxContainer.new()
	var label:=Label.new()
	label.custom_minimum_size.x=84
	label.text="%s %d%%"%[title,roundi(initial)]
	row.add_child(label)
	var slider:=HSlider.new()
	slider.max_value=100
	slider.step=1
	slider.value=initial
	slider.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(slider)
	slider.value_changed.connect(func(volume: float):
		label.text="%s %d%%"%[title,roundi(volume)]
		on_change.call(volume))
	content.add_child(row)

func collect_slot_coins(slot: Dictionary) -> void:
	var amount:=floori(slot.cash)
	if amount<=0: return
	slot.cash-=amount
	state.data.coins+=amount
	sound("add-money")
	notify("收取金币 +"+SimulatorSystem.number_to_text(amount))

func upgrade_slot_weapon(weapon: Dictionary, all: bool) -> void:
	var level: int=weapon.level
	state.upgrade_weapon(weapon,all)
	if weapon.level>level:
		sound("upgrade")
		notify("武器升了 %d 级，达到 %d 级。"%[weapon.level-level,weapon.level] if all else "武器升级，金币产出提高。")

func upgrade_slot_from_sign(index: int, all: bool) -> void:
	if riding or panel_name!="" or game_hud.opened!="": return
	var slot: Dictionary=state.data.slots[index]
	if slot.unlocked and slot.weapon:
		upgrade_slot_weapon(slot.weapon,all)
		next_ui=0

func leave_device() -> void:
	panel_name=""
	panel.hide()
	expenses_panel.hide()
	expenses_button.show()

func choice(title: String, action: Callable, disabled := false, purchase := false) -> void:
	panel.choice(title,func(): action.call(); refresh_panel(),disabled,purchase)

func item_description(item: Dictionary, kind: String) -> String:
	var name: String=MUTATIONS[int(item.mutation)]
	if kind=="矿石": return "%d 级%s矿石"%[item.stage,name]
	return "%s剑胚 · %d 级 · 体型 %d%%"%[name,item.stage,item.size]

func refresh_panel() -> void:
	if panel_name not in DEVICE_PANELS:
		panel.hide()
		return
	var d: Dictionary=state.data
	var close_disabled := false
	match panel_name:
		"smelt":
			var job = d.smelting
			var ore_index:=selected_index("ores")
			if job and job.result:
				var description:=item_description(job.result,"剑胚")
				panel.begin("熔炉",description,true)
				choice("领取剑胚",func():
					state.smelt(-1)
					leave_device()
					notify("剑胚入包 · "+description))
			elif job:
				panel.begin("熔炉","在合适的位置出炉。越靠右，剑胚体型越大。",true)
				choice("出炉 · 锁定体型",func(): state.smelt(-1); sound("smelt"))
			else:
				panel.begin("熔炉",item_description(d.ores[ore_index],"矿石") if ore_index>=0 else "背包没有矿石。")
				choice("放入矿石",func(): state.smelt(selected_index("ores")),ore_index<0)
			if job: panel.meter(job.pointer,job.result!=null)
		"forge":
			if d.forged:
				var result: Dictionary=d.forged
				panel.begin("破损出炉" if result.broken else "打造完成",
					"品质 %d · %s · 体型 %d%%"%[result.quality,MUTATIONS[int(result.mutation)],result.size])
				choice("收下武器",func():
					state.forge(-1)
					sound("equip")
					leave_device()
					notify("拿到品质 %d 的武器，可以摆进基地槽位。"%result.quality))
			elif d.forging:
				var work: Dictionary=d.forging
				var limits := Rules.forge_limits(config, work.forgeLevel)
				var rates := Rules.forge_rates(config, work, limits.base)
				var progress := "品质 %d / %d · 剑胚 %d 级 · 锻造 %d 级"%[work.quality,limits.cap,work.blank.stage,work.forgeLevel]
				var chances:="升品 %s%% · 不变 %s%% · 破损 %s%% · 消失 %s%%"%[
					SimulatorSystem.number_to_text(rates.success),SimulatorSystem.number_to_text(rates.unchanged),
					SimulatorSystem.number_to_text(rates.broken),SimulatorSystem.number_to_text(rates.destroy)]
				if rates.lucky > 0: chances += " · 幸运 %s%%" % SimulatorSystem.number_to_text(rates.lucky)
				panel.begin("锻造台",progress+"\n"+chances)
				close_disabled=hammer_time>0
				choice("正在敲打…" if close_disabled else "敲打",func(): hammer_time=0.8; sound("hammer"),close_disabled)
				choice("完成武器",func(): state.finish(),close_disabled)
			else:
				var blank_index:=selected_index("blanks")
				panel.begin("锻造台",item_description(d.blanks[blank_index],"剑胚") if blank_index>=0 else "回熔炉制成新的剑胚，就可以再次打造。")
				if blank_index>=0: choice("放入剑胚",func(): state.forge(selected_index("blanks")))
		"slot":
			var slot: Dictionary=d.slots[current_slot]
			var title:="武器槽位 %d%s"%[current_slot+1," · 安全" if current_slot%10>=8 else ""]
			if not slot.unlocked:
				var cost: float = config.sample_curve("slotUnlockCurve",current_slot+1)
				panel.begin(title,"此槽位待解锁 · %s 金币"%SimulatorSystem.number_to_text(cost))
				choice("解锁槽位",func():
					if state.pay(cost):
						slot.unlocked=true
						sound("upgrade")
						notify("已解锁槽位。"),not is_finite(cost) or d.coins<cost,true)
			else:
				var weapon = slot.weapon
				var index:=selected_index("weapons")
				panel.begin(title,"品质 %d · 等级 %d · %s 金币/秒\n待收 %s"%[
					weapon.quality,weapon.level,SimulatorSystem.number_to_text(state.income(weapon)),SimulatorSystem.number_to_text(floorf(slot.cash))]
					if weapon else "将背包里的成品摆在这里，开始产出金币。")
				var equip_label:="背包没有成品" if index<0 else "%s品质 %d 武器"%["换成" if weapon else "摆放",d.weapons[index].quality]
				choice(equip_label,func():
					var i:=selected_index("weapons")
					if i<0: return
					var w=d.weapons.pop_at(i)
					if slot.weapon: d.weapons.append(slot.weapon)
					slot.weapon=w
					sound("equip")
					notify("武器已入槽，正在产出金币。"),index<0)
				choice("离开",leave_device)
				if weapon:
					var cost: float=state.weapon_upgrade_cost(weapon)
					var disabled: bool=not is_finite(cost) or d.coins<cost
					choice("已满级" if not is_finite(cost) else "升级 · %s 金币"%SimulatorSystem.number_to_text(cost),func(): upgrade_slot_weapon(weapon,false),disabled,true)
					choice("一键升级",func(): upgrade_slot_weapon(weapon,true),disabled,true)
					choice("取回武器",func(): d.weapons.append(weapon); slot.weapon=null)
				if slot.cash>=1:
					choice("收取 %s 金币"%SimulatorSystem.number_to_text(floorf(slot.cash)),func(): collect_slot_coins(slot))
				panel.finish()
				return
		"upgrade":
			var income: float = config.sample_curve_group_column("incomeUpgradeCurves","effect",d.incomeLevel)
			var speed := Rules.cart_speed(config,d.strengthLevel)
			var carry_prices := PackedStringArray()
			var carry_input: Dictionary = config.get_entry("carryUpgradePriceCurve").input
			for tier in range(carry_input.min,carry_input.max+1):
				carry_prices.append("%s 金币"%SimulatorSystem.number_to_text(state.carry_upgrade_price(tier)))
			panel.begin("玩家升级","收益倍率 ×%s · 锻造 %d 级\n矿车力量 %d 级 · 车速 %s stud/秒\n携带量各档报价：%s"%[
				SimulatorSystem.number_to_text(income),d.forgingLevel,d.strengthLevel,SimulatorSystem.number_to_text(speed)," / ".join(carry_prices)])
			for kind in PLAYER_UPGRADE_TITLES:
				var title: String=PLAYER_UPGRADE_TITLES[kind]
				var level: int=d[kind+"Level"]
				var cost: float=state.upgrade_charge(state.player_upgrade_cost(kind))
				var full:=level>=int(state.player_upgrade_limit(kind))
				var label:=title+"已满级"
				if not full:
					if is_finite(cost):
						label="%s升至 %d 级 · %s 金币"%[title,level+1,SimulatorSystem.number_to_text(cost)]
					else:
						label="%s · 三项均达第%d大级解锁"%[title,state.player_upgrade_lock(kind)]
				choice(label,func():
					state.upgrade_player(kind)
					if d[kind+"Level"]>level:
						sound("upgrade")
						notify("%s升至 %d 级。"%[title,level+1]),not is_finite(cost) or d.coins<cost,true)
	choice("离开",leave_device,close_disabled)
	panel.finish()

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
	if panel_name!="" or game_hud.opened!="": return
	if riding:
		dismount()
		return
	var point := InteractionPoint3D.closest_point(player)
	if point==null: return
	var target: Dictionary=point.get_meta("interaction").duplicate()
	target.pos=to_local(point.global_position)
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
				cooldown=config.get_number("mineHitSeconds")
		"drop":
			if not state.data.carriedOre:
				state.data.carriedOre=state.data.droppedOres.pop_at(target.index).ore
		_:
			var d: Dictionary=state.data
			if target.kind=="smelt" and not d.smelting and d.ores.is_empty():
				notify("先采集一块矿石带回基地。")
				return
			if target.kind=="forge" and not d.forging and not d.forged and d.blanks.is_empty():
				notify("先在熔炉制成剑胚。")
				return
			panel_name=target.kind
			current_slot=target.get("index",0)
			device_position=target.pos
			device_distance=interaction_distance(panel_name)
	refresh_panel()

func dismount() -> void:
	riding=false
	returning=false
	player.position=dismount_position()
	if cart.position.z<=16: deliver()

func start_return() -> void:
	if riding and panel_name=="": returning=true

func interaction_distance(kind: String) -> float:
	match kind:
		"smelt","forge": return 3.0
		"upgrade": return 3.2
		"slot": return 1.85
		"ore","drop": return 2.1
		_: return 3.0

func update_work(dt: float) -> void:
	if hammer_time>0:
		hammer_time=maxf(0,hammer_time-dt)
		if hammer_time==0 and state.data.forging:
			var previous_quality: int = state.data.forging.quality
			var result: String=state.hammer()
			sound(result)
			match result:
				"forge-success","lucky","multi":
					var current_quality: int = state.data.forged.quality if state.data.forged else state.data.forging.quality
					var increase := current_quality - previous_quality
					var label := "幸运一锤" if result == "lucky" else ("多重锻造" if result == "multi" else "敲击成功")
					var message := "%s，品质 +%d。" % [label, increase]
					if result in ["lucky", "multi"]:
						message = "%s！品质 %d → %d（+%d）" % [label, previous_quality, current_quality, increase]
					notify(message + "达到上限，自动出炉！" if state.data.forged else message, result)
				"hammer": notify("品质维持不变。")
				"forge-damage": notify("破损出炉，仍可领取成品。")
				"forge-break": notify("这次敲击使武器损毁。")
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
		cooldown+=config.get_number("mineHitSeconds")

func pointer_lock_policy() -> String:
	if panel_name!="": return ""
	if mode=="first-person": return "click"
	if mode=="third-person" and shift_lock_enabled: return "shift"
	return ""

func _unhandled_input(event: InputEvent) -> void:
	if panel_name in ["","inventory"] and event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_RIGHT or get_meta("pointer_locked",false)):
		if mode=="third-person":
			orbit_yaw+=event.relative.x*0.004
			orbit_beta=clampf(orbit_beta-event.relative.y*0.004,0.02,PI-0.02)
		elif mode=="first-person":
			first_yaw+=event.relative.x*0.004
			first_pitch=clampf(first_pitch-event.relative.y*0.004,-1.55,1.55)
	if panel_name not in ["settings","upgradeExpenses"] and mode=="third-person" and event is InputEventMouseButton and event.pressed:
		if event.button_index==MOUSE_BUTTON_WHEEL_UP: orbit_radius=maxf(5,orbit_radius-1)
		if event.button_index==MOUSE_BUTTON_WHEEL_DOWN: orbit_radius=minf(13,orbit_radius+1)
	if not event is InputEventKey or not event.pressed or event.echo: return
	match event.keycode:
		KEY_E: if riding: interact()
		KEY_SPACE: if not riding and player.position.y<=0.02: jump_speed=6.0
		KEY_A,KEY_LEFT: if riding: lane=maxi(0,lane-1)
		KEY_D,KEY_RIGHT: if riding: lane=mini(2,lane+1)
		KEY_R: start_return()
		KEY_L: toggle_upgrade_expenses()

func drive(dt: float, speed: float) -> void:
	var dir:=int(Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP))-int(Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN))
	if returning:
		dir=-1
		speed*=config.get_number("cartReturnSpeedMultiplier")
		for gap in gaps:
			if gap.lane==lane and gap.start<=cart.position.z and gap.end>=cart.position.z-speed*0.65:
				lane=2 if lane==1 else 1
				break
		if not is_equal_approx(cart.position.x,LANES[lane]): dir=0
	var z:=clampf(cart.position.z+dir*speed*dt,Rules.CART_BASE_Z,track_end-1.4)
	var x:=move_toward(cart.position.x,LANES[lane],15*dt)
	var stage:int=state.data.openedThrough+1
	if stage<=gate_positions.size() and z>=gate_positions[stage-1]-1.55:
		if state.data.strengthLevel>=config.sample_curve_group_column("mineGateCurves","requiredStrength",stage): state.data.openedThrough=stage
		else: z=gate_positions[stage-1]-1.55; notify("矿车力量不足 · 矿石门需要 %d 级"%config.sample_curve_group_column("mineGateCurves","requiredStrength",stage))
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
			notify("断轨坠落，已返回基地")
			return
	cart.position=Vector3(x,0.55,z)
	player.position=cart.position+Vector3.UP*0.55
	if returning and z<=14: dismount()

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
			var mutation: String=MUTATIONS[int(item.mutation)]
			var multiplier: float = config.sample_curve_group_column("mutationCurves","incomeMultiplier",item.mutation+1)
			var variant_text:="%s ×%s"%[mutation,SimulatorSystem.number_to_text(multiplier)]
			var entry:={"id":str(int(item.id))}
			match group:
				"ores":
					entry.merge({"name":"矿%d · %s"%[item.stage,variant_text],"slotText":"矿%d\n%s"%[item.stage,variant_text],"description":"在个人基地的熔炉制成剑胚。","attributes":{"矿石等级":int(item.stage),"变异":variant_text}})
				"blanks":
					entry.merge({"name":"%d 级剑胚"%item.stage,"slotText":"剑胚\n体型 %d%%\n%s"%[item.size,variant_text],"attributes":{"体型":"%d%%"%item.size,"变异":variant_text,"等级":int(item.stage)}})
				"weapons":
					var rate:=SimulatorSystem.number_to_text(state.income(item))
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
				var hp: float = config.sample_curve_group_column("mineGateCurves","oreHealth",item.stage)
				label.position=item.node.position+Vector3.UP*1.05
				label.text="矿%d · %s ×%s\n血量 %d/%d"%[item.stage,MUTATIONS[int(spot.mutation)],SimulatorSystem.number_to_text(config.sample_curve_group_column("mutationCurves","incomeMultiplier",spot.mutation+1)),spot.get("health",hp),hp]
				label.modulate=Color("fff1cb" if spot.mutation==0 else color)
				label.show()
				labels_used+=1
	for i in range(labels_used,ore_labels.size()): ore_labels[i].hide()
	for i in gates.size(): gates[i].visible=i+1>d.openedThrough
	var total_income:=0.0
	for i in slot_nodes.size():
		slot_nodes[i].visible=d.slots[i].weapon!=null
		slot_tops[i].material_override=material("728fa8" if d.slots[i].unlocked else "393c51")
		slot_pads[i].material_override=material("57d47a" if d.slots[i].cash>=1 else "527364")
		var weapon=d.slots[i].weapon
		var upgrade_sign = slot_upgrade_signs[i]
		if weapon!=null and d.slots[i].unlocked:
			var cost: float=state.weapon_upgrade_cost(weapon)
			var can_upgrade: bool=is_finite(cost) and d.coins>=cost
			upgrade_sign.ui.get_node("Single").disabled=not can_upgrade
			upgrade_sign.ui.get_node("All").disabled=not can_upgrade
		weapon_labels[i].visible=weapon!=null
		if weapon:
			var income: float=state.income(weapon)
			total_income+=income
			var size:float=weapon.size/100.0
			slot_nodes[i].material_override=material(COLORS[int(weapon.mutation)])
			slot_nodes[i].scale=Vector3(0.5,0.66,0.5)*size
			slot_nodes[i].position.y=0.45+0.33*size
			weapon_labels[i].position.y=1.03+0.66*size
			weapon_labels[i].text="Q.%d · Lv.%d · %d%%\n%s/秒"%[weapon.quality,weapon.level,weapon.size,SimulatorSystem.number_to_text(income)]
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
	while drops.size()>d.droppedOres.size():
		var drop = drops.pop_back()
		interaction_points.erase(drop.get_child(0))
		drop.hide()
		drop.queue_free()
	while drops.size()<d.droppedOres.size():
		var drop := box(self,Vector3.ZERO,Vector3.ONE*0.46,COLORS[0],crystal_mesh)
		add_interaction(drop,Vector3.ZERO,{"kind":"drop","index":drops.size(),"title":"拾取矿石"})
		drops.append(drop)
	for i in drops.size():
		var p:Array=d.droppedOres[i].position
		drops[i].position=Vector3(p[0],0.4,p[2])
		drops[i].material_override=material(COLORS[int(d.droppedOres[i].ore.mutation)])
	var point := InteractionPoint3D.closest_point(player)
	var target: Dictionary=point.get_meta("interaction") if point!=null else {}
	var entered := -1
	if not riding:
		for i in slot_pads.size():
			if player.position.distance_to(slot_pads[i].position)<=0.67:
				entered=i
				break
	if entered>=0 and entered!=collected_slot:
		collect_slot_coins(d.slots[entered])
	collected_slot=entered
	cart_exit.visible=riding and panel_name==""
	cart_return.visible=cart_exit.visible and not returning and cart.position.z>14
	var hint:="WASD 移动 · 右键转视角 · E 交互"
	if panel_name in DEVICE_PANELS: hint="WASD 移动 · 离开交互范围自动关闭"
	elif returning: hint="返程中 · E 下车"
	elif riding: hint="W 前进 · A/D 换轨 · E 下车"
	elif d.carriedOre: hint="正在搬矿 · 靠近矿车搭乘返程"
	elif not mining.is_empty():
		hint="正在开采 · 每 %s 秒造成 %d 点伤害"%[SimulatorSystem.number_to_text(config.get_number("mineHitSeconds")),state.mine_damage(config.sample_curve_group_column("mineGateCurves","requiredStrength",mining.stage))]
	elif target.get("kind")=="ore":
		var spots: Array=d.mines[target.stage-1]
		var available:=0
		for spot in spots:
			if spot.has("mutation"): available+=1
		var seconds:=maxi(0,ceili(d.mineRefreshAt/1000.0-Time.get_unix_time_from_system()))
		hint="矿石 %d/%d · 刷新 %d:%02d · E 开采"%[available,spots.size(),floori(seconds/60.0),seconds%60]
	var income_rate: float = config.sample_curve_group_column("incomeUpgradeCurves","effect",d.incomeLevel)
	hud.text="力量 %d · 车速 %s stud/秒 · 锻造 %d · 收益 ×%s\n已开放 %d 个矿区 · 金币 %s (+%s/秒)"%[
		d.strengthLevel,SimulatorSystem.number_to_text(Rules.cart_speed(config,d.strengthLevel)),d.forgingLevel,SimulatorSystem.number_to_text(income_rate),d.openedThrough,SimulatorSystem.number_to_text(d.coins),SimulatorSystem.number_to_text(total_income)]
	hud_hint.text=hint
	notice.text=feedback if time<feedback_until else ""
	refresh_panel()

func _physics_process(dt: float) -> void:
	var d: Dictionary=state.data
	var last_position:=player.position
	state.tick(dt)
	time+=dt
	update_work(dt)
	var swing:=sin(PI*clampf(hammer_time/0.8,0,1))
	hammer.position.y=1.88-0.50*swing
	hammer.rotation.z=-1.22*swing
	var speed := Rules.cart_speed(config,d.strengthLevel) * Rules.TRACK_UNITS_PER_STUD
	if speed!=last_speed: rebuild_track(speed)
	if riding: drive(dt,speed)
	else:
		var right:=int(Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT))-int(Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT))
		var forward:=int(Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP))-int(Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN))
		var motion:=Vector3(right,0,forward)
		var heading:=first_yaw if mode=="first-person" else (0.0 if mode=="top-down" else orbit_yaw)
		var direction:=motion.normalized().rotated(Vector3.UP,heading)
		if direction!=Vector3.ZERO: yaw=atan2(direction.x,direction.z)
		player.position+=direction*dt*7.2
		# The original entrance barrier admits the cart; walking stays on its current side.
		if last_position.z<19: player.position.z=minf(player.position.z,18.4)
		else: player.position.z=maxf(player.position.z,19.6)
		player.position.x=clampf(player.position.x,-6.8 if player.position.z>19 else -19.0,30.8 if player.position.z>19 else 19.0)
		var walk_end := gate_positions[d.openedThrough]-1.6 if d.openedThrough<gate_positions.size() else track_end-0.6
		player.position.z=clampf(player.position.z,-50.6-extra_slot_depth,walk_end)
		jump_speed-=18*dt
		player.position.y=maxf(0,player.position.y+jump_speed*dt)
		if player.position.y<=0: jump_speed=0
		if player.position.z<16 and d.carriedOre: deliver()
		if panel.visible and player.position.distance_to(device_position)>device_distance:
			leave_device()
	for i in guards.size():
		var guard:Node3D=guards[i]
		var origin:=Vector3(16,1,gate_positions[i]+Rules.MINE_HALF_LENGTH)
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
			notify("被守卫弹开")
	update_camera()
	var interaction_enabled: bool = not riding and panel_name=="" and game_hud.opened==""
	for point in interaction_points:
		var data: Dictionary=point.get_meta("interaction")
		point.enabled=interaction_enabled and (data.kind!="ore" or (data.stage<=d.openedThrough and d.mines[data.stage-1][data.index].has("mutation")))
	for i in slot_upgrade_signs.size():
		var sign = slot_upgrade_signs[i]
		sign.visible=d.slots[i].unlocked and d.slots[i].weapon!=null and camera.global_position.distance_squared_to(sign.global_position)<UPGRADE_SIGN_RANGE*UPGRADE_SIGN_RANGE
		sign.input_enabled=interaction_enabled
	if panel_name=="smelt" and d.smelting:
		panel.meter(d.smelting.pointer,d.smelting.result!=null)
	if animations:
		var clip: StringName = "Jump_Full_Short" if player.position.y>0.1 and not riding else ("Walking_B" if not riding and last_position.distance_squared_to(player.position)>0.00001 else "Idle_A")
		if animations.current_animation!=clip and animations.has_animation(clip):
			animations.get_animation(clip).loop_mode=Animation.LOOP_LINEAR
			animations.play(clip,0.15)
	next_ui-=dt
	if next_ui<=0: refresh_world(); next_ui=0.12
