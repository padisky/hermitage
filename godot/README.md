# Hermitage in Godot 4.2.2

Open `project.godot` and press F5. It starts in building. "Enter the valley" starts the adventure at the mouth of the valley; Enter runs your machine where you built it; Esc goes back. "Build before the king's camp" moves the building place into the valley.

| File | What it holds |
|---|---|
| scripts/solver.gd | the physics, same as `physics.js`, 960 small steps a second |
| scripts/rules.gd | materials, weapons, armour, layers of the body, `strike()` |
| scripts/machine.gd | building parts, blueprint to physics, how things break |
| scripts/fighter.gd | one body for you, men and troll: wounds, walking, blows |
| scripts/wield.gd | weapons and shields in the hands as real things: weight, speed, what they touch |
| scripts/builds.gd | the four bodies of the men: which heads fit, how often they come, weight, strength, fat and muscle. `only` forces one body for a test |
| scripts/brain.gd | how the others fight |
| scripts/mind.gd | what those in the valley see and hear, how they call for help, search, lose heart, flee and beg |
| scripts/troll.gd | what the troll does: slam, sweep, grab and throw, boulders |
| scripts/bones.gd | the skeleton: what blows do to bare bone, falling apart, crawling, biting, its jaw |
| scripts/goblin.gd | goblins: their body, the gang, sneaking, stabbing and running, sawing ropes and pulling off gears |
| scripts/skull.gd | how a head breaks: a hole where it was hit, each with its own shape, or the whole head gone (`BLAST`). `warm()` measures all heads while the game loads, a new head model has to be added there |
| scripts/pierce.gd | what goes right through somebody: where it comes out, how far it goes on (`DRAG`), the torn wound behind, holes you can look through (`WIDE` and thicker) |
| scripts/scraps.gd | blows on the dead and on torn off parts: cut off, chopped in two, burst, crushed by stones. The living are not touched by it |
| scripts/flex.gd | bending wood: which parts bend, how far, how they turn stiff again, how they snap |
| scripts/iron.gd | iron that gives way and stays bent: where it starts (`SOFT`), when it tears (`TEAR`), blows that bend it (`shove()`), plates with bulges and curled holes, warped gears |
| scripts/blades.gd | the long blade, the axe head and the saw you can build: which side is sharp (`tool()`), what they do to people, wood and ropes, how they look. `ahead()` finds points and edges one step before they touch somebody, `_ram()` what pushes behind them |
| scripts/heft.gd | the weight behind a spot that strikes or is struck: `Heft.at()`. What is nailed together is one lump, hinges and gears pass on a part |
| scripts/mend.gd | the repair hammer: `wrong()` compares the machine with a whole twin of it built from the plan, `blow()` mends one thing, `_bring()` takes a part over from the twin |
| scripts/timber.gd | hurt wood, only drawn: torn ends, notches, dents, cracks, walls and platforms with holes |
| scripts/vale.gd | the valley: hills, stream, path, trees, all from one number (`sd`) |
| scripts/camp.gd | the king's camp as building parts, who lives in the valley and where, the chests |
| scripts/game.gd | input, hands, throwing, hits, camera |
| scripts/editor.gd | building with the mouse: tools, handles, flat views, loads in colour |
| scripts/shaping.gd | what moving, turning, resizing and gears do to a plan. No graphics |
| scripts/trial.gd | tests your machine in the background: what would snap, what moves where |
| scripts/fire.gd | what burns, how fire spreads, how burnt wood gives way, torches, earth, how others react |
| scripts/burns.gd | people on fire: clothes, skin, flesh, panic and rolling |
| scripts/flames.gd | flames, smoke, embers, their light, black wood and burnt skin |
| scripts/ui.gd | colours, letters and buttons of all panels |
| scripts/land.gd, models.gd, fx.gd, sfx.gd, hud.gd | the look, the sound, the words |
| scripts/look.gd | light, sky, weather, pixels, ink. `HOURS` and `SKIES` at the top hold all colours and strengths of the clean look, `GRIM` the hours of the grimy one; `set_` the switches of the look on screen, `other` those of the other. `use()` changes over. Your own settings are kept in `user://look.cfg` |
| tools/cut_troll.py, cut_men.py, cutter.py, build_model.gd | cut the troll out of TrollTexture.fbx, and the four bodies and six heads of the men out of BodyTexture.fbx, FatBody, MuscularBody, SkinnyBody and HeadTextures.fbx (needs Blender), and write models/troll.res and men.res. Hair and beards are grown by cut_men.py. How to run them stands at the top of each. `SHAPE` in models.gd is the outline of the cut body: clothes and armour follow it |
| tools/make_sounds.py | makes the footsteps, the blows on flesh, wood and dull metal, rain, thunder and fire. `MY_STEPS` and `STEPS` in game.gd are how loud your own steps and those of others are |
| tools/cut_voices.py | cuts the recordings in ../Sounds into single cries, chops, tears and groaning wood (man_*, hack, tear, tension), needs Blender. Seconds and loudness stand at its top |
| tools/cut_skeleton.py | takes the skeleton in SkeletonTexture.fbx apart (needs Blender), then build_model.gd writes models/skeleton.res |
| tools/make_bone_sounds.py | the placeholder sounds of the skeleton |
| tools/cut_goblin.py | cuts the goblin in GoblinTexture.fbx into body parts and rags (needs Blender), then build_model.gd writes models/goblin.res |
| tools/make_goblin_sounds.py | the placeholder voices of the goblins, and the sounds of their sawing |
| tools/make_rope_sounds.py | ropes that creak, strands that pop, the snap, a slack rope that is cut |
| tools/make_iron_sounds.py | iron that bends and tears, a saw in wood, flesh and iron. Uses the first half of make_rope_sounds.py |
| tools/make_fire_sounds.py | wood that catches, bursting knots, burning flesh, earth, the roar of a big fire |

