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
    # v10：缩小眼白、放大虹膜，加黑色瞳孔和高光，避免大眼白“呆头鹅”感
    c.ellipse(x, y, rx + 1.3, ry + 1.3, INK)
    c.ellipse(x, y, rx * 0.88, ry * 0.88, C(238, 232, 218))
    c.ellipse(x + dx, y + 0.5, rx * 0.66, ry * 0.72, iris)
    c.circle(x + dx, y + 0.8, rx * 0.26, C(20, 18, 24, 235))
    c.circle(x + dx - rx * 0.22, y - ry * 0.18, 1.2, C(255, 255, 255, 235))


def _v9_boot(c, x, y, w, h, base):
    c.rect(x, y, w, h, base)
    c.rect(x, y, w, 2, lighten(base, 0.18))
    c.rect(x, y + h - 3, w, 3, darken(base, 0.35))
    c.rect(x - 1, y + h - 2, w + 3, 2, darken(base, 0.45))


def player_v9(pid):
    """96×96 正面立绘：宽肩窄腰、外露手臂、清楚的手套与靴子。"""
    c = Canvas(96, 96)

    palettes = {
        "knight": {
            "base": C(214, 166, 74), "light": C(255, 226, 148), "dark": C(118, 82, 30),
            "metal": C(176, 192, 212), "metal_l": C(234, 244, 255), "metal_d": C(76, 94, 120),
            "accent": C(190, 56, 62), "skin": C(246, 199, 158), "boot": C(72, 56, 44),
            "cape": C(138, 38, 46),
        },
        "mage": {
            "base": C(80, 88, 192), "light": C(144, 156, 255), "dark": C(34, 38, 100),
            "metal": C(224, 186, 94), "metal_l": C(255, 232, 164), "metal_d": C(122, 88, 34),
            "accent": C(104, 232, 255), "skin": C(238, 196, 166), "boot": C(44, 38, 74),
            "cape": C(46, 48, 118),
        },
        "assassin": {
            "base": C(38, 150, 128), "light": C(104, 232, 202), "dark": C(14, 64, 60),
            "metal": C(132, 146, 158), "metal_l": C(208, 222, 230), "metal_d": C(56, 64, 72),
            "accent": C(232, 96, 78), "skin": C(230, 186, 156), "boot": C(34, 38, 40),
            "cape": C(16, 82, 74),
        },
        "engineer": {
            "base": C(224, 130, 54), "light": C(255, 192, 120), "dark": C(118, 62, 24),
            "metal": C(152, 162, 178), "metal_l": C(226, 236, 246), "metal_d": C(66, 76, 92),
            "accent": C(92, 214, 232), "skin": C(242, 194, 154), "boot": C(62, 46, 34),
            "cape": C(68, 86, 106),
        },
    }
    p = palettes[pid]
    base, light, dark = p["base"], p["light"], p["dark"]
    metal, metal_l, metal_d = p["metal"], p["metal_l"], p["metal_d"]
    accent, skin, boot = p["accent"], p["skin"], p["boot"]

    # ---------- 背后饰件 ----------
    if pid == "knight":
        c.poly([(31, 42), (19, 72), (27, 88), (48, 81), (69, 88), (77, 72), (65, 42)], p["cape"])
        c.poly([(35, 47), (27, 72), (32, 82), (48, 77)], darken(p["cape"], 0.20))
        c.line(26, 74, 32, 84, alpha(light, 70), 1.5)
    elif pid == "mage":
        c.poly([(31, 42), (23, 84), (34, 90), (48, 84), (62, 90), (73, 84), (65, 42)], p["cape"])
        c.poly([(37, 50), (31, 84), (40, 87), (48, 83)], darken(p["cape"], 0.22))
        c.circle(48, 46, 3.0, alpha(accent, 120))
    elif pid == "assassin":
        c.poly([(30, 40), (6, 31), (9, 40), (2, 47), (24, 52)], p["accent"])
        c.poly([(8, 35), (4, 41), (14, 45), (24, 46)], darken(p["accent"], 0.22))
        c.line(9, 37, 22, 43, lighten(p["accent"], 0.25), 1.2)
    elif pid == "engineer":
        c.rect(13, 43, 18, 29, metal_d)
        c.rect(15, 45, 14, 23, metal)
        c.rect(17, 47, 4, 17, metal_l)
        c.circle(22, 72, 4.0, accent)
        c.circle(20.5, 70.5, 1.4, C(240, 255, 255))
        c.rect(30, 45, 6, 27, darken(metal_d, 0.2))
        c.rect(31, 49, 4, 2, metal_l)

    # ---------- 腿：锥形大腿 + 收窄小腿 ----------
    c.poly([(33, 65), (46, 65), (45, 79), (43, 85), (35, 85), (32, 77)], dark)
    c.poly([(50, 65), (63, 65), (64, 77), (61, 85), (53, 85), (51, 79)], dark)
    c.poly([(35, 66), (39, 66), (38, 83), (35, 82)], lighten(dark, 0.16))
    c.poly([(52, 66), (56, 66), (55, 83), (52, 82)], lighten(dark, 0.16))
    c.rect(33, 72, 13, 4, darken(dark, 0.35))
    c.rect(50, 72, 13, 4, darken(dark, 0.35))
    c.rect(34, 72, 11, 1, lighten(base, 0.18))
    c.rect(51, 72, 11, 1, lighten(base, 0.18))
    # 靴
    c.poly([(31, 82), (45, 82), (47, 91), (29, 91)], boot)
    c.poly([(51, 82), (65, 82), (67, 91), (49, 91)], boot)
    c.rect(30, 88, 17, 3, darken(boot, 0.35))
    c.rect(49, 88, 17, 3, darken(boot, 0.35))
    c.rect(31, 82, 13, 2, lighten(boot, 0.22))
    c.rect(51, 82, 13, 2, lighten(boot, 0.22))

    # ---------- 躯干：宽肩窄腰 ----------
    c.poly([(30, 41), (66, 41), (69, 53), (63, 67), (33, 67), (27, 53)], base)
    c.poly([(33, 43), (47, 43), (45, 65), (31, 65), (29, 53)], lighten(base, 0.10))
    c.poly([(53, 43), (63, 43), (67, 53), (65, 65), (51, 65)], darken(base, 0.12))
    c.line(29, 48, 33, 62, alpha(light, 90), 2)
    # 腰带
    c.rect(31, 61, 34, 6, darken(base, 0.38))
    c.rect(31, 61, 34, 2, lighten(base, 0.10))
    c.rect(45, 59, 8, 9, metal_l if pid in ("knight", "engineer") else accent)
    c.rect(47, 61, 4, 5, darken(metal_d if pid in ("knight", "engineer") else accent, 0.40))
    # 颈
    c.rect(43, 36, 10, 7, skin)
    c.rect(43, 40, 10, 3, darken(skin, 0.25))

    # ---------- 手臂：上臂外扩，前臂内收 ----------
    c.poly([(29, 43), (23, 46), (19, 58), (21, 66), (27, 64), (30, 52)], dark)
    c.poly([(21, 58), (18, 68), (25, 70), (28, 64)], darken(dark, 0.10))
    c.poly([(67, 43), (73, 46), (77, 58), (75, 66), (69, 64), (66, 52)], dark)
    c.poly([(75, 58), (78, 68), (71, 70), (68, 64)], darken(dark, 0.10))
    c.poly([(25, 49), (22, 57), (24, 63), (27, 59)], lighten(dark, 0.20))
    c.poly([(71, 49), (74, 57), (72, 63), (69, 59)], lighten(dark, 0.20))
    # 护腕
    c.rect(18, 62, 10, 4, metal_d if pid in ("knight", "engineer") else darken(base, 0.30))
    c.rect(68, 62, 10, 4, metal_d if pid in ("knight", "engineer") else darken(base, 0.30))
    c.rect(19, 62, 8, 1, metal_l if pid in ("knight", "engineer") else lighten(base, 0.2))
    c.rect(69, 62, 8, 1, metal_l if pid in ("knight", "engineer") else lighten(base, 0.2))
    # 手 / 手套
    glove = metal_d if pid in ("knight", "engineer") else darken(base, 0.22)
    c.circle(22, 68, 4.6, glove)
    c.circle(74, 68, 4.6, glove)
    c.circle(20.8, 66.5, 1.6, lighten(glove, 0.25))
    c.circle(72.8, 66.5, 1.6, lighten(glove, 0.25))
    # 肩甲
    c.ellipse(29, 43, 9, 7, dark)
    c.ellipse(67, 43, 9, 7, dark)
    c.ellipse(29, 42, 7.5, 5.5, lighten(base, 0.14))
    c.ellipse(67, 42, 7.5, 5.5, lighten(base, 0.14))

    # ---------- 头 ----------
    if pid == "knight":
        c.ellipse(48, 26, 13, 14, skin)
        c.ellipse(48, 30, 11, 9, C(226, 172, 136))
        c.circle(35, 27, 3, skin)
        c.circle(61, 27, 3, skin)
        _v9_eye(c, 42, 27, C(70, 118, 150), 3.4, 4.2)
        _v9_eye(c, 55, 27, C(70, 118, 150), 3.4, 4.2)
        c.rect(45, 33, 7, 1, darken(skin, 0.38))
        c.rect(46, 36, 5, 1, darken(skin, 0.30))
        # 头盔：只盖住额头和两侧
        c.ellipse(48, 18, 17, 13, metal_d)
        c.ellipse(48, 16, 16, 11, metal)
        c.ellipse(44, 13, 10, 5, metal_l)
        c.rect(31, 19, 4, 17, metal_d)
        c.rect(62, 19, 4, 17, metal_d)
        c.rect(31, 21, 3, 12, metal)
        c.rect(62, 21, 3, 12, metal)
        c.rect(34, 17, 29, 4, metal_d)
        c.rect(35, 18, 27, 2, metal_l)
        c.rect(33, 20, 30, 2, p["metal"])
        # 鼻梁护片，不遮眼
        c.rect(46, 21, 5, 10, metal_d)
        c.rect(47, 22, 2, 8, metal_l)
        # 红缨
        c.poly([(46, 9), (39, 0), (53, 5), (57, 0), (55, 11)], p["accent"])
        c.poly([(45, 9), (36, 5), (43, 13)], darken(p["accent"], 0.25))
        # 盾（左手外侧）
        c.poly([(3, 46), (24, 42), (29, 52), (26, 76), (13, 84), (3, 76)], metal_d)
        c.poly([(5, 48), (22, 45), (26, 53), (23, 73), (13, 79), (5, 73)], C(58, 84, 126))
        c.poly([(7, 50), (20, 47), (23, 53), (21, 70), (13, 75), (7, 70)], C(86, 122, 166))
        c.rect(11, 51, 5, 22, p["metal"])
        c.rect(6, 58, 16, 5, p["metal"])
        c.circle(13.5, 63, 3.2, C(150, 226, 255))

    elif pid == "mage":
        # 兜帽先画，脸后画，避免整张脸被罩黑
        c.poly([(29, 22), (35, 8), (61, 8), (67, 22), (61, 40), (35, 40)], base)
        c.poly([(33, 22), (38, 12), (58, 12), (63, 22), (58, 36), (38, 36)], dark)
        c.ellipse(48, 27, 11, 12, skin)
        c.ellipse(48, 31, 9, 8, C(218, 172, 146))
        c.circle(37, 27, 2.6, skin)
        c.circle(59, 27, 2.6, skin)
        _v9_eye(c, 43, 27, C(104, 232, 255), 3.4, 4.2)
        _v9_eye(c, 54, 27, C(104, 232, 255), 3.4, 4.2)
        c.rect(46, 34, 5, 1, darken(skin, 0.38))
        # 兜帽边缘压在脸侧
        c.poly([(34, 20), (37, 16), (39, 34), (35, 36)], base)
        c.poly([(62, 20), (59, 16), (57, 34), (61, 36)], base)
        c.rect(35, 18, 26, 2, p["metal"])
        # 尖帽
        c.poly([(22, 16), (48, 0), (74, 16)], darken(base, 0.28))
        c.poly([(26, 15), (48, 3), (70, 15)], base)
        c.poly([(34, 14), (48, 4), (49, 14)], lighten(base, 0.18))
        c.ellipse(48, 16, 27, 5, dark)
        c.ellipse(48, 15, 25, 4, base)
        c.rect(27, 14, 42, 2, p["metal"])
        c.poly([(61, 9), (63, 4), (65, 9), (70, 11), (65, 13), (63, 18), (61, 13), (56, 11)], accent)
        # 法袍前襟 + 腰带
        c.poly([(36, 63), (60, 63), (68, 86), (28, 86)], base)
        c.poly([(45, 63), (51, 63), (53, 86), (43, 86)], dark)
        c.rect(30, 82, 36, 3, p["metal"])
        c.circle(48, 56, 3.4, accent)
        c.ring(48, 56, 5.2, 1, alpha(accent, 180))
        # 胸前扣
        c.circle(48, 46, 2.2, p["metal_l"])

    elif pid == "assassin":
        c.poly([(30, 21), (36, 7), (60, 7), (66, 21), (60, 40), (36, 40)], base)
        c.poly([(34, 21), (39, 11), (57, 11), (62, 21), (57, 36), (39, 36)], dark)
        c.ellipse(48, 27, 11, 12, skin)
        c.ellipse(48, 31, 9, 8, C(210, 168, 142))
        c.circle(37, 28, 2.6, skin)
        c.circle(59, 28, 2.6, skin)
        _v9_eye(c, 43, 27, C(80, 220, 180), 3.2, 3.9)
        _v9_eye(c, 54, 27, C(80, 220, 180), 3.2, 3.9)
        # 下半脸面罩
        c.poly([(38, 31), (58, 31), (56, 39), (40, 39)], dark)
        c.rect(39, 32, 18, 1, darken(base, 0.16))
        # 兜帽边缘
        c.poly([(35, 19), (39, 15), (40, 32), (36, 35)], base)
        c.poly([(61, 19), (57, 15), (56, 32), (60, 35)], base)
        c.poly([(64, 17), (76, 7), (71, 22)], base)
        c.poly([(32, 19), (23, 10), (28, 23)], base)
        c.rect(39, 17, 18, 2, lighten(base, 0.16))
        # 胸甲皮带
        c.poly([(36, 43), (45, 43), (52, 64), (43, 64)], darken(metal_d, 0.18))
        c.rect(43, 46, 4, 2, metal_l)
        c.rect(40, 54, 5, 2, metal_l)
        # 腰侧匕首
        c.line(34, 60, 26, 56, metal_d, 2)
        c.circle(26, 56, 2, p["metal"])
        c.line(62, 60, 70, 56, metal_d, 2)
        c.circle(70, 56, 2, p["metal"])

    else:  # engineer
        c.ellipse(48, 26, 13, 14, skin)
        c.ellipse(48, 30, 11, 9, C(232, 180, 140))
        c.circle(35, 27, 3, skin)
        c.circle(61, 27, 3, skin)
        _v9_eye(c, 42, 28, C(70, 110, 140), 3.4, 4.2)
        _v9_eye(c, 55, 28, C(70, 110, 140), 3.4, 4.2)
        c.rect(45, 34, 7, 1, C(120, 74, 48))
        c.rect(44, 37, 9, 1, C(150, 106, 70))
        # 头发
        c.poly([(34, 20), (37, 8), (59, 8), (63, 20), (58, 16), (38, 16)], C(92, 62, 38))
        c.poly([(37, 14), (43, 10), (55, 10), (58, 14)], C(134, 94, 56))
        c.poly([(34, 20), (36, 15), (40, 17), (39, 21)], C(92, 62, 38))
        # 护目镜（额头上，不遮眼）
        c.rect(32, 12, 32, 6, metal_d)
        c.circle(40, 15, 4.6, metal)
        c.circle(56, 15, 4.6, metal)
        c.circle(40, 15, 2.8, accent)
        c.circle(56, 15, 2.8, accent)
        c.circle(39, 14, 1.0, C(240, 255, 255))
        c.circle(55, 14, 1.0, C(240, 255, 255))
        c.rect(44, 12, 8, 2, metal_l)
        # 肩带
        c.poly([(30, 41), (38, 41), (35, 64), (28, 64)], darken(metal_d, 0.10))
        c.rect(31, 48, 3, 3, p["metal"])
        # 工具腰带
        c.rect(28, 59, 40, 5, C(74, 48, 32))
        c.rect(45, 58, 7, 8, metal)
        c.rect(47, 60, 3, 4, darken(metal, 0.35))
        c.line(60, 61, 67, 57, metal_d, 2)
        c.circle(67, 57, 2.4, metal)
        c.circle(37, 61, 2, p["metal_l"])

    if pid == "mage":
        # 漂浮符文，放在最后避免被脸盖住
        for i in range(3):
            a = math.pi * 2 * i / 3 + 0.5
            c.circle(24 + math.cos(a) * 7, 56 + math.sin(a) * 7, 1.8, alpha(accent, 220))

    _v9_outline(c)
    return c


