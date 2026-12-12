class_name FourColorRules
extends RefCounted

## 模块：四色棋规则引擎（纯逻辑，不依赖场景 / 渲染，可直接在编辑器内单元测试）。
##
## 棋盘是 7x7 内部网格，索引 index = y * SIZE + x。
## 格子取值：
##   ""       空位
##   "R/G/B/Y" 棋子（红/绿/蓝/黄）
##   "X"      禁区（四角）
##
## 行动类型（一次行动即一个 {from, to, type}）：
##   move   走：向上下左右移动一格到空位
##   jump   跳：沿直线跳过遇到的第一个棋子，落在其正后方空位
##   attack 攻：相邻的同色己方棋子作炮架，沿直线吃掉遇到的第一个敌方棋子
##               （后方棋子前移替换目标，炮架不动，目标被消灭）


const SIZE := 7
const EMPTY := ""
const BLOCK := "X"
const MODE_PAIR := "pair"
const MODE_FOUR := "four"
const MODE_BRAWL := "brawl"
## 大乱斗固定步数（每次行动算一步）。
const BRAWL_LIMIT := 100

const DIRECTIONS := [
	Vector2i(0, -1),
	Vector2i(0, 1),
	Vector2i(-1, 0),
	Vector2i(1, 0),
]

# ---------------------------------------------------------------- 局面状态

## 扁平棋盘，长度 SIZE * SIZE。
var board: Array = []
## "pair" = 红绿 vs 蓝黄；"four" = 红/绿/蓝/黄 各自为战；
## "brawl" = 大乱斗，四人规则 + 100 步吃子数决胜。
var mode: String = MODE_PAIR
## 每位玩家控制的颜色：pair -> [["R","G"], ["B","Y"]]（红绿固定先手）；
## four / brawl -> [["R"],["G"],["B"],["Y"]]。
var players: Array = []
## 当前行动玩家在 players 中的下标。
var current_player: int = 0
## 已执行行动数。
var move_count: int = 0
## 每位玩家累计吃掉的棋子数（大乱斗按此判定胜负）。
var captures_by_player: Array = []
## 距离上次吃子的行动数（用于将来的“僵局”判定）。
var turns_without_capture: int = 0

## 行动历史，供 undo_last() 撤销。
var _history: Array = []
var _forced_draw: bool = false


func _init(initial_mode: String = MODE_PAIR) -> void:
	new_game(initial_mode)


# ---------------------------------------------------------------- 坐标 / 静态工具

## 把外部传入的模式字符串统一成 "pair" / "four" / "brawl"。
static func normalize_mode(value: String) -> String:
	var normalized := value.strip_edges().to_lower()
	if normalized == MODE_FOUR or normalized == MODE_BRAWL:
		return normalized
	return MODE_PAIR


static func index_of(x: int, y: int) -> int:
	return y * SIZE + x


static func coords(index: int) -> Vector2i:
	var x: int = index % SIZE
	var y: int = int((index - x) / float(SIZE))
	return Vector2i(x, y)


static func in_bounds(x: int, y: int) -> bool:
	return x >= 0 and x < SIZE and y >= 0 and y < SIZE


static func is_piece(value: String) -> bool:
	return value != EMPTY and value != BLOCK


static func make_initial_board() -> Array:
	# X R R R R R X
	# Y . . . . . G
	# Y . . . . . G
	# Y . . . . . G
	# Y . . . . . G
	# Y . . . . . G
	# X B B B B B X
	var b: Array = []
	b.resize(SIZE * SIZE)
	for i in range(b.size()):
		b[i] = EMPTY
	for x in range(1, SIZE - 1):
		b[index_of(x, 0)] = "R"
		b[index_of(x, SIZE - 1)] = "B"
	for y in range(1, SIZE - 1):
		b[index_of(0, y)] = "Y"
		b[index_of(SIZE - 1, y)] = "G"
	for corner in [0, SIZE - 1, SIZE * (SIZE - 1), SIZE * SIZE - 1]:
		b[corner] = BLOCK
	return b


# ---------------------------------------------------------------- 开局 / 克隆

func new_game(game_mode: String = MODE_PAIR) -> void:
	mode = normalize_mode(game_mode)
	if mode == MODE_PAIR:
		players = [["R", "G"], ["B", "Y"]]
	else:
		players = [["R"], ["G"], ["B"], ["Y"]]
	board = make_initial_board()
	current_player = 0
	move_count = 0
	turns_without_capture = 0
	captures_by_player.clear()
	for _p in players.size():
		captures_by_player.append(0)
	_history.clear()
	_forced_draw = false


