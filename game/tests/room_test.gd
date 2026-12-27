extends SceneTree
## 房號編碼與尋找房間：godot --headless --path game -s tests/room_test.gd
const RoomCode := preload("res://scripts/net/room_code.gd")
const Discovery := preload("res://scripts/net/discovery.gd")
const Guard := preload("res://scripts/net/guard.gd")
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
		var code := RoomCode.encode(ip, port, RoomCode.new_pass())
		var d := RoomCode.decode(code.to_lower().replace("-", " " if i % 3 == 0 else ""))
		var s := RoomCode.normalize(code)
		if d.get("ip") != ip or d.get("port") != port or d.get("pass") != s.right(4):
			bad += 1
		var k := rng.randi_range(0, s.length() - 1)
		var c := RoomCode.ALPHABET[rng.randi_range(0, 31)]
		if c != s[k]:
			typos += 1
			if not RoomCode.decode(s.substr(0, k) + c + s.substr(k + 1)).is_empty():
				missed += 1
	check(bad == 0, "3000 組位址、連接埠與通行碼來回轉換都一樣")
	check(missed < typos * 0.02, "打錯一個字幾乎都會被發現（%d 次漏掉 %d 次）" % [typos, missed])
	var short := RoomCode.encode("192.168.1.23", 24680, "7KQ2")
	var long := RoomCode.encode("192.168.1.23", 25000, "7KQ2")
	check(short.length() == 14 and long.length() == 19 and short.ends_with("-7KQ2") and long.ends_with("-7KQ2"), "預設連接埠 12 個字，其他 16 個字，通行碼在最後：%s、%s" % [short, long])
	check(RoomCode.decode(short.left(9)).is_empty() and RoomCode.looks_like(short.left(9)), "漏了通行碼不能加入，會提示房號不對")
	var seen := {}
	for i in 500:
		seen[RoomCode.new_pass()] = true
	check(seen.size() > 495 and seen.keys().all(func(p): return RoomCode.is_pass(p)), "通行碼每次都不同（500 組有 %d 種）" % seen.size())
	for t in ["", "abc", "192.168.1.5", "localhost", "ＡＢＣＤ-ＥＦＧＨ", "!!!!-!!!!", "0000-0000-0000-0000"]:
		check(RoomCode.decode(t).is_empty(), "不是房號：「%s」" % t)
	check(RoomCode.encode("fe80::1", 24680, "AAAA") == "" and RoomCode.encode("1.2.3.999", 24680, "AAAA") == "" and RoomCode.encode("1.2.3.4", 24680, "") == "", "不合法的位址、沒有通行碼都不產生房號")
	_guard_tests()

	var host = Discovery.new()
	var host2 = Discovery.new()
	var seeker = Discovery.new()
	var seeker2 = Discovery.new()
	for n in [host, host2, seeker, seeker2]:
		root.add_child(n)
	var info := {"id": "aaaa", "name": "小明", "port": 24680, "taken": 1, "seats": 3, "playing": false, "hash": "h", "pass": "7KQ2"}
	check(host.announce(func(): return info.duplicate()), "主機開始回應")
	check(host2.announce(func(): return {"id": "bbbb", "name": "小華\n第二行", "port": 24999, "taken": 9, "seats": 2, "playing": true, "hash": "h", "pass": "壞掉的"}), "同一台電腦可以有第二個主機")
	seeker.search()
	seeker2.search()
	await create_timer(1.0).timeout
	var l: Array = mine(seeker)
	check(l.size() == 2 and mine(seeker2).size() == 2, "兩個人同時找，都看到兩個房間（%d、%d）" % [l.size(), mine(seeker2).size()])
	check(l.any(func(r): return r["name"] == "小明" and r["port"] == 24680 and r["taken"] == 1 and r["seats"] == 3 and not r["playing"] and r["pass"] == "7KQ2"), "房間資訊正確，附上通行碼")
	check(l.any(func(r): return r["name"] == "小華 第二行" and r["taken"] == 2 and r["playing"] and r["pass"] == ""), "奇怪的欄位被整理過")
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


