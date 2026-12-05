extends Node3D

## 3D 对局组合根。BoardView、ReplayPanel、OnlinePanel、TutorialPanel 是场景节点；
## GameHud、AiTurnRunner、RecordDialogs、ReplayController、GameController、TutorialController
## 属于纯逻辑/控制节点，直接在代码里部署。

const GameHud = preload("res://script/game/game_hud.gd")
const AiTurnRunner = preload("res://script/game/ai_turn_runner.gd")
const RecordDialogs = preload("res://script/game/record_dialogs.gd")
const ReplayController = preload("res://script/game/replay_controller.gd")
const GameController = preload("res://script/game/game_controller.gd")
const TutorialController = preload("res://script/game/tutorial_controller.gd")
const Quality = preload("res://script/core/quality.gd")

@onready var view = $BoardView
@onready var replay_panel = $UI/ReplayPanel
@onready var online_panel = $UI/OnlinePanel
@onready var tutorial_panel = $UI/TutorialPanel
@onready var net_game: FourColorNetGame = get_node("/root/NetGame") as FourColorNetGame
@onready var audio: Node = get_node_or_null("/root/Audio")

var hud
var runner
var dialogs
var game
var replay
var tutorial
var _leave_requested: bool = false


func _ready() -> void:
	Quality.apply(Global.quality, self)
	replay_panel.hide()
	online_panel.hide()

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

	tutorial = TutorialController.new()
	tutorial.name = "TutorialController"
	add_child(tutorial)

	hud.setup($UI)
	game.setup(view, hud, runner, dialogs)
	game.action_applied.connect(_on_action_audio)
	replay.setup(view, replay_panel, hud, dialogs, game)
	tutorial.setup(view, hud, game, tutorial_panel)

	if net_game.is_online:
		online_panel.show()
		net_game.state_received.connect(_on_net_state_audio)

	hud.back_pressed.connect(_on_back)
	hud.save_pressed.connect(game.save_record)

	if Global.tutorial_mode:
		Global.tutorial_mode = false
		Global.replay_record = {}
		Global.endgame_start = {}
		tutorial.start()
	elif not Global.replay_record.is_empty():
		Global.endgame_start = {}
		var record = Global.replay_record
		Global.replay_record = {}
		replay.start(record)
	elif not Global.endgame_start.is_empty():
		Global.replay_record = {}
		var endgame = Global.endgame_start
		Global.endgame_start = {}
		game.start_endgame(endgame)
	else:
		game.start_normal()


func _unhandled_input(event: InputEvent) -> void:
	if replay.active:
		return
	game.handle_input(event)


func _on_action_audio(action: Dictionary, _result: Dictionary) -> void:
	_play_action_sfx(action)


func _on_net_state_audio(state: Dictionary) -> void:
	var action = state.get("action", {})
	if action is Dictionary and not action.is_empty():
		_play_action_sfx(action)


func _play_action_sfx(action: Dictionary) -> void:
	if audio == null:
		return
	match str(action.get("type", "move")):
		"jump":
			audio.play_sfx("jump")
		"attack":
			audio.play_sfx("attack")
		_:
			audio.play_sfx("move")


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
