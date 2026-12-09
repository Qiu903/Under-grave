extends Node
## v22 截图：三层首领房各自的场地（熔岩池 / 导电水 / 毒沼四角）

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

    for bid in [1, 2, 3]:
        game._start_floor(bid, false)
        await _wait(3)
        game._enter_room(game.dungeon.boss_cell, Vector2i.ZERO, false)
        # 进房有一段黑场渐变，等它走完再截，否则整张图是暗的
        await _wait(34)
        game.player.hp = game.player.max_hp
        game.player.global_position = Vector2(516, 566)
        await _wait(6)
        await _shot("v22_arena%d" % bid)

    get_tree().quit()
