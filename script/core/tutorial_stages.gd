extends RefCounted

## 新手教程的四个特殊局面：走、跳、攻、小残局。
## 每个阶段只让“引导棋子”出现目标类型的动作，方便文字提示和判定。
## 局面仍用规则引擎生成，因此高亮、吃子、胜负判定与正常对局完全一致。

const Rules = preload("res://script/core/rules.gd")

const STAGE_COUNT := 4
const ACTION_NAMES := {"move": "走", "jump": "跳", "attack": "攻"}


static func action_name(action_type: String) -> String:
	return str(ACTION_NAMES.get(action_type, action_type))


static func build(index: int) -> Dictionary:
	match index:
		0:
			return _move_stage()
		1:
			return _jump_stage()
		2:
			return _attack_stage()
		3:
			return _endgame_stage()
	return _move_stage()


## 清空标准开局，放上教程需要的棋子；四角保持禁区。
static func _make_state(cells: Dictionary):
	var state = Rules.new("pair")
	for i in range(state.board.size()):
		state.board[i] = Rules.EMPTY
	for corner in [0, Rules.SIZE - 1, Rules.SIZE * (Rules.SIZE - 1),
			Rules.SIZE * Rules.SIZE - 1]:
		state.board[corner] = Rules.BLOCK
	for index in cells:
		state.board[int(index)] = str(cells[index])
	state.current_player = 0
	state.move_count = 0
	state.turns_without_capture = 0
	return state


## 第 1 步：走。中央红子只教“走到相邻空格”，双方各放三枚同色棋子避免被判定出局。
static func _move_stage() -> Dictionary:
	var focus := Rules.index_of(3, 3)
	var cells := {
		focus: "R",
		Rules.index_of(1, 5): "R",
		Rules.index_of(0, 5): "R",
		Rules.index_of(1, 1): "B",
		Rules.index_of(5, 1): "B",
		Rules.index_of(6, 1): "B",
	}
	return {
		"state": _make_state(cells),
		"focus": focus,
		"expected": "move",
		"name": "走",
		"practice": 3,
		"hint": "第 1 步 · 走\n点红子，再点相邻的高亮空格。\n走：上下左右移动一格。\n练习走 3 次。",
	}


## 第 2 步：跳。红子四个方向被蓝子围住，只能跳过蓝子落到后方空位。
static func _jump_stage() -> Dictionary:
	var focus := Rules.index_of(1, 1)
	var cells := {
		focus: "R",
		Rules.index_of(5, 5): "R",
		Rules.index_of(4, 4): "R",
		Rules.index_of(1, 0): "B",
		Rules.index_of(0, 1): "B",
		Rules.index_of(2, 1): "B",
		Rules.index_of(1, 2): "B",
	}
	return {
		"state": _make_state(cells),
		"focus": focus,
		"expected": "jump",
		"name": "跳",
		"practice": 2,
		"hint": "第 2 步 · 跳\n点被蓝子围住的红子，再点高亮格。\n跳：跳过第一枚棋子，落到后方空位。\n练习跳 2 次。",
	}


## 第 3 步：攻。后红子以前红子为炮架，只能吃掉直线上的蓝子。
static func _attack_stage() -> Dictionary:
	var focus := Rules.index_of(1, 1)
	var cells := {
		focus: "R",
		Rules.index_of(2, 1): "R",
		Rules.index_of(5, 5): "R",
		Rules.index_of(3, 1): "B",
		Rules.index_of(0, 1): "B",
		Rules.index_of(1, 0): "B",
		Rules.index_of(1, 2): "B",
		Rules.index_of(1, 3): "B",
	}
	return {
		"state": _make_state(cells),
		"focus": focus,
		"expected": "attack",
		"name": "攻",
		"practice": 2,
		"hint": "第 3 步 · 攻\n点后方的红子，再点高亮格吃蓝子。\n攻：两枚同色棋子相邻时，后子以前子为炮架吃子。\n练习攻 2 次。",
	}


## 第 4 步：小残局。蓝黄方只剩 3 蓝 1 黄，吃掉一枚蓝子后每色都不足 3 枚，整方出局。
static func _endgame_stage() -> Dictionary:
	var focus := Rules.index_of(1, 0)
	var cells := {
		focus: "R",
		Rules.index_of(2, 0): "R",
		Rules.index_of(5, 5): "R",
		Rules.index_of(3, 0): "B",
		Rules.index_of(3, 1): "B",
		Rules.index_of(1, 1): "B",
		Rules.index_of(1, 2): "Y",
	}
	return {
		"state": _make_state(cells),
		"focus": focus,
		"expected": "attack",
		"name": "小残局",
		"practice": 1,
		"hint": "第 4 步 · 小残局\n点后方的红子，再点高亮格吃蓝子。\n蓝黄方只剩 3 蓝 1 黄，吃掉一枚蓝子后每色都不足 3 枚，整方出局。\n吃掉这枚蓝子就获胜。",
	}
