extends "res://scripts/ui/screens/screen_base.gd"
## 連線對戰：開房、加入與房間。

const HOWTO := "同一個 Wi-Fi 或區域網路：主機把畫面上的位址告訴朋友就能加入。\n不同網路：主機的路由器要轉發 UDP 連接埠（可以試試房間裡的「開放外網」），或大家一起使用 Tailscale、ZeroTier 等虛擬區網，再用虛擬區網的位址加入。"

var seats_box: VBoxContainer
var chat_box: RichTextLabel
var chat_edit: LineEdit
var status_label: Label
var action_btn: Button
var address_label: Label
var upnp_btn: Button
static var chat_history: Array = []


func open(args := {}) -> void:
	if not Net.lobby_changed.is_connected(_on_lobby_changed):
		Net.lobby_changed.connect(_on_lobby_changed)
		Net.joined.connect(_on_joined)
		Net.chat_received.connect(_on_chat)
	if Net.active() and Net.my_seat >= 0:
		_build_lobby()
	else:
		_build_connect(str(args.get("error", "")))


func go_back() -> void:
	if Net.active():
		main.confirm("要離開房間嗎？" if Net.my_seat >= 0 else "要取消連線嗎？", func():
			Net.leave()
			chat_history.clear()
			main.show_screen("menu"))
	else:
		main.show_screen("menu")


# ---------------------------------------------------------------- 開房與加入

func _build_connect(error := "") -> void:
	frame("連線對戰")
	var h := UiTheme.hbox(20)
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(h)
	var left := section("我的牌組")
	h.add_child(left.get_meta("panel"))
	deck_picker(left, _update_connect_state)
	var right := UiTheme.vbox(16)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(right)

	var host := section("開房", false)
	right.add_child(host.get_meta("panel"))
	host.add_child(dim_label("由你的電腦當主機，朋友連到你這裡。空的席位可以放電腦。"))
	var hr := UiTheme.hbox(12)
	host.add_child(hr)
	hr.add_child(_field_label("連接埠"))
	var port_edit := _line(str(int(Profile.setting("port", Net.DEFAULT_PORT))), 110)
	hr.add_child(port_edit)
	var host_btn := UiTheme.button("建立房間", 22, 200, 52)
	hr.add_child(host_btn)
	host_btn.pressed.connect(func():
		var p := _parse_port(port_edit.text)
		if p < 0:
			_set_status("連接埠要介於 1024～65535", UiTheme.DANGER)
			return
		Profile.set_setting("port", p)
		chat_history.clear()
		var err: String = Net.host(p, Profile.player_name(), Profile.selected_deck())
		if err != "":
			_set_status(err, UiTheme.DANGER)
		else:
			_build_lobby())

	var join := section("加入房間", false)
	right.add_child(join.get_meta("panel"))
	var jr := UiTheme.hbox(12)
	join.add_child(jr)
	jr.add_child(_field_label("主機位址"))
	var ip_edit := _line(str(Profile.setting("last_ip", "127.0.0.1")), 240)
	ip_edit.placeholder_text = "例如 192.168.1.23"
	jr.add_child(ip_edit)
	jr.add_child(_field_label("連接埠"))
	var jport := _line(str(int(Profile.setting("join_port", Net.DEFAULT_PORT))), 110)
	jr.add_child(jport)
	var join_btn := UiTheme.button("加入", 22, 200, 52)
	join.add_child(join_btn)
	var do_join := func():
		var p := _parse_port(jport.text)
		if p < 0:
			_set_status("連接埠要介於 1024～65535", UiTheme.DANGER)
			return
		if ip_edit.text.strip_edges() == "":
			_set_status("請輸入主機位址", UiTheme.DANGER)
			return
		Profile.set_setting("last_ip", ip_edit.text.strip_edges())
		Profile.set_setting("join_port", p)
		chat_history.clear()
		var err: String = Net.join(ip_edit.text, p, Profile.player_name(), Profile.selected_deck())
		if err != "":
			_set_status(err, UiTheme.DANGER)
		else:
			join_btn.disabled = true
			host_btn.disabled = true
			_set_status("正在連線到 %s…" % ip_edit.text.strip_edges(), UiTheme.TEXT)
	join_btn.pressed.connect(do_join)
	ip_edit.text_submitted.connect(func(_t): do_join.call())
	status_label = UiTheme.label("", 19, UiTheme.DANGER, 600)
	right.add_child(status_label)
	var tips := section("怎麼連", false)
	right.add_child(tips.get_meta("panel"))
	tips.add_child(dim_label(HOWTO, 16, 680))
	set_meta("host_btn", host_btn)
	set_meta("join_btn", join_btn)
	_update_connect_state()
	if error != "":
		_set_status(error, UiTheme.DANGER)


