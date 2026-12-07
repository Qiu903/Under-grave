class_name GameArt
extends RefCounted
## 贴图仓库。所有图片由 tools/gen_art.py 现场生成，项目里不存原始美术素材。
## 任何一张图缺失都只返回 null，调用方必须回退到几何绘制——保证“删掉 art/ 也能跑”。

const DIR := "res://art/"
static var _cache: Dictionary = {}


static func tex(id: String) -> Texture2D:
    if _cache.has(id):
        return _cache[id]
    var path := DIR + id + ".png"
    var t: Texture2D = null
    if ResourceLoader.exists(path):
        t = load(path) as Texture2D
    _cache[id] = t
    return t


static func has(id: String) -> bool:
    return tex(id) != null


## 以 center 为中心画一张方形贴图；rot 为弧度。返回 false 表示没有这张图。
static func blit(ci: CanvasItem, id: String, center: Vector2, size: float,
        mod := Color.WHITE, rot := 0.0) -> bool:
    var t := tex(id)
    if t == null:
        return false
    var h := size * 0.5
    ci.draw_set_transform(center, rot, Vector2.ONE)
    ci.draw_texture_rect(t, Rect2(-h, -h, size, size), false, mod)
    ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
    return true


## 非方形贴图（木桶 / 宝箱 / 祭坛）
static func blit_rect(ci: CanvasItem, id: String, center: Vector2, size: Vector2,
        mod := Color.WHITE, rot := 0.0) -> bool:
    var t := tex(id)
    if t == null:
        return false
    ci.draw_set_transform(center, rot, Vector2.ONE)
    ci.draw_texture_rect(t, Rect2(-size * 0.5, size), false, mod)
    ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
    return true


## 水平翻转的方形贴图：平铺视角下角色只翻转、不旋转
static func blit_flip(ci: CanvasItem, id: String, center: Vector2, size: float,
        mod := Color.WHITE, flip_x := false) -> bool:
    var t := tex(id)
    if t == null:
        return false
    var sx := -1.0 if flip_x else 1.0
    ci.draw_set_transform(center, 0.0, Vector2(sx, 1.0))
    ci.draw_texture_rect(t, Rect2(-size * 0.5, -size * 0.5, size, size), false, mod)
    ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
    return true


## 序列帧：<id>_<suffix><n>.png。缺帧返回 null，调用方回退到主贴图。
static func frame(id: String, suffix: String, n: int) -> Texture2D:
    var key := "%s_%s%d" % [id, suffix, n]
    if _cache.has(key):
        return _cache[key]
    var path := DIR + key + ".png"
    var t: Texture2D = null
    if ResourceLoader.exists(path):
        t = load(path) as Texture2D
    _cache[key] = t
    return t


## 按帧取图：和 blit_flip 同一套画法，只是贴图换成第 n 帧
static func blit_frame(ci: CanvasItem, id: String, suffix: String, n: int, center: Vector2,
        size: float, mod := Color.WHITE, flip_x := false) -> bool:
    var t := frame(id, suffix, n)
    if t == null:
        return false
    var sx := -1.0 if flip_x else 1.0
    ci.draw_set_transform(center, 0.0, Vector2(sx, 1.0))
    ci.draw_texture_rect(t, Rect2(-size * 0.5, -size * 0.5, size, size), false, mod)
    ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
    return true


## 武器贴图：手上和地上共用同一张，保证“皮肤一致”
static func weapon_tex(wid: String) -> Texture2D:
    return tex("weapon_" + wid)


## 平铺贴图；Rect2 必须落在调用者的本地坐标系里。
static func tile(ci: CanvasItem, id: String, rect: Rect2, mod := Color.WHITE) -> bool:
    var t := tex(id)
    if t == null:
        return false
    ci.draw_texture_rect(t, rect, true, mod)
    return true


## 元素 / 状态配色，绘制与 HUD 共用
static func element_color(el: String) -> Color:
    match el:
        "fire":
            return Color(1.00, 0.55, 0.24)
        "ice":
            return Color(0.52, 0.88, 1.00)
        "poison":
            return Color(0.55, 0.95, 0.38)
        "shock":
            return Color(0.62, 0.82, 1.00)
    return Color(0.85, 0.88, 0.95)


static func element_name(el: String) -> String:
    match el:
        "fire":
            return "燃烧"
        "ice":
            return "冰冻"
        "poison":
            return "中毒"
        "shock":
            return "感电"
    return ""
