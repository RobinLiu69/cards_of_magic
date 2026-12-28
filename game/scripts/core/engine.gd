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
const ScenarioScript := preload("res://scripts/core/scenario.gd")

const MAX_HP := 30
const MAX_BOARD := 5
const HAND_LIMIT := 10
const OPENING_HAND := 4
const DRAW_PER_TURN := 2
const FIRST_DRAW := 1             # 先攻的第一個回合只抽一張，抵掉先手的便宜
const TURN_CAP := 240
const LATE_ROUND := 15            # 過了第十五輪，每個人回合開始都要流血，而且一輪比一輪多，僵局才會結束（設成 0 就關掉）
const MAX_ACTIONS_PER_TURN := 150
const KING_WAKE := 6               # 全場獻祭滿六張，冥王才會動
const SAFE_HP := 15              # 半血保險：對手的回合開始時還有這麼多血，這個回合就不會死，最多被打到剩 1 點
const SHIELD_CAP := 10             # 護盾再怎麼疊都不超過十點（也不超過自己的血量上限）
const MULE_SHIELD := 2
const SWORD_MAX := 5               # 聖劍最多強化到五點傷害、五點護盾
const GAS_MAX := 3                 # 毒氣裝置一次最多結算三層
const REFUSE_PAIN := 5             # 拒絕替夢魘承受代價的人損失的血量
const PLAGUE_CAP := 999            # 避免僵局時層數無限翻倍

const TAUNT := ["clay_spirit_king", "wraith", "light_aegis", "arcane_dog", "arcane_jackal", "arcane_bear", "filth_pig",
	"pirate_pet", "scorned_one", "soul_shieldman"]
const CHARGE := ["underworld_king", "arcane_pig", "arcane_bison", "plague_rat", "soul_archer", "dread_knight", "star_ruin"]
const SPIRIT_ELEMENT := {
	"fire_spirit": "fire", "water_spirit": "water", "wood_spirit": "wood",
	"wind_spirit": "wind", "earth_spirit": "earth",
}
const ENERGY_COST := {"arcane_jackal": 1, "arcane_pig": 1, "arcane_bear": 2, "arcane_bison": 2, "arcane_stag": 2}
const DEVICE_USES := {
	"flame_totem": 3, "stream_totem": 3, "moss_totem": 3, "hurricane_totem": 3, "rockslide_totem": 3,
	"doom_necklace": 3, "arcane_battery": 3, "old_tome": 3, "arcane_gun": 3,
	"quack_luggage": 3, "terminal_care": 3, "gas_device": 2,
	"demon_gift": 3, "refractor": 3, "rally_horn": 3,
}
const DISCIPLES := ["blessed_disciple", "silent_disciple"]
const FIXTURES := {"holy": ["holy_sword", "blessed_disciple", "silent_disciple"]}      # 常駐裝置：開局就在場上，不佔牌組
const TWIN_FROM := {"deck": "牌庫", "hand": "手牌", "stolen": "盜竊區", "sacrificed": "獻祭區", "discard": "棄牌區"}
const DREAM_HAND := 5              # 夢境行者：每回合補到五張
const DREAM_SHIELD := 3            # 回合結束時，每用一張牌得到的護盾
const DREAM_COST := {"nm_pursuit": 4, "nm_scorned": 5, "nm_shackle": 4, "nm_wall": 7, "nm_witness": 8, "nm_abyss": 7, "nm_fortune": 4}
const GUIDE_MAX := 15              # 行業指南層數上限
const SOUL_MAX_HP := 100           # 隕落戰士：和大家一樣從 30 點開始，最多可以補到 100 點
const SOUL_SHARE := 4             # 每回合最多把現有血量的四分之一換成靈能
const SOUL_COST := {"onslaught": 6, "armor_plating": 6, "soul_harvest": 6, "shadow_raid": 5, "united_will": 4,
	"soul_footman": 2, "soul_archer": 2, "soul_shieldman": 2, "soul_warhorse": 2,
	"centurion": 6, "dread_knight": 6, "watch_ballista": 6, "devourer": 6, "star_ruin": 8, "soul_songstress": 8}
const OFFERING := {2: [1, 1], 3: [2, 1]}         # 高級、終極亡魂：可以改用犧牲召喚，要犧牲哪些級數
const SOUL_REFUND := ["soul_footman", "soul_archer", "soul_shieldman", "soul_warhorse"]
const HORN_COST := 2
const CRYSTAL_GAIN := 2
const CHARM_WHOLE_SIDE := false    # 魅惑保護的範圍：false 只有歌姬自己；true 歌姬那一方全部
const REACTIONS := ["disrupt", "plagiarism"]
const HEAL_SPELLS := ["heal", "hope", "manna", "absorb"]
const RESCUE_AMOUNT := {"heal": 5, "hope": 2, "manna": 3, "absorb": 3}


class Card extends RefCounted:
	var uid := 0
	var id := ""
	var owner := -1
	var origin := -1               # 牌真正的主人；owner 是現在的使用者（被偷走時兩者不同）
	var is_hero := false
	var token := false             # 衍生物：離場就消失
	var kept := false              # 惡魔的禮物：離場時回到盜竊區，不歸還
	var layers := 0                # 行業指南
	var mods: Array = []           # 千變裝置
	var turn_uses := 0
	var charm_uid := -1            # 亡魂歌姬：被她魅惑的對象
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
	var team := 0                  # 四人對戰可以分兩隊；其他時候每個人自成一隊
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
	var stolen: Array = []         # 盜竊區
	var acted := false             # 本回合是否做過任何事（秘密行動）
	var cards_played := 0
	var power_used := false
	var robbery := 0
	var gift := 0
	var mirror := false
	var covert := false
	var dream_last := ""           # 上一張（跨回合也算）是 nightmare 還是 sweet
	var double_night := false
	var double_sweet := false
	var temp_shield := 0           # 夢境行者回合結束的護盾，下回合解除
	var cake_shield := 0           # 滿桌蛋糕
	var end_heals: Array = []      # 情人之吻
	var witness_hp := 0            # 見證死亡
	var soul := 0                  # 靈能
	var plates: Array = []         # 裝甲鍍層：施放者的座位（受到的傷害減半，到施放者的回合為止）
	var down := false              # 見證死亡：死了，等自己的回合回來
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
	var reshuffled_turn := -1      # 上次把棄牌區洗回牌庫是第幾回合：每回合最多一次，抽牌法術才不會無限循環
	## 本局戰績（結算畫面用）：damage 只算打在敵方身上的；best 是傷害最高的一回合
	var stats := {"damage": 0, "best": 0, "best_round": 0, "kills": 0, "summoned": 0, "spells": 0, "healed": 0,
		"stolen": 0, "plague": 0, "bluffs": 0, "caught": 0}
	var safe := false              # 半血保險：這個回合（別人的）不會死
	var saved := 0                 # 這個回合保險派上用場了嗎：0 沒有、1 剛剛救了一命還沒宣布、2 宣布過了
	var bluff_turn := -1           # 薩丁上次靠吹牛抽牌是第幾回合
	var hit_turn := -1             # 正在累計哪一個回合的傷害
	var hit_sum := 0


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
var winner := -1                # 獲勝隊伍裡還活著的座位；-1 是平手
var winners: Array = []         # 獲勝隊伍的所有座位（含已倒下的隊友）
var turn_jump := -1
var elimination_order: Array = []
var pending: Array = []
var controllers := {}
var req_counter := 0
var conceded: Array = []
var asking := {}                   # 正在等誰回答：{"seat", "kind"}；沒有就是空的
var _recalled := false             # 有人投降，場面變了：收回這次「行動」詢問，重新問一次
var _muted := false                # 有人投降而分出勝負：協程還要收尾，但不再送出事件
var scenario = null             # 劇情對戰的規則（scenario.gd）；一般對戰是 null
var duo := false                # 四人對戰分成兩隊（2 對 2）；false 是各自為戰


# ---------------------------------------------------------------- 建立

## config = {"seed": int, "players": [{"name", "hero", "deck": [card ids]}], "teams": 四人時要不要分隊（預設要）,
## "scenario": 劇情對戰資料（可省略）}
func setup(card_db, config: Dictionary) -> void:
	db = card_db
	rng.seed = int(config.get("seed", randi()))
	fx = EffectsScript.new(self)
	var plist: Array = config["players"]
	duo = bool(config.get("teams", true)) and plist.size() == 4
	for i in plist.size():
		var pc: Dictionary = plist[i]
		var p := Player.new()
		p.seat = i
		p.team = team_of(i, duo)
		p.name = str(pc.get("name", "玩家%d" % (i + 1)))
		p.hero_id = str(pc["hero"])
		p.faction = str(db.card(p.hero_id).get("faction", ""))
		var h := new_card(p.hero_id, i)
		h.is_hero = true
		h.zone = "hero"
		h.max_hp = SOUL_MAX_HP if p.hero_id == "fallen_warrior" else MAX_HP
		h.hp = MAX_HP
		p.hero = h
		for cid in pc["deck"]:
			var c := new_card(str(cid), i)
			c.zone = "deck"
			p.deck.append(c)
		players.append(p)
	if config.has("scenario"):
		scenario = ScenarioScript.new(self, config["scenario"])


## 2 對 2 時座位 0、2 一隊，1、3 一隊，兩隊輪流行動；其他時候各自為戰
static func team_of(seat: int, in_duo: bool) -> int:
	return seat % 2 if in_duo else seat


func set_controller(seat: int, ctl) -> void:
	controllers[seat] = ctl


func new_card(cid: String, owner: int) -> Card:
	var c := Card.new()
	c.uid = next_uid
	next_uid += 1
	c.id = cid
	c.owner = owner
	c.origin = owner
	reset_card(c)
	units[c.uid] = c
	return c


## 不登記的假牌，只拿來問「這張牌現在能不能打」
func probe_card(cid: String, owner: int) -> Card:
	var c := Card.new()
	c.id = cid
	c.owner = owner
	c.origin = owner
	c.zone = "limbo"
	reset_card(c)
	return c


