extends Node
## v29 截图：暂停页第三行「契约」、首领二阶段场地扩张

var game = null


func _wait(n: int) -> void:
    for i in n:
        await get_tree().process_frame


## 按真实毫秒等待。create_timer 会被 hitstop 的 Engine.time_scale 拖慢，
## 首领战里 hitstop 一多，2 秒能等成两分钟
func _sleep(sec: float) -> void:
    var until := Time.get_ticks_msec() + int(sec * 1000.0)
    while Time.get_ticks_msec() < until:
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
    game._pact_iron({"pos": Vector2.ZERO, "taken": false})
    game._pact_wind({"pos": Vector2.ZERO, "taken": false})

    var cell := _first_room("normal")
    if cell.x > 900:
        cell = _first_room("elite")
    game._enter_room(cell, Vector2i.ZERO, false)
    await _wait(40)
    game.player.hp = game.player.max_hp
    game.state = "paused"
    await _wait(6)
    await _shot("v29_pause")
    game.state = "playing"

    # 首领二阶段：用真实时间等，打点式的帧数等待在 1600×900 窗口下跑得太快
    game._start_floor(1, false)
    await _wait(8)
    game._enter_room(game.dungeon.boss_cell, Vector2i.ZERO, false)
    await _sleep(1.7)
    var boss = get_tree().get_first_node_in_group("boss")
    if boss != null and is_instance_valid(boss):
        boss.hp = float(boss.max_hp) * 0.45
    await _sleep(1.4)
    game.player.hp = game.player.max_hp
    await _wait(6)
    await _shot("v29_phase2")

    get_tree().quit()
