extends CharacterBody2D
## 敌人：八种行为 + 精英变体。
## behavior 决定移动与攻击方式，全部在 _physics_process 里分支。

## 命中判定比立绘略大一圈：弹幕擦边也能打中，手感更宽容
const HITBOX_SCALE := 1.22

var game = null
var player = null

var kind := "slime"
var behavior := "chase"
var elite := false

var max_hp := 30.0
var hp := 30.0
var speed := 95.0
var radius := 14.0
var hit_radius := 17.0      # 可被子弹 / 冲锋命中的实际体积，跟随 radius 一起放大
var touch_damage := 7.0
var gold := 6
var body_color := Color(0.88, 0.35, 0.35)

var atk_cd := 0.0
var touch_cd := 0.0
var flash := 0.0
var wobble := 0.0
var charge_state := 0
var charge_timer := 0.0
var charge_dir := Vector2.ZERO
var charge_chain := 0
var burst_left := 0
var burst_timer := 0.0
var anim_phase := 0.0
var fuse := 0.0
var summon_cd := 5.0
var orbit_angle := 0.0
var telegraph := 0.0
var telegraph_dir := Vector2.RIGHT
var dead := false

# ---- v4 ----
var shield := 0.0        # 结盾者给的护盾，先扣盾再扣血
var flank := 1.0         # ±1，决定这只怪绕玩家哪一侧，避免全挤成一条直线
var ward_cd := 3.0
var hex_cd := 4.0
var hex_charge := 0.0
var hex_r := 210.0

# ---- v7：贴图 / 词缀 / 元素状态 ----
var art_id := ""
var affix := ""
var affix_name := ""
var affix_color := Color.WHITE
var dmg_taken_mult := 1.0
var regen_rate := 0.0
var burn_t := 0.0
var burn_dps := 0.0
var burn_tick := 0.0
var poison_t := 0.0
var poison_stacks := 0
var poison_tick := 0.0
var freeze_t := 0.0
var ice_vuln := 0.0
var shock_flash := 0.0
# v14：元素反应冷却，防止同一帧被多段弹幕连锁刷屏
var react_cd := 0.0


func _ready() -> void:
    add_to_group("enemy")


func setup(k: String, is_elite := false) -> void:
    kind = k
    elite = is_elite
    art_id = "enemy_" + k
    var d: Dictionary = GameData.ENEMIES[k]
    behavior = str(d["behavior"])

    var f := 1
    if game != null:
        f = int(game.floor_index)
    var growth := float(f - 1)

    max_hp = float(d["hp"]) * (1.0 + 0.22 * growth)
    speed = float(d["speed"]) * (1.0 + 0.04 * growth)
    radius = float(d["radius"])
    touch_damage = float(d["dmg"]) * (1.0 + 0.15 * growth)
    gold = int(d["gold"])
    body_color = d["color"]
    dmg_taken_mult = 1.0 - float(d.get("armor", 0.0))

    if elite:
        max_hp *= 2.6
        radius *= 1.25
        touch_damage *= 1.35
        gold *= 3
        _roll_affix()

    hp = max_hp
    wobble = randf() * TAU
    atk_cd = randf_range(0.5, 1.4)
    orbit_angle = randf() * TAU
    summon_cd = randf_range(2.0, 4.0)
    flank = 1.0 if randf() < 0.5 else -1.0
    ward_cd = randf_range(2.2, 3.8)
    hex_cd = randf_range(2.6, 4.4)

    var shape := CircleShape2D.new()
    # v12：判定体积统一走 hit_radius（精英的 ×1.25 体型已经算进 radius 里）
    hit_radius = radius * HITBOX_SCALE
    shape.radius = hit_radius
    $CollisionShape2D.shape = shape


## 精英词缀：同一只怪，这一局可能是冲锋手，也可能是移动堡垒
func _roll_affix() -> void:
    var keys: Array = GameData.AFFIXES.keys()
    affix = str(keys[randi() % keys.size()])
    var ad: Dictionary = GameData.AFFIXES[affix]
    affix_name = str(ad["name"])
    affix_color = ad["color"]
    match affix:
        "swift":
            speed *= 1.45
        "armored":
            max_hp *= 1.45
            dmg_taken_mult *= 0.75
        "volatile":
            pass
        "regen":
            regen_rate = 0.022
        "shielded":
            # v17：开场自带一层盾，先破盾才掉血
            shield = max_hp * 0.45
        "leech", "venom", "split", "warp":
            pass


