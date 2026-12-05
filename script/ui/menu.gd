extends "res://script/ui/ui_animation.gd"


func _ready() -> void:
	var viewport_size: Vector2 = get_viewport_rect().size
	
	if !Global.is_window_set:
		# 设置窗口大小 / 恢复上次的全屏选择
		if Global.os_name == "Windows":
			if Global.fullscreen:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
			else:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			#DisplayServer.window_set_size(Vector2(1280, 720))
			#DisplayServer.window_set_position(Vector2((viewport_size.x - 1280) / 2, (viewport_size.y - 720) / 2))
			Global.is_window_set = true
		elif Global.os_name == "Android":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	
	initial()
	nodes_ready_animation(Vector2(0, viewport_size.y / 2), 0.8, 0.02, $MoveUI)


func _on_start() -> void:
	get_tree().change_scene_to_file("res://scene/start_menu.tscn")


func _on_settings() -> void:
	get_tree().change_scene_to_file("res://scene/settings_menu.tscn")


func _on_game_guide_about() -> void:
	get_tree().change_scene_to_file("res://scene/guide_about_menu.tscn")


func _on_exit() -> void:
	get_tree().quit()
