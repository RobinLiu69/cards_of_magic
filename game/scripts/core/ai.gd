extends RefCounted
## 啟發式 AI 控制器。decide() 為同步函式（不 await），因此全 AI 對局可以瞬間跑完。
## 只讀取公開資訊與自己的手牌。

var rng := RandomNumberGenerator.new()
var level := 1          # 0 = 簡單（會亂來）、1 = 普通
var _tried := {}
var _tried_turn := -1


const CYCLE := ["pickpocket", "mimicry", "switcheroo", "empty_handed", "eavesdrop", "pass_swap"]

func _init(seed_value := 0, lvl := 1) -> void:
	rng.seed = seed_value if seed_value != 0 else randi()
	level = lvl


func decide(E, req: Dictionary):
	var seat: int = req["seat"]
	match str(req.get("kind", "")):
		"action":
			return choose_action(E, seat, req)
		"unit":
			return choose_unit(E, seat, req)
		"player":
			return choose_player(E, seat, req)
		"option":
			return choose_option(E, seat, req)
		"number":
			return choose_number(E, seat, req)
		"cards":
			return choose_cards(E, seat, req)
		"distribute":
			return choose_distribute(E, seat, req)
		"yesno":
			return choose_yesno(E, seat, req)
		"rps":
			return rng.randi_range(0, 2)
		"claim":
			return choose_claim(E, seat, req)
	return null


# ---------------------------------------------------------------- 評估工具

func summon_value(E, u) -> float:
	if u.is_hero:
		return 0.0
	var v: float = E.eff_atk(u) * 1.5 + maxi(E.eff_hp(u), 0) * 0.5 + u.shield * 0.3
	if E.has_taunt(u):
		v += 2.0
	match u.id:
		"water_spirit", "wood_spirit", "gate_of_light", "arcane_stag", "fire_spirit", "earth_spirit":
			v += 3.0
		"clay_spirit_king", "imp", "underworld_king", "stray_cat", "angel_statue", "blackrock_tower", "pirate_pet", "dread_knight":
			v += 2.0
		"centurion", "watch_ballista", "soul_songstress":
			v += 4.0
		"star_ruin":
			v += 6.0
	if E.has_temp(u, "chained"):
		v *= 0.6
	return v


## 隊友的單位不是敵人
func is_enemy(E, u, seat: int) -> bool:
	return not E.allied(u.owner, seat)


func immune_to(E, u, kind: String, area := false) -> bool:
	var owner = E.players[u.owner]
	if E.has_temp(u, "invincible") or owner.covert or E.has_temp(u, "ward"):
		return true
	if area and owner.barrier:
		return true
	if u.is_hero and E.quest_stage(owner, "evangelism") >= 2 and not owner.board.is_empty():
		return true
	if u.id == "filth_pig" and not u.is_hero and kind == "spell" and owner.plague > 0:
		return true
	return false


## 對單一目標造成 amount 傷害的價值（越高越好；打自己為負）
func damage_score(E, seat: int, u, amount: int, kind := "spell") -> float:
	if amount <= 0:
		return -1.0
	if immune_to(E, u, kind):
		return -50.0
	var total: int = E.eff_hp(u) + u.shield
	if not is_enemy(E, u, seat):
		if u.is_hero:
			return -60.0 - amount * 3
		return -20.0 - summon_value(E, u) * 2
	if u.is_hero:
		if E._cannot_die(u):                       # 被鎖鏈鎖住的英雄死不了：打到剩 1 點就沒有用了
			total = maxi(total - 1, 0)
			if total == 0:
				return 0.5
		var s: float = 12.0 + mini(amount, total) * 1.5 + (20 - E.eff_hp(u)) * 0.4
		if total <= amount and not E._cannot_die(u):
			s += 80.0
		return s
	if total <= amount and not E._cannot_die(u):
		return 25.0 + summon_value(E, u) * 2.0
	return 6.0 + mini(amount, total) * 0.8 + summon_value(E, u) * 0.2


## 直接斬殺英雄值多少：死不了的時候就是浪費
func execute_value(E, u, full: float) -> float:
	return -1.0 if E._cannot_die(u) else full


func best_damage(E, seat: int, amount: int, kind := "spell") -> float:
	var best := -1.0
	for u in E.all_units():
		best = maxf(best, damage_score(E, seat, u, amount, kind))
	return best


func heal_need(E, seat: int, amount: int, exclude_hero := false) -> float:
	var best := 0.0
	var units := []
	for q in E.side_of(E.players[seat]):                # 隊友也算
		units.append_array(E.units_of(q))
	for u in units:
		if exclude_hero and u.is_hero and u.owner == seat:
			continue
		if not E.can_heal_unit(u):
			continue
		var miss: int = u.max_hp - u.hp
		var gain := float(mini(miss, amount))
		if u.is_hero:
			gain *= 1.5
		best = maxf(best, gain)
	return best


func card_value(E, seat: int, c) -> float:
	var d: Dictionary = E.cdef(c.id)
	match d.get("type", ""):
		"summon":
			return float(d.get("health", 0)) * 0.5 + float(d.get("attack", 0)) + 2.0
		"device":
			return 6.0
		"quest":
			return 9.0
	if c.id == "arcane_energy":
		return 2.0
	if c.id == "disrupt" or c.id == "plagiarism":
		return 7.0
	return 4.5