## 复制一份独立局面，供 AI 搜索推演使用。
func clone():
	var copy = get_script().new(mode)
	copy.board = board.duplicate()
	copy.players = players.duplicate(true)
	copy.current_player = current_player
	copy.move_count = move_count
	copy.captures_by_player = captures_by_player.duplicate()
	copy.turns_without_capture = turns_without_capture
	copy._history = _history.duplicate(true)
	copy._forced_draw = _forced_draw
	return copy


# ---------------------------------------------------------------- 基础查询

func get_cell(x: int, y: int) -> String:
	if not in_bounds(x, y):
		return BLOCK
	return board[index_of(x, y)]


func set_cell(x: int, y: int, value: String) -> void:
	if in_bounds(x, y):
		board[index_of(x, y)] = value


func player_of_color(color: String) -> int:
	for p in range(players.size()):
		if color in players[p]:
			return p
	return -1


func count_color(color: String) -> int:
	var total := 0
	for value in board:
		if value == color:
			total += 1
	return total


## 规则 2.0：双人模式每个颜色都 < 3（即 ≤2）时淘汰；
## 四人 / 大乱斗每个颜色都 < 2（即 ≤1）时淘汰。
func is_eliminated(player_index: int) -> bool:
	var threshold := 3 if mode == MODE_PAIR else 2
	for color in players[player_index]:
		if count_color(color) >= threshold:
			return false
	return true


func active_players() -> Array:
	var alive: Array = []
	for p in range(players.size()):
		if not is_eliminated(p):
			alive.append(p)
	return alive


## 每位玩家在棋盘上还剩多少枚棋子（重复局面判定用）。
func board_counts_by_player() -> Array:
	var counts: Array = []
	for p in range(players.size()):
		var total := 0
		for color in players[p]:
			total += count_color(color)
		counts.append(total)
	return counts


## 重复局面：棋盘上棋子数最多的一方获胜；并列则平局。
func _repetition_result() -> Dictionary:
	var counts := board_counts_by_player()
	var best := -1
	var leaders: Array = []
	for p in range(counts.size()):
		var value := int(counts[p])
		if value > best:
			best = value
			leaders = [p]
		elif value == best:
			leaders.append(p)
	var winner := int(leaders[0]) if leaders.size() == 1 else -1
	return {
		"over": true,
		"winner": winner,
		"draw": winner < 0,
		"reason": "repetition",
		"active": active_players(),
		"board_counts": counts,
	}


## 大乱斗：100 步后吃子数最多的玩家获胜；并列则平局。
func _capture_limit_result() -> Dictionary:
	var best := -1
	var leaders: Array = []
	for p in range(captures_by_player.size()):
		var value := int(captures_by_player[p])
		if value > best:
			best = value
			leaders = [p]
		elif value == best:
			leaders.append(p)
	var winner := int(leaders[0]) if leaders.size() == 1 else -1
	return {
		"over": true,
		"winner": winner,
		"draw": winner < 0,
		"reason": "capture_limit",
		"active": active_players(),
		"captures": captures_by_player.duplicate(),
	}


## 结果：淘汰到最后一人、重复局面或大乱斗满 100 步时结束。
func check_result() -> Dictionary:
	if _forced_draw:
		return _repetition_result()
	var alive := active_players()
	if alive.size() <= 1:
		return {
			"over": true,
			"winner": int(alive[0]) if alive.size() == 1 else -1,
			"draw": alive.is_empty(),
			"reason": "elimination",
			"active": alive,
		}
	if mode == MODE_BRAWL and move_count >= BRAWL_LIMIT:
		return _capture_limit_result()
	return {"over": false, "winner": -1, "draw": false, "active": alive}


func is_game_over() -> bool:
	return check_result()["over"]


## 由对局控制层判定“重复局面”后调用；之后 check_result 按场上棋子数判定胜者。
func force_draw() -> void:
	_forced_draw = true


# ---------------------------------------------------------------- 着法生成

## 生成某位玩家的全部合法行动（默认当前玩家）。
func legal_actions(player_index: int = -1) -> Array:
	if player_index < 0:
		player_index = current_player
	var actions: Array = []
	var own: Array = players[player_index]
	for i in range(board.size()):
		if board[i] in own:
			actions.append_array(piece_actions(i, player_index))
	return actions


