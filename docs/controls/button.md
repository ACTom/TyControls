# TTyButton

## 1. 概述

TTyButton 是 TyControls 库中的主题化按钮控件，实现在 `TTyCustomButton`（继承自 `TTyCustomControl`），`TTyButton` 只负责发布属性。典型用途：触发操作（提交、确认、删除等），支持默认、`primary`、`danger` 三种视觉变体，通过 `StyleClass` 切换。

---

## 2. 单元与 typeKey

| 项目 | 值 |
|------|-----|
| 单元 | `tyControls.Button` |
| `GetStyleTypeKey` 返回值 | `'TyButton'` |

在 `.tycss` 文件中，该控件对应的选择器前缀为 `TyButton`，变体用点号分隔，例如 `TyButton.primary`。

```pascal
uses tyControls.Button;
```

---

## 3. 属性表

### 自有 published 属性

| 属性 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `Caption` | `string` | `''` | 按钮显示文字，居中绘制 |
| `Alignment` | `TAlignment` | `taCenter` | **（API parity 新增）** 标题在按钮内的水平对齐，以前硬编码为 `taCenter`。`taLeftJustify` 用于纵向导航栏 / ribbon 文件菜单那种图标与文字沿左缘对齐的排布。对应 LCL 的 `TCustomSpeedButton.Alignment`（`buttons.pp:414`，同名同型同默认值）。带图标的按钮把它应用在**图标之外剩下的那块**标题矩形上，所以图标不动、只有文字移动。 |
| `ShowAccelChar` | `Boolean` | `True` | **（API parity 新增）** 是否把标题里的 `&` 当作 Alt 助记符标记（标记本身不画，下一个字符加下划线）。关掉之后 `&` 作为**普通字符**原样画出，并且该按钮不再响应 Alt+字母——为的是 `AT&T`、`Save & Close` 或任何来自数据的标题，以前它们会静默丢掉那个字符并平白多出一个助记符。对应 LCL 的 `TCustomSpeedButton.ShowAccelChar`（`buttons.pp:431`）。宽度测量跟着这个开关走，因此 `AutoSize` 不会为一个没画出来的字符留位置。 |
| `Default` | `Boolean` | `False` | **（API parity 新增）** 为 `True` 时在宿主窗体上按 Enter 触发本按钮的 `Click`（注册到窗体 `DefaultControl`）；流式载入后在 `Loaded` 中重新注册（设置时 Parent 尚未就绪的情形）。 |
| `Cancel` | `Boolean` | `False` | **（API parity 新增）** 为 `True` 时在宿主窗体上按 Esc 触发本按钮的 `Click`（注册到窗体 `CancelControl`）；同样在 `Loaded` 中重新注册。 |
| `ModalResult` | `TModalResult` | `mrNone` | **（API parity 新增）** 非 `mrNone` 时，`Click` 在调用 `inherited Click`（即触发 `OnClick`）**之前**先把宿主窗体的 `ModalResult` 设为本值——遵循原生 `TButton` 语义，使 `OnClick` 处理器可通过 `Form.ModalResult := mrNone` 否决关闭。 |
| `AnimationsEnabled` | `Boolean` | `True` | **（API parity 新增 published）** 控制悬停背景淡入动画（约 120 ms，EaseOutCubic）；详见第 7 节。 |
| `Down` | `Boolean` | `False` | **（v1.11 新增）** 常驻**选中态**：为 `True` 时 `CurrentStates` 注入 `tysSelected`，触发主题 `:selected` 规则（如 `TyButton.ghost:selected`）。`Enabled = False` 时不生效（disabled 优先）。互斥分组由应用在 `OnClick` 里自行切换各按钮的 `Down`（不内建 `GroupIndex`）。详见第 9 节。 |
| `ShowBadge` | `Boolean` | `False` | **（v1.11 新增）** 角标总开关。详见第 9 节。 |
| `BadgeValue` | `Integer` | `0` | **（v1.11 新增）** 角标数值；仅数字，`>99` 显示 `99+`。 |
| `BadgePosition` | `TTyBadgePosition` | `bpBottomRight` | **（v1.11 新增）** 角标所在角：`bpTopLeft / bpTopRight / bpBottomLeft / bpBottomRight`。窗口控件不能越界,角标内嵌于按钮内并稍作内缩。 |
| `AutoSize` | `Boolean` | `False` | 打开后按钮**横向**加宽到刚好容下 `Caption` + 主题内边距，于是标题变长（换了更长的译文、更大的密度、更粗的字体）时按钮跟着变长，而不是把文字省略掉。**只管宽度不管高度**——高度属于排布这一行的那一方，这正是它放进 [`TTyToolBar`](toolbar.md) 也安全的原因。`Caption` 改变、主题切换时都会重新测量。测量取 LCL 画布与 BGRA 渲染器两者的**较大值**：两个光栅器的舍入能差 1px，只按前者定宽会让按钮把自己刚量好的标题省略掉（`&New` 曾被画成 `Ne…`，旁边的 `&Open` 因为两者恰好相等而幸免）。 |
| `WordWrap` | `Boolean` | `False` | 4.0 起，对应 VCL `TButton.WordWrap`。打开后标题按按钮的宽度折行（在空格处断，中日韩文字任意两字之间都能断），几行作为一块在按钮里竖直居中，每行按 `Alignment` 对齐。配合 `AutoSize`：宽度保持不变，**高度**跟着行数长高或变矮，宽度变了会重新算。打开后按钮的最小宽度不再是标题排成一行的宽度，可以比标题窄。见第 10 节。 |
| `Style` | `TTyButtonStyle` | `bsPushButton` | 4.0 起，对应 VCL `TButton.Style`。`bsCommandLink` 是 Windows 的命令链接按钮：左边一个箭头，右边是大一号的标题，标题下面一行小字说明（`CommandLinkHint`）。见第 10 节。 |
| `CommandLinkHint` | `string` | `''` | 4.0 起，对应 VCL `TButton.CommandLinkHint`。命令链接按钮标题下面的说明；普通按钮不画它。 |
| `Enabled` | `Boolean` | `True` | 为 `False` 时触发 `:disabled` 主题状态，控件不响应交互 |
| `Font` | `TFont` | 系统默认 | 传递 PPI 给渲染器；字体族与大小优先由主题控制 |
| `Align` | `TAlign` | `alNone` | 父容器内的停靠方式 |
| `Anchors` | `TAnchors` | `[akLeft, akTop]` | 随父控件调整大小时的锚点 |

