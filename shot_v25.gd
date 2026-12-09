extends Node
## v25 截图：暂停面板底部的“本局打到哪了”统计行（1600×900）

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
        # 把房间里的怪真打死，击杀数/金币都是实打实的，不是画上去的假数字
        for e in get_tree().get_nodes_in_group("enemy"):
            if is_instance_valid(e):
                e.take_damage(9999.0, Vector2.UP)
        await _wait(50)

    game.state = "paused"
    await _wait(6)
    await _shot("v25_pause")

    get_tree().quit()
