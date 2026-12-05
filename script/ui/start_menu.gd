extends "res://script/ui/ui_animation.gd"

## 开始菜单：选择双人 / 四人模式、是否人机对战与 AI 难度；也可导入棋谱复盘。

const AiEngine = preload("res://script/core/ai_engine.gd")
const Record = preload("res://script/core/record.gd")

@onready var mode_title: RichTextLabel = $Window/ModeTitle
@onready var pair_mode: Button = $Window/PairMode
@onready var four_mode: Button = $Window/FourPersonMode
@onready var ai_open: TextureButton = $Window/AIOpen
@onready var difficulty: Button = $Window/Difficulty
@onready var endgame_panel: Control = $EndgamePanel

var _import_dialog: FileDialog = null
var _dialog: AcceptDialog = null


func _ready() -> void:
	Global.game_mode = "pair"
	Global.is_ai_open = false
	Global.ai_level = 2
	Global.replay_record = {}
	Global.endgame_start = {}
	Global.tutorial_mode = false
	mode_title.text = "游戏模式：双人模式"
	ai_open.texture_normal = load("res://assets/按键-false.png")
	_update_difficulty_text()
	_set_mode_buttons_disabled(false)
	if has_node("Window/OnlineGame"):
		$Window/OnlineGame.pressed.connect(_on_online_game)
	endgame_panel.endgame_selected.connect(_on_endgame_selected)

	var viewport_size := get_viewport_rect().size
	initial()
	ready_animation($Window, $Window.position, 0.8, 0)
	nodes_ready_animation(Vector2(0, viewport_size.y / 2), 0.8, 0.02, $Window)


func _on_back() -> void:
	get_tree().change_scene_to_file("res://scene/menu.tscn")


func _on_pair_mode() -> void:
	if not Global.endgame_start.is_empty():
		return
	Global.game_mode = "pair"
	mode_title.text = "游戏模式：双人模式"


func _on_four_person_mode() -> void:
	if not Global.endgame_start.is_empty():
		return
	Global.game_mode = "four"
	mode_title.text = "游戏模式：四人模式"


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
	# 有残局选择就用当前 AI 设置开始残局；否则正常开局。
	Global.replay_record = {}
	Global.tutorial_mode = false
	get_tree().change_scene_to_file("res://scene/board3d.tscn")


func _on_endgame_mode() -> void:
	endgame_panel.open()


## 残局面板只负责选择：回到菜单后，玩家继续用上方的 AI 开关和难度。
func _on_endgame_selected(data: Dictionary) -> void:
	Global.replay_record = {}
	Global.endgame_start = data
	Global.tutorial_mode = false
	Global.game_mode = str(data.get("mode", "pair"))

	var mode_text := "四人模式" if Global.game_mode == "four" else "双人模式"
	mode_title.text = "游戏模式：%s" % mode_text
	_set_mode_buttons_disabled(true)


func _set_mode_buttons_disabled(value: bool) -> void:
	pair_mode.disabled = value
	four_mode.disabled = value


func _on_tutorial_mode() -> void:
	Global.game_mode = "pair"
	Global.is_ai_open = false
	Global.replay_record = {}
	Global.endgame_start = {}
	Global.tutorial_mode = true
	get_tree().change_scene_to_file("res://scene/board3d.tscn")


func _on_online_game() -> void:
	Global.replay_record = {}
	Global.endgame_start = {}
	Global.tutorial_mode = false
	get_tree().change_scene_to_file("res://scene/online_lobby.tscn")


func _on_import_record() -> void:
	Global.endgame_start = {}
	Global.tutorial_mode = false
	if _import_dialog == null:
		_import_dialog = FileDialog.new()
		_import_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		_import_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_import_dialog.filters = PackedStringArray(["*.4cc ; 四色棋谱", "*.txt ; 旧版文本棋谱"])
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

	Global.endgame_start = {}
	Global.tutorial_mode = false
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
