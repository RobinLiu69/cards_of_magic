extends "res://scripts/ui/screens/screen_base.gd"
## 規則說明。

const SECTIONS := [
	["目標", "每位英雄有 20 點血量。血量歸零就淘汰，最後存活的英雄獲勝。可以 2～4 人對戰，各自為戰。"],
	["牌組", "剛好 20 張、同一個派系，搭配該派系的一位英雄。同名卡最多 2 張；兔子可以放 4 張，奧術能量不限張數，任務每種 1 張。"],
	["回合", "起手 3 張，每回合開始抽 2 張。手上的牌可以一直出，不用花費用。按「結束回合」（或空白鍵）換下一位。回合結束時手牌最多留 10 張。"],
	["召喚物", "每人場上最多 5 隻。召喚的那個回合不能攻擊，有「快攻」的例外。之後每回合每隻可以攻擊一次，各自選目標，可以直接打英雄。攻擊是單方面的，被打的一方不會反擊。"],
	["嘲諷", "攻擊某位玩家時，要先打他場上有嘲諷的單位（腳下有金色圓環）。"],
	["法術與裝置", "法術打出後立即生效。裝置會留在場上，點一下裝置就能使用，紫色數字是剩餘次數。"],
	["護盾與血量", "受到傷害時先扣護盾。「損失血量」和「血量降低」不看護盾，直接扣血。"],
	["瘟疫", "自己的回合抽牌後，如果身上有瘟疫，要選擇傳遞幾層給右邊的玩家。傳幾層，自己場上所有單位就損失幾點血量。身上有瘟疫時不能回血。畫面中央的綠色箭頭是傳遞方向。"],
	["獻祭", "邪靈術士把卡牌獻祭到獻祭區，全場獻祭的牌越多，小鬼、暗襲越強，冥王也才能動手。"],
	["操作", "點手牌出牌；點自己的召喚物再點目標攻擊；右鍵或 Esc 取消。綠色光圈是可以行動的單位，紅色是可以選的目標。滑鼠停在單位上會顯示卡牌內容。"],
]


func open(_args := {}) -> void:
	frame("規則說明")
	var v := section("")
	body.add_child(v.get_meta("panel"))
	var list := scroll_box(v, 14)
	for s in SECTIONS:
		var h := UiTheme.hbox(20)
		list.add_child(h)
		var t := UiTheme.label(s[0], 22, UiTheme.GOLD_BRIGHT, 800, true)
		t.custom_minimum_size = Vector2(150, 0)
		t.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		h.add_child(t)
		h.add_child(UiTheme.label(UiTheme.wrap_cjk(s[1], UiTheme.font(500), 19, 1180), 19, UiTheme.TEXT, 500))
	list.add_child(dim_label("完整規則與每張卡的判定寫在專案的 docs/rules.md。", 16))
