# 测试运行方法

在工程根目录执行（无头模式，建议先设置本地用户目录避免写系统区）：

    export APPDATA="$(pwd)/.godot_user"
    GODOT="C:/Users/dzy/Desktop/Godot_v4.7.2-stable_win64_console.exe"

    "$GODOT" --headless --path . --script res://tests/smoke_test.gd            # 冒烟
    "$GODOT" --headless --path . --script res://tests/stage1_test.gd           # 状态模型
    "$GODOT" --headless --path . --script res://tests/stage2_test.gd           # 地图与控制
    "$GODOT" --headless --path . --script res://tests/stage3_test.gd           # 派系/算子/修饰符
    "$GODOT" --headless --path . --script res://tests/stage4_test.gd           # 卡牌与牌堆
    "$GODOT" --headless --path . --script res://tests/stage5_test.gd           # 行动阶段
    "$GODOT" --headless --path . --script res://tests/stage6_test.gd           # 议会
    "$GODOT" --headless --path . --script res://tests/stage7_test.gd           # 战争
    "$GODOT" --headless --path . --script res://tests/stage8_test.gd           # 六回合总机
    "$GODOT" --headless --path . --script res://tests/stage9_test.gd           # 胜负与记分
    "$GODOT" --headless --path . --script res://tests/stage10_test.gd          # 主场景可加载
    "$GODOT" --headless --path . --script res://tests/stage11_test.gd          # 科学院/人数变体
    "$GODOT" --headless --path . --script res://tests/stage12_cards_test.gd    # 117 张卡全部可执行
    "$GODOT" --headless --path . --script res://tests/stage12_session_test.gd  # 交互状态机 + AI 全自动对局
    "$GODOT" --headless --path . --script res://tests/stage12_ui_test.gd       # UI 端到端（模拟点击打完一局）
    "$GODOT" --headless --path . --script res://tests/stage13_variants_test.gd # 2/3/4/5 人座次表 + 代打归属 + 往返
    "$GODOT" --headless --path . --script res://tests/stage13_ui_test.gd       # 遮挡交接 + 变体座位 + 单人分 AI
    "$GODOT" --headless --path . --script res://tests/stage15_v3_test.gd       # v3.0 机制验收 + 百局五派胜率平衡审计

期望各输出对应 `PASS`（退出码 0）。任何 `FAIL` 行表示该阶段验收未通过。
改动任何规则模块后请**全量重跑**（回归）；新增阶段请同时新增测试脚本。

## 注意

- `stage7_test.gd` 开头会把 `War.wave_bonus` 置 0，用它校验规则书原文波次（10/12/14）下的机制；
  默认的 `+8` 是自动对局校准值，见 README「平衡校准」。
- 任意测试若输出 `PASS` 即为通过；`FAIL:` 开头的行会列出具体断言。
- `tests/_shot.gd` 是开发工具（不是测试）：需要在**有渲染**的模式下运行，会把画面存成 PNG：
  `"$GODOT" --path . --script res://tests/_shot.gd`
  可用环境变量控制截图状态：
  `SHOT_FACTION`（单人开局并推进到玩家行动）、`SHOT_MODE=start`（开局面板，可配 `SHOT_PLAYERS`）、
  `SHOT_MODE=handoff`（遮挡交接界面，可配 `SHOT_PLAYERS`）、`SHOT_TAB=0..4`（右侧选项卡）、`SHOT_NAME`（文件名）。
