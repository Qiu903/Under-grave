extends Node
## v11 截图脚本：光标、缩小后的主角、五种容器、尖刺、首领招牌技能、序列帧。

var game = null


func _wait(n: int) -> void:
    for i in n:
        await get_tree().process_frame


func _shot(name: String) -> void:
    await RenderingServer.frame_post_draw
    var img: Image = get_viewport().get_texture().get_image()
    img.save_png("res://.screenshots/%s.png" % name)
    print("SHOT ", name)


func _mouse(p: Vector2) -> void:
    Input.warp_mouse(p)
    await _wait(2)


func _find(t: String) -> Vector2i:
    for c in game.dungeon.rooms.keys():
        if str(game.dungeon.rooms[c]["type"]) == t:
            return c
    return Vector2i(999, 999)


func _spawn_container(kind: String, pos: Vector2) -> void:
    var b = load("res://scenes/barrel.tscn").instantiate()
    b.position = pos
    game.entities.add_child(b)
    b.game = game
    b.setup(kind)


func _spawn_trap(pos: Vector2, phase: float) -> void:
    var t = load("res://scripts/spike_trap.gd").new()
    t.position = pos
    game.entities.add_child(t)
    t.game = game
    t.setup(phase)


func _spawn_boss(id: int) -> Node:
    var b = load("res://scenes/boss.tscn").instantiate()
    game.entities.add_child(b)
    b.game = game
    b.player = game.player
    b.setup(id)
    b.position = GameConfig.ROOM_RECT.get_center() + Vector2(0, -30.0)
    b.intro = 0.0
    return b


func _ready() -> void:
    var main = load("res://scenes/main.tscn").instantiate()
    add_child(main)
    game = main
    await _wait(6)
    await _mouse(Vector2(420, 520))
    await _shot("v11_menu")

    game.start_run(0)
    await _wait(24)
    await _mouse(Vector2(760, 330))
    await _shot("v11_entrance")

    var normal := _find("normal")
    if normal.x != 999:
        game._enter_room(normal, Vector2i.RIGHT, false)
        await _wait(10)

        var kinds := ["slime", "shooter", "rusher", "bomber", "sniper",
                "orbit", "summoner", "tank", "warden", "hexer"]
        var idx := 0
        for k in kinds:
            var p := Vector2(200.0 + float(idx % 5) * 210.0, 190.0 + float(idx / 5) * 185.0)
            game.spawn_enemy(k, p, k == "tank")
            idx += 1
        game.enemies_left = 99

        # 五种容器 + 三块尖刺，全部摆在房间里看效果
        var kinds2 := ["explosive", "ice", "poison", "shock", "heal"]
        for i in kinds2.size():
            _spawn_container(kinds2[i], Vector2(180.0 + float(i) * 120.0, 470.0))
        _spawn_trap(Vector2(820, 470), 2.6)
        _spawn_trap(Vector2(900, 520), 0.4)
        _spawn_trap(Vector2(980, 470), 1.2)

        game.player.acquire_weapon("flamer")
        game.enrage = 0.4
        game.hint_msg("v11 · 五种容器 · 尖刺 · 序列帧", 3.0)
        await _mouse(Vector2(700, 300))
        await _wait(6)
        for i in 4:
            game.player._try_fire()
            await _wait(3)
        await _shot("v11_room")

        # 容器炸开：冰锥桶 + 毒气桶 + 电弧桶的现场
        for b in get_tree().get_nodes_in_group("barrel"):
            if is_instance_valid(b) and b.position.x < 400.0:
                b.hit(99.0)
        await _wait(14)
        await _mouse(Vector2(300, 430))
        await _shot("v11_containers")

        # 序列帧：把主角钉在跑步相位上，一次看四帧
        game.player.run_phase = 1.0
        game.player.queue_redraw()
        await _wait(1)
        await _shot("v11_frames_a")
        game.player.run_phase = 3.0
        game.player.queue_redraw()
        await _wait(1)
        await _shot("v11_frames_b")

        var cur: Vector2i = game.current_cell
        for c in game.dungeon.rooms.keys():
            if abs(c.x - cur.x) + abs(c.y - cur.y) <= 2:
                if str(game.dungeon.rooms[c]["type"]) != "boss":
                    game.dungeon.rooms[c]["visited"] = true
                    game.dungeon.rooms[c]["cleared"] = true
        await _wait(6)
        await _shot("v11_minimap")

    # TAB 面板：指针光标
    for wid in ["dmg", "crit", "rate", "burn_up", "ice_up", "poison_up", "shock_up", "shield_burst"]:
        game.player.apply_upgrade(wid)
    game.show_stats = true
    await _mouse(Vector2(820, 400))
    await _wait(20)
    await _shot("v11_stats")
    game.show_stats = false
    await _wait(2)

    game._open_upgrade()
    await _wait(8)
    await _mouse(Vector2(520, 380))
    await _shot("v11_upgrade")
    game.choose_upgrade(0)
    await _wait(4)

    # 三个首领各自的招牌技能
    var boss := _find("boss")
    if boss.x != 999:
        game.player.fire_cd = 999.0
        game._enter_room(boss, Vector2i.RIGHT, false)
        await _wait(6)
        game.player.fire_cd = 999.0
        for b in get_tree().get_nodes_in_group("boss"):
            b.max_hp = 99999.0
            b.hp = 54999.0
            b.intro = 0.0
            b.position = GameConfig.ROOM_RECT.get_center() + Vector2(0, -30.0)
        await _wait(30)
        for b in get_tree().get_nodes_in_group("boss"):
            if is_instance_valid(b):
                b.hp = maxf(1.0, b.max_hp * 0.55)
                b.position = GameConfig.ROOM_RECT.get_center() + Vector2(0, -30.0)
                b.velocity = Vector2.ZERO
                b.waves.clear()
                b.quake_charge = 0.02
                b.quake_cd = 99.0
        await _wait(22)
        await _mouse(Vector2(880, 250))
        await _shot("v11_boss_quake")

        for b in get_tree().get_nodes_in_group("boss"):
            if is_instance_valid(b):
                b.waves.clear()
                b.quake_charge = 0.0

        # 首领房在第 1 层是巨像守卫；双子和深渊之眼要另外生成才能看到各自的招牌技能
        for b in get_tree().get_nodes_in_group("boss"):
            if is_instance_valid(b):
                b.queue_free()
        var twins = _spawn_boss(2)
        twins.hp = twins.max_hp * 0.45
        twins.phase = 2
        twins.last_phase = 2
        twins.tether_cd = 99.0
        twins.tether_warn = 0.02
        twins.tether_angle = 0.35
        await _wait(26)
        await _shot("v11_boss_tether")

        for b in get_tree().get_nodes_in_group("boss"):
            if is_instance_valid(b):
                b.queue_free()
        var eye = _spawn_boss(3)
        eye.hp = eye.max_hp * 0.30
        eye.phase = 3
        eye.last_phase = 3
        eye.pull_cd = 99.0
        eye.pull_time = 1.6
        eye.meteor_cd = 0.05
        await _wait(32)
        await _shot("v11_boss_pull")

    game.state = "paused"
    await _mouse(Vector2(640, 420))
    await _wait(4)
    await _shot("v11_pause")
    game.state = "playing"

    game.on_player_died()
    await _wait(8)
    await _mouse(Vector2(640, 300))
    await _shot("v11_dead")

    get_tree().quit()
