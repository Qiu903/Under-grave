extends Node
## v27 截图：首领场地机制说明（进房第二段播报）、结算页的本局契约与词缀回顾

var game = null


func _wait(n: int) -> void:
    for i in n:
        await get_tree().process_frame


func _shot(name: String) -> void:
    await RenderingServer.frame_post_draw
    var img: Image = get_viewport().get_texture().get_image()
    img.save_png("res://.screenshots/%s.png" % name)
    print("SHOT ", name, " ", img.get_width(), "x", img.get_height())


func _ready() -> void:
    var main = load("res://scenes/main.tscn").instantiate()
    add_child(main)
    game = main
    await _wait(8)

    game.start_run(0)
    await _wait(12)
    game._enter_room(game.dungeon.boss_cell, Vector2i.ZERO, false)
    await _wait(16)
    await get_tree().create_timer(2.6).timeout
    game.player.hp = game.player.max_hp
    await _wait(8)
    await _shot("v27_arena")

    # 伪造一局的回顾数据，把结算页两张新行拍下来
    game.kills = 37
    game.best_combo = 9
    game.reactions = 5
    game.rooms_cleared = 6
    game.damage_dealt = 4820.0
    game.run_time = 402.0
    game.gold = 214
    game.run_pacts = ["血", "铁", "铁", "风"]
    game.run_mods = ["死寂", "血月", "金潮"]
    game.bounty_count = 2
    game.bounty_soul = 30
    game.player.hp = 0.0
    game.on_player_died()
    await _wait(10)
    await _shot("v27_result")

    get_tree().quit()
