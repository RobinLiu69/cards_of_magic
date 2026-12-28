extends RefCounted
## 卡牌效果。每張法術可定義：
##   c_<id>(ctx) -> bool   選擇目標與代價（可取消；ctx.second = 第二次觸發，只重選目標；貝爾（ctx.pay_again）連代價也要再付）
##   p_<id>(ctx)           支付代價（只做一次；貝爾的第二次會再付）
##   a_<id>(ctx)           結算效果
## 裝置：d_c_<id>(ctx) -> bool、d_a_<id>(ctx)

const CLEAVE := 3                  # 奧能劈斬：每張能量的傷害
const DRAIN_MAX := 4               # 靈魂汲取：血量在這個數字以下才能獻祭
const RAISE_MAX := 16              # 死靈重現：復生的召喚物血量總和
const JUDGE_MAX := 4               # 審判：血量在這個數字以下就能斬殺
const ROCK := 4                    # 落石術的傷害
const ELEM_NAMES := {"fire": "火", "water": "水", "wood": "木", "wind": "風", "earth": "土"}

var E


func _init(engine) -> void:
	E = engine


# ---------------------------------------------------------------- 分派

func choose(ctx: Dictionary) -> bool:
	var m := "c_" + str(ctx["id"])
	if has_method(m):
		return await call(m, ctx)
	return true


func pay(ctx: Dictionary) -> void:
	var m := "p_" + str(ctx["id"])
	if has_method(m):
		await call(m, ctx)


func apply(ctx: Dictionary) -> void:
	var m := "a_" + str(ctx["id"])
	if has_method(m):
		await call(m, ctx)


func dev_choose(ctx: Dictionary) -> bool:
	var m := "d_c_" + str(ctx["id"])
	if has_method(m):
		return await call(m, ctx)
	return true


func dev_apply(ctx: Dictionary) -> void:
	var m := "d_a_" + str(ctx["id"])
	if has_method(m):
		await call(m, ctx)


# ---------------------------------------------------------------- 可否使用

func can_play(p, c, recast := false) -> bool:
	if not p.alive:
		return false
	if E.has_temp(p.hero, "silenced"):
		return false
	var others: Array = p.hand.filter(func(x): return x != c)
	if E.DREAM_COST.has(c.id) and p.witness_hp <= 0 and not E.has_temp(p.hero, "invincible") and p.hero.hp <= E.dream_cost(p, c.id):
		return false                         # 代價會要了自己的命
	if E.SOUL_COST.has(c.id) and p.soul < int(E.SOUL_COST[c.id]):
		return false                         # 靈能不夠
	match c.id:
		"greater_fireball":
			return not E.spirits_for(p, "fire").is_empty()
		"tidal_wave":
			return not E.spirits_for(p, "water").is_empty()
		"flourish":
			return not E.spirits_for(p, "wood").is_empty()
		"storm":
			return not E.spirits_for(p, "wind").is_empty()
		"stone_skin":
			return not E.spirits_for(p, "earth").is_empty()
		"blow_away", "sanctuary", "rockfall":
			return not E.all_summons().is_empty()
		"soul_drain":
			return not soul_drain_targets().is_empty()
		"soul_chain":
			return not others.is_empty() and not E.all_devices().is_empty()
		"raise_dead":
			return others.size() >= 2 and p.board.size() < E.MAX_BOARD
		"redemption":
			return p.board.size() < E.MAX_BOARD and not redemption_pool(p).is_empty()
		"bestow":
			return p.plague > 0 and not E.other_alive_seats(p.seat).is_empty()
		"pandemic":
			return not others.is_empty()
		"disrupt", "plagiarism":
			return false
		"pickpocket":
			return not E.deck_steal_seats(p.seat).is_empty()
		"mimicry":
			return not mimicry_seats(p.seat).is_empty()
		"pass_swap":
			return not (p.deck.is_empty() and p.discard.is_empty())
		"switcheroo":
			return not E.hand_steal_seats(p.seat).is_empty()
		"covert_action":
			return not p.acted or recast
		"empty_handed":
			return p.hand.size() > 5
		"nm_scorned", "sd_flowers":
			return p.board.size() < E.MAX_BOARD
		"sd_kiss":
			return not E.other_alive_seats(p.seat).is_empty()
		"arcane_cleave":
			return E.energy_available(p) > 0
		"arcane_missiles":
			return p.energy_discarded > 0
		"onslaught":
			return not p.board.is_empty()
		"soul_harvest":
			return not harvest_seats(p.seat).is_empty()
		"united_will":
			return will_count(p) > 0
	return true


func can_use_device(p, d) -> bool:
	if d.zone != "device" or d.owner != p.seat or not p.alive or E.current != p.seat:
		return false
	if d.id == "morph_device":
		return d.used_turn != E.turn_number or d.turn_uses < (2 if "again" in d.mods else 1)
	if d.used_turn == E.turn_number or d.uses_left == 0:
		return false
	if d.id in E.DISCIPLES and p.devices.any(func(o): return o != d and o.id in E.DISCIPLES and o.used_turn == E.turn_number):
		return false                         # 兩名信徒每回合只有一名能行動
	match d.id:
		"elemental_staff", "ritual_scepter", "arcane_staff", "crow_doctor_mask", "trade_guide", "lost_crystal":
			return false
		"rally_horn":
			return p.soul >= E.HORN_COST and p.board.size() < E.MAX_BOARD and not horn_pool(p).is_empty()
		"refractor":
			return E.other_alive_seats(p.seat).any(func(s): return not E.players[s].hand.is_empty())
		"blessed_disciple":
			return p.turns_taken >= 2 and not draw_seats(E.other_alive_seats(p.seat)).is_empty()
		"silent_disciple":
			return p.turns_taken >= 2 and not E.hand_steal_seats(p.seat).is_empty()
		"holy_sword":
			return not E.all_summons().is_empty()
		"old_tome":
			return d.stored != null and can_play(p, d.stored, true)
		"stream_totem", "hurricane_totem":
			return not p.hand.is_empty()
		"arcane_gun":
			return E.energy_in_hand(p) > 0
		"quack_luggage":
			return p.plague > 0
		"gas_device":
			return E.alive_players().any(func(q): return q.plague > 0)
		"doom_necklace":
			return not touch_seats(p.seat).is_empty()
	return true


# ---------------------------------------------------------------- 共用

func P(ctx: Dictionary):
	return E.players[ctx["seat"]]


func me(ctx: Dictionary):
	return E.players[ctx["seat"]].hero


## 手牌可以被影響的其他玩家（夢境行者不行）
func touch_seats(seat: int) -> Array:
	return E.other_alive_seats(seat).filter(func(s): return not E.hand_locked(E.players[s]))


func draw_seats(seats: Array) -> Array:
	return seats.filter(func(s): return not E.hand_locked(E.players[s]))


func mimicry_seats(seat: int) -> Array:
	return E.discard_steal_seats(seat).filter(func(s): return E.ctype(E.players[s].discard.back()) == "spell")


func add_target(ctx: Dictionary, uid: int) -> void:
	if not (uid in ctx["targets"]):
		ctx["targets"].append(uid)


func pick_unit(ctx: Dictionary, key: String, cands: Array, prompt: String, intent: String, amount := 0) -> bool:
	var u = await E.choose_unit(ctx["seat"], cands, prompt, ctx["cancellable"], intent, amount, {"card": ctx["id"]})
	if u == null:
		return false
	ctx[key] = u
	add_target(ctx, u.uid)
	return true


func pick_player(ctx: Dictionary, key: String, seats: Array, prompt: String, intent: String, amount := 0) -> bool:
	var s: int = await E.choose_player(ctx["seat"], seats, prompt, ctx["cancellable"], intent, amount)
	if s < 0:
		return false
	ctx[key] = s
	add_target(ctx, E.players[s].hero.uid)
	return true


func pick_spirit(ctx: Dictionary, element: String) -> bool:
	var again: bool = ctx.get("pay_again", false)      # 貝爾：第二次也要再棄置一隻
	if ctx["second"] and not again:
		return true
	var cands: Array = E.spirits_for(P(ctx), element)
	if cands.is_empty():
		return false
	var u = cands[0]
	if cands.size() > 1 or again:
		u = await E.choose_unit(ctx["seat"], cands, "選擇要棄置的%s精靈%s" % [ELEM_NAMES[element], "（再觸發一次也要付；取消就不再觸發）" if again else ""],
			ctx["cancellable"] or again, "spirit_cost")
	if u == null:
		return false
	ctx["spirit"] = u
	return true


