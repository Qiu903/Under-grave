#!/usr/bin/env python3
"""程序化生成全部像素贴图，纯标准库，不依赖任何素材包。

运行：python tools/gen_art.py
输出：art/*.png（RGBA，最近邻采样）

贴图分工：
  tile_*     可平铺地块（地板 / 砖墙 / 石块）
  player_*   四个角色的俯视贴图（朝 +X，武器在右侧）
  enemy_*    十种敌人（朝 +X，游戏里会朝玩家旋转）
  boss_*     三个首领（正立，不旋转）
  barrel / chest / portal / altar / turret / pedestal  场景道具
  glow / spark / ring / smoke / vignette               特效底图
"""
import math
import os
import random
import struct
import zlib

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "art")

INK = (20, 18, 27, 255)


# ============================================================
#  PNG 画布
# ============================================================

class Canvas(object):
    def __init__(self, w, h):
        self.w = w
        self.h = h
        self.px = bytearray(w * h * 4)

    # ---- 基础 ----
    def blend(self, x, y, col):
        if x < 0 or y < 0 or x >= self.w or y >= self.h:
            return
        i = (y * self.w + x) * 4
        sr, sg, sb, sa = col[0], col[1], col[2], col[3] if len(col) > 3 else 255
        if sa <= 0:
            return
        if sa >= 255:
            self.px[i] = sr
            self.px[i + 1] = sg
            self.px[i + 2] = sb
            self.px[i + 3] = 255
            return
        da = self.px[i + 3]
        a = sa / 255.0
        na = a + (da / 255.0) * (1.0 - a)
        if na <= 0.0001:
            return
        dr, dg, db = self.px[i], self.px[i + 1], self.px[i + 2]
        r = (sr * a + dr * (da / 255.0) * (1.0 - a)) / na
        g = (sg * a + dg * (da / 255.0) * (1.0 - a)) / na
        b = (sb * a + db * (da / 255.0) * (1.0 - a)) / na
        self.px[i] = int(max(0, min(255, r)))
        self.px[i + 1] = int(max(0, min(255, g)))
        self.px[i + 2] = int(max(0, min(255, b)))
        self.px[i + 3] = int(max(0, min(255, na * 255.0)))

    def clear(self):
        for i in range(len(self.px)):
            self.px[i] = 0

    # ---- 形状 ----
    def rect(self, x, y, w, h, col):
        for yy in range(int(y), int(y + h)):
            for xx in range(int(x), int(x + w)):
                self.blend(xx, yy, col)

    def rect_line(self, x, y, w, h, col, t=1):
        self.rect(x, y, w, t, col)
        self.rect(x, y + h - t, w, t, col)
        self.rect(x, y, t, h, col)
        self.rect(x + w - t, y, t, h, col)

    def circle(self, cx, cy, r, col):
        r2 = r * r
        for y in range(int(math.floor(cy - r - 1)), int(math.ceil(cy + r + 1))):
            for x in range(int(math.floor(cx - r - 1)), int(math.ceil(cx + r + 1))):
                dx = x + 0.5 - cx
                dy = y + 0.5 - cy
                if dx * dx + dy * dy <= r2:
                    self.blend(x, y, col)

    def ellipse(self, cx, cy, rx, ry, col):
        if rx <= 0 or ry <= 0:
            return
        for y in range(int(math.floor(cy - ry - 1)), int(math.ceil(cy + ry + 1))):
            for x in range(int(math.floor(cx - rx - 1)), int(math.ceil(cx + rx + 1))):
                dx = (x + 0.5 - cx) / rx
                dy = (y + 0.5 - cy) / ry
                if dx * dx + dy * dy <= 1.0:
                    self.blend(x, y, col)

    def ring(self, cx, cy, r, thick, col):
        ro = r
        ri = max(0.0, r - thick)
        for y in range(int(math.floor(cy - ro - 1)), int(math.ceil(cy + ro + 1))):
            for x in range(int(math.floor(cx - ro - 1)), int(math.ceil(cx + ro + 1))):
                dx = x + 0.5 - cx
                dy = y + 0.5 - cy
                d = math.sqrt(dx * dx + dy * dy)
                if ri <= d <= ro:
                    self.blend(x, y, col)

    def poly(self, pts, col):
        if len(pts) < 3:
            return
        ys = [p[1] for p in pts]
        y0 = int(math.floor(min(ys)))
        y1 = int(math.ceil(max(ys)))
        n = len(pts)
        for y in range(y0, y1):
            cy = y + 0.5
            xs = []
            for i in range(n):
                x1, y1p = pts[i][0], pts[i][1]
                x2, y2p = pts[(i + 1) % n][0], pts[(i + 1) % n][1]
                if (y1p <= cy < y2p) or (y2p <= cy < y1p):
                    t = (cy - y1p) / (y2p - y1p)
                    xs.append(x1 + (x2 - x1) * t)
            xs.sort()
            for i in range(0, len(xs) - 1, 2):
                xa = int(math.floor(xs[i] + 0.5))
                xb = int(math.ceil(xs[i + 1] - 0.5))
                for x in range(xa, xb + 1):
                    self.blend(x, y, col)

    def line(self, x0, y0, x1, y1, col, width=1.0):
        x0 = float(x0)
        y0 = float(y0)
        x1 = float(x1)
        y1 = float(y1)
        hw = width * 0.5
        for y in range(int(math.floor(min(y0, y1) - hw - 1)),
                       int(math.ceil(max(y0, y1) + hw + 1))):
            for x in range(int(math.floor(min(x0, x1) - hw - 1)),
                           int(math.ceil(max(x0, x1) + hw + 1))):
                px = x + 0.5
                py = y + 0.5
                dx = x1 - x0
                dy = y1 - y0
                l2 = dx * dx + dy * dy
                if l2 <= 0.0001:
                    d = math.hypot(px - x0, py - y0)
                else:
                    t = max(0.0, min(1.0, ((px - x0) * dx + (py - y0) * dy) / l2))
                    d = math.hypot(px - (x0 + t * dx), py - (y0 + t * dy))
                if d <= hw:
                    self.blend(x, y, col)

    def polyline(self, pts, col, width=1.5, closed=False):
        n = len(pts)
        last = n if closed else n - 1
        for i in range(last):
            a = pts[i]
            b = pts[(i + 1) % n]
            self.line(a[0], a[1], b[0], b[1], col, width)

    def glow(self, cx, cy, r, col, strength=1.0):
        for y in range(int(math.floor(cy - r - 1)), int(math.ceil(cy + r + 1))):
            for x in range(int(math.floor(cx - r - 1)), int(math.ceil(cx + r + 1))):
                d = math.hypot(x + 0.5 - cx, y + 0.5 - cy)
                if d > r:
                    continue
                f = 1.0 - d / r
                a = int(max(0, min(255, col[3] * strength * f * f)))
                self.blend(x, y, (col[0], col[1], col[2], a))

    def noise(self, rng, amp=6, only_opaque=True):
        for y in range(self.h):
            for x in range(self.w):
                i = (y * self.w + x) * 4
                if only_opaque and self.px[i + 3] < 128:
                    continue
                d = rng.randint(-amp, amp)
                self.px[i] = max(0, min(255, self.px[i] + d))
                self.px[i + 1] = max(0, min(255, self.px[i + 1] + d))
                self.px[i + 2] = max(0, min(255, self.px[i + 2] + d))

    def outline(self, col=INK, diag=True):
        src = bytes(self.px)
        w = self.w
        h = self.h

        def opaque(x, y):
            if x < 0 or y < 0 or x >= w or y >= h:
                return False
            return src[(y * w + x) * 4 + 3] > 40

        for y in range(h):
            for x in range(w):
                i = (y * w + x) * 4
                if src[i + 3] > 40:
                    continue
                near = (opaque(x - 1, y) or opaque(x + 1, y)
                        or opaque(x, y - 1) or opaque(x, y + 1))
                if not near and diag:
                    near = (opaque(x - 1, y - 1) or opaque(x + 1, y - 1)
                            or opaque(x - 1, y + 1) or opaque(x + 1, y + 1))
                if near:
                    self.px[i] = col[0]
                    self.px[i + 1] = col[1]
                    self.px[i + 2] = col[2]
                    self.px[i + 3] = 255


# ============================================================
#  颜色工具
# ============================================================

def clampi(v):
    return max(0, min(255, int(round(v))))


def C(r, g, b, a=255):
    return (clampi(r), clampi(g), clampi(b), a)


def _a(c):
    return c[3] if len(c) > 3 else 255


def mix(a, b, t):
    return C(a[0] + (b[0] - a[0]) * t,
             a[1] + (b[1] - a[1]) * t,
             a[2] + (b[2] - a[2]) * t,
             _a(a) + (_a(b) - _a(a)) * t)


def shade(c, f, a=255):
    return C(c[0] * f, c[1] * f, c[2] * f, min(a, _a(c)))


def lighten(c, t):
    return mix(c, (255, 255, 255, 255), t)


def darken(c, t):
    return mix(c, (0, 0, 0, 255), t)


def alpha(c, a):
    return (c[0], c[1], c[2], int(max(0, min(255, a))))


# ============================================================
#  输出
# ============================================================

def write_png(name, canvas):
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, name + ".png")

    raw = bytearray()
    for y in range(canvas.h):
        raw.append(0)
        raw += canvas.px[y * canvas.w * 4:(y + 1) * canvas.w * 4]

    def chunk(tag, data):
        return (struct.pack(">I", len(data)) + tag + data
                + struct.pack(">I", zlib.crc32(tag + data) & 0xffffffff))

    ihdr = struct.pack(">IIBBBBB", canvas.w, canvas.h, 8, 6, 0, 0, 0)
    png = (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr)
           + chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b""))
    with open(path, "wb") as f:
        f.write(png)
    print("wrote art/%s.png  %dx%d" % (name, canvas.w, canvas.h))


# ============================================================
#  可平铺地块
# ============================================================

def tile_floor():
    """近白灰的“细节遮罩”：颜色由房间 tint 乘出来，一张图适配所有房型。"""
    c = Canvas(64, 64)
    base = (232, 234, 240)
    c.rect(0, 0, 64, 64, base)
    rng = random.Random(11)
    c.noise(rng, 9, False)
    for i in range(26):
        x = rng.randint(2, 61)
        y = rng.randint(2, 61)
        d = rng.choice([1, 2])
        c.rect(x, y, d, d, C(base[0] - 18, base[1] - 18, base[2] - 18, 70))
    # 缝：让 64 网格有“石板”感
    seam = (176, 180, 192, 255)
    c.rect(0, 0, 64, 1, seam)
    c.rect(0, 0, 1, 64, seam)
    c.rect(0, 63, 64, 1, C(160, 164, 176, 255))
    c.rect(63, 0, 1, 64, C(160, 164, 176, 255))
    c.rect(1, 1, 62, 2, C(255, 255, 255, 90))
    # 裂缝只留极淡的两道短痕，避免 64px 平铺后出现“满屏同一条虫”的重复感
    for i in range(2):
        x = rng.randint(10, 46)
        y = rng.randint(8, 34)
        pts = [(x, y)]
        for k in range(3):
            x += rng.randint(-4, 5)
            y += rng.randint(4, 7)
            pts.append((x, y))
        c.polyline(pts, C(168, 172, 184, 90), 1.0)
    # 苔点 / 磨损
    for i in range(7):
        x = rng.randint(3, 60)
        y = rng.randint(3, 60)
        c.rect(x, y, 2, 1, C(198, 205, 196, 120))
    for i in range(4):
        x = rng.randint(3, 56)
        y = rng.randint(3, 56)
        c.rect(x, y, rng.randint(2, 5), 1, C(255, 255, 255, 60))
    return c


