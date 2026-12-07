extends Control
## 自绘光标：关卡里是瞄准镜，菜单 / 面板 / 结算里是金色指针。
## 系统光标全程隐藏——光标本身也是游戏 UI 的一部分，要和暗底金线的界面同一套语言。

var game = null
var t := 0.0
var spread := 0.0          # 开火后外环张开，随时间收回：读得出后坐力
var pressed := 0.0


func _ready() -> void:
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    process_mode = Node.PROCESS_MODE_ALWAYS
    z_index = 50
    Input.mouse_mode = Input.MOUSE_MODE_HIDDEN


func _process(delta: float) -> void:
    t += delta
    spread = maxf(0.0, spread - delta * 5.0)
    pressed = maxf(0.0, pressed - delta * 6.0)
    if game != null and game.player != null and is_instance_valid(game.player):
        if float(game.player.muzzle) > 0.4:
            spread = 1.0
    queue_redraw()


func _input(event: InputEvent) -> void:
    if event is InputEventMouseButton and event.pressed:
        pressed = 1.0


## 只有真正在关卡里打怪时才用瞄准镜；TAB 面板、暂停、强化、结算一律换指针
func in_level() -> bool:
    return game != null and game.state == "playing" and not game.show_stats


func _draw() -> void:
    var m := get_viewport().get_mouse_position()
    if in_level():
        _draw_scope(m)
    else:
        _draw_pointer(m)


func _draw_scope(m: Vector2) -> void:
    var size := 46.0 + spread * 10.0
    if not GameArt.blit(self, "cursor_scope", m, size):
        draw_arc(m, size * 0.40, 0.0, TAU, 36, Color(1.0, 0.96, 0.84), 2.0, true)
        for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
            draw_line(m + d * size * 0.26, m + d * size * 0.46, Color(1.0, 0.96, 0.84), 2.0, true)
        draw_circle(m, 2.0, Color(1.0, 0.47, 0.35))

    # 准星外再套一圈极淡的扩散环：开火时张开
    if spread > 0.01:
        draw_arc(m, size * 0.5 + spread * 8.0, 0.0, TAU, 36,
                Color(1.0, 0.85, 0.55, 0.45 * spread), 1.5, true)


func _draw_pointer(m: Vector2) -> void:
    var size := 30.0 + pressed * 3.0
    var tex := GameArt.tex("cursor_menu")
    if tex != null:
        # 贴图热点在左上角：把 (3,2) 对准鼠标位置
        var tip := Vector2(3.0, 2.0) * (size / 32.0)
        draw_texture_rect(tex, Rect2(m - tip, Vector2(size, size)), false)
    else:
        var pts := PackedVector2Array([
            m, m + Vector2(0, 22), m + Vector2(6, 17), m + Vector2(10, 26),
            m + Vector2(14, 24), m + Vector2(10, 15), m + Vector2(18, 15),
        ])
        draw_colored_polygon(pts, Color(0.91, 0.75, 0.31))
        var ol := pts.duplicate()
        ol.append(pts[0])
        draw_polyline(ol, Color(0.08, 0.07, 0.10), 1.5, true)

    # 悬停光晕：点击时收紧一下，给“点到了”一个反馈
    draw_arc(m, 13.0 - pressed * 3.0, 0.0, TAU, 24,
            Color(1.0, 0.86, 0.50, 0.22 + 0.28 * pressed), 1.5, true)
