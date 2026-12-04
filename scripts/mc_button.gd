extends Button
## Minecraft 风格按钮
##
## 特征（照着 MC 的 GUI 做）：
##   1. 3D 斜面：上/左亮边，下/右暗边
##   2. 悬停时整体变亮（MC 的 hover 效果）
##   3. 按下时斜面反过来（凹陷感）
##   4. 灰色石质感底
##   5. 文字有阴影（MC 的文字有 1px 偏移暗影）

@export var base_color: Color = Color(0.42, 0.42, 0.42)
@export var hover_color: Color = Color(0.52, 0.55, 0.58)
@export var pressed_color: Color = Color(0.32, 0.32, 0.32)
@export var border_light: Color = Color(0.68, 0.68, 0.68)
@export var border_dark: Color = Color(0.18, 0.18, 0.18)
@export var bevel: float = 3.0
@export var font_size: int = 16

var _hovered := false
var _pressed_state := false

func _ready() -> void:
	custom_minimum_size = Vector2(120, 44)
	focus_mode = Control.FOCUS_NONE
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	# 清掉默认样式，全部自己画
	for s in ["normal", "hover", "pressed", "focus", "disabled"]:
		add_theme_stylebox_override(s, StyleBoxEmpty.new())

	# 文字
	add_theme_font_size_override("font_size", font_size)
	add_theme_color_override("font_color", Color(1, 1, 1))
	add_theme_color_override("font_shadow_color", Color(0.25, 0.25, 0.25, 0.9))
	add_theme_constant_override("shadow_offset_x", 2)
	add_theme_constant_override("shadow_offset_y", 2)

	mouse_entered.connect(func(): _hovered = true; queue_redraw())
	mouse_exited.connect(func(): _hovered = false; queue_redraw())
	button_down.connect(func(): _pressed_state = true; queue_redraw())
	button_up.connect(func(): _pressed_state = false; queue_redraw())

func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var down := _pressed_state

	# ── 底 ──
	var bg: Color
	if down:
		bg = pressed_color
	elif _hovered:
		bg = hover_color
	else:
		bg = base_color
	draw_rect(r, bg, true)

	# ── 3D 斜面 ──
	var b := bevel
	if not down:
		# 未按下：上/左亮，下/右暗（凸起）
		draw_rect(Rect2(0, 0, size.x, b), border_light, true)                    # 上
		draw_rect(Rect2(0, 0, b, size.y), border_light, true)                    # 左
		draw_rect(Rect2(0, size.y - b, size.x, b), border_dark, true)            # 下
		draw_rect(Rect2(size.x - b, 0, b, size.y), border_dark, true)            # 右
		# 内层高光
		draw_rect(Rect2(b, b, size.x - 2*b, 1), border_light.darkened(0.15), true)
	else:
		# 按下：反过来的斜面（凹陷）
		draw_rect(Rect2(0, 0, size.x, b), border_dark, true)
		draw_rect(Rect2(0, 0, b, size.y), border_dark, true)
		draw_rect(Rect2(0, size.y - b, size.x, b), border_light.darkened(0.3), true)
		draw_rect(Rect2(size.x - b, 0, b, size.y), border_light.darkened(0.3), true)

	# ── 文字（带 1px 偏移模拟 MC 阴影）──
	var txt := text
	if txt.is_empty():
		return
	var font := get_theme_default_font()
	if font == null:
		return
	var fs := font_size
	var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var th := font.get_height(fs)
	var tx := (size.x - tw) / 2
	var ty := (size.y + th * 0.62) / 2
	if down:
		ty += 1

	# 阴影
	draw_string(font, Vector2(tx + 2, ty + 2), txt,
		HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.25, 0.25, 0.25, 0.9))
	# 正文
	draw_string(font, Vector2(tx, ty), txt,
		HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1))