func pick_hand_cost(ctx: Dictionary, n: int, prompt: String, intent: String) -> bool:
	if ctx["second"] and not ctx.get("pay_again", false):
		return true
	var others: Array = P(ctx).hand.filter(func(x): return x != ctx["card"])
	if others.size() < n:
		return false
	var cs = await E.choose_cards(ctx["seat"], others, n, n, prompt, ctx["cancellable"], intent)
	if cs == null or cs.size() < n:
		return false
	ctx["cost_cards"] = cs
	return true


## 火精靈加成（火元素法術，每隻 +1）＋元素法杖（每張元素牌一次 +1）
func bonus(ctx: Dictionary, is_damage: bool, consume := true) -> int:
	var p = P(ctx)
	var d: Dictionary = E.cdef(ctx["id"])
	var b := 0
	if is_damage and d.get("element", "") == "fire" and d.get("type", "") == "spell":
		b += E.count_board(p, "fire_spirit")
	if is_damage and d.get("type", "") == "spell":
		b += E.guide_bonus(p)
	if d.get("faction", "") == "elemental" and not ctx.get("staff", false) and E.has_device(p, "elemental_staff"):
		if consume:
			ctx["staff"] = true
		b += 1
	return b


func preview(ctx: Dictionary, base: int, is_damage: bool) -> int:
	return base + bonus(ctx, is_damage, false)


func sdmg(ctx: Dictionary, target, base: int, area := false, kind := "spell") -> int:
	if base <= 0 or target == null:
		return 0
	return E.damage(me(ctx), target, base + bonus(ctx, true), kind, area)


func sheal(ctx: Dictionary, target, base: int) -> int:
	if target == null:
		return 0
	return E.heal(ctx["seat"], target, base + bonus(ctx, false))


func soul_drain_targets() -> Array:
	return E.all_units().filter(func(u): return E.eff_hp(u) <= DRAIN_MAX)


func redemption_pool(p) -> Array:
	var out := []
	for c in p.discard:
		if E.ctype(c) == "summon":
			out.append(c)
	for c in p.sacrificed:
		if E.ctype(c) == "summon":
			out.append(c)
	return out


func judgment_targets() -> Array:
	return E.all_units().filter(func(u):
		if u.is_hero:
			return E.players[u.owner].hand.size() >= 10
		return E.eff_hp(u) <= JUDGE_MAX or E.eff_atk(u) >= 8)


func own_unit_targets(ctx: Dictionary) -> void:
	for u in E.units_of(P(ctx)):
		add_target(ctx, u.uid)


# ---------------------------------------------------------------- 召喚時

## from：上場前在哪一區（手牌、牌庫、棄牌區、獻祭區……）
func on_summoned(p, c, from := "") -> void:
	match c.id:
		"light_wisp":
			var plagued: Array = E.alive_seats().filter(func(s): return E.players[s].plague > 0)
			var idx := 0
			if not plagued.is_empty():
				idx = await E.choose_option(p.seat, ["為一個單位恢復 5 點血量", "淨化一名玩家全部瘟疫"], "光靈：選擇效果", false, "wisp")
			if idx == 0:
				var t = await E.choose_unit(p.seat, E.all_units(), "光靈：選擇恢復 5 點血量的單位", false, "heal", 5)
				if t != null:
					E.emit_ev({"t": "fx", "kind": "light_wisp", "seat": p.seat, "src": c.uid, "targets": [t.uid]})
					E.heal(p.seat, t, 5)
			else:
				var s: int = await E.choose_player(p.seat, plagued, "光靈：選擇要淨化瘟疫的玩家", false, "cleanse", 99)
				if s >= 0:
					E.emit_ev({"t": "fx", "kind": "cleanse", "seat": p.seat, "src": c.uid, "targets": [E.players[s].hero.uid]})
					E.cleanse(p.seat, E.players[s], E.players[s].plague)
		"stealing_hand":
			var seats: Array = E.hand_steal_seats(p.seat)
			if not seats.is_empty():
				var s2: int = await E.choose_player(p.seat, seats, "竊手：選擇要偷誰的手牌", false, "steal_hand")
				if s2 >= 0:
					E.emit_ev({"t": "fx", "kind": "stealing_hand", "seat": p.seat, "src": c.uid, "targets": [E.players[s2].hero.uid]})
					await E.steal_from_hand(p, E.players[s2])
		"soul_footman":
			E.draw(p, 1)
		"devourer":
			var prey = await E.choose_unit(p.seat, E.all_summons().filter(func(u): return u != c), "吞噬者：選擇要吞噬的召喚物（6 點傷害）", true, "devour", 6)
			if prey != null:
				var gain := [E.eff_max_hp(prey), E.eff_atk(prey), E.has_taunt(prey), E.has_charge(prey)]
				E.emit_ev({"t": "fx", "kind": "devourer", "seat": p.seat, "src": c.uid, "targets": [prey.uid]})
				E.damage(c, prey, 6, "effect")
				await E.check_deaths()
				if prey.zone != "board" and E.on_field(c):
					E.note("吞噬者繼承了「%s」的屬性：+%d/+%d" % [E.cname(prey.id), gain[0], gain[1]])
					E.grow(c, gain[0], gain[1])
					if gain[2]:
						E.add_temp(c, "taunt", -1)          # 永久
					if gain[3]:
						c.charge = true
		"soul_songstress":
			var foes: Array = E.all_units().filter(func(u): return not E.allied(u.owner, p.seat))
			var fan = await E.choose_unit(p.seat, foes, "亡魂歌姬：選擇要魅惑的對象（選英雄的話，那位玩家的一切行動都不能以她為目標）", false, "charm")
			if fan != null:
				c.charm_uid = fan.uid
				E.emit_ev({"t": "fx", "kind": "soul_songstress", "seat": p.seat, "src": c.uid, "targets": [fan.uid]})
				E.note("%s 被亡魂歌姬魅惑，不能攻擊她" % E.unit_label(fan))
		"twin_demon":
			# 只要上場就觸發。被召回時，另一隻多半也在同一區，所以牌庫和手上都沒有就從那一區帶回來
			var pool: Array = p.deck + p.hand + p.stolen
			if from == "sacrificed":
				pool += p.sacrificed
			elif from == "discard":
				pool += p.discard
			var twins := pool.filter(func(d): return d.id == "twin_demon")
			if not twins.is_empty() and p.board.size() < E.MAX_BOARD:
				E.note("雙生惡魔：牽動%s中的另一個雙生惡魔" % E.TWIN_FROM[twins[0].zone])
				await E.summon_card(p, twins[0])


# ================================================================ 元素法師

func c_fireball(ctx: Dictionary) -> bool:
	return await pick_unit(ctx, "t", E.all_units(), "火球術：選擇目標", "damage", preview(ctx, 4, true))


func a_fireball(ctx: Dictionary) -> void:
	sdmg(ctx, ctx["t"], 4)


func c_greater_fireball(ctx: Dictionary) -> bool:
	if not await pick_spirit(ctx, "fire"):
		return false
	var sp = ctx.get("spirit")
	var amount := preview(ctx, 10, true)
	if sp != null and sp.id == "fire_spirit" and not ctx["second"]:
		amount -= 1
	var cands: Array = E.all_units().filter(func(u): return u != sp)
	return await pick_unit(ctx, "t", cands, "大火球術：選擇目標", "damage", amount)


func p_greater_fireball(ctx: Dictionary) -> void:
	E.discard_spirit(ctx["spirit"])


func a_greater_fireball(ctx: Dictionary) -> void:
	sdmg(ctx, ctx["t"], 10)


func c_water_ball(ctx: Dictionary) -> bool:
	var picks = await E.distribute(ctx["seat"], E.all_units(), 3, "水球術：分配 3 次 1 點傷害（可重複選同一目標）", "damage", ctx["cancellable"])
	if picks == null or picks.is_empty():
		return false
	ctx["picks"] = picks
	for u in picks:
		add_target(ctx, u.uid)
	return true


