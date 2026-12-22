extends RefCounted
## 魔法卡牌對戰：規則引擎（主機權威）。
##
## - 以協程向各座位的控制器詢問決策（`await ask(seat, req)`）。AI 會同步回答，
##   所以全由 AI 對戰時整局會一路跑完，方便無頭模擬測試。
## - 所有變化以事件（Dictionary）送出；每個動作結束時送出 "sync" 標記，
##   由對戰執行器換成各視角過濾後的快照（隱藏他人手牌）。
## - 規則與判定細節見 docs/rules.md。

signal flushed(batch: Array)

const EffectsScript := preload("res://scripts/core/effects.gd")

const MAX_HP := 20
const MAX_BOARD := 5
const HAND_LIMIT := 10
const OPENING_HAND := 3
const DRAW_PER_TURN := 2
const TURN_CAP := 240
const MAX_ACTIONS_PER_TURN := 150
const PLAGUE_CAP := 999            # 避免僵局時層數無限翻倍

const TAUNT := ["clay_spirit_king", "wraith", "light_aegis", "arcane_dog", "arcane_jackal", "arcane_bear", "filth_pig"]
const CHARGE := ["underworld_king", "arcane_pig", "arcane_bison", "plague_rat"]
const SPIRIT_ELEMENT := {
	"fire_spirit": "fire", "water_spirit": "water", "wood_spirit": "wood",
	"wind_spirit": "wind", "earth_spirit": "earth",
}
const ENERGY_COST := {"arcane_jackal": 1, "arcane_pig": 1, "arcane_bear": 2, "arcane_bison": 2, "arcane_stag": 2}
const DEVICE_USES := {
	"flame_totem": 3, "stream_totem": 3, "moss_totem": 3, "hurricane_totem": 3, "rockslide_totem": 3,
	"doom_necklace": 3, "arcane_battery": 3, "old_tome": 3, "arcane_gun": 3,
	"quack_luggage": 3, "terminal_care": 3, "gas_device": 3,
}
const HEAL_SPELLS := ["heal", "hope", "manna", "absorb"]
const RESCUE_AMOUNT := {"heal": 5, "hope": 2, "manna": 3, "absorb": 3}


class Card extends RefCounted:
	var uid := 0
	var id := ""
	var owner := -1
	var is_hero := false
	var zone := ""
	var max_hp := 0
	var hp := 0
	var atk := 0
	var shield := 0
	var summoned_turn := -100
	var attacks_made := 0
	var charge := false
	var temps: Array = []
	var ability_turn := -100
	var uses_left := -1
	var used_turn := -100
	var stored = null
	var reversal := false
	var doomed := false
	var last_src := -1
	var last_tag := ""


class Player extends RefCounted:
	var seat := 0
	var name := ""
	var hero_id := ""
	var faction := ""
	var hero = null
	var alive := true
	var plague := 0
	var hand: Array = []
	var deck: Array = []
	var discard: Array = []
	var sacrificed: Array = []
	var board: Array = []
	var devices: Array = []
	var quests: Array = []
	var turns_taken := 0
	var spells_played := 0
	var arcane_played := 0
	var ernest_draws := 0
	var energy_discarded := 0
	var mule_done := false
	var bell_used := false
	var double_next := false
	var battery := 0
	var bison_charge := false
	var sword_dmg := 1
	var sword_shield := 1
	var disciple_uses := 0
	var heal_count := 0
	var hero_heal_count := 0
	var barrier := false
	var spread_fear := false
	var dora_turns := 0
	var end_turn_flag := false
	var stats := {"damage": 0, "healed": 0, "summoned": 0, "spells": 0, "kills": 0}


var db
var rng := RandomNumberGenerator.new()
var fx
var players: Array = []
var units := {}
var next_uid := 1
var current := 0
var first_seat := 0
var turn_number := 0
var round_number := 0
var direction := 1
var game_over := false
var winner := -1
var turn_jump := -1
var elimination_order: Array = []
var pending: Array = []
var controllers := {}
var req_counter := 0
var conceded: Array = []


# ---------------------------------------------------------------- 建立

## config = {"seed": int, "players": [{"name", "hero", "deck": [card ids]}]}
func setup(card_db, config: Dictionary) -> void:
	db = card_db
	rng.seed = int(config.get("seed", randi()))
	fx = EffectsScript.new(self)
	var plist: Array = config["players"]
	for i in plist.size():
		var pc: Dictionary = plist[i]
		var p := Player.new()
		p.seat = i
		p.name = str(pc.get("name", "玩家%d" % (i + 1)))
		p.hero_id = str(pc["hero"])
		p.faction = str(db.heroes[p.hero_id].get("faction", ""))
		var h := new_card(p.hero_id, i)
		h.is_hero = true
		h.zone = "hero"
		h.max_hp = MAX_HP
		h.hp = MAX_HP
		p.hero = h
		for cid in pc["deck"]:
			var c := new_card(str(cid), i)
			c.zone = "deck"
			p.deck.append(c)
		players.append(p)


func set_controller(seat: int, ctl) -> void:
	controllers[seat] = ctl


func new_card(cid: String, owner: int) -> Card:
	var c := Card.new()
	c.uid = next_uid
	next_uid += 1
	c.id = cid
	c.owner = owner
	reset_card(c)
	units[c.uid] = c
	return c


func cdef(id: String) -> Dictionary:
	return db.card(id)


func cname(id: String) -> String:
	return db.card_name(id)


func ctype(c) -> String:
	return str(cdef(c.id).get("type", ""))


# ---------------------------------------------------------------- 事件

func emit_ev(ev: Dictionary) -> void:
	pending.append(ev)


func note(text: String) -> void:
	emit_ev({"t": "log", "text": text})


func flush() -> void:
	if pending.is_empty():
		return
	var batch := pending
	pending = []
	flushed.emit(batch)


func sync() -> void:
	emit_ev({"t": "sync"})
	flush()


# ---------------------------------------------------------------- 詢問

func ask(seat: int, req: Dictionary):
	req_counter += 1
	req["id"] = req_counter
	req["seat"] = seat
	sync()
	var ctl = controllers.get(seat)
	var ans = null
	if ctl != null and not (seat in conceded):
		ans = await ctl.decide(self, req)
	return sanitize(req, ans)


## 投降：該玩家之後的決策都自動略過，並在下一次死亡檢查時淘汰
func concede(seat: int) -> void:
	if seat < 0 or seat >= players.size() or seat in conceded or not players[seat].alive or game_over:
		return
	conceded.append(seat)
	note("%s 投降了" % players[seat].name)


