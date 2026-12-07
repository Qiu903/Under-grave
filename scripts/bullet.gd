extends Area2D
## 子弹：玩家与敌人共用。
## behavior 决定飞行方式：normal / bounce / chain / homing / explode / flame

var dir := Vector2.RIGHT
var speed := 700.0
var damage := 10.0
var color := Color.WHITE
var radius := 4.0
var from_player := true
var pierce := 0
var behavior := "normal"
var life := 1.4
var crit := false
var chain_left := 0
var game = null
var src = null

var element := ""
var elem: Dictionary = {}
var blast := 100.0
var max_life := 1.4
var bounces := 0
var dead := false
var trail: Array = []
var wid := ""
var age := 0.0


func _ready() -> void:
    add_to_group("bullet")
    body_entered.connect(_on_body_entered)


func setup(d: Vector2, s: Dictionary, dmg: float, fp: bool, g, p_crit := false, p_chain := 0) -> void:
    dir = d
    speed = float(s.get("speed", 700.0))
    radius = float(s.get("radius", 4.0))
    color = s.get("color", Color.WHITE)
    pierce = int(s.get("pierce", 0))
    behavior = str(s.get("behavior", "normal"))
    life = float(s.get("life", 1.4))
    max_life = life
    damage = dmg
    from_player = fp
    crit = p_crit
    chain_left = p_chain
    game = g
    element = str(s.get("element", ""))
    wid = str(s.get("wid", ""))
    elem = s
    blast = float(s.get("blast", 100.0))
    if blast <= 0.0:
        blast = 100.0

    # 场景里的 SubResource 在实例间共享，改半径必须换新实例
    var shape := CircleShape2D.new()
    shape.radius = radius
    $CollisionShape2D.shape = shape

    collision_layer = 0
    if fp:
        collision_mask = GameConfig.LAYER_ENEMY | GameConfig.LAYER_WALL
    else:
        collision_mask = GameConfig.LAYER_PLAYER | GameConfig.LAYER_WALL


func _physics_process(delta: float) -> void:
    if dead:
        return
    if game != null and game.state != "playing":
        return

    age += delta

    if behavior == "homing":
        if from_player:
            _steer_homing(delta)
        else:
            _steer_player(delta)

    if behavior == "wave":
        # 波动炮：沿垂直方向来回摆，形成蛇形弹道
        var el: float = max_life - life
        var perp := dir.orthogonal() * sin(el * 15.0) * 190.0
        position += (dir * speed + perp) * delta
    else:
        position += dir * speed * delta

    trail.append(position)
    var tmax := 8
    if wid in ["laser", "sniper", "railgun"]:
        tmax = 13
    elif wid in ["rocket", "lava", "meteor"]:
        tmax = 10
    elif wid in ["smg", "gatling", "nailgun", "plasma"]:
        tmax = 6
    while trail.size() > tmax:
        trail.pop_front()

    life -= delta
    if life <= 0.0:
        if behavior == "explode":
            _explode()
        _vanish()
        return

    if not GameConfig.ROOM_RECT.grow(90.0).has_point(position):
        if behavior == "bounce":
            _bounce()
        else:
            _vanish()


func _steer_homing(delta: float) -> void:
    var best = null
    var best_dist := 520.0
    for e in get_tree().get_nodes_in_group("enemy"):
        if not is_instance_valid(e):
            continue
        var d: float = position.distance_to(e.position)
        if d < best_dist:
            best_dist = d
            best = e
    if best == null:
        return
    var want: Vector2 = (best.position - position).normalized()
    var cur := dir.angle()
    var target := want.angle()
    var diff := wrapf(target - cur, -PI, PI)
    var step := clampf(diff, -5.0 * delta, 5.0 * delta)
    dir = Vector2(cos(cur + step), sin(cur + step))


## 敌方追踪弹：转向比玩家的追踪弹慢得多，给玩家留出甩开的余地
func _steer_player(delta: float) -> void:
    if game == null or game.player == null:
        return
    var want: Vector2 = (game.player.position - position).normalized()
    var cur := dir.angle()
    var diff := wrapf(want.angle() - cur, -PI, PI)
    var step := clampf(diff, -2.2 * delta, 2.2 * delta)
    dir = Vector2(cos(cur + step), sin(cur + step))


func _bounce() -> void:
    bounces += 1
    var r: Rect2 = GameConfig.ROOM_RECT
    if position.x < r.position.x or position.x > r.end.x:
        dir.x = -dir.x
    if position.y < r.position.y or position.y > r.end.y:
        dir.y = -dir.y
    position.x = clampf(position.x, r.position.x + 2.0, r.end.x - 2.0)
    position.y = clampf(position.y, r.position.y + 2.0, r.end.y - 2.0)
    if bounces > 4:
        _vanish()
    else:
        game.fx.burst(position, color, 3, 90.0, 1.4)


