class_name FourColorRecord
extends RefCounted

## 模块：四色棋棋谱序列化 / 解析 / 重放。
##
## 文件格式（.4cc，UTF-8 纯文本；旧 .txt 同内容可导入）：
##   # 四色棋棋谱
##   version: 2
##   mode: pair
##   ...
##   1. 21RM22  # 红 (2,1)→(2,2) 走
##
## token 固定 6 个字符：<原位置 xy><颜色><行动><新位置 xy>
##   坐标 1~7；R红 G绿 B蓝 Y黄；M走 J跳 A攻
##   例：21RM22 = 红从 (2,1) 走到 (2,2)
##
## 引擎内部坐标是 0~6，这里统一在边界处转换。

const Rules = preload("res://script/core/rules.gd")

const VERSION := 2
const ACTION_CODE := {"move": "M", "jump": "J", "attack": "A"}
const CODE_ACTION := {"M": "move", "J": "jump", "A": "attack"}
const COLOR_NAME := {"R": "红", "G": "绿", "B": "蓝", "Y": "黄"}
const ACTION_NAME := {"move": "走", "jump": "跳", "attack": "攻"}
const META_KEYS := ["version", "mode", "ai_level", "date", "result", "moves", "title", "desc"]


# ---------------------------------------------------------------- 坐标 / 文本

## 引擎索引 -> 1~7 的两位坐标文本（列在前，行在后）。
static func coord_text(index: int) -> String:
	var c := Rules.coords(index)
	return "%d%d" % [c.x + 1, c.y + 1]


## 1~7 坐标 -> 引擎索引。
static func token_to_index(x: int, y: int) -> int:
	return (y - 1) * Rules.SIZE + (x - 1)


## 把解析出的 move 还原成紧凑 token（用于测试/错误提示）。
static func move_token(move: Dictionary) -> String:
	var color := str(move.get("color", ""))
	var type := str(move.get("type", "move"))
	var code := str(ACTION_CODE.get(type, "M"))
	return coord_text(int(move.get("from", 0))) + color + code + coord_text(int(move.get("to", 0)))


## 一手棋的人类可读描述，用于复盘 UI，例如：21RM22　红 (2,1)→(2,2) 走
static func describe_move(move: Dictionary) -> String:
	var color := str(move.get("color", ""))
	var type := str(move.get("type", "move"))
	var from_c := Rules.coords(int(move.get("from", 0)))
	var to_c := Rules.coords(int(move.get("to", 0)))
	return "%s　%s (%d,%d)→(%d,%d) %s" % [
		move_token(move),
		str(COLOR_NAME.get(color, color)),
		from_c.x + 1, from_c.y + 1,
		to_c.x + 1, to_c.y + 1,
		str(ACTION_NAME.get(type, type)),
	]


## 棋谱列表用的短标签，例如：21RM22 红走
static func short_text(move: Dictionary) -> String:
	var color := str(COLOR_NAME.get(str(move.get("color", "")), ""))
	var action := str(ACTION_NAME.get(str(move.get("type", "")), ""))
	return "%s %s%s" % [move_token(move), color, action]


static func mode_text(mode: String) -> String:
	if mode == "four":
		return "四人模式"
	if mode == "brawl":
		return "大乱斗模式"
	return "双人模式"


static func result_text(label: String) -> String:
	match label:
		"RG": return "红绿方胜"
		"BY": return "蓝黄方胜"
		"R": return "红方胜"
		"G": return "绿方胜"
		"B": return "蓝方胜"
		"Y": return "黄方胜"
		"draw": return "平局"
		"ongoing": return "未结束"
	return label


## 从规则状态推导棋谱结果标签。
static func result_label(rules) -> String:
	var result = rules.check_result()
	if not bool(result.get("over", false)):
		return "ongoing"
	var winner := int(result.get("winner", -1))
	if winner < 0:
		return "draw"
	if rules.mode == "four" or rules.mode == "brawl":
		return str(rules.players[winner][0])
	return "RG" if winner == 0 else "BY"


# ---------------------------------------------------------------- 序列化

