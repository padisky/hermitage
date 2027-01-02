"""Sounds of rope: hemp that creaks under a load, strands that give way, the snap, and a slack rope that is cut through.
Run: python godot/tools/make_rope_sounds.py   (needs nothing but Python)

How it is made: under a load the strands of a rope stick to each other and slip, over and over. Every slip is a tiny knock with
a bit of rubbing in it, the longer it stuck the harder. All knocks go through a few short, dull resonances: that is the rope."""
import math
import os
import random
import sys

here = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(here, "make_sounds.py"), encoding="utf8").read()
exec(compile(src[:src.index("def timber")].replace("__file__", repr(os.path.join(here, "make_sounds.py"))), "make_sounds.py", "exec"))
U = random.uniform


def ring_in(x, l):
    """x makes something resonate: [pitch, seconds it rings on, loudness, how far the pitch has climbed at the end]"""
    o = [0.0] * len(x)
    for f, d, g, up in l:
        r = math.exp(-1 / (d * SR))
        r2 = r * r
        k = g * .5 * math.sin(6.2832 * f / SR)
        y1 = y2 = 0.0
        n = len(x)
        for i in range(0, n, 64):
            c = 2 * r * math.cos(6.2832 * f * (1 + (up - 1) * i / n) / SR)
            for j in range(i, min(n, i + 64)):
                y = x[j] + c * y1 - r2 * y2
                y2 = y1
                y1 = y
                o[j] += y * k
    return o


def slips(a, t0, s, r0, r1, loud, rough=.17):
    """one long creak: slips that follow each other at r0, at last r1 times a second, never quite evenly"""
    t = 0.0
    mid = U(.35, .65)
    lean = U(.7, 1.5)
    while t < s:
        u = t / s
        r = r0 + (r1 - r0) * u ** lean
        wait = max(.3, random.gauss(1, rough))
        e = min(1, u / mid, (1 - u) / (1 - mid)) ** .55
        g = loud * e * wait ** 1.6 * U(.6, 1)
        o = int((t0 + t) * SR)
        w = int(U(.00013, .00034) * SR)
        for i in range(w): # the knock
            if o + i < len(a):
                a[o + i] += g * math.sin(math.pi * i / w)
        mix(a, noise(.007, U(.0008, .0022)), t0 + t, g * .3) # fibres that rub
        t += wait / r


def yarn(g=1.0):
    """a single yarn of the rope breaks: a dry tick"""
    return [v * g for v in high(low(noise(.012, U(.0006, .0014)), U(3500, 7000)), 1300)]


