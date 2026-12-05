extends "res://script/ui/ui_animation.gd"

const Quality = preload("res://script/core/quality.gd")

@onready var full_screen_open: TextureButton = $Window/FullScreenOpen
@onready var music_open: TextureButton = $Window/MusicOpen
@onready var sfx_open: TextureButton = $Window/SfxOpen
@onready var quality_button: Button = $Window/Quality
@onready var _audio: Node = get_node_or_null("/root/Audio")

var is_full_screen: bool = false


func _ready() -> void:
	var viewport_size = get_viewport_rect().size
	initial()
	ready_animation($Window, $Window.position, 0.8, 0)
	nodes_ready_animation(Vector2(0, viewport_size.y / 2), 0.8, 0.02, $Window)

	is_full_screen = DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	_apply_full_screen(is_full_screen, false)
	_refresh_audio_buttons()
	_refresh_quality_text()
	Quality.apply(Global.quality)


func _on_back() -> void:
	get_tree().change_scene_to_file("res://scene/menu.tscn")


func _on_music_open() -> void:
	if _audio == null:
		return
	_audio.set_music_enabled(not _audio.is_music_enabled())
	_refresh_audio_buttons()


func _on_sfx_open() -> void:
	if _audio == null:
		return
	_audio.set_sfx_enabled(not _audio.is_sfx_enabled())
	_refresh_audio_buttons()


func _refresh_audio_buttons() -> void:
	var music_on := true
	var sfx_on := true
	if _audio != null:
		music_on = _audio.is_music_enabled()
		sfx_on = _audio.is_sfx_enabled()
	music_open.texture_normal = load("res://assets/button/" + str(music_on) + ".png")
	sfx_open.texture_normal = load("res://assets/button/" + str(sfx_on) + ".png")


func _on_quality() -> void:
	var levels: Array = Global.QUALITY_LEVELS
	var index: int = levels.find(Global.quality)
	Global.quality = str(levels[(index + 1) % levels.size()])
	_refresh_quality_text()
	Global.save_settings()
	Quality.apply(Global.quality)


func _refresh_quality_text() -> void:
	quality_button.text = "画质：" + str(Global.QUALITY_NAMES.get(Global.quality, "中"))


func _on_full_screen_open() -> void:
	_apply_full_screen(not is_full_screen, true)


func _apply_full_screen(value: bool, persist: bool) -> void:
	is_full_screen = value
	Global.fullscreen = value
	full_screen_open.texture_normal = load("res://assets/button/" + str(is_full_screen) + ".png")
	if Global.os_name == "Windows":
		if is_full_screen:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		else:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	if persist:
		Global.save_settings()