### 继承的通用成员

下面两个属性声明在 `TTyCustomControl`（`tyControls.Base`，public），由每个控件各自发布：

| 属性 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `StyleClass` | `string` | `''` | CSS 类名，对应 `.tycss` 选择器的 `.classname` 部分；空字符串表示使用基础规则 |
| `Controller` | `TTyCustomStyleController` | `nil`（使用全局 `TyDefaultController`） | 指定使用哪个样式控制器；为 `nil` 时自动回退到全局默认控制器 |

**状态跟踪字段（protected，不 published）：**

| 字段/状态 | 类型 | 说明 |
|-----------|------|------|
| `FHover` | `Boolean` | 鼠标悬停时为 `True`，触发 `:hover` 主题状态 |
| `FPressed` | `Boolean` | 鼠标左键按下时为 `True`，触发 `:active` 主题状态 |
| `Focused`（继承自 `TCustomControl`） | `Boolean` | 获得键盘焦点时触发 `:focus` 主题状态 |
| `Enabled = False` | — | 触发 `:disabled` 主题状态，优先级最高（disabled 时其他状态均不生效） |

---

## 4. 事件

| 事件 | 类型 | 触发时机 |
|------|------|----------|
| `OnClick` | `TNotifyEvent` | 鼠标点击或通过 `Click` 方法触发时 |
| `OnBadgeDisplay` | `TTyBadgeDisplayEvent` | **（v1.11 新增）** 角标绘制前回调：`procedure(Sender; AValue: Integer; var AText: string; var AVisible: Boolean)`。默认显示含 `0`，可在此改写 `AText` 或置 `AVisible := False` 自定义隐藏策略（如 `<3` 不显示）。详见第 9 节。 |

