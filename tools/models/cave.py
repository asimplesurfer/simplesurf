"""Las cuevas (pieza "rock_formation" sobre la pista), armadas con Blender:
los tramos del túnel, las bocas y lo que cuelga y se apoya adentro.

    pip install bpy pillow numpy     (Blender como módulo de Python, una vez;
                                      necesita Python 3.11)
    python tools/models/cave.py
    godot --headless --path . --import

Genera en assets/models/cave/ (el juego los arma con CaveBuilder,
world/pieces/lib/cave_builder.gd):

- tunnel_<v>: un tramo de túnel visto de adentro (solo la cáscara). Medidas
  "de molde", que el juego estira a cada cueva: x = 1 es la pared (el ancho
  de la pista más un margen), y = 1 (arriba) es el techo que pide el mapa y
  -z va de 0 a 1 a lo largo del tramo. Las dos puntas terminan en el mismo
  anillo (SEAM), así cualquier tramo encastra con cualquier otro, también
  dado vuelta o espejado. El juego los dobla siguiendo la pista.
- mouth_<v>: el tramo de la boca: de un lado el anillo de siempre y del otro
  una abertura más grande e irregular (z = 0 es la boca).
- face_<v>: el marco de la boca, por afuera: un arco desparejo de bloques
  alrededor de la abertura, otra vuelta de bloques grandes detrás, masas al
  pie y carámbanos. Mismas medidas de molde (el largo, en techos). Pintado
  como hielo (IceLook).
- icicle_<v>: racimos de carámbanos (o estalactitas) que cuelgan; el más
  largo mide 1 hacia abajo.
- pillar_<v>: columnas del agua al techo (alto 1), para los costados.
- stub_<v>: montículos al ras del agua, para el pie de las paredes.

Estilo: pocas caras y planas, bien irregulares (nada de tubo). Para eso cada
tramo se modela con mucha malla (bóvedas, repisas, nichos, costillas y
"cucharadas" como las del hielo que se derrite) y después se simplifica: lo
que queda son facetas de tamaños distintos, como talladas.

En los modelos de adentro (tunnel, mouth, icicle, pillar, stub) el color de
los vértices no es un color: son datos para la luz que el juego pinta al
armar la cueva (rojo = hielo fino o grieta por donde entra luz, verde = qué
tan metido está en un hueco).
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ice_common  # noqa: E402
from ice_common import ROOT, chunk, join, place, roughen, tiers, write_import  # noqa: E402

import bpy  # isort: skip
import bmesh  # isort: skip
from mathutils import Vector, noise  # isort: skip

OUT = os.path.join(ROOT, "assets", "models", "cave")

TUNNELS = 6
MOUTHS = 3
FACES = 3
ICICLES = 4
PILLARS = 2
STUBS = 2

# El anillo con el que encastran los tramos (mitad derecha, de abajo del agua
# hasta la clave; la otra mitad es su espejo): (x, alto).
HALF_SEAM = [(1.05, -0.35), (1.02, 0.10), (1.08, 0.42), (1.00, 0.74), (0.93, 1.04), (0.78, 1.24), (0.55, 1.36), (0.28, 1.43), (0.0, 1.46)]
SEAM = HALF_SEAM + [(-x, z) for x, z in reversed(HALF_SEAM[:-1])]
# Puntos de malla entre esquina y esquina del anillo, y anillos a lo largo.
SUB = 4
AROUND = (len(SEAM) - 1) * SUB
ALONG = 44
# Por dentro de esto (el carril, con margen) nada baja del techo del mapa...
LANE = 0.88
CLEAR = 1.12
# ...y las paredes no se meten (por debajo del techo).
WALL = 0.93
# Centro desde el que se infla o se hunde la cáscara.
CENTER = Vector((0.0, 0.3))
# Largo de un tramo típico (m), para que el relieve tenga tamaño parejo.
LENGTH = 18.0


def smooth(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3.0 - 2.0 * t)


def gauss(x, c, w):
    return math.exp(-((x - c) / w) ** 2)


def seam_point(j):
    e, f = divmod(j, SUB)
    if e >= len(SEAM) - 1:
        return Vector(SEAM[-1])
    return Vector(SEAM[e]).lerp(Vector(SEAM[e + 1]), f / SUB)


def design(rng, mouth):
    """Lo que tiene este tramo: bóvedas, nichos, costillas, repisas y las
    manchas de hielo fino por donde entra luz."""
    d = {
        "seed": rng.uniform(0.0, 500.0),
        "breath": (rng.uniform(0.08, 0.15), rng.uniform(0.0, math.tau)),
        "domes": [(rng.uniform(0.22, 0.78), rng.uniform(0.3, 0.7), rng.uniform(0.12, 0.24), rng.uniform(0.25, 0.55))
            for _ in range(rng.choice([1, 2, 2]))],
        "pockets": [(rng.choice([rng.uniform(0.07, 0.3), rng.uniform(0.7, 0.93)]), rng.uniform(0.18, 0.82), rng.uniform(0.05, 0.1),
            rng.uniform(0.1, 0.2), rng.uniform(0.2, 0.4)) for _ in range(rng.choice([1, 2, 3]))],
        "ribs": [(rng.uniform(0.2, 0.8), rng.uniform(0.035, 0.07), rng.uniform(0.1, 0.2), rng.uniform(-0.3, 0.3))
            for _ in range(rng.choice([1, 1, 2]))],
        "ledges": [(side, rng.uniform(0.1, 0.2), rng.uniform(0.05, 0.1), rng.uniform(0.0, 1.0)) for side in (0, 1) if rng.random() < 0.75],
        "thin": [(rng.uniform(0.32, 0.68), rng.uniform(0.2, 0.8), rng.uniform(0.045, 0.085), rng.uniform(0.09, 0.2))
            for _ in range(rng.choice([1, 1, 2]))],
    }
    if mouth:
        d["ribs"] = []
        d["thin"] = []
    return d


def relief(d, s, t):
    """Cuánto se aleja del centro (o se acerca) la cáscara en (s, t): s va de
    0 a 1 alrededor (0,5 = la clave) y t de 0 a 1 a lo largo. Devuelve
    (cuánto, hielo fino de 0 a 1, qué tan en un hueco de 0 a 1)."""
    seed = d["seed"]
    amp, ph = d["breath"]
    f = amp * math.sin(math.tau * t + ph) * (0.55 + 0.45 * math.cos(math.tau * (s - 0.5)))
    deep = 0.0
    for sc, tc, sw, a in d["domes"]:
        f += a * gauss(s, sc, sw) * gauss(t, tc, 0.22)
    for sc, tc, sw, tw, a in d["pockets"]:
        g = gauss(s, sc, sw) * gauss(t, tc, tw)
        f += a * g
        deep = max(deep, g)
    for tc, tw, a, lean in d["ribs"]:
        # Una costilla que cruza de pared a pared (un poco torcida).
        g = gauss(t + lean * (s - 0.5), tc, tw)
        f -= a * g * (0.5 + 0.5 * math.sin(math.pi * s))
    for side, sc, a, ph2 in d["ledges"]:
        # Una repisa: la pared de abajo sale y la de arriba se mete.
        ss = s if side == 0 else 1.0 - s
        wave = sc + 0.025 * math.sin(math.tau * (t + ph2))
        f += a * math.tanh((wave - ss) / 0.012) * smooth(0.02, 0.07, ss) * (1.0 - smooth(0.3, 0.4, ss))
    # Cucharadas (celdas) y un poco de ruido: el hielo que se fue derritiendo.
    p = Vector((s * 62.0, t * LENGTH, seed))
    cells = noise.voronoi(p * 0.24, distance_metric="DISTANCE", exponent=2.5)[0]
    f += 0.075 * (min(cells[1] - cells[0], 0.6) - 0.3)
    f += 0.06 * noise.noise(p * 0.12) + 0.03 * noise.noise(p * 0.33)
    thin = 0.0
    for sc, tc, sw, tw in d["thin"]:
        # Mancha irregular (una grieta ancha): más larga que ancha.
        wob = 0.03 * noise.noise(Vector((t * 9.0, seed, 3.0)))
        thin = max(thin, gauss(s + wob, sc, sw) * gauss(t, tc, tw))
    return f, thin, deep


def shell(seed, mouth=False, ratio=0.085):
    """Un tramo de túnel (o el de la boca): la malla fina con todo el relieve,
    simplificada. Devuelve un bmesh de triángulos con una capa de color
    "data" en los vértices (rojo = hielo fino, verde = hueco)."""
    rng = random.Random(seed)
    d = design(rng, mouth)
    bm = bmesh.new()
    values = []
    grid = []
    for k in range(ALONG + 1):
        t = k / ALONG
        # En las puntas, el anillo de siempre (en la boca, solo la de adentro:
        # cerca de la abertura manda la forma de la boca).
        w = smooth(0.2, 0.55, t) * smooth(0.0, 0.2, 1.0 - t) if mouth else smooth(0.0, 0.2, t) * smooth(0.0, 0.2, 1.0 - t)
        ring = []
        for j in range(AROUND + 1):
            s = j / AROUND
            base = seam_point(j)
            f, thin, deep = relief(d, s, t)
            r = (base - CENTER).length
            out = (base - CENTER) / r
            q = CENTER + out * r * (1.0 + w * f)
            x, z = q.x, q.y
            if mouth:
                # La boca se abre: un poco más ancha, más alta y desprolija (el
                # marco de afuera la tapa de costado).
                fl = (1.0 - t) ** 1.5
                jag = 0.04 * fl * noise.noise(Vector((s * 11.0, d["seed"], 7.0)))
                x *= 1.0 + 0.1 * fl + jag
                if z > 0.0:
                    z *= 1.0 + 0.18 * fl + jag
            # El carril queda libre: nada baja del techo ni se mete de costado.
            if abs(x) < LANE and z < CLEAR and 0.2 < s < 0.8:
                z = CLEAR + 0.04 * abs(noise.noise(Vector((s * 30.0, t * 20.0, d["seed"]))))
            if z < 1.0 and abs(x) < WALL:
                x = math.copysign(WALL, x if x != 0.0 else (0.5 - s))
            y = t + w * 0.012 * noise.noise(Vector((s * 14.0, t * 11.0, d["seed"] + 9.0)))
            if mouth and t < 0.5:
                # El borde de la boca no es parejo: entra y sale.
                y = t - (1.0 - t / 0.5) * 0.05 * (1.0 + noise.noise(Vector((s * 7.0, d["seed"], 1.0))))
            ring.append(bm.verts.new((x, y, z)))
            values.append((thin, deep))
        grid.append(ring)
    for k in range(ALONG):
        for j in range(AROUND):
            # Se ve de adentro: la cara mira al centro del túnel.
            bm.faces.new((grid[k][j], grid[k][j + 1], grid[k + 1][j + 1], grid[k + 1][j]))
    bm.normal_update()
    bm.verts.index_update()
    # Las esquinas del anillo de las puntas no se tocan al simplificar.
    ends = [ALONG] if mouth else [0, ALONG]
    keep = [grid[k][e * SUB].index for k in ends for e in range(len(SEAM))]
    return simplify(bm, values, keep, ratio, [k / ALONG for k in ends])


def simplify(bm, values, keep, ratio, ends_at):
    """Simplifica la malla (menos caras, de tamaños distintos) sin mover las
    esquinas de las puntas. Devuelve un bmesh nuevo, de triángulos."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    me = bpy.data.meshes.new("shell")
    bm.to_mesh(me)
    bm.free()
    col = me.color_attributes.new("data", "FLOAT_COLOR", "POINT")
    col.data.foreach_set("color", [x for v in values for x in (v[0], v[1], 0.0, 1.0)])
    ob = bpy.data.objects.new("shell", me)
    bpy.context.scene.collection.objects.link(ob)
    group = ob.vertex_groups.new(name="keep")
    group.add(keep, 1.0, "REPLACE")
    mod = ob.modifiers.new("dec", "DECIMATE")
    mod.decimate_type = "COLLAPSE"
    mod.ratio = ratio
    mod.vertex_group = "keep"
    mod.invert_vertex_group = True
    mod.vertex_group_factor = 1000.0
    mod.use_collapse_triangulate = True
    deps = bpy.context.evaluated_depsgraph_get()
    out_me = bpy.data.meshes.new_from_object(ob.evaluated_get(deps))
    out = bmesh.new()
    out.from_mesh(out_me)
    bmesh.ops.triangulate(out, faces=out.faces[:])
    for end in ends_at:
        fit_end(out, end)
    clear_lane(out)
    out.normal_update()
    return out


