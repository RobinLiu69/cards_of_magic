extends SceneTree
## 規則單元測試：詐術術師、夢境行者、隕落戰士與 2v2。每項測試擺好場面、用腳本回答詢問，再檢查結果。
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
		E.players[i].hero.hp = 20           # 傷害都從 20 點算起；真正的開局血量在 opening_tests 檢查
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
	await fallen_tests()
	await team_tests()
	await device_tests()
	await twin_tests()
	await drain_tests()
	await quest_tests()
	await opening_tests()
	await combo_tests()
	await balance_tests()
	await safety_tests()
	await recap_tests()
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
	ok(pet.hp == pet.max_hp and pet.hp == 8, "海盜惡寵回滿血")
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
	ok(u.hp == u.max_hp and a.hero.hp == 20, "秘密行動：單位不受傷害")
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
	# 沒有一張接得下去：下回合重新開始交替，不會永遠卡死
	ctl[0].answers = {"action": {"type": "end_turn"}}
	for t in [["nm_wall", "nm_wall", 20, true], ["sd_cake", "nm_wall", 20, false], ["nm_wall", "nm_wall", 3, false]]:
		a.hand = []
		for i in 4:
			give(0, t[1])
		give(0, t[0])
		a.dream_last = "nightmare"
		a.hero.hp = t[2]
		await E.take_turn(0)
		ok((a.dream_last == "") == t[3] and a.hand.any(func(c): return E.can_play_card(a, c)) == (t[2] == 20), "交替卡住時的處理：%s" % [t])
	E.begin_turn_reset(a)
	# 代價與被唾棄者
	a.dream_last = ""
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
	a.dream_last = ""
	a.hero.hp = 20
	a.hand = []
	await play(0, give(0, "nm_wall"))
	E.damage(b.hero, a.hero, 9, "attack")
	ok(a.hero.hp == 13, "不可見之牆：不受傷害，只付 7 點代價")
	# 見證死亡
	E.begin_turn_reset(a)
	a.dream_last = ""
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
	a.dream_last = ""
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
	ok(b.hero.hp == 14 and not E.fx.can_use_device(a, md), "千變裝置：強擊 3 點傷害、一回合兩次（剩 %d）" % b.hero.hp)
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
	ok(a.hero.hp == 16 and E.players[2].hero.hp == 8, "對方拒絕：他損失 5 點血量，夢魘的代價減半（7 → 4）")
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


