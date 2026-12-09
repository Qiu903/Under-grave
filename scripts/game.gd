extends Node2D
## 主控：状态机、房间流转、刷怪、掉落、商店、强化、音效、打击感。

const PLAYER_SCENE := preload("res://scenes/player.tscn")
const ENEMY_SCENE := preload("res://scenes/enemy.tscn")
const BOSS_SCENE := preload("res://scenes/boss.tscn")
const BULLET_SCENE := preload("res://scenes/bullet.tscn")
const PICKUP_SCENE := preload("res://scenes/pickup.tscn")
const BARREL_SCENE := preload("res://scenes/barrel.tscn")
const ZONE_SCRIPT := preload("res://scripts/zone.gd")
const TRAP_SCRIPT := preload("res://scripts/spike_trap.gd")
const FLOOR_SCRIPT := preload("res://scripts/floor_zone.gd")
const DUNGEON_SCRIPT := preload("res://scripts/dungeon.gd")

const SFX := {
    "shoot_pistol": preload("res://audio/shoot_pistol.wav"),
    "shoot_heavy": preload("res://audio/shoot_heavy.wav"),
    "shoot_laser": preload("res://audio/shoot_laser.wav"),
    "hit": preload("res://audio/hit.wav"),
    "explode": preload("res://audio/explode.wav"),
    "hurt": preload("res://audio/hurt.wav"),
    "pickup": preload("res://audio/pickup.wav"),
    "levelup": preload("res://audio/levelup.wav"),
    "door": preload("res://audio/door.wav"),
    "death": preload("res://audio/death.wav"),
    "boss": preload("res://audio/boss.wav"),
    "ui": preload("res://audio/ui.wav"),
    "skill": preload("res://audio/skill.wav"),
}

@onready var world: Node2D = $World
@onready var room_view: Node2D = $World/RoomView
@onready var room_physics: Node2D = $World/RoomPhysics
@onready var zones_layer: Node2D = $World/Zones
@onready var traps_layer: Node2D = $World/Traps
@onready var entities: Node2D = $World/Entities
@onready var fx: Node2D = $World/FX
@onready var turrets: Node2D = $World/Turrets
@onready var hud: Control = $HUD/Root
@onready var minimap: Control = $HUD/Minimap

var state := "menu"
var player = null
var dungeon = null
var current_cell := Vector2i.ZERO
var floor_index := 1
var total_floors := 3
var kills := 0
var gold := 0
var run_time := 0.0
# v27：结算页要回顾的两件事——这局签过哪些契约、走过哪些层的词缀
var run_pacts: Array = []
var run_mods: Array = []
# v28：只属于当前这一层的契约后果，叠在左上状态卡第三行，签完马上看得见
var floor_pacts: Array = []
var hint := ""
var hint_time := 0.0
var fade := 0.0
var fx_time := 0.0

var enemies_left := 0
var kills_since_upgrade := 0
var combo := 0
var combo_timer := 0.0
var best_combo := 0
var upgrade_options: Array = []
var hovered_card := -1
var hovered_char := -1
var chosen_char: Dictionary = {}

# ---- v14：元素反应 / 楼层词缀 / 本局统计 ----
var reactions := 0
var damage_dealt := 0.0
var damage_taken := 0.0
var rooms_cleared := 0
var floor_mod: Dictionary = {}

var best_floor := 0
var best_kills := 0
var total_runs := 0

# ---- v18：局外成长（魂火天赋，跨局保留） ----
var soul := 0
var perk_levels := {"vigor": 0, "edge": 0, "greed": 0}
var meta_gold_mult := 1.0
var last_soul_gain := 0
var _soul_banked := false
var hovered_perk := -1

var _pending_upgrade := false
var _exploding := false
var _slow_until := 0
var white_flash := 0.0
var endless := false

# ---- v20：局内悬赏（每层一条，换层重抽） ----
var bounty: Dictionary = {}
var bounty_val := 0
var bounty_done := false
var bounty_failed := false
var bounty_soul := 0
var bounty_count := 0
var bounty_dmg0 := 0.0
var floor_rooms := 0
var floor_time := 0.0
var chosen_index := 0

# ---- v4：压力与应变 ----
var room_time := 0.0
var enrage := 0.0
var hurt_dir := Vector2.ZERO
var hurt_t := 0.0

# ---- v5：交互 ----
var show_stats := false
var interact_text := ""
var _iact_kind := ""
var _iact_item: Dictionary = {}
var _iact_node = null
var music_on := true
var _music: AudioStreamPlayer = null
var _music_id := ""
# v25：工具场景（test_drive / shot_*）置真，存档走 save_test.cfg
var use_test_save := false
# v26：本房间的战场痕迹（血迹 / 焦痕）。清房不清、换房才清
var floor_marks: Array = []
const FLOOR_MARK_MAX := 40
var _hitstop_until := 0
var _shake := 0.0
var _shop_cd := 0.0
var _sfx_i := 0
var _players: Array = []
var _dead_handled := false

# ---- v18：隐藏宝库的裂痕墙 ----
const CRACK_PRICE := 40
var crack_broken := false


func _ready() -> void:
    randomize()
    # v25：截图 / 回归这些工具场景一律走独立存档，别把“开局 +1 局”算到玩家头上
    var cs := get_tree().current_scene
    if cs != null and not str(cs.scene_file_path).ends_with("main.tscn"):
        use_test_save = true
    _setup_input()
    _setup_audio()
    _setup_music()
    _load_save()

    fx.game = self
    room_view.game = self
    hud.game = self
    minimap.game = self
    var cur := get_node_or_null("HUD/Cursor")
    if cur != null:
        cur.game = self

    state = "menu"
    _play_music("dungeon")


# ============================================================
#  基础设施
# ============================================================

func _setup_audio() -> void:
    for i in 10:
        var p := AudioStreamPlayer.new()
        p.volume_db = -7.0
        add_child(p)
        _players.append(p)


## 两轨环境 BGM：地牢 / 首领。文件缺失时静默降级，不报错。
func _setup_music() -> void:
    _music = AudioStreamPlayer.new()
    _music.volume_db = -14.0
    _music.finished.connect(_on_music_finished)
    add_child(_music)


func _play_music(id: String) -> void:
    if _music == null or id == _music_id:
        return
    var path := "res://audio/bgm_%s.wav" % id
    if not ResourceLoader.exists(path):
        return
    var s = load(path)
    if s == null:
        return
    _music_id = id
    _music.stream = s
    if music_on:
        _music.play()


func _on_music_finished() -> void:
    if _music != null and _music.stream != null and music_on:
        _music.play()


func play_sfx(n: String) -> void:
    if _players.is_empty():
        return
    var s = SFX.get(n)
    if s == null:
        return
    var p: AudioStreamPlayer = _players[_sfx_i]
    _sfx_i = (_sfx_i + 1) % _players.size()
    p.stream = s
    p.play()


func _add_key(action: String, keys: Array) -> void:
    if not InputMap.has_action(action):
        InputMap.add_action(action)
    for k in keys:
        var ev := InputEventKey.new()
        ev.physical_keycode = k
        InputMap.action_add_event(action, ev)


func _setup_input() -> void:
    _add_key("move_left", [KEY_A, KEY_LEFT])
    _add_key("move_right", [KEY_D, KEY_RIGHT])
    _add_key("move_up", [KEY_W, KEY_UP])
    _add_key("move_down", [KEY_S, KEY_DOWN])
    _add_key("dash", [KEY_SPACE, KEY_SHIFT])


func hint_msg(text: String, dur := 2.0) -> void:
    hint = text
    hint_time = maxf(hint_time, dur)


func shake(amount: float) -> void:
    _shake = maxf(_shake, amount)


func hitstop(dur: float) -> void:
    _hitstop_until = maxi(_hitstop_until, Time.get_ticks_msec() + int(dur * 1000.0))
    Engine.time_scale = 0.08


## 比顿帧更“爽”的一档：完美闪避后的子弹时间
func slowmo(scale: float, dur: float) -> void:
    _slow_until = maxi(_slow_until, Time.get_ticks_msec() + int(dur * 1000.0))
    if _hitstop_until == 0:
        Engine.time_scale = scale


func perfect_dodge() -> void:
    slowmo(0.38, 0.34)
    play_sfx("skill")
    shake(3.5)
    if player != null:
        player.add_energy(18.0)
        # v13：完美闪避同时补一点点护盾，让“贴着弹幕擦过去”成为可循环的防守收益
        player.add_shield(9.0)
        # v15：再给 3 秒 25% 增伤，攻守两端都奖励“敢贴脸”
        player.dodge_buff_t = 3.0
        fx.ring(player.global_position, Color(0.55, 0.95, 1.0), 96.0, 0.36)
        fx.ring(player.global_position, Color(0.62, 0.82, 1.0), 64.0, 0.26, 2.0)
        fx.burst(player.global_position, Color(0.65, 0.95, 1.0), 12, 220.0, 2.2)
        fx.spark(player.global_position, Color(0.70, 0.96, 1.0), 10, 260.0)
        fx.label(player.global_position + Vector2(0.0, -34.0), "增伤 25%", Color(1.0, 0.90, 0.55))
    hint_msg("完美闪避　＋18 能量　＋9 护盾　＋25% 伤害", 1.4)


## 护盾被击碎：向四周爆一圈冲击，把贴脸的怪推开一点
func shield_break(pos: Vector2) -> void:
    var mult := 1.0
    var rad := 98.0
    if player != null:
        mult = player.burst_mult
        rad *= player.burst_radius_mult
    fx.ring(pos, Color(0.55, 0.86, 1.0), rad, 0.45, 4.0)
    fx.ring(pos, Color(0.85, 0.97, 1.0), rad * 0.62, 0.30, 2.0)
    fx.burst(pos, Color(0.70, 0.92, 1.0), 24, 340.0, 3.2)
    fx.spark(pos, Color(0.82, 0.96, 1.0), 16, 300.0)
    play_sfx("explode")
    shake(10.0)
    hitstop(0.045)
    for e in get_tree().get_nodes_in_group("enemy"):
        if is_instance_valid(e) and e.position.distance_to(pos) < rad:
            e.take_damage(30.0 * mult, (e.position - pos).normalized())
    hint_msg("护盾破碎　·　反冲冲击", 1.2)


## 精英「爆裂」词缀：死亡时炸一圈，敌我通吃
func affix_blast(pos: Vector2, radius: float, edmg: float, pdmg: float) -> void:
    if _exploding:
        return
    _exploding = true
    fx.ring(pos, Color(1.0, 0.56, 0.30), radius, 0.42, 4.0)
    fx.burst(pos, Color(1.0, 0.64, 0.30), 24, 340.0, 3.4)
    fx.smoke(pos, 5, Color(0.48, 0.34, 0.28))
    play_sfx("explode")
    shake(12.0)
    hitstop(0.04)
    for e in get_tree().get_nodes_in_group("enemy"):
        if is_instance_valid(e) and e.position.distance_to(pos) < radius:
            e.take_damage(edmg, (e.position - pos).normalized())
    if player != null and player.global_position.distance_to(pos) < radius:
        player.take_damage(pdmg, (player.global_position - pos).normalized())
    _exploding = false


