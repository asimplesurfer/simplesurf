"""Los peinados (cada uno arma su pelo con un Builder). Ver tools/models/hair.py."""
import math
import os
import sys

import bpy  # noqa: F401 (trae mathutils)
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hairlib as H  # noqa: E402

OUT = os.path.join(H.HERE, "out")
SKULL = H.Skull(os.path.join(H.REF, "skull_0.obj"))


def smooth01(x):
    x = min(max(x, 0.0), 1.0)
    return x * x * (3 - 2 * x)


def lerp(a, b, t):
    return a + (b - a) * t


def slerp_dirs(a, b, t):
    a, b = a.normalized(), b.normalized()
    om = math.acos(max(-1.0, min(1.0, a.dot(b))))
    if om < 1e-4:
        return a
    return (a * math.sin((1 - t) * om) + b * math.sin(t * om)) / math.sin(om)


def over_head(bld, az0, el0, az1, el1, off0, off1, n=5):
    """Camino sobre el cráneo de (az0, el0) a (az1, el1) por el arco más
    corto, a una distancia de la piel que va de off0 a off1."""
    a, b = H.sph(az0, el0), H.sph(az1, el1)
    pts = []
    for i in range(n):
        t = i / (n - 1)
        d = slerp_dirs(a, b, t)
        p, nrm = bld.skull.point(d)
        off = lerp(off0, off1, smooth01(t))
        pts.append(p + d.lerp(nrm, 0.5).normalized() * off)
    return pts


def hang(start, out_dir, length, flare=0.04, tuck=0.03, wave=0.0, wave_len=0.35, phase=0.0, n=6,
         sway=None):
    """Cae desde `start`: baja `length`, se abre `flare` hacia afuera a mitad
    de camino y mete la punta `tuck` hacia adentro. `wave`: ondas (amplitud)
    hacia afuera/adentro."""
    out_dir = Vector((out_dir.x, 0.0, out_dir.z)).normalized()
    side = Vector((0, 1, 0)).cross(out_dir).normalized()
    pts = []
    for i in range(1, n + 1):
        s = i / n
        y = -length * s
        o = flare * math.sin(min(s, 1.0) * math.pi * 0.75) - tuck * smooth01((s - 0.6) / 0.4)
        o += wave * math.sin(2 * math.pi * (length * s) / wave_len + phase) * smooth01(s / 0.25)
        p = start + Vector((0, y, 0)) + out_dir * o
        if sway:
            p += side * sway(s)
        pts.append(p)
    return pts


def taper(full, root=0.35, tip=0.35, root_w=0.4, tip_w=0.0):
    """Ancho por el largo: crece desde la raíz y se afina hasta la punta."""
    def f(t):
        a = lerp(root_w, 1.0, smooth01(t / root)) if root > 0 else 1.0
        b = lerp(tip_w, 1.0, smooth01((1.0 - t) / tip)) if tip > 0 else 1.0
        return full * a * b
    return f


def hairline_long(az):
    """Borde del pelo: frente a 42°, sienes ~18°, nuca bien abajo."""
    a = abs(((az + 180) % 360) - 180)  # 0 cara ... 180 nuca
    if a < 30:
        return lerp(44, 36, a / 30)
    if a < 70:
        return lerp(36, 4, (a - 30) / 40)
    return lerp(4, -40, smooth01((a - 70) / 110))


# ------------------------------------------------------------------ estilos

SKULLS = {h: H.Skull(os.path.join(H.REF, "skull_%d.obj" % h)) for h in (0, 4, 5, 6, 7)}


def clear_of_face(points, need, out_dir=None, iters=12, skulls=None):
    """Empuja hacia afuera los puntos que quedan a menos de `need` de alguna
    forma de cabeza (así el pelo pasa por afuera de la cara, no por adentro).
    `skulls`: las cabezas a esquivar (todas si no se dice)."""
    skulls = list(SKULLS.values()) if skulls is None else skulls
    res = []
    for p in points:
        q = Vector(p)
        for _ in range(iters):
            worst = min(sk.inside(q) for sk in skulls)
            if worst >= need:
                break
            d = out_dir if out_dir is not None else H.outward(q)
            d = Vector((d.x, 0.0, d.z)).normalized() if q.y < 0.05 else d
            q = q + d * (need - worst + 0.004)
        res.append(q)
    return res


def mirror_az(A):
    """Columna A (0..360) -> (lado, azimut del lado derecho 0..180)."""
    return (1, A) if A <= 180 else (-1, 360 - A)


def zigzag(A, A0, spacing, depth, phase=0.0):
    """Puntas: 0 en la punta de cada mechón, `depth` en el hueco entre dos."""
    u = (A - A0) / spacing + phase
    f = u - math.floor(u)
    return depth * (1.0 - abs(2.0 * f - 1.0))


# ------------------------------------------------------------------ estilos

def teeth(a, A0, spacing, depths, phase=0.0):
    """Puntas de los mechones: 0 en cada punta y la profundidad del hueco
    entre dos (`depths` se van turnando: huecos grandes y chicos)."""
    u = (a - A0) / spacing + phase
    k = math.floor(u)
    f = u - k
    d = depths[int(k) % len(depths)]
    # Punta afilada, hueco afilado; los costados un poco curvos (mechón lleno).
    x = 1.0 - abs(2.0 * f - 1.0)
    return d * x ** 1.3


def notch_azs(A0, A1, spacing, phase=0.0):
    out = []
    k = math.ceil((0 - phase) - 0.5)
    while True:
        a = A0 + (k + 0.5 - phase) * spacing
        if a > A1:
            break
        if a >= A0:
            out.append(a)
        k += 1
    return out


def long_curtain(bld, A0, A1=None, root=None, length=None, hang_el=None, sp=21.0, dep=(0.2, 0.13),
                 flare=0.03, tuck=0.035, thick=(0.06, 0.035), wave=0.0, wave_len=0.34, wave_phase=None,
                 off=(0.05, 0.075), step_az=1.5, stroke_up=(0.42, 0.3), teeth_phase=0.0, clear=0.065,
                 sway=None, strokes=True, rows=48):
    """Cortina larga de la raya hasta las puntas. Columnas de A0 (derecha,
    adelante) por la nuca hasta 360 - A1 (izquierda, adelante).
    root(side, a) -> (az, el) donde nace; length(side, a) largo de la caída;
    hang_el(side, a) altura donde empieza a caer."""
    A1 = A0 if A1 is None else A1
    root = root or (lambda side, a: (0.0, 60.0) if a <= 90 else (180.0, 60.0))
    length = length or (lambda side, a: 0.9)
    hang_el = hang_el or (lambda side, a: 5.0)
    cache = {}

    def column(A):
        if A in cache:
            return cache[A]
        side, a = mirror_az(A)
        r_az, r_el = root(side, a)
        r_az_signed = r_az if abs(r_az) >= 179 else side * r_az
        path = over_head(bld, r_az_signed, r_el, side * a, hang_el(side, a), off[0], off[1], 6)
        path = clear_of_face(path, clear - 0.005)
        start = path[-1]
        ph = wave_phase(side, a) if wave_phase else 0.0
        drop = hang(start, H.outward(start), length(side, a), flare=flare, tuck=tuck, wave=wave,
                    wave_len=wave_len, phase=ph, n=10 if wave else 7,
                    sway=(lambda s: sway(side, a, s)) if sway else None)
        drop = clear_of_face(drop, clear, H.outward(start))
        cache[A] = path + drop
        return cache[A]

    def total_len(A):
        c = column(A)
        return sum((q - p).length for p, q in zip(c[:-1], c[1:]))

    def keep(A):
        side, a = mirror_az(A)
        a0 = A0 if side > 0 else A1
        return 1.0 - teeth(a, a0, sp, dep, teeth_phase) / total_len(A)

    def thick_fn(A, s):
        return lerp(thick[0], thick[1], smooth01((s - 0.5) / 0.5))

    end = 360 - A1
    n = int((end - A0) / step_az)
    azs = [A0 + (end - A0) * i / n for i in range(n + 1)]
    outer = bld.curtain(azs, column, keep, thick_fn, rows=rows)
    if strokes:
        for side in (1, -1):
            a0 = A0 if side > 0 else A1
            for k, a in enumerate(notch_azs(a0, 180, sp, teeth_phase)):
                A = a if side > 0 else 360 - a
                c = min(range(len(azs)), key=lambda i: abs(azs[i] - A))
                col = outer[c]
                up = stroke_up[k % len(stroke_up)]
                pts = col[int(len(col) * (1 - up)):]
                bld.stroke(pts, lambda t: 0.009 * math.sin(math.pi * min(t, 0.999)) ** 0.6)
    return outer, azs