Tests (use the `_console` program):
- `--headless --path godot --script res://tests/test_physics.gd`: same numbers as the browser version
- `--headless --path godot --script res://tests/test_play.gd`: builds, throws, fights
- `--headless --path godot --script res://tests/valley.gd -- <folder> [names]`: the valley. Names: views ground fast sneak raid beg wounds troll king smash machines duel fps. `plain` uses the slow solver. views, beg and fps need a window
- `--headless --path godot --script res://tests/senses.gd`: what guards notice (shouts, hills, built things, a thrown sword in the back)
- `--headless --path godot --script res://tests/arms.gd`: no arm goes through the body or round the back (add names of weapons or scenes, `-- where` shows each bad moment)
- `--path godot --script res://tests/test_input.gd`: real mouse and keys, opens a window
- `--path godot --script res://tests/shots.gd -- <folder>`: takes pictures
- `--path godot --script res://tests/shots_look.gd -- <folder> [clearing close valley camp fps] [Dusk Night Eclipse]`: both looks side by side, with their brightness. Aim: about .32 on average in the clearing
- `--path godot --script res://tests/shots_close.gd -- <folder>`: wounds up close, and a check that no surface is inside out
- `--headless --path godot --script res://tests/hands.gd`: drop and throw the shield, put the weapon away and draw it. Names: drop throw close sheath
- `--headless --path godot --script res://tests/voices.gd`: which cry comes when
- `--headless --path godot --script res://tests/weight.gd`: blows by weight. Names: guard miss fly kick arm down
- `--headless --path godot --script res://tests/bones.gd`: the skeleton. Names: wounds crawl bite fight
- `--headless --path godot --script res://tests/goblin.gd`: goblins. Names: sneak body rope spring chain high gear axle wagon fall caught
- `--headless --path godot --script res://tests/bodies.gd`: the four bodies. Names: blows fight. Pictures, with a window: `-- pics <folder> stand necks wear armour act dead`
- `--headless --path godot --script res://tests/scraps.gd`: corpses and loose parts that get cut, crushed and chopped in two. Names: limbs skull loose kinds stone living places. Pictures, with a window: `-- pics <folder> man goblin troll half blast`, add `grimy` for the grimy look, `heads` for a sheet of twelve broken heads each
- `--headless --path godot --script res://tests/pierce.gd`: what goes right through. Names: spear fast log stays man ram stab. Pictures, with a window: `-- pics <folder> troll man spear stays`, add `grimy`
- `--headless --path godot --script res://tests/wood.gd`: walls and platforms that break plank by plank. Names: axe (or only Pine, Oak) club foot deck rope fire fly speed
- `--headless --path godot --script res://tests/flex.gd`: bending wood, Ballista and Catapult. Names: load kinds snap blow post loose hold stone fire groan rope ballista catapult. Pictures, with a window: `-- pics <folder> beam plank snap worn post ballista catapult floor`
- `--headless --path godot --script res://tests/iron.gd`: iron that bends, and blades. Names: load stone post tear blow hold sheet gear tools blade axe saw flesh rope wall bench whirl foes ram thick. `-- make` writes "Saw bench" and "Whirling blades" again. Pictures, with a window: `-- pics <folder> beam post plate gear blades saw ready`
- `--headless --path godot --script res://tests/heft.gd`: the weight behind a blow. Names: true man slow wall spin
- `--headless --path godot --script res://tests/mend.gd`: the repair hammer. Names: bent frame swing cart gears wall hand camp. Pictures, with a window: `-- pics <folder>`
- `--headless --path godot --script res://tests/spokes.gd`: parts that turn with gears, wheels and axles. Names: arm axle mill kinds tools rod move jam tear hit. `-- make` writes "Whirling beams" again
- `--headless --path godot --script res://tests/climb.gd`: jumping onto beams, and that both solvers see the same floor
- `--headless --path godot --script res://tests/wheels.gd`: carts, crank, axles, ram, hills. Names run only those parts, also side by side: flat push ride ram_ lose place axle spin draw hill tree. `-- make` writes the ready-made carts again
- `--headless --path godot --script res://tests/fire.gd`: names: beam house rain man torch rope guard troll
- `--path godot --script res://tests/shots_fire.gd -- <folder>`: pictures of fire, needs a window
- When a script has a mistake, a test hangs without a word. Check first: `--headless --path godot --check-only --script res://scripts/game.gd`

