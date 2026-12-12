extends Node

## 模块：单局对局控制。
## 负责选子、走/跳/攻、回合、AI 接管、联机动作转发、残局启动、状态与保存入口。
## 不负责 3D 场景搭建、复盘、网络房间、对话框等外围模块。

const Rules = preload("res://script/core/rules.gd")
const Record = preload("res://script/core/record.gd")
const AiEngine = preload("res://script/core/ai_engine.gd")

## 鼠标按下后移动超过这个距离就视为“滑动”，不再当作点选。
const TAP_MAX_DISTANCE := 20.0
## 触摸的容差要按视口比例算：iPhone 横屏 expand 时视口会被拉宽，
## 固定的 20px 只有约 7~9 个 CSS 点，手指轻微抖动就会取消点选。
const TOUCH_TAP_RATIO := 0.04
const TOUCH_TAP_MIN_DISTANCE := 36.0
## 触摸事件之后的一小段时间内忽略鼠标事件。浏览器会把一次触摸再补发成
## 鼠标点击，Godot 的触摸转鼠标也会产生重复事件；直接处理触摸后，
## 这些紧跟其后的鼠标事件必须忽略，否则一次点选会被执行两次。
const TOUCH_MOUSE_SUPPRESS_MS := 500
## 规则 2.0：同一局面（棋盘 + 当前玩家）出现 3 次即进入重复局面判定。
const REPETITION_DRAW_LIMIT := 3

## 成功执行一手棋后发出，供新手教程等观察者判断着法类型。
signal action_applied(action: Dictionary, result: Dictionary)

var rules
var mode_label: String = ""
var use_ai: bool = false
var ai_level: int = 2
var net_online: bool = false
## 人机双人模式下玩家执哪一方：0 = 红绿（先手），1 = 蓝黄（后手）。
var human_player: int = 0

var game_over: bool = false
var selected_index: int = -1
var action_by_target: Dictionary = {}

var _view
var _hud
var _runner
var _dialogs
var _ai_running: bool = false
var _leave_requested: bool = false
var _press_active: bool = false
var _press_pos: Vector2 = Vector2.ZERO
var _press_is_touch: bool = false
var _press_travel: float = 0.0
var _tap_cancelled: bool = false
## 当前这次点按对应的手指编号。Web/iOS 的触摸 index 不保证从 0 开始，
## 不能把 index > 0 直接当成第二根手指，否则后续点按会全部被忽略。
var _touch_index: int = -1
var _last_touch_msec: int = -100000
var _position_counts: Dictionary = {}

@onready var net_game: FourColorNetGame = get_node("/root/NetGame") as FourColorNetGame


func setup(view, hud, runner, dialogs) -> void:
	_view = view
	_hud = hud
	_runner = runner
	_dialogs = dialogs
	if net_game.is_online:
		net_game.action_requested.connect(_on_net_action_requested)
		net_game.state_received.connect(_on_net_state)
		net_game.server_lost.connect(_on_net_server_lost)


## 开始一局新棋（模式 / AI 设置取自 Global）。
func start_normal() -> void:
	var mode := Rules.normalize_mode(str(Global.game_mode))
	net_online = net_game.is_online
	use_ai = Global.is_ai_open and not net_online
	ai_level = clampi(Global.ai_level, 1, Global.DIFFICULTY.size())
	human_player = 0
	if use_ai:
		if mode == Rules.MODE_PAIR:
			human_player = 1 if int(Global.human_side) == 1 else 0
		else:
			human_player = clampi(int(Global.human_color), 0, 3)
	rules = Rules.new(mode)
	if net_online:
		mode_label = "联机·" + Record.mode_text(mode)
	else:
		mode_label = _make_mode_label(mode, use_ai, ai_level)
	_enter_game()


## 从残局数据开始对局：重放（如需要）、校验局面、读取菜单 AI 设置并进入。
## 残局数据由残局面板提供；失败时统一提示并回到正常开局。
func start_endgame(data: Dictionary) -> void:
	var mode := Rules.normalize_mode(str(data.get("mode", Rules.MODE_PAIR)))
	var state = data.get("state", null)
	if state == null:
		state = Rules.new(mode)
		for move in data.get("moves", []):
			var result: Dictionary = Record.apply_move(state, move)
			if not bool(result.get("ok", false)):
				_endgame_failed()
				return
	if bool(state.check_result().get("over", false)):
		_endgame_failed()
		return
	for p in state.active_players():
		if not state.has_legal_action(p):
			_endgame_failed()
			return

	use_ai = bool(Global.is_ai_open)
	var level := clampi(int(Global.ai_level), 1, Global.DIFFICULTY.size())
	var label := "残局：%s" % str(data.get("title", "残局"))
	if use_ai:
		label += "·人机%s" % str(Global.DIFFICULTY[level]["name"])
	start_from_state(state, mode, use_ai, level, label)


func _endgame_failed() -> void:
	_dialogs.show_message("残局不可用，无法开始。")
	start_normal()


