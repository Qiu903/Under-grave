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


func _draw_bars() -> void:
    var p = game.player
    var x := 92.0
    var y := 10.0
    var w := 276.0

    # 角色头像：用贴图，缺图就用职业色方块
    var art_id: String = str(p.art_id)
    var pcol: Color = p.character.get("color", Color.WHITE)
    var panel := Rect2(30.0, 8.0, 52.0, 52.0)
    draw_rect(panel, Color(0.06, 0.07, 0.10, 0.92))
    draw_rect(panel, pcol, false, 1.5)
    if not GameArt.blit(self, art_id, panel.get_center(), 48.0):
        draw_circle(panel.get_center(), 18.0, pcol)

    # 生命
    draw_rect(Rect2(x - 2, y - 2, w + 4, 20), Color(0, 0, 0, 0.55))
    var hp_ratio: float = clampf(p.hp / p.max_hp, 0.0, 1.0)
    draw_rect(Rect2(x, y, w * hp_ratio, 16), Color(0.90, 0.26, 0.32))
    draw_rect(Rect2(x, y, w, 16), Color(1, 1, 1, 0.12), false, 1.0)

    # 护盾
    draw_rect(Rect2(x - 2, y + 19, w + 4, 11), Color(0, 0, 0, 0.55))
    var sh_ratio: float = clampf(p.shield / maxf(1.0, p.max_shield), 0.0, 1.0)
    draw_rect(Rect2(x, y + 21, w * sh_ratio, 7), GameConfig.C_SHIELD)

    # 能量
    draw_rect(Rect2(x - 2, y + 31, w + 4, 10), Color(0, 0, 0, 0.55))
    var en_ratio: float = clampf(p.energy / maxf(1.0, p.max_energy), 0.0, 1.0)
    draw_rect(Rect2(x, y + 33, w * en_ratio, 6), GameConfig.C_ENERGY)

    draw_string(font, Vector2(x + w + 10, y + 14), "%d / %d" % [ceili(p.hp), int(p.max_hp)],
            HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.94, 0.95, 1.0))

    # 血条旁边直接写清“这个角色会什么、现在吃到什么加成”，不用开 TAB 猜
    var skill_txt := "技能 %s（右键/K）" % str(p.character.get("skill_name", "?"))
    draw_string(font, Vector2(x + 1.0, y + 55.0), skill_txt,
            HORIZONTAL_ALIGNMENT_LEFT, 420, 13, Color(0.0, 0.0, 0.0, 0.75))
    draw_string(font, Vector2(x, y + 54), skill_txt,
            HORIZONTAL_ALIGNMENT_LEFT, 420, 13, Color(0.98, 0.88, 0.58))
    var perk_txt := str(p.character.get("perk_desc", ""))
    var stat_txt := "伤害 ×%.2f　射速 ×%.2f　移速 ×%.2f" % [p.dmg_mult, p.rate_mult * (1.0 + 0.10 * float(p.frenzy_level)) if p.frenzy_t > 0.0 else p.rate_mult, p.move_mult]
    var line2 := stat_txt
    if perk_txt != "":
        line2 = "%s　·　%s" % [perk_txt, stat_txt]
    draw_string(font, Vector2(x + 1.0, y + 73.0), line2,
            HORIZONTAL_ALIGNMENT_LEFT, 560, 12, Color(0.0, 0.0, 0.0, 0.75))
    draw_string(font, Vector2(x, y + 72), line2,
            HORIZONTAL_ALIGNMENT_LEFT, 560, 12, Color(0.72, 0.78, 0.92))


func _draw_top() -> void:
    var p = game.player
    var type_name := _room_type_name(str(game.dungeon.rooms[game.current_cell]["type"]))
    var head := "第 %d / %d 层" % [game.floor_index, game.total_floors]
    if game.floor_index > game.total_floors:
        head = "深层 %d" % game.floor_index
    draw_string(font, Vector2(0, 34), "%s　·　%s" % [head, type_name],
            HORIZONTAL_ALIGNMENT_CENTER, GameConfig.VIEW_W, 19, Color(0.88, 0.92, 1.0))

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