func _physics_process(delta: float) -> void:
    if game == null or player == null or game.state != "playing":
        velocity = Vector2.ZERO
        return

    flash = maxf(0.0, flash - delta * 6.0)
    touch_cd = maxf(0.0, touch_cd - delta)
    atk_cd = maxf(0.0, atk_cd - delta)
    wobble += delta * 6.0
    # 序列帧相位：走得越快蠕动越快，站着也在缓慢呼吸
    anim_phase += delta * (3.0 + velocity.length() / 40.0)
    _tick_status(delta)
    if dead:
        return

    # 冰冻只压“走位”，不压冲锋 / 自爆的瞬时速度，避免冻住反而更安全
    var real_speed := speed
    if freeze_t > 0.0:
        speed *= 0.55

    var to_player: Vector2 = player.position - position
    var dist := to_player.length()
    var dir := to_player.normalized() if dist > 0.01 else Vector2.RIGHT

    match behavior:
        "ranged":
            velocity = _do_ranged(delta, dir, dist)
        "charge":
            velocity = _do_charge(delta, dir, dist)
        "explode":
            velocity = _do_explode(delta, dir, dist)
        "snipe":
            velocity = _do_snipe(delta, dir, dist)
        "orbit":
            velocity = _do_orbit(delta, dir, dist)
        "summon":
            velocity = _do_summon(delta, dir, dist)
        "ward":
            velocity = _do_ward(delta, dir, dist)
        "hex":
            velocity = _do_hex(delta, dir, dist)
        "tank":
            velocity = _flank(dir, dist) * speed * 0.9
        _:
            velocity = _flank(dir, dist) * speed
    speed = real_speed

    # 激怒只放大“走位”，不放大冲锋和自爆的瞬时速度，免得变成必死
    if behavior != "charge" and behavior != "explode":
        velocity *= 1.0 + game.enrage * 0.5

    velocity += _separation() * 120.0
    move_and_slide()
    _keep_inside()
    _touch_check(dist, dir)
    queue_redraw()


## 贴脸之后不再一条直线冲，而是往自己的侧翼切：一群怪自然围成一个圈
func _flank(dir: Vector2, dist: float) -> Vector2:
    if dist > 210.0:
        return dir
    return (dir * 0.72 + dir.orthogonal() * flank * 0.70).normalized()


# ============================================================
#  v7：元素状态
# ============================================================

func _tick_status(delta: float) -> void:
    shock_flash = maxf(0.0, shock_flash - delta * 5.0)
    react_cd = maxf(0.0, react_cd - delta)

    if regen_rate > 0.0 and hp > 0.0 and hp < max_hp:
        hp = minf(max_hp, hp + max_hp * regen_rate * delta)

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
            _dot(3.4 * float(poison_stacks), Color(0.60, 0.96, 0.42))

    if freeze_t > 0.0:
        freeze_t -= delta


## 持续伤害：不触发击退和顿帧，只扣血 + 偶尔飘字
func _dot(amount: float, col: Color) -> void:
    if dead or amount <= 0.0:
        return
    hp -= amount
    if game != null and randf() < 0.55:
        game.fx.text(position + Vector2(randf_range(-6, 6), -radius * 0.7), amount, false, col)
    if hp <= 0.0:
        _die()


