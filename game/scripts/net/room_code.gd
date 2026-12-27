extends RefCounted
## 房號：把主機的 IPv4 位址、連接埠與通行碼寫成一小串英數字，朋友照著輸入就能加入，不必看 IP。
##
## 位址只是換一種寫法，不需要任何伺服器；看得到主機位址的人才連得上（同一個網路、虛擬區網，或主機已開放外網）。
## 最後 4 個字是通行碼，每次開房都重新抽，沒有它進不了房間。
## 預設連接埠：12 個字（XXXX-XXXX-XXXX）；其他連接埠：16 個字。內含檢查碼，打錯一個字通常會被發現。

const ALPHABET := "0123456789ABCDEFGHJKMNPQRSTVWXYZ"      # Crockford base32：沒有 I L O U
const DEFAULT_PORT := 24680
const PASS_LENGTH := 4
const MIX := 0x9E3779B1                                   # 乘上奇數（mod 2^32 可逆），相近的位址看起來就不會幾乎一樣


## 抽一組新的通行碼
static func new_pass() -> String:
	var s := ""
	for b in Crypto.new().generate_random_bytes(PASS_LENGTH):
		s += ALPHABET[b & 31]
	return s


static func is_pass(text: String) -> bool:
	return text.length() == PASS_LENGTH and _all_known(text)


static func encode(address: String, port: int, pass_code: String) -> String:
	var ip := _ip_to_int(address)
	if ip < 0 or port < 1 or port > 65535 or not is_pass(pass_code):
		return ""
	var m := (ip * MIX) & 0xFFFFFFFF
	if port == DEFAULT_PORT:
		return _group(_digits((m << 8) | _check(ip, port, pass_code, 0xFF), 8) + pass_code)
	return _group(_digits((m << 28) | (port << 12) | _check(ip, port, pass_code, 0xFFF), 12) + pass_code)


## 回傳 {"ip", "port", "pass"}；不是有效的房號就回傳空字典
static func decode(text: String) -> Dictionary:
	var s := normalize(text)
	if not s.length() in [12, 16] or not _all_known(s):
		return {}
	var pass_code := s.right(PASS_LENGTH)
	s = s.left(-PASS_LENGTH)
	var v := 0
	for ch in s:
		v = (v << 5) | ALPHABET.find(ch)
	var port := DEFAULT_PORT
	var m := 0
	var chk := 0
	var mask := 0xFF
	if s.length() == 8:
		m = v >> 8
		chk = v & 0xFF
	else:
		m = v >> 28
		port = (v >> 12) & 0xFFFF
		chk = v & 0xFFF
		mask = 0xFFF
	var ip := (m * _inverse()) & 0xFFFFFFFF
	if port < 1 or _check(ip, port, pass_code, mask) != chk:
		return {}
	return {"ip": "%d.%d.%d.%d" % [ip >> 24, (ip >> 16) & 255, (ip >> 8) & 255, ip & 255], "port": port, "pass": pass_code}


## 看起來像房號（長度與字元都對），不管檢查碼。8 個字是漏了通行碼，或舊版的房號
static func looks_like(text: String) -> bool:
	if text.contains(".") or text.contains(":"):
		return false
	var s := normalize(text)
	return s.length() in [8, 12, 16] and _all_known(s)


static func _all_known(s: String) -> bool:
	for ch in s:
		if ALPHABET.find(ch) < 0:
			return false
	return true


static func normalize(text: String) -> String:
	return text.strip_edges().to_upper().replace("-", "").replace(" ", "").replace("　", "").replace("O", "0").replace("I", "1").replace("L", "1")


static func _ip_to_int(a: String) -> int:
	var p := a.strip_edges().split(".")
	if p.size() != 4:
		return -1
	var v := 0
	for x in p:
		if not x.is_valid_int() or int(x) < 0 or int(x) > 255:
			return -1
		v = (v << 8) | int(x)
	return v


static func _digits(v: int, n: int) -> String:
	var s := ""
	for i in n:
		s = ALPHABET[v & 31] + s
		v >>= 5
	return s


static func _group(s: String) -> String:
	var out := PackedStringArray()
	for i in range(0, s.length(), 4):
		out.append(s.substr(i, 4))
	return "-".join(out)


static func _check(ip: int, port: int, pass_code: String, mask: int) -> int:
	var h := 0x811C9DC5
	for b in [ip >> 24, (ip >> 16) & 255, (ip >> 8) & 255, ip & 255, port >> 8, port & 255]:
		h = ((h ^ int(b)) * 0x01000193) & 0xFFFFFFFF
	for ch in pass_code:
		h = ((h ^ ALPHABET.find(ch)) * 0x01000193) & 0xFFFFFFFF
	return ((h >> 15) ^ h) & mask


## MIX 在 mod 2^32 的乘法反元素（牛頓法）
static func _inverse() -> int:
	var x := MIX
	for i in 5:
		x = (x * ((2 - MIX * x) & 0xFFFFFFFF)) & 0xFFFFFFFF
	return x
