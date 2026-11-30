#!/usr/bin/env python3
"""Análisis de muchas carreras (registros de tools/sim_batch.sh, o descargados).

    python3 tools/sim_report.py <carpeta o archivos...> [--json resumen.json] [--tactica]

Mira, sobre todo, el rebufo y el final de la carrera:
- quién iba primero a 300/200/100/50 m de la meta y cuántas veces ganó;
- cuando ganó el que venía atrás: cuándo y con cuánto rebufo pasó;
- cada vez que alguien entra en una estela: a qué distancia del dueño, cuánto
  rebufo junta, si lo pasa en los 5 s siguientes y si el otro lo tira con un
  derrape;
- con bifurcaciones: por qué caminos fue cada uno en cada vuelta.
Necesita registros con los campos "slip", "wake_of" y "route".
"""
import gzip
import json
import math
import os
import statistics as st
import sys
from collections import Counter, defaultdict

STEP = 0.1


def load(path):
    op = gzip.open if path.endswith(".gz") else open
    with op(path, "rt") as f:
        return json.load(f)


def track_len(d):
    p = d["track"]["path"]
    return sum(math.dist(p[i], p[(i + 1) % len(p)]) for i in range(len(p)))


def files_from(args):
    out = []
    for a in args:
        if os.path.isdir(a):
            out += sorted(os.path.join(a, f) for f in os.listdir(a) if f.endswith((".json", ".json.gz")))
        else:
            out.append(a)
    return out


def analyze(path):
    d = load(path)
    fields = d["fields"]["rider"]
    if "slip" not in fields:
        return None
    I = {k: i for i, k in enumerate(fields)}
    S = d["samples"]
    n = len(d["racers"])
    laps = d["config"]["laps"]
    L = track_len(d)
    ft = {int(k): v for k, v in d["finish_times"].items()}
    if len(ft) < n:
        return None  # cortada
    order = sorted(ft, key=ft.get)
    race = {
        "file": os.path.basename(path), "map": d["track"].get("map"), "L": L,
        "times": [ft[k] for k in range(n)], "winner": order[0], "order": order,
        "margin": ft[order[1]] - ft[order[0]],
    }
    prog = lambda row, k: row[k][I["progress"]]
    total = laps * L
    # Líder a X m de la meta.
    race["leader_at"] = {}
    for X in (500, 300, 200, 100, 50, 20):
        for t, rows, *_ in S:
            best = max(range(n), key=lambda q: prog(rows, q))
            if prog(rows, best) * L >= total - X:
                race["leader_at"][X] = best
                break
    # Adelantamientos (sin contar al que estaba caído), con la distancia a la meta.
    passes = []
    for j in range(1, len(S)):
        a, b = S[j - 1][1], S[j][1]
        for k in range(n):
            for o in range(n):
                if k == o:
                    continue
                if prog(a, k) < prog(a, o) and prog(b, k) >= prog(b, o) and prog(b, o) < laps and prog(b, k) > 0.05:
                    passes.append({
                        "t": S[j][0], "k": k, "o": o, "slip": b[k][I["slip"]],
                        "o_fallen": b[o][I["state"]] == 3, "o_air": b[o][I["grounded"]] == 0,
                        "to_finish": total - prog(b, k) * L,
                    })
    race["passes"] = passes
    # Pasadas por la estela de otro.
    hits = [(e[0], e[1], e[3]) for e in d["events"] if e[2] == "drift_hit"]
    eps = []
    for k in range(n):
        cur = None
        for j, (t, rows, *_) in enumerate(S):
            if prog(rows, k) >= laps:
                break
            src = rows[k][I["wake_of"]]
            if src >= 0:
                if cur and cur["src"] == src and t - cur["end"] <= 0.35:
                    cur["end"] = t
                    cur["j1"] = j
                    cur["max_slip"] = max(cur["max_slip"], rows[k][I["slip"]])
                    continue
                if cur:
                    eps.append(cur)
                cur = {"k": k, "src": src, "start": t, "end": t, "j0": j, "j1": j,
                       "gap0": (prog(rows, src) - prog(rows, k)) * L, "max_slip": rows[k][I["slip"]]}
        if cur:
            eps.append(cur)
    for e in eps:
        rows = S[e["j1"]][1]
        e["gap1"] = (prog(rows, e["src"]) - prog(rows, e["k"])) * L
        e["slip1"] = rows[e["k"]][I["slip"]]
        later = [S[j][1] for j in range(e["j1"], min(e["j1"] + 50, len(S)))]
        e["passed5"] = e["gap1"] > 0 and any(prog(r, e["k"]) > prog(r, e["src"]) for r in later)
        e["hit"] = any(h[1] == e["src"] and h[2] == e["k"] and e["start"] - 0.5 <= h[0] <= e["end"] + 3 for h in hits)
        e["to_finish"] = total - prog(rows, e["k"]) * L
    race["episodes"] = eps
    # Por corredor: tiempo con rebufo, en el aire, ahorro.
    per = []
    for k in range(n):
        tt = air = wake = slip_t = saved = 0.0
        for t, rows, *_ in S:
            r = rows[k]
            if prog(rows, k) >= laps:
                break
            tt += STEP
            air += STEP if r[I["grounded"]] == 0 else 0
            wake += STEP if r[I["wake_of"]] >= 0 else 0
            slip_t += STEP if r[I["slip"]] > 0 else 0
            saved += STEP * (1 - 1 / (1 + 0.5 * r[I["slip"]]))
        per.append({"t": tt, "air": air, "wake": wake, "slip": slip_t, "saved": saved,
                    "hits_received": sum(1 for h in hits if h[2] == k)})
    race["per"] = per
    # Caminos (con bifurcaciones): secuencia por vuelta, sin tramos cortos.
    if d["track"].get("map") == "amazonas" or any(r[I["route"]] for _, rows, *_ in S[:50] for r in rows):
        routes = []
        for k in range(n):
            by_lap = []
            for lap in range(laps):
                seq = [rows[k][I["route"]] for _, rows, *_ in S if lap <= prog(rows, k) < lap + 1]
                comp = []
                for c in seq:
                    if comp and comp[-1][0] == c:
                        comp[-1][1] += 1
                    else:
                        comp.append([c, 1])
                comp = [c for c, cnt in comp if cnt >= 3]
                clean = []
                for c in comp:
                    if not clean or clean[-1] != c:
                        clean.append(c)
                by_lap.append(clean)
            routes.append(by_lap)
        race["routes"] = routes
    return race


