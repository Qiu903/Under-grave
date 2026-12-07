extends Node2D
## 特效层：粒子、冲击环、闪电、碎片、伤害飘字、枪口焰。
## 普通混合层直接画；发光的部分丢给 add 子层（BLEND_MODE_ADD）。
## 所有贴图都走 GameArt，缺图时退化为圆 / 线段，不影响可玩性。

const MAX_PARTS := 420
const MAX_GLOWS := 260
const MAX_BOLTS := 40
const MAX_TEXTS := 70

var game = null
var add = null

var parts: Array = []    # 普通粒子：烟雾、碎屑
var glows: Array = []    # 加算粒子：火花、光点、枪口焰
var bolts: Array = []    # 加算折线：连锁闪电
var rings: Array = []    # 加算冲击环
var flashes: Array = []  # 枪口锥形火光
var texts: Array = []    # 飘字
var font: Font


func _ready() -> void:
    var f := SystemFont.new()
    f.font_names = PackedStringArray(["Microsoft YaHei", "SimHei", "Noto Sans CJK SC"])
    font = f
    add = preload("res://scripts/fx_add.gd").new()
    add.fx = self
    add_child(add)


# ============================================================
#  生成接口
# ============================================================

## 普通粒子（碎块 / 烟），带一点重力
func burst(pos: Vector2, color: Color, count: int, speed: float, size: float) -> void:
    for i in count:
        var a := randf() * TAU
        var v := Vector2(cos(a), sin(a)) * randf_range(speed * 0.25, speed)
        parts.append({
            "pos": pos, "vel": v,
            "life": randf_range(0.20, 0.46), "max": 0.46,
            "color": color, "size": size * randf_range(0.55, 1.25),
            "kind": "dot", "grav": 120.0, "drag": 2.8, "rot": 0.0, "spin": 0.0,
        })
    _trim()


## 定向火花：锥形喷射，用于命中 / 开火
func spark(pos: Vector2, color: Color, count: int, speed: float,
        dir := Vector2.ZERO, cone := 0.8) -> void:
    var base := dir.angle() if dir != Vector2.ZERO else randf() * TAU
    for i in count:
        var a := base + randf_range(-cone, cone) if dir != Vector2.ZERO else randf() * TAU
        var v := Vector2(cos(a), sin(a)) * randf_range(speed * 0.35, speed)
        glows.append({
            "pos": pos, "vel": v, "life": randf_range(0.12, 0.30), "max": 0.30,
            "color": color, "size": randf_range(2.0, 4.2), "drag": 3.4,
        })
    _trim()


## 柔和光点：不移动，原地淡出
func glow(pos: Vector2, color: Color, size: float, dur := 0.35) -> void:
    glows.append({
        "pos": pos, "vel": Vector2.ZERO, "life": dur, "max": dur,
        "color": color, "size": size, "drag": 0.0,
    })


## 冲击环：贴图软边 + 两条实线，远近都能看清
func ring(pos: Vector2, color: Color, radius: float, dur: float, width := 3.0) -> void:
    rings.append({
        "pos": pos, "r": radius, "t": 0.0, "dur": dur, "color": color, "w": width,
    })
    if rings.size() > 40:
        rings.pop_front()


## 连锁闪电：从 a 到 b 的折线，带分叉
func bolt(a: Vector2, b: Vector2, color: Color, width := 2.4) -> void:
    var pts := PackedVector2Array([a])
    var seg := 7
    var d: Vector2 = b - a
    var n := d.normalized().orthogonal()
    for i in range(1, seg):
        var t := float(i) / float(seg)
        var off: float = randf_range(-1.0, 1.0) * d.length() * 0.055
        pts.append(a + d * t + n * off)
    pts.append(b)
    bolts.append({"pts": pts, "life": 0.18, "max": 0.18, "color": color, "w": width})
    # 分叉
    if d.length() > 60.0:
        var mid: Vector2 = pts[seg / 2]
        var bd := (n * randf_range(-1.0, 1.0) + d.normalized() * 0.4).normalized()
        var pts2 := PackedVector2Array([mid])
        var cur := mid
        for i in 3:
            cur += bd * randf_range(10.0, 26.0)
            pts2.append(cur)
        bolts.append({"pts": pts2, "life": 0.13, "max": 0.13, "color": color, "w": width * 0.6})
    if bolts.size() > MAX_BOLTS:
        bolts.pop_front()