func a_water_ball(ctx: Dictionary) -> void:
	for u in ctx["picks"]:
		sdmg(ctx, u, 1)


func c_tidal_wave(ctx: Dictionary) -> bool:
	if not await pick_spirit(ctx, "water"):
		return false
	if not await pick_player(ctx, "tp", E.alive_seats(), "浪潮：選擇一名英雄（對其與其所有召喚物各造成 3 點傷害）", "damage_area", preview(ctx, 3, true)):
		return false
	for u in E.players[ctx["tp"]].board:
		if u != ctx.get("spirit"):
			add_target(ctx, u.uid)
	return true


func p_tidal_wave(ctx: Dictionary) -> void:
	E.discard_spirit(ctx["spirit"])


func a_tidal_wave(ctx: Dictionary) -> void:
	for u in E.units_of(E.players[ctx["tp"]]):
		sdmg(ctx, u, 3, true)


func c_absorb(ctx: Dictionary) -> bool:
	return await pick_unit(ctx, "t", E.all_units(), "吸收：選擇恢復 3 點血量的單位（並抽一張牌）", "heal", preview(ctx, 3, false))


func a_absorb(ctx: Dictionary) -> void:
	sheal(ctx, ctx["t"], 3)
	E.draw(P(ctx), 1)


func c_flourish(ctx: Dictionary) -> bool:
	if not await pick_spirit(ctx, "wood"):
		return false
	var sp = ctx.get("spirit")
	var cands: Array = E.all_units().filter(func(u): return u != sp)
	return await pick_unit(ctx, "t", cands, "茁壯：選擇繼承木精靈血量與攻擊力的單位", "buff")


func p_flourish(ctx: Dictionary) -> void:
	var sp = ctx["spirit"]
	ctx["inh_hp"] = maxi(E.eff_hp(sp), 0)
	ctx["inh_atk"] = E.eff_atk(sp)
	E.discard_spirit(sp)


func a_flourish(ctx: Dictionary) -> void:
	var t = ctx["t"]
	if not E.on_field(t):
		return
	var hp: int = ctx.get("inh_hp", 0)
	var atk: int = ctx.get("inh_atk", 0)
	E.grow(t, hp, atk)


func c_blow_away(ctx: Dictionary) -> bool:
	return await pick_unit(ctx, "t", E.all_summons(), "吹飛：選擇要放回其英雄手中的召喚物", "bounce")


func a_blow_away(ctx: Dictionary) -> void:
	var t = ctx["t"]
	if E.on_field(t):
		E.note("「%s」被吹回手中" % E.cname(t.id))
		E.to_hand(t)


func c_storm(ctx: Dictionary) -> bool:
	if not await pick_spirit(ctx, "wind"):
		return false
	for s in E.other_alive_seats(ctx["seat"]):
		add_target(ctx, E.players[s].hero.uid)
	return true


func p_storm(ctx: Dictionary) -> void:
	E.discard_spirit(ctx["spirit"])


func a_storm(ctx: Dictionary) -> void:
	for s in touch_seats(ctx["seat"]):
		var q = E.players[s]
		if q.hand.is_empty():
			continue
		var cs = await E.choose_cards(s, q.hand, 1, 1, "風暴：選擇一張手牌丟棄", false, "discard")
		for c in cs:
			E.discard_from_hand(q, c)


func c_rockfall(ctx: Dictionary) -> bool:
	var seats: Array = E.alive_seats().filter(func(s): return not E.players[s].board.is_empty())
	if not await pick_player(ctx, "tp", seats, "落石術：選擇一名英雄（對其所有召喚物各造成 %d 點傷害）" % ROCK, "damage_area_summons", preview(ctx, ROCK, true)):
		return false
	for u in E.players[ctx["tp"]].board:
		add_target(ctx, u.uid)
	return true


func a_rockfall(ctx: Dictionary) -> void:
	for u in E.players[ctx["tp"]].board.duplicate():
		sdmg(ctx, u, ROCK, true)


func c_stone_skin(ctx: Dictionary) -> bool:
	if not await pick_spirit(ctx, "earth"):
		return false
	own_unit_targets(ctx)
	return true


func p_stone_skin(ctx: Dictionary) -> void:
	E.discard_spirit(ctx["spirit"])


func a_stone_skin(ctx: Dictionary) -> void:
	for u in E.units_of(P(ctx)):
		E.add_shield(u, 2)


# --- 元素裝置

func d_c_flame_totem(ctx: Dictionary) -> bool:
	for u in E.all_units():
		if u.id != "fire_spirit":
			add_target(ctx, u.uid)
	return true


func d_a_flame_totem(ctx: Dictionary) -> void:
	for u in E.all_units():
		if u.id != "fire_spirit":
			sdmg(ctx, u, 1, true, "effect")


func d_c_stream_totem(ctx: Dictionary) -> bool:
	var cs = await E.choose_cards(ctx["seat"], P(ctx).hand, 1, 1, "流水圖騰：選擇一張手牌丟棄（之後抽一張）", ctx["cancellable"], "discard")
	if cs == null or cs.is_empty():
		return false
	ctx["c"] = cs[0]
	return true


func d_a_stream_totem(ctx: Dictionary) -> void:
	var p = P(ctx)
	if ctx["c"].zone == "hand":
		E.discard_from_hand(p, ctx["c"])
	E.draw(p, 1)


func d_c_moss_totem(ctx: Dictionary) -> bool:
	return await pick_unit(ctx, "t", E.all_units(), "苔樹圖騰：選擇單位（暫時嘲諷一回合，並 +2/+2）", "buff")


func d_a_moss_totem(ctx: Dictionary) -> void:
	var t = ctx["t"]
	if not E.on_field(t):
		return
	E.add_temp(t, "taunt", ctx["seat"])
	E.grow(t, 2, 2)


func d_a_hurricane_totem(ctx: Dictionary) -> void:
	var p = P(ctx)
	var n: int = p.hand.size()
	for c in p.hand.duplicate():
		E.discard_from_hand(p, c)
	E.draw(p, n)


func d_c_rockslide_totem(ctx: Dictionary) -> bool:
	return await pick_unit(ctx, "t", E.all_units(), "岩崩圖騰：選擇目標（2 點傷害，你的英雄獲得 2 點護盾）", "damage", preview(ctx, 2, true))


func d_a_rockslide_totem(ctx: Dictionary) -> void:
	sdmg(ctx, ctx["t"], 2, false, "effect")
	E.add_shield(me(ctx), 2)


# ================================================================ 邪靈術士

func c_shadow_strike(ctx: Dictionary) -> bool:
	var x: int = mini(E.sac_total(), 8)
	return await pick_unit(ctx, "t", E.all_units(), "暗襲：選擇目標（%d 點傷害）" % x, "damage", x)


func a_shadow_strike(ctx: Dictionary) -> void:
	sdmg(ctx, ctx["t"], mini(E.sac_total(), 8))


func c_soul_drain(ctx: Dictionary) -> bool:
	return await pick_unit(ctx, "t", soul_drain_targets(), "靈魂汲取：選擇血量 %d 以下的單位獻祭" % DRAIN_MAX, "kill")


func a_soul_drain(ctx: Dictionary) -> void:
	var t = ctx["t"]
	if not E.on_field(t):
		return
	var own: bool = t.owner == ctx["seat"]
	if t.is_hero:
		E.destroy(t)
	else:
		await E.sacrifice(t)
	E.draw(P(ctx), 2 if own else 1)
	E.heal(ctx["seat"], me(ctx), 4)


func c_soul_chain(ctx: Dictionary) -> bool:
	if not await pick_hand_cost(ctx, 1, "靈魂鎖鏈：選擇一張自己的手牌獻祭", "sacrifice_cost"):
		return false
	return await pick_unit(ctx, "dv", E.all_devices(), "靈魂鎖鏈：選擇要獻祭的裝置", "device_target")


func p_soul_chain(ctx: Dictionary) -> void:
	for c in ctx["cost_cards"]:
		await E.sacrifice(c)


func a_soul_chain(ctx: Dictionary) -> void:
	var d = ctx["dv"]
	if d.zone == "device":
		await E.sacrifice(d)


