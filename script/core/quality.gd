extends RefCounted

## 画质档位：只调整运行时渲染开销，不改棋盘规则。
## 低档给网页/低端设备，高档保留阴影和辉光。

static func apply(level: String, scene: Node = null) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	var root := tree.root
	var compatibility := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	# Compatibility 不支持 FXAA，但能开 MSAA；棋局负载很小，
	# Web 端也用 MSAA 让棋子边缘和桌面端一样柔和。

	match level:
		"low":
			# 低画质关闭 MSAA，靠稍高的内部分辨率避免网页画面过糊。
			root.scaling_3d_scale = 0.80 if compatibility else 0.70
			root.msaa_3d = Viewport.MSAA_DISABLED
			root.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
		"high":
			root.scaling_3d_scale = 1.0
			root.msaa_3d = Viewport.MSAA_4X
			root.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED if compatibility else Viewport.SCREEN_SPACE_AA_FXAA
		_:
			root.scaling_3d_scale = 0.95 if compatibility else 0.85
			root.msaa_3d = Viewport.MSAA_4X if compatibility else Viewport.MSAA_2X
			root.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED if compatibility else Viewport.SCREEN_SPACE_AA_FXAA

	if scene == null:
		scene = tree.current_scene
	if scene != null:
		_apply_scene(scene, level)


static func _apply_scene(node: Node, level: String) -> void:
	if node is WorldEnvironment:
		var env: Environment = node.environment
		if env != null:
			var compatibility := RenderingServer.get_current_rendering_method() == "gl_compatibility"
			env.glow_enabled = level != "low" and not compatibility
			env.glow_intensity = 0.12 if level == "high" else 0.08
			# Compatibility 渲染器没有桌面后期，保留色彩校正防止画面发淡。
			env.adjustment_enabled = level != "low" or compatibility
	elif node is DirectionalLight3D:
		node.shadow_enabled = level != "low"
		if level == "high":
			node.directional_shadow_max_distance = 2.5
		elif level == "medium":
			node.directional_shadow_max_distance = 2.0
		else:
			node.directional_shadow_max_distance = 1.5

	for child in node.get_children():
		_apply_scene(child, level)