func fallen_tests() -> void:
	# 靈能與血量互換
	fresh(["fallen_warrior", "patty"])
	var a = E.players[0]
	var b = E.players[1]
	ok(a.hero.max_hp == 100, "隕落戰士血量上限 100")
	ok(E.soul_from_hp(a) == 5, "最多轉換現有血量的 1/4")
	ctl[0].answers = {"soul_up": 99}
	await E.perform(a, {"type": "hero_power"})
	ok(a.soul == 5 and a.hero.hp == 15, "5 點血量換 5 點靈能（%d／%d）" % [a.soul, a.hero.hp])
	ok(E.soul_from_hp(a) == 0 and E.hero_power_ready(a), "血量換靈能每回合一次，但還能換回來")
	ctl[0].answers = {"soul_back": 2}
	await E.perform(a, {"type": "hero_power"})
	ok(a.soul == 3 and a.hero.hp == 17, "靈能換回血量")
	a.soul = 200
	ctl[0].answers = {"soul_back": 200}
	await E.perform(a, {"type": "hero_power"})
	ok(a.hero.hp == 100 and a.soul == 117, "血量不超過 100")
	a.hero.hp = 10
	a.plague = 1
	ok(E.soul_to_hp(a) == 0, "有瘟疫時不能換回血量")
	a.plague = 0
	# 召喚與代價
	fresh(["fallen_warrior", "patty"])
	a = E.players[0]
	b = E.players[1]
	var foot = give(0, "soul_footman")
	ok(not E.can_play_card(a, foot), "沒有靈能就叫不出步兵")
	ok(E.can_play_card(a, E.probe_card("soul_shard", 0)), "亡魂碎片不用靈能")
	a.soul = 3
	var n: int = a.hand.size()
	await play(0, foot)
	ok(foot.zone == "board" and a.soul == 1 and a.hand.size() == n, "步兵：花 2 點靈能並抽一張")
	foot.summoned_turn = 0
	await E.perform(a, {"type": "attack", "attacker": foot.uid, "target": b.hero.uid})
	ok(b.hero.hp == 17 and a.soul == 2, "對英雄造成傷害返還 1 點靈能")
	var dog = give(1, "arcane_dog", "board")
	foot.attacks_made = 0
	await E.perform(a, {"type": "attack", "attacker": foot.uid, "target": dog.uid})
	ok(dog.hp == 4 and a.soul == 2, "沒有擊殺召喚物就不返還")
	foot.attacks_made = 0
	dog.hp = 3
	await E.perform(a, {"type": "attack", "attacker": foot.uid, "target": dog.uid})
	ok(dog.zone == "discard" and a.soul == 3, "擊殺召喚物返還 1 點靈能")
	# 犧牲召喚
	var horse = give(0, "soul_warhorse", "board")
	var boss = give(0, "centurion")
	ok(E.can_play_card(a, boss) and not E.can_pay_soul(a, boss), "靈能不夠，但可以犧牲兩個一般亡魂")
	var first := func(req): return req["targets"][0]
	ctl[0].answers = {"soul_offer": first}
	await play(0, boss)
	ok(boss.zone == "board" and a.soul == 3 and foot.zone == "discard" and horse.zone == "discard", "犧牲兩個一般亡魂召喚百夫長")
	ok(boss.hp == 11 and boss.atk == 6, "戰馬犧牲讓新召喚物 +2/+2")
	var ruin = give(0, "star_ruin")
	ok(not E.can_play_card(a, ruin), "終極亡魂：少了一般亡魂就不能犧牲召喚")
	var shard = give(0, "soul_shard", "board")
	await play(0, ruin)
	ok(ruin.zone == "board" and boss.zone == "discard" and shard.zone == "discard", "犧牲一高級一一般召喚星魂")
	# 星魂
	dog = give(1, "arcane_dog", "board")
	await E.perform(a, {"type": "attack", "attacker": ruin.uid, "target": dog.uid})
	ok(dog.zone == "discard" and ruin.atk == 9 and ruin.hp == 11 and E.can_attack(ruin), "星魂：快攻、+1/+1、斬殺後可再攻擊")
	b.hero.hp = 20
	await E.perform(a, {"type": "attack", "attacker": ruin.uid, "target": b.hero.uid})
	ok(b.hero.hp == 11 and not E.can_attack(ruin), "沒有斬殺就不重置")
	# 場上滿了仍可犧牲召喚
	fresh(["fallen_warrior", "patty"])
	a = E.players[0]
	b = E.players[1]
	for i in 5:
		give(0, "soul_shard", "board")
	a.soul = 50
	ctl[0].answers = {"soul_offer": first}
	ok(not E.can_play_card(a, E.probe_card("soul_shard", 0)), "場上滿了不能再叫碎片")
	var knight = give(0, "dread_knight")
	await play(0, knight)
	ok(knight.zone == "board" and a.board.size() == 4 and a.soul == 50, "場上滿了，用犧牲騰出位置")
	await E.perform(a, {"type": "attack", "attacker": knight.uid, "target": b.hero.uid})
	ok(b.hero.hp == 14 and knight.shield == 2, "無畏鎧騎：快攻，攻擊後 2 點護盾")
	# 猛攻：碎片也能打
	ok(not E.can_attack(a.board[0]), "碎片攻擊力 0，不能攻擊")
	await play(0, give(0, "onslaught"))
	ok(a.soul == 44 and E.eff_atk(a.board[0]) == 2 and E.can_attack(a.board[0]), "猛攻：手下本回合 +2 攻擊力")
	E.tick_temps(0, "end")
	ok(E.eff_atk(a.board[0]) == 0, "猛攻在回合結束時消失")
	# 百夫長、戰弩
	fresh(["fallen_warrior", "patty"])
	a = E.players[0]
	b = E.players[1]
	boss = give(0, "centurion", "board")
	ok(not (boss.uid in E.legal_actions(a)["ability"]), "百夫長：沒有人可以指揮就不能用")
	var archer = give(0, "soul_archer", "board")
	archer.attacks_made = 1
	ctl[0].answers = {"order": archer.uid, "damage": b.hero.uid}
	await E.perform(a, {"type": "ability", "uid": boss.uid})
	ok(b.hero.hp == 15 and archer.attacks_made == 1 and a.soul == 1, "百夫長：指揮已攻擊過的弓兵再攻擊")
	ok(not (boss.uid in E.legal_actions(a)["ability"]) and E.can_attack(boss), "指揮每回合一次，百夫長自己還能攻擊")
	var bal = give(0, "watch_ballista", "board")
	give(0, "watch_ballista", "board")
	archer.attacks_made = 0
	await E.perform(a, {"type": "attack", "attacker": archer.uid, "target": b.hero.uid})
	ok(b.hero.hp == 15 - 5 - 2 - 2, "兩座戰弩各追擊一次，不會互相連鎖（剩 %d）" % b.hero.hp)
	b.hero.hp = 20
	await E.perform(a, {"type": "attack", "attacker": bal.uid, "target": b.hero.uid})
	ok(b.hero.hp == 16, "戰弩自己攻擊時，另一座會跟著射擊")
	# 破綻
	fresh(["fallen_warrior", "patty"])
	a = E.players[0]
	b = E.players[1]
	a.soul = 11
	for i in 4:
		give(1, "arcane_dog", "board")
	ctl[0].answers = {"damage_area_summons": 1}
	await play(0, give(0, "soul_harvest"))
	ok(b.board[0].hp == 5 and b.board[2].hp == 5 and b.board[3].hp == 7 and a.soul == 5, "亡靈收割：前 3 隻各 2 點傷害")
	ok(E.has_temp(b.board[2], "exposed") and not E.has_temp(b.board[3], "exposed"), "前 3 隻露出破綻")
	var third = b.board[2]
	third.shield = 4
	ctl[0].answers = {"raid": third.uid}
	await play(0, give(0, "shadow_raid"))
	ok(third.zone == "discard" and a.soul == 0, "暗影襲擊打破綻：傷害 ×3（9 點）")
	foot = give(0, "soul_shieldman", "board")
	await E.perform(a, {"type": "attack", "attacker": foot.uid, "target": b.board[0].uid})
	ok(b.board[0].hp == 3 and a.soul == 1, "攻擊破綻：+1 傷害並獲得 1 點靈能")
	E.tick_temps(0, "end")
	ok(not E.has_temp(b.board[0], "exposed"), "破綻在回合結束時消失")
	# 銀槍、水晶、號角
	var spear = give(0, "silver_spear", "device")
	ctl[0].answers = {"damage": b.hero.uid}
	ok(E.fx.can_use_device(a, spear), "銀槍打出的當回合就能用")
	await E.perform(a, {"type": "device", "uid": spear.uid})
	ok(b.hero.hp == 17 and E.has_temp(b.hero, "exposed") and not E.fx.can_use_device(a, spear), "銀槍：3 點傷害、露出破綻、每回合一次")
	give(0, "lost_crystal", "device")
	a.soul = 0
	await E.start_phase(a)
	ok(a.soul == 2, "遺落水晶：每回合 2 點靈能")
	var horn = give(0, "rally_horn", "device")
	horn.uses_left = 3
	a.deck.clear()
	ok(not E.fx.can_use_device(a, horn), "牌堆沒有一般亡魂就不能吹號角")
	give(0, "star_ruin", "deck")
	var ar = give(0, "soul_archer", "deck")
	ctl[0].answers = {"rally": [ar.uid]}
	await E.perform(a, {"type": "device", "uid": horn.uid})
	ok(ar.zone == "board" and a.soul == 0 and horn.uses_left == 2, "集結號角：2 點靈能，從牌堆召喚一般亡魂")
	# 裝甲鍍層
	a.soul = 6
	await play(0, give(0, "armor_plating"))
	a.hero.hp = 20
	E.damage(b.hero, a.hero, 5, "attack")
	ok(a.hero.hp == 17, "裝甲鍍層：5 點變 3 點（無條件進位）")
	E.lose_hp(a.hero, 4)
	ok(a.hero.hp == 13, "損失血量不減半")
	E.begin_turn_reset(a)
	E.damage(b.hero, a.hero, 5, "attack")
	ok(a.hero.hp == 8, "裝甲鍍層到自己的下個回合結束")
	# 黃昏、眾志成城
	a.board.clear()
	give(0, "dusk", "deck")
	give(0, "dusk", "deck")
	n = a.hand.size()
	await play(0, give(0, "dusk"))
	ok(a.hand.size() == n + 2, "黃昏：沒有手下就抽兩張")
	a.soul = 4
	ok(not E.can_play_card(a, E.probe_card("united_will", 0)), "場上沒有亡魂，眾志成城不能用")
	give(0, "soul_shard", "board")
	give(0, "centurion", "board")
	for i in 5:
		give(0, "dusk", "deck")
	n = a.hand.size()
	await play(0, give(0, "united_will"))
	ok(a.hand.size() == n + 3 and a.soul == 0, "眾志成城：一般 1 + 高級 2 = 抽 3 張")
	# 吞噬者
	fresh(["fallen_warrior", "patty"])
	a = E.players[0]
	b = E.players[1]
	a.soul = 12
	var pig = give(1, "soul_archer", "board")
	ctl[0].answers = {"devour": pig.uid}
	var dv = give(0, "devourer")
	await play(0, dv)
	ok(dv.hp == 9 and dv.atk == 5 and E.can_attack(dv), "吞噬者：斬殺後繼承血量、攻擊力與快攻")
	var tank = give(1, "soul_shieldman", "board")
	ctl[0].answers = {"devour": tank.uid}
	dv = give(0, "devourer")
	await play(0, dv)
	ok(tank.hp == 4 and dv.atk == 0, "沒有斬殺就不繼承")
	# 歌姬
	fresh(["fallen_warrior", "patty", "mule"])
	a = E.players[0]
	b = E.players[1]
	a.soul = 8
	ctl[0].answers = {"charm": b.hero.uid}
	var song = give(0, "soul_songstress")
	await play(0, song)
	ok(song.charm_uid == b.hero.uid and E.charmed(b.hero), "歌姬魅惑對方英雄")
	var d1 = give(1, "arcane_dog", "board")
	var d2 = give(2, "arcane_dog", "board")
	ok(not (song in E.attack_targets(d1)) and a.hero in E.attack_targets(d1), "被魅惑的英雄，手下不能攻擊歌姬")
	ok(song in E.attack_targets(d2), "沒被魅惑的人照樣可以攻擊她")
	E.current = 1
	ctl[1].answers = {"damage": song.uid}
	await play(1, give(1, "fireball"))
	ok(song.hp == 13, "被魅惑的人，法術也不能以她為目標")
	song.charm_uid = d2.uid
	ok(not (song in E.attack_targets(d2)) and song in E.attack_targets(d1), "也可以只魅惑一隻召喚物")
	E.current = 0
	E.to_discard(song)
	ok(not E.charmed(d2), "歌姬離場，魅惑就解除")
	# 別的派系偷到也能用
	fresh(["sata", "fallen_warrior"])
	a = E.players[0]
	a.soul = 0
	var st = give(0, "centurion", "stolen")
	ok(not E.can_play_card(a, st), "沒有靈能的人用不了偷來的百夫長")
	give(0, "lost_crystal", "device")
	await E.start_phase(a)
	ok(a.soul == 2, "偷來的水晶也能給別人靈能")


