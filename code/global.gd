# 继承算法处理部分
extends "res://code/algorithm.gd"

# 初始化棋盘 0：空位；X：不可放置区域；R：红；G：绿；B：蓝；Y：黄
const initial_board: Array = [
	['', '', '', '', '', '', '', '', ''],
	['', 'X', 'R', 'R', 'R', 'R', 'R', 'X', ''],
	['', 'Y', '0', '0', '0', '0', '0', 'G', ''],
	['', 'Y', '0', '0', '0', '0', '0', 'G', ''],
	['', 'Y', '0', '0', '0', '0', '0', 'G', ''],
	['', 'Y', '0', '0', '0', '0', '0', 'G', ''],
	['', 'Y', '0', '0', '0', '0', '0', 'G', ''],
	['', 'X', 'B', 'B', 'B', 'B', 'B', 'X', ''],
	['', '', '', '', '', '', '', '', '']
]
var chess_board: Array
var temp_chess_board: Array
# 轮换列表
var rotate_list: Array
# 棋谱
var chess_manual: Array
# 当前回合操控
var current_round: int
# 是否选中棋子
var is_selected: bool

# Window是否设置
var is_window_set: bool = false
# 游戏模式
var game_mode: String = "pair"
# 游戏是否为online
var is_game_online: bool = false
# Ai是否开启
var is_ai_open: bool = false
# 是否为服务器端（仅限online）
var is_server: bool = false
# 我方颜色（仅限online）
var my_current: int = 0
# 我方名字（仅限online）
var my_name: String = ""
# 端口，IP地址
var ip_address: String = "127.0.0.1"
var port: int = 8080
# 当前系统名称
var os_name: String = OS.get_name()

func initial() -> void:
	# 初始化
	chess_board = initial_board.duplicate(true)
	temp_chess_board = []
	rotate_list = ["RG", "BY"]
	chess_manual = []
	current_round = 0
	is_selected = false


func record_chess_score(action_x: int, action_y: int) -> void:
	# 记录棋谱
	var action_way: String = ""
	for way in movable_location_list:
		if way["x"] == action_x and way["y"] == action_y:
			action_way = way["way"]
	chess_manual.append(str(chess_x) + str(chess_y) + chess_board[chess_y][chess_x] + action_way[0].to_upper() + str(action_x) + str(action_y))
	# print(chess_manual[-1])
	

#var chess_board: Array = [
	#['', '', '', '', '', '', '', '', ''],
	#['', 'X', '0', 'R', 'B', 'R', 'R', 'X', ''],
	#['', 'Y', '0', '0', '0', '0', '0', 'G', ''],
	#['', 'Y', '0', '0', '0', '0', '0', 'G', ''],
	#['', '0', 'Y', '0', 'R', '0', 'G', 'G', ''],
	#['', 'Y', '0', '0', 'R', '0', '0', 'G', ''],
	#['', 'Y', '0', '0', '0', '0', '0', 'G', ''],
	#['', 'X', 'B', 'B', 'B', 'B', 'B', 'X', ''],
	#['', '', '', '', '', '', '', '', '']
#]测试棋盘
#var default_board: Array =[
	#['', '', '', '', '', '', '', '', ''],
	#['', 'X', 'R', 'R', 'R', 'R', 'R', 'X', ''],
	#['', 'Y', '0', '0', '0', '0', '0', 'G', ''],
	#['', 'Y', '0', '0', '0', '0', '0', 'G', ''],
	#['', 'Y', '0', '0', '0', '0', '0', 'G', ''],
	#['', 'Y', '0', '0', '0', '0', '0', 'G', ''],
	#['', 'Y', '0', '0', '0', '0', '0', 'G', ''],
	#['', 'X', 'B', 'B', 'B', 'B', 'B', 'X', ''],
	#['', '', '', '', '', '', '', '', '']
#]默认棋盘
