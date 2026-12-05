extends Node

## 背景音乐由项目作者选定；音效仍使用 FingerSnap。

const BGM: AudioStream = preload("res://assets/audio/bgm/Chores.ogg")
const SFX := {
	"move": preload("res://assets/audio/sfx/FingerSnap.ogg"),
	"jump": preload("res://assets/audio/sfx/FingerSnap.ogg"),
	"attack": preload("res://assets/audio/sfx/FingerSnap.ogg"),
}

const SFX_POOL_SIZE := 6
const BGM_VOLUME_DB := -14.0
const SFX_VOLUME_DB := -4.0

var _bgm: AudioStreamPlayer
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_cursor: int = 0
var _music_enabled: bool = true
var _sfx_enabled: bool = true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_apply_saved_settings()
	_setup_bgm()
	_setup_sfx()


func _apply_saved_settings() -> void:
	var global := get_node_or_null("/root/Global")
	if global != null:
		_music_enabled = bool(global.music_enabled)
		_sfx_enabled = bool(global.sfx_enabled)


func _persist_flags() -> void:
	var global := get_node_or_null("/root/Global")
	if global != null:
		global.music_enabled = _music_enabled
		global.sfx_enabled = _sfx_enabled
		global.save_settings()


func _setup_bgm() -> void:
	_bgm = AudioStreamPlayer.new()
	_bgm.name = "Bgm"
	_bgm.stream = BGM
	_bgm.volume_db = -40.0
	if _bgm.stream is AudioStreamOggVorbis:
		_bgm.stream.loop = true
	elif _bgm.stream is AudioStreamMP3:
		_bgm.stream.loop = true
	add_child(_bgm)
	if _music_enabled:
		_bgm.play()
		var tween := create_tween()
		tween.tween_property(_bgm, "volume_db", BGM_VOLUME_DB, 1.5)
	else:
		_bgm.volume_db = BGM_VOLUME_DB


func _setup_sfx() -> void:
	for i in range(SFX_POOL_SIZE):
		var player := AudioStreamPlayer.new()
		player.name = "Sfx%d" % i
		player.volume_db = SFX_VOLUME_DB
		add_child(player)
		_sfx_players.append(player)


func set_music_enabled(enabled: bool) -> void:
	_music_enabled = enabled
	_persist_flags()
	if _bgm == null:
		return
	if enabled:
		if not _bgm.playing:
			_bgm.play()
		_bgm.stream_paused = false
	else:
		_bgm.stream_paused = true


func is_music_enabled() -> bool:
	return _music_enabled


func set_sfx_enabled(enabled: bool) -> void:
	_sfx_enabled = enabled
	_persist_flags()
	if not enabled:
		for player in _sfx_players:
			player.stop()


func is_sfx_enabled() -> bool:
	return _sfx_enabled


func play_sfx(key: String) -> void:
	if not _sfx_enabled:
		return
	var stream = SFX.get(key)
	if stream == null or _sfx_players.is_empty():
		return
	var player := _sfx_players[_sfx_cursor]
	_sfx_cursor = (_sfx_cursor + 1) % _sfx_players.size()
	player.stream = stream
	player.play()
