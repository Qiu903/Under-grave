extends Node
## v28 截图：本层状态卡第三行「契约」、深层首领房多出来的那块场地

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
    # 签两块碑，只为让第三行长出来
    game._pact_iron({"pos": Vector2.ZERO, "taken": false})
    game._pact_wind({"pos": Vector2.ZERO, "taken": false})
    var cell := _first_room("normal")
    if cell.x > 900:
        cell = _first_room("elite")
    game._enter_room(cell, Vector2i.ZERO, false)
    await _wait(40)
    game.player.hp = game.player.max_hp
    await _wait(6)
    await _shot("v28_card")

    # 深层第 4 层：毒沼四角 + 上方对称位
    game.endless = true
    game._start_floor(4, true)
    await _wait(12)
    game._enter_room(game.dungeon.boss_cell, Vector2i.ZERO, false)
    await _wait(26)
    game.player.hp = game.player.max_hp
    await _wait(6)
    await _shot("v28_deep_arena")

    get_tree().quit()
