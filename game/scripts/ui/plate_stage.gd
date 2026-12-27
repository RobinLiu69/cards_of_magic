extends Node
## 課本插圖的小攝影棚：把模型擺在羊皮紙前拍成圖版。
## 卡圖平常用 tools/bake_plates.tscn 預先拍好的 assets/plates/*.webp；沒有圖檔的卡牌才在遊戲中即時拍。

const ModelLib := preload("res://scripts/battle/model_lib.gd")
const CreatureAnim := preload("res://scripts/battle/creature_anim.gd")
const Ink := preload("res://scripts/battle/ink.gd")
const BG := preload("res://shaders/plate_bg.gdshader")
const FLOOR := preload("res://shaders/plate_floor.gdshader")
const WARD := preload("res://shaders/ward.gdshader")
const KINDS := {"fire": 0, "water": 1, "wood": 2, "wind": 3, "earth": 4, "warlock": 5, "holy": 6, "arcane": 7, "plague": 8, "elemental": 9, "trickster": 11, "dream": 12, "fallen": 13}
const ASPECT := 176.0 / 112.0

## 沒有自己模型的卡牌：用道具與特效擺出一幅靜物。每件＝[模型, 顏色組（空＝卡牌自己的）, 位置, 旋轉（度）, 大小]
const SCENES := {
	"old_tome": {"p": [["old_tome", "", Vector3.ZERO, Vector3(-24, 18, 0), 1.0]]},
	"arcane_staff": {"p": [["arcane_staff", "", Vector3.ZERO, Vector3(0, 28, 0), 1.0]], "top": 0.42},
	"elemental_staff": {"p": [["elemental_staff", "", Vector3.ZERO, Vector3(0, 28, 0), 1.0]], "top": 0.42},
	"ritual_scepter": {"p": [["ritual_scepter", "", Vector3.ZERO, Vector3(0, 28, 0), 1.0]], "top": 0.35},
	"blessed_disciple": {"p": [["blessed_disciple", "", Vector3.ZERO, Vector3(0, 28, 0), 1.0]], "top": 0.42},
	"silent_disciple": {"p": [["silent_disciple", "", Vector3.ZERO, Vector3(0, 28, 0), 1.0]], "top": 0.42},
	"underworld_king": {"p": [["underworld_king", "", Vector3.ZERO, Vector3(0, 26, 0), 1.0]], "top": 0.30},
	"wraith": {"p": [["wraith", "", Vector3.ZERO, Vector3(0, 28, 0), 1.0]], "top": 0.22},
	"fireball": {"p": [["fx_comet", "", Vector3(0, 1.0, 0), Vector3(-16, 76, 0), 0.62], ["fx_comet", "", Vector3(1.75, 0.95, 0.3), Vector3(-22, 80, 0), 0.13], ["fx_comet", "", Vector3(1.15, 0.45, -0.3), Vector3(-12, 76, 0), 0.10]]},
	"greater_fireball": {"p": [["fx_comet", "", Vector3(-0.5, 1.5, 0), Vector3(-24, 74, 8), 1.05], ["fx_comet", "", Vector3(-1.5, 0.45, -0.5), Vector3(-18, 60, 0), 0.30], ["fx_comet", "", Vector3(0.9, 0.55, -0.7), Vector3(-20, 60, 0), 0.38], ["fx_burst", "", Vector3(-1.9, 0.0, 0.2), Vector3.ZERO, 0.6]]},
	"water_ball": {"p": [["fx_comet", "", Vector3(-0.95, 0.75, -0.3), Vector3(-10, 65, 0), 0.40], ["fx_comet", "", Vector3(0.15, 1.45, 0.1), Vector3(-14, 65, 0), 0.40], ["fx_comet", "", Vector3(0.75, 0.55, -0.5), Vector3(-10, 65, 0), 0.40]]},
	"tidal_wave": {"p": [["fx_wave", "", Vector3(0, 0, 0.3), Vector3(0, 74, 0), 1.35], ["fx_wave", "", Vector3(-1.45, 0, -0.1), Vector3(0, 66, 0), 0.62], ["fx_wave", "", Vector3(1.5, 0, 0.6), Vector3(0, 80, 0), 0.95], ["t_water_a", "", Vector3(-0.3, 0, -1.0), Vector3(0, 0, 0), 0.8]]},
	"absorb": {"p": [["t_wood_a", "", Vector3(0, 0, 0), Vector3(0, 20, 0), 1.3], ["fx_vine", "", Vector3(0, 0, 0), Vector3(0, 100, 0), 0.72], ["fx_shard", "", Vector3(-0.8, 1.1, -0.2), Vector3(0, 0, 14), 0.28], ["fx_shard", "", Vector3(0.75, 1.3, 0), Vector3(0, 0, -10), 0.24]]},
	"flourish": {"p": [["wood_spirit", "", Vector3(0, 0, -0.1), Vector3(0, 12, 0), 1.15], ["fx_vine", "", Vector3(-0.95, 0, 0.5), Vector3(0, 40, 0), 0.8], ["fx_vine", "", Vector3(0.95, 0, 0.4), Vector3(0, 190, 0), 0.7], ["t_wood_b", "", Vector3(-0.65, 0, -0.6), Vector3.ZERO, 0.8], ["t_wood_b", "", Vector3(0.75, 0, -0.5), Vector3(0, 70, 0), 0.7]]},
	"blow_away": {"p": [["fx_tornado", "", Vector3(0, 0, 0), Vector3(0, 0, -7), 0.72], ["rabbit", "arcane", Vector3(0.45, 1.75, -0.45), Vector3(28, 30, 42), 0.62], ["pl_page", "", Vector3(-0.85, 1.1, -0.2), Vector3(20, 30, 30), 0.6]]},
	"storm": {"p": [["fx_tornado", "", Vector3(-0.2, 0, 0), Vector3(0, 0, 6), 0.95], ["fx_tornado", "", Vector3(1.35, 0, 0.7), Vector3(0, 50, -5), 0.6], ["pl_page", "", Vector3(-1.25, 1.3, -0.3), Vector3(20, 40, 35), 0.75], ["pl_page", "", Vector3(0.75, 1.95, -0.4), Vector3(-30, -20, -40), 0.7], ["pl_page", "", Vector3(-1.0, 2.15, 0.2), Vector3(60, 10, -15), 0.6], ["pl_page", "", Vector3(1.0, 0.75, -0.7), Vector3(70, 30, 20), 0.6]]},
	"rockfall": {"p": [["fx_rock", "", Vector3(-0.1, 1.45, 0), Vector3(20, 30, 10), 1.5], ["fx_rock", "", Vector3(1.05, 0.9, -0.2), Vector3(80, 10, 40), 0.95], ["fx_rock", "", Vector3(-1.05, 0.75, -0.2), Vector3(10, 120, 60), 0.85], ["fx_rock", "", Vector3(0.45, 0.2, -0.7), Vector3(50, 70, 0), 0.55], ["t_earth_a", "", Vector3(-0.1, 0, 0.5), Vector3.ZERO, 0.9]]},
	"stone_skin": {"p": [["earth_spirit", "", Vector3(0, 0, 0), Vector3(0, 24, 0), 1.0], ["t_earth_a", "", Vector3(-0.95, 0, 0.75), Vector3(0, 40, 0), 0.95], ["t_earth_a", "", Vector3(1.0, 0, 0.8), Vector3(0, 160, 0), 0.9], ["fx_rock", "", Vector3(-0.85, 0.18, -0.65), Vector3(30, 0, 0), 0.40], ["fx_rock", "", Vector3(0.95, 0.12, -0.55), Vector3(80, 40, 0), 0.28]], "dome": 1.02, "c": 0.72},
	"shadow_strike": {"p": [["fx_hand", "", Vector3(0.2, 0, 0.2), Vector3(-14, 20, 10), 1.15], ["fx_crescent", "", Vector3(-0.35, 0.95, -0.7), Vector3(70, 10, 38), 0.85]]},
	"soul_drain": {"p": [["fx_hand", "", Vector3(0, 0, 0), Vector3(0, 25, 0), 1.0], ["fx_comet", "blood", Vector3(0.02, 1.45, -0.2), Vector3(-80, 0, 0), 0.24], ["fx_shard", "blood", Vector3(-0.75, 0.9, -0.2), Vector3(0, 0, 20), 0.2], ["fx_shard", "blood", Vector3(0.7, 1.15, -0.1), Vector3(0, 0, -20), 0.2]]},
	"soul_chain": {"p": [["arcane_battery", "arcane", Vector3(0, 0.15, 0), Vector3(0, 24, 6), 1.0], ["pl_chain", "", Vector3(0, -0.02, 0), Vector3(8, 0, 6), 0.80], ["fx_hand", "", Vector3(0.95, 0, 0.55), Vector3(0, 30, 14), 0.75]]},
	"wither": {"p": [["t_dark_a", "", Vector3(-0.15, 0, 0), Vector3(0, 20, 0), 1.5], ["t_dark_b", "", Vector3(0.75, 0, 0.35), Vector3(0, 80, 0), 1.0], ["fx_shard", "", Vector3(-0.75, 0.5, -0.2), Vector3(0, 0, 60), 0.22]]},
	"fel_overload": {"p": [["fx_burst", "", Vector3(0, 0.55, 0), Vector3.ZERO, 1.0], ["fx_burst", "blood", Vector3(0, 0.5, 0), Vector3(180, 40, 0), 0.75], ["fx_shard", "", Vector3(-1.1, 0.9, -0.2), Vector3(0, 0, 50), 0.35], ["fx_shard", "", Vector3(1.1, 1.0, -0.2), Vector3(0, 0, -50), 0.35], ["fx_shard", "", Vector3(0.75, 0.1, -0.7), Vector3(0, 0, -120), 0.28]]},
	"raise_dead": {"p": [["fx_skull", "", Vector3(0, 0.25, 0.35), Vector3(0, 10, 0), 1.05], ["fx_hand", "", Vector3(-0.85, -0.15, -0.2), Vector3(0, -15, 8), 0.75], ["fx_hand", "", Vector3(0.9, -0.2, -0.25), Vector3(0, 40, -10), 0.68], ["t_dark_b", "", Vector3(0.1, 0, -0.7), Vector3(0, 30, 0), 0.6]]},
	"redemption": {"p": [["light_wisp", "", Vector3(0, 0.05, -0.2), Vector3(0, 12, 0), 1.0], ["fx_wings", "", Vector3(0, 0.05, 0.4), Vector3.ZERO, 0.62], ["t_holy_a", "", Vector3(-0.8, 0, -0.4), Vector3.ZERO, 0.6]]},
	"sanctuary": {"p": [["rabbit", "arcane", Vector3(0, 0, 0), Vector3(0, 30, 0), 1.15], ["t_holy_a", "", Vector3(-0.85, 0, 0.25), Vector3.ZERO, 0.75], ["t_holy_b", "", Vector3(0.85, 0, 0.3), Vector3.ZERO, 0.75]], "dome": 0.98},
	"judgment": {"p": [["fx_sword", "", Vector3(0, 0.0, 0), Vector3(0, 28, 0), 0.8], ["fx_rune", "", Vector3(0, 0.03, 0), Vector3.ZERO, 1.0], ["fx_shard", "", Vector3(-0.75, 1.5, 0), Vector3.ZERO, 0.3], ["fx_shard", "", Vector3(0.8, 1.1, 0), Vector3.ZERO, 0.3]]},
	"hope": {"p": [["t_holy_a", "", Vector3(0, 0, 0), Vector3(0, 15, 0), 1.6], ["fx_shard", "", Vector3(0, 1.75, 0), Vector3.ZERO, 0.42], ["fx_shard", "", Vector3(-0.7, 1.25, 0), Vector3(0, 0, 15), 0.24], ["fx_shard", "", Vector3(0.65, 1.35, 0), Vector3(0, 0, -15), 0.24]]},
	"guidance": {"p": [["lamp", "", Vector3(0, 0, 0), Vector3(0, 30, 0), 1.0], ["pl_page", "", Vector3(-0.75, 1.25, -0.2), Vector3(12, 25, 16), 0.72], ["pl_page", "", Vector3(0.75, 1.45, -0.2), Vector3(12, -25, -16), 0.72]], "top": 0.62},
	"heal": {"p": [["fx_hand", "", Vector3(0, 0, 0), Vector3(-6, 20, 0), 1.0], ["fx_shard", "", Vector3(0.05, 1.75, -0.25), Vector3.ZERO, 0.55], ["fx_shard", "", Vector3(-0.75, 1.15, 0), Vector3(0, 0, 18), 0.26], ["fx_shard", "", Vector3(0.75, 1.0, 0), Vector3(0, 0, -18), 0.26], ["t_holy_a", "", Vector3(0.7, 0, -0.4), Vector3.ZERO, 0.6]]},
	"manna": {"p": [["pl_bread", "", Vector3(0, 0, 0), Vector3(0, 18, 0), 1.0], ["t_holy_b", "", Vector3(-0.8, 0, 0.35), Vector3.ZERO, 0.9], ["fx_shard", "", Vector3(0.1, 0.95, 0.1), Vector3.ZERO, 0.26], ["fx_shard", "", Vector3(0.62, 0.75, 0.1), Vector3.ZERO, 0.17], ["fx_shard", "", Vector3(-0.4, 0.8, 0), Vector3.ZERO, 0.15]]},
	"divine_protection": {"p": [["light_aegis", "", Vector3(0, 0, 0), Vector3(0, 16, 0), 1.0], ["fx_wings", "", Vector3(0, 0.25, 0.45), Vector3.ZERO, 0.6]]},
	"wisdom": {"p": [["old_tome", "", Vector3(0, -0.5, 0), Vector3(-16, 14, 0), 1.5], ["fx_shard", "", Vector3(-0.6, 0.85, -0.1), Vector3.ZERO, 0.26], ["fx_shard", "", Vector3(-0.1, 1.15, 0), Vector3.ZERO, 0.34]]},
	"disrupt": {"p": [["fx_rune", "", Vector3(0, 0.95, 0.2), Vector3(82, 0, 20), 0.95], ["fx_crescent", "blood", Vector3(0.1, 0.95, -0.35), Vector3(75, 0, -38), 0.95], ["fx_shard", "", Vector3(-1.1, 1.4, 0), Vector3(0, 0, 60), 0.36], ["fx_shard", "", Vector3(1.15, 0.45, 0), Vector3(0, 0, -60), 0.36], ["fx_shard", "", Vector3(1.0, 1.5, 0), Vector3(0, 0, -40), 0.26]]},
	"barrier": {"p": [["student_a", "", Vector3(0, 0, 0), Vector3(0, 22, 0), 1.0], ["fx_rune", "", Vector3(0, 0.03, 0), Vector3.ZERO, 1.05]], "dome": 1.25, "c": 0.95},
	"arcane_charge": {"p": [["fx_dart", "", Vector3(-0.3, 0.95, -0.1), Vector3(-6, 66, 0), 0.75], ["fx_rune", "", Vector3(0.85, 0.95, 0.35), Vector3(80, 0, -62), 0.62]]},
	"foresight": {"p": [["pl_page", "", Vector3(-1.25, 0.60, 0.25), Vector3(0, 26, 22), 1.0], ["pl_page", "", Vector3(-0.66, 0.84, 0.08), Vector3(0, 14, 11), 1.0], ["pl_page", "", Vector3(0, 1.10, -0.15), Vector3.ZERO, 1.15], ["pl_page", "", Vector3(0.66, 0.84, 0.08), Vector3(0, -14, -11), 1.0], ["pl_page", "", Vector3(1.25, 0.60, 0.25), Vector3(0, -26, -22), 1.0], ["fx_shard", "", Vector3(0, 0.62, -0.5), Vector3.ZERO, 0.42], ["fx_rune", "", Vector3(0, 0.12, -0.1), Vector3.ZERO, 0.8]]},
	"arcane_missiles": {"p": [["fx_dart", "", Vector3(-0.85, 1.45, 0), Vector3(-6, 66, 0), 0.42], ["fx_dart", "", Vector3(-1.2, 0.95, -0.2), Vector3(-2, 66, 0), 0.42], ["fx_dart", "", Vector3(-0.9, 0.42, -0.4), Vector3(3, 66, 0), 0.42], ["fx_dart", "", Vector3(0.2, 1.25, 0.2), Vector3(-4, 66, 0), 0.34], ["fx_dart", "", Vector3(0.1, 0.65, 0.0), Vector3(1, 66, 0), 0.34]]},
	"arcane_cleave": {"p": [["arcane_jackal", "", Vector3(0.75, 0, 0.35), Vector3(0, 62, 0), 1.05, 0.62], ["fx_crescent", "", Vector3(-0.35, 0.80, -0.35), Vector3(62, 56, 10), 1.0]]},
	"arcane_energy": {"p": [["fx_burst", "", Vector3(0, 0.85, 0), Vector3.ZERO, 0.62], ["fx_burst", "", Vector3(0, 0.90, 0), Vector3(180, 40, 0), 0.62], ["fx_rune", "", Vector3(0, 0.88, 0.35), Vector3(76, 0, 12), 1.05]]},
	"sudden_death": {"p": [["fx_skull", "", Vector3(0, 0, 0), Vector3(0, 16, 0), 1.2], ["fx_crescent", "ink", Vector3(0.0, 0.95, 0.65), Vector3(75, 0, 28), 1.15]]},
	"weather_vane": {"p": [["pl_vane", "", Vector3(0, 0, 0), Vector3(0, 24, 0), 1.0], ["fx_tornado", "wind", Vector3(1.05, 0.5, 1.0), Vector3(0, 0, -8), 0.40]], "top": 0.25},
	"pestilence": {"p": [["t_plague_a", "", Vector3(-0.35, 0, 0), Vector3(0, 20, 0), 1.3], ["t_plague_b", "", Vector3(0.7, 0, -0.1), Vector3(0, 0, 0), 1.15], ["fx_skull", "", Vector3(0.35, 0.65, 0.5), Vector3(0, 10, 0), 0.62]]},
	"sick_leave": {"p": [["pl_flask", "", Vector3(0, 0, 0), Vector3(0, 14, 0), 1.0], ["t_plague_a", "", Vector3(0.75, 0, 0.45), Vector3.ZERO, 0.55]]},
	"bestow": {"p": [["fx_hand", "", Vector3(-0.35, 0, 0), Vector3(0, 20, -28), 0.95], ["fx_comet", "", Vector3(0.95, 1.1, -0.2), Vector3(-10, -65, 0), 0.32], ["fx_shard", "", Vector3(1.45, 0.65, 0), Vector3(0, 0, -70), 0.2]]},
	"spread_fear": {"p": [["fx_skull", "ink", Vector3(0, 0.1, 0.4), Vector3(0, 8, 0), 1.25], ["fx_skull", "", Vector3(-1.05, 0, -0.1), Vector3(0, 32, 0), 0.68], ["fx_skull", "", Vector3(1.05, 0, -0.1), Vector3(0, -14, 0), 0.68]]},
	"plague_reversal": {"p": [["fx_rune", "", Vector3(0, 0.03, 0), Vector3.ZERO, 1.05], ["t_plague_a", "", Vector3(-0.45, 0, 0.1), Vector3.ZERO, 0.95], ["t_wood_b", "", Vector3(0.45, 0, 0.0), Vector3.ZERO, 1.35], ["fx_shard", "", Vector3(0.45, 1.0, 0), Vector3.ZERO, 0.24]]},
	"pandemic": {"p": [["plague_rat", "", Vector3(0, 0, -0.35), Vector3(0, 48, 0), 1.0], ["plague_rat", "", Vector3(-1.0, 0, 0.55), Vector3(0, 42, 0), 0.85], ["plague_rat", "", Vector3(1.05, 0, 0.45), Vector3(0, 55, 0), 0.85], ["fx_skull", "", Vector3(0.05, 0.55, 1.2), Vector3(0, 8, 0), 0.95]]},
	"mutation": {"p": [["filth_pig", "", Vector3(0, 0, 0), Vector3(0, 40, 0), 1.0], ["fx_burst", "", Vector3(0.35, 0.72, 0.5), Vector3(0, 0, -24), 0.85], ["t_plague_b", "", Vector3(-0.8, 0, -0.5), Vector3.ZERO, 0.8]]},
	# 詐術術師
	"stealing_hand": {"p": [["stealing_hand", "", Vector3.ZERO, Vector3(0, 38, 0), 1.0]]},
	"blackrock_tower": {"p": [["blackrock_tower", "", Vector3.ZERO, Vector3(0, 26, 0), 1.0]], "top": 0.36},
	"pigeon": {"p": [["pigeon", "", Vector3(0, 0, 0), Vector3(0, 26, 0), 1.0]]},
	"pickpocket": {"p": [["pl_deck", "", Vector3(0.30, 0, 0.15), Vector3(0, -24, 0), 1.55], ["stealing_hand", "", Vector3(-0.62, 0.30, -0.05), Vector3(0, -58, 0), 0.82], ["pl_card", "", Vector3(-1.05, 0.95, 0.35), Vector3(14, 26, 24), 0.62]]},
	"mimicry": {"p": [["pl_mask", "", Vector3(-0.52, 0.05, 0.0), Vector3(0, 34, 7), 1.0], ["pl_mask", "arcane", Vector3(0.62, 0.12, 0.45), Vector3(0, -30, -7), 0.92], ["pl_card", "", Vector3(0.10, 0.02, -0.55), Vector3(16, 8, -14), 0.62]]},
	"pass_swap": {"p": [["pl_deck", "", Vector3(-0.95, 0, 0), Vector3(0, 24, 0), 1.05], ["pl_deck", "", Vector3(0.95, 0, 0), Vector3(0, -160, 0), 1.05], ["pl_card", "", Vector3(-0.55, 0.62, 0.0), Vector3(10, 16, 40), 0.66], ["pl_cardr", "", Vector3(-0.02, 0.88, 0.0), Vector3(10, 6, 86), 0.66], ["pl_card", "", Vector3(0.70, 0.64, 0.0), Vector3(10, -16, 138), 0.66]]},
	"switcheroo": {"p": [["pl_hat", "", Vector3(0, 0, 0), Vector3(0, 0, -5), 1.0], ["pl_rose", "", Vector3(0.02, 0.30, 0.0), Vector3(0, 20, -14), 0.92], ["pl_card", "", Vector3(-0.42, 0.52, 0.05), Vector3(10, 24, 30), 0.72], ["pl_cardr", "", Vector3(0.52, 0.48, 0.05), Vector3(10, -20, -34), 0.72]]},
	"eavesdrop": {"p": [["pl_door", "", Vector3(0.25, 0, 0.25), Vector3(0, -10, 0), 1.0], ["pigeon", "", Vector3(-0.72, 0.28, -0.35), Vector3(0, 150, 0), 0.92]], "top": 0.10},
	"robbery": {"p": [["pl_sack", "", Vector3(0.10, 0, 0), Vector3(0, 12, 0), 1.0], ["stealing_hand", "", Vector3(-0.70, 0.28, -0.42), Vector3(0, -62, 0), 0.80]]},
	"covert_action": {"p": [["sata", "", Vector3(0.05, 0, 0), Vector3(0, 74, 0), 1.0], ["pl_door", "", Vector3(1.05, 0, 0.75), Vector3(0, -26, 0), 1.10]], "top": 0.30},
	"empty_handed": {"p": [["pl_wolf", "", Vector3(0, 0, 0), Vector3(0, 34, 0), 1.0], ["pl_cardr", "", Vector3(-1.15, 0.62, 0.1), Vector3(12, 26, 22), 0.60]], "top": 0.16},
	"plagiarism": {"p": [["pl_quill", "", Vector3(0.55, 0, -0.1), Vector3(0, 0, 0), 0.95], ["pl_page", "", Vector3(-0.72, 0.10, 0.10), Vector3(-6, 24, 9), 1.25], ["pl_page", "", Vector3(-0.12, 0.22, 0.45), Vector3(-6, 14, -5), 1.25], ["pl_mask", "", Vector3(-1.02, 0.12, -0.35), Vector3(0, 26, 8), 0.62]]},
	# 夢境行者
	"scorned_one": {"p": [["scorned_one", "", Vector3.ZERO, Vector3(0, 18, 0), 1.0]], "top": 0.44},
	"nm_scorned": {"p": [["scorned_one", "", Vector3(0, 0, 0.35), Vector3(0, 14, 0), 1.0], ["pl_mask", "", Vector3(-1.30, 0.75, 0.0), Vector3(0, -30, 12), 0.72], ["pl_mask", "", Vector3(1.32, 0.95, 0.1), Vector3(0, 40, -14), 0.66], ["pl_mask", "", Vector3(-1.05, 1.75, 0.6), Vector3(0, -24, -10), 0.55]], "top": 0.42},
	"nm_pursuit": {"p": [["arcane_jackal", "dream", Vector3(-0.55, 0, 0.35), Vector3(0, -58, 0), 1.10, 0.85], ["arcane_jackal", "dream", Vector3(-1.15, 0, 1.05), Vector3(0, -54, 0), 1.0, 0.6], ["rabbit", "", Vector3(0.95, 0, -0.35), Vector3(0, -62, 0), 0.72]]},
	"nm_shackle": {"p": [["student_b", "", Vector3(0, 0, 0), Vector3(0, 20, 0), 1.0], ["pl_chain", "", Vector3(0, 0.25, 0), Vector3(7, 0, 9), 0.72], ["pl_chain", "", Vector3(0, 0.55, 0), Vector3(-9, 60, -7), 0.62]], "top": 0.12},
	"nm_wall": {"p": [["pl_wall", "", Vector3(0.10, 0, 0.2), Vector3(0, 30, 0), 1.0], ["fx_dart", "blood", Vector3(-0.42, 0.92, -0.42), Vector3(-4, -66, 0), 0.62]]},
	"nm_witness": {"p": [["pl_hourglass", "", Vector3(-0.28, 0, 0), Vector3(0, 16, 0), 1.0], ["fx_skull", "", Vector3(0.62, 0, -0.25), Vector3(0, -10, 0), 0.72]]},
	"nm_abyss": {"p": [["pl_eye", "", Vector3(0, 0, 0), Vector3(0, 8, 0), 1.0]]},
	"nm_fortune": {"p": [["fx_skull", "ink", Vector3(0.35, 0, 0.35), Vector3(0, 14, 0), 0.95], ["mystic_flower", "", Vector3(-0.42, 0, -0.35), Vector3(0, 20, 8), 1.15], ["pl_cloud", "", Vector3(0.95, 1.0, 0.8), Vector3(0, 0, 0), 0.62]]},
	"sd_cake": {"p": [["pl_cake", "", Vector3(0, 0, 0), Vector3(0, 8, 0), 1.0], ["pl_cake", "", Vector3(-1.02, 0, 0.45), Vector3(0, 60, 0), 0.62], ["pl_cake", "", Vector3(1.05, 0, 0.50), Vector3(0, -40, 0), 0.55]]},
	"sd_kiss": {"p": [["pl_letter", "", Vector3(-0.10, 0.12, 0.1), Vector3(-8, 14, 6), 1.25], ["pl_rose", "", Vector3(0.55, 0.02, -0.38), Vector3(0, 0, 34), 0.86]]},
	"sd_flowers": {"p": [["mystic_flower", "", Vector3(0, 0, 0), Vector3(0, 14, 0), 1.15], ["mystic_flower", "", Vector3(-0.72, 0, 0.35), Vector3(0, 130, 5), 0.92], ["mystic_flower", "", Vector3(0.74, 0, 0.25), Vector3(0, 240, -6), 0.98]]},
	"sd_haven": {"p": [["pl_bed", "", Vector3(0, 0, 0), Vector3(0, 38, 0), 1.0], ["pl_moon", "", Vector3(-1.05, 0.95, 0.6), Vector3(0, 10, 0), 0.62], ["pl_cloud", "", Vector3(0.98, 0.98, 0.75), Vector3(0, 0, 0), 0.60]]},
	"sd_feast": {"p": [["pl_feast", "", Vector3(0, 0, 0), Vector3(0, 12, 0), 1.0]], "top": 0.30},
	"sd_tech": {"p": [["morph_device", "", Vector3(0, 0, 0), Vector3(0, 16, 0), 1.0], ["fx_burst", "", Vector3(0, 0.70, 0.35), Vector3.ZERO, 0.62]], "top": 0.12},
	"sd_sorrow": {"p": [["pl_mask", "", Vector3(-0.50, 0.10, 0), Vector3(0, 26, 10), 1.0], ["pl_mask_sad", "", Vector3(0.50, 0.02, 0.30), Vector3(0, -18, -12), 1.0]]},
	"interlude": {"p": [["pl_gramophone", "", Vector3(0, 0, 0), Vector3(0, 6, 0), 1.0], ["pl_page", "", Vector3(-1.0, 0.72, 0.1), Vector3(16, 26, 28), 0.55], ["pl_page", "", Vector3(-1.32, 0.30, -0.1), Vector3(12, 40, -16), 0.42]]},
	# 隕落戰士
	"onslaught": {"p": [["pl_banner_war", "", Vector3(0.10, 0, 0.55), Vector3(0, 6, 5), 0.98], ["soul_footman", "", Vector3(-0.62, 0, -0.05), Vector3(0, 40, 0), 0.92], ["soul_shieldman", "", Vector3(0.68, 0, 0.0), Vector3(0, 14, 0), 0.92], ["soul_shard", "", Vector3(-1.35, 0, 0.5), Vector3(0, 40, 0), 0.8]], "top": 0.22},
	"armor_plating": {"p": [["pl_cuirass", "", Vector3(0, 0, 0), Vector3(0, 16, 0), 1.0]], "top": 0.22},
	"soul_harvest": {"p": [["pl_scythe", "", Vector3(0.62, 0, 0.0), Vector3(0, 0, -9), 0.95], ["fx_skull", "ink", Vector3(-0.42, 0, -0.10), Vector3(0, 14, 0), 0.62], ["fx_skull", "ink", Vector3(0.10, 0, -0.45), Vector3(0, -8, 0), 0.50], ["fx_skull", "ink", Vector3(-0.95, 0, 0.15), Vector3(0, 30, 0), 0.52]]},
	"shadow_raid": {"p": [["pl_dagger", "", Vector3(0, 0, 0), Vector3(0, 10, 0), 1.0], ["pl_flaw", "", Vector3(-0.95, 0.95, 0.5), Vector3(0, 0, 24), 0.62]], "top": 0.10},
	"dusk": {"p": [["pl_dusk", "", Vector3(0, 0, 0), Vector3(0, 0, 0), 1.0]]},
	"united_will": {"p": [["pl_oath", "", Vector3(0, 0, 0), Vector3(0, 12, 0), 1.0]], "top": 0.10},
	"watch_ballista": {"p": [["watch_ballista", "", Vector3(0, 0, 0), Vector3(0, 64, 0), 1.0]], "top": 0.30},
	"rally_horn": {"p": [["rally_horn", "", Vector3(0, 0, 0), Vector3(0, 14, 0), 1.0], ["soul_footman", "", Vector3(-1.05, -0.1, 1.3), Vector3(0, 10, 0), 0.8, 0.55], ["soul_shieldman", "", Vector3(1.15, -0.1, 1.5), Vector3(0, -8, 0), 0.8, 0.55]], "top": 0.12},
	"soul_footman": {"p": [["soul_footman", "", Vector3.ZERO, Vector3(0, 30, 0), 1.0]], "top": 0.40},
	"soul_archer": {"p": [["soul_archer", "", Vector3.ZERO, Vector3(0, 34, 0), 1.0]], "top": 0.36},
	"soul_shieldman": {"p": [["soul_shieldman", "", Vector3.ZERO, Vector3(0, 26, 0), 1.0]], "top": 0.30},
	"soul_warhorse": {"p": [["soul_warhorse", "", Vector3.ZERO, Vector3(0, 46, 0), 1.0]], "top": 0.26},
	"centurion": {"p": [["centurion", "", Vector3.ZERO, Vector3(0, 32, 0), 1.0]], "top": 0.42},
	"dread_knight": {"p": [["dread_knight", "", Vector3.ZERO, Vector3(0, 40, 0), 1.0]], "top": 0.30},
	"devourer": {"p": [["devourer", "", Vector3.ZERO, Vector3(0, 26, 0), 1.0]], "top": 0.18},
	"star_ruin": {"p": [["star_ruin", "", Vector3.ZERO, Vector3(0, 28, 0), 1.0]], "top": 0.40},
	"soul_songstress": {"p": [["soul_songstress", "", Vector3.ZERO, Vector3(0, 24, 0), 1.0]], "top": 0.46},
	"lost_crystal": {"p": [["lost_crystal", "", Vector3(0, 0, 0), Vector3(0, -14, 0), 1.0]]},
	"silver_spear": {"p": [["silver_spear", "", Vector3(0, 0, 0), Vector3(0, 12, 0), 1.0]], "top": 0.34},
	"bio_spread": {"p": [["crow", "", Vector3(-0.35, 0.55, 0.2), Vector3(0, 40, 0), 1.0], ["plague_rat", "", Vector3(0.55, 0, -0.3), Vector3(0, 48, 0), 0.75], ["t_plague_a", "", Vector3(-0.75, 0, 0.2), Vector3.ZERO, 0.7], ["fx_shard", "", Vector3(0.75, 1.05, 0), Vector3(0, 0, -30), 0.2]]},
}

