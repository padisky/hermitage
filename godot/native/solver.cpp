// The rigid body solver of Hermitage as machine code. It does the same as scripts/solver.gd, only much faster,
// and lets whole heaps fall asleep. solver.gd packs the state, calls RUN once per moment and unpacks what moved.
// If this file is missing for a system, the game falls back to the slow script version by itself.
// Build: native/build.bat (needs Visual Studio with C++).

#include "gdextension_interface.h"
#include <algorithm>
#include <cfloat>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <unordered_map>
#include <unordered_set>
#include <vector>

// ------------------------------------------------------------------ small maths

struct V {
	double x = 0, y = 0, z = 0;
	V() {}
	V(double a, double b, double c) : x(a), y(b), z(c) {}
	V operator+(const V &o) const { return V(x + o.x, y + o.y, z + o.z); }
	V operator-(const V &o) const { return V(x - o.x, y - o.y, z - o.z); }
	V operator*(double k) const { return V(x * k, y * k, z * k); }
	V operator*(const V &o) const { return V(x * o.x, y * o.y, z * o.z); }
	V operator/(double k) const { double i = 1.0 / k; return V(x * i, y * i, z * i); }
	V operator-() const { return V(-x, -y, -z); }
	void operator+=(const V &o) { x += o.x; y += o.y; z += o.z; }
	void operator-=(const V &o) { x -= o.x; y -= o.y; z -= o.z; }
	void operator*=(double k) { x *= k; y *= k; z *= k; }
	double dot(const V &o) const { return x * o.x + y * o.y + z * o.z; }
	V cross(const V &o) const { return V(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x); }
	double len2() const { return x * x + y * y + z * z; }
	double len() const { return std::sqrt(len2()); }
	V norm() const { double l = len(); return l > 0 ? *this / l : V(); }
	V abs() const { return V(std::fabs(x), std::fabs(y), std::fabs(z)); }
	double operator[](int i) const { return i == 0 ? x : i == 1 ? y : z; }
	bool ok() const { return std::isfinite(x) && std::isfinite(y) && std::isfinite(z); }
};

struct Q {
	double x = 0, y = 0, z = 0, w = 1;
	Q() {}
	Q(double a, double b, double c, double d) : x(a), y(b), z(c), w(d) {}
	Q inv() const { return Q(-x, -y, -z, w); }
	Q operator*(const Q &o) const {
		return Q(w * o.x + x * o.w + y * o.z - z * o.y, w * o.y + y * o.w + z * o.x - x * o.z, w * o.z + z * o.w + x * o.y - y * o.x, w * o.w - x * o.x - y * o.y - z * o.z);
	}
	V operator*(const V &v) const {
		V u(x, y, z);
		V t = u.cross(v) * 2.0;
		return v + t * w + u.cross(t);
	}
	void norm() {
		double l = 1.0 / std::sqrt(x * x + y * y + z * z + w * w);
		x *= l; y *= l; z *= l; w *= l;
	}
	double dot(const Q &o) const { return x * o.x + y * o.y + z * o.z + w * o.w; }
};

static inline double clampd(double v, double a, double b) { return v < a ? a : v > b ? b : v; }

// q turned a little by d, as the script does it
static inline void nudge(Q &q, const V &d) {
	Q t = Q(d.x, d.y, d.z, 0) * q;
	q.x += t.x; q.y += t.y; q.z += t.z; q.w += t.w;
	q.norm();
}

// ------------------------------------------------------------------ what there is

static const double GRAV = 14.0, DRUM = 0.12, HANDLE = 0.45, CRANKSPEED = 9.0, TAU = 6.283185307179586;
static const int BINS = 14;

enum { PART = 1, LOOSE = 2, LEG = 4, MINE = 8, GHOST = 16, DOOR = 32, WALK = 64, HELD = 128, STUCK = 256, FLY = 512, CRANK = 1024, NAMED = 2048, DEAF = 4096 };
enum { NAIL, HINGE, BALL, STAB };

struct Body {
	bool on = false;
	int64_t id = 0;
	V p, v, w, pp;
	Q q, pq;
	double im = 0, rim = 0, m = 0;
	V ii, rii;
	int root = -1;
	double damp = .08;
	int flags = 0;
	std::vector<V> ca, cb, bo, bh, pts;
	std::vector<double> cr;
	double br = 0, disc = 0;
	int grp = -1;
	int64_t who = 0;
	double thrown = 0, free_t = 0, cool = 0, emin = 0;
	int drive = 0; // 1: somebody cranks it, -1: the other way
	double press_f = 0;
	V press, press0;
	int par = -1;
	Q rel0i;
	double th = 0, top = 0, ratio = 1;
	// bending
	bool bend = false, rec = false;
	int bx = 0, bfix = 0, ci[2] = { 1, 2 };
	double bl = 0, bsig = 1, cs[2] = { 1, 1 };
	V bf[BINS], bc[BINS], bu, bv0, bw0;
	double bload = 0, bat = 0, bpeak = 0;
	// what the script last heard of it
	float sent[13] = {};
	float speed = 0; // of a part that muscles move
	// rest
	bool asleep = false, slept = false, moved = false, told = false;
	int isl = -1, slow = 0;
	double still = 0, told_th = NAN, told_top = NAN;
	V ap;
	Q aq;
	std::vector<int> sup; // what it lay against when it fell asleep
	bool dyn() const { return im != 0.0 && root < 0; }
	// a rolling wheel: a flat disc with a round rim. Gears have a disc too, but they also have a box
	bool wheel() const { return disc > 0 && bo.empty() && ca.size() == 1; }
	V to_w(const V &l) const { return q * l + p; }
	V to_l(const V &x) const { return q.inv() * (x - p); }
};

struct Root {
	V p, pp, v, goal;
	float sent[3] = { NAN, NAN, NAN };
	double im = 0, force = 0;
	bool on = false, shield = false, runs = false, aloft = false;
	std::vector<int> parts;
};

struct Joint {
	bool on = false, dead = false;
	int kind = 0, a = 0, b = 0;
	V la, lb, aa, ab, dir;
	Q rel;
	double lim = 1, give = 0, bend = 0, fmax = 0, mmax = 0, f = 0, mo = 0, load = 0, peak = 0, age = 0, s = 0, depth = 0, rate = 0;
	// iron: from this moment on (Nm, about each axis of b) it gives way for good. hard: how much stronger each radian makes it
	V yield;
	double hard = 0, worn = 0;
	bool flowed = false;
};

struct Rope {
	std::vector<int> b, drums;
	std::vector<V> l;
	double length = 0, now = 0, k = 0, give = 0, most = 1, f = 0, load = 0, peak = 0, age = 0, soft = 0;
	bool open = false, dead = false, idle = false;
	double old_length = -1;
	bool old_off = false;
};

struct Gear {
	int a, b;
	double ra, rb, s;
};

struct Pair {
	int a, b;
	bool off = false, touch = false;
	double hot = 0, asked = 0;
	int64_t key = 0;
};

struct Contact {
	int a, b;
	V ra, rb, n;
	double k, vn, mu;
};

struct Hit {
	int a, b;
	V pt, n, va, vb;
	double v, e;
};

struct Pit {
	double x0, x1, z0, z1, d;
};

// ------------------------------------------------------------------ the engine's side

static GDExtensionInterfaceGetProcAddress get_proc;
static GDExtensionClassLibraryPtr library;
static GDExtensionInterfaceVariantCall variant_call;
static GDExtensionInterfaceVariantNewNil variant_nil;
static GDExtensionInterfaceVariantDestroy variant_destroy;
static GDExtensionInterfaceVariantBooleanize variant_bool;
static GDExtensionInterfaceArrayOperatorIndex array_at;
static GDExtensionInterfacePackedInt32ArrayOperatorIndexConst pi32;
static GDExtensionInterfacePackedFloat32ArrayOperatorIndexConst pf32;
static GDExtensionInterfacePackedVector3ArrayOperatorIndexConst pv3;
static GDExtensionInterfacePackedColorArrayOperatorIndexConst pcol;
static GDExtensionInterfacePackedInt32ArrayOperatorIndex wi32;
static GDExtensionInterfacePackedVector3ArrayOperatorIndex wv3;
static GDExtensionInterfacePackedColorArrayOperatorIndex wcol;
static GDExtensionInterfaceStringNameNewWithLatin1Chars new_name;
static GDExtensionInterfaceObjectSetInstance set_instance;
static GDExtensionInterfaceClassdbConstructObject construct;
static GDExtensionTypeFromVariantConstructorFunc to_type[GDEXTENSION_VARIANT_TYPE_VARIANT_MAX];
static GDExtensionVariantFromTypeConstructorFunc from_type[GDEXTENSION_VARIANT_TYPE_VARIANT_MAX];
static GDExtensionPtrDestructor destroy[GDEXTENSION_VARIANT_TYPE_VARIANT_MAX];

struct Name {
	void *d = nullptr;
};
static Name n_class, n_parent, n_method, n_call;

typedef GDExtensionConstVariantPtr Arg;

template <int T, class R>
static R read(Arg a) {
	R r;
	to_type[T](&r, (GDExtensionVariantPtr)a);
	return r;
}
static double num(Arg a) { return read<GDEXTENSION_VARIANT_TYPE_FLOAT, double>(a); }
static int64_t whole(Arg a) { return read<GDEXTENSION_VARIANT_TYPE_INT, int64_t>(a); }
struct F3 {
	float x, y, z;
};
struct F4 {
	float x, y, z, w;
};
static F3 vec3f(Arg a) { return read<GDEXTENSION_VARIANT_TYPE_VECTOR3, F3>(a); }
static F4 quatf(Arg a) { return read<GDEXTENSION_VARIANT_TYPE_QUATERNION, F4>(a); }
static V vec(Arg a) {
	F3 f = vec3f(a);
	return V(f.x, f.y, f.z);
}
static Q quat(Arg a) {
	F4 f = quatf(a);
	return Q(f.x, f.y, f.z, f.w);
}

// a packed array or Array taken out of a variant for as long as this lives
template <int T>
struct Held {
	alignas(8) char d[16] = {};
	Held(Arg a) { to_type[T](d, (GDExtensionVariantPtr)a); }
	~Held() { destroy[T](d); }
};
typedef Held<GDEXTENSION_VARIANT_TYPE_PACKED_INT32_ARRAY> Ints;
typedef Held<GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY> Floats;
typedef Held<GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR3_ARRAY> Vecs;
typedef Held<GDEXTENSION_VARIANT_TYPE_PACKED_COLOR_ARRAY> Cols;
typedef Held<GDEXTENSION_VARIANT_TYPE_ARRAY> Arr;

static std::vector<int> ints(Arg a, int n) {
	Ints h(a);
	std::vector<int> r(n);
	for (int i = 0; i < n; i++) r[i] = *pi32(h.d, i);
	return r;
}
static std::vector<double> floats(Arg a, int n) {
	Floats h(a);
	std::vector<double> r(n);
	for (int i = 0; i < n; i++) r[i] = *pf32(h.d, i);
	return r;
}
static std::vector<V> vecs(Arg a, int n) {
	Vecs h(a);
	std::vector<V> r(n);
	for (int i = 0; i < n; i++) {
		const F3 *f = (const F3 *)pv3(h.d, i);
		r[i] = V(f->x, f->y, f->z);
	}
	return r;
}

template <int T>
static void put(GDExtensionVariantPtr to, const void *v) {
	variant_destroy(to);
	from_type[T](to, (void *)v);
}

