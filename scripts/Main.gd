extends Node2D
## 命运轮盘 · 古卡牌像素炼金
## 单场景：轮盘(16/8/4) + 中心四武器格 + 武器栏 + 卡牌背包 + 开始按钮 + 成功率表

const Cfg := preload("res://scripts/Cfg.gd")
const Art := preload("res://scripts/Art.gd")
const Sfx := preload("res://scripts/Sfx.gd")

# ---------------- 布局 ----------------
const W := 640.0
const H := 360.0
const CX := 172.0
const CY := 182.0
const R_DISC := 45.0
const R_IN0 := 47.0
const R_IN1 := 70.5
const R_MID0 := 74.0
const R_MID1 := 97.0
const R_OUT0 := 100.5
const R_OUT1 := 124.0
const R_BEZ := 130.0
const SLOT_R := [112.0, 85.0, 58.5]      # [外, 中, 内]
const SLOT_D := [18.0, 16.0, 15.0]

# ---------------- 运行时 ----------------
var font: Font
var text_soft := 0.85                # 文字柔化 0..1
var qual := 1                          # 0 像素 / 1 中间 / 2 清晰
var tex_ptr: Texture2D
var tex_grid: Texture2D
var tex_cdisc: Texture2D
var base_tex: Texture2D
var ring_tex: Array = []
var deck: Array = []
var rings: Array = [[], [], []]
var vault: Array = []
var equipped: Array = []
var master_uid := -1

var deck_page := 0
var vault_page := 0
var vault_filter := -1   # -1 全部 / 0..3 稀有度
var reset_armed := false
var reset_t := 0.0
var deck_filter := -1    # -1 全部 / 0 金 / 1 红 / 2 蓝

var t := 0.0
var state := 0
var angles := [0.0, 0.0, 0.0]
var spin_t := 0.0
const SPIN_DUR := [2.6, 3.4, 4.2]   # 外/中/内，参考 SwordRain 版
const SPIN_OFF := [0.0, 0.35, 0.7]  # 三层错峰启动
const IDLE_SPD := [0.013, -0.022, 0.038]  # 待机空转：外慢、中反、内快
var spin_from := [0.0, 0.0, 0.0]
var spin_to := [0.0, 0.0, 0.0]
var hit := [-1, -1, -1]
var last_hit_cards: Array = []
var reveal: Dictionary = {}
var reveal_t := 0.0

var forges := 0
var combo := 0
var best := 0
var toast := ""
var toast_t := 0.0
var flash := 0.0
var shake := 0.0
var particles: Array = []

# ---- 转动特效状态 ----
var speeds := [0.0, 0.0, 0.0]        # 每环瞬时速度 0..1
var lock_flash := [0.0, 0.0, 0.0]    # 每环落定闪白
var lock_done := [false, false, false]
var rays := 0.0                       # 开奖放射光芒强度
var wave := 0.0                       # 开奖冲击波
var ptr_ang := 0.0                    # 指针摆角
var ptr_vel := 0.0                    # 指针角速度
var sweep_seed := [0.0, 0.0, 0.0]

var hot: Array = []

# ---- 音频 ----
var sfx_players: Array = []
var sfx_next := 0
var hum: AudioStreamPlayer
var tick_cd := 0.0
var muted := false

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for i in 8:
		var sp := AudioStreamPlayer.new()
		sp.volume_db = -4.0
		add_child(sp)
		sfx_players.append(sp)
	hum = AudioStreamPlayer.new()
	hum.stream = Sfx.make_hum()
	hum.volume_db = -15.0
	add_child(hum)
	call_deferred("_prewarm_sfx")
	_apply_quality()
	tex_ptr = load("res://art/0.png")
	tex_grid = load("res://art/11.png")
	tex_cdisc = load("res://art/12.png")

	for k in 3:
		var n: int = Cfg.RING_COUNT[k]
		rings[k] = []
		for i in n:
			rings[k].append({})

	var w0 := Cfg.build_weapons()
	var uid := 0
	for w in w0:
		var d: Dictionary = w.duplicate(true)
		d["uid"] = uid
		vault.append(d)
		uid += 1
	for i in mini(4, vault.size()):
		equipped.append(vault[i]["uid"])
	master_uid = equipped[0] if equipped.size() > 0 else -1

	deck = []
	for c in Cfg.build_deck():
		deck.append(c)
	if _load():
		pass


	var bw := _bake_rings()
	base_tex = bw[0]
	ring_tex = [bw[1], bw[2], bw[3]]
	queue_redraw()
	_dbg_boot()

func _apply_quality() -> void:
	var win := get_window()
	if qual == 0:
		win.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	else:
		win.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	font = _load_font(qual == 2)
	text_soft = 0.0 if (qual == 0 or qual == 2) else 0.85
	queue_redraw()

func _load_font(crisp: bool = false) -> Font:
	var d := DirAccess.open("res://font")
	if d != null:
		d.list_dir_begin()
		var fn := d.get_next()
		while fn != "":
			var low := fn.to_lower()
			if low.ends_with(".ttf") or low.ends_with(".otf"):
				var ff := FontFile.new()
				ff.load_dynamic_font("res://font/" + fn)
				ff.antialiasing = TextServer.FONT_ANTIALIASING_GRAY if crisp else TextServer.FONT_ANTIALIASING_NONE
				ff.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO if crisp else TextServer.SUBPIXEL_POSITIONING_DISABLED
				ff.hinting = TextServer.HINTING_NONE
				d.list_dir_end()
				return ff
			fn = d.get_next()
		d.list_dir_end()
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray([
		"Microsoft YaHei UI", "Microsoft YaHei", "SimSun", "SimHei",
		"Noto Sans CJK SC", "Source Han Sans SC", "PingFang SC", "Hiragino Sans GB",
	])
	sf.antialiasing = TextServer.FONT_ANTIALIASING_GRAY if crisp else TextServer.FONT_ANTIALIASING_NONE
	sf.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO if crisp else TextServer.SUBPIXEL_POSITIONING_DISABLED
	return sf

# ================= 烘焙静态轮盘 =================
func _bake_rings() -> Array:
	# 底：暗盘面 + 外护环（不随环转动）
	var sz := int(R_BEZ * 2.0 + 8.0)
	var base := Image.create_empty(sz, sz, false, Image.FORMAT_RGBA8)
	base.fill(Color(0, 0, 0, 0))
	var c := sz / 2.0
	var ink: Color = Cfg.PAL["ink"]
	var gold: Color = Cfg.PAL["gold"]
	var dark: Color = ink.lerp(Cfg.PAL["bg2"], 0.45)
	for y in sz:
		for x in sz:
			var dx := x + 0.5 - c
			var dy := y + 0.5 - c
			var r := sqrt(dx * dx + dy * dy)
			if r > R_BEZ:
				continue
			var col := dark
			if r > R_OUT1:
				col = ink
				if absf(r - (R_BEZ - 1.5)) < 0.9:
					col = Cfg.PAL["gold_hi_dk"]
				if absf(r - (R_OUT1 + 1.5)) < 0.9:
					col = Cfg.PAL["gold_hi"]
			elif r <= R_DISC:
				col = Cfg.PAL["cream"]
			base.set_pixel(x, y, col)
	for i in 16:
		var a := TAU * i / 16.0
		Art._disc(base, int(c + sin(a) * (R_BEZ - 3.5)), int(c - cos(a) * (R_BEZ - 3.5)), 1, Cfg.PAL["gold_lt"])

	# 三条环带：各自一张贴图，独立旋转
	var out: Array = [ImageTexture.create_from_image(base)]
	var rsz := int(R_OUT1 * 2.0 + 6.0)
	var rc2 := rsz / 2.0
	var spec := [[R_OUT0, R_OUT1, Cfg.PAL["gold_hi"], 16, 4], [R_MID0, R_MID1, Cfg.PAL["red"], 8, 5], [R_IN0, R_IN1, Cfg.PAL["blue"], 4, 5]]
	for k in 3:
		var lo: float = spec[k][0]
		var hi: float = spec[k][1]
		var band: Color = spec[k][2]
		var step: float = TAU / float(spec[k][3])
		var md: int = spec[k][4]
		var im := Image.create_empty(rsz, rsz, false, Image.FORMAT_RGBA8)
		im.fill(Color(0, 0, 0, 0))
		for y in rsz:
			for x in rsz:
				var dx := x + 0.5 - rc2
				var dy := y + 0.5 - rc2
				var r := sqrt(dx * dx + dy * dy)
				if r < lo or r > hi:
					continue
				var a := atan2(dx, -dy)
				var col := band
				var tp := clampf((r - lo) / maxf(hi - lo, 0.001), 0.0, 1.0)
				var bev := 1.0 - absf(tp * 2.0 - 1.0)
				col = col.lerp(col.lightened(0.22), bev * 0.55)
				if (x % md == 0) and (y % md == 0):
					col = col.darkened(0.14)
				var f := fposmod(a / step, 1.0)
				if minf(f, 1.0 - f) * step * r < 1.1:
					col = ink
				if r - lo < 0.9 or hi - r < 0.9:
					col = ink
				im.set_pixel(x, y, col)
		out.append(ImageTexture.create_from_image(im))
	return out

