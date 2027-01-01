"""Sounds of fire: wood that catches, flesh that burns, earth thrown on flames, a roof fire. Run: python tools/make_fire_sounds.py"""
import math
import os
import random

here = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(here, "make_sounds.py"), encoding="utf8").read()
exec(compile(src[:src.index("def timber")].replace("__file__", repr(os.path.join(here, "make_sounds.py"))), "make_sounds.py", "exec"))
random.seed(41)


def breath(s, f, rise, fall, lo=90):
    """air that is sucked into a flame: swells up, flutters, dies down"""
    a = low(high([random.uniform(-1, 1) for _ in range(int(s * SR))], lo), f, 2)
    w = random.uniform(13, 21)
    for i in range(len(a)):
        t = i / SR
        a[i] *= min(1, t / rise) * math.exp(-max(0, t - rise) / fall) * (.75 + .25 * math.sin(w * t + 2 * math.sin(7.3 * t)))
    return a


def cracks(a, n, s, k=1.0):
    for _ in range(n):
        mix(a, high(noise(.02, random.uniform(.0008, .004)), 800), random.random() * s, k * random.random() ** 2)
    return a


for i in range(3):  # wood catches
    a = breath(1.3, 700 + 250 * i, .16, .28)
    save("ignite_%d" % (i + 1), cracks(a, 9, .9, .5), .85, 1.2)
for i in range(3):  # a knot bursts in the heat
    a = buf(.35)
    mix(a, high(noise(.03, .0025), 500), 0, 1)
    mix(a, modes([[420 + 130 * i, .03, .5], [1150, .018, .3]], .2), 0, .6)
    save("pop_%d" % (i + 1), cracks(a, 5, .18, .5), .8, 1.3)
for i in range(2):  # skin and fat in the fire
    a = high([random.uniform(-1, 1) for _ in range(int(1.5 * SR))], 2600)
    for j in range(len(a)):
        t = j / SR
        a[j] *= min(1, t / .05) * math.exp(-t / .55) * (.55 + .45 * abs(math.sin(31 * t + 3 * math.sin(17 * t))))
    a = cracks(a, 60, 1.1, .5)
    save("sizzle_%d" % (i + 1), a, .7, 1.1)
for i in range(2):  # a handful of earth lands
    a = buf(.5)
    mix(a, low(noise(.25, .04), 620), 0, 1)
    for _ in range(40):
        mix(a, low(noise(.02, .003), random.uniform(600, 2600)), random.random() ** 1.5 * .3, random.uniform(.05, .35))
    save("earth_%d" % (i + 1), a, .75, 1.1)
# a big fire: a deep roar without an end
n = 6.0
a = low([random.uniform(-1, 1) for _ in range(int(n * SR))], 260, 2)
b = low(high([random.uniform(-1, 1) for _ in range(int(n * SR))], 300), 1300)
for i in range(len(a)):
    t = i / n / SR * 6.2832
    a[i] = a[i] * (2.6 + .7 * math.sin(5 * t) + .5 * math.sin(13 * t + 1)) + b[i] * (.35 + .12 * math.sin(9 * t + 2))
cracks(a, 70, n - .2, 1.0)
k = int(.5 * SR)
r = a[k:]
for i in range(k):
    u = i / k
    r[len(r) - k + i] = r[len(r) - k + i] * math.cos(u * 1.5708) + a[i] * math.sin(u * 1.5708)
save("blaze_1", r, .8, 1.1)
