extends Node
## v17 截图脚本：元素地板、精英词缀全景、祭坛三选。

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


func _ready() -> void:
    var main = load("res://scenes/main.tscn").instantiate()
    add_child(main)
    game = main
    await _wait(6)

    game.start_run(0)
    await _wait(12)

    # ---- 元素地板：油（点燃）/ 水（导电）/ 冰 / 毒沼 ----
    var z_cell := _find_room("normal")
    if z_cell.x != 999:
        game._enter_room(z_cell, Vector2i.ZERO, false)
        await _wait(8)
        _clear_bullets()
        _clear_enemies()
        _clear_fx()
        for z in game.zones_layer.get_children():
            if is_instance_valid(z):
                z.queue_free()
        await _wait(2)
        var specs := [["oil", Vector2(330, 330), true], ["water", Vector2(545, 330), true],
                ["ice", Vector2(760, 330), false], ["bog", Vector2(975, 330), false]]
        for sp in specs:
            var z = load("res://scripts/floor_zone.gd").new()
            game.zones_layer.add_child(z)
            z.game = game
            z.setup(str(sp[0]), 88.0, 1.2)
            z.position = sp[1]
            if str(sp[0]) == "oil":
                z.burning = 3.4
            if str(sp[0]) == "water":
                z.charged = 2.4
            z.set_process(false)
            z.queue_redraw()
        game.player.global_position = Vector2(650, 520)
        game.hint_msg("元素地板　·　油（火弹点燃）　水（电弹导电）　冰　毒沼", 5.0)
        await _wait(6)
        await _shot("v17_zones")

    # ---- 精英词缀：九种各来一只 ----
    var a_cell := _find_room("normal")
    if a_cell.x != 999:
        game._enter_room(a_cell, Vector2i.ZERO, false)
        await _wait(8)
        _clear_bullets()
        _clear_enemies()
        _clear_fx()
        var keys: Array = GameData.AFFIXES.keys()
        var kinds := ["slime", "shooter", "rusher", "bomber", "sniper",
                "orbit", "summoner", "tank", "warden"]
        var xs := [280.0, 640.0, 1000.0]
        var ys := [235.0, 385.0, 535.0]
        for i in keys.size():
            var p := Vector2(xs[i % 3], ys[int(i / 3.0)])
            game.spawn_enemy(str(kinds[i % kinds.size()]), p, true)
        await _wait(2)
        var idx := 0
        for e in get_tree().get_nodes_in_group("enemy"):
            if not is_instance_valid(e):
                continue
            var k := str(keys[idx % keys.size()])
            var ad: Dictionary = GameData.AFFIXES[k]
            e.affix = k
            e.affix_name = str(ad["name"])
            e.affix_color = ad["color"]
            if k == "shielded":
                e.shield = e.max_hp * 0.45
            e.set_physics_process(false)
            e.queue_redraw()
            idx += 1
        game.player.global_position = Vector2(640, 610)
        game.hint_msg("精英词缀　·　迅捷 / 铁壁 / 爆裂 / 再生 / 结盾 / 吸血 / 剧毒 / 分裂 / 迁跃", 5.0)
        await _wait(6)
        await _shot("v17_affix")

    # ---- 祭坛：血祭 / 馈赠 / 淬炼 ----
    var f_cell := _find_room("altar")
    if f_cell.x == 999:
        f_cell = _find_room("normal")
        if f_cell.x != 999:
            var fd: Dictionary = game.dungeon.rooms[f_cell]
            fd["type"] = "altar"
            fd["items"] = [
                {"kind": "altar_blood", "pos": Vector2(450, 390), "price": 0, "taken": false},
                {"kind": "altar_gold", "pos": Vector2(830, 390), "price": 75, "taken": false},
                {"kind": "altar_forge", "pos": Vector2(640, 500), "price": 90, "taken": false},
            ]
    if f_cell.x != 999:
        game._enter_room(f_cell, Vector2i.ZERO, false)
        await _wait(8)
        _clear_bullets()
        _clear_enemies()
        _clear_fx()
        game.gold = 240
        game.player.global_position = Vector2(260, 600)
        game.hint_msg("", 0.0)
        await _wait(6)
        await _shot("v17_forge")

    get_tree().quit()
