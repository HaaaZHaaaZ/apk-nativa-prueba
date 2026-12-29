#!/usr/bin/env python3
"""Esculpe TODOS los modelos 3D del juego (animales y objetos) y los exporta a .glb.

Como la plastilina: cada modelo es una lista de volúmenes (elipsoides, cápsulas, cajas
redondeadas...) que se funden entre sí con una unión suave (SDF + smooth-min). La malla se
saca con marching cubes, las normales salen de la propia función (sombreado liso perfecto)
y cada vértice lleva su color y el peso de cada hueso, así que los animales son una sola
malla continua con esqueleto. No hay modelos de terceros.

Color de vértice: RGB en sRGB; alfa = brillo (0 mate, 1 ojo mojado).

Uso: python3 tools/sculpt.py [nombre ...]      (necesita numpy y scikit-image)
"""
import json
import math
import struct
import sys
from pathlib import Path

import numpy as np
from skimage import measure

OUT = Path(__file__).resolve().parent.parent / "godot/models"


def hexc(h, gloss=0.12):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)] + [gloss])


def rot(rx=0, ry=0, rz=0):
    rx, ry, rz = map(math.radians, (rx, ry, rz))
    cx, sx, cy, sy, cz, sz = math.cos(rx), math.sin(rx), math.cos(ry), math.sin(ry), math.cos(rz), math.sin(rz)
    X = np.array([[1, 0, 0], [0, cx, -sx], [0, sx, cx]])
    Y = np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]])
    Z = np.array([[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]])
    return Y @ X @ Z


class Model:
    def __init__(self, name, spacing=0.035):
        self.name, self.h = name, spacing
        self.prims, self.paints, self.hard, self.cuts = [], [], [], []
        self.rigid = False
        self.ao_k = 1.0           # intensidad de la oclusión (la lana blanca lleva menos)
        self.occluder = self      # con qué volumen se calcula la oclusión ambiental
        self.bones = [("root", None, (0, 0, 0))]

    # ------------------------------------------------------------- huesos
    def bone(self, name, parent, pos):
        self.bones.append((name, parent, tuple(pos)))

    def bi(self, name):
        return next(i for i, b in enumerate(self.bones) if b[0] == name)

    # ------------------------------------------------------------- volúmenes
    def add(self, kind, color, bone="root", k=0.06, r=None, c=None, a=None, b=None, ra=None, rb=None, R=None, rnd=0.05):
        self.prims.append(dict(kind=kind, color=color, bone=bone, k=k, r=r, c=c, a=a, b=b, ra=ra, rb=rb, R=R, rnd=rnd))

    def ell(self, c, r, color, bone="root", k=0.06, R=None):
        self.add("ell", color, bone, k, c=np.array(c, float), r=np.array(r, float), R=R)

    def cap(self, a, b, ra, color, bone="root", k=0.05, rb=None):
        self.add("cap", color, bone, k, a=np.array(a, float), b=np.array(b, float), ra=ra, rb=ra if rb is None else rb)

    def box(self, c, half, color, bone="root", k=0.0, rnd=0.05, R=None):
        self.add("box", color, bone, k, c=np.array(c, float), r=np.array(half, float), rnd=rnd, R=R)

    def cyl(self, c, radius, half, color, bone="root", k=0.0, rnd=0.04, R=None):
        """Cilindro con eje Y (se orienta con R)."""
        self.add("cyl", color, bone, k, c=np.array(c, float), ra=radius, rb=half, rnd=rnd, R=R)

    def tor(self, c, major, minor, color, bone="root", k=0.0, R=None):
        self.add("tor", color, bone, k, c=np.array(c, float), ra=major, rb=minor, R=R)

    def paint(self, c, r, color, soft=0.03, bone=None):
        """Mancha de color sobre la superficie (no añade volumen)."""
        r = np.array([r] * 3 if np.isscalar(r) else r, float)
        self.paints.append((np.array(c, float), r, color, soft, bone))

    def _sd(self, pr, P):
        kd = pr["kind"]
        if kd == "cap":
            pa, ba = P - pr["a"], pr["b"] - pr["a"]
            t = np.clip((pa @ ba) / max(1e-9, ba @ ba), 0, 1)
            return np.linalg.norm(pa - t[:, None] * ba, axis=1) - (pr["ra"] + (pr["rb"] - pr["ra"]) * t)
        q = P - pr["c"]
        if pr["R"] is not None:
            q = q @ pr["R"]
        if kd == "ell":
            r = pr["r"]
            k0 = np.linalg.norm(q / r, axis=1)
            k1 = np.linalg.norm(q / (r * r), axis=1)
            return np.where(k1 < 1e-9, -r.min(), k0 * (k0 - 1) / np.maximum(k1, 1e-9))
        if kd == "box":
            d = np.abs(q) - (pr["r"] - pr["rnd"])
            return np.linalg.norm(np.maximum(d, 0), axis=1) + np.minimum(d.max(axis=1), 0) - pr["rnd"]
        if kd == "cyl":
            d = np.stack([np.hypot(q[:, 0], q[:, 2]) - (pr["ra"] - pr["rnd"]), np.abs(q[:, 1]) - (pr["rb"] - pr["rnd"])], 1)
            return np.linalg.norm(np.maximum(d, 0), axis=1) + np.minimum(d.max(axis=1), 0) - pr["rnd"]
        if kd == "tor":
            return np.hypot(np.hypot(q[:, 0], q[:, 2]) - pr["ra"], q[:, 1]) - pr["rb"]
        raise ValueError(kd)

    def cut(self, kind, color, **kw):
        """Vacía un volumen de las piezas del hueso root (interiores, puertas en arco)."""
        self.add(kind, color, "root", 0, **kw)
        self.cuts.append(self.prims.pop())

    def sdf(self, P):
        if not self.cuts:
            return self._union(self.prims, P)
        d = self._union([p for p in self.prims if p["bone"] == "root"], P)
        for c in self.cuts:
            d = np.maximum(d, -self._sd(c, P))
        rest = [p for p in self.prims if p["bone"] != "root"]
        return np.minimum(d, self._union(rest, P)) if rest else d

    def ao(self, V, N, F):
        """Oclusión ambiental: cuánto volumen hay cerca de cada punto en la dirección en la que mira.
        Rayos fijos alrededor de la normal y suavizado por vecinos: degradados limpios, sin grano."""
        size = max(0.35, float(np.ptp(V, axis=0).max()))
        ref = np.where(np.abs(N[:, 1:2]) < 0.9, [[0, 1.0, 0]], [[1.0, 0, 0]])
        T = np.cross(ref, N)
        T /= np.maximum(np.linalg.norm(T, axis=1, keepdims=True), 1e-9)
        B = np.cross(N, T)
        dirs = [N] + [N * .62 + (T * math.cos(a) + B * math.sin(a)) * .78 for a in np.arange(8) * math.pi / 4]
        occ = np.zeros(len(V))
        for d in dirs:
            for k, w in ((0.035, .30), (0.08, .28), (0.16, .24), (0.28, .18)):
                h = k * size
                occ += w * np.clip((h - self.sdf(V + N * 0.004 + d * h)) / h, 0, 1.3)
        a = np.clip(1 - occ / len(dirs) * 1.2, 0.12, 1)
        e = np.concatenate([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]])
        cnt = np.bincount(e[:, 0], minlength=len(V)) + 1.0
        for _ in range(4):
            a = (np.bincount(e[:, 0], a[e[:, 1]], len(V)) + a) / cnt
        return 1 - (1 - a) * self.ao_k

    def _union(self, prims, P):
        d = None
        for pr in prims:
            e = self._sd(pr, P)
            if d is None:
                d = e
            elif pr["k"] <= 0:
                d = np.minimum(d, e)
            else:
                h = np.maximum(pr["k"] - np.abs(d - e), 0) / pr["k"]
                d = np.minimum(d, e) - h * h * pr["k"] * 0.25
        return d

    def surface(self, x, y, side=1):
        """z de la superficie mirando desde delante (side=1) en (x, y)."""
        z = 3.0 * side
        for _ in range(80):
            d = float(self.sdf(np.array([[x, y, z]]))[0])
            if d < 0.0008:
                break
            z -= side * max(0.0005, d * 0.8)
        return z

    # ------------------------------------------------------------- piezas duras
    def ball(self, c, r, color, bone="root", seg=18, R=None):
        """Esfera/elipsoide aparte (ojos, brillos, bocas): no se funde con el cuerpo."""
        r = np.array([r] * 3 if np.isscalar(r) else r, float)
        rings = seg // 2 + 2
        V, F = [], []
        for i in range(rings + 1):
            th = math.pi * i / rings
            for j in range(seg):
                ph = 2 * math.pi * j / seg
                V.append((math.sin(th) * math.cos(ph), math.cos(th), math.sin(th) * math.sin(ph)))
        V = np.array(V)
        for i in range(rings):
            for j in range(seg):
                a, b = i * seg + j, i * seg + (j + 1) % seg
                F += [(a, b, a + seg), (b, b + seg, a + seg)]
        N = V / r
        N /= np.linalg.norm(N, axis=1, keepdims=True)
        V = V * r
        if R is not None:
            V, N = V @ R.T, N @ R.T
        self.hard.append((V + np.array(c, float), N, np.array(F), color, bone))

    def face(self, eye=(0.17, 1.0), er=0.075, bone="head", smile=(0.0, 0.8, 0.09), mouth=None, cheeks=None, oval=1.2, white=False):
        """Cara: ojos brillantes con párpado (hueso eyeL/eyeR), mofletes, sonrisa y boca que se abre."""
        ink = hexc("#2a1b22", 0.95)
        for s, nm in ((-1, "eyeL"), (1, "eyeR")):
            x, y = eye[0] * s, eye[1]
            z = self.surface(x, y)
            self.bone(nm, bone, (x, y, z))
            nx = np.array([x * 0.9, 0, 1.0])
            yaw = math.degrees(math.atan2(nx[0], nx[2]))
            R = rot(0, yaw * 1.6, 0)
            if white:
                self.ball((x, y, z - er * 0.15), (er * 1.25, er * 1.45, er * 0.6), hexc("#ffffff", 0.7), nm, R=R)
            self.ball((x, y, z + (er * 0.25 if white else 0)), (er, er * oval, er * 0.62), ink, nm, R=R)
            f = R @ np.array([0, 0, 1.0])
            up = np.array([0, 1.0, 0])
            rt = R @ np.array([1.0, 0, 0])
            base = np.array([x, y, z]) + f * (er * (0.80 if white else 0.52))
            self.ball(base + up * er * 0.42 - rt * er * 0.3, er * 0.33, hexc("#ffffff", 1), nm, 10)
            self.ball(base - up * er * 0.45 + rt * er * 0.32, er * 0.16, hexc("#ffffff", 1), nm, 8)
        if cheeks:
            cx, cy, cr, col = cheeks
            for s in (-1, 1):
                self.paint((cx * s, cy, self.surface(cx * s, cy)), cr, col, 0.05)
        if smile:
            sx, sy, w = smile
            for i in range(15):
                u = (i / 14 - 0.5) * 2
                x, y = sx + u * w, sy + (u * u) * w * 0.55
                self.ball((x, y, self.surface(x, y) + 0.002), 0.0135, hexc("#6b2b3c", 0.3), bone, 8)
        if mouth:
            x, y, w = mouth
            z = self.surface(x, y)
            self.bone("mouth", bone, (x, y, z))
            self.ball((x, y, z - 0.01), (w, w * 0.85, 0.045), hexc("#7a1f35", 0.4), "mouth")
            self.ball((x, y - w * 0.35, z + 0.008), (w * 0.62, w * 0.4, 0.036), hexc("#ff7f97", 0.5), "mouth")

    # ------------------------------------------------------------- malla
    def build(self):
        """Los modelos rígidos (casas, granero, regalo) se mallan pieza a pieza: tejados y puertas giran sin estirarse."""
        if not self.rigid:
            return self._build()
        parts, off = [], 0
        for i, b in enumerate(self.bones):
            mine = [p for p in self.prims if p["bone"] == b[0]]
            hard = [h for h in self.hard if h[4] == b[0]]
            if not mine:
                continue
            sub = Model(self.name, self.h)
            sub.bones, sub.prims, sub.hard, sub.paints = self.bones, mine, hard, self.paints
            sub.cuts = self.cuts if b[0] == "root" else []
            sub.occluder = self
            V, N, C, W, F, A = sub._build()
            parts.append((V, N, C, W, F + off, A))
            off += len(V)
        return tuple(np.vstack(x) for x in zip(*parts))

    def _build(self):
        lo, hi = np.full(3, 1e9), np.full(3, -1e9)
        for pr in self.prims:
            if pr["kind"] == "cap":
                pts, m = np.stack([pr["a"], pr["b"]]), max(pr["ra"], pr["rb"])
            else:
                m = {"ell": lambda: pr["r"].max(), "box": lambda: np.linalg.norm(pr["r"]),
                     "cyl": lambda: math.hypot(pr["ra"], pr["rb"]), "tor": lambda: pr["ra"] + pr["rb"]}[pr["kind"]]()
                pts = pr["c"][None]
            lo, hi = np.minimum(lo, pts.min(0) - m), np.maximum(hi, pts.max(0) + m)
        lo, hi = lo - self.h * 3, hi + self.h * 3
        n = np.ceil((hi - lo) / self.h).astype(int) + 1
        ax = [lo[i] + np.arange(n[i]) * self.h for i in range(3)]
        vol = np.empty(n, np.float32)
        yz = np.stack(np.meshgrid(ax[1], ax[2], indexing="ij"), -1).reshape(-1, 2)
        for i, x in enumerate(ax[0]):
            vol[i] = self.sdf(np.column_stack([np.full(len(yz), x), yz])).reshape(n[1], n[2])
        V, F, _, _ = measure.marching_cubes(vol, 0.0, spacing=(self.h,) * 3)
        V = V + lo
        e = 0.004

        def grad(P):
            g = np.stack([self.sdf(P + np.eye(3)[i] * e) - self.sdf(P - np.eye(3)[i] * e) for i in range(3)], 1)
            return g / np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-9)
        for _ in range(2):  # pega los vértices a la superficie exacta
            V = V - grad(V) * np.clip(self.sdf(V), -self.h, self.h)[:, None]
        N = grad(V)
        # orientación de las caras según la normal
        fn = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
        flip = (fn * N[F[:, 0]]).sum(1) < 0
        F[flip] = F[flip][:, ::-1]
        # color y pesos: mezcla según la distancia a cada volumen
        D = np.stack([self._sd(p, V) for p in self.prims], 1)
        D = np.maximum(D, -0.02) - np.minimum(D.min(1, keepdims=True), 0)
        wc = np.exp(-D / 0.014) + 1e-12
        C = (wc / wc.sum(1, keepdims=True)) @ np.stack([p["color"] for p in self.prims])
        roofd = np.min(np.stack([self._sd(p, V) for p in self.prims if p["bone"] != "root"] or [np.full(len(V), 9.0)]), 0)
        for c in self.cuts:   # el interior lleva el color del vaciado
            m = (np.clip(1.4 - np.abs(self._sd(c, V)) / 0.03, 0, 1) * (roofd > 0.02))[:, None]
            C = C * (1 - m) + c["color"] * m
        for c, r, col, soft, _ in self.paints:
            m = np.clip((1 - np.linalg.norm((V - c) / r, axis=1)) / (soft / r.mean()) + 0.5, 0, 1)
            m = (m * m * (3 - 2 * m))[:, None]
            C = C * (1 - m) + col * m
        wb = np.exp(-D / 0.05) + 1e-12
        W = np.zeros((len(V), len(self.bones)))
        for j, p in enumerate(self.prims):
            W[:, self.bi(p["bone"])] = np.maximum(W[:, self.bi(p["bone"])], wb[:, j])
        As = [self.occluder.ao(V, N, F)]
        Vs, Ns, Cs, Ws, Fs, off = [V], [N], [C], [W], [F], len(V)
        for v, nn, f, col, b in self.hard:
            w = np.zeros((len(v), len(self.bones)))
            w[:, self.bi(b)] = 1
            fnv = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
            f = f.copy()
            fl = (fnv * nn[f].mean(1)).sum(1) < 0
            f[fl] = f[fl][:, ::-1]
            Vs.append(v), Ns.append(nn), Cs.append(np.tile(col, (len(v), 1))), Ws.append(w), Fs.append(f + off)
            As.append(np.ones(len(v)))
            off += len(v)
        A = np.column_stack([np.concatenate(As), np.zeros(off)])
        return np.vstack(Vs), np.vstack(Ns), np.vstack(Cs), np.vstack(Ws), np.vstack(Fs), A

    def export(self):
        V, N, C, W, F, A = self.build()
        top = np.argsort(-W, axis=1)[:, :4]
        tw = np.take_along_axis(W, top, 1)
        if tw.shape[1] < 4:
            pad = 4 - tw.shape[1]
            top, tw = np.pad(top, ((0, 0), (0, pad))), np.pad(tw, ((0, 0), (0, pad)))
        tw = tw / tw.sum(1, keepdims=True)
        top[tw < 0.01] = 0
        skinned = len(self.bones) > 1
        blob, views, acc = b"", [], []

        def put(arr, ctype, typ, target=None, mm=False, norm=False):
            nonlocal blob
            blob += b"\0" * (-len(blob) % 4)
            raw = arr.tobytes()
            views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(raw), **({"target": target} if target else {})})
            blob += raw
            a = {"bufferView": len(views) - 1, "componentType": ctype, "count": len(arr), "type": typ}
            if norm:
                a["normalized"] = True
            if mm:
                a["min"], a["max"] = arr.min(0).tolist(), arr.max(0).tolist()
            acc.append(a)
            return len(acc) - 1
        at = {"POSITION": put(V.astype("<f4"), 5126, "VEC3", 34962, True), "NORMAL": put(N.astype("<f4"), 5126, "VEC3", 34962),
              "COLOR_0": put((np.clip(C, 0, 1) * 255).round().astype("u1"), 5121, "VEC4", 34962, norm=True),
              "TEXCOORD_0": put(A.astype("<f4"), 5126, "VEC2", 34962)}
        nodes = [{"name": self.name, "mesh": 0}]
        g = {"asset": {"version": "2.0", "generator": "sculpt.py"}, "scene": 0}
        roots = [0]
        if skinned:
            at["JOINTS_0"] = put(top.astype("u1"), 5121, "VEC4", 34962)
            at["WEIGHTS_0"] = put(tw.astype("<f4"), 5126, "VEC4", 34962)
            pos = {b[0]: np.array(b[2], float) for b in self.bones}
            for nm, par, p in self.bones:
                nodes.append({"name": nm, "translation": (np.array(p) - (pos[par] if par else 0)).tolist()})
            for i, (nm, par, p) in enumerate(self.bones):
                if par:
                    nodes[1 + self.bi(par)].setdefault("children", []).append(1 + i)
            ibm = np.tile(np.eye(4), (len(self.bones), 1, 1))
            for i, b in enumerate(self.bones):
                ibm[i, 3, :3] = -np.array(b[2])  # columna mayor
            g["skins"] = [{"joints": [1 + i for i in range(len(self.bones))], "skeleton": 1, "inverseBindMatrices": put(ibm.astype("<f4"), 5126, "MAT4")}]
            nodes[0]["skin"] = 0
            roots.append(1)
        idx = put(F.reshape(-1).astype("<u4"), 5125, "SCALAR", 34963)
        g.update(scenes=[{"nodes": roots}], nodes=nodes, meshes=[{"name": self.name, "primitives": [{"attributes": at, "indices": idx}]}],
                 bufferViews=views, accessors=acc, buffers=[{"byteLength": len(blob) + (-len(blob) % 4)}])
        js = json.dumps(g, separators=(",", ":")).encode()
        js += b" " * (-len(js) % 4)
        blob += b"\0" * (-len(blob) % 4)
        OUT.mkdir(parents=True, exist_ok=True)
        (OUT / f"{self.name}.glb").write_bytes(
            struct.pack("<III", 0x46546C67, 2, 28 + len(js) + len(blob)) + struct.pack("<II", len(js), 0x4E4F534A) + js
            + struct.pack("<II", len(blob), 0x004E4942) + blob)
        print(f"{self.name}: {len(V)} vértices, {len(F)} caras, {len(self.bones)} huesos")


