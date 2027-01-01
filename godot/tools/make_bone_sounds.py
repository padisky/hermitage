"""Placeholder sounds of the skeleton: dry bones that knock, teeth, a hiss without a throat, a heap of bones that falls.
Run: python tools/make_bone_sounds.py. Put a changed sound under a new number, or the game keeps playing the old one."""
import math
import os
import random

here = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(here, "make_sounds.py"), encoding="utf8").read()
exec(compile(src[:src.index("def timber")].replace("__file__", repr(os.path.join(here, "make_sounds.py"))), "make_sounds.py", "exec"))
random.seed(66)


def knock(k, s=.16):
    """one bone on another: hollow, hard, gone at once. k: 1 a thigh bone, 2 a finger"""
    a = modes([[410 * k, .022, 1.0], [930 * k, .014, .8], [1710 * k, .009, .55], [2900 * k, .005, .3]], s)
    return mix(a, high(noise(.02, .0012), 1200), 0, .7)


def rattle(n, s, lo, hi, fade=0.0):
    a = buf(s + .2)
    for i in range(n):
        t = s * (i + random.random()) / n
        mix(a, knock(random.uniform(lo, hi), .1), t, random.uniform(.35, 1) * (1 - fade * t / s))
    return a


for i in range(5):  # something hits it
    a = mix(buf(.34), knock([.8, .95, 1.1, .88, 1.25][i], .2))
    mix(a, rattle(4, .14, 1.3, 2.4, .8), .03, .28)
    save("boneclack_%d" % (i + 1), a, .9, 1.5)
for i in range(4):  # a step: the foot, and all that hangs loose above it
    a = mix(buf(.3), knock(random.uniform(1.0, 1.3), .12), 0, .7)
    mix(a, rattle(3, .13, 1.6, 2.8, .5), .02, .3)
    save("bonestep_%d" % (i + 1), a, .7, 1.1)
for i in range(3):  # teeth clatter
    a = buf(.75)
    t = 0.0
    while t < .58:
        mix(a, knock(random.uniform(2.0, 2.4), .06), t, random.uniform(.5, 1))
        t += random.uniform(.05, .075)
    save("bonejaw_%d" % (i + 1), a, .7, 1.2)
for i in range(3):  # the jaws snap shut
    a = mix(buf(.22), knock(1.5 + .15 * i, .12))
    mix(a, knock(2.3, .08), .012, .7)
    save("bonebite_%d" % (i + 1), a, .95, 2.0)
for i in range(3):  # air through an empty chest, and the teeth in it
    n = int(1.15 * SR)
    w = [random.uniform(-1, 1) for _ in range(n)]
    f = [620, 540, 700][i]
    a = [0.0] * n
    for band, g in ((f, 1.0), (f * 2.3, .6), (f * 4.1, .25)):
        y1 = y2 = 0.0
        r = math.exp(-math.pi * 130 / SR)
        for j in range(n):
            c = 2 * r * math.cos(6.2832 * band * (1 - .18 * j / n) / SR)
            y = w[j] + c * y1 - r * r * y2
            y2, y1 = y1, y
            a[j] += y * g
    for j in range(n):
        t = j / SR
        a[j] *= min(1, t / .12) * math.exp(-max(0, t - .35) / .3) * (.7 + .3 * math.sin(6.2832 * 23 * t + 3 * math.sin(9 * t)))
    m = max(abs(v) for v in a)
    a = [v / m for v in a]
    mix(a, rattle(7, .6, 1.9, 2.5), .15, .3)
    save("bonehiss_%d" % (i + 1), a, .8, 1.3)
for i in range(3):  # it falls apart
    a = buf(1.9)
    for j in range(46):
        t = random.random() ** 1.8 * 1.3
        mix(a, knock(random.uniform(.7, 2.0), .16), t, random.uniform(.25, 1) * (1 - t / 1.7))
    mix(a, low(noise(.3, .07), 260, 2), .05, 2.0)
    save("bonefall_%d" % (i + 1), a, .95, 1.5)
