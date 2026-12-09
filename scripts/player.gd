extends CharacterBody2D
## 玩家：移动、瞄准、射击、冲刺、主动技能，以及全部成长属性。

const BODY_RADIUS := 11.0
const ART_SIZE := 80.0          # v15：新立绘细节多，从 72 提到 80 让轮廓和武器看得清
const HAND_X := 20.0
const HAND_Y := 15.0
const MUZZLE := 26.0
const DASH_SPEED := 780.0
const DASH_TIME := 0.13
const DASH_CD := 1.00
# ---- 耐力（体力）：闪避冲刺与位移技能消耗，脱战短暂停顿后自动回复 ----
const STAMINA_DASH := 18.0
const STAMINA_MOVE_SKILL := 26.0
const STAMINA_REGEN := 30.0
const STAMINA_DELAY := 0.9
const TURRET_SCENE := preload("res://scenes/turret.tscn")

var game = null
var character: Dictionary = {}
var weapon: Dictionary = {}
var weapon_id := "pistol"
# ---- v17：祭坛淬炼 ----
var weapon_element := ""      # 淬炼附上的元素，非空时覆盖武器自带元素
var forge_level := 0          # 层数：每层伤害 +12%、射速 +6%，最多 3 层
var anim_t := 0.0
var run_phase := 0.0          # 跑步帧相位：跟位移绑定，脚不打滑
var idle_phase := 0.0

# ---- 基础 ----
var max_hp := 100.0
var hp := 100.0
var max_shield := 50.0
var shield := 50.0
var max_energy := 100.0
var energy := 100.0
var max_stamina := 100.0
var stamina := 100.0
var stamina_regen_delay := 0.0
var speed := 230.0
var slow_timer := 0.0
var slow_mult := 1.0
# v26：同一帧里可能有好几块元素地板同时喊“减速”，只取最慢的那块
var zone_mult := 1.0
var zone_frame := -1

# ---- 成长 ----
var dmg_mult := 1.0
var rate_mult := 1.0
var move_mult := 1.0
var pact_rate := 1.0
var crit_chance := 0.05
var crit_mult := 2.0
var bullet_speed_mult := 1.0
var bullet_size_mult := 1.0
var lifesteal := 0.0
var explode_on_kill := 0.0
var energy_regen_mult := 1.0
var skill_cd_mult := 1.0
var pierce_bonus := 0
var multishot := 0
var armor := 0.0
var vampire := 0.0
var upgrades := {}
var tag_counts := {}
var set_level := {}
var rage_timer := 0.0
var haste_timer := 0.0

# ---- v7：元素 / 狂热 / 反击 ----
var burn_mult := 1.0
var freeze_mult := 1.0
var poison_mult := 1.0
var poison_max := 3
var shock_chain := 0
var shock_dmg_mult := 1.0
var ice_vuln := 0.0
var burst_mult := 1.0
var burst_radius_mult := 1.0
var turret_mult := 1.0
var frenzy_t := 0.0
var frenzy_level := 0
var swap_haste := 0.0
var shield_break_cd := 0.0
## v15：完美闪避后的短时增伤窗口，鼓励玩家往弹幕缝里钻
var dodge_buff_t := 0.0
var afterimages: Array = []
var art_id := ""

# ---- 双武器槽 ----
var weapons: Array = []
var slot := 0

# ---- 完美闪避 ----
var dodge_cd := 0.0
var dodge_used := false

# ---- 运行时 ----
var aim := Vector2.RIGHT
var fire_cd := 0.0
var skill_timer := 0.0
var invuln := 0.0
var since_hit := 99.0
var flash := 0.0
var recoil := 0.0
var dash_time := 0.0
var dash_dir := Vector2.ZERO
var charging := false
var charge_hits: Array = []
var muzzle := 0.0


func _ready() -> void:
    add_to_group("player")


