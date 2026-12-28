extends "res://tests/click_test.gd"
## 抽獎的操作測試：新存檔選牌組 → 抽卡（拆書、翻牌、全部翻開、跳過、再開一包）→ 角色召喚（單抽、五抽、跳過、抽到齊）→ 重設存檔。
## 用法：godot --headless --path game --fixed-fps 12 tests/gacha_ui_test.tscn -- --faction=dream

const HeroPool := preload("res://scripts/core/hero_pool.gd")

var fails := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			opts[a.substr(2, a.find("=") - 2)] = a.substr(a.find("=") + 1)
	opts["tick"] = "100000"
	Profile.save_path = "user://gacha_ui_test.json"
	Profile.data = Profile.default_data()
	Profile.rng.seed = int(opts.get("seed", "7"))
	main = Main.instantiate()
	add_child(main)
	await _wait(0.8)
	await _starter()
	await _packs()
	await _heroes()
	await _reset()
	print("GACHA UI fails=%d clicks=%d" % [fails, clicks])
	get_tree().quit(1 if fails > 0 else 0)


func _ok(cond: bool, what: String) -> void:
	if not cond:
		fails += 1
		print("FAIL ", what)


## 等到條件成立，最多 sec 秒
func _until(cond: Callable, sec: float, what: String) -> void:
	var t := 0.0
	while not cond.call() and t < sec:
		await get_tree().process_frame
		t += get_process_delta_time()
	_ok(cond.call(), "等不到：" + what)


func _hover(pos: Vector2) -> void:
	var m := InputEventMouseMotion.new()
	m.position = get_tree().root.get_final_transform() * pos
	m.global_position = m.position
	Input.parse_input_event(m)
	await _wait(0.2)


func _empty() -> Vector2:
	return get_viewport().get_visible_rect().size * Vector2(0.03, 0.62)


func _starter() -> void:
	var f := str(opts.get("faction", "dream"))
	_ok(main.screen_name == "starter", "新存檔先選牌組")
	for x in CardDB.faction_ids:                          # 每個派系都點看看
		await _press(CardDB.faction_name(x))
		_ok(main.screen.chosen == x, "點得到" + x)
	main.screen.go_back()
	_ok(main.screen_name == "starter", "沒選之前不能離開")
	await _press(CardDB.faction_name(f))
	await _press("就選" + CardDB.faction_name(f))
	await _press("取消")
	_ok(Profile.needs_starter(), "取消就還沒領")
	await _press("就選" + CardDB.faction_name(f))
	await _press("確定")
	await _wait(0.5)
	_ok(main.screen_name == "menu" and Profile.decks().size() == 1 and Profile.data["heroes"].size() == 1, "領到一副牌、一位英雄")


# ---------------------------------------------------------------- 抽卡

func _packs() -> void:
	await _press("抽卡")
	await _wait(1.0)
	var s = main.screen
	_ok(_find_button(s, "派系") == null and _find_button(s, "法師") == null, "卡包只有一種，沒有派系可以選")
	var at: Vector2 = s.stage.tome_on_screen()
	await _hover(at)
	_ok(s.stage.hovered and int(Profile.data["gold"]) == 1000, "滑鼠指到課本會有反應，但不會買下去")
	await _hover(_empty())
	_ok(not s.stage.hovered, "移開就放回去")
	await _click(_empty())
	_ok(int(Profile.data["gold"]) == 1000 and not s.opening, "點空白處不會買")
	# 第一包：完整看完，一張一張翻
	await _click(at)
	_ok(int(Profile.data["gold"]) == 900 and s.results.size() == 5, "直接點課本就拆，扣一百金幣")
	await _until(func(): return not s.opening, 12.0, "五張卡排好")
	for i in 5:
		await _click(s.card_nodes[i]["node"].get_global_rect().get_center())
		if s.showing >= 0:
			await _until(func(): return s.plate != null, 14.0, "史詩或傳說登場")
			await _click(_empty())
			await _wait(0.6)
		else:
			await _wait(0.5)
		_ok(s.card_nodes[i]["open"], "第 %d 張翻開" % (i + 1))
	_ok(s.again_btn.is_visible_in_tree() and s.done_btn.is_visible_in_tree(), "翻完可以再開")
	# 指定內容：史詩與傳說連著登場，用點擊跳過；最後一張用「全部跳過」
	await _press("再開一包")
	await _click(_empty())
	await _until(func(): return not s.opening, 6.0, "跳過之後五張卡排好")
	await _wait(0.4)
	s._to_home()
	await _wait(1.0)
	s.play_pack(["underworld_king", "twin_demon", "raise_dead", "rabbit", "fel_overload"].map(func(c): return {"id": c, "rarity": CardDB.rarity(c), "new": true, "dust": 0}))
	await _wait(0.3)
	await _click(_empty())
	await _until(func(): return not s.opening, 6.0, "指定的卡排好")
	await _press("全部翻開")
	await _until(func(): return s.showing >= 0, 4.0, "第一張史詩登場")
	_ok(s.showing == 1, "史詩先、傳說後")
	await _click(_empty())                                 # 跳過演出
	await _wait(0.2)
	_ok(s.plate != null, "跳過就直接看到卡")
	await _click(_empty())
	await _wait(0.4)
	_ok(s.showing == 0 or s.showing == 2, "接著是傳說")
	await _press("全部跳過")
	await _wait(0.6)
	_ok(s.card_nodes.all(func(c): return c["open"]) and s.showing < 0 and s.queue.is_empty(), "全部跳過就都翻開了")
	_ok(s.card_nodes.all(func(c): return c["node"].visible and c["node"].get_child_count() > 0), "五張卡都回來了")
	var nodes: Array = s.card_nodes.map(func(c): return c["node"])
	await _press("收進收藏")
	await _wait(1.0)
	_ok(nodes.all(func(n): return not is_instance_valid(n)), "五張卡都飛進大課本")
	_ok(s.buy_btn.is_visible_in_tree() and s.card_nodes.is_empty(), "回到選課本")
	await _fast(s)
	# 沒錢
	Profile.data["gold"] = 50
	s._refresh()
	_ok(s.buy_btn.disabled, "金幣不足時不能按")
	# 演到一半離開：卡已經收進收藏
	Profile.data["gold"] = 100
	s._refresh()
	var packs := int(Profile.data["stats"]["packs"])
	await _press("開一包")
	await _wait(0.8)
	main.show_screen("menu")
	await _wait(3.0)
	_ok(int(Profile.data["stats"]["packs"]) == packs + 1 and main.screen_name == "menu", "中途離開不會出錯")


