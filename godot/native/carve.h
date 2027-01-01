// Dents and cuts in the shape of a body. The same as carve() in scripts/models.gd, only much faster: change both together.
// Everything is counted in the space of the wound: y points out of the body, x runs along the cut, the surface is at 0.

struct Carver {
	struct Col {
		float r, g, b, a;
	};
	// what the wound is like
	double L, W, D, back, lip, rough, sd, sx, sz, fine;
	bool cut, inner, bone;
	V mx, my, mz, mo; // from the mesh to the wound: columns and origin
	V bx, by, bz, bo; // and back again

	std::vector<V> v, ns, p; // in the mesh, its normals, in the wound
	std::vector<Col> col;
	std::vector<int> out;
	std::vector<V> fv, fn; // the flesh inside
	std::vector<Col> fc;
	std::unordered_map<uint64_t, int> mids;

	static double smooth(double a, double b, double x) {
		double t = clampd((x - a) / (b - a), 0, 1);
		return t * t * (3 - 2 * t);
	}
	static Col mix(const Col &a, const Col &b, double u) {
		float k = (float)u;
		return { a.r + (b.r - a.r) * k, a.g + (b.g - a.g) * k, a.b + (b.b - a.b) * k, 1 };
	}

	void read(const std::vector<double> &w) {
		L = w[0]; W = w[1]; D = w[2]; back = w[3]; lip = w[4]; rough = w[5]; sd = w[6]; sx = w[7]; sz = w[8]; fine = w[9];
		cut = w[10] > .5; inner = w[11] > .5; bone = w[12] > .5;
		mx = V(w[13], w[14], w[15]); my = V(w[16], w[17], w[18]); mz = V(w[19], w[20], w[21]); mo = V(w[22], w[23], w[24]);
		double det = mx.dot(my.cross(mz));
		// rows of the inverse are these three
		V r0 = my.cross(mz) / det, r1 = mz.cross(mx) / det, r2 = mx.cross(my) / det;
		bx = V(r0.x, r1.x, r2.x);
		by = V(r0.y, r1.y, r2.y);
		bz = V(r0.z, r1.z, r2.z);
		bo = -(bx * mo.x + by * mo.y + bz * mo.z);
	}
	V to(const V &q) const { return mx * q.x + my * q.y + mz * q.z + mo; }
	V from(const V &q) const { return bx * q.x + by * q.y + bz * q.z + bo; }
	// normals go with the transposed inverse
	V n_to(const V &n) const { return V(bx.dot(n), by.dot(n), bz.dot(n)).norm(); }
	V n_from(const V &n) const { return V(mx.dot(n), my.dot(n), mz.dot(n)).norm(); }

	double deep(const V &q) const {
		double far = smooth(-back, -back * .55, q.y);
		if (far <= 0) return 0;
		double x = q.x / L;
		if (cut) {
			double e = 1 - x * x;
			if (e <= 0) return 0;
			double o = (std::fabs(q.z) - W * e) / (W * .9);
			return o > 0 ? -lip * e * std::exp(-o * o) * far : 0;
		}
		double z = q.z / W, a = std::atan2(z, x);
		double r = std::sqrt(x * x + z * z) * (1 + rough * (.16 * std::sin(a * 3 + sd) + .1 * std::sin(a * 5 - sd * 2)));
		if (r >= 1.5) return 0;
		if (r >= 1) return -lip * std::sin((r - 1) * TAU) * far;
		double h = (1 - r * r) * (1 - r * r);
		return D * h * (1 + rough * .22 * std::sin(x * 7 + sd) * std::sin(z * 6 + sd * 3)) * far;
	}

	bool split(V a, V b) const {
		if (a.y < -back && b.y < -back) return false;
		if (b.x < a.x || (b.x == a.x && (b.y < a.y || (b.y == a.y && b.z < a.z)))) std::swap(a, b);
		double px = a.x / sx, pz = a.z / sz, dx = b.x / sx - px, dz = b.z / sz - pz, l = dx * dx + dz * dz;
		if (l < fine) return false;
		double t = clampd(-(px * dx + pz * dz) / l, 0, 1);
		px += dx * t;
		pz += dz * t;
		return px * px + pz * pz < 2.25;
	}

	static uint64_t key(int a, int b) { return a < b ? ((uint64_t)a << 32) | (uint32_t)b : ((uint64_t)b << 32) | (uint32_t)a; }

