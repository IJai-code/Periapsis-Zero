extends Node
## Verification capture: `godot --path game -- --shot out.png [--frames N]`
## renders N frames (default 120), saves the screen to out.png and quits.

var _path := ""
var _left := -1
var _at := -1.0
var _t := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shot")
	if i < 0 or i + 1 >= args.size():
		return
	_path = args[i + 1]
	process_priority = -100000
	_last = Node.new()
	_last.process_priority = 100000
	_last.set_script(_EndTimer)
	_last.set_meta("shot", self)
	add_child(_last)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	var f := args.find("--frames")
	_left = int(args[f + 1]) if f >= 0 and f + 1 < args.size() else 120
	# Or at a moment in time: `--at 7.5` (seconds of game time since start).
	var a := args.find("--at")
	if a >= 0 and a + 1 < args.size():
		_at = float(args[a + 1])
		_left = 1 << 30

var _frames := 0
## Every node's _process this frame, timed between this autoload (first:
## lowest priority number) and a node that runs last.
var _script_ms := 0.0
var _t0 := 0
var _last: Node
var _slow := 0
var _worst := 0.0

func _process(_dt: float) -> void:
	if _left < 0:
		return
	_t0 = Time.get_ticks_usec()
	_t += _dt
	# Frame times after the first two seconds (loading is not lag).
	if _t > 2.0:
		_frames += 1
		_worst = maxf(_worst, _dt)
		if _dt > 1.0 / 40.0:
			_slow += 1
	if _at >= 0.0 and _t >= _at:
		_left = 1
	_left -= 1
	if _left == 0:
		_left = -1
		# Headless (the check suite): nothing is drawn, so nothing to wait
		# for and nothing to save.
		var drawn := DisplayServer.get_name() != "headless"
		if drawn:
			await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image() if drawn else null
		if img:
			img.save_png(_path)
		Report.line("shot: " + _path + ("" if img else " (headless, not drawn)"))
		if "--texcensus" in OS.get_cmdline_user_args():
			_texcensus()
		if "--proccensus" in OS.get_cmdline_user_args():
			_proccensus()
		if _frames > 0:
			var vp := get_viewport().get_viewport_rid()
			Report.line("RENDER cpu %.1f ms, gpu %.1f ms; scripts %.1f ms (process callbacks), physics %.1f ms" % [
				RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu(),
				RenderingServer.viewport_get_measured_render_time_gpu(vp), _script_ms, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0])
			Report.line("FPS avg %.0f, worst frame %.0f ms, %d of %d frames slower than 40 fps" % [_frames / maxf(_t - 2.0, 0.01), _worst * 1000.0, _slow, _frames])
			Report.line("PERF process %.1f ms, physics %.1f ms, %d draw calls, %d k primitives, 3D scale %.2f" % [
				Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
				Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000,
				get_viewport().scaling_3d_scale])
		Report.finish(get_tree())

func _end_of_process() -> void:
	if _t > 2.0:
		_script_ms = lerpf(_script_ms, (Time.get_ticks_usec() - _t0) / 1000.0, 0.05)

const _EndTimer := preload("res://scripts/tools/shot_end.gd")

## `--texcensus`: every texture the scene holds, by what it would take in a
## browser's video memory (WebGL keeps a lossy WebP as plain RGBA, with mips).
func _texcensus() -> void:
	var seen := {}
	var stack: Array[Node] = [get_tree().root]
	var add := func(t: Variant, where: String) -> void:
		if t is Texture2D and not seen.has(t):
			seen[t] = where
	var from_mat := func(m: Material, where: String) -> void:
		if m is BaseMaterial3D:
			for p in ["albedo_texture", "normal_texture", "roughness_texture", "metallic_texture", "emission_texture", "ao_texture", "orm_texture", "detail_albedo", "detail_normal", "heightmap_texture"]:
				add.call(m.get(p), where)
		elif m is ShaderMaterial:
			for u in (m as ShaderMaterial).shader.get_shader_uniform_list() if (m as ShaderMaterial).shader else []:
				var v: Variant = (m as ShaderMaterial).get_shader_parameter(u.name)
				add.call(v, where)
				if v is Texture2DArray or v is Cubemap:
					seen[v] = where
	while stack:
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children(true))
		var where := str(n.get_path()).right(70)
		if n is GeometryInstance3D:
			from_mat.call((n as GeometryInstance3D).material_override, where)
			from_mat.call((n as GeometryInstance3D).material_overlay, where)
		if n is MeshInstance3D and (n as MeshInstance3D).mesh:
			var mi := n as MeshInstance3D
			for s in mi.mesh.get_surface_count():
				from_mat.call(mi.get_active_material(s), where)
		if n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh and (n as MultiMeshInstance3D).multimesh.mesh:
			var mm := (n as MultiMeshInstance3D).multimesh.mesh
			for s in mm.get_surface_count():
				from_mat.call(mm.surface_get_material(s), where)
		if n is WorldEnvironment and (n as WorldEnvironment).environment and (n as WorldEnvironment).environment.sky:
			from_mat.call((n as WorldEnvironment).environment.sky.sky_material, where)
		if n is Sprite3D:
			add.call((n as Sprite3D).texture, where)
	var rows := []
	var total := 0.0
	for t in seen:
		var w := 0
		var h := 0
		var layers := 1
		if t is Texture2D:
			w = t.get_width()
			h = t.get_height()
		elif t is Texture2DArray or t is Cubemap:
			w = t.get_width()
			h = t.get_height()
			layers = t.get_layers()
		var mb := w * h * 4 * layers * 1.333 / 1048576.0
		total += mb
		rows.append([mb, "%6.1f MB  %5dx%-5d x%d  %s  (%s)" % [mb, w, h, layers, (t as Resource).resource_path.get_file() if (t as Resource).resource_path else t.get_class(), seen[t]]])
	rows.sort_custom(func(a, b): return a[0] > b[0])
	Report.line("TEXCENSUS %d textures, %.0f MB as RGBA with mips" % [rows.size(), total])
	for r in rows.slice(0, 60):
		Report.line("  " + r[1])

## `--proccensus`: which scripts run every frame or every physics tick, and
## how many of each.
func _proccensus() -> void:
	var proc := {}
	var phys := {}
	var stack: Array[Node] = [get_tree().root]
	var total := 0
	while stack:
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children(true))
		total += 1
		var sc: Script = n.get_script()
		var key: String = sc.resource_path.get_file() if sc and sc.resource_path else (n.get_class() + ("*" if sc else ""))
		if n.is_processing() and sc:
			proc[key] = proc.get(key, 0) + 1
		if n.is_physics_processing() and sc:
			phys[key] = phys.get(key, 0) + 1
	Report.line("PROCCENSUS %d nodes" % total)
	for d in [["process", proc], ["physics", phys]]:
		var keys: Array = d[1].keys()
		keys.sort_custom(func(a, b): return d[1][a] > d[1][b])
		Report.line("  %s: %s" % [d[0], ", ".join(keys.map(func(k): return "%s x%d" % [k, d[1][k]]))])
