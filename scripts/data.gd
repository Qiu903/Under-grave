class_name GameData
extends RefCounted
## 全部静态数据：稀有度、武器、角色、敌人、首领、强化、词缀。
## 数据集中在这里，加一把枪/一个怪只需要改这一张表。

# ============================================================
#  稀有度
# ============================================================
const RARITY_NAME := {
    "common": "普通",
    "uncommon": "精良",
    "rare": "稀有",
    "epic": "史诗",
    "legendary": "传说",
}
const RARITY_COLOR := {
    "common": Color(0.80, 0.84, 0.90),
    "uncommon": Color(0.40, 0.86, 0.52),
    "rare": Color(0.36, 0.66, 1.00),
    "epic": Color(0.74, 0.46, 1.00),
    "legendary": Color(1.00, 0.76, 0.28),
}
const RARITY_WEIGHT := {
    "common": 40,
    "uncommon": 30,
    "rare": 18,
    "epic": 10,
    "legendary": 2,
}
## 每档稀有度的目标 DPS（单体、不吃任何加成）。功能型武器允许低一档，
## 因为它靠穿透 / 连锁 / AoE / 状态把“覆盖目标数”补回来。
const RARITY_DPS := {
    "common": 85,
    "uncommon": 110,
    "rare": 142,
    "epic": 175,
    "legendary": 225,
}