func cdef(id: String) -> Dictionary:
	return db.card(id)


func cname(id: String) -> String:
	return db.card_name(id)


func ctype(c) -> String:
	return str(cdef(c.id).get("type", ""))


# ---------------------------------------------------------------- 事件

func emit_ev(ev: Dictionary) -> void:
	if not _muted:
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
	if ctl != null and not (seat in conceded) and not game_over:
		asking = {"seat": seat, "kind": str(req.get("kind", ""))}
		ans = await ctl.decide(self, req)
		asking = {}
	return sanitize(req, ans)


## 投降：馬上生效，不管現在輪到誰。
## 分出勝負就立刻結束；還有別人在打的話，等人選行動時當場淘汰，牌打到一半則等那張牌結算完。
func concede(seat: int) -> void:
	if seat < 0 or seat >= players.size() or seat in conceded or not players[seat].alive or game_over:
		return
	conceded.append(seat)
	note("%s 投降了" % players[seat].name)
	var rest := alive_players().filter(func(q): return not (q.seat in conceded))
	var over: bool = rest.is_empty() or rest.all(func(q): return q.team == rest[0].team)
	if over:
		for s in conceded:
			if not game_over:
				eliminate(players[s], "concede")
		sync()
		_muted = true
	if asking.is_empty():
		return
	var ctl = controllers[asking["seat"]]
	if not ctl.has_method("release"):
		return
	if over or int(asking["seat"]) == seat:
		ctl.release()
	elif str(asking["kind"]) == "action":
		_recalled = true
		ctl.release()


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
		"claim":
			if typeof(ans) == TYPE_STRING and ans in req.get("ids", []):
				return ans
			return "" if cancellable else str(req["ids"][0])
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
	cands = cands.filter(func(c): return not charm_blocks(seat, null, c))
	if scenario != null:
		cands = scenario.targets(seat, cands)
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
	cands = cands.filter(func(c): return not charm_blocks(seat, null, c))
	if scenario != null:
		cands = scenario.targets(seat, cands)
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


func teams_on() -> bool:
	return duo


func allied(a: int, b: int) -> bool:
	return players[a].team == players[b].team


## 敵方還活著的座位（「敵方」「對手」）
func foe_seats(seat: int) -> Array:
	return alive_seats().filter(func(s): return not allied(s, seat))


## 自己和隊友（「友方」），自己排最前面
func side_of(p: Player) -> Array:
	return [p] + players.filter(func(q): return q != p and q.alive and q.team == p.team)


func next_alive(seat: int, dir := 1):
	var n := players.size()
	for i in range(1, n + 1):
		var s := posmod(seat + dir * i, n)
		if players[s].alive:
			return s
	return seat


func plague_target(p: Player):
	var n := players.size()                     # 右邊第一位敵人（隊友不會被傳到）
	for i in range(1, n):
		var q: Player = players[posmod(p.seat + direction * i, n)]
		if q.alive and q.team != p.team:
			return q
	return null


func hero_of(seat: int) -> Card:
	return players[seat].hero


func hero_is(p: Player, id: String) -> bool:
	return p.hero_id == id and not has_temp(p.hero, "chained")


## 沒有被「無法掙扎」鎖住
func active(u: Card) -> bool:
	return not has_temp(u, "chained")


## 夢境行者的手牌不受任何效果影響
func hand_locked(p: Player) -> bool:
	return p.faction == "dream"


func units_of(p: Player) -> Array:
	if not p.alive:
		return []
	if p.down:
		return p.board.duplicate()
	return [p.hero] + p.board


func all_units() -> Array:
	var out := []
	for p in players:
		out.append_array(units_of(p))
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
		return players[u.owner].alive and not players[u.owner].down
	return u.zone == "board"


func has_device(p: Player, id: String) -> bool:
	for d in p.devices:
		if d.id == id:
			return true
	return false


func count_board(p: Player, id: String) -> int:
	var n := 0
	for u in p.board:
		if u.id == id and active(u):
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
		if p.alive and hero_is(p, "ubuntu"):
			return true
	return false


func has_temp(u: Card, k: String) -> bool:
	for t in u.temps:
		if t["k"] == k:
			return true
	return false


## until：在哪個座位的回合到期；at："begin" 回合開始／"end" 回合結束；n：要經過幾次
func add_temp(u: Card, k: String, until: int, at := "begin", n := 1) -> void:
	u.temps.append({"k": k, "until": until, "at": at, "n": n})


func tick_temps(seat: int, at: String) -> void:
	for q in players:
		for u in [q.hero] + q.board:
			var keep := []
			for tm in u.temps:
				if int(tm["until"]) == seat and str(tm["at"]) == at:
					tm["n"] = int(tm["n"]) - 1
					if int(tm["n"]) <= 0:
						continue
				keep.append(tm)
			u.temps = keep


func has_taunt(u: Card) -> bool:
	if has_temp(u, "no_taunt") or has_temp(u, "chained"):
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
			for q in side_of(players[u.owner]):
				a += count_spirits(q)
		"imp":
			a += mini(sac_total(), 8)
		"stray_cat":
			a += mini(plague_total(), 10)
	for t in u.temps:
		if t["k"] == "onslaught":
			a += 2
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


# ---------------------------------------------------------------- 靈能、亡魂與魅惑

func gain_soul(p: Player, n: int, why := "") -> void:
	if n == 0 or not p.alive:
		return
	p.soul = maxi(p.soul + n, 0)
	emit_ev({"t": "soul", "seat": p.seat, "delta": n, "total": p.soul, "why": why})


## 這回合還能把多少血量換成靈能
func soul_from_hp(p: Player) -> int:
	if not hero_is(p, "fallen_warrior") or p.power_used:
		return 0
	return maxi(int(p.hero.hp / float(SOUL_SHARE)), 0)


## 現在能把多少靈能換回血量
func soul_to_hp(p: Player) -> int:
	if not hero_is(p, "fallen_warrior") or not can_heal_unit(p.hero):
		return 0
	return clampi(p.hero.max_hp - p.hero.hp, 0, p.soul)


## 亡魂的級數：1 一般、2 高級、3 終極；不是亡魂則為 0
func soul_rank(c) -> int:
	return int(cdef(c.id).get("rank", 0))


func souls_on_board(p: Player, rank: int) -> Array:
	return p.board.filter(func(u): return soul_rank(u) == rank)


## 場上湊不湊得出召喚用的犧牲
func can_offer(p: Player, rank: int) -> bool:
	if not OFFERING.has(rank):
		return false
	for r in [1, 2]:
		if souls_on_board(p, r).size() < (OFFERING[rank] as Array).count(r):
			return false
	return true


func can_pay_soul(p: Player, c: Card) -> bool:
	return p.soul >= int(SOUL_COST.get(c.id, 0)) and p.board.size() < MAX_BOARD


## 決定怎麼付亡魂的召喚代價。回傳 {"soul": 點數, "offer": [單位]}；取消時回傳 null
func choose_soul_payment(p: Player, c: Card, cancellable: bool):
	var need := int(SOUL_COST.get(c.id, 0))
	var rank := soul_rank(c)
	var by_soul := can_pay_soul(p, c)
	if not can_offer(p, rank):
		return {"soul": need, "offer": []}
	if by_soul:
		var i := await choose_option(p.seat, ["消耗 %d 點靈能" % need, "犧牲兩個一般亡魂" if rank == 2 else "犧牲一個高級亡魂和一個一般亡魂"],
			"召喚「%s」：選擇代價" % cname(c.id), cancellable, "soul_pay", {"card": c.id})
		if i < 0:
			return null
		if i == 0:
			return {"soul": need, "offer": []}
	var picks := []
	for r in OFFERING[rank]:
		var pool := souls_on_board(p, r).filter(func(u): return not (u in picks))
		var u = await choose_unit(p.seat, pool, "召喚「%s」：選擇要犧牲的%s亡魂（%d/2）" % [cname(c.id), "一般" if r == 1 else "高級", picks.size() + 1], cancellable, "soul_offer")
		if u == null:
			return null
		picks.append(u)
	return {"soul": 0, "offer": picks}


## 犧牲：從場上移到棄牌區。不算死亡，也不算獻祭
func offer(u: Card) -> void:
	emit_ev({"t": "remove", "uid": u.uid, "id": u.id, "seat": u.owner, "why": "offer"})
	note("犧牲「%s」" % cname(u.id))
	to_discard(u)


## 被魅惑的一方不能對魅惑者出手：unit 是攻擊的單位（法術、裝置則為 null），seat 是行動的玩家
func charm_blocks(seat: int, unit, target: Card) -> bool:
	if target.owner == seat:
		return false
	var side: Array = players[target.owner].board if CHARM_WHOLE_SIDE else [target]
	for s in side:
		if s.charm_uid >= 0 and s.zone == "board" and active(s) \
				and (s.charm_uid == players[seat].hero.uid or (unit != null and s.charm_uid == unit.uid)):
			return true
	return false


## 被場上某位歌姬魅惑
func charmed(u: Card) -> bool:
	return all_summons().any(func(s): return s.charm_uid == u.uid and active(s))


## 百夫長可以指揮的友方單位
func order_targets(p: Player, boss: Card) -> Array:
	var out := []
	for q in side_of(p):
		out.append_array(q.board.filter(func(u): return u != boss and active(u) and eff_atk(u) > 0 and not attack_targets(u).is_empty()))
	return out


func energy_in_hand(p: Player) -> int:
	var n := 0
	for c in p.hand + p.stolen:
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
		pass_turn()
		if turn_number >= TURN_CAP:
			finish_by_cap()
	sync()


## 輪到下一位
func pass_turn() -> void:
	if game_over:
		return
	tick_temps(current, "end")
	if turn_jump >= 0 and players[turn_jump].alive:
		current = turn_jump
	else:
		current = next_alive(current, 1)
	turn_jump = -1


