extends Node
## v15 截图脚本：四职业新立绘、首领二阶段变身、核心暴露窗口、十种小怪。

var game = null


func _wait(n: int) -> void:
    for i in n:
        await get_tree().process_frame


func _shot(name: String) -> void:
    await RenderingServer.frame_post_draw
    var img: Image = get_viewport().get_texture().get_image()
    img.save_png("res://.screenshots/%s.png" % name)
    print("SHOT ", name)


func _find_room(t: String) -> Vector2i:
    for c in game.dungeon.rooms.keys():
        var r: Dictionary = game.dungeon.rooms[c]
        if str(r["type"]) == t and not bool(r["visited"]):
            return c
    for c in game.dungeon.rooms.keys():
        if str(game.dungeon.rooms[c]["type"]) == t:
            return c
    return Vector2i(999, 999)


func _clear_bullets() -> void:
    for b in get_tree().get_nodes_in_group("bullet"):
        if is_instance_valid(b):
            b.queue_free()


func _clear_fx() -> void:
    if game != null and game.fx != null:
        game.fx.parts.clear()
        game.fx.glows.clear()
        game.fx.bolts.clear()
        game.fx.rings.clear()
        game.fx.flashes.clear()
        game.fx.texts.clear()


func _clear_enemies() -> void:
    for e in get_tree().get_nodes_in_group("enemy"):
        if is_instance_valid(e):
            e.queue_free()


func _clear_bosses() -> void:
    for b in get_tree().get_nodes_in_group("boss"):
        if is_instance_valid(b):
            b.queue_free()


func _spawn_boss(id: int, pos: Vector2) -> Node:
    var bb = load("res://scenes/boss.tscn").instantiate()
    game.entities.add_child(bb)
    bb.game = game
    bb.player = game.player
    bb.setup(id)
    bb.position = pos
    bb.intro = 0.0
    return bb


func _ready() -> void:
    var main = load("res://scenes/main.tscn").instantiate()
    add_child(main)
    game = main
    await _wait(6)

    # 主菜单四职业卡片（新立绘直接落在卡片上）
    await _shot("v15_menu")

    game.start_run(0)
    await _wait(14)
    var lit_cell := _find_room("normal")
    if lit_cell.x != 999:
        game._enter_room(lit_cell, Vector2i.ZERO, false)
        await _wait(8)
        _clear_enemies()
        _clear_fx()
        game.player.global_position = GameConfig.ROOM_RECT.get_center()
        await _wait(4)
    await _shot("v15_knight")

    # ---- 三种首领形态对比：巨像常态 / 双子狂暴 / 深渊狂暴 ----
    var normal_cell := _find_room("normal")
    if normal_cell.x != 999:
        game._enter_room(normal_cell, Vector2i.ZERO, false)
        await _wait(8)
        _clear_bullets()
        _clear_enemies()
        _clear_fx()
        game.player.global_position = Vector2(640, 620)
        await _wait(2)
        var b1 = _spawn_boss(1, Vector2(250, 330))
        var b2 = _spawn_boss(2, Vector2(640, 330))
        var b3 = _spawn_boss(3, Vector2(1030, 330))
        for b in [b2, b3]:
            b._begin_morph()
            b.morph_t = 0.0
        b2.core_open = true
        b2.core_t = 3.0
        b2.beam_t = 0.0
        b3.core_open = false
        b3.core_t = 0.0
        b2.show_hp = false
        b3.show_hp = false
        for b in [b1, b2, b3]:
            b.set_physics_process(false)
            b.queue_redraw()
        game.hint_msg("巨像常态　·　双子狂暴　·　深渊狂暴", 5.0)
        await _wait(4)
        await _shot("v15_morph")

    # ---- 巨像狂暴：核心暴露 + 熔核旋转光束 ----
    game.back_to_menu()
    _clear_bosses()
    _clear_fx()
    await _wait(8)
    game.start_run(0)
    await _wait(12)
    var arena_cell := _find_room("normal")
    if arena_cell.x != 999:
        game._enter_room(arena_cell, Vector2i.ZERO, false)
        await _wait(8)
        _clear_bullets()
        _clear_enemies()
        _clear_fx()
        var gb = _spawn_boss(1, GameConfig.ROOM_RECT.get_center() + Vector2(0, -10))
        gb.hp = gb.max_hp * 0.52
        gb._begin_morph()
        gb.morph_t = 0.0
        gb.phase = 2
        gb.waves.clear()
        gb.core_open = true
        gb.core_t = 4.0
        gb.beam_t = 2.4
        gb.beam_count = 3
        gb.beam_angle = 0.55
        gb.set_physics_process(false)
        gb.queue_redraw()
        game.hint_msg("核心暴露　·　全力输出！", 4.0)
        game.player.global_position = Vector2(200, 560)
        await _wait(6)
        await _shot("v15_core")

    # ---- 十种小怪并排 ----
    game.back_to_menu()
    _clear_bosses()
    _clear_fx()
    await _wait(8)
    game.start_run(0)
    await _wait(12)
    var show_cell := _find_room("normal")
    if show_cell.x != 999:
        game._enter_room(show_cell, Vector2i.ZERO, false)
        await _wait(8)
        _clear_bullets()
        _clear_enemies()
        _clear_fx()
        game.player.global_position = Vector2(640, 625)
        await _wait(2)
        var kinds := ["slime", "shooter", "rusher", "bomber", "sniper",
                "orbit", "summoner", "tank", "warden", "hexer"]
        for i in kinds.size():
            var col := i % 5
            var row := int(i / 5)
            var p := Vector2(250 + col * 195, 268 + row * 148)
            game.spawn_enemy(str(kinds[i]), p)
        await _wait(6)
        for e in get_tree().get_nodes_in_group("enemy"):
            if is_instance_valid(e):
                e.set_physics_process(false)
                e.queue_redraw()
        await _wait(4)
        await _shot("v15_enemies")

    get_tree().quit()
