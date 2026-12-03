extends RefCounted
## 程序化像素图标：卡牌 28 张 / 武器 8 把 / 半调网点
## 全部在 32x32 画布上用矩形、圆、多边形拼出，风格对齐素材（厚描边 + 有限调色板 + 网点）

const S := 32
const Cfg := preload("res://scripts/Cfg.gd")

static var _cache: Dictionary = {}

# ---------------- 基础绘制 ----------------
static func _blank() -> Image:
	var im := Image.create_empty(S, S, false, Image.FORMAT_RGBA8)
	im.fill(Color(0, 0, 0, 0))
	return im

static func _p(im: Image, x: int, y: int, c: Color) -> void:
	if x < 0 or y < 0 or x >= S or y >= S:
		return
	im.set_pixel(x, y, c)

static func _r(im: Image, x: int, y: int, w: int, h: int, c: Color) -> void:
	for j in h:
		for i in w:
			_p(im, x + i, y + j, c)

static func _disc(im: Image, cx: int, cy: int, r: int, c: Color) -> void:
	for j in range(-r, r + 1):
		for i in range(-r, r + 1):
			if i * i + j * j <= r * r:
				_p(im, cx + i, cy + j, c)

static func _ring(im: Image, cx: int, cy: int, r: int, c: Color, w: int = 2) -> void:
	for j in range(-r, r + 1):
		for i in range(-r, r + 1):
			var d2 := i * i + j * j
			if d2 <= r * r and d2 >= (r - w) * (r - w):
				_p(im, cx + i, cy + j, c)

static func _line(im: Image, x0: int, y0: int, x1: int, y1: int, c: Color, w: int = 1) -> void:
	var dx := absi(x1 - x0)
	var dy := -absi(y1 - y0)
	var sx := 1 if x0 < x1 else -1
	var sy := 1 if y0 < y1 else -1
	var err := dx + dy
	var x := x0
	var y := y0
	while true:
		if w <= 1:
			_p(im, x, y, c)
		else:
			_r(im, x - w / 2, y - w / 2, w, w, c)
		if x == x1 and y == y1:
			break
		var e2 := 2 * err
		if e2 >= dy:
			err += dy
			x += sx
		if e2 <= dx:
			err += dx
			y += sy

static func _poly(im: Image, pts: Array, c: Color) -> void:
	var ymin := 999.0
	var ymax := -999.0
	for p in pts:
		ymin = minf(ymin, p.y)
		ymax = maxf(ymax, p.y)
	for y in range(int(ceil(ymin)), int(floor(ymax)) + 1):
		var xs: Array = []
		for i in pts.size():
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[(i + 1) % pts.size()]
			if (a.y <= y and b.y > y) or (b.y <= y and a.y > y):
				var t: float = (y - a.y) / (b.y - a.y)
				xs.append(a.x + t * (b.x - a.x))
		xs.sort()
		var k := 0
		while k + 1 < xs.size():
			for x in range(int(ceil(xs[k])), int(floor(xs[k + 1])) + 1):
				_p(im, x, y, c)
			k += 2

# ---------------- 卡牌图标 ----------------
static func card_icon(ring: int, glyph: String) -> Texture2D:
	var key := "c%d_%s" % [ring, glyph]
	if _cache.has(key):
		return _cache[key]

	var im := _blank()
	var ink: Color = Cfg.PAL["ink"]
	var ring_c: Color = Cfg.PAL[Cfg.RING_COL[ring]]
	var dark: Color = Cfg.PAL["bg2"]
	var lite: Color = Cfg.PAL["cream"]

	# 底盘：深色圆 + 2px 环色描边 + 1px 暗描边
	_disc(im, 16, 16, 15, ring_c.darkened(0.55))
	_ring(im, 16, 16, 15, ink, 2)
	_ring(im, 16, 16, 13, ring_c, 2)
	# 内圈微光
	_ring(im, 16, 16, 11, ring_c.lightened(0.25), 1)

	_glyph(im, glyph, lite, ink, dark)
	var tex := ImageTexture.create_from_image(im)
	_cache[key] = tex
	return tex

static func card_glyph(glyph: String) -> Texture2D:
	# 只取符文图标中央 20×20 再放大到 32×32，缩到卡面大小时轮廓才看得清
	var key := "gm2_%s" % glyph
	if _cache.has(key):
		return _cache[key]
	var im := _blank()
	_glyph(im, glyph, Cfg.PAL["cream"], Cfg.PAL["ink"], Cfg.PAL["bg2"])
	var cut: Image = im.get_region(Rect2i(6, 6, 20, 20))
	cut.resize(32, 32, Image.INTERPOLATE_NEAREST)
	_cache[key] = ImageTexture.create_from_image(cut)
	return _cache[key]
