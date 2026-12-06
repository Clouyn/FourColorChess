class_name FourColorAI
extends RefCounted

## ============================================================
## 模块：四色棋 AI 2.0 —— 迭代加深 / Alpha-Beta / 随机选点
## ============================================================
##
## 每一步的流程：
##   1. 迭代加深搜索：先看 1 层，再逐层加深，时间到就停；
##   2. Alpha-Beta 剪枝 + 置换表，减少重复计算；
##   3. 到达叶节点后，再搜索一小段“吃子后续”（静态搜索），
##      避免只看到眼前一步、没看到下一步被反吃；
##   4. 评估子力、中心、阵型、机动性和攻击压力；
##   5. 大乱斗额外重视吃子数，接近 100 步时提高吃子权重；
##   6. 从根节点的前几名着法里按温度随机选择，低难度更随机，
##      高难度更偏向最优着法。关键战术（明显吃子）不会被随机掉。
##
## 想调 AI？只改下面【可调参数】这一段即可。
## ============================================================


const Rules = preload("res://script/core/rules.gd")


# ============================================================
# 可调参数（改这里就能改变 AI 的强弱和“性格”）
# ============================================================

# --- 1. 子力价值：棋子数量有多重要 ---
const PIECE_VALUE := 10.0
# 对手子力在评估里按比例扣除；双人是一对一，四人/大乱斗对手更多。
const ENEMY_RATIO_PAIR := 0.90
const ENEMY_RATIO_FOUR := 0.70

# --- 2. 位置价值：越靠中心越好 ---
const BOARD_CENTER := 3
const CENTER_WEIGHT := 0.22

# --- 3. 阵型价值：同色棋子抱团，方便形成炮架 ---
const FORMATION_PAIR := 0.5     # 横/竖相邻两子
const FORMATION_L := 1.5        # L 形三子
const FORMATION_BLOCK := 2.5    # 2×2 四方块

# --- 4. 机动性 / 攻击压力：有更多选择和更多吃子威胁更好 ---
const MOBILITY_WEIGHT := 0.055
const ATTACK_PRESSURE_WEIGHT := 0.65

# --- 5. 淘汰奖励：每淘汰一个对手额外加分 ---
const ELIMINATE_BONUS := 12.0

# --- 6. 大乱斗：吃子数权重，以及临近 100 步时的加速权重 ---
const BRAWL_CAPTURE_WEIGHT := 7.0
const BRAWL_URGENCY_WEIGHT := 1.5
const BRAWL_URGENCY_WINDOW := 18.0
const BRAWL_LIMIT := 100

# --- 7. 胜负分：看到终局时用的极大值 ---
const WIN_SCORE := 1.0e9
const LOSS_SCORE := -1.0e9
const DRAW_SCORE := 0.0

# --- 8. 着法排序：好棋先试，让剪枝更早生效 ---
const ORDER_ATTACK := 1000.0
const ORDER_JUMP := 100.0
const ORDER_MOVE := 10.0
const ORDER_CENTER_WEIGHT := 3.0
const ORDER_PREV_BEST := 10000.0
const ORDER_CAPTURE_VALUE := 40.0

# --- 9. 搜索参数 ---
const DEFAULT_DEPTH := 5
const DEFAULT_TIME_MS := 550
const TIME_CHECK_EVERY := 128
# 叶节点再搜索几层“必须吃子”的后续；0 表示关闭。
const QUIESCENCE_DEPTH := 2

# --- 10. 随机选择：低难度更随机，高难度更稳定 ---
# 只让“几乎同分”的着法参与随机；窗口过大等于主动下坏棋。
# 1 分约等于 1/10 枚棋子，低难度也只允许 1 分以内的差异。
const RANDOM_WINDOW_LOW := 1.0
const RANDOM_WINDOW_MID := 0.6
const RANDOM_WINDOW_HIGH := 0.3
# 温度越高，第二名越容易被选中。
const RANDOM_TEMP_LOW := 1.5
const RANDOM_TEMP_MID := 0.8
const RANDOM_TEMP_HIGH := 0.3
const RANDOM_MAX_CANDIDATES := 4
# 领先第二名超过这个分数时，直接选最优（不随机掉明显的好棋）。
const TACTICAL_MARGIN := 1.0

# 置换表里的三种“分数性质”，用于正确复用缓存。
const TT_EXACT := 0
const TT_LOWER := 1
const TT_UPPER := 2


