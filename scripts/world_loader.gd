extends RefCounted
## 世界加载器 —— 从 .bin 文件读区块
##
## 输入格式见 tools/mca_extract.py：
##   magic 'MCB1' + cx,cz (i32) + yCount (i32)
##   + yCount × [ sectionY (i32) + 4096 bytes 方块 ]

class_name WorldLoader

## 加载单个区块文件
## 返回 {ok, cx, cz, blocks: PackedByteArray, sections: Array[int]} 或 {ok: false}
static func load_chunk_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "error": "文件不存在: " + path}

	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {"ok": false, "error": "打不开: " + path}

	var magic := f.get_buffer(4)
	if magic != "MCB1".to_ascii_buffer():
		f.close()
		return {"ok": false, "error": "magic 不匹配: " + str(magic)}

	var cx := f.get_32()
	var cz := f.get_32()
	var ycount := f.get_32()

	if ycount <= 0 or ycount > 32:
		f.close()
		return {"ok": false, "error": "yCount 异常: %d" % ycount}

	# 输出是 16×16×256 的完整数组（索引 = (y*16+z)*16+x）
	var blocks := PackedByteArray()
	blocks.resize(16 * 16 * 256)

	var section_ys: Array[int] = []
	for i in ycount:
		var sy := f.get_32()
		var sec := f.get_buffer(4096)
		if sec.size() != 4096:
			f.close()
			return {"ok": false, "error": "section %d 数据不足" % sy}
		section_ys.append(sy)

		# section 的 4096 字节 → 完整数组的 [sy*16 .. sy*16+15] 层
		for ly in 16:
			var gy := sy * 16 + ly
			if gy < 0 or gy >= 256:
				continue
			for z in 16:
				for x in 16:
					var src := (ly * 16 + z) * 16 + x
					var dst := (gy * 16 + z) * 16 + x
					blocks[dst] = sec[src]

	f.close()
	return {
		"ok": true,
		"cx": cx,
		"cz": cz,
		"blocks": blocks,
		"sections": section_ys,
	}

## 加载一个目录下的所有区块
## 返回 { chunk_key(Vector2i) -> blocks(PackedByteArray) }
static func load_all_chunks(dir_path: String) -> Dictionary:
	var result := {}
	var dir := DirAccess.open(dir_path)
	if dir == null:
		push_warning("[WorldLoader] 打不开目录: " + dir_path)
		return result

	dir.list_dir_begin()
	var fname := dir.get_next()
	while fname != "":
		if fname.ends_with(".bin"):
			var r := load_chunk_file(dir_path.path_join(fname))
			if r.get("ok", false):
				result[Vector2i(r["cx"], r["cz"])] = r["blocks"]
		fname = dir.get_next()
	dir.list_dir_end()

	print("[WorldLoader] 从 %s 加载 %d 个区块" % [dir_path, result.size()])
	return result

## 找区块里最高的非空气方块（用于确定渲染范围）
static func find_surface_y(blocks: PackedByteArray, lx: int, lz: int) -> int:
	for y in range(255, -1, -1):
		var i := (y * 16 + lz) * 16 + lx
		if i < blocks.size() and blocks[i] != 0:
			return y
	return 0
