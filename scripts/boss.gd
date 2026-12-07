extends CharacterBody2D
## 三个首领，各自一套攻击逻辑：
##   1 巨像守卫 —— 环形弹幕 + 冲锋 + 召唤
##   2 熔火双子 —— 连续螺旋弹幕 + 瞬移，半血后狂暴
##   3 深渊之眼 —— 分三阶段：追踪弹 / 激光扫射 / 弹幕+召唤

## 首领的命中判定同样比立绘大一圈，近战子弹擦着模型边也能结算
const HITBOX_SCALE := 1.15

var game = null
var player = null

var boss_id := 1
var boss_name := ""
var max_hp := 600.0
var hp := 600.0
var radius := 40.0
var hit_radius := 46.0      # 可被子弹 / 冲锋命中的实际体积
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

# ---- v11：三个首领各自的招牌技能 ----
var quake_cd := 5.0          # 巨像守卫：震地冲击波
var quake_charge := 0.0
var waves: Array = []        # {r, hit, delay}
var tether_cd := 6.0         # 熔火双子：双生连线
var tether_warn := 0.0
var tether_time := 0.0
var tether_angle := 0.0
var tether_hit_cd := 0.0
var orb_cd := 4.5            # 熔火双子：追踪火球
var pull_cd := 7.0           # 深渊之眼：黑洞牵引
var pull_time := 0.0
var pull_ring := 0.0
var meteor_cd := 8.0         # 巨像守卫 / 深渊之眼：落石、陨石雨
var boulder_cd := 6.0        # v13 巨像守卫：投石三连
var nova_cd := 7.0           # v13 熔火双子：火焰新星（双环交错）
var rift_cd := 7.5           # v13 深渊之眼：虚空裂隙
var gaze_cd := 6.0           # v13 深渊之眼：凝视三连
var anim_phase := 0.0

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
    hit_radius = radius * HITBOX_SCALE
    shape.radius = hit_radius
    $CollisionShape2D.shape = shape


func _physics_process(delta: float) -> void:
    if game == null or player == null or game.state != "playing" or dead:
        velocity = Vector2.ZERO
        return

    flash = maxf(0.0, flash - delta * 6.0)
    wobble += delta * 3.0
    anim_phase += delta * 2.6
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

    _tick_waves(delta)
    _tick_pull(delta)
    move_and_slide()
    _keep_inside()
    queue_redraw()


# ============================================================
#  v11 公共：冲击波 / 牵引 / 落石
# ============================================================

## 冲击波：一圈圈往外推，玩家要么站在环外，要么用闪避穿过去
func _tick_waves(delta: float) -> void:
    if waves.is_empty():
        return
    var dist := position.distance_to(player.position)
    for w in waves:
        if float(w["delay"]) > 0.0:
            w["delay"] = float(w["delay"]) - delta
            continue
        w["r"] = float(w["r"]) + 330.0 * delta
        if not bool(w["hit"]) and absf(dist - float(w["r"])) < 15.0:
            w["hit"] = true
            player.take_damage(22.0, (player.position - position).normalized())
            game.fx.spark(player.position, body_color, 8, 220.0)
    for i in range(waves.size() - 1, -1, -1):
        if float(waves[i]["r"]) > 720.0:
            waves.remove_at(i)


## 黑洞牵引：把玩家往首领身上拽，同时不许躲太远
func _tick_pull(delta: float) -> void:
    if pull_time <= 0.0:
        return
    pull_time -= delta
    var to_boss: Vector2 = position - player.position
    var d := to_boss.length()
    if d > radius + 30.0:
        player.position += to_boss.normalized() * minf(125.0 * delta, d - radius - 30.0)
    pull_ring -= delta
    if pull_ring <= 0.0:
        pull_ring = 0.42
        game.fx.ring(position, Color(0.62, 0.30, 0.95), 210.0, 0.40)
        _ring(14, 240.0, 9.0)
    if pull_time <= 0.0:
        game.fx.ring(position, Color(0.90, 0.75, 1.0), 120.0, 0.5)
        game.shake(7.0)


## 落石 / 陨石雨：地面预警圈，读秒结束原地爆炸
func _meteor_rain(count: int, near_player: int, radius: float, pdmg: float) -> void:
    var r := GameConfig.ROOM_RECT.grow(-110)
    for i in count:
        var p := Vector2(randf_range(r.position.x, r.end.x), randf_range(r.position.y, r.end.y))
        if i < near_player:
            p = player.position + Vector2(randf_range(-70, 70), randf_range(-70, 70))
        game.spawn_zone("warn", p, radius, 1.05, Color(1.0, 0.42, 0.22), 0.0, pdmg)
    game.play_sfx("boss")


