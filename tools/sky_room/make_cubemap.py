"""地図の部屋の空（Lighting.RoomSky）の6面を作る（D-465）。

assets/sky_room の壁4面・天井・床の絵（正面から見た1枚ずつ）を箱型の部屋に貼り、
机の上の視点から Roblox の空の6面（1024 px）に描き出す。暗く・天井と床ほど暗く・軽くぼかす。

    python -I tools/sky_room/make_cubemap.py <出力フォルダ>

出力：RoomSky_Ft.png など6枚。Roblox に上げて Lighting.RoomSky の Skybox** に入れる。
Roblox の空の向き（Studio で確かめた）：Ft = -Z、Bk = +Z、Rt = -X、Lf = +X。
Up は絵の上が +X、Dn は絵の上が -X。窓の壁は西（-X、日の差す向き）。
"""

import os
import sys

import numpy as np
from PIL import Image, ImageFilter

# 見た目の値
GAMMA = 2.0  # 中間を大きく暗く、光るところ（窓・火）は残す
GAIN = 0.8
SATURATION = 0.8
FALL = 0.55  # 天井と床ほど暗く
BLUR = 2.5
# 部屋の寸法（スタッド。地図の中心が原点、地図の面が y = 5）と視点
N = 1024
H = 380.0
Y0, Y1 = -100.0, 305.0
EYE = np.array([0.0, 60.0, 0.0])

SRC = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "sky_room")


def load(name):
    return np.asarray(Image.open(os.path.join(SRC, name + ".jpg")).convert("RGB")).astype(np.float32)


def sample(img, u, v):
    h, w, _ = img.shape
    x = np.clip(u * (w - 1), 0, w - 1)
    y = np.clip(v * (h - 1), 0, h - 1)
    x0 = np.floor(x).astype(int)
    y0 = np.floor(y).astype(int)
    x1 = np.minimum(x0 + 1, w - 1)
    y1 = np.minimum(y0 + 1, h - 1)
    fx = (x - x0)[..., None]
    fy = (y - y0)[..., None]
    return (img[y0, x0] * (1 - fx) + img[y0, x1] * fx) * (1 - fy) + (img[y1, x0] * (1 - fx) + img[y1, x1] * fx) * fy


def main(out_dir):
    tex = {k: load(k) for k in ["wall_west", "wall_east", "wall_north", "wall_south", "ceil", "floor"]}
    X = np.array([1, 0, 0.0])
    Y = np.array([0, 1, 0.0])
    Z = np.array([0, 0, 1.0])
    # 面：（中心の向き, 絵の右, 絵の下）
    faces = {"Ft": (-Z, X, -Y), "Bk": (Z, -X, -Y), "Rt": (-X, -Z, -Y), "Lf": (X, Z, -Y), "Up": (Y, -Z, -X), "Dn": (-Y, -Z, X)}
    s = (np.arange(N) + 0.5) / N * 2 - 1
    u, v = np.meshgrid(s, s)
    walls = [
        (0, -H, "wall_west", lambda p: (H - p[..., 2]) / (2 * H)),
        (0, H, "wall_east", lambda p: (p[..., 2] + H) / (2 * H)),
        (2, -H, "wall_north", lambda p: (p[..., 0] + H) / (2 * H)),
        (2, H, "wall_south", lambda p: (H - p[..., 0]) / (2 * H)),
    ]
    os.makedirs(out_dir, exist_ok=True)
    for name, (C, R, D) in faces.items():
        d = C[None, None, :] + u[..., None] * R + v[..., None] * D
        out = np.zeros((N, N, 3), np.float32)
        best = np.full((N, N), np.inf)

        def hit(t, img, uu, vv):
            m = (t > 0) & (t < best)
            if m.any():
                out[m] = sample(img, uu[m], vv[m])
                best[m] = t[m]

        with np.errstate(divide="ignore", invalid="ignore"):
            for axis, val, key, uf in walls:
                t = (val - EYE[axis]) / d[..., axis]
                p = EYE + d * t[..., None]
                hit(t, tex[key], uf(p), (Y1 - p[..., 1]) / (Y1 - Y0))
            for val, key in [(Y1, "ceil"), (Y0, "floor")]:
                t = (val - EYE[1]) / d[..., 1]
                p = EYE + d * t[..., None]
                hit(t, tex[key], (p[..., 0] + H) / (2 * H), (p[..., 2] + H) / (2 * H))
        dn = d / np.linalg.norm(d, axis=2, keepdims=True)
        x = out / 255.0
        lum = (0.3 * x[..., 0] + 0.59 * x[..., 1] + 0.11 * x[..., 2])[..., None]
        x = lum + (x - lum) * SATURATION
        x = np.clip(x, 0, 1) ** GAMMA * GAIN
        x = x * (1 - FALL * np.abs(dn[..., 1:2]) ** 1.3)
        im = Image.fromarray(np.clip(x * 255, 0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(BLUR))
        im.save(os.path.join(out_dir, "RoomSky_" + name + ".png"))
    print("done")


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else ".")
