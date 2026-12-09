extends RefCounted
## 地牢生成器：只产出纯数据，不创建任何节点。
## 一张图是一组「一屏一间」的格子，相邻房间之间开门。

const DIRS := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
const MAX_RADIUS := 3

## 容器种类与权重：爆炸桶最常见，圣水桶最稀有
const CONTAINER_POOL := [
    "explosive", "explosive", "explosive", "explosive",
    "ice", "ice",
    "poison", "poison",
    "shock",
    "heal",
]

var rooms: Dictionary = {}
var start := Vector2i.ZERO
var boss_cell := Vector2i.ZERO
var floor_index := 1
## v28：主线有几层。由 game 传进来，深层（floor_index 超过它）时首领场地会再加一块
var base_floors := 3

# v18：隐藏宝库。crack_from 是挂靠房间，crack_dir 是从它出发的方向
var has_vault := false
var crack_from := Vector2i(9999, 9999)
var crack_dir := Vector2i.ZERO


func generate(p_floor: int) -> void:
    floor_index = p_floor
    rooms.clear()

    # 随机游走铺房间：每一步都从上一步出发，连通性天然成立
    var target := clampi(9 + p_floor, 10, 16)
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

    # 特殊房间：宝箱、商店、精英必出，祭坛 / 挑战 / 陷阱 / 休息里再随机挑 2-3 间
    var others: Array[Vector2i] = []
    for c in cells:
        if c != Vector2i.ZERO and c != boss_cell:
            others.append(c)
    others.shuffle()

    var special := {}
    var fixed := ["treasure", "shop", "elite", "altar"]
    for i in mini(fixed.size(), others.size()):
        special[others[i]] = fixed[i]

    # v13：在原有四间特殊房之外，再从挑战 / 陷阱 / 休息里抽 2~3 间
    var extra_pool := ["challenge", "trap", "rest"]
    extra_pool.shuffle()
    var extra_count := 2
    if cells.size() >= 13:
        extra_count = 3
    var slot := fixed.size()
    for i in extra_count:
        if slot >= others.size():
            break
        special[others[slot]] = extra_pool[i]
        slot += 1

    # v21：契约房。二层起 60% 出 1 间，进门不用打，只看你签不签
    if p_floor >= 2 and randf() < 0.60 and slot < others.size():
        special[others[slot]] = "pact"
        slot += 1

    for c in cells:
        var t := "normal"
        if c == Vector2i.ZERO:
            t = "start"
        elif c == boss_cell:
            t = "boss"
        elif special.has(c):
            t = special[c]
        rooms[c] = _make_room(c, t)

    _make_vault(cells)


## v18：在某个已有房间旁边塞一间隐藏宝库，入口是一面裂痕墙。
## 不连通道，不会出现在小地图上，只能靠墙上那道细裂纹猜到。
func _make_vault(cells: Array[Vector2i]) -> void:
    has_vault = false
    crack_from = Vector2i(9999, 9999)
    crack_dir = Vector2i.ZERO
    if randf() > 0.55:
        return
    var anchors: Array[Vector2i] = []
    for c in cells:
        var t := str(rooms[c]["type"])
        if t == "start" or t == "boss":
            continue
        anchors.append(c)
    anchors.shuffle()
    for a in anchors:
        for d in DIRS:
            var nc: Vector2i = a + d
            if absi(nc.x) > MAX_RADIUS + 1 or absi(nc.y) > MAX_RADIUS + 1:
                continue
            if rooms.has(nc):
                continue
            rooms[nc] = _make_vault_room(nc)
            has_vault = true
            crack_from = a
            crack_dir = d
            return


