extends Node

## 棋谱保存与提示对话框。对话框属于纯控制节点，按需在代码里创建。

const Record = preload("res://script/core/record.gd")

var _save_dialog: FileDialog = null
var _dialog: AcceptDialog = null
var _pending_rules = null


func request_save(rules) -> void:
	_pending_rules = rules
	if _save_dialog == null:
		_save_dialog = FileDialog.new()
		_save_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
		_save_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_save_dialog.filters = PackedStringArray(["*.4cc ; 四色棋谱"])
		_save_dialog.title = "保存棋谱"
		_save_dialog.use_native_dialog = true
		_save_dialog.file_selected.connect(_on_save_selected)
		add_child(_save_dialog)

	var stamp := Time.get_datetime_string_from_system().replace(":", "-")
	_save_dialog.current_file = "FCCRecord_%s.4cc" % stamp
	_save_dialog.popup_centered_ratio(0.7)


func _on_save_selected(path: String) -> void:
	if _pending_rules == null:
		return
	var final_path := _ensure_extension(path)
	var meta := {
		"ai_level": Global.ai_level if Global.is_ai_open else 0,
		"date": Time.get_datetime_string_from_system(false, true),
		"result": Record.result_label(_pending_rules),
	}
	var result: Dictionary = Record.save_file(final_path, _pending_rules, meta)
	_pending_rules = null
	if bool(result.get("ok", false)):
		show_message("棋谱已保存：\n" + final_path)
	else:
		show_message("保存失败：\n" + str(result.get("error", "")))


func _ensure_extension(path: String) -> String:
	var lower := path.to_lower()
	if lower.ends_with(".4cc"):
		return path
	if lower.ends_with(".txt") or lower.ends_with(".md"):
		return path.get_basename() + ".4cc"
	return path + ".4cc"


func show_message(text: String) -> void:
	if _dialog == null:
		_dialog = AcceptDialog.new()
		_dialog.title = "棋谱"
		add_child(_dialog)
	_dialog.dialog_text = text
	_dialog.popup_centered()
