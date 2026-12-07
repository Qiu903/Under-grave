extends Node
## v14 截图脚本：楼层词缀条、元素反应飘字、结算评级。

var game = null


func _wait(n: int) -> void:
    for i in n:
        await get_tree().process_frame


func _shot(name: String) -> void:
    await RenderingServer.frame_post_draw
    var img: Image = get_viewport().get_texture().get_image()
    img.save_png("res://.screenshots/%s.png" % name)
    print("SHOT ", name)


func _nearest(pos: Vector2):
    var best = null
    var bd := 9999.0
    for e in get_tree().get_nodes_in_group("enemy"):
        if is_instance_valid(e):
            var d: float = e.position.distance_to(pos)
            if d < bd:
                bd = d
                best = e
    return best


func _ready() -> void:
    var main = load("res://scenes/main.tscn").instantiate()
    add_child(main)
    game = main
    await _wait(6)

    game.start_run(0)
    await _wait(14)

    # 血月词缀条：贴在血条面板下沿
    game.floor_mod = GameData.FLOOR_MODS[1]
    await _wait(4)
    await _shot("v14_mod")

    # 三种反应同屏：融化 / 爆燃 / 超导
    var spots := [Vector2(400, 300), Vector2(640, 300), Vector2(880, 300)]
    game.spawn_enemy("tank", spots[0])
    game.spawn_enemy("slime", spots[1])
    game.spawn_enemy("shooter", spots[2])
    await _wait(4)

    var e0 = _nearest(spots[0])
    var e1 = _nearest(spots[1])
    var e2 = _nearest(spots[2])
    if e0 != null:
        e0.apply_element("ice", 40.0, {})
        e0.react_cd = 0.0
        e0.apply_element("fire", 40.0, {})
    if e1 != null:
        e1.apply_element("poison", 40.0, {})
        e1.react_cd = 0.0
        e1.apply_element("fire", 40.0, {})
    if e2 != null:
        e2.apply_element("ice", 40.0, {})
        e2.react_cd = 0.0
        e2.apply_element("shock", 40.0, {})
    await _wait(6)
    await _shot("v14_reaction")

    # 结算评级（演示数据，只为把 A 级的显示效果截出来）
    game.kills = 36
    game.best_combo = 17
    game.reactions = 9
    game.rooms_cleared = 6
    game.damage_dealt = 6820.0
    game.damage_taken = 214.0
    game.on_player_died()
    await _wait(10)
    await _shot("v14_result")

    get_tree().quit()