## 被玩家的元素弹命中：挂状态。st 里带玩家这一局的元素强化倍率。
func apply_element(el: String, power: float, st: Dictionary) -> void:
    if dead or el == "":
        return
    _try_reaction(el, power)
    match el:
        "fire":
            burn_t = maxf(burn_t, 3.2)
            burn_dps = maxf(burn_dps, minf(60.0, power * 0.45 * float(st.get("burn", 1.0))))
            burn_tick = minf(burn_tick, 0.2)
            if game != null:
                game.fx.glow(position, Color(1.0, 0.55, 0.25), radius * 1.5, 0.16)
        "ice":
            freeze_t = maxf(freeze_t, 2.4 * float(st.get("freeze", 1.0)))
            ice_vuln = maxf(ice_vuln, float(st.get("ice_vuln", 0.0)))
            if game != null:
                game.fx.glow(position, Color(0.55, 0.90, 1.0), radius * 1.7, 0.20)
        "poison":
            var mx := int(st.get("poison_max", 3))
            if poison_stacks < mx:
                poison_stacks += 1
                poison_tick = 0.1
            poison_t = maxf(poison_t, 4.0)
            if game != null:
                game.fx.glow(position, Color(0.55, 0.95, 0.38), radius * 1.4, 0.18)
        "shock":
            shock_flash = 1.0
            if game != null:
                game.fx.spark(position, Color(0.75, 0.90, 1.0), 4, 180.0)


## v14：元素反应。火冰融化、火毒爆燃、冰电超导、毒电腐蚀，各自消耗旧状态
func _try_reaction(el: String, power: float) -> void:
    if react_cd > 0.0 or dead:
        return
    var kind := ""
    if (el == "fire" and freeze_t > 0.0) or (el == "ice" and burn_t > 0.0):
        kind = "melt"
    elif (el == "fire" and poison_t > 0.0) or (el == "poison" and burn_t > 0.0):
        kind = "blast"
    elif (el == "ice" and shock_flash > 0.05) or (el == "shock" and freeze_t > 0.0):
        kind = "super"
    elif (el == "shock" and poison_t > 0.0) or (el == "poison" and shock_flash > 0.05):
        kind = "corrode"
    if kind == "":
        return
    react_cd = 0.45

    match kind:
        "melt":
            # 火 × 冰：融掉两层状态，补一记单体爆发
            burn_t = 0.0
            freeze_t = 0.0
            if game != null:
                game.on_reaction("融化", position + Vector2(0, -radius * 0.45),
                        Color(1.0, 0.66, 0.42), 1.0)
            take_damage(26.0 + power * 0.6, Vector2.ZERO)
        "blast":
            # 火 × 毒：以目标为圆心的爆燃，清一片小怪
            burn_t = 0.0
            if game != null:
                game.on_reaction("爆燃", position, Color(1.0, 0.52, 0.24), 1.35)
                game.fx.glow(position, Color(1.0, 0.55, 0.22), 110.0, 0.30)
            for e in get_tree().get_nodes_in_group("enemy"):
                if e == self or not is_instance_valid(e) or bool(e.get("dead")):
                    continue
                if e.position.distance_to(position) < 88.0:
                    e.take_damage(22.0 + power * 0.30, (e.position - position).normalized())
            take_damage(18.0 + power * 0.25, Vector2.ZERO)
        "super":
            # 冰 × 电：冻结 + 感电，向周围一圈传导
            freeze_t = maxf(freeze_t, 1.0)
            shock_flash = 1.0
            if game != null:
                game.on_reaction("超导", position, Color(0.62, 0.84, 1.0), 1.15)
            for e in get_tree().get_nodes_in_group("enemy"):
                if e == self or not is_instance_valid(e) or bool(e.get("dead")):
                    continue
                if e.position.distance_to(position) < 104.0:
                    e.freeze_t = maxf(e.freeze_t, 0.9)
                    e.shock_flash = 1.0
            take_damage(14.0 + power * 0.20, Vector2.ZERO)
        "corrode":
            # 毒 × 电：毒层 +2，并立刻结算一次
            poison_stacks = mini(6, poison_stacks + 2)
            poison_t = maxf(poison_t, 4.0)
            poison_tick = minf(poison_tick, 0.1)
            if game != null:
                game.on_reaction("腐蚀", position + Vector2(0, -radius * 0.4),
                        Color(0.66, 0.95, 0.42), 0.95)
            _dot(4.0 * float(poison_stacks), Color(0.66, 0.96, 0.45))


