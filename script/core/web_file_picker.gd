extends Node

## Web 平台的文件选择器。
## 浏览器没有系统文件对话框，这里把一个透明的 <input type="file"> 直接盖在
## Godot 的“导入”按钮上。点击由浏览器自己收到，iOS/Android 才会把它当成
## 真实用户操作并弹出系统文件选择器（用 GDScript 调 input.click() 可能被拦截）。
## 选中后通过 file_selected 把文件名和内容交回 GDScript。

signal file_selected(file_name: String, text: String)

var target: Control = null

var _callback = null
var _enabled: bool = false
var _dom_visible: bool = false
var _last_rect: Rect2 = Rect2()
var _last_view: Vector2 = Vector2.ZERO


func _ready() -> void:
	set_process(false)


## 把文件输入框绑定到某个按钮上，之后每一帧跟随按钮的位置和大小。
func bind(control: Control, accept: String = ".4cc,.txt") -> void:
	if not OS.has_feature("web"):
		return
	target = control
	_ensure_input()
	_apply_accept(accept)
	_enabled = true
	_last_rect = Rect2()
	set_process(true)


## 弹窗等界面盖住按钮时临时关闭输入框，避免点到弹窗后面仍弹出文件选择器。
func set_enabled(enabled: bool) -> void:
	if not OS.has_feature("web"):
		return
	enabled = enabled and target != null
	if enabled == _enabled:
		return
	_enabled = enabled
	_last_rect = Rect2()
	if not enabled:
		_set_dom_visible(false)


## 兜底入口：没有绑定按钮时也可以直接尝试打开（部分浏览器允许）。
func open(accept: String = ".4cc,.txt") -> void:
	if not OS.has_feature("web"):
		return
	_ensure_input()
	_apply_accept(accept)
	JavaScriptBridge.eval("""
		(function() {
			var input = window.fcc_file_input;
			if (!input) { return; }
			input.value = '';
			try { input.click(); } catch (e) {}
		})();
	""", true)


func _process(_delta: float) -> void:
	if not OS.has_feature("web"):
		return
	if target == null or not is_instance_valid(target) or not target.is_visible_in_tree() or not _enabled:
		_set_dom_visible(false)
		return

	var rect := target.get_global_rect()
	var view := get_viewport().get_visible_rect().size
	if rect == _last_rect and view == _last_view:
		return
	_last_rect = rect
	_last_view = view
	_place_input(rect, view)
	_set_dom_visible(true)


func _exit_tree() -> void:
	if not OS.has_feature("web"):
		return
	# 保留 DOM 节点供下一个页面复用，只隐藏并清空选择，避免和新建的输入框抢回调。
	JavaScriptBridge.eval("""
		(function() {
			var input = window.fcc_file_input;
			if (!input) { return; }
			input.style.display = 'none';
			input.value = '';
		})();
	""", true)
	_set_dom_visible(false)


func _ensure_input() -> void:
	if _callback == null:
		_callback = JavaScriptBridge.create_callback(_on_file_picked)
		var window = JavaScriptBridge.get_interface("window")
		window.fcc_file_picked = _callback

	JavaScriptBridge.eval("""
		(function() {
			if (window.fcc_file_input) { return; }
			var input = document.createElement('input');
			input.type = 'file';
			input.id = 'fcc-file-input';
			input.style.position = 'fixed';
			input.style.left = '0px';
			input.style.top = '0px';
			input.style.width = '1px';
			input.style.height = '1px';
			input.style.opacity = '0';
			input.style.zIndex = '2147483647';
			input.style.display = 'none';
			input.style.border = '0';
			input.style.padding = '0';
			input.style.margin = '0';
			input.style.background = 'transparent';
			input.style.fontSize = '16px';
			input.style.boxSizing = 'border-box';
			input.style.cursor = 'pointer';
			input.setAttribute('aria-hidden', 'true');
			input.addEventListener('change', function() {
				var file = input.files && input.files[0];
				if (!file) { input.value = ''; return; }
				var reader = new FileReader();
				reader.onload = function() {
					if (window.fcc_file_picked) {
						window.fcc_file_picked(file.name, String(reader.result));
					}
					input.value = '';
				};
				reader.onerror = function() {
					if (window.fcc_file_picked) {
						window.fcc_file_picked(file.name, '');
					}
					input.value = '';
				};
				reader.readAsText(file, 'utf-8');
			});
			input.addEventListener('cancel', function() { input.value = ''; });
			document.body.appendChild(input);
			window.fcc_file_input = input;
		})();
	""", true)


func _apply_accept(accept: String) -> void:
	var accept_json := JSON.stringify(accept)
	JavaScriptBridge.eval("""
		(function(accept) {
			var input = window.fcc_file_input;
			if (!input) { return; }
			// iOS/Android 对未知扩展名的 accept 过滤可能让 .4cc 不可选；
			// 移动端不限制类型，内容交给 GDScript 校验。
			var ua = navigator.userAgent || '';
			input.accept = /iPad|iPhone|iPod|Android/i.test(ua) ? '' : accept;
		})(%s);
	""" % accept_json, true)


func _place_input(rect: Rect2, view: Vector2) -> void:
	JavaScriptBridge.eval("""
		(function(x, y, w, h, vw, vh) {
			var input = window.fcc_file_input;
			var canvas = document.querySelector('canvas');
			if (!input || !canvas) { return; }
			var cr = canvas.getBoundingClientRect();
			if (vw <= 0 || vh <= 0 || cr.width <= 0 || cr.height <= 0) { return; }
			var sx = cr.width / vw;
			var sy = cr.height / vh;
			var cw = w * sx;
			var ch = h * sy;
			// 保证至少 44px 的触控高度，手机上更好点。
			var pad_x = Math.max(0, (44 - cw) / 2);
			var pad_y = Math.max(0, (44 - ch) / 2);
			input.style.left = (cr.left + x * sx - pad_x) + 'px';
			input.style.top = (cr.top + y * sy - pad_y) + 'px';
			input.style.width = (cw + pad_x * 2) + 'px';
			input.style.height = (ch + pad_y * 2) + 'px';
		})(%f, %f, %f, %f, %f, %f);
	""" % [rect.position.x, rect.position.y, rect.size.x, rect.size.y, view.x, view.y], true)


func _set_dom_visible(value: bool) -> void:
	if value == _dom_visible:
		return
	_dom_visible = value
	JavaScriptBridge.eval("""
		(function(show) {
			var input = window.fcc_file_input;
			if (!input) { return; }
			input.style.display = show ? 'block' : 'none';
		})(%s);
	""" % ("true" if value else "false"), true)


func _on_file_picked(args: Array) -> void:
	if not is_inside_tree():
		return
	var file_name := str(args[0]) if args.size() > 0 else "import.4cc"
	var text := str(args[1]) if args.size() > 1 else ""
	file_selected.emit(file_name, text)
