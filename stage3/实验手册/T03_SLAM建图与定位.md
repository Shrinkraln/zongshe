# T03 · SLAM 建图与定位（task3 · PPT_III-C03）

**交付能力**：机器人有"地图"（.pgm/.yaml 两件套，后续导航的地基）和"我在哪"（AMCL 位姿）。
这是整个项目的第一块地基——地图是产品资产，丢了它导航无从谈起。

## 环境搭建

```bash
# ROS 2 Humble 依赖（本机已核实）：
dpkg -l | grep -E "ros-humble-(slam-toolbox|nav2|rviz2|teleop|tf2-tools)"   # 全家桶齐
python3 -c "import websocket"    # 平台桥接依赖
# 目录准备
mkdir -p $SIM/config $SIM/maps $SIM/overlays
cp $WS/task3_slamreliance/config/mapper_real.yaml $SIM/config/    # 建图参数（本组已调优）
```

## 终端布局

| 终端 | 角色 | 常驻 |
|---|---|---|
| T1 | 平台端：make_gt_map → nav_gateway（$PLAT） | 是 |
| T2 | 桥接 ros_bridge.py（$PLAT） | 是 |
| T3 | 建图 slam_toolbox（ROS 终端） | 是 |
| T4 | 遥控 teleop | 按需 |
| T5 | 检查/存图/重定位 | 按需 |

## 打通链路

### 1. 起平台（T1）
```bash
cd $PLAT
python3 make_gt_map.py --seed 42 --out $SIM/maps
# 记下回显三样：起点真值 (8.08,6.24) yaw=88°、障碍表、map_gt.pgm SHA256
python3 nav_gateway.py --seed 42 --slip 0.05
# 期望：>>> 静态世界网关: seed=42 slip=0.05 tick=10Hz 起点真值=(8.08,6.24,88°)
```
> `--slip 0.05`＝里程计带漂移（模拟真实车况）；开发调试想先排除里程计因素用 `--slip 0`。

### 2. 桥接（T2/T5）
```bash
# T2（source humble；同机默认连 ws://127.0.0.1:8000/ws，无需 env）
python3 ros_bridge.py                       # 期望：✅ 已成功连接到推理网关！
# T5 验证桥接健康：
ros2 topic list | grep -E "/odom|/scan|/cmd_vel"
ros2 topic hz /odom                          # ≈10 Hz
ros2 topic echo /scan --once | head -20      # 24 个 ranges 值
```

### 3. 建图（T3 + T4 遥控）
```bash
# T3
ros2 launch slam_toolbox online_async_launch.py use_sim_time:=false \
       slam_params_file:=$SIM/config/mapper_real.yaml
# T4 遥控绕场（慢、两圈——第二圈是回环闭合机会）：
ros2 run teleop_twist_keyboard teleop_twist_keyboard
# 键位：i 前进 / j l 原地转 / k 停 / z 降速；"," 后退无效（本体不能倒车）
```
rviz2 可视化（可选）：Fixed Frame=map；Add /scan → **Reliability 改 Best Effort**（不改收不到）；Add /map、TF。
两圈确认：圈 1 场界墙连续铺出成矩形；圈 2 回起点看墙对齐（对齐=回环成功，双线=重影）。

### 4. 建图三判据（T5）
```bash
ros2 topic echo /map --once >/dev/null && echo "地图有数据 ✓"
ros2 run tf2_ros tf2_echo map odom            # 非恒等、随行程变化＝扫描匹配生效
ros2 run tf2_tools view_frames                # frames.pdf：map→odom→base_footprint→{base_link,laser_frame} 四段齐全
```

### 5. 存图（地图资产落盘）
```bash
ros2 run nav2_map_server map_saver_cli -f $SIM/maps/sim_G42_slip005
ls -l $SIM/maps/sim_G42_slip005.*             # .pgm + .yaml 缺一不可
# 按运行参数命名（slip0/slip005）；yaml 内 image 字段同步改；当堂备份
```