def lane_point(x, z):
    """La regla de adentro para un punto: la pared no se mete y sobre el carril
    el techo no baja."""
    if z < 1.0 and abs(x) < WALL:
        return math.copysign(WALL, x if x != 0.0 else 1.0), z
    if abs(x) < LANE and z < CLEAR:
        return x, CLEAR
    return x, z


def blocks_lane(f):
    """true si algún punto de la cara cae sobre el carril por abajo del techo
    (las caras grandes de la simplificación cortan el hombro del arco)."""
    vs = [v.co for v in f.verts]
    for a, b, c in ((1, 0, 0), (0, 1, 0), (0, 0, 1), (2, 1, 1), (1, 2, 1), (1, 1, 2), (1, 1, 0), (0, 1, 1), (1, 0, 1)):
        p = (vs[0] * a + vs[1] * b + vs[2] * c) / (a + b + c)
        if abs(p.x) < LANE and p.z < 1.03:
            return True
    return False


def clear_lane(bm):
    """Después de simplificar: las caras que se meten en el carril se parten
    y los puntos nuevos van a la pared o al techo, hasta que ninguna se mete.
    Los bordes (el anillo de las puntas) no se tocan."""
    for _ in range(8):
        bad = [f for f in bm.faces if blocks_lane(f)]
        if not bad:
            return
        edges = {e for f in bad for e in f.edges if not e.is_boundary}
        res = bmesh.ops.subdivide_edges(bm, edges=list(edges), cuts=1, use_grid_fill=False)
        new = [v for v in res["geom_inner"] if isinstance(v, bmesh.types.BMVert)]
        bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
        for v in new:
            x, z = lane_point(v.co.x, v.co.z)
            v.co.x, v.co.z = x, z
        for f in bad:
            if f.is_valid:
                for v in f.verts:
                    if not v.is_boundary:
                        x, z = lane_point(v.co.x, v.co.z)
                        v.co.x, v.co.z = x, z
    left = sum(1 for f in bm.faces if blocks_lane(f))
    if left:
        print("  ojo: %d caras siguen sobre el carril" % left)


