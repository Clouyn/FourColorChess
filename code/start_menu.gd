extends "res://code/ui_animation.gd"

@onready var mode_title: RichTextLabel = $Window/ModeTitle
@onready var ai_open: TextureButton = $Window/AIOpen


func _ready() -> void:
	Global.game_mode = "pair"
	Global.is_game_online = false
	Global.is_ai_open = false
	
	var viewport_size = get_viewport_rect().size
	initial()
	ready_animation($Window, $Window.position, 0.8, 0)
	nodes_ready_animation(Vector2(0, viewport_size.y / 2), 0.8, 0.02, $Window)


func _on_back() -> void:
	get_tree().change_scene_to_file("res://scene/menu.tscn")


func _on_pair_mode() -> void:
	Global.game_mode = "pair"
	mode_title.text = "游戏模式：双人模式"


func _on_four_person_mode() -> void:
	Global.game_mode = "four_person"
	mode_title.text = "游戏模式：四人模式"


func _on_ai_open() -> void:
	Global.is_ai_open = !Global.is_ai_open
	ai_open.texture_normal = load("res://assets/按键-" + str(Global.is_ai_open) + ".png")


func _on_start_game() -> void:
	if Global.is_ai_open:
		# AI目前仅支持双人模式
		Global.game_mode = "pair"
	
	get_tree().change_scene_to_file("res://scene/board.tscn")


func _on_online_game() -> void:
	get_tree().change_scene_to_file("res://scene/online_menu.tscn")
