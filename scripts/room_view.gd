extends Node2D
## 只负责「画」当前房间：地板、墙、门、障碍、宝箱、商店台、祭坛、传送门。
## 碰撞体由 game.gd 生成，这里一律不碰物理。
## 贴图全部来自 GameArt；任何一张缺失都会退回几何绘制。

var game = null
var t := 0.0
var font: Font
var motes: Array = []
# v24：地板噪声的 RNG 复用。_draw_floor 每帧都会跑，之前每帧 new 一个 RNG 纯属白扔
var _drng := RandomNumberGenerator.new()


func _ready() -> void:
    var f := SystemFont.new()
    f.font_names = PackedStringArray(["Microsoft YaHei", "SimHei", "Noto Sans CJK SC"])
    font = f
    texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
    texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
    var rng := RandomNumberGenerator.new()
    rng.randomize()
    for i in 30:
        motes.append({
            "pos": Vector2(rng.randf_range(70.0, 1210.0), rng.randf_range(100.0, 594.0)),
            "vel": Vector2(rng.randf_range(-8.0, 8.0), rng.randf_range(-14.0, -3.0)),
            "size": rng.randf_range(1.0, 2.6),
            "phase": rng.randf() * TAU,
        })


func _process(delta: float) -> void:
    t += delta
    for m in motes:
        m["pos"] += m["vel"] * delta
        var p: Vector2 = m["pos"]
        if p.y < 96.0:
            p.y = 600.0
        if p.x < 64.0:
            p.x = 1216.0
        elif p.x > 1216.0:
            p.x = 64.0
        m["pos"] = p
    queue_redraw()


func _draw() -> void:
    if game == null or game.dungeon == null:
        return
    var r: Rect2 = GameConfig.ROOM_RECT
    var data: Dictionary = game.dungeon.rooms[game.current_cell]

    draw_rect(Rect2(0, 0, GameConfig.VIEW_W, GameConfig.VIEW_H), GameConfig.C_BG)
    _draw_floor(r, str(data["type"]))
    _draw_floor_marks()
    if str(data["type"]) == "vault":
        _draw_vault_decor(r)
    _draw_obstacles(data)
    _draw_walls(r, data)
    if str(data["type"]) == "start":
        _draw_entrance(r)
    _draw_items(data)
    _draw_portal(r, data)
    _draw_motes()


## v26：战场痕迹。画在地板之上、障碍与实体之下，不挡角色的脚
func _draw_floor_marks() -> void:
    var marks: Array = game.floor_marks
    if marks.is_empty():
        return
    var rng := _drng
    for m in marks:
        var p: Vector2 = m["pos"]
        rng.seed = int(m["seed"]) * 97 + 13
        if str(m["kind"]) == "blood":
            # 一摊主血 + 一圈溅射。第一版 r16~20 的大圆落在蓝灰地板上像块泥，
            # 第二版缩到 r4~6.5 又太弱看不见；这版主血 r7~10 带内芯，外圈 15px 内撒碎点
            var bp := p + Vector2(rng.randf_range(-4.0, 4.0), rng.randf_range(-3.0, 3.0))
            var br := rng.randf_range(7.0, 10.0)
            draw_circle(bp, br, Color(0.46, 0.05, 0.07, 0.70))
            draw_circle(bp, br * 0.58, Color(0.30, 0.02, 0.03, 0.66))
            for i in 6:
                var sp := p + Vector2(rng.randf_range(-16.0, 16.0), rng.randf_range(-12.0, 12.0))
                draw_circle(sp, rng.randf_range(1.6, 3.6), Color(0.38, 0.04, 0.06, 0.58))
        else:
            # 焦痕：中心一块黑，四周碎一圈小黑点，别用整块圆
            draw_circle(p, rng.randf_range(10.0, 13.0), Color(0.02, 0.02, 0.03, 0.46))
            for i in 6:
                var cp := p + Vector2(rng.randf_range(-19.0, 19.0), rng.randf_range(-14.0, 14.0))
                draw_circle(cp, rng.randf_range(2.0, 5.0), Color(0.05, 0.04, 0.03, 0.32))


## 每层的底色偏一点：一层冷灰、二层青苔、三层紫、深层暗红
## v18：宝库地面装饰。金环符文 + 满地散落的金币，撑起“白捡一屋金子”的感觉
func _draw_vault_decor(r: Rect2) -> void:
    var c: Vector2 = r.get_center()
    var pulse: float = 0.5 + 0.5 * sin(t * 1.6)
    draw_arc(c, 152.0, 0.0, TAU, 48, Color(1.0, 0.82, 0.40, 0.15 + 0.07 * pulse), 2.0, true)
    draw_arc(c, 120.0, 0.0, TAU, 40, Color(1.0, 0.88, 0.52, 0.10 + 0.05 * pulse), 1.2, true)
    for i in 12:
        var a: float = TAU * float(i) / 12.0 + t * 0.05
        var p: Vector2 = c + Vector2(cos(a), sin(a)) * 136.0
        draw_circle(p, 2.4, Color(1.0, 0.86, 0.46, 0.28 + 0.14 * sin(t * 2.0 + float(i))))

    var rng := RandomNumberGenerator.new()
    rng.seed = 20251
    for i in 52:
        var p2 := Vector2(rng.randf_range(r.position.x + 30.0, r.end.x - 30.0),
                rng.randf_range(r.position.y + 26.0, r.end.y - 26.0))
        if p2.distance_to(c) < 100.0:
            continue
        var rad: float = rng.randf_range(2.0, 4.4)
        draw_circle(p2 + Vector2(0, 2.0), rad, Color(0.0, 0.0, 0.0, 0.20))
        draw_circle(p2, rad, Color(0.90, 0.72, 0.26, 0.80))
        draw_circle(p2 + Vector2(-rad * 0.32, -rad * 0.32), rad * 0.34,
                Color(1.0, 0.95, 0.76, 0.90))


