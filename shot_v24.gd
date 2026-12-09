extends Node
## v24 截图：窗口放大后的菜单与局内。跑这张要带 --resolution 1600x900，
## 画面按 canvas_items 等比放大 1.25，字与 UI 同步变大，不会错位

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
    await _wait(12)
    await _shot("v24_menu_big")

    game.start_run(0)
    await _wait(10)
    var normal_cell := _first_room("normal")
    if normal_cell.x < 900:
        game._enter_room(normal_cell, Vector2i.ZERO, false)
        await _wait(34)
        game.player.hp = game.player.max_hp
        await _wait(6)
        await _shot("v24_game_big")

    get_tree().quit()
