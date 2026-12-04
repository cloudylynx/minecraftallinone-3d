extends Node3D
## 主场景 —— 3D 世界查看器（带光影）
##
## 视觉目标：超过 wkd.gg 网页版
##   - 真 3D 方块 + 深度缓冲（网页版是 2D 贴图）
##   - 动态光影（SDFGI / SSAO / SSR / 体积雾）
##   - 天空盒 + 太阳阴影
##
## 光影可开关：渲染设置里有 关闭/标准/极致 三档

const WorldLoaderScript = preload("res://scripts/world_loader.gd")
const ChunkMesherScript = preload("res://scripts/chunk_mesher.gd")
# chunk_mesher.gd 现在是 ChunkMesher2
const RenderSettingsScript = preload("res://scripts/render_settings.gd")

@export var seed_value: int = 0
@export var load_radius: int = 4

## 相机参数（球坐标）
@export var orbit_distance: float = 60.0
@export var orbit_yaw: float = 0.6
@export var orbit_pitch: float = 0.7

## 光影档位
var quality: int = RenderSettingsScript.auto_quality()
var look_sensitivity: float = 1.0

## 焦点（相机看向哪）
var focus := Vector3(0, 64, 0)

var _chunks: Dictionary = {}
var _block_material: StandardMaterial3D = null
var _water_material: StandardMaterial3D = null
var _camera: Camera3D
var _pivot: Node3D
var _sun: DirectionalLight3D
var _env: Environment
var _hud: CanvasLayer
var _dragging := false
var _last_mouse := Vector2.ZERO

func _ready() -> void:
	_setup_environment()
	_setup_sun()
	_setup_camera()

	# HUD
	var hud_script := preload("res://scripts/hud.gd")
	_hud = hud_script.new()
	add_child(_hud)

	var chunks: Dictionary = WorldLoaderScript.load_all_chunks("res://data/chunks")
	if chunks.is_empty():
		print("[MC3D] 没有区块数据，生成演示世界")
		_generate_demo_world()
	else:
		_load_real_chunks(chunks)

func _setup_environment() -> void:
	_env = Environment.new()

	# ★ 兼容性方案：用纯色渐变背景替代程序化天空
	#   原因：SwiftShader 的 GL_MAX_FRAGMENT_UNIFORM_VECTORS=261
	#         ProceduralSkyMaterial 的 shader 超限，导致黑/白屏
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color(0.42, 0.62, 0.88)
	_env.background_energy_multiplier = 1.0

	# 用环境光色补偿（没有天空的光照）
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.62, 0.72, 0.88)
	_env.ambient_light_energy = 1.3
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED


	# 应用光影档位
	RenderSettingsScript.apply(_env, quality)

	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)

func _setup_sun() -> void:
	_sun = DirectionalLight3D.new()
	_sun.name = "Sun"
	_sun.rotation_degrees = Vector3(-42, -35, 0)
	_sun.light_energy = 2.2
	_sun.light_color = Color(1.0, 0.97, 0.9)
	# ★ 阴影质量优化
	_sun.light_angular_distance = 0.8      # 太阳有大小 → 软阴影边缘
	_sun.shadow_enabled = true
	_sun.shadow_bias = 0.03
	_sun.shadow_normal_bias = 2.0
	_sun.shadow_reverse_cull_face = true   # 减少 peter-panning
	# 4 分割：近处清晰，远处覆盖大
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	_sun.directional_shadow_max_distance = 40.0
	_sun.directional_shadow_split_1 = 0.05    # 最近 3m
	_sun.directional_shadow_split_2 = 0.18    # 到 11m
	_sun.directional_shadow_split_3 = 0.50    # 到 30m
	_sun.directional_shadow_fade_start = 0.85
	_sun.shadow_blur = 2.5
	add_child(_sun)

func _setup_camera() -> void:
	_pivot = Node3D.new()
	_pivot.name = "CameraPivot"
	_pivot.global_position = focus
	add_child(_pivot)

	_camera = Camera3D.new()
	_camera.name = "MainCamera"
	_camera.fov = 68.0
	_camera.near = 0.1
	_camera.far = 1500.0
	_pivot.add_child(_camera)
	_update_camera()

func _update_camera() -> void:
	if _camera == null:
		return
	_pivot.rotation = Vector3(0, orbit_yaw, 0)
	var horiz := cos(orbit_pitch) * orbit_distance
	var vert := sin(orbit_pitch) * orbit_distance
	_camera.position = Vector3(0, vert, horiz)
	_camera.look_at(_pivot.global_position, Vector3.UP)

## 切换光影档位（设置面板调用）
func set_quality(q: int) -> void:
	quality = q
	RenderSettingsScript.apply(_env, q)
	print("[MC3D] 光影 → %s" % RenderSettingsScript.display_name(q))

## ── 输入 ──
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
			_last_mouse = mb.position
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			orbit_distance = max(6.0, orbit_distance * 0.88)
			_update_camera()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			orbit_distance = min(800.0, orbit_distance * 1.14)
			_update_camera()

	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		var d := mm.position - _last_mouse
		_last_mouse = mm.position
		orbit_yaw -= d.x * 0.008 * look_sensitivity
		orbit_pitch = clamp(orbit_pitch + d.y * 0.006 * look_sensitivity, 0.12, 1.5)
		_update_camera()

	elif event is InputEventMagnifyGesture:
		var mg := event as InputEventMagnifyGesture
		orbit_distance = clamp(orbit_distance / mg.factor, 6.0, 800.0)
		_update_camera()