> **`ModalResult` 与 `OnClick` 的次序：** 当 `ModalResult <> mrNone` 时，`Click` 先把宿主窗体 `ModalResult` 设为本值，**再**调用 `inherited Click`（触发 `OnClick`）。因此 `OnClick` 处理器可在事件中读取/改写 `Form.ModalResult`（如置 `mrNone` 否决关闭）。
>
> **基线事件集：** 除 `OnClick` 外，TTyButton 还暴露全部**基线事件**（Tier A + Tier B，因其为可聚焦的 `TTyCustomControl`），见 [../events.md](../events.md)。

---

## 5. 状态与主题

### 支持的伪类状态

| 伪类 | 触发条件 |
|------|----------|
| `:hover` | 鼠标悬停 |
| `:focus` | 获得键盘焦点 |
| `:active` | 鼠标左键按下 |
| `:disabled` | `Enabled = False` |
| `:selected`（别名 `:checked`） | `Down = True`（且 `Enabled`）；常驻选中态，详见第 9 节 |

### light.tycss 内置规则摘要

```css
TyButton {
  background: var(--surface);        /* #FFFFFF */
  color: var(--on-surface);          /* #1F2937 */
  border-color: var(--border);       /* #D1D5DB */
  border-width: 1px;
  border-radius: var(--radius);      /* 6px */
  padding: 6px;
  font-size: 9px;
  font-weight: 400;
}
TyButton:hover    { background: darken(--surface, 4%); border-color: darken(--border, 10%); }  /* 悬停背景变深 + 描边加深（Batch ④） */
TyButton:focus    { border-color: var(--accent); outline: 2px var(--focus-ring); }      /* #3B82F6 + 焦点环 */
TyButton:active   { background: darken(--surface, 10%); }
TyButton:disabled { opacity: 0.5; }

/* StyleClass = 'primary' */
TyButton.primary  { background: var(--accent); color: #FFFFFF; border-color: var(--accent); }
TyButton.primary:hover  { background: lighten(--accent, 8%); }
TyButton.primary:active { background: darken(--accent, 8%); }

/* StyleClass = 'danger' */
TyButton.danger   { background: var(--danger); color: #FFFFFF; border-color: var(--danger); }
TyButton.danger:hover   { background: lighten(--danger, 8%); }
TyButton.danger:active  { background: darken(--danger, 8%); }
```

---

## 6. 代码示例

```pascal
uses
  tyControls.Controller, tyControls.Button;

// 加载主题（通常在窗体 Create 最顶部执行一次）
TyDefaultController.LoadTheme('themes/light.tycss');

// 默认按钮
var Btn: TTyButton;
Btn := TTyButton.Create(Self);
Btn.Parent := Self;
Btn.SetBounds(24, 24, 160, 32);
Btn.Caption := '默认按钮';
Btn.OnClick := @HandleClick;

// 主要按钮（蓝色填充）
var BtnPrimary: TTyButton;
BtnPrimary := TTyButton.Create(Self);
BtnPrimary.Parent := Self;
BtnPrimary.SetBounds(24, 64, 160, 32);
BtnPrimary.Caption := '确认';
BtnPrimary.StyleClass := 'primary';
BtnPrimary.OnClick := @HandleClick;

// 危险按钮（红色填充）
var BtnDanger: TTyButton;
BtnDanger := TTyButton.Create(Self);
BtnDanger.Parent := Self;
BtnDanger.SetBounds(24, 104, 160, 32);
BtnDanger.Caption := '删除';
BtnDanger.StyleClass := 'danger';

// 禁用态
BtnDanger.Enabled := False;
```

完整可运行示例参见 `examples/classic/button/umain.pas`。

---

## 7. 状态过渡动画 (v1.10)

`TTyButton` 支持悬停/离开时背景色在 普通态 与 `:hover` 态之间平滑渐变的过渡动画，由 `tyControls.Animation` 单元的 `TTyAnimator` 驱动。

### 开关属性

| 属性 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `AnimationsEnabled` | `Boolean` | `True` | 是否启用背景色悬停渐变动画。**public 属性，不 published**（不写入 `.lfm`），需在代码中设置。 |

> 这是唯一的动画开关。**没有**单独的时长 / 缓动曲线属性可供配置——时长与缓动在控件内部固定（见下）。