def tile_wall():
    c = Canvas(64, 64)
    c.rect(0, 0, 64, 64, (20, 23, 32, 255))
    rng = random.Random(23)
    row_h = 16
    brick_w = 32
    for row in range(4):
        y = row * row_h
        off = 16 if row % 2 else 0
        for bx in range(-brick_w, 64 + brick_w, brick_w):
            x = bx + off
            jitter = rng.randint(-8, 8)
            base = C(62 + jitter, 70 + jitter, 90 + jitter)
            c.rect(x + 1, y + 1, brick_w - 2, row_h - 2, base)
            c.rect(x + 2, y + 2, brick_w - 4, 2, lighten(base, 0.20))
            c.rect(x + 2, y + row_h - 4, brick_w - 4, 2, darken(base, 0.28))
            c.rect(x + 2, y + 2, 2, row_h - 4, alpha(lighten(base, 0.12), 110))
            c.rect(x + brick_w - 4, y + 2, 2, row_h - 4, alpha(darken(base, 0.22), 150))
            if rng.random() < 0.5:
                cx = x + rng.randint(7, brick_w - 9)
                cy = y + rng.randint(5, row_h - 7)
                c.line(cx, cy, cx + rng.randint(3, 7), cy + rng.randint(-2, 3),
                       alpha((16, 18, 26, 255), 110), 1.0)
    return c


def tile_stone():
    c = Canvas(64, 64)
    c.rect(0, 0, 64, 64, (58, 60, 72, 255))
    rng = random.Random(31)
    for i in range(9):
        x = rng.randint(-10, 54)
        y = rng.randint(-10, 54)
        w = rng.randint(16, 40)
        h = rng.randint(14, 36)
        f = rng.uniform(0.82, 1.14)
        col = shade((58, 60, 72), f)
        c.rect(x, y, w, h, col)
    c.noise(rng, 10, False)
    c.rect(0, 0, 64, 3, alpha(lighten((58, 60, 72), 0.25), 170))
    c.rect(0, 61, 64, 3, alpha(darken((58, 60, 72), 0.35), 170))
    for i in range(3):
        x = rng.randint(6, 50)
        y = rng.randint(6, 46)
        pts = [(x, y)]
        for k in range(3):
            x += rng.randint(-7, 8)
            y += rng.randint(3, 7)
            pts.append((x, y))
        c.polyline(pts, C(34, 36, 46, 190), 1.2)
    # 青苔
    for i in range(5):
        x = rng.randint(2, 58)
        y = rng.randint(2, 58)
        c.rect(x, y, rng.randint(1, 3), rng.randint(1, 2), C(64, 92, 78, 120))
    return c


# ============================================================
#  角色（俯视，朝 +X）
# ============================================================

def gun(c, y, metal, barrel_len=16, tip=44):
    # 枪身 + 握把 + 枪口
    c.rect(30, y - 2, barrel_len, 4, metal)
    c.rect(30, y - 2, barrel_len, 1, lighten(metal, 0.35))
    c.rect(30, y + 1, barrel_len, 1, darken(metal, 0.30))
    c.rect(tip - 3, y - 3, 3, 6, darken(metal, 0.15))
    c.rect(33, y + 2, 3, 6, darken(metal, 0.35))
    c.rect(34, y + 2, 1, 5, alpha((240, 240, 255, 255), 90))


def player(pid):
    c = Canvas(48, 48)
    cx, cy = 24.0, 24.0

    palettes = {
        "knight": (C(206, 162, 70), C(140, 100, 34), C(252, 222, 142), C(196, 214, 232), C(186, 54, 58)),
        "mage": (C(86, 104, 200), C(48, 60, 138), C(152, 174, 255), C(58, 68, 150), C(112, 232, 255)),
        "assassin": (C(56, 184, 156), C(26, 112, 96), C(132, 240, 210), C(28, 74, 74), C(30, 60, 66)),
        "engineer": (C(220, 132, 62), C(152, 82, 34), C(255, 192, 122), C(148, 158, 174), C(90, 200, 220)),
    }
    base, dark, lig, metal, accent = palettes[pid]

    # 背后的披风 / 背包
    c.ellipse(cx - 3.0, cy, 13.5, 12.5, dark)
    if pid == "assassin":
        c.poly([(14, 18), (3, 10), (6, 22), (2, 30), (15, 30)], darken(base, 0.12))
    if pid == "engineer":
        c.rect(7, 18, 9, 13, darken(metal, 0.25))
        c.rect(8, 19, 7, 3, metal)
        c.rect(10, 24, 3, 5, accent)

    # 身体
    c.ellipse(cx, cy, 11.5, 11.0, base)
    # 底部阴影 / 顶部高光
    c.ellipse(cx + 2.0, cy + 4.0, 9.0, 7.0, alpha(dark, 95))
    c.ellipse(cx - 2.5, cy - 3.0, 7.5, 6.0, alpha(lig, 85))
    c.ellipse(cx - 4.5, cy - 5.0, 3.2, 2.4, alpha((255, 255, 255, 255), 110))

    # 肩甲
    c.circle(cx - 5.0, cy - 10.0, 4.6, lig)
    c.circle(cx - 5.0, cy - 10.0, 4.6, alpha(dark, 60))
    c.circle(cx - 5.0, cy + 10.0, 4.6, lig)
    c.circle(cx - 5.0, cy + 10.0, 4.6, alpha(dark, 60))

    # 头部 / 头盔
    if pid == "knight":
        c.circle(cx, cy, 7.0, metal)
        c.circle(cx - 0.8, cy - 1.2, 5.6, lighten(metal, 0.18))
        c.rect(26, 21, 4, 6, C(40, 48, 62, 255))          # 面甲
        c.rect(28, 22, 2, 1, accent)
        c.poly([(22, 14), (20, 4), (27, 11)], accent)      # 盔缨
        c.rect(8, 15, 8, 18, C(72, 96, 130, 255))          # 盾
        c.rect(8, 15, 8, 18, alpha(lighten(metal, 0.1), 120))
        c.rect(11, 20, 2, 9, lighten(metal, 0.25))
        c.rect(9, 23, 6, 2, lighten(metal, 0.25))
    elif pid == "mage":
        # 尖帽（俯视：帽檐 + 帽尖偏后）
        c.ellipse(cx - 1.0, cy, 11.0, 10.0, dark)
        c.circle(cx - 3.0, cy, 6.2, base)
        c.poly([(cx - 4, cy - 6), (cx - 12, cy - 1), (cx - 5, cy + 7)], lighten(base, 0.12))
        c.circle(cx - 3.0, cy, 2.2, accent)
        # 法杖：右侧能量球代替枪管
        c.line(29, 24, 37, 24, C(120, 92, 58, 255), 2.6)
        c.glow(38, 24, 7.0, (120, 236, 255, 210), 1.0)
        c.circle(38, 24, 3.4, C(210, 250, 255, 255))
    elif pid == "assassin":
        c.circle(cx, cy, 6.8, darken(base, 0.18))
        c.ellipse(cx + 1.0, cy, 5.2, 4.8, C(18, 26, 30, 255))   # 兜帽阴影
        c.rect(26, 22, 2, 5, accent)                            # 眼缝
        # 围巾
        c.poly([(16, 20), (5, 15), (2, 23), (14, 27)], accent)
        c.poly([(12, 26), (3, 32), (13, 31)], darken(accent, 0.2))
        # 短刃
        c.poly([(33, 22), (43, 22), (43, 26), (33, 26)], lighten(metal, 0.55))
        c.rect(32, 23, 2, 2, darken(metal, 0.4))
    else:
        c.circle(cx, cy, 7.0, metal)
        c.circle(cx - 1.0, cy - 1.0, 5.6, lighten(metal, 0.15))
        c.rect(27, 20, 3, 3, C(34, 42, 52, 255))                # 护目镜
        c.rect(27, 25, 3, 3, C(34, 42, 52, 255))
        c.rect(28, 20, 2, 1, accent)
        c.rect(28, 25, 2, 1, accent)

    gun(c, 24, C(150, 158, 172, 255), 16 if pid != "mage" else 0)
    if pid == "knight":
        c.rect(31, 22, 14, 1, C(226, 232, 246, 255))
    c.outline(INK)
    return c


# ============================================================
#  敌人（朝 +X）
# ============================================================