func _floor_tint(type: String) -> Color:
    var tint: Color = GameConfig.ROOM_TINT.get(type, GameConfig.C_FLOOR)
    var accent := Color(0.0, 0.0, 0.0)
    var f: int = int(game.floor_index)
    if f == 2:
        accent = Color(0.02, 0.10, 0.07)
    elif f == 3:
        accent = Color(0.10, 0.03, 0.10)
    elif f >= 4:
        accent = Color(0.12, 0.02, 0.03)
    return tint.lerp(tint + accent, 0.55)


func _draw_floor(r: Rect2, type: String) -> void:
    var tint := _floor_tint(type)
    if not GameArt.tile(self, "tile_floor", r, Color(tint.r * 1.30, tint.g * 1.30, tint.b * 1.30)):
        draw_rect(r, tint)
        var step := 64.0
        var alt := tint.lightened(0.05)
        for cy in int(ceil(r.size.y / step)):
            for cx in int(ceil(r.size.x / step)):
                if (cx + cy) % 2 == 0:
                    draw_rect(Rect2(r.position.x + cx * step, r.position.y + cy * step,
                            minf(step, r.end.x - (r.position.x + cx * step)),
                            minf(step, r.end.y - (r.position.y + cy * step))), alt)

    # 大块明暗斑：打散 64px 平铺的重复感（按房间种子固定，不会闪）
    var rng := _drng
    rng.seed = hash(game.current_cell) * 7919 + int(game.floor_index)
    for i in 9:
        var p := Vector2(
            rng.randf_range(r.position.x + 20.0, r.end.x - 20.0),
            rng.randf_range(r.position.y + 20.0, r.end.y - 20.0))
        var rad := rng.randf_range(50.0, 130.0)
        var a := rng.randf_range(0.018, 0.040)
        if rng.randf() < 0.55:
            draw_circle(p, rad, Color(0.0, 0.0, 0.0, a))
        else:
            draw_circle(p, rad, Color(1.0, 1.0, 1.0, a * 0.6))
    for i in 14:
        var p2 := Vector2(
            rng.randf_range(r.position.x + 8.0, r.end.x - 8.0),
            rng.randf_range(r.position.y + 8.0, r.end.y - 8.0))
        draw_rect(Rect2(p2, Vector2(rng.randf_range(1.0, 3.0), 1.0)),
                Color(0.0, 0.0, 0.0, rng.randf_range(0.10, 0.22)))

    # 墙脚的阴影：让地板和墙之间有厚度，而不是贴在一起
    var depth := 26.0
    for i in 6:
        var k := float(i) / 6.0
        var c := Color(0, 0, 0, 0.16 * (1.0 - k))
        draw_rect(Rect2(r.position.x, r.position.y + k * depth / 6.0, r.size.x, depth / 6.0 + 1.0), c)
        draw_rect(Rect2(r.position.x, r.end.y - (k + 1.0) * depth / 6.0, r.size.x, depth / 6.0 + 1.0), c)
        draw_rect(Rect2(r.position.x + k * depth / 6.0, r.position.y, depth / 6.0 + 1.0, r.size.y), c)
        draw_rect(Rect2(r.end.x - (k + 1.0) * depth / 6.0, r.position.y, depth / 6.0 + 1.0, r.size.y), c)

    # 首领房加一圈红色压迫感
    if type == "boss":
        var pulse: float = 0.06 + 0.03 * sin(t * 2.0)
        draw_rect(r.grow(-6.0), Color(1.0, 0.25, 0.30, pulse), false, 6.0)

    # v13 新房间：挑战房血色符文阵、陷阱房暗红警示边、休息房一圈暖绿
    if type == "challenge":
        var cc: Vector2 = r.get_center()
        draw_arc(cc, 168.0, -t * 0.22, -t * 0.22 + TAU, 56, Color(1.0, 0.30, 0.30, 0.13), 3.0, true)
        draw_arc(cc, 146.0, t * 0.30, t * 0.30 + TAU, 48, Color(1.0, 0.42, 0.34, 0.09), 2.0, true)
        for i in 8:
            var a := TAU * float(i) / 8.0 + t * 0.22
            var p1 := cc + Vector2(cos(a), sin(a)) * 150.0
            var p2 := cc + Vector2(cos(a), sin(a)) * 168.0
            draw_line(p1, p2, Color(1.0, 0.36, 0.34, 0.16), 3.0, true)
    elif type == "trap":
        draw_rect(r.grow(-4.0), Color(0.92, 0.26, 0.22, 0.10 + 0.03 * sin(t * 3.0)), false, 5.0)
        for i in 6:
            var x: float = r.position.x + 20.0 + float(i) * (r.size.x - 40.0) / 5.0
            draw_line(Vector2(x, r.position.y + 6.0), Vector2(x + 22.0, r.position.y + 22.0),
                    Color(0.9, 0.3, 0.25, 0.10), 3.0, true)
    elif type == "rest":
        var rc: Vector2 = r.get_center()
        draw_circle(rc + Vector2(0, 20), 150.0, Color(0.30, 0.85, 0.66, 0.030 + 0.012 * sin(t * 1.4)))
        draw_arc(rc, 118.0, 0.0, TAU, 48, Color(0.42, 1.0, 0.78, 0.07), 3.0, true)


