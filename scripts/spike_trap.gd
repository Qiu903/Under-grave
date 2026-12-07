extends Node2D
## 尖刺地刺：缩回 → 预警 → 弹出，敌我都扎。
## 房间里第二种“可以被利用的地形”：把怪引到刺上，自己别站上去。
## 尖刺只在一轮弹出里扎一次，不会把站在上面的目标反复扣血。

var game = null
var radius := 22.0
var dmg := 13.0
var cycle := 3.4
var phase := 0.0
var hit_player := false
var hit_enemies: Dictionary = {}
var t := 0.0

const RETRACT := 1.9
const WARN := 0.6

const HOLES := [Vector2(-11, -11), Vector2(11, -11), Vector2(-11, 11), Vector2(11, 11), Vector2.ZERO]


func setup(p_phase: float) -> void:
    phase = p_phase


## 0 缩回 / 1 预警 / 2 弹出
func state() -> int:
    if phase < RETRACT:
        return 0
    if phase < RETRACT + WARN:
        return 1
    return 2


func _process(delta: float) -> void:
    t += delta
    if game == null or game.state != "playing":
        queue_redraw()
        return

    var before := state()
    phase = fmod(phase + delta, cycle)
    var now := state()
    if now == 2 and before != 2:
        hit_player = false
        hit_enemies.clear()
        game.play_sfx("hit")
        game.fx.spark(global_position, Color(0.85, 0.88, 0.95), 5, 150.0)
    if now == 2:
        _stab()
    queue_redraw()


func _stab() -> void:
    if game.player != null and not hit_player:
        if game.player.global_position.distance_to(global_position) < radius + 10.0:
            hit_player = true
            game.player.take_damage(dmg, (game.player.global_position - global_position).normalized())
    for e in get_tree().get_nodes_in_group("enemy"):
        if not is_instance_valid(e) or hit_enemies.has(e):
            continue
        if e.position.distance_to(global_position) < radius + float(e.get("radius")):
            hit_enemies[e] = true
            e.take_damage(dmg * 2.2, (e.position - global_position).normalized())
            game.fx.burst(e.position, Color(0.90, 0.92, 0.96), 5, 170.0, 2.0)


func _draw() -> void:
    var s := state()

    if not GameArt.blit(self, "trap_spike", Vector2.ZERO, radius * 2.4):
        # 底座：暗铁板 + 四个铆钉
        draw_rect(Rect2(-radius, -radius, radius * 2.0, radius * 2.0), Color(0.13, 0.13, 0.17, 0.92))
        draw_rect(Rect2(-radius, -radius, radius * 2.0, radius * 2.0), Color(0.34, 0.34, 0.40, 0.90), false, 2.0)
        for sx in [-1.0, 1.0]:
            for sy in [-1.0, 1.0]:
                draw_circle(Vector2(sx * (radius - 5.0), sy * (radius - 5.0)), 1.8, Color(0.52, 0.52, 0.58))
        for h in HOLES:
            draw_circle(h, 3.2, Color(0.04, 0.04, 0.06))

    if s == 1:
        var p := (phase - RETRACT) / WARN
        draw_rect(Rect2(-radius, -radius, radius * 2.0, radius * 2.0),
                Color(1.0, 0.30, 0.25, 0.12 + 0.26 * p))
        for h in HOLES:
            draw_circle(h, 2.0 + 2.2 * p, Color(1.0, 0.55, 0.45, 0.75))
    elif s == 2:
        for h in HOLES:
            draw_colored_polygon(PackedVector2Array([
                h + Vector2(-4.0, 3.0), h + Vector2(4.0, 3.0), h + Vector2(0.0, -16.0)]),
                Color(0.88, 0.90, 0.96))
            draw_colored_polygon(PackedVector2Array([
                h + Vector2(-4.0, 3.0), h + Vector2(0.0, -16.0), h + Vector2(-1.0, 3.0)]),
                Color(0.56, 0.60, 0.68))
