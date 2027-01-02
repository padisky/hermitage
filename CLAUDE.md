# Hermitage: notes for whoever works on this next

## What the owner wants
- Name: **Hermitage**. Never "Grimworld" or "Troll Trap". A passion project; a game jam (end of January 2027) is secondary.
- Open world, most likely generated, solo or co-op. Mood: brutal, Berserk-like. Detail level aimed for: roughly Valheim. Current models are placeholders. The look to aim for is the grimy one of the browser version: dark, muddy, big pixels.
- Damage like Dwarf Fortress: body parts, organs, bleeding, pain. No health bar. Determination decides how long someone keeps fighting. Tripping stays, because it is funny.
- Building like Besiege. In survival it should work like The Forest: a ghost plan, filled log by log.
- Combat like Mordhau / Mount & Blade: strike and guard by direction. Gaps in armour are real places you can aim at.
- Tools have no recipes: hard, heavy, sharp and enough leverage means it works.
- Strength is trained and limits what you lift and throw. Rare artifacts may break that limit.
- Artifacts follow physics, not magic numbers (adamantine sword, tiny ball weighing tons).
- Long-term: kill leaders (goblin king, elder dragon) to weaken their hold on the land.
- Voices should sound "human but wrong". Each enemy keeps one pitch. Wound sounds are deep and wet, wood sounds like fibres tearing.
- No enemy waves before the world is ready. Biomes come later; now there is one forest.
- Works by giving short requests and bug reports. Wants plain English and honest limits. Dislikes excessive testing and wasted tokens.

## Working rules
- Read only the files you need.
- Use the prototype folder (the browser version: the .js files and index.html next to this file) only for the feature we're working on.
- Save everything to git (commit) before every change, without being asked. Uploading to GitHub only when the owner says so.
- Keep tests short: one quick check per change.
- Show only errors from Godot, not the full log.
- Don't refactor things the owner didn't ask about.
- Keep replies short.
- At the end of each task, update the Status list below: what works and what comes next.
- Always update `PATCHNOTES.txt` too, without being asked, at the end of every task that changes the game. Add a new numbered entry at the bottom (oldest first), with date and title, under NEW, CHANGED, FIXED or REMOVED. Write it for players: short, plain English, no file names. Only what really is in the game. Never rewrite old entries.
- Keep this file under 200 lines.

