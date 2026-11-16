# 室内服务机器人 · 项目搭建手册（MVP 落地版）

> 从一个可落地项目的角度，把 task3~task11 的课程材料重新整理成**模块化搭建手册**：
> 每个模块回答"交付什么能力、环境怎么搭、代码怎么写、链路怎么打通、怎么验收、坑在哪"。
> 项目形态：一台听懂自然语言、自主导航、看得见、答得上、可远程监控的室内机器人
> （仓储巡检 / 展厅导览 / 办公室跑腿类产品的 MVP 骨架）。
>
> 生成：2026-11-09｜命令均与本组仓库实际脚本核对（task3 孪生预验证步骤、task4/7/8 代码、本机实测坑）

## 一、系统架构

```
┌─────────────── 认知层（大脑）────────────────┐
│  LLM 规划器 T07：自然语言 → 工具调用          │
│  VLM 问答 T09：拍照 + 描述 + 交叉验证          │
├─────────────── 审计层（安全护栏）────────────┤
│  T08：白名单 + 四规则 + 状态机（重规划 ≤2）    │
├─────────────── 计算层（小脑）────────────────┤
│  T03 SLAM 定位  T04 Nav2 导航  T05 检测  T06 语义地图 │
├─────────────── 实时层（脑干）────────────────┤
│  底盘 / 雷达 / 相机（急停独立于上位机）        │
└─────────────────────────────────────────────┘
            ↕ 监控台 T10：状态监控 + 断线冻结 + 证据链日志
```

技术栈选型（及其工程理由）：

| 选型 | 理由 |
|---|---|
| ROS 2 Humble | 本组环境实测口径；导航/定位生态成熟 |
| slam_toolbox + Nav2 | 图优化建图 + 四服务器导航流水线，参数可审计 |
| YOLO-n ONNX + CPUExecutionProvider | 树莓派 5 CPU ≈5 FPS 量级；**离线可用**（具身系统刚需，不依赖云端） |
| OpenAI 兼容 LLM/VLM（DeepSeek/qwen-vl 级） | 换平台只改环境变量，代码不动——接口稳定、实现可换 |
| Flask + SocketIO 看板 | 远程运维后台；桥接后端"只搬运不加工" |

## 二、环境拓扑（两套）

| 拓扑 | 组成 | 用在哪 |
|---|---|---|
| 开发联调（同机） | PC 单机：孪生平台后端＋ROS 2 同跑（127.0.0.1:8000） | 无硬件时开发调试、量化对照 |
| 生产部署（两机） | 笔记本＝平台端；树莓派＝ROS 2 端（同一网段） | 实车运行 |

**路径约定**（下文命令中的变量）：

```bash
export WS=/home/imain/workspace/zongshe_sum/stage3    # 本组仓库
export PLAT=~/workspace/zs3_fyue/embodied-sim-lite-master  # 孪生平台（开发用模拟器）
export SIM=~/sim_ops                                  # 运行产物目录（maps/config/overlays/logs）
```

**通用预检**（每次起系统前）：

```bash
source /opt/ros/humble/setup.bash      # 每个 ROS 终端都要（本组环境＝humble）
pkill -f ros_bridge; sleep 1           # 清桥接残留——双实例会导致 /odom /scan 双源发布、定位发散
ss -tlnp | grep 8000                   # 期望空——静态世界网关与默认入口不得同跑
```

**孪生平台四个入口**（$PLAT 下，开发联调用；全部 `--seed <同一种子>` 保持一致）：

| 脚本 | 作用 |
|---|---|
| `make_gt_map.py --seed 42 --out $SIM/maps` | 生成真值图＋打印起点位姿与障碍表 |
| `nav_gateway.py --seed 42 --slip 0.05` | 静态世界网关 10 Hz；--slip＝里程计漂移系数；开发调试用 --slip 0（里程计≡真值） |
| `ros_bridge.py` | 桥接 → /odom、/scan、tf；同机默认连 127.0.0.1，两机需 `SIM_GATEWAY_WS=ws://<IP>:8000/ws` |
| `traj_logger.py --out traj_G42_run1.csv` | 10 Hz 位姿轨迹（每次起必须唯一文件名，Ctrl+C 写盘会覆盖同名） |

**LLM/VLM 调用约定**（本机实测三坑，新脚本直接带上）：

