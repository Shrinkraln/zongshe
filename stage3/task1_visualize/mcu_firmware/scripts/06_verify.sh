#!/usr/bin/env bash
# 06_verify.sh —— 链路验证（Agent 已启动后另开终端运行）
# 检查: 话题出现 → 收到数据 → 发布频率
set -e

source /opt/ros/humble/setup.bash

echo "== 1/3 话题列表（应出现 microros_status）=="
ros2 topic list | grep -i micro || echo "✗ 未见 micro 话题：检查 Agent 输出、串口/波特率、固件是否已烧录运行"

echo "== 2/3 收一帧数据 =="
timeout 5 ros2 topic echo microros_status --once || echo "✗ 5 秒内未收到数据"

echo "== 3/3 发布频率（期望约 1 Hz，Ctrl-C 退出）=="
ros2 topic hz microros_status
