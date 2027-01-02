# Cuts the four bodies of the men (BodyTexture.fbx, and the fat, the muscular and the skinny one) into eleven parts each,
# takes the six heads of HeadTextures.fbx apart, and grows hair and beards on them. Writes it all down for build_model.gd.
# blender -b --factory-startup -Y -P cut_men.py -- <folder of the .fbx files> out.json
import bpy, json, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from cutter import *

folder, out = sys.argv[sys.argv.index('--') + 1:][:2]
P = {}

# ------------------------------------------------------------ the bodies
# on: how far forward, so that all necks are in the same place. arm: where the arm comes off, at the armpit. leg: a point of the
# cut at the hip. neck: how high the collar is. Then the joints of the right side: shoulder, elbow, fist, hip, knee, ankle
BODIES = {
    '': dict(file='BodyTexture', on=.02, arm=.19, leg=.105, hip=.9, neck=1.615, j=[(-.03, 1.48, .236), (-.055, 1.228, .338), (.05, .948, .485), (.02, .92, .105), (-.015, .5, .14), (-.055, .045, .19)]),
    'fat_': dict(file='FatBodyTexture', on=.055, arm=.238, leg=.14, hip=.912, neck=1.615, j=[(-.034, 1.48, .288), (-.033, 1.256, .354), (.119, .952, .49), (.044, .92, .145), (.006, .506, .18), (-.03, .045, .221)]),
    'muscular_': dict(file='MuscularBodyTexture', on=.006, arm=.222, leg=.12, hip=.931, neck=1.615, j=[(-.038, 1.48, .283), (-.068, 1.252, .331), (.072, .945, .47), (.014, .92, .121), (.002, .535, .152), (-.043, .045, .198)]),
    'skinny_': dict(file='SkinnyBodyTexture', on=.01, arm=.15, leg=.085, hip=.935, neck=1.615, j=[(-.041, 1.48, .185), (-.06, 1.263, .24), (.037, .952, .363), (0, .92, .083), (-.046, .505, .117), (-.07, .045, .162)]),
}
BELLY, CHEST = Vector((0, 1.03, 0)), Vector((0, 1.35, 0))
I = Matrix.Identity(4)


def size(bm):
    """cubic metres, for the weight"""
    return sum(f.verts[0].co.dot(a.co.cross(b.co)) for f in bm.faces for a, b in zip(f.verts[1:], f.verts[2:])) / 6


def keep(bm, ok):
    """shirt, trousers, hands and feet can be pieces of their own. Only those stay that ok() wants: it gets all corners of one"""
    for c in islands(bm):
        if not ok([v.co for v in c]):
            bmesh.ops.delete(bm, geom=c, context='VERTS')