# ================= 主循环 =================
func _process(delta: float) -> void:
	t += delta
	if toast_t > 0.0:
		toast_t -= delta
	if reset_armed:
		reset_t -= delta
		if reset_t <= 0.0:
			reset_armed = false
	flash = maxf(0.0, flash - delta * 2.2)
	shake = maxf(0.0, shake - delta * 3.0)
	if state == 1:
		spin_t += delta
		var done := 0
		var crossed := 0
		var fast := 0.0
		for k in 3:
			var tt := clampf((spin_t - float(SPIN_OFF[k])) / float(SPIN_DUR[k]), 0.0, 1.0)
			if tt >= 1.0:
				done += 1
			var e := 1.0 - pow(1.0 - tt, 3.0)
			var na: float = lerpf(spin_from[k], spin_to[k], e)
			var seg := TAU / float(Cfg.RING_COUNT[k])
			crossed += int(absf(na - float(angles[k])) / seg)
			angles[k] = na
			fast = maxf(fast, e)
			# 瞬时角速度（三次缓出的导数），归一化到 0..1
			speeds[k] = clampf(3.0 * pow(1.0 - tt, 2.0) / 3.0, 0.0, 1.0) if tt < 1.0 else 0.0
			# 该环刚锁死：闪白 + 二级震动 + 火花
			if tt >= 1.0 and not lock_done[k]:
				lock_done[k] = true
				lock_flash[k] = 1.0
				shake = maxf(shake, 1.6)
				ptr_vel += -7.0 + 2.0 * float(k)
				var rc: Color = Cfg.PAL[Cfg.BAND_COL[k]]
				var sp: Vector2 = Vector2(CX, CY) + Vector2(0, -1) * SLOT_R[k]
				for i in 10:
					var aa := randf() * TAU
					particles.append({
						"pos": sp + Vector2(sin(aa), -cos(aa)) * SLOT_D[k] * 0.5,
						"vel": Vector2(sin(aa), -cos(aa)) * randf_range(30.0, 90.0),
						"life": randf_range(0.18, 0.40), "max": 0.40,
						"col": rc.lightened(0.45), "sz": randf_range(1.0, 2.4),
					})
		tick_cd -= delta
		if crossed > 0 and tick_cd <= 0.0:
			tick_cd = 0.028
			_play("tick%d" % clampi(int((1.0 - fast) * 8.0), 0, 8))
			_spawn_spark(Vector2(CX, CY - R_BEZ + 3.0), 2 + int(2.0 * (1.0 - fast)))
		if hum != null and hum.playing:
			hum.pitch_scale = clampf(0.75 + (1.0 - fast) * 0.75, 0.75, 1.6)
		if done == 3:
			_on_spin_end()
	elif state == 2:
		reveal_t += delta
	else:
		# 待机时三层各自空转：不同速度 + 中间层反向，做出层次/视差感
		for k in 3:
			angles[k] = fposmod(angles[k] + delta * float(IDLE_SPD[k]), TAU)
	# 弹簧指针：轮子转得越快，指针被铆钉顶开越多；停下后回弹、抖动
	var wsum := 0.0
	for k in 3:
		wsum = maxf(wsum, float(speeds[k]))
	var ptarget := -0.46 * wsum
	var pacc := 260.0 * (ptarget - ptr_ang) - 19.0 * ptr_vel
	ptr_vel += pacc * delta
	ptr_ang += ptr_vel * delta
	ptr_ang = clampf(ptr_ang, -0.34, 0.34)
	if state == 0:
		ptr_ang = ptr_ang * 0.92 + sin(t * 1.7) * 0.0016
	_update_particles(delta)
	for k in 3:
		lock_flash[k] = maxf(0.0, float(lock_flash[k]) - delta * 1.9)
	rays = maxf(0.0, rays - delta * 1.35)
	wave = maxf(0.0, wave - delta * 1.05)
	queue_redraw()

## 指针处迸出的火花
func _spawn_spark(p: Vector2, n: int) -> void:
	for i in n:
		var a := randf_range(-1.15, 1.15)
		var s := randf_range(30.0, 85.0)
		particles.append({
			"pos": p,
			"vel": Vector2(sin(a) * s, absf(cos(a)) * s * 0.75),
			"life": randf_range(0.13, 0.30), "max": 0.30,
			"col": Color(1.0, randf_range(0.74, 0.96), 0.38),
			"sz": randf_range(0.9, 2.0),
		})
	if particles.size() > 260:
		particles = particles.slice(particles.size() - 260)

func _update_particles(delta: float) -> void:
	var alive: Array = []
	for q in particles:
		q["life"] = float(q["life"]) - delta
		if float(q["life"]) <= 0.0:
			continue
		q["pos"] = q["pos"] + q["vel"] * delta
		q["vel"] = q["vel"] * 0.94
		alive.append(q)
	particles = alive

func _draw_particles() -> void:
	for q in particles:
		var mx: float = maxf(0.001, float(q["max"]))
		var f: float = clampf(float(q["life"]) / mx, 0.0, 1.0)
		var col: Color = q["col"]
		col.a = f * 0.95
		draw_circle(q["pos"], float(q["sz"]) * (0.35 + 0.65 * f), col)

# ================= 绘制 =================
func _draw() -> void:
	hot.clear()
	_draw_bg()
	var sh := Vector2(randf_range(-1.0, 1.0) * shake, randf_range(-1.0, 1.0) * shake)
	if shake < 0.01:
		sh = Vector2.ZERO
	draw_set_transform(sh, 0.0, Vector2.ONE)
	_draw_wheel()
	if state == 2:
		_draw_scrim(clampf(reveal_t * 4.0, 0.0, 1.0))
	_draw_rays()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_hud()
	_draw_vault()
	_draw_deck()
	_draw_bottom()
	if state == 2:
		_draw_reveal()
	_draw_particles()
	if wave > 0.01:
		var rr: float = 40.0 + (1.0 - wave) * 300.0
		draw_arc(Vector2(CX, CY), rr, 0.0, TAU, 72, Color(1.0, 0.88, 0.45, wave * 0.55), 2.0 + 4.0 * wave, true)
		draw_arc(Vector2(CX, CY), rr * 0.86, 0.0, TAU, 72, Color(1.0, 0.96, 0.85, wave * 0.35), 1.0 + 2.0 * wave, true)
	if flash > 0.01:
		draw_rect(Rect2(0, 0, W, H), Color(1.0, 0.95, 0.8, flash * 0.30))
	if toast_t > 0.0:
		_txt_c(W * 0.5, 320, toast, 11, Color(1, 0.9, 0.7, clampf(toast_t, 0.0, 1.0)))

func _draw_bg() -> void:
	draw_rect(Rect2(0, 0, W, H), Cfg.PAL["bg"])
	draw_texture_rect(Art.dotgrid(), Rect2(0, 0, W, H), true, Color(1, 1, 1, 0.045))

