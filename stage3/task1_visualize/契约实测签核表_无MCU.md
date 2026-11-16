# 契约实测签核表 · 无MCU版

> 依据任务单第3步：hz/echo 逐项填表 → 异常当堂定位并修复 → 组内双人签字。
> 口径说明：**无 MCU（ESP32-S3 缺位）**。/scan 为雷达 USB 串口直连**实测**；/odom /imu 用 **Gazebo 仿真替代**并标注来源；micro-ROS Agent 不启动；teleop 仅签 /cmd_vel 发布侧（电机由 MCU 驱动）。

组号：________　　日期：2026-08-31

## 一、唤醒上位机（实测）

| # | 检查项 | 命令 | 期望 | 实测 | 判定 |
|---|--------|------|------|------|------|
| 1 | 网络连通 | `ping robot-xxx` | 有回包 | | |
| 2 | ssh 登录 | `ssh <用户>@robot-xxx` | 登录成功 | | |
| 3 | ROS2 自检 | `ros2 doctor` | 无 Error | | |
| 4 | 话题清空 | `ros2 topic list` | 输出为空 | | |

## 二、话题逐项签核（hz/echo）

| # | 话题 | 类型 | 命令 | 期望值 | 实测值 | 来源/口径 | 判定 |
|---|------|------|------|--------|--------|-----------|------|
| 1 | /scan | sensor_msgs/LaserScan | `ros2 topic echo /scan --once`<br>`ros2 topic hz /scan` | ranges 非空；约 5.5 Hz（RPLidar A1） | | **实测**（雷达 USB 串口） | |
| 2 | /odom | nav_msgs/Odometry | `ros2 topic echo /odom --once`<br>`ros2 topic hz /odom` | 数值平滑；约 50 Hz（课程看板参考 49.8 Hz） | | **仿真替代**（Gazebo turtlebot4） | |
| 3 | /imu | sensor_msgs/Imu | `ros2 topic echo /imu --once`<br>`ros2 topic hz /imu` | 四元数/角速度合理；频率以仿真为准 | | **仿真替代**（Gazebo turtlebot4） | |
| 4 | /scan（仿真） | sensor_msgs/LaserScan | bridge 后同 #1 | 与仿真源一致（bridge 转发） | | **仿真替代**（Gazebo + ros_gz_bridge） | |
| 5 | /cmd_vel | geometry_msgs/Twist | `ros2 topic echo /cmd_vel`（按方向键时） | 遥控时有输出 | | **实测·仅发布侧**——电机由 MCU 驱动，无 MCU 不动作 | |
| 6 | /odom /imu（硬件） | — | `ros2 run micro_ros_agent ...` | 出现 | **N/A** | 无MCU：不启动 Agent，无串口对端 | |
| 7 | Agent 传输方式/固件定时器 | — | — | — | **N/A** | 无MCU：本次不适用 | |

> 判定栏填 ✓（通过）/ ✗（异常，需在"三"中记录处置）。仿真替代行判定通过后，在"来源/口径"栏保留"仿真替代"字样，不谎称硬件实测。

## 三、异常定位速查（当堂使用）

| 现象 | 可能原因 | 处置 |
|------|---------|------|
| 无 /dev/ttyUSB0 | USB 未插好/枚举失败 | `dmesg \| tail -5` 查看；换口重插 |
| 有串口无数据 | 波特率错 | A1=115200；A2/A3=256000（`-p serial_baudrate:=...`） |
| Permission denied | 用户不在 dialout 组 | `sudo usermod -aG dialout $USER`（重登生效） |
| hz 远低于期望 | USB 带宽/转发损耗 | 直连树莓派原生 USB 口再测 |
| ssh 连不上 | 未开机/网段不同 | ping robot-xxx；查电源与网络 |
| topic list 非空 | 旧进程未退 | `ros2 node list` 定位后 kill |

## 四、双人签字

| 角色 | 姓名 | 签字 |
|------|------|------|
| 操作人 | | |
| 记录人 | | |

---

**备注**：雷达的正式走线、udev 固定命名与一键 launch 在第2课——今天只求"看得见数据"。
