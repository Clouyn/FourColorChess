extends "res://script/ui/ui_animation.gd"

## 开始菜单：选择双人 / 四人模式、是否人机对战与 AI 难度；也可导入棋谱复盘。

const AiEngine = preload("res://script/core/ai_engine.gd")
const Record = preload("res://script/core/record.gd")
const WebFilePicker = preload("res://script/core/web_file_picker.gd")
const CustomDialogScene = preload("res://scene/custom_dialog.tscn")

@onready var mode_title: RichTextLabel = $Window/ModeTitle
@onready var pair_mode: Button = $Window/PairMode
@onready var four_mode: Button = $Window/FourPersonMode
@onready var brawl_mode: Button = $Window/BrawlMode
@onready var ai_open: TextureButton = $Window/AIOpen
@onready var difficulty: Button = $Window/Difficulty
@onready var side_button: Button = $Window/Side
@onready var ai_hint: RichTextLabel = $Window/AIHint
@onready var _import_record: Button = $Window/ImportRecord

var _import_dialog: FileDialog = null
var _web_picker = null
var _custom_dialog: CustomDialog = null


func _ready() -> void:
	var has_endgame := not Global.endgame_start.is_empty()
	if not has_endgame:
		Global.game_mode = "pair"
		Global.is_ai_open = false
		Global.ai_level = 2
	# 残局也回到默认执红/先手，避免选择器隐藏时保留了上一次的后手/颜色。
	Global.human_side = 0
	Global.human_color = 0
	Global.replay_record = {}
	Global.tutorial_mode = false
	mode_title.text = "游戏模式：双人模式"
	ai_open.texture_normal = load("res://assets/button/" + str(Global.is_ai_open) + ".png")
	_update_difficulty_text()
	_update_side_ui()
	_set_mode_buttons_disabled(false)
	if OS.has_feature("web"):
		_web_picker = WebFilePicker.new()
		_web_picker.file_selected.connect(_on_web_import_file)
		add_child(_web_picker)
		_web_picker.bind(_import_record, ".4cc,.txt")
	if has_node("Window/OnlineGame"):
		$Window/OnlineGame.pressed.connect(_on_online_game)
	if has_endgame:
		_apply_selected_endgame()

	var viewport_size := get_viewport_rect().size
	initial()
	ready_animation($Window, $Window.position, 0.8, 0)
	nodes_ready_animation(Vector2(0, viewport_size.y / 2), 0.8, 0.02, $Window)


func _process(_delta: float) -> void:
	if _web_picker != null:
		_web_picker.set_enabled(_custom_dialog == null or not _custom_dialog.visible)


func _apply_selected_endgame() -> void:
	var data: Dictionary = Global.endgame_start
	var mode := str(data.get("mode", "pair"))
	var title := str(data.get("title", "残局"))
	Global.game_mode = mode
	mode_title.text = "残局：%s" % [title]
	_set_mode_buttons_disabled(true)
	$Window/StartGame.text = "开始残局"
	_update_side_ui()


func _set_mode_buttons_disabled(value: bool) -> void:
	pair_mode.disabled = value
	four_mode.disabled = value
	brawl_mode.disabled = value


func _on_back() -> void:
	Global.endgame_start = {}
	get_tree().change_scene_to_file("res://scene/menu.tscn")


func _on_pair_mode() -> void:
	if not Global.endgame_start.is_empty():
		return
	Global.game_mode = "pair"
	mode_title.text = "游戏模式：双人模式"
	_update_side_ui()


func _on_four_person_mode() -> void:
	if not Global.endgame_start.is_empty():
		return
	Global.game_mode = "four"
	mode_title.text = "游戏模式：四人模式"
	_update_side_ui()


func _on_brawl_mode() -> void:
	if not Global.endgame_start.is_empty():
		return
	Global.game_mode = "brawl"
	mode_title.text = "游戏模式：大乱斗"
	_update_side_ui()


func _on_ai_open() -> void:
	Global.is_ai_open = not Global.is_ai_open
	ai_open.texture_normal = load("res://assets/button/" + str(Global.is_ai_open) + ".png")
	_update_side_ui()


## 人机双人选择先手/后手；人机四人/大乱斗选择自己执哪种颜色。
func _on_side() -> void:
	if not Global.endgame_start.is_empty():
		return
	if Global.game_mode == "pair":
		Global.human_side = 1 - Global.human_side
	else:
		Global.human_color = (int(Global.human_color) + 1) % 4
	_update_side_ui()


func _update_side_ui() -> void:
	var pair := Global.game_mode == "pair"
	var locked := not Global.endgame_start.is_empty()
	var color_names := ["红方", "绿方", "蓝方", "黄方"]
	var color_index := clampi(int(Global.human_color), 0, 3)

	side_button.visible = Global.is_ai_open and not locked
	side_button.disabled = locked
	if pair:
		side_button.text = "先后手：先手" if Global.human_side == 0 else "先后手：后手"
	else:
		side_button.text = "执子：%s" % color_names[color_index]

	if pair and Global.is_ai_open:
		if Global.human_side == 0:
			ai_hint.text = "人机：你执红绿（先手）\nAI 执蓝黄（后手）"
		else:
			ai_hint.text = "人机：你执蓝黄（后手）\nAI 执红绿（先手）"
	elif pair:
		ai_hint.text = "本地：红绿先手\n两位玩家轮流操作"
	elif Global.is_ai_open:
		ai_hint.text = "人机：你执%s\n其余三方由 AI 操作" % color_names[color_index]
	else:
		ai_hint.text = "本地：红方先手\n四位玩家轮流操作"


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
	Global.endgame_start = {}
	Global.replay_record = {}
	Global.tutorial_mode = false
	get_tree().change_scene_to_file("res://scene/endgame_menu.tscn")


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
	Global.tutorial_mode = false
	if OS.has_feature("web"):
		_open_web_import()
		return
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


## Web 没有系统文件对话框，用浏览器文件输入框代替。
func _open_web_import() -> void:
	if _web_picker == null:
		_web_picker = WebFilePicker.new()
		_web_picker.file_selected.connect(_on_web_import_file)
		add_child(_web_picker)
	_web_picker.open(".4cc,.txt")


func _on_web_import_file(_file_name: String, text: String) -> void:
	if text.is_empty():
		_show_import_error("导入失败：\n无法读取文件内容")
		return
	_apply_imported_record(Record.parse(text))


func _on_import_file_selected(path: String) -> void:
	_apply_imported_record(Record.parse_file(path))


func _apply_imported_record(parsed: Dictionary) -> void:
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
	_ensure_custom_dialog().show_message("棋谱", text)


func _ensure_custom_dialog() -> CustomDialog:
	if _custom_dialog == null:
		_custom_dialog = CustomDialogScene.instantiate() as CustomDialog
		add_child(_custom_dialog)
	return _custom_dialog