## 死亡碎块：带旋转和重力的方块
func debris(pos: Vector2, color: Color, count: int) -> void:
    for i in count:
        var a := randf() * TAU
        parts.append({
            "pos": pos, "vel": Vector2(cos(a), sin(a)) * randf_range(60.0, 240.0),
            "life": randf_range(0.35, 0.70), "max": 0.70,
            "color": color, "size": randf_range(2.0, 4.6),
            "kind": "shard", "grav": 260.0, "drag": 0.8,
            "rot": randf() * TAU, "spin": randf_range(-9.0, 9.0),
        })
    _trim()


## 烟雾：慢速扩散、快速变淡
func smoke(pos: Vector2, count: int, color := Color(0.55, 0.55, 0.62)) -> void:
    for i in count:
        var a := randf() * TAU
        parts.append({
            "pos": pos + Vector2(cos(a), sin(a)) * randf_range(0.0, 10.0),
            "vel": Vector2(cos(a), sin(a)) * randf_range(10.0, 60.0) + Vector2(0, -22),
            "life": randf_range(0.35, 0.75), "max": 0.75,
            "color": color, "size": randf_range(6.0, 13.0),
            "kind": "smoke", "grav": -30.0, "drag": 1.8,
            "rot": 0.0, "spin": 0.0,
        })
    _trim()