func _on_body_entered(body: Node) -> void:
    if dead:
        return

    if from_player:
        if body.is_in_group("enemy"):
            _hit_enemy(body)
        elif body.is_in_group("barrel"):
            body.hit(damage)
            _vanish()
        elif body.is_in_group("wall"):
            if behavior == "bounce":
                _bounce()
            else:
                if game != null:
                    game.fx.hit_wall(global_position, color, wid, dir)
                _vanish()
    else:
        if body.is_in_group("player"):
            body.take_damage(damage, dir)
            game.fx.burst(global_position, color, 5, 140.0, 1.8)
            _vanish()
        elif body.is_in_group("barrel"):
            body.hit(damage)
            _vanish()
        elif body.is_in_group("wall"):
            if game != null:
                game.fx.hit_wall(global_position, color, wid, dir)
            _vanish()


func _hit_enemy(e: Node) -> void:
    e.take_damage(damage, dir)
    if game != null:
        game.fx.hit(global_position, color, element, wid, dir, crit)
        var tc := Color(1, 1, 1)
        if element != "":
            tc = GameArt.element_color(element)
        game.fx.text(global_position, damage, crit, tc)
        game.play_sfx("hit")
        if crit:
            game.shake(2.0)
            if game.player != null:
                game.player.on_crit_hit()

    # 元素：命中就挂状态（燃烧 / 冰冻 / 中毒 / 感电）
    if from_player and element != "" and is_instance_valid(e):
        e.apply_element(element, damage, elem)

    # 感电：非连锁武器也有概率向最近目标跳一道电弧
    if from_player and element == "shock" and chain_left <= 0 and randf() < 0.38:
        _zap(e)

    if behavior == "explode":
        _explode()
        return

    # 裂变枪：命中瞬间炸成三片
    if behavior == "split" and from_player:
        for i in 3:
            var a: float = dir.angle() + (float(i) - 1.0) * 0.42
            var s2 := {
                "speed": speed * 0.85, "radius": radius * 0.8, "color": color,
                "pierce": 0, "behavior": "normal", "life": 0.55,
            }
            if game != null:
                game.spawn_bullet(global_position, Vector2(cos(a), sin(a)), s2, true, damage * 0.55)
        _vanish()
        return

    if behavior == "chain" and chain_left > 0:
        _chain()
        return

    _consume()


func _chain() -> void:
    var best = null
    var best_dist := 280.0
    for e in get_tree().get_nodes_in_group("enemy"):
        if not is_instance_valid(e) or e == null:
            continue
        var d: float = position.distance_to(e.position)
        if d < best_dist and d > 6.0:
            best_dist = d
            best = e
    if best == null:
        _consume()
        return
    var nd: Vector2 = (best.position - position).normalized()
    var sd := float(elem.get("shock_dmg", 1.0))
    var s := {
        "speed": speed, "radius": radius * 0.9, "color": color,
        "pierce": pierce, "behavior": "chain", "life": life,
        "element": element, "shock_dmg": sd, "blast": 0.0,
    }
    game.spawn_bullet(position, nd, s, true, damage * 0.7 * sd, crit, chain_left - 1)
    game.fx.bolt(position, best.position, color, 2.2)
    game.fx.burst(position, color, 4, 120.0, 1.5)
    _consume()


## 感电的短跳：直接对最近目标结算一次伤害，并画一道闪电
func _zap(src_e) -> void:
    var best = null
    var best_dist := 240.0
    for e in get_tree().get_nodes_in_group("enemy"):
        if not is_instance_valid(e) or e == src_e:
            continue
        var d: float = position.distance_to(e.position)
        if d < best_dist:
            best_dist = d
            best = e
    if best == null:
        return
    var sd := float(elem.get("shock_dmg", 1.0))
    best.take_damage(damage * 0.45 * sd, (best.position - position).normalized())
    if game != null:
        game.fx.bolt(position, best.position, Color(0.78, 0.92, 1.0), 1.8)
        game.fx.spark(best.position, Color(0.82, 0.95, 1.0), 4, 170.0)


func _explode() -> void:
    if dead:
        return
    var r := blast
    game.fx.ring(position, Color(1.0, 0.65, 0.30), r, 0.4)
    game.fx.burst(position, Color(1.0, 0.7, 0.3), 20, 320.0, 3.5)
    game.fx.smoke(position, 4, Color(0.45, 0.35, 0.32))
    game.shake(9.0)
    game.hitstop(0.04)
    game.play_sfx("explode")
    for e in get_tree().get_nodes_in_group("enemy"):
        if not is_instance_valid(e):
            continue
        if position.distance_to(e.position) < r:
            e.take_damage(damage * 0.8, (e.position - position).normalized())
            if from_player and element == "fire" and is_instance_valid(e):
                e.apply_element("fire", damage * 0.6, elem)
    for b in get_tree().get_nodes_in_group("barrel"):
        if is_instance_valid(b) and position.distance_to(b.position) < r:
            b.hit(damage)
    _vanish()


