extends "res://script/ui/ui_animation.gd"

## 游戏指南 & 关于：任意 RichTextLabel 的链接点击都会用系统浏览器打开。


func _ready() -> void:
	var viewport_size := get_viewport_rect().size
	initial()
	ready_animation($Window, $Window.position, 0.8, 0)
	nodes_ready_animation(Vector2(0, viewport_size.y / 2), 0.8, 0.02, $Window)

	for child in $Window.get_children():
		if child is RichTextLabel:
			child.meta_clicked.connect(_on_meta_clicked)


func _on_back() -> void:
	get_tree().change_scene_to_file("res://scene/menu.tscn")


func _on_meta_clicked(meta: String) -> void:
	OS.shell_open(meta)
