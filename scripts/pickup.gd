extends Area2D
## 地面掉落物：武器、治疗 / 能量 / 护盾 / 体力 / 金币 / 临时增益。按 E 拾取。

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
        game.on_pickup_item(kind, amount, global_position)
    queue_free()


## 掉落物主色：地面上一眼能分出“这是回血还是回蓝”
func _kind_color() -> Color:
    match kind:
        "heal":
            return Color(1.0, 0.42, 0.46)
        "energy":
            return Color(0.34, 0.95, 0.86)
        "shield":
            return Color(0.36, 0.66, 1.00)
        "stamina":
            return Color(0.64, 0.92, 0.34)
        "gold":
            return Color(1.00, 0.82, 0.32)
        "buff":
            return Color(1.00, 0.62, 0.30)
    return Color(0.45, 0.85, 1.0)


func _draw() -> void:
    var pulse: float = 0.5 + 0.5 * sin(t * 4.0)
    var col := Color(0.45, 0.85, 1.0)
    if kind == "weapon":
        var w: Dictionary = GameData.WEAPONS.get(weapon_id, {})
        col = GameData.rarity_color(str(w.get("rarity", "common")))
    else:
        col = _kind_color()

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
        if not GameArt.blit_rect(self, "weapon_" + weapon_id, Vector2.ZERO, Vector2(64, 32)):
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
        draw_circle(Vector2.ZERO, 22.0, Color(col.r, col.g, col.b, 0.12 + 0.10 * pulse))
        draw_circle(Vector2.ZERO, 11.0, col)
        _draw_glyph(col)

    # 两颗绕行的小星点，让地面掉落物有“活着”的感觉
    for i in 2:
        var a: float = t * 2.2 + PI * float(i)
        var sp := Vector2(cos(a), sin(a)) * 21.0
        draw_circle(sp, 1.8, Color(1, 1, 1, 0.55 + 0.35 * pulse))


## 图标：能量=闪电、护盾=盾、体力=电池、金币=币、增益=星
func _draw_glyph(col: Color) -> void:
    var ink := Color(0.10, 0.12, 0.16, 0.92)
    var white := Color(1, 1, 1, 0.92)
    match kind:
        "energy":
            draw_colored_polygon(PackedVector2Array([
                Vector2(1.5, -8.0), Vector2(-5.0, 1.0), Vector2(-0.5, 1.0),
                Vector2(-2.0, 8.0), Vector2(5.5, -1.5), Vector2(0.8, -1.5),
            ]), ink)
        "shield":
            draw_colored_polygon(PackedVector2Array([
                Vector2(0, -8.0), Vector2(7.0, -4.0), Vector2(6.0, 3.5),
                Vector2(0, 8.0), Vector2(-6.0, 3.5), Vector2(-7.0, -4.0),
            ]), white)
            draw_colored_polygon(PackedVector2Array([
                Vector2(0, -4.0), Vector2(3.6, -1.6), Vector2(3.0, 2.0),
                Vector2(0, 4.6), Vector2(-3.0, 2.0), Vector2(-3.6, -1.6),
            ]), Color(col.r * 0.55, col.g * 0.55, col.b * 0.55, 0.95))
        "stamina":
            draw_rect(Rect2(-6.0, -7.0, 12.0, 15.0), white)
            draw_rect(Rect2(-2.0, -9.5, 4.0, 2.5), white)
            draw_rect(Rect2(-4.5, -4.6, 9.0, 2.0), ink)
            draw_rect(Rect2(-4.5, -1.0, 9.0, 2.0), ink)
            draw_rect(Rect2(-4.5, 2.6, 9.0, 2.0), ink)
        "gold":
            draw_arc(Vector2.ZERO, 7.0, 0.0, TAU, 24, ink, 2.0, true)
            draw_rect(Rect2(-1.4, -5.4, 2.8, 10.8), ink)
            draw_arc(Vector2(0, -2.4), 3.4, -PI * 0.5, PI * 0.5, 10, ink, 1.8, true)
            draw_arc(Vector2(0, 2.6), 3.4, PI * 0.5, PI * 1.5, 10, ink, 1.8, true)
        "buff":
            var sp := PackedVector2Array()
            for i in 10:
                var a := -PI * 0.5 + TAU * float(i) / 10.0
                var rr := 8.0 if i % 2 == 0 else 3.4
                sp.append(Vector2(cos(a), sin(a)) * rr)
            draw_colored_polygon(sp, white)
            draw_circle(Vector2.ZERO, 2.2, Color(col.r * 0.5, col.g * 0.5, col.b * 0.5, 0.95))
        _:
            # 治疗：十字
            draw_rect(Rect2(-3, -8, 6, 16), white)
            draw_rect(Rect2(-8, -3, 16, 6), white)
