extends Control

## 复盘 UI：第 N 手动作、右侧可滑动点选的棋谱列表、底部控制条。
## 只负责显示与发出信号，不处理规则、回放或回合。

signal prev_pressed
signal next_pressed
signal auto_pressed
signal continue_pressed(use_ai: bool)
signal move_selected(ply: int)

const Record = preload("res://script/core/record.gd")
const MOBILE_MARGIN := 20.0

var _move_info: Label = null
var _list_panel: VBoxContainer = null
var _move_scroll: ScrollContainer = null
var _move_box: VBoxContainer = null
var _move_buttons: Array[Button] = []
var _move_group: ButtonGroup = null
var _bar: HBoxContainer = null
var _prev: Button = null
var _next: Button = null
var _auto: Button = null
var _continue_local: Button = null
var _continue_ai: Button = null
var _touch_scrolling: bool = false


func setup_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_move_group = ButtonGroup.new()

	_move_info = Label.new()
	_move_info.position = Vector2(38, 184)
	_move_info.size = Vector2(1440, 40)
	_move_info.add_theme_font_size_override("font_size", 24)
	_move_info.add_theme_color_override("font_color", Color(0.22, 0.16, 0.1))
	add_child(_move_info)

	# 右侧棋谱列表：ScrollContainer + 按钮，支持手指拖动滚动。
	_list_panel = VBoxContainer.new()
	_list_panel.anchor_left = 1.0
	_list_panel.anchor_right = 1.0
	_list_panel.anchor_top = 0.0
	_list_panel.anchor_bottom = 1.0
	_list_panel.offset_left = -420.0
	_list_panel.offset_right = -40.0
	_list_panel.offset_top = 170.0
	_list_panel.offset_bottom = -40.0
	_list_panel.add_theme_constant_override("separation", 8)
	add_child(_list_panel)

	var list_title := Label.new()
	list_title.text = "棋谱"
	list_title.add_theme_font_size_override("font_size", 24)
	list_title.add_theme_color_override("font_color", Color(0.22, 0.16, 0.1))
	_list_panel.add_child(list_title)

	_move_scroll = ScrollContainer.new()
	_move_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_move_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_move_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_move_scroll.scroll_deadzone = 10
	_move_scroll.add_theme_stylebox_override("panel", _make_list_bg())
	_list_panel.add_child(_move_scroll)

	_move_box = VBoxContainer.new()
	_move_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_move_box.add_theme_constant_override("separation", 2)
	_move_scroll.add_child(_move_box)

	_bar = HBoxContainer.new()
	_bar.name = "ReplayBar"
	_bar.anchor_left = 0.5
	_bar.anchor_right = 0.5
	_bar.anchor_top = 1.0
	_bar.anchor_bottom = 1.0
	_bar.offset_left = -500.0
	_bar.offset_right = 500.0
	_bar.offset_top = -92.0
	_bar.offset_bottom = -32.0
	_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	_bar.add_theme_constant_override("separation", 14)
	add_child(_bar)

	_prev = _make_button("上一步", _bar)
	_next = _make_button("下一步", _bar)
	_auto = _make_button("自动播放", _bar)
	_continue_local = _make_button("继续对局（本地）", _bar)
	_continue_ai = _make_button("继续对局（AI）", _bar)
	_continue_local.custom_minimum_size = Vector2(220, 48)
	_continue_ai.custom_minimum_size = Vector2(220, 48)
	_prev.pressed.connect(func(): prev_pressed.emit())
	_next.pressed.connect(func(): next_pressed.emit())
	_auto.pressed.connect(func(): auto_pressed.emit())
	_continue_local.pressed.connect(func(): continue_pressed.emit(false))
	_continue_ai.pressed.connect(func(): continue_pressed.emit(true))

	if OS.has_feature("mobile"):
		_move_info.offset_left += MOBILE_MARGIN
		_move_info.offset_right += MOBILE_MARGIN
		_list_panel.offset_left -= MOBILE_MARGIN
		_list_panel.offset_right -= MOBILE_MARGIN
		_bar.offset_top -= 16.0
		_bar.offset_bottom -= 16.0

	hide()


## 手指在棋谱列表内上下滑动时直接滚动列表；从棋盘开始的滑动仍交给相机旋转。
func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_touch_scrolling = _move_scroll.get_global_rect().has_point(event.position)
		else:
			_touch_scrolling = false
	elif event is InputEventScreenDrag and _touch_scrolling:
		_move_scroll.scroll_vertical -= int(event.relative.y)
		get_viewport().set_input_as_handled()


func _make_button(text: String, parent: Node) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(150, 48)
	button.add_theme_font_size_override("font_size", 24)
	parent.add_child(button)
	return button


func _make_list_bg() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.96, 0.94, 0.87)
	box.border_color = Color(0.55, 0.45, 0.30)
	box.set_border_width_all(2)
	box.set_corner_radius_all(6)
	box.set_content_margin_all(8)
	return box


func _make_move_button(text: String, ply: int) -> void:
	var button := Button.new()
	button.text = text
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size = Vector2(0, 44)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.focus_mode = Control.FOCUS_NONE
	button.toggle_mode = true
	button.button_group = _move_group
	button.add_theme_font_size_override("font_size", 18)
	button.add_theme_color_override("font_color", Color(0.22, 0.16, 0.1))
	button.add_theme_color_override("font_hover_color", Color(0.12, 0.09, 0.05))
	button.add_theme_color_override("font_pressed_color", Color(0.12, 0.09, 0.05))
	button.add_theme_color_override("font_hover_pressed_color", Color(0.12, 0.09, 0.05))

	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(1.0, 1.0, 1.0, 0.0)
	normal.set_corner_radius_all(4)
	var hover := StyleBoxFlat.new()
	hover.bg_color = Color(0.90, 0.86, 0.74, 0.85)
	hover.set_corner_radius_all(4)
	var selected := StyleBoxFlat.new()
	selected.bg_color = Color(0.85, 0.76, 0.50)
	selected.set_corner_radius_all(4)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", selected)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.pressed.connect(func(): move_selected.emit(ply))
	_move_box.add_child(button)
	_move_buttons.append(button)


func populate(moves: Array) -> void:
	for child in _move_box.get_children():
		_move_box.remove_child(child)
		child.queue_free()
	_move_buttons.clear()
	_move_group = ButtonGroup.new()
	_make_move_button("0. 初始局面", 0)
	for i in range(moves.size()):
		var move: Dictionary = moves[i]
		_make_move_button("%d. %s" % [i + 1, Record.short_text(move)], i + 1)
	show()


func update_ply(ply: int, total: int, moves: Array, over: bool) -> void:
	if ply <= 0:
		_move_info.text = "第 0 手：初始局面"
	else:
		var move: Dictionary = moves[ply - 1]
		_move_info.text = "第 %d 手：%s" % [ply, Record.describe_move(move)]

	if ply >= 0 and ply < _move_buttons.size():
		var button := _move_buttons[ply]
		button.button_pressed = true
		_move_scroll.ensure_control_visible(button)

	_prev.disabled = ply <= 0
	_next.disabled = ply >= total
	_continue_local.disabled = over
	_continue_ai.disabled = over


func set_auto(running: bool) -> void:
	_auto.text = "暂停" if running else "自动播放"
