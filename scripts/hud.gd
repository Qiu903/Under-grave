extends Control
## HUD：菜单、血条/护盾/能量、武器、技能、强化三选一、结算遮罩、转场。

var game = null
var font: Font


func _ready() -> void:
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    process_mode = Node.PROCESS_MODE_ALWAYS
    var f := SystemFont.new()
    f.font_names = PackedStringArray(["Microsoft YaHei", "SimHei", "Noto Sans CJK SC"])
    font = f


func _process(_delta: float) -> void:
    queue_redraw()


func _draw() -> void:
    if game == null:
        return
    if game.state == "menu":
        _draw_menu()
        return
    if game.state == "meta":
        _draw_meta()
        return
    if game.player == null:
        return
    _draw_vignette()
    _draw_bars()
    _draw_low_hp()
    _draw_top()
    _draw_bottom()
    if not game.show_stats:
        _draw_hint()
    if game.state == "upgrade":
        _draw_upgrade()
    if game.state == "paused":
        _draw_pause()
    if game.state == "dead" or game.state == "win":
        _draw_result()
    if game.show_stats and game.state == "playing":
        _draw_stats()
    _draw_fade()


func _draw_low_hp() -> void:
    if game.state != "playing":
        return
    var p = game.player
    if game.hurt_t > 0.0:
        _draw_hurt_arc(p)
    var ratio: float = p.hp / maxf(1.0, p.max_hp)
    if ratio >= 0.33:
        return
    var a: float = (0.33 - ratio) / 0.33 * 0.42
    draw_rect(Rect2(0, 0, GameConfig.VIEW_W, GameConfig.VIEW_H), Color(0.95, 0.10, 0.16, a), false, 28.0)


## 受击方向指示：玩家身上一圈红弧，指向伤害来源
func _draw_hurt_arc(p) -> void:
    var a: float = clampf(game.hurt_t / 0.8, 0.0, 1.0)
    var ang: float = game.hurt_dir.angle()
    var c: Vector2 = p.global_position
    draw_arc(c, 46.0, ang - 0.42, ang + 0.42, 22, Color(1.0, 0.32, 0.30, 0.72 * a), 7.0, true)
    draw_arc(c, 46.0, ang - 0.42, ang + 0.42, 22, Color(1.0, 0.72, 0.68, 0.45 * a), 2.0, true)


# ============================================================
#  常规 HUD
# ============================================================

## 暗角：把注意力压回房间中央，也顺便盖住画面四角的空白
func _draw_vignette() -> void:
    if GameArt.blit_rect(self, "fx_vignette",
            Vector2(GameConfig.VIEW_W, GameConfig.VIEW_H) * 0.5,
            Vector2(GameConfig.VIEW_W, GameConfig.VIEW_H)):
        return
    for i in 8:
        var a := 0.035
        draw_rect(Rect2(i * 7.0, i * 5.0, GameConfig.VIEW_W - i * 14.0,
                GameConfig.VIEW_H - i * 10.0), Color(0, 0, 0, a), false, 14.0)


func _ui_chamfer(r: Rect2, ch := 7.0) -> PackedVector2Array:
    return PackedVector2Array([
        Vector2(r.position.x + ch, r.position.y),
        Vector2(r.end.x - ch, r.position.y),
        Vector2(r.end.x, r.position.y + ch),
        Vector2(r.end.x, r.end.y - ch),
        Vector2(r.end.x - ch, r.end.y),
        Vector2(r.position.x + ch, r.end.y),
        Vector2(r.position.x, r.end.y - ch),
        Vector2(r.position.x, r.position.y + ch),
    ])


## 统一的暗色切角面板：投影 + 底 + 细边 + 顶部高光 + 四角刻线
func _ui_panel(r: Rect2, accent: Color, fill := Color(0.035, 0.045, 0.060, 0.92), ch := 7.0) -> void:
    var shadow := _ui_chamfer(Rect2(r.position + Vector2(2, 3), r.size), ch)
    draw_colored_polygon(shadow, Color(0, 0, 0, 0.35))
    var pts := _ui_chamfer(r, ch)
    draw_colored_polygon(pts, fill)
    var border := Color(accent.r, accent.g, accent.b, 0.55)
    var closed := pts.duplicate()
    closed.append(pts[0])
    draw_polyline(closed, border, 1.4, true)
    draw_line(Vector2(r.position.x + ch, r.position.y + 1.0),
            Vector2(r.end.x - ch, r.position.y + 1.0),
            Color(accent.r, accent.g, accent.b, 0.22), 1.0)
    # 四角短刻线
    var tick := Color(accent.r, accent.g, accent.b, 0.85)
    var l := 9.0
    draw_line(Vector2(r.position.x, r.position.y + ch), Vector2(r.position.x, r.position.y + ch + l), tick, 1.8)
    draw_line(Vector2(r.position.x + ch, r.position.y), Vector2(r.position.x + ch + l, r.position.y), tick, 1.8)
    draw_line(Vector2(r.end.x, r.end.y - ch), Vector2(r.end.x, r.end.y - ch - l), tick, 1.8)
    draw_line(Vector2(r.end.x - ch, r.end.y), Vector2(r.end.x - ch - l, r.end.y), tick, 1.8)


func _ui_bar(r: Rect2, ratio: float, col: Color, back := Color(0.10, 0.11, 0.14), ticks := true) -> void:
    draw_rect(r, back)
    var fw: float = r.size.x * clampf(ratio, 0.0, 1.0)
    if fw > 0.5:
        var fill := Rect2(r.position, Vector2(fw, r.size.y))
        draw_rect(fill, col)
        draw_rect(Rect2(fill.position, Vector2(fw, minf(3.0, r.size.y))), col.lightened(0.24))
        draw_rect(Rect2(fill.position.x, fill.end.y - 2.0, fw, 2.0), col.darkened(0.26))
    draw_rect(r, Color(1, 1, 1, 0.10), false, 1.0)
    if ticks and r.size.x > 60.0:
        for i in range(1, 4):
            var tx: float = r.position.x + r.size.x * float(i) / 4.0
            draw_line(Vector2(tx, r.position.y + 1.0), Vector2(tx, r.end.y - 1.0), Color(0, 0, 0, 0.28), 1.0)


## 小标签：稀有度 / 元素 / 职业 chip
func _ui_chip(r: Rect2, col: Color, text: String, text_col := Color.WHITE, size := 11) -> void:
    var fill := Color(col.r, col.g, col.b, 0.20)
    var border := Color(col.r, col.g, col.b, 0.62)
    draw_colored_polygon(_ui_chamfer(r, 4.0), fill)
    var edge := _ui_chamfer(r, 4.0)
    edge.append(edge[0])
    draw_polyline(edge, border, 1.0, true)
    draw_string(font, Vector2(r.position.x, r.position.y + r.size.y * 0.68), text,
            HORIZONTAL_ALIGNMENT_CENTER, r.size.x, size, text_col)


func _draw_bars() -> void:
    var p = game.player
    var accent: Color = p.character.get("color", GameConfig.C_GOLD)
    _ui_panel(Rect2(18, 6, 402, 90), accent, Color(0.030, 0.040, 0.055, 0.90))

    # 头像框
    var panel := Rect2(26, 12, 52, 52)
    draw_rect(panel, Color(0.075, 0.085, 0.110, 0.95))
    if not GameArt.blit(self, str(p.art_id), panel.get_center(), 48.0):
        draw_circle(panel.get_center(), 18.0, accent)
    draw_rect(panel, Color(accent.r, accent.g, accent.b, 0.55), false, 1.0)
    draw_line(Vector2(panel.position.x, panel.position.y), Vector2(panel.position.x + 10.0, panel.position.y),
            Color(accent.r, accent.g, accent.b, 0.95), 2.0)
    draw_line(Vector2(panel.end.x - 10.0, panel.end.y), Vector2(panel.end.x, panel.end.y),
            Color(accent.r, accent.g, accent.b, 0.95), 2.0)

    var x := 90.0
    var y := 13.0
    var w := 316.0

    # 生命
    _ui_bar(Rect2(x, y, w, 16), p.hp / maxf(1.0, p.max_hp), Color(0.88, 0.24, 0.30))
    draw_string(font, Vector2(x, y + 12.0), "HP", HORIZONTAL_ALIGNMENT_LEFT, 34, 10,
            Color(1, 1, 1, 0.62))
    draw_string(font, Vector2(x, y + 12.0), "%d / %d" % [ceili(p.hp), int(p.max_hp)],
            HORIZONTAL_ALIGNMENT_RIGHT, w - 7.0, 12, Color(1, 0.96, 0.94, 0.96))

    # 护盾
    _ui_bar(Rect2(x, y + 19.0, w, 7), p.shield / maxf(1.0, p.max_shield),
            GameConfig.C_SHIELD, Color(0.08, 0.10, 0.14), false)
    draw_string(font, Vector2(x, y + 25.0), "SH", HORIZONTAL_ALIGNMENT_LEFT, 34, 9,
            Color(1, 1, 1, 0.54))
    draw_string(font, Vector2(x, y + 25.0), "%d / %d" % [ceili(p.shield), int(p.max_shield)],
            HORIZONTAL_ALIGNMENT_RIGHT, w - 7.0, 9, Color(0.80, 0.94, 1.0, 0.9))

    # 能量
    _ui_bar(Rect2(x, y + 28.0, w, 7), p.energy / maxf(1.0, p.max_energy),
            GameConfig.C_ENERGY, Color(0.08, 0.10, 0.14), false)

    # 耐力（体力）：冲刺与位移技能的燃料；不足以再冲一次时条与标签转红
    var stam_low: bool = p.stamina < 24.0
    var stam_col := Color(0.94, 0.40, 0.30) if stam_low else Color(0.62, 0.86, 0.38)
    _ui_bar(Rect2(x, y + 37.0, w, 7), p.stamina / maxf(1.0, p.max_stamina),
            stam_col, Color(0.08, 0.10, 0.14), false)
    # 9px 中文在 7px 条上会糊，HUD 统一用 HP / SH / ST 缩写，中文说明交给选角卡与 TAB 面板
    draw_string(font, Vector2(x, y + 43.0), "ST", HORIZONTAL_ALIGNMENT_LEFT, 34, 9,
            Color(1, 1, 1, 0.62) if not stam_low else Color(1.0, 0.80, 0.74, 0.9))
    draw_string(font, Vector2(x, y + 43.0), "%d / %d" % [ceili(p.stamina), int(p.max_stamina)],
            HORIZONTAL_ALIGNMENT_RIGHT, w - 7.0, 9,
            Color(1, 1, 1, 0.92) if not stam_low else Color(1.0, 0.86, 0.82, 0.98))

    # 技能 / 属性
    var skill_txt := "技能 %s（右键 / K）" % str(p.character.get("skill_name", "?"))
    draw_string(font, Vector2(x + 1.0, y + 61.0), skill_txt,
            HORIZONTAL_ALIGNMENT_LEFT, 320, 12, Color(0, 0, 0, 0.8))
    draw_string(font, Vector2(x, y + 60.0), skill_txt,
            HORIZONTAL_ALIGNMENT_LEFT, 320, 12, Color(0.98, 0.88, 0.58))
    var rate_now: float = p.rate_mult * (1.0 + 0.10 * float(p.frenzy_level)) if p.frenzy_t > 0.0 else p.rate_mult
    var stat_txt := "伤害 ×%.2f　射速 ×%.2f　移速 ×%.2f" % [p.dmg_mult, rate_now, p.move_mult]
    draw_string(font, Vector2(x + 1.0, y + 76.0), stat_txt,
            HORIZONTAL_ALIGNMENT_LEFT, 320, 11, Color(0, 0, 0, 0.8))
    draw_string(font, Vector2(x, y + 75.0), stat_txt,
            HORIZONTAL_ALIGNMENT_LEFT, 320, 11, Color(0.66, 0.74, 0.88))