static func _glyph(im: Image, g: String, c: Color, ink: Color, dark: Color) -> void:
	match g:
		"sword":
			_r(im, 14, 4, 4, 15, c)
			_poly(im, [Vector2(14, 5), Vector2(18, 5), Vector2(16, 1)], c)
			_r(im, 9, 19, 14, 3, ink.lightened(0.15))
			_r(im, 9, 19, 14, 1, c.darkened(0.2))
			_r(im, 15, 22, 2, 6, ink.lightened(0.3))
			_disc(im, 16, 29, 2, c)
		"claw":
			for i in 3:
				var bx := 8 + i * 8
				for t in 16:
					var yy := 6 + t
					var xx := bx + int(3.2 * sin(t * 0.22))
					_r(im, xx, yy, 2, 1, c)
			_r(im, 6, 24, 20, 2, c.darkened(0.35))
		"shield":
			_poly(im, [Vector2(16, 3), Vector2(27, 8), Vector2(26, 19), Vector2(16, 29), Vector2(6, 19), Vector2(5, 8)], ink)
			_poly(im, [Vector2(16, 5), Vector2(25, 9), Vector2(24, 18), Vector2(16, 26), Vector2(8, 18), Vector2(7, 9)], c)
			_r(im, 15, 9, 2, 12, ink)
			_r(im, 11, 13, 10, 2, ink)
		"bolt":
			_poly(im, [Vector2(19, 2), Vector2(9, 17), Vector2(15, 17), Vector2(12, 29), Vector2(23, 13), Vector2(17, 13)], ink)
			_poly(im, [Vector2(19, 4), Vector2(11, 16), Vector2(16, 16), Vector2(13, 26), Vector2(21, 14), Vector2(16, 14)], c)
		"hammer":
			_r(im, 5, 5, 22, 9, ink)
			_r(im, 6, 6, 20, 7, c)
			_r(im, 6, 6, 20, 2, c.lightened(0.3))
			_r(im, 14, 13, 4, 16, ink)
			_r(im, 15, 13, 2, 15, c)
			_r(im, 15, 13, 2, 2, c.lightened(0.25))
		"skull":
			_disc(im, 16, 13, 10, ink)
			_disc(im, 16, 13, 9, c)
			_r(im, 11, 20, 10, 6, ink)
			_r(im, 12, 20, 8, 5, c)
			_disc(im, 12, 12, 3, ink)
			_disc(im, 20, 12, 3, ink)
			_r(im, 15, 16, 2, 3, ink)
			_r(im, 14, 23, 1, 2, ink)
			_r(im, 17, 23, 1, 2, ink)
		"drop":
			_poly(im, [Vector2(16, 2), Vector2(24, 15), Vector2(23, 22), Vector2(16, 28), Vector2(9, 22), Vector2(8, 15)], ink)
			_poly(im, [Vector2(16, 5), Vector2(22, 16), Vector2(21, 21), Vector2(16, 26), Vector2(11, 21), Vector2(10, 16)], c)
			_disc(im, 14, 17, 2, c.lightened(0.5))
		"flame":
			_poly(im, [Vector2(16, 1), Vector2(21, 10), Vector2(26, 16), Vector2(24, 25), Vector2(16, 30), Vector2(8, 25), Vector2(6, 16), Vector2(11, 10)], ink)
			_poly(im, [Vector2(16, 4), Vector2(20, 11), Vector2(23, 17), Vector2(21, 23), Vector2(16, 27), Vector2(11, 23), Vector2(9, 17), Vector2(12, 11)], c)
			_poly(im, [Vector2(16, 13), Vector2(19, 19), Vector2(16, 24), Vector2(13, 19)], c.lightened(0.45))
		"spiral":
			for i in 10:
				var a := i * 0.45
				var rr := 2.0 + i * 1.2
				_disc(im, 16 + int(cos(a) * rr), 16 + int(sin(a) * rr), 2, c)
		"eye":
			_poly(im, [Vector2(3, 16), Vector2(16, 7), Vector2(29, 16), Vector2(16, 25)], ink)
			_poly(im, [Vector2(6, 16), Vector2(16, 10), Vector2(26, 16), Vector2(16, 22)], c)
			_disc(im, 16, 16, 4, ink)
			_disc(im, 16, 15, 2, c.lightened(0.6))
		"wind":
			for i in 3:
				var yy := 9 + i * 7
				for t in 22:
					var xx := 5 + t
					var off := int(2.0 * sin(t * 0.28 + i))
					_r(im, xx, yy + off, 2, 1, c)
			_r(im, 22, 6, 4, 2, c)
			_r(im, 24, 22, 4, 2, c)
		"star":
			_poly(im, [Vector2(16, 1), Vector2(20, 12), Vector2(31, 16), Vector2(20, 20), Vector2(16, 31), Vector2(12, 20), Vector2(1, 16), Vector2(12, 12)], c)
			_disc(im, 16, 16, 3, c.lightened(0.6))
		"burst":
			for i in 8:
				var a := i * PI / 4.0
				var x0 := 16 + int(cos(a) * 5)
				var y0 := 16 + int(sin(a) * 5)
				var x1 := 16 + int(cos(a) * 14)
				var y1 := 16 + int(sin(a) * 14)
				_line(im, x0, y0, x1, y1, c, 2)
			_disc(im, 16, 16, 5, c)
			_disc(im, 16, 16, 2, c.lightened(0.6))
		"chain":
			_ring(im, 11, 16, 8, ink, 4)
			_ring(im, 11, 16, 7, c, 2)
			_ring(im, 21, 16, 8, ink, 4)
			_ring(im, 21, 16, 7, c.lightened(0.2), 2)
		"snow":
			for i in 3:
				var a := i * PI / 3.0
				var x1 := 16 + int(cos(a) * 13)
				var y1 := 16 + int(sin(a) * 13)
				_line(im, 16 - (x1 - 16), 16 - (y1 - 16), x1, y1, c, 2)
			_disc(im, 16, 16, 3, c.lightened(0.6))
		"wave":
			for i in 3:
				var yy := 9 + i * 7
				for t in 26:
					var xx := 3 + t
					var off := int(3.0 * sin(t * 0.24 + i * 1.1))
					_r(im, xx, yy + off, 1, 2, c)
		_:
			_disc(im, 16, 16, 8, c)

