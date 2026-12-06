extends Node

## 全局设置：只保留 3D 对局与菜单需要的状态。

const SETTINGS_PATH := "user://settings.cfg"
const QUALITY_LEVELS := ["low", "medium", "high"]
const QUALITY_NAMES := {"low": "低", "medium": "中", "high": "高"}

## 对局模式：
##   "pair" 双人（红绿 vs 蓝黄）
##   "four" 四人（红 / 绿 / 蓝 / 黄 各自为战）
##   "brawl" 大乱斗（四人 + 100 步吃子数决胜）
var game_mode: String = "pair"

## 是否开启人机对战（玩家执玩家 0：双人执红绿，四人执红）。
var is_ai_open: bool = false

## AI 难度：1 菜鸟 / 2 简单 / 3 普通 / 4 困难 / 5 地狱。
var ai_level: int = 2

## 从开始菜单导入、等待 3D 场景读取的棋谱；空字典表示正常开局。
var replay_record: Dictionary = {}

## 从开始菜单选择的残局：{ state, mode, meta, moves, title, path }。
## state 已经重放到残局最后局面，board3d 直接用它开始本地对局。
var endgame_start: Dictionary = {}

## 是否从开始菜单进入新手教程；board3d 读取后立即清空。
var tutorial_mode: bool = false

## 是否已设置过窗口尺寸。
var is_window_set: bool = false

## 当前系统名称。
var os_name: String = OS.get_name()

## 玩家设置（会写入 user://settings.cfg）。
var quality: String = "medium"
var music_enabled: bool = true
var sfx_enabled: bool = true
var fullscreen: bool = false

# depth 越大越聪明但越慢；time_ms 是每步最多思考多少毫秒。
const DIFFICULTY := {
	1: {"name": "菜鸟", "depth": 2, "time_ms": 250},
	2: {"name": "简单", "depth": 3, "time_ms": 250},
	3: {"name": "普通", "depth": 5, "time_ms": 550},
	4: {"name": "困难", "depth": 7, "time_ms": 900},
	5: {"name": "地狱", "depth": 11, "time_ms": 5000},
}


func _ready() -> void:
	quality = _default_quality()
	load_settings()


func _default_quality() -> String:
	# 网页端也默认中画质：Compatibility 渲染器本身开销较低，
	# 中档可以保留阴影和更清晰的分辨率；低端设备仍可在设置里切回低档。
	return "medium"


func load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) != OK:
		return
	var saved_quality := str(config.get_value("display", "quality", quality))
	quality = saved_quality if QUALITY_LEVELS.has(saved_quality) else _default_quality()
	fullscreen = bool(config.get_value("display", "fullscreen", false))
	music_enabled = bool(config.get_value("audio", "music", true))
	sfx_enabled = bool(config.get_value("audio", "sfx", true))


func save_settings() -> void:
	var config := ConfigFile.new()
	config.set_value("display", "quality", quality)
	config.set_value("display", "fullscreen", fullscreen)
	config.set_value("audio", "music", music_enabled)
	config.set_value("audio", "sfx", sfx_enabled)
	config.save(SETTINGS_PATH)