struct Writer {
	void *arr;
	int64_t at = 0, most;
	Writer(void *a, int64_t n) : arr(a), most(n) {}
	GDExtensionVariantPtr next() { return array_at(arr, at < most ? at++ : most - 1); }
	void num(double v) { put<GDEXTENSION_VARIANT_TYPE_FLOAT>(next(), &v); }
	void whole(int64_t v) { put<GDEXTENSION_VARIANT_TYPE_INT>(next(), &v); }
	void vec(const V &v) {
		F3 f = { (float)v.x, (float)v.y, (float)v.z };
		put<GDEXTENSION_VARIANT_TYPE_VECTOR3>(next(), &f);
	}
	void quat(const Q &q) {
		F4 f = { (float)q.x, (float)q.y, (float)q.z, (float)q.w };
		put<GDEXTENSION_VARIANT_TYPE_QUATERNION>(next(), &f);
	}
};

// ------------------------------------------------------------------ shapes

static void seg_seg(const V &p, const V &q, const V &a, const V &b, double &s, double &t) {
	V u = q - p, v = b - a, w = p - a;
	double aa = u.dot(u), e = v.dot(v), f = v.dot(w), c = u.dot(w);
	s = 0;
	t = 0;
	if (aa < 1e-9 && e < 1e-9) return;
	if (aa < 1e-9) {
		t = clampd(f / e, 0, 1);
	} else if (e < 1e-9) {
		s = clampd(-c / aa, 0, 1);
	} else {
		double k = u.dot(v), d = aa * e - k * k;
		s = d > 1e-6 * aa * e ? clampd((k * f - c * e) / d, 0, 1) : .5;
		t = (k * s + f) / e;
		if (t < 0) {
			t = 0;
			s = clampd(-c / aa, 0, 1);
		} else if (t > 1) {
			t = 1;
			s = clampd((k - c) / aa, 0, 1);
		}
	}
}

static inline double box_d(const V &o, const V &h, const V &x) {
	V q = (x - o).abs() - h;
	if (q.x <= 0 && q.y <= 0 && q.z <= 0) return std::max(q.x, std::max(q.y, q.z));
	double a = std::max(q.x, 0.0), b = std::max(q.y, 0.0), c = std::max(q.z, 0.0);
	return std::sqrt(a * a + b * b + c * c);
}

static V box_n(const V &o, const V &h, const V &x) {
	V p = x - o, q = p.abs() - h;
	double sx = p.x < 0 ? -1 : 1, sy = p.y < 0 ? -1 : 1, sz = p.z < 0 ? -1 : 1;
	if (std::max(q.x, std::max(q.y, q.z)) > 1e-6) return V(std::max(q.x, 0.0) * sx, std::max(q.y, 0.0) * sy, std::max(q.z, 0.0) * sz).norm();
	if (q.x > q.y && q.x > q.z) return V(sx, 0, 0);
	if (q.y > q.z) return V(0, sy, 0);
	return V(0, 0, sz);
}

static double seg_box(const V &o, const V &h, const V &a, const V &b) {
	double l = 0, r = 1;
	V u = b - a;
	for (int i = 0; i < 10; i++) {
		double m = l + (r - l) * .382, n = l + (r - l) * .618;
		if (box_d(o, h, a + u * m) < box_d(o, h, a + u * n)) r = n;
		else l = m;
	}
	return (l + r) * .5;
}

// ------------------------------------------------------------------ the solver

struct Solver {
	std::vector<Body> bodies;
	std::vector<int> order, act;
	std::vector<Joint> joints;
	std::vector<int> jorder, jl;
	std::vector<Rope> ropes;
	std::vector<Gear> gears;
	std::vector<Root> roots;
	std::vector<Pit> pits;
	// the valley: heights on a grid of triangles. Empty where the ground is flat
	std::vector<float> hh;
	int hN = 0;
	double hS = 2, hR = 0, hF = 0;
	std::vector<Pair> pairs;
	std::vector<Contact> ct;
	std::vector<Hit> hits;
	std::vector<int> broke;
	std::unordered_set<int64_t> ignore, soft, seen;
	std::unordered_map<int64_t, double> hot;
	double time = 0, hand = 450;
	bool watch = false, stir = true, norec = false, no_rest = false;
	int islands = 0;
	Arg callable = nullptr;
	Arg out = nullptr;
	int64_t out_n = 0;

	static int64_t key(int64_t a, int64_t b) { return a < b ? a * 1048576 + b : b * 1048576 + a; }

	// ---------------------------------------------------------- rest

	void wake(int i) {
		Body &b = bodies[i];
		if (!b.asleep) return;
		int isl = b.isl;
		std::vector<int> up;
		for (int k : order) {
			Body &o = bodies[k];
			if (o.asleep && o.isl == isl) {
				o.asleep = false;
				o.im = o.rim;
				o.ii = o.rii;
				o.still = 0;
				o.slow = 0;
				o.ap = o.p;
				o.aq = o.q;
				o.pp = o.p;
				o.pq = o.q;
				up.push_back(k);
			}
		}
		stir = true;
		for (int k : up) wake_on(k);
	}

	// wakes what lies against i or hangs from it
	void wake_on(int i) {
		for (int k : order) {
			Body &o = bodies[k];
			if (o.asleep && std::find(o.sup.begin(), o.sup.end(), i) != o.sup.end()) wake(k);
		}
	}

	void rouse(int i) {
		if (i == 0) return; // the ground
		if (bodies[i].asleep) wake(i);
		bodies[i].still = 0;
		wake_on(i);
	}

	std::vector<int> up_;
	int find(int i) {
		while (up_[i] != i) {
			up_[i] = up_[up_[i]];
			i = up_[i];
		}
		return i;
	}

	// what has not moved for a while goes to sleep, but only together with everything it hangs from or lies against
	void settle(double dt) {
		if (no_rest) return;
		up_.resize(bodies.size());
		std::vector<char> busy(bodies.size(), 0);
		bool any = false;
		for (int i : order) {
			Body &b = bodies[i];
			up_[i] = i;
			if (!b.dyn()) continue;
			if ((b.p - b.ap).len2() > .012 * .012 || std::fabs(b.q.dot(b.aq)) < .99985) {
				b.ap = b.p;
				b.aq = b.q;
				b.still = 0;
			} else {
				b.still += dt;
				if (b.still > .25) {
					b.v *= .9;
					b.w *= .9;
				}
			}
			// small things that only tremble in a heap, or in a wreck, come to rest too
			b.slow = b.m < 30 && b.v.len2() < .16 && b.w.len2() < 4 ? b.slow + 1 : b.v.len2() < .02 && b.w.len2() < .1 ? b.slow + 1 : 0;
			if (b.slow > 150 && !(b.flags & PART)) b.still = std::max(b.still, .7);
			if ((b.flags & (HELD | FLY)) || b.drive) busy[i] = 1;
			any = any || b.still > .6;
		}
		if (!any) return;
		auto join = [&](int a, int b) {
			if (bodies[a].dyn() && bodies[b].dyn()) up_[find(a)] = find(b);
		};
		auto moving = [&](int i) { return bodies[i].root >= 0; };
		for (int k : jorder) {
			Joint &j = joints[k];
			if (j.dead) continue;
			join(j.a, j.b);
			if (moving(j.a)) busy[j.b] = 1;
			if (moving(j.b)) busy[j.a] = 1;
		}
		for (Rope &r : ropes) {
			if (r.dead || r.open) continue;
			bool wild = r.soft > 0;
			for (int b : r.b) wild = wild || moving(b);
			for (size_t i = 0; i < r.b.size(); i++) {
				if (wild) busy[r.b[i]] = 1;
				for (size_t k = i + 1; k < r.b.size(); k++) join(r.b[i], r.b[k]);
			}
		}
		for (Gear &g : gears) join(g.a, g.b);
		for (Pair &p : pairs) {
			if (!p.touch) continue;
			join(p.a, p.b);
			for (int s = 0; s < 2; s++) {
				Body &x = bodies[s ? p.a : p.b];
				if (x.root >= 0 && (roots[x.root].runs || x.speed > .5f)) busy[s ? p.b : p.a] = 1;
			}
		}
		std::vector<char> bad(bodies.size(), 0);
		for (int i : order)
			if (bodies[i].dyn() && (busy[i] || bodies[i].still < .6)) bad[find(i)] = 1;
		std::vector<int> num(bodies.size(), 0);
		bool some = false;
		for (int i : order) {
			Body &b = bodies[i];
			if (!b.dyn()) continue;
			int r = find(i);
			if (bad[r]) continue;
			if (!num[r]) num[r] = ++islands;
			b.isl = num[r];
			b.slept = true;
			some = true;
		}
		if (!some) return;
		for (int i : order) {
			Body &b = bodies[i];
			if (!b.slept) continue;
			b.slept = false;
			b.asleep = true;
			b.moved = true; // tell the script once more
			b.im = 0;
			b.ii = V();
			b.v = V();
			b.w = V();
			b.sup.clear();
		}
		auto lean = [&](int a, int b) {
			if (bodies[a].asleep) bodies[a].sup.push_back(b);
			if (bodies[b].asleep) bodies[b].sup.push_back(a);
		};
		for (Pair &p : pairs)
			if (p.touch) lean(p.a, p.b);
		for (int k : jorder)
			if (!joints[k].dead) lean(joints[k].a, joints[k].b);
		for (Rope &r : ropes)
			if (!r.dead && !r.open)
				for (size_t i = 0; i < r.b.size(); i++)
					for (size_t k = i + 1; k < r.b.size(); k++)
						if (r.b[i] != r.b[k]) lean(r.b[i], r.b[k]);
		stir = true;
	}

	// ---------------------------------------------------------- pushes

	V vel_at(const Body &b, const V &r) const {
		if (b.root >= 0) return V(roots[b.root].v.x, 0, roots[b.root].v.z);
		return b.v + b.w.cross(r);
	}

	double ang_w(const Body &b, const V &n) const {
		if (b.im == 0 || b.root >= 0) return 0;
		V l = b.q.inv() * n;
		return (l * l).dot(b.ii);
	}

	double w_at(const Body &b, const V &r, const V &n, bool rooted = true) const {
		if (b.im != 0 && b.root < 0) {
			V l = b.q.inv() * r.cross(n);
			return b.im * n.len2() + (l * l).dot(b.ii);
		}
		if (b.root >= 0 && rooted) return roots[b.root].im * (n.x * n.x + n.z * n.z + .4 * n.y * n.y);
		return 0;
	}

	void turn(Body &b, const V &t) {
		if (b.im == 0 || b.root >= 0) return;
		nudge(b.q, (b.q * ((b.q.inv() * t) * b.ii)) * .5);
	}

	void record(Body &b, const V &r, const V &f) {
		int i = (int)clampd(std::floor((r.dot(b.bu) / b.bl + .5) * BINS), 0, BINS - 1);
		b.bf[i] += f;
		b.rec = true;
	}

	void push(Body &b, const V &r, const V &f, bool rooted = true) {
		if (b.bend && !norec) record(b, r, f);
		if (b.im != 0 && b.root < 0) {
			b.p += f * b.im;
			nudge(b.q, (b.q * ((b.q.inv() * r.cross(f)) * b.ii)) * .5);
		} else if (b.root >= 0 && rooted) {
			Root &o = roots[b.root];
			V g = V(f.x, 0, f.z) * o.im;
			o.p += g;
			for (int k : o.parts)
				if (bodies[k].root >= 0) bodies[k].p += g;
		}
	}

	void vpush(Body &b, const V &r, const V &f) {
		if (b.root >= 0) {
			roots[b.root].v += V(f.x, 0, f.z) * roots[b.root].im;
			return;
		}
		if (b.im == 0) return;
		b.v += f * b.im;
		b.w += b.q * ((b.q.inv() * r.cross(f)) * b.ii);
	}

	double pin(Body &a, const V &ra, Body &b, const V &rb, double h, double comp = 0, bool rooted = true) {
		V x = b.p + rb - a.p - ra;
		double d = x.len();
		if (d < 1e-9) return 0;
		V n = x / d;
		double w = w_at(a, ra, n, rooted) + w_at(b, rb, n) + comp / (h * h);
		if (w == 0) return 0;
		double k = d / w;
		push(a, ra, n * k, rooted);
		push(b, rb, n * -k);
		return k / (h * h);
	}

