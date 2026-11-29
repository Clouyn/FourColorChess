extends Node

## 对局 / 复盘共用的 HUD：状态、提示、返回与保存按钮。

signal back_pressed
signal save_pressed

const NORMAL_HINT := "左键：选择 / 落子    右键拖动：旋转视角    滚轮：缩放    R：重开"
const REPLAY_HINT := "复盘模式：上一步 / 下一步 / 自动播放 / 继续对局（本地或 AI）/ 右侧点选棋谱"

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


func set_status(text: String) -> void:
	status.text = text


func set_normal_mode() -> void:
	hint.text = NORMAL_HINT
	save_button.show()


func set_replay_mode() -> void:
	hint.text = REPLAY_HINT
	save_button.hide()


func set_save_visible(value: bool) -> void:
	save_button.visible = value