## 起始房的入口：三级台阶 + 石门框，让“从门口走进来”在视觉上成立
func _draw_entrance(r: Rect2) -> void:
    var cx: float = r.get_center().x
    var by: float = r.end.y - 6.0
    var stone := Color(0.27, 0.29, 0.36)
    var stone_hi := Color(0.44, 0.47, 0.56)

    # 由内向外下行的三级台阶
    for i in 3:
        var w: float = 124.0 - float(i) * 16.0
        var y: float = by - float(i) * 9.0
        draw_rect(Rect2(cx - w * 0.5, y - 9.0, w, 9.0), stone.darkened(float(i) * 0.07))
        draw_rect(Rect2(cx - w * 0.5, y - 9.0, w, 2.0), stone_hi)
        draw_rect(Rect2(cx - w * 0.5, y - 9.0, 2.0, 9.0), Color(0.16, 0.17, 0.22))
        draw_rect(Rect2(cx + w * 0.5 - 2.0, y - 9.0, 2.0, 9.0), Color(0.16, 0.17, 0.22))

    # 门柱与拱顶
    var post := Color(0.19, 0.21, 0.27)
    draw_rect(Rect2(cx - 78.0, by - 88.0, 10.0, 88.0), post)
    draw_rect(Rect2(cx + 68.0, by - 88.0, 10.0, 88.0), post)
    draw_rect(Rect2(cx - 78.0, by - 88.0, 10.0, 3.0), stone_hi)
    draw_rect(Rect2(cx + 68.0, by - 88.0, 10.0, 3.0), stone_hi)
    draw_arc(Vector2(cx, by - 88.0), 78.0, PI, TAU, 28, post, 10.0, true)
    draw_arc(Vector2(cx, by - 88.0), 78.0, PI, TAU, 28, Color(0.36, 0.39, 0.48, 0.55), 2.0, true)

    # 门洞：内暗、底部有一层冷光
    draw_rect(Rect2(cx - 68.0, by - 84.0, 136.0, 84.0), Color(0.03, 0.04, 0.07, 0.88))
    for i in 8:
        var k := float(i) / 8.0
        draw_rect(Rect2(cx - 66.0, by - 20.0 - k * 26.0, 132.0, 2.0),
                Color(0.42, 0.62, 0.82, 0.05 * (1.0 - k)))
    var breathe: float = 0.10 + 0.05 * sin(t * 2.0)
    draw_rect(Rect2(cx - 48.0, by - 6.0, 96.0, 5.0), Color(0.42, 0.68, 0.92, breathe))


func _draw_obstacles(data: Dictionary) -> void:
    for ob in data["obstacles"]:
        var rect: Rect2 = ob
        if GameArt.tile(self, "tile_stone", rect):
            draw_rect(Rect2(rect.position, Vector2(rect.size.x, 4.0)), Color(0.52, 0.56, 0.68, 0.55))
            draw_rect(rect, Color(0, 0, 0, 0.55), false, 2.0)
        else:
            draw_rect(rect, GameConfig.C_OBSTACLE)
            draw_rect(Rect2(rect.position, Vector2(rect.size.x, 3.0)), GameConfig.C_OBSTACLE_HI)
            draw_rect(rect, Color(0, 0, 0, 0.35), false, 2.0)


func _draw_walls(r: Rect2, data: Dictionary) -> void:
    var th: float = GameConfig.WALL_THICKNESS
    var half_gap: float = GameConfig.DOOR_GAP * 0.5
    var c: Vector2 = r.get_center()
    var cell: Vector2i = game.current_cell
    var cleared: bool = data["cleared"]

    if game.dungeon.rooms.has(cell + Vector2i.UP):
        _wall_seg(Rect2(r.position.x - th, r.position.y - th, (c.x - half_gap) - (r.position.x - th), th), Vector2.DOWN)
        _wall_seg(Rect2(c.x + half_gap, r.position.y - th, (r.end.x + th) - (c.x + half_gap), th), Vector2.DOWN)
        var gu := Rect2(c.x - half_gap, r.position.y - th, GameConfig.DOOR_GAP, th)
        if game._crack_closed(cell, Vector2i.UP):
            _crack_wall(gu, Vector2.DOWN)
        else:
            _door(gu, cleared)
    else:
        _wall_seg(Rect2(r.position.x - th, r.position.y - th, r.size.x + th * 2.0, th), Vector2.DOWN)

    if game.dungeon.rooms.has(cell + Vector2i.DOWN):
        _wall_seg(Rect2(r.position.x - th, r.end.y, (c.x - half_gap) - (r.position.x - th), th), Vector2.UP)
        _wall_seg(Rect2(c.x + half_gap, r.end.y, (r.end.x + th) - (c.x + half_gap), th), Vector2.UP)
        var gd := Rect2(c.x - half_gap, r.end.y, GameConfig.DOOR_GAP, th)
        if game._crack_closed(cell, Vector2i.DOWN):
            _crack_wall(gd, Vector2.UP)
        else:
            _door(gd, cleared)
    else:
        _wall_seg(Rect2(r.position.x - th, r.end.y, r.size.x + th * 2.0, th), Vector2.UP)

    if game.dungeon.rooms.has(cell + Vector2i.LEFT):
        _wall_seg(Rect2(r.position.x - th, r.position.y - th, th, (c.y - half_gap) - (r.position.y - th)), Vector2.RIGHT)
        _wall_seg(Rect2(r.position.x - th, c.y + half_gap, th, (r.end.y + th) - (c.y + half_gap)), Vector2.RIGHT)
        var gl := Rect2(r.position.x - th, c.y - half_gap, th, GameConfig.DOOR_GAP)
        if game._crack_closed(cell, Vector2i.LEFT):
            _crack_wall(gl, Vector2.RIGHT)
        else:
            _door(gl, cleared)
    else:
        _wall_seg(Rect2(r.position.x - th, r.position.y - th, th, r.size.y + th * 2.0), Vector2.RIGHT)

    if game.dungeon.rooms.has(cell + Vector2i.RIGHT):
        _wall_seg(Rect2(r.end.x, r.position.y - th, th, (c.y - half_gap) - (r.position.y - th)), Vector2.LEFT)
        _wall_seg(Rect2(r.end.x, c.y + half_gap, th, (r.end.y + th) - (c.y + half_gap)), Vector2.LEFT)
        var gr := Rect2(r.end.x, c.y - half_gap, th, GameConfig.DOOR_GAP)
        if game._crack_closed(cell, Vector2i.RIGHT):
            _crack_wall(gr, Vector2.LEFT)
        else:
            _door(gr, cleared)
    else:
        _wall_seg(Rect2(r.end.x, r.position.y - th, th, r.size.y + th * 2.0), Vector2.LEFT)

    _draw_sconces(r)