## ── 区块加载 ──
func load_chunk(coord: Vector2i, blocks: PackedByteArray,
		neighbors: Dictionary = {}) -> void:
	if _chunks.has(coord):
		(_chunks[coord] as MeshInstance3D).queue_free()

	var origin := Vector3i(coord.x * 16, 0, coord.y * 16)
	var mesh := ChunkMesherScript.build_mesh(blocks, origin, neighbors)
	if mesh == null:
		return

	var mi := MeshInstance3D.new()
	mi.name = "Chunk_%d_%d" % [coord.x, coord.y]
	mi.mesh = mesh

	if _block_material == null:
		_block_material = StandardMaterial3D.new()
		_block_material.vertex_color_use_as_albedo = true
		_block_material.vertex_color_is_srgb = true
		_block_material.roughness = 0.92
		_block_material.metallic = 0.0
		# ★ 先关闭背面剔除，排除绕序问题
		_block_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		# 光影依赖法线，方块要"硬边"
		_block_material.vertex_color_is_srgb = true
	mi.material_override = _block_material

	# 有光影时参与 GI
	mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	add_child(mi)
	_chunks[coord] = mi

func _load_real_chunks(chunks: Dictionary) -> void:
	print("[MC3D] 加载 %d 个真实区块" % chunks.size())
	var keys: Array = chunks.keys()

	# 找有建筑的区块当焦点
	var center := _find_best_center(chunks)
	focus = Vector3(center.x * 16 + 8, 40, center.y * 16 + 8)

	var sorted := keys.duplicate()
	sorted.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return (a - center).length_squared() < (b - center).length_squared())

	var limit := mini(sorted.size(), 36)
	for i in limit:
		var coord: Vector2i = sorted[i]
		var blocks: PackedByteArray = chunks[coord]
		var nb := {}
		for d in [["+x", Vector2i(1,0)], ["-x", Vector2i(-1,0)],
				  ["+z", Vector2i(0,1)], ["-z", Vector2i(0,-1)]]:
			var nc: Vector2i = coord + d[1]
			if chunks.has(nc):
				nb[d[0]] = chunks[nc]
		load_chunk(coord, blocks, nb)

	_pivot.global_position = focus
	orbit_distance = 70.0
	orbit_pitch = 0.72
	_update_camera()
	print("[MC3D] 完成：焦点 %s，%d 区块" % [focus, _chunks.size()])

## 找建筑方块最多的区块（村庄位置）
func _find_best_center(chunks: Dictionary) -> Vector2i:
	const BUILD := [5, 4, 44, 126, 20, 64, 85, 50, 54, 58]
	var best := Vector2i.ZERO
	var best_score := -1
	for coord in chunks.keys():
		var blocks: PackedByteArray = chunks[coord]
		var score := 0
		for b in blocks:
			if b in BUILD:
				score += 1
				if score > best_score + 200:
					break
		if score > best_score:
			best_score = score
			best = coord
	print("[MC3D] 建筑最多的区块 %s（%d 个建筑方块）" % [best, best_score])
	return best

func _generate_demo_world() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 0.012
	noise.fractal_octaves = 4

	var r := load_radius
	for cz in range(-r, r + 1):
		for cx in range(-r, r + 1):
			var blocks := PackedByteArray()
			blocks.resize(16 * 16 * 256)
			for z in 16:
				for x in 16:
					var h := int(60.0 + noise.get_noise_2d(cx*16+x, cz*16+z) * 25.0)
					h = clampi(h, 5, 250)
					for y in range(0, h + 1):
						var id := 1
						if y == 0: id = 7
						elif y >= h: id = 2
						elif y >= h - 3: id = 3
						blocks[(y * 16 + z) * 16 + x] = id
					if h < 62:
						for y in range(h + 1, 63):
							blocks[(y * 16 + z) * 16 + x] = 8
			load_chunk(Vector2i(cx, cz), blocks)
	print("[MC3D] 演示世界完成")

## ── HUD 调用的接口 ──

## 切换维度（0=主世界 -1=下界 1=末地）
func switch_dimension(dim: int) -> void:
	var dir_name := "chunks"
	match dim:
		-1: dir_name = "world_nether"
		1:  dir_name = "world_the_end"
		_:  dir_name = "chunks"
	print("[MC3D] 切换维度 → %s" % dir_name)

	# 卸载当前
	for mi in _chunks.values():
		(mi as MeshInstance3D).queue_free()
	_chunks.clear()

	# 尝试从对应目录加载
	var path := "res://data/%s" % dir_name
	if DirAccess.dir_exists_absolute(path):
		var chunks: Dictionary = WorldLoaderScript.load_all_chunks(path)
		if not chunks.is_empty():
			_load_real_chunks(chunks)
			return

	# 没有数据 → 提示
	print("[MC3D] 维度 %s 没有数据，保持当前" % dir_name)

## 设置视距
func set_load_radius(r: int) -> void:
	load_radius = r
	print("[MC3D] 视距 → %d 区块" % r)

## 重置视角
func reset_camera() -> void:
	orbit_yaw = 0.6
	orbit_pitch = 0.72
	orbit_distance = 70.0
	_pivot.global_position = focus
	_update_camera()
	print("[MC3D] 视角已重置")