func setup(ch: Dictionary) -> void:
    character = ch
    art_id = "player_" + str(ch.get("id", "knight"))
    max_hp = ch["hp"]
    hp = max_hp
    max_shield = ch["shield"]
    shield = max_shield
    max_energy = ch["energy"]
    energy = max_energy
    max_stamina = float(ch.get("stamina", 100.0))
    stamina = max_stamina
    stamina_regen_delay = 0.0
    speed = ch["speed"]

    # 每局重开都从干净的成长状态起步
    dmg_mult = 1.0
    rate_mult = 1.0
    move_mult = 1.0
    crit_chance = 0.05
    crit_mult = 2.0
    bullet_speed_mult = 1.0
    bullet_size_mult = 1.0
    lifesteal = 0.0
    explode_on_kill = 0.0
    energy_regen_mult = 1.0
    skill_cd_mult = 1.0
    pierce_bonus = 0
    multishot = 0
    armor = 0.0
    vampire = 0.0
    upgrades.clear()
    tag_counts.clear()
    set_level.clear()
    burn_mult = 1.0
    freeze_mult = 1.0
    poison_mult = 1.0
    poison_max = 3
    shock_chain = 0
    shock_dmg_mult = 1.0
    ice_vuln = 0.0
    burst_mult = 1.0
    burst_radius_mult = 1.0
    turret_mult = 1.0
    frenzy_t = 0.0
    frenzy_level = 0
    swap_haste = 0.0
    shield_break_cd = 0.0
    afterimages.clear()

    # 角色特长：把四个人的底子拉开，而不只是血量不同
    var perk: Dictionary = ch.get("perk", {})
    if perk.has("armor"):
        armor = float(perk["armor"])
    if perk.has("energy_regen"):
        energy_regen_mult = float(perk["energy_regen"])
    if perk.has("crit"):
        crit_chance += float(perk["crit"])
    if perk.has("turret"):
        turret_mult = float(perk["turret"])

    weapons.clear()
    slot = 0
    weapons.append(str(ch["start_weapon"]))
    _sync_weapon()


func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
        use_skill()
    elif event is InputEventKey and event.pressed and not event.echo:
        if event.keycode == KEY_K:
            use_skill()
        elif event.keycode == KEY_Q:
            if switch_weapon() and game != null:
                game.play_sfx("ui")
                game.fx.ring(global_position, GameConfig.C_ENERGY, 40.0, 0.25)


# ============================================================
#  每帧
# ============================================================

func _physics_process(delta: float) -> void:
    if game == null or game.player != self:
        return
    if game.state != "playing":
        velocity = Vector2.ZERO
        return

    invuln = maxf(0.0, invuln - delta)
    fire_cd = maxf(0.0, fire_cd - delta)
    skill_timer = maxf(0.0, skill_timer - delta)
    dodge_cd = maxf(0.0, dodge_cd - delta)
    slow_timer = maxf(0.0, slow_timer - delta)
    frenzy_t = maxf(0.0, frenzy_t - delta)
    swap_haste = maxf(0.0, swap_haste - delta)
    shield_break_cd = maxf(0.0, shield_break_cd - delta)
    dodge_buff_t = maxf(0.0, dodge_buff_t - delta)
    since_hit += delta
    flash = maxf(0.0, flash - delta * 5.0)
    recoil = maxf(0.0, recoil - delta * 12.0)
    muzzle = maxf(0.0, muzzle - delta * 14.0)
    anim_t += delta * (9.0 if velocity.length() > 20.0 else 2.2)

    # 序列帧相位：跑步帧按走过的距离推进（每 30px 一帧，四帧一个循环），
    # 待机帧按时间推进。位移绑定保证脚不打滑。
    if velocity.length() > 20.0:
        run_phase += velocity.length() * delta / 30.0
        idle_phase = 0.0
    else:
        idle_phase += delta * 2.4

    # 冲刺残影：只留最近 500 毫秒的 8 个采样
    if not afterimages.is_empty():
        var live: Array = []
        for a in afterimages:
            a["life"] -= delta
            if a["life"] > 0.0:
                live.append(a)
        afterimages = live
    if dash_time > 0.0 and game != null:
        afterimages.append({"pos": global_position, "flip": aim.x < 0.0, "life": 0.26, "max": 0.26})
        if afterimages.size() > 10:
            afterimages.pop_front()

    _regen(delta)

    var to_mouse: Vector2 = get_global_mouse_position() - global_position
    if to_mouse.length() > 1.0:
        aim = to_mouse.normalized()

    if dash_time > 0.0:
        dash_time -= delta
        velocity = dash_dir * DASH_SPEED
        _check_dodge()
        if charging:
            _charge_touch()
        if dash_time <= 0.0:
            # 冲刺结束恢复实体碰撞；冲刺中只挡墙，允许从怪堆里穿出去
            collision_mask = GameConfig.LAYER_WALL | GameConfig.LAYER_ENEMY
    else:
        var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
        var pace: float = slow_mult if slow_timer > 0.0 else 1.0
        if frenzy_t > 0.0:
            pace *= 1.0 + 0.05 * float(frenzy_level)
        velocity = input * speed * move_mult * pace
        if Input.is_action_just_pressed("dash") and dash_time <= 0.0:
            _start_dash(input)

    move_and_slide()
    _clamp_position()

    if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_key_pressed(KEY_J):
        _try_fire()

    queue_redraw()