# ---------------- 武器图标 ----------------
static func weapon_icon(cat: String, rar: int) -> Texture2D:
	var key := "w_%s_%d" % [cat, rar]
	if _cache.has(key):
		return _cache[key]
	var im := _blank()
	var ink: Color = Cfg.PAL["ink"]
	var rk: Color = Cfg.RARITY_COL[rar]
	var body: Color = rk.lightened(0.35)
	var hi: Color = rk.lightened(0.7)
	var dark: Color = rk.darkened(0.55)

	match cat:
		"短枪":
			_r(im, 6, 11, 20, 6, ink)
			_r(im, 7, 12, 18, 4, body)
			_r(im, 7, 12, 18, 1, hi)
			_r(im, 9, 17, 5, 9, ink)
			_r(im, 10, 17, 3, 8, dark)
			_r(im, 10, 17, 1, 6, body)
			_r(im, 24, 13, 4, 2, hi)
			_r(im, 8, 9, 3, 2, ink)
		"重锤":
			_r(im, 5, 6, 22, 11, ink)
			_r(im, 6, 7, 20, 9, body)
			_r(im, 6, 7, 20, 2, hi)
			_r(im, 6, 14, 20, 2, dark)
			_r(im, 14, 17, 4, 13, ink)
			_r(im, 15, 17, 2, 12, dark)
			_r(im, 15, 17, 1, 10, body)
		"弩炮":
			_r(im, 15, 8, 3, 18, ink)
			_r(im, 16, 8, 1, 17, body)
			_line(im, 7, 9, 16, 14, ink, 3)
			_line(im, 25, 9, 16, 14, ink, 3)
			_line(im, 8, 9, 15, 13, body, 1)
			_line(im, 24, 9, 17, 13, body, 1)
			_line(im, 7, 9, 25, 9, hi, 1)
			_r(im, 12, 4, 9, 3, ink)
			_r(im, 13, 4, 7, 2, hi)
			_r(im, 13, 26, 7, 2, ink)
		"法杖":
			_r(im, 15, 10, 3, 20, ink)
			_r(im, 16, 10, 1, 19, body)
			_disc(im, 16, 9, 7, ink)
			_disc(im, 16, 9, 6, dark)
			_disc(im, 16, 9, 4, hi)
			_disc(im, 15, 8, 2, Color(1, 1, 1, 0.85))
			_r(im, 8, 22, 4, 2, body)
			_r(im, 21, 18, 4, 2, body)
		_:
			_r(im, 10, 10, 12, 12, body)

	var tex := ImageTexture.create_from_image(im)
	_cache[key] = tex
	return tex

# ---------------- 半调网点（8x8 可平铺） ----------------
static func halftone() -> Texture2D:
	if _cache.has("halftone"):
		return _cache["halftone"]
	var im := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	im.fill(Color(1, 1, 1, 0))
	_p(im, 1, 1, Color(1, 1, 1, 1))
	_p(im, 5, 5, Color(1, 1, 1, 1))
	var tex := ImageTexture.create_from_image(im)
	_cache["halftone"] = tex
	return tex

# ---------------- 圆点纹理（背景/装饰） ----------------
static func dotgrid() -> Texture2D:
	if _cache.has("dotgrid"):
		return _cache["dotgrid"]
	var im := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	im.fill(Color(1, 1, 1, 0))
	_r(im, 7, 7, 2, 2, Color(1, 1, 1, 1))
	var tex := ImageTexture.create_from_image(im)
	_cache["dotgrid"] = tex
	return tex