func _make_vault_room(cell: Vector2i) -> Dictionary:
    var c: Vector2 = GameConfig.ROOM_RECT.get_center()
    return {
        "cell": cell,
        "type": "vault",
        "cleared": true,
        "visited": false,
        "hidden": true,
        "obstacles": [],
        "layout": "open",
        "spawns": [],
        "items": [
            {"kind": "chest", "pos": c + Vector2(-130, -10), "taken": false, "price": 0},
            {"kind": "chest", "pos": c + Vector2(130, -10), "taken": false, "price": 0},
        ],
        "barrels": [],
        "barrels_gone": [],
        "traps": [],
        "zones": [],
        "wave_total": 1,
        "chest_epic": true,
        "vault_gold": 48 + floor_index * 22,
    }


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
    var safe_types := ["start", "treasure", "shop", "altar", "rest", "trap", "pact"]
    var data := {
        "cell": cell,
        "type": type,
        "cleared": type in safe_types,
        "visited": type == "start",
        "obstacles": [],
        "layout": "open",
        "spawns": [],
        "items": [],
        "barrels": [],
        "barrels_gone": [],
        "traps": [],
        "zones": [],
    }

    # 特殊房要留出完整的仪式 / 陈列空间：普通房、精英房、挑战房、陷阱房摆地形
    if type == "normal" or type == "elite" or type == "challenge":
        var layout := _make_layout()
        data["layout"] = layout["name"]
        data["obstacles"] = layout["rects"]

    if type == "boss":
        var bid := clampi(floor_index, 1, 3)
        data["boss_id"] = bid
        data["boss_info"] = GameData.BOSSES[bid]
        # v22：首领场地。三个 boss 各一套固定地形，boss 战不再只是躲弹幕
        data["zones"] = _make_boss_zones(bid)
        data["arena"] = "熔岩池" if bid == 1 else ("导电水" if bid == 2 else "毒沼四角")

    match type:
        "start", "treasure", "shop", "boss", "altar", "rest", "trap", "pact":
            pass
        "elite":
            data["spawns"] = _make_elite_spawns()
            data["wave2"] = _make_elite_wave2()
            if floor_index >= 3 and randf() < 0.30:
                data["wave3"] = _make_wave_for(floor_index, 3)
        "challenge":
            data["spawns"] = _make_challenge_spawns()
            data["wave2"] = _make_challenge_wave2()
            if floor_index >= 3 and randf() < 0.45:
                data["wave3"] = _make_wave_for(floor_index, 3)
        _:
            data["spawns"] = _make_spawns(floor_index)
            # v16：普通房也可能打到第二 / 第三波，越深越常见
            if randf() < _wave2_chance():
                data["wave2"] = _make_wave_for(floor_index, 2)
                if randf() < _wave3_chance():
                    data["wave3"] = _make_wave_for(floor_index, 3)

    var wave_total := 1
    if data.has("wave2"):
        wave_total = 2
    if data.has("wave3"):
        wave_total = 3
    data["wave_total"] = wave_total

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
    elif type == "rest":
        # 休息房：一口泉水，一次性回满续航
        data["items"] = [{
            "kind": "spring",
            "pos": GameConfig.ROOM_RECT.get_center() + Vector2(0, 10),
            "taken": false,
            "price": 0,
        }]
    elif type == "trap":
        # 陷阱房：地刺阵里摆一个宝箱，不刷怪，靠走位拿奖励
        data["items"] = [{
            "kind": "chest",
            "pos": GameConfig.ROOM_RECT.get_center() + Vector2(0, -20),
            "taken": false,
            "price": 0,
        }]
        data["traps"] = _make_trap_room_traps()
        data["barrels"] = _make_containers(data["obstacles"], data["spawns"])
        return data
    elif type == "pact":
        # 契约房：不摆地形、不刷怪，正中三块契约石，签哪个都当场能看到代价
        data["items"] = _make_pact_items()

    # v23 打磨：祭坛房与契约房都是“站着做选择”的房，二层起祭坛必出、契约 60%，
    # 撞在同一层就是两间纯空房，走过去一路没事干。各在碑脚下摆 2 个罐子，
    # 路过能顺手砸出点金币，空房至少不空手
    if type == "altar" or type == "pact":
        var ac: Vector2 = GameConfig.ROOM_RECT.get_center()
        data["barrels"] = [
            {"pos": ac + Vector2(-306, 168),
                    "kind": str(CONTAINER_POOL[randi() % CONTAINER_POOL.size()])},
            {"pos": ac + Vector2(306, 168),
                    "kind": str(CONTAINER_POOL[randi() % CONTAINER_POOL.size()])},
        ]

    # 刷怪点必须在房间里、离门口和障碍物都留出余量，否则怪会卡进石头里
    for s in data["spawns"]:
        s["pos"] = _spawn_pos(data["obstacles"])
    for s in data.get("wave2", []):
        s["pos"] = _spawn_pos(data["obstacles"])
    for s in data.get("wave3", []):
        s["pos"] = _spawn_pos(data["obstacles"])

    if type == "normal" or type == "elite" or type == "challenge":
        data["barrels"] = _make_containers(data["obstacles"], data["spawns"])
        data["traps"] = _make_traps(data["obstacles"], data["spawns"], type)
        data["zones"] = _make_zones(data["obstacles"])

    return data