# =========================================================================== animales

MODELS = {}


def model(fn):
    MODELS[fn.__name__] = fn
    return fn


BLUSH = hexc("#ff8fa6")


def legs4(m, x, zf, zb, top, r, color, hoof, foot=0.10):
    for nm, sx, z in (("legFL", -1, zf), ("legFR", 1, zf), ("legBL", -1, zb), ("legBR", 1, zb)):
        m.bone(nm, "body", (x * sx, top, z))
        m.cap((x * sx, top, z), (x * sx, r * 0.95, z + 0.015), r, color, nm, 0.09, r * 0.98)
        m.paint((x * sx, 0.0, z + 0.015), (r * 1.5, foot, r * 1.6), hoof, 0.02)


def _pig(name, body, by, head, hy, hz, leg, skin, dark, snout, spots=None):
    m = Model(name, 0.040)
    c, d = hexc(skin), hexc(dark)
    m.bone("body", "root", (0, by, 0))
    m.bone("head", "body", (0, hy - head * 0.35, hz - head * 0.45))
    m.ell((0, by, -0.04), body, c, "body")
    m.ell((0, by - body[1] * 0.1, body[2] * 0.42), (body[0] * 0.86, body[1] * 0.84, body[2] * 0.5), c, "body", 0.12)
    legs4(m, body[0] * 0.55, body[2] * 0.52, -body[2] * 0.58, leg * 1.5, body[0] * 0.27, c, hexc("#8c5648", 0.35), 0.085)
    m.ell((0, hy, hz), (head * 1.08, head * 0.95, head * 0.95), c, "head", 0.10)
    m.ell((0, hy - head * 0.30, hz + head * 0.25), (head * 0.84, head * 0.52, head * 0.68), c, "head", 0.12)
    sz = hz + head * 0.98
    m.ell((0, hy - head * 0.14, sz), (head * 0.40, head * 0.30, head * 0.22), hexc(snout, 0.3), "head", 0.05)
    for s, nm in ((-1, "earL"), (1, "earR")):
        m.bone(nm, "head", (s * head * 0.60, hy + head * 0.66, hz))
        R = rot(28, 0, -s * 32)
        m.ell((s * head * 0.76, hy + head * 0.95, hz + head * 0.12), (head * 0.33, head * 0.46, head * 0.12), c, nm, 0.05, R)
        m.paint((s * head * 0.78, hy + head * 0.96, hz + head * 0.30), (head * 0.22, head * 0.33, head * 0.20), hexc(snout), 0.04)
    m.bone("tail", "body", (0, by + body[1] * 0.35, -body[2] * 0.95))
    prev = None
    for i in range(13):
        a = i / 12 * 2 * math.pi * 1.35
        p = np.array([math.sin(a) * 0.075, by + body[1] * 0.42 + 0.075 * (1 - math.cos(a)), -body[2] - 0.02 - i * 0.009])
        if prev is not None:
            m.cap(prev, p, 0.034, d, "tail", 0.012)
        prev = p
    m.paint((0, by - body[1] * 0.95, 0), (body[0] * 0.85, body[1] * 0.75, body[2] * 0.95), hexc("#ffd9df"), 0.10)
    for sp in spots or []:
        m.paint(sp[:3], sp[3], hexc("#9a6a5a"), 0.03)
    for s in (-1, 1):
        x, y = s * head * 0.135, hy - head * 0.13
        m.ball((x, y, m.surface(x, y) - 0.004), (head * 0.058, head * 0.088, 0.016), hexc("#a83b58", 0.3), "head", 12)
    m.face((head * 0.50, hy + head * 0.16), head * 0.165, smile=None, mouth=(0, hy - head * 0.56, head * 0.20), cheeks=(head * 0.80, hy - head * 0.16, head * 0.25, BLUSH))
    for i in range(13):
        u = (i / 12 - 0.5) * 2
        x, y = u * head * 0.24, hy - head * 0.55 + u * u * head * 0.10
        m.ball((x, y, m.surface(x, y) + 0.002), 0.012, hexc("#a83b58", 0.3), "head", 8)
    return m


@model
def pig():
    return _pig("pig", (0.50, 0.46, 0.60), 0.66, 0.44, 1.02, 0.50, 0.26, "#ffa9bb", "#f58ba2", "#ff8aa2")


@model
def piglet():
    return _pig("piglet", (0.38, 0.35, 0.40), 0.50, 0.42, 0.88, 0.32, 0.20, "#ffbccb", "#f99bb0", "#ff97ac")


@model
def piglet_spot():
    return _pig("piglet_spot", (0.38, 0.35, 0.40), 0.50, 0.42, 0.88, 0.32, 0.20, "#ffc4c0", "#f7a59a", "#ff9c98",
                [(0.24, 0.72, -0.18, 0.17), (-0.30, 0.60, 0.02, 0.14), (0.22, 1.22, 0.36, 0.17)])


