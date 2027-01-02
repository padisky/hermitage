"""Cuts the recordings in Sounds/ (ElevenLabs, chosen by the owner) into single cries and blows for godot/sounds.
Blender's own Python reads the mp3s, nothing else is needed:
blender -b --factory-startup -P godot/tools/cut_voices.py [-- splash]
To change a cut, change its seconds below. To add a version, add a file and a line."""
import os, sys, wave
import aud, numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
SRC, OUT = os.path.join(HERE, '..', '..', 'Sounds'), os.path.join(HERE, '..', 'sounds')
SR = 32000

# name in the game: how loud, how long it fades at its end, [file, from, to]. Silence at both ends goes by itself
CUTS = {
    'man_grunt': (.28, .05, [('Grunts1', .44, .95), ('Grunts1', 1.9, 2.42), ('Grunts1', 3.34, 3.7), ('Grunts1', 4.46, 4.86), ('Grunts2', .58, 1.02), ('Grunts2', 2.12, 2.76), ('Grunts2', 3.68, 4.36)]),
    # he strains. Where he lets go of it, at the end of each recording, is man_letgo
    'man_heave': (.26, .12, [('Heave1', .66, 2.46), ('Heave1', 2.74, 3.54), ('Heave2', .28, 1.55), ('Heave2', .28, 3.52), ('Heave3', .4, 1.42), ('Heave3', 1.74, 3.44)]),
    'man_letgo': (.26, .1, [('Heave1', 3.5, 4.5), ('Heave2', 3.55, 4.7), ('Heave3', 3.45, 4.6)]),
    'man_hurt': (.32, .05, [('Damaged1', 0, .6), ('Damaged2', 0, .6), ('Damaged3', 0, .6), ('Damaged4', 0, .6)]),
    'man_hurtbad': (.3, .06, [('Hurtbad1', .4, .92), ('Hurtbad1', 1.56, 3.1), ('Hurtbad1', 4.0, 5.4), ('Hurtbad2', .3, .74), ('Hurtbad2', 1.34, 3.08), ('Hurtbad2', 3.64, 4.32), ('Hurtbad2', 4.82, 5.62)]),
    'man_scream': (.36, .15, [('Scream%d' % i, 0, 9) for i in (1, 2, 3, 4)]),
    'man_limb': (.37, .12, [('Dismembered%d' % i, 0, 9) for i in (1, 2, 3, 4)]),
    'man_fire': (.37, .2, [('OnFire%d' % i, 0, 9) for i in (1, 2, 3, 4)]),
    'man_dying': (.27, .4, [('Dying%d' % i, 0, 9) for i in (1, 2, 3, 4)]),
    'man_gurgle': (.3, .08, [('Gurgle1', .28, 1.84), ('Gurgle1', 2.16, 3.86), ('Gurgle2', .44, 1.8), ('Gurgle2', 2.08, 3.26), ('Gurgle2', 3.64, 4.6), ('Gurgle3', .3, 1.44), ('Gurgle3', 1.86, 3.62), ('Gurgle4', .48, 1.26), ('Gurgle4', 1.76, 3.38), ('Gurgle4', 3.46, 4.56)]),
    'man_whimper': (.2, .08, [('Wimper1', .4, .84), ('Wimper1', 1.1, 1.84), ('Wimper1', 2.42, 3.36), ('Wimper1', 3.98, 5.46), ('Wimper2', .42, 1.46), ('Wimper2', 3.22, 4.1), ('Wimper2', 4.52, 5.38), ('Wimper3', .46, 1.28), ('Wimper3', 2.0, 2.6), ('Wimper3', 3.64, 4.46), ('Wimper4', 4.5, 5.62)]),
    # a blade that goes through flesh and bone, and flesh that rips
    'hack': (.26, .15, [('Chop1', a, a + .62) for a in (.36, 1.3, 2.32, 3.36, 4.46)] + [('Chop2', a, a + .6) for a in (.02, .88, 1.7, 2.52, 3.36, 4.28)]),
    'tear': (.3, .06, [('Tear%d' % i, 0, 9) for i in (1, 2, 3, 4)]),
    # a body bursts or is crushed. They start right at the splash, so that it falls together with the blow
    'splash': (.34, .2, [('Splash1', .1, 9), ('Splash2', .19, 9), ('Splash3', .13, 9)]),
    # wood that is bent so far that it will soon snap. Long, so that one of them lasts as long as the strain does
    'tension': (.2, .25, [('WoodTension1', .55, 9), ('WoodTension2', 0, 9), ('WoodTension3', 0, 9)]),
}
DEEP = {'splash': .74} # played this much slower and deeper, with more belly and less hiss
ONLY = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else [] # names after -- : only these are cut


