extends StaticBody2D
## 爆炸桶：打一枪就炸，范围内敌我通吃。
## 存在的意义是给房间制造“可以主动利用的地形”。

var game = null
var hp := 1.0
var radius := 19.0
var dead := false
var t := 0.0
var flash := 0.0


func _ready() -> void:
    add_to_group("barrel")


func hit(dmg: float) -> void:
    if dead:
        return
    hp -= dmg
    flash = 1.0
    if hp <= 0.0:
        _explode()


func _explode() -> void:
    if dead:
        return
    dead = true
    if game != null:
        game.on_barrel_destroyed(global_position)
        game.barrel_explode(global_position, 118.0, 45.0, 26.0)
    queue_free()


func _process(delta: float) -> void:
    t += delta
    flash = maxf(0.0, flash - delta * 6.0)
    queue_redraw()


func _draw() -> void:
    var c := Color(1.0, 1.0, 1.0)
    if flash > 0.0:
        c = c.lerp(Color(1.0, 1.0, 1.0), flash)

    var pulse: float = 0.5 + 0.5 * sin(t * 4.0)

    # 危险光晕：远远就能看出“这东西能炸”
    draw_circle(Vector2.ZERO, radius * 1.7, Color(1.0, 0.36, 0.24, 0.06 + 0.07 * pulse))
    draw_circle(Vector2(0.0, radius * 0.62), radius * 1.02, Color(0, 0, 0, 0.24))

    if not GameArt.blit_rect(self, "barrel", Vector2(0.0, -2.0), Vector2(40, 48), c):
        # 桶身
        draw_rect(Rect2(-radius * 0.74, -radius, radius * 1.48, radius * 2.0), c)
        draw_rect(Rect2(-radius * 0.74, -radius * 0.30, radius * 1.48, 5.0), Color(1.0, 0.84, 0.32, 0.95))
        draw_rect(Rect2(-radius * 0.74, -radius * 0.02, radius * 1.48, 2.0), Color(0.96, 0.94, 0.90, 0.35))
        draw_rect(Rect2(-radius * 0.74, -radius, radius * 1.48, radius * 2.0),
                Color(0.10, 0.04, 0.04, 0.8), false, 2.0)

    # 顶部呼吸的警示点
    draw_circle(Vector2.ZERO, 4.0, Color(1.0, 0.85, 0.35, 0.45 + 0.5 * pulse))
