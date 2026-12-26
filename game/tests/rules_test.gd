extends SceneTree
## 規則單元測試：詐術術師與夢境行者。每項測試擺好場面、用腳本回答詢問，再檢查結果。
## 用法：godot --headless --path game -s tests/rules_test.gd

const CardDBScript := preload("res://scripts/core/card_db.gd")
const EngineScript := preload("res://scripts/core/engine.gd")
const DeckRules := preload("res://scripts/core/deck_rules.gd")


## 依 intent 或 kind 給固定答案；沒寫的就用引擎的預設
class Script_ extends RefCounted:
	var answers := {}
	var asked: Array = []

	func decide(_E, req: Dictionary):
		var key := str(req.get("intent", req["kind"]))
		asked.append(key)
		var a = answers.get(key, answers.get(str(req["kind"])))
		if typeof(a) == TYPE_ARRAY and not a.is_empty() and typeof(a[0]) == TYPE_DICTIONARY and a[0].has("next"):
			return a.pop_front()["next"]
		if a is Callable:
			return a.call(req)
		return a


var db
var fails := 0
var passed := 0
var E
var ctl: Array = []


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		fails += 1
		print("FAIL: ", what)


## heroes：每位玩家的英雄；手牌、場面都清空，輪到第 0 席
func fresh(heroes: Array) -> void:
	E = EngineScript.new()
	var cfg := {"seed": 7, "players": []}
	for h in heroes:
		cfg["players"].append({"name": str(h), "hero": h, "deck": DeckRules.expand(DeckRules.starter(db, str(db.heroes[h]["faction"])))})
	E.setup(db, cfg)
	ctl = []
	for i in heroes.size():
		var c := Script_.new()
		ctl.append(c)
		E.set_controller(i, c)
	E.current = 0
	E.turn_number = 5
	E.round_number = 2


func give(seat: int, id: String, zone := "hand"):
	var p = E.players[seat]
	var c = E.new_card(id, seat)
	c.zone = zone
	match zone:
		"hand":
			p.hand.append(c)
		"deck":
			p.deck.append(c)
		"discard":
			p.discard.append(c)
		"stolen":
			c.origin = 1 - seat if seat < 2 else 0
			p.stolen.append(c)
		"board":
			p.board.append(c)
			c.summoned_turn = 0
		"device":
			p.devices.append(c)
	return c


func play(seat: int, c) -> void:
	await E.perform(E.players[seat], {"type": "play", "uid": c.uid})
	await E.check_deaths()


func _init() -> void:
	db = CardDBScript.new()
	await steal_tests()
	await bluff_tests()
	await trick_tests()
	await dream_tests()
	print("RULES passed=%d failed=%d" % [passed, fails])
	quit(0 if fails == 0 else 1)


