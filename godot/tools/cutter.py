# What cut_troll.py and cut_men.py share: taking a model apart at its joints, and closing the cuts.
import bpy, bmesh, math
from mathutils import Vector, Matrix, Quaternion


def load(src):
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete()
    bpy.ops.import_scene.fbx(filepath=src)
    o = [o for o in bpy.data.objects if o.type == 'MESH'][0]
    o.data.transform(o.matrix_world)
    return o


def take(sheet, box, size, mid, low, rounder=1, centre=None, k=None):
    """all pieces that lie inside this box of the sheet, rounded, in metres"""
    bm = bmesh.new()
    bm.from_mesh(sheet.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    for c in islands(bm):
        if not all(box[0] < v.co.x < box[1] and box[2] < v.co.z < box[3] for v in c):
            bmesh.ops.delete(bm, geom=c, context='VERTS')
    me = bpy.data.meshes.new('t')
    bm.to_mesh(me)
    o = bpy.data.objects.new('t', me)
    bpy.context.scene.collection.objects.link(o)
    m = o.modifiers.new('s', 'SUBSURF')
    m.levels = rounder
    me = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    bm = bmesh.new()
    bm.from_mesh(me)
    lo = [min(v.co[i] for v in bm.verts) for i in range(3)]
    hi = [max(v.co[i] for v in bm.verts) for i in range(3)]
    k = k or size / (hi[2] - lo[2])
    if centre: # where the middle of the body and the ground are in the sheet
        lo = hi = centre
    for v in bm.verts:
        x, y, z = v.co
        v.co = Vector((-(y - (lo[1] + hi[1]) / 2) * k + mid, (z - lo[2]) * k + low, -(x - (lo[0] + hi[0]) / 2) * k))
    bm.normal_update()
    nl = bm.verts.layers.float_vector.new('n')
    for v in bm.verts:
        v[nl] = v.normal
    return bm


def islands(bm):
    seen, l = set(), []
    for v in bm.verts:
        if v in seen:
            continue
        st, c = [v], []
        seen.add(v)
        while st:
            a = st.pop()
            c.append(a)
            for e in a.link_edges:
                b = e.other_vert(a)
                if b not in seen:
                    seen.add(b)
                    st.append(b)
        l.append(c)
    return l


def cut(bm, at, n, cap=0.0, only=None):
    """takes away what lies on the side of n, and closes the hole with a dome this high"""
    geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
    bmesh.ops.bisect_plane(bm, geom=geom, plane_co=at, plane_no=n, clear_outer=True, dist=1e-6)
    if cap <= 0.0:
        return
    nl = bm.verts.layers.float_vector['n']
    uv = bm.loops.layers.uv.active
    rim = [e for e in bm.edges if len(e.link_faces) == 1 and all(abs((v.co - at).dot(n)) < 1e-4 for v in e.verts)]
    if not rim:
        print('no rim at', at)
        return
    vs = {v for e in rim for v in e.verts}
    c = sum((v.co for v in vs), Vector()) / len(vs)
    rings = {v: [v] for v in vs}
    N = 4
    for v in vs:
        for j in range(1, N):
            a = j / N * math.pi / 2
            w = bm.verts.new(c + (v.co - c) * math.cos(a) + n * cap * math.sin(a))
            w[nl] = ((v.co - c).normalized() * math.cos(a) + n * math.sin(a)).normalized()
            rings[v].append(w)
    top = bm.verts.new(c + n * cap)
    top[nl] = n
    for e in rim:
        f = e.link_faces[0]
        l = [q for q in f.loops if q.edge == e][0]
        a, b = l.link_loop_next.vert, l.vert # the other way round than in the face beside it
        ua, ub = l.link_loop_next[uv].uv.copy(), l[uv].uv.copy()
        for j in range(N):
            quad = [(a, ua, j), (b, ub, j)] + ([(b, ub, j + 1), (a, ua, j + 1)] if j < N - 1 else [])
            pts = [rings[q[0]][q[2]] for q in quad] + ([top] if j == N - 1 else [])
            us = [q[1] for q in quad] + ([(ua + ub) / 2] if j == N - 1 else [])
            try:
                g = bm.faces.new(pts)
            except ValueError:
                continue
            g.smooth = True
            for q, u in zip(g.loops, us):
                q[uv].uv = u


def only(bm, ok):
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if not ok(f.calc_center_median())], context='FACES')
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context='VERTS')