func sanitize(req: Dictionary, ans):
	var cancellable: bool = req.get("cancellable", false)
	match str(req.get("kind", "")):
		"action":
			if typeof(ans) == TYPE_DICTIONARY and is_legal(req["legal"], ans):
				return ans
			return {"type": "end_turn"}
		"unit":
			var ts: Array = req.get("targets", [])
			if _is_num(ans):
				var v := int(ans)
				if v in ts:
					return v
				if v < 0 and cancellable:
					return -1
			if cancellable or ts.is_empty():
				return -1
			return ts[0]
		"player":
			var ss: Array = req.get("seats", [])
			if _is_num(ans):
				var v := int(ans)
				if v in ss:
					return v
				if v < 0 and cancellable:
					return -1
			if cancellable or ss.is_empty():
				return -1
			return ss[0]
		"option":
			var n: int = req.get("options", []).size()
			if _is_num(ans):
				var v := int(ans)
				if v >= 0 and v < n:
					return v
				if v < 0 and cancellable:
					return -1
			return -1 if cancellable else 0
		"number":
			var v := int(ans) if _is_num(ans) else int(req.get("min", 0))
			return clampi(v, int(req.get("min", 0)), int(req.get("max", 0)))
		"cards":
			var valid := []
			for ci in req.get("cards", []):
				valid.append(int(ci["uid"]))
			var mn := int(req.get("min", 0))
			var mx := int(req.get("max", 1))
			if typeof(ans) == TYPE_ARRAY:
				var out := []
				for v in ans:
					if _is_num(v) and int(v) in valid and not (int(v) in out):
						out.append(int(v))
				if out.size() >= mn and out.size() <= mx:
					return out
			if ans == null and cancellable:
				return null
			return valid.slice(0, mn)
		"distribute":
			var ts: Array = req.get("targets", [])
			var total := int(req.get("total", 0))
			if typeof(ans) == TYPE_ARRAY and ans.size() == total:
				var ok := true
				for v in ans:
					if not (_is_num(v) and int(v) in ts):
						ok = false
				if ok:
					var out := []
					for v in ans:
						out.append(int(v))
					return out
			if ans == null and cancellable:
				return null
			var out2 := []
			if not ts.is_empty():
				for i in total:
					out2.append(ts[0])
			return out2
		"yesno":
			return ans if typeof(ans) == TYPE_BOOL else (_is_num(ans) and int(ans) != 0)
		"rps":
			return clampi(int(ans) if _is_num(ans) else 0, 0, 2)
	return ans


func _is_num(v) -> bool:
	return typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT


func is_legal(legal: Dictionary, a: Dictionary) -> bool:
	match str(a.get("type", "")):
		"end_turn":
			return true
		"play":
			return _is_num(a.get("uid")) and int(a["uid"]) in legal["play"]
		"attack":
			if not (_is_num(a.get("attacker")) and _is_num(a.get("target"))):
				return false
			var at := int(a["attacker"])
			return legal["attack"].has(at) and int(a["target"]) in legal["attack"][at]
		"device":
			return _is_num(a.get("uid")) and int(a["uid"]) in legal["device"]
		"ability":
			return _is_num(a.get("uid")) and int(a["uid"]) in legal["ability"]
		"hero_power":
			return bool(legal["hero_power"])
		"revive":
			return _is_num(a.get("uid")) and int(a["uid"]) in legal["revive"]
	return false


## 回傳 Card 或 null
func choose_unit(seat: int, cands: Array, prompt: String, cancellable: bool, intent: String, amount := 0, extra := {}):
	if cands.is_empty():
		return null
	var ids := []
	for c in cands:
		ids.append(c.uid)
	var req := {"kind": "unit", "targets": ids, "prompt": prompt, "cancellable": cancellable, "intent": intent, "amount": amount}
	req.merge(extra)
	var ans = await ask(seat, req)
	if int(ans) < 0:
		return null
	return units.get(int(ans))


## 回傳座位或 -1
func choose_player(seat: int, seats: Array, prompt: String, cancellable: bool, intent: String, amount := 0) -> int:
	if seats.is_empty():
		return -1
	var ans = await ask(seat, {"kind": "player", "seats": seats, "prompt": prompt, "cancellable": cancellable, "intent": intent, "amount": amount})
	return int(ans)


func choose_option(seat: int, options: Array, prompt: String, cancellable: bool, intent: String, extra := {}) -> int:
	var req := {"kind": "option", "options": options, "prompt": prompt, "cancellable": cancellable, "intent": intent}
	req.merge(extra)
	var ans = await ask(seat, req)
	return int(ans)


func choose_number(seat: int, mn: int, mx: int, prompt: String, intent: String) -> int:
	if mx <= mn:
		return mn
	var ans = await ask(seat, {"kind": "number", "min": mn, "max": mx, "prompt": prompt, "intent": intent})
	return int(ans)


## 回傳 Card 陣列；可取消時取消回傳 null
func choose_cards(seat: int, cards: Array, mn: int, mx: int, prompt: String, cancellable: bool, intent: String, extra := {}):
	mx = mini(mx, cards.size())
	mn = mini(mn, mx)
	if cards.is_empty() or mx <= 0:
		return []
	var infos := []
	for c in cards:
		infos.append(card_info(c))
	var req := {"kind": "cards", "cards": infos, "min": mn, "max": mx, "prompt": prompt, "cancellable": cancellable, "intent": intent}
	req.merge(extra)
	var ans = await ask(seat, req)
	if ans == null:
		return null
	var out := []
	for uid in ans:
		out.append(units[int(uid)])
	return out


## 分配 total 次（可重複目標）；回傳 Card 陣列；可取消時取消回傳 null
func distribute(seat: int, cands: Array, total: int, prompt: String, intent: String, cancellable := false):
	if cands.is_empty() or total <= 0:
		return []
	var ids := []
	for c in cands:
		ids.append(c.uid)
	var ans = await ask(seat, {"kind": "distribute", "targets": ids, "total": total, "prompt": prompt, "intent": intent, "cancellable": cancellable})
	if ans == null:
		return null
	var out := []
	for uid in ans:
		out.append(units[int(uid)])
	return out


func ask_yesno(seat: int, prompt: String, intent: String, extra := {}) -> bool:
	var req := {"kind": "yesno", "prompt": prompt, "intent": intent}
	req.merge(extra)
	var ans = await ask(seat, req)
	return bool(ans)


# ---------------------------------------------------------------- 查詢

func alive_players() -> Array:
	return players.filter(func(p): return p.alive)


func alive_seats() -> Array:
	var out := []
	for p in players:
		if p.alive:
			out.append(p.seat)
	return out


func other_alive_seats(seat: int) -> Array:
	return alive_seats().filter(func(s): return s != seat)


func next_alive(seat: int, dir := 1):
	var n := players.size()
	for i in range(1, n + 1):
		var s := posmod(seat + dir * i, n)
		if players[s].alive:
			return s
	return seat


func plague_target(p: Player):
	var s = next_alive(p.seat, direction)
	if s == p.seat:
		return null
	return players[s]


func hero_of(seat: int) -> Card:
	return players[seat].hero


func units_of(p: Player) -> Array:
	if not p.alive:
		return []
	return [p.hero] + p.board


func all_units() -> Array:
	var out := []
	for p in players:
		if p.alive:
			out.append(p.hero)
			out.append_array(p.board)
	return out


func all_summons() -> Array:
	var out := []
	for p in players:
		if p.alive:
			out.append_array(p.board)
	return out


func all_devices() -> Array:
	var out := []
	for p in players:
		if p.alive:
			out.append_array(p.devices)
	return out


func on_field(u) -> bool:
	if u == null:
		return false
	if u.is_hero:
		return players[u.owner].alive
	return u.zone == "board"


func has_device(p: Player, id: String) -> bool:
	for d in p.devices:
		if d.id == id:
			return true
	return false


func count_board(p: Player, id: String) -> int:
	var n := 0
	for u in p.board:
		if u.id == id:
			n += 1
	return n


func count_spirits(p: Player) -> int:
	var n := 0
	for u in p.board:
		if SPIRIT_ELEMENT.has(u.id) or u.id == "spirit_amalgam":
			n += 1
	return n


func spirits_for(p: Player, element: String) -> Array:
	return p.board.filter(func(u): return SPIRIT_ELEMENT.get(u.id, "") == element or u.id == "spirit_amalgam")


func sac_total() -> int:
	var n := 0
	for p in players:
		n += p.sacrificed.size()
	return n


func plague_total() -> int:
	var n := 0
	for p in players:
		if p.alive:
			n += p.plague
	return n