def enemy_v9(kind):
    """96×96 敌人立绘：每种敌人有独立剪影与材质，不再共用圆球。"""
    c = Canvas(96, 96)

    if kind == "slime":
        base, light, dark = C(74, 186, 120), C(156, 246, 178), C(28, 98, 66)
        # 底部黏液
        c.ellipse(48, 84, 34, 9, darken(dark, 0.18))
        c.ellipse(48, 82, 30, 8, base)
        # 身体
        c.poly([(16, 78), (13, 64), (20, 48), (33, 38), (48, 34),
                (63, 38), (76, 48), (83, 64), (80, 78), (64, 86), (32, 86)], base)
        c.ellipse(48, 58, 28, 22, base)
        c.ellipse(43, 50, 20, 14, lighten(base, 0.18))
        c.ellipse(35, 55, 6, 9, alpha(light, 190))
        c.circle(56, 67, 3.2, alpha(light, 120))
        c.circle(66, 58, 2.2, alpha(light, 110))
        # 底部阴影
        c.ellipse(48, 82, 30, 5, alpha(dark, 150))
        # 滴落
        c.poly([(22, 80), (20, 90), (26, 90)], darken(base, 0.12))
        c.poly([(72, 78), (74, 88), (78, 86)], darken(base, 0.16))
        # 眼睛
        _v9_eye(c, 38, 58, C(34, 72, 58), 4.6, 5.6)
        _v9_eye(c, 59, 58, C(34, 72, 58), 4.6, 5.6)
        # 嘴
        c.poly([(43, 69), (54, 69), (52, 74), (45, 74)], darken(dark, 0.2))
        c.rect(45, 71, 7, 1, C(196, 120, 130))
        # 高光边缘
        c.line(21, 58, 29, 43, alpha(light, 190), 2)

    elif kind == "shooter":
        base, dark = C(126, 92, 188), C(44, 32, 70)
        # 下方机械爪
        for x in (30, 48, 66):
            c.poly([(x - 4, 70), (x + 4, 70), (x + 7, 84), (x, 80)], C(84, 78, 92))
            c.poly([(x - 7, 84), (x, 86), (x, 78)], C(54, 50, 62))
        # 外环
        c.circle(48, 46, 26, C(56, 52, 70))
        c.circle(48, 46, 23, C(130, 126, 146))
        c.circle(46, 42, 19, C(190, 188, 204))
        c.circle(48, 46, 18, C(34, 30, 44))
        # 能量球
        c.circle(48, 46, 14, dark)
        c.circle(48, 46, 11, base)
        c.circle(45, 42, 7, lighten(base, 0.28))
        # 瞳孔
        c.circle(48, 46, 5.5, C(24, 16, 34))
        c.circle(48, 46, 3.0, C(244, 214, 255))
        c.circle(46, 44, 1.4, C(255, 255, 255))
        # 环上铆钉与刻纹
        for a in range(0, 360, 45):
            rad = math.radians(a)
            c.circle(48 + math.cos(rad) * 21, 46 + math.sin(rad) * 21, 1.6, C(86, 82, 100))
        c.ring(48, 46, 25, 1.5, alpha(base, 180))
        # 上方天线
        c.line(48, 22, 48, 10, C(120, 116, 136), 3)
        c.circle(48, 8, 4, base)
        c.circle(48, 8, 2, C(230, 210, 255))
        # 两侧悬浮刺
        for sx in (10, 86):
            c.poly([(sx, 40), (sx + 4, 36), (sx + 4, 56), (sx, 52)], C(92, 88, 106))
            c.poly([(sx, 44), (sx + 2, 42), (sx + 2, 52), (sx, 50)], base)

    elif kind == "rusher":
        base, light, dark = C(190, 102, 58), C(244, 168, 104), C(92, 42, 26)
        # 后腿
        c.rect(22, 70, 12, 18, dark)
        c.rect(62, 70, 12, 18, dark)
        _v9_boot(c, 19, 84, 17, 7, C(48, 30, 24))
        _v9_boot(c, 60, 84, 17, 7, C(48, 30, 24))
        # 躯干
        c.ellipse(48, 62, 31, 24, base)
        c.ellipse(44, 56, 24, 16, lighten(base, 0.12))
        c.ellipse(48, 74, 26, 10, dark)
        # 胸甲
        c.poly([(26, 52), (70, 52), (66, 72), (30, 72)], C(108, 64, 44))
        c.rect(30, 55, 36, 3, C(158, 102, 66))
        c.rect(34, 62, 28, 6, C(84, 48, 34))
        for x in (38, 48, 58):
            c.circle(x, 65, 2, C(186, 142, 92))
        # 手臂
        c.poly([(16, 50), (28, 54), (26, 72), (14, 68)], dark)
        c.poly([(80, 50), (68, 54), (70, 72), (82, 68)], dark)
        c.circle(19, 72, 8, C(150, 82, 48))
        c.circle(77, 72, 8, C(150, 82, 48))
        c.circle(17, 70, 3, lighten(base, 0.2))
        c.circle(79, 70, 3, lighten(base, 0.2))
        # 头
        c.ellipse(48, 39, 24, 20, dark)
        c.ellipse(48, 40, 21, 17, base)
        c.ellipse(43, 35, 13, 9, lighten(base, 0.2))
        # 角
        c.poly([(28, 34), (16, 14), (24, 32), (34, 26)], C(222, 202, 166))
        c.poly([(68, 34), (80, 14), (72, 32), (62, 26)], C(222, 202, 166))
        c.poly([(24, 30), (19, 19), (26, 30)], C(150, 132, 104))
        c.poly([(72, 30), (77, 19), (70, 30)], C(150, 132, 104))
        # 眼
        c.poly([(33, 40), (45, 37), (44, 43), (34, 45)], C(30, 22, 20))
        c.poly([(63, 40), (51, 37), (52, 43), (62, 45)], C(30, 22, 20))
        c.circle(40, 41, 2.2, C(255, 88, 62))
        c.circle(56, 41, 2.2, C(255, 88, 62))
        # 鼻 / 獠牙
        c.rect(43, 46, 10, 6, darken(base, 0.22))
        c.circle(45, 48, 1.4, C(28, 20, 18))
        c.circle(51, 48, 1.4, C(28, 20, 18))
        c.poly([(38, 52), (42, 52), (40, 59)], C(244, 234, 204))
        c.poly([(54, 52), (58, 52), (56, 59)], C(244, 234, 204))
        # 鼻环
        c.ring(48, 54, 3, 1.2, C(212, 172, 84))

    elif kind == "bomber":
        base, light, dark = C(226, 174, 54), C(255, 226, 120), C(122, 78, 22)
        # 六条短腿
        for x in (24, 40, 56, 72):
            c.line(x, 74, x - 5, 88, dark, 3)
            c.line(x - 5, 88, x - 8, 88, C(58, 42, 28), 2)
        # 主体
        c.circle(48, 58, 29, dark)
        c.circle(48, 56, 27, base)
        c.circle(44, 51, 20, lighten(base, 0.12))
        c.ellipse(36, 48, 8, 6, alpha(light, 190))
        # 下腹
        c.ellipse(48, 74, 24, 9, C(146, 100, 34))
        c.rect(26, 71, 44, 3, C(72, 52, 30))
        # 危险条纹
        c.poly([(33, 62), (40, 60), (48, 78), (41, 80)], C(44, 38, 34))
        c.poly([(48, 60), (55, 60), (53, 80), (44, 78)], C(238, 190, 58))
        c.poly([(63, 60), (70, 62), (60, 80), (53, 78)], C(44, 38, 34))
        # 眼
        c.poly([(30, 48), (43, 44), (42, 52), (32, 54)], C(32, 24, 20))
        c.poly([(66, 48), (53, 44), (54, 52), (64, 54)], C(32, 24, 20))
        c.circle(38, 49, 2.6, C(255, 96, 54))
        c.circle(58, 49, 2.6, C(255, 96, 54))
        # 嘴 / 牙
        c.poly([(39, 60), (57, 60), (54, 66), (42, 66)], C(44, 30, 24))
        c.rect(42, 60, 4, 3, C(246, 238, 212))
        c.rect(50, 60, 4, 3, C(246, 238, 212))
        # 引信
        c.line(50, 30, 56, 16, C(112, 84, 46), 3)
        c.line(56, 16, 62, 12, C(112, 84, 46), 2)
        c.circle(63, 10, 4.5, C(255, 172, 58))
        c.circle(63, 10, 2.4, C(255, 244, 184))
        for a in range(0, 360, 60):
            rad = math.radians(a)
            c.line(63 + math.cos(rad) * 5, 10 + math.sin(rad) * 5,
                   63 + math.cos(rad) * 9, 10 + math.sin(rad) * 9, C(255, 198, 80), 1.4)
        # 侧面裂纹
        c.line(68, 66, 74, 72, dark, 1.5)
        c.line(74, 72, 71, 79, dark, 1.5)

    elif kind == "sniper":
        base, light, dark = C(62, 108, 178), C(124, 182, 244), C(26, 44, 82)
        # 长斗篷
        c.poly([(32, 34), (64, 34), (76, 88), (58, 92), (48, 84), (38, 92), (20, 88)], base)
        c.poly([(36, 38), (48, 38), (44, 86), (30, 84)], lighten(base, 0.10))
        c.poly([(54, 38), (62, 38), (70, 84), (56, 86)], darken(base, 0.12))
        c.poly([(30, 88), (42, 88), (40, 92), (26, 92)], dark)
        c.poly([(56, 88), (68, 88), (72, 92), (58, 92)], dark)
        # 兜帽
        c.poly([(30, 34), (34, 17), (62, 17), (66, 34), (60, 44), (36, 44)], dark)
        c.poly([(34, 32), (38, 20), (58, 20), (62, 32), (56, 40), (40, 40)], base)
        c.poly([(36, 30), (40, 22), (48, 26), (46, 40), (40, 40)], darken(base, 0.18))
        # 阴影里的脸 + 单眼
        c.ellipse(48, 31, 10, 9, C(20, 24, 34))
        c.circle(45, 31, 3.6, C(38, 44, 58))
        c.circle(45, 31, 2.4, C(122, 238, 255))
        c.circle(44, 30, 0.9, C(255, 255, 255))
        # 瞄准镜（头盔侧）
        c.rect(54, 26, 12, 6, C(100, 104, 116))
        c.rect(57, 27, 6, 4, C(160, 242, 255))
        c.circle(64, 29, 3.2, C(58, 60, 70))
        # 长枪
        c.poly([(12, 66), (84, 52), (85, 57), (14, 71)], C(56, 62, 76))
        c.poly([(12, 66), (84, 52), (84, 54), (13, 68)], C(142, 150, 166))
        c.rect(66, 54, 18, 3, C(196, 206, 222))
        c.rect(20, 63, 15, 5, C(86, 68, 48))
        c.circle(82, 54, 2.4, C(120, 236, 255))
        # 手
        c.circle(28, 66, 5, C(52, 48, 54))
        c.circle(58, 58, 5, C(52, 48, 54))
        # 披风扣
        c.circle(48, 44, 3, C(214, 178, 92))

    elif kind == "orbit":
        base, light, dark = C(148, 112, 214), C(214, 182, 255), C(62, 42, 104)
        # 三条能量触须
        for a in (200, 270, 340):
            rad = math.radians(a)
            x2 = 48 + math.cos(rad) * 38
            y2 = 48 + math.sin(rad) * 38
            c.line(48, 48, x2, y2, alpha(base, 160), 2)
            c.circle(x2, y2, 2.4, alpha(light, 220))
        # 外环
        c.circle(48, 48, 27, dark)
        c.circle(48, 48, 24, C(92, 76, 124))
        c.circle(48, 48, 21, C(34, 26, 50))
        c.ring(48, 48, 26, 2, C(188, 166, 218))
        for a in range(0, 360, 60):
            rad = math.radians(a)
            c.circle(48 + math.cos(rad) * 24, 48 + math.sin(rad) * 24, 2.2, C(214, 194, 240))
        # 眼
        c.ellipse(48, 48, 13, 15, C(20, 14, 32))
        c.ellipse(48, 48, 10, 12, base)
        c.ellipse(48, 48, 4.6, 11, C(22, 14, 34))
        c.circle(47, 44, 2.2, C(240, 220, 255))
        # 三个环绕球
        for a in (30, 150, 270):
            rad = math.radians(a)
            ox = 48 + math.cos(rad) * 35
            oy = 48 + math.sin(rad) * 35
            c.circle(ox, oy, 6.5, dark)
            c.circle(ox, oy, 5, base)
            c.circle(ox - 1.5, oy - 1.5, 2.4, light)
            c.ring(ox, oy, 7, 1, alpha(light, 160))
        # 顶部尖刺
        c.poly([(48, 21), (52, 8), (48, 2), (44, 8)], C(112, 92, 144))

    elif kind == "summoner":
        base, light, dark = C(72, 156, 98), C(140, 226, 150), C(24, 72, 46)
        # 法袍
        c.poly([(32, 36), (64, 36), (78, 88), (58, 92), (48, 86), (38, 92), (18, 88)], base)
        c.poly([(36, 40), (48, 40), (46, 86), (30, 84)], lighten(base, 0.12))
        c.poly([(54, 40), (62, 40), (68, 84), (54, 86)], darken(base, 0.14))
        c.rect(26, 84, 44, 3, C(196, 164, 82))
        # 宽袖
        c.poly([(22, 46), (34, 48), (40, 70), (24, 76), (14, 64)], dark)
        c.poly([(74, 46), (62, 48), (56, 70), (72, 76), (82, 64)], dark)
        c.poly([(24, 52), (32, 54), (34, 68), (24, 70)], base)
        c.poly([(72, 52), (64, 54), (62, 68), (72, 70)], base)
        # 手
        c.circle(27, 74, 4.5, C(196, 230, 190))
        c.circle(69, 74, 4.5, C(196, 230, 190))
        # 兜帽
        c.poly([(30, 36), (33, 16), (63, 16), (66, 36), (60, 48), (36, 48)], dark)
        c.poly([(34, 33), (37, 20), (59, 20), (62, 33), (56, 44), (40, 44)], base)
        c.poly([(36, 31), (40, 23), (48, 27), (46, 42), (40, 42)], darken(base, 0.2))
        # 脸
        c.ellipse(48, 32, 10, 10, C(30, 54, 42))
        c.circle(44, 31, 2.4, C(160, 255, 190))
        c.circle(52, 31, 2.4, C(160, 255, 190))
        c.rect(45, 38, 6, 1, C(90, 150, 110))
        # 法杖
        c.line(80, 30, 76, 88, C(96, 70, 42), 4)
        c.line(80, 30, 76, 88, C(150, 112, 64), 1.5)
        c.circle(80, 26, 7, C(26, 62, 44))
        c.circle(80, 26, 5, C(96, 236, 150))
        c.circle(79, 25, 2, C(238, 255, 236))
        # 漂浮符文
        for i in range(3):
            a = 2.2 + i * 1.4
            c.poly([(28 + math.cos(a) * 14, 34 + math.sin(a) * 14),
                    (30 + math.cos(a) * 14, 31 + math.sin(a) * 14),
                    (32 + math.cos(a) * 14, 34 + math.sin(a) * 14),
                    (30 + math.cos(a) * 14, 37 + math.sin(a) * 14)], alpha(light, 210))
        # 腰部骨饰
        c.circle(48, 66, 4, C(216, 214, 190))
        c.circle(45, 65, 1.4, C(60, 60, 54))
        c.circle(51, 65, 1.4, C(60, 60, 54))

    elif kind == "tank":
        base, light, dark = C(128, 138, 152), C(196, 206, 218), C(58, 64, 76)
        # 腿
        c.rect(24, 70, 18, 18, dark)
        c.rect(54, 70, 18, 18, dark)
        c.rect(22, 82, 22, 8, C(66, 62, 58))
        c.rect(52, 82, 22, 8, C(66, 62, 58))
        for x in (26, 44, 58, 76):
            c.rect(x, 70, 3, 14, C(168, 176, 188))
        # 躯干
        c.poly([(18, 44), (78, 44), (82, 76), (68, 84), (28, 84), (14, 76)], dark)
        c.poly([(20, 46), (76, 46), (78, 74), (66, 80), (30, 80), (18, 74)], base)
        c.poly([(24, 48), (44, 48), (40, 76), (22, 72)], lighten(base, 0.10))
        c.rect(44, 50, 8, 28, darken(base, 0.18))
        # 铆钉
        for x in (26, 34, 62, 70):
            for y in (52, 66):
                c.circle(x, y, 2, C(78, 82, 94))
                c.circle(x - 0.5, y - 0.5, 1, C(206, 212, 222))
        # 肩甲
        c.ellipse(22, 46, 16, 12, dark)
        c.ellipse(74, 46, 16, 12, dark)
        c.ellipse(22, 44, 14, 10, lighten(base, 0.12))
        c.ellipse(74, 44, 14, 10, lighten(base, 0.12))
        c.poly([(10, 42), (18, 36), (26, 40)], C(188, 196, 208))
        c.poly([(86, 42), (78, 36), (70, 40)], C(188, 196, 208))
        # 拳头
        c.circle(14, 66, 10, dark)
        c.circle(82, 66, 10, dark)
        c.circle(14, 64, 8.5, base)
        c.circle(82, 64, 8.5, base)
        # 小头 + 红目
        c.rect(38, 24, 20, 22, dark)
        c.rect(40, 26, 16, 18, base)
        c.rect(41, 30, 14, 5, C(32, 28, 30))
        c.rect(43, 31, 4, 3, C(255, 72, 54))
        c.rect(49, 31, 4, 3, C(255, 72, 54))
        c.rect(39, 22, 18, 4, C(92, 96, 106))
        # 烟囱
        c.rect(66, 30, 6, 14, C(78, 74, 70))
        c.rect(65, 28, 8, 4, C(122, 116, 108))
        c.circle(69, 24, 4, alpha(C(160, 156, 148, 255), 80))
        c.circle(73, 19, 3, alpha(C(160, 156, 148, 255), 55))
        # 链条
        c.line(18, 54, 30, 78, C(176, 176, 168), 1.5)
        for i in range(5):
            c.circle(18 + i * 3, 54 + i * 6, 1.4, C(206, 202, 190))

    elif kind == "warden":
        base, light, dark = C(82, 132, 188), C(160, 206, 244), C(30, 58, 96)
        # 光环
        c.ring(48, 12, 17, 2, C(246, 214, 128, 210))
        c.ring(48, 12, 20, 1, C(246, 214, 128, 80))
        # 披风
        c.poly([(30, 38), (20, 84), (32, 90), (48, 84), (64, 90), (76, 84), (66, 38)], dark)
        # 腿甲
        c.rect(33, 68, 13, 20, C(120, 138, 160))
        c.rect(51, 68, 13, 20, C(120, 138, 160))
        _v9_boot(c, 29, 84, 19, 8, C(74, 76, 84))
        _v9_boot(c, 48, 84, 19, 8, C(74, 76, 84))
        # 躯干板甲
        c.poly([(30, 40), (66, 40), (70, 68), (26, 68)], C(196, 204, 216))
        c.poly([(33, 42), (48, 42), (45, 66), (29, 66)], C(232, 238, 246))
        c.poly([(52, 42), (63, 42), (67, 66), (51, 66)], base)
        c.rect(28, 62, 40, 5, C(150, 116, 58))
        c.poly([(44, 44), (52, 44), (56, 60), (48, 66), (40, 60)], C(150, 116, 58))
        c.poly([(46, 47), (50, 47), (53, 58), (48, 62), (43, 58)], C(238, 208, 126))
        c.circle(48, 54, 3, C(104, 198, 255))
        # 肩甲
        c.ellipse(28, 44, 13, 10, dark)
        c.ellipse(68, 44, 13, 10, dark)
        c.ellipse(28, 42, 11, 8, light)
        c.ellipse(68, 42, 11, 8, light)
        # 手臂
        c.rect(18, 48, 10, 18, dark)
        c.rect(68, 48, 10, 18, dark)
        c.circle(23, 68, 5.5, C(186, 196, 210))
        c.circle(73, 68, 5.5, C(186, 196, 210))
        # 翼盔
        c.ellipse(48, 27, 14, 15, C(202, 212, 224))
        c.rect(36, 25, 24, 4, dark)
        c.rect(39, 29, 18, 7, C(44, 52, 64))
        c.circle(43, 32, 1.8, C(150, 235, 255))
        c.circle(53, 32, 1.8, C(150, 235, 255))
        # 翅膀
        c.poly([(34, 24), (14, 12), (20, 26), (10, 28), (30, 34)], C(238, 242, 248))
        c.poly([(62, 24), (82, 12), (76, 26), (86, 28), (66, 34)], C(238, 242, 248))
        c.line(34, 24, 18, 17, C(168, 184, 202), 1.2)
        c.line(62, 24, 78, 17, C(168, 184, 202), 1.2)
        # 盾
        c.poly([(3, 46), (24, 42), (28, 52), (25, 76), (13, 84), (3, 76)], C(114, 122, 134))
        c.poly([(5, 48), (22, 45), (25, 53), (22, 73), (13, 79), (5, 73)], C(58, 94, 144))
        c.rect(11, 50, 5, 26, C(216, 184, 104))
        c.rect(6, 58, 17, 5, C(216, 184, 104))
        c.circle(13, 64, 3.4, C(150, 224, 255))

    else:  # hexer
        base, light, dark = C(124, 72, 158), C(196, 138, 224), C(52, 28, 72)
        # 长袍
        c.poly([(30, 40), (66, 40), (80, 88), (58, 92), (48, 86), (38, 92), (16, 88)], base)
        c.poly([(34, 44), (48, 44), (45, 86), (28, 84)], lighten(base, 0.12))
        c.poly([(54, 44), (63, 44), (70, 84), (54, 86)], darken(base, 0.15))
        # 袍角裂口
        c.poly([(20, 86), (30, 72), (34, 88)], dark)
        c.poly([(64, 86), (72, 70), (78, 86)], dark)
        # 宽袖
        c.poly([(20, 46), (34, 48), (38, 72), (20, 78), (10, 62)], dark)
        c.poly([(76, 46), (62, 48), (58, 72), (76, 78), (86, 62)], dark)
        c.poly([(23, 51), (31, 53), (33, 69), (22, 72)], base)
        c.poly([(73, 51), (65, 53), (63, 69), (74, 72)], base)
        # 爪手
        c.circle(22, 76, 4, C(116, 196, 142))
        c.circle(74, 76, 4, C(116, 196, 142))
        # 头 / 脸
        c.ellipse(48, 30, 13, 13, C(116, 196, 142))
        c.ellipse(48, 32, 10, 10, C(86, 166, 112))
        # 长鼻
        c.poly([(48, 28), (52, 34), (48, 40), (44, 34)], C(140, 214, 160))
        # 眼
        c.circle(42, 28, 2.6, C(226, 255, 190))
        c.circle(55, 28, 2.6, C(226, 255, 190))
        c.circle(42, 28, 1.2, C(28, 40, 28))
        c.circle(55, 28, 1.2, C(28, 40, 28))
        # 咧嘴
        c.poly([(39, 37), (58, 37), (55, 42), (42, 42)], C(40, 24, 42))
        c.rect(42, 38, 3, 2, C(240, 230, 196))
        c.rect(51, 38, 3, 2, C(240, 230, 196))
        # 尖帽
        c.poly([(25, 20), (48, 0), (71, 20)], dark)
        c.poly([(29, 19), (48, 3), (67, 19)], base)
        c.poly([(35, 17), (48, 4), (49, 17)], lighten(base, 0.18))
        c.ellipse(48, 20, 27, 5, dark)
        c.ellipse(48, 19, 25, 4, base)
        c.rect(27, 18, 42, 2, C(198, 154, 72))
        # 帽上骨饰
        c.circle(62, 11, 4, C(226, 222, 196))
        c.circle(60.5, 10, 1.4, C(60, 50, 48))
        c.circle(63.5, 10, 1.4, C(60, 50, 48))
        # 法杖
        c.line(81, 34, 78, 88, C(84, 56, 40), 4)
        c.line(81, 34, 78, 88, C(132, 92, 58), 1.4)
        c.poly([(81, 30), (88, 22), (84, 34), (91, 32), (84, 40)], C(176, 230, 136))
        c.circle(84, 33, 3.4, C(228, 255, 190))
        # 漂浮的卡牌
        for i, (x, y) in enumerate([(12, 34), (86, 50), (10, 52)]):
            c.poly([(x, y - 6), (x + 6, y), (x, y + 6), (x - 6, y)], C(226, 214, 236))
            c.poly([(x, y - 3), (x + 3, y), (x, y + 3), (x - 3, y)], base)

    _v9_outline(c)
    return c



