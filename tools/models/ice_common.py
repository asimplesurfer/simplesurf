"""Ayudas para modelar hielo con Blender (los usan ice.py y los demás
scripts de hielo de esta carpeta).

    pip install bpy pillow numpy     (Blender como módulo de Python, una vez;
                                      necesita Python 3.11)

Estilo del hielo del juego (igual que IceLook, world/pieces/lib/ice_look.gd):
pocas caras y planas (facetado, como cristal), sin contorno; nieve blanca en
las caras que miran para arriba, hielo celeste en las paredes y azul más
hondo a la altura del agua y en las caras que miran para abajo.

Cada modelo es una malla con un solo material ("ice") y el color en los
vértices: el alfa dice qué es (1 = hielo, brilla; 0 = nieve, mate). El juego
le pone su material (world/pieces/lib/ice_models.gd).

Cómo se arma un modelo: bloques (cascos convexos de puntos al azar, ver
chunk y tiers) que se juntan, se cortan con planos (cut: las caras lisas de
un hielo que se partió) y se pintan solos al exportar (export).

Ejes: en Blender z = arriba; en el .glb (y en Godot) y = arriba. El agua
está en z = 0: lo que va abajo queda hundido.
"""
import math
import os
import random

import bpy  # isort: skip (bmesh y mathutils vienen con bpy: va primero)
import bmesh  # isort: skip
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(ROOT, "assets", "models", "ice")


def hexc(h):
    return tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))


# Los mismos colores que IceLook.
SNOW = hexc("e6eff6")
SNOW_SHADE = hexc("aac8e2")
ICE_LIGHT = hexc("b4e2f0")
ICE = hexc("7cc8e4")
ICE_BLUE = hexc("4aa8d8")
ICE_DEEP = hexc("2a84c0")


def lin(c):
    """De sRGB (como se eligen los colores) a lineal (como se guardan)."""
    return tuple(((x + 0.055) / 1.055) ** 2.4 if x > 0.04045 else x / 12.92 for x in c[:3])


def mix(a, b, t):
    t = max(0.0, min(1.0, t))
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def ice_color(h01, jitter=0.0):
    """Hielo según la altura (0 = al nivel del agua, 1 = arriba de todo)."""
    c = mix(ICE_DEEP, ICE, h01 / 0.35) if h01 <= 0.35 else mix(ICE, ICE_LIGHT, (h01 - 0.35) / 0.65)
    k = 1.0 + 0.07 * jitter
    return tuple(max(0.0, min(1.0, x * k)) for x in c)


# ------------------------------------------------------------------ formas

def hull(points):
    """El casco convexo de unos puntos (un bloque facetado)."""
    bm = bmesh.new()
    for p in points:
        bm.verts.new(p)
    r = bmesh.ops.convex_hull(bm, input=bm.verts)
    extra = [g for g in r["geom_interior"] + r["geom_unused"] if isinstance(g, bmesh.types.BMVert)]
    if extra:
        bmesh.ops.delete(bm, geom=list(set(extra)), context="VERTS")
    bm.normal_update()
    return bm


def chunk(rng, size, n=16, at=(0.0, 0.0, 0.0), round_=0.35, base=None):
    """Un bloque de hielo: casco de `n` puntos al azar en una caja de medidas
    `size` (x, y, z) apoyada en `at`. `round_`: 0 = bien de caja (paredes
    rectas, como un témpano de mesa), 1 = redondeado. `base`: si se da, el
    bloque baja hasta ese z (queda hundido en el agua)."""
    sx, sy, sz = size[0] / 2.0, size[1] / 2.0, size[2]
    pts = []
    for _ in range(n):
        d = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1)))
        if d.length < 0.05:
            continue
        # Hacia la superficie de la caja (más de caja) o de la bola (más redondo).
        box = d / max(abs(d.x), abs(d.y), abs(d.z))
        ball = d.normalized()
        q = box.lerp(ball, round_) * rng.uniform(0.82, 1.0)
        pts.append(Vector((at[0] + q.x * sx, at[1] + q.y * sy, at[2] + (q.z * 0.5 + 0.5) * sz)))
    if base is not None:
        for p in list(pts):
            if p.z < at[2] + sz * 0.3:
                pts.append(Vector((p.x * 0.9 + at[0] * 0.1, p.y * 0.9 + at[1] * 0.1, base)))
    return hull(pts)


def tiers(rng, layers, sides=7, at=(0.0, 0.0), wobble=0.22, twist=0.5):
    """Un bloque por pisos: en cada piso (z, radio x, radio y, corrimiento x,
    corrimiento y) un anillo de puntos irregular; el casco de todos. Sirve
    para dar la silueta (base ancha, pared, hombro, pico)."""
    pts = []
    a0 = rng.uniform(0.0, math.tau)
    for k, layer in enumerate(layers):
        z, rx, ry = layer[0], layer[1], layer[2]
        ox = layer[3] if len(layer) > 3 else 0.0
        oy = layer[4] if len(layer) > 4 else 0.0
        for i in range(sides):
            a = a0 + k * twist + math.tau * (i + rng.uniform(-0.3, 0.3)) / sides
            r = 1.0 + rng.uniform(-wobble, wobble)
            pts.append(Vector((at[0] + ox + math.cos(a) * rx * r, at[1] + oy + math.sin(a) * ry * r, z)))
    return hull(pts)


def cut(bm, co, no):
    """Corta el bloque con un plano (saca lo que queda del lado de `no`) y
    tapa el corte: la cara lisa de un hielo que se partió."""
    geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
    r = bmesh.ops.bisect_plane(bm, geom=geom, plane_co=Vector(co), plane_no=Vector(no).normalized(), clear_outer=True)
    edges = [g for g in r["geom_cut"] if isinstance(g, bmesh.types.BMEdge)]
    if len(edges) >= 3:
        bmesh.ops.contextual_create(bm, geom=edges)
    bm.normal_update()
    return bm