def cut_body(pre, file, on, arm, leg, hip, neck, j):
    """the joints are where MAN in fighter.gd has them"""
    for i in list(bpy.data.images): # or the skin of the last one is taken for that of this one
        bpy.data.images.remove(i)
    sheet = load(os.path.join(folder, file + '.fbx'))
    im = [i for i in bpy.data.images if i.size[0] == 2048][0]
    px = im.pixels[:]
    body = take(sheet, (-1, 1, -1, 1), 1.863, 0.0, 0.0, 0)
    for v in body.verts: # the middle of his back to where the game has it
        v.co.x += on
    keep(body, lambda l: len(l) > 9)

    def bare(f, uv):
        """skin is red, the linen he wears is grey"""
        u = sum((l[uv].uv for l in f.loops), Vector((0, 0))) / len(f.loops)
        i = (min(2047, int(u.y * 2048)) * 2048 + min(2047, int(u.x * 2048))) * 4
        return px[i] - px[i + 2] > .28 * px[i]

    def put(name, bm, M):
        """cloth and skin apart, so that each can have its own colour"""
        vol = abs(size(bm))
        for end, want in (('', False), ('_bare', True)):
            b = bm.copy()
            uv = b.loops.layers.uv.active
            bmesh.ops.delete(b, geom=[f for f in b.faces if bare(f, uv) != want], context='FACES')
            bmesh.ops.delete(b, geom=[v for v in b.verts if not v.link_faces], context='VERTS')
            if len(b.faces) > 6:
                print(pre + name + end, end=' ')
                P[pre + name + end] = part(b, M)
                P[pre + name + end]['size'] = vol

    ARM = [(Vector((0, 1.40, arm * s)), Vector((0, .1, s)).normalized()) for s in (1, -1)]
    torso = body
    is_arm = lambda l, s: sum(q.z * s for q in l) / len(l) > arm and sum(q.y for q in l) / len(l) > .8
    for at, n in ARM:
        torso = slit(torso, at, n, 1.25)
        keep(torso, lambda l: not is_arm(l, n.z))
        shut(torso, at, n, .03)
    cut(torso, Vector((0, neck, 0)), Vector((0, 1, 0)), .02)
    chest = torso.copy()
    cut(chest, Vector((0, 1.15, 0)), Vector((0, -1, 0)), .03)
    put('chest', chest, Matrix.Translation(-CHEST))
    belly = torso.copy()
    cut(belly, Vector((0, 1.15, 0)), Vector((0, 1, 0)), .03)
    for s in (1, -1):
        cut(belly, Vector((0, hip, leg * s)), Vector((0, -.86, .5 * s)).normalized(), .05)
    put('belly', belly, Matrix.Translation(-BELLY))

    for s, side in ((1, 'R'), (-1, 'L')):
        S, E, F, H, K, A = [Vector((x, y, z * s)) for x, y, z in j]
        at, n = ARM[0 if s > 0 else 1]
        a = slit(body, at, n, 1.25)
        keep(a, lambda l: is_arm(l, s))
        shut(a, at, -n, .03)
        mid = ((E - S).normalized() + (F - E).normalized()).normalized()
        u = a.copy()
        cut(u, E, mid, .045)
        put('upperarm_' + side, u, shoulder(u, S, E, .14, .3, 1.0))
        cut(a, E, -mid, .045)
        put('forearm_' + side, a, bone(a, E, F, .17, .34))

        l = body.copy()
        cut(l, Vector((0, hip, leg * s)), Vector((0, .86, -.5 * s)).normalized())
        cut(l, Vector((0, 0, .004 * s)), Vector((0, 0, -s)))
        keep(l, lambda l: min(q.y for q in l) < .6)
        shut(l, Vector((0, hip, leg * s)), Vector((0, .86, -.5 * s)).normalized(), .05)
        th = l.copy()
        kn = ((K - H).normalized() + (A - K).normalized()).normalized()
        cut(th, K, kn, .05)
        put('thigh_' + side, th, bone(th, H, K, .21, .44))
        cut(l, K, -kn, .05)
        f = l.copy()
        low = A + Vector((0, .05, 0))
        cut(l, low, Vector((0, -1, 0)), .03)
        put('shin_' + side, l, bone(l, K, A, .23, .433))
        cut(f, low, Vector((0, 1, 0)), .03)
        put('foot_' + side, f, Matrix.Translation(-A))


for pre in BODIES:
    cut_body(pre, **BODIES[pre])

# ------------------------------------------------------------ the heads
sheet = load(os.path.join(folder, 'HeadTextures.fbx'))
K_ = 1.08
# name, where on the sheet: left, right, low, high; height of the eyes on the sheet, how far apart they are, height of the mouth
HEADS = [('gaunt', -.5, -.25, 0, 1, 195, .037, 303), ('broken', -.15, .15, 0, 1, 197, .041, 299), ('old', .25, .6, 0, 1, 197, .038, 301),
    ('fat', -.6, -.2, -1, 0, 680, .042, 784), ('scarred', -.15, .15, -1, 0, 677, .037, 785), ('young', .25, .6, -1, 0, 677, .039, 787)]
PX = 1.04 / 1500


def grow(bm, much, low=-.006):
    """a shell over that part of the head where much(corner) is above 0. Its edge goes under the skin"""
    b = bm.copy()
    nl = b.verts.layers.float_vector['n']
    w = {v: much(v.co) for v in b.verts}
    bmesh.ops.delete(b, geom=[f for f in b.faces if max(w[v] for v in f.verts) <= 0.0], context='FACES')
    bmesh.ops.delete(b, geom=[v for v in b.verts if not v.link_faces], context='VERTS')
    for v in b.verts:
        q = v.co
        rough = 1 + .28 * math.sin(q.x * 90 + q.y * 40) * math.sin(q.z * 110 - q.y * 60)
        v.co = q + Vector(v[nl]) * (low + (w[v] * rough if w[v] > 0 else 0))
    b.normal_update()
    for v in b.verts:
        v[nl] = v.normal
    return b