func steal_tests() -> void:
	fresh(["sata", "patty"])
	var a = E.players[0]
	var b = E.players[1]
	give(1, "fireball", "deck")
	var n: int = a.deck.size()
	var guide = give(0, "trade_guide", "device")
	var pet = give(0, "pirate_pet", "board")
	pet.hp = 1
	var tower = give(0, "blackrock_tower", "board")
	tower.attacks_made = 1
	tower.summoned_turn = E.turn_number
	ctl[0].answers = {"steal_deck": 1}
	await play(0, give(0, "pickpocket"))
	ok(a.stolen.size() == 1 and a.stolen[0].id == "fireball", "扒術偷到牌堆頂的火球術")
	ok(a.stolen[0].owner == 0 and a.stolen[0].origin == 1, "偷來的牌記得原主人")
	ok(a.deck.size() == n - 1 and a.hand.size() == 1, "薩塔偷竊後抽一張")
	ok(guide.layers == 1, "行業指南累計一層")
	ok(pet.hp == 6, "海盜惡寵回滿血")
	ok(E.can_attack(tower), "哨塔刷新快攻，可以再攻擊")
	# 使用偷來的法術 → 歸還
	guide.layers = 15
	ctl[0].answers = {"damage": b.hero.uid}
	var fb = a.stolen[0]
	await play(0, fb)
	ok(b.hero.hp == 20 - 4 - 5, "行業指南 15 層：法術傷害 +5（剩 %d）" % b.hero.hp)
	ok(fb.zone == "discard" and fb.owner == 1 and fb in b.discard, "用過的偷來的牌歸還到原主人棄牌區")
	# 模仿
	ctl[0].answers = {"steal_discard": 1}
	await play(0, give(0, "mimicry"))
	ok(fb.zone == "stolen" and fb in a.stolen, "模仿偷走棄牌堆頂的法術")
	# 惡魔的禮物
	ctl[0].answers = {"damage": b.hero.uid}
	await E.perform(a, {"type": "device", "uid": give(0, "demon_gift", "device").uid})
	ok(a.gift == 1, "惡魔的禮物充好")
	guide.layers = 0
	b.hero.hp = 20
	await play(0, fb)
	ok(fb.zone == "stolen" and fb.owner == 0 and b.hero.hp == 16, "不會被歸還，回到盜竊區")
	# 偷來的召喚物死亡 → 原主人棄牌區；吹飛 → 原主人手牌
	var sp = give(0, "earth_spirit", "stolen")
	await play(0, sp)
	ok(sp.zone == "board" and sp in a.board, "偷來的召喚物上場")
	sp.hp = 0
	await E.check_deaths()
	ok(sp in b.discard, "偷來的召喚物死亡後歸還")
	var wind = give(0, "wind_spirit", "stolen")
	await play(0, wind)
	wind.hp = 0
	await E.check_deaths()
	ok(wind in b.hand, "偷來的風精靈回到原主人手中")
	# 竊手＋折射鏡指定
	fresh(["sata", "patty"])
	a = E.players[0]
	b = E.players[1]
	give(1, "fireball")
	var want = give(1, "storm")
	give(1, "absorb")
	ctl[0].answers = {"peek_hand": 1, "steal_hand": 1, "steal_pick": [want.uid]}
	await E.perform(a, {"type": "device", "uid": give(0, "refractor", "device").uid})
	await play(0, give(0, "stealing_hand"))
	ok(want in a.stolen, "折射鏡之後可以指定偷哪張")
	# 移花接木
	ctl[0].answers["steal_pick"] = null
	var hb: int = b.hand.size()
	await play(0, give(0, "switcheroo"))
	ok(a.stolen.size() == 3 and b.hand.size() == hb - 2 + 2, "移花接木：偷兩張、對方抽兩張")
	# 別人看不到盜竊區
	var snap: Dictionary = E.snapshot(1)
	ok(not snap["players"][0].has("stolen") and snap["players"][0]["stolen_count"] == 3, "盜竊區只公開張數")
	var evs: Array = E.filter_batch([{"t": "steal", "seat": 0, "from": 1, "src": "deck", "card": {"id": "x"}, "see": [0]}], 1)
	ok(not evs[0].has("card"), "從牌堆偷的牌，被偷的人也不知道是什麼")


func bluff_tests() -> void:
	# 騙成功
	fresh(["sadin", "patty"])
	var a = E.players[0]
	var b = E.players[1]
	var c = give(0, "absorb", "stolen")
	give(0, "imp", "board")
	ctl[0].answers = {"bluff_mode": 1, "claim": "fireball", "damage": b.hero.uid}
	ctl[1].answers = {"call_bluff": false}
	await play(0, c)
	ok(b.hero.hp == 16, "吹牛成功：照宣稱的火球術造成 4 點傷害（剩 %d）" % b.hero.hp)
	ok(c in b.discard, "吹牛用掉的牌歸還")
	ok(a.discard.is_empty() and a.stolen.is_empty(), "假的火球術不會留在任何牌區")
	# 被抓到
	c = give(0, "absorb", "stolen")
	ctl[1].answers = {"call_bluff": true}
	await play(0, c)
	ok(b.hero.hp == 16 and c in b.discard, "被抓到：沒有效果並歸還")
	# 抓錯
	c = give(0, "fireball", "stolen")
	give(1, "water_ball")
	await play(0, c)
	ok(b.hero.hp == 12 and a.stolen.size() == 1 and a.stolen[0].id == "water_ball", "抓錯：真的火球術生效，並被偷一張牌")
	# 鴿子
	fresh(["sata", "patty"])
	a = E.players[0]
	b = E.players[1]
	var pg = give(0, "pigeon")
	ctl[0].answers = {"pigeon_mode": 1, "bluff_mode": 1, "claim": "water_spirit"}
	ctl[1].answers = {"call_bluff": false}
	await play(0, pg)
	ok(pg.zone == "stolen", "鴿子放進盜竊區")
	await play(0, pg)
	ok(a.board.size() == 2 and pg.zone == "board" and E.can_attack(pg), "鴿子騙成功：宣稱的水精靈上場，鴿子也上場並有快攻")
	ok(a.board[0].id == "water_spirit" and a.board[0].token, "宣稱的召喚物是衍生物")
	var fake = a.board[0]
	fake.hp = 0
	await E.check_deaths()
	ok(fake.zone == "gone", "宣稱出來的召喚物死亡後消失")


