# Hermitage: notes for whoever works on this next

## What the owner wants
- Name: **Hermitage**. Never "Grimworld" or "Troll Trap". A passion project; a game jam (end of January 2027) is secondary.
- Open world, most likely generated, solo or co-op. Mood: brutal, Berserk-like. Detail level aimed for: roughly Valheim. Current graphics are placeholders and will be overhauled later.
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
- Keep tests short: one quick check per change.
- Show only errors from Godot, not the full log.
- Don't refactor things the owner didn't ask about.
- Keep replies short.
- At the end of each task, update the Status list below: what works and what comes next.
- Keep this file under 200 lines.

## Status (Godot version, in `godot/`)
Works:
- Building, machines, physics, fighting, wounds, the valley with the king's camp, guards that see and hear and find their way to you (the king no longer gets stuck)
- Wheels: carts roll, can be pushed, ridden and cranked; trees stop them
- Axles: turn in every beam or wall they pass through and take along all gears and wheels on them. "Geared wagon" is a ready example
- Shield: Shift+X drops it, Shift+G throws it flat and spinning. R puts the weapon on your belt or back and draws it again; with a second one in the hand they change places. Thrown weapons also hit somebody right in front of you
- Troll: the owner's own model (TrollTexture.fbx and .png, made with Meshy), cut into the eleven body parts. Wounds, burns and lost limbs keep its painted skin. `TROLL_HEAD` in fighter.gd picks the head
- Men: the owner's own models (BodyTexture.fbx, HeadTextures.fbx). One body, six heads split into separate pieces; every man gets a random head, hair, beard, skin tone, clothes, sleeves, bracers, sometimes bare feet. Faces blink, scowl, scream. Armour and clothes follow the new body. You always have the scarred head
- Crank speed slider (1 to 20 times) in the panel while you play, for testing
- Fire: spreads through wood, buildings collapse, people burn, torches, earth, rain and water put it out

Known problems:
- In a raid one raider by the gate sometimes needs 17 s to reach you instead of 11
- Trees, grass and wooden weapons do not burn
- Axles do not bend or snap under a load, they only break from blows, fire or torn joints. A rope does not wind onto a bare axle
- The troll's skirt is stiff: its thighs can poke through on big steps. Its right shoulder shows a seam up close
- All men have the same height and build, the fat head too. Hair and beards are simple shells made by code
- Heavy wheels top out near 80 rad/s, however fast you crank (rounding in the solver slows them)
- Godot crashes when a test that loads the game quits, after all results are in (older than the axles)

Next:
- Nothing decided yet. The owner tries axles, wheels, fire and the shield and belt keys, the new troll and the new men, then says what feels wrong
- New voices: the owner makes cries on the ElevenLabs website and puts them into `Sounds/` (Grunt1.mp3 and so on); then they get cut, evened out and built in, with voice lines made through the plugin. The git tag `before-new-sounds` is the game with the old sounds

## Files (plain scripts sharing one scope, loaded in this order)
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

`rules.js`, `craft.js`, the first half of `land.js` and `SYN` in `sound.js` need no graphics. Move those first when porting.

## Lessons that cost time
- Files share one scope: a function name used twice silently replaces the first. Check the files joined together with `node --check`.
- Every creature runs in a context (`inC(C, fn)`); `CX`, `tr`, `PARTS` mean "the current one".
- `loop()` catches errors so one mistake never stops the game. Look in the browser console.
- Sounds: play voices at an unchanged speed, or the pitch drifts.

## Known limits
The browser version keeps the old troll. Meat and leather have no use yet. Gathered logs cannot be used for building yet. Fights were balanced mostly by automatic players.

## Plan
1. Small Godot test: walk in the forest, chop one tree, fight one man, in new light. Compare with this version.
2. If it feels better, bring systems over one at a time. This version stays as the reference.
3. Then ghost plans, day and night, waves, bases under attack, leaders and artifacts.
