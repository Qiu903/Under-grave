extends Node
## v20 截图：① 左上悬赏条（进行中） ② 结算页悬赏战果 + R 再来一局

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

    # 挑一间还没清的普通房：画面里有怪，悬赏条贴着左上血条
    var cell := Vector2i(999, 999)
    for c in game.dungeon.rooms.keys():
        var d: Dictionary = game.dungeon.rooms[c]
        if str(d["type"]) == "normal" and not bool(d.get("cleared", false)):
            cell = c
            break
    if cell.x != 999:
        game._enter_room(cell, Vector2i.ZERO, false)
        await _wait(14)

    # 固定成「收割 11/18」，进度亮条与剩余量一眼可见
    var data = load("res://scripts/data.gd")
    game.bounty = data.BOUNTIES[0]
    game.bounty_val = 11
    game.bounty_done = false
    game.bounty_failed = false
    game.player.global_position = Vector2(516, 400)
    game.hint_msg("每层挂一条悬赏　·　完成当场给金币，换层自动换新", 6.0)
    await _wait(6)
    await _shot("v20_bounty")

    # 造一局结算：抵 3 层、2 条悬赏，看魂火战果与 R 再来一局那一行
    game.kills = 47
    game.best_combo = 12
    game.reactions = 6
    game.rooms_cleared = 7
    game.floor_index = 3
    game.run_time = 522.0
    game.bounty_count = 2
    game.bounty_soul = 10
    game.state = "dead"
    game._soul_banked = false
    game._bank_soul()
    await _wait(10)
    await _shot("v20_result")

    get_tree().quit()
