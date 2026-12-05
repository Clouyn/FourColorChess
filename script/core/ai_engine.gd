class_name FourColorAI
extends RefCounted

## ============================================================
## 四色棋 AI —— 新手也能看懂的运行原理
## ============================================================
##
## AI 每一步是这样想的：
##   1. 假设自己走某一步（比如吃掉一颗蓝棋）；
##   2. 再假设对手会走“对他最有利”的一步；
##   3. 自己再走…… 如此往后推演若干步；
##   4. 给最后得到的每个局面打分（evaluate），分越高对我越有利；
##   5. 在所有第一步里，挑“推演后分数最高”的那一步落子。
##
## 为了让它在有限时间里想得更远，用了三个加速技巧：
##   - Alpha-Beta 剪枝：某条路已经明显不如当前最好选择，就不往下算了；
##   - 迭代加深：先只想 1 层，再想 2 层、3 层……时间到就用上一层的结果；
##   - 置换表：记住“这个局面以前算过”，避免重复计算。
##
## 四人模式下，除自己以外的三家都当成“对手”（偏执搜索）。
##
## 想调整 AI？只改下面【可调参数】这一段即可，每个参数都写了说明。
## ============================================================


# 规则引擎（把 0..48 的棋盘编号换算成 x,y 坐标）
const Rules = preload("res://script/core/rules.gd")


# ============================================================
# 可调参数（改这里就能改变 AI 的强弱和“性格”）
# ============================================================

# --- 1. 子力价值：棋子数量有多重要 ---
# 数值越大，AI 越“惜子”，越愿意为了多吃一颗子而行动。
const PIECE_VALUE := 10.0

# 对手每颗棋子的分数 = PIECE_VALUE × 下面的比例。
# 双人模式：只有一个对手，比例高一些（更重视双方子力差）。
const ENEMY_RATIO_PAIR := 0.90
# 四人模式：另外三家加起来是很多子，所以单家权重低一些。
const ENEMY_RATIO_FOUR := 0.70

# --- 2. 位置价值：棋子越靠中心越好 ---
# 数值越大，AI 越喜欢把棋子往棋盘中间走；设为 0 就完全不看位置。
const CENTER_WEIGHT := 0.20
# 7×7 棋盘中心到边缘的最大距离，一般不用改。
const BOARD_CENTER := 3

# --- 3. 阵型价值：同色棋子抱团会加分 ---
# 数值越大，AI 越喜欢把棋子连成一片（更容易形成炮/三角炮/大炮）。
const FORMATION_PAIR := 0.5     # 相邻两子（横或竖）
const FORMATION_L := 1.5        # L 形三子（横 + 竖）
const FORMATION_BLOCK := 2.5    # 2×2 四方块

# --- 4. 淘汰奖励：每淘汰一个对手额外加分 ---
const ELIMINATE_BONUS := 12.0

# --- 5. 胜负分：看到必胜/必败时用的极大值，一般不用改 ---
const WIN_SCORE := 1.0e9
const LOSS_SCORE := -1.0e9

# --- 6. 着法排序优先级：只影响“思考速度”，不影响最终想多远 ---
# 先尝试的着法排在前面，能让剪枝更早生效、同样时间想得更深。
const ORDER_ATTACK := 1000.0    # 吃子
const ORDER_JUMP := 100.0       # 跳
const ORDER_MOVE := 10.0        # 走
const ORDER_CENTER_WEIGHT := 3.0  # 落点越靠中心越优先尝试
const ORDER_PREV_BEST := 10000.0  # 上一轮已知的最佳着法最先尝试

# --- 7. 难度：搜索深度和思考时间 ---
# 难度表统一放在 Global.DIFFICULTY（code/global.gd），菜单和对局共用同一份配置。

