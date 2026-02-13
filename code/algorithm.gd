extends Node

# 检测棋子的xy坐标
var chess_x: int = 0
var chess_y: int = 0
var temp_x: int = 0
var temp_y: int = 0
# 棋子可移动位置的数组
var movable_location_list: Array= []

func get_movable_location(board: Array, x: int, y: int, my_color: String) -> Array:
	# 判断当前棋子可移动的位置
	movable_location_list = []
	chess_x = x
	chess_y = y
	# 判断可攻击位置
	get_attack_location(board, 1, 0, my_color)
	get_attack_location(board, -1, 0, my_color)
	get_attack_location(board, 0, 1, my_color)
	get_attack_location(board, 0, -1, my_color)
	# 判断可跳跃位置
	get_jump_location(board, 1, 0)
	get_jump_location(board, -1, 0)
	get_jump_location(board, 0, 1)
	get_jump_location(board, 0, -1)
	# 判断可移动位置
	get_move_location(board, 1, 0)
	get_move_location(board, -1, 0)
	get_move_location(board, 0, 1)
	get_move_location(board, 0, -1)

	return movable_location_list


func get_all_attack_location(board: Array, x: int, y: int, my_color: String) -> Array:
	# 判断当前棋子可攻击的位置
	movable_location_list = []
	chess_x = x
	chess_y = y
	get_attack_location(board, 1, 0, my_color)
	get_attack_location(board, -1, 0, my_color)
	get_attack_location(board, 0, 1, my_color)
	get_attack_location(board, 0, -1, my_color)
	return movable_location_list

func get_move_location(board: Array, xp: int, yp: int) -> void:
	# 判断可“走”的位置
	if board[chess_y + yp][chess_x + xp] == "0":
		movable_location_list.append({"x": chess_x + xp, "y": chess_y + yp, "way": "move"})


func get_jump_location(board: Array, xp: int, yp: int) -> void:
	# 判断可“跳”的位置
	temp_x = chess_x + xp
	temp_y = chess_y + yp
	while temp_x <= 7 and temp_x >= 1 and temp_y <= 7 and temp_y >= 1:
		if board[temp_y][temp_x] != "0" and board[temp_y][temp_x] != "X":
			if board[temp_y + yp][temp_x + xp] == "0":
				movable_location_list.append({"x": temp_x + xp, "y": temp_y + yp, "way": "jump"})
			break
		temp_x += xp
		temp_y += yp


func get_attack_location(board: Array, xp: int, yp: int, my_color: String) -> void:
	# 判断可“攻”的位置
	if board[chess_y][chess_x] == board[chess_y + yp][chess_x + xp]:
		temp_x = chess_x + xp * 2
		temp_y = chess_y + yp * 2
		while temp_x <= 7 and temp_x >= 1 and temp_y <= 7 and temp_y >= 1:
			if board[temp_y][temp_x] != "0" and board[temp_y][temp_x] != "X":
				if !board[temp_y][temp_x] in my_color:
					movable_location_list.append({"x": temp_x, "y": temp_y, "way": "attack"})
				break
			temp_x += xp
			temp_y += yp


func check_end(board: Array, rotate_list: Array) -> String:
	# 检测棋谱判断游戏是否结束
	var chess_num: Dictionary = {"R": 0, "G": 0, "B": 0, "Y": 0}
	for x in range(1, 8):
		for y in range(1, 8):
			if board[y][x] != "0" and board[y][x] != "X" and board[y][x] != "T":
				chess_num[board[y][x]] += 1
	var num: int = 0
	var winner: String = ""
	for rotate in rotate_list:
		var count_le_one: int = 0
		for character in rotate:
			if chess_num[character] <= 1:
				count_le_one += 1
		if count_le_one <= 1:
			num += 1
			winner = rotate
	if num <= 1:
		return winner
	else:
		return ""