func _regen(delta: float) -> void:
    if since_hit > 2.5 and shield < max_shield:
        shield = minf(max_shield, shield + 16.0 * delta)
    # 能量是“持续输出”的门槛，回得太快等于没有门槛：v13 起从 7/s 降到 4.2/s
    # v14：楼层词缀可以改这条线（奥能潮汐 +70%），让每层的节奏不一样
    var emod := 1.0
    if game != null:
        emod = game.mod_v("energy")
    if energy < max_energy:
        energy = minf(max_energy, energy + 4.2 * energy_regen_mult * emod * delta)
    # 耐力：花掉后停 STAMINA_DELAY 秒才开始回，回速固定，不吃能量回复加成
    if stamina_regen_delay > 0.0:
        stamina_regen_delay -= delta
    elif stamina < max_stamina:
        stamina = minf(max_stamina, stamina + STAMINA_REGEN * delta)


## 花体力：不够就返回 false，动作不生效、不进技能冷却
func _spend_stamina(n: float) -> bool:
    if stamina < n:
        if game != null:
            game.hint_msg("体力不足", 0.8)
            game.play_sfx("ui")
        return false
    stamina -= n
    stamina_regen_delay = STAMINA_DELAY
    return true


func add_stamina(n: float) -> void:
    stamina = minf(max_stamina, stamina + n)


## v13：完美闪避的护盾回流。只补护盾，不越过上限，也不触发“护盾充满”那类特效
func add_shield(n: float) -> void:
    shield = minf(max_shield, shield + n)


func _start_dash(input: Vector2) -> void:
    if not _spend_stamina(STAMINA_DASH):
        return
    dash_dir = input.normalized() if input != Vector2.ZERO else aim
    dash_time = DASH_TIME
    invuln = maxf(invuln, DASH_TIME + 0.06)
    dodge_used = false
    # 冲刺只与墙碰撞：无敌帧要能真的从怪堆里穿出去
    collision_mask = GameConfig.LAYER_WALL
    game.fx.burst(global_position, GameConfig.C_ENERGY, 8, 150.0, 2.0)


## 冲刺时贴着敌弹擦过去 → 完美闪避（子弹时间 + 回能），每次冲刺只算一次
func _check_dodge() -> void:
    if dodge_used or dodge_cd > 0.0 or game == null:
        return
    for b in get_tree().get_nodes_in_group("bullet"):
        if not is_instance_valid(b):
            continue
        if bool(b.from_player):
            continue
        if global_position.distance_to(b.global_position) < 36.0:
            dodge_used = true
            dodge_cd = 1.2
            game.perfect_dodge()
            return


## 允许略微走出房间边缘（好让主控判定换房间），但不能飞出屏幕
func _clamp_position() -> void:
    var r := GameConfig.ROOM_RECT
    position.x = clampf(position.x, r.position.x - 42.0, r.end.x + 42.0)
    position.y = clampf(position.y, r.position.y - 42.0, r.end.y + 42.0)


