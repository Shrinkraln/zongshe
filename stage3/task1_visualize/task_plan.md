# Task Plan: 无MCU条件下的今日动手课四步 + task1_visualize 交付

## Goal
在无 MCU（ESP32-S3 脑干层缺位）条件下，按任务单完成今日动手环节四步（唤醒→复活→签核→画图，共约95分钟）。本 session 产出：契约实测签核表（/scan 实测 + /odom /imu 仿真替代并标注来源）、三层架构图（无MCU版）、现场执行清单；现场实测由用户在课上完成。

## Current Phase
Phase 5（现场执行，待课上用户执行）

## Phases

### Phase 1: 任务解析与无MCU约束梳理
- [x] OCR 解析任务单 PNG（四步：唤醒/复活/签核/画图，共约95分钟）
- [x] 梳理无 MCU 影响面：micro-ROS Agent 不启动、/odom /imu 无硬件源、雷达 USB 串口直连不受影响
- [x] 确认关键口径（用户答复）：odom/imu 用 Gazebo 仿真替代并标注来源；交付=签核表+三层图；树莓派不在线→先准备材料
- [x] 环境盘点：本机有 ROS2 humble，无 Gazebo 可执行/无 docker/无 conda → 仿真替代项本机无法预跑，数值现场填
- [x] 创建规划三文件
- **Status:** complete

### Phase 2: 制作契约实测签核表（无MCU口径）
- [ ] 表结构：检查项 | 命令 | 期望值 | 实测值 | 来源/口径 | 判定
- [ ] /scan 行：实测口径（USB 串口雷达，期望约 5.5Hz）
- [ ] /odom /imu 行：仿真替代口径（Gazebo turtlebot4 + ros_gz_bridge），来源标注
- [ ] 唤醒项（ping/ssh/ros2 doctor/topic list 为空）
- [ ] 异常定位速查（波特率/USB权限/串口枚举）
- [x] 组内双人签字栏
- **Status:** complete

### Phase 3: 绘制三层架构图（无MCU版）
- [ ] 节点归属：云端 LLM/VLM | 树莓派 ROS2 | ESP32-S3（虚线=缺位）| RPLidar USB 直连树莓派
- [ ] 话题流向：/scan（雷达→树莓派）、/odom /imu（正常=MCU→Agent→树莓派，缺位→仿真替代）、/cmd_vel（teleop→MCU电机，缺位→断开）
- [x] 输出 SVG（可单独交付、可嵌入报告）
- **Status:** complete

### Phase 4: 现场执行清单
- [ ] 唤醒上位机命令（ping/ssh/ros2 doctor/topic list）
- [ ] 雷达 USB 串口接入与 /scan 实测命令（dmesg/ttyUSB/rplidar_node/echo/hz）
- [ ] 仿真替代命令（stage2: track_lidar.sdf + ros_gz_bridge /scan /odom /imu + hz）
- [x] 异常定位速查
- **Status:** complete

### Phase 5: 现场执行（课上，用户执行）
- [ ] 唤醒上位机 ~15min：按清单 ssh/doctor/topic 清空，记录现象
- [ ] 复活S1 ~25min：雷达接入→/scan；odom/imu 走仿真；teleop 仅签 /cmd_vel 发布侧（电机由 MCU 驱动，架空轮子确认）
- [ ] 签核 ~30min：hz/echo 逐项填表（仿真行标注来源）、异常定位修复、双人签字
- **Status:** pending

### Phase 6: 交付与提交
- [ ] 交付物检查：签核表 + 三层图 + 执行清单
- [ ] git 提交（stage3 当前 untracked）
- **Status:** pending

### Phase 7: 代码笔记审查（stage1/stage2 命令与流程核对）
- [x] 逐条核对 stage1_mid.md（micro_ros_setup / agent 编译与启动流程）
- [x] 逐条核对 pc_agent_mcu.md（目录结构/docker/串口设备名）
- [x] 逐条核对 logs/260327.md（ros_gz_bridge 命令与 world name 说法）
- [x] 以官方 humble 分支脚本源码 + micro-ROS-Agent README/main.cpp 为准，12 条中 3 条❌、2 条⚠️（详见 findings.md）
- [x] 据审查结果修正《现场执行清单》agent 一节（官方 create/build 流程，标注 create_agent_ws.sh udp 误用）
- **Status:** complete