## 受击方向指示：告诉玩家“这一下是从哪边来的”
func flash_hurt(from: Vector2) -> void:
    if from == Vector2.ZERO:
        return
    hurt_dir = from.normalized()
    hurt_t = 0.8


func count_enemies() -> int:
    return get_tree().get_nodes_in_group("enemy").size()


# ============================================================
#  主循环
# ============================================================

func _process(delta: float) -> void:
    fx_time += delta

    if hint_time > 0.0:
        hint_time = maxf(0.0, hint_time - delta)
    if combo_timer > 0.0:
        combo_timer = maxf(0.0, combo_timer - delta)
        if combo_timer <= 0.0:
            combo = 0
    # 房间里待太久 → 怪群激怒，速度最多 +50%，堵死“无限跑圈”
    if state == "playing" and dungeon != null:
        floor_time += delta
        var cur: Dictionary = dungeon.rooms[current_cell]
        if bool(cur["cleared"]):
            enrage = 0.0
        else:
            room_time += delta
            enrage = clampf((room_time - 22.0) / 18.0, 0.0, 1.0)
        # 限时悬赏一旦过点就当场判负，别等清完房才告诉玩家
        if not bounty_done and not bounty_failed \
                and str(bounty.get("kind", "")) == "speedrun" \
                and floor_time > float(bounty.get("limit", 75.0)):
            bounty_failed = true
            hint_msg("悬赏超时：%s" % str(bounty.get("name", "")), 2.2)

    if fade > 0.0:
        fade = maxf(0.0, fade - delta * 2.2)
    if white_flash > 0.0:
        white_flash = maxf(0.0, white_flash - delta * 2.4)
    if hurt_t > 0.0:
        hurt_t = maxf(0.0, hurt_t - delta)

    var now := Time.get_ticks_msec()
    if _hitstop_until > 0 and now >= _hitstop_until:
        _hitstop_until = 0
    if _slow_until > 0 and now >= _slow_until:
        _slow_until = 0
    if _hitstop_until > 0:
        Engine.time_scale = 0.08
    elif _slow_until > 0:
        Engine.time_scale = 0.38
    elif Engine.time_scale != 1.0:
        Engine.time_scale = 1.0

    if _shake > 0.0:
        _shake = maxf(0.0, _shake - delta * 26.0)
        world.position = Vector2(randf_range(-_shake, _shake), randf_range(-_shake, _shake))
    elif world.position != Vector2.ZERO:
        world.position = Vector2.ZERO

    if state == "playing" and _pending_upgrade:
        _pending_upgrade = false
        _open_upgrade()


func _physics_process(delta: float) -> void:
    if state != "playing":
        return
    run_time += delta
    _check_exit()
    _check_items(delta)
    _check_portal()


## 走出已经打开的门 → 进入相邻房间
func _check_exit() -> void:
    if dungeon == null or player == null:
        return
    var data: Dictionary = dungeon.rooms[current_cell]
    if not bool(data["cleared"]):
        return

    var r: Rect2 = GameConfig.ROOM_RECT
    var p: Vector2 = player.global_position
    var margin := 26.0
    var dir := Vector2i.ZERO

    if p.x < r.position.x - margin:
        dir = Vector2i.LEFT
    elif p.x > r.end.x + margin:
        dir = Vector2i.RIGHT
    elif p.y < r.position.y - margin:
        dir = Vector2i.UP
    elif p.y > r.end.y + margin:
        dir = Vector2i.DOWN

    if dir == Vector2i.ZERO:
        return
    var next: Vector2i = current_cell + dir
    if not dungeon.rooms.has(next):
        return
    _enter_room(next, dir, true)


## 交互扫描：只负责找“最近能互动的东西”并给出提示，真正执行在 _do_interact()
func _check_items(_delta: float) -> void:
    if dungeon == null or player == null:
        return
    var data: Dictionary = dungeon.rooms[current_cell]

    _iact_kind = ""
    _iact_item = {}
    _iact_node = null
    interact_text = ""

    var best_d := 1e9

    # 1) 地上的掉落物
    for p in get_tree().get_nodes_in_group("pickup"):
        if not is_instance_valid(p) or bool(p.taken):
            continue
        var d: float = player.global_position.distance_to(p.global_position)
        if d < 64.0 and d < best_d:
            best_d = d
            _iact_kind = "pickup"
            _iact_node = p
            _iact_item = {}
            interact_text = "拾取　%s" % _pickup_label(p)

    # 2) 商店货位 / 宝箱
    for item in data["items"]:
        if bool(item.get("taken", false)):
            continue
        var d2: float = player.global_position.distance_to(item["pos"])
        if d2 > 60.0 or d2 >= best_d:
            continue
        best_d = d2
        _iact_kind = "item"
        _iact_item = item
        _iact_node = null
        if str(item["kind"]) == "chest":
            interact_text = "开启宝箱"
        elif str(item["kind"]) == "spring":
            interact_text = "饮用泉水：生命 +30%　能量 / 体力回满"
        elif str(item["kind"]) == "altar_blood":
            interact_text = "血祭：生命上限 -25%　→　伤害 +18%"
        elif str(item["kind"]) == "altar_gold":
            interact_text = "祭坛馈赠（随机强化）　%d 金币" % int(item.get("price", 0))
        elif str(item["kind"]) == "altar_forge":
            if player != null and player.forge_level >= 3:
                interact_text = "淬炼：本局武器已满 3 层"
            else:
                interact_text = "武器淬炼（伤害 +12%% / 射速 +6%%　第 %d 层）　%d 金币" % [
                    player.forge_level + 1 if player != null else 1, int(item.get("price", 90))]
        elif str(item["kind"]).begins_with("pact_"):
            var pd: Dictionary = _pact_data(item)
            if bool(item.get("taken", false)):
                interact_text = "%s　·　已签下" % str(pd.get("name", "契约"))
            elif str(item["kind"]) == "pact_blood" and player != null \
                    and player.hp < player.max_hp * 0.25:
                interact_text = "血契　·　血量不足 25%，石头不认"
            else:
                interact_text = "%s　·　%s　→　%s" % [
                    str(pd.get("name", "契约")), str(pd.get("cost", "")), str(pd.get("gain", ""))]
        else:
            var price := int(item.get("price", 0))
            var afford: bool = gold >= price
            interact_text = "%s　%d 金币%s" % [
                _item_label(item), price, "" if afford else "（不足）"]

    # 3) 裂痕墙：站到那道缝前才会亮出交互
    var cd: Vector2i = _crack_side_dir()
    if cd != Vector2i.ZERO:
        var gp: Vector2 = _crack_gap_center(current_cell, cd)
        var gd: float = player.global_position.distance_to(gp)
        if gd < 84.0 and gd < best_d:
            best_d = gd
            _iact_kind = "crack"
            _iact_item = {}
            _iact_node = null
            var ok: bool = gold >= CRACK_PRICE
            interact_text = "凿开裂痕墙　%d 金币%s" % [CRACK_PRICE, "" if ok else "（不足）"]


func _do_interact() -> void:
    if _iact_kind == "pickup":
        if _iact_node != null and is_instance_valid(_iact_node):
            _iact_node.collect()
    elif _iact_kind == "item" and not _iact_item.is_empty():
        _use_item(dungeon.rooms[current_cell], _iact_item)
    elif _iact_kind == "crack":
        _break_crack()
    else:
        return

    _iact_kind = ""
    _iact_item = {}
    _iact_node = null
    interact_text = ""


func _use_item(data: Dictionary, item: Dictionary) -> void:
    var kind := str(item["kind"])

    # 祭坛：两种代价，两种收益，都不走金币货架那套
    if kind == "altar_blood":
        _altar_blood(item)
        return
    if kind == "altar_gold":
        _altar_gold(item)
        return
    if kind == "altar_forge":
        _altar_forge(item)
        return

    # v21 契约房：三块石头各是一种交易，全都不收金币
    if kind == "pact_blood":
        _pact_blood(item)
        return
    if kind == "pact_iron":
        _pact_iron(item)
        return
    if kind == "pact_wind":
        _pact_wind(item)
        return

    # v13 休息房：一口泉水，回血三成、能量与体力拉满，只能用一次
    if kind == "spring":
        item["taken"] = true
        play_sfx("levelup")
        var heal_amt: float = float(player.max_hp) * 0.30
        player.heal(heal_amt)
        player.energy = player.max_energy
        player.stamina = player.max_stamina
        player.add_shield(15.0)
        fx.text(item["pos"], heal_amt, false)
        fx.ring(item["pos"], Color(0.45, 0.95, 0.75), 130.0, 0.6)
        fx.burst(item["pos"], Color(0.55, 1.0, 0.85), 26, 230.0, 3.0)
        hint_msg("泉水：生命 +%d　能量 / 体力回满" % int(heal_amt), 2.2)
        return

    if kind == "chest":
        item["taken"] = true
        play_sfx("pickup")
        fx.burst(item["pos"], Color(1.0, 0.85, 0.35), 28, 260.0, 3.0)
        fx.ring(item["pos"], Color(1.0, 0.85, 0.35), 50.0, 0.5)
        var wid := str(data.get("chest_weapon", "smg"))
        if bool(floor_mod.get("chest_epic", false)) or bool(data.get("chest_epic", false)):
            # 荒芜：补给少，但宝箱兜底，必出一把史诗以上；宝库同样保底
            wid = _roll_epic_weapon()
        _spawn_pickup("weapon", item["pos"], wid)
        gold += 12
        hint_msg("宝箱：%s　＋12 金币" % _wname(wid), 2.6)
        return

    var price := int(item.get("price", 0))
    if gold < price:
        play_sfx("ui")
        hint_msg("金币不足，还差 %d" % (price - gold), 1.4)
        return

    gold -= price
    item["taken"] = true
    play_sfx("pickup")
    match kind:
        "weapon":
            var wid2 := str(item["weapon_id"])
            _spawn_pickup("weapon", item["pos"], wid2)
            hint_msg("购买：%s" % _wname(wid2), 2.2)
        "heal":
            player.heal(float(item.get("value", 45.0)))
            fx.text(item["pos"], float(item.get("value", 45.0)), false)
            hint_msg("购买：恢复生命", 2.2)
        "energy":
            player.energy = player.max_energy
            hint_msg("购买：能量充满", 2.2)
        "reroll":
            _reroll_shop(data)
            hint_msg("货架已刷新", 2.0)
    fx.burst(item["pos"], Color(0.7, 0.95, 1.0), 16, 200.0, 2.4)


