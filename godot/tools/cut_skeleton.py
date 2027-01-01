# Takes the skeleton in SkeletonTexture.fbx apart into the bones of the eleven parts of a body. Its bones are separate pieces
# already, so almost nothing has to be cut. The jaw comes off the skull, so that it can bite. Rags are kept apart from bone.
# blender -b --factory-startup -Y -P cut_skeleton.py -- SkeletonTexture.fbx out.json
# then build_model.gd -- out.json skeleton SkeletonTexture.png
import bpy, json, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from cutter import *

src, out = sys.argv[sys.argv.index('--') + 1:][:2]
P = {}
whole = take(load(src), (-1, 1, -1, 1), 1.8, 0.0, 0.0, 0)

# the joints, where BONES in fighter.gd has them (which stands a centimetre higher)
HEAD, CHEST, BELLY = Vector((.04, 1.64, 0)), Vector((0, 1.34, 0)), Vector((0, 1.02, 0))


def pick(ok):
    """the pieces whose box (low corner, high corner) is the one asked for"""
    bm = whole.copy()
    for c in islands(bm):
        lo = Vector([min(v.co[i] for v in c) for i in range(3)])
        hi = Vector([max(v.co[i] for v in c) for i in range(3)])
        rag = sum(1 for e in {e for v in c for e in v.link_edges} if len(e.link_faces) == 1) > 5
        if not ok(lo, hi, rag):
            bmesh.ops.delete(bm, geom=c, context='VERTS')
    return bm


def put(name, bm, M):
    print(name, end=' ')
    P[name] = part(bm, M)


head = pick(lambda lo, hi, rag: hi.y > 1.75)
A, B = Vector((.049, 1.606, 0)), Vector((.17, 1.553, 0)) # between the upper teeth and the lower jaw
n = Vector(((B - A).y, -(B - A).x, 0)).normalized() # downwards
jaw = head.copy()
cut(head, A, n, .004)
cut(jaw, A, -n, .004)
holding(jaw, Vector((.15, 1.53, 0)))
put('head', head, Matrix.Translation(-HEAD))
HINGE = Vector((.035, 1.61, 0))
put('jaw', jaw, Matrix.Translation(-HINGE))

spine = lambda lo, hi, rag: hi.y > 1.6 and lo.y < 1
trunk = pick(lambda lo, hi, rag: spine(lo, hi, rag) or not rag and lo.y > 1.4 and hi.y < 1.56 and max(abs(lo.z), abs(hi.z)) < .22)
chest = trunk.copy()
at = Vector((0, 1.14, 0))
cut(chest, at, Vector((0, -1, 0)), .012)
put('chest', chest, Matrix.Translation(-CHEST))
cut(trunk, at, Vector((0, 1, 0)), .012)
put('belly', trunk, Matrix.Translation(-BELLY))
put('chest_rag', pick(lambda lo, hi, rag: rag and lo.y > 1.1 and lo.z > -.3), Matrix.Translation(-CHEST))
put('belly_rag', pick(lambda lo, hi, rag: rag and lo.y < .6), Matrix.Translation(-BELLY))


def fist(bm):
    """the fingers close round a handle"""
    nl = bm.verts.layers.float_vector['n']
    r, y0, z0 = .03, 1.475, .815
    for v in bm.verts:
        t = abs(v.co.z) - z0
        if t <= 0 or v.co.x > .06:
            continue
        a, s, h = min(3.3, t / r), math.copysign(1, v.co.z), v.co.y - y0
        v.co = Vector((v.co.x, y0 - r + (r + h) * math.cos(a), s * (z0 + (r + h) * math.sin(a))))
        v[nl] = Quaternion((1, 0, 0), a * s) @ Vector(v[nl])


for s, side in ((1, 'R'), (-1, 'L')):
    mine = lambda lo, hi: lo.z * s > 0 and hi.z * s > 0
    far = lambda lo, hi: max(abs(lo.z), abs(hi.z))
    S_, E, F = Vector((-.035, 1.49, .2 * s)), Vector((-.02, 1.49, .497 * s)), Vector((.01, 1.475, .83 * s))
    a = pick(lambda lo, hi, rag: not rag and mine(lo, hi) and lo.y > 1.4 and far(lo, hi) > .3)
    u = a.copy()
    cut(u, E, Vector((0, 0, s)), .01)
    put('upperarm_' + side, u, bone(u, S_, E, .14, .3))
    cut(a, E, Vector((0, 0, -s)), .01)
    fist(a)
    put('forearm_' + side, a, bone(a, E, F, .17, .34))

    H, K, A = Vector((-.01, .92, .12 * s)), Vector((-.01, .5, .115 * s)), Vector((-.045, .045, .13 * s))
    th = pick(lambda lo, hi, rag: not rag and mine(lo, hi) and .4 < lo.y < .6 and hi.y < 1)
    put('thigh_' + side, th, bone(th, H, K, .21, .44))
    l = pick(lambda lo, hi, rag: not rag and mine(lo, hi) and lo.y < .2)
    f = l.copy()
    low = A + Vector((0, .045, 0))
    cut(l, low, Vector((0, -1, 0)), .01)
    put('shin_' + side, l, bone(l, K, A, .23, .433))
    cut(f, low, Vector((0, 1, 0)), .01)
    put('foot_' + side, f, Matrix.Translation(-A))

json.dump(P, open(out, 'w'))
print('the jaw turns round', HINGE - HEAD) # JAW in scripts/bones.gd