func ubuntu_active() -> bool:
	for p in players:
		if p.alive and p.hero_id == "ubuntu":
			return true
	return false


func has_temp(u: Card, k: String) -> bool:
	for t in u.temps:
		if t["k"] == k:
			return true
	return false


func add_temp(u: Card, k: String, until: int) -> void:
	u.temps.append({"k": k, "until": until})


func has_taunt(u: Card) -> bool:
	if has_temp(u, "no_taunt"):
		return false
	return (u.id in TAUNT and not u.is_hero) or has_temp(u, "taunt")


func has_charge(u: Card) -> bool:
	if u.charge or u.id in CHARGE:
		return true
	return u.id == "stray_cat" and plague_total() > 10


func eff_atk(u: Card) -> int:
	if u.is_hero:
		return 0
	var a := u.atk
	match u.id:
		"clay_spirit_king":
			a += count_spirits(players[u.owner])
		"imp":
			a += mini(sac_total(), 8)
		"stray_cat":
			a += mini(plague_total(), 10)
	return maxi(a, 0)


func eff_hp(u: Card) -> int:
	if not u.is_hero and u.id == "light_aegis":
		return u.hp + players[u.owner].hero.shield
	return u.hp


func eff_max_hp(u: Card) -> int:
	if not u.is_hero and u.id == "light_aegis":
		return u.max_hp + players[u.owner].hero.shield
	return u.max_hp


func can_heal_unit(u: Card) -> bool:
	var p: Player = players[u.owner]
	return p.plague <= 0 or has_device(p, "crow_doctor_mask")


func energy_in_hand(p: Player) -> int:
	var n := 0
	for c in p.hand:
		if c.id == "arcane_energy":
			n += 1
	return n


func energy_available(p: Player) -> int:
	return energy_in_hand(p) + p.battery


# ---------------------------------------------------------------- 主迴圈

func run() -> void:
	await pregame()
	while not game_over:
		await take_turn(current)
		if game_over:
			break
		if turn_jump >= 0 and players[turn_jump].alive:
			current = turn_jump
		else:
			current = next_alive(current, 1)
		turn_jump = -1
		if turn_number >= TURN_CAP:
			finish_by_cap()
	sync()


func pregame() -> void:
	for p in players:
		shuffle_cards(p.deck)
	var plist := []
	for p in players:
		plist.append({"seat": p.seat, "name": p.name, "hero": p.hero_id, "faction": p.faction})
	emit_ev({"t": "start", "players": plist})
	for p in players:
		if p.faction == "holy":
			var s := new_card("holy_sword", p.seat)
			s.zone = "device"
			p.devices.append(s)
		draw(p, OPENING_HAND)
	for p in players:
		var qs: Array = p.deck.filter(func(c): return ctype(c) == "quest")
		for q in qs:
			await place_quest(p, q)
	current = rng.randi_range(0, players.size() - 1)
	first_seat = current
	note("由 %s 先攻" % players[current].name)
	sync()


func take_turn(seat: int) -> void:
	var p: Player = players[seat]
	if seat in conceded and p.alive:
		eliminate(p)
	if not p.alive or game_over:
		return
	turn_number += 1
	if seat == first_seat or round_number == 0:
		round_number += 1
	p.turns_taken += 1
	begin_turn_reset(p)
	emit_ev({"t": "turn", "seat": seat, "turn": turn_number, "round": round_number})
	note("—— %s 的回合（第 %d 輪）——" % [p.name, round_number])
	sync()
	await start_phase(p)
	await check_deaths()
	sync()
	var n := 0
	while n < MAX_ACTIONS_PER_TURN:
		n += 1
		if game_over or not p.alive or turn_jump >= 0:
			return
		if p.end_turn_flag:
			break
		var legal := legal_actions(p)
		var act = await ask(seat, {"kind": "action", "legal": legal, "prompt": "你的回合"})
		if str(act.get("type", "")) == "end_turn":
			break
		await perform(p, act)
		await check_deaths()
		sync()
	if game_over or not p.alive or turn_jump >= 0:
		return
	await end_phase(p)
	await check_deaths()
	emit_ev({"t": "turn_end", "seat": seat})
	sync()


func begin_turn_reset(p: Player) -> void:
	for q in players:
		for u in units_of(q):
			u.temps = u.temps.filter(func(t): return t["until"] != p.seat)
	p.barrier = false
	p.spread_fear = false
	p.spells_played = 0
	p.arcane_played = 0
	p.ernest_draws = 0
	p.energy_discarded = 0
	p.mule_done = false
	p.bell_used = false
	p.double_next = false
	p.end_turn_flag = false
	for u in p.board:
		u.attacks_made = 0


func start_phase(p: Player) -> void:
	var drawn := draw(p, DRAW_PER_TURN)
	if p.hero_id == "rhine_maxwell":
		for c in drawn:
			if c.id == "arcane_energy":
				note("萊茵：抽到奧術能量，再抽一張")
				emit_ev({"t": "hero_power", "seat": p.seat, "hero": p.hero_id})
				draw(p, 1)
				break
	var ws := count_board(p, "water_spirit")
	if ws > 0:
		note("水精靈：額外抽 %d 張" % ws)
		draw(p, ws)
	var wd := count_board(p, "wood_spirit")
	for i in wd:
		emit_ev({"t": "fx", "kind": "wood_spirit", "seat": p.seat, "targets": units_of(p).map(func(u): return u.uid)})
		for u in units_of(p):
			heal(p.seat, u, 2)
	if p.hero_id == "dora" and p.dora_turns < 3:
		p.dora_turns += 1
		emit_ev({"t": "hero_power", "seat": p.seat, "hero": p.hero_id})
		note("朵拉：多抽一張牌，並分配兩層瘟疫（%d/3）" % p.dora_turns)
		draw(p, 1)
		for i in 2:
			var s := await choose_player(p.seat, alive_seats(), "朵拉：選擇要施加 1 層瘟疫的玩家（第 %d/2 層）" % (i + 1), false, "plague_add", 1)
			if s >= 0:
				add_plague(players[s], 1, p.seat)
	if p.plague > 0 and p.alive:
		var n := await choose_number(p.seat, 0, p.plague,
			"瘟疫：選擇傳遞的層數（自身所有單位損失等量血量，並傳給%s方玩家）" % ("右" if direction == 1 else "左"), "plague_pass")
		if n > 0:
			await resolve_plague(p, n, true)


func end_phase(p: Player) -> void:
	for u in p.board.duplicate():
		if u.id == "arcane_stag" and u.zone == "board" and p.energy_discarded > 0:
			var picks = await distribute(p.seat, all_units(), p.energy_discarded,
				"奧術雄鹿：分配 %d 點傷害" % p.energy_discarded, "damage")
			emit_ev({"t": "fx", "kind": "arcane_stag", "seat": p.seat, "src": u.uid, "targets": picks.map(func(t): return t.uid)})
			for t in picks:
				damage(u, t, 1, "effect")
			await check_deaths()
	for u in p.board:
		if u.id == "guardian_beast" and u.hp >= u.max_hp:
			add_temp(u, "taunt", p.seat)
			add_temp(u, "undying", p.seat)
			emit_ev({"t": "fx", "kind": "guardian", "seat": p.seat, "targets": [u.uid]})
			note("祐獸滿血：獲得嘲諷且血量不會低於 1，直到下個回合")
	if p.hand.size() > HAND_LIMIT and p.alive:
		var n := p.hand.size() - HAND_LIMIT
		var cs = await choose_cards(p.seat, p.hand, n, n, "手牌上限 %d 張：選擇 %d 張棄置" % [HAND_LIMIT, n], false, "discard")
		for c in cs:
			discard_from_hand(p, c)


