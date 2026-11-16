#!/usr/bin/env bash
# 04_monitor.sh —— 串口监控（看固件 printf 输出，Ctrl+] 退出）
# 用法: bash scripts/04_monitor.sh [端口]
set -e
cd "$(dirname "$0")/.."

IDF_PATH="${IDF_PATH:-$HOME/esp/esp-idf}"
PORT="${1:-${MICRO_ROS_PORT:-/dev/ttyACM0}}"

. "$IDF_PATH/export.sh"
idf.py -p "$PORT" monitor
