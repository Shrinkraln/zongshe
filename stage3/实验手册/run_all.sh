#!/usr/bin/env bash
# =============================================================================
# run_all.sh —— 一键起系统（室内服务机器人 MVP，开发联调同机拓扑）
#
# 用法：
#   bash run_all.sh up                    # 起全系统（平台+桥接+真值定位导航栈；看板桥在骨架文件齐备后自动起）
#   bash run_all.sh up --amcl             # AMCL 定位栈（真实定位；适合 --slip 漂移场景）
#   bash run_all.sh up --demo "去门口"     # 起完自动发一条自然语言指令
#   bash run_all.sh status                # 健康检查
#   bash run_all.sh stop                  # 全部停掉并清残留
#   bash run_all.sh --help
#
# 常用选项（up 子命令）：
#   --slip 0.05       里程计漂移系数（默认空＝无漂移；真值定位栈要求无漂移）
#   --map <yaml>      导航地图（默认 $SIM/maps/map_gt.yaml）
#   --seed 42         世界种子（平台端 + 初始位姿一致）
#   --with-semantic   附带语义地图节点（需相机/检测；孪生侧用 det_inject.py 手动喂）
#   --with-camera     附带 usb_cam + 检测节点（实车硬件）
#   --no-web 不起看板桥；--no-nav 不起导航栈
#   --remote          两机拓扑：跳过平台端启动（平台在笔记本跑；需 export SIM_GATEWAY_WS）
#   --rebuild-map     强制重建真值图
#
# 日志：$SIM/logs/run_<时间戳>/<组件>.log；进程记录：同目录 run_all.pids
# =============================================================================

# ------------------------- 配置区（可用环境变量覆盖） -------------------------
WS="${WS:-$HOME/workspace/zongshe_sum/stage3}"
PLAT="${PLAT:-$HOME/workspace/zs3_fyue/embodied-sim-lite-master}"
SIM="${SIM:-$HOME/sim_ops}"
SEED="${SEED:-42}"
SLIP="${SLIP:-}"                                  # 空＝不传 --slip（odom≡真值）
NAV_MAP="${NAV_MAP:-$SIM/maps/map_gt.yaml}"
NAV_PARAMS="${NAV_PARAMS:-$SIM/nav2_params_sim.yaml}"
START_POSE="${START_POSE:-8.08 6.24 88}"          # x y yaw-deg（seed=42 起点真值）
GATEWAY_WS="${SIM_GATEWAY_WS:-}"                  # 两机拓扑：ws://<笔记本IP>:8000/ws
LLM_TEMP="${LLM_TEMP:-0.2}"
# ------------------------- 配置区结束 ------------------------------------------

LOGDIR="$SIM/logs/run_$(date +%m%d_%H%M%S)"
PIDFILE="$SIM/logs/run_all.pids"      # 固定路径——stop/status 与 up 共用

info()  { echo -e "\033[1;34m[run_all]\033[0m $*"; }
warn()  { echo -e "\033[1;33m[run_all]\033[0m $*"; }
error() { echo -e "\033[1;31m[run_all]\033[0m $*"; }

# start_one <名称> <工作目录> <环境串"K=V K2=V2"> <命令...>
# 每个组件用 setsid 独立进程组，停的时候按组杀，不拖泥带水
start_one() {
    local name="$1" dir="$2" envs="$3"; shift 3
    local log="$LOGDIR/$name.log"
    local cmd=(setsid bash -c 'cd "$1"; shift; exec "$@"' _ "$dir")
    [ -n "$envs" ] && cmd+=(env $envs)
    "${cmd[@]}" "$@" >"$log" 2>&1 &
    local pid=$!
    echo "$pid $name" >>"$PIDFILE"
    info "起 $name (pid=$pid, log=$log)"
}

# wait_cond <名称> <超时秒> <条件命令串> —— 串执行成功即通过
wait_cond() {
    local name="$1" t="$2" cond="$3"
    local n=0
    while [ $n -lt $t ]; do
        bash -c "$cond" >/dev/null 2>&1 && { info "✓ $name"; return 0; }
        sleep 1; n=$((n+1))
    done
    error "✗ $name 超时（${t}s）——查 $LOGDIR 对应日志"
    return 1
}

