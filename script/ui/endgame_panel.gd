extends Control

## 残局选择面板：官方 / 社区两个列表，选中后回到开始菜单。
## AI 开关和难度使用开始菜单里的现成设置；残局的模式固定，选中后菜单会禁用双人/四人切换。

signal endgame_selected(data: Dictionary)
signal closed

const EndgameLibrary = preload("res://script/core/endgame_library.gd")

@onready var _official_tab: Button = $Window/OfficialTab
@onready var _community_tab: Button = $Window/CommunityTab
@onready var _list: ItemList = $Window/EndgameList
@onready var _info: RichTextLabel = $Window/InfoText
@onready var _start: Button = $Window/StartEndgame
@onready var _refresh: Button = $Window/Refresh
@onready var _hint: Label = $Window/Hint
@onready var _status: Label = $Window/Status

var _source: String = "official"
var _scan: Dictionary = {}
var _entries: Array = []
var _selected_index: int = -1
var _syncing: bool = false
var _touch_scrolling: bool = false
var _suppress_select: bool = false
var _dragged: bool = false


func _ready() -> void:
	var group := ButtonGroup.new()
	for button in [_official_tab, _community_tab]:
		button.toggle_mode = true
		button.button_group = group
	_official_tab.pressed.connect(func(): _set_source("official"))
	_community_tab.pressed.connect(func(): _set_source("community"))
	_list.item_selected.connect(_on_item_selected)
	_list.item_activated.connect(_on_item_activated)
	_start.pressed.connect(_on_start)
	_refresh.pressed.connect(_refresh_list)
	$Window/Back.pressed.connect(close)
	hide()


## 打开面板时默认回到官方残局。
func open() -> void:
	show()
	_source = "official"
	_official_tab.button_pressed = true
	_refresh_list()


func close() -> void:
	hide()
	_status.text = ""
	closed.emit()


func _set_source(source: String) -> void:
	if source != "official" and source != "community":
		return
	_source = source
	_official_tab.button_pressed = _source == "official"
	_community_tab.button_pressed = _source == "community"
	_refresh_list()


func _refresh_list() -> void:
	_status.text = ""
	_scan = EndgameLibrary.scan()
	_entries = _scan.get(_source, [])
	_list.clear()
	_selected_index = -1

	for entry in _entries:
		var index := _list.add_item(EndgameLibrary.entry_label(entry))
		_list.set_item_metadata(index, entry)
		var desc := str(entry.get("desc", "")).strip_edges()
		if not desc.is_empty():
			_list.set_item_tooltip(index, desc)

	if _entries.is_empty():
		_info.text = EndgameLibrary.empty_text(_source)
		_start.disabled = true
		_list.deselect_all()
	else:
		_select_index(0)

	_update_hint()


func _update_hint() -> void:
	if _source == "community":
		_hint.text = "社区目录：res://endgame/community/\n或用户目录（见右侧说明）。\n选择后回到菜单，可设置 AI 与难度。"
	else:
		_hint.text = "官方目录：res://endgame/official/\n选择后回到菜单，可设置 AI 与难度。"


func _select_index(index: int) -> void:
	if index < 0 or index >= _entries.size():
		return
	_selected_index = index
	_syncing = true
	_list.select(index)
	_list.ensure_current_is_visible()
	_syncing = false
	_show_entry(_entries[index])


func _show_entry(entry: Dictionary) -> void:
	_info.text = EndgameLibrary.entry_info(entry)
	_start.disabled = not bool(entry.get("ok", false))
	_status.text = ""


func _on_item_selected(index: int) -> void:
	if _syncing or _suppress_select:
		return
	if index < 0 or index >= _entries.size():
		return
	_selected_index = index
	_show_entry(_entries[index])


func _on_item_activated(index: int) -> void:
	if _suppress_select:
		return
	if index >= 0 and index < _entries.size():
		_selected_index = index
		_on_start()


func _on_start() -> void:
	if _selected_index < 0 or _selected_index >= _entries.size():
		return
	var entry: Dictionary = _entries[_selected_index]
	var loaded: Dictionary = EndgameLibrary.build_state(entry)
	if not bool(loaded.get("ok", false)):
		_status.text = "残局不可用，无法开始。"
		return
	endgame_selected.emit({
		"state": loaded["state"],
		"mode": loaded["mode"],
		"meta": entry.get("meta", {}),
		"moves": entry.get("moves", []),
		"title": entry.get("title", "残局"),
		"path": entry.get("path", ""),
	})
	close()


## 手机上拖动列表滚动，轻点只选择，不误触开始。
func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_touch_scrolling = _list.get_global_rect().has_point(event.position)
			if _touch_scrolling:
				_suppress_select = true
				_dragged = false
		elif _touch_scrolling:
			_touch_scrolling = false
			if _dragged:
				if _selected_index >= 0:
					_syncing = true
					_list.select(_selected_index)
					_syncing = false
			else:
				var local_pos: Vector2 = event.position - _list.global_position
				var index: int = _list.get_item_at_position(local_pos, true)
				if index >= 0:
					_select_index(index)
			_dragged = false
			call_deferred("_clear_suppress")
	elif event is InputEventScreenDrag and _touch_scrolling:
		_dragged = true
		_suppress_select = true
		var scroll_bar: VScrollBar = _list.get_v_scroll_bar()
		if scroll_bar != null:
			scroll_bar.value -= event.relative.y
		get_viewport().set_input_as_handled()


func _clear_suppress() -> void:
	_suppress_select = false