func a_wither(ctx: Dictionary) -> void:
	var c = ctx["card"]
	if not ctx.get("copy", false) and (c.zone == "stack" or c.zone == "tome"):
		await E.sacrifice(c)
		return
	var t = await E.choose_unit(ctx["seat"], E.all_units(), "凋零：選擇目標（3 點傷害）", false, "damage", 3)
	if t != null:
		E.damage(me(ctx), t, 3 + E.guide_bonus(P(ctx)), "spell")


func a_fel_overload(ctx: Dictionary) -> void:
	var p = P(ctx)
	E.lose_hp(p.hero, 1, "fel_overload")
	var drawn: Array = E.draw(p, 2).filter(func(c): return c.zone == "hand")
	if drawn.is_empty():
		return
	var cs = await E.choose_cards(ctx["seat"], drawn, 1, 1, "邪能超載：選擇一張剛抽到的牌獻祭", false, "sacrifice_cost")
	for c in cs:
		await E.sacrifice(c)


func c_raise_dead(ctx: Dictionary) -> bool:
	return await pick_hand_cost(ctx, 2, "死靈重現：選擇兩張手牌獻祭", "sacrifice_cost")


func p_raise_dead(ctx: Dictionary) -> void:
	for c in ctx["cost_cards"]:
		await E.sacrifice(c)


func a_raise_dead(ctx: Dictionary) -> void:
	var p = P(ctx)
	var budget := RAISE_MAX
	for i in 3:
		if p.board.size() >= E.MAX_BOARD or not p.alive:
			break
		var pool: Array = p.sacrificed.filter(func(c): return E.ctype(c) == "summon" and int(E.cdef(c.id).get("health", 0)) <= budget)
		if pool.is_empty():
			break
		var cs = await E.choose_cards(ctx["seat"], pool, 0, 1, "死靈重現：選擇要復生的召喚物（血量額度剩 %d；不選則結束）" % budget, false, "revive")
		if cs == null or cs.is_empty():
			break
		var c = cs[0]
		budget -= int(E.cdef(c.id).get("health", 0))
		await E.summon_card(p, c)


func d_c_doom_necklace(ctx: Dictionary) -> bool:
	return await pick_player(ctx, "tp", touch_seats(ctx["seat"]), "厄運項鍊：選擇猜拳對象", "rps_target")


func d_a_doom_necklace(ctx: Dictionary) -> void:
	var p = P(ctx)
	var q = E.players[ctx["tp"]]
	for r in 3:
		var a: int = await E.ask(p.seat, {"kind": "rps", "prompt": "厄運項鍊：和 %s 猜拳！" % q.name, "intent": "rps", "vs": q.seat})
		var b: int = await E.ask(q.seat, {"kind": "rps", "prompt": "%s 用厄運項鍊找你猜拳！" % p.name, "intent": "rps", "vs": p.seat})
		var res := posmod(a - b, 3)
		E.emit_ev({"t": "rps", "a": p.seat, "b": q.seat, "ca": a, "cb": b, "result": res})
		if res == 1:
			E.note("%s 猜拳獲勝" % p.name)
			if not q.hand.is_empty():
				var cs = await E.choose_cards(q.seat, q.hand, 1, 1, "厄運項鍊：你猜輸了，選擇一張手牌獻祭", false, "sacrifice_cost")
				for c in cs:
					await E.sacrifice(c)
			return
		if res == 2:
			E.note("%s 猜拳落敗，厄運項鍊被獻祭" % p.name)
			var d = ctx["card"]
			if d.zone == "device":
				await E.sacrifice(d)
			return
		E.note("平手，再猜一次")
	E.note("連續平手，厄運項鍊沒有效果")


# ================================================================ 聖光法師

func c_redemption(ctx: Dictionary) -> bool:
	var cs = await E.choose_cards(ctx["seat"], redemption_pool(P(ctx)), 1, 1, "救贖：選擇要放回場上的召喚物（棄牌區或獻祭區）", ctx["cancellable"], "revive")
	if cs == null or cs.is_empty():
		return false
	ctx["r"] = cs[0]
	add_target(ctx, me(ctx).uid)
	return true


func a_redemption(ctx: Dictionary) -> void:
	var c = ctx["r"]
	if c.zone == "discard" or c.zone == "sacrificed":
		await E.summon_card(P(ctx), c)


func c_sanctuary(ctx: Dictionary) -> bool:
	return await pick_unit(ctx, "t", E.all_summons(), "庇護：選擇無敵一回合的召喚物（嘲諷暫時解除）", "protect")


func a_sanctuary(ctx: Dictionary) -> void:
	var t = ctx["t"]
	if E.on_field(t):
		E.add_temp(t, "invincible", ctx["seat"])
		E.add_temp(t, "no_taunt", ctx["seat"])


func c_judgment(ctx: Dictionary) -> bool:
	var ts := judgment_targets()
	if ts.is_empty():
		ctx["t"] = null
		add_target(ctx, me(ctx).uid)
		return true
	return await pick_unit(ctx, "t", ts, "審判：斬殺血量≤%d、攻擊力≥8 的單位，或手牌 10 張的英雄" % JUDGE_MAX, "kill")


func a_judgment(ctx: Dictionary) -> void:
	var t = ctx.get("t")
	if t != null and E.on_field(t):
		E.destroy(t)
	var p = P(ctx)
	sharpen(p)


## 聖劍強化一級，最高 SWORD_MAX
func sharpen(p) -> void:
	if p.sword_dmg >= E.SWORD_MAX:
		E.note("聖劍已經強化到最高（%d/%d）" % [p.sword_dmg, p.sword_shield])
		return
	p.sword_dmg += 1
	p.sword_shield += 1
	E.emit_ev({"t": "sword", "seat": p.seat, "dmg": p.sword_dmg, "shield": p.sword_shield})
	E.note("聖劍強化：傷害 %d、護盾 %d" % [p.sword_dmg, p.sword_shield])


func c_hope(ctx: Dictionary) -> bool:
	return await pick_unit(ctx, "t", E.all_units(), "希望：選擇恢復 2 點血量的單位（回到滿血則再觸發一次）", "heal", 2)


func a_hope(ctx: Dictionary) -> void:
	var t = ctx["t"]
	var h: int = E.heal(ctx["seat"], t, 2)
	if h > 0 and t.hp >= t.max_hp:
		var t2 = await E.choose_unit(ctx["seat"], E.all_units(), "希望：回到滿血！再恢復一個單位 2 點血量", false, "heal", 2)
		if t2 != null:
			E.emit_ev({"t": "fx", "kind": "hope", "seat": ctx["seat"], "targets": [t2.uid]})
			E.heal(ctx["seat"], t2, 2)


func c_guidance(ctx: Dictionary) -> bool:
	add_target(ctx, me(ctx).uid)
	return true


func a_guidance(ctx: Dictionary) -> void:
	var p = P(ctx)
	E.draw(p, 2)
	p.end_turn_flag = true
	E.note("引導：結束這個回合")


func c_heal(ctx: Dictionary) -> bool:
	var p = P(ctx)
	var plagued: Array = E.alive_seats().filter(func(s): return E.players[s].plague > 0)
	var idx := 0
	if not plagued.is_empty():
		idx = await E.choose_option(ctx["seat"], ["恢復 5 點血量（非己方英雄）", "淨化全部瘟疫"], "治療：選擇效果", ctx["cancellable"], "heal_mode")
		if idx < 0:
			return false
	ctx["mode"] = idx
	if idx == 0:
		var cands: Array = E.all_units().filter(func(u): return u != p.hero)
		return await pick_unit(ctx, "t", cands, "治療：選擇恢復 5 點血量的單位（不能是自己的英雄）", "heal", 5)
	return await pick_player(ctx, "tp", plagued, "治療：選擇要淨化全部瘟疫的玩家", "cleanse", 99)


func a_heal(ctx: Dictionary) -> void:
	if ctx["mode"] == 0:
		E.heal(ctx["seat"], ctx["t"], 5)
	else:
		E.cleanse(ctx["seat"], E.players[ctx["tp"]], E.players[ctx["tp"]].plague)


