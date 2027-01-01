# Cuts the goblin out of GoblinTexture.fbx into the eleven parts of a body. The rags round the hips and over the shoulder
# are kept apart, so that both their sides can be seen.
# blender -b --factory-startup -Y -P cut_goblin.py -- GoblinTexture.fbx out.json
# then build_model.gd -- out.json goblin GoblinTexture.png
import bpy, json, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from cutter import *

src, out = sys.argv[sys.argv.index('--') + 1:][:2]
P = {}
K_ = .72 # he is 1.3 m tall. All places below are measured on a model of 1.8 m
V = lambda x, y, z: Vector((x, y, z)) * K_
sheet = load(src)
im = [i for i in bpy.data.images if i.size[0] == 2048][0]
px = im.pixels[:]
whole = take(sheet, (-1, 1, -1, 1), 1.8 * K_, .15 * K_, 0.0, 0)


def skin(f, uv):
    """his hide is green, the rags are grey and brown"""
    s = [0.0, 0.0, 0.0]
    for t in [(1 / 3, 1 / 3, 1 / 3), (.6, .2, .2), (.2, .6, .2), (.2, .2, .6)]:
        u = sum((l[uv].uv * k for l, k in zip(f.loops, t)), Vector((0, 0))) if len(f.loops) == 3 else sum((l[uv].uv for l in f.loops), Vector((0, 0))) / len(f.loops)
        i = (min(2047, int(u.y * 2048)) * 2048 + min(2047, int(u.x * 2048))) * 4
        s = [a + b for a, b in zip(s, px[i:i + 3])]
    return s[1] - s[2] > .07 * s[1]


def some(ok):
    """the pieces of the model this is true for. ok: how many corners, lowest and highest corner of the piece"""
    bm = whole.copy()
    for c in islands(bm):
        lo = Vector([min(v.co[i] for v in c) for i in range(3)]) / K_
        hi = Vector([max(v.co[i] for v in c) for i in range(3)]) / K_
        if not ok(len(c), lo, hi):
            bmesh.ops.delete(bm, geom=c, context='VERTS')
    return bm


def sort(bm, want):
    b = bm.copy()
    uv = b.loops.layers.uv.active
    bmesh.ops.delete(b, geom=[f for f in b.faces if skin(f, uv) != want], context='FACES')
    bmesh.ops.delete(b, geom=[v for v in b.verts if not v.link_faces], context='VERTS')
    return b


def without(bm, gone):
    """takes corners away before a cut, so that the cut closes one hole and not two"""
    b = bm.copy()
    bmesh.ops.delete(b, geom=[v for v in b.verts if gone(v.co / K_)], context='VERTS')
    return b


def put(name, bm, M):
    print(name, end=' ')
    P[name] = part(bm, M)


body = some(lambda n, lo, hi: n > 1000)
teeth = some(lambda n, lo, hi: n < 30)
sash = some(lambda n, lo, hi: 100 < n < 400)
below = some(lambda n, lo, hi: 400 < n < 1000)

HIP, WAIST, NECK = V(0, .785, 0), V(0, 1.05, 0), V(.16, 1.51, 0)
CHEST, BELLY, HEAD = V(0, 1.26, 0), V(0, .9, 0), V(.305, 1.625, 0)
face = Vector((.93, .364, 0)).normalized() # the way the neck looks
ARM = [(V(.0, 1.44, .235 * s), Vector((0, .12, s)).normalized()) for s in (1, -1)]

armless = without(body, lambda q: abs(q.z) > .3 and q.y < 1.56)
head = armless.copy()
cut(head, NECK, -face, .025)
holding(head, V(.4, 1.6, 0))
me = bpy.data.meshes.new('t')
teeth.to_mesh(me)
nl = head.verts.layers.float_vector['n']
head.from_mesh(me)
put('head', head, Matrix.Translation(-HEAD))

torso = armless.copy()
cut(torso, NECK, face, .02)
for at, n in ARM:
    cut(torso, at, n, .03)
chest = torso.copy()
cut(chest, WAIST, Vector((0, -1, 0)), .02)
put('chest', chest, Matrix.Translation(-CHEST))
belly = torso.copy()
cut(belly, WAIST, Vector((0, 1, 0)), .02)
put('belly', belly, Matrix.Translation(-BELLY)) # with the outer rags
put('belly_rag', sort(below, False), Matrix.Translation(-BELLY))
put('chest_rag', sash, Matrix.Translation(-CHEST))


def fist(bm):
    """the fingers close round a handle"""
    nl = bm.verts.layers.float_vector['n']
    r, y0, z0 = .026, 1.425 * K_, .84 * K_
    for v in bm.verts:
        t = abs(v.co.z) - z0
        if t <= 0:
            continue
        a, s, h = min(3.0, t / r), math.copysign(1, v.co.z), v.co.y - y0
        v.co = Vector((v.co.x, y0 - r + (r + h) * math.cos(a), s * (z0 + (r + h) * math.sin(a))))
        v[nl] = Quaternion((1, 0, 0), a * s) @ Vector(v[nl])


for i, s in enumerate((1, -1)):
    side = 'R' if s > 0 else 'L'
    S_, E, F = V(-.02, 1.46, .27 * s), V(-.01, 1.425, .5 * s), V(.03, 1.40, .85 * s)
    at, n = ARM[i]
    a = without(body, lambda q: abs(q.z) < .36 and q.y > 1.57)
    cut(a, at, -n, .03)
    holding(a, F)
    u = a.copy()
    cut(u, E, Vector((0, 0, s)), .03)
    put('upperarm_' + side, u, shoulder(u, S_, E, .1, .2, 1.0, -.06, .14))
    cut(a, E, Vector((0, 0, -s)), .03)
    fist(a)
    put('forearm_' + side, a, bone(a, E, F, .135, .27))

    H, K, A = V(.03, .8, .135 * s), V(.035, .47, .16 * s), V(-.075, .1, .19 * s)
    l = sort(below, True)
    cut(l, V(0, .68, 0), Vector((0, 1, 0)), .1)
    cut(l, V(0, 0, .004 * s), Vector((0, 0, -s)))
    holding(l, K)
    th = l.copy()
    kn = ((K - H).normalized() + (A - K).normalized()).normalized()
    cut(th, K, kn, .03)
    put('thigh_' + side, th, bone(th, H, K, .12, .25))
    cut(l, K, -kn, .03)
    f = l.copy()
    low = A + V(0, .05, 0)
    cut(l, low, Vector((0, -1, 0)), .02)
    put('shin_' + side, l, bone(l, K, A, .125, .25))
    cut(f, low, Vector((0, 1, 0)), .02)
    put('foot_' + side, f, Matrix.Translation(-A))

json.dump(P, open(out, 'w'))