func _draw_bottom() -> void:
    var p = game.player

    # 双武器槽：当前槽亮、备用槽暗，Q 切换
    for i in p.weapons.size():
        var active: bool = (i == p.slot)
        var x := 34.0 + float(i) * 286.0
        var wid := str(p.weapons[i])
        var w: Dictionary = GameData.WEAPONS.get(wid, {})
        var rar_id := str(w.get("rarity", "common"))
        var rc: Color = GameData.rarity_color(rar_id)
        var rar: String = str(GameData.RARITY_NAME.get(rar_id, ""))

        if active:
            draw_rect(Rect2(x - 12.0, 628.0, 272.0, 56.0), Color(1, 1, 1, 0.055))
            draw_rect(Rect2(x - 12.0, 628.0, 4.0, 56.0), rc)

        var col: Color = rc if active else Color(rc.r * 0.52, rc.g * 0.52, rc.b * 0.52, 0.85)
        draw_string(font, Vector2(x, 656), str(w.get("name", "?")), HORIZONTAL_ALIGNMENT_LEFT, -1, 21, col)
        draw_string(font, Vector2(x, 676), rar, HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
                Color(col.r, col.g, col.b, 0.7))

        # 数值条：一眼看出这把枪的期望输出和元素
        var dps := int(GameData.weapon_dps(wid))
        draw_string(font, Vector2(x + 150.0, 652.0), "DPS %d" % dps,
                HORIZONTAL_ALIGNMENT_RIGHT, 112.0, 14,
                Color(0.86, 0.90, 1.0, 0.9 if active else 0.45))
        var el := str(w.get("element", ""))
        if el != "":
            var ec := GameArt.element_color(el)
            draw_string(font, Vector2(x + 150.0, 674.0), GameArt.element_name(el),
                    HORIZONTAL_ALIGNMENT_RIGHT, 112.0, 12,
                    Color(ec.r, ec.g, ec.b, 0.92 if active else 0.45))

    # 金币
    draw_string(font, Vector2(640, 654), "金币 %d" % game.gold, HORIZONTAL_ALIGNMENT_LEFT, -1, 20,
            GameConfig.C_GOLD)

    # 技能图标
    _draw_skill_icon(1148.0, 672.0)

    draw_string(font, Vector2(34, 708), "WASD 移动 · 鼠标瞄准 · 左键/J 射击 · 右键/K 技能 · 空格 冲刺 · Q 换枪 · E 交互 · ESC 暂停",
            HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.50, 0.54, 0.64))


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
            return "宝库"
        "shop":
            return "商店"
        "elite":
            return "精英房"
        "altar":
            return "祭坛"
        "boss":
            return "首领房"
    return "普通房"


# ============================================================
#  菜单
# ============================================================

func _draw_menu() -> void:
    # 竖向渐变底，比纯色更有空间感
    var top := Color(0.070, 0.090, 0.135)
    var bottom := Color(0.022, 0.026, 0.038)
    var strips := 48
    for i in strips:
        var t := float(i) / float(strips - 1)
        var c := top.lerp(bottom, t)
        draw_rect(Rect2(0, t * GameConfig.VIEW_H, GameConfig.VIEW_W, GameConfig.VIEW_H / float(strips) + 1.0), c)

    draw_string(font, Vector2(0, 110), "元 气 地 牢", HORIZONTAL_ALIGNMENT_CENTER, GameConfig.VIEW_W,
            58, Color(1.0, 0.86, 0.45))
    draw_line(Vector2(430, 128), Vector2(850, 128), Color(1.0, 0.82, 0.40, 0.55), 2.0)
    draw_string(font, Vector2(0, 156), "三层地牢 · 二十四种武器 · 四种职业 · 元素 / 词缀 / 祭坛",
            HORIZONTAL_ALIGNMENT_CENTER, GameConfig.VIEW_W, 17, Color(0.62, 0.68, 0.80))

    var best := "最高纪录：第 %d 层 · %d 击杀　（共 %d 局）" % [game.best_floor, game.best_kills, game.total_runs]
    draw_string(font, Vector2(0, 184), best, HORIZONTAL_ALIGNMENT_CENTER, GameConfig.VIEW_W,
            15, Color(0.50, 0.56, 0.68))

    var rects: Array = game.char_card_rects()
    for i in rects.size():
        var r: Rect2 = rects[i]
        var ch: Dictionary = GameData.CHARACTERS[i]
        var hover: bool = game.hovered_char == i
        _draw_char_card(r, ch, hover, i + 1)

    draw_string(font, Vector2(0, 690), "点击角色卡开始　·　数字键 1-4 直接开始",
            HORIZONTAL_ALIGNMENT_CENTER, GameConfig.VIEW_W, 17, Color(0.72, 0.78, 0.90))