func _draw_wheel() -> void:
	var c := Vector2(CX, CY)
	draw_circle(c, R_BEZ + 6.0, Color(0.85, 0.65, 0.2, 0.05 + 0.02 * sin(t * 2.0)))
	draw_texture_rect(base_tex, Rect2(c - Vector2(R_BEZ + 4, R_BEZ + 4), Vector2((R_BEZ + 4) * 2, (R_BEZ + 4) * 2)), false)

	# 三条环带按各自角度旋转
	var rsz: float = R_OUT1 * 2.0 + 6.0
	for k in 3:
		draw_set_transform(c, float(angles[k]), Vector2.ONE)
		draw_texture_rect(ring_tex[k], Rect2(Vector2(-rsz * 0.5, -rsz * 0.5), Vector2(rsz, rsz)), false)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	for rk in 3:
		var n: int = Cfg.RING_COUNT[rk]
		var step := TAU / n
		var rc: Color = Cfg.PAL[Cfg.BAND_COL[rk]]
		var rot: float = float(angles[rk])
		for i in n:
			var a := (float(i) + 0.5) * step + rot
			var p: Vector2 = c + Vector2(sin(a), -cos(a)) * SLOT_R[rk]
			var d: float = SLOT_D[rk]
			var card: Dictionary = rings[rk][i]
			draw_circle(p, d * 0.5 + 1.5, Cfg.PAL["ink"])
			if card.is_empty():
				draw_circle(p, d * 0.5, Cfg.PAL["cream"])
				draw_circle(p, d * 0.5 - 2.0, Cfg.PAL["cream2"].darkened(0.05))
				var k2 := 3.0
				draw_rect(Rect2(p.x - k2, p.y - 1, k2 * 2.0, 2.0), rc.darkened(0.1))
				draw_rect(Rect2(p.x - 1, p.y - k2, 2.0, k2 * 2.0), rc.darkened(0.1))
			else:
				draw_circle(p, d * 0.5, rc.lightened(0.18))
				var ic := Art.card_icon(card["ring"], card["g"])
				var s: float = d * 1.04
				draw_texture_rect(ic, Rect2(p - Vector2(s, s) * 0.5, Vector2(s, s)), false)
				hot.append({"r": Rect2(p - Vector2(d, d) * 0.62, Vector2(d, d) * 1.24), "k": "slot", "rk": rk, "i": i})

	if state == 2 or (state == 1 and spin_t > float(SPIN_DUR[2]) - 0.4):
		_draw_hit_beam()

	# 中心：米白圆盘 + 2x2 武器格（比原先小 20%）
	draw_circle(c, R_DISC + 1.5, Cfg.PAL["ink"])
	draw_circle(c, R_DISC, Cfg.PAL["cream"])
	draw_circle(c, R_DISC - 2.0, Cfg.PAL["cream2"].darkened(0.03))
	var bars := [Cfg.PAL["blue"], Cfg.PAL["red"], Cfg.PAL["green"], Cfg.PAL["gold"]]
	var cells := [Vector2(-13.5, -13.5), Vector2(13.5, -13.5), Vector2(-13.5, 13.5), Vector2(13.5, 13.5)]
	for i in 4:
		var cell: Vector2 = cells[i]
		var p: Vector2 = c + cell
		var cr := Rect2(p - Vector2(13, 13), Vector2(26, 26))
		draw_rect(cr, Cfg.PAL["ink"])
		draw_rect(cr.grow(-2.0), Cfg.PAL["cream"])
		draw_rect(Rect2(cr.position.x + 2, cr.end.y - 5, 22, 3), bars[i])
		var wd: Dictionary = {}
		if i < equipped.size():
			wd = _weapon_by_uid(equipped[i])
		if not wd.is_empty():
			var ic2 := Art.weapon_icon(wd["cat"], wd["r"])
			draw_texture_rect(ic2, Rect2(p - Vector2(9.5, 11.0), Vector2(19, 19)), false)
			if wd["uid"] == master_uid:
				draw_rect(cr.grow(1), Cfg.PAL["gold_lt"], false, 2)
			hot.append({"r": cr.grow(2), "k": "equip", "uid": wd["uid"]})

	# 转动特效（速度线 / 扫光 / 落定闪白）
	_draw_spin_fx()

	# 指针（弹簧式：被卡槽顶开后回弹）
	var tip_y := CY - R_BEZ + 2.0
	var ph := 34.0
	var pw := 19.0
	var pivot := Vector2(CX, tip_y - ph + 3.0)
	var vib := 0.0
	if state == 1:
		var wv: float = maxf(speeds[0], maxf(speeds[1], speeds[2]))
		vib = (sin(t * 53.0) * 0.018 + sin(t * 31.0) * 0.010) * wv
	draw_set_transform(pivot, ptr_ang + vib, Vector2.ONE)
	draw_texture_rect(tex_ptr, Rect2(-pw * 0.5, 0.0, pw, ph), false)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw_spin_fx() -> void:
	var c := Vector2(CX, CY)
	var mx: float = maxf(speeds[0], maxf(speeds[1], speeds[2]))
	if mx > 0.05:
		draw_circle(c, R_BEZ + 2.0, Color(1.0, 0.82, 0.35, 0.05 * mx))
		draw_circle(c, R_BEZ + 9.0, Color(1.0, 0.75, 0.30, 0.035 * mx))
	# 1) 轮缘外侧的速度线
	if mx > 0.02:
		var n: int = int(8.0 + 34.0 * mx)
		for i in n:
			var a: float = fposmod(float(i) * 2.399 + t * (1.6 + 2.4 * mx), TAU)
			var r0: float = R_BEZ + 4.0 + float(i % 3) * 3.0
			var ln: float = 6.0 + 16.0 * mx * (0.5 + 0.5 * sin(float(i) * 1.7))
			var dir := Vector2(sin(a), -cos(a))
			draw_line(c + dir * r0, c + dir * (r0 + ln), Color(1.0, 0.86, 0.42, 0.10 + 0.40 * mx), 1.0, true)
	# 2) 每环一道高速扫过的亮弧
	for k in 3:
		var s: float = speeds[k]
		if s < 0.03:
			continue
		var rc: Color = Cfg.PAL[Cfg.BAND_COL[k]].lightened(0.55)
		rc.a = 0.10 + 0.46 * s
		var rr: float = SLOT_R[k]
		for j in 3:
			var st: float = t * (3.2 + 3.4 * s) + float(j) * TAU / 3.0 + float(angles[k])
			draw_arc(c, rr, st, st + 0.20 + 0.40 * s, 14, rc, 2.0 + 3.0 * s, true)
	# 3) 每环落定的闪白
	for k in 3:
		var lf: float = lock_flash[k]
		if lf <= 0.01:
			continue
		var rc2: Color = Cfg.PAL[Cfg.BAND_COL[k]].lightened(0.6)
		rc2.a = lf * 0.85
		draw_arc(c, SLOT_R[k], 0.0, TAU, 60, rc2, 1.5 + 3.5 * lf, true)
		draw_arc(c, SLOT_R[k], 0.0, TAU, 60, Color(1.0, 0.95, 0.82, lf * 0.55), 0.8 + 1.4 * lf, true)

func _draw_rays() -> void:
	if rays <= 0.01:
		return
	var c := Vector2(CX, CY)
	var n := 18
	var r0: float = R_BEZ * 0.5
	for i in n:
		var a: float = float(i) / float(n) * TAU + t * 0.55
		var ln: float = (R_BEZ + 14.0) * (0.5 + 0.5 * rays)
		var dir := Vector2(sin(a), -cos(a))
		draw_line(c + dir * r0, c + dir * ln, Color(1.0, 0.88, 0.45, rays * 0.32), 2.0, true)