func _draw_bottom() -> void:
    var p = game.player
    var by := 612.0
    var bh := 82.0

    for i in p.weapons.size():
        var active: bool = (i == p.slot)
        var x := 34.0 + float(i) * 294.0
        var wid := str(p.weapons[i])
        var w: Dictionary = GameData.WEAPONS.get(wid, {})
        var rar_id := str(w.get("rarity", "common"))
        var rc: Color = GameData.rarity_color(rar_id)
        var rar: String = str(GameData.RARITY_NAME.get(rar_id, ""))
        var panel := Rect2(x, by, 282.0, bh)
        var ac := rc if active else Color(rc.r * 0.62, rc.g * 0.62, rc.b * 0.62)

        _ui_panel(panel, ac, Color(0.032, 0.040, 0.055, 0.92 if active else 0.78))
        if active:
            draw_line(Vector2(x + 8.0, by + 2.0), Vector2(x + 96.0, by + 2.0), rc, 2.0)

        # 编号
        draw_string(font, Vector2(x + 10.0, by + 16.0), "%d" % (i + 1),
                HORIZONTAL_ALIGNMENT_LEFT, 16, 11, Color(ac.r, ac.g, ac.b, 0.9))

        # 武器图标
        var ir := Rect2(x + 10.0, by + 21.0, 96.0, 48.0)
        draw_rect(ir, Color(0.015, 0.020, 0.030, 0.75))
        draw_rect(ir, Color(ac.r, ac.g, ac.b, 0.20), false, 1.0)
        var wt := GameArt.weapon_tex(wid)
        if wt != null:
            var tc := Color.WHITE if active else Color(0.56, 0.58, 0.66)
            draw_texture_rect(wt, ir.grow(-4.0), false, tc)
        else:
            draw_circle(ir.get_center(), 8.0, ac)

        # 名称 / 稀有度 chip
        draw_string(font, Vector2(x + 116.0, by + 28.0), str(w.get("name", "?")),
                HORIZONTAL_ALIGNMENT_LEFT, 130, 17,
                Color(ac.r, ac.g, ac.b, 1.0 if active else 0.72))
        # v24：稀有度与元素改同一行并排，原来元素 chip 压在 DPS 上、mini 顶着稀有度 chip
        _ui_chip(Rect2(x + 116.0, by + 32.0, 70.0, 16.0), rc, rar,
                Color(rc.r, rc.g, rc.b, 0.95 if active else 0.55), 9)
        if active:
            draw_string(font, Vector2(x + 218.0, by + 14.0), "使用中",
                    HORIZONTAL_ALIGNMENT_RIGHT, 54, 9, Color(0.94, 0.88, 0.62, 0.9))

        # 局部面板：伤害 / 射速 / DPS
        var mini := "伤 %.0f　速 %.1f/s" % [float(w.get("dmg", 0.0)), 1.0 / maxf(0.01, float(w.get("rate", 1.0)))]
        draw_string(font, Vector2(x + 116.0, by + 62.0), mini,
                HORIZONTAL_ALIGNMENT_LEFT, 130, 11,
                Color(0.72, 0.78, 0.92, 0.82 if active else 0.40))
        var dps := int(GameData.weapon_dps(wid))
        draw_string(font, Vector2(x + 116.0, by + 78.0), "DPS %d" % dps,
                HORIZONTAL_ALIGNMENT_LEFT, 80, 12,
                Color(0.80, 0.86, 0.98, 0.92 if active else 0.42))
        var el := str(w.get("element", ""))
        if el != "":
            var ec := GameArt.element_color(el)
            _ui_chip(Rect2(x + 194.0, by + 32.0, 78.0, 16.0), ec, GameArt.element_name(el),
                    Color(ec.r, ec.g, ec.b, 0.95 if active else 0.45), 9)
        else:
            _ui_chip(Rect2(x + 194.0, by + 32.0, 78.0, 16.0), Color(0.42, 0.46, 0.56), "物理",
                    Color(0.62, 0.66, 0.76, 0.70 if active else 0.36), 9)

    # 金币
    draw_circle(Vector2(648, by + 30.0), 9.0, Color(0.14, 0.11, 0.06))
    draw_circle(Vector2(648, by + 30.0), 7.0, GameConfig.C_GOLD)
    draw_circle(Vector2(646, by + 28.0), 2.2, Color(1.0, 0.94, 0.66))
    draw_string(font, Vector2(662, by + 36.0), "%d" % game.gold,
            HORIZONTAL_ALIGNMENT_LEFT, 90, 18, GameConfig.C_GOLD)
    draw_string(font, Vector2(630, by + 58.0), "金币",
            HORIZONTAL_ALIGNMENT_LEFT, 60, 10, Color(0.62, 0.56, 0.40))

    _draw_skill_icon(1150.0, by + 40.0)

    draw_string(font, Vector2(34, 712.0), "WASD 移动 · 左键/J 射击 · 右键/K 技能 · 空格 冲刺 · Q 换枪 · E 交互 · TAB 面板 · F11 全屏 · ESC 暂停",
            HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.44, 0.48, 0.58))


func _draw_top() -> void:
    var p = game.player
    var type_name := _room_type_name(str(game.dungeon.rooms[game.current_cell]["type"]))
    var head := "第 %d / %d 层" % [game.floor_index, game.total_floors]
    if game.floor_index > game.total_floors:
        head = "深层 %d" % game.floor_index
    var mod_name := str(game.floor_mod.get("name", ""))
    var title := "%s　·　%s" % [head, type_name]
    if mod_name != "":
        title += "　·　%s" % mod_name
    draw_string(font, Vector2(0, 34), title,
            HORIZONTAL_ALIGNMENT_CENTER, GameConfig.VIEW_W, 19, Color(0.88, 0.92, 1.0))

    # v23 打磨：楼层词缀与本层悬赏合成一张“本层状态卡”（结尾统一绘制）

    var boss = get_tree().get_first_node_in_group("boss")
    if boss != null and is_instance_valid(boss):
        _draw_boss_bar(boss)

    # 交互提示：走到掉落物 / 货位 / 宝箱旁边，按 E
    if game.interact_text != "" and game.state == "playing" and not game.show_stats:
        var tw: float = font.get_string_size(game.interact_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
        var pw: float = tw + 76.0
        var px: float = (GameConfig.VIEW_W - pw) * 0.5
        draw_rect(Rect2(px, 526.0, pw, 34.0), Color(0.05, 0.07, 0.10, 0.86))
        draw_rect(Rect2(px, 526.0, pw, 34.0), Color(0.88, 0.82, 0.50, 0.55), false, 1.0)
        draw_rect(Rect2(px + 10.0, 534.0, 20.0, 18.0), Color(0.94, 0.86, 0.46))
        draw_string(font, Vector2(px + 10.0, 548.0), "E",
                HORIZONTAL_ALIGNMENT_CENTER, 20.0, 14, Color(0.06, 0.07, 0.10))
        draw_string(font, Vector2(px + 38.0, 549.0), game.interact_text,
                HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.95, 0.96, 1.0))

    draw_string(font, Vector2(920, 34), "%s · 击杀 %d" % [p.character.get("name", ""), game.kills],
            HORIZONTAL_ALIGNMENT_RIGHT, 320, 15, Color(0.72, 0.78, 0.90))

    if game.combo >= 2 and game.combo_timer > 0.0:
        var ca: float = clampf(game.combo_timer / 1.2, 0.0, 1.0)
        var c := Color(1.0, 0.84, 0.38, ca)
        draw_string(font, Vector2(0, 66), "连杀 ×%d" % game.combo,
                HORIZONTAL_ALIGNMENT_CENTER, GameConfig.VIEW_W, 19, c)

    # 激怒提示：怪群开始加速，逼你结束这间房
    if game.enrage > 0.02:
        var ea: float = 0.55 + 0.45 * sin(game.fx_time * 6.0)
        draw_string(font, Vector2(920, 56), "怪群激怒 ×%.2f" % (1.0 + game.enrage * 0.5),
                HORIZONTAL_ALIGNMENT_RIGHT, 320, 13, Color(1.0, 0.45, 0.42, ea))

    _draw_floor_card()


