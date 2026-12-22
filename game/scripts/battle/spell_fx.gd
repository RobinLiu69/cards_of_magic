extends RefCounted
## 法術與裝置的 3D 演出（依卡牌 id、元素、派系挑選特效）。
## play(view, ev) 會 await 到「效果命中」的時間點，之後的傷害事件才接著播放。

const ELEM_COLORS := {
	"fire": Color(1.0, 0.45, 0.12), "water": Color(0.3, 0.65, 1.0), "wood": Color(0.4, 0.95, 0.35),
	"wind": Color(0.7, 1.0, 0.92), "earth": Color(0.8, 0.6, 0.35),
}
const DARK := Color(0.65, 0.2, 1.0)
const HOLY := Color(1.0, 0.85, 0.4)
const ARCANE := Color(0.45, 0.6, 1.0)
const PLAGUE := Color(0.45, 0.9, 0.15)


static func play(view, ev: Dictionary) -> void:
	var vfx = view.vfx
	var kind := str(ev.get("kind", ""))
	var seat := int(ev.get("seat", -1))
	var src: Vector3 = view.caster_position(seat, int(ev.get("src", -1)))
	var targets: Array = []
	for uid in ev.get("targets", []):
		var p = view.unit_center(int(uid))
		if p != null:
			targets.append(p)
	var tgt: Vector3 = targets[0] if not targets.is_empty() else view.zone_center(seat)
	var faction := str(CardDB.card(kind).get("faction", ""))
	var element := str(ev.get("element", CardDB.card(kind).get("element", "")))
	match kind:
		# ---------------- 元素法師
		"fireball", "greater_fireball":
			var big := kind == "greater_fireball"
			Sfx.play("fire")
			vfx.magic_circle(src, ELEM_COLORS["fire"], 1.4, 0.9)
			await vfx.projectile(src + Vector3(0, 1.2, 0), tgt, ELEM_COLORS["fire"], 0.5 if big else 0.32, 0.55, 1.4, true, Color(1, 0.9, 0.5))
			vfx.explosion(tgt, ELEM_COLORS["fire"], 1.8 if big else 1.1)
			if big:
				vfx.pillar(tgt, Color(1.0, 0.35, 0.05), 1.0, 0.9, 8.0)
		"water_ball":
			Sfx.play("water")
			var tl := targets if not targets.is_empty() else [tgt]
			await vfx.volley(src + Vector3(0, 1.0, 0), tl, ELEM_COLORS["water"], 0.18, 0.2, 0.45)
			for p in tl:
				vfx.burst(p, Color(0.6, 0.85, 1.0), 26, 3.5, 0.2, 0.6, Vector3(0, -6, 0))
		"tidal_wave":
			Sfx.play("water")
			var zone_seat: int = view.seat_of_unit(int(ev["targets"][0])) if not (ev.get("targets", []) as Array).is_empty() else seat
			var zc: Vector3 = view.zone_center(zone_seat)
			var from: Vector3 = zc.lerp(Vector3.ZERO, -0.35) if zc.length() > 0.1 else Vector3(0, 0, -5)
			await vfx.wave(Vector3.ZERO.lerp(zc, 0.2), zc + (zc.normalized() * 2.5), ELEM_COLORS["water"], 6.0, 0.75)
			for u in view.units_of_seat(zone_seat):
				vfx.burst(view.unit_center_node(u), Color(0.6, 0.85, 1.0), 20, 3.0, 0.2, 0.6)
		"absorb", "flourish":
			Sfx.play("nature")
			vfx.spiral(tgt - Vector3(0, 0.8, 0), ELEM_COLORS["wood"], 2.0, 0.9)
			vfx.burst(tgt, Color(0.5, 1.0, 0.4), 30, 2.0, 0.22, 1.2, Vector3(0, 1.0, 0))
			await vfx.wait(0.5)
		"blow_away":
			Sfx.play("wind")
			await vfx.tornado(tgt - Vector3(0, 1.0, 0), ELEM_COLORS["wind"], 1.0, 3.2)
		"storm":
			Sfx.play("wind")
			for s in view.alive_seats():
				if s != seat:
					vfx.tornado(view.hero_ground(s), ELEM_COLORS["wind"], 1.2, 4.0)
			await vfx.wait(0.9)
		"rockfall":
			Sfx.play("earth")
			var zone_seat2: int = view.seat_of_unit(int(ev["targets"][0])) if not (ev.get("targets", []) as Array).is_empty() else seat
			var us: Array = view.units_of_seat(zone_seat2, false)
			if us.is_empty():
				await vfx.rock_fall(view.zone_center(zone_seat2), 5, 1.5)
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
				vfx.burst(view.unit_ground_node(u), Color(0.8, 0.65, 0.4), 18, 2.0, 0.3, 0.7, Vector3(0, -3, 0))
				vfx.bubble(view.unit_center_node(u), Color(0.85, 0.7, 0.4), 1.0, 0.8)
			Sfx.play("shield")
			await vfx.wait(0.5)
		"flame_totem":
			Sfx.play("fire")
			vfx.magic_circle(Vector3.ZERO, ELEM_COLORS["fire"], 9.5, 1.2)
			for u in view.all_unit_nodes():
				if u.card_id != "fire_spirit":
					vfx.burst(u.center_position(), ELEM_COLORS["fire"], 22, 3.0, 0.28, 0.6, Vector3(0, 2, 0))
			vfx.shake(0.15)
			await vfx.wait(0.6)
		"stream_totem", "hurricane_totem":
			Sfx.play("water" if kind == "stream_totem" else "wind", -4.0)
			vfx.spiral(view.hero_ground(seat), ELEM_COLORS["water" if kind == "stream_totem" else "wind"], 2.4, 0.8)
			await vfx.wait(0.4)
		"moss_totem":
			Sfx.play("nature")
			vfx.spiral(tgt - Vector3(0, 0.8, 0), ELEM_COLORS["wood"], 2.0, 0.9)
			vfx.bubble(tgt, Color(0.5, 1.0, 0.4), 1.1, 0.8)
			await vfx.wait(0.5)
		"rockslide_totem":
			Sfx.play("earth")
			await vfx.rock_fall(tgt - Vector3(0, 0.6, 0), 3, 0.4)
			vfx.bubble(view.unit_center(view.hero_uid(seat)), Color(0.85, 0.7, 0.4), 1.2, 0.7)
		# ---------------- 邪靈術士
		"shadow_strike":
			Sfx.play("dark")
			vfx.magic_circle(src, DARK, 1.4, 0.9)
			await vfx.projectile(src + Vector3(0, 1.3, 0), tgt, DARK, 0.35, 0.5, 2.0, true, Color(0.1, 0.0, 0.15))
			vfx.explosion(tgt, DARK, 1.2)
		"soul_drain":
			Sfx.play("sacrifice")
			vfx.cloud(tgt - Vector3(0, 0.5, 0), DARK, 0.8, 1.0)
			await vfx.soul_stream(tgt, src + Vector3(0, 1.0, 0), Color(0.75, 0.6, 1.0), 7, 0.6)
		"soul_chain":
			Sfx.play("dark")
			vfx.beam(src + Vector3(0, 1.2, 0), tgt, DARK, 0.06, 0.8)
			await vfx.wait(0.4)
		"wither", "ritual_scepter":
			Sfx.play("dark")
			await vfx.projectile(src + Vector3(0, 1.0, 0), tgt, Color(0.4, 0.9, 0.3) if kind == "wither" else DARK, 0.28, 0.45, 1.2)
			vfx.explosion(tgt, Color(0.5, 0.25, 0.7), 0.8)
		"fel_overload":
			Sfx.play("dark")
			vfx.pillar(view.hero_ground(seat), Color(0.7, 0.1, 0.4), 0.8, 0.9, 6.0)
			await vfx.wait(0.5)
		"raise_dead":
			Sfx.play("dark")
			vfx.magic_circle(view.zone_center(seat), DARK, 3.0, 1.4)
			vfx.cloud(view.zone_center(seat), Color(0.4, 0.2, 0.6), 2.0, 1.4)
			await vfx.wait(0.8)
		"doom_necklace":
			Sfx.play("dark", -4.0)
			vfx.beam(src + Vector3(0, 1.0, 0), tgt, DARK, 0.05, 0.6)
			await vfx.wait(0.3)
		# ---------------- 聖光法師
		"judgment":
			Sfx.play("holy")
			vfx.pillar(tgt - Vector3(0, 1.0, 0), HOLY, 1.0, 1.1, 14.0)
			await vfx.wait(0.45)
			vfx.explosion(tgt, HOLY, 1.3)
		"heal", "hope", "manna", "absorb_holy", "light_wisp":
			Sfx.play("heal")
			vfx.pillar(tgt - Vector3(0, 1.0, 0), Color(1.0, 0.95, 0.65), 0.55, 0.9, 7.0)
			vfx.burst(tgt, Color(1.0, 0.95, 0.6), 24, 1.5, 0.18, 1.2, Vector3(0, 1.5, 0))
			await vfx.wait(0.45)
		"cleanse":
			Sfx.play("holy", -6.0)
			vfx.bubble(tgt, Color(1.0, 0.95, 0.7), 1.3, 0.8)
			await vfx.wait(0.4)
		"sanctuary":
			Sfx.play("shield")
			vfx.bubble(tgt, HOLY, 1.4, 1.1)
			vfx.pillar(tgt - Vector3(0, 1.0, 0), HOLY, 0.5, 0.8, 6.0)
			await vfx.wait(0.5)
		"divine_protection":
			Sfx.play("shield")
			var hp: Vector3 = view.unit_center(view.hero_uid(seat))
			vfx.bubble(hp, HOLY, 1.6, 1.0)
			vfx.magic_circle(view.hero_ground(seat), HOLY, 1.6, 1.0)
			await vfx.wait(0.5)
		"redemption":
			Sfx.play("holy")
			vfx.pillar(view.zone_center(seat), HOLY, 1.0, 1.1, 14.0)
			await vfx.wait(0.6)
		"guidance":
			Sfx.play("holy", -4.0)
			vfx.spiral(view.hero_ground(seat), HOLY, 2.5, 0.9)
			await vfx.wait(0.4)
		"holy_sword":
			Sfx.play("attack")
			vfx.beam(src + Vector3(0, 1.4, 0), tgt, HOLY, 0.1, 0.4)
			await vfx.wait(0.18)
			vfx.burst(tgt, HOLY, 24, 3.0, 0.2, 0.5)
		"blessed_disciple", "silent_disciple":
			Sfx.play("holy", -8.0)
			vfx.beam(src + Vector3(0, 0.8, 0), tgt, Color(1, 0.95, 0.7) if kind == "blessed_disciple" else Color(0.6, 0.6, 0.7), 0.05, 0.6)
			await vfx.wait(0.3)
		"gate_of_light":
			Sfx.play("shield")
			vfx.beam(src + Vector3(0, 1.0, 0), tgt, HOLY, 0.08, 0.6)
			vfx.bubble(tgt, HOLY, 1.3, 0.8)
			await vfx.wait(0.35)
		# ---------------- 奧術學者
		"arcane_energy", "arcane_charge":
			Sfx.play("arcane")
			await vfx.projectile(src + Vector3(0, 1.2, 0), tgt, ARCANE, 0.22, 0.4, 0.9)
			vfx.burst(tgt, ARCANE, 30, 3.5, 0.2, 0.5)
			vfx.flash_light(tgt, ARCANE, 4.0, 3.0, 0.3)
		"arcane_missiles", "arcane_stag":
			Sfx.play("arcane")
			var tl2 := targets if not targets.is_empty() else [tgt]
			await vfx.volley(src + Vector3(0, 1.2, 0), tl2, ARCANE, 0.1, 0.14, 0.4)
			for p in tl2:
				vfx.burst(p, ARCANE, 14, 2.5, 0.16, 0.4)
		"arcane_cleave":
			Sfx.play("arcane")
			vfx.beam(src + Vector3(0, 1.4, 0), tgt, ARCANE, 0.22, 0.5)
			await vfx.wait(0.15)
			vfx.explosion(tgt, ARCANE, 1.4)
		"arcane_gun":
			Sfx.play("arcane")
			vfx.beam(src + Vector3(0, 0.6, 0), tgt, Color(0.6, 0.75, 1.0), 0.12, 0.35)
			await vfx.wait(0.1)
			vfx.explosion(tgt, ARCANE, 1.0)
		"disrupt":
			Sfx.play("counter")
			vfx.magic_circle(tgt, Color(0.9, 0.3, 1.0), 1.8, 0.9)
			await vfx.wait(0.4)
		"barrier":
			Sfx.play("shield")
			for u in view.units_of_seat(seat):
				vfx.bubble(view.unit_center_node(u), ARCANE, 1.1, 1.0)
			await vfx.wait(0.5)
		"wisdom", "foresight", "arcane_battery", "old_tome":
			Sfx.play("arcane", -6.0)
			vfx.spiral(view.hero_ground(seat), ARCANE, 2.4, 0.8)
			await vfx.wait(0.35)
		# ---------------- 污毒派系
		"sudden_death":
			Sfx.play("plague")
			await vfx.projectile(src + Vector3(0, 1.2, 0), tgt, PLAGUE, 0.3, 0.5, 1.3, true, Color(0.1, 0.2, 0.0))
			vfx.explosion(tgt, PLAGUE, 1.1)
			vfx.cloud(tgt - Vector3(0, 0.6, 0), PLAGUE, 1.0, 1.2)
		"weather_vane":
			Sfx.play("wind")
			vfx.tornado(Vector3.ZERO, PLAGUE, 1.2, 3.0)
			await vfx.wait(0.6)
		"pestilence", "pandemic", "mutation", "bio_spread", "bestow":
			Sfx.play("plague")
			var tl3: Array = targets if not targets.is_empty() else []
			if kind == "pandemic":
				for s in view.alive_seats():
					vfx.cloud(view.zone_center(s), PLAGUE, 2.0, 1.4)
			elif kind == "pestilence":
				vfx.cloud(view.zone_center(seat), PLAGUE, 1.8, 1.3)
			else:
				for p in tl3:
					vfx.projectile(src + Vector3(0, 1.0, 0), p, PLAGUE, 0.3, 0.5, 1.5)
				await vfx.wait(0.5)
				for p in tl3:
					vfx.cloud(p - Vector3(0, 0.6, 0), PLAGUE, 1.4, 1.2)
			await vfx.wait(0.4)
		"plague_reversal":
			Sfx.play("heal", -4.0)
			vfx.spiral(tgt - Vector3(0, 0.8, 0), Color(0.6, 1.0, 0.5), 2.0, 0.9)
			await vfx.wait(0.4)
		"sick_leave", "spread_fear", "quack_luggage", "terminal_care", "gas_device":
			Sfx.play("plague", -4.0)
			vfx.cloud(view.hero_ground(seat), PLAGUE, 1.2, 1.0)
			await vfx.wait(0.4)
		# ---------------- 其他（召喚物效果）
		"wood_spirit":
			Sfx.play("nature", -6.0)
			for p in targets:
				vfx.burst(p, Color(0.5, 1.0, 0.4), 16, 1.2, 0.16, 1.0, Vector3(0, 1.2, 0))
			await vfx.wait(0.3)
		"guardian":
			Sfx.play("shield", -4.0)
			vfx.bubble(tgt, Color(1.0, 0.85, 0.5), 1.4, 0.9)
			await vfx.wait(0.3)
		_:
			var col: Color = ELEM_COLORS.get(element, view.faction_color(faction))
			Sfx.play(_faction_sound(faction, element), -4.0)
			if targets.is_empty():
				vfx.spiral(view.hero_ground(seat), col, 2.2, 0.8)
				await vfx.wait(0.35)
			else:
				for p in targets:
					vfx.projectile(src + Vector3(0, 1.0, 0), p, col, 0.24, 0.45, 1.0)
				await vfx.wait(0.45)
				for p in targets:
					vfx.burst(p, col, 24, 3.0, 0.2, 0.5)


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
	return "card_play"