def deepen(a, by):
    n = int(len(a) / by)
    a = np.interp(np.arange(n) * by, np.arange(len(a)), a)
    F = np.fft.rfft(a)
    f = np.fft.rfftfreq(n, 1 / SR)
    F *= (1 + 1.2 * np.exp(-((np.maximum(f, 1) - 190) / 170) ** 2)) / np.sqrt(1 + (f / 1900) ** 2)
    return np.fft.irfft(F, n)


def load(name):
    s = aud.Sound.file(os.path.join(SRC, name + '.mp3'))
    a = s.data()
    a = (a.mean(axis=1) if a.ndim > 1 else a).astype(np.float64)
    sr = int(s.specs[0])
    F = np.fft.rfft(a)
    f = np.fft.rfftfreq(len(a), 1 / sr)
    F *= 1 / (1 + (38 / np.maximum(f, 1e-3)) ** 6) # a rumble nobody hears only steals loudness
    if sr == SR:
        return np.fft.irfft(F, len(a))
    n = int(len(a) * SR / sr)
    G = np.zeros(n // 2 + 1, complex)
    k = min(len(F), len(G))
    G[:k] = F[:k]
    return np.fft.irfft(G, n) * n / len(a)


def rms(a, w):
    n = max(1, len(a) // w)
    return np.sqrt((a[:n * w].reshape(n, -1) ** 2).mean(1)) if len(a) >= w else np.array([np.sqrt((a ** 2).mean())])


for k, (loud, fade, cuts) in CUTS.items():
    if ONLY and k not in ONLY:
        continue
    for f in os.listdir(OUT):
        if f.startswith(k + '_') and f[len(k) + 1:].split('.')[0].isdigit():
            os.remove(os.path.join(OUT, f))
    out = []
    for i, (name, t0, t1) in enumerate(cuts):
        a = load(name)[int(t0 * SR):int(t1 * SR)]
        if k in DEEP:
            a = deepen(a, DEEP[k])
        w = SR // 100
        e = rms(a, w)
        on = np.nonzero(e > e.max() * (.004 if k == 'hack' else .03))[0] # a chop has a wet, quiet tail
        a = a[max(0, on[0] * w - w // 2):(on[-1] + 2) * w].copy()
        a *= loud / rms(a, SR // 20).max()
        hard = (abs(a) > .7).mean() * 100
        a = np.where(abs(a) > .7, np.sign(a) * (.7 + .25 * np.tanh((abs(a) - .7) / .25)), a)
        n = SR // (500 if k in ('hack', 'tear', 'splash') else 125)
        a[:n] *= np.linspace(0, 1, n)
        n = min(len(a) // 2, int(fade * SR))
        a[-n:] *= np.linspace(1, 0, n) ** 1.5
        with wave.open(os.path.join(OUT, '%s_%d.wav' % (k, i + 1)), 'wb') as o:
            o.setparams((1, 2, SR, 0, 'NONE', ''))
            o.writeframes((a * 32767).astype('<i2').tobytes())
        out.append('%.2f' % (len(a) / SR) + ('!' if hard > 1 else ''))
    print('CUT %-12s %2d  %s' % (k, len(out), ' '.join(out)))
