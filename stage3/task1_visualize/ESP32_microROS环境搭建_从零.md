# 从零搭建：ESP32 侧 micro-ROS 环境（命令全集）

> 所有命令已对照官方 humble 分支源码/README 核对（micro_ros_setup 的 create/configure/build/flash.sh、micro_ros_espidf_component README 与 Kconfig）。日期：2026-08-31。

## 0. 先选路线（关键！）

| 芯片 | 路线 | 工具链 | 依据 |
|------|------|--------|------|
| ESP32 经典款（插上电脑枚举为 **/dev/ttyUSB0**） | A：micro_ros_setup | ESP-IDF **v4.1**（脚本自动下载） | micro_ros_setup humble `config/freertos/esp32/create.sh` 明确 `git clone -b v4.1 esp-idf` |
| **ESP32-S3**（原生 USB，枚举为 **/dev/ttyACM0**；stage1 的板子） | B：micro_ros_espidf_component | ESP-IDF **v5.4+** | IDF v4.1 **没有 esp32s3 目标**（S3 自 IDF 4.4 才支持）；component 官方支持 S3（README：IDF 5.4/5.5/6.0 × ESP32/S2/S3/C3/C6） |

> 推论：stage1 笔记里"烧录无法进入串口、构建流程不对"，很可能就是把 esp32 配置（IDF v4.1）用在 S3 板子上。

## 通用前提

```bash
# 串口权限（一次性，重新登录生效）
sudo usermod -aG dialout $USER
```

**环境隔离（官方 README 明示）**：ESP-IDF 自带 Python venv，与 ROS2 分终端使用——跑 IDF 命令前 `. ~/esp/esp-idf/export.sh`，跑 ROS2 前 `source /opt/ros/humble/setup.bash`，**不要在同一个 shell 里同时 source**（官方原话：build 遇到怪问题时先确认 shell 里没有 source 过 ROS2 setup）。

---

## 路线A：经典 ESP32（micro_ros_setup）

### A1. 安装 micro_ros_setup（PC 侧）

```bash
mkdir -p ~/uros_ws/src && cd ~/uros_ws
git clone -b humble https://github.com/micro-ROS/micro_ros_setup.git src/micro_ros_setup
sudo apt update && rosdep update
rosdep install --from-paths src --ignore-src -y
colcon build && source install/local_setup.bash
```

### A2. 建固件工作区（首次较慢：自动下载 ESP-IDF v4.1 + 工具链 + 依赖）

```bash
ros2 run micro_ros_setup create_firmware_ws.sh freertos esp32
```

### A3. 配置例程（串口传输）

```bash
ros2 run micro_ros_setup configure_firmware.sh int32_publisher -t serial -d /dev/ttyUSB0
```

> 串口引脚默认在 `firmware/freertos_apps/microros_esp32_extensions/main/main.c`（经典款走 USB-UART 桥，TX=GPIO1/RX=GPIO3）。

### A4. （可选）menuconfig：烧录口

```bash
ros2 run micro_ros_setup build_firmware.sh menuconfig
# Serial flasher config → Default serial port: /dev/ttyUSB0
```

### A5. 编译 + 烧录

```bash
ros2 run micro_ros_setup build_firmware.sh
ros2 run micro_ros_setup flash_firmware.sh
```

### A6. 启动 Agent 并验证

```bash
# 终端1（ROS2 shell）：
ros2 run micro_ros_agent micro_ros_agent serial --dev /dev/ttyUSB0 -b 115200
# 终端2：
ros2 topic list | grep -i micro        # 话题名以实际输出为准
ros2 topic echo <话题名> --once
```

---

## 路线B：ESP32-S3（官方 component）★ 你们的板子

### B1. 安装 ESP-IDF v5.4

```bash
sudo apt-get install git wget flex bison gperf python3 python3-pip python3-venv \
     cmake ninja-build ccache libffi-dev libssl-dev dfu-util libusb-1.0-0
mkdir -p ~/esp && cd ~/esp
git clone -b v5.4 --recursive https://github.com/espressif/esp-idf.git
cd ~/esp/esp-idf && ./install.sh esp32s3
```

### B2. 取官方例程并设定目标芯片

```bash
. ~/esp/esp-idf/export.sh
git clone -b humble https://github.com/micro-ROS/micro_ros_espidf_component.git
cd micro_ros_espidf_component/examples/int32_publisher
idf.py set-target esp32s3
```

### B3. 在 IDF venv 内装 micro-ROS 构建依赖（官方 README 要求）

```bash
pip3 install catkin_pkg colcon-common-extensions lark
```

### B4. menuconfig（`micro-ROS Settings` 子菜单）

```bash
idf.py menuconfig
```

- **middleware**：Micro XRCE-DDS（默认即可）
- **传输二选一**：
  - **UART**（走板上 USB-UART 桥，烧录口同用 ttyUSB0）——最接近 course 原方案
  - **WiFi**（WLAN + 填 SSID/密码；PC 端 Agent 用 UDP 模式）——最省事，免串口
- 原生 USB CDC 串口需要 tinyusb 额外配置（进阶，见 micro.ros.org 的 S3 USB 教程）

### B5. 编译、烧录、串口监控

```bash
idf.py build
idf.py -p /dev/ttyACM0 flash      # 原生 USB 用 ACM；走桥接芯片则 ttyUSB0
idf.py -p /dev/ttyACM0 monitor
```

### B6. Agent 并验证

```bash
# 串口路线（ROS2 shell）：
ros2 run micro_ros_agent micro_ros_agent serial --dev /dev/ttyACM0 -b 115200
# WiFi 路线：
ros2 run micro_ros_agent micro_ros_agent udp4 --port 8888
# 验证：
ros2 topic list | grep -i micro
ros2 topic echo <话题名> --once
```

---

## 之后：换成自己的固件（/odom /imu）

- 例程跑通 = 工具链验证完成；再把 main.c 换成自己发布 `/odom /imu` 的代码（沿用 stage1 freertos_apps 的逻辑）
- Agent 端波特率与固件一致（115200）

## 常见坑速查

| 现象 | 处置 |
|------|------|
| Permission denied | `sudo usermod -aG dialout $USER` 后**重新登录** |
| 烧录时串口被占 | 先关 monitor / agent |
| S3 烧不进 | 按住 BOOT → 按一下 RST → 松开 BOOT，进入下载模式再 flash |
| IDF 编译报怪错 | 确认当前 shell **没有** source 过 ROS2 setup |
| 例程跑通但 Agent 无话题 | 核对传输方式/波特率/设备号三者一致 |