# ============================================================
#  武器
#  behavior: normal / bounce / chain / homing / explode / flame / wave / split
#  element:  fire / ice / poison / shock / ""（空 = 无属性）
#  chain:    连锁次数（behavior=chain 时生效）
#  blast:    爆炸半径（behavior=explode 时生效）
# ============================================================
const WEAPONS := {
    "pistol": {
        "name": "制式手枪", "rarity": "common",
        "dmg": 14.0, "rate": 0.17, "speed": 780.0, "spread": 1.5, "count": 1,
        "energy": 0.0, "pierce": 0, "behavior": "normal", "radius": 4.0,
        "life": 1.1, "color": Color(1.00, 0.95, 0.55),
        "element": "", "chain": 0, "blast": 0.0, "crit_bonus": 0.0,
    },
    "smg": {
        "name": "冲锋枪", "rarity": "uncommon",
        "dmg": 7.5, "rate": 0.07, "speed": 820.0, "spread": 7.0, "count": 1,
        "energy": 0.26, "pierce": 0, "behavior": "normal", "radius": 3.0,
        "life": 0.95, "color": Color(0.55, 0.90, 1.00),
        "element": "", "chain": 0, "blast": 0.0, "crit_bonus": 0.0,
    },
    "shotgun": {
        "name": "霰弹枪", "rarity": "uncommon",
        "dmg": 10.0, "rate": 0.68, "speed": 720.0, "spread": 21.0, "count": 6,
        "energy": 1.0, "pierce": 0, "behavior": "normal", "radius": 3.5,
        "life": 0.52, "color": Color(1.00, 0.70, 0.35),
        "element": "", "chain": 0, "blast": 0.0, "crit_bonus": 0.0,
    },
    "rifle": {
        "name": "突击步枪", "rarity": "rare",
        "dmg": 28.0, "rate": 0.20, "speed": 900.0, "spread": 3.0, "count": 1,
        "energy": 0.7, "pierce": 1, "behavior": "normal", "radius": 4.0,
        "life": 1.2, "color": Color(0.72, 0.95, 0.60),
        "element": "", "chain": 0, "blast": 0.0, "crit_bonus": 0.0,
    },
    "laser": {
        "name": "激光炮", "rarity": "rare",
        "dmg": 30.0, "rate": 0.20, "speed": 1100.0, "spread": 0.8, "count": 1,
        "energy": 0.9, "pierce": 3, "behavior": "normal", "radius": 4.0,
        "life": 0.95, "color": Color(0.70, 1.00, 0.85),
        "element": "", "chain": 0, "blast": 0.0, "crit_bonus": 0.0,
    },
    "sniper": {
        "name": "狙击枪", "rarity": "rare",
        "dmg": 105.0, "rate": 0.72, "speed": 1500.0, "spread": 0.3, "count": 1,
        "energy": 2.6, "pierce": 6, "behavior": "normal", "radius": 4.0,
        "life": 0.9, "color": Color(0.90, 0.96, 1.00),
        "element": "", "chain": 0, "blast": 0.0, "crit_bonus": 0.15,
    },
    "rocket": {
        "name": "火箭筒", "rarity": "epic",
        "dmg": 120.0, "rate": 0.90, "speed": 640.0, "spread": 1.0, "count": 1,
        "energy": 2.8, "pierce": 0, "behavior": "explode", "radius": 9.0,
        "life": 1.4, "color": Color(1.00, 0.55, 0.30),
        "element": "fire", "chain": 0, "blast": 108.0, "crit_bonus": 0.0,
    },
    "boomerang": {
        "name": "回旋刃", "rarity": "epic",
        "dmg": 32.0, "rate": 0.40, "speed": 760.0, "spread": 3.0, "count": 2,
        "energy": 1.0, "pierce": 0, "behavior": "bounce", "radius": 6.0,
        "life": 2.2, "color": Color(0.85, 0.85, 1.00),
        "element": "", "chain": 0, "blast": 0.0, "crit_bonus": 0.0,
    },
    "chain": {
        "name": "雷弧枪", "rarity": "epic",
        "dmg": 20.0, "rate": 0.26, "speed": 900.0, "spread": 2.0, "count": 1,
        "energy": 1.3, "pierce": 0, "behavior": "chain", "radius": 4.0,
        "life": 1.0, "color": Color(0.65, 0.85, 1.00),
        "element": "shock", "chain": 2, "blast": 0.0, "crit_bonus": 0.0,
    },
    "homing": {
        "name": "追踪导弹", "rarity": "epic",
        "dmg": 22.0, "rate": 0.16, "speed": 520.0, "spread": 6.0, "count": 1,
        "energy": 1.5, "pierce": 0, "behavior": "homing", "radius": 4.0,
        "life": 2.0, "color": Color(0.95, 0.60, 1.00),
        "element": "", "chain": 0, "blast": 0.0, "crit_bonus": 0.0,
    },
    "flamer": {
        "name": "喷火器", "rarity": "epic",
        "dmg": 5.5, "rate": 0.045, "speed": 420.0, "spread": 15.0, "count": 1,
        "energy": 0.16, "pierce": 3, "behavior": "flame", "radius": 8.0,
        "life": 0.34, "color": Color(1.00, 0.62, 0.22),
        "element": "fire", "chain": 0, "blast": 0.0, "crit_bonus": 0.0,
    },
    "gatling": {
        "name": "加特林", "rarity": "legendary",
        "dmg": 8.0, "rate": 0.035, "speed": 880.0, "spread": 9.0, "count": 1,
        "energy": 0.32, "pierce": 0, "behavior": "normal", "radius": 3.0,
        "life": 0.95, "color": Color(1.00, 0.85, 0.40),
        "element": "", "chain": 0, "blast": 0.0, "crit_bonus": 0.0,
    },
    "dualpistol": {
        "name": "双持手枪", "rarity": "uncommon",
        "dmg": 9.0, "rate": 0.16, "speed": 800.0, "spread": 5.0, "count": 2,
        "energy": 0.0, "pierce": 0, "behavior": "normal", "radius": 3.5,
        "life": 1.05, "color": Color(1.00, 0.90, 0.62),
        "element": "", "chain": 0, "blast": 0.0, "crit_bonus": 0.0,
    },
    "nailgun": {
        "name": "钉枪", "rarity": "common",
        "dmg": 9.5, "rate": 0.11, "speed": 980.0, "spread": 2.2, "count": 1,
        "energy": 0.0, "pierce": 1, "behavior": "normal", "radius": 3.0,
        "life": 1.15, "color": Color(0.82, 0.84, 0.90),
        "element": "", "chain": 0, "blast": 0.0, "crit_bonus": 0.0,
    },
    "crossbow": {
        "name": "十字弩", "rarity": "uncommon",
        "dmg": 38.0, "rate": 0.34, "speed": 1000.0, "spread": 0.6, "count": 1,
        "energy": 0.5, "pierce": 2, "behavior": "normal", "radius": 4.0,
        "life": 1.3, "color": Color(0.72, 0.92, 0.55),
        "element": "", "chain": 0, "blast": 0.0, "crit_bonus": 0.10,
    },
    "hmg": {
        "name": "重型机枪", "rarity": "rare",
        "dmg": 14.0, "rate": 0.10, "speed": 860.0, "spread": 6.0, "count": 1,
        "energy": 0.5, "pierce": 0, "behavior": "normal", "radius": 3.6,
        "life": 1.0, "color": Color(0.95, 0.78, 0.45),
        "element": "", "chain": 0, "blast": 0.0, "crit_bonus": 0.0,
    },
    "frost": {
        "name": "霜锥枪", "rarity": "rare",
        "dmg": 31.0, "rate": 0.22, "speed": 940.0, "spread": 1.0, "count": 1,
        "energy": 0.6, "pierce": 2, "behavior": "normal", "radius": 4.2,
        "life": 1.05, "color": Color(0.62, 0.92, 1.00),
        "element": "ice", "chain": 0, "blast": 0.0, "crit_bonus": 0.0,
    },
    "wavegun": {
        "name": "波动炮", "rarity": "rare",
        "dmg": 42.0, "rate": 0.30, "speed": 620.0, "spread": 0.0, "count": 1,
        "energy": 0.95, "pierce": 1, "behavior": "wave", "radius": 6.0,
        "life": 1.5, "color": Color(0.55, 1.00, 0.92),
        "element": "", "chain": 0, "blast": 0.0, "crit_bonus": 0.0,
    },
    "venom": {
        "name": "毒液喷射", "rarity": "rare",
        "dmg": 7.0, "rate": 0.05, "speed": 460.0, "spread": 17.0, "count": 1,
        "energy": 0.18, "pierce": 2, "behavior": "flame", "radius": 8.0,
        "life": 0.36, "color": Color(0.62, 1.00, 0.42),
        "element": "poison", "chain": 0, "blast": 0.0, "crit_bonus": 0.0,
    },
    "splitter": {
        "name": "裂变枪", "rarity": "epic",
        "dmg": 40.0, "rate": 0.40, "speed": 760.0, "spread": 2.0, "count": 1,
        "energy": 1.4, "pierce": 0, "behavior": "split", "radius": 5.0,
        "life": 1.2, "color": Color(0.98, 0.72, 1.00),
        "element": "", "chain": 0, "blast": 0.0, "crit_bonus": 0.0,
    },
    "pulsar": {
        "name": "脉冲星", "rarity": "epic",
        "dmg": 10.5, "rate": 0.17, "speed": 900.0, "spread": 12.0, "count": 3,
        "energy": 1.2, "pierce": 0, "behavior": "normal", "radius": 3.4,
        "life": 0.95, "color": Color(0.70, 0.80, 1.00),
        "element": "", "chain": 0, "blast": 0.0, "crit_bonus": 0.0,
    },
    "tesla": {
        "name": "磁暴线圈", "rarity": "legendary",
        "dmg": 20.0, "rate": 0.20, "speed": 1050.0, "spread": 1.5, "count": 1,
        "energy": 1.7, "pierce": 0, "behavior": "chain", "radius": 5.0,
        "life": 1.1, "color": Color(0.72, 0.88, 1.00),
        "element": "shock", "chain": 3, "blast": 0.0, "crit_bonus": 0.0,
    },
    "lava": {
        "name": "熔岩炮", "rarity": "legendary",
        "dmg": 160.0, "rate": 0.78, "speed": 660.0, "spread": 1.2, "count": 1,
        "energy": 3.2, "pierce": 0, "behavior": "explode", "radius": 11.0,
        "life": 1.3, "color": Color(1.00, 0.48, 0.22),
        "element": "fire", "chain": 0, "blast": 132.0, "crit_bonus": 0.0,
    },
    "prism": {
        "name": "光棱枪", "rarity": "legendary",
        "dmg": 27.0, "rate": 0.12, "speed": 1400.0, "spread": 0.5, "count": 1,
        "energy": 1.1, "pierce": 2, "behavior": "normal", "radius": 3.6,
        "life": 0.9, "color": Color(0.98, 0.86, 1.00),
        "element": "shock", "chain": 0, "blast": 0.0, "crit_bonus": 0.05,
    },
    "revolver": {
        "name": "重型左轮", "rarity": "rare",
        "dmg": 38.0, "rate": 0.32, "speed": 920.0, "spread": 1.0, "count": 1,
        "energy": 0.6, "pierce": 1, "behavior": "normal", "radius": 4.4,
        "life": 1.15, "color": Color(1.00, 0.82, 0.48),
        "element": "", "chain": 0, "blast": 0.0, "crit_bonus": 0.12,
    },
    "bow": {
        "name": "猎风长弓", "rarity": "uncommon",
        "dmg": 26.0, "rate": 0.34, "speed": 1020.0, "spread": 0.6, "count": 1,
        "energy": 0.45, "pierce": 2, "behavior": "normal", "radius": 3.8,
        "life": 1.35, "color": Color(0.72, 0.92, 0.55),
        "element": "", "chain": 0, "blast": 0.0, "crit_bonus": 0.10,
    },
    "blunderbuss": {
        "name": "喇叭霰弹", "rarity": "uncommon",
        "dmg": 12.0, "rate": 0.62, "speed": 690.0, "spread": 24.0, "count": 5,
        "energy": 0.9, "pierce": 0, "behavior": "normal", "radius": 3.2,
        "life": 0.48, "color": Color(0.92, 0.66, 0.36),
        "element": "", "chain": 0, "blast": 0.0, "crit_bonus": 0.0,
    },
    "railgun": {
        "name": "磁轨穿刺枪", "rarity": "rare",
        "dmg": 46.0, "rate": 0.30, "speed": 1180.0, "spread": 0.3, "count": 1,
        "energy": 1.2, "pierce": 5, "behavior": "normal", "radius": 4.0,
        "life": 1.0, "color": Color(0.62, 0.94, 1.00),
        "element": "shock", "chain": 0, "blast": 0.0, "crit_bonus": 0.05,
    },
    "frostbow": {
        "name": "冰棱弓", "rarity": "rare",
        "dmg": 27.0, "rate": 0.30, "speed": 1040.0, "spread": 0.6, "count": 1,
        "energy": 0.7, "pierce": 2, "behavior": "normal", "radius": 3.8,
        "life": 1.25, "color": Color(0.72, 0.96, 1.00),
        "element": "ice", "chain": 0, "blast": 0.0, "crit_bonus": 0.0,
    },
    "plasma": {
        "name": "等离子三连发", "rarity": "epic",
        "dmg": 8.0, "rate": 0.18, "speed": 820.0, "spread": 12.0, "count": 3,
        "energy": 1.0, "pierce": 0, "behavior": "normal", "radius": 3.2,
        "life": 0.95, "color": Color(0.82, 0.66, 1.00),
        "element": "", "chain": 0, "blast": 0.0, "crit_bonus": 0.0,
    },
    "meteor": {
        "name": "陨星炮", "rarity": "legendary",
        "dmg": 150.0, "rate": 0.82, "speed": 520.0, "spread": 1.0, "count": 1,
        "energy": 3.0, "pierce": 0, "behavior": "explode", "radius": 11.0,
        "life": 1.5, "color": Color(1.00, 0.42, 0.22),
        "element": "fire", "chain": 0, "blast": 126.0, "crit_bonus": 0.0,
    },
    "void": {
        "name": "虚空追猎者", "rarity": "epic",
        "dmg": 18.0, "rate": 0.18, "speed": 540.0, "spread": 6.0, "count": 1,
        "energy": 1.4, "pierce": 0, "behavior": "homing", "radius": 4.2,
        "life": 2.2, "color": Color(0.62, 0.42, 1.00),
        "element": "poison", "chain": 0, "blast": 0.0, "crit_bonus": 0.0,
    },
    # ------------------------------------------------------------
    #  v13：仿元气骑士补的一批枪械 / 法术武器
    #  每条线都尽量给出“形状差异”，而不是只换颜色和数字
    # ------------------------------------------------------------
    "carbine": {
        "name": "游击步枪", "rarity": "common",
        "dmg": 16.0, "rate": 0.18, "speed": 840.0, "spread": 4.0, "count": 1,
        "energy": 0.20, "pierce": 0, "behavior": "normal", "radius": 3.6,
        "life": 1.05, "color": Color(0.78, 0.88, 0.55),
        "element": "", "chain": 0, "blast": 0.0, "crit_bonus": 0.0,
    },
    "bubble": {
        "name": "泡泡枪", "rarity": "common",
        "dmg": 9.0, "rate": 0.10, "speed": 460.0, "spread": 6.0, "count": 1,
        "energy": 0.15, "pierce": 2, "behavior": "normal", "radius": 8.0,
        "life": 1.40, "color": Color(0.55, 0.88, 1.00),
        "element": "", "chain": 0, "blast": 0.0, "crit_bonus": 0.0,
    },
    "uzi": {
        "name": "微型冲锋枪", "rarity": "uncommon",
        "dmg": 6.5, "rate": 0.06, "speed": 800.0, "spread": 9.0, "count": 1,
        "energy": 0.16, "pierce": 0, "behavior": "normal", "radius": 3.0,
        "life": 0.90, "color": Color(0.85, 0.90, 0.70),
        "element": "", "chain": 0, "blast": 0.0, "crit_bonus": 0.0,
    },
    "sawnoff": {
        "name": "双管短喷", "rarity": "uncommon",
        "dmg": 14.0, "rate": 0.95, "speed": 700.0, "spread": 26.0, "count": 8,
        "energy": 1.10, "pierce": 0, "behavior": "normal", "radius": 3.4,
        "life": 0.50, "color": Color(1.00, 0.72, 0.42),
        "element": "", "chain": 0, "blast": 0.0, "crit_bonus": 0.0,
    },
    "poisonbow": {
        "name": "腐蚀弓", "rarity": "uncommon",
        "dmg": 30.0, "rate": 0.28, "speed": 980.0, "spread": 0.8, "count": 1,
        "energy": 0.55, "pierce": 1, "behavior": "normal", "radius": 4.0,
        "life": 1.30, "color": Color(0.66, 0.92, 0.42),
        "element": "poison", "chain": 0, "blast": 0.0, "crit_bonus": 0.05,
    },
    "grenade": {
        "name": "榴弹发射器", "rarity": "rare",
        "dmg": 92.0, "rate": 0.72, "speed": 560.0, "spread": 2.0, "count": 1,
        "energy": 1.60, "pierce": 0, "behavior": "explode", "radius": 8.0,
        "life": 1.50, "color": Color(0.95, 0.72, 0.36),
        "element": "", "chain": 0, "blast": 86.0, "crit_bonus": 0.0,
    },
    "frostcannon": {
        "name": "霜冻炮", "rarity": "rare",
        "dmg": 84.0, "rate": 0.66, "speed": 600.0, "spread": 2.0, "count": 1,
        "energy": 1.50, "pierce": 0, "behavior": "explode", "radius": 9.0,
        "life": 1.40, "color": Color(0.60, 0.90, 1.00),
        "element": "ice", "chain": 0, "blast": 94.0, "crit_bonus": 0.0,
    },
    "shockrifle": {
        "name": "电弧步枪", "rarity": "rare",
        "dmg": 32.0, "rate": 0.22, "speed": 950.0, "spread": 2.0, "count": 1,
        "energy": 0.80, "pierce": 0, "behavior": "chain", "radius": 4.0,
        "life": 1.00, "color": Color(0.70, 0.90, 1.00),
        "element": "shock", "chain": 1, "blast": 0.0, "crit_bonus": 0.0,
    },
    "staff": {
        "name": "奥术法杖", "rarity": "rare",
        "dmg": 20.0, "rate": 0.28, "speed": 480.0, "spread": 6.0, "count": 2,
        "energy": 1.00, "pierce": 0, "behavior": "homing", "radius": 5.0,
        "life": 2.20, "color": Color(0.82, 0.62, 1.00),
        "element": "", "chain": 0, "blast": 0.0, "crit_bonus": 0.0,
    },
    "trishot": {
        "name": "三叉散射", "rarity": "epic",
        "dmg": 26.0, "rate": 0.44, "speed": 800.0, "spread": 14.0, "count": 3,
        "energy": 1.40, "pierce": 0, "behavior": "normal", "radius": 3.4,
        "life": 0.95, "color": Color(0.98, 0.78, 0.50),
        "element": "", "chain": 0, "blast": 0.0, "crit_bonus": 0.0,
    },
    "drill": {
        "name": "穿甲钻头", "rarity": "epic",
        "dmg": 45.0, "rate": 0.26, "speed": 900.0, "spread": 1.5, "count": 1,
        "energy": 1.20, "pierce": 8, "behavior": "normal", "radius": 4.2,
        "life": 1.10, "color": Color(0.95, 0.70, 0.42),
        "element": "", "chain": 0, "blast": 0.0, "crit_bonus": 0.0,
    },
    "starfall": {
        "name": "星陨杖", "rarity": "legendary",
        "dmg": 128.0, "rate": 0.60, "speed": 520.0, "spread": 1.5, "count": 1,
        "energy": 2.80, "pierce": 0, "behavior": "explode", "radius": 10.0,
        "life": 1.50, "color": Color(1.00, 0.62, 0.85),
        "element": "fire", "chain": 0, "blast": 118.0, "crit_bonus": 0.0,
    },
}