def fringe(bld, half, root_el, bottom, sp=11.0, dep=(0.06, 0.04), off=(0.035, 0.06), thick=(0.05, 0.03),
           center=0.0, root_az_k=0.35, step_az=1.0, teeth_phase=0.5, strokes=True, sweep=None, rows=30):
    """Flequillo sobre la frente: columnas de center - half a center + half;
    nacen arriba (root_el) y bajan hasta bottom(az) (elevación del borde).
    sweep(az, t) corre el azimut por el camino (flequillo de costado)."""
    def column(A):
        r_az = center + (A - center) * root_az_k
        pts = []
        n = 8
        for i in range(n):
            t = i / (n - 1)
            el = lerp(root_el, bottom(A) - 6.0, t)
            az = lerp(r_az, A, smooth01(t * 1.4)) + (sweep(A, t) if sweep else 0.0)
            p, nrm = bld.skull.point(H.sph(az, el))
            d = H.sph(az, el).lerp(nrm, 0.5).normalized()
            pts.append(p + d * lerp(off[0], off[1], smooth01(t)))
        return clear_of_face(pts, thick[0] + 0.02)

    lens = {}

    def keep(A):
        c = column(A)
        if A not in lens:
            lens[A] = sum((q - p).length for p, q in zip(c[:-1], c[1:]))
        # El camino llega 6° más abajo del borde: se corta ahí con las puntas.
        p_end = bld.skull.point(H.sph(A, bottom(A)))[0]
        p_last = bld.skull.point(H.sph(A, bottom(A) - 6.0))[0]
        extra = (p_end - p_last).length
        return 1.0 - (extra + teeth(A, center - half, sp, dep, teeth_phase)) / lens[A]

    def thick_fn(A, s):
        return lerp(thick[0], thick[1], smooth01(s))

    n = int(2 * half / step_az)
    azs = [center - half + 2 * half * i / n for i in range(n + 1)]
    outer = bld.curtain(azs, column, keep, thick_fn, rows=rows)
    if strokes:
        for a in notch_azs(center - half, center + half, sp, teeth_phase):
            c = min(range(len(azs)), key=lambda i: abs(azs[i] - a))
            col = outer[c]
            pts = col[int(len(col) * 0.62):]
            bld.stroke(pts, lambda t: 0.007 * math.sin(math.pi * min(t, 0.999)) ** 0.6)
    return outer, azs


def lacio_raya_medio(bld):
    """1. Lacio largo suelto con raya al medio."""
    A0 = 52.0
    bld.cap(lambda az, el: 0.03, lambda az: 70.0)
    long_curtain(
        bld, A0,
        root=lambda side, a: (0.0, lerp(60, 87, smooth01((a - A0) / (90 - A0)))) if a <= 90
        else (180.0, lerp(87, 58, (a - 90) / 90)),
        length=lambda side, a: lerp(0.8, 1.02, smooth01((a - A0) / (150 - A0))),
        hang_el=lambda side, a: lerp(10, 4, smooth01((a - A0) / 50)),
    )


def flequillo_recto(bld):
    """2. Lacio largo con flequillo recto (y mechones al costado de la cara)."""
    bld.cap(lambda az, el: 0.048, lambda az: 62.0)
    # Atrás: la cortina larga, nace en la coronilla.
    A0 = 64.0
    long_curtain(
        bld, A0,
        root=lambda side, a: (lerp(30, 0, smooth01((a - A0) / 40)), 78.0) if a <= 100
        else (180.0, lerp(80, 56, (a - 100) / 80)),
        length=lambda side, a: lerp(0.92, 1.04, smooth01((a - A0) / 90)),
        hang_el=lambda side, a: 6.0, off=(0.06, 0.085), clear=0.075,
        sp=20.0, dep=(0.16, 0.1),
    )
    # Mechones al costado de la cara (hasta la mandíbula, corte recto).
    for side in (1, -1):
        A0s, A1s = 44.0, 74.0

        def col(A, side=side):
            a = A
            path = over_head(bld, side * 22.0, 82.0, side * a, 18.0, 0.04, 0.07, 7)
            path = clear_of_face(path, 0.06)
            start = path[-1]
            drop = hang(start, H.outward(start), 0.5, flare=0.015, tuck=0.02, n=6)
            return path + clear_of_face(drop, 0.065, H.outward(start))

        azs = [A0s + (A1s - A0s) * i / 20 for i in range(21)]
        if side < 0:
            azs = azs[::-1]
        outer = bld.curtain(
            azs, col,
            lambda A: 1.0 - teeth(A, A0s, 10.0, (0.06, 0.04), 0.5) / 1.1,
            lambda A, s: lerp(0.055, 0.03, smooth01((s - 0.4) / 0.6)), rows=40,
        )
    fringe(bld, 52.0, 80.0, lambda az: lerp(27.0, 18.0, smooth01(abs(az) / 52.0)), off=(0.06, 0.062), root_az_k=0.62)


def bang_sheet(bld, azs, root_fn, bottom_fn, off=(0.035, 0.06), thick=(0.05, 0.03), teeth_fn=None,
               stroke_azs=(), stroke_up=0.4, rows=30, need=0.07):
    """Mechones de flequillo: una columna por azimut; nace en root_fn(A)
    (az, el) y baja por la frente hasta bottom_fn(A) (elevación del borde)."""
    cache = {}

    def column(A):
        if A in cache:
            return cache[A]
        r_az, r_el = root_fn(A)
        pts = []
        n = 9
        for i in range(n):
            t = i / (n - 1)
            el = lerp(r_el, bottom_fn(A) - 5.0, t)
            az = lerp(r_az, A, smooth01(min(t * 1.3, 1.0)))
            p, nrm = bld.skull.point(H.sph(az, el))
            d = H.sph(az, el).lerp(nrm, 0.5).normalized()
            pts.append(p + d * lerp(off[0], off[1], smooth01(t)))
        cache[A] = clear_of_face(pts, need)
        return cache[A]

    def keep(A):
        c = column(A)
        total = sum((q - p).length for p, q in zip(c[:-1], c[1:]))
        p_end = bld.skull.point(H.sph(A, bottom_fn(A)))[0]
        p_last = bld.skull.point(H.sph(A, bottom_fn(A) - 5.0))[0]
        cut = (p_end - p_last).length + (teeth_fn(A) if teeth_fn else 0.0)
        return 1.0 - cut / total

    outer = bld.curtain(azs, column, keep, lambda A, s: lerp(thick[0], thick[1], smooth01(s)), rows=rows)
    for a in stroke_azs:
        c = min(range(len(azs)), key=lambda i: abs(azs[i] - a))
        col = outer[c]
        bld.stroke(col[int(len(col) * (1 - stroke_up)):],
                   lambda t: 0.007 * math.sin(math.pi * min(t, 0.999)) ** 0.6)
    return outer


def center_root(A0):
    return lambda side, a: (0.0, lerp(60, 87, smooth01((a - A0) / (90 - A0)))) if a <= 90 \
        else (180.0, lerp(87, 58, (a - 90) / 90))


def ondulado(bld):
    """3. Largo ondulado: raya al medio, ondas suaves desde la mitad."""
    A0 = 54.0
    bld.cap(lambda az, el: 0.03, lambda az: 70.0)
    long_curtain(
        bld, A0, root=center_root(A0),
        length=lambda side, a: lerp(0.86, 1.06, smooth01((a - A0) / (150 - A0))),
        hang_el=lambda side, a: lerp(10, 4, smooth01((a - A0) / 50)),
        wave=0.05, wave_len=0.33, wave_phase=lambda side, a: 1.2 + a * 0.012,
        flare=0.05, tuck=0.02, thick=(0.065, 0.04), sp=24.0, dep=(0.22, 0.14), stroke_up=(0.6, 0.42),
        clear=0.08,
    )


def melena_hombros(bld):
    """4. Melena lacia a los hombros con flequillo cortina."""
    A0 = 56.0
    bld.cap(lambda az, el: 0.03, lambda az: 70.0)
    long_curtain(
        bld, A0, root=center_root(A0),
        length=lambda side, a: lerp(0.62, 0.68, smooth01((a - A0) / 100)),
        hang_el=lambda side, a: lerp(10, 5, smooth01((a - A0) / 50)),
        flare=0.02, tuck=-0.1, thick=(0.066, 0.045), sp=18.0, dep=(0.08, 0.05), stroke_up=(0.45, 0.32),
        clear=0.07,
    )
    # Flequillo cortina: abierto en el medio, se abre hacia los costados por
    # afuera de los ojos y sigue en mechones que enmarcan la cara.
    for side in (1, -1):
        azs = [3.0 + 59.0 * i / 36 for i in range(37)]
        if side < 0:
            azs = [-a for a in azs[::-1]]

        def bottom(A):
            a = abs(A)
            if a < 31:
                return lerp(40, 27, smooth01((a - 3) / 28))
            return lerp(27, -24, smooth01((a - 31) / 31))

        bang_sheet(
            bld, azs, lambda A: (math.copysign(lerp(2, 20, abs(A) / 62), A), 76.0), bottom,
            off=(0.03, 0.078), thick=(0.055, 0.03),
            teeth_fn=lambda A: 0.06 * smooth01((abs(A) - 50) / 12),
            stroke_azs=[side * 22.0, side * 44.0], stroke_up=0.35, need=0.075,
        )


