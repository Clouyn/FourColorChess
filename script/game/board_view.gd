extends Node3D

## 3D 棋盘视图：环境、灯光、相机、棋子、选中浮起、目标高亮。
## 只负责“显示”，不处理规则、回合或 AI。

const Rules = preload("res://script/core/rules.gd")
const BOARD_SCENE = preload("res://assets/3d/board.glb")
const GHOST_SCENE = preload("res://assets/3d/highlight.glb")
const PIECE_SCENES := {
	"R": preload("res://assets/3d/piece_red.glb"),
	"G": preload("res://assets/3d/piece_green.glb"),
	"B": preload("res://assets/3d/piece_blue.glb"),
	"Y": preload("res://assets/3d/piece_yellow.glb"),
}

const SQUARE := 0.06
const TILE_TOP := 0.005
const FLOAT_HEIGHT := 0.015
const PIECE_COLORS := ["R", "G", "B", "Y"]
const SHADOW_SIZE := 0.054
const SHADOW_ALPHA := 0.45

var camera: Camera3D
var pieces_root: Node3D
var highlights_root: Node3D
var shadows_root: Node3D
var piece_nodes: Dictionary = {}
var shadow_nodes: Dictionary = {}

var _highlights: Array[Node3D] = []
var _mat_move: StandardMaterial3D
var _mat_attack: StandardMaterial3D
var _piece_tweens: Dictionary = {}
var _shadow_tweens: Dictionary = {}
var _is_mobile_renderer: bool = false
var _shadow_mesh: PlaneMesh
var _shadow_material: StandardMaterial3D


func build() -> void:
	_is_mobile_renderer = str(ProjectSettings.get_setting(
		"rendering/renderer/rendering_method", "forward_plus")) == "mobile"
	_build_environment()
	_build_lighting()
	_build_ground()
	_build_camera()
	_build_board()
	_build_containers()
	_build_highlight_materials()
	if _is_mobile_renderer:
		_build_shadow_resources()


# ---------------------------------------------------------------- 场景搭建

func _build_environment() -> void:
	var env := Environment.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.76, 0.79, 0.84)
	sky_mat.sky_horizon_color = Color(0.94, 0.93, 0.91)
	sky_mat.sky_curve = 0.12
	sky_mat.ground_bottom_color = Color(0.58, 0.56, 0.53)
	sky_mat.ground_horizon_color = Color(0.88, 0.87, 0.84)
	sky_mat.sun_angle_max = 0.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.62
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	# 移动端没有 SSAO/TAA，稍微压曝光、加对比度，保持原来的柔和木质感。
	env.tonemap_exposure = 1.15 if _is_mobile_renderer else 1.25
	# SSAO 只在 Forward+ 生效；移动端改用棋子底部的接触阴影。
	env.ssao_enabled = not _is_mobile_renderer
	if not _is_mobile_renderer:
		env.ssao_radius = 0.5
		env.ssao_intensity = 1.0
		env.ssao_power = 1.1
		env.ssao_detail = 0.8
		env.ssao_horizon = 0.06
		env.ssao_sharpness = 0.95
		env.ssao_light_affect = 0.05
	env.glow_enabled = true
	env.glow_intensity = 0.14 if _is_mobile_renderer else 0.12
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.1
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.05 if _is_mobile_renderer else 1.02
	env.adjustment_contrast = 1.03 if _is_mobile_renderer else 1.0
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)


func _build_lighting() -> void:
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-58.0, -32.0, 0.0)
	sun.light_energy = 2.0
	sun.light_color = Color(1.0, 0.97, 0.93)
	sun.shadow_enabled = true
	sun.light_angular_distance = 2.8
	sun.shadow_blur = 2.0
	sun.shadow_bias = 0.03
	sun.shadow_normal_bias = 1.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_blend_splits = true
	# 棋盘只有约 0.45m，收窄阴影覆盖范围可显著提升阴影精度。
	sun.directional_shadow_max_distance = 2.5
	add_child(sun)

	var fill := OmniLight3D.new()
	fill.name = "Fill"
	fill.position = Vector3(-0.55, 0.55, 0.55)
	fill.light_energy = 0.30
	fill.omni_range = 4.0
	fill.light_color = Color(0.82, 0.88, 1.0)
	add_child(fill)

	var fill2 := OmniLight3D.new()
	fill2.name = "Fill2"
	fill2.position = Vector3(0.6, 0.42, -0.5)
	fill2.light_energy = 0.20
	fill2.omni_range = 4.0
	fill2.light_color = Color(0.98, 0.97, 0.95)
	add_child(fill2)

	var rim := OmniLight3D.new()
	rim.name = "Rim"
	rim.position = Vector3(0.0, 0.45, -0.85)
	rim.light_energy = 0.18
	rim.omni_range = 4.0
	rim.light_color = Color(1.0, 0.98, 0.95)
	add_child(rim)