## 枪口：按武器类型给不同形状的锥形火光、火星和烟
func muzzle(pos: Vector2, dir: Vector2, color: Color, wid := "") -> void:
    var white := color.lerp(Color.WHITE, 0.55)
    match wid:
        "shotgun":
            flash(pos, dir, white, 38.0, 26.0, 0.11)
            spark(pos, white, 12, 340.0, dir, 0.60)
            smoke(pos + dir * 10.0, 3, Color(0.52, 0.48, 0.50))
            shake_hint(2.2)
        "rifle", "sniper":
            flash(pos, dir, white, 46.0, 8.0, 0.09)
            spark(pos, white, 5, 300.0, dir, 0.24)
            smoke(pos + dir * 8.0, 1, Color(0.52, 0.50, 0.54))
            shake_hint(1.6)
        "laser", "prism":
            flash(pos, dir, Color(0.86, 0.98, 1.0), 40.0, 6.0, 0.10)
            ring(pos + dir * 6.0, color, 22.0, 0.18, 2.0)
            spark(pos, white, 5, 260.0, dir, 0.18)
        "tesla":
            flash(pos, dir, Color(0.82, 0.96, 1.0), 30.0, 14.0, 0.10)
            for i in 3:
                var a := dir.angle() + randf_range(-0.8, 0.8)
                bolt(pos, pos + Vector2(cos(a), sin(a)) * randf_range(22.0, 46.0),
                        Color(0.72, 0.94, 1.0), 1.6)
        "rocket":
            flash(pos - dir * 6.0, -dir, Color(1.0, 0.66, 0.26), 26.0, 20.0, 0.14)
            spark(pos - dir * 4.0, Color(1.0, 0.74, 0.34), 9, 220.0, -dir, 0.7)
            smoke(pos + dir * 6.0, 4, Color(0.46, 0.42, 0.40))
            shake_hint(3.4)
        "flamer":
            glow(pos + dir * 10.0, Color(1.0, 0.72, 0.30), 15.0, 0.15)
            spark(pos, Color(1.0, 0.58, 0.18), 5, 180.0, dir, 0.45)
            smoke(pos + dir * 12.0, 2, Color(0.46, 0.36, 0.30))
        "frost", "wavegun":
            flash(pos, dir, Color(0.86, 0.98, 1.0), 28.0, 18.0, 0.12)
            ring(pos + dir * 4.0, color, 26.0, 0.25, 2.0)
            spark(pos, Color(0.86, 0.98, 1.0), 7, 200.0, dir, 0.5)
        "pulsar", "homing":
            flash(pos, dir, color, 26.0, 16.0, 0.11)
            ring(pos + dir * 5.0, color, 24.0, 0.22, 2.0)
            glow(pos, color, 14.0, 0.16)
        "boomerang", "chain":
            spark(pos, color, 5, 180.0, dir, 0.6)
            glow(pos, color, 10.0, 0.12)
        "revolver":
            flash(pos, dir, white, 34.0, 20.0, 0.12)
            spark(pos, white, 10, 320.0, dir, 0.55)
            smoke(pos + dir * 8.0, 2, Color(0.50, 0.46, 0.42))
            shake_hint(2.8)
        "bow", "frostbow":
            glow(pos + dir * 8.0, color, 12.0, 0.14)
            spark(pos, color, 5, 210.0, dir, 0.35)
            ring(pos + dir * 4.0, color, 18.0, 0.16, 1.6)
        "blunderbuss":
            flash(pos, dir, white, 42.0, 30.0, 0.12)
            spark(pos, white, 14, 360.0, dir, 0.72)
            smoke(pos + dir * 10.0, 3, Color(0.50, 0.46, 0.44))
            shake_hint(3.2)
        "railgun":
            flash(pos, dir, Color(0.82, 0.98, 1.0), 52.0, 7.0, 0.10)
            ring(pos + dir * 8.0, color, 26.0, 0.18, 2.0)
            spark(pos, white, 7, 320.0, dir, 0.22)
        "plasma":
            glow(pos, color, 15.0, 0.16)
            spark(pos, color, 6, 230.0, dir, 0.5)
            ring(pos + dir * 5.0, color, 20.0, 0.18, 1.6)
        "meteor":
            flash(pos - dir * 8.0, -dir, Color(1.0, 0.58, 0.18), 30.0, 24.0, 0.16)
            spark(pos - dir * 4.0, Color(1.0, 0.72, 0.30), 10, 240.0, -dir, 0.75)
            smoke(pos + dir * 8.0, 5, Color(0.40, 0.34, 0.30))
            shake_hint(4.0)
        "void":
            ring(pos + dir * 5.0, color, 24.0, 0.22, 1.8)
            glow(pos, color, 13.0, 0.18)
            spark(pos, color, 4, 160.0, dir, 0.6)
        _:
            flash(pos, dir, white, 26.0, 15.0, 0.10)
            spark(pos, white, 6, 270.0, dir, 0.42)
            if randf() < 0.45:
                smoke(pos + dir * 4.0, 1, Color(0.50, 0.48, 0.55))


## 锥形枪口火光，朝 dir 张开
func flash(pos: Vector2, dir: Vector2, color: Color, length: float, width: float, dur: float) -> void:
    flashes.append({
        "pos": pos, "dir": dir, "color": color, "len": length,
        "wid": width, "life": dur, "max": dur,
    })
    if flashes.size() > 48:
        flashes.pop_front()