ros_env() {
    if [ -f /opt/ros/humble/setup.bash ]; then
        source /opt/ros/humble/setup.bash
    else
        error "未找到 /opt/ros/humble/setup.bash（本组环境口径＝humble）"; return 1
    fi
}

preflight() {
    mkdir -p "$LOGDIR" "$SIM/maps" "$SIM/logs"
    : >"$PIDFILE"
    # 1. 平台目录与入口齐
    [ -f "$PLAT/nav_gateway.py" ] || { error "找不到平台入口 $PLAT/nav_gateway.py（PLAT 配置错？）"; return 1; }
    # 2. ROS 环境
    ros_env || return 1
    # 3. 清桥接残留（双实例会导致 /odom /scan 双源发布、定位发散）
    pkill -f ros_bridge 2>/dev/null; sleep 1
    # 4. 端口 8000 空闲（静态世界网关与默认入口不得同跑）
    ss -tlnp 2>/dev/null | grep -q :8000 && { error "8000 端口被占——先 bash $0 stop 清残留"; return 1; }
    # 5. 真值图：缺则生成
    if [ ! -f "$SIM/maps/map_gt.pgm" ] || [ "${REBUILD_MAP:-}" = "1" ]; then
        info "生成真值图（seed=$SEED）..."
        (cd "$PLAT" && python3 make_gt_map.py --seed "$SEED" --out "$SIM/maps") || { error "真值图生成失败"; return 1; }
    fi
    # 6. 导航参数：缺则自动生成（RPP/禁倒车/预置初始位姿）
    if [ ! -f "$NAV_PARAMS" ]; then
        info "生成导航参数 $NAV_PARAMS ..."
        python3 "$WS/task4_nav2_finddisable/scripts/make_nav2_params_navmode.py" --out "$NAV_PARAMS" || { error "导航参数生成失败"; return 1; }
    fi
    [ -f "$NAV_MAP" ] || { error "导航地图不存在：$NAV_MAP（--map 指定）"; return 1; }
    # 7. LLM 环境提示（agent 会读环境变量，缺省读 ~/.llm_key_t7.txt）
    if [ -z "$LLM_API_KEY" ] && [ ! -f "$HOME/.llm_key_t7.txt" ]; then
        warn "未检测到 LLM 密钥（LLM_API_KEY / ~/.llm_key_t7.txt）——智能体调用会失败"
    fi
    info "预检通过（日志目录 $LOGDIR）"
}