# ============================================================
#  角色
#  特长（perk）是四人的第二层差异：同样的强化，底子不一样。
# ============================================================
const CHARACTERS := [
    {
        "id": "knight", "name": "骑士",
        "hp": 130.0, "shield": 50.0, "energy": 100.0, "speed": 228.0,
        "stamina": 120.0,
        "start_weapon": "pistol", "color": Color(0.98, 0.82, 0.40),
        "skill": "charge", "skill_cd": 8.0,
        "skill_name": "无畏冲锋",
        "skill_desc": "向前高速突进，期间免疫伤害，撞到敌人造成 45 点伤害",
        "tag": "高血量 · 硬抗",
        "perk": {"armor": 0.08},
        "perk_desc": "重甲：受到伤害 -8%",
    },
    {
        "id": "mage", "name": "法师",
        "hp": 80.0, "shield": 70.0, "energy": 150.0, "speed": 212.0,
        "stamina": 110.0,
        "start_weapon": "laser", "color": Color(0.62, 0.72, 1.00),
        "skill": "nova", "skill_cd": 6.5,
        "skill_name": "奥术新星",
        "skill_desc": "向四周炸开 26 发奥术弹，每发 20 点伤害",
        "tag": "高能量 · 爆发",
        "perk": {"energy_regen": 1.35},
        "perk_desc": "法力涌动：能量回复 +35%",
    },
    {
        "id": "assassin", "name": "刺客",
        "hp": 90.0, "shield": 30.0, "energy": 110.0, "speed": 272.0,
        "stamina": 140.0,
        "start_weapon": "smg", "color": Color(0.55, 0.95, 0.85),
        "skill": "blink", "skill_cd": 5.0,
        "skill_name": "影袭",
        "skill_desc": "瞬移到准星方向，落地引发 60 点范围爆炸",
        "tag": "高机动 · 脆皮",
        "perk": {"crit": 0.08},
        "perk_desc": "致命：暴击率 +8%",
    },
    {
        "id": "engineer", "name": "工程师",
        "hp": 100.0, "shield": 60.0, "energy": 120.0, "speed": 220.0,
        "stamina": 120.0,
        "start_weapon": "rifle", "color": Color(0.95, 0.65, 0.45),
        "skill": "turret", "skill_cd": 11.0,
        "skill_name": "部署炮台",
        "skill_desc": "放一座自动索敌炮台，持续 12 秒，每秒 4 发",
        "tag": "阵地战 · 持续输出",
        "perk": {"turret": 1.30},
        "perk_desc": "工程学：炮台伤害 +30%",
    },
]

