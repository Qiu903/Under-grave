extends Control
## 小地图：右上角整层导航。
## 只保留三种状态色：已清亮色 / 未探索暗色 / 特殊房单一金棕色。
## 不再按房型分红、金、青、粉、紫，避免整张图五颜六色。

var game = null


const CLEAR_COLOR := Color(0.82, 0.79, 0.69)
const DARK_COLOR := Color(0.11, 0.13, 0.17)
const VISITED_COLOR := Color(0.30, 0.32, 0.37)
const SPECIAL_COLOR := Color(0.78, 0.58, 0.28)
## v13：首领房用紫色单独标出来，格心再压一个骷髅
const BOSS_COLOR := Color(0.64, 0.36, 0.94)
const PANEL_BG := Color(0.035, 0.045, 0.060, 0.94)
const FRAME := Color(0.42, 0.37, 0.28, 0.75)
const TEXT_DIM := Color(0.62, 0.60, 0.52)


func _ready() -> void:
    mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
    queue_redraw()


func _is_special(t: String) -> bool:
    # v23 打磨：v21 的契约房漏在这张表外，导航图上跟普通房长得一样，走两遍都记不住它在哪
    return t in ["boss", "treasure", "shop", "altar", "elite", "challenge", "trap", "rest", "pact"]


func _draw() -> void:
    if game == null or game.dungeon == null or game.state != "playing":
        return

    var panel := Rect2(GameConfig.VIEW_W - 180.0, 92.0, 158.0, 164.0)
    var header_h := 24.0
    var map_area := Rect2(panel.position.x + 8.0, panel.position.y + header_h + 6.0,
            panel.size.x - 16.0, panel.size.y - header_h - 16.0)

    # 面板：投影 + 深色底 + 双层细框，和游戏内的暗金 UI 统一
    draw_rect(Rect2(panel.position + Vector2(2, 3), panel.size), Color(0, 0, 0, 0.35))
    draw_rect(panel, PANEL_BG)
    draw_rect(panel, FRAME, false, 1.0)
    draw_rect(panel.grow(-3.0), Color(0.30, 0.27, 0.21, 0.45), false, 1.0)
    draw_rect(Rect2(panel.position, Vector2(panel.size.x, header_h)), Color(0.09, 0.085, 0.07, 0.92))
    draw_line(Vector2(panel.position.x + 8.0, panel.position.y + header_h),
            Vector2(panel.end.x - 8.0, panel.position.y + header_h), FRAME, 1.0)

    var f := ThemeDB.fallback_font
    draw_string(f, Vector2(panel.position.x + 11.0, panel.position.y + 17.0), "地牢导航",
            HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.86, 0.78, 0.58))
    var floor_txt := "B%d" % game.floor_index
    if game.floor_index > game.total_floors:
        floor_txt = "深%d" % game.floor_index
    draw_string(f, Vector2(panel.position.x, panel.position.y + 17.0), floor_txt,
            HORIZONTAL_ALIGNMENT_RIGHT, panel.size.x - 11.0, 11, TEXT_DIM)

    # 整层房间包围盒，居中铺进地图区域
    var min_cx := 9999
    var min_cy := 9999
    var max_cx := -9999
    var max_cy := -9999
    for c in game.dungeon.rooms.keys():
        min_cx = mini(min_cx, c.x)
        min_cy = mini(min_cy, c.y)
        max_cx = maxi(max_cx, c.x)
        max_cy = maxi(max_cy, c.y)
    var cols: int = max_cx - min_cx + 1
    var rows: int = max_cy - min_cy + 1
    var cell: float = minf(23.0, minf(map_area.size.x / float(cols), map_area.size.y / float(rows)))
    var grid := Vector2(cols * cell, rows * cell)
    var base := map_area.get_center() - grid * 0.5

    # 通道线：低对比，只负责把房间连起来
    for c in game.dungeon.rooms.keys():
        for d in [Vector2i.RIGHT, Vector2i.DOWN]:
            if not game.dungeon.rooms.has(c + d):
                continue
            # v18：没被发现的隐藏房不画通道，否则等于直接告诉玩家墙里有东西
            var ra: Dictionary = game.dungeon.rooms[c]
            var rb: Dictionary = game.dungeon.rooms[c + d]
            var hide_a: bool = bool(ra.get("hidden", false)) and not bool(ra["visited"])
            var hide_b: bool = bool(rb.get("hidden", false)) and not bool(rb["visited"])
            if hide_a or hide_b:
                continue
            var a := base + (Vector2(c - Vector2i(min_cx, min_cy)) + Vector2(0.5, 0.5)) * cell
            var b := base + (Vector2(c + d - Vector2i(min_cx, min_cy)) + Vector2(0.5, 0.5)) * cell
            draw_line(a, b, Color(0.29, 0.29, 0.30, 0.70), 2.0, true)

    for c in game.dungeon.rooms.keys():
        var data: Dictionary = game.dungeon.rooms[c]
        var visited: bool = bool(data["visited"])
        if bool(data.get("hidden", false)) and not visited:
            continue
        var cleared: bool = bool(data["cleared"])
        var special := _is_special(str(data["type"]))
        var is_boss := str(data["type"]) == "boss"
        var is_vault := str(data["type"]) == "vault"

        var p := base + Vector2(c - Vector2i(min_cx, min_cy)) * cell
        var rect := Rect2(p.x + 2.0, p.y + 2.0, cell - 4.0, cell - 4.0)

        # 统一底色：已清亮、进过中灰、没去过暗
        var fill := DARK_COLOR
        if cleared:
            fill = CLEAR_COLOR
        elif visited:
            fill = VISITED_COLOR

        # 首领房：整层唯一一块紫色，未探索也保持紫调，方便玩家认路
        if is_boss:
            if cleared:
                fill = BOSS_COLOR
            elif visited:
                fill = BOSS_COLOR.darkened(0.45)
            else:
                fill = Color(0.21, 0.13, 0.32)
        # 其余特殊房仍用统一金棕：已清填色，未清只描边
        elif special and cleared:
            fill = SPECIAL_COLOR
        # v18 宝库：进去过之后才亮成金块
        elif is_vault:
            fill = SPECIAL_COLOR
        draw_rect(Rect2(rect.position + Vector2(1.0, 2.0), rect.size), Color(0, 0, 0, 0.30))
        draw_rect(rect, fill)
        if is_boss:
            draw_rect(rect, BOSS_COLOR, false, 1.6)
            _draw_boss_mark(rect, cleared)
        elif special and not cleared:
            draw_rect(rect, SPECIAL_COLOR, false, 1.5)
        elif cleared:
            draw_rect(Rect2(rect.position, Vector2(rect.size.x, 2.0)), Color(1, 1, 1, 0.18))

        if special and not is_boss:
            var dp := rect.position + Vector2(rect.size.x - 4.5, 4.5)
            var dc := darken_color(SPECIAL_COLOR, 0.35) if cleared else SPECIAL_COLOR
            draw_colored_polygon(PackedVector2Array([
                dp + Vector2(0, -3.0), dp + Vector2(3.0, 0),
                dp + Vector2(0, 3.0), dp + Vector2(-3.0, 0),
            ]), dc)

        if c == game.current_cell:
            draw_rect(rect.grow(2.0), Color(0.96, 0.93, 0.84, 0.95), false, 2.0)


## 首领房的格心标识：一颗小骷髅。已清后暗一点，但不消失
func _draw_boss_mark(rect: Rect2, cleared: bool) -> void:
    var c := rect.get_center()
    var bone := Color(0.94, 0.88, 1.0) if not cleared else Color(0.80, 0.70, 0.92)
    var ink := Color(0.10, 0.05, 0.14, 0.95)
    var r: float = minf(rect.size.x, rect.size.y) * 0.29
    # 头骨
    draw_circle(c + Vector2(0, -r * 0.28), r, bone)
    draw_rect(Rect2(c.x - r * 0.62, c.y + r * 0.28, r * 1.24, r * 0.72), bone)
    # 眼窝
    draw_circle(c + Vector2(-r * 0.40, -r * 0.34), r * 0.27, ink)
    draw_circle(c + Vector2(r * 0.40, -r * 0.34), r * 0.27, ink)
    # 牙缝
    for i in 3:
        draw_rect(Rect2(c.x - r * 0.42 + float(i) * r * 0.36, c.y + r * 0.60, r * 0.14, r * 0.34), ink)


func darken_color(c: Color, t: float) -> Color:
    return Color(c.r * (1.0 - t), c.g * (1.0 - t), c.b * (1.0 - t), c.a)
