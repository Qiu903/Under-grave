extends RefCounted
## 地牢生成器：只产出纯数据，不创建任何节点。
## 一张图是一组「一屏一间」的格子，相邻房间之间开门。

const DIRS := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
const MAX_RADIUS := 2

var rooms: Dictionary = {}
var start := Vector2i.ZERO
var boss_cell := Vector2i.ZERO
var floor_index := 1


func generate(p_floor: int) -> void:
    floor_index = p_floor
    rooms.clear()

    # 随机游走铺房间：每一步都从上一步出发，连通性天然成立
    var target := clampi(7 + p_floor, 8, 12)
    var cells: Array[Vector2i] = [Vector2i.ZERO]
    var cur := Vector2i.ZERO
    var guard := 0
    while cells.size() < target and guard < 2000:
        guard += 1
        var d: Vector2i = DIRS[randi() % DIRS.size()]
        var nxt := cur + d
        if absi(nxt.x) > MAX_RADIUS or absi(nxt.y) > MAX_RADIUS:
            continue
        if not cells.has(nxt):
            cells.append(nxt)
        cur = nxt

    boss_cell = _farthest_cell(cells)

    # 特殊房间：宝箱、商店、精英各一间，剩下的全是普通房
    var others: Array[Vector2i] = []
    for c in cells:
        if c != Vector2i.ZERO and c != boss_cell:
            others.append(c)
    others.shuffle()

    var special := {}
    if others.size() >= 1:
        special[others[0]] = "treasure"
    if others.size() >= 2:
        special[others[1]] = "shop"
    if others.size() >= 3:
        special[others[2]] = "elite"
    if others.size() >= 4:
        special[others[3]] = "altar"

    for c in cells:
        var t := "normal"
        if c == Vector2i.ZERO:
            t = "start"
        elif c == boss_cell:
            t = "boss"
        elif special.has(c):
            t = special[c]
        rooms[c] = _make_room(c, t)


func has_room(cell: Vector2i) -> bool:
    return rooms.has(cell)


func room(cell: Vector2i) -> Dictionary:
    return rooms.get(cell, {})


## 从起点 BFS，最远的那间当首领房
func _farthest_cell(cells: Array[Vector2i]) -> Vector2i:
    var dist := {Vector2i.ZERO: 0}
    var queue: Array[Vector2i] = [Vector2i.ZERO]
    var far := Vector2i.ZERO
    while not queue.is_empty():
        var c: Vector2i = queue.pop_front()
        if dist[c] > dist.get(far, 0):
            far = c
        for d in DIRS:
            var n: Vector2i = c + d
            if cells.has(n) and not dist.has(n):
                dist[n] = dist[c] + 1
                queue.append(n)
    return far


func _make_room(cell: Vector2i, type: String) -> Dictionary:
    var data := {
        "cell": cell,
        "type": type,
        "cleared": type == "start" or type == "treasure" or type == "shop" or type == "altar",
        "visited": type == "start",
        "obstacles": [],
        "spawns": [],
        "items": [],
        "barrels": [],
        "barrels_gone": [],
    }

    if type != "treasure" and type != "shop" and type != "boss":
        # 祭坛要留出完整的仪式空间，不放障碍
        data["obstacles"] = [] if type == "altar" else _make_obstacles(2)
    else:
        data["obstacles"] = []

    if type == "boss":
        var bid := clampi(floor_index, 1, 3)
        data["boss_id"] = bid
        data["boss_info"] = GameData.BOSSES[bid]

    match type:
        "start", "treasure", "shop", "boss", "altar":
            pass
        "elite":
            data["spawns"] = _make_elite_spawns()
            data["wave2"] = _make_elite_wave2()
        _:
            data["spawns"] = _make_spawns(floor_index)

    if type == "treasure":
        data["items"] = [{
            "kind": "chest",
            "pos": _room_point(0.0),
            "taken": false,
            "price": 0,
        }]
    elif type == "shop":
        data["items"] = _make_shop_items()
    elif type == "altar":
        data["items"] = _make_altar_items()

    # 刷怪点必须在房间里、离门口和障碍物都留出余量，否则怪会卡进石头里
    for s in data["spawns"]:
        s["pos"] = _spawn_pos(data["obstacles"])
    for s in data.get("wave2", []):
        s["pos"] = _spawn_pos(data["obstacles"])

    if type == "normal" or type == "elite":
        data["barrels"] = _make_barrels(data["obstacles"], data["spawns"])

    return data