## Status (Godot version, in `godot/`)
Works:
- Building, machines, physics, fighting, wounds, the valley with the king's camp, guards that see and hear and find their way to you (the king no longer gets stuck)
- Wheels: carts roll, can be pushed, ridden and cranked; trees stop them
- You can jump onto beams, logs, post tops and great stones, and walk along them. You only trip over what lies below the knee
- Axles: turn in every beam or wall they pass through and take along all gears and wheels on them. "Geared wagon" is a ready example
- Arms on gears: beams, logs, platforms, walls and stones are fixed to gears, wheels and axles by a plain nail and turn along. What starts on one is fixed by itself (`hub_for()` in machine.gd), an axle that only passes through a beam turns in it until the Nail tool fixes it, the Hinge tool undoes that. A hinge at a gear's rim makes a connecting rod, a lock on a gear a trigger. "Whirling beams" is a ready example. `tests/spokes.gd` checks it
- Shield: Shift+X drops it, Shift+G throws it flat and spinning. R puts the weapon on your belt or back and draws it again; with a second one in the hand they change places. Thrown weapons also hit somebody right in front of you
- Troll: the owner's own model (TrollTexture.fbx and .png, made with Meshy), cut into the eleven body parts. Wounds, burns and lost limbs keep its painted skin. `TROLL_HEAD` in fighter.gd picks the head
- Men: the owner's own models: four bodies (BodyTexture, MuscularBody, SkinnyBody, FatBody) and six heads (HeadTextures.fbx), split into separate pieces by `tools/cut_men.py`. `KINDS` in builds.gd says which heads fit which body, how often each comes, how strong and fast he is; weight, thickness, fat and muscle are measured on the models. 84, 116, 49 and 170 kg. `tests/bodies.gd` checks and photographs them. Every man gets a random body, a fitting head, hair, beard, skin tone, clothes, sleeves, bracers, sometimes bare feet. Faces blink, scowl, scream. Armour and clothes follow the new body. You always have the scarred head
- Crank speed slider (1 to 20 times) in the panel while you play, for testing
- Voices: the owner's ElevenLabs recordings (`Sounds/`), cut into single cries by `tools/cut_voices.py`. `CRY` in fighter.gd says which cry beats which and how loud. Each man has one voice that follows his head and keeps its pitch. Heavy loads: he strains, and breathes out when he lets go. The troll keeps its old sounds. Every cut is a recorded chop, every stab a recorded tear (with a faint old thud), on the troll too; blood stays far below them. `_hit_sound()` in fighter.gd mixes them, tests/voices.gd measures it. Parts that burst or get crushed play the recorded splashes, made deeper by `DEEP` in cut_voices.py. Still made in code: blunt blows, breaking bones, blood, armour, wood
- Wounds: bones stand 1.7 times as much (`bone` in rules.gd). A cut across the neck opens the throat and often stops at the bone; a second cut, or a very strong one, takes the head off. The knife slashes (left click) and stabs, but takes no limbs off
- Troll: tougher hide (`hide` in rules.gd), twice the blood, wounds close slowly, harder blows. Cuts only reach its flesh, stabs go deeper. It hunts whoever is nearest, men too, and they fight back.
- Blows by weight: the troll's arms (62 kg) and club (115 kg) are real things its muscles push (`MIGHT`, `TWIST` in troll.gd). Their speed and weight where they touch decide wounds and flight; men's blows, kicks (Q) and shoves (C) pass on their push by the same rule (`passes()` in wield.gd, `carry()` and `stands()` in fighter.gd). A clean club hit throws a man 4 to 10 m. Bare arms break, a sword is knocked away, a shield saves your life but not your footing. Flying bodies are hurt by trees, walls and people
- The troll's arm stays in front of its body: `bounds()` and `_room()` in troll.gd limit shoulder and wrist, and the whole trunk turns with a sweep (`torso()`). `weight.gd -- arm` checks it
- Whoever lies, crawls or is just getting up gets the slam, not a sweep: the troll goes down on its knees for it (`bend()`, `DEEP`) and its aim follows him a little (`_goal()`). `weight.gd -- down` checks it. A standing man can still step aside
- Skeleton (key 4 or "Call a skeleton"): the owner's own model (SkeletonTexture.fbx), taken apart by `tools/cut_skeleton.py`. Only bone: no blood, pain, fear or burning. Damage adds up in each bone (`NEED` in bones.gd) until it comes off or flies to pieces; points and knives do little, a mace a lot. Three broken rib hits cost both arms, a broken hip both legs. It crawls to you, and bites without arms or legs. Only a lost or smashed skull ends it. Any weapon, sometimes a shield. It fights men and the troll too. Its sounds are placeholders made by `tools/make_bone_sounds.py`. `tests/bones.gd` checks it
- Goblins (key 5 or "Call goblins"): the owner's own model (GoblinTexture.fbx), cut by `tools/cut_goblin.py`. 1.3 m, 34 kg, flesh and blood like men, limbs come off at half the force. Three or four share a gang (`_plan()` in goblin.gd): they creep round to where you do not look, freeze when you look at them, dart in, stab, and are off again. They run when hurt or when one dies, and from trolls. Mostly knives, else hammer, crowbar, axe. One or two of them saw through ropes (3 s) and springs (4.5 s) or pull gears and wheels off (3 to 5 s); up to 3 m high they jump up and hang there. Chains are too hard for them. Look at them from 3 m and they drop it and run. Placeholder voices by `tools/make_goblin_sounds.py`. `tests/goblin.gd` checks it
- Hammer and crowbar are weapons for everyone (`IRONS` in rules.gd)
- Breaking wood: `timber.gd` draws it, torn along the grain, with notches from blades, dents and cracks. Walls and platforms break plank by plank where they are hit (`grid()`, `_harm_cells()`, `_hole()` in machine.gd; `CELL` says how tough one plank is). What is left weighs less, lets go of ropes and nails that sat on the broken planks, burns on, and falls when it is cut off below. Stone walls lose stones the same way. Splinters fly and lie about for 80 s (`slivers()` in fx.gd). `tests/wood.gd` checks it
- Bending wood (`flex.gd`): beams, logs and platforms bend under weight and blows before they snap, pine most, ironwood least. Slider "Flexibility" in the build panel (0 = stiff as before, 100 = normal, up to 400); for a selected part it says how many cm it gives. Strength is unchanged. Wood above half its load groans with the owner's recordings (WoodTension, `_groan()` in game.gd), louder until it snaps, deeper the thicker and longer it is (`tone()` in flex.gd). "Ballista" (11 kg bolt, 17 m/s) and "Catapult" (14 kg stone, 10 m far) are ready examples driven by nothing but bent wood: F at the winch, E at the lever. The physics dll needed no change. `tests/flex.gd` checks it
- Ropes creak from a quarter of their load on, higher and louder the tighter, pop strand by strand from two thirds on (`FRAY`), then snap with a whip; slack ones only tear. All made in code by `tools/make_rope_sounds.py`, played by `_creaking()` and `rope_goes()` in game.gd. Chains and springs keep their old sounds. `flex.gd -- rope` checks it
- Iron (`iron.gd`): beams, logs and platforms of iron bend under too much load or too hard a blow and stay bent, harder where they were bent, and tear only after much to and fro. Plates bulge and tear open with curled edges, gears and wheels warp and fall off whole, axles end up bent. Groans and shrieks made by `tools/make_iron_sounds.py`. This is in the dll too. `tests/iron.gd` checks it
- Blades to build (`blades.gd`): long blade, axe head, round saw (tools Blade, Axe head, Saw). They cut men, trolls, goblins, skeletons, corpses, wood and ropes. A saw cuts when its rim goes faster than 2 m/s (`RIM`), a 20 cm oak log in about 2 s, with a growing cut and clean ends. A long blade goes in point first like a spear (`ahead()` and `stab()` look one step ahead, or the solver pushes the thin blade out sideways), and every blade strikes with all that is nailed to it (`_ram()`). `iron.gd -- ram` checks it. "Saw bench" and "Whirling blades" are ready examples, both fast enough by hand
- Weight behind a blow (`heft.gd`): one rule for everything that strikes or is struck, people, weapons, trolls, stones, machines. All that is fastened behind the spot counts, as far as its nails can pass the push on in .01 s (`SEC`). Do not give anything its own weight rule again: ask `Heft.at()`. `tests/heft.gd` checks it
- Thick iron: strength, stiffness and weight follow the real thickness, dents stay on the side that was hit from 7 cm on, fully at 25 cm (`SOLID` in iron.gd). `iron.gd -- thick` checks it. Iron platforms weigh more than twice what they did, so old machines with them may need stronger legs
- Repair hammer (K, `mend.gd`): compares the machine with the plan it was started from and mends one thing per blow, what was hit or the nearest broken one within 12 m. Bent iron takes 2 to 4 blows. A cart is set upright where it stands. Costs nothing yet. `tests/mend.gd` checks it
- Shift+F cranks the other way (`back` of a body in solver.gd and the dll): the ratchet lets go only as fast as you turn
- Corpses and torn off parts take blows like the living (`scraps.gd`): cut off at the next joint, then chopped in two (`halve()`), the halves into lumps. Blunt blows add up on the dead only (`pulp`), stones, kicks and the troll's club count too. You hit the part under the crosshair (`mark` in wield.gd). `tests/scraps.gd` checks it
- Heads break where they are hit (`skull.gd`): a hole with its own shape every time, its size follows the blow, brain in the crown, meat and teeth in the face (`bowl()` in models.gd). Three times the bursting force in one blow (`BLAST`), or a third break, and the whole head is gone. A broken head stays on the neck
- Right through (`pierce.gd`): a spear or sword that gets through leaves a torn wound on the other side. Speed decides: it stays inside, stands out of the back, or flies on. From 9 cm thick (logs, broken beams) it is a hole you can look through, in skin, clothes and armour, on men and the troll. A log that only just gets through stays in it. One thicker than a man bursts him. `tests/pierce.gd` checks it
- Fire: spreads through wood, buildings collapse, people burn, torches, earth, rain and water put it out