def holding(bm, p):
    """only the piece that has the corner next to p"""
    near = min(bm.verts, key=lambda v: (v.co - p).length)
    for c in islands(bm):
        if near not in c:
            bmesh.ops.delete(bm, geom=c, context='VERTS')


def part(bm, M):
    """corners, normals, places in the picture, triangles"""
    nl = bm.verts.layers.float_vector['n']
    uv = bm.loops.layers.uv.active
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    N = M.to_3x3().inverted().transposed()
    at, v, n, t, ix = {}, [], [], [], []
    for f in bm.faces:
        for l in reversed(f.loops): # Godot counts the corners the other way round
            p, q, u = M @ l.vert.co, (N @ Vector(l.vert[nl])).normalized(), l[uv].uv
            k = tuple(round(a, 5) for a in (*p, *q, *u))
            if k not in at:
                at[k] = len(at)
                v += list(p)
                n += list(q)
                t += [u.x, 1.0 - u.y]
            ix.append(at[k])
    print('PART', len(ix) // 3, 'triangles', [round(min(v[i::3]), 2) for i in range(3)], [round(max(v[i::3]), 2) for i in range(3)])
    return {'v': [round(a, 5) for a in v], 'n': [round(a, 4) for a in n], 't': [round(a, 6) for a in t], 'i': ix}


def smooth(a, b, x):
    x = min(1.0, max(0.0, (x - a) / (b - a)))
    return x * x * (3 - 2 * x)


def shoulder(bm, a, b, top, length, thick, lo=-.1, hi=.45):
    """like bone(), but the shoulder itself stays as it sits on the chest, and only the arm below it turns.
    lo, hi: between these distances from the joint it bends. Before the elbow it has to be done"""
    d = b - a
    u = d.normalized()
    q = d.rotation_difference(Vector((0, -1, 0)))
    nl = bm.verts.layers.float_vector['n']
    for v in bm.verts:
        r = v.co - a
        t = r.dot(u)
        w = smooth(lo, hi, t)
        side = r - u * t
        r = side * (1 + (thick - 1) * w) + u * t * (length / d.length if t > 0 else 1)
        p = Quaternion().slerp(q, w)
        v.co = p @ r
        v[nl] = p @ Vector(v[nl])
    return Matrix.Translation((0, top, 0))


def fatter(bm, a, b, k):
    u = (b - a).normalized()
    for v in bm.verts:
        r = v.co - a
        v.co = a + u * r.dot(u) + (r - u * r.dot(u)) * k


def bone(bm, a, b, top, length):
    """turns the limb from a to b so that it hangs straight down from height top, as long as the bone in the game"""
    d = b - a
    u = d.normalized()
    for v in bm.verts: # only below the joint, or a shoulder would grow upwards
        t = (v.co - a).dot(u)
        if t > 0.0:
            v.co += u * t * (length / d.length - 1.0)
    turn = d.rotation_difference(Vector((0, -1, 0))).to_matrix().to_4x4()
    return Matrix.Translation((0, top, 0)) @ turn @ Matrix.Translation(-a)


def shut(b, at, n, high):
    """nothing to take away any more, only the hole in this plane to close"""
    hidden = [v for v in b.verts if (v.co - at).dot(n) > 1e-4]
    for v in hidden:
        v.co -= n * 100
    cut(b, at, n, high)
    for v in hidden:
        if v.is_valid:
            v.co += n * 100


def slit(body, at, n, low):
    """opens the body in this plane, but only above this height: further down the arm hangs free"""
    b = body.copy()
    bmesh.ops.bisect_plane(b, geom=b.verts[:] + b.edges[:] + b.faces[:], plane_co=at, plane_no=n, dist=1e-6)
    bmesh.ops.split_edges(b, edges=[e for e in b.edges if all(abs((v.co - at).dot(n)) < 1e-4 and v.co.y > low for v in e.verts)])
    return b
