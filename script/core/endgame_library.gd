extends RefCounted

## 残局库：扫描官方 / 社区 .4cc 棋谱，并把“最后一手之后的局面”还原成可继续对局的状态。
##
## 官方残局：res://endgame/official/
## 社区残局：res://endgame/community/ 与 user://endgame/community/
## 残局文件本身仍是普通棋谱；约定它的 result 为 ongoing，最后局面就是残局起始局面。

const Record = preload("res://script/core/record.gd")
const Rules = preload("res://script/core/rules.gd")

const OFFICIAL_DIR := "res://endgame/official"
const COMMUNITY_DIRS := ["res://endgame/community", "user://endgame/community"]


## 扫描全部残局。返回 { official: Array, community: Array }。
static func scan() -> Dictionary:
	_ensure_community_dir()
	return {
		"official": _scan_dir(OFFICIAL_DIR, "official"),
		"community": _scan_community(),
	}


static func _ensure_community_dir() -> void:
	# 让玩家/作者有一个明确的用户目录可放社区残局。
	DirAccess.make_dir_recursive_absolute("user://endgame/community")


static func _scan_community() -> Array:
	var entries: Array = []
	for dir_path in COMMUNITY_DIRS:
		entries.append_array(_scan_dir(dir_path, "community"))
	_sort_entries(entries)
	return entries


static func _scan_dir(dir_path: String, source: String) -> Array:
	var entries: Array = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return entries
	for file_name in dir.get_files():
		if not str(file_name).to_lower().ends_with(".4cc"):
			continue
		entries.append(describe(dir_path.path_join(str(file_name)), source))
	_sort_entries(entries)
	return entries


static func _sort_entries(entries: Array) -> void:
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var at := str(a.get("title", ""))
		var bt := str(b.get("title", ""))
		if at == bt:
			return str(a.get("path", "")).naturalnocasecmp_to(str(b.get("path", ""))) < 0
		return at.naturalnocasecmp_to(bt) < 0
	)


## 读取一个 .4cc 文件的头信息与走法，供列表展示。
static func describe(path: String, source: String) -> Dictionary:
	var parsed: Dictionary = Record.parse_file(path)
	var fallback := path.get_file().get_basename()
	var meta: Dictionary = parsed.get("meta", {})
	var title := str(meta.get("title", "")).strip_edges()
	if title.is_empty():
		title = fallback
	var desc := str(meta.get("desc", "")).strip_edges()
	return {
		"path": path,
		"source": source,
		"title": title,
		"desc": desc,
		"mode": str(parsed.get("mode", "pair")),
		"moves": parsed.get("moves", []),
		"meta": meta,
		"ok": bool(parsed.get("ok", false)),
		"error": str(parsed.get("error", "")),
	}


## 把棋谱从初始局面重放到最后，得到残局起始状态。
## 返回 { ok, error, state, mode }；state 的历史里包含残局之前的走法，保存时也会一并写入。
static func build_state(entry: Dictionary) -> Dictionary:
	if not bool(entry.get("ok", false)):
		return {"ok": false, "error": str(entry.get("error", "无法读取棋谱"))}

	var moves: Array = entry.get("moves", [])
	if moves.is_empty():
		return {"ok": false, "error": "棋谱没有走法，无法作为残局"}

	var mode := str(entry.get("mode", "pair"))
	var state = Rules.new(mode)
	for i in range(moves.size()):
		var result: Dictionary = Record.apply_move(state, moves[i])
		if not bool(result.get("ok", false)):
			return {
				"ok": false,
				"error": "第 %d 手无法重放：%s" % [i + 1, str(result.get("error", ""))],
			}

	if bool(state.check_result().get("over", false)):
		return {"ok": false, "error": "棋谱结束时已经分出胜负，不能作为残局"}
	for p in state.active_players():
		if not state.has_legal_action(p):
			return {"ok": false, "error": "有玩家没有合法着法，残局无法正常进行"}
	return {"ok": true, "error": "", "state": state, "mode": mode}


static func entry_label(entry: Dictionary) -> String:
	var mode_text := "四人" if str(entry.get("mode", "pair")) == "four" else "双人"
	var moves: Array = entry.get("moves", [])
	var text := "%s  ·  %s  ·  %d 手" % [
		str(entry.get("title", "残局")), mode_text, moves.size()]
	if not bool(entry.get("ok", false)):
		text += "  ·  残局不可用"
	return text


static func entry_info(entry: Dictionary) -> String:
	var title := str(entry.get("title", "残局")).replace("[", "[lb]")
	var mode_text := "四人模式" if str(entry.get("mode", "pair")) == "four" else "双人模式"
	var moves: Array = entry.get("moves", [])
	var lines: Array = []
	lines.append("[b]%s[/b]" % title)
	lines.append("模式：%s（由残局决定）" % mode_text)
	lines.append("手数：%d" % moves.size())
	lines.append("选择后回到开始菜单，可设置 AI 与难度。")

	var desc := str(entry.get("desc", "")).strip_edges().replace("[", "[lb]")
	if not desc.is_empty():
		lines.append("")
		lines.append(desc)

	lines.append("")
	lines.append("[color=#6b5a3a]%s[/color]" % str(entry.get("path", "")))
	if not bool(entry.get("ok", false)):
		lines.append("[color=#c0392b]残局不可用[/color]")
	return "\n".join(PackedStringArray(lines))


static func user_community_path() -> String:
	return ProjectSettings.globalize_path("user://endgame/community")


static func empty_text(source: String) -> String:
	if source == "community":
		return "还没有社区残局。\n\n把 .4cc 棋谱放进：\nres://endgame/community/\n或用户目录：\n%s\n\n然后点“刷新列表”。" % user_community_path()
	return "还没有官方残局。\n\n把 .4cc 棋谱放进 res://endgame/official/，然后点“刷新列表”。"
