extends RefCounted
## 卡牌效果。每張法術可定義：
##   c_<id>(ctx) -> bool   選擇目標與代價（可取消；ctx.second = 貝爾的第二次觸發，只重選目標）
##   p_<id>(ctx)           支付代價（只做一次）
##   a_<id>(ctx)           結算效果
## 裝置：d_c_<id>(ctx) -> bool、d_a_<id>(ctx)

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
	var others: Array = p.hand.filter(func(x): return x != c)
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
		"disrupt":
			return false
		"arcane_cleave":
			return E.energy_available(p) > 0
		"arcane_missiles":
			return p.energy_discarded > 0
	return true


func can_use_device(p, d) -> bool:
	if d.zone != "device" or d.owner != p.seat or not p.alive or E.current != p.seat:
		return false
	if d.used_turn == E.turn_number or d.uses_left == 0:
		return false
	match d.id:
		"elemental_staff", "ritual_scepter", "arcane_staff", "crow_doctor_mask":
			return false
		"blessed_disciple":
			return p.turns_taken >= 2 and not E.other_alive_seats(p.seat).is_empty()
		"silent_disciple":
			return p.turns_taken >= 2 and E.other_alive_seats(p.seat).any(func(s): return not E.players[s].hand.is_empty())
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
			return not E.other_alive_seats(p.seat).is_empty()
	return true


# ---------------------------------------------------------------- 共用

func P(ctx: Dictionary):
	return E.players[ctx["seat"]]


func me(ctx: Dictionary):
	return E.players[ctx["seat"]].hero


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
	if ctx["second"]:
		return true
	var cands: Array = E.spirits_for(P(ctx), element)
	if cands.is_empty():
		return false
	var u = cands[0]
	if cands.size() > 1:
		u = await E.choose_unit(ctx["seat"], cands, "選擇要棄置的%s精靈" % ELEM_NAMES[element], ctx["cancellable"], "spirit_cost")
	if u == null:
		return false
	ctx["spirit"] = u
	return true


func pick_hand_cost(ctx: Dictionary, n: int, prompt: String, intent: String) -> bool:
	if ctx["second"]:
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
	return E.all_units().filter(func(u): return E.eff_hp(u) < 2)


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
		return E.eff_hp(u) <= 2 or E.eff_atk(u) >= 8)


func own_unit_targets(ctx: Dictionary) -> void:
	for u in E.units_of(P(ctx)):
		add_target(ctx, u.uid)


# ---------------------------------------------------------------- 召喚時

func on_summoned(p, c) -> void:
	match c.id:
		"light_wisp":
			var plagued: Array = E.alive_seats().filter(func(s): return E.players[s].plague > 0)
			var idx := 0
			if not plagued.is_empty():
				idx = await E.choose_option(p.seat, ["為一個單位恢復 5 點血量", "淨化一名玩家三層瘟疫"], "光靈：選擇效果", false, "wisp")
			if idx == 0:
				var t = await E.choose_unit(p.seat, E.all_units(), "光靈：選擇恢復 5 點血量的單位", false, "heal", 5)
				if t != null:
					E.emit_ev({"t": "fx", "kind": "light_wisp", "seat": p.seat, "src": c.uid, "targets": [t.uid]})
					E.heal(p.seat, t, 5)
			else:
				var s: int = await E.choose_player(p.seat, plagued, "光靈：選擇要淨化瘟疫的玩家", false, "cleanse", 3)
				if s >= 0:
					E.emit_ev({"t": "fx", "kind": "cleanse", "seat": p.seat, "src": c.uid, "targets": [E.players[s].hero.uid]})
					E.cleanse(p.seat, E.players[s], 3)
		"twin_demon":
			var twin = null
			for d in p.deck:
				if d.id == "twin_demon":
					twin = d
					break
			if twin != null and p.board.size() < E.MAX_BOARD:
				E.note("雙生惡魔：牽動牌庫中的另一個雙生惡魔")
				await E.summon_card(p, twin)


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
	for s in E.other_alive_seats(ctx["seat"]):
		var q = E.players[s]
		if q.hand.is_empty():
			continue
		var cs = await E.choose_cards(s, q.hand, 1, 1, "風暴：選擇一張手牌丟棄", false, "discard")
		for c in cs:
			E.discard_from_hand(q, c)


func c_rockfall(ctx: Dictionary) -> bool:
	var seats: Array = E.alive_seats().filter(func(s): return not E.players[s].board.is_empty())
	if not await pick_player(ctx, "tp", seats, "落石術：選擇一名英雄（對其所有召喚物各造成 3 點傷害）", "damage_area_summons", preview(ctx, 3, true)):
		return false
	for u in E.players[ctx["tp"]].board:
		add_target(ctx, u.uid)
	return true


func a_rockfall(ctx: Dictionary) -> void:
	for u in E.players[ctx["tp"]].board.duplicate():
		sdmg(ctx, u, 3, true)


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
	return await pick_unit(ctx, "t", soul_drain_targets(), "靈魂汲取：選擇血量低於 2 的單位獻祭", "kill")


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
	if c.zone == "stack" or c.zone == "tome":
		await E.sacrifice(c)
		return
	var t = await E.choose_unit(ctx["seat"], E.all_units(), "凋零：選擇目標（3 點傷害）", false, "damage", 3)
	if t != null:
		E.damage(me(ctx), t, 3, "spell")


