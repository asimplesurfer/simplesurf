"""La roca con ventana (el Arco 5 de los aros de nitro), armada con Blender.

    pip install bpy pillow numpy     (Blender como módulo de Python, una vez)
    python tools/models/sea_arch.py

Genera en assets/models/sea_arch/:
- sea_arch.glb: una roca alta de arenisca, como las que deja el mar en la
  costa, con un agujero abajo por donde se pasa. Facetada (como todo el
  juego), con capas de colores, escalones donde el mar fue comiendo las capas
  blandas, la base mojada, pasto arriba y piedras sueltas al pie. Un solo
  material ("rock") con color por vértice: el juego le pone el suyo, sin
  contorno (el contorno es solo para los personajes).
- sea_arch.json: lo que necesita el juego para que se choque igual que se ve
  (ver RingArchLook): el corte de la roca por el medio (`profile`, una U al
  revés, de pata a pata), cuánto mide a lo hondo (`half_depth`), las piedras
  sueltas (`boulders`) y la altura de arriba donde van la palmerita y los
  helechos (`top`).

Cómo se arma: el contorno (OUTLINE, una U al revés) se estira a lo hondo, se
pasa a una malla pareja (remesh) y se le redondean los cantos. Después se lo
come el mar: ruido y capas horizontales, siempre hacia adentro de la roca (así
el agujero nunca se achica). Al final se baja la cantidad de caras (facetas)
y se pinta cada cara.

Ejes: en Blender x = de costado, y = a lo hondo (el sentido de la carrera),
z = arriba. En el .glb (y en Godot) queda x = de costado, y = arriba, z = a lo
hondo. El agujero queda centrado en x = 0 y se pasa por y = 0.
"""
import json
import math
import os
import random

import bpy  # (primero: bpy trae bmesh y mathutils)
import bmesh  # noqa: E402
from mathutils import Vector, noise  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(ROOT, "assets", "models", "sea_arch")

# Contorno de frente (x, altura), de pata a pata: la roca por afuera y el
# agujero, en un solo trazo. La base queda bajo el agua (-1 m).
OUTLINE = [
    (-6.7, -1.0), (-6.5, 2.0), (-6.05, 4.75), (-5.6, 7.4),
    (-4.75, 9.75), (-3.35, 11.5), (-1.5, 12.4), (0.45, 12.8),
    (2.4, 12.3), (4.0, 11.1), (5.2, 9.1), (5.95, 6.45),
    (6.35, 3.45), (6.7, -1.0),
    (2.9, -1.0), (3.0, 1.2), (2.9, 3.45), (2.45, 5.25),
    (1.7, 6.6), (0.55, 7.3), (-0.65, 7.2), (-1.8, 6.4),
    (-2.6, 4.95), (-2.95, 3.0), (-3.0, 0.9), (-2.9, -1.0),
]
# El agujero de OUTLINE (desde este índice) se agranda un poco antes de
# redondear: al suavizar, las paredes del túnel se cierran hacia adentro.
HOLE_FROM = 14
HOLE_GROW = 0.35
DEPTH = 4.8
SEED = 5501

# Colores (sRGB): capas de arenisca, base mojada y pasto.
SAND_A = (0.89, 0.75, 0.60)
SAND_B = (0.82, 0.66, 0.52)
SAND_DARK = (0.72, 0.56, 0.44)
SAND_LIGHT = (0.94, 0.85, 0.71)
WET = 0.68
GRASS = (0.55, 0.73, 0.38)
MOSS = (0.68, 0.74, 0.45)
LAYER = 1.55
GROOVE = 0.4


def lin(c):
    """De sRGB (como se eligen los colores) a lineal (como se guardan)."""
    return tuple(((x + 0.055) / 1.055) ** 2.4 if x > 0.04045 else x / 12.92 for x in c[:3])


def smoothstep(a, b, x):
    t = min(max((x - a) / (b - a), 0.0), 1.0)
    return t * t * (3.0 - 2.0 * t)