> **默认值变更（batch⑤+⑥）：** `AnimationsEnabled` 的默认值由早前的 `False` 改为 **`True`**——开箱即有悬停渐变手感。需要完全静态的外观（例如自定义测试或追求极简）时在代码中显式置 `False` 即可。注意无窗口（headless）下无论开关与否都会**瞬间吸附到终态**（见「行为」），因此既有的逐像素测试不受默认值翻转影响。

### 行为

- **启用（`True`，默认）且控件已分配窗口句柄（`HandleAllocated`）时：** `MouseEnter` 让背景色由普通态颜色平滑渐变到 `:hover` 态颜色，`MouseLeave` 反向渐变回普通态。
- **关闭（`False`）：** 鼠标进入/离开时背景色**瞬间切换**到目标颜色。逐像素绘制结果与状态严格对应。
- 控件尚无窗口句柄（headless / 设计器）时，无论开关如何都按"瞬间切换"处理（**headless-snap**），保证测试确定性。

### 实现细节

- **驱动方式：** 启用动画后，控件按需创建一个内部 `TTimer`（`Interval = 16`，约 60fps），在 `OnTimer` 中按经过的毫秒数推进动画；动画走完（背景色抵达目标）后定时器自动停止。`TTyAnimator` 本身不持有时钟，只接受显式的毫秒步进，因此动画逻辑可在测试中确定性地驱动。
- **时长：** 一次完整的 普通↔悬停 渐变约 **120ms**（与 `TTyToggleSwitch` 旋钮滑动同节奏）。
- **缓动曲线：** `teEaseOutCubic`（先快后慢的减速曲线 `1 - (1 - t)³`）。
- **颜色插值：** 渲染时通过 `TyLerpColor` 在普通态背景色与 `:hover` 态背景色之间按缓动进度（`Eased`）混合。仅当两个状态的背景均为**纯色填充**（`tfkSolid`）时才进行渐变插值；渐变中间帧（`0 < Eased < 1`）会显式解析普通态与 `:hover` 态两套样式取色，使可见颜色完全由动画进度驱动，与 `FHover` 字段无关。`:focus`、`:active`、`:disabled` 等其它状态不参与此背景渐变。

```pascal
var Btn: TTyButton;
Btn := TTyButton.Create(Self);
Btn.Parent := Self;
Btn.Caption := '悬停我';
// AnimationsEnabled 默认即为 True（悬停背景色渐变，需在有窗口句柄时生效）；
// 如需静态外观可显式关闭：
// Btn.AnimationsEnabled := False;
```

---

## 8. 注意事项

- `Caption` 文字在渲染时垂直居中，水平方向按 `Alignment`（默认 `taCenter`，即照旧居中）；标题里手写的换行（`#13#10`）会真的换行绘制。
- **两个高度：下限和舒适高度（4.0 起，#241）。**
  - **下限**是「一行内容 + 边框」，写在 `Constraints.MinHeight` 里：把按钮设得比它还矮是做不到的，标题不会被裁掉。内置主题、经典密度下是 17 到 19 像素。宽度的下限照旧是「标题 + 左右内边距」（`Constraints.MinWidth`）。
  - **舒适高度**是「一行内容 + 主题的上下内边距」，用 `ComfortableHeight` 读（设备像素）。内置主题、经典密度下是 25 到 29 像素。工具条、工具分组面板和对话框的按钮行按它排行高，所以这些地方的按钮和以前一样高。
  - 高度在两者之间时，上下内边距让出来，标题仍然完整、垂直居中。从 LCL 移植来的窗体里 `TButton` 存的 25 像素就是这种情况，现在原样显示。图标按钮、颜色按钮按同一个规则量和画。
  - **3.x 的行为**：下限就是舒适高度，存 25 的按钮显示成 29。升级到 4.0 后会变的是「存的高度低于舒适高度」的按钮：它们按存的高度显示。IDE 保存的窗体里一般带着当时的 `Constraints.MinHeight`，加载时先被它撑高，所以多数不变；手写的窗体文件会变。
  - **切到现代密度时**：现代密度下舒适高度是 33 到 37 像素。存着 30 的按钮在 3.x 里会被撑到舒适高度，4.0 里保持 30（下限是 25 到 28），内边距被压缩。想让按钮跟着密度变大，把它的高度设成 `ComfortableHeight`，或者不存高度、让它用新建时的默认高度（新建的按钮取主题的 `--control-height`，现代密度是 38）。
  - 下限用 `Constraints` 而不是 preferred size，是因为提出高度就得跟父容器协商，而 `TTyToolBar` 会把每个子控件压到自己的 `ButtonHeight`，两边来回顶到 LCL 报 `ChangeBounds loop detected`。下限对派生按钮（图标按钮的图标槽、拆分按钮的箭头区、色块按钮的色块）自动成立：它们各自的测量本来就在同一处。
