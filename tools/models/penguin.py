"""Los pingüinos de los mapas polares, armados con Blender: el que salta en
los aros de nitro y los que están entre el público.

    pip install bpy pillow numpy     (Blender como módulo de Python, una vez;
                                      necesita Python 3.11)
    python tools/models/penguin.py
    godot --headless --path . --import

Genera en assets/models/polar/:
- penguin_<pose>.glb, una malla por pose (todas con la misma forma, cambia
  cómo están puestas las partes):
    stand  parado, con las aletas al costado.
    cheer  parado, festejando: aletas arriba, pico abierto, mirando arriba.
    dive   estirado como un torpedo (el del salto): aletas pegadas hacia atrás.
    slide  de panza en el hielo, con las aletas abiertas.
- penguin_palette.png: los colores (una tira de cuadraditos). Cada cara de
  la malla apunta a su cuadradito: así el color no depende del color de
  vértice, que en el navegador no llega a las mallas repetidas (MultiMesh).

Estilo: gordito, cabezón, pocas caras; genérico (no es de ninguna película
ni marca). Sin contorno: es un animal del mapa.

Medidas (ver PenguinModels en world/pieces/lib/penguin_models.gd): parado
mide 1 m y mira hacia +y de Blender (-z en el juego), con los pies en z = 0.
"dive" tiene el centro del cuerpo en el origen; "slide", la panza en z = 0.

Se revisan en el juego con tools/shot_penguins.gd.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ice_common import ROOT, hexc, write_import  # noqa: E402 (trae bpy primero)

import bpy  # noqa: E402  isort: skip
import bmesh  # noqa: E402  isort: skip
from mathutils import Matrix, Vector  # noqa: E402
from PIL import Image  # noqa: E402

OUT = os.path.join(ROOT, "assets", "models", "polar")
POSES = ("stand", "cheer", "dive", "slide")

# La paleta: el orden es el lugar de cada color en la tira.
BACK, BELLY, ORANGE, YELLOW, EYE, UNDER, MOUTH, BACK_LIGHT = range(8)
PALETTE = [
    hexc("1d2334"),  # lomo, cabeza y aletas: azul casi negro
    hexc("f6f5ee"),  # panza y cara
    hexc("f59a1c"),  # pico y patas
    hexc("ffd23e"),  # pecho (un toque amarillo)
    hexc("0b0b10"),  # ojos
    hexc("c3cbd8"),  # aletas por abajo
    hexc("d2601a"),  # pico por abajo y boca
    hexc("2c3550"),  # lomo, un poco más claro (para que no sea una mancha lisa)
]
SWATCH = 4  # píxeles por color

SEGS = 12
# El cuerpo, de abajo hacia arriba: (z, medio ancho, medio fondo, corrido hacia adelante).
BODY = [
    (0.035, 0.15, 0.14, 0.0),
    (0.10, 0.255, 0.235, 0.01),
    (0.24, 0.31, 0.30, 0.025),
    (0.40, 0.305, 0.29, 0.025),
    (0.54, 0.265, 0.25, 0.015),
    (0.65, 0.215, 0.205, 0.01),
    (0.74, 0.15, 0.15, 0.01),
]
HEAD_AT = Vector((0.0, 0.02, 0.79))
HEAD_SIZE = Vector((0.24, 0.245, 0.215))
SHOULDER = (0.262, 0.0, 0.585)


class Builder:
    """Junta las partes en una sola malla: cada cara guarda su color (lugar
    en la paleta) y si va suavizada."""

    def __init__(self):
        self.bm = bmesh.new()
        self.pal = self.bm.faces.layers.int.new("pal")

    def face(self, verts, color, smooth):
        try:
            f = self.bm.faces.new(verts)
        except ValueError:
            return None
        f[self.pal] = color
        f.smooth = smooth
        return f

    def lathe(self, matrix, rings, color_of, smooth=True, segs=SEGS):
        """Anillos (z, rx, ry, corrido en y) alrededor de z, tapados arriba
        y abajo. `color_of(i, k, ángulo desde el frente en grados, z)` da el
        color de cada cara (i: entre qué anillos; k: qué gajo)."""
        rows = []
        for z, rx, ry, oy in rings:
            row = []
            for k in range(segs):
                a = math.tau * (k + 0.5) / segs
                row.append(self.bm.verts.new(matrix @ Vector((math.sin(a) * rx, math.cos(a) * ry + oy, z))))
            rows.append(row)
        for i in range(len(rows) - 1):
            zc = (rings[i][0] + rings[i + 1][0]) * 0.5
            for k in range(segs):
                k2 = (k + 1) % segs
                ang = math.degrees(math.tau * (k + 1.0) / segs)
                ang = ang if ang <= 180.0 else ang - 360.0
                self.face([rows[i][k], rows[i][k2], rows[i + 1][k2], rows[i + 1][k]], color_of(i, k, ang, zc), smooth)
        for end, i in ((0, -1), (len(rows) - 1, len(rows) - 1)):
            z = rings[end][0]
            c = self.bm.verts.new(matrix @ Vector((0.0, rings[end][3], z - 0.02 if end == 0 else z + 0.02)))
            for k in range(segs):
                k2 = (k + 1) % segs
                ang = math.degrees(math.tau * (k + 1.0) / segs)
                ang = ang if ang <= 180.0 else ang - 360.0
                self.face([rows[end][k], rows[end][k2], c], color_of(i, k, ang, z), smooth)

    def hull(self, matrix, points, color_of, smooth=False):
        """El casco convexo de unos puntos (pico, patas, cola): caras planas.
        `color_of(normal)` da el color de cada cara."""
        tmp = bmesh.new()
        for p in points:
            tmp.verts.new(Vector(p))
        r = bmesh.ops.convex_hull(tmp, input=tmp.verts)
        extra = [g for g in r["geom_interior"] + r["geom_unused"] if isinstance(g, bmesh.types.BMVert)]
        if extra:
            bmesh.ops.delete(tmp, geom=list(set(extra)), context="VERTS")
        bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces[:])
        tmp.normal_update()
        made = {}
        for f in tmp.faces:
            vs = []
            for v in f.verts:
                if v.index not in made:
                    made[v.index] = self.bm.verts.new(matrix @ v.co)
                vs.append(made[v.index])
            self.face(vs, color_of(f.normal.copy()), smooth)
        tmp.free()


def frame(origin, forward, up):
    """Matriz con el eje y hacia `forward`, z hacia `up` (lo más que se
    pueda) y x al costado, en `origin`."""
    y = Vector(forward).normalized()
    z = Vector(up)
    z = (z - y * z.dot(y)).normalized()
    x = y.cross(z)
    m = Matrix((x, y, z)).transposed().to_4x4()
    m.translation = Vector(origin)
    return m


def body_color(i, k, ang, z):
    front = abs(ang)
    if z < 0.06:
        return BELLY if front < 80.0 else BACK
    if z > 0.5:
        # El pecho, justo abajo del mentón: el toque amarillo.
        return YELLOW if front < 50.0 else BACK
    if front < 80.0:
        return BELLY
    # El lomo, con una franja apenas más clara al costado de la panza.
    return BACK_LIGHT if front < 110.0 else BACK


def head_rings():
    rings = []
    for lat in (-62.0, -36.0, -12.0, 12.0, 36.0, 60.0):
        a = math.radians(lat)
        rings.append((math.sin(a) * HEAD_SIZE.z, math.cos(a) * HEAD_SIZE.x, math.cos(a) * HEAD_SIZE.y, 0.0))
    return rings


def head_color(i, k, ang, z):
    front = abs(ang)
    # i: 0 = el mentón ... 4 = la coronilla (-1 y 5: las tapas).
    if i <= 0:
        return BELLY if front < 80.0 else BACK
    if i <= 2:
        return BELLY if front < 50.0 else BACK
    return BACK


def on_head(ang_deg, lat_deg, out=1.0):
    """Un punto de la superficie de la cabeza (en su espacio)."""
    a = math.radians(ang_deg)
    b = math.radians(lat_deg)
    return Vector((math.sin(a) * math.cos(b) * HEAD_SIZE.x, math.cos(a) * math.cos(b) * HEAD_SIZE.y,
        math.sin(b) * HEAD_SIZE.z)) * out


def add_head(b, matrix, open_beak):
    b.lathe(matrix, head_rings(), head_color)
    # Ojos: dos bolitas negras achatadas contra la cara.
    for side in (-1.0, 1.0):
        c = on_head(side * 30.0, 2.0, 0.985)
        n = c.normalized()
        m = matrix @ frame(c, n, (0, 0, 1))
        pts = []
        for lat, r, d in ((0.0, 0.036, 0.0), (0.0, 0.026, 0.016), (0.0, 0.0, 0.022)):
            if r == 0.0:
                pts.append((0.0, d, 0.0))
                continue
            for q in range(6):
                t = math.tau * q / 6
                pts.append((math.cos(t) * r, d, math.sin(t) * r * 1.12))
        b.hull(m, pts, lambda nrm: EYE, True)
    # Pico: una pirámide corta y ancha; abierto, con la parte de abajo caída.
    root = on_head(0.0, -20.0, 0.93)

    def beak(pitch, length, half_w, half_h, top, bottom):
        m = matrix @ Matrix.Translation(root) @ Matrix.Rotation(math.radians(pitch), 4, "X")
        pts = [(-half_w, 0.0, 0.0), (half_w, 0.0, 0.0), (0.0, 0.0, half_h), (0.0, 0.0, -half_h * 0.8),
            (0.0, length, -half_h * 0.2), (-half_w * 0.45, length * 0.55, 0.0), (half_w * 0.45, length * 0.55, 0.0)]
        b.hull(m, pts, lambda nrm: top if nrm.z > -0.15 else bottom)

    if open_beak:
        beak(10.0, 0.15, 0.062, 0.034, ORANGE, MOUTH)
        beak(-26.0, 0.12, 0.054, 0.026, MOUTH, ORANGE)
    else:
        beak(-4.0, 0.15, 0.062, 0.04, ORANGE, MOUTH)


def add_flipper(b, matrix, side, direction):
    """Una aleta: sale del hombro hacia `direction` (en el espacio del
    cuerpo); chata, oscura por afuera y clara por adentro."""
    d = Vector(direction).normalized()
    origin = Vector((side * SHOULDER[0], SHOULDER[1], SHOULDER[2]))
    # Largo hacia d; el ancho, de adelante a atrás; el grosor, hacia afuera.
    w = Vector((0.0, 1.0, 0.0))
    w = (w - d * w.dot(d)).normalized()
    out = d.cross(w) * side
    if out.x * side < 0.0:
        out = -out
    m = matrix @ Matrix((out, w, d)).transposed().to_4x4()
    m.translation = matrix @ origin
    m = matrix @ Matrix.Translation(origin) @ Matrix((out, w, d)).transposed().to_4x4()
    pts = []
    for t, half_w, thick in ((-0.03, 0.045, 0.02), (0.1, 0.075, 0.03), (0.24, 0.07, 0.026), (0.36, 0.045, 0.018), (0.43, 0.012, 0.01)):
        for sx in (-1.0, 1.0):
            for sy in (-1.0, 1.0):
                pts.append((sx * thick, sy * half_w - 0.015 * t / 0.43, t))
    b.hull(m, pts, lambda nrm: BACK if (m.to_3x3().inverted() @ nrm).x > -0.35 else UNDER)


def add_foot(b, matrix, side, origin, forward, up, splay):
    """Una pata: una cuña naranja con tres dedos apenas marcados."""
    m = matrix @ frame(origin, forward, up) @ Matrix.Rotation(math.radians(-splay * side), 4, "Z")
    pts = [(-0.035, -0.03, 0.0), (0.035, -0.03, 0.0), (-0.03, -0.03, 0.05), (0.03, -0.03, 0.05),
        (-0.085, 0.17, 0.0), (0.085, 0.17, 0.0), (0.0, 0.215, 0.0), (-0.07, 0.15, 0.022), (0.07, 0.15, 0.022),
        (0.0, 0.19, 0.022)]
    b.hull(m, pts, lambda nrm: ORANGE if nrm.z > -0.5 else MOUTH)


def add_tail(b, matrix, origin, direction):
    m = matrix @ frame(origin, direction, (0, 0, 1))
    pts = [(-0.07, 0.0, 0.0), (0.07, 0.0, 0.0), (0.0, 0.0, 0.05), (0.0, 0.0, -0.04), (0.0, 0.13, -0.01)]
    b.hull(m, pts, lambda nrm: BACK)


def build(pose):
    b = Builder()
    rx = lambda deg: Matrix.Rotation(math.radians(deg), 4, "X")  # noqa: E731
    if pose == "stand":
        body = Matrix.Identity(4)
        head_pitch = 4.0
        flip = lambda s: (s * 0.42, 0.06, -0.9)  # noqa: E731
    elif pose == "cheer":
        body = rx(5.0)
        head_pitch = 12.0
        flip = lambda s: (s * 0.72, 0.05, 0.7)  # noqa: E731
    elif pose == "dive":
        body = rx(-90.0)
        head_pitch = 74.0
        flip = lambda s: (s * 0.2, -0.1, -0.97)  # noqa: E731
    else:
        body = rx(-78.0)
        head_pitch = 56.0
        flip = lambda s: (s * 0.9, 0.12, -0.42)  # noqa: E731
    b.lathe(body, BODY, body_color)
    head = body @ Matrix.Translation(HEAD_AT) @ rx(head_pitch)
    add_head(b, head, pose == "cheer")
    for side in (-1.0, 1.0):
        add_flipper(b, body, side, flip(side))
        if pose in ("stand", "cheer"):
            add_foot(b, body, side, (side * 0.115, 0.03, 0.0), (0, 1, 0), (0, 0, 1), 16.0)
        else:
            # Estirado: las patas hacia atrás, con la planta para arriba.
            add_foot(b, body, side, (side * 0.085, -0.03, 0.05), (0.0, -0.18 if pose == "dive" else -0.5, -1.0), (0, -1, 0), 8.0)
    if pose in ("stand", "cheer"):
        add_tail(b, body, (0.0, -0.2, 0.1), (0.0, -1.0, -0.75))
    else:
        add_tail(b, body, (0.0, -0.1, 0.06), (0.0, -0.3, -1.0))
    bm = b.bm
    # Cada parte es un cuerpo cerrado: las caras, hacia afuera.
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.normal_update()
    # Dónde queda el origen: los pies (o la panza) en z = 0; el del salto,
    # con el centro del cuerpo en el origen (gira sobre sí mismo en el arco).
    zs = [v.co.z for v in bm.verts]
    ys = [v.co.y for v in bm.verts]
    if pose == "dive":
        shift = Vector((0.0, -(min(ys) + max(ys)) * 0.5, -(min(zs) + max(zs)) * 0.5))
    elif pose == "slide":
        shift = Vector((0.0, -(min(ys) + max(ys)) * 0.5, -min(zs)))
    else:
        shift = Vector((0.0, 0.0, -min(zs)))
    for v in bm.verts:
        v.co += shift
    return b


def export(b, name):
    os.makedirs(OUT, exist_ok=True)
    bm = b.bm
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    uv = bm.loops.layers.uv.new("UVMap")
    for f in bm.faces:
        u = (f[b.pal] + 0.5) / len(PALETTE)
        for loop in f.loops:
            loop[uv].uv = (u, 0.5)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    tris = len(bm.faces)
    size = [max(v.co[i] for v in bm.verts) - min(v.co[i] for v in bm.verts) for i in range(3)]
    bm.free()
    me.update()
    me.materials.append(bpy.data.materials.new("penguin"))
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    path = os.path.join(OUT, name + ".glb")
    bpy.ops.export_scene.gltf(
        filepath=path, export_format="GLB", use_selection=True, export_yup=True, export_normals=True,
        export_texcoords=True, export_vertex_color="NONE", export_materials="EXPORT", export_image_format="NONE",
        export_apply=True,
    )
    write_import(path)
    return tris, size


def palette():
    os.makedirs(OUT, exist_ok=True)
    img = Image.new("RGB", (SWATCH * len(PALETTE), SWATCH))
    for i, c in enumerate(PALETTE):
        for x in range(SWATCH):
            for y in range(SWATCH):
                img.putpixel((i * SWATCH + x, y), tuple(round(v * 255) for v in c))
    img.save(os.path.join(OUT, "penguin_palette.png"))


def main():
    palette()
    for pose in POSES:
        tris, size = export(build(pose), "penguin_" + pose)
        print("penguin_%s: %d triángulos, %.2f x %.2f x %.2f m (ancho, largo, alto)" % (pose, tris, size[0], size[1], size[2]))


if __name__ == "__main__":
    main()