@model
def sheep():
    m = Model("sheep", 0.043)
    m.ao_k = 0.5
    wool, face = hexc("#fff8ec", 0.0), hexc("#f3cfae")
    m.bone("body", "root", (0, 0.72, 0))
    m.bone("head", "body", (0, 0.92, 0.42))
    m.ell((0, 0.74, -0.06), (0.46, 0.42, 0.54), wool, "body")
    ga = math.pi * (3 - math.sqrt(5))
    for i in range(58):
        y = 1 - 2 * (i + 0.5) / 58
        rr = math.sqrt(1 - y * y)
        p = np.array([math.cos(i * ga) * rr * 0.46, 0.74 + y * 0.42, math.sin(i * ga) * rr * 0.54 - 0.06])
        m.ell(p, (0.125,) * 3, wool, "body", 0.035)
    legs4(m, 0.24, 0.26, -0.32, 0.36, 0.105, face, hexc("#7a5a4c", 0.3), 0.09)
    m.ell((0, 1.06, 0.60), (0.33, 0.36, 0.33), face, "head", 0.06)
    m.ell((0, 0.94, 0.80), (0.20, 0.17, 0.17), hexc("#ffe2c6"), "head", 0.08)
    for i, (x, y, z, r) in enumerate([(0, 1.42, 0.52, .17), (-.17, 1.38, .50, .14), (.17, 1.38, .50, .14), (0, 1.36, .68, .13), (-.13, 1.35, .64, .11), (.13, 1.35, .64, .11), (0, 1.36, .36, .16), (-.2, 1.25, .38, .15), (.2, 1.25, .38, .15)]):
        m.ell((x, y, z), (r,) * 3, wool, "head", 0.035)
    for s, nm in ((-1, "earL"), (1, "earR")):
        m.bone(nm, "head", (s * 0.29, 1.16, 0.55))
        m.ell((s * 0.43, 1.10, 0.56), (0.17, 0.085, 0.06), face, nm, 0.04, rot(0, 0, s * -22))
        m.paint((s * 0.45, 1.10, 0.61), (0.12, 0.05, 0.05), BLUSH, 0.03)
    m.bone("tail", "body", (0, 0.84, -0.60))
    m.ell((0, 0.86, -0.68), (0.13, 0.13, 0.12), wool, "tail", 0.03)
    for s in (-1, 1):
        m.ball((s * 0.055, 0.99, m.surface(s * 0.055, 0.99) - 0.003), (0.02, 0.014, 0.012), hexc("#8a5a4e", .3), "head", 10)
    m.face((0.165, 1.10), 0.068, smile=(0, 0.885, 0.065), mouth=(0, 0.885, 0.06), cheeks=(0.24, 0.99, 0.09, BLUSH))
    return m


@model
def cow():
    m = Model("cow", 0.050)
    w, sp, pink = hexc("#fffaf2"), hexc("#7b5547"), hexc("#ffb9bd", 0.3)
    m.bone("body", "root", (0, 0.90, 0))
    m.bone("head", "body", (0, 1.15, 0.52))
    m.ell((0, 0.92, -0.08), (0.56, 0.50, 0.74), w, "body")
    m.ell((0, 0.94, 0.36), (0.45, 0.44, 0.40), w, "body", 0.12)
    legs4(m, 0.31, 0.40, -0.48, 0.48, 0.145, w, hexc("#6b4a40", 0.35), 0.13)
    m.ell((0, 1.42, 0.72), (0.42, 0.40, 0.38), w, "head", 0.12)
    m.ell((0, 1.21, 0.98), (0.31, 0.215, 0.22), pink, "head", 0.08)
    for s, nm in ((-1, "earL"), (1, "earR")):
        m.bone(nm, "head", (s * 0.37, 1.56, 0.64))
        m.ell((s * 0.53, 1.55, 0.64), (0.19, 0.115, 0.07), sp if s > 0 else w, nm, 0.05, rot(0, 0, s * -12))
        m.paint((s * 0.54, 1.55, 0.71), (0.13, 0.07, 0.06), hexc("#ffb9bd"), 0.03)
        m.cap((s * 0.19, 1.76, 0.66), (s * 0.24, 1.92, 0.68), 0.068, hexc("#f2dcae", 0.4), "head", 0.02, 0.038)
    m.ell((0, 1.80, 0.72), (0.13, 0.09, 0.10), sp, "head", 0.05)
    m.bone("tail", "body", (0, 1.12, -0.76))
    m.cap((0, 1.14, -0.78), (0, 0.74, -0.95), 0.042, w, "tail", 0.03)
    m.ell((0, 0.68, -0.97), (0.09, 0.13, 0.09), sp, "tail", 0.03)
    for p in [(0.42, 1.12, -0.25, 0.27), (-0.48, 0.92, 0.05, 0.25), (-0.25, 1.30, -0.50, 0.25), (0.40, 0.75, 0.30, 0.17), (0.15, 1.38, 0.05, 0.16)]:
        m.paint(p[:3], p[3], sp, 0.03)
    m.paint((0.27, 1.52, 0.98), (0.21, 0.25, 0.30), sp, 0.03)
    m.ell((0, 0.44, -0.30), (0.16, 0.11, 0.16), pink, "body", 0.06)
    for s in (-1, 1):
        x, y = s * 0.12, 1.27
        m.ball((x, y, m.surface(x, y) - 0.004), (0.033, 0.045, 0.016), hexc("#a14b58", .3), "head", 12)
    m.face((0.215, 1.49), 0.082, smile=(0, 1.115, 0.10), mouth=(0, 1.115, 0.085), cheeks=(0.33, 1.32, 0.10, BLUSH))
    return m


@model
def pony():
    m = Model("pony", 0.050)
    c, mane, hoof = hexc("#d99a63"), hexc("#fff0d2"), hexc("#8a5d43", 0.35)
    m.bone("body", "root", (0, 0.95, 0))
    m.bone("head", "body", (0, 1.25, 0.42))
    m.ell((0, 0.96, -0.08), (0.47, 0.44, 0.66), c, "body")
    m.cap((0, 1.08, 0.36), (0, 1.48, 0.58), 0.27, c, "head", 0.14, 0.24)
    legs4(m, 0.26, 0.36, -0.46, 0.52, 0.13, c, hoof, 0.12)
    m.ell((0, 1.66, 0.70), (0.36, 0.37, 0.36), c, "head", 0.10)
    m.ell((0, 1.50, 0.98), (0.235, 0.20, 0.23), hexc("#f3cfa4"), "head", 0.10)
    for s, nm in ((-1, "earL"), (1, "earR")):
        m.bone(nm, "head", (s * 0.19, 1.95, 0.62))
        m.ell((s * 0.21, 2.06, 0.62), (0.085, 0.17, 0.06), c, nm, 0.05, rot(0, 0, -s * 12))
        m.paint((s * 0.21, 2.06, 0.68), (0.05, 0.11, 0.05), hexc("#ffc1b0"), 0.03)
    for i in range(8):
        t = i / 7
        m.ell((0.03 * (-1) ** i, 2.06 - t * 0.86, 0.60 - 0.42 * math.sin(t * 1.9) - 0.02), (0.13, 0.15, 0.14), mane, "head", 0.045)
    for x, y, z, r in [(0, 2.02, 0.80, .13), (-.09, 1.95, .92, .10), (.08, 1.93, .94, .10), (0, 1.88, 1.00, .075)]:
        m.ell((x, y, z), (r, r, r * .8), mane, "head", 0.035)
    m.bone("tail", "body", (0, 1.16, -0.70))
    for i in range(6):
        t = i / 5
        m.ell((0, 1.18 - t * 0.66, -0.76 - 0.24 * math.sin(t * 2.4)), (0.12 + .03 * math.sin(t * 3), 0.15, 0.12), mane, "tail", 0.05)
    for s in (-1, 1):
        x, y = s * 0.09, 1.55
        m.ball((x, y, m.surface(x, y) - 0.004), (0.026, 0.034, 0.015), hexc("#9a6248", .3), "head", 12)
    m.face((0.215, 1.72), 0.078, smile=(0, 1.415, 0.085), mouth=(0, 1.42, 0.072), cheeks=(0.28, 1.56, 0.09, BLUSH))
    return m


def _bird(name, scale, body, wingc, beak, comb=False, duck=False, tail=0.12):
    m = Model(name, 0.029)
    c, wc, bk = hexc(body), hexc(wingc), hexc(beak, 0.4)
    m.bone("body", "root", (0, 0.34, 0))
    m.bone("head", "body", (0, 0.58, 0.14))
    m.ell((0, 0.36, -0.02), (0.29, 0.265, 0.33 if (duck or comb) else 0.29), c, "body")
    m.ell((0, 0.42 + tail, -0.30), (0.12, 0.13 + tail * .5, 0.13), c, "body", 0.12, rot(-35))
    for s, nm in ((-1, "legL"), (1, "legR")):
        m.bone(nm, "body", (s * 0.11, 0.17, 0))
        m.cap((s * 0.11, 0.17, 0), (s * 0.11, 0.05, 0.01), 0.026, bk, nm, 0.02)
        for a in (-0.055, 0, 0.055):
            m.cap((s * 0.11, 0.030, 0.0), (s * 0.11 + a, 0.026, 0.105 - abs(a)), 0.026, bk, nm, 0.03 if duck else 0.012)
    for s, nm in ((-1, "wingL"), (1, "wingR")):
        m.bone(nm, "body", (s * 0.25, 0.46, 0.02))
        m.ell((s * 0.285, 0.36, -0.05), (0.065, 0.15, 0.20), wc, nm, 0.02, rot(-18, 0, s * 8))
    hy = 0.74 if not duck else 0.80
    if duck:
        m.cap((0, 0.50, 0.13), (0, 0.72, 0.16), 0.15, c, "head", 0.12, 0.14)
    m.ell((0, hy, 0.17), (0.255, 0.245, 0.24), c, "head", 0.09)
    if duck:
        m.ell((0, hy - 0.055, 0.42), (0.125, 0.035, 0.12), bk, "head", 0.03, rot(6))
        m.ell((0, hy - 0.03, 0.39), (0.085, 0.045, 0.08), bk, "head", 0.03)
        m.bone("mouth", "head", (0, hy - 0.085, 0.36))
        m.ell((0, hy - 0.095, 0.40), (0.095, 0.024, 0.09), hexc("#e8791f", .4), "mouth", 0.012)
    else:
        m.ell((0, hy - 0.035, 0.42), (0.062, 0.045, 0.075), bk, "head", 0.02)
        m.bone("mouth", "head", (0, hy - 0.06, 0.38))
        m.ell((0, hy - 0.075, 0.405), (0.045, 0.026, 0.055), hexc("#e8791f", .4), "mouth", 0.01)
    if comb:
        red = hexc("#f04b4b", 0.3)
        for i, z in enumerate((0.27, 0.18, 0.08)):
            m.ell((0, hy + 0.25 + (0.02 if i == 1 else 0), z), (0.04, 0.085, 0.06), red, "head", 0.025)
        m.ell((0, hy - 0.16, 0.37), (0.045, 0.07, 0.035), red, "head", 0.02)
    else:
        for dx, dz in ((0, 0), (-.035, -.02), (.035, -.02)):
            m.cap((dx * .5, hy + 0.22, 0.15), (dx * 1.6, hy + 0.31, 0.12 + dz), 0.026, c, "head", 0.03, 0.013)
    if duck:
        m.paint((0, 0.24, 0.16), (0.24, 0.18, 0.28), hexc("#fffdf4"), 0.08)
    m.face((0.135, hy + 0.035), 0.044, smile=None, cheeks=(0.185, hy - 0.05, 0.055, BLUSH))
    return m


@model
def chick():
    return _bird("chick", 1, "#ffe071", "#ffd04a", "#ff9a3c", tail=0.05)


@model
def hen():
    return _bird("hen", 1, "#fff6ea", "#f0c9a0", "#ffa63d", comb=True, tail=0.17)


@model
def duck():
    return _bird("duck", 1, "#ffffff", "#e4eefb", "#ff9f33", duck=True, tail=0.10)


@model
def bunny():
    m = Model("bunny", 0.036)
    c, inner, wh = hexc("#cfc1e6"), hexc("#ffc2cf"), hexc("#fffafc")
    m.bone("body", "root", (0, 0.36, 0))
    m.bone("head", "body", (0, 0.60, 0.14))
    m.ell((0, 0.38, -0.05), (0.31, 0.32, 0.34), c, "body")
    for nm, sx, z in (("legFL", -1, 0.20), ("legFR", 1, 0.20)):
        m.bone(nm, "body", (0.13 * sx, 0.24, z))
        m.cap((0.13 * sx, 0.24, z), (0.13 * sx, 0.075, z + 0.05), 0.078, c, nm, 0.05)
        m.paint((0.13 * sx, 0.02, z + 0.08), (0.12, 0.09, 0.13), wh, 0.03)
    for nm, sx in (("legBL", -1), ("legBR", 1)):
        m.bone(nm, "body", (0.22 * sx, 0.26, -0.14))
        m.ell((0.25 * sx, 0.24, -0.12), (0.13, 0.18, 0.20), c, nm, 0.06)
        m.cap((0.25 * sx, 0.075, -0.12), (0.25 * sx, 0.075, 0.10), 0.076, wh, nm, 0.05)
    m.ell((0, 0.82, 0.20), (0.33, 0.30, 0.29), c, "head", 0.08)
    m.ell((0, 0.73, 0.40), (0.175, 0.12, 0.11), wh, "head", 0.07)
    for s, nm in ((-1, "earL"), (1, "earR")):
        m.bone(nm, "head", (s * 0.13, 1.06, 0.16))
        m.cap((s * 0.13, 1.08, 0.16), (s * 0.20, 1.44, 0.10), 0.088, c, nm, 0.05, 0.075)
        m.paint((s * 0.17, 1.27, 0.235), (0.045, 0.22, 0.09), inner, 0.03)
    m.bone("tail", "body", (0, 0.34, -0.37))
    m.ell((0, 0.34, -0.43), (0.12, 0.12, 0.11), wh, "tail", 0.03)
    m.paint((0, 0.30, 0.25), (0.20, 0.24, 0.16), wh, 0.05)
    m.ball((0, 0.80, m.surface(0, 0.80) - 0.002), (0.036, 0.026, 0.022), hexc("#ff7d95", .5), "head", 12)
    m.face((0.155, 0.88), 0.062, smile=(0, 0.705, 0.055), mouth=(0, 0.69, 0.045), cheeks=(0.235, 0.77, 0.075, BLUSH))
    return m


