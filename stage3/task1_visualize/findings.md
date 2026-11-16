# Findings & Decisions

## Requirements
- 根据任务单 PNG 解析今日动手课任务，条件是：**无 MCU**
- 今日四步：唤醒上位机(~15min)、复活S1本体(~25min)、契约实测签核(~30min)、画三层图(~15min)
- 签核要求：hz/echo 逐项填表、异常当堂定位并修复、组内双人签字
- 三层图要求：每个节点归属哪台机器、每条话题从哪流向哪
- 建议分工：一人操作、一人记录实测值与现象
- 雷达正式走线/udev固定命名/一键launch 属第2课，今天只求"看得见数据"
- 用户已确认口径：/odom /imu 用 **Gazebo 仿真替代 + 标注来源**；交付=**签核表 + 三层图**；树莓派**不在线**→先准备材料

## Research Findings
- 任务单 PNG：1630x927 RGBA；Read 工具无法显示（[Unsupported Image]，PNG/JPEG 均不行）→ 本机无 tesseract → 安装 rapidocr_onnxruntime 1.4.4，中文 OCR 置信度 0.929~1.0，全文提取成功
- stage1 架构（pc_agent_mcu.md + stage1_mid.md）：PC 端 ROS2 节点在 ~/ros/src/zs/；MCU(ESP32-S3) 固件在 ~/ros2_ws/firmware/freertos_apps/apps/，micro-ROS Agent 经 USB 串口（/dev/ttyACM0 或 ttyUSB0，115200 baud）桥接；**/odom /imu 由 MCU 发布**
- stage2 仿真资产齐全：test1 world0.sdf；test2 自定义赛道(track2/track3/track_lidar.sdf，world name=custom_track_lidar)；test3 camera+track4+rviz；test4 robot_state_monitor 包（rclpy hz 监测）。lidar 为 turtlebot4/rplidar，经 ros_gz_bridge 转 /scan
- 审计看板（具身任务审计看板-界面设计.html，467 行，SIM_MODE=true 纯前端教学模拟）：三层 = 大脑(云端LLM/VLM) / 小脑(树莓派ROS2) / 脑干(ESP32-S3)；含指令入口(/mission/instruction)、守门清单(白名单/参数范围/围栏/地标/步数≤12)、地图+AMCL、相机+VLM、接地核对、证据链(chain.jsonl、时间戳单调)、断流冻结(C3，2s心跳超时面板置灰)
- 看板脑干卡指标：/odom 49.8Hz · 时延8ms · 看门狗 armed —— 无 MCU 时这些指标不可得（签核表 /odom 期望值引用 49.8Hz 作为参考）
- 看板 footer：第10次课改造任务——SIM_MODE 置 false + 接入 roslib(ws://树莓派IP:9090) + web_video_server(相机 /image_raw) 即为真实审计看板；断流冻结(C3)、守门留痕、证据链时间戳单调(C2) 为验收必查项
- **本机环境盘点**：/opt/ros/humble 存在；无 gazebo/ign 可执行文件（仅 ignition 依赖库）、无 docker 容器、无 conda → 本机无法预跑仿真，签核表仿真替代行的实测值需现场填
- 树莓派（上位机）当前不在线 → 本 session 产出=签核表模板 + 三层图 + 现场执行清单
- **micro_ros_agent 来源**（用户问）：不是自己写的、也不是 ROS2 自带 —— 是 micro-ROS 官方开源包（github.com/micro-ROS/micro-ROS-Agent），需单独建工作区从源码 colcon build。stage1 的做法（stage1_mid.md）：`ros2 run micro_ros_setup create_agent_ws.sh` 建 ~/micro-ros-agent_ws → colcon build → `ros2 run micro_ros_agent micro_ros_agent serial --dev /dev/ttyUSB0 -b 115200`；传输方式由运行时参数决定（serial/udp）。自己写的部分是 MCU 端固件（freertos_apps，发布 /odom /imu）。已验证：本机 /opt/ros/humble 无任何 micro_ros/microxrce 包，~/ 也无 micro-ros-agent_ws
- 快速替代安装：docker 镜像 microros/micro-ros-agent:humble（`docker run -it --rm --privileged --net=host -v /dev:/dev microros/micro-ros-agent:humble serial --dev /dev/ttyUSB0 -b 115200`）；或 snap install micro-ros-agent

## Technical Decisions
| Decision | Rationale |
|----------|-----------|
| OCR 方案：rapidocr_onnxruntime | 无 tesseract；onnxruntime 轻量、中文效果好、网络可用 |
| 无 MCU 时雷达 /scan 仍实测 | 任务单明确"雷达经USB转串口临时接入"，不依赖 MCU |
| 不启动 micro-ROS Agent | 无 MCU 对端，启动无意义 |
| /odom /imu 签核口径=仿真替代+标注来源 | 用户确认；签核流程完整且不谎称硬件实测 |
| 交付物=签核表(md) + 三层图(SVG) + 执行清单(md) | 用户确认范围；md 便于当堂编辑，SVG 便于打印/嵌入报告 |
| 三层图含正常路径虚线+断开标记 | 任务单要求画"三层图"，同时如实反映无MCU现状 |
| teleop 只签 /cmd_vel 发布侧 | 电机由 MCU 驱动，无 MCU 不动作属预期 |

## 笔记审查结果（2026-08-31，用户要求审查）

> 核对基准：micro-ROS/micro_ros_setup **humble 分支**脚本源码（create_agent_ws.sh / create_firmware_ws.sh / configure_firmware.sh / build_agent.sh）、micro-ROS/micro-ROS-Agent humble 分支 README 与 micro_ros_agent/src/main.cpp。结论：✅=可信 / ⚠️=可用但有瑕疵 / ❌=错误。

| # | 出处 | 原文要点 | 结论 | 依据/说明 |
|---|------|---------|------|-----------|
| 1 | stage1_mid.md | `create_agent_ws.sh udp` | ❌ | 官方 humble 脚本第一个可选参数是 **TARGETDIR**（src 目录名），不是传输方式；传 udp 只会建一个名为 udp 的目录。传输方式由**运行时** `micro_ros_agent serial\|udp` 决定 |
| 2 | stage1_mid.md | `create_firmware_ws.sh freertos esp32` | ✅ | config/freertos/esp32 存在于官方 humble 分支 |
| 3 | stage1_mid.md | `configure_firmware.sh int32_publisher -t serial -d /dev/ttyUSB` | ✅ | -t/--transport、-d/--dev 在官方脚本中确认；小瑕疵：设备应写具体编号（ttyUSB0/ttyACM0） |
| 4 | stage1_mid.md | 手动 `colcon build --symlink-install` 代替 build_agent.sh | ⚠️ | 官方 build_agent.sh = `colcon build --packages-up-to micro_ros_agent` + 特定 cmake 参数（UAGENT_BUILD_EXECUTABLE=OFF 等）；手动全量构建功能上可用但不一致 |
| 5 | stage1_mid.md | `micro_ros_agent serial --dev /dev/ttyUSB0 -b 115200` | ✅ | humble 版节点自带 CLI 解析（main.cpp 确认），transport 直接作为节点参数传入 |
| 6 | stage1_mid.md | 波特率 115200 | ⚠️ | 无官方强制值，必须与固件 menuconfig 一致 |
| 7 | pc_agent_mcu.md | "mcu上烧录节点 ~/ros/src/" | ❌ | 与同文档后文及 stage1_mid 矛盾（固件实际在 ~/ros2_ws/firmware/freertos_apps/apps/） |
| 8 | pc_agent_mcu.md | `docker start <容器> --network host <容器>` | ❌ | docker start 不支持 --network（那是 docker run 的参数），该行是无效命令 |
| 9 | pc_agent_mcu.md | ESP32-S3 原生 USB → /dev/ttyACM0 | ✅ | S3 的 USB-Serial-JTAG/CDC 枚举为 ACM 设备 |
| 10 | logs/260327.md | bridge `...[ignition.msgs.LaserScan` + remap | ✅ | Humble+Ignition Fortress 语法正确；注意新版 gz（Harmonic 起）类型名要改 gz.msgs |
| 11 | logs/260327.md | "world name 与文件名无关" | ✅ | bridge 话题前缀取 SDF 内 `<world name>` 属性 |
| 12 | logs/260327.md | robot_state_monitor 创建/运行命令 | ✅ | 标准 ros2 pkg create / colcon build / ros2 run 语法 |

**官方补充事实**（micro-ROS-Agent humble README）：
- micro_ros_agent = micro-ROS 官方开源包（Apache-2.0），本质是"包装 Micro XRCE-DDS Agent 的 ROS2 节点"，在 DDS 网络与 MCU 节点之间当服务器
- 已知问题：**docker 内跑 agent 串口偶发丢包**；**snap 版串口通信有问题**，官方建议源码编译

**由此修正的现场命令**（已更新进现场执行清单）：
```bash
# micro_ros_setup 安装（官方流程）
mkdir -p ~/uros_ws/src && cd ~/uros_ws
git clone -b humble https://github.com/micro-ROS/micro_ros_setup.git src/micro_ros_setup
rosdep update && rosdep install --from-paths src --ignore-src -y
colcon build && source install/local_setup.bash
# agent 工作区：create_agent_ws.sh【勿传 udp】，编译用官方脚本
ros2 run micro_ros_setup create_agent_ws.sh
ros2 run micro_ros_setup build_agent.sh
source install/local_setup.bash
# 运行（transport 是运行时参数）
ros2 run micro_ros_agent micro_ros_agent serial --dev /dev/ttyUSB0 -b 115200
```

## ESP32 侧环境搭建核查（官方 humble 源码）

- **micro_ros_setup esp32 配置的硬伤**：`config/freertos/esp32/create.sh` 克隆的是 ESP-IDF **v4.1**（`git clone -b v4.1 --recursive esp-idf`），而 **v4.1 没有 esp32s3 目标**（S3 从 IDF 4.4 才开始支持）→ stage1 用 S3 板子按 esp32 配置搭建，烧录/构建失败可能由此而来
- create.sh 流程：firmware/toolchain/ 下装 IDF + idf_tools.py install + venv + `vcs import board.repos`（freertos_apps humble）；并在 mcu_ws 里对 rcl/rcl_logging_spdlog/rosidl_typesupport_introspection_cpp/rcpputils/rcl_yaml_param_parser/rclc_examples 打 COLCON_IGNORE
- configure.sh（serial）：esp32 串口走 **custom transport**（UCLIENT_PROFILE_CUSTOM_TRANSPORT=ON、SERIAL=OFF），由 microros_esp32_extensions 的 UART 驱动实现；串口引脚在 freertos_apps/microros_esp32_extensions/main/main.c
- flash.sh：`make flash/fast`（IDF v4.1 make 体系）；烧录口在 menuconfig（`build_firmware.sh menuconfig`）
- **S3 官方正路 = micro_ros_espidf_component**（humble 分支）：
  - 支持 IDF v5.4/v5.5/v6.0 × ESP32/S2/S3/C3/C6；ROS2 humble 对应组件版本 22.x.y
  - 依赖：IDF venv 内 `pip3 install catkin_pkg colcon-common-extensions lark`
  - Kconfig：middleware 选型（XRCE-DDS 默认）· 网络接口 WLAN/ENET · UART transport · WiFi SSID/密码
  - 官方警告：**build 前确认 shell 没有 source 过 ROS2 setup**（环境隔离）
  - 例程路径 examples/int32_publisher；流程 = set-target → menuconfig → build → flash → monitor
- 指南已产出：ESP32_microROS环境搭建_从零.md（路线A/B + Agent + 常见坑）

## Issues Encountered
| Issue | Resolution |
|-------|------------|
| Read 工具无法显示 PNG/JPEG | 改用 OCR 提取文字，任务单全文已获取 |
| pip 安装 rapidocr 首次超时(8s) | 延长超时后安装成功 |
| 本机无 Gazebo，无法预跑仿真替代项 | 签核表该行留空现场填，清单给出完整启动/bridge 命令 |
| apt 装 python3-venv 依赖冲突（python3=22.04.1 已装，python3-venv 仅见 22.04） | 根因：软件源缺 **jammy-updates**；已给用户补源命令（tuna jammy-updates.list） |
| 用户 sudo 首轮只装了 libasio-dev/flex/bison，未装 python3-venv | 逐包核对 dpkg 状态后给出补齐命令 |

## Resources
- 任务单截图：stage3/task1_visualize/截图 2026-08-31 15-38-47.png（本目录）
- 看板设计稿：stage3/task1_visualize/具身任务审计看板-界面设计.html（本目录）
- stage1 架构：stage1/pc_agent_mcu.md、stage1/stage1_mid.md
- stage2 仿真：stage2/test1_initialGazebo、test2_initialMyTrack、test3_initialCamera、test4_initialTF&ROS2pkg
- 日志：logs/260327.md（ros_gz_bridge 用法、robot_state_monitor 创建与运行命令）
- 交付物：契约实测签核表_无MCU.md、三层架构图_无MCU.svg、现场执行清单.md（本目录）

## Visual/Browser Findings
任务单截图 OCR 全文（置信度≥0.929）：
- 标题：动手环节·共约95分钟。今天的四步：唤醒、复活、签核、画图
- 第1步 唤醒上位机 ~15min：ssh 登录 → ros2 doctor 自检 → topic list 应为空。连不上先 ping robot-xxx
- 第2步 复活 S1本体 ~25min：跑 micro-ROS Agent → /odom /imu 出现 → 雷达经USB转串口临时接入 → 看 /scan → teleop 试遥控（轮子先架空）
- 第3步 契约实测签核 ~30min：hz/echo 逐项填表 → 异常当堂定位（波特率/Agent传输方式/固件定时器）并修复 → 组内双人签字
- 第4步 画图 ~15min：画你们组的三层图：每个节点归属哪台机器、每条话题从哪流向哪
- 备注：雷达的正式走线、udev固定命名与一键launch 在第2课——今天只求"看得见数据"

---
*更新本文件：每 2 次查看/浏览器/搜索操作后；任何发现之后*
