# TTyLabel

## 1. 概述

TTyLabel 是 TyControls 库中的主题化静态文本控件，继承自 `TTyGraphicControl`（非 `TCustomControl`，因此**不可获得键盘焦点**）。典型用途：显示标题、提示文字、状态信息等只读标签，背景透明、无边框，文字颜色来自主题。

---

## 2. 单元与 typeKey

| 项目 | 值 |
|------|-----|
| 单元 | `tyControls.TyLabel`（注意：单元名是 `TyLabel`，不是 `Label`） |
| `GetStyleTypeKey` 返回值 | `'TyLabel'` |

在 `.tycss` 文件中，该控件对应的选择器前缀为 `TyLabel`。

```pascal
uses tyControls.TyLabel;
```

---

## 3. 属性表

### 自有 published 属性

| 属性 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `Caption` | `string` | `''` | 标签显示文字；默认左对齐、垂直居中渲染（对齐方式现由 `Alignment` / `Layout` 控制）。**文字里写的换行（CR / LF / CRLF）会真的换行**——不再被压成一行（度量一直是按多行算的，所以以前 `AutoSize` 留的高度是对的、画出来却挤成一行）。行框高度取字体自身行框，主题设了 `--line-height` 则用它。 |
| `Alignment` | `TAlignment` | `taLeftJustify` | **（API parity 新增）** 每行文字的**水平**对齐（左 / 右 / 居中）。 |
| `Layout` | `TTextLayout` | `tlCenter` | **（API parity 新增）** 整段文字块的**垂直**对齐（顶 / 居中 / 底）；在 `WordWrap = True` 时按每行块高计算统一垂直偏移后应用。 |
| `WordWrap` | `Boolean` | `False` | **（API parity 新增）** 为 `True` 时文字按控件宽度自动换行；写入会触发重新度量首选尺寸并（在 `AutoSize` 开启时）调整大小。比整行还宽的词（例如网址）另起一行，放不下的部分接着折到下一行，不再被右边缘截掉。 |
| `AutoSize` | `Boolean`（继承重 published） | — | **（API parity 新增 published）** 由父类继承；**在 `Caption` 变更、以及 `WordWrap` 开启时宽度变更时重新触发**度量与 `AdjustSize`。 |
| `Transparent` | `Boolean` | `True` | **（API parity 新增）** 为 `True`（默认）时**不**填充背景，透出父 / 窗体背景（`opacity` 仍被尊重）；为 `False` 时不透明，盖住它下面的东西：先铺父控件的背景（图片 / 玻璃主题下是对应的那一片），主题给了 `background` 再画在上面，与 LCL `TLabel` 的不透明行为一致。自带主题都不给 `TyLabel` 背景，所以它看上去和父控件一样——区别在它压在别的控件上时。 |
| `FocusControl` | `TWinControl` | `nil` | **（API parity 新增）** 点击标签时将焦点设到该控件（若非空且可聚焦）；setter 安装 free notification，目标被销毁时自动清空引用。 |
| `EllipsisPosition` | `TTyEllipsisPosition` | `tepNone` | 文字放不下时怎么办（#423，对应 VCL 的 `EllipsisPosition`，LCL 的 `TLabel` 没有）。`tepNone`：在边上截断，标签一直是这样；`tepEndEllipsis`：截掉末尾，换成 `...`；`tepWordEllipsis`：在词的边界截断再加 `...`，中文按字断开，第一个词就放不下时按字截；`tepPathEllipsis`：保留最后一段路径，截掉中间（`C:\Program...\file.txt`），没有 `\` 或 `/` 时截掉正中间。开了 `WordWrap`（或文字里有换行）时，放不下的行不画，最后一行末尾加 `...`。只影响画法，`AutoSize` 和最小高度仍按完整文字算。 |
| `ShowAccelChar` | `Boolean` | `True` | 为 `True` 时 `&` 标出下一个字作为 Alt 快捷键（按下后焦点到 `FocusControl`），`&` 本身不画；为 `False` 时每个字都照原样画出来，适合文字里本来就有 `&` 的情况（`AT&T`、`保存 & 关闭`、来自数据的文字），标签也不再响应 Alt 键。`TTyDBText` 同样有这两个属性，但它的 `ShowAccelChar` 默认是 `False`(和 VCL 的 `TDBText` 一样):字段里的文字照原样显示,`&` 不会变成下划线。 |
| `Enabled` | `Boolean` | `True` | 为 `False` 时触发 `:disabled` 主题状态（通常降低不透明度） |
| `Font` | `TFont` | 系统默认 | 传递 PPI 给渲染器；字体族与大小优先由主题控制 |
| `Align` | `TAlign` | `alNone` | 父容器内的停靠方式 |
| `Anchors` | `TAnchors` | `[akLeft, akTop]` | 随父控件调整大小时的锚点 |

