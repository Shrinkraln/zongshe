#!/usr/bin/env bash
# 02_build.sh —— 编译固件
# 环境隔离：脚本内部 source ESP-IDF（不要与 ROS2 同 shell 混用）
# 用法: bash scripts/02_build.sh
set -e
cd "$(dirname "$0")/.."

IDF_PATH="${IDF_PATH:-$HOME/esp/esp-idf}"
if [ ! -f "$IDF_PATH/export.sh" ]; then
    echo "未找到 ESP-IDF（$IDF_PATH）。请先运行: bash scripts/01_setup_idf.sh"; exit 1
fi

. "$IDF_PATH/export.sh"

# 官方 README 要求：micro-ROS 构建依赖装在 IDF venv 内
pip3 install -q catkin_pkg colcon-common-extensions lark

# 首次构建提示：若报 target 相关错误，确认 sdkconfig.defaults 里 CONFIG_IDF_TARGET 与板子一致
idf.py build

echo "编译完成 → 烧录: bash scripts/03_flash.sh"