func strongest_enemy(E, seat: int, seats: Array) -> int:
	var best := -1
	var best_v := -9999.0
	for s in seats:
		if E.allied(s, seat):
			continue
		var q = E.players[s]
		var v: float = q.hero.hp + q.hero.shield * 0.5 + q.board.size() * 3 + q.hand.size()
		if v > best_v:
			best_v = v
			best = s
	if best < 0 and not seats.is_empty():
		best = seats[0]
	return best


# ---------------------------------------------------------------- 主動作

func choose_action(E, seat: int, req: Dictionary) -> Dictionary:
	if _tried_turn != E.turn_number:
		_tried_turn = E.turn_number
		_tried = {}
	var p = E.players[seat]
	var legal: Dictionary = req["legal"]
	var best := {"type": "end_turn"}
	var best_s := 0.5
	for uid in legal["play"]:
		var key := "play:%d" % uid
		if _tried.get(key, 0) >= 1:
			continue
		var s := score_play(E, p, E.units[uid]) + noise()
		if s > best_s:
			best_s = s
			best = {"type": "play", "uid": uid}
	for uid in legal["device"]:
		var key2 := "device:%d" % uid
		if _tried.get(key2, 0) >= 1:
			continue
		var s2 := score_device(E, p, E.units[uid]) + noise()
		if s2 > best_s:
			best_s = s2
			best = {"type": "device", "uid": uid}
	for uid in legal["ability"]:
		if _tried.get("ability:%d" % uid, 0) >= 1:
			continue
		var sa := 40.0 if E.units[uid].id == "gate_of_light" else 25.0      # 百夫長：先把人叫齊再指揮
		if sa > best_s:
			best_s = sa
			best = {"type": "ability", "uid": uid}
	if legal["hero_power"]:
		var s3 := score_hero_power(E, p) if _tried.get("power", 0) < (3 if p.faction == "fallen" else 1) else -1.0
		if s3 > best_s:
			best_s = s3
			best = {"type": "hero_power"}
	for uid in legal["revive"]:
		if _tried.get("revive:%d" % uid, 0) >= 1:
			continue
		var s4 := 30.0 if p.hero.hp > 8 else -1.0
		if s4 > best_s:
			best_s = s4
			best = {"type": "revive", "uid": uid}
	for att in legal["attack"]:
		var u = E.units[att]
		var amount: int = E.eff_atk(u)
		var tbest := -999.0
		var tuid := -1
		for t in legal["attack"][att]:
			var ts := damage_score(E, seat, E.units[t], amount + (1 if E.has_temp(E.units[t], "exposed") else 0), "attack")
			if ts > tbest:
				tbest = ts
				tuid = t
		if tuid >= 0 and tbest > 0:
			var s5 := 20.0 + tbest * 0.3 + noise()
			if level == 0 and rng.randf() < 0.25:
				s5 = 0.0
			if s5 > best_s:
				best_s = s5
				best = {"type": "attack", "attacker": att, "target": tuid}
	var bt: String = best["type"]
	if bt == "hero_power":
		_tried["power"] = _tried.get("power", 0) + 1
	if bt == "play" or bt == "device" or bt == "revive" or bt == "ability":
		var k := "%s:%d" % [bt, best["uid"]]
		_tried[k] = _tried.get(k, 0) + 1
	return best


func noise() -> float:
	if level == 0:
		return rng.randf_range(-12.0, 12.0)
	return rng.randf_range(-1.5, 1.5)


## 靈能計畫：這回合值得從血量換多少靈能。回傳 [點數, 分數]
func soul_plan(E, p) -> Array:
	var cap: int = E.soul_from_hp(p)
	if cap <= 0:
		return [0, -1.0]
	var danger := incoming(E, p.seat)
	var best := [0, -1.0]
	for c in p.hand:
		var cost := int(E.SOUL_COST.get(c.id, 0))
		var lack: int = cost - p.soul
		if cost <= 0 or lack <= 0 or lack > cap or (p.board.size() >= E.MAX_BOARD and E.ctype(c) == "summon"):
			continue
		var gain := score_card(E, p, c)
		if gain < 20.0:
			continue
		var left: int = p.hero.hp - lack
		var pain := lack * 1.6 + maxf(danger + 5.0 - left - p.hero.shield, 0.0) * 4.0 + maxf(9.0 - left, 0.0) * 3.0
		var v := gain - pain
		if v > best[1]:
			best = [lack, v]
	if best[0] > 0 and p.hero.hp >= E.MAX_HP * 0.8 and danger < 6.0:      # 還很健康：一次換滿，多叫幾個
		best[0] = cap
	return best


func score_hero_power(E, p) -> float:
	if E.hero_is(p, "fallen_warrior"):
		var plan := soul_plan(E, p)
		if plan[0] > 0 and plan[1] > 8.0:
			_tried["soul"] = plan[0]
			return 36.0 + plan[1] * 0.2
		_tried["soul"] = 0
		var back: int = E.soul_to_hp(p)
		if back > 0 and p.hero.hp + p.hero.shield <= incoming(E, p.seat) + 4.0:
			return 3.0                            # 該做的都做完了，把剩下的靈能換成命
		if p.soul >= 12 and p.hero.hp < E.MAX_HP:
			return 2.0
		return -1.0
	if E.hero_is(p, "laike"):                 # 手上沒什麼能打的才換牌；血太少就不付這個代價
		if p.hero.hp <= E.LAIKE_COST + 2:
			return -1.0
		for c in p.hand:
			if E.can_play_card(p, c) and score_play(E, p, c) > 6.0:
				return -1.0
		return 5.0
	for c in p.hand:
		if E.ctype(c) == "spell" and E.can_play_card(p, c):
			return 45.0
	return -1.0