func _draw_hit_beam() -> void:
	var c := Vector2(CX, CY)
	for rk in 3:
		var i: int = hit[rk]
		if i < 0:
			continue
		var n: int = Cfg.RING_COUNT[rk]
		var step := TAU / n
		var a := (float(i) + 0.5) * step + float(angles[rk])
		var r0: float = R_DISC + 2.0
		var r1: float = SLOT_R[rk] + SLOT_D[rk] * 0.5 + 2.0
		var seg := 8
		var half := step * 0.5 * 0.9
		var pts := PackedVector2Array()
		for k in seg + 1:
			var aa := a - half + (2.0 * half) * float(k) / float(seg)
			pts.append(c + Vector2(sin(aa), -cos(aa)) * r1)
		for k in seg + 1:
			var aa := a + half - (2.0 * half) * float(k) / float(seg)
			pts.append(c + Vector2(sin(aa), -cos(aa)) * r0)
		var pl := PackedColorArray()
		for k in pts.size():
			pl.append(Color(1.0, 0.85, 0.35, 0.10))
		draw_polygon(pts, pl)
		var p: Vector2 = c + Vector2(sin(a), -cos(a)) * SLOT_R[rk]
		draw_arc(p, SLOT_D[rk] * 0.5 + 2.0, 0.0, TAU, 20, Color(1.0, 0.88, 0.4, 0.9), 1.5, true)
func _draw_hud() -> void:
	draw_rect(Rect2(0, 0, W, 16), Color(0.07, 0.04, 0.10, 0.92))
	draw_texture_rect(Art.halftone(), Rect2(0, 0, W, 16), true, Color(1, 1, 1, 0.03))
	draw_rect(Rect2(0, 15, W, 1), Cfg.PAL["gold"].darkened(0.45))
	_txt_c(W * 0.5, 12, Cfg.T("title"), 11, Cfg.PAL["gold_lt"], 200)
	var counts := "%s %d/4   %s %d   %s %d" % [Cfg.T("gear"), equipped.size(), Cfg.T("cards"), deck.size(), Cfg.T("forges"), forges]
	_txt(8, 12, counts, 9, Cfg.PAL["cream"].darkened(0.18))
	var s2 := "%s %s   %s %d" % [Cfg.T("best"), Cfg.RARITY[clampi(best, 0, 3)], Cfg.T("combo"), combo]
	_txt_r(632, 12, s2, 9, Cfg.PAL["cream"].darkened(0.18), 170)

# ---------------- 面板 ----------------
func _plate(r: Rect2, gold: bool) -> void:
	draw_rect(Rect2(r.position + Vector2(2, 2), r.size), Color(0, 0, 0, 0.35))
	draw_rect(r, Cfg.PAL["panel"])
	draw_texture_rect(Art.halftone(), r, true, Color(1, 1, 1, 0.04))
	var edge: Color = Cfg.PAL["gold"] if gold else Cfg.PAL["ink2"]
	draw_rect(r, Cfg.PAL["ink"], false, 2)
	draw_rect(r.grow(-2), edge.darkened(0.3), false, 1)
	for p in [r.position + Vector2(3, 3), Vector2(r.end.x - 3, r.position.y + 3), Vector2(r.position.x + 3, r.end.y - 3), r.end - Vector2(3, 3)]:
		draw_rect(Rect2(p - Vector2(1, 1), Vector2(2, 2)), edge)

# ---------------- 武器栏 ----------------
func _vault_rect() -> Rect2:
	return Rect2(340, 18, 288, 150)

func _draw_vault() -> void:
	var r := _vault_rect()
	_plate(r, true)
	_txt(r.position.x + 8, r.position.y + 14, Cfg.T("vault"), 12, Cfg.PAL["gold_lt"])
	_txt_r(r.end.x - 8, r.position.y + 14, str(vault.size()), 10, Cfg.PAL["cream2"], 40)

	# 稀有度筛选
	var fnames: Array = [Cfg.T("all"), Cfg.RARITY[0], Cfg.RARITY[1], Cfg.RARITY[2], Cfg.RARITY[3]]
	var fcols: Array = [Cfg.PAL["gold_lt"], Cfg.RARITY_COL[0], Cfg.RARITY_COL[1], Cfg.RARITY_COL[2], Cfg.RARITY_COL[3]]
	var fw: float = (r.size.x - 16.0 - 12.0) / 5.0
	for i in 5:
		var v: int = i - 1
		var cr := Rect2(r.position.x + 8 + i * (fw + 3.0), r.position.y + 19, fw, 11)
		var on: bool = vault_filter == v
		var fc: Color = fcols[i]
		draw_rect(cr, fc.darkened(0.42) if on else Cfg.PAL["panel2"])
		draw_rect(cr, fc if on else Cfg.PAL["ink2"], false, 1)
		_txt_c(cr.position.x + fw * 0.5, cr.position.y + 9, fnames[i], 7, Cfg.PAL["ink"] if on else Cfg.PAL["cream2"].darkened(0.12), fw)
		hot.append({"r": cr, "k": "vfilter", "v": v})

	var list: Array = []
	for i in vault.size():
		if vault_filter < 0 or int(vault[i]["r"]) == vault_filter:
			list.append(i)
	var per := 8
	var pages: int = maxi(1, int(ceil(list.size() / float(per))))
	vault_page = clampi(vault_page, 0, pages - 1)
	var gx := r.position.x + 8
	var gy := r.position.y + 34
	var cw := 65.0
	var ch := 50.0
	for idx in per:
		var li: int = vault_page * per + idx
		if li >= list.size():
			break
		var vi: int = list[li]
		var wd: Dictionary = vault[vi]
		var col: int = idx % 4
		var row: int = idx / 4
		var cr := Rect2(gx + col * (cw + 4.0), gy + row * (ch + 3.0), cw, ch)
		var rk: int = wd["r"]
		var rc: Color = Cfg.RARITY_COL[rk]
		draw_rect(cr, Cfg.PAL["panel2"])
		draw_rect(cr, Cfg.PAL["ink"], false, 1)
		if wd["uid"] == master_uid:
			draw_rect(cr.grow(1), Cfg.PAL["gold_lt"], false, 1)
			draw_rect(cr, Color(1.0, 0.8, 0.3, 0.10))
		draw_rect(Rect2(cr.position, Vector2(cw, 2)), rc)
		draw_rect(Rect2(cr.position + Vector2(0, 2), Vector2(2, ch - 2)), rc.darkened(0.25))
		var ic := Art.weapon_icon(wd["cat"], rk)
		draw_texture_rect(ic, Rect2(cr.position + Vector2(cw * 0.5 - 13, 1), Vector2(26, 26)), false)
		_draw_rune_marks(cr.position + Vector2(6.5, 7.0), wd.get("runes", []))
		_txt_c(cr.position.x + cw * 0.5, cr.position.y + 36, wd["n"], 9, Cfg.PAL["cream"], cw)
		_txt_c(cr.position.x + cw * 0.5, cr.position.y + 45, "%s·伤%d" % [Cfg.RARITY[rk], wd["dmg"]], 7, rc.lightened(0.35), cw)
		hot.append({"r": cr, "k": "wep", "uid": wd["uid"]})

	vault_page = _draw_pager(r, vault_page, pages, "vpage")

func _draw_pager(r: Rect2, page: int, pages: int, kind: String) -> int:
	if pages <= 1:
		return page
	var y: float = r.end.y - 7
	var lr := Rect2(r.position.x + 6, y - 7, 13, 10)
	var rr2 := Rect2(r.end.x - 19, y - 7, 13, 10)
	draw_rect(lr, Cfg.PAL["panel2"])
	draw_rect(lr, Cfg.PAL["ink2"], false, 1)
	draw_rect(rr2, Cfg.PAL["panel2"])
	draw_rect(rr2, Cfg.PAL["ink2"], false, 1)
	_txt_c(lr.position.x + 6.5, y, "<", 8, Cfg.PAL["cream2"])
	_txt_c(rr2.position.x + 6.5, y, ">", 8, Cfg.PAL["cream2"])
	_txt_c(r.position.x + r.size.x * 0.5, y, "%d/%d" % [page + 1, pages], 8, Cfg.PAL["cream2"].darkened(0.1))
	hot.append({"r": lr, "k": kind, "d": -1})
	hot.append({"r": rr2, "k": kind, "d": 1})
	return page

# ---------------- 符文背包 ----------------
func _deck_rect() -> Rect2:
	return Rect2(340, 171, 288, 151)

