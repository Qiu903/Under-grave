extends Node
## v26 截图：打完之后地上的血迹 / 焦痕，以及暂停页新增的本层词缀与悬赏

var game = null


func _wait(n: int) -> void:
    for i in n:
        await get_tree().process_frame


func _shot(name: String) -> void:
    await RenderingServer.frame_post_draw
    var img: Image = get_viewport().get_texture().get_image()
    img.save_png("res://.screenshots/%s.png" % name)
    print("SHOT ", name, " ", img.get_width(), "x", img.get_height())


func _first_room(type_name: String) -> Vector2i:
    for c in game.dungeon.rooms.keys():
        if str(game.dungeon.rooms[c]["type"]) == type_name:
            return c
    return Vector2i(999, 999)


func _ready() -> void:
    var main = load("res://scenes/main.tscn").instantiate()
    add_child(main)
    game = main
    await _wait(8)

    game.start_run(0)
    await _wait(10)
    var cell := _first_room("normal")
    if cell.x >= 900:
        cell = _first_room("elite")
    if cell.x < 900:
        game._enter_room(cell, Vector2i.ZERO, false)
        await _wait(34)
        # 真打：把第一波的怪挨个打死，血迹落在它们倒下的位置
        for e in get_tree().get_nodes_in_group("enemy"):
            if is_instance_valid(e):
                e.take_damage(9999.0, Vector2.UP)
        await _wait(44)
        game.player.hp = game.player.max_hp
        game.player.global_position = Vector2(640, 470)
        await _wait(6)
        await _shot("v26_marks")

        game.state = "paused"
        await _wait(6)
        await _shot("v26_pause")

    get_tree().quit()
