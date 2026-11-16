# T07 · LLM 智能体（task7 · task7_loadLLM.pptx）

**交付能力**：自然语言 → 结构化工具调用（tool_calls）的"大脑"。
工程价值：**用 Function Calling 而不是自由文本解析**——自由文本"好的我这就前往 2.1、3.5 附近～"
需要正则提取数字（提错一位车去错地方、一个语气词即崩溃）；tool_calls `{name, arguments}` 字段可校验、非法可拒绝。
这是具身智能产品"说人话就能用"的关键一环，也是 T08 审计层的被审对象。

## 环境搭建

```bash
pip install openai jsonschema
[ -n "$LLM_API_KEY" ] && [ -n "$LLM_BASE_URL" ] && echo 已设置    # 只验证存在，不打印值
# 平台可替换：DeepSeek/通义/GLM 均兼容 OpenAI 接口——换平台只改 LLM_BASE_URL/LLM_MODEL，代码不动
# 缺省密钥文件 ~/.llm_key_t7.txt（chmod 600）
```
**本机三坑（新脚本直接带上，详见 README）**：剔除 socks 代理；`Accept-Encoding: identity`；密钥文件缺省。

## 代码实现

### 1. 工具集设计（五件套＝能力边界）
```python
# schemas.py —— 工具集就是机器人能力的白名单
TOOLS = [
  {"name": "navigate_to",      "description": "导航到地图坐标点。只能使用语义地图或预设点位中存在的位置。",
   "parameters": {"type": "object",
     "properties": {"x": {"type": "number"}, "y": {"type": "number"}, "label": {"type": "string"}},
     "required": ["x", "y"]}},
  {"name": "get_semantic_map", "description": "读取当前世界状态清单（语义地图）", "parameters": {"type": "object", "properties": {}}},
  {"name": "capture_and_describe", "description": "拍照并描述画面（T09 实现）",
   "parameters": {"type": "object", "properties": {"question": {"type": "string"}}, "required": ["question"]}},
  {"name": "say",              "description": "语音/文字播报", "parameters": {"type": "object",
    "properties": {"text": {"type": "string"}}, "required": ["text"]}},
  {"name": "stop",             "description": "最高优先级、无条件可用：停止并进入安全状态", "parameters": {"type": "object", "properties": {}}},
]
```
设计要点：description 是一份让模型无法误解的说明书（"只能使用语义地图或预设点位中存在的位置"＝一条纪律写进说明书）；
JSON Schema 的 required/type 是机器可执行的判据；stop 无条件可用（上位机失效机器人仍安全）。

### 2. 规划器（干跑链路）
```python
# llm_planner.py 骨架
client = OpenAI(base_url=os.environ['LLM_BASE_URL'], api_key=os.environ['LLM_API_KEY'])
SYSTEM = ("你是差速轮式机器人的任务规划器。只能调用提供的工具，不得编造工具或参数。"
          "无法完成的任务：用文字说明原因；信息不足：追问缺失信息，不要猜一个执行。"
          "只能依据下方世界状态中存在的点位与物体规划。\n"
          + world_state)          # 语义地图摘要＋电量/位姿——每次请求注入（模型无跨请求记忆）
def plan(instruction, temperature):
    rsp = client.chat.completions.create(model=os.environ.get('LLM_MODEL'),
        temperature=temperature, tools=TOOLS,
        messages=[{'role': 'system', 'content': SYSTEM},
                  {'role': 'user', 'content': instruction}])
    return rsp.choices[0].message   # tool_calls 列表 或 拒绝文字——两种都合法
# --dry-run：只打印 [{name, arguments}] 与拒绝文字；不调服务、不驱动实车；写 plan_log_G42.jsonl
```
```bash
python3 llm_planner.py --dry-run --temperature 0.2 "去门口"
# 期望：[{"name": "navigate_to", "arguments": {"x": …, "y": …, "label": "W1_door"}}]
```
判据：① 输出形态合法（tool_calls 或文字拒绝）② **坐标来自语义地图或命名点位**（清单外坐标＝第一号幻觉标本）
③ 日志含指令、温度、时间戳、原文（可复算）。

### 3. Schema 校验器（硬约束——防幻觉的第一道制度）
```python
# schema_check.py
import jsonschema
def schema_check(call):
    if call.name not in SCHEMAS:                          # 关卡① 白名单
        return False, f"编造工具: {call.name}"
    try:
        jsonschema.validate(call.arguments, SCHEMAS[call.name]["parameters"])  # 关卡② 参数
    except jsonschema.ValidationError as e:
        return False, f"参数非法: {e.message}"
    return True, "OK"
```
```bash
python3 schema_check.py
# 三种坏调用必须全拒且理由可读：
#   pick_up(...)                       → 拒：编造工具: pick_up
#   navigate_to 缺 y                   → 拒：参数非法: 'y' is a required property
#   x = "门口附近"                     → 拒：参数非法: ... is not of type 'number'
```
**禁止猜测修复**：缺 y 不得补默认值——补的值是对概率组件意图的猜测，会把幻觉合法化送进物理世界。
修复权属于重新规划，不属于校验器。被拒样本抄原文入幻觉案例表（校验器同时是采样器）。

### 4. 温度选择与一致性（部署口径）
```bash
for t in 0.2 0.8; do for i in $(seq 1 10); do
  python3 llm_planner.py --dry-run --temperature $t "到桌子那，看看上面有什么" >> audit_common_$t.log
done; done
python3 audit_stats.py    # 一致率＝最常见工具名序列出现次数/10；变体数
```
工程结论（本组实测口径）：temperature 是**收敛旋钮不是正确性旋钮**——
T 只调分布尖锐程度（0.2 尖锐/0.8 平坦）；低 T 也可能稳定地给出同一个错计划（收敛≠正确）。
**部署取低 T（0.2）为的是可复现：可验证、可回归、可审计**。
提示词能压低幻觉概率，不能压到零——所以 T08 的审计层不是可选项，是必须项。

## 常见坑（本机实测）

| 坑 | 处理 |
|---|---|
| `Unknown scheme for proxy URL`（socks://127.0.0.1:7897） | 建 client 前剔除 socks 类代理 |
| `TypeError: process() takes no keyword arguments` | httpx2 brotli 缺陷——`default_headers={"Accept-Encoding": "identity"}` |
| AI 给 say 加了 volume 字段 | 编造字段＝给模型一个不存在的旋钮——对照五件套逐字段核对删除 |
| 缺字段自动补默认值 | 一律拒绝并入册——修复权属于重新规划 |
| 编造工具（如 pick_up）语气笃定 | 幻觉原生形态——白名单拦截，提示词拦不住 |

## 交付物

- 五件套 schema（冻结，哈希存档——T08 复用同一份）
- llm_planner.py 干跑链路＋plan_log 日志
- schema_check 校验器（三种坏调用全拒）——T08 审计层第一道关（白名单）的雏形
- 两档温度一致率数据（部署取 0.2 的依据）
