extends RefCounted
## 命运轮盘 · 音效（逐条按 goldwheel.html 的 SFX 参数离线渲染）
## 与网页版一致：方波/三角/锯齿/正弦 + 白噪声 + 双极滤波器 + 指数包络，
## 最后过一遍 0.72 主音量与 -14dB 压缩器

const RATE := 44100
const MASTER := 0.72

static var _cache: Dictionary = {}

## 事件定义：每个事件是一个「声部列表」，每个声部：
## {t, a, d, peak, type, f0, f1, detune} 或 {t, a, d, peak, lp, hp, noise:true}
static var _events: Dictionary = {}


static func _init_events() -> void:
	if not _events.is_empty():
		return
	_events = {
		"cardtap": [
			{"t": 0.0, "a": 0.002, "d": 0.045, "peak": 0.075, "type": "sine", "f0": 330.0, "f1": 300.0},
			{"t": 0.0, "a": 0.001, "d": 0.028, "peak": 0.050, "noise": true, "lp": 2600.0, "hp": 400.0},
			{"t": 0.012, "a": 0.003, "d": 0.070, "peak": 0.030, "type": "sine", "f0": 165.0, "f1": 158.0},
		],
		"click": [{"t": 0.0, "a": 0.004, "d": 0.06, "peak": 0.16, "type": "square", "f0": 760.0, "f1": 520.0}],
		"hover": [{"t": 0.0, "a": 0.003, "d": 0.035, "peak": 0.06, "type": "square", "f0": 1180.0}],
		"place": [
			{"t": 0.0, "a": 0.006, "d": 0.10, "peak": 0.20, "type": "triangle", "f0": 420.0, "f1": 700.0},
			{"t": 0.03, "a": 0.006, "d": 0.09, "peak": 0.10, "type": "square", "f0": 840.0},
		],
		"take": [{"t": 0.0, "a": 0.005, "d": 0.09, "peak": 0.16, "type": "triangle", "f0": 560.0, "f1": 300.0}],
		"spinup": [
			# 气流：窄带噪声从低扫到高，像轮子起转
			{"t": 0.0, "a": 0.04, "d": 0.42, "peak": 0.07, "noise": true, "lp": 900.0, "hp": 240.0},
			{"t": 0.06, "a": 0.03, "d": 0.36, "peak": 0.05, "noise": true, "lp": 4200.0, "hp": 1400.0},
			# 上扬的正弦，带一点五度泛音
			{"t": 0.02, "a": 0.05, "d": 0.40, "peak": 0.10, "type": "sine", "f0": 196.0, "f1": 587.0},
			{"t": 0.02, "a": 0.05, "d": 0.38, "peak": 0.05, "type": "sine", "f0": 294.0, "f1": 880.0},
			# 起转瞬间的一记轻击
			{"t": 0.0, "a": 0.003, "d": 0.07, "peak": 0.08, "type": "triangle", "f0": 1320.0, "f1": 660.0},
		],
		"lock0": [
			{"t": 0.0, "a": 0.004, "d": 0.095, "peak": 0.10, "type": "sine", "f0": 1180.0, "f1": 1109.2},
			{"t": 0.0, "a": 0.006, "d": 0.30, "peak": 0.045, "type": "sine", "f0": 590.0, "f1": 566.4},
			{"t": 0.0, "a": 0.002, "d": 0.030, "peak": 0.030, "noise": true, "lp": 9000.0, "hp": 2500.0},
			{"t": 0.02, "a": 0.01, "d": 0.42, "peak": 0.022, "type": "sine", "f0": 295.0, "f1": 283.2},
		],
		"lock1": [
			{"t": 0.0, "a": 0.004, "d": 0.095, "peak": 0.10, "type": "sine", "f0": 1320.0, "f1": 1240.8},
			{"t": 0.0, "a": 0.006, "d": 0.30, "peak": 0.045, "type": "sine", "f0": 660.0, "f1": 633.6},
			{"t": 0.0, "a": 0.002, "d": 0.030, "peak": 0.030, "noise": true, "lp": 9000.0, "hp": 2500.0},
			{"t": 0.02, "a": 0.01, "d": 0.42, "peak": 0.022, "type": "sine", "f0": 330.0, "f1": 316.8},
		],
		"lock2": [
			{"t": 0.0, "a": 0.004, "d": 0.095, "peak": 0.10, "type": "sine", "f0": 1480.0, "f1": 1391.2},
			{"t": 0.0, "a": 0.006, "d": 0.30, "peak": 0.045, "type": "sine", "f0": 740.0, "f1": 710.4},
			{"t": 0.0, "a": 0.002, "d": 0.030, "peak": 0.030, "noise": true, "lp": 9000.0, "hp": 2500.0},
			{"t": 0.02, "a": 0.01, "d": 0.42, "peak": 0.022, "type": "sine", "f0": 370.0, "f1": 355.2},
		],
		"deny": [{"t": 0.0, "a": 0.004, "d": 0.16, "peak": 0.16, "type": "saw", "f0": 180.0, "f1": 110.0}],
		"combo": [{"t": 0.0, "a": 0.004, "d": 0.13, "peak": 0.14, "type": "square", "f0": 660.0}],
	}