### 继承的通用成员

TTyLabel 继承自 `TTyGraphicControl`（`tyControls.Base`），与其他 TyControls 控件共享以下 published 属性：

| 属性 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `StyleClass` | `string` | `''` | CSS 类名，对应 `.tycss` 选择器的 `.classname` 部分 |
| `Controller` | `TTyCustomStyleController` | `nil`（使用全局 `TyDefaultController`） | 指定使用哪个样式控制器 |

**状态跟踪字段（protected，不 published）：**

| 字段/状态 | 类型 | 说明 |
|-----------|------|------|
| `FHover` | `Boolean` | 鼠标悬停时为 `True`，触发 `:hover` 主题状态 |
| `FPressed` | `Boolean` | 鼠标左键按下时为 `True`，触发 `:active` 主题状态 |
| `Enabled = False` | — | 触发 `:disabled` 主题状态 |

> **注意：** TTyLabel 继承自 `TTyGraphicControl`（`TGraphicControl` 的子类），而非 `TTyCustomControl`（`TCustomControl` 的子类）。`TGraphicControl` **没有窗口句柄**，因此**不支持键盘焦点**，也就**没有** `:focus` 伪类状态。`CurrentStates` 方法中亦无 `tysFocused` 的处理逻辑。

---

## 4. 事件

| 事件 | 类型 | 触发时机 |
|------|------|----------|
| `OnClick` | `TNotifyEvent` | 鼠标点击时（`TGraphicControl` 内置支持）；若设置了 `FocusControl`，点击同时把焦点转移到该控件 |

> **基线事件集：** TTyLabel 继承自 `TTyGraphicControl`（非窗口化），因此仅暴露 **Tier A** 基线事件（鼠标 / 通用），**无** Tier B 键盘 / 焦点事件（标签不可获得焦点）。完整清单见 [../events.md](../events.md)。

---

## 5. 状态与主题

### 支持的伪类状态

| 伪类 | 触发条件 |
|------|----------|
| `:hover` | 鼠标悬停 |
| `:active` | 鼠标左键按下 |
| `:disabled` | `Enabled = False` |

> `:focus` **不支持**（`TTyGraphicControl` 无窗口句柄，不可聚焦）。

### light.tycss 内置规则摘要

```css
TyLabel {
  background: alpha(#FFFFFF, 0);   /* 完全透明背景 */
  color: var(--on-surface);        /* #1F2937 */
  font-size: 10px;
  font-weight: 400;
}
TyLabel:disabled { opacity: 0.5; }
```

light.tycss 为 TyLabel 定义了极简规则：透明背景、无边框、无 `padding`，只有基础文字颜色和禁用态的半透明效果。

**Opacity 特性说明：** `opacity` 属性在渲染管线中通过 `TTyPainter` 的 `Opacity` 字段实现，`DrawFrame` 会在绘制前先设置透明度。`:disabled` 时 `opacity: 0.5` 使整个控件（含文字）渲染为半透明。