## v23 打磨：楼层词缀 + 本层悬赏合成一张“本层状态卡”。
## 之前是两块各自撑宽的浮块上下叠着，右端参差、间距也不统一，看着碎
func _draw_floor_card() -> void:
    if game.state == "menu" or game.dungeon == null:
        return
    if not game.dungeon.rooms.has(game.current_cell):
        return
    var rows: Array = []

    if not game.floor_mod.is_empty():
        var mc: Color = game.floor_mod.get("color", Color.WHITE)
        rows.append({
            "main": "%s　%s" % [str(game.floor_mod.get("name", "")),
                    str(game.floor_mod.get("desc", ""))],
            "color": mc,
            "tail": "",
            "tail_color": mc,
            "frac": -1.0,
        })

    # 首领房里清房不计悬赏进度，这一行干脆不摆，免得“0/12”看着像卡死
    var in_boss := str(game.dungeon.rooms[game.current_cell]["type"]) == "boss"
    if not game.bounty.is_empty() and not in_boss:
        var b: Dictionary = game.bounty
        var bc: Color = b.get("color", Color.WHITE)
        var tail := ""
        var tc := bc
        if game.bounty_done:
            tail = "已完成"
            tc = Color(0.55, 0.95, 0.62)
        elif game.bounty_failed:
            # 失败不再用暗红：楼层词缀“死寂”本身就是暗红，两个红挤在一起分不清
            tail = "失败"
            tc = Color(0.60, 0.62, 0.70)
            bc = Color(0.44, 0.46, 0.54)
        var target: int = maxi(1, int(b.get("target", 1)))
        var val: int = mini(game.bounty_val, target)
        var reward := "+%d 金币" % int(b.get("gold", 0))
        if int(b.get("soul", 0)) > 0:
            reward += " +%d 魂火" % int(b.get("soul", 0))
        rows.append({
            "main": "悬赏　%s　%d/%d　%s" % [str(b.get("name", "")), val, target, reward],
            "color": bc,
            "tail": tail,
            "tail_color": tc,
            "frac": -1.0 if (game.bounty_done or game.bounty_failed)
                    else float(val) / float(target),
        })

    # v28：签完契约，代价就写在这一层身上；不显示的话玩家只能靠“怎么怪变硬了”猜
    if not game.floor_pacts.is_empty():
        rows.append({
            "main": "契约　%s" % "　".join(game.floor_pacts),
            "color": Color(0.76, 0.70, 0.98),
            "tail": "",
            "tail_color": Color(0.76, 0.70, 0.98),
            "frac": -1.0,
        })

    if rows.is_empty():
        return

    var w := 0.0
    for r in rows:
        var mw: float = font.get_string_size(str(r["main"]),
                HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
        if str(r["tail"]) != "":
            mw += font.get_string_size(str(r["tail"]),
                    HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 12.0
        w = maxf(w, mw)
    var pw: float = w + 34.0
    var ph: float = 21.0 * float(rows.size()) + float(rows.size() - 1)
    draw_rect(Rect2(14, 100, pw, ph), Color(0.03, 0.04, 0.06, 0.72))

    for i in rows.size():
        var r: Dictionary = rows[i]
        var y: float = 100.0 + 21.0 * float(i) + float(i)
        var c: Color = r["color"]
        var txt: String = str(r["main"])
        draw_rect(Rect2(14, y, 3, 21), Color(c.r, c.g, c.b, 0.92))
        draw_string(font, Vector2(24, y + 14), txt,
                HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(c.r, c.g, c.b, 0.95))
        var tail: String = str(r["tail"])
        if tail != "":
            var mw2: float = font.get_string_size(txt,
                    HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
            var tc2: Color = r["tail_color"]
            draw_string(font, Vector2(24 + mw2 + 10, y + 14), tail,
                    HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(tc2.r, tc2.g, tc2.b, 0.95))
        var frac: float = float(r["frac"])
        if frac >= 0.0:
            # 进度亮条：2.6px 才在 11px 字下面看得见（原来 2px 几乎糊成一团）
            draw_rect(Rect2(16, y + 18.0, (pw - 6.0) * clampf(frac, 0.0, 1.0), 2.6),
                    Color(c.r, c.g, c.b, 0.86))
        if i < rows.size() - 1:
            draw_rect(Rect2(18, y + 21.0, pw - 8.0, 1.0), Color(1, 1, 1, 0.05))


func _draw_skill_icon(cx: float, cy: float) -> void:
    var p = game.player
    var r := 26.0
    var ready: bool = p.skill_ready()

    draw_circle(Vector2(cx, cy), r, Color(0.13, 0.15, 0.20))
    draw_arc(Vector2(cx, cy), r, 0.0, TAU, 32, Color(0.35, 0.38, 0.48), 2.0, true)

    if ready:
        var glow := Color(0.55, 0.90, 1.0)
        glow.a = 0.16 + 0.10 * sin(game.fx_time * 4.0)
        draw_circle(Vector2(cx, cy), r + 7.0, glow)

    var ratio: float = p.skill_ratio()
    if ratio > 0.0:
        var c := Color(0.45, 0.85, 1.0) if ready else Color(0.40, 0.55, 0.75)
        draw_arc(Vector2(cx, cy), r - 3.0, -PI * 0.5, -PI * 0.5 + TAU * ratio, 40, c, 5.0, true)

    if ready:
        draw_circle(Vector2(cx, cy), 8.0, Color(0.72, 0.95, 1.0, 0.95))
        draw_circle(Vector2(cx, cy), 4.0, Color(1, 1, 1, 0.95))
    else:
        draw_circle(Vector2(cx, cy), 8.0, Color(0.32, 0.37, 0.47, 0.85))

    var sname: String = str(p.character.get("skill_name", "技能"))
    draw_string(font, Vector2(cx - 330, cy - 2), sname,
            HORIZONTAL_ALIGNMENT_RIGHT, 280, 17, Color(0.92, 0.95, 1.0))
    draw_string(font, Vector2(cx - 330, cy + 18), "右键 / K",
            HORIZONTAL_ALIGNMENT_RIGHT, 280, 12, Color(0.55, 0.58, 0.68))

    if not ready:
        draw_string(font, Vector2(cx - 30, cy + 5), "%.1f" % p.skill_timer,
                HORIZONTAL_ALIGNMENT_CENTER, 60, 14, Color(0.80, 0.85, 0.95))


func _draw_hint() -> void:
    if game.hint == "" or game.state != "playing":
        return
    var c := Color(1.0, 0.96, 0.82)
    c.a = clampf(game.hint_time, 0.0, 1.0)
    draw_string(font, Vector2(0, 582), game.hint,
            HORIZONTAL_ALIGNMENT_CENTER, GameConfig.VIEW_W, 21, c)


func _room_type_name(t: String) -> String:
    match t:
        "start":
            return "入口"
        "treasure":
            return "宝箱房"
        "vault":
            return "隐藏宝库"
        "shop":
            return "商店"
        "elite":
            return "精英房"
        "altar":
            return "祭坛"
        "boss":
            return "首领房"
        "challenge":
            return "挑战房"
        "trap":
            return "陷阱房"
        "rest":
            return "休息房"
        # v23 打磨：v21 加了契约房却漏了这块映射，进契约房顶上一直写着“普通房”
        "pact":
            return "契约房"
    return "普通房"


# ============================================================
#  菜单
# ============================================================

func _draw_menu() -> void:
    # 深色纵向渐变
    var top := Color(0.075, 0.095, 0.140)
    var bottom := Color(0.016, 0.020, 0.030)
    var strips := 48
    for i in strips:
        var t := float(i) / float(strips - 1)
        var c := top.lerp(bottom, t)
        draw_rect(Rect2(0, t * GameConfig.VIEW_H, GameConfig.VIEW_W,
                GameConfig.VIEW_H / float(strips) + 1.0), c)

    # 顶部冷光 + 地面透视网格
    var glow_tex := GameArt.tex("fx_glow")
    if glow_tex != null:
        draw_texture_rect(glow_tex, Rect2(340, -110, 600, 340), false, Color(0.55, 0.66, 0.95, 0.16))
    for i in 9:
        var gy := 520.0 + float(i) * 24.0
        draw_line(Vector2(0, gy), Vector2(GameConfig.VIEW_W, gy),
                Color(0.42, 0.50, 0.68, 0.035 + 0.004 * i), 1.0)
    for i in range(-8, 9):
        var bx := 640.0 + float(i) * 78.0
        draw_line(Vector2(640.0 + float(i) * 10.0, 520.0), Vector2(bx, 720.0),
                Color(0.42, 0.50, 0.68, 0.045), 1.0)

    # 漂浮尘埃
    for i in 26:
        var px: float = fmod(float(i) * 137.0 + game.fx_time * (8.0 + float(i % 5) * 3.0), 1280.0)
        var py: float = 120.0 + fmod(float(i) * 73.0 + sin(game.fx_time * 0.6 + float(i)) * 22.0, 520.0)
        draw_circle(Vector2(px, py), 1.0 + float(i % 3) * 0.5,
                Color(0.72, 0.80, 1.0, 0.10 + 0.06 * sin(game.fx_time + float(i))))

    # 标题
    draw_string(font, Vector2(0, 74), "R O G U E L I K E   D U N G E O N",
            HORIZONTAL_ALIGNMENT_CENTER, GameConfig.VIEW_W, 12, Color(0.52, 0.60, 0.78, 0.85))
    draw_string(font, Vector2(1, 122), "元 气 地 牢", HORIZONTAL_ALIGNMENT_CENTER, GameConfig.VIEW_W,
            58, Color(0, 0, 0, 0.42))
    draw_string(font, Vector2(0, 120), "元 气 地 牢", HORIZONTAL_ALIGNMENT_CENTER, GameConfig.VIEW_W,
            58, Color(1.0, 0.84, 0.42))
    draw_string(font, Vector2(0, 119), "元 气 地 牢", HORIZONTAL_ALIGNMENT_CENTER, GameConfig.VIEW_W,
            58, Color(1.0, 0.93, 0.68, 0.40))

    # 标题下的双线 + 中央菱形
    draw_line(Vector2(392, 138), Vector2(624, 138), Color(1.0, 0.82, 0.40, 0.55), 1.5)
    draw_line(Vector2(656, 138), Vector2(888, 138), Color(1.0, 0.82, 0.40, 0.55), 1.5)
    draw_line(Vector2(430, 143), Vector2(850, 143), Color(1.0, 0.82, 0.40, 0.18), 1.0)
    draw_colored_polygon(PackedVector2Array([
        Vector2(640, 132), Vector2(648, 138), Vector2(640, 144), Vector2(632, 138)
    ]), Color(1.0, 0.86, 0.48))

    draw_string(font, Vector2(0, 168), "三层地牢 · %d 种武器 · 四种职业 · 元素 / 词缀 / 祭坛" % GameData.WEAPONS.size(),
            HORIZONTAL_ALIGNMENT_CENTER, GameConfig.VIEW_W, 16, Color(0.60, 0.66, 0.80))
    var best := "最高纪录　第 %d 层 · %d 击杀　·　共 %d 局" % [game.best_floor, game.best_kills, game.total_runs]
    draw_string(font, Vector2(0, 192), best, HORIZONTAL_ALIGNMENT_CENTER, GameConfig.VIEW_W,
            13, Color(0.44, 0.50, 0.62))

    var rects: Array = game.char_card_rects()
    for i in rects.size():
        var r: Rect2 = rects[i]
        var ch: Dictionary = GameData.CHARACTERS[i]
        var hover: bool = game.hovered_char == i
        _draw_char_card(r, ch, hover, i + 1)

    draw_string(font, Vector2(0, 668), "点击角色卡开始　·　数字键 1 - 4 直接开始",
            HORIZONTAL_ALIGNMENT_CENTER, GameConfig.VIEW_W, 15, Color(0.70, 0.76, 0.90))
    # v24：窗口默认放大到 1600×900，键位说明放右上角一行小字
    # （原本想放底部中间，结果正好压在“魂火祭坛”按钮上，1600×900 截图上露了馅）
    # v25：按钮本身已经写着 U，这里只留两个没别处提示的键
    draw_string(font, Vector2(0, 24), "F11 全屏　·　M 静音",
            HORIZONTAL_ALIGNMENT_RIGHT, GameConfig.VIEW_W - 18.0, 11, Color(0.36, 0.40, 0.50))
    if game.state == "menu":
        _draw_meta_button()


func _draw_meta_button() -> void:
    var r: Rect2 = game.meta_menu_rect()
    var acc := Color(0.66, 0.52, 1.00)
    var hot: bool = game.hovered_perk == -99
    _ui_panel(r, acc, Color(0.072, 0.062, 0.108, 0.98) if not hot else Color(0.098, 0.086, 0.150, 0.99), 8.0)
    var cc := Vector2(r.position.x + 24.0, r.get_center().y)
    draw_circle(cc, 9.5, Color(acc.r, acc.g, acc.b, 0.26))
    draw_circle(cc, 5.0, Color(0.90, 0.82, 1.0))
    draw_circle(cc, 2.0, Color(1.0, 0.96, 1.0))
    draw_string(font, Vector2(r.position.x + 40.0, r.position.y + 21.0), "魂火祭坛",
            HORIZONTAL_ALIGNMENT_LEFT, 110, 14, Color(0.88, 0.84, 1.0))
    draw_string(font, Vector2(r.position.x + 122.0, r.position.y + 21.0),
            "%d 魂火　U" % game.soul, HORIZONTAL_ALIGNMENT_LEFT, 80, 12,
            Color(1.0, 0.86, 0.50))


func _perk_now_text(perk: Dictionary, lv: int) -> String:
    var pid := str(perk["id"])
    var per: float = float(perk["per"])
    if lv <= 0:
        return "未激活"
    match pid:
        "vigor":
            return "起始生命 +%d" % int(per * float(lv))
        "edge":
            return "全武器伤害 +%d%%" % int(per * float(lv) * 100.0)
        "greed":
            return "起始金币 +%d　收益 +%d%%" % [int(per * float(lv)), int(0.05 * float(lv) * 100.0)]
    return ""


func _draw_meta() -> void:
    # 独立底：不叠菜单，避免角色卡文字从面板后面透出来
    var top := Color(0.070, 0.058, 0.098)
    var bottom := Color(0.014, 0.012, 0.022)
    for i in 40:
        var k := float(i) / 39.0
        draw_rect(Rect2(0, k * GameConfig.VIEW_H, GameConfig.VIEW_W,
                GameConfig.VIEW_H / 40.0 + 1.0), top.lerp(bottom, k))
    var gtex := GameArt.tex("fx_glow")
    if gtex != null:
        draw_texture_rect(gtex, Rect2(390, -80, 500, 300), false, Color(0.72, 0.58, 1.0, 0.14))
    for i in 22:
        var px: float = fmod(float(i) * 149.0 + game.fx_time * (7.0 + float(i % 4) * 2.0), 1280.0)
        var py: float = 90.0 + fmod(float(i) * 91.0 + sin(game.fx_time * 0.5 + float(i)) * 18.0, 560.0)
        draw_circle(Vector2(px, py), 1.0 + float(i % 3) * 0.4,
                Color(0.80, 0.72, 1.0, 0.08 + 0.05 * sin(game.fx_time + float(i))))

    var p: Rect2 = game.meta_panel_rect()
    var acc := Color(0.66, 0.52, 1.00)
    _ui_panel(p, acc, Color(0.040, 0.036, 0.062, 0.99), 12.0)
    draw_line(Vector2(p.position.x + 12.0, p.position.y + 2.0),
            Vector2(p.end.x - 12.0, p.position.y + 2.0),
            Color(acc.r, acc.g, acc.b, 0.55), 2.0)

    draw_string(font, Vector2(p.position.x, p.position.y + 54.0), "魂 火 祭 坛",
            HORIZONTAL_ALIGNMENT_CENTER, p.size.x, 38, Color(0, 0, 0, 0.55))
    draw_string(font, Vector2(p.position.x, p.position.y + 52.0), "魂 火 祭 坛",
            HORIZONTAL_ALIGNMENT_CENTER, p.size.x, 38, Color(0.90, 0.84, 1.0))
    draw_string(font, Vector2(p.position.x, p.position.y + 78.0),
            "上一局烧剩下的余烬，换这一局更硬的底子　·　永久生效",
            HORIZONTAL_ALIGNMENT_CENTER, p.size.x, 12, Color(0.56, 0.58, 0.74))

    # 魂火余额
    var br := Rect2(p.end.x - 178.0, p.position.y + 20.0, 150.0, 44.0)
    draw_rect(br, Color(0.090, 0.078, 0.128, 0.95))
    draw_rect(br, Color(1.0, 0.82, 0.42, 0.30), false, 1.0)
    draw_string(font, Vector2(br.position.x, br.position.y + 16.0), "魂火",
            HORIZONTAL_ALIGNMENT_CENTER, br.size.x, 10, Color(0.60, 0.58, 0.76))
    draw_string(font, Vector2(br.position.x, br.position.y + 38.0), "%d" % game.soul,
            HORIZONTAL_ALIGNMENT_CENTER, br.size.x, 21, Color(1.0, 0.86, 0.46))

    var rects: Array = game.meta_card_rects()
    for i in rects.size():
        if i >= GameData.META_PERKS.size():
            break
        _draw_perk_card(rects[i], GameData.META_PERKS[i], i + 1, game.hovered_perk == i)

    # 底部
    draw_string(font, Vector2(p.position.x, p.end.y - 92.0),
            "数字键 1 / 2 / 3 直接购买　·　ESC 返回",
            HORIZONTAL_ALIGNMENT_CENTER, p.size.x, 13, Color(0.58, 0.62, 0.78))
    var cr: Rect2 = game.meta_close_rect()
    _ui_panel(cr, Color(0.50, 0.54, 0.68), Color(0.086, 0.092, 0.120, 0.98), 7.0)
    draw_string(font, Vector2(cr.position.x, cr.position.y + 23.0), "返　回",
            HORIZONTAL_ALIGNMENT_CENTER, cr.size.x, 14, Color(0.82, 0.86, 0.94))


func _draw_perk_card(r: Rect2, perk: Dictionary, idx: int, hover: bool) -> void:
    var acc: Color = perk["color"]
    var pid := str(perk["id"])
    var lv: int = game.perk_level(pid)
    var max_lv: int = int(perk["max"])
    var cost: int = game.perk_next_cost(pid)
    var filled := Color(0.086, 0.082, 0.108, 0.98) if not hover else Color(0.116, 0.108, 0.142, 0.99)
    _ui_panel(r, acc if hover else Color(acc.r * 0.70, acc.g * 0.70, acc.b * 0.70), filled, 9.0)
    draw_line(Vector2(r.position.x + 10.0, r.position.y + 2.0),
            Vector2(r.end.x - 10.0, r.position.y + 2.0),
            Color(acc.r, acc.g, acc.b, 0.80 if hover else 0.50), 2.0)

    draw_string(font, Vector2(r.position.x + 12.0, r.position.y + 20.0), "0%d" % idx,
            HORIZONTAL_ALIGNMENT_LEFT, 40, 10, Color(acc.r, acc.g, acc.b, 0.60))

    # 徽记
    var cx: float = r.get_center().x
    var cy: float = r.position.y + 66.0
    draw_circle(Vector2(cx, cy), 30.0, Color(acc.r, acc.g, acc.b, 0.12))
    draw_arc(Vector2(cx, cy), 30.0, -2.4, 2.4, 18, Color(acc.r, acc.g, acc.b, 0.45), 1.5, true)
    match pid:
        "vigor":
            # 心形
            var pts := PackedVector2Array()
            for j in 24:
                var t := TAU * float(j) / 24.0
                var hx: float = 16.0 * pow(sin(t), 3.0)
                var hy: float = -(13.0 * cos(t) - 5.0 * cos(2.0 * t)
                        - 2.0 * cos(3.0 * t) - cos(4.0 * t))
                pts.append(Vector2(cx + hx * 0.95, cy + hy * 0.95))
            draw_colored_polygon(pts, Color(acc.r, acc.g, acc.b, 0.92))
        "edge":
            # 菱形 + 内刃
            draw_colored_polygon(PackedVector2Array([
                Vector2(cx, cy - 20), Vector2(cx + 15, cy), Vector2(cx, cy + 20), Vector2(cx - 15, cy)
            ]), Color(acc.r, acc.g, acc.b, 0.92))
            draw_colored_polygon(PackedVector2Array([
                Vector2(cx, cy - 12), Vector2(cx + 7, cy), Vector2(cx, cy + 12), Vector2(cx - 7, cy)
            ]), Color(0.16, 0.10, 0.04, 0.85))
        "greed":
            # 金币叠
            for j in 3:
                var oy: float = float(j) * 4.0 - 4.0
                draw_circle(Vector2(cx, cy + oy), 13.0, Color(acc.r, acc.g, acc.b, 0.28))
                draw_arc(Vector2(cx, cy + oy), 13.0, 0.0, TAU, 20, Color(acc.r, acc.g, acc.b, 0.75), 1.4, true)
            draw_string(font, Vector2(cx - 13.0, cy + 8.0), "G", HORIZONTAL_ALIGNMENT_CENTER, 26, 13,
                    Color(1.0, 0.94, 0.70))

    draw_string(font, Vector2(r.position.x, r.position.y + 108.0), str(perk["name"]),
            HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 24, acc)

    # 等级点
    var dot_w := 26.0
    var dx: float = r.get_center().x - (dot_w * float(max_lv) + 8.0 * float(max_lv - 1)) * 0.5
    for j in max_lv:
        var dr := Rect2(dx + float(j) * (dot_w + 8.0), r.position.y + 120.0, dot_w, 8.0)
        if j < lv:
            draw_rect(dr, Color(acc.r, acc.g, acc.b, 0.95))
        else:
            draw_rect(dr, Color(acc.r, acc.g, acc.b, 0.30), false, 1.0)
    draw_string(font, Vector2(r.position.x, r.position.y + 146.0),
            "等级 %d / %d　·　%s" % [lv, max_lv, str(perk["line"])],
            HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 11, Color(0.58, 0.60, 0.74))

    draw_string(font, Vector2(r.position.x + 8.0, r.position.y + 176.0),
            _perk_now_text(perk, lv), HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 16.0, 13,
            Color(0.84, 0.86, 0.94) if lv > 0 else Color(0.46, 0.48, 0.60))

    if cost < 0:
        draw_string(font, Vector2(r.position.x, r.position.y + 204.0), "已・满・级",
                HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 14, Color(1.0, 0.84, 0.42))
    else:
        var can: bool = game.soul >= cost
        var nxt := _perk_now_text(perk, lv + 1)
        draw_string(font, Vector2(r.position.x + 8.0, r.position.y + 198.0),
                "下一级 → %s" % nxt, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 16.0, 11,
                Color(0.62, 0.66, 0.80))
        var br2 := Rect2(r.get_center().x - 76.0, r.position.y + 212.0, 152.0, 34.0)
        _ui_panel(br2, Color(1.0, 0.84, 0.44) if can else Color(0.42, 0.44, 0.52),
                Color(0.110, 0.094, 0.058, 0.98) if can else Color(0.070, 0.072, 0.086, 0.98), 6.0)
        var label := "升　级　%d 魂火" % cost
        if not can:
            label = "还差 %d 魂火" % (cost - game.soul)
        draw_string(font, Vector2(br2.position.x, br2.position.y + 22.0), label,
                HORIZONTAL_ALIGNMENT_CENTER, br2.size.x, 12,
                Color(1.0, 0.88, 0.52) if can else Color(0.72, 0.72, 0.78))


func _draw_char_card(r: Rect2, ch: Dictionary, hover: bool, key_num: int) -> void:
    var accent: Color = ch["color"]
    var fill := Color(0.060, 0.072, 0.100, 0.97)
    if hover:
        fill = Color(0.090, 0.105, 0.142, 0.99)

    if hover:
        var g := accent
        g.a = 0.10
        draw_rect(r.grow(5.0), g)
        draw_rect(r.grow(2.0), Color(accent.r, accent.g, accent.b, 0.18), false, 5.0)

    _ui_panel(r, accent if hover else Color(accent.r * 0.75, accent.g * 0.75, accent.b * 0.75),
            fill, 9.0)
    draw_line(Vector2(r.position.x + 9.0, r.position.y + 2.0),
            Vector2(r.end.x - 9.0, r.position.y + 2.0),
            Color(accent.r, accent.g, accent.b, 0.85 if hover else 0.55), 2.0)
    draw_string(font, Vector2(r.position.x + 12.0, r.position.y + 20.0), "0%d" % key_num,
            HORIZONTAL_ALIGNMENT_LEFT, 40, 10, Color(accent.r, accent.g, accent.b, 0.55))

    # 头像舱
    var cx: float = r.position.x + r.size.x * 0.5
    var cy: float = r.position.y + 76.0
    var bay := Rect2(cx - 58.0, r.position.y + 20.0, 116.0, 112.0)
    draw_rect(bay, Color(0.020, 0.026, 0.040, 0.92))
    draw_rect(bay, Color(accent.r, accent.g, accent.b, 0.20), false, 1.0)
    var g2 := accent
    g2.a = 0.12 if not hover else 0.20
    draw_circle(Vector2(cx, cy), 46.0, g2)
    draw_circle(Vector2(cx, cy), 50.0, Color(accent.r, accent.g, accent.b, 0.10))
    if not GameArt.blit(self, "player_" + str(ch.get("id", "knight")), Vector2(cx, cy), 96.0):
        draw_circle(Vector2(cx, cy), 32.0, accent)
    draw_arc(Vector2(cx, cy), 48.0, -2.4, 2.4, 22, Color(accent.r, accent.g, accent.b, 0.55), 1.5, true)
    draw_arc(Vector2(cx, cy), 48.0, 0.9, 2.1, 14, Color(1, 1, 1, 0.16), 1.0, true)

    draw_string(font, Vector2(r.position.x, r.position.y + 160.0), str(ch["name"]),
            HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 27, accent)
    var tag_w := 150.0
    _ui_chip(Rect2(r.get_center().x - tag_w * 0.5, r.position.y + 171.0, tag_w, 20.0),
            accent, str(ch["tag"]), Color(accent.r, accent.g, accent.b, 0.92), 11)
    var swid := str(ch.get("start_weapon", ""))
    var sw: Dictionary = GameData.WEAPONS.get(swid, {})
    draw_string(font, Vector2(r.position.x, r.position.y + 201.0),
            "初始武器：%s" % str(sw.get("name", "—")),
            HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 12, Color(0.66, 0.72, 0.86))

    # 属性三格
    var stats := [
        ["生命", int(ch["hp"]), Color(0.92, 0.36, 0.38)],
        ["护盾", int(ch["shield"]), Color(0.42, 0.72, 1.0)],
        ["能量", int(ch["energy"]), Color(0.66, 0.56, 1.0)],
    ]
    var sx: float = r.position.x + 16.0
    for s in stats:
        var col: Color = s[2]
        draw_string(font, Vector2(sx, r.position.y + 228.0), str(s[0]),
                HORIZONTAL_ALIGNMENT_LEFT, 46, 10, Color(0.50, 0.55, 0.66))
        draw_string(font, Vector2(sx, r.position.y + 244.0), str(s[1]),
                HORIZONTAL_ALIGNMENT_LEFT, 46, 15, col)
        draw_rect(Rect2(sx, r.position.y + 248.0, 52.0, 2.0), Color(col.r, col.g, col.b, 0.18))
        sx += 76.0
    draw_string(font, Vector2(r.position.x, r.position.y + 272.0),
            "移速 %d　暴击 %d%%　体力 %d" % [int(ch["speed"]), int(float(ch.get("crit", 0.05)) * 100.0),
            int(ch.get("stamina", 100.0))],
            HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 11, Color(0.54, 0.60, 0.72))

    draw_line(Vector2(r.position.x + 18, r.position.y + 286.0),
            Vector2(r.end.x - 18.0, r.position.y + 286.0),
            Color(1, 1, 1, 0.10), 1.0)

    draw_string(font, Vector2(r.position.x, r.position.y + 310.0), str(ch["skill_name"]),
            HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 17, Color(1.0, 0.91, 0.62))
    var desc := _wrap(str(ch["skill_desc"]), 16)
    for i in desc.size():
        draw_string(font, Vector2(r.position.x + 8, r.position.y + 334.0 + i * 18.0), desc[i],
                HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 16.0, 12, Color(0.70, 0.74, 0.86))

    draw_string(font, Vector2(r.position.x, r.position.y + r.size.y - 34.0), str(ch.get("perk_desc", "")),
            HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 11,
            Color(accent.r, accent.g, accent.b, 0.78))
    draw_string(font, Vector2(r.position.x, r.position.y + r.size.y - 12.0), "[ %d ]" % key_num,
            HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 13, Color(0.48, 0.54, 0.66))


func _wrap(text: String, per_line: int) -> Array:
    var out: Array = []
    var i := 0
    while i < text.length():
        out.append(text.substr(i, per_line))
        i += per_line
    return out


# ============================================================
#  强化三选一
# ============================================================

func _draw_upgrade() -> void:
    draw_rect(Rect2(0, 0, GameConfig.VIEW_W, GameConfig.VIEW_H), Color(0, 0, 0, 0.74))
    var glow_tex := GameArt.tex("fx_glow")
    if glow_tex != null:
        draw_texture_rect(glow_tex, Rect2(340, -40, 600, 300), false, Color(1.0, 0.78, 0.40, 0.12))

    draw_string(font, Vector2(2, 132), "选 择 一 项 强 化", HORIZONTAL_ALIGNMENT_CENTER,
            GameConfig.VIEW_W, 38, Color(0, 0, 0, 0.55))
    draw_string(font, Vector2(0, 130), "选 择 一 项 强 化", HORIZONTAL_ALIGNMENT_CENTER,
            GameConfig.VIEW_W, 38, Color(1.0, 0.86, 0.50))
    draw_line(Vector2(470, 148), Vector2(810, 148), Color(1.0, 0.82, 0.42, 0.40), 1.2)
    draw_string(font, Vector2(0, 174), "击杀 %d　·　点击卡片，或按 1 / 2 / 3" % game.kills,
            HORIZONTAL_ALIGNMENT_CENTER, GameConfig.VIEW_W, 16, Color(0.68, 0.74, 0.88))

    var rects: Array = game.card_rects()
    for i in rects.size():
        if i >= game.upgrade_options.size():
            break
        var r: Rect2 = rects[i]
        var up: Dictionary = game.upgrade_options[i]
        var hover: bool = game.hovered_card == i
        var gold := Color(0.94, 0.76, 0.38)
        if hover:
            draw_rect(r.grow(5.0), Color(1.0, 0.80, 0.38, 0.10))
            draw_rect(r.grow(2.0), Color(1.0, 0.84, 0.46, 0.22), false, 5.0)
        _ui_panel(r, gold if hover else Color(0.55, 0.50, 0.38),
                Color(0.070, 0.080, 0.105, 0.98) if hover else Color(0.052, 0.060, 0.082, 0.96), 9.0)
        draw_line(Vector2(r.position.x + 9.0, r.position.y + 2.0),
                Vector2(r.end.x - 9.0, r.position.y + 2.0),
                Color(1.0, 0.84, 0.42, 0.85 if hover else 0.45), 2.0)

        # 编号符文圈
        var cc := Vector2(r.get_center().x, r.position.y + 62.0)
        draw_circle(cc, 25.0, Color(0.12, 0.11, 0.08, 0.85))
        draw_arc(cc, 25.0, 0.0, TAU, 28, Color(1.0, 0.82, 0.44, 0.55), 1.5, true)
        draw_arc(cc, 19.0, -1.0, 3.4, 20, Color(1.0, 0.82, 0.44, 0.22), 1.0, true)
        draw_string(font, Vector2(r.position.x, r.position.y + 69.0), "%d" % (i + 1),
                HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 24, Color(1.0, 0.90, 0.62))
        draw_string(font, Vector2(r.position.x, r.position.y + 30.0), "强化",
                HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 10, Color(0.55, 0.52, 0.42))

        draw_string(font, Vector2(r.position.x, r.position.y + 116.0), str(up["name"]),
                HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 27, Color(1.0, 0.90, 0.60))
        draw_line(Vector2(r.position.x + 34.0, r.position.y + 132.0),
                Vector2(r.end.x - 34.0, r.position.y + 132.0), Color(1.0, 0.84, 0.46, 0.18), 1.0)

        var desc := _wrap(str(up["desc"]), 14)
        for j in desc.size():
            draw_string(font, Vector2(r.position.x + 10, r.position.y + 164.0 + j * 24.0), desc[j],
                    HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 20.0, 15, Color(0.78, 0.83, 0.94))

        var tag_id := str(up.get("tag", "special"))
        var tag_col: Color = GameData.tag_color(tag_id)
        var tag_name: String = GameData.tag_name(tag_id)
        _ui_chip(Rect2(r.get_center().x - 52.0, r.position.y + 202.0, 104.0, 20.0),
                tag_col, tag_name, Color(tag_col.r, tag_col.g, tag_col.b, 0.95), 11)

        # 卡片下半部的装饰刻线，避免大块空白
        var sig := Vector2(r.get_center().x, r.position.y + r.size.y - 96.0)
        draw_circle(sig, 40.0, Color(1.0, 0.82, 0.44, 0.022))
        draw_arc(sig, 40.0, 0.0, TAU, 36, Color(1.0, 0.82, 0.44, 0.07), 1.0, true)
        draw_arc(sig, 27.0, -0.8, 3.6, 28, Color(1.0, 0.82, 0.44, 0.05), 1.0, true)
        for k in 4:
            var aa := TAU * float(k) / 4.0 + PI * 0.25
            draw_circle(sig + Vector2(cos(aa), sin(aa)) * 40.0, 1.6, Color(1.0, 0.84, 0.46, 0.14))
        var oy: float = r.position.y + r.size.y - 58.0
        var oc := Vector2(r.get_center().x, oy)
        draw_line(Vector2(oc.x - 92.0, oy), Vector2(oc.x - 12.0, oy), Color(1.0, 0.82, 0.44, 0.18), 1.0)
        draw_line(Vector2(oc.x + 12.0, oy), Vector2(oc.x + 92.0, oy), Color(1.0, 0.82, 0.44, 0.18), 1.0)
        draw_colored_polygon(PackedVector2Array([
            oc + Vector2(0, -4), oc + Vector2(4, 0), oc + Vector2(0, 4), oc + Vector2(-4, 0)
        ]), Color(1.0, 0.84, 0.46, 0.45))
        for k in 3:
            var dx := float(k - 1) * 22.0
            draw_circle(oc + Vector2(dx, 18.0), 2.0, Color(1.0, 0.82, 0.44, 0.28))

        draw_string(font, Vector2(r.position.x, r.position.y + r.size.y - 20.0), "点击 / %d" % (i + 1),
                HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 11,
                Color(0.72, 0.62, 0.40, 0.85 if hover else 0.55))


func _draw_pause() -> void:
    draw_rect(Rect2(0, 0, GameConfig.VIEW_W, GameConfig.VIEW_H), Color(0, 0, 0, 0.70))
    # v25：面板加高 26px，底部那行从氛围句换成“这局打到哪了”，暂停时不用靠猜
    # v26：再加两行本层词缀 / 本层悬赏——左上那张卡被遮罩压着，暂停时看不到
    var panel := Rect2(430, 226, 420, 368)
    _ui_panel(panel, Color(0.62, 0.58, 0.42), Color(0.045, 0.055, 0.075, 0.98), 10.0)
    draw_line(Vector2(panel.position.x + 10.0, panel.position.y + 2.0),
            Vector2(panel.end.x - 10.0, panel.position.y + 2.0), Color(1.0, 0.84, 0.46, 0.55), 2.0)

    draw_string(font, Vector2(panel.position.x, panel.position.y + 78.0), "暂 停",
            HORIZONTAL_ALIGNMENT_CENTER, panel.size.x, 40, Color(0.96, 0.96, 1.0))
    draw_line(Vector2(panel.position.x + 90.0, panel.position.y + 96.0),
            Vector2(panel.end.x - 90.0, panel.position.y + 96.0), Color(1, 1, 1, 0.12), 1.0)

    var rows := [["ESC", "继续游戏", Color(0.82, 0.88, 1.0)],
                 ["R", "返回标题（放弃本局）", Color(0.92, 0.68, 0.66)]]
    var ry := panel.position.y + 124.0
    for row in rows:
        var key := Rect2(panel.position.x + 108.0, ry, 46.0, 24.0)
        draw_rect(key, Color(0.12, 0.13, 0.17))
        draw_rect(key, Color(0.44, 0.46, 0.56, 0.75), false, 1.0)
        draw_string(font, Vector2(key.position.x, key.position.y + 17.0), str(row[0]),
                HORIZONTAL_ALIGNMENT_CENTER, key.size.x, 12, Color(0.90, 0.92, 1.0))
        draw_string(font, Vector2(key.end.x + 14.0, key.position.y + 18.0), str(row[1]),
                HORIZONTAL_ALIGNMENT_LEFT, -1, 16, row[2])
        ry += 44.0

    draw_line(Vector2(panel.position.x + 40.0, panel.position.y + 220.0),
            Vector2(panel.end.x - 40.0, panel.position.y + 220.0), Color(1, 1, 1, 0.10), 1.0)

    # 本层词缀与本层悬赏：这两条只在 HUD 左上角有，暂停时被遮罩压住
    var pmod_name := str(game.floor_mod.get("name", "—"))
    var pmod_desc := str(game.floor_mod.get("desc", ""))
    var pmod_col: Color = game.floor_mod.get("color", Color(0.62, 0.72, 0.92))
    draw_string(font, Vector2(panel.position.x, panel.position.y + 244.0),
            "本层　%s　%s" % [pmod_name, pmod_desc],
            HORIZONTAL_ALIGNMENT_CENTER, panel.size.x, 11,
            Color(pmod_col.r, pmod_col.g, pmod_col.b, 0.88))

    var pbtxt := "悬赏　—"
    var pbcol := Color(0.56, 0.60, 0.72)
    if not game.bounty.is_empty():
        var pb: Dictionary = game.bounty
        var ptgt: int = maxi(1, int(pb.get("target", 1)))
        pbtxt = "悬赏　%s　%d/%d" % [str(pb.get("name", "")),
                mini(game.bounty_val, ptgt), ptgt]
        pbcol = pb.get("color", pbcol)
        if game.bounty_done:
            pbtxt += "　已完成"
            pbcol = Color(0.55, 0.95, 0.62)
        elif game.bounty_failed:
            pbtxt += "　失败"
            pbcol = Color(0.60, 0.62, 0.70)
    draw_string(font, Vector2(panel.position.x, panel.position.y + 262.0), pbtxt,
            HORIZONTAL_ALIGNMENT_CENTER, panel.size.x, 11, pbcol)

    draw_line(Vector2(panel.position.x + 40.0, panel.position.y + 300.0),
            Vector2(panel.end.x - 40.0, panel.position.y + 300.0), Color(1, 1, 1, 0.10), 1.0)

    # v29：状态卡第三行的契约，在暂停页也要对得上，不然签完只能回游戏里看
    var ppact := "契约　未签"
    var ppcol := Color(0.50, 0.54, 0.64)
    if not game.floor_pacts.is_empty():
        ppact = "契约　%s" % "　".join(game.floor_pacts)
        ppcol = Color(0.76, 0.70, 0.98)
    draw_string(font, Vector2(panel.position.x, panel.position.y + 280.0), ppact,
            HORIZONTAL_ALIGNMENT_CENTER, panel.size.x, 11, ppcol)

    var pstat := "第 %d 层　·　击杀 %d　·　金币 %d　·　魂火 约 +%d" % [
            game.floor_index, game.kills, game.gold,
            GameData.soul_reward(game.kills, game.floor_index, str(game.run_grade()["grade"]))]
    draw_string(font, Vector2(panel.position.x, panel.position.y + 324.0), pstat,
            HORIZONTAL_ALIGNMENT_CENTER, panel.size.x, 12, Color(0.70, 0.74, 0.86))
    draw_string(font, Vector2(panel.position.x, panel.position.y + 344.0), "深渊会等你准备好",
            HORIZONTAL_ALIGNMENT_CENTER, panel.size.x, 10, Color(0.42, 0.44, 0.52))


func _draw_result() -> void:
    draw_rect(Rect2(0, 0, GameConfig.VIEW_W, GameConfig.VIEW_H), Color(0, 0, 0, 0.82))
    var win: bool = game.state == "win"
    var accent: Color = Color(0.52, 0.92, 0.64) if win else Color(0.96, 0.42, 0.42)
    var panel := Rect2(330, 120, 620, 520)
    _ui_panel(panel, accent, Color(0.042, 0.052, 0.072, 0.98), 12.0)
    draw_line(Vector2(panel.position.x + 12.0, panel.position.y + 2.0),
            Vector2(panel.end.x - 12.0, panel.position.y + 2.0),
            Color(accent.r, accent.g, accent.b, 0.55), 2.0)

    var title := "通 关" if win else "你 死 了"
    draw_string(font, Vector2(panel.position.x + 2.0, panel.position.y + 96.0), title,
            HORIZONTAL_ALIGNMENT_CENTER, panel.size.x, 52, Color(0, 0, 0, 0.55))
    draw_string(font, Vector2(panel.position.x, panel.position.y + 94.0), title,
            HORIZONTAL_ALIGNMENT_CENTER, panel.size.x, 52, accent)
    draw_string(font, Vector2(panel.position.x, panel.position.y + 118.0),
            "本次探索结束" if not win else "你走到了地牢的尽头",
            HORIZONTAL_ALIGNMENT_CENTER, panel.size.x, 12, Color(0.56, 0.62, 0.74))

    var t := int(game.run_time)
    var stats := [
        ["抵达", "%d 层" % game.floor_index, Color(0.72, 0.84, 1.0)],
        ["击杀", "%d" % game.kills, Color(0.96, 0.76, 0.44)],
        ["用时", "%d:%02d" % [t / 60, t % 60], Color(0.78, 0.82, 0.92)],
    ]
    var sw := 160.0
    var sx := panel.get_center().x - sw * 1.5 - 8.0
    for s in stats:
        var scol: Color = s[2]
        var sr := Rect2(sx, panel.position.y + 146.0, sw, 82.0)
        draw_rect(sr, Color(0.075, 0.085, 0.112, 0.92))
        draw_rect(sr, Color(scol.r, scol.g, scol.b, 0.26), false, 1.0)
        draw_string(font, Vector2(sr.position.x, sr.position.y + 24.0), str(s[0]),
                HORIZONTAL_ALIGNMENT_CENTER, sr.size.x, 11, Color(0.54, 0.60, 0.72))
        draw_string(font, Vector2(sr.position.x, sr.position.y + 58.0), str(s[1]),
                HORIZONTAL_ALIGNMENT_CENTER, sr.size.x, 25, s[2])
        sx += sw + 12.0

    draw_line(Vector2(panel.position.x + 60.0, panel.position.y + 258.0),
            Vector2(panel.end.x - 60.0, panel.position.y + 258.0), Color(1, 1, 1, 0.10), 1.0)
    draw_string(font, Vector2(panel.position.x, panel.position.y + 288.0),
            "最高纪录　第 %d 层 · %d 击杀" % [game.best_floor, game.best_kills],
            HORIZONTAL_ALIGNMENT_CENTER, panel.size.x, 13, Color(0.58, 0.62, 0.74))
    draw_string(font, Vector2(panel.position.x, panel.position.y + 322.0),
            "金币 %d" % game.gold, HORIZONTAL_ALIGNMENT_CENTER, panel.size.x, 15,
            GameConfig.C_GOLD)

    # v14：本局评级。给一局一个收束，而不是只有“你死了”
    var grade: Dictionary = game.run_grade()
    var gc: Color = game.grade_color(str(grade["grade"]))
    draw_string(font, Vector2(panel.position.x, panel.position.y + 352.0),
            "评级 %s" % str(grade["grade"]),
            HORIZONTAL_ALIGNMENT_CENTER, panel.size.x, 26, gc)
    draw_string(font, Vector2(panel.position.x, panel.position.y + 374.0),
            "最高连杀 %d　·　元素反应 %d　·　清房 %d　·　输出 %d" % [
                game.best_combo, game.reactions, game.rooms_cleared, int(game.damage_dealt)],
            HORIZONTAL_ALIGNMENT_CENTER, panel.size.x, 11, Color(0.60, 0.66, 0.78))

    # v18：本局魂火结算
    if game.last_soul_gain > 0:
        draw_string(font, Vector2(panel.position.x, panel.position.y + 396.0),
                "魂火 +%d　·　共 %d" % [game.last_soul_gain, game.soul],
                HORIZONTAL_ALIGNMENT_CENTER, panel.size.x, 14, Color(0.80, 0.70, 1.0))

    # v20：悬赏战果
    if game.bounty_count > 0:
        var btxt := "悬赏完成 %d 条　+%d 魂火" % [game.bounty_count, game.bounty_soul]
        if game.bounty_soul <= 0:
            btxt = "悬赏完成 %d 条" % game.bounty_count
        draw_string(font, Vector2(panel.position.x, panel.position.y + 418.0), btxt,
                HORIZONTAL_ALIGNMENT_CENTER, panel.size.x, 13, Color(0.62, 0.90, 0.74))

    # v27：这局签过什么契约、走过哪些词缀，结算时一并回看
    var pact_txt := "契约　未签"
    var pact_col := Color(0.50, 0.54, 0.64)
    if not game.run_pacts.is_empty():
        var parts: Array = []
        for k in ["血", "铁", "风"]:
            var n := 0
            for x in game.run_pacts:
                if str(x) == k:
                    n += 1
            if n == 1:
                parts.append(k)
            elif n > 1:
                parts.append("%s×%d" % [k, n])
        pact_txt = "契约　%s" % "　".join(parts)
        pact_col = Color(0.90, 0.60, 0.64)
    draw_string(font, Vector2(panel.position.x, panel.position.y + 442.0), pact_txt,
            HORIZONTAL_ALIGNMENT_CENTER, panel.size.x, 12, pact_col)

    if not game.run_mods.is_empty():
        var mlist: Array = game.run_mods
        var mmore := false
        if mlist.size() > 5:
            mlist = mlist.slice(mlist.size() - 5)
            mmore = true
        var mpre := "…　" if mmore else ""
        var mods_txt := "本局词缀　%s%s" % [mpre, "　/　".join(mlist)]
        draw_string(font, Vector2(panel.position.x, panel.position.y + 464.0), mods_txt,
                HORIZONTAL_ALIGNMENT_CENTER, panel.size.x, 11, Color(0.62, 0.72, 0.86))

    if win:
        draw_string(font, Vector2(panel.position.x, panel.position.y + 488.0), "按 N 继续深入 · 无尽深层",
                HORIZONTAL_ALIGNMENT_CENTER, panel.size.x, 15, Color(0.95, 0.80, 0.42))
    draw_string(font, Vector2(panel.position.x, panel.position.y + 512.0), "按 R 用同一角色再来一局 · ESC 返回标题",
            HORIZONTAL_ALIGNMENT_CENTER, panel.size.x, 13, Color(0.70, 0.76, 0.88))


func _draw_fade() -> void:
    if game.white_flash > 0.001:
        draw_rect(Rect2(0, 0, GameConfig.VIEW_W, GameConfig.VIEW_H),
                Color(1, 1, 1, game.white_flash * 0.55))
    if game.fade <= 0.001:
        return
    draw_rect(Rect2(0, 0, GameConfig.VIEW_W, GameConfig.VIEW_H), Color(0, 0, 0, game.fade))


## TAB 属性面板：让“我在变强”看得见（v7 补元素、狂热、破盾）
func _draw_stats() -> void:
    var p = game.player
    var r := Rect2(600, 92, 440, 508)
    _ui_panel(r, Color(0.58, 0.64, 0.82), Color(0.040, 0.050, 0.070, 0.97), 10.0)
    draw_rect(Rect2(r.position.x + 10.0, r.position.y + 2.0, r.size.x - 20.0, 50.0),
            Color(0.075, 0.085, 0.115, 0.92))
    draw_line(Vector2(r.position.x + 10.0, r.position.y + 52.0),
            Vector2(r.end.x - 10.0, r.position.y + 52.0), Color(0.58, 0.64, 0.82, 0.30), 1.0)
    draw_string(font, Vector2(r.position.x + 18, r.position.y + 36), "属　性",
            HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(0.95, 0.92, 0.72))
    draw_string(font, Vector2(r.position.x + 112, r.position.y + 36), "TAB 关闭",
            HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.55, 0.58, 0.70))
    draw_line(Vector2(r.position.x + 240.0, r.position.y + 66.0),
            Vector2(r.position.x + 240.0, r.end.y - 22.0), Color(1, 1, 1, 0.08), 1.0)

    var frenzy := "—"
    if p.frenzy_t > 0.0:
        frenzy = "%d 档 %.1fs" % [p.frenzy_level, p.frenzy_t]
    var rows := [
        ["生命", "%d / %d" % [int(p.hp), int(p.max_hp)]],
        ["护盾", "%d / %d" % [int(p.shield), int(p.max_shield)]],
        ["能量", "%d / %d" % [int(p.energy), int(p.max_energy)]],
        ["体力", "%d / %d" % [int(p.stamina), int(p.max_stamina)]],
        ["伤害", "×%.2f" % p.dmg_mult],
        ["射速", "×%.2f" % p.rate_mult],
        ["暴击", "%d%% · %.1f 倍" % [int(p.crit_chance * 100.0), p.crit_mult]],
        ["移速", "×%.2f" % p.move_mult],
        ["减伤", "%d%%" % int(p.armor * 100.0)],
        ["额外穿透", "%d" % p.pierce_bonus],
        ["击杀回血", "%.0f" % p.lifesteal],
        ["技能冷却", "×%.2f" % p.skill_cd_mult],
        ["燃烧", "×%.2f" % p.burn_mult],
        ["冰冻", "×%.2f · 易伤 +%d%%" % [p.freeze_mult, int(p.ice_vuln * 100.0)]],
        ["中毒", "×%.2f · 至多 %d 层" % [p.poison_mult, p.poison_max]],
        ["感电", "连锁 +%d · ×%.2f" % [p.shock_chain, p.shock_dmg_mult]],
        ["破盾冲击", "×%.2f / 范围 ×%.2f" % [p.burst_mult, p.burst_radius_mult]],
        ["狂热", frenzy],
    ]
    var y := r.position.y + 70.0
    for row in rows:
        draw_string(font, Vector2(r.position.x + 18, y), str(row[0]),
                HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.62, 0.66, 0.78))
        draw_string(font, Vector2(r.position.x + 108, y), str(row[1]),
                HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.94, 0.96, 1.0))
        y += 23.0

    var tx := r.position.x + 246.0
    var ty := r.position.y + 70.0
    draw_string(font, Vector2(tx, ty), "流派（满 3 共鸣）",
            HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.62, 0.66, 0.78))
    ty += 26.0
    for tag in ["attack", "survive", "mobility", "special"]:
        var c: int = int(p.tag_counts.get(tag, 0))
        var lv: int = int(p.set_level.get(tag, 0))
        var col: Color = GameData.tag_color(tag)
        draw_string(font, Vector2(tx, ty), "%s  %d/3" % [GameData.tag_name(tag), c % 3],
                HORIZONTAL_ALIGNMENT_LEFT, -1, 14, col)
        if lv > 0:
            draw_string(font, Vector2(tx + 88, ty), "共鸣×%d" % lv,
                    HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(col.r, col.g, col.b, 0.72))
        ty += 24.0

    # 当前武器拆解：元素、暴击加成、理论 DPS
    ty += 8.0
    draw_line(Vector2(tx, ty - 12.0), Vector2(r.end.x - 16.0, ty - 12.0), Color(1, 1, 1, 0.10), 1.0)
    var wid: String = str(p.weapons[p.slot])
    var w: Dictionary = GameData.WEAPONS.get(wid, {})
    draw_string(font, Vector2(tx, ty), str(w.get("name", "?")), HORIZONTAL_ALIGNMENT_LEFT, -1, 15,
            GameData.rarity_color(p.weapon_rarity()))
    ty += 22.0
    var el := str(w.get("element", ""))
    var el_txt := "无"
    var el_col := Color(0.72, 0.76, 0.88)
    if el != "":
        el_txt = GameArt.element_name(el)
        el_col = GameArt.element_color(el)
    draw_string(font, Vector2(tx, ty), "元素　%s" % el_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, el_col)
    ty += 20.0
    var cb := float(w.get("crit_bonus", 0.0))
    draw_string(font, Vector2(tx, ty), "暴击　+%d%%　DPS %d" % [int(cb * 100.0), int(GameData.weapon_dps(wid))],
            HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.82, 0.86, 0.96))
    ty += 20.0
    if bool(w.get("blast", 0.0)):
        draw_string(font, Vector2(tx, ty), "爆心　半径 %d" % int(w.get("blast", 0.0)),
                HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 0.70, 0.45))
        ty += 20.0
    if int(w.get("chain", 0)) > 0:
        draw_string(font, Vector2(tx, ty), "连锁　%d 跳" % int(w.get("chain", 0)),
                HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.70, 0.90, 1.0))


