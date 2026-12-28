# 連線功能：怎麼做的、怎麼改

給之後接手的 Claude。內容對照 `main` 的程式寫成；程式和這份文件不一致時以程式為準，並順手修正這裡。玩家看的說明在 `README.md` 的「連線對戰」。

目錄：[總覽](#總覽)、[一局的流程](#一局的流程)、[訊息](#訊息)、[誰看得到什麼](#誰看得到什麼)、[找到對方](#找到對方)、[門禁與安全](#門禁與安全)、[斷線與回來](#斷線與回來)、[常見的修改](#常見的修改)、[踩過的坑](#踩過的坑)、[測試](#測試)、[從零重做的順序](#從零重做的順序)、[做不到的事](#做不到的事)

## 總覽

一個玩家當主機，其他人直接連進來，沒有任何伺服器。Godot 4.8 內建的 ENet（UDP）加 RPC，全部用 `reliable`。

核心決定只有一個：**規則引擎只在主機上跑**。客戶端不算規則，只做兩件事：播放主機送來的事件、回答主機問的問題。因此不會有兩邊算出不同結果的問題，別人的手牌也根本不會送到你的電腦。

```
主機                                                      客戶端
engine.gd ──ask(seat, req)──► 控制器 LocalController ──► 自己的畫面
    │                          RemoteController ──_h_request──► Net.request ──► battle_view
    │                          ai.gd                                               │
    │  ◄──────────sanitize(req, ans)◄──────────── _c_answer ◄── Net.answer ◄───────┘
    └──flushed(batch)──► match.gd ──filter_batch(每個座位)──_h_events──► Net.events ──► battle_view
```

| 檔案 | 工作 |
| --- | --- |
| `game/scripts/net/network.gd` | 自動載入單例 `Net`：開房、加入、席位、全部 RPC、重新連線、UPnP |
| `game/scripts/net/remote_controller.gd` | 主機上代表一位遠端玩家：送題目、等回答、斷線時交給電腦 |
| `game/scripts/net/guard.gd` | 門禁：報到期限、通行碼錯誤次數、訊息量、位址判斷。只記帳，不碰網路 |
| `game/scripts/net/room_code.gd` | 房號：位址＋連接埠＋通行碼 ⇄ 短代碼 |
| `game/scripts/net/discovery.gd` | 「附近的房間」：UDP 廣播 |
| `game/scripts/core/match.gd` | 一場對戰：建引擎、每個座位配一個控制器、把事件過濾後分送。單機和主機共用 |
| `game/scripts/core/engine.gd` | 規則引擎。跟連線有關的是 `ask`、`sanitize`、`is_legal`、`concede`、`snapshot`、`filter_batch` |
| `game/scripts/ui/screens/online_screen.gd` | 加入畫面與房間畫面 |
| `game/scripts/ui/main.gd` | 接 `Net` 的訊號，切換到對戰、房間、「正在重新連上」視窗 |
| `game/scripts/battle/battle_view.gd` | `push_events`、`push_request`、`_answer`。不知道自己是單機、主機還是客戶端 |

控制器只有一個約定：`decide(E, req)`，可以 `await`，回傳答案。引擎不知道對面是人、電腦還是網路。單機、連線、電腦代打、測試都靠這一點共用同一套程式。

## 一局的流程

1. `Net.host()`：開 ENet 伺服器，抽通行碼，席位是 `[主機, open, closed, closed]`，開始回應附近的人。
2. `Net.join()`：連過去，10 秒內要成功。連上後 `_on_connected` 立刻送 `_c_hello`（協定版本、資料雜湊、名字、通行碼、憑證、牌組）。
3. 主機的 `_c_hello` 依序檢查：版本 → 這個位址有沒有被鎖 → 通行碼 →（對戰中）憑證 → 有沒有空位。不合就 `_h_rejected`。
4. 房間裡每次有變動，主機用 `_h_lobby` 把整份公開席位重送一次，不送差異。
5. `Net.start_match()`：把席位轉成座位清單交給 `match.gd`，每位客戶端發一張憑證，送 `_h_start`。
6. 引擎每次 `flush()` 或 `sync()` 送出一批事件；每次 `ask()` 會先 `sync()` 再發問，所以玩家看到題目時場面一定是最新的。
7. 回答帶著題號 `req["id"]`。`RemoteController.receive` 只收目前這一題的號碼，其餘丟掉。
8. 引擎用 `sanitize()` 檢查答案；不合法就換成預設答案（行動 → 結束回合，目標 → 第一個或取消）。
9. 分出勝負後 `_on_match_ended`：憑證作廢，玩家變回未準備，沒回來的人位子開放。大家按「返回房間」後可以再打一場。

兩種座位編號不要混用：**房間席位**（0～3，含空的與關閉的）和**對戰座位**（只數有參加的）。對照在 `match_seat_of_peer`（peer → 對戰座位）與 `_room_seat`（對戰座位 → 房間席位）。主機兩邊都是 0。

## 訊息

客戶端 → 主機（`@rpc("any_peer", "call_remote", "reliable")`，參數不寫型別，進來自己檢查）：

| RPC | 內容 | 何時有效 |
| --- | --- | --- |
| `_c_hello` | 版本、雜湊、`{name, pass, ticket}`、牌組 | 每條連線只有一次 |
| `_c_deck` | 牌組 | 房間裡 |
| `_c_ready` | bool | 房間裡 |
| `_c_move` | 想換到的席位 | 房間裡，只能換到空位或電腦的位子 |
| `_c_chat` | 文字，最多 200 字 | 坐在席位上 |
| `_c_answer` | 題號、答案 | 對戰中 |
| `_c_concede` | 無 | 對戰中 |

主機 → 客戶端（`@rpc("authority", …)`）：

| RPC | 內容 |
| --- | --- |
| `_h_lobby` | 公開席位（`_public_seats()` 拿掉 `deck` 與 `peer`）、你的席位、是否分隊 |
| `_h_start` | 對戰資訊（你的座位、每個人的名字、英雄、隊伍）、憑證 |
| `_h_events` | 過濾過的事件批次 |
| `_h_request` | 一道題目 |
| `_h_chat` | 誰、文字 |
| `_h_rejected` | 原因、`over`（要回去的那場已經沒了，不用再試） |
| `_h_bye` | 主機要關房了 |

題目的 `kind`：`action`、`unit`、`player`、`option`、`number`、`cards`、`distribute`、`claim`、`yesno`、`rps`。

版本檢查：`data_hash()` 是 `cards.json` 的卡牌、英雄與 `PROTOCOL` 的 MD5。雙方不同就不能一起玩，所以 `main` 與 `balance` 分支的玩家互相連不上，這是正常的。牌組張數的規則寫在程式裡（`deck_rules.gd`、`card_db.gd`），不在雜湊裡，合不合規則以主機的檢查為準。

## 誰看得到什麼

過濾集中在 `engine.gd` 的 `filter_batch(batch, viewer)`，每個座位各過濾一次。隊友之間也看不到對方的手牌。

| 寫法 | 結果 |
| --- | --- |
| 事件加 `"private": true` 與 `"seat"` | 其他人收到同一則事件，但沒有 `cards` |
| 事件加 `"see": [座位…]` | 名單外的人收到同一則事件，但沒有 `card` 與 `uid` |
| `{"t": "sync"}` | 換成 `snapshot(viewer)`；只有自己的 `hand` 與 `stolen` 有內容，別人只有張數 |
| 其他 | 原樣送給所有人 |

- `note()` 的文字會送給所有人，不能寫出沒公開的牌名。
- 題目只送給被問的人，所以 `prompt` 可以寫他自己的秘密。
- 吹牛時，`bluff` 事件只有宣稱的牌（`claim`）；真正的牌（`real`）等翻牌的事件才送。

## 找到對方

**房號**（`room_code.gd`）：IPv4 位址乘上一個奇數打散，加檢查碼，用 Crockford base32 編碼，最後接 4 個字的通行碼。預設連接埠 24680 是 12 個字，其他連接埠 16 個字。它只是位址的另一種寫法，不需要伺服器，也**不是加密**，拿到房號就能算回 IP。

**附近的房間**（`discovery.gd`）：找的人每 1.5 秒對 UDP 24676～24679 廣播一句話，主機回一小段 JSON（房名、人數、連接埠、通行碼、資料雜湊）。主機只回答同一個區網的位址。回來的 JSON 當作不可信的資料，每個欄位都經過 `_clean`。5 秒沒回應就從清單拿掉。`search(self)` 要帶自己的畫面：換畫面時新舊兩個會短暫並存，舊的離開不能把新的搜尋關掉。

**開放外網**（`open_upnp`）：在執行緒裡請路由器轉發 UDP，期限 1 小時，每 25 分鐘續一次，關房時收回。路由器只肯給永久轉發時會在畫面上提醒。問到的外網位址如果是私有網段，表示外面還有一層網路，外網的人連不進來，畫面會建議改用虛擬區網。

## 門禁與安全

加任何新東西之前，先確定這幾條還成立：

1. **每個客戶端 RPC 第一行都經過 `_sender()`**。它負責訊息量限制，並回傳寄件人；回傳 0 就直接結束。
2. **身分只從寄件人的 peer id 推出來**（`_seat_of_peer`、`match_seat_of_peer`），不接受訊息裡自己寫的座位。
3. **參數不寫型別，自己用 `typeof` 檢查**，再把數字限制在合理範圍、把文字截短。
4. **客戶端只能提出選擇，不能提出結果**。答案一律過 `sanitize` 與 `is_legal`。
5. **牌組在主機上重新整理並驗證**（`_apply_deck` → `DeckRules.validate`）。只查規則，不查收藏。
6. **秘密在主機過濾**，不要送過去再叫畫面藏起來。
7. 不開放 `allow_object_decoding`（Godot 預設就是關的）。

| 規則 | 數值 |
| --- | --- |
| 連上後多久要報到 | 6 秒 |
| 同一個位址還沒報到的連線 | 4 個；全部最多 16 個，再多就先請走等最久的 |
| 通行碼或憑證錯幾次會鎖 | 5 次，鎖 60 秒 |
| 訊息量 | 每秒 100 則，短時間最多 300 則；超量累積 300 則就斷線 |
| 聊天 | 每秒 1 則，短時間最多 6 則 |
| ENet 連線上限 | 32（座位只有 4 個，多的留給還沒報到的連線） |

其他：`server_relay` 關掉，玩家之間不能互傳；不收公網來的 IPv6；沒開房時不監聽固定的連接埠，找房間只用一個臨時的 UDP 埠。連線內容沒有加密。

`_c_answer` 與 `_c_concede` 用 `_sender(true)`：只計數、不丟掉。回答被丟掉的話，主機會永遠等下去。

## 斷線與回來

判定斷線：ENet 最快 5 秒、最慢 12 秒（`LINK_TIMEOUT`）。

**主機這邊**

- `_on_peer_disconnected` → `match_node.peer_dropped` → `RemoteController.drop()`。席位標成 `away`，不清掉。
- 之後的題目由電腦回答，正在等的那一題也是。場上沒有別的真人時先等 45 秒（`HOLD`），不然電腦會一口氣把整場打完。
- 憑證是每場、每人一組的隨機 128 位元，只有本人收過。有通行碼、沒有憑證的人不能頂替。
- 帶著對的憑證報到 → `_welcome_back`：換成新的 peer id，重送 `_h_start`，再由 `match.catch_up` 補上最近 40 行紀錄、整個場面，以及還沒回答的那一題。
- 舊連線可能還沒被發現斷掉。這時直接接手，並把舊的那條請走。

**客戶端這邊**

- `_link_lost`：對戰中就進入 `returning`，每次最多等 5 秒，隔 1.5 秒再試，總共 90 秒；玩家自己按「回到對戰」則試 15 秒。
- 憑證存在 `user://rejoin.json`，所以遊戲關掉重開也能回去，保留 2 小時。收到 `game_over`、`_h_bye`（對戰中）、`over` 的拒絕，或回來時發現已經打完，就刪掉。
- 回來是開一個**全新的** `battle_view`，不修補舊的。場面全部來自 `snapshot`，所以新增的狀態只要放進 `snapshot`，重新連線就會跟著正確。
- 對戰已經打完才回來：主機當成一般的加入，直接進房間。

**主機離開**：`leave()` 先送 `_h_bye`，把連線留在 `_closing` 再多活 0.3 秒，讓道別送得出去。主機一走，這場就結束，沒有換主機。

**投降**：`engine.concede()` 立刻生效，用 `release()` 放掉正在等的題目；晚到的回答因為題號不符會被略過。

## 常見的修改

**改 RPC 的名稱、參數、數量，或事件、題目的格式**：`PROTOCOL` 加 1，改完兩邊都要更新才能一起玩。只改主機上的規則（引擎內部），格式沒變就不用加。改 `cards.json` 會讓雜湊自動改變。

**新增客戶端 RPC**：照 `_c_ready` 的樣子寫。`_sender()` → 找座位 → 檢查時機（`in_match`）→ 檢查型別與範圍 → 動作 → `_broadcast_lobby()`。再到 `net_test.gd` 的 `_fuzz_lobby` 加一行亂資料。

**新增一種題目**：四個地方都要加。

1. `engine.gd` 的 `sanitize`：不合法時的預設答案
2. `ai.gd` 的 `decide`：斷線時由它代答，缺了會回傳 `null`
3. `battle_view.gd` 的 `_show_request`
4. `battle_view.gd` 的 `_auto_answer`：連線測試靠它自動打

連線的部分不用改。`balance` 分支另外還有 `tests/planner.gd`。

**新增有秘密的牌或效果**：事件用 `private` 或 `see`，狀態只在 `snapshot` 的 `if p.seat == viewer` 裡加，`note()` 不寫牌名。再到 `net_test.gd` 的 `_check_secret` 加上檢查，跑一場確認每個人的 `leaks=0`。

**新增會改變玩法的房間設定**：照 `duo` 做。主機改、`_broadcast_lobby` 一起送、`start_match` 傳給 `match.gd`，需要記住的話存進 `Profile.set_setting`。

## 踩過的坑

- **兩邊的 RPC 清單不同時，訊息會跑到錯的函式。** Godot 按名稱排序替 RPC 編號，多一個 RPC 後面的號碼就全部錯開。用小專案實測過：客戶端多一個 RPC，主機送的「拒絕」就跑進別的函式。所以跨版本加入不一定看得到「版本不同」，可能是 10 秒後的「連線逾時」。「附近的房間」不走 RPC，那裡的「版本不同」是準的。
- **先送 `_h_start`，引擎才能開跑。** `match.start()` 用 `_run.call_deferred()` 啟動引擎，就是為了讓第一批事件排在 `_h_start` 後面。
- **關掉連線之前送的訊息會不見。** 道別要等 0.3 秒（`GOODBYE`），拒絕要等 0.6 秒（`_drop_later`）才真的斷線。
- **每個 `await` 都要有人放手。** 引擎停在 `await ctl.decide()`，中止或投降時沒有呼叫 `release()`，協程就一直懸著。新的控制器如果會等人，就要有 `release()`。
- **新舊兩個 `battle_view` 會短暫並存。** `main.gd` 的 `_close_battle` 先斷開 `Net` 的訊號再刪掉舊的，否則舊畫面會把事件吃掉。
- **對戰中 `seats[i]["peer"]` 會變成 -1。** 送訊息前要確認對方在 `multiplayer.get_peers()` 裡；`_broadcast_lobby`、`send_events` 都有檢查。
- **畫面跟不上事件是正常的。** 事件在 `battle_view` 排隊播放，題目也排在同一個佇列，所以題目不會比前面的動畫早出現。不要為了趕進度跳過 `sync`。
- **同一台電腦開兩個遊戲會共用 `user://`。** 憑證檔可能是另一個程式的，`forget_match` 刪除前會比對內容。

## 測試

下面的指令從專案根目錄執行。連線測試會走完整個主程式：房間 → 對戰 → 結算。

```bash
godot --headless --path game -s tests/room_test.gd
```

`room_test` 檢查房號、附近的房間與門禁，約 10 秒，最後一行是 `ROOM TEST OK`。

`net_test` 要開好幾個程式，一個當主機，其他當客戶端。每個程式給不同的 `XDG_DATA_HOME`（Linux），憑證檔才不會互相蓋掉：

```bash
XDG_DATA_HOME=$(mktemp -d) godot --headless --path game tests/net_test.tscn -- --role=host --port=24999 --humans=1 --ai=1 --max=60
```

```bash
XDG_DATA_HOME=$(mktemp -d) godot --headless --path game tests/net_test.tscn -- --role=client --port=24999 --name=小明 --max=60
```

`--humans` 是客戶端的數量，不含主機；數字和實際開的客戶端不同，主機會一直等到逾時。結束碼：0 正常、2 逾時、3 客戶端意外被斷線。每個程式正常結束時，最後一行都有 `leaks=`，必須是 0。同時跑好幾組時用不同的 `--port`。

| 情境 | 主機加上 | 客戶端加上 | 預期 |
| --- | --- | --- | --- |
| 2 對 2、換隊 | `--humans=2 --ai=1` | 第一位 `--sit=2`，第二位 `--delay=2` | 三個都 0；`--faction=5` 會用到偷牌與吹牛 |
| 四人各自為戰 | `--humans=1 --ai=2 --ffa=1` | | 都是 0 |
| 亂送資料 | | `--fuzz=1` | 都是 0，主機沒有 `SCRIPT ERROR` |
| 通行碼不對 | | `--pass=AAAA --expect_closed=1` | 客戶端 0；主機沒人加入，逾時 2 |
| 版本不同 | | `--badhello=1 --expect_closed=1` | 同上 |
| 斷線自動接回 | `--wait_back=1` | `--drop_at=5` | 都是 0，看到「斷線了」「重新連上了」 |
| 主機還沒發現就先回來 | `--wait_back=1` | `--drop_at=5 --silent=1` | 都是 0 |
| 關掉重開 | `--wait_back=1` | 先 `--quit_at=5`，再用**同一個** `XDG_DATA_HOME` 跑 `--back=1` | 都是 0 |
| 假憑證 | `--wait_back=1` | 第一位 `--quit_at=5` 之後，另一位 `--steal=abc --expect_closed=1` | 「那場對戰已經結束了」，再讓第一位 `--back=1` 回來 |
| 主機中途離開 | `--leave_at=4` | `--expect_closed=1` | 都是 0，客戶端看到「主機離開了」 |
| 別人在想的時候投降 | `--hold=6` | `--concede=1` | 都是 0 |
| 用房號、附近的房間 | | `--via=code`、`--via=nearby` | 都是 0；`nearby` 會按第一個能加入的房間，這時不要同時開別的主機 |

改到規則或投降時，另外跑 `tests/rules_test.gd` 與 `tests/concede_test.gd`，指令在 `README.md`。

到目前為止都是在同一台電腦上開多個程式測的。真的跨網際網路、各家路由器的 UPnP、Windows 與 macOS 的防火牆，都要請使用者實際試，不要說已經測過。

## 從零重做的順序

要在別的遊戲做同樣的連線，照這個順序，每一步都能單獨驗證：

1. **規則引擎跟畫面分開**：對外只有「事件批次」和「發問、等答案」。先用電腦對電腦在無畫面下跑完整場。
2. **控制器介面** `decide(E, req)`：先做電腦，再做本機玩家。答案一律過 `sanitize`。這時單機就能玩了。
3. **每個座位各自的畫面資料**：`snapshot(viewer)` 與 `filter_batch`。還沒有網路就先做，之後才不會漏。
4. **房間**：開房、加入、席位、準備、版本檢查。同一台電腦開兩個程式測。
5. **遠端控制器**：把第 2 步的 `decide` 換成送題目、等回答。做到這裡就能連線對戰。
6. **斷線交給電腦**，再做**憑證與回來**。第 3 步做得完整，回來就只是重送一次 `snapshot`。
7. **找到對方**：房號 → 附近的房間 → UPnP。
8. **門禁**：通行碼、報到期限、訊息量。開放外網之前一定要有。
9. 每一步都在 `net_test` 加一個情境。

可以直接搬走的檔案：`room_code.gd`、`guard.gd` 沒有相依；`discovery.gd` 只用到前兩個，記得換掉 `ASK` 與 `TAG` 的字串和連接埠。`network.gd` 依賴 `CardDB`、`Profile`、`DeckRules` 與 `match.gd`，搬過去要換掉牌組與席位的部分。

適合回合制或節奏慢的遊戲。需要即時動作的遊戲不適用：這裡沒有預測、插值或補償延遲。

## 做不到的事

- 主機離開或當掉，那場就沒了，沒有換主機。
- 沒有中繼伺服器，也沒有打洞。路由器不能轉發時，只能用虛擬區網。
- 主機的電腦上有完整的對戰資料，擋不住主機自己改程式作弊。
- 沒有觀戰者加入，最多 4 人。
- 沒有加密。