@model
def puppy():
    m = Model("puppy", 0.038)
    c, ear, wh = hexc("#f0b676"), hexc("#a9693f"), hexc("#fff8ee")
    m.bone("body", "root", (0, 0.50, 0))
    m.bone("head", "body", (0, 0.70, 0.30))
    m.ell((0, 0.50, -0.05), (0.32, 0.30, 0.42), c, "body")
    legs4(m, 0.18, 0.24, -0.28, 0.30, 0.098, c, wh, 0.12)
    m.ell((0, 0.94, 0.38), (0.38, 0.35, 0.34), c, "head", 0.08)
    m.ell((0, 0.82, 0.64), (0.205, 0.155, 0.17), wh, "head", 0.07)
    m.paint((0, 1.06, 0.70), (0.075, 0.24, 0.22), wh, 0.04)
    for s, nm in ((-1, "earL"), (1, "earR")):
        m.bone(nm, "head", (s * 0.29, 1.15, 0.32))
        m.ell((s * 0.415, 0.98, 0.35), (0.095, 0.235, 0.135), ear, nm, 0.03, rot(0, 0, s * 14))
    m.bone("tail", "body", (0, 0.62, -0.42))
    m.cap((0, 0.62, -0.43), (0, 0.88, -0.60), 0.062, c, "tail", 0.05, 0.045)
    m.paint((0, 0.92, -0.62), 0.11, wh, 0.03)
    m.paint((0, 0.36, 0.16), (0.24, 0.24, 0.30), wh, 0.06)
    m.paint((0.17, 1.00, 0.66), (0.14, 0.16, 0.16), ear, 0.03)
    m.ball((0, 0.905, m.surface(0, 0.905) - 0.006), (0.062, 0.045, 0.036), hexc("#4a2c30", .8), "head", 14)
    m.face((0.175, 1.00), 0.066, smile=(0, 0.765, 0.07), mouth=(0, 0.755, 0.06), cheeks=(0.27, 0.87, 0.08, BLUSH))
    return m


# =========================================================================== objetos

@model
def apple():
    m = Model("apple", 0.022)
    for a in range(5):
        t = a * 2 * math.pi / 5
        m.ell((math.cos(t) * 0.075, 0.2, math.sin(t) * 0.075), (0.15, 0.18, 0.15), hexc("#f2413f", 0.6), "root", 0.05)
    m.cap((0, 0.35, 0), (0.03, 0.46, 0), 0.02, hexc("#7a4a2c"), k=0.01)
    m.ell((0.10, 0.44, 0), (0.09, 0.03, 0.05), hexc("#6cc24a", .3), k=0.01, R=rot(0, 0, 20))
    m.paint((-0.12, 0.30, 0.15), (0.06, 0.08, 0.08), hexc("#ff8a7a", .8), 0.04)
    return m


@model
def carrot():
    m = Model("carrot", 0.022)
    m.cap((0, 0.14, -0.18), (0, 0.12, 0.26), 0.14, hexc("#ff8a2b", 0.35), rb=0.045)
    for z in (-0.1, 0.02, 0.13):
        m.tor((0, 0.135 - z * .04, z), 0.115 - (z + .1) * .2, 0.014, hexc("#f2751a"), k=0.02, R=rot(90))
    for a in (-35, 0, 35):
        R = rot(0, a, 0)
        d = R @ np.array([0, 0.25, -1.0])
        m.cap((0, 0.15, -0.26), np.array([0, 0.15, -0.26]) + d * 0.22, 0.035, hexc("#5fbf45"), k=0.02, rb=0.05)
    return m


@model
def corn():
    m = Model("corn", 0.022)
    m.ell((0, 0.15, 0.02), (0.125, 0.125, 0.30), hexc("#ffd23b", .4))
    for i in range(8):
        for j in range(9):
            a = (i + (j % 2) * .5) * math.pi / 4
            z = -0.2 + j * 0.055
            r = 0.125 * math.sqrt(max(0, 1 - ((z) / 0.30) ** 2))
            m.ell((math.cos(a) * r, 0.15 + math.sin(a) * r, z + .02), (0.035,) * 3, hexc("#ffdc55", .5), k=0.012)
    for a in (200, 340, 90):
        t = math.radians(a)
        m.ell((math.cos(t) * .09, 0.15 + math.sin(t) * .09, -0.20), (0.075, 0.075, 0.20), hexc("#7ccc50"), k=0.02)
    return m


@model
def tree():
    m = Model("tree", 0.075)
    g1, g2 = hexc("#7fd257"), hexc("#69c04b")
    m.bone("crown", "root", (0, 1.5, 0))
    m.cap((0, 0.05, 0), (0, 1.7, 0), 0.30, hexc("#a8714a"), k=0.1, rb=0.21)
    for a in (0, 120, 240):
        t = math.radians(a)
        m.cap((0, 0.2, 0), (math.cos(t) * .42, 0.04, math.sin(t) * .42), 0.14, hexc("#a8714a"), k=0.15, rb=0.08)
    m.ell((0, 2.55, 0), (1.15, 1.0, 1.15), g1, "crown", 0.1)
    rng = np.random.default_rng(3)
    for i in range(24):
        y = 1 - 2 * (i + .5) / 24
        rr, a = math.sqrt(1 - y * y), i * 2.39996
        s = 0.36 + rng.random() * .12
        m.ell((math.cos(a) * rr * 1.05, 2.6 + y * .92, math.sin(a) * rr * 1.05), (s, s * .92, s), g1 if i % 3 else g2, "crown", 0.10)
    return m


def _lite(name, base, spacing):
    """Versión ligera de otro modelo, para repetirlo cientos de veces en el paisaje."""
    def fn():
        m = MODELS[base]()
        m.name, m.h, m.hard = name, spacing, []
        m.bones = m.bones[:1]
        for p in m.prims:
            p["bone"] = "root"
        return m
    MODELS[name] = fn


@model
def bush():
    m = Model("bush", 0.10)
    for x, y, z, r in [(0, .3, 0, .42), (.38, .22, .05, .30), (-.38, .22, .02, .32), (.12, .26, .30, .28), (-.15, .25, -.28, .3), (.05, .55, 0, .26)]:
        m.ell((x, y, z), (r, r * .9, r), hexc("#74c850"), k=0.09)
    return m


@model
def flower():
    m = Model("flower", 0.020)
    m.bone("top", "root", (0, 0.30, 0))
    m.cap((0, 0, 0), (0, 0.32, 0), 0.022, hexc("#5fb544"), k=0.01)
    m.ell((0.07, 0.10, 0), (0.075, 0.018, 0.035), hexc("#6cc24a"), k=0.01, R=rot(0, 0, 25))
    for i in range(6):
        t = i * math.pi / 3
        m.ell((math.cos(t) * .088, 0.345, math.sin(t) * .088), (0.072, 0.03, 0.058), hexc("#ffffff"), "top", 0.012, rot(0, -math.degrees(t), 14))
    m.ell((0, 0.365, 0), (0.055, 0.038, 0.055), hexc("#ffcf33", .3), "top", 0.0)
    return m


@model
def tuft():
    m = Model("tuft", 0.055)
    for i, (x, z, h, l) in enumerate([(0, 0, .30, 0), (.06, .02, .22, .08), (-.06, .01, .24, -.08), (.02, -.05, .2, .03)]):
        m.cap((x, 0, z), (x + l, h, z), 0.045, hexc("#86d65c"), k=0.03, rb=0.014)
    return m


@model
def rock():
    m = Model("rock", 0.07)
    m.ell((0, .14, 0), (.34, .24, .28), hexc("#c9c4d4", .1))
    m.ell((.22, .1, .1), (.2, .16, .18), hexc("#b9b3c6", .1), k=.08)
    return m


@model
def cloud():
    m = Model("cloud", 0.16)
    for x, y, z, r in [(0, 0, 0, 1.15), (1.2, -.15, .1, .85), (-1.25, -.2, 0, .9), (.5, .5, -.1, .8), (-.6, .4, .1, .75), (2.0, -.35, 0, .5), (-2.05, -.4, 0, .5)]:
        m.ell((x, y, z), (r, r * .8, r * .8), hexc("#ffffff", 0), k=0.3)
    return m


@model
def fence():
    """Un tramo de valla: poste redondo + dos travesaños hasta el siguiente (largo 1.6, eje X)."""
    m = Model("fence", 0.075)
    w, w2 = hexc("#fff3e0"), hexc("#f6dfc0")
    m.cap((0, 0, 0), (0, 0.92, 0), 0.125, w, k=0)
    m.ell((0, 1.0, 0), (0.16, 0.12, 0.16), hexc("#ff9fb2", .3), k=0.03)
    for y in (0.36, 0.70):
        m.box((0.8, y, 0), (0.80, 0.085, 0.05), w2, k=0.02, rnd=0.045)
    return m


@model
def house():
    """Casita: paredes, suelo de paja, y tejado con su propio hueso para abrirlo."""
    m = Model("house", 0.10)
    m.rigid = True
    wall, trim, roof = hexc("#ffd9a8"), hexc("#ffffff"), hexc("#ff7d7d", .25)
    m.bone("roof", "root", (0, 1.75, -1.35))
    m.box((0, 0.85, -1.3), (1.75, 0.85, 0.09), wall)
    for s in (-1, 1):
        m.box((s * 1.68, 0.85, 0), (0.09, 0.85, 1.35), wall)
        m.box((s * 1.30, 0.85, 1.3), (0.46, 0.85, 0.09), wall)
        m.box((s * 0.86, 0.75, 1.36), (0.09, 0.78, 0.10), trim, rnd=.04)
        m.box((s * 1.75, 0.95, 1.36), (0.09, 0.90, 0.10), trim, rnd=.04)
    m.box((0, 1.56, 1.3), (1.6, 0.18, 0.09), wall)
    m.box((0, 1.52, 1.37), (0.95, 0.09, 0.10), trim, rnd=.04)
    m.box((0, 0.04, 0), (1.66, 0.06, 1.3), hexc("#ffdf85"), rnd=.03)
    for s in (-1, 1):
        m.box((s * 0.98, 2.13, 0), (1.22, 0.11, 1.62), roof, "roof", 0.05, .09, rot(0, 0, -s * 34))
        for i in range(5):
            m.ell((s * 1.96, 1.50, -1.3 + i * .65), (.17, .17, .33), hexc("#ff9a94", .25), "roof", .05)
    m.cap((0, 2.79, -1.62), (0, 2.79, 1.62), 0.14, hexc("#ff9a94", .25), "roof", 0.03)
    for s in (-1, 1):
        m.ell((s * .085, 2.23, 1.50), (.12, .12, .07), hexc("#ff5d86", .5), "roof", .03)
    m.ell((0, 2.12, 1.50), (.11, .14, .07), hexc("#ff5d86", .5), "roof", .06)
    m.box((0, 2.18, 1.42), (0.42, 0.36, 0.06), trim, "roof", 0, .06)
    return m


