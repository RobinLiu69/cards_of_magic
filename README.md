# cards_of_magic

卡牌遊戲的設計資料，目前收錄五個派系：元素法師、邪靈術士、聖光法師、奧術學者、污毒派系。

完整卡表請看 [卡牌設計總表](docs/cards.md)。

## 檔案

| 路徑 | 說明 |
| --- | --- |
| `game/data/cards.json` | 卡牌資料（派系、英雄、卡牌），遊戲與總表共用，修改卡牌請改這裡 |
| `docs/cards.md` | 卡牌設計總表，由腳本產生 |
| `scripts/build_docs.py` | 檢查卡牌資料並重新產生總表 |

## 修改卡牌

編輯 `game/data/cards.json` 後執行：

```bash
python3 scripts/build_docs.py
```

資料有誤（例如 id 重複、召喚物缺少數值）時，腳本會列出問題且不產生總表。

## 資料格式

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
