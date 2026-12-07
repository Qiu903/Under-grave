extends Node2D
## 区域效果：毒雾（持续上毒）与预警圈（读秒后爆炸）。
## 敌人和玩家都吃——和容器、尖刺同一套“非敌非友”逻辑：地形对双方都是威胁。
## 首领的陨石雨、冲击波也复用这里的预警圈。

var game = null
var kind := "poison"
var radius := 100.0
var life := 5.0
var max_life := 5.0
var color := Color(0.55, 0.95, 0.38)
var blast_edmg := 0.0
var blast_pdmg := 0.0
var tick := 0.0
var t := 0.0


func setup(p_kind: String, p_radius: float, p_life: float, p_color: Color) -> void:
    kind = p_kind
    radius = p_radius
    life = p_life
    max_life = p_life
    color = p_color


func _process(delta: float) -> void:
    t += delta
    if game == null or game.state != "playing":
        queue_redraw()
        return

    life -= delta
    if kind == "poison":
        tick -= delta
        if tick <= 0.0:
            tick = 0.45
            _poison_tick()
        if life <= 0.0:
            queue_free()
            return
    elif life <= 0.0:
        _blast()
        return
    queue_redraw()


## 毒雾：敌人叠毒 + 掉血，玩家掉血 + 轻微减速
func _poison_tick() -> void:
    var st := {"poison_max": 3, "freeze": 1.0, "burn": 1.0, "ice_vuln": 0.0}
    for e in get_tree().get_nodes_in_group("enemy"):
        if not is_instance_valid(e):
            continue
        if e.position.distance_to(global_position) > radius + float(e.get("radius")):
            continue
        if e.has_method("apply_element"):
            e.apply_element("poison", 14.0, st)
        e.take_damage(2.0)
    if game.player != null and game.player.global_position.distance_to(global_position) < radius + 10.0:
        game.player.take_damage(5.0)
        game.player.apply_slow(0.7, 0.80)


## 预警圈读秒结束：原地炸开
func _blast() -> void:
    if game != null:
        game.fx.ring(global_position, color, radius, 0.40)
        game.fx.burst(global_position, color, 22, 380.0, 3.6)
        game.play_sfx("explode")
        game.shake(8.0)
        for e in get_tree().get_nodes_in_group("enemy"):
            if is_instance_valid(e) and e.position.distance_to(global_position) < radius + float(e.get("radius")):
                e.take_damage(blast_edmg, (e.position - global_position).normalized())
        if game.player != null and game.player.global_position.distance_to(global_position) < radius + 10.0:
            game.player.take_damage(blast_pdmg,
                    (game.player.global_position - global_position).normalized())
    queue_free()


func _draw() -> void:
    var k := clampf(life / maxf(0.01, max_life), 0.0, 1.0)
    if kind == "poison":
        var a := 0.20 * minf(1.0, k * 3.0) * (0.80 + 0.20 * sin(t * 5.0))
        draw_circle(Vector2.ZERO, radius, Color(color.r, color.g, color.b, a))
        draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, Color(color.r, color.g, color.b, a * 1.6), 2.0, true)
        # 雾团：让毒雾不是一块死掉的圆饼
        for i in 7:
            var ang := t * 0.6 + TAU * float(i) / 7.0
            var p := Vector2(cos(ang), sin(ang)) * radius * (0.30 + 0.45 * absf(sin(t * 0.9 + float(i))))
            draw_circle(p, radius * 0.24, Color(color.r, color.g, color.b, a * 0.85))
    else:
        # 预警圈：外环固定，内环随读秒收拢，收到底就炸
        var p := 1.0 - k
        draw_circle(Vector2.ZERO, radius, Color(color.r, color.g, color.b, 0.10 + 0.12 * p))
        draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, Color(color.r, color.g, color.b, 0.55 + 0.35 * p), 2.0, true)
        draw_arc(Vector2.ZERO, radius * (1.0 - p), 0.0, TAU, 40, Color(1, 1, 1, 0.30 + 0.45 * p), 2.0, true)
