extends Node
## v21 截图：① 契约房全景（紫法阵 + 三块碑） ② 签下血契后的当场反馈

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

    # 借一间还没清的普通房，就地改造成契约房：省掉“第 2 层 60% 才出”的运气
    var proom: Dictionary = {}
    var pcell := Vector2i(9999, 9999)
    for c in game.dungeon.rooms.keys():
        var d: Dictionary = game.dungeon.rooms[c]
        if str(d["type"]) == "normal" and not bool(d.get("cleared", false)):
            d["type"] = "pact"
            d["cleared"] = true
            d["spawns"] = []
            d["barrels"] = []
            d["traps"] = []
            d["zones"] = []
            d["items"] = game.dungeon._make_pact_items()
            proom = d
            pcell = c
            break
    if proom.is_empty():
        print("NO ROOM")
        get_tree().quit()
        return

    game._enter_room(pcell, Vector2i.ZERO, false)
    await _wait(12)
    game.player.global_position = Vector2(516, 545)
    game.hint_msg("契约房：不卖东西　·　三块碑各是一笔交易，签不签由你", 6.0)
    await _wait(8)
    await _shot("v21_pact")

    # 签下血契：碑体消失、红光炸开、右上提示当场结算
    var it_b: Dictionary = {}
    for it in proom["items"]:
        if str(it["kind"]) == "pact_blood":
            it_b = it
    game.player.hp = float(game.player.max_hp)
    game._use_item(proom, it_b)
    await _wait(5)
    await _shot("v21_pact_sign")

    get_tree().quit()
