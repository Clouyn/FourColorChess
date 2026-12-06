extends Node

## 复盘逻辑：逐步回放、自动播放、列表定位与“继续对局”交接。

const Rules = preload("res://script/core/rules.gd")
const Record = preload("res://script/core/record.gd")

var rules
var moves: Array = []
var meta: Dictionary = {}
var mode: String = "pair"
var ply: int = 0
var active: bool = false
var auto: bool = false

var _timer: Timer = null
var _view
var _panel
var _hud
var _dialogs
var _game


func setup(view, panel, hud, dialogs, game) -> void:
	_view = view
	_panel = panel
	_hud = hud
	_dialogs = dialogs
	_game = game

	_timer = Timer.new()
	_timer.one_shot = true
	_timer.wait_time = 0.6
	_timer.timeout.connect(_on_tick)
	add_child(_timer)

	_panel.prev_pressed.connect(_on_prev)
	_panel.next_pressed.connect(_on_next)
	_panel.auto_pressed.connect(_on_auto)
	_panel.continue_pressed.connect(_on_continue)
	_panel.move_selected.connect(_on_move_selected)


func start(record: Dictionary) -> void:
	active = true
	moves = record.get("moves", [])
	meta = record.get("meta", {})
	mode = str(record.get("mode", "pair"))
	rules = Rules.new(_rule_mode(mode))
	_view.sync_pieces(rules.board)
	_hud.set_replay_mode()
	_panel.populate(moves)
	goto(0)


func goto(target_ply: int) -> void:
	if not active:
		return
	target_ply = clampi(target_ply, 0, moves.size())
	var state = Rules.new(_rule_mode(mode))
	for i in range(target_ply):
		var result: Dictionary = Record.apply_move(state, moves[i])
		if not bool(result.get("ok", false)):
			_dialogs.show_message("第 %d 手无法重放：\n%s" % [i + 1, str(result.get("error", ""))])
			return
	rules = state
	ply = target_ply
	_view.sync_pieces(rules.board)
	var over := bool(rules.check_result().get("over", false))
	_hud.set_status(_status_text())
	_panel.update_ply(ply, moves.size(), moves, over)


func _rule_mode(value: String) -> String:
	if value == "four" or value == "brawl":
		return value
	return "pair"


func _status_text() -> String:
	var text := "复盘：%s　第 %d / %d 手" % [Record.mode_text(mode), ply, moves.size()]
	if moves.size() > 0 and ply >= moves.size():
		text += "　结果：%s" % Record.result_text(str(meta.get("result", "ongoing")))
	return text


func _on_prev() -> void:
	stop_auto()
	goto(ply - 1)


func _on_next() -> void:
	stop_auto()
	goto(ply + 1)


func _on_move_selected(target_ply: int) -> void:
	stop_auto()
	goto(target_ply)


func _on_auto() -> void:
	if auto:
		stop_auto()
		return
	if moves.is_empty() or ply >= moves.size():
		return
	auto = true
	_panel.set_auto(true)
	_timer.start()


func _on_tick() -> void:
	if not auto:
		return
	if ply >= moves.size():
		stop_auto()
		return
	goto(ply + 1)
	if ply >= moves.size():
		stop_auto()
	else:
		_timer.start()


func stop_auto() -> void:
	auto = false
	if _timer != null:
		_timer.stop()
	_panel.set_auto(false)


func _on_continue(use_ai: bool) -> void:
	if not active:
		return
	var result: Dictionary = rules.check_result()
	if bool(result.get("over", false)):
		_dialogs.show_message("当前局面已经分出胜负，无法继续对局。")
		return
	var ai_level := int(meta.get("ai_level", 0))
	active = false
	stop_auto()
	_panel.hide()
	_game.start_from_state(rules, mode, use_ai, ai_level)


func leave() -> void:
	stop_auto()
	active = false
	_panel.hide()