def enemy(kind):
    c = Canvas(44, 44)
    cx, cy = 22.0, 22.0

    if kind == "slime":
        base = C(198, 72, 72)
        c.ellipse(cx, cy + 2, 15.5, 13.5, darken(base, 0.45))
        c.ellipse(cx, cy, 15.0, 13.0, base)
        c.ellipse(cx - 3.0, cy - 3.0, 11.0, 8.5, lighten(base, 0.10))
        c.ellipse(cx - 5.0, cy - 6.0, 4.6, 3.2, alpha((255, 255, 255, 255), 150))
        c.rect(16, 34, 3, 4, alpha(base, 210))
        c.rect(26, 35, 3, 3, alpha(base, 180))
        c.ellipse(cx + 5.0, cy - 4.0, 3.0, 3.6, C(30, 20, 26, 255))
        c.ellipse(cx + 5.0, cy + 5.0, 3.0, 3.6, C(30, 20, 26, 255))
        c.circle(cx + 6.0, cy - 5.0, 1.0, C(255, 255, 255, 230))
        c.circle(cx + 6.0, cy + 4.0, 1.0, C(255, 255, 255, 230))
        c.line(26, 30, 30, 32, C(60, 26, 30, 220), 1.6)

    elif kind == "shooter":
        base = C(160, 88, 210)
        c.circle(cx, cy, 15.0, darken(base, 0.40))
        c.circle(cx, cy, 14.0, base)
        c.ring(cx, cy, 15.0, 3.0, darken(base, 0.30))
        c.circle(cx - 3.0, cy - 3.0, 10.0, lighten(base, 0.10))
        c.rect(25, 18, 12, 8, C(34, 28, 48, 255))
        c.rect(28, 20, 7, 4, C(255, 92, 122, 255))
        c.rect(29, 21, 4, 2, C(255, 220, 230, 255))
        c.ring(cx, cy, 11.0, 1.2, alpha(C(255, 220, 255, 255), 110))
        c.rect(21, 6, 2, 6, darken(base, 0.3))
        c.circle(22, 6, 2.0, C(255, 120, 140, 255))

    elif kind == "rusher":
        base = C(240, 132, 56)
        c.poly([(9, 9), (9, 35), (39, 22)], darken(base, 0.45))
        c.poly([(10, 11), (10, 33), (37, 22)], base)
        c.poly([(10, 11), (10, 21), (28, 22)], lighten(base, 0.18))
        c.rect(5, 15, 5, 4, C(90, 60, 44, 255))
        c.rect(5, 25, 5, 4, C(90, 60, 44, 255))
        c.circle(4, 17, 2.0, C(255, 196, 90, 210))
        c.circle(4, 27, 2.0, C(255, 196, 90, 210))
        c.ellipse(25, 22, 3.4, 2.0, C(40, 20, 20, 255))
        c.rect(36, 20, 4, 4, C(255, 230, 170, 255))

    elif kind == "bomber":
        base = C(238, 208, 74)
        pts = []
        for i in range(10):
            a = -math.pi / 2 + math.pi * 2 * i / 10
            r = 16.0 if i % 2 == 0 else 9.0
            pts.append((cx + math.cos(a) * r, cy + 4 + math.sin(a) * r))
        c.poly(pts, darken(base, 0.45))
        inner = [(p[0], p[1] - 1.0) for p in pts]
        c.poly(inner, base)
        c.circle(cx - 3, cy - 2, 7.0, alpha(lighten(base, 0.18), 170))
        c.circle(cx - 5, cy - 5, 3.0, alpha((255, 255, 255, 255), 170))
        c.ellipse(cx + 4, cy, 2.6, 3.2, C(40, 26, 18, 255))
        c.ellipse(cx - 1, cy - 8, 2.6, 3.2, C(40, 26, 18, 255))
        c.line(22, 6, 24, 1, C(96, 80, 60, 255), 2.0)
        c.circle(24, 2, 2.4, C(255, 150, 60, 255))
        c.circle(24, 2, 1.2, C(255, 240, 180, 255))

    elif kind == "sniper":
        base = C(112, 190, 236)
        c.poly([(22, 2), (42, 22), (22, 42), (2, 22)], darken(base, 0.45))
        c.poly([(22, 5), (39, 22), (22, 39), (5, 22)], base)
        c.poly([(22, 8), (34, 22), (22, 36), (10, 22)], lighten(base, 0.12))
        c.line(22, 22, 43, 22, C(40, 52, 66, 255), 2.0)
        c.circle(22, 22, 4.2, C(30, 40, 54, 255))
        c.circle(22, 22, 2.0, C(255, 86, 92, 255))
        c.line(22, 10, 22, 14, C(255, 255, 255, 180), 1.0)
        c.line(38, 4, 42, 8, alpha(C(210, 245, 255, 255), 160), 1.2)

    elif kind == "orbit":
        base = C(206, 128, 230)
        pts = []
        for i in range(6):
            a = math.pi / 6 + math.pi * 2 * i / 6
            pts.append((cx + math.cos(a) * 15.0, cy + math.sin(a) * 15.0))
        c.poly(pts, darken(base, 0.45))
        pts2 = [(cx + (p[0] - cx) * 0.88, cy + (p[1] - cy) * 0.88) for p in pts]
        c.poly(pts2, base)
        c.ring(cx, cy, 9.0, 2.0, lighten(base, 0.25))
        c.circle(cx, cy, 4.0, C(255, 230, 255, 255))
        for i in range(3):
            a = math.pi * 2 * i / 3
            c.circle(cx + math.cos(a) * 18.0, cy + math.sin(a) * 18.0, 2.2, C(250, 170, 255, 230))

    elif kind == "summoner":
        base = C(108, 208, 112)
        c.rect(7, 7, 30, 30, darken(base, 0.45))
        c.rect(9, 9, 26, 26, base)
        c.rect(9, 9, 26, 4, lighten(base, 0.16))
        c.rect(9, 31, 26, 4, darken(base, 0.20))
        c.ring(cx, cy, 9.0, 1.6, C(230, 255, 220, 210))
        c.circle(cx, cy, 3.6, C(240, 255, 230, 255))
        for dx, dy in [(-9, -9), (9, -9), (-9, 9), (9, 9)]:
            c.circle(cx + dx, cy + dy, 2.2, C(180, 255, 160, 235))
        c.rect(27, 19, 5, 2, C(30, 50, 34, 255))
        c.rect(27, 24, 5, 2, C(30, 50, 34, 255))

    elif kind == "tank":
        base = C(116, 122, 142)
        pts = []
        for i in range(8):
            a = math.pi / 8 + math.pi * 2 * i / 8
            pts.append((cx + math.cos(a) * 16.0, cy + math.sin(a) * 16.0))
        c.poly(pts, darken(base, 0.45))
        pts2 = [(cx + (p[0] - cx) * 0.9, cy + (p[1] - cy) * 0.9) for p in pts]
        c.poly(pts2, base)
        c.rect(12, 12, 20, 6, lighten(base, 0.18))
        c.rect(12, 28, 20, 6, darken(base, 0.22))
        c.rect(14, 14, 16, 16, darken(base, 0.10))
        c.rect(19, 19, 8, 8, C(30, 34, 44, 255))
        c.rect(21, 21, 4, 3, C(255, 96, 92, 255))
        for dx, dy in [(-11, -11), (11, -11), (-11, 11), (11, 11)]:
            c.circle(cx + dx, cy + dy, 1.6, lighten(base, 0.35))

    elif kind == "warden":
        base = C(86, 184, 224)
        pts = []
        for i in range(6):
            a = math.pi / 6 + math.pi * 2 * i / 6
            pts.append((cx + math.cos(a) * 15.0, cy + math.sin(a) * 15.0))
        c.poly(pts, darken(base, 0.45))
        pts2 = [(cx + (p[0] - cx) * 0.88, cy + (p[1] - cy) * 0.88) for p in pts]
        c.poly(pts2, base)
        # 盾形纹章
        c.poly([(15, 16), (29, 16), (29, 25), (22, 33), (15, 25)], C(226, 244, 255, 255))
        c.poly([(17, 18), (27, 18), (27, 24), (22, 29), (17, 24)], C(58, 140, 200, 255))
        c.circle(22, 22, 3.0, C(190, 245, 255, 255))
        c.line(22, 17, 22, 27, alpha(C(230, 255, 255, 255), 190), 1.0)

    else:  # hexer
        base = C(176, 122, 232)
        pts = []
        for i in range(5):
            a = -math.pi / 2 + math.pi * 2 * i / 5
            pts.append((cx + math.cos(a) * 16.0, cy + math.sin(a) * 16.0))
        c.poly(pts, darken(base, 0.45))
        pts2 = [(cx + (p[0] - cx) * 0.86, cy + (p[1] - cy) * 0.86) for p in pts]
        c.poly(pts2, base)
        c.poly([(12, 16), (22, 6), (32, 16), (22, 30)], darken(base, 0.28))
        c.circle(cx, cy - 1, 5.0, C(24, 16, 36, 255))
        c.circle(cx + 1.0, cy - 1, 1.6, C(220, 170, 255, 255))
        c.circle(cx - 3.0, cy - 1, 1.6, C(220, 170, 255, 255))
        c.ring(cx, cy, 12.0, 1.0, alpha(C(236, 190, 255, 255), 120))
        c.line(31, 10, 37, 4, C(140, 108, 88, 255), 2.0)
        c.circle(38, 3, 2.6, C(220, 140, 255, 255))

    c.outline(INK)
    return c


# ============================================================
#  首领（正立）
# ============================================================

def boss_guardian():
    c = Canvas(128, 128)
    cx, cy = 64.0, 64.0
    base = C(216, 76, 92)
    # 尖刺
    for i in range(8):
        a = math.pi / 8 + math.pi * 2 * i / 8
        d = (math.cos(a), math.sin(a))
        p1 = (cx + d[0] * 46, cy + d[1] * 46)
        p2 = (cx + math.cos(a - 0.10) * 60, cy + math.sin(a - 0.10) * 60)
        p3 = (cx + math.cos(a + 0.10) * 60, cy + math.sin(a + 0.10) * 60)
        c.poly([p1, p2, p3], darken(base, 0.45))
    # 主体
    pts = []
    for i in range(8):
        a = math.pi / 8 + math.pi * 2 * i / 8
        pts.append((cx + math.cos(a) * 48.0, cy + math.sin(a) * 48.0))
    c.poly(pts, darken(base, 0.50))
    pts2 = [(cx + (p[0] - cx) * 0.92, cy + (p[1] - cy) * 0.92) for p in pts]
    c.poly(pts2, base)
    # 装甲片
    c.poly([(30, 30), (64, 18), (98, 30), (98, 60), (64, 70), (30, 60)], lighten(base, 0.10))
    c.poly([(30, 66), (64, 76), (98, 66), (98, 92), (64, 108), (30, 92)], darken(base, 0.16))
    c.rect(26, 56, 8, 18, darken(base, 0.35))
    c.rect(94, 56, 8, 18, darken(base, 0.35))
    # 左右炮
    c.rect(6, 54, 18, 16, C(76, 82, 96, 255))
    c.rect(6, 54, 18, 5, C(120, 128, 146, 255))
    c.rect(2, 58, 6, 8, C(40, 44, 54, 255))
    c.rect(104, 54, 18, 16, C(76, 82, 96, 255))
    c.rect(104, 54, 18, 5, C(120, 128, 146, 255))
    c.rect(120, 58, 6, 8, C(40, 44, 54, 255))
    # 核心
    c.circle(cx, cy, 24.0, C(30, 18, 28, 255))
    c.circle(cx, cy, 19.0, C(120, 30, 44, 255))
    c.glow(cx, cy, 24.0, (255, 120, 90, 180), 1.0)
    c.circle(cx, cy, 12.0, C(255, 168, 96, 255))
    c.circle(cx, cy, 6.0, C(255, 246, 214, 255))
    # 眼
    c.ellipse(cx - 22, cy - 14, 7.0, 4.6, C(255, 240, 210, 255))
    c.ellipse(cx + 22, cy - 14, 7.0, 4.6, C(255, 240, 210, 255))
    c.circle(cx - 20, cy - 14, 2.2, C(40, 20, 26, 255))
    c.circle(cx + 24, cy - 14, 2.2, C(40, 20, 26, 255))
    # 铆钉
    for x, y in [(34, 44), (94, 44), (34, 84), (94, 84)]:
        c.circle(x, y, 2.4, C(220, 226, 240, 220))
    c.outline(INK)
    return c


