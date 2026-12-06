extends CharacterBody2D
## 三个首领，各自一套攻击逻辑：
##   1 巨像守卫 —— 环形弹幕 + 冲锋 + 召唤
##   2 熔火双子 —— 连续螺旋弹幕 + 瞬移，半血后狂暴
##   3 深渊之眼 —— 分三阶段：追踪弹 / 激光扫射 / 弹幕+召唤

var game = null
var player = null

var boss_id := 1
var boss_name := ""
var max_hp := 600.0
var hp := 600.0
var radius := 40.0
var body_color := Color(0.95, 0.35, 0.45)
var gold := 90
var speed := 68.0

var atk_cd := 1.5
var burst_cd := 4.0
var summon_cd := 7.0
var teleport_cd := 6.0
var charge_state := 0
var charge_timer := 0.0
var charge_dir := Vector2.ZERO
var spiral := 0.0
var spiral_cd := 0.0
var laser_state := 0
var laser_timer := 0.0
var laser_angle := 0.0
var phase := 1
var last_phase := 1
var flash := 0.0
var wobble := 0.0
var intro := 1.2
var dead := false

# ---- v7：贴图 / 元素 ----
var art_id := ""
var burn_t := 0.0
var burn_dps := 0.0
var burn_tick := 0.0
var poison_t := 0.0
var poison_stacks := 0
var poison_tick := 0.0
var shock_flash := 0.0
var chill_t := 0.0


func _ready() -> void:
    add_to_group("enemy")
    add_to_group("boss")


func setup(id: int) -> void:
    boss_id = id
    var d: Dictionary = GameData.BOSSES[id]
    boss_name = str(d["name"])
    max_hp = float(d["hp"])
    hp = max_hp
    radius = float(d["radius"])
    body_color = d["color"]
    gold = int(d["gold"])
    speed = 62.0 + float(id) * 4.0
    wobble = randf() * TAU
    var names: Array = ["boss_guardian", "boss_twins", "boss_eye"]
    art_id = str(names[clampi(id - 1, 0, 2)])

    var shape := CircleShape2D.new()
    shape.radius = radius * 1.05
    $CollisionShape2D.shape = shape


func _physics_process(delta: float) -> void:
    if game == null or player == null or game.state != "playing" or dead:
        velocity = Vector2.ZERO
        return

    flash = maxf(0.0, flash - delta * 6.0)
    wobble += delta * 3.0
    atk_cd = maxf(0.0, atk_cd - delta)
    burst_cd = maxf(0.0, burst_cd - delta)
    _tick_status(delta)

    if intro > 0.0:
        intro -= delta
        velocity = Vector2.ZERO
        queue_redraw()
        return

    var dir: Vector2 = (player.position - position).normalized()
    var ratio := hp / max_hp
    phase = 1
    if ratio < 0.33:
        phase = 3
    elif ratio < 0.66:
        phase = 2

    if phase != last_phase:
        last_phase = phase
        game.on_boss_phase(boss_name, phase)

    match boss_id:
        1:
            _boss_guardian(delta, dir)
        2:
            _boss_twins(delta, dir, ratio)
        _:
            _boss_eye(delta, dir)

    move_and_slide()
    _keep_inside()
    queue_redraw()


# ============================================================
#  1 巨像守卫
# ============================================================

func _boss_guardian(delta: float, dir: Vector2) -> void:
    if charge_state == 0:
        velocity = dir * speed
        if atk_cd <= 0.0:
            _ring(16, 260.0, 9.0)
            atk_cd = 2.6 if phase == 1 else 2.0
        if burst_cd <= 0.0:
            charge_state = 1
            charge_timer = 0.7
            charge_dir = dir
            burst_cd = 5.0
        summon_cd -= delta
        if summon_cd <= 0.0:
            summon_cd = 9.0
            _summon(2)
    elif charge_state == 1:
        velocity = Vector2.ZERO
        charge_timer -= delta
        if charge_timer <= 0.0:
            charge_state = 2
            charge_timer = 0.5
    else:
        velocity = charge_dir * 540.0
        charge_timer -= delta
        if charge_timer <= 0.0:
            charge_state = 0


# ============================================================
#  2 熔火双子
# ============================================================