func a_fel_overload(ctx: Dictionary) -> void:
	var p = P(ctx)
	E.lose_hp(p.hero, 2, "fel_overload")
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
	var budget := 10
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
	return await pick_player(ctx, "tp", E.other_alive_seats(ctx["seat"]), "厄運項鍊：選擇猜拳對象", "rps_target")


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
	return await pick_unit(ctx, "t", ts, "審判：斬殺血量≤2、攻擊力≥8 的單位，或手牌 10 張的英雄", "kill")


func a_judgment(ctx: Dictionary) -> void:
	var t = ctx.get("t")
	if t != null and E.on_field(t):
		E.destroy(t)
	var p = P(ctx)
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
		idx = await E.choose_option(ctx["seat"], ["恢復 5 點血量（非己方英雄）", "淨化三層瘟疫"], "治療：選擇效果", ctx["cancellable"], "heal_mode")
		if idx < 0:
			return false
	ctx["mode"] = idx
	if idx == 0:
		var cands: Array = E.all_units().filter(func(u): return u != p.hero)
		return await pick_unit(ctx, "t", cands, "治療：選擇恢復 5 點血量的單位（不能是自己的英雄）", "heal", 5)
	return await pick_player(ctx, "tp", plagued, "治療：選擇要淨化三層瘟疫的玩家", "cleanse", 3)


func a_heal(ctx: Dictionary) -> void:
	if ctx["mode"] == 0:
		E.heal(ctx["seat"], ctx["t"], 5)
	else:
		E.cleanse(ctx["seat"], E.players[ctx["tp"]], 3)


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
			p.sword_dmg += 1
			p.sword_shield += 1
			E.emit_ev({"t": "sword", "seat": p.seat, "dmg": p.sword_dmg, "shield": p.sword_shield})
			E.note("聖劍強化：傷害 %d、護盾 %d" % [p.sword_dmg, p.sword_shield])
		2:
			for u in p.board.duplicate():
				E.heal(ctx["seat"], u, 1)


func c_divine_protection(ctx: Dictionary) -> bool:
	add_target(ctx, me(ctx).uid)
	return true


func a_divine_protection(ctx: Dictionary) -> void:
	var h = me(ctx)
	E.add_shield(h, 6 if h.shield == 0 else 3)


# --- 聖光裝置

func d_c_holy_sword(ctx: Dictionary) -> bool:
	var p = P(ctx)
	return await pick_unit(ctx, "t", E.all_summons(), "聖劍：選擇召喚物（%d 點傷害，獲得 %d 點護盾）" % [p.sword_dmg, p.sword_shield], "damage", p.sword_dmg)


func d_a_holy_sword(ctx: Dictionary) -> void:
	var p = P(ctx)
	E.damage(p.hero, ctx["t"], p.sword_dmg, "effect")
	E.add_shield(p.hero, p.sword_shield)


func d_c_blessed_disciple(ctx: Dictionary) -> bool:
	return await pick_player(ctx, "tp", E.other_alive_seats(ctx["seat"]), "祝福的信徒：選擇一名玩家抽牌", "draw_other")


func d_a_blessed_disciple(ctx: Dictionary) -> void:
	var n := 2 if E.quest_stage(P(ctx), "evangelism") >= 3 else 1
	E.draw(E.players[ctx["tp"]], n)


func d_c_silent_disciple(ctx: Dictionary) -> bool:
	var seats: Array = E.other_alive_seats(ctx["seat"]).filter(func(s): return not E.players[s].hand.is_empty())
	return await pick_player(ctx, "tp", seats, "沉默的信徒：選擇一名玩家丟棄手牌", "discard_other")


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
		E.note("奧術電池：智慧不需棄置，再抽一張")
		E.draw(p, 1)
	elif E.energy_in_hand(p) > 0:
		if await E.ask_yesno(ctx["seat"], "智慧：是否棄置一張奧術能量再抽一張？", "wisdom_discard"):
			E.discard_energy(p, 1)
			E.draw(p, 1)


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
	var x: int = P(ctx).energy_discarded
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
			n = await E.choose_number(ctx["seat"], 1, mx, "奧能劈斬：棄置幾張奧術能量？（每張 3 點傷害）", "energy")
		ctx["n"] = n
	var dmg: int = int(ctx["n"]) * 3
	return await pick_unit(ctx, "t", E.all_units(), "奧能劈斬：選擇目標（%d 點傷害）" % dmg, "damage", dmg)


func p_arcane_cleave(ctx: Dictionary) -> void:
	E.pay_energy(P(ctx), int(ctx["n"]))


func a_arcane_cleave(ctx: Dictionary) -> void:
	sdmg(ctx, ctx["t"], int(ctx["n"]) * 3)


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
	return await pick_player(ctx, "tp", seats, "毒氣裝置：選擇強制結算全部瘟疫的玩家（最多 5 層）", "gas")


func d_a_gas_device(ctx: Dictionary) -> void:
	var q = E.players[ctx["tp"]]
	await E.resolve_plague(q, mini(q.plague, 5), false)