func c_manna(ctx: Dictionary) -> bool:
	var idx: int = await E.choose_option(ctx["seat"], ["恢復 3 點血量", "聖劍傷害及護盾 +1", "己方所有召喚物各恢復 1 點血量"], "靈糧：三選一", ctx["cancellable"], "manna")
	if idx < 0:
		return false
	ctx["mode"] = idx
	if idx == 0:
		return await pick_unit(ctx, "t", E.all_units(), "靈糧：選擇恢復 3 點血量的單位", "heal", 3)
	if idx == 2:
		for u in P(ctx).board:
			add_target(ctx, u.uid)
	else:
		add_target(ctx, me(ctx).uid)
	return true


func a_manna(ctx: Dictionary) -> void:
	var p = P(ctx)
	match int(ctx["mode"]):
		0:
			E.heal(ctx["seat"], ctx["t"], 3)
		1:
			sharpen(p)
		2:
			for u in p.board.duplicate():
				E.heal(ctx["seat"], u, 1)


func c_divine_protection(ctx: Dictionary) -> bool:
	add_target(ctx, me(ctx).uid)
	return true


func a_divine_protection(ctx: Dictionary) -> void:
	var h = me(ctx)
	E.add_shield(h, 5 if h.shield == 0 else 3)


# --- 聖光裝置

func d_c_holy_sword(ctx: Dictionary) -> bool:
	var p = P(ctx)
	return await pick_unit(ctx, "t", E.all_summons(), "聖劍：選擇召喚物（%d 點傷害，獲得 %d 點護盾）" % [p.sword_dmg, p.sword_shield], "damage", p.sword_dmg)


func d_a_holy_sword(ctx: Dictionary) -> void:
	var p = P(ctx)
	E.damage(p.hero, ctx["t"], p.sword_dmg, "effect")
	E.add_shield(p.hero, p.sword_shield)


func d_c_blessed_disciple(ctx: Dictionary) -> bool:
	return await pick_player(ctx, "tp", draw_seats(E.other_alive_seats(ctx["seat"])), "祝福的信徒：選擇一名玩家抽牌", "draw_other")


func d_a_blessed_disciple(ctx: Dictionary) -> void:
	var n := 2 if E.quest_stage(P(ctx), "evangelism") >= 3 else 1
	E.draw(E.players[ctx["tp"]], n)


func d_c_silent_disciple(ctx: Dictionary) -> bool:
	return await pick_player(ctx, "tp", E.hand_steal_seats(ctx["seat"]), "沉默的信徒：選擇一名玩家丟棄手牌", "discard_other")


func d_a_silent_disciple(ctx: Dictionary) -> void:
	var q = E.players[ctx["tp"]]
	var n: int = mini(2 if E.quest_stage(P(ctx), "evangelism") >= 3 else 1, q.hand.size())
	if n <= 0:
		return
	var cs = await E.choose_cards(q.seat, q.hand, n, n, "沉默的信徒：選擇 %d 張手牌丟棄" % n, false, "discard")
	for c in cs:
		E.discard_from_hand(q, c)


# ================================================================ 奧術學者

func a_wisdom(ctx: Dictionary) -> void:
	var p = P(ctx)
	E.draw(p, 1)
	if p.battery > 0:
		p.battery -= 1
		E.note("奧術電池：智慧不需棄置，再抽兩張")
		E.draw(p, 2)
	elif E.energy_in_hand(p) > 0:
		if await E.ask_yesno(ctx["seat"], "智慧：是否棄置一張奧術能量，再抽兩張？", "wisdom_discard"):
			E.discard_energy(p, 1)
			E.draw(p, 2)


func c_barrier(ctx: Dictionary) -> bool:
	own_unit_targets(ctx)
	return true


func a_barrier(ctx: Dictionary) -> void:
	P(ctx).barrier = true
	E.note("結界：直到下個回合不會受到範圍傷害")


func c_arcane_charge(ctx: Dictionary) -> bool:
	return await pick_unit(ctx, "t", E.all_units(), "奧術衝鋒：選擇目標（1 點傷害，並抽一張牌）", "damage", 1)


func a_arcane_charge(ctx: Dictionary) -> void:
	sdmg(ctx, ctx["t"], 1)
	E.draw(P(ctx), 1)


func a_foresight(ctx: Dictionary) -> void:
	var p = P(ctx)
	if p.deck.size() < 5 and not p.discard.is_empty():
		var extra: Array = p.discard.duplicate()
		p.discard.clear()
		E.shuffle_cards(extra)
		for c in extra:
			c.zone = "deck"
			p.deck.insert(0, c)
		E.emit_ev({"t": "reshuffle", "seat": p.seat, "count": p.deck.size()})
	var n: int = mini(5, p.deck.size())
	if n == 0:
		return
	var revealed: Array = p.deck.slice(p.deck.size() - n)
	for c in revealed:
		p.deck.erase(c)
		c.zone = "limbo"
	E.emit_ev({"t": "reveal", "seat": p.seat, "count": n, "cards": revealed.map(func(c): return E.card_info(c)), "private": true})
	var pick = await E.choose_cards(ctx["seat"], revealed, 1, 1, "遠見：選擇一張加入手牌", false, "keep")
	var chosen = pick[0]
	revealed.erase(chosen)
	chosen.zone = "hand"
	p.hand.append(chosen)
	E.emit_ev({"t": "draw", "seat": p.seat, "count": 1, "cards": [E.card_info(chosen)], "private": true})
	var dis: Array = []
	if not revealed.is_empty():
		var r = await E.choose_cards(ctx["seat"], revealed, 0, revealed.size(), "遠見：選擇要丟棄的牌（其餘放回牌庫底）", false, "discard_reveal")
		dis = r if r != null else []
	for c in revealed:
		if c in dis:
			c.zone = "discard"
			p.discard.append(c)
			E.emit_ev({"t": "discard", "seat": p.seat, "uid": c.uid, "id": c.id})
		else:
			c.zone = "deck"
			p.deck.insert(0, c)


func c_arcane_missiles(ctx: Dictionary) -> bool:
	var x: int = int(ctx.get("x", P(ctx).energy_discarded))
	ctx["x"] = x
	var picks = await E.distribute(ctx["seat"], E.all_units(), x, "奧術飛彈：分配 %d 點傷害" % x, "damage", ctx["cancellable"])
	if picks == null or picks.is_empty():
		return false
	ctx["picks"] = picks
	for u in picks:
		add_target(ctx, u.uid)
	return true


func a_arcane_missiles(ctx: Dictionary) -> void:
	for u in ctx["picks"]:
		sdmg(ctx, u, 1)


func c_arcane_cleave(ctx: Dictionary) -> bool:
	var p = P(ctx)
	if not ctx["second"]:
		var mx: int = mini(3, E.energy_available(p))
		if mx <= 0:
			return false
		var n := mx
		if mx > 1:
			n = await E.choose_number(ctx["seat"], 1, mx, "奧能劈斬：棄置幾張奧術能量？（每張 %d 點傷害）" % CLEAVE, "energy")
		ctx["n"] = n
	var dmg: int = int(ctx["n"]) * CLEAVE
	return await pick_unit(ctx, "t", E.all_units(), "奧能劈斬：選擇目標（%d 點傷害）" % dmg, "damage", dmg)


func p_arcane_cleave(ctx: Dictionary) -> void:
	E.pay_energy(P(ctx), int(ctx["n"]))


func a_arcane_cleave(ctx: Dictionary) -> void:
	sdmg(ctx, ctx["t"], int(ctx["n"]) * CLEAVE)


func c_arcane_energy(ctx: Dictionary) -> bool:
	return await pick_unit(ctx, "t", E.all_units(), "奧術能量：選擇目標（1 點傷害）", "damage", 1)


func a_arcane_energy(ctx: Dictionary) -> void:
	sdmg(ctx, ctx["t"], 1)


# --- 奧術裝置

func d_c_arcane_battery(ctx: Dictionary) -> bool:
	add_target(ctx, me(ctx).uid)
	return true


func d_a_arcane_battery(ctx: Dictionary) -> void:
	P(ctx).battery += 1
	E.note("奧術電池充能：下一張需要奧術能量的牌少棄置一張")


func d_c_arcane_gun(ctx: Dictionary) -> bool:
	return await pick_unit(ctx, "t", E.all_units(), "奧術電槍：棄置一張奧術能量，選擇目標（4 點傷害）", "damage", 4)


func d_a_arcane_gun(ctx: Dictionary) -> void:
	E.discard_energy(P(ctx), 1)
	E.damage(me(ctx), ctx["t"], 4, "effect")


