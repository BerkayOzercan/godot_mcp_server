## GodotMCP - WebSocket Server Plugin
## Drop this addon into your project, enable it in Project > Project Settings > Plugins
## It listens on port 9080 for commands from the Python MCP server.

@tool
extends EditorPlugin

const PORT := 9080

var _server: TCPServer
var _peer: StreamPeerTCP
var _ws: WebSocketPeer
var _log_buffer: Array[String] = []
var _error_buffer: Array[String] = []
const MAX_LOG := 500

func _enter_tree() -> void:
	_server = TCPServer.new()
	var err := _server.listen(PORT)
	if err != OK:
		push_error("GodotMCP: Failed to listen on port %d (err %d)" % [PORT, err])
		return
	print("GodotMCP: Listening on ws://localhost:%d" % PORT)
	# Hook into editor output
	get_editor_interface().get_base_control().connect("gui_input", _noop)


func _exit_tree() -> void:
	if _server:
		_server.stop()
	if _ws:
		_ws.close()


func _process(_delta: float) -> void:
	# Accept new TCP connection
	if _server and _server.is_connection_available():
		var tcp := _server.take_connection()
		_ws = WebSocketPeer.new()
		_ws.accept_stream(tcp)

	if not _ws:
		return

	_ws.poll()
	var state := _ws.get_ready_state()

	if state == WebSocketPeer.STATE_OPEN:
		while _ws.get_available_packet_count() > 0:
			var raw := _ws.get_packet().get_string_from_utf8()
			_handle(raw)
	elif state == WebSocketPeer.STATE_CLOSED:
		_ws = null


func _noop(_ev) -> void:
	pass


# ── Dispatcher ────────────────────────────────────────────────────────────────

func _handle(raw: String) -> void:
	var data: Dictionary = JSON.parse_string(raw)
	if data == null:
		_reply_error("Invalid JSON")
		return

	var cmd: String = data.get("command", "")
	var params: Dictionary = data.get("params", {})

	match cmd:
		"ping":                   _reply_ok("pong")
		"get_project_info":       _cmd_get_project_info()
		"list_files":             _cmd_list_files(params)
		"get_scene_tree":         _cmd_get_scene_tree()
		"open_scene":             _cmd_open_scene(params)
		"save_scene":             _cmd_save_scene()
		"create_scene":           _cmd_create_scene(params)
		"add_node":               _cmd_add_node(params)
		"remove_node":            _cmd_remove_node(params)
		"get_node_properties":    _cmd_get_node_properties(params)
		"set_node_property":      _cmd_set_node_property(params)
		"call_node_method":       _cmd_call_node_method(params)
		"get_node_signals":       _cmd_get_node_signals(params)
		"connect_signal":         _cmd_connect_signal(params)
		"read_script":            _cmd_read_script(params)
		"write_script":           _cmd_write_script(params)
		"attach_script":          _cmd_attach_script(params)
		"execute_gdscript":       _cmd_execute_gdscript(params)
		"run_project":            _cmd_run_project()
		"stop_project":           _cmd_stop_project()
		"get_debug_output":       _cmd_get_debug_output(params)
		"get_errors":             _cmd_get_errors()
		"get_resource":           _cmd_get_resource(params)
		"set_resource_property":  _cmd_set_resource_property(params)
		"take_screenshot":        _cmd_take_screenshot()
		"get_godot_version":      _cmd_get_godot_version()
		"reload_project":         _cmd_reload_project()
		"select_node":            _cmd_select_node(params)
		_:
			_reply_error("Unknown command: %s" % cmd)


# ── Reply helpers ─────────────────────────────────────────────────────────────

func _reply_ok(result) -> void:
	var out := JSON.stringify({"status": "ok", "result": result})
	_ws.send_text(out)


func _reply_error(msg: String) -> void:
	var out := JSON.stringify({"status": "error", "message": msg})
	_ws.send_text(out)


# ── Command implementations ───────────────────────────────────────────────────

func _cmd_get_project_info() -> void:
	var cfg := ConfigFile.new()
	cfg.load("res://project.godot")
	_reply_ok({
		"name": cfg.get_value("application", "config/name", "Unknown"),
		"godot_version": Engine.get_version_info(),
		"main_scene": cfg.get_value("application", "run/main_scene", ""),
	})


func _cmd_list_files(p: Dictionary) -> void:
	var base: String = p.get("path", "res://")
	var ext: String = p.get("extension", "")
	var results: Array[String] = []
	_walk_dir(base, ext, results)
	_reply_ok(results)


