extends Node2D
## v17：元素地板。油污 / 水洼 / 冰面 / 毒沼。
## 踩上去改变移速，特定元素弹打进来会改造它——油被火点燃成火海、水被电导出电弧、水被冻成冰面。
## 和地刺一样，它不代表任何阵营：对玩家和敌人同时生效。

var game = null
var kind := "oil"
var radius := 76.0
var t := 0.0
var tick := 0.0
var scan := 0.0
var burning := 0.0       # 油污被点燃的剩余时间
var charged := 0.0       # 水洼被电导的剩余时间
var frozen := 0.0        # 水洼被冻成冰面的剩余时间
var blobs: Array = []

const KIND_COLOR := {
    "oil": Color(0.32, 0.26, 0.17),
    "water": Color(0.18, 0.38, 0.56),
    "ice": Color(0.58, 0.82, 0.95),
    "bog": Color(0.28, 0.40, 0.17),
}


func setup(p_kind: String, p_radius: float, p_phase: float, p_state := "") -> void:
    kind = p_kind
    radius = p_radius
    t = p_phase
    # v22：首领场地要的是“常驻”形态——熔岩池一直烧、导电水面一直带电，
    # 不靠玩家拿元素弹去改造它
    if p_state == "fire":
        burning = 9999.0
    elif p_state == "charged":
        charged = 9999.0
    # 用几个偏移圆拼出不规则的水洼轮廓，避免全是正圆
    for i in 6:
        var ang := randf() * TAU
        var d := randf_range(0.18, 0.52) * radius
        blobs.append({"p": Vector2(cos(ang), sin(ang)) * d, "r": radius * randf_range(0.36, 0.60)})


## v29：首领进二阶段时，脚下的池子跟着涨一圈——能站的地方更少，
## 压力从“躲弹幕”转到“脚下没位置”。blobs 是按旧半径撒的，一起缩放过
func expand(factor: float) -> void:
    if radius >= 132.0:
        return
    var grow: float = clampf(factor, 1.0, 1.25)
    radius = minf(radius * grow, 132.0)
    for bl in blobs:
        bl["p"] = Vector2(bl["p"]) * grow
        bl["r"] = float(bl["r"]) * grow
    queue_redraw()


## 被元素改造之后的实际形态
func form() -> String:
    if burning > 0.0:
        return "fire"
    if frozen > 0.0:
        return "ice"
    return kind


func _process(delta: float) -> void:
    t += delta
    if game == null or game.state != "playing":
        queue_redraw()
        return
    burning = maxf(0.0, burning - delta)
    charged = maxf(0.0, charged - delta)
    frozen = maxf(0.0, frozen - delta)
    scan -= delta
    if scan <= 0.0:
        scan = 0.18
        # v23 打磨：常驻形态（首领场地）状态已经定死，不会被子弹改，
        # 就不必每 0.18s 把全场子弹扫一遍——三首领房弹幕最密，这一遍纯属白跑
        if burning < 9000.0 and charged < 9000.0:
            _scan_bullets()
    tick -= delta
    if tick <= 0.0:
        tick = 0.36
        _tick_zone()
    _drag()
    queue_redraw()


## 玩家踩在上面时的移速：油污/水洼/毒沼拖慢，冰面反而滑得更快
func _drag() -> void:
    var p = game.player
    if p == null or not is_instance_valid(p):
        return
    if p.global_position.distance_to(global_position) > radius + 6.0:
        return
    match form():
        "oil":
            p.zone_speed(0.78)
        "water":
            p.zone_speed(0.86)
        "ice":
            p.zone_speed(1.20)
        "bog":
            p.zone_speed(0.70)


## 周期性伤害：火海 > 导电 > 毒沼，冰面不掉血
func _tick_zone() -> void:
    if charged > 0.0:
        _damage_area(9.0, 4.0, Color(0.62, 0.92, 1.0))
    elif burning > 0.0:
        _damage_area(11.0, 6.0, Color(1.0, 0.58, 0.22))
    elif kind == "bog":
        _damage_area(5.0, 3.0, Color(0.60, 0.96, 0.42))


func _damage_area(edmg: float, pdmg: float, col: Color) -> void:
    for e in get_tree().get_nodes_in_group("enemy"):
        if not is_instance_valid(e):
            continue
        # 首领免疫地形：否则一口熔岩池就能把 boss 自己泡熟，地形压力该落在玩家身上
        if e.is_in_group("boss"):
            continue
        if e.position.distance_to(global_position) > radius + float(e.get("radius")):
            continue
        e.take_damage(edmg, (e.position - global_position).normalized())
        game.fx.spark(e.position, col, 3, 120.0)
    var p = game.player
    if p != null and is_instance_valid(p) and p.global_position.distance_to(global_position) < radius + 8.0:
        p.take_damage(pdmg, (p.global_position - global_position).normalized())