# ============================================================
#  射击
# ============================================================

func _try_fire() -> void:
    if fire_cd > 0.0 or game == null:
        return

    var cost: float = weapon["energy"]
    if energy < cost:
        return
    energy -= cost

    # 连杀狂热 / 切枪加速 / 祭坛淬炼都作用在射速上，和永久强化乘算
    var rate_bonus := 1.0
    if frenzy_t > 0.0:
        rate_bonus *= 1.0 + 0.10 * float(frenzy_level)
    if swap_haste > 0.0:
        rate_bonus *= 1.22
    rate_bonus *= 1.0 + 0.06 * float(forge_level)
    rate_bonus *= pact_rate
    fire_cd = float(weapon["rate"]) / maxf(0.1, rate_mult * rate_bonus)

    var crit := randf() < clampf(crit_chance + float(weapon.get("crit_bonus", 0.0)), 0.0, 0.9)
    var dmg: float = float(weapon["dmg"]) * dm() * (1.0 + 0.12 * float(forge_level))
    if crit:
        dmg *= crit_mult

    var n: int = int(weapon["count"]) + multishot
    var spread := deg_to_rad(float(weapon["spread"]))
    if n > 1:
        spread = maxf(spread, deg_to_rad(6.0))
    var base := aim.angle()
    var el := weapon_element if weapon_element != "" else str(weapon.get("element", ""))
    var muzzle_origin := global_position + _hand_offset(aim.x < 0.0)

    var stats := {
        "speed": float(weapon["speed"]) * bullet_speed_mult,
        "radius": float(weapon["radius"]) * bullet_size_mult,
        "color": weapon["color"],
        "pierce": int(weapon["pierce"]) + pierce_bonus,
        "behavior": weapon["behavior"],
        "life": float(weapon["life"]),
        "element": el,
        "wid": weapon_id,
        "chain": int(weapon.get("chain", 0)) + (shock_chain if el == "shock" else 0),
        "blast": float(weapon.get("blast", 0.0)),
        "burn": burn_mult,
        "freeze": freeze_mult,
        "poison": poison_mult,
        "poison_max": poison_max,
        "shock_dmg": shock_dmg_mult,
        "ice_vuln": ice_vuln,
    }

    for i in n:
        var a := base
        if n > 1:
            var t := float(i) / float(n - 1) - 0.5
            a = base + spread * t * 2.0 + randf_range(-0.02, 0.02)
        else:
            a = base + randf_range(-spread, spread)
        var d := Vector2(cos(a), sin(a))
        game.spawn_bullet(muzzle_origin + d * MUZZLE, d, stats, true, dmg, crit,
                int(stats["chain"]))

    recoil = 1.0
    muzzle = 1.0
    game.fx.muzzle(muzzle_origin + aim * MUZZLE, aim, weapon["color"], weapon_id)
    game.fx.spark(muzzle_origin + aim * (MUZZLE - 2.0), weapon["color"], 3, 190.0, aim, 0.55)
    game.play_sfx(_shoot_sfx())
    game.shake(0.8)


func _shoot_sfx() -> String:
    match weapon_id:
        "pistol", "smg", "gatling":
            return "shoot_pistol"
        "laser", "chain", "homing", "boomerang", "flamer":
            return "shoot_laser"
    return "shoot_heavy"


func set_weapon(id: String) -> void:
    if not GameData.WEAPONS.has(id):
        return
    weapons = [id]
    slot = 0
    _sync_weapon()


## 捡枪：槽没满就收下，满了就替换当前槽，返回被丢掉的武器 id（没丢返回空串）
func acquire_weapon(id: String) -> String:
    if not GameData.WEAPONS.has(id):
        return ""
    var idx := weapons.find(id)
    if idx >= 0:
        slot = idx
        _sync_weapon()
        return ""
    if weapons.size() < 2:
        weapons.append(id)
        slot = weapons.size() - 1
        _sync_weapon()
        return ""
    var old: String = str(weapons[slot])
    weapons[slot] = id
    _sync_weapon()
    return old