def smooth_curve(pts, x):
    """Curva suave (Hermite con pendientes de los vecinos) por los puntos
    (x, y); plana en las puntas. Sin escalones en cada punto."""
    xs = [p[0] for p in pts]
    ys = [p[1] for p in pts]
    n = len(pts)
    if x <= xs[0]:
        return ys[0]
    if x >= xs[-1]:
        return ys[-1]
    m = [0.0] * n
    for i in range(1, n - 1):
        m[i] = (ys[i + 1] - ys[i - 1]) / (xs[i + 1] - xs[i - 1])
    k = 0
    while xs[k + 1] < x:
        k += 1
    h = xs[k + 1] - xs[k]
    t = (x - xs[k]) / h
    t2, t3 = t * t, t * t * t
    return ((2 * t3 - 3 * t2 + 1) * ys[k] + (t3 - 2 * t2 + t) * h * m[k] + (-2 * t3 + 3 * t2) * ys[k + 1]
            + (t3 - t2) * h * m[k + 1])


HAIRLINE_UP = [(0, 42), (30, 37), (52, 20), (72, 4), (88, -4), (106, -12), (125, -26), (150, -42), (180, -50)]


def hairline_up(az):
    """Borde del pelo recogido (frente, sienes, delante de la oreja, nuca)."""
    a = abs(((az + 180) % 360) - 180)
    return smooth_curve(HAIRLINE_UP, a)


def pulled_cap(bld, tie_az, tie_el, gather=0.04, base=0.032, hairline=hairline_up, n_strokes=14,
               stroke_skip=(), ink_width=None, vary=False, volume=None):
    """Casquete tirante hacia la gomita (más alto cerca de ella) y las
    líneas del peinado que van del borde a la gomita."""
    tie = H.sph(tie_az, tie_el)

    def off(az, el):
        d = H.sph(az, el)
        close = max(0.0, d.dot(tie))
        return base + gather * close ** 3 + (volume(az, el) if volume else 0.0)

    bld.cap(off, hairline, rows=48, cols=120)
    # Borde del pelo contra la piel: una línea negra pareja (el escalón del
    # casquete es bajito y el contorno solo no lo marca bien).
    if ink_width:
        pts = []
        for i in range(181):
            az = -180.0 + 360.0 * i / 180
            el = hairline(az) + 1.0
            d = H.sph(az, el)
            p, nrm = bld.skull.point(d)
            pts.append(p + d.lerp(nrm, 0.5).normalized() * off(az, el))
        bld.stroke(pts, lambda t: ink_width, ink=True)
    for i in range(n_strokes):
        if i in stroke_skip:
            continue
        az = -180 + 360.0 * (i + 0.5) / n_strokes
        start_el = hairline(az) + 4.0
        d0, d1 = H.sph(az, start_el), tie
        if d0.dot(d1) > 0.85:
            continue
        pts = []
        t_end = 0.72 * (0.62 + 0.38 * ((i * 7) % 5) / 4.0) if vary else 0.72
        for k in range(10):
            t = k / 9 * t_end
            d = slerp_dirs(d0, d1, t)
            p, nrm = bld.skull.point(d)
            dd = d.lerp(nrm, 0.5).normalized()
            pts.append(p + dd * (off(*_azel(d)) + 0.01))
        bld.stroke(pts, lambda t: 0.007 * math.sin(math.pi * min(t, 0.999)) ** 0.7)


def _azel(d):
    return math.degrees(math.atan2(d.x, d.z)), math.degrees(math.asin(max(-1, min(1, d.y))))


def frame_of(tan, up_hint=Vector((0, 1, 0))):
    t = tan.normalized()
    a = up_hint - t * up_hint.dot(t)
    if a.length < 1e-4:
        a = Vector((1, 0, 0)) - t * t.x
    a.normalize()
    b = t.cross(a).normalized()
    return t, a, b


def face_strand(bld, side, az=50.0, el=30.0, length=0.56, width=0.05, curl=0.03):
    """Mechón suelto al costado de la cara (para los recogidos), como los de
    anime: nace finito en la sien, se ensancha a la altura del cachete y
    termina en punta hacia la mandíbula, un poco curvado hacia la cara."""
    root = bld.surf(side * az, el, 0.035)
    out = H.outward(root)
    out_h = Vector((out.x, 0, out.z)).normalized()
    fwd = Vector((0, 0, 1))
    pts = [root]
    for i in range(1, 9):
        s_ = i / 8
        p = root + Vector((0, -length * s_, 0)) + out_h * (0.03 * math.sin(s_ * math.pi * 0.9) + 0.01)
        p += fwd * (curl * s_ * s_) - out_h * 0.03 * s_ ** 3
        pts.append(p)
    pts = clear_of_face(pts, 0.05)

    def w(t):
        return width * (0.35 + 0.65 * math.sin(math.pi * min(t * 1.25, 1.0) * 0.75)) * smooth01((1.0 - t) / 0.45)

    bld.tube(pts, w, lambda t: 0.018 + 0.006 * (1 - t))


def cola_alta(bld):
    """5. Cola de caballo alta y larga."""
    TAZ, TEL = 180.0, 36.0
    pulled_cap(bld, TAZ, TEL)
    tie_dir = H.sph(TAZ, TEL)
    T = bld.skull.point(tie_dir)[0] + tie_dir * 0.07
    back = Vector((0, 0, -1))
    up = Vector((0, 1, 0))
    # Gomita.
    axis = (back * 0.8 + up * 0.35).normalized()
    bld.begin_loose((0.0, 1.0, 0.0))
    bld.torus(T + axis * 0.01, axis, 0.07, 0.03)
    bld.end_loose()
    # Cola: sale para atrás y para arriba (con volumen) y cae en arco.
    path = [T - axis * 0.04, T + back * 0.1 + up * 0.09, T + back * 0.24 + up * 0.08, T + back * 0.33 - up * 0.1,
            T + back * 0.33 - up * 0.42, T + back * 0.27 - up * 0.74, T + back * 0.2 - up * 0.98]
    spine = bld.tube(path, taper(0.16, root=0.14, tip=0.45, root_w=0.45), taper(0.13, root=0.14, tip=0.45,
                                                                                   root_w=0.5, tip_w=0.15))
    n = len(spine)
    # Puntas: cuatro mechones que se separan al final, con un poco de curva.
    for dx, dz, ln, bend in [(-0.08, 0.02, 0.0, -0.03), (0.08, 0.0, 0.05, 0.03), (0.0, -0.07, -0.04, 0.0),
                             (0.02, 0.07, -0.08, 0.02)]:
        i0 = int(n * 0.5)
        pts = [spine[i0]]
        for j in range(1, 6):
            t = j / 5
            p = spine[min(i0 + int((n - i0 - 1) * t), n - 1)] + Vector((dx, 0, dz)) * smooth01(t)
            p += Vector((bend, -ln * t, 0)) * t
            pts.append(p)
        bld.tube(pts, taper(0.07, root=0.0, tip=0.6), taper(0.055, root=0.0, tip=0.6, tip_w=0.2))
    for a in (-0.7, 0.0, 0.8):
        pts = [sp + Vector((math.sin(a) * 0.11, 0, math.cos(a) * 0.1 - 0.02)) for sp in spine[int(n * 0.2):int(n * 0.8)]]
        bld.stroke(pts, lambda t: 0.007 * math.sin(math.pi * min(t, 0.999)) ** 0.7)
    # Flequillo abierto al medio, corto: enmarca la cara hasta el pómulo.
    for side in (1, -1):
        azs = [3.0 + 51.0 * i / 30 for i in range(31)]
        if side < 0:
            azs = [-a for a in azs[::-1]]

        def bottom(A):
            a = abs(A)
            if a < 26:
                return lerp(40, 29, smooth01((a - 3) / 23))
            return lerp(29, 4, smooth01((a - 26) / 28))

        bang_sheet(
            bld, azs, lambda A: (math.copysign(lerp(2, 18, abs(A) / 54), A), 74.0), bottom,
            off=(0.03, 0.07), thick=(0.05, 0.03),
            teeth_fn=lambda A: 0.05 * smooth01((abs(A) - 38) / 14),
            stroke_azs=[side * 20.0, side * 38.0], stroke_up=0.35, need=0.07,
        )


def braid(bld, path, lobes=10, r0=0.075, r1=0.05):
    """Trenza: vueltas que se turnan de un lado y del otro, cada una con su
    contorno (piezas sueltas)."""
    spine = H.catmull(path, 0.01)
    n = len(spine)
    bld.begin_loose(None)
    for i in range(lobes):
        t = (i + 0.5) / lobes
        j = min(int(t * (n - 1)), n - 2)
        p = spine[j]
        tan = (spine[j + 1] - spine[j]).normalized()
        out = H.outward(p)
        t_, a_, b_ = frame_of(tan, out)
        side = 1 if i % 2 == 0 else -1
        r = lerp(r0, r1, t)
        # Cada vuelta: un óvalo inclinado hacia el centro de la trenza.
        long_ax = (t_ * 0.82 + b_ * 0.55 * side).normalized()
        flat_ax = a_
        wide_ax = long_ax.cross(flat_ax).normalized()
        from mathutils import Matrix
        rot = Matrix((wide_ax, long_ax, flat_ax)).transposed()
        c = p + b_ * side * r * 0.42
        bld.ellipsoid(c, (r * 0.62, r * 1.25, r * 0.72), rot, seg=18, rings=10)
    bld.end_loose()
    return spine


