extends RefCounted
## Shared visuals for the Floating Highlands: marble, gold, glowing strings,
## and the harp shape used by the pedestal and the wind harps.

const ML := preload("res://scripts/world/mesh_lib.gd")

static var _marble: ShaderMaterial
static var _marble_dark: ShaderMaterial
static var _fluted: ShaderMaterial
static var _gold: StandardMaterial3D


## Weathered white marble with a hint of moss.
static func marble() -> ShaderMaterial:
	if _marble == null:
		_marble = ML.shader_mat("res://shaders/rock.gdshader", {
			"moss_amount": 0.16, "stone_color": Color(0.86, 0.84, 0.8), "marble": 1.0,
			"masonry": 1.0, "block_size": Vector2(1.25, 0.6), "vein_color": Color(0.6, 0.6, 0.64),
		})
	return _marble


## Marble for column shafts: flutes and drum joints instead of blocks.
static func marble_fluted() -> ShaderMaterial:
	if _fluted == null:
		_fluted = ML.shader_mat("res://shaders/rock.gdshader", {
			"moss_amount": 0.14, "stone_color": Color(0.88, 0.86, 0.82), "marble": 1.0,
			"flutes": 20.0, "drum_height": 1.6, "vein_color": Color(0.62, 0.62, 0.66),
		})
	return _fluted


static func marble_carved(glow: Color = Color(0.45, 1.0, 0.85), energy: float = 0.3) -> ShaderMaterial:
	return ML.shader_mat("res://shaders/rock.gdshader", {
		"moss_amount": 0.18, "rune_glow": energy, "rune_color": glow, "stone_color": Color(0.84, 0.82, 0.78),
		"marble": 1.0, "vein_color": Color(0.6, 0.6, 0.64),
	})


static func marble_dark() -> ShaderMaterial:
	if _marble_dark == null:
		_marble_dark = ML.shader_mat("res://shaders/rock.gdshader", {
			"moss_amount": 0.3, "stone_color": Color(0.76, 0.74, 0.7), "marble": 0.7,
			"masonry": 1.0, "block_size": Vector2(0.9, 0.45),
		})
	return _marble_dark


static func gold() -> StandardMaterial3D:
	if _gold == null:
		_gold = StandardMaterial3D.new()
		_gold.albedo_color = Color(0.95, 0.76, 0.38)
		_gold.metallic = 0.9
		_gold.roughness = 0.3
	return _gold


## A glowing string material (additive, unshaded).
static func string_mat(col: Color, energy: float = 2.2) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(col.r * energy, col.g * energy, col.b * energy)
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	return m


## A soft additive glow material for halos and beams.
static func glow_mat(col: Color, alpha: float = 0.25) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(col.r, col.g, col.b, alpha)
	return m


## A string rising from `base` into the sky and fading out.
static func sky_string(height: float, col: Color = Color(1.0, 0.9, 0.62), radius: float = 0.05) -> MeshInstance3D:
	var mat := ML.shader_mat("res://shaders/sky_string.gdshader", {"color": col, "half_height": height * 0.5, "energy": 2.0})
	var mi := ML.mesh_instance(ML.cylinder(radius, radius, height, 6), mat, false)
	mi.position = Vector3(0, height * 0.5, 0)
	return mi


## A harp shape in its local YZ plane: soundbox, pillar, arched neck and
## `strings` strings. Returns the root node and fills `string_nodes`.
static func harp(size: float, strings: int, string_colors: Array, string_nodes: Array, wood: Material = null) -> Node3D:
	var root := Node3D.new()
	if wood == null:
		wood = ML.std(Color(0.66, 0.45, 0.24), 0.45)
	var g := gold()
	var base := Vector3(0, 0.0, -0.05) * size
	var pillar_top := Vector3(0, 0.5, -0.26) * size
	var box_lo := Vector3(0, 0.04, -0.03) * size
	var box_hi := Vector3(0, 0.52, 0.12) * size
	root.add_child(ML.mesh_instance(ML.limb(box_lo, box_hi, 0.045 * size, 0.024 * size, 0.0, 10, 6), wood))
	root.add_child(ML.mesh_instance(ML.limb(base + Vector3(0, 0, -0.22) * size, pillar_top, 0.018 * size, 0.014 * size, 0.0, 10, 6), g))
	root.add_child(ML.mesh_instance(ML.limb(box_hi, pillar_top, 0.02 * size, 0.017 * size, 0.06 * size, 10, 8), wood))
	root.add_child(ML.mesh_instance(ML.limb(base, base + Vector3(0, 0.02, -0.22) * size, 0.026 * size, 0.02 * size, 0.0, 8, 4), g))
	var cap := ML.mesh_instance(ML.sphere(0.03 * size, 12, 8), g)
	cap.position = pillar_top + Vector3(0, 0.025, 0) * size
	root.add_child(cap)
	for k in strings:
		var t := (float(k) + 1.0) / (strings + 1.0)
		var lo := box_lo.lerp(box_hi, t * 0.92)
		var neck_t := clampf((lo.z - box_hi.z) / (pillar_top.z - box_hi.z), 0.0, 1.0)
		var hi_y := lerpf(box_hi.y, pillar_top.y, neck_t) + sin(neck_t * PI) * 0.06 * size - 0.015 * size
		var hi := Vector3(0, hi_y, lo.z)
		var col: Color = string_colors[k % string_colors.size()] if string_colors.size() > 0 else Color(1.0, 0.92, 0.7)
		var s := ML.segment(lo, hi, maxf(0.004 * size, 0.012), string_mat(col, 1.8))
		root.add_child(s)
		string_nodes.append(s)
	return root


## One merged mesh of thin tubes along a polyline (cheap to draw).
static func polyline_tube(pts: Array[Vector3], radius: float, segs: int = 5) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var seg_len := a.distance_to(b)
		if seg_len < 0.0001:
			continue
		var cyl := ML.cylinder(radius, radius, seg_len * 1.08, segs)
		st.append_from(cyl, 0, Transform3D(ML.up_to(b - a), (a + b) * 0.5))
	return st.commit()
