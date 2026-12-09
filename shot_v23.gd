extends Node
## v23 打磨截图：左上“本层状态卡”（词缀 + 悬赏两行）、完成态、契约碑新文案
## 词缀一律用本层真抽到的那条，不手改：卡片与底部播报要能对得上，截图才可信

var game = null


func _wait(n: int) -> void:
    for i in n:
        await get_tree().process_frame


func _shot(name: String) -> void:
    await RenderingServer.frame_post_draw
    var img: Image = get_viewport().get_texture().get_image()
    img.save_png("res://.screenshots/%s.png" % name)
    print("SHOT ", name)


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

    # 一直重开第 2 层，直到本层词缀是「血月」——红色词缀 + 橙色悬赏，两行分色最明显
    var guard := 0
    game._start_floor(2, false)
    await _wait(2)
    while str(game.floor_mod.get("id", "")) != "blood" and guard < 10:
        guard += 1
        game._start_floor(2, false)
        await _wait(2)

    game.bounty = {
        "id": "slaughter", "name": "收割", "kind": "kill", "target": 12,
        "gold": 45, "soul": 0, "text": "击杀 12 只敌人",
        "color": Color(1.00, 0.68, 0.30),
    }
    game.bounty_val = 7
    game.bounty_done = false
    game.bounty_failed = false

    var normal_cell := _first_room("normal")
    if normal_cell.x < 900:
        game._enter_room(normal_cell, Vector2i.ZERO, false)
        await _wait(34)
        game.player.hp = game.player.max_hp
        await _wait(4)
        await _shot("v23_card")

        game.bounty_val = 12
        game.bounty_done = true
        await _wait(6)
        await _shot("v23_card_done")

    # 契约房：三碑 + 碑脚下两个罐子，看 12px 两行文案在 190px 碑距下是否还挤
    var pact_cell := _first_room("pact")
    var lguard := 0
    while pact_cell.x >= 900 and lguard < 14:
        lguard += 1
        game._start_floor(2, false)
        await _wait(2)
        pact_cell = _first_room("pact")
    if pact_cell.x < 900:
        game._enter_room(pact_cell, Vector2i.ZERO, false)
        await _wait(34)
        game.player.hp = game.player.max_hp
        game.player.global_position = Vector2(640, 520)
        await _wait(6)
        await _shot("v23_pact")

    get_tree().quit()