var vp: SubViewport
var world: Node3D
var cam: Camera3D
var bg_mat: ShaderMaterial
var floor_mat: ShaderMaterial
var set_root: Node3D


func setup(size: Vector2i) -> void:
	vp = SubViewport.new()
	vp.size = size
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(vp)
	world = Node3D.new()
	vp.add_child(world)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.898, 0.843, 0.714)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.96, 0.88)
	sun.light_energy = 0.86
	sun.shadow_enabled = true
	sun.shadow_blur = 0.6
	sun.directional_shadow_max_distance = 40.0
	sun.rotation_degrees = Vector3(-44, 142, 0)
	world.add_child(sun)
	cam = Camera3D.new()
	cam.fov = 26.0
	world.add_child(cam)
	cam.current = true
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	var dist := 60.0
	var h := 2.0 * dist * tan(deg_to_rad(13.0))
	qm.size = Vector2(h * ASPECT, h) * 1.01
	q.mesh = qm
	q.position = Vector3(0, 0, -dist)
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bg_mat = ShaderMaterial.new()
	bg_mat.shader = BG
	bg_mat.render_priority = -10
	q.material_override = bg_mat
	cam.add_child(q)
	var f := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(16, 16)
	f.mesh = pm
	f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	floor_mat = ShaderMaterial.new()
	floor_mat.shader = FLOOR
	f.material_override = floor_mat
	world.add_child(f)