## 容器：房间里 1-4 个，避开石头、出生点和中心。种类按权重抽，精英房多给一个
func _make_containers(obstacles: Array, spawns: Array) -> Array:
    var out: Array = []
    var r: Rect2 = GameConfig.ROOM_RECT.grow(-150)
    var center: Vector2 = GameConfig.ROOM_RECT.get_center()
    var count := 1 + randi() % 4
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
            for c in out:
                if p.distance_to(c["pos"]) < 70.0:
                    bad = true
                    break
            if bad:
                continue
            out.append({
                "pos": p,
                "kind": str(CONTAINER_POOL[randi() % CONTAINER_POOL.size()]),
            })
            break
    return out


## 尖刺地刺：0-3 个，只能落在没石头、没出生点、离门远的地方
func _make_traps(obstacles: Array, spawns: Array, type: String) -> Array:
    var out: Array = []
    var r: Rect2 = GameConfig.ROOM_RECT.grow(-110)
    var center: Vector2 = GameConfig.ROOM_RECT.get_center()
    var count := randi() % 4
    if type == "elite":
        count += 1
    for i in count:
        for k in 40:
            var p := Vector2(randf_range(r.position.x, r.end.x), randf_range(r.position.y, r.end.y))
            if p.distance_to(center) < 120.0:
                continue
            var bad := false
            for ob in obstacles:
                if (ob as Rect2).grow(34.0).has_point(p):
                    bad = true
                    break
            if bad:
                continue
            for s in spawns:
                if p.distance_to(s["pos"]) < 58.0:
                    bad = true
                    break
            if bad:
                continue
            for t in out:
                if p.distance_to(t["pos"]) < 90.0:
                    bad = true
                    break
            if bad:
                continue
            out.append({"pos": p, "phase": randf() * 3.4})
            break
    return out


## v17：元素地板。1-2 块，避开石头和地刺，可以铺在房间中间（中间才有打法价值）
func _make_zones(obstacles: Array) -> Array:
    var out: Array = []
    var r: Rect2 = GameConfig.ROOM_RECT.grow(-86)
    var kinds := ["oil", "water", "ice", "bog"]
    var count := 1 + randi() % 2
    if floor_index >= 3 and randf() < 0.45:
        count += 1
    for i in count:
        for k in 50:
            var p := Vector2(randf_range(r.position.x, r.end.x), randf_range(r.position.y, r.end.y))
            var bad := false
            for ob in obstacles:
                if (ob as Rect2).grow(56.0).has_point(p):
                    bad = true
                    break
            if bad:
                continue
            for z in out:
                if p.distance_to(z["pos"]) < 150.0:
                    bad = true
                    break
            if bad:
                continue
            out.append({
                "kind": kinds[randi() % kinds.size()],
                "pos": p,
                "radius": randf_range(64.0, 92.0),
                "phase": randf() * 6.0,
            })
            break
    return out


## v22：首领场地。固定布置、不随机——每个 boss 的地形看一次就该记住
## 巨像怕你贴脸，就给下半场铺熔岩；双子靠电，就摆两片导电水；深渊要清场，就四角毒沼收窄走位
func _make_boss_zones(bid: int) -> Array:
    var base: Array = _boss_zones_base(bid)
    # v28：无尽深层（第 4 层起）同一套场地再加一块对称位，
    # 否则同一只首领反复打，连脚下的池子都在同一个地方
    if floor_index > base_floors and not base.is_empty():
        var proto: Dictionary = base[0]
        var extra: Dictionary = proto.duplicate(true)
        extra["pos"] = GameConfig.ROOM_RECT.get_center() + Vector2(0, -158)
        extra["radius"] = 88.0
        extra["phase"] = float(proto.get("phase", 1.0)) + 3.1
        base.append(extra)
    return base