# --- 8. 其它搜索参数，一般不用改 ---
const DEFAULT_DEPTH := 5          # choose_action 不传深度时用这个
const DEFAULT_TIME_MS := 550      # choose_action 不传时间时用这个
const TIME_CHECK_EVERY := 128     # 每搜索这么多个节点，检查一次是否超时

# 置换表里的三种“分数性质”，用于正确地复用缓存。
const TT_EXACT := 0
const TT_LOWER := 1
const TT_UPPER := 2


var _root_player: int = -1
var _deadline: int = 0
var _aborted: bool = false
var _nodes: int = 0
var _tt: Dictionary = {}
var _cancel_check: Callable = Callable()


## 根据难度等级（1~5）取出深度和时间配置。
static func settings_for_level(level: int) -> Dictionary:
	return Global.DIFFICULTY.get(clampi(level, 1, Global.DIFFICULTY.size()), Global.DIFFICULTY[2])


## 计算当前玩家（state.current_player）的最佳着法。
## - max_depth：最多往后想几层
## - time_ms：最多思考多少毫秒（到点会提前收工）
## 返回 {"from": 位置, "to": 位置, "type": "move/jump/attack"}
## 如果没有合法着法，返回空字典 {}。
func choose_action(state, max_depth: int = DEFAULT_DEPTH, time_ms: int = DEFAULT_TIME_MS,
		cancel_check: Callable = Callable()) -> Dictionary:
	# 在副本上推演，绝不修改真实对局。
	var search = state.clone()
	_root_player = search.current_player
	_deadline = Time.get_ticks_msec() + maxi(30, time_ms)
	_aborted = false
	_nodes = 0
	_tt.clear()
	_cancel_check = cancel_check

	var best_action: Dictionary = {}
	var best_score := -INF
	var prev_best: Dictionary = {}

	# 迭代加深：1 层、2 层、3 层…… 每完成一层就记住结果。
	# 如果下一层想不完（超时），就退回用上一层的结果。
	for depth in range(1, max_depth + 1):
		var result := _search_root(search, depth, prev_best)
		if bool(result.get("aborted", true)):
			if best_action.is_empty():
				best_action = result.get("action", {})
			break
		var action: Dictionary = result.get("action", {})
		if not action.is_empty():
			best_action = action
			prev_best = action
			best_score = float(result.get("score", 0.0))
		if best_score >= WIN_SCORE:
			break
		if Time.get_ticks_msec() >= _deadline:
			break

	return best_action


# ---------------------------------------------------------------- 搜索

## 根节点：把所有第一步都试一遍，选分数最高的。
func _search_root(state, depth: int, prev_best: Dictionary) -> Dictionary:
	var actions := _ordered_actions(state, state.current_player, prev_best)
	if actions.is_empty():
		return {"aborted": false, "action": {}, "score": _evaluate(state)}

	var best_action: Dictionary = actions[0]
	var best_score := -INF
	var alpha := -INF
	var beta := INF

	for action in actions:
		if _time_up():
			return {"aborted": true, "action": best_action, "score": best_score}

		# 在副本上“假装走一步”，并切换到下一位玩家。
		state.apply(action, false)
		state.end_turn()
		var score := _ab(state, depth - 1, alpha, beta)
		state.undo_last()  # 撤销，恢复原局面

		if _aborted:
			return {"aborted": true, "action": best_action, "score": best_score}

		if score > best_score:
			best_score = score
			best_action = action
		if best_score > alpha:
			alpha = best_score

	return {"aborted": false, "action": best_action, "score": best_score}