def trenza_costado(bld):
    """6. Trenza larga de costado: sale de atrás de la oreja, pasa por arriba
    del hombro y queda apoyada adelante, sobre el pecho."""
    import braid as BR
    TAZ, TEL = 116.0, -6.0
    pulled_cap(bld, TAZ, TEL, gather=0.05, base=0.036, n_strokes=13)
    tie_dir = H.sph(TAZ, TEL)
    T = bld.skull.point(tie_dir)[0] + tie_dir * 0.06
    body = BR.Body("idle")
    W0, W1 = 0.082, 0.06

    def width(s):
        return lerp(W0, W1, s)

    # De la gomita (atrás de la oreja) baja por detrás de la mandíbula...
    top = [T + Vector((0.01, -0.06, 0.01)), Vector((0.47, -0.22, -0.15)), Vector((0.39, -0.40, 0.0))]
    # ...y cae por adelante: pegada al pecho y derecha pasando el busto.
    chest = BR.drape(body, top[-1], lambda t: lerp(0.33, 0.17, smooth01(min(t / 0.45, 1.0))), -0.47, -0.97,
                     lambda t: width(0.3 + 0.7 * t) * 0.62 + 0.018, half=lambda t: width(0.3 + 0.7 * t) * 0.9)
    ctrl = top + chest[::3]
    spine = H.catmull(ctrl, 0.005)
    n = len(spine)
    spine = BR.push_clear(spine, list(SKULLS.values()), lambda i: width(i / (n - 1)) * 1.05 + 0.022)
    spine = BR.push_clear(spine, [body], lambda i: width(i / (n - 1)) * 0.62 + 0.012)
    spine = H.catmull(spine[::6] + [spine[-1]], 0.005)
    frame = BR.frames(spine, lambda p: (body.away(p) + Vector((0, 0, 1.6))).normalized())
    total = sum((spine[i] - spine[i - 1]).length for i in range(1, len(spine)))
    bb, lobes = BR.build(bld.skull, spine, frame, width, start=0.03, end=total - 0.05)
    for line in BR.creases(lobes):
        bld.stroke(line, lambda t: 0.0055 * math.sin(math.pi * min(t, 0.999)) ** 0.5, ink=True)
    # Base fundida al casquete (de la gomita de arriba a la primera vuelta).
    out = Vector((tie_dir.x, 0, tie_dir.z)).normalized()
    bld.tube([T - out * 0.03, spine[8]], taper(W0 * 1.05, root=0.0, tip=0.0), taper(W0 * 0.9, root=0.0, tip=0.0))
    # Gomita abajo y la puntita (tres mechones fundidos con la trenza).
    end = spine[-1]
    tan = (spine[-1] - spine[-10]).normalized()
    side_v = frame[-1][2]
    bld.begin_loose((0.0, 1.0, 0.0))
    bld.torus(end - tan * 0.005, tan, 0.045, 0.02)
    bld.end_loose()
    # Puntita: un pincel corto que se abre un poco y termina en tres puntas.
    for dx, ln in ((-1.0, 0.14), (0.0, 0.17), (1.0, 0.14)):
        pts = [end - tan * 0.03, end + tan * (ln * 0.45) + side_v * dx * 0.026,
               end + tan * ln + side_v * dx * 0.045]
        bb.tube(pts, taper(0.034, root=0.0, tip=0.75, tip_w=0.0), taper(0.026, root=0.0, tip=0.75, tip_w=0.0))

    def extra(obj):
        o2 = H.fuse(bb, "trenza", voxel=0.0045, smooth=3, target_tris=9000)
        BR.colorize(o2, lobes)
        BR.join_into(obj, o2)

    bld.extras = [extra]
    bld.body = body
    face_strand(bld, -1, width=0.036, length=0.46)


HAIRLINE_SIDE = [(0, 44), (30, 38), (52, 22), (72, 6), (90, -4), (110, -16), (140, -32), (180, -42)]


def hairline_side(az):
    a = abs(((az + 180) % 360) - 180)
    return smooth_curve(HAIRLINE_SIDE, a)


def ink_line(bld, hairline, az0, az1, off=0.03, width=0.009, n=60):
    """Línea negra por el borde del pelo entre az0 y az1."""
    pts = []
    for i in range(n + 1):
        az = lerp(az0, az1, i / n)
        el = hairline(az) + 1.0
        d = H.sph(az, el)
        p, nrm = bld.skull.point(d)
        pts.append(p + d.lerp(nrm, 0.5).normalized() * off)
    bld.stroke(pts, lambda t: width * smooth01(min(t, 1 - t) / 0.06), ink=True)


def raya_costado(bld):
    """7. Largo con raya al costado. Una sola cortina: adelante a la derecha
    el pelo sale de la raya, cruza la frente con volumen (como una ola) y cae
    por el costado de la cara; del otro lado cae derecho desde la raya."""
    P = 30.0            # la raya: az -P (lado izquierdo del personaje)
    S0 = -24.0          # primera columna del mechón (pegada a la raya)
    A0, A1 = 52.0, 50.0  # desde acá, pelo largo (derecha / izquierda)
    bld.cap(lambda az, el: 0.03, hairline_long, rows=48, cols=120)

    def bottom(a):
        """Borde del mechón sobre la frente (elevación)."""
        return smooth_curve([(S0, 47), (0, 39), (20, 33), (34, 29), (44, 19), (A0, 7)], a)

    def ramp(a):
        """0 = mechón corto sobre la frente, 1 = pelo largo."""
        return smooth01((a - 36) / (A0 + 16 - 36))

    def side_a(A):
        return (1, A) if A <= 180 else (-1, 360 - A)

    cache = {}

    def column(A):
        if A in cache:
            return cache[A]
        side, a = side_a(A)
        if side > 0 and a < A0:
            k = smooth01((a - S0) / (A0 - S0))
            r_az, r_el = -P + 4 + 12 * k, lerp(62, 70, k)
        elif a <= 100:
            a0 = A0 if side > 0 else A1
            k = smooth01((a - a0) / (100 - a0))
            r_az = lerp(-P + 16, -4, k) if side > 0 else -lerp(P, 4, k)
            r_el = lerp(70, 87, k) if side > 0 else lerp(62, 87, k)
        else:
            r_az, r_el = 180.0, lerp(87, 60, (a - 100) / 80)
        if side > 0:
            end_el = bottom(a) if a < A0 else lerp(8, 4, smooth01((a - A0) / 50))
            off1 = lerp(0.09, 0.062, smooth01((a - 14) / 26)) + 0.013 * smooth01((a - A0) / 30)
            length = ramp(a) * lerp(0.86, 1.04, smooth01((a - A0) / 90))
        else:
            end_el = lerp(12, 4, smooth01((a - A1) / 50))
            off1 = 0.075
            length = lerp(0.86, 1.02, smooth01((a - A1) / 90))
        path = over_head(bld, r_az, r_el, side * a, end_el, 0.05, off1, 8)
        path = clear_of_face(path, off1 + 0.005)
        if length > 0.005:
            start = path[-1]
            n_drop = max(2, min(7, int(length / 0.08) + 2))
            drop = hang(start, H.outward(start), length, flare=0.05 * smooth01(length / 0.5), tuck=-0.02, n=n_drop)
            path = path + clear_of_face(drop, off1, H.outward(start))
        cache[A] = path
        return path

    def total_len(A):
        c = column(A)
        return sum((q - p).length for p, q in zip(c[:-1], c[1:]))

    def keep(A):
        side, a = side_a(A)
        if side > 0:
            long_t = teeth(a, A0, 19.0, (0.2, 0.12), 0.5) * ramp(a)
            short_t = 0.0
            return 1.0 - (long_t + short_t) / total_len(A)
        return 1.0 - teeth(a, A1, 19.0, (0.2, 0.12), 0.5) / total_len(A)

    def thick_fn(A, s_):
        side, a = side_a(A)
        if side > 0 and a < A0 + 16:
            # El mechón de la frente: borde gordito (redondeado, sin serrucho).
            k = 1.0 - ramp(a)
            return lerp(0.062, lerp(0.038, 0.05, k), smooth01((s_ - 0.4) / 0.6))
        return lerp(0.064, 0.038, smooth01((s_ - 0.4) / 0.6))

    end = 360 - A1
    n = int((end - S0) / 1.0)
    azs = [S0 + (end - S0) * i / n for i in range(n + 1)]
    outer = bld.curtain(azs, column, keep, thick_fn, rows=64)
    bld.fuse_opts = dict(voxel=0.0055, smooth=6, target_tris=11000)

    def col_at(A):
        return outer[min(range(len(azs)), key=lambda i: abs(azs[i] - A))]

    # Líneas: dos en el mechón de la frente y desde los huecos de las puntas.
    for A, lo, hi in ((2.0, 0.25, 0.95), (18.0, 0.3, 0.97)):
        c = col_at(A)
        bld.stroke(c[int(len(c) * lo):int(len(c) * hi)], lambda t: 0.007 * math.sin(math.pi * min(t, 0.999)) ** 0.6)
    for side, a0 in ((1, A0), (-1, A1)):
        for k, a in enumerate(notch_azs(a0, 180, 19.0, 0.5)):
            c = col_at(a if side > 0 else 360 - a)
            up = (0.42, 0.3)[k % 2]
            bld.stroke(c[int(len(c) * (1 - up)):], lambda t: 0.009 * math.sin(math.pi * min(t, 0.999)) ** 0.6)