func pregame() -> void:
	for p in players:
		shuffle_cards(p.deck)
	var plist := []
	for p in players:
		plist.append({"seat": p.seat, "team": p.team, "name": p.name, "hero": p.hero_id, "faction": p.faction})
	emit_ev({"t": "start", "players": plist})
	if scenario != null:
		scenario.begin()
		sync()
		return
	for p in players:                        # 常駐的先就位，才不會被抽到手上
		for id in FIXTURES.get(p.faction, []):
			var d := new_card(id, p.seat)
			d.zone = "device"
			p.devices.append(d)
		var qs: Array = p.deck.filter(func(c): return ctype(c) == "quest")
		if not qs.is_empty():                # 任務只能選一個（牌組規則已經擋掉兩個的情況）
			await place_quest(p, qs[0])
	for p in players:
		if hand_locked(p):
			refill_hand(p)
		else:
			draw(p, OPENING_HAND)
	current = rng.randi_range(0, players.size() - 1)
	first_seat = current
	note("由 %s 先攻" % players[current].name)
	sync()


func take_turn(seat: int) -> void:
	var p: Player = players[seat]
	if seat in conceded and p.alive:
		eliminate(p, "concede")
	if not p.alive or game_over:
		return
	turn_number += 1
	if seat == first_seat or round_number == 0:
		round_number += 1
	p.turns_taken += 1
	insure(p)
	if p.down:
		p.down = false
		p.hero.hp = clampi(p.witness_hp, 1, p.hero.max_hp)
		emit_ev({"t": "dream_return", "seat": seat, "hp": p.hero.hp})
		note("見證死亡：%s 從夢裡醒來，血量回到 %d" % [p.name, p.hero.hp])
	begin_turn_reset(p)
	emit_ev({"t": "turn", "seat": seat, "turn": turn_number, "round": round_number})
	note("—— %s 的回合（第 %d 輪）——" % [p.name, round_number])
	sync()
	await start_phase(p)
	if scenario != null:
		scenario.on_turn(p)
	await check_deaths()
	_free_dream(p)
	sync()
	await resume_turn(seat)


## 半血保險：輪到 p 的時候，血還夠多的其他人這個回合不會死（自己的回合沒有保險，護盾不算血）
func insure(p: Player) -> void:
	for q in players:
		q.safe = q != p and q.alive and q.hero.hp >= SAFE_HP
		q.saved = 0


## 自由行動到回合結束（平衡測試也從這裡接手打到一半的回合）
func resume_turn(seat: int) -> void:
	var p: Player = players[seat]
	var n := 0
	while n < MAX_ACTIONS_PER_TURN:
		n += 1
		if game_over or not p.alive or p.down or turn_jump >= 0:
			return
		if p.end_turn_flag:
			break
		var legal := legal_actions(p)
		var act = await ask(seat, {"kind": "action", "legal": legal, "prompt": "你的回合"})
		if _recalled or seat in conceded:                  # 等待的時候有人投降：先讓他退場
			_recalled = false
			await check_deaths()
			sync()
			continue
		if str(act.get("type", "")) == "end_turn":
			break
		await perform(p, act)
		await check_deaths()
		if scenario != null:
			scenario.check()
		sync()
	if game_over or not p.alive or p.down or turn_jump >= 0:
		return
	await end_phase(p)
	await check_deaths()
	emit_ev({"t": "turn_end", "seat": seat})
	sync()


func begin_turn_reset(p: Player) -> void:
	tick_temps(p.seat, "begin")
	if p.temp_shield > 0:
		var cut := mini(p.temp_shield, p.hero.shield)
		p.hero.shield -= cut
		emit_ev({"t": "shield", "dst": p.hero.uid, "amount": -cut, "total": p.hero.shield})
	p.temp_shield = 0
	p.acted = false
	p.cards_played = 0
	p.power_used = false
	p.mirror = false
	p.covert = false
	for q in players:
		q.plates.erase(p.seat)
	p.witness_hp = 0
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


## 拖太久的決鬥：第十六輪損失 1 點血量，之後每輪再多 1 點
func late_pain() -> int:
	if LATE_ROUND <= 0 or scenario != null:
		return 0
	return maxi(round_number - LATE_ROUND, 0)


func start_phase(p: Player) -> void:
	if late_pain() > 0:
		note("鐘聲響起：決鬥已經超過 %d 輪，%s 損失 %d 點血量" % [LATE_ROUND, p.name, late_pain()])
		lose_hp(p.hero, late_pain(), "late")
	var drawn := refill_hand(p) if hand_locked(p) else draw(p, FIRST_DRAW if turn_number == 1 else DRAW_PER_TURN)
	if hero_is(p, "rhine_maxwell"):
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
	for d in p.devices:
		if d.id == "lost_crystal":
			emit_ev({"t": "device", "seat": p.seat, "uid": d.uid, "id": d.id})
			note("遺落水晶：獲得 %d 點靈能" % CRYSTAL_GAIN)
			gain_soul(p, CRYSTAL_GAIN, "crystal")
	if hero_is(p, "rhine_maxwell"):             # 每回合第一次棄置能量時少棄一張（用電池的規則）
		p.battery = maxi(p.battery, 1)
	if hero_is(p, "dora") and p.dora_turns < 3:
		p.dora_turns += 1
		emit_ev({"t": "hero_power", "seat": p.seat, "hero": p.hero_id})
		note("朵拉：分配兩層瘟疫（%d/3）" % p.dora_turns)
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
		if u.id == "arcane_stag" and u.zone == "board" and active(u) and p.energy_discarded > 0:
			var picks = await distribute(p.seat, all_units(), p.energy_discarded,
				"奧術雄鹿：分配 %d 點傷害" % p.energy_discarded, "damage")
			emit_ev({"t": "fx", "kind": "arcane_stag", "seat": p.seat, "src": u.uid, "targets": picks.map(func(t): return t.uid)})
			for t in picks:
				damage(u, t, 1, "effect")
			await check_deaths()
	for u in p.board:
		if u.id == "guardian_beast" and u.hp >= u.max_hp and active(u):
			add_temp(u, "taunt", p.seat)
			add_temp(u, "undying", p.seat)
			emit_ev({"t": "fx", "kind": "guardian", "seat": p.seat, "targets": [u.uid]})
			note("祐獸滿血：獲得嘲諷且血量不會低於 1，直到下個回合")
	if p.hand.size() > HAND_LIMIT and p.alive:
		var n := p.hand.size() - HAND_LIMIT
		var cs = await choose_cards(p.seat, p.hand, n, n, "手牌上限 %d 張：選擇 %d 張棄置" % [HAND_LIMIT, n], false, "discard")
		for c in cs:
			discard_from_hand(p, c)
	if on_field(p.hero):
		_dream_end(p)


## 回合結束：滿桌蛋糕結算、情人之吻、依用牌數得到護盾
func _dream_end(p: Player) -> void:
	if p.cake_shield > 0:
		var left := mini(p.cake_shield, p.hero.shield)
		p.cake_shield = 0
		if left > 0:
			p.hero.shield -= left
			emit_ev({"t": "shield", "dst": p.hero.uid, "amount": -left, "total": p.hero.shield})
			note("滿桌蛋糕：剩下的 %d 點護盾化為 %d 點血量" % [left, int(left / 2.0)])
			heal(p.seat, p.hero, int(left / 2.0))
	for s in p.end_heals:
		emit_ev({"t": "fx", "kind": "kiss_end", "seat": p.seat, "targets": [p.hero.uid, players[s].hero.uid]})
		note("情人之吻：%s 與 %s 恢復 5 點血量" % [p.name, players[s].name])
		heal(p.seat, p.hero, 5)
		heal(p.seat, players[s].hero, 5)
	p.end_heals = []
	if p.faction == "dream" and p.cards_played > 0:
		var before: int = p.hero.shield
		add_shield(p.hero, p.cards_played * DREAM_SHIELD)
		p.temp_shield = p.hero.shield - before
		note("夢境行者：用了 %d 張牌，獲得 %d 點護盾（下回合解除）" % [p.cards_played, p.temp_shield])


func finish_by_cap() -> void:
	if game_over:
		return
	var best = null
	var best_hp := -1
	for p in alive_players():
		var hp := 0
		for q in side_of(p):
			hp += q.hero.hp
		if hp > best_hp:
			best = p
			best_hp = hp
	note("已達回合上限，由%s獲勝" % ("兩人血量合計較高的隊伍" if teams_on() else "血量最高者"))
	_finish(best.team if best != null else -1, "cap")


func _finish(team: int, reason: String) -> void:
	game_over = true
	winner = -1
	winners = []
	for p in players:
		if p.team == team:
			winners.append(p.seat)
			if winner < 0 and p.alive:
				winner = p.seat
	if winner >= 0 and reason != "story":
		note("%s 獲勝！" % "、".join(winners.map(func(s): return players[s].name)))
	emit_ev({"t": "game_over", "winner": winner, "winners": winners.duplicate(), "reason": reason,
		"stats": players.map(func(p): return p.stats.duplicate())})


# ---------------------------------------------------------------- 合法動作

func legal_actions(p: Player) -> Dictionary:
	var res := {"play": [], "attack": {}, "device": [], "ability": [], "hero_power": false, "revive": []}
	for c in p.hand:
		if can_play_card(p, c) or c.id == "pigeon":
			res["play"].append(c.uid)
	for c in p.stolen:
		if can_play_card(p, c) or can_bluff(p, c):
			res["play"].append(c.uid)
	for u in p.board:
		if can_attack(u):
			var ts := attack_targets(u)
			if not ts.is_empty():
				res["attack"][u.uid] = ts.map(func(t): return t.uid)
		if u.ability_turn != turn_number and active(u) and (u.id == "gate_of_light" or (u.id == "centurion" and not order_targets(p, u).is_empty())):
			res["ability"].append(u.uid)
	for d in p.devices:
		if fx.can_use_device(p, d):
			res["device"].append(d.uid)
	res["hero_power"] = hero_power_ready(p)
	if p.board.size() < MAX_BOARD:
		for c in p.sacrificed:
			if c.id == "wraith":
				res["revive"].append(c.uid)
	if scenario != null:
		scenario.limit(p, res)
	return res