static func _jackpot(tier: int) -> Array:
	var base := [261.63, 329.63, 392.00, 523.25, 659.25, 783.99, 1046.5]
	var parts: Array = []
	for i in 7:
		parts.append({"t": i * 0.045, "a": 0.008, "d": 0.55, "peak": 0.16, "type": "triangle", "f0": base[i]})
		parts.append({"t": i * 0.045, "a": 0.006, "d": 0.32, "peak": 0.07, "type": "square", "f0": base[i] * 2.0})
	parts.append({"t": 0.0, "a": 0.01, "d": 1.1, "peak": 0.34, "type": "sine", "f0": 65.0, "f1": 40.0})
	parts.append({"t": 0.0, "a": 0.006, "d": 0.7, "peak": 0.22, "noise": true, "lp": 9000.0, "hp": 2200.0})
	for i in 5:
		parts.append({"t": 0.1 + i * 0.09, "a": 0.004, "d": 0.30, "peak": 0.10, "noise": true, "lp": 12000.0, "hp": 4000.0})
	if tier >= 1:
		for i in 5:
			parts.append({"t": 0.24 + i * 0.07, "a": 0.005, "d": 0.45, "peak": 0.075, "type": "saw", "f0": base[i % 7] * 3.0})
	if tier >= 2:
		for i in 9:
			parts.append({"t": 0.28 + i * 0.055, "a": 0.006, "d": 0.5, "peak": 0.09, "type": "saw", "f0": base[i % 7] * 4.0})
	if tier >= 3:
		# 传说：低音炮 + 一层高八度，尾音更长
		parts.append({"t": 0.0, "a": 0.02, "d": 1.70, "peak": 0.30, "type": "sine", "f0": 49.0, "f1": 32.0})
		for i in 7:
			parts.append({"t": 0.30 + i * 0.07, "a": 0.006, "d": 0.90, "peak": 0.10, "type": "triangle", "f0": base[i] * 2.0})
	return parts


static func _tick(p: float) -> Array:
	return [{"t": 0.0, "a": 0.002, "d": 0.030, "peak": 0.055, "type": "square",
		"f0": 560.0 + p * 640.0, "f1": 480.0 + p * 500.0}]


static func get_sfx(name: String) -> AudioStreamWAV:
	if _cache.has(name):
		return _cache[name]
	_init_events()
	var parts: Array
	if name.begins_with("tick"):
		var p: float = float(name.substr(4).to_int()) / 8.0 if name.length() > 4 else 0.0
		parts = _tick(p)
	elif name.begins_with("jackpot"):
		var tier: int = name.substr(7).to_int() if name.length() > 7 else 0
		parts = _jackpot(tier)
	else:
		parts = _events.get(name, [])
	var s := _render(parts)
	_cache[name] = s
	return s