func score_play(E, p, c) -> float:
	var s0 := score_card(E, p, c)
	if p.cards_played > 14 and c.id in CYCLE:             # 連鎖夠長就收手，別讓大家等
		s0 -= (p.cards_played - 14) * 4.0
	if c.zone != "stolen":
		return s0
	s0 = s0 + 4.0 if E.can_play_card(p, c) else -1.0      # 偷來的先用
	if E.can_bluff(p, c):
		var b: Array = best_claim(E, p, E.claim_ids(p), c.id)
		s0 = maxf(s0, float(b[1]) * 0.75)
	return s0


## 宣稱哪張牌最划算：[id, 分數]
func best_claim(E, p, ids: Array, _real: String) -> Array:
	var best := ["", -1.0]
	for cid in ids:
		var v := score_card(E, p, E.probe_card(cid, p.seat)) + noise() * 2.0
		if v > best[1]:
			best = [cid, v]
	return best


func choose_claim(E, seat: int, req: Dictionary) -> String:
	var b: Array = best_claim(E, E.players[seat], req["ids"], str(req["card"]))
	return str(b[0])


func score_card(E, p, c) -> float:
	var seat: int = p.seat
	var d: Dictionary = E.cdef(c.id)
	match d.get("type", ""):
		"summon":
			var s := 40.0 + float(d.get("attack", 0)) * 2.0 + float(d.get("health", 0))
			match c.id:
				"underworld_king":
					s += 25.0 if E.sac_total() >= E.KING_WAKE else 0.0
				"imp":
					s += mini(E.sac_total(), 8) * 2.0
				"light_wisp":
					s += 8.0 if heal_need(E, seat, 5) >= 3 else 0.0
				"gate_of_light":
					s += 15.0
				"twin_demon":
					s += 10.0
				"stray_cat":
					s += mini(E.plague_total(), 10) * 2.0
				"stealing_hand":
					s += 12.0 if not E.hand_steal_seats(seat).is_empty() else 0.0
				"blackrock_tower", "pirate_pet":
					s += 10.0
				"centurion", "watch_ballista":
					s += 8.0 + p.board.size() * 2.0
				"soul_songstress":
					s += 10.0
				"star_ruin":
					s += 15.0
				"devourer":
					var prey := -1.0
					for u in E.all_summons():
						if is_enemy(E, u, seat):
							prey = maxf(prey, damage_score(E, seat, u, 6, "effect"))
					s += prey * 0.8 if prey > 0 else -14.0
			s -= int(E.ENERGY_COST.get(c.id, 0)) * 3.0
			if E.SOUL_COST.has(c.id):
				s -= soul_price(E, p, c)
			return s
		"device":
			match c.id:
				"crow_doctor_mask":
					return 55.0 if (p.plague > 0 or p.faction == "plague") else 30.0
				"doom_necklace":
					return 40.0
				"trade_guide":
					return 60.0
			return 50.0
		"quest":
			return 100.0
	return score_spell(E, p, c)


## 召喚亡魂要付出的代價：靈能或犧牲，取划算的那個
func soul_price(E, p, c) -> float:
	var by_soul: float = int(E.SOUL_COST[c.id]) * 1.5
	var rank: int = E.soul_rank(c)
	if not E.can_offer(p, rank):
		return by_soul
	var lose := 0.0
	var used := []
	for r in E.OFFERING[rank]:
		var pool: Array = E.souls_on_board(p, r).filter(func(u): return not (u in used))
		pool.sort_custom(func(x, y): return offer_loss(E, x) < offer_loss(E, y))
		used.append(pool[0])
		lose += offer_loss(E, pool[0])
	return minf(by_soul, lose * 2.0) if E.can_pay_soul(p, c) else lose * 2.0


func offer_loss(E, u) -> float:
	return summon_value(E, u) - (6.0 if u.id == "soul_warhorse" else 0.0) - (1.5 if u.attacks_made > 0 else 0.0)


## 這回合打得出攻擊的手下（加上猛攻以後）
func strikers(E, p) -> int:
	return p.board.filter(func(u): return E.active(u) and u.attacks_made == 0 and (u.summoned_turn != E.turn_number or E.has_charge(u))).size()


