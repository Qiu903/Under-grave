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

    if behavior == "homing" and from_player:
        _steer_homing(delta)

    if behavior == "wave":
        # 波动炮：沿垂直方向来回摆，形成蛇形弹道
        var el: float = max_life - life
        var perp := dir.orthogonal() * sin(el * 15.0) * 190.0
        position += (dir * speed + perp) * delta
    else:
        position += dir * speed * delta

    trail.append(position)
    if trail.size() > 5:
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
            _vanish()


func _hit_enemy(e: Node) -> void:
    e.take_damage(damage, dir)
    if game != null:
        game.fx.burst(global_position, color, 5, 160.0, 1.8)
        game.fx.spark(global_position, color, 4, 200.0, -dir, 0.9)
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
    if behavior == "flame":
        var p := clampf(life / maxf(0.01, max_life), 0.0, 1.0)
        var c := color
        c.a = 0.35 + 0.55 * p
        draw_circle(Vector2.ZERO, radius * (0.5 + 0.9 * p), c)
        return

    # 拖尾
    if trail.size() >= 2:
        for i in range(1, trail.size()):
            var a := float(i) / float(trail.size())
            var c2 := color
            c2.a = 0.08 + 0.22 * a
            draw_line(trail[i - 1] - position, trail[i] - position, c2, radius * 1.4 * a, true)

    # 外发光（贴图软光 + 一圈硬核，远处也能看清弹道）
    var glow := color
    glow.a = 0.42
    var glow_tex := GameArt.tex("fx_glow")
    if glow_tex != null:
        var gs := radius * 5.0
        draw_texture_rect(glow_tex, Rect2(-gs, -gs, gs * 2.0, gs * 2.0), false, glow)
    else:
        glow.a = 0.18
        draw_circle(Vector2.ZERO, radius * 2.0, glow)

    draw_circle(Vector2.ZERO, radius, color)
    draw_circle(Vector2.ZERO, radius * 0.45, Color(1, 1, 1, 0.92))
    if element != "":
        var ec := GameArt.element_color(element)
        ec.a = 0.55
        draw_arc(Vector2.ZERO, radius * 1.7, 0.0, TAU, 12, ec, 1.2, true)