def wisp(bld, root, pts_rel, width=0.028, thick=0.016, need=0.035, face=None):
    """Mechón suelto finito: nace en `root` y sigue `pts_rel` (relativos),
    termina en punta. face: hacia dónde mira el lado ancho (None = afuera de
    la cabeza)."""
    pts = [root] + [root + Vector(q) for q in pts_rel]
    pts = clear_of_face(pts, need)
    bld.tube(pts, lambda t: width * (0.5 + 0.5 * math.sin(math.pi * min(t * 1.5, 1.0) * 0.5))
             * smooth01((1.0 - t) / 0.55), lambda t: thick * (0.45 + 0.55 * (1 - t)) * smooth01((1.0 - t) / 0.3),
             normal_fn=(lambda p, t: Vector(face)) if face is not None else None)


def rodete(bld):
    """8. Rodete alto desarmado: todo tirante hacia arriba, un rodete grande y
    redondo con mechones que lo envuelven, un par de puntas que se escapan y
    mechones sueltos al costado de la cara."""
    TAZ, TEL = 180.0, 70.0
    pulled_cap(bld, TAZ, TEL, gather=0.03, base=0.034, n_strokes=9, vary=True)
    d = H.sph(TAZ, TEL)
    p0, nrm = bld.skull.point(d)
    axis = (d.lerp(nrm, 0.5).normalized() + Vector((0, 0.8, 0))).normalized()
    u = Vector((1, 0, 0))
    v = axis.cross(u).normalized()
    u = v.cross(axis).normalized()
    R = 0.2
    C = p0 + axis * (R * 0.72 + 0.03)
    # La bola del rodete.
    from mathutils import Matrix
    rot = Matrix((u, axis, v)).transposed()
    bld.ellipsoid(C, (R, R * 0.86, R), rot)
    # Mechones que la envuelven (arcos inclinados apoyados sobre la bola).
    for tilt, spin, a0, a1, w in ((0.5, 0.2, 0.0, 5.2, 0.06), (-0.6, 1.9, 0.4, 4.6, 0.055),
                                  (0.15, 3.6, 0.3, 3.9, 0.05)):
        ax2 = (axis * math.cos(tilt) + (u * math.cos(spin) + v * math.sin(spin)) * math.sin(tilt)).normalized()
        e1 = ax2.cross(u if abs(ax2.dot(u)) < 0.9 else v).normalized()
        e2 = ax2.cross(e1).normalized()
        pts = []
        for i in range(30):
            t = a0 + (a1 - a0) * i / 29
            pts.append(C + (e1 * math.cos(t) + e2 * math.sin(t)) * (R * 0.93))
        bld.tube(pts, lambda t, w=w: w * smooth01(min(t, 1 - t) / 0.2 + 0.2), lambda t: 0.04,
                 normal_fn=lambda p, i=None: (p - C).normalized())
        bld.stroke([C + (q - C) * 1.12 for q in pts[3:-3]], lambda t: 0.0065 * math.sin(math.pi * min(t, 0.999)) ** 0.6)
    # La punta del mechón, que asoma y cae por un costado del rodete.
    e = (u * math.cos(0.9) + v * math.sin(0.9)).normalized()
    side = axis.cross(e).normalized()
    q = [C + e * R * 0.55 + axis * R * 0.5, C + e * R * 1.02 + axis * R * 0.25 + side * 0.02,
         C + e * R * 1.12 - axis * R * 0.15 + side * 0.05, C + e * R * 1.0 - axis * R * 0.5 + side * 0.07]
    bld.tube(q, taper(0.05, root=0.0, tip=0.6, tip_w=0.0), taper(0.032, root=0.0, tip=0.6, tip_w=0.0),
             normal_fn=lambda p, t: (p - C).normalized())
    # Gomita en la base.
    bld.begin_loose((0.0, 1.0, 0.0))
    bld.torus(C - axis * R * 0.7, axis, R * 0.6, 0.026)
    bld.end_loose()
    # Un mechón suelto que se escapó y cae cruzando la frente, y otro en la nuca.
    path = []
    for az, el, off in ((-24, 64, 0.0), (-14, 54, 0.035), (-2, 46, 0.045), (12, 40, 0.05), (24, 35, 0.05),
                        (34, 27, 0.048), (40, 18, 0.045)):
        path.append(bld.surf(az, el, off))
    path = clear_of_face(path, 0.04)
    bld.tube(path, lambda t: 0.04 * (0.55 + 0.45 * math.sin(math.pi * min(t * 1.4, 1.0) * 0.5))
             * smooth01((1.0 - t) / 0.45), lambda t: 0.02 * (0.45 + 0.55 * (1 - t)) * smooth01((1.0 - t) / 0.3))
    c = H.catmull(path, 0.01)
    bld.stroke(c[int(len(c) * 0.2):int(len(c) * 0.8)], lambda t: 0.005 * math.sin(math.pi * min(t, 0.999)) ** 0.6)
    root = bld.surf(155.0, -36.0, 0.03)
    wisp(bld, root, [Vector((0.02, -0.08, -0.03)), Vector((0.0, -0.17, -0.05)), Vector((0.03, -0.24, -0.06))],
         width=0.028, need=0.03)


HALF_LINE = [(0, 42), (30, 37), (52, 22), (66, 14), (90, 16), (120, 24), (150, 31), (180, 34)]


def half_line(az):
    """Borde de la parte de arriba recogida (media cola)."""
    a = abs(((az + 180) % 360) - 180)
    return smooth_curve(HALF_LINE, a)


def bow(bld, center, back, up, size=0.07):
    """Moñito (pieza suelta, color de la gomita): dos lazos y el nudo."""
    side = up.cross(back).normalized()
    bld.begin_loose((0.0, 1.0, 0.0))
    from mathutils import Matrix
    for sgn in (1, -1):
        ax = (side * sgn * 0.9 + up * 0.25).normalized()
        n = back
        w = ax.cross(n).normalized()
        rot = Matrix((ax, w, n)).transposed()
        bld.ellipsoid(center + ax * size * 1.05, (size * 1.1, size * 0.7, size * 0.38), rot, seg=20, rings=10)
        tail = (side * sgn * 0.45 - up).normalized()
        w2 = tail.cross(n).normalized()
        rot2 = Matrix((w2, tail, n)).transposed()
        bld.ellipsoid(center + tail * size * 0.95, (size * 0.32, size * 0.85, size * 0.22), rot2, seg=16, rings=8)
    bld.ellipsoid(center + back * 0.008, (size * 0.42, size * 0.42, size * 0.38), None, seg=16, rings=8)
    bld.end_loose()


def media_cola(bld):
    """9. Media cola: largo con raya al medio; los mechones de arriba van
    recogidos atrás con un moñito y una colita corta que cae sobre el resto."""
    A0 = 60.0
    TAZ, TEL = 180.0, 34.0
    bld.cap(lambda az, el: 0.03, lambda az: 70.0)
    long_curtain(
        bld, A0, root=center_root(A0),
        length=lambda side, a: lerp(0.8, 1.0, smooth01((a - A0) / (150 - A0))),
        hang_el=lambda side, a: lerp(6, 2, smooth01((a - A0) / 50)),
        flare=0.04, tuck=0.03, sp=20.0, dep=(0.18, 0.12),
    )
    # Líneas de lo recogido: de los costados de arriba hacia la gomita.
    tie = H.sph(TAZ, TEL)
    for az0, el0, t_end in ((-42, 60, 0.8), (-75, 40, 0.78), (-105, 30, 0.75), (42, 60, 0.8), (75, 40, 0.78),
                            (105, 30, 0.75), (-20, 75, 0.7), (20, 75, 0.7)):
        d0 = H.sph(az0, el0)
        pts = []
        for k in range(10):
            t = k / 9 * t_end
            d = slerp_dirs(d0, tie, t)
            p, nrm = bld.skull.point(d)
            pts.append(p + d.lerp(nrm, 0.5).normalized() * 0.09)
        bld.stroke(pts, lambda t: 0.007 * math.sin(math.pi * min(t, 0.999)) ** 0.7)
    # La colita: sale de la gomita y cae sobre el pelo suelto.
    p_t, _n = bld.skull.point(tie)
    T = p_t + tie * 0.1
    back = Vector((0, 0, -1))
    up = Vector((0, 1, 0))
    path = [T - back * 0.03, T + back * 0.07, T + back * 0.11 - up * 0.12, T + back * 0.11 - up * 0.3,
            T + back * 0.09 - up * 0.42]
    bld.tube(path, taper(0.075, root=0.15, tip=0.5, root_w=0.6), taper(0.05, root=0.15, tip=0.5, root_w=0.6))
    bld.stroke([T + back * 0.135 - up * 0.1, T + back * 0.14 - up * 0.25, T + back * 0.115 - up * 0.36],
               lambda t: 0.006 * math.sin(math.pi * min(t, 0.999)) ** 0.6)
    bow(bld, T + back * 0.03 + up * 0.01, back, up, size=0.075)