	double align(Body &a, Body &b, const V &x, double h, double comp = 0, Joint *j = nullptr) {
		double l = x.len();
		if (l < 1e-9) return 0;
		V n = x / l;
		double w = ang_w(a, n) + ang_w(b, n) + comp / (h * h);
		if (w == 0) return 0;
		double k = l / w;
		if (j) {
			if (a.bend) {
				a.bc[(int)clampd(std::floor((j->la[a.bx] / a.bl + .5) * BINS), 0, BINS - 1)] += n * k;
				a.rec = true;
			}
			if (b.bend) {
				b.bc[(int)clampd(std::floor((j->lb[b.bx] / b.bl + .5) * BINS), 0, BINS - 1)] -= n * k;
				b.rec = true;
			}
		}
		turn(a, n * k);
		turn(b, n * -k);
		return k / (h * h);
	}

	// ---------------------------------------------------------- joints, gears, ropes

	void solve_joint(int jk, double h) {
		Joint &j = joints[jk];
		Body &a = bodies[j.a], &b = bodies[j.b];
		if (j.kind == STAB) {
			j.s = std::min(j.depth, j.s + j.rate * h);
			pin(a, a.q * (j.la - j.dir * j.s), b, b.q * j.lb, h);
			return;
		}
		// a limp limb follows the body it hangs from, it does not drag that body around
		bool rooted = !(j.kind == BALL && (b.flags & PART) && b.root < 0 && a.root >= 0);
		double f = pin(a, a.q * j.la, b, b.q * j.lb, h, j.give, rooted), m = 0;
		if (j.kind == HINGE) {
			m = align(a, b, (a.q * j.aa).cross(b.q * j.ab), h, 0, &j);
		} else {
			Q d = b.q * (a.q * j.rel).inv();
			double s = d.w < 0 ? -2 : 2;
			V e(d.x, d.y, d.z);
			if (j.kind == NAIL) {
				V x = e * s;
				if (j.yield.x > 0) {
					V l = b.q.inv() * x;
					double over = 0, k = 1 + j.hard * std::min(j.worn, 1.0);
					for (int i = 0; i < 3; i++) {
						V u = b.q * V(i == 0, i == 1, i == 2);
						double t = l[i] / (j.yield[i] * k * (j.bend + (ang_w(a, u) + ang_w(b, u)) * h * h));
						over += t * t;
					}
					if (over > 1) { // what is too much stays in it
						double keep = 1 / std::sqrt(over);
						V p = l * (1 - keep);
						double t = p.len();
						V n = p * (std::sin(t * .5) / std::max(t, 1e-12));
						j.rel = j.rel * Q(n.x, n.y, n.z, std::cos(t * .5));
						j.rel.norm();
						j.worn += t;
						j.flowed = true;
						x = x * keep;
					}
				}
				m = align(a, b, x, h, j.bend, &j);
			} else {
				double l = e.len() * 2;
				if (l > j.lim) align(a, b, e * (s * (l - j.lim) / l), h);
				if (j.bend > 0) { // sinews and flesh slow it down
					Q u = b.q * b.pq.inv(), v = a.root >= 0 ? Q() : a.q * a.pq.inv();
					double su = u.w < 0 ? -2 : 2, sv = v.w < 0 ? -2 : 2;
					align(a, b, (V(u.x, u.y, u.z) * su - V(v.x, v.y, v.z) * sv) * std::min(1.0, j.bend * h), h);
				}
			}
		}
		if (j.fmax > 0) {
			double k = std::min(1.0, h * 40);
			j.f += (f - j.f) * k;
			j.mo += (m - j.mo) * k;
			j.load = std::max(j.f / j.fmax, j.mo / j.mmax);
			j.age += h;
			if (j.age > .12) {
				j.peak = std::max(j.peak, j.load);
				if (j.load > 1) {
					j.dead = true;
					broke.push_back(jk);
				}
			}
		}
	}

	double theta(Body &g) {
		if (g.par < 0) return 0;
		Q d = g.rel0i * (bodies[g.par].q.inv() * g.q);
		double a = 2 * std::atan2(d.z, d.w);
		a += std::round((g.th - a) / TAU) * TAU;
		g.th = a;
		return a;
	}

	void spin(Body &g, double k) { turn(g, (g.q * V(0, 0, 1)) * k); }

	void ratchet(Body &g) {
		double t = theta(g);
		if (t > g.top) {
			if (g.drive > 0) g.top = t;
		} else if (t < g.top && g.ii.z > 0) {
			spin(g, (g.top - t) / g.ii.z);
		}
	}

	std::vector<V> arm, at, grad;
	void solve_rope(Rope &r, double h) {
		int n = (int)r.b.size();
		arm.assign(n, V());
		at.assign(n, V());
		grad.assign(n, V());
		for (int i = 0; i < n; i++) {
			Body &b = bodies[r.b[i]];
			if (!r.drums[i]) arm[i] = b.q * r.l[i];
			at[i] = b.p + arm[i];
		}
		double total = 0;
		for (int i = 0; i + 1 < n; i++) {
			V x = at[i + 1] - at[i];
			double d = std::max(x.len(), 1e-6);
			total += d;
			x = x / d;
			grad[i] -= x;
			grad[i + 1] += x;
		}
		r.now = total;
		double c = total - r.length;
		double w = (r.k > 0 ? 1 / r.k : r.soft > 0 ? 2.5e-4 : r.give) / (h * h);
		for (int i = 0; i < n; i++)
			if (r.drums[i]) {
				c += r.drums[i] * DRUM * theta(bodies[r.b[i]]);
				w += DRUM * DRUM * bodies[r.b[i]].ii.z;
			}
		if (r.soft > 0) {
			r.soft -= h;
			if (r.soft <= 0 && c > 0) {
				r.length += c;
				c = 0;
			}
		}
		double f = 0;
		if (r.k > 0 || c > 0) {
			for (int i = 0; i < n; i++) w += w_at(bodies[r.b[i]], arm[i], grad[i]);
			if (w > 0) {
				double k = c / w;
				f = k / (h * h);
				for (int i = 0; i < n; i++) {
					push(bodies[r.b[i]], arm[i], grad[i] * -k);
					if (r.drums[i]) spin(bodies[r.b[i]], -r.drums[i] * DRUM * k);
				}
			}
		}
		r.f += (std::fabs(f) - r.f) * std::min(1.0, h * 40);
		r.age += h;
		if (r.age > .12) {
			r.load = r.f / r.most;
			r.peak = std::max(r.peak, r.load);
			if (r.load > 1 && r.soft <= 0) r.dead = true;
		}
	}

	// ---------------------------------------------------------- contacts

	// the spot on the flat of a wheel (middle c, axle a, radius r) that is closest to x
	static V on_disc(const V &c, const V &a, double r, const V &x) {
		V d = x - c;
		d -= a * d.dot(a);
		double l = d.len();
		return l > r ? c + d * (r / l) : c + d;
	}

	// the spot on a wheel that comes closest to a box, seen from the body x that has the box
	static V wheel_box(const Body &w, const Body &x, const V &o, const V &h) {
		V c = x.to_l(w.p), a = x.q.inv() * (w.q * V(0, 0, 1)), p = c;
		double r = w.disc - w.cr[0];
		for (int i = 0; i < 6; i++) {
			if (box_d(o, h, p) <= 0) break;
			V d = p - o;
			p = on_disc(c, a, r, o + V(clampd(d.x, -h.x, h.x), clampd(d.y, -h.y, h.y), clampd(d.z, -h.z, h.z)));
		}
		return p;
	}

	// the two spots where a and b come closest, when at least one of them is a wheel
	static void wheel_near(const Body &a, size_t i, const Body &b, size_t k, V &p, V &q) {
		auto near = [](const Body &x, size_t n, const V &y) {
			if (x.wheel()) return on_disc(x.p, x.q * V(0, 0, 1), x.disc - x.cr[0], y);
			V u = x.to_w(x.ca[n]), v = x.to_w(x.cb[n]) - u;
			double l = v.len2();
			return l < 1e-9 ? u : u + v * clampd((y - u).dot(v) / l, 0, 1);
		};
		q = b.p;
		for (int n = 0; n < 6; n++) {
			p = near(a, i, q);
			q = near(b, k, p);
		}
	}

	// where a wheel or gear touches a slope: not straight below the axle, but where the slope comes closest
	V rim(const Body &b) const {
		V n, a = b.q * V(0, 0, 1);
		hill(b.p.x, b.p.z, &n);
		return (a * a.dot(n) - n).norm() * b.disc;
	}

	double hill(double x, double z, V *n = nullptr) const {
		if (x * x + z * z < hF * hF) {
			if (n) *n = V(0, 1, 0);
			return 0;
		}
		double u = (x + hR) / hS, v = (z + hR) / hS;
		int i = (int)clampd(std::floor(u), 0, hN - 1), j = (int)clampd(std::floor(v), 0, hN - 1), M = hN + 1;
		double f = clampd(u - i, 0, 1), g = clampd(v - j, 0, 1);
		double a = hh[j * M + i], b = hh[(j + 1) * M + i], c = hh[(j + 1) * M + i + 1], d = hh[j * M + i + 1];
		bool lo = f + g <= 1;
		if (n) *n = V(-(lo ? d - a : c - b) / hS, 1, -(lo ? b - a : c - d) / hS).norm();
		return lo ? a + f * (d - a) + g * (b - a) : c + (1 - f) * (b - c) + (1 - g) * (d - c);
	}

	void on_hill(int i, const V &r, double rad, double h, double mu) {
		V x = bodies[i].p + r, n;
		double up = x.y - hill(x.x, x.z, &n);
		if (up > rad * 2) return;
		double pen = rad - up * n.y;
		if (pen > 0) ground_touch(i, r, rad, n, pen, h, mu);
	}

	const Pit *pit_at(double x, double z, double m = 0) const {
		for (const Pit &p : pits)
			if (x > p.x0 - m && x < p.x1 + m && z > p.z0 - m && z < p.z1 + m) return &p;
		return nullptr;
	}

	void touch(int ia, const V &ra, int ib, const V &rb, const V &n, double pen, double h, double mu) {
		// something that sleeps wakes when it is hit hard enough to really move it
		for (int s = 0; s < 2; s++) {
			Body &x = bodies[s ? ib : ia], &y = bodies[s ? ia : ib];
			if (!x.asleep) continue;
			bool go = false;
			if (y.root >= 0) {
				go = roots[y.root].runs || y.speed > .5f;
			} else if (y.im != 0) {
				double rel = std::fabs(vel_at(y, s ? ra : rb).dot(n)), my = 1 / std::max(1e-9, w_at(y, s ? ra : rb, n));
				go = rel * my / (my + 1 / std::max(1e-9, x.rim)) > .12;
			}
			if (go) wake(s ? ib : ia);
		}
		Body &a = bodies[ia], &b = bodies[ib];
		double vn = (vel_at(b, rb) - vel_at(a, ra)).dot(n);
		double w = w_at(a, ra, n) + w_at(b, rb, n);
		if (w == 0) return;
		double k = std::min(pen, .02) / w;
		if (b.root >= 0) {
			k = std::min(k, 1.5e4 * h * h);
			norec = true;
		}
		if (a.im != 0 || a.root >= 0 || a.bend) push(a, ra, n * -k);
		push(b, rb, n * k);
		norec = false;
		ct.push_back({ ia, ib, ra, rb, n, k, vn, mu });
	}

	void ground_touch(int i, const V &r, double rad, const V &n, double pen, double h, double mu) {
		touch(0, bodies[i].p + r - n * rad, i, r - n * rad, n, pen, h, mu);
	}