def boss_twins():
    c = Canvas(128, 128)
    base = C(244, 126, 58)
    cy = 68.0
    for cx in (44.0, 84.0):
        c.circle(cx, cy + 4, 32.0, darken(base, 0.52))
        c.circle(cx, cy, 31.0, base)
        c.circle(cx - 8, cy - 9, 22.0, lighten(base, 0.14))
        # 熔岩裂纹
        pts = [(cx - 18, cy - 10), (cx - 8, cy - 2), (cx - 12, cy + 10), (cx, cy + 18)]
        c.polyline(pts, C(255, 226, 120, 235), 2.0)
        c.circle(cx + 8, cy - 12, 3.0, C(255, 244, 190, 255))
    # 融合处
    c.ellipse(64, 74, 16.0, 22.0, lighten(base, 0.20))
    c.circle(64, 68, 11.0, C(255, 194, 92, 255))
    c.glow(64, 68, 20.0, (255, 190, 80, 170), 1.0)
    c.circle(64, 68, 5.0, C(255, 250, 226, 255))
    # 双眼
    c.ellipse(38, 56, 6.4, 8.0, C(40, 22, 18, 255))
    c.ellipse(90, 56, 6.4, 8.0, C(40, 22, 18, 255))
    c.circle(40, 53, 2.0, C(255, 236, 180, 255))
    c.circle(92, 53, 2.0, C(255, 236, 180, 255))
    # 底部碎岩
    for x in (24, 50, 78, 104):
        c.poly([(x, 100), (x + 7, 92), (x + 14, 101), (x + 6, 108)], C(96, 74, 66, 255))
    c.outline(INK)
    return c


def boss_eye():
    c = Canvas(128, 128)
    cx, cy = 64.0, 64.0
    base = C(150, 78, 220)
    # 触须
    for i in range(10):
        a = math.pi * 2 * i / 10
        p1 = (cx + math.cos(a) * 46, cy + math.sin(a) * 46)
        p2 = (cx + math.cos(a + 0.10) * 62, cy + math.sin(a + 0.10) * 62)
        p3 = (cx + math.cos(a - 0.10) * 62, cy + math.sin(a - 0.10) * 62)
        c.poly([p1, p2, p3], darken(base, 0.45))
    c.circle(cx, cy, 55.0, darken(base, 0.52))
    c.circle(cx, cy, 53.0, base)
    c.circle(cx - 6, cy - 8, 42.0, lighten(base, 0.16))
    # 眼白
    c.circle(cx, cy, 40.0, C(236, 238, 250, 255))
    c.circle(cx - 8, cy - 10, 28.0, C(255, 255, 255, 255))
    # 虹膜
    c.circle(cx + 4, cy + 2, 22.0, C(120, 44, 190, 255))
    c.ring(cx + 4, cy + 2, 22.0, 3.0, C(66, 24, 110, 255))
    c.circle(cx + 4, cy + 2, 13.0, C(56, 16, 88, 255))
    c.circle(cx + 4, cy + 2, 7.0, C(10, 4, 18, 255))
    c.circle(cx - 3, cy - 5, 4.0, C(255, 255, 255, 235))
    # 血丝
    for i in range(7):
        a = math.pi * 2 * i / 7 + 0.3
        x0 = cx + math.cos(a) * 34
        y0 = cy + math.sin(a) * 34
        x1 = cx + math.cos(a + 0.18) * 24
        y1 = cy + math.sin(a + 0.18) * 24
        c.line(x0, y0, x1, y1, C(196, 92, 120, 120), 1.0)
    c.outline(INK)
    return c


# ============================================================
#  场景道具
# ============================================================

def barrel():
    c = Canvas(40, 48)
    base = C(168, 62, 48)
    c.ellipse(20, 44, 15.0, 4.0, C(0, 0, 0, 90))
    # 桶身
    c.rect(7, 8, 26, 36, darken(base, 0.45))
    c.rect(8, 8, 24, 36, base)
    c.rect(10, 9, 7, 34, lighten(base, 0.16))
    c.rect(28, 9, 4, 34, darken(base, 0.22))
    # 顶底
    c.ellipse(20, 8, 12.0, 4.2, C(96, 88, 86, 255))
    c.ellipse(20, 8, 9.5, 3.0, C(60, 56, 60, 255))
    c.ellipse(20, 44, 12.0, 3.6, C(84, 76, 74, 255))
    # 铁箍
    for y in (16, 35):
        c.rect(7, y, 26, 3, C(86, 92, 104, 255))
        c.rect(7, y, 26, 1, C(140, 148, 162, 255))
    # 警示条
    c.rect(8, 24, 24, 7, C(236, 190, 62, 255))
    for i in range(-2, 7):
        x = 8 + i * 5
        c.line(x, 31, x + 5, 24, C(56, 40, 24, 255), 2.0)
    # 呼吸灯
    c.circle(20, 12, 2.2, C(255, 196, 90, 255))
    c.outline(INK)
    return c


def chest():
    c = Canvas(64, 56)
    wood = C(126, 88, 46)
    dark = C(82, 54, 30)
    gold = C(232, 190, 78)
    c.ellipse(32, 52, 26.0, 3.6, C(0, 0, 0, 90))
    # 箱体
    c.rect(6, 24, 52, 27, dark)
    c.rect(7, 25, 50, 25, wood)
    for x in (16, 32, 48):
        c.rect(x, 25, 2, 25, alpha(dark, 150))
    # 盖
    c.poly([(6, 24), (10, 12), (32, 7), (54, 12), (58, 24)], C(96, 64, 36, 255))
    c.poly([(8, 22), (12, 14), (32, 9), (52, 14), (56, 22)], wood)
    c.rect(8, 20, 48, 4, gold)
    # 铁件
    for x in (13, 47):
        c.rect(x, 11, 4, 38, C(90, 96, 110, 255))
        c.rect(x, 11, 1, 38, C(146, 152, 168, 255))
    # 锁
    c.rect(27, 26, 10, 12, gold)
    c.rect(30, 29, 4, 5, C(72, 52, 22, 255))
    c.circle(32, 34, 1.6, C(72, 52, 22, 255))
    c.rect(6, 24, 52, 2, alpha(C(255, 224, 150, 255), 120))
    c.outline(INK)
    return c


def portal():
    c = Canvas(128, 128)
    cx, cy = 64.0, 64.0
    c.glow(cx, cy, 62.0, (90, 200, 255, 70), 1.0)
    c.ring(cx, cy, 56.0, 3.0, C(80, 170, 240, 150))
    c.ring(cx, cy, 44.0, 4.0, C(120, 220, 255, 200))
    c.ring(cx, cy, 32.0, 3.0, C(190, 240, 255, 220))
    # 旋涡弧
    for i in range(3):
        a0 = math.pi * 2 * i / 3
        pts = []
        for k in range(12):
            a = a0 + k * 0.16
            r = 50.0 - k * 3.0
            pts.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
        c.polyline(pts, alpha(C(210, 248, 255, 255), 170 - i * 30), 2.0)
    c.circle(cx, cy, 10.0, C(235, 252, 255, 245))
    c.circle(cx, cy, 4.0, C(255, 255, 255, 255))
    return c


def altar():
    c = Canvas(88, 96)
    cx = 44.0
    stone = C(92, 94, 110)
    dark = C(52, 54, 68)
    c.ellipse(cx, 90, 36.0, 5.0, C(0, 0, 0, 100))
    # 台基
    c.poly([(10, 88), (78, 88), (70, 74), (18, 74)], darken(stone, 0.35))
    c.poly([(18, 74), (70, 74), (64, 62), (24, 62)], stone)
    c.rect(20, 62, 48, 4, lighten(stone, 0.15))
    # 立柱
    c.poly([(30, 62), (58, 62), (54, 34), (34, 34)], darken(stone, 0.12))
    c.poly([(33, 34), (55, 34), (52, 30), (36, 30)], lighten(stone, 0.12))
    # 悬浮符文环
    c.ring(cx, 26, 22.0, 2.2, alpha(C(255, 190, 120, 255), 190))
    c.ring(cx, 26, 14.0, 1.6, alpha(C(255, 230, 190, 255), 140))
    for i in range(6):
        a = math.pi * 2 * i / 6
        c.circle(cx + math.cos(a) * 22, 26 + math.sin(a) * 22, 1.8, C(255, 236, 190, 230))
    c.glow(cx, 26, 18.0, (255, 190, 110, 120), 1.0)
    # 双色宝石
    c.poly([(cx - 8, 20), (cx, 12), (cx + 8, 20), (cx, 28)], C(240, 84, 92, 255))
    c.poly([(cx - 5, 20), (cx, 16), (cx + 5, 20), (cx, 24)], C(255, 200, 190, 255))
    c.circle(cx, 26, 3.0, C(255, 246, 220, 255))
    c.outline(INK)
    return c


def turret():
    c = Canvas(40, 40)
    base = C(196, 128, 78)
    c.ellipse(20, 34, 12.0, 4.0, C(0, 0, 0, 95))
    c.circle(20, 22, 13.0, darken(base, 0.45))
    c.circle(20, 21, 11.5, base)
    c.circle(18, 18, 7.5, lighten(base, 0.16))
    c.rect(12, 12, 16, 4, C(120, 80, 54, 255))
    c.rect(14, 26, 12, 5, C(74, 52, 38, 255))
    # 炮管
    c.rect(26, 18, 14, 6, C(120, 128, 142, 255))
    c.rect(26, 18, 14, 2, C(176, 184, 198, 255))
    c.rect(37, 17, 3, 8, C(70, 76, 90, 255))
    # 核心灯
    c.circle(20, 21, 3.4, C(255, 196, 92, 255))
    c.circle(20, 21, 1.6, C(255, 250, 220, 255))
    c.outline(INK)
    return c


def pedestal():
    c = Canvas(80, 20)
    stone = C(60, 64, 80)
    c.rect(4, 4, 72, 14, darken(stone, 0.35))
    c.rect(6, 4, 68, 10, stone)
    c.rect(6, 4, 68, 2, lighten(stone, 0.30))
    c.rect(6, 13, 68, 3, C(34, 36, 48, 255))
    c.rect(4, 2, 72, 2, C(82, 88, 108, 255))
    return c


# ============================================================
#  特效底图
# ============================================================

def fx_glow():
    c = Canvas(64, 64)
    c.glow(32, 32, 31.0, (255, 255, 255, 255), 1.0)
    return c


def fx_spark():
    c = Canvas(16, 16)
    cx = cy = 8.0
    c.poly([(cx, 0), (cx + 2.2, cy - 2.2), (16, cy), (cx + 2.2, cy + 2.2),
            (cx, 16), (cx - 2.2, cy + 2.2), (0, cy), (cx - 2.2, cy - 2.2)],
           (255, 255, 255, 235))
    c.circle(cx, cy, 3.4, (255, 255, 255, 255))
    return c


def fx_ring():
    c = Canvas(64, 64)
    for r, a in [(30.0, 60), (29.0, 150), (28.0, 235), (27.0, 150), (26.0, 60)]:
        c.ring(32, 32, r, 1.1, (255, 255, 255, a))
    return c


def fx_smoke():
    c = Canvas(32, 32)
    rng = random.Random(77)
    for i in range(9):
        x = 16 + rng.randint(-6, 6)
        y = 16 + rng.randint(-6, 6)
        r = rng.randint(5, 9)
        c.glow(x, y, r, (220, 220, 230, 50), 1.0)
    return c


def fx_vignette():
    w, h = 320, 180
    c = Canvas(w, h)
    for y in range(h):
        for x in range(w):
            d = min(x, y, w - 1 - x, h - 1 - y)
            if d < 46:
                a = int((1.0 - d / 46.0) ** 1.6 * 150)
                c.blend(x, y, (0, 0, 0, a))
    return c


