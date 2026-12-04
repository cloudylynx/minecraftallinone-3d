extends CanvasLayer
## 主 HUD —— Minecraft 风格
##
## 布局（按使用频率分区）：
##   左上：种子信息（读） + 坐标（读）
##   顶部中央：维度切换（主世界/下界/末地）★ 高频，不放设置
##   右上：光影切换（关闭/标准/极致）★ 频繁对比，不放设置
##   右下：设置（低频：视距、灵敏度、重置）
##   底部：操作提示

const McButton = preload("res://scripts/mc_button.gd")

var _main: Node3D
var _seed_label: Label
var _coord_label: Label
var _fps_label: Label
var _dim_i: int = 0        # 0=主世界 1=下界 2=末地
var _quality_i: int = 2    # 0=关 1=标准 2=极致

const DIM_NAMES := ["主世界", "下界", "末地"]
const DIM_IDS := [0, -1, 1]
const QUALITY_NAMES := ["光影关", "标准", "极致"]

func _ready() -> void:
	_main = get_parent()
	_build_ui()

func _build_ui() -> void:
	# ── 左上：信息面板 ──
	var info_panel := PanelContainer.new()
	info_panel.position = Vector2(12, 12)
	info_panel.custom_minimum_size = Vector2(200, 0)
	var info_style := StyleBoxFlat.new()
	info_style.bg_color = Color(0.08, 0.08, 0.08, 0.78)
	info_style.border_color = Color(0.35, 0.35, 0.35)
	info_style.set_border_width_all(2)
	info_style.set_corner_radius_all(0)   # MC 风格：直角
	info_panel.add_theme_stylebox_override("panel", info_style)
	add_child(info_panel)

	var info_vbox := VBoxContainer.new()
	info_vbox.add_theme_constant_override("separation", 4)
	info_panel.add_child(info_vbox)

	_seed_label = _make_label("种子 0", 14)
	_coord_label = _make_label("X 0  Y 0  Z 0", 13)
	_fps_label = _make_label("FPS --", 12)
	info_vbox.add_child(_seed_label)
	info_vbox.add_child(_coord_label)
	info_vbox.add_child(_fps_label)

	# ── 顶部中央：维度切换（高频）──
	var dim_box := HBoxContainer.new()
	dim_box.add_theme_constant_override("separation", 6)
	dim_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	dim_box.position = Vector2(-180, 12)
	add_child(dim_box)

	for i in 3:
		var btn := McButton.new()
		btn.text = DIM_NAMES[i]
		btn.custom_minimum_size = Vector2(112, 42)
		btn.font_size = 15
		btn.base_color = Color(0.38, 0.38, 0.38) if i != 0 else Color(0.28, 0.48, 0.62)
		btn.pressed.connect(_on_dim_pressed.bind(i))
		dim_box.add_child(btn)

	# ── 右上：光影切换（高频）──
	var q_box := HBoxContainer.new()
	q_box.add_theme_constant_override("separation", 6)
	q_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	q_box.position = Vector2(-380, 12)
	add_child(q_box)

	for i in 3:
		var btn := McButton.new()
		btn.text = QUALITY_NAMES[i]
		btn.custom_minimum_size = Vector2(110, 40)
		btn.font_size = 13
		btn.base_color = Color(0.28, 0.48, 0.62) if i == 2 else Color(0.38, 0.38, 0.38)
		btn.pressed.connect(_on_quality_pressed.bind(i))
		q_box.add_child(btn)

	# ── 右下：设置（低频）──
	var settings_btn := McButton.new()
	settings_btn.text = "⚙ 设置"
	settings_btn.custom_minimum_size = Vector2(110, 44)
	settings_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	settings_btn.position = Vector2(-122, -56)
	settings_btn.pressed.connect(_open_settings)
	add_child(settings_btn)

	# ── 底部中央：操作提示 ──
	var hint := _make_label("拖动旋转 · 滚轮缩放 · 双击重置视角", 12)
	hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hint.position = Vector2(-160, -34)
	hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.65))
	add_child(hint)

func _make_label(text: String, fs: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", Color(1, 1, 1))
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	return l

func _on_dim_pressed(i: int) -> void:
	_dim_i = i
	print("[HUD] 切换维度 → %s" % DIM_NAMES[i])
	if _main and _main.has_method("switch_dimension"):
		_main.switch_dimension(DIM_IDS[i])

func _on_quality_pressed(i: int) -> void:
	_quality_i = i
	print("[HUD] 光影 → %s" % QUALITY_NAMES[i])
	if _main and _main.has_method("set_quality"):
		_main.set_quality(i)

func _open_settings() -> void:
	var dlg := AcceptDialog.new()
	dlg.title = "设置"
	dlg.dialog_hide_on_ok = true
	dlg.min_size = Vector2i(420, 300)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)

	# 视距
	var row1 := HBoxContainer.new()
	row1.add_child(_make_label("视距", 14))
	var slider := HSlider.new()
	slider.min_value = 2
	slider.max_value = 12
	slider.value = 5
	slider.custom_minimum_size = Vector2(200, 24)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var val_lbl := _make_label("5 区块", 13)
	slider.value_changed.connect(func(v: float):
		val_lbl.text = "%d 区块" % int(v)
		if _main and _main.has_method("set_load_radius"):
			_main.set_load_radius(int(v))
	)
	row1.add_child(slider)
	row1.add_child(val_lbl)
	vb.add_child(row1)

	# 相机灵敏度
	var row2 := HBoxContainer.new()
	row2.add_child(_make_label("灵敏度", 14))
	var s2 := HSlider.new()
	s2.min_value = 0.2
	s2.max_value = 3.0
	s2.step = 0.1
	s2.value = 1.0
	s2.custom_minimum_size = Vector2(200, 24)
	s2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v2 := _make_label("1.0×", 13)
	s2.value_changed.connect(func(v: float):
		v2.text = "%.1f×" % v
		if _main and "look_sensitivity" in _main:
			_main.look_sensitivity = v
	)
	row2.add_child(s2)
	row2.add_child(v2)
	vb.add_child(row2)

	vb.add_child(HSeparator.new())

	# 重置视角
	var reset_btn := McButton.new()
	reset_btn.text = "重置视角"
	reset_btn.custom_minimum_size = Vector2(180, 42)
	reset_btn.pressed.connect(func():
		if _main and _main.has_method("reset_camera"):
			_main.reset_camera()
		dlg.hide()
	)
	var rw := HBoxContainer.new()
	rw.alignment = BoxContainer.ALIGNMENT_CENTER
	rw.add_child(reset_btn)
	vb.add_child(rw)

	dlg.add_child(vb)
	add_child(dlg)
	dlg.popup_centered()

func _process(_dt: float) -> void:
	if _coord_label == null:
		return
	var cam := get_viewport().get_camera_3d()
	if cam:
		var p := cam.global_position
		_coord_label.text = "X %d  Y %d  Z %d" % [p.x, p.y, p.z]
	_fps_label.text = "FPS %d" % Engine.get_frames_per_second()

## 外部更新种子显示
func set_seed(s: int) -> void:
	if _seed_label:
		_seed_label.text = "种子 %d" % s
