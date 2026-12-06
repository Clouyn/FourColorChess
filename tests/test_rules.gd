@tool
extends McpTestSuite

## 四色棋规则引擎单元测试。放置于 res://tests/，由 Godot MCP 的 test_run 执行。

const Rules := preload("res://script/core/rules.gd")

var r


func suite_name() -> String:
	return "rules"


func setup() -> void:
	r = Rules.new("pair")


# ---------------------------------------------------------------- 测试辅助

func _count(color: String) -> int:
	var total := 0
	for value in r.board:
		if value == color:
			total += 1
	return total


func _has(actions: Array, from_index: int, to_index: int, type: String) -> bool:
	for action in actions:
		if int(action["from"]) == from_index and int(action["to"]) == to_index and str(action["type"]) == type:
			return true
	return false


func _clear() -> void:
	for i in range(r.board.size()):
		r.board[i] = ""


func _place(x: int, y: int, value: String) -> void:
	r.board[y * 7 + x] = value


# ---------------------------------------------------------------- 开局布局

func test_normalize_mode() -> void:
	assert_eq(Rules.normalize_mode("pair"), "pair")
	assert_eq(Rules.normalize_mode("four"), "four")
	assert_eq(Rules.normalize_mode("BRAWL"), "brawl")
	assert_eq(Rules.normalize_mode(""), "pair")
	assert_eq(Rules.normalize_mode("unknown"), "pair")


func test_initial_board_layout() -> void:
	assert_eq(r.board.size(), 49)
	assert_eq(_count("R"), 5, "红棋数量")
	assert_eq(_count("G"), 5, "绿棋数量")
	assert_eq(_count("B"), 5, "蓝棋数量")
	assert_eq(_count("Y"), 5, "黄棋数量")
	assert_eq(_count("X"), 4, "四角禁区数量")
	# 四角为禁区
	assert_eq(r.board[0], "X")
	assert_eq(r.board[6], "X")
	assert_eq(r.board[42], "X")
	assert_eq(r.board[48], "X")
	# 上红 下蓝 左黄 右绿
	assert_eq(r.board[Rules.index_of(1, 0)], "R")
	assert_eq(r.board[Rules.index_of(5, 0)], "R")
	assert_eq(r.board[Rules.index_of(1, 6)], "B")
	assert_eq(r.board[Rules.index_of(0, 1)], "Y")
	assert_eq(r.board[Rules.index_of(6, 1)], "G")
	# 初始局面与玩家配置
	assert_eq(r.current_player, 0)
	assert_eq(r.players.size(), 2)
	assert_eq(r.players[0], ["R", "G"])
	assert_eq(r.players[1], ["B", "Y"])
	assert_false(r.check_result()["over"], "开局不应结束")


# ---------------------------------------------------------------- 走

func test_move_one_step_to_empty() -> void:
	_clear()
	_place(3, 3, "R")  # 24
	var actions: Array = r.legal_actions(0)
	assert_true(_has(actions, 24, 17, "move"), "向上走 (3,3)->(3,2)")
	assert_true(_has(actions, 24, 31, "move"), "向下走")
	assert_true(_has(actions, 24, 23, "move"), "向左走")
	assert_true(_has(actions, 24, 25, "move"), "向右走")

	var res: Dictionary = r.apply({"from": 24, "to": 17, "type": "move"})
	assert_true(res["ok"])
	assert_eq(r.board[17], "R")
	assert_eq(r.board[24], "")


func test_move_blocked_by_occupied() -> void:
	_clear()
	_place(3, 3, "R")
	_place(3, 2, "B")
	var actions: Array = r.legal_actions(0)
	assert_false(_has(actions, 24, 17, "move"), "被占位置不可走")


func test_corner_is_forbidden() -> void:
	r = Rules.new("pair")
	# (1,0) 是红，(0,0) 是禁区
	var actions: Array = r.legal_actions(0)
	assert_false(_has(actions, Rules.index_of(1, 0), 0, "move"), "不可走入禁区")


# ---------------------------------------------------------------- 跳

