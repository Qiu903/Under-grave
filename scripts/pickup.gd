extends Area2D
## 地面掉落物：武器或治疗球。踩上去自动生效。

var kind := "weapon"
var weapon_id := "smg"
var amount := 25.0
var game = null
var t := 0.0
var base_y := 0.0
var taken := false


func _ready() -> void:
    add_to_group("pickup")
    base_y = position.y


func setup(p_kind: String, g, p_weapon := "smg", p_amount := 25.0) -> void:
    kind = p_kind
    game = g
    weapon_id = p_weapon
    amount = p_amount
    base_y = position.y


func _process(delta: float) -> void:
    t += delta
    position.y = base_y + sin(t * 3.0) * 4.0
    queue_redraw()


## 由 game 在玩家按 E 时调用，不再踩上去自动生效
func collect() -> void:
    if taken or game == null:
        return
    taken = true
    if kind == "weapon":
        game.on_pickup_weapon(weapon_id, global_position)
    else:
        game.on_pickup_heal(amount, global_position)
    queue_free()


func _draw() -> void:
    var pulse: float = 0.5 + 0.5 * sin(t * 4.0)
    var col := Color(0.45, 0.85, 1.0)
    if kind == "weapon":
        var w: Dictionary = GameData.WEAPONS.get(weapon_id, {})
        col = GameData.rarity_color(str(w.get("rarity", "common")))
    else:
        col = Color(1.0, 0.42, 0.46)

    # 软光底：地面掉落物先“亮”出来，再谈形状
    GameArt.blit(self, "fx_glow", Vector2.ZERO, 62.0,
            Color(col.r, col.g, col.b, 0.22 + 0.16 * pulse))

    # 被选中可交互时加一圈高亮
    if game != null and game._iact_node == self:
        draw_arc(Vector2.ZERO, 27.0, 0.0, TAU, 30, Color(1, 1, 1, 0.45 + 0.30 * pulse), 2.0, true)

    if kind == "weapon":
        var w2: Dictionary = GameData.WEAPONS.get(weapon_id, {})
        col = GameData.rarity_color(str(w2.get("rarity", "common")))
        draw_circle(Vector2.ZERO, 26.0, Color(col.r, col.g, col.b, 0.10 + 0.10 * pulse))
        # 地面武器和手上武器共用同一张皮肤
        if not GameArt.blit_rect(self, "weapon_" + weapon_id, Vector2.ZERO, Vector2(56, 28)):
            var pts := PackedVector2Array([
                Vector2(0.0, -15.0), Vector2(15.0, 0.0), Vector2(0.0, 15.0), Vector2(-15.0, 0.0),
            ])
            draw_colored_polygon(pts, col)
            var outline := PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]])
            draw_polyline(outline, Color(1, 1, 1, 0.85), 2.0, true)
            draw_rect(Rect2(-8.0, -2.5, 13.0, 5.0), Color(0.08, 0.10, 0.14, 0.92))
            draw_rect(Rect2(-1.0, 2.0, 4.0, 6.0), Color(0.08, 0.10, 0.14, 0.92))
        draw_arc(Vector2.ZERO, 29.0, 0.0, TAU, 30, Color(col.r, col.g, col.b, 0.45), 1.5, true)
    else:
        draw_circle(Vector2.ZERO, 22.0, Color(1.0, 0.4, 0.45, 0.12 + 0.10 * pulse))
        draw_circle(Vector2.ZERO, 11.0, Color(0.95, 0.35, 0.40))
        # 十字
        draw_rect(Rect2(-3, -8, 6, 16), Color(1, 1, 1, 0.9))
        draw_rect(Rect2(-8, -3, 16, 6), Color(1, 1, 1, 0.9))

    # 两颗绕行的小星点，让地面掉落物有“活着”的感觉
    for i in 2:
        var a: float = t * 2.2 + PI * float(i)
        var sp := Vector2(cos(a), sin(a)) * 21.0
        draw_circle(sp, 1.8, Color(1, 1, 1, 0.55 + 0.35 * pulse))