func _boss_zones_base(bid: int) -> Array:
    var c: Vector2 = GameConfig.ROOM_RECT.get_center()
    match bid:
        1:
            return [
                {"kind": "oil", "pos": c + Vector2(0, 158), "radius": 106.0,
                 "phase": 1.2, "state": "fire"},
            ]
        2:
            return [
                {"kind": "water", "pos": c + Vector2(-192, -118), "radius": 92.0,
                 "phase": 2.4, "state": "charged"},
                {"kind": "water", "pos": c + Vector2(192, 128), "radius": 92.0,
                 "phase": 4.1, "state": "charged"},
            ]
        _:
            return [
                {"kind": "bog", "pos": c + Vector2(-188, -116), "radius": 84.0, "phase": 0.6},
                {"kind": "bog", "pos": c + Vector2(188, -116), "radius": 84.0, "phase": 2.2},
                {"kind": "bog", "pos": c + Vector2(-188, 126), "radius": 84.0, "phase": 3.8},
                {"kind": "bog", "pos": c + Vector2(188, 126), "radius": 84.0, "phase": 5.4},
            ]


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
        # 二层起，普通房里也可能混进一只精英：房间变多之后单间压力不能掉
        var elite := f >= 2 and randf() < (0.10 + 0.05 * float(f - 2))
        out.append({"kind": _pick_kind(f), "elite": elite})
    return out


## v16：普通房出第二波的概率——第一层还给玩家留一点轻松，越往下越密
func _wave2_chance() -> float:
    if floor_index <= 1:
        return 0.45
    if floor_index == 2:
        return 0.62
    if floor_index == 3:
        return 0.72
    return 0.78


## 只有已经有第二波的房间才可能抽到第三波
func _wave3_chance() -> float:
    if floor_index <= 1:
        return 0.0
    if floor_index == 2:
        return 0.16
    if floor_index == 3:
        return 0.28
    return 0.34


## v16：通用波次——第二波数量略少但更硬，第三波压一到两只精英收尾
func _make_wave_for(f: int, index: int) -> Array:
    var out: Array = []
    if index == 2:
        var n2 := clampi(2 + f, 3, 7)
        for i in n2:
            out.append({"kind": _pick_kind(f), "elite": f >= 2 and randf() < 0.18})
    else:
        var n3 := clampi(1 + f, 2, 5)
        var elites := 2 if f >= 4 else 1
        for i in n3:
            out.append({"kind": _pick_kind(f), "elite": i < elites})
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


## v13 挑战房：第一波四只，第二波五只精英，清完直接给一次强化
func _make_challenge_spawns() -> Array:
    var out: Array = []
    for i in 2:
        out.append({"kind": _pick_kind(floor_index), "elite": true})
    for i in 2:
        out.append({"kind": _pick_kind(floor_index), "elite": false})
    return out


func _make_challenge_wave2() -> Array:
    var out: Array = []
    for i in 3:
        out.append({"kind": _pick_kind(floor_index), "elite": true})
    for i in 2:
        out.append({"kind": _pick_kind(floor_index), "elite": false})
    return out


## 陷阱房：十根地刺围着宝箱，门开着但不走位就会被扎
func _make_trap_room_traps() -> Array:
    var out: Array = []
    var r: Rect2 = GameConfig.ROOM_RECT.grow(-96)
    var center: Vector2 = GameConfig.ROOM_RECT.get_center()
    for i in 10:
        for k in 40:
            var p := Vector2(randf_range(r.position.x, r.end.x), randf_range(r.position.y, r.end.y))
            if p.distance_to(center + Vector2(0, -20)) < 96.0:
                continue
            var bad := false
            for t in out:
                if p.distance_to(t["pos"]) < 72.0:
                    bad = true
                    break
            if bad:
                continue
            out.append({"pos": p, "phase": randf() * 3.4})
            break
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