# ============================================================
#  v8：平铺视角（正立、不旋转）角色 / 敌人 / 首领
# ============================================================

def player_flat(pid):
    """正立小人，武器不再画进身体——枪由 player.gd 单独叠在手上。"""
    c = Canvas(64, 64)
    palettes = {
        "knight": (C(212, 168, 74), C(132, 94, 32), C(255, 226, 150), C(196, 214, 232), C(190, 56, 60)),
        "mage": (C(86, 104, 200), C(48, 60, 138), C(152, 174, 255), C(58, 68, 150), C(112, 232, 255)),
        "assassin": (C(56, 184, 156), C(26, 112, 96), C(132, 240, 210), C(28, 74, 74), C(30, 60, 66)),
        "engineer": (C(220, 132, 62), C(152, 82, 34), C(255, 192, 122), C(148, 158, 174), C(90, 200, 220)),
    }
    base, dark, lig, metal, accent = palettes[pid]
    boot = darken(dark, 0.35)

    # 背后：刺客披风 / 工程师气罐
    if pid == "assassin":
        c.poly([(24, 26), (4, 18), (9, 32), (2, 44), (23, 44)], darken(base, 0.16))
    if pid == "engineer":
        c.rect(9, 26, 10, 20, darken(metal, 0.42))
        c.rect(10, 28, 8, 6, metal)
        c.circle(14, 42, 3, accent)

    # 腿 / 靴
    c.rect(22, 43, 8, 14, dark)
    c.rect(34, 43, 8, 14, dark)
    c.rect(21, 55, 10, 5, boot)
    c.rect(33, 55, 10, 5, boot)

    # 躯干
    c.poly([(22, 26), (42, 26), (45, 47), (19, 47)], base)
    c.rect(20, 36, 24, 3, darken(base, 0.20))
    c.rect(30, 35, 4, 5, lig)

    # 手臂 / 手
    c.rect(14, 29, 7, 15, dark)
    c.rect(43, 29, 7, 15, dark)
    c.circle(17, 45, 4, lig)
    c.circle(47, 45, 4, lig)

    # 头 / 头盔
    if pid == "knight":
        c.circle(32, 16, 11, metal)
        c.circle(32, 14, 9, lighten(metal, 0.16))
        c.rect(25, 15, 14, 7, C(30, 38, 52))
        c.rect(27, 17, 10, 2, C(140, 210, 255))
        c.rect(31, 15, 2, 8, lighten(metal, 0.28))
        c.poly([(29, 5), (22, 0), (38, 3)], accent)
        c.poly([(25, 6), (18, 14), (28, 12)], darken(accent, 0.22))
        # 盾牌
        c.rect(6, 31, 11, 17, C(52, 74, 104))
        c.rect(8, 33, 7, 13, metal)
        c.rect(10, 35, 3, 9, lighten(metal, 0.35))
        c.rect(9, 38, 5, 2, lighten(metal, 0.35))
    elif pid == "mage":
        c.circle(32, 17, 11, dark)
        c.circle(32, 19, 8, C(22, 26, 46))
        c.circle(28, 19, 1.4, accent)
        c.circle(36, 19, 1.4, accent)
        c.poly([(20, 27), (44, 27), (49, 54), (15, 54)], lighten(base, 0.05))
        c.rect(20, 44, 24, 2, lig)
        c.circle(32, 30, 2.4, accent)
    elif pid == "assassin":
        c.circle(32, 16, 10, dark)
        c.circle(32, 18, 7, C(14, 22, 26))
        c.rect(27, 17, 4, 2, lig)
        c.rect(35, 17, 4, 2, lig)
        c.poly([(22, 26), (2, 18), (6, 26), (0, 34), (23, 32)], accent)
        c.poly([(12, 28), (4, 36), (18, 34)], darken(accent, 0.22))
        c.rect(26, 34, 12, 3, dark)
    else:
        c.circle(32, 16, 10, metal)
        c.circle(31, 14, 8, lighten(metal, 0.15))
        c.rect(23, 14, 18, 4, C(40, 48, 60))
        c.circle(28, 16, 2.6, accent)
        c.circle(37, 16, 2.6, accent)
        c.rect(23, 14, 18, 1, C(210, 240, 255))
        c.rect(18, 28, 3, 16, darken(metal, 0.2))
        c.rect(44, 28, 3, 16, darken(metal, 0.2))

    c.outline(INK)
    return c


def enemy_flat(kind):
    """正立怪物：平铺视角，游戏里只水平翻转、不旋转。"""
    c = Canvas(64, 64)

    if kind == "slime":
        base = C(198, 72, 72)
        c.ellipse(32, 43, 19.5, 16.5, darken(base, 0.45))
        c.ellipse(32, 41, 18, 15, base)
        c.ellipse(27, 34, 12, 8, lighten(base, 0.12))
        c.ellipse(24, 30, 4.5, 3.0, alpha((255, 255, 255, 255), 150))
        c.ellipse(26, 41, 3.2, 4.2, C(30, 20, 26, 255))
        c.ellipse(38, 41, 3.2, 4.2, C(30, 20, 26, 255))
        c.circle(27, 40, 1.1, C(255, 255, 255, 230))
        c.circle(39, 40, 1.1, C(255, 255, 255, 230))
        c.line(28, 50, 36, 50, C(70, 28, 32, 220), 1.6)
        c.rect(22, 55, 7, 3, alpha(base, 190))
        c.rect(36, 55, 7, 3, alpha(base, 170))

    elif kind == "shooter":
        base = C(160, 88, 210)
        c.circle(32, 30, 18, darken(base, 0.42))
        c.circle(32, 30, 16, base)
        c.ring(32, 30, 17, 3, darken(base, 0.30))
        c.circle(32, 30, 9, C(30, 24, 48, 255))
        c.circle(32, 30, 6, C(255, 92, 122, 255))
        c.circle(32, 30, 2.4, C(40, 10, 20, 255))
        c.circle(30, 28, 1.4, C(255, 240, 245, 255))
        c.poly([(14, 26), (4, 20), (8, 34)], darken(base, 0.2))
        c.poly([(50, 26), (60, 20), (56, 34)], darken(base, 0.2))
        c.rect(31, 47, 2, 7, darken(base, 0.3))
        c.circle(32, 55, 2.4, C(255, 120, 140, 255))

    elif kind == "rusher":
        base = C(240, 132, 56)
        c.poly([(10, 14), (10, 52), (54, 33)], darken(base, 0.45))
        c.poly([(12, 18), (12, 48), (50, 33)], base)
        c.poly([(14, 20), (14, 32), (38, 33)], lighten(base, 0.18))
        c.poly([(48, 28), (62, 33), (48, 38)], C(255, 226, 160, 255))
        c.ellipse(36, 30, 3.2, 4.0, C(40, 20, 20, 255))
        c.ellipse(36, 42, 3.2, 4.0, C(40, 20, 20, 255))
        c.rect(18, 50, 6, 7, C(92, 58, 40, 255))
        c.rect(34, 50, 6, 7, C(92, 58, 40, 255))
        c.rect(40, 33, 6, 2, C(255, 240, 190, 220))

    elif kind == "bomber":
        base = C(238, 208, 74)
        pts = []
        for i in range(12):
            a = -math.pi / 2 + math.pi * 2 * i / 12
            r = 20.0 if i % 2 == 0 else 11.0
            pts.append((32 + math.cos(a) * r, 38 + math.sin(a) * r))
        c.poly(pts, darken(base, 0.45))
        pts2 = [(32 + (p[0] - 32) * 0.92, 38 + (p[1] - 38) * 0.92) for p in pts]
        c.poly(pts2, base)
        c.circle(27, 33, 7, alpha(lighten(base, 0.18), 160))
        c.ellipse(27, 39, 2.8, 3.6, C(40, 26, 18, 255))
        c.ellipse(37, 39, 2.8, 3.6, C(40, 26, 18, 255))
        c.circle(28, 38, 1.0, C(255, 255, 255, 230))
        c.circle(38, 38, 1.0, C(255, 255, 255, 230))
        c.rect(20, 53, 7, 5, C(150, 118, 48, 255))
        c.rect(37, 53, 7, 5, C(150, 118, 48, 255))
        c.line(32, 18, 34, 7, C(96, 80, 60, 255), 2.0)
        c.glow(35, 5, 6, (255, 160, 60, 180), 1.0)
        c.circle(35, 5, 2.6, C(255, 190, 90, 255))

    elif kind == "sniper":
        base = C(112, 190, 236)
        c.poly([(32, 4), (54, 32), (32, 60), (10, 32)], darken(base, 0.45))
        c.poly([(32, 8), (50, 32), (32, 56), (14, 32)], base)
        c.poly([(32, 14), (43, 32), (32, 50), (21, 32)], lighten(base, 0.12))
        c.ellipse(32, 31, 5.0, 4.0, C(28, 38, 52, 255))
        c.circle(32, 31, 2.2, C(255, 86, 92, 255))
        c.circle(31, 30, 0.9, C(255, 245, 245, 255))
        c.line(40, 32, 60, 27, C(42, 54, 68, 255), 2.4)
        c.line(44, 30, 60, 27, C(180, 225, 245, 180), 1.0)
        c.line(32, 8, 32, 14, C(255, 255, 255, 170), 1.0)
        c.rect(29, 56, 3, 4, darken(base, 0.25))
        c.rect(35, 56, 3, 4, darken(base, 0.25))

    elif kind == "orbit":
        base = C(206, 128, 230)
        c.circle(32, 30, 22, alpha(darken(base, 0.3), 90))
        c.ring(32, 30, 20, 4, darken(base, 0.45))
        c.ring(32, 30, 15, 3, base)
        c.circle(32, 30, 9, C(30, 20, 44, 255))
        c.circle(32, 30, 5.2, C(255, 224, 255, 255))
        c.circle(32, 30, 2.2, C(80, 24, 100, 255))
        for i in range(3):
            a = math.pi * 2 * i / 3 + 0.4
            c.circle(32 + math.cos(a) * 23, 30 + math.sin(a) * 23, 2.8, C(250, 170, 255, 235))
        c.rect(31, 52, 2, 7, alpha(base, 190))

    elif kind == "summoner":
        base = C(108, 208, 112)
        c.poly([(18, 26), (46, 26), (51, 58), (13, 58)], darken(base, 0.45))
        c.poly([(20, 28), (44, 28), (48, 56), (16, 56)], base)
        c.circle(32, 20, 11, darken(base, 0.35))
        c.circle(32, 22, 8, C(20, 40, 28, 255))
        c.circle(28, 22, 1.6, C(210, 255, 200, 255))
        c.circle(36, 22, 1.6, C(210, 255, 200, 255))
        c.rect(12, 34, 7, 16, darken(base, 0.25))
        c.rect(45, 34, 7, 16, darken(base, 0.25))
        c.ring(32, 44, 8, 1.2, C(220, 255, 210, 170))
        c.circle(32, 44, 3.0, C(235, 255, 220, 255))
        for dx, dy in [(-19, -8), (19, -8), (-19, 10), (19, 10)]:
            c.circle(32 + dx, 40 + dy, 2.0, C(180, 255, 160, 220))

    elif kind == "tank":
        base = C(116, 122, 142)
        c.rect(18, 50, 10, 9, darken(base, 0.35))
        c.rect(36, 50, 10, 9, darken(base, 0.35))
        c.poly([(14, 24), (50, 24), (54, 52), (10, 52)], darken(base, 0.45))
        c.poly([(16, 26), (48, 26), (51, 50), (13, 50)], base)
        c.rect(12, 26, 10, 15, lighten(base, 0.15))
        c.rect(42, 26, 10, 15, lighten(base, 0.15))
        c.circle(32, 24, 8, darken(base, 0.3))
        c.rect(24, 22, 16, 6, C(34, 38, 48, 255))
        c.rect(27, 24, 10, 2, C(255, 96, 92, 255))
        c.rect(28, 33, 8, 13, C(30, 34, 44, 255))
        c.rect(30, 36, 4, 6, C(255, 120, 100, 255))
        c.rect(14, 40, 6, 3, lighten(base, 0.35))
        c.rect(44, 40, 6, 3, lighten(base, 0.35))

    elif kind == "warden":
        base = C(86, 184, 224)
        c.circle(32, 18, 12, alpha(C(210, 245, 255, 255), 60))
        c.rect(18, 50, 9, 8, darken(base, 0.35))
        c.rect(37, 50, 9, 8, darken(base, 0.35))
        c.poly([(18, 24), (46, 24), (50, 51), (14, 51)], darken(base, 0.45))
        c.poly([(20, 26), (44, 26), (47, 49), (17, 49)], base)
        c.circle(32, 22, 9, darken(base, 0.3))
        c.rect(26, 21, 12, 4, C(24, 50, 70, 255))
        c.rect(28, 22, 8, 1, C(190, 250, 255, 255))
        c.poly([(13, 28), (28, 28), (28, 47), (20, 55), (13, 47)], C(232, 248, 255, 255))
        c.poly([(15, 30), (26, 30), (26, 45), (20, 51), (15, 45)], C(58, 140, 200, 255))
        c.circle(20, 37, 3.0, C(190, 245, 255, 255))
        c.rect(38, 30, 8, 14, lighten(base, 0.18))

    else:  # hexer
        base = C(176, 122, 232)
        c.poly([(16, 30), (48, 30), (52, 58), (12, 58)], darken(base, 0.45))
        c.poly([(18, 32), (46, 32), (49, 56), (15, 56)], base)
        c.circle(32, 22, 10, darken(base, 0.35))
        c.circle(32, 24, 7, C(24, 16, 36, 255))
        c.circle(28, 24, 1.5, C(220, 170, 255, 255))
        c.circle(36, 24, 1.5, C(220, 170, 255, 255))
        # 尖帽
        c.poly([(15, 18), (33, 0), (49, 18)], darken(base, 0.28))
        c.poly([(18, 17), (33, 4), (45, 17)], base)
        c.ellipse(32, 18, 19, 4, darken(base, 0.4))
        # 法杖
        c.line(52, 20, 56, 54, C(140, 108, 88, 255), 2.2)
        c.glow(56, 16, 8, (220, 140, 255, 180), 1.0)
        c.circle(56, 16, 3.2, C(235, 190, 255, 255))
        c.rect(12, 34, 7, 14, darken(base, 0.25))

    c.outline(INK)
    return c


