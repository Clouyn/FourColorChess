extends "res://script/ui/ui_animation.gd"

## 开始菜单：选择双人 / 四人模式、是否人机对战与 AI 难度；也可导入棋谱复盘。

const AiEngine = preload("res://script/core/ai_engine.gd")
const Record = preload("res://script/core/record.gd")

@onready var mode_title: RichTextLabel = $Window/ModeTitle
@onready var ai_open: TextureButton = $Window/AIOpen
@onready var difficulty: Button = $Window/Difficulty

var _import_dialog: FileDialog = null
var _dialog: AcceptDialog = null


func _ready() -> void:
	Global.game_mode = "pair"
	Global.is_ai_open = false
	Global.ai_level = 2
	Global.replay_record = {}
	mode_title.text = "游戏模式：双人模式"
	ai_open.texture_normal = load("res://assets/按键-false.png")
	_update_difficulty_text()
	if has_node("Window/OnlineGame"):
		$Window/OnlineGame.pressed.connect(_on_online_game)

	var viewport_size := get_viewport_rect().size
	initial()
	ready_animation($Window, $Window.position, 0.8, 0)
	nodes_ready_animation(Vector2(0, viewport_size.y / 2), 0.8, 0.02, $Window)


func _on_back() -> void:
	get_tree().change_scene_to_file("res://scene/menu.tscn")


func _on_pair_mode() -> void:
	Global.game_mode = "pair"
	mode_title.text = "游戏模式：双人模式（红绿 vs 蓝黄）"


func _on_four_person_mode() -> void:
	Global.game_mode = "four"
	mode_title.text = "游戏模式：四人模式（红 / 绿 / 蓝 / 黄）"


func _on_ai_open() -> void:
	Global.is_ai_open = not Global.is_ai_open
	ai_open.texture_normal = load("res://assets/按键-" + str(Global.is_ai_open) + ".png")


func _on_difficulty() -> void:
	Global.ai_level += 1
	if Global.ai_level > Global.DIFFICULTY.size():
		Global.ai_level = 1
	_update_difficulty_text()


func _update_difficulty_text() -> void:
	var settings: Dictionary = AiEngine.settings_for_level(Global.ai_level)
	difficulty.text = "难度：" + str(settings["name"])


func _on_start_game() -> void:
	# 正常开局，清掉可能残留的复盘棋谱。
	Global.replay_record = {}
	get_tree().change_scene_to_file("res://scene/board3d.tscn")


func _on_online_game() -> void:
	get_tree().change_scene_to_file("res://scene/online_lobby.tscn")


func _on_import_record() -> void:
	if _import_dialog == null:
		_import_dialog = FileDialog.new()
		_import_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		_import_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_import_dialog.filters = PackedStringArray(["*.txt ; 文本棋谱", "*.md ; Markdown 棋谱"])
		_import_dialog.title = "导入棋谱"
		_import_dialog.use_native_dialog = true
		_import_dialog.file_selected.connect(_on_import_file_selected)
		add_child(_import_dialog)
	_import_dialog.popup_centered_ratio(0.7)


func _on_import_file_selected(path: String) -> void:
	var parsed: Dictionary = Record.parse_file(path)
	if not bool(parsed.get("ok", false)):
		_show_import_error("导入失败：\n" + str(parsed.get("error", "")))
		return

	var mode := str(parsed.get("mode", "pair"))
	var moves: Array = parsed.get("moves", [])
	var validation: Dictionary = Record.validate(mode, moves)
	if not bool(validation.get("ok", false)):
		_show_import_error("棋谱无效：\n" + str(validation.get("error", "")))
		return

	Global.replay_record = {
		"mode": mode,
		"meta": parsed.get("meta", {}),
		"moves": moves,
	}
	get_tree().change_scene_to_file("res://scene/board3d.tscn")


func _show_import_error(text: String) -> void:
	if _dialog == null:
		_dialog = AcceptDialog.new()
		_dialog.title = "棋谱"
		add_child(_dialog)
	_dialog.dialog_text = text
	_dialog.popup_centered()