def join(target, other, matrix=None):
    """Suma `other` a `target` (se pisan, no se sueldan: el hielo es opaco)."""
    me = bpy.data.meshes.new("tmp")
    other.to_mesh(me)
    if matrix is not None:
        me.transform(matrix)
    target.from_mesh(me)
    bpy.data.meshes.remove(me)
    other.free()
    target.normal_update()
    return target


def place(pos=(0.0, 0.0, 0.0), turn=0.0, scale=(1.0, 1.0, 1.0), tilt=(0.0, 0.0)):
    """Matriz para join: mover, girar (alrededor de z), inclinar y agrandar."""
    s = Matrix.Diagonal((scale[0], scale[1], scale[2], 1.0))
    r = Matrix.Rotation(turn, 4, "Z") @ Matrix.Rotation(tilt[0], 4, "X") @ Matrix.Rotation(tilt[1], 4, "Y")
    return Matrix.Translation(Vector(pos)) @ r @ s


def roughen(bm, rng, amount, keep_below=None):
    """Mueve un poco cada punto (para que dos copias no sean iguales). Los
    puntos por debajo de `keep_below` no se tocan."""
    for v in bm.verts:
        if keep_below is not None and v.co.z < keep_below:
            continue
        v.co += Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1))) * amount
    bm.normal_update()


# ---------------------------------------------------------------- exportar

def paint(bm, rng, top=None, snow_up=0.62, snow_from=0.6, water=0.0, deep_band=None):
    """El color de cada esquina de cada cara: nieve en las que miran para
    arriba (más que `snow_up`) por encima de `snow_from`; hielo en las demás,
    más hondo cerca del agua y en las que miran para abajo. Devuelve la lista
    de colores (r, g, b, a) en el orden de las esquinas."""
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bm.normal_update()
    zs = [v.co.z for v in bm.verts]
    hi = top if top is not None else max(zs)
    span = max(hi - water, 0.001)
    band = deep_band if deep_band is not None else 0.0
    cols = []
    for f in bm.faces:
        n = f.normal
        c = f.calc_center_median()
        jit = rng.uniform(-1.0, 1.0)
        snowy = n.z > snow_up and c.z > snow_from
        for loop in f.loops:
            z = loop.vert.co.z
            if snowy:
                shade = max(0.0, 1.0 - n.z) * 1.6 + 0.12 * (jit + 1.0)
                col = mix(SNOW, SNOW_SHADE, shade)
                cols.append((*col, 0.0))
                continue
            h = (z - water - band) / span
            col = ice_color(h, jit)
            if n.z < -0.25:
                # Caras que miran para abajo (aleros, techos): más azules.
                col = mix(col, ICE_BLUE, 0.55)
            elif n.z > 0.35:
                # Repisas de hielo sin nieve: más claras.
                col = mix(col, ICE_LIGHT, 0.45)
            cols.append((*col, 1.0))
    return cols


def export(bm, name, rng=None, out=OUT, **paint_args):
    """Pinta el modelo y lo guarda como <out>/<name>.glb. Devuelve cuántos
    triángulos tiene."""
    rng = rng or random.Random(hash(name) & 0xFFFF)
    cols = paint(bm, rng, **paint_args)
    return export_colored(bm, name, cols, out)


def export_colored(bm, name, cols, out=OUT):
    """Guarda una malla ya triangulada con sus colores por esquina (r, g, b,
    a en sRGB): para los modelos que se pintan a mano."""
    os.makedirs(out, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    tris = len(bm.faces)
    bm.free()
    me.update()
    col = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    col.data.foreach_set("color", [x for c in cols for x in (*lin(c), c[3])])
    me.color_attributes.active_color = col
    me.polygons.foreach_set("use_smooth", [False] * len(me.polygons))
    mat = bpy.data.materials.new("ice")
    me.materials.append(mat)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    path = os.path.join(out, name + ".glb")
    bpy.ops.export_scene.gltf(
        filepath=path, export_format="GLB", use_selection=True, export_yup=True, export_normals=True,
        export_texcoords=False, export_vertex_color="ACTIVE", export_materials="EXPORT", export_image_format="NONE",
        export_apply=True,
    )
    write_import(path)
    return tris


IMPORT = """[remap]

importer="scene"
importer_version=1
type="PackedScene"

[deps]

source_file="res://{res}"

[params]

nodes/root_type=""
nodes/root_name=""
nodes/root_script=null
nodes/apply_root_scale=true
nodes/root_scale=1.0
nodes/import_as_skeleton_bones=false
nodes/use_name_suffixes=true
nodes/use_node_type_suffixes=true
meshes/ensure_tangents=false
meshes/generate_lods=false
meshes/create_shadow_meshes=true
meshes/light_baking=1
meshes/lightmap_texel_size=0.2
meshes/force_disable_compression=false
skins/use_named_skins=true
animation/import=false
animation/fps=30
animation/trimming=false
animation/remove_immutable_tracks=true
animation/import_rest_as_RESET=false
import_script/path=""
materials/extract=0
materials/extract_format=0
materials/extract_path=""
_subresources={{}}
gltf/naming_version=2
gltf/embedded_image_handling=1
"""


def write_import(path):
    """Cómo lo importa Godot (sin tangentes, sin LOD, sin animaciones), si
    todavía no lo importó nunca. Godot completa el resto al importar."""
    target = path + ".import"
    if os.path.exists(target):
        return
    with open(target, "w", encoding="utf-8") as f:
        f.write(IMPORT.format(res=os.path.relpath(path, ROOT).replace(os.sep, "/")))
