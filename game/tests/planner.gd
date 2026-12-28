extends "res://scripts/core/ai.gd"
## 會往前試算的電腦（只用在平衡測試，速度慢）。
## 每次輪到自己，就把現在的場面複製幾份，用不同的個性各打完這一回合，再讓雙方接著打幾回合，
## 挑結果最好的那一種照著打。抽到新牌或計畫行不通時重新想一次。
## 看不到的資訊（自己的牌庫順序、對手的手牌）會先洗亂，不偷看。

const EngineScript := preload("res://scripts/core/engine.gd")
const EffectsScript := preload("res://scripts/core/effects.gd")
const AIScript := preload("res://scripts/core/ai.gd")

var width := 8                 # 試幾種打法
var depth := 3                 # 打完這回合後，再往後看幾個回合
var plan: Array = []           # 剩下要照做的回答
var known := {}                # 計畫當時手上有的牌
var plan_turn := -1
var thinks := 0                # 這回合想過幾次
var max_thinks := 5            # 一回合最多重想幾次，之後交給一般電腦（一直抽牌的牌組才不會跑太久）
var _seed := 1


## 帶個性的電腦：分數加上固定的偏好，每一種打法都不一樣
class Mood extends "res://scripts/core/ai.gd":
	var amp := 1.5
	var face := 0.0                # 想打英雄的程度
	var bias := {}
	var spread := 0.0
	var trace = null
	var seat_ := -1

	func noise() -> float:
		return rng.randf_range(-amp, amp)

	func lean(key: String) -> float:
		if spread <= 0.0:
			return 0.0
		if not bias.has(key):
			bias[key] = rng.randfn(0.0, spread)
		return bias[key]

	func score_card(E, p, c) -> float:
		return super(E, p, c) + lean(c.id)

	func score_device(E, p, d) -> float:
		return super(E, p, d) + lean(d.id)

	func score_hero_power(E, p) -> float:
		return super(E, p) + lean("power") * 0.5

	func damage_score(E, seat: int, u, amount: int, kind := "spell") -> float:
		var s := super(E, seat, u, amount, kind)
		if u.is_hero and s > 0.0:
			s += face
		return s

	func decide(E, req: Dictionary):
		var a = super(E, req)
		if trace != null:
			trace.append(a)
		return a