	void on_ground(int i, const V &r, double rad, double h, double mu) {
		Body &b = bodies[i];
		V x = b.p + r;
		if (!pits.empty()) {
			bool door = b.flags & DOOR;
			if (door && (x.y < -.25 || pit_at(x.x, x.z, .7))) return;
			const Pit *p = pit_at(x.x, x.z);
			if (p) {
				if (rad - x.y - p->d > 0) ground_touch(i, r, rad, V(0, 1, 0), rad - x.y - p->d, h, mu);
				if (x.y < -.1 && !door) {
					if (rad - (x.x - p->x0) > 0) ground_touch(i, r, rad, V(1, 0, 0), rad - (x.x - p->x0), h, mu);
					if (rad - (p->x1 - x.x) > 0) ground_touch(i, r, rad, V(-1, 0, 0), rad - (p->x1 - x.x), h, mu);
					if (rad - (x.z - p->z0) > 0) ground_touch(i, r, rad, V(0, 0, 1), rad - (x.z - p->z0), h, mu);
					if (rad - (p->z1 - x.z) > 0) ground_touch(i, r, rad, V(0, 0, -1), rad - (p->z1 - x.z), h, mu);
				}
				return;
			}
			if (x.y < rad) {
				const Pit *q = pit_at(x.x, x.z, .7);
				if (q) {
					V o(clampd(x.x, q->x0, q->x1) - x.x, 0, clampd(x.z, q->z0, q->z1) - x.z);
					double d = o.len();
					if (rad - x.y > d + .12) {
						if (!door && d > 1e-4) ground_touch(i, r, rad, o / d, d + rad, h, mu);
						return;
					}
				}
			}
		}
		if (rad - x.y > 0) ground_touch(i, r, rad, V(0, 1, 0), rad - x.y, h, mu);
	}

	void note(Pair &pr, const V &ra, const V &rb, const V &n) {
		if (!watch || pr.hot > time) return;
		Body &a = bodies[pr.a], &b = bodies[pr.b];
		if (((a.flags & PART) && !(a.flags & LOOSE)) || ((b.flags & PART) && !(b.flags & LOOSE))) return;
		V va = a.flags & HELD ? V() : vel_at(a, ra), vb = b.flags & HELD ? V() : vel_at(b, rb);
		double s = (va - vb).dot(n);
		if (s < 3) return;
		double w = w_at(a, ra, n) + w_at(b, rb, n);
		if (w == 0) return;
		double e = .5 * s * s / w;
		if (e < 18 || hits.size() > 300) return;
		pr.hot = time + .12;
		hot[pr.key] = pr.hot;
		hits.push_back({ pr.a, pr.b, a.p + ra, n, a.v, b.v, s, e });
	}

	// asks the game what a blow does to a body. Only when it could matter: asking is slow
	bool meet(size_t pk, const V &pt, const V &ra, const V &rb, const V &n) {
		{
			Pair &pr = pairs[pk];
			Body &a = bodies[pr.a], &b = bodies[pr.b];
			if ((b.flags & PART) && callable && (a.im != 0 || b.root < 0) && !(b.flags & LOOSE) && (a.flags & NAMED) && !(a.flags & HELD) && b.cool <= time && !((b.flags & MINE) && (a.free_t > time || a.thrown > time || (a.flags & FLY)))) {
				double s = (vel_at(a, ra) - vel_at(b, rb)).dot(n);
				if (s > 1.8 && s > pr.asked * 1.25) {
					double w = w_at(a, ra, n), m = w > 0 ? 1 / w : 450;
					bool shield = b.root >= 0 && roots[b.root].shield && a.v.len2() > 6.2;
					bool trips = (b.flags & LEG) && b.root >= 0 && roots[b.root].v.len2() > 5.2;
					if (shield || trips || (a.flags & FLY) || .5 * m * s * s >= (a.thrown > time ? std::min(25.0, b.emin) : b.emin)) {
						pr.asked = s;
						if (ask(pr.a, pr.b, pt, n, s)) {
							pairs[pk].off = true;
							return true;
						}
					}
				}
			}
		}
		note(pairs[pk], ra, rb, n);
		return false;
	}

	bool ask(int a, int b, const V &pt, const V &n, double s) {
		{
			Arr o(out);
			Writer w(o.d, out_n);
			tell(w);
		}
		alignas(8) char v[5][24], r[24];
		int64_t ia = a, ib = b;
		F3 fp = { (float)pt.x, (float)pt.y, (float)pt.z }, fn = { (float)n.x, (float)n.y, (float)n.z };
		from_type[GDEXTENSION_VARIANT_TYPE_INT](v[0], &ia);
		from_type[GDEXTENSION_VARIANT_TYPE_INT](v[1], &ib);
		from_type[GDEXTENSION_VARIANT_TYPE_VECTOR3](v[2], &fp);
		from_type[GDEXTENSION_VARIANT_TYPE_VECTOR3](v[3], &fn);
		from_type[GDEXTENSION_VARIANT_TYPE_FLOAT](v[4], &s);
		const GDExtensionConstVariantPtr args[5] = { v[0], v[1], v[2], v[3], v[4] };
		GDExtensionCallError err = {};
		variant_nil(r);
		alignas(8) char res[24];
		variant_call((GDExtensionVariantPtr)callable, &n_call, args, 5, res, &err);
		bool yes = false;
		if (err.error == GDEXTENSION_CALL_OK) {
			yes = variant_bool(res);
			variant_destroy(res);
		}
		variant_destroy(r);
		return yes;
	}

	void box_hit(size_t pk, double f, const V &pt, const V &n, double pen, double h) {
		int a = pairs[pk].a, b = pairs[pk].b;
		pairs[pk].touch = true;
		V m = n * f;
		if (meet(pk, pt, pt - bodies[a].p, pt - bodies[b].p, m)) return;
		touch(a, pt - bodies[a].p, b, pt - bodies[b].p, m, pen, h, .6);
	}

	void corner(size_t pk, int x, const V &o, const V &hh, const V &c, double d, double r, double f, double h) {
		V n = box_n(o, hh, c);
		box_hit(pk, f, bodies[x].to_w(c - n * d), bodies[x].q * n, r - d, h);
	}

	void box_pair(size_t pk, double h) {
		for (int side = 0; side < 2; side++) {
			int ix = side == 0 ? pairs[pk].a : pairs[pk].b, iy = side == 0 ? pairs[pk].b : pairs[pk].a;
			// asking the game can change everything: always look the bodies up again
			if (bodies[ix].bo.empty()) continue;
			double f = side == 0 ? 1 : -1;
			for (size_t i = 0; i < bodies[iy].ca.size(); i++) {
				V l0 = bodies[ix].to_l(bodies[iy].to_w(bodies[iy].ca[i])), l1 = bodies[ix].to_l(bodies[iy].to_w(bodies[iy].cb[i]));
				double r = bodies[iy].cr[i];
				V mid = (l0 + l1) * .5;
				bool wheel = bodies[iy].wheel();
				double hl = wheel ? bodies[iy].disc : (l0 - l1).len() * .5 + r;
				for (size_t k = 0; k < bodies[ix].bo.size(); k++) {
					V o = bodies[ix].bo[k], hh = bodies[ix].bh[k];
					V e = (mid - o).abs() - hh;
					if (e.x > hl || e.y > hl || e.z > hl) continue;
					V c = wheel ? wheel_box(bodies[iy], bodies[ix], o, hh) : l0 + (l1 - l0) * seg_box(o, hh, l0, l1);
					double d = box_d(o, hh, c);
					if (d >= r) continue;
					corner(pk, ix, o, hh, c, d, r, f, h);
					if ((l1 - l0).len2() > 0)
						for (int q = 0; q < 2; q++) {
							V c2 = q ? l1 : l0;
							double d2 = box_d(o, hh, c2);
							if (d2 < r && !pairs[pk].off) corner(pk, ix, o, hh, c2, d2, r, f, h);
						}
					if (pairs[pk].off) return;
				}
			}
			if (!bodies[iy].bo.empty()) {
				double reach = bodies[ix].br;
				for (size_t i = 0; i < bodies[iy].pts.size(); i++) {
					V l = bodies[ix].to_l(bodies[iy].to_w(bodies[iy].pts[i]));
					if (l.len2() > reach * reach) continue;
					for (size_t k = 0; k < bodies[ix].bo.size(); k++) {
						double d = box_d(bodies[ix].bo[k], bodies[ix].bh[k], l);
						if (d < 0) {
							box_hit(pk, f, bodies[ix].to_w(l), bodies[ix].q * box_n(bodies[ix].bo[k], bodies[ix].bh[k], l), -d, h);
							if (pairs[pk].off) return;
						}
					}
				}
			}
		}
	}

	void contacts(double h) {
		ct.clear();
		for (size_t n = 0; n < act.size(); n++) {
			int i = act[n];
			Body &b = bodies[i];
			if (!b.dyn()) continue;
			if (hN && std::sqrt(b.p.x * b.p.x + b.p.z * b.p.z) > hF - b.br) {
				if (b.p.y - b.br * 2.2 - .05 > hill(b.p.x, b.p.z)) continue;
				if (b.disc > 0) {
					on_hill(i, rim(b), 0, h, .9);
					continue;
				}
				for (const V &c : b.pts) on_hill(i, b.q * c, 0, h, .7);
				for (size_t k = 0; k < b.ca.size(); k++) {
					on_hill(i, b.q * b.ca[k], b.cr[k], h, .7);
					if ((b.ca[k] - b.cb[k]).len2() > 0) on_hill(i, b.q * b.cb[k], b.cr[k], h, .7);
				}
				continue;
			}
			if (b.p.y - b.br > .02) continue;
			if (b.disc > 0) {
				V a = b.q * V(0, 0, 1);
				on_ground(i, V(a.y * a.x, a.y * a.y - 1, a.y * a.z).norm() * b.disc, 0, h, .9);
				continue;
			}
			for (const V &c : b.pts) {
				V r = b.q * c;
				if (b.p.y + r.y < 0) on_ground(i, r, 0, h, .7);
			}
			for (size_t k = 0; k < b.ca.size(); k++) {
				V r = b.q * b.ca[k];
				if (b.p.y + r.y < b.cr[k]) on_ground(i, r, b.cr[k], h, .7);
				if ((b.ca[k] - b.cb[k]).len2() > 0) {
					r = b.q * b.cb[k];
					if (b.p.y + r.y < b.cr[k]) on_ground(i, r, b.cr[k], h, .7);
				}
			}
		}
		for (size_t pk = 0; pk < pairs.size(); pk++) {
			if (pairs[pk].off) continue;
			int ia = pairs[pk].a, ib = pairs[pk].b;
			if (!bodies[ia].on || !bodies[ib].on) continue;
			{
				Body &a = bodies[ia], &b = bodies[ib];
				double m = a.br + b.br;
				if ((a.p - b.p).len2() > m * m) continue;
				if (!a.bo.empty() || !b.bo.empty()) {
					box_pair(pk, h);
					continue;
				}
			}
			for (size_t i = 0; i < bodies[ia].ca.size() && !pairs[pk].off; i++) {
				V a0 = bodies[ia].to_w(bodies[ia].ca[i]), a1 = bodies[ia].to_w(bodies[ia].cb[i]);
				double ra = bodies[ia].cr[i];
				for (size_t k = 0; k < bodies[ib].ca.size(); k++) {
					Body &b = bodies[ib];
					V b0 = b.to_w(b.ca[k]), b1 = b.to_w(b.cb[k]);
					double s, t, rb = b.cr[k];
					seg_seg(a0, a1, b0, b1, s, t);
					V sp = a0 + (a1 - a0) * s, sq = b0 + (b1 - b0) * t;
					if (b.wheel() || bodies[ia].wheel()) wheel_near(bodies[ia], i, b, k, sp, sq);
					V x = sq - sp;
					double d2 = x.len2();
					if (d2 >= (ra + rb) * (ra + rb)) continue;
					double d = std::sqrt(d2), pen = ra + rb - d;
					V n = d > 1e-6 ? x / d : V(0, 1, 0);
					V pt = sp + n * ra, pb = sq - n * rb;
					pairs[pk].touch = true;
					if (meet(pk, pt, pt - bodies[ia].p, pb - bodies[ib].p, n)) break;
					touch(ia, pt - bodies[ia].p, ib, pb - bodies[ib].p, n, pen, h, .5);
				}
			}
		}
	}