## 通用命中：按元素和武器给不同的碎屑 / 光环 / 电弧
func hit(pos: Vector2, base_color: Color, element: String, wid: String,
        dir := Vector2.ZERO, crit := false) -> void:
    var c := base_color
    if element != "":
        c = GameArt.element_color(element)
    if crit:
        ring(pos, Color(1.0, 0.86, 0.44), 30.0, 0.22, 2.2)
    match element:
        "fire":
            burst(pos, Color(1.0, 0.62, 0.22), 7, 170.0, 2.4)
            spark(pos, Color(1.0, 0.82, 0.38), 7, 260.0, -dir, 0.9)
            glow(pos, Color(1.0, 0.58, 0.20), 12.0, 0.18)
            smoke(pos, 2, Color(0.42, 0.32, 0.28))
        "ice":
            debris(pos, Color(0.74, 0.94, 1.0), 5)
            spark(pos, Color(0.90, 0.99, 1.0), 8, 210.0, -dir, 0.8)
            ring(pos, Color(0.66, 0.92, 1.0), 24.0, 0.28, 1.6)
        "poison":
            burst(pos, Color(0.56, 0.94, 0.34), 9, 150.0, 2.6)
            glow(pos, Color(0.62, 1.0, 0.40), 11.0, 0.22)
            smoke(pos, 2, Color(0.36, 0.52, 0.30))
        "shock":
            spark(pos, Color(0.86, 0.98, 1.0), 9, 300.0, -dir, 1.0)
            glow(pos, Color(0.76, 0.94, 1.0), 14.0, 0.16)
            for i in 3:
                var a := randf() * TAU
                bolt(pos, pos + Vector2(cos(a), sin(a)) * randf_range(18.0, 42.0),
                        Color(0.78, 0.94, 1.0), 1.4)
        _:
            spark(pos, c.lerp(Color.WHITE, 0.25), 6, 240.0, -dir, 0.75)
            burst(pos, c, 4, 120.0, 1.7)
            if wid in ["rocket", "lava"]:
                smoke(pos, 2, Color(0.46, 0.38, 0.34))

    # 重型武器命中多一圈冲击
    if wid in ["shotgun", "sniper", "rocket", "hmg", "lava", "blunderbuss", "railgun", "revolver", "meteor"]:
        ring(pos, c, 20.0 if wid != "rocket" and wid != "meteor" else 34.0, 0.20, 2.0)

    # 新武器专属命中表现
    match wid:
        "bow", "frostbow":
            debris(pos, c.lerp(Color.WHITE, 0.35), 4)
            spark(pos, c, 5, 220.0, -dir, 0.6)
        "railgun":
            for i in 2:
                var a := randf() * TAU
                bolt(pos, pos + Vector2(cos(a), sin(a)) * randf_range(16.0, 34.0),
                        Color(0.78, 0.96, 1.0), 1.3)
        "meteor":
            smoke(pos, 3, Color(0.38, 0.30, 0.26))
            burst(pos, Color(1.0, 0.52, 0.18), 8, 210.0, 2.8)
            ring(pos, Color(1.0, 0.62, 0.24), 30.0, 0.24, 2.4)
        "void":
            glow(pos, c, 12.0, 0.22)
            ring(pos, c, 22.0, 0.24, 1.6)


## 子弹打墙：小尘点 + 火花，方向沿墙面反弹
func hit_wall(pos: Vector2, color: Color, wid: String, dir := Vector2.ZERO) -> void:
    spark(pos, color.lerp(Color.WHITE, 0.30), 4, 180.0, -dir, 0.9)
    smoke(pos, 1, Color(0.44, 0.42, 0.40))
    if wid in ["rocket", "lava"]:
        glow(pos, Color(1.0, 0.62, 0.24), 14.0, 0.2)


## 让 game 根据武器重量做轻微震动，没有 game 时静默
func shake_hint(power: float) -> void:
    if game != null:
        game.shake(power)


func text(pos: Vector2, amount: float, crit := false, tint := Color(1, 1, 1)) -> void:
    var s := str(int(round(maxf(0.0, amount))))
    texts.append({
        "pos": pos + Vector2(randf_range(-6, 6), -10.0),
        "vel": Vector2(randf_range(-24, 24), -95.0),
        "life": 0.62, "max": 0.62,
        "s": s, "crit": crit, "col": tint,
    })
    if texts.size() > MAX_TEXTS:
        texts.pop_front()


## v14：文字飘字，专门给元素反应这种“有名字”的事件用
func label(pos: Vector2, txt: String, tint := Color.WHITE) -> void:
    texts.append({
        "pos": pos, "vel": Vector2(0, -44),
        "life": 0.90, "max": 0.90,
        "s": txt, "crit": false, "col": tint, "label": true,
    })
    if texts.size() > MAX_TEXTS:
        texts.pop_front()