func trick_tests() -> void:
	fresh(["sata", "patty"])
	var a = E.players[0]
	var b = E.players[1]
	# 偷聽
	give(1, "fireball", "deck")
	give(1, "absorb", "deck")
	var top = give(1, "storm", "deck")
	ctl[0].answers = {"eavesdrop": func(r): return 1 if r["kind"] == "player" else [r["cards"][0]["uid"]]}
	await play(0, give(0, "eavesdrop"))
	ok(top in b.discard, "偷聽棄置牌堆頂")
	# 搶劫
	ctl[0].answers = {"damage": b.hero.uid}
	await play(0, give(0, "robbery"))
	await play(0, give(0, "fireball", "stolen"))
	ok(a.robbery == 0 and a.stolen.size() == 1 and a.stolen[0].id == "absorb", "搶劫：法術傷害後偷走牌堆頂")
	# Pass
	var x = give(0, "imp", "discard")
	a.deck = []
	await play(0, give(0, "pass_swap"))
	ok(x in a.deck and a.discard.size() == 1, "Pass：牌堆與棄牌堆交換")
	# 秘密行動
	ok(not E.can_play_card(a, give(0, "covert_action")), "做過事之後不能用秘密行動")
	a.acted = false
	a.board = []
	var u = give(0, "imp", "board")
	await play(0, a.hand.back())
	ok(a.covert and a.end_turn_flag, "秘密行動：結束回合")
	E.damage(b.hero, u, 5, "spell")
	E.damage(b.hero, a.hero, 5, "attack")
	ok(u.hp == 2 and a.hero.hp == 20, "秘密行動：單位不受傷害")
	# 空手套白狼
	fresh(["sadin", "patty"])
	a = E.players[0]
	b = E.players[1]
	var eh = give(0, "empty_handed")
	for i in 4:
		give(0, "pickpocket")
	ok(not E.can_play_card(a, eh), "空手套白狼：五張手牌不夠")
	give(0, "mimicry")
	ctl[0].answers = {"steal_source": 0}
	await play(0, eh)
	ok(a.hand.is_empty() and a.stolen.size() == 4, "空手套白狼：棄光手牌、偷四張")
	# 抄襲
	fresh(["patty", "sata"])
	a = E.players[0]
	b = E.players[1]
	ctl[0].answers = {"damage": b.hero.uid}
	ctl[1].answers = {"plagiarize": true, "damage": a.hero.uid}
	var pl = give(1, "plagiarism")
	await play(0, give(0, "fireball"))
	ok(b.hero.hp == 16 and a.hero.hp == 16 and pl in b.discard, "抄襲：對手的火球術被照樣打回去（%d / %d）" % [a.hero.hp, b.hero.hp])
	# 抄襲凋零不會把抄襲獻祭
	pl = give(1, "plagiarism")
	await play(0, give(0, "wither"))
	ok(a.hero.hp == 13 and pl in b.discard, "抄襲凋零：造成 3 點傷害（%d）" % a.hero.hp)