## 玩家子弹穿过地板时改造它
func _scan_bullets() -> void:
    for b in get_tree().get_nodes_in_group("bullet"):
        if not is_instance_valid(b):
            continue
        if not bool(b.from_player):
            continue
        if b.global_position.distance_to(global_position) > radius:
            continue
        var el := str(b.element)
        if el == "fire" and kind == "oil" and burning <= 0.0:
            burning = 3.4
            game.fx.ring(global_position, Color(1.0, 0.58, 0.22), radius, 0.40)
            game.fx.burst(global_position, Color(1.0, 0.62, 0.24), 12, 160.0, 3.0)
            game.play_sfx("explode")
        elif el == "shock" and kind == "water" and charged <= 0.0:
            charged = 2.4
            game.fx.ring(global_position, Color(0.58, 0.92, 1.0), radius, 0.40)
            game.fx.spark(global_position, Color(0.75, 0.95, 1.0), 8, 190.0)
            game.play_sfx("hit")
        elif el == "ice" and kind == "water" and frozen <= 0.0:
            frozen = 5.0
            game.fx.ring(global_position, Color(0.78, 0.94, 1.0), radius, 0.40)
            game.play_sfx("hit")


func _draw() -> void:
    var f := form()
    var c: Color = KIND_COLOR.get(f, Color(0.35, 0.35, 0.35))
    if f == "fire":
        c = Color(1.0, 0.52, 0.18)
    var pulse := 0.5 + 0.5 * sin(t * 2.4)
    var alpha := 0.26 + 0.07 * pulse

    for bl in blobs:
        var bp: Vector2 = bl["p"]
        var br: float = bl["r"]
        draw_circle(bp, br, Color(c.r, c.g, c.b, alpha))
    draw_circle(Vector2.ZERO, radius * 0.42, Color(c.r, c.g, c.b, alpha * 0.55))
    draw_arc(Vector2.ZERO, radius, 0.0, TAU, 40, Color(c.r, c.g, c.b, alpha * 1.8), 1.6, true)

    match f:
        "oil":
            # 油膜反光：两道缓慢游动的紫绿高光
            for i in 3:
                var a := t * 0.5 + TAU * float(i) / 3.0
                var q := Vector2(cos(a), sin(a)) * radius * 0.46
                draw_circle(q, radius * 0.16, Color(0.45, 0.62, 0.42, 0.20 + 0.10 * sin(t * 2.0 + float(i))))
        "water":
            for i in 4:
                var a := t * 0.7 + TAU * float(i) / 4.0
                draw_arc(Vector2.ZERO, radius * (0.30 + 0.18 * float(i)) / 2.2,
                        a, a + 0.9, 12, Color(0.75, 0.92, 1.0, 0.20), 2.0, true)
        "ice":
            for i in 5:
                var a := t * 0.3 + TAU * float(i) / 5.0
                var s := Vector2(cos(a), sin(a)) * radius * 0.55
                draw_line(s, s + Vector2(cos(a + 1.2), sin(a + 1.2)) * radius * 0.22,
                        Color(0.95, 0.99, 1.0, 0.35), 1.4, true)
        "bog":
            for i in 5:
                var a := t * 0.9 + TAU * float(i) / 5.0
                var bub := Vector2(cos(a), sin(a)) * radius * (0.25 + 0.30 * absf(sin(t + float(i))))
                draw_circle(bub, 2.4, Color(0.62, 0.98, 0.44, 0.40))

    if burning > 0.0:
        var fire_a := clampf(burning / 3.4, 0.0, 1.0)
        draw_circle(Vector2.ZERO, radius * 1.02, Color(1.0, 0.42, 0.10, 0.16 * fire_a))
        draw_circle(Vector2.ZERO, radius * 0.72, Color(1.0, 0.62, 0.16, 0.22 * fire_a))
        for i in 12:
            var a := t * 1.4 + TAU * float(i) / 12.0 + randf_range(-0.10, 0.10)
            var base := Vector2(cos(a), sin(a)) * radius * (0.24 + 0.56 * absf(sin(float(i) * 1.7)))
            var h := 18.0 + 16.0 * absf(sin(t * 4.0 + float(i) * 1.3))
            draw_colored_polygon(PackedVector2Array([
                base + Vector2(-6, 0), base + Vector2(6, 0), base + Vector2(0, -h)]),
                Color(1.0, 0.58 + 0.22 * sin(t * 3.0 + float(i)), 0.18, 0.70 * fire_a))
            draw_colored_polygon(PackedVector2Array([
                base + Vector2(-3, 0), base + Vector2(3, 0), base + Vector2(0, -h * 0.55)]),
                Color(1.0, 0.90, 0.55, 0.80 * fire_a))
    if charged > 0.0:
        var ca := clampf(charged / 2.4, 0.0, 1.0)
        # 常驻导电水面（首领场地）要一眼看出“这片水带电”，光靠一圈细弧不够
        draw_circle(Vector2.ZERO, radius * 0.94, Color(0.46, 0.86, 1.0, 0.11 * ca))
        draw_arc(Vector2.ZERO, radius * 0.9, 0.0, TAU, 36,
                Color(0.62, 0.94, 1.0, 0.42 * ca + 0.28 * absf(sin(t * 9.0))), 3.0, true)
        for i in 5:
            var a := randf() * TAU
            var from := Vector2(cos(a), sin(a)) * radius * randf_range(0.3, 0.62)
            draw_line(from, from + Vector2(randf_range(-18, 18), randf_range(-18, 18)),
                    Color(0.88, 0.98, 1.0, 0.72 * ca), 2.0, true)