def fit_end(bm, end):
    """La punta, bien sobre el anillo (la simplificación la mueve apenas): los
    puntos del borde van al anillo y en cada esquina queda uno."""
    rim = [v for v in bm.verts if v.is_boundary and abs(v.co.y - end) < 0.03]
    for v in rim:
        v.co.y = end
        p = closest_on_seam(Vector((v.co.x, v.co.z)))
        v.co.x, v.co.z = p.x, p.y
    free = set(rim)
    for x, z in SEAM:
        if not free:
            break
        v = min(free, key=lambda u: (u.co.x - x) ** 2 + (u.co.z - z) ** 2)
        v.co.x, v.co.z = x, z
        free.discard(v)


def closest_on_seam(p):
    best = None
    best_d = 1e9
    for i in range(len(SEAM) - 1):
        a = Vector(SEAM[i])
        b = Vector(SEAM[i + 1])
        ab = b - a
        u = max(0.0, min(1.0, (p - a).dot(ab) / ab.length_squared))
        q = a + ab * u
        dist = (p - q).length
        if dist < best_d:
            best_d = dist
            best = q
    return best


def seam_corners(bm, end):
    """Cuántas esquinas del anillo quedaron en esa punta (tienen que estar
    todas: si no, entre dos tramos quedaría una rendija)."""
    found = 0
    for x, z in SEAM:
        if any(abs(v.co.y - end) < 1e-4 and abs(v.co.x - x) < 2e-3 and abs(v.co.z - z) < 2e-3 for v in bm.verts):
            found += 1
    return found