up() {
    preflight || return 1

    # ---- 1. 平台端（笔记本/本机）：真值图 + 静态世界网关 ----
    if [ "$REMOTE" = "1" ]; then
        info "跳过平台端启动（--remote 两机拓扑，平台在笔记本跑）"
    else
        SLIP_ARG=(); [ -n "$SLIP" ] && SLIP_ARG=(--slip "$SLIP")
        start_one gateway "$PLAT" "" python3 nav_gateway.py --seed "$SEED" "${SLIP_ARG[@]}"
    fi

    # ---- 2. 桥接（树莓派/本机）：/odom /scan tf ----
    BRIDGE_ENV=""; [ -n "$GATEWAY_WS" ] && BRIDGE_ENV="SIM_GATEWAY_WS=$GATEWAY_WS"
    start_one bridge "$PLAT" "$BRIDGE_ENV" python3 ros_bridge.py

    # ---- 3. 导航栈 ----
    if [ "$NO_NAV" != "1" ]; then
        if [ "$AMCL" = "1" ]; then
            # AMCL 定位栈：定位 + 初始位姿 + 导航
            read -r POSE_X POSE_Y POSE_YAW <<<"$START_POSE"
            cat >"$LOGDIR/start_amcl.sh" <<EOF
source /opt/ros/humble/setup.bash
ros2 launch nav2_bringup localization_launch.py map:=$NAV_MAP use_sim_time:=false &
LPID=\$!
sleep 6
python3 $WS/task3_slamreliance/set_initial_pose.py --x $POSE_X --y $POSE_Y --yaw-deg $POSE_YAW
wait \$LPID
EOF
            start_one amcl_stack "$LOGDIR" "" bash start_amcl.sh
        else
            # 真值定位栈（map→odom 恒等；要求网关无漂移）
            [ -n "$SLIP" ] && warn "真值定位栈要求里程计≡真值，建议不传 --slip（或改用 --amcl）"
            start_one nav_stack "$WS/task4_nav2_finddisable/scripts" "" \
                bash nav_stack_truthloc.sh "$NAV_MAP" "$NAV_PARAMS"
        fi
    fi

    # ---- 4. 语义地图（可选；孪生侧无相机，用 det_inject.py 手动喂检测）----
    if [ "$WITH_SEMANTIC" = "1" ]; then
        if [ -f "$WS/task6_semanticmap/semantic_mapper.py" ]; then
            start_one semantic "$WS/task6_semanticmap" "" \
                python3 semantic_mapper.py --ros-args -p pose_source:=tf -p r:=1.0 \
                -p conf_th:=0.5 -p merge_radius:=1.0
        else
            warn "semantic_mapper.py 不在仓库（课程骨架）——跳过语义地图节点"
        fi
    fi

    # ---- 5. 相机 + 检测（可选，实车硬件）----
    if [ "$WITH_CAMERA" = "1" ]; then
        start_one usb_cam "" "" ros2 run usb_cam usb_cam_node_exe --ros-args \
            -p image_width:=640 -p image_height:=480
        if command -v detector_node >/dev/null 2>&1 || [ -f "$WS/task5_camera/detector_node.py" ]; then
            start_one detector "$WS/task5_camera" "" python3 detector_node.py --ros-args -p conf_th:=0.5
        else
            warn "detector_node.py 不在仓库（课程骨架）——跳过检测节点"
        fi
    fi

    # ---- 6. 智能体（T08 状态机）----
    # 本组 agent_loop.py 是 one-shot 实现（启动带指令跑完状态机即退出），无订阅驻守模式。
    # 常驻订阅 /agent/instruction 的实现待后续接入；本脚本用 --demo "指令" 触发 one-shot。

    # ---- 7. 监控看板桥（T10；骨架文件不在仓库时跳过）----
    if [ "$NO_WEB" != "1" ]; then
        WEB_BRIDGE="${WEB_BRIDGE:-}"
        for cand in "$WEB_BRIDGE" "$WS/task10/web_bridge.py" "$WS/web_bridge.py"; do
            [ -n "$cand" ] && [ -f "$cand" ] && WEB_BRIDGE="$cand" && break
        done
        if [ -n "$WEB_BRIDGE" ] && [ "$WEB_BRIDGE" != "SKIP" ]; then
            start_one web_bridge "$(dirname "$WEB_BRIDGE")" "" python3 "$(basename "$WEB_BRIDGE")"
        else
            warn "web_bridge.py 不在仓库（课程骨架）——跳过看板桥；浏览器开 http://<IP>:5000 时再补"
        fi
    fi

    # ---- 8. 健康检查 ----
    info "等待链路就绪..."
    ROS_CMD='source /opt/ros/humble/setup.bash; '
    FAIL=0
    wait_cond "网关 :8000"       15 "ss -tlnp | grep -q :8000" || FAIL=1
    wait_cond "桥接 /odom /scan" 20 "$ROS_CMD ros2 topic list | grep -qE '/odom|/scan'" || FAIL=1
    if [ "$NO_NAV" != "1" ]; then
        if [ "$AMCL" = "1" ]; then
            wait_cond "定位 /amcl_pose" 45 "$ROS_CMD timeout 5 ros2 topic echo /amcl_pose --once" || FAIL=1
        else
            # 真值定位栈不跑 AMCL（map→odom 恒等），健康判据＝/map 有数据＋导航栈激活
            wait_cond "导航 /map"       45 "$ROS_CMD timeout 10 ros2 topic echo /map --once" || FAIL=1
            wait_cond "导航栈激活"      15 "$ROS_CMD ros2 node list | grep -q bt_navigator" || FAIL=1
        fi
    fi
    [ "$NO_WEB"   != "1" ] && [ -n "$WEB_BRIDGE" ] && { wait_cond "看板 :5000" 10 "ss -tlnp | grep -q :5000" || FAIL=1; }

    # ---- 9. 演示指令（可选，one-shot 干跑）----
    if [ -n "${DEMO:-}" ] && [ "$FAIL" = "0" ]; then
        [ -f "$WS/task8/agent_loop.py" ] || { error "agent_loop.py 不在 $WS/task8"; FAIL=1; }
        info "执行演示指令（one-shot 干跑，日志 $LOGDIR/demo_agent.log）：$DEMO"
        start_one demo_agent "$WS/task8" "" python3 agent_loop.py --dry-run --temperature "$LLM_TEMP" "$DEMO"
        sleep 1
    fi

    [ "$FAIL" = "0" ] && info "全部就绪 ✔（日志 $LOGDIR；看板 http://<本机IP>:5000）" \
                     || error "部分组件未就绪——查 $LOGDIR 对应日志"
}

