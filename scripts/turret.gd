extends Node2D
## 工程师的炮台：自动索敌，持续若干秒。

var game = null
var life := 12.0
var max_life := 12.0
var fire_rate := 4.0
var damage := 9.0
var cd := 0.0
var radius := 13.0
var aim := Vector2.RIGHT
var flash := 0.0


func _ready() -> void:
    add_to_group("turret")


func setup(g, p_life: float, p_rate: float, p_dmg: float) -> void:
    game = g
    life = p_life
    max_life = p_life
    fire_rate = p_rate
    damage = p_dmg


func _process(delta: float) -> void:
    if game == null or game.state != "playing":
        return

    life -= delta
    cd -= delta
    flash = maxf(0.0, flash - delta * 10.0)

    if life <= 0.0:
        game.fx.burst(global_position, Color(0.95, 0.65, 0.45), 10, 160.0, 2.0)
        queue_free()
        return

    var target = null
    var best := 460.0
    for e in get_tree().get_nodes_in_group("enemy"):
        if not is_instance_valid(e):
            continue
        var d: float = global_position.distance_to(e.position)
        if d < best:
            best = d
            target = e

    if target != null:
        aim = (target.position - global_position).normalized()
        if cd <= 0.0:
            cd = 1.0 / maxf(0.1, fire_rate)
            var s := {
                "speed": 780.0, "radius": 3.5, "color": Color(0.95, 0.70, 0.45),
                "pierce": 0, "behavior": "normal", "life": 1.1,
            }
            game.spawn_bullet(global_position + aim * 16.0, aim, s, true, damage, false)
            flash = 1.0

    queue_redraw()


func _draw() -> void:
    var fade: float = clampf(life / maxf(0.01, max_life), 0.0, 1.0)
    var col := Color(1.0, 1.0, 1.0)
    col.a = 0.45 + 0.55 * fade

    draw_circle(Vector2.ZERO, radius + 6.0, Color(0.95, 0.65, 0.45, 0.10 + 0.06 * fade))
    if not GameArt.blit(self, "turret", Vector2.ZERO, 40.0, col, aim.angle()):
        var c2 := Color(0.95, 0.65, 0.45, col.a)
        draw_rect(Rect2(-radius, -radius, radius * 2.0, radius * 2.0), c2)
        draw_rect(Rect2(-radius, -radius, radius * 2.0, radius * 2.0), Color(1, 1, 1, 0.55), false, 2.0)
    else:
        # 炮塔底盘自带炮管，这里补一条朝向线表示当前锁定
        draw_line(Vector2.ZERO, aim * 20.0, Color(1.0, 0.80, 0.55, 0.35 * fade), 2.0, true)

    var barrel := 22.0
    draw_line(Vector2.ZERO, aim * barrel, Color(1.0, 0.88, 0.66, 0.55 * fade), 3.0, true)
    if flash > 0.0:
        GameArt.blit(self, "fx_glow", aim * (barrel + 3.0), 26.0,
                Color(1.0, 0.85, 0.55, flash))
        draw_circle(aim * (barrel + 3.0), 4.0 * flash + 2.0, Color(1.0, 0.9, 0.6, flash))
