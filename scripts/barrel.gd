extends StaticBody2D
## 容器：五种属性，全部“非敌非友”——打爆之后敌我都吃效果。
##   explosive 爆炸桶：范围伤害，最常见
##   ice       冰锥桶：敌人冻结，玩家被减速
##   poison    毒气桶：原地留下毒雾
##   shock     电弧桶：连锁电弧，在怪堆里收益最高
##   heal      圣水桶：敌我都回血，救场也能救怪
## 打一枪就爆；被别的桶波及也会连锁。

const KINDS := ["explosive", "ice", "poison", "shock", "heal"]

const GLOW := {
    "explosive": Color(1.00, 0.36, 0.24),
    "ice": Color(0.45, 0.85, 1.00),
    "poison": Color(0.50, 0.95, 0.36),
    "shock": Color(0.72, 0.80, 1.00),
    "heal": Color(1.00, 0.86, 0.45),
}

var game = null
var kind := "explosive"
var hp := 1.0
var radius := 19.0
var dead := false
var t := 0.0
var flash := 0.0


func _ready() -> void:
    add_to_group("barrel")


func setup(p_kind: String) -> void:
    kind = p_kind if GLOW.has(p_kind) else "explosive"


func hit(dmg: float) -> void:
    if dead:
        return
    hp -= dmg
    flash = 1.0
    if hp <= 0.0:
        _burst()


func _burst() -> void:
    if dead:
        return
    dead = true
    if game != null:
        game.on_barrel_destroyed(global_position)
        game.barrel_effect(kind, global_position)
    queue_free()


func _process(delta: float) -> void:
    t += delta
    flash = maxf(0.0, flash - delta * 6.0)
    queue_redraw()


func _draw() -> void:
    var glow: Color = GLOW.get(kind, GLOW["explosive"])
    var c := Color.WHITE.lerp(Color(1.0, 1.0, 1.0), flash)
    var pulse: float = 0.5 + 0.5 * sin(t * 4.0)

    # 危险光晕：远远就能看出“这东西会出事”，颜色即属性
    draw_circle(Vector2.ZERO, radius * 1.7, Color(glow.r, glow.g, glow.b, 0.06 + 0.07 * pulse))
    draw_circle(Vector2(0.0, radius * 0.62), radius * 1.02, Color(0, 0, 0, 0.24))

    var art_id := "barrel_" + kind
    if not GameArt.has(art_id):
        art_id = "barrel"
    if not GameArt.blit_rect(self, art_id, Vector2(0.0, -2.0), Vector2(40, 48), c):
        # 桶身
        draw_rect(Rect2(-radius * 0.74, -radius, radius * 1.48, radius * 2.0), c)
        draw_rect(Rect2(-radius * 0.74, -radius * 0.30, radius * 1.48, 5.0), glow)
        draw_rect(Rect2(-radius * 0.74, -radius * 0.02, radius * 1.48, 2.0), Color(0.96, 0.94, 0.90, 0.35))
        draw_rect(Rect2(-radius * 0.74, -radius, radius * 1.48, radius * 2.0),
                Color(0.10, 0.04, 0.04, 0.8), false, 2.0)

    # 顶部呼吸的警示点
    draw_circle(Vector2.ZERO, 4.0, Color(glow.r, glow.g, glow.b, 0.45 + 0.5 * pulse))
