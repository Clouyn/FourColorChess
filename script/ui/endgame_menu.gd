extends "res://script/ui/ui_animation.gd"

## 独立残局选择页：官方/社区列表、社区导入与删除。
## 只负责选局；选完回到开始菜单，由开始菜单设置 AI/难度并开始。
## 社区残局只从 user://endgame/community/ 读取，不再扫描项目目录。

const EndgameLibrary = preload("res://script/core/endgame_library.gd")
const WebFilePicker = preload("res://script/core/web_file_picker.gd")
const CustomDialogScene = preload("res://scene/custom_dialog.tscn")

@onready var _window: Panel = $Window
@onready var _official_tab: Button = $Window/OfficialTab
@onready var _community_tab: Button = $Window/CommunityTab
@onready var _list: ItemList = $Window/EndgameList
@onready var _info: RichTextLabel = $Window/InfoText
@onready var _start: Button = $Window/StartEndgame
@onready var _refresh: Button = $Window/Refresh
@onready var _import: Button = $Window/Import
@onready var _delete: Button = $Window/Delete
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
var _import_dialog: FileDialog
var _web_picker = null
var _custom_dialog: CustomDialog = null
var _pending_delete: Dictionary = {}


func _ready() -> void:
	Global.endgame_start = {}
	Global.replay_record = {}
	Global.tutorial_mode = false

	var viewport_size := get_viewport_rect().size
	initial()
	ready_animation(_window, _window.position, 0.8, 0)
	nodes_ready_animation(Vector2(0, viewport_size.y / 2), 0.8, 0.02, _window)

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
	_import.pressed.connect(_on_import)
	_delete.pressed.connect(_on_delete)
	$Window/Back.pressed.connect(_on_back)

	_setup_dialogs()
	if OS.has_feature("web"):
		_web_picker = WebFilePicker.new()
		_web_picker.file_selected.connect(_on_web_import_file)
		add_child(_web_picker)
		_web_picker.bind(_import, ".4cc")
	_official_tab.button_pressed = true
	_set_source("official")


func _setup_dialogs() -> void:
	if not OS.has_feature("web"):
		_import_dialog = FileDialog.new()
		_import_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		_import_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_import_dialog.filters = PackedStringArray(["*.4cc ; 四色棋谱"])
		_import_dialog.title = "导入残局"
		_import_dialog.use_native_dialog = true
		_import_dialog.file_selected.connect(_on_import_file_selected)
		add_child(_import_dialog)


func _ensure_custom_dialog() -> CustomDialog:
	if _custom_dialog == null:
		_custom_dialog = CustomDialogScene.instantiate() as CustomDialog
		add_child(_custom_dialog)
	return _custom_dialog


func _process(_delta: float) -> void:
	if _web_picker != null:
		_web_picker.set_enabled(_custom_dialog == null or not _custom_dialog.visible)


func _on_back() -> void:
	get_tree().change_scene_to_file("res://scene/start_menu.tscn")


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
	_update_action_state()


func _update_hint() -> void:
	if _source == "community":
		_hint.text = "社区残局通过“导入残局”选择 .4cc 文件，保存在 user://endgame/community/；选中后可删除；选好后回开始菜单设置 AI 与难度。"
	else:
		_hint.text = "官方残局随项目提供；选好后回开始菜单设置 AI 与难度。"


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
	_update_action_state()


func _update_action_state() -> void:
	var has_entry := _selected_index >= 0 and _selected_index < _entries.size()
	var entry_ok := false
	if has_entry:
		entry_ok = bool(_entries[_selected_index].get("ok", false))
	_start.disabled = not entry_ok
	var community := _source == "community"
	_import.visible = community
	_delete.visible = community
	_delete.disabled = not community or not has_entry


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

	var mode := str(loaded.get("mode", "pair"))
	Global.endgame_start = {
		"state": loaded["state"],
		"mode": mode,
		"meta": entry.get("meta", {}),
		"moves": entry.get("moves", []),
		"title": entry.get("title", "残局"),
		"path": entry.get("path", ""),
	}
	Global.game_mode = mode
	Global.tutorial_mode = false
	Global.replay_record = {}
	get_tree().change_scene_to_file("res://scene/start_menu.tscn")


# ---------------------------------------------------------------- 社区导入 / 删除

func _on_import() -> void:
	if _source != "community":
		return
	if OS.has_feature("web"):
		_open_web_import()
		return
	_import_dialog.popup_centered_ratio(0.8)


## Web 没有系统文件对话框，用浏览器文件输入框代替。
func _open_web_import() -> void:
	if _web_picker == null:
		_web_picker = WebFilePicker.new()
		_web_picker.file_selected.connect(_on_web_import_file)
		add_child(_web_picker)
	_web_picker.open(".4cc")


func _on_web_import_file(file_name: String, text: String) -> void:
	if text.is_empty():
		_status.text = "导入失败：无法读取文件内容"
		return
	_apply_import_result(EndgameLibrary.import_text(text, file_name))


func _on_import_file_selected(path: String) -> void:
	_apply_import_result(EndgameLibrary.import_file(path))


func _apply_import_result(result: Dictionary) -> void:
	if not bool(result.get("ok", false)):
		_status.text = "导入失败：%s" % str(result.get("error", "未知错误"))
		return

	_set_source("community")
	var imported_path := str(result.get("path", ""))
	var index := _find_index_by_path(imported_path)
	if index >= 0:
		_select_index(index)
	_status.text = "已导入：%s" % str(result.get("title", imported_path.get_file()))


func _find_index_by_path(path: String) -> int:
	for i in range(_entries.size()):
		if str(_entries[i].get("path", "")) == path:
			return i
	return -1


func _on_delete() -> void:
	if _selected_index < 0 or _selected_index >= _entries.size():
		return
	var entry: Dictionary = _entries[_selected_index]
	if str(entry.get("source", "")) != "community":
		return
	_pending_delete = entry
	var dlg := _ensure_custom_dialog()
	dlg.show_confirm("删除残局", "确定删除社区残局：\n%s？" % str(entry.get("title", "残局")), "删除", "取消")
	if await dlg.closed:
		_on_delete_confirmed()
	else:
		_pending_delete = {}


func _on_delete_confirmed() -> void:
	if _pending_delete.is_empty():
		return
	var result: Dictionary = EndgameLibrary.delete_entry(_pending_delete)
	_pending_delete = {}
	if not bool(result.get("ok", false)):
		_status.text = "删除失败：%s" % str(result.get("error", "未知错误"))
		return
	_refresh_list()
	_status.text = "已删除。"


# ---------------------------------------------------------------- 移动端列表手势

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