func score_spell(E, p, c) -> float:
	var seat: int = p.seat
	match c.id:
		"fireball":
			return 10.0 + best_damage(E, seat, 4 + E.count_board(p, "fire_spirit")) * 0.8
		"greater_fireball":
			return best_damage(E, seat, 10) * 0.8 - 6.0
		"water_ball":
			return 14.0 + best_damage(E, seat, 1) * 0.4
		"tidal_wave":
			return area_player_score(E, seat, 3, true) - 6.0
		"absorb":
			return 14.0 + heal_need(E, seat, 3) * 3.0
		"flourish":
			return 12.0 if p.board.size() >= 2 else 4.0
		"blow_away":
			var bv := 0.0
			for u in E.all_summons():
				if is_enemy(E, u, seat):
					bv = maxf(bv, summon_value(E, u))
			return bv * 2.5 - 4.0 if bv >= 5.0 else -1.0
		"storm":
			var n := 0
			for s in E.other_alive_seats(seat):
				if not E.players[s].hand.is_empty():
					n += -1 if E.allied(s, seat) else 1
			return 6.0 + n * 6.0
		"rockfall":
			return area_player_score(E, seat, E.fx.ROCK, false)
		"stone_skin":
			return 4.0 + E.units_of(p).size() * 2.0
		"shadow_strike":
			var x: int = mini(E.sac_total(), 8)
			return best_damage(E, seat, x) * 0.8 if x > 0 else -1.0
		"soul_drain":
			var best := -1.0
			for u in E.all_units():
				if E.eff_hp(u) > E.fx.DRAIN_MAX or immune_to(E, u, "spell"):
					continue
				if is_enemy(E, u, seat):
					best = maxf(best, execute_value(E, u, 120.0) if u.is_hero else 30.0 + summon_value(E, u) * 2.0)
				elif not u.is_hero and u.owner == seat:
					best = maxf(best, 6.0)
			return best
		"soul_chain":
			for dv in E.all_devices():
				if is_enemy(E, dv, seat) and dv.id != "holy_sword":
					return 30.0
			return -1.0
		"wither":
			return 6.0 + best_damage(E, seat, 3) * 0.8
		"fel_overload":
			return 22.0 if p.hero.hp > 10 else -1.0
		"raise_dead":
			var cnt := 0
			for sc in p.sacrificed:
				if E.ctype(sc) == "summon":
					cnt += 1
			return 20.0 + 8.0 * mini(cnt, 3) if cnt > 0 else -1.0
		"redemption":
			return 35.0
		"sanctuary":
			return 8.0 if not p.board.is_empty() else -1.0
		"judgment":
			var ts: Array = E.fx.judgment_targets()
			if ts.is_empty():
				return 12.0
			var jb := -1.0
			for u in ts:
				if is_enemy(E, u, seat):
					jb = maxf(jb, 35.0 + summon_value(E, u) * 2.0 if not u.is_hero else execute_value(E, u, 150.0))
			return jb
		"hope":
			return 8.0 + heal_need(E, seat, 2) * 3.0
		"guidance":
			return 1.0
		"heal":
			if p.plague >= 2:
				return 22.0
			var hn := heal_need(E, seat, 5, true)
			return 8.0 + hn * 3.0 if hn > 0 else -1.0
		"manna":
			return 15.0
		"divine_protection":
			return 25.0 if p.hero.shield == 0 else 15.0
		"wisdom":
			return 22.0
		"barrier":
			return 6.0
		"arcane_charge":
			return 12.0 + best_damage(E, seat, 1) * 0.5
		"foresight":
			return 24.0
		"arcane_missiles":
			return 8.0 + p.energy_discarded * 5.0
		"arcane_cleave":
			var e: int = mini(3, E.energy_available(p))
			return best_damage(E, seat, e * E.fx.CLEAVE) * 0.8 - e
		"arcane_energy":
			for hc in p.hand:
				if E.ENERGY_COST.has(hc.id) or hc.id == "arcane_cleave":
					return 3.0
			for dv in p.devices:
				if dv.id == "arcane_gun":
					return 3.0
			return 8.0 + best_damage(E, seat, 1) * 0.4
		"sudden_death":
			var sb := -1.0
			for u in E.all_units():
				var q = E.players[u.owner]
				var amt: int = 4 + q.plague * 2
				if u.is_hero:
					amt = int(amt / 2.0)
				sb = maxf(sb, damage_score(E, seat, u, amt))
			return sb * 0.8
		"weather_vane":
			return 3.0
		"pestilence":
			if E.has_device(p, "crow_doctor_mask") or E.count_board(p, "stray_cat") > 0:
				return 15.0
			return -1.0
		"sick_leave":
			return 22.0
		"bestow":
			return 18.0 + 4.0 * mini(3, p.plague)
		"spread_fear":
			return 8.0
		"plague_reversal":
			return 10.0 if p.plague >= 2 else -1.0
		"pandemic":
			return 35.0 if E.has_device(p, "crow_doctor_mask") else 22.0
		"mutation":
			var mp := 0
			for s in E.foe_seats(seat):
				mp = maxi(mp, E.players[s].plague)
			return 12.0 + 4.0 * mp if mp >= 2 else -1.0
		"bio_spread":
			var mu := 0
			for s in E.foe_seats(seat):
				mu = maxi(mu, E.units_of(E.players[s]).size())
			return 14.0 + 3.0 * mu
		# 詐術術師
		"pickpocket":
			return 34.0
		"mimicry":
			return 33.0
		"switcheroo":
			return 36.0
		"eavesdrop":
			return 12.0
		"robbery":
			return 14.0 if p.robbery == 0 else 2.0
		"pass_swap":
			return 9.0 if p.deck.size() <= 2 and p.discard.size() >= 5 else -1.0
		"covert_action":
			var threat := 0
			for u in E.all_units():
				if is_enemy(E, u, seat) and not u.is_hero:
					threat += E.eff_atk(u)
			if threat >= p.hero.hp + p.hero.shield - 2:          # 下一輪可能會被打死：躲一回合
				return 70.0
			return 26.0 if p.board.is_empty() and p.hand.size() <= 3 else 0.6
		"empty_handed":
			return 28.0
		# 夢境行者
		"nm_pursuit":
			var pb := -1.0
			for u in E.all_units():
				if is_enemy(E, u, seat) and E.eff_hp(u) + u.shield <= 1:
					pb = maxf(pb, damage_score(E, seat, u, 1))
			return pb * 0.9 - nightmare_fear(E, p, c.id) if pb > 0 else -1.0
		"nm_scorned":
			return 34.0 - nightmare_fear(E, p, c.id)
		"nm_shackle":
			var sv := 0.0
			for u in E.all_summons():
				if is_enemy(E, u, seat) and not E.has_temp(u, "chained"):
					sv = maxf(sv, summon_value(E, u))
			return sv * 2.2 - nightmare_fear(E, p, c.id) if sv >= 8.0 else -1.0
		"nm_wall":
			return 16.0 + incoming(E, seat) * 1.6 - nightmare_fear(E, p, c.id)
		"nm_witness":
			return 20.0 + incoming(E, seat) * 1.2 - nightmare_fear(E, p, c.id) if p.witness_hp <= 0 else -1.0
		"nm_abyss":
			return 6.0 + incoming(E, seat) - nightmare_fear(E, p, c.id)
		"nm_fortune":
			for hc in p.hand:
				if hc.id in ["sd_flowers", "sd_tech", "sd_cake", "sd_kiss"]:
					return 24.0 - nightmare_fear(E, p, c.id)
			return -1.0
		"sd_cake":
			return 14.0 + (E.MAX_HP - p.hero.hp) * 1.2
		"sd_kiss":
			return 12.0 + mini(E.MAX_HP - p.hero.hp, 5) * 2.5
		"sd_flowers":
			return 38.0
		"sd_haven":
			return 18.0 + incoming(E, seat) * 0.8
		"sd_feast":
			return 14.0 if E.side_of(p).any(func(q): return q != p and not E.hand_locked(q)) else 1.5      # 隊友能抽四張
		"sd_tech":
			return 46.0
		"sd_sorrow":
			for hc in p.hand:
				if hc.id == "nm_scorned":
					return 30.0
			return 6.0
		"interlude":
			return 5.0
		# 隕落戰士
		"onslaught":
			var k := strikers(E, p)
			return 18.0 + k * 5.0 if k >= 2 else -1.0
		"armor_plating":
			var hit := incoming(E, seat)
			return 10.0 + hit * 1.8 if hit >= 6.0 and p.plates.is_empty() else -1.0
		"soul_harvest":
			var hb := -1.0
			for s in E.fx.harvest_seats(seat):
				var hv := 0.0
				for u in E.players[s].board.slice(0, 3):
					hv += maxf(damage_score(E, seat, u, 2), 0.0) * 0.6 + 2.0
				hb = maxf(hb, hv)
			return hb
		"shadow_raid":
			var rb := -1.0
			for u in E.all_units():
				rb = maxf(rb, damage_score(E, seat, u, E.fx.raid_damage(u)))
			return rb * 0.8
		"dusk":
			return 26.0 if p.board.is_empty() else 20.0
		"united_will":
			var draws: int = E.fx.will_count(p)
			return 6.0 + draws * 7.0 if draws >= 2 else -1.0
	return 10.0