# ============================================================
#  1 巨像守卫
# ============================================================

func _boss_guardian(delta: float, dir: Vector2) -> Vector2:
    var dist := position.distance_to(player.position)

    # 招牌技能：震地。读条时脚下亮圈，砸地后三道冲击波依次推开
    if quake_charge > 0.0:
        quake_charge -= delta
        velocity = Vector2.ZERO
        if quake_charge <= 0.0:
            for i in 3:
                waves.append({"r": radius * 0.7, "hit": false, "delay": float(i) * 0.34})
            game.shake(16.0)
            game.hitstop(0.06)
            game.play_sfx("explode")
            game.fx.ring(position, body_color, 140.0, 0.4)
        return velocity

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

        quake_cd -= delta
        if quake_cd <= 0.0 and dist < 420.0:
            quake_cd = 6.5 if phase == 1 else 5.0
            quake_charge = 0.85
            game.play_sfx("boss")

        # v13：投石三连，逼玩家横向挪步，而不是站在一个安全角落
        boulder_cd -= delta
        if boulder_cd <= 0.0:
            boulder_cd = 7.0 if phase == 1 else 5.2
            _boulders(dir)

        # v13：落石从三阶段提前到二阶段，半血之后房内不再有长期站桩点
        if phase >= 2:
            meteor_cd -= delta
            if meteor_cd <= 0.0:
                meteor_cd = 7.5 if phase == 2 else 6.0
                _meteor_rain(3 if phase == 2 else 5, 1, 74.0, 22.0)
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
    return velocity


## v13：扇形投出三块会炸的巨石，落地范围伤害
func _boulders(dir: Vector2) -> void:
    var base := dir.angle()
    for i in 3:
        var a := base + (float(i) - 1.0) * 0.20
        var d := Vector2(cos(a), sin(a))
        var s := {
            "speed": 380.0, "radius": 11.0, "color": Color(0.66, 0.60, 0.52),
            "pierce": 0, "behavior": "explode", "life": 2.2, "blast": 70.0,
        }
        game.spawn_bullet(position + d * (radius + 8.0), d, s, false, 20.0, false)
    game.play_sfx("shoot_heavy")
    game.shake(6.0)


# ============================================================
#  2 熔火双子
# ============================================================

func _boss_twins(delta: float, dir: Vector2, ratio: float) -> void:
    velocity = dir * speed * 0.55
    tether_hit_cd = maxf(0.0, tether_hit_cd - delta)

    # 招牌技能：双生连线。预警后两个头之间拉出一条火线，缓慢旋转扫过整间房
    if tether_warn > 0.0:
        tether_warn -= delta
        velocity = Vector2.ZERO
        if tether_warn <= 0.0:
            tether_time = 3.4
            game.play_sfx("boss")
            game.shake(6.0)
        return
    if tether_time > 0.0:
        tether_time -= delta
        tether_angle += delta * (0.85 if ratio > 0.5 else 1.25)
        velocity = Vector2.ZERO
        _tether_damage()
        return

    spiral += delta * (4.2 if ratio > 0.5 else 6.5)
    spiral_cd -= delta
    if spiral_cd <= 0.0:
        spiral_cd = 0.085
        for k in 2:
            var a: float = spiral + PI * k
            _shoot_angle(a, 320.0, 8.0, 6.0, body_color)

    tether_cd -= delta
    if tether_cd <= 0.0:
        tether_cd = 8.0 if ratio > 0.5 else 6.0
        tether_warn = 0.9
        tether_angle = dir.angle() + PI * 0.5
        game.fx.ring(position, body_color, 110.0, 0.45)

    # 追踪火球：慢、但会拐弯，逼玩家别直线逃跑
    orb_cd -= delta
    if orb_cd <= 0.0:
        orb_cd = 5.0 if phase == 1 else 3.6
        var n := 2 if phase == 1 else 3
        for i in n:
            var a2 := dir.angle() + (float(i) - float(n - 1) * 0.5) * 0.7
            var d := Vector2(cos(a2), sin(a2))
            var s := {
                "speed": 210.0, "radius": 9.0, "color": Color(1.0, 0.62, 0.22),
                "pierce": 0, "behavior": "homing", "life": 3.6, "wid": "orb",
            }
            game.spawn_bullet(position + d * (radius + 6.0), d, s, false, 11.0, false)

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

    # v13：火焰新星，内外两圈交错，专门惩罚“贴着首领绕圈”
    nova_cd -= delta
    if nova_cd <= 0.0 and tether_time <= 0.0 and tether_warn <= 0.0:
        nova_cd = 8.5 if ratio > 0.5 else 6.2
        _fire_nova(ratio)

    if ratio <= 0.5 and atk_cd <= 0.0:
        _ring(20, 300.0, 10.0)
        atk_cd = 2.2


