#!/usr/bin/env python3
"""檢查 game/data/cards.json，並依其內容產生 docs/cards.md。

用法：python3 scripts/build_docs.py
"""

import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA_PATH = ROOT / "game" / "data" / "cards.json"
DOC_PATH = ROOT / "docs" / "cards.md"

TYPE_ORDER = ["summon", "spell", "quest", "device"]


def is_text(value):
    return isinstance(value, str) and value.strip() != ""


def is_stat(value):
    return isinstance(value, int) and not isinstance(value, bool) and value >= 0


def validate(data):
    errors = []
    types = data.get("types", {})
    elements = data.get("elements", {})
    faction_ids = set()
    seen_ids = set()

    def check_id(item, label):
        item_id = item.get("id")
        if not is_text(item_id):
            errors.append(f"{label}：缺少 id")
        elif item_id in seen_ids:
            errors.append(f"{label}：id「{item_id}」重複")
        else:
            seen_ids.add(item_id)

    if set(types) != set(TYPE_ORDER):
        errors.append(f"types 必須剛好是 {', '.join(TYPE_ORDER)}")

    for faction in data.get("factions", []):
        label = f"派系「{faction.get('name')}」"
        check_id(faction, label)
        faction_ids.add(faction.get("id"))
        if not is_text(faction.get("name")):
            errors.append(f"{label}：缺少 name")
        for mechanic in faction.get("mechanics", []):
            if not is_text(mechanic.get("name")) or not mechanic.get("rules"):
                errors.append(f"{label}：機制需要 name 與 rules")

    for hero in data.get("heroes", []):
        label = f"英雄「{hero.get('name')}」"
        check_id(hero, label)
        if not is_text(hero.get("name")):
            errors.append(f"{label}：缺少 name")
        if not isinstance(hero.get("lore"), str):      # 還沒寫故事的英雄留空字串
            errors.append(f"{label}：缺少 lore")
        faction = hero.get("faction")
        if faction is None:
            continue
        if faction not in faction_ids:
            errors.append(f"{label}：未知的派系「{faction}」")
        if not is_text(hero.get("ability")):
            errors.append(f"{label}：缺少 ability")

    for card in data.get("cards", []):
        label = f"卡牌「{card.get('name')}」"
        check_id(card, label)
        if not is_text(card.get("name")):
            errors.append(f"{label}：缺少 name")
        if card.get("faction") not in faction_ids:
            errors.append(f"{label}：未知的派系「{card.get('faction')}」")
        card_type = card.get("type")
        if card_type not in types:
            errors.append(f"{label}：未知的類型「{card_type}」")
        if not is_text(card.get("text")):
            errors.append(f"{label}：缺少 text")
        if "element" in card and card["element"] not in elements:
            errors.append(f"{label}：未知的元素「{card['element']}」")
        has_stats = "health" in card or "attack" in card
        if card_type == "summon":
            if not (is_stat(card.get("health")) and is_stat(card.get("attack"))):
                errors.append(f"{label}：召喚物需要非負整數的 health 與 attack")
        elif has_stats:
            errors.append(f"{label}：只有召喚物可以有 health 與 attack")
        stages = card.get("stages")
        if card_type == "quest":
            if not stages or not all(
                isinstance(s, dict) and is_text(s.get("condition")) and is_text(s.get("reward"))
                for s in stages
            ):
                errors.append(f"{label}：任務需要 stages（condition 與 reward）")
        elif stages is not None:
            errors.append(f"{label}：只有任務可以有 stages")

    return errors


def cell(text):
    return text.replace("|", "\\|")


def card_table(cards, elements):
    with_element = any("element" in card for card in cards)
    with_stats = cards[0]["type"] == "summon"
    headers = ["名稱"]
    aligns = ["---"]
    if with_element:
        headers.append("元素")
        aligns.append(":-:")
    if with_stats:
        headers += ["血量", "攻擊"]
        aligns += [":-:", ":-:"]
    headers.append("效果")
    aligns.append("---")

    lines = ["| " + " | ".join(headers) + " |", "| " + " | ".join(aligns) + " |"]
    for card in cards:
        row = [card["name"]]
        if with_element:
            row.append(elements.get(card.get("element"), "—"))
        if with_stats:
            row += [str(card["health"]), str(card["attack"])]
        row.append(card["text"])
        lines.append("| " + " | ".join(cell(value) for value in row) + " |")
    return lines