def boss_guardian_v9():
    """144×144 铁卫：重甲、双肩炮、胸口熔炉。"""
    c = Canvas(144, 144)
    steel, steel_l, steel_d = C(126, 138, 154), C(206, 218, 232), C(54, 62, 76)
    gold, gold_l, gold_d = C(196, 148, 58), C(250, 214, 126), C(112, 76, 26)
    red, red_l = C(176, 42, 44), C(255, 112, 84)

    # 披风
    c.poly([(46, 46), (24, 112), (34, 136), (72, 124), (110, 136), (120, 112), (98, 46)], C(92, 30, 36))
    c.poly([(54, 56), (38, 112), (46, 128), (72, 118)], C(58, 20, 26))
    # 腿
    c.poly([(44, 100), (64, 100), (62, 132), (40, 132)], steel_d)
    c.poly([(80, 100), (100, 100), (104, 132), (82, 132)], steel_d)
    c.rect(38, 128, 28, 10, C(62, 58, 56))
    c.rect(78, 128, 28, 10, C(62, 58, 56))
    c.rect(42, 104, 5, 22, steel)
    c.rect(84, 104, 5, 22, steel)
    # 躯干
    c.poly([(40, 56), (104, 56), (112, 108), (94, 118), (50, 118), (32, 108)], steel_d)
    c.poly([(44, 58), (100, 58), (106, 104), (90, 112), (54, 112), (38, 104)], steel)
    c.poly([(48, 60), (72, 60), (68, 108), (42, 102)], steel_l)
    c.poly([(76, 60), (98, 60), (104, 102), (76, 108)], C(148, 160, 176))
    # 胸口熔炉
    c.circle(72, 82, 19, steel_d)
    c.circle(72, 82, 15, gold_d)
    c.circle(72, 82, 11, red)
    c.circle(72, 82, 7, C(255, 132, 64))
    c.circle(72, 80, 3.4, C(255, 240, 190))
    for a in range(0, 360, 45):
        rad = math.radians(a)
        c.circle(72 + math.cos(rad) * 16, 82 + math.sin(rad) * 16, 2.2, gold)
    # 腰甲
    c.rect(44, 104, 56, 8, gold_d)
    c.rect(46, 105, 52, 3, gold)
    # 肩甲 + 炮
    for sx in (-1, 1):
        cx = 72 + sx * 50
        c.ellipse(cx, 66, 24, 18, steel_d)
        c.ellipse(cx, 62, 21, 14, steel)
        c.ellipse(cx - sx * 3, 58, 13, 7, steel_l)
        c.poly([(cx + sx * 8, 52), (cx + sx * 26, 46), (cx + sx * 26, 62), (cx + sx * 8, 68)], gold_d)
        c.poly([(cx + sx * 10, 53), (cx + sx * 24, 48), (cx + sx * 24, 59), (cx + sx * 10, 64)], gold)
        # 炮口
        c.circle(cx + sx * 24, 54, 8, steel_d)
        c.circle(cx + sx * 24, 54, 5.5, C(28, 30, 36))
        c.circle(cx + sx * 24, 54, 3, alpha(red_l, 210))
        for i in range(3):
            c.circle(cx + sx * 24, 54, 6 + i * 2, alpha(red, 50 - i * 12))
    # 手臂
    c.poly([(22, 76), (40, 78), (42, 112), (22, 108)], steel_d)
    c.poly([(122, 76), (104, 78), (102, 112), (122, 108)], steel_d)
    c.circle(30, 114, 13, steel_d)
    c.circle(114, 114, 13, steel_d)
    c.circle(30, 112, 10.5, steel)
    c.circle(114, 112, 10.5, steel)
    c.rect(22, 110, 16, 3, gold)
    c.rect(106, 110, 16, 3, gold)
    # 头
    c.rect(60, 32, 24, 20, steel_d)
    c.ellipse(72, 38, 20, 18, steel_d)
    c.ellipse(72, 36, 17, 15, steel)
    c.ellipse(68, 31, 11, 7, steel_l)
    c.rect(54, 38, 7, 26, gold_d)
    c.rect(83, 38, 7, 26, gold_d)
    c.rect(55, 39, 5, 22, gold)
    c.rect(84, 39, 5, 22, gold)
    # 面甲
    c.rect(58, 36, 28, 9, C(24, 28, 34))
    c.rect(61, 39, 8, 4, red_l)
    c.rect(75, 39, 8, 4, red_l)
    c.rect(61, 39, 8, 1, C(255, 224, 180))
    c.rect(75, 39, 8, 1, C(255, 224, 180))
    c.rect(58, 48, 28, 4, steel_d)
    for x in (62, 70, 78):
        c.rect(x, 48, 2, 4, gold)
    # 角
    c.poly([(58, 28), (30, 6), (42, 30), (52, 34)], C(224, 208, 176))
    c.poly([(86, 28), (114, 6), (102, 30), (92, 34)], C(224, 208, 176))
    c.poly([(44, 24), (34, 12), (40, 27)], C(152, 136, 112))
    c.poly([(100, 24), (110, 12), (104, 27)], C(152, 136, 112))
    # 头顶金冠
    c.rect(60, 20, 24, 5, gold_d)
    c.rect(62, 21, 20, 2, gold_l)
    c.poly([(72, 12), (78, 22), (66, 22)], red)

    _v9_outline(c)
    return c