func switch_weapon() -> bool:
    if weapons.size() <= 1:
        return false
    slot = (slot + 1) % weapons.size()
    _sync_weapon()
    swap_haste = 0.9
    return true


func _sync_weapon() -> void:
    if weapons.is_empty():
        return
    weapon_id = str(weapons[slot])
    weapon = GameData.WEAPONS[weapon_id]


func weapon_name() -> String:
    return str(weapon.get("name", "空手"))


func weapon_rarity() -> String:
    return str(weapon.get("rarity", "common"))


# ============================================================
#  技能
# ============================================================

func skill_ready() -> bool:
    return skill_timer <= 0.0


func skill_ratio() -> float:
    var total: float = float(character.get("skill_cd", 6.0)) * skill_cd_mult
    if total <= 0.01:
        return 1.0
    return clampf(1.0 - skill_timer / total, 0.0, 1.0)


func use_skill() -> void:
    if game == null or game.state != "playing" or not skill_ready():
        return
    var sk := str(character["skill"])
    # 位移类技能（骑士冲锋 / 刺客影袭）额外吃耐力；站桩与召唤类不耗
    if sk == "charge" or sk == "blink":
        if not _spend_stamina(STAMINA_MOVE_SKILL):
            return
    skill_timer = float(character["skill_cd"]) * skill_cd_mult
    match sk:
        "charge":
            _skill_charge()
        "nova":
            _skill_nova()
        "blink":
            _skill_blink()
        "turret":
            _skill_turret()
    game.play_sfx("skill")
    game.shake(5.0)


func _skill_charge() -> void:
    dash_dir = aim
    dash_time = 0.45
    charging = true
    charge_hits.clear()
    invuln = maxf(invuln, 0.55)
    # 冲锋技能同样只挡墙，不然会被怪群卡住
    collision_mask = GameConfig.LAYER_WALL
    game.fx.burst(global_position, character["color"], 16, 240.0, 3.0)


func _charge_touch() -> void:
    for e in get_tree().get_nodes_in_group("enemy"):
        if not is_instance_valid(e) or charge_hits.has(e):
            continue
        # 冲锋的判定与子弹保持一致，跟着敌人的实际命中体积走
        var hit_r: float = float(e.get("hit_radius")) if e.get("hit_radius") != null else float(e.radius)
        if position.distance_to(e.position) < 30.0 + hit_r:
            charge_hits.append(e)
            e.take_damage(45.0 * dm(), dash_dir)
            game.fx.burst(e.position, character["color"], 10, 200.0, 2.5)
            game.hitstop(0.05)
    if dash_time <= 0.0:
        charging = false


func _skill_nova() -> void:
    var stats := {
        "speed": 520.0 * bullet_speed_mult,
        "radius": 6.0 * bullet_size_mult,
        "color": character["color"],
        "pierce": 1 + pierce_bonus,
        "behavior": "normal",
        "life": 0.9,
    }
    var n := 26
    for i in n:
        var a := TAU * float(i) / float(n)
        var d := Vector2(cos(a), sin(a))
        game.spawn_bullet(global_position + d * 20.0, d, stats, true, 20.0 * dm(), false)
    game.fx.ring(global_position, character["color"], 120.0, 0.45)


func _skill_blink() -> void:
    var target: Vector2 = get_global_mouse_position()
    var dir := (target - global_position)
    if dir.length() > 300.0:
        dir = dir.normalized() * 300.0
    var dest := global_position + dir
    dest.x = clampf(dest.x, GameConfig.ROOM_RECT.position.x + 20.0, GameConfig.ROOM_RECT.end.x - 20.0)
    dest.y = clampf(dest.y, GameConfig.ROOM_RECT.position.y + 20.0, GameConfig.ROOM_RECT.end.y - 20.0)

    game.fx.burst(global_position, character["color"], 14, 180.0, 2.5)
    global_position = dest
    game.fx.ring(dest, character["color"], 110.0, 0.4)
    game.fx.burst(dest, character["color"], 18, 260.0, 3.0)

    for e in get_tree().get_nodes_in_group("enemy"):
        if not is_instance_valid(e):
            continue
        var dist: float = dest.distance_to(e.position)
        if dist < 110.0:
            e.take_damage(60.0 * dm(), (e.position - dest).normalized())
    game.hitstop(0.06)


