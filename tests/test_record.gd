@tool
extends McpTestSuite

## 四色棋棋谱序列化/解析/重放测试。

var Rules
var Record


func suite_name() -> String:
	return "record"


func setup() -> void:
	# 强制从磁盘读取，避免编辑器 preload 缓存跑旧版本。
	Rules = ResourceLoader.load("res://script/core/rules.gd", "", ResourceLoader.CACHE_MODE_IGNORE)
	Record = ResourceLoader.load("res://script/core/record.gd", "", ResourceLoader.CACHE_MODE_IGNORE)


func _apply(rules, from_index: int, to_index: int, type: String, player: int) -> void:
	var action: Dictionary = rules.find_action(from_index, to_index, type, player)
	assert_false(action.is_empty(), "测试着法应合法")
	rules.apply(action, true)
	rules.end_turn()


func test_round_trip_pair() -> void:
	var rules = Rules.new("pair")
	_apply(rules, 1, 8, "move", 0)    # 红 (2,1)->(2,2)
	_apply(rules, 43, 36, "move", 1)  # 蓝 (2,7)->(2,6)

	var text: String = Record.serialize(rules, {"ai_level": 2, "date": "2026-01-01 00:00:00"})
	assert_contains(text, "mode: pair")
	assert_contains(text, "1. 21RM22")
	assert_contains(text, "2. 27BM26")

	var parsed: Dictionary = Record.parse(text)
	assert_true(parsed["ok"], str(parsed.get("error", "")))
	assert_eq(parsed["mode"], "pair")
	assert_eq(parsed["moves"].size(), 2)
	assert_eq(Record.move_token(parsed["moves"][0]), "21RM22")
	assert_eq(Record.move_token(parsed["moves"][1]), "27BM26")

	var replayed = Rules.new("pair")
	for move in parsed["moves"]:
		var result: Dictionary = Record.apply_move(replayed, move)
		assert_true(result["ok"], str(result.get("error", "")))
	assert_eq(replayed.board, rules.board)
	assert_eq(replayed.current_player, rules.current_player)


func test_round_trip_four() -> void:
	var rules = Rules.new("four")
	_apply(rules, 1, 8, "move", 0)    # 红 (2,1)->(2,2)
	_apply(rules, 13, 12, "move", 1)  # 绿 (7,2)->(6,2)

	var parsed: Dictionary = Record.parse(Record.serialize(rules))
	assert_true(parsed["ok"], str(parsed.get("error", "")))
	assert_eq(parsed["mode"], "four")
	assert_eq(Record.move_token(parsed["moves"][0]), "21RM22")
	assert_eq(Record.move_token(parsed["moves"][1]), "72GM62")

	var replayed = Rules.new("four")
	for move in parsed["moves"]:
		var result: Dictionary = Record.apply_move(replayed, move)
		assert_true(result["ok"], str(result.get("error", "")))
	assert_eq(replayed.board, rules.board)
	assert_eq(replayed.current_player, rules.current_player)


func test_round_trip_brawl() -> void:
	var rules = Rules.new("brawl")
	_apply(rules, 1, 8, "move", 0)    # 红 (2,1)->(2,2)
	_apply(rules, 13, 12, "move", 1)  # 绿 (7,2)->(6,2)

	var parsed: Dictionary = Record.parse(Record.serialize(rules))
	assert_true(parsed["ok"], str(parsed.get("error", "")))
	assert_eq(parsed["mode"], "brawl")
	assert_eq(parsed["moves"].size(), 2)

	var replayed = Rules.new("brawl")
	for move in parsed["moves"]:
		var result: Dictionary = Record.apply_move(replayed, move)
		assert_true(result["ok"], str(result.get("error", "")))
	assert_eq(replayed.board, rules.board)
	assert_eq(replayed.current_player, rules.current_player)
	assert_eq(replayed.captures_by_player, rules.captures_by_player)


func test_parse_compact_and_comments() -> void:
	# 只有一行、带序号和行尾注释，也应能解析；缺省模式按双人处理。
	var parsed: Dictionary = Record.parse("1. 21RM22  # 红 (2,1)→(2,2) 走\n")
	assert_true(parsed["ok"], str(parsed.get("error", "")))
	assert_eq(parsed["mode"], "pair")
	assert_eq(parsed["moves"].size(), 1)
	assert_eq(Record.move_token(parsed["moves"][0]), "21RM22")


func test_action_codes() -> void:
	var parsed: Dictionary = Record.parse("mode: pair\n1. 21RA24\n2. 21GJ23\n")
	assert_true(parsed["ok"], str(parsed.get("error", "")))
	assert_eq(parsed["moves"][0]["type"], "attack")
	assert_eq(parsed["moves"][1]["type"], "jump")


func test_coordinate_1_based() -> void:
	assert_eq(Record.token_to_index(2, 1), 1)
	assert_eq(Record.token_to_index(7, 7), 48)
	assert_eq(Record.coord_text(1), "21")
	assert_eq(Record.coord_text(48), "77")


func test_reject_illegal() -> void:
	# 21RM23 = 红从 (2,1) 直接到 (2,3)，走法非法。
	var parsed: Dictionary = Record.parse("mode: pair\n1. 21RM23\n")
	assert_true(parsed["ok"], "语法应能解析")
	var result: Dictionary = Record.validate("pair", parsed["moves"])
	assert_false(result["ok"], "非法着法应校验失败")
	assert_contains(str(result["error"]), "第 1 手")


func test_result_labels() -> void:
	assert_eq(Record.result_text("RG"), "红绿方胜")
	assert_eq(Record.result_text("BY"), "蓝黄方胜")
	assert_eq(Record.result_text("draw"), "平局")
	assert_eq(Record.result_text("ongoing"), "未结束")

	var rules = Rules.new("pair")
	assert_eq(Record.result_label(rules), "ongoing")

	# 红绿方 R=3 存活，蓝黄方 B=1、Y=0 被淘汰 -> 红绿方胜
	for i in range(rules.board.size()):
		rules.board[i] = ""
	rules.board[1] = "R"
	rules.board[2] = "R"
	rules.board[3] = "R"
	rules.board[4] = "B"
	assert_eq(Record.result_label(rules), "RG")

	var brawl = Rules.new("brawl")
	brawl.captures_by_player = [0, 2, 1, 0]
	brawl.move_count = Rules.BRAWL_LIMIT
	assert_eq(Record.result_label(brawl), "G")
	brawl.captures_by_player = [1, 1, 1, 1]
	assert_eq(Record.result_label(brawl), "draw")


func test_version_and_header() -> void:
	var rules = Rules.new("pair")
	var text: String = Record.serialize(rules)
	assert_contains(text, "version: 2")
	assert_false("坐标 1~7" in text, "新版棋谱不再写入坐标说明")
	assert_false("每手格式" in text, "新版棋谱不再写入每手格式说明")

	# 旧的 version 1 棋谱仍可导入。
	var old: Dictionary = Record.parse("version: 1\nmode: pair\n1. 21RM22\n")
	assert_true(old["ok"], str(old.get("error", "")))
	assert_eq(old["moves"].size(), 1)
