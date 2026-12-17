# final/ · 期末审计网页与驻场状态机（G14 · 通道A）

本目录＝期末演示的「云控看板三件套＋chain.jsonl」落地件。已在本机孪生平台端到端验证（2026-11-16）：
看板指令 → 桥 → /agent/instruction → 状态机五态 → plan/audit/exec/report → 桥赋时入链 → 看板卡片流。

## 文件

| 文件 | 作用 | 跑在哪 |
|---|---|---|
| `web_bridge.py` | 审计看板桥（Flask+SocketIO :5000；订阅位姿/地图/雷达/相机/事件；写 chain.jsonl 单一时钟源） | 小车 Ubuntu 主控（或孪生同机） |
| `dashboard.html` | 看板页面（桥自动在 http://IP:5000/ 提供）：指令入口、卡片流三段、三层健康度、地图+位姿、**相机**、**雷达极坐标**、VLM 三件套、证据链、断流冻结 ≤1s | 笔记本浏览器 |
| `socket.io.min.js` | socket.io 客户端 v4.7.5（随仓库 vendor，离线可用；桥经 /socket.io.min.js 托管） | 桥侧静态文件 |
| `agent_serve.py` | 状态机驻场：订阅 /agent/instruction → 五态机 → Nav2 真导航 + VLM 拍照；事件发 /agent/plan_events | 小车 Ubuntu 主控 |
| `chain.jsonl` | 证据链底账（桥落盘、每写一条校验单调；浏览器 /chain.jsonl 可读） | 桥侧 |
| `logs/web_bridge.log` | 桥后台日志：首条收包、浏览器连接、指令、审计拒绝、急停、chain 回退、HTTP 访问 | 桥侧 |
| `logs/agent_serve.log` | 状态机日志：指令、plan/audit/exec/report 事件、任务出口、异常全栈 | 主控侧 |
| `overview.html` | 期末五道卡口总览（参考页，与运行无关） | 本地打开 |

## 快速起（孪生联调，本机实测通过）

```bash
cd ~/workspace/zongshe_sum/stage3
bash 实验手册/run_all.sh up                  # 平台+桥接+导航栈（/odom /scan /map）
cd final && source /opt/ros/humble/setup.bash
.venv/bin/python web_bridge.py &             # 看板桥 :5000
.venv/bin/python agent_serve.py --dry-run &  # 状态机干跑（执行器只打印）
# 浏览器开 http://127.0.0.1:5000/ → 输入框发「去门口看看」→ 看卡片流与证据链
```

真执行（实车/孪生 Nav2）：去掉 `--dry-run`；VLM 拍照需配 `VLM_CMD`（见下）。

## 实车部署（两机拓扑）

1. 小车 Ubuntu 主控（ROS 2 端，已 source humble、同网段）：
   ```bash
   cd <本仓库>/stage3/final && source /opt/ros/humble/setup.bash
   .venv/bin/python web_bridge.py &          # 有摄像头则自动 ~2Hz 上屏
   .venv/bin/python agent_serve.py &         # 真执行
   ```
2. 笔记本浏览器：`http://<小车IP>:5000/`（推荐）
   双击 `dashboard.html` 文件也能用：自动连 `127.0.0.1:5000`；连小车时用 `dashboard.html?bridge=小车IP:5000` 打开。
3. 红线：**只经看板输入框发自然语言**；急停按钮＝两击确认（4 秒内），属安全通道不算遥控。

## 环境变量

| 变量 | 默认 | 说明 |
|---|---|---|
| `BRIDGE_PORT` | 5000 | 看板端口 |
| `CHAIN_PATH` | ./chain.jsonl | 证据链路径（演示后归档） |
| `POSE_TOPIC` | /amcl_pose | 自动回退 /odom（AMCL 在位则优先） |
| `SCAN_TOPIC` / `IMAGE_TOPIC` | /scan / /image_raw | 雷达 / 相机 |
| `VLM_CMD` | 空 | 拍照执行器：`"python3 /path/vlm_client.py --question {q}"`；空＝如实 FAILED（拆封后接入点） |
| `NAV_TIMEOUT` | 60 | navigate_to 超时预算（先取消再返回 TIMEOUT） |
| `LLM_API_KEY` 等 | ~/.llm_key_t7.txt | 第7课三坑口径（代理剔除 socks、Accept-Encoding: identity） |

## 实测坑（已登记，见 task_plan.md 变更登记）

- **QoS**：传感器类话题（孪生桥 /scan /odom 为 BEST_EFFORT）用 BEST_EFFORT＋VOLATILE 订阅；/map（nav2 为 RELIABLE＋TRANSIENT_LOCAL，静态图只在订阅匹配时投递一次）用 RELIABLE＋TRANSIENT_LOCAL，否则收不到地图。
- **静态地图晚连回放**：桥在浏览器 connect 时回放最后真实 map/pose（非编造，是缓存重发）。
- **`ros2 topic pub --once` 竞态**：发布即退出，订阅发现未完成就丢消息——测试用 rclpy 发布并等 1s。
- **冻结语义**：只有「流在动过」才算断流；从未收到＝黄灯占位（不冻结不横幅）；静态地图单次投递不算断流。事件灯＝桥心跳流（1Hz health），因为 plan_events 本身是偶发的。

## 纪律提醒（跑实验前读）

- 先声明标准后采集数据；估计与真值两条记录链独立；一次只注入一种异常、注入前回基线。
- 轨迹/录像命名族 G14：`traj_G14_injectN_描述.csv`、`G14_场景_结果.mp4`；失败数据同样保存。
- 演示日流程：建图 3 地标 → AMCL+围栏 → 锁 sha256 配置 → 拔线 ≤1s 冻结录屏 → 三指令（巡检/寻物/陷阱）全程一镜到底。