## v13：12 发慢环 + 8 发快环，半血以下再补一圈六向火弹
func _fire_nova(ratio: float) -> void:
    for i in 12:
        var a := TAU * float(i) / 12.0 + wobble * 0.3
        _shoot_angle(a, 250.0, 9.0, 7.0, Color(1.0, 0.58, 0.24))
    for i in 8:
        var a2 := TAU * float(i) / 8.0 + 0.22
        _shoot_angle(a2, 365.0, 11.0, 5.5, Color(1.0, 0.74, 0.34))
    if ratio <= 0.5:
        for i in 6:
            var a3 := TAU * float(i) / 6.0 + 0.42
            _shoot_angle(a3, 310.0, 13.0, 7.0, Color(1.0, 0.45, 0.20))
    game.fx.ring(position, Color(1.0, 0.62, 0.26), 150.0, 0.5)
    game.play_sfx("explode")
    game.shake(8.0)


## 连线伤害：玩家碰到火线扣血，0.4 秒内不重复结算
func _tether_damage() -> void:
    if tether_hit_cd > 0.0:
        return
    var d := Vector2(cos(tether_angle), sin(tether_angle))
    var a := position - d * 460.0
    var b := position + d * 460.0
    var closest: Vector2 = Geometry2D.get_closest_point_to_segment(player.position, a, b)
    if closest.distance_to(player.position) < 22.0:
        tether_hit_cd = 0.4
        player.take_damage(18.0, d.orthogonal())
        game.fx.spark(player.position, Color(1.0, 0.7, 0.3), 10, 260.0)


# ============================================================
#  3 深渊之眼
# ============================================================

func _boss_eye(delta: float, dir: Vector2) -> void:
    velocity = dir * speed * 0.4

    # 招牌技能：黑洞牵引。读条期间把玩家往眼球上拽，同时不断放环形弹幕
    if pull_time > 0.0:
        velocity = Vector2.ZERO
        return

    pull_cd -= delta
    if pull_cd <= 0.0 and phase >= 2:
        pull_cd = 9.0
        pull_time = 1.7
        pull_ring = 0.0
        game.play_sfx("boss")
        game.fx.ring(position, Color(0.62, 0.30, 0.95), 260.0, 0.6)
        return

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

    # 陨石雨：整间房撒预警圈，站着不动必吃
    meteor_cd -= delta
    if meteor_cd <= 0.0:
        meteor_cd = 8.5 if phase < 3 else 6.5
        _meteor_rain(5 if phase < 3 else 7, 2, 70.0, 20.0)

    # v13：虚空裂隙 + 凝视三连
    rift_cd -= delta
    if rift_cd <= 0.0 and phase >= 2:
        rift_cd = 8.0 if phase == 2 else 6.4
        _rift()

    gaze_cd -= delta
    if gaze_cd <= 0.0 and laser_state == 0:
        gaze_cd = 7.2 if phase == 1 else 4.8
        _gaze(dir)

    if phase >= 3:
        summon_cd -= delta
        if summon_cd <= 0.0:
            summon_cd = 8.0
            _summon(3)


## v13：三处裂隙在玩家脚边读秒，封掉“站桩对枪”的选项
func _rift() -> void:
    for i in 3:
        var p: Vector2 = player.position + Vector2(randf_range(-64.0, 64.0), randf_range(-52.0, 52.0))
        p.x = clampf(p.x, GameConfig.ROOM_RECT.position.x + 40.0, GameConfig.ROOM_RECT.end.x - 40.0)
        p.y = clampf(p.y, GameConfig.ROOM_RECT.position.y + 40.0, GameConfig.ROOM_RECT.end.y - 40.0)
        game.spawn_zone("warn", p, 58.0, 0.9, Color(0.62, 0.30, 0.95), 0.0, 22.0)
    game.fx.ring(position, Color(0.62, 0.30, 0.95), 96.0, 0.4)
    game.play_sfx("boss")


## v13：凝视三连，窄扇形高速弹
func _gaze(dir: Vector2) -> void:
    var base := dir.angle()
    for i in 3:
        var a := base + (float(i) - 1.0) * 0.09
        _shoot_angle(a, 660.0, 15.0, 7.0, Color(0.80, 0.52, 1.00))
    game.shake(3.0)
    game.play_sfx("shoot_heavy")