func _boss_twins(delta: float, dir: Vector2, ratio: float) -> void:
    velocity = dir * speed * 0.55
    spiral += delta * (4.2 if ratio > 0.5 else 6.5)
    spiral_cd -= delta
    if spiral_cd <= 0.0:
        spiral_cd = 0.085
        for k in 2:
            var a: float = spiral + PI * k
            _shoot_angle(a, 320.0, 8.0, 6.0, body_color)

    teleport_cd -= delta
    if teleport_cd <= 0.0:
        teleport_cd = 6.0
        game.fx.ring(position, body_color, 90.0, 0.4)
        var r := GameConfig.ROOM_RECT.grow(-140)
        position = Vector2(
            randf_range(r.position.x, r.end.x),
            randf_range(r.position.y, r.end.y))
        game.fx.ring(position, body_color, 90.0, 0.4)
        game.shake(4.0)

    if ratio <= 0.5 and atk_cd <= 0.0:
        _ring(20, 300.0, 10.0)
        atk_cd = 2.2


# ============================================================
#  3 深渊之眼
# ============================================================

func _boss_eye(delta: float, dir: Vector2) -> void:
    velocity = dir * speed * 0.4

    if laser_state > 0:
        laser_timer -= delta
        if laser_state == 1:
            # 蓄力：光束跟着玩家转，给玩家反应时间
            laser_angle = lerp_angle(laser_angle, dir.angle(), 1.0 - pow(0.02, delta))
            if laser_timer <= 0.0:
                laser_state = 2
                laser_timer = 0.45
                game.shake(6.0)
        else:
            if laser_timer <= 0.0:
                laser_state = 0
                atk_cd = 2.0
            else:
                _laser_damage()
        return

    if phase >= 2 and atk_cd <= 0.0:
        laser_state = 1
        laser_timer = 0.85
        laser_angle = dir.angle()
        return

    if atk_cd <= 0.0:
        if phase == 1:
            for i in 3:
                var a := dir.angle() + (float(i) - 1.0) * 0.18
                _shoot_angle(a, 380.0, 11.0, 6.0, body_color)
            atk_cd = 1.5
        else:
            _ring(18, 280.0, 12.0)
            atk_cd = 2.4

    if phase >= 3:
        summon_cd -= delta
        if summon_cd <= 0.0:
            summon_cd = 8.0
            _summon(3)


func _laser_damage() -> void:
    var from := position
    var to := position + Vector2(cos(laser_angle), sin(laser_angle)) * 1000.0
    var closest: Vector2 = Geometry2D.get_closest_point_to_segment(player.position, from, to)
    if closest.distance_to(player.position) < 26.0 + 12.0:
        player.take_damage(26.0 * get_process_delta_time() * 12.0)


# ============================================================
#  元素状态（首领对冰冻免疫，火毒只吃一部分）
# ============================================================

func _tick_status(delta: float) -> void:
    shock_flash = maxf(0.0, shock_flash - delta * 4.0)
    chill_t = maxf(0.0, chill_t - delta)

    if burn_t > 0.0:
        burn_t -= delta
        burn_tick -= delta
        if burn_tick <= 0.0:
            burn_tick = 0.5
            _dot(burn_dps * 0.5, Color(1.0, 0.58, 0.26))

    if poison_t > 0.0:
        poison_t -= delta
        poison_tick -= delta
        if poison_tick <= 0.0:
            poison_tick = 0.6
            _dot(2.4 * float(poison_stacks), Color(0.60, 0.96, 0.42))


func _dot(amount: float, col: Color) -> void:
    if dead or amount <= 0.0:
        return
    hp -= amount
    if game != null and randf() < 0.30:
        game.fx.text(position + Vector2(randf_range(-24, 24), -radius * 0.6), amount, false, col)
    if hp <= 0.0:
        hp = 0.0
        _die()


func apply_element(el: String, power: float, st: Dictionary) -> void:
    if dead or el == "":
        return
    match el:
        "fire":
            burn_t = maxf(burn_t, 2.6)
            burn_dps = maxf(burn_dps, minf(46.0, power * 0.30 * float(st.get("burn", 1.0))))
            burn_tick = minf(burn_tick, 0.2)
        "poison":
            poison_stacks = mini(4, poison_stacks + 1)
            poison_t = maxf(poison_t, 3.5)
            poison_tick = minf(poison_tick, 0.3)
        "ice":
            # 首领不吃减速，只留一层霜以示命中
            chill_t = 1.2
        "shock":
            shock_flash = 1.0