# ================================================================ 污毒派系

func c_sudden_death(ctx: Dictionary) -> bool:
	return await pick_unit(ctx, "t", E.all_units(), "驟死：選擇目標（4＋該玩家瘟疫層數×2；英雄傷害減半）", "sudden_death", 4)


func a_sudden_death(ctx: Dictionary) -> void:
	var t = ctx["t"]
	if not E.on_field(t):
		return
	var q = E.players[t.owner]
	var amt: int = 4 + q.plague * 2
	if t.is_hero:
		amt = int(amt / 2.0)
	sdmg(ctx, t, amt)
	E.add_plague(q, 1, ctx["seat"])


func c_weather_vane(ctx: Dictionary) -> bool:
	for s in E.alive_seats():
		add_target(ctx, E.players[s].hero.uid)
	return true


func a_weather_vane(ctx: Dictionary) -> void:
	E.direction *= -1
	E.emit_ev({"t": "direction", "dir": E.direction})
	E.note("風向儀：瘟疫改為往%s方傳遞" % ("右" if E.direction == 1 else "左"))


func c_pestilence(ctx: Dictionary) -> bool:
	add_target(ctx, me(ctx).uid)
	return true


func a_pestilence(ctx: Dictionary) -> void:
	E.add_plague(P(ctx), 2, ctx["seat"])


func a_sick_leave(ctx: Dictionary) -> void:
	var p = P(ctx)
	E.draw(p, 1)
	if p.plague > 0:
		E.draw(p, 1)


func c_bestow(ctx: Dictionary) -> bool:
	var p = P(ctx)
	var mx: int = mini(3, p.plague)
	if mx <= 0:
		return false
	if not await pick_player(ctx, "tp", E.other_alive_seats(ctx["seat"]), "轉賜：選擇接收瘟疫的玩家", "plague_add", mx):
		return false
	ctx["n"] = mx
	if mx > 1:
		ctx["n"] = await E.choose_number(ctx["seat"], 1, mx, "轉賜：傳遞幾層瘟疫？", "bestow_n")
	return true


func a_bestow(ctx: Dictionary) -> void:
	var p = P(ctx)
	var q = E.players[ctx["tp"]]
	var n: int = mini(int(ctx["n"]), p.plague)
	if n <= 0 or not q.alive:
		return
	p.plague -= n
	E.emit_ev({"t": "plague_pass", "from": p.seat, "to": q.seat, "amount": n, "loss": 0})
	E.emit_ev({"t": "plague", "seat": p.seat, "delta": -n, "total": p.plague})
	E.add_plague(q, n, p.seat)


func c_spread_fear(ctx: Dictionary) -> bool:
	add_target(ctx, me(ctx).uid)
	return true


func a_spread_fear(ctx: Dictionary) -> void:
	P(ctx).spread_fear = true
	E.note("散佈恐懼：直到下個回合，其他玩家傳遞瘟疫時抽一張牌")


func c_plague_reversal(ctx: Dictionary) -> bool:
	return await pick_unit(ctx, "t", E.all_units(), "疫轉：選擇單位（下一次瘟疫傷害改為恢復）", "reversal")


func a_plague_reversal(ctx: Dictionary) -> void:
	var t = ctx["t"]
	if E.on_field(t):
		t.reversal = true


func c_pandemic(ctx: Dictionary) -> bool:
	if not await pick_hand_cost(ctx, 1, "大流行：選擇一張手牌丟棄", "discard"):
		return false
	for s in E.alive_seats():
		add_target(ctx, E.players[s].hero.uid)
	return true


func p_pandemic(ctx: Dictionary) -> void:
	for c in ctx["cost_cards"]:
		if c.zone == "hand":
			E.discard_from_hand(P(ctx), c)


func a_pandemic(ctx: Dictionary) -> void:
	for q in E.alive_players():
		E.add_plague(q, 2, ctx["seat"])


func c_mutation(ctx: Dictionary) -> bool:
	return await pick_player(ctx, "tp", E.alive_seats(), "病變：選擇瘟疫層數加倍的玩家", "mutation")


func a_mutation(ctx: Dictionary) -> void:
	var q = E.players[ctx["tp"]]
	E.add_plague(q, q.plague, ctx["seat"])


func c_bio_spread(ctx: Dictionary) -> bool:
	return await pick_player(ctx, "tp", E.alive_seats(), "生物傳播：選擇玩家（獲得等同其場上單位數的瘟疫）", "bio_spread")


func a_bio_spread(ctx: Dictionary) -> void:
	var q = E.players[ctx["tp"]]
	E.add_plague(q, E.units_of(q).size(), ctx["seat"])


# --- 污毒裝置

func d_c_quack_luggage(ctx: Dictionary) -> bool:
	var idx: int = await E.choose_option(ctx["seat"], ["英雄恢復 5 點血量", "抽一張牌"], "怪醫行李：棄置一層瘟疫，然後選擇", ctx["cancellable"], "luggage")
	if idx < 0:
		return false
	ctx["mode"] = idx
	add_target(ctx, me(ctx).uid)
	return true


func d_a_quack_luggage(ctx: Dictionary) -> void:
	var p = P(ctx)
	if p.plague <= 0:
		return
	p.plague -= 1
	E.emit_ev({"t": "plague", "seat": p.seat, "delta": -1, "total": p.plague})
	if int(ctx["mode"]) == 0:
		E.heal(ctx["seat"], p.hero, 5, true)
	else:
		E.draw(p, 1)


func d_c_terminal_care(ctx: Dictionary) -> bool:
	own_unit_targets(ctx)
	return true


func d_a_terminal_care(ctx: Dictionary) -> void:
	var p = P(ctx)
	var n: int = p.plague
	for c in p.hand.duplicate():
		E.discard_from_hand(p, c)
	for u in p.board.duplicate():
		E.emit_ev({"t": "remove", "uid": u.uid, "id": u.id, "seat": u.owner, "why": "discard"})
		E.to_discard(u)
	E.lose_hp(p.hero, n, "terminal_care")
	E.draw(p, n)
	if p.plague > 0:
		E.emit_ev({"t": "plague", "seat": p.seat, "delta": -p.plague, "total": 0})
		p.plague = 0


func d_c_gas_device(ctx: Dictionary) -> bool:
	var seats: Array = E.alive_seats().filter(func(s): return E.players[s].plague > 0)
	return await pick_player(ctx, "tp", seats, "毒氣裝置：選擇強制結算全部瘟疫的玩家（最多 %d 層）" % E.GAS_MAX, "gas")


func d_a_gas_device(ctx: Dictionary) -> void:
	var q = E.players[ctx["tp"]]
	await E.resolve_plague(q, mini(q.plague, E.GAS_MAX), false)


# ================================================================ 詐術術師

func c_pickpocket(ctx: Dictionary) -> bool:
	return await pick_player(ctx, "tp", E.deck_steal_seats(ctx["seat"]), "扒術：選擇要偷誰牌堆頂的牌", "steal_deck")


func a_pickpocket(ctx: Dictionary) -> void:
	E.steal_from_deck(P(ctx), E.players[ctx["tp"]])


func c_mimicry(ctx: Dictionary) -> bool:
	return await pick_player(ctx, "tp", mimicry_seats(ctx["seat"]), "模仿：選擇棄牌堆頂是法術牌的英雄", "steal_discard")


func a_mimicry(ctx: Dictionary) -> void:
	var q = E.players[ctx["tp"]]
	if not q.discard.is_empty() and E.ctype(q.discard.back()) == "spell":
		E.steal(P(ctx), q.discard.back(), "discard")


func c_pass_swap(ctx: Dictionary) -> bool:
	add_target(ctx, me(ctx).uid)
	return true


func a_pass_swap(ctx: Dictionary) -> void:
	var p = P(ctx)
	var old: Array = p.deck
	p.deck = p.discard
	p.discard = old
	for c in p.deck:
		c.zone = "deck"
	for c in p.discard:
		c.zone = "discard"
	E.shuffle_cards(p.deck)
	E.note("%s 把牌堆與棄牌堆交換了" % p.name)


func c_switcheroo(ctx: Dictionary) -> bool:
	return await pick_player(ctx, "tp", E.hand_steal_seats(ctx["seat"]), "移花接木：偷走誰的兩張手牌？（他會再抽兩張）", "steal_hand")


