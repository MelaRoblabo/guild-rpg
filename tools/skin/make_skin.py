"""Guild UI の質感の部品（9スライスの縁・溝・丸札・影・木目）を図形として描く。

使い方（リポジトリの直下で）: python -P tools/skin/make_skin.py
出力: assets/ui_skin/*.png と assets/ui_skin/skin.json（9スライスの数値。src/data/Images.luau の skin に写す）

寸法は「表示の px」（基準の画面 1280×720）で書き、SRC 倍（2倍）の大きさで書き出す。
Roblox では SliceScale = 1/SRC で使うと、角が表示の px どおりの大きさになる。
描くときはさらに SS 倍で描いてから縮め、線をなめらかにする。
"""
import json
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

SRC = 2  # 書き出しの倍率（表示の px → 画像の px）
SS = 4  # 描くときの倍率（なめらかにするため）
K = SRC * SS
OUT = os.path.join(os.getcwd(), "assets", "ui_skin")

# 色（Guild UI の tokens に近い真鍮と暗い茶）
BRASS_HI = (247, 216, 150)
BRASS_MID = (200, 148, 82)
BRASS_LO = (112, 70, 34)
OUTLINE = (20, 13, 7)
GAP = (14, 10, 6)


def lerp(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3))


def vgrad(w, h, stops):
    """縦のグラデーション（stops = [(t, color), ...]）を RGBA で返す"""
    arr = np.zeros((h, w, 4), np.uint8)
    for y in range(h):
        t = y / max(1, h - 1)
        for i in range(len(stops) - 1):
            t0, c0 = stops[i]
            t1, c1 = stops[i + 1]
            if t0 <= t <= t1:
                c = lerp(c0, c1, (t - t0) / max(1e-6, t1 - t0))
                break
        arr[y, :, :3] = c
        arr[y, :, 3] = 255
    return Image.fromarray(arr, "RGBA")


def rrect_mask(w, h, box, r):
    """box（表示の px）の角丸の四角の白黒の型（描く倍率）"""
    m = Image.new("L", (w, h), 0)
    x0, y0, x1, y1 = (v * K for v in box)
    ImageDraw.Draw(m).rounded_rectangle((x0, y0, x1 - 1, y1 - 1), radius=max(0, r * K), fill=255)
    return m


def ring(w, h, outer, r_out, width):
    """outer の内側に幅 width の輪の型"""
    a = rrect_mask(w, h, outer, r_out)
    x0, y0, x1, y1 = outer
    b = rrect_mask(w, h, (x0 + width, y0 + width, x1 - width, y1 - width), max(0, r_out - width))
    return Image.fromarray(np.minimum(np.array(a), 255 - np.array(b)).astype(np.uint8), "L")


def paste_color(img, mask, color, alpha=1.0):
    layer = Image.new("RGBA", img.size, color + (255,))
    m = mask if alpha >= 1 else mask.point(lambda v: int(v * alpha))
    img.alpha_composite(Image.composite(layer, Image.new("RGBA", img.size, (0, 0, 0, 0)), m))


def paste_grad(img, mask, stops):
    g = vgrad(img.size[0], img.size[1], stops)
    img.alpha_composite(Image.composite(g, Image.new("RGBA", img.size, (0, 0, 0, 0)), mask))


def inner_shadow(img, box, r, depth, alpha, dy=0.0):
    """box の内側の縁に沿った影（中ほど透明）。dy で上を濃くする"""
    w, h = img.size
    inside = rrect_mask(w, h, box, r)
    x0, y0, x1, y1 = box
    hole = rrect_mask(w, h, (x0, y0 + dy, x1, y1 + dy), r)
    sh = Image.fromarray(255 - np.array(hole), "L").filter(ImageFilter.GaussianBlur(depth * K / 2))
    sh = Image.fromarray((np.array(sh).astype(np.float32) * np.array(inside) / 255 * alpha).astype(np.uint8), "L")
    paste_color(img, sh, (0, 0, 0))