## 四人對戰：座位 0、2 對 1、3
func device_tests() -> void:
	fresh(["patty", "sata"])
	var a = E.players[0]
	var b = E.players[1]
	# 用盡的裝置離開對戰，不進棄牌區，洗牌也抽不到
	var totem = give(0, "stream_totem")
	await play(0, totem)
	ok(totem.zone == "device" and totem in a.devices and totem.uses_left == 3, "裝置打出後留在場上")
	totem.uses_left = 1
	var spare = give(0, "fireball")
	ctl[0].answers = {"discard": [spare.uid]}
	await E.perform(a, {"type": "device", "uid": totem.uid})
	ok(totem.zone == "gone" and a.devices.is_empty() and not totem in a.discard, "裝置用盡：離開對戰，不進棄牌區")
	a.deck.clear()
	E.draw(a, 10)
	ok(not totem in a.hand and not totem in a.deck, "洗牌後也抽不到用盡的裝置")
	# 還沒打出就被棄掉的裝置照樣進棄牌區
	var unused = give(0, "moss_totem")
	E.discard_from_hand(a, unused)
	ok(unused in a.discard, "手上的裝置被棄掉仍進棄牌區")
	# 偷來的裝置用盡也不歸還
	var stolen = give(1, "rockslide_totem", "stolen")
	E.current = 1
	await play(1, stolen)
	stolen.uses_left = 1
	ctl[1].answers = {"damage": a.hero.uid}
	await E.perform(b, {"type": "device", "uid": stolen.uid})
	ok(stolen.zone == "gone" and not stolen in a.discard and not stolen in b.discard, "偷來的裝置用盡也離開對戰")
	# 科技爆炸變成千變裝置，不進棄牌區
	fresh(["laike", "patty"])
	a = E.players[0]
	var tech = give(0, "sd_tech")
	await play(0, tech)
	ok(tech.zone == "gone" and a.devices.size() == 1 and a.devices[0].id == "morph_device", "科技爆炸：變成裝置，不進棄牌區")
	# 惡夢與美夢跨回合也要交替
	ok(a.dream_last == "sweet", "記得上一張是美夢")
	await E.start_phase(a)
	ok(not E.can_play_card(a, give(0, "sd_cake")) and E.can_play_card(a, give(0, "nm_pursuit")), "下個回合仍要接惡夢")
	# 聖劍與兩個信徒常駐：開局就在場上，不佔牌組；不管帶哪個任務都有
	for quest in ["evangelism", "cure_plague"]:
		E = EngineScript.new()
		E.setup(db, {"seed": 4, "players": [
			{"name": "a", "hero": "mule", "deck": [quest] + ["heal", "hope", "manna", "guidance"] + ["light_wisp", "light_wisp", "heal", "sanctuary", "redemption"]},
			{"name": "b", "hero": "patty", "deck": DeckRules.expand(DeckRules.starter(db, "elemental"))}]})
		ctl = [Script_.new(), Script_.new()]
		E.set_controller(0, ctl[0])
		E.set_controller(1, ctl[1])
		await E.pregame()
		a = E.players[0]
		ok(a.devices.map(func(d): return d.id) == ["holy_sword", "blessed_disciple", "silent_disciple"] and E.players[1].devices.is_empty(), "%s：聖劍和兩個信徒開局就在場上" % quest)
		ok(a.quests.size() == 1 and a.quests[0].id == quest, "%s：任務開局就在場上" % quest)
		ok(E.quest_stage(a, quest) == (1 if quest == "evangelism" else 0) and a.hand.size() == E.OPENING_HAND + (2 if quest == "evangelism" else 0), "%s：信徒都在場，只有佈道四方馬上抽兩張（手牌 %d）" % [quest, a.hand.size()])
	E.current = 0
	E.turn_number = 1
	a.turns_taken = 1
	var nun = a.devices[1]
	ctl[0].answers = {"draw_other": 1}
	ok(not E.fx.can_use_device(a, nun) and not E.fx.can_use_device(a, a.devices[2]), "信徒首回合不能用")
	for turn in [2, 3, 4, 5, 6]:                          # 用再多次都還在
		E.turn_number = turn * 2
		a.turns_taken = turn
		ok(E.fx.can_use_device(a, nun), "第 %d 回合可以使用信徒" % turn)
		await E.perform(a, {"type": "device", "uid": nun.uid})
		ok(not E.fx.can_use_device(a, nun), "一回合只能用一次")
	ok(nun.zone == "device" and a.devices.size() == 3 and a.disciple_uses == 5, "信徒用了 5 次還在場上")
	for id in E.FIXTURES["holy"]:
		ok(not db.is_deckable(id), "「%s」不能放進牌組" % db.card_name(id))