- Look: F1 switches between the grimy look (new, the normal one: 14 colour steps, dark edges and corners, flat grey light, haze, olive trees, crooked and dead trees) and the clean look (the old one). Each remembers its own settings. The world is the same in both: gaps in the forest, tent and stakes included

Known problems:
- Repair hammer: a broken part is back at once, whole, nobody carries it there, and its pieces vanish. It only knows what was in the plan at the start: loose stones and things you moved there later do not count. Charred wood that did not break stays charred
- The weight rule knows what is fastened, not how hard arms push: a man's own strength in a blow is still a number per weapon
- A thin beam (14 cm) can snap when you run into it
- In the grimy look close branches are big flat triangles, and under dense trees it is darker than the 35% the owner asked for
- Trees, grass and wooden weapons do not burn
- The trunk of a corpse gets torn up but cannot be cut in two or destroyed. A part that lies under the body cannot be hit. Only you and the troll hit the dead, men and goblins do not
- Turned by hand, arms only bruise. At six times that speed they kill, and the hit can tear the arm off its axle. A platform cannot be drawn with its middle on a gear, only moved there
- Axles do not bend or snap under a load, they only give way to blows, fire or torn joints. A rope does not wind onto a bare axle
- The troll's skirt is stiff: its thighs can poke through on big steps. Its right shoulder shows a seam up close
- All men have the same height, and only you keep the ordinary body. The fat man's shirt shows between breastplate and belly plates. Hair and beards are simple shells made by code
- Heavy wheels top out near 80 rad/s, however fast you crank (rounding in the solver slows them)
- Many swings at the neck still hit the skull and kill there. A swing seldom takes a head off below strength 2
- The troll against automatic players, 40 s: one who ducks sweeps and steps out of slams survives 4 of 5, but does not beat it; one who just stands and hits dies 5 of 5, often from one blow to the head. The owner has not yet said whether that is right
- The skeleton wears no armour, its jaw and rags are stiff pieces, and it lives nowhere in the valley yet: you have to call it. Broken bones always come off at the joint, or shatter
- Walls, stairs, stone, and gears, wheels and axles of wood do not bend, nor do loose things, things that only hang on ropes, or a platform with a hole. At most 60 parts bend at once. Burning wood gets weaker but does not sag more before it breaks
- Somebody stronger than strength 1 can wind the ready-made ballista and catapult so far that they snap
- Stairs, gears, wheels and winches still break as a whole and show no notches. Torn ends are only for the eye, pieces collide as plain boxes. A hole must be three planks wide for a man
- Iron walls get dents and holes but do not lean, iron stairs are as before, iron shorter than 70 cm only gets dents
- A saw cuts beams and logs only across, not along the grain. Walls and platforms lose whole planks to it. Saws and blades never get blunt, and do nothing to trees
- In "Whirling blades" a man in armour can stop the blades, the crank is too weak to push him through
- A sweep with the axe lands where the blade first touches the wall, about half a metre beside the crosshair. A chop from above lands in the middle
- Guards do not use holes you make, only the gate and the old gap
- The ready-made machines are too weak to get a log right through a troll. By hand it takes strength 20 and a sharpened log of 20 cm, 2 m long
- What flies at a hole still hits the body there. A log through the head or a limb takes it off, it leaves no hole
- Without `hermitage.dll` the slow physics gives a script error (`depth_of()` in solver.gd). The owner knows and does not want it fixed for now
- In the full `test_play.gd` a broken arm often swings a little too long (1.10, limit 1.0), alone it passes
- Some fight tests fail now and then by chance. `scraps.gd` (limbs, stone): about as often as before the weight rule. `iron.gd -- ram`, the blade against the knight: 2 of 5 runs, not yet compared with the version before that rule (`7afc302`)
- Goblins live nowhere in the valley yet. Their skirt is stiff, their face does not move, they cannot climb, throw or carry things off. They sometimes stab each other in the crush
- The skeleton's bite often does nothing through leather, so the bite parts of `tests/bones.gd` fail about every second run
- Walking and winding up are still animated, only what strikes and what is struck is physical. The troll's grab and a man's own recoil are not worked out by weight yet
- Godot crashes when a test that loads the game quits, after all results are in (older than the axles)