- `StyleClass` 区分大小写，须与 `.tycss` 文件中的类名完全一致（如 `'primary'`、`'danger'`）。
- `Font` 属性中的 `PixelsPerInch` 用于 HiDPI 缩放；字体族（`FontName`）和大小（`FontSize`）优先从主题读取，`Font.Name`、`Font.Size` 作为备用。
- 控件不需要背景擦除（继承自 `TCustomControl`），由 `Paint` 完整重绘整个区域，不会出现闪烁。
- 同一窗体上所有未显式指定 `Controller` 的控件共享 `TyDefaultController`；若需要在同一窗体上使用多套主题，为不同控件分别设置不同的 `TTyStyleController` 实例即可。

---

## 9. Ghost 变体 + 选中态 + 角标 (v1.11)

### 9.1 Ghost（透明）变体与选中态

`StyleClass := 'ghost'` 让按钮平时**透明无边框**（类似 VS Code 活动栏/工具栏按钮），仅在 `:hover` / `:active` / **选中** 时显示底色与边框。

- **选中是常驻状态**：`Button.Down := True;` 触发主题 `:selected` 规则（`TyButton.ghost:selected`），区别于瞬时的 hover/active。`Down` 为 `False` 时清除。`Enabled = False` 时 `Down` 不生效（disabled 优先）。
- **互斥分组**（同组仅一个选中，如活动栏）由应用在 `OnClick` 里自行切换各按钮的 `Down`；本控件不内建 `GroupIndex`。
- ghost 的 base 用 `alpha(<令牌>, 0)`（透明但仍是纯色），使既有的悬停背景淡入动画（alpha `0→255`）继续生效；透明边框保留 `border-width`，避免 hover 时尺寸跳动。所有内置主题均提供 `TyButton.ghost`。

### 9.2 角标（badge）

按钮某个角叠加一个**数字角标**（如未读数）。仅数字，`>99` 显示 `99+`。

| 成员 | 说明 |
|------|------|
| `ShowBadge: Boolean` | 总开关；`False` 时完全不绘制、不调用事件 |
| `BadgeValue: Integer` | 数值 |
| `BadgePosition: TTyBadgePosition` | 所在角（默认 `bpBottomRight`）；窗口控件不能越界,角标内嵌于按钮内并稍作内缩 |
| `OnBadgeDisplay` | 显示前回调，见下 |

**显示规则**：`ShowBadge = False` → 不画。`ShowBadge = True` → 先算默认文本（`>99` 截断为 `99+`，否则 `IntToStr(BadgeValue)`，**默认显示含 `0`**）与 `AVisible := True`，再调用 `OnBadgeDisplay`（若挂接）让用户改写 `AText` / 置 `AVisible := False`；最终 `AVisible and (AText <> '')` 才绘制。

样式由独立 typeKey **`TyBadge`** 主题化（默认 `var(--accent)` 蓝底胶囊，单字符近正圆）：

```css
TyBadge {
  background: var(--accent);
  color: var(--on-accent);
  border-radius: var(--radius-round);
  font-size: var(--font-size-base);
  font-weight: var(--font-weight-bold);
  padding: 0px 4px;
}
```

### 9.3 代码示例