func finish_by_cap() -> void:
	if game_over:
		return
	var best = null
	for p in alive_players():
		if best == null or p.hero.hp > best.hero.hp:
			best = p
	game_over = true
	winner = best.seat if best != null else -1
	note("已達回合上限，由血量最高者獲勝")
	emit_ev({"t": "game_over", "winner": winner, "reason": "cap"})


# ---------------------------------------------------------------- 合法動作

func legal_actions(p: Player) -> Dictionary:
	var res := {"play": [], "attack": {}, "device": [], "ability": [], "hero_power": false, "revive": []}
	for c in p.hand:
		if can_play_card(p, c):
			res["play"].append(c.uid)
	for u in p.board:
		if can_attack(u):
			var ts := attack_targets(u)
			if not ts.is_empty():
				res["attack"][u.uid] = ts.map(func(t): return t.uid)
		if u.id == "gate_of_light" and u.ability_turn != turn_number:
			res["ability"].append(u.uid)
	for d in p.devices:
		if fx.can_use_device(p, d):
			res["device"].append(d.uid)
	if p.hero_id == "bell" and p.spells_played >= 2 and not p.bell_used:
		res["hero_power"] = true
	if p.board.size() < MAX_BOARD:
		for c in p.sacrificed:
			if c.id == "wraith":
				res["revive"].append(c.uid)
	return res


func can_play_card(p: Player, c: Card) -> bool:
	match ctype(c):
		"summon":
			return p.board.size() < MAX_BOARD and energy_available(p) >= int(ENERGY_COST.get(c.id, 0))
		"spell":
			return fx.can_play(p, c)
	return true


func can_attack(u: Card) -> bool:
	if u.is_hero or u.zone != "board":
		return false
	var p: Player = players[u.owner]
	if not p.alive or p.seat != current:
		return false
	if u.attacks_made > 0 or eff_atk(u) <= 0:
		return false
	if u.summoned_turn == turn_number and not has_charge(u):
		return false
	if u.id == "underworld_king" and sac_total() <= 8:
		return false
	if u.id == "angel_statue" and p.hero.hp < p.hero.max_hp:
		return false
	return true


func attack_targets(u: Card) -> Array:
	var res := []
	for q in players:
		if q.seat == u.owner or not q.alive:
			continue
		var pool := units_of(q)
		var taunts := pool.filter(func(t): return has_taunt(t))
		if not taunts.is_empty():
			pool = taunts
		res.append_array(pool)
	return res


func perform(p: Player, act: Dictionary) -> void:
	match str(act.get("type", "")):
		"play":
			var c = units.get(int(act["uid"]))
			if c != null and c.zone == "hand" and c.owner == p.seat:
				await play_card(p, c)
		"attack":
			await do_attack(units[int(act["attacker"])], units[int(act["target"])])
		"device":
			await use_device(p, units[int(act["uid"])])
		"ability":
			var u: Card = units[int(act["uid"])]
			if u.id == "gate_of_light" and u.ability_turn != turn_number:
				u.ability_turn = turn_number
				emit_ev({"t": "fx", "kind": "gate_of_light", "seat": p.seat, "src": u.uid, "targets": [p.hero.uid]})
				note("光之門：抽一張牌")
				draw(p, 1)
		"hero_power":
			if p.hero_id == "bell" and not p.bell_used:
				p.bell_used = true
				p.double_next = true
				emit_ev({"t": "hero_power", "seat": p.seat, "hero": p.hero_id})
				note("追獵者貝爾：下一張魔法牌觸發兩次")
		"revive":
			var c2: Card = units[int(act["uid"])]
			if c2.zone == "sacrificed" and c2.id == "wraith" and p.board.size() < MAX_BOARD:
				note("怨魂從獻祭區歸來，英雄受到 2 點傷害")
				await summon_card(p, c2)
				damage(p.hero, p.hero, 2, "effect")


# ---------------------------------------------------------------- 出牌

func play_card(p: Player, c: Card) -> void:
	match ctype(c):
		"summon":
			if p.board.size() >= MAX_BOARD:
				return
			var need := int(ENERGY_COST.get(c.id, 0))
			if energy_available(p) < need:
				return
			p.hand.erase(c)
			c.zone = "limbo"
			emit_ev({"t": "play", "seat": p.seat, "card": card_info(c)})
			note("%s 召喚「%s」" % [p.name, cname(c.id)])
			pay_energy(p, need)
			count_played(p, c)
			await summon_card(p, c)
		"device":
			p.hand.erase(c)
			c.zone = "device"
			c.uses_left = int(DEVICE_USES.get(c.id, -1))
			c.used_turn = -100
			p.devices.append(c)
			emit_ev({"t": "play", "seat": p.seat, "card": card_info(c)})
			emit_ev({"t": "device_placed", "seat": p.seat, "device": device_info(c)})
			note("%s 放置裝置「%s」" % [p.name, cname(c.id)])
			count_played(p, c)
		"quest":
			p.hand.erase(c)
			emit_ev({"t": "play", "seat": p.seat, "card": card_info(c)})
			count_played(p, c)
			await place_quest(p, c)
		"spell":
			await play_spell(p, c)


## recast_from：由老舊的古書重新施放時傳入古書；回傳是否真的施放（未取消）
func play_spell(p: Player, c: Card, recast_from = null) -> bool:
	var ctx := {"seat": p.seat, "card": c, "id": c.id, "cancellable": true, "second": false,
		"recast": recast_from != null, "staff": false, "targets": []}
	if not fx.can_play(p, c, recast_from != null):
		return false
	var ok: bool = await fx.choose(ctx)
	if not ok:
		return false
	ctx["cancellable"] = false
	if recast_from == null:
		p.hand.erase(c)
		c.zone = "stack"
	emit_ev({"t": "play", "seat": p.seat, "card": card_info(c), "recast": recast_from != null})
	note("%s 施放「%s」%s" % [p.name, cname(c.id), "（古書）" if recast_from != null else ""])
	await fx.pay(ctx)
	p.spells_played += 1
	p.stats["spells"] += 1
	if recast_from == null:
		count_played(p, c)
	var countered: bool = await counter_window(p.seat, c, ctx)
	if countered:
		if recast_from == null and c.zone == "stack":
			to_discard(c)
		return true
	var times := 1
	if p.double_next:
		p.double_next = false
		times = 2
	for i in times:
		if i == 1:
			if game_over or not p.alive:
				break
			ctx["second"] = true
			ctx["targets"] = []
			note("追獵者貝爾：「%s」再觸發一次" % cname(c.id))
			var ok2: bool = await fx.choose(ctx)
			if not ok2:
				break
		emit_ev({"t": "fx", "kind": c.id, "seat": p.seat, "targets": ctx["targets"].duplicate(), "element": str(cdef(c.id).get("element", ""))})
		await fx.apply(ctx)
		await check_deaths()
		if game_over:
			break
	if str(cdef(c.id).get("faction", "")) == "arcane":
		for d in p.devices:
			if d.id == "arcane_staff":
				add_shield(p.hero, 1)
	if recast_from != null or c.zone != "stack":
		return true
	for d in p.devices:
		if d.id == "old_tome" and d.stored == null and c.id != "disrupt" and p.alive:
			var yes := await ask_yesno(p.seat, "是否將「%s」放到老舊的古書後方，之後可再使用？" % cname(c.id), "tome_store", {"card": c.id})
			if yes:
				c.zone = "tome"
				d.stored = c
				emit_ev({"t": "tome", "seat": p.seat, "device": d.uid, "card": c.id})
				note("「%s」被收進老舊的古書" % cname(c.id))
				return true
			break
	to_discard(c)
	return true


