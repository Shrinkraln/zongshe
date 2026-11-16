#!/usr/bin/env bash
# 03_flash.sh —— 烧录固件
# 用法: bash scripts/03_flash.sh [端口]
#   端口默认 /dev/ttyACM0（ESP32-S3 原生 USB）；桥接芯片板子用 /dev/ttyUSB0
#   也可用环境变量 MICRO_ROS_PORT 指定
set -e
cd "$(dirname "$0")/.."

IDF_PATH="${IDF_PATH:-$HOME/esp/esp-idf}"
PORT="${1:-${MICRO_ROS_PORT:-/dev/ttyACM0}}"

. "$IDF_PATH/export.sh"

if [ ! -e "$PORT" ]; then
    echo "设备 $PORT 不存在。用 ls /dev/tty* 或 dmesg | tail 检查枚举。"
    echo "S3 烧不进时：按住 BOOT → 按一下 RST → 松开 BOOT 进入下载模式。"
    exit 1
fi

idf.py -p "$PORT" flash
echo "烧录完成 → 上位机启动 Agent: bash scripts/05_run_agent.sh $PORT"