## 血祭：拿四分之一的血量上限，换一条永久伤害线
func _altar_blood(item: Dictionary) -> void:
    if player == null:
        return
    if player.hp <= player.max_hp * 0.32:
        play_sfx("ui")
        hint_msg("生命太低，祭坛拒绝回应", 1.6)
        return
    var cost: float = float(player.max_hp) * 0.25
    player.max_hp = maxf(20.0, player.max_hp - cost)
    player.hp = maxf(1.0, player.hp - cost)
    player.dmg_mult *= 1.18
    item["taken"] = true
    play_sfx("levelup")
    white_flash = 0.35
    shake(7.0)
    fx.ring(item["pos"], Color(1.0, 0.35, 0.42), 120.0, 0.55)
    fx.burst(item["pos"], Color(1.0, 0.38, 0.45), 28, 300.0, 3.2)
    hint_msg("血祭：生命上限 -25%，伤害 +18%", 2.8)


## 祭坛馈赠：花一笔钱，直接换一条随机强化
func _altar_gold(item: Dictionary) -> void:
    var price := int(item.get("price", 75))
    if gold < price:
        play_sfx("ui")
        hint_msg("金币不足，还差 %d" % (price - gold), 1.4)
        return
    var opts := _roll_upgrades(1)
    if opts.is_empty() or player == null:
        hint_msg("祭坛没有更多可给的", 1.6)
        return
    gold -= price
    item["taken"] = true
    var up: Dictionary = opts[0]
    player.apply_upgrade(str(up["id"]))
    play_sfx("levelup")
    white_flash = 0.30
    fx.ring(item["pos"], Color(1.0, 0.85, 0.45), 110.0, 0.5)
    fx.burst(item["pos"], Color(1.0, 0.86, 0.48), 24, 280.0, 3.0)
    hint_msg("祭坛馈赠：%s" % str(up["name"]), 2.6)


## v17：武器淬炼——花金币给当前武器附元素并叠一层锻造，本局有效
func _altar_forge(item: Dictionary) -> void:
    if player == null:
        return
    if player.forge_level >= 3:
        play_sfx("ui")
        hint_msg("这把武器已经淬炼到极限（3 层）", 1.8)
        return
    var price := int(item.get("price", 90))
    if gold < price:
        play_sfx("ui")
        hint_msg("金币不足，还差 %d" % (price - gold), 1.4)
        return
    gold -= price
    player.forge_level += 1
    var els := ["fire", "ice", "shock", "poison"]
    player.weapon_element = str(els[randi() % els.size()])
    item["taken"] = player.forge_level >= 3
    play_sfx("levelup")
    white_flash = 0.26
    shake(5.0)
    var col := GameArt.element_color(player.weapon_element)
    fx.ring(item["pos"], col, 120.0, 0.55)
    fx.burst(item["pos"], col, 26, 300.0, 3.0)
    fx.text(item["pos"] + Vector2(0, -30), player.forge_level, true, col)
    hint_msg("淬炼 %d 层：伤害 +%d%%　射速 +%d%%　附%s元素" % [
        player.forge_level, 12 * player.forge_level, 6 * player.forge_level,
        GameData.ELEMENT_NAME.get(player.weapon_element, player.weapon_element)], 2.8)


## v21 血契：当场放一笔血，换本局一条伤害线。
## 和祭坛血祭的区别：血祭砍上限（永久变脆），血契只扣当前血（当下可能被秒）
func _pact_blood(item: Dictionary) -> void:
    if player == null or bool(item.get("taken", false)):
        return
    if player.hp < player.max_hp * 0.25:
        play_sfx("ui")
        hint_msg("血太少，契约石没有回应", 1.7)
        return
    var cost: float = player.hp * 0.40
    player.hp = maxf(1.0, player.hp - cost)
    player.dmg_mult *= 1.25
    item["taken"] = true
    run_pacts.append("血")
    floor_pacts.append("血 +25% 伤害")
    play_sfx("levelup")
    white_flash = 0.22
    shake(4.0)
    var col := Color(0.95, 0.32, 0.36)
    fx.text(item["pos"] + Vector2(0, -34), cost, true, col)
    fx.ring(item["pos"], col, 118.0, 0.55)
    fx.burst(item["pos"], col, 26, 250.0, 3.0)
    hint_msg("签下血契：生命 -%d　伤害 +25%%" % int(cost), 2.6)


## v21 铁契：把这一层剩下的敌人调硬，换现金。钱立刻到手，代价马上生效
## v23 打磨：加成改成加法。原来按 ×1.40 叠在楼层词缀上，碰“血月”会乘到 1.58、
## 碰“死寂”只剩 1.40 出头一点，同一块石碑在不同层的手感差太多
func _pact_iron(item: Dictionary) -> void:
    if bool(item.get("taken", false)):
        return
    gold += 95
    floor_mod = floor_mod.duplicate(true)
    floor_mod["enemy_hp"] = float(floor_mod.get("enemy_hp", 1.0)) + 0.40
    floor_mod["enemy_dmg"] = float(floor_mod.get("enemy_dmg", 1.0)) + 0.12
    item["taken"] = true
    run_pacts.append("铁")
    floor_pacts.append("铁 +40% 敌血")
    play_sfx("pickup")
    var col := Color(0.76, 0.78, 0.88)
    fx.text(item["pos"] + Vector2(0, -34), 95, false)
    fx.ring(item["pos"], col, 110.0, 0.5)
    fx.burst(item["pos"], col, 24, 230.0, 2.8)
    hint_msg("签下铁契：+95 金币　本层余下房间敌人更硬", 2.6)


## v21 风契：敌人跑得更快，自己也跑得更快 —— 能不能吃到收益看你走位
func _pact_wind(item: Dictionary) -> void:
    if player == null or bool(item.get("taken", false)):
        return
    player.speed *= 1.08
    player.pact_rate *= 1.06
    floor_mod = floor_mod.duplicate(true)
    floor_mod["enemy_speed"] = float(floor_mod.get("enemy_speed", 1.0)) + 0.28
    item["taken"] = true
    run_pacts.append("风")
    floor_pacts.append("风 +28% 敌速")
    play_sfx("levelup")
    var col := Color(0.45, 0.86, 0.95)
    fx.ring(item["pos"], col, 112.0, 0.55)
    fx.burst(item["pos"], col, 24, 240.0, 3.0)
    hint_msg("签下风契：移速 +8%　射速 +6%　本层敌人提速", 2.6)


func _pact_data(item: Dictionary) -> Dictionary:
    for pa in GameData.PACTS:
        if str(pa["kind"]) == str(item.get("kind", "")):
            return pa
    return {}


func _pickup_label(p) -> String:
    if str(p.kind) == "weapon":
        var w: Dictionary = GameData.WEAPONS.get(str(p.weapon_id), {})
        var rid := str(w.get("rarity", "common"))
        return "%s（%s）" % [str(w.get("name", "?")), str(GameData.RARITY_NAME.get(rid, ""))]
    match str(p.kind):
        "energy":
            return "能量 +%d" % int(p.amount)
        "shield":
            return "护盾 +%d" % int(p.amount)
        "stamina":
            return "体力 +%d" % int(p.amount)
        "gold":
            return "金币 +%d" % int(p.amount)
        "buff":
            return "临时增益"
    return "治疗 +%d" % int(p.amount)


func _item_label(item: Dictionary) -> String:
    match str(item["kind"]):
        "weapon":
            return _wname(str(item["weapon_id"]))
        "heal":
            return "治疗 +%d" % int(item.get("value", 45.0))
        "energy":
            return "能量充满"
        "reroll":
            return "刷新货架"
        "altar_blood":
            return "血祭"
        "altar_gold":
            return "祭坛馈赠"
        "altar_forge":
            return "武器淬炼"
        "spring":
            return "恢复泉水"
    return "?"


## 商店刷新：把还没买走的枪换一批（已买走的位置不复原），并保证至少换出一把新枪
func _reroll_shop(data: Dictionary) -> void:
    var used := {}
    var current := {}
    for item in data["items"]:
        if str(item["kind"]) == "weapon" and not bool(item["taken"]):
            current[str(item["weapon_id"])] = true
    for item in data["items"]:
        if str(item["kind"]) != "weapon" or bool(item["taken"]):
            continue
        var cur := str(item["weapon_id"])
        var wid := GameData.random_weapon_id(3)
        for k in 60:
            if not used.has(wid) and wid != cur and not current.has(wid):
                break
            wid = GameData.random_weapon_id(3)
        used[wid] = true
        item["weapon_id"] = wid
        item["price"] = int(GameData.weapon_price(str(GameData.WEAPONS[wid]["rarity"])))
    fx.burst(player.global_position, Color(0.7, 0.95, 1.0), 22, 260.0, 2.6)


func _check_portal() -> void:
    var data: Dictionary = dungeon.rooms[current_cell]
    if str(data["type"]) != "boss" or not data["cleared"]:
        return
    if player.global_position.distance_to(GameConfig.ROOM_RECT.get_center()) < 48.0:
        _next_floor()


# ============================================================
#  流程
# ============================================================

func start_run(idx: int) -> void:
    idx = clampi(idx, 0, GameData.CHARACTERS.size() - 1)
    chosen_char = GameData.CHARACTERS[idx]
    chosen_index = idx

    if player != null and is_instance_valid(player):
        player.queue_free()
    player = null
    _clear_entities()

    kills = 0
    gold = 0
    run_time = 0.0
    kills_since_upgrade = 0
    combo = 0
    combo_timer = 0.0
    best_combo = 0
    reactions = 0
    damage_dealt = 0.0
    damage_taken = 0.0
    rooms_cleared = 0
    bounty_soul = 0
    bounty_count = 0
    bounty = {}
    floor_mod = {}
    run_pacts = []
    run_mods = []
    floor_pacts = []
    upgrade_options = []
    _pending_upgrade = false
    _dead_handled = false
    floor_index = 1
    endless = false
    room_time = 0.0
    enrage = 0.0
    hurt_t = 0.0
    show_stats = false

    total_runs += 1
    _soul_banked = false
    last_soul_gain = 0
    _save_records()

    _start_floor(1, false)
    state = "playing"
    play_sfx("ui")
    hint_msg("%s：%s" % [chosen_char["name"], chosen_char["tag"]], 2.6)