## 结盾者：站在中距离，周期性给周围同伴套 30 点护盾
func _do_ward(delta: float, dir: Vector2, dist: float) -> Vector2:
    var v := Vector2.ZERO
    if dist < 250.0:
        v = -dir * speed
    elif dist > 360.0:
        v = dir * speed
    else:
        v = dir.orthogonal() * speed * 0.5 * flank

    ward_cd -= delta
    if ward_cd <= 0.0:
        ward_cd = 4.6
        var granted := 0
        for e in get_tree().get_nodes_in_group("enemy"):
            if e == self or not is_instance_valid(e):
                continue
            if position.distance_to(e.position) > 230.0:
                continue
            if float(e.shield) >= 55.0:
                continue
            e.shield = minf(75.0, float(e.shield) + 40.0)
            game.fx.ring(e.position, Color(0.45, 0.82, 0.98), e.radius + 13.0, 0.34)
            granted += 1
            if granted >= 3:
                break
        if granted > 0:
            game.play_sfx("ui")
            game.fx.ring(position, Color(0.45, 0.82, 0.98), 230.0, 0.42)
    return v


## 咒缚者：读条 0.7 秒后炸开减速波，逼玩家离开原地
func _do_hex(delta: float, dir: Vector2, dist: float) -> Vector2:
    if hex_charge > 0.0:
        hex_charge -= delta
        if hex_charge <= 0.0:
            _hex_burst()
        return Vector2.ZERO

    var v := Vector2.ZERO
    if dist < 300.0:
        v = -dir * speed
    elif dist > 430.0:
        v = dir * speed
    else:
        v = dir.orthogonal() * speed * 0.45 * flank

    hex_cd -= delta
    if hex_cd <= 0.0 and dist < 420.0:
        hex_cd = 5.4
        hex_charge = 0.7
    return v


func _hex_burst() -> void:
    game.fx.ring(position, Color(0.68, 0.48, 0.98), hex_r, 0.5)
    game.fx.burst(position, Color(0.72, 0.52, 0.96), 18, 300.0, 3.0)
    game.play_sfx("skill")
    game.shake(4.0)
    if position.distance_to(player.position) < hex_r:
        player.apply_slow(3.4, 0.6)


## 射手：三连发点射。站定输出，逼玩家在弹道之间找空隙，而不是站着对射
func _do_ranged(delta: float, dir: Vector2, dist: float) -> Vector2:
    var v := Vector2.ZERO
    if dist > 320.0:
        v = dir * speed
    elif dist < 210.0:
        v = -dir * speed
    else:
        v = dir.orthogonal() * speed * 0.7 * flank

    if burst_left > 0:
        burst_timer -= delta
        if burst_timer <= 0.0:
            burst_timer = 0.13
            burst_left -= 1
            _shoot(dir, 470.0, touch_damage * 0.8, 5.0, body_color)
        return v * 0.35

    if atk_cd <= 0.0:
        burst_left = 3
        burst_timer = 0.0
        atk_cd = 2.1
    return v


## 冲锋兵：蓄力后冲撞；冲完还有四成概率立刻接第二段，逼玩家别原地回头
func _do_charge(delta: float, dir: Vector2, dist: float) -> Vector2:
    if charge_state == 0:
        if atk_cd <= 0.0 and dist < 340.0:
            charge_state = 1
            charge_timer = 0.50
            charge_dir = dir
            charge_chain = 0
        return dir * speed
    elif charge_state == 1:
        charge_timer -= delta
        if charge_timer <= 0.0:
            charge_state = 2
            charge_timer = 0.45
        return Vector2.ZERO
    else:
        charge_timer -= delta
        if charge_timer <= 0.0:
            charge_state = 0
            atk_cd = 1.3
            if charge_chain < 1 and dist < 400.0 and randf() < 0.42:
                charge_chain += 1
                charge_state = 1
                charge_timer = 0.32
                charge_dir = dir
        return charge_dir * 500.0


## 自爆虫：贴脸后引爆范围更大，并在原地留下一滩腐蚀液
func _do_explode(delta: float, dir: Vector2, dist: float) -> Vector2:
    if fuse > 0.0:
        fuse -= delta
        if fuse <= 0.0:
            _detonate()
        return Vector2.ZERO
    if dist < 64.0:
        fuse = 0.55
        return Vector2.ZERO
    return dir * speed