def boss_twins_v9():
    """144×144 双生熔岩魔：一橙一金，驼背、长角、熔岩甲壳。"""
    c = Canvas(144, 144)
    orange, orange_l, orange_d = C(206, 78, 40), C(255, 150, 76), C(94, 30, 22)
    gold, gold_l, gold_d = C(222, 166, 48), C(255, 222, 116), C(110, 70, 16)
    rock, rock_l = C(64, 48, 42), C(112, 88, 74)

    # 熔岩池
    c.ellipse(72, 126, 62, 14, C(70, 24, 20))
    c.ellipse(72, 124, 56, 11, C(164, 56, 28))
    c.ellipse(72, 122, 44, 8, C(230, 118, 50))
    c.ellipse(64, 121, 24, 3.6, C(255, 204, 116))
    for x in (26, 42, 90, 114):
        c.circle(x, 123, 2.6, C(255, 174, 70))

    # ---------------- 左侧橙魔 ----------------
    # 背后火舌
    for (x, h) in ((24, 24), (34, 34), (58, 30), (70, 20)):
        c.poly([(x, 78), (x - 8, 78 - h), (x, 68), (x + 8, 78 - h)], C(238, 96, 38, 190))
    # 腿 / 爪
    c.poly([(30, 102), (44, 102), (42, 124), (28, 124)], orange_d)
    c.poly([(50, 102), (64, 102), (68, 124), (54, 124)], orange_d)
    c.poly([(26, 120), (44, 120), (44, 128), (24, 128)], C(74, 44, 34))
    c.poly([(54, 120), (72, 120), (72, 128), (52, 128)], C(74, 44, 34))
    for x in (30, 36, 58, 64):
        c.poly([(x, 126), (x + 2, 126), (x + 1, 131)], C(226, 214, 180))
    # 躯干
    c.ellipse(47, 88, 29, 27, orange_d)
    c.ellipse(47, 85, 26, 24, orange)
    c.ellipse(41, 78, 16, 13, orange_l)
    # 熔岩甲壳
    c.poly([(28, 78), (46, 68), (66, 80), (60, 96), (34, 96)], rock)
    c.poly([(31, 80), (46, 72), (62, 81), (57, 91), (37, 91)], rock_l)
    c.line(38, 80, 44, 92, C(255, 138, 54), 2)
    c.line(52, 76, 50, 90, C(255, 138, 54), 2)
    c.circle(46, 84, 4, C(255, 192, 88))
    c.circle(46, 84, 2, C(255, 246, 190))
    # 手臂 / 拳
    c.poly([(20, 84), (32, 84), (30, 108), (16, 104)], orange_d)
    c.poly([(64, 84), (76, 84), (80, 104), (66, 108)], orange_d)
    c.circle(17, 108, 9, C(92, 42, 30))
    c.circle(17, 106, 7, orange)
    c.circle(79, 108, 9, C(92, 42, 30))
    c.circle(79, 106, 7, orange)
    for x in (12, 17, 22):
        c.poly([(x, 110), (x + 2, 110), (x + 1, 116)], C(238, 226, 190))
    # 头
    c.ellipse(47, 50, 22, 20, orange_d)
    c.ellipse(47, 48, 19, 17, orange)
    c.ellipse(42, 42, 12, 8, orange_l)
    # 角
    c.poly([(30, 40), (12, 12), (24, 34), (34, 30)], C(240, 222, 188))
    c.poly([(64, 40), (82, 12), (70, 34), (60, 30)], C(240, 222, 188))
    c.poly([(24, 32), (16, 16), (28, 32)], C(150, 128, 100))
    c.poly([(70, 32), (78, 16), (66, 32)], C(150, 128, 100))
    # 眼 / 嘴
    c.poly([(34, 48), (44, 45), (43, 52), (35, 54)], C(34, 20, 18))
    c.poly([(60, 48), (50, 45), (51, 52), (59, 54)], C(34, 20, 18))
    c.circle(39, 49, 2.6, C(255, 236, 160))
    c.circle(55, 49, 2.6, C(255, 236, 160))
    c.circle(39, 49, 1.2, C(120, 30, 16))
    c.circle(55, 49, 1.2, C(120, 30, 16))
    c.poly([(38, 59), (56, 59), (52, 66), (42, 66)], C(70, 22, 20))
    for x in (42, 47, 52):
        c.poly([(x, 59), (x + 2, 59), (x + 1, 64)], C(246, 232, 196))

    # ---------------- 右侧金魔 ----------------
    for (x, h) in ((86, 22), (96, 32), (118, 26)):
        c.poly([(x, 72), (x - 7, 72 - h), (x, 62), (x + 7, 72 - h)], C(255, 176, 56, 180))
    # 腿 / 爪
    c.poly([(86, 98), (100, 98), (98, 124), (84, 124)], gold_d)
    c.poly([(106, 98), (120, 98), (124, 124), (110, 124)], gold_d)
    c.poly([(82, 120), (100, 120), (100, 128), (80, 128)], C(82, 56, 30))
    c.poly([(110, 120), (128, 120), (128, 128), (108, 128)], C(82, 56, 30))
    for x in (86, 92, 114, 120):
        c.poly([(x, 126), (x + 2, 126), (x + 1, 131)], C(240, 226, 190))
    # 躯干（略高）
    c.ellipse(103, 84, 30, 27, gold_d)
    c.ellipse(103, 81, 27, 24, gold)
    c.ellipse(96, 74, 17, 13, gold_l)
    # 甲壳
    c.poly([(82, 74), (102, 62), (124, 76), (118, 94), (88, 94)], rock)
    c.poly([(85, 76), (102, 66), (120, 77), (115, 89), (91, 89)], rock_l)
    c.line(94, 76, 100, 90, C(255, 190, 60), 2)
    c.line(110, 72, 108, 88, C(255, 190, 60), 2)
    c.circle(103, 80, 4, C(255, 214, 96))
    c.circle(103, 80, 2, C(255, 250, 198))
    # 手臂：右臂高举
    c.poly([(76, 80), (88, 82), (84, 104), (72, 100)], gold_d)
    c.poly([(118, 78), (130, 74), (136, 52), (126, 50)], gold_d)
    c.poly([(124, 58), (138, 54), (142, 66), (130, 70)], gold)
    c.circle(21 + 104, 60, 8, gold_d)
    c.circle(125, 58, 6, gold)
    c.circle(76, 104, 8, gold_d)
    c.circle(76, 102, 6, gold)
    # 头
    c.ellipse(103, 46, 22, 19, gold_d)
    c.ellipse(103, 44, 19, 16, gold)
    c.ellipse(98, 38, 12, 7, gold_l)
    # 角
    c.poly([(86, 36), (66, 8), (80, 30), (90, 26)], C(244, 228, 196))
    c.poly([(120, 36), (140, 8), (126, 30), (116, 26)], C(244, 228, 196))
    c.poly([(78, 28), (70, 12), (82, 28)], C(158, 136, 108))
    c.poly([(126, 28), (134, 12), (122, 28)], C(158, 136, 108))
    # 眼 / 嘴
    c.poly([(90, 44), (100, 41), (99, 48), (91, 50)], C(36, 24, 16))
    c.poly([(116, 44), (106, 41), (107, 48), (115, 50)], C(36, 24, 16))
    c.circle(95, 45, 2.6, C(255, 250, 190))
    c.circle(111, 45, 2.6, C(255, 250, 190))
    c.circle(95, 45, 1.2, C(128, 64, 12))
    c.circle(111, 45, 1.2, C(128, 64, 12))
    c.poly([(94, 55), (112, 55), (108, 62), (98, 62)], C(74, 40, 14))
    for x in (98, 103, 108):
        c.poly([(x, 55), (x + 2, 55), (x + 1, 60)], C(250, 238, 198))

    # 两兽之间的熔岩连接
    c.line(64, 110, 86, 108, C(255, 142, 48, 180), 3)
    c.circle(75, 109, 3, C(255, 200, 96))

    # v10：强化眉骨、吻部与肩刺，避免两只首领只剩圆椭圆
    c.poly([(31, 43), (43, 39), (42, 45), (33, 48)], orange_d)
    c.poly([(63, 43), (51, 39), (52, 45), (61, 48)], orange_d)
    c.poly([(43, 53), (51, 53), (49, 59), (45, 59)], orange_d)
    c.poly([(22, 76), (9, 65), (24, 70)], rock)
    c.poly([(72, 76), (85, 65), (70, 70)], rock)

    c.poly([(89, 42), (99, 38), (98, 44), (91, 47)], gold_d)
    c.poly([(117, 42), (107, 38), (108, 44), (115, 47)], gold_d)
    c.poly([(99, 52), (107, 52), (105, 58), (101, 58)], gold_d)
    c.poly([(82, 74), (69, 63), (84, 68)], rock)
    c.poly([(124, 72), (139, 61), (122, 68)], rock)

    _v9_outline(c)
    return c