func _start_floor(index: int, carry: bool) -> void:
    floor_index = index
    floor_mod = _roll_floor_mod(index)
    floor_pacts = []
    run_mods.append(str(floor_mod.get("name", "")))
    crack_broken = false
    floor_rooms = 0
    floor_time = 0.0
    _clear_entities()
    dungeon = DUNGEON_SCRIPT.new()
    dungeon.base_floors = total_floors
    dungeon.generate(index)
    _roll_bounty()
    current_cell = dungeon.start
    _enter_room(dungeon.start, Vector2i.ZERO, carry)
    fade = 1.0
    if carry:
        player.heal(30.0)
        hint_msg("第 %d 层　·　%s　·　恢复 30 生命" % [index, str(floor_mod.get("name", ""))], 2.8)
    else:
        hint_msg("第 %d 层　·　%s" % [index, str(floor_mod.get("name", ""))], 2.4)


## v14：楼层词缀。第一层固定“死寂”让开局稳，第三层起不再给纯福利词缀
func _roll_floor_mod(index: int) -> Dictionary:
    if index <= 1:
        return GameData.FLOOR_MODS[0]
    var pool: Array = []
    for m in GameData.FLOOR_MODS:
        if str(m["id"]) == "calm" and index >= 3:
            continue
        pool.append(m)
    return pool[randi() % pool.size()]


## 词缀倍率读取：没有词缀时按 base 返回，所有乘算点都走这里
func mod_v(key: String, base := 1.0) -> float:
    if floor_mod.is_empty():
        return base
    return base * float(floor_mod.get(key, 1.0))


## v20：每层抽一条悬赏，上一层那条排除掉，避免连着两层做同一件事
func _roll_bounty() -> void:
    var pool: Array = []
    var last_id := str(bounty.get("id", ""))
    var boss_layer := false
    if dungeon != null:
        for c in dungeon.rooms.keys():
            if str(dungeon.rooms[c]["type"]) == "boss":
                boss_layer = true
                break
    for b in GameData.BOUNTIES:
        var bid := str(b["id"])
        if bid == last_id and GameData.BOUNTIES.size() > 1:
            continue
        # 首领层要打 boss，“限时清房”“无伤清房”几乎必失败，只留能打的
        if boss_layer and (bid == "speedrun" or bid == "flawless"):
            continue
        pool.append(b)
    var picked: Dictionary = pool[randi() % pool.size()]
    bounty = picked.duplicate(true)
    # v23 打磨：收割目标按层数缩放。第一层怪本来就少，写死 12 只几乎做不完，
    # 越往后怪越多目标也该跟着涨，才有“这层有件正事要办”的分量
    if str(bounty.get("id", "")) == "slaughter":
        var tgt: int = clampi(8 + floor_index * 2, 10, 16)
        bounty["target"] = tgt
        bounty["text"] = "击杀 %d 只敌人" % tgt
    bounty_val = 0
    bounty_done = false
    bounty_failed = false
    bounty_dmg0 = damage_taken


## 悬赏埋点：只有与本层悬赏同类的行为才计数
func bounty_add(space: String, n := 1) -> void:
    if bounty.is_empty() or bounty_done or bounty_failed:
        return
    var kind := str(bounty.get("kind", ""))
    match kind:
        "flawless":
            if space == "hurt":
                bounty_failed = true
                hint_msg("悬赏失败：%s　·　本层掉血了" % str(bounty.get("name", "")), 2.2)
                return
            if space != "room":
                return
            bounty_val += n
        "speedrun":
            if space != "room":
                return
            bounty_val += n
            if floor_time > float(bounty.get("limit", 75.0)):
                bounty_failed = true
                hint_msg("悬赏超时：%s" % str(bounty.get("name", "")), 2.2)
                return
        _:
            if space != kind:
                return
            bounty_val += n
    _bounty_check()


## 达标即结算：金币当场入袋，魂火先记本局，死亡 / 通关时随结算一起入账
func _bounty_check() -> void:
    if bounty.is_empty() or bounty_done or bounty_failed:
        return
    if bounty_val < int(bounty.get("target", 1)):
        return
    bounty_done = true
    var g := int(bounty.get("gold", 0))
    var s := int(bounty.get("soul", 0))
    gold += g
    bounty_soul += s
    bounty_count += 1
    var c: Color = bounty.get("color", Color.WHITE)
    if player != null and is_instance_valid(player):
        fx.ring(player.global_position, c, 128.0, 0.55)
        fx.burst(player.global_position, c, 24, 250.0, 2.8)
    var msg := "悬赏完成：%s　+%d 金币" % [str(bounty.get("name", "")), g]
    if s > 0:
        msg += "　+%d 魂火" % s
    hint_msg(msg, 2.6)
    play_sfx("levelup")
    shake(5.0)


## 玩家掉血回调：无伤悬赏在这里判负
func on_player_damaged() -> void:
    bounty_add("hurt")


func _enter_room(cell: Vector2i, from_dir: Vector2i, carry := false) -> void:
    current_cell = cell
    floor_marks.clear()
    var data: Dictionary = dungeon.rooms[cell]
    _play_music("boss" if str(data["type"]) == "boss" else "dungeon")
    room_time = 0.0
    enrage = 0.0

    _clear_entities()
    _build_walls(bool(data["cleared"]))
    _spawn_barrels(data)
    _spawn_traps(data)
    _spawn_zones(data)
    _place_player(from_dir, carry)

    if not bool(data["visited"]):
        data["visited"] = true
        _populate_room(data)
    else:
        enemies_left = count_enemies()

    # v18：第一次踏进宝库，先把地上一袋金币算给你
    if str(data["type"]) == "vault" and not bool(data.get("gold_taken", false)):
        data["gold_taken"] = true
        var vg: int = int(data.get("vault_gold", 60))
        gold += vg
        fx.text(Vector2(GameConfig.ROOM_RECT.get_center().x,
                GameConfig.ROOM_RECT.get_center().y - 60.0), float(vg), true, Color(1.0, 0.86, 0.42))
        hint_msg("宝库：地上散着 %d 金币" % vg, 2.4)
    # 离开时把怪清掉了、回来房间是空的：补一次清房判定，该放下一波就放
    if not bool(data["cleared"]) and enemies_left == 0:
        _check_clear()

    minimap.queue_redraw()
    fade = maxf(fade, 0.6)


func _place_player(from_dir: Vector2i, carry: bool) -> void:
    var r: Rect2 = GameConfig.ROOM_RECT
    if player == null or not is_instance_valid(player):
        player = PLAYER_SCENE.instantiate()
        player.game = self
        entities.add_child(player)
        player.setup(chosen_char)
        _apply_meta(player)

    var pos: Vector2 = r.get_center()
    if from_dir != Vector2i.ZERO:        # 从哪扇门进来，就站在那扇门内侧，而不是直接闪到房间中心
        var margin := 54.0
        pos = Vector2(
            r.get_center().x - float(from_dir.x) * (r.size.x * 0.5 - margin),
            r.get_center().y - float(from_dir.y) * (r.size.y * 0.5 - margin))
    else:
        # 新一层从入口底部进场，像刚从楼梯走上来
        pos = Vector2(r.get_center().x, r.end.y - 54.0)
    for ob in dungeon.rooms[current_cell]["obstacles"]:
        if (ob as Rect2).grow(28.0).has_point(pos):
            pos = r.get_center()
            break
    player.global_position = pos
    player.velocity = Vector2.ZERO


## v27：首领场地一句话说明，配合进房播报的第二段
func _arena_tip(arena: String) -> String:
    match arena:
        "熔岩池":
            return "熔岩池：站在上面每 0.36 秒掉 6 血，怪也会被烧"
        "导电水":
            return "导电水：泡在里面持续电击，玩家掉 4、怪掉 9"
        "毒沼四角":
            return "毒沼：四角沼泽既掉血又拖慢移速，别在角上纠缠"
    return ""


func _populate_room(data: Dictionary) -> void:
    var t := str(data["type"])

    if t == "boss":
        var bid := int(data.get("boss_id", 1))
        var info: Dictionary = data.get("boss_info", GameData.BOSSES[bid])
        var b = BOSS_SCENE.instantiate()
        b.position = GameConfig.ROOM_RECT.get_center() + Vector2(0, -60)
        entities.add_child(b)
        b.game = self
        b.player = player
        b.setup(bid)
        if floor_index > total_floors:
            var bm: float = 1.0 + float(floor_index - total_floors) * 0.55
            b.max_hp *= bm
            b.hp = b.max_hp
        enemies_left = 1
        play_sfx("boss")
        shake(14.0)
        var arena := str(data.get("arena", ""))
        var btxt := "首领：%s" % str(info.get("name", "?"))
        if arena != "":
            btxt += "　·　场地 %s" % arena
            if floor_index > total_floors:
                btxt += "（深层扩展）"
        hint_msg(btxt, 3.0)
        # v27：场地效果原来只在读代码时知道，玩家踩上去才发现掉血。
        # 名字播完 2.2 秒再补一句怎么躲；只在还站在同一条 boss 房时才提示
        if arena != "":
            var at_cell := current_cell
            var atip := _arena_tip(arena)
            if atip != "":
                var atmr := get_tree().create_timer(2.2)
                atmr.timeout.connect(func() -> void:
                    if state == "playing" and current_cell == at_cell:
                        hint_msg(atip, 3.4)
                )
        return

    var spawns: Array = data["spawns"]
    for s in spawns:
        spawn_enemy(str(s["kind"]), s["pos"], bool(s.get("elite", false)))
    enemies_left = spawns.size()
    data["wave_index"] = 1
    data["wave_total"] = int(data.get("wave_total", 1))
    if data.has("wave2"):
        data["wave2_pending"] = true

    if enemies_left == 0:
        data["cleared"] = true
        _build_walls(true)


func _next_floor() -> void:
    if floor_index >= total_floors and not endless:
        _win()
        return
    play_sfx("door")
    _start_floor(floor_index + 1, true)


## 通关后继续往下打：层数没有上限，怪和首领按层数加血
func start_endless() -> void:
    if state != "win":
        return
    endless = true
    state = "playing"
    white_flash = 0.7
    play_sfx("levelup")
    _start_floor(floor_index + 1, true)
    hint_msg("无尽深层　·　越往下越硬", 2.8)


func _win() -> void:
    if state == "win":
        return
    state = "win"
    Engine.time_scale = 1.0
    play_sfx("levelup")
    shake(12.0)
    _bank_soul()
    _save_records()


func on_player_died() -> void:
    if _dead_handled:
        return
    _dead_handled = true
    state = "dead"
    Engine.time_scale = 1.0
    play_sfx("death")
    shake(20.0)
    if player != null:
        fx.burst(player.global_position, Color(1.0, 0.4, 0.4), 60, 320.0, 4.0)
        fx.ring(player.global_position, Color(1.0, 0.45, 0.45), 120.0, 0.8)
    _bank_soul()
    _save_records()


func back_to_menu() -> void:
    state = "menu"
    Engine.time_scale = 1.0
    _clear_entities()
    if player != null and is_instance_valid(player):
        player.queue_free()
    player = null
    dungeon = null
    upgrade_options = []
    hint = ""
    hint_time = 0.0
    fade = 0.0
    _play_music("dungeon")