	double depth_of(const Body &a, const Body &b) const {
		double m = -9;
		for (int side = 0; side < 2; side++) {
			const Body &x = side == 0 ? a : b, &y = side == 0 ? b : a;
			for (size_t k = 0; k < x.bo.size(); k++) {
				for (size_t i = 0; i < y.ca.size(); i++) {
					V l0 = x.to_l(y.to_w(y.ca[i])), l1 = x.to_l(y.to_w(y.cb[i]));
					m = std::max(m, y.cr[i] - box_d(x.bo[k], x.bh[k], y.wheel() ? wheel_box(y, x, x.bo[k], x.bh[k]) : l0 + (l1 - l0) * seg_box(x.bo[k], x.bh[k], l0, l1)));
				}
				for (const V &c : y.pts) m = std::max(m, -box_d(x.bo[k], x.bh[k], x.to_l(y.to_w(c))));
			}
		}
		if (a.bo.empty() && b.bo.empty())
			for (size_t i = 0; i < a.ca.size(); i++)
				for (size_t k = 0; k < b.ca.size(); k++) {
					V a0 = a.to_w(a.ca[i]), a1 = a.to_w(a.cb[i]), b0 = b.to_w(b.ca[k]), b1 = b.to_w(b.cb[k]);
					double s, t;
					seg_seg(a0, a1, b0, b1, s, t);
					V sp = a0 + (a1 - a0) * s, sq = b0 + (b1 - b0) * t;
					if (a.wheel() || b.wheel()) wheel_near(a, i, b, k, sp, sq);
					m = std::max(m, a.cr[i] + b.cr[k] - (sp - sq).len());
				}
		return m;
	}

	// who stands on a beam walks on it and on every beam as high as that: they do not push his legs away
	static bool under(const Root &r, const Body &b) {
		if (!r.aloft || (b.flags & PART) || b.disc > 0 || !b.bo.empty() || b.ca.empty()) return false;
		V p = b.p + b.q * b.ca[0], d = b.p + b.q * b.cb[0] - p;
		double l = d.len2(), t = l > 0 ? ((r.p.x - p.x) * d.x + (r.p.z - p.z) * d.z) / std::max(1e-9, d.x * d.x + d.z * d.z) : 0;
		return p.y + d.y * std::min(1.0, std::max(0.0, t)) + b.cr[0] < r.p.y + .12;
	}

	bool skip(const Body &a, const Body &b) {
		int fa = a.flags, fb = b.flags;
		if ((fa | fb) & STUCK) return true;
		bool pa = fa & PART, pb = fb & PART, la = fa & LOOSE, lb = fb & LOOSE;
		if (pa && pb && (la == lb || (a.who == b.who && a.thrown <= time && b.thrown <= time))) return true;
		if (((fa & HELD) && pb) || ((fb & HELD) && pa)) return true;
		if ((a.free_t > time && pb && !lb && (fb & MINE)) || (b.free_t > time && pa && !la && (fa & MINE))) {
			soft.insert(key(a.id, b.id));
			return true;
		}
		if ((fa | fb) & GHOST) {
			if (((fa & GHOST) && (fb & GHOST)) || (a.grp >= 0 && a.grp == b.grp)) return true;
			const Body &g = fa & GHOST ? a : b;
			if (g.ca.empty() && g.bo.empty()) return true;
		}
		if (((fa & DOOR) && b.rim == 0 && b.root < 0) || ((fb & DOOR) && a.rim == 0 && a.root < 0)) return true;
		if (pa && !la && a.root >= 0 && (fa & LEG) && ((fb & WALK) || under(roots[a.root], b))) return true;
		if (pb && !lb && b.root >= 0 && (fb & LEG) && ((fa & WALK) || under(roots[b.root], a))) return true;
		return false;
	}

	std::vector<int> near_;
	void broad(double dt) {
		pairs.clear();
		std::vector<int> &l = near_;
		l.clear();
		auto lively = [&](const Body &b) { return b.dyn() || (b.root >= 0 && (roots[b.root].runs || b.speed > .5f)); };
		for (int i : order)
			if (bodies[i].im != 0 || bodies[i].root >= 0) l.push_back(i);
		size_t movers = l.size();
		for (int i : order)
			if (bodies[i].im == 0 && bodies[i].root < 0) l.push_back(i);
		for (size_t i = 0; i < movers; i++) {
			Body &a = bodies[l[i]];
			double reach = a.br + .15 + a.v.len() * dt * 1.5;
			bool live = lively(a);
			for (size_t j = i + 1; j < l.size(); j++) {
				Body &b = bodies[l[j]];
				double m = reach + b.br + (b.im != 0 ? b.v.len() * dt * 1.5 : 0);
				if ((a.p - b.p).len2() >= m * m) continue;
				if (b.asleep && !live) continue; // somebody stands quietly beside a heap
				if (skip(a, b)) continue;
				int64_t k = key(a.id, b.id);
				if (ignore.count(k)) continue;
				if ((a.flags | b.flags) & HELD) {
					soft.insert(k);
					continue;
				}
				bool part = (a.flags | b.flags) & PART;
				if (soft.count(k)) {
					if (depth_of(a, b) > (part ? 0 : .06)) continue;
					soft.erase(k);
				}
				if (((a.flags | b.flags) & GHOST) && !part && !seen.count(k)) {
					seen.insert(k);
					if (depth_of(a, b) > -.03) {
						soft.insert(k);
						continue;
					}
				}
				bool flip = (a.flags & PART) && !((b.flags & PART) && (a.flags & LOOSE));
				Pair pr;
				pr.a = flip ? l[j] : l[i];
				pr.b = flip ? l[i] : l[j];
				pr.key = k;
				auto f = hot.find(k);
				if (f != hot.end()) pr.hot = f->second;
				pairs.push_back(pr);
			}
		}
	}

	// ---------------------------------------------------------- bending

	void bend_start() {
		for (int i : order) {
			Body &b = bodies[i];
			if (!b.bend) continue;
			b.rec = false;
			for (int k = 0; k < BINS; k++) b.bf[k] = b.bc[k] = V();
			b.bu = b.q * (b.bx == 0 ? V(1, 0, 0) : V(0, 0, 1));
			b.bv0 = b.v;
			b.bw0 = b.w;
		}
	}

	std::vector<std::pair<int, double>> snaps;
	void bend_end(double dt, double h) {
		for (int i : order) {
			Body &b = bodies[i];
			if (!b.bend || b.asleep || (b.im == 0 && !b.rec && time > .3)) continue;
			double k = 1 / (h * dt), mj = b.m / BINS;
			V u = b.bu, a(0, GRAV, 0), w;
			if (b.im != 0) {
				a += (b.v - b.bv0) / dt;
				w = (b.w - b.bw0) / dt;
			}
			V sf, sx, sc;
			double best = 0, cut_at = 0;
			bool right = b.bfix >= 0;
			V e[3] = { V(1, 0, 0), V(0, 1, 0), V(0, 0, 1) };
			V ax0 = b.q * e[b.ci[0]], ax1 = b.q * e[b.ci[1]];
			for (int step = 0; step < BINS - 1; step++) {
				int n = right ? step : BINS - 1 - step;
				double s = (n + .5) / BINS * b.bl - b.bl * .5;
				V f = b.bf[n] * k - (a + w.cross(u * s)) * mj;
				sf += f;
				sx += f * s;
				sc += b.bc[n] * k;
				double cut = (right ? n + 1 : n) / double(BINS) * b.bl - b.bl * .5;
				V mo = u.cross(sx - sf * cut) + sc;
				double st = std::fabs(mo.dot(ax0)) / b.cs[0] + std::fabs(mo.dot(ax1)) / b.cs[1];
				if (st > best) {
					best = st;
					cut_at = cut;
				}
			}
			double load = best / b.bsig / (b.flags & DOOR ? 4 : 1);
			b.bload += (load - b.bload) * std::min(1.0, dt / .025);
			if (load > b.bload * .7) b.bat = cut_at;
			if (time > .2) b.bpeak = std::max(b.bpeak, b.bload);
			if (b.bload > 1 && time > .25) snaps.push_back({ i, b.bat });
		}
	}

	// ---------------------------------------------------------- one step

	void who_moves() {
		stir = false;
		act.clear();
		jl.clear();
		for (int i : order)
			if (bodies[i].dyn()) act.push_back(i);
		for (int k : jorder) {
			Joint &j = joints[k];
			if (j.dead) continue;
			Body &a = bodies[j.a], &b = bodies[j.b];
			if (a.im != 0 || b.im != 0 || a.root >= 0 || b.root >= 0) jl.push_back(k);
		}
		for (Rope &r : ropes) {
			r.idle = true;
			for (int b : r.b)
				if (bodies[b].im != 0 || bodies[b].root >= 0) r.idle = false;
		}
	}

	// machines need all the small steps. People falling over and things lying around do with half
	bool exact() {
		for (Rope &r : ropes)
			if (!r.dead && !r.open && !r.idle) return true;
		for (Gear &g : gears)
			if (bodies[g.a].im != 0 || bodies[g.b].im != 0) return true;
		for (int k : jl) {
			Joint &j = joints[k];
			if ((j.kind != BALL || !(bodies[j.b].flags & PART)) && (bodies[j.a].im != 0 || bodies[j.b].im != 0)) return true;
		}
		for (int i : act) {
			Body &b = bodies[i];
			if (!(b.flags & PART) && (b.v.len2() > 36 || b.thrown > time || b.bend || b.m > 60)) return true;
		}
		return false;
	}

