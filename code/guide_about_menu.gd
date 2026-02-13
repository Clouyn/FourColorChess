extends "res://code/ui_animation.gd"


func _ready() -> void:
	var viewport_size = get_viewport_rect().size
	initial()
	ready_animation($Window, $Window.position, 0.8, 0)
	nodes_ready_animation(Vector2(0, viewport_size.y / 2), 0.8, 0.02, $Window)
	
	$Window/Webpage1.meta_clicked.connect(_on_meta_clicked)
	$Window/Webpage2.meta_clicked.connect(_on_meta_clicked)
	$Window/Webpage3.meta_clicked.connect(_on_meta_clicked)
	$Window/Webpage4.meta_clicked.connect(_on_meta_clicked)
	$Window/Webpage5.meta_clicked.connect(_on_meta_clicked)
	$Window/Webpage6.meta_clicked.connect(_on_meta_clicked)

func _on_back() -> void:
	get_tree().change_scene_to_file("res://scene/menu.tscn")


func _on_meta_clicked(meta: String) -> void:
	# 打开网页
	OS.shell_open(str(meta))