func test_jump_over_one_piece() -> void:
	# 红 . 蓝 .  -> 红跳 -> . . 蓝 红
	_clear()
	_place(0, 3, "R")  # 21
	_place(2, 3, "B")  # 23
	var actions: Array = r.legal_actions(0)
	assert_true(_has(actions, 21, 24, "jump"), "跳过蓝棋落在其后空位")

	var res: Dictionary = r.apply({"from": 21, "to": 24, "type": "jump"})
	assert_true(res["ok"])
	assert_eq(r.board[24], "R")
	assert_eq(r.board[21], "")
	assert_eq(r.board[23], "B", "被跳的棋子保持不动")


func test_jump_over_friend_allowed() -> void:
	_clear()
	_place(0, 3, "R")
	_place(2, 3, "R")
	var actions: Array = r.legal_actions(0)
	assert_true(_has(actions, 21, 24, "jump"), "可跳过己方棋子")


func test_jump_requires_empty_landing() -> void:
	_clear()
	_place(0, 3, "R")  # 21
	_place(1, 3, "B")  # 22 第一个棋子
	_place(2, 3, "B")  # 23 落点被占
	var actions: Array = r.legal_actions(0)
	assert_false(_has(actions, 21, 23, "jump"), "落点被占时不可跳")


# ---------------------------------------------------------------- 攻

func test_attack_basic() -> void:
	# 红 红 . 蓝 -> 红攻 -> . 红 . 红
	_clear()
	_place(0, 3, "R")  # 21 后方棋
	_place(1, 3, "R")  # 22 炮架
	_place(3, 3, "B")  # 24 敌方
	var actions: Array = r.legal_actions(0)
	assert_true(_has(actions, 21, 24, "attack"), "己-己-敌 可攻")
	assert_false(_has(actions, 22, 24, "attack"), "炮架自身前方无同色，不能攻")

	var res: Dictionary = r.apply({"from": 21, "to": 24, "type": "attack"})
	assert_true(res["ok"])
	assert_eq(r.board[24], "R", "后方棋前移到目标处")
	assert_eq(r.board[21], "", "后方棋原位置清空")
	assert_eq(r.board[22], "R", "炮架保留")
	assert_eq(res["captured"], "B")


func test_attack_requires_same_color_mount() -> void:
	# 双人模式下 R 与 G 同属一方，但炮架必须同色：R G . B 不能由 R 发起攻击
	_clear()
	_place(0, 3, "R")
	_place(1, 3, "G")
	_place(3, 3, "B")
	var actions: Array = r.legal_actions(0)
	assert_false(_has(actions, 21, 24, "attack"), "异色（即使是友方）不能作炮架")


func test_attack_cannot_target_teammate() -> void:
	# R R . G，G 与 R 同属 player0，不是敌方
	_clear()
	_place(0, 3, "R")
	_place(1, 3, "R")
	_place(3, 3, "G")
	var actions: Array = r.legal_actions(0)
	assert_false(_has(actions, 21, 24, "attack"), "不能攻击同队颜色")


func test_attack_blocked_by_own_piece() -> void:
	# R R R . B -> 炮架后第一个棋子是己方 R，阻挡攻击更远的 B
	_clear()
	_place(0, 3, "R")  # 21
	_place(1, 3, "R")  # 22
	_place(2, 3, "R")  # 23
	_place(4, 3, "B")  # 25
	var actions: Array = r.legal_actions(0)
	assert_false(_has(actions, 21, 25, "attack"), "己方棋子阻挡攻击")


func test_attack_any_distance() -> void:
	# 敌方只需在同一直线上，可跨多个空格
	_clear()
	_place(0, 3, "R")  # 21
	_place(1, 3, "R")  # 22
	_place(5, 3, "B")  # 26
	var actions: Array = r.legal_actions(0)
	assert_true(_has(actions, 21, 26, "attack"), "攻击可跨多个空格")


# ---------------------------------------------------------------- 胜负

func test_pair_elimination() -> void:
	_clear()
	# player0 = RG 两色都 <3 -> 淘汰
	_place(3, 3, "R")
	_place(4, 4, "G")
	# player1 = BY 有至少一种颜色 >=3 -> 存活
	_place(0, 3, "B")
	_place(1, 3, "B")
	_place(2, 3, "B")
	_place(3, 5, "Y")
	var res: Dictionary = r.check_result()
	assert_true(res["over"])
	assert_eq(res["winner"], 1, "蓝黄方获胜")


