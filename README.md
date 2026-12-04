# MinecraftAllInOne 3D

**真 3D 的 Minecraft 种子世界查看器** —— 不是 2D 贴图，是真的方块几何。

输入种子，在 3D 里自由飞行看你的世界：地形起伏、树木、村庄房屋、洞穴、水面。

---

## 这是什么

大部分种子地图工具（包括 wkd.gg、Chunkbase）都是 **2D 俯视贴图**：用生物群系数据上色，看不到高度、看不到建筑。

这个项目不同：

| | 传统工具 | 本项目 |
|---|---|---|
| 渲染 | 2D 贴图 | **真 3D 方块几何** |
| 地形高度 | 无 | **真实高度（Y 轴）** |
| 建筑 | 只有图标 | **真的能看到房屋、道路、火把** |
| 树 | 无 | **完整树方块** |
| 视角 | 只能平移 | **自由旋转、俯仰、缩放** |
| 深度 | 无 | **深度缓冲，无穿模** |
| 阴影 | 无 | **实时太阳阴影** |

---

## 技术架构

```
┌──────────────────────────────────────────┐
│  Cuberite（C++，Apache 2.0）            │
│  真正的 Minecraft 服务端，能生成方块世界  │
│  输入：种子 + 版本                        │
│  输出：world/region/*.mca（标准 MC 格式） │
└──────────────────────────────────────────┘
                    ↓ .mca 文件
┌──────────────────────────────────────────┐
│  mca_extract.py（Python）                │
│  解析 MCA → 提取方块数组 → .bin 格式      │
│  输出：每个区块一个 .bin（16×16×256）    │
└──────────────────────────────────────────┘
                    ↓ .bin 文件
┌──────────────────────────────────────────┐
│  Godot 4.7.2（3D 引擎）                  │
│  ├─ chunk_mesher.gd   只画暴露面 → 无穿模 │
│  ├─ world_loader.gd   读 .bin             │
│  ├─ main.gd           相机 + 光照         │
│  ├─ render_settings.gd 三档光影           │
│  ├─ mc_button.gd      Minecraft 风格按钮  │
│  └─ hud.gd            界面                │
└──────────────────────────────────────────┘
```

### 为什么用 Cuberite 而不是 cubiomes