## 主機的門口：報到期限、名額、猜通行碼、洗版、位址判斷
func _guard_tests() -> void:
	var g = Guard.new()
	var kept := 0
	for i in 10:
		if g.arrive(100 + i, "8.8.4.4", 0.0):
			kept += 1
	check(kept == Guard.WAITING_PER_IP, "同一個位址最多 %d 個沒報到的連線（留下 %d）" % [Guard.WAITING_PER_IP, kept])
	check(g.arrive(200, "8.8.8.8", 0.0), "別的位址還進得來")
	check(g.checked(100) == "8.8.4.4" and g.checked(100) == "", "報到只有一次機會")
	check(g.arrive(300, "8.8.4.4", 1.0), "有人報到後，同一個位址又能連")
	check(g.overdue(5.0).is_empty() and g.overdue(6.5).size() == 4 and g.overdue(99.0).size() == 5, "超過 %d 秒沒報到就請出去" % int(Guard.HELLO_WITHIN))
	var many = Guard.new()
	for i in 40:
		many.arrive(500 + i, "9.9.%d.1" % i, 0.0)
	check(many.crowd().size() == 40 - Guard.WAITING_MAX and many.crowd()[0] == 500 and not 539 in many.crowd(), "等待的人太多時，先請走等最久的")
	for i in Guard.TRIES - 1:
		g.miss("1.1.1.1", 10.0)
	check(not g.locked("1.1.1.1", 10.0), "通行碼錯 %d 次還可以再試" % (Guard.TRIES - 1))
	g.miss("1.1.1.1", 10.0)
	check(g.locked("1.1.1.1", 60.0) and not g.locked("2.2.2.2", 60.0) and not g.locked("1.1.1.1", 71.0), "錯 %d 次鎖一分鐘，只鎖那個位址" % Guard.TRIES)
	g.miss("3.3.3.3", 200.0)
	check(g.misses.keys() == ["3.3.3.3"], "過期的紀錄會清掉")
	var ok := 0
	for i in 1000:
		if g.allow(7, 20.0):
			ok += 1
	check(ok == int(Guard.BURST) and g.flooding(7), "一瞬間 1000 則只收 %d 則，並判定洗版" % ok)
	ok = 0
	for i in 600:                                    # 每秒 20 則連續 30 秒，正常玩家不會更快
		if g.allow(8, 20.0 + i * 0.05):
			ok += 1
	check(ok == 600 and not g.flooding(8), "正常速度一則都不會漏")
	ok = 0
	for i in 60:
		if g.allow(9, 20.0 + i * 0.1, true):
			ok += 1
	check(ok >= 10 and ok <= 13, "聊天連續洗版只收得到幾則（6 秒 60 則收 %d 則）" % ok)
	g.gone(7)
	check(not g.flooding(7), "離開後紀錄清掉")
	for a in ["192.168.1.5", "10.0.0.2", "172.16.0.1", "172.31.9.9", "100.64.0.1", "100.127.3.4", "127.0.0.1", "169.254.3.3"]:
		check(Guard.is_private_v4(a), "區網位址：%s" % a)
	for a in ["8.8.8.8", "172.32.0.1", "172.15.0.1", "100.63.0.1", "100.128.0.1", "192.169.1.1", "abc", ""]:
		check(not Guard.is_private_v4(a), "不是區網位址：「%s」" % a)
	for a in ["2001:db8::1", "2001:0db8:0:0:0:0:0:1", "2400:cb00::5", "0:0:0:5:0:0:0:1"]:
		check(Guard.is_public_v6(a) and not g.arrive(900, a, 0.0) and not Guard.is_nearby(a, []), "不接受外網的 IPv6：%s" % a)
	for a in ["::1", "0:0:0:0:0:0:0:1", "fe80::1%eth0", "febf::1", "fd7a:115c:a1e0::1", "::ffff:8.8.8.8", "8.8.8.8", "localhost"]:
		check(not Guard.is_public_v6(a), "不算外網的 IPv6：%s" % a)
	check(Guard.is_nearby("192.168.9.9", []) and Guard.is_nearby("140.112.5.9", ["140.112.5.20"]) and Guard.is_nearby("fe80::1", []) and Guard.is_nearby("::ffff:10.0.0.3", []), "同一個區網的人會收到回答")
	check(not Guard.is_nearby("140.112.6.9", ["140.112.5.20"]) and not Guard.is_nearby("8.8.8.8", ["192.168.1.2"]) and not Guard.is_nearby("::ffff:8.8.8.8", []) and not Guard.is_nearby("", ["1.2.3.4"]), "外面的人問房間不會收到回答")
