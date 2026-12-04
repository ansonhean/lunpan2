extends RefCounted
## 配置：调色板 / 稀有度 / 卡牌 / 武器 / 文案（含 i18n）

# ---------- 调色板（取自素材：深紫底 + 金/红/蓝 三色环 + 米白卡槽） ----------
static var PAL := {
	"bg":      Color("#241531"),
	"bg2":     Color("#1B1026"),
	"panel":   Color("#2C1C3A"),
	"panel2":  Color("#231631"),
	"ink":     Color("#170D1F"),
	"ink2":    Color("#412B55"),
	"cream":   Color("#F2E7CE"),
	"cream2":  Color("#D6C4A2"),
	"gold":    Color("#C9962B"),
	"gold_lt": Color("#E8BB4A"),
	"gold_dk": Color("#8A6416"),
	"gold_hi": Color("#EDA63A"),
	"gold_hi_dk": Color("#B26E14"),
	"red":     Color("#C0392B"),
	"red_lt":  Color("#D9564A"),
	"red_dk":  Color("#8E2A20"),
	"blue":    Color("#2E6BAA"),
	"blue_lt": Color("#4C8FCB"),
	"blue_dk": Color("#1F4877"),
	"purple":  Color("#8A6AC0"),
	"green":   Color("#3E8E5A"),
	"white":   Color("#FFF8E6"),
}

# ---------- 三环：外金(16) 中红(8) 内蓝(4) ----------
static var RING_COUNT := [16, 8, 4]
static var RING_COL := ["gold", "red", "blue"]
# 外环专用高级橙金（比 UI 的金更亮更暖）
static var BAND_COL := ["gold_hi", "red", "blue"]

static var RARITY := ["普通", "稀有", "史诗", "传说"]
static var RARITY_EN := ["Common", "Rare", "Epic", "Legend"]
static var RARITY_COL := [Color("#9AA0AE"), Color("#4C8FCB"), Color("#C24A38"), Color("#F0C24A")]
static var BASE_RATE := [30, 30, 20, 10]

# ---------- 卡牌：金16 / 红8 / 蓝4 = 28 张 ----------
# ring: 0=外金 1=中红 2=内蓝 ; glyph 用于程序化绘制图标
# e: dmg 伤害 / spd 攻速 / crit 暴击 / hit 命中 / rate 成功率
static func cards_gold() -> Array:
	return [
		{"n": "破甲",   "g": "sword",  "e": {"hit": 8}},
		{"n": "撕裂",   "g": "claw",   "e": {"crit": 7}},
		{"n": "强韧",   "g": "shield", "e": {"dmg": 22}},
		{"n": "蓄力",   "g": "bolt",   "e": {"spd": 0.55}},
		{"n": "重击",   "g": "hammer", "e": {"dmg": 34}},
		{"n": "处决",   "g": "skull",  "e": {"crit": 10}},
		{"n": "淬毒",   "g": "drop",   "e": {"hit": 6}},
		{"n": "狂怒",   "g": "flame",  "e": {"dmg": 15, "spd": 0.18}},
		{"n": "磁化",   "g": "spiral", "e": {"hit": 5}},
		{"n": "精准",   "g": "eye",    "e": {"crit": 6}},
		{"n": "疾风",   "g": "wind",   "e": {"spd": 0.42}},
		{"n": "幸运星", "g": "star",   "e": {"crit": 8}},
		{"n": "电荷",   "g": "bolt",   "e": {"hit": 9}},
		{"n": "暴走",   "g": "flame",  "e": {"dmg": 26}},
		{"n": "巨力",   "g": "hammer", "e": {"dmg": 30}},
		{"n": "锐锋",   "g": "sword",  "e": {"crit": 5, "dmg": 12}},
	]

static func cards_red() -> Array:
	return [
		{"n": "狂暴", "g": "flame",  "e": {"dmg": 18}},
		{"n": "嗜血", "g": "drop",   "e": {"hit": 7}},
		{"n": "疾速", "g": "wind",   "e": {"spd": 0.35}},
		{"n": "破军", "g": "burst",  "e": {"dmg": 25}},
		{"n": "残忍", "g": "skull",  "e": {"crit": 9}},
		{"n": "连击", "g": "chain",  "e": {"spd": 0.5}},
		{"n": "贯穿", "g": "burst",  "e": {"hit": 11}},
		{"n": "血刃", "g": "claw",   "e": {"dmg": 20}},
	]

static func cards_blue() -> Array:
	return [
		{"n": "霜蓝", "g": "snow", "e": {"rate": 9}},
		{"n": "冻土", "g": "snow", "e": {"rate": 8}},
		{"n": "潮汐", "g": "wave", "e": {"rate": 7}},
		{"n": "急冻", "g": "snow", "e": {"rate": 6}},
	]

## 汇总成完整卡池（带 ring / id / 描述）
static func build_deck() -> Array:
	var out: Array = []
	var pools := [cards_gold(), cards_red(), cards_blue()]
	var uid := 0
	for ring in 3:
		for c in pools[ring]:
			var d: Dictionary = c.duplicate(true)
			d["ring"] = ring
			d["id"] = uid
			d["desc"] = describe(d["e"])
			out.append(d)
			uid += 1
	return out

static var _deck_cache: Array = []

static func deck_by_id(id: int) -> Dictionary:
	if _deck_cache.is_empty():
		_deck_cache = build_deck()
	for c in _deck_cache:
		if int(c["id"]) == id:
			return c
	return {}

