extends Camera3D

## 轨道相机：右键拖动 / 单指滑动旋转（360°），滚轮 / 双指捏合缩放。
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
@export var touch_pitch_factor: float = 0.55

var _yaw: float = 0.0
var _pitch: float = 0.0
var _dragging: bool = false
var _touches: Dictionary = {}
var _pinch_distance: float = 0.0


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
	elif event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
			if _touches.size() == 2:
				_pinch_distance = _current_pinch_distance()
		else:
			_touches.erase(event.index)
			_pinch_distance = 0.0 if _touches.size() < 2 else _current_pinch_distance()
	elif event is InputEventScreenDrag:
		_touches[event.index] = event.position
		if _touches.size() >= 2:
			var pinch := _current_pinch_distance()
			if _pinch_distance > 0.0 and pinch > 0.0:
				distance = clampf(distance * (_pinch_distance / pinch), min_distance, max_distance)
				_update_transform()
			_pinch_distance = pinch
		elif _touches.size() == 1:
			var view_size := get_viewport().get_visible_rect().size
			if view_size.x > 0.0 and view_size.y > 0.0:
				_yaw = wrapf(_yaw - event.relative.x / view_size.x * PI, -PI, PI)
				_pitch = clampf(
					_pitch + event.relative.y / view_size.y * PI * touch_pitch_factor,
					deg_to_rad(min_pitch_degrees),
					deg_to_rad(max_pitch_degrees)
				)
				_update_transform()


func set_distance(value: float) -> void:
	distance = clampf(value, min_distance, max_distance)
	_update_transform()


func _current_pinch_distance() -> float:
	if _touches.size() < 2:
		return 0.0
	var positions := _touches.values()
	var a: Vector2 = positions[0]
	var b: Vector2 = positions[1]
	return a.distance_to(b)


func _update_transform() -> void:
	var offset := Vector3(
		cos(_pitch) * sin(_yaw),
		sin(_pitch),
		cos(_pitch) * cos(_yaw)
	) * distance
	global_position = target + offset
	look_at(target, Vector3.UP)