func hero_power_ready(p: Player) -> bool:
	if hero_is(p, "bell"):
		return p.spells_played >= 2 and not p.bell_used
	if hero_is(p, "laike"):
		return not p.power_used and not p.hand.is_empty()
	if hero_is(p, "fallen_warrior"):
		return soul_from_hp(p) > 0 or soul_to_hp(p) > 0
	return false


func can_play_card(p: Player, c: Card) -> bool:
	if not dream_allows(p, c):
		return false
	match ctype(c):
		"summon":
			if SOUL_COST.has(c.id):
				return can_pay_soul(p, c) or can_offer(p, soul_rank(c))
			return p.board.size() < MAX_BOARD and energy_available(p) >= int(ENERGY_COST.get(c.id, 0))
		"spell":
			return fx.can_play(p, c)
		"quest":
			return p.quests.is_empty()
	return true


## 夢境行者：惡夢與美夢只能交替使用（跨回合也算，見 _free_dream）
func dream_allows(p: Player, c: Card) -> bool:
	if p.faction != "dream" or p.dream_last == "":
		return true
	return str(cdef(c.id).get("dream", "")) != p.dream_last


## 手牌是補到五張，所以輪到自己時沒有一張接得下去就永遠抽不到新牌：這時交替重新開始
func _free_dream(p: Player) -> void:
	var playable := func(c): return can_play_card(p, c)
	if p.dream_last == "" or p.hand.any(playable):
		return
	var last := p.dream_last
	p.dream_last = ""
	if p.hand.any(playable):
		note("%s 手上沒有牌接得下去，惡夢與美夢重新開始交替" % p.name)
	else:
		p.dream_last = last


func can_attack(u: Card) -> bool:
	if u.is_hero or u.zone != "board" or has_temp(u, "chained"):
		return false
	var p: Player = players[u.owner]
	if not p.alive or p.seat != current:
		return false
	if u.attacks_made > 0 or eff_atk(u) <= 0:
		return false
	if u.summoned_turn == turn_number and not has_charge(u):
		return false
	if u.id == "underworld_king" and sac_total() < KING_WAKE:
		return false
	if u.id == "angel_statue" and p.hero.hp < p.hero.max_hp:
		return false
	return true


func attack_targets(u: Card) -> Array:
	var res := []
	for q in players:
		if allied(q.seat, u.owner) or not q.alive:
			continue
		var pool := units_of(q).filter(func(t): return not charm_blocks(u.owner, u, t))
		var taunts := pool.filter(func(t): return has_taunt(t))
		if not taunts.is_empty():
			pool = taunts
		res.append_array(pool)
	return res


func perform(p: Player, act: Dictionary) -> void:
	match str(act.get("type", "")):
		"play":
			var c = units.get(int(act["uid"]))
			if c != null and c.zone in ["hand", "stolen"] and c.owner == p.seat:
				await play_card(p, c)
				if scenario != null and not (c in p.hand):
					scenario.on_played(p.seat, c.id)
		"attack":
			await do_attack(units[int(act["attacker"])], units[int(act["target"])])
		"device":
			await use_device(p, units[int(act["uid"])])
		"ability":
			var u: Card = units[int(act["uid"])]
			if u.id == "gate_of_light" and u.ability_turn != turn_number:
				p.acted = true
				u.ability_turn = turn_number
				emit_ev({"t": "fx", "kind": "gate_of_light", "seat": p.seat, "src": u.uid, "targets": [p.hero.uid]})
				note("光之門：抽一張牌")
				draw(p, 1)
			elif u.id == "centurion" and u.ability_turn != turn_number:
				await centurion_order(p, u)
		"hero_power":
			if hero_is(p, "laike") and not p.power_used:
				p.power_used = true
				p.acted = true
				var n := p.hand.size()
				emit_ev({"t": "hero_power", "seat": p.seat, "hero": p.hero_id})
				note("萊克：丟棄所有手牌，換成 %d 張新的" % n)
				for hc in p.hand.duplicate():
					discard_from_hand(p, hc)
				_draw_cards(p, n)
			if hero_is(p, "fallen_warrior"):
				await soul_exchange(p)
			if hero_is(p, "bell") and not p.bell_used:
				p.acted = true
				p.bell_used = true
				p.double_next = true
				emit_ev({"t": "hero_power", "seat": p.seat, "hero": p.hero_id})
				note("追獵者貝爾：下一張魔法牌觸發兩次")
		"revive":
			var c2: Card = units[int(act["uid"])]
			if c2.zone == "sacrificed" and c2.id == "wraith" and p.board.size() < MAX_BOARD:
				p.acted = true
				note("怨魂從獻祭區歸來，英雄受到 1 點傷害")
				await summon_card(p, c2)
				damage(p.hero, p.hero, 1, "effect")


## 隕落戰士：血量與靈能互換
func soul_exchange(p: Player) -> void:
	var up := soul_from_hp(p)
	var back := soul_to_hp(p)
	var opts := []
	var modes := []
	if up > 0:
		opts.append("血量 → 靈能（最多 %d 點，每回合一次）" % up)
		modes.append("up")
	if back > 0:
		opts.append("靈能 → 血量（最多 %d 點）" % back)
		modes.append("back")
	if opts.is_empty():
		return
	var i := 0
	if opts.size() > 1:
		i = await choose_option(p.seat, opts, "隕落戰士：血量 %d、靈能 %d。要怎麼轉換？" % [p.hero.hp, p.soul], true, "soul_mode", {"modes": modes})
		if i < 0:
			return
	var upward: bool = modes[i] == "up"
	var ans = await ask(p.seat, {"kind": "number", "min": 0, "max": up if upward else back, "intent": "soul_up" if upward else "soul_back",
		"prompt": "把多少點血量轉換成靈能？（0 = 取消）" if upward else "把多少點靈能轉換成血量？（0 = 取消）"})
	var n := int(ans)
	if n <= 0:
		return
	p.acted = true
	emit_ev({"t": "hero_power", "seat": p.seat, "hero": p.hero_id})
	if upward:
		p.power_used = true
		p.hero.hp -= n
		note("%s 將 %d 點血量轉換成靈能" % [p.name, n])
		emit_ev({"t": "lose_hp", "dst": p.hero.uid, "amount": n, "reason": "soul", "hp": p.hero.hp})
		gain_soul(p, n, "hp")
	else:
		note("%s 將 %d 點靈能轉換成血量" % [p.name, n])
		gain_soul(p, -n, "hp")
		p.hero.hp += n
		emit_ev({"t": "heal", "dst": p.hero.uid, "amount": n, "hp": p.hero.hp})


## 百夫長：指揮一名友方立刻攻擊，不佔用牠自己的攻擊次數，剛召喚的也可以
func centurion_order(p: Player, boss: Card) -> void:
	var u = await choose_unit(p.seat, order_targets(p, boss), "百夫長：選擇要指揮攻擊的友方", true, "order")
	if u == null:
		return
	var t = await choose_unit(p.seat, attack_targets(u), "百夫長：讓「%s」攻擊誰？" % cname(u.id), true, "damage", eff_atk(u))
	if t == null:
		return
	p.acted = true
	boss.ability_turn = turn_number
	emit_ev({"t": "fx", "kind": "centurion", "seat": p.seat, "src": boss.uid, "targets": [u.uid]})
	note("百夫長指揮「%s」攻擊" % cname(u.id))
	await strike(u, t, true)


# ---------------------------------------------------------------- 出牌

## 從手牌或盜竊區出牌。鴿子可以改放進盜竊區；盜竊區的牌可能可以蓋著吹牛
func play_card(p: Player, c: Card) -> void:
	if c.id == "pigeon" and c.zone == "hand":
		var can_summon := can_play_card(p, c)
		var opts := (["召喚到場上"] if can_summon else []) + ["放進盜竊區"]
		var i := await choose_option(p.seat, opts, "鴿子：要怎麼用？", true, "pigeon_mode", {"card": c.id, "can_summon": can_summon})
		if i < 0:
			return
		if i == opts.size() - 1:
			_commit(p, c)
			c.zone = "stolen"
			p.stolen.append(c)
			emit_ev({"t": "hide", "seat": p.seat, "uid": c.uid, "card": card_info(c), "see": [p.seat]})
			note("%s 把一張牌藏進了盜竊區" % p.name)
			return
	elif c.zone == "stolen" and can_bluff(p, c):
		var open := can_play_card(p, c)
		var opts2 := (["亮出「%s」使用" % cname(c.id)] if open else []) + ["蓋著打出，宣稱它是……"]
		var j := await choose_option(p.seat, opts2, "盜竊區的「%s」：要怎麼用？" % cname(c.id), true, "bluff_mode", {"card": c.id, "uid": c.uid, "can_open": open})
		if j < 0:
			return
		if j == opts2.size() - 1:
			await play_bluff(p, c)
			return
	await play_open(p, c, true)


## 牌離開手牌／盜竊區，正式打出
func _commit(p: Player, c: Card) -> void:
	p.acted = true
	p.cards_played += 1
	if c.zone == "stolen" and p.gift > 0 and not c.token:
		p.gift -= 1
		c.kept = true
		note("惡魔的禮物：這張偷來的牌不會被歸還")
	remove_from_zone(c)
	var k := str(cdef(c.id).get("dream", ""))
	if p.faction == "dream":
		if k == "nightmare" or k == "sweet":
			p.dream_last = k
		elif k == "wild" and p.dream_last != "":        # 不明插曲：當成與上一張相反的那種
			p.dream_last = "sweet" if p.dream_last == "nightmare" else "nightmare"


