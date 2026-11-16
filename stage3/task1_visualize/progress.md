# Progress Log

## Session: 2026-08-31

### Phase 1: 任务解析与无MCU约束梳理
- **Status:** complete
- **Started:** 2026-08-31 ~15:40
- Actions taken:
  - 读取任务单 PNG（截图 2026-08-31 15-38-47.png）失败：Read 工具返回 [Unsupported Image]（PNG 与转换后的 JPEG、缩小版均不行）
  - 检查本机 OCR 环境：无 tesseract → 尝试 pip 安装 rapidocr_onnxruntime（首次 8s 超时，延长超时后成功）
  - OCR 成功提取任务单全文：四步（唤醒上位机 / 复活S1本体 / 契约实测签核 / 画三层图），共约95分钟
  - 阅读 stage1/pc_agent_mcu.md、stage1_mid.md：确认 PC + ESP32-S3 经 micro-ROS Agent(USB串口) 架构，/odom /imu 由 MCU 发布
  - 盘点 stage2 仿真资产（4 个 test 目录 + final）与 logs/260327.md 中的 bridge/robot_state_monitor 用法
  - 通读审计看板 HTML 设计稿：确认三层健康度中脑干=ESP32-S3，其指标（/odom 49.8Hz 等）在无 MCU 时不可得
  - 梳理无 MCU 影响面：Agent 不启动、odom/imu 无硬件源、雷达 USB 直连不受影响、teleop 视电机驱动归属
  - 环境盘点：本机有 /opt/ros/humble；无 Gazebo 可执行文件/无 docker/无 conda → 仿真替代项无法本机预跑
  - 向用户确认三项口径：odom/imu 仿真替代+标注来源 ✓；交付=签核表+三层图 ✓；树莓派不在线→先准备材料 ✓
- Files created/modified:
  - task_plan.md（创建并随口径更新）
  - findings.md（创建）
  - progress.md（创建）

### Phase 2-4: 材料制作（签核表 + 三层图 + 执行清单）
- **Status:** complete
- Actions taken:
  - 制作《契约实测签核表_无MCU.md》：唤醒 4 项 + 话题签核 7 行（/scan 实测、/odom /imu /scan(仿真) 仿真替代并标注来源、/cmd_vel 仅发布侧、Agent/固件项 N/A）+ 异常速查表 + 双人签字栏
  - 绘制《三层架构图_无MCU.svg》：三机归属（云端/树莓派/ESP32-S3 虚线缺位 + RPLidar 本体），话题流向（/scan 实测链路、/odom /imu 正常路径断开→仿真替代、/cmd_vel 断开、指令/证据未启用），含图例
  - 编写《现场执行清单.md》：唤醒命令、雷达 USB 接入与 /scan 实测、Gazebo 仿真替代（stage2 track_lidar.sdf + bridge）、签核画图步骤
- Files created/modified:
  - 契约实测签核表_无MCU.md（创建）
  - 三层架构图_无MCU.svg（创建）
  - 现场执行清单.md（创建）

### Phase 7: 代码笔记审查
- **Status:** complete
- Actions taken:
  - 拉取 micro_ros_setup humble 分支 4 个官方脚本（create_agent_ws / create_firmware_ws / configure_firmware / build_agent）逐条核对
  - 拉取 micro-ROS-Agent humble README 与 micro_ros_agent/src/main.cpp 核对运行时 CLI
  - 审查结论：12 条中 3❌（create_agent_ws.sh udp 误用、pc_agent_mcu 路径自相矛盾、docker start --network 无效）+ 2⚠️（手动 colcon 代替 build_agent.sh、波特率需与固件一致）+ 7✅
  - 官方已知问题：docker 串口偶发丢包、snap 串口有问题 → 源码编译最稳
  - 按官方流程修正《现场执行清单》agent 一节
- Files created/modified:
  - findings.md（新增「笔记审查结果」章节）
  - 现场执行清单.md（agent 一节改为官方 create/build 流程）

### Phase 8: ESP32 侧 micro-ROS 环境搭建指南（从零）
- **Status:** complete
- Actions taken:
  - 拉取 micro_ros_setup humble 的 esp32 create/configure/build/flash.sh + board.repos 核对
  - 关键发现：官方 esp32 配置克隆 ESP-IDF **v4.1**，v4.1 无 esp32s3 目标 → S3 板子必须走 micro_ros_espidf_component（IDF 5.4+，官方支持 S3）——为 stage1"烧录无法进入串口"提供了合理解释
  - 拉取 micro_ros_espidf_component humble 分支 README + Kconfig.projbuild + 例程核对：humble=22.x.y、IDF venv 内 pip 依赖、WLAN/UART 传输选项、官方"干净 shell"警告
  - 产出《ESP32_microROS环境搭建_从零.md》（路线A/B 命令全集 + Agent + 常见坑）
- Files created/modified:
  - ESP32_microROS环境搭建_从零.md（创建）
  - findings.md（新增「ESP32 侧环境搭建核查」章节）
  - task_plan.md（Phase 8 完成）