static func _render(parts: Array) -> AudioStreamWAV:
	var total := 0.0
	for p in parts:
		var end: float = float(p["t"]) + float(p["a"]) + float(p["d"]) + 0.05
		total = maxf(total, end)
	var n: int = int(RATE * total) + 1
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20240607
	for p in parts:
		var start: int = int(float(p["t"]) * RATE)
		var a: float = float(p["a"])
		var d: float = float(p["d"])
		var peak: float = float(p["peak"])
		var ln: int = int((a + d) * RATE)
		if p.get("noise", false):
			_render_noise(buf, start, ln, a, d, peak, float(p.get("lp", 0.0)), float(p.get("hp", 0.0)), rng)
		else:
			_render_tone(buf, start, ln, a, d, peak, String(p.get("type", "square")),
				float(p["f0"]), float(p.get("f1", 0.0)), float(p.get("detune", 0.0)))
	# 主音量 + 压缩
	var out := PackedFloat32Array()
	out.resize(n)
	var env_db := 0.0
	var attack_c: float = exp(-1.0 / (0.003 * RATE))
	var release_c: float = exp(-1.0 / (0.24 * RATE))
	for i in n:
		var x: float = buf[i] * MASTER
		var db: float = 20.0 * log(maxf(absf(x), 1e-6)) / log(10.0)
		var over: float = db - (-14.0)
		var target: float = 0.0
		if over > 0.0:
			target = -over * (1.0 - 1.0 / 7.0)
			if over < 22.0:
				target = -over * over / (2.0 * 22.0) * (1.0 - 1.0 / 7.0)
		var c: float = attack_c if target < env_db else release_c
		env_db = target + (env_db - target) * c
		out[i] = x * pow(10.0, env_db / 20.0)
	# 归一化到 0.86，头 3ms 淡入、尾 14ms 淡出（避免爆音）
	var peak := 0.0001
	for i in n:
		peak = maxf(peak, absf(out[i]))
	var gain: float = 0.86 / peak
	var fin: int = int(0.003 * RATE)
	var fout: int = int(0.014 * RATE)
	for i in n:
		var g := gain
		if i < fin:
			g *= float(i) / float(maxi(1, fin))
		if i > n - fout:
			g *= float(maxi(0, n - i)) / float(maxi(1, fout))
		out[i] = out[i] * g
	return _wav(out)


static func _render_tone(buf: PackedFloat32Array, start: int, ln: int, a: float, d: float, peak: float,
		type: String, f0: float, f1: float, detune: float) -> void:
	var phase := 0.0
	var n: int = buf.size()
	for i in ln:
		var idx: int = start + i
		if idx >= n:
			break
		var t: float = float(i) / RATE
		var k: float = clampf(t / maxf(a + d, 0.0001), 0.0, 1.0)
		var f: float = f0 if f1 <= 0.0 else f0 * pow(maxf(f1, 20.0) / f0, k)
		if detune != 0.0:
			f *= pow(2.0, detune / 1200.0)
		phase += TAU * f / RATE
		var w: float = fmod(phase, TAU) / TAU
		var v := 0.0
		match type:
			"square":
				v = 1.0 if w < 0.5 else -1.0
			"tri", "triangle":
				v = 4.0 * absf(w - 0.5) - 1.0
			"saw":
				v = w * 2.0 - 1.0
			_:
				v = sin(phase)
		buf[idx] += v * peak * _env(t, a, d)