func _draw_char_card(r: Rect2, ch: Dictionary, hover: bool, key_num: int) -> void:
    var accent: Color = ch["color"]
    var bg := Color(0.085, 0.095, 0.130)
    if hover:
        bg = bg.lightened(0.10)

    draw_rect(r, bg)
    draw_rect(r, accent if hover else Color(accent.r, accent.g, accent.b, 0.45), false, 3.0 if hover else 2.0)

    if hover:
        var g := accent
        g.a = 0.10
        draw_rect(r.grow(3.0), g)

    # 头像：优先贴图，缺图退化成职业色圆
    var cx: float = r.position.x + r.size.x * 0.5
    var cy: float = r.position.y + 62.0
    draw_circle(Vector2(cx, cy), 32.0, Color(accent.r, accent.g, accent.b, 0.16))
    if not GameArt.blit(self, "player_" + str(ch.get("id", "knight")), Vector2(cx, cy), 76.0):
        draw_circle(Vector2(cx, cy), 30.0, accent)
    draw_arc(Vector2(cx, cy), 32.0, 0.0, TAU, 28, Color(accent.r, accent.g, accent.b, 0.55), 2.0, true)

    draw_string(font, Vector2(r.position.x, r.position.y + 126.0), str(ch["name"]),
            HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 27, accent)
    draw_string(font, Vector2(r.position.x, r.position.y + 150.0), str(ch["tag"]),
            HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 13, Color(0.60, 0.65, 0.76))

    var stats := "生命 %d　护盾 %d\n能量 %d　速度 %d" % [
        int(ch["hp"]), int(ch["shield"]), int(ch["energy"]), int(ch["speed"])
    ]
    var lines := stats.split("\n")
    for i in lines.size():
        draw_string(font, Vector2(r.position.x, r.position.y + 186.0 + i * 20.0), lines[i],
                HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 14, Color(0.82, 0.86, 0.95))

    # 分隔线
    draw_line(Vector2(r.position.x + 18, r.position.y + 232.0),
            Vector2(r.position.x + r.size.x - 18.0, r.position.y + 232.0),
            Color(1, 1, 1, 0.10), 1.0)

    draw_string(font, Vector2(r.position.x, r.position.y + 258.0), str(ch["skill_name"]),
            HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 18, Color(1.0, 0.92, 0.65))

    var desc := _wrap(str(ch["skill_desc"]), 16)
    for i in desc.size():
        draw_string(font, Vector2(r.position.x + 8, r.position.y + 284.0 + i * 19.0), desc[i],
                HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 16.0, 13, Color(0.72, 0.76, 0.86))

    draw_string(font, Vector2(r.position.x, r.position.y + r.size.y - 38.0), str(ch.get("perk_desc", "")),
            HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 12,
            Color(accent.r, accent.g, accent.b, 0.80))

    draw_string(font, Vector2(r.position.x, r.position.y + r.size.y - 16.0), "[ %d ]" % key_num,
            HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 15, Color(0.55, 0.60, 0.72))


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
    draw_rect(Rect2(0, 0, GameConfig.VIEW_W, GameConfig.VIEW_H), Color(0, 0, 0, 0.70))

    draw_string(font, Vector2(0, 130), "选 择 一 项 强 化", HORIZONTAL_ALIGNMENT_CENTER, GameConfig.VIEW_W,
            38, Color(1.0, 0.88, 0.55))
    draw_string(font, Vector2(0, 164), "击杀 %d · 点击卡片，或按 1 / 2 / 3" % game.kills,
            HORIZONTAL_ALIGNMENT_CENTER, GameConfig.VIEW_W, 17, Color(0.72, 0.78, 0.90))

    var rects: Array = game.card_rects()
    for i in rects.size():
        if i >= game.upgrade_options.size():
            break
        var r: Rect2 = rects[i]
        var up: Dictionary = game.upgrade_options[i]
        var hover: bool = game.hovered_card == i

        var bg := Color(0.10, 0.115, 0.155)
        if hover:
            bg = Color(0.16, 0.185, 0.240)
        draw_rect(r, bg)
        draw_rect(r, Color(1.0, 0.85, 0.45, 0.9) if hover else Color(0.45, 0.50, 0.62), false, 3.0)
        draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 4.0), Color(1.0, 0.84, 0.42, 0.85))
        draw_string(font, Vector2(r.position.x, r.position.y + r.size.y - 22.0), "点击 / 数字键",
                HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 13, Color(0.46, 0.51, 0.63))

        draw_string(font, Vector2(r.position.x, r.position.y + 48.0), "[ %d ]" % (i + 1),
                HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 18, Color(0.60, 0.66, 0.78))

        draw_string(font, Vector2(r.position.x, r.position.y + 112.0), str(up["name"]),
                HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 28, Color(1.0, 0.90, 0.60))

        var desc := _wrap(str(up["desc"]), 14)
        for j in desc.size():
            draw_string(font, Vector2(r.position.x + 10, r.position.y + 176.0 + j * 24.0), desc[j],
                    HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 20.0, 16, Color(0.80, 0.85, 0.95))


# ============================================================
#  结算
# ============================================================