def _hut(name, w, d, h, door, wall, trim, roof, inside="#c98f63", arch=True, spacing=0.115):
    """Casita: bloque redondeado vaciado por dentro, puerta en arco y tejado con hueso (se abre)."""
    m = Model(name, spacing)
    m.rigid = True
    ww, tt, rr = hexc(wall), hexc(trim), hexc(roof, .22)
    m.bone("roof", "root", (0, h, -d))
    m.bone("floor", "root", (0, 0, 0))
    m.box((0, 0, 0), (w - .10, .10, d - .05), hexc("#ffdf8c"), "floor", 0, .04)
    dh = h * 0.86
    m.box((0, h / 2, 0), (w, h / 2, d), ww, rnd=.14)
    def frame(hw, col, z0, dz, grow):
        m.box((0, (dh - hw) / 2, z0), (hw + grow, (dh - hw) / 2 + .02, dz), col, rnd=.05)
        m.cyl((0, dh - hw, z0), hw + grow, dz, col, rnd=.05, R=rot(90))
    frame(door, tt, d - .02, .13, .15)
    ins = hexc(inside)
    m.cut("box", ins, c=np.array([0, h / 2, 0]), r=np.array([w - .19, h / 2 + .30, d - .19]), rnd=.08)
    m.cut("box", ins, c=np.array([0, (dh - door) / 2 - .2, d]), r=np.array([door, (dh - door) / 2 + .2, .5]), rnd=.03)
    m.cut("cyl", ins, c=np.array([0, dh - door, d]), ra=door, rb=.5, rnd=.03, R=rot(90))
    # tejado a dos aguas
    a = 33
    L = (w + .30) / math.cos(math.radians(a))
    ry = h + (w + .30) * math.tan(math.radians(a))
    for s in (-1, 1):
        c = np.array([s * (w + .30) / 2, (h + ry) / 2 - .02, 0])
        m.box(c, (L / 2 + .06, .12, d + .26), rr, "roof", .05, .10, rot(0, 0, -s * a))
    m.cap((0, ry + .02, -d - .24), (0, ry + .02, d + .24), .13, tt, "roof", .03)
    gy = h + (ry - h) * .34
    m.box((0, h + (ry - h) * .30, d - .10), (w * .66, (ry - h) * .30 + .14, .10), ww, "roof", .04, .07)
    m.box((0, h + (ry - h) * .62, d - .10), (w * .28, (ry - h) * .22, .09), ww, "roof", .04, .07)
    return m, gy, d + .02, ry


@model
def home_cow():
    m, gy, z, ry = _hut("home_cow", 1.70, 1.72, 2.30, 1.02, "#bfe8cf", "#ffffff", "#fff7ec")
    for i, (x, zz, r) in enumerate([(-1.2, .9, .42), (-.7, -.5, .5), (-1.5, -1.3, .38), (.8, .5, .52), (1.5, -.6, .40), (.6, -1.4, .36), (1.35, 1.45, .34)]):
        y = 2.30 + (2.0 - abs(x)) * math.tan(math.radians(33))
        m.paint((x, y, zz), (r, .5, r), hexc("#8a5f4e", .22), .05)
    m.ell((0, gy, z), (.34, .23, .09), hexc("#ffb9bd", .4), "roof", .02)
    for s in (-1, 1):
        m.ball((s * .13, gy + .01, z + .09), (.05, .075, .03), hexc("#a14b58", .3), "roof", 12)
    return m


@model
def home_pony():
    m, gy, z, ry = _hut("home_pony", 1.58, 1.65, 2.42, 0.96, "#d9c7fa", "#fff6ea", "#8d74e0")
    for i in range(5):
        t = math.radians(90 + i * 72)
        m.cap((0, gy + .04, z), (math.cos(t) * .30, gy + .04 + math.sin(t) * .30, z), .14, hexc("#ffd23f", .6), "roof", .08, .04)
    for s in (-1, 1):
        for zz in (-1.1, 0, 1.1):
            x = s * 1.0
            m.paint((x, 2.42 + (1.88 - 1.0) * math.tan(math.radians(33)) + .1, zz), .17, hexc("#ffe27a", .4), .03)
    return m


@model
def home_sheep():
    m, gy, z, ry = _hut("home_sheep", 1.38, 1.32, 1.85, 0.84, "#ffd9c2", "#ffffff", "#fffaf0")
    for i in range(6):
        for j in range(5):
            x = -1.5 + i * .6
            y = 1.85 + (1.68 - abs(x)) * math.tan(math.radians(33)) + .02
            m.ell((x, y, -1.35 + j * .67), (.35, .27, .38), hexc("#fffaf0", 0), "roof", .05)
    m.ell((0, gy, z), (.20, .20, .10), hexc("#ff9fb5", .5), "roof", .02)
    m.ell((0, gy - .02, z + .05), (.10, .10, .09), hexc("#ffffff", .5), "roof", 0)
    return m


@model
def home_hen():
    m, gy, z, ry = _hut("home_hen", 1.28, 1.18, 1.42, 0.60, "#ff9b85", "#fff6ea", "#ffd35c", spacing=.090)
    m.ell((0, gy + .02, z), (.17, .23, .11), hexc("#fffaf0", .5), "roof", .02)
    for s in (-1, 1):
        for j in range(5):
            m.cap((s * .1, ry - .02, -1.25 + j * .62), (s * 1.55, 1.43, -1.25 + j * .62), .07, hexc("#eeb63c", .2), "roof", .05)
    m.box((0, .05, 1.42), (.46, .05, .30), hexc("#e2a765"), rnd=.04)
    return m


@model
def home_duck():
    m, gy, z, ry = _hut("home_duck", 1.0, 1.0, 1.32, 0.56, "#8fd3f7", "#ffffff", "#3f8fe0", spacing=.082)
    for x, w_ in ((0, .10), (-.15, .07), (.15, .07)):
        m.ell((x, gy - .03 * (x != 0), z), (w_, .17 if x == 0 else .12, .08), hexc("#ff9f33", .4), "roof", .05)
    for x, y in ((-.72, .28), (.74, .34)):
        for i in range(3):
            m.ell((x + (i - 1) * .13, y, 1.02), (.09, .07, .05), hexc("#ffffff", .3), k=.03)
    return m


@model
def home_puppy():
    m, gy, z, ry = _hut("home_puppy", 1.02, 1.05, 1.50, 0.62, "#ffcf8a", "#fff6ea", "#f2675f", spacing=.082)
    m.cap((-.17, gy, z), (.17, gy, z), .065, hexc("#ffffff", .4), "roof", .02)
    for sx in (-1, 1):
        for sy in (-1, 1):
            m.ell((sx * .20, gy + sy * .065, z), (.085, .085, .075), hexc("#ffffff", .4), "roof", .02)
    return m


@model
def home_bunny():
    """Madriguera: montículo de hierba con puerta redonda; la tapa se levanta."""
    m = Model("home_bunny", 0.09)
    m.rigid = True
    g, ins = hexc("#7fd257"), hexc("#a5714b")
    m.bone("roof", "root", (0, .95, -1.05))
    m.ell((0, .10, 0), (1.32, 1.05, 1.22), g)
    m.box((0, -.60, 0), (1.6, .62, 1.6), g, rnd=.05)
    m.tor((0, .58, 1.06), .62, .13, hexc("#fff3e0"), k=.03, R=rot(80))
    m.cut("ell", ins, c=np.array([0, .12, 0]), r=np.array([1.12, 1.6, 1.02]))
    m.cut("cyl", ins, c=np.array([0, .58, 1.0]), ra=.56, rb=.6, rnd=.05, R=rot(90))
    m.cut("box", g, c=np.array([0, 1.95, 0]), r=np.array([2, 1.0, 2]), rnd=.02)
    m.cut("box", ins, c=np.array([0, -.62, 0]), r=np.array([2, .60, 2]), rnd=.02)
    m.bone("floor", "root", (0, 0, 0))
    m.cyl((0, .0, 0), 1.12, .10, hexc("#ffe39a"), "floor", 0, .04)
    m.ell((0, .90, -.02), (1.24, .46, 1.14), hexc("#8edb64"), "roof", 0)
    for x, zz, r in ((-.55, .3, .26), (.5, -.35, .30), (.15, .5, .22), (-.3, -.5, .25)):
        m.ell((x, 1.24, zz), (r, r * .7, r), hexc("#74c850"), "roof", .10)
    for s in (-1, 1):       # orejitas de conejo sobre la puerta
        m.cap((s * .16, 1.25, .72), (s * .26, 1.78, .62), .13, hexc("#cfc1e6"), "roof", .04, .10)
        m.ell((s * .215, 1.52, .79), (.055, .22, .05), hexc("#ffc2cf"), "roof", .01)
    return m


@model
def barn():
    """Granero sorpresa: dos puertas con hueso (doorL, doorR) para el cucú."""
    m = Model("barn", 0.12)
    m.rigid = True
    red, wh = hexc("#f2675f"), hexc("#fff6ea")
    m.bone("doorL", "root", (-1.0, 1.0, 1.95))
    m.bone("doorR", "root", (1.0, 1.0, 1.95))
    m.box((0, 1.4, 0), (2.2, 1.4, 1.8), red, rnd=.12)
    for s in (-1, 1):
        m.box((s * 1.30, 3.12, 0), (1.10, .16, 2.05), hexc("#7f8fb8", .2), k=.05, rnd=.13, R=rot(0, 0, -s * 58))
        m.box((s * 0.52, 3.95, 0), (0.80, .16, 2.05), hexc("#7f8fb8", .2), k=.05, rnd=.13, R=rot(0, 0, -s * 24))
    m.box((0, 3.2, 0), (1.35, .85, 1.75), red, k=.1, rnd=.12)
    m.box((0, 1.02, 1.82), (1.08, 1.10, .08), hexc("#5b3530"), rnd=.05)
    for s, nm in ((-1, "doorL"), (1, "doorR")):
        m.box((s * .50, 1.0, 1.95), (.48, 1.0, .08), hexc("#ffb36b"), nm, 0, .05)
        for y in (.16, 1.0, 1.84):
            m.box((s * .50, y, 2.03), (.46, .08, .05), wh, nm, 0, .04)
    m.box((0, 2.2, 1.90), (1.25, .10, .10), wh, rnd=.05)
    for s in (-1, 1):
        m.box((s * 1.17, 1.05, 1.90), (.10, 1.10, .10), wh, rnd=.05)
    m.cyl((0, 3.15, 1.80), .42, .10, wh, R=rot(90))
    m.cyl((0, 3.15, 1.84), .30, .10, hexc("#ffe28a", .3), R=rot(90))
    return m


@model
def slide():
    """Tobogán: escalera detrás (-Z), rampa hacia la cámara (+Z)."""
    m = Model("slide", 0.075)
    y, b, r = hexc("#ffd44d", .3), hexc("#5fb8ff", .5), hexc("#ff7f8f", .3)
    n = 22
    pts = []
    for i in range(n + 1):
        t = i / n
        e = t * t * (3 - 2 * t)
        pts.append(np.array([0, 1.95 - 1.72 * (0.55 * e + 0.45 * t), -1.35 + t * 3.75]))
    for p, q in zip(pts, pts[1:]):
        for x in (-.40, -.20, 0, .20, .40):
            m.cap(p + [x, 0, 0], q + [x, 0, 0], .13, b, k=.08)
        for s in (-1, 1):
            m.cap(p + [s * .56, .17, 0], q + [s * .56, .17, 0], .095, y, k=.03)
    m.box((0, 1.90, -1.65), (.62, .08, .42), y, rnd=.06)
    for s in (-1, 1):
        m.cap((s * .52, 0, -1.40), (s * .52, 1.85, -1.40), .085, r, k=.02)
        m.cap((s * .50, 0, -2.75), (s * .50, 1.98, -2.02), .085, r, k=.02)
        m.cap((s * .52, 1.95, -2.02), (s * .52, 2.62, -1.95), .075, r, k=.03)
        m.cap((s * .52, 2.62, -1.95), (s * .52, 2.55, -1.35), .075, r, k=.03)
        m.cap((s * .52, 2.55, -1.35), (s * .55, 2.10, -1.15), .075, r, k=.03)
    for i in range(6):
        t = (i + .6) / 6.4
        m.cap((-.5, t * 1.98, -2.75 + t * .73), (.5, t * 1.98, -2.75 + t * .73), .062, y, k=.02)
    return m


@model
def trampoline():
    m = Model("trampoline", 0.062)
    m.bone("mat", "root", (0, .42, 0))
    m.tor((0, .42, 0), 1.25, .15, hexc("#ff8fb0", .4))
    for i in range(12):
        t = i * math.pi / 6
        m.tor((math.cos(t) * 1.25, .42, math.sin(t) * 1.25), .15, .035, hexc("#fff3a8", .3), k=.02, R=rot(0, -math.degrees(t), 0) @ rot(90))
    for i in range(6):
        t = i * math.pi / 3
        m.cap((math.cos(t) * 1.22, .05, math.sin(t) * 1.22), (math.cos(t) * 1.22, .4, math.sin(t) * 1.22), .085, hexc("#8f7be0", .3), k=.03)
    m.cyl((0, .42, 0), 1.18, .045, hexc("#6f63c9", .2), "mat", 0, .03)
    for i in range(5):
        t = i * 2 * math.pi / 5 + math.pi / 2
        m.paint((math.cos(t) * .28, .47, math.sin(t) * .28), (.24, .1, .24), hexc("#ffe066", .3), .03)
    m.paint((0, .47, 0), (.34, .1, .34), hexc("#ffe066", .3), .03)
    return m


