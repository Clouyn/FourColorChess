class_name CustomDialog
extends CanvasLayer

## 统一的自制对话框：替代 Godot 自带的 AcceptDialog / ConfirmationDialog。
## 大尺寸面板和大按钮，方便手机触点操作。

signal closed(confirmed: bool)

@onready var _root: Control = $Root
@onready var _title: Label = $Root/Center/Panel/Margin/VBox/Title
@onready var _message: RichTextLabel = $Root/Center/Panel/Margin/VBox/Message
@onready var _cancel: Button = $Root/Center/Panel/Margin/VBox/Buttons/Cancel
@onready var _ok: Button = $Root/Center/Panel/Margin/VBox/Buttons/OK


func _ready() -> void:
	visible = false
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ok.pressed.connect(_on_ok)
	_cancel.pressed.connect(_on_cancel)


func show_message(title: String, text: String, ok_text: String = "确定") -> void:
	_setup(title, text, ok_text, "")
	_cancel.visible = false
	_open()


func show_confirm(
	title: String,
	text: String,
	ok_text: String = "确定",
	cancel_text: String = "取消"
) -> void:
	_setup(title, text, ok_text, cancel_text)
	_cancel.visible = true
	_open()


func _setup(title: String, text: String, ok_text: String, cancel_text: String) -> void:
	_title.text = title
	_message.text = text
	_ok.text = ok_text
	_cancel.text = cancel_text


func _open() -> void:
	visible = true
	_ok.grab_focus()


func _on_ok() -> void:
	visible = false
	closed.emit(true)


func _on_cancel() -> void:
	visible = false
	closed.emit(false)


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_on_cancel()