func count_played(p: Player, c: Card) -> void:
	if str(cdef(c.id).get("faction", "")) != "arcane":
		return
	p.arcane_played += 1
	if p.hero_id == "ernest" and p.arcane_played % 4 == 0 and p.ernest_draws < 3:
		p.ernest_draws += 1
		emit_ev({"t": "hero_power", "seat": p.seat, "hero": p.hero_id})
		note("鬥聖歐尼斯特：本回合使用了 %d 張奧術牌，抽一張牌" % p.arcane_played)
		draw(p, 1)


## 支付奧術能量（先用奧術電池），回傳是否足夠
func pay_energy(p: Player, need: int) -> bool:
	if need <= 0:
		return true
	if energy_available(p) < need:
		return false
	var from_battery := mini(p.battery, need)
	if from_battery > 0:
		p.battery -= from_battery
		note("奧術電池：少棄置 %d 張奧術能量" % from_battery)
	discard_energy(p, need - from_battery)
	return true


func discard_energy(p: Player, n: int) -> int:
	var done := 0
	for i in n:
		var e = null
		for c in p.hand:
			if c.id == "arcane_energy":
				e = c
				break
		if e == null:
			break
		discard_from_hand(p, e)
		done += 1
		p.energy_discarded += 1
		for u in p.board:
			if u.id == "arcane_cat":
				u.atk += 1
				emit_ev({"t": "buff", "uid": u.uid, "atk": 1, "hp": 0})
	return done


func counter_window(caster: int, spell: Card, ctx: Dictionary) -> bool:
	var n := players.size()
	for i in range(1, n):
		var s := posmod(caster + i, n)
		var q: Player = players[s]
		if not q.alive:
			continue
		var d = null
		for c in q.hand:
			if c.id == "disrupt":
				d = c
				break
		if d == null:
			continue
		var targets: Array = ctx.get("targets", [])
		var yes := await ask_yesno(s, "%s 施放了「%s」，要使用亂魔抵銷嗎？" % [players[caster].name, cname(spell.id)],
			"counter", {"spell": spell.id, "caster": caster, "targets": targets})
		if not yes:
			continue
		q.hand.erase(d)
		d.zone = "stack"
		emit_ev({"t": "play", "seat": s, "card": card_info(d)})
		emit_ev({"t": "fx", "kind": "disrupt", "seat": s, "targets": [players[caster].hero.uid]})
		note("%s 使用「亂魔」！" % q.name)
		if has_device(q, "arcane_staff"):
			for dv in q.devices:
				if dv.id == "arcane_staff":
					add_shield(q.hero, 1)
		var back: bool = await counter_window(s, d, {"targets": [players[caster].hero.uid]})
		to_discard(d)
		if not back:
			emit_ev({"t": "countered", "seat": caster, "card": spell.id, "by": s})
			note("「%s」被抵銷了" % cname(spell.id))
			return true
		note("亂魔被抵銷了")
	return false


# ---------------------------------------------------------------- 召喚

func summon_card(p: Player, c: Card) -> bool:
	if p.board.size() >= MAX_BOARD or not p.alive:
		return false
	remove_from_zone(c)
	reset_card(c)
	c.owner = p.seat
	c.zone = "board"
	if p.hero_id == "patty" and cdef(c.id).has("element"):
		c.max_hp += 2
		c.hp += 2
		emit_ev({"t": "hero_power", "seat": p.seat, "hero": p.hero_id})
	c.summoned_turn = turn_number
	if p.bison_charge:
		p.bison_charge = false
		c.charge = true
		note("奧術野牛的餘威：「%s」獲得快攻" % cname(c.id))
	p.board.append(c)
	p.stats["summoned"] += 1
	emit_ev({"t": "summon", "seat": p.seat, "unit": unit_info(c)})
	await fx.on_summoned(p, c)
	return true


func place_quest(p: Player, q: Card) -> void:
	remove_from_zone(q)
	q.zone = "quest"
	q.uses_left = 0
	p.quests.append(q)
	emit_ev({"t": "quest", "seat": p.seat, "quest": quest_info(q), "stage": 0})
	note("%s 布置任務「%s」" % [p.name, cname(q.id)])
	if q.id == "evangelism":
		for did in ["blessed_disciple", "silent_disciple"]:
			var d := new_card(did, p.seat)
			d.zone = "device"
			p.devices.append(d)
			emit_ev({"t": "device_placed", "seat": p.seat, "device": device_info(d)})
		advance_quest(p, q, 1, "攜帶兩個信徒：抽兩張牌")
		draw(p, 2)


func quest_of(p: Player, id: String):
	for q in p.quests:
		if q.id == id:
			return q
	return null


func quest_stage(p: Player, id: String) -> int:
	var q = quest_of(p, id)
	return q.uses_left if q != null else -1


func advance_quest(p: Player, q: Card, stage: int, text: String) -> void:
	q.uses_left = stage
	emit_ev({"t": "quest", "seat": p.seat, "quest": quest_info(q), "stage": stage})
	note("任務「%s」完成第 %d 階段：%s" % [cname(q.id), stage, text])


# ---------------------------------------------------------------- 戰鬥

func do_attack(u: Card, target: Card) -> void:
	if not can_attack(u) or not (target in attack_targets(u)):
		return
	var p: Player = players[u.owner]
	u.attacks_made += 1
	emit_ev({"t": "attack", "src": u.uid, "dst": target.uid})
	note("「%s」攻擊 %s" % [cname(u.id), unit_label(target)])
	var amount := eff_atk(u)
	damage(u, target, amount, "attack")
	if u.id == "plague_rat" and players[target.owner].alive:
		add_plague(players[target.owner], 1, p.seat)
	var was_summon := not target.is_hero
	await check_deaths()
	if u.id == "arcane_bison":
		var killed: bool = (was_summon and target.zone != "board") or (target.is_hero and not players[target.owner].alive)
		if killed:
			p.bison_charge = true
			note("奧術野牛斬殺敵方：下一個召喚物獲得快攻")


func unit_label(u: Card) -> String:
	if u.is_hero:
		return "%s（%s）" % [players[u.owner].name, cname(u.id)]
	return "%s 的「%s」" % [players[u.owner].name, cname(u.id)]


# ---------------------------------------------------------------- 傷害／治療／護盾

## kind: "attack" | "spell" | "effect"；area：範圍傷害（結界可擋）；回傳實際造成的傷害（含被護盾吸收）
func damage(src, target: Card, amount: int, kind := "effect", area := false, tag := "") -> int:
	if target == null or amount <= 0 or not on_field(target):
		return 0
	var owner: Player = players[target.owner]
	var blocked := ""
	if area and owner.barrier:
		blocked = "結界"
	elif has_temp(target, "invincible"):
		blocked = "無敵"
	elif target.is_hero and quest_stage(owner, "evangelism") >= 2 and not owner.board.is_empty():
		blocked = "佈道四方"
	elif target.id == "filth_pig" and not target.is_hero and kind == "spell" and owner.plague > 0:
		blocked = "污豬"
	if blocked != "":
		emit_ev({"t": "blocked", "dst": target.uid, "reason": blocked})
		return 0
	var absorbed := mini(target.shield, amount)
	target.shield -= absorbed
	var rest := amount - absorbed
	if rest > 0:
		target.hp -= rest
		if has_temp(target, "undying") and eff_hp(target) < 1:
			target.hp += 1 - eff_hp(target)
	target.last_src = src.uid if src != null else -1
	target.last_tag = tag
	emit_ev({"t": "damage", "dst": target.uid, "amount": amount, "absorbed": absorbed,
		"src": src.uid if src != null else -1, "kind": kind,
		"hp": eff_hp(target), "shield": target.shield})
	if src != null:
		var sp: Player = players[src.owner]
		sp.stats["damage"] += amount
		if sp.hero_id == "mule" and current == sp.seat and not sp.mule_done and sp.alive:
			sp.mule_done = true
			emit_ev({"t": "hero_power", "seat": sp.seat, "hero": sp.hero_id})
			note("被拯救者姆勒：本回合首次造成傷害，獲得 4 點護盾")
			add_shield(sp.hero, 4)
		var es := count_board(sp, "earth_spirit")
		if es > 0 and on_field(src):
			add_shield(src, es)
		if target.id == "arcane_bear" and not target.is_hero and src.owner != target.owner and owner.alive:
			note("奧術熊受到敵方傷害：抽一張牌")
			draw(owner, 1)
	return amount


