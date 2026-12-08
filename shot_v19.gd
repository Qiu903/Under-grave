extends Node
## v19 截图脚本：六种掉落物在 0.60 倍下的实际大小，与角色做比例参照。

var game = null


func _wait(n: int) -> void:
    for i in n:
        await get_tree().process_frame


func _shot(name: String) -> void:
    await RenderingServer.frame_post_draw
    var img: Image = get_viewport().get_texture().get_image()
    img.save_png("res://.screenshots/%s.png" % name)
    print("SHOT ", name)


func _ready() -> void:
    var main = load("res://scenes/main.tscn").instantiate()
    add_child(main)
    game = main
    await _wait(8)

    game.start_run(0)
    await _wait(10)

    # 找个普通房当背景，清掉怪与杂物，只留掉落物
    var cell := Vector2i(999, 999)
    for c in game.dungeon.rooms.keys():
        if str(game.dungeon.rooms[c]["type"]) == "normal":
            cell = c
            break
    if cell.x == 999:
        get_tree().quit()
        return
    game._enter_room(cell, Vector2i.ZERO, false)
    await _wait(8)
    for e in get_tree().get_nodes_in_group("enemy"):
        if is_instance_valid(e):
            e.queue_free()
    for c2 in game.entities.get_children():
        if c2 != game.player and is_instance_valid(c2):
            c2.queue_free()
    for c3 in game.traps_layer.get_children():
        c3.queue_free()
    for c4 in game.zones_layer.get_children():
        c4.queue_free()
    game.enemies_left = 0

    var kinds := ["heal", "energy", "shield", "stamina", "gold", "buff"]
    var amounts := [18.0, 32.0, 20.0, 45.0, 16.0, 1.0]
    var xs := [330.0, 452.0, 574.0, 696.0, 818.0, 940.0]
    for i in kinds.size():
        game._spawn_pickup(str(kinds[i]), Vector2(xs[i], 372.0), "", float(amounts[i]))

    # 一把武器也在画面里，作为“武器尺寸没被压过头”的参照
    game._spawn_pickup("weapon", Vector2(640.0, 268.0), "shotgun", 0.0)

    game.player.global_position = Vector2(640, 520)
    game.player.velocity = Vector2.ZERO
    game.hint_msg("掉落物缩到 0.60 倍　·　非武器进 96px 圈会自动飞过来", 5.0)
    await _wait(8)
    await _shot("v19_drops")

    get_tree().quit()
