@tool
extends McpTestSuite

## 四色棋 AI 单元测试。

const Rules := preload("res://script/core/rules.gd")

var AI


func suite_name() -> String:
	return "ai"


func setup() -> void:
	# 强制从磁盘读取，避免编辑器 preload 缓存导致测试跑在旧版本上。
	AI = ResourceLoader.load("res://script/core/ai_engine.gd", "", ResourceLoader.CACHE_MODE_IGNORE)


func _is_legal(rules, action: Dictionary) -> bool:
	if action.is_empty():
		return false
	for a in rules.legal_actions(rules.current_player):
		if int(a["from"]) == int(action["from"]) \
				and int(a["to"]) == int(action["to"]) \
				and str(a["type"]) == str(action["type"]):
			return true
	return false


func test_initial_action_is_legal() -> void:
	var rules = Rules.new("pair")
	var ai = AI.new()
	var action: Dictionary = ai.choose_action(rules, 2, 300)
	assert_false(action.is_empty(), "应返回着法")
	assert_true(_is_legal(rules, action), "着法必须合法")


func test_prefers_forced_capture() -> void:
	var rules = Rules.new("pair")
	for i in range(rules.board.size()):
		rules.board[i] = ""
	rules.board[21] = "R"  # (0,3) 后方棋
	rules.board[22] = "R"  # (1,3) 炮架
	rules.board[24] = "B"  # (3,3) 目标
	rules.board[38] = "B"  # (3,5)
	rules.board[46] = "R"  # (4,6)
	rules.current_player = 0

	var ai = AI.new()
	var action: Dictionary = ai.choose_action(rules, 3, 500)
	assert_eq(str(action.get("type", "")), "attack", "应选择吃子")
	assert_eq(int(action.get("from", -1)), 21)
	assert_eq(int(action.get("to", -1)), 24)


func test_four_mode_action_is_legal() -> void:
	var rules = Rules.new("four")
	var ai = AI.new()
	var action: Dictionary = ai.choose_action(rules, 2, 300)
	assert_false(action.is_empty(), "四人模式应返回着法")
	assert_true(_is_legal(rules, action), "着法必须合法")


func test_does_not_mutate_state() -> void:
	var rules = Rules.new("pair")
	var before: Array = rules.board.duplicate()
	var ai = AI.new()
	ai.choose_action(rules, 2, 200)
	assert_eq(rules.board, before, "搜索不应修改原局面")
	assert_eq(rules.current_player, 0, "搜索不应修改当前玩家")


## 置换表键必须能区分「同一枚棋子放在不同空位」的两个局面。
## 旧实现直接 join 棋盘，空位不占字符，这两个局面会共用一个键。
func test_tt_key_distinguishes_positions() -> void:
	var a = Rules.new("pair")
	var b = Rules.new("pair")
	for i in range(a.board.size()):
		a.board[i] = ""
		b.board[i] = ""
	a.board[Rules.index_of(0, 3)] = "R"
	b.board[Rules.index_of(1, 3)] = "R"
	a.current_player = 0
	b.current_player = 0

	var ai = AI.new()
	assert_ne(ai._key(a), ai._key(b), "不同局面必须得到不同键")
	assert_eq(ai._key(a), ai._key(a), "同一局面必须得到相同键")


func test_respects_time_budget() -> void:
	var rules = Rules.new("pair")
	var ai = AI.new()
	var start := Time.get_ticks_msec()
	var action: Dictionary = ai.choose_action(rules, 8, 120)
	var elapsed := Time.get_ticks_msec() - start
	assert_false(action.is_empty(), "应返回着法")
	assert_true(elapsed < 2000, "应在时间预算附近返回，实际 %d ms" % elapsed)