def export_data(bm, name):
    """Guarda un tramo: el color de cada cara son sus datos (rojo = hielo
    fino, verde = hueco), tal cual (sin pasar a lineal)."""
    layer = bm.verts.layers.float_color.get("data")
    cols = []
    for f in bm.faces:
        vals = [loop.vert[layer] for loop in f.loops] if layer is not None else [(0.0, 0.0)]
        r = sum(v[0] for v in vals) / len(vals)
        g = sum(v[1] for v in vals) / len(vals)
        cols.extend([(r, g, 0.0, 1.0)] * len(f.loops))
    return save(bm, name, cols)


def save(bm, name, cols):
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    tris = len(bm.faces)
    bm.free()
    me.update()
    for old in list(me.color_attributes):
        me.color_attributes.remove(old)
    col = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    col.data.foreach_set("color", [x for c in cols for x in c])
    me.color_attributes.active_color = col
    me.polygons.foreach_set("use_smooth", [False] * len(me.polygons))
    me.materials.append(bpy.data.materials.new("cave"))
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    path = os.path.join(OUT, name + ".glb")
    bpy.ops.export_scene.gltf(
        filepath=path, export_format="GLB", use_selection=True, export_yup=True, export_normals=True,
        export_texcoords=False, export_vertex_color="ACTIVE", export_materials="EXPORT", export_image_format="NONE",
        export_apply=True,
    )
    write_import(path)
    return tris


