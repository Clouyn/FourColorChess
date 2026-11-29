extends Node3D

## 3D 对局组合根：创建视图、HUD、AI 线程、保存对话框、正常对局与复盘。
## 具体逻辑分别位于 board_view / game_controller / replay_controller 等脚本。

const BoardView = preload("res://script/game/board_view.gd")
const GameHud = preload("res://script/game/game_hud.gd")
const AiTurnRunner = preload("res://script/game/ai_turn_runner.gd")
const RecordDialogs = preload("res://script/game/record_dialogs.gd")
const ReplayPanel = preload("res://script/game/replay_panel.gd")
const ReplayController = preload("res://script/game/replay_controller.gd")
const GameController = preload("res://script/game/game_controller.gd")
const OnlinePanel = preload("res://script/game/online_panel.gd")

var view
var hud
var runner
var dialogs
var replay_panel
var replay
var game
var online_panel
var _leave_requested: bool = false

@onready var net_game: FourColorNetGame = get_node("/root/NetGame") as FourColorNetGame


func _ready() -> void:
	view = BoardView.new()
	view.name = "BoardView"
	add_child(view)
	view.build()

	hud = GameHud.new()
	hud.name = "Hud"
	add_child(hud)
	hud.setup($UI)

	runner = AiTurnRunner.new()
	runner.name = "AiTurnRunner"
	add_child(runner)

	dialogs = RecordDialogs.new()
	dialogs.name = "RecordDialogs"
	add_child(dialogs)

	replay_panel = ReplayPanel.new()
	replay_panel.name = "ReplayPanel"
	$UI.add_child(replay_panel)
	replay_panel.setup_ui()

	game = GameController.new()
	game.name = "GameController"
	add_child(game)
	game.setup(view, hud, runner, dialogs)

	replay = ReplayController.new()
	replay.name = "ReplayController"
	add_child(replay)
	replay.setup(view, replay_panel, hud, dialogs, game)

	if net_game.is_online:
		online_panel = OnlinePanel.new()
		online_panel.name = "OnlinePanel"
		$UI.add_child(online_panel)
		online_panel.setup()

	hud.back_pressed.connect(_on_back)
	hud.save_pressed.connect(game.save_record)

	if not Global.replay_record.is_empty():
		var record = Global.replay_record
		Global.replay_record = {}
		replay.start(record)
	else:
		game.start_normal()


func _unhandled_input(event: InputEvent) -> void:
	if replay.active:
		return
	game.handle_input(event)


func _on_back() -> void:
	if _leave_requested:
		return
	_leave_requested = true
	if net_game.is_online:
		net_game.leave()
	replay.leave()
	game.request_leave()
	if game.is_ai_running():
		hud.set_status("正在返回…")
		await game.wait_until_idle()
	get_tree().change_scene_to_file("res://scene/start_menu.tscn")


func _exit_tree() -> void:
	runner.shutdown()