func _update_connect_state() -> void:
	if Net.active() and Net.my_seat >= 0:
		Net.set_deck(Profile.selected_deck())
		return
	var err := selected_deck_error()
	for k in ["host_btn", "join_btn"]:
		if has_meta(k) and is_instance_valid(get_meta(k)):
			(get_meta(k) as Button).disabled = err != ""
	_set_status("" if err == "" else "選擇的牌組不能出戰：%s" % err, UiTheme.DANGER)


func _set_status(text: String, color: Color) -> void:
	if status_label != null and is_instance_valid(status_label):
		status_label.text = text
		status_label.add_theme_color_override("font_color", color)


func _field_label(t: String) -> Label:
	var l := UiTheme.label(t, 19, UiTheme.TEXT, 600)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


func _line(text: String, w: float) -> LineEdit:
	var e := LineEdit.new()
	e.text = text
	e.custom_minimum_size = Vector2(w, 46)
	return e


func _parse_port(t: String) -> int:
	if not t.strip_edges().is_valid_int():
		return -1
	var p := int(t.strip_edges())
	return p if p >= 1024 and p <= 65535 else -1


# ---------------------------------------------------------------- 房間

func _on_joined() -> void:
	Sfx.play("quest")
	_build_lobby()


func _on_lobby_changed() -> void:
	if seats_box != null and is_instance_valid(seats_box) and Net.my_seat >= 0:
		_fill_seats()


func _build_lobby() -> void:
	frame("對戰房間")
	var h := UiTheme.hbox(20)
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(h)
	var left := UiTheme.vbox(14)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.35
	h.add_child(left)
	if Net.is_host():
		var addr := section("把位址告訴朋友", false)
		left.add_child(addr.get_meta("panel"))
		var row := UiTheme.hbox(12)
		addr.add_child(row)
		address_label = UiTheme.label("", 20, UiTheme.TEXT, 700)
		address_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(address_label)
		upnp_btn = UiTheme.button("開放外網", 17, 120, 42)
		upnp_btn.tooltip_text = "請路由器用 UPnP 自動轉發連接埠，讓不同網路的朋友加入"
		upnp_btn.pressed.connect(Net.open_upnp)
		row.add_child(upnp_btn)
	var seats_sec := section("席位")
	left.add_child(seats_sec.get_meta("panel"))
	seats_box = UiTheme.vbox(10)
	seats_sec.add_child(seats_box)
	status_label = UiTheme.label("", 18, UiTheme.TEXT_DIM, 600)
	left.add_child(status_label)
	action_btn = UiTheme.button("", 26, 0, 66)
	action_btn.pressed.connect(_on_action)
	left.add_child(action_btn)

	var right := UiTheme.vbox(14)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(right)
	var ds := section("我的牌組")
	right.add_child(ds.get_meta("panel"))
	deck_picker(ds, _update_connect_state)
	var cs := section("聊天")
	right.add_child(cs.get_meta("panel"))
	chat_box = RichTextLabel.new()
	chat_box.bbcode_enabled = false
	chat_box.scroll_following = true
	chat_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cs.add_child(chat_box)
	for line in chat_history:
		chat_box.add_text(line + "\n")
	chat_edit = _line("", 0)
	chat_edit.placeholder_text = "輸入訊息後按 Enter"
	chat_edit.max_length = 200
	chat_edit.keep_editing_on_text_submit = true
	chat_edit.text_submitted.connect(func(t):
		Net.send_chat(t)
		chat_edit.clear())
	cs.add_child(chat_edit)
	Net.set_deck(Profile.selected_deck())
	_fill_seats()


func _fill_seats() -> void:
	for c in seats_box.get_children():
		c.queue_free()
	for i in Net.seats.size():
		seats_box.add_child(_seat_row(i, Net.seats[i]))
	if address_label != null and is_instance_valid(address_label):
		var ips: Array = Net.lan_addresses()
		var text := "位址：%s　連接埠：%d" % ["　或　".join(ips) if not ips.is_empty() else "（找不到區網位址）", Net.port]
		if Net.upnp_status != "":
			text += "\n" + Net.upnp_status
		address_label.text = text
		upnp_btn.disabled = Net.upnp_status != ""
	if Net.is_host():
		var why: String = Net.start_blocker()
		action_btn.text = "開始對戰"
		action_btn.disabled = why != ""
		_set_status(why, UiTheme.TEXT_DIM)
	else:
		var me: Dictionary = Net.seats[Net.my_seat] if Net.my_seat < Net.seats.size() else {}
		var err := str(me.get("error", ""))
		action_btn.text = "取消準備" if me.get("ready", false) else "準備"
		action_btn.disabled = err != ""
		_set_status(err if err != "" else ("等待主機開始對戰…" if me.get("ready", false) else "選好牌組後按「準備」"), UiTheme.DANGER if err != "" else UiTheme.TEXT_DIM)