func _walk_dir(path: String, ext: String, out: Array[String]) -> void:
	var dir := DirAccess.open(path)
	if not dir:
		return
	dir.list_dir_begin()
	var f := dir.get_next()
	while f != "":
		if not f.begins_with("."):
			var full := path.path_join(f)
			if dir.current_is_dir():
				_walk_dir(full, ext, out)
			elif ext == "" or f.ends_with(ext):
				out.append(full)
		f = dir.get_next()


func _cmd_get_scene_tree() -> void:
	var root := get_editor_interface().get_edited_scene_root()
	if not root:
		_reply_error("No scene is open")
		return
	_reply_ok(_node_to_dict(root))


func _node_to_dict(node: Node) -> Dictionary:
	var children := []
	for c in node.get_children():
		children.append(_node_to_dict(c))
	return {
		"name": node.name,
		"type": node.get_class(),
		"path": str(node.get_path()),
		"children": children,
	}


func _cmd_open_scene(p: Dictionary) -> void:
	var path: String = p.get("path", "")
	if path == "":
		_reply_error("path is required")
		return
	get_editor_interface().open_scene_from_path(path)
	_reply_ok("Scene opened: %s" % path)


func _cmd_save_scene() -> void:
	get_editor_interface().save_scene()
	_reply_ok("Scene saved")


func _cmd_create_scene(p: Dictionary) -> void:
	var path: String = p.get("path", "")
	var root_type: String = p.get("root_type", "Node3D")
	if path == "":
		_reply_error("path is required")
		return
	var root := ClassDB.instantiate(root_type)
	if not root:
		_reply_error("Unknown node type: %s" % root_type)
		return
	root.name = path.get_file().get_basename()
	var packed := PackedScene.new()
	packed.pack(root)
	ResourceSaver.save(packed, path)
	root.free()
	_reply_ok("Scene created: %s" % path)


func _cmd_add_node(p: Dictionary) -> void:
	var root := get_editor_interface().get_edited_scene_root()
	if not root:
		_reply_error("No scene is open")
		return
	var parent: Node = root.get_node_or_null(p.get("parent_path", "."))
	if not parent:
		_reply_error("Parent node not found: %s" % p.get("parent_path", ""))
		return
	var new_node: Node = ClassDB.instantiate(p.get("node_type", "Node"))
	if not new_node:
		_reply_error("Unknown type: %s" % p.get("node_type", ""))
		return
	new_node.name = p.get("node_name", "NewNode")
	parent.add_child(new_node)
	new_node.owner = root
	_reply_ok("Added %s to %s" % [new_node.name, str(parent.get_path())])


func _cmd_remove_node(p: Dictionary) -> void:
	var root := get_editor_interface().get_edited_scene_root()
	if not root:
		_reply_error("No scene is open")
		return
	var node: Node = root.get_node_or_null(p.get("node_path", ""))
	if not node:
		_reply_error("Node not found")
		return
	node.queue_free()
	_reply_ok("Node removed")


func _cmd_get_node_properties(p: Dictionary) -> void:
	var root := get_editor_interface().get_edited_scene_root()
	if not root:
		_reply_error("No scene is open")
		return
	var node: Node = root.get_node_or_null(p.get("node_path", ""))
	if not node:
		_reply_error("Node not found")
		return
	var props := {}
	for prop in node.get_property_list():
		if prop["usage"] & PROPERTY_USAGE_EDITOR:
			var val = node.get(prop["name"])
			props[prop["name"]] = str(val)
	_reply_ok(props)


func _cmd_set_node_property(p: Dictionary) -> void:
	var root := get_editor_interface().get_edited_scene_root()
	if not root:
		_reply_error("No scene is open")
		return
	var node: Node = root.get_node_or_null(p.get("node_path", ""))
	if not node:
		_reply_error("Node not found")
		return
	node.set(p.get("property", ""), p.get("value"))
	_reply_ok("Property set")


func _cmd_call_node_method(p: Dictionary) -> void:
	var root := get_editor_interface().get_edited_scene_root()
	if not root:
		_reply_error("No scene is open")
		return
	var node: Node = root.get_node_or_null(p.get("node_path", ""))
	if not node:
		_reply_error("Node not found")
		return
	var args: Array = p.get("args", [])
	var result = node.callv(p.get("method", ""), args)
	_reply_ok(str(result))


func _cmd_get_node_signals(p: Dictionary) -> void:
	var root := get_editor_interface().get_edited_scene_root()
	if not root:
		_reply_error("No scene is open")
		return
	var node: Node = root.get_node_or_null(p.get("node_path", ""))
	if not node:
		_reply_error("Node not found")
		return
	var sigs := []
	for s in node.get_signal_list():
		sigs.append(s["name"])
	_reply_ok(sigs)


