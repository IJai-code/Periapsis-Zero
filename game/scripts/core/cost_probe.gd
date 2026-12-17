class_name CostProbe
extends Node
## For finding lag. On the web (`?costs` in the address) it hides each big
## part of the scene in turn and reports what that saved in frame time,
## primitives and draw calls (window.pzCosts; read with PZ_UNCAPPED=1
## PZ_WEBSHOT_EVAL=window.pzCosts PZ_WEBSHOT_QUERY=costs godot-webshot).
## With `-- --cpucosts` (desktop, headless is fine) or `?cpucosts`, it
## pauses each part's scripts instead and reports the script time saved:
## what a slow CPU pays every frame. Paired samples (on, then off, back to
## back), heaviest first, then inside the heaviest, a few levels down.

var wait_s := 16.0
var cpu := false
var _out := PackedStringArray()

func _say(t: String) -> void:
	_out.append(t)
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.pzCosts=%s" % JSON.stringify("\n".join(_out)), true)
	else:
		Report.line(t)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run()

## Mean ms per frame: (total frame or script time, primitives, draws).
func _sample(secs: float) -> Vector3:
	await get_tree().process_frame
	await get_tree().create_timer(0.3).timeout
	var t0 := Time.get_ticks_usec()
	var n := 0
	var ms := 0.0
	var pr := 0.0
	var dc := 0.0
	while Time.get_ticks_usec() - t0 < secs * 1e6:
		await get_tree().process_frame
		n += 1
		if cpu:
			ms += (Performance.get_monitor(Performance.TIME_PROCESS) + Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0
		pr += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		dc += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	if not cpu:
		ms = (Time.get_ticks_usec() - t0) / 1000.0
	return Vector3(ms / maxf(n, 1), pr / maxf(n, 1), dc / maxf(n, 1))

func _off(nodes: Array, off: bool) -> void:
	for k in nodes:
		if not is_instance_valid(k):
			continue
		if cpu:
			k.process_mode = Node.PROCESS_MODE_DISABLED if off else Node.PROCESS_MODE_INHERIT
		else:
			k.visible = not off

func _groups(at: Node) -> Dictionary:
	var groups := {}
	for k in at.get_children():
		if k == self or k is Camera3D:
			continue
		if not cpu and not (k is Node3D and k.visible):
			continue
		if cpu and k.process_mode != Node.PROCESS_MODE_INHERIT:
			continue
		# Siblings built alike (many rocks, many lamps) as one group.
		var key := String(k.name).rstrip("0123456789_").replace("@", "")
		if k.scene_file_path != "":
			key = k.scene_file_path.get_file()
		elif k is MultiMeshInstance3D:
			key = "multimesh"
		elif k is GPUParticles3D or k is CPUParticles3D:
			key = "particles"
		elif key == "" or key == k.get_class():
			key = k.get_class() + ((":" + (k.get_script().resource_path.get_file() if k.get_script() else "")) if k.get_script() else "")
		if not groups.has(key):
			groups[key] = []
		groups[key].append(k)
	if not cpu:
		var lights := at.find_children("*", "Light3D", true, false).filter(func(l): return l.visible)
		if lights.size() > 0:
			groups["lights (all inside)"] = lights
	return groups

func _run() -> void:
	await get_tree().create_timer(wait_s).timeout
	var root := get_tree().current_scene
	var base := await _sample(2.0)
	_say("COST %s base %.2f ms  prims %d  draws %d" % ["cpu" if cpu else "frame", base.x, base.y, base.z])
	ReachSystem.place_us = 0
	ReachSystem.place_n = 0
	var f0 := Engine.get_process_frames()
	await get_tree().create_timer(2.0).timeout
	_say("COST moving the worlds: %.2f ms a physics tick, %.2f ticks a frame" % [ReachSystem.place_us / 1000.0 / maxf(ReachSystem.place_n, 1), float(ReachSystem.place_n) / maxf(Engine.get_process_frames() - f0, 1)])
	var at: Node = root
	for depth in (5 if cpu else 0):
		_say("COST inside %s" % (root.get_path_to(at) if at != root else NodePath(".")))
		var groups := _groups(at)
		var sub := []
		for key in groups:
			var b := await _sample(2.0 if cpu else 0.8)
			_off(groups[key], true)
			var s := await _sample(2.0 if cpu else 0.8)
			_off(groups[key], false)
			sub.append([b.x - s.x, b.y - s.y, b.z - s.z, "%s x%d" % [key, groups[key].size()]])
		sub.sort_custom(func(a, b): return a[0] > b[0])
		for r in sub.slice(0, 14):
			_say("COST %6.2f ms  %8d prims  %4d draws  %s" % r)
		var top: String = sub[0][3].rsplit(" x", true, 1)[0] if sub.size() > 0 else ""
		at = groups[top][0] if groups.has(top) and groups[top].size() == 1 else null
		if at == null:
			break
	if not cpu:
		# The whole-screen passes.
		var vp := get_viewport()
		var envs := get_tree().root.find_children("*", "WorldEnvironment", true, false)
		var passes := {
			"msaa": func(on): vp.msaa_3d = (vp.get_meta("pz_msaa", vp.msaa_3d) if on else Viewport.MSAA_DISABLED),
			"glow": func(on): for e in envs: e.environment.glow_enabled = on,
			"fog": func(on): for e in envs: e.environment.fog_enabled = on and e.environment.get_meta("pz_fog", false),
			"grade": func(on): for e in envs: e.environment.adjustment_enabled = on,
			"film and glass": func(on): for c in get_tree().root.find_children("*", "CanvasItem", true, false): if c.material is ShaderMaterial and c.material.shader and (c.material.shader.resource_path.contains("film") or c.material.shader.resource_path.contains("visor")): c.visible = on,
		}
		var fires := get_tree().root.find_children("*", "Node3D", true, false).filter(func(n): return n is Campfire)
		passes["campfires"] = func(on): for f in fires: f.visible = on
		vp.set_meta("pz_msaa", vp.msaa_3d)
		for e in envs:
			e.environment.set_meta("pz_fog", e.environment.fog_enabled)
		for key in passes:
			var b := await _sample(1.0)
			passes[key].call(false)
			var s := await _sample(1.0)
			passes[key].call(true)
			_say("COST %6.2f ms  %8d prims  %4d draws  pass: %s" % [b.x - s.x, b.y - s.y, b.z - s.z, key])
		for l: DirectionalLight3D in root.find_children("*", "DirectionalLight3D", true, false):
			if l.shadow_enabled and l.visible:
				var b := await _sample(1.0)
				l.shadow_enabled = false
				var s := await _sample(1.0)
				l.shadow_enabled = true
				_say("COST %6.2f ms  %8d prims  %4d draws  shadows of %s" % [b.x - s.x, b.y - s.y, b.z - s.z, l.name])
	_say("COST done")
	if "--cpucosts" in OS.get_cmdline_user_args():
		get_tree().quit()
