"""Makes the sounds that did not come from the browser version: footsteps and blows on wood.
Run: python godot/tools/make_sounds.py   (needs nothing but Python). Change the numbers below to change the sound."""
import math, os, random, struct, wave

SR = 32000
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "sounds")


def buf(s):
    return [0.0] * int(s * SR)


def mix(a, b, at=0.0, g=1.0):
    o = int(at * SR)
    for i, v in enumerate(b):
        if o + i < len(a):
            a[o + i] += v * g
    return a


def low(a, f, times=1):
    """takes the high part away"""
    k = 1 - math.exp(-2 * math.pi * f / SR)
    for _ in range(times):
        y, o = 0.0, []
        for v in a:
            y += (v - y) * k
            o.append(y)
        a = o
    return a


def high(a, f):
    return [v - w for v, w in zip(a, low(a, f))]


def noise(s, d):
    return [random.uniform(-1, 1) * math.exp(-i / SR / d) for i in range(int(s * SR))]


def modes(l, s):
    """a solid piece shaking in several ways at once: [pitch, seconds, loudness]. Wood stops at once, metal would ring on"""
    a = buf(s)
    for f, d, g in l:
        f *= random.uniform(.96, 1.04)
        p = random.uniform(0, .6)
        for i in range(len(a)):
            t = i / SR
            a[i] += math.sin(6.2832 * f * t + p) * math.exp(-t / d) * g * min(1, t * 1600)
    return a


def fibres(n, s, d=.0016):
    """dry little cracks of fibres giving way"""
    a = buf(s + .03)
    for _ in range(n):
        g = random.random() ** 2.5
        mix(a, noise(d * 6, d * random.uniform(.5, 1.6)), random.random() ** 2 * s, g)
    return low(high(a, 450), 3000)


def save(name, a, peak=.9, drive=1.3):
    m = max(abs(v) for v in a)
    a = [math.tanh(v / m * drive) for v in a]
    m = max(abs(v) for v in a)
    a = [v / m * peak for v in a]
    n = int(.01 * SR)
    for i in range(n):
        a[-1 - i] *= i / n
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(b"".join(struct.pack("<h", int(v * 32767)) for v in a))


def timber(k):
    """the thump of a thick beam: deep, hollow, over in a tenth of a second"""
    a = modes([[82 * k, .075, .75], [148 * k, .06, .9], [236 * k, .045, .95], [395 * k, .03, .8], [640 * k, .018, .5], [1010 * k, .01, .28]], .42)
    return mix(a, low(noise(.05, .006), 1500, 2), 0, 2.2)


random.seed(11)
for i in range(4):  # something hits wood
    a = timber([1, .9, 1.12, 1.02][i])
    save("woodhit_%d" % (i + 1), mix(a, fibres(10, .06), .002, .35))
for i in range(3):  # a blade goes in and stays: the thump, fibres parting, then the shaft quivers
    a = timber([1.15, 1.05, 1.25][i])
    mix(a, fibres(34, .07), 0, .9)
    q = buf(.4)
    f = random.uniform(46, 54)
    for j in range(len(q)):
        t = j / SR
        q[j] = math.sin(6.2832 * f * t) * math.sin(6.2832 * 3.02 * f * t) * math.exp(-t / .09) * min(1, t * 60)
    save("woodstick_%d" % (i + 1), mix(a, q, .015, .38))
for i in range(4):  # a foot on soft forest ground: no click, only a dull press
    a = low([v * min(1, j / SR / .012) for j, v in enumerate(noise(.16, .028))], 260, 2)
    save("tread_%d" % (i + 1), mix(a, low(noise(.12, .03), 900, 2), .02, .12), .6, 1.0)


# ---------------------------------------------------------------- weather

def ring(a, over):
    """an endless sound: the end slides into the beginning"""
    n = int(over * SR)
    b = a[n:]
    for i in range(n):
        k = i / n
        b[len(b) - n + i] = b[len(b) - n + i] * math.cos(k * 1.5708) + a[i] * math.sin(k * 1.5708)
    return b


def hiss(s):
    return [random.uniform(-1, 1) for _ in range(int(s * SR))]


a = [v * .5 for v in low(high(hiss(6.5), 500), 5200)]  # rain: a soft hiss, a low bed, and single drops
mix(a, low(hiss(6.5), 320, 2), 0, .9)
for _ in range(520):
    mix(a, high(low(noise(.012, .002), random.uniform(1500, 5000)), 700), random.uniform(0, 6.4), random.uniform(.1, .8))
save("rainloop_1", ring(a, .5), .7, .8)

a = low(high(hiss(5.5), 200), 900, 2)  # fire: a low breath and dry cracks
a = [v * (.8 + .35 * math.sin(6.2832 * 3 * i / len(a)) + .2 * math.sin(6.2832 * 11 * i / len(a) + 1)) for i, v in enumerate(a)]
for _ in range(46):
    mix(a, high(noise(.02, random.uniform(.001, .004)), 900), random.uniform(0, 5.3), random.random() ** 2 * 1.3)