func lose_hp(u: Card, n: int, reason := "") -> void:
	if n <= 0 or not on_field(u):
		return
	if has_temp(u, "invincible"):
		emit_ev({"t": "blocked", "dst": u.uid, "reason": "無敵"})
		return
	u.hp -= n
	if has_temp(u, "undying") and eff_hp(u) < 1:
		u.hp += 1 - eff_hp(u)
	emit_ev({"t": "lose_hp", "dst": u.uid, "amount": n, "reason": reason, "hp": eff_hp(u)})


## 回傳實際恢復量；override：卡牌明寫的恢復（無視瘟疫的禁止回血）
func heal(src_seat: int, u: Card, amount: int, override := false) -> int:
	if u == null or amount <= 0 or not on_field(u):
		return 0
	if not override and not can_heal_unit(u):
		emit_ev({"t": "blocked", "dst": u.uid, "reason": "瘟疫"})
		return 0
	var before := u.hp
	u.hp = mini(u.hp + amount, u.max_hp)
	var healed := u.hp - before
	if healed <= 0:
		return 0
	emit_ev({"t": "heal", "dst": u.uid, "amount": healed, "hp": eff_hp(u)})
	if src_seat >= 0:
		var sp: Player = players[src_seat]
		sp.stats["healed"] += healed
		on_heal_done(sp, u, healed)
	return healed


func on_heal_done(sp: Player, u: Card, healed: int) -> void:
	var q = quest_of(sp, "cure_plague")
	if q == null:
		return
	var stage: int = q.uses_left
	if stage >= 2 and not u.is_hero and on_field(u):
		u.atk += 2
		emit_ev({"t": "buff", "uid": u.uid, "atk": 2, "hp": 0})
	if stage >= 3:
		add_shield(u, healed)
	sp.heal_count += 1
	if u.is_hero:
		sp.hero_heal_count += 1
	check_cure_quest(sp)


func cleanse(src_seat: int, target: Player, n: int) -> int:
	var removed := mini(n, target.plague)
	if removed <= 0:
		return 0
	target.plague -= removed
	emit_ev({"t": "plague", "seat": target.seat, "delta": -removed, "total": target.plague})
	note("%s 淨化了 %d 層瘟疫" % [target.name, removed])
	if src_seat >= 0:
		var sp: Player = players[src_seat]
		if quest_of(sp, "cure_plague") != null:
			sp.heal_count += 1
			check_cure_quest(sp)
	return removed


func check_cure_quest(sp: Player) -> void:
	var q = quest_of(sp, "cure_plague")
	if q == null:
		return
	if q.uses_left < 1 and sp.heal_count >= 2:
		advance_quest(sp, q, 1, "抽兩張牌")
		draw(sp, 2)
	if q.uses_left == 1 and sp.heal_count >= 4:
		advance_quest(sp, q, 2, "回血效果會賦予召喚物 +2 攻擊力")
	if q.uses_left == 2 and sp.hero_heal_count >= 5:
		advance_quest(sp, q, 3, "回血效果附加等值護盾")


## 增加血量與攻擊力（茁壯、苔樹圖騰）。召喚物提高上限；英雄的血量上限固定 20，只補到上限。
func grow(u: Card, hp: int, atk: int) -> void:
	if not on_field(u):
		return
	if u.is_hero:
		var before := u.hp
		u.hp = mini(u.hp + hp, u.max_hp)
		emit_ev({"t": "buff", "uid": u.uid, "atk": 0, "hp": u.hp - before})
		return
	u.max_hp += hp
	u.hp += hp
	u.atk += atk
	emit_ev({"t": "buff", "uid": u.uid, "atk": atk, "hp": hp})


func add_shield(u: Card, n: int) -> void:
	if n <= 0 or not on_field(u):
		return
	var cap := u.max_hp
	var before := u.shield
	u.shield = mini(u.shield + n, cap)
	if u.shield > before:
		emit_ev({"t": "shield", "dst": u.uid, "amount": u.shield - before, "total": u.shield})


func add_plague(p: Player, n: int, src_seat := -1) -> void:
	n = mini(n, PLAGUE_CAP - p.plague)
	if n <= 0 or not p.alive:
		return
	p.plague += n
	emit_ev({"t": "plague", "seat": p.seat, "delta": n, "total": p.plague, "src": src_seat})


func resolve_plague(p: Player, n: int, voluntary: bool) -> void:
	n = mini(n, p.plague)
	if n <= 0 or not p.alive:
		return
	var loss := n
	if ubuntu_active() and p.hero.hp < 15:
		loss *= 2
		note("烏邦托：%s 血量低於 15，瘟疫效果加倍" % p.name)
	p.plague -= n
	var to = plague_target(p)
	emit_ev({"t": "plague_pass", "from": p.seat, "to": to.seat if to != null else -1, "amount": n, "loss": loss})
	emit_ev({"t": "plague", "seat": p.seat, "delta": -n, "total": p.plague})
	note("%s 結算 %d 層瘟疫%s" % [p.name, n, "，傳給 %s" % to.name if to != null else ""])
	if to != null:
		add_plague(to, n, p.seat)
	if has_device(p, "crow_doctor_mask"):
		note("烏醫面具：%s 的單位免疫瘟疫效果" % p.name)
	else:
		for u in units_of(p):
			if u.reversal:
				u.reversal = false
				note("疫轉：瘟疫傷害改為恢復")
				heal(p.seat, u, loss, true)
			else:
				lose_hp(u, loss, "plague")
	if voluntary:
		for q in players:
			if q.alive and q != p and q.spread_fear:
				note("散佈恐懼：%s 抽一張牌" % q.name)
				draw(q, 1)


# ---------------------------------------------------------------- 牌區移動

func draw(p: Player, n: int) -> Array:
	var drawn := []
	if not p.alive:
		return drawn
	for i in n:
		if p.deck.is_empty():
			if p.discard.is_empty():
				break
			for c in p.discard:
				c.zone = "deck"
			p.deck = p.discard
			p.discard = []
			shuffle_cards(p.deck)
			emit_ev({"t": "reshuffle", "seat": p.seat, "count": p.deck.size()})
			note("%s 的牌庫用完，將棄牌區洗回牌庫" % p.name)
		var c: Card = p.deck.pop_back()
		c.zone = "hand"
		p.hand.append(c)
		drawn.append(c)
	if not drawn.is_empty():
		emit_ev({"t": "draw", "seat": p.seat, "count": drawn.size(), "cards": drawn.map(func(c): return card_info(c)), "private": true})
	return drawn