## 从复盘 / 残局局面继续（棋盘、历史由传入的 rules 携带）。
func start_from_state(state, mode: String, use_ai_flag: bool, ai_level_hint: int,
		label_hint: String = "") -> void:
	net_online = false
	rules = state
	use_ai = use_ai_flag
	human_player = 0
	if use_ai:
		if mode == Rules.MODE_PAIR:
			human_player = 1 if int(Global.human_side) == 1 else 0
		else:
			human_player = clampi(int(Global.human_color), 0, 3)
	Global.game_mode = mode
	Global.is_ai_open = use_ai
	if use_ai:
		var level := ai_level_hint
		if level <= 0:
			level = Global.ai_level
		ai_level = clampi(level, 1, Global.DIFFICULTY.size())
		Global.ai_level = ai_level
	mode_label = label_hint if not label_hint.is_empty() else _make_mode_label(mode, use_ai, ai_level)
	_enter_game()


func _make_mode_label(mode: String, ai: bool, level: int) -> String:
	var text := Record.mode_text(mode)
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
	_hud.set_save_visible(not net_online or net_game.is_server)
	_view.sync_pieces(rules.board)
	_reset_repetition()
	_update_status()
	if net_online and not net_game.is_server and not net_game.last_state.is_empty():
		_on_net_state(net_game.last_state)
	_after_turn()


func save_record() -> void:
	_dialogs.request_save(rules)


func handle_input(event: InputEvent) -> void:
	if _ai_running or game_over:
		_cancel_press()
		return
	if net_online and rules.current_player != _local_player_index():
		_cancel_press()
		return
	if use_ai and rules.current_player != human_player:
		_cancel_press()
		return
	# iOS / Web 上触摸不一定会被转换成鼠标事件，所以点选直接处理触摸；
	# 触摸之后紧跟的鼠标事件（系统或浏览器补发）由时间窗口过滤掉。
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		_last_touch_msec = Time.get_ticks_msec()

	if event is InputEventScreenTouch:
		if event.pressed:
			if not _press_active:
				# 上一根手指的抬起事件丢失时也能重新开始。
				_touch_index = event.index
				_begin_press(event.position, true)
			elif not _press_is_touch:
				# Web 上触摸会先被引擎补发成鼠标按下。这里其实是同一次按压，
				# 直接升级成触摸，不能把它当成“第二根手指”而取消。
				_touch_index = event.index
				_begin_press(event.position, true)
			elif event.index != _touch_index:
				# 第一根手指还按着时又按下第二根（双指缩放），取消点选。
				_tap_cancelled = true
			else:
				_begin_press(event.position, true)
		else:
			# 部分 Web 平台的 touchend index 和 touchstart 不一致；
			# 双指已经由 _tap_cancelled 处理，这里只要还按着就结束这次点按。
			if _press_active:
				_finish_press(event.position)
				_touch_index = -1
		return
	if event is InputEventScreenDrag:
		# 只累加相对位移：部分平台上 touchmove 与 touchstart 的绝对坐标尺度
		# 可能不一致，用绝对位置相减会把每次点按都误判成滑动。
		if _press_active:
			if event.index == _touch_index:
				_press_travel += event.relative.length()
				if _press_travel > _tap_limit():
					_tap_cancelled = true
			else:
				_tap_cancelled = true
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not event.pressed and _press_active and _press_is_touch:
			# 触摸抬起事件丢失时，用浏览器补发的鼠标抬起兜底。
			_finish_press(event.position)
			return
		if Time.get_ticks_msec() - _last_touch_msec < TOUCH_MOUSE_SUPPRESS_MS:
			return
		if event.pressed:
			_begin_press(event.position, false)
		else:
			_finish_press(event.position)


func _begin_press(position: Vector2, is_touch: bool) -> void:
	_press_active = true
	_press_pos = position
	_press_is_touch = is_touch
	_press_travel = 0.0
	_tap_cancelled = false
	if not is_touch:
		_touch_index = -1


func _cancel_press() -> void:
	_press_active = false
	_press_is_touch = false
	_press_travel = 0.0
	_tap_cancelled = false
	_touch_index = -1


func _tap_limit() -> float:
	if not _press_is_touch:
		return TAP_MAX_DISTANCE
	var size := get_viewport().get_visible_rect().size
	return maxf(TOUCH_TAP_MIN_DISTANCE, minf(size.x, size.y) * TOUCH_TAP_RATIO)