func dream_tests() -> void:
	fresh(["laike", "patty"])
	var a = E.players[0]
	var b = E.players[1]
	E.refill_hand(a)
	ok(a.hand.size() == 5, "補到五張")
	ok(E.draw(a, 2).is_empty() and a.hand.size() == 5, "不會因任何原因抽牌")
	ok(E.hand_steal_seats(1).is_empty(), "手牌不能被偷")
	var old: Array = a.hand.duplicate()
	await E.perform(a, {"type": "hero_power"})
	ok(a.hand.size() == 5 and a.power_used and not E.hero_power_ready(a), "萊克：換掉所有手牌，一回合一次")
	ok(old.all(func(c): return not (c in a.hand)) or a.deck.size() < 5, "換來的是新的牌")
	a.hand = []
	# 交替
	var cake = give(0, "sd_cake")
	await play(0, cake)
	ok(a.hero.shield == 8, "滿桌蛋糕：8 點護盾")
	ok(not E.can_play_card(a, give(0, "sd_haven")) and E.can_play_card(a, give(0, "nm_scorned")), "美夢之後只能用惡夢")
	await play(0, give(0, "interlude"))
	ok(E.can_play_card(a, a.hand[0]) and not E.can_play_card(a, a.hand[1]), "不明插曲可以當成惡夢")
	a.hero.hp = 10
	await E.end_phase(a)
	ok(a.hero.hp == 14 and a.hero.shield == 6, "回合結束：蛋糕化為 4 點血、用 2 張牌得 6 點護盾（%d / %d）" % [a.hero.hp, a.hero.shield])
	E.damage(b.hero, a.hero, 2, "attack")
	E.begin_turn_reset(a)
	ok(a.hero.shield == 0, "下回合解除護盾")
	# 代價與被唾棄者
	a.hand = []
	a.hero.hp = 20
	await play(0, give(0, "nm_scorned"))
	ok(a.hero.hp == 15 and a.board.size() == 1 and E.has_taunt(a.board[0]) and a.board[0].hp == 10, "世人唾棄：付 5 點血、召喚 10/2 嘲諷")
	a.hero.hp = 5
	a.dream_last = ""
	ok(not E.can_play_card(a, give(0, "nm_scorned")), "代價會要命時不能用")
	# 樂極生悲＋雙倍
	a.hero.hp = 20
	a.hand = []
	await play(0, give(0, "sd_sorrow"))
	await play(0, give(0, "nm_scorned"))
	ok(a.board.size() == 3 and a.hero.hp == 15, "樂極生悲：惡夢觸發兩次，代價只付一次")
	# 花海
	a.board = []
	a.dream_last = ""
	await play(0, give(0, "sd_flowers"))
	ok(a.board.size() == 3, "坐臥花海：三朵花")
	a.hero.hp = 10
	ctl[0].answers = {"heal": a.hero.uid}
	E.damage(b.hero, a.board[0], 1, "attack")
	await E.check_deaths()
	ok(a.hero.hp == 13 and a.board.size() == 2, "神秘之花死亡恢復 3 點血")
	# 窮追不捨
	a.dream_last = ""
	a.hero.hp = 20
	var r1 = give(1, "rabbit", "board")
	r1.hp = 1
	var r2 = give(1, "rabbit", "board")
	ctl[0].answers = {"damage": [{"next": r1.uid}, {"next": r2.uid}, {"next": b.hero.uid}]}
	await play(0, give(0, "nm_pursuit"))
	ok(b.board.is_empty() and b.hero.hp == 17, "窮追不捨：1、2、3 點連續追擊（剩 %d）" % b.hero.hp)
	# 鎖鏈
	a.dream_last = ""
	var g = give(1, "wind_spirit", "board")
	ctl[0].answers = {"shackle": g.uid}
	await play(0, give(0, "nm_shackle"))
	E.damage(a.hero, g, 9, "spell")
	await E.check_deaths()
	E.current = 1
	ok(g.hp == 1 and g.zone == "board" and not E.can_attack(g), "無法掙扎：不會死、不能攻擊")
	E.current = 0
	E.begin_turn_reset(a)
	ok(E.has_temp(g, "chained"), "鎖鏈持續兩回合")
	E.begin_turn_reset(a)
	ok(not E.has_temp(g, "chained"), "兩回合後解開")
	# 不可見之牆
	a.hero.hp = 20
	a.hand = []
	await play(0, give(0, "nm_wall"))
	E.damage(b.hero, a.hero, 9, "attack")
	ok(a.hero.hp == 13, "不可見之牆：不受傷害，只付 7 點代價")
	# 見證死亡
	E.begin_turn_reset(a)
	a.hero.hp = 20
	await play(0, give(0, "nm_witness"))
	ok(a.witness_hp == 12, "見證死亡記住 12 點血")
	E.damage(b.hero, a.hero, 50, "attack")
	await E.check_deaths()
	ok(a.alive and a.down and not E.game_over and not (a.hero in E.all_units()), "死了但還沒淘汰")
	ctl[0].answers = {"action": {"type": "end_turn"}}
	await E.take_turn(0)
	ok(not a.down and a.hero.hp == 12, "輪到自己時回到 12 點血")
	# 凝視深淵
	a.hand = []
	a.hero.hp = 20
	E.begin_turn_reset(a)
	ctl[0].answers = {"abyss": 1}
	b.hero.hp = 20
	await play(0, give(0, "nm_abyss"))
	E.damage(a.hero, b.hero, 5, "spell")
	ok(b.hero.hp == 20 and not E.can_play_card(b, give(1, "fireball")), "凝視深淵：無敵但不能施法")
	E.tick_temps(1, "end")
	ok(not E.has_temp(b.hero, "invincible") and E.can_play_card(b, b.hand.back()), "他下個回合結束後解除")
	# 科技爆炸
	a.dream_last = ""
	ctl[0].answers = {"morph_mod": func(r): return r["mods"].find(["power", "again", "guard"].filter(func(k): return k in r["mods"])[0]), "damage": b.hero.uid}
	await play(0, give(0, "sd_tech"))
	var md = a.devices.back()
	ok(md.id == "morph_device" and md.mods == ["power", "again", "guard"], "千變裝置：五選三")
	await E.perform(a, {"type": "device", "uid": md.uid})
	await E.perform(a, {"type": "device", "uid": md.uid})
	ok(b.hero.hp == 12 and not E.fx.can_use_device(a, md), "千變裝置：4 點傷害、一回合兩次（剩 %d）" % b.hero.hp)
	a.hero.hp = 20
	E.damage(b.hero, a.hero, 3, "attack")
	ok(a.hero.hp == 18, "減傷 1")
	ok(E.dream_cost(a, "nm_wall") == 6, "減傷包含代價")
	# 夢魘
	fresh(["nightmare", "patty", "mule"])
	a = E.players[0]
	ctl[0].answers = {"bear_ask": 2}
	ctl[2].answers = {"bear_cost": true}
	await play(0, give(0, "nm_wall"))
	ok(a.hero.hp == 20 and E.players[2].hero.hp == 13, "夢魘：對方同意就由他承受代價")
	a.dream_last = ""
	ctl[2].answers = {"bear_cost": false}
	await play(0, give(0, "nm_wall"))
	ok(a.hero.hp == 13 and E.players[2].hero.hp == 13, "對方拒絕就自己承受")
	# 情人之吻、宴席
	a.dream_last = ""
	a.hero.hp = 10
	ctl[0].answers = {"heal_other": 1, "draw_other": 2}
	E.players[1].hero.hp = 9
	await play(0, give(0, "sd_kiss"))
	a.dream_last = ""
	var h1: int = E.players[1].hand.size()
	var h2: int = E.players[2].hand.size()
	await play(0, give(0, "sd_feast"))
	ok(E.players[1].hand.size() == h1 + 2 and E.players[2].hand.size() == h2 + 4 and a.hand.is_empty(), "盛大宴席：別人抽兩張，再指定一人抽兩張")
	await E.end_phase(a)
	ok(a.hero.hp == 15 and E.players[1].hero.hp == 14, "情人之吻：回合結束兩人各恢復 5")