static func palette_of(id: String) -> String:
	if CardDB.is_hero(id):
		var f = CardDB.card(id).get("faction")
		return Ink.palette_of(str(f) if f != null else "")
	var c: Dictionary = CardDB.card(id)
	return Ink.palette_of(str(c.get("faction", "")), str(c.get("element", "")))


func _add(entry: Array, palette: String) -> AABB:
	var mid: String = entry[0]
	var d := ModelLib.make(mid, entry[1] if entry[1] != "" else palette, 2.4)
	var n: Node3D = d["root"]
	set_root.add_child(n)
	n.position = entry[2]
	n.rotation_degrees = entry[3]
	n.scale = Vector3.ONE * float(entry[4])
	var form: float = entry[5] if entry.size() > 5 else 1.0
	ModelLib.set_param(d["mats"], "form", form)
	ModelLib.set_param(d["mats"], "form_color", Ink.PALETTES[palette][2])
	if d["skeleton"] != null:
		var an := CreatureAnim.new()
		set_root.add_child(an)
		an.setup(d)
		an.t = float(absi(hash(mid)) % 100) * 0.1
		an.energy = 0.6
		an._process(0.0)
		an.set_process(false)
	return n.transform * (d["mesh"] as MeshInstance3D).mesh.get_aabb() if d["mesh"] != null else AABB()