## v18：裂痕墙。看起来就是一堵实墙，只有中间一道细缝在发光
func _crack_wall(rect: Rect2, inward: Vector2) -> void:
    _wall_seg(rect, inward)
    # 墙后透出来的光：远远就能看出这块墙不对
    var pulse: float = 0.5 + 0.5 * sin(t * 2.0)
    draw_rect(rect.grow(-2.0), Color(1.0, 0.74, 0.34, 0.06 + 0.06 * pulse))
    draw_rect(rect.grow(-7.0), Color(1.0, 0.84, 0.48, 0.10 + 0.11 * pulse))
    var gtex := GameArt.tex("fx_glow")
    if gtex != null:
        var gp: Vector2 = rect.get_center() + inward * 26.0
        draw_texture_rect(gtex, Rect2(gp.x - 96.0, gp.y - 96.0, 192.0, 192.0), false,
                Color(1.0, 0.72, 0.30, 0.09 + 0.05 * pulse))

    var long_axis: bool = rect.size.y > rect.size.x
    var pts := PackedVector2Array()
    var seg := 8
    var amp := 4.0
    for i in seg + 1:
        var k := float(i) / float(seg)
        var wob: float = sin(float(i) * 2.1 + t * 0.8) * amp
        if long_axis:
            pts.append(Vector2(rect.get_center().x + wob, rect.position.y + rect.size.y * k))
        else:
            pts.append(Vector2(rect.position.x + rect.size.x * k, rect.get_center().y + wob))
    draw_polyline(pts, Color(0.02, 0.02, 0.03, 0.92), 7.0, true)
    draw_polyline(pts, Color(1.0, 0.68, 0.28, 0.50 + 0.25 * pulse), 3.4, true)
    draw_polyline(pts, Color(1.0, 0.94, 0.70, 0.80), 1.2, true)

    # 两条分叉，让裂缝不像一条直线
    for b in 2:
        var idx: int = 2 + b * 3
        if idx >= pts.size():
            continue
        var base: Vector2 = pts[idx]
        var dirv := -1.0 if b == 0 else 1.0
        var sp := PackedVector2Array([
            base,
            base + (Vector2(0.0, 12.0 * dirv) if long_axis else Vector2(12.0 * dirv, 0.0)),
            base + (Vector2(7.0 * dirv, 21.0 * dirv) if long_axis else Vector2(21.0 * dirv, 7.0 * dirv)),
        ])
        draw_polyline(sp, Color(1.0, 0.80, 0.42, 0.55 + 0.20 * pulse), 1.6, true)


## 墙上的火把：给空房间一点温度和光源锚点
func _draw_sconces(r: Rect2) -> void:
    for i in 2:
        var x: float = r.get_center().x - 160.0 if i == 0 else r.get_center().x + 160.0
        var p := Vector2(x, r.position.y + 3.0)
        # 光晕（用软边贴图，避免硬边圆盘）
        var pulse := 0.10 + 0.03 * sin(t * 7.0 + float(i) * 2.1)
        var gtex := GameArt.tex("fx_glow")
        if gtex != null:
            draw_texture_rect(gtex, Rect2(p.x - 100.0, p.y - 120.0, 200.0, 200.0), false,
                    Color(1.0, 0.56, 0.22, pulse))
            draw_texture_rect(gtex, Rect2(p.x - 46.0, p.y - 66.0, 92.0, 92.0), false,
                    Color(1.0, 0.74, 0.34, pulse * 0.8))
        else:
            draw_circle(p + Vector2(0, -18), 86.0, Color(1.0, 0.62, 0.26, pulse * 0.26))
            draw_circle(p + Vector2(0, -16), 42.0, Color(1.0, 0.72, 0.34, pulse * 0.22))
        draw_rect(Rect2(p.x - 7.0, p.y - 10.0, 14.0, 4.0), Color(0.16, 0.17, 0.22))
        draw_rect(Rect2(p.x - 2.0, p.y - 10.0, 4.0, 12.0), Color(0.22, 0.23, 0.29))
        draw_rect(Rect2(p.x - 9.0, p.y - 12.0, 18.0, 3.0), Color(0.38, 0.33, 0.28))
        # 火焰
        var h: float = 16.0 + 3.0 * sin(t * 11.0 + float(i) * 1.7)
        draw_colored_polygon(PackedVector2Array([
            p + Vector2(-6, -12), p + Vector2(-3, -12 - h * 0.55),
            p + Vector2(0, -12 - h), p + Vector2(2, -12 - h * 0.62),
            p + Vector2(6, -12),
        ]), Color(1.0, 0.46, 0.16, 0.90))
        draw_colored_polygon(PackedVector2Array([
            p + Vector2(-3, -12), p + Vector2(0, -12 - h * 0.62),
            p + Vector2(2, -12 - h * 0.40), p + Vector2(3, -12),
        ]), Color(1.0, 0.86, 0.44))
        draw_circle(p + Vector2(0, -13), 2.4, Color(1.0, 0.96, 0.78))


