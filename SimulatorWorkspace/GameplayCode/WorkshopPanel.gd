extends PanelContainer

const Rules = preload("res://Rules.gd")
const PurchaseTheme = preload("res://PurchaseButtonTheme.tres")
const BAND_COLORS = ["709aa4", "52c0a1", "7699f6", "fac45b"]

var heading := Label.new()
var info := Label.new()
var gauge := Control.new()
var bands: Array[ColorRect] = []
var marker := ColorRect.new()
var buttons: Array[Button] = []
var regular_button_themes: Array[Theme] = []
var actions: Array[Callable] = []
var choice_count := 0

func _ready() -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#131e30f2")
	style.border_color = Color("#496579")
	style.set_border_width_all(1)
	style.set_corner_radius_all(13)
	for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		style.set_content_margin(side, 12)
	add_theme_stylebox_override("panel", style)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 5)
	add_child(body)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 19)
	body.add_child(heading)
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size.y = 45
	info.add_theme_font_size_override("font_size", 14)
	info.add_theme_color_override("font_color", Color("#c5d8e5"))
	body.add_child(info)
	gauge.custom_minimum_size.y = 20
	gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(gauge)
	var start := 0.0
	for i in BAND_COLORS.size():
		var band := ColorRect.new()
		band.color = Color(BAND_COLORS[i])
		band.mouse_filter = Control.MOUSE_FILTER_IGNORE
		gauge.add_child(band)
		band.anchor_left = start
		band.anchor_right = Rules.SIZE_BANDS[i]
		band.anchor_bottom = 1
		start = Rules.SIZE_BANDS[i]
		bands.append(band)
	marker.color = Color.WHITE
	marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gauge.add_child(marker)
	marker.anchor_bottom = 1
	gauge.resized.connect(place_marker)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 5)
	body.add_child(grid)
	for i in 6:
		var button := Button.new()
		button.custom_minimum_size.y = 34
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.focus_mode = Control.FOCUS_NONE
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.add_theme_font_size_override("font_size", 14)
		var regular_theme := Theme.new()
		for state in ["normal", "hover", "pressed", "disabled"]:
			var button_style := StyleBoxFlat.new()
			button_style.bg_color = Color("#377c7c" if i%2==0 else "#354862")
			if state == "hover": button_style.bg_color = button_style.bg_color.lightened(0.15)
			if state == "pressed" or state == "disabled": button_style.bg_color = button_style.bg_color.darkened(0.3)
			button_style.set_corner_radius_all(6)
			for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
				button_style.set_content_margin(side, 4)
			regular_theme.set_stylebox(state, "Button", button_style)
		regular_button_themes.append(regular_theme)
		button.pressed.connect(func(): actions[i].call())
		grid.add_child(button)
		buttons.append(button)
	get_viewport().size_changed.connect(layout)
	minimum_size_changed.connect(layout, CONNECT_DEFERRED)
	hide()

func begin(title: String, text: String, has_meter := false) -> void:
	heading.text = title
	info.text = text
	gauge.visible = has_meter
	choice_count = 0
	actions.clear()

func choice(title: String, action: Callable, disabled := false, purchase := false) -> void:
	var button := buttons[choice_count]
	var button_theme := PurchaseTheme if purchase else regular_button_themes[choice_count]
	if button.theme != button_theme:
		button.theme = button_theme
	button.text = title
	button.disabled = disabled
	button.show()
	actions.append(action)
	choice_count += 1

func finish() -> void:
	for i in range(choice_count, buttons.size()): buttons[i].hide()
	if not visible:
		show()
		layout()

func layout() -> void:
	if not visible: return
	var viewport_size := get_viewport_rect().size
	var narrow := viewport_size.x < 830
	size.x = viewport_size.x * 0.88 if narrow else 402.0
	size.y = 0
	position.x = (viewport_size.x - size.x) * 0.5 if narrow else viewport_size.x - size.x - 16
	position.y = maxf(8, viewport_size.y - size.y - 68 if narrow else (viewport_size.y - size.y) * 0.5)

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and is_inside_tree() and visible:
		var viewport_size := get_viewport_rect().size
		position.y = maxf(8, viewport_size.y - size.y - 68 if viewport_size.x < 830 else (viewport_size.y - size.y) * 0.5)

func meter(pointer: float, locked: bool) -> void:
	marker.set_meta("pointer", pointer)
	place_marker()
	var hit := Rules.size_band(pointer)
	for i in bands.size():
		bands[i].modulate.a = 0.32 if locked and i != hit else 1.0

func place_marker() -> void:
	var left := clampf(gauge.size.x * marker.get_meta("pointer", 0.0) - 2, 0, maxf(0, gauge.size.x - 4))
	marker.offset_left = left
	marker.offset_right = left + 4
