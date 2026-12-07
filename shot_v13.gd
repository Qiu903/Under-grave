extends Node
## v13 截图脚本：新骑士立绘、休息房泉水、挑战房、陷阱房、boss 房紫色导航格、掉落物。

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
    await _wait(6)
    await _shot("v13_menu")

    game.start_run(0)
    await _wait(18)
    await _shot("v13_knight")

    var cell: Vector2i = game.current_cell
    var data: Dictionary = game.dungeon.rooms[cell]
    var center: Vector2 = GameConfig.ROOM_RECT.get_center()

    # 休息房：一口泉水
    data["type"] = "rest"
    data["cleared"] = true
    data["visited"] = true
    data["spawns"] = []
    data["wave2"] = []
    data["barrels"] = []
    data["traps"] = []
    data["items"] = [{"kind": "spring", "pos": center + Vector2(0, 10), "taken": false}]
    game._enter_room(cell, Vector2i.ZERO, true)
    await _wait(10)
    await _shot("v13_rest")

    # 陷阱房：宝箱 + 十根地刺
    data["type"] = "trap"
    data["cleared"] = true
    data["items"] = [{"kind": "chest", "pos": center + Vector2(0, -20), "taken": false, "chest_weapon": "starfall"}]
    data["traps"] = game.dungeon._make_trap_room_traps()
    game._enter_room(cell, Vector2i.ZERO, true)
    await _wait(10)
    await _shot("v13_trap")

    # 挑战房：血色符文圈 + 两波精英
    data["type"] = "challenge"
    data["cleared"] = false
    data["visited"] = false
    var sp1: Array = game.dungeon._make_challenge_spawns()
    for i in sp1.size():
        sp1[i]["pos"] = center + Vector2(-220.0 + float(i % 2) * 440.0, -110.0 + float(i / 2) * 120.0)
    var sp2: Array = game.dungeon._make_challenge_wave2()
    for i in sp2.size():
        sp2[i]["pos"] = center + Vector2(-240.0 + float(i % 3) * 240.0, -60.0 + float(i / 3) * 130.0)
    data["spawns"] = sp1
    data["wave2"] = sp2
    data["wave2_pending"] = false
    data["items"] = []
    data["traps"] = []
    data["barrels"] = []
    game._enter_room(cell, Vector2i.ZERO, true)
    await _wait(16)
    await _shot("v13_challenge")

    # 掉落物：六种拾取物铺一排
    game.enemies_left = 0
    var kinds := ["heal", "energy", "shield", "stamina", "gold", "buff"]
    for i in kinds.size():
        game._spawn_pickup(kinds[i], center + Vector2(-180.0 + float(i) * 70.0, 120.0), "", 30.0)
    await _wait(10)
    await _shot("v13_drops")

    # boss 房：导航格变紫 + 格心骷髅标识
    var boss_cell: Vector2i = game.dungeon.boss_cell
    game._enter_room(boss_cell, Vector2i.ZERO, true)
    await _wait(24)
    await _shot("v13_boss_minimap")

    get_tree().quit()
