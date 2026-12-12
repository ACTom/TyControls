# TTyRadioButton

## 1. 概述

TTyRadioButton 是 TyControls 库中的主题化单选按钮控件，继承自 `TTyCustomControl`。典型用途：在一组互斥选项中选择其一（如性别、颜色、方案），同一父容器（`Parent`）下的所有 `TTyRadioButton` 自动互斥——选中一个会取消同组其他选项。

---

## 2. 单元与 typeKey

| 项目 | 值 |
|------|-----|
| 单元 | `tyControls.CheckBox`（与 `TTyCheckBox` 同一单元） |
| `GetStyleTypeKey` 返回值 | `'TyRadioButton'` |

在 `.tycss` 文件中，该控件对应的选择器前缀为 `TyRadioButton`。

```pascal
uses tyControls.CheckBox;   // TTyRadioButton 与 TTyCheckBox 共用此单元
```

---

## 3. 属性表

### 自有 published 属性

| 属性 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `Checked` | `Boolean` | `False` | 单选按钮当前选中状态；设为 `True` 时自动取消同一父容器下**相同 `GroupIndex`** 的其他 `TTyRadioButton` 的选中状态（已定义 `default False`）。挂了 `Action` 时 `Checked` 与 `GroupIndex` 都跟着动作走 |
| `GroupIndex` | `Integer` | `0` | 分组索引。同一 `Parent` 内，只有 `GroupIndex` 相同的 `TTyRadioButton` 之间互斥。不同 `GroupIndex` 的单选按钮彼此独立，从而允许同一父容器内并存多个互斥组，无需为每组使用独立容器。运行时把一个**已选中**的单选按钮改到另一组，它成为那一组唯一选中的一个（组里其余的取消选中）。 |
| `Caption` | `string` | `''` | 单选按钮右侧显示的文字标签 |
| `Alignment` | `TLeftRight` | `taRightJustify` | **（API parity 新增）** 圆点在标题的哪一侧，与 [`TTyCheckBox.Alignment`](checkbox.md) 同名同型同默认值（LCL 在 `TRadioButton` 上转发的就是同一个 `TCustomCheckBox.Alignment`）：`taRightJustify`（默认）= 圆点在左、标题在右；`taLeftJustify` = 圆点挪到**右边**，标题靠着它右对齐。类型 `TLeftRight` 是 `TAlignment` 的子界（只有 `taLeftJustify` / `taRightJustify`），来自 FPC 的 `classesh.inc`。两种摆法宽度完全一样，尺寸不受影响。 |
| `WordWrap` | `Boolean` | `False` | 标题在圆点旁边的那一条里自动换行（#422，对应 VCL 的 `WordWrap`）：在空格处断行，中文在字与字之间断行（和 `TTyLabel` 用同一套断行规则）。圆点对齐第一行，和 Windows 一样；几行文字作为一块在控件里垂直居中，比控件高时从顶上排起。开了 `AutoSize` 时宽度保持不变，高度长到放下所有行（不换行时 `AutoSize` 只管宽度）。最小宽度只剩圆点加间距，最小高度按文字里原本的换行算。关着（默认）时一切照旧：一行，放不下用 `...` 截断。 |
| `PreferredHeightAt(AWidth)` | 方法 | — | 在宽度 `AWidth` 下需要的高度（像素），和 `AutoSize` 算出来的一样；单选组、复选组按它给每一行定高。 |
| `Enabled` | `Boolean` | `True` | 为 `False` 时触发 `:disabled`，控件不响应交互 |
| `Font` | `TFont` | 系统默认 | 传递 PPI 给渲染器；字体族与大小优先由主题控制 |
| `Align` | `TAlign` | `alNone` | 父容器内的停靠方式 |
| `Anchors` | `TAnchors` | `[akLeft, akTop]` | 随父控件调整大小时的锚点 |

### 继承的通用成员