## 代價對現在的血量來說有多痛
func nightmare_fear(E, p, id: String) -> float:
	var left: int = p.hero.hp - E.dream_cost(p, id)
	return 4.0 + maxf(14.0 - left, 0.0) * 2.2


## 敵人現有召喚物的總攻擊力（粗估下一輪會受到的傷害）
func incoming(E, seat: int) -> float:
	var n := 0.0
	for u in E.all_summons():
		if is_enemy(E, u, seat) and E.active(u):
			n += E.eff_atk(u)
	return minf(n, 20.0)


func incoming_from(E, seat: int) -> float:
	var n := 0.0
	for u in E.players[seat].board:
		n += E.eff_atk(u)
	return n


func area_player_score(E, seat: int, amount: int, include_hero: bool) -> float:
	var best := -1.0
	for q in E.alive_players():
		if E.allied(q.seat, seat):
			continue
		var s := 0.0
		var units: Array = E.units_of(q) if include_hero else q.board
		for u in units:
			if immune_to(E, u, "spell", true):
				continue
			s += maxf(damage_score(E, seat, u, amount), 0.0) * 0.6
		best = maxf(best, s)
	return best


func score_device(E, p, d) -> float:
	var seat: int = p.seat
	match d.id:
		"flame_totem":
			var diff := 0.0
			for u in E.all_units():
				if u.id == "fire_spirit":
					continue
				diff += (1.0 if is_enemy(E, u, seat) else -1.2)
				if not u.is_hero and E.eff_hp(u) + u.shield <= 1:
					diff += (3.0 if is_enemy(E, u, seat) else -3.0)
			return diff * 5.0 if diff > 0 else -1.0
		"stream_totem":
			return 8.0
		"moss_totem":
			return 15.0 if not p.board.is_empty() else 5.0
		"hurricane_totem":
			return 10.0 if p.hand.size() <= 2 else -1.0
		"rockslide_totem":
			return 5.0 + best_damage(E, seat, 2, "effect") * 0.7
		"doom_necklace":
			return 18.0
		"arcane_battery":
			for hc in p.hand:
				if E.ENERGY_COST.has(hc.id) or hc.id == "arcane_cleave":
					return 12.0
			return 4.0
		"old_tome":
			return 25.0
		"arcane_gun":
			return best_damage(E, seat, 4, "effect") * 0.8 - 2.0
		"quack_luggage":
			return 25.0 if p.hero.hp <= 15 else 14.0
		"terminal_care":
			return 20.0 if p.plague >= 4 and p.hand.size() <= 2 and p.board.is_empty() else -1.0
		"gas_device":
			var gp := 0
			for s in E.foe_seats(seat):
				gp = maxi(gp, E.players[s].plague)
			return 15.0 + 4.0 * mini(gp, E.GAS_MAX) if gp >= 2 else -1.0
		"holy_sword":
			var sb := -1.0
			for u in E.all_summons():
				sb = maxf(sb, damage_score(E, seat, u, p.sword_dmg, "effect"))
			return 10.0 + sb * 0.6 if sb > 0 else -1.0
		"blessed_disciple":
			return 14.0
		"silent_disciple":
			return 16.0
		"demon_gift":
			for sc in p.stolen:
				if E.can_play_card(p, sc):
					return 45.0
			return -1.0
		"refractor":
			for hc in p.hand:
				if hc.id in ["stealing_hand", "switcheroo", "empty_handed"]:
					return 52.0
			return 6.0
		"silver_spear":
			return 24.0 + best_damage(E, seat, 3, "effect") * 0.5          # 趁攻擊之前先打出破綻
		"rally_horn":
			return 38.0
		"morph_device":
			return 12.0 + best_damage(E, seat, E.fx.morph_damage(d), "effect") * 0.8
	return 5.0