def mix(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def apply_modifier(ob, kind, **props):
    m = ob.modifiers.new(kind.lower(), kind)
    for k, v in props.items():
        setattr(m, k, v)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.modifier_apply(modifier=m.name)


def outline():
    """OUTLINE con el agujero un poco más grande (ver HOLE_GROW)."""
    pts = []
    for i, (x, z) in enumerate(OUTLINE):
        if i >= HOLE_FROM and z > -0.9:
            c = Vector((0.0, 2.5))
            d = Vector((x, z)) - c
            d = d.normalized() * (d.length + HOLE_GROW)
            x, z = (c + d).x, (c + d).y
        pts.append((x, z))
    return pts


def block():
    """La U al revés estirada a lo hondo, como un objeto de Blender."""
    bm = bmesh.new()
    verts = [bm.verts.new((x, -DEPTH / 2, z)) for x, z in outline()]
    face = bm.faces.new(verts)
    ret = bmesh.ops.extrude_face_region(bm, geom=[face])
    moved = [e for e in ret["geom"] if isinstance(e, bmesh.types.BMVert)]
    bmesh.ops.translate(bm, vec=(0.0, DEPTH, 0.0), verts=moved)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new("sea_arch")
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("sea_arch", me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def erode(ob):
    """El mar se la come: ruido y capas horizontales, siempre hacia adentro."""
    me = ob.data
    me.update()
    for v in me.vertices:
        p = v.co.copy()
        n = v.normal
        side = 1.0 - abs(n.z)
        # Ruido grande (bultos y cuevitas) y chico (grano).
        big = noise.fractal(p * 0.28 + Vector((3.1, 7.7, 1.3)), 0.55, 2.0, 3)
        small = noise.noise(p * 1.1 + Vector((9.0, 2.0, 5.0)))
        carve = 0.42 * (0.5 + 0.5 * big) + 0.08 * (0.5 + 0.5 * small)
        # Las capas blandas, más comidas: un escalón cada LAYER m (un poco
        # inclinadas, como en la roca de verdad).
        layer = (p.z + 0.06 * p.x + 0.4) / LAYER
        f = layer - math.floor(layer)
        groove = GROOVE * (1.0 - smoothstep(0.0, 0.22, f)) * smoothstep(0.0, 0.5, p.z + 0.6)
        depth = carve + groove * side
        v.co = p - n * depth


def section(ob, y=0.0):
    """El corte de la roca en y (de frente): el contorno más largo, en (x, z)."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
    res = bmesh.ops.bisect_plane(bm, geom=geom, plane_co=(0.0, y, 0.0), plane_no=(0.0, 1.0, 0.0))
    cut = [e for e in res["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
    # Arma los lazos del corte.
    links = {}
    for e in cut:
        a, b = e.verts
        links.setdefault(a, []).append(b)
        links.setdefault(b, []).append(a)
    seen = set()
    loops = []
    for start in links:
        if start in seen:
            continue
        loop = [start]
        seen.add(start)
        prev, cur = None, start
        while True:
            nxt = [v for v in links[cur] if v is not prev and v not in seen]
            if not nxt:
                break
            prev, cur = cur, nxt[0]
            seen.add(cur)
            loop.append(cur)
        loops.append([(v.co.x, v.co.z) for v in loop])
    bm.free()
    return max(loops, key=len)


def simplify(poly, step=0.35):
    """Saca puntos muy juntos (el corte del remesh tiene cientos)."""
    out = [poly[0]]
    for p in poly[1:]:
        if math.dist(p, out[-1]) >= step:
            out.append(p)
    return out


def boulders(rng):
    """Piedras sueltas al pie, por afuera (no en el paso)."""
    out = []
    for side in (-1.0, 1.0):
        for k in range(3):
            r = rng.uniform(0.55, 1.0)
            x = side * rng.uniform(6.6, 7.6)
            y = rng.uniform(-2.6, 2.6)
            out.append((x, y, -0.35 + r * 0.25, r))
    for side in (-1.0, 1.0):
        # Y alguna adelante y atrás de las patas.
        r = rng.uniform(0.5, 0.75)
        out.append((side * rng.uniform(4.0, 5.6), rng.choice((-1.0, 1.0)) * rng.uniform(2.9, 3.4), -0.35 + r * 0.2, r))
    return out


def add_boulders(stones):
    objs = []
    for i, (x, y, z, r) in enumerate(stones):
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=r, location=(x, y, z))
        ob = bpy.context.active_object
        for v in ob.data.vertices:
            p = v.co
            b = noise.noise(p * 1.7 + Vector((i * 3.0, 1.0, 2.0)))
            v.co = p * (1.0 + 0.22 * b)
        ob.scale = (1.0, 0.85, 0.7)
        objs.append(ob)
    return objs


def paint(ob, rng):
    """Color de cada cara: capas de arenisca, base mojada, pasto arriba y musgo en los escalones."""
    me = ob.data
    col = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    me.color_attributes.active_color = col
    top = max(v.co.z for v in me.vertices)
    for poly in me.polygons:
        c = poly.center
        n = poly.normal
        layer = math.floor((c.z + 0.06 * c.x + 0.4) / LAYER)
        tone = SAND_A if layer % 2 == 0 else SAND_B
        if layer % 5 == 3:
            tone = SAND_LIGHT
        elif layer % 4 == 1:
            tone = SAND_DARK
        # Un poco de variación por cara (que se vean las facetas).
        tone = mix(tone, (0.0, 0.0, 0.0), rng.uniform(0.0, 0.08))
        # Mojada abajo (donde pega el agua).
        tone = mix(tone, tuple(t * WET for t in tone), 1.0 - smoothstep(0.2, 1.1, c.z))
        if n.z > 0.5 and c.z > top - 1.6:
            tone = GRASS
        elif n.z > 0.72 and c.z > 1.5 and noise.noise(c * 0.8) > -0.1:
            tone = MOSS
        rgba = (*lin(tone), 1.0)
        for li in poly.loop_indices:
            col.data[li].color = rgba


def paint_boulders(objs, rng):
    for ob in objs:
        me = ob.data
        col = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
        me.color_attributes.active_color = col
        for poly in me.polygons:
            tone = mix(SAND_DARK, (0.0, 0.0, 0.0), rng.uniform(0.0, 0.15))
            if poly.normal.z > 0.7:
                tone = mix(tone, MOSS, 0.5)
            for li in poly.loop_indices:
                col.data[li].color = (*lin(tone), 1.0)


def material():
    m = bpy.data.materials.new("rock")
    return m


def main():
    os.makedirs(OUT, exist_ok=True)
    rng = random.Random(SEED)
    reset()
    ob = block()
    # Malla pareja, cantos redondeados, comida por el mar y facetada.
    apply_modifier(ob, "REMESH", mode="VOXEL", voxel_size=0.2)
    apply_modifier(ob, "SMOOTH", factor=0.9, iterations=10)
    erode(ob)
    apply_modifier(ob, "SMOOTH", factor=0.5, iterations=2)
    # El corte (para chocar) antes de facetar: las facetas apenas lo mueven.
    profile = simplify(section(ob))
    apply_modifier(ob, "DECIMATE", decimate_type="COLLAPSE", ratio=0.06)
    for p in ob.data.polygons:
        p.use_smooth = False
    paint(ob, rng)
    stones = boulders(rng)
    rocks = add_boulders(stones)
    for r in rocks:
        bpy.context.view_layer.objects.active = r
        apply_modifier(r, "DECIMATE", decimate_type="COLLAPSE", ratio=0.5)
        r.select_set(True)
        for p in r.data.polygons:
            p.use_smooth = False
    paint_boulders(rocks, rng)
    mat = material()
    for o in [ob] + rocks:
        o.data.materials.clear()
        o.data.materials.append(mat)
    # Todo en un objeto (las piedras con la escala aplicada).
    for o in bpy.context.scene.objects:
        o.select_set(o in rocks)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    for o in bpy.context.scene.objects:
        o.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    bpy.ops.export_scene.gltf(
        filepath=os.path.join(OUT, "sea_arch.glb"), export_format="GLB", use_selection=True, export_yup=True,
        export_normals=True, export_texcoords=False, export_vertex_color="ACTIVE", export_materials="EXPORT",
        export_image_format="NONE", export_apply=True,
    )
    # Arriba, cerca de donde va la palmerita (x 1.2): lo más alto de la roca.
    top = max(v.co.z for v in ob.data.vertices if abs(v.co.x - 1.2) < 1.5 and abs(v.co.y) < 1.5)
    info = {
        # Del corte, en el juego: x de costado, y arriba.
        "profile": [[round(x, 3), round(z, 3)] for x, z in profile],
        "half_depth": DEPTH / 2,
        # Piedras: [x, y (arriba), z (a lo hondo), radio], en el juego.
        "boulders": [[round(x, 3), round(z, 3), round(-y, 3), round(r * 0.85, 3)] for x, y, z, r in stones],
        "top": round(top, 3),
    }
    with open(os.path.join(OUT, "sea_arch.json"), "w") as f:
        json.dump(info, f, indent=1)
    print("sea_arch: %d triángulos, corte de %d puntos, arriba a %.2f m" % (tris, len(profile), top))


if __name__ == "__main__":
    main()