func test_pair_not_eliminated_if_one_color_alive() -> void:
	_clear()
	_place(3, 3, "R")
	_place(4, 4, "R")
	_place(5, 3, "R")  # R=3 -> player0 存活
	_place(0, 3, "B")
	_place(1, 3, "B")
	_place(2, 3, "B")  # B=3 -> player1 存活
	var res: Dictionary = r.check_result()
	assert_false(res["over"], "只要有一种颜色 >=3 就不被淘汰")


func test_four_player_elimination() -> void:
	r = Rules.new("four")
	_clear()
	_place(3, 3, "R")
	_place(3, 4, "R")  # R 存活
	_place(5, 5, "G")  # G 淘汰
	_place(1, 1, "B")  # B 淘汰
	_place(2, 2, "Y")  # Y 淘汰
	var res: Dictionary = r.check_result()
	assert_true(res["over"])
	assert_eq(res["winner"], 0, "红方获胜")
	assert_eq(r.players.size(), 4)


# ---------------------------------------------------------------- 大乱斗

func test_brawl_setup() -> void:
	r = Rules.new("brawl")
	assert_eq(r.mode, "brawl")
	assert_eq(r.players.size(), 4)
	assert_eq(r.captures_by_player.size(), 4)
	for captures in r.captures_by_player:
		assert_eq(int(captures), 0, "大乱斗开局吃子数应为 0")
	assert_eq(r.active_players().size(), 4, "大乱斗开局四方都存活")
	assert_false(bool(r.check_result()["over"]), "大乱斗开局不应结束")


func test_brawl_turn_rotation() -> void:
	r = Rules.new("brawl")
	assert_eq(r.current_player, 0)
	r.end_turn()
	assert_eq(r.current_player, 1)
	r.end_turn()
	assert_eq(r.current_player, 2)
	r.end_turn()
	assert_eq(r.current_player, 3)
	r.end_turn()
	assert_eq(r.current_player, 0)


func test_brawl_attack_counts_capture() -> void:
	r = Rules.new("brawl")
	_clear()
	_place(0, 3, "R")
	_place(1, 3, "R")
	_place(3, 3, "B")
	r.current_player = 0
	var res: Dictionary = r.apply({"from": 21, "to": 24, "type": "attack"})
	assert_true(bool(res.get("ok", false)), "大乱斗吃子应合法")
	assert_eq(int(r.captures_by_player[0]), 1, "红方吃子数应累加")
	assert_eq(int(r.captures_by_player[1]), 0, "其他玩家吃子数不变")


func test_brawl_capture_limit_winner() -> void:
	r = Rules.new("brawl")
	r.captures_by_player = [0, 2, 1, 0]
	r.move_count = Rules.BRAWL_LIMIT
	var res: Dictionary = r.check_result()
	assert_true(bool(res["over"]), "满 100 步应结束")
	assert_eq(int(res["winner"]), 1, "吃子最多的绿方获胜")
	assert_eq(str(res["reason"]), "capture_limit")
	assert_false(bool(res["draw"]))


func test_brawl_capture_limit_tie() -> void:
	r = Rules.new("brawl")
	r.captures_by_player = [1, 1, 1, 1]
	r.move_count = Rules.BRAWL_LIMIT
	var res: Dictionary = r.check_result()
	assert_true(bool(res["over"]), "满 100 步应结束")
	assert_eq(int(res["winner"]), -1, "吃子数并列应平局")
	assert_eq(str(res["reason"]), "capture_limit")
	assert_true(bool(res["draw"]))


func test_repetition_counts_material_winner() -> void:
	r = Rules.new("pair")
	_clear()
	_place(3, 3, "R")
	_place(3, 4, "R")
	_place(5, 5, "R")
	_place(0, 3, "B")
	_place(1, 3, "B")
	r.force_draw()
	var res: Dictionary = r.check_result()
	assert_true(bool(res["over"]), "重复局面应结束")
	assert_eq(int(res["winner"]), 0, "场上棋子更多的红绿方获胜")
	assert_eq(str(res["reason"]), "repetition")
	assert_eq(res["board_counts"], [3, 2])