1. 密钥：环境变量优先（`LLM_API_KEY`/`LLM_BASE_URL`/`LLM_MODEL`；VLM 用 `VLM_BASE_URL`/`VLM_MODEL`），缺省读 `~/.llm_key_t7.txt`（chmod 600，值永不打印、不进仓库）
2. 本机代理含 `socks://127.0.0.1:7897`，httpx 不支持——建 client 前剔除 socks 类代理
3. httpx2 brotli 缺陷——加 `default_headers={"Accept-Encoding": "identity"}`；`api.deepseek.com` 直连可达

## 三、构建路线图

| 模块 | 交付能力 | 前置 |
|---|---|---|
| [T03 SLAM 建图与定位](T03_SLAM建图与定位.md) | 机器人有"地图"和"我在哪" | 环境预检 |
| [T04 自主导航](T04_自主导航.md) | 点到点自动导航，对外 navigate_to API | T03 地图 |
| [T05 相机与目标检测](T05_相机与目标检测.md) | 目标检测服务 /detections | 实车硬件 |
| [T06 语义地图](T06_语义地图.md) | 世界清单 API：什么东西在哪、多久前见到 | T05 内参 |
| [T07 LLM 智能体](T07_LLM智能体.md) | 自然语言 → 结构化工具调用 | T06 清单 |
| [T08 安全审计层](T08_安全审计层.md) | 执行前安全护栏（防幻觉/防越界） | T07 代码 |
| [T09 VLM 视觉问答](T09_VLM视觉问答.md) | 拍照问答 API（回答＋同帧检测＋一致性标记） | T05 检测 |
| [T10 监控看板与证据链](T10_监控看板与证据链.md) | 远程运维后台＋事故可追溯日志 | T08 状态机 |
| [T11 集成交付](T11_集成交付.md) | 端到端可用＋性能指标＋发布管理＋降级方案 | 全部 |

## 四、一键起系统（run_all.sh）

```bash
bash run_all.sh up                    # 起全系统：预检→真值图/导航参数自动生成→平台→桥接→导航栈→健康检查
bash run_all.sh up --demo "去门口"     # 起完自动跑一条自然语言指令（one-shot 干跑，验证智能体全链路）
bash run_all.sh up --amcl --slip 0.05 # AMCL 定位栈（漂移场景）
bash run_all.sh status                # 健康检查（不看缓存，逐项实测）
bash run_all.sh stop                  # 全部停掉并清残留（按进程组杀＋pkill 兜底）
```

- 已实测验证：`up` 四组件全绿（网关 :8000、桥接 /odom /scan、导航 /map＋bt_navigator）、`--demo "去门口"` 完整走通 LLM 规划→审计放行→干跑执行→三段式汇报、`stop` 后端口与进程清空。
- 设计要点：每个组件独立进程组（setsid）按组杀；PID 记录在固定路径 `$SIM/logs/run_all.pids`（up/stop/status 共用）；日志按次归档 `$SIM/logs/run_<时间戳>/`；导航参数缺失时自动用 make_nav2_params_navmode.py 生成。
- 已知适配：本组 agent_loop.py 是 one-shot 实现（无订阅驻守），故智能体由 `--demo` 触发；web_bridge.py/semantic_mapper.py 为课程骨架文件、不在本仓库，脚本检测不到时跳过并提示；真值定位栈不跑 AMCL（Humble navigation_launch 不含 amcl），健康判据用 /map＋bt_navigator。
- 两机拓扑：笔记本先起平台端，树莓派上 `export SIM_GATEWAY_WS=ws://<笔记本IP>:8000/ws && bash run_all.sh up --remote`。

## 五、工程纪律（全项目通用，已精简）

- **先声明标准，后采集数据**：误差阈值、导航到达阈值 d_th、检测阈值 conf_th、断线冻结阈值——先定再测，事后不改口径。
- **估计与真值两条记录链独立**：先记系统自报，再读独立基准，互不参照。
- **故障演练一次只注入一种异常，注入前回健康基线**：变量控制才能归因（chaos engineering 基本法）。
- **任何改动记变更日志**：改了什么/为什么/影响哪些数据；关键配置改动后回归冒烟用例。
- **失败数据同样保存**：证伪与证实同等价值（能力边界文档的素材）。
- **命名族**：地图 `sim_G42_slip0.pgm/.yaml`；轨迹 `traj_G42_injectN_描述.csv`；录像 `G42_场景_结果.mp4`。