# ---------------------------------------------------------------- 目標選擇

func choose_unit(E, seat: int, req: Dictionary) -> int:
	var ts: Array = req["targets"]
	var intent: String = req.get("intent", "")
	var amount: int = int(req.get("amount", 0))
	var best := -1
	var best_s := -99999.0
	for uid in ts:
		var u = E.units[uid]
		var s := unit_score(E, seat, u, intent, amount, req)
		if s > best_s:
			best_s = s
			best = uid
	if best < 0 and not ts.is_empty():
		best = ts[0]
	return best


func unit_score(E, seat: int, u, intent: String, amount: int, req: Dictionary) -> float:
	var own: bool = not is_enemy(E, u, seat)
	match intent:
		"damage", "damage_area":
			return damage_score(E, seat, u, maxi(amount, 1))
		"sudden_death":
			var q = E.players[u.owner]
			var amt: int = 4 + q.plague * 2
			if u.is_hero:
				amt = int(amt / 2.0)
			return damage_score(E, seat, u, amt)
		"heal":
			if not E.can_heal_unit(u):
				return -50.0
			var miss: int = u.max_hp - u.hp
			var g := float(mini(miss, maxi(amount, 1)))
			if u.is_hero:
				g *= 1.5
			return g if own else -g - 5.0
		"shackle":
			if own or E.has_temp(u, "chained"):
				return -30.0
			return 1.0 if u.is_hero else 5.0 + summon_value(E, u)
		"buff", "protect":
			if not own:
				return -20.0 - summon_value(E, u)
			return summon_value(E, u) + (0.5 if not u.is_hero else 0.0)
		"bounce":
			if own:
				return -10.0 - summon_value(E, u)
			return summon_value(E, u)
		"kill":
			if own:
				return -100.0 if u.is_hero else -10.0 - summon_value(E, u)
			return execute_value(E, u, 200.0) if u.is_hero else 10.0 + summon_value(E, u)
		"spirit_cost", "sacrifice_own":
			return -summon_value(E, u)
		"soul_offer":
			return -offer_loss(E, u)
		"raid":
			return damage_score(E, seat, u, amount * 3 if E.has_temp(u, "exposed") else amount)
		"devour":
			return damage_score(E, seat, u, amount, "effect")
		"order":
			return float(E.eff_atk(u)) + (3.0 if u.id in ["star_ruin", "dread_knight"] else 0.0)
		"charm":
			return (50.0 + E.eff_hp(u) * 0.5 + incoming_from(E, u.owner)) if u.is_hero else summon_value(E, u)
		"device_target":
			if own:
				return -30.0
			return 10.0 + (5.0 if u.uses_left != 0 else 0.0)
		"reversal":
			if not own:
				return -10.0
			return 5.0 if u.is_hero else summon_value(E, u) * 0.2
	return (5.0 if not own else -5.0)