def quest_section(cards):
    lines = []
    for card in cards:
        lines += [f"#### {card['name']}", "", card["text"], ""]
        for number, stage in enumerate(card["stages"], start=1):
            lines.append(f"{number}. {stage['condition']}：{stage['reward']}")
        lines.append("")
    return lines


def hero_section(hero, level):
    lines = [f"{'#' * level} {hero['name']}", ""]
    if hero.get("ability"):
        lines += [f"**能力**：{hero['ability']}", ""]
    if hero["lore"].strip():
        lines += [f"> {hero['lore']}", ""]
    return lines


def render(data):
    types = data["types"]
    elements = data["elements"]
    factions = data["factions"]
    heroes = data["heroes"]
    cards = data["cards"]

    def cards_of(faction_id, card_type):
        return [c for c in cards if c["faction"] == faction_id and c["type"] == card_type]

    lines = [
        "<!-- 此檔案由 scripts/build_docs.py 依 game/data/cards.json 產生，請勿直接編輯。 -->",
        "",
        "# 卡牌設計總表",
        "",
        "- 召喚物數值格式為（血量/攻擊力），例如火精靈（2/3）為 2 點血量、3 點攻擊力。",
        "- 卡牌類型：" + "、".join(types[t] for t in TYPE_ORDER) + "。",
        "",
        "## 派系一覽",
        "",
        "| 派系 | 英雄 | " + " | ".join(types[t] for t in TYPE_ORDER) + " |",
        "| --- | --- | " + " | ".join(":-:" for _ in TYPE_ORDER) + " |",
    ]
    for faction in factions:
        names = "、".join(h["name"] for h in heroes if h.get("faction") == faction["id"])
        counts = [str(len(cards_of(faction["id"], t))) for t in TYPE_ORDER]
        link = f"[{faction['name']}](#{faction['name']})"
        lines.append(f"| {link} | {names} | " + " | ".join(counts) + " |")
    lines.append("")

    for faction in factions:
        lines += [f"## {faction['name']}", "", "### 英雄", ""]
        for hero in heroes:
            if hero.get("faction") == faction["id"]:
                lines += hero_section(hero, 4)
        for mechanic in faction.get("mechanics", []):
            lines += [f"### 派系機制：{mechanic['name']}", ""]
            lines += [f"- {rule}" for rule in mechanic["rules"]]
            lines.append("")
        for card_type in TYPE_ORDER:
            group = cards_of(faction["id"], card_type)
            if not group:
                continue
            lines += [f"### {types[card_type]}", ""]
            if card_type == "quest":
                lines += quest_section(group)
            else:
                lines += card_table(group, elements)
                lines.append("")

    orphans = [h for h in heroes if h.get("faction") is None]
    if orphans:
        lines += ["## 其他英雄", "", "以下英雄目前只有背景故事，所屬派系與卡牌待補。", ""]
        for hero in orphans:
            lines += hero_section(hero, 3)

    return "\n".join(lines).rstrip("\n") + "\n"


def main():
    data = json.loads(DATA_PATH.read_text(encoding="utf-8"))
    errors = validate(data)
    if errors:
        print("game/data/cards.json 有問題：", file=sys.stderr)
        for error in errors:
            print(f"- {error}", file=sys.stderr)
        return 1

    DOC_PATH.parent.mkdir(parents=True, exist_ok=True)
    DOC_PATH.write_text(render(data), encoding="utf-8")
    print(
        f"已產生 {DOC_PATH.relative_to(ROOT)}："
        f"{len(data['factions'])} 個派系、{len(data['heroes'])} 名英雄、{len(data['cards'])} 張卡牌"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
