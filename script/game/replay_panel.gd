extends Control

## 复盘 UI：第 N 手动作、右侧可点选的棋谱列表、底部控制条。
## 所有固定节点都在 board3d.tscn 的 UI/ReplayPanel 下；这里只做引用和逻辑。

signal prev_pressed
signal next_pressed
signal auto_pressed
signal continue_pressed(use_ai: bool)
signal move_selected(ply: int)

const Record = preload("res://script/core/record.gd")
const MOBILE_MARGIN := 20.0

@onready var _move_info: Label = $MoveInfo
@onready var _list_panel: VBoxContainer = $ListPanel
@onready var _move_list: ItemList = $ListPanel/MoveList
@onready var _bar: HBoxContainer = $Bar
@onready var _prev: Button = $Bar/Prev
@onready var _next: Button = $Bar/Next
@onready var _auto: Button = $Bar/Auto
@onready var _continue_local: Button = $Bar/ContinueLocal
@onready var _continue_ai: Button = $Bar/ContinueAI

var _syncing: bool = false
var _touch_scrolling: bool = false
var _suppress_select: bool = false
var _dragged: bool = false
var _current_ply: int = 0
var _pending_select: int = -1


func _ready() -> void:
	_prev.pressed.connect(func(): prev_pressed.emit())
	_next.pressed.connect(func(): next_pressed.emit())
	_auto.pressed.connect(func(): auto_pressed.emit())
	_continue_local.pressed.connect(func(): continue_pressed.emit(false))
	_continue_ai.pressed.connect(func(): continue_pressed.emit(true))
	_move_list.item_selected.connect(_on_item_selected)

	if OS.has_feature("mobile"):
		_move_info.offset_left += MOBILE_MARGIN
		_move_info.offset_right += MOBILE_MARGIN
		_list_panel.offset_left -= MOBILE_MARGIN
		_list_panel.offset_right -= MOBILE_MARGIN
		_bar.offset_top -= 16.0
		_bar.offset_bottom -= 16.0


## 手指在棋谱列表内滑动时滚动 ItemList；轻点才定位到某一手。
## ItemList 会在按下时就选中，所以先抑制它的选择，松手时再区分点击和拖动。
func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_touch_scrolling = _move_list.get_global_rect().has_point(event.position)
			if _touch_scrolling:
				_suppress_select = true
				_dragged = false
		elif _touch_scrolling:
			_touch_scrolling = false
			if _dragged:
				_syncing = true
				_move_list.select(_current_ply)
				_syncing = false
			else:
				var local_pos: Vector2 = event.position - _move_list.global_position
				var index: int = _move_list.get_item_at_position(local_pos, true)
				if index >= 0:
					_syncing = true
					_move_list.select(index)
					_syncing = false
					move_selected.emit(index)
			_dragged = false
			call_deferred("_clear_suppress")
	elif event is InputEventScreenDrag and _touch_scrolling:
		_dragged = true
		_suppress_select = true
		var scroll_bar: VScrollBar = _move_list.get_v_scroll_bar()
		if scroll_bar != null:
			scroll_bar.value -= event.relative.y
		get_viewport().set_input_as_handled()


func _clear_suppress() -> void:
	_suppress_select = false


func populate(moves: Array) -> void:
	_move_list.clear()
	_move_list.add_item("0. 初始局面")
	for i in range(moves.size()):
		var move: Dictionary = moves[i]
		_move_list.add_item("%d. %s" % [i + 1, Record.short_text(move)])
	show()


func update_ply(ply: int, total: int, moves: Array, over: bool) -> void:
	_current_ply = ply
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
	if _syncing or _suppress_select:
		return
	# ItemList 可能在按下时就发出这个信号；延后一拍，等拖动/点击判定完成。
	_pending_select = index
	call_deferred("_emit_pending_select")


func _emit_pending_select() -> void:
	var index: int = _pending_select
	_pending_select = -1
	if index < 0 or _suppress_select:
		return
	move_selected.emit(index)
