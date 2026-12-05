extends Node3D

## 3D 对局组合根。BoardView、ReplayPanel、OnlinePanel 是场景节点；
## GameHud、AiTurnRunner、RecordDialogs、ReplayController、GameController
## 属于纯逻辑/控制节点，直接在代码里部署。

const GameHud = preload("res://script/game/game_hud.gd")
const AiTurnRunner = preload("res://script/game/ai_turn_runner.gd")
const RecordDialogs = preload("res://script/game/record_dialogs.gd")
const ReplayController = preload("res://script/game/replay_controller.gd")
const GameController = preload("res://script/game/game_controller.gd")

@onready var view = $BoardView
@onready var replay_panel = $UI/ReplayPanel
@onready var online_panel = $UI/OnlinePanel
@onready var net_game: FourColorNetGame = get_node("/root/NetGame") as FourColorNetGame

var hud
var runner
var dialogs
var game
var replay
var _leave_requested: bool = false


func _ready() -> void:
	hud = GameHud.new()
	hud.name = "GameHud"
	add_child(hud)

	runner = AiTurnRunner.new()
	runner.name = "AiTurnRunner"
	add_child(runner)

	dialogs = RecordDialogs.new()
	dialogs.name = "RecordDialogs"
	add_child(dialogs)

	game = GameController.new()
	game.name = "GameController"
	add_child(game)

	replay = ReplayController.new()
	replay.name = "ReplayController"
	add_child(replay)

	hud.setup($UI)
	game.setup(view, hud, runner, dialogs)
	replay.setup(view, replay_panel, hud, dialogs, game)

	if net_game.is_online:
		online_panel.show()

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
