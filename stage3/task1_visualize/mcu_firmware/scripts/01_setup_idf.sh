#!/usr/bin/env bash
# 01_setup_idf.sh —— 一次性环境准备：系统依赖 + ESP-IDF v5.4（esp32s3 工具链）
# 用法: bash scripts/01_setup_idf.sh
set -e

IDF_VER="${IDF_VER:-v5.4}"
IDF_PATH="${IDF_PATH:-$HOME/esp/esp-idf}"
IDF_TARGETS="${IDF_TARGETS:-esp32s3}"   # 多个目标逗号分隔，如 esp32,esp32s3

echo "== 1/2 安装系统依赖 =="
sudo apt-get install -y git wget flex bison gperf python3 python3-pip python3-venv \
    cmake ninja-build ccache libffi-dev libssl-dev dfu-util libusb-1.0-0

echo "== 2/2 安装 ESP-IDF ${IDF_VER}（${IDF_TARGETS}）=="
if [ ! -d "$IDF_PATH" ]; then
    mkdir -p "$(dirname "$IDF_PATH")"
    git clone -b "$IDF_VER" --recursive https://github.com/espressif/esp-idf.git "$IDF_PATH"
    ( cd "$IDF_PATH" && ./install.sh "$IDF_TARGETS" )
    echo "ESP-IDF 安装完成: $IDF_PATH"
else
    echo "已存在 $IDF_PATH，跳过下载（若缺工具链，进目录运行 ./install.sh ${IDF_TARGETS}）"
fi

echo "完成。下一步: bash scripts/02_build.sh"
