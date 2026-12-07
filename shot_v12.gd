extends Node
## v12 截图脚本：耐力条 HUD、扣耐力后的状态、TAB 属性面板。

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
    await _shot("v12_menu")

    game.start_run(0)
    await _wait(20)

    for k in ["slime", "shooter", "rusher", "bomber", "sniper"]:
        game.spawn_enemy(k, Vector2(320.0 + float(game.enemies_left) * 60.0, 300.0))
    game.enemies_left = 99
    await _wait(6)
    await _shot("v12_hud")

    # 冲一次，看体力被扣掉后的短条
    game.player._start_dash(Vector2.RIGHT)
    await _wait(2)
    await _shot("v12_stamina_low")

    # 把体力压到不够再冲一次，确认条与 ST 转红
    game.player.stamina = 12.0
    await _wait(2)
    await _shot("v12_stamina_empty")

    game.show_stats = true
    await _wait(10)
    await _shot("v12_stats")

    get_tree().quit()
