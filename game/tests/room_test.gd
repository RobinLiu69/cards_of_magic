extends SceneTree
## 房號編碼與尋找房間：godot --headless --path game -s tests/room_test.gd
const RoomCode := preload("res://scripts/net/room_code.gd")
const Discovery := preload("res://scripts/net/discovery.gd")
var fails := 0
const MINE := ["aaaa", "bbbb"]           # 這台電腦上可能還有別的房間，只看測試自己開的


func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
	print("%s %s" % ["PASS" if ok else "FAIL", what])


func mine(d) -> Array:
	return d.list().filter(func(r): return r["id"] in MINE)


func _init() -> void:
	await process_frame
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var bad := 0
	var missed := 0
	var typos := 0
	for i in 3000:
		var ip := "%d.%d.%d.%d" % [rng.randi_range(0, 255), rng.randi_range(0, 255), rng.randi_range(0, 255), rng.randi_range(0, 255)]
		var port := 24680 if i % 2 == 0 else rng.randi_range(1024, 65535)
		var code := RoomCode.encode(ip, port)
		var d := RoomCode.decode(code.to_lower().replace("-", " " if i % 3 == 0 else ""))
		if d.get("ip") != ip or d.get("port") != port:
			bad += 1
		var s := RoomCode.normalize(code)
		var k := rng.randi_range(0, s.length() - 1)
		var c := RoomCode.ALPHABET[rng.randi_range(0, 31)]
		if c != s[k]:
			typos += 1
			if not RoomCode.decode(s.substr(0, k) + c + s.substr(k + 1)).is_empty():
				missed += 1
	check(bad == 0, "3000 組位址與連接埠來回轉換都一樣")
	check(missed < typos * 0.02, "打錯一個字幾乎都會被發現（%d 次漏掉 %d 次）" % [typos, missed])
	check(RoomCode.encode("192.168.1.23", 24680).length() == 9 and RoomCode.encode("192.168.1.23", 25000).length() == 14, "預設連接埠 8 個字，其他 12 個字：%s、%s" % [RoomCode.encode("192.168.1.23", 24680), RoomCode.encode("192.168.1.23", 25000)])
	for t in ["", "abc", "192.168.1.5", "localhost", "ＡＢＣＤ-ＥＦＧＨ", "!!!!-!!!!", "0000-0000-0000-0000"]:
		check(RoomCode.decode(t).is_empty(), "不是房號：「%s」" % t)
	check(RoomCode.encode("fe80::1", 24680) == "" and RoomCode.encode("1.2.3.999", 24680) == "", "不合法的位址不產生房號")

	var host = Discovery.new()
	var host2 = Discovery.new()
	var seeker = Discovery.new()
	var seeker2 = Discovery.new()
	for n in [host, host2, seeker, seeker2]:
		root.add_child(n)
	var info := {"id": "aaaa", "name": "小明", "port": 24680, "taken": 1, "seats": 3, "playing": false, "hash": "h"}
	check(host.announce(func(): return info.duplicate()), "主機開始回應")
	check(host2.announce(func(): return {"id": "bbbb", "name": "小華\n第二行", "port": 24999, "taken": 9, "seats": 2, "playing": true, "hash": "h"}), "同一台電腦可以有第二個主機")
	seeker.search()
	seeker2.search()
	await create_timer(1.0).timeout
	var l: Array = mine(seeker)
	check(l.size() == 2 and mine(seeker2).size() == 2, "兩個人同時找，都看到兩個房間（%d、%d）" % [l.size(), mine(seeker2).size()])
	check(l.any(func(r): return r["name"] == "小明" and r["port"] == 24680 and r["taken"] == 1 and r["seats"] == 3 and not r["playing"]), "房間資訊正確")
	check(l.any(func(r): return r["name"] == "小華 第二行" and r["taken"] == 2 and r["playing"]), "奇怪的欄位被整理過")
	info["taken"] = 2
	await create_timer(1.8).timeout
	check(mine(seeker).any(func(r): return r["name"] == "小明" and r["taken"] == 2), "人數改變會更新")
	host.quiet()
	await create_timer(5.6).timeout
	check(mine(seeker).size() == 1, "關掉的房間會消失")
	for junk in ["", "x", "{", "[]", "{}", '{"tag":"cards-of-magic!1"}', '{"tag":"cards-of-magic!1","port":"a","taken":1,"seats":2}', '{"tag":"cards-of-magic!1","port":80,"taken":1,"seats":2}', '{"tag":"cards-of-magic!1","port":1e99,"taken":1,"seats":2}', '{"tag":"cards-of-magic!1","port":25000,"taken":null,"seats":[]}']:
		check(seeker._clean(junk, "1.2.3.4").is_empty(), "亂七八糟的回覆被丟掉：%s" % junk)
	seeker.search(host)
	seeker.stop_search(host2)
	check(seeker.searching, "舊畫面離開時不會關掉新畫面的搜尋")
	seeker.stop_search(host)
	check(mine(seeker).is_empty() and not seeker.searching, "停止尋找後清空")
	print("ROOM TEST %s（失敗 %d）" % ["OK" if fails == 0 else "FAILED", fails])
	quit(0 if fails == 0 else 1)