func twin_tests() -> void:
	fresh(["lelaiye", "patty"])
	var a = E.players[0]
	var twins := func(): return E.players[0].board.filter(func(u): return u.id == "twin_demon").size()
	a.deck.clear()
	# 從手牌召喚：牽動牌庫
	give(0, "twin_demon", "deck")
	await play(0, give(0, "twin_demon"))
	ok(twins.call() == 2, "雙生惡魔：從手牌召喚，牽動牌庫中的另一隻")
	# 兩隻都進了獻祭區，召回一隻，另一隻跟著回來
	for u in a.board.duplicate():
		u.doomed = true
	await E.check_deaths()
	ok(twins.call() == 0 and a.sacrificed.size() == 2, "兩隻都進獻祭區")
	a.hand = []
	give(0, "rabbit")
	give(0, "wraith")
	var rd = give(0, "raise_dead")
	ctl[0].answers = {"sacrifice_cost": func(r): return r["cards"].slice(0, 2).map(func(c): return c["uid"]),
		"revive": func(r): return r["cards"].filter(func(c): return c["id"] == "twin_demon").slice(0, 1).map(func(c): return c["uid"])}
	await play(0, rd)
	ok(twins.call() == 2, "死靈重現召回一隻，獻祭區的另一隻一起回來（場上 %d 隻）" % twins.call())
	# 另一隻在手上：一起上場
	fresh(["lelaiye", "patty"])
	a = E.players[0]
	a.deck.clear()
	var held = give(0, "twin_demon")
	await play(0, give(0, "twin_demon"))
	ok(twins.call() == 2 and held.zone == "board" and not held in a.hand, "雙生惡魔：手牌中的另一隻也被拉上場")
	# 場上只剩一格：上場的那隻佔滿，另一隻留在手上
	fresh(["lelaiye", "patty"])
	a = E.players[0]
	a.deck.clear()
	for i in 4:
		give(0, "rabbit", "board")
	held = give(0, "twin_demon")
	await play(0, give(0, "twin_demon"))
	ok(twins.call() == 1 and held.zone == "hand" and held in a.hand, "場上滿了，另一隻留在手上")
	# 獻祭一隻：手上的另一隻也一起獻祭
	fresh(["lelaiye", "patty"])
	a = E.players[0]
	a.deck.clear()
	held = give(0, "twin_demon")
	await E.sacrifice(give(0, "twin_demon"))
	ok(held.zone == "sacrificed" and a.sacrificed.size() == 2 and a.hand.is_empty(), "獻祭一隻，手牌中的另一隻也一起獻祭")
	# 召回時牌庫裡有，優先從牌庫牽動
	fresh(["lelaiye", "patty"])
	a = E.players[0]
	a.deck.clear()
	var in_deck = give(0, "twin_demon", "deck")
	var down = give(0, "twin_demon", "discard")
	await E.summon_card(a, down)
	ok(in_deck.zone == "board" and down.zone == "board", "召回時也會牽動牌庫中的另一隻")
	# 從手牌召喚時，不會動到獻祭區的
	fresh(["lelaiye", "patty"])
	a = E.players[0]
	a.deck.clear()
	var gone = give(0, "twin_demon", "discard")
	await play(0, give(0, "twin_demon"))
	ok(gone.zone == "discard" and a.board.size() == 1, "從手牌召喚只看牌庫和手牌")


func drain_tests() -> void:
	fresh(["lelaiye", "patty"])
	var a = E.players[0]
	var b = E.players[1]
	var two = give(1, "water_spirit", "board")
	two.hp = 4
	var three = give(1, "fire_spirit", "board")
	three.max_hp = 5
	three.hp = 5
	b.hero.hp = 5
	var ts: Array = E.fx.soul_drain_targets()
	ok(two in ts and not (three in ts) and not (b.hero in ts), "靈魂汲取：血量 4 可以選，5 不行")
	var n: int = a.hand.size()
	ctl[0].answers = {"kill": two.uid}
	await play(0, give(0, "soul_drain"))
	ok(two.zone == "sacrificed" and a.hand.size() == n + 1, "獻祭血量 4 的敵方單位，抽一張")
	var mine = give(0, "rabbit", "board")
	n = a.hand.size()
	a.hero.hp = 10
	ctl[0].answers = {"kill": mine.uid}
	await play(0, give(0, "soul_drain"))
	ok(mine.zone == "sacrificed" and a.hand.size() == n + 2, "獻祭自己的滿血兔子（2 血），抽兩張")
	ok(a.hero.hp == 14, "靈魂汲取：恢復 4 點血量")
	# 連招：汲取自己剛上場的滿血雙生惡魔，兩隻一起進獻祭區，再一次召回三隻
	fresh(["lelaiye", "patty"])
	a = E.players[0]
	b = E.players[1]
	a.deck.clear()
	var twin = give(0, "twin_demon", "board")
	var twin2 = give(0, "twin_demon")
	ctl[0].answers = {"kill": twin.uid}
	await play(0, give(0, "soul_drain"))
	ok(twin.zone == "sacrificed" and twin2.zone == "sacrificed", "靈魂汲取選得到滿血的雙生惡魔，另一隻一起獻祭")
	a.hand = []
	give(0, "imp")
	give(0, "wither")
	ctl[0].answers = {"sacrifice_cost": func(q): return q["cards"].slice(0, 2).map(func(c): return c["uid"]),
		"revive": func(q): return [q["cards"][0]["uid"]], "damage": b.hero.uid}
	await play(0, give(0, "raise_dead"))
	ok(a.board.size() == 3, "死靈重現：血量總和 16，三隻小惡魔都叫得回來（%d 隻）" % a.board.size())


