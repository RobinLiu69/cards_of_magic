# 魔法卡牌對戰（Cards of Magic）

用 Godot 4.8 製作的 3D 奇幻卡牌對戰遊戲，舞台是克魯德帝國的魔法學院。八個派系、15 位可出戰的英雄、145 張卡；召喚出來的怪物會真的站在決鬥場上打架，場地也會跟著元素、瘟疫和派系改變。整個遊戲長得像學院課本裡活過來的銅版插圖。

![兩人對戰](docs/images/duel.jpg)

- 故事模式：萊茵在魔法學院的三章故事，每一段都有 3D 場景，途中的四場對決可以親自打
- 1 對 1、三人混戰或 2 對 2：單人打電腦，或開房跟朋友連線（空位可以放電腦，房間裡可以換隊）
- 開局只有一副自選的入門牌組：其他卡牌靠拆課本抽，其他英雄到獨立的「角色召喚」抽，兩邊都有完整的 3D 演出
- 打完有本局戰績：總傷害、最強的一回合、擊倒、偷牌、散播瘟疫、吹牛成功等，每一欄最高的人標成金色
- 組牌組、用粉塵合成、圖鑑與英雄故事
- 卡牌內容見 [卡牌設計總表](docs/cards.md)，規則與每張卡的判定見 [規則](docs/rules.md)，畫風與素材製作見 [美術設定](docs/art_direction.md)

| 2 對 2 | 主選單 | 卡牌 |
| --- | --- | --- |
| ![2 對 2](docs/images/battle.jpg) | ![主選單](docs/images/menu.jpg) | ![卡牌](docs/images/cards.jpg) |

| 抽卡 | 跨頁插圖亮起 | 傳說卡登場 | 角色召喚 |
| --- | --- | --- | --- |
| ![抽卡](docs/images/packs.jpg) | ![跨頁插圖亮起](docs/images/pack_spread.jpg) | ![傳說卡登場](docs/images/pack_legendary.jpg) | ![角色召喚](docs/images/summon.jpg) |

| 隕落戰士 | 詐術術師對夢境行者 | 連線房間 |
| --- | --- | --- |
| ![隕落戰士](docs/images/fallen.jpg) | ![詐術術師對夢境行者](docs/images/trickster_dream.jpg) | ![連線房間](docs/images/lobby.jpg) |

| 故事模式 | 章節 | 劇情對戰 |
| --- | --- | --- |
| ![故事模式](docs/images/story.jpg) | ![章節](docs/images/story_chapters.jpg) | ![劇情對戰](docs/images/story_battle.jpg) |

## 執行