status() {
    ros_env || return 1
    echo "---- run_all 健康检查 ----"
    ss -tlnp 2>/dev/null | grep -q :8000 && echo "✓ 网关 :8000" || echo "✗ 网关 :8000 未起"
    timeout 3 ros2 topic echo /odom --once >/dev/null 2>&1 && echo "✓ 桥接 /odom（有数据）" || echo "✗ /odom 无数据"
    timeout 8 ros2 topic echo /map --once >/dev/null 2>&1 && echo "✓ 导航 /map（真值栈）" || echo "✗ /map 无"
    timeout 3 ros2 topic echo /amcl_pose --once >/dev/null 2>&1 && echo "✓ 定位 /amcl_pose（AMCL 栈）" || echo "✗ /amcl_pose 无（真值栈正常无此项）"
    ss -tlnp 2>/dev/null | grep -q :5000 && echo "✓ 看板 :5000" || echo "✗ 看板 :5000 未起"
    echo "（智能体为 one-shot 模式：bash run_all.sh up --demo \"指令\" 触发）"
    if [ -f "$SIM/chain.jsonl" ]; then echo "---- 证据链最近 3 条 ----"; tail -3 "$SIM/chain.jsonl"; fi
    echo "---- 进程记录（$PIDFILE）----"; [ -f "$PIDFILE" ] && cat "$PIDFILE" || echo "（无——没跑过 up？）"
}

stop() {
    info "停止全部组件..."
    if [ -f "$PIDFILE" ]; then
        while read -r pid name; do
            kill -- -"$pid" 2>/dev/null && info "已停 $name (组 $pid)"
        done <"$PIDFILE"
        rm -f "$PIDFILE"
    fi
    # 兜底清残留（进程组外的孤儿）
    pkill -f ros_bridge     2>/dev/null
    pkill -f nav_gateway    2>/dev/null
    pkill -f slam_toolbox   2>/dev/null
    pkill -f agent_loop     2>/dev/null
    pkill -f web_bridge     2>/dev/null
    pkill -f navigation_launch 2>/dev/null
    pkill -f localization_launch 2>/dev/null
    pkill -f map_server     2>/dev/null
    sleep 2
    ss -tlnp 2>/dev/null | grep -qE ':8000|:5000' && warn "8000/5000 仍有占用——手动查 ss -tlnp" \
                                                  || info "清理完成（8000/5000 已空）"
}

usage() {
    sed -n '2,30p' "$0" | sed 's/^# \{0,1\}//'
}

AMCL=0; REMOTE=0; NO_NAV=0; NO_WEB=0
WITH_SEMANTIC=0; WITH_CAMERA=0; REBUILD_MAP=0; DEMO=""
# 子命令可省：第一个参数以 - 开头时默认 up（如 --help、--amcl）
if [ $# -gt 0 ] && [ "${1#-}" = "$1" ]; then
    CMD="$1"; shift
else
    CMD="up"
fi
while [ $# -gt 0 ]; do
    case "$1" in
        --amcl)         AMCL=1 ;;
        --slip)         SLIP="$2"; shift ;;
        --map)          NAV_MAP="$2"; shift ;;
        --params)       NAV_PARAMS="$2"; shift ;;
        --seed)         SEED="$2"; shift ;;
        --demo)         DEMO="$2"; shift ;;
        --with-semantic) WITH_SEMANTIC=1 ;;
        --with-camera)  WITH_CAMERA=1 ;;
        --no-web)       NO_WEB=1 ;;
        --no-nav)       NO_NAV=1 ;;
        --remote)       REMOTE=1 ;;
        --rebuild-map)  REBUILD_MAP=1 ;;
        -h|--help)      usage; exit 0 ;;
        *)              error "未知参数 $1"; usage; exit 1 ;;
    esac
    shift
done

case "$CMD" in
    up)     up ;;
    status) status ;;
    stop)   stop ;;
    *)      error "子命令只能是 up / status / stop"; usage; exit 1 ;;
esac