func team_tests() -> void:
	fresh(["fallen_warrior", "patty", "fallen_warrior", "ernest"])
	var a = E.players[0]
	var b = E.players[1]
	var c = E.players[2]
	var d = E.players[3]
	ok(E.teams_on() and E.allied(0, 2) and E.allied(1, 3) and not E.allied(0, 1), "四人是 2v2，隔壁是對手")
	ok(E.foe_seats(0) == [1, 3], "敵方是另一隊的兩人")
	# 攻擊
	var mine = give(0, "soul_footman", "board")
	var pal = give(2, "soul_archer", "board")
	var f1 = give(1, "arcane_cat", "board")
	var ts: Array = E.attack_targets(mine)
	ok(not (pal in ts) and not (c.hero in ts), "不能攻擊隊友")
	ok(f1 in ts and b.hero in ts and d.hero in ts, "可以攻擊任一名對手")
	var guard = give(3, "arcane_dog", "board")
	ts = E.attack_targets(mine)
	ok(guard in ts and not (d.hero in ts) and b.hero in ts, "嘲諷只保護自己那一家")
	# 友方：戰弩、百夫長、黏土精靈王、裝甲鍍層
	var bal = give(2, "watch_ballista", "board")
	var hp: int = b.hero.hp
	await E.do_attack(mine, b.hero)
	ok(b.hero.hp == hp - 3 - 2, "隊友的哨塔戰弩會跟著射擊")
	var boss = give(0, "centurion", "board")
	ok(pal in E.order_targets(a, boss), "百夫長可以指揮隊友的手下")
	var king = give(0, "clay_spirit_king", "board")
	var k0: int = E.eff_atk(king)
	give(2, "fire_spirit", "board")
	ok(E.eff_atk(king) == k0 + 1, "黏土精靈王會算進隊友的精靈")
	give(1, "fire_spirit", "board")
	ok(E.eff_atk(king) == k0 + 1, "對手的精靈不算")
	a.soul = 6
	await play(0, give(0, "armor_plating"))
	E.damage(b.hero, c.hero, 4)
	ok(c.hero.hp == 18, "裝甲鍍層也保護隊友")
	E.begin_turn_reset(c)
	E.damage(b.hero, c.hero, 4)
	ok(c.hero.hp == 16, "到施放者的下個回合才結束")
	E.begin_turn_reset(a)
	E.damage(b.hero, c.hero, 4)
	ok(c.hero.hp == 12, "施放者的回合開始後就恢復正常")
	# 自己：猛攻、眾志成城只算自己
	a.soul = 6
	var pa: int = E.eff_atk(pal)
	await play(0, give(0, "onslaught"))
	ok(E.eff_atk(mine) == 5 and E.eff_atk(pal) == pa, "猛攻只加自己的手下")
	# 敵方傷害
	var bear = give(0, "arcane_bear", "board")
	for i in 3:
		give(0, "dusk", "deck")
	var n: int = a.hand.size()
	E.damage(c.hero, bear, 1)
	ok(a.hand.size() == n, "奧術熊被隊友打到不會抽牌")
	E.damage(b.hero, bear, 1)
	ok(a.hand.size() == n + 1, "被對手打到才抽")
	# 反應牌：不會問隊友
	fresh(["patty", "ernest", "rhine_maxwell", "patty"])
	give(2, "disrupt")
	ctl[0].answers = {"damage": E.players[1].hero.uid}
	await play(0, give(0, "fireball"))
	ok(not ("counter" in ctl[2].asked) and E.players[1].hero.hp == 16, "隊友施法不會跳出亂魔")
	give(1, "disrupt")
	ctl[1].answers = {"counter": true}
	await play(0, give(0, "fireball"))
	ok("counter" in ctl[1].asked and E.players[1].hero.hp == 16, "對手可以用亂魔")
	fresh(["patty", "sadin", "sadin", "patty"])
	give(2, "plagiarism")
	give(1, "plagiarism")
	ctl[0].answers = {"damage": E.players[1].hero.uid}
	ctl[1].answers = {"plagiarize": false}
	await play(0, give(0, "fireball"))
	ok("plagiarize" in ctl[1].asked and not ("plagiarize" in ctl[2].asked), "抄襲只對對手的法術")
	# 吹牛：隊友不會來抓
	fresh(["sadin", "patty", "dora", "patty"])
	var card = give(0, "rabbit", "stolen")
	ctl[0].answers = {"bluff_mode": 1, "claim": "fire_spirit"}
	for i in [1, 2, 3]:
		ctl[i].answers = {"call_bluff": false}
	await play(0, card)
	ok("call_bluff" in ctl[1].asked and "call_bluff" in ctl[3].asked and not ("call_bluff" in ctl[2].asked), "吹牛只問對手")
	# 瘟疫：跳過隊友
	fresh(["dora", "patty", "patty", "mule"])
	a = E.players[0]
	ok(E.plague_target(a) == E.players[1], "瘟疫傳給右邊的對手")
	E.eliminate(E.players[1])
	ok(not E.game_over, "隊伍還有人就繼續打")
	ok(E.plague_target(a) == E.players[3], "右邊的對手倒下後，跳過隊友傳給下一位對手")
	E.direction = -1
	ok(E.plague_target(E.players[2]) == E.players[3], "反方向也一樣跳過隊友")
	# 勝負
	E.eliminate(a)
	ok(not E.game_over, "剩一對一還沒結束")
	E.eliminate(E.players[3])
	ok(E.game_over and E.winner == 2 and E.winners == [0, 2], "整隊倒下才輸，倒下的隊友也算贏")
	# 回合上限比兩人合計
	fresh(["patty", "patty", "patty", "patty"])
	E.players[1].hero.hp = 20
	E.players[3].hero.hp = 3
	E.players[0].hero.hp = 12
	E.players[2].hero.hp = 12
	E.finish_by_cap()
	ok(E.winners == [0, 2], "回合上限：比兩人血量合計")
	# 特溫先救隊友
	fresh(["patty", "tewen", "tewen", "patty"])
	give(1, "hope")
	give(2, "hope")
	E.players[0].hero.hp = 0
	ctl[1].answers = {"rescue": 0}
	ctl[2].answers = {"rescue": 0}
	await E.check_deaths()
	ok(E.players[0].alive and "rescue" in ctl[2].asked and not ("rescue" in ctl[1].asked), "瀕死時先問隊友救不救")
	# 四人也可以各自為戰
	E = EngineScript.new()
	E.setup(db, {"seed": 7, "teams": false, "players": ["patty", "ernest", "lelaiye", "sata"].map(func(h): return {"name": h, "hero": h, "deck": []})})
	ctl = [Script_.new(), Script_.new(), Script_.new(), Script_.new()]
	for i in 4:
		E.set_controller(i, ctl[i])
	E.current = 0
	E.turn_number = 5
	E.round_number = 2
	ok(not E.teams_on() and E.foe_seats(0) == [1, 2, 3] and not E.allied(0, 2), "1v1v1v1：其他三人都是對手")
	var claw = give(0, "imp", "board")
	ok(E.players[2].hero in E.attack_targets(claw), "1v1v1v1：可以攻擊對面的玩家")
	ok(E.plague_target(E.players[0]) == E.players[1], "1v1v1v1：瘟疫往右傳")
	E.eliminate(E.players[1])
	ok(E.plague_target(E.players[0]) == E.players[2], "1v1v1v1：右邊倒下就傳給再下一位")
	E.eliminate(E.players[3])
	ok(not E.game_over, "1v1v1v1：剩兩人還沒結束")
	E.eliminate(E.players[0])
	ok(E.game_over and E.winner == 2 and E.winners == [2], "1v1v1v1：最後一人獲勝")
	# 三人仍是各自為戰
	fresh(["patty", "patty", "patty"])
	ok(not E.teams_on() and E.foe_seats(0) == [1, 2], "三人還是各自為戰")
	E.eliminate(E.players[1])
	E.eliminate(E.players[2])
	ok(E.game_over and E.winners == [0], "三人：最後一人獲勝")


## 任務整副牌只能選一個
func quest_tests() -> void:
	var deck: Dictionary = DeckRules.starter(db, "holy")
	ok(DeckRules.validate(db, deck).is_empty() and DeckRules.quests_in(db, deck).size() == 1, "聖光入門牌組合法，只有一個任務 %s" % str(DeckRules.validate(db, deck)))
	var other := "evangelism" if deck["cards"].has("cure_plague") else "cure_plague"
	var two: Dictionary = deck.duplicate(true)
	two["cards"][other] = 1
	two["cards"]["judgment"] = int(two["cards"]["judgment"]) - 1
	var errs: Array = DeckRules.validate(db, two)
	ok(DeckRules.count(two) == 20 and errs.size() == 1 and str(errs[0]).begins_with("任務只能選一個"), "放兩個任務不合法 %s" % str(errs))
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var most := 0
	for i in 300:
		most = maxi(most, DeckRules.quests_in(db, DeckRules.random_deck(db, "holy", rng)).size())
	ok(most == 1, "隨機牌組最多一個任務（%d）" % most)
	# 就算牌組硬塞兩個，開局也只會布置一個，另一個也打不出來
	E = EngineScript.new()
	E.setup(db, {"seed": 3, "players": [{"name": "a", "hero": "mule", "deck": DeckRules.expand(two)}, {"name": "b", "hero": "patty", "deck": []}]})
	await E.pregame()
	var a = E.players[0]
	ok(a.quests.size() == 1, "開局只布置一個任務（%d）" % a.quests.size())
	var q = give(0, "evangelism" if a.quests[0].id == "cure_plague" else "cure_plague")
	ok(not E.can_play_card(a, q), "場上已有任務時不能再打出另一個")
	# 任務先布置才抽起手牌，所以不會被抽到手上
	var missing := 0
	for i in 40:
		E = EngineScript.new()
		E.setup(db, {"seed": i, "players": ["mule", "tewen"].map(func(h): return {"name": h, "hero": h, "deck": DeckRules.expand(deck)})})
		await E.pregame()
		missing += E.players.filter(func(p): return p.quests.size() != 1 or p.hand.size() != E.OPENING_HAND).size()
	ok(missing == 0, "任務每一局開局都在場上（少了 %d 次）" % missing)


