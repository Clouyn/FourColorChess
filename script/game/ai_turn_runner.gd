extends Node

## 后台线程 AI 思考器：主线程不冻结，支持取消与安全收尾。
## 只负责“算出一个着法”，不处理回合、UI 或落子。

const AiEngine = preload("res://script/core/ai_engine.gd")

var _thread: Thread = null
var _cancel_mutex := Mutex.new()
var _cancel_requested := false


## 在后台线程思考；返回 {"from","to","type"}，无着法返回 {}。
func think(state, depth: int, time_ms: int) -> Dictionary:
	var state_copy = state.clone()
	var cancel_check := func() -> bool:
		_cancel_mutex.lock()
		var cancelled := _cancel_requested
		_cancel_mutex.unlock()
		return cancelled

	var worker := func():
		var ai = AiEngine.new()
		return ai.choose_action(state_copy, depth, time_ms, cancel_check)

	var thread := Thread.new()
	_thread = thread
	var err := thread.start(worker)
	if err != OK:
		_thread = null
		# 线程启动失败时退回主线程同步计算。
		return AiEngine.new().choose_action(state, depth, time_ms, cancel_check)

	while _thread != null and _thread.is_alive():
		await get_tree().process_frame

	if _thread == null:
		return {}

	var result: Variant = _thread.wait_to_finish()
	_thread = null
	if result is Dictionary:
		return result
	return {}


func reset_cancel() -> void:
	_cancel_mutex.lock()
	_cancel_requested = false
	_cancel_mutex.unlock()


func cancel() -> void:
	_cancel_mutex.lock()
	_cancel_requested = true
	_cancel_mutex.unlock()


func is_running() -> bool:
	return _thread != null and _thread.is_alive()


func shutdown() -> void:
	cancel()
	if _thread != null:
		if _thread.is_started():
			_thread.wait_to_finish()
		_thread = null


func _exit_tree() -> void:
	shutdown()