## 爆炸桶：房间里 0-2 个，避开石头、出生点和中心
func _make_barrels(obstacles: Array, spawns: Array) -> Array:
    var out: Array = []
    var r: Rect2 = GameConfig.ROOM_RECT.grow(-150)
    var center: Vector2 = GameConfig.ROOM_RECT.get_center()
    var count := randi() % 3
    for i in count:
        for k in 30:
            var p := Vector2(randf_range(r.position.x, r.end.x), randf_range(r.position.y, r.end.y))
            if p.distance_to(center) < 130.0:
                continue
            var bad := false
            for ob in obstacles:
                if (ob as Rect2).grow(42.0).has_point(p):
                    bad = true
                    break
            if bad:
                continue
            for s in spawns:
                if p.distance_to(s["pos"]) < 62.0:
                    bad = true
                    break
            if bad:
                continue
            out.append(p)
            break
    return out


func _spawn_pos(obstacles: Array) -> Vector2:
    var r: Rect2 = GameConfig.ROOM_RECT.grow(-120)
    var center: Vector2 = GameConfig.ROOM_RECT.get_center()
    for i in 40:
        var p := Vector2(randf_range(r.position.x, r.end.x), randf_range(r.position.y, r.end.y))
        if p.distance_to(center) < 150.0:
            continue
        var bad := false
        for ob in obstacles:
            if (ob as Rect2).grow(36.0).has_point(p):
                bad = true
                break
        if not bad:
            return p
    return center + Vector2(0.0, -220.0)


func _make_spawns(f: int) -> Array:
    var out: Array = []
    var count := clampi(3 + f, 4, 9)
    for i in count:
        out.append({"kind": _pick_kind(f), "elite": false})
    return out


func _make_elite_spawns() -> Array:
    var out: Array = [{"kind": _pick_kind(floor_index), "elite": true}]
    out.append({"kind": _pick_kind(floor_index), "elite": true})
    return out


## 精英房第二波：清完门不开，先来这一波，压力递进
func _make_elite_wave2() -> Array:
    var out: Array = [{"kind": _pick_kind(floor_index), "elite": true}]
    for i in 3:
        out.append({"kind": _pick_kind(floor_index), "elite": false})
    return out


func _pick_kind(f: int) -> String:
    var pool: Array = []
    for id in GameData.ENEMIES.keys():
        var e: Dictionary = GameData.ENEMIES[id]
        if f < int(e["min_floor"]):
            continue
        var w: int = int(e["weight"])
        for i in w:
            pool.append(id)
    if pool.is_empty():
        return "slime"
    return pool[randi() % pool.size()]


## 祭坛：两个货位，一个用血换、一个用钱换
func _make_altar_items() -> Array:
    var c: Vector2 = GameConfig.ROOM_RECT.get_center()
    return [
        {
            "kind": "altar_blood", "pos": c + Vector2(-150.0, 40.0),
            "price": 0, "taken": false,
        },
        {
            "kind": "altar_gold", "pos": c + Vector2(150.0, 40.0),
            "price": 75, "taken": false,
        },
    ]


func _make_shop_items() -> Array:
    var out: Array = []
    var slots := [-1, 0, 1]
    var used := {}
    for i in 3:
        var pos := _room_point(0.0) + Vector2(slots[i] * 190.0, 60.0)
        if i < 2:
            var wid := GameData.random_weapon_id(3)
            for k in 40:
                if not used.has(wid):
                    break
                wid = GameData.random_weapon_id(3)
            used[wid] = true
            var w: Dictionary = GameData.WEAPONS[wid]
            out.append({
                "kind": "weapon", "weapon_id": wid, "pos": pos,
                "price": _weapon_price(w["rarity"]), "taken": false,
            })
        else:
            out.append({
                "kind": "heal", "value": 45.0, "pos": pos,
                "price": 30, "taken": false,
            })

    # 刷新货架：花小钱重掷两把枪，只在没买走的时候可刷
    out.append({
        "kind": "reroll", "pos": _room_point(0.0) + Vector2(0, -112.0),
        "price": 22, "taken": false,
    })
    return out


func _weapon_price(rarity: String) -> int:
    match rarity:
        "common":
            return 25
        "uncommon":
            return 45
        "rare":
            return 70
        "epic":
            return 100
        "legendary":
            return 150
    return 40


## 障碍物：几个矩形石块，避开房间中心和门口
func _make_obstacles(max_count := 2) -> Array:
    var out: Array = []
    var inner := GameConfig.ROOM_RECT.grow(-120)
    var center: Vector2 = GameConfig.ROOM_RECT.get_center()
    var count := randi() % (max_count + 1)
    for i in count:
        var w := randf_range(70, 150)
        var h := randf_range(50, 110)
        var x := randf_range(inner.position.x, inner.end.x - w)
        var y := randf_range(inner.position.y, inner.end.y - h)
        var rect := Rect2(x, y, w, h)
        if rect.grow(80.0).has_point(center):
            continue
        out.append(rect)
    return out


func _room_point(spread: float) -> Vector2:
    var c: Vector2 = GameConfig.ROOM_RECT.get_center()
    return c + Vector2(randf_range(-spread, spread), randf_range(-spread, spread))