func _build_ground() -> void:
	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	var plane := PlaneMesh.new()
	plane.size = Vector2(6.0, 6.0)
	ground.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.74, 0.72, 0.68)
	mat.roughness = 0.95
	ground.material_override = mat
	ground.position = Vector3(0.0, -0.02, 0.0)
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground)


func _build_camera() -> void:
	camera = Camera3D.new()
	camera.name = "Camera"
	camera.fov = 45.0
	camera.set_script(load("res://script/game/orbit_camera.gd"))
	if _is_mobile_renderer:
		camera.set("distance", 1.03)
	add_child(camera)
	camera.current = true


func _build_board() -> void:
	var board := BOARD_SCENE.instantiate() as Node3D
	board.name = "Board"
	add_child(board)


func _build_containers() -> void:
	shadows_root = Node3D.new()
	shadows_root.name = "Shadows"
	add_child(shadows_root)
	pieces_root = Node3D.new()
	pieces_root.name = "Pieces"
	add_child(pieces_root)
	highlights_root = Node3D.new()
	highlights_root.name = "Highlights"
	add_child(highlights_root)


## 移动端没有 SSAO：用一张径向渐变的透明贴图给每颗棋子做接触阴影。
func _build_shadow_resources() -> void:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(0.0, 0.0, 0.0, SHADOW_ALPHA))
	gradient.set_color(1, Color(0.0, 0.0, 0.0, 0.0))
	var tex := GradientTexture2D.new()
	tex.gradient = gradient
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	_shadow_material = StandardMaterial3D.new()
	_shadow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shadow_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shadow_material.albedo_texture = tex
	_shadow_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_shadow_material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_shadow_mesh = PlaneMesh.new()
	_shadow_mesh.size = Vector2(SHADOW_SIZE, SHADOW_SIZE)


func _build_highlight_materials() -> void:
	_mat_move = _make_ghost_material(Color(0.28, 0.78, 1.0), 0.30, 1.1, BaseMaterial3D.CULL_DISABLED)
	_mat_attack = _make_ghost_material(Color(1.0, 0.22, 0.16), 0.85, 1.3, BaseMaterial3D.CULL_FRONT)


func _make_ghost_material(color: Color, alpha: float, energy: float, cull: BaseMaterial3D.CullMode) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(color.r, color.g, color.b, alpha)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	mat.cull_mode = cull
	return mat


# ---------------------------------------------------------------- 棋子显示

## 按棋盘数组重建全部棋子（用于开局、复盘跳转、继续对局）。
func sync_pieces(board: Array) -> void:
	reset_visual()
	_clear_shadows()
	for node in piece_nodes.values():
		if is_instance_valid(node):
			if node.get_parent() != null:
				node.get_parent().remove_child(node)
			node.queue_free()
	piece_nodes.clear()
	for index in range(board.size()):
		var color := str(board[index])
		if color in PIECE_COLORS:
			_spawn_piece(index, color)


func _spawn_piece(index: int, color: String) -> void:
	var scene := PIECE_SCENES[color] as PackedScene
	var node := scene.instantiate() as Node3D
	node.name = "Piece_%d" % index
	node.position = grid_to_world(index)
	pieces_root.add_child(node)
	piece_nodes[index] = node
	_spawn_piece_shadow(index)


func _spawn_piece_shadow(index: int) -> void:
	if _shadow_material == null:
		return
	var shadow := MeshInstance3D.new()
	shadow.name = "Shadow_%d" % index
	shadow.mesh = _shadow_mesh
	shadow.material_override = _shadow_material
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shadow.position = _shadow_position(index)
	shadows_root.add_child(shadow)
	shadow_nodes[index] = shadow


func _shadow_position(index: int) -> Vector3:
	return grid_to_world(index) + Vector3(0.0, 0.0007, 0.0)


func _clear_shadows() -> void:
	for tween in _shadow_tweens.values():
		if tween != null and tween.is_valid():
			tween.kill()
	_shadow_tweens.clear()
	for node in shadow_nodes.values():
		if is_instance_valid(node):
			if node.get_parent() != null:
				node.get_parent().remove_child(node)
			node.queue_free()
	shadow_nodes.clear()


func _remove_shadow(index: int) -> void:
	_kill_shadow_tween(index)
	var node: Node3D = shadow_nodes.get(index, null) as Node3D
	if node != null and is_instance_valid(node):
		node.queue_free()
	shadow_nodes.erase(index)


func _move_shadow(from_index: int, to_index: int) -> void:
	var node: Node3D = shadow_nodes.get(from_index, null) as Node3D
	if node == null or not is_instance_valid(node):
		return
	shadow_nodes.erase(from_index)
	shadow_nodes[to_index] = node
	_kill_shadow_tween(to_index)
	var tween := create_tween()
	tween.tween_property(node, "position", _shadow_position(to_index), 0.18) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_shadow_tweens[to_index] = tween


