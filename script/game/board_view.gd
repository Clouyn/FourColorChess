extends Node3D

## 3D 棋盘视图：环境、灯光、相机和棋盘在 board3d.tscn 中；
## 棋子、接触阴影和高亮属于重复生成内容，在代码里建池。

const Rules = preload("res://script/core/rules.gd")
const MAT_MOVE = preload("res://assets/3d/highlight_move.tres")
const MAT_ATTACK = preload("res://assets/3d/highlight_attack.tres")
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
const PIECES_PER_COLOR := 5
const SHADOW_POOL_SIZE := 20
const HIGHLIGHT_POOL_SIZE := 16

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
var _is_compatibility_renderer: bool = false
var _shadow_mesh: PlaneMesh
var _shadow_material: StandardMaterial3D

var _all_pieces: Array[Node3D] = []
var _piece_pools: Dictionary = {"R": [], "G": [], "B": [], "Y": []}
var _shadow_pool: Array[Node3D] = []
var _highlight_pool: Array[Node3D] = []


func _ready() -> void:
	_setup()


func _setup() -> void:
	_is_mobile_renderer = str(ProjectSettings.get_setting(
		"rendering/renderer/rendering_method", "forward_plus")) == "mobile"
	_is_compatibility_renderer = str(RenderingServer.get_current_rendering_method()) == "gl_compatibility"
	camera = $Camera as Camera3D
	pieces_root = $Pieces as Node3D
	shadows_root = $Shadows as Node3D
	highlights_root = $Highlights as Node3D
	_mat_move = MAT_MOVE
	_mat_attack = MAT_ATTACK
	_setup_environment()
	_setup_pools()
	if _is_mobile_renderer or _is_compatibility_renderer:
		camera.call("set_distance", 1.03)


func _setup_environment() -> void:
	var env: Environment = ($WorldEnvironment as WorldEnvironment).environment
	if _is_compatibility_renderer:
		_setup_compatibility_environment(env)
	elif _is_mobile_renderer:
		env.ssao_enabled = false
		env.tonemap_exposure = 1.15
		env.glow_intensity = 0.14
		env.adjustment_saturation = 1.05
		env.adjustment_contrast = 1.03
	else:
		env.ssao_enabled = true
		env.ssao_radius = 0.5
		env.ssao_intensity = 1.0
		env.ssao_power = 1.1
		env.ssao_detail = 0.8
		env.ssao_horizon = 0.06
		env.ssao_sharpness = 0.95
		env.ssao_light_affect = 0.05


## Web/Compatibility 没有可靠的天光背景，地面铺满整个画面并改成不受光的
## 暖米色，配合桌面端同方向的柔光，避免 Web 端被灯光打成死白。
func _setup_compatibility_environment(env: Environment) -> void:
	env.ssao_enabled = false
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.960, 0.910, 0.830)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1.0, 0.96, 0.90)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.8
	env.glow_enabled = false
	env.adjustment_saturation = 0.95
	env.adjustment_contrast = 0.98
	env.adjustment_brightness = 1.0

	# Compatibility 的直射光偏硬，稍微降低强度并加暖，
	# 保留桌面端柔和的明暗关系和木纹细节。
	var sun := get_node_or_null("Sun") as DirectionalLight3D
	if sun != null:
		sun.light_color = Color(1.0, 0.90, 0.80)
		sun.light_energy = 0.8

	# Compatibility 的天空背景不可靠，用放大的不受光地面铺满背景。
	var ground := get_node_or_null("Ground") as MeshInstance3D
	if ground != null:
		if ground.mesh is PlaneMesh:
			(ground.mesh as PlaneMesh).size = Vector2(40.0, 40.0)
		var ground_mat := StandardMaterial3D.new()
		ground_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ground_mat.albedo_color = Color(0.92, 0.86, 0.78)
		ground.material_override = ground_mat
	_add_compatibility_board_shadow()


## 地面改为不受光材质后补一层柔和投影，保留桌面端的落桌感。
func _add_compatibility_board_shadow() -> void:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(0.24, 0.18, 0.12, 0.22))
	gradient.set_color(1, Color(0.24, 0.18, 0.12, 0.0))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 128
	texture.height = 128

	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_texture = texture
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED

	var plane := PlaneMesh.new()
	plane.size = Vector2(0.66, 0.66)

	var shadow := MeshInstance3D.new()
	shadow.name = "CompatibilityBoardShadow"
	shadow.mesh = plane
	shadow.material_override = material
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shadow.position = Vector3(0.0, -0.018, 0.0)
	add_child(shadow)