def rivet(img, cx, cy, r):
    w, h = img.size
    # 影
    sh = Image.new("L", (w, h), 0)
    ImageDraw.Draw(sh).ellipse(((cx - r) * K, (cy - r + 1) * K, (cx + r) * K, (cy + r + 1) * K), fill=200)
    paste_color(img, sh.filter(ImageFilter.GaussianBlur(K)), (0, 0, 0), 0.7)
    # 頭（左上が明るい丸）
    size = int(2 * r * K)
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32)
    d = np.hypot(xx - size * 0.35, yy - size * 0.32) / size
    t = np.clip(d / 0.75, 0, 1)
    col = np.zeros((size, size, 4), np.uint8)
    for i in range(3):
        col[..., i] = (BRASS_HI[i] * (1 - t) + BRASS_LO[i] * t).astype(np.uint8)
    m = Image.new("L", (size, size), 0)
    ImageDraw.Draw(m).ellipse((0, 0, size - 1, size - 1), fill=255)
    col[..., 3] = np.array(m)
    head = Image.fromarray(col, "RGBA")
    layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    layer.paste(head, (int((cx - r) * K), int((cy - r) * K)))
    img.alpha_composite(layer)
    # 縁
    o = Image.new("L", (w, h), 0)
    ImageDraw.Draw(o).ellipse(
        ((cx - r) * K, (cy - r) * K, (cx + r) * K, (cy + r) * K), outline=255, width=max(1, int(0.8 * K))
    )
    paste_color(img, o, OUTLINE, 0.9)


def brass_band(img, box, r, width):
    """真鍮の帯：外の暗い線＋上が明るい帯＋内側の暗い線"""
    w, h = img.size
    paste_color(img, ring(w, h, box, r, width), OUTLINE)
    x0, y0, x1, y1 = box
    inner = (x0 + 1, y0 + 1, x1 - 1, y1 - 1)
    paste_grad(
        img,
        ring(w, h, inner, r - 1, width - 2),
        [(0, BRASS_HI), (0.18, BRASS_MID), (0.82, BRASS_LO), (1, BRASS_MID)],
    )
    # 帯の上の縁に細い光
    hl = ring(w, h, inner, r - 1, 0.7)
    top = Image.fromarray((np.array(hl) * (np.linspace(1, 0, h)[:, None] ** 2)).astype(np.uint8), "L")
    paste_color(img, top, (255, 244, 214), 0.8)


def fade_band(h, y0, y1, power=1.2):
    """y0（表示の px）で 1、y1 で 0 になる縦の重み（描く倍率の行の数 h）"""
    y = np.arange(h) / K
    return (np.clip((y1 - y) / max(1e-6, y1 - y0), 0, 1) ** power)[:, None]


def finish(img, name, size_d, slice_d, extra=None):
    out = img.resize((size_d[0] * SRC, size_d[1] * SRC), Image.LANCZOS)
    out.save(os.path.join(OUT, name + ".png"))
    info = {"file": f"assets/ui_skin/{name}.png", "size": [size_d[0] * SRC, size_d[1] * SRC]}
    if slice_d is not None:
        l, t, r_, b = slice_d
        info["sliceCenter"] = [l * SRC, t * SRC, (size_d[0] - r_) * SRC, (size_d[1] - b) * SRC]
        info["sliceScale"] = 1 / SRC
    if extra:
        info.update(extra)
    return info


def canvas(wd, hd):
    return Image.new("RGBA", (wd * K, hd * K), (0, 0, 0, 0))


def make_frame():
    """窓：真鍮の二重の縁＋四隅の鋲＋内側の影。真ん中は透明（面の色は下に敷く）"""
    S = 96
    img = canvas(S, S)
    brass_band(img, (0, 0, S, S), 12, 10)
    w, h = img.size
    paste_color(img, ring(w, h, (10, 10, S - 10, S - 10), 5, 3), GAP)
    paste_grad(
        img, ring(w, h, (13, 13, S - 13, S - 13), 4, 2.5), [(0, BRASS_HI), (0.3, BRASS_MID), (1, BRASS_LO)]
    )
    inner_shadow(img, (15.5, 15.5, S - 15.5, S - 15.5), 3, 12, 0.8, dy=3)
    for cx, cy in ((13, 13), (S - 13, 13), (13, S - 13), (S - 13, S - 13)):
        rivet(img, cx, cy, 8.5)
    return finish(img, "frame", (S, S), (32, 32, 32, 32), {"inset": 14, "radius": 4})