@model
def tractor():
    m = Model("tractor", 0.062)
    red, yel, blk = hexc("#ff6b5e", .45), hexc("#ffd34d", .4), hexc("#4c4a5c", .2)
    m.box((0, .82, .55), (.42, .32, .72), red, rnd=.16)
    m.box((0, .75, -.45), (.52, .28, .50), red, k=.08, rnd=.14)
    m.box((0, 1.12, -.78), (.40, .30, .10), yel, k=.03, rnd=.09)
    m.box((0, 2.12, -.42), (.62, .09, .62), yel, rnd=.08)
    for sx in (-1, 1):
        for z in (-.92, .06):
            m.cap((sx * .5, .95, z), (sx * .52, 2.08, z), .05, hexc("#fff6ea"), k=.02)
        m.ell((sx * .24, .92, 1.26), (.11, .11, .07), hexc("#fff7c4", .9), k=.02)
        m.ell((sx * .58, 1.02, -.52), (.17, .15, .56), yel, k=.03)
    m.box((0, .62, 1.25), (.30, .07, .08), hexc("#fff6ea"), k=.02, rnd=.05)
    m.cap((.24, 1.1, .65), (.24, 1.6, .65), .07, blk, k=.03)
    m.ell((.24, 1.63, .65), (.10, .06, .10), blk, k=.02)
    m.tor((0, 1.30, .02), .19, .035, blk, k=0, R=rot(-55))
    for nm, x, y, z, R_, w in (("wheelBL", -.66, .58, -.52, .56, .19), ("wheelBR", .66, .58, -.52, .56, .19), ("wheelFL", -.54, .36, .72, .35, .14), ("wheelFR", .54, .36, .72, .35, .14)):
        m.bone(nm, "root", (x, y, z))
        Rz = rot(0, 0, 90)
        m.cyl((x, y, z), R_, w, blk, nm, 0, .09, Rz)
        for i in range(10):
            t = i * math.pi / 5
            m.box((x, y + math.cos(t) * R_, z + math.sin(t) * R_), (w * .9, .06, .06), blk, nm, .02, .04, rot(math.degrees(t)))
        m.cyl((x * 1.02, y, z), R_ * .52, w + .02, yel, nm, 0, .05, Rz)
        m.cyl((x * 1.03, y, z), R_ * .17, w + .05, red, nm, 0, .03, Rz)
        for i in range(4):
            t = i * math.pi / 2
            s = 1 if x > 0 else -1
            m.ell((x + s * (w + .03), y + math.cos(t) * R_ * .33, z + math.sin(t) * R_ * .33), (.03, .045, .045), hexc("#fff6ea"), nm, .01)
    return m


@model
def cart():
    m = Model("cart", 0.055)
    w, d = hexc("#8fd0ff", .35), hexc("#4c4a5c", .2)
    m.box((0, .52, 0), (.62, .08, .85), w, rnd=.06)
    for s in (-1, 1):
        m.box((s * .62, .74, 0), (.07, .26, .88), w, k=.02, rnd=.06)
        m.box((0, .74, s * .85), (.62, .26, .07), w, k=.02, rnd=.06)
    m.box((0, .62, 0), (.52, .10, .74), hexc("#ffe08a"), rnd=.08)
    m.cap((0, .45, .85), (0, .5, 1.35), .05, d, k=.02)
    for nm, x in (("wheelBL", -.72), ("wheelBR", .72)):
        m.bone(nm, "root", (x, .36, 0))
        m.cyl((x, .36, 0), .36, .12, d, nm, 0, .08, rot(0, 0, 90))
        m.cyl((x * 1.02, .36, 0), .19, .14, hexc("#ffd34d", .4), nm, 0, .05, rot(0, 0, 90))
        for i in range(3):
            t = i * 2 * math.pi / 3
            m.ell((x * 1.22, .36 + math.cos(t) * .11, math.sin(t) * .11), (.03, .04, .04), hexc("#fff6ea"), nm, .01)
    return m


@model
def gift():
    m = Model("gift", 0.045)
    m.rigid = True
    m.bone("lid", "root", (0, .72, -.40))
    m.box((0, .36, 0), (.42, .36, .42), hexc("#8fd0ff", .35), rnd=.08)
    m.box((0, .36, 0), (.10, .365, .435), hexc("#ff6f91", .5), rnd=.03)
    m.box((0, .36, 0), (.435, .365, .10), hexc("#ff6f91", .5), rnd=.03)
    m.box((0, .78, 0), (.48, .11, .48), hexc("#a5dcff", .35), "lid", 0, .07)
    m.box((0, .78, 0), (.10, .12, .49), hexc("#ff6f91", .5), "lid", 0, .03)
    m.box((0, .78, 0), (.49, .12, .10), hexc("#ff6f91", .5), "lid", 0, .03)
    for s in (-1, 1):
        m.tor((s * .17, 1.02, 0), .13, .055, hexc("#ff6f91", .5), "lid", .03, rot(90, 0, 0) @ rot(0, 0, 0))
    m.ell((0, .96, 0), (.08, .08, .08), hexc("#ff4f7b", .5), "lid", .03)
    return m


@model
def balloon():
    m = Model("balloon", 0.045)
    m.ell((0, .62, 0), (.44, .52, .44), hexc("#ffffff", .9))
    m.ell((0, .10, 0), (.07, .06, .07), hexc("#ffffff", .6), k=.06)
    return m


@model
def haybale():
    m = Model("haybale", 0.05)
    m.cyl((0, .55, 0), .55, .48, hexc("#ffd977"), rnd=.10, R=rot(0, 0, 90))
    for s in (-1, 1):
        for r in (.14, .27, .40):
            m.tor((s * .47, .55, 0), r, .028, hexc("#eebb55"), k=.03, R=rot(0, 0, 90))
        m.tor((s * .22, .55, 0), .55, .03, hexc("#ff9aa8"), k=.01, R=rot(0, 0, 90))
    return m


@model
def basket_nest():
    m = Model("basket_nest", 0.07)
    for i, r in enumerate((.60, .68, .72)):
        m.tor((0, .10 + i * .11, 0), r, .10, hexc("#f0c46a" if i % 2 else "#e6b257"), k=.04)
    m.cyl((0, .10, 0), .60, .08, hexc("#ffe39a"), k=.05, rnd=.05)
    return m


@model
def lily():
    m = Model("lily", 0.03)
    m.cyl((0, .02, 0), .34, .035, hexc("#63c26a", .3), rnd=.03)
    for i in range(6):
        t = i * math.pi / 3
        m.ell((math.cos(t) * .10, .11, math.sin(t) * .10), (.075, .10, .05), hexc("#ffc4dc", .2), k=.02, R=rot(0, 90 - math.degrees(t), 0) @ rot(25))
    m.ell((0, .11, 0), (.06, .06, .06), hexc("#ffe066"), k=.01)
    return m


@model
def star():
    m = Model("star", 0.030)
    for i in range(5):
        t = math.radians(90 + i * 72)
        m.cap((0, 0, 0), (math.cos(t) * .34, math.sin(t) * .34, 0), .17, hexc("#ffd23f", .6), k=.12, rb=.055)
    return m


@model
def heart():
    m = Model("heart", 0.030)
    for s in (-1, 1):
        m.cap((s * .155, .12, 0), (0, -.20, 0), .175, hexc("#ff5c86", .6), k=.05, rb=.05)
    return m


@model
def note():
    m = Model("note", 0.026)
    c = hexc("#ffffff", .5)
    for x in (-.17, .19):
        m.ell((x - .08, -.20 + (x > 0) * .05, 0), (.13, .095, .085), c, k=.03, R=rot(0, 0, 22))
        m.cap((x + .02, -.18, 0), (x + .02, .28 + (x > 0) * .05, 0), .038, c, k=.03)
    m.cap((-.15, .27, 0), (.21, .32, 0), .062, c, k=.03)
    return m


_lite("tree_far", "tree", 0.17)
_lite("flower_far", "flower", 0.040)


# --- accesorios de regalo (origen: coronilla)

@model
def hat_party():
    m = Model("hat_party", 0.018)
    m.cap((0, 0, 0), (0, .34, 0), .17, hexc("#6fc3ff", .4), rb=.03)
    for i, (y, c) in enumerate(((.07, "#ffd34d"), (.18, "#ff7f9f"))):
        m.tor((0, y, 0), .155 - y * .42, .022, hexc(c, .4), k=.01)
    m.ell((0, .39, 0), (.062,) * 3, hexc("#ffffff"), k=.02)
    return m


@model
def hat_crown():
    m = Model("hat_crown", 0.018)
    g = hexc("#ffcb33", .9)
    m.tor((0, .04, 0), .18, .036, g)
    for i in range(6):
        t = i * math.pi / 3
        p = np.array([math.cos(t) * .18, .04, math.sin(t) * .18])
        m.cap(p, p * [1.12, 1, 1.12] + [0, .14, 0], .045, g, k=.04, rb=.022)
        m.ell(p * [1.14, 1, 1.14] + [0, .165, 0], (.032,) * 3, hexc(("#ff5c86", "#5fb8ff")[i % 2], .9), k=.005)
    return m


@model
def hat_flower():
    m = Model("hat_flower", 0.018)
    m.tor((0, .02, 0), .20, .025, hexc("#6cc24a"))
    for i, c in enumerate(("#ff8fb0", "#ffffff", "#ffd34d", "#b79cf5", "#ff8fb0", "#ffffff", "#8fd0ff")):
        t = i * 2 * math.pi / 7
        p = np.array([math.cos(t) * .205, .05, math.sin(t) * .205])
        for j in range(5):
            u = j * 2 * math.pi / 5
            m.ell(p + [math.cos(u) * .038, .012, math.sin(u) * .038], (.03, .02, .03), hexc(c), k=.008)
        m.ell(p + [0, .028, 0], (.022,) * 3, hexc("#ffb52e"), k=.003)
    return m


@model
def hat_bow():
    m = Model("hat_bow", 0.018)
    c = hexc("#ff4f86", .5)
    for s in (-1, 1):
        m.cap((0, .05, 0), (s * .17, .08, 0), .035, c, k=.04, rb=.095)
    m.ell((0, .05, .03), (.055, .06, .06), hexc("#ff7fa8", .5), k=.02)
    return m


@model
def hat_top():
    m = Model("hat_top", 0.018)
    m.cyl((0, .015, 0), .24, .022, hexc("#5a4a8c", .3), rnd=.02)
    m.cyl((0, .15, 0), .155, .14, hexc("#5a4a8c", .3), k=.02, rnd=.035)
    m.tor((0, .06, 0), .152, .025, hexc("#ffd34d", .5), k=.01)
    return m


# --- Navidad

@model
def xmas_tree():
    """Abeto grande con bolas, nieve en las puntas y estrella (hueso star)."""
    m = Model("xmas_tree", 0.11)
    m.ao_k = 0.7
    g, sn = hexc("#3fae5c"), hexc("#f4fbff", .1)
    m.bone("crown", "root", (0, 1.0, 0))
    m.bone("star", "crown", (0, 6.05, 0))
    m.cap((0, 0, 0), (0, 1.2, 0), .34, hexc("#a8714a"), k=.05)
    m.cyl((0, .28, 0), .62, .30, hexc("#ff6b6b", .3), rnd=.08)
    m.tor((0, .55, 0), .62, .07, hexc("#ffd34d", .6), k=.02)
    pal = ["#ff5c6c", "#ffd23f", "#55b4ff", "#ff9ac0", "#b18cf5", "#ffffff"]
    q = 0
    for i, (y, r, h) in enumerate(((1.15, 2.05, 1.9), (2.35, 1.65, 1.7), (3.45, 1.22, 1.5), (4.45, .80, 1.35))):
        n = 11 - i * 2
        m.cap((0, y + .28, 0), (0, y + h, 0), r * .62, g, "crown", .15, .10)
        for j in range(n):
            t = 2 * math.pi * (j + (i % 2) * .5) / n
            c, sn_ = math.cos(t), math.sin(t)
            tip = np.array([c * r, y, sn_ * r])
            m.cap((c * r * .35, y + h * .42, sn_ * r * .35), tip, r * .20, g, "crown", .12, r * .135)
            m.paint(tip + [0, .10, 0], (r * .26, r * .20, r * .26), sn, .05)
            if j % 2 == i % 2:
                m.ell(tip + [c * .02, -.20, sn_ * .02], (.155, .165, .155), hexc(pal[q % 6], .9), "crown", 0)
                q += 1
    for i in range(5):
        t = math.radians(90 + i * 72)
        for zz in (0,):
            m.cap((0, 6.12, 0), (math.cos(t) * .46, 6.12 + math.sin(t) * .46, 0), .21, hexc("#ffd23f", .8), "star", .12, .06)
    return m