func shuffle_cards(arr: Array) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = arr[i]
		arr[i] = arr[j]
		arr[j] = t


func remove_from_zone(c: Card) -> void:
	var p: Player = players[c.owner]
	match c.zone:
		"hand":
			p.hand.erase(c)
		"deck":
			p.deck.erase(c)
		"board":
			p.board.erase(c)
		"device":
			p.devices.erase(c)
		"quest":
			p.quests.erase(c)
		"discard":
			p.discard.erase(c)
		"sacrificed":
			p.sacrificed.erase(c)
		"tome":
			for q in players:
				for d in q.devices:
					if d.stored == c:
						d.stored = null
	c.zone = "limbo"


func reset_card(c: Card) -> void:
	if c.is_hero:
		return
	var d := cdef(c.id)
	c.max_hp = int(d.get("health", 0))
	c.hp = c.max_hp
	c.atk = int(d.get("attack", 0))
	c.shield = 0
	c.temps = []
	c.charge = false
	c.reversal = false
	c.doomed = false
	c.attacks_made = 0
	c.last_src = -1
	c.last_tag = ""


func to_discard(c: Card) -> void:
	var stored = c.stored
	c.stored = null
	remove_from_zone(c)
	reset_card(c)
	c.zone = "discard"
	players[c.owner].discard.append(c)
	if stored != null:
		to_discard(stored)


func to_hand(c: Card) -> void:
	remove_from_zone(c)
	reset_card(c)
	c.zone = "hand"
	players[c.owner].hand.append(c)
	emit_ev({"t": "to_hand", "seat": c.owner, "uid": c.uid, "id": c.id})


func discard_from_hand(p: Player, c: Card) -> void:
	to_discard(c)
	emit_ev({"t": "discard", "seat": p.seat, "uid": c.uid, "id": c.id})


func discard_spirit(u: Card) -> void:
	emit_ev({"t": "remove", "uid": u.uid, "id": u.id, "seat": u.owner, "why": "discard"})
	note("棄置「%s」" % cname(u.id))
	to_discard(u)


func remove_device(d: Card) -> void:
	emit_ev({"t": "device_removed", "uid": d.uid, "id": d.id, "seat": d.owner})
	to_discard(d)


func sacrifice(c: Card, no_chain := false) -> void:
	if c == null or c.zone == "sacrificed" or c.is_hero:
		return
	var p: Player = players[c.owner]
	var from := c.zone
	var stored = c.stored
	c.stored = null
	remove_from_zone(c)
	reset_card(c)
	c.zone = "sacrificed"
	p.sacrificed.append(c)
	if stored != null:
		to_discard(stored)
	emit_ev({"t": "sacrifice", "seat": c.owner, "uid": c.uid, "id": c.id, "from": from})
	note("%s 的「%s」被獻祭" % [p.name, cname(c.id)])
	await on_sacrificed(c, no_chain)


func on_sacrificed(c: Card, no_chain: bool) -> void:
	var p: Player = players[c.owner]
	match c.id:
		"wither":
			if p.alive:
				var t = await choose_unit(p.seat, all_units(), "凋零被獻祭：選擇目標（3 點傷害）", false, "damage", 3)
				if t != null:
					emit_ev({"t": "fx", "kind": "wither", "seat": p.seat, "targets": [t.uid]})
					damage(p.hero, t, 3, "spell")
		"twin_demon":
			for d in p.deck:
				if d.id == "twin_demon":
					note("雙生惡魔：牽動牌庫中的另一個雙生惡魔")
					await sacrifice(d, no_chain)
					break
		"rabbit":
			if p.hero_id == "professor_elun" and p.alive:
				emit_ev({"t": "hero_power", "seat": p.seat, "hero": p.hero_id})
				note("俄倫教授：兔子被獻祭，抽一張牌")
				draw(p, 1)
	if no_chain:
		return
	for q in players:
		if not q.alive:
			continue
		for d in q.devices.duplicate():
			if d.id == "ritual_scepter" and d.zone == "device":
				var t = await choose_unit(q.seat, all_units(), "祭祀權杖：有卡牌被獻祭，選擇目標（1 點傷害）", false, "damage", 1)
				if t != null:
					emit_ev({"t": "fx", "kind": "ritual_scepter", "seat": q.seat, "targets": [t.uid]})
					damage(q.hero, t, 1, "effect", false, "scepter")


## 斬殺（審判、靈魂汲取對英雄等）
func destroy(u: Card) -> void:
	if not on_field(u):
		return
	if has_temp(u, "invincible"):
		emit_ev({"t": "blocked", "dst": u.uid, "reason": "無敵"})
		return
	if u.is_hero:
		u.hp = mini(u.hp, 0)
		emit_ev({"t": "lose_hp", "dst": u.uid, "amount": 0, "reason": "destroy", "hp": u.hp})
	else:
		u.doomed = true


# ---------------------------------------------------------------- 死亡

func check_deaths() -> void:
	for s in conceded:
		if players[s].alive and not game_over:
			eliminate(players[s])
	var guard := 0
	while guard < 80 and not game_over:
		guard += 1
		var dead = null
		for p in players:
			if not p.alive:
				continue
			for u in p.board:
				if u.doomed or eff_hp(u) <= 0:
					dead = u
					break
			if dead != null:
				break
		if dead != null:
			await kill_summon(dead)
			continue
		var dying = null
		var n := players.size()
		for i in n:
			var p: Player = players[posmod(current + i, n)]
			if p.alive and p.hero.hp <= 0:
				dying = p
				break
		if dying != null:
			await hero_dying(dying)
			continue
		break


func kill_summon(u: Card) -> void:
	var p: Player = players[u.owner]
	var killer = units.get(u.last_src)
	var no_chain := u.last_tag == "scepter"
	if killer != null and killer.owner != u.owner:
		players[killer.owner].stats["kills"] += 1
	emit_ev({"t": "death", "uid": u.uid, "id": u.id, "seat": u.owner})
	note("%s 的「%s」被擊倒" % [p.name, cname(u.id)])
	if u.id == "wind_spirit":
		note("風精靈回到手中")
		to_hand(u)
		return
	if u.id == "crow":
		note("烏鴉飛回手牌，%s 獲得一層瘟疫" % p.name)
		to_hand(u)
		add_plague(p, 1, p.seat)
		return
	var lelaiye_kill: bool = killer != null and not killer.is_hero and killer.id == "underworld_king" \
		and players[killer.owner].hero_id == "lelaiye"
	if p.hero_id == "lelaiye" or lelaiye_kill:
		await sacrifice(u, no_chain)
	else:
		to_discard(u)


func hero_dying(p: Player) -> void:
	for t in players:
		if t == p or not t.alive or t.hero_id != "tewen":
			continue
		if not can_heal_unit(p.hero):
			continue
		var spells: Array = t.hand.filter(func(c): return c.id in HEAL_SPELLS)
		if spells.is_empty():
			continue
		var labels := []
		for s in spells:
			labels.append("使用「%s」救活（+%d）" % [cname(s.id), RESCUE_AMOUNT[s.id]])
		labels.append("不救")
		var idx := await choose_option(t.seat, labels, "%s 瀕臨死亡！醫者特溫可以用治療法術救活，成功後直接進入你的回合。" % p.name,
			false, "rescue", {"dying": p.seat})
		if idx >= 0 and idx < spells.size():
			await rescue_cast(t, spells[idx], p)
			if p.hero.hp > 0:
				emit_ev({"t": "rescued", "seat": p.seat, "by": t.seat})
				emit_ev({"t": "hero_power", "seat": t.seat, "hero": t.hero_id})
				note("醫者特溫救活了 %s！" % p.name)
				if current != t.seat:
					turn_jump = t.seat
				return
	eliminate(p)