def boss_eye_v9():
    """144×144 深渊之眼：巨眼、骨冠、触手。"""
    c = Canvas(144, 144)
    flesh, flesh_l, flesh_d = C(168, 86, 116), C(220, 148, 168), C(86, 40, 58)
    bone, bone_l = C(214, 202, 176), C(248, 240, 216)
    iris, iris_l = C(126, 54, 178), C(206, 128, 246)

    # 触手
    for a in range(0, 360, 45):
        rad = math.radians(a + 22)
        x1 = 72 + math.cos(rad) * 38
        y1 = 72 + math.sin(rad) * 34
        x2 = 72 + math.cos(rad) * 62
        y2 = 72 + math.sin(rad) * 58
        c.line(x1, y1, x2, y2, flesh_d, 7)
        c.line(x1, y1, x2, y2, flesh, 4)
        c.circle(x2, y2, 4.4, flesh)
        c.circle(x2 - 1, y2 - 1, 1.6, flesh_l)
    # 外眼球
    c.circle(72, 68, 46, flesh_d)
    c.circle(72, 66, 43, flesh)
    c.ellipse(72, 62, 40, 36, C(236, 224, 206))
    c.ellipse(68, 54, 26, 20, C(252, 246, 232))
    # 血丝
    for (x1, y1, x2, y2) in ((40, 56, 30, 48), (102, 54, 114, 46), (38, 78, 28, 86), (106, 76, 116, 84), (52, 92, 44, 100)):
        c.line(x1, y1, x2, y2, C(186, 92, 100, 110), 1.4)
    # 虹膜
    c.ellipse(72, 66, 22, 24, C(56, 22, 76))
    c.ellipse(72, 66, 18, 20, iris)
    c.ellipse(72, 66, 9, 20, C(20, 8, 30))
    c.ellipse(69, 60, 3.4, 9, alpha(iris_l, 200))
    c.circle(78, 56, 2.4, C(240, 214, 255))
    c.ring(72, 66, 21, 1.5, alpha(iris_l, 160))
    # 眼睑
    c.poly([(28, 44), (44, 28), (72, 24), (100, 28), (116, 44), (108, 40), (72, 36), (36, 40)], flesh_d)
    c.poly([(30, 44), (46, 31), (72, 27), (98, 31), (114, 44)], flesh_l)
    c.poly([(30, 44), (46, 31), (72, 27), (98, 31), (114, 44), (100, 38), (72, 34), (44, 38)], flesh)
    # 下眼睑
    c.poly([(34, 98), (52, 110), (72, 114), (92, 110), (110, 98), (92, 104), (72, 107), (52, 104)], flesh_d)
    # 骨冠
    for x, y, h in ((34, 26, 26), (48, 18, 34), (72, 14, 40), (96, 18, 34), (110, 26, 26)):
        c.poly([(x - 7, y + 8), (x, y - h), (x + 7, y + 8)], bone)
        c.poly([(x - 4, y + 6), (x, y - h + 6), (x + 1, y + 6)], bone_l)
    # 骨刺肩
    c.poly([(22, 70), (2, 54), (14, 76), (4, 86), (24, 86)], bone)
    c.poly([(122, 70), (142, 54), (130, 76), (140, 86), (120, 86)], bone)
    # 下颚
    c.poly([(50, 112), (72, 120), (94, 112), (84, 128), (60, 128)], flesh_d)
    for x in (60, 68, 76, 84):
        c.poly([(x, 116), (x + 3, 116), (x + 1.5, 124)], C(240, 232, 210))
    # 符文
    for a in (30, 150, 270):
        rad = math.radians(a)
        c.poly([(72 + math.cos(rad) * 49, 68 + math.sin(rad) * 45 - 4),
                (72 + math.cos(rad) * 49 + 3, 68 + math.sin(rad) * 45),
                (72 + math.cos(rad) * 49, 68 + math.sin(rad) * 45 + 4),
                (72 + math.cos(rad) * 49 - 3, 68 + math.sin(rad) * 45)], alpha(iris_l, 220))

    _v9_outline(c)
    return c


def _v9_gun_base(c, x, y, w, h, base):
    c.rect(x, y, w, h, base)
    c.rect(x, y, w, 2, lighten(base, 0.24))
    c.rect(x, y + h - 2, w, 2, darken(base, 0.32))
    c.rect(x, y, 1, h, lighten(base, 0.10))


def _v9_gun_grip(c, x, y, w, h, wood):
    c.poly([(x, y), (x + w, y), (x + w - 3, y + h), (x + 1, y + h)], wood)
    c.poly([(x + 2, y + 2), (x + w - 2, y + 2), (x + w - 3, y + h - 3), (x + 3, y + h - 3)], lighten(wood, 0.12))
    c.line(x + 3, y + 5, x + w - 3, y + 5, darken(wood, 0.25), 1)