func _finish_press(position: Vector2) -> void:
	if not _press_active:
		return
	var was_touch := _press_is_touch
	_press_active = false
	_press_is_touch = false
	_touch_index = -1
	var cancelled := _tap_cancelled
	_tap_cancelled = false
	if cancelled:
		return
	# 触摸用按下位置拾取：部分 Web 平台的 touchend 坐标与 touchstart 尺度不同，
	# 用抬起位置反而会选空或选错。鼠标仍按抬起位置判断。
	var pick_pos := _press_pos if was_touch else position
	if not was_touch and position.distance_to(_press_pos) > TAP_MAX_DISTANCE:
		return
	var index: int = _view.pick_index(pick_pos)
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
	if net_online and not net_game.is_server:
		net_game.submit_action(action)
		return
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
	_track_repetition()
	action_applied.emit(action, result)
	if net_online and net_game.is_server:
		net_game.broadcast_state(rules, action)
	return true


# ---------------------------------------------------------------- 联机同步

func _on_net_action_requested(action: Dictionary, sender_id: int) -> void:
	if not net_online or not net_game.is_server or game_over or _ai_running:
		return
	if net_game.player_index_for_peer(sender_id, rules.mode) != rules.current_player:
		return
	_execute(action)


## 客户端收到房主广播的局面：直接替换本地规则状态，再补走子动画。
func _on_net_state(state: Dictionary) -> void:
	if not net_online or net_game.is_server:
		return
	if state.has("board"):
		var new_board: Array = state["board"]
		rules.board = new_board.duplicate()
	rules.current_player = int(state.get("current_player", rules.current_player))
	rules.move_count = int(state.get("move_count", rules.move_count))
	rules.turns_without_capture = int(
		state.get("turns_without_capture", rules.turns_without_capture))
	if state.has("captures_by_player"):
		var captures = state["captures_by_player"]
		if captures is Array:
			rules.captures_by_player = (captures as Array).duplicate()
	var action: Dictionary = state.get("action", {})
	_reset_selection()
	if not action.is_empty():
		_view.apply_move_visual(
			int(action.get("from", 0)), int(action.get("to", 0)), str(action.get("type", "")))
	else:
		_view.sync_pieces(rules.board)
	_update_status()


func _on_net_server_lost() -> void:
	if not net_online:
		return
	game_over = true
	_hud.set_status("房主已断开，对局结束")


# ---------------------------------------------------------------- 回合 / AI

func _after_turn() -> void:
	_update_status()
	if game_over:
		return
	if use_ai and not _ai_running and rules.current_player != human_player:
		_run_ai_turns()


func _run_ai_turns() -> void:
	_ai_running = true
	var passes := 0
	while not game_over and not _leave_requested and use_ai and rules.current_player != human_player:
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

func _reset_repetition() -> void:
	_position_counts.clear()
	if not net_online:
		_position_counts[_position_key()] = 1


func _position_key() -> String:
	# 大乱斗的吃子数也是局面的一部分，不能把不同比分的同名棋盘当成重复。
	return "%s|%d|%s|%s" % [
		rules.mode, rules.current_player, str(rules.board), str(rules.captures_by_player)]


func _track_repetition() -> void:
	if net_online:
		return
	var key := _position_key()
	var count := int(_position_counts.get(key, 0)) + 1
	_position_counts[key] = count
	if count >= REPETITION_DRAW_LIMIT:
		rules.force_draw()


func _update_status() -> void:
	var result: Dictionary = rules.check_result()
	var color_index: int = rules.current_player
	if bool(result.get("over", false)):
		game_over = true
		var winner: int = int(result.get("winner", -1))
		var reason := str(result.get("reason", ""))
		if winner >= 0:
			color_index = winner
			if reason == "capture_limit":
				_hud.set_status("大乱斗结束：%s 吃子最多，获胜！" % _player_name(winner))
			else:
				_hud.set_status("%s 获胜！" % _player_name(winner))
		elif reason == "capture_limit":
			_hud.set_status("大乱斗结束：吃子数相同，平局")
		elif reason == "repetition":
			_hud.set_status("平局（重复局面）")
		else:
			_hud.set_status("平局")
	else:
		if rules.mode == Rules.MODE_BRAWL:
			var caps: Array = rules.captures_by_player
			_hud.set_status("大乱斗　%s　吃子 红%d绿%d蓝%d黄%d" % [
				_player_name(rules.current_player),
				int(caps[0]), int(caps[1]), int(caps[2]), int(caps[3]),
			])
		else:
			_hud.set_status("%s　当前回合：%s" % [mode_label, _player_name(rules.current_player)])
	if net_online:
		_hud.set_status_color(Color(net_game.color_for_index(color_index)))
	else:
		_hud.set_status_color(Color(0.22, 0.16, 0.10))


func _local_player_index() -> int:
	if not net_online:
		return human_player
	return net_game.local_player_index(rules.mode)


func _player_name(player_index: int) -> String:
	if net_online:
		var net_name: String = net_game.player_name_for_player(player_index, rules.mode)
		if not net_name.is_empty():
			return net_name
	if rules.mode == "four" or rules.mode == "brawl":
		var names := {"R": "红方", "G": "绿方", "B": "蓝方", "Y": "黄方"}
		return str(names.get(str(rules.players[player_index][0]), "玩家"))
	return "红绿方" if player_index == 0 else "蓝黄方"
