extends Node3D

signal triggered(player: Node3D)

const POINT_GROUP := &"simulator_interaction_points"

@export var action_text := "交互"
@export_range(0.1, 100.0, 0.1, "or_greater") var activation_distance := 2.5
@export var interaction_key: Key = KEY_E
@export var use_physical_key := false
@export var player_group: StringName = &"player"
@export var enabled := true
@export var show_prompt := true

var _prompt: Label3D


func _ready() -> void:
	add_to_group(POINT_GROUP)
	_prompt = Label3D.new()
	_prompt.name = "Prompt"
	_prompt.position.y = 0.45
	_prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_prompt.font_size = 32
	_prompt.outline_size = 8
	_prompt.pixel_size = 0.003
	_prompt.hide()
	add_child(_prompt)


func _physics_process(_delta: float) -> void:
	var player := _player_in_range() if show_prompt else null
	_prompt.visible = player != null and closest_point(player) == self
	if _prompt.visible:
		_prompt.text = "%s · %s" % [OS.get_keycode_string(interaction_key), action_text]


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or key.ctrl_pressed or key.alt_pressed or key.meta_pressed:
		return
	var pressed_key := key.physical_keycode if use_physical_key and key.physical_keycode != 0 else key.keycode
	if pressed_key != interaction_key:
		return
	var player := _player_in_range()
	if player == null or closest_point(player) != self:
		return
	get_viewport().set_input_as_handled()
	triggered.emit(player)


func _player_in_range() -> Node3D:
	if not enabled or not is_visible_in_tree() or not can_process():
		return null
	for node in get_tree().get_nodes_in_group(player_group):
		if node is Node3D and node.get_world_3d() == get_world_3d():
			if global_position.distance_squared_to(node.global_position) <= activation_distance * activation_distance:
				return node
	return null


static func closest_point(player: Node3D) -> Node3D:
	var nearest: Node3D
	var nearest_distance := INF
	for point in player.get_tree().get_nodes_in_group(POINT_GROUP):
		if point.get_viewport() != player.get_viewport() or point._player_in_range() != player:
			continue
		var distance: float = point.global_position.distance_squared_to(player.global_position)
		if distance < nearest_distance:
			nearest = point
			nearest_distance = distance
	return nearest
