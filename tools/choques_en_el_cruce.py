#!/usr/bin/env python3
"""Choques en el cruce de un ocho: los que van para un lado contra los que
vienen del otro. Lee registros de carreras (el .json que se descarga al
terminar, o el que guarda tools/bot_race.gd) y cuenta, en cada uno:

- choques entre las dos pasadas: un derrape que tira a uno de la otra pasada
  o un empujón entre dos de pasadas distintas, cerca del cruce;
- llegadas casi juntas: dos de pasadas distintas que llegan al cruce con
  menos de medio segundo de diferencia (de ahí salen los choques).

    python3 tools/choques_en_el_cruce.py registro-1.json registro-2.json ...

Para el antes y el después de un cambio, con carreras de bots (8 bots
Imposible; 8 vueltas en el Ocho, 14 en el asimétrico, la misma distancia):

    godot --headless --path . --fixed-fps 60 --script res://tools/bot_race.gd -- \\
        mapa=ocho_asimetrico vueltas=14 bots=8 nivel=4 semilla=1 salida=/tmp/asim1.json

Por qué hay choques: dos se cruzan si uno va adelante del otro justo lo que hay
de una pasada por el cruce a la otra. En el Ocho es media vuelta (unos 14 s) y
casi nunca quedan así: pasa cuando el pelotón se parte en dos grupos separados
por media vuelta (ver tests/suites/test_eights.gd).
"""
import bisect
import json
import math
import sys

RIDER_FIELDS = None
NEAR = 14.0  # m: "cerca del cruce"
BUMP_REACH = 4.0  # m: el empujón es con el más cercano, si está a menos de esto


def crossing(path):
    """El cruce de la pista consigo misma: (punto, pasada 1, pasada 2), las
    pasadas como parte de la vuelta (0..1). None si no se cruza."""
    n = len(path)
    acc = [0.0]
    for i in range(1, n + 1):
        acc.append(acc[-1] + math.dist(path[i - 1], path[i % n]))
    for i in range(n):
        for j in range(i + 2, n):
            if (j + 1) % n == i:
                continue
            (x1, y1), (x2, y2) = path[i], path[(i + 1) % n]
            (x3, y3), (x4, y4) = path[j], path[(j + 1) % n]
            den = (x1 - x2) * (y3 - y4) - (y1 - y2) * (x3 - x4)
            if abs(den) < 1e-9:
                continue
            t = ((x1 - x3) * (y3 - y4) - (y1 - y3) * (x3 - x4)) / den
            u = -((x1 - x2) * (y1 - y3) - (y1 - y2) * (x1 - x3)) / den
            if 0 <= t <= 1 and 0 <= u <= 1:
                p = (x1 + t * (x2 - x1), y1 + t * (y2 - y1))
                a = (acc[i] + t * (acc[i + 1] - acc[i])) / acc[n]
                b = (acc[j] + u * (acc[j + 1] - acc[j])) / acc[n]
                return p, a, b, acc[n]
    return None


def analyze(d):
    f = {k: i for i, k in enumerate(d["fields"]["rider"])}
    found = crossing(d["track"]["path"])
    if found is None:
        return None
    p, a, b, length = found
    samples = d["samples"]
    times = [s[0] for s in samples]
    laps = d["config"]["laps"]

    def row(t, i):
        k = min(bisect.bisect_left(times, t), len(times) - 1)
        return samples[k][1][i]

    def dist(r):
        return math.hypot(r[f["x"]] - p[0], r[f["z"]] - p[1])

    def side(r):
        frac = r[f["progress"]] % 1.0
        da = min(abs(frac - a), 1 - abs(frac - a))
        db = min(abs(frac - b), 1 - abs(frac - b))
        return "A" if da < db else "B"

    crashes = []
    for e in d["events"]:
        t, i, kind = e[0], e[1], e[2]
        if kind == "drift_hit":
            j = e[3]
            ri, rj = row(t, i), row(t, j)
            if dist(rj) < NEAR and side(ri) != side(rj):
                crashes.append((t, "derrape", i, j))
        elif kind == "bumped":
            ri = row(t, i)
            if dist(ri) >= NEAR:
                continue
            k = min(bisect.bisect_left(times, t), len(times) - 1)
            others = [(math.hypot(ri[f["x"]] - rj[f["x"]], ri[f["z"]] - rj[f["z"]]), j, rj)
                      for j, rj in enumerate(samples[k][1]) if j != i]
            if not others:
                continue
            dd, j, rj = min(others)
            if dd < BUMP_REACH and side(ri) != side(rj):
                crashes.append((t, "empujón", j, i))

    # Cuándo pasa cada uno por cada pasada del cruce.
    arrivals = {"A": [], "B": []}
    for i in range(len(d["racers"])):
        k = 1
        for name, frac in (("A", a), ("B", b)):
            for lap in range(laps):
                target = lap + frac
                for k in range(1, len(samples)):
                    p0 = samples[k - 1][1][i][f["progress"]]
                    p1 = samples[k][1][i][f["progress"]]
                    if p0 < target <= p1 and p1 - p0 < 0.05:
                        u = (target - p0) / (p1 - p0)
                        arrivals[name].append(samples[k - 1][0] + u * (samples[k][0] - samples[k - 1][0]))
                        break
    together = sum(1 for x in arrivals["A"] for y in arrivals["B"] if abs(x - y) < 0.5)
    duration = max(d["finish_times"].values()) if d["finish_times"] else times[-1]
    return {
        "map": d["track"].get("map", "?"), "length": length, "loop": min(b - a, 1 - (b - a)),
        "crashes": crashes, "together": together, "duration": duration,
    }


def main(paths):
    total = 0
    minutes = 0.0
    with_crashes = 0
    for path in paths:
        with open(path) as fh:
            res = analyze(json.load(fh))
        if res is None:
            print(f"{path}: la pista no se cruza")
            continue
        n = len(res["crashes"])
        total += n
        minutes += res["duration"] / 60.0
        with_crashes += 1 if n else 0
        print(f"{path}: {res['map']} (vuelta {res['length']:.0f} m, bucle chico {res['loop']:.2f}): "
              f"{n} choques en el cruce, {res['together']} llegadas casi juntas, {res['duration']:.0f} s")
        for t, kind, hitter, victim in res["crashes"]:
            print(f"    {t:6.1f} s  {kind}: {hitter} contra {victim}")
    if paths:
        print(f"TOTAL {len(paths)} carreras: {total} choques en el cruce ({total / len(paths):.1f} por carrera, "
              f"{total / max(minutes, 1e-9):.2f} por minuto), {with_crashes} carreras con choques")


if __name__ == "__main__":
    main(sys.argv[1:])