func _consume() -> void:
    if pierce > 0:
        pierce -= 1
        return
    _vanish()


func _vanish() -> void:
    dead = true
    queue_free()


func _draw() -> void:
    # 火焰喷射不是弹丸，是一团往前滚的火
    if behavior == "flame":
        var p := clampf(life / maxf(0.01, max_life), 0.0, 1.0)
        var flick := 0.85 + 0.15 * sin(age * 34.0)
        var c1 := color
        c1.a = 0.20 + 0.28 * p
        var c2 := Color(1.0, 0.62, 0.16, 0.55 + 0.30 * p)
        var c3 := Color(1.0, 0.92, 0.62, 0.70 + 0.25 * p)
        draw_circle(Vector2.ZERO, radius * (0.7 + 1.0 * p) * flick, c1)
        draw_circle(Vector2(-radius * 0.3, 0), radius * (0.45 + 0.7 * p), c2)
        draw_circle(Vector2(-radius * 0.5, 0), radius * (0.22 + 0.38 * p), c3)
        return

    _draw_trail()
    _draw_glow()

    draw_set_transform(Vector2.ZERO, dir.angle(), Vector2.ONE)

    match wid:
        "pistol", "rifle", "hmg", "dualpistol":
            # 常规枪：短亮 tracer
            draw_line(Vector2(-radius * 4.6, 0), Vector2(radius * 1.6, 0),
                    Color(color.r, color.g, color.b, 0.60), radius * 1.5, true)
            draw_line(Vector2(-radius * 2.6, 0), Vector2(radius * 1.2, 0),
                    Color(1, 1, 1, 0.92), radius * 0.75, true)
            draw_circle(Vector2(radius * 0.9, 0), radius * 0.55, Color(1, 1, 1, 0.95))
        "smg", "gatling", "nailgun":
            # 高速小弹：短、细、尖
            draw_polygon(PackedVector2Array([
                Vector2(radius * 2.4, 0), Vector2(-radius * 1.2, -radius * 0.8),
                Vector2(-radius * 2.0, 0), Vector2(-radius * 1.2, radius * 0.8)
            ]), PackedColorArray([Color(1, 1, 1, 0.95), color, color, color]))
            draw_line(Vector2(-radius * 2.2, 0), Vector2(radius * 1.2, 0),
                    Color(color.r, color.g, color.b, 0.45), radius * 1.2, true)
        "shotgun":
            # 霰弹：小铅丸 + 火药尾
            draw_circle(Vector2.ZERO, radius, Color(0.24, 0.22, 0.20))
            draw_circle(Vector2(-radius * 0.2, -radius * 0.2), radius * 0.55, Color(0.72, 0.68, 0.60))
            draw_line(Vector2(-radius * 2.4, 0), Vector2(-radius * 0.6, 0),
                    Color(1.0, 0.76, 0.34, 0.55), radius * 1.4, true)
        "laser":
            # 激光：细长光束，前白后青
            draw_line(Vector2(-radius * 9.0, 0), Vector2(radius * 3.0, 0),
                    Color(color.r, color.g, color.b, 0.36), radius * 2.2, true)
            draw_line(Vector2(-radius * 7.0, 0), Vector2(radius * 2.6, 0),
                    Color(color.r, color.g, color.b, 0.85), radius * 1.1, true)
            draw_line(Vector2(-radius * 5.0, 0), Vector2(radius * 2.2, 0),
                    Color(1, 1, 1, 0.95), radius * 0.42, true)
            draw_polygon(PackedVector2Array([
                Vector2(radius * 3.1, 0), Vector2(radius * 1.2, -radius * 0.9),
                Vector2(radius * 1.6, 0), Vector2(radius * 1.2, radius * 0.9)
            ]), PackedColorArray([Color(1, 1, 1, 0.95), color, color, color]))
        "sniper":
            # 狙击：极长直线弹道
            draw_line(Vector2(-radius * 12.0, 0), Vector2(radius * 3.0, 0),
                    Color(color.r, color.g, color.b, 0.30), radius * 1.8, true)
            draw_line(Vector2(-radius * 8.0, 0), Vector2(radius * 2.6, 0),
                    Color(0.86, 0.94, 1.0, 0.88), radius * 0.55, true)
            draw_circle(Vector2(radius * 2.2, 0), radius * 0.5, Color(1, 1, 1, 0.98))
        "rocket":
            # 火箭：弹体 + 尾翼 + 尾焰
            draw_polygon(PackedVector2Array([
                Vector2(radius * 2.4, 0), Vector2(radius * 1.2, -radius * 0.7),
                Vector2(-radius * 1.8, -radius * 0.7), Vector2(-radius * 1.8, radius * 0.7),
                Vector2(radius * 1.2, radius * 0.7)
            ]), PackedColorArray([color, color, Color(0.24, 0.24, 0.22), Color(0.24, 0.24, 0.22), color]))
            draw_rect(Rect2(-radius * 1.8, -radius * 0.5, radius * 1.6, radius), Color(0.86, 0.84, 0.74))
            draw_polygon(PackedVector2Array([
                Vector2(-radius * 1.4, -radius * 0.7), Vector2(-radius * 3.0, -radius * 1.6),
                Vector2(-radius * 2.3, -radius * 0.4)
            ]), PackedColorArray([Color(0.68, 0.20, 0.16), Color(0.68, 0.20, 0.16), Color(0.68, 0.20, 0.16)]))
            draw_polygon(PackedVector2Array([
                Vector2(-radius * 1.4, radius * 0.7), Vector2(-radius * 3.0, radius * 1.6),
                Vector2(-radius * 2.3, radius * 0.4)
            ]), PackedColorArray([Color(0.68, 0.20, 0.16), Color(0.68, 0.20, 0.16), Color(0.68, 0.20, 0.16)]))
            draw_circle(Vector2(-radius * 2.5, 0), radius * 1.1, Color(1.0, 0.58, 0.18, 0.65))
            draw_circle(Vector2(-radius * 2.2, 0), radius * 0.55, Color(1.0, 0.94, 0.62, 0.95))
        "boomerang":
            # 回力镖：旋转的弯刃
            draw_set_transform(Vector2.ZERO, dir.angle() + age * 16.0, Vector2.ONE)
            draw_polygon(PackedVector2Array([
                Vector2(-radius * 2.4, radius * 1.0), Vector2(-radius * 2.4, -radius * 0.2),
                Vector2(0, -radius * 2.2), Vector2(radius * 2.2, -radius * 1.6),
                Vector2(radius * 0.8, -radius * 0.2), Vector2(0, radius * 0.2),
                Vector2(radius * 1.6, radius * 1.8), Vector2(-radius * 0.4, radius * 1.2)
            ]), PackedColorArray([color, color, color, color, Color(0.24, 0.16, 0.10), Color(0.24, 0.16, 0.10), Color(0.24, 0.16, 0.10), Color(0.24, 0.16, 0.10)]))
        "chain":
            # 链枪：拖着一串链环
            for i in 3:
                draw_arc(Vector2(-radius * (1.8 + i * 2.0), 0), radius * 0.8, 0, TAU, 10,
                        Color(0.86, 0.78, 0.52, 0.85 - i * 0.22), 1.4, true)
            draw_circle(Vector2.ZERO, radius, color)
            draw_circle(Vector2(-radius * 0.3, -radius * 0.4), radius * 0.42, Color(1, 1, 1, 0.9))
        "homing":
            # 追踪：眼球状能量弹 + 光环
            draw_circle(Vector2.ZERO, radius * 1.5, Color(color.r, color.g, color.b, 0.28))
            draw_circle(Vector2.ZERO, radius, color)
            draw_circle(Vector2(-radius * 0.25, -radius * 0.25), radius * 0.45, Color(1, 1, 1, 0.92))
            draw_arc(Vector2.ZERO, radius * 1.65, -0.6, 2.4, 14, Color(color.r, color.g, color.b, 0.85), 1.3, true)
            draw_arc(Vector2.ZERO, radius * 1.65, 2.6, 5.6, 14, Color(color.r, color.g, color.b, 0.55), 1.0, true)
        "crossbow":
            # 弩箭：箭杆 + 箭头 + 尾羽
            draw_line(Vector2(-radius * 3.2, 0), Vector2(radius * 2.4, 0), Color(0.56, 0.40, 0.24), radius * 0.55, true)
            draw_polygon(PackedVector2Array([
                Vector2(radius * 3.2, 0), Vector2(radius * 1.5, -radius * 0.8),
                Vector2(radius * 1.5, radius * 0.8)
            ]), PackedColorArray([Color(0.82, 0.90, 0.94), Color(0.82, 0.90, 0.94), Color(0.82, 0.90, 0.94)]))
            draw_polygon(PackedVector2Array([
                Vector2(-radius * 3.1, 0), Vector2(-radius * 1.6, -radius * 0.9),
                Vector2(-radius * 1.9, 0), Vector2(-radius * 1.6, radius * 0.9)
            ]), PackedColorArray([Color(0.86, 0.30, 0.26), Color(0.86, 0.30, 0.26), Color(0.86, 0.30, 0.26), Color(0.86, 0.30, 0.26)]))
        "frost":
            # 冰锥
            draw_polygon(PackedVector2Array([
                Vector2(radius * 2.8, 0), Vector2(0, -radius * 1.3),
                Vector2(-radius * 2.0, 0), Vector2(0, radius * 1.3)
            ]), PackedColorArray([Color(0.88, 0.98, 1.0), color, Color(0.24, 0.52, 0.78), color]))
            draw_line(Vector2(-radius * 1.6, 0), Vector2(radius * 1.8, 0), Color(1, 1, 1, 0.85), 1.0, true)
            draw_line(Vector2(0, -radius * 0.9), Vector2(0, radius * 0.9), Color(1, 1, 1, 0.55), 0.8, true)
        "wavegun":
            # 声波：一圈圈扩散的弧
            for i in 3:
                var rr: float = radius * (1.0 + i * 0.85)
                draw_arc(Vector2.ZERO, rr, -0.9, 0.9, 12,
                        Color(color.r, color.g, color.b, 0.75 - i * 0.20), 1.8, true)
            draw_circle(Vector2(-radius * 0.2, 0), radius * 0.6, Color(1, 1, 1, 0.85))
        "venom":
            # 毒液：水滴 + 气泡
            draw_circle(Vector2.ZERO, radius, color)
            draw_polygon(PackedVector2Array([
                Vector2(radius * 1.6, 0), Vector2(radius * 0.2, -radius * 0.8),
                Vector2(-radius * 0.2, 0), Vector2(radius * 0.2, radius * 0.8)
            ]), PackedColorArray([Color(0.72, 1.0, 0.50), color, color, color]))
            draw_circle(Vector2(-radius * 0.3, -radius * 0.3), radius * 0.38, Color(1, 1, 1, 0.75))
            draw_circle(Vector2(-radius * 1.3, radius * 0.5), radius * 0.22, Color(0.56, 0.94, 0.34, 0.7))
        "splitter":
            # 裂变：三棱碎片
            draw_polygon(PackedVector2Array([
                Vector2(radius * 2.2, 0), Vector2(-radius * 1.7, -radius * 1.0),
                Vector2(-radius * 0.8, 0), Vector2(-radius * 1.7, radius * 1.0)
            ]), PackedColorArray([Color(0.84, 1.0, 0.84), color, Color(0.20, 0.54, 0.32), color]))
        "pulsar":
            # 脉冲星：核心 + 呼吸环
            var pulse: float = 1.0 + 0.22 * sin(age * 18.0)
            draw_circle(Vector2.ZERO, radius * 2.0 * pulse, Color(color.r, color.g, color.b, 0.18))
            draw_circle(Vector2.ZERO, radius * pulse, color)
            draw_circle(Vector2.ZERO, radius * 0.48, Color(1, 1, 1, 0.95))
            draw_arc(Vector2.ZERO, radius * 2.1 * pulse, 0, TAU, 18,
                    Color(color.r, color.g, color.b, 0.55), 1.0, true)
        "tesla":
            # 电球 + 电弧
            draw_circle(Vector2.ZERO, radius * 1.2, Color(color.r, color.g, color.b, 0.35))
            draw_circle(Vector2.ZERO, radius * 0.85, Color(0.92, 0.98, 1.0))
            for i in 3:
                var a: float = age * 9.0 + TAU * i / 3.0
                var p0 := Vector2(cos(a), sin(a)) * radius * 0.7
                var p1 := Vector2(cos(a + 0.4), sin(a + 0.4)) * radius * 2.2
                var p2 := Vector2(cos(a + 0.1), sin(a + 0.1)) * radius * 1.4
                draw_polyline(PackedVector2Array([p0, p2, p1]), Color(0.72, 0.94, 1.0, 0.9), 1.2, true)
        "lava":
            # 熔岩块 + 火星
            draw_circle(Vector2.ZERO, radius * 1.25, Color(1.0, 0.42, 0.12, 0.25))
            draw_circle(Vector2.ZERO, radius, Color(0.30, 0.18, 0.14))
            draw_circle(Vector2(radius * 0.15, -radius * 0.1), radius * 0.55, Color(1.0, 0.46, 0.12, 0.9))
            draw_line(Vector2(-radius * 0.7, radius * 0.3), Vector2(radius * 0.4, -radius * 0.4),
                    Color(1.0, 0.86, 0.42, 0.9), 0.9, true)
            draw_circle(Vector2(-radius * 1.4, radius * 0.5), radius * 0.18, Color(1.0, 0.72, 0.26, 0.75))
        "prism":
            # 棱镜：四色菱形
            draw_polygon(PackedVector2Array([
                Vector2(radius * 2.0, 0), Vector2(0, -radius * 1.2),
                Vector2(-radius * 2.0, 0), Vector2(0, radius * 1.2)
            ]), PackedColorArray([Color(1.0, 0.66, 0.72), Color(0.62, 1.0, 0.86), Color(0.66, 0.72, 1.0), Color(1.0, 0.92, 0.58)]))
            draw_circle(Vector2.ZERO, radius * 0.34, Color(1, 1, 1, 0.95))
        "revolver":
            # 重型左轮：黄铜大弹 + 粗亮弹道
            draw_line(Vector2(-radius * 4.8, 0), Vector2(radius * 1.8, 0),
                    Color(color.r, color.g, color.b, 0.55), radius * 1.8, true)
            draw_line(Vector2(-radius * 2.8, 0), Vector2(radius * 1.4, 0),
                    Color(1, 1, 1, 0.9), radius * 0.7, true)
            draw_polygon(PackedVector2Array([
                Vector2(radius * 2.2, 0), Vector2(radius * 0.8, -radius * 0.7),
                Vector2(-radius * 1.6, -radius * 0.7), Vector2(-radius * 1.6, radius * 0.7),
                Vector2(radius * 0.8, radius * 0.7)
            ]), PackedColorArray([Color(1.0, 0.86, 0.42), color, Color(0.36, 0.26, 0.14), Color(0.36, 0.26, 0.14), color]))
            draw_circle(Vector2(radius * 0.8, -radius * 0.2), radius * 0.28, Color(1, 1, 1, 0.9))
        "bow":
            # 猎风箭：木杆 + 白羽 + 绿尾羽
            draw_line(Vector2(-radius * 3.6, 0), Vector2(radius * 2.8, 0), Color(0.58, 0.40, 0.22), radius * 0.55, true)
            draw_polygon(PackedVector2Array([
                Vector2(radius * 3.4, 0), Vector2(radius * 1.6, -radius * 0.8),
                Vector2(radius * 1.6, radius * 0.8)
            ]), PackedColorArray([Color(0.92, 0.96, 0.86), Color(0.92, 0.96, 0.86), Color(0.92, 0.96, 0.86)]))
            draw_polygon(PackedVector2Array([
                Vector2(-radius * 3.3, 0), Vector2(-radius * 1.7, -radius * 1.0),
                Vector2(-radius * 2.1, 0), Vector2(-radius * 1.7, radius * 1.0)
            ]), PackedColorArray([Color(0.46, 0.82, 0.36), Color(0.46, 0.82, 0.36), Color(0.46, 0.82, 0.36), Color(0.46, 0.82, 0.36)]))
        "blunderbuss":
            # 喇叭霰弹：粗铅丸 + 橙色火药尾
            draw_circle(Vector2.ZERO, radius * 1.15, Color(0.28, 0.24, 0.20))
            draw_circle(Vector2(-radius * 0.2, -radius * 0.25), radius * 0.62, Color(0.78, 0.72, 0.60))
            draw_line(Vector2(-radius * 2.8, 0), Vector2(-radius * 0.6, 0),
                    Color(1.0, 0.66, 0.24, 0.55), radius * 1.7, true)
        "railgun":
            # 磁轨枪：双导轨夹一道青色穿刺束流
            draw_line(Vector2(-radius * 10.0, -radius * 0.7), Vector2(radius * 3.2, -radius * 0.7),
                    Color(0.42, 0.86, 1.0, 0.55), 1.2, true)
            draw_line(Vector2(-radius * 10.0, radius * 0.7), Vector2(radius * 3.2, radius * 0.7),
                    Color(0.42, 0.86, 1.0, 0.55), 1.2, true)
            draw_line(Vector2(-radius * 8.0, 0), Vector2(radius * 3.0, 0),
                    Color(color.r, color.g, color.b, 0.8), radius * 1.3, true)
            draw_line(Vector2(-radius * 5.0, 0), Vector2(radius * 2.6, 0),
                    Color(1, 1, 1, 0.96), radius * 0.45, true)
            draw_polygon(PackedVector2Array([
                Vector2(radius * 3.4, 0), Vector2(radius * 1.4, -radius * 0.8),
                Vector2(radius * 1.8, 0), Vector2(radius * 1.4, radius * 0.8)
            ]), PackedColorArray([Color(1, 1, 1, 0.98), color, color, color]))
        "frostbow":
            # 冰棱箭：水晶箭体
            draw_line(Vector2(-radius * 3.2, 0), Vector2(radius * 2.2, 0), Color(0.62, 0.86, 0.96), radius * 0.5, true)
            draw_polygon(PackedVector2Array([
                Vector2(radius * 3.2, 0), Vector2(radius * 1.0, -radius * 1.2),
                Vector2(-radius * 1.6, 0), Vector2(radius * 1.0, radius * 1.2)
            ]), PackedColorArray([Color(0.92, 1.0, 1.0), color, Color(0.34, 0.68, 0.88), color]))
            draw_line(Vector2(-radius * 1.2, 0), Vector2(radius * 1.8, 0), Color(1, 1, 1, 0.8), 0.8, true)
        "plasma":
            # 等离子弹：紫核 + 三道小翼
            draw_circle(Vector2.ZERO, radius * 1.35, Color(color.r, color.g, color.b, 0.28))
            draw_circle(Vector2.ZERO, radius, color)
            draw_circle(Vector2(-radius * 0.25, -radius * 0.25), radius * 0.45, Color(1, 1, 1, 0.92))
            for dy in [-1.0, 0.0, 1.0]:
                draw_polygon(PackedVector2Array([
                    Vector2(radius * 1.2, dy * radius * 0.7),
                    Vector2(radius * 2.0, dy * radius * 1.15),
                    Vector2(radius * 1.6, dy * radius * 0.35)
                ]), PackedColorArray([color, Color(0.78, 0.62, 1.0), color]))
        "meteor":
            # 陨星：焦黑岩块 + 熔岩裂缝 + 尾焰
            var rock := Color(0.22, 0.15, 0.13)
            draw_circle(Vector2.ZERO, radius * 1.3, Color(1.0, 0.36, 0.08, 0.32))
            draw_circle(Vector2.ZERO, radius, rock)
            draw_circle(Vector2(radius * 0.2, -radius * 0.15), radius * 0.58, Color(1.0, 0.46, 0.12, 0.92))
            draw_line(Vector2(-radius * 0.7, radius * 0.3), Vector2(radius * 0.5, -radius * 0.4),
                    Color(1.0, 0.86, 0.42, 0.9), 1.0, true)
            draw_circle(Vector2(-radius * 1.8, radius * 0.4), radius * 0.5, Color(1.0, 0.62, 0.18, 0.65))
            draw_circle(Vector2(-radius * 1.4, radius * 0.5), radius * 0.24, Color(1.0, 0.94, 0.62, 0.95))
        "void":
            # 虚空追踪弹：暗紫眼核 + 旋转弧光
            draw_circle(Vector2.ZERO, radius * 1.6, Color(color.r, color.g, color.b, 0.22))
            draw_circle(Vector2.ZERO, radius, Color(0.12, 0.06, 0.24))
            draw_circle(Vector2.ZERO, radius * 0.72, color)
            draw_circle(Vector2.ZERO, radius * 0.34, Color(0.08, 0.03, 0.16))
            draw_circle(Vector2(-radius * 0.12, -radius * 0.12), radius * 0.14, Color(230 / 255.0, 206 / 255.0, 255 / 255.0))
            draw_arc(Vector2.ZERO, radius * 1.55, age * 3.0, age * 3.0 + 2.2, 14,
                    Color(color.r, color.g, color.b, 0.85), 1.2, true)
            draw_arc(Vector2.ZERO, radius * 1.55, age * 3.0 + 3.0, age * 3.0 + 5.2, 14,
                    Color(color.r, color.g, color.b, 0.5), 1.0, true)
        "shooter":
            # 敌方紫法球：暗核 + 旋转外环
            draw_circle(Vector2.ZERO, radius * 1.55, Color(color.r, color.g, color.b, 0.25))
            draw_circle(Vector2.ZERO, radius, Color(0.16, 0.10, 0.28))
            draw_circle(Vector2.ZERO, radius * 0.72, color)
            draw_circle(Vector2(-radius * 0.2, -radius * 0.2), radius * 0.3, Color(1, 1, 1, 0.85))
            draw_arc(Vector2.ZERO, radius * 1.35, age * 4.0, age * 4.0 + 2.4, 12,
                    Color(color.r, color.g, color.b, 0.8), 1.2, true)
        "sniper":
            # 敌方狙击弹：细长冷光弹
            draw_line(Vector2(-radius * 8.0, 0), Vector2(radius * 2.4, 0),
                    Color(color.r, color.g, color.b, 0.42), radius * 1.3, true)
            draw_line(Vector2(-radius * 5.0, 0), Vector2(radius * 2.0, 0),
                    Color(1, 1, 1, 0.9), radius * 0.45, true)
            draw_polygon(PackedVector2Array([
                Vector2(radius * 2.8, 0), Vector2(radius * 1.0, -radius * 0.7),
                Vector2(radius * 1.4, 0), Vector2(radius * 1.0, radius * 0.7)
            ]), PackedColorArray([Color(1, 1, 1, 0.96), color, color, color]))
        "orbit":
            # 游走怪弹幕：六色星形能量珠
            draw_circle(Vector2.ZERO, radius * 1.35, Color(color.r, color.g, color.b, 0.25))
            for i in 3:
                var a := age * 2.0 + TAU * float(i) / 3.0
                var p := Vector2(cos(a), sin(a)) * radius * 0.75
                draw_circle(p, radius * 0.28, color)
            draw_circle(Vector2.ZERO, radius * 0.55, Color(1, 1, 1, 0.9))
        _:
            draw_circle(Vector2.ZERO, radius, color)
            draw_circle(Vector2(-radius * 0.2, -radius * 0.2), radius * 0.42, Color(1, 1, 1, 0.92))

    if element != "":
        var ec := GameArt.element_color(element)
        draw_arc(Vector2.ZERO, radius * 1.75, 0.0, TAU, 14,
                Color(ec.r, ec.g, ec.b, 0.55), 1.0, true)

    draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_glow() -> void:
    var glow := color
    glow.a = 0.38 if wid in ["laser", "pulsar", "homing", "tesla", "prism", "railgun", "void", "meteor", "shooter", "orbit"] else 0.26
    var glow_tex := GameArt.tex("fx_glow")
    var gs := radius * (6.0 if wid in ["laser", "sniper", "railgun"] else 5.0)
    if glow_tex != null:
        draw_texture_rect(glow_tex, Rect2(-gs, -gs, gs * 2.0, gs * 2.0), false, glow)
    else:
        draw_circle(Vector2.ZERO, radius * 1.9, Color(glow.r, glow.g, glow.b, 0.18))