# ============================================================
#  敌人
#  behavior: chase / ranged / charge / explode / snipe / orbit / summon / ward / hex / tank
# ============================================================
const ENEMIES := {
    "warden": {
        "name": "结盾者", "hp": 68.0, "speed": 74.0, "radius": 15.0, "dmg": 7.0,
        "color": Color(0.45, 0.82, 0.98), "behavior": "ward",
        "gold": 13, "min_floor": 2, "weight": 12,
    },
    "hexer": {
        "name": "咒缚者", "hp": 76.0, "speed": 66.0, "radius": 16.0, "dmg": 7.0,
        "color": Color(0.72, 0.52, 0.96), "behavior": "hex",
        "gold": 14, "min_floor": 3, "weight": 10,
    },
    "slime": {
        "name": "黏液怪", "hp": 34.0, "speed": 100.0, "radius": 14.0, "dmg": 8.0,
        "color": Color(0.88, 0.35, 0.35), "behavior": "chase",
        "gold": 6, "min_floor": 1, "weight": 30,
    },
    "shooter": {
        "name": "射手", "hp": 30.0, "speed": 72.0, "radius": 14.0, "dmg": 6.0,
        "color": Color(0.72, 0.45, 0.95), "behavior": "ranged",
        "gold": 8, "min_floor": 1, "weight": 26,
    },
    "rusher": {
        "name": "冲锋兵", "hp": 50.0, "speed": 114.0, "radius": 16.0, "dmg": 13.0,
        "color": Color(0.98, 0.55, 0.25), "behavior": "charge",
        "gold": 10, "min_floor": 1, "weight": 20,
    },
    "bomber": {
        "name": "自爆虫", "hp": 26.0, "speed": 152.0, "radius": 13.0, "dmg": 28.0,
        "color": Color(0.95, 0.85, 0.30), "behavior": "explode",
        "gold": 9, "min_floor": 1, "weight": 16,
    },
    "sniper": {
        "name": "狙击手", "hp": 36.0, "speed": 62.0, "radius": 15.0, "dmg": 19.0,
        "color": Color(0.55, 0.85, 1.00), "behavior": "snipe",
        "gold": 12, "min_floor": 2, "weight": 14,
    },
    "orbit": {
        "name": "游走者", "hp": 42.0, "speed": 132.0, "radius": 14.0, "dmg": 9.0,
        "color": Color(0.85, 0.55, 0.95), "behavior": "orbit",
        "gold": 11, "min_floor": 2, "weight": 14,
    },
    "summoner": {
        "name": "召唤者", "hp": 52.0, "speed": 58.0, "radius": 17.0, "dmg": 7.0,
        "color": Color(0.60, 0.90, 0.60), "behavior": "summon",
        "gold": 16, "min_floor": 2, "weight": 9,
    },
    "tank": {
        "name": "重甲兵", "hp": 135.0, "speed": 56.0, "radius": 22.0, "dmg": 17.0,
        "color": Color(0.60, 0.62, 0.72), "behavior": "tank",
        "gold": 18, "min_floor": 2, "weight": 12,
        "armor": 0.15,
    },
}