def make_plate():
    """題の札：真鍮の縁と面取り。真ん中は透明"""
    S = 64
    img = canvas(S, S)
    brass_band(img, (0, 0, S, S), 8, 4)
    w, h = img.size
    paste_color(img, ring(w, h, (4, 4, S - 4, S - 4), 4, 1), GAP, 0.9)
    inner_shadow(img, (5, 5, S - 5, S - 5), 3, 6, 0.5, dy=1.5)
    return finish(img, "plate", (S, S), (20, 20, 20, 20), {"inset": 4, "radius": 4})


def make_card():
    """カード：細い真鍮の縁・上の縁だけ光・内側の下を暗く"""
    S = 48
    img = canvas(S, S)
    w, h = img.size
    paste_color(img, ring(w, h, (0, 0, S, S), 9, 1.2), OUTLINE)
    paste_grad(
        img, ring(w, h, (1, 1, S - 1, S - 1), 8, 2), [(0, BRASS_HI), (0.25, BRASS_MID), (1, BRASS_LO)]
    )
    hl = ring(w, h, (3, 3, S - 3, S - 3), 6, 1)
    top = Image.fromarray((np.array(hl) * (np.linspace(1, 0, h)[:, None] ** 1.5)).astype(np.uint8), "L")
    paste_color(img, top, (255, 236, 196), 0.35)
    inner_shadow(img, (3, 3, S - 3, S - 3), 6, 7, 0.45, dy=-2)
    return finish(img, "card", (S, S), (16, 16, 16, 16), {"inset": 3, "radius": 6})


def make_well():
    """溝（くぼみ）：上が濃い内側の影と、下の縁の細い光。縁の色なし"""
    S = 48
    img = canvas(S, S)
    w, h = img.size
    inner_shadow(img, (0, 0, S, S), 8, 8, 0.85, dy=3)
    paste_color(img, ring(w, h, (0, 0, S, S), 8, 1), OUTLINE, 0.8)
    lip = ring(w, h, (0, 0, S, S), 8, 1.2)
    bottom = Image.fromarray((np.array(lip) * (np.linspace(0, 1, h)[:, None] ** 4)).astype(np.uint8), "L")
    paste_color(img, bottom, (255, 226, 170), 0.35)
    return finish(img, "well", (S, S), (16, 16, 16, 16), {"inset": 0, "radius": 8})


def make_pill():
    """丸札（タブ・職業・Lv）：細い真鍮の縁＋上半分の光。真ん中は透明。高さで SliceScale を変えて使う"""
    W, H = 96, 66
    img = canvas(W, H)
    w, h = img.size
    r = H / 2
    paste_color(img, ring(w, h, (0, 0, W, H), r, 1.2), OUTLINE)
    paste_grad(img, ring(w, h, (1, 1, W - 1, H - 1), r - 1, 2.2), [(0, BRASS_HI), (0.3, BRASS_MID), (1, BRASS_LO)])
    gloss = rrect_mask(w, h, (5, 4, W - 5, H * 0.5), (H * 0.5 - 4) / 2)
    g = Image.fromarray((np.array(gloss) * fade_band(h, 4, H * 0.5)).astype(np.uint8), "L")
    paste_color(img, g, (255, 246, 222), 0.16)
    inner_shadow(img, (3, 3, W - 3, H - 3), r - 3, 5, 0.4, dy=-1.5)
    return finish(img, "pill", (W, H), (33, 32, 33, 32), {"inset": 3, "radius": r - 3, "cornerD": 33})