func test_repetition_equal_material_draw() -> void:
	r = Rules.new("pair")
	_clear()
	_place(3, 3, "R")
	_place(3, 4, "R")
	_place(5, 5, "R")
	_place(0, 3, "B")
	_place(1, 3, "B")
	_place(2, 3, "B")
	r.force_draw()
	var res: Dictionary = r.check_result()
	assert_true(bool(res["over"]), "重复局面应结束")
	assert_eq(int(res["winner"]), -1, "棋子数相同应平局")
	assert_true(bool(res["draw"]))


# ---------------------------------------------------------------- 回合

func test_turn_rotation_pair() -> void:
	r = Rules.new("pair")
	assert_eq(r.current_player, 0)
	r.end_turn()
	assert_eq(r.current_player, 1)
	r.end_turn()
	assert_eq(r.current_player, 0)


func test_turn_rotation_four() -> void:
	r = Rules.new("four")
	assert_eq(r.current_player, 0)
	r.end_turn()
	assert_eq(r.current_player, 1)
	r.end_turn()
	assert_eq(r.current_player, 2)
	r.end_turn()
	assert_eq(r.current_player, 3)
	r.end_turn()
	assert_eq(r.current_player, 0)


func test_eliminated_player_skipped() -> void:
	r = Rules.new("four")
	_clear()
	# R=2 存活；G=1 淘汰；B=2 存活；Y=2 存活
	_place(3, 3, "R")
	_place(3, 4, "R")
	_place(5, 5, "G")
	_place(0, 0, "B")
	_place(0, 1, "B")
	_place(6, 6, "Y")
	_place(6, 5, "Y")
	r.current_player = 0
	r.end_turn()
	assert_eq(r.current_player, 2, "跳过已淘汰的绿方，轮到蓝方")


# ---------------------------------------------------------------- 合法性 / 撤销 / 计数

func test_actions_only_for_own_colors() -> void:
	_clear()
	_place(3, 3, "R")
	_place(1, 1, "B")
	var actions: Array = r.legal_actions(0)
	assert_gt(actions.size(), 0, "红方应有可行动作")
	for action in actions:
		assert_eq(r.board[int(action["from"])], "R", "只应生成本方棋子的动作")


func test_apply_rejects_illegal_action() -> void:
	_clear()
	_place(3, 3, "R")
	var res: Dictionary = r.apply({"from": 24, "to": 10, "type": "jump"})
	assert_false(res["ok"])
	assert_eq(r.board[24], "R", "非法行动不改变局面")


func test_undo_restores_board() -> void:
	_clear()
	_place(3, 3, "R")
	_place(3, 2, "G")
	var before: Array = r.board.duplicate()
	var res: Dictionary = r.apply({"from": 24, "to": 23, "type": "move"})
	assert_true(res["ok"])
	r.undo_last()
	assert_eq(r.board, before, "撤销后恢复原局面")


func test_capture_resets_idle_counter() -> void:
	_clear()
	_place(0, 3, "R")  # 21
	_place(1, 3, "R")  # 22
	_place(3, 3, "B")  # 24
	r.turns_without_capture = 7
	r.apply({"from": 21, "to": 24, "type": "attack"})
	assert_eq(r.turns_without_capture, 0, "吃子后清零")
	r.apply({"from": 24, "to": 25, "type": "move"})
	assert_eq(r.turns_without_capture, 1, "非吃子行动累加")


func test_forced_repetition_draw() -> void:
	r = Rules.new("pair")
	assert_false(bool(r.check_result()["over"]), "开局不应结束")
	r.force_draw()
	var res: Dictionary = r.check_result()
	assert_true(bool(res["over"]), "强制平局应结束对局")
	assert_eq(int(res["winner"]), -1, "平局没有胜者")
	assert_eq(str(res["reason"]), "repetition", "原因应为重复局面")
	assert_true(bool(res["draw"]), "应标记为平局")
