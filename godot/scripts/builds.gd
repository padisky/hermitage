extends RefCounted
## The four bodies a man can have: the first one, a muscular, a skinny and a fat one. How thick, wide and heavy they are was
## measured on the models when they were cut (tools/build_model.gd), only what you cannot see on a model stands here.

const F := preload("res://scripts/fighter.gd")
const Mo := preload("res://scripts/models.gd")

## n: how often they come. heads: which faces fit. sh, leg: how far out shoulder and hip sit, wide: the feet when he stands
## might: how strong he is for it, fast: how quick on his feet
const KINDS := {
	"": {n = 40, heads = ["young", "old", "scarred", "broken"], might = 1.0, fast = 1.0},
	"muscular": {n = 20, heads = ["broken", "scarred"], sh = .297, leg = .116, wide = .125, might = 1.3, fast = 1.0},
	"skinny": {n = 22, heads = ["gaunt", "old"], sh = .199, leg = .08, wide = .09, might = .8, fast = 1.05},
	"fat": {n = 18, heads = ["fat"], sh = .302, leg = .14, wide = .15, might = 1.05, fast = .82},
}
static var only := "any" ## a test that needs everybody to be alike puts one of the names here
static var _made := {}


static func draw() -> String:
	if only != "any":
		return only
	var q := randf() * 100.0
	for k in KINDS:
		q -= KINDS[k].n
		if q < 0.0:
			return k
	return ""


## MAN in fighter.gd with the measures of this body
static func body(b: String) -> Dictionary:
	if b == "":
		return F.MAN
	if _made.has(b):
		return _made[b]
	var c := F.MAN.duplicate(true)
	var k: Dictionary = KINDS[b]
	var was: Dictionary = Mo.measures(b)
	c.M = 0.0
	for n in c.parts:
		var d: Array = c.parts[n]
		if was.h.has(n):
			d[2] = (d[2] as Vector3) * was.h[n]
			d[3] *= lerpf(1.0, was.size[n], .72 if b == "fat" else 1.0) # fat is light, and his clothes hang loose
		c.M += d[3] * (2.0 if n in ["upperarm", "forearm", "thigh", "shin"] else 1.0)
	c.sh.z = k.sh
	c.leg.z = k.leg
	c.wide = k.wide
	c.might = k.might
	c.fast = k.fast
	c.shove *= k.might
	c.mid = was.mid # where the middle of a part is: a belly sticks out to the front
	c.girth = was.girth # how much further the trunk reaches: front, back, side
	c.flesh = was.flesh if b == "fat" else {} # m of fat under the skin
	c.meat = was.flesh if b == "muscular" else {} # m of muscle more than others have
	c.thin = .78 if b == "skinny" else 1.0
	for n in ["blood", "fatal", "floor"]:
		c[n] *= pow(c.M / F.MAN.M, .6)
	c.D *= pow(c.M / F.MAN.M, .33)
	_made[b] = c
	return c
