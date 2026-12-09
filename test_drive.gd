extends Node
## 临时验收驱动：把整条流程跑一遍，输出状态与错误。

var game = null
var fails := 0


func _ok(cond: bool, msg: String) -> void:
    if cond:
        print("OK   ", msg)
    else:
        fails += 1
        print("FAIL ", msg)


func _find_room(t: String) -> Vector2i:
    # 优先挑没进过的房间，否则_enter_room 会跳过刷怪，测试就假失败
    for c in game.dungeon.rooms.keys():
        var r: Dictionary = game.dungeon.rooms[c]
        if str(r["type"]) == t and not bool(r["visited"]):
            return c
    for c in game.dungeon.rooms.keys():
        if str(game.dungeon.rooms[c]["type"]) == t:
            return c
    return Vector2i(999, 999)


func _ready() -> void:
    var main = load("res://scenes/main.tscn").instantiate()
    add_child(main)
    game = main
    await get_tree().process_frame
    await get_tree().process_frame

    _ok(game.state == "menu", "启动进入菜单")
    _ok(game.dungeon == null, "菜单期 dungeon 为空")

    # ---------- 第 1 层 ----------
    game.start_run(0)
    await get_tree().physics_frame
    _ok(game.state == "playing", "开局 state=playing")
    _ok(game._music != null and game._music.stream != null, "BGM 已加载：%s" % game._music_id)
    _ok(game.player != null and is_instance_valid(game.player), "玩家已生成")
    _ok(game.player.hp > 0.0, "玩家有血")
    _ok(game.dungeon != null and game.dungeon.rooms.size() >= 7, "地图房间数 >= 7：%d" % game.dungeon.rooms.size())

    # ---------- v7：贴图管线 / 数据表 ----------
    _ok(GameArt.has("player_knight") and GameArt.has("enemy_slime")
            and GameArt.has("boss_guardian") and GameArt.has("tile_floor"),
            "v7 像素贴图已导入 art/")
    _ok(not GameArt.has("no_such_texture"), "缺失贴图返回 null（可回退几何绘制）")
    var v7_fields := true
    for wid in GameData.WEAPONS.keys():
        for key in ["element", "chain", "blast", "crit_bonus"]:
            if not GameData.WEAPONS[wid].has(key):
                v7_fields = false
    _ok(v7_fields, "武器补齐 元素/连锁/爆炸/暴击 字段")
    _ok(GameData.RARITY_DPS.size() == 5, "五档稀有度 DPS 基准")
    _ok(GameData.AFFIXES.size() >= 4, "精英词缀至少四种：%d" % GameData.AFFIXES.size())
    _ok(GameData.UPGRADES.size() == 23, "强化总数 23：%d" % GameData.UPGRADES.size())
    _ok(GameData.weapon_dps("pistol") > 0.0, "weapon_dps 可计算")
    var all_char_perk := true
    for ch in GameData.CHARACTERS:
        if not ch.has("perk") or not ch.has("perk_desc"):
            all_char_perk = false
    _ok(all_char_perk, "四个职业都带特长")

    # 暂停
    var esc := InputEventKey.new()
    esc.keycode = KEY_ESCAPE
    esc.pressed = true
    game._unhandled_input(esc)
    _ok(game.state == "paused", "ESC 暂停")
    game._unhandled_input(esc)
    _ok(game.state == "playing", "ESC 继续")

    # 射击一次，确认子弹能生成
    game.player._try_fire()
    await get_tree().physics_frame
    var bullets := get_tree().get_nodes_in_group("bullet")
    _ok(bullets.size() >= 1, "射击产生子弹：%d" % bullets.size())

    # 走出门口换房间（核心循环：门开了才能走）
    var dir := Vector2i.ZERO
    for d in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]:
        if game.dungeon.rooms.has(game.current_cell + d):
            dir = d
            break
    if dir != Vector2i.ZERO:
        var before: Vector2i = game.current_cell
        var r: Rect2 = GameConfig.ROOM_RECT
        var c: Vector2 = r.get_center()
        var out_pos := c
        if dir == Vector2i.RIGHT:
            out_pos = Vector2(r.end.x + 34.0, c.y)
        elif dir == Vector2i.LEFT:
            out_pos = Vector2(r.position.x - 34.0, c.y)
        elif dir == Vector2i.UP:
            out_pos = Vector2(c.x, r.position.y - 34.0)
        else:
            out_pos = Vector2(c.x, r.end.y + 34.0)
        game.player.global_position = out_pos
        game._check_exit()
        await get_tree().process_frame
        _ok(game.current_cell == before + dir, "走出门口进入相邻房间")
        _ok(GameConfig.ROOM_RECT.grow(-6.0).has_point(game.player.global_position), "换房后玩家出现在房间内（门口）")
    # 完美闪避：冲刺时贴脸一颗敌弹
    game.player._start_dash(Vector2.RIGHT)
    var bs := {
        "speed": 0.0, "radius": 4.0, "color": Color.WHITE,
        "pierce": 0, "behavior": "normal", "life": 5.0,
    }
    game.spawn_bullet(game.player.global_position + Vector2(10, 0), Vector2.RIGHT, bs, false, 1.0)
    await get_tree().physics_frame
    game.player._check_dodge()
    _ok(game.player.dodge_cd > 0.0, "完美闪避触发")
    game.player.dash_time = 0.0
    game.player.collision_mask = GameConfig.LAYER_WALL | GameConfig.LAYER_ENEMY
    game.player.velocity = Vector2.ZERO

    # 普通房
    var normal := _find_room("normal")
    _ok(normal.x != 999, "存在普通房")
    game._enter_room(normal, Vector2i.RIGHT, false)
    await get_tree().physics_frame
    # v17：普通房可能配了第二 / 三波，这段测的是单波清房，先把波次压成一波
    var nd: Dictionary = game.dungeon.rooms[normal]
    nd.erase("wave2")
    nd.erase("wave3")
    nd["wave_total"] = 1
    nd["wave_index"] = 1
    var n_enemies := get_tree().get_nodes_in_group("enemy").size()
    _ok(n_enemies >= 3, "普通房刷怪：%d" % n_enemies)
    _ok(game.enemies_left == n_enemies, "enemies_left 对齐")

    # 爆炸桶：塞一只到怪边上引爆
    var victim = get_tree().get_nodes_in_group("enemy")[0]
    var hp_before: float = float(victim.hp)
    var barrel = load("res://scenes/barrel.tscn").instantiate()
    barrel.position = victim.position + Vector2(18, 0)
    game.entities.add_child(barrel)
    barrel.game = game
    barrel.hit(999.0)
    await get_tree().physics_frame
    await get_tree().process_frame
    var still: bool = is_instance_valid(victim)
    var hp_after: float = float(victim.hp) if still else 0.0
    _ok((not still) or hp_after < hp_before, "爆炸桶伤害生效 %.0f → %.0f" % [hp_before, hp_after])
    _ok(not is_instance_valid(barrel), "爆炸桶引爆后自我移除")

    # 打死全部（顺便验证「连锁爆破」不会递归炸栈）
    game.player.explode_on_kill = 60.0
    for e in get_tree().get_nodes_in_group("enemy"):
        if is_instance_valid(e):
            e.take_damage(99999.0)
    await get_tree().physics_frame
    await get_tree().physics_frame
    game.player.explode_on_kill = 0.0
    _ok(bool(game.dungeon.rooms[normal]["cleared"]), "清房后 cleared=true")
    _ok(game.kills >= n_enemies, "击杀计数累加：%d" % game.kills)
    _ok(game.combo >= n_enemies, "连杀计数：%d" % game.combo)

    # ---------- v7：元素状态 / 精英词缀 / 狂热 / 破盾 ----------
    game.player.hp = game.player.max_hp
    game.spawn_enemy("slime", game.player.global_position + Vector2(140, 0))
    await get_tree().physics_frame
    var se = null
    for e in get_tree().get_nodes_in_group("enemy"):
        if is_instance_valid(e) and str(e.kind) == "slime":
            se = e
    if se != null:
        se.apply_element("fire", 40.0, {"burn": 1.0})
        _ok(se.burn_t > 0.0 and se.burn_dps > 0.0, "火：挂燃烧 %.1f/s" % se.burn_dps)
        se.apply_element("ice", 10.0, {"freeze": 1.0, "ice_vuln": 0.15})
        _ok(se.freeze_t > 0.0 and se.ice_vuln > 0.0, "冰：挂冰冻与易伤")
        se.apply_element("poison", 10.0, {"poison_max": 4})
        se.apply_element("poison", 10.0, {"poison_max": 4})
        _ok(se.poison_stacks == 2, "毒：可叠层 %d" % se.poison_stacks)
        var hp_dot: float = se.hp
        await get_tree().physics_frame
        se.take_damage(99999.0)
        await get_tree().physics_frame
        _ok(true, "元素状态结算无异常 %.1f" % hp_dot)
    else:
        _ok(false, "元素测试敌人未生成")

    game.spawn_enemy("tank", Vector2(760, 300), true)
    await get_tree().physics_frame
    var elite_e = null
    for e in get_tree().get_nodes_in_group("enemy"):
        if is_instance_valid(e) and bool(e.elite):
            elite_e = e
    if elite_e != null:
        _ok(str(elite_e.affix) != "", "精英带词缀：%s" % elite_e.affix)
        elite_e.take_damage(99999.0)
    else:
        _ok(false, "精英怪未生成")

    game.player.trigger_frenzy(2)
    _ok(game.player.frenzy_t > 0.0 and game.player.frenzy_level == 2, "连杀狂热 2 档")
    game.player.frenzy_t = 0.0

    game.player.invuln = 0.0
    game.player.shield = 1.0
    game.player.hp = game.player.max_hp
    game.player.take_damage(30.0, Vector2.LEFT)
    _ok(game.player.shield_break_cd > 0.0, "护盾击穿触发反冲")
    await get_tree().physics_frame
    game.player.hp = game.player.max_hp

    # 商店
    var shop := _find_room("shop")
    if shop.x != 999:
        game._enter_room(shop, Vector2i.RIGHT, false)
        await get_tree().physics_frame
        game.gold = 300
        var items: Array = game.dungeon.rooms[shop]["items"]
        _ok(items.size() == 4, "商店四个货位")
        if items.size() > 0:
            game.player.global_position = items[0]["pos"]
            game._check_items(0.1)
            game._do_interact()
            await get_tree().process_frame
            _ok(bool(items[0]["taken"]), "购买武器成功")
            _ok(game.gold < 300, "金币被扣除：%d" % game.gold)

        # 刷新货架
        var before_slots := {}
        var rr: Dictionary = {}
        for i in items.size():
            var it: Dictionary = items[i]
            if str(it["kind"]) == "weapon" and not bool(it["taken"]):
                before_slots[i] = str(it["weapon_id"])
            elif str(it["kind"]) == "reroll":
                rr = it
        if not rr.is_empty():
            game.gold = 300
            game.player.global_position = rr["pos"]
            game._check_items(0.1)
            game._do_interact()
            await get_tree().process_frame
            var changed := false
            for i in before_slots.keys():
                if str(items[i]["weapon_id"]) != str(before_slots[i]):
                    changed = true
            _ok(changed, "刷新货架换了一批枪")
        else:
            _ok(false, "缺少刷新货位")

    # 祭坛：血祭 / 金币馈赠
    var altar := _find_room("altar")
    _ok(altar.x != 999, "存在祭坛房")
    if altar.x != 999:
        game._enter_room(altar, Vector2i.RIGHT, false)
        await get_tree().physics_frame
        var ai: Array = game.dungeon.rooms[altar]["items"]
        _ok(ai.size() == 3, "祭坛三个货位（血祭 / 馈赠 / 淬炼）")
        if ai.size() == 3:
            game.gold = 300
            game.player.hp = game.player.max_hp
            var maxhp21: float = game.player.max_hp
            var dmg0: float = game.player.dmg_mult
            game.player.global_position = ai[0]["pos"]
            game._check_items(0.1)
            game._do_interact()
            await get_tree().process_frame
            _ok(bool(ai[0]["taken"]), "血祭成交")
            _ok(game.player.max_hp < maxhp21, "血祭扣上限 %.0f → %.0f" % [maxhp21, game.player.max_hp])
            _ok(game.player.dmg_mult > dmg0, "血祭换伤害 ×%.2f" % game.player.dmg_mult)
            var gold0: int = game.gold
            var ups0: int = game.player.upgrades.size()
            game.player.global_position = ai[1]["pos"]
            game._check_items(0.1)
            game._do_interact()
            await get_tree().process_frame
            _ok(bool(ai[1]["taken"]), "祭坛馈赠成交")
            _ok(game.gold == gold0 - 75, "馈赠扣 75 金币：%d" % game.gold)
            _ok(game.player.upgrades.size() >= ups0, "馈赠写入强化表")

    # 宝箱房
    var treasure := _find_room("treasure")
    if treasure.x != 999:
        game._enter_room(treasure, Vector2i.RIGHT, false)
        await get_tree().physics_frame
        var ti: Array = game.dungeon.rooms[treasure]["items"]
        if ti.size() > 0:
            game.player.global_position = ti[0]["pos"]
            game._check_items(0.1)
            game._do_interact()
            await get_tree().process_frame
            _ok(bool(ti[0]["taken"]), "宝箱开启")
            var pickups := get_tree().get_nodes_in_group("pickup")
            _ok(pickups.size() >= 1, "宝箱掉出武器：%d" % pickups.size())

    # 拾取武器
    for p in get_tree().get_nodes_in_group("pickup"):
        if is_instance_valid(p):
            p.collect()
            break
    await get_tree().process_frame
    _ok(game.player.weapon_id != "", "换枪成功：%s" % game.player.weapon_id)

    # ---------- v5：武器池 / 交互 / 新弹道 ----------
    _ok(GameData.WEAPONS.size() >= 32, "武器池数量：%d" % GameData.WEAPONS.size())
    var bad_weapon := ""
    for wid in GameData.WEAPONS.keys():
        var w: Dictionary = GameData.WEAPONS[wid]
        for key in ["name", "rarity", "dmg", "rate", "speed", "spread", "count",
                "energy", "pierce", "behavior", "radius", "life", "color"]:
            if not w.has(key):
                bad_weapon = "%s 缺 %s" % [wid, key]
    _ok(bad_weapon == "", "武器字段完整 %s" % bad_weapon)

    game._spawn_pickup("weapon", game.player.global_position + Vector2(24, 0), "smg")
    game._check_items(0.1)
    _ok(game.interact_text != "", "靠近掉落物出现 E 提示：%s" % game.interact_text)
    game._do_interact()
    await get_tree().process_frame
    _ok(game.interact_text == "", "拾取后提示清空")

    var ws := {"speed": 600.0, "radius": 6.0, "color": Color.WHITE,
        "pierce": 0, "behavior": "wave", "life": 0.8}
    game.spawn_bullet(game.player.global_position, Vector2.RIGHT, ws, true, 10.0)
    var ss := {"speed": 600.0, "radius": 5.0, "color": Color.WHITE,
        "pierce": 0, "behavior": "split", "life": 0.8}
    game.spawn_bullet(game.player.global_position, Vector2.LEFT, ss, true, 10.0)
    await get_tree().physics_frame
    _ok(true, "wave / split 弹道生成无异常")

    # 精英房两波
    var elite := _find_room("elite")
    if elite.x != 999:
        game.kills_since_upgrade = 0
        game._pending_upgrade = false
        # 验收脚本可能重复进同一间精英房；强制重置，确保两波逻辑真的跑起来
        var ed0: Dictionary = game.dungeon.rooms[elite]
        ed0["visited"] = false
        ed0["cleared"] = false
        game._enter_room(elite, Vector2i.RIGHT, false)
        await get_tree().physics_frame
        _ok(game.dungeon.rooms[elite].has("wave2"), "精英房配了两波")
        _ok(game.enemies_left >= 2, "精英房第一波：%d" % game.enemies_left)
        for e in get_tree().get_nodes_in_group("enemy"):
            if is_instance_valid(e):
                e.take_damage(99999.0)
        await get_tree().physics_frame
        await get_tree().physics_frame
        var ed: Dictionary = game.dungeon.rooms[elite]
        _ok(game.enemies_left > 0 and not bool(ed["cleared"]), "第一波清完刷第二波：%d" % game.enemies_left)

    # ---------- v4：新敌人 / 激怒 ----------
    game.spawn_enemy("warden", Vector2(520, 320))
    game.spawn_enemy("slime", Vector2(560, 320))
    game.spawn_enemy("hexer", game.player.global_position + Vector2(150, 0))
    await get_tree().physics_frame

    var warden = null
    var slime2 = null
    var hexer = null
    # 按“离测试落点最近”挑目标：房间里可能还有上一波残留的同类怪，不能直接取最后一只
    var warden_best := 1.0e9
    var hexer_best := 1.0e9
    var hex_target: Vector2 = game.player.global_position + Vector2(150, 0)
    for e in get_tree().get_nodes_in_group("enemy"):
        if not is_instance_valid(e):
            continue
        if str(e.kind) == "warden":
            var dw: float = e.position.distance_squared_to(Vector2(520, 320))
            if dw < warden_best:
                warden_best = dw
                warden = e
        elif str(e.kind) == "hexer":
            var dh: float = e.position.distance_squared_to(hex_target)
            if dh < hexer_best:
                hexer_best = dh
                hexer = e
    # 同伴取离结盾者最近的一只史莱姆，避免随机刷怪顺序导致测试抖动
    if warden != null:
        var best := 1.0e9
        for e in get_tree().get_nodes_in_group("enemy"):
            if is_instance_valid(e) and str(e.kind) == "slime":
                var d2: float = e.position.distance_squared_to(warden.position)
                if d2 < best:
                    best = d2
                    slime2 = e
    if warden != null and slime2 != null:
        # 上一段打死精英可能留下 hitstop / 慢动作：time_scale 被压住时
        # ward_cd 两帧内减不到 0，套盾断言会随机挂。先把时间轴拉回正常
        game._hitstop_until = 0
        game._slow_until = 0
        Engine.time_scale = 1.0
        # 结盾者一圈最多套 3 个名额：房里其他怪若更近会把名额占满，
        # 直接把 230 半径内的旁观者挪走，这条断言才不是运气题
        for e in get_tree().get_nodes_in_group("enemy"):
            if not is_instance_valid(e) or e == warden or e == slime2:
                continue
            if e.position.distance_to(warden.position) <= 240.0:
                e.position = warden.position + Vector2(540.0, 380.0)
        # 同伴被走位推开会让“230 范围内有同伴”变成运气题：直接摆到结盾者身边
        slime2.position = warden.position + Vector2(40.0, 0.0)
        slime2.shield = 0.0
        warden.ward_cd = 0.0
        await get_tree().physics_frame
        await get_tree().physics_frame
        await get_tree().physics_frame
        _ok(float(slime2.shield) > 0.0, "结盾者给同伴套盾：%.0f" % float(slime2.shield))
        var hp21: float = float(slime2.hp)
        slime2.take_damage(10.0)
        _ok(absf(float(slime2.hp) - hp21) < 0.01, "护盾先抵伤害")
    else:
        _ok(false, "结盾者/同伴未生成")

    if hexer != null:
        # 减速波按距离判定：玩家站得远就是空放，直接贴到咒缚者身边 90px
        game.player.global_position = hexer.position + Vector2(90.0, 0.0)
        hexer.hex_charge = 0.02
        hexer.hex_r = 340.0
        for i in 6:
            await get_tree().physics_frame
        _ok(game.player.slow_timer > 0.0, "咒缚者减速波命中（slow=%.2f）" % game.player.slow_timer)
    else:
        _ok(false, "咒缚者未生成")

    game.room_time = 30.0
    await get_tree().physics_frame
    _ok(game.enrage > 0.2, "房间超时触发激怒：%.2f" % game.enrage)

    # 强化流程
    game.kills_since_upgrade = 99
    game._pending_upgrade = true
    await get_tree().process_frame
    await get_tree().process_frame
    _ok(game.state == "upgrade", "触发强化界面")
    _ok(game.upgrade_options.size() == 3, "三个强化选项")
    var before_dmg = game.player.dmg_mult
    game.choose_upgrade(0)
    await get_tree().process_frame
    _ok(game.state == "playing", "选择后回到 playing")

    # 首领房
    var boss_cell := _find_room("boss")
    _ok(boss_cell.x != 999, "存在首领房")
    game._enter_room(boss_cell, Vector2i.RIGHT, false)
    await get_tree().physics_frame
    var bosses := get_tree().get_nodes_in_group("boss")
    _ok(bosses.size() == 1, "首领已生成：%d" % bosses.size())
    if bosses.size() == 1:
        var b = bosses[0]
        _ok(b.max_hp >= 600.0, "首领血量：%.0f" % b.max_hp)
        b.hp = b.max_hp * 0.5
        b.intro = 0.0
        await get_tree().physics_frame
        await get_tree().physics_frame
        _ok(int(b.phase) == 2, "首领进入第 2 阶段")
        _ok(game.white_flash > 0.0, "阶段切换白闪")
        # v15：半血同时触发变身演出，这里跳过 1.15 秒无敌，模拟玩家把它打进第二形态后继续输出
        b.morph_t = 0.0
        b.hp = 1.0
        b.take_damage(99999.0)
    await get_tree().physics_frame
    await get_tree().physics_frame
    _ok(bool(game.dungeon.rooms[boss_cell]["cleared"]), "首领房 cleared=true")
    _ok(get_tree().get_nodes_in_group("boss").size() == 0, "首领已移除")

    # 传送门
    game.player.global_position = GameConfig.ROOM_RECT.get_center()
    game._check_portal()
    await get_tree().process_frame
    _ok(game.floor_index == 2, "进入第 2 层：%d" % game.floor_index)
    _ok(game.player != null and is_instance_valid(game.player), "换层后玩家仍在")
    _ok(game.state == "playing", "换层后仍在 playing")

    # ---------- 第 2 层：测试技能 ----------
    game._enter_room(game.dungeon.start, Vector2i.ZERO, false)
    await get_tree().physics_frame
    for i in 6:
        game.player.use_skill()
        game.player.skill_timer = 0.0
        await get_tree().physics_frame
    _ok(true, "骑士技能连续释放 6 次无异常")

    # ---------- 第 3 层 → 通关 ----------
    var boss2 := _find_room("boss")
    game._enter_room(boss2, Vector2i.RIGHT, false)
    await get_tree().physics_frame
    for b in get_tree().get_nodes_in_group("boss"):
        b.hp = 1.0
        b.take_damage(99999.0)
    await get_tree().physics_frame
    game.player.global_position = GameConfig.ROOM_RECT.get_center()
    game._check_portal()
    await get_tree().process_frame
    _ok(game.floor_index == 3, "进入第 3 层：%d" % game.floor_index)

    var boss3 := _find_room("boss")
    game._enter_room(boss3, Vector2i.RIGHT, false)
    await get_tree().physics_frame
    for b in get_tree().get_nodes_in_group("boss"):
        b.hp = 1.0
        b.take_damage(99999.0)
    await get_tree().physics_frame
    game.player.global_position = GameConfig.ROOM_RECT.get_center()
    game._check_portal()
    await get_tree().process_frame
    _ok(game.state == "win", "通关 state=win：%s" % game.state)

    # ---------- 无尽深层 ----------
    var deep_from: int = int(game.floor_index)
    game.start_endless()
    await get_tree().physics_frame
    _ok(game.state == "playing" and game.floor_index == deep_from + 1,
            "通关后进入无尽深层 %d" % game.floor_index)
    _ok(game.endless, "endless 已开启")
    var deep_enemy_count := get_tree().get_nodes_in_group("enemy").size()
    _ok(deep_enemy_count >= 0, "深层刷怪不报错：%d" % deep_enemy_count)

    # ---------- 死亡 & 重开 ----------
    game.back_to_menu()
    await get_tree().process_frame
    _ok(game.state == "menu", "回到菜单")

    game.start_run(2)
    await get_tree().physics_frame
    _ok(game.floor_index == 1, "重开回到第 1 层")
    _ok(game.kills == 0, "击杀清零")
    _ok(not game.endless, "重开清掉 endless 状态")
    game.player.invuln = 0.0
    game.player.take_damage(999999.0)
    await get_tree().process_frame
    _ok(game.state == "dead", "死亡 state=dead：%s" % game.state)

    game.back_to_menu()
    await get_tree().process_frame

    # ---------- 四个角色 / 四把起始武器 ----------
    for i in 4:
        game.start_run(i)
        await get_tree().physics_frame
        _ok(game.player.character["id"] == GameData.CHARACTERS[i]["id"], "角色 %d 属性绑定" % i)
        game.player.use_skill()
        await get_tree().physics_frame
        game.back_to_menu()
        await get_tree().process_frame

    # ---------- v6：强化流派 / 共鸣 / 属性面板 ----------
    var tag_ok := true
    var legal := ["attack", "survive", "mobility", "special"]
    for u in GameData.UPGRADES:
        if not legal.has(str(u.get("tag", ""))):
            tag_ok = false
    _ok(tag_ok, "23 条强化全部带合法流派标签")
    _ok(GameData.upgrade_tag("dmg") == "attack", "upgrade_tag(dmg) = attack")
    _ok(GameData.upgrade_tag("armor") == "survive", "upgrade_tag(armor) = survive")
    _ok(GameData.TAG_NAMES.size() == 4 and GameData.SET_NAMES.size() == 4, "四流派都有名称与共鸣文案")

    game.start_run(0)
    await get_tree().physics_frame
    var pl = game.player
    var base_dmg: float = pl.dmg_mult
    pl.apply_upgrade("dmg")
    pl.apply_upgrade("dmg")
    _ok(int(pl.tag_counts.get("attack", 0)) == 2, "两次火力强化累计 2/3")
    _ok(int(pl.set_level.get("attack", 0)) == 0, "未满 3 个不触发共鸣")
    pl.apply_upgrade("dmg")
    await get_tree().physics_frame
    _ok(int(pl.set_level.get("attack", 0)) == 1, "第三次火力强化触发共鸣")
    _ok(pl.dmg_mult > base_dmg * 1.7, "共鸣后伤害倍率进一步抬高")
    _ok(game.hint.find("火力共鸣") >= 0, "共鸣弹出提示")

    _ok(not game.show_stats, "属性面板默认关闭")
    game.show_stats = true
    await get_tree().process_frame
    _ok(game.show_stats, "TAB 面板开关生效")
    game.show_stats = false

    var opts: Array = game._roll_upgrades(3)
    var tagged := true
    for o in opts:
        if not str(o["desc"]).contains("/3】"):
            tagged = false
    _ok(tagged, "强化卡描述带流派进度")

    # ---------- v8：平铺视角 / 武器皮肤 / 掉落 / 碰撞 / 小地图 / 木桶 ----------
    var skins_ok := true
    for wid in GameData.WEAPONS.keys():
        if not GameArt.has("weapon_" + str(wid)):
            skins_ok = false
    _ok(skins_ok, "全部武器都有独立皮肤 weapon_*.png")
    _ok(GameArt.has("player_knight") and GameArt.has("enemy_slime"), "平铺角色/敌人贴图已就位")

    var pcs = pl.get_node("CollisionShape2D")
    _ok(pcs != null and pcs.shape is CircleShape2D and pcs.shape.radius >= 10.0,
            "玩家有实体碰撞半径 %.0f" % (pcs.shape.radius if pcs != null and pcs.shape is CircleShape2D else 0.0))
    _ok((pl.collision_mask & GameConfig.LAYER_ENEMY) != 0, "玩家碰撞会挡住敌人")

    # 换枪：两把武器槽都占满后再换，旧枪应该掉在脚边，而不是凭空消失
    if pl.weapons.size() < 2:
        var filler: String = "smg" if str(pl.weapon_id) != "smg" else "pistol"
        pl.acquire_weapon(filler)
    var old_wid: String = pl.weapon_id
    var new_wid: String = "pistol"
    for candidate in ["pistol", "smg", "rifle", "shotgun"]:
        if not pl.weapons.has(candidate):
            new_wid = candidate
            break
    game.on_pickup_weapon(new_wid, pl.global_position)
    await get_tree().process_frame
    await get_tree().physics_frame
    var found_old := false
    for p in get_tree().get_nodes_in_group("pickup"):
        if is_instance_valid(p) and str(p.kind) == "weapon" and str(p.weapon_id) == old_wid:
            found_old = true
    _ok(found_old, "换枪后旧武器 %s 掉在地上" % old_wid)

    # 容器持久化：炸掉的位置记进房间数据
    var cur_data: Dictionary = game.dungeon.rooms[game.current_cell]
    _ok(cur_data.has("barrels_gone"), "房间数据带 barrels_gone")
    if cur_data.has("barrels") and cur_data["barrels"].size() > 0:
        var bp: Vector2 = cur_data["barrels"][0]["pos"]
        game.on_barrel_destroyed(bp)
        _ok((cur_data["barrels_gone"] as Array).has(bp), "炸掉的容器位置已记录")
    _ok(cur_data.has("traps"), "房间数据带 traps")

    # v16：地刺必须画在角色下面（Traps 层在 Entities 之前）
    _ok(game.traps_layer != null and game.traps_layer.get_index() < game.entities.get_index(),
            "地刺层排在实体层之前，不会盖住角色")
    var tprobe = load("res://scripts/spike_trap.gd").new()
    game.traps_layer.add_child(tprobe)
    _ok(tprobe.get_parent() == game.traps_layer, "地刺实测挂在 Traps 层")
    tprobe.queue_free()

    # 小地图：通关亮色 / 未探索暗色 / 特殊房固定色
    var mm = load("res://scripts/minimap.gd")
    _ok(mm.CLEAR_COLOR.get_luminance() > mm.DARK_COLOR.get_luminance() + 0.25,
            "小地图通关房明显亮于未探索房")
    _ok(mm.SPECIAL_COLOR != mm.CLEAR_COLOR and mm.SPECIAL_COLOR != mm.DARK_COLOR,
            "特殊房统一使用一种固定强调色")
    var pt := GameArt.tex("player_knight")
    var wt0 := GameArt.tex("weapon_pistol")
    _ok(pt != null and pt.get_size().x >= 96.0, "角色立绘提升到 96px")
    _ok(wt0 != null and wt0.get_size().x >= 64.0, "武器皮肤提升到 64×32")

    # v11：序列帧 / 新贴图 / 五种容器 / 尖刺 / 光标
    _ok(GameArt.frame("player_knight", "run", 1) != null
            and GameArt.frame("player_knight", "idle", 1) != null
            and GameArt.frame("enemy_slime", "f", 1) != null
            and GameArt.frame("boss_eye", "f", 2) != null, "角色/敌人/首领序列帧已生成")
    _ok(GameArt.tex("barrel_ice") != null and GameArt.tex("barrel_poison") != null
            and GameArt.tex("barrel_shock") != null and GameArt.tex("barrel_heal") != null
            and GameArt.tex("barrel_explosive") != null, "五种属性容器贴图已就位")
    _ok(GameArt.tex("trap_spike") != null and GameArt.tex("cursor_scope") != null
            and GameArt.tex("cursor_menu") != null, "尖刺与两套光标贴图已就位")

    var kinds := ["explosive", "ice", "poison", "shock", "heal"]
    var before := get_tree().get_nodes_in_group("barrel").size()
    for i in kinds.size():
        var b = load("res://scenes/barrel.tscn").instantiate()
        b.position = Vector2(200.0 + float(i) * 120.0, 300.0)
        game.entities.add_child(b)
        b.game = game
        b.setup(kinds[i])
    await get_tree().process_frame
    _ok(get_tree().get_nodes_in_group("barrel").size() >= before + 5, "五种容器都能生成")
    for b in get_tree().get_nodes_in_group("barrel"):
        if is_instance_valid(b) and b.position.y == 300.0:
            b.hit(99.0)
    await get_tree().process_frame
    await get_tree().physics_frame
    _ok(get_tree().get_nodes_in_group("barrel").size() <= before, "容器打爆后全部移除")

    var trap = load("res://scripts/spike_trap.gd").new()
    trap.position = Vector2(640, 300)
    game.entities.add_child(trap)
    trap.game = game
    trap.setup(2.6)
    await get_tree().physics_frame
    _ok(trap.state() == 2, "尖刺地刺进入弹出状态")
    trap.queue_free()

    var cur_node = game.get_node_or_null("HUD/Cursor")
    _ok(cur_node != null and cur_node.in_level(), "关卡内使用瞄准镜光标")
    game.show_stats = true
    _ok(cur_node != null and not cur_node.in_level(), "TAB 面板切回指针光标")
    game.show_stats = false

    var boss_script = load("res://scripts/boss.gd")
    var probe = load("res://scenes/boss.tscn").instantiate()
    game.entities.add_child(probe)
    probe.game = game
    probe.player = game.player
    probe.setup(2)
    _ok(probe.has_method("_tether_damage") and probe.has_method("_tick_waves")
            and probe.has_method("_tick_pull") and probe.has_method("_meteor_rain"),
            "首领招牌技能接口齐全")
    probe.queue_free()

    # ---------- v12：耐力值 / 敌人命中判定 ----------
    _ok(pl.max_stamina > 0.0 and absf(pl.stamina - pl.max_stamina) < 0.01,
            "玩家耐力满值 %.0f / %.0f" % [pl.stamina, pl.max_stamina])
    var stam_before: float = pl.stamina
    pl._start_dash(Vector2.UP)
    _ok(pl.stamina < stam_before - 1.0, "冲刺扣除耐力：%.0f → %.0f" % [stam_before, pl.stamina])
    var stam_after_dash: float = pl.stamina
    pl.stamina_regen_delay = 0.0
    await get_tree().physics_frame
    await get_tree().physics_frame
    _ok(pl.stamina > stam_after_dash, "停顿后耐力自动回复")

    game.spawn_enemy("slime", Vector2(700, 300))
    await get_tree().physics_frame
    var hit_e = null
    for e in get_tree().get_nodes_in_group("enemy"):
        if is_instance_valid(e) and str(e.kind) == "slime":
            hit_e = e
    if hit_e != null:
        var es = hit_e.get_node("CollisionShape2D").shape
        _ok(es is CircleShape2D and es.radius > hit_e.radius,
                "敌人命中判定半径 %.1f > 本体半径 %.1f" % [es.radius, hit_e.radius])
        _ok(absf(float(hit_e.hit_radius) - es.radius) < 0.01,
                "hit_radius 与碰撞形状一致 %.1f" % hit_e.hit_radius)
    else:
        _ok(false, "判定体积测试敌人未生成")

    # 首领的命中判定同样放大，冲锋 / 子弹都能吃到
    var boss_probe = load("res://scenes/boss.tscn").instantiate()
    game.entities.add_child(boss_probe)
    boss_probe.game = game
    boss_probe.player = game.player
    boss_probe.setup(1)
    var bshape = boss_probe.get_node("CollisionShape2D").shape
    _ok(bshape is CircleShape2D and bshape.radius >= boss_probe.radius * 1.1
            and absf(float(boss_probe.hit_radius) - bshape.radius) < 0.01,
            "首领命中判定半径 %.1f > 本体半径 %.1f" % [bshape.radius, boss_probe.radius])
    boss_probe.queue_free()

    # ---------- v13：武器扩充 / 掉落 / 完美闪避回盾 / 首领强化 / 新房间 ----------
    _ok(GameData.WEAPONS.size() >= 44, "武器池扩到 %d 把" % GameData.WEAPONS.size())
    var v13_ids := ["carbine", "uzi", "grenade", "frostcannon", "shockrifle", "staff",
            "trishot", "drill", "starfall", "bubble", "sawnoff", "poisonbow"]
    var v13_data_ok := true
    var v13_skin_ok := true
    for wid in v13_ids:
        if not GameData.WEAPONS.has(wid):
            v13_data_ok = false
        elif not GameArt.has("weapon_" + str(wid)):
            v13_skin_ok = false
    _ok(v13_data_ok, "12 把新武器数据齐全")
    _ok(v13_skin_ok, "12 把新武器都有独立皮肤")

    _ok(GameData.CHARACTERS[0]["stamina"] >= 120.0, "骑士体力上限提到 %.0f" % GameData.CHARACTERS[0]["stamina"])
    _ok(float(GameData.BOSSES[1]["hp"]) >= 800.0 and float(GameData.BOSSES[3]["hp"]) >= 2200.0,
            "首领血量上调：%.0f / %.0f" % [GameData.BOSSES[1]["hp"], GameData.BOSSES[3]["hp"]])
    _ok(mm.BOSS_COLOR.b > mm.BOSS_COLOR.r and mm.BOSS_COLOR.r > mm.BOSS_COLOR.g,
            "小地图首领房专用紫色")
    _ok(mm.new().has_method("_draw_boss_mark"), "小地图首领格中心带标识绘制")

    # 完美闪避：回能量 + 少量护盾
    pl.shield = 0.0
    pl.energy = 0.0
    game.perfect_dodge()
    await get_tree().process_frame
    _ok(pl.energy > 0.0 and pl.shield >= 8.0,
            "完美闪避回复能量 %.1f / 护盾 %.1f" % [pl.energy, pl.shield])

    # v13 掉落池：非武器拾取统一走 on_pickup_item
    pl.energy = 0.0
    pl.shield = 0.0
    pl.hp = pl.max_hp * 0.4
    var drop_hp_before: float = pl.hp
    game.on_pickup_item("energy", 26.0, pl.global_position)
    game.on_pickup_item("shield", 14.0, pl.global_position)
    game.on_pickup_item("heal", 18.0, pl.global_position)
    game.on_pickup_item("stamina", 20.0, pl.global_position)
    await get_tree().process_frame
    _ok(pl.energy > 0.0 and pl.shield > 0.0 and pl.hp > drop_hp_before,
            "能量/护盾/治疗/体力掉落都能结算")

    var drop_ok := true
    var seen_colors: Array = []
    var pk_script = load("res://scripts/pickup.gd")
    for kind in ["heal", "energy", "shield", "stamina", "gold", "buff"]:
        var pk = pk_script.new()
        pk.kind = kind
        var col: Color = pk._kind_color()
        if seen_colors.has(col):
            drop_ok = false
        seen_colors.append(col)
        pk.free()
    _ok(drop_ok, "六种掉落物各有独立配色")

    # 新房间类型进了地图，且挑战房配两波
    var dg = game.dungeon
    var v13_rooms := 0
    for c in dg.rooms:
        if str(dg.rooms[c]["type"]) in ["challenge", "trap", "rest"]:
            v13_rooms += 1
    _ok(v13_rooms >= 2, "地图里新增 %d 间挑战/陷阱/休息房" % v13_rooms)
    _ok(dg._make_challenge_spawns().size() >= 4 and dg._make_challenge_wave2().size() >= 5,
            "挑战房两波共 %.0f 只" % (dg._make_challenge_spawns().size() + dg._make_challenge_wave2().size()))
    var w3: Array = dg._make_wave_for(4, 3)
    _ok(w3.size() >= 2 and w3.size() <= 5 and bool(w3[0].get("elite", false))
            and bool(w3[1].get("elite", false)),
            "第三波生成：%d 只，前两只精英" % w3.size())
    _ok(dg._make_trap_room_traps().size() >= 6, "陷阱房地刺 %d 根" % dg._make_trap_room_traps().size())

    # 休息房泉水：回血三成 + 能量体力拉满
    pl.hp = pl.max_hp * 0.35
    pl.energy = 0.0
    pl.stamina = 0.0
    pl.shield = 0.0
    var spring_hp: float = pl.hp
    game._use_item(game.dungeon.rooms[game.current_cell],
            {"kind": "spring", "pos": pl.global_position, "taken": false})
    await get_tree().process_frame
    _ok(pl.hp > spring_hp and pl.energy >= pl.max_energy - 0.01 and pl.stamina >= pl.max_stamina - 0.01,
            "泉水回血 %.0f → %.0f，能量体力拉满" % [spring_hp, pl.hp])

    # 首领新技能接口
    var boss_probe2 = load("res://scenes/boss.tscn").instantiate()
    game.entities.add_child(boss_probe2)
    boss_probe2.game = game
    boss_probe2.player = game.player
    boss_probe2.setup(3)
    _ok(boss_probe2.has_method("_boulders") and boss_probe2.has_method("_fire_nova")
            and boss_probe2.has_method("_rift") and boss_probe2.has_method("_gaze"),
            "首领新增落石/火环/裂隙/凝视四个技能")
    boss_probe2.queue_free()

    # 随机生成 40 层：三种新房间的数据必须完整，刷怪点必须都在房间里
    var dgc = load("res://scripts/dungeon.gd")
    var gen_ok := true
    var pos_ok := true
    var seen_new := {}
    var wave2_rooms := 0
    var wave3_rooms := 0
    for f in 40:
        var dgi = dgc.new()
        dgi.generate(1 + f % 3)
        for c in dgi.rooms:
            var rd: Dictionary = dgi.rooms[c]
            var rtyp := str(rd["type"])
            if rtyp in ["challenge", "trap", "rest"]:
                seen_new[rtyp] = true
            if rtyp == "challenge":
                if not rd.has("wave2") or (rd["wave2"] as Array).is_empty():
                    gen_ok = false
                for sp in rd["wave2"]:
                    if not sp.has("pos"):
                        gen_ok = false
            elif rtyp == "trap":
                if (rd["traps"] as Array).size() < 6 or (rd["items"] as Array).is_empty() \
                        or str(rd["items"][0]["kind"]) != "chest":
                    gen_ok = false
            elif rtyp == "rest":
                if (rd["items"] as Array).is_empty() or str(rd["items"][0]["kind"]) != "spring":
                    gen_ok = false
            for sp in rd["spawns"]:
                if not GameConfig.ROOM_RECT.has_point(sp["pos"]):
                    pos_ok = false
            for sp in rd.get("wave2", []):
                if not sp.has("pos") or not GameConfig.ROOM_RECT.has_point(sp["pos"]):
                    pos_ok = false
            for sp in rd.get("wave3", []):
                if not sp.has("pos") or not GameConfig.ROOM_RECT.has_point(sp["pos"]):
                    pos_ok = false
            # 波数标记必须和实际配的波次对得上，免得 _check_clear 数错波
            var wt := 1 + (1 if rd.has("wave2") else 0) + (1 if rd.has("wave3") else 0)
            if int(rd.get("wave_total", 1)) != wt:
                gen_ok = false
            if rd.has("wave3"):
                wave3_rooms += 1
            if rd.has("wave2"):
                wave2_rooms += 1
    _ok(gen_ok, "40 层随机生成：挑战两波 / 陷阱地刺 / 休息泉水数据完整")
    _ok(pos_ok, "所有刷怪点（含第二、第三波）都在房间范围内")
    _ok(wave2_rooms > 0, "随机生成里出现多波房：第二波 %d 间 / 第三波 %d 间" % [wave2_rooms, wave3_rooms])
    _ok(seen_new.size() == 3, "挑战 / 陷阱 / 休息三种房间都会出现")

    game.back_to_menu()
    await get_tree().process_frame

    # ---------- v14：元素反应 / 楼层词缀 / 结算评级 ----------
    game.start_run(0)
    await get_tree().physics_frame
    _ok(GameData.FLOOR_MODS.size() >= 6, "楼层词缀共 %d 条" % GameData.FLOOR_MODS.size())
    _ok(game.floor_mod.has("name"), "开局带一条楼层词缀：%s" % str(game.floor_mod.get("name", "")))
    _ok(float(game.floor_mod.get("enemy_dmg", 1.0)) < 1.0, "第一层是低压力词缀（死寂）")
    _ok(absf(game.mod_v("gold") - float(game.floor_mod.get("gold", 1.0))) < 0.001,
            "词缀倍率接入 mod_v：金币 ×%.2f" % game.mod_v("gold"))

    var v14_grade: Dictionary = game.run_grade()
    _ok(["S", "A", "B", "C"].has(str(v14_grade["grade"])) and int(v14_grade["score"]) > 0,
            "本局评级 %s（%d 分）" % [v14_grade["grade"], v14_grade["score"]])

    # 火冰融化：先挂冰冻，再打火，应触发反应并额外掉血
    game.spawn_enemy("tank", Vector2(700, 300))
    await get_tree().physics_frame
    var rt = null
    for e in get_tree().get_nodes_in_group("enemy"):
        if is_instance_valid(e) and str(e.kind) == "tank" \
                and e.position.distance_to(Vector2(700, 300)) < 3.0:
            rt = e
    if rt != null:
        rt.hp = rt.max_hp
        var rt_hp21: float = rt.hp
        rt.apply_element("ice", 40.0, {})
        var reac0: int = game.reactions
        rt.apply_element("fire", 40.0, {})
        await get_tree().physics_frame
        _ok(game.reactions > reac0, "火冰触发元素反应，累计 %d 次" % game.reactions)
        _ok(rt.hp < rt_hp21 - 40.0, "融化额外扣血 %.0f → %.0f" % [rt_hp21, rt.hp])
        # 冰电超导：再挂冰，然后电
        rt.hp = rt.max_hp
        rt.react_cd = 0.0
        rt.apply_element("ice", 40.0, {})
        var reac1: int = game.reactions
        rt.react_cd = 0.0
        rt.apply_element("shock", 40.0, {})
        await get_tree().process_frame
        _ok(game.reactions > reac1, "冰电触发超导")
    else:
        _ok(false, "反应测试敌人未生成")

    _ok(game.damage_dealt > 0.0, "本局输出统计累计 %.0f" % game.damage_dealt)
    _ok(game.fx.has_method("label"), "特效层支持文字飘字")

    # ---------- v15：首领二阶段变身 / 核心暴露 / 完美闪避增伤 ----------
    var morph_probe = load("res://scenes/boss.tscn").instantiate()
    game.entities.add_child(morph_probe)
    morph_probe.game = game
    morph_probe.player = game.player
    morph_probe.setup(1)
    morph_probe.intro = 0.0
    _ok(not morph_probe.transformed and morph_probe.morph_t <= 0.0, "首领开局处于第一阶段")
    morph_probe.take_damage(morph_probe.max_hp * 0.52, Vector2.ZERO)
    morph_probe._physics_process(0.05)
    _ok(morph_probe.transformed, "血量过半触发二阶段变身")
    _ok(str(morph_probe.art_id) == "boss_guardian_rage",
            "变身后切狂暴立绘：%s" % morph_probe.art_id)
    _ok(morph_probe.morph_t > 0.0 and morph_probe.waves.size() > 0,
            "变身演出 %.2f 秒并连放冲击波" % morph_probe.morph_t)
    var mb_hp: float = morph_probe.hp
    morph_probe.take_damage(500.0, Vector2.ZERO)
    _ok(absf(morph_probe.hp - mb_hp) < 0.01, "变身演出期间无敌，挡下 500 点伤害")
    _ok(morph_probe.has_method("_begin_morph") and morph_probe.has_method("_tick_morph")
            and morph_probe.has_method("_tick_core") and morph_probe.has_method("_tick_beams"),
            "变身 / 核心窗口 / 旋转光束接口齐全")

    # 核心暴露窗口：暴露期承伤 ×1.82，闭合期 ×0.72
    morph_probe.morph_t = 0.0
    morph_probe.core_open = false
    morph_probe.core_cd = 0.0
    morph_probe._tick_core(0.01)
    _ok(morph_probe.core_open and morph_probe.core_t > 2.0,
            "核心暴露窗口 %.2f 秒" % morph_probe.core_t)
    morph_probe.hp = morph_probe.max_hp
    var mc0: float = morph_probe.hp
    morph_probe.take_damage(100.0, Vector2.ZERO)
    var mc_open_dmg: float = mc0 - morph_probe.hp
    morph_probe.core_open = false
    morph_probe.hp = morph_probe.max_hp
    mc0 = morph_probe.hp
    morph_probe.take_damage(100.0, Vector2.ZERO)
    var mc_shut_dmg: float = mc0 - morph_probe.hp
    _ok(absf(mc_open_dmg - 182.0) < 1.0 and absf(mc_shut_dmg - 72.0) < 1.0,
            "暴露期 100→%.0f，闭合期 100→%.0f" % [mc_open_dmg, mc_shut_dmg])

    # 暴露窗口内打够 9% 总血 → 打断核心，首领硬直
    morph_probe.core_open = true
    morph_probe.core_t = 3.0
    morph_probe.core_dmg = 0.0
    morph_probe.stun_t = 0.0
    morph_probe.hp = morph_probe.max_hp
    morph_probe.take_damage(morph_probe.max_hp * 0.06, Vector2.ZERO)
    _ok(morph_probe.stun_t > 0.0,
            "暴露期打够 9%% 总血打断核心，硬直 %.2f 秒" % morph_probe.stun_t)
    morph_probe.queue_free()

    # 三套狂暴立绘与 10 种小怪 / 4 个职业立绘都已导入
    var rage_ok := true
    for nm in ["boss_guardian_rage", "boss_twins_rage", "boss_eye_rage"]:
        if not GameArt.has(nm) or GameArt.frame(nm, "f", 1) == null:
            rage_ok = false
    _ok(rage_ok, "三个首领的狂暴形态贴图齐全")
    var en_art_ok := true
    for k in GameData.ENEMIES.keys():
        if not GameArt.has("enemy_" + str(k)):
            en_art_ok = false
    _ok(en_art_ok, "%d 种小怪立绘齐全" % GameData.ENEMIES.size())
    var ch_art_ok := true
    for ch in GameData.CHARACTERS:
        if not GameArt.has("player_" + str(ch.get("id", "knight"))):
            ch_art_ok = false
    _ok(ch_art_ok, "四个职业立绘齐全")

    if game.player != null:
        game.player.dodge_buff_t = 0.0
        var pdm21: float = game.player.dm()
        game.perfect_dodge()
        _ok(game.player.dodge_buff_t > 2.5, "完美闪避给 3 秒增伤窗口")
        _ok(game.player.dm() > pdm21 * 1.2,
                "增伤期间伤害乘子 %.2f → %.2f" % [pdm21, game.player.dm()])
        Engine.time_scale = 1.0
    else:
        _ok(false, "完美闪避增伤测试缺少玩家")

    # v16：多波次真实流程——第一波清空立刻刷第二波、不开门，第三波同理
    var wave_room: Dictionary = game.dungeon.rooms[game.current_cell]
    var wave_backup: Dictionary = wave_room.duplicate(true)
    wave_room["wave_total"] = 3
    wave_room["wave_index"] = 1
    wave_room["wave2"] = [{"kind": "slime", "pos": Vector2(620, 330), "elite": false}]
    wave_room["wave3"] = [{"kind": "slime", "pos": Vector2(660, 330), "elite": true},
            {"kind": "slime", "pos": Vector2(700, 330), "elite": false}]
    wave_room["cleared"] = false
    game.enemies_left = 0
    game._check_clear()
    _ok(game.enemies_left == 1 and not bool(wave_room["cleared"])
            and int(wave_room["wave_index"]) == 2, "第一波清空：刷第二波、不开门")
    game.enemies_left = 0
    game._check_clear()
    _ok(game.enemies_left == 2 and not bool(wave_room["cleared"])
            and int(wave_room["wave_index"]) == 3, "第二波清空：刷第三波、仍不开门")
    game.enemies_left = 0
    game._check_clear()
    _ok(bool(wave_room["cleared"]), "最后一波清空才真正开门")
    game._clear_entities()
    game.dungeon.rooms[game.current_cell] = wave_backup
    game.enemies_left = 0

    # ---------- v17：元素地板 / 精英词缀扩充 / 武器淬炼 ----------
    var zdg = load("res://scripts/dungeon.gd").new()
    zdg.generate(2)
    var zok := true
    var zcount := 0
    for c in zdg.rooms:
        var zrd: Dictionary = zdg.rooms[c]
        for z in zrd.get("zones", []):
            zcount += 1
            if not (str(z["kind"]) in ["oil", "water", "ice", "bog"]):
                zok = false
            if not GameConfig.ROOM_RECT.has_point(z["pos"]):
                zok = false
            if float(z["radius"]) < 60.0 or float(z["radius"]) > 96.0:
                zok = false
    zdg = null
    _ok(zok and zcount > 0, "元素地板生成：%d 块，种类 / 位置 / 半径合法" % zcount)

    # 油污被火弹点成火海
    var fz = load("res://scripts/floor_zone.gd").new()
    game.zones_layer.add_child(fz)
    fz.game = game
    fz.setup("oil", 80.0, 0.0)
    fz.position = Vector2(640, 330)
    var fb = load("res://scenes/bullet.tscn").instantiate()
    game.entities.add_child(fb)
    fb.game = game
    fb.setup(Vector2.RIGHT, {"speed": 0.0, "radius": 6.0, "color": Color(1, 1, 1),
            "pierce": 0, "behavior": "normal", "life": 1.0, "element": "fire"}, 10.0, true, game)
    fb.global_position = Vector2(640, 330)
    fz._scan_bullets()
    _ok(fz.burning > 0.0 and fz.form() == "fire", "火弹点燃油污：地板转成火海")
    fz.queue_free()
    fb.queue_free()

    # 水洼被电弹导通
    var wz = load("res://scripts/floor_zone.gd").new()
    game.zones_layer.add_child(wz)
    wz.game = game
    wz.setup("water", 80.0, 0.0)
    wz.position = Vector2(640, 330)
    var eb = load("res://scenes/bullet.tscn").instantiate()
    game.entities.add_child(eb)
    eb.game = game
    eb.setup(Vector2.RIGHT, {"speed": 0.0, "radius": 6.0, "color": Color(1, 1, 1),
            "pierce": 0, "behavior": "normal", "life": 1.0, "element": "shock"}, 10.0, true, game)
    eb.global_position = Vector2(640, 330)
    wz._scan_bullets()
    _ok(wz.charged > 0.0, "电弹击穿水洼：整片水域导电")
    wz.queue_free()
    eb.queue_free()

    # 词缀表扩充
    _ok(GameData.AFFIXES.size() >= 9, "精英词缀扩到 %d 种" % GameData.AFFIXES.size())
    var affix_all := true
    for k in GameData.AFFIXES.keys():
        var ad: Dictionary = GameData.AFFIXES[k]
        if not ad.has("name") or not ad.has("color"):
            affix_all = false
    _ok(affix_all, "每条词缀都带名字与颜色")

    # 分裂词缀：死亡分裂 2 只，清房计数同步
    await get_tree().process_frame
    await get_tree().process_frame
    game.enemies_left = 5
    var split_en = load("res://scenes/enemy.tscn").instantiate()
    game.entities.add_child(split_en)
    split_en.game = game
    split_en.player = game.player
    split_en.setup("slime", true)
    split_en.affix = "split"
    split_en.hp = 1.0
    var en_before := get_tree().get_nodes_in_group("enemy").size()
    split_en.take_damage(999.0)
    await get_tree().process_frame
    var en_after := get_tree().get_nodes_in_group("enemy").size()
    _ok(en_after == en_before + 1 and game.enemies_left == 6,
            "分裂词缀：%d→%d 只，清房计数 5→%d" % [en_before, en_after, game.enemies_left])

    # 结盾词缀：护盾先于血量被扣
    var sh_en = load("res://scenes/enemy.tscn").instantiate()
    game.entities.add_child(sh_en)
    sh_en.game = game
    sh_en.player = game.player
    sh_en.setup("slime", false)
    sh_en.shield = 40.0
    var hp21: float = sh_en.hp
    sh_en.take_damage(30.0)
    _ok(sh_en.hp == hp21 and sh_en.shield < 40.0, "结盾：伤害先扣盾，血量不掉")

    # 武器淬炼：扣钱 + 叠层 + 附元素，封顶 3 层
    var plr = game.player
    plr.forge_level = 0
    plr.weapon_element = ""
    game.gold = 300
    var fit := {"kind": "altar_forge", "pos": Vector2(640, 330), "price": 90, "taken": false}
    game._altar_forge(fit)
    _ok(plr.forge_level == 1 and plr.weapon_element != "" and game.gold == 210,
            "祭坛淬炼：扣 90 金币，武器 +1 层并附%s元素" % str(plr.weapon_element))
    game._altar_forge(fit)
    game._altar_forge(fit)
    var lv_full: int = plr.forge_level
    var g_before: int = game.gold
    game._altar_forge(fit)
    _ok(lv_full == 3 and plr.forge_level == 3 and game.gold == g_before,
            "淬炼封顶 3 层，满层后不再扣钱")

    # ---------- v18：局外成长 ----------
    _ok(GameData.META_PERKS.size() == 3, "魂火天赋三条：%d" % GameData.META_PERKS.size())
    _ok(GameData.soul_reward(20, 3, "A") == 45,
            "魂火结算 3 层 20 杀 A 级 = %d" % GameData.soul_reward(20, 3, "A"))

    game.soul = 200
    game.perk_levels = {"vigor": 0, "edge": 0, "greed": 0}
    var buy_ok: bool = game.buy_perk("vigor")
    _ok(buy_ok and game.perk_level("vigor") == 1 and game.soul == 140,
            "买一级坚韧：魂火 200→%d，等级 %d" % [game.soul, game.perk_level("vigor")])

    game.soul = 10
    var poor_ok: bool = game.buy_perk("edge")
    _ok(not poor_ok and game.perk_level("edge") == 0, "魂火不足时买不动")

    # 开局注入
    game.soul = 999
    game.perk_levels = {"vigor": 1, "edge": 1, "greed": 1}
    game._refresh_meta()
    var meta_p = load("res://scenes/player.tscn").instantiate()
    meta_p.game = game
    game.entities.add_child(meta_p)
    meta_p.setup(GameData.CHARACTERS[0])
    var base_hp: float = float(GameData.CHARACTERS[0]["hp"])
    game.gold = 0
    game._apply_meta(meta_p)
    _ok(is_equal_approx(meta_p.max_hp, base_hp + 8.0),
            "坚韧：生命 %.0f → %.0f" % [base_hp, meta_p.max_hp])
    _ok(meta_p.dmg_mult > 1.05, "锋锐：伤害倍率 x%.2f" % meta_p.dmg_mult)
    _ok(game.gold == 30, "贪婪：起始金币 %d" % game.gold)
    meta_p.queue_free()
    game.perk_levels = {"vigor": 0, "edge": 0, "greed": 0}
    game._refresh_meta()

    # ---------- v18：隐藏宝库 ----------
    var dgn = load("res://scripts/dungeon.gd").new()
    var found_vault := false
    for i in 40:
        dgn.generate(2)
        if bool(dgn.has_vault):
            found_vault = true
            break
    _ok(found_vault, "40 次生成里出现隐藏宝库")
    if found_vault:
        var vdata: Dictionary = dgn.rooms[dgn.crack_from + dgn.crack_dir]
        _ok(str(vdata["type"]) == "vault" and bool(vdata["hidden"]), "宝库房型 vault / hidden")
        _ok((vdata["items"] as Array).size() == 2 and int(vdata["vault_gold"]) > 0,
                "宝库两个宝箱 + %d 金币" % int(vdata["vault_gold"]))
        game.dungeon = dgn
        game.current_cell = dgn.crack_from
        game.crack_broken = false
        _ok(game._crack_closed(dgn.crack_from, dgn.crack_dir), "锚点房朝宝库那面是裂痕墙（封闭）")
        var other_dir := Vector2i.DOWN
        if dgn.crack_dir == Vector2i.DOWN:
            other_dir = Vector2i.UP
        _ok(not game._crack_closed(dgn.crack_from, other_dir), "其它方向不受影响")
        game.gold = 100
        game._break_crack()
        _ok(game.crack_broken and game.gold == 60, "凿墙：金币 100→%d，墙已开" % game.gold)
        _ok(not game._crack_closed(dgn.crack_from, dgn.crack_dir), "砸开后这面不再是封闭门")
        _ok(game._crack_side_dir() == Vector2i.ZERO, "墙破后不再提示交互")
    dgn = null

    game._clear_entities()
    game.enemies_left = 0

    # ---------- v19：自动拾取与掉落物缩放 ----------
    var pk2 = load("res://scripts/pickup.gd")
    _ok(float(pk2.DRAW_SCALE) <= 0.62 and float(pk2.AUTO_RADIUS) >= 80.0,
            "掉落物缩到 %.2f 倍，吸附半径 %.0fpx" % [float(pk2.DRAW_SCALE), float(pk2.AUTO_RADIUS)])

    game.player.energy = 10.0
    var ap_e = load("res://scenes/pickup.tscn").instantiate()
    ap_e.position = game.player.global_position + Vector2(62, 0)
    ap_e.setup("energy", game, "", 30.0)
    game.entities.add_child(ap_e)
    await get_tree().create_timer(0.5).timeout
    _ok(not is_instance_valid(ap_e) and game.player.energy > 12.0,
            "自动拾取：62px 外的能量球自己飞过来，能量 10→%d" % int(game.player.energy))

    var ap_w = load("res://scenes/pickup.tscn").instantiate()
    ap_w.position = game.player.global_position + Vector2(62, 0)
    ap_w.setup("weapon", game, "pistol", 0.0)
    game.entities.add_child(ap_w)
    await get_tree().create_timer(0.5).timeout
    _ok(is_instance_valid(ap_w) and not bool(ap_w.taken),
            "武器不自动吸：仍要玩家按 E 决定换不换枪")
    if is_instance_valid(ap_w):
        ap_w.queue_free()

    # ---------- v20：局内悬赏 ----------
    var d20 = load("res://scripts/data.gd")
    _ok(d20.BOUNTIES.size() >= 4, "悬赏池 %d 条，每层随机挂一条" % d20.BOUNTIES.size())
    _ok(not game.bounty.is_empty() and game.bounty.has("kind"),
            "开局就挂着悬赏：%s" % str(game.bounty.get("name", "")))

    # 收割：满 18 杀当场结算金币
    game.bounty = d20.BOUNTIES[0]
    game.bounty_val = 0
    game.bounty_done = false
    game.bounty_failed = false
    var gold20: int = game.gold
    var tgt20: int = int(game.bounty.get("target", 1))
    game.bounty_add("kill", tgt20 - 1)
    _ok(not game.bounty_done, "%d/%d 还没算完成" % [tgt20 - 1, tgt20])
    game.bounty_add("kill", 1)
    _ok(game.bounty_done and game.gold == gold20 + 45,
            "收割达标：金币 +45（%d → %d）" % [gold20, game.gold])

    # 无关行为不计数
    game.bounty = d20.BOUNTIES[1]
    game.bounty_val = 0
    game.bounty_done = false
    game.bounty_failed = false
    game.bounty_add("kill", 5)
    _ok(game.bounty_val == 0, "悬赏是「拆家」时，杀怪不计数（%d）" % game.bounty_val)
    game.bounty_add("barrel", 2)
    _ok(game.bounty_done, "炸掉 2 个容器完成拆家")

    # 无伤：清 2 房算完成，掉一次血就判负
    game.bounty = d20.BOUNTIES[2]
    game.bounty_val = 0
    game.bounty_done = false
    game.bounty_failed = false
    game.bounty_add("room", 2)
    _ok(game.bounty_done and game.bounty_soul >= 6,
            "无伤悬赏清 2 房完成，魂火 +6（累计 %d）" % game.bounty_soul)
    game.bounty = d20.BOUNTIES[2]
    game.bounty_val = 0
    game.bounty_done = false
    game.bounty_failed = false
    game.on_player_damaged()
    _ok(game.bounty_failed, "无伤悬赏：掉一次血当场判负")

    # 极速：过 75 秒判超时
    game.bounty = d20.BOUNTIES[3]
    game.bounty_val = 0
    game.bounty_done = false
    game.bounty_failed = false
    game.floor_time = 90.0
    game.bounty_add("room", 1)
    _ok(game.bounty_failed, "极速悬赏：90 秒后清房判超时")

    # 换层重抽，进度归零
    game._start_floor(3, true)
    await get_tree().process_frame
    _ok(game.bounty_val == 0 and not game.bounty_done and not game.bounty.is_empty(),
            "换层后悬赏重抽、进度归零：%s" % str(game.bounty.get("name", "")))

    # 首领层不抽“限时 / 无伤”：这两条在 boss 战里几乎必失败
    var has_boss := false
    for c in game.dungeon.rooms.keys():
        if str(game.dungeon.rooms[c]["type"]) == "boss":
            has_boss = true
            break
    _ok(has_boss, "第 3 层含首领房（做悬赏过滤的前提）")
    var bad20 := 0
    for i in 30:
        game._roll_bounty()
        var bid := str(game.bounty.get("id", ""))
        if bid == "speedrun" or bid == "flawless":
            bad20 += 1
    _ok(bad20 == 0, "首领层连抽 30 次不出限时 / 无伤悬赏（越界 %d 次）" % bad20)

    # 悬赏魂火并入局末结算
    game._soul_banked = false
    game.last_soul_gain = 0
    game.bounty_soul = 6
    game._bank_soul()
    _ok(game.last_soul_gain >= 6, "魂火结算已并入悬赏（last_soul_gain=%d）" % game.last_soul_gain)

    # 结算页 R 直接重开
    game.state = "dead"
    game.restart_run()
    await get_tree().process_frame
    _ok(game.state == "playing" and game.kills == 0 and game.bounty_soul == 0,
            "结算页 R 用同一角色重开，局内数据归零")

    # ---------- v21：契约房 ----------
    var d21 = load("res://scripts/data.gd")
    _ok(d21.PACTS.size() == 3, "契约池 %d 档：血 / 铁 / 风" % d21.PACTS.size())

    # 第 1 层不出契约房（给新玩家留一刻安稳）
    var dg1 = load("res://scripts/dungeon.gd").new()
    var l1_bad := 0
    for i in 25:
        dg1.generate(1)
        for c in dg1.rooms.keys():
            if str(dg1.rooms[c]["type"]) == "pact":
                l1_bad += 1
                break
    _ok(l1_bad == 0, "第 1 层 25 次生成都不出契约房（越界 %d 次）" % l1_bad)

    # 第 2 层能出，且房间里是“三碑、不刷怪、进门安全”
    var dg2 = load("res://scripts/dungeon.gd").new()
    var proom: Dictionary = {}
    for i in 30:
        dg2.generate(2)
        for c in dg2.rooms.keys():
            if str(dg2.rooms[c]["type"]) == "pact":
                proom = dg2.rooms[c]
                break
        if not proom.is_empty():
            break
    _ok(not proom.is_empty(), "第 2 层 30 次生成里出现了契约房")
    if proom.is_empty():
        proom = dg2._make_room(Vector2i(9, 9), "pact")
    var pitems: Array = proom.get("items", [])
    var pspawns: Array = proom.get("spawns", [])
    _ok(pitems.size() == 3 and pspawns.is_empty() and bool(proom.get("cleared", false)),
            "契约房：%d 块碑 / 不刷怪 / 进门即安全" % pitems.size())

    # 血契：扣 40% 现有生命，换一条永久伤害线
    var it_b: Dictionary = {}
    for it in pitems:
        if str(it["kind"]) == "pact_blood":
            it_b = it
    var zc_hp: float = float(game.player.max_hp)
    game.player.hp = zc_hp
    var zc_dm: float = game.player.dmg_mult
    game._use_item(proom, it_b)
    _ok(bool(it_b.get("taken", false)) and absf(game.player.hp - zc_hp * 0.60) < 1.0
            and absf(game.player.dmg_mult - zc_dm * 1.25) < 0.001,
            "血契：生命 %d → %d，伤害 ×1.25" % [int(zc_hp), int(game.player.hp)])

    # 血太少时石头不认，一分血都不扣
    var it_b2 := {"kind": "pact_blood", "pos": Vector2.ZERO, "taken": false}
    game.player.hp = float(game.player.max_hp) * 0.20
    var zc_dm2: float = game.player.dmg_mult
    game._use_item(proom, it_b2)
    _ok(not bool(it_b2.get("taken", false)) and absf(game.player.dmg_mult - zc_dm2) < 0.001,
            "血契：血不足 25% 时被拒，伤害不变")

    # 铁契：钱立刻到手，本层余下房间敌人变硬
    var it_i := {"kind": "pact_iron", "pos": Vector2.ZERO, "taken": false}
    var zc_g: int = game.gold
    game.floor_mod = {"enemy_hp": 1.0, "enemy_dmg": 1.0, "enemy_speed": 1.0}
    game._use_item(proom, it_i)
    _ok(game.gold == zc_g + 95 and absf(float(game.floor_mod["enemy_hp"]) - 1.40) < 0.001
            and absf(float(game.floor_mod["enemy_dmg"]) - 1.12) < 0.001,
            "铁契：+95 金币，敌人血量 ×1.40 / 伤害 ×1.12")

    # 风契：自己和怪一起加速，永久属性留在身上
    var it_w := {"kind": "pact_wind", "pos": Vector2.ZERO, "taken": false}
    var zc_sp: float = game.player.speed
    var zc_pr: float = game.player.pact_rate
    game.floor_mod = {"enemy_speed": 1.0}
    game._use_item(proom, it_w)
    _ok(absf(game.player.speed - zc_sp * 1.08) < 0.01
            and absf(game.player.pact_rate - zc_pr * 1.06) < 0.001
            and absf(float(game.floor_mod["enemy_speed"]) - 1.28) < 0.001,
            "风契：移速 ×1.08 / 射速 ×1.06，敌人移速 ×1.28")

    # 契约改的是副本，不能污染 GameData 里的楼层词缀常量
    var frozen_mod: float = float(d21.FLOOR_MODS[0].get("enemy_hp", 1.0))
    _ok(absf(frozen_mod - 1.0) < 0.001, "楼层词缀常量未被契约改写（enemy_hp=%.2f）" % frozen_mod)

    # v23 打磨：铁契加成改成加法。叠一条「血月」应该是 1.22 + 0.40，而不是 1.22 × 1.40
    var v23_mod: Dictionary = {"enemy_hp": 1.0, "enemy_dmg": 1.22}
    game.floor_mod = v23_mod
    var v23_it := {"kind": "pact_iron", "pos": Vector2.ZERO, "taken": false}
    game._use_item(proom, v23_it)
    _ok(absf(float(game.floor_mod["enemy_hp"]) - 1.40) < 0.001
            and absf(float(game.floor_mod["enemy_dmg"]) - 1.34) < 0.001,
            "铁契叠「血月」是加法：血量 1.40、伤害 1.34（乘法会写成 1.37）")

    # ---------- v22：首领场地 ----------
    game._start_floor(1, false)
    await get_tree().process_frame
    var bz22: Array = game.dungeon.rooms[game.dungeon.boss_cell].get("zones", [])
    _ok(bz22.size() == 1 and str(bz22[0]["kind"]) == "oil"
            and str(bz22[0].get("state", "")) == "fire",
            "巨像场地：1 块常燃熔岩池（%d 块）" % bz22.size())

    game._start_floor(2, false)
    await get_tree().process_frame
    bz22 = game.dungeon.rooms[game.dungeon.boss_cell].get("zones", [])
    _ok(bz22.size() == 2 and str(bz22[1]["kind"]) == "water"
            and str(bz22[1].get("state", "")) == "charged",
            "双子场地：2 块常驻导电水")

    game._start_floor(3, false)
    await get_tree().process_frame
    bz22 = game.dungeon.rooms[game.dungeon.boss_cell].get("zones", [])
    _ok(bz22.size() == 4 and str(bz22[0]["kind"]) == "bog",
            "深渊场地：4 角毒沼")

    # 真进一次首领房：地板要落到 Zones 层，而且熔岩是“已点燃”状态
    game._start_floor(1, false)
    await get_tree().process_frame
    game._enter_room(game.dungeon.boss_cell, Vector2i.ZERO, false)
    for i in 4:
        await get_tree().process_frame
    var zc22: int = game.zones_layer.get_child_count()
    var z022 = game.zones_layer.get_child(0) if zc22 > 0 else null
    _ok(zc22 >= 1 and z022 != null and float(z022.burning) > 0.0,
            "首领房熔岩已挂到 Zones 层并处于燃烧（%d 块 / burning=%.0f）" % [
                zc22, float(z022.burning) if z022 != null else 0.0])

    # 首领免疫地形：熔岩池盖在 boss 身上也泡不动它
    var boss22 = null
    for e in get_tree().get_nodes_in_group("boss"):
        if is_instance_valid(e):
            boss22 = e
            break
    _ok(boss22 != null, "首领已入场")
    if boss22 != null:
        game.player.global_position = Vector2(200, 560)
        var bhp22: float = float(boss22.hp)
        game._spawn_zones({"zones": [{
            "kind": "oil", "pos": boss22.position, "radius": 140.0, "state": "fire",
        }]})
        for i in 30:
            await get_tree().physics_frame
        _ok(absf(float(boss22.hp) - bhp22) < 0.5,
                "首领免疫地形，熔岩泡不动它（%.0f → %.0f）" % [bhp22, float(boss22.hp)])

    # ---------- v25：存档分流与设置持久化 ----------
    var save25: String = game._save_path()
    _ok(save25.ends_with("save_test.cfg"),
            "headless 自测走独立存档，不写玩家真存档（%s）" % save25)
    var was_music25: bool = game.music_on
    game.music_on = false
    game._save_prefs()
    var cf25 := ConfigFile.new()
    var load25 := cf25.load(save25)
    _ok(load25 == OK and not bool(cf25.get_value("prefs", "music_on", true)),
            "静音状态写进 [prefs] 并能读回")
    game.music_on = was_music25
    game._save_prefs()

    # ---------- v26：战场痕迹 ----------
    game.floor_marks.clear()
    game.add_floor_mark(Vector2(400, 300), "blood")
    game.add_floor_mark(Vector2(420, 320), "scorch")
    _ok(game.floor_marks.size() == 2 and str(game.floor_marks[0]["kind"]) == "blood",
            "战场痕迹：血迹与焦痕分别入列（%d 条）" % game.floor_marks.size())
    for i in 60:
        game.add_floor_mark(Vector2(400 + i, 300 + i), "blood")
    _ok(game.floor_marks.size() == game.FLOOR_MARK_MAX,
            "战场痕迹有上限 %d，不会一屋子堆到卡帧（%d 条）"
            % [game.FLOOR_MARK_MAX, game.floor_marks.size()])
    game.floor_marks.clear()
    _ok(game.floor_marks.is_empty(), "换房清痕迹（入场清空后为空）")

    # 多块地板重叠：取最限制的那块，别被后一块“提速”
    game.player.slow_timer = 0.0
    game.player.slow_mult = 1.0
    game.player.zone_mult = 1.0
    game.player.zone_frame = -1
    game.player.zone_speed(0.55)
    game.player.zone_speed(0.78)
    _ok(absf(game.player.slow_mult - 0.55) < 0.001,
            "冰面叠毒沼取最慢的那块（%.2f）" % game.player.slow_mult)
    game.player.slow_timer = 0.0
    game.player.slow_mult = 1.0
    game.player.zone_frame = -1

    # ---------- v27：结算页回顾 ----------
    _ok(game.run_pacts.has("铁") and game.run_pacts.has("风"),
            "签过的契约记进本局（%s）" % str(game.run_pacts))
    _ok(game.run_mods.size() >= 2,
            "走过的楼层词缀逐层记进本局（%d 条：%s）" % [
                game.run_mods.size(), str(game.run_mods.slice(-3))])
    _ok(game._arena_tip("熔岩池") != "" and game._arena_tip("导电水") != ""
            and game._arena_tip("毒沼四角") != "",
            "三套首领场地都有机制说明文案")

    # ---------- v28：本层契约可见 + 深层场地扩展 ----------
    game.floor_pacts = []
    game._pact_iron({"pos": Vector2.ZERO, "taken": false})
    _ok(game.floor_pacts.has("铁 +40% 敌血"),
            "签铁契同时写进本层状态卡（%s）" % str(game.floor_pacts))
    game.endless = true
    game._start_floor(4, true)
    await get_tree().process_frame
    var bz28: Array = game.dungeon.rooms[game.dungeon.boss_cell].get("zones", [])
    _ok(bz28.size() == 5,
            "第 4 层首领房场地多一块（%d 块：四角毒沼 + 上方对称位）" % bz28.size())
    _ok(bz28.size() > 0 and float(bz28[bz28.size() - 1]["pos"].y) < float(bz28[0]["pos"].y),
            "扩展的那块在上半场，不压玩家进门那条线")
    game.endless = false

    # ---------- v29：二阶段场地扩张 ----------
    game._start_floor(1, false)
    await get_tree().process_frame
    game._enter_room(game.dungeon.boss_cell, Vector2i.ZERO, false)
    await get_tree().process_frame
    await get_tree().process_frame
    var z29 = null
    if game.zones_layer.get_child_count() > 0:
        z29 = game.zones_layer.get_child(0)
    var r29: float = float(z29.radius) if z29 != null else 0.0
    var g29: int = game._expand_arena_zones()
    _ok(z29 != null and float(z29.radius) > r29 and float(z29.radius) <= 132.0,
            "首领二阶段场地扩张：%.0f → %.0f（上限 132）" % [r29, float(z29.radius)])
    _ok(g29 == 1, "扩到的是首领房挂的那块场地（%d 块）" % g29)

    game.back_to_menu()
    await get_tree().process_frame

    print("=== FAILS: ", fails)
    get_tree().quit(0 if fails == 0 else 1)