TTyRadioButton 继承自 `TTyCustomControl`（`tyControls.Base`）：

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
| `OnClick` | `TNotifyEvent` | 变为选中时：用户点击或代码设 `Checked := True`，与 LCL 一致（同组其他按钮已取消选中，`OnChange` 已发）。被取消选中的那个不触发；点一个已经选中的也不触发。 |
| `OnChange` | `TNotifyEvent` | **（API parity 新增）** `Checked` 实际改变时触发。选中某个单选钮时：被取消选中的**同组兄弟**各自经过自己的 `SetChecked(False)`，因此**各自触发**其 `OnChange`；随后被选中的本钮再触发自己的 `OnChange`。设为当前值不触发。 |

> 除上表外，TTyRadioButton 还暴露**基线事件集**（Tier A + Tier B，因其为可聚焦的 `TTyCustomControl`）。完整清单见 [../events.md](../events.md)。

---

## 5. 状态与主题

### 支持的伪类状态

| 伪类 | 触发条件 |
|------|----------|
| `:hover` | 鼠标悬停 |
| `:focus` | 获得键盘焦点 |
| `:active` | 鼠标左键按下，**或** `Checked = True`（已选中，Batch ④）|
| `:disabled` | `Enabled = False` |

> **`:active` 的双重含义（Batch ④）：** `TTyRadioButton` 与 `TTyCheckBox` 同源地重写了 `CurrentStates`——**`Checked = True` 且 `Enabled` 时额外加入 `tysActive`**。因此 `:active` 规则同时覆盖"鼠标按下"与"已选中"两种情形。

### light.tycss 内置规则摘要

```css
TyRadioButton {
  background: var(--surface);      /* #FFFFFF，圆形底色 */
  color: var(--on-surface);        /* #1F2937，文字和圆点颜色 */
  border-color: var(--border);     /* #D1D5DB */
  border-width: 1px;
  border-radius: 8px;              /* 等于 BoxSize/2，呈现完整圆形 */
  padding: 4px;                    /* Batch ④：内缩留白 */
}
TyRadioButton:hover    { border-color: var(--accent); }            /* 悬停时边框变蓝 */
TyRadioButton:active   { background: var(--accent); color: #FFFFFF; }  /* 选中/按下：accent 圆圈 + 白点 */
TyRadioButton:disabled { opacity: 0.5; }
```

**渲染细节：** 圆形指示器（`DotRect`）尺寸固定为 16×16 逻辑像素，圆角半径为 `BoxSize div 2`，视觉上为完整圆圈。选中时，内部圆点用 `tgRadioDot` 字形、`TextColor` 颜色绘制。圆圈与文字之间间距为 6 逻辑像素。主题的 `background`、`border-color`、`border-width` 样式作用于**圆圈本身**，控件整体背景透明（无整体背景框）。`opacity` 和 `shadow` 属性经由 `DrawFrame` 路径生效（v1.1 已修复）。

**选中 `:active` 复活（Batch ④）：** 选中后控件进入 `:active`，主题规则把圆圈填成 `var(--accent)`、并把 `color` 置为 `#FFFFFF` 使圆点（tier-b 字形）变白——**accent 圆圈 + 白点**。与 `TTyCheckBox` 一致，这是"框内"效果：渲染时 **Caption 文字用一份去掉了 `tysActive` 的样式解析**，因此标签文字不会被 `:active` 的白色染白，保持常规前景色；规则同时加 `padding: 4px` 内缩留白。

---

## 6. 代码示例

```pascal
uses
  tyControls.Controller, tyControls.CheckBox, tyControls.Panel;

// 加载主题
TyDefaultController.LoadTheme('themes/light.tycss');

// 使用 TTyPanel 作为分组容器
var PanelFruit: TTyPanel;
PanelFruit := TTyPanel.Create(Self);
PanelFruit.Parent := Self;
PanelFruit.Caption := '水果';
PanelFruit.SetBounds(16, 16, 176, 140);

// 在同一 Panel 内添加三个单选按钮（互斥）
var R1, R2, R3: TTyRadioButton;

R1 := TTyRadioButton.Create(PanelFruit);
R1.Parent := PanelFruit;
R1.SetBounds(8, 28, 160, 28);
R1.Caption := '苹果';
R1.Checked := True;   // 默认选中第一项
R1.OnClick := @RadioClicked;

R2 := TTyRadioButton.Create(PanelFruit);
R2.Parent := PanelFruit;
R2.SetBounds(8, 64, 160, 28);
R2.Caption := '香蕉';
R2.OnClick := @RadioClicked;

R3 := TTyRadioButton.Create(PanelFruit);
R3.Parent := PanelFruit;
R3.SetBounds(8, 100, 160, 28);
R3.Caption := '芒果';
R3.OnClick := @RadioClicked;

// 事件处理：Checked 已为 True，可直接读取
procedure TMainForm.RadioClicked(Sender: TObject);
begin
  ShowMessage('选中：' + (Sender as TTyRadioButton).Caption);
end;
```

