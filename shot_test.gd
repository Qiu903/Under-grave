extends Node
## v9 截图脚本：平铺视角、武器皮肤、门口出生、小地图配色。

var game = null


func _wait(n: int) -> void:
    for i in n:
        await get_tree().process_frame


func _shot(name: String) -> void:
    await RenderingServer.frame_post_draw
    var img: Image = get_viewport().get_texture().get_image()
    img.save_png("res://.screenshots/%s.png" % name)
    print("SHOT ", name)


func _find(t: String) -> Vector2i:
    for c in game.dungeon.rooms.keys():
        if str(game.dungeon.rooms[c]["type"]) == t:
            return c
    return Vector2i(999, 999)


func _ready() -> void:
    var main = load("res://scenes/main.tscn").instantiate()
    add_child(main)
    game = main
    await _wait(6)
    await _shot("v10_menu")

    game.start_run(0)
    await _wait(24)
    await _shot("v10_entrance")

    var normal := _find("normal")
    if normal.x != 999:
        game._enter_room(normal, Vector2i.RIGHT, false)
        await _wait(10)

        # 十种敌人 + 一只精英，检查平铺正面与互相遮挡
        var kinds := ["slime", "shooter", "rusher", "bomber", "sniper",
                "orbit", "summoner", "tank", "warden", "hexer"]
        var idx := 0
        for k in kinds:
            var p := Vector2(200.0 + float(idx % 5) * 210.0, 190.0 + float(idx / 5) * 185.0)
            game.spawn_enemy(k, p, k == "tank")
            idx += 1
        game.enemies_left = 99

        # 地上摆几把不同皮肤的武器，和手上那把对照
        var widx := 0
        for wid in ["revolver", "bow", "blunderbuss", "railgun", "frostbow",
                "plasma", "meteor", "void"]:
            game._spawn_pickup("weapon", Vector2(190.0 + float(widx) * 115.0, 520.0), wid)
            widx += 1

        for bp in [Vector2(430, 470), Vector2(900, 500)]:
            var b = load("res://scenes/barrel.tscn").instantiate()
            b.position = bp
            game.entities.add_child(b)
            b.game = game

        game.player.acquire_weapon("flamer")
        game.enrage = 0.55
        game.hint_msg("v10 新武器 · 专属弹道 · 强化立绘", 3.0)
        await _wait(6)
        for i in 5:
            game.player._try_fire()
            await _wait(3)
        game.flash_hurt(Vector2(1.0, -0.35))
        await _wait(2)
        await _shot("v10_room")

        # 小地图：点亮几间已清房间，特殊房保持固定色
        var cur: Vector2i = game.current_cell
        for c in game.dungeon.rooms.keys():
            if abs(c.x - cur.x) + abs(c.y - cur.y) <= 2:
                if str(game.dungeon.rooms[c]["type"]) != "boss":
                    game.dungeon.rooms[c]["visited"] = true
                    game.dungeon.rooms[c]["cleared"] = true
        await _wait(6)
        await _shot("v10_minimap")

    var shop := _find("shop")
    if shop.x != 999:
        game._enter_room(shop, Vector2i.RIGHT, false)
        game.gold = 260
        await _wait(10)
        var sits: Array = game.dungeon.rooms[shop]["items"]
        if sits.size() > 0:
            game.player.global_position = sits[0]["pos"] + Vector2(0, -52)
            game._check_items(0.1)
        await _wait(10)
        await _shot("v10_shop")

    # 祭坛：左边血祭、右边金币馈赠
    var altar := _find("altar")
    if altar.x != 999:
        game._enter_room(altar, Vector2i.RIGHT, false)
        game.gold = 180
        await _wait(8)
        var ai: Array = game.dungeon.rooms[altar]["items"]
        if ai.size() >= 2:
            game.player.global_position = ai[0]["pos"] + Vector2(0, -44)
            game._check_items(0.1)
        await _wait(10)
        await _shot("v10_altar")

    # TAB 面板：三条攻击共鸣 + 四条元素强化
    for wid in ["dmg", "crit", "rate", "burn_up", "ice_up", "poison_up", "shock_up", "shield_burst"]:
        game.player.apply_upgrade(wid)
    game.player.trigger_frenzy(2)
    game.player.swap_haste = 0.7
    game.show_stats = true
    await _wait(30)
    await _shot("v10_stats")
    game.show_stats = false
    await _wait(2)

    # 弹道展示：把 24 种子弹定住，观察弹体、拖尾和元素色
    game.hud.visible = false
    game.room_view.visible = false
    game.player.visible = false
    var demo_ids := ["pistol", "smg", "shotgun", "laser", "sniper", "rocket",
            "boomerang", "crossbow", "frost", "venom", "pulsar", "tesla",
            "lava", "prism", "chain", "homing",
            "revolver", "bow", "blunderbuss", "railgun", "frostbow",
            "plasma", "meteor", "void"]
    var demo_bullets: Array = []
    for i in demo_ids.size():
        var iw: Dictionary = GameData.WEAPONS[demo_ids[i]]
        var bp := Vector2(170.0 + float(i % 8) * 138.0, 220.0 + float(int(i / 8)) * 170.0)
        var b = load("res://scenes/bullet.tscn").instantiate()
        game.entities.add_child(b)
        var s := {
            "speed": 0.0, "radius": maxf(5.0, float(iw.get("radius", 4.0))),
            "color": iw.get("color", Color.WHITE), "pierce": 9,
            "behavior": "normal", "life": 9.0, "element": str(iw.get("element", "")),
            "wid": demo_ids[i],
        }
        b.setup(Vector2.RIGHT, s, 10.0, true, game)
        b.position = bp
        b.age = 1.1
        var tr: Array = []
        for k in 9:
            tr.append(bp - Vector2(12.0 + float(k) * 12.0, sin(float(k) * 0.7) * 2.0))
        b.trail = tr
        b.set_physics_process(false)
        b.queue_redraw()
        demo_bullets.append(b)
    var hidden_nodes: Array = []
    for ch in game.entities.get_children():
        if not demo_bullets.has(ch):
            hidden_nodes.append(ch)
            ch.visible = false
    game.minimap.visible = false
    var prev_state: String = game.state
    game.state = "paused"
    if game.fx != null:
        game.fx.parts.clear()
        game.fx.glows.clear()
        game.fx.rings.clear()
        game.fx.bolts.clear()
        game.fx.flashes.clear()
        game.fx.texts.clear()
        game.fx.queue_redraw()
        if game.fx.add != null:
            game.fx.add.queue_redraw()
    await _wait(4)
    await _shot("v10_bullets")
    for b in demo_bullets:
        if is_instance_valid(b):
            b.queue_free()
    for ch in hidden_nodes:
        if is_instance_valid(ch):
            ch.visible = true
    game.minimap.visible = true
    game.hud.visible = true
    game.state = prev_state
    game.room_view.visible = true
    game.player.visible = true
    await _wait(2)

    game._open_upgrade()
    await _wait(8)
    await _shot("v10_upgrade")
    game.choose_upgrade(0)
    await _wait(4)

    var boss := _find("boss")
    if boss.x != 999:
        game.player.fire_cd = 999.0
        game._enter_room(boss, Vector2i.RIGHT, false)
        await _wait(6)
        game.player.fire_cd = 999.0
        for b in get_tree().get_nodes_in_group("boss"):
            b.max_hp = 99999.0
            b.hp = 54999.0
            b.burn_t = 0.0
            b.poison_t = 0.0
            b.intro = 0.0
        await _wait(70)
        # 截图前把首领状态钉住，避免测试角色在此期间把它打死导致空镜
        for b in get_tree().get_nodes_in_group("boss"):
            if is_instance_valid(b):
                b.dead = false
                b.hp = maxf(1.0, b.max_hp * 0.55)
                b.burn_t = 0.0
                b.poison_t = 0.0
                b.intro = 0.0
                b.position = GameConfig.ROOM_RECT.get_center() + Vector2(0, -30.0)
                b.velocity = Vector2.ZERO
                b.queue_redraw()
        await _wait(2)
        await _shot("v10_boss")
        game.player.fire_cd = 0.0

    game.state = "paused"
    await _wait(4)
    await _shot("v10_pause")
    game.state = "playing"
    await _wait(2)

    game.on_player_died()
    await _wait(8)
    await _shot("v10_dead")

    get_tree().quit()