var _root_player: int = -1
var _deadline: int = 0
var _aborted: bool = false
var _nodes: int = 0
var _tt: Dictionary = {}
var _cancel_check: Callable = Callable()
var _rng := RandomNumberGenerator.new()
## 最近一次搜索完整完成的深度，便于调试和性能观察。
var last_completed_depth: int = 0


## 根据难度等级（1~5）取出深度和时间配置。
static func settings_for_level(level: int) -> Dictionary:
	return Global.DIFFICULTY.get(clampi(level, 1, Global.DIFFICULTY.size()), Global.DIFFICULTY[2])


## 计算当前玩家（state.current_player）的最佳着法。
## - max_depth：最多往后想几层
## - time_ms：最多思考多少毫秒（到点会提前收工）
## 返回 {"from", "to", "type"}；没有合法着法时返回空字典。
func choose_action(state, max_depth: int = DEFAULT_DEPTH, time_ms: int = DEFAULT_TIME_MS,
		cancel_check: Callable = Callable()) -> Dictionary:
	var search = state.clone()
	_root_player = search.current_player
	_deadline = Time.get_ticks_msec() + maxi(30, time_ms)
	_aborted = false
	_nodes = 0
	_tt.clear()
	_cancel_check = cancel_check
	_rng.randomize()
	last_completed_depth = 0

	var best_action: Dictionary = {}
	var best_score := -INF
	var prev_best: Dictionary = {}
	var last_candidates: Array = []
	var completed_depth := 0

	# 迭代加深：每完成一层就保存结果；下一层超时就退回上一层。
	for depth in range(1, max_depth + 1):
		var result := _search_root(search, depth, prev_best)
		var candidates: Array = result.get("candidates", [])
		if not candidates.is_empty():
			last_candidates = candidates
		var action: Dictionary = result.get("action", {})
		if not action.is_empty():
			if bool(result.get("aborted", false)):
				if best_action.is_empty():
					best_action = action
			else:
				best_action = action
				prev_best = action
				best_score = float(result.get("score", 0.0))
				completed_depth = depth
				last_completed_depth = depth
		if bool(result.get("aborted", true)):
			break
		if best_score >= WIN_SCORE:
			break
		if Time.get_ticks_msec() >= _deadline:
			break

	if last_candidates.is_empty():
		return best_action
	return _pick_root_action(last_candidates, best_action, completed_depth)


# ---------------------------------------------------------------- 搜索

## 根节点：把所有第一步都试一遍，保存每个根着法的分数。
func _search_root(state, depth: int, prev_best: Dictionary) -> Dictionary:
	var actions := _ordered_actions(state, state.current_player, prev_best)
	if actions.is_empty():
		return {
			"aborted": false,
			"action": {},
			"score": _evaluate(state),
			"candidates": [],
		}

	var best_action: Dictionary = actions[0]
	var best_score := -INF
	var alpha := -INF
	var candidates: Array = []

	for action in actions:
		if _time_up():
			return {"aborted": true, "action": best_action, "score": best_score, "candidates": candidates}

		state.apply(action, false)
		state.end_turn()
		var score := _ab(state, depth - 1, alpha, INF)
		state.undo_last()

		if _aborted:
			return {"aborted": true, "action": best_action, "score": best_score, "candidates": candidates}

		# 只有“超过当前根 alpha”的着法分数才是可靠的精确值；
		# 被剪掉的着法返回的是上界，不能放进随机候选，否则会随机选到坏棋。
		if score > alpha:
			candidates.append({"action": action, "score": score})
			alpha = score
		if score > best_score:
			best_score = score
			best_action = action

	return {"aborted": false, "action": best_action, "score": best_score, "candidates": candidates}


## Alpha-Beta 搜索。根玩家取最大分，其他玩家都按对手取最小分（偏执搜索）。
func _ab(state, depth: int, alpha: float, beta: float) -> float:
	if _aborted:
		return 0.0
	if _time_up():
		_aborted = true
		return 0.0

	if depth <= 0:
		if QUIESCENCE_DEPTH > 0:
			return _quiesce(state, alpha, beta, QUIESCENCE_DEPTH)
		return _evaluate(state)

	var terminal = _terminal_score(state)
	if terminal != null:
		return float(terminal)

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

	var flag2 := TT_EXACT
	if value <= alpha_orig:
		flag2 = TT_UPPER
	elif value >= beta_orig:
		flag2 = TT_LOWER
	_tt[key] = {"depth": depth, "value": value, "flag": flag2}
	return value


