extends RefCounted
## 区块网格生成器 v2 —— 修虚模
##
## 之前的问题：
##   1. 顶点顺序导致法线朝内 → 背面剔除把正面剔掉了 → 看到"碎片"
##   2. 相邻区块查询索引算错 → 边界缺面
##   3. 没有正确合并 → 大量细碎面
##
## 现在：
##   - 严格按 Godot 的顺时针（CW）正面朝向定义每个面
##   - 用 SurfaceTool 的 generate_normals()（正确的法线）
##   - 索引 = (y*16+z)*16+x，全局 y 直接当世界 y

class_name ChunkMesher2

const W := 16
const H := 256
const D := 16

## 六个面：法线 + 4 个顶点（从外面看是顺时针）
## Godot 默认：正面 = 顺时针（CW），背面剔除开启
const FACES := [
	# +X (右)
	{"n": Vector3( 1, 0, 0), "v": [Vector3(1,0,1), Vector3(1,0,0), Vector3(1,1,0), Vector3(1,1,1)], "l": 0.85},
	# -X (左)
	{"n": Vector3(-1, 0, 0), "v": [Vector3(0,0,0), Vector3(0,0,1), Vector3(0,1,1), Vector3(0,1,0)], "l": 0.85},
	# +Y (上)
	{"n": Vector3( 0, 1, 0), "v": [Vector3(0,1,1), Vector3(1,1,1), Vector3(1,1,0), Vector3(0,1,0)], "l": 1.0},
	# -Y (下)
	{"n": Vector3( 0,-1, 0), "v": [Vector3(0,0,0), Vector3(1,0,0), Vector3(1,0,1), Vector3(0,0,1)], "l": 0.5},
	# +Z (前)
	{"n": Vector3( 0, 0, 1), "v": [Vector3(0,0,1), Vector3(1,0,1), Vector3(1,1,1), Vector3(0,1,1)], "l": 0.95},
	# -Z (后)
	{"n": Vector3( 0, 0,-1), "v": [Vector3(1,0,0), Vector3(0,0,0), Vector3(0,1,0), Vector3(1,1,0)], "l": 0.75},
]

const OFFSETS := [
	Vector3i( 1, 0, 0), Vector3i(-1, 0, 0),
	Vector3i( 0, 1, 0), Vector3i( 0,-1, 0),
	Vector3i( 0, 0, 1), Vector3i( 0, 0,-1),
]

## 方块颜色（MC 1.12 ID）
const C := {
	0: Color(0,0,0,0),
	1: Color(0.50,0.50,0.51),   # stone
	2: Color(0.35,0.62,0.24),   # grass
	3: Color(0.55,0.42,0.28),   # dirt
	4: Color(0.46,0.46,0.46),   # cobblestone
	5: Color(0.66,0.52,0.32),   # planks
	7: Color(0.22,0.22,0.22),   # bedrock
	8: Color(0.20,0.42,0.78),   # water
	9: Color(0.20,0.42,0.78),
	10: Color(0.90,0.35,0.08),  # lava
	11: Color(0.90,0.35,0.08),
	12: Color(0.86,0.80,0.58),  # sand
	13: Color(0.52,0.50,0.47),  # gravel
	14: Color(0.62,0.55,0.30),  # gold ore
	15: Color(0.60,0.55,0.50),  # iron ore
	16: Color(0.28,0.28,0.28),  # coal ore
	17: Color(0.42,0.31,0.19),  # log
	18: Color(0.24,0.55,0.20),  # leaves
	20: Color(0.75,0.88,0.95),  # glass
	24: Color(0.84,0.80,0.66),  # sandstone
	31: Color(0.20,0.50,0.15),  # tall grass
	35: Color(0.92,0.92,0.92),  # wool
	45: Color(0.62,0.34,0.30),  # brick
	50: Color(0.95,0.85,0.35),  # torch
	54: Color(0.55,0.40,0.22),  # chest
	73: Color(0.65,0.42,0.40),  # redstone ore
	79: Color(0.72,0.88,0.98),  # ice
	80: Color(0.96,0.98,1.00),  # snow
	82: Color(0.60,0.58,0.55),  # clay
	98: Color(0.48,0.48,0.50),  # stone brick
	139: Color(0.44,0.44,0.44), # cobble wall
	175: Color(0.55,0.70,0.20), # sunflower
}

static func color_for(id: int) -> Color:
	if C.has(id): return C[id]
	var h := fmod(float(id) * 0.618033, 1.0)
	return Color.from_hsv(h, 0.35, 0.65)

## 透明方块：画出来但不算遮挡
static func is_transparent(id: int) -> bool:
	return id == 0 or id == 8 or id == 9 or id == 20 or id == 79 or id == 18 or id == 31

## 主入口
static func build_mesh(blocks: PackedByteArray, origin: Vector3i,
		nb: Dictionary = {}) -> ArrayMesh:
	if blocks.size() < W * D * H:
		push_warning("blocks 数据不足: %d" % blocks.size())
		return null

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 方块取值：跨区块自动查邻居
	var get_b := func(x: int, y: int, z: int) -> int:
		if y < 0 or y >= H:
			return 0
		if x >= 0 and x < W and z >= 0 and z < D:
			return blocks[(y * D + z) * W + x]
		# 跨区块
		var key := ""
		var lx := x
		var lz := z
		if x < 0:
			key = "-x"; lx = x + W
		elif x >= W:
			key = "+x"; lx = x - W
		elif z < 0:
			key = "-z"; lz = z + D
		elif z >= D:
			key = "+z"; lz = z - D
		if nb.has(key):
			var arr: PackedByteArray = nb[key]
			if y >= 0 and y < H and lx >= 0 and lx < W and lz >= 0 and lz < D:
				return arr[(y * D + lz) * W + lx]
		return 0

	for y in H:
		for z in D:
			for x in W:
				var id: int = blocks[(y * D + z) * W + x]
				if id == 0:
					continue
				var transparent_self := is_transparent(id)
				var base := color_for(id)

				for f in 6:
					var n: Vector3i = OFFSETS[f]
					var nid: int = get_b.call(x + n.x, y + n.y, z + n.z)

					# 邻居是实体 → 不画
					if nid != 0 and not is_transparent(nid):
						continue
					# 同种透明方块之间不画
					if nid == id and transparent_self:
						continue
					# ★ 水：只在「上方是空气」时画顶面，其他面全不画
					if id == 8 or id == 9:
						if f != 2:
							continue
						# 上方必须是空气（否则水面在水下，不画）
						if nid != 0:
							continue

					var face: Dictionary = FACES[f]
					var lit: float = face["l"]
					var col := Color(base.r * lit, base.g * lit, base.b * lit, 1.0)

					var vs: Array = face["v"]
					var px := float(origin.x + x)
					var pz := float(origin.z + z)
					var py := float(y)   # ★ 全局 y = 方块 y，origin.y 恒为 0

					var p0 := Vector3(px + vs[0].x, py + vs[0].y, pz + vs[0].z)
					var p1 := Vector3(px + vs[1].x, py + vs[1].y, pz + vs[1].z)
					var p2 := Vector3(px + vs[2].x, py + vs[2].y, pz + vs[2].z)
					var p3 := Vector3(px + vs[3].x, py + vs[3].y, pz + vs[3].z)

					# 两个三角形（保持 CW）
					_tri(st, p0, p1, p2, col)
					_tri(st, p0, p2, p3, col)

	st.index()
	st.generate_normals()
	return st.commit()

static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	st.set_color(col)
	st.add_vertex(a)
	st.set_color(col)
	st.add_vertex(b)
	st.set_color(col)
	st.add_vertex(c)