# 元素中文名：淬炼提示、结算统计都要用
const ELEMENT_NAME := {"fire": "火", "ice": "冰", "shock": "电", "poison": "毒"}

# v21 契约房：一把不刷怪的奇数房，三块契约石各自拿一个明确代价换一份收益。
# 代价写成“扣现有生命 / 本层敌人变强”，收益写成“永久属性 / 现金”，
# 这样每一签都是当下能感知、且能被测试断言的一次取舍。
const PACTS := [
    {
        "id": "blood",
        "kind": "pact_blood",
        "name": "血契",
        "cost": "-40% 现有生命",
        "gain": "伤害 +25%",
        "note": "血不足 25% 时石头不认",
        "color": Color(0.95, 0.32, 0.36),
    },
    {
        "id": "iron",
        "kind": "pact_iron",
        "name": "铁契",
        "cost": "敌血 +40% / 伤害 +12%",
        "gain": "+95 金币",
        "note": "钱当场到手，本层余下房间变硬",
        "color": Color(0.76, 0.78, 0.88),
    },
    {
        "id": "wind",
        "kind": "pact_wind",
        "name": "风契",
        "cost": "敌移速 +28%",
        "gain": "移速 +8% / 射速 +6%",
        "note": "本层敌人提速，永久属性归自己",
        "color": Color(0.45, 0.86, 0.95),
    },
]