save("fireloop_1", ring(a, .5), .7, 1.0)

for n in range(2):  # thunder: a tearing crack, then a long roll that comes and goes
    s = 6.5
    a = low(high(hiss(s), 25), 95, 2)
    bumps = [[0, .5, 1.2]] + [[random.uniform(.3, 4.0), random.uniform(.3, .8), random.uniform(.3, 1.0)] for _ in range(9)]
    env = [0.0] * len(a)
    for at, wide, g in bumps:
        for i in range(int(max(0, at - .1) * SR), len(a)):
            t = i / SR - at
            env[i] += g * (math.exp(-t / wide) if t > 0 else max(0, 1 + t / .1))
    a = [v * e * 5 for v, e in zip(a, env)]
    crack = low(noise(.9, .16), 2200)
    crack = [v * (.4 + .6 * abs(math.sin(i / SR * 61 + 3 * math.sin(i / SR * 23)))) for i, v in enumerate(crack)]
    mix(a, crack, .01, [.8, .35][n])
    save("thunder_%d" % (n + 1), [v * min(1, (len(a) - i) / SR / 1.5) for i, v in enumerate(a)], .95, 1.6)

for n in range(0):  # a crow, not used at the moment: two or three hoarse calls
    a = buf(1.5)
    at = .02
    for c in range(3 - n):
        f = random.uniform(440, 500)
        d = random.uniform(.24, .33)
        ph = 0.0
        call = []
        for i in range(int(d * SR)):
            t = i / SR / d
            ph += f * (1.12 - .3 * t) * (1 + .05 * random.uniform(-1, 1)) / SR
            saw = (ph % 1) * 2 - 1
            rasp = .55 + .45 * math.sin(6.2832 * 74 * i / SR)
            call.append((saw * rasp + random.uniform(-.35, .35)) * math.sin(math.pi * min(1, t * 1.02)) ** .5)
        call = high(call, 700)
        o = low(call, 2600)
        mix(a, o, at, 1 - c * .15)
        at += d + random.uniform(.1, .18)
    echo = low(a, 1100, 2)
    for k in range(1, 5):
        mix(a, echo[: len(a)], k * .083, .16 / k)
    save("crow_%d" % (n + 1), a, .8, 1.0)


# ---------------------------------------------------------------- blunt blows
# A drum or a trampoline has a clear tone that slides down and rings. Flesh has neither: it is over at once.
# So: no tone that lasts longer than a few hundredths of a second, and most of it is dull noise.

def flesh(k, weight):
    a = buf(.3)
    mix(a, low(noise(.12, .011 + .006 * weight), 520 * k, 2), 0, 5.0)          # the dull smack of cloth and meat
    mix(a, low(noise(.16, .026 + .012 * weight), 170 * k, 2), .001, 7.0 * (.6 + weight))  # the mass behind it
    mix(a, high(low(noise(.02, .0022), 2600), 700), 0, .55)                     # skin
    for f, d, g in [[61, .02, .5], [97, .014, .4], [143, .009, .25]]:           # the ribcage gives a little, without a note
        f *= k * random.uniform(.9, 1.1)
        for i in range(int(.12 * SR)):
            t = i / SR
            a[i] += math.sin(6.2832 * f * t + .4) * math.exp(-t / d) * g * weight * min(1, t * 900)
    return a


def crunch(n, s, lo, hi):
    """cartilage and wet tissue: short grains, close together, getting fewer"""
    a = buf(s + .05)
    for _ in range(n):
        g = noise(.02, random.uniform(.0012, .004))
        mix(a, high(low(g, random.uniform(lo, hi)), lo * .5), random.random() ** 1.8 * s, random.uniform(.2, 1))
    return a


for i in range(4):
    save("smack_%d" % (i + 1), flesh([1, .92, 1.1, 1.03][i], .55), .9, 1.5)
for i in range(3):
    a = flesh([.84, .78, .9][i], 1.2)
    mix(a, crunch(26, .07, 350, 1900), .004, .75)
    save("smackdeep_%d" % (i + 1), a, .95, 1.8)
for i in range(2):  # a body hits the ground
    a = buf(.5)
    mix(a, flesh(.7, 1.3), 0, 1)
    mix(a, flesh(.85, .7), .055 + i * .02, .45)
    mix(a, low(noise(.35, .07), 700), .02, .3)
    save("body_%d" % (i + 1), a, .85, 1.4)
for i in range(3):  # a mace on mail or plate over a body: the blow first, only a little metal
    a = flesh(1.0, .8)
    mix(a, modes([[610, .03, .3], [1130, .022, .3], [1870, .016, .22], [2900, .01, .15]], .2), 0, .55)
    save("dullmetal_%d" % (i + 1), a, .9, 1.4)