func choose_player(E, seat: int, req: Dictionary) -> int:
	var seats: Array = req["seats"]
	var intent: String = req.get("intent", "")
	var best := -1
	var best_s := -99999.0
	for s in seats:
		var q = E.players[s]
		var own: bool = E.allied(s, seat)
		var mate: bool = own and s != seat
		var v := 0.0
		match intent:
			"plague_add", "mutation", "gas", "bio_spread":
				if own:
					v = -50.0
				else:
					v = q.hero.hp * 0.5 + q.board.size() * 2.0
					if intent == "mutation" or intent == "gas":
						v += q.plague * 5.0
					if intent == "gas" and q.hero.hp <= mini(q.plague, E.GAS_MAX) * 2:
						v += 60.0
					if intent == "bio_spread":
						v += E.units_of(q).size() * 4.0
			"damage_area":
				v = -100.0 if own else area_one(E, seat, q, int(req.get("amount", 3)), true)
			"damage_area_summons":
				v = -100.0 if own else area_one(E, seat, q, int(req.get("amount", 3)), false)
			"cleanse":
				v = (40.0 if mate else 50.0) if own else -q.plague
			"draw_other":
				v = 50.0 if mate else -(q.hero.hp + q.board.size() * 3.0)
			"steal_hand", "steal_deck", "steal_discard", "peek_hand":
				v = q.hand.size() * 1.5 + q.hero.hp * 0.3 + rng.randf_range(0.0, 6.0) - (60.0 if mate else 0.0)
			"eavesdrop":
				v = (-2.0 if own else q.hero.hp * 0.3) + rng.randf_range(0.0, 3.0)
			"heal_other":
				v = 50.0 if mate else -(q.hero.hp + q.board.size() * 3.0)
			"abyss":
				v = (4.0 if mate else 10.0) if own else (6.0 if q.faction in ["arcane", "elemental"] else 0.0)
			"bear_ask":
				v = q.hero.hp + (100.0 if mate else 0.0)
			"discard_other", "rps_target":
				v = q.hand.size() * 2.0 + q.hero.hp * 0.2 - (60.0 if mate else 0.0)
			_:
				v = -50.0 if own else q.hero.hp * 0.5 + q.board.size() * 2.0
		if v > best_s:
			best_s = v
			best = s
	if intent == "bear_ask" and (E.players[seat].hero.hp > 14 or _tried.get("bear", 0) >= 1):
		return -1                             # 不要每張惡夢都去煩別人
	if intent == "bear_ask":
		_tried["bear"] = 1
	if best < 0 and not seats.is_empty():
		best = seats[0]
	return best


func area_one(E, seat: int, q, amount: int, include_hero: bool) -> float:
	var s := 0.0
	var units: Array = E.units_of(q) if include_hero else q.board
	for u in units:
		s += maxf(damage_score(E, seat, u, amount), 0.0)
	return s


func choose_option(E, seat: int, req: Dictionary) -> int:
	var p = E.players[seat]
	var n: int = req.get("options", []).size()
	match str(req.get("intent", "")):
		"wisp":
			return 1 if p.plague > 0 else 0
		"heal_mode":
			return 1 if p.plague >= 2 else 0
		"manna":
			if heal_need(E, seat, 3) >= 2:
				return 0
			for u in p.board:
				if u.hp < u.max_hp and E.can_heal_unit(u):
					return 2
			return 1
		"luggage":
			return 0 if p.hero.hp <= 14 else 1
		"rescue":                             # 救隊友；救敵人只在還有其他對手時划算（救完輪到自己）
			var who := int(req.get("dying", seat))
			return 0 if E.allied(who, seat) or (not E.teams_on() and E.foe_seats(seat).size() > 1) else n - 1
		"pigeon_mode":
			if not req.get("can_summon", false):
				return 0
			return 1 if E.hero_is(p, "sadin") or rng.randf() < 0.4 else 0
		"bluff_mode":
			if not req.get("can_open", false):
				return 0
			var c = E.units[int(req["uid"])]
			var b: Array = best_claim(E, p, E.claim_ids(p), c.id)
			var own_v := score_card(E, p, c)
			if c.id == "pigeon":
				own_v -= 25.0
			var prize: bool = E.hero_is(p, "sadin") and p.bluff_turn != E.turn_number      # 這回合還能靠騙成功抽一張
			if float(b[1]) > own_v + (3.0 if prize else 8.0) and rng.randf() < 0.75:
				return 1
			return 1 if rng.randf() < (0.25 if prize else 0.12) else 0
		"soul_pay":
			var cc = E.probe_card(str(req["card"]), seat)
			var by_soul: float = int(E.SOUL_COST[cc.id]) * 1.5
			return 1 if soul_price(E, p, cc) < by_soul else 0
		"soul_mode":
			return maxi((req["modes"] as Array).find("up" if int(_tried.get("soul", 0)) > 0 else "back"), 0)
		"steal_source":
			return rng.randi_range(0, n - 1)
		"morph_mod":
			var mods: Array = req.get("mods", [])
			for k in ["power", "again", "shield", "burst", "guard"]:
				if k in mods and rng.randf() < 0.75:
					return mods.find(k)
			return 0
	return 0 if n > 0 else -1


func choose_number(E, seat: int, req: Dictionary) -> int:
	var mn: int = int(req.get("min", 0))
	var mx: int = int(req.get("max", 0))
	match str(req.get("intent", "")):
		"soul_up":
			return clampi(int(_tried.get("soul", 0)), mn, mx)
		"soul_back":
			return mn if int(_tried.get("soul", 0)) > 0 else mx
		"plague_pass":
			var p = E.players[seat]
			if E.has_device(p, "crow_doctor_mask"):
				return mx
			var loss := mx
			if E.ubuntu_active() and p.hero.hp < 15:
				loss *= 2
			if p.hero.hp + p.hero.shield - loss >= 10 and mx <= 4:
				return mx
			return mn
	return mx