func play_open(p: Player, c: Card, cancellable: bool) -> void:
	if not can_play_card(p, c):
		return
	match ctype(c):
		"summon":
			var need := int(ENERGY_COST.get(c.id, 0))
			var cost = await choose_soul_payment(p, c, cancellable) if SOUL_COST.has(c.id) else {"soul": 0, "offer": []}
			if cost == null:
				return
			_commit(p, c)
			emit_ev({"t": "play", "seat": p.seat, "card": card_info(c)})
			note("%s 召喚「%s」" % [p.name, cname(c.id)])
			pay_energy(p, need)
			gain_soul(p, -int(cost["soul"]), "pay")
			var horses := 0
			for u in cost["offer"]:
				if u.id == "soul_warhorse":
					horses += 1
				offer(u)
			count_played(p, c)
			await summon_card(p, c, horses * 2)
		"device":
			_commit(p, c)
			emit_ev({"t": "play", "seat": p.seat, "card": card_info(c)})
			place_device(p, c)
			note("%s 放置裝置「%s」" % [p.name, cname(c.id)])
			count_played(p, c)
		"quest":
			_commit(p, c)
			emit_ev({"t": "play", "seat": p.seat, "card": card_info(c)})
			count_played(p, c)
			await place_quest(p, c)
		"spell":
			await play_spell(p, c, null, cancellable)


func place_device(p: Player, c: Card) -> void:
	c.zone = "device"
	c.uses_left = int(DEVICE_USES.get(c.id, -1))
	c.used_turn = -100
	c.turn_uses = 0
	c.layers = 0
	p.devices.append(c)
	emit_ev({"t": "device_placed", "seat": p.seat, "device": device_info(c)})


# ---------------------------------------------------------------- 吹牛

## 魔術師使用盜竊區的牌時可以吹牛；鴿子本身就是拿來騙人的，任何英雄都能用牠吹牛
func can_bluff(p: Player, c: Card) -> bool:
	return c.zone == "stolen" and (hero_is(p, "sadin") or c.id == "pigeon") and not claim_ids(p).is_empty()


## 可以宣稱的牌：場上其他玩家的派系裡，現在真的打得出來的牌
func claim_ids(p: Player) -> Array:
	var facs := {}
	for q in players:
		if q.alive and q != p:
			facs[q.faction] = true
	var out := []
	for cid in db.card_ids:
		var d: Dictionary = cdef(cid)
		if not facs.has(d.get("faction", "")) or d.get("type", "") == "quest" or cid in REACTIONS or cid in db.NOT_DECKABLE:
			continue
		if can_play_card(p, probe_card(cid, p.seat)):
			out.append(cid)
	return out


func play_bluff(p: Player, c: Card) -> void:
	var ids := claim_ids(p)
	if can_play_card(p, c) and not (c.id in ids):
		ids.push_front(c.id)
	var claim: String = str(await ask(p.seat, {"kind": "claim", "ids": ids, "uid": c.uid, "card": c.id, "cancellable": true, "intent": "claim",
		"prompt": "蓋著的是「%s」。要宣稱它是哪一張？" % cname(c.id)}))
	if claim == "":
		return
	var truth := claim == c.id
	emit_ev({"t": "bluff", "seat": p.seat, "claim": claim})
	note("%s 蓋下一張偷來的牌，宣稱是「%s」" % [p.name, cname(claim)])
	var by := -1
	var n := players.size()
	for i in range(1, n):
		var q: Player = players[posmod(p.seat + i, n)]
		if not q.alive or q.down or q.team == p.team:            # 隊友不會來拆穿
			continue
		if await ask_yesno(q.seat, "%s 蓋下一張偷來的牌，\n說它是「%s」。你信嗎？\n抓對：這張牌失效。抓錯：你被偷走一張牌。" % [p.name, cname(claim)],
				"call_bluff", {"spell": claim, "caster": p.seat}):
			by = q.seat
			break
	if not p.alive or c.zone != "stolen":
		return
	if by >= 0:
		emit_ev({"t": "bluff_called", "seat": p.seat, "by": by, "claim": claim, "real": c.id, "caught": not truth})
		if not truth:
			players[by].stats["caught"] += 1
			note("%s 抓到了！那其實是「%s」" % [players[by].name, cname(c.id)])
			p.acted = true
			p.cards_played += 1
			to_discard(c)
			return
		note("%s 抓錯了，那真的是「%s」" % [players[by].name, cname(c.id)])
		if not hand_locked(players[by]) and not players[by].hand.is_empty():
			await steal_from_hand(p, players[by])
		else:
			steal_from_deck(p, players[by])
	if truth:
		await play_open(p, c, false)
		return
	var fake := new_card(claim, p.seat)
	fake.token = true
	fake.zone = "limbo"
	_commit(p, c)
	c.zone = "stack"
	p.acted = false                     # 讓宣稱的牌照自己的條件打出（例如秘密行動）
	p.cards_played -= 1
	await play_open(p, fake, false)
	p.acted = true
	p.stats["bluffs"] += 1
	emit_ev({"t": "bluff_reveal", "seat": p.seat, "claim": claim, "real": c.id})
	note("揭曉：那張「%s」其實是「%s」" % [cname(claim), cname(c.id)])
	if hero_is(p, "sadin") and p.bluff_turn != turn_number and p.alive and not game_over:
		p.bluff_turn = turn_number
		emit_ev({"t": "hero_power", "seat": p.seat, "hero": p.hero_id})
		note("魔術師薩丁：騙過了所有人，抽一張牌")
		draw(p, 1)
	if c.id == "pigeon" and p.alive and not game_over and p.board.size() < MAX_BOARD:
		note("鴿子騙過了所有人，飛上場並獲得快攻")
		await summon_card(p, c)
		c.charge = true
		emit_ev({"t": "refresh", "uid": c.uid, "why": "快攻"})
	else:
		to_discard(c)


# ---------------------------------------------------------------- 偷竊

func hand_steal_seats(seat: int) -> Array:
	return other_alive_seats(seat).filter(func(s): return not hand_locked(players[s]) and not players[s].hand.is_empty())


func deck_steal_seats(seat: int) -> Array:
	return other_alive_seats(seat).filter(func(s): return not (players[s].deck.is_empty() and players[s].discard.is_empty()))


func discard_steal_seats(seat: int) -> Array:
	return other_alive_seats(seat).filter(func(s): return not players[s].discard.is_empty())


## 把一張牌移進 p 的盜竊區；src："hand"（只有雙方知道是什麼）、"deck"（只有自己知道）、"discard"（公開）
func steal(p: Player, c: Card, src: String) -> void:
	var from: Player = players[c.owner]
	remove_from_zone(c)
	reset_card(c)
	c.owner = p.seat
	c.zone = "stolen"
	p.stolen.append(c)
	p.stats["stolen"] += 1
	var ev := {"t": "steal", "seat": p.seat, "from": from.seat, "src": src, "card": card_info(c)}
	if src != "discard":
		ev["see"] = [p.seat, from.seat] if src == "hand" else [p.seat]
	emit_ev(ev)
	match src:
		"hand":
			note("%s 從 %s 的手牌偷走一張牌" % [p.name, from.name])
		"deck":
			note("%s 從 %s 的牌堆偷走一張牌" % [p.name, from.name])
		_:
			note("%s 從 %s 的棄牌區偷走「%s」" % [p.name, from.name, cname(c.id)])
	_on_steal(p)


func _on_steal(p: Player) -> void:
	if hero_is(p, "sata"):
		emit_ev({"t": "hero_power", "seat": p.seat, "hero": p.hero_id})
		note("竊賊薩塔：偷竊成功，抽一張牌")
		draw(p, 1)
	for u in p.board:
		if not active(u):
			continue
		if u.id == "pirate_pet":
			heal(p.seat, u, u.max_hp)
		elif u.id == "blackrock_tower":
			u.charge = true
			u.attacks_made = 0
			emit_ev({"t": "refresh", "uid": u.uid, "why": "快攻"})
	for d in p.devices:
		if d.id == "trade_guide" and d.layers < GUIDE_MAX:
			d.layers += 1
			emit_ev({"t": "device_layers", "uid": d.uid, "layers": d.layers})


func steal_from_deck(p: Player, q: Player):
	_ensure_deck(q)
	if q.deck.is_empty():
		return null
	var c: Card = q.deck.back()
	steal(p, c, "deck")
	return c


## 隨機偷一張；用過折射鏡的回合可以指定
func steal_from_hand(p: Player, q: Player):
	if hand_locked(q) or q.hand.is_empty():
		return null
	var c: Card = q.hand[rng.randi_range(0, q.hand.size() - 1)]
	if p.mirror and q.hand.size() > 1:
		var cs = await choose_cards(p.seat, q.hand, 1, 1, "折射鏡：指定要偷走 %s 的哪一張手牌" % q.name, false, "steal_pick")
		c = cs[0]
	steal(p, c, "hand")
	return c


## 行業指南：每三層法術傷害 +1
func guide_bonus(p: Player) -> int:
	var b := 0
	for d in p.devices:
		if d.id == "trade_guide":
			b += int(d.layers / 3.0)
	return b


# ---------------------------------------------------------------- 夢境行者的代價

## 千變裝置的「減傷」
func guard_of(p: Player) -> int:
	var n := 0
	for d in p.devices:
		if d.id == "morph_device" and "guard" in d.mods:
			n += 1
	return n


func dream_cost(p: Player, id: String) -> int:
	return maxi(int(DREAM_COST.get(id, 0)) - guard_of(p), 0)


