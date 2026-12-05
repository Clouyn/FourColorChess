extends Node

## 对局 / 复盘共用的 HUD：状态、提示、返回与保存按钮。

signal back_pressed
signal save_pressed

var status: Label
var hint: Label
var save_button: TextureButton


func setup(ui: CanvasLayer) -> void:
	status = ui.get_node("Status") as Label
	hint = ui.get_node("Hint") as Label
	save_button = ui.get_node("SaveRecord") as TextureButton
	var back := ui.get_node("Back") as TextureButton
	back.pressed.connect(func(): back_pressed.emit())
	save_button.pressed.connect(func(): save_pressed.emit())

	# 手机横屏时左右两侧可能有刘海/圆角，给顶部 UI 留一点安全距离。
	if OS.has_feature("mobile"):
		for control in [status, hint, back, save_button]:
			if control is Control:
				control.offset_left += 20.0
				control.offset_right += 20.0


func set_status(text: String) -> void:
	status.text = text


func set_hint(text: String) -> void:
	hint.text = text


func set_status_color(color: Color) -> void:
	status.add_theme_color_override("font_color", color)


func set_normal_mode() -> void:
	save_button.show()


func set_replay_mode() -> void:
	save_button.hide()


func set_save_visible(value: bool) -> void:
	save_button.visible = value