def ondas_playeras(bld):
    """10. Ondas playeras grandes: raya al costado y el pelo de un lado cae por
    adelante del hombro (una mecha ancha y ondulada sobre el pecho); el resto
    por la espalda, con ondas grandes y sueltas."""
    import braid as BR
    P = 16.0             # la raya: az -P
    A0, A1 = 50.0, 56.0  # primeras columnas (derecha / izquierda)
    AF = 100.0           # hasta acá (derecha) el pelo entra en la mecha
    YM = -0.12           # altura donde la cortina se mete en la mecha
    body = BR.Body("idle")
    bld.body = body
    skulls = list(SKULLS.values())
    bld.cap(lambda az, el: 0.03, lambda az: 66.0)

    def root(side, a):
        a0 = A0 if side > 0 else A1
        if a <= 90:
            k = smooth01((a - a0) / (90 - a0))
            return (-lerp(P, 2, k), lerp(62, 87, k))
        return (180.0, lerp(87, 58, (a - 90) / 90))

    def side_a(A):
        return (1, A) if A <= 180 else (-1, 360 - A)

    def tl(c):
        return sum((q - p).length for p, q in zip(c[:-1], c[1:]))

    def smooth_pts(pts, iters):
        pts = [Vector(p) for p in pts]
        for _ in range(iters):
            pts = [pts[0]] + [(pts[i - 1] + pts[i] * 2 + pts[i + 1]) / 4 for i in range(1, len(pts) - 1)] + [pts[-1]]
        return pts

    def facing(p, t):
        o = H.outward(p)
        f = Vector((0.15, 0.0, 1.0)).normalized()
        return o.lerp(f, smooth01((-0.2 - p.y) / 0.28)).normalized()

    # --- la mecha: baja por adelante del hombro y apoya en el pecho
    HW = 0.14   # medio ancho

    def mecha_path(xe, ye, ph, amp=0.055):
        ps, ns = bld.skull.point(H.sph(72, 2))
        top = ps + ns * 0.04
        c1 = Vector((0.55, -0.24, 0.07))
        chest = []
        zrun = -1.0
        n = 40
        s_len = 0.0
        prev = None
        for i in range(n + 1):
            t = i / n
            y = lerp(-0.42, ye, t)
            x = lerp(0.40, xe, smooth01(t))
            if prev is not None:
                s_len += math.hypot(x - prev[0], y - prev[1])
            prev = (x, y)
            x += amp * math.sin(2 * math.pi * s_len / 0.46 + ph) * smooth01(t / 0.3)
            zs = [BR.front_z(body, x + dx * HW, y) for dx in (-1.0, -0.5, 0.0, 0.5, 1.0)]
            zs = [z for z in zs if z is not None]
            zrun = max(zrun, (max(zs) if zs else -0.3) + 0.065)
            chest.append(Vector((x, y, max(zrun, 0.06) if i == 0 else zrun)))
        pts = H.catmull([top, c1], 0.03) + chest
        pts = smooth_pts(pts, 3)
        # Arriba queda adentro de la cortina; de la mandíbula para abajo, lejos
        # de la cara (de todas las formas de cabeza).
        pts = BR.push_clear(pts, skulls, lambda i: 0.02 if pts[i].y > -0.06 else 0.09)
        pts = BR.push_clear(pts, [body], lambda i: 0.065)
        return smooth_pts(pts, 2)

    mpts = mecha_path(0.15, -0.9, 0.3)

    def mecha_at_y(y):
        best = min(mpts, key=lambda p: abs(p.y - y))
        return best

    # --- la cortina (una sola): de la mecha por la nuca hasta la izquierda
    cache = {}

    def hang_col(side, a):
        r_az, r_el = root(side, a)
        a0 = A0 if side > 0 else A1
        hang_el = lerp(10, 4, smooth01((a - a0) / 50))
        off1 = 0.085
        path = over_head(bld, r_az, r_el, side * a, hang_el, 0.065, off1, 7)
        path = clear_of_face(path, off1)
        return path, off1

    def col(A):
        if A in cache:
            return cache[A]
        side, a = side_a(A)
        path, off1 = hang_col(side, a)
        S = path[-1]
        a0 = A0 if side > 0 else A1
        length = lerp(0.95, 1.1, smooth01((a - a0) / 100))
        drop = hang(S, H.outward(S), length, flare=0.07, tuck=0.0, wave=0.085, wave_len=0.56,
                    phase=1.4 + 0.012 * a, n=12)
        drop = clear_of_face(drop, off1, H.outward(S))
        drop = BR.push_clear(drop, [body], lambda i: 0.08)
        if side > 0 and a <= AF:
            # Se junta hacia la mecha y termina adentro de ella.
            k = (a - A0) / (AF - A0)
            ye = lerp(YM, -0.28, smooth01(k))
            M = mecha_at_y(ye)
            E = Vector((M.x + 0.005, ye, M.z + lerp(0.08, -0.08, k)))
            drop = [Vector((lerp(S.x, E.x, smooth01(t)), lerp(S.y, E.y, t), lerp(S.z, E.z, smooth01(t))))
                    for t in (0.2, 0.4, 0.6, 0.8, 1.0)]
            drop = clear_of_face(drop, off1)
        cache[A] = path + drop
        return cache[A]

    B0 = AF         # la cortina de atrás empieza en la última de adelante

    def keep(A):
        side, a = side_a(A)
        return 1.0 - teeth(a, B0 if side > 0 else A1, 24.0, (0.22, 0.14, 0.18), 0.5) / tl(col(A))

    def thick(A, s):
        return lerp(0.07, 0.042, smooth01((s - 0.5) / 0.5))

    # Adelante (entra en la mecha): las columnas de A0 a AF del lado derecho.
    fazs = [A0 + (AF - A0) * i / 36 for i in range(37)]
    bld.curtain(fazs, col, lambda A: 1.0, lambda A, s: lerp(0.07, 0.04, smooth01((s - 0.6) / 0.4)), rows=40)
    # Atrás: desde atrás de la oreja derecha hasta la izquierda.
    end = 360 - A1
    n = int((end - B0) / 1.25)
    azs = [B0 + (end - B0) * i / n for i in range(n + 1)]
    back_cache = {}

    def bcol(A):
        if A not in back_cache:
            side, a = side_a(A)
            if side > 0 and a <= AF:
                # Misma raíz que la de adelante, pero cae derecho.
                path, off1 = hang_col(side, a)
                S = path[-1]
                drop = hang(S, H.outward(S), lerp(0.95, 1.1, smooth01((a - A0) / 100)), flare=0.07, tuck=0.0,
                            wave=0.085, wave_len=0.56, phase=1.4 + 0.012 * a, n=12)
                drop = clear_of_face(drop, off1, H.outward(S))
                back_cache[A] = path + BR.push_clear(drop, [body], lambda i: 0.08)
            else:
                back_cache[A] = col(A)
        return back_cache[A]

    def bkeep(A):
        side, a = side_a(A)
        return 1.0 - teeth(a, B0 if side > 0 else A1, 24.0, (0.22, 0.14, 0.18), 0.5) / tl(bcol(A))

    outer = bld.curtain(azs, bcol, bkeep, thick, rows=56)
    bld.fuse_opts = dict(voxel=0.0055, smooth=6, target_tris=13000)

    # --- la mecha y sus puntas
    W = lambda t: HW * lerp(0.6, 1.0, smooth01(t / 0.25)) * lerp(0.6, 1.0, smooth01((1.0 - t) / 0.35))
    TH = lambda t: lerp(0.024, 0.036, smooth01(t / 0.2)) * lerp(0.75, 1.0, smooth01((1.0 - t) / 0.5))
    bld.tube(mpts, W, TH, ring=20, normal_fn=facing)
    sp = H.catmull(mpts, 0.012)
    lens = [0.0]
    for i in range(1, len(sp)):
        lens.append(lens[-1] + (sp[i] - sp[i - 1]).length)

    def frame_at(t):
        i = min(range(len(sp)), key=lambda j: abs(lens[j] / lens[-1] - t))
        i = min(max(i, 1), len(sp) - 2)
        tan = (sp[i + 1] - sp[i - 1]).normalized()
        f = facing(sp[i], t)
        nrm = (f - tan * f.dot(tan)).normalized()
        b = tan.cross(nrm).normalized()
        if b.x < 0:
            b = -b
        return sp[i], tan, nrm, b

    p_end, tan_e, nrm_e, b_e = frame_at(1.0)
    w_end = W(1.0)
    for u, ln, spread, wd in ((-0.55, 0.07, -0.1, 0.045), (0.0, 0.16, 0.0, 0.06), (0.55, 0.06, 0.12, 0.04)):
        base = p_end - tan_e * 0.04 + b_e * (u * w_end)
        d = (tan_e + b_e * spread).normalized()
        tip_pts = [base, base + d * ln * 0.55, base + d * ln]
        tip_pts = BR.push_clear(tip_pts, [body], lambda i: 0.05)
        bld.tube(tip_pts, taper(wd, root=0.0, tip=0.85), taper(0.025, root=0.0, tip=0.85), ring=12,
                 normal_fn=facing)

    def stroke_lw(t):
        return 0.009 * math.sin(math.pi * min(t, 0.999)) ** 0.6

    # Líneas por adentro de la mecha (siguen la onda) hasta los huecos entre
    # las puntas.
    for u, t0 in ((-0.3, 0.42), (0.3, 0.55)):
        line = []
        for j in range(26):
            t = lerp(t0, 1.0, j / 25)
            p, tan, nrm, b = frame_at(t)
            line.append(p + b * (u * W(t)) + nrm * TH(t) * 0.8)
        p, tan, nrm, b = frame_at(1.0)
        line.append(p + b * (u * W(1.0)) + tan * 0.04 + nrm * 0.02)
        bld.stroke(line, lambda t: 0.008 * math.sin(math.pi * min(t, 0.999)) ** 0.6)

    # Líneas desde los huecos de las puntas de atrás.
    for side, a0 in ((1, B0), (-1, A1)):
        for k, a in enumerate(notch_azs(a0, 180, 24.0, 0.5)):
            A = a if side > 0 else 360 - a
            c = outer[min(range(len(azs)), key=lambda i: abs(azs[i] - A))]
            up = (0.6, 0.42)[k % 2]
            bld.stroke(c[int(len(c) * (1 - up)):], stroke_lw)