def boss_guardian_flat():
    c = Canvas(128, 128)
    base = C(152, 46, 54)
    dark = C(76, 24, 30)
    metal = C(150, 156, 172)
    # 腿
    c.rect(36, 96, 18, 26, dark)
    c.rect(74, 96, 18, 26, dark)
    c.rect(32, 116, 24, 8, darken(metal, 0.35))
    c.rect(72, 116, 24, 8, darken(metal, 0.35))
    # 躯干
    c.poly([(28, 40), (100, 40), (106, 104), (22, 104)], dark)
    c.poly([(31, 43), (97, 43), (101, 100), (27, 100)], base)
    c.rect(46, 60, 36, 30, C(52, 22, 26, 255))
    c.circle(64, 74, 13, C(255, 106, 72, 255))
    c.circle(64, 74, 7, C(255, 214, 150, 255))
    c.glow(64, 74, 26, (255, 120, 70, 120), 1.0)
    # 肩炮
    c.rect(14, 44, 20, 26, metal)
    c.rect(10, 54, 12, 12, darken(metal, 0.3))
    c.rect(96, 44, 20, 26, metal)
    c.rect(110, 54, 12, 12, darken(metal, 0.3))
    c.circle(22, 62, 5, C(255, 120, 80, 255))
    c.circle(110, 62, 5, C(255, 120, 80, 255))
    # 头
    c.circle(64, 30, 16, metal)
    c.circle(64, 28, 12, lighten(metal, 0.16))
    c.rect(52, 26, 24, 8, C(30, 32, 42, 255))
    c.rect(56, 28, 16, 2, C(255, 96, 92, 255))
    # 尖刺
    for x in (34, 52, 76, 94):
        c.poly([(x, 42), (x + 6, 26), (x + 12, 42)], darken(metal, 0.15))
    c.outline(INK)
    return c


def boss_twins_flat():
    c = Canvas(128, 128)
    base = C(238, 104, 40)
    dark = C(120, 42, 22)
    for cx in (42, 86):
        c.ellipse(cx, 84, 30, 34, dark)
        c.ellipse(cx, 80, 27, 31, base)
        c.ellipse(cx - 8, 68, 15, 11, C(255, 176, 74, 255))
        c.ellipse(cx - 6, 76, 5, 6, C(40, 18, 14, 255))
        c.ellipse(cx + 10, 76, 5, 6, C(40, 18, 14, 255))
        c.circle(cx - 5, 74, 1.6, C(255, 240, 180, 255))
        c.circle(cx + 11, 74, 1.6, C(255, 240, 180, 255))
        c.line(cx - 10, 96, cx + 8, 104, C(255, 190, 90, 200), 2.0)
        c.rect(cx - 18, 110, 12, 6, dark)
        c.rect(cx + 6, 110, 12, 6, dark)
        c.glow(cx, 80, 34, (255, 120, 50, 70), 1.0)
    c.outline(INK)
    return c


def boss_eye_flat():
    c = Canvas(128, 128)
    purple = C(148, 66, 200)
    dark = C(58, 26, 82)
    # 触手
    for i, x in enumerate((28, 44, 64, 84, 100)):
        sway = 10 if i % 2 == 0 else -8
        c.poly([(x - 6, 92), (x + 6, 92), (x + sway + 4, 120), (x + sway - 4, 120)], dark)
    # 眼体
    c.ellipse(64, 62, 44, 38, dark)
    c.ellipse(64, 60, 41, 35, C(226, 214, 236, 255))
    c.ellipse(64, 60, 34, 29, C(250, 246, 255, 255))
    c.circle(64, 60, 21, purple)
    c.circle(64, 60, 14, C(94, 32, 138, 255))
    c.circle(64, 60, 7, C(16, 8, 24, 255))
    c.circle(58, 53, 4, C(255, 255, 255, 235))
    # 血丝
    for a in (0.4, 1.4, 2.4, 3.4, 4.4, 5.4):
        x1 = 64 + math.cos(a) * 26
        y1 = 60 + math.sin(a) * 22
        x2 = 64 + math.cos(a) * 37
        y2 = 60 + math.sin(a) * 31
        c.line(x1, y1, x2, y2, alpha(C(180, 60, 92, 255), 150), 1.2)
    # 眼睑骨板
    c.poly([(20, 36), (40, 20), (64, 16), (88, 20), (108, 36), (96, 30), (64, 26), (32, 30)], darken(purple, 0.30))
    c.glow(64, 60, 52, (190, 90, 255, 55), 1.0)
    c.outline(INK)
    return c


# ============================================================
#  v8：24 把武器的独立皮肤（手上与地面共用）
# ============================================================

def gun_base(c, x0, x1, body, dark, metal, acc, barrel=8,
             grip=True, mag=False, stock=False, scope=False):
    if stock:
        c.poly([(x0 - 8, 10), (x0 + 1, 9), (x0 + 1, 16), (x0 - 7, 17)], dark)
    c.rect(x0, 9, x1 - x0, 7, body)
    c.rect(x0, 9, x1 - x0, 2, lighten(body, 0.22))
    c.rect(x1, 10, barrel, 3, metal)
    c.rect(x1 + barrel - 2, 10, 2, 3, dark)
    if grip:
        c.poly([(x0 + 8, 15), (x0 + 14, 15), (x0 + 12, 23), (x0 + 6, 23)], dark)
    if mag:
        c.rect(x0 + 11, 15, 5, 7, darken(metal, 0.28))
    if scope:
        c.rect(x0 + 3, 5, 10, 3, metal)
        c.rect(x0 + 5, 3, 6, 2, acc)