func a_switcheroo(ctx: Dictionary) -> void:
	var q = E.players[ctx["tp"]]
	for i in 2:
		await E.steal_from_hand(P(ctx), q)
	E.draw(q, 2)


func c_eavesdrop(ctx: Dictionary) -> bool:
	var seats: Array = E.alive_seats().filter(func(s): return not (E.players[s].deck.is_empty() and E.players[s].discard.is_empty()))
	return await pick_player(ctx, "tp", seats, "偷聽：看誰牌堆頂的三張牌？", "eavesdrop")


func a_eavesdrop(ctx: Dictionary) -> void:
	var q = E.players[ctx["tp"]]
	E._ensure_deck(q)
	var n: int = mini(3, q.deck.size())
	if n == 0:
		return
	var top: Array = q.deck.slice(q.deck.size() - n)
	top.reverse()
	var cs = await E.choose_cards(ctx["seat"], top, 0, 1, "偷聽：%s 牌堆頂的牌（左邊最先抽到）。可以棄置其中一張" % q.name, false,
		"eavesdrop_own" if q.seat == ctx["seat"] else "eavesdrop")
	for c in cs:
		if c.zone == "deck":
			E.discard_from_hand(q, c)


func c_robbery(ctx: Dictionary) -> bool:
	add_target(ctx, me(ctx).uid)
	return true


func a_robbery(ctx: Dictionary) -> void:
	P(ctx).robbery += 1
	E.note("搶劫：下一次造成法術傷害時，偷走對方牌堆頂的牌")


func c_covert_action(ctx: Dictionary) -> bool:
	own_unit_targets(ctx)
	return true


func a_covert_action(ctx: Dictionary) -> void:
	var p = P(ctx)
	E.draw(p, 2)
	p.covert = true
	p.end_turn_flag = true
	E.note("秘密行動：%s 的單位直到下個回合都不會受到傷害" % p.name)


func p_empty_handed(ctx: Dictionary) -> void:
	var p = P(ctx)
	for c in p.hand.duplicate():
		E.discard_from_hand(p, c)


func a_empty_handed(ctx: Dictionary) -> void:
	var p = P(ctx)
	for i in 4:
		var opts := []
		var acts := []
		for s in E.other_alive_seats(ctx["seat"]):
			var q = E.players[s]
			if s in E.hand_steal_seats(ctx["seat"]):
				opts.append("%s 的手牌（%d 張）" % [q.name, q.hand.size()])
				acts.append([s, "hand"])
			if s in E.deck_steal_seats(ctx["seat"]):
				opts.append("%s 的牌堆（頂牌）" % q.name)
				acts.append([s, "deck"])
			if not q.discard.is_empty():
				opts.append("%s 的棄牌區（可以挑）" % q.name)
				acts.append([s, "discard"])
		if opts.is_empty() or not p.alive:
			return
		var idx: int = await E.choose_option(ctx["seat"], opts, "空手套白狼：從哪裡偷？（第 %d/4 張）" % (i + 1), false, "steal_source", {"acts": acts})
		var t = E.players[acts[idx][0]]
		match str(acts[idx][1]):
			"hand":
				await E.steal_from_hand(p, t)
			"deck":
				E.steal_from_deck(p, t)
			"discard":
				var cs = await E.choose_cards(ctx["seat"], t.discard, 1, 1, "空手套白狼：挑一張 %s 棄牌區的牌" % t.name, false, "steal_pick")
				E.steal(p, cs[0], "discard")


# --- 詐術裝置

func d_c_demon_gift(ctx: Dictionary) -> bool:
	add_target(ctx, me(ctx).uid)
	return true


func d_a_demon_gift(ctx: Dictionary) -> void:
	P(ctx).gift += 1
	E.note("惡魔的禮物：下一張使用的盜竊區牌不會被歸還")


func d_c_refractor(ctx: Dictionary) -> bool:
	var seats: Array = E.other_alive_seats(ctx["seat"]).filter(func(s): return not E.players[s].hand.is_empty())
	return await pick_player(ctx, "tp", seats, "折射鏡：看誰的手牌？（本回合偷手牌可以指定）", "peek_hand")


func d_a_refractor(ctx: Dictionary) -> void:
	var q = E.players[ctx["tp"]]
	P(ctx).mirror = true
	var infos: Array = q.hand.map(func(c): return E.card_info(c))
	await E.ask(ctx["seat"], {"kind": "cards", "cards": infos, "min": 0, "max": 0, "cancellable": false, "intent": "view",
		"prompt": "折射鏡：%s 的手牌" % q.name})


# ================================================================ 夢境行者

func c_nm_pursuit(ctx: Dictionary) -> bool:
	return await pick_unit(ctx, "t", E.all_units(), "窮追不捨：選擇目標（1 點傷害，斬殺就再追一次）", "damage", preview(ctx, 1, true))


func a_nm_pursuit(ctx: Dictionary) -> void:
	var t = ctx["t"]
	var n := 1
	while t != null and E.on_field(t):
		sdmg(ctx, t, n)
		await E.check_deaths()
		if E.on_field(t) or E.game_over or not P(ctx).alive:
			return
		n += 1
		E.note("窮追不捨：斬殺成功，傷害提高到 %d" % n)
		t = await E.choose_unit(ctx["seat"], E.all_units(), "窮追不捨：選擇下一個目標（%d 點傷害）" % preview(ctx, n, true), true, "damage", preview(ctx, n, true))
		if t != null:
			E.emit_ev({"t": "fx", "kind": "nm_pursuit", "seat": ctx["seat"], "targets": [t.uid]})


func a_nm_scorned(ctx: Dictionary) -> void:
	await E.summon_token(P(ctx), "scorned_one")


func c_nm_shackle(ctx: Dictionary) -> bool:
	return await pick_unit(ctx, "t", E.all_units(), "無法掙扎：選擇要鎖住的單位（兩回合內不會死，也不能攻擊或發揮效果）", "shackle")


func a_nm_shackle(ctx: Dictionary) -> void:
	if E.on_field(ctx["t"]):
		E.add_temp(ctx["t"], "chained", ctx["seat"], "begin", 2)
		E.note("「%s」被鎖鏈鎖住了" % E.cname(ctx["t"].id))


func c_nm_wall(ctx: Dictionary) -> bool:
	add_target(ctx, me(ctx).uid)
	return true


func a_nm_wall(ctx: Dictionary) -> void:
	E.add_temp(me(ctx), "ward", ctx["seat"])
	E.note("不可見之牆：%s 的英雄直到下個回合都不會受到傷害" % P(ctx).name)


func c_nm_witness(ctx: Dictionary) -> bool:
	add_target(ctx, me(ctx).uid)
	return true


func a_nm_witness(ctx: Dictionary) -> void:
	var p = P(ctx)
	p.witness_hp = maxi(maxi(p.witness_hp, p.hero.hp), 1)
	E.note("見證死亡：若 %s 在下個回合前死亡，會以 %d 點血量回來" % [p.name, p.witness_hp])


func c_nm_abyss(ctx: Dictionary) -> bool:
	return await pick_player(ctx, "tp", E.alive_seats(), "凝視深淵：選擇英雄（到他下個回合結束前無敵，但不能施放法術）", "abyss")


func a_nm_abyss(ctx: Dictionary) -> void:
	var q = E.players[ctx["tp"]]
	var n := 2 if E.current == q.seat else 1
	E.add_temp(q.hero, "invincible", q.seat, "end", n)
	E.add_temp(q.hero, "silenced", q.seat, "end", n)
	E.note("凝視深淵：%s 無敵，但不能施放法術，直到他下個回合結束" % q.name)


func c_nm_fortune(ctx: Dictionary) -> bool:
	add_target(ctx, me(ctx).uid)
	return true


func a_nm_fortune(ctx: Dictionary) -> void:
	P(ctx).double_sweet = true
	E.note("否極泰來：下一個美夢觸發兩次")


func c_sd_cake(ctx: Dictionary) -> bool:
	add_target(ctx, me(ctx).uid)
	return true


func a_sd_cake(ctx: Dictionary) -> void:
	var p = P(ctx)
	var before: int = p.hero.shield
	E.add_shield(p.hero, 8)
	p.cake_shield += p.hero.shield - before


