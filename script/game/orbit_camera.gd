extends Camera3D

## 轨道相机：右键拖动旋转（360°），滚轮缩放。
## 俯仰限制在较高角度，避免低角度穿帮。

@export var target: Vector3 = Vector3(0.0, 0.02, 0.0)
@export var distance: float = 0.95
@export var min_distance: float = 0.70
@export var max_distance: float = 1.55
@export var yaw_degrees: float = 28.0
@export var pitch_degrees: float = 58.0
@export var min_pitch_degrees: float = 50.0
@export var max_pitch_degrees: float = 78.0
@export var rotate_speed: float = 0.006

var _yaw: float = 0.0
var _pitch: float = 0.0
var _dragging: bool = false


func _ready() -> void:
	_yaw = deg_to_rad(yaw_degrees)
	_pitch = deg_to_rad(pitch_degrees)
	_update_transform()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			_dragging = event.pressed
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance = clampf(distance * 0.9, min_distance, max_distance)
			_update_transform()
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance = clampf(distance * 1.1, min_distance, max_distance)
			_update_transform()
	elif event is InputEventMouseMotion and _dragging:
		_yaw = wrapf(_yaw - event.relative.x * rotate_speed, -PI, PI)
		_pitch = clampf(
			_pitch + event.relative.y * rotate_speed,
			deg_to_rad(min_pitch_degrees),
			deg_to_rad(max_pitch_degrees)
		)
		_update_transform()


func _update_transform() -> void:
	var offset := Vector3(
		cos(_pitch) * sin(_yaw),
		sin(_pitch),
		cos(_pitch) * cos(_yaw)
	) * distance
	global_position = target + offset
	look_at(target, Vector3.UP)
