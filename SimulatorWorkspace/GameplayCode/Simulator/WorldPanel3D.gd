extends Node3D

const PANEL_LAYER := 1 << 31
const OUTSIDE := Vector2(-1, -1)

@export var ui_scene: PackedScene
@export var panel_size := Vector2(1.6, 0.9)
@export var resolution := Vector2i(640, 360)
@export_flags_3d_physics var occlusion_mask := 1
@export var allow_captured_mouse := false
@export var transparent_background := false

var input_enabled := true

var ui: Control
var _hit_area: Area3D
var _pending: Array[InputEventMouse] = []
var _hovered := false
var _pressed := false

@onready var _viewport: SubViewport = $UIViewport
@onready var _surface: MeshInstance3D = $Surface


func _ready() -> void:
	if ui_scene == null:
		set_process_unhandled_input(false)
		set_physics_process(false)
		return
	var content := ui_scene.instantiate()
	if not content is Control:
		push_error("WorldPanel3D: ui_scene must have a Control root.")
		content.free()
		set_process_unhandled_input(false)
		set_physics_process(false)
		return
	ui = content
	_viewport.size = resolution.max(Vector2i(2, 2))
	_viewport.transparent_bg = transparent_background
	_viewport.add_child(ui)
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel_size = panel_size.max(Vector2(0.01, 0.01))
	_surface.mesh.size = panel_size

	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if transparent_background:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_texture = _viewport.get_texture()
	_surface.material_override = material

	_hit_area = Area3D.new()
	_hit_area.collision_layer = PANEL_LAYER if is_visible_in_tree() else 0
	_hit_area.collision_mask = 0
	_hit_area.monitoring = false
	_hit_area.monitorable = false
	_hit_area.input_ray_pickable = false
	var box := BoxShape3D.new()
	box.size = Vector3(panel_size.x, panel_size.y, 0.01)
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.position.z = -0.005
	_hit_area.add_child(shape)
	add_child(_hit_area)
	visibility_changed.connect(_update_visibility)
	get_window().mouse_exited.connect(_cancel_pointer)
	get_window().focus_exited.connect(_cancel_pointer)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		_pending.append(event)


func _physics_process(_delta: float) -> void:
	if not input_enabled or not is_visible_in_tree() or (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not allow_captured_mouse):
		_cancel_pointer()
		return
	for event in _pending:
		_route_pointer(event)
	_pending.clear()


func _route_pointer(event: InputEventMouse) -> void:
	var screen_position := get_viewport().get_visible_rect().get_center() if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else event.position
	var position := _ui_position(screen_position)
	var inside := position != OUTSIDE
	if inside != _hovered:
		_hovered = inside
		if inside:
			_viewport.notification(NOTIFICATION_VP_MOUSE_ENTER)
		else:
			_leave_viewport()
	if event is InputEventMouseButton:
		if event.pressed:
			if not inside: return
			_pressed = true
		else:
			if not _pressed: return
			_pressed = false
	elif not inside and not _pressed:
		return
	_forward(event.duplicate() as InputEventMouse, position)


func _forward(event: InputEventMouse, position: Vector2) -> void:
	event.position = position
	event.global_position = position
	_viewport.push_input(event, true)


func _leave_viewport() -> void:
	var motion := InputEventMouseMotion.new()
	if _pressed:
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	_forward(motion, OUTSIDE)
	_viewport.notification(NOTIFICATION_VP_MOUSE_EXIT)


func _ui_position(screen_position: Vector2) -> Vector2:
	var camera := get_viewport().get_camera_3d()
	if camera == null: return OUTSIDE
	var origin := camera.project_ray_origin(screen_position)
	var direction := camera.project_ray_normal(screen_position)
	if to_local(origin + direction).z >= to_local(origin).z: return OUTSIDE
	var ray := PhysicsRayQueryParameters3D.create(origin, origin + direction * camera.far, occlusion_mask | PANEL_LAYER)
	ray.collide_with_areas = true
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.get("collider") != _hit_area: return OUTSIDE
	var local := to_local(hit.position)
	var uv := Vector2(local.x, -local.y) / panel_size + Vector2(0.5, 0.5)
	return (uv * Vector2(_viewport.size)).clamp(Vector2.ZERO, Vector2(_viewport.size) - Vector2.ONE)


func _cancel_pointer() -> void:
	_pending.clear()
	if _hovered:
		_hovered = false
		_leave_viewport()
	if _pressed:
		_pressed = false
		var release := InputEventMouseButton.new()
		release.button_index = MOUSE_BUTTON_LEFT
		_forward(release, OUTSIDE)


func _update_visibility() -> void:
	var visible_now := is_visible_in_tree()
	_hit_area.set_deferred("collision_layer", PANEL_LAYER if visible_now else 0)
	if not visible_now:
		_cancel_pointer()