## 起手 4 張、每回合抽 2 張；夢境行者起手 5 張
func opening_tests() -> void:
	E = EngineScript.new()
	var cfg := {"seed": 11, "players": []}
	for h in ["ernest", "patty", "laike"]:
		cfg["players"].append({"name": h, "hero": h, "deck": DeckRules.expand(DeckRules.starter(db, str(db.heroes[h]["faction"])))})
	E.setup(db, cfg)
	await E.pregame()
	ok(E.players.all(func(p): return p.hero.hp == 30), "每位英雄從 30 點血量開始")
	ok(E.players.map(func(p): return p.hand.size()) == [4, 4, 5], "起手 4 張，夢境行者 5 張 %s" % str(E.players.map(func(p): return p.hand.size())))
	ok(E.players[1].deck.size() == 16 and E.DRAW_PER_TURN == 2, "起手牌從牌庫抽走，每回合仍抽 2 張")


## 平衡調整（docs/balance.md）改過的規則與數值，一條一條守著
func balance_tests() -> void:
	# 先攻第一回合只抽一張
	fresh(["patty", "patty"])
	E.turn_number = 1
	var a = E.players[0]
	var b = E.players[1]
	await E.start_phase(a)
	ok(a.hand.size() == 1, "先攻的第一個回合只抽 1 張")
	E.turn_number = 2
	await E.start_phase(b)
	ok(b.hand.size() == 2, "後攻照樣抽 2 張")
	# 每回合最多把棄牌區洗回去一次
	fresh(["patty", "patty"])
	a = E.players[0]
	a.deck.clear()
	for i in 3:
		give(0, "fireball", "discard")
	E.draw(a, 3)
	for c in a.hand.duplicate():
		E.discard_from_hand(a, c)
	E.draw(a, 3)
	ok(a.hand.is_empty() and a.discard.size() == 3, "同一回合不會再洗第二次")
	E.turn_number += 1
	E.draw(a, 2)
	ok(a.hand.size() == 2, "下一回合又能洗")
	# 護盾上限
	E.add_shield(a.hero, 30)
	ok(a.hero.shield == 10, "護盾最多 10 點")
	var dog = give(0, "arcane_dog", "board")
	E.add_shield(dog, 30)
	ok(dog.shield == dog.max_hp and dog.shield == 7, "召喚物的護盾不超過自己的血量上限")
	# 決鬥拖太久
	fresh(["patty", "patty"])
	a = E.players[0]
	E.round_number = 15
	await E.start_phase(a)
	ok(a.hero.hp == 20, "第 15 輪還沒事")
	E.round_number = 18
	await E.start_phase(a)
	ok(a.hero.hp == 17, "第 18 輪損失 3 點血量")
	# 貝爾
	fresh(["bell", "patty"])
	a = E.players[0]
	b = E.players[1]
	a.turns_taken = 1
	a.spells_played = 1
	ok(not E.legal_actions(a)["hero_power"], "貝爾：只打過一張法術還不能用")
	a.spells_played = 2
	ok(E.legal_actions(a)["hero_power"], "打過兩張法術就能用")
	await E.perform(a, {"type": "hero_power"})
	b.hero.max_hp = 60
	b.hero.hp = 60
	var s1 = give(0, "spirit_amalgam", "board")
	var s2 = give(0, "spirit_amalgam", "board")
	ctl[0].answers = {"damage": b.hero.uid, "spirit_cost": func(req): return req["targets"][0]}
	await play(0, give(0, "greater_fireball"))
	ok(s1.zone == "discard" and s2.zone == "discard" and b.hero.hp == 40, "大火球術觸發兩次：棄置兩隻精靈（剩 %d）" % b.hero.hp)
	await play(0, give(0, "fireball"))
	ok(b.hero.hp == 36, "一回合只有一張法術觸發兩次")
	# 場上只有一隻精靈：第二次付不起，就只觸發一次
	fresh(["bell", "patty"])
	a = E.players[0]
	b = E.players[1]
	a.spells_played = 2
	await E.perform(a, {"type": "hero_power"})
	s1 = give(0, "fire_spirit", "board")
	ctl[0].answers = {"damage": b.hero.uid, "spirit_cost": s1.uid}
	await play(0, give(0, "greater_fireball"))
	ok(s1.zone == "discard" and b.hero.hp == 10, "沒有第二隻精靈，大火球術只觸發一次（剩 %d）" % b.hero.hp)
	# 落石術
	var stone = give(1, "wraith", "board")
	ctl[0].answers = {"damage_area_summons": 1}
	await play(0, give(0, "rockfall"))
	ok(stone.hp == 3, "落石術：每隻召喚物 4 點傷害")
	# 邪靈
	fresh(["lelaiye", "patty"])
	a = E.players[0]
	b = E.players[1]
	var king = give(0, "underworld_king", "board")
	for i in 5:
		give(1, "rabbit", "board")
		await E.sacrifice(b.board.back())
	ok(not E.can_attack(king), "全場獻祭 5 張，冥王還不能動")
	give(1, "rabbit", "board")
	await E.sacrifice(b.board.back())
	ok(E.can_attack(king), "滿 6 張就能動")
	var hp0: int = a.hero.hp
	await play(0, give(0, "fel_overload"))
	ok(a.hero.hp == hp0 - 1, "邪能超載：損失 1 點血量")
	var ghost = give(0, "wraith", "board")
	await E.sacrifice(ghost)
	hp0 = a.hero.hp
	await E.perform(a, {"type": "revive", "uid": ghost.uid})
	ok(ghost.zone == "board" and a.hero.hp == hp0 - 1, "怨魂歸來：英雄受到 1 點傷害")
	# 聖光
	fresh(["mule", "dora"])
	a = E.players[0]
	b = E.players[1]
	var weak = give(1, "stray_cat", "board")
	weak.hp = 4
	var sound = give(1, "stray_cat", "board")
	ok(weak in E.fx.judgment_targets() and not (sound in E.fx.judgment_targets()), "審判：血量 4 可以斬殺，5 不行")
	b.board = []
	for i in 7:
		E.fx.sharpen(a)
	ok(a.sword_dmg == 5 and a.sword_shield == 5, "聖劍最多強化到 5/5")
	E.damage(a.hero, b.hero, 1, "spell")
	ok(a.hero.shield == 2, "姆勒：本回合第一次造成傷害，獲得 2 點護盾")
	a.hero.shield = 0
	await play(0, give(0, "divine_protection"))
	ok(a.hero.shield == 5, "加護：沒有護盾時 5 點")
	a.turns_taken = 3
	var bless = give(0, "blessed_disciple", "device")
	var mute = give(0, "silent_disciple", "device")
	give(1, "crow")
	ctl[0].answers = {"draw_other": 1}
	ok(E.fx.can_use_device(a, bless) and E.fx.can_use_device(a, mute), "兩名信徒都可以選")
	await E.perform(a, {"type": "device", "uid": bless.uid})
	ok(not E.fx.can_use_device(a, mute), "用了祝福的信徒，沉默的信徒這回合就不能用")
	E.turn_number += 2
	ok(E.fx.can_use_device(a, mute), "下個回合可以換人")
	a.plague = 7
	ctl[0].answers = {"heal_mode": 1, "cleanse": 0}
	await play(0, give(0, "heal"))
	ok(a.plague == 0, "治療：淨化全部瘟疫")
	a.plague = 6
	ctl[0].answers = {"wisp": 1, "cleanse": 0}
	await play(0, give(0, "light_wisp"))
	ok(a.plague == 0, "光靈：淨化全部瘟疫")
	var beast = give(0, "guardian_beast", "board")
	E.add_temp(beast, "taunt", 0)
	E.add_temp(beast, "undying", 0)
	E.damage(b.hero, beast, 4, "spell")
	ok(beast.hp == 3 and E.has_taunt(beast), "祐獸受傷但還撐得住：仍有嘲諷")
	E.damage(b.hero, beast, 9, "spell")
	ok(beast.hp == 1 and beast.zone == "board" and not E.has_taunt(beast), "祐獸剩 1 點血：不會死，但暫時失去嘲諷")
	# 奧術
	fresh(["rhine_maxwell", "patty"])
	a = E.players[0]
	b = E.players[1]
	a.deck = a.deck.filter(func(c): return c.id != "arcane_energy")
	await E.start_phase(a)
	ok(a.battery == 1, "萊茵：每回合第一次棄置能量少一張")
	a.hand.clear()
	give(0, "arcane_energy")
	ctl[0].answers = {"energy": 2, "damage": b.hero.uid}
	await play(0, give(0, "arcane_cleave"))
	ok(b.hero.hp == 14 and a.hand.is_empty(), "一張能量加上萊茵的折扣，奧能劈斬造成 6 點傷害（剩 %d）" % b.hero.hp)
	a.battery = 0
	give(0, "arcane_energy")
	ctl[0].answers = {"wisdom_discard": true}
	await play(0, give(0, "wisdom"))
	ok(a.hand.size() == 3, "智慧：棄置一張能量，總共抽 3 張")
	fresh(["ernest", "patty"])
	a = E.players[0]
	b = E.players[1]
	ctl[0].answers = {"damage": b.hero.uid}
	for i in 6:
		await play(0, give(0, "arcane_energy"))
	ok(a.hand.size() == 2, "歐尼斯特：每用三張奧術牌抽一張（抽了 %d 張）" % a.hand.size())
	# 污毒
	fresh(["dora", "patty"])
	a = E.players[0]
	b = E.players[1]
	ctl[0].answers = {"plague_add": 1}
	await E.start_phase(a)
	ok(b.plague == 2 and a.hand.size() == 2, "朵拉：分配兩層瘟疫，不再多抽牌")
	var gas = give(0, "gas_device")
	await play(0, gas)
	b.plague = 8
	ctl[0].answers = {"gas": 1}
	await E.perform(a, {"type": "device", "uid": gas.uid})
	ok(b.hero.hp == 17 and gas.uses_left == 1, "毒氣裝置：一次最多結算 3 層，共可用兩次")
	# 詐術
	fresh(["sata", "patty"])
	a = E.players[0]
	b = E.players[1]
	for i in 7:
		E.steal_from_deck(a, b)
	ok(a.stolen.size() == 7 and a.hand.size() == 7, "薩塔：每偷一張就抽一張，沒有次數上限")
	# 夢境
	fresh(["laike", "patty"])
	a = E.players[0]
	await play(0, give(0, "sd_tech"))
	a.dream_last = ""
	await play(0, give(0, "sd_tech"))
	ok(a.devices.filter(func(d): return d.id == "morph_device").size() == 2, "可以同時有兩個千變裝置")