def weapon_art(wid):
    c = Canvas(48, 24)
    metal = C(154, 162, 178)
    dark = C(46, 50, 62)
    wood = C(120, 82, 46)

    if wid == "pistol":
        gun_base(c, 12, 27, metal, dark, metal, C(255, 220, 120), 8)
    elif wid == "smg":
        gun_base(c, 9, 31, C(70, 76, 92), dark, metal, C(120, 220, 255), 7, mag=True, stock=True)
    elif wid == "shotgun":
        gun_base(c, 7, 29, wood, dark, metal, C(255, 170, 80), 17, stock=True)
        c.rect(30, 14, 15, 2, darken(metal, 0.25))
    elif wid == "rifle":
        gun_base(c, 8, 33, C(76, 96, 72), dark, metal, C(255, 210, 110), 8, mag=True, stock=True)
    elif wid == "laser":
        gun_base(c, 9, 34, C(52, 112, 118), dark, C(140, 240, 230), C(120, 255, 240), 7)
        c.glow(44, 11, 7, (100, 255, 240, 170), 1.0)
    elif wid == "sniper":
        gun_base(c, 5, 37, C(92, 98, 116), dark, metal, C(190, 230, 255), 8, mag=True, stock=True, scope=True)
    elif wid == "rocket":
        c.rect(6, 8, 34, 10, C(84, 110, 70))
        c.rect(6, 8, 34, 3, C(140, 176, 108))
        c.rect(40, 9, 6, 8, dark)
        c.circle(45, 13, 3.4, C(255, 96, 64, 255))
        c.poly([(14, 18), (20, 18), (18, 23), (12, 23)], dark)
    elif wid == "boomerang":
        c.poly([(8, 6), (16, 4), (40, 16), (42, 20), (34, 22), (10, 12)], C(186, 196, 230))
        c.poly([(12, 8), (18, 7), (36, 17), (30, 18)], C(110, 126, 168))
        c.glow(40, 18, 6, (170, 200, 255, 120), 1.0)
    elif wid == "chain":
        c.rect(10, 10, 22, 5, C(66, 92, 130))
        for i in range(4):
            c.ring(13 + i * 5, 8, 4, 1.2, C(150, 210, 255))
        c.line(32, 12, 43, 6, C(180, 230, 255), 1.6)
        c.line(32, 12, 43, 18, C(180, 230, 255), 1.6)
        c.circle(43, 6, 2, C(230, 250, 255, 255))
        c.circle(43, 18, 2, C(230, 250, 255, 255))
        c.poly([(14, 15), (20, 15), (18, 22), (12, 22)], dark)
    elif wid == "homing":
        c.rect(8, 7, 30, 12, C(92, 66, 110))
        for y in (9, 12, 15):
            c.rect(38, y, 7, 2, metal)
        c.circle(45, 10, 2.0, C(255, 120, 200, 255))
        c.circle(45, 13, 2.0, C(255, 120, 200, 255))
        c.circle(45, 16, 2.0, C(255, 120, 200, 255))
        c.poly([(14, 19), (21, 19), (19, 23), (13, 23)], dark)
    elif wid == "flamer":
        c.rect(6, 8, 12, 13, C(120, 70, 46))
        c.rect(8, 9, 8, 3, C(200, 120, 70))
        c.rect(18, 10, 16, 5, C(88, 92, 104))
        c.rect(34, 9, 10, 2, dark)
        c.rect(34, 13, 10, 2, dark)
        c.circle(45, 12, 3.4, C(255, 150, 50, 255))
        c.glow(46, 12, 5, (255, 140, 40, 160), 1.0)
    elif wid == "gatling":
        c.rect(8, 9, 24, 8, C(96, 100, 112))
        c.circle(18, 16, 6, C(70, 74, 88))
        for y in (8, 11, 14, 17):
            c.rect(32, y, 15, 2, metal)
        c.poly([(12, 17), (18, 17), (16, 23), (10, 23)], dark)
    elif wid == "dualpistol":
        gun_base(c, 8, 20, metal, dark, metal, C(255, 220, 120), 6)
        gun_base(c, 20, 32, metal, dark, metal, C(255, 220, 120), 6)
        c.rect(18, 9, 2, 7, dark)
    elif wid == "nailgun":
        c.rect(10, 9, 24, 7, C(92, 100, 120))
        c.rect(10, 9, 24, 2, C(180, 188, 204))
        c.rect(34, 10, 9, 2, metal)
        for i in range(5):
            c.rect(13 + i * 4, 5, 2, 4, C(220, 226, 236))
        c.poly([(14, 16), (20, 16), (18, 22), (12, 22)], dark)
    elif wid == "crossbow":
        c.line(8, 12, 40, 12, wood, 2.4)
        c.poly([(8, 6), (12, 6), (30, 12), (12, 18), (8, 18)], dark)
        c.line(12, 6, 12, 18, C(220, 220, 230), 1.0)
        c.rect(38, 10, 8, 3, metal)
        c.poly([(16, 14), (22, 14), (20, 21), (14, 21)], dark)
    elif wid == "hmg":
        gun_base(c, 6, 34, C(78, 82, 94), dark, metal, C(255, 200, 100), 9, mag=True, stock=True)
        c.circle(20, 16, 7, C(64, 68, 80))
        c.line(16, 18, 12, 23, dark, 1.6)
        c.line(24, 18, 28, 23, dark, 1.6)
    elif wid == "frost":
        gun_base(c, 9, 31, C(92, 150, 180), dark, C(170, 240, 255), C(200, 250, 255), 8)
        c.poly([(38, 6), (44, 10), (40, 14), (46, 18), (39, 17), (36, 12)], C(210, 248, 255))
        c.glow(42, 12, 8, (120, 230, 255, 140), 1.0)
    elif wid == "wavegun":
        gun_base(c, 8, 28, C(56, 120, 112), dark, C(120, 220, 200), C(160, 255, 230), 6)
        c.ring(38, 12, 8, 2, C(150, 250, 230))
        c.circle(38, 12, 3, C(220, 255, 245, 255))
        c.glow(38, 12, 10, (100, 240, 210, 120), 1.0)
    elif wid == "venom":
        c.rect(6, 7, 11, 14, C(86, 112, 62))
        c.rect(8, 8, 7, 3, C(150, 200, 100))
        c.rect(17, 10, 17, 5, C(80, 98, 62))
        c.rect(33, 9, 10, 6, dark)
        c.circle(44, 12, 3.0, C(140, 230, 80, 255))
        c.poly([(14, 16), (20, 16), (18, 22), (12, 22)], dark)
    elif wid == "splitter":
        c.rect(8, 9, 22, 7, C(126, 84, 140))
        c.rect(30, 7, 8, 3, metal)
        c.rect(30, 11, 10, 2, metal)
        c.rect(30, 15, 8, 3, metal)
        c.poly([(12, 16), (18, 16), (16, 22), (10, 22)], dark)
        c.circle(40, 8, 2, C(255, 160, 255, 255))
        c.circle(42, 12, 2, C(255, 160, 255, 255))
        c.circle(40, 16, 2, C(255, 160, 255, 255))
    elif wid == "pulsar":
        c.rect(9, 9, 20, 7, C(88, 102, 160))
        for y in (7, 11, 15):
            c.rect(29, y, 12, 2, C(170, 200, 255))
        c.circle(43, 8, 2, C(230, 240, 255, 255))
        c.circle(45, 12, 2, C(230, 240, 255, 255))
        c.circle(43, 16, 2, C(230, 240, 255, 255))
        c.poly([(13, 16), (19, 16), (17, 22), (11, 22)], dark)
    elif wid == "tesla":
        c.rect(10, 10, 20, 6, C(66, 86, 120))
        for i in range(4):
            c.ring(14 + i * 5, 9, 4, 1.2, C(160, 210, 255))
        c.line(30, 12, 42, 6, C(190, 230, 255), 1.5)
        c.line(30, 12, 42, 18, C(190, 230, 255), 1.5)
        c.circle(43, 6, 2.4, C(230, 248, 255, 255))
        c.circle(43, 18, 2.4, C(230, 248, 255, 255))
        c.poly([(14, 15), (20, 15), (18, 22), (12, 22)], dark)
    elif wid == "lava":
        c.rect(5, 7, 32, 13, C(96, 44, 32))
        c.rect(5, 7, 32, 3, C(180, 72, 44))
        c.rect(37, 8, 7, 10, dark)
        c.circle(40, 13, 5, C(255, 120, 40, 255))
        c.circle(40, 13, 2.4, C(255, 230, 140, 255))
        c.glow(41, 13, 10, (255, 110, 30, 150), 1.0)
        c.poly([(12, 18), (19, 18), (17, 23), (10, 23)], dark)
    elif wid == "prism":
        c.rect(8, 10, 24, 5, C(120, 104, 160))
        c.poly([(32, 5), (43, 9), (35, 12), (45, 15), (34, 19), (30, 13)], C(230, 190, 255))
        c.glow(38, 12, 9, (230, 160, 255, 150), 1.0)
        c.poly([(12, 15), (18, 15), (16, 22), (10, 22)], dark)
    else:
        gun_base(c, 10, 30, metal, dark, metal, C(255, 220, 120), 8)

    c.outline(INK)
    return c


# ============================================================
#  v9：高分辨率正面立绘（96×96）
#  统一 2px 外轮廓、三阶明暗、左上受光、右下投影
# ============================================================

def _v9_outline(c):
    c.outline(INK)
    c.outline(INK)


def _v9_eye(c, x, y, iris=(70, 92, 120, 255), rx=3.8, ry=4.6, dx=0.0):
    c.ellipse(x, y, rx + 1.2, ry + 1.2, INK)
    c.ellipse(x, y, rx, ry, C(244, 240, 228))
    c.ellipse(x + dx, y + 1.6, rx * 0.58, ry * 0.62, iris)
    c.circle(x + dx - rx * 0.22, y + 0.2, 1.2, C(255, 255, 255, 230))


def _v9_boot(c, x, y, w, h, base):
    c.rect(x, y, w, h, base)
    c.rect(x, y, w, 2, lighten(base, 0.18))
    c.rect(x, y + h - 3, w, 3, darken(base, 0.35))
    c.rect(x - 1, y + h - 2, w + 3, 2, darken(base, 0.45))


