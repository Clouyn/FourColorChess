extends Control

# 创建主Tween实例并启用并行模式
var tween: Tween = create_tween().set_parallel(true)


func initial() -> void:
	# 定义通用动画参数
	tween.set_trans(Tween.TRANS_QUINT)  # 设置缓动类型
	tween.set_ease(Tween.EASE_OUT)     # 设置缓动方向


func ready_animation(child: Node, original_position: Vector2, speed: float, time: float) -> void:
	var initial_position: Vector2 = child.position
	child.position = original_position
	child.scale = Vector2(0.0, 0.0)
	tween.tween_property(child, "position", initial_position, speed).set_delay(time)
	tween.tween_property(child, "scale", Vector2(1.0, 1.0), speed).set_delay(time)


func nodes_ready_animation(original_position: Vector2, speed: float, wait_time: float, move_ui: Control) -> void:
	var time: float = 0.0
	for child in move_ui.get_children():
		# 遍历子节点执行动画
		ready_animation(child, original_position, speed, time)
		time += wait_time
