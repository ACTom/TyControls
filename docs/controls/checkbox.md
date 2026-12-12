# TTyCheckBox

## 1. 概述

TTyCheckBox 是 TyControls 库中的主题化复选框控件，继承自 `TTyCustomControl`。典型用途：单个开关选项（如"记住密码"、"接受条款"），独立切换勾选状态，每次点击在选中/未选中之间切换，互不干扰。

---

## 2. 单元与 typeKey

| 项目 | 值 |
|------|-----|
| 单元 | `tyControls.CheckBox` |
| `GetStyleTypeKey` 返回值 | `'TyCheckBox'` |

在 `.tycss` 文件中，该控件对应的选择器前缀为 `TyCheckBox`。

> **注意：** `TTyRadioButton` 也定义在同一个单元 `tyControls.CheckBox` 中，参见 [radiobutton.md](radiobutton.md)。

```pascal
uses tyControls.CheckBox;
```

---

## 3. 属性表

### 自有 published 属性

| 属性 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `Checked` | `Boolean` | `False` | 复选框当前勾选状态；赋值会触发重绘（已定义 `default False`，可参与 DFM 差量存储）。挂了 `Action` 时跟着动作的 `Checked` 走（与 LCL 的 `TButtonActionLink` 相同：两边一致时才联动，动作推过来的状态不会再执行一次动作） |
| `Caption` | `string` | `''` | 复选框右侧显示的文字标签 |
| `Alignment` | `TLeftRight` | `taRightJustify` | **（API parity 新增）** 指示框在标题的哪一侧。**这个名字在 LCL 里说的不是标题对齐**：`taRightJustify`（默认）= 指示框在左、标题在右（一直以来的样子）；`taLeftJustify` = 指示框挪到**右边**，标题靠着它右对齐。类型 `TLeftRight` 是 `TAlignment` 的子界（只有 `taLeftJustify` / `taRightJustify`），来自 FPC 的 `classesh.inc`。对应 LCL 的 `TCustomCheckBox.Alignment`（`stdctrls.pp:1358`，LCL 靠 `BS_RIGHTBUTTON` 实现，见 `include/customcheckbox.inc:269-274`）。两种摆法宽度完全一样，所以 `AutoSize` / 尺寸下限不受影响。用途：右侧选项列表，以及 RTL 语言的常规顺序。 |
| `WordWrap` | `Boolean` | `False` | 标题在指示框旁边的那一条里自动换行（#422，对应 VCL 的 `WordWrap`）：在空格处断行，中文在字与字之间断行（和 `TTyLabel` 用同一套断行规则）。指示框对齐第一行，和 Windows 一样；几行文字作为一块在控件里垂直居中，比控件高时从顶上排起。开了 `AutoSize` 时宽度保持不变，高度长到放下所有行（不换行时 `AutoSize` 只管宽度）。最小宽度只剩指示框加间距，最小高度按文字里原本的换行算。关着（默认）时一切照旧：一行，放不下用 `...` 截断。 |
| `PreferredHeightAt(AWidth)` | 方法 | — | 在宽度 `AWidth` 下需要的高度（像素），和 `AutoSize` 算出来的一样；单选组、复选组按它给每一行定高。 |
| `Enabled` | `Boolean` | `True` | 为 `False` 时触发 `:disabled`，控件不响应交互 |
| `Font` | `TFont` | 系统默认 | 传递 PPI 给渲染器；字体族与大小优先由主题控制 |
| `Align` | `TAlign` | `alNone` | 父容器内的停靠方式 |
| `Anchors` | `TAnchors` | `[akLeft, akTop]` | 随父控件调整大小时的锚点 |

### 继承的通用成员

TTyCheckBox 继承自 `TTyCustomControl`（`tyControls.Base`）：

| 属性 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `StyleClass` | `string` | `''` | CSS 类名，对应 `.tycss` 选择器的 `.classname` 部分 |
| `Controller` | `TTyCustomStyleController` | `nil`（使用全局 `TyDefaultController`） | 指定使用哪个样式控制器 |