func _draw_deck() -> void:
	var r := _deck_rect()
	_plate(r, true)
	_txt(r.position.x + 8, r.position.y + 14, Cfg.T("deck"), 12, Cfg.PAL["gold_lt"])
	_txt_r(r.end.x - 8, r.position.y + 14, str(deck.size()), 10, Cfg.PAL["cream2"], 40)

	# 色环筛选
	var fnames: Array = [Cfg.T("all"), Cfg.T("gold_ring"), Cfg.T("red_ring"), Cfg.T("blue_ring")]
	var fcols: Array = [Cfg.PAL["gold_lt"], Cfg.PAL["gold"], Cfg.PAL["red"], Cfg.PAL["blue"]]
	var fw: float = (r.size.x - 16.0 - 9.0) / 4.0
	for i in 4:
		var v: int = i - 1
		var cr := Rect2(r.position.x + 8 + i * (fw + 3.0), r.position.y + 19, fw, 11)
		var on: bool = deck_filter == v
		var fc: Color = fcols[i]
		draw_rect(cr, fc.darkened(0.42) if on else Cfg.PAL["panel2"])
		draw_rect(cr, fc if on else Cfg.PAL["ink2"], false, 1)
		_txt_c(cr.position.x + fw * 0.5, cr.position.y + 9, fnames[i], 7, Cfg.PAL["ink"] if on else Cfg.PAL["cream2"].darkened(0.12), fw)
		hot.append({"r": cr, "k": "dfilter", "v": v})

	var list: Array = []
	for i in deck.size():
		if deck_filter < 0 or int(deck[i]["ring"]) == deck_filter:
			list.append(i)
	var per := 10
	var pages: int = maxi(1, int(ceil(list.size() / float(per))))
	deck_page = clampi(deck_page, 0, pages - 1)
	var gx := r.position.x + 8
	var gy := r.position.y + 34
	var cw := 51.0
	var ch := 50.0
	for idx in per:
		var li: int = deck_page * per + idx
		if li >= list.size():
			break
		var ci: int = list[li]
		var card: Dictionary = deck[ci]
		var col: int = idx % 5
		var row: int = idx / 5
		var cr := Rect2(gx + col * (cw + 3.4), gy + row * (ch + 4.0), cw, ch)
		var rc: Color = Cfg.PAL[Cfg.BAND_COL[card["ring"]]]
		draw_rect(cr, Cfg.PAL["panel2"])
		draw_rect(cr, rc.darkened(0.35), false, 1)
		draw_rect(Rect2(cr.position, Vector2(cw, 2)), rc)
		var ic := Art.card_icon(card["ring"], card["g"])
		draw_texture_rect(ic, Rect2(cr.position + Vector2(cw * 0.5 - 10, 4), Vector2(20, 20)), false)
		_txt_c(cr.position.x + cw * 0.5, cr.position.y + 35, card["n"], 8, Cfg.PAL["cream"], cw)
		_txt_c(cr.position.x + cw * 0.5, cr.position.y + 44, _short(card["desc"]), 6, Cfg.PAL["cream2"].darkened(0.32), cw)
		hot.append({"r": cr, "k": "card", "idx": ci})

	deck_page = _draw_pager(r, deck_page, pages, "dpage")

func _short(s: String) -> String:
	var p: String = s
	for k in ["伤害 ", "攻速 ", "暴击 ", "命中 ", "成功率 ", "跳级 "]:
		p = p.replace(k, "")
	p = p.replace(" / ", "  ")
	return p

# ---------------- 底部 ----------------
func _btn_rect() -> Rect2:
	return Rect2(20, 326, 200, 30)

func _rate_rect() -> Rect2:
	return Rect2(228, 326, 396, 30)

func _draw_bottom() -> void:
	var b := _btn_rect()
	var busy := state != 0
	var base: Color = Cfg.PAL["gold"] if not busy else Cfg.PAL["ink2"]
	draw_rect(Rect2(b.position + Vector2(2, 3), b.size), Color(0, 0, 0, 0.4))
	draw_rect(b, base.darkened(0.45))
	draw_rect(b.grow(-2), base.darkened(0.12))
	draw_rect(Rect2(b.position + Vector2(2, 2), Vector2(b.size.x - 4, 3)), base.lightened(0.28))
	draw_rect(b, Cfg.PAL["ink"], false, 2)
	var label: String = Cfg.T("start") if state == 0 else Cfg.T("spinning")
	if state == 0 and equipped.size() < 4:
		label = Cfg.T("need4_btn")
	_txt_c(b.position.x + b.size.x * 0.5, b.position.y + 19, label, 14, Cfg.PAL["ink"] if not busy else Cfg.PAL["cream2"], b.size.x)
	hot.append({"r": b, "k": "start"})

	var rr := _rate_rect()
	_plate(rr, false)
	_txt(rr.position.x + 8, rr.position.y + 10, Cfg.T("difficulty"), 7, Cfg.PAL["cream2"].darkened(0.35))
	var mx: int = -1
	var mr_now: int = 3
	for uid in equipped:
		var ww := _weapon_by_uid(uid)
		if not ww.is_empty():
			mr_now = mini(mr_now, int(ww["r"]))
	if equipped.size() >= 4:
		mx = Cfg.BASE_RATE[mr_now]
	else:
		mr_now = -1
	var chip_w := 80.0
	for i in 4:
		var x: float = rr.position.x + 4 + i * chip_w
		var y: float = rr.position.y + 23
		draw_circle(Vector2(x + 3, y - 3), 2.5, Cfg.RARITY_COL[i])
		_txt(x + 9, y, Cfg.RARITY[i], 8, (Cfg.RARITY_COL[i] as Color).lightened(0.25))
		var hi: bool = (mx == Cfg.BASE_RATE[i] and mr_now >= 0)
		_txt_r(x + chip_w - 10, y, "%d%%" % Cfg.BASE_RATE[i], 9, Cfg.PAL["cream"] if hi else Cfg.PAL["cream2"].darkened(0.35), 30)

# ---------------- 结算面板 ----------------
func _draw_scrim(a: float) -> void:
	draw_rect(Rect2(0, 0, W, H), Color(0.03, 0.01, 0.05, 0.74 * a))