## docs/balance.md 寫的連招，傷害要跟文件一樣
func combo_tests() -> void:
	# 貝爾：兩張火球術 → 發動能力 → 大火球術打兩次
	fresh(["bell", "patty"])
	var a = E.players[0]
	var b = E.players[1]
	b.hero.max_hp = 60
	b.hero.hp = 60
	give(0, "fire_spirit", "board")
	give(0, "fire_spirit", "board")
	var mix = give(0, "spirit_amalgam", "board")
	ctl[0].answers = {"damage": b.hero.uid, "spirit_cost": func(req): return mix.uid if mix.zone == "board" else req["targets"][0]}
	await play(0, give(0, "fireball"))
	await play(0, give(0, "fireball"))
	await E.perform(a, {"type": "hero_power"})
	await play(0, give(0, "greater_fireball"))
	ok(60 - b.hero.hp == 35, "貝爾連招：6＋6＋12＋11＝35（%d）" % (60 - b.hero.hp))
	# 隕落：銀槍戳出破綻 → 暗影襲擊
	fresh(["fallen_warrior", "patty"])
	a = E.players[0]
	b = E.players[1]
	a.soul = 20
	ctl[0].answers = {"damage": b.hero.uid, "raid": b.hero.uid}
	await E.perform(a, {"type": "device", "uid": give(0, "silver_spear", "device").uid})
	await play(0, give(0, "shadow_raid"))
	ok(20 - b.hero.hp == 12, "銀槍＋暗影襲擊＝12（%d）" % (20 - b.hero.hp))
	# 犧牲戰馬叫出無畏鎧騎
	a.soul = 0
	give(0, "soul_warhorse", "board")
	give(0, "soul_shard", "board")
	ctl[0].answers = {"soul_offer": func(req): return req["targets"][0]}
	var knight = give(0, "dread_knight")
	await play(0, knight)
	ok(knight.atk == 8 and knight.hp == 7 and E.can_attack(knight), "犧牲戰馬的鎧騎是 8/7 快攻（%d/%d）" % [knight.atk, knight.hp])
	# 派蒂：三隻精靈加精靈王
	fresh(["patty", "bell"])
	a = E.players[0]
	var line := [give(0, "fire_spirit", "board"), give(0, "earth_spirit", "board"), give(0, "wood_spirit", "board"), give(0, "clay_spirit_king", "board")]
	var sum := 0
	for u in line:
		sum += E.eff_atk(u)
	ok(sum == 14, "三隻精靈加精靈王一輪 14 點（%d）" % sum)
	# 千變裝置：強擊＋連用
	fresh(["laike", "patty"])
	a = E.players[0]
	b = E.players[1]
	ctl[0].answers = {"damage": b.hero.uid, "damage_area": 1}
	for i in 2:
		var md = give(0, "morph_device", "device")
		md.mods = ["power", "again", "guard"]
		await E.perform(a, {"type": "device", "uid": md.uid})
		await E.perform(a, {"type": "device", "uid": md.uid})
	ok(20 - b.hero.hp == 12, "兩個千變裝置一回合 12 點（%d）" % (20 - b.hero.hp))