func _skill_turret() -> void:
    var t = TURRET_SCENE.instantiate()
    game.turrets.add_child(t)
    t.global_position = global_position + aim * 40.0
    t.setup(game, 12.0, 4.0, 9.0 * dm() * turret_mult)


# ============================================================
#  受伤 / 治疗
# ============================================================

## 被咒缚者的减速波命中：移速打折，跑位变钝
func apply_slow(dur: float, mult := 0.62) -> void:
    slow_timer = maxf(slow_timer, dur)
    slow_mult = mult
    if game != null:
        game.fx.ring(global_position, Color(0.68, 0.48, 0.98), 44.0, 0.35)


## v17：踩在元素地板上的移速（每帧续一小段，不打减速环特效）
func zone_speed(mult: float) -> void:
    slow_timer = maxf(slow_timer, 0.20)
    # v26：冰面叠毒沼这种多块地板重叠，取最限制的那块——原来是“最后调用的那块”，
    # 从慢地板走进快地板反而提速，像减速被甩掉了。按渲染帧重置累计，跨帧不串味
    var f := Engine.get_process_frames()
    if f != zone_frame:
        zone_frame = f
        zone_mult = 1.0
    zone_mult = minf(zone_mult, mult)
    slow_mult = zone_mult


func take_damage(amount: float, from_dir: Vector2 = Vector2.ZERO) -> void:
    if invuln > 0.0 or game == null or game.state != "playing":
        return

    invuln = 0.42
    since_hit = 0.0
    flash = 1.0
    if from_dir != Vector2.ZERO:
        game.flash_hurt(-from_dir)

    var dmg: float = amount * (1.0 - armor) * float(game.mod_v("enemy_dmg"))
    var remain := dmg
    game.damage_taken += dmg
    game.on_player_damaged()
    var had_shield := shield > 0.0
    if shield > 0.0:
        var absorbed := minf(shield, remain)
        shield -= absorbed
        remain -= absorbed
    hp -= remain

    # 护盾被打碎 → 反冲冲击：清出一点空间，也让“堆护盾”有反打价值
    if had_shield and shield <= 0.0 and shield_break_cd <= 0.0:
        shield_break_cd = 3.5
        game.shield_break(global_position)

    if from_dir != Vector2.ZERO:
        position += from_dir * 4.0

    game.shake(9.0)
    game.hitstop(0.05)
    game.play_sfx("hurt")
    game.fx.burst(global_position, Color(1.0, 0.5, 0.45), 8, 180.0, 2.0)

    if hp <= 0.0:
        hp = 0.0
        game.on_player_died()


func heal(n: float) -> void:
    hp = minf(max_hp, hp + n)


func add_energy(n: float) -> void:
    energy = minf(max_energy, energy + n)


## 实时伤害乘子：永久强化 × 完美闪避的短时增伤
func dm() -> float:
    return dmg_mult * (1.25 if dodge_buff_t > 0.0 else 1.0)


func on_kill() -> void:
    if lifesteal > 0.0:
        heal(lifesteal)


func on_crit_hit() -> void:
    if vampire > 0.0:
        heal(vampire)


## 连杀狂热：5 / 10 / 20 连杀各触发一档，短时间攻速与移速加成
func trigger_frenzy(level: int) -> void:
    frenzy_level = maxi(frenzy_level, level)
    frenzy_t = 6.0
    add_energy(10.0)
    if game != null:
        game.fx.ring(global_position, Color(1.0, 0.72, 0.35), 70.0, 0.4)
        game.fx.spark(global_position, Color(1.0, 0.80, 0.40), 14, 240.0)


# ============================================================
#  强化
# ============================================================