func _do_snipe(delta: float, dir: Vector2, dist: float) -> Vector2:
    var v := Vector2.ZERO
    if telegraph > 0.0:
        telegraph -= delta
        telegraph_dir = dir
        if telegraph <= 0.0:
            _shoot(telegraph_dir, 960.0, touch_damage * 1.2, 4.0, Color(0.8, 0.95, 1.0))
            atk_cd = 2.0
        return Vector2.ZERO
    if dist < 380.0:
        v = -dir * speed
    elif dist > 520.0:
        v = dir * speed
    else:
        v = dir.orthogonal() * speed * 0.5
    if atk_cd <= 0.0:
        telegraph = 0.72
    return v


## 游走者：绕圈时放环形弹幕，三层起变八向
func _do_orbit(delta: float, dir: Vector2, dist: float) -> Vector2:
    orbit_angle += delta * 1.4
    var target_r := 250.0
    var desired: Vector2 = player.position + Vector2(cos(orbit_angle), sin(orbit_angle)) * target_r
    var v := (desired - position).normalized() * speed
    if atk_cd <= 0.0:
        var n := 8 if game.floor_index >= 3 else 6
        for i in n:
            var a: float = TAU * float(i) / float(n) + orbit_angle
            _shoot(Vector2(cos(a), sin(a)), 360.0, touch_damage * 0.7, 5.0, body_color)
        atk_cd = 2.4
    return v


## 召唤者：按层数混编召唤，越往下召的越难缠
func _do_summon(delta: float, dir: Vector2, dist: float) -> Vector2:
    var v := Vector2.ZERO
    if dist < 300.0:
        v = -dir * speed
    elif dist > 420.0:
        v = dir * speed
    else:
        v = dir.orthogonal() * speed * 0.6
    summon_cd -= delta
    if summon_cd <= 0.0:
        summon_cd = 5.2
        if game.count_enemies() < 14:
            var pool := ["slime", "slime", "rusher"]
            if game.floor_index >= 2:
                pool.append("bomber")
            if game.floor_index >= 3:
                pool.append("hexer")
            var kind: String = pool[randi() % pool.size()]
            game.spawn_enemy(kind, position + Vector2(randf_range(-50, 50), randf_range(-50, 50)))
            game.fx.ring(position, body_color, 60.0, 0.35)
    return v


func _shoot(dir: Vector2, spd: float, dmg: float, rad: float, col: Color, wid := "") -> void:
    var s := {
        "speed": spd, "radius": rad, "color": col,
        "pierce": 0, "behavior": "normal", "life": 2.0,
        "wid": wid if wid != "" else kind,
    }
    game.spawn_bullet(position + dir * (radius + 8.0), dir, s, false, dmg, false)


func _detonate() -> void:
    if dead:
        return
    dead = true
    game.fx.ring(position, Color(1.0, 0.8, 0.3), 112.0, 0.4)
    game.fx.burst(position, Color(1.0, 0.7, 0.25), 22, 340.0, 3.5)
    game.shake(10.0)
    game.hitstop(0.05)
    game.play_sfx("explode")
    if position.distance_to(player.position) < 112.0:
        player.take_damage(touch_damage, (player.position - position).normalized())
    # 腐蚀液：炸完原地留一滩，敌我都吃，别在尸体边上站着
    game.spawn_zone("poison", position, 62.0, 3.2, Color(0.85, 0.92, 0.30))
    game.on_enemy_killed(self, false)
    queue_free()


## 轻量分离力：防止一群怪叠成一个点
func _separation() -> Vector2:
    var push := Vector2.ZERO
    for e in get_tree().get_nodes_in_group("enemy"):
        if e == self or not is_instance_valid(e):
            continue
        var d: Vector2 = position - e.position
        var l := d.length()
        var min_gap: float = radius + e.radius + 4.0
        if l > 0.1 and l < min_gap:
            push += d / l * (1.0 - l / min_gap)
    return push


## 不许跟着玩家溜出门外，否则留在场外打不到、房间永远清不掉
func _keep_inside() -> void:
    var r: Rect2 = GameConfig.ROOM_RECT
    position.x = clampf(position.x, r.position.x + radius, r.end.x - radius)
    position.y = clampf(position.y, r.position.y + radius, r.end.y - radius)