## 結算畫面的戰績
func recap_tests() -> void:
	fresh(["patty", "sadin"])
	var a = E.players[0]
	var b = E.players[1]
	ctl[0].answers = {"damage": b.hero.uid}
	await play(0, give(0, "fireball"))
	await play(0, give(0, "fireball"))
	ok(a.stats["damage"] == 8 and a.stats["best"] == 8 and a.stats["best_round"] == 2 and a.stats["spells"] == 2, "同一回合的傷害加在一起 %s" % str(a.stats))
	E.damage(a.hero, a.hero, 3)
	ok(a.stats["damage"] == 8, "打到自己不算")
	E.turn_number += 2
	E.round_number += 1
	await play(0, give(0, "fireball"))
	ok(a.stats["damage"] == 12 and a.stats["best"] == 8 and a.stats["best_round"] == 2, "新的回合重新累計，最強的那回合不變")
	E.add_plague(b, 3, 0)
	E.add_plague(a, 2, 0)
	ok(a.stats["plague"] == 3, "只算散播給敵方的瘟疫")
	# 吹牛：騙成功、被識破
	E.current = 1
	ctl[1].answers = {"bluff_mode": 1, "claim": "fireball", "damage": a.hero.uid}
	ctl[0].answers = {"call_bluff": false}
	await play(1, give(1, "absorb", "stolen"))
	ctl[0].answers = {"call_bluff": true}
	await play(1, give(1, "absorb", "stolen"))
	ok(b.stats["bluffs"] == 1 and b.stats["caught"] == 0 and a.stats["caught"] == 1, "騙成功一次、被識破一次")
	# 結束時每個人的戰績都跟著送出去
	var box := []
	E.flushed.connect(func(batch): box.append_array(batch))
	E.eliminate(b)
	E.sync()
	var over: Array = box.filter(func(ev): return ev["t"] == "game_over")
	ok(over.size() == 1 and over[0]["stats"].size() == 2 and over[0]["stats"][0]["damage"] == 12, "結束事件帶著兩個人的戰績")
	# 2v2：打到隊友不算
	fresh(["patty", "sadin", "sadin", "patty"])
	E.damage(E.players[0].hero, E.players[2].hero, 2)
	E.damage(E.players[0].hero, E.players[3].hero, 2)
	ok(E.players[0].stats["damage"] == 2, "打到隊友不算")


## 半血保險與吹牛的獎勵
func safety_tests() -> void:
	fresh(["patty", "patty"])
	var a = E.players[0]
	var b = E.players[1]
	var box := []
	E.flushed.connect(func(batch): box.append_array(batch))
	a.hero.hp = 15
	b.hero.hp = 15
	E.insure(a)
	ok(b.safe and not a.safe, "對手有 15 點血就有保險，輪到的人自己沒有")
	E.add_shield(b.hero, 3)
	E.damage(a.hero, b.hero, 40)
	await E.check_deaths()
	ok(b.alive and b.hero.hp == 1 and b.hero.shield == 0, "一次 40 點：撐住 1 點血（剩 %d）" % b.hero.hp)
	E.damage(a.hero, b.hero, 5)
	E.lose_hp(b.hero, 5, "test")
	E.destroy(b.hero)
	await E.check_deaths()
	E.sync()
	ok(b.alive and b.hero.hp == 1, "同一回合再打、扣血、直接斬殺也不會死")
	ok(box.filter(func(ev): return ev["t"] == "saved").size() == 1, "一個回合只宣布一次")
	E.damage(b.hero, a.hero, 40)
	await E.check_deaths()
	ok(not a.alive, "自己的回合沒有保險")
	# 血不夠就沒有保險，護盾不算
	fresh(["patty", "patty"])
	a = E.players[0]
	b = E.players[1]
	b.hero.hp = 14
	E.add_shield(b.hero, 10)
	E.insure(a)
	E.damage(a.hero, b.hero, 24)
	await E.check_deaths()
	ok(not b.safe and not b.alive, "14 點血加護盾：照樣會被打死")
	# 每個回合重新判定：四人時第一個人把你打到 1 點，下一個人就能收掉
	fresh(["patty", "patty", "patty", "patty"])
	E.insure(E.players[0])
	E.damage(E.players[0].hero, E.players[3].hero, 99)
	E.insure(E.players[2])
	E.damage(E.players[2].hero, E.players[3].hero, 1)
	await E.check_deaths()
	ok(not E.players[3].alive, "輪到下一個人就重新判定")
	# 審判：十張手牌的英雄
	fresh(["mule", "patty"])
	a = E.players[0]
	b = E.players[1]
	for i in 10:
		give(1, "fireball")
	E.insure(a)
	ctl[0].answers = {"kill": b.hero.uid, "unit": b.hero.uid}
	await play(0, give(0, "judgment"))
	ok(b.alive and b.hero.hp == 1, "審判斬殺有保險的英雄：剩 1 點血（剩 %d）" % b.hero.hp)
	# 投降不受影響
	E.concede(1)
	await E.check_deaths()
	ok(not b.alive, "有保險也可以投降")
	# 真的回合流程會自己更新
	fresh(["patty", "patty"])
	await E.take_turn(0)
	ok(E.players[1].safe and not E.players[0].safe, "輪到誰，就由其他人有保險")
	ok(E.snapshot(0)["players"][1]["safe"] and not E.snapshot(0)["players"][0]["safe"], "畫面看得到誰有保險")
	# 薩丁：每回合第一次騙成功抽一張
	fresh(["sadin", "patty"])
	a = E.players[0]
	b = E.players[1]
	ctl[0].answers = {"bluff_mode": 1, "claim": "fireball", "damage": b.hero.uid}
	ctl[1].answers = {"call_bluff": true}
	await play(0, give(0, "absorb", "stolen"))
	ok(a.hand.is_empty(), "薩丁：被抓到就不抽牌")
	ctl[1].answers = {"call_bluff": false}
	await play(0, give(0, "absorb", "stolen"))
	ok(a.hand.size() == 1, "薩丁：第一次騙成功抽一張")
	await play(0, give(0, "absorb", "stolen"))
	ok(a.hand.size() == 1, "薩丁：同一回合第二次騙成功不抽")
	E.turn_number += 2
	await play(0, give(0, "fireball", "stolen"))
	ok(a.hand.size() == 1, "薩丁：說的是真話，不算騙成功")
	await play(0, give(0, "absorb", "stolen"))
	ok(a.hand.size() == 2, "薩丁：新的回合又能抽")