func _draw_boss_bar(boss) -> void:
    # 画在房间内侧顶端，避开左上角的血条和右上角的小地图
    var w := 780.0
    var x := (GameConfig.VIEW_W - w) * 0.5
    var y := 104.0
    var r: float = clampf(float(boss.hp) / maxf(1.0, float(boss.max_hp)), 0.0, 1.0)

    draw_rect(Rect2(x - 12.0, y - 10.0, w + 24.0, 34.0), Color(0, 0, 0, 0.34))
    draw_rect(Rect2(x - 4.0, y - 4.0, w + 8.0, 20.0), Color(0, 0, 0, 0.42))
    draw_rect(Rect2(x, y, w, 12.0), Color(0.16, 0.10, 0.13))
    draw_rect(Rect2(x, y, w * r, 12.0), Color(0.92, 0.26, 0.33))
    draw_rect(Rect2(x, y, w * r, 3.0), Color(1.0, 0.52, 0.48, 0.75))

    for t in [0.33, 0.66]:
        var tx: float = x + w * float(t)
        draw_line(Vector2(tx, y), Vector2(tx, y + 12.0), Color(0, 0, 0, 0.5), 2.0)
    draw_rect(Rect2(x, y, w, 12.0), Color(0.98, 0.86, 0.60, 0.45), false, 1.5)

    var phase := int(boss.phase)
    for ph in range(1, phase + 1):
        var px: float = x + 18.0 + float(ph - 1) * 18.0
        draw_colored_polygon(PackedVector2Array([
            Vector2(px, y + 22.0), Vector2(px + 6.0, y + 27.0),
            Vector2(px, y + 32.0), Vector2(px - 6.0, y + 27.0)
        ]), Color(1.0, 0.72, 0.38, 0.95))

    draw_string(font, Vector2(x, y + 30.0), "%s　·　第 %d 阶段" % [str(boss.boss_name), phase],
            HORIZONTAL_ALIGNMENT_CENTER, w, 14, Color(1.0, 0.84, 0.55))