func rescue_cast(t: Player, s: Card, target: Player) -> void:
	t.hand.erase(s)
	s.zone = "stack"
	emit_ev({"t": "play", "seat": t.seat, "card": card_info(s)})
	var countered: bool = await counter_window(t.seat, s, {"targets": [target.hero.uid]})
	if not countered:
		emit_ev({"t": "fx", "kind": s.id, "seat": t.seat, "targets": [target.hero.uid], "element": ""})
		heal(t.seat, target.hero, int(RESCUE_AMOUNT[s.id]))
		if s.id == "absorb":
			draw(t, 1)
	if s.zone == "stack":
		to_discard(s)


func eliminate(p: Player) -> void:
	if not p.alive:
		return
	p.alive = false
	p.hero.hp = mini(p.hero.hp, 0)
	elimination_order.append(p.seat)
	emit_ev({"t": "eliminated", "seat": p.seat})
	note("%s 被淘汰了！" % p.name)
	for u in p.board.duplicate():
		to_discard(u)
	for d in p.devices.duplicate():
		to_discard(d)
	for q in p.quests.duplicate():
		to_discard(q)
	for c in p.hand.duplicate():
		to_discard(c)
	p.plague = 0
	var alive := alive_players()
	if alive.size() <= 1:
		game_over = true
		winner = alive[0].seat if alive.size() == 1 else -1
		emit_ev({"t": "game_over", "winner": winner, "reason": "last"})
		if winner >= 0:
			note("%s 獲勝！" % players[winner].name)


# ---------------------------------------------------------------- 裝置

func use_device(p: Player, d: Card) -> void:
	if d.zone != "device" or d.owner != p.seat or not fx.can_use_device(p, d):
		return
	if d.id == "old_tome":
		d.used_turn = turn_number
		emit_ev({"t": "device", "seat": p.seat, "uid": d.uid, "id": d.id})
		var done: bool = await play_spell(p, d.stored, d)
		if not done:
			d.used_turn = -100
			return
		_consume_device(d)
		return
	var ctx := {"seat": p.seat, "card": d, "id": d.id, "cancellable": true, "second": false, "targets": [], "staff": false}
	var ok: bool = await fx.dev_choose(ctx)
	if not ok:
		return
	ctx["cancellable"] = false
	d.used_turn = turn_number
	emit_ev({"t": "device", "seat": p.seat, "uid": d.uid, "id": d.id})
	emit_ev({"t": "fx", "kind": d.id, "seat": p.seat, "targets": ctx["targets"].duplicate(), "element": str(cdef(d.id).get("element", ""))})
	await fx.dev_apply(ctx)
	if d.id == "blessed_disciple" or d.id == "silent_disciple":
		p.disciple_uses += 1
		var q = quest_of(p, "evangelism")
		if q != null:
			if q.uses_left == 1 and p.disciple_uses >= 5:
				advance_quest(p, q, 2, "場上有召喚物時，英雄免疫所有傷害")
			if q.uses_left == 2 and p.disciple_uses >= 8:
				advance_quest(p, q, 3, "信徒改為兩倍效果")
	_consume_device(d)


func _consume_device(d: Card) -> void:
	if d.uses_left > 0 and d.zone == "device":
		d.uses_left -= 1
		emit_ev({"t": "device_uses", "uid": d.uid, "uses": d.uses_left})
		if d.uses_left == 0 and d.zone == "device":
			note("「%s」用盡" % cname(d.id))
			remove_device(d)


# ---------------------------------------------------------------- 快照

func card_info(c: Card) -> Dictionary:
	return {"uid": c.uid, "id": c.id, "owner": c.owner, "zone": c.zone}


func unit_info(u: Card) -> Dictionary:
	return {
		"uid": u.uid, "id": u.id, "owner": u.owner,
		"hp": eff_hp(u), "max_hp": eff_max_hp(u), "atk": eff_atk(u), "shield": u.shield,
		"taunt": has_taunt(u), "charge": has_charge(u),
		"sick": u.summoned_turn == turn_number and not has_charge(u),
		"can_attack": can_attack(u), "attacked": u.attacks_made > 0,
		"invincible": has_temp(u, "invincible"), "undying": has_temp(u, "undying"),
		"reversal": u.reversal,
		"base_hp": int(cdef(u.id).get("health", 0)), "base_atk": int(cdef(u.id).get("attack", 0)),
	}


func device_info(d: Card) -> Dictionary:
	var stored = d.stored
	return {"uid": d.uid, "id": d.id, "owner": d.owner, "uses": d.uses_left,
		"used": d.used_turn == turn_number, "stored": stored.id if stored != null else ""}


func quest_info(q: Card) -> Dictionary:
	var p: Player = players[q.owner]
	var prog := {}
	if q.id == "evangelism":
		prog = {"disciple_uses": p.disciple_uses}
	elif q.id == "cure_plague":
		prog = {"heal_count": p.heal_count, "hero_heal_count": p.hero_heal_count}
	return {"uid": q.uid, "id": q.id, "owner": q.owner, "stage": maxi(q.uses_left, 0), "progress": prog}


func snapshot(viewer: int) -> Dictionary:
	var ps := []
	for p in players:
		var pd := {
			"seat": p.seat, "name": p.name, "hero": p.hero_id, "faction": p.faction, "alive": p.alive,
			"hero_uid": p.hero.uid, "hp": p.hero.hp, "max_hp": p.hero.max_hp, "shield": p.hero.shield,
			"plague": p.plague, "hand_count": p.hand.size(), "deck_count": p.deck.size(),
			"discard": p.discard.map(func(c): return c.id), "sacrificed": p.sacrificed.map(func(c): return c.id),
			"board": p.board.map(func(u): return unit_info(u)),
			"devices": p.devices.map(func(d): return device_info(d)),
			"quests": p.quests.map(func(q): return quest_info(q)),
			"taunt": has_taunt(p.hero), "invincible": has_temp(p.hero, "invincible"),
			"barrier": p.barrier, "spread_fear": p.spread_fear, "reversal": p.hero.reversal,
			"sword_dmg": p.sword_dmg, "sword_shield": p.sword_shield, "battery": p.battery,
			"double_next": p.double_next, "spells_played": p.spells_played,
			"energy_discarded": p.energy_discarded, "turns_taken": p.turns_taken,
			"hero_power_ready": p.hero_id == "bell" and p.spells_played >= 2 and not p.bell_used and current == p.seat,
			"stats": p.stats.duplicate(),
		}
		if p.seat == viewer:
			pd["hand"] = p.hand.map(func(c): return card_info(c))
		ps.append(pd)
	return {
		"viewer": viewer, "current": current, "turn": turn_number, "round": round_number,
		"direction": direction, "sac_total": sac_total(), "plague_total": plague_total(),
		"players": ps, "game_over": game_over, "winner": winner,
		"elimination_order": elimination_order.duplicate(),
	}


## 把事件批次過濾成某一視角可見的內容（-1 = 旁觀者／全部隱藏）
func filter_batch(batch: Array, viewer: int) -> Array:
	var out := []
	for ev in batch:
		if ev["t"] == "sync":
			out.append({"t": "sync", "state": snapshot(viewer)})
			continue
		if ev.get("private", false) and ev.get("seat", -2) != viewer:
			var e2: Dictionary = ev.duplicate()
			e2.erase("cards")
			out.append(e2)
			continue
		out.append(ev)
	return out