### Phase 9: MCU 固件与配套脚本（可烧录程序）
- **Status:** complete
- Actions taken:
  - 拉取官方 micro_ros_espidf_component humble 分支 int32_publisher 例程全部文件（main.c/CMakeLists/idf_component.yml/sdkconfig.defaults）作 API 骨架
  - 编写 mcu_firmware 工程：main.c 发布 std_msgs/Int32 @ microros_status（1Hz，节点 s1_brainstem），含 /odom /imu 扩展 TODO；sdkconfig.defaults 默认 esp32s3；组件依赖 ^22.0.0
  - 编写 6 个脚本（环境隔离内置：IDF 脚本 source IDF、Agent/验证脚本 source ROS2），bash -n 语法全部通过，chmod +x
  - 修正 main.c 头文件：spi_flash_get_chip_size 用 esp_spi_flash.h（IDF 5.x）
- Files created/modified:
  - mcu_firmware/{CMakeLists.txt, sdkconfig.defaults, README.md}
  - mcu_firmware/main/{main.c, CMakeLists.txt, idf_component.yml}
  - mcu_firmware/scripts/{01_setup_idf,02_build,03_flash,04_monitor,05_run_agent,06_verify}.sh

### Phase 10: 本机安装全部所需环境
- **Status:** in_progress
- **Started:** 2026-08-31 ~16:30
- Actions taken:
  - 环境体检：sudo 需密码；python3-venv 未装（IDF 硬依赖）；用户不在 dialout 组；rosdep 已初始化；colcon=/usr/bin/colcon
  - 代码管理：工具链统一装 ~/ 下（~/esp、~/uros_ws，仓库外）；mcu_firmware/.gitignore 忽略 build//managed_components/sdkconfig
  - 后台启动 ESP-IDF v5.4 递归克隆（任务 bbs2ftady）；后台启动 micro_ros_setup 安装+Agent 编译（任务 b5hp71y6z）
  - 请用户用 `!` 执行 sudo：apt 依赖（python3-venv 等）+ dialout 组 —— 待执行
  - 后台任务 b5hp71y6z 完成：micro_ros_setup 编译通过；Agent（micro-ROS-Agent + micro_ros_msgs）克隆并编译成功（2 包 22.6s）；rosdep 全部满足（未触发 sudo）
  - 验证：`ros2 run micro_ros_agent micro_ros_agent --help` 正常输出（udp4/udp6/tcp4/tcp6/canfd/serial/... 传输列表）✓
  - ESP-IDF 克隆（bbs2ftady）进行中（~131M，未完成）
- Files created/modified:
  - mcu_firmware/.gitignore（创建）

### Phase 5: 现场执行（课上，用户执行）
- **Status:** pending
- Actions taken:
  -

### Phase 6: 交付与提交
- **Status:** pending
- Actions taken:
  -

## Test Results
| Test | Input | Expected | Actual | Status |
|------|-------|----------|--------|--------|
| Read 工具读 PNG | 截图*.png | 显示图片 | [Unsupported Image] | ✗ |
| rapidocr OCR | 任务单截图 | 提取中文全文 | 置信度 0.929~1.0 全文成功 | ✓ |
| 本机 Gazebo 预跑仿真 | — | 预填仿真替代行 | 无 gazebo/ign 可执行 → 改为现场填 | ✗→改方案 |

## Error Log
| Timestamp | Error | Attempt | Resolution |
|-----------|-------|---------|------------|
| 2026-08-31 ~15:41 | Read 工具 [Unsupported Image] | 1 | 改用 rapidocr_onnxruntime OCR |
| 2026-08-31 ~15:43 | pip download 超时(8s) | 1 | 延长超时重新安装，成功 |
| 2026-08-31 ~15:50 | 本机无 Gazebo 可执行文件 | 1 | 签核表仿真行留空现场填，清单给全命令 |
| 2026-08-31 ~17:05 | apt: python3-venv 与 python3(22.04.1) 版本依赖冲突 | 1 | 根因=缺 jammy-updates 源；用户按补源命令执行中 |
| 2026-08-31 ~17:05 | 用户首轮 sudo 只装 3 个包（apt 历史可见） | 1 | dpkg 逐包核对剩余缺失，给出补齐命令 |
| 2026-08-31 ~17:50 | ESP-IDF 全量克隆网络中断（curl 56 GnuTLS recv error / RPC 失败） | 1 | git postBuffer 500M + 浅克隆 --depth 1 + 3 次重试（后台 bhkmjwevi） |
| 2026-08-31 ~17:50 | apt-get update 首次未生效（lists 无 jammy-updates） | 1 | 用户重跑 update 成功（33 个 lists），install 全部完成 |
| 2026-08-31 ~18:00 | 浅克隆成功：ESP-IDF v5.4 @ 67c1de1e（607M，含子模块） | — | 启动 install.sh esp32s3（后台 b21q1hj9q） |
| 2026-08-31 ~18:10 | install.sh 静默失败（工具 0 个）+ ./idf.py 127 | 1 | 根因：IDF_GITHUB_ASSETS 多写 https:// 致下载失败 + v5.4 的 idf.py 在 tools/ 下；改正后重跑（后台 bnvbhto15，日志 /tmp/idf_install.log） |

## 5-Question Reboot Check
| Question | Answer |
|----------|--------|
| Where am I? | 材料制作完成（Phase 2-4），待现场执行（Phase 5） |
| Where am I going? | 现场执行 → 交付与 git 提交 |
| What's the goal? | 无MCU条件下完成今日动手课四步，产出签核表+三层图并与审计看板衔接 |
| What have I learned? | 见 findings.md（OCR 全文、stage1/2 架构、无MCU影响面、环境盘点） |
| What have I done? | 见本文件 Phase 1-4 |

---
*每个阶段完成后更新；错误立即记录*