	void substep(double h) {
		time += h;
		if (stir) who_moves();
		for (int i : act) {
			Body &b = bodies[i];
			if (!b.dyn()) continue;
			b.pp = b.p;
			b.pq = b.q;
			b.v.y -= GRAV * h;
			if (b.press_f > 0) {
				V r = b.press - b.p;
				vpush(b, r, V(0, -b.press_f * h, 0));
				if (b.bend) record(b, r, V(0, -b.press_f * h * h, 0));
			}
			if (b.drive) {
				V a = b.q * V(0, 0, 1);
				double s = CRANKSPEED / b.ratio;
				if (b.drive < 0) { // the ratchet lets go tooth by tooth: what hangs on it comes down no faster than you turn
					if (theta(b) - b.top < s * h) b.top -= s * h;
					if (b.w.dot(a) > -s) b.w -= a * (hand * HANDLE * b.ratio * b.ii.z * h);
				} else if (b.w.dot(a) < s) b.w += a * (hand * HANDLE * b.ratio * b.ii.z * h);
			}
			b.p += b.v * h;
			nudge(b.q, b.w * (h * .5));
		}
		for (Root &r : roots) {
			if (!r.on) continue;
			V a = r.goal - r.v;
			a.y = 0;
			double most = r.force * r.im * h, l = a.len();
			if (l > most && l > 0) a *= most / l;
			r.v += a;
			r.pp = r.p;
			V g = V(r.v.x, 0, r.v.z) * h;
			r.p += g;
			for (int k : r.parts)
				if (bodies[k].root >= 0) bodies[k].p += g;
		}
		for (Rope &r : ropes)
			if (!r.open && !r.dead && !r.idle) solve_rope(r, h);
		for (Gear &m : gears) {
			Body &a = bodies[m.a], &b = bodies[m.b];
			double w = a.ii.z * m.ra * m.ra + b.ii.z * m.rb * m.rb;
			if (w > 0) {
				double k = -(m.ra * theta(a) + m.s * m.rb * theta(b)) / w;
				spin(a, k * m.ra);
				spin(b, k * m.rb * m.s);
			}
			if (a.flags & CRANK) ratchet(a);
			if (b.flags & CRANK) ratchet(b);
		}
		if (gears.empty())
			for (int i : act)
				if (bodies[i].flags & CRANK) ratchet(bodies[i]);
		for (size_t n = 0; n < jl.size(); n++)
			if (!joints[jl[n]].dead) solve_joint(jl[n], h);
		contacts(h);
		if (stir) who_moves();
		for (int i : act) {
			Body &b = bodies[i];
			if (!b.dyn()) continue;
			b.v = (b.p - b.pp) / h;
			if (b.flags & PART) {
				double l = b.v.len();
				if (l > 14) b.v *= 14 / l;
			}
			Q d = b.q * b.pq.inv();
			double k = 1 - (((b.flags & DOOR) && !pits.empty()) ? 1.6 : b.damp) * h;
			double s = (d.w < 0 ? -2.0 : 2.0) / h * k;
			b.w = V(d.x, d.y, d.z) * s;
			b.v *= 1 - (b.damp > .9 ? .1 : .05) * h;
		}
		for (Root &r : roots)
			if (r.on) {
				r.v = (r.p - r.pp) / h;
				r.v.y = 0;
			}
		for (Contact &c : ct) {
			Body &a = bodies[c.a], &b = bodies[c.b];
			V x = vel_at(b, c.rb) - vel_at(a, c.ra);
			double vn = x.dot(c.n);
			x -= c.n * vn;
			double t = x.len();
			if (t > 1e-4) {
				x = x / t;
				double w = w_at(a, c.ra, x) + w_at(b, c.rb, x);
				if (w > 0) {
					double k = std::min(c.mu * c.k / h, t / w);
					vpush(a, c.ra, x * k);
					vpush(b, c.rb, x * -k);
				}
			}
			double want = std::max(0.0, c.vn < -1 ? -.12 * c.vn : 0.0);
			if (vn > want) {
				double w = w_at(a, c.ra, c.n) + w_at(b, c.rb, c.n);
				if (w > 0) {
					double k = (vn - want) / w;
					vpush(a, c.ra, c.n * k);
					vpush(b, c.rb, c.n * -k);
				}
			}
		}
		for (Rope &r : ropes) {
			if (r.k <= 0 || r.open || r.dead || r.idle) continue;
			Body &a = bodies[r.b.front()], &b = bodies[r.b.back()];
			V ra = a.q * r.l.front(), rb = b.q * r.l.back();
			V n = (b.p + rb - a.p - ra).norm();
			double w = w_at(a, ra, n) + w_at(b, rb, n);
			if (w > 0) {
				double k = (vel_at(b, rb) - vel_at(a, ra)).dot(n) * std::min(.5, .6 * h) / w;
				vpush(a, ra, n * k);
				vpush(b, rb, n * -k);
			}
		}
	}

	// ---------------------------------------------------------- talking with the script

	// p q v w im ii of every body, in the order of the list. What the script did not change keeps its full precision
	void hear(void *io, int64_t n, double dt) {
		for (int64_t k = 0; k < n && k < (int64_t)order.size(); k++) {
			int i = order[k];
			Body &b = bodies[i];
			GDExtensionVariantPtr a[6];
			for (int c = 0; c < 6; c++) a[c] = array_at(io, k * 6 + c);
			F3 p = vec3f(a[0]), v = vec3f(a[2]), w = vec3f(a[3]);
			F4 q = quatf(a[1]);
			double im = num(a[4]);
			float now[13] = { p.x, p.y, p.z, q.x, q.y, q.z, q.w, v.x, v.y, v.z, w.x, w.y, w.z };
			bool same_p = !std::memcmp(now, b.sent, 7 * 4), same_v = !std::memcmp(now + 7, b.sent + 7, 6 * 4);
			if (b.root >= 0 && dt > 0) {
				V d(p.x - b.sent[0], p.y - b.sent[1], p.z - b.sent[2]);
				double l = d.len() / dt;
				b.speed = (float)(l < 20 ? l : 20);
			}
			if (!same_p) {
				b.p = V(p.x, p.y, p.z);
				b.q = Q(q.x, q.y, q.z, q.w);
				if (dt == 0) {
					b.pp = b.p;
					b.pq = b.q;
				}
			}
			if (!same_v) {
				b.v = V(v.x, v.y, v.z);
				b.w = V(w.x, w.y, w.z);
			}
			bool heavier = im != b.rim, changed = !same_p || !same_v || heavier;
			if (heavier || !b.asleep) {
				b.rii = vec(a[5]);
				b.rim = im;
				if (heavier) { // it begins or stops to move by itself: no speed out of nowhere
					b.pp = b.p;
					b.pq = b.q;
				}
				if (!b.asleep) {
					if (b.im != im) stir = true;
					b.im = im;
					b.ii = b.rii;
				}
			}
			if (changed) {
				std::memcpy(b.sent, now, sizeof now);
				if (b.root < 0) rouse(i);
			}
		}
	}

	void sent(Body &b) {
		float now[13] = { (float)b.p.x, (float)b.p.y, (float)b.p.z, (float)b.q.x, (float)b.q.y, (float)b.q.z, (float)b.q.w, (float)b.v.x, (float)b.v.y, (float)b.v.z, (float)b.w.x, (float)b.w.y, (float)b.w.z };
		std::memcpy(b.sent, now, sizeof now);
	}

	void tell(Writer &w) {
		int64_t c = 0;
		for (int i : order)
			if (bodies[i].dyn() || bodies[i].root >= 0 || bodies[i].moved) c++;
		w.num(time);
		w.whole(c);
		for (int i : order) {
			Body &b = bodies[i];
			if (!(b.dyn() || b.root >= 0 || b.moved)) continue;
			if (!b.p.ok() || !b.v.ok() || !b.w.ok() || !std::isfinite(b.q.w + b.q.x + b.q.y + b.q.z)) { // never let one bad number spoil the world
				b.p = V(b.sent[0], b.sent[1], b.sent[2]);
				b.q = Q(b.sent[3], b.sent[4], b.sent[5], b.sent[6]);
				b.v = V();
				b.w = V();
			}
			b.moved = false;
			sent(b);
			w.whole(i);
			w.vec(b.p);
			w.quat(b.q);
			w.vec(b.v);
			w.vec(b.w);
		}
		w.whole((int64_t)roots.size());
		for (Root &r : roots) {
			w.vec(r.p);
			w.vec(r.v);
			r.sent[0] = (float)r.p.x;
			r.sent[1] = (float)r.p.y;
			r.sent[2] = (float)r.p.z;
		}
	}

	void results(Writer &w, const std::vector<int> &jl0) {
		tell(w);
		int64_t c = 0;
		for (int k : jl0)
			if (joints[k].fmax > 0) c++;
		w.whole(c);
		for (int k : jl0) {
			Joint &j = joints[k];
			if (j.fmax <= 0) continue;
			w.whole(k);
			w.num(j.f);
			w.num(j.load);
			w.num(j.peak);
		}
		w.whole((int64_t)ropes.size());
		for (Rope &r : ropes) {
			w.num(r.length);
			w.num(r.now);
			w.num(r.f);
			w.num(r.load);
			w.num(r.peak);
			w.num(r.age);
			w.num(r.soft);
			w.whole(r.dead ? 1 : 0);
		}
		c = 0;
		for (int i : order)
			if (bodies[i].par >= 0) c++;
		w.whole(c);
		for (int i : order)
			if (bodies[i].par >= 0) {
				w.whole(i);
				w.num(bodies[i].told_th = bodies[i].th);
				w.num(bodies[i].told_top = bodies[i].top);
			}
		c = 0;
		for (int i : order)
			if (bodies[i].bend && !bodies[i].asleep) c++;
		w.whole(c);
		for (int i : order)
			if (bodies[i].bend && !bodies[i].asleep) {
				w.whole(i);
				w.num(bodies[i].bload);
				w.num(bodies[i].bat);
				w.num(bodies[i].bpeak);
			}
		w.whole((int64_t)broke.size());
		for (int k : broke) w.whole(k);
		w.whole((int64_t)hits.size());
		for (Hit &x : hits) {
			w.whole(x.a);
			w.whole(x.b);
			w.vec(x.pt);
			w.vec(x.n);
			w.num(x.v);
			w.num(x.e);
			w.vec(x.va);
			w.vec(x.vb);
		}
		w.whole((int64_t)snaps.size());
		for (auto &s : snaps) {
			w.whole(s.first);
			w.num(s.second);
		}
		// who sleeps, so that the script can leave them alone too
		c = 0;
		for (int i : order)
			if (bodies[i].asleep != bodies[i].told) c++;
		w.whole(c);
		for (int i : order)
			if (bodies[i].asleep != bodies[i].told) {
				bodies[i].told = bodies[i].asleep;
				w.whole(i);
				w.whole(bodies[i].told ? 1 : 0);
			}
		c = 0;
		for (int k : jorder)
			if (joints[k].flowed) c++;
		w.whole(c);
		for (int k : jorder)
			if (joints[k].flowed) {
				joints[k].flowed = false;
				w.whole(k);
				w.quat(joints[k].rel);
				w.num(joints[k].worn);
			}
	}

	// ---------------------------------------------------------- questions of the game

	double ray(const Body &b, const V &o, const V &d, double far_, double pad) const {
		double best = -1;
		V c = b.p - o - d * clampd((b.p - o).dot(d), 0, far_);
		if (c.len2() > (b.br + pad) * (b.br + pad)) return best;
		for (size_t i = 0; i < b.ca.size(); i++) {
			V a = b.to_w(b.ca[i]), e = b.to_w(b.cb[i]);
			double s, t;
			seg_seg(o, o + d * far_, a, e, s, t);
			double gap = (o + d * far_ * s - a - (e - a) * t).len(), r = b.cr[i] + pad;
			if (gap < r) {
				double x = std::max(0.0, s * far_ - std::sqrt(r * r - gap * gap));
				if (best < 0 || x < best) best = x;
			}
		}
		V lo = b.to_l(o), ld = b.q.inv() * d;
		bool wheel = b.wheel();
		for (size_t i = 0; i < (wheel ? 1 : b.bo.size()); i++) {
			double t0 = 0, t1 = far_;
			V x = wheel ? lo : lo - b.bo[i], h = (wheel ? V(b.disc * .85, b.disc * .85, b.cr[0]) : b.bh[i]) + V(pad, pad, pad);
			for (int k = 0; k < 3; k++) {
				if (std::fabs(ld[k]) < 1e-6) {
					if (std::fabs(x[k]) > h[k]) t1 = -1;
					continue;
				}
				double s = (-h[k] - x[k]) / ld[k], e = (h[k] - x[k]) / ld[k];
				t0 = std::max(t0, std::min(s, e));
				t1 = std::min(t1, std::max(s, e));
			}
			if (t1 >= t0 && (best < 0 || t0 < best)) best = t0;
		}
		return best;
	}

	// how high the top of a beam, a log or a stone is above this spot. -1e9: it is not there, or nothing to stand on
	static double rod_top(const V &a, const V &b, double r, double x, double z, bool heavy) {
		V d = b - a;
		double l = d.len(), c = l > 1e-6 ? std::sqrt(d.x * d.x + d.z * d.z) / l : 0;
		if (r < .035 || (l < .45 && !heavy)) return -1e9;
		if (l > 1e-6 && c > .75) { // not steeper than about 40 degrees
			double hx = d.x / (l * c), hz = d.z / (l * c), w = (x - a.x) * hx + (z - a.z) * hz, e = (x - a.x) * hz - (z - a.z) * hx;
			if (std::fabs(e) > r || w < 0 || w > l * c) return -1e9;
			return a.y + d.y * w / (l * c) + r / c;
		}
		const V &q = a.y > b.y ? a : b; // a post or a stone: only its round top
		double e2 = (x - q.x) * (x - q.x) + (z - q.z) * (z - q.z);
		return e2 < r * r ? q.y + std::sqrt(r * r - e2) : -1e9;
	}