func _draw_reveal() -> void:
	var a := clampf(reveal_t * 4.0, 0.0, 1.0)
	_draw_scrim(a)
	var r := Rect2(146, 50, 348, 292)
	var win: bool = reveal.get("win", false)
	var tc: Color = Cfg.PAL["gold_lt"] if win else Cfg.PAL["red_lt"]
	_plate(r, true)
	# 标题带
	draw_rect(Rect2(r.position, Vector2(r.size.x, 26)), tc.darkened(0.62))
	draw_rect(Rect2(r.position + Vector2(0, 26), Vector2(r.size.x, 1)), tc.darkened(0.2))
	_txt_c(W * 0.5, r.position.y + 18, Cfg.T("jump_ok") if reveal.get("jump", false) else (Cfg.T("win") if win else Cfg.T("lose")), 15, tc)
	_txt_r(r.end.x - 10, r.position.y + 18, "ALCHEMY", 7, tc.darkened(0.35), 90)

	var wd: Dictionary = reveal.get("weapon", {})
	if not wd.is_empty():
		var rk: int = wd.get("r", 0)
		var rc: Color = Cfg.RARITY_COL[rk]
		# 预览框
		var pb := Rect2(r.position.x + 14, r.position.y + 38, 96, 92)
		draw_rect(pb, Cfg.PAL["panel2"])
		draw_rect(pb, rc.darkened(0.45), false, 1)
		draw_rect(Rect2(pb.position, Vector2(pb.size.x, 2)), rc.darkened(0.1))
		var ic := Art.weapon_icon(wd.get("cat", "短枪"), rk)
		draw_texture_rect(ic, Rect2(pb.position + Vector2(12, 10), Vector2(72, 72)), false)
		_txt(pb.position.x + 4, pb.end.y - 5, Cfg.RARITY[rk], 8, rc.lightened(0.4))
		_txt_r(pb.end.x - 4, pb.end.y - 5, "%s %d" % [Cfg.T("dmg"), int(wd.get("dmg", 0))], 8, Cfg.PAL["cream2"].darkened(0.2), 60)

		_txt(r.position.x + 120, r.position.y + 56, wd.get("n", ""), 13, Cfg.PAL["cream"])
		_txt(r.position.x + 120, r.position.y + 72, "%s · %s" % [Cfg.RARITY[rk], wd.get("cat", "")], 9, rc.lightened(0.3))
		var rows := [
			[Cfg.T("dmg"), str(wd.get("dmg", 0)), float(reveal.get("ddmg", 0))],
			[Cfg.T("spd"), "%.2f" % float(wd.get("spd", 0.0)), float(reveal.get("dspd", 0.0))],
			[Cfg.T("crit"), "%d%%" % int(wd.get("crit", 0)), float(reveal.get("dcrit", 0))],
		]
		for i in rows.size():
			var y: float = r.position.y + 96 + i * 15
			_txt(r.position.x + 120, y, rows[i][0], 9, Cfg.PAL["cream2"].darkened(0.3))
			_txt(r.position.x + 158, y, rows[i][1], 10, Cfg.PAL["cream"])
			var dv: float = rows[i][2]
			if absf(dv) > 0.001:
				var s: String = ""
				if i == 1:
					s = "+%.2f" % dv
				elif i == 2:
					s = "+%d%%" % int(dv)
				else:
					s = "+%d" % int(dv)
				_txt(r.position.x + 206, y, s, 10, Cfg.PAL["green"].lightened(0.4))

	# 符文印记
	var fy: float = r.position.y + 152
	draw_rect(Rect2(r.position.x + 14, fy - 9, r.size.x - 28, 1), Cfg.PAL["ink2"])
	var hit_lbl: String = Cfg.T("imprint") if win else Cfg.T("hit")
	_txt(r.position.x + 14, fy, "%s  %d" % [hit_lbl, last_hit_cards.size()], 9, Cfg.PAL["cream2"].darkened(0.15))
	for i in last_hit_cards.size():
		var card: Dictionary = last_hit_cards[i]
		var x: float = r.position.x + 14 + i * 108
		var y: float = fy + 6
		var cc: Color = Cfg.PAL[Cfg.BAND_COL[card["ring"]]]
		draw_rect(Rect2(x, y, 100, 40), Cfg.PAL["panel2"])
		draw_rect(Rect2(x, y, 100, 40), cc.darkened(0.15), false, 1)
		draw_rect(Rect2(x, y, 100, 2), cc)
		var ic2 := Art.card_icon(card["ring"], card["g"])
		draw_texture_rect(ic2, Rect2(x + 5, y + 7, 26, 26), false)
		_txt(x + 36, y + 19, card["n"], 9, Cfg.PAL["cream"])
		_txt(x + 36, y + 31, _short(card["desc"]), 7, Cfg.PAL["cream2"].darkened(0.28))

	# 符文属性汇总
	if win:
		var parts: Array = []
		if int(reveal.get("rdmg", 0)) != 0:
			parts.append("%s +%d" % [Cfg.T("dmg"), int(reveal["rdmg"])])
		if absf(float(reveal.get("rspd", 0.0))) > 0.001:
			parts.append("%s +%.2f" % [Cfg.T("spd"), float(reveal["rspd"])])
		if int(reveal.get("rcrit", 0)) != 0:
			parts.append("%s +%d%%" % [Cfg.T("crit"), int(reveal["rcrit"])])
		var rb := ""
		for i in parts.size():
			if i > 0:
				rb += " · "
			rb += str(parts[i])
		_txt(r.position.x + 14, fy + 60, Cfg.T("rune_bonus"), 8, Cfg.PAL["cream2"].darkened(0.32))
		_txt(r.position.x + 74, fy + 60, rb if rb != "" else Cfg.T("rune_none"), 9, Cfg.PAL["gold_lt"].darkened(0.08))

	# 成功率拆分
	var by: float = r.end.y - 46
	draw_rect(Rect2(r.position.x + 14, by - 16, r.size.x - 28, 1), Cfg.PAL["ink2"])
	var base_i: int = reveal.get("base", 0)
	var add_i: int = reveal.get("add", 0)
	var jp: bool = reveal.get("jump", false)
	var mr_i: int = int(reveal.get("mr", 0))
	var nr_i: int = int(reveal.get("nr", 0))
	var nuse: int = int(reveal.get("nuse", 4))
	_txt(r.position.x + 14, by, Cfg.T("quality"), 9, Cfg.PAL["cream2"].darkened(0.2))
	_txt(r.position.x + 52, by, "%s ×%d" % [Cfg.RARITY[mr_i], nuse], 10, (Cfg.RARITY_COL[mr_i] as Color).lightened(0.25))
	_txt(r.position.x + 132, by, "→", 11, Cfg.PAL["cream2"].darkened(0.2))
	_txt(r.position.x + 152, by, Cfg.RARITY[nr_i], 15, (Cfg.RARITY_COL[nr_i] as Color).lightened(0.25))
	if jp:
		_txt(r.position.x + 216, by, "JUMP +1", 9, Cfg.PAL["gold_lt"])

	var note: String = Cfg.T("added") if win else ("%s · %s" % [Cfg.T("miss"), Cfg.T("kept")])
	_txt(r.position.x + 14, r.end.y - 14, note, 9, Cfg.PAL["green"].lightened(0.35) if win else Cfg.PAL["red_lt"].darkened(0.05))
	_txt_r(r.end.x - 14, r.end.y - 14, Cfg.T("click_cont"), 9, Cfg.PAL["cream2"].darkened(0.05), 200)


# ================= 文本 =================
func _txt(x: float, y: float, s: String, size: int, col: Color) -> void:
	_draw_txt(Vector2(x, y), s, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, col)

func _txt_c(cx: float, y: float, s: String, size: int, col: Color, w: float = 420.0) -> void:
	_draw_txt(Vector2(cx - w * 0.5, y), s, HORIZONTAL_ALIGNMENT_CENTER, w, size, col)

func _txt_r(rx: float, y: float, s: String, size: int, col: Color, w: float = 120.0) -> void:
	_draw_txt(Vector2(rx - w, y), s, HORIZONTAL_ALIGNMENT_RIGHT, w, size, col)

# 文字柔化：叠几层亚像素偏移的低透明度副本，模拟轻微模糊
func _draw_txt(pos: Vector2, s: String, al: int, w: float, size: int, col: Color) -> void:
	if text_soft > 0.01:
		var d: float = 0.55 * text_soft
		var oc := Color(col.r, col.g, col.b, col.a * 0.36)
		draw_string(font, pos + Vector2(d, 0.0), s, al, w, size, oc)
		draw_string(font, pos + Vector2(0.0, d), s, al, w, size, oc)
		draw_string(font, pos + Vector2(-d * 0.6, d * 0.6), s, al, w, size, oc)
		col = Color(col.r, col.g, col.b, col.a * 0.82)
	draw_string(font, pos, s, al, w, size, col)

# ================= 逻辑 =================
func _draw_rune_marks(o: Vector2, runes: Array) -> void:
	# 符文印记：竖排 3 个圈，圈内画该符文自己的图标；空圈 = 未镶嵌
	for i in 3:
		var p := o + Vector2(0, i * 10.5)
		if i < runes.size():
			var rd: Dictionary = runes[i]
			var ri: int = int(rd["ring"])
			var c: Color = Cfg.PAL[Cfg.BAND_COL[ri]]
			draw_circle(p, 5.0, c.darkened(0.62))
			draw_arc(p, 4.8, 0.0, TAU, 18, c.darkened(0.15), 1.3, true)
			var gm := Art.card_glyph(String(rd.get("g", "sword")))
			draw_texture_rect(gm, Rect2(p - Vector2(3.9, 3.9), Vector2(7.8, 7.8)), false)
		else:
			draw_circle(p, 5.0, Color(0.09, 0.05, 0.13, 0.45))
			draw_arc(p, 4.7, 0.0, TAU, 18, Color(0.52, 0.47, 0.62, 0.30), 1.1, true)

func _weapon_by_uid(uid: int) -> Dictionary:
	for w in vault:
		if w["uid"] == uid:
			return w
	return {}

func _equip_to_center(uid: int) -> void:
	if equipped.size() < 4:
		equipped.append(uid)
	else:
		equipped[3] = uid
	_save()