func choose_cards(E, seat: int, req: Dictionary):
	if str(req.get("intent", "")) == "view":
		return []
	var infos: Array = req.get("cards", [])
	var mn: int = int(req.get("min", 0))
	var mx: int = int(req.get("max", 1))
	var intent: String = req.get("intent", "")
	var scored := []
	for ci in infos:
		var c = E.units[int(ci["uid"])]
		var v := card_value(E, seat, c)
		match intent:
			"sacrifice_cost":
				match c.id:
					"wither":
						v = -10.0
					"wraith":
						v = -5.0
					"twin_demon":                 # 只要獻祭一張時，手上的另一隻會被一起帶走
						var twins := infos.filter(func(x): return x["id"] == c.id).size()
						v = -5.0 if mx >= 2 or twins < 2 else 2.0
					"rabbit":
						v = -6.0 if E.hero_is(E.players[seat], "professor_elun") else 0.5
			"revive":
				var d: Dictionary = E.cdef(c.id)
				v = -(float(d.get("attack", 0)) * 2.0 + float(d.get("health", 0)))
		scored.append([v, int(ci["uid"])])
	var keep_high := intent in ["keep", "steal_pick", "eavesdrop"]
	scored.sort_custom(func(a, b): return a[0] > b[0] if keep_high else a[0] < b[0])
	var n := mn
	if intent == "rally" and not infos.is_empty():
		var order := ["soul_archer", "soul_footman", "soul_shieldman", "soul_warhorse", "soul_shard"]
		scored.sort_custom(func(a, b): return order.find(E.units[a[1]].id) < order.find(E.units[b[1]].id))
	if intent in ["revive", "eavesdrop"] and mx > 0:
		n = maxi(mn, 1)
	n = clampi(n, mn, mx)
	var out := []
	for i in n:
		out.append(scored[i][1])
	return out


func choose_distribute(E, seat: int, req: Dictionary) -> Array:
	var ts: Array = req["targets"]
	var total: int = int(req.get("total", 0))
	if str(req.get("intent", "")) == "shield":
		var hu: int = E.players[seat].hero.uid
		var pick: int = hu if hu in ts else int(ts[0])
		var same := []
		for i in total:
			same.append(pick)
		return same
	var remaining := {}
	for uid in ts:
		var u = E.units[uid]
		remaining[uid] = E.eff_hp(u) + u.shield
	var out := []
	for i in total:
		var best = ts[0]
		var best_s := -99999.0
		for uid in ts:
			var u = E.units[uid]
			if not is_enemy(E, u, seat) or immune_to(E, u, "spell"):
				continue
			if remaining[uid] <= 0:
				continue
			var s := 0.0
			if u.is_hero:
				s = 10.0 + (20 - remaining[uid]) * 0.5
				if remaining[uid] <= 1:
					s += 80.0
			else:
				s = 30.0 + summon_value(E, u) - remaining[uid] * 4.0
			if s > best_s:
				best_s = s
				best = uid
		out.append(best)
		remaining[best] = remaining.get(best, 0) - 1
	return out


func choose_yesno(E, seat: int, req: Dictionary) -> bool:
	match str(req.get("intent", "")):
		"counter":
			for uid in req.get("targets", []):
				var u = E.units.get(int(uid))
				if u != null and not is_enemy(E, u, seat):
					return true
			return str(req.get("spell", "")) in ["pandemic", "mutation", "judgment", "greater_fireball", "raise_dead", "united_will", "onslaught"]
		"call_bluff":
			var claim := str(req.get("spell", ""))
			var odds := 0.28
			if claim in ["greater_fireball", "judgment", "raise_dead", "tidal_wave", "sudden_death", "soul_drain", "underworld_king", "star_ruin", "soul_songstress", "sd_tech", "sd_flowers"]:
				odds = 0.45
			if E.players[seat].hero.hp <= 8:
				odds += 0.12
			return rng.randf() < odds
		"plagiarize":
			var sp := str(req.get("spell", ""))
			return sp not in ["interlude", "guidance", "pestilence", "weather_vane", "arcane_energy", "disrupt", "sd_sorrow", "nm_fortune", "eavesdrop", "pass_swap", "robbery"]
		"bear_cost":                          # 只有自己很健康、對方不是最大威脅時，偶爾做個人情
			var me = E.players[seat]
			var asker := int(req.get("caster", -1))
			if asker >= 0 and E.allied(asker, seat):          # 隊友開口：血比較多的人扛
				return me.hero.hp - int(req.get("amount", 0)) >= 8 and me.hero.hp >= E.players[asker].hero.hp
			if E.alive_players().size() <= 2 or me.hero.hp - int(req.get("amount", 0)) < 12:
				return false
			return strongest_enemy(E, seat, E.alive_seats()) != int(req.get("caster", -1)) and rng.randf() < 0.4
		"wisdom_discard":
			var p = E.players[seat]
			if E.energy_in_hand(p) >= 2:
				return true
			for hc in p.hand:
				if E.ENERGY_COST.has(hc.id):
					return false
			return true
	return true
