extends Node
## v16 截图脚本：地刺层级修复（刺在角色脚下）、多波次房间（第二/第三波）。

var game = null


func _wait(n: int) -> void:
    for i in n:
        await get_tree().process_frame


func _shot(name: String) -> void:
    await RenderingServer.frame_post_draw
    var img: Image = get_viewport().get_texture().get_image()
    img.save_png("res://.screenshots/%s.png" % name)
    print("SHOT ", name)


func _find_room(t: String) -> Vector2i:
    for c in game.dungeon.rooms.keys():
        var r: Dictionary = game.dungeon.rooms[c]
        if str(r["type"]) == t and not bool(r["visited"]):
            return c
    for c in game.dungeon.rooms.keys():
        if str(game.dungeon.rooms[c]["type"]) == t:
            return c
    return Vector2i(999, 999)


func _clear_bullets() -> void:
    for b in get_tree().get_nodes_in_group("bullet"):
        if is_instance_valid(b):
            b.queue_free()


func _clear_fx() -> void:
    if game != null and game.fx != null:
        game.fx.parts.clear()
        game.fx.glows.clear()
        game.fx.bolts.clear()
        game.fx.rings.clear()
        game.fx.flashes.clear()
        game.fx.texts.clear()


func _clear_enemies() -> void:
    for e in get_tree().get_nodes_in_group("enemy"):
        if is_instance_valid(e):
            e.queue_free()


## 把某根地刺钉在「弹出」状态，方便截图对比层级
func _pin_trap(tr, ph: float) -> void:
    tr.set_process(false)
    tr.phase = ph
    tr.t = 6.0
    tr.queue_redraw()


func _ready() -> void:
    var main = load("res://scenes/main.tscn").instantiate()
    add_child(main)
    game = main
    await _wait(6)

    game.start_run(0)
    await _wait(12)

    # ---- 地刺层级：同构图对比「刺压角色」与「刺在脚下」 ----
    var trap_cell := _find_room("trap")
    if trap_cell.x == 999:
        trap_cell = _find_room("normal")
    if trap_cell.x != 999:
        game._enter_room(trap_cell, Vector2i.ZERO, false)
        await _wait(8)
        _clear_bullets()
        _clear_enemies()
        _clear_fx()
        for t in game.traps_layer.get_children():
            if is_instance_valid(t):
                t.queue_free()
        await _wait(2)

        # 修复前：地刺挂回 entities，和角色同层、后绘制 → 盖住角色
        var old_traps: Array = []
        for p in [Vector2(520, 420), Vector2(640, 420), Vector2(760, 420)]:
            var t = load("res://scripts/spike_trap.gd").new()
            t.position = p
            game.entities.add_child(t)
            t.game = game
            t.setup(2.0)
            old_traps.append(t)
        for t in old_traps:
            _pin_trap(t, 2.6)
        game.player.global_position = Vector2(640, 420)
        game.hint_msg("修复前：地刺画在角色之上，踩上去被压住", 4.0)
        await _wait(6)
        await _shot("v16_trap_before")

        # 修复后：挂到 Traps 层，绘制序在角色之前 → 尖刺在脚底下
        for t in old_traps:
            if is_instance_valid(t):
                t.queue_free()
        await _wait(2)
        var made: Array = []
        for p in [Vector2(520, 420), Vector2(640, 420), Vector2(760, 420)]:
            var t = load("res://scripts/spike_trap.gd").new()
            t.position = p
            game.traps_layer.add_child(t)
            t.game = game
            t.setup(2.0)
            made.append(t)
        for t in made:
            _pin_trap(t, 2.6)
        game.player.global_position = Vector2(640, 420)
        game.hint_msg("修复后：地刺在角色脚下，不再压住立绘", 4.0)
        await _wait(6)
        await _shot("v16_trap")

    # ---- 多波次：清完第一波 → 第二波；再清 → 第三波 ----
    var wave_cell := _find_room("normal")
    if wave_cell.x != 999:
        game._enter_room(wave_cell, Vector2i.ZERO, false)
        await _wait(8)
        _clear_bullets()
        _clear_enemies()
        _clear_fx()
        var data: Dictionary = game.dungeon.rooms[wave_cell]
        data["wave_total"] = 3
        data["wave_index"] = 1
        data["cleared"] = false
        data["wave2"] = [
            {"kind": "shooter", "pos": Vector2(320, 300)},
            {"kind": "rusher", "pos": Vector2(480, 300)},
            {"kind": "slime", "pos": Vector2(800, 300)},
            {"kind": "bomber", "pos": Vector2(960, 300)}]
        data["wave3"] = [
            {"kind": "tank", "pos": Vector2(420, 300), "elite": true},
            {"kind": "warden", "pos": Vector2(640, 280), "elite": true},
            {"kind": "hexer", "pos": Vector2(860, 300)}]
        game.enemies_left = 0
        game.player.global_position = Vector2(640, 600)
        game._check_clear()
        await _wait(6)
        await _shot("v16_wave2")

        for e in get_tree().get_nodes_in_group("enemy"):
            if is_instance_valid(e):
                e.queue_free()
        await _wait(2)
        game.enemies_left = 0
        game._check_clear()
        await _wait(6)
        await _shot("v16_wave3")

    get_tree().quit()