func _seat_row(i: int, s: Dictionary) -> Control:
	var kind := str(s["kind"])
	var occupied := kind in ["host", "human", "ai"]
	var p := PanelContainer.new()
	var mine: bool = i == Net.my_seat
	p.add_theme_stylebox_override("panel", UiTheme.box(Color(0.12, 0.09, 0.2, 0.95) if occupied else Color(0.06, 0.05, 0.09, 0.8),
		UiTheme.GOLD_BRIGHT if mine else UiTheme.GOLD.darkened(0.45), 3 if mine else 2, 10))
	p.custom_minimum_size = Vector2(0, 84)
	var h := UiTheme.hbox(12)
	p.add_child(h)
	var hid := str(s.get("hero", ""))
	if kind in ["host", "human"] and CardDB.heroes.has(hid):
		var pv = PortraitView.new()
		h.add_child(pv.setup(hid, Vector2(100, 64)))
	var v := UiTheme.vbox(2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	match kind:
		"host", "human":
			v.add_child(UiTheme.label("%s%s%s" % [s["name"], "（主機）" if kind == "host" else "", "（你）" if mine else ""], 21, UiTheme.TEXT, 700))
			v.add_child(UiTheme.label("%s　%s" % [CardDB.faction_name(str(s.get("faction", ""))), CardDB.hero_name(hid)], 16, CardDB.faction_color(str(s.get("faction", ""))).lerp(Color.WHITE, 0.35), 600))
			var ok := str(s.get("error", "")) == ""
			var st := UiTheme.label("已準備" if s.get("ready", false) and ok else ("牌組不合規則" if not ok else "未準備"), 18, UiTheme.GOOD if s.get("ready", false) and ok else UiTheme.TEXT_DIM, 700)
			h.add_child(st)
			if Net.is_host() and kind == "human":
				var kick := UiTheme.button("請出", 16, 70, 40)
				kick.pressed.connect(func(): Net.set_seat_kind(i, "open"))
				h.add_child(kick)
		"ai":
			v.add_child(UiTheme.label(str(s["name"]), 21, UiTheme.TEXT, 700))
			if Net.is_host():
				var row := UiTheme.hbox(8)
				v.add_child(row)
				var fo := OptionButton.new()
				fo.focus_mode = Control.FOCUS_NONE
				fo.add_theme_font_size_override("font_size", 16)
				fo.add_item("隨機派系")
				for f in CardDB.faction_ids:
					fo.add_item(CardDB.faction_name(f))
				fo.selected = maxi(CardDB.faction_ids.find(str(s["ai_faction"])) + 1, 0)
				fo.item_selected.connect(func(k): Net.set_ai(i, "" if k == 0 else CardDB.faction_ids[k - 1], int(s["ai_level"])))
				row.add_child(fo)
				var lo := OptionButton.new()
				lo.focus_mode = Control.FOCUS_NONE
				lo.add_theme_font_size_override("font_size", 16)
				lo.add_item("簡單")
				lo.add_item("普通")
				lo.selected = clampi(int(s["ai_level"]), 0, 1)
				lo.item_selected.connect(func(k): Net.set_ai(i, str(s["ai_faction"]), k))
				row.add_child(lo)
			else:
				v.add_child(dim_label("%s　%s" % [CardDB.faction_name(str(s["ai_faction"])) if str(s["ai_faction"]) != "" else "隨機派系", "簡單" if int(s["ai_level"]) == 0 else "普通"]))
		"open":
			v.add_child(UiTheme.label("等待玩家加入…", 20, UiTheme.TEXT_DIM, 600))
		_:
			v.add_child(UiTheme.label("關閉", 20, UiTheme.TEXT_DIM.darkened(0.3), 600))
	if Net.is_host() and i > 0 and kind != "human":
		var names := {"open": "開放", "ai": "電腦", "closed": "關閉"}
		for k in names:
			var b := UiTheme.button(names[k], 16, 64, 40)
			b.disabled = k == kind
			var target: String = k
			b.pressed.connect(func(): Net.set_seat_kind(i, target))
			h.add_child(b)
	return p


func _on_action() -> void:
	if Net.is_host():
		var err: String = Net.start_match()
		if err != "":
			_set_status(err, UiTheme.DANGER)
	else:
		var me: Dictionary = Net.seats[Net.my_seat]
		Net.set_ready(not me.get("ready", false))


func _on_chat(who: String, text: String) -> void:
	var line := "%s：%s" % [who, text]
	chat_history.append(line)
	if chat_history.size() > 100:
		chat_history.pop_front()
	if chat_box != null and is_instance_valid(chat_box):
		chat_box.add_text(line + "\n")
		Sfx.play("ui_hover", -4.0, 1.4)