## v20：结算页直接重开，省掉“回标题再选一次角色”那一步
func restart_run() -> void:
    if chosen_char.is_empty():
        back_to_menu()
        return
    start_run(chosen_index)


# ============================================================
#  房间机关
# ============================================================

func _clear_entities() -> void:
    if entities != null:
        for c in entities.get_children():
            if c == player:
                continue
            c.queue_free()
    if traps_layer != null:
        for c in traps_layer.get_children():
            c.queue_free()
    if zones_layer != null:
        for c in zones_layer.get_children():
            c.queue_free()
    if turrets != null:
        for c in turrets.get_children():
            c.queue_free()


func _wall(rect: Rect2) -> void:
    if rect.size.x <= 0.5 or rect.size.y <= 0.5:
        return
    var sb := StaticBody2D.new()
    sb.collision_layer = GameConfig.LAYER_WALL
    sb.collision_mask = 0
    sb.add_to_group("wall")
    var cs := CollisionShape2D.new()
    var shape := RectangleShape2D.new()
    shape.size = rect.size
    cs.shape = shape
    cs.position = rect.get_center()
    sb.add_child(cs)
    room_physics.add_child(sb)


func _build_walls(cleared: bool) -> void:
    for c in room_physics.get_children():
        c.queue_free()

    var r: Rect2 = GameConfig.ROOM_RECT
    var th: float = GameConfig.WALL_THICKNESS
    var half_gap: float = GameConfig.DOOR_GAP * 0.5
    var c: Vector2 = r.get_center()
    var cell: Vector2i = current_cell

    if dungeon.rooms.has(cell + Vector2i.UP):
        _wall(Rect2(r.position.x - th, r.position.y - th, (c.x - half_gap) - (r.position.x - th), th))
        _wall(Rect2(c.x + half_gap, r.position.y - th, (r.end.x + th) - (c.x + half_gap), th))
        if not cleared or _crack_closed(cell, Vector2i.UP):
            _wall(Rect2(c.x - half_gap, r.position.y - th, GameConfig.DOOR_GAP, th))
    else:
        _wall(Rect2(r.position.x - th, r.position.y - th, r.size.x + th * 2.0, th))

    if dungeon.rooms.has(cell + Vector2i.DOWN):
        _wall(Rect2(r.position.x - th, r.end.y, (c.x - half_gap) - (r.position.x - th), th))
        _wall(Rect2(c.x + half_gap, r.end.y, (r.end.x + th) - (c.x + half_gap), th))
        if not cleared or _crack_closed(cell, Vector2i.DOWN):
            _wall(Rect2(c.x - half_gap, r.end.y, GameConfig.DOOR_GAP, th))
    else:
        _wall(Rect2(r.position.x - th, r.end.y, r.size.x + th * 2.0, th))

    if dungeon.rooms.has(cell + Vector2i.LEFT):
        _wall(Rect2(r.position.x - th, r.position.y - th, th, (c.y - half_gap) - (r.position.y - th)))
        _wall(Rect2(r.position.x - th, c.y + half_gap, th, (r.end.y + th) - (c.y + half_gap)))
        if not cleared or _crack_closed(cell, Vector2i.LEFT):
            _wall(Rect2(r.position.x - th, c.y - half_gap, th, GameConfig.DOOR_GAP))
    else:
        _wall(Rect2(r.position.x - th, r.position.y - th, th, r.size.y + th * 2.0))

    if dungeon.rooms.has(cell + Vector2i.RIGHT):
        _wall(Rect2(r.end.x, r.position.y - th, th, (c.y - half_gap) - (r.position.y - th)))
        _wall(Rect2(r.end.x, c.y + half_gap, th, (r.end.y + th) - (c.y + half_gap)))
        if not cleared or _crack_closed(cell, Vector2i.RIGHT):
            _wall(Rect2(r.end.x, c.y - half_gap, th, GameConfig.DOOR_GAP))
    else:
        _wall(Rect2(r.end.x, r.position.y - th, th, r.size.y + th * 2.0))

    for ob in dungeon.rooms[current_cell]["obstacles"]:
        _wall(ob)


# ---- v18：裂痕墙 / 隐藏宝库 ----

func _crack_closed(cell: Vector2i, dir: Vector2i) -> bool:
    if crack_broken or dungeon == null or not bool(dungeon.has_vault):
        return false
    var f: Vector2i = dungeon.crack_from
    var d: Vector2i = dungeon.crack_dir
    if cell == f and dir == d:
        return true
    if cell == f + d and dir == -d:
        return true
    return false


## 当前房间朝裂痕墙的方向，没有则零
func _crack_side_dir() -> Vector2i:
    if crack_broken or dungeon == null or not bool(dungeon.has_vault):
        return Vector2i.ZERO
    var f: Vector2i = dungeon.crack_from
    var d: Vector2i = dungeon.crack_dir
    if current_cell == f:
        return d
    if current_cell == f + d:
        return -d
    return Vector2i.ZERO


func _crack_gap_center(cell: Vector2i, dir: Vector2i) -> Vector2:
    var r: Rect2 = GameConfig.ROOM_RECT
    var c: Vector2 = r.get_center()
    if dir == Vector2i.UP:
        return Vector2(c.x, r.position.y)
    if dir == Vector2i.DOWN:
        return Vector2(c.x, r.end.y)
    if dir == Vector2i.LEFT:
        return Vector2(r.position.x, c.y)
    if dir == Vector2i.RIGHT:
        return Vector2(r.end.x, c.y)
    return c


## 花金币凿开：不开门，直接把整块墙砸出一个门洞
func _break_crack() -> void:
    if crack_broken or dungeon == null or not bool(dungeon.has_vault):
        return
    if gold < CRACK_PRICE:
        play_sfx("ui")
        hint_msg("金币不足，还差 %d" % (CRACK_PRICE - gold), 1.6)
        return
    gold -= CRACK_PRICE
    crack_broken = true
    _build_walls(bool(dungeon.rooms[current_cell]["cleared"]))
    var gp: Vector2 = _crack_gap_center(dungeon.crack_from, dungeon.crack_dir)
    play_sfx("explode")
    shake(10.0)
    hitstop(0.05)
    fx.burst(gp, Color(0.74, 0.66, 0.50), 40, 320.0, 3.6)
    fx.ring(gp, Color(1.0, 0.82, 0.42), 120.0, 0.7)
    hint_msg("墙皮碎开，后面是一间宝库", 2.6)



# ============================================================
#  战斗回调
# ============================================================

func spawn_enemy(kind: String, pos: Vector2, elite := false) -> void:
    var e = ENEMY_SCENE.instantiate()
    e.position = pos
    entities.add_child(e)
    e.game = self
    e.player = player
    e.setup(kind, elite)
    e.max_hp *= mod_v("enemy_hp")
    e.hp = e.max_hp
    e.speed *= mod_v("enemy_speed")
    if floor_index > total_floors:
        var mult: float = 1.0 + float(floor_index - total_floors) * 0.35
        e.max_hp *= mult
        e.hp = e.max_hp


func spawn_bullet(pos: Vector2, dir: Vector2, s: Dictionary, from_player: bool, dmg: float,
        crit := false, chain_left := 0) -> void:
    var b = BULLET_SCENE.instantiate()
    b.position = pos
    entities.add_child(b)
    b.setup(dir, s, dmg, from_player, self, crit, chain_left)


## v26：击杀 / 爆炸在地板上留痕。房间越打越“脏”，清房之后还能看出这屋刚打过
func add_floor_mark(pos: Vector2, kind: String) -> void:
    floor_marks.append({
        "pos": pos,
        "kind": kind,
        "seed": randi() % 4096,
    })
    if floor_marks.size() > FLOOR_MARK_MAX:
        floor_marks.pop_front()


func on_enemy_killed(e, credit := true) -> void:
    enemies_left = maxi(0, enemies_left - 1)
    add_floor_mark(e.position, "blood")

    if credit:
        kills += 1
        kills_since_upgrade += 1
        bounty_add("kill")
        combo += 1
        combo_timer = 3.0
        best_combo = maxi(best_combo, combo)
        var g: int = int(e.get("gold"))
        gold += maxi(0, int(float(g) * mod_v("gold") * meta_gold_mult))
        if player != null:
            player.on_kill()
        if player != null and player.explode_on_kill > 0.0:
            _death_explosion(e.position, player.explode_on_kill)
        # 连杀到 5 / 10 / 20 连，触发一档短时狂热：鼓励主动进攻
        if player != null and (combo == 5 or combo == 10 or combo == 20
                or (combo > 20 and combo % 10 == 0)):
            var lvl := 1
            if combo >= 20:
                lvl = 3
            elif combo >= 10:
                lvl = 2
            player.trigger_frenzy(lvl)
            play_sfx("levelup")
            hint_msg("连杀 ×%d　·　狂热 %d 档：攻速 / 移速提升" % [combo, lvl], 1.8)
        if kills_since_upgrade >= 9 and state == "playing":
            kills_since_upgrade = 0
            _pending_upgrade = true
        # v13：击杀掉落，续航类的补给从怪身上来，而不是全靠商店
        _roll_drop(e)

    _check_clear()


## 强化「连锁爆破」：击杀时炸一圈
func _death_explosion(pos: Vector2, dmg: float) -> void:
    if _exploding:
        return
    _exploding = true
    add_floor_mark(pos, "scorch")
    fx.ring(pos, Color(1.0, 0.65, 0.30), 90.0, 0.35)
    fx.burst(pos, Color(1.0, 0.70, 0.30), 12, 250.0, 3.0)
    play_sfx("explode")
    for other in get_tree().get_nodes_in_group("enemy"):
        if is_instance_valid(other) and other.position.distance_to(pos) < 90.0:
            other.take_damage(dmg, (other.position - pos).normalized())
    _exploding = false


func on_boss_killed(b) -> void:
    enemies_left = 0
    kills += 1
    var g: int = int(b.get("gold"))
    gold += maxi(0, int(float(g) * mod_v("gold")))
    if player != null:
        player.on_kill()

    play_sfx("explode")
    fx.burst(b.position, Color(1.0, 0.62, 0.30), 90, 460.0, 5.0)
    fx.ring(b.position, Color(1.0, 0.82, 0.40), 240.0, 1.0)
    hitstop(0.26)
    shake(26.0)

    var data: Dictionary = dungeon.rooms[current_cell]
    data["cleared"] = true
    _build_walls(true)

    # 首领死了，残余小怪一并清场，避免玩家被追着打
    for e in get_tree().get_nodes_in_group("enemy"):
        if is_instance_valid(e) and e != b:
            e.take_damage(99999.0)

    # 清小怪会顺带累积击杀，这里压掉强化弹窗，别打断“首领陨落”的时刻
    _pending_upgrade = false
    kills_since_upgrade = 0

    # 首领必掉三件补给，绕尸体摆一圈：打完大仗先给回血回蓝
    for i in 3:
        var a := TAU * float(i) / 3.0
        _spawn_drop(b.position + Vector2(cos(a), sin(a)) * 64.0, true)

    hint_msg("首领陨落！踏入中央传送门前往下一层", 4.0)
    rooms_cleared += 1