Next:
- Nothing is half done. Ask the owner what comes next, or take up one of these when they bring it up
- The owner tries the repair hammer, thick iron and heavy things that hit, and says what feels wrong. Later the hammer should cost materials and time
- The owner tries bending iron, the blades and the saw, and says what feels wrong: does iron bend too easily (`SOFT` in iron.gd), does the saw cut too fast (`FEED` in blades.gd), how do the new sounds sound
- The owner looks at the four bodies and fights them: how often each comes, how strong, slow and tough they are (`KINDS` in builds.gd)
- The owner tries the blade on the swinging log again: how deep it goes, whether it stays in
- The owner tries beams on gears and axles, and listens to the groaning wood: too loud, too soon, too often? (`_groan()` in game.gd)
- The owner listens to the new ropes (creak, popping strands, snap) and says what feels wrong
- The owner has not said yet about bending wood: does it bend too much or too little (`GIVE` in rules.gd), is 100% a good normal, do old machines still feel right, are ballista and catapult strong enough
- Wood breaking is finished and the owner loves it (2 January 2027): do not change how it looks or feels unasked. Offered as known limits, not asked for yet: stairs, gears and wheels that break the same way, guards who use your holes
- The owner sends spears and logs through men and trolls and says what feels wrong (how fast it must be, how the holes look)
- The owner hacks at corpses and loose parts and says what feels wrong (how many blows, how broken heads look, when a head explodes)
- The owner fights the skeleton and says what feels wrong (how tough, how fast it crawls, the bite). Real sounds for it. Where it lives in the valley
- The owner plays against goblins and says what feels wrong (too shy or too bold, how fast they wreck a machine). Real voices for them. Where they live, and the goblin king
- The owner compares the two looks with F1 and says what is still off. Then maybe remove the clean one
- The owner fights the troll with its real club, tries kicks and shoves, and says what feels wrong (also bones, cut throats, the knife's slash)
- Voice lines: to be made with the ElevenLabs plugin (two rugged voices), for men who shout, threaten and beg. The git tag `before-new-sounds` is the game with the old sounds
- Sounds from the ElevenLabs website cost far fewer credits than from the plugin: cries come from the website (the owner makes them), the plugin is for speech. The free plan is non-commercial and asks for credit
- Not brought over from the browser version yet: animals, gathering, crafting, saving a game, strength training, the guided build

## Programs on this computer
- Godot: `D:/Program Files (x86)/Godot/Godot_v4.2.2-stable_win64_console.exe`. From `godot/`: `"$G" --headless --path . --script res://tests/wood.gd -- club foot`
- Blender (for the `tools/cut_*.py` scripts): `C:/Program Files/Blender Foundation/Blender 3.5/blender.exe -b --factory-startup -Y -P <script> -- <fbx> <out.json>`, then `tools/build_model.gd` writes the `.res`
- The physics dll: after a change in `godot/native/solver.cpp` run `godot/native/build.bat` (needs Visual Studio), make the same change in `solver.gd`, and restart Godot
- Give every Godot call a `timeout` of about 50 s, and run the parts of a slow test side by side (at most 6 at once). Measure speed (`tests/bench.gd`) alone
- Harmless lines: `Parameter "m" is null ... mesh_get_surface_count`, `leaked`, `resources still in use`, and the crash when a test quits

## In a cloud session (Linux, no graphics card, gone when the session ends)
- Godot 4.2.2 for Linux comes from its GitHub releases. Work in a copy outside the repository: importing writes about 150 `.import` files into `sounds/`
- The dll is for Windows only. For the fast physics build `solver.cpp` with g++ in that copy (there `static alignas(8)` must read `alignas(8) static`) and add a `linux.x86_64` line to `hermitage.gdextension`. The owner does not want this in the project for now
- Pictures: install `mesa-vulkan-drivers`, then `xvfb-run` with `--fixed-fps 60`. How it feels and how fast it runs only the owner's PC can tell

## Files of the Godot version
`godot/README.md` lists every script, every test with its command, and what to know before changing something. Read the part you need.

## Files of the browser version (plain scripts sharing one scope, loaded in this order)
| File | What it holds |
|---|---|
| rules.js | materials, layers of the body, `strike()`: what a blow does |
| body.js | your strength, endurance, carrying |
| physics.js | own XPBD solver: bodies, joints, ropes, gears, ground contact (gravity 14) |
| world.js | three.js r128 scene, base models, pixel filter and fog |
| land.js | valley generator (LAND) and its drawing (WILD) |
| sound.js | every sound, made in code (SYN), speech included |
| flesh.js | ring-built bodies, painted textures, wounds and dents |
| people.js | human rig, weapons (WP) |
| beasts.js | animals: the same rig on four legs, own organ layers |
| craft.js | materials, chipping, grinding, `toolOf()`: what a tool can do |
| gear.js | armour, its gaps, shields |
| machine.js | building parts, blueprint to physics |
| game.js | everything that ties it together: input, fighting, AI, gathering, workbench, saving, main loop |

`craft.js` and the first half of `land.js` need no graphics.

## Lessons that cost time
Godot:
- A test hangs without a word when a script has a mistake. Check it first with `--check-only`
- Names of a test's parts go after `--`, with spaces between them. Without it, everything runs. Joined by a comma nothing runs, and it still says ALL GOOD
- test_physics.gd compares with the browser version. A number changed on purpose in rules.gd must be set back there, as `bone` and `hide` are
- Do not replace a `.wav` that has an `.import` file: the old sound keeps playing. Use a new name
- A new look needs a picture before it is called done: run a script with a window, save the viewport, look at it. `shot()` in `tests/shots.gd` shows how
- In the JSON of a test's machine write `0.8`, not `.8`: otherwise it is not read and the old machine stays, without a word
- A test that fails by chance can still hide a real mistake: run that part about nine times in the old and in the new version and compare. That is how the wrong weight on loose heads was found
- Measure a fight before changing its numbers: blocks against the troll never counted, and no one had noticed

Browser version:
- Files share one scope: a function name used twice silently replaces the first. Check the files joined together with `node --check`.
- Every creature runs in a context (`inC(C, fn)`); `CX`, `tr`, `PARTS` mean "the current one".
- `loop()` catches errors so one mistake never stops the game. Look in the browser console.
- Sounds: play voices at an unchanged speed, or the pitch drifts.

## Known limits
Fights were balanced mostly by automatic players. The browser version keeps the old troll, the softer bones and the old sounds; there meat and leather have no use, and gathered logs cannot be used for building.

## Plan
1. Done: the Godot version is the game now. The browser version stays as the reference.
2. Bring over what is still missing (see Next), one system at a time.
3. Then ghost plans, day and night, waves, bases under attack, leaders and artifacts.
