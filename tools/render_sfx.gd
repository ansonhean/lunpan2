extends SceneTree
## 离线渲染所有音效到 wav，用于验证合成器输出非静音
const Sfx := preload("res://scripts/Sfx.gd")

func _initialize() -> void:
	var dir := "C:/Temp/gwsfx/"
	DirAccess.make_dir_recursive_absolute(dir)
	var names: Array = ["cardtap", "click", "hover", "place", "take", "spinup", "lock0", "lock1", "lock2", "deny", "combo"]
	for i in 9:
		names.append("tick%d" % i)
	for i in 4:
		names.append("jackpot%d" % i)
	for n in names:
		var s: AudioStreamWAV = Sfx.get_sfx(n)
		var e: int = s.save_to_wav(dir + n + ".wav")
		var peak := 0
		for i in range(0, s.data.size(), 4):
			peak = maxi(peak, absi(s.data.decode_s16(i)))
		print("%-10s frames=%6d len=%5.2fs peak=%5d save=%d" % [n, s.data.size() / 4, s.get_length(), peak, e])
	var h: AudioStreamWAV = Sfx.make_hum()
	h.save_to_wav(dir + "hum.wav")
	print("hum        frames=%6d len=%5.2fs" % [h.data.size() / 2, h.get_length()])
	quit()