	int add(int a, int b, double u) {
		p.push_back(p[a] + (p[b] - p[a]) * u);
		v.push_back(v[a] + (v[b] - v[a]) * u);
		ns.push_back((ns[a] + (ns[b] - ns[a]) * u).norm());
		if (!col.empty()) col.push_back(mix(col[a], col[b], u));
		return (int)p.size() - 1;
	}

	int mid(int a, int b) {
		uint64_t k = key(a, b);
		auto f = mids.find(k);
		if (f != mids.end()) return f->second;
		int r = -1;
		if (split(p[a], p[b])) {
			r = add(a, b, .5);
			p[r] = (p[a] + p[b]) * .5; // the same whichever way round
			v[r] = (v[a] + v[b]) * .5;
		}
		mids[k] = r;
		return r;
	}

	// takes the inside of the cut out of the surface. What was there becomes the two walls of a groove
	std::vector<int> open(const std::vector<int> &tri) {
		std::vector<int> rest;
		std::vector<double> g(p.size());
		for (int i : tri) {
			double x = p[i].x / L;
			g[i] = std::fabs(p[i].z) - W * (1 - x * x);
		}
		std::unordered_map<uint64_t, int> rim;
		for (size_t t = 0; t < tri.size(); t += 3) {
			const int c[3] = { tri[t], tri[t + 1], tri[t + 2] };
			if ((g[c[0]] >= 0 && g[c[1]] >= 0 && g[c[2]] >= 0) || std::min(p[c[0]].y, std::min(p[c[1]].y, p[c[2]].y)) < -back * .8) {
				rest.insert(rest.end(), c, c + 3);
				continue;
			}
			std::vector<int> o;
			std::vector<V> in;
			for (int j = 0; j < 3; j++) {
				int a = c[j], b = c[(j + 1) % 3];
				if (g[a] >= 0) o.push_back(a);
				else in.push_back(p[a]);
				if ((g[a] >= 0) != (g[b] >= 0)) {
					uint64_t k = key(a, b);
					auto f = rim.find(k);
					int r;
					if (f == rim.end()) {
						int lo = std::min(a, b), hi = std::max(a, b);
						r = add(lo, hi, g[lo] / (g[lo] - g[hi]));
						rim[k] = r;
					} else r = f->second;
					o.push_back(r);
					in.push_back(p[r]);
				}
			}
			for (size_t j = 1; j + 1 < o.size(); j++) {
				rest.push_back(o[0]);
				rest.push_back(o[j]);
				rest.push_back(o[j + 1]);
			}
			if (inner)
				for (int way = 1; way >= -1; way -= 2) wall(in, way);
		}
		return rest;
	}

	void wall(const std::vector<V> &in, int way) {
		std::vector<V> half;
		for (size_t j = 0; j < in.size(); j++) {
			const V &a = in[j], &b = in[(j + 1) % in.size()];
			if (a.z * way >= 0) half.push_back(a);
			if ((a.z >= 0) != (b.z >= 0) && a.z != b.z) half.push_back(a + (b - a) * (a.z / (a.z - b.z)));
		}
		if (half.size() < 3) return;
		std::vector<V> low;
		std::vector<Col> c;
		for (const V &q : half) {
			double x = q.x / L, e = std::max(0.0, 1 - x * x);
			double s = clampd(1 - std::fabs(q.z) / std::max(1e-5, W * e), 0, 1);
			low.push_back(V(q.x, q.y + lip * e * (1 - s) - D * e * s, q.z));
			// a pale rim of fat, red meat, and hardly any light at the bottom, unless there is bone
			Col k = mix({ .6f, .25f, .16f, 1 }, { .46f, .02f, .02f, 1 }, smooth(0, .2, s));
			k = mix(k, { .19f, .006f, .008f, 1 }, smooth(.45, 1, s) * std::min(1.0, e * 1.4));
			if (bone) k = mix(k, { .7f, .6f, .42f, 1 }, smooth(.62, .8, s) * smooth(.35, .7, e));
			c.push_back(k);
		}
		for (size_t j = 1; j + 1 < half.size(); j++) {
			V n = (low[j + 1] - low[0]).cross(low[j] - low[0]);
			if (n.len2() < 1e-16) continue;
			n = n.norm();
			if (n.y < 0) n = -n;
			for (size_t m : { (size_t)0, j, j + 1 }) {
				fv.push_back(from(low[m]));
				fn.push_back(n_from(n));
				fc.push_back(c[m]);
			}
		}
	}