**状态跟踪字段（protected，不 published）：**

| 字段/状态 | 类型 | 说明 |
|-----------|------|------|
| `FHover` | `Boolean` | 鼠标悬停时为 `True`，触发 `:hover` 主题状态 |
| `FPressed` | `Boolean` | 鼠标左键按下时为 `True`，触发 `:active` 主题状态 |
| `Focused` | `Boolean` | 获得键盘焦点时触发 `:focus` 主题状态 |
| `Enabled = False` | — | 触发 `:disabled` 主题状态 |

**构造时自动设置 `TabStop := True`**，支持 Tab 键导航。

---

## 4. 事件

| 事件 | 类型 | 触发时机 |
|------|------|----------|
| `OnClick` | `TNotifyEvent` | `State` 每次改变时：用户点击或代码改 `Checked` / `State`，与 LCL 一致（在 `OnChange` 之后，新状态已就位）。读窗体时、受保护的 `ClicksDisabled` 打开时不触发。 |
| `OnChange` | `TNotifyEvent` | **（API parity 新增）** `Checked` 实际改变时触发（无论交互点击还是程序化 `Checked :=`）；设为当前值不触发。`SetChecked` 在 `FChecked` 变更并 `Invalidate` 后调用。 |

> 除上表外，TTyCheckBox 还暴露**基线事件集**（Tier A 鼠标 / 通用事件 + Tier B 键盘 / 焦点事件，因其为可聚焦的 `TTyCustomControl`）。完整清单见 [../events.md](../events.md)。

---

## 5. 状态与主题

### 支持的伪类状态

| 伪类 | 触发条件 |
|------|----------|
| `:hover` | 鼠标悬停 |
| `:focus` | 获得键盘焦点 |
| `:active` | 鼠标左键按下，**或** `Checked = True`（已勾选，Batch ④）|
| `:disabled` | `Enabled = False` |

> **`:active` 的双重含义（Batch ④）：** `TTyCheckBox` 重写了 `CurrentStates`——**`Checked = True` 且 `Enabled` 时额外加入 `tysActive`**（与 `TTyToggleSwitch` 的 ON↔`:active` 映射同源）。因此 `:active` 规则同时覆盖"鼠标按下"与"已勾选"两种情形，使主题能用 `:active` 表达勾选态的强调外观。

### light.tycss 内置规则摘要

```css
TyCheckBox {
  background: var(--surface);      /* #FFFFFF，勾选框填充色 */
  color: var(--on-surface);        /* #1F2937，文字和勾号颜色 */
  border-color: var(--border);     /* #D1D5DB */
  border-width: 1px;
  border-radius: 3px;              /* 轻微圆角 */
  padding: 4px;                    /* Batch ④：内缩留白 */
}
TyCheckBox:hover    { border-color: var(--accent); }            /* 悬停时边框变蓝 */
TyCheckBox:active   { background: var(--accent); color: #FFFFFF; }  /* 勾选/按下：accent 方框 + 白勾 */
TyCheckBox:disabled { opacity: 0.5; }
```

**渲染细节：** 勾选框尺寸固定为 16×16 逻辑像素（DPI 缩放），勾号（`tgCheck`）用 `TextColor` 绘制。勾选框与文字之间间距为 6 逻辑像素。主题的 `background`、`border-color`、`border-width` 样式作用于**小方块本身**，控件整体背景透明（无整体背景框）。`opacity` 和 `shadow` 属性经由 `DrawFrame` 路径生效（v1.1 已修复），可用于 `:disabled` 态等场景。

