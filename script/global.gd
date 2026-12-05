extends Node

## 全局设置：只保留 3D 对局与菜单需要的状态。

## 对局模式：
##   "pair" 双人（红绿 vs 蓝黄）
##   "four" 四人（红 / 绿 / 蓝 / 黄 各自为战）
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

# depth 越大越聪明但越慢；time_ms 是每步最多思考多少毫秒。
const DIFFICULTY := {
	1: {"name": "菜鸟", "depth": 2, "time_ms": 250},
	2: {"name": "简单", "depth": 3, "time_ms": 250},
	3: {"name": "普通", "depth": 5, "time_ms": 550},
	4: {"name": "困难", "depth": 7, "time_ms": 900},
	5: {"name": "地狱", "depth": 11, "time_ms": 5000},
}
