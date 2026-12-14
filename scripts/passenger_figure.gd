extends RefCounted
## Silhouettes low poly des clients.

static func make(passenger_name: String, layers: int) -> Node3D:
	var root := Node3D.new()
	var coat := Color(0.12, 0.12, 0.14)
	var skin := Color(0.78, 0.72, 0.68)
	var scale := 1.0
	match passenger_name:
		"Mme Arsène": coat = Color(0.35, 0.18, 0.22)
		"Homme en costume": coat = Color(0.05, 0.05, 0.06); skin = Color(0.85, 0.85, 0.88)
		"Petite fille": coat = Color(0.55, 0.1, 0.1); scale = 0.65; skin = Color(0.88, 0.88, 0.92)
		"M. Halden": coat = Color(0.25, 0.27, 0.2)
		"Le dernier client": coat = Color(0.95, 0.72, 0.1); skin = Color(0.7, 0.7, 0.72)
	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.28
	cap.height = 1.35
	cap.radial_segments = 8
	cap.rings = 2
	body.mesh = cap
	body.position = Vector3(0, 0.7, 0)
	body.material_override = _mat(coat)
	root.add_child(body)
	var head := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.15
	sph.height = 0.32
	sph.radial_segments = 7
	sph.rings = 4
	head.mesh = sph
	head.position = Vector3(0, 1.55, 0)
	head.material_override = _mat(skin)
	root.add_child(head)
	if passenger_name == "Homme en costume":
		var hat := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.13
		cyl.bottom_radius = 0.2
		cyl.height = 0.22
		cyl.radial_segments = 8
		hat.mesh = cyl
		hat.position = Vector3(0, 1.72, 0)
		hat.material_override = _mat(Color.BLACK)
		root.add_child(hat)
	root.scale = Vector3.ONE * scale
	for c in root.get_children():
		(c as MeshInstance3D).layers = layers
	return root

static func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0
	return m
