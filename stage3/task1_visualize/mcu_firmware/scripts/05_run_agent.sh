#!/usr/bin/env bash
# 05_run_agent.sh —— 上位机启动 micro-ROS Agent（串口路线）
# 前置：Agent 已编译（见《ESP32_microROS环境搭建_从零.md》A1/B6），或换 docker 方式（见下方注释）
# 用法: bash scripts/05_run_agent.sh [端口] [波特率]
#   默认端口 /dev/ttyACM0、波特率 115200（与固件 menuconfig 一致）
set -e

source /opt/ros/humble/setup.bash

PORT="${1:-${MICRO_ROS_PORT:-/dev/ttyACM0}}"
BAUD="${2:-${MICRO_ROS_BAUD:-115200}}"

# 源码编译版（本机已按官方流程编译过 agent 时直接可用）
ros2 run micro_ros_agent micro_ros_agent serial --dev "$PORT" -b "$BAUD"

# docker 版（免编译，官方提示串口偶发丢包）：
# docker run -it --rm --privileged --net=host -v /dev:/dev \
#   microros/micro-ros-agent:humble serial --dev "$PORT" -b "$BAUD"