## v14：元素反应统一入口。反应伤害由 enemy.gd 结算，这里只负责表现与统计
func on_reaction(label: String, pos: Vector2, color: Color, scale := 1.0) -> void:
    reactions += 1
    fx.ring(pos, color, 54.0 * scale, 0.34)
    fx.burst(pos, color, 10, 170.0 * scale, 2.4)
    fx.label(pos + Vector2(0, -24), label, color)
    play_sfx("hit")
    hitstop(0.025)


## v14：本局评级。不只看活了多久，也看打得多凶、元素玩得多花
func run_grade() -> Dictionary:
    var score := float(kills) * 3.0 + float(best_combo) * 6.0 + float(reactions) * 5.0 \
            + float(rooms_cleared) * 4.0 + float(floor_index) * 40.0
    if state == "win":
        score += 150.0
    var g := "C"
    if score >= 650.0:
        g = "S"
    elif score >= 460.0:
        g = "A"
    elif score >= 300.0:
        g = "B"
    return {"grade": g, "score": int(score)}


func grade_color(g: String) -> Color:
    match g:
        "S":
            return Color(1.0, 0.84, 0.36)
        "A":
            return Color(0.52, 0.94, 0.66)
        "B":
            return Color(0.56, 0.80, 1.0)
    return Color(0.68, 0.70, 0.78)


## 荒芜词缀专用：重摇到史诗 / 传说为止
func _roll_epic_weapon() -> String:
    for i in 24:
        var wid := GameData.random_weapon_id(4)
        var rarity := str(GameData.WEAPONS.get(wid, {}).get("rarity", "common"))
        if rarity == "epic" or rarity == "legendary":
            return wid
    return "starfall"


func _check_clear() -> void:
    if state != "playing":
        return
    if enemies_left > 0:
        return
    var data: Dictionary = dungeon.rooms[current_cell]

    # v16：多波次房间——清完一波不开门，按顺序放下一波，最后一波清完才算清房
    var wave_total: int = int(data.get("wave_total", 1))
    var wave_index: int = int(data.get("wave_index", 1))
    if wave_index < wave_total:
        var next_key := "wave%d" % (wave_index + 1)
        if data.has(next_key):
            data["wave_index"] = wave_index + 1
            data["wave2_pending"] = false
            var wave: Array = data[next_key]
            for s in wave:
                spawn_enemy(str(s["kind"]), s["pos"], bool(s.get("elite", false)))
            enemies_left = wave.size()
            var label := "第二波" if wave_index + 1 == 2 else "第三波"
            hint_msg("%s　·　%d 只　·　共 %d 波" % [label, wave.size(), wave_total], 1.9)
            play_sfx("boss")
            shake(7.0)
            fx.ring(player.global_position, Color(1.0, 0.72, 0.45), 110.0, 0.45)
            return

    if bool(data["cleared"]):
        return

    data["cleared"] = true
    rooms_cleared += 1
    floor_rooms += 1
    bounty_add("room")
    _build_walls(true)
    play_sfx("door")

    # v16：多波房的额外报酬，抵消多打一波的时间成本
    var extra_waves: int = maxi(0, wave_total - 1)
    if extra_waves > 0 and str(data["type"]) != "boss":
        gold += 14 * extra_waves

    if str(data["type"]) == "boss":
        return

    # 挑战房：两波清空直接换一次强化，比普通房多一份“硬碰硬”的理由
    if str(data["type"]) == "challenge":
        gold += 45
        hint_msg("挑战完成　＋45 金币　·　获得一次强化", 2.4)
        fx.ring(player.global_position, Color(1.0, 0.62, 0.42), 120.0, 0.5)
        _open_upgrade()
        if state != "upgrade":
            # 强化全满时不能让挑战房白打，折成金币
            gold += 60
            hint_msg("强化已满　＋60 金币", 2.4)
        return

    if extra_waves > 0:
        hint_msg("房间清空　·　%d 波全清　＋%d 金币" % [wave_total, 14 * extra_waves], 2.0)
    else:
        hint_msg("房间清空，门已开启", 1.6)
    _maybe_drop()


func _spawn_barrels(data: Dictionary) -> void:
    var gone: Array = data.get("barrels_gone", [])
    for entry in data.get("barrels", []):
        var p: Vector2 = entry["pos"]
        var dead := false
        for g in gone:
            if (g as Vector2).distance_to(p) < 2.0:
                dead = true
                break
        if dead:
            continue
        var b = BARREL_SCENE.instantiate()
        b.position = p
        entities.add_child(b)
        b.game = self
        b.setup(str(entry.get("kind", "explosive")))


## 尖刺地刺：只负责摆位置，伤害结算在 spike_trap.gd 里
func _spawn_traps(data: Dictionary) -> void:
    for entry in data.get("traps", []):
        var t = TRAP_SCRIPT.new()
        t.position = entry["pos"]
        # v16：地刺单独一层，压在地板之上、角色之下，踩上去不会再盖住角色贴图
        traps_layer.add_child(t)
        t.game = self
        t.setup(float(entry.get("phase", 0.0)))


## v17：元素地板挂在 Zones 层（最底，压在地板贴图之上、地刺与角色之下）
func _spawn_zones(data: Dictionary) -> void:
    for entry in data.get("zones", []):
        var z = FLOOR_SCRIPT.new()
        z.position = entry["pos"]
        zones_layer.add_child(z)
        z.game = self
        z.setup(str(entry["kind"]), float(entry.get("radius", 76.0)),
                float(entry.get("phase", 0.0)), str(entry.get("state", "")))


## 木桶炸掉后把位置记进房间数据：再回到这间房不会原地刷新
func on_barrel_destroyed(pos: Vector2) -> void:
    if dungeon == null or not dungeon.rooms.has(current_cell):
        return
    bounty_add("barrel")
    var data: Dictionary = dungeon.rooms[current_cell]
    var gone: Array = data.get("barrels_gone", [])
    for entry in data.get("barrels", []):
        var p: Vector2 = entry["pos"]
        if p.distance_to(pos) < 24.0 and not gone.has(p):
            gone.append(p)
            break
    data["barrels_gone"] = gone


## 容器爆裂：按属性分发。五种容器的共同点是“敌我都吃”
func barrel_effect(kind: String, pos: Vector2) -> void:
    match kind:
        "ice":
            _barrel_ice(pos)
        "poison":
            _barrel_poison(pos)
        "shock":
            _barrel_shock(pos)
        "heal":
            _barrel_heal(pos)
        _:
            barrel_explode(pos, 118.0, 45.0, 26.0)


## 桶炸了：范围内敌我通吃，能把整屋子怪串起来
func barrel_explode(pos: Vector2, radius: float, edmg: float, pdmg: float) -> void:
    fx.ring(pos, Color(1.0, 0.65, 0.25), radius, 0.42)
    fx.burst(pos, Color(1.0, 0.72, 0.30), 26, 380.0, 3.6)
    play_sfx("explode")
    shake(13.0)
    hitstop(0.05)

    for e in get_tree().get_nodes_in_group("enemy"):
        if is_instance_valid(e) and e.position.distance_to(pos) < radius:
            e.take_damage(edmg, (e.position - pos).normalized())
    _chain_barrels(pos, radius)
    if player != null and player.global_position.distance_to(pos) < radius:
        player.take_damage(pdmg, (player.global_position - pos).normalized())


## 连锁：波及范围内的其他容器
func _chain_barrels(pos: Vector2, radius: float) -> void:
    for other in get_tree().get_nodes_in_group("barrel"):
        if is_instance_valid(other) and other.position.distance_to(pos) < radius:
            other.hit(99999.0)


## 冰锥桶：敌人冻结、玩家被减速。逼玩家“别站在冰桶旁边开枪”
func _barrel_ice(pos: Vector2) -> void:
    var radius := 132.0
    var col := Color(0.55, 0.88, 1.0)
    fx.ring(pos, col, radius, 0.42)
    fx.burst(pos, col, 28, 420.0, 3.4)
    for i in 10:
        var a := TAU * float(i) / 10.0
        fx.spark(pos + Vector2(cos(a), sin(a)) * 30.0, Color(0.90, 0.97, 1.0), 4, 260.0,
                Vector2(cos(a), sin(a)), 0.9)
    play_sfx("explode")
    shake(10.0)
    hitstop(0.05)

    var st := {"freeze": 1.0, "ice_vuln": 0.0}
    for e in get_tree().get_nodes_in_group("enemy"):
        if not is_instance_valid(e) or e.position.distance_to(pos) > radius:
            continue
        if e.has_method("apply_element"):
            e.apply_element("ice", 20.0, st)
        e.take_damage(14.0, (e.position - pos).normalized())
    _chain_barrels(pos, radius)
    if player != null and player.global_position.distance_to(pos) < radius:
        player.take_damage(10.0, (player.global_position - pos).normalized())
        player.apply_slow(2.2, 0.55)


## 毒气桶：原地留下毒雾，房间里多出一块双方都要绕着走的区域
func _barrel_poison(pos: Vector2) -> void:
    var col := Color(0.55, 0.95, 0.38)
    fx.ring(pos, col, 100.0, 0.40)
    fx.burst(pos, col, 22, 320.0, 3.6)
    fx.smoke(pos, 5, Color(0.30, 0.55, 0.26))
    play_sfx("explode")
    shake(8.0)
    spawn_zone("poison", pos, 100.0, 6.0, col)
    _chain_barrels(pos, 100.0)


## 电弧桶：连锁电弧，在怪堆里收益最高
func _barrel_shock(pos: Vector2) -> void:
    var col := Color(0.72, 0.82, 1.0)
    fx.ring(pos, col, 150.0, 0.38)
    fx.burst(pos, col, 24, 400.0, 3.2)
    play_sfx("explode")
    shake(11.0)
    hitstop(0.05)

    var hit_list: Array = []
    var from := pos
    for hop in 5:
        var best = null
        var best_d := 240.0
        for e in get_tree().get_nodes_in_group("enemy"):
            if not is_instance_valid(e) or hit_list.has(e):
                continue
            var d: float = e.position.distance_to(from)
            if d < best_d:
                best_d = d
                best = e
        if best == null:
            break
        fx.bolt(from, best.position, col, 3.0)
        hit_list.append(best)
        if best.has_method("apply_element"):
            best.apply_element("shock", 20.0, {})
        best.take_damage(24.0, (best.position - from).normalized())
        from = best.position

    _chain_barrels(pos, 150.0)
    if player != null and player.global_position.distance_to(pos) < 150.0:
        player.take_damage(14.0, (player.global_position - pos).normalized())


