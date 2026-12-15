extends RefCounted
## Fusion des petits maillages statiques (rendu navigateur / téléphone).
## La ville compte ~6 000 boîtes : en WebGL, autant d'objets séparés bloquent le rendu et coûtent
## cher. On les regroupe par matériau et par case de CELL mètres (les lumières restent locales :
## le rendu Compatibilité n'éclaire chaque objet qu'avec quelques lumières proches).
## Les collisions (StaticBody3D) ne bougent pas : seuls les visuels sont fusionnés.

const CELL := 24.0

static func batch(root: Node3D, exclude: Array) -> int:
	var groups := {}           # [matériau, cx, cz] -> SurfaceTool
	var mats := {}
	var merged := 0
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		var skip := false
		for e in exclude:
			if e == mi or (e as Node).is_ancestor_of(mi):
				skip = true
				break
		if skip or not (mi.mesh is PrimitiveMesh or mi.mesh is ArrayMesh):
			continue
		var xf := mi.global_transform
		var cx := floori(xf.origin.x / CELL)
		var cz := floori(xf.origin.z / CELL)
		for s in mi.mesh.get_surface_count():
			var m: Material = mi.material_override if mi.material_override else mi.get_active_material(s)
			if m == null or (m is BaseMaterial3D and (m as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED):
				skip = true
		if skip:
			continue
		for s in mi.mesh.get_surface_count():
			var m: Material = mi.material_override if mi.material_override else mi.get_active_material(s)
			var key := "%d_%d_%d" % [m.get_instance_id(), cx, cz]
			if not groups.has(key):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				groups[key] = st
				mats[key] = m
			(groups[key] as SurfaceTool).append_from(mi.mesh, s, xf)
		merged += 1
		mi.queue_free()
	for key in groups:
		var st: SurfaceTool = groups[key]
		var out := MeshInstance3D.new()
		out.mesh = st.commit()
		out.material_override = mats[key]
		root.add_child(out)
	return merged
