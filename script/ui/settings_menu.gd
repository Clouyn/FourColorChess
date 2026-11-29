extends "res://script/ui/ui_animation.gd"

@onready var full_screen_open: TextureButton = $Window/FullScreenOpen

var is_full_screen: bool = false


func _ready() -> void:
	var viewport_size = get_viewport_rect().size
	initial()
	ready_animation($Window, $Window.position, 0.8, 0)
	nodes_ready_animation(Vector2(0, viewport_size.y / 2), 0.8, 0.02, $Window)
	
	if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN:
		# 窗口已经全屏，更改设置
		_on_full_screen_open()


func _on_back() -> void:
	get_tree().change_scene_to_file("res://scene/menu.tscn")


func _on_full_screen_open() -> void:
	# 窗口是否全屏
	is_full_screen = !is_full_screen
	full_screen_open.texture_normal = load("res://assets/按键-" + str(is_full_screen) + ".png")
	if Global.os_name == "Windows":
		if is_full_screen:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		else:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