func _touch_check(dist: float, dir: Vector2) -> void:
    if touch_cd > 0.0 or fuse > 0.0:
        return
    if dist < radius + 16.0:
        player.take_damage(touch_damage, dir)
        touch_cd = 0.7
        # v17：吸血词缀——咬到就回一口
        if affix == "leech":
            hp = minf(max_hp, hp + touch_damage * 0.9)
            if game != null:
                game.fx.spark(position, Color(0.92, 0.32, 0.44), 5, 130.0)
                game.fx.text(position + Vector2(0, -radius - 6.0),
                        touch_damage * 0.9, false, Color(0.46, 0.94, 0.62))


func take_damage(amount: float, dir: Vector2 = Vector2.ZERO) -> void:
    if dead:
        return

    # 词缀减伤 / 重甲 / 冻结易伤，全部在护盾之前结算
    amount *= dmg_taken_mult
    if freeze_t > 0.0:
        amount *= 1.0 + ice_vuln

    # 先打掉结盾者的护盾
    if shield > 0.0:
        var absorbed := minf(shield, amount)
        shield -= absorbed
        amount -= absorbed
        flash = 1.0
        if game != null:
            game.fx.burst(position, Color(0.45, 0.82, 0.98), 4, 110.0, 1.5)
        if amount <= 0.0:
            return
    hp -= amount
    flash = 1.0
    if game != null:
        game.damage_dealt += amount
    if dir != Vector2.ZERO:
        position += dir * (3.0 if behavior == "tank" else 5.0)
    if hp <= 0.0:
        _die()
        return
    # v17：迁跃词缀——挨打有概率闪走，逼玩家别指望站桩输出
    if affix == "warp" and game != null and randf() < 0.25:
        var ang := randf() * TAU
        var p: Vector2 = position + Vector2(cos(ang), sin(ang)) * 84.0
        var r: Rect2 = GameConfig.ROOM_RECT.grow(-radius - 10.0)
        p.x = clampf(p.x, r.position.x, r.end.x)
        p.y = clampf(p.y, r.position.y, r.end.y)
        game.fx.ring(position, affix_color, radius * 1.5, 0.28)
        position = p
        game.fx.spark(position, affix_color, 8, 150.0)


func _die() -> void:
    if dead:
        return
    dead = true
    # v17：分裂词缀先分裂再结算，保证清房计数（enemies_left）算得对
    if affix == "split" and game != null:
        _split_children()
    if game != null:
        game.on_enemy_killed(self, true)
        game.fx.burst(position, body_color, 16 if elite else 12, 280.0, 3.0)
        game.fx.debris(position, body_color, 6 if elite else 4)
        game.fx.smoke(position, 2 if not elite else 4, body_color.darkened(0.35))
        # 击杀“爆开”的双层特效：亮块 + 冲击环
        game.fx.burst(position, Color(1.0, 0.95, 0.80), 6, 90.0, 6.5)
        game.fx.ring(position, body_color, radius * 2.8, 0.26)
        game.play_sfx("hit")
        # 爆裂词缀：死亡时再炸一圈，逼玩家别在精英尸体边上站着
        if affix == "volatile":
            game.affix_blast(position, 96.0, 58.0, 22.0)
        # 剧毒词缀：尸体化成一滩毒雾，别踩着它捡东西
        if affix == "venom":
            game.spawn_zone("poison", position, 92.0, 4.2, Color(0.58, 0.96, 0.40))
    queue_free()


## v17：分裂成两只同种小怪（非精英、继承本层血量倍率），清房计数同步 +1 × 2
func _split_children() -> void:
    for i in 2:
        var ang := TAU * float(i) / 2.0 + randf_range(-0.35, 0.35)
        var p: Vector2 = position + Vector2(cos(ang), sin(ang)) * (radius + 14.0)
        var r: Rect2 = GameConfig.ROOM_RECT.grow(-radius - 10.0)
        p.x = clampf(p.x, r.position.x, r.end.x)
        p.y = clampf(p.y, r.position.y, r.end.y)
        game.spawn_enemy(kind, p)
        game.enemies_left += 1
    game.fx.ring(position, affix_color, radius * 1.6, 0.32)