func pay_dream_cost(p: Player, id: String) -> void:
	if int(DREAM_COST.get(id, 0)) <= 0:
		return
	if hero_is(p, "nightmare"):
		var seats := other_alive_seats(p.seat).filter(func(s): return not players[s].down)
		var s := await choose_player(p.seat, seats, "夢魘：要請誰替你承受代價（損失 %d 點血量）？取消就自己承受" % dream_cost(p, id), true, "bear_ask", dream_cost(p, id))
		if s >= 0:
			var n := dream_cost(players[s], id)
			var yes := await ask_yesno(s, "%s（夢魘）想用「%s」，請你替他承受代價：損失 %d 點血量。你願意嗎？（拒絕：你損失 %d 點血量，他的代價減半）" % [p.name, cname(id), n, REFUSE_PAIN],
				"bear_cost", {"spell": id, "caster": p.seat, "amount": n})
			if yes:
				emit_ev({"t": "hero_power", "seat": p.seat, "hero": p.hero_id})
				note("夢魘：%s 替 %s 承受了代價" % [players[s].name, p.name])
				lose_hp(players[s].hero, n, "dream_cost")
				return
			emit_ev({"t": "hero_power", "seat": p.seat, "hero": p.hero_id})
			note("%s 拒絕替夢魘承受代價：損失 %d 點血量，夢魘的代價減半" % [players[s].name, REFUSE_PAIN])
			lose_hp(players[s].hero, REFUSE_PAIN, "dream_cost")
			lose_hp(p.hero, ceili(dream_cost(p, id) / 2.0), "dream_cost")
			return
	lose_hp(p.hero, dream_cost(p, id), "dream_cost")


## recast_from：由老舊的古書重新施放時傳入古書；回傳是否真的施放（未取消）
func play_spell(p: Player, c: Card, recast_from = null, cancellable := true) -> bool:
	var ctx := {"seat": p.seat, "card": c, "id": c.id, "cancellable": cancellable, "second": false,
		"recast": recast_from != null, "staff": false, "targets": []}
	if not fx.can_play(p, c, recast_from != null):
		return false
	var ok: bool = await fx.choose(ctx)
	if not ok:
		return false
	ctx["cancellable"] = false
	if recast_from == null:
		_commit(p, c)
		c.zone = "stack"
	emit_ev({"t": "play", "seat": p.seat, "card": card_info(c), "recast": recast_from != null})
	note("%s 施放「%s」%s" % [p.name, cname(c.id), "（古書）" if recast_from != null else ""])
	await fx.pay(ctx)
	await pay_dream_cost(p, c.id)
	gain_soul(p, -int(SOUL_COST.get(c.id, 0)), "pay")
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
	var why := ""
	var dk := str(cdef(c.id).get("dream", ""))
	if p.double_next:
		p.double_next = false
		times = 2
		why = "追獵者貝爾"
	if dk == "nightmare" and p.double_night:
		p.double_night = false
		times = 2
		why = "樂極生悲"
	elif dk == "sweet" and p.double_sweet:
		p.double_sweet = false
		times = 2
		why = "否極泰來"
	for i in times:
		if i == 1:
			if game_over or not p.alive:
				break
			ctx["second"] = true
			ctx["targets"] = []
			ctx["pay_again"] = why == "追獵者貝爾"
			note("%s：「%s」再觸發一次" % [why, cname(c.id)])
			var ok2: bool = await fx.choose(ctx)
			if not ok2:
				if ctx["pay_again"]:
					note("沒有再付一次代價，「%s」只觸發了一次" % cname(c.id))
				break
			if ctx["pay_again"]:
				await fx.pay(ctx)
		emit_ev({"t": "fx", "kind": c.id, "seat": p.seat, "targets": ctx["targets"].duplicate(), "element": str(cdef(c.id).get("element", ""))})
		await fx.apply(ctx)
		await check_deaths()
		if game_over:
			break
	if str(cdef(c.id).get("faction", "")) == "arcane":
		for d in p.devices:
			if d.id == "arcane_staff":
				add_shield(p.hero, 1)
	if not game_over:
		await plagiarism_window(p, ctx)
	if recast_from != null or c.zone != "stack":
		return true
	if c.id == "sd_tech":                  # 這張牌變成了千變裝置：跟裝置一樣，不進棄牌區
		remove_from_zone(c)
		_settle(c, "gone")
		return true
	for d in p.devices:
		if d.id == "old_tome" and d.stored == null and c.id != "disrupt" and p.alive and not c.token:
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
	if hero_is(p, "ernest") and p.arcane_played % 3 == 0 and p.ernest_draws < 3:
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
		for c in p.hand + p.stolen:
			if c.id == "arcane_energy":
				e = c
				break
		if e == null:
			break
		discard_from_hand(p, e)
		done += 1
		p.energy_discarded += 1
		for u in p.board:
			if u.id == "arcane_cat" and active(u):
				u.atk += 1
				emit_ev({"t": "buff", "uid": u.uid, "atk": 1, "hp": 0})
	return done


func counter_window(caster: int, spell: Card, ctx: Dictionary) -> bool:
	var n := players.size()
	for i in range(1, n):
		var s := posmod(caster + i, n)
		var q: Player = players[s]
		if not q.alive or allied(s, caster):
			continue
		var d = _reaction_card(q, "disrupt")
		if d == null:
			continue
		var targets: Array = ctx.get("targets", [])
		var yes: bool = scenario != null and scenario.counters(s)
		if not yes:
			yes = await ask_yesno(s, "%s 施放了「%s」，要使用亂魔抵銷嗎？" % [players[caster].name, cname(spell.id)],
				"counter", {"spell": spell.id, "caster": caster, "targets": targets})
		if not yes:
			continue
		remove_from_zone(d)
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


## 手牌或盜竊區裡可以在別人回合用的牌
func _reaction_card(q: Player, id: String):
	if q.down or has_temp(q.hero, "silenced"):
		return null
	for c in q.hand + q.stolen:
		if c.id == id:
			return c
	return null


## 抄襲：對手在自己的回合施放法術後，照樣再施放一次（代價不用再付，目標重新選）
func plagiarism_window(caster: Player, ctx: Dictionary) -> void:
	if ctx["id"] in REACTIONS or caster.seat != current:
		return
	var n := players.size()
	for i in range(1, n):
		var q: Player = players[posmod(caster.seat + i, n)]
		if not q.alive or game_over or q.team == caster.team:
			continue
		var d = _reaction_card(q, "plagiarism")
		if d == null:
			continue
		if not await ask_yesno(q.seat, "%s 施放了「%s」，要用「抄襲」照樣施放一次嗎？" % [caster.name, cname(ctx["id"])],
				"plagiarize", {"spell": ctx["id"], "caster": caster.seat}):
			continue
		var cp := ctx.duplicate()
		cp.merge({"seat": q.seat, "card": d, "cancellable": true, "second": true, "copy": true, "staff": false, "targets": []}, true)
		if not await fx.choose(cp):
			continue
		remove_from_zone(d)
		d.zone = "stack"
		emit_ev({"t": "play", "seat": q.seat, "card": card_info(d)})
		note("%s 使用「抄襲」，照樣施放「%s」" % [q.name, cname(ctx["id"])])
		if await counter_window(q.seat, d, cp):
			to_discard(d)
			continue
		emit_ev({"t": "fx", "kind": ctx["id"], "seat": q.seat, "targets": cp["targets"].duplicate(), "element": str(cdef(ctx["id"]).get("element", ""))})
		await fx.apply(cp)
		await check_deaths()
		if d.zone == "stack":
			to_discard(d)


# ---------------------------------------------------------------- 召喚

## gift：戰馬亡魂犧牲時送給新召喚物的血量與攻擊力
func summon_card(p: Player, c: Card, gift := 0) -> bool:
	if p.board.size() >= MAX_BOARD or not p.alive:
		return false
	var from := c.zone                                   # 從哪一區來的（召回時雙生惡魔要用）
	remove_from_zone(c)
	reset_card(c)
	c.owner = p.seat
	c.zone = "board"
	if hero_is(p, "patty") and cdef(c.id).has("element"):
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
	if gift > 0:
		note("戰馬亡魂：「%s」獲得 +%d/+%d" % [cname(c.id), gift, gift])
		grow(c, gift, gift)
	await fx.on_summoned(p, c, from)
	return true


func summon_token(p: Player, id: String) -> bool:
	if p.board.size() >= MAX_BOARD or not p.alive:
		return false
	var c := new_card(id, p.seat)
	c.token = true
	return await summon_card(p, c)


func place_quest(p: Player, q: Card) -> void:
	remove_from_zone(q)
	q.zone = "quest"
	q.uses_left = 0
	p.quests.append(q)
	emit_ev({"t": "quest", "seat": p.seat, "quest": quest_info(q), "stage": 0})
	note("%s 布置任務「%s」" % [p.name, cname(q.id)])
	check_preach_quest(p)


## 佈道四方：場上有兩個信徒 → 用過 5 次 → 用過 8 次
func check_preach_quest(p: Player) -> void:
	var q = quest_of(p, "evangelism")
	if q == null:
		return
	if q.uses_left < 1 and p.devices.filter(func(d): return d.id in DISCIPLES).size() >= 2:
		advance_quest(p, q, 1, "攜帶兩個信徒：抽兩張牌")
		draw(p, 2)
	if q.uses_left == 1 and p.disciple_uses >= 5:
		advance_quest(p, q, 2, "場上有召喚物時，英雄免疫所有傷害")
	if q.uses_left == 2 and p.disciple_uses >= 8:
		advance_quest(p, q, 3, "信徒改為兩倍效果")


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
	p.acted = true
	u.attacks_made += 1
	await strike(u, target, true)