## 把 id 的場景擺好並對準鏡頭
func compose(id: String) -> void:
	if set_root != null:
		set_root.free()
	set_root = Node3D.new()
	world.add_child(set_root)
	var pal := palette_of(id)
	var c: Dictionary = CardDB.card(id)
	var hero: bool = CardDB.is_hero(id)
	Ink.tones(bg_mat, pal)
	var kind := str(c.get("element", c.get("faction", "")))
	bg_mat.set_shader_parameter("kind", int(KINDS.get(kind, 10)))
	bg_mat.set_shader_parameter("seed", float(absi(hash(id)) % 997) / 997.0)
	bg_mat.set_shader_parameter("wash", 0.8 if hero else 1.0)
	floor_mat.set_shader_parameter("color", Color("c4b28c").lerp(Ink.PALETTES[pal][1], 0.14))
	var box := AABB()
	var spec: Dictionary = {}
	if not hero and SCENES.has(id):
		spec = SCENES[id]
	elif ModelLib.has(id):
		spec = {"p": [[id, "", Vector3.ZERO, Vector3(0, 24 if hero else 32, 0), 1.0]]}
	else:
		spec = {"p": [["old_tome", "", Vector3(0, -0.5, 0), Vector3(-16, 14, 0), 1.4]]}
	for i in (spec["p"] as Array).size():
		var b := _add(spec["p"][i], pal)
		box = b if i == 0 else box.merge(b)
	if spec.has("dome"):
		_dome(float(spec["dome"]), float(spec.get("c", 0.55)), pal)
		var r: float = spec["dome"]
		box = box.merge(AABB(Vector3(-r, 0, -r), Vector3(r * 2, float(spec.get("c", 0.55)) + r, r * 2)))
	if spec.has("top"):                    # 只取上面這一段，讓主體大一點
		var y0 := box.position.y + box.size.y * float(spec["top"])
		box = AABB(Vector3(box.position.x, y0, box.position.z), Vector3(box.size.x, box.end.y - y0, box.size.z))
	floor_mat.set_shader_parameter("radius", clampf(maxf(box.size.x, box.size.z) * 0.95 + 0.6, 1.2, 5.0))
	if hero:
		_frame_hero(id)
	else:
		_frame_box(box)