func _draw() -> void:
    var col := body_color.lerp(Color.WHITE, flash * 0.9)
    if freeze_t > 0.0:
        col = col.lerp(Color(0.62, 0.90, 1.0), 0.32)
    if shock_flash > 0.0:
        col = col.lerp(Color(0.88, 0.96, 1.0), shock_flash * 0.40)

    draw_circle(Vector2(0.0, radius * 0.55), radius * 0.92, Color(0, 0, 0, 0.22))

    if elite:
        var aura := body_color
        aura.a = 0.18 + 0.10 * sin(wobble * 2.0)
        draw_circle(Vector2.ZERO, radius + 9.0, aura)

    # 结盾者的护盾：一圈淡蓝，先破盾才有伤害
    if shield > 0.0:
        draw_circle(Vector2.ZERO, radius + 7.0, Color(0.45, 0.82, 0.98, 0.10 + 0.06 * sin(wobble * 3.0)))
        draw_arc(Vector2.ZERO, radius + 7.0, 0.0, TAU, 28, Color(0.55, 0.88, 1.0, 0.82), 2.2, true)

    # 咒缚者读条：紫色预警圈逐渐收紧，圈内就是减速区
    if hex_charge > 0.0:
        var hk: float = clampf(1.0 - hex_charge / 0.7, 0.0, 1.0)
        draw_circle(Vector2.ZERO, hex_r, Color(0.66, 0.44, 0.98, 0.05))
        draw_arc(Vector2.ZERO, hex_r, 0.0, TAU, 44, Color(0.75, 0.52, 1.0, 0.30 + 0.45 * hk), 2.5, true)
        draw_arc(Vector2.ZERO, hex_r * hk, 0.0, TAU, 44, Color(0.86, 0.66, 1.0, 0.85), 4.0, true)

    # 蓄力 / 自爆 / 瞄准预警
    if charge_state == 1 or fuse > 0.0:
        var warn := 1.0 - absf(sin(wobble * 3.0))
        draw_arc(Vector2.ZERO, radius + 12.0, 0.0, TAU, 30, Color(1, 1, 1, 0.35 + 0.4 * warn), 3.0, true)
    if telegraph > 0.0:
        draw_line(Vector2.ZERO, telegraph_dir * 900.0, Color(1.0, 0.4, 0.4, 0.35), 1.5, true)

    var flip := false
    if player != null:
        flip = player.position.x < position.x
    var size := maxf(radius * 4.2, 82.0)
    var frame_n := int(anim_phase) % 4
    if charge_state == 1 or fuse > 0.0 or telegraph > 0.0:
        frame_n = 1          # 蓄力 / 自爆 / 瞄准：统一用压扁帧当“前摇”
    # v15：贴图只吃很轻的主题色（0.20），保住立绘本身的配色；元素状态仍靠 col 叠上去
    var art_tint := Color(1.0, 1.0, 1.0, col.a).lerp(col, 0.20)
    if not GameArt.blit_frame(self, art_id, "f", frame_n, Vector2.ZERO, size, art_tint, flip):
        if not GameArt.blit_flip(self, art_id, Vector2.ZERO, size, art_tint, flip):
            _draw_fallback(col)

    # ---- 精英标记画在立绘之上，否则金环与词缀徽记会被贴图整个盖掉 ----
    if elite:
        draw_arc(Vector2.ZERO, radius + 11.0, 0.0, TAU, 30, Color(1.0, 0.85, 0.35, 0.50), 2.0, true)
        if affix != "":
            var ip := Vector2(radius * 0.92, -radius - 22.0)
            var pts := PackedVector2Array([
                ip + Vector2(0, -6.4), ip + Vector2(5.6, 0),
                ip + Vector2(0, 6.4), ip + Vector2(-5.6, 0),
            ])
            draw_colored_polygon(pts, affix_color)
            var ol := PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]])
            draw_polyline(ol, Color(1, 1, 1, 0.85), 1.4, true)

    # ---- 状态光环 ----
    if burn_t > 0.0:
        var fa: float = 0.30 + 0.20 * sin(wobble * 7.0)
        draw_circle(Vector2.ZERO, radius + 3.0, Color(1.0, 0.45, 0.18, 0.10))
        for i in 2:
            var fx0 := Vector2(sin(wobble * 5.0 + float(i) * 2.4) * radius * 0.5, -radius - 2.0)
            draw_circle(fx0, 2.6, Color(1.0, 0.62, 0.22, fa))
            draw_circle(fx0 + Vector2(0, -3.0), 1.4, Color(1.0, 0.90, 0.50, fa))

    if poison_t > 0.0:
        for i in poison_stacks:
            var pa: float = wobble * 1.6 + TAU * float(i) / float(maxi(1, poison_stacks))
            var pp := Vector2(cos(pa), sin(pa)) * (radius + 4.0)
            draw_circle(pp, 2.2, Color(0.58, 0.96, 0.40, 0.55))

    if freeze_t > 0.0:
        draw_arc(Vector2.ZERO, radius + 5.0, 0.0, TAU, 30, Color(0.62, 0.92, 1.0, 0.55), 2.0, true)
        for i in 3:
            var a := wobble * 0.8 + TAU * float(i) / 3.0
            var p1 := Vector2(cos(a), sin(a)) * (radius + 2.0)
            var p2 := Vector2(cos(a), sin(a)) * (radius + 8.0)
            draw_line(p1, p2, Color(0.80, 0.96, 1.0, 0.55), 1.5, true)

    # 小血条（受伤后才显示）
    if hp < max_hp and not elite:
        var w := radius * 2.2
        var p := clampf(hp / max_hp, 0.0, 1.0)
        var hy := -radius - 12.0
        draw_rect(Rect2(-w * 0.5, hy, w, 4.0), Color(0, 0, 0, 0.55))
        draw_rect(Rect2(-w * 0.5, hy, w * p, 4.0), Color(0.95, 0.35, 0.40))