## 一次攻擊。lead：主動的攻擊，會帶動自己和隊友的哨塔戰弩跟著射擊（戰弩的追擊不會再帶動其他戰弩）
func strike(u: Card, target: Card, lead: bool) -> void:
	var p: Player = players[u.owner]
	emit_ev({"t": "attack", "src": u.uid, "dst": target.uid})
	note("「%s」%s %s" % [cname(u.id), "攻擊" if lead else "跟著攻擊", unit_label(target)])
	var amount := eff_atk(u)
	var exposed := has_temp(target, "exposed") and target.owner != u.owner
	if exposed:
		amount += 1
	var dealt := damage(u, target, amount, "attack")
	if exposed:
		note("破綻：多造成 1 點傷害，%s 獲得 1 點靈能" % p.name)
		gain_soul(p, 1, "expose")
	if u.id == "plague_rat" and players[target.owner].alive:
		add_plague(players[target.owner], 1, p.seat)
	var was_summon := not target.is_hero
	await check_deaths()
	if u.id == "arcane_bison":
		var killed: bool = (was_summon and target.zone != "board") or (target.is_hero and not players[target.owner].alive)
		if killed:
			p.bison_charge = true
			note("奧術野牛斬殺敵方：下一個召喚物獲得快攻")
	var slain: bool = (was_summon and target.zone != "board") or (target.is_hero and not players[target.owner].alive)
	if u.id in SOUL_REFUND and dealt > 0 and (slain or target.is_hero):
		gain_soul(p, 1, "refund")
	if on_field(u):
		match u.id:
			"dread_knight":
				add_shield(u, 2)
			"star_ruin":
				grow(u, 1, 1)
				if slain:
					u.attacks_made = 0
					note("毀滅者星魂斬殺敵人：可以再攻擊一次")
					emit_ev({"t": "refresh", "uid": u.uid, "why": "再次攻擊"})
	if not lead or game_over:
		return
	for q in side_of(p):
		for b in q.board.duplicate():
			if b.id == "watch_ballista" and b != u and b.zone == "board" and active(b) and eff_atk(b) > 0 \
					and on_field(target) and q.alive and not game_over and not charm_blocks(q.seat, b, target):
				await strike(b, target, false)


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
	elif owner.covert:
		blocked = "秘密行動"
	elif scenario != null and scenario.dodges(target, kind):
		blocked = "閃避"
	elif has_temp(target, "ward"):
		blocked = "不可見之牆"
	elif target.is_hero and quest_stage(owner, "evangelism") >= 2 and not owner.board.is_empty():
		blocked = "佈道四方"
	elif target.id == "filth_pig" and not target.is_hero and active(target) and kind == "spell" and owner.plague > 0:
		blocked = "污豬"
	elif target.is_hero and guard_of(owner) > 0:
		amount -= guard_of(owner)
		if amount <= 0:
			blocked = "減傷"
	if not owner.plates.is_empty():                            # 裝甲鍍層：減半，無條件進位
		amount = ceili(amount / 2.0)
	if blocked != "":
		emit_ev({"t": "blocked", "dst": target.uid, "reason": blocked})
		return 0
	var absorbed := mini(target.shield, amount)
	target.shield -= absorbed
	if target.is_hero and absorbed > 0:         # 會消失的護盾先扣
		var k := mini(owner.temp_shield, absorbed)
		owner.temp_shield -= k
		owner.cake_shield = maxi(owner.cake_shield - (absorbed - k), 0)
	var rest := amount - absorbed
	if rest > 0:
		target.hp -= rest
		if _cannot_die(target) and eff_hp(target) < 1:
			cling(target)
	target.last_src = src.uid if src != null else -1
	target.last_tag = tag
	emit_ev({"t": "damage", "dst": target.uid, "amount": amount, "absorbed": absorbed,
		"src": src.uid if src != null else -1, "kind": kind,
		"hp": eff_hp(target), "shield": target.shield})
	tell_saved(target)
	if src != null:
		var sp: Player = players[src.owner]
		if not allied(sp.seat, target.owner):
			tally_hit(sp, amount)
		if hero_is(sp, "mule") and current == sp.seat and not sp.mule_done and sp.alive:
			sp.mule_done = true
			emit_ev({"t": "hero_power", "seat": sp.seat, "hero": sp.hero_id})
			note("被拯救者姆勒：本回合首次造成傷害，獲得 %d 點護盾" % MULE_SHIELD)
			add_shield(sp.hero, MULE_SHIELD)
		var es := count_board(sp, "earth_spirit")
		if es > 0 and on_field(src):
			add_shield(src, es)
		if kind == "spell" and src.owner != target.owner and sp.robbery > 0 and sp.alive:
			sp.robbery -= 1
			note("搶劫得手：%s 順手偷走 %s 牌堆頂的牌" % [sp.name, owner.name])
			steal_from_deck(sp, owner)
		if target.id == "arcane_bear" and not target.is_hero and active(target) and not allied(src.owner, target.owner) and owner.alive:
			note("奧術熊受到敵方傷害：抽一張牌")
			draw(owner, 1)
	return amount


func _cannot_die(u: Card) -> bool:
	return has_temp(u, "undying") or has_temp(u, "chained") or (u.is_hero and players[u.owner].safe)


## 不會死的單位撐在 1 點血；祐獸被打到這個地步就擋不住人了
func cling(u: Card) -> void:
	u.hp += 1 - eff_hp(u)
	if u.is_hero and players[u.owner].safe and players[u.owner].saved == 0 and not has_temp(u, "chained"):
		players[u.owner].saved = 1
	if u.id == "guardian_beast" and not u.is_hero and not has_temp(u, "no_taunt"):
		add_temp(u, "no_taunt", u.owner)
		note("祐獸只剩一口氣，暫時沒有嘲諷")


## 半血保險救了一命：等扣血的數字跳完再宣布，一個回合只宣布一次
func tell_saved(u: Card) -> void:
	var p: Player = players[u.owner]
	if u.is_hero and p.saved == 1:
		p.saved = 2
		emit_ev({"t": "saved", "seat": p.seat})
		note("半血保險：%s 撐住了最後 1 點血量" % p.name)


func lose_hp(u: Card, n: int, reason := "") -> void:
	if n <= 0 or not on_field(u):
		return
	if has_temp(u, "invincible"):
		emit_ev({"t": "blocked", "dst": u.uid, "reason": "無敵"})
		return
	u.hp -= n
	if _cannot_die(u) and eff_hp(u) < 1:
		cling(u)
	emit_ev({"t": "lose_hp", "dst": u.uid, "amount": n, "reason": reason, "hp": eff_hp(u)})
	tell_saved(u)


## 記戰績：對敵方造成的傷害，以及傷害最高的一回合
func tally_hit(p: Player, amount: int) -> void:
	p.stats["damage"] += amount
	p.hit_sum = amount + (p.hit_sum if p.hit_turn == turn_number else 0)
	p.hit_turn = turn_number
	if p.hit_sum > int(p.stats["best"]):
		p.stats["best"] = p.hit_sum
		p.stats["best_round"] = round_number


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


## 增加血量與攻擊力（茁壯、苔樹圖騰）。召喚物提高上限；英雄的血量上限不變，只補到上限。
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
	var cap := mini(u.max_hp, SHIELD_CAP)
	var before := u.shield
	u.shield = mini(u.shield + n, cap)
	if u.shield > before:
		emit_ev({"t": "shield", "dst": u.uid, "amount": u.shield - before, "total": u.shield})


func add_plague(p: Player, n: int, src_seat := -1) -> void:
	n = mini(n, PLAGUE_CAP - p.plague)
	if n <= 0 or not p.alive:
		return
	p.plague += n
	if src_seat >= 0 and not allied(src_seat, p.seat):
		players[src_seat].stats["plague"] += n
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

## 夢境行者不會因任何原因抽牌
func draw(p: Player, n: int) -> Array:
	if hand_locked(p):
		return []
	return _draw_cards(p, n)


## 夢境行者：把手牌補到五張
func refill_hand(p: Player) -> Array:
	return _draw_cards(p, DREAM_HAND - p.hand.size())


## 牌庫空了就把棄牌區洗回去（每回合最多一次）
func _ensure_deck(p: Player) -> void:
	if not p.deck.is_empty() or p.discard.is_empty() or p.reshuffled_turn == turn_number:
		return
	if scenario != null and not scenario.recycles(p.seat):
		return
	p.reshuffled_turn = turn_number
	for c in p.discard:
		c.zone = "deck"
	p.deck = p.discard
	p.discard = []
	shuffle_cards(p.deck)
	emit_ev({"t": "reshuffle", "seat": p.seat, "count": p.deck.size()})
	note("%s 的牌庫用完，將棄牌區洗回牌庫" % p.name)


func _draw_cards(p: Player, n: int) -> Array:
	var drawn := []
	if not p.alive:
		return drawn
	for i in n:
		_ensure_deck(p)
		if p.deck.is_empty():
			break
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
		"stolen":
			p.stolen.erase(c)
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
	c.charm_uid = -1
	c.doomed = false
	c.attacks_made = 0
	c.last_src = -1
	c.last_tag = ""


## 離場的牌要去哪：衍生物消失；惡魔的禮物留在盜竊區；其餘回到原主人那裡（歸還）
func _settle(c: Card, zone: String) -> void:
	var holder: Player = players[c.owner]
	var keep := c.kept and holder.alive
	c.kept = false
	reset_card(c)
	if c.token:
		c.zone = "gone"
		return
	if keep:
		c.zone = "stolen"
		holder.stolen.append(c)
		emit_ev({"t": "kept", "seat": holder.seat, "id": c.id})
		return
	if zone == "gone":
		c.zone = "gone"
		return
	if c.origin != c.owner:
		c.owner = c.origin
		emit_ev({"t": "returned", "seat": holder.seat, "to": c.origin, "id": c.id})
	var home: Player = players[c.owner]
	if zone == "hand" and (hand_locked(home) or not home.alive):
		zone = "discard"
	c.zone = zone
	match zone:
		"hand":
			home.hand.append(c)
		"sacrificed":
			home.sacrificed.append(c)
		_:
			home.discard.append(c)


func to_discard(c: Card) -> void:
	var stored = c.stored
	c.stored = null
	remove_from_zone(c)
	_settle(c, "discard")
	if stored != null:
		to_discard(stored)


func to_hand(c: Card) -> void:
	remove_from_zone(c)
	_settle(c, "hand")
	emit_ev({"t": "to_hand", "seat": c.owner, "uid": c.uid, "id": c.id})


func discard_from_hand(p: Player, c: Card) -> void:
	to_discard(c)
	emit_ev({"t": "discard", "seat": p.seat, "uid": c.uid, "id": c.id})


func discard_spirit(u: Card) -> void:
	emit_ev({"t": "remove", "uid": u.uid, "id": u.id, "seat": u.owner, "why": "discard"})
	note("棄置「%s」" % cname(u.id))
	to_discard(u)


