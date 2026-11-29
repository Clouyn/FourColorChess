extends Control

## 复盘 UI：第 N 手动作、右侧可点选棋谱列表、底部控制条。
## 只负责显示与发出信号，不处理规则、回放或回合。

signal prev_pressed
signal next_pressed
signal auto_pressed
signal continue_pressed(use_ai: bool)
signal move_selected(ply: int)

const Record = preload("res://script/core/record.gd")

var _move_info: Label = null
var _list_panel: VBoxContainer = null
var _move_list: ItemList = null
var _bar: HBoxContainer = null
var _prev: Button = null
var _next: Button = null
var _auto: Button = null
var _continue_local: Button = null
var _continue_ai: Button = null
var _syncing: bool = false


func setup_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_move_info = Label.new()
	_move_info.position = Vector2(38, 184)
	_move_info.size = Vector2(1440, 40)
	_move_info.add_theme_font_size_override("font_size", 24)
	_move_info.add_theme_color_override("font_color", Color(0.22, 0.16, 0.1))
	add_child(_move_info)

	# 右侧棋谱列表：点选任意一手可直接定位到该局面。
	_list_panel = VBoxContainer.new()
	_list_panel.position = Vector2(1500, 184)
	_list_panel.size = Vector2(380, 720)
	_list_panel.add_theme_constant_override("separation", 8)
	add_child(_list_panel)

	var list_title := Label.new()
	list_title.text = "棋谱"
	list_title.add_theme_font_size_override("font_size", 24)
	list_title.add_theme_color_override("font_color", Color(0.22, 0.16, 0.1))
	_list_panel.add_child(list_title)

	_move_list = ItemList.new()
	_move_list.custom_minimum_size = Vector2(380, 680)
	_move_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_move_list.add_theme_font_size_override("font_size", 18)
	_move_list.add_theme_color_override("font_color", Color(0.22, 0.16, 0.1))
	_move_list.add_theme_color_override("font_selected_color", Color(0.12, 0.09, 0.05))

	var list_bg := StyleBoxFlat.new()
	list_bg.bg_color = Color(0.96, 0.94, 0.87)
	list_bg.border_color = Color(0.55, 0.45, 0.30)
	list_bg.set_border_width_all(2)
	list_bg.set_corner_radius_all(6)
	_move_list.add_theme_stylebox_override("panel", list_bg)

	var list_sel := StyleBoxFlat.new()
	list_sel.bg_color = Color(0.85, 0.76, 0.50)
	list_sel.set_corner_radius_all(4)
	_move_list.add_theme_stylebox_override("selected", list_sel)
	_move_list.add_theme_stylebox_override("selected_focus", list_sel)
	_move_list.item_selected.connect(_on_item_selected)
	_list_panel.add_child(_move_list)

	_bar = HBoxContainer.new()
	_bar.name = "ReplayBar"
	_bar.position = Vector2(420, 995)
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

	hide()


func _make_button(text: String, parent: Node) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(150, 48)
	button.add_theme_font_size_override("font_size", 24)
	parent.add_child(button)
	return button


func populate(moves: Array) -> void:
	_move_list.clear()
	_move_list.add_item("0. 初始局面")
	for i in range(moves.size()):
		var move: Dictionary = moves[i]
		_move_list.add_item("%d. %s" % [i + 1, Record.short_text(move)])
	show()


func update_ply(ply: int, total: int, moves: Array, over: bool) -> void:
	if ply <= 0:
		_move_info.text = "第 0 手：初始局面"
	else:
		var move: Dictionary = moves[ply - 1]
		_move_info.text = "第 %d 手：%s" % [ply, Record.describe_move(move)]

	_syncing = true
	if ply >= 0 and ply < _move_list.item_count:
		_move_list.select(ply)
		_move_list.ensure_current_is_visible()
	_syncing = false

	_prev.disabled = ply <= 0
	_next.disabled = ply >= total
	_continue_local.disabled = over
	_continue_ai.disabled = over


func set_auto(running: bool) -> void:
	_auto.text = "暂停" if running else "自动播放"


func _on_item_selected(index: int) -> void:
	if _syncing:
		return
	move_selected.emit(index)