static func serialize(rules, meta := {}) -> String:
	var history: Array = rules.get_history()
	var mode := str(rules.mode)
	var ai_level := int(meta.get("ai_level", 0))
	var date := str(meta.get("date", Time.get_datetime_string_from_system(false, true)))
	var result := str(meta.get("result", result_label(rules)))
	# 标题/说明用于残局列表；写成单行，避免破坏 key: value 结构。
	var title := str(meta.get("title", "")).replace("\n", " ").strip_edges()
	var desc := str(meta.get("desc", "")).replace("\n", " ").strip_edges()

	var lines: Array = []
	lines.append("# 四色棋棋谱 / Four Color Chess Record")
	lines.append("version: %d" % VERSION)
	lines.append("mode: %s" % mode)
	if not title.is_empty():
		lines.append("title: %s" % title)
	if not desc.is_empty():
		lines.append("desc: %s" % desc)
	lines.append("ai_level: %d" % ai_level)
	lines.append("date: %s" % date)
	lines.append("result: %s" % result)
	lines.append("moves: %d" % history.size())
	lines.append("")
	lines.append("## Moves")
	lines.append("")
	for i in range(history.size()):
		var entry: Dictionary = history[i]
		lines.append(format_move(i, entry))
	return "\n".join(PackedStringArray(lines)) + "\n"


static func format_move(index: int, entry: Dictionary) -> String:
	var color := str(entry.get("moving", ""))
	var type := str(entry.get("type", "move"))
	var from_index := int(entry.get("from", 0))
	var to_index := int(entry.get("to", 0))
	var code := str(ACTION_CODE.get(type, "M"))
	var token := coord_text(from_index) + color + code + coord_text(to_index)

	var from_c := Rules.coords(from_index)
	var to_c := Rules.coords(to_index)
	var comment := "%s (%d,%d)→(%d,%d) %s" % [
		str(COLOR_NAME.get(color, color)),
		from_c.x + 1, from_c.y + 1,
		to_c.x + 1, to_c.y + 1,
		str(ACTION_NAME.get(type, type)),
	]
	return "%d. %s  # %s" % [index + 1, token, comment]


# ---------------------------------------------------------------- 解析

## 解析棋谱文本。返回 { ok, error, mode, meta, moves }。
## moves 每项：{ from, to, color, type, line }（坐标已转成引擎 0~6 索引）。
static func parse(text: String) -> Dictionary:
	var mode := "pair"
	var meta: Dictionary = {}
	var moves: Array = []
	var moves_started := false
	var lines := text.split("\n")

	for i in range(lines.size()):
		var line := str(lines[i]).strip_edges()
		if line.is_empty():
			continue
		if line.begins_with("#"):
			continue

		# 去掉行尾注释（例如 “21RM22  # 红 …”）
		var hash_pos := line.find("#")
		if hash_pos >= 0:
			line = line.substr(0, hash_pos).strip_edges()
			if line.is_empty():
				continue

		# 头信息 key: value
		var colon_pos := line.find(":")
		if colon_pos > 0:
			var key := line.substr(0, colon_pos).strip_edges().to_lower()
			var value := line.substr(colon_pos + 1).strip_edges()
			if key in META_KEYS:
				if moves_started:
					return _fail("第 %d 行：头信息应写在走法之前" % (i + 1), mode)
				meta[key] = value
				if key == "mode":
					mode = value.to_lower()
				continue
			if moves_started:
				return _fail("第 %d 行无法识别：%s" % [i + 1, line], mode)
			continue

		# 走法 token
		var token := _extract_token(line)
		if token.is_empty():
			if moves_started:
				return _fail("第 %d 行无法识别：%s" % [i + 1, line], mode)
			continue

		moves_started = true
		var x1 := token.substr(0, 1).to_int()
		var y1 := token.substr(1, 1).to_int()
		var color := token.substr(2, 1)
		var code := token.substr(3, 1)
		var x2 := token.substr(4, 1).to_int()
		var y2 := token.substr(5, 1).to_int()
		moves.append({
			"from": token_to_index(x1, y1),
			"to": token_to_index(x2, y2),
			"color": color,
			"type": str(CODE_ACTION.get(code, "")),
			"index": moves.size() + 1,
			"line": i + 1,
		})

	# 版本兼容检查：新版本写 2，旧的 version 1 仍可导入。
	if meta.has("version"):
		var v := str(meta["version"])
		if not v.is_valid_int() or int(v) < 1 or int(v) > VERSION:
			return _fail("不支持的棋谱版本：%s（当前支持 1~%d）" % [v, VERSION], mode)

	# 模式规范化
	mode = mode.to_lower()
	if mode == "双人":
		mode = "pair"
	elif mode == "四人":
		mode = "four"
	elif mode == "大乱斗":
		mode = "brawl"
	if mode != "pair" and mode != "four" and mode != "brawl":
		return _fail("mode 必须是 pair、four 或 brawl（当前：%s）" % mode, mode)

	if meta.has("moves") and str(meta["moves"]).is_valid_int():
		meta["moves"] = int(meta["moves"])
	meta["mode"] = mode
	return {"ok": true, "error": "", "mode": mode, "meta": meta, "moves": moves}