def face_lock(bld, root, brow, drop, width, thick, need=0.085, tips=((0.0, 1.0),), lines=(0.45,)):
    """Mechón grueso que cae sobre la cara: nace en `root` (az, el sobre el
    cráneo), pasa por `brow` (az, el, sobre la frente) y baja por delante de
    la cara por los puntos `drop` ((x, y): se apoyan a `need` de la piel).
    `tips`: en qué se abre la punta ((corrimiento de costado, largo) por cada
    punta). `lines`: desde dónde va una línea por el medio (fracción)."""
    pts = [bld.surf(root[0], root[1], 0.05), bld.surf(brow[0], brow[1], need)]
    # Lo que cae va derecho para adelante (si no, se corre al costado).
    fall = [Vector((x, y, 0.2)) for x, y in drop]
    pts = clear_of_face(pts, need) + clear_of_face(fall, need, Vector((0.0, 0.0, 1.0)))
    spine = H.catmull(pts, 0.01)
    # La punta se abre en mechoncitos (el último tramo, desde el 75%).
    cut = int(len(spine) * 0.75)
    body = spine[:cut + 1]
    full_w = lambda t: width * lerp(0.55, 1.0, smooth01(t / 0.3))
    bld.tube(body, full_w, lambda t: thick)
    end = spine[cut]
    tan = (spine[-1] - spine[cut]).normalized()
    left = tan.cross(H.outward(end)).normalized()
    rest = sum((q - p).length for p, q in zip(spine[cut:-1], spine[cut + 1:]))
    for shift, ln in tips:
        w = width / max(len(tips), 1) * 1.25
        base = end - tan * 0.02 + left * shift * width
        tip_pts = [base, base + tan * rest * ln * 0.5 + left * shift * 0.02, base + tan * rest * ln + left * shift * 0.05]
        tip_pts = clear_of_face(tip_pts, need, Vector((0.0, 0.0, 1.0)))
        bld.tube(tip_pts, lambda t, w=w: w * smooth01((1.0 - t) / 0.85) + 0.004,
                 lambda t: thick * (1.0 - 0.6 * t))
    for k in lines:
        bld.stroke(spine[int(len(spine) * k):], lambda t: 0.007 * math.sin(math.pi * min(t, 0.999)) ** 0.6)
    return spine


def melena_leyenda(bld):
    """11. Melena de leyenda (la del maestro de surf): larga, desarreglada y con
    volumen; mechones gruesos que caen sobre la cara y tapan parte de los ojos
    (el derecho casi entero, el izquierdo asoma), puntas desparejas por la
    espalda y pelos que se escapan para cualquier lado."""
    A0 = 60.0

    def off(az, el):
        # Arriba con bultos (despeinado, no peinado al ras).
        a, e = math.radians(az), math.radians(el)
        return 0.055 + 0.014 * math.sin(3 * a + 1.3) * math.cos(2 * e) + 0.01 * math.sin(5 * a + 0.4 + 2 * e)

    bld.cap(off, hairline_long, rows=44, cols=110)
    long_curtain(
        bld, A0, root=center_root(A0),
        length=lambda side, a: lerp(0.7, 0.92, smooth01((a - A0) / (150 - A0))) * (1.0 + 0.07 * math.sin(a * 0.2 + side)),
        hang_el=lambda side, a: lerp(12, 4, smooth01((a - A0) / 50)),
        wave=0.03, wave_len=0.42, wave_phase=lambda side, a: 0.7 + a * 0.05 + side,
        flare=0.09, tuck=-0.04, thick=(0.075, 0.042), sp=15.0, dep=(0.3, 0.1, 0.36, 0.16, 0.24),
        stroke_up=(0.55, 0.35, 0.45), off=(0.065, 0.09), clear=0.085, rows=56,
    )
    # Mechones sobre la cara. El grande tapa el ojo derecho (x > 0); el de la
    # izquierda tapa la mitad de arriba del ojo; uno corto en el medio.
    face_lock(bld, (22, 80), (18, 47), [(0.17, 0.22), (0.21, 0.1), (0.25, -0.03)], 0.085, 0.034,
              tips=((-0.5, 1.0), (0.45, 0.7)), lines=(0.35,))
    face_lock(bld, (-14, 82), (-22, 49), [(-0.19, 0.22), (-0.26, 0.13)], 0.068, 0.03,
              tips=((-0.4, 0.8), (0.4, 1.0)))
    face_lock(bld, (4, 84), (-3, 51), [(-0.03, 0.26), (-0.07, 0.19)], 0.05, 0.026, tips=((0.0, 1.0),), lines=())
    face_lock(bld, (36, 72), (34, 44), [(0.31, 0.16), (0.34, 0.02)], 0.06, 0.03, tips=((-0.3, 1.0), (0.4, 0.6)))
    face_lock(bld, (-36, 72), (-38, 44), [(-0.33, 0.17), (-0.39, 0.05)], 0.06, 0.03, tips=((0.0, 1.0),))
    # A los costados de la cara, hasta la mandíbula.
    for side, tips in ((1, ((-0.4, 1.0), (0.4, 0.75))), (-1, ((0.4, 1.0), (-0.3, 0.6)))):
        face_lock(bld, (side * 44, 70), (side * 50, 34), [(side * 0.42, 0.02), (side * 0.38, -0.22), (side * 0.35, -0.36)],
                  0.065, 0.032, need=0.075, tips=tips)
    # Mechones gruesos por afuera de la cortina: cuelgan desparejos y las
    # puntas se abren para cualquier lado (rompen la silueta de casco).
    import braid as BR
    body = BR.Body("idle")
    for az, ln, flick in ((92, 0.66, 0.09), (126, 0.86, -0.08), (158, 0.98, 0.07), (-148, 0.9, -0.09),
                          (-110, 0.8, 0.08), (-78, 0.6, -0.06)):
        top = bld.surf(az, 34, 0.085)
        start = bld.surf(az, 6, 0.1)
        o = H.outward(start)
        o = Vector((o.x, 0.0, o.z)).normalized()
        side_v = Vector((0, 1, 0)).cross(o).normalized()
        pts = [top, start]
        for k in (0.3, 0.6, 0.85, 1.0):
            pts.append(start + Vector((0, -ln * k, 0)) + o * (0.03 + 0.11 * k ** 2) + side_v * flick * k ** 2)
        pts = clear_of_face(pts, 0.09)
        pts = BR.push_clear(pts, [body], lambda i: 0.08)
        bld.tube(pts, taper(0.075, root=0.2, tip=0.45), taper(0.038, root=0.2, tip=0.45))
    bld.fuse_opts = dict(voxel=0.0055, smooth=6, target_tris=12000)


# ------------------------------------------------------------------ barbas

def beard_top(az):
    """Borde de arriba de la barba (elevación): patillas delante de las
    orejas, por los cachetes baja y en el medio queda debajo de la boca."""
    return smooth_curve([(0, -40), (14, -38), (24, -28), (36, -17), (50, -8), (62, -1), (72, 3)], abs(az))


