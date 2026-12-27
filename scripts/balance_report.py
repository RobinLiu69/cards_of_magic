#!/usr/bin/env python3
"""整理 game/tests/balance_lab.gd 的輸出：勝率表、平均勝率、先手優勢、回合數、每張牌打出後的勝率。

用法：python3 scripts/balance_report.py 結果1.txt 結果2.txt … [--cards] [--names 甲,乙]
"""
import collections
import json
import sys


def load(paths):
    out = []
    for p in paths:
        for line in open(p, encoding="utf8", errors="replace"):
            if line.startswith("{"):
                out.append(json.loads(line))
    return out


def main():
    args = sys.argv[1:]
    want_cards = "--cards" in args
    paths = [a for a in args if not a.startswith("--")]
    games = load(paths)
    names = []
    for g in games:
        for k in (g["a"], g["b"]):
            if k not in names:
                names.append(k)
    win = collections.Counter()
    cnt = collections.Counter()
    turns = collections.Counter()
    for g in games:
        for me, foe, seat in ((g["a"], g["b"], 0), (g["b"], g["a"], 1)):
            if me == foe and seat == 1:
                continue
            cnt[me, foe] += 1
            win[me, foe] += g["w"] == seat
            turns[me, foe] += g["turns"]
    w = max(len(n) for n in names) + 1
    print(" " * w + " ".join(f"{n[:9]:>9}" for n in names) + "      平均  一面倒")
    for a in names:
        row, vals = "", []
        for b in names:
            if not cnt[a, b]:
                row += "        · "
                continue
            p = 100 * win[a, b] / cnt[a, b]
            if a != b:
                vals.append(p)
            row += f"{p:4.0f}({turns[a, b] / cnt[a, b]:3.0f}) "
        avg = sum(vals) / len(vals) if vals else 0
        print(f"{a:<{w}}{row}  {avg:5.1f}   {sum(v <= 20 or v >= 80 for v in vals)}")
    seen = [g for g in games if g["a"] != g["b"]]
    first = sum(g["w"] == g["first"] for g in games if g["w"] >= 0)
    done = sum(g["w"] >= 0 for g in games)
    pairs = {frozenset(k) for k in cnt if k[0] != k[1]}
    lop = [k for k in pairs if (lambda v: v <= 20 or v >= 80)((lambda t: 100 * win[t[0], t[1]] / cnt[t[0], t[1]])(tuple(k)))]
    print(f"局數 {len(games)}　先手勝率 {100 * first / max(done, 1):.1f}%　平均回合 {sum(g['turns'] for g in games) / len(games):.1f}"
          f"　打到上限 {sum(g['cap'] for g in games)}　一面倒的組合 {len(lop)}/{len(pairs)}　每局 {sum(g['ms'] for g in games) / len(games):.0f}ms")
    if want_cards:
        for f in names:
            tot = [0, 0]
            card = collections.defaultdict(lambda: [0, 0, 0])
            for g in seen:
                for seat, k in ((0, g["a"]), (1, g["b"])):
                    if k != f:
                        continue
                    won = g["w"] == seat
                    tot[0] += 1
                    tot[1] += won
                    for c, n in g["played"][seat].items():
                        card[c][0] += 1
                        card[c][1] += won
                        card[c][2] += n
            base = 100 * tot[1] / max(tot[0], 1)
            items = sorted(card.items(), key=lambda kv: -kv[1][1] / kv[1][0])
            print(f"\n{f}（{base:.0f}%）：打出過這張牌的對局勝率（相對平均）／每局打出張數")
            print("  " + "、".join(f"{c} {100 * v[1] / v[0] - base:+.0f}/{v[2] / tot[0]:.1f}" for c, v in items if v[0] >= tot[0] * 0.05))


if __name__ == "__main__":
    main()
