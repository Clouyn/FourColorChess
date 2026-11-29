extends Node

## 正常对局：选子、走/跳/攻、回合、AI 接管、状态与保存入口。
## 不负责 3D 场景搭建、复盘或对话框实现。

const Rules = preload("res://script/core/rules.gd")
const AiEngine = preload("res://script/core/ai_engine.gd")

var rules
var mode_label: String = ""
var use_ai: bool = false
var ai_level: int = 2

var game_over: bool = false
var selected_index: int = -1
var action_by_target: Dictionary = {}

var _view
var _hud
var _runner
var _dialogs
var _ai_running: bool = false
var _leave_requested: bool = false


func setup(view, hud, runner, dialogs) -> void:
	_view = view
	_hud = hud
	_runner = runner
	_dialogs = dialogs


## 开始一局新棋（模式 / AI 设置取自 Global）。
func start_normal() -> void:
	var mode := "four" if Global.game_mode == "four" else "pair"
	use_ai = Global.is_ai_open
	ai_level = clampi(Global.ai_level, 1, Global.DIFFICULTY.size())
	rules = Rules.new(mode)
	mode_label = _make_mode_label(mode, use_ai, ai_level)
	_enter_game()


## 从复盘局面继续（棋盘、历史由传入的 rules 携带）。
func start_from_state(state, mode: String, use_ai_flag: bool, ai_level_hint: int) -> void:
	rules = state
	use_ai = use_ai_flag
	Global.game_mode = mode
	Global.is_ai_open = use_ai
	if use_ai:
		var level := ai_level_hint
		if level <= 0:
			level = Global.ai_level
		ai_level = clampi(level, 1, Global.DIFFICULTY.size())
		Global.ai_level = ai_level
	mode_label = _make_mode_label(mode, use_ai, ai_level)
	_enter_game()


func _make_mode_label(mode: String, ai: bool, level: int) -> String:
	var text := "四人模式" if mode == "four" else "双人模式"
	if ai:
		var idx := clampi(level, 1, Global.DIFFICULTY.size())
		text += "·人机%s" % str(Global.DIFFICULTY[idx]["name"])
	return text


func _enter_game() -> void:
	game_over = false
	selected_index = -1
	action_by_target.clear()
	_ai_running = false
	_leave_requested = false
	_hud.set_normal_mode()
	_hud.set_save_visible(true)
	_view.sync_pieces(rules.board)
	_update_status()
	_after_turn()


func save_record() -> void:
	_dialogs.request_save(rules)


func handle_input(event: InputEvent) -> void:
	if _ai_running:
		return
	if event is InputEventKey and event.pressed and event.keycode == KEY_R:
		get_tree().reload_current_scene()
		return
	if game_over:
		return
	if use_ai and rules.current_player != 0:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var index: int = _view.pick_index(event.position)
		if index >= 0:
			_handle_click(index)


# ---------------------------------------------------------------- 交互

func _handle_click(index: int) -> void:
	if selected_index == -1:
		if _is_current_color(str(rules.board[index])):
			_select(index)
		return
	if index == selected_index:
		_deselect()
		return
	if action_by_target.has(index):
		_execute(action_by_target[index])
		return
	if _is_current_color(str(rules.board[index])):
		_deselect()
		_select(index)
		return
	_deselect()


func _is_current_color(color: String) -> bool:
	if color == "" or color == "X":
		return false
	return color in rules.players[rules.current_player]


func _select(index: int) -> void:
	selected_index = index
	_view.set_piece_float(index, true)
	action_by_target.clear()
	var actions: Array = rules.piece_actions(index, rules.current_player)
	for action in actions:
		action_by_target[int(action["to"])] = action
	_view.show_highlights(actions)


func _deselect() -> void:
	if selected_index >= 0:
		_view.set_piece_float(selected_index, false)
	selected_index = -1
	action_by_target.clear()
	_view.clear_highlights()


func _reset_selection() -> void:
	if selected_index >= 0:
		_view.reset_piece_float(selected_index)
	selected_index = -1
	action_by_target.clear()
	_view.clear_highlights()


func _execute(action: Dictionary) -> void:
	if _apply_action(action):
		_after_turn()


func _apply_action(action: Dictionary) -> bool:
	var from_index := int(action["from"])
	var to_index := int(action["to"])
	var type := str(action["type"])

	var result: Dictionary = rules.apply(action, true)
	if not bool(result.get("ok", false)):
		return false

	_view.apply_move_visual(from_index, to_index, type)
	_reset_selection()
	rules.end_turn()
	return true


# ---------------------------------------------------------------- 回合 / AI

func _after_turn() -> void:
	_update_status()
	if game_over:
		return
	if use_ai and not _ai_running and rules.current_player != 0:
		_run_ai_turns()


func _run_ai_turns() -> void:
	_ai_running = true
	var passes := 0
	while not game_over and not _leave_requested and use_ai and rules.current_player != 0:
		_hud.set_status("%s　AI 思考中…" % mode_label)
		await get_tree().create_timer(0.2).timeout
		_runner.reset_cancel()
		if game_over or _leave_requested:
			break
		var settings: Dictionary = AiEngine.settings_for_level(ai_level)
		var action: Dictionary = await _runner.think(rules, int(settings["depth"]), int(settings["time_ms"]))
		if game_over or _leave_requested:
			break
		if action.is_empty():
			rules.end_turn()
			passes += 1
			_update_status()
			if passes >= rules.players.size():
				break
			continue
		passes = 0
		if not _apply_action(action):
			break
		_update_status()
		await get_tree().create_timer(0.2).timeout
	_ai_running = false
	if _leave_requested:
		return
	if not game_over:
		_update_status()


func is_ai_running() -> bool:
	return _ai_running


func request_leave() -> void:
	_leave_requested = true
	_runner.cancel()


func wait_until_idle() -> void:
	while _ai_running:
		await get_tree().process_frame


# ---------------------------------------------------------------- 状态

func _update_status() -> void:
	var result: Dictionary = rules.check_result()
	if bool(result.get("over", false)):
		game_over = true
		var winner: int = int(result.get("winner", -1))
		if winner >= 0:
			_hud.set_status("%s 获胜！" % _player_name(winner))
		else:
			_hud.set_status("平局")
	else:
		_hud.set_status("%s　当前回合：%s" % [mode_label, _player_name(rules.current_player)])


func _player_name(player_index: int) -> String:
	if rules.mode == "four":
		var names := {"R": "红方", "G": "绿方", "B": "蓝方", "Y": "黄方"}
		return str(names.get(str(rules.players[player_index][0]), "玩家"))
	return "红绿方" if player_index == 0 else "蓝黄方"