def weapon_v9(wid):
    """64×32 武器皮肤：统一握把位置（x≈28,y≈26），枪口朝右。"""
    c = Canvas(64, 32)
    metal, metal_l, metal_d = C(142, 152, 168), C(224, 234, 246), C(58, 66, 80)
    wood, wood_l, wood_d = C(120, 76, 46), C(176, 122, 74), C(72, 44, 26)
    gold, gold_l = C(206, 164, 76), C(252, 222, 140)
    st, st_l, st_d = C(108, 118, 132), C(182, 194, 208), C(44, 50, 62)

    if wid == "pistol":
        _v9_gun_base(c, 18, 7, 36, 9, metal)
        c.rect(54, 8, 8, 6, st_d)
        c.rect(18, 7, 22, 3, metal_l)
        c.rect(20, 12, 30, 2, st_d)
        _v9_gun_grip(c, 23, 16, 12, 14, wood)
        c.ring(35, 18, 5, 2, st_d)
        c.circle(35, 18, 2.4, alpha(C(60, 220, 255, 255), 180))
        c.rect(46, 9, 5, 2, gold)
        c.rect(58, 5, 3, 3, metal_l)

    elif wid == "dualpistol":
        _v9_gun_base(c, 8, 9, 28, 7, st)
        _v9_gun_base(c, 22, 6, 34, 8, metal)
        c.rect(54, 7, 8, 5, st_d)
        c.rect(24, 6, 18, 2, metal_l)
        _v9_gun_grip(c, 14, 16, 10, 13, wood)
        _v9_gun_grip(c, 26, 14, 10, 15, darken(wood, 0.12))
        c.ring(38, 16, 4.5, 2, st_d)
        c.rect(44, 7, 3, 2, gold)
        c.rect(48, 7, 3, 2, gold)
        c.rect(56, 5, 3, 3, metal_l)

    elif wid == "smg":
        _v9_gun_base(c, 14, 7, 40, 10, st)
        c.rect(52, 9, 10, 5, metal_d)
        c.rect(14, 6, 26, 2, st_l)
        c.rect(18, 12, 26, 2, st_d)
        c.rect(24, 16, 8, 14, metal_d)
        c.rect(26, 18, 4, 10, metal)
        _v9_gun_grip(c, 36, 16, 10, 13, C(66, 76, 58))
        c.poly([(6, 10), (16, 10), (16, 17), (6, 15)], st_d)
        c.rect(30, 4, 14, 2, st_l)
        c.rect(44, 4, 2, 4, metal_l)
        c.rect(20, 9, 3, 3, C(232, 160, 64))

    elif wid == "gatling":
        c.circle(26, 14, 11, st_d)
        c.circle(26, 14, 9, st)
        for yy in (8, 13, 18):
            c.rect(26, yy, 28, 4, metal_d)
            c.rect(26, yy, 26, 2, metal)
        c.rect(52, 6, 8, 18, st_d)
        c.rect(54, 8, 4, 14, C(30, 34, 40))
        for yy in (9, 13, 17):
            c.circle(56, yy, 1.4, C(10, 10, 12))
        _v9_gun_grip(c, 14, 20, 10, 11, C(64, 70, 62))
        c.poly([(4, 20), (16, 20), (16, 27), (6, 27)], st_d)
        c.rect(20, 4, 12, 3, gold)
        c.circle(26, 14, 3, gold_l)

    elif wid == "hmg":
        _v9_gun_base(c, 12, 6, 34, 14, st)
        c.rect(44, 8, 18, 7, metal_d)
        c.rect(46, 9, 16, 5, metal)
        for xx in (48, 53, 58):
            c.circle(xx, 11.5, 1.6, C(24, 26, 32))
        c.rect(12, 5, 28, 2, st_l)
        c.rect(16, 18, 14, 6, st_d)
        _v9_gun_grip(c, 30, 19, 10, 11, C(62, 68, 60))
        c.poly([(2, 8), (14, 8), (14, 18), (2, 20)], C(82, 80, 58))
        for i in range(4):
            c.rect(3 + i * 2, 10 + i * 2, 2, 2, gold_l)
        c.rect(20, 3, 6, 4, metal_l)

    elif wid == "nailgun":
        _v9_gun_base(c, 16, 8, 32, 11, C(216, 176, 58))
        c.rect(16, 8, 30, 2, C(255, 226, 128))
        c.rect(48, 10, 12, 7, st_d)
        c.rect(50, 11, 9, 5, C(92, 86, 70))
        c.rect(24, 16, 14, 8, st)
        _v9_gun_grip(c, 34, 18, 10, 12, C(68, 62, 52))
        c.rect(20, 17, 6, 11, metal_d)
        for i in range(3):
            c.rect(21, 18 + i * 3, 4, 1, metal_l)
        c.rect(28, 4, 12, 3, st_d)
        c.rect(42, 5, 4, 2, C(242, 222, 160))

    elif wid == "shotgun":
        c.rect(18, 7, 42, 5, st_d)
        c.rect(18, 13, 38, 5, st_d)
        c.rect(20, 7, 38, 3, metal)
        c.rect(20, 13, 35, 3, metal)
        c.rect(56, 6, 6, 13, st_d)
        c.rect(58, 8, 2, 9, C(20, 20, 24))
        _v9_gun_grip(c, 6, 15, 15, 11, wood)
        c.rect(20, 17, 20, 6, wood)
        c.rect(22, 18, 16, 2, wood_l)
        c.rect(18, 22, 4, 3, gold)
        c.rect(26, 5, 2, 3, gold)
        c.rect(30, 5, 2, 3, gold)

    elif wid == "rifle":
        c.rect(10, 8, 46, 8, C(96, 106, 92))
        c.rect(12, 8, 38, 3, C(156, 166, 142))
        c.rect(52, 9, 10, 5, metal_d)
        c.rect(56, 7, 6, 2, metal)
        c.rect(56, 15, 6, 2, metal)
        _v9_gun_grip(c, 20, 16, 11, 14, wood)
        c.rect(8, 14, 16, 6, wood_d)
        c.rect(26, 15, 9, 8, C(60, 72, 58))
        c.rect(28, 17, 5, 6, C(36, 44, 36))
        c.rect(34, 4, 14, 4, st_d)
        c.circle(39, 6, 2, C(96, 222, 238))
        c.circle(47, 6, 2, C(96, 222, 238))
        c.rect(48, 8, 3, 3, gold)
        c.line(14, 20, 24, 20, st_d, 2)

    elif wid == "sniper":
        c.rect(6, 10, 50, 7, C(54, 68, 82))
        c.rect(8, 10, 40, 2, C(118, 140, 156))
        c.rect(48, 11, 14, 4, st)
        c.rect(54, 8, 8, 2, metal_d)
        c.rect(54, 16, 8, 2, metal_d)
        c.rect(58, 8, 4, 10, st_d)
        c.rect(60, 10, 2, 6, C(12, 14, 18))
        _v9_gun_grip(c, 14, 17, 11, 13, C(44, 50, 50))
        c.rect(24, 17, 8, 10, C(38, 44, 44))
        c.rect(20, 3, 22, 6, st_d)
        c.rect(22, 4, 18, 2, st_l)
        c.circle(24, 6, 2.4, C(30, 40, 44))
        c.circle(38, 6, 2.4, C(30, 40, 44))
        c.rect(30, 5, 2, 2, C(242, 92, 70))
        c.line(10, 18, 4, 26, st_d, 2)
        c.line(10, 18, 16, 26, st_d, 2)

    elif wid == "crossbow":
        c.rect(18, 13, 38, 5, wood)
        c.rect(20, 13, 32, 2, wood_l)
        c.poly([(40, 14), (26, 2), (22, 3), (34, 14)], metal_d)
        c.poly([(40, 16), (26, 28), (22, 27), (34, 16)], metal_d)
        c.line(24, 4, 24, 26, C(230, 226, 208), 1.2)
        c.line(24, 4, 44, 15, C(230, 226, 208), 1)
        c.line(24, 26, 44, 15, C(230, 226, 208), 1)
        c.rect(46, 14, 16, 3, st_d)
        c.poly([(60, 13), (64, 15.5), (60, 18)], C(196, 224, 230))
        _v9_gun_grip(c, 20, 16, 9, 12, wood_d)
        c.rect(34, 10, 8, 3, st_d)
        c.rect(36, 8, 4, 2, C(90, 220, 240))
        c.circle(24, 15, 2, gold)

    elif wid == "laser":
        c.poly([(12, 9), (50, 7), (58, 12), (58, 18), (48, 22), (12, 18)], C(48, 58, 76))
        c.poly([(14, 10), (48, 9), (55, 13), (54, 17), (46, 19), (14, 16)], C(86, 108, 136))
        c.rect(14, 10, 28, 2, C(156, 214, 244))
        c.rect(54, 11, 8, 8, C(28, 36, 50))
        c.rect(56, 12, 4, 6, C(92, 236, 255))
        for xx in (24, 30, 36, 42):
            c.ring(xx, 14, 4, 1.2, C(100, 226, 255, 200))
        _v9_gun_grip(c, 22, 18, 10, 12, C(38, 48, 62))
        c.rect(18, 19, 5, 4, C(110, 226, 246))
        c.circle(46, 13, 2.4, gold_l)
        c.rect(8, 12, 5, 3, C(84, 108, 138))

    elif wid == "frost":
        c.poly([(12, 10), (46, 8), (56, 10), (56, 22), (44, 24), (12, 20)], C(84, 132, 170))
        c.poly([(14, 11), (44, 10), (52, 12), (52, 20), (42, 21), (14, 18)], C(154, 208, 234))
        c.rect(14, 11, 28, 2, C(236, 252, 255))
        c.rect(52, 8, 8, 16, C(62, 104, 140))
        c.poly([(60, 6), (64, 16), (60, 26), (56, 16)], C(210, 246, 255))
        c.poly([(60, 10), (62, 16), (60, 22), (58, 16)], C(120, 210, 244))
        for a in range(0, 360, 60):
            rad = math.radians(a)
            c.line(36 + math.cos(rad) * 5, 15 + math.sin(rad) * 5,
                   36 + math.cos(rad) * 8, 15 + math.sin(rad) * 8, C(220, 250, 255), 1)
        c.circle(36, 15, 4.2, C(102, 206, 246))
        c.circle(36, 15, 2.2, C(240, 254, 255))
        _v9_gun_grip(c, 20, 19, 10, 11, C(54, 76, 96))
        c.rect(18, 4, 12, 3, C(180, 226, 246))

    elif wid == "wavegun":
        c.rect(10, 11, 34, 9, C(66, 86, 106))
        c.rect(12, 11, 28, 2, C(144, 176, 196))
        c.rect(42, 12, 8, 7, C(40, 54, 68))
        c.poly([(48, 6), (56, 4), (60, 8), (54, 12), (60, 16), (60, 22), (54, 26), (48, 22), (52, 16)], C(168, 190, 208))
        c.poly([(51, 8), (56, 7), (57, 10), (52, 13), (57, 18), (57, 22), (53, 23), (50, 19), (54, 15)], C(102, 228, 250))
        c.ring(54, 15, 10, 1.2, C(120, 236, 255, 150))
        c.ring(54, 15, 13, 1.0, C(120, 236, 255, 80))
        _v9_gun_grip(c, 22, 19, 10, 11, C(48, 62, 78))
        c.rect(14, 19, 5, 4, C(120, 232, 250))

    elif wid == "venom":
        c.rect(8, 11, 34, 11, C(66, 82, 54))
        c.rect(10, 11, 28, 2, C(144, 168, 116))
        c.rect(12, 12, 13, 9, C(74, 156, 56))
        c.rect(14, 13, 9, 3, C(166, 236, 112))
        c.circle(18, 16, 3, C(126, 214, 82))
        c.circle(20, 15, 1.2, C(240, 255, 190))
        c.rect(8, 9, 5, 13, C(52, 52, 46))
        c.rect(40, 13, 9, 7, C(52, 58, 46))
        c.poly([(48, 10), (58, 12), (58, 20), (48, 22)], C(74, 88, 58))
        c.poly([(50, 12), (56, 13), (56, 19), (50, 20)], C(34, 42, 32))
        # 毒牙
        c.poly([(58, 12), (62, 13), (59, 16)], C(220, 236, 190))
        c.poly([(58, 20), (62, 19), (59, 16)], C(220, 236, 190))
        c.circle(56, 16, 2.6, C(184, 246, 96))
        c.circle(55, 17, 4, alpha(C(120, 220, 60, 255), 70))
        c.line(49, 22, 49, 26, C(146, 224, 88), 1.6)
        c.circle(49, 27, 1.8, alpha(C(146, 224, 88, 255), 190))
        _v9_gun_grip(c, 20, 21, 10, 9, C(46, 56, 40))
        c.ring(34, 16, 4, 1.2, C(148, 196, 108))
        c.rect(32, 6, 8, 4, C(54, 68, 46))

    elif wid == "pulsar":
        c.rect(12, 13, 18, 7, C(52, 58, 86))
        c.circle(36, 15, 12, C(40, 44, 70))
        c.circle(36, 15, 10, C(82, 92, 140))
        c.circle(36, 15, 6, C(148, 128, 236))
        c.circle(36, 14, 3, C(240, 228, 255))
        c.ring(36, 15, 12, 1.5, C(186, 164, 255, 220))
        c.ring(36, 15, 16, 1, C(146, 118, 236, 120))
        c.rect(48, 12, 10, 6, C(52, 58, 86))
        c.rect(56, 13, 4, 4, C(40, 44, 62))
        _v9_gun_grip(c, 20, 21, 10, 9, C(42, 46, 68))
        c.circle(46, 10, 2.2, gold_l)
        c.rect(10, 15, 4, 3, C(120, 108, 200))

    elif wid == "prism":
        c.rect(10, 12, 26, 8, C(60, 62, 78))
        c.rect(12, 12, 20, 2, C(162, 162, 186))
        c.poly([(34, 6), (46, 4), (56, 10), (46, 26), (34, 24), (30, 15)], C(206, 212, 232))
        c.poly([(36, 8), (44, 7), (51, 11), (44, 22), (36, 21), (33, 15)], C(238, 240, 250))
        c.poly([(36, 8), (44, 7), (40, 15)], C(255, 128, 150))
        c.poly([(40, 15), (51, 11), (44, 22)], C(128, 236, 220))
        c.poly([(36, 21), (40, 15), (44, 22)], C(142, 150, 255))
        c.poly([(36, 8), (40, 15), (36, 21)], C(255, 222, 120))
        c.rect(54, 12, 8, 6, C(54, 56, 72))
        c.line(54, 13, 62, 13, C(255, 150, 150), 1)
        c.line(54, 17, 62, 17, C(150, 240, 220), 1)
        _v9_gun_grip(c, 18, 20, 10, 10, C(44, 46, 62))

    elif wid == "tesla":
        c.rect(10, 13, 30, 7, C(58, 70, 78))
        c.rect(12, 13, 24, 2, C(150, 168, 176))
        for xx in (26, 34, 42, 50):
            c.ring(xx, 12, 5, 2, C(208, 178, 92))
        c.rect(10, 6, 14, 6, C(72, 84, 90))
        c.rect(12, 7, 10, 2, C(168, 216, 226))
        c.poly([(46, 10), (52, 4), (50, 12), (57, 8), (52, 16)], C(152, 236, 255))
        c.poly([(48, 18), (54, 24), (52, 17), (60, 22), (54, 14)], C(152, 236, 255))
        c.circle(56, 14, 2.4, C(236, 252, 255))
        _v9_gun_grip(c, 20, 19, 9, 11, C(44, 54, 60))
        c.circle(14, 9, 2, C(248, 216, 120))

    elif wid == "homing":
        c.poly([(10, 10), (34, 6), (46, 10), (50, 16), (44, 24), (20, 26), (10, 20)], C(68, 54, 96))
        c.poly([(12, 11), (32, 8), (42, 11), (46, 16), (40, 21), (20, 23), (12, 18)], C(112, 88, 148))
        c.circle(34, 16, 9, C(34, 24, 48))
        c.circle(34, 16, 7, C(152, 112, 224))
        c.circle(33, 15, 4, C(232, 206, 255))
        c.circle(33, 15, 2, C(42, 22, 60))
        c.ring(34, 16, 12, 1.2, C(196, 160, 255, 180))
        for sx in (14, 44):
            c.poly([(sx, 10), (sx + 4, 2), (sx + 6, 12)], C(86, 70, 122))
        _v9_gun_grip(c, 18, 22, 9, 8, C(46, 34, 64))
        c.line(44, 8, 52, 3, C(176, 148, 236), 2)
        c.circle(53, 2, 2.4, C(226, 208, 255))

    elif wid == "flamer":
        c.rect(10, 12, 30, 10, C(88, 70, 58))
        c.rect(12, 12, 24, 2, C(164, 142, 112))
        c.rect(8, 8, 15, 8, C(150, 62, 38))
        c.rect(10, 9, 11, 2, C(230, 132, 76))
        c.rect(8, 8, 3, 8, C(78, 32, 22))
        c.rect(38, 13, 10, 7, C(58, 60, 64))
        c.poly([(46, 10), (56, 8), (62, 13), (62, 19), (56, 24), (46, 22)], C(96, 100, 108))
        c.poly([(48, 12), (55, 11), (59, 14), (59, 18), (55, 21), (48, 20)], C(40, 42, 46))
        c.circle(56, 16, 3.4, C(255, 172, 60))
        c.circle(56, 16, 1.6, C(255, 242, 190))
        _v9_gun_grip(c, 18, 22, 10, 9, C(52, 44, 38))
        c.ring(34, 17, 4, 1.2, C(168, 148, 116))

    elif wid == "rocket":
        c.rect(8, 10, 42, 12, C(78, 92, 74))
        c.rect(10, 10, 34, 3, C(138, 158, 124))
        c.rect(12, 18, 30, 3, C(48, 58, 46))
        c.poly([(50, 8), (62, 13), (62, 19), (50, 22)], C(186, 62, 48))
        c.poly([(54, 10), (60, 13), (60, 19), (54, 20)], C(238, 108, 76))
        c.circle(58, 16, 2.4, C(255, 214, 148))
        c.poly([(12, 10), (4, 6), (4, 26), (12, 22)], C(54, 64, 52))
        for xx in (16, 22, 28):
            c.line(xx, 11, xx + 4, 21, C(226, 178, 58), 2)
        _v9_gun_grip(c, 22, 21, 10, 9, C(54, 50, 42))
        c.rect(34, 6, 10, 4, C(64, 76, 62))
        c.circle(39, 8, 2, C(255, 156, 60))

    elif wid == "splitter":
        c.rect(10, 13, 26, 8, C(58, 78, 66))
        c.rect(12, 13, 20, 2, C(124, 156, 134))
        for i, dy in enumerate((-5, 0, 5)):
            c.rect(34, 15 + dy - 2, 24, 4, C(72, 92, 78))
            c.rect(36, 15 + dy - 2, 20, 1, C(152, 186, 158))
            c.poly([(58, 13 + dy), (64, 15 + dy), (58, 17 + dy)], C(146, 238, 172))
        c.circle(30, 17, 3, C(120, 236, 156))
        c.ring(30, 17, 5, 1, C(120, 236, 156, 160))
        _v9_gun_grip(c, 18, 20, 10, 10, C(44, 56, 48))

    elif wid == "lava":
        c.rect(8, 10, 40, 13, C(68, 52, 46))
        c.rect(10, 10, 34, 3, C(126, 96, 82))
        c.rect(12, 18, 30, 3, C(44, 34, 32))
        c.rect(12, 12, 14, 8, C(186, 62, 32))
        c.rect(14, 13, 10, 2, C(255, 152, 62))
        c.line(18, 13, 17, 19, C(255, 206, 96), 1.2)
        c.line(22, 13, 23, 19, C(255, 206, 96), 1.2)
        c.rect(42, 12, 8, 9, C(56, 52, 50))
        c.poly([(48, 8), (62, 10), (62, 22), (48, 24)], C(102, 58, 44))
        c.poly([(50, 10), (60, 11), (60, 21), (50, 22)], C(38, 32, 32))
        c.circle(55, 16, 4, C(255, 118, 36))
        c.circle(55, 16, 2, C(255, 228, 142))
        _v9_gun_grip(c, 20, 22, 10, 8, C(50, 40, 36))
        for xx in (10, 24, 38):
            c.circle(xx, 8, 2, alpha(C(255, 132, 48, 255), 120))

    elif wid == "boomerang":
        c.poly([(8, 8), (28, 10), (44, 15), (56, 8), (60, 14), (46, 22), (60, 26), (54, 30), (34, 22), (12, 22)], C(186, 142, 72))
        c.poly([(10, 10), (28, 12), (42, 16), (54, 11), (56, 14), (42, 19), (54, 24), (50, 26), (34, 20), (12, 19)], C(238, 198, 116))
        c.line(14, 12, 30, 15, C(120, 82, 38), 1.4)
        c.line(34, 17, 48, 22, C(120, 82, 38), 1.4)
        c.rect(24, 20, 12, 8, C(104, 64, 32))
        c.rect(26, 21, 8, 2, C(166, 112, 62))
        c.circle(30, 25, 3, C(232, 190, 104))
        c.circle(30, 25, 1.4, C(86, 52, 28))

    elif wid == "chain":
        c.rect(8, 12, 30, 9, C(72, 66, 58))
        c.rect(10, 12, 24, 2, C(142, 132, 112))
        c.circle(38, 16, 11, C(54, 50, 46))
        c.circle(38, 16, 9, C(112, 100, 82))
        for a in range(0, 360, 60):
            rad = math.radians(a)
            c.line(38, 16, 38 + math.cos(rad) * 8, 16 + math.sin(rad) * 8, C(60, 54, 46), 1.4)
            c.circle(38 + math.cos(rad) * 8, 16 + math.sin(rad) * 8, 2, C(176, 164, 136))
        c.rect(50, 13, 6, 6, C(72, 66, 58))
        for i, xx in enumerate((52, 57, 62)):
            c.ring(xx, 20 + (i % 2) * 3, 3, 1.4, C(190, 190, 182))
        c.circle(62, 24, 2.4, C(128, 126, 118))
        _v9_gun_grip(c, 18, 20, 10, 10, C(52, 46, 40))
        c.circle(20, 8, 2.4, C(196, 166, 92))

    elif wid == "revolver":
        # 重型左轮：长管 + 转轮 + 木握把
        c.rect(22, 9, 32, 5, st_d)
        c.rect(24, 8, 28, 2, metal_l)
        c.rect(54, 7, 8, 7, metal_d)
        c.rect(57, 8, 3, 5, C(18, 20, 26))
        c.circle(31, 14, 7, C(126, 116, 98))
        c.circle(31, 14, 5.2, C(176, 162, 132))
        for dx in (-2.6, 0.0, 2.6):
            c.circle(31 + dx, 14, 1.3, C(44, 40, 36))
        c.poly([(18, 7), (24, 6), (21, 11)], metal_d)
        _v9_gun_grip(c, 25, 17, 11, 13, wood_d)
        c.ring(38, 18, 4.5, 1.4, metal_d)
        c.rect(46, 5, 2, 3, metal_l)
        c.rect(16, 13, 5, 4, C(72, 64, 52))

    elif wid == "bow":
        # 猎风长弓：弓臂 + 弦 + 搭箭
        c.poly([(20, 3), (9, 16), (20, 29), (25, 16)], wood)
        c.poly([(18, 6), (12, 16), (18, 26), (22, 16)], wood_l)
        c.rect(22, 12, 10, 8, wood_d)
        c.line(20, 4, 20, 28, C(232, 226, 204), 1.2)
        c.line(20, 16, 56, 16, C(176, 142, 86), 1.6)
        c.poly([(56, 13), (63, 16), (56, 19)], C(196, 224, 230))
        c.poly([(20, 13), (15, 12), (18, 16)], C(120, 176, 96))
        c.poly([(20, 19), (15, 20), (18, 16)], C(120, 176, 96))
        c.circle(27, 16, 2, gold)

    elif wid == "blunderbuss":
        # 喇叭霰弹：黄铜机匣 + 扩张枪口
        c.rect(16, 10, 28, 10, C(176, 126, 54))
        c.rect(18, 10, 22, 2, C(232, 180, 96))
        c.rect(6, 12, 14, 8, wood_d)
        c.poly([(44, 7), (61, 10), (61, 22), (44, 25)], C(126, 100, 54))
        c.poly([(46, 10), (58, 12), (58, 20), (46, 22)], C(196, 154, 76))
        c.rect(56, 12, 5, 8, C(28, 22, 18))
        _v9_gun_grip(c, 22, 18, 11, 12, wood)
        c.rect(18, 7, 12, 3, gold)
        c.circle(34, 15, 2.2, C(72, 48, 28))

    elif wid == "railgun":
        # 磁轨穿刺：双导轨 + 线圈 + 蓝色束流
        c.rect(12, 12, 30, 8, C(46, 54, 66))
        c.line(10, 9, 58, 9, metal_l, 2)
        c.line(10, 19, 58, 19, metal_l, 2)
        for xx in (24, 31, 38):
            c.ring(xx, 14, 4.5, 1.6, C(120, 226, 246, 210))
        c.rect(46, 11, 14, 6, C(30, 38, 50))
        c.rect(50, 12, 8, 4, C(120, 242, 255))
        c.rect(8, 10, 6, 10, C(58, 66, 78))
        _v9_gun_grip(c, 20, 20, 10, 10, C(38, 46, 56))
        c.circle(14, 15, 1.8, C(220, 252, 255))

    elif wid == "frostbow":
        # 冰棱弓：冰晶弓臂 + 冰箭
        c.poly([(20, 3), (9, 16), (20, 29), (25, 16)], C(108, 176, 214))
        c.poly([(18, 7), (13, 16), (18, 25), (22, 16)], C(210, 246, 255))
        c.rect(22, 12, 10, 8, C(70, 104, 132))
        c.line(20, 4, 20, 28, C(236, 252, 255), 1.1)
        c.line(20, 16, 56, 16, C(160, 220, 244), 1.6)
        c.poly([(56, 12), (63, 16), (56, 20), (52, 16)], C(226, 250, 255))
        c.poly([(20, 3), (16, 0), (23, 5)], C(170, 226, 246))
        c.poly([(20, 29), (16, 32), (23, 27)], C(170, 226, 246))
        c.circle(27, 16, 2, C(180, 236, 250))

    elif wid == "plasma":
        # 等离子三连发：三根平行管 + 紫核心
        c.rect(14, 8, 30, 14, C(46, 40, 66))
        c.rect(16, 8, 24, 2, C(122, 110, 166))
        for yy in (9, 14, 19):
            c.rect(42, yy - 1, 16, 4, C(66, 56, 96))
            c.rect(45, yy, 10, 1.6, C(170, 130, 246))
        c.circle(30, 15, 6, C(96, 70, 166))
        c.circle(30, 15, 3, C(220, 188, 255))
        c.circle(29, 14, 1.2, C(255, 255, 255))
        c.ring(30, 15, 9, 1, C(170, 130, 246, 140))
        _v9_gun_grip(c, 18, 22, 10, 8, C(38, 32, 54))

    elif wid == "meteor":
        # 陨星炮：粗短炮管 + 红弹头 + 尾翼
        c.rect(10, 10, 32, 13, C(74, 58, 48))
        c.rect(12, 10, 26, 3, C(126, 96, 76))
        c.rect(38, 8, 10, 17, metal_d)
        c.circle(51, 16, 8, C(186, 52, 34))
        c.circle(52, 15, 5, C(255, 118, 52))
        c.circle(53, 14, 2, C(255, 226, 150))
        c.poly([(44, 10), (38, 5), (43, 15)], C(92, 38, 28))
        c.poly([(44, 22), (38, 27), (43, 17)], C(92, 38, 28))
        _v9_gun_grip(c, 18, 23, 11, 7, C(50, 38, 32))
        for xx in (14, 22, 30):
            c.circle(xx, 16, 1.5, C(226, 178, 92))

    elif wid == "void":
        # 虚空追猎者：暗紫球形炮 + 眼状核心
        c.rect(10, 10, 30, 12, C(34, 26, 54))
        c.rect(12, 10, 24, 2, C(92, 72, 132))
        c.circle(43, 16, 10, C(52, 34, 88))
        c.circle(43, 16, 7.2, C(126, 78, 196))
        c.circle(43, 16, 3.6, C(24, 12, 40))
        c.circle(42, 15, 1.4, C(230, 206, 255))
        c.ring(43, 16, 13, 1.2, C(150, 96, 226, 150))
        c.poly([(34, 8), (28, 3), (33, 13)], C(72, 48, 108))
        c.poly([(34, 24), (28, 29), (33, 19)], C(72, 48, 108))
        _v9_gun_grip(c, 18, 22, 10, 8, C(30, 22, 44))

    elif wid == "carbine":
        # 游击步枪：木护木 + 细长枪管 + 小瞄具，最“朴素”的一把
        _v9_gun_base(c, 12, 10, 34, 8, C(96, 118, 82))
        c.rect(44, 9, 14, 4, metal_d)
        c.rect(12, 9, 28, 2, C(160, 188, 126))
        c.rect(22, 14, 14, 4, wood)
        c.rect(30, 6, 10, 3, C(58, 72, 50))
        c.rect(33, 4, 3, 2, metal_l)
        _v9_gun_grip(c, 20, 18, 9, 12, wood)

    elif wid == "bubble":
        # 泡泡枪：圆胖储液罐 + 喇叭口，弹体大、飞得慢
        c.circle(22, 17, 10, C(70, 158, 196))
        c.circle(22, 17, 7, C(140, 216, 244))
        c.circle(19, 14, 2.2, C(240, 252, 255))
        c.rect(30, 13, 14, 8, C(56, 132, 172))
        c.rect(44, 10, 8, 14, C(110, 198, 232))
        c.circle(52, 17, 5.4, C(64, 148, 190))
        c.circle(52, 17, 3.2, C(180, 236, 252))
        _v9_gun_grip(c, 14, 24, 9, 6, C(44, 100, 132))

    elif wid == "uzi":
        # 微型冲锋枪：短机匣 + 长弹匣 + 折叠托
        _v9_gun_base(c, 16, 9, 24, 9, st)
        c.rect(38, 10, 13, 6, metal_d)
        c.rect(16, 8, 16, 2, st_l)
        c.rect(26, 17, 7, 14, metal_d)
        c.rect(28, 18, 3, 10, metal)
        c.rect(10, 10, 8, 2, metal_d)
        _v9_gun_grip(c, 36, 16, 8, 12, C(56, 62, 58))
        c.rect(49, 7, 2, 4, metal_l)

    elif wid == "sawnoff":
        # 双管短喷：两根粗管并排，枪口像被锯短
        c.rect(10, 8, 34, 7, metal_d)
        c.rect(10, 17, 34, 7, metal_d)
        c.rect(12, 9, 30, 2, metal_l)
        c.rect(12, 18, 30, 2, metal)
        c.rect(42, 7, 10, 9, st_d)
        c.rect(42, 16, 10, 9, st_d)
        c.rect(6, 9, 6, 6, wood)
        _v9_gun_grip(c, 18, 24, 12, 7, wood)

    elif wid == "poisonbow":
        # 腐蚀弓：弓臂 + 一支滴着毒的箭
        c.polyline([(44, 4), (54, 10), (56, 17), (54, 24), (44, 30)], C(92, 126, 54), 3.0)
        c.line(44, 4, 44, 30, C(210, 224, 190), 1.0)
        c.rect(14, 15, 32, 3, C(128, 96, 54))
        c.poly([(46, 12), (54, 16.5), (46, 21)], C(150, 210, 82))
        c.circle(48, 16.5, 3.4, C(126, 220, 96))
        c.circle(47, 15.5, 1.2, C(226, 255, 190))
        _v9_gun_grip(c, 24, 17, 8, 13, C(78, 58, 36))

    elif wid == "grenade":
        # 榴弹发射器：鼓型弹巢 + 短粗炮口
        c.circle(28, 16, 12, C(70, 66, 56))
        c.circle(28, 16, 8, C(120, 108, 82))
        for i in range(6):
            a = i * math.pi / 3.0
            c.circle(28 + math.cos(a) * 6.0, 16 + math.sin(a) * 6.0, 2.4, C(48, 44, 38))
        c.rect(38, 11, 18, 10, C(58, 56, 50))
        c.rect(54, 9, 7, 14, metal_d)
        c.circle(56, 16, 4.0, C(28, 28, 30))
        _v9_gun_grip(c, 16, 22, 10, 8, wood)
        c.rect(20, 4, 10, 3, C(196, 150, 62))

    elif wid == "frostcannon":
        # 霜冻炮：冰晶炮管 + 霜环
        c.rect(10, 10, 30, 12, C(58, 86, 118))
        c.rect(12, 10, 24, 3, C(140, 190, 226))
        c.rect(38, 8, 12, 16, C(96, 150, 196))
        for i in range(3):
            c.poly([(50 + i * 3, 6), (56 + i * 3, 16), (50 + i * 3, 26)], C(176, 226, 252))
        c.poly([(44, 6), (50, 16), (44, 26)], C(214, 242, 255))
        c.circle(46, 16, 4, C(122, 208, 248))
        _v9_gun_grip(c, 18, 22, 10, 8, C(42, 62, 86))

    elif wid == "shockrifle":
        # 电弧步枪：线圈加速管 + 电极
        _v9_gun_base(c, 10, 10, 30, 10, C(96, 108, 140))
        c.rect(40, 9, 16, 12, C(52, 60, 86))
        for xx in (42, 47, 52):
            c.rect(xx, 7, 2, 16, C(150, 190, 240))
        c.rect(12, 9, 24, 2, C(186, 208, 246))
        c.polyline([(44, 6), (48, 11), (45, 16), (49, 22), (46, 27)], C(130, 220, 255), 1.4)
        _v9_gun_grip(c, 18, 20, 10, 10, C(44, 52, 74))

    elif wid == "staff":
        # 奥术法杖：木杖 + 顶端悬浮水晶
        c.line(12, 26, 48, 10, C(96, 72, 48), 3.0)
        c.line(12, 26, 48, 10, C(148, 116, 78), 1.0)
        c.circle(49, 10, 8, C(58, 36, 92))
        c.poly([(49, 1), (55, 10), (49, 19), (43, 10)], C(176, 130, 246))
        c.poly([(49, 4), (52, 10), (49, 16), (46, 10)], C(232, 208, 255))
        c.ring(49, 10, 11, 1.2, C(170, 130, 246, 160))
        _v9_gun_grip(c, 16, 22, 8, 8, C(70, 52, 36))

    elif wid == "trishot":
        # 三叉散射：三根短管品字排开
        c.rect(12, 6, 34, 6, metal_d)
        c.rect(12, 13, 34, 6, metal)
        c.rect(12, 20, 34, 6, metal_d)
        for yy in (6, 13, 20):
            c.rect(12, yy, 30, 2, metal_l)
        c.rect(44, 4, 10, 24, st_d)
        for yy in (7, 14, 21):
            c.circle(52, yy + 2, 2.2, C(20, 22, 26))
        _v9_gun_grip(c, 18, 24, 11, 7, wood)

    elif wid == "drill":
        # 穿甲钻头：锥形钻头，一眼知道是“穿透”武器
        c.rect(10, 12, 26, 8, C(88, 80, 66))
        c.rect(12, 12, 22, 2, C(152, 140, 112))
        c.poly([(36, 8), (56, 16), (36, 24)], metal)
        c.poly([(36, 12), (50, 16), (36, 20)], metal_d)
        for i in range(3):
            c.line(38 + i * 5, 9 + i, 44 + i * 5, 23 - i, C(226, 236, 248), 1.0)
        c.rect(8, 11, 6, 10, C(52, 48, 42))
        _v9_gun_grip(c, 16, 20, 9, 10, C(58, 52, 44))

    elif wid == "starfall":
        # 星陨杖：短杖 + 顶部星形晶体，传说级的“星”
        c.line(10, 27, 44, 12, C(74, 52, 66), 3.0)
        c.circle(46, 11, 11, C(70, 32, 62))
        pts = []
        for i in range(10):
            a = -math.pi * 0.5 + math.pi * 2.0 * i / 10.0
            rr = 9.0 if i % 2 == 0 else 4.0
            pts.append((46 + math.cos(a) * rr, 11 + math.sin(a) * rr))
        c.poly(pts, C(255, 176, 232))
        c.circle(46, 11, 3.2, C(255, 246, 210))
        c.ring(46, 11, 13, 1.2, C(255, 176, 232, 150))
        _v9_gun_grip(c, 16, 23, 8, 7, C(64, 46, 58))

    else:
        _v9_gun_base(c, 12, 10, 38, 10, metal)
        _v9_gun_grip(c, 24, 18, 10, 12, wood)

    _v9_outline(c)
    return c