### 6. 地图质量自查（对照真值图）
```bash
python3 $WS/task3_slamreliance/compare_maps.py \
       $SIM/maps/map_gt.yaml $SIM/maps/sim_G42_slip005.yaml \
       --out $SIM/overlays/sim_G42_slip005_overlay.png
eog $SIM/overlays/sim_G42_slip005_overlay.png   # 黑=真值，橙=建图
```
判据：场地覆盖率 ≥50% 才算绕完（低于则回去绕完整两圈再存）；按三类缺陷自查——重影（平行双线）/缺口（该有墙没墙）/畸变（鬼影墙、直角不直）。
> 两张图包围盒不同属正常，不能逐像素比——compare_maps.py 已按 resolution+origin 做世界坐标对齐。

### 7. 定位服务（AMCL 重定位）
```bash
ros2 launch nav2_bringup localization_launch.py \
       map:=$SIM/maps/sim_G42_slip005.yaml use_sim_time:=false
# 初始位姿（推荐工具；也可 rviz2 "2D Pose Estimate" 给）：
python3 $WS/task3_slamreliance/set_initial_pose.py --x 8.08 --y 6.24 --yaw-deg 88
# 位姿读取（等 5~10 s 收敛后再读）：
ros2 topic echo /amcl_pose --once
# 独立基准对照（网关真值）：
python3 $WS/task3_slamreliance/truth_probe.py --host 127.0.0.1
```
**工程要点**：系统自报的位姿（/amcl_pose）与独立基准（真值/卷尺）是两把尺——
自报的协方差小 ≠ 误差小（高置信错误）。对产品而言，定位误差直接消耗在导航的膨胀层容错里，量级心里要有数。

## 参数调优（本组实测结论）

`mapper_real.yaml` 关键旋钮（24 线雷达口径）：

| 参数 | 取值 | 说明 |
|---|---|---|
| resolution | 0.05 | 场景尺度与算力折中 |
| minimum_travel_distance/heading | 0.1/0.1 | 插帧密度——墙稀、覆盖 <50% 时先查这里与车速 |
| loop_match_maximum_variance_coarse | 4.0 | 回环方差容忍（漂移大时放宽） |
| loop_search_maximum_distance | 6.0 | 回环搜索半径（给第二圈闭合机会） |
| correlation_search_space_smear_deviation | 0.1 | **硬上限勿超**（karto 校验 [0.005,0.1]，0.25 实测启动即崩） |

处置链：建图慢→降速/降插帧阈值；重影→查里程计漂移（A/B：--slip 0 重跑，干净则漂移归因里程计）、给回环机会；残影→建图清场（行人会被记为鬼影墙）。

## 常见坑

| 症状 | 原因/处理 |
|---|---|
| `✅ 已成功连接`不出现 | 网关没起/端口被占——回查 T1 回显与 `ss -tlnp \| grep 8000` |
| rviz2 收不到 /scan | rviz 默认 Reliable QoS，桥是 Best Effort——Topic 属性改 |
| map→odom 恒等 | 扫描匹配没生效——查 /scan 帧名、use_sim_time |
| 遥控不动 | 网关 2 s 覆盖窗口外＝停车；持续按 i |
| 定位发散 | 桥双实例/初始位姿给错——pkill 重起唯一桥；初始位姿用起点真值 |
| 单腿漂移 0.2–0.5 m | 24 线稀疏雷达下的平台特性，不是故障——实车 LD19 量级不同，两者数据并列时注明 |

## 交付物

- 地图两件套（sim_G42_slip005.pgm/.yaml，已备份）——T04 导航的直接输入
- frames.pdf（TF 树诊断）、叠合对照图、建图参数与出处记录
- 定位误差量级认知（可选：5 点×2 条件采样表——为 T08 审计层"哪里不可信"提供输入）