---

## 6. 代码示例

```pascal
uses
  tyControls.Controller, tyControls.TyLabel;

// 加载主题（通常在窗体 Create 最顶部执行一次）
TyDefaultController.LoadTheme('themes/light.tycss');

// 基础标签
var Lbl: TTyLabel;
Lbl := TTyLabel.Create(Self);
Lbl.Parent := Self;
Lbl.SetBounds(24, 24, 280, 24);
Lbl.Caption := '这是一段说明文字';

// 禁用态（显示半透明）
var LblDisabled: TTyLabel;
LblDisabled := TTyLabel.Create(Self);
LblDisabled.Parent := Self;
LblDisabled.SetBounds(24, 60, 280, 24);
LblDisabled.Caption := '此功能暂不可用';
LblDisabled.Enabled := False;

// 动态更新 Caption
Lbl.Caption := Format('已处理 %d 条记录', [RecordCount]);
```

完整可运行示例参见 `examples/classic/label/umain.pas`。

---

## 7. 注意事项

- **无边框、纯文本：** 默认背景完全透明（`alpha(#FFFFFF, 0)`），不绘制边框，视觉上等同于原生 `TLabel`，但外观完全由 `.tycss` 主题驱动。
- **不可聚焦：** 基类是 `TGraphicControl`，没有 HWND，无法接收键盘焦点，`:focus` 伪类永远不会生效。如果需要可聚焦的文字控件，应换用其他控件类型。
- **Opacity：** `:disabled` 状态下 `opacity: 0.5` 会使文字和背景一起半透明。若主题未设置 `opacity`，渲染时默认 `Opacity = 1.0`（见 `EmptyStyleSet`）。
- **文字对齐：** 由 published 的 `Alignment`（水平）与 `Layout`（垂直）控制，两者都是真的走绘制路径的。（这一行从前写着"固定为左对齐、垂直居中,不可通过属性修改"——属性落地之后没有人回来改文档。记在这里，好让下一位读者知道旧文是错的，而不是在描述另一个版本。）
- **`Layout` 默认值与 LCL 不同：** 这里是 `tlCenter`，`TCustomLabel` 是 `tlTop`（`stdctrls.pp:1599`）。刻意保留：本库的默认值已经写进每一份 `.lfm`（省略即 `tlCenter`），改默认会让所有既有的非 AutoSize 标签整体上移。从 LCL 移植窗体时，非 AutoSize 的标签请显式写上 `Layout = tlTop`。
- **无障碍：** 构造时声明 `AccessibleRole := larLabel`。自绘控件没有可供辅助技术回退的原生对等物，不声明的话读屏软件只会读到一个身份不明的自定义控件。
- **单元名陷阱：** 单元名是 `tyControls.TyLabel`（含 `Ty` 前缀），与其他控件单元（如 `tyControls.Button`）的命名规律不同，容易拼错。
- **双向文本（阿拉伯语 / 希伯来语）：词序与镜像是两件事，都做了，但触发条件不同。** 标题里只要含右到左文字，`TTyPainter.DrawText` 就会走 Unicode 双向算法排版，词序与阿拉伯字母连写形都是对的（这条路径只在检测到右到左码点时才走，拉丁与中日韩文本逐像素不变）。**这一条看的是"这句话怎么读"，与控件的 `BiDiMode` 无关**——右到左标题放在从左往右的窗体上，词序正确而位置不动。
  布局镜像看的是另一个问题："这个窗体怎么读"，由 `BiDiMode`（`TControl` 的成员，可从代码设置）决定：`BiDiMode := bdRightToLeft` 时 `Alignment` 被当作**阅读序**解释，`taLeftJustify` 落在右边。`Alignment` 属性本身不会被改写，只是当帧生效的值翻了。全库哪些控件镜像、哪些还没有，见 [rtl.md](../rtl.md)。