def along(pts, x):
    for (a, p), (b, q) in zip(pts, pts[1:]):
        if x <= b:
            return p + (q - p) * max(0.0, (x - a) / (b - a))
    return pts[-1][1]


def ear(q):
    return abs(q.z) > .079 and -.075 < q.x < .01 and -.05 < q.y < .05


for name, x0, x1, y0, y1, eye, apart, mouth in HEADS:
    mid = (x0 + x1) / 2
    bm = take(sheet, (x0, x1, y0, y1), 0, -.022, 0, 1, (0, 0, 0), K_)
    zs = [v.co.z for v in bm.verts if not ear(v.co)]
    top = max(v.co.y for v in bm.verts)
    c = sum(v.co.z for v in bm.verts if v.co.y > top - .03) / max(1, len([1 for v in bm.verts if v.co.y > top - .03]))
    up = .025 - (500 - eye) * PX * K_
    for v in bm.verts:
        v.co += Vector((0, up, -c))
    wide = .084 if name == 'fat' else .066
    for v in bm.verts: # the neck goes down into the collar
        q = v.co
        back = .055 * smooth(.02, .1, -q.x) # the nape flares out further up
        t = smooth(.112 - back, .165 - back, -q.y)
        r = Vector((q.x + .045, 0, q.z))
        if t > 0 and r.length > wide and q.x < .07:
            k = 1 + (wide / r.length - 1) * t
            v.co = Vector((r.x * k - .045, q.y, r.z * k))
    print('head_' + name, 'mouth', round(.025 + (eye - mouth) * PX * K_, 3), end=' ')
    P['head_' + name] = part(bm.copy(), I)
    P['head_' + name]['eye'] = [apart, .025, round(.025 + (eye - mouth) * PX * K_, 4)]
    m = .025 + (eye - mouth) * PX * K_
    fat = .012 if name == 'fat' else 0

    LINE = [(-.14, -.085), (-.075, -.08), (-.045, .035), (0, .048), (.05, .062), (.075, .1), (.14, .1)]
    short = lambda q: 0 if ear(q) else .006 + .009 * smooth(0, .04, q.y - along(LINE, q.x)) if q.y > along(LINE, q.x) else 0
    P['hair_' + name + '_short'] = part(grow(bm, short), I)
    LONG = [(-.14, -.175), (-.05, -.175), (-.035, .0), (.01, .03), (.055, .07), (.08, .104), (.14, .104)]
    long_ = lambda q: 0 if ear(q) and q.x > -.03 else .009 + .02 * smooth(0, .05, q.y - along(LONG, q.x)) if q.y > along(LONG, q.x) else 0
    P['hair_' + name + '_long'] = part(grow(bm, long_), I)

    def chin(q):
        """how far this spot lies inside the beard"""
        top = along([(-.02, .01), (.01, -.005), (.04, m + .012), (.06, m + .006), (.085, m - .014), (.2, m - .014)], q.x)
        lip = m + .01 < q.y < m + .024 and abs(q.z) < .034 and q.x > .07 # the moustache
        d = min(top - q.y, q.x + .012, q.y + .128 + fat)
        return max(d, .008 if lip else -1)
    P['beard_' + name + '_short'] = part(grow(bm, lambda q: .005 + .005 * smooth(0, .02, chin(q)) if chin(q) > 0 else 0, -.004), I)
    b = grow(bm, lambda q: .006 + .012 * smooth(0, .03, chin(q)) if chin(q) > 0 else 0, -.004)
    for v in b.verts: # and hangs down from the chin
        q = v.co
        t = smooth(.02, .09, q.x) * smooth(-m + .015, .125, -q.y)
        v.co = Vector((q.x - .01 * t, q.y - .075 * t * (1 - min(1, abs(q.z) / .075) ** 2), q.z * (1 - .25 * t)))
    b.normal_update()
    nl = b.verts.layers.float_vector['n']
    for v in b.verts:
        v[nl] = v.normal
    P['beard_' + name + '_long'] = part(b, I)

json.dump(P, open(out, 'w'))