完整可运行示例参见 `examples/classic/radiobutton/umain.pas`。

### GroupIndex：同一 Parent 内多个独立单选组

```pascal
// 在同一 Panel 内放置两个互不干扰的单选组（GroupIndex 区分）
var G1A, G1B, G2A, G2B: TTyRadioButton;

G1A := TTyRadioButton.Create(PanelFruit);
G1A.Parent := PanelFruit;
G1A.GroupIndex := 0;          // 第一组
G1A.Caption := '苹果';
G1A.Checked := True;

G1B := TTyRadioButton.Create(PanelFruit);
G1B.Parent := PanelFruit;
G1B.GroupIndex := 0;          // 同一组，与 G1A 互斥
G1B.Caption := '香蕉';

G2A := TTyRadioButton.Create(PanelFruit);
G2A.Parent := PanelFruit;
G2A.GroupIndex := 1;          // 第二组，与 GroupIndex=0 彼此独立
G2A.Caption := '红色';
G2A.Checked := True;

G2B := TTyRadioButton.Create(PanelFruit);
G2B.Parent := PanelFruit;
G2B.GroupIndex := 1;
G2B.Caption := '蓝色';
// 选中 G2A 不影响 G1A/G1B；选中 G1B 不影响 G2A/G2B
```

---

## 7. 注意事项

- **按 Parent × GroupIndex 分组互斥：** `UncheckSiblings` 方法遍历 `Parent.Controls`，仅将与自身 `GroupIndex` 相同的 `TTyRadioButton` 兄弟控件的 `Checked` 设为 `False`。**分组边界由 `Parent` 与 `GroupIndex` 共同决定**。若要在同一父容器下实现两个独立单选组，只需为每组设置不同的 `GroupIndex`（或将它们分别放在两个不同容器内）。
- **点击只能选中，不能取消：** `Click` 方法始终调用 `SetChecked(True)`，点击已选中项不会取消选中。若需要"可取消"的单选行为，需自行扩展。
- **`SetChecked(False)` 不触发互斥：** 直接通过代码将 `Checked` 设为 `False` 时，不会触发 `UncheckSiblings`，因为互斥逻辑只在 `SetChecked` 中 `FChecked = True` 时执行。
- **OnClick 事件时序：** 变为选中时先取消同组其他按钮（各自只发 `OnChange`），再发本按钮的 `OnChange`、`OnClick`，所以 `OnClick` 里读到的已是最终状态。已经选中的按钮再被点击，状态不变，什么都不触发。
- **opacity / shadow 现已生效（v1.1）：** `DrawFrame` 路径现在同样应用于 `TTyRadioButton` 的外层绘制；`opacity` 和 `shadow` 属性可在主题中正常使用。
- **控件整体无背景：** 主题中的 `background` 和 `border` 只作用于圆圈本身，控件整体保持透明。
- **同单元注意：** `TTyCheckBox` 和 `TTyRadioButton` 定义在同一单元 `tyControls.CheckBox` 中，`uses` 一次即可同时使用两者。
- **DFM 序列化：** `Checked` 声明了 `default False`，值为 `False` 时不写入 `.lfm`/`.dfm`；值为 `True` 时写入。
- **右到左镜像：** 与 `TTyCheckBox` 完全同构——`BiDiMode := bdRightToLeft` 时圆点移到标题右侧，`Alignment` 被覆盖而非忽略。见 [checkbox.md](checkbox.md) 的同名条目与 [rtl.md](../rtl.md)。
