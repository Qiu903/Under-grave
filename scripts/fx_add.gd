extends Node2D
## 加算发光子层：fx.gd 把“会发光”的数据交给这里画。
## 单独一层是为了给火花 / 闪电 / 冲击波开 BLEND_MODE_ADD，而飘字和碎片保持普通混合。

var fx = null


func _ready() -> void:
    var m := CanvasItemMaterial.new()
    m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
    material = m


func _draw() -> void:
    if fx != null:
        fx.draw_additive(self)
