extends Node
## v18 截图脚本：魂火祭坛面板、裂痕墙、宝库内部。

var game = null


func _wait(n: int) -> void:
    for i in n:
        await get_tree().process_frame


func _shot(name: String) -> void:
    await RenderingServer.frame_post_draw
    var img: Image = get_viewport().get_texture().get_image()
    img.save_png("res://.screenshots/%s.png" % name)
    print("SHOT ", name)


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


func _ready() -> void:
    var main = load("res://scenes/main.tscn").instantiate()
    add_child(main)
    game = main
    await _wait(8)

    # ---- 魂火祭坛：三条天赋各有等级，一张卡悬停 ----
    game.soul = 410
    game.perk_levels = {"vigor": 1, "edge": 2, "greed": 1}
    game._refresh_meta()
    game.state = "meta"
    game.hovered_perk = 1
    await _wait(6)
    await _shot("v18_meta")

    game.state = "menu"
    game.perk_levels = {"vigor": 0, "edge": 0, "greed": 0}
    game._refresh_meta()

    game.start_run(0)
    await _wait(10)

    # ---- 找一层带宝库的地图：锚点要是普通房，且裂痕不朝下（下面会被 HUD 挡）----
    var dgn = load("res://scripts/dungeon.gd").new()
    var got := false
    for i in 120:
        dgn.generate(1)
        if not bool(dgn.has_vault):
            continue
        var fc: Vector2i = dgn.crack_from
        var cd2: Vector2i = dgn.crack_dir
        if str(dgn.rooms[fc]["type"]) != "normal":
            continue
        if cd2 == Vector2i.DOWN:
            continue
        got = true
        break
    if not got:
        get_tree().quit()
        return

    game.dungeon = dgn
    game.crack_broken = false
    var from_cell: Vector2i = dgn.crack_from
    var cdir: Vector2i = dgn.crack_dir
    game._enter_room(from_cell, Vector2i.ZERO, false)
    await _wait(8)
    _clear_bullets()
    _clear_enemies()
    _clear_fx()
    for c2 in game.entities.get_children():
        if c2 != game.player and is_instance_valid(c2):
            c2.queue_free()
    for c3 in game.traps_layer.get_children():
        c3.queue_free()
    for c4 in game.zones_layer.get_children():
        c4.queue_free()
    game.enemies_left = 0
    game.gold = 220
    await _wait(2)

    var gap: Vector2 = game._crack_gap_center(from_cell, cdir)
    var inward: Vector2 = -Vector2(cdir)
    var side: Vector2 = Vector2(-inward.y, inward.x)
    game.player.global_position = gap + inward * 62.0 + side * 46.0
    game.player.velocity = Vector2.ZERO
    game.hint_msg("", 0.0)
    await _wait(8)
    await _shot("v18_crack")

    # ---- 砸墙进宝库 ----
    game._break_crack()
    await _wait(2)
    game._enter_room(from_cell + cdir, -cdir, true)
    await _wait(10)
    _clear_bullets()
    _clear_fx()
    game.player.global_position = Vector2(640, 470)
    game.hint_msg("", 0.0)
    await _wait(8)
    await _shot("v18_vault")

    get_tree().quit()
