extends "res://code/ui_animation.gd"

@onready var first_move: RichTextLabel = $Window/FirstMove
@onready var mode_title: RichTextLabel = $Window/ModeTitle


func _ready() -> void:
	Global.game_mode = "pair"
	Global.is_game_online = true
	
	var viewport_size = get_viewport_rect().size
	initial()
	ready_animation($Window, $Window.position, 0.8, 0)
	nodes_ready_animation(Vector2(0, viewport_size.y / 2), 0.8, 0.02, $Window)


func _on_back() -> void:
	get_tree().change_scene_to_file("res://scene/menu.tscn")


func _on_single_game() -> void:
	get_tree().change_scene_to_file("res://scene/start_menu.tscn")


func _on_our_first_move() -> void:
	Global.my_current = 0
	first_move.text = "我方先手"


func _on_other_first_move() -> void:
	Global.my_current = 1
	first_move.text = "敌方先手"


func _on_create_server() -> void:
	Global.is_server = true
	get_tree().change_scene_to_file("res://scene/board.tscn")


func _on_join_server() -> void:
	Global.is_server = false
	get_tree().change_scene_to_file("res://scene/board.tscn")


func _on_input_ip(new_text: String) -> void:
	Global.ip_address = new_text


func _on_input_port(new_text: String) -> void:
	Global.port = int(new_text)


func _on_input_name(new_text: String) -> void:
	Global.my_name = new_text


func _on_pair_mode() -> void:
	Global.game_mode = "pair"
	mode_title.text = "游戏模式：双人模式"


func _on_four_person_mode() -> void:
	Global.game_mode = "four_person"
	mode_title.text = "游戏模式：四人模式"