### Phase 8: ESP32 侧 micro-ROS 环境搭建指南（从零）
- [x] 核对官方 esp32 配置脚本（create/configure/build/flash，IDF 版本与 S3 支持）——关键发现：官方 esp32 配置用 IDF v4.1，**不支持 S3**
- [x] 产出《ESP32_microROS环境搭建_从零.md》：路线A（经典 ESP32·micro_ros_setup）+ 路线B（S3·micro_ros_espidf_component）+ Agent + 常见坑
- [x] 环境隔离说明（官方 README 明示：IDF 与 ROS2 分终端，不混 source）
- **Status:** complete

### Phase 9: MCU 固件与配套脚本（可烧录程序）
- [x] 以官方 int32_publisher 例程为骨架，编写自己的固件工程（简单数据传输：计数器话题 microros_status，注释留 odom/imu 扩展位）
- [x] 配套脚本 6 个：setup_idf / build / flash / monitor / run_agent / verify（环境隔离内置，语法校验通过）
- [x] sdkconfig.defaults（esp32s3 目标 + 官方例程默认值）与 idf_component.yml（humble=^22.0.0）
- [x] README（用法、传输路线、环境隔离、odom/imu 扩展、常见坑）
- **Status:** complete

### Phase 10: 本机安装全部所需环境
- [x] 检查：sudo 需密码；python3-venv **缺失**（IDF 安装硬依赖）；不在 dialout 组；rosdep 已初始化；colcon 已有
- [x] 系统依赖（apt：python3-venv/gperf/ninja-build/ccache/dfu-util 已装）+ dialout 组已加（历经：jammy-updates 源缺失 → 补源 → update+install 完成）
- [x] ESP-IDF v5.4 克隆（第一次全量克隆网络中断失败 → 改用浅克隆 --depth 1 + 3 次重试，后台 bhkmjwevi 进行中）→ install.sh 待克隆完成后执行
- [x] micro_ros_setup + Agent 编译（后台 b5hp71y6z）
- [x] 代码管理：mcu_firmware/.gitignore（build/ managed_components/ sdkconfig）；工具链全部装在 ~/ 下不碰仓库
- [ ] 验证：idf.py --version / agent 可用
- [ ] 端到端验证：用 scripts/02_build.sh 编译 mcu_firmware
- **Status:** in_progress

## Key Questions
1. ~~odom/imu 签核口径~~ → 已定：Gazebo 仿真替代 + 标注来源
2. ~~交付范围~~ → 已定：签核表 + 三层图（+执行清单辅助）
3. ~~上位机在线？~~ → 已定：树莓派不在线，先准备材料，现场执行
4. ~~micro_ros_agent 是自己写的还是 ROS2 自带？~~ → 已答：官方开源包自编译；且笔记需审查（Phase 7）

## Decisions Made
| Decision | Rationale |
|----------|-----------|
| 规划文件放于 stage3/task1_visualize/ | 本任务工作目录 |
| /odom /imu 签核口径=仿真替代+标注来源 | 用户确认；完成签核流程且不谎称硬件实测 |
| 交付=签核表+三层图（+现场执行清单） | 用户确认 |
| 树莓派不在线 → 本 session 准备材料 | 用户确认；现场步骤写成清单交付 |
| 无 MCU 时雷达仍走 USB 串口直连实测 | 任务单写明"雷达经USB转串口临时接入"，独立于 MCU |
| 不启动 micro-ROS Agent | 无 MCU 时 Agent 无串口对端，启动无意义 |
| OCR 用 rapidocr_onnxruntime | 本机无 tesseract，Read 工具不支持显示图片 |

## Errors Encountered
| Error | Attempt | Resolution |
|-------|---------|------------|
| Read 工具无法显示任务单 PNG/JPEG（[Unsupported Image]） | 1 | 改用 OCR（rapidocr_onnxruntime）成功提取任务单全文 |
| 本机无 Gazebo 可执行文件 | 1 | 仿真替代项改为：清单给出启动命令+期望值，实测值现场填 |

## Notes
- 每阶段完成后更新状态；决策前重读本文件
- 签核表与三层图是当堂验收物
- 雷达正式走线、udev 固定命名、一键 launch 属第2课，今天只求"看得见数据"
- 建议分工：一人操作、一人记录实测值与现象
