extends Node

## 对局 / 复盘共用的 HUD：状态、提示、返回与保存按钮。

signal back_pressed
signal save_pressed

const NORMAL_HINT := "轻点/左键：选择 / 落子    单指/右键拖动：旋转视角    双指/滚轮：缩放    R：重开"
const REPLAY_HINT := "复盘模式：上一步 / 下一步 / 自动播放 / 继续对局（本地或 AI）/ 右侧棋谱可滑动点选"

var status: Label
var hint: Label
var save_button: Button


func setup(ui: CanvasLayer) -> void:
	status = ui.get_node("Status") as Label
	hint = ui.get_node("Hint") as Label
	save_button = ui.get_node("SaveRecord") as Button
	var back := ui.get_node("Back") as Button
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


func set_status_color(color: Color) -> void:
	status.add_theme_color_override("font_color", color)


func set_normal_mode() -> void:
	hint.text = NORMAL_HINT
	save_button.show()


func set_replay_mode() -> void:
	hint.text = REPLAY_HINT
	save_button.hide()


func set_save_visible(value: bool) -> void:
	save_button.visible = value
