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
Troll still has its old body and simple attacks. Meat and leather have no use yet. Gathered logs cannot be used for building yet. Fights were balanced mostly by automatic players.

## Plan
1. Small Godot test: walk in the forest, chop one tree, fight one man, in new light. Compare with this version.
2. If it feels better, bring systems over one at a time. This version stays as the reference.
3. Then ghost plans, day and night, waves, bases under attack, leaders and artifacts.