@model
def snowman():
    m = Model("snowman", 0.062)
    w = hexc("#f6fbff", .15)
    m.bone("body", "root", (0, .1, 0))
    m.bone("head", "body", (0, 1.62, 0))
    m.bone("hat", "head", (0, 2.40, 0))
    m.bone("armL", "body", (-.52, 1.22, 0))
    m.bone("armR", "body", (.52, 1.22, 0))
    m.ell((0, .56, 0), (.78, .66, .74), w, "body")
    m.ell((0, 1.28, 0), (.56, .50, .54), w, "body", .08)
    m.ell((0, 1.98, .02), (.50, .47, .47), w, "head", .05)
    m.tor((0, 1.62, 0), .40, .125, hexc("#ff5c6c", .2), "body", .02)
    m.cap((.20, 1.56, .42), (.30, 1.05, .56), .115, hexc("#ff5c6c", .2), "body", .03, .13)
    m.paint((.27, 1.25, .60), (.2, .05, .3), hexc("#ffffff"), .02)
    m.cap((0, 1.94, .44), (0, 1.91, .86), .085, hexc("#ff8a2b", .4), "head", .01, .025)
    m.cyl((0, 2.38, 0), .52, .075, hexc("#4a4668", .3), "hat", 0, .06)
    m.cyl((0, 2.68, 0), .34, .30, hexc("#4a4668", .3), "hat", .03, .06)
    m.tor((0, 2.53, 0), .345, .085, hexc("#ffd34d", .5), "hat", .01)
    for s, nm in ((-1, "armL"), (1, "armR")):
        m.cap((s * .50, 1.26, 0), (s * 1.06, 1.62, .10), .05, hexc("#8a5a3c"), nm, .02, .04)
        m.cap((s * .92, 1.52, .08), (s * 1.12, 1.46, .16), .035, hexc("#8a5a3c"), nm, .02)
        m.ell((s * 1.10, 1.66, .10), (.13, .14, .12), hexc("#6fc3ff", .2), nm, .03)
    for y in (1.36, 1.10):
        m.ball((-.02, y, m.surface(-.02, y)), (.055, .055, .03), hexc("#3a3448", .6), "body", 12)
    m.face((.18, 2.08), .072, smile=(0, 1.80, .13), mouth=(0, 1.78, .07), cheeks=(.30, 1.92, .11, BLUSH))
    return m