## 同系强化每凑满 3 个，触发一次共鸣奖励
func _check_set(tag: String) -> void:
    tag_counts[tag] = int(tag_counts.get(tag, 0)) + 1
    var n: int = int(tag_counts[tag])
    if n % 3 != 0:
        return
    set_level[tag] = int(set_level.get(tag, 0)) + 1
    match tag:
        "attack":
            dmg_mult *= 1.10
        "survive":
            max_shield += 20.0
            shield = max_shield
        "mobility":
            move_mult *= 1.08
        "special":
            max_energy += 25.0
            energy = max_energy
    if game != null:
        game.on_set_bonus(tag, n)


func apply_upgrade(id: String) -> void:
    _check_set(GameData.upgrade_tag(id))
    upgrades[id] = upgrade_level(id) + 1
    match id:
        "dmg":
            dmg_mult *= 1.20
        "rate":
            rate_mult *= 1.18
        "speed":
            move_mult *= 1.12
        "max_hp":
            max_hp += 30.0
            hp = minf(max_hp, hp + 30.0)
        "shield":
            max_shield += 25.0
            shield = max_shield
        "energy":
            max_energy += 35.0
            energy = max_energy
        "energy_regen":
            energy_regen_mult *= 1.60
        "crit":
            crit_chance = minf(0.85, crit_chance + 0.12)
        "crit_dmg":
            crit_mult += 0.60
        "bullet_speed":
            bullet_speed_mult *= 1.25
        "bullet_size":
            bullet_size_mult *= 1.30
        "lifesteal":
            lifesteal += 3.0
        "skill_cd":
            skill_cd_mult *= 0.78
        "pierce":
            pierce_bonus += 1
        "explode_kill":
            explode_on_kill = maxf(explode_on_kill, 60.0)
        "armor":
            armor = minf(0.6, armor + 0.12)
        "multishot":
            multishot += 1
        "vampire":
            vampire += 2.0
        "burn_up":
            burn_mult *= 1.70
        "ice_up":
            freeze_mult *= 1.45
            ice_vuln = minf(0.30, ice_vuln + 0.15)
        "poison_up":
            poison_mult *= 1.35
            poison_max = mini(4, poison_max + 1)
        "shock_up":
            shock_chain += 1
            shock_dmg_mult *= 1.15
        "shield_burst":
            burst_mult *= 1.80
            burst_radius_mult *= 1.30


func upgrade_level(id: String) -> int:
    return int(upgrades.get(id, 0))


# ============================================================
#  绘制
# ============================================================