我之前的 Flutter 版用的是 [cubiomes](https://github.com/Cubitect/cubiomes)（MIT），它只能算**生物群系和结构坐标**，给不了方块数据。

要看真建筑，必须用能生成方块的实现。**Cuberite 是唯一成熟的 Apache 2.0 开源选择。**

---

## 快速开始

### 1. 编译 Cuberite

```bash
git clone --depth 1 https://github.com/cuberite/cuberite.git
cd cuberite
git submodule update --init --depth 1
mkdir build && cd build
cmake .. -DCMAKE_BUILD_TYPE=Release
make -j$(nproc)
```

产物：`build/Server/Cuberite`（约 12 MB）

### 2. 生成世界

```bash
mkdir my-world && cd my-world
cp ../cuberite/build/Server/Cuberite .
ln -s ../cuberite/build/Server/Prefabs .
ln -s ../cuberite/build/Server/Protocol .

# 首次启动会生成配置并创建世界
./Cuberite
# Ctrl+C 停止
```

世界文件在 `world/`、`world_nether/`、`world_the_end/`

### 3. 提取区块数据

```bash
cd MinecraftAllInOne3D
python3 tools/mca_extract.py /path/to/my-world/world data/chunks --y-min 0 --y-max 6
python3 tools/mca_extract.py /path/to/my-world/world_nether data/world_nether
python3 tools/mca_extract.py /path/to/my-world/world_the_end data/world_the_end
```

### 4. 在 Godot 里打开

需要 **Godot 4.7.2**（[下载](https://godotengine.org/download)）

```bash
godot --path . 
```

或者用命令行导出：

```bash
godot --headless --path . --export-debug "Android" build/app.apk
```

---

## 按键操作

| 操作 | 功能 |
|---|---|
| 鼠标左键拖动 | 旋转视角 |
| 滚轮 | 缩放 |
| 双击 | 重置视角 |
| 触摸拖动 | 旋转（移动端） |
| 双指缩放 | 缩放（移动端） |

**界面按钮**

```
┌─────────────────────────────────────────────┐
│ 种子 0          [主世界][下界][末地]  [光影关][标准][极致] │
│ X 58 Y 86 Z -76                             │
│ FPS 60                                      │
│                                             │
│              （3D 世界）                     │
│                                             │
│                          [⚙ 设置]           │
│ 拖动旋转 · 滚轮缩放 · 双击重置视角            │
└─────────────────────────────────────────────┘
```

维度切换和光影切换放在外面（高频操作），视距/灵敏度/重置视角在设置里（低频）。

---

## 光影档位

| 档位 | 效果 | 适用 |
|---|---|---|
| **关闭** | 无 AO、无 Bloom、无雾 | 低端机、省电 |
| **标准** | SSAO + Bloom + 软阴影 + 大气雾 | 大多数设备 |
| **极致** | 更强 AO + 更强 Bloom + 更浓雾 | 桌面/高端机 |

**技术说明**：Godot 4 的 SDFGI / SSIL / SSR / 体积雾在 `gl_compatibility` 渲染器下不可用，所以"极致"档是用加强版 SSAO + Bloom + Fog 模拟的。如果切换到 `forward_plus` 渲染器（需要 Vulkan），这三档会自动启用完整特效。

---

## 已知限制

### 1. Cuberite 只支持 MC 1.8 ~ 1.14.4

```
✓ 能生成：1.8 / 1.9 / 1.10 / 1.11 / 1.12 / 1.13 / 1.14 的真方块世界
✗ 不能生成：1.15+ 的世界
```

Cuberite 的 3D 噪声地形（`Noise3DGenerator`）源码注释写着 `obsolete and unmaintained`（废弃且无人维护）。

**1.18+ 支持需要另找数据源**（候选：Misode/mcmeta 的官方世界生成数据 + 自己实现密度函数）。这部分**还没做**。

### 2. Android 模拟器跑不了

**如果你用 Android 模拟器（AVD），会黑屏。** 原因：

```
Android 模拟器的 SwiftShader 软件 GPU：
  GL_MAX_FRAGMENT_UNIFORM_VECTORS = 261

Godot 4 的着色器需要 300+ 个 uniform
→ SceneShaderGLES3 编译失败
→ 黑屏/白屏
```

**这是模拟器驱动的硬限制，改代码绕不过去。**

真机（高通 Adreno / 联发科 Mali / 苹果 GPU）都是 1024+，没问题。

**需要用真机测试。**

### 3. 需要自己生成区块数据

仓库里**不含** `.bin` 区块数据（约 39 MB），需要你用自己的种子生成 —— 见上面"快速开始"。

这是设计选择：数据跟种子绑定，每个人想看的世界不同。

---

## 实测数据

以下是我在本机测的（Intel i5-6500 + GTX 960，但跑的是 llvmpipe 软件渲染）：

| 项目 | 数值 |
|---|---|
| Cuberite 编译 | 约 4 分钟（4 核） |
| 世界生成（4 region） | 约 40 秒 |
| MCA → .bin 提取（484 区块） | 约 15 秒，输出 12 MB |
| 单区块网格生成 | 约 0.5 秒（16×16×256 = 65,536 方块） |
| 36 区块加载 | 约 20 秒 |
| **FPS** | **1（llvmpipe 软件渲染）** |

⚠️ **FPS 1 是软件渲染的结果，不代表真机性能。** 有真 GPU 的话，36 个区块应该能跑 60 FPS。

---

## 项目结构

```
.
├── project.godot          Godot 项目配置
├── export_presets.cfg     Android 导出预设
├── scenes/
│   └── main.tscn          主场景
├── scripts/
│   ├── main.gd            相机、光照、区块加载
│   ├── chunk_mesher.gd    方块 → 网格（只画暴露面）
│   ├── world_loader.gd    .bin 读取
│   ├── render_settings.gd 三档光影
│   ├── mc_button.gd       Minecraft 风格按钮
│   └── hud.gd             界面
├── tools/
│   ├── mca_extract.py     .mca → .bin
│   └── find_village.py    找建筑密集区
├── data/
│   ├── chunks/            主世界数据（自己生成）
│   ├── world_nether/      下界数据
│   └── world_the_end/     末地数据
├── LICENSE
└── README.md
```

---

## 踩过的坑

| 坑 | 原因 | 解法 |
|---|---|---|
| 方块全是碎片 | 顶点绕序错了，法线朝内被背面剔除 | 严格按 Godot 的 CW 正面向重排 |
| 黑色棋盘斑块 | 阴影痤疮（shadow acne） | `shadow_bias=0.03`、`normal_bias=2.0`、4 级分割、距离缩到 40m |
| 水面对水画面 | 同种透明方块之间也生成了面 | 加判断：`nb_id == id && is_transparent(id)` 就跳过 |
| 水面全是黑色横条 | SSR 在软件渲染下的伪影 | 关掉 SSR |
| 相机钻进地形 | pitch 计算错误 | 改球坐标 `horiz=cos(pitch)*d, vert=sin(pitch)*d` |
| initState 黑屏 | （Flutter 版遗留）在 build 阶段读 size | 改 postFrameCallback |
| APK 里没有数据 | Godot 不打包未知扩展名 | `include_filter="*.bin"` |
| APK 装不上虚拟机 | 只打了 arm64，虚拟机是 x86_64 | 同时开 `architectures/x86_64=true` |
| Android 黑屏/白屏 | SwiftShader 的 261 uniform 限制 | 用真机；或改纯色天空能救一部分 |

---

## 致谢

- **[Cuberite](https://github.com/cuberite/cuberite)** —— 世界生成的核心。Apache 2.0。
  没有它，这个项目不存在。
- **[Godot Engine](https://godotengine.org)** —— 3D 引擎。MIT。
- **Minecraft 社区** —— 方块 ID 表、颜色参考。

---

## 许可

MIT © 2026 cloudylynx

第三方组件许可见 [LICENSE](LICENSE)。

---

## 免责声明

本项目与 Mojang Studios / Microsoft 无关。
"Minecraft" 是 Mojang Studios 的商标。
本项目**不包含**任何 Minecraft 的游戏资源（纹理、音效、代码），
方块颜色是按官方配色手工近似的。