def player_v9(pid):
    """96×96 正面立绘：大比例头部、清楚的手脚、2px 轮廓。"""
    c = Canvas(96, 96)

    palettes = {
        "knight": {
            "base": C(212, 164, 72), "light": C(255, 224, 142), "dark": C(118, 82, 30),
            "metal": C(174, 190, 210), "metal_l": C(232, 242, 255), "metal_d": C(78, 96, 122),
            "accent": C(188, 54, 60), "skin": C(246, 199, 158), "boot": C(72, 56, 44),
            "cape": C(142, 38, 46),
        },
        "mage": {
            "base": C(78, 86, 190), "light": C(142, 154, 255), "dark": C(34, 38, 100),
            "metal": C(222, 184, 92), "metal_l": C(255, 230, 160), "metal_d": C(122, 88, 34),
            "accent": C(104, 232, 255), "skin": C(238, 196, 166), "boot": C(44, 38, 74),
            "cape": C(48, 50, 120),
        },
        "assassin": {
            "base": C(38, 150, 128), "light": C(104, 232, 202), "dark": C(14, 64, 60),
            "metal": C(128, 142, 154), "metal_l": C(206, 220, 228), "metal_d": C(56, 64, 72),
            "accent": C(232, 96, 78), "skin": C(230, 186, 156), "boot": C(34, 38, 40),
            "cape": C(16, 82, 74),
        },
        "engineer": {
            "base": C(222, 128, 54), "light": C(255, 190, 118), "dark": C(118, 62, 24),
            "metal": C(150, 160, 176), "metal_l": C(224, 234, 244), "metal_d": C(66, 76, 92),
            "accent": C(92, 214, 232), "skin": C(242, 194, 154), "boot": C(62, 46, 34),
            "cape": C(68, 86, 106),
        },
    }
    p = palettes[pid]
    base, light, dark = p["base"], p["light"], p["dark"]
    metal, metal_l, metal_d = p["metal"], p["metal_l"], p["metal_d"]
    accent, skin, boot = p["accent"], p["skin"], p["boot"]

    # ---- 背后：披风 / 气罐 / 围巾 ----
    if pid == "knight":
        c.poly([(30, 40), (20, 72), (28, 88), (48, 82), (68, 88), (76, 72), (66, 40)], p["cape"])
        c.poly([(34, 46), (26, 72), (32, 82), (48, 78)], darken(p["cape"], 0.18))
    elif pid == "mage":
        c.poly([(31, 42), (22, 82), (34, 90), (48, 84), (62, 90), (74, 82), (65, 42)], p["cape"])
        c.poly([(36, 50), (30, 82), (40, 86), (48, 82)], darken(p["cape"], 0.20))
    elif pid == "assassin":
        c.poly([(28, 40), (4, 30), (10, 42), (2, 52), (26, 54)], p["accent"])
        c.poly([(8, 34), (2, 43), (12, 46), (22, 47)], darken(p["accent"], 0.22))
    elif pid == "engineer":
        c.rect(12, 42, 20, 30, metal_d)
        c.rect(14, 44, 16, 24, metal)
        c.rect(16, 46, 5, 18, metal_l)
        c.circle(22, 72, 4.5, accent)
        c.rect(30, 44, 7, 28, darken(metal_d, 0.2))

    # ---- 腿 / 靴 ----
    c.rect(34, 64, 12, 22, dark)
    c.rect(51, 64, 12, 22, dark)
    c.rect(36, 66, 3, 18, lighten(dark, 0.18))
    c.rect(53, 66, 3, 18, lighten(dark, 0.18))
    _v9_boot(c, 31, 84, 17, 8, boot)
    _v9_boot(c, 49, 84, 17, 8, boot)
    # 护膝
    c.rect(34, 72, 12, 5, metal_d if pid in ("knight", "engineer") else darken(base, 0.35))
    c.rect(51, 72, 12, 5, metal_d if pid in ("knight", "engineer") else darken(base, 0.35))
    c.rect(35, 73, 10, 1, metal_l if pid in ("knight", "engineer") else lighten(base, 0.2))
    c.rect(52, 73, 10, 1, metal_l if pid in ("knight", "engineer") else lighten(base, 0.2))

    # ---- 躯干 ----
    c.poly([(31, 41), (65, 41), (69, 67), (27, 67)], base)
    c.poly([(34, 43), (48, 43), (45, 65), (31, 65)], lighten(base, 0.08))
    c.poly([(54, 43), (64, 43), (66, 65), (52, 65)], darken(base, 0.10))
    c.rect(28, 61, 40, 5, darken(base, 0.35))
    c.rect(44, 59, 8, 9, metal_l if pid in ("knight", "engineer") else accent)
    c.rect(46, 61, 4, 5, darken(metal_d if pid in ("knight", "engineer") else accent, 0.35))

    # ---- 手臂 ----
    c.rect(19, 45, 11, 20, dark)
    c.rect(67, 45, 11, 20, dark)
    c.rect(21, 47, 3, 15, lighten(dark, 0.18))
    c.rect(69, 47, 3, 15, lighten(dark, 0.18))
    # 手 / 手套
    glove = metal_d if pid in ("knight", "engineer") else darken(skin, 0.18)
    c.circle(24, 68, 6.0, glove)
    c.circle(73, 68, 6.0, glove)
    c.circle(23, 66, 2.0, lighten(glove, 0.22))

    # ---- 头 ----
    if pid == "knight":
        # 脸
        c.ellipse(48, 27, 13, 13, skin)
        c.ellipse(48, 30, 10, 8, C(226, 172, 136))
        _v9_eye(c, 42, 28, C(70, 118, 150))
        _v9_eye(c, 55, 28, C(70, 118, 150))
        c.rect(46, 34, 5, 1, darken(skin, 0.35))
        # 头盔
        c.ellipse(48, 19, 17, 14, metal_d)
        c.ellipse(48, 17, 16, 12, metal)
        c.ellipse(45, 13, 11, 6, metal_l)
        c.rect(31, 20, 4, 15, metal_d)
        c.rect(62, 20, 4, 15, metal_d)
        c.rect(31, 23, 4, 2, lighten(metal, 0.25))
        c.rect(62, 23, 4, 2, lighten(metal, 0.25))
        # 面甲开口
        c.rect(35, 24, 27, 3, metal_d)
        c.rect(37, 26, 23, 9, C(38, 42, 48, 120))
        c.rect(35, 24, 2, 11, metal_l)
        c.rect(60, 24, 2, 11, metal_l)
        # 金冠 / 红缨
        c.rect(33, 18, 31, 4, p["metal"])
        c.rect(35, 18, 27, 1, metal_l)
        c.poly([(46, 8), (40, 0), (52, 4), (56, 0), (54, 10)], p["accent"])
        c.poly([(44, 8), (36, 4), (42, 12)], darken(p["accent"], 0.25))
        # 盾
        c.poly([(4, 47), (26, 43), (30, 52), (27, 76), (15, 84), (4, 76)], metal_d)
        c.poly([(6, 49), (24, 46), (27, 53), (24, 73), (15, 80), (6, 73)], C(58, 84, 126))
        c.poly([(8, 51), (22, 48), (24, 53), (22, 70), (15, 76), (8, 70)], C(84, 120, 164))
        c.rect(13, 52, 5, 22, p["metal"])
        c.rect(8, 59, 16, 5, p["metal"])
        c.circle(15, 64, 3.2, C(140, 220, 255, 220))

    elif pid == "mage":
        # 脸 + 兜帽阴影
        c.ellipse(48, 27, 13, 14, skin)
        _v9_eye(c, 42, 27, C(104, 232, 255), 3.6, 4.4)
        _v9_eye(c, 55, 27, C(104, 232, 255), 3.6, 4.4)
        c.rect(46, 34, 5, 1, darken(skin, 0.38))
        # 兜帽
        c.poly([(31, 20), (36, 8), (60, 8), (65, 20), (61, 36), (35, 36)], base)
        c.poly([(34, 20), (38, 11), (58, 11), (62, 20), (58, 33), (38, 33)], dark)
        c.poly([(35, 18), (39, 13), (44, 16), (42, 30)], darken(base, 0.22))
        c.rect(35, 15, 26, 2, p["metal"])
        # 尖帽
        c.poly([(23, 16), (48, 0), (73, 16)], darken(base, 0.28))
        c.poly([(27, 15), (48, 3), (69, 15)], base)
        c.poly([(34, 14), (48, 4), (49, 14)], lighten(base, 0.16))
        c.ellipse(48, 16, 27, 5, dark)
        c.ellipse(48, 15, 25, 4, base)
        c.rect(27, 14, 42, 2, p["metal"])
        # 星星
        c.poly([(60, 8), (62, 3), (64, 8), (69, 10), (64, 12), (62, 17), (60, 12), (55, 10)], accent)
        # 法袍前襟
        c.poly([(34, 66), (62, 66), (68, 88), (28, 88)], base)
        c.poly([(46, 66), (50, 66), (52, 88), (44, 88)], dark)
        c.rect(30, 84, 36, 3, p["metal"])
        c.circle(48, 58, 3.4, accent)
        c.ring(48, 58, 5, 1, alpha(accent, 180))
        # 漂浮符文
        for i in range(3):
            a = math.pi * 2 * i / 3 + 0.4
            c.circle(24 + math.cos(a) * 8, 58 + math.sin(a) * 8, 2.0, alpha(accent, 210))

    elif pid == "assassin":
        # 脸
        c.ellipse(48, 27, 13, 13, skin)
        _v9_eye(c, 42, 27, C(80, 220, 180), 3.2, 4.0)
        _v9_eye(c, 55, 27, C(80, 220, 180), 3.2, 4.0)
        # 面罩
        c.poly([(36, 30), (60, 30), (58, 40), (38, 40)], dark)
        c.rect(37, 32, 22, 2, darken(base, 0.18))
        # 兜帽
        c.poly([(32, 22), (38, 8), (58, 8), (64, 22), (58, 38), (38, 38)], base)
        c.poly([(35, 21), (40, 11), (56, 11), (61, 21), (56, 34), (40, 34)], dark)
        c.poly([(36, 20), (41, 13), (48, 17), (47, 34)], darken(base, 0.20))
        c.poly([(64, 18), (74, 8), (70, 22)], base)
        c.rect(40, 17, 16, 2, lighten(base, 0.18))
        # 胸甲皮带
        c.poly([(36, 44), (44, 44), (52, 66), (44, 66)], darken(metal_d, 0.2))
        c.rect(43, 46, 4, 3, metal_l)
        # 腰间匕首
        c.line(35, 62, 28, 58, metal_d, 3)
        c.line(61, 62, 68, 58, metal_d, 3)
        c.circle(28, 58, 2, p["metal"])
        c.circle(68, 58, 2, p["metal"])

    else:  # engineer
        # 脸
        c.ellipse(48, 27, 13, 13, skin)
        _v9_eye(c, 42, 28, C(70, 110, 140))
        _v9_eye(c, 55, 28, C(70, 110, 140))
        c.rect(45, 34, 6, 2, C(120, 74, 48))
        # 头发
        c.poly([(34, 20), (37, 9), (59, 9), (63, 20), (58, 17), (38, 17)], C(92, 62, 38))
        c.poly([(36, 15), (42, 11), (55, 11), (58, 15)], C(132, 92, 54))
        # 护目镜
        c.rect(34, 13, 28, 6, metal_d)
        c.circle(41, 16, 4.2, metal)
        c.circle(55, 16, 4.2, metal)
        c.circle(41, 16, 2.6, accent)
        c.circle(55, 16, 2.6, accent)
        c.circle(40, 15, 1.0, C(240, 255, 255))
        c.circle(54, 15, 1.0, C(240, 255, 255))
        c.rect(45, 13, 7, 2, metal_l)
        # 胡茬
        c.rect(40, 33, 16, 2, alpha(C(86, 58, 40, 255), 130))
        # 肩带
        c.poly([(30, 42), (38, 42), (34, 66), (27, 66)], darken(metal_d, 0.1))
        c.rect(31, 48, 3, 3, p["metal"])
        # 工具腰带
        c.rect(28, 60, 40, 5, C(74, 48, 32))
        c.rect(45, 59, 7, 8, metal)
        c.rect(47, 61, 3, 4, darken(metal, 0.35))
        c.line(60, 62, 67, 58, metal_d, 2)
        c.circle(67, 58, 2.4, metal)

    _v9_outline(c)
    return c



def main():
    write_png("tile_floor", tile_floor())
    write_png("tile_wall", tile_wall())
    write_png("tile_stone", tile_stone())

    for pid in ("knight", "mage", "assassin", "engineer"):
        write_png("player_" + pid, player_flat(pid))

    for kind in ("slime", "shooter", "rusher", "bomber", "sniper",
                 "orbit", "summoner", "tank", "warden", "hexer"):
        write_png("enemy_" + kind, enemy_flat(kind))

    write_png("boss_guardian", boss_guardian_flat())
    write_png("boss_twins", boss_twins_flat())
    write_png("boss_eye", boss_eye_flat())

    for wid in ("pistol", "smg", "shotgun", "rifle", "laser", "sniper",
                "rocket", "boomerang", "chain", "homing", "flamer", "gatling",
                "dualpistol", "nailgun", "crossbow", "hmg", "frost", "wavegun",
                "venom", "splitter", "pulsar", "tesla", "lava", "prism"):
        write_png("weapon_" + wid, weapon_art(wid))

    write_png("barrel", barrel())
    write_png("chest", chest())
    write_png("portal", portal())
    write_png("altar", altar())
    write_png("turret", turret())
    write_png("pedestal", pedestal())

    write_png("fx_glow", fx_glow())
    write_png("fx_spark", fx_spark())
    write_png("fx_ring", fx_ring())
    write_png("fx_smoke", fx_smoke())
    write_png("fx_vignette", fx_vignette())

    print("done")


if __name__ == "__main__":
    main()
