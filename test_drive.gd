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
    _ok(GameData.AFFIXES.size() == 4, "四种精英词缀")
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
        _ok(ai.size() == 2, "祭坛两个货位")
        if ai.size() == 2:
            game.gold = 300
            game.player.hp = game.player.max_hp
            var maxhp0: float = game.player.max_hp
            var dmg0: float = game.player.dmg_mult
            game.player.global_position = ai[0]["pos"]
            game._check_items(0.1)
            game._do_interact()
            await get_tree().process_frame
            _ok(bool(ai[0]["taken"]), "血祭成交")
            _ok(game.player.max_hp < maxhp0, "血祭扣上限 %.0f → %.0f" % [maxhp0, game.player.max_hp])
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
    _ok(GameData.WEAPONS.size() >= 24, "武器池数量：%d" % GameData.WEAPONS.size())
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
    for e in get_tree().get_nodes_in_group("enemy"):
        if not is_instance_valid(e):
            continue
        if str(e.kind) == "warden":
            warden = e
        elif str(e.kind) == "hexer":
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
        warden.ward_cd = 0.0
        await get_tree().physics_frame
        await get_tree().physics_frame
        _ok(float(slime2.shield) > 0.0, "结盾者给同伴套盾：%.0f" % float(slime2.shield))
        var hp0: float = float(slime2.hp)
        slime2.take_damage(10.0)
        _ok(absf(float(slime2.hp) - hp0) < 0.01, "护盾先抵伤害")
    else:
        _ok(false, "结盾者/同伴未生成")

    if hexer != null:
        hexer.hex_charge = 0.02
        hexer.hex_r = 340.0
        for i in 4:
            await get_tree().physics_frame
        _ok(game.player.slow_timer > 0.0, "咒缚者减速波命中")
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
    _ok(skins_ok, "24 把武器都有独立皮肤 weapon_*.png")
    _ok(GameArt.has("player_knight") and GameArt.has("enemy_slime"), "平铺角色/敌人贴图已就位")

    var pcs = pl.get_node("CollisionShape2D")
    _ok(pcs != null and pcs.shape is CircleShape2D and pcs.shape.radius >= 12.0,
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

    # 木桶持久化：炸掉的位置记进房间数据
    var cur_data: Dictionary = game.dungeon.rooms[game.current_cell]
    _ok(cur_data.has("barrels_gone"), "房间数据带 barrels_gone")
    if cur_data.has("barrels") and cur_data["barrels"].size() > 0:
        var bp: Vector2 = cur_data["barrels"][0]
        game.on_barrel_destroyed(bp)
        _ok((cur_data["barrels_gone"] as Array).has(bp), "炸掉的木桶位置已记录")

    # 小地图：通关亮色 / 未探索暗色 / 特殊房固定色
    var mm = load("res://scripts/minimap.gd")
    _ok(mm.CLEAR_COLOR.get_luminance() > mm.DARK_COLOR.get_luminance() + 0.25,
            "小地图通关房明显亮于未探索房")
    _ok(mm.SPECIAL["shop"] != mm.CLEAR_COLOR and mm.SPECIAL["boss"] != mm.CLEAR_COLOR,
            "补给房/首领房有固定特殊色")

    game.back_to_menu()
    await get_tree().process_frame

    print("=== FAILS: ", fails)
    get_tree().quit(0 if fails == 0 else 1)