	void floor_at(double x, double z, double y, double up, double f, double &height, int &on) const {
		height = f;
		on = -1;
		for (int i : order) {
			const Body &b = bodies[i];
			if (b.disc > 0 || (b.flags & (HELD | PART)) || (b.bo.empty() && b.ca.empty())) continue;
			double dx = b.p.x - x, dz = b.p.z - z, m = b.br + .1;
			if (dx * dx + dz * dz > m * m) continue;
			if (b.bo.empty() && !(b.flags & STUCK)) {
				// beams, logs and great stones. What moves does not lift you up, or a rolling log would carry you instead of hitting you
				double most = y + (b.im != 0 && b.v.len2() > 1 ? .15 : up * .5);
				for (size_t k = 0; k < b.ca.size(); k++) {
					double t = rod_top(b.p + b.q * b.ca[k], b.p + b.q * b.cb[k], b.cr[k], x, z, b.im == 0 || b.im < .025);
					if (t > height && t <= most) {
						height = t;
						on = i;
					}
				}
				continue;
			}
			V o = b.to_l(V(x, y + up, z)), d = b.q.inv() * V(0, -1, 0);
			for (size_t k = 0; k < b.bo.size(); k++) {
				double t0 = 0, t1 = 99;
				for (int c = 0; c < 3; c++) {
					double q = o[c] - b.bo[k][c], h = b.bh[k][c] + ((b.flags & WALK) && c != 1 ? .06 : 0);
					if (std::fabs(d[c]) < 1e-6) {
						if (std::fabs(q) > h) t1 = -1;
						continue;
					}
					double s = (-h - q) / d[c], e = (h - q) / d[c];
					t0 = std::max(t0, std::min(s, e));
					t1 = std::min(t1, std::max(s, e));
				}
				if (t1 < t0 || t0 <= 0) continue;
				double t = y + up - t0;
				if (t > height) {
					height = t;
					on = i;
				}
			}
		}
	}
};

// ------------------------------------------------------------------ calls from the script

enum { CLEAR, MAKE, RARE, ROSTER, JOINT, JOINTS, ROOTS, ROPES, GEARS, PITS, IGNORE_, UNIGNORE, SOFT, HEAR, RUN, RAY, FLOOR, STATS, PRESS, GAUGE, REST, CARVE, CARVED, MEETS, HILLS };

#include "carve.h"
static Carver carver;

// fills an array that the script made long enough
static void give(void *arr, int64_t at, const std::vector<V> &v) {
	if (v.empty()) return;
	GDExtensionVariantPtr e = array_at(arr, at);
	Vecs h(e);
	F3 *f = (F3 *)wv3(h.d, 0);
	for (size_t i = 0; i < v.size(); i++) f[i] = { (float)v[i].x, (float)v[i].y, (float)v[i].z };
	put<GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR3_ARRAY>(e, h.d);
}
static void give(void *arr, int64_t at, const std::vector<Carver::Col> &v) {
	if (v.empty()) return;
	GDExtensionVariantPtr e = array_at(arr, at);
	Cols h(e);
	memcpy((void *)wcol(h.d, 0), v.data(), v.size() * sizeof(Carver::Col));
	put<GDEXTENSION_VARIANT_TYPE_PACKED_COLOR_ARRAY>(e, h.d);
}
static void give(void *arr, int64_t at, const std::vector<int> &v) {
	if (v.empty()) return;
	GDExtensionVariantPtr e = array_at(arr, at);
	Ints h(e);
	memcpy(wi32(h.d, 0), v.data(), v.size() * sizeof(int));
	put<GDEXTENSION_VARIANT_TYPE_PACKED_INT32_ARRAY>(e, h.d);
}

static void go(void *, GDExtensionClassInstancePtr self, const GDExtensionConstVariantPtr *a, GDExtensionInt n, GDExtensionVariantPtr ret, GDExtensionCallError *err) {
	Solver &s = *(Solver *)self;
	err->error = GDEXTENSION_CALL_OK;
	if (n < 1) return;
	switch (whole(a[0])) {
		case CLEAR: {
			s = Solver();
			s.bodies.resize(1); // the ground
			s.bodies[0].on = true;
			break;
		}
		case MAKE: { // row id nc ca cb cr nb bo bh np pts br
			size_t r = (size_t)whole(a[1]);
			if (r >= s.bodies.size()) s.bodies.resize(r + 1);
			if (s.bodies[r].on) s.rouse((int)r);
			Body &b = s.bodies[r];
			b = Body();
			b.on = true;
			b.id = whole(a[2]);
			int nc = (int)whole(a[3]), nb = (int)whole(a[7]), np = (int)whole(a[10]);
			b.ca = vecs(a[4], nc);
			b.cb = vecs(a[5], nc);
			b.cr = floats(a[6], nc);
			b.bo = vecs(a[8], nb);
			b.bh = vecs(a[9], nb);
			b.pts = vecs(a[11], np);
			b.br = num(a[12]);
			b.sent[0] = NAN;
			b.rim = -1;
			s.stir = true;
			break;
		}
		case RARE: { // row flags root damp disc grp who thrown free_t cool emin par rel0i ratio th top m | bend bx bl bsig bfix i0 s0 i1 s1
			int row = (int)whole(a[1]);
			Body &b = s.bodies[row];
			int f = (int)whole(a[2]), root = (int)whole(a[3]);
			if (root != b.root) {
				s.rouse(row);
				b.pp = b.p;
				b.pq = b.q;
				s.stir = true;
			}
			int old = b.flags;
			b.flags = f;
			b.root = root;
			if ((f ^ old) & (HELD | STUCK | FLY | DOOR | GHOST | LOOSE)) s.rouse(row);
			b.damp = num(a[4]);
			b.disc = num(a[5]);
			b.grp = (int)whole(a[6]);
			b.who = whole(a[7]);
			b.thrown = num(a[8]);
			b.free_t = num(a[9]);
			b.cool = num(a[10]);
			b.emin = num(a[11]);
			b.par = (int)whole(a[12]);
			b.rel0i = quat(a[13]);
			b.ratio = num(a[14]);
			if (num(a[15]) != b.told_th) b.th = num(a[15]);
			if (num(a[16]) != b.told_top) b.top = num(a[16]);
			b.m = num(a[17]);
			b.bend = whole(a[18]) != 0;
			if (b.bend) {
				b.bx = (int)whole(a[19]);
				b.bl = num(a[20]);
				b.bsig = num(a[21]);
				b.bfix = (int)whole(a[22]);
				b.ci[0] = (int)whole(a[23]);
				b.cs[0] = num(a[24]);
				b.ci[1] = (int)whole(a[25]);
				b.cs[1] = num(a[26]);
			}
			break;
		}
		case ROSTER: { // rows n
			std::vector<int> l = ints(a[1], (int)whole(a[2]));
			std::vector<char> here(s.bodies.size(), 0);
			for (int i : l) here[i] = 1;
			std::vector<int> gone;
			for (int i : s.order)
				if (!here[i]) gone.push_back(i);
			for (int i : gone) {
				if (s.bodies[i].asleep) s.wake(i);
				s.wake_on(i);
				s.bodies[i].on = false;
			}
			s.order = l;
			for (Pair &p : s.pairs)
				if (!s.bodies[p.a].on || !s.bodies[p.b].on) p.off = true;
			// contacts of this very step with something that is gone must not be solved
			s.ct.erase(std::remove_if(s.ct.begin(), s.ct.end(), [&](const Contact &c) { return !s.bodies[c.a].on || !s.bodies[c.b].on; }), s.ct.end());
			s.stir = true;
			break;
		}
		case JOINT: { // row kind a b la lb rel aa ab lim give bend fmax mmax depth rate dir dead yield hard worn
			size_t r = (size_t)whole(a[1]);
			if (r >= s.joints.size()) s.joints.resize(r + 1);
			Joint &j = s.joints[r];
			bool fresh = !j.on;
			if (fresh) j = Joint();
			int kind = (int)whole(a[2]), ja = (int)whole(a[3]), jb = (int)whole(a[4]);
			bool dead = whole(a[18]) != 0;
			if (fresh || kind != j.kind || ja != j.a || jb != j.b || dead != j.dead) {
				s.rouse(ja);
				s.rouse(jb);
			}
			j.on = true;
			j.kind = kind;
			j.a = ja;
			j.b = jb;
			j.la = vec(a[5]);
			j.lb = vec(a[6]);
			j.rel = quat(a[7]);
			j.aa = vec(a[8]);
			j.ab = vec(a[9]);
			j.lim = num(a[10]);
			j.give = num(a[11]);
			j.bend = num(a[12]);
			j.fmax = num(a[13]);
			j.mmax = num(a[14]);
			j.depth = num(a[15]);
			j.rate = num(a[16]);
			j.dir = vec(a[17]);
			j.dead = dead;
			j.yield = vec(a[19]);
			j.hard = num(a[20]);
			j.worn = num(a[21]);
			s.stir = true;
			break;
		}
		case JOINTS: { // rows n
			std::vector<int> l = ints(a[1], (int)whole(a[2]));
			std::vector<char> here(s.joints.size(), 0);
			for (int i : l) here[i] = 1;
			for (int i : s.jorder)
				if (!here[i]) {
					Joint &j = s.joints[i];
					if (j.on) {
						s.rouse(j.a);
						s.rouse(j.b);
					}
					j.on = false;
					j.dead = true;
				}
			s.jorder = l;
			s.stir = true;
			break;
		}
		case ROOTS: { // Array: p v goal im force on shield rows n aloft
			Arr l(a[1]);
			int c = (int)whole(a[2]);
			s.roots.resize(c);
			for (int i = 0; i < c; i++) {
				Root &r = s.roots[i];
				auto at = [&](int k) { return (Arg)array_at(l.d, i * 10 + k); };
				F3 p = vec3f(at(0));
				if (p.x != r.sent[0] || p.y != r.sent[1] || p.z != r.sent[2]) r.p = r.pp = V(p.x, p.y, p.z);
				r.v = vec(at(1));
				r.goal = vec(at(2));
				r.im = num(at(3));
				r.force = num(at(4));
				r.on = whole(at(5)) != 0;
				r.shield = whole(at(6)) != 0;
				r.parts = ints(at(7), (int)whole(at(8)));
				r.aloft = whole(at(9)) != 0;
				r.runs = r.on && (r.v.len2() > .0225 || r.goal.len2() > .0225);
			}
			break;
		}
		case ROPES: { // Array of 16 each, n, whether this is in the middle of a run
			Arr l(a[1]);
			bool mid = whole(a[3]) != 0;
			int c = (int)whole(a[2]);
			if ((int)s.ropes.size() != c) {
				for (Rope &r : s.ropes) // one is gone: what hung on any of them looks around
					for (int k : r.b)
						if (s.bodies[k].on) s.rouse(k);
				s.ropes.clear();
				s.ropes.resize(c);
				s.stir = true;
			}
			for (int i = 0; i < c; i++) {
				Rope &r = s.ropes[i];
				auto at = [&](int k) { return (Arg)array_at(l.d, i * 16 + k); };
				int m = (int)whole(at(0));
				std::vector<int> b = ints(at(1), m);
				if (b != r.b) s.stir = true;
				r.b = b;
				r.l = vecs(at(2), m);
				r.drums = ints(at(3), m);
				if (!mid) {
					r.length = num(at(4));
					r.now = num(at(5));
					r.k = num(at(6));
					r.give = num(at(7));
					r.most = num(at(8));
					r.f = num(at(9));
					r.load = num(at(10));
					r.peak = num(at(11));
					r.age = num(at(12));
					r.soft = num(at(13));
				}
				r.open = whole(at(14)) != 0;
				r.dead = whole(at(15)) != 0;
				bool off = r.open || r.dead;
				if (off != r.old_off || std::fabs(r.length - r.old_length) > 1e-4)
					for (int k : r.b) s.rouse(k);
				r.old_off = off;
				r.old_length = r.length;
			}
			break;
		}
		case GEARS: {
			int c = (int)whole(a[3]);
			std::vector<int> i = ints(a[1], c * 2);
			std::vector<double> f = floats(a[2], c * 3);
			s.gears.clear();
			for (int k = 0; k < c; k++) s.gears.push_back({ i[k * 2], i[k * 2 + 1], f[k * 3], f[k * 3 + 1], f[k * 3 + 2] });
			break;
		}
		case PITS: {
			int c = (int)whole(a[2]);
			std::vector<double> f = floats(a[1], c * 5);
			s.pits.clear();
			for (int k = 0; k < c; k++) s.pits.push_back({ f[k * 5], f[k * 5 + 1], f[k * 5 + 2], f[k * 5 + 3], f[k * 5 + 4] });
			break;
		}
		case HILLS: {
			int c = (int)whole(a[2]);
			std::vector<double> f = floats(a[1], c ? (c + 1) * (c + 1) : 0);
			s.hN = c;
			s.hh.assign(f.begin(), f.end());
			s.hS = num(a[3]);
			s.hR = num(a[4]);
			s.hF = num(a[5]);
			break;
		}
		case IGNORE_: s.ignore.insert(whole(a[1])); break;
		case UNIGNORE: s.ignore.erase(whole(a[1])); break;
		case SOFT: s.soft.insert(whole(a[1])); break;
		case PRESS: { // row force point drive
			int i = (int)whole(a[1]);
			Body &b = s.bodies[i];
			double f = num(a[2]);
			V at = vec(a[3]);
			int drive = (int)whole(a[4]);
			if (std::fabs(f - b.press_f) > 1 || drive != b.drive || (f > 0 && (at - b.press0).len2() > .0036)) {
				s.rouse(i);
				b.press0 = at;
			}
			b.press_f = f;
			b.press = at;
			b.drive = drive;
			break;
		}
		case HEAR: { // io n dt
			Arr io(a[1]);
			s.hear(io.d, whole(a[2]), num(a[3]));
			break;
		}
		case RUN: { // out out_n dt rate hand watch callable has_callable
			double dt = num(a[3]);
			int steps = std::max(2, (int)std::ceil(dt * num(a[4]) - .001));
			s.out = a[1];
			s.out_n = whole(a[2]);
			s.hand = num(a[5]);
			s.watch = whole(a[6]) != 0;
			s.callable = whole(a[8]) ? a[7] : nullptr;
			s.hits.clear();
			s.broke.clear();
			s.snaps.clear();
			s.broad(dt);
			s.who_moves();
			if (!s.exact()) steps = std::max(2, (int)std::ceil(dt * num(a[4]) * .5 - .001));
			s.bend_start();
			for (int i = 0; i < steps; i++) s.substep(dt / steps);
			s.bend_end(dt, dt / steps);
			std::vector<int> jl0 = s.jl;
			s.settle(dt);
			for (Rope &r : s.ropes) {
				r.old_off = r.open || r.dead;
				r.old_length = r.length;
			}
			Arr o(a[1]);
			Writer w(o.d, s.out_n);
			s.results(w, jl0);
			s.out = nullptr;
			s.callable = nullptr;
			break;
		}
		case RAY: { // o d far pad_parts skip -> how far, or far. Everything but what you hold and your own body
			V o = vec(a[1]), d = vec(a[2]);
			double best = num(a[3]), pad = num(a[4]), skip = num(a[5]);
			for (int i : s.order) {
				const Body &b = s.bodies[i];
				if ((b.flags & HELD) || ((b.flags & MINE) && !(b.flags & LOOSE))) continue;
				double t = s.ray(b, o, d, best, b.flags & PART ? pad : 0);
				if (t > skip && t < best) best = t;
			}
			put<GDEXTENSION_VARIANT_TYPE_FLOAT>(ret, &best);
			break;
		}
		case FLOOR: { // x z y up f -> Vector2(height, row)
			double height;
			int on;
			s.floor_at(num(a[1]), num(a[2]), num(a[3]), num(a[4]), num(a[5]), height, on);
			float r[2] = { (float)height, (float)on };
			put<GDEXTENSION_VARIANT_TYPE_VECTOR2>(ret, r);
			break;
		}
		case STATS: { // Vector3(awake, asleep, pairs)
			int up = 0, down = 0;
			for (int i : s.order) {
				up += s.bodies[i].dyn();
				down += s.bodies[i].asleep;
			}
			F3 r = { (float)up, (float)down, (float)s.pairs.size() };
			put<GDEXTENSION_VARIANT_TYPE_VECTOR3>(ret, &r);
			break;
		}
		case GAUGE: { // row th top bload bat bpeak: when the script sets them
			Body &b = s.bodies[(size_t)whole(a[1])];
			b.bload = num(a[2]);
			b.bat = num(a[3]);
			b.bpeak = num(a[4]);
			break;
		}
		case REST: s.no_rest = whole(a[1]) == 0; break;
		case CARVE: { // v nv ns ix ni col ncol w -> Vector3(points, corners, flesh points), 0 when nothing changed
			Carver &c = carver;
			int nv = (int)whole(a[2]), ncol = (int)whole(a[7]);
			c.v = vecs(a[1], nv);
			c.ns = vecs(a[3], nv);
			c.col.resize(ncol);
			if (ncol > 0) {
				Cols h(a[6]);
				memcpy(c.col.data(), (const void *)pcol(h.d, 0), ncol * sizeof(Carver::Col));
			}
			c.read(floats(a[8], 25));
			F3 r = { 0, 0, 0 };
			if (c.run(ints(a[4], (int)whole(a[5])))) r = { (float)c.v.size(), (float)c.out.size(), (float)c.fv.size() };
			put<GDEXTENSION_VARIANT_TYPE_VECTOR3>(ret, &r);
			break;
		}
		case CARVED: { // the answer: [points, normals, corners, colours, flesh points, their normals, their colours]
			Arr o(a[1]);
			give(o.d, 0, carver.v);
			give(o.d, 1, carver.ns);
			give(o.d, 2, carver.out);
			give(o.d, 3, carver.col);
			give(o.d, 4, carver.fv);
			give(o.d, 5, carver.fn);
			give(o.d, 6, carver.fc);
			break;
		}
		case MEETS: { // v nv ix ni o d -> how far, or -1
			double r = meets(vecs(a[1], (int)whole(a[2])), ints(a[3], (int)whole(a[4])), vec(a[5]), vec(a[6]));
			put<GDEXTENSION_VARIANT_TYPE_FLOAT>(ret, &r);
			break;
		}
	}
}