## 核心 Alpha-Beta 搜索。
## 轮到“自己”时取最大分；轮到“对手”时取最小分（即对手会尽量压低我的分）。
## alpha 是“我至少能拿到的分”，beta 是“对手最多能让我拿到的分”；
## 当 alpha >= beta 时，这条路已经不可能影响最终选择，直接剪掉。
func _ab(state, depth: int, alpha: float, beta: float) -> float:
	if _aborted:
		return 0.0
	if _time_up():
		_aborted = true
		return 0.0

	if depth <= 0:
		return _evaluate(state)

	var terminal = _terminal_score(state)
	if terminal != null:
		return float(terminal)

	# 置换表：如果这个局面以前算过，而且当时想得更深，就直接用结果。
	var key := _key(state)
	var entry: Variant = _tt.get(key)
	var alpha_orig := alpha
	var beta_orig := beta
	if entry != null and int(entry["depth"]) >= depth:
		var flag := int(entry["flag"])
		var cached := float(entry["value"])
		if flag == TT_EXACT:
			return cached
		elif flag == TT_LOWER:
			alpha = maxf(alpha, cached)
		else:
			beta = minf(beta, cached)
		if alpha >= beta:
			return cached

	var maximizing: bool = state.current_player == _root_player
	var actions := _ordered_actions(state, state.current_player, {})
	var value: float

	if actions.is_empty():
		# 没有合法着法：跳过这一位玩家，继续往下想。
		var prev: int = state.current_player
		state.end_turn()
		value = _ab(state, depth - 1, alpha, beta)
		state.current_player = prev
	else:
		value = -INF if maximizing else INF
		for action in actions:
			if _time_up():
				_aborted = true
				break
			state.apply(action, false)
			state.end_turn()
			var child := _ab(state, depth - 1, alpha, beta)
			state.undo_last()
			if _aborted:
				return value
			if maximizing:
				if child > value:
					value = child
				if value > alpha:
					alpha = value
			else:
				if child < value:
					value = child
				if value < beta:
					beta = value
			if alpha >= beta:
				break

	if _aborted:
		return value

	# 把这次算出的分数写进置换表，下次遇到同样局面可复用。
	var flag2 := TT_EXACT
	if value <= alpha_orig:
		flag2 = TT_UPPER
	elif value >= beta_orig:
		flag2 = TT_LOWER
	_tt[key] = {"depth": depth, "value": value, "flag": flag2}
	return value


# ---------------------------------------------------------------- 评估

## 给当前局面打分（站在“根玩家”的角度，分越高越好）。
## 打分 = 子力 + 中心位置 + 阵型，对手的部分按比例扣掉。
func _evaluate(state) -> float:
	var counts := {}
	var center := {}
	var form := {}
	var board: Array = state.board

	for y in range(7):
		for x in range(7):
			var v: String = board[y * 7 + x]
			if v == "" or v == "X":
				continue

			# 数量
			counts[v] = int(counts.get(v, 0)) + 1

			# 离中心越近，累计值越高
			var d: int = maxi(absi(x - BOARD_CENTER), absi(y - BOARD_CENTER))
			center[v] = int(center.get(v, 0)) + (BOARD_CENTER - d)

			# 阵型：右边同色 +0.5，下边同色 +0.5，右下也能连成 L/方块再加分
			var f := 0.0
			var right: bool = x < 6 and board[y * 7 + x + 1] == v
			var down: bool = y < 6 and board[(y + 1) * 7 + x] == v
			if right:
				f += FORMATION_PAIR
			if down:
				f += FORMATION_PAIR
			if right and down:
				f += FORMATION_L
				if x < 6 and y < 6 and board[(y + 1) * 7 + x + 1] == v:
					f += FORMATION_BLOCK
			form[v] = float(form.get(v, 0.0)) + f

	var root_colors: Array = state.players[_root_player]
	var root_alive := false
	for col in root_colors:
		if int(counts.get(col, 0)) > 1:
			root_alive = true
			break
	if not root_alive:
		return LOSS_SCORE

	var others_alive := 0
	for p in range(state.players.size()):
		if p == _root_player:
			continue
		var alive := false
		for col in state.players[p]:
			if int(counts.get(col, 0)) > 1:
				alive = true
				break
		if alive:
			others_alive += 1
	if others_alive == 0:
		return WIN_SCORE

	var enemy_ratio: float = ENEMY_RATIO_FOUR if state.mode == "four" else ENEMY_RATIO_PAIR
	var score := 0.0
	for col in ["R", "G", "B", "Y"]:
		var material := float(counts.get(col, 0)) * PIECE_VALUE
		var positional := float(center.get(col, 0)) * CENTER_WEIGHT + float(form.get(col, 0.0))
		if col in root_colors:
			score += material + positional
		else:
			score -= (material + positional) * enemy_ratio

	# 已经淘汰了几个对手，也给奖励
	score += float(state.players.size() - 1 - others_alive) * ELIMINATE_BONUS
	return score


