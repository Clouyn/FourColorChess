extends RefCounted

## 模块：残局库。扫描官方 / 社区 .4cc 棋谱，并把“最后一手之后的局面”还原成可继续对局的状态。
##
## 官方残局：res://endgame/official/
## 社区残局：只从 user://endgame/community/ 读取；玩家通过文件选择器导入，不再扫描项目目录。
## 残局文件本身仍是普通棋谱；约定它的 result 为 ongoing，最后局面就是残局起始局面。

const Record = preload("res://script/core/record.gd")
const Rules = preload("res://script/core/rules.gd")

const OFFICIAL_DIR := "res://endgame/official"
const COMMUNITY_DIR := "user://endgame/community"


## 扫描全部残局。返回 { official: Array, community: Array }。
static func scan() -> Dictionary:
	_ensure_community_dir()
	return {
		"official": _scan_dir(OFFICIAL_DIR, "official"),
		"community": _scan_community(),
	}


static func _ensure_community_dir() -> void:
	DirAccess.make_dir_recursive_absolute(COMMUNITY_DIR)


static func _scan_community() -> Array:
	var entries: Array = _scan_dir(COMMUNITY_DIR, "community")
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


## 导入社区残局文件：读取文本后走统一的 import_text。
static func import_file(source_path: String) -> Dictionary:
	if not source_path.to_lower().ends_with(".4cc"):
		return {"ok": false, "error": "只能导入 .4cc 棋谱文件"}
	var source := FileAccess.open(source_path, FileAccess.READ)
	if source == null:
		return {"ok": false, "error": "无法打开源文件"}
	var text := source.get_as_text()
	source.close()
	return import_text(text, source_path.get_file())


## 从浏览器选择的文本导入社区残局：校验、重放并写入 user://。
static func import_text(text: String, file_name: String) -> Dictionary:
	if not file_name.to_lower().ends_with(".4cc"):
		return {"ok": false, "error": "只能导入 .4cc 棋谱文件"}
	if text.strip_edges().is_empty():
		return {"ok": false, "error": "源文件为空"}

	var parsed := Record.parse(text)
	if not bool(parsed.get("ok", false)):
		return {"ok": false, "error": "无法读取棋谱：%s" % str(parsed.get("error", ""))}

	var base_name := file_name.get_file().get_basename().strip_edges()
	if base_name.is_empty():
		base_name = "endgame"
	var meta: Dictionary = parsed.get("meta", {})
	var title := str(meta.get("title", "")).strip_edges()
	if title.is_empty():
		title = base_name
	var entry := {
		"path": base_name + ".4cc",
		"source": "community",
		"title": title,
		"desc": str(meta.get("desc", "")).strip_edges(),
		"mode": str(parsed.get("mode", "pair")),
		"moves": parsed.get("moves", []),
		"meta": meta,
		"ok": true,
		"error": "",
	}
	var checked := build_state(entry)
	if not bool(checked.get("ok", false)):
		return {"ok": false, "error": "残局不可用：%s" % str(checked.get("error", ""))}

	_ensure_community_dir()
	var dest := COMMUNITY_DIR.path_join(base_name + ".4cc")
	var suffix := 2
	while FileAccess.file_exists(dest):
		dest = COMMUNITY_DIR.path_join("%s_%d.4cc" % [base_name, suffix])
		suffix += 1

	var target := FileAccess.open(dest, FileAccess.WRITE)
	if target == null:
		return {"ok": false, "error": "无法写入用户目录"}
	target.store_string(text)
	target.close()
	return {
		"ok": true,
		"error": "",
		"path": dest,
		"title": title,
	}


## 删除导入到 user:// 的社区残局；官方残局和项目内文件不允许删除。
static func delete_entry(entry: Dictionary) -> Dictionary:
	var path := str(entry.get("path", ""))
	if not path.begins_with(COMMUNITY_DIR + "/"):
		return {"ok": false, "error": "只能删除导入到用户目录的社区残局"}
	var dir := DirAccess.open(COMMUNITY_DIR)
	if dir == null:
		return {"ok": false, "error": "无法打开社区残局目录"}
	var err := dir.remove(path.get_file())
	if err != OK:
		return {"ok": false, "error": "删除失败（错误码 %d）" % err}
	return {"ok": true, "error": ""}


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
	var mode := str(entry.get("mode", "pair"))
	var mode_text := Record.mode_text(mode).replace("模式", "")
	var moves: Array = entry.get("moves", [])
	var text := "%s  ·  %s  ·  %d 手" % [
		str(entry.get("title", "残局")), mode_text, moves.size()]
	if not bool(entry.get("ok", false)):
		text += "  ·  残局不可用"
	return text


static func entry_info(entry: Dictionary) -> String:
	var title := str(entry.get("title", "残局")).replace("[", "[lb]")
	var mode := str(entry.get("mode", "pair"))
	var mode_text := Record.mode_text(mode)
	var moves: Array = entry.get("moves", [])
	var lines: Array = []
	lines.append("[b]%s[/b]" % title)
	lines.append("模式：%s（由残局决定）" % mode_text)
	lines.append("手数：%d" % moves.size())
	lines.append("选择后回到开始菜单，设置 AI 与难度后开始。")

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
	return ProjectSettings.globalize_path(COMMUNITY_DIR)


static func empty_text(source: String) -> String:
	if source == "community":
		return "还没有社区残局。\n\n点“导入残局”选择 .4cc 棋谱文件；\n导入后会保存在游戏的用户目录：\nuser://endgame/community/\n\n导入前会校验残局是否可用。"
	return "还没有官方残局。\n\n官方残局随项目提供，放在 res://endgame/official/。"