## 静态搜索：只继续搜索吃子，避免“吃完被反吃”的地平线效应。
func _quiesce(state, alpha: float, beta: float, q_depth: int) -> float:
	if _time_up():
		return _evaluate(state, false)
	var terminal = _terminal_score(state)
	if terminal != null:
		return float(terminal)
	if q_depth <= 0:
		return _evaluate(state, false)

	var all_actions: Array = state.legal_actions(state.current_player)
	var attacks: Array = []
	for action in all_actions:
		if str(action.get("type", "")) == "attack":
			attacks.append(action)
	if attacks.is_empty():
		return _evaluate(state, false)
	attacks = _sort_actions_by_value(state, attacks)

	var maximizing: bool = state.current_player == _root_player
	# 允许“不动手”的静止分：不是每个吃子都必须接，避免把坏吃子算成最佳。
	var value: float = _evaluate(state, false)
	for action in attacks:
		if _time_up():
			return value
		state.apply(action, false)
		state.end_turn()
		var child := _quiesce(state, alpha, beta, q_depth - 1)
		state.undo_last()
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
	return value


# ---------------------------------------------------------------- 评估

## 给当前局面打分（站在根玩家角度，越高越好）。
## include_activity=false 时跳过机动性统计，供静态搜索的高频叶节点使用。
func _evaluate(state, include_activity: bool = true) -> float:
	var counts := {}
	var center := {}
	var form := {}
	var board: Array = state.board

	for y in range(7):
		for x in range(7):
			var v: String = board[y * 7 + x]
			if v == "" or v == "X":
				continue
			counts[v] = int(counts.get(v, 0)) + 1
			var d: int = maxi(absi(x - BOARD_CENTER), absi(y - BOARD_CENTER))
			center[v] = int(center.get(v, 0)) + (BOARD_CENTER - d)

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

	if state.is_eliminated(_root_player):
		return LOSS_SCORE

	var others_alive := 0
	for p in range(state.players.size()):
		if p != _root_player and not state.is_eliminated(p):
			others_alive += 1
	if others_alive == 0:
		return WIN_SCORE

	var enemy_ratio: float = ENEMY_RATIO_PAIR if state.mode == Rules.MODE_PAIR else ENEMY_RATIO_FOUR
	var root_colors: Array = state.players[_root_player]
	var score := 0.0
	for col in ["R", "G", "B", "Y"]:
		var material := float(counts.get(col, 0)) * PIECE_VALUE
		var positional := float(center.get(col, 0)) * CENTER_WEIGHT + float(form.get(col, 0.0))
		if col in root_colors:
			score += material + positional
		else:
			score -= (material + positional) * enemy_ratio

	# 机动性和攻击机会：只统计根玩家自己的行动，避免每个叶节点都为
	# 所有玩家生成一遍完整着法表——那样会明显减少搜索深度，反而变笨。
	if include_activity:
		var root_actions: Array = state.legal_actions(_root_player)
		var root_attacks := 0
		for action in root_actions:
			if str(action.get("type", "")) == "attack":
				root_attacks += 1
		score += float(root_actions.size()) * MOBILITY_WEIGHT
		score += float(root_attacks) * ATTACK_PRESSURE_WEIGHT

	# 已经淘汰的对手越多，局面越接近胜利；只加一次，不随循环重复。
	var eliminated_opponents: int = state.players.size() - 1 - others_alive
	score += float(eliminated_opponents) * ELIMINATE_BONUS

	# 大乱斗按累计吃子数决胜；越接近 100 步，越应该主动吃子。
	if state.mode == Rules.MODE_BRAWL:
		var captures: Array = state.captures_by_player
		if captures.size() > _root_player:
			var root_cap := float(captures[_root_player])
			var best_opponent := 0.0
			for p in range(captures.size()):
				if p != _root_player:
					best_opponent = maxf(best_opponent, float(captures[p]))
			var remaining := float(maxi(0, BRAWL_LIMIT - state.move_count))
			var urgency := 1.0 + clampf((BRAWL_URGENCY_WINDOW - remaining) / BRAWL_URGENCY_WINDOW, 0.0, 1.0) * BRAWL_URGENCY_WEIGHT
			score += (root_cap - best_opponent) * BRAWL_CAPTURE_WEIGHT * urgency

	return score