1. 下載 [Godot 4.8](https://godotengine.org/download)（一般版，不需要 .NET 版）。
2. 開啟 Godot，按「匯入」，選擇 `game/project.godot`。第一次匯入素材要等一下。
3. 按 F5 執行。

也可以用指令執行：

```bash
godot --path game
```

給朋友玩時，可以在 Godot 的「專案 → 匯出」直接匯出 Windows、Linux 或 macOS 版（第一次要先依提示下載匯出範本）。設定已經寫在 `game/export_presets.cfg`，輸出到 `export/`，匯出前要先建立對應的子資料夾。

## 連線對戰

一個人當主機，其他人連進來。預設使用 **UDP 24680**。

| 情況 | 做法 |
| --- | --- |
| 同一個 Wi-Fi 或區域網路 | 主機按「連線對戰 → 建立房間」。朋友打開「連線對戰」，在「附近的房間」按「加入這間」；沒看到房間時，改用主機畫面上的房號 |
| 不同網路 | 主機在房間按「開放外網」，請路由器自動轉發連接埠，成功後會多一組外網房號；路由器不支援時，手動轉發 UDP 24680，朋友輸入主機的外網位址與通行碼加入 |
| 沒辦法轉發連接埠 | 大家一起用 Tailscale、ZeroTier 等虛擬區網，再用虛擬區網的房號加入 |

房號就是主機的位址、連接埠與通行碼換成的短代碼（例如 `XXXX-XXXX-XXXX`），不需要任何伺服器。點房號可以複製，打錯字會提示。最後 4 個字是通行碼，每次開房都會重抽，所以每次都要給朋友新的房號。

- 每個人的遊戲版本與 `cards.json` 必須相同，否則主機會拒絕加入。
- 坐滿 4 人時，主機可以選「2 對 2」或「各自為戰」（1v1v1v1）。2 對 2 時同色的兩位一隊：主機按「當隊友」把人換到自己這隊；加入的人可以按「坐這裡」換到沒有真人的位子。
- 「附近的房間」使用 UDP 24676～24679 尋找同一個網路裡的主機；有些公用 Wi-Fi 會擋住，這時請用房號。
- 規則只在主機上執行，玩家只會收到自己看得到的資訊，收不到別人的手牌、盜竊區內容，也不會提前知道對方是不是在吹牛。
- 主機離開，對戰就結束。其他人斷線可以回來，見下面。
- Windows 第一次開房時，防火牆會詢問，要按「允許」。

### 斷線與重新連線

- 對戰中斷線，位子會留著，先由電腦代打，其他人不用等。場上只剩電腦在打的時候（其他真人都倒下了），會先等 45 秒。
- 網路斷掉時，遊戲會自己重新連線，試 90 秒。遊戲當掉或不小心關掉的話，重開之後在主選單按「回到對戰」。
- 回來之後會接著目前的場面打，手牌、血量、裝置和最近的紀錄都在；電腦代打時做的事不會倒回去。
- 只有原本那位玩家回得去，別人拿到房號也不能頂替。
- 對戰已經打完才回來的話，會直接進房間，那一場不計入戰績，也沒有金幣。
- 主機的遊戲關掉或當掉，那一場就救不回來。

### 安全

- 沒開房時，遊戲不會開任何連接埠。開房後只用 UDP 24680 與 24676～24679；「開放外網」只會請路由器轉發 24680，離開房間就收回。
- 轉發的期限是 1 小時，房間開著時會自動續期，遊戲當掉也會自己失效。少數路由器只支援永久轉發，畫面上會提醒。手動設定的轉發不玩時請自己關掉。
- 對戰開始時，主機會發給每位玩家一張只在那一場有效的憑證（隨機 128 位元），重新連線時靠它認人。憑證存在玩家自己電腦的 `rejoin.json`，對戰結束就刪掉。
- 沒有通行碼進不了房間；同一個位址錯 5 次會鎖 1 分鐘。連上後 6 秒內沒報到、或大量洗版的連線會被斷開。
- 「附近的房間」只回答同一個區網的人，也不接受從外網來的 IPv6 連線。
- 房號可以換算回主機的 IP 位址，請只給認識的人。連線內容沒有加密，聊天時不要輸入密碼。
- 用虛擬區網時，對方可能也連得到你電腦上其他開著的服務（例如檔案分享），請只跟信任的人用。

## 收集

新的存檔先從八個派系選一副入門牌組，拿到那 20 張卡、它的英雄和 1000 金幣。其他的都要抽：

| | 抽卡 | 角色召喚 |
| --- | --- | --- |
| 內容 | 每包 5 張卡。卡包只有一種，八個派系的卡都在裡面 | 15 位英雄 |
| 價格 | 100 金幣 | 一次 200、五次 1000 金幣 |
| 機率 | 普通 62%、稀有 26%、史詩 9%、傳說 3%；最後一張至少稀有 | 稀有 68%、史詩 25%、傳說 7% |
| 保底 | 沒有 | 5 次以內一定有新的角色，10 次以內一定有還沒有的傳說角色 |
| 重複 | 超過收藏上限的變成粉塵 | 變成粉塵（60／120／300） |

- 對戰贏了得 150 金幣，輸了得 60。粉塵可以在圖鑑裡合成卡牌。
- 舊存檔的卡牌、牌組和金幣都會保留；英雄留下入門牌組和自己牌組用到的，其他的要重新抽。
- 「設定」裡打開「自由組牌」就不看收藏，所有卡牌和英雄都能用。電腦對手、故事模式和連線檢查也不看收藏。
- 價格、機率、保底和英雄的稀有度都在 `game/data/game_config.json`。

## 操作

| 操作 | 效果 |
| --- | --- |
| 點手牌 | 出牌；需要目標時再點目標 |
| 點自己的召喚物，再點目標 | 攻擊 |
| 點裝置 | 使用裝置 |
| 右鍵、Esc | 取消選擇 |
| 空白鍵 | 結束回合 |
| 滑鼠停在卡牌或單位上 | 放大顯示卡牌 |
| F11 | 全螢幕 |

## 檔案

| 路徑 | 說明 |
| --- | --- |
| `game/data/cards.json` | 卡牌資料，遊戲與總表共用 |
| `game/data/game_config.json` | 稀有度、張數例外、入門牌組、抽卡與角色池的價格、機率、保底 |
| `game/data/story.json` | 故事模式的章節文字、劇情對戰的開場與目標 |
| `game/scripts/story/` | 故事模式的分鏡、3D 場景與文字框 |
| `game/scripts/core/` | 規則引擎、卡牌效果、電腦對手 |
| `game/scripts/net/` | 房間與連線 |
| `game/scripts/battle/` | 3D 戰場、怪物模型、法術特效、對戰介面 |
| `game/scripts/ui/` | 選單、組牌、抽卡、圖鑑 |
| `game/scripts/summon/` | 角色召喚與抽卡的 3D 舞台 |
| `game/tests/` | 自動測試 |
| `game/tools/` | 拍攝卡牌插圖的工具 |
| `docs/rules.md` | 規則與判定 |
| `docs/balance.md` | 平衡調整：每派的玩法與連招、改了什麼、原因與前後數據 |
| `docs/cards.md` | 卡牌總表，由腳本產生 |
| `docs/art_direction.md` | 畫風、色彩與素材重製方法 |
| `docs/networking.md` | 連線的做法、訊息格式、安全規則與測試，給之後改程式的人（或 Claude）看 |
| `scripts/build_docs.py` | 檢查卡牌資料並重新產生總表 |
| `scripts/build_models.py`、`scripts/modelkit/` | 產生 3D 模型 |
| `scripts/build_textures.py`、`scripts/ui_textures.py` | 產生貼圖、介面與卡框 |
| `scripts/build_audio.py` | 合成音效與配樂（各音效的音量在 `game/scripts/audio/sfx.gd` 的 `TRIM` 調整） |
| `scripts/build_fonts.py` | 產生只含遊戲用字的中文字型 |

## 修改卡牌

編輯 `game/data/cards.json` 後執行：

```bash
python3 scripts/build_docs.py
```

資料有誤（例如 id 重複、召喚物缺少數值）時，腳本會列出問題且不產生總表。

- 數值（血量、攻擊力）改了就會生效。
- 法術和特殊能力的效果寫在 `game/scripts/core/effects.gd`，只改卡面文字不會改變效果。
- 用到新的中文字時，要用 `scripts/build_fonts.py` 重新產生字型，否則那個字會改用系統字型顯示。用法寫在腳本開頭。

### 資料格式

| 欄位 | 說明 |
| --- | --- |
| `id` | 英文代號，不可重複 |
| `name` | 卡牌名稱 |
| `faction` | 所屬派系的 `id`；英雄若尚無派系則為 `null` |
| `type` | `summon` 召喚物、`spell` 法術、`quest` 任務、`device` 裝置 |
| `element` | 元素法師卡牌的元素：`fire`、`water`、`wood`、`wind`、`earth` |
| `health`、`attack` | 召喚物的血量與攻擊力（原稿寫法為「血量/攻擊力」） |
| `text` | 卡牌效果 |
| `stages` | 任務的各階段條件 `condition` 與獎勵 `reward` |
| `ability`、`lore` | 英雄的能力與背景故事 |

## 測試

電腦對電腦模擬多場對戰，檢查規則引擎有沒有錯誤：

```bash
godot --headless --path game -s tests/sim_test.gd
```

列出八個派系的入門牌組兩兩對戰的勝率（看平衡），或替一個派系自動找更好的入門牌組：

```bash
godot --headless --path game -s tests/matrix_test.gd
godot --headless --path game -s tests/deck_tune.gd -- arcane 60
```

逐格檢查攻擊、法術與站位的動畫有沒有穿過別人的身體，或陷進地板（`--what` 可用 `attack`、`spell`、`still`；加 `--why` 會列出每一處的位置）。聖劍這類會劈進目標的招式，檢查的是身上有沒有發光的切口：

```bash
godot --headless --fixed-fps 40 --path game tests/clip_test.tscn -- --players=2 --what=attack
```

檢查每張卡的規則、房號與「附近的房間」：

```bash
godot --headless --path game -s tests/rules_test.gd
godot --headless --path game -s tests/room_test.gd
```

讓程式用滑鼠自己打完一場，檢查每個目標都點得到：

```bash
godot --headless --path game --fixed-fps 12 tests/click_test.tscn -- --hero=sadin --opponents=1 --speed=6
```

在任何時候投降都要馬上結束，而且其他人能繼續打（後面兩個數字是場數與亂數種子）：

```bash
godot --headless --path game -s tests/concede_test.gd -- 250 1
```

檢查存檔、入門牌組、卡包與角色池的機率和保底，或讓程式用滑鼠走一遍抽卡與角色召喚：

```bash
godot --headless --path game tests/profile_test.tscn
godot --headless --path game --fixed-fps 12 tests/gacha_ui_test.tscn -- --faction=dream
```

檢查故事資料與每一場劇情對戰，或讓程式用滑鼠把一章從頭點到尾（`--chapter` 從 0 起算）：

```bash
godot --headless --path game -s tests/story_test.gd
godot --headless --path game --fixed-fps 15 tests/story_ui_test.tscn -- --chapter=0 --speed=8 --wait=0.1
```

在同一台電腦測試連線，先開主機：

```bash
godot --headless --path game tests/net_test.tscn -- --role=host --humans=1 --ai=1
```

再開另一個終端機加入（加上 `--via=nearby` 或 `--via=code` 會改從「附近的房間」或用房號加入）：

```bash
godot --headless --path game tests/net_test.tscn -- --role=client --name=小明
```

測試重新連線：主機加上 `--wait_back=1`（有人斷線時停下來等），客戶端加上 `--drop_at=5`，會在第 5 個詢問時斷線再自己接回來。`--quit_at=5` 則是直接關掉，之後用 `--back=1` 再開一次，就會用存下來的憑證回去。

## 素材授權

字型取自霞鶩文楷 TC（LXGW WenKai TC）與仙人掌明體（Cactus Classical Serif），皆為 SIL Open Font License，授權全文在 `game/assets/fonts/`。模型、貼圖、卡牌插圖、特效、音效與配樂都由本專案的程式產生。
