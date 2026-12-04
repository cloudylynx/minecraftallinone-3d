extends RefCounted
## 渲染设置 —— 光影档位
##
## 设计目标：超过 wkd.gg 的视觉表现
##   - 三档光影：关闭 / 标准 / 极致
##   - 设置面板可切换
##   - 移动端自动降档

class_name RenderSettings

enum Quality { OFF, STANDARD, ULTRA }

## 应用光影设置到 Environment
static func apply(env: Environment, q: int) -> void:
	match q:
		Quality.OFF:
			_apply_off(env)
		Quality.STANDARD:
			_apply_standard(env)
		Quality.ULTRA:
			_apply_ultra(env)

## ── 关闭：纯基础光照，最省性能 ──
static func _apply_off(env: Environment) -> void:
	env.ssao_enabled = false
	env.ssil_enabled = false
	env.ssr_enabled = false
	env.sdfgi_enabled = false
	env.glow_enabled = false
	env.volumetric_fog_enabled = false
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR

## ── 标准：AO + 柔和阴影 + Bloom（平衡）──
static func _apply_standard(env: Environment) -> void:
	# 环境光遮蔽：让方块接缝有暗部，立刻立体
	env.ssao_enabled = true
	env.ssao_radius = 1.2
	env.ssao_intensity = 1.6
	env.ssao_power = 1.4
	env.ssao_detail = 0.6
	env.ssao_horizon = 0.08
	env.ssao_sharpness = 0.98

	# Bloom：阳光/岩浆的辉光
	env.glow_enabled = true
	env.glow_intensity = 0.3
	env.glow_strength = 1.0
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.2
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT

	# 色调映射：ACES 让高光不过曝
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.95
	env.tonemap_white = 12.0

	# 大气散射（天空更好看）
	env.fog_enabled = true
	env.fog_light_color = Color(0.72, 0.83, 0.95)
	env.fog_density = 0.0006
	env.fog_sky_affect = 0.05

	# 其余关掉
	env.ssil_enabled = false
	env.ssr_enabled = false
	env.sdfgi_enabled = false
	env.volumetric_fog_enabled = false

## ── 极致：AO + 强 Bloom + 大气雾（Compatibility 上限）──
static func _apply_ultra(env: Environment) -> void:
	_apply_standard(env)

	# Compatibility 不支持 SDFGI/SSIL/SSR/体积雾
	# 用更强的 SSAO + Bloom + 雾来补偿
	env.ssao_radius = 2.0
	env.ssao_intensity = 2.2
	env.ssao_power = 2.0
	env.ssao_detail = 0.8
	env.ssao_horizon = 0.12
	env.ssao_sharpness = 0.99

	env.glow_intensity = 0.55
	env.glow_bloom = 0.06
	env.glow_hdr_threshold = 0.9

	env.fog_enabled = true
	env.fog_density = 0.0012
	env.fog_light_color = Color(0.75, 0.85, 0.98)

	env.sdfgi_enabled = false
	env.ssil_enabled = false
	env.ssr_enabled = false
	env.volumetric_fog_enabled = false

## 根据平台自动选档位
static func auto_quality() -> int:
	if OS.has_feature("mobile"):
		return Quality.STANDARD
	# 桌面默认极致（可在设置里降）
	return Quality.ULTRA

static func display_name(q: int) -> String:
	match q:
		Quality.OFF: return "关闭"
		Quality.STANDARD: return "标准"
		Quality.ULTRA: return "极致"
	return "?"
