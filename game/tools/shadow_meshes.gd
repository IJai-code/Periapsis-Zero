extends SceneTree
## Writes art/planets/<world>-shadow.res: each world's near mesh simplified
## to about a quarter of its triangles and sunk a little into the ground,
## for the sun's shadow map alone (Planet draws it shadows-only in the
## browser). The full mesh in the shadow pass was 3.4 ms of a Retina frame.
##   Godot --headless --path game --script res://tools/shadow_meshes.gd

func _init() -> void:
	for key in ["hearthstone", "verdance", "ashfall", "phantom", "wanderer"]:
		var hi: ArrayMesh = load("res://art/planets/%s-hi.res" % key)
		var im := ImporterMesh.new()
		var tris := 0
		for s in hi.get_surface_count():
			var arr := hi.surface_get_arrays(s)
			# Position and index only: a shadow needs nothing else.
			var keep := []
			keep.resize(Mesh.ARRAY_MAX)
			keep[Mesh.ARRAY_VERTEX] = arr[Mesh.ARRAY_VERTEX]
			keep[Mesh.ARRAY_NORMAL] = arr[Mesh.ARRAY_NORMAL]
			keep[Mesh.ARRAY_INDEX] = arr[Mesh.ARRAY_INDEX]
			im.add_surface(Mesh.PRIMITIVE_TRIANGLES, keep)
			tris += (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		im.generate_lods(25.0, 60.0, [])
		var out := ArrayMesh.new()
		var kept := 0
		for s in im.get_surface_count():
			var arr := im.get_surface_arrays(s)
			# The LOD nearest a quarter of the triangles.
			var best: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			for l in im.get_surface_lod_count(s):
				var idx := im.get_surface_lod_indices(s, l)
				if idx.size() / 3 >= tris / 4 / im.get_surface_count():
					best = idx
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			# Sunk 0.5 m toward the middle: the coarser surface never stands
			# proud of the real one and shades it.
			for i in verts.size():
				verts[i] -= verts[i].normalized() * 0.5
			var a := []
			a.resize(Mesh.ARRAY_MAX)
			a[Mesh.ARRAY_VERTEX] = verts
			a[Mesh.ARRAY_INDEX] = best
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
			kept += best.size() / 3
		ResourceSaver.save(out, "res://art/planets/%s-shadow.res" % key, ResourceSaver.FLAG_COMPRESS)
		print("%s: %d -> %d triangles" % [key, tris, kept])
	quit()
