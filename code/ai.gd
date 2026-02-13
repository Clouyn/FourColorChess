extends Node


# 定义最大搜索深度
var max_depth: int = 4


func get_action(board) -> Dictionary:
	# 获取Ai移动动作
	var result: Dictionary = await alpha_beta(board, -INF, INF, 0, true)
	return result


func alpha_beta(board: Array, alpha: float, beta: float, depth: int, is_maximizing: bool) -> Dictionary:
	# alpha_beta剪枝算法
	# 终止搜索，游戏结束或达到搜索深度
	if depth >= max_depth or Global.check_end(board, Global.rotate_list) != "":
		return {"score": determine_weight(board), "old_x": -1, "old_y": -1, "new_x": -1, "new_y": -1}
	
	# 定义最佳移动，最大/小化玩家回合，设置玩家颜色
	var best_move: Dictionary= {"score": -INF if is_maximizing else INF, "old_x": -1, "old_y": -1, "new_x": -1, "new_y": -1}
	var player_color: String = Global.rotate_list[Global.current_round if is_maximizing else int(!bool(Global.current_round))]
	for chess in get_chess_position(board, player_color):
		# 递归搜索每个可以移动的棋子
		var yield_counter: int = 0
		for action in Global.get_movable_location(board, chess.x, chess.y, player_color):
			# 每处理5个节点让出一次
			yield_counter += 1
			if yield_counter % 5 == 0:
				await get_tree().process_frame
			
			# 递归搜索每个棋子可以移动的位置
			var temp_old_color: String = board[chess.y][chess.x]
			var temp_new_color: String = board[action.y][action.x]
			# 模拟落子
			board[action.y][action.x] = board[chess.y][chess.x]
			board[chess.y][chess.x] = "0"
			# 递归搜索
			var move: Dictionary = await alpha_beta(board, alpha, beta, depth + 1, !is_maximizing)
			# 撤回落子
			board[chess.y][chess.x] = temp_old_color
			board[action.y][action.x] = temp_new_color
			# 赋值下棋的位置
			move.old_x = chess.x
			move.old_y = chess.y
			move.new_x = action.x
			move.new_y = action.y
			
			if is_maximizing:
				# 搜刮棋子移动最大的分数
				if move.score > best_move.score:
					best_move = move
				# 更新当前最大分数值
				alpha = max(alpha, best_move.score)
			else:
				# 搜刮棋子移动最大的分数
				if move.score < best_move.score:
					best_move = move
				# 更新当前最大分数值
				beta = min(beta, best_move.score)
				
			# 剪枝
			if beta <= alpha:
				break
	# 返回最佳移动
	return best_move


func get_chess_position(board: Array, appoint_color: String) -> Array:
	# 获取棋盘上所有指定颜色棋子的位置
	var chess_position: Array = []
	for x in range(1, 8):
		for y in range(1, 8):
			if board[y][x] in appoint_color:
				chess_position.append({"x": x, "y": y})
	return chess_position


func get_chess_number(board: Array, chess_color: String) -> int:
	# 获取棋盘指定颜色棋子的数量
	var chess_number: int = 0
	for x in range(1, 8):
		for y in range(1, 8):
			if board[y][x] in chess_color:
				chess_number += 1
	return chess_number


func determine_weight(board: Array) -> float:
	# 判断当前的权重分数
	var weight: float = 0.0
	var player_color: String= Global.rotate_list[Global.current_round]
	var enemy_color: String = Global.rotate_list[int(!bool(Global.current_round))]
	
	# 如果已经结束对局就直接返回
	if Global.check_end(board, Global.rotate_list) == player_color:
		return INF
	elif Global.check_end(board, Global.rotate_list) == enemy_color:
		return -INF
	
	# 基础分(自己和对方棋子的数量）
	weight += get_chess_number(board, player_color) * 3.0
	weight += (10.0 - get_chess_number(board, enemy_color)) * 2.0
	
	# 敌我阵型分（小炮，三角炮，大炮）
	var player1_f: Dictionary = advanced_formation_detect(board, player_color[0])
	var player2_f: Dictionary = advanced_formation_detect(board, player_color[1])
	var enemy1_f: Dictionary = advanced_formation_detect(board, enemy_color[0])
	var enemy2_f: Dictionary = advanced_formation_detect(board, enemy_color[1])
	weight += (player1_f.xiao + player2_f.xiao) * 0.5 - (enemy1_f.xiao + enemy2_f.xiao) * 0.2
	weight += (player1_f.sanjiao + player2_f.sanjiao) * 3.0 - (enemy1_f.sanjiao + enemy2_f.sanjiao) * 1.0
	weight += (player1_f.da + player2_f.da) * 0.5 - (enemy1_f.da + enemy2_f.da) * 0.2
	
	# 机动性检测和移动威胁检测
	var mobility_threat: Dictionary = get_mobility_threat(board, player_color, enemy_color)
	weight += mobility_threat.mobility * 0.5 + mobility_threat.threat * 0.8
	
	return weight


func advanced_formation_detect(board: Array, color: String) -> Dictionary:
	# 阵型检测
	# 记录已检测过的位置
	var visited: Dictionary = {}
	# 阵型数量
	var formations: Dictionary = {"xiao":0, "sanjiao":0, "da":0}
	
	for x in range(1, 8):
		for y in range(1, 8):
			# 如果棋子不是本方棋子就跳过
			if board[y][x] != color or Vector2(x,y) in visited:
				continue
			
			# 检测大炮（2x2方块）
			if x < 6 and y < 6:
				if [board[y][x+1], board[y+1][x], board[y+1][x+1]].count(color) == 3:
					formations.da += 1.0
					visited[Vector2(x, y)] = true
					visited[Vector2(x+1, y)] = true
					visited[Vector2(x, y+1)] = true
					visited[Vector2(x+1, y+1)] = true
					continue
			
			# 检测三角炮（L型）
			if x < 6 and y < 6:
				if board[y][x+1] == color and board[y+1][x] == color:
					formations.sanjiao += 1.0
					visited[Vector2(x+1, y)] = true
					visited[Vector2(x, y+1)] = true
			
			# 检测小炮（仅标记右侧/下方避免重复）
			if x < 7 and board[y][x+1] == color:
				formations.xiao += 1.0
			if y < 7 and board[y+1][x] == color:
				formations.xiao += 1.0
	
	return formations


func get_mobility_threat(board: Array, player_color: String, emeny_color: String) -> Dictionary:
	# 机动性检测（促进灵活走位） 和威胁预测（提前防范攻击）
	var mobility: float = 0.0
	var threat: float = 0.0
	# 遍历棋盘
	for x in range(1, 8):
		for y in range(1, 8):
			if board[y][x] in player_color:
				# 如果是本方的的棋子，就检测可移动的方式数量
				mobility += float(Global.get_movable_location(board, x, y, player_color).size())
			elif board[y][x] in emeny_color:
				# 如果是敌方的的棋子，就检测攻击本方棋子的数量
				for move in Global.get_all_attack_location(board, x, y, emeny_color):
					if board[move.y][move.x] in player_color:
						threat += 1.0
	# 返回数值
	return {"mobility": mobility, "threat": threat}