## 终局分数；没结束返回 null。
func _terminal_score(state):
	var result: Dictionary = state.check_result()
	if not bool(result.get("over", false)):
		return null
	var winner := int(result.get("winner", -1))
	if winner < 0:
		return DRAW_SCORE
	return WIN_SCORE if winner == _root_player else LOSS_SCORE


# ---------------------------------------------------------------- 根节点随机选择

## 从根着法里选一个：低难度窗口大、温度高；明显的最佳战术直接选。
func _pick_root_action(candidates: Array, fallback: Dictionary, max_depth: int) -> Dictionary:
	if candidates.is_empty():
		return fallback
	var sorted := candidates.duplicate()
	sorted.sort_custom(func(a, b): return float(a["score"]) > float(b["score"]))
	var top: Dictionary = sorted[0]
	var top_score := float(top["score"])
	var second_score := float(sorted[1]["score"]) if sorted.size() > 1 else -INF

	# 必胜/必败或明显的战术领先，不让随机性破坏它。
	if top_score >= WIN_SCORE * 0.5:
		return top["action"]
	if second_score > -INF and top_score - second_score > TACTICAL_MARGIN \
			and str(top["action"].get("type", "")) == "attack":
		return top["action"]

	var window := RANDOM_WINDOW_MID
	var temperature := RANDOM_TEMP_MID
	if max_depth <= 3:
		window = RANDOM_WINDOW_LOW
		temperature = RANDOM_TEMP_LOW
	elif max_depth >= 6:
		window = RANDOM_WINDOW_HIGH
		temperature = RANDOM_TEMP_HIGH

	var pool: Array = []
	for item in sorted:
		if pool.size() >= RANDOM_MAX_CANDIDATES:
			break
		if top_score - float(item["score"]) > window:
			break
		pool.append(item)
	if pool.size() <= 1:
		return top["action"]

	var weights: Array = []
	var total := 0.0
	for item in pool:
		var w := exp((float(item["score"]) - top_score) / temperature)
		weights.append(w)
		total += w
	if total <= 0.0:
		return pool[0]["action"]
	var roll := _rng.randf() * total
	var acc := 0.0
	for i in range(pool.size()):
		acc += float(weights[i])
		if roll <= acc:
			return pool[i]["action"]
	return pool[pool.size() - 1]["action"]


# ---------------------------------------------------------------- 工具

## 着法排序：吃子、中心、上一轮最佳着法优先。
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
			score += ORDER_ATTACK + ORDER_CAPTURE_VALUE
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


## 静态搜索里的吃子排序：优先吃价值更高的目标。
func _sort_actions_by_value(state, actions: Array) -> Array:
	var scored: Array = []
	for action in actions:
		var target := str(state.board[int(action["to"])])
		var value := PIECE_VALUE
		if target == "":
			value = 0.0
		scored.append({"action": action, "score": value})
	scored.sort_custom(func(a, b): return float(a["score"]) > float(b["score"]))
	var ordered: Array = []
	for item in scored:
		ordered.append(item["action"])
	return ordered


## 置换表 key：棋盘 + 当前玩家 + 模式 + 步数 + 吃子数。
## 空位必须占固定字符，否则不同局面可能混成同一个 key。
func _key(state) -> String:
	var board: Array = state.board
	var parts := PackedStringArray()
	parts.resize(board.size() + 6)
	for i in range(board.size()):
		var v: String = board[i]
		parts[i] = "." if v == "" else v
	parts[board.size()] = "|"
	parts[board.size() + 1] = str(state.current_player)
	parts[board.size() + 2] = "|"
	parts[board.size() + 3] = str(state.mode)
	parts[board.size() + 4] = "|"
	parts[board.size() + 5] = "%d|%s" % [state.move_count, str(state.captures_by_player)]
	return "".join(parts)


## 每搜索若干节点检查一次时间，避免频繁读取计时器拖慢速度。
func _time_up() -> bool:
	_nodes += 1
	if _nodes % TIME_CHECK_EVERY != 0:
		return false
	if _cancel_check.is_valid() and bool(_cancel_check.call()):
		_aborted = true
		return true
	return Time.get_ticks_msec() >= _deadline