static func _extract_token(line: String) -> String:
	var parts := line.split(" ", false)
	for part in parts:
		var token := part.strip_edges().to_upper()
		if token.length() == 6 and _is_valid_token(token):
			return token
	return ""


static func _is_valid_token(token: String) -> bool:
	if token.length() != 6:
		return false
	for i in [0, 1, 4, 5]:
		var n := token.substr(i, 1).to_int()
		if n < 1 or n > 7:
			return false
	if not (token.substr(2, 1) in COLOR_NAME):
		return false
	if not (token.substr(3, 1) in CODE_ACTION):
		return false
	return true


static func _fail(msg: String, mode: String = "pair") -> Dictionary:
	return {"ok": false, "error": msg, "mode": mode, "meta": {}, "moves": []}


# ---------------------------------------------------------------- 重放

## 在 state 上执行一手棋。会校验颜色/合法性，并自动跳过无子可动的玩家。
static func apply_move(state, move: Dictionary) -> Dictionary:
	var from_index := int(move.get("from", -1))
	var to_index := int(move.get("to", -1))
	var color := str(move.get("color", ""))
	var type := str(move.get("type", ""))
	var move_no := int(move.get("index", 0))
	if move_no <= 0:
		move_no = int(move.get("line", 0))

	if bool(state.check_result().get("over", false)):
		return {"ok": false, "error": "第 %d 手：对局已经结束" % move_no}

	# 极少数玩家无合法着法时，规则里会跳过该玩家；这里保持一致。
	var guard := 0
	while not (color in state.players[state.current_player]):
		if state.has_legal_action(state.current_player):
			return {"ok": false, "error": "第 %d 手：%s 不属于当前回合玩家" % [move_no, color]}
		state.end_turn()
		guard += 1
		if guard > state.players.size():
			return {"ok": false, "error": "第 %d 手：无法轮到 %s" % [move_no, color]}

	if from_index < 0 or from_index >= state.board.size() \
			or to_index < 0 or to_index >= state.board.size():
		return {"ok": false, "error": "第 %d 手：坐标越界" % move_no}
	if str(state.board[from_index]) != color:
		return {"ok": false, "error": "第 %d 手：起点没有 %s 棋子" % [move_no, color]}

	var action: Dictionary = state.find_action(from_index, to_index, type, state.current_player)
	if action.is_empty():
		return {"ok": false, "error": "第 %d 手：非法着法 %s" % [move_no, move_token(move)]}

	var result: Dictionary = state.apply(action, true)
	if not bool(result.get("ok", false)):
		return {"ok": false, "error": "第 %d 手：无法执行" % move_no}
	state.end_turn()
	return {"ok": true, "error": ""}


## 从头重放整份棋谱，用于导入前校验。
static func validate(mode: String, moves: Array) -> Dictionary:
	var state = Rules.new(mode)
	for move in moves:
		var result := apply_move(state, move)
		if not bool(result.get("ok", false)):
			return result
	return {"ok": true, "error": ""}


# ---------------------------------------------------------------- 文件

static func parse_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return _fail("文件不存在：%s" % path)
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return _fail("无法打开文件：%s（错误码 %d）" % [path, FileAccess.get_open_error()])
	var text := file.get_as_text()
	file.close()
	return parse(text)


static func save_file(path: String, rules, meta := {}) -> Dictionary:
	var text := serialize(rules, meta)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "error": "无法写入文件：%s（错误码 %d）" % [path, FileAccess.get_open_error()]}
	file.store_string(text)
	file.close()
	return {"ok": true, "error": "", "text": text}