@model
def candy():
    m = Model("candy", 0.03)
    pts = [np.array([0, y, 0]) for y in np.linspace(0, .85, 10)] + [np.array([.20 - math.cos(a) * .20, .85 + math.sin(a) * .20, 0]) for a in np.linspace(.3, math.pi * 1.05, 9)]
    for i, (a, b) in enumerate(zip(pts, pts[1:])):
        m.cap(a, b, .078, hexc("#ff4f62" if (i // 2) % 2 else "#ffffff", .6), k=.01)
    return m


@model
def cookie():
    m = Model("cookie", 0.022)
    c, w = hexc("#c98646"), hexc("#ffffff", .4)
    R0 = rot(-78)
    def pt(x, y, z=0):
        return R0 @ np.array([x, y, z]) + [0, .10, 0]
    m.cyl(pt(0, .23), .15, .045, c, R=R0 @ rot(90), rnd=.04)
    for x in (-1, 1):
        m.cap(pt(0, .04), pt(x * .19, .10), .062, c, k=.05)
        m.cap(pt(0, -.04), pt(x * .11, -.24), .068, c, k=.05)
        m.ell(pt(x * .055, .26, .045), (.02,) * 3, hexc("#4a2c30", .8), k=0)
        m.ell(pt(x * .19, .10, .05), (.028, .014, .045), w, k=0)
    m.cap(pt(0, .06), pt(0, -.06), .085, c, k=.05)
    for y, col in ((.07, "#ff5c6c"), (-.02, "#6cc24a")):
        m.ell(pt(0, y, .065), (.024,) * 3, hexc(col, .8), k=0)
    for i in range(7):
        u = (i - 3) / 3
        m.ell(pt(u * .06, .185 + u * u * .025, .05), (.012,) * 3, w, k=0)
    return m


@model
def wreath():
    m = Model("wreath", 0.035)
    for i in range(14):
        t = i * math.pi / 7
        m.ell((math.cos(t) * .30, math.sin(t) * .30, 0), (.125, .125, .09), hexc("#3fae5c" if i % 2 else "#58c46e"), k=.03)
    for i in range(6):
        t = i * math.pi / 3 + .3
        m.ell((math.cos(t) * .30, math.sin(t) * .30, .10), (.05,) * 3, hexc("#ff4f62", .9), k=0)
    for s in (-1, 1):
        m.cap((0, -.30, .10), (s * .16, -.27, .12), .035, hexc("#ff4f62", .5), k=.03, rb=.085)
    m.ell((0, -.30, .13), (.05,) * 3, hexc("#ff7c8a", .5), k=.01)
    return m


@model
def sleigh():
    """Trineo que sustituye al carrito del tractor en Navidad."""
    m = Model("sleigh", 0.065)
    r, g = hexc("#f2414f", .5), hexc("#ffd23f", .8)
    m.box((0, .56, 0), (.62, .10, .85), r, rnd=.08)
    for s in (-1, 1):
        m.box((s * .62, .80, -.10), (.08, .28, .82), r, k=.05, rnd=.07)
        m.cap((s * .62, 1.10, -.86), (s * .62, 1.04, .60), .075, g, k=.02)
        m.cap((s * .56, .10, -.95), (s * .56, .10, .85), .065, g, k=.02)
        m.cap((s * .56, .10, .85), (s * .56, .34, 1.16), .065, g, k=.03)
        m.cap((s * .56, .34, 1.16), (s * .56, .55, 1.05), .065, g, k=.03)
        for z in (-.6, .45):
            m.cap((s * .56, .10, z), (s * .56, .52, z), .05, g, k=.03)
    m.box((0, .98, -.85), (.62, .42, .09), r, k=.05, rnd=.08)
    m.box((0, .80, .74), (.60, .26, .08), r, k=.05, rnd=.07)
    m.box((0, .68, 0), (.50, .10, .70), hexc("#fff3e0"), rnd=.09)
    m.cap((0, .45, .85), (0, .5, 1.45), .05, hexc("#8a5a3c"), k=.02)
    return m


@model
def hat_santa():
    m = Model("hat_santa", 0.018)
    r, w = hexc("#f2414f", .25), hexc("#ffffff", 0)
    for i in range(12):
        t = i * math.pi / 6
        m.ell((math.cos(t) * .185, .03, math.sin(t) * .185), (.062, .055, .062), w, k=.03)
    m.cap((0, .04, 0), (.03, .24, 0), .165, r, k=.04, rb=.105)
    m.cap((.03, .24, 0), (.17, .33, .02), .105, r, k=.05, rb=.055)
    m.cap((.17, .33, .02), (.27, .24, .04), .055, r, k=.04, rb=.038)
    m.ell((.29, .19, .05), (.075,) * 3, w, k=.01)
    return m


@model
def hat_antlers():
    m = Model("hat_antlers", 0.018)
    b = hexc("#a8714a", .1)
    m.tor((0, -.02, 0), .22, .025, hexc("#f2414f", .4), k=.01, R=rot(90))
    for s in (-1, 1):
        m.cap((s * .13, .14, 0), (s * .22, .46, -.02), .040, b, k=.03)
        m.cap((s * .17, .28, 0), (s * .32, .36, .02), .034, b, k=.03)
        m.cap((s * .20, .38, 0), (s * .12, .50, .02), .030, b, k=.03)
        m.ell((s * .13, .13, .03), (.045,) * 3, hexc("#ffd23f", .9), k=0)
    return m


@model
def icon_snow():
    m = Model("icon_snow", 0.03)
    w = hexc("#ffffff", .5)
    for i in range(6):
        t = i * math.pi / 3 + math.pi / 6
        d = np.array([math.cos(t), math.sin(t), 0])
        m.cap((0, 0, 0), d * .60, .072, w, k=.03)
        for s in (-1, 1):
            a = t + s * .9
            m.cap(d * .34, d * .34 + np.array([math.cos(a), math.sin(a), 0]) * .20, .055, w, k=.03)
    m.ell((0, 0, 0), (.14,) * 3, w, k=.04)
    return m


# --- visitantes de los eventos y baño

@model
def penguin():
    m = _bird("penguin", 1, "#4a5488", "#3d4675", "#ffa63d", tail=0.02)
    w = hexc("#ffffff")
    m.paint((0, .34, .24), (.225, .27, .22), w, .03)
    for s in (-1, 1):
        m.paint((s * .095, .745, .36), (.125, .145, .16), w, .03)
    m.paint((0, .66, .36), (.13, .10, .10), w, .03)
    m.paint((0, .695, .47), (.075, .062, .075), hexc("#ffa63d", .4), .01)
    m.tor((0, .56, .08), .20, .062, hexc("#ff5c6c", .1), "body", .02)
    m.cap((.13, .53, .24), (.17, .33, .30), .058, hexc("#ff5c6c", .1), "body", .02)
    return m


@model
def dino():
    m = Model("dino", 0.045)
    c, b, sp = hexc("#7ed6a0"), hexc("#fff3c4"), hexc("#ff9a5c", .2)
    m.bone("body", "root", (0, .72, 0))
    m.bone("head", "body", (0, 1.12, .16))
    m.ell((0, .72, -.04), (.48, .54, .46), c, "body")
    for nm, s in (("legBL", -1), ("legBR", 1)):
        m.bone(nm, "body", (.27 * s, .42, 0))
        m.ell((.30 * s, .36, .02), (.19, .26, .22), c, nm, .08)
        m.cap((.30 * s, .10, .02), (.30 * s, .095, .20), .115, c, nm, .06)
        m.paint((.30 * s, .06, .33), (.14, .10, .08), hexc("#fff8e0"), .02)
    for nm, s in (("legFL", -1), ("legFR", 1)):
        m.bone(nm, "body", (.38 * s, .92, .24))
        m.cap((.38 * s, .92, .24), (.44 * s, .74, .44), .082, c, nm, .05, .072)
    m.ell((0, 1.42, .28), (.50, .43, .44), c, "head", .12)
    m.ell((0, 1.27, .60), (.35, .245, .27), c, "head", .12)
    m.bone("tail", "body", (0, .55, -.38))
    for i in range(6):
        t = i / 5
        m.ell((0, .52 - .30 * t + .22 * t * t, -.42 - .72 * t), (.29 - .20 * t,) * 3, c, "tail", .08)
    for y, z, r, bn in ((1.88, .20, .13, "head"), (1.74, -.10, .15, "head"), (1.42, -.24, .15, "head"), (1.08, -.44, .15, "body"), (.80, -.54, .14, "body"), (.60, -.78, .11, "tail"), (.50, -1.05, .085, "tail")):
        m.ell((0, y, z), (.055, r, r), sp, bn, .03)
    m.paint((0, .62, .36), (.34, .44, .26), b, .06)
    for x, y, z, r in ((.40, 1.0, -.12, .10), (-.42, .80, -.10, .12), (.36, 1.66, .10, .09), (-.33, 1.72, .22, .08)):
        m.paint((x, y, z), r, hexc("#58bd82"), .03)
    for s in (-1, 1):
        x, y = s * .085, 1.37
        m.ball((x, y, m.surface(x, y) - .004), (.022, .028, .014), hexc("#3f8f63", .3), "head", 10)
    m.face((.225, 1.50), .088, smile=(0, 1.175, .15), mouth=(0, 1.17, .11), cheeks=(.36, 1.32, .12, BLUSH))
    return m


@model
def deer():
    m = Model("deer", 0.050)
    c, l, hoof = hexc("#b98253"), hexc("#f3dcbc"), hexc("#6b4636", .3)
    m.bone("body", "root", (0, .85, 0))
    m.bone("head", "body", (0, 1.15, .38))
    m.ell((0, .86, -.06), (.40, .38, .58), c, "body")
    m.cap((0, 1.0, .32), (0, 1.32, .50), .21, c, "head", .12, .19)
    legs4(m, .22, .30, -.38, .60, .115, c, hoof, .11)
    m.ell((0, 1.50, .58), (.33, .33, .32), c, "head", .10)
    m.ell((0, 1.38, .84), (.20, .165, .19), l, "head", .09)
    m.paint((0, .66, .30), (.30, .32, .34), l, .06)
    for s, nm in ((-1, "earL"), (1, "earR")):
        m.bone(nm, "head", (s * .26, 1.66, .50))
        m.ell((s * .40, 1.68, .50), (.17, .085, .06), c, nm, .04, rot(0, 0, s * 14))
        m.cap((s * .13, 1.78, .52), (s * .24, 2.16, .46), .045, hexc("#7a5238"), "head", .03)
        m.cap((s * .18, 1.95, .49), (s * .38, 2.08, .52), .038, hexc("#7a5238"), "head", .03)
        m.cap((s * .22, 2.08, .47), (s * .12, 2.24, .50), .034, hexc("#7a5238"), "head", .03)
    m.bone("tail", "body", (0, 1.02, -.60))
    m.ell((0, 1.04, -.64), (.09, .13, .08), l, "tail", .03)
    m.tor((0, 1.12, .40), .245, .05, hexc("#f2414f", .3), "head", .01, rot(-28))
    m.ell((0, .93, .62), (.075,) * 3, hexc("#ffd23f", .9), "head", 0)
    m.ball((0, 1.42, m.surface(0, 1.42) + .02), (.085, .078, .07), hexc("#ff3048", .9), "head", 14)
    m.face((.185, 1.56), .070, smile=(0, 1.30, .07), mouth=(0, 1.29, .06), cheeks=(.25, 1.42, .08, BLUSH))
    return m


@model
def santa():
    m = Model("santa", 0.045)
    r, w, sk = hexc("#f2414f", .15), hexc("#ffffff", 0), hexc("#ffd9bd")
    m.bone("body", "root", (0, .4, 0))
    m.bone("armR", "body", (.42, .92, 0))
    m.ell((0, .55, 0), (.55, .56, .48), r, "body")
    m.tor((0, .45, 0), .53, .055, hexc("#3a3448", .4), "body", .01)
    m.ell((0, .45, .52), (.10, .09, .05), hexc("#ffd23f", .9), "body", 0)
    m.ell((0, 1.26, .04), (.40, .38, .36), sk, "body", .04)
    m.ell((0, 1.02, .24), (.36, .33, .24), w, "body", .05)
    for s in (-1, 1):
        m.ell((s * .13, 1.14, .41), (.14, .065, .08), w, "body", .03)
        b = "armR" if s > 0 else "body"
        m.cap((s * .44, .92, .02), (s * .66, 1.18 if s > 0 else .70, .18), .13, r, b, .05, .12)
        m.ell((s * .70, 1.28 if s > 0 else .64, .22), (.12,) * 3, w, b, .02)
    for i in range(12):
        t = i * math.pi / 6
        m.ell((math.cos(t) * .37, 1.47, .03 + math.sin(t) * .34), (.10, .09, .10), w, "body", .03)
    m.cap((0, 1.52, 0), (.06, 1.86, -.04), .30, r, "body", .05, .17)
    m.cap((.06, 1.86, -.04), (.34, 1.92, -.06), .17, r, "body", .06, .08)
    m.ell((.42, 1.84, -.05), (.125,) * 3, w, "body", .01)
    m.ball((0, 1.21, m.surface(0, 1.25) + .03), (.075, .065, .06), hexc("#ff9a86", .4), "body", 12)
    m.face((.145, 1.33), .048, "body", smile=None, cheeks=(.24, 1.22, .08, BLUSH))
    return m


@model
def egg():
    """Huevo gigante en dos mitades (hueso top) que se abre."""
    m = Model("egg", 0.06)
    m.ao_k = 0.35
    m.rigid = True
    c = hexc("#fff3d6", .5)
    m.bone("top", "root", (0, 1.0, -.7))
    m.ell((0, 1.05, 0), (.82, 1.08, .82), c)
    m.cut("ell", hexc("#ffe0a0"), c=np.array([0, 1.05, 0]), r=np.array([.72, .98, .72]))
    for i in range(12):
        t = i * math.pi / 6
        m.cut("ell", hexc("#ffe0a0"), c=np.array([math.cos(t) * .78, 1.10, math.sin(t) * .78]), r=np.array([.17, .26, .17]))
    m.cut("box", c, c=np.array([0, 2.12, 0]), r=np.array([2, 1.0, 2]), rnd=.02)
    for i in range(9):
        t = i * .70
        m.ell((math.cos(t) * .60, 1.42 + .1 * math.sin(i * 2.3), math.sin(t) * .60), (.17, .24, .17), c, "top", .08)
    m.ell((0, 1.34, 0), (.785, .80, .785), c, "top", .05)
    for x, y, z, r, k in ((.5, .62, .58, .20, "#ff9ab8"), (-.45, .85, .62, .17, "#8fd0ff"), (.1, .38, .70, .15, "#ffd86b"), (.32, 1.62, .58, .18, "#8fd0ff"), (-.36, 1.75, .45, .15, "#ff9ab8"), (-.7, .5, .2, .17, "#9be07a"), (0, 1.95, .35, .13, "#ffd86b")):
        m.paint((x, y, z), r, hexc(k, .5), .03)
    return m


@model
def ufo():
    m = Model("ufo", 0.075)
    a, b = hexc("#b9a8ff", .6), hexc("#8d74e0", .5)
    m.ell((0, 0, 0), (1.65, .36, 1.65), a)
    m.ell((0, -.16, 0), (1.05, .34, 1.05), b, k=.06)
    m.tor((0, 0, 0), 1.60, .10, hexc("#ffd23f", .8), k=.03)
    m.ell((0, .30, 0), (.80, .74, .80), hexc("#a8ecff", .95), k=.03)
    for i in range(10):
        t = i * math.pi / 5
        m.ell((math.cos(t) * 1.28, -.16, math.sin(t) * 1.28), (.14, .10, .14), hexc(("#ff5c86", "#ffe066", "#7dff9a")[i % 3], .95), k=0)
    m.cap((0, .98, 0), (.10, 1.40, 0), .062, b, k=.02)
    m.ell((.12, 1.48, 0), (.12,) * 3, hexc("#ff5c86", .95), k=0)
    m.face((.24, .52), .10, "root", smile=(0, .30, .15), mouth=(0, .28, .09), cheeks=(.40, .36, .12, BLUSH))
    return m


@model
def airballoon():
    m = Model("airballoon", 0.07)
    pal = ["#ff6f91", "#fff6ea", "#ffc93d", "#fff6ea", "#5fc0ff", "#fff6ea"]
    for i in range(12):
        t = i * math.pi / 6
        m.ell((math.cos(t) * .62, 4.9, math.sin(t) * .62), (1.10, 1.75, 1.10), hexc(pal[i % 6], .35), k=.05)
    m.cap((0, 3.2, 0), (0, 2.65, 0), .62, hexc("#ffc93d", .3), k=.25, rb=.40)
    for sx in (-1, 1):
        for sz in (-1, 1):
            m.cap((sx * .48, .95, sz * .48), (sx * .38, 2.70, sz * .38), .10, hexc("#a8714a"), k=.03)
    m.box((0, .50, 0), (.62, .46, .62), hexc("#d79a5b"), rnd=.14)
    m.paint((0, .98, 0), (.62, .12, .62), hexc("#8a5a3c"), .05)
    for y in (.28, .62):
        m.box((0, y, 0), (.68, .07, .68), hexc("#b87a3e"), rnd=.07)
    for sx in (-1, 1):
        m.cap((sx * .60, .95, -.60), (sx * .60, .95, .60), .12, hexc("#ff6f91", .3), k=.02)
        m.cap((-.60, .95, sx * .60), (.60, .95, sx * .60), .12, hexc("#ff6f91", .3), k=.02)
    return m


@model
def bath():
    """Bañera grande con ducha: aquí se lavan los animales embarrados."""
    m = Model("bath", 0.075)
    m.rigid = True
    m.bone("shower", "root", (0, 0, 0))
    b, w, g = hexc("#8fd6f7", .5), hexc("#ffffff", .5), hexc("#ffd23f", .8)
    m.cyl((0, .50, 0), 1.62, .42, b, rnd=.16)
    m.tor((0, .92, 0), 1.56, .135, w, k=.03)
    for i in range(6):
        t = i * math.pi / 3 + .5
        m.ell((math.cos(t) * 1.38, .10, math.sin(t) * 1.38), (.19, .14, .19), g, k=.03)
    m.cut("cyl", hexc("#d9f3ff", .4), c=np.array([0, .85, 0]), ra=1.42, rb=.62, rnd=.12)
    for i in range(9):
        t = i * 2 * math.pi / 9
        m.paint((math.cos(t) * 1.62, .50, math.sin(t) * 1.62), .17, w, .03)
    p = [(-1.15, .7, -1.30), (-1.15, 2.7, -1.30), (-1.0, 3.25, -1.12), (-.55, 3.55, -.62), (-.05, 3.55, -.06)]
    for u, v in zip(p, p[1:]):
        m.cap(u, v, .085, g, "shower", .03)
    m.cap((0, 3.52, 0), (0, 3.38, 0), .10, g, "shower", .04)
    m.cyl((0, 3.30, 0), .46, .085, hexc("#ff8fb0", .4), "shower", .03, .06)
    for q in ((-1.38, 1.5, -1.30), (-.92, 1.5, -1.30)):
        m.ell(q, (.13, .13, .13), hexc("#ff5c6c" if q[0] < -1.2 else "#4db4ff", .6), "shower", .02)
    m.cap((-1.38, 1.5, -1.30), (-.92, 1.5, -1.30), .06, g, "shower", .02)
    return m


@model
def snowball():
    m = Model("snowball", 0.09)
    rng = np.random.default_rng(8)
    m.ell((0, 0, 0), (1, 1, 1), hexc("#f4fbff", .1))
    for i in range(22):
        y = 1 - 2 * (i + .5) / 22
        r, a = math.sqrt(1 - y * y), i * 2.39996
        q = .16 + rng.random() * .10
        m.ell((math.cos(a) * r * .92, y * .92, math.sin(a) * r * .92), (q,) * 3, hexc("#dcecfb", .1), k=.10)
    return m


_lite("fir_far", "xmas_tree", 0.27)


# --- iconos de la interfaz (se renderizan a PNG con dev/icons.tscn)

@model
def icon_sun():
    m = Model("icon_sun", 0.03)
    m.ell((0, 0, 0), (.42, .42, .30), hexc("#ffcf33", .5))
    for i in range(9):
        t = i * 2 * math.pi / 9
        m.cap((math.cos(t) * .56, math.sin(t) * .56, 0), (math.cos(t) * .70, math.sin(t) * .70, 0), .085, hexc("#ffb021", .4), k=.02, rb=.06)
    m.face((.15, .06), .062, "root", smile=(0, -.13, .11), cheeks=(.26, -.08, .08, BLUSH))
    return m


@model
def icon_moon():
    m = Model("icon_moon", 0.03)
    prev = None
    for i in range(15):
        u = i / 14
        a = math.radians(62 + u * 236)
        r = .06 + .19 * math.sin(math.pi * u)
        p = np.array([math.cos(a) * (.52 - r * .55) + .12, math.sin(a) * (.62 - r * .45), 0])
        if prev is not None:
            m.cap(prev[0], p, prev[1], hexc("#ffe58a", .5), k=.03, rb=r)
        prev = (p, r)
    for x, y, r in ((.30, .20, .085), (.45, -.18, .055)):
        m.ell((x, y, 0), (r,) * 3, hexc("#ffffff", .6), k=0)
    return m


@model
def icon_rain():
    m = Model("icon_rain", 0.03)
    for x, y, r in ((0, .22, .30), (.30, .12, .22), (-.32, .12, .24), (.10, .06, .24), (-.14, .05, .22)):
        m.ell((x, y, 0), (r, r * .92, r * .8), hexc("#ffffff", .2), k=.08)
    for x, y in ((-.30, -.42), (0, -.52), (.30, -.42)):
        m.cap((x, y, .05), (x + .03, y + .17, .05), .085, hexc("#4db4ff", .8), k=0, rb=.02)
    return m


@model
def icon_update():
    m = Model("icon_update", 0.03)
    w = hexc("#ffffff", .5)
    m.cap((0, .50, 0), (0, -.10, 0), .13, w, k=.03)
    for s in (-1, 1):
        m.cap((s * .30, .12, 0), (0, -.18, 0), .13, w, k=.05)
        m.cap((s * .42, -.34, 0), (s * .42, -.50, 0), .10, w, k=.03)
    m.cap((-.42, -.50, 0), (.42, -.50, 0), .10, w, k=.03)
    return m


@model
def icon_gear():
    m = Model("icon_gear", 0.03)
    w = hexc("#ffffff", .5)
    for i in range(8):
        t = i * math.pi / 4
        m.cap((math.cos(t) * .34, math.sin(t) * .34, 0), (math.cos(t) * .52, math.sin(t) * .52, 0), .11, w, k=.03)
    m.tor((0, 0, 0), .32, .12, w, k=.03, R=rot(90))
    return m


@model
def icon_speaker():
    m = Model("icon_speaker", 0.03)
    w = hexc("#ffffff", .4)
    m.box((-.32, 0, 0), (.14, .17, .12), w, rnd=.05)
    for y in (-.12, 0, .12):
        m.cap((-.25, y, 0), (.02, y * 2.9, 0), .10, w, k=.06)
    m.cap((.02, -.35, 0), (.02, .35, 0), .09, w, k=.05)
    for r, a in ((.26, 38), (.46, 44)):
        prev = None
        for i in range(9):
            t = math.radians(-a + i * a / 4)
            p = (math.cos(t) * r + .10, math.sin(t) * r, 0)
            if prev:
                m.cap(prev, p, .05, w, k=.01)
            prev = p
    return m


if __name__ == "__main__":
    for nm in sys.argv[1:] or MODELS:
        MODELS[nm]().export()