func _wall_seg(rect: Rect2, inward: Vector2) -> void:
    if rect.size.x <= 0.5 or rect.size.y <= 0.5:
        return
    if not GameArt.tile(self, "tile_wall", rect):
        draw_rect(rect, GameConfig.C_WALL)
    else:
        draw_rect(rect, Color(0.0, 0.0, 0.0, 0.35), false, 2.0)

    var hl := 3.0
    if absf(inward.y) > 0.5:
        var y := rect.position.y
        if inward.y > 0.0:
            y = rect.position.y + rect.size.y - hl
        draw_rect(Rect2(rect.position.x, y, rect.size.x, hl), GameConfig.C_WALL_HI)
    else:
        var x := rect.position.x
        if inward.x > 0.0:
            x = rect.position.x + rect.size.x - hl
        draw_rect(Rect2(x, rect.position.y, hl, rect.size.y), GameConfig.C_WALL_HI)


func _door(rect: Rect2, cleared: bool) -> void:
    var col: Color = GameConfig.C_DOOR_OPEN if cleared else GameConfig.C_DOOR_LOCK
    # 门洞底色 + 两侧金属门柱
    draw_rect(rect, Color(0.05, 0.06, 0.09, 0.92))
    var post := 6.0
    if rect.size.x > rect.size.y:
        draw_rect(Rect2(rect.position.x, rect.position.y, post, rect.size.y), Color(0.30, 0.33, 0.42))
        draw_rect(Rect2(rect.end.x - post, rect.position.y, post, rect.size.y), Color(0.30, 0.33, 0.42))
    else:
        draw_rect(Rect2(rect.position.x, rect.position.y, rect.size.x, post), Color(0.30, 0.33, 0.42))
        draw_rect(Rect2(rect.position.x, rect.end.y - post, rect.size.x, post), Color(0.30, 0.33, 0.42))

    var glow := col
    glow.a = 0.34 + 0.24 * sin(t * 3.0)
    if rect.size.x > rect.size.y:
        draw_rect(Rect2(rect.position.x + 6.0, rect.position.y + 2.0, rect.size.x - 12.0, 3.0), glow)
        draw_rect(Rect2(rect.position.x + 6.0, rect.end.y - 5.0, rect.size.x - 12.0, 3.0), glow)
        draw_rect(Rect2(rect.position.x + 12.0, rect.position.y + 8.0, rect.size.x - 24.0, 2.0),
                Color(col.r, col.g, col.b, 0.14))
    else:
        draw_rect(Rect2(rect.position.x + 2.0, rect.position.y + 6.0, 3.0, rect.size.y - 12.0), glow)
        draw_rect(Rect2(rect.end.x - 5.0, rect.position.y + 6.0, 3.0, rect.size.y - 12.0), glow)
        draw_rect(Rect2(rect.position.x + 8.0, rect.position.y + 12.0, 2.0, rect.size.y - 24.0),
                Color(col.r, col.g, col.b, 0.14))


func _draw_items(data: Dictionary) -> void:
    # 祭坛本体：石台 + 金色符文环，两个货位浮在它两侧
    if str(data["type"]) == "altar":
        var c: Vector2 = GameConfig.ROOM_RECT.get_center()
        var pulse: float = 0.5 + 0.5 * sin(t * 1.8)
        draw_circle(c, 104.0, Color(1.0, 0.55, 0.42, 0.05 + 0.04 * pulse))
        # 地上一圈缓慢转动的符文环
        var ra := t * 0.25
        draw_arc(c, 76.0, ra, ra + TAU, 64, Color(1.0, 0.74, 0.38, 0.22 + 0.10 * pulse), 2.0, true)
        for i in 12:
            var a2: float = ra + TAU * float(i) / 12.0
            var p1 := c + Vector2(cos(a2), sin(a2)) * 70.0
            var p2 := c + Vector2(cos(a2), sin(a2)) * 80.0
            draw_line(p1, p2, Color(1.0, 0.78, 0.42, 0.16 + 0.10 * pulse), 2.0, true)
        if not GameArt.blit_rect(self, "altar", c + Vector2(0, 10), Vector2(112, 122)):
            draw_rect(Rect2(c.x - 42, c.y - 20, 84, 48), Color(0.22, 0.20, 0.26))
            draw_rect(Rect2(c.x - 42, c.y - 20, 84, 5), Color(0.45, 0.40, 0.42))

    # v21 契约房：紫法阵铺地，三块碑立在阵眼上，进门就知道这里不卖货、只做交易
    if str(data["type"]) == "pact":
        var pc: Vector2 = GameConfig.ROOM_RECT.get_center()
        var pp: float = 0.5 + 0.5 * sin(t * 1.4)
        draw_circle(pc + Vector2(0, 20), 196.0, Color(0.30, 0.10, 0.38, 0.05 + 0.03 * pp))
        var ang := -t * 0.18
        draw_arc(pc + Vector2(0, 20), 152.0, ang, ang + TAU, 64,
                Color(0.62, 0.34, 0.86, 0.18 + 0.08 * pp), 2.0, true)
        for i in 18:
            var a3: float = ang + TAU * float(i) / 18.0
            var q1 := pc + Vector2(0, 20) + Vector2(cos(a3), sin(a3)) * 144.0
            var q2 := pc + Vector2(0, 20) + Vector2(cos(a3), sin(a3)) * 159.0
            draw_line(q1, q2, Color(0.70, 0.42, 0.92, 0.12 + 0.10 * pp), 2.0, true)

    for item in data["items"]:
        if item.get("taken", false):
            continue
        var pos: Vector2 = item["pos"]
        var kind := str(item["kind"])

        if kind == "chest":
            _draw_chest(pos)
        elif kind == "altar_blood" or kind == "altar_gold" or kind == "altar_forge":
            _draw_altar_offer(pos, kind)
        elif kind == "spring":
            _draw_spring(pos)
        elif kind.begins_with("pact_"):
            _draw_pact_stone(pos, kind)
        else:
            _draw_shop_slot(pos, item)