func _trim() -> void:
    if parts.size() > MAX_PARTS:
        parts = parts.slice(parts.size() - MAX_PARTS, parts.size())
    if glows.size() > MAX_GLOWS:
        glows = glows.slice(glows.size() - MAX_GLOWS, glows.size())


# ============================================================
#  更新
# ============================================================

func _process(delta: float) -> void:
    if not parts.is_empty():
        var alive: Array = []
        for p in parts:
            p["life"] -= delta
            if p["life"] > 0.0:
                p["pos"] += p["vel"] * delta
                p["vel"] *= 1.0 - float(p["drag"]) * delta
                var vp: Vector2 = p["vel"]
                vp.y += float(p["grav"]) * delta
                p["vel"] = vp
                p["rot"] = float(p["rot"]) + float(p["spin"]) * delta
                alive.append(p)
        parts = alive

    if not glows.is_empty():
        var ag: Array = []
        for g in glows:
            g["life"] -= delta
            if g["life"] > 0.0:
                g["pos"] += g["vel"] * delta
                g["vel"] *= 1.0 - float(g["drag"]) * delta
                ag.append(g)
        glows = ag

    if not bolts.is_empty():
        var ab: Array = []
        for b in bolts:
            b["life"] -= delta
            if b["life"] > 0.0:
                ab.append(b)
        bolts = ab

    if not rings.is_empty():
        var ar: Array = []
        for r in rings:
            r["t"] += delta
            if r["t"] < r["dur"]:
                ar.append(r)
        rings = ar

    if not flashes.is_empty():
        var af: Array = []
        for f in flashes:
            f["life"] -= delta
            if f["life"] > 0.0:
                af.append(f)
        flashes = af

    if not texts.is_empty():
        var at: Array = []
        for t in texts:
            t["life"] -= delta
            if t["life"] > 0.0:
                t["pos"] += t["vel"] * delta
                var vt: Vector2 = t["vel"]
                vt.y += 170.0 * delta
                t["vel"] = vt
                at.append(t)
        texts = at

    if not parts.is_empty() or not glows.is_empty() or not bolts.is_empty() \
            or not rings.is_empty() or not texts.is_empty() or not flashes.is_empty():
        queue_redraw()
        if add != null:
            add.queue_redraw()


# ============================================================
#  绘制
# ============================================================

func _draw() -> void:
    for p in parts:
        var a: float = clampf(float(p["life"]) / float(p["max"]), 0.0, 1.0)
        var c: Color = p["color"]
        c.a = a * 0.85
        if str(p["kind"]) == "smoke":
            var t := GameArt.tex("fx_smoke")
            if t != null:
                var s: float = float(p["size"]) * (1.6 - a * 0.6)
                draw_set_transform(p["pos"], 0.0, Vector2.ONE)
                draw_texture_rect(t, Rect2(-s * 0.5, -s * 0.5, s, s), false, c)
                draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
            else:
                draw_circle(p["pos"], float(p["size"]) * (1.4 - a * 0.4), c)
        elif str(p["kind"]) == "shard":
            draw_set_transform(p["pos"], float(p["rot"]), Vector2.ONE)
            draw_rect(Rect2(-float(p["size"]) * 0.5, -float(p["size"]) * 0.5,
                    float(p["size"]), float(p["size"])), c)
            draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
        else:
            draw_circle(p["pos"], float(p["size"]) * (0.35 + a * 0.65), c)

    if font == null:
        return
    for t in texts:
        var alpha: float = clampf(float(t["life"]) / float(t["max"]), 0.0, 1.0)
        var col: Color = t["col"]
        if bool(t.get("label", false)):
            col.a = alpha
            draw_string(font, t["pos"] + Vector2(1.0, 1.0) - Vector2(60.0, 0.0), t["s"],
                    HORIZONTAL_ALIGNMENT_CENTER, 120, 15, Color(0, 0, 0, alpha * 0.62))
            draw_string(font, t["pos"] - Vector2(60.0, 0.0), t["s"],
                    HORIZONTAL_ALIGNMENT_CENTER, 120, 15, col)
            continue
        if bool(t["crit"]):
            col = Color(1.0, 0.88, 0.40)
        col.a = alpha
        var fs: int = 24 if t["crit"] else 16
        if bool(t["crit"]):
            # 暴击先放大再回落，数字更有“打到了”的力度
            fs = 24 + int(8.0 * (1.0 - alpha))
        draw_string(font, t["pos"] + Vector2(1.0, 1.0), t["s"],
                HORIZONTAL_ALIGNMENT_CENTER, 62, fs, Color(0, 0, 0, alpha * 0.55))
        draw_string(font, t["pos"], t["s"], HORIZONTAL_ALIGNMENT_CENTER, 62, fs, col)