# ============================================================
#  主入口
# ============================================================

# ============================================================
#  v11：序列帧、属性容器、尖刺、光标
#  帧全部从 v9 立绘“后处理”出来：同一画布、同一脚底基线，
#  运行期只要按帧取图，脚底不会漂。
# ============================================================

def compose(base, bands):
    """把 base 的若干矩形区域整体平移，其余像素原样保留。
    bands: [(x0, y0, x1, y1, dx, dy), ...]"""
    w, h = base.w, base.h
    out = Canvas(w, h)

    def in_band(x, y):
        for (x0, y0, x1, y1, _, _) in bands:
            if x0 <= x < x1 and y0 <= y < y1:
                return True
        return False

    for y in range(h):
        for x in range(w):
            if in_band(x, y):
                continue
            i = (y * w + x) * 4
            out.px[i:i + 4] = base.px[i:i + 4]

    for (x0, y0, x1, y1, dx, dy) in bands:
        for y in range(max(0, y0), min(h, y1)):
            for x in range(max(0, x0), min(w, x1)):
                tx, ty = x + dx, y + dy
                if 0 <= tx < w and 0 <= ty < h:
                    i = (y * w + x) * 4
                    j = (ty * w + tx) * 4
                    out.px[j:j + 4] = base.px[i:i + 4]
    return out