def make_tray():
    """丸札を並べる溝（タブの台）：くぼんだ丸い溝と真鍮の外の縁"""
    W, H = 96, 74
    img = canvas(W, H)
    w, h = img.size
    r = H / 2
    brass_band(img, (0, 0, W, H), r, 3)
    inner_shadow(img, (3, 3, W - 3, H - 3), r - 3, 9, 0.85, dy=2.5)
    return finish(img, "tray", (W, H), (37, 36, 37, 36), {"inset": 3, "radius": r - 3, "cornerD": 37})


def make_round():
    """丸いボタン（閉じる×）：二重の真鍮の輪と上の光。真ん中は透明"""
    S = 66
    img = canvas(S, S)
    w, h = img.size
    r = S / 2
    brass_band(img, (0, 0, S, S), r, 5)
    paste_color(img, ring(w, h, (5, 5, S - 5, S - 5), r - 5, 1.5), GAP)
    gloss = rrect_mask(w, h, (12, 8, S - 12, S * 0.45), 12)
    g = Image.fromarray((np.array(gloss) * fade_band(h, 8, S * 0.45)).astype(np.uint8), "L")
    paste_color(img, g, (255, 240, 220), 0.18)
    inner_shadow(img, (6.5, 6.5, S - 6.5, S - 6.5), r - 6.5, 6, 0.55, dy=1.5)
    return finish(img, "round", (S, S), None, {"inset": 6, "radius": r - 6})


def make_shadow():
    """落とし影：ぼかした暗い角丸。窓の下に少し大きく敷く"""
    S, pad, r = 96, 24, 14
    img = canvas(S, S)
    w, h = img.size
    m = rrect_mask(w, h, (pad, pad, S - pad, S - pad), r).filter(ImageFilter.GaussianBlur(10 * K))
    paste_color(img, m, (0, 0, 0), 0.85)
    return finish(img, "shadow", (S, S), (40, 40, 40, 40), {"pad": pad})


def make_grain():
    """木目：横に流れる細かな筋（周期的なので継ぎ目なし）。黒の濃淡だけ。面の上に薄く敷く"""
    N = 256 * SRC
    rng = np.random.default_rng(7)
    noise = rng.standard_normal((N, N))
    fy = np.fft.fftfreq(N)[:, None]
    fx = np.fft.fftfreq(N)[None, :]
    # 横に長い筋：x 方向は低い周波数だけ、y 方向は細かく
    filt = np.exp(-((fx / 0.004) ** 2)) * np.exp(-((fy / 0.06) ** 2))
    g = np.real(np.fft.ifft2(np.fft.fft2(noise) * filt))
    g = (g - g.mean()) / (g.std() + 1e-9)
    # ゆるい節（大きな揺らぎ）を足す
    filt2 = np.exp(-((fx / 0.002) ** 2)) * np.exp(-((fy / 0.008) ** 2))
    g2 = np.real(np.fft.ifft2(np.fft.fft2(rng.standard_normal((N, N))) * filt2))
    g2 = (g2 - g2.mean()) / (g2.std() + 1e-9)
    v = np.clip(0.5 + 0.18 * g + 0.08 * g2, 0, 1)
    a = (np.abs(v - 0.5) * 2) ** 0.8 * 255
    arr = np.zeros((N, N, 4), np.uint8)
    arr[..., 3] = np.clip(a, 0, 255).astype(np.uint8)
    Image.fromarray(arr, "RGBA").save(os.path.join(OUT, "grain.png"))
    return {"file": "assets/ui_skin/grain.png", "size": [N, N], "tile": 256}


def main():
    os.makedirs(OUT, exist_ok=True)
    info = {
        "frame": make_frame(),
        "plate": make_plate(),
        "card": make_card(),
        "well": make_well(),
        "pill": make_pill(),
        "tray": make_tray(),
        "round": make_round(),
        "shadow": make_shadow(),
        "grain": make_grain(),
    }
    json.dump(info, open(os.path.join(OUT, "skin.json"), "w"), indent=1)
    for k, v in info.items():
        print(k, v["size"], v.get("sliceCenter"))


main()
