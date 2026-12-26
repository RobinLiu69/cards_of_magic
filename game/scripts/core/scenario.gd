extends RefCounted
## 劇情對戰：固定的開場、照劇本出牌的順序、過場段落與目標。一般對戰不會用到（engine.scenario 為 null）。
## 資料在 data/story.json 的 battles：
##   first   先手座位
##   seats   每席 {hand, draws（由上往下）, board, energy（開場已棄置的奧術能量）, script（要先照順序打出的牌）,
##                 targets（"summons" 或 "hero"：只能選對面的召喚物／英雄）, counter（有亂魔就一定用）、
##                 recycle（false：牌庫用完不洗回棄牌）}
##   dodge   {unit}：劇本第一張法術打不中這種召喚物
##   beats   過場段落的時機：{"played": n} 打出 n 張劇本牌之後，或 {"goal": true} 達成目標時
##   goal    {"slay": 召喚物 id} 清掉對面的那種召喚物、{"hurt": n} 讓對面英雄損失 n 點血、{"script": true} 劇本牌打完

var E
var data := {}
var played := 0            # 已經打出的劇本牌
var beat := 0              # 下一個要播的段落


func _init(engine, d: Dictionary) -> void:
	E = engine
	data = d


func seat_data(seat: int) -> Dictionary:
	return data["seats"][seat]


## 代替一般的洗牌、起手與先攻
func begin() -> void:
	for p in E.players:
		var s := seat_data(p.seat)
		for id in s.get("hand", []):
			var c = E.new_card(str(id), p.seat)
			c.zone = "hand"
			p.hand.append(c)
		var draws: Array = s.get("draws", []).duplicate()
		draws.reverse()                       # 牌庫從尾端抽
		for id in draws:
			var c = E.new_card(str(id), p.seat)
			c.zone = "deck"
			p.deck.append(c)
		for id in s.get("board", []):
			var c = E.new_card(str(id), p.seat)
			c.zone = "board"
			c.summoned_turn = 0
			p.board.append(c)
	E.current = int(data.get("first", 0))
	E.first_seat = E.current


## 還沒照順序打完的劇本牌
func script_left(seat: int) -> Array:
	return (seat_data(seat).get("script", []) as Array).slice(played)


func on_turn(p) -> void:
	if not script_left(p.seat).is_empty():
		p.energy_discarded = maxi(p.energy_discarded, int(seat_data(p.seat).get("energy", 0)))


## 劇本牌打完之前，只能出下一張
func limit(p, legal: Dictionary) -> void:
	var left := script_left(p.seat)
	if left.is_empty():
		return
	legal["play"] = legal["play"].filter(func(uid): return E.units[uid].id == str(left[0]))


func targets(seat: int, cands: Array) -> Array:
	var kind := str(seat_data(seat).get("targets", ""))
	if kind == "":
		return cands
	var out := cands.filter(func(u): return u.owner != seat and u.is_hero == (kind == "hero"))
	return cands if out.is_empty() else out


func dodges(target, kind: String) -> bool:
	return kind == "spell" and played == 0 and target.id == str(data.get("dodge", {}).get("unit", ""))


func counters(seat: int) -> bool:
	return bool(seat_data(seat).get("counter", false))


func recycles(seat: int) -> bool:
	return bool(seat_data(seat).get("recycle", true))


func on_played(seat: int, id: String) -> void:
	var left := script_left(seat)
	if not left.is_empty() and str(left[0]) == id:
		played += 1


func goal_met() -> bool:
	var g: Dictionary = data.get("goal", {})
	var foe = E.players[1]
	if g.has("slay"):
		return not foe.board.any(func(u): return u.id == str(g["slay"]))
	if g.has("hurt"):
		return foe.hero.hp <= foe.hero.max_hp - int(g["hurt"])
	if g.has("script"):
		return script_left(0).is_empty()
	return false


## 每個動作之後：播該播的段落，達成目標就收尾
func check() -> void:
	if E.game_over:
		return
	var done := goal_met()
	var beats: Array = data.get("beats", [])
	while beat < beats.size():
		var b: Dictionary = beats[beat]
		if not (done or (b.has("played") and played >= int(b["played"]))):
			break
		E.emit_ev({"t": "story", "beat": beat})
		beat += 1
	if done:
		E._finish(E.players[0].team if bool(data.get("win", true)) else -1, "story")