# ============================================================
#  公共攻击
# ============================================================

func _shoot_angle(angle: float, spd: float, dmg: float, rad: float, col: Color) -> void:
    var d := Vector2(cos(angle), sin(angle))
    var s := {
        "speed": spd, "radius": rad, "color": col,
        "pierce": 0, "behavior": "normal", "life": 3.0,
    }
    game.spawn_bullet(position + d * (radius + 6.0), d, s, false, dmg, false)


func _ring(n: int, spd: float, dmg: float) -> void:
    for i in n:
        var a := TAU * float(i) / float(n) + wobble * 0.2
        _shoot_angle(a, spd, dmg, 6.0, body_color)
    game.shake(5.0)
    game.play_sfx("shoot_heavy")


func _summon(n: int) -> void:
    if game.count_enemies() > 16:
        return
    for i in n:
        game.spawn_enemy("slime", position + Vector2(randf_range(-70, 70), randf_range(-70, 70)))
    game.fx.ring(position, body_color, 90.0, 0.4)


func _keep_inside() -> void:
    var r: Rect2 = GameConfig.ROOM_RECT
    position.x = clampf(position.x, r.position.x + radius, r.end.x - radius)
    position.y = clampf(position.y, r.position.y + radius, r.end.y - radius)


func take_damage(amount: float, dir: Vector2 = Vector2.ZERO) -> void:
    if dead:
        return
    hp -= amount
    flash = 1.0
    if hp <= 0.0:
        hp = 0.0
        _die()


func _die() -> void:
    dead = true
    remove_from_group("enemy")
    if game != null:
        game.fx.debris(position, body_color, 18)
        game.fx.smoke(position, 8, body_color.darkened(0.3))
        game.fx.burst(position, Color(1.0, 0.92, 0.70), 24, 380.0, 4.0)
    game.on_boss_killed(self)
    queue_free()


func _draw() -> void:
    var col := body_color.lerp(Color.WHITE, flash * 0.85)

    draw_circle(Vector2(0.0, radius * 0.55), radius * 0.95, Color(0, 0, 0, 0.25))

    if intro > 0.0:
        var p := 1.0 - intro / 1.2
        draw_arc(Vector2.ZERO, radius + 80.0 * (1.0 - p), 0.0, TAU, 40, Color(1, 1, 1, 0.25 * p), 4.0, true)

    # 阶段光环
    var aura := body_color
    aura.a = 0.10 + 0.10 * sin(wobble)
    draw_circle(Vector2.ZERO, radius + 14.0, aura)
    if phase >= 2:
        var pc := Color(1.0, 0.50, 0.22) if phase == 2 else Color(1.0, 0.25, 0.30)
        pc.a = 0.35 + 0.20 * sin(wobble * 2.0)
        draw_arc(Vector2.ZERO, radius + 18.0, 0.0, TAU, 44, pc, 3.0, true)

    # 环绕光点，让首领看起来“活着”
    for i in 6:
        var a: float = wobble * 0.7 + TAU * float(i) / 6.0
        var p := Vector2(cos(a), sin(a)) * (radius + 9.0)
        draw_circle(p, 3.2, Color(1.0, 0.95, 0.85, 0.30))

    # 激光
    if laser_state == 1:
        var warn := Color(1.0, 0.35, 0.35, 0.28 + 0.18 * sin(wobble * 6.0))
        draw_line(Vector2.ZERO, Vector2(cos(laser_angle), sin(laser_angle)) * 1000.0, warn, 3.0, true)
    elif laser_state == 2:
        var beam := Color(1.0, 0.55, 0.55, 0.85)
        draw_line(Vector2.ZERO, Vector2(cos(laser_angle), sin(laser_angle)) * 1000.0, beam, 16.0, true)
        draw_line(Vector2.ZERO, Vector2(cos(laser_angle), sin(laser_angle)) * 1000.0,
                Color(1, 1, 1, 0.9), 5.0, true)

    if charge_state == 1:
        draw_arc(Vector2.ZERO, radius + 16.0, 0.0, TAU, 36, Color(1, 1, 1, 0.5), 4.0, true)

    # 元素染色盖在贴图上，读起来像“这只首领正在烧 / 正在结霜”
    var tint := col
    if burn_t > 0.0:
        tint = tint.lerp(Color(1.0, 0.60, 0.30), 0.16)
    if chill_t > 0.0:
        tint = tint.lerp(Color(0.70, 0.95, 1.0), 0.18)
    if shock_flash > 0.0:
        tint = tint.lerp(Color.WHITE, shock_flash * 0.30)
    var flip := false
    if player != null:
        flip = player.position.x < position.x
    if not GameArt.blit_flip(self, art_id, Vector2.ZERO, radius * 3.0, tint, flip):
        _draw_body(col)
    draw_arc(Vector2.ZERO, radius, 0.0, TAU, 40, Color(0.05, 0.03, 0.06, 0.75), 3.0, true)

    # 血条
    var w := radius * 3.0
    var p2 := clampf(hp / max_hp, 0.0, 1.0)
    var y := -radius - 26.0
    draw_rect(Rect2(-w * 0.5, y, w, 9.0), Color(0, 0, 0, 0.7))
    draw_rect(Rect2(-w * 0.5, y, w * p2, 9.0), Color(1.0, 0.30, 0.40))
    draw_rect(Rect2(-w * 0.5, y, w, 9.0), Color(1, 1, 1, 0.35), false, 1.0)


