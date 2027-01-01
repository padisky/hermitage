"""Placeholder voice of the goblins, and the sounds of their sawing. A throat made of pulses and breath, through three hollows
that open and close like a mouth: human, but small, hoarse and wrong.
Run: python tools/make_goblin_sounds.py. Put a changed sound under a new number, or the game keeps playing the old one."""
import math
import os
import random

here = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(here, "make_sounds.py"), encoding="utf8").read()
exec(compile(src[:src.index("def timber")].replace("__file__", repr(os.path.join(here, "make_sounds.py"))), "make_sounds.py", "exec"))
random.seed(505)
MOUTH = {"a": (950, 1700, 3100), "e": (640, 2350, 3300), "i": (420, 2800, 3700), "o": (620, 1150, 2900), "u": (430, 950, 2700), "m": (300, 1300, 2500)}


def curve(l, t):
    """l: [[second, value], ...]"""
    if t <= l[0][0]:
        return l[0][1]
    for (a, x), (b, y) in zip(l, l[1:]):
        if t < b:
            k = (t - a) / (b - a)
            return x + (y - x) * k * k * (3 - 2 * k)
    return l[-1][1]


def voice(s, pitch, loud, mouth, breath=.25, rough=.5):
    """pitch, loud: curves. mouth: [[second, letter], ...]. rough: how hoarse, every second pulse is weaker and late"""
    n = int(s * SR)
    a = [0.0] * n
    ph, k, shake, pulse = 0.0, 0, 1.0, 1.0
    for i in range(n):
        t = i / SR
        ph += curve(pitch, t) * shake / SR
        if ph >= 1:
            ph -= 1
            k += 1
            shake = 1 + random.gauss(0, .035 + .05 * rough)
            pulse = (1 - rough * .75 * (k % 2)) * random.uniform(1 - .45 * rough, 1)
        g = (1 - math.cos(6.2832 * ph / .55)) * .5 if ph < .55 else -.45 * math.exp(-(ph - .55) * 16)
        a[i] = (g * pulse + random.uniform(-1, 1) * breath * (.35 + .65 * (ph < .55))) * curve(loud, t)
    a = high(a, 180)
    out = [0.0] * n
    for f in range(3):
        l = [[t, MOUTH[c][f]] for t, c in mouth]
        y1 = y2 = 0.0
        r = math.exp(-math.pi * (110, 170, 260)[f] / SR)
        w = (1.0, .75, .4)[f]
        c = 0.0
        for i in range(n):
            if i % 32 == 0:
                c = 2 * r * math.cos(6.2832 * curve(l, i / SR) / SR)
            y = a[i] + c * y1 - r * r * y2
            y2, y1 = y1, y
            out[i] += y * w * (1 - r)
    return out


U = random.uniform
loud = save


def save(name, a, peak, drive):
    loud(name, a, peak * (.55 if name.startswith("gob_") else 1), drive) # the cries of men are no louder


for i in range(4):  # a blow, a small effort
    s = U(.16, .24)
    save("gob_yip_%d" % (i + 1), voice(s + .05, [[0, U(330, 400)], [s * .4, U(430, 520)], [s, 260]], [[0, 0], [.02, 1], [s * .6, .7], [s, 0]], [[0, "e"], [s, "a"]], .35, .6), .8, 1.8)
for i in range(5):  # it is hit
    s = U(.3, .45)
    p = U(430, 520)
    save("gob_hurt_%d" % (i + 1), voice(s + .05, [[0, p * .8], [.05, p * 1.35], [s, p * .6]], [[0, 0], [.015, 1], [s * .5, .75], [s, 0]], [[0, "a"], [s * .5, "ea"[i % 2]], [s, "o"]], .3, .75), .9, 2.2)
for i in range(4):  # badly
    s = U(.9, 1.35)
    p = U(520, 640)
    save("gob_scream_%d" % (i + 1), voice(s + .05, [[0, p * .7], [.09, p * 1.3], [s * .5, p * U(1.0, 1.2)], [s, p * .55]], [[0, 0], [.03, 1], [s * .7, .85], [s, 0]], [[0, "e"], [.2, "a"], [s * .7, "a"], [s, "o"]], .35, .85), .95, 2.6)
for i in range(3):  # afraid
    s = U(.5, .8)
    p = U(480, 560)
    save("gob_whine_%d" % (i + 1), voice(s + .05, [[0, p]] + [[s * k / 6, p * (1.18 if k % 2 else .95) * (1 - .05 * k)] for k in range(1, 7)], [[0, 0], [.05, .8], [s * .6, 1], [s, 0]], [[0, "m"], [s * .4, "i"], [s, "u"]], .3, .35), .7, 1.5)
for i in range(3):  # its last
    s = U(1.1, 1.5)
    p = U(430, 500)
    save("gob_die_%d" % (i + 1), voice(s + .05, [[0, p], [.08, p * 1.25], [s * .5, p * .7], [s, p * .33]], [[0, 0], [.03, 1], [s * .45, .6], [s * .8, .3], [s, 0]], [[0, "a"], [s * .5, "o"], [s, "u"]], .55, 1.0), .9, 2.0)
for i in range(4):  # it cannot keep quiet
    k = random.choice([4, 5, 6])
    a = buf(k * .15 + .3)
    p = U(380, 470)
    for j in range(k):
        q = p * (1.12 - .07 * j) * U(.95, 1.05)
        mix(a, voice(.13, [[0, q * 1.2], [.1, q * .85]], [[0, 0], [.02, 1], [.06, .5], [.12, 0]], [[0, "ie"[i % 2]], [.1, "a"]], .5, .6), j * U(.125, .15), 1 - .1 * j)
    save("gob_giggle_%d" % (i + 1), a, .75, 1.6)
for i in range(3):  # out of hiding
    s = U(.75, 1.0)
    p = U(560, 680)
    save("gob_screech_%d" % (i + 1), voice(s + .05, [[0, p * .6], [.18, p], [s * .6, p * 1.35], [s, p * 1.1]], [[0, 0], [.05, .8], [s * .6, 1], [s, 0]], [[0, "o"], [.2, "a"], [s * .6, "i"], [s, "e"]], .4, 1.0), .95, 2.8)
for i in range(4):  # a knife in a rope: fibres, one stroke
    s = .2
    a = [v * math.sin(math.pi * min(1, j / SR / s)) ** .7 for j, v in enumerate(high(low(noise(s, 9), 2600, 2), 500))]
    a = [v * (.6 + .4 * math.sin(6.2832 * U(85, 88) * j / SR)) for j, v in enumerate(a)]
    save("saw_%d" % (i + 1), mix(a, fibres(9, .16), 0, 1.5), .6, 1.2)
for i in range(4):  # an edge on steel
    s = .2
    a = buf(s)
    for j in range(13):
        mix(a, modes([[2100 * U(.97, 1.03), .016, 1], [3650, .01, .7], [5300, .006, .5]], .05), j * .0125, U(.4, 1))
    save("file_%d" % (i + 1), [v * math.sin(math.pi * min(1, j / SR / s)) for j, v in enumerate(a)], .5, 1.2)