func _draw_pause() -> void:
    draw_rect(Rect2(0, 0, GameConfig.VIEW_W, GameConfig.VIEW_H), Color(0, 0, 0, 0.66))
    var panel := Rect2(440, 236, 400, 230)
    draw_rect(panel, Color(0.060, 0.070, 0.100, 0.96))
    draw_rect(panel, Color(0.35, 0.40, 0.52, 0.55), false, 2.0)

    draw_string(font, Vector2(panel.position.x, panel.position.y + 84.0), "暂 停",
            HORIZONTAL_ALIGNMENT_CENTER, panel.size.x, 40, Color(0.95, 0.96, 1.0))
    draw_string(font, Vector2(panel.position.x, panel.position.y + 146.0), "ESC 继续",
            HORIZONTAL_ALIGNMENT_CENTER, panel.size.x, 18, Color(0.78, 0.84, 0.95))
    draw_string(font, Vector2(panel.position.x, panel.position.y + 184.0), "R 返回标题（放弃本局）",
            HORIZONTAL_ALIGNMENT_CENTER, panel.size.x, 15, Color(0.70, 0.60, 0.62))


func _draw_result() -> void:
    draw_rect(Rect2(0, 0, GameConfig.VIEW_W, GameConfig.VIEW_H), Color(0, 0, 0, 0.80))

    var panel := Rect2(340, 140, 600, 420)
    draw_rect(panel, Color(0.055, 0.065, 0.090, 0.96))
    draw_rect(panel, Color(0.35, 0.40, 0.52, 0.55), false, 2.0)

    var win: bool = game.state == "win"
    var title := "通 关" if win else "你 死 了"
    var col: Color = Color(0.55, 0.95, 0.65) if win else Color(1.0, 0.42, 0.42)
    draw_string(font, Vector2(panel.position.x, panel.position.y + 96.0), title,
            HORIZONTAL_ALIGNMENT_CENTER, panel.size.x, 52, col)

    var t := int(game.run_time)
    var lines := [
        "抵达 第 %d 层" % game.floor_index,
        "击杀 %d　金币 %d" % [game.kills, game.gold],
        "用时 %d:%02d" % [t / 60, t % 60],
    ]
    for i in lines.size():
        draw_string(font, Vector2(panel.position.x, panel.position.y + 160.0 + i * 36.0), lines[i],
                HORIZONTAL_ALIGNMENT_CENTER, panel.size.x, 22, Color(0.88, 0.90, 0.96))

    if win:
        draw_string(font, Vector2(panel.position.x, panel.position.y + 318.0), "按 N 继续深入 · 无尽深层",
                HORIZONTAL_ALIGNMENT_CENTER, panel.size.x, 18, Color(0.95, 0.80, 0.42))
    draw_string(font, Vector2(panel.position.x, panel.position.y + 350.0), "按 R 或 ESC 返回标题",
            HORIZONTAL_ALIGNMENT_CENTER, panel.size.x, 18, Color(0.70, 0.76, 0.88))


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
    draw_rect(r, Color(0.05, 0.06, 0.09))
    draw_rect(r, Color(0.55, 0.62, 0.80, 0.45), false, 1.5)
    draw_string(font, Vector2(r.position.x + 18, r.position.y + 36), "属　性",
            HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(0.95, 0.92, 0.72))
    draw_string(font, Vector2(r.position.x + 112, r.position.y + 36), "TAB 关闭",
            HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.55, 0.58, 0.70))

    var frenzy := "—"
    if p.frenzy_t > 0.0:
        frenzy = "%d 档 %.1fs" % [p.frenzy_level, p.frenzy_t]
    var rows := [
        ["生命", "%d / %d" % [int(p.hp), int(p.max_hp)]],
        ["护盾", "%d / %d" % [int(p.shield), int(p.max_shield)]],
        ["能量", "%d / %d" % [int(p.energy), int(p.max_energy)]],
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

    draw_rect(Rect2(x - 4.0, y - 4.0, w + 8.0, 20.0), Color(0, 0, 0, 0.42))
    draw_rect(Rect2(x, y, w, 12.0), Color(0.16, 0.10, 0.13))
    draw_rect(Rect2(x, y, w * r, 12.0), Color(0.92, 0.26, 0.33))

    for t in [0.33, 0.66]:
        var tx: float = x + w * float(t)
        draw_line(Vector2(tx, y), Vector2(tx, y + 12.0), Color(0, 0, 0, 0.5), 2.0)
    draw_rect(Rect2(x, y, w, 12.0), Color(0.98, 0.86, 0.60, 0.45), false, 1.5)

    draw_string(font, Vector2(x, y + 30.0), "%s　·　第 %d 阶段" % [str(boss.boss_name), int(boss.phase)],
            HORIZONTAL_ALIGNMENT_CENTER, w, 14, Color(1.0, 0.84, 0.55))