# ------------------------------------------------------------ frente de boca

def arch_point(u):
    """Un punto del anillo (mitad derecha) a la fracción `u` de su largo (0 =
    abajo del agua, 1 = la clave) y su normal hacia afuera."""
    pts = [Vector(p) for p in HALF_SEAM]
    lengths = [(pts[i + 1] - pts[i]).length for i in range(len(pts) - 1)]
    total = sum(lengths)
    d = u * total
    for i, seg in enumerate(lengths):
        if d <= seg or i == len(lengths) - 1:
            k = min(d / seg, 1.0)
            p = pts[i].lerp(pts[i + 1], k)
            tan = (pts[i + 1] - pts[i]).normalized()
            return p, Vector((tan.y, -tan.x))
        d -= seg
    return pts[-1], Vector((0.0, 1.0))


def keep_out(bm):
    """Corre el bloque hacia afuera (de costado o para arriba) hasta que no se
    mete en el lugar de la pista: |x| < 0,93 por debajo del techo y |x| < 0,9
    hasta 1,1 de alto."""
    for _ in range(40):
        bad = [v for v in bm.verts if (abs(v.co.x) < 0.93 and v.co.z < 1.0) or (abs(v.co.x) < 0.9 and v.co.z < 1.1)]
        if not bad:
            return
        cx = sum(v.co.x for v in bm.verts) / len(bm.verts)
        cz = sum(v.co.z for v in bm.verts) / len(bm.verts)
        if abs(cx) > 0.6 and cz < 1.2:
            step = Vector((math.copysign(0.03, cx), 0.0, 0.0))
        else:
            step = Vector((0.0, 0.0, 0.03))
        for v in bm.verts:
            v.co += step