## v21 契约碑：黑石方尖碑，碑面裂开的光按契约色走，头顶一枚对应符号
func _draw_pact_stone(pos: Vector2, kind: String) -> void:
    var pd := {}
    for pa in GameData.PACTS:
        if str(pa["kind"]) == kind:
            pd = pa
            break
    var ic: Color = pd.get("color", Color(0.80, 0.80, 0.90))
    var pulse: float = 0.5 + 0.5 * sin(t * 2.4 + float(kind.length()) * 1.7)
    var bob: float = sin(t * 2.0 + float(kind.length())) * 2.0

    var base := pos + Vector2(0, 8)
    var ip := pos + Vector2(0, -40 + bob)
    draw_circle(base, 36.0, Color(ic.r, ic.g, ic.b, 0.06 + 0.05 * pulse))

    # 碑体：下宽上窄的黑石，内层亮面把轮廓立起来
    var top := base + Vector2(0, -58)
    draw_colored_polygon(PackedVector2Array([
        base + Vector2(-21.0, 0.0), base + Vector2(21.0, 0.0),
        top + Vector2(13.0, 0.0), top + Vector2(-13.0, 0.0),
    ]), Color(0.08, 0.08, 0.11))
    draw_colored_polygon(PackedVector2Array([
        base + Vector2(-20.0, -3.0), base + Vector2(20.0, -3.0),
        top + Vector2(12.5, 5.0), top + Vector2(-12.5, 5.0),
    ]), Color(0.15, 0.14, 0.20))
    draw_rect(Rect2(base.x - 26.0, base.y - 2.0, 52.0, 7.0), Color(0.24, 0.22, 0.28))
    draw_rect(Rect2(base.x - 26.0, base.y - 2.0, 52.0, 2.0), Color(ic.r, ic.g, ic.b, 0.35))

    # 碑面裂纹：三条自上而下的折线，亮度随呼吸抖动
    for i in 3:
        var sx: float = -7.0 + 7.0 * float(i)
        var ln := PackedVector2Array([
            top + Vector2(sx, 9.0), top + Vector2(sx + 5.0, 23.0),
            top + Vector2(sx - 2.0, 38.0), top + Vector2(sx + 3.0, 49.0),
        ])
        draw_polyline(ln, Color(ic.r, ic.g, ic.b, 0.40 + 0.42 * pulse), 2.0, true)

    # 碑顶符号
    var sym := ip + Vector2(0, 8)
    if kind == "pact_blood":
        draw_circle(sym + Vector2(0, 2), 4.8, Color(ic.r, ic.g, ic.b, 0.92))
        draw_colored_polygon(PackedVector2Array([
            sym + Vector2(-4.0, 0.0), sym + Vector2(0, -8.5), sym + Vector2(4.0, 0.0),
        ]), Color(ic.r, ic.g, ic.b, 0.92))
    elif kind == "pact_iron":
        draw_rect(Rect2(sym.x - 8.0, sym.y - 6.0, 16.0, 8.0), Color(ic.r, ic.g, ic.b, 0.92))
        draw_rect(Rect2(sym.x - 5.0, sym.y + 3.0, 10.0, 4.0), Color(ic.r, ic.g, ic.b, 0.70))
    else:
        for i in 3:
            var off: float = -5.0 + 5.0 * float(i)
            draw_arc(sym + Vector2(0, off), 9.0, -2.4, -0.7, 12,
                    Color(ic.r, ic.g, ic.b, 0.55 + 0.35 * pulse), 2.0, true)

    if font != null:
        var pname := str(pd.get("name", "契约"))
        # v23 打磨：碑名降到 16 与祭坛货位对齐，两行代价/收益从 11 提到 12 并拉开行距，
        # 之前 11px 两行挤在 17px 的行高里，远看就是一团红字
        draw_string(font, Vector2(pos.x - 70, pos.y + 52), pname,
                HORIZONTAL_ALIGNMENT_CENTER, 140, 16, Color(0.94, 0.92, 1.0))
        # 代价与收益各占一行，碑距只有 190px，合成一行会互相压字
        draw_string(font, Vector2(pos.x - 92, pos.y + 74), str(pd.get("cost", "")),
                HORIZONTAL_ALIGNMENT_CENTER, 184, 12, Color(0.96, 0.56, 0.50, 0.92))
        draw_string(font, Vector2(pos.x - 92, pos.y + 94), str(pd.get("gain", "")),
                HORIZONTAL_ALIGNMENT_CENTER, 184, 12, Color(ic.r, ic.g, ic.b, 0.95))