func _kill_shadow_tween(index: int) -> void:
	if _shadow_tweens.has(index):
		var tween: Tween = _shadow_tweens[index]
		if tween != null and tween.is_valid():
			tween.kill()
		_shadow_tweens.erase(index)


## 清理所有棋子补间与高亮（不动棋子节点）。
func reset_visual() -> void:
	for tween in _piece_tweens.values():
		if tween != null and tween.is_valid():
			tween.kill()
	_piece_tweens.clear()
	for tween in _shadow_tweens.values():
		if tween != null and tween.is_valid():
			tween.kill()
	_shadow_tweens.clear()
	clear_highlights()


func apply_move_visual(from_index: int, to_index: int, type: String) -> void:
	var moving_node: Node3D = piece_nodes.get(from_index, null) as Node3D
	if type == "attack":
		var captured: Node3D = piece_nodes.get(to_index, null) as Node3D
		if captured != null:
			_kill_piece_tween(to_index)
			piece_nodes.erase(to_index)
			captured.queue_free()
		_remove_shadow(to_index)

	piece_nodes.erase(from_index)
	_kill_piece_tween(from_index)
	_move_shadow(from_index, to_index)
	if moving_node != null:
		piece_nodes[to_index] = moving_node
		moving_node.name = "Piece_%d" % to_index
		var target_pos := grid_to_world(to_index)
		var tween := create_tween()
		tween.tween_property(moving_node, "position", target_pos, 0.18) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_piece_tweens[to_index] = tween


func set_piece_float(index: int, up: bool) -> void:
	var node: Node3D = piece_nodes.get(index, null) as Node3D
	if node == null:
		return
	var base := grid_to_world(index)
	var target_y := base.y + (FLOAT_HEIGHT if up else 0.0)
	var duration := 0.16 if up else 0.14
	_tween_piece_y(index, node, target_y, duration,
		Tween.TRANS_SINE, Tween.EASE_OUT if up else Tween.EASE_IN)


func reset_piece_float(index: int) -> void:
	var node: Node3D = piece_nodes.get(index, null) as Node3D
	_kill_piece_tween(index)
	if node != null:
		node.position.y = grid_to_world(index).y


func _tween_piece_y(index: int, node: Node3D, target_y: float, duration: float,
		trans: Tween.TransitionType, ease_type: Tween.EaseType) -> void:
	_kill_piece_tween(index)
	var tween := create_tween()
	tween.tween_property(node, "position:y", target_y, duration).set_trans(trans).set_ease(ease_type)
	_piece_tweens[index] = tween


func _kill_piece_tween(index: int) -> void:
	if _piece_tweens.has(index):
		var tween: Tween = _piece_tweens[index]
		if tween != null and tween.is_valid():
			tween.kill()
		_piece_tweens.erase(index)


# ---------------------------------------------------------------- 高亮

func show_highlights(actions: Array) -> void:
	clear_highlights()
	for action in actions:
		_spawn_highlight(int(action["to"]), str(action["type"]))


func _spawn_highlight(index: int, type: String) -> void:
	var ghost := GHOST_SCENE.instantiate() as Node3D
	ghost.name = "Highlight_%d" % index
	var base := grid_to_world(index)
	if type == "attack":
		ghost.position = base
		ghost.scale = Vector3(1.16, 1.16, 1.16)
		_apply_material_override(ghost, _mat_attack)
	else:
		ghost.position = base + Vector3(0.0, 0.0015, 0.0)
		_apply_material_override(ghost, _mat_move)
	highlights_root.add_child(ghost)
	_highlights.append(ghost)


func clear_highlights() -> void:
	for ghost in _highlights:
		if is_instance_valid(ghost):
			ghost.queue_free()
	_highlights.clear()


func _apply_material_override(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		node.material_override = mat
	for child in node.get_children():
		_apply_material_override(child, mat)


# ---------------------------------------------------------------- 坐标 / 拾取

func grid_to_world(index: int) -> Vector3:
	var c := Rules.coords(index)
	return Vector3((c.x - 3) * SQUARE, TILE_TOP, -(c.y - 3) * SQUARE)


func pick_index(screen_pos: Vector2) -> int:
	if camera == null:
		return -1
	var origin := camera.project_ray_origin(screen_pos)
	var direction := camera.project_ray_normal(screen_pos)
	var plane := Plane(Vector3.UP, TILE_TOP)
	var hit: Variant = plane.intersects_ray(origin, direction)
	if hit == null:
		return -1
	var world: Vector3 = hit
	var gx := int(round(world.x / SQUARE + 3.0))
	var gy := int(round(3.0 - world.z / SQUARE))
	if gx < 0 or gx >= 7 or gy < 0 or gy >= 7:
		return -1
	return gy * 7 + gx