def put(name, a, loud, fade=.03):
    """as loud as that in its loudest twentieth of a second. Peaks are rounded off"""
    w = SR // 20
    top = max(math.sqrt(sum(v * v for v in a[i:i + w]) / w) for i in range(0, max(1, len(a) - w), w // 4))
    a = [v * loud / top for v in a]
    a = [v if abs(v) < .7 else math.copysign(.7 + .25 * math.tanh((abs(v) - .7) / .25), v) for v in a]
    n = int(fade * SR)
    for i in range(n):
        a[-1 - i] *= i / n
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as o:
        o.setnchannels(1)
        o.setsampwidth(2)
        o.setframerate(SR)
        o.writeframes(b"".join(struct.pack("<h", int(v * 32767)) for v in a))
    print("%-14s %.2f s, peak %.2f" % (name, len(a) / SR, max(abs(v) for v in a)))


def hemp(k=1.0, up=1.06):
    return [[230 * k, .006, .3, up], [470 * k, .005, .6, up], [860 * k, .0038, 1, up], [1480 * k, .0028, 1.5, up], [2600 * k, .0018, 1.8, up], [4100 * k, .001, 1.3, up]]


def strain(k, slow):
    """a rope that is pulled tight. slow: how lazily its strands slip"""
    s = 3.2
    thick, fine = buf(s), buf(s)
    t = .01
    while t < s - .3: # whole strands, slow and low
        d = min(U(.3, .95), s - t - .05)
        r = U(30, 52) * slow
        slips(thick, t, d, r, r * U(1.3, 2.6) if random.random() < .7 else r * .6, U(.6, 1))
        t += d + U(-.12, .16)
    t = U(.1, .4)
    while t < s - .25: # thin yarns between them, quick and high
        d = min(U(.12, .4), s - t - .05)
        r = U(95, 170) * slow
        slips(fine, t, d, r, r * U(.8, 1.5), U(.3, .8), .24)
        t += d + U(.05, .45)
    a = ring_in(thick, hemp(k))
    mix(a, ring_in(fine, hemp(k * 1.75)), 0, .4)
    m = max(abs(v) for v in a)
    rub = low(high([random.uniform(-1, 1) for _ in range(len(a))], 700 * k), 2600 * k)
    w = [U(0, 6.28) for _ in range(3)]
    for i, v in enumerate(rub):
        u = i / SR
        a[i] += v * m * .1 * min(1, u * 8, (s - u) * 5) * (.55 + .25 * math.sin(5.1 * u + w[0]) + .2 * math.sin(13.7 * u + w[1] + math.sin(3 * u + w[2])))
    for _ in range(12):
        mix(a, yarn(), U(.05, s - .1), m * U(.1, .45))
    return low(high(a, 110), 7500)


def strand(k):
    """one of the strands has had enough: a dull pop, its yarns tear one after the other, the rest of the rope takes the load"""
    a = buf(.5)
    e = buf(.5)
    for i, v in enumerate(noise(.02, .0016)):
        e[i] += v + (.5 if i < 8 else 0)
    slips(e, .03, U(.14, .26), U(70, 95), U(28, 40), .5, .25)
    mix(a, ring_in(e, [[155 * k, .016, .5, .9]] + hemp(k * 1.1, .94)))
    mix(a, high(noise(.02, .0015), 1100), 0, .55)
    for _ in range(random.randint(7, 11)):
        mix(a, yarn(), random.random() ** 2 * .13, U(.2, .7))
    return high(a, 80)


def air(s, at, wide, f0, f1, f2):
    """a rope end that whips through the air: f0 as it starts, f1 when it is fastest, f2 as it dies down"""
    x = [random.uniform(-1, 1) for _ in range(int(s * SR))]
    o = []
    l = b = 0.0
    for i, v in enumerate(x):
        t = i / SR
        u = (t - at) / (wide if t < at else wide * 1.5)
        e = math.exp(-u * u)
        f = f0 + (f1 - f0) * e if t < at else f2 + (f1 - f2) * e
        k = 2 * math.sin(math.pi * f / SR)
        l += k * b
        b += k * (v - l - .75 * b)
        o.append(b * e)
    return o


def snap(k):
    """the whole rope goes at once"""
    a = buf(1.05)
    # the last strands, so close together that they are one crack with a ragged edge
    e = buf(.3)
    for t, g in [(0, .55), (U(.005, .009), .7), (U(.013, .019), 1.6)]:
        mix(e, noise(.03, .0022), t, g)
        for i in range(12):
            e[int(t * SR) + i] += g * .3
    mix(a, ring_in(e, [[135 * k, .03, .3, .7], [290 * k, .014, .45, .8], [640 * k, .006, .3, .9], [1350 * k, .005, .6, 1], [2700 * k, .003, .9, 1]]))
    mix(a, low(high(noise(.16, .018), 500), 5200), .015, 2.4) # fibres bursting, thousands at once
    mix(a, high(noise(.05, .004), 1800), .015, 1.6)
    # all the pull is let go: a short deep blow that falls in pitch
    p = 0.0
    b = buf(.3)
    for i in range(len(b)):
        t = i / SR
        p += (62 + 88 * math.exp(-t / .028)) * k / SR
        b[i] = math.sin(6.2832 * p) * math.exp(-t / .062) * min(1, t * 900)
    mix(a, b, .014, .5)
    # torn yarns
    for _ in range(34):
        mix(a, yarn(), .016 + random.random() ** 1.8 * .26, U(.3, 1.1))
    # both ends whip back, one a little later, and crack at their fastest
    for at, g in [(U(.085, .11), 1), (U(.16, .2), .7)]:
        mix(a, air(.5, at, .034, 350, 2300 * k, 500), .01, g * 1.8)
        mix(a, high(noise(.02, .0016), 1500), .01 + at, g * 2)
    # and flap against something and lie still
    t = U(.27, .31)
    g = .5
    while t < .8:
        mix(a, low(noise(.07, .011), 750 * k, 2), t, g * 2.4)
        mix(a, high(noise(.02, .003), 900), t, g * .2)
        t += U(.07, .12)
        g *= U(.5, .72)
    return high(a, 45)


def part(k):
    """a slack rope is cut through: only fibres, nothing flies"""
    a = buf(.4)
    e = buf(.4)
    slips(e, 0, U(.07, .1), 210, 130, .8, .3)
    mix(a, ring_in(e, hemp(k * 1.3, .9)))
    for _ in range(30):
        mix(a, yarn(), random.random() ** 1.4 * .1, U(.15, .6))
    mix(a, low(noise(.08, .013), 520, 2), U(.17, .22), 1.1) # the end drops
    return high(a, 90)


only = sys.argv[1:]
for name, n, loud, f in [
    ("ropestrain", 4, .2, lambda i: strain([1, .88, 1.1, .96][i], [1, .8, 1.15, .9][i])),
    ("ropestrand", 4, .24, lambda i: strand([1, .88, 1.14, .95][i])),
    ("ropesnap", 4, .34, lambda i: snap([1, .9, 1.1, .96][i])),
    ("ropepart", 3, .2, lambda i: part([1, .9, 1.12][i])),
]:
    if not only or name in only:
        for i in range(n):
            random.seed(name + str(i))
            put("%s_%d" % (name, i + 1), f(i), loud)
