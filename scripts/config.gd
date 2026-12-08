class_name GameConfig
extends RefCounted
## 全局常量：画面几何、碰撞层、配色。

const VIEW_W := 1280.0
const VIEW_H := 720.0

## 房间内部可走区域（墙画在这个矩形外侧）
const ROOM_RECT := Rect2(64, 96, 1152, 504)
const WALL_THICKNESS := 24.0
const DOOR_GAP := 140.0

## 碰撞层位掩码：层1=玩家 层2=墙 层3=敌人
const LAYER_PLAYER := 1
const LAYER_WALL := 2
const LAYER_ENEMY := 4

# ---- 底色 ----
const C_BG := Color(0.045, 0.050, 0.075)
const C_FLOOR := Color(0.105, 0.115, 0.160)
const C_FLOOR_ALT := Color(0.130, 0.140, 0.190)
const C_WALL := Color(0.235, 0.270, 0.360)
const C_WALL_HI := Color(0.360, 0.410, 0.520)
const C_OBSTACLE := Color(0.200, 0.220, 0.290)
const C_OBSTACLE_HI := Color(0.330, 0.360, 0.450)

# ---- 功能色 ----
const C_DOOR_OPEN := Color(0.28, 0.85, 0.55)
const C_DOOR_LOCK := Color(0.62, 0.24, 0.30)
const C_PORTAL := Color(0.55, 0.85, 1.00)
const C_GOLD := Color(1.00, 0.82, 0.32)
const C_SHIELD := Color(0.33, 0.70, 0.95)
const C_ENERGY := Color(0.45, 0.95, 0.80)

# ---- 房间类型配色 ----
const ROOM_TINT := {
    "start": Color(0.10, 0.13, 0.17),
    "normal": Color(0.105, 0.115, 0.160),
    "elite": Color(0.150, 0.105, 0.150),
    "treasure": Color(0.150, 0.135, 0.090),
    "shop": Color(0.090, 0.140, 0.140),
    "altar": Color(0.150, 0.100, 0.115),
    "boss": Color(0.170, 0.080, 0.100),
    "challenge": Color(0.175, 0.085, 0.110),
    "trap": Color(0.160, 0.085, 0.080),
    "rest": Color(0.085, 0.145, 0.130),
    "vault": Color(0.22, 0.17, 0.075),
}