## v13 休息房：一口冒着光的泉水，踩上去会想按 E
func _draw_spring(pos: Vector2) -> void:
    var pulse: float = 0.5 + 0.5 * sin(t * 2.2)
    draw_circle(pos + Vector2(0, 16), 64.0, Color(0, 0, 0, 0.28))
    draw_circle(pos + Vector2(0, 8), 54.0, Color(0.10, 0.22, 0.28))
    draw_circle(pos + Vector2(0, 8), 46.0, Color(0.16, 0.44, 0.54))
    draw_circle(pos + Vector2(0, 6), 38.0, Color(0.34, 0.78, 0.86, 0.45 + 0.15 * pulse))
    for i in 3:
        var rr: float = 12.0 + float(i) * 11.0 + fmod(t * 10.0, 9.0)
        draw_arc(pos + Vector2(0, 8), rr, 0.0, TAU, 32,
                Color(0.72, 1.0, 0.94, 0.28 - float(i) * 0.06), 1.5, true)
    # 中央光柱：一眼能从门里看到“这里能回血”
    draw_rect(Rect2(pos.x - 11.0, pos.y - 66.0, 22.0, 72.0),
            Color(0.50, 1.0, 0.82, 0.08 + 0.05 * pulse))
    draw_circle(pos + Vector2(0, -4), 5.0, Color(1, 1, 1, 0.75))
    if font != null:
        draw_string(font, Vector2(pos.x - 90, pos.y + 84), "恢复泉水",
                HORIZONTAL_ALIGNMENT_CENTER, 180, 16, Color(0.68, 1.0, 0.86))
        draw_string(font, Vector2(pos.x - 110, pos.y + 104), "生命 +30%　能量 / 体力回满",
                HORIZONTAL_ALIGNMENT_CENTER, 220, 12, Color(0.52, 0.82, 0.74))


func _draw_chest(pos: Vector2) -> void:
    var bob: float = sin(t * 2.2) * 3.0
    var p := pos + Vector2(0, bob)
    draw_circle(p, 42.0, Color(1.0, 0.82, 0.32, 0.10))
    if not GameArt.blit_rect(self, "chest", p, Vector2(64, 56)):
        draw_rect(Rect2(p.x - 26, p.y - 18, 52, 36), Color(0.55, 0.38, 0.16))
        draw_rect(Rect2(p.x - 26, p.y - 18, 52, 12), Color(0.75, 0.55, 0.24))
        draw_rect(Rect2(p.x - 6, p.y - 6, 12, 14), Color(1.0, 0.85, 0.35))
    if font != null:
        draw_string(font, p + Vector2(-60, -36), "宝箱", HORIZONTAL_ALIGNMENT_CENTER, 120, 16,
                Color(1.0, 0.90, 0.55))


func _draw_altar_offer(pos: Vector2, kind: String) -> void:
    var is_blood := kind == "altar_blood"
    var is_forge := kind == "altar_forge"
    var ic := Color(1.0, 0.36, 0.42) if is_blood else (Color(0.62, 0.90, 1.0) if is_forge else Color(1.0, 0.84, 0.36))
    var bob: float = sin(t * 2.6 + (0.0 if is_blood else (3.4 if is_forge else 1.7))) * 3.0
    var ip := pos + Vector2(0, -6 + bob)

    draw_circle(ip, 26.0, Color(ic.r, ic.g, ic.b, 0.13))
    var pts := PackedVector2Array([
        ip + Vector2(0.0, -16.0), ip + Vector2(16.0, 0.0),
        ip + Vector2(0.0, 16.0), ip + Vector2(-16.0, 0.0),
    ])
    # 菱形徽记
    draw_colored_polygon(pts, ic)
    draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]),
            Color(1, 1, 1, 0.80), 2.0, true)

    if is_blood:
        # 一滴血
        draw_circle(ip + Vector2(0, 2), 4.6, Color(0.20, 0.03, 0.06, 0.92))
        draw_colored_polygon(PackedVector2Array([ip + Vector2(-3.6, 0.0), ip + Vector2(0, -7.5),
                ip + Vector2(3.6, 0.0)]), Color(0.20, 0.03, 0.06, 0.92))
    elif is_forge:
        # 一簇火（淬炼）
        draw_colored_polygon(PackedVector2Array([ip + Vector2(-6.0, 5.0), ip + Vector2(6.0, 5.0),
                ip + Vector2(0.0, -9.0)]), Color(0.10, 0.22, 0.34, 0.95))
        draw_colored_polygon(PackedVector2Array([ip + Vector2(-3.2, 5.0), ip + Vector2(3.2, 5.0),
                ip + Vector2(0.0, -4.0)]), Color(0.92, 0.98, 1.0, 0.92))
    else:
        # 一颗星
        var sp := PackedVector2Array()
        for i in 10:
            var a := -PI * 0.5 + TAU * float(i) / 10.0
            var rr := 7.0 if i % 2 == 0 else 3.0
            sp.append(ip + Vector2(cos(a), sin(a)) * rr)
        draw_colored_polygon(sp, Color(0.30, 0.20, 0.04, 0.92))

    if font != null:
        var title := "血祭" if is_blood else ("武器淬炼" if is_forge else "祭坛馈赠")
        draw_string(font, Vector2(pos.x - 80, pos.y + 52), title,
                HORIZONTAL_ALIGNMENT_CENTER, 160, 16, Color(0.94, 0.92, 1.0))
        var sub := "生命上限 -25%　伤害 +18%" if is_blood else (
            "90 金币　附元素 + 12% 伤害" if is_forge else "75 金币　随机强化")
        var can: bool = is_blood or game.gold >= (90 if is_forge else 75)
        var sc := Color(0.80, 0.72, 0.74) if can else Color(0.62, 0.40, 0.42)
        draw_string(font, Vector2(pos.x - 100, pos.y + 72), sub,
                HORIZONTAL_ALIGNMENT_CENTER, 200, 12, sc)