def face(seed):
    """El marco de la boca visto de afuera: un arco desparejo de bloques de
    hielo alrededor de la abertura (que tiene la forma del túnel, más grande),
    otra vuelta de bloques más grandes detrás, dos masas al pie y un montón
    arriba, con carámbanos colgando del arco. Nada se mete en el lugar de la
    pista. La boca es el y = 0 de Blender; lo de afuera, y negativo. Medidas:
    x en paredes, z en techos, y en techos."""
    rng = random.Random(3000 + seed)
    bm = bmesh.new()
    lean = rng.uniform(-0.06, 0.06)
    for side in (-1.0, 1.0):
        # La vuelta de adentro: bloques medianos, de profundidades distintas.
        u = rng.uniform(0.0, 0.06)
        while u < 1.0:
            p, n = arch_point(u)
            size = Vector((rng.uniform(0.2, 0.34), rng.uniform(0.5, 0.95), rng.uniform(0.45, 0.85)))
            k = rng.uniform(1.06, 1.16)
            c = Vector((p.x * k + n.x * size.x * 0.4, rng.uniform(-0.35, 0.2), p.y * k + n.y * size.z * 0.3))
            c.x += lean * c.z
            block = chunk(rng, size, n=12, at=(0.0, 0.0, -size.z * 0.5), round_=rng.uniform(0.02, 0.2))
            join_at = place((side * c.x, c.y, c.z), rng.uniform(-0.5, 0.5), tilt=(rng.uniform(-0.25, 0.25), rng.uniform(-0.35, 0.35)))
            piece = bmesh.new()
            join(piece, block, join_at)
            keep_out(piece)
            join(bm, piece)
            u += rng.uniform(0.06, 0.11)
        # La vuelta de atrás: bloques grandes, más afuera y más arriba.
        u = rng.uniform(0.0, 0.1)
        while u < 1.0:
            p, n = arch_point(u)
            size = Vector((rng.uniform(0.35, 0.6), rng.uniform(0.6, 1.0), rng.uniform(0.6, 1.1)))
            c = Vector((p.x * 1.42 + n.x * 0.1, rng.uniform(-0.2, 0.35), p.y * 1.4 + n.y * 0.12))
            block = chunk(rng, size, n=12, at=(0.0, 0.0, -size.z * 0.5), round_=rng.uniform(0.05, 0.25))
            piece = bmesh.new()
            join(piece, block, place((side * c.x, c.y, c.z), rng.uniform(-0.6, 0.6), tilt=(rng.uniform(-0.3, 0.3), rng.uniform(-0.3, 0.3))))
            keep_out(piece)
            join(bm, piece)
            u += rng.uniform(0.12, 0.2)
        # Al pie, afuera del arco: una masa ancha que baja al agua.
        r = rng.uniform(0.3, 0.42)
        x0 = side * (1.55 + r)
        mass = tiers(rng, [(-0.4, r * 1.3, 0.55), (0.25, r * 1.15, 0.5), (0.85, r * 0.95, 0.42), (1.35 + rng.uniform(0.0, 0.3), r * 0.55, 0.3)],
            sides=7, at=(x0, rng.uniform(-0.15, 0.1)), wobble=0.18, twist=0.5)
        keep_out(mass)
        join(bm, mass)
        # Carámbanos colgando del arco, donde no molestan.
        for _ in range(rng.choice([3, 4, 5])):
            u = rng.uniform(0.38, 0.95)
            p, n = arch_point(u)
            x = p.x * 1.08
            z = p.y * 1.12
            length = rng.uniform(0.15, 0.45)
            if x < 0.95:
                length = min(length, z - 1.15)
            if length < 0.08:
                continue
            spike = spike_mesh(rng, length, rng.uniform(0.03, 0.055))
            join(bm, spike, place((side * x, rng.uniform(-0.3, -0.05), z + 0.04), rng.uniform(0, math.tau)))
    # Arriba de la clave: un montón de bloques (la silueta no es una línea).
    for _ in range(rng.choice([3, 4])):
        size = (rng.uniform(0.45, 0.8), rng.uniform(0.5, 0.9), rng.uniform(0.35, 0.6))
        block = chunk(rng, size, n=14, round_=0.3)
        x = rng.uniform(-0.55, 0.55)
        join(bm, block, place((x, rng.uniform(-0.15, 0.25), 1.46 * 1.4 + 0.05 - 0.25 * abs(x)), rng.uniform(-0.5, 0.5),
            tilt=(rng.uniform(-0.2, 0.2), rng.uniform(-0.25, 0.25))))
    roughen(bm, rng, 0.008)
    return bm


def spike_mesh(rng, length, radius, sides=4, bend=0.1):
    """Un carámbano: cuelga desde z = 0 hasta -length, con la punta corrida."""
    bm = bmesh.new()
    rings = []
    a0 = rng.uniform(0, math.tau)
    off = Vector((rng.uniform(-bend, bend), rng.uniform(-bend, bend))) * length
    for z, k in [(0.08, 1.3), (-0.2, 0.85), (-0.62, 0.4)]:
        ring = []
        for i in range(sides):
            a = a0 + math.tau * i / sides + rng.uniform(-0.25, 0.25)
            r = radius * k * rng.uniform(0.8, 1.2)
            c = off * -z * 0.6
            ring.append(bm.verts.new((c.x + math.cos(a) * r, c.y + math.sin(a) * r, z * length)))
        rings.append(ring)
    tip = bm.verts.new((off.x, off.y, -length))
    for k in range(len(rings) - 1):
        for i in range(sides):
            j = (i + 1) % sides
            bm.faces.new((rings[k][i], rings[k][j], rings[k + 1][j], rings[k + 1][i]))
    for i in range(sides):
        j = (i + 1) % sides
        bm.faces.new((rings[-1][i], rings[-1][j], tip))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


# ------------------------------------------------------- lo que va adentro

def paint_inside(bm, low, high):
    """Datos de lo que cuelga o se apoya adentro: rojo = cuánta luz deja
    pasar (las puntas finas brillan). `low` y `high`: el z de la punta fina
    y el de la base gruesa."""
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bm.normal_update()
    cols = []
    for f in bm.faces:
        z = f.calc_center_median().z
        t = max(0.0, min(1.0, (z - high) / (low - high)))
        cols.extend([(t, 0.0, 0.0, 1.0)] * 3)
    return cols