func _laser_damage() -> void:
    var from := position
    var to := position + Vector2(cos(laser_angle), sin(laser_angle)) * 1000.0
    var closest: Vector2 = Geometry2D.get_closest_point_to_segment(player.position, from, to)
    if closest.distance_to(player.position) < 26.0 + 12.0:
        player.take_damage(30.0 * get_process_delta_time() * 12.0)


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
    if game != null:
        game.damage_dealt += amount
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

    # v11：震地冲击波——一圈圈往外推，宽度足够看出“墙”
    for w in waves:
        if float(w["delay"]) > 0.0:
            continue
        var wr := float(w["r"])
        var wa := clampf(1.0 - wr / 720.0, 0.0, 1.0)
        draw_arc(Vector2.ZERO, wr, 0.0, TAU, 72, Color(body_color.r, body_color.g, body_color.b, 0.85 * wa), 7.0, true)
        draw_arc(Vector2.ZERO, maxf(1.0, wr - 5.0), 0.0, TAU, 72, Color(1, 1, 1, 0.55 * wa), 2.0, true)
    if quake_charge > 0.0:
        var qp := 1.0 - quake_charge / 0.85
        draw_circle(Vector2.ZERO, radius + 44.0 * qp, Color(1.0, 0.45, 0.30, 0.12 + 0.16 * qp))
        draw_arc(Vector2.ZERO, radius + 44.0 * qp, 0.0, TAU, 48, Color(1.0, 0.55, 0.35, 0.8), 3.0, true)

    # v11：双生连线——预警时是细线，激活后是能扫全屋的火线
    if tether_warn > 0.0 or tether_time > 0.0:
        var td := Vector2(cos(tether_angle), sin(tether_angle))
        var ta := -td * 460.0
        var tb := td * 460.0
        if tether_warn > 0.0:
            var tp := 1.0 - tether_warn / 0.9
            draw_line(ta, tb, Color(1.0, 0.55, 0.25, 0.22 + 0.38 * tp), 3.0, true)
        else:
            draw_line(ta, tb, Color(1.0, 0.48, 0.18, 0.85), 14.0, true)
            draw_line(ta, tb, Color(1.0, 0.95, 0.80, 0.95), 5.0, true)
            draw_circle(-td * radius * 1.5, 9.0, Color(1.0, 0.75, 0.35))
            draw_circle(td * radius * 1.5, 9.0, Color(1.0, 0.75, 0.35))

    # v11：黑洞牵引——一圈圈往里收的紫环 + 中心黑洞
    if pull_time > 0.0:
        for i in 4:
            var pr := radius + 30.0 + fmod(wobble * 40.0 + float(i) * 60.0, 240.0)
            var pa := clampf(1.0 - (pr - radius) / 270.0, 0.0, 1.0)
            draw_arc(Vector2.ZERO, pr, 0.0, TAU, 48, Color(0.75, 0.45, 1.0, 0.55 * pa), 2.5, true)
        draw_circle(Vector2.ZERO, radius * 0.9, Color(0.05, 0.02, 0.10, 0.55))

    # 元素染色盖在贴图上，读起来像“这只首领正在烧 / 正在结霜”
    var tint := Color.WHITE.lerp(col, 0.22)
    if burn_t > 0.0:
        tint = tint.lerp(Color(1.0, 0.60, 0.30), 0.16)
    if chill_t > 0.0:
        tint = tint.lerp(Color(0.70, 0.95, 1.0), 0.18)
    if shock_flash > 0.0:
        tint = tint.lerp(Color.WHITE, shock_flash * 0.30)
    var flip := false
    if player != null:
        flip = player.position.x < position.x
    var size := maxf(radius * 5.4, 216.0)
    var frame_n := int(anim_phase) % 4
    if charge_state == 1 or laser_state == 1 or quake_charge > 0.0 or tether_warn > 0.0:
        frame_n = 1          # 所有读条前摇统一用压扁帧
    if not GameArt.blit_frame(self, art_id, "f", frame_n, Vector2.ZERO, size, tint, flip):
        if not GameArt.blit_flip(self, art_id, Vector2.ZERO, size, tint, flip):
            _draw_body(col)
    draw_arc(Vector2.ZERO, radius, 0.0, TAU, 40, Color(0.05, 0.03, 0.06, 0.75), 3.0, true)

    # 血条
    var w := radius * 3.0
    var p2 := clampf(hp / max_hp, 0.0, 1.0)
    var y := -maxf(radius * 5.4, 216.0) * 0.5 - 18.0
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