# 精英词缀：同一只精英，这一局可能是冲锋手，也可能是移动堡垒
const AFFIXES := {
    "swift": {"name": "迅捷", "color": Color(0.52, 0.96, 0.55)},
    "armored": {"name": "铁壁", "color": Color(0.62, 0.76, 1.00)},
    "volatile": {"name": "爆裂", "color": Color(1.00, 0.56, 0.30)},
    "regen": {"name": "再生", "color": Color(0.58, 0.96, 0.78)},
    "shielded": {"name": "结盾", "color": Color(0.55, 0.86, 1.00)},
    "leech": {"name": "吸血", "color": Color(0.90, 0.30, 0.44)},
    "venom": {"name": "剧毒", "color": Color(0.58, 0.96, 0.40)},
    "split": {"name": "分裂", "color": Color(1.00, 0.82, 0.36)},
    "warp": {"name": "迁跃", "color": Color(0.78, 0.60, 1.00)},
}

# v18 局外成长：魂火天赋。跨局永久生效，每条三级，价格递增
const META_PERKS := [
    {
        "id": "vigor",
        "name": "坚韧",
        "line": "起始生命上限",
        "per": 8.0,
        "max": 3,
        "costs": [60, 140, 260],
        "color": Color(0.94, 0.40, 0.44),
    },
    {
        "id": "edge",
        "name": "锋锐",
        "line": "全武器伤害",
        "per": 0.06,
        "max": 3,
        "costs": [80, 170, 300],
        "color": Color(1.00, 0.72, 0.32),
    },
    {
        "id": "greed",
        "name": "贪婪",
        "line": "起始金币 / 金币收益",
        "per": 30.0,
        "max": 3,
        "costs": [50, 120, 220],
        "color": Color(0.44, 0.86, 1.00),
    },
]

