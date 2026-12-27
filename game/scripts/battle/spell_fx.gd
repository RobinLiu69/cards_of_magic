extends RefCounted
## 法術與裝置的 3D 演出（依卡牌 id、元素、派系挑選特效）。
## play(view, ev) 會 await 到「效果命中」的時間點，之後的傷害事件才接著播放。
## 顏色一律用 Ink.PALETTES 的名稱：法術是紙頁上唯一鮮豔的東西。

const Ink := preload("res://scripts/battle/ink.gd")


static func play(view, ev: Dictionary) -> void:
	var vfx = view.vfx
	var kind := str(ev.get("kind", ""))
	var seat := int(ev.get("seat", -1))
	var src: Vector3 = view.caster_position(seat, int(ev.get("src", -1)))
	var hand: Vector3 = view.cast_point(seat, int(ev.get("src", -1)))
	var targets: Array = []          # 身體中心：投射物朝這裡飛，碰到表面就停
	var hits: Array = []             # 從施法者看過去的身體表面：爆炸、噴濺、刀痕在這裡
	var grounds: Array = []
	for uid in ev.get("targets", []):
		var p = view.unit_center(int(uid))
		if p != null:
			targets.append(p)
			hits.append(view.unit_surface(int(uid), hand))
			grounds.append(view.unit_ground(int(uid)))
	var tgt: Vector3 = targets[0] if not targets.is_empty() else view.zone_center(seat) + Vector3(0, 0.6, 0)
	var hit: Vector3 = hits[0] if not hits.is_empty() else tgt
	var gnd: Vector3 = grounds[0] if not grounds.is_empty() else view.zone_center(seat)
	var me: Vector3 = view.hero_ground(seat)
	# 道具出現的位置：鏡頭看得到、又不會被血量徽章擋住
	var side: Vector3 = Vector3(me.x + (1.9 if me.x <= 0.0 else -1.9), 0.0, me.z + (-1.9 if me.z > 1.0 else 0.3))
	var faction := str(CardDB.card(kind).get("faction", ""))
	var element := str(ev.get("element", CardDB.card(kind).get("element", "")))
	var target_seat: int = seat
	if not (ev.get("targets", []) as Array).is_empty():
		target_seat = view.seat_of_unit(int(ev["targets"][0]))
	match kind:
		# ---------------- 元素法師
		"fireball", "greater_fireball":
			var big := kind == "greater_fireball"
			Sfx.play("fire")
			vfx.magic_circle(src, "fire", 1.6 if big else 1.3, 0.9)
			hit = await vfx.projectile(hand, tgt, "fire", 0.42 if big else 0.27, 0.55, 1.2)
			vfx.explosion(hit, "fire", 1.8 if big else 1.15)
			if big:
				vfx.pillar(gnd, "fire", 0.9, 0.9, 7.0)
		"water_ball":
			Sfx.play("water")
			var tl := targets if not targets.is_empty() else [tgt]
			await vfx.volley(hand, tl, "water", 0.18, 0.19, 0.45, "fx_comet")
			for p in (hits if not hits.is_empty() else tl):
				vfx.burst(p, "water", 22, 4.0, 0.2, 0.7, Vector3(0, -8, 0))
				vfx.stain(p, "water", 0.8, 1.6)
		"tidal_wave":
			Sfx.play("water")
			var zc: Vector3 = view.zone_center(target_seat)
			var ow: Vector3 = zc.normalized()
			await vfx.wave(-ow * (1.6 if view.alive_seats().size() < 3 and view.arena.zones.size() == 2 else 0.4), ow * (view.row_front(target_seat) - 1.1), "water", 6.4 if view.arena.zones.size() == 2 else 4.4, 0.7)       # 浪打在第一排身上碎開
			for u in view.units_of_seat(target_seat):
				vfx.burst(u.surface_from(Vector3(0, 0.8, 0)), "water", 16, 3.6, 0.2, 0.7, Vector3(0, -8, 0))
			vfx.stain(zc, "water", 3.0, 2.2)
		"absorb", "flourish":
			Sfx.play("nature")
			vfx.vine(gnd, "wood", 1.9, 1.0)
			vfx.magic_circle(gnd, "wood", 1.1, 0.9)
			await vfx.wait(0.5)
		"blow_away":
			Sfx.play("wind")
			await vfx.tornado(gnd, "wind", 1.0, 3.0)
		"storm":
			Sfx.play("wind")
			for s in view.alive_seats():
				if s != seat:
					vfx.tornado(view.hero_ground(s), "wind", 1.2, 3.8)
			await vfx.wait(0.9)
		"rockfall":
			Sfx.play("earth")
			var us: Array = view.units_of_seat(target_seat, false)
			if us.is_empty():
				await vfx.rock_fall(view.zone_center(target_seat), 5, 1.5)
			else:
				for i in us.size():
					var pos: Vector3 = view.unit_ground_node(us[i])
					if i == us.size() - 1:
						await vfx.rock_fall(pos, 3, 0.45)
					else:
						vfx.rock_fall(pos, 3, 0.45)
		"stone_skin":
			Sfx.play("earth", -6.0)
			for u in view.units_of_seat(seat):
				vfx.burst(view.unit_ground_node(u), "earth", 8, 2.2, 0.34, 0.7, Vector3(0, -3, 0), 60.0)
				vfx.bubble(view.unit_center_node(u), "earth", 1.0, 0.8)
			Sfx.play("shield")
			await vfx.wait(0.5)
		"flame_totem":
			Sfx.play("fire")
			vfx.magic_circle(Vector3.ZERO, "fire", 7.5, 1.2)
			for u in view.all_unit_nodes():
				if u.card_id != "fire_spirit":
					vfx.burst(u.center_position(), "fire", 14, 3.0, 0.26, 0.6, Vector3(0, 2, 0))
			vfx.shake(0.15)
			await vfx.wait(0.6)
		"stream_totem", "hurricane_totem":
			var el := "water" if kind == "stream_totem" else "wind"
			Sfx.play(el, -4.0)
			vfx.spiral(me, el, 2.4, 0.8)
			await vfx.wait(0.4)
		"moss_totem":
			Sfx.play("nature")
			vfx.vine(gnd, "wood", 1.7, 0.9)
			vfx.bubble(tgt, "wood", 1.0, 0.8)
			await vfx.wait(0.5)
		"rockslide_totem":
			Sfx.play("earth")
			await vfx.rock_fall(gnd, 3, 0.4)
			vfx.bubble(view.unit_center(view.hero_uid(seat)), "earth", 1.15, 0.7)
		# ---------------- 邪靈術士
		"shadow_strike":
			Sfx.play("dark")
			vfx.magic_circle(src, "warlock", 1.4, 0.9)
			vfx.projectile(hand, tgt, "warlock", 0.24, 0.42, 1.6)
			await vfx.wait(0.18)
			await vfx.shadow_hand(gnd, "warlock", 1.25)
			vfx.explosion(hit, "warlock", 1.0)
		"soul_drain":
			Sfx.play("sacrifice")
			vfx.shadow_hand(gnd, "warlock", 0.9)
			vfx.cloud(gnd, "warlock", 0.7, 1.0)
			await vfx.soul_stream(tgt, src + Vector3(0, 1.2, 0), "warlock", 7, 0.6)
		"soul_chain":
			Sfx.play("dark")
			await vfx.chain(hand, tgt, "warlock", 0.9)
			vfx.stain(gnd, "ink", 0.8, 1.8)
		"wither", "ritual_scepter":
			Sfx.play("dark")
			hit = await vfx.projectile(hand, tgt, "plague" if kind == "wither" else "warlock", 0.22, 0.45, 1.0)
			vfx.explosion(hit, "warlock", 0.85)
		"fel_overload":
			Sfx.play("dark")
			vfx.pillar(me, "blood", 0.7, 0.9, 5.0)
			vfx.stain(me, "ink", 1.3, 2.0)
			await vfx.wait(0.5)
		"raise_dead":
			Sfx.play("dark")
			var zc2: Vector3 = view.zone_center(seat)
			vfx.magic_circle(zc2, "warlock", 3.0, 1.4)
			vfx.cloud(zc2, "warlock", 2.0, 1.4)
			for dx in [-1.4, 0.2, 1.5]:
				vfx.shadow_hand(zc2 + Vector3(dx, 0, randf_range(-0.6, 0.6)), "warlock", randf_range(0.6, 0.85))
				await vfx.wait(0.12)
			await vfx.wait(0.45)
		"doom_necklace":
			Sfx.play("dark", -4.0)
			await vfx.chain(src + Vector3(0, 1.0, 0), tgt, "warlock", 0.6)
		# ---------------- 聖光法師
		"judgment":
			Sfx.play("holy")
			vfx.magic_circle(gnd, "holy", 1.5, 1.1)
			hit = await vfx.sword_fall(gnd, "holy", 1.35)
			vfx.explosion(hit, "holy", 1.3)
		"heal", "hope", "manna", "absorb_holy", "light_wisp":
			Sfx.play("heal")
			vfx.magic_circle(gnd, "holy", 1.1, 0.9)
			vfx.spiral(gnd, "holy", 2.0, 0.9, 0.6)
			await vfx.wait(0.45)
		"cleanse":
			Sfx.play("holy", -6.0)
			vfx.bubble(tgt, "holy", 1.2, 0.8)
			vfx.burst(hit, "holy", 14, 1.6, 0.2, 1.0, Vector3(0, 1.2, 0))
			await vfx.wait(0.4)
		"sanctuary":
			Sfx.play("shield")
			vfx.bubble(tgt, "holy", 1.35, 1.1)
			vfx.pillar(gnd, "holy", 0.45, 0.8, 5.0)
			await vfx.wait(0.5)
		"divine_protection":
			Sfx.play("shield")
			vfx.wings(me, "holy", view.hero_yaw(seat), 1.15, 1.0)
			vfx.bubble(view.unit_center(view.hero_uid(seat)), "holy", 1.4, 1.0)
			vfx.magic_circle(me, "holy", 1.6, 1.0)
			await vfx.wait(0.5)
		"redemption":
			Sfx.play("holy")
			vfx.pillar(view.zone_center(seat), "holy", 0.95, 1.1, 10.0)
			await vfx.wait(0.6)
		"guidance":
			Sfx.play("holy", -4.0)
			vfx.spiral(me, "holy", 2.5, 0.9)
			await vfx.wait(0.4)
		"holy_sword":
			Sfx.play("attack")
			await vfx.crescent(hand, tgt, "holy", 1.4, 0.24)
			vfx.burst(hit, "holy", 18, 3.0, 0.22, 0.5)
		"blessed_disciple", "silent_disciple":
			Sfx.play("holy", -8.0)
			vfx.beam(src + Vector3(0, 0.8, 0), tgt, "holy" if kind == "blessed_disciple" else "ink", 0.05, 0.6, 0.08)
			await vfx.wait(0.3)
		"gate_of_light":
			Sfx.play("shield")
			vfx.beam(hand, tgt, "holy", 0.08, 0.6, 0.05)
			vfx.bubble(tgt, "holy", 1.2, 0.8)
			await vfx.wait(0.35)
		# ---------------- 奧術學者
		"arcane_energy", "arcane_charge":
			Sfx.play("arcane")
			hit = await vfx.projectile(hand, tgt, "arcane", 0.24, 0.38, 0.5, "fx_dart")
			vfx.explosion(hit, "arcane", 0.8)
		"arcane_missiles", "arcane_stag":
			Sfx.play("arcane")
			var tl2 := targets if not targets.is_empty() else [tgt]
			vfx.magic_circle(src, "arcane", 1.1, 0.8)
			await vfx.volley(hand, tl2, "arcane", 0.1, 0.20, 0.4)
			for p in (hits if not hits.is_empty() else tl2):
				vfx.burst(p, "arcane", 10, 3.0, 0.2, 0.5)
		"arcane_cleave":
			Sfx.play("arcane")
			await vfx.crescent(hand, tgt, "arcane", 1.9, 0.3)
			vfx.explosion(hit, "arcane", 1.4)
		"arcane_gun":
			Sfx.play("arcane")
			vfx.beam(src + Vector3(0, 0.6, 0), tgt, "arcane", 0.10, 0.4, 0.28)
			vfx.beam(src + Vector3(0, 0.6, 0), tgt, "arcane", 0.04, 0.35, 0.45)
			await vfx.wait(0.1)
			vfx.explosion(hit, "arcane", 1.0)
		"disrupt":
			Sfx.play("counter")
			vfx.magic_circle(gnd, "warlock", 1.8, 0.9)
			vfx.burst(hit, "arcane", 20, 4.0, 0.22, 0.6, Vector3.ZERO)
			await vfx.wait(0.4)
		"barrier":
			Sfx.play("shield")
			for u in view.units_of_seat(seat):
				vfx.bubble(view.unit_center_node(u), "arcane", 1.05, 1.0)
			await vfx.wait(0.5)
		"wisdom", "foresight", "arcane_battery", "old_tome":
			Sfx.play("arcane", -6.0)
			vfx.spiral(me, "arcane", 2.4, 0.8)
			await vfx.wait(0.35)
		# ---------------- 污毒派系
		"sudden_death":
			Sfx.play("plague")
			hit = await vfx.projectile(hand, tgt, "plague", 0.25, 0.5, 1.2)
			vfx.explosion(hit, "plague", 1.0)
			vfx.cloud(gnd, "plague", 0.8, 1.3, true)
		"weather_vane":
			Sfx.play("wind")
			vfx.tornado(Vector3.ZERO, "plague", 1.2, 3.0)
			await vfx.wait(0.6)
		"pestilence", "pandemic", "mutation", "bio_spread", "bestow":
			Sfx.play("plague")
			if kind == "pandemic":
				for s in view.alive_seats():
					vfx.cloud(view.zone_center(s), "plague", 1.8, 1.5, true)
			elif kind == "pestilence":
				vfx.cloud(view.zone_center(seat), "plague", 1.7, 1.4, true)
			else:
				for p in targets:
					vfx.projectile(hand, p, "plague", 0.24, 0.5, 1.5)
				await vfx.wait(0.5)
				for g in grounds:
					vfx.cloud(g, "plague", 1.1, 1.2)
			await vfx.wait(0.4)
		"plague_reversal":
			Sfx.play("heal", -4.0)
			vfx.spiral(gnd, "plague", 2.0, 0.9)
			await vfx.wait(0.4)
		"sick_leave", "spread_fear", "quack_luggage", "terminal_care", "gas_device":
			Sfx.play("plague", -4.0)
			vfx.cloud(me, "plague", 1.1, 1.1, kind == "spread_fear")
			await vfx.wait(0.4)
		# ---------------- 詐術術師
		"stealing_hand", "pickpocket", "switcheroo", "robbery":
			Sfx.play("steal", -4.0)
			if kind == "switcheroo":
				vfx.apparition("pl_hat", "trickster", side, 1.3, 1.1)
			elif kind == "robbery":
				vfx.apparition("pl_sack", "trickster", side, 1.4, 1.1, PI, 1.6)
			for g in (grounds if not grounds.is_empty() else [gnd]):
				if int(ev.get("seat", -1)) != target_seat:
					vfx.stain(g, "ink", 0.8, 1.4)
					vfx.burst(g + Vector3(0, 0.8, 0), "trickster", 14, 2.6, 0.18, 0.6)
			await vfx.wait(0.35)
		"mimicry", "plagiarism":
			Sfx.play("bluff", -4.0)
			vfx.apparition("pl_mask" if kind == "mimicry" else "pl_quill", "trickster", side + Vector3(0, 0.9 if kind == "mimicry" else 0.0, 0), 1.3, 1.2)
			vfx.magic_circle(me, "trickster", 1.4, 1.0)
			await vfx.wait(0.45)
		"pass_swap", "empty_handed", "trade_guide", "refractor", "demon_gift", "sata", "sadin":
			Sfx.play("bluff", -5.0)
			vfx.card_shower(me + Vector3(0, 0.8, 0), "trickster", 7 if kind == "empty_handed" else 5, 2.2)
			if kind == "empty_handed":
				vfx.apparition("pl_wolf", "trickster", side, 1.5, 1.2)
			elif kind == "pass_swap":
				vfx.spiral(me, "trickster", 2.2, 0.8)
			await vfx.wait(0.4)
		"eavesdrop":
			Sfx.play("steal", -6.0)
			var back: Vector3 = view.hero_ground(target_seat)
			back = Vector3(back.x + 1.8, 0.0, back.z + (-1.5 if back.z > 1.0 else 0.2))
			back = vfx.apparition("pl_door", "trickster", back, 1.5, 1.3)
			vfx.beam(back + Vector3(0, 1.2, 0), view.cast_point(target_seat, -1), "trickster", 0.05, 0.6, 0.04)
			await vfx.wait(0.45)
		"covert_action":
			Sfx.play("steal", -4.0)
			vfx.apparition("pl_door", "trickster", side, 1.45, 1.3)
			for u in view.units_of_seat(seat):
				vfx.cloud(view.unit_ground_node(u), "ink", 0.7, 1.0)
			await vfx.wait(0.45)
		# ---------------- 夢境行者
		"nm_pursuit":
			Sfx.play("dream", -3.0, 0.8)
			vfx.stain(gnd, "ink", 0.8, 1.6)
			await vfx.crescent(hand, tgt, "dream", 1.2, 0.22)
			vfx.burst(hit, "dream", 18, 3.2, 0.2, 0.5)
		"nm_scorned":
			Sfx.play("dream", -3.0, 0.75)
			var zs: Vector3 = view.zone_center(seat)
			vfx.magic_circle(zs, "dream", 1.8, 1.1)
			vfx.apparition("pl_mask", "dream", zs + Vector3(-1.4, 0.9, 0), 1.0, 1.1, PI - 0.5)
			vfx.apparition("pl_mask", "dream", zs + Vector3(1.4, 0.9, 0), 1.0, 1.1, PI + 0.5)
			await vfx.wait(0.5)
		"nm_shackle":
			Sfx.play("dark", -2.0)
			var fr: Vector3 = view.facing_of(int(ev["targets"][0])) if not targets.is_empty() else Vector3(0, 0, 1)
			for a in [-0.75, 0.75]:                         # 從斜前方的地面拉過來，不經過隔壁的人
				vfx.chain(gnd + fr.rotated(Vector3.UP, a) * 2.3, tgt, "dream", 1.0)
			await vfx.wait(0.45)
			vfx.bubble(tgt, "dream", 1.0, 0.8)
		"nm_wall":
			Sfx.play("shield", -1.0, 0.8)
			var fy: float = view.hero_yaw(seat)                 # 牆立在高台前緣，夾在英雄與召喚物之間
			vfx.apparition("pl_wall", "dream", Vector3(me.x, 0, me.z) + Vector3(0, 0, -1).rotated(Vector3.UP, fy) * 1.52, 1.12, 1.4, fy, 0.0, 0.0, true)
			await vfx.wait(0.5)
		"nm_witness":
			Sfx.play("dream", -2.0, 0.7)
			vfx.apparition("pl_hourglass", "dream", side, 1.45, 1.5)
			vfx.magic_circle(me, "dream", 1.6, 1.3)
			await vfx.wait(0.55)
		"nm_abyss":
			Sfx.play("dark", 0.0, 0.7)
			var h2: Vector3 = view.hero_ground(target_seat)
			vfx.stain(h2, "ink", 1.6, 2.2)
			var behind: Vector3 = Vector3(0, 0, 1).rotated(Vector3.UP, view.hero_yaw(target_seat))      # 大眼睛在背後睜開，越過肩膀盯著看
			var hs = view.units[view.hero_uid(target_seat)].solid()
			var straight: bool = behind.z < -0.7
			var eye_at: Vector3 = h2 + (behind * (view.Space.reach(hs, h2.y, h2.y + 3.4, view.Space.bearing(behind)) + 0.6) if straight else Vector3(1.9 if h2.x < 0.0 else -1.9, 0, 0.6))
			vfx.apparition("pl_eye", "dream", eye_at + Vector3(0, 0.5, 0), 1.6, 1.6, PI, 0.0, 0.2, straight)
			await vfx.wait(0.5)
			vfx.bubble(tgt, "dream", 1.4, 1.0)
		"nm_fortune", "sd_sorrow", "interlude":
			Sfx.play("dream", -3.0, 0.85 if kind == "nm_fortune" else 1.1)
			var prop: String = {"nm_fortune": "pl_mask_sad", "sd_sorrow": "pl_mask", "interlude": "pl_gramophone"}[kind]
			vfx.apparition(prop, "dream", side + Vector3(0, 0.0 if kind == "interlude" else 0.9, 0), 1.35, 1.3)
			vfx.spiral(me, "dream", 2.2, 0.9)
			await vfx.wait(0.45)
		"sd_cake", "sd_feast":
			Sfx.play("dream", -2.0, 1.15)
			var table: Vector3 = side if kind == "sd_cake" else Vector3.ZERO
			vfx.apparition("pl_cake" if kind == "sd_cake" else "pl_feast", "dream", table, 1.4 if kind == "sd_cake" else 2.1, 1.6, PI, 1.8)
			await vfx.wait(0.45)
			if kind == "sd_cake":
				vfx.bubble(view.unit_center(view.hero_uid(seat)), "dream", 1.3, 0.9)
			else:
				for p in targets:
					vfx.burst(p, "dream", 14, 1.6, 0.2, 1.0, Vector3(0, 1.2, 0))
		"sd_kiss", "kiss_end":
			Sfx.play("dream", -2.0, 1.2)
			if kind == "sd_kiss":
				vfx.apparition("pl_letter", "dream", side + Vector3(0, 1.0, 0), 1.2, 1.2)
			for p in targets:
				vfx.projectile(hand, p, "dream", 0.18, 0.5, 1.5)
			await vfx.wait(0.5)
			for g in grounds:
				vfx.spiral(g, "dream", 2.0, 0.9, 0.6)
		"sd_flowers", "mystic_flower":
			Sfx.play("dream", -4.0, 1.1)
			if kind == "sd_flowers":
				vfx.magic_circle(view.zone_center(seat), "dream", 2.6, 1.2)
			for g in grounds:
				vfx.spiral(g, "dream", 1.6, 0.8, 0.5)
			await vfx.wait(0.4)
		"sd_haven":
			Sfx.play("dream", -3.0)
			vfx.apparition("pl_bed", "dream", side, 1.35, 1.5, PI + 0.6, 1.4)
			for p in targets:
				vfx.bubble(p, "dream", 1.1, 1.0)
			await vfx.wait(0.45)
		"sd_tech", "morph_device":
			Sfx.play("device")
			if targets.is_empty() or kind == "sd_tech":
				vfx.spiral(me, "dream", 2.4, 0.8)
				await vfx.wait(0.35)
			else:
				vfx.beam(src + Vector3(0, 1.0, 0), tgt, "dream", 0.09, 0.4, 0.30)
				await vfx.wait(0.12)
				vfx.explosion(hit, "dream", 0.9)
		"laike", "nightmare":
			Sfx.play("dream", -3.0)
			vfx.cloud(me, "dream", 1.2, 1.1)
			await vfx.wait(0.35)
		# ---------------- 隕落戰士
		"onslaught":
			Sfx.play("march")
			var zo: Vector3 = view.zone_center(seat)
			vfx.apparition("pl_banner_war", "fallen", side, 1.05, 1.5, view.hero_yaw(seat), 1.6)
			vfx.shockwave(zo, "fallen", 3.0, 0.7)
			for u in view.units_of_seat(seat):
				vfx.spiral(view.unit_ground_node(u), "fallen", 1.8, 0.8, 0.6)
			await vfx.wait(0.55)
		"armor_plating":
			Sfx.play("shield", 0.0, 0.85)
			vfx.apparition("pl_cuirass", "fallen", side, 1.3, 1.4, PI, 1.4)
			for u in view.units_of_seat(seat):
				vfx.bubble(view.unit_center_node(u), "fallen", 1.05, 1.0)
			await vfx.wait(0.5)
		"soul_harvest":
			Sfx.play("soul", -1.0, 0.75)
			var zh: Vector3 = view.zone_center(target_seat)
			vfx.apparition("pl_scythe", "fallen", Vector3(zh.x * 0.4 + 1.5, 0.15, zh.z * 0.4), 1.5, 1.2, PI, 0.0, 0.7)
			await vfx.wait(0.25)
			for i in targets.size():
				vfx.slash(hits[i], hits[i] - targets[i], "fallen", 1.1, 0.2, 1.0 if i % 2 == 0 else -1.0)
				await vfx.wait(0.14)
			await vfx.wait(0.12)
		"shadow_raid":
			Sfx.play("dark", -2.0, 1.15)
			vfx.stain(gnd, "ink", 0.9, 1.8)
			vfx.apparition("pl_dagger", "fallen", gnd + Vector3(-0.95 if gnd.x > -2.0 else 0.95, 0, 0.1), 1.65, 1.1, PI, 0.0, 0.0)
			await vfx.wait(0.26)
			vfx.slash(hit, hit - tgt, "fallen", 1.05, 0.18, 1.0)
			await vfx.slash(hit, hit - tgt, "ink", 1.05, 0.18, -1.0)
			vfx.explosion(hit, "fallen", 0.95)
		"dusk":
			Sfx.play("soul", -4.0, 0.7)
			vfx.apparition("pl_dusk", "fallen", side, 1.05, 1.6, PI, 0.0, 0.05)
			await vfx.wait(0.5)
		"united_will":
			Sfx.play("march", -3.0)
			vfx.magic_circle(me, "fallen", 1.9, 1.1)
			for u in view.units_of_seat(seat, false):
				vfx.projectile(view.unit_center_node(u), me + Vector3(0, 1.3, 0), "fallen", 0.16, 0.5, 1.0)
			vfx.apparition("pl_oath", "fallen", side, 0.95, 1.4)
			await vfx.wait(0.55)
		"lost_crystal":
			Sfx.play("soul", -4.0, 1.1)
			await vfx.soul_stream(src + Vector3(0, 1.0, 0), view.unit_center(view.hero_uid(seat)), "fallen", 4, 0.45)
		"silver_spear":
			Sfx.play("attack")
			hit = await vfx.projectile(hand, tgt, "fallen", 0.30, 0.26, 0.1, "fx_dart")
			vfx.beam(hand, tgt, "fallen", 0.07, 0.3, 0.0)
			vfx.explosion(hit, "fallen", 0.95)
		"rally_horn":
			Sfx.play("march")
			for i in 3:
				vfx.shockwave(src, "fallen", 1.6 + i * 1.3, 0.7)
				await vfx.wait(0.13)
			vfx.magic_circle(view.zone_center(seat), "fallen", 2.4, 1.0)
			await vfx.wait(0.25)
		"centurion":
			Sfx.play("march", -5.0, 1.2)
			vfx.beam(src + Vector3(0, 1.4, 0), tgt, "fallen", 0.05, 0.5, 0.02)
			vfx.spiral(gnd, "fallen", 1.8, 0.6, 0.6)
			await vfx.wait(0.35)
		"devourer":
			Sfx.play("sacrifice", 0.0, 0.8)
			vfx.shadow_hand(gnd, "fallen", 1.15)
			vfx.cloud(gnd, "fallen", 0.8, 1.0)
			await vfx.soul_stream(tgt, src + Vector3(0, 0.9, 0), "fallen", 6, 0.5)
		"soul_songstress":
			Sfx.play("dream", -2.0, 1.25)
			for g in grounds:
				vfx.spiral(g, "fallen", 2.2, 1.2, 0.8)
			for i in 3:
				vfx.beam(src + Vector3(0, 1.45 + 0.09 * i, 0), tgt + Vector3(0, 0.09 * i, 0), "fallen", 0.022, 0.9, 0.05)
			await vfx.soul_stream(src + Vector3(0, 1.5, 0), tgt, "fallen", 5, 0.6)
		# ---------------- 其他（召喚物效果）
		"wood_spirit":
			Sfx.play("nature", -6.0)
			for p in targets:
				vfx.burst(p, "wood", 12, 1.4, 0.18, 1.0, Vector3(0, 1.2, 0))
			await vfx.wait(0.3)
		"guardian":
			Sfx.play("shield", -4.0)
			vfx.bubble(tgt, "holy", 1.3, 0.9)
			await vfx.wait(0.3)
		_:
			var pal := Ink.palette_of(faction, element)
			Sfx.play(_faction_sound(faction, element), -4.0)
			if targets.is_empty():
				vfx.spiral(me, pal, 2.2, 0.8)
				await vfx.wait(0.35)
			else:
				for p in targets:
					vfx.projectile(hand, p, pal, 0.2, 0.45, 1.0)
				await vfx.wait(0.45)
				for p in hits:
					vfx.burst(p, pal, 18, 3.0, 0.22, 0.5)


static func _faction_sound(faction: String, element: String) -> String:
	match element:
		"fire":
			return "fire"
		"water":
			return "water"
		"wood":
			return "nature"
		"wind":
			return "wind"
		"earth":
			return "earth"
	match faction:
		"warlock":
			return "dark"
		"holy":
			return "holy"
		"arcane":
			return "arcane"
		"plague":
			return "plague"
		"trickster":
			return "bluff"
		"dream":
			return "dream"
		"fallen":
			return "soul"
	return "card_play"
