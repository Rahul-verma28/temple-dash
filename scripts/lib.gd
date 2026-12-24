class_name Lib
extends RefCounted
## Loads the imported art once and hands out shared meshes and materials.
## Meshes come from the packed GLB files in assets/models (each object is named,
## centred, with its base at y = 0). Materials use the photo-scanned textures in
## assets/textures (albedo, OpenGL normal map and AO/rough/metal packed map).

const MODEL_FILES := ["res://assets/models/nature.glb", "res://assets/models/props.glb"]

static var _meshes: Dictionary = {}
static var _sizes: Dictionary = {}
static var _mats: Dictionary = {}
static var _loaded := false


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	for path in MODEL_FILES:
		var ps := load(path) as PackedScene
		if ps == null:
			push_error("Lib: cannot load " + path)
			continue
		var root := ps.instantiate()
		_collect(root)
		root.free()


static func _collect(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		var key := String(mi.name)
		_meshes[key] = mi.mesh
		_sizes[key] = mi.mesh.get_aabb().size
	for c in n.get_children():
		_collect(c)


static func mesh(key: String) -> Mesh:
	_load()
	if not _meshes.has(key):
		push_error("Lib: no mesh " + key)
		return BoxMesh.new()
	return _meshes[key]


## Size of the mesh's bounding box (x wide, y tall, z deep) in metres.
static func size(key: String) -> Vector3:
	_load()
	return _sizes.get(key, Vector3.ONE)


static func has(key: String) -> bool:
	_load()
	return _meshes.has(key)


## Photo-scanned material from assets/textures/<dir>. uv_scale repeats the texture;
## triplanar maps it by world position (for models whose own UVs do not fit).
static func pbr(dir: String, uv_scale: float = 1.0, tint: Color = Color.WHITE,
		triplanar: bool = false, normal_strength: float = 1.0) -> ORMMaterial3D:
	var key := "%s|%s|%s|%s|%s" % [dir, uv_scale, tint, triplanar, normal_strength]
	if _mats.has(key):
		return _mats[key]
	var base := "res://assets/textures/%s/" % dir
	var m := ORMMaterial3D.new()
	m.albedo_texture = load(base + "albedo.jpg")
	m.albedo_color = tint
	m.normal_enabled = true
	m.normal_texture = load(base + "normal.jpg")
	m.normal_scale = normal_strength
	m.orm_texture = load(base + "arm.jpg")
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if triplanar:
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_triplanar_sharpness = 4.0
		m.uv1_scale = Vector3.ONE * uv_scale
	else:
		m.uv1_scale = Vector3(uv_scale, uv_scale, 1.0)
	_mats[key] = m
	return m