**勾选 `:active` 复活（Batch ④）：** 勾选后控件进入 `:active`，主题规则把小方块填成 `var(--accent)`、并把 `color` 置为 `#FFFFFF` 使勾号（tier-b 字形）变白——**accent 方框 + 白勾**。这是"框内"效果：渲染时 **Caption 文字用一份去掉了 `tysActive` 的样式解析**，因此 `:active` 的 `color: #FFFFFF` 不会把标签文字也染白，标签保持常规前景色。规则同时加了 `padding: 4px` 使方块与文字相对控件边缘内缩留白。

---

## 6. 代码示例

```pascal
uses
  tyControls.Controller, tyControls.CheckBox;

// 加载主题
TyDefaultController.LoadTheme('themes/light.tycss');

// 基础复选框
var ChkRemember: TTyCheckBox;
ChkRemember := TTyCheckBox.Create(Self);
ChkRemember.Parent := Self;
ChkRemember.SetBounds(24, 24, 200, 28);
ChkRemember.Caption := '记住密码';
ChkRemember.Checked := False;
ChkRemember.OnClick := @ChkChanged;

// 读取状态
procedure TMainForm.ChkChanged(Sender: TObject);
begin
  if (Sender as TTyCheckBox).Checked then
    ShowMessage('已勾选')
  else
    ShowMessage('已取消');
end;

// 禁用态
ChkRemember.Enabled := False;
```

---

## 7. 注意事项

- **点击即切换：** 一次点击切换一次 `State`，状态一变就触发 `OnClick`，只触发一次；`OnClick` 里读到的已是新值。
- **独立状态：** 每个 `TTyCheckBox` 独立维护自己的 `Checked`，不与其他复选框联动。如需单选互斥行为，应使用 `TTyRadioButton`。
- **代码改状态也触发 `OnClick`：** 和 LCL 一样，`Checked :=` / `State :=` 改变了状态就依次触发 `OnChange`、`OnClick`。在一个复选框的 `OnClick` 里去改另一个复选框（比如"全选"联动）时要防来回触发；子类可以临时打开受保护的 `ClicksDisabled`，只发 `OnChange`。
- **子类拦截状态变化：** 点击、按键、代码改 `State` / `Checked`，只要状态真的变了，都经过受保护的虚方法 `ChangeState`，由它设新状态、再触发 `OnChange` 和 `OnClick`。子类覆盖它，可以在翻转之前拦下（不调 inherited 就不变、不发事件），或者在之后做事；`TTyDBCheckBox` 就是在这里写字段的。
- **:active 视觉效果（Batch ④）：** `:active` 现同时由"鼠标按下"与"已勾选（`Checked = True`）"触发（`CurrentStates` 重写）。主题规则把方框填成 accent 蓝（`var(--accent)`）、勾号变白（`color: #FFFFFF`），形成 accent 方框 + 白勾；**Caption 标签不受影响**——其文字色由一份剔除了 `tysActive` 的样式解析提供，故标签保持常规前景色。
- **opacity / shadow 现已生效（v1.1）：** `DrawFrame` 路径现在同样应用于 `TTyCheckBox` 的外层绘制；`opacity` 和 `shadow` 属性可在主题中正常使用（例如 `TyCheckBox:disabled { opacity: 0.5; }`）。
- **控件整体无背景：** 主题中的 `background` 和 `border` 只作用于小方块本身，控件整体（Caption 文字区域）保持透明，不绘制整体背景框。
- **DFM 序列化：** `Checked` 声明了 `default False`，因此值为 `False` 时不写入 `.lfm`/`.dfm` 文件；值为 `True` 时才写入。
- **右到左镜像：`Alignment` 被覆盖，不是被忽略。** 宿主 `BiDiMode := bdRightToLeft` 时指示框移到标题**右侧**，标题跟着贴过去（仍然紧挨指示框，不会跑到另一头）。注意这是**覆盖**：本来显式设成 `taLeftJustify`（指示框在右）的复选框，镜像后指示框在**左**——开关的两端都翻。`Alignment` 属性本身不会被改写，只是当帧生效的值翻了；LCL 自己也是这么做的（`checklst.pas:199`）。见 [rtl.md](../rtl.md)。