func _draw_shop_slot(pos: Vector2, item: Dictionary) -> void:
    var ic := Color(0.5, 0.9, 1.0)
    var label := "治疗"
    var price := int(item.get("price", 0))
    var kind := str(item["kind"])
    var wid := ""
    var can_afford: bool = game.gold >= price
    if kind == "weapon":
        wid = str(item.get("weapon_id", "pistol"))
        var w: Dictionary = GameData.WEAPONS.get(wid, {})
        ic = GameData.rarity_color(str(w.get("rarity", "common")))
        label = str(w.get("name", "?"))
    elif kind == "heal":
        ic = Color(0.95, 0.35, 0.40)
    elif kind == "reroll":
        ic = Color(0.55, 0.85, 0.72)
        label = "刷新货架"
    else:
        ic = GameConfig.C_ENERGY
        label = "能量"

    # 台座：优先用像素贴图，缺图就退回两个矩形
    draw_circle(pos + Vector2(0, 34), 30.0, Color(0, 0, 0, 0.26))
    if not GameArt.blit_rect(self, "pedestal", pos + Vector2(0, 28), Vector2(80, 20)):
        draw_rect(Rect2(pos.x - 34, pos.y + 14, 68, 10), Color(0.18, 0.20, 0.26))
        draw_rect(Rect2(pos.x - 34, pos.y + 14, 68, 3), Color(0.35, 0.38, 0.47))
    else:
        draw_rect(Rect2(pos.x - 40.0, pos.y + 18.0, 80.0, 2.0), Color(0.62, 0.70, 0.86, 0.55))

    var bob2: float = sin(t * 2.4) * 4.0
    var ip := pos + Vector2(0, -14 + bob2)
    draw_circle(ip, 30.0, Color(ic.r, ic.g, ic.b, 0.12))

    if kind == "weapon" and GameArt.blit_rect(self, "weapon_" + wid, ip, Vector2(64, 32)):
        # 武器皮肤直接上台：看形状就知道是哪把枪
        draw_arc(ip, 31.0, 0.0, TAU, 32, Color(ic.r, ic.g, ic.b, 0.55), 1.5, true)
    else:
        var pts := PackedVector2Array([
            ip + Vector2(0.0, -15.0), ip + Vector2(15.0, 0.0),
            ip + Vector2(0.0, 15.0), ip + Vector2(-15.0, 0.0),
        ])
        draw_colored_polygon(pts, ic)
        draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]),
                Color(1, 1, 1, 0.75), 2.0, true)

        if kind == "weapon":
            draw_rect(Rect2(ip.x - 8.0, ip.y - 2.5, 13.0, 5.0), Color(0.08, 0.10, 0.14, 0.92))
            draw_rect(Rect2(ip.x - 1.0, ip.y + 2.0, 4.0, 6.0), Color(0.08, 0.10, 0.14, 0.92))
        elif kind == "reroll":
            draw_arc(ip, 7.0, -PI * 0.85, PI * 0.65, 20, Color(0.08, 0.10, 0.14, 0.92), 2.6, true)
            draw_circle(ip + Vector2(6.4, -6.2), 2.6, Color(0.08, 0.10, 0.14, 0.92))
        else:
            draw_rect(Rect2(ip.x - 2.5, ip.y - 7.0, 5.0, 14.0), Color(1, 1, 1, 0.92))
            draw_rect(Rect2(ip.x - 7.0, ip.y - 2.5, 14.0, 5.0), Color(1, 1, 1, 0.92))

    if font != null:
        draw_string(font, Vector2(pos.x - 70, pos.y + 46), label,
                HORIZONTAL_ALIGNMENT_CENTER, 140, 15, Color(0.90, 0.93, 1.0))
        var pc := GameConfig.C_GOLD if can_afford else Color(0.75, 0.45, 0.45)
        draw_string(font, Vector2(pos.x - 70, pos.y + 66), "%d 金币" % price,
                HORIZONTAL_ALIGNMENT_CENTER, 140, 14, pc)


func _draw_portal(r: Rect2, data: Dictionary) -> void:
    if not data["cleared"] or data["type"] != "boss":
        return
    var c: Vector2 = r.get_center()
    var pulse: float = 0.5 + 0.5 * sin(t * 3.0)
    var g := GameConfig.C_PORTAL
    g.a = 0.14 + 0.12 * pulse
    draw_circle(c, 62.0 + pulse * 8.0, g)
    if not GameArt.blit(self, "portal", c, 124.0, Color(1, 1, 1, 0.95), t * 0.6):
        draw_arc(c, 44.0, 0.0, TAU, 40, GameConfig.C_PORTAL, 4.0, true)
        draw_arc(c, 30.0, t, t + PI * 1.2, 26, Color(1, 1, 1, 0.65), 3.0, true)
        draw_circle(c, 8.0, Color(1, 1, 1, 0.9))
    if font != null:
        draw_string(font, Vector2(c.x - 90, c.y + 96), "进入下一层", HORIZONTAL_ALIGNMENT_CENTER, 180, 18,
                Color(0.75, 0.95, 1.0))


## 环境浮尘：房间不再是一张静止的图
func _draw_motes() -> void:
    for m in motes:
        var a: float = 0.10 + 0.10 * (0.5 + 0.5 * sin(t * 1.6 + float(m["phase"])))
        draw_circle(m["pos"], float(m["size"]), Color(0.72, 0.82, 1.0, a))
