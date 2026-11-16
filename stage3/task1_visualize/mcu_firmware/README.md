# S1 脑干层固件（mcu_firmware）· micro-ROS 简单数据传输

> 骨架基于官方 [micro_ros_espidf_component](https://github.com/micro-ROS/micro_ros_espidf_component) humble 分支例程（2026-08-31 核对）。
> 完整从零环境搭建（IDF 安装、Agent 编译、路线选择）见同目录《ESP32_microROS环境搭建_从零.md》。

## 工程结构

```
mcu_firmware/
├── CMakeLists.txt            # 项目入口（idf.py 标准）
├── sdkconfig.defaults        # 默认目标 esp32s3 + 官方例程默认值
├── main/
│   ├── main.c                # 固件：发布 std_msgs/Int32 @ microros_status（1Hz）
│   ├── CMakeLists.txt
│   └── idf_component.yml     # 依赖 micro-ros/micro_ros_espidf_component ^22.0.0（humble）
└── scripts/                  # 01 环境 → 02 编译 → 03 烧录 → 05 Agent → 06 验证
```

## 快速上手（3 条命令）

```bash
bash scripts/01_setup_idf.sh      # 首次：装 ESP-IDF v5.4（esp32s3 工具链）
bash scripts/02_build.sh          # 编译（自动装 IDF venv 内 micro-ROS 依赖）
bash scripts/03_flash.sh          # 烧录（默认 /dev/ttyACM0；桥接板子加参数 /dev/ttyUSB0）
```

然后两个终端分别：

```bash
bash scripts/05_run_agent.sh      # 终端1：上位机 Agent（串口 115200）
bash scripts/06_verify.sh         # 终端2：应看到 microros_status 话题 + 数据 + ~1Hz
```

串口监控看固件日志：`bash scripts/04_monitor.sh`（应打印芯片信息与 `Publishing [microros_status]: N`）。

## 传输路线（menuconfig → micro-ROS Settings）

| 路线 | 适用 | 上位机 Agent |
|------|------|-------------|
| UART（默认建议） | 板上有 USB-UART 桥（/dev/ttyUSB0） | `serial --dev /dev/ttyUSB0` |
| WiFi | 不想走串口（S3 原生 USB 不折腾时） | `udp4 --port 8888` |
| S3 原生 USB CDC | 需 tinyusb 额外配置（进阶，未在本文验证） | `serial --dev /dev/ttyACM0` |

改配置：`idf.py menuconfig`（在 scripts/02 之前，环境用 `bash scripts/02_build.sh` 前置部分或手动 `. ~/esp/esp-idf/export.sh`）。

## 环境隔离（官方 README 明示）

ESP-IDF 与 ROS2 **分终端**使用：02/03/04 脚本内部 source IDF，05/06 内部 source ROS2，不要在同一 shell 里混 source。IDF 构建报怪错误时，先确认 shell 里没有 source 过 ROS2 setup。

## 之后：扩展 /odom /imu（对应签核表 #6 行改实测口径）

1. `main.c` 顶部 `#include <nav_msgs/msg/odometry.h>` / `<sensor_msgs/msg/imu.h>`
2. 按 `microros_status` 同样方式再建两个 publisher（见代码 TODO 注释）
3. 在 `timer_callback` 里填数据发布；odom 建议 20ms 周期（改 `PUBLISH_PERIOD_MS`）
4. 链路跑通后：`ros2 topic list` 出现 /odom /imu → 《契约实测签核表_无MCU.md》第 6 行从 N/A 改实测签核

## 常见坑

| 现象 | 处置 |
|------|------|
| 烧不进 S3 | 按住 BOOT → 按一下 RST → 松开 BOOT 再 flash |
| Permission denied | `sudo usermod -aG dialout $USER` 后重新登录 |
| Agent 无话题 | 核对 传输方式 / 波特率 / 设备号 三者一致；看 monitor 里是否在 Publishing |
| 编译报 target 错 | 检查 `sdkconfig.defaults` 的 `CONFIG_IDF_TARGET` 与板子一致（改后删 build/ 重编） |
| 组件下载失败 | 网络问题：改把组件仓库 humble 分支 clone 到 `components/` 目录 |