func _cmd_connect_signal(p: Dictionary) -> void:
	var root := get_editor_interface().get_edited_scene_root()
	if not root:
		_reply_error("No scene is open")
		return
	var from: Node = root.get_node_or_null(p.get("from_path", ""))
	var to: Node   = root.get_node_or_null(p.get("to_path", ""))
	if not from or not to:
		_reply_error("One or both nodes not found")
		return
	from.connect(p.get("signal_name", ""), Callable(to, p.get("method_name", "")))
	_reply_ok("Signal connected")


func _cmd_read_script(p: Dictionary) -> void:
	var path: String = p.get("path", "")
	var f := FileAccess.open(path, FileAccess.READ)
	if not f:
		_reply_error("Cannot open: %s" % path)
		return
	_reply_ok(f.get_as_text())


func _cmd_write_script(p: Dictionary) -> void:
	var path: String = p.get("path", "")
	var content: String = p.get("content", "")
	var f := FileAccess.open(path, FileAccess.WRITE)
	if not f:
		_reply_error("Cannot write: %s" % path)
		return
	f.store_string(content)
	_reply_ok("Script written: %s" % path)


func _cmd_attach_script(p: Dictionary) -> void:
	var root := get_editor_interface().get_edited_scene_root()
	if not root:
		_reply_error("No scene is open")
		return
	var node: Node = root.get_node_or_null(p.get("node_path", ""))
	if not node:
		_reply_error("Node not found")
		return
	var script: GDScript = load(p.get("script_path", ""))
	if not script:
		_reply_error("Script not found: %s" % p.get("script_path", ""))
		return
	node.set_script(script)
	_reply_ok("Script attached")


func _cmd_execute_gdscript(p: Dictionary) -> void:
	var code: String = p.get("code", "")
	var script := GDScript.new()
	script.source_code = "func _run():\n\t" + code.replace("\n", "\n\t")
	var err := script.reload()
	if err != OK:
		_reply_error("GDScript compile error (code %d)" % err)
		return
	var obj := RefCounted.new()
	obj.set_script(script)
	var result = obj._run() if obj.has_method("_run") else null
	_reply_ok(str(result))


func _cmd_run_project() -> void:
	get_editor_interface().play_main_scene()
	_reply_ok("Project running")


func _cmd_stop_project() -> void:
	get_editor_interface().stop_playing_scene()
	_reply_ok("Project stopped")


func _cmd_get_debug_output(p: Dictionary) -> void:
	var lines: int = p.get("lines", 50)
	var out := _log_buffer.slice(max(0, _log_buffer.size() - lines))
	_reply_ok(out)


func _cmd_get_errors() -> void:
	_reply_ok(_error_buffer.duplicate())


func _cmd_get_resource(p: Dictionary) -> void:
	var res = load(p.get("path", ""))
	if not res:
		_reply_error("Resource not found: %s" % p.get("path", ""))
		return
	var props := {}
	for prop in res.get_property_list():
		if prop["usage"] & PROPERTY_USAGE_EDITOR:
			props[prop["name"]] = str(res.get(prop["name"]))
	_reply_ok(props)


func _cmd_set_resource_property(p: Dictionary) -> void:
	var res = load(p.get("path", ""))
	if not res:
		_reply_error("Resource not found")
		return
	res.set(p.get("property", ""), p.get("value"))
	ResourceSaver.save(res, p.get("path", ""))
	_reply_ok("Resource property updated")


func _cmd_take_screenshot() -> void:
	var vp := get_editor_interface().get_editor_viewport_3d(0)
	if not vp:
		vp = get_editor_interface().get_base_control().get_viewport()
	var img := vp.get_texture().get_image()
	var path := "user://mcp_screenshot_%d.png" % Time.get_ticks_msec()
	img.save_png(path)
	_reply_ok({"saved_to": path, "note": "Find it in your OS user:// data folder"})


func _cmd_get_godot_version() -> void:
	_reply_ok(Engine.get_version_info())


func _cmd_reload_project() -> void:
	get_editor_interface().restart_editor(false)
	_reply_ok("Reloading project...")


func _cmd_select_node(p: Dictionary) -> void:
	var root := get_editor_interface().get_edited_scene_root()
	if not root:
		_reply_error("No scene is open")
		return
	var node: Node = root.get_node_or_null(p.get("node_path", ""))
	if not node:
		_reply_error("Node not found")
		return
	get_editor_interface().get_selection().clear()
	get_editor_interface().get_selection().add_node(node)
	_reply_ok("Node selected: %s" % p.get("node_path", ""))