static func copy(E, rng_seed: int):
	var C = EngineScript.new()
	C.db = E.db
	C.fx = EffectsScript.new(C)
	C._muted = true
	for k in ["next_uid", "current", "first_seat", "last_seat", "turn_number", "round_number", "direction", "game_over", "winner", "turn_jump", "req_counter", "duo"]:
		C.set(k, E.get(k))
	C.rng.seed = rng_seed
	var m := {}
	for uid in E.units:
		var c = E.units[uid]
		var n = EngineScript.Card.new()
		n.uid = c.uid; n.id = c.id; n.owner = c.owner; n.origin = c.origin; n.is_hero = c.is_hero
		n.token = c.token; n.kept = c.kept; n.layers = c.layers; n.mods = c.mods.duplicate(); n.turn_uses = c.turn_uses
		n.charm_uid = c.charm_uid; n.zone = c.zone; n.max_hp = c.max_hp; n.hp = c.hp; n.atk = c.atk; n.shield = c.shield
		n.summoned_turn = c.summoned_turn; n.attacks_made = c.attacks_made; n.charge = c.charge
		n.temps = c.temps.duplicate(true); n.ability_turn = c.ability_turn; n.uses_left = c.uses_left
		n.used_turn = c.used_turn; n.stored = c.stored; n.reversal = c.reversal; n.doomed = c.doomed
		n.last_src = c.last_src; n.last_tag = c.last_tag
		m[c] = n
		C.units[uid] = n
	for c in m:
		if c.stored != null:
			m[c].stored = m[c.stored]
	for p in E.players:
		var q = EngineScript.Player.new()
		for pr in p.get_property_list():
			if not (pr["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE):
				continue
			var v = p.get(pr["name"])
			match typeof(v):
				TYPE_ARRAY:
					q.set(pr["name"], v.map(func(x): return m[x] if x is Object else x))
				TYPE_DICTIONARY:
					q.set(pr["name"], v.duplicate(true))
				TYPE_OBJECT:
					q.set(pr["name"], m.get(v))
				_:
					q.set(pr["name"], v)
		C.players.append(q)
	return C


## 把看不到的牌洗亂：自己的牌庫；別人的手牌和牌庫混在一起重新發
static func blur(C, seat: int) -> void:
	for p in C.players:
		if p.seat == seat:
			C.shuffle_cards(p.deck)
			continue
		var pool: Array = p.hand + p.deck
		var n: int = p.hand.size()
		C.shuffle_cards(pool)
		p.hand = pool.slice(0, n)
		p.deck = pool.slice(n)
		for c in p.hand:
			c.zone = "hand"
		for c in p.deck:
			c.zone = "deck"


func decide(E, req: Dictionary):
	var seat: int = req["seat"]
	if plan_turn != E.turn_number:
		plan = []
		thinks = 0
		plan_turn = E.turn_number
	if str(req.get("kind", "")) == "action" and E.current == seat:
		var hand: Array = E.players[seat].hand + E.players[seat].stolen
		if plan.is_empty() or hand.any(func(c): return not known.has(c.uid)) or not fits(E, req, plan[0]):
			plan = []
			if thinks < (max_thinks if E.turn_number <= 30 else 1):      # 拖很久的對局就想少一點
				thinks += 1
				think(E, seat)
	if E.current == seat and not plan.is_empty():
		return plan.pop_front()
	return super(E, req)


static func fits(E, req: Dictionary, a) -> bool:
	return typeof(a) == TYPE_DICTIONARY and E.is_legal(req["legal"], a)


func think(E, seat: int) -> void:
	known = {}
	for c in E.players[seat].hand + E.players[seat].stolen:
		known[c.uid] = true
	var best := -INF
	var runs := []
	for i in width:
		var m := Mood.new(_seed * 977 + i + 1, 1)
		if i > 0:
			m.face = [0.0, 40.0, 0.0, 15.0][i % 4]
			m.spread = [6.0, 14.0, 25.0][i % 3]
		_seed += 1
		var tr := []
		var v := rollout(E, seat, m, tr, _turn_seed(E))
		runs.append([v, tr, m])
	runs.sort_custom(func(a, b): return a[0] > b[0])
	for r in runs.slice(0, 3):                             # 前三名換一種洗牌再驗證，避免只是運氣好
		var v2 := replay(E, seat, r[1], _turn_seed(E) + 7)
		var v3: float = (r[0] + v2) / 2.0
		if v3 > best:
			best = v3
			plan = r[1]
	plan = plan.duplicate()


func _turn_seed(E) -> int:
	return E.turn_number * 131 + E.req_counter


func rollout(E, seat: int, m, tr: Array, s: int) -> float:
	var C = copy(E, s)
	blur(C, seat)
	m.trace = tr
	return _play_on(C, seat, m)


## 照著記下來的回答打（合不上的就交給一般電腦）
class Follow extends "res://scripts/core/ai.gd":
	var todo: Array = []
	func decide(E, req: Dictionary):
		if not todo.is_empty():
			if str(req.get("kind", "")) != "action" or (typeof(todo[0]) == TYPE_DICTIONARY and E.is_legal(req["legal"], todo[0])):
				return todo.pop_front()
			todo = []
		return super(E, req)


func replay(E, seat: int, tr: Array, s: int) -> float:
	var C = copy(E, s)
	blur(C, seat)
	var r := Follow.new(s, 1)
	r.todo = tr.duplicate()
	return _play_on(C, seat, r)


func _play_on(C, seat: int, mine) -> float:
	for p in C.players:
		var o := Mood.new(C.turn_number * 31 + p.seat + 5, 1)
		C.set_controller(p.seat, mine if p.seat == seat else o)
	C.resume_turn(seat)
	if mine is Mood:
		mine.trace = null
	C.set_controller(seat, Mood.new(C.turn_number * 17 + 3, 1))
	for i in depth:
		if C.game_over or not C.players[seat].alive:
			break
		C.pass_turn()
		C.take_turn(C.current)
	var v := judge(C, seat)
	C.fx.E = null                  # 引擎和效果互相指著對方，不拆開就永遠不會釋放
	return v


## 這個場面對 seat 有多好
func judge(C, seat: int) -> float:
	var me = C.players[seat]
	if C.game_over:
		return (1000.0 if C.winner == seat else -1000.0) - C.turn_number * (1.0 if C.winner == seat else -1.0)
	if not me.alive:
		return -1000.0 + C.turn_number
	var v := 0.0
	var foes := 0
	for p in C.players:
		if p.alive and p != me:
			foes += 1
	for p in C.players:
		if not p.alive:
			v += 40.0
			continue
		v += side_value(C, p) * (1.0 if p == me else -1.0 / foes)
	return v


func side_value(C, p) -> float:
	var hp: float = p.hero.hp + p.hero.shield * 0.6
	var v: float = hp * 1.2 - maxf(10.0 - hp, 0.0) * 1.5 - p.plague * 0.8
	for u in p.board:
		v += summon_value(C, u)
	v += minf(p.hand.size(), 8) * 2.5 + p.stolen.size() * 2.5 + p.soul * 0.6
	for d in p.devices:
		if d.id == "holy_sword":
			v += p.sword_dmg * 2.0
		else:
			v += 6.0 if d.uses_left < 0 else d.uses_left * 2.0
	if p.faction == "warlock":
		v += minf(C.sac_total(), 9.0) * 1.5
	v += p.disciple_uses * 0.6 + p.heal_count * 0.5
	return v