## add 子层回调：所有加算发光都画在这里
func draw_additive(ci: CanvasItem) -> void:
    var glow_tex := GameArt.tex("fx_glow")
    for g in glows:
        var a: float = clampf(float(g["life"]) / float(g["max"]), 0.0, 1.0)
        var c: Color = g["color"]
        c.a = a
        var s: float = float(g["size"]) * (0.6 + a * 0.8) * 2.0
        if glow_tex != null:
            ci.draw_set_transform(g["pos"], 0.0, Vector2.ONE)
            ci.draw_texture_rect(glow_tex, Rect2(-s, -s, s * 2.0, s * 2.0), false, c)
            ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
        else:
            ci.draw_circle(g["pos"], s, c)

    for b in bolts:
        var a2: float = clampf(float(b["life"]) / float(b["max"]), 0.0, 1.0)
        var c2: Color = b["color"]
        c2.a = a2 * 0.35
        ci.draw_polyline(b["pts"], c2, float(b["w"]) * 4.0, true)
        c2.a = a2 * 0.90
        ci.draw_polyline(b["pts"], c2, float(b["w"]), true)
        c2.a = a2
        ci.draw_polyline(b["pts"], c2.lerp(Color.WHITE, 0.65), maxf(1.0, float(b["w"]) * 0.45), true)

    # 枪口火光：实心锥 + 白色内芯
    for f in flashes:
        var kf: float = clampf(float(f["life"]) / float(f["max"]), 0.0, 1.0)
        var cf: Color = f["color"]
        var d: Vector2 = f["dir"]
        var n := d.orthogonal()
        var ln: float = float(f["len"]) * (0.35 + 0.65 * kf)
        var wd: float = float(f["wid"]) * kf
        cf.a = kf * 0.55
        ci.draw_colored_polygon(PackedVector2Array([
            f["pos"] + d * ln, f["pos"] + n * wd,
            f["pos"] + d * ln * 0.1, f["pos"] - n * wd,
        ]), cf)
        cf.a = kf * 0.95
        ci.draw_colored_polygon(PackedVector2Array([
            f["pos"] + d * ln * 0.78, f["pos"] + n * wd * 0.42,
            f["pos"] + d * ln * 0.05, f["pos"] - n * wd * 0.42,
        ]), cf.lerp(Color.WHITE, 0.55))

    var ring_tex := GameArt.tex("fx_ring")
    for r in rings:
        var k: float = float(r["t"]) / float(r["dur"])
        var rad: float = float(r["r"]) * (0.22 + 0.78 * k)
        var c3: Color = r["color"]
        c3.a = (1.0 - k) * 0.85
        if ring_tex != null:
            ci.draw_set_transform(r["pos"], k * 0.8, Vector2.ONE)
            ci.draw_texture_rect(ring_tex,
                    Rect2(-rad, -rad, rad * 2.0, rad * 2.0), false, c3)
            ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
        c3.a = (1.0 - k) * 0.55
        ci.draw_arc(r["pos"], rad, 0.0, TAU, 40, c3,
                float(r["w"]) * (1.0 - k) + 1.0, true)