def barba_leyenda(bld):
    """Barba de leyenda (la del maestro de surf): gruesa y desprolija, de
    patilla a patilla y hasta arriba del pecho, con un bigotazo que cae a los
    costados de la boca (la boca queda a la vista).

    Se modela sobre la cara de la cabeza normal, pegada: el juego la acomoda a
    la forma de cara de cada uno (HairModels._fit_face), así no flota en las
    caras finas ni se mete en las anchas."""
    import braid as BR
    body = BR.Body("idle")
    bld.chest = body
    bld.skulls = [bld.skull]
    face = [bld.skull]
    AZ = 72.0
    cache = {}

    def column(az):
        if az in cache:
            return cache[az]
        a = abs(az)
        # Borde de arriba desparejo (mechoncitos), no una línea recta.
        el0 = beard_top(az) - zigzag(az, -AZ, 7.0, 5.0, 0.5) * smooth01((a - 26) / 10)
        el1 = lerp(-64, -34, smooth01((a - 18) / 54))
        # Gruesa en el mentón; en las patillas, pegada a la cara. Nace sobre la
        # piel (sin escalón: si no, los costados parecen placas).
        off1 = lerp(0.085, 0.026, smooth01((a - 24) / 40))
        path = over_head(bld, az, el0, az, el1, 0.006, off1, 8)
        start = path[-1]
        length = lerp(0.27, 0.02, smooth01((a - 8) / 50)) * (1.0 + 0.1 * math.sin(az * 0.25))
        if length > 0.03:
            drop = hang(start, H.outward(start), length, flare=0.04 * smooth01(1 - (a - 20) / 30), tuck=0.0,
                        wave=0.012, wave_len=0.24, phase=az * 0.07, n=6)
            drop = clear_of_face(drop, off1, H.outward(start), skulls=face)
            drop = BR.push_clear(drop, [body], lambda i: 0.12)
            path = path + drop
        cache[az] = path
        return path

    def total_len(az):
        c = column(az)
        return sum((q - p).length for p, q in zip(c[:-1], c[1:]))

    def keep(az):
        tooth = teeth(az, -AZ, 11.0, (0.1, 0.05, 0.13, 0.07), 0.5) * smooth01(1.0 - (abs(az) - 34) / 30)
        return 1.0 - tooth / total_len(az)

    def thick(az, s_):
        a = abs(az)
        return lerp(0.03, lerp(0.08, 0.035, smooth01((a - 20) / 40)), smooth01((s_ - 0.2) / 0.4))

    n = int(2 * AZ / 1.25)
    azs = [-AZ + 2 * AZ * i / n for i in range(n + 1)]
    outer = bld.curtain(azs, column, keep, thick, rows=48)

    def col_at(A):
        return outer[min(range(len(azs)), key=lambda i: abs(azs[i] - A))]

    # Líneas desde los huecos de las puntas, y en los cachetes (pelo que baja).
    for k, a in enumerate(notch_azs(-AZ, AZ, 11.0, 0.5)):
        c = col_at(a)
        if abs(a) > 40:
            bld.stroke(c[int(len(c) * 0.25):int(len(c) * 0.85)],
                       lambda t: 0.006 * math.sin(math.pi * min(t, 0.999)) ** 0.6)
            continue
        up = (0.4, 0.28, 0.34)[k % 3]
        bld.stroke(c[int(len(c) * (1 - up)):], lambda t: 0.008 * math.sin(math.pi * min(t, 0.999)) ** 0.6)
    # Mechones sueltos por adelante: se pasan del borde y se abren (desprolija).
    for x0, ln, flick in ((-0.1, 0.3, -0.05), (0.06, 0.34, 0.04), (0.17, 0.2, 0.06), (-0.2, 0.16, -0.05)):
        top = Vector((x0, -0.4, 0.3))
        pts = [top] + [top + Vector((flick * k * k, -ln * k, 0.0)) for k in (0.25, 0.5, 0.75, 1.0)]
        pts = clear_of_face(pts, 0.08, Vector((0, 0, 1)), skulls=face)
        pts = BR.push_clear(pts, [body], lambda i: 0.14)
        bld.tube(pts, taper(0.045, root=0.15, tip=0.4), taper(0.028, root=0.15, tip=0.4),
                 normal_fn=lambda p, t: Vector((0, 0, 1)))
        c = H.catmull(pts, 0.01)
        bld.stroke([q + Vector((0, 0, 0.03)) for q in c[int(len(c) * 0.35):]],
                   lambda t: 0.006 * math.sin(math.pi * min(t, 0.999)) ** 0.6)
    # Bigotazo: nace debajo de la nariz, tapa el labio de arriba y cae por los
    # costados de la boca hasta la barba, con las puntas desparejas.
    for side in (1, -1):
        pts = [Vector((side * x, y, 0.2)) for x, y in ((0.0, -0.11), (0.07, -0.125), (0.14, -0.16), (0.19, -0.23),
                                                        (0.21, -0.32))]
        pts = clear_of_face(pts, 0.05, Vector((0, 0, 1)), skulls=face)
        bld.tube(pts, lambda t: lerp(0.045, 0.055, smooth01(t / 0.4)) * lerp(1.0, 0.5, smooth01((t - 0.6) / 0.4)),
                 lambda t: 0.032 * lerp(1.0, 0.6, smooth01((t - 0.5) / 0.5)),
                 normal_fn=lambda p, t: Vector((0, 0, 1)))
        for dx, dy in ((0.03, -0.1), (-0.02, -0.08)):
            e = pts[-1]
            tip = clear_of_face([e, e + Vector((side * dx * 0.5, dy * 0.5, 0)), e + Vector((side * dx, dy, 0))],
                                0.05, Vector((0, 0, 1)), skulls=face)
            bld.tube(tip, lambda t: 0.026 * smooth01((1.0 - t) / 0.8) + 0.004, lambda t: 0.02 * (1.0 - 0.6 * t),
                     normal_fn=lambda p, t: Vector((0, 0, 1)))
        c = H.catmull(pts, 0.01)
        bld.stroke([q + Vector((0, 0, 0.03)) for q in c[int(len(c) * 0.3):]],
                   lambda t: 0.006 * math.sin(math.pi * min(t, 0.999)) ** 0.6)
    bld.fuse_opts = dict(voxel=0.0055, smooth=6, target_tris=9000)


BEARDS = ["barba_leyenda"]


STYLES = {
    "melena_leyenda": melena_leyenda,
    "barba_leyenda": barba_leyenda,
    "lacio_raya_medio": lacio_raya_medio,
    "flequillo_recto": flequillo_recto,
    "ondulado": ondulado,
    "melena_hombros": melena_hombros,
    "cola_alta": cola_alta,
    "trenza_costado": trenza_costado,
    "raya_costado": raya_costado,
    "rodete": rodete,
    "media_cola": media_cola,
    "ondas_playeras": ondas_playeras,
}


HAIRLINES = {"barba_leyenda": lambda az: 200.0, "melena_leyenda": hairline_long, "cola_alta": hairline_up, "trenza_costado": hairline_up, "raya_costado": hairline_long, "rodete": hairline_up, "media_cola": hairline_long}

# Los que están en el juego, en el orden del creador (ver CharacterData.HAIR_STYLES).
GAME = ["lacio_raya_medio", "flequillo_recto", "ondulado", "melena_hombros", "cola_alta",
        "trenza_costado", "raya_costado", "rodete", "media_cola", "melena_leyenda"]

# Balanceo (ver hairlib.weights_at): la cola alta se mueve desde el moño; la
# trenza y el rodete casi nada (la trenza cae sobre el pecho).
SWAY = {
    "barba_leyenda": dict(sway_top=-0.45, sway_len=0.5, sway=0.5, follow=0.6),
    "cola_alta": dict(sway_top=0.3, sway_len=0.7),
    "trenza_costado": dict(sway=0.0),
    "rodete": dict(sway=0.4),
}


BODY = None


def build(name, out_dir):
    global BODY
    if BODY is None:
        import braid as BR
        BODY = BR.Body("idle")
    H.clear_scene()
    bld = H.Builder(SKULL)
    bld.skulls = [SKULL] + list(SKULLS.values())
    STYLES[name](bld)
    obj = H.fuse(bld, name, **getattr(bld, "fuse_opts", {}))
    H.colorize(obj, bld)
    for extra in getattr(bld, "extras", []):
        extra(obj)
    H.add_loose(obj, bld)
    H.add_strokes(obj, bld)
    # La barba se acomoda en el juego a cada forma de cara: se revisa con la
    # normal, y nace sobre la piel (por dentro puede quedar apenas adentro).
    if name in BEARDS:
        bad = H.check_clearance(obj, {0: SKULLS[0]}, HAIRLINES[name], clearance=-0.012)
    else:
        bad = H.check_clearance(obj, SKULLS, HAIRLINES.get(name, hairline_long))
    print("  %s: %d vértices metidos en la cara/cabeza" % (name, len(bad)), bad[:6])
    near = min(BODY.inside(H.to_godot(v.co)) for v in obj.data.vertices if H.to_godot(v.co).y < -0.3)
    print("  distancia mínima al cuerpo: %.3f" % near)
    H.add_weights(obj, bld, **SWAY.get(name, {}))
    H.export(obj, os.path.join(out_dir, name + ".glb"))
    return not bad


def main():
    os.makedirs(OUT, exist_ok=True)
    for name in sys.argv[1:] or list(STYLES):
        build(name, OUT)


if __name__ == "__main__":
    main()