## 上過場的裝置不會進棄牌區：用盡後就離開這場對戰，洗牌也不會再抽到
func remove_device(d: Card) -> void:
	emit_ev({"t": "device_removed", "uid": d.uid, "id": d.id, "seat": d.owner})
	var stored = d.stored
	d.stored = null
	remove_from_zone(d)
	_settle(d, "gone")
	if stored != null:
		to_discard(stored)


func sacrifice(c: Card, no_chain := false) -> void:
	if c == null or c.zone in ["sacrificed", "gone"] or c.is_hero:
		return
	var user := c.owner
	var p: Player = players[c.owner]
	var from := c.zone
	var stored = c.stored
	c.stored = null
	remove_from_zone(c)
	_settle(c, "sacrificed")
	if stored != null:
		to_discard(stored)
	emit_ev({"t": "sacrifice", "seat": user, "uid": c.uid, "id": c.id, "from": from})
	note("%s 的「%s」被獻祭" % [p.name, cname(c.id)])
	await on_sacrificed(c, no_chain, user)


## user：獻祭當下使用這張牌的人（偷來的牌不一定是原主人）
func on_sacrificed(c: Card, no_chain: bool, user: int) -> void:
	var p: Player = players[user]
	match c.id:
		"wither":
			if p.alive:
				var t = await choose_unit(p.seat, all_units(), "凋零被獻祭：選擇目標（3 點傷害）", false, "damage", 3)
				if t != null:
					emit_ev({"t": "fx", "kind": "wither", "seat": p.seat, "targets": [t.uid]})
					damage(p.hero, t, 3, "spell")
		"twin_demon":
			for d in players[c.owner].deck + players[c.owner].hand:
				if d.id == "twin_demon":
					note("雙生惡魔：牽動%s中的另一個雙生惡魔" % TWIN_FROM[d.zone])
					await sacrifice(d, no_chain)
					break
		"rabbit":
			if hero_is(p, "professor_elun") and p.alive:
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
	if has_temp(u, "invincible") or has_temp(u, "chained"):
		emit_ev({"t": "blocked", "dst": u.uid, "reason": "無敵" if has_temp(u, "invincible") else "鎖鏈"})
		return
	if u.is_hero:
		u.hp = mini(u.hp, 0)
		if _cannot_die(u):
			cling(u)
		emit_ev({"t": "lose_hp", "dst": u.uid, "amount": 0, "reason": "destroy", "hp": u.hp})
		tell_saved(u)
	else:
		u.doomed = true


# ---------------------------------------------------------------- 死亡

func check_deaths() -> void:
	for s in conceded:
		if players[s].alive and not game_over:
			eliminate(players[s], "concede")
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
			if p.alive and not p.down and p.hero.hp <= 0:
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
	if killer != null and not allied(killer.owner, u.owner):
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
	if u.id == "mystic_flower":
		to_discard(u)
		if p.alive and not game_over:
			var t = await choose_unit(p.seat, all_units(), "神秘之花凋謝：選擇一個單位恢復 3 點血量", false, "heal", 3)
			if t != null:
				emit_ev({"t": "fx", "kind": "mystic_flower", "seat": p.seat, "targets": [t.uid]})
				heal(p.seat, t, 3)
		return
	var lelaiye_kill: bool = killer != null and not killer.is_hero and killer.id == "underworld_king" \
		and hero_is(players[killer.owner], "lelaiye")
	if hero_is(p, "lelaiye") or lelaiye_kill:
		await sacrifice(u, no_chain)
	else:
		to_discard(u)


func hero_dying(p: Player) -> void:
	if p.witness_hp > 0:
		p.down = true
		p.hero.hp = 0
		emit_ev({"t": "dream_down", "seat": p.seat})
		note("見證死亡：%s 倒下了，但輪到自己時會回來" % p.name)
		return
	var savers := players.duplicate()                     # 隊友先問
	savers.sort_custom(func(a, b): return a.team == p.team and b.team != p.team)
	for t in savers:
		if t == p or not t.alive or not hero_is(t, "tewen"):
			continue
		if not can_heal_unit(p.hero) or t.down or has_temp(t.hero, "silenced"):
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


func eliminate(p: Player, why := "") -> void:
	if not p.alive:
		return
	p.alive = false
	p.hero.hp = mini(p.hero.hp, 0)
	elimination_order.append(p.seat)
	emit_ev({"t": "eliminated", "seat": p.seat, "why": why})
	if why != "concede":
		note("%s 被淘汰了！" % p.name)
	for u in p.board.duplicate():
		to_discard(u)
	for d in p.devices.duplicate():
		remove_device(d)
	for q in p.quests.duplicate():
		to_discard(q)
	for c in p.hand.duplicate() + p.stolen.duplicate():
		to_discard(c)
	p.plague = 0
	p.soul = 0
	p.down = false
	var heir: int = next_alive(p.seat)
	for q in players:                                     # 等他回合才到期的效果，改由下一位接手
		for u in [q.hero] + q.board:
			for tm in u.temps:
				if int(tm["until"]) == p.seat:
					tm["until"] = heir
		if p.seat in q.plates:
			q.plates[q.plates.find(p.seat)] = heir
	var alive := alive_players()
	if alive.is_empty():
		_finish(-1, why if why != "" else "last")
	elif alive.all(func(q): return q.team == alive[0].team):
		_finish(alive[0].team, why if why != "" else "last")


# ---------------------------------------------------------------- 裝置

func use_device(p: Player, d: Card) -> void:
	if d.zone != "device" or d.owner != p.seat or not fx.can_use_device(p, d):
		return
	if d.id == "old_tome":
		p.acted = true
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
	p.acted = true
	if d.used_turn != turn_number:
		d.turn_uses = 0
	d.turn_uses += 1
	d.used_turn = turn_number
	emit_ev({"t": "device", "seat": p.seat, "uid": d.uid, "id": d.id})
	emit_ev({"t": "fx", "kind": d.id, "seat": p.seat, "targets": ctx["targets"].duplicate(), "element": str(cdef(d.id).get("element", ""))})
	await fx.dev_apply(ctx)
	if d.id in DISCIPLES:
		p.disciple_uses += 1
		check_preach_quest(p)
	_consume_device(d)


func _consume_device(d: Card) -> void:
	if d.uses_left > 0 and d.zone == "device":
		d.uses_left -= 1
		emit_ev({"t": "device_uses", "uid": d.uid, "uses": d.uses_left})
		if d.uses_left == 0 and d.zone == "device":
			note("「%s」用盡，離開這場對戰" % cname(d.id))
			remove_device(d)


# ---------------------------------------------------------------- 快照

func card_info(c: Card) -> Dictionary:
	return {"uid": c.uid, "id": c.id, "owner": c.owner, "zone": c.zone}


func stolen_info(c: Card) -> Dictionary:
	var d := card_info(c)
	d["origin"] = c.origin
	return d


func unit_info(u: Card) -> Dictionary:
	return {
		"uid": u.uid, "id": u.id, "owner": u.owner,
		"hp": eff_hp(u), "max_hp": eff_max_hp(u), "atk": eff_atk(u), "shield": u.shield,
		"taunt": has_taunt(u), "charge": has_charge(u),
		"sick": u.summoned_turn == turn_number and not has_charge(u),
		"can_attack": can_attack(u), "attacked": u.attacks_made > 0,
		"invincible": has_temp(u, "invincible"), "undying": has_temp(u, "undying"),
		"reversal": u.reversal, "chained": has_temp(u, "chained"), "covert": players[u.owner].covert,
		"exposed": has_temp(u, "exposed"), "onslaught": has_temp(u, "onslaught"), "charmed": charmed(u), "charming": u.charm_uid >= 0,
		"plated": not players[u.owner].plates.is_empty(), "ability_ready": u.id == "centurion" and u.ability_turn != turn_number,
		"base_hp": int(cdef(u.id).get("health", 0)), "base_atk": int(cdef(u.id).get("attack", 0)),
	}


func device_info(d: Card) -> Dictionary:
	var stored = d.stored
	return {"uid": d.uid, "id": d.id, "owner": d.owner, "uses": d.uses_left,
		"used": d.used_turn == turn_number, "stored": stored.id if stored != null else "",
		"layers": d.layers, "mods": d.mods.duplicate()}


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
			"seat": p.seat, "team": p.team, "name": p.name, "hero": p.hero_id, "faction": p.faction, "alive": p.alive,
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
			"hero_power_ready": current == p.seat and hero_power_ready(p),
			"stolen_count": p.stolen.size(), "down": p.down, "witness": p.witness_hp, "covert": p.covert,
			"robbery": p.robbery, "gift": p.gift, "mirror": p.mirror, "ward": has_temp(p.hero, "ward"),
			"chained": has_temp(p.hero, "chained"), "silenced": has_temp(p.hero, "silenced"),
			"dream_last": p.dream_last, "double_night": p.double_night, "double_sweet": p.double_sweet,
			"soul": p.soul, "plated": not p.plates.is_empty(), "safe": p.safe and p.alive, "exposed": has_temp(p.hero, "exposed"), "charmed": charmed(p.hero),
			"temp_shield": p.temp_shield, "cards_played": p.cards_played,
			"stats": p.stats.duplicate(),
		}
		if p.seat == viewer:
			pd["hand"] = p.hand.map(func(c): return card_info(c))
			pd["stolen"] = p.stolen.map(func(c): return stolen_info(c))
		ps.append(pd)
	return {
		"viewer": viewer, "current": current, "turn": turn_number, "round": round_number,
		"direction": direction, "sac_total": sac_total(), "plague_total": plague_total(),
		"players": ps, "game_over": game_over, "winner": winner, "winners": winners.duplicate(), "teams": teams_on(),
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
		if ev.has("see") and not (viewer in ev["see"]):
			var e3: Dictionary = ev.duplicate()
			e3.erase("card")
			e3.erase("uid")
			out.append(e3)
			continue
		out.append(ev)
	return out
