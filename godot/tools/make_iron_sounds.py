"""Sounds of iron that gives way and tears, and of a round saw in wood, iron and flesh.
Run: python godot/tools/make_iron_sounds.py   (needs nothing but Python)

Bending iron is made like the creaking rope (make_rope_sounds.py): many tiny slips one after the other. Only what they set
ringing is another thing, a few long notes that do not belong together. A saw is the knocking of its teeth."""
import math
import os
import random

here = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(here, "make_rope_sounds.py"), encoding="utf8").read()
exec(compile(src[:src.index("def hemp")].replace("__file__", repr(os.path.join(here, "make_rope_sounds.py"))), "make_rope_sounds.py", "exec"))


def bar(k, long, up=1.0):
    """how a piece of iron rings. long: how little holds it down"""
    return [[f * k * U(.97, 1.03), d * long, g, up] for f, d, g in ((152, .09, .5), (391, .08, .8), (743, .06, 1), (1187, .05, 1.1), (1841, .03, 1), (2903, .02, .8), (4310, .012, .5))]


def shape(a, rise, fall):
    n = len(a)
    return [v * min(1, i / SR / rise, (n - i) / SR / fall) for i, v in enumerate(a)]


def bend(k):
    """a low groan that sinks while the iron gives"""
    s = U(1.0, 1.35)
    a = buf(s)
    r = U(75, 105)
    slips(a, .01, s * .8, r, r * U(.45, .6), 1, .1)
    slips(a, U(.05, .2), s * .45, r * 2.3, r * 1.5, .35, .2)
    a = ring_in(a, bar(k, 1, U(.86, .93)))
    return shape(low(high(a, 80), 5200), .05, .3)


def tear(k):
    """it shrieks, and then it is in two"""
    s = 1.25
    t = U(.38, .5)
    a = buf(s)
    slips(a, .01, t, 130, 420, .8, .3)
    for _ in range(26):
        mix(a, noise(.01, .002), t * random.random() ** .5, U(.1, .5))
    mix(a, noise(.06, .012), t, 2.6)
    mix(a, noise(.004, .001), t, 4)
    return shape(high(ring_in(a, bar(k, 1.7)), 90), .01, .4)


def saw(s, rate, body, hiss, rough):
    """teeth that knock, rate: so many a second"""
    a = buf(s)
    t = .002
    slow = U(4, 8)
    while t < s - .02:
        g = U(1 - rough, 1) * (.75 + .25 * math.sin(6.28 * slow * t))
        o = int(t * SR)
        for i in range(5):
            if o + i < len(a):
                a[o + i] += g * math.sin(math.pi * i / 5)
        t += random.gauss(1, .05) / rate
    rub = [random.uniform(-1, 1) * hiss for _ in a]
    return ring_in([x + y for x, y in zip(a, rub)], body)


def wood(k):
    a = saw(.62, 210 * k, [[310 * k, .008, .8, 1], [640 * k, .006, 1, 1], [1330 * k, .004, 1.3, 1], [2500 * k, .002, 1.2, 1], [4400, .001, .8, 1]], .1, .6)
    return shape(low(high(a, 140), 6500), .09, .22)


def iron(k):
    a = saw(.5, 330 * k, [[980 * k, .02, .5, 1], [2270 * k, .035, 1, 1.01], [3510 * k, .03, 1, .99], [5230 * k, .02, .8, 1]], .12, .5)
    return shape(high(a, 500), .03, .28)


def flesh(k):
    s = .42
    a = saw(s, 95 * k, [[150 * k, .012, 1, 1], [330 * k, .008, 1, 1], [720 * k, .004, .8, 1], [1600 * k, .002, .6, 1]], .2, .9)
    for _ in range(9): # wet
        f = U(260, 700)
        mix(a, ring_in(noise(.05, .012), [[f, .01, 1.2, U(1.3, 1.9)]]), U(0, s - .08), U(.5, 1.3))
    return shape(low(high(a, 70), 3200), .02, .18)


random.seed(41)
for i, k in enumerate((1, .84, 1.16)):
    put("ironbend_%d" % (i + 1), bend(k), .26, .05)
for i, k in enumerate((1, .88)):
    put("irontear_%d" % (i + 1), tear(k), .34, .05)
for i, k in enumerate((1, 1.07, .94)):
    put("sawwood_%d" % (i + 1), wood(k), .2, .02)
    put("sawflesh_%d" % (i + 1), flesh(k), .25, .02)
for i, k in enumerate((1, 1.08)):
    put("sawiron_%d" % (i + 1), iron(k), .17, .02)