## 棋子/阴影/高亮是重复内容，按固定数量建池；场景里只放三个空容器。
func _setup_pools() -> void:
	_all_pieces.clear()
	for color in PIECE_COLORS:
		_piece_pools[color].clear()
		for i in range(PIECES_PER_COLOR):
			var node := (PIECE_SCENES[color] as PackedScene).instantiate() as Node3D
			node.name = "%s%d" % [color, i + 1]
			node.visible = false
			pieces_root.add_child(node)
			_piece_pools[color].append(node)
			_all_pieces.append(node)

	_build_shadow_resources()
	_shadow_pool.clear()
	for i in range(SHADOW_POOL_SIZE):
		var shadow := MeshInstance3D.new()
		shadow.name = "S%d" % (i + 1)
		shadow.mesh = _shadow_mesh
		shadow.material_override = _shadow_material
		shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if _is_compatibility_renderer:
			# Compatibility 不渲染桌面端那样的软阴影，用稍大的伪阴影补上。
			shadow.scale = Vector3(1.4, 1.4, 1.4)
		shadow.visible = false
		shadows_root.add_child(shadow)
		_shadow_pool.append(shadow)

	_highlight_pool.clear()
	for i in range(HIGHLIGHT_POOL_SIZE):
		var ghost := (GHOST_SCENE as PackedScene).instantiate() as Node3D
		ghost.name = "H%d" % (i + 1)
		ghost.visible = false
		highlights_root.add_child(ghost)
		_highlight_pool.append(ghost)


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


# ---------------------------------------------------------------- 棋子显示

## 按棋盘数组重建全部棋子（用于开局、复盘跳转、继续对局）。
func sync_pieces(board: Array) -> void:
	reset_visual()
	for node in _all_pieces:
		node.visible = false
	_clear_shadows()
	piece_nodes.clear()
	var next := {"R": 0, "G": 0, "B": 0, "Y": 0}
	for index in range(board.size()):
		var color := str(board[index])
		if not _piece_pools.has(color):
			continue
		var pool: Array = _piece_pools[color]
		var slot: int = int(next[color])
		if slot >= pool.size():
			continue
		var node: Node3D = pool[slot]
		next[color] = slot + 1
		node.visible = true
		node.position = grid_to_world(index)
		piece_nodes[index] = node
		_assign_shadow(index)


func _assign_shadow(index: int) -> void:
	if not _is_mobile_renderer and not _is_compatibility_renderer:
		return
	for shadow in _shadow_pool:
		if shadow.visible:
			continue
		shadow.visible = true
		shadow.position = _shadow_position(index)
		shadow_nodes[index] = shadow
		return


func _shadow_position(index: int) -> Vector3:
	var base := grid_to_world(index)
	if _is_compatibility_renderer:
		# 伪阴影稍微朝画面左下偏移，模拟桌面端阳光投下的软阴影。
		return base + Vector3(-0.009, 0.003, 0.009)
	return base + Vector3(0.0, 0.0007, 0.0)


func _clear_shadows() -> void:
	for tween in _shadow_tweens.values():
		if tween != null and tween.is_valid():
			tween.kill()
	_shadow_tweens.clear()
	for shadow in _shadow_pool:
		shadow.visible = false
	shadow_nodes.clear()


func _remove_shadow(index: int) -> void:
	_kill_shadow_tween(index)
	var node: Node3D = shadow_nodes.get(index, null) as Node3D
	if node != null:
		node.visible = false
	shadow_nodes.erase(index)


func _move_shadow(from_index: int, to_index: int) -> void:
	var node: Node3D = shadow_nodes.get(from_index, null) as Node3D
	if node == null:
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


## 清理所有补间与高亮（不隐藏棋子）。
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
			captured.visible = false
		_remove_shadow(to_index)

	piece_nodes.erase(from_index)
	_kill_piece_tween(from_index)
	_move_shadow(from_index, to_index)
	if moving_node != null:
		piece_nodes[to_index] = moving_node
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
	var slot := 0
	for action in actions:
		if slot >= _highlight_pool.size():
			break
		var ghost: Node3D = _highlight_pool[slot]
		slot += 1
		var base := grid_to_world(int(action["to"]))
		if str(action["type"]) == "attack":
			ghost.position = base
			ghost.scale = Vector3(1.16, 1.16, 1.16)
			_apply_material_override(ghost, _mat_attack)
		else:
			ghost.position = base + Vector3(0.0, 0.0015, 0.0)
			ghost.scale = Vector3.ONE
			_apply_material_override(ghost, _mat_move)
		ghost.visible = true
		_highlights.append(ghost)


func clear_highlights() -> void:
	for ghost in _highlights:
		if is_instance_valid(ghost):
			ghost.visible = false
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