## 三个首领三种体型
func _draw_body(col: Color) -> void:
    match boss_id:
        1:
            # 巨像守卫：八边形 + 尖刺
            for i in 8:
                var a: float = wobble * 0.25 + TAU * float(i) / 8.0
                var d := Vector2(cos(a), sin(a))
                var p1 := d * (radius - 2.0)
                var p2 := Vector2(cos(a - 0.11), sin(a - 0.11)) * (radius + 15.0)
                var p3 := Vector2(cos(a + 0.11), sin(a + 0.11)) * (radius + 15.0)
                draw_colored_polygon(PackedVector2Array([p1, p2, p3]), Color(0.80, 0.22, 0.32))
            draw_colored_polygon(_ngon(8, radius, wobble * 0.25), col)
            draw_circle(Vector2.ZERO, radius * 0.42, Color(0.05, 0.03, 0.08, 0.85))
            draw_circle(Vector2.ZERO, radius * 0.26,
                    body_color.lerp(Color.WHITE, 0.5 + 0.3 * sin(wobble * 3.0)))
            var eye := radius * 0.55
            draw_circle(Vector2(-eye, -radius * 0.30), radius * 0.11, Color(1, 1, 1, 0.9))
            draw_circle(Vector2(eye, -radius * 0.30), radius * 0.11, Color(1, 1, 1, 0.9))
        2:
            # 熔火双子：两团熔岩贴在一起
            draw_circle(Vector2(-radius * 0.34, 0), radius * 0.76, col)
            draw_circle(Vector2(radius * 0.34, 0), radius * 0.76, col)
            draw_circle(Vector2.ZERO, radius * 0.58, col.lightened(0.12))
            draw_circle(Vector2(-radius * 0.34, 0), radius * 0.18, Color(1.0, 0.92, 0.55, 0.95))
            draw_circle(Vector2(radius * 0.34, 0), radius * 0.18, Color(1.0, 0.92, 0.55, 0.95))
        _:
            # 深渊之眼：大眼白 + 竖瞳
            draw_circle(Vector2.ZERO, radius, col)
            var look := Vector2.ZERO
            if player != null:
                look = (player.position - position).normalized() * radius * 0.16
            draw_circle(look, radius * 0.56, Color(0.94, 0.96, 1.0, 0.96))
            draw_circle(look * 1.7, radius * 0.27, Color(0.09, 0.04, 0.13))
            draw_circle(look * 1.7, radius * 0.12, Color(0.78, 0.34, 1.0))
            draw_arc(look * 1.7, radius * 0.27, 0.0, TAU, 24, Color(0.55, 0.20, 0.85, 0.8), 2.0, true)


func _ngon(n: int, r: float, rot: float) -> PackedVector2Array:
    var pts := PackedVector2Array()
    for i in n:
        var a := rot + TAU * float(i) / float(n)
        pts.append(Vector2(cos(a), sin(a)) * r)
    return pts
