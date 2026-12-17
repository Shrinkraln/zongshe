# progress · 综III期末 会话日志

## 会话 1 · 2026-11-16（当堂两步实验日）· 规划启动

**完成：**
- 提取《综III期末课_成果交付与收尾.pptx》全部 7 页：五道卡口判据、12-28 提交清单、双通道要求、当堂步4/步9 参数。
- 盘点现有资产：实验手册 T03–T11＋README、run_all.sh、task8 状态机/审计器、task7 规划器、task1 看板设计、期中报告硬件口径。
- 建立 final/ 规划三件套（task_plan.md／findings.md／progress.md）。

**结论：**
- 通道A 主线＝三指令现场演示＋审计看板三件套＋chain.jsonl；审计网页是核心交付物之一，本轮起建。
- 手动证据（录屏/签核/场地布置/当堂两步）明确留给用户；Claude 负责环境、代码、模板与干跑。

**用户确认（2026-11-16）：**
1. 实车已到位：主控＝Ubuntu（非树莓派），雷达＋摄像头直连主控，小车↔笔记本当前有线（后续考虑无线）→ Phase 3/4 可提前，审计网页桥部署在小车主控。
2. 不管当堂课 PDF——当堂两步（步4/步9）完全用户侧，本规划不再安排准备工作。
3. 需要「直观的期末所需材料」总览——本轮出可视化总览页（artifact）。

**仍待确认：**
1. 组号 Gnn（命名族、打包名）
2. 演示场地与日期（决定建图与布置安排）

**下一步：**
- [x] 出「期末验收材料总览」可视化页 → final/overview.html（本地打开；Artifact 托管被拒：会话以 ANTHROPIC_AUTH_TOKEN 认证，需 claude.ai 登录，不影响本地交付）。
- [x] P1.1 审计网页（web_bridge.py＋dashboard.html）→ 孪生端到端验证通过（详见下）。
- [x] P1.2 状态机驻场 agent_serve.py → 干跑闭环验证通过。
- [ ] P1.3 三指令孪生干跑（巡检/寻物/陷阱，含陷阱有据拒绝两口径）。
- [ ] P1.4 模板起草（签核表/核验表/台账/判定书/答辩骨架）。

**本轮实测（2026-11-16，孪生平台真跑）：**
- 冒烟六项全过：socket 连接｜pose 10Hz/scan 5Hz/map 送达｜指令入链｜offline/online 入链｜chain 单调｜ROS audit 事件经桥赋时上屏、拒绝证据原文保留。
- 指令回路：看板 nl_instruction → /agent/instruction 收到原文。
- 端到端干跑：指令→plan→audit(放行+证据)→exec→report(完成+三段式)→chain.jsonl 全链。
- 踩坑并登记：QoS 双轨、静态地图晚连回放、topic pub --once 竞态、冻结语义修正。
- 用户实测反馈「未找到桥」→ 修复：flask_socketio 不托管 socket.io.js（握手处理器接管）→ vendor socket.io.min.js v4.7.5＋桥路由；file:// 双击打开自动找桥（?bridge=IP:5000）。
- 用户布局反馈 → 看板改版：地图与雷达同窗口三档切换（只地图/只雷达/叠加）、相机固定窗口、ResizeObserver 防裁切。
- 用户反馈 → 布局锁死（横幅悬浮不顶布局、整页不滚、上方窗口尺寸稳定）、证据链固定 160px 内滚动、桥与状态机各自后台日志（final/logs/）——冒烟复验全过。
- 已知行为：python-socketio 测试客户端断开后残留 websocket 升级请求会留 400 日志行（werkzeug 拒非握手报文）；浏览器自动回退 polling，不影响功能。
