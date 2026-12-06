extends Node

## Web 平台的文件选择器。
## 浏览器没有系统文件对话框，这里用隐藏的 <input type="file"> 选择文本文件，
## 读取完成后通过 file_selected 把文件名和内容交回 GDScript。

signal file_selected(file_name: String, text: String)

var _callback = null


func open(accept: String = ".4cc,.txt") -> void:
	if not OS.has_feature("web"):
		return
	if _callback == null:
		_callback = JavaScriptBridge.create_callback(_on_file_picked)
		var window = JavaScriptBridge.get_interface("window")
		window.fcc_file_picked = _callback

	var accept_json := JSON.stringify(accept)
	JavaScriptBridge.eval("""
		(function(accept) {
			var input = document.createElement('input');
			input.type = 'file';
			input.accept = accept;
			input.style.display = 'none';
			document.body.appendChild(input);
			input.addEventListener('change', function() {
				var file = input.files && input.files[0];
				if (!file) {
					document.body.removeChild(input);
					return;
				}
				var reader = new FileReader();
				reader.onload = function() {
					window.fcc_file_picked(file.name, String(reader.result));
					document.body.removeChild(input);
				};
				reader.onerror = function() {
					window.fcc_file_picked(file.name, '');
					document.body.removeChild(input);
				};
				reader.readAsText(file, 'utf-8');
			});
			input.click();
		})(%s);
	""" % accept_json, true)


func _on_file_picked(args: Array) -> void:
	var file_name := str(args[0]) if args.size() > 0 else "import.4cc"
	var text := str(args[1]) if args.size() > 1 else ""
	file_selected.emit(file_name, text)