def squash(base, sx, sy, anchor_y=None):
    """以底部中心为基线整体缩放（最近邻）：呼吸、弹跳、蓄力都用它。"""
    w, h = base.w, base.h
    if anchor_y is None:
        anchor_y = float(h) - 1.0
    cx = w * 0.5
    out = Canvas(w, h)
    for y in range(h):
        sy_src = (y + 0.5 - anchor_y) / sy + anchor_y - 0.5
        iy = int(math.floor(sy_src + 0.5))
        if iy < 0 or iy >= h:
            continue
        for x in range(w):
            sx_src = (x + 0.5 - cx) / sx + cx - 0.5
            ix = int(math.floor(sx_src + 0.5))
            if ix < 0 or ix >= w:
                continue
            i = (iy * w + ix) * 4
            if base.px[i + 3] == 0:
                continue
            j = (y * w + x) * 4
            out.px[j:j + 4] = base.px[i:i + 4]
    return out


def player_frames(pid):
    """角色 4 帧走 + 2 帧待机：腿交替抬起，身体跟着上下晃。"""
    base = player_v9(pid)
    body = (0, 0, 96, 65)
    leg_l = (28, 65, 48, 96)
    leg_r = (48, 65, 68, 96)
    return {
        "idle0": base,
        "idle1": compose(base, [(body[0], body[1], body[2], body[3], 0, 1)]),
        "run0": base,
        "run1": compose(base, [(leg_l[0], leg_l[1], leg_l[2], leg_l[3], 0, -3),
                               (body[0], body[1], body[2], body[3], -1, -1)]),
        "run2": compose(base, [(body[0], body[1], body[2], body[3], 1, 1)]),
        "run3": compose(base, [(leg_r[0], leg_r[1], leg_r[2], leg_r[3], 0, -3),
                               (body[0], body[1], body[2], body[3], 1, -1)]),
    }


def enemy_frames(kind):
    """敌人 4 帧蠕动：站立 → 压扁 → 上抬 → 拉长。黏液怪幅度更大。"""
    base = enemy_v9(kind)
    if kind == "slime":
        return [base, squash(base, 1.10, 0.86), compose(base, [(0, 0, 96, 58, 0, -2)]),
                squash(base, 0.93, 1.09)]
    return [base, squash(base, 1.05, 0.94), compose(base, [(0, 0, 96, 60, 0, -1)]),
            squash(base, 0.97, 1.04)]


def boss_frames(bid):
    """首领 4 帧呼吸：体型大，幅度收小，避免看着像果冻。"""
    base = {1: boss_guardian_v9(), 2: boss_twins_v9(), 3: boss_eye_v9()}[bid]
    return [base, squash(base, 1.03, 0.96), compose(base, [(0, 0, 144, 96, 0, -1)]),
            squash(base, 0.98, 1.03)]


def barrel_kind(kind):
    """五种属性容器：桶身换色 + 中段换成属性徽记，一眼能分清。"""
    c = Canvas(40, 48)
    pal = {
        "explosive": (C(168, 62, 48), C(236, 190, 62), C(255, 196, 90)),
        "ice": (C(58, 118, 168), C(170, 232, 255), C(230, 248, 255)),
        "poison": (C(58, 128, 62), C(170, 240, 110), C(210, 255, 170)),
        "shock": (C(86, 78, 168), C(190, 210, 255), C(240, 246, 255)),
        "heal": (C(168, 128, 58), C(255, 232, 150), C(255, 250, 220)),
    }[kind]
    base, band, lamp = pal

    c.ellipse(20, 44, 15.0, 4.0, C(0, 0, 0, 90))
    c.rect(7, 8, 26, 36, darken(base, 0.45))
    c.rect(8, 8, 24, 36, base)
    c.rect(10, 9, 7, 34, lighten(base, 0.16))
    c.rect(28, 9, 4, 34, darken(base, 0.22))
    c.ellipse(20, 8, 12.0, 4.2, C(96, 88, 86, 255))
    c.ellipse(20, 8, 9.5, 3.0, C(60, 56, 60, 255))
    c.ellipse(20, 44, 12.0, 3.6, C(84, 76, 74, 255))
    for y in (16, 35):
        c.rect(7, y, 26, 3, C(86, 92, 104, 255))
        c.rect(7, y, 26, 1, C(140, 148, 162, 255))

    # 中段徽记
    c.rect(8, 22, 24, 10, darken(base, 0.30))
    if kind == "explosive":
        for i in range(-2, 7):
            x = 8 + i * 5
            c.line(x, 32, x + 5, 22, band, 2.0)
    elif kind == "ice":
        c.line(20, 22, 20, 32, band, 2.0)
        c.line(13, 27, 27, 27, band, 2.0)
        c.line(15, 23, 25, 31, band, 1.4)
        c.line(25, 23, 15, 31, band, 1.4)
    elif kind == "poison":
        c.circle(20, 26, 3.6, band)
        c.poly([(20, 22), (16.6, 27), (23.4, 27)], band)
        c.circle(15, 30, 1.6, band)
        c.circle(25, 30, 1.6, band)
    elif kind == "shock":
        c.poly([(22, 22), (15, 28), (20, 28), (17, 32), (25, 26), (20, 26)], band)
    else:
        c.rect(18, 23, 4, 8, band)
        c.rect(14, 25, 12, 4, band)

    c.circle(20, 12, 2.2, lamp)
    c.outline(INK)
    return c


def trap_spike():
    """尖刺地刺底座：暗铁板 + 铆钉 + 五个刺孔。刺本身由运行期按状态画。"""
    c = Canvas(48, 48)
    c.rect(4, 4, 40, 40, C(46, 46, 56, 255))
    c.rect(6, 6, 36, 36, C(70, 70, 84, 255))
    c.rect(6, 6, 36, 4, C(96, 96, 112, 255))
    c.rect(6, 38, 36, 4, C(40, 40, 50, 255))
    for (x, y) in ((10, 10), (38, 10), (10, 38), (38, 38)):
        c.circle(x, y, 2.4, C(120, 120, 136, 255))
        c.circle(x - 0.6, y - 0.6, 1.0, C(190, 190, 205, 255))
    for (x, y) in ((15, 15), (33, 15), (15, 33), (33, 33), (24, 24)):
        c.circle(x, y, 4.0, C(18, 18, 24, 255))
        c.circle(x, y, 2.4, C(8, 8, 12, 255))
    c.outline(INK)
    return c


def cursor_scope():
    """关卡内瞄准镜：外环 + 四个刻度 + 中心点。"""
    c = Canvas(64, 64)
    c.ring(32, 32, 26, 4.0, C(20, 18, 27, 200))
    c.ring(32, 32, 25, 2.4, C(255, 244, 214, 255))
    for (x0, y0, x1, y1) in ((32, 2, 32, 16), (32, 48, 32, 62), (2, 32, 16, 32), (48, 32, 62, 32)):
        c.line(x0, y0, x1, y1, C(20, 18, 27, 220), 5.0)
        c.line(x0, y0, x1, y1, C(255, 244, 214, 255), 2.2)
    c.circle(32, 32, 3.2, C(20, 18, 27, 230))
    c.circle(32, 32, 1.8, C(255, 120, 90, 255))
    return c


def cursor_menu():
    """菜单光标：金色箭头，热点在左上角。"""
    c = Canvas(32, 32)
    pts = [(3, 2), (3, 24), (9, 19), (13, 29), (17, 27), (13, 17), (21, 17)]
    c.poly(pts, C(20, 18, 27, 255))
    inner = [(5, 6), (5, 20), (10, 16), (14, 26), (15.5, 25), (11.5, 15), (17, 15)]
    c.poly(inner, C(232, 190, 78, 255))
    c.line(6, 8, 6, 17, C(255, 240, 190, 255), 1.4)
    return c


def main():
    write_png("tile_floor", tile_floor())
    write_png("tile_wall", tile_wall())
    write_png("tile_stone", tile_stone())

    for pid in ("knight", "mage", "assassin", "engineer"):
        write_png("player_" + pid, player_v9(pid))
        for fname, frame in player_frames(pid).items():
            write_png("player_%s_%s" % (pid, fname), frame)

    for kind in ("slime", "shooter", "rusher", "bomber", "sniper",
                 "orbit", "summoner", "tank", "warden", "hexer"):
        write_png("enemy_" + kind, enemy_v9(kind))
        for i, frame in enumerate(enemy_frames(kind)):
            write_png("enemy_%s_f%d" % (kind, i), frame)

    write_png("boss_guardian", boss_guardian_v9())
    write_png("boss_twins", boss_twins_v9())
    write_png("boss_eye", boss_eye_v9())
    for bid, bname in ((1, "boss_guardian"), (2, "boss_twins"), (3, "boss_eye")):
        for i, frame in enumerate(boss_frames(bid)):
            write_png("%s_f%d" % (bname, i), frame)

    for wid in ("pistol", "smg", "shotgun", "rifle", "laser", "sniper",
                "rocket", "boomerang", "chain", "homing", "flamer", "gatling",
                "dualpistol", "nailgun", "crossbow", "hmg", "frost", "wavegun",
                "venom", "splitter", "pulsar", "tesla", "lava", "prism",
                "revolver", "bow", "blunderbuss", "railgun", "frostbow",
                "plasma", "meteor", "void",
                "carbine", "bubble", "uzi", "sawnoff", "poisonbow", "grenade",
                "frostcannon", "shockrifle", "staff", "trishot", "drill", "starfall"):
        write_png("weapon_" + wid, weapon_v9(wid))

    write_png("barrel", barrel())
    for kind in ("explosive", "ice", "poison", "shock", "heal"):
        write_png("barrel_" + kind, barrel_kind(kind))
    write_png("trap_spike", trap_spike())
    write_png("cursor_scope", cursor_scope())
    write_png("cursor_menu", cursor_menu())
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