## 圣水桶：敌我都回血。救场的东西，也是打 boss 时最不该碰的东西
func _barrel_heal(pos: Vector2) -> void:
    var col := Color(1.0, 0.86, 0.45)
    fx.ring(pos, col, 130.0, 0.50)
    fx.burst(pos, col, 22, 300.0, 3.4)
    play_sfx("levelup")
    for e in get_tree().get_nodes_in_group("enemy"):
        if is_instance_valid(e) and e.position.distance_to(pos) < 130.0:
            e.hp = minf(e.max_hp, e.hp + e.max_hp * 0.30)
            fx.glow(e.position, col, 46.0, 0.3)
    _chain_barrels(pos, 130.0)
    if player != null and player.global_position.distance_to(pos) < 150.0:
        player.heal(35.0)
        fx.glow(player.global_position, col, 60.0, 0.4)
        hint_msg("圣水桶　·　敌我都回血", 1.4)


## 生成一块区域效果（毒雾 / 预警圈），首领技能也走这里
func spawn_zone(kind: String, pos: Vector2, radius: float, life: float, col: Color,
        blast_edmg := 0.0, blast_pdmg := 0.0) -> Node2D:
    var z = ZONE_SCRIPT.new()
    z.position = pos
    entities.add_child(z)
    z.game = self
    z.setup(kind, radius, life, col)
    z.blast_edmg = blast_edmg
    z.blast_pdmg = blast_pdmg
    return z


## 首领跨阶段：白闪 + 震屏 + 播报，把战斗切成三段
func on_boss_phase(n: String, ph: int) -> void:
    white_flash = 0.85
    shake(11.0)
    play_sfx("boss")
    var label := "狂暴"
    if ph == 2:
        label = "负伤"
    # v29：二阶段顺手把脚下场地涨一圈，并写进这句播报里
    var grew := _expand_arena_zones()
    var tail := "　·　场地扩张" if grew else ""
    hint_msg("%s　·　%s%s" % [n, label, tail], 2.4)
    var boss = get_tree().get_first_node_in_group("boss")
    if boss != null and is_instance_valid(boss):
        fx.ring(boss.position, Color(1.0, 0.55, 0.35), 180.0, 0.55, 5.0)
        fx.burst(boss.position, Color(1.0, 0.62, 0.35), 26, 320.0, 3.4)


## v29：首领房里挂着的元素地板，二阶段各涨 15%（上限 132）
func _expand_arena_zones() -> int:
    if zones_layer == null:
        return 0
    var zgrow := 0
    for z in zones_layer.get_children():
        if z.has_method("expand"):
            z.expand(1.15)
            zgrow += 1
    if zgrow > 0:
        fx.ring(GameConfig.ROOM_RECT.get_center(), Color(1.0, 0.62, 0.30), 320.0, 0.5, 4.0)
    return zgrow


## 同系强化凑满 3 个：给一次共鸣奖励
func on_set_bonus(tag: String, total: int) -> void:
    var col: Color = GameData.tag_color(tag)
    white_flash = 0.45
    hitstop(0.06)
    shake(6.0)
    play_sfx("levelup")
    hint_msg("★ %s" % str(GameData.SET_NAMES.get(tag, "")), 2.6)
    if player != null:
        fx.ring(player.global_position, col, 120.0, 0.5)
        fx.burst(player.global_position, col, 22, 260.0, 2.8)


func _maybe_drop() -> void:
    var data: Dictionary = dungeon.rooms[current_cell]
    var chance := 0.20
    if str(data["type"]) == "elite":
        chance = 0.95
    if randf() > chance:
        return
    var maxr := clampi(floor_index, 1, 3)
    var wid: String = GameData.random_weapon_id(maxr)
    var pos: Vector2 = dungeon._spawn_pos(data["obstacles"])
    _spawn_pickup("weapon", pos, wid)


func _spawn_pickup(kind: String, pos: Vector2, wid := "smg", amount := 25.0) -> void:
    var p = PICKUP_SCENE.instantiate()
    p.position = pos
    p.setup(kind, self, wid, amount)
    entities.add_child(p)


func on_pickup_weapon(wid: String, pos: Vector2) -> void:
    if player == null:
        return
    var old: String = player.acquire_weapon(wid)
    play_sfx("pickup")
    fx.burst(pos, GameData.rarity_color(player.weapon_rarity()), 20, 220.0, 2.6)
    if old == "":
        hint_msg("获得：%s　DPS %d" % [player.weapon_name(), int(_dps(wid))], 2.0)
    else:
        # 换下来的枪不凭空消失，掉在脚边，随时可以按 E 再换回来
        var drop_pos: Vector2 = player.global_position + Vector2(randf_range(-20.0, 20.0), randf_range(10.0, 24.0))
        _spawn_pickup("weapon", drop_pos, old)
        fx.burst(drop_pos, GameData.rarity_color(str(GameData.WEAPONS[old]["rarity"])), 14, 180.0, 2.2)
        hint_msg("换枪：%s（DPS %d）　%s 已掉在脚边" % [
            player.weapon_name(), int(_dps(wid)), _wname(old)], 2.8)


## 只用来给玩家做“这把枪值不值得换”的粗对比，不吃任何加成
func _dps(wid: String) -> float:
    return GameData.weapon_dps(wid)


func on_pickup_heal(amount: float, pos: Vector2) -> void:
    on_pickup_item("heal", amount, pos)


## v13：所有非武器掉落统一在这里结算。掉落物是“续航补丁”，不抢武器的高光
## v19：silent=true 表示自动吸附拾取，只留飘字与特效，不占底部提示
func on_pickup_item(kind: String, amount: float, pos: Vector2, silent := false) -> void:
    if player == null:
        return
    play_sfx("pickup")
    match kind:
        "energy":
            player.add_energy(amount)
            fx.text(pos, amount, true)
            fx.ring(pos, Color(0.34, 0.95, 0.86), 46.0, 0.30)
            fx.burst(pos, Color(0.34, 0.95, 0.86), 14, 190.0, 2.2)
            if not silent:
                hint_msg("能量 +%d" % int(amount), 1.1)
        "shield":
            player.add_shield(amount)
            fx.text(pos, amount, false, Color(0.52, 0.80, 1.0))
            fx.ring(pos, Color(0.36, 0.66, 1.00), 46.0, 0.30)
            fx.burst(pos, Color(0.36, 0.66, 1.00), 14, 190.0, 2.2)
            if not silent:
                hint_msg("护盾 +%d" % int(amount), 1.1)
        "stamina":
            player.add_stamina(amount)
            fx.text(pos, amount, false, Color(0.74, 0.96, 0.44))
            fx.ring(pos, Color(0.64, 0.92, 0.34), 46.0, 0.30)
            fx.burst(pos, Color(0.64, 0.92, 0.34), 14, 190.0, 2.2)
            if not silent:
                hint_msg("体力 +%d" % int(amount), 1.1)
        "gold":
            gold += int(amount)
            fx.text(pos, amount, false, GameConfig.C_GOLD)
            fx.burst(pos, GameConfig.C_GOLD, 12, 170.0, 2.0)
            if not silent:
                hint_msg("金币 +%d" % int(amount), 1.0)
        "buff":
            player.trigger_frenzy(1)
            fx.ring(pos, Color(1.0, 0.62, 0.30), 70.0, 0.36)
            fx.burst(pos, Color(1.0, 0.66, 0.30), 18, 240.0, 2.6)
            hint_msg("临时增益　·　攻速 / 移速提升 6 秒", 1.6)
        _:
            player.heal(amount)
            fx.text(pos, amount, false)
            fx.ring(pos, Color(0.95, 0.42, 0.46), 46.0, 0.30)
            fx.burst(pos, Color(0.95, 0.42, 0.46), 14, 180.0, 2.2)
            if not silent:
                hint_msg("治疗 +%d" % int(amount), 1.1)


## 普通怪 22% 掉一件，精英必定掉两件
func _roll_drop(e) -> void:
    var chance := 0.22 * mod_v("drop")
    var elite := bool(e.get("elite")) if e.get("elite") != null else false
    if elite:
        chance = 1.0
    if randf() > chance:
        return
    var pos: Vector2 = e.position + Vector2(randf_range(-10.0, 10.0), randf_range(-6.0, 6.0))
    _spawn_drop(pos, true)
    if elite:
        _spawn_drop(pos + Vector2(randf_range(-28.0, 28.0), randf_range(-18.0, 18.0)), false)


## 抽一个掉落物：治疗最常用，增益最稀有
func _spawn_drop(pos: Vector2, allow_buff: bool) -> void:
    var roll := randf()
    var kind := "heal"
    var amount := 18.0
    if roll < 0.30:
        kind = "heal"
        amount = 18.0
    elif roll < 0.56:
        kind = "energy"
        amount = 32.0
    elif roll < 0.70:
        kind = "shield"
        amount = 20.0
    elif roll < 0.82:
        kind = "stamina"
        amount = 45.0
    elif roll < 0.94 or not allow_buff:
        kind = "gold"
        amount = float(12 + randi() % 10)
    else:
        kind = "buff"
        amount = 1.0
    _spawn_pickup(kind, pos, "", amount)


# ============================================================
#  强化
# ============================================================

func _open_upgrade() -> void:
    if state != "playing":
        return
    upgrade_options = _roll_upgrades(3)
    if upgrade_options.is_empty():
        return
    state = "upgrade"
    Engine.time_scale = 1.0
    hovered_card = -1
    play_sfx("levelup")


func _roll_upgrades(n: int) -> Array:
    var pool: Array = []
    for u in GameData.UPGRADES:
        var lvl: int = 0
        if player != null and player.has_method("upgrade_level"):
            lvl = player.upgrade_level(str(u["id"]))
        if lvl < int(u.get("max", 5)):
            pool.append(u)
    pool.shuffle()
    var out: Array = []
    for i in mini(n, pool.size()):
        var u: Dictionary = pool[i]
        var tag := str(u.get("tag", "special"))
        var cnt: int = 0
        if player != null:
            cnt = int(player.tag_counts.get(tag, 0))
        out.append({
            "id": str(u["id"]), "name": str(u["name"]), "tag": tag,
            "desc": "【%s %d/3】%s" % [GameData.tag_name(tag), cnt % 3, str(u["desc"])],
        })
    return out


func choose_upgrade(i: int) -> void:
    if state != "upgrade":
        return
    if i < 0 or i >= upgrade_options.size():
        return
    var up: Dictionary = upgrade_options[i]
    if player != null:
        player.apply_upgrade(str(up["id"]))
    play_sfx("ui")
    state = "playing"
    upgrade_options = []
    hovered_card = -1
    hint_msg("强化：%s" % str(up["name"]), 2.0)