## 没有贴图时的老画法：多边形 + 两只眼睛
func _draw_fallback(col: Color) -> void:
    if behavior == "chase" or behavior == "ranged":
        draw_circle(Vector2.ZERO, radius, col)
        draw_arc(Vector2.ZERO, radius, 0.0, TAU, 24, Color(0.05, 0.05, 0.08, 0.6), 2.0, true)
        if behavior == "ranged":
            draw_arc(Vector2.ZERO, radius + 5.0, 0.0, TAU, 26,
                    Color(body_color.r, body_color.g, body_color.b, 0.40), 1.5, true)
    else:
        var pts := _body_polygon()
        draw_colored_polygon(pts, col)
        var outline := pts.duplicate()
        outline.append(pts[0])
        draw_polyline(outline, Color(0.05, 0.05, 0.08, 0.65), 2.0, true)

    var eye := radius * 0.30
    var look := Vector2(0.0, -eye * 0.3)
    if player != null:
        var dir: Vector2 = (player.position - position).normalized()
        look += dir * eye * 0.35
    draw_circle(Vector2(-eye, 0) + look, radius * 0.17, Color(0.05, 0.05, 0.08))
    draw_circle(Vector2(eye, 0) + look, radius * 0.17, Color(0.05, 0.05, 0.08))


## 不同行为用不同多边形，让玩家一眼看出这是什么怪
func _body_polygon() -> PackedVector2Array:
    match behavior:
        "ward":
            return _ngon(6, radius, PI / 6.0)
        "hex":
            return _ngon(5, radius * 1.10, wobble * 0.15)
        "charge":
            var ang := 0.0
            if player != null:
                ang = (player.position - position).angle()
            return _ngon(3, radius * 1.18, ang)
        "explode":
            return _star(5, radius * 1.05, radius * 0.58, wobble)
        "snipe":
            return _ngon(4, radius * 1.12, 0.0)
        "summon":
            return _ngon(4, radius * 1.08, PI * 0.25)
        "orbit":
            return _ngon(6, radius, wobble * 0.3)
        "tank":
            return _ngon(8, radius, PI / 8.0)
    return _ngon(6, radius, 0.0)


func _ngon(n: int, r: float, rot: float) -> PackedVector2Array:
    var pts := PackedVector2Array()
    for i in n:
        var a := rot + TAU * float(i) / float(n)
        pts.append(Vector2(cos(a), sin(a)) * r)
    return pts


func _star(n: int, ro: float, ri: float, rot: float) -> PackedVector2Array:
    var pts := PackedVector2Array()
    for i in n * 2:
        var a := rot + TAU * float(i) / float(n * 2)
        var rr: float = ro if i % 2 == 0 else ri
        pts.append(Vector2(cos(a), sin(a)) * rr)
    return pts