Not brought over: animals, gathering, crafting, saving a game, strength training and the guided build.

## Good to know
- What is under your feet: `floor_at()`, in solver.cpp and solver.gd alike. Boxes lift you half a metre by themselves, beams, logs and great stones a quarter, moving ones 15 cm. `aloft` means somebody stands on a thing: beams as high as his feet then let his legs pass
- Wheels: a wheel is a gear part with `wheel = true`. For the solver it is a body with `disc > 0`, no boxes and one capsule, whose `cr` is half its thickness. It touches the ground with its round edge. Solver.cpp and solver.gd both know it.
- What is fixed to a gear, wheel or axle is an ordinary nail link between the two. `riders()` in machine.gd is everything that turns as one with it, `jammed()` says that it is also nailed to something that stands still. `bearings()` leaves out what is nailed to the axle. `th` of a gear is only kept up to date when it has a crank or meshes, otherwise ask `theta()`.
- Trees stop rolling and thrown things only through `_trees()` in game.gd: trunks become real bodies while something heavy moves near them.
- The skeleton has `kind == "man"` and `bony == true`, so it moves and fights like a man. What is about flesh asks for `bony` first.
- Goblins have `kind == "man"` and `gob == true`. Places for the hands are measured on a man and multiplied by `C.size`; wounds are worked out on a man of that size too (`strike_at()`). `job` is what their hands work at, and with `job.hang` they hang from it.
- A wall or platform with holes has `gone` (the numbers of its missing cells, see `grid()` in machine.gd) and `off` (where the middle of the whole part sits in its body). Each time a plank breaks the part is made anew with a new id; `mach.heirs` holds what it turned into, `mach.took` the energy it needed.
- Bending wood: a part that bends is a row of 3, 5 or 7 stiff bodies (`segs` in `Live`), joined by `grain` joints. `l.body` is only one of them: use `M.near()`, `spot()`, `hit()`, `solids()`, `span()` and `held_at()`, never `l.body`, for a place on a part. `off` is where a piece sits in the whole part, `sub` marks it as a piece.
- Bending wood, the joints: all springs of a part come first, all dampers after them, or it sags half as much again. Each piece needs a minimum of spin weight along its length (`weigh()` in flex.gd), or chains on it buzz. `GIVE` in rules.gd times `flex` of the wood times the part's own `flex` (percent) says how far it bends before it snaps; the strength does not change.
- Wood bends only while you play (`mach.limber`). In build mode and for the load colours it is stiff. At most `MOST` parts bend at once, those that would bend most come first. The picture bends with a small skeleton (`supple()` and `sway()` in models.gd).
- Iron: a part that bends has `segs` like wood, but its joints give way inside the solver (`yield_`, `hard`, `worn` in solver.gd and solver.cpp; change both, then build the dll). It is stiff again once it lies still, `bent` keeps its shape. The solver never snaps it by load, only `l.tears` does.
- A blade is a beam with `blade` ("long" or "axe") and `roll`, a saw a gear with `saw`. What a saw has cut so far stands in `kerfs`. Whoever it cuts must be changed through `f.soon`, never from inside a solver step.
- An inline function (`func(x): ...`) cannot call a static function of its own script in Godot 4.2. Write `self.` before it.
- A test that swings a weapon has to put the camera in its place too: blows go where the camera looks.
- Fire: each piece of wood is a row of spots (`Spot` in fire.gd) with heat, flame and wood left. `CHAR` is how fast wood burns away: everything about 100 times faster than real. Burnt wood lowers `bsig` and the strength of its joints, the physics does the rest. Trees, grass and wooden weapons do not burn.
- `DEEP` in burns.gd: seconds in a full flame until skin is red, blisters, is burnt to the flesh, is gone. Burning people are steered by `panic()`, not by mind.gd or brain.gd.
- The ground is exactly flat within `FLAT` of the middle, so machines stand as they always did. Outside it `sim.ground_at()` gives the height; the solver knows the same hills in C++ and in script (`hills` in solver.gd). Never assume the ground is at 0.
- Parts of the camp have `camp = true` and ids from 5000. They are never saved with your machine and cannot be selected.
- People in the valley appear when you come within 88 m (`_arrive()` in game.gd). Those with `brain.home` think with mind.gd; those called with 1 and 2 only fight. What makes a noise calls `noise()`.
- Wounds last: a limb that `hang`s is useless until `splint()` in fighter.gd. Splinted it works, weakly; two sleeps by a fire heal it. `sleep()` in game.gd does the rest: time of day, blood, pain, and everybody goes back to his place.
- `bone`, `keen` and `hide` in rules.gd say how tough bones and the hide of the troll are. test_physics.gd sets them back to the browser version before it compares. `_target()` in mind.gd picks whom a called troll or man fights.
- The troll's moves are in `MOVES` in troll.gd. The pose says where its muscles want the arm and the club, `tools()` gives them their weight (`heavy` in wield.gd), `touch()` finds what they meet. The pose waits when the club lags behind (`act.sp`). Outside the blow itself the club only shoves people. A sweep also breaks walls and machines. `bounds()` stops the arm and the club where a shoulder and a wrist would: after changing a move, run `weight.gd -- arm`. What it throws must not have `thrown` set, or it would spare you.
- Trees: each look has its own set (`_clean` and `_grim` in land.gd), on the same spots and with the same trunks to bump into. `_gap` says where the forest has holes, `_sort()` which tree is crooked or dead.
- Graves, dead trees, skulls, crows and the ruined keep are switched off: `SIGNS` at the top of land.gd brings them back.
- Faces are painted by a shader, `face()` in models.gd. `_mimic()` in fighter.gd moves them: blinking, anger, screaming, dead eyes.
- The game counts in 60 steps a second. `frame()` in game.gd draws the moments in between, so read positions from the bodies, never from the nodes.
- The physics runs in C++: `native/solver.cpp`, built by `native/build.bat` (needs Visual Studio with C++) into `hermitage.dll`. A Godot that is open keeps using the old one until you restart it. If the dll is missing, the game falls back to the same solver in script, only much slower. solver.gd is the bridge: never write `sim.ignore` or `sim.soft` by hand, use `pass_through()` and `let_part()`.
- Meshes from `box()`, `cyl()`, `ball()` and `loft()` in models.gd are shared. Never change one you got from there.
- A weapon is a dictionary. `cut` says which piece of the whole weapon it is, `R.weapon()` works out what that piece can still do, `R.halves()` breaks it. `me.gun()` is what is in the hand now: do not read `R.WEAPONS[arm]` directly.
- Torn bodies: `burst()`, `_rip()`, `_torn()` and `_gib()` in fighter.gd. At most 45 loose lumps lie about, then the oldest goes. At most 10 corpses.
- Wounds with a shape: `_reshape()` in fighter.gd decides how big and how deep, `carve()` in models.gd (and the same in `native/carve.h`) bends the mesh. Skin, clothes and armour are bent together. At most 8 on one body part, light ones are only painted. `shots.gd -- <folder> dents` shows one of each.
- Moving and striking: nothing in a pose may jump. Hands run on springs (`_ease()`), the path of a blow is `_way()` and `swing()`, the feet are `_step_feet()`, the hips turn before the shoulders and the shoulders before the arm. A weapon is stopped with `halt()`, never by setting `act.stop`. `tests/smooth.gd` measures the jumps (add `-- where` to see when).
- Arms: `arm_room()` says where a hand can be, seen from the breast. The pose (`_room()`) and the real weapon (`_drive()` in wield.gd) both obey it, `_elbow()` keeps the elbow outside the trunk. A blow that starts inside the body loses its strength there, so draw it back beside or in front of it.
- Senses: noises made in one moment are heard by all in the next (`heard`). `Mind.shown()` looks for head, shoulders and belly, past hills and everything built.
- One blow runs into the next: `open()` says when, `start_blow()` shortens the way, `want` in game.gd keeps an early click for half a second. Foes do it too (`combo` in brain.gd).
- Shape of an attack: `DRAWN`, `LANDS` and `RUN_OUT` in fighter.gd say where the hand is drawn back, where it lands and where it runs out, for a cut from the right, left, above and below. `_bow()` joins them, `EL_DRAWN` and `EL_OUT` turn the elbow out. The arm is stretched from where the shoulder really is (`far`), less so when somebody stands very close. After changing any of it, run `blades.gd -- reach speeds` and set `DRIVE` in wield.gd again. `shots.gd -- <folder> moves` draws every attack and every way of walking.
- Weapons and shields (`wield.gd`): the pose only says where the hand wants them, `_drive()` pushes them there with limited strength, `_touch()` finds what they meet. Whatever is met first counts: shield, other weapon, body or machine. There is no blocking by direction. Damage comes from `joules()`, the true speed of the spot that lands; `DRIVE` makes a clean blow worth what the table in rules.gd says. A weapon that only brushes somebody nicks. Foes can hit each other. `guard_p` in game.gd is where the mouse holds your shield, `cover()` in fighter.gd is where a guard has to be. `tests/blades.gd` measures all of it.
- Right through: `R.strike()` says what force is left, `drive()` in pierce.gd what becomes of it: the thing sticks out behind, or it is gone. What happens when its point gets there waits in `soon` in fighter.gd. A speed changed inside `contact()` is lost, the solver works it out anew: do it through `soon`. A thick thing snaps a spine instead of boring through it (`SNAP` in rules.gd).
- Broken limbs: `HEAVY` and `HANG` in fighter.gd are how stiff and how far they swing, `_haul()` carries them along with the body. Push a body part with `push()`, not with `sim.vpush()`.
- Dummies have `brain.dummy` and never strike.
- Whatever is slow the first time goes into `warm()` in models.gd, so that it happens while loading and not in a fight.
- Speed: `tests/bench.gd` (add `-- window` for frames a second) and `tests/hitch.gd` (single slow pictures). The counter in the corner is `_count()` in game.gd.
- Bodies that lie still are left out of the solver (`_who_moves()` in solver.gd). Anything that ties or frees one must set `sim.stir = true`.
- `shots.gd -- <folder> strips` makes rows of pictures of walking, running, blows, falling and getting up.
