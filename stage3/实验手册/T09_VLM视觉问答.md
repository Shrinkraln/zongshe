# T09 · VLM 视觉问答（task9 · task9.pptx）

**交付能力**：拍照问答 API `capture_and_describe(question)` → `{answer, yolo, consistent, image_path}`。
工程价值：给机器人装上"会看的眼睛"——到达确认（Nav2 说到了，看一眼画面核实）、
目标核实（语义地图说这里有杯子，VLM 看"现在还在不在"）、开放式汇报（YOLO 只认 80 类，VLM 开放描述）。
**三件套返回**：VLM 回答永远不单独出现，同帧 YOLO 标签＋一致性标记随行——汇报可核验。

## 原理速览

1. **图文混合消息**：`grab → resize 640 → JPEG → base64 → data URL`，user 的 content 变为
   `[{type: image_url, …}, {type: text, …}]`。**resize 必须在 imencode 之前**（按图计费：
   分辨率越高 token 越多越贵越慢）；data URL 前缀 `data:image/jpeg;base64,` 拼错即乱码；temperature 0.1。
2. **三句约束提示词**（逐字写进每次请求）："只描述确定看到的"／"看不清必须说看不清"／"给每个结论标注画面依据"。
   约束能把幻觉率压下来，**压不到零**——提示词只移动概率、不删除概率。
3. **交叉验证有效的前提：两个信源错误独立且性质相反**——YOLO 只会漏（不生成不存在的描述），
   VLM 只会编（什么都能答）。一个漏、一个编，才能互相兜底。冲突时：标记冲突、降低置信、必要时二次拍摄——**都不直接信**。

## 环境搭建

```bash
[ -n "$VLM_API_KEY" ] && [ -n "$VLM_BASE_URL" ] && echo 已设置    # 只验证存在；换模型只改 env，代码不动
ros2 topic hz /detections          # T05 检测节点在跑（同帧 YOLO 标签来源）
# 模型：qwen-vl / GLM-4V 级，OpenAI 兼容；本机代理/httpx 三坑同 T07 处理
```

## 代码实现

### 1. vlm_client（三件套返回）
```python
def capture_and_describe(question):
    frame = camera.grab()
    frame = cv2.resize(frame, (640, int(frame.shape[0] * 640 / frame.shape[1])))  # resize 在 imencode 前
    ok, jpg = cv2.imencode('.jpg', frame); b64 = base64.b64encode(jpg).decode()
    rsp = client.chat.completions.create(model=os.environ['VLM_MODEL'], temperature=0.1,
        messages=[{'role': 'user', 'content': [
            {'type': 'image_url', 'image_url': {'url': f'data:image/jpeg;base64,{b64}'}},
            {'type': 'text', 'text': question + CONSTRAINTS}]}])     # 三句约束
    answer = rsp.choices[0].message.content
    yolo = latest_detections()                                       # 同帧 YOLO 标签（T05）
    counter.log(question, config, resolution=640)                    # 调用计数器（计费控制）
    return {'answer': answer, 'yolo': yolo,
            'consistent': cross_check(question, answer, yolo),
            'image_path': save_original(frame)}                      # 存原图路径（不存缩略图）
```
```bash
python3 vlm_client.py --question "画面中有几个人" --config strict
# 预期回显：{"answer": "…（含画面依据）", "yolo": ["person", …], "consistent": "consistent",
#            "image_path": "…", "calls": 1}
```
首拍判据：回显含三件套与原图路径；计数器为 1、日志一行（时间戳/分辨率/问题/配置）。
AI 起草代码审计四点：resize 在 imencode 前／data URL 前缀对／temperature 0.1／取同帧 YOLO。