func _draw() -> void:
    var base_color: Color = character.get("color", GameConfig.C_GOLD.lerp(Color.WHITE, 0.0))
    var col := base_color
    if flash > 0.0:
        col = col.lerp(Color.WHITE, flash * 0.9)
    if invuln > 0.0 and dash_time <= 0.0:
        col.a = 0.55

    # 落地阴影 + 外圈微光，让角色有“站住”的感觉
    draw_set_transform(Vector2(0.0, BODY_RADIUS * 0.72), 0.0, Vector2(1.0, 0.45))
    draw_circle(Vector2.ZERO, BODY_RADIUS * 1.15, Color(0, 0, 0, 0.25))
    draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

    var flip: bool = aim.x < 0.0

    # 冲刺残影：一排越往后越淡的同款贴图（平铺视角，只翻转不旋转）
    for a in afterimages:
        var k: float = clampf(float(a["life"]) / float(a["max"]), 0.0, 1.0)
        var c := Color(1.0, 1.0, 1.0, k * 0.30)
        GameArt.blit_flip(self, art_id, (a["pos"] as Vector2) - global_position,
                ART_SIZE, c, bool(a.get("flip", false)))

    var aura := base_color
    aura.a = 0.10
    draw_circle(Vector2.ZERO, BODY_RADIUS + 15.0, aura)

    # 护盾环
    if shield > 0.0:
        var sh := GameConfig.C_SHIELD
        sh.a = 0.20 + 0.15 * (shield / maxf(1.0, max_shield))
        draw_circle(Vector2.ZERO, BODY_RADIUS + 6.0, sh)
        draw_arc(Vector2.ZERO, BODY_RADIUS + 6.0, 0.0, TAU, 28, Color(0.45, 0.75, 1.0, 0.55), 2.0, true)

    # v15：完美闪避的增伤窗口，身上挂一圈跳动的金环，看得见还剩多久
    if dodge_buff_t > 0.0:
        var dk: float = clampf(dodge_buff_t / 3.0, 0.0, 1.0)
        var gc := Color(1.0, 0.85, 0.42, 0.35 + 0.30 * dk)
        draw_arc(Vector2.ZERO, BODY_RADIUS + 10.0, 0.0, TAU, 26, gc, 2.4, true)
        for i in 3:
            var ga: float = anim_t * 1.6 + TAU * float(i) / 3.0
            var gp := Vector2(cos(ga), sin(ga)) * (BODY_RADIUS + 10.0)
            draw_circle(gp, 2.6, Color(1.0, 0.93, 0.66, 0.75))

    var off := -aim * recoil * 3.0
    var moving: bool = velocity.length() > 20.0
    var bob := sin(anim_t) * (1.8 if moving else 0.7)
    off += Vector2(0.0, bob)

    # 序列帧：跑动四帧 / 待机两帧；缺帧时退回单张立绘
    var suffix := "run" if moving else "idle"
    var fn := (int(run_phase) % 4) if moving else (int(idle_phase) % 2)
    # v15：新立绘自带配色，贴图改用接近纯白的调制，只在受击时提亮，
    # 不再用角色主题色乘算（否则银甲会被压成土黄）
    var art_tint := Color(1.0, 1.0, 1.0, col.a)
    if flash > 0.0:
        art_tint = art_tint.lerp(Color(2.0, 2.0, 2.0), flash * 0.45)
    var drawn := GameArt.blit_frame(self, art_id, suffix, fn, off, ART_SIZE, art_tint, flip)
    if not drawn:
        drawn = GameArt.blit_flip(self, art_id, off, ART_SIZE, art_tint, flip)
    if not drawn:
        _draw_fallback(col)

    # 武器皮肤自带配色，同样只吃白色调制（保留无敌时的半透明）
    _draw_held_weapon(Color(1.0, 1.0, 1.0, col.a), flip, off)

    # 枪口火光：贴图负责枪身，这一团光负责“刚开过火”
    if muzzle > 0.0:
        var m: Color = weapon.get("color", Color.WHITE)
        m.a = muzzle
        draw_circle(_hand_offset(flip) + aim * MUZZLE, 5.0 * muzzle + 2.0, m)

    # 技能冷却时在脚下描一圈进度，就绪后交给 HUD 提示
    if character.has("skill"):
        var r := skill_ratio()
        if r < 1.0:
            draw_arc(Vector2.ZERO, BODY_RADIUS + 10.0, -PI * 0.5, -PI * 0.5 + TAU * r, 32,
                    Color(1, 1, 1, 0.25), 2.0, true)


## 手的位置：平铺视角下枪在身体一侧，朝左时镜像
func _hand_offset(flip: bool) -> Vector2:
    return Vector2(-HAND_X if flip else HAND_X, HAND_Y)


## 手上的武器：和地上掉落共用同一张 weapon_<id>.png
func _draw_held_weapon(mod: Color, flip: bool, off: Vector2) -> void:
    var wt := GameArt.weapon_tex(weapon_id)
    if wt == null:
        return
    var hand := _hand_offset(flip) + off
    var sy := -1.0 if flip else 1.0
    draw_set_transform(hand, aim.angle(), Vector2(1.0, sy))
    draw_texture_rect(wt, Rect2(-21.0, -19.5, 48.0, 24.0), false, mod)
    draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 没贴图时的老画法：保证删掉 art/ 之后依然是原来那个能玩的版本
func _draw_fallback(col: Color) -> void:
    draw_circle(Vector2.ZERO, BODY_RADIUS, col)
    draw_arc(Vector2.ZERO, BODY_RADIUS, 0.0, TAU, 22, Color(0.06, 0.06, 0.10), 2.0, true)
    var barrel := 26.0 - recoil * 7.0
    draw_line(aim * 8.0, aim * barrel, Color(0.85, 0.90, 1.0), 5.0, true)
