extends RefCounted
## 主機的門口：誰還沒報到、誰一直猜通行碼、誰傳太多訊息。
##
## 這裡只記帳與判斷，斷線由 Net 執行；時間（秒）都由外面傳進來，方便測試。

const HELLO_WITHIN := 6.0          # 連上後要在這段時間內報到
const WAITING_PER_IP := 4          # 同一個位址最多幾個還沒報到的連線
const WAITING_MAX := 16            # 全部加起來最多幾個，再多就先請走等最久的
const TRIES := 5                   # 通行碼錯幾次就先不理這個位址
const LOCK := 60.0
const RATE := 100.0                # 每位玩家每秒的訊息數，短時間最多 BURST 則（正常遊玩遠低於這個數）
const BURST := 300.0
const CHAT_RATE := 1.0
const CHAT_BURST := 6.0
const KICK_AFTER := 300            # 超量的訊息累積這麼多就斷線

var waiting := {}                  # peer -> {ip, until}
var misses := {}                   # ip -> {n, until}
var _meters := {}                  # peer -> {left, chat, at, over}


## 有人連上。回傳 false 表示不讓他留下
func arrive(peer: int, ip: String, now: float) -> bool:
	if is_public_v6(ip):
		return false
	if waiting.values().filter(func(w): return w["ip"] == ip).size() >= WAITING_PER_IP:
		return false
	waiting[peer] = {"ip": ip, "until": now + HELLO_WITHIN}
	return true


## 報到只有一次機會：不管結果如何都不再等他，之後的報到一律不理。回傳他的位址，不在等待名單就回傳空字串
func checked(peer: int) -> String:
	var w: Dictionary = waiting.get(peer, {})
	waiting.erase(peer)
	return str(w.get("ip", ""))


func gone(peer: int) -> void:
	waiting.erase(peer)
	_meters.erase(peer)


## 等待的人太多時，該請走的（字典保留加入順序，最前面的等最久；報到只要一瞬間，等很久的多半沒打算報到）
func crowd() -> Array:
	return waiting.keys().slice(0, maxi(0, waiting.size() - WAITING_MAX))


func overdue(now: float) -> Array:
	return waiting.keys().filter(func(p): return now > waiting[p]["until"])


func locked(ip: String, now: float) -> bool:
	return misses.has(ip) and misses[ip]["n"] >= TRIES and now < misses[ip]["until"]


func miss(ip: String, now: float) -> void:
	for k in misses.keys():                    # 過期的順手清掉，名單不會越來越長
		if now >= misses[k]["until"]:
			misses.erase(k)
	var m: Dictionary = misses.get(ip, {"n": 0, "until": 0.0})
	misses[ip] = {"n": m["n"] + 1, "until": now + LOCK}


## 一則訊息要不要處理。聊天另外算，比較嚴
func allow(peer: int, now: float, chat := false) -> bool:
	var m: Dictionary = _meters.get(peer, {"left": BURST, "chat": CHAT_BURST, "at": now, "over": 0})
	_meters[peer] = m
	var dt: float = maxf(0.0, now - m["at"])
	m["at"] = now
	m["left"] = minf(BURST, m["left"] + dt * RATE)
	m["chat"] = minf(CHAT_BURST, m["chat"] + dt * CHAT_RATE)
	if chat:
		if m["chat"] < 1.0:
			return false
		m["chat"] -= 1.0
		return true
	if m["left"] < 1.0:
		m["over"] += 1
		return false
	if m["left"] >= BURST:
		m["over"] = 0
	m["left"] -= 1.0
	return true


func flooding(peer: int) -> bool:
	return _meters.has(peer) and _meters[peer]["over"] >= KICK_AFTER


# ---------------------------------------------------------------- 位址

## 網際網路上連不到的 IPv4（私有網段、虛擬區網與電信商共用的 100.64.0.0/10、本機）
static func is_private_v4(a: String) -> bool:
	var p := a.split(".")
	if p.size() != 4:
		return false
	var b := int(p[1])
	return p[0] in ["0", "10", "127"] or (p[0] == "192" and b == 168) or (p[0] == "169" and b == 254) \
		or (p[0] == "172" and b >= 16 and b <= 31) or (p[0] == "100" and b >= 64 and b <= 127)


## 從網際網路來的 IPv6。本機（::1）、同一條線上（fe80::/10）與私有網段（fc00::/7）不算
static func is_public_v6(a: String) -> bool:
	if not a.contains(":") or a.to_lower().begins_with("::ffff:"):
		return false
	var parts := a.split("%")[0].split(":")
	var first := parts[0].hex_to_int() if parts[0] != "" else 0
	if first == 0:
		for i in range(1, parts.size() - 1):
			if parts[i] != "" and parts[i].hex_to_int() != 0:
				return true
		return not parts[parts.size() - 1].hex_to_int() in [0, 1]
	return not ((first & 0xFFC0) == 0xFE80 or (first & 0xFE00) == 0xFC00)


## 同一個區網裡的人：私有位址，或跟這台電腦的某個位址在同一段（有些學校、公司的區網用公開位址）
static func is_nearby(a: String, mine: Array) -> bool:
	if a.contains(":"):
		return a.to_lower().begins_with("::ffff:") and is_nearby(a.substr(7), mine) or not a.to_lower().begins_with("::ffff:") and not is_public_v6(a)
	if is_private_v4(a):
		return true
	var net := a.substr(0, a.rfind(".") + 1)
	return net != "" and mine.any(func(m): return str(m).begins_with(net))