func card_rects() -> Array:
    var out: Array = []
    var w := 300.0
    var h := 300.0
    var gap := 34.0
    var total := w * 3.0 + gap * 2.0
    var x0: float = (GameConfig.VIEW_W - total) * 0.5
    var y0 := 206.0
    for i in 3:
        out.append(Rect2(x0 + float(i) * (w + gap), y0, w, h))
    return out


func char_card_rects() -> Array:
    var out: Array = []
    var n: int = GameData.CHARACTERS.size()
    var w := 262.0
    var h := 420.0
    var gap := 22.0
    var total := w * float(n) + gap * float(n - 1)
    var x0: float = (GameConfig.VIEW_W - total) * 0.5
    for i in n:
        out.append(Rect2(x0 + float(i) * (w + gap), 218.0, w, h))
    return out


# ============================================================
#  输入
# ============================================================

func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo:
        var k: int = event.keycode
        # v24：显示大小。默认窗口 1600×900（1280×720 内容等比放大 1.25），F11 切全屏
        if k == KEY_F11:
            var cur := DisplayServer.window_get_mode()
            if cur == DisplayServer.WINDOW_MODE_FULLSCREEN \
                    or cur == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
                DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
                hint_msg("窗口模式", 1.2)
            else:
                DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
                hint_msg("全屏　·　F11 切回窗口", 1.8)
            _save_prefs()
            return
        if k == KEY_M:
            music_on = not music_on
            if _music != null:
                if music_on:
                    _music.volume_db = -14.0
                    if not _music.playing and _music.stream != null:
                        _music.play()
                else:
                    _music.stop()
            hint_msg("音乐：%s" % ("开" if music_on else "关"), 1.0)
            _save_prefs()
            return
        match state:
            "menu":
                if k == KEY_U:
                    state = "meta"
                    hovered_perk = -1
                    play_sfx("ui")
                    return
                if k >= KEY_1 and k <= KEY_4:
                    start_run(k - KEY_1)
                    return
                if k == KEY_ESCAPE:
                    get_tree().quit()
                    return
            "meta":
                if k == KEY_U or k == KEY_ESCAPE:
                    state = "menu"
                    play_sfx("ui")
                    return
                if k >= KEY_1 and k <= KEY_3:
                    var ids: Array = []
                    for perk in GameData.META_PERKS:
                        ids.append(str(perk["id"]))
                    buy_perk(str(ids[k - KEY_1]))
                    return
            "playing":
                if k == KEY_E:
                    _do_interact()
                    return
                if k == KEY_TAB:
                    show_stats = not show_stats
                    play_sfx("ui")
                    return
                if k == KEY_ESCAPE:
                    state = "paused"
                    Engine.time_scale = 1.0
                    play_sfx("ui")
                    return
            "paused":
                if k == KEY_ESCAPE:
                    state = "playing"
                    play_sfx("ui")
                    return
                if k == KEY_R:
                    back_to_menu()
                    return
            "upgrade":
                if k >= KEY_1 and k <= KEY_3:
                    choose_upgrade(k - KEY_1)
                    return
            "dead", "win":
                if k == KEY_R:
                    restart_run()
                    return
                if k == KEY_ESCAPE:
                    back_to_menu()
                    return
                if k == KEY_N and state == "win":
                    start_endless()
                    return

    if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
        _on_click(event.position)

    if event is InputEventMouseMotion:
        _on_mouse_move(event.position)


func _on_click(pos: Vector2) -> void:
    if state == "menu":
        var rs: Array = char_card_rects()
        for i in rs.size():
            if (rs[i] as Rect2).has_point(pos):
                start_run(i)
                return
        if meta_menu_rect().has_point(pos):
            state = "meta"
            hovered_perk = -1
            play_sfx("ui")
            return
    elif state == "meta":
        var pcs: Array = meta_card_rects()
        var ids: Array = []
        for perk in GameData.META_PERKS:
            ids.append(str(perk["id"]))
        for i in pcs.size():
            if i < ids.size() and (pcs[i] as Rect2).has_point(pos):
                buy_perk(str(ids[i]))
                return
        if meta_close_rect().has_point(pos):
            state = "menu"
            play_sfx("ui")
            return
    elif state == "upgrade":
        var cs: Array = card_rects()
        for i in cs.size():
            if i < upgrade_options.size() and (cs[i] as Rect2).has_point(pos):
                choose_upgrade(i)
                return


func _on_mouse_move(pos: Vector2) -> void:
    if state == "menu":
        hovered_char = -1
        var rs: Array = char_card_rects()
        for i in rs.size():
            if (rs[i] as Rect2).has_point(pos):
                hovered_char = i
    elif state == "meta":
        hovered_perk = -1
        var pcs: Array = meta_card_rects()
        for i in pcs.size():
            if (pcs[i] as Rect2).has_point(pos):
                hovered_perk = i
    elif state == "upgrade":
        hovered_card = -1
        var cs: Array = card_rects()
        for i in cs.size():
            if (cs[i] as Rect2).has_point(pos):
                hovered_card = i


# ============================================================
#  存档
# ============================================================

func _save_path() -> String:
    # v25：headless（自测）与工具场景（截图）落独立存档。原来每跑一轮回归都把
    # total_runs 和 best_floor 写进玩家真存档，存档里那个 874 局就是这么长出来的
    if use_test_save or DisplayServer.get_name() == "headless":
        return "user://save_test.cfg"
    return "user://save.cfg"


func _load_save() -> void:
    var cf := ConfigFile.new()
    if cf.load(_save_path()) != OK:
        _refresh_meta()
        return
    best_floor = int(cf.get_value("record", "best_floor", 0))
    best_kills = int(cf.get_value("record", "best_kills", 0))
    total_runs = int(cf.get_value("record", "total_runs", 0))
    soul = int(cf.get_value("meta", "soul", 0))
    for perk in GameData.META_PERKS:
        var pid := str(perk["id"])
        perk_levels[pid] = clampi(int(cf.get_value("meta", pid, 0)), 0, int(perk["max"]))
    _refresh_meta()
    # v25：音频与窗口偏好跟着存档走，不用每次启动再按一遍 M / F11
    music_on = bool(cf.get_value("prefs", "music_on", music_on))
    if bool(cf.get_value("prefs", "fullscreen", false)) \
            and DisplayServer.get_name() != "headless":
        DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)


func _is_fullscreen() -> bool:
    var mode := DisplayServer.window_get_mode()
    return mode == DisplayServer.WINDOW_MODE_FULLSCREEN \
            or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN


## 只动 [prefs] 段：先读旧文件再写，record / meta 一个字都不碰
func _save_prefs() -> void:
    var cf := ConfigFile.new()
    cf.load(_save_path())
    cf.set_value("prefs", "music_on", music_on)
    cf.set_value("prefs", "fullscreen", _is_fullscreen())
    cf.save(_save_path())


func _save_records() -> void:
    if floor_index > best_floor:
        best_floor = floor_index
    if kills > best_kills:
        best_kills = kills
    var cf := ConfigFile.new()
    # v25：先读一遍，保住 [prefs] 段，不然一局结束就把窗口/静音设置抹了
    cf.load(_save_path())
    cf.set_value("record", "best_floor", best_floor)
    cf.set_value("record", "best_kills", best_kills)
    cf.set_value("record", "total_runs", total_runs)
    cf.set_value("meta", "soul", soul)
    for pid in perk_levels.keys():
        cf.set_value("meta", pid, int(perk_levels.get(pid, 0)))
    cf.save(_save_path())


# ---- v18：魂火天赋 ----

func _refresh_meta() -> void:
    meta_gold_mult = 1.0 + 0.05 * float(perk_levels.get("greed", 0))


func perk_level(id: String) -> int:
    return int(perk_levels.get(id, 0))


func perk_next_cost(id: String) -> int:
    for perk in GameData.META_PERKS:
        if str(perk["id"]) == id:
            var lv: int = perk_level(id)
            if lv >= int(perk["max"]):
                return -1
            var costs: Array = perk["costs"]
            return int(costs[lv])
    return -1


func buy_perk(id: String) -> bool:
    var cost: int = perk_next_cost(id)
    if cost < 0:
        hint_msg("这条天赋已经满了", 1.6)
        return false
    if soul < cost:
        play_sfx("ui")
        hint_msg("魂火不足：还差 %d" % (cost - soul), 1.6)
        return false
    soul -= cost
    perk_levels[id] = perk_level(id) + 1
    _refresh_meta()
    _save_records()
    play_sfx("levelup")
    hint_msg("天赋提升：%s → %d 级" % [_perk_name(id), perk_level(id)], 2.2)
    return true


func _perk_name(id: String) -> String:
    for perk in GameData.META_PERKS:
        if str(perk["id"]) == id:
            return str(perk["name"])
    return id


## 开局把永久天赋灌进玩家：只在新角色被创建时调用一次
func _apply_meta(p) -> void:
    if p == null:
        return
    var vigor: int = perk_level("vigor")
    if vigor > 0:
        p.max_hp += 8.0 * float(vigor)
        p.hp = p.max_hp
    var edge: int = perk_level("edge")
    if edge > 0:
        p.dmg_mult *= 1.0 + 0.06 * float(edge)
    var greed: int = perk_level("greed")
    if greed > 0:
        gold += 30 * greed
    _refresh_meta()


## 一局结束把魂火入账，只结算一次
func _bank_soul() -> void:
    if _soul_banked:
        return
    _soul_banked = true
    var grade: Dictionary = run_grade()
    last_soul_gain = GameData.soul_reward(kills, floor_index, str(grade["grade"])) + bounty_soul
    soul += last_soul_gain


func meta_menu_rect() -> Rect2:
    return Rect2(GameConfig.VIEW_W * 0.5 - 96.0, 692.0, 192.0, 32.0)


func meta_panel_rect() -> Rect2:
    return Rect2(180, 70, 920, 580)


func meta_card_rects() -> Array:
    var out: Array = []
    var p := meta_panel_rect()
    var w := 246.0
    var gap := 26.0
    var total: float = w * 3.0 + gap * 2.0
    var x0: float = p.get_center().x - total * 0.5
    for i in 3:
        out.append(Rect2(x0 + float(i) * (w + gap), p.position.y + 168.0, w, 268.0))
    return out


func meta_close_rect() -> Rect2:
    var p := meta_panel_rect()
    return Rect2(p.get_center().x - 70.0, p.end.y - 62.0, 140.0, 36.0)


func _wname(wid: String) -> String:
    var w: Dictionary = GameData.WEAPONS.get(wid, {})
    return str(w.get("name", wid))