func _dome(r: float, y: float, pal: String) -> void:
	var mi := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 48
	s.rings = 24
	mi.mesh = s
	mi.position.y = y
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ShaderMaterial.new()
	m.shader = WARD
	Ink.tones(m, pal)
	m.set_shader_parameter("grow", 1.0)
	mi.material_override = m
	set_root.add_child(mi)


func _frame_hero(id: String) -> void:
	var h: float = 1.85
	for n in set_root.get_children():
		if n is Skeleton3D or n is Node3D:
			h = maxf(1.0, _head_height(n))
			break
	var target := Vector3(0, h * 0.815, 0)
	var view_h := h * 0.56
	var d := view_h * 0.5 / tan(deg_to_rad(cam.fov * 0.5))
	cam.position = target + Vector3(0, 0.05 * d, -d)
	cam.look_at(target, Vector3.UP)


func _head_height(n: Node) -> float:
	var stack: Array = [n]
	while not stack.is_empty():
		var x: Node = stack.pop_back()
		if x is Skeleton3D:
			var sk := x as Skeleton3D
			var i := sk.find_bone("head")
			if i >= 0:
				return sk.get_bone_global_pose(i).origin.y + 0.24
		for c in x.get_children():
			stack.append(c)
	return 1.8


## 逐步拉遠直到外框的八個角都在畫面內
func _frame_box(box: AABB) -> void:
	var dir := Vector3(0, 0.22, -1.0).normalized()
	var d := 1.0
	var target := box.get_center()
	for pass_i in 3:
		d = 0.8
		while d < 40.0:
			cam.position = target + dir * d
			cam.look_at(target, Vector3.UP)
			var lo := Vector2(9, 9)
			var hi := Vector2(-9, -9)
			var t := tan(deg_to_rad(cam.fov * 0.5))
			for i in 8:
				var q := cam.global_transform.affine_inverse() * box.get_endpoint(i)
				var s := Vector2(q.x / (-q.z * t * ASPECT), q.y / (-q.z * t)) if q.z < -0.05 else Vector2(9, 9)
				lo = lo.min(s)
				hi = hi.max(s)
			if lo.x > -0.93 and hi.x < 0.93 and lo.y > -0.90 and hi.y < 0.93:
				var mid := (lo + hi) * 0.5            # 置中
				target += cam.global_basis.x * mid.x * d * t * ASPECT + cam.global_basis.y * mid.y * d * t
				break
			d *= 1.03
	cam.position = target + dir * d
	cam.look_at(target, Vector3.UP)


## 拍一張；呼叫端要 await
func shoot(id: String) -> Image:
	compose(id)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	for i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	return img