static func describe(e: Dictionary) -> String:
	var parts: Array = []
	if e.has("dmg"):  parts.append("伤害 +%d" % e["dmg"])
	if e.has("spd"):  parts.append("攻速 +%.2f" % e["spd"])
	if e.has("crit"): parts.append("暴击 +%d%%" % e["crit"])
	if e.has("hit"):  parts.append("命中 +%d%%" % e["hit"])
	if e.has("rate"): parts.append("跳级 +%d%%" % e["rate"])
	return " / ".join(parts)

# ---------- 武器：8 把 ----------
static func build_weapons() -> Array:
	return [
		{"n": "黄铜手枪", "cat": "短枪", "r": 0, "dmg": 52,  "spd": 5.4, "crit": 28},
		{"n": "秘银左轮", "cat": "短枪", "r": 1, "dmg": 84,  "spd": 5.0, "crit": 33},
		{"n": "铁砧战锤", "cat": "重锤", "r": 0, "dmg": 96,  "spd": 3.0, "crit": 18},
		{"n": "山岳崩击", "cat": "重锤", "r": 2, "dmg": 142, "spd": 2.6, "crit": 22},
		{"n": "猎手弩炮", "cat": "弩炮", "r": 0, "dmg": 70,  "spd": 4.4, "crit": 24},
		{"n": "星陨弩炮", "cat": "弩炮", "r": 3, "dmg": 188, "spd": 3.6, "crit": 30},
		{"n": "橡木法杖", "cat": "法杖", "r": 1, "dmg": 60,  "spd": 4.0, "crit": 36},
		{"n": "永冻之杖", "cat": "法杖", "r": 2, "dmg": 120, "spd": 4.2, "crit": 40},
	]

## 炼金产出武器名（金色新武器）——按品类×稀有度组合
static func forge_name(cat: String, rar: int) -> String:
	var pre := ["", "秘银", "虚空", "熔金"]
	var suf := {"短枪": "手枪", "重锤": "战锤", "弩炮": "弩炮", "法杖": "法杖"}
	return "%s%s" % [pre[rar], suf.get(cat, "武器")]

static func rarity_of_roll(v: float) -> int:
	if v < 0.30: return 0
	if v < 0.60: return 1
	if v < 0.80: return 2
	return 3

# ---------- 文案 / i18n ----------
static var LANG := "zh"

static var STR := {
	"zh": {
		"title": "命运轮盘", "subtitle": "FATE WHEEL",
		"gear": "装备", "cards": "符文", "forges": "炼金", "best": "最佳", "combo": "连击",
		"vault": "武器栏", "vault_en": "WEAPON VAULT", "deck": "符文背包", "deck_en": "RUNE BAG",
		"start": "开始炼金", "start_en": "START FORGE", "spinning": "轮盘飞转中",
		"master": "主锻位", "empty": "空",
		"base": "基础", "rate": "成功率", "predict": "预测",
		"hit": "命中", "miss": "未命中", "win": "炼金成功", "lose": "炼金失败",
		"consumed": "已消耗", "kept": "武器保留", "added": "新武器已入库", "quality": "品质", "jump_ok": "跳级成功", "merged": "4 把武器已熔合",
		"dmg": "伤害", "spd": "攻速", "crit": "暴击", "hitrate": "命中",
		"click_cont": "点击任意处继续", "hint": "点符文放入对应色环 · 点环上符文取回 · 点武器设为主锻位",
		"need4": "中心需要 4 把武器才能炼金", "need4_btn": "放入 4 把武器", "empty_ring": "轮盘为空，请先放入符文", "page": "页",
		"legend": "传说", "epic": "史诗", "rare": "稀有", "common": "普通",
		"difficulty": "稀有度 · 跳级概率", "no_deck": "背包已空", "all": "全部", "gold_ring": "金", "red_ring": "红", "blue_ring": "蓝",
		"imprint": "符文印记", "rune_bonus": "符文加成", "rune_none": "无", "runes_bag": "符文",
	},
	"en": {
		"title": "FATE WHEEL", "subtitle": "ALCHEMY",
		"gear": "Gear", "cards": "Runes", "forges": "Forges", "best": "Best", "combo": "Combo",
		"vault": "WEAPON VAULT", "vault_en": "8 PIECES", "deck": "RUNE BAG", "deck_en": "28 RUNES",
		"start": "START FORGE", "start_en": "SPIN", "spinning": "SPINNING",
		"master": "Master", "empty": "Empty",
		"base": "Base", "rate": "Rate", "predict": "Est",
		"hit": "HIT", "miss": "MISS", "win": "SUCCESS", "lose": "FIZZLE",
		"consumed": "consumed", "kept": "weapon kept", "added": "new weapon forged", "quality": "QUALITY", "jump_ok": "TIER UP", "merged": "4 weapons merged",
		"dmg": "DMG", "spd": "SPD", "crit": "CRIT", "hitrate": "ACC",
		"click_cont": "CLICK TO CONTINUE", "hint": "Click a rune to slot it · click a slotted rune to take it back",
		"need4": "Need 4 weapons in the center", "need4_btn": "NEED 4 WEAPONS", "empty_ring": "Wheel is empty - slot some runes", "page": "",
		"legend": "Legend", "epic": "Epic", "rare": "Rare", "common": "Common",
		"difficulty": "RARITY · JUMP RATE", "no_deck": "BAG EMPTY", "all": "ALL", "gold_ring": "GOLD", "red_ring": "RED", "blue_ring": "BLUE",
		"imprint": "RUNE MARKS", "rune_bonus": "Rune bonus", "rune_none": "none", "runes_bag": "RUNES",
	},
}

static func T(k: String) -> String:
	return STR[LANG].get(k, k)