```pascal
// Ghost + 选中(工具栏按钮)
GhostBtn := TTyButton.Create(Self);
GhostBtn.Parent := Self;
GhostBtn.StyleClass := 'ghost';
GhostBtn.Down := True;            // 常驻选中
// 点击切换选中:
//   procedure TForm1.GhostClick(Sender: TObject);
//   begin (Sender as TTyButton).Down := not (Sender as TTyButton).Down; end;

// 角标
BadgeBtn := TTyButton.Create(Self);
BadgeBtn.Parent := Self;
BadgeBtn.Caption := '消息';
BadgeBtn.ShowBadge := True;
BadgeBtn.BadgeValue := 128;       // 显示 "99+"
BadgeBtn.BadgePosition := bpBottomRight;
// 仅在 >=3 时显示:
//   procedure TForm1.OnBadge(Sender: TObject; AValue: Integer; var AText: string; var AVisible: Boolean);
//   begin AVisible := AValue >= 3; end;
//   BadgeBtn.OnBadgeDisplay := @OnBadge;
```
- **右到左镜像：** `Alignment` 默认 `taCenter`，而居中在镜像下是不动点——所以**绝大多数按钮在右到左窗体上逐像素不变**，只有显式设了左/右对齐的才移动。数字徽标的 `BadgePosition` 会水平翻转：默认的 `bpBottomRight`（尾角）在镜像下是**左下角**。见 [rtl.md](../rtl.md)。

## 10. 自动换行与命令链接按钮(4.0)

### 10.1 `WordWrap`

标题太长、按钮又不能更宽时，打开 `WordWrap`，标题就在按钮里折成几行：

```pascal
Button1.Width := 120;
Button1.WordWrap := True;
Button1.AutoSize := True;   // 高度随行数变，宽度不动
Button1.Caption := '保存并关闭当前窗口';
```

- 断行规则和 `TTyLabel` 一样：英文在空格处断，中日韩文字任意两字之间都能断，标点不落在行首。
- 几行作为一块竖直居中，每行按 `Alignment` 对齐。助记符 `&` 照常下划线，在它所在的那一行。
- 打开 `AutoSize` 时按钮**不再要求宽度**，只按当前宽度算出要多高；宽度变了（窗体缩放、对齐、锚点）高度会跟着重算。
- 按钮的最小宽度不再是标题排成一行的宽度。最小高度仍是一行字。
- 带图标的 `TTyGlyphButton` 也有 `WordWrap`：标题在图标旁边（或下面）剩下的地方折行。没设 `GlyphSize` 的图标这时不再撑满按钮高度：并排时一行字高，上下排时 16 像素。

### 10.2 命令链接按钮(`Style = bsCommandLink`)

Windows 向导和任务对话框里常见的那种按钮：左边一个箭头，右边一行大字标题，下面一行小字说明。

```pascal
InstallBtn.Style := bsCommandLink;
InstallBtn.Caption := '立即安装';
InstallBtn.CommandLinkHint := '把程序装到这台电脑上，大约需要两分钟';
InstallBtn.AutoSize := True;
InstallBtn.StyleClass := 'ghost';   // 想要 Windows 那样平时不带边框，就加上 ghost
```

- 框、背景、悬停和按下的样子还是按钮自己的（`TyButton` 规则），所以换皮肤跟着换。想要 Windows 命令链接那种平时透明、悬停才有底色的样子，给它 `ghost` 类。
- 标题比按钮的字号大 `--commandlink-caption-grow`（默认 3），说明用按钮自己的字号、`--commandlink-note-color` 的颜色（默认 `var(--muted)`）。两者都按宽度自动换行。按钮禁用时说明也改用禁用的文字色。
- 箭头边长 `--commandlink-glyph-size`（默认 `var(--icon-size)`），和文字隔 `--commandlink-glyph-gap`（默认 `var(--glyph-button-gap)`），和标题第一行竖直对齐；标题和说明之间隔 `--commandlink-note-gap`（默认 `var(--pad-tight)`）。这些令牌都能只给一个按钮写在 `StyleOverride` 里。
- 右到左的窗体上箭头在右边、指向左边，文字靠右。
- `TTyGlyphButton` 也能设成命令链接：它有图（`ImageName`、`GlyphName`、`GlyphKind`、`Kind`）时，箭头的位置上画它自己的图；设了 `GlyphSize` 就用那个尺寸。
- `AutoSize` 和 `WordWrap` 一样：宽度不动，高度按标题和说明的行数算。
- 和 VCL 的区别：VCL 的 `TButtonStyle` 还有 `bsSplitButton`，本库对应的是单独的 [`TTyDropDownButton`](dropbuttons.md)。