## 連續抽：按鈕一出現就馬上再開一包，不能搶在卡翻完之前
func _fast(s) -> void:
	Profile.data["gold"] = 99999
	for way in 6:
		s.play_pack(["fire_spirit", "water_spirit", "wood_spirit", "wind_spirit", "earth_spirit"].map(func(c): return {"id": c, "rarity": "common" if way < 3 else "rare", "new": false, "dust": 0}))
		s.stage.skip()
		await _until(func(): return not s.opening, 6.0, "連續抽：五張卡排好")
		if way % 2 == 0:
			s.flip_all()
		else:
			for i in 5:                                    # 自己一張一張很快地點
				s.flip(4 - i)
		await _until(func(): return s.again_btn.is_visible_in_tree(), 4.0, "連續抽：可以再開一包")
		_ok(s.card_nodes.all(func(c): return not c["node"].face_down), "五張都翻到正面，才能再開一包")
		s._buy()
		_ok(s.opening and s.card_nodes.is_empty(), "馬上再開一包")
		await _wait(0.8)                                   # 舊的卡還在收、還在翻的時候不能出錯
		s.stage.skip()
		await _until(func(): return not s.opening, 6.0, "連續抽：下一包排好")
		s._to_home()
		await _wait(0.7)


# ---------------------------------------------------------------- 角色召喚

func _heroes() -> void:
	Profile.data["gold"] = 1300
	await _press("角色召喚")
	await _wait(1.0)
	var s = main.screen
	var had: int = Profile.data["heroes"].size()
	await _press("召喚一次")
	_ok(int(Profile.data["gold"]) == 1100, "單抽扣兩百")
	await _until(func(): return s.plate != null, 14.0, "英雄登場")
	await _click(_empty())
	await _wait(1.0)
	_ok(s.one_btn.is_visible_in_tree() and s.results.is_empty(), "看完回到大廳")
	await _press("召喚五次")
	_ok(int(Profile.data["gold"]) == 100, "五抽扣一千")
	await _click(_empty())                                 # 跳過第一位
	await _wait(0.2)
	_ok(s.plate != null and s.at == 1, "跳過演出")
	await _click(_empty())
	_ok(s.at == 2, "第二位")
	await _press("全部跳過")
	await _wait(0.6)
	_ok(s.stage.actors.size() == 5, "五位一起站上台")
	await _press("回到大廳")
	await _wait(1.0)
	_ok(Profile.data["heroes"].size() > had, "多了新的角色")
	_ok(s.one_btn.disabled and s.multi_btn.disabled, "金幣不足時不能按")
	# 抽到齊
	Profile.data["gold"] = 99999
	s._refresh()
	var guard := 0
	while not Profile.heroes_missing().is_empty() and guard < 14:
		guard += 1
		await _press("召喚五次")
		await _wait(0.1)
		if s.results.size() > 1:
			await _press("全部跳過")
			await _wait(0.3)
			await _press("回到大廳")
		else:
			await _click(_empty())
			await _click(_empty())
		await _wait(1.0)
	_ok(Profile.heroes_missing().is_empty() and s.one_btn.disabled and s.multi_btn.disabled and "到齊" in s.pity_label.text, "到齊之後不能再抽")
	await _press("← 返回")
	await _wait(0.6)
	_ok(main.screen_name == "menu", "返回主選單")


func _reset() -> void:
	await _press("設定")
	await _wait(0.6)
	await _press("重設存檔")
	await _press("重設")
	await _wait(0.6)
	_ok(main.screen_name == "starter" and Profile.needs_starter() and Profile.data["heroes"].is_empty(), "重設之後重新選牌組")