# v20 局内悬赏：每层随机挂一条，完成给金币 / 魂火，换层重抽。
# kind 决定埋点：kill=击杀数 · barrel=炸容器 · flawless=清房且不掉血 · speedrun=限时清房
const BOUNTIES := [
    {
        "id": "slaughter",
        "name": "收割",
        "text": "击杀 12 只敌人",
        "kind": "kill",
        "target": 12,
        "gold": 45,
        "soul": 0,
        "color": Color(0.96, 0.52, 0.36),
    },
    {
        "id": "demolition",
        "name": "拆家",
        "text": "炸掉 2 个容器",
        "kind": "barrel",
        "target": 2,
        "gold": 30,
        "soul": 0,
        "color": Color(1.00, 0.74, 0.34),
    },
    {
        "id": "flawless",
        "name": "无伤",
        "text": "清 2 间房且本层不掉血",
        "kind": "flawless",
        "target": 2,
        "gold": 40,
        "soul": 6,
        "color": Color(0.52, 0.92, 0.72),
    },
    {
        "id": "speedrun",
        "name": "极速",
        "text": "75 秒内清 2 间房",
        "kind": "speedrun",
        "target": 2,
        "limit": 75.0,
        "gold": 35,
        "soul": 4,
        "color": Color(0.46, 0.80, 1.00),
    },
]

# 一局结束的魂火结算：层数打底，击杀补零头，评级再加一档
const SOUL_GRADE_BONUS := {"S": 26, "A": 16, "B": 9, "C": 4, "D": 0}

static func soul_reward(kills: int, floor_index: int, grade: String) -> int:
    var base: int = floor_index * 8 + int(float(kills) * 0.25)
    return base + int(SOUL_GRADE_BONUS.get(grade, 0))

# ============================================================
#  首领
# ============================================================
const BOSSES := {
    1: {"name": "巨像守卫", "hp": 820.0, "radius": 40.0, "gold": 110,
        "color": Color(0.95, 0.35, 0.45)},
    2: {"name": "熔火双子", "hp": 1380.0, "radius": 38.0, "gold": 155,
        "color": Color(1.00, 0.52, 0.25)},
    3: {"name": "深渊之眼", "hp": 2300.0, "radius": 46.0, "gold": 250,
        "color": Color(0.70, 0.35, 1.00)},
}

# ============================================================
#  强化池
# ============================================================
const UPGRADES := [
    {"id": "dmg", "name": "锋利弹头", "desc": "全部伤害 +20%", "tag": "attack"},
    {"id": "rate", "name": "快速扳机", "desc": "射速 +18%", "tag": "attack"},
    {"id": "speed", "name": "轻装", "desc": "移动速度 +12%", "tag": "mobility"},
    {"id": "max_hp", "name": "强健体魄", "desc": "生命上限 +30，并回复 30", "tag": "survive"},
    {"id": "shield", "name": "能量护盾", "desc": "护盾上限 +25，并立即充满", "tag": "survive"},
    {"id": "energy", "name": "扩容弹匣", "desc": "能量上限 +35，并立即充满", "tag": "special"},
    {"id": "energy_regen", "name": "能量循环", "desc": "能量回复速度 +60%", "tag": "special"},
    {"id": "crit", "name": "致命弱点", "desc": "暴击率 +12%", "tag": "attack"},
    {"id": "crit_dmg", "name": "处决", "desc": "暴击伤害 +60%", "tag": "attack"},
    {"id": "bullet_speed", "name": "高速弹道", "desc": "子弹速度 +25%", "tag": "attack"},
    {"id": "bullet_size", "name": "重型弹体", "desc": "子弹体积 +30%，更容易命中", "tag": "attack"},
    {"id": "lifesteal", "name": "嗜血", "desc": "每次击杀回复 3 点生命", "tag": "survive"},
    {"id": "skill_cd", "name": "超频", "desc": "技能冷却 -22%", "tag": "mobility"},
    {"id": "pierce", "name": "穿甲", "desc": "所有子弹额外穿透 1 个敌人", "tag": "attack"},
    {"id": "explode_kill", "name": "连锁爆破", "desc": "击杀敌人时引发小范围爆炸", "tag": "special"},
    {"id": "armor", "name": "减震装甲", "desc": "受到的伤害 -12%", "tag": "survive"},
    {"id": "multishot", "name": "分裂弹道", "desc": "每次射击额外发射 1 发子弹", "tag": "attack"},
    {"id": "vampire", "name": "吸能", "desc": "暴击时回复 2 点生命", "tag": "survive"},
    # v7：元素流派，让“这把枪”决定“这条线”
    {"id": "burn_up", "name": "火种", "desc": "燃烧伤害 +70%，燃烧持续 +1 秒", "tag": "attack"},
    {"id": "ice_up", "name": "霜心", "desc": "冰冻时长 +45%，冻结目标受伤 +15%", "tag": "special"},
    {"id": "poison_up", "name": "毒囊", "desc": "中毒可叠 4 层，毒伤 +35%", "tag": "special"},
    {"id": "shock_up", "name": "雷引", "desc": "感电连锁 +1 个目标，连锁伤害 +15%", "tag": "attack"},
    {"id": "shield_burst", "name": "反冲装甲", "desc": "护盾破碎冲击伤害 +80%，范围 +30%", "tag": "survive"},
]

