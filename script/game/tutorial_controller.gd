extends Node

## 新手教程控制：走 → 跳 → 攻 → 小残局 → 双人简单 AI。
## 每个阶段使用 tutorial_stages.gd 的特殊局面；不预选棋子，由玩家自己点击。
## 走 / 跳 / 攻分别重复 3 / 2 / 2 次，让玩家适应；完成后交接到正常的人机对局。

const TutorialStages = preload("res://script/core/tutorial_stages.gd")

var _view
var _hud
var _game
var _panel
var _step_label: Label
var _action_button: Button

var _stage: int = -1
var _expected: String = ""
var _hint_text: String = ""
var _practice_done: int = 0
var _practice_target: int = 1
var _active: bool = false
var _completed: bool = false
var _busy: bool = false


func setup(view, hud, game, panel) -> void:
	_view = view
	_hud = hud
	_game = game
	_panel = panel
	_step_label = panel.get_node("Step") as Label
	_action_button = panel.get_node("Action") as Button
	_action_button.pressed.connect(_on_action_pressed)
	_game.action_applied.connect(_on_action_applied)
	_hud.hint.add_theme_font_size_override("font_size", 30)

	if OS.has_feature("mobile"):
		_step_label.offset_left += 20.0
		_step_label.offset_right += 20.0
		_action_button.offset_left -= 20.0
		_action_button.offset_right -= 20.0
		_action_button.offset_top -= 20.0
		_action_button.offset_bottom -= 20.0

	_action_button.hide()
	_panel.hide()


func start() -> void:
	_active = true
	_completed = false
	_practice_done = 0
	_panel.show()
	_load_stage(0, 0)


func _load_stage(index: int, done: int = 0) -> void:
	if not _active:
		return
	var data: Dictionary = TutorialStages.build(index)
	_stage = index
	_expected = str(data.get("expected", ""))
	_hint_text = str(data.get("hint", ""))
	_practice_target = maxi(1, int(data.get("practice", 1)))
	_practice_done = clampi(done, 0, _practice_target)
	_busy = false

	_game.start_from_state(data["state"], "pair", false, 0, "新手教程")
	_game._reset_selection()
	_hud.set_save_visible(false)
	_hud.set_hint(_hint_text)
	var stage_name := str(data.get("name", TutorialStages.action_name(_expected)))
	var attempt := mini(_practice_done + 1, _practice_target)
	_step_label.text = "第 %d / %d 步 · %s %d/%d" % [
		index + 1, TutorialStages.STAGE_COUNT,
		stage_name, attempt, _practice_target]
	_action_button.hide()


func _on_action_applied(action: Dictionary, _result: Dictionary) -> void:
	if not _active or _busy:
		return

	if str(action.get("type", "")) != _expected:
		_retry_stage()
		return

	# 小残局必须走出获胜的一手，否则重试本阶段。
	if _stage >= TutorialStages.STAGE_COUNT - 1:
		if not bool(_game.rules.check_result().get("over", false)):
			_retry_stage()
			return

	_busy = true
	_practice_done += 1
	_advance_after_success()


func _advance_after_success() -> void:
	var done := _practice_done
	var target := _practice_target
	var stage := _stage
	if done < target:
		_hud.set_hint("很好！再来一次（%d / %d）。" % [done + 1, target])
	else:
		_hud.set_hint("很好！完成这一步。")

	await get_tree().create_timer(0.75).timeout
	if not is_inside_tree() or not _active or _stage != stage:
		return

	if done < target:
		_load_stage(stage, done)
	elif stage < TutorialStages.STAGE_COUNT - 1:
		_load_stage(stage + 1, 0)
	else:
		_show_completion()


func _retry_stage() -> void:
	_busy = true
	var retry_stage := _stage
	var retry_done := _practice_done
	_hud.set_hint("这一步不是「%s」，再试一次。" % TutorialStages.action_name(_expected))
	await get_tree().create_timer(1.2).timeout
	if not is_inside_tree() or not _active or _stage != retry_stage:
		return
	_load_stage(retry_stage, retry_done)


func _show_completion() -> void:
	if not _active:
		return
	_completed = true
	_busy = false
	_hud.set_hint("教程完成！\n你已学会走、跳、攻和胜负判定。\n接下来和「简单」AI 下完一局双人棋。\n点右下角「开始实战」。")
	_step_label.text = "教程完成"
	_action_button.text = "开始实战"
	_action_button.disabled = false
	_action_button.show()


func _on_action_pressed() -> void:
	if not _active or not _completed:
		return
	_start_ai_game()


## 完成教程后，进入双人模式 + 简单 AI。
func _start_ai_game() -> void:
	_active = false
	_completed = false
	_busy = false
	_panel.hide()
	_hud.set_hint("")
	_hud.set_save_visible(true)

	Global.game_mode = "pair"
	Global.is_ai_open = true
	Global.ai_level = 2
	Global.replay_record = {}
	Global.endgame_start = {}
	Global.tutorial_mode = false
	_game.start_normal()