func c_sd_kiss(ctx: Dictionary) -> bool:
	add_target(ctx, me(ctx).uid)
	return await pick_player(ctx, "tp", E.other_alive_seats(ctx["seat"]), "情人之吻：選擇另一名英雄（回合結束時兩人各恢復 5 點血量）", "heal_other")


func a_sd_kiss(ctx: Dictionary) -> void:
	P(ctx).end_heals.append(int(ctx["tp"]))


func c_sd_flowers(ctx: Dictionary) -> bool:
	add_target(ctx, me(ctx).uid)
	return true


func a_sd_flowers(ctx: Dictionary) -> void:
	for i in 3:
		if not await E.summon_token(P(ctx), "mystic_flower"):
			break


func c_sd_haven(ctx: Dictionary) -> bool:
	var picks = await E.distribute(ctx["seat"], E.all_units(), 8, "溫柔鄉：把 8 點護盾分給單位", "shield", ctx["cancellable"])
	if picks == null or picks.is_empty():
		return false
	ctx["picks"] = picks
	for u in picks:
		add_target(ctx, u.uid)
	return true


func a_sd_haven(ctx: Dictionary) -> void:
	var sum := {}
	for u in ctx["picks"]:
		sum[u] = int(sum.get(u, 0)) + 1
	for u in sum:
		E.add_shield(u, sum[u])


func c_sd_feast(ctx: Dictionary) -> bool:
	for s in E.other_alive_seats(ctx["seat"]):
		add_target(ctx, E.players[s].hero.uid)
	return true


func a_sd_feast(ctx: Dictionary) -> void:
	for s in E.other_alive_seats(ctx["seat"]):
		E.draw(E.players[s], 2)
	var s2: int = await E.choose_player(ctx["seat"], draw_seats(E.alive_seats()), "盛大宴席：再讓一名英雄抽兩張牌", false, "draw_other")
	if s2 >= 0:
		E.draw(E.players[s2], 2)


func c_sd_tech(ctx: Dictionary) -> bool:
	add_target(ctx, me(ctx).uid)
	return true


func a_sd_tech(ctx: Dictionary) -> void:
	var p = P(ctx)
	var left: Array = E.db.MOD_TEXT.keys()
	var mods := []
	for i in 3:
		var idx: int = await E.choose_option(ctx["seat"], left.map(func(k): return E.db.MOD_TEXT[k]), "千變裝置：選擇強化（%d/3）" % (i + 1), false, "morph_mod", {"mods": left.duplicate()})
		mods.append(left[idx])
		left.remove_at(idx)
	var d = E.new_card("morph_device", p.seat)
	d.token = true
	d.mods = mods
	E.place_device(p, d)


func c_sd_sorrow(ctx: Dictionary) -> bool:
	add_target(ctx, me(ctx).uid)
	return true


func a_sd_sorrow(ctx: Dictionary) -> void:
	P(ctx).double_night = true
	E.note("樂極生悲：下一個惡夢觸發兩次")


func c_interlude(ctx: Dictionary) -> bool:
	add_target(ctx, me(ctx).uid)
	return true


func morph_damage(d) -> int:
	return 3 if "power" in d.mods else 2


func d_c_morph_device(ctx: Dictionary) -> bool:
	var n := morph_damage(ctx["card"])
	return await pick_unit(ctx, "t", E.all_units(), "千變裝置：選擇目標（%d 點傷害）" % n, "damage", n)


func d_a_morph_device(ctx: Dictionary) -> void:
	var d = ctx["card"]
	var t = ctx["t"]
	var side = E.players[t.owner]
	E.damage(me(ctx), t, morph_damage(d), "effect")
	if "shield" in d.mods:
		E.add_shield(me(ctx), 2)
	await E.check_deaths()
	if "burst" in d.mods and not E.on_field(t) and not E.game_over:
		E.note("千變裝置：斬殺！%s 的所有單位受到 1 點傷害" % side.name)
		for u in E.units_of(side):
			E.damage(me(ctx), u, 1, "effect", true)


# ================================================================ 隕落戰士

## 露出破綻：這個回合內，攻擊牠多 1 點傷害並獲得 1 點靈能
func expose(u) -> void:
	if E.on_field(u) and not E.has_temp(u, "exposed"):
		E.add_temp(u, "exposed", E.current, "end")
		E.emit_ev({"t": "expose", "uid": u.uid})


func harvest_seats(seat: int) -> Array:
	return E.foe_seats(seat).filter(func(s): return not E.players[s].board.is_empty())


## 眾志成城的張數：一般 1、高級 2、終極 3
func will_count(p) -> int:
	var n := 0
	for u in p.board:
		n += E.soul_rank(u)
	return n


func horn_pool(p) -> Array:
	return p.deck.filter(func(c): return E.soul_rank(c) == 1)


func c_onslaught(ctx: Dictionary) -> bool:
	for u in P(ctx).board:
		add_target(ctx, u.uid)
	return true


func a_onslaught(ctx: Dictionary) -> void:
	for u in P(ctx).board:
		E.add_temp(u, "onslaught", E.current, "end")
		E.emit_ev({"t": "buff", "uid": u.uid, "atk": 2, "hp": 0})


func c_armor_plating(ctx: Dictionary) -> bool:
	own_unit_targets(ctx)
	return true


func a_armor_plating(ctx: Dictionary) -> void:
	for q in E.side_of(P(ctx)):
		q.plates.append(ctx["seat"])
	E.note("裝甲鍍層：%s 的單位直到下個回合受到的傷害減半" % P(ctx).name)


func c_soul_harvest(ctx: Dictionary) -> bool:
	if not await pick_player(ctx, "tp", harvest_seats(ctx["seat"]), "亡靈收割：選擇英雄（牠的前 3 隻召喚物各受到 2 點傷害並露出破綻）", "damage_area_summons", preview(ctx, 2, true)):
		return false
	ctx["targets"].clear()
	for u in E.players[ctx["tp"]].board.slice(0, 3):
		add_target(ctx, u.uid)
	return true


func a_soul_harvest(ctx: Dictionary) -> void:
	for u in E.players[ctx["tp"]].board.slice(0, 3):
		sdmg(ctx, u, 2)
		expose(u)


func raid_damage(u) -> int:
	return 9 if E.has_temp(u, "exposed") else 3


func c_shadow_raid(ctx: Dictionary) -> bool:
	return await pick_unit(ctx, "t", E.all_units(), "暗影襲擊：選擇目標（%d 點傷害，有破綻則 ×3）" % preview(ctx, 3, true), "raid", preview(ctx, 3, true))


func a_shadow_raid(ctx: Dictionary) -> void:
	sdmg(ctx, ctx["t"], raid_damage(ctx["t"]))


func a_dusk(ctx: Dictionary) -> void:
	E.draw(P(ctx), 2 if P(ctx).board.is_empty() else 1)


func c_dusk(ctx: Dictionary) -> bool:
	add_target(ctx, me(ctx).uid)
	return true


func c_united_will(ctx: Dictionary) -> bool:
	for u in P(ctx).board:
		if E.soul_rank(u) > 0:
			add_target(ctx, u.uid)
	return true


func a_united_will(ctx: Dictionary) -> void:
	E.draw(P(ctx), will_count(P(ctx)))


func d_c_silver_spear(ctx: Dictionary) -> bool:
	return await pick_unit(ctx, "t", E.all_units(), "不屈銀槍：選擇目標（3 點傷害，並露出破綻）", "damage", 3)


func d_a_silver_spear(ctx: Dictionary) -> void:
	E.damage(me(ctx), ctx["t"], 3, "effect")
	expose(ctx["t"])


func d_c_rally_horn(ctx: Dictionary) -> bool:
	var cs = await E.choose_cards(ctx["seat"], horn_pool(P(ctx)), 1, 1, "集結號角：從牌堆選一個一般亡魂召喚", ctx["cancellable"], "rally")
	if cs == null or cs.is_empty():
		return false
	ctx["pick"] = cs[0]
	return true


func d_a_rally_horn(ctx: Dictionary) -> void:
	var p = P(ctx)
	E.gain_soul(p, -E.HORN_COST, "pay")
	await E.summon_card(p, ctx["pick"])
	E.shuffle_cards(p.deck)
