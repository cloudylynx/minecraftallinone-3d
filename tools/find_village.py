#!/usr/bin/env python3
"""在 .bin 区块数据里找村庄，输出坐标供相机对准"""
import struct, os, sys, glob
from collections import Counter

VILLAGE_BLOCKS = {5, 4, 44, 126, 20, 64, 85, 50, 54, 58, 134, 135, 136}

def scan(d):
    results = []
    for f in glob.glob(os.path.join(d, 'c_*.bin')):
        data = open(f, 'rb').read()
        if data[:4] != b'MCB1': continue
        cx, cz = struct.unpack('<ii', data[4:12])
        ycount = struct.unpack('<i', data[12:16])[0]
        off = 16
        hits = 0
        ys = []
        for _ in range(ycount):
            sy = struct.unpack('<i', data[off:off+4])[0]
            blocks = data[off+4:off+4+4096]
            for idx, b in enumerate(blocks):
                if b in VILLAGE_BLOCKS:
                    hits += 1
                    ys.append(sy*16 + idx // 256)
            off += 4 + 4096
        if hits >= 40:
            results.append((hits, cx, cz, min(ys) if ys else 0, max(ys) if ys else 0))
    results.sort(reverse=True)
    return results

if __name__ == '__main__':
    d = sys.argv[1] if len(sys.argv) > 1 else 'data/chunks'
    r = scan(d)
    print(f'═══ {d} 找到 {len(r)} 个建筑区块 ═══')
    for hits, cx, cz, ymin, ymax in r[:10]:
        print(f'  区块({cx:4d},{cz:4d})  {hits:4d} 方块  Y={ymin}~{ymax}')
        print(f'    → 相机建议: ({cx*16+8}, {ymin+15}, {cz*16+8})')