func _draw_trail() -> void:
    if trail.size() < 2:
        return
    var smoke := wid in ["rocket", "lava", "meteor"]
    var beam := wid in ["laser", "sniper", "railgun"]
    var n := trail.size()
    var local := PackedVector2Array()
    for p in trail:
        local.append(p - position)

    # 一条由粗到细的锥形拖尾带，顶点色做整段渐变
    var glow := PackedVector2Array()
    var glow_cols := PackedColorArray()
    var core := PackedVector2Array()
    var core_cols := PackedColorArray()
    for i in n:
        var t := float(i) / float(n - 1)
        var d := (local[mini(i + 1, n - 1)] - local[maxi(i - 1, 0)]).normalized()
        if d == Vector2.ZERO:
            d = Vector2.RIGHT
        var nrm := Vector2(-d.y, d.x)
        var half_w: float = radius * (0.18 + (0.95 if not beam else 0.52) * t)
        if smoke:
            half_w = radius * (0.55 + 1.1 * t)
        var gc := color
        if smoke:
            gc = Color(0.56, 0.52, 0.48, 0.03 + 0.28 * t)
        else:
            gc.a = 0.03 + (0.46 if beam else 0.38) * t
        var cc := color.lerp(Color.WHITE, 0.45)
        cc.a = 0.03 + (0.30 if beam else 0.22) * t
        glow.append(local[i] + nrm * half_w)
        glow_cols.append(gc)
        core.append(local[i] + nrm * half_w * 0.42)
        core_cols.append(cc)
    for i in range(n - 1, -1, -1):
        var t2 := float(i) / float(n - 1)
        var d2 := (local[mini(i + 1, n - 1)] - local[maxi(i - 1, 0)]).normalized()
        if d2 == Vector2.ZERO:
            d2 = Vector2.RIGHT
        var nrm2 := Vector2(-d2.y, d2.x)
        var half_w2: float = radius * (0.18 + (0.95 if not beam else 0.52) * t2)
        if smoke:
            half_w2 = radius * (0.55 + 1.1 * t2)
        var gc2 := color
        if smoke:
            gc2 = Color(0.56, 0.52, 0.48, 0.03 + 0.28 * t2)
        else:
            gc2.a = 0.03 + (0.46 if beam else 0.38) * t2
        var cc2 := color.lerp(Color.WHITE, 0.45)
        cc2.a = 0.03 + (0.30 if beam else 0.22) * t2
        glow.append(local[i] - nrm2 * half_w2)
        glow_cols.append(gc2)
        core.append(local[i] - nrm2 * half_w2 * 0.42)
        core_cols.append(cc2)

    draw_polygon(glow, glow_cols)
    if not smoke:
        draw_polygon(core, core_cols)
        for i in range(maxi(1, n - 3), n):
            var dc := color.lerp(Color.WHITE, 0.4)
            dc.a = 0.20 + 0.30 * float(i) / float(n - 1)
            draw_circle(local[i], radius * 0.24, dc)