	// false: the wound is somewhere else
	bool run(const std::vector<int> &ix) {
		p.resize(v.size());
		std::vector<unsigned char> side(v.size());
		double rx = sx * 1.5, rz = sz * 1.5;
		for (size_t i = 0; i < v.size(); i++) {
			const V q = p[i] = to(v[i]);
			side[i] = (unsigned char)((q.x < -rx ? 1 : q.x > rx ? 2 : 0) | (q.z < -rz ? 4 : q.z > rz ? 8 : 0) | (q.y < -back ? 16 : 0));
		}
		out.clear();
		fv.clear();
		fn.clear();
		fc.clear();
		mids.clear();
		std::vector<int> tri, next;
		for (size_t t = 0; t + 2 < ix.size(); t += 3)
			(side[ix[t]] & side[ix[t + 1]] & side[ix[t + 2]] ? out : tri).insert((side[ix[t]] & side[ix[t + 1]] & side[ix[t + 2]] ? out : tri).end(), ix.begin() + t, ix.begin() + t + 3);
		if (tri.empty()) return false;
		for (int pass = 0; pass < 7; pass++) {
			next.clear();
			bool more = false;
			auto put3 = [&](int a, int b, int c) {
				next.push_back(a);
				next.push_back(b);
				next.push_back(c);
			};
			for (size_t t = 0; t < tri.size(); t += 3) {
				int a = tri[t], b = tri[t + 1], c = tri[t + 2];
				int ab = mid(a, b), bc = mid(b, c), ca = mid(c, a);
				int k = (ab >= 0) + (bc >= 0) + (ca >= 0);
				if (k == 0) {
					put3(a, b, c);
					continue;
				}
				more = true;
				if (k == 3) {
					put3(a, ab, ca);
					put3(ab, b, bc);
					put3(ca, bc, c);
					put3(ab, bc, ca);
					continue;
				}
				while (ab < 0 || (k == 2 && bc < 0)) {
					int a0 = a, m0 = ab;
					a = b; b = c; c = a0;
					ab = bc; bc = ca; ca = m0;
				}
				if (k == 1) {
					put3(a, ab, c);
					put3(ab, b, c);
				} else {
					put3(ab, b, bc);
					put3(a, ab, bc);
					put3(a, bc, c);
				}
			}
			tri.swap(next);
			if (!more) break;
		}
		if (cut) tri = open(tri);
		std::vector<char> done(p.size());
		double e = std::min(L, W) * .06;
		for (int i : tri) {
			if (done[i]) continue;
			done[i] = 1;
			const V q = p[i];
			double h = deep(q), gx = (deep(V(q.x + e, q.y, q.z)) - h) / e, gz = (deep(V(q.x, q.y, q.z + e)) - h) / e;
			if (h == 0 && gx == 0 && gz == 0) continue;
			v[i] = from(V(q.x, q.y - h, q.z));
			V nn = n_to(ns[i]);
			double k = std::max(0.0, nn.y);
			ns[i] = n_from(V(nn.x + gx * k, nn.y, nn.z + gz * k));
		}
		out.insert(out.end(), tri.begin(), tri.end());
		return true;
	}
};

// how far along d a line from o meets the triangles, or -1
static double meets(const std::vector<V> &v, const std::vector<int> &ix, const V &o, const V &d) {
	double best = -1;
	for (size_t t = 0; t + 2 < ix.size(); t += 3) {
		const V &a = v[ix[t]];
		V e1 = v[ix[t + 1]] - a, e2 = v[ix[t + 2]] - a, h = d.cross(e2);
		double k = e1.dot(h);
		if (std::fabs(k) < 1e-14) continue;
		k = 1 / k;
		V s = o - a;
		double u = s.dot(h) * k;
		if (u < 0 || u > 1) continue;
		V q = s.cross(e1);
		double w = d.dot(q) * k;
		if (w < 0 || u + w > 1) continue;
		double l = e2.dot(q) * k;
		if (l > 1e-6 && (best < 0 || l < best)) best = l;
	}
	return best;
}