## 生成某一枚棋子的全部合法行动。
func piece_actions(from_index: int, player_index: int = -1) -> Array:
	var actions: Array = []
	var color: String = board[from_index]
	if not is_piece(color):
		return actions
	if player_index < 0:
		player_index = player_of_color(color)
	if player_index < 0:
		return actions
	var own: Array = players[player_index]
	var origin := coords(from_index)

	for dir in DIRECTIONS:
		var nx: int = origin.x + dir.x
		var ny: int = origin.y + dir.y
		if not in_bounds(nx, ny):
			continue
		var near: String = board[index_of(nx, ny)]

		# 走：相邻空位
		if near == EMPTY:
			actions.append({"from": from_index, "to": index_of(nx, ny), "type": "move"})

		# 跳：沿直线找到第一个棋子，检查其正后方是否为空
		var jx: int = nx
		var jy: int = ny
		while in_bounds(jx, jy):
			var cell: String = board[index_of(jx, jy)]
			if cell == BLOCK:
				break
			if is_piece(cell):
				var lx: int = jx + dir.x
				var ly: int = jy + dir.y
				if in_bounds(lx, ly) and board[index_of(lx, ly)] == EMPTY:
					actions.append({"from": from_index, "to": index_of(lx, ly), "type": "jump"})
				break
			jx += dir.x
			jy += dir.y

		# 攻：相邻同色棋子作炮架，沿直线吃到第一个敌方棋子
		if near == color:
			var ax: int = nx + dir.x
			var ay: int = ny + dir.y
			while in_bounds(ax, ay):
				var target: String = board[index_of(ax, ay)]
				if target == BLOCK:
					break
				if target != EMPTY:
					if not (target in own):
						actions.append({"from": from_index, "to": index_of(ax, ay), "type": "attack"})
					break
				ax += dir.x
				ay += dir.y

	return actions


func has_legal_action(player_index: int = -1) -> bool:
	return not legal_actions(player_index).is_empty()


## 在当前（或指定）玩家的合法行动中查找一个具体行动；找不到返回空字典。
func find_action(from_index: int, to_index: int, type: String, player_index: int = -1) -> Dictionary:
	for action in legal_actions(player_index):
		if int(action["from"]) == from_index and int(action["to"]) == to_index and str(action["type"]) == type:
			return action
	return {}


# ---------------------------------------------------------------- 执行 / 撤销 / 回合

## 执行一个行动。validate 为 false 时跳过合法性校验（供 AI 内部推演）。
func apply(action: Dictionary, validate: bool = true) -> Dictionary:
	var from_index: int = int(action.get("from", -1))
	var to_index: int = int(action.get("to", -1))
	var type: String = str(action.get("type", ""))
	if from_index < 0 or from_index >= board.size() or to_index < 0 or to_index >= board.size():
		return {"ok": false, "reason": "out_of_range"}
	if validate and find_action(from_index, to_index, type, current_player).is_empty():
		return {"ok": false, "reason": "illegal_action"}

	var moving: String = board[from_index]
	var target: String = board[to_index]
	_history.append({
		"from": from_index,
		"to": to_index,
		"type": type,
		"moving": moving,
		"target": target,
		"current_player": current_player,
		"captures_by_player": captures_by_player.duplicate(),
		"turns_without_capture": turns_without_capture,
	})

	board[to_index] = moving
	board[from_index] = EMPTY
	if type == "attack":
		turns_without_capture = 0
		captures_by_player[current_player] = int(captures_by_player[current_player]) + 1
	else:
		turns_without_capture += 1
	move_count += 1

	return {
		"ok": true,
		"type": type,
		"color": moving,
		"captured": target if type == "attack" else EMPTY,
	}


func undo_last() -> bool:
	if _history.is_empty():
		return false
	var last: Dictionary = _history.pop_back()
	board[int(last["from"])] = last["moving"]
	board[int(last["to"])] = last["target"]
	current_player = int(last["current_player"])
	if last.has("captures_by_player"):
		captures_by_player = (last["captures_by_player"] as Array).duplicate()
	turns_without_capture = int(last["turns_without_capture"])
	move_count -= 1
	return true


## 返回对局历史（深拷贝），供棋谱导出使用。
func get_history() -> Array:
	return _history.duplicate(true)


## 轮到下一位未被淘汰的玩家。
func end_turn() -> void:
	var total := players.size()
	for step in range(1, total + 1):
		var candidate := (current_player + step) % total
		if not is_eliminated(candidate):
			current_player = candidate
			return


# ---------------------------------------------------------------- 调试

func to_ascii() -> String:
	var lines: Array = []
	for y in range(SIZE):
		var row := ""
		for x in range(SIZE):
			var value: String = board[index_of(x, y)]
			row += ("." if value == EMPTY else value)
		lines.append(row)
	return "\n".join(PackedStringArray(lines))
