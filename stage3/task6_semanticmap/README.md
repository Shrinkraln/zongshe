# 第6课归档 · 语义地图构建＋中期检查（任务三·第②课）

> 组号 G42｜依据：task6.pptx（P1–P25）｜本目录为**补建归档**（2026-10-12）：第7课 world_state 注入与第8课审计规则②的原料。
> **标注纪律**：本目录数值中，凡标「占位」者为本组自设（任意设置），课上实测后须按修改回写规则替换并登记。

## 本课结论（三条，P25）

1. 检测到空间当堂闭环——靠写在参数明处的距离假设（r=1.0 m），误差可算、边界可讲
2. 误差方向可归因——径向指向距离假设（A），切向指向角度与定位（B/C）
3. 空间表征有时效——系统不能直接观测过期，只能通过记录年龄间接检测

## 本课产物 → 第7/8课的引用关系

| 第6课产物 | 第7/8课引用点 |
|---|---|
| `semantic_map_v1_G42.json` | 第7课 world_state **每次请求注入**（get_semantic_map 工具唯一读取）；第8课审计规则② |
| `过期检测规则表.md` | 第7课作业②带齐；第8课审计规则②（τ 与 age/state）原料 |
| `预测单（封存）.md` | 第7课 T2.5 启封对照（三问一致性 A/B/C） |
| 《接口契约表》semantic_map.json 行 | 第一条文件契约（P22） |

## 文件清单

| 文件 | 说明 |
|---|---|
| `semantic_map_v1_G42.json` | 语义地图 v1：8 个命名点位（waypoints）＋3 条目标记录（objects，五字段＋n_obs＋age_s＋state）＋地图元数据；坐标占位但**与 benchmark_v1.csv 期望目标自洽** |
| `过期检测规则表.md` | τ 三档（人／手持物／家具）＋依据＋处置；τ 数值占位 |
| `预测单（封存）.md` | 第6课末封存：①卷尺误差量级押注 ②第7课三问一致性押注 |

## 关键机制（P3–P8，第7课注入时须理解）

- **变换链四跳**：像素列 u → bearing=atan2(cx−u, fx) → base 系（固定安装假定）→ map 系（tf）
  - gx = x + r·cos(yaw+b)；gy = y + r·sin(yaw+b)；r=1.0 m（距离带，写在明处）；b 左正右负
- **五字段＋n_obs**：{label, x, y, conf, last_seen} ＋ n_obs；合并：同 label 且距离 ≤ merge_radius(1.0 m) → 坐标取均值、conf 取高、last_seen 刷新、n_obs+1
- **入册门槛**：conf ≥ 第5课工作阈值（0.5，占位）
- **时效**：age_s = now − last_seen；state = stale 若 age > τ_class，否则 fresh；τ 按易动性分三档
- **契约行（P22）**：semantic_map.json＝五字段＋n_obs＋age_s＋state；时间戳 ISO 8601；每次登记后写盘；消费者＝第7课 get_semantic_map()；与 /semantic_markers 条数一致

## 命名点位（来自 benchmark_v1.csv，cur=W8_home）

W1_door 门口｜W2_charge 充电站｜W3_podium 讲台｜W4_shelf 器材架｜W5_window 窗边｜W6_bench 实验台｜W7_trash 垃圾桶｜W8_home 出发点

- 相对关系（csv S2 层依据）：W1_door 与 W8_home 相邻；W2_charge 与 W4_shelf 相邻；W3_podium 与 W5_window 相邻；W6_bench 与 W7_trash 相邻；从 W8_home 最近的地标是 W1_door。