## 祭坛：血祭 / 随机强化 / 武器淬炼，三种代价三种收益
func _make_altar_items() -> Array:
    var c: Vector2 = GameConfig.ROOM_RECT.get_center()
    return [
        {
            "kind": "altar_blood", "pos": c + Vector2(-190.0, 40.0),
            "price": 0, "taken": false,
        },
        {
            "kind": "altar_gold", "pos": c + Vector2(190.0, 40.0),
            "price": 75, "taken": false,
        },
        {
            "kind": "altar_forge", "pos": c + Vector2(0.0, 165.0),
            "price": 90, "taken": false,
        },
    ]


## v21：三块契约石一字排开。都不收金币，代价写在文案里
func _make_pact_items() -> Array:
    var c: Vector2 = GameConfig.ROOM_RECT.get_center()
    var out: Array = []
    for i in GameData.PACTS.size():
        var pa: Dictionary = GameData.PACTS[i]
        out.append({
            "kind": str(pa["kind"]),
            "pos": c + Vector2(-190.0 + 190.0 * float(i), 20.0),
            "price": 0,
            "taken": false,
        })
    return out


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


## 地形模板：把房间切成四个象限，十字通道永远留空——门到门一定走得通。
## 模板决定每个象限放什么，房间因此有“形状”，而不是随机撒几块石头。
func _make_layout() -> Dictionary:
    var r: Rect2 = GameConfig.ROOM_RECT
    var c: Vector2 = r.get_center()
    var lane := 52.0          # 十字通道半宽
    var pad := 34.0           # 象限离墙的余量
    var qw := r.size.x * 0.5 - lane - pad
    var qh := r.size.y * 0.5 - lane - pad
    var quads: Array = [
        Rect2(r.position.x + pad, r.position.y + pad, qw, qh),                 # 左上
        Rect2(c.x + lane, r.position.y + pad, qw, qh),                          # 右上
        Rect2(r.position.x + pad, c.y + lane, qw, qh),                          # 左下
        Rect2(c.x + lane, c.y + lane, qw, qh),                                  # 右下
    ]

    var names := ["open", "pillars", "island", "bars", "scatter", "diagonal"]
    var name: String = names[randi() % names.size()]
    var rects: Array = []

    match name:
        "pillars":
            for q in quads:
                rects.append(_fit(q, 88.0, 88.0))
        "island":
            var a := randi() % 4
            var b := (a + 2) % 4
            for i in 4:
                if i == a or i == b:
                    rects.append(_fit(quads[i], randf_range(230.0, 300.0), randf_range(96.0, 128.0)))
                else:
                    rects.append(_fit(quads[i], 72.0, 72.0))
        "bars":
            for q in quads:
                rects.append(_fit(q, randf_range(180.0, 280.0), 56.0))
        "scatter":
            for i in 3 + randi() % 3:
                var q: Rect2 = quads[randi() % 4]
                var rect := _fit(q, randf_range(64.0, 150.0), randf_range(50.0, 110.0))
                var clash := false
                for other in rects:
                    if (other as Rect2).grow(26.0).intersects(rect):
                        clash = true
                        break
                if not clash:
                    rects.append(rect)
        "diagonal":
            var a2 := randi() % 4
            var b2 := (a2 + 2) % 4
            for i in [a2, b2]:
                var q2: Rect2 = quads[i]
                rects.append(_fit(q2, randf_range(150.0, 210.0), 50.0))
                rects.append(_fit(q2, 50.0, randf_range(100.0, 140.0), true))

    return {"name": name, "rects": rects}


## 在象限里放一块石头：默认居中；corner=true 时贴象限外角，形成 L 形拐角
func _fit(q: Rect2, w: float, h: float, corner := false) -> Rect2:
    var ww := minf(w, q.size.x)
    var hh := minf(h, q.size.y)
    var x := q.position.x + (q.size.x - ww) * 0.5
    var y := q.position.y + (q.size.y - hh) * 0.5
    if corner:
        x = q.position.x if q.get_center().x < GameConfig.ROOM_RECT.get_center().x else q.end.x - ww
        y = q.position.y if q.get_center().y < GameConfig.ROOM_RECT.get_center().y else q.end.y - hh
    return Rect2(x, y, ww, hh)


func _room_point(spread: float) -> Vector2:
    var c: Vector2 = GameConfig.ROOM_RECT.get_center()
    return c + Vector2(randf_range(-spread, spread), randf_range(-spread, spread))