static func _render_noise(buf: PackedFloat32Array, start: int, ln: int, a: float, d: float, peak: float,
		lp: float, hp: float, rng: RandomNumberGenerator) -> void:
	var n: int = buf.size()
	# RBJ biquad 系数
	var lc := _biquad(lp, true) if lp > 0.0 else []
	var hc := _biquad(hp, false) if hp > 0.0 else []
	var lz1 := 0.0
	var lz2 := 0.0
	var hz1 := 0.0
	var hz2 := 0.0
	for i in ln:
		var idx: int = start + i
		if idx >= n:
			break
		var t: float = float(i) / RATE
		var v: float = rng.randf_range(-1.0, 1.0)
		if not lc.is_empty():
			var y: float = lc[0] * v + lc[1] * lz1 + lc[2] * lz2 - lc[4] * lz1 - lc[5] * lz2
			lz2 = lz1
			lz1 = y
			v = y
		if not hc.is_empty():
			var y2: float = hc[0] * v + hc[1] * hz1 + hc[2] * hz2 - hc[4] * hz1 - hc[5] * hz2
			hz2 = hz1
			hz1 = y2
			v = y2
		buf[idx] += v * peak * _env(t, a, d)


## RBJ 双极滤波器：返回 [b0, b1, b2, a0, a1, a2]（已归一化）
static func _biquad(freq: float, lowpass: bool) -> Array:
	var f: float = clampf(freq, 20.0, RATE * 0.45)
	var w0: float = TAU * f / RATE
	var cw: float = cos(w0)
	var sw: float = sin(w0)
	var q := 0.7071
	var alpha: float = sw / (2.0 * q)
	var b0: float
	var b1: float
	var b2: float
	if lowpass:
		b0 = (1.0 - cw) * 0.5
		b1 = 1.0 - cw
		b2 = b0
	else:
		b0 = (1.0 + cw) * 0.5
		b1 = -(1.0 + cw)
		b2 = b0
	var a0: float = 1.0 + alpha
	return [b0 / a0, b1 / a0, b2 / a0, 1.0, (-2.0 * cw) / a0, (1.0 - alpha) / a0]


## WebAudio env：0.0001 → 线性升到 peak（a 秒）→ 指数降到 0.0001（d 秒）
static func _env(t: float, a: float, d: float) -> float:
	if t < a:
		return lerpf(0.0001, 1.0, t / maxf(a, 0.0001))
	if t <= a + d:
		return pow(0.0001, (t - a) / maxf(d, 0.0001))
	return 0.0


static func _wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var n: int = samples.size()
	var d: int = int(RATE * 0.004)
	var data := PackedByteArray()
	data.resize(n * 4)
	for i in n:
		var l: int = int(clampf(samples[i], -1.0, 1.0) * 32767.0)
		var r: float = samples[i] * 0.85
		if i >= d:
			r += samples[i - d] * 0.15
		data.encode_s16(i * 4, l)
		data.encode_s16(i * 4 + 2, int(clampf(r, -1.0, 1.0) * 32767.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = true
	s.data = data
	return s


## 转盘持续嗡鸣：1 秒可循环的暗噪声 + 低频
static func make_hum() -> AudioStreamWAV:
	var n := RATE
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 991
	var lp := 0.0
	for i in n:
		var t := float(i) / float(RATE)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.06)
		var v := lp * 0.35
		v += sin(TAU * 62.0 * t) * 0.18
		v += sin(TAU * 93.0 * t) * 0.08
		# 首尾交叉淡化，循环无缝
		var edge: float = minf(1.0, minf(float(i), float(n - 1 - i)) / 220.0)
		buf[i] = v * edge
	var st := AudioStreamWAV.new()
	st.format = AudioStreamWAV.FORMAT_16_BITS
	st.mix_rate = RATE
	st.stereo = false
	st.loop_mode = AudioStreamWAV.LOOP_FORWARD
	st.loop_begin = 0
	st.loop_end = n
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	for i in n:
		bytes.encode_s16(i * 2, int(clampf(buf[i], -1.0, 1.0) * 32767.0))
	st.data = bytes
	return st