COLORS = ["gris", "rojo", "verde", "azul", "naranja", "violeta", "turquesa", "marron"]


def pct(a, b):
    return "%d/%d (%.0f%%)" % (a, b, 100.0 * a / b) if b else "0/0"


def report(races, tactic=False):
    if tactic:
        # En cada carrera, el bot (semilla / 2) % 4 usó los ajustes (sim_batch.sh con AJUSTES).
        wins = places = 0
        for r in races:
            seed = int(r["file"].split("_s")[1].split(".")[0])
            k = (seed // 2) % 4
            wins += r["winner"] == k
            places += r["order"].index(k) + 1
        print("TÁCTICA: el bot con los ajustes ganó %s (sin ventaja sería 25%%); puesto medio %.2f (sin ventaja 2.50)" % (
            pct(wins, len(races)), places / max(len(races), 1)))
    print("Carreras completas: %d (%s)" % (len(races), dict(Counter(r["map"] for r in races))))
    for m in sorted(set(r["map"] for r in races)):
        rr = [r for r in races if r["map"] == m]
        wins = [min(r["times"]) for r in rr]
        print("  %s: ganador %.1f s de mediana (%.1f a %.1f); margen 1ro-2do mediana %.2f s" % (
            m, st.median(wins), min(wins), max(wins), st.median([r["margin"] for r in rr])))
    print("\nFINAL: ¿gana el que iba primero a X m de la meta?")
    for X in (500, 300, 200, 100, 50, 20):
        rows = [r for r in races if X in r["leader_at"]]
        ok = sum(1 for r in rows if r["leader_at"][X] == r["winner"])
        print("  %3d m: %s" % (X, pct(ok, len(rows))))
    print("\nGANAR DE ATRÁS (el que no iba primero a 300 m): la pasada que le dio el primer puesto")
    late = []
    for r in races:
        if r["leader_at"].get(300) == r["winner"]:
            continue
        p = [p for p in r["passes"] if p["k"] == r["winner"] and p["to_finish"] <= 300 and not p["o_fallen"]]
        if p:
            late.append(p[-1])
            # Rebufo en los 300 m previos del ganador detrás de ese rival.
    if late:
        print("  n=%d  a cuántos m de la meta: mediana %.0f  | rebufo al pasar: mediana %.2f, con >=0.5: %s" % (
            len(late), st.median([p["to_finish"] for p in late]), st.median([p["slip"] for p in late]),
            pct(sum(p["slip"] >= 0.5 for p in late), len(late))))
    for lo, hi in ((0, 50), (50, 100), (100, 200), (200, 300)):
        sub = [p for p in late if lo <= p["to_finish"] < hi]
        print("    pasada a %d-%d m: %d" % (lo, hi, len(sub)))
    eps = [e for r in races for e in r["episodes"]]
    print("\nESTELA: %d pasadas por la estela de otro" % len(eps))
    if eps:
        dur = [e["end"] - e["start"] + STEP for e in eps]
        print("  duración mediana %.1f s (p90 %.1f, máx %.1f)" % (st.median(dur), sorted(dur)[int(0.9 * len(dur))], max(dur)))
        g0 = [e["gap0"] for e in eps]
        print("  distancia al dueño al entrar: mediana %.0f m" % st.median(g0))
        hist = Counter(min(int(max(g, 0) // 5) * 5, 45) for g in g0)
        print("   ", " ".join("%d-%dm:%d" % (k, k + 5, v) for k, v in sorted(hist.items())))
        print("  lo tira con un derrape: %s" % pct(sum(e["hit"] for e in eps), len(eps)))
        for lo, hi in ((0, 0.3), (0.3, 0.6), (0.6, 0.9), (0.9, 1.01)):
            sub = [e for e in eps if lo <= e["slip1"] < hi and e["gap1"] > 0]
            print("  rebufo al salir %.1f-%.1f: lo pasa en 5 s %s; derrape %s" % (
                lo, min(hi, 1.0), pct(sum(e["passed5"] for e in sub), len(sub)), pct(sum(e["hit"] for e in sub), len(sub))))
        for lo, hi in ((0, 8), (8, 12), (12, 20), (20, 30), (30, 50)):
            sub = [e for e in eps if lo <= e["gap1"] < hi]
            print("  distancia al salir %d-%d m: lo pasa %s; derrape %s" % (
                lo, hi, pct(sum(e["passed5"] for e in sub), len(sub)), pct(sum(e["hit"] for e in sub), len(sub))))
    print("\nPOR CORREDOR (promedio por carrera)")
    per = [p for r in races for p in r["per"]]
    if per:
        T = sum(p["t"] for p in per)
        print("  en el aire %.0f%%  en estela %.0f%%  con rebufo %.0f%%  ahorro por rebufo %.1f%% del tiempo; derrapes recibidos %.1f por carrera" % (
            100 * sum(p["air"] for p in per) / T, 100 * sum(p["wake"] for p in per) / T,
            100 * sum(p["slip"] for p in per) / T, 100 * sum(p["saved"] for p in per) / T,
            sum(p["hits_received"] for p in per) / len(per)))
    rr = [r for r in races if "routes" in r]
    if rr:
        print("\nCAMINOS (Amazonas): vueltas más usadas")
        c = Counter(" > ".join(COLORS[x] for x in lap) for r in rr for bot in r["routes"] for lap in bot)
        for k, v in c.most_common(8):
            print("  %3d  %s" % (v, k))


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    out = None
    if "--json" in sys.argv:
        out = sys.argv[sys.argv.index("--json") + 1]
        args = [a for a in args if a != out]
    races = [r for r in (analyze(f) for f in files_from(args)) if r]
    report(races, "--tactica" in sys.argv)
    if out:
        with open(out, "w") as f:
            json.dump(races, f)


if __name__ == "__main__":
    main()