# 强化的四个流派：同系每凑满 3 个给一次额外奖励
const TAG_NAMES := {
    "attack": "火力", "survive": "生存", "mobility": "机动", "special": "特化",
}
const TAG_COLORS := {
    "attack": Color(1.00, 0.52, 0.42),
    "survive": Color(0.50, 0.88, 0.62),
    "mobility": Color(0.55, 0.82, 1.00),
    "special": Color(0.82, 0.62, 1.00),
}
const SET_NAMES := {
    "attack": "火力共鸣：伤害 +10%",
    "survive": "生存共鸣：护盾 +20 并充满",
    "mobility": "机动共鸣：移速 +8%",
    "special": "特化共鸣：能量 +25 并充满",
}

# v14：楼层词缀。每层开局抽一条，把“这一层”变成有性格的关卡而不是纯数值堆叠
# 字段：enemy_dmg / gold / drop / enemy_hp / enemy_speed / energy 都是乘算倍率
const FLOOR_MODS := [
    {"id": "calm", "name": "死寂", "desc": "敌人伤害 -12%　金币 -15%",
        "color": Color(0.62, 0.72, 0.92), "enemy_dmg": 0.88, "gold": 0.85,
        "drop": 1.0, "enemy_hp": 1.0, "enemy_speed": 1.0, "energy": 1.0, "chest_epic": false},
    {"id": "blood", "name": "血月", "desc": "敌人伤害 +22%　金币 +35%",
        "color": Color(1.00, 0.40, 0.40), "enemy_dmg": 1.22, "gold": 1.35,
        "drop": 1.0, "enemy_hp": 1.0, "enemy_speed": 1.0, "energy": 1.0, "chest_epic": false},
    {"id": "swift", "name": "疾风", "desc": "敌人移速 +15%　掉落 +15%",
        "color": Color(0.52, 0.90, 1.00), "enemy_dmg": 1.0, "gold": 1.0,
        "drop": 1.15, "enemy_hp": 1.0, "enemy_speed": 1.15, "energy": 1.0, "chest_epic": false},
    {"id": "goldrush", "name": "金潮", "desc": "金币 +55%　敌人血量 +15%",
        "color": Color(1.00, 0.84, 0.42), "enemy_dmg": 1.0, "gold": 1.55,
        "drop": 1.0, "enemy_hp": 1.15, "enemy_speed": 1.0, "energy": 1.0, "chest_epic": false},
    {"id": "famine", "name": "荒芜", "desc": "掉落 -45%　宝箱必出史诗以上",
        "color": Color(0.66, 0.58, 0.44), "enemy_dmg": 1.0, "gold": 1.0,
        "drop": 0.55, "enemy_hp": 1.0, "enemy_speed": 1.0, "energy": 1.0, "chest_epic": true},
    {"id": "arcane", "name": "奥能潮汐", "desc": "能量回复 +70%　敌人血量 +10%",
        "color": Color(0.72, 0.56, 1.00), "enemy_dmg": 1.0, "gold": 1.0,
        "drop": 1.0, "enemy_hp": 1.10, "enemy_speed": 1.0, "energy": 1.70, "chest_epic": false},
    {"id": "hunt", "name": "猎杀", "desc": "敌人伤害 +8%　移速 +10%　金币 +45%",
        "color": Color(1.00, 0.62, 0.30), "enemy_dmg": 1.08, "gold": 1.45,
        "drop": 1.0, "enemy_hp": 1.0, "enemy_speed": 1.10, "energy": 1.0, "chest_epic": false},
]


static func upgrade_tag(id: String) -> String:
    for u in UPGRADES:
        if str(u["id"]) == id:
            return str(u.get("tag", "special"))
    return "special"


static func tag_name(tag: String) -> String:
    return str(TAG_NAMES.get(tag, "特化"))


static func tag_color(tag: String) -> Color:
    return TAG_COLORS.get(tag, Color.WHITE)

# ============================================================
#  工具
# ============================================================

static func rarity_color(id: String) -> Color:
    return RARITY_COLOR.get(id, Color.WHITE)


## 枪的价格只由稀有度决定，商店与刷新共用同一套
static func weapon_price(rarity: String) -> int:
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


## 表内 DPS（不含元素、不含溅射），只用来给玩家一个横向对比
static func weapon_dps(id: String) -> float:
    var w: Dictionary = WEAPONS.get(id, {})
    if w.is_empty():
        return 0.0
    return float(w["dmg"]) * float(w["count"]) / maxf(0.02, float(w["rate"]))


## 按权重随机抽一个武器 id
static func random_weapon_id(max_rarity_index := 4) -> String:
    var order := ["common", "uncommon", "rare", "epic", "legendary"]
    var pool: Array = []
    for wid in WEAPONS.keys():
        var w: Dictionary = WEAPONS[wid]
        var idx: int = order.find(w["rarity"])
        if idx >= 0 and idx <= max_rarity_index:
            var weight: int = RARITY_WEIGHT.get(w["rarity"], 1)
            for i in weight:
                pool.append(wid)
    if pool.is_empty():
        return "pistol"
    return pool[randi() % pool.size()]