static void go_ptr(void *, GDExtensionClassInstancePtr, const GDExtensionConstTypePtr *, GDExtensionTypePtr) {}

static GDExtensionObjectPtr create(void *) {
	GDExtensionObjectPtr o = construct(&n_parent);
	Solver *s = new Solver();
	s->bodies.resize(1);
	s->bodies[0].on = true;
	set_instance(o, &n_class, s);
	return o;
}

static void release(void *, GDExtensionClassInstancePtr p) { delete (Solver *)p; }

static void start(void *, GDExtensionInitializationLevel level) {
	if (level != GDEXTENSION_INITIALIZATION_SCENE) return;
	auto from = (GDExtensionInterfaceGetVariantFromTypeConstructor)get_proc("get_variant_from_type_constructor");
	auto to = (GDExtensionInterfaceGetVariantToTypeConstructor)get_proc("get_variant_to_type_constructor");
	auto kill = (GDExtensionInterfaceVariantGetPtrDestructor)get_proc("variant_get_ptr_destructor");
	for (int i = 1; i < GDEXTENSION_VARIANT_TYPE_VARIANT_MAX; i++) {
		from_type[i] = from((GDExtensionVariantType)i);
		to_type[i] = to((GDExtensionVariantType)i);
		destroy[i] = kill((GDExtensionVariantType)i);
	}
	new_name(&n_class, "HermitSolver", false);
	new_name(&n_parent, "RefCounted", false);
	new_name(&n_method, "go", false);
	new_name(&n_call, "call", false);
	GDExtensionClassCreationInfo2 c = {};
	c.is_exposed = true;
	c.create_instance_func = create;
	c.free_instance_func = release;
	((GDExtensionInterfaceClassdbRegisterExtensionClass2)get_proc("classdb_register_extension_class2"))(library, &n_class, &n_parent, &c);
	static Name none;
	new_name(&none, "", false);
	static alignas(8) char empty[8] = {};
	((GDExtensionInterfaceStringNewWithLatin1Chars)get_proc("string_new_with_latin1_chars"))(empty, "");
	static GDExtensionPropertyInfo r = {};
	r.type = GDEXTENSION_VARIANT_TYPE_NIL;
	r.name = &none;
	r.class_name = &none;
	r.hint_string = empty;
	r.usage = 6 | 131072; // may be anything
	GDExtensionClassMethodInfo m = {};
	m.name = &n_method;
	m.call_func = go;
	m.ptrcall_func = go_ptr;
	m.method_flags = GDEXTENSION_METHOD_FLAG_NORMAL | GDEXTENSION_METHOD_FLAG_VARARG;
	m.has_return_value = true;
	m.return_value_info = &r;
	((GDExtensionInterfaceClassdbRegisterExtensionClassMethod)get_proc("classdb_register_extension_class_method"))(library, &n_class, &m);
}

static void stop(void *, GDExtensionInitializationLevel level) {
	if (level == GDEXTENSION_INITIALIZATION_SCENE) ((GDExtensionInterfaceClassdbUnregisterExtensionClass)get_proc("classdb_unregister_extension_class"))(library, &n_class);
}

#ifdef _WIN32
#define OUT_ extern "C" __declspec(dllexport)
#else
#define OUT_ extern "C" __attribute__((visibility("default")))
#endif

OUT_ GDExtensionBool hermitage_init(GDExtensionInterfaceGetProcAddress p, GDExtensionClassLibraryPtr lib, GDExtensionInitialization *r) {
	get_proc = p;
	library = lib;
	variant_call = (GDExtensionInterfaceVariantCall)p("variant_call");
	variant_nil = (GDExtensionInterfaceVariantNewNil)p("variant_new_nil");
	variant_destroy = (GDExtensionInterfaceVariantDestroy)p("variant_destroy");
	variant_bool = (GDExtensionInterfaceVariantBooleanize)p("variant_booleanize");
	array_at = (GDExtensionInterfaceArrayOperatorIndex)p("array_operator_index");
	pi32 = (GDExtensionInterfacePackedInt32ArrayOperatorIndexConst)p("packed_int32_array_operator_index_const");
	pf32 = (GDExtensionInterfacePackedFloat32ArrayOperatorIndexConst)p("packed_float32_array_operator_index_const");
	pv3 = (GDExtensionInterfacePackedVector3ArrayOperatorIndexConst)p("packed_vector3_array_operator_index_const");
	pcol = (GDExtensionInterfacePackedColorArrayOperatorIndexConst)p("packed_color_array_operator_index_const");
	wi32 = (GDExtensionInterfacePackedInt32ArrayOperatorIndex)p("packed_int32_array_operator_index");
	wv3 = (GDExtensionInterfacePackedVector3ArrayOperatorIndex)p("packed_vector3_array_operator_index");
	wcol = (GDExtensionInterfacePackedColorArrayOperatorIndex)p("packed_color_array_operator_index");
	new_name = (GDExtensionInterfaceStringNameNewWithLatin1Chars)p("string_name_new_with_latin1_chars");
	set_instance = (GDExtensionInterfaceObjectSetInstance)p("object_set_instance");
	construct = (GDExtensionInterfaceClassdbConstructObject)p("classdb_construct_object");
	r->minimum_initialization_level = GDEXTENSION_INITIALIZATION_SCENE;
	r->initialize = start;
	r->deinitialize = stop;
	return new_name && construct && array_at;
}