func _place_card(idx: int) -> void:
	if state != 0 or idx < 0 or idx >= deck.size():
		return
	var card: Dictionary = deck[idx]
	var rk: int = card["ring"]
	for i in rings[rk].size():
		if rings[rk][i].is_empty():
			rings[rk][i] = card
			deck.remove_at(idx)
			deck_page = clampi(deck_page, 0, maxi(0, int(ceil(deck.size() / 12.0)) - 1))
			_play("place")
			_save()
			return
	_flash_toast("该色环已满")
	_play("deny")

func _take_card(rk: int, i: int) -> void:
	var card: Dictionary = rings[rk][i]
	if card.is_empty():
		return
	rings[rk][i] = {}
	deck.append(card)
	_play("take")
	_save()

func _flash_toast(s: String) -> void:
	toast = s
	toast_t = 1.6

func _start_spin() -> void:
	if state != 0:
		return
	if master_uid < 0:
		_flash_toast(Cfg.T("need_master"))
		_play("deny")
		return
	var total := 0
	for k in 3:
		for c in rings[k]:
			if not c.is_empty():
				total += 1
	if total == 0:
		_flash_toast(Cfg.T("empty_ring"))
		_play("deny")
		return
	for k in 3:
		var n: int = Cfg.RING_COUNT[k]
		var step := TAU / n
		var h := randi() % n
		if _dbg_auto or _dbg_dir != "":
			h = clampi(hit[k], 0, n - 1)
		hit[k] = h
		var want := -((float(h) + 0.5) * step)
		var cur: float = float(angles[k])
		spin_from[k] = cur
		spin_to[k] = cur + TAU * float(2 + k) + fposmod(want - cur, TAU)
	spin_t = 0.0
	tick_cd = 0.0
	state = 1
	for k in 3:
		lock_done[k] = false
		lock_flash[k] = 0.0
		speeds[k] = 1.0
	rays = 0.0
	_play("spinup")
	hum.pitch_scale = 1.0
	hum.play()



func _on_spin_end() -> void:
	if hum != null and hum.playing:
		hum.stop()
	_play("lock0")
	_sfx_later("lock1", 0.16)
	_sfx_later("lock2", 0.32)
	shake = 0.55
	for k in 3:
		angles[k] = fposmod(float(spin_to[k]), TAU)
		# 自检：指针正下方的槽必须等于预先抽中的槽
		var n: int = Cfg.RING_COUNT[k]
		var step := TAU / n
		var under: int = int(fposmod(-float(angles[k]), TAU) / step) % n
		if _dbg_auto or _dbg_dir != "":
			print("[RING %d] hit=%d under=%d %s" % [k, hit[k], under, "OK" if under == hit[k] else "MISMATCH"])

	last_hit_cards = []
	var dmg := 0
	var spd := 0.0
	var crit := 0
	var add := 0
	for rk in 3:
		var card: Dictionary = rings[rk][hit[rk]]
		if card.is_empty():
			continue
		last_hit_cards.append(card)
		var e: Dictionary = card["e"]
		dmg += int(e.get("dmg", 0))
		spd += float(e.get("spd", 0.0))
		crit += int(e.get("crit", 0))
		add += int(e.get("rate", 0))
	for rk in 3:
		rings[rk][hit[rk]] = {}

	# ---- 4 把武器 → 品质（必定升 1 档，有概率升 2 档）----
	var ws: Array = []
	for uid in equipped:
		var w := _weapon_by_uid(uid)
		if not w.is_empty():
			ws.append(w)
	var mw := _weapon_by_uid(master_uid)
	if mw.is_empty() and not ws.is_empty():
		mw = ws[0]
	if ws.is_empty():
		mw = {}
	var mr := 3
	var base_w: Dictionary = mw
	for w in ws:
		mr = mini(mr, int(w["r"]))
		if int(w["dmg"]) > int(base_w.get("dmg", 0)):
			base_w = w
	var jump_p: float = clampf(float(Cfg.BASE_RATE[mr]) / 100.0 + float(add) / 100.0, 0.0, 0.95)
	var jumped: bool = randf() < jump_p and mr < 3
	var nr: int = mini(3, mr + 1 + (1 if jumped else 0))
	var delta: int = nr - mr
	var mult: float = pow(1.35, float(delta))
	var nd: int = int(round(float(base_w.get("dmg", 0)) * mult)) + dmg
	var ns: float = snappedf(float(base_w.get("spd", 0.0)) * mult + spd, 0.01)
	var nc: int = clampi(int(round(float(base_w.get("crit", 0)) * (1.0 + 0.22 * float(delta)))) + crit, 5, 95)
	var nrunes: Array = (base_w.get("runes", []) as Array).duplicate()
	nrunes.append_array(last_hit_cards)
	var out_w := {
		"uid": 1000 + forges, "n": Cfg.forge_name(str(base_w.get("cat", "短枪")), nr),
		"cat": str(base_w.get("cat", "短枪")), "r": nr,
		"dmg": nd, "spd": ns, "crit": nc, "runes": nrunes,
	}
	for w in ws:
		for i in vault.size():
			if int(vault[i]["uid"]) == int(w["uid"]):
				vault.remove_at(i)
				break
	equipped.clear()
	vault.append(out_w)
	master_uid = out_w["uid"]
	_equip_to_center(master_uid)
	best = maxi(best, nr)
	forges += 1
	combo += 1
	flash = 1.0
	shake = 1.0
	_burst()
	_sfx_later("jackpot%d" % nr, 0.34)
	var win := true
	var ddmg := float(nd) - float(base_w.get("dmg", 0))
	var dspd: float = ns - float(base_w.get("spd", 0.0))
	var dcrit: float = float(nc) - float(base_w.get("crit", 0))

	reveal = {
		"win": win, "jump": jumped, "weapon": out_w, "nuse": ws.size(),
		"mr": mr, "nr": nr, "jump_p": jump_p,
		"ddmg": ddmg, "dspd": dspd, "dcrit": dcrit,
		"rdmg": dmg, "rspd": spd, "rcrit": crit,
	}

	reveal_t = 0.0
	state = 2
	_save()

func _burst() -> void:
	rays = 1.0
	wave = 1.0
	flash = maxf(flash, 0.55)
	shake = maxf(shake, 2.4)
	for i in 42:
		var a := randf() * TAU
		var s := randf_range(55.0, 215.0)
		var gold := randf() < 0.72
		particles.append({
			"pos": Vector2(CX, CY) + Vector2(sin(a), -cos(a)) * randf_range(18.0, 50.0),
			"vel": Vector2(sin(a), -cos(a)) * s,
			"life": randf_range(0.5, 1.2), "max": 1.2,
			"col": Color(1.0, 0.82, 0.35) if gold else Color(1.0, 0.96, 0.86),
			"sz": randf_range(1.0, 2.6),
		})

func _close_reveal() -> void:
	state = 0
	reveal = {}
	last_hit_cards = []
	hit = [-1, -1, -1]

# ================= 音频 =================
func _play(n: String, pitch: float = 0.0) -> void:
	if sfx_players.is_empty():
		return
	var p: AudioStreamPlayer = sfx_players[sfx_next]
	sfx_next = (sfx_next + 1) % sfx_players.size()
	p.stream = Sfx.get_sfx(n)
	p.pitch_scale = 1.0 + pitch * 0.01
	p.play()

func _sfx_later(n: String, d: float) -> void:
	await get_tree().create_timer(d).timeout
	_play(n)

## 预渲染全部音效，避免开奖那一帧才合成导致掉帧
func _prewarm_sfx() -> void:
	for n in ["cardtap", "click", "hover", "place", "take", "spinup", "lock0", "lock1", "lock2", "deny", "combo"]:
		Sfx.get_sfx(n)
	for i in 9:
		Sfx.get_sfx("tick%d" % i)
	for i in 4:
		Sfx.get_sfx("jackpot%d" % i)

