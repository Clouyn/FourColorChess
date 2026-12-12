extends Node

## 棋谱保存与提示对话框。对话框属于纯控制节点，按需在代码里创建。
## 桌面端用系统保存对话框；Web 端没有系统对话框，改为浏览器下载。

const Record = preload("res://script/core/record.gd")
const CustomDialogScene = preload("res://scene/custom_dialog.tscn")

var _save_dialog: FileDialog = null
var _custom_dialog: CustomDialog = null
var _pending_rules = null


func request_save(rules) -> void:
	_pending_rules = rules
	if OS.has_feature("web"):
		_save_on_web()
		return

	if _save_dialog == null:
		_save_dialog = FileDialog.new()
		_save_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
		_save_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_save_dialog.filters = PackedStringArray(["*.4cc ; 四色棋谱"])
		_save_dialog.title = "保存棋谱"
		_save_dialog.use_native_dialog = true
		_save_dialog.file_selected.connect(_on_save_selected)
		add_child(_save_dialog)

	_save_dialog.current_file = _default_file_name()
	_save_dialog.popup_centered_ratio(0.7)


func _default_file_name() -> String:
	var stamp := Time.get_datetime_string_from_system().replace(":", "-")
	return "FCCRecord_%s.4cc" % stamp


func _build_meta() -> Dictionary:
	return {
		"ai_level": Global.ai_level if Global.is_ai_open else 0,
		"date": Time.get_datetime_string_from_system(false, true),
		"result": Record.result_label(_pending_rules),
	}


func _on_save_selected(path: String) -> void:
	if _pending_rules == null:
		return
	var final_path := _ensure_extension(path)
	var result: Dictionary = Record.save_file(final_path, _pending_rules, _build_meta())
	_pending_rules = null
	if bool(result.get("ok", false)):
		show_message("棋谱已保存：\n" + final_path)
	else:
		show_message("保存失败：\n" + str(result.get("error", "")))


func _save_on_web() -> void:
	if _pending_rules == null:
		return
	var file_name := _default_file_name()
	var text: String = Record.serialize(_pending_rules, _build_meta())
	_pending_rules = null
	if _download_text(file_name, text):
		show_message("棋谱已保存：\n" + file_name + "\n（已交给浏览器下载）")
	else:
		show_message("保存失败：\n浏览器未能开始下载。")


func _download_text(file_name: String, text: String) -> bool:
	var script := """
		(function(filename, text) {
			try {
				var blob = new Blob([text], {type: 'text/plain;charset=utf-8'});
				var url = URL.createObjectURL(blob);
				var a = document.createElement('a');
				a.href = url;
				a.download = filename;
				a.style.display = 'none';
				document.body.appendChild(a);
				a.click();
				document.body.removeChild(a);
				setTimeout(function() { URL.revokeObjectURL(url); }, 60000);
				return true;
			} catch (e) {
				return false;
			}
		})(%s, %s)
	""" % [JSON.stringify(file_name), JSON.stringify(text)]
	return bool(JavaScriptBridge.eval(script, true))


func _ensure_extension(path: String) -> String:
	var lower := path.to_lower()
	if lower.ends_with(".4cc"):
		return path
	if lower.ends_with(".txt") or lower.ends_with(".md"):
		return path.get_basename() + ".4cc"
	return path + ".4cc"


func show_message(text: String) -> void:
	if _custom_dialog == null:
		_custom_dialog = CustomDialogScene.instantiate() as CustomDialog
		add_child(_custom_dialog)
	_custom_dialog.show_message("棋谱", text)
