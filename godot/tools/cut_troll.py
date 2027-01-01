# Cuts the troll out of TrollTexture.fbx into the eleven parts of a body, and writes them down for build_troll.gd.
# blender -b --factory-startup -Y -P cut_troll.py -- TrollTexture.fbx out.json
import bpy, json, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from cutter import *

src, out = sys.argv[sys.argv.index('--') + 1:][:2]
sheet = load(src)

# the joints, in metres: x is forward, y up, z to his right. They are where TROLL in fighter.gd has them
BELLY = Vector((.05, 1.8, 0))
CHEST = Vector((.05, 2.62, 0))
HEAD = Vector((.54, 3.4, 0))
NECK = (Vector((.38, 3.18, 0)), Vector((.83, .56, 0)).normalized())


def clean(bm):
    """the hem shows specks of the white paper that the skin was painted on: those corners get the leather beside them"""
    im = [i for i in bpy.data.images if i.size[0] == 2048][0]
    px = im.pixels[:]
    uv = bm.loops.layers.uv.active
    light = lambda u: max(px[(int(u.y * 2047) * 2048 + min(2047, max(0, int(u.x * 2047) + a))) * 4 + 1] for a in (-8, 0, 8))
    good, bad = [], []
    for f in bm.faces:
        pale = [q for q in f.loops if light(q[uv].uv) > .3]
        if pale:
            bad.append(f)
        else:
            good.append(f)
    print('CLEAN', len(bad), 'of', len(bm.faces))
    for f in bad: # the whole face, or it would show everything that lies between the two places
        c = f.calc_center_median()
        u = min(good, key=lambda g: (g.calc_center_median() - c).length).loops[0][uv].uv.copy()
        for i, q in enumerate(f.loops):
            q[uv].uv = u + Vector((.002 * (i % 2), .002 * (i // 2)))


whole = take(sheet, (-.475, -.255, -.02, .33), 3.75, .37, 0.0)
legs = whole.copy()
holding(legs, Vector((.3, 0, .7)))
body = whole.copy()
holding(body, Vector((.2, 2.0, .3)))
P = {}

# the torso: what is left when arms and head are off
ARM = [(Vector((0, 2.45, .63 * s)), Vector((0, .09, s)).normalized()) for s in (1, -1)]


def arm(s):
    return slit(body, *ARM[0 if s > 0 else 1], 2.3)


torso = arm(1)
holding(torso, Vector((.3, 2.6, 0)))
shut(torso, *ARM[0], .1)
body2, body = body, torso
torso = arm(-1)
holding(torso, Vector((.3, 2.6, 0)))
shut(torso, *ARM[1], .1)
body = body2
cut(torso, NECK[0], NECK[1], .1)

chest = torso.copy()
cut(chest, Vector((0, 2.2, 0)), Vector((0, -1, 0)), .12)
P['chest'] = part(chest, Matrix.Translation(-CHEST))
belly = torso.copy()
cut(belly, Vector((0, 2.2, 0)), Vector((0, 1, 0)), .12)
skirt = belly.copy()
cut(belly, Vector((0, 1.68, 0)), Vector((0, -1, 0)), .1)
P['belly'] = part(belly, Matrix.Translation(-BELLY))
cut(skirt, Vector((0, 1.68, 0)), Vector((0, 1, 0)))
clean(skirt)
P['skirt'] = part(skirt, Matrix.Translation(-BELLY))
hips = legs.copy()
cut(hips, Vector((0, 1.34, 0)), Vector((0, -1, 0)), .05)
P['hips'] = part(hips, Matrix.Translation(-BELLY))

for s, side in ((1, 'R'), (-1, 'L')):
    S, E, F = Vector((.08, 2.88, .78 * s)), Vector((-.03, 2.25, .94 * s)), Vector((.57, 1.52, .96 * s))
    a = arm(s)
    holding(a, F)
    at, n = ARM[0 if s > 0 else 1]
    shut(a, at, -n, .1)
    down, fore = (E - S).normalized(), (F - E).normalized()
    mid = (down + fore).normalized()
    u = a.copy()
    cut(u, E, mid, .16)
    P['upperarm_' + side] = part(u, shoulder(u, S, E, .4, .85, 1.16))
    cut(a, E, -mid, .16)
    fatter(a, E, F, 1.18)
    P['forearm_' + side] = part(a, bone(a, E, F, .45, .95))

    H, K, A = Vector((.03, 1.4, .36 * s)), Vector((.05, .74, .47 * s)), Vector((-.03, .16, .51 * s))
    l = legs.copy()
    cut(l, Vector((0, 0, .04 * s)), Vector((0, 0, -s)), .02)
    th = l.copy()
    cut(th, H + Vector((0, .08, 0)), Vector((0, 1, 0)), .16)
    kn = ((K - H).normalized() + (A - K).normalized()).normalized()
    cut(th, K, kn, .15)
    P['thigh_' + side] = part(th, bone(th, H, K, .33, .68))
    cut(l, K, -kn, .15)
    f = l.copy()
    cut(l, A + Vector((0, .04, 0)), Vector((0, -1, 0)), .07)
    P['shin_' + side] = part(l, bone(l, K, A, .32, .58))
    cut(f, A + Vector((0, .04, 0)), Vector((0, 1, 0)), .07)
    P['foot_' + side] = part(f, Matrix.Diagonal((1, .13 / .16, 1, 1)) @ Matrix.Translation(-A))

small = whole.copy()
cut(small, NECK[0], -NECK[1], .1)
only(small, lambda c: c.y > 2.5)
holding_all = [c for c in islands(small) if max(v.co.y for v in c) > 3.0 and max(abs(v.co.z) for v in c) < .5]
keep = {v for c in holding_all for v in c}
bmesh.ops.delete(small, geom=[v for v in small.verts if v not in keep], context='VERTS')
P['head_small'] = part(small, Matrix.Translation(-HEAD))

# the large head with the hooked nose, on the same neck
big = take(sheet, (-.505, -.335, -.19, -.015), .79, .0, 0.0)
m = Matrix.Translation((.04, -.41, 0))
for v in big.verts:
    v.co = m @ v.co
at = Vector((-.2, -.2, 0))
cut(big, at, -NECK[1], .22)
c = Vector((-.16, -.22, 0))
for v in big.verts: # the neck gets narrower where it goes into the chest
    r = v.co - c
    t = r.dot(NECK[1])
    v.co = c + NECK[1] * t + (r - NECK[1] * t) * (.72 + .28 * smooth(-.05, .3, t))
P['head'] = part(big, Matrix.Identity(4))

json.dump(P, open(out, 'w'))