# ================= 输入 =================
func _toggle_fullscreen() -> void:
	var w := get_window()
	var full := w.mode == Window.MODE_FULLSCREEN or w.mode == Window.MODE_EXCLUSIVE_FULLSCREEN
	if full:
		w.mode = Window.MODE_WINDOWED
		w.size = Vector2i(1280, 720)
	else:
		w.mode = Window.MODE_EXCLUSIVE_FULLSCREEN

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_ESCAPE:
			get_tree().quit()
		elif e.keycode == KEY_L:
			Cfg.LANG = "en" if Cfg.LANG == "zh" else "zh"
		elif e.keycode == KEY_M:
			muted = not muted
			AudioServer.set_bus_mute(0, muted)
		elif e.keycode == KEY_T:
			qual = (qual + 1) % 3
			_apply_quality()
			_flash_toast("画质：%s" % ["像素", "中间", "清晰"][qual])
		elif e.keycode == KEY_BRACKETLEFT:
			text_soft = clampf(text_soft - 0.15, 0.0, 1.8)
			_flash_toast("文字柔化 %d%%" % int(text_soft * 100.0))
		elif e.keycode == KEY_BRACKETRIGHT:
			text_soft = clampf(text_soft + 0.15, 0.0, 1.8)
			_flash_toast("文字柔化 %d%%" % int(text_soft * 100.0))
		elif e.keycode == KEY_F11 or e.keycode == KEY_F:
			_toggle_fullscreen()
		elif e.keycode == KEY_R:
			if reset_armed:
				_reset_save()
			else:
				reset_armed = true
				reset_t = 3.0
				_flash_toast("再按一次 R 清空存档")
	if e is InputEventMouseButton and e.pressed:
		var p := get_global_mouse_position()
		if e.button_index == MOUSE_BUTTON_LEFT:
			_click(p)
		elif e.button_index == MOUSE_BUTTON_RIGHT:
			_right_click(p)

func _click(p: Vector2) -> void:
	if state == 2:
		if reveal_t > 0.25:
			_close_reveal()
		return
	if state != 0:
		return
	for h in hot:
		var rr: Rect2 = h["r"]
		if rr.has_point(p):
			match h["k"]:
				"start":
					_start_spin()
					return
				"card":
					_place_card(h["idx"])
					return
				"slot":
					_take_card(h["rk"], h["i"])
					return
				"wep":
					master_uid = h["uid"]
					if not equipped.has(master_uid):
						_equip_to_center(master_uid)
					_play("click")
					return
				"equip":
					master_uid = h["uid"]
					_play("click")
					return
				"vfilter":
					vault_filter = int(h["v"])
					vault_page = 0
					_play("click")
					return
				"dfilter":
					deck_filter = int(h["v"])
					deck_page = 0
					_play("click")
					return
				"vpage":
					vault_page = maxi(0, vault_page + int(h["d"]))
					_play("click")
					return
				"dpage":
					deck_page = maxi(0, deck_page + int(h["d"]))
					_play("click")
					return

func _right_click(p: Vector2) -> void:
	for h in hot:
		var rr: Rect2 = h["r"]
		if rr.has_point(p):
			if h["k"] == "slot":
				_take_card(h["rk"], h["i"])
			return

# ================= 调试：自动截图（仅 --auto/--shot 时生效，不影响正常游玩） =================
var _dbg_dir := ""
var _dbg_auto := false
var _dbg_win := false

# ================= 存档 =================
const SAVE_PATH := "user://save.json"
const SAVE_VER := 1

func _save() -> void:
	var wl: Array = []
	for w in vault:
		var rids: Array = []
		for r in w.get("runes", []):
			rids.append(int((r as Dictionary)["id"]))
		wl.append({
			"uid": int(w["uid"]), "n": str(w["n"]), "cat": str(w["cat"]),
			"r": int(w["r"]), "dmg": int(w["dmg"]), "spd": float(w["spd"]),
			"crit": int(w["crit"]), "runes": rids,
		})
	var dids: Array = []
	for c in deck:
		dids.append(int(c["id"]))
	var rids2: Array = []
	for k in 3:
		var row: Array = []
		for c in rings[k]:
			row.append(-1 if c.is_empty() else int(c["id"]))
		rids2.append(row)
	var data := {
		"v": SAVE_VER, "forges": forges, "best": best, "combo": combo,
		"master": master_uid, "equipped": equipped.duplicate(),
		"vault": wl, "deck": dids, "rings": rids2,
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(data))
	f.close()

func _load() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return false
	var txt := f.get_as_text()
	f.close()
	var d = JSON.parse_string(txt)
	if typeof(d) != TYPE_DICTIONARY:
		return false
	if int(d.get("v", 0)) != SAVE_VER:
		return false
	var wl: Array = d.get("vault", [])
	if wl.is_empty():
		return false
	vault.clear()
	for w in wl:
		var rs: Array = []
		for rid in w.get("runes", []):
			var rc := Cfg.deck_by_id(int(rid))
			if not rc.is_empty():
				rs.append(rc)
		vault.append({
			"uid": int(w["uid"]), "n": str(w["n"]), "cat": str(w["cat"]),
			"r": int(w["r"]), "dmg": int(w["dmg"]), "spd": float(w["spd"]),
			"crit": int(w["crit"]), "runes": rs,
		})
	deck.clear()
	for cid in d.get("deck", []):
		var cc := Cfg.deck_by_id(int(cid))
		if not cc.is_empty():
			deck.append(cc)
	var save_rings: Array = d.get("rings", [])
	for k in 3:
		var n: int = Cfg.RING_COUNT[k]
		rings[k] = []
		var src: Array = save_rings[k] if k < save_rings.size() else []
		for i in n:
			var cid := -1
			if i < src.size() and src[i] != null:
				cid = int(src[i])
			if cid >= 0:
				var rc2 := Cfg.deck_by_id(cid)
				rings[k].append(rc2 if not rc2.is_empty() else {})
			else:
				rings[k].append({})
	master_uid = int(d.get("master", -1))
	equipped.clear()
	for e in d.get("equipped", []):
		equipped.append(int(e))
	forges = int(d.get("forges", 0))
	best = int(d.get("best", 0))
	combo = int(d.get("combo", 0))
	return true

func _reset_save() -> void:
	var d := DirAccess.open("user://")
	if d != null and d.file_exists("save.json"):
		d.remove("save.json")
	vault.clear()
	deck.clear()
	equipped.clear()
	for k in 3:
		rings[k].clear()
	get_tree().reload_current_scene()


func _dbg_boot() -> void:
	var ua := OS.get_cmdline_user_args()
	if ua.size() == 0:
		return
	if ua.has("--win"):
		_dbg_win = true
	# 允许 --win 之类的开关排在 --auto/--shot 前面
	var mode := -1
	for i in ua.size():
		if ua[i] == "--auto" or ua[i] == "--shot":
			mode = i
			break
	if mode < 0:
		return
	var dir_arg: String = ua[mode + 1] if ua.size() > mode + 1 else "user://"
	if ua[mode] == "--auto":
		_dbg_auto = true
		_dbg_dir = dir_arg
		if not _dbg_dir.ends_with("/"):
			_dbg_dir += "/"
		DirAccess.make_dir_recursive_absolute(_dbg_dir)
		_dbg_script()
	else:
		_dbg_dir = dir_arg
		_dbg_one()

func _dbg_snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var p := _dbg_dir + n + ".png"
	var e := img.save_png(p)
	print("SHOT ", p, " -> ", e, " ", img.get_width(), "x", img.get_height())

func _dbg_one() -> void:
	await get_tree().create_timer(1.2).timeout
	await _dbg_snap("shot")
	get_tree().quit()

func _dbg_script() -> void:
	await get_tree().create_timer(1.2).timeout
	await _dbg_snap("a_idle")
	for want in [0, 1, 2]:
		for i in deck.size():
			if int((deck[i] as Dictionary)["ring"]) == want:
				_place_card(i)
				break
	await get_tree().create_timer(0.4).timeout
	await _dbg_snap("b_placed")
	_start_spin()
	await get_tree().create_timer(1.5).timeout
	await _dbg_snap("c_spin")
	await get_tree().create_timer(1.6).timeout
	await _dbg_snap("c2_spin")
	await get_tree().create_timer(2.2).timeout
	await _dbg_snap("c3_burst")
	await get_tree().create_timer(1.0).timeout
	await _dbg_snap("d_reveal")
	get_tree().quit()