## 快速判断是否已经分出胜负；没分出返回 null。
func _terminal_score(state):
	var counts := {}
	for v in state.board:
		if v == "" or v == "X":
			continue
		counts[v] = int(counts.get(v, 0)) + 1

	var root_alive := false
	for col in state.players[_root_player]:
		if int(counts.get(col, 0)) > 1:
			root_alive = true
			break
	if not root_alive:
		return LOSS_SCORE

	var others_alive := 0
	for p in range(state.players.size()):
		if p == _root_player:
			continue
		var alive := false
		for col in state.players[p]:
			if int(counts.get(col, 0)) > 1:
				alive = true
				break
		if alive:
			others_alive += 1
	if others_alive == 0:
		return WIN_SCORE
	return null


# ---------------------------------------------------------------- 工具

## 着法排序：好棋先试，剪枝更有效（只影响速度，不改变最终选择）。
func _ordered_actions(state, player: int, prev_best: Dictionary) -> Array:
	var actions: Array = state.legal_actions(player)
	if actions.size() <= 1:
		return actions

	var scored: Array = []
	for action in actions:
		scored.append({"action": action, "score": _action_score(action, prev_best)})
	scored.sort_custom(func(a, b): return float(a["score"]) > float(b["score"]))

	var ordered: Array = []
	for item in scored:
		ordered.append(item["action"])
	return ordered


func _action_score(action: Dictionary, prev_best: Dictionary) -> float:
	var score := 0.0
	match str(action["type"]):
		"attack":
			score += ORDER_ATTACK
		"jump":
			score += ORDER_JUMP
		_:
			score += ORDER_MOVE

	var to := Rules.coords(int(action["to"]))
	score += float(BOARD_CENTER - maxi(absi(to.x - BOARD_CENTER), absi(to.y - BOARD_CENTER))) * ORDER_CENTER_WEIGHT

	if not prev_best.is_empty():
		if int(action["from"]) == int(prev_best["from"]) \
				and int(action["to"]) == int(prev_best["to"]) \
				and str(action["type"]) == str(prev_best["type"]):
			score += ORDER_PREV_BEST
	return score


## 置换表的 key：棋盘内容 + 当前轮到谁。
##
## 注意：空位在 board 里是 ""，直接 join 的话不占字符，会把不同局面混成同一个键
## （例如 R.... 和 .R... 都得到 "R"），置换表就会拿别的局面的分数当真。
## 所以这里先把空位换成 "."，保证每个格子固定占一个字符。
func _key(state) -> String:
	var board: Array = state.board
	var parts := PackedStringArray()
	parts.resize(board.size() + 2)
	for i in range(board.size()):
		var v: String = board[i]
		parts[i] = "." if v == "" else v
	parts[board.size()] = "|"
	parts[board.size() + 1] = str(state.current_player)
	return "".join(parts)


## 每搜索若干节点检查一次时间，避免频繁读取计时器拖慢速度。
func _time_up() -> bool:
	_nodes += 1
	if _nodes % TIME_CHECK_EVERY != 0:
		return false
	# 外部请求取消（例如玩家点了返回菜单）时，尽快收工。
	if _cancel_check.is_valid() and bool(_cancel_check.call()):
		_aborted = true
		return true
	return Time.get_ticks_msec() >= _deadline