def icicle(seed):
    """Un racimo de carámbanos: uno largo (llega a -1) y varios más cortos."""
    rng = random.Random(4000 + seed)
    bm = bmesh.new()
    n = [3, 5, 2, 6][seed % 4]
    spread = [0.3, 0.42, 0.22, 0.55][seed % 4]
    for i in range(n):
        length = 1.0 if i == 0 else rng.uniform(0.3, 0.85)
        a = rng.uniform(0, math.tau)
        d = 0.0 if i == 0 else spread * math.sqrt(rng.uniform(0.08, 1.0))
        spike = spike_mesh(rng, length, 0.08 + 0.1 * length)
        join(bm, spike, place((math.cos(a) * d, math.sin(a) * d * 0.7, 0.0), rng.uniform(0, math.tau)))
    # La raíz: un bulto pegado al techo.
    root = chunk(rng, (spread * 2.6, spread * 2.0, 0.22), n=10, at=(0.0, 0.0, -0.06), round_=0.5)
    join(bm, root)
    return bm


def pillar(seed):
    """Una columna del agua al techo: gruesa abajo y arriba, fina al medio."""
    rng = random.Random(5000 + seed)
    lean = rng.uniform(-0.1, 0.1)
    bm = bmesh.new()
    levels = [(-0.25, 0.3), (0.06, 0.2), (0.34, 0.11), (0.6, 0.085), (0.86, 0.15), (1.15, 0.33)]
    sides = 6
    rings = []
    a0 = rng.uniform(0, math.tau)
    for k, (z, r) in enumerate(levels):
        ring = []
        cx = lean * math.sin(math.pi * (z + 0.25) / 1.4)
        for i in range(sides):
            a = a0 + k * 0.4 + math.tau * i / sides + rng.uniform(-0.2, 0.2)
            rr = r * rng.uniform(0.82, 1.18)
            ring.append(bm.verts.new((cx + math.cos(a) * rr, math.sin(a) * rr * 0.85, z)))
        rings.append(ring)
    for k in range(len(rings) - 1):
        for i in range(sides):
            j = (i + 1) % sides
            bm.faces.new((rings[k][i], rings[k][j], rings[k + 1][j], rings[k + 1][i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


def stub(seed):
    """Un montículo al ras del agua (lo que goteó y se fue juntando)."""
    rng = random.Random(6000 + seed)
    bm = tiers(rng, [(-0.3, 1.0, 0.8), (0.05, 0.85, 0.7), (0.3, 0.5, 0.42, 0.1), (0.62, 0.16, 0.14, 0.15)], sides=6, wobble=0.2, twist=0.6)
    side = chunk(rng, (0.9, 0.7, 0.42), n=10, at=(-0.55, 0.3, -0.2), round_=0.5)
    join(bm, side)
    return bm


def main():
    total = 0
    report = []
    for i in range(TUNNELS):
        bm = shell(100 + i)
        ok = (seam_corners(bm, 0.0), seam_corners(bm, 1.0))
        tris = export_data(bm, "tunnel_%d" % i)
        report.append("tunnel_%d: %d (esquinas %d y %d de %d)" % (i, tris, ok[0], ok[1], len(SEAM)))
        total += tris
    for i in range(MOUTHS):
        bm = shell(200 + i, mouth=True, ratio=0.1)
        ok = seam_corners(bm, 1.0)
        tris = export_data(bm, "mouth_%d" % i)
        report.append("mouth_%d: %d (esquinas %d de %d)" % (i, tris, ok, len(SEAM)))
        total += tris
    for i in range(FACES):
        tris = ice_common.export(face(i), "face_%d" % i, out=OUT, snow_up=0.55, snow_from=1.2, top=2.3)
        report.append("face_%d: %d" % (i, tris))
        total += tris
    for name, count, make, low, high in [("icicle", ICICLES, icicle, -1.0, 0.0), ("pillar", PILLARS, pillar, 0.45, 1.2), ("stub", STUBS, stub, 0.6, -0.3)]:
        for i in range(count):
            bm = make(i)
            cols = paint_inside(bm, low, high)
            tris = save(bm, "%s_%d" % (name, i), cols)
            report.append("%s_%d: %d" % (name, i, tris))
            total += tris
    print("\n".join(report))
    print("cueva: %d triángulos en total" % total)


if __name__ == "__main__":
    main()