### 2. cross_check 三态（按断言比较）
```python
MAP = {"人": "person", "杯子": "cup", "瓶子": "bottle", "背包": "backpack"}   # 本组维护
NEG = ["没有", "未见", "无", "不存在", "看不到"]      # 否定先于肯定（避免子串"有"误判）
UNC = ["不确定", "看不清", "无法确认"]
def cross_check(question, answer, yolo_labels):
    if any(u in answer for u in UNC): return "uncertain"
    scope = [cn for cn in MAP if cn in question] or list(MAP)    # 只比问题涉及的类别
    for cn in scope:
        a, y = assertion(answer, cn), (MAP[cn] in yolo_labels)
        if a == "yes" and not y: return "conflict"   # VLM 断言有，YOLO 缺
        if a == "no" and y:      return "conflict"   # YOLO 检出，VLM 断言没有
    return "consistent"                              # 一方未提及 → 不比较
```
否定句测试："画面中没有人"＋YOLO 有 person → conflict（"没有人"不得判为"有人"）。
三态各至少一例（或说明未出现）。**不用集合相等式判定**（`set(said)==set(seen)` 几乎每次报 conflict，常亮的标记没有信息量）。

### 3. 幻觉率实测（产品验收口径）
```bash
# 场景集：20 张（远景/近景/逆光/局部特写）——先人写真值，再问 VLM（防锚定）
python3 vlm_client.py --image imgs/01.jpg --question "画面中有几个人" --config strict   # Q1 计数
python3 vlm_client.py --image imgs/01.jpg --question "画面中有灭火器吗" --config none    # Q2 存在（真值＝无）
# 两配置对照：有约束（三句）/ 无约束，同图同题；5 张另加 Q3（真有物）
```
统计：Q1 正确率（计数弱的量化）／**Q2 无中生有率（回答"有"/20，人工核对）**／Q3 正确率／"不确定"比例单独计。
预期结论：约束显著降低无中生有率，**但不归零**——残余几个百分点撑起三件套汇报存在的全部理由。
幻觉样本（无中生有且给出位置颜色）抄原文入案例表。

### 4. 仲裁策略（信源冲突怎么办）
| 情形 | 动作 | 理由（挂本组实测数据） |
|---|---|---|
| 计数题 | 信谁/标记 | "本组 VLM 计数正确率 X%" |
| 存在题 | 人工核对为准 | 有/无以人工核对判读 |
| 开放题 | VLM＋YOLO 标记 | 80 类外只有 VLM 能答 |
| conflict | 标记、降置信、二次拍摄 | 本组冲突案例数 |

现场演示：同一帧 YOLO 有 person、VLM 说"没有人"——信谁？**都不直接信**：标记冲突、降置信、二次拍摄。
把"不确定"如实上报，比替系统硬拍板专业。

### 5. 全栈首航（一条指令走五个模块）
```bash
# 指令"去讲台看看有没有人"→ plan()（T07）→ audit（T08）→ navigate_to（T04）→
# capture_and_describe（本模块，相机实拍）→ 三件套汇报（T10 上界面）
```
有据汇报判据：不合格＝"讲台没人"；合格＝"画面中未见人——YOLO 无 person，VLM 未见人员、依据是…，标记一致"。

## 成本控制（按图计费）

- 分辨率 640 宽是精度/成本/延迟的折中旋钮（看清教室足够）；降 480 省 token。
- 调用计数器每次记账；异常消耗首要嫌疑是写进循环的调用。
- 额度尽/断网时的降级预案见 T11（L1 本地小模型 / L2 只保留 stop 与遥控）。

## 常见坑

| 坑 | 处理 |
|---|---|
| 漏 resize | 按图计费翻倍——resize 必须在 imencode 前 |
| data URL 前缀错（png vs jpeg） | 前缀与编码格式必须一致 |
| 集合相等式 cross_check | 几乎每次报 conflict——按断言比较，未提及不比较 |
| 无中生有率不为零 | 制度补偿（三件套＋交叉验证），不是再优化提示词 |
| "计数一律信 YOLO" | AI 建议无数据依据——规则挂本组实测正确率 |

## 交付物

- capture_and_describe 三件套实现（含计数器、原图归档；含人像照片只作本组核验不入公共目录）
- 幻觉率实测表（两配置对照——约束有效的量化依据）＋交叉验证三态与仲裁规则
- 全栈首航录屏（三件套齐全、汇报有据）——产品 demo 级产出
