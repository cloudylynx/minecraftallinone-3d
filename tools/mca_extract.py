#!/usr/bin/env python3
"""
MCA → 方块数组提取器

从 Cuberite 生成的 .mca 文件提取方块数据，输出成 Godot 能直接读的二进制格式。

输出格式（每个区块一个 .bin）：
  magic:   b'MCB1' (4 bytes)
  cx, cz: int32 小端
  yCount: int32 小端       （有几个 16 高的 section）
  sections: yCount × 4096 bytes （方块 ID，索引 = (y*16+z)*16+x，y 是 section 内偏移）

用法：
  python3 mca_extract.py <world_dir> <output_dir> [--cx-min -8 --cx-max 8 ...]
"""
import struct, zlib, glob, os, sys, argparse


# ── NBT 解析（最小实现）──
def parse_nbt(data):
    pos = [0]

    def read(fmt):
        sz = struct.calcsize(fmt)
        v = struct.unpack_from(fmt, data, pos[0])
        pos[0] += sz
        return v[0] if len(v) == 1 else v

    def read_str():
        n = read('>H')
        s = data[pos[0]:pos[0] + n].decode('utf-8', 'replace')
        pos[0] += n
        return s

    def read_tag(t):
        if t == 0: return None
        if t == 1: return read('>b')
        if t == 2: return read('>h')
        if t == 3: return read('>i')
        if t == 4: return read('>q')
        if t == 5: return read('>f')
        if t == 6: return read('>d')
        if t == 7:
            n = read('>i'); v = data[pos[0]:pos[0] + n]; pos[0] += n; return v
        if t == 8: return read_str()
        if t == 9:
            it = read('>b'); n = read('>i')
            return [read_tag(it) for _ in range(n)]
        if t == 10:
            d = {}
            while True:
                tt = read('>b')
                if tt == 0: break
                nm = read_str()
                d[nm] = read_tag(tt)
            return d
        if t == 11:
            n = read('>i'); return read(f'>{n}i')
        if t == 12:
            n = read('>i'); return read(f'>{n}q')
        return None

    rt = read('>b')
    read_str()   # root name
    return read_tag(rt)


def read_region(path):
    """读一个 .mca，返回 {(cx,cz): {section_y: bytes(4096)}}"""
    data = open(path, 'rb').read()
    if len(data) < 8192:
        return {}
    header = data[:4096]
    out = {}
    for i in range(1024):
        ent = header[i * 4:i * 4 + 4]
        if ent == b'\x00\x00\x00\x00':
            continue
        off = struct.unpack('>I', b'\x00' + ent[:3])[0] * 4096
        if off + 5 > len(data):
            continue
        ln = struct.unpack('>I', data[off:off + 4])[0]
        ctype = data[off + 4]
        if ln <= 1 or off + 4 + ln > len(data):
            continue
        payload = data[off + 5:off + 4 + ln]
        try:
            if ctype == 1:
                import gzip
                raw = gzip.decompress(payload)
            elif ctype == 2:
                raw = zlib.decompress(payload)
            elif ctype == 3:
                raw = payload
            else:
                continue
            nbt = parse_nbt(raw)
        except Exception:
            continue

        lvl = nbt.get('Level')
        if not isinstance(lvl, dict):
            continue
        cx = lvl.get('xPos')
        cz = lvl.get('zPos')
        if cx is None or cz is None:
            continue

        sections = {}
        for s in lvl.get('Sections', []):
            sy = s.get('Y')
            blocks = s.get('Blocks')
            if sy is None or not blocks:
                continue
            # 1.13+ 用 BlockStates 调色板，这里只处理 1.12 及以前的 Blocks 格式
            if isinstance(blocks, (bytes, bytearray)) and len(blocks) == 4096:
                sections[sy] = bytes(blocks)
        if sections:
            out[(cx, cz)] = sections
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('world_dir', help='Cuberite 的 world 目录（含 region/）')
    ap.add_argument('out_dir', help='输出目录')
    ap.add_argument('--dim', default='world', help='维度子目录名')
    ap.add_argument('--y-min', type=int, default=0)
    ap.add_argument('--y-max', type=int, default=15)
    args = ap.parse_args()

    region_dir = os.path.join(args.world_dir, 'region')
    if not os.path.isdir(region_dir):
        print(f'错误：{region_dir} 不存在', file=sys.stderr)
        return 1

    os.makedirs(args.out_dir, exist_ok=True)

    all_chunks = {}
    for f in sorted(glob.glob(os.path.join(region_dir, '*.mca'))):
        chunks = read_region(f)
        print(f'  {os.path.basename(f)}: {len(chunks)} 个区块')
        all_chunks.update(chunks)

    if not all_chunks:
        print('没有读到任何区块', file=sys.stderr)
        return 1

    # ── 输出 ──
    written = 0
    for (cx, cz), sections in all_chunks.items():
        # 收集 y 范围
        want = []
        for sy in range(args.y_min, args.y_max + 1):
            if sy in sections:
                want.append((sy, sections[sy]))

        if not want:
            continue

        buf = bytearray()
        buf += b'MCB1'
        buf += struct.pack('<ii', cx, cz)
        buf += struct.pack('<i', len(want))
        for sy, blocks in want:
            buf += struct.pack('<i', sy)
            buf += blocks

        fn = os.path.join(args.out_dir, f'c_{cx}_{cz}.bin')
        with open(fn, 'wb') as fp:
            fp.write(buf)
        written += 1

    print()
    print(f'✓ 输出 {written} 个区块到 {args.out_dir}')
    total = sum(os.path.getsize(os.path.join(args.out_dir, f))
                for f in os.listdir(args.out_dir) if f.endswith('.bin'))
    print(f'  总大小 {total / 1024 / 1024:.1f} MB')
    return 0


if __name__ == '__main__':
    sys.exit(main())
