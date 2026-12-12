# TTyTitleBar — API 参考

## 1. 概述

`TTyTitleBar` 是 TyControls 自绘窗框方案的标题栏控件。它自绘背景并在**阅读起始侧**渲染窗口标题文本，另一侧自动放置三个 `TTyCaptionButton` 系统按钮（最小化、最大化/还原、关闭），按钮随控件宽度动态布局。左到右窗口下这就是「标题在左、按钮在右」；`BiDiMode = bdRightToLeft` 时整条栏镜像（见 §5「右到左」）。

`TTyTitleBar` 可以放在窗体或嵌套面板中。使用 Lazarus 设计器或代码设置 `TTyForm.TitleBar`，选择负责窗口操作的主标题栏。新建窗体时，第一条放到窗体上的栏会自动关联，之后可随时改选。

主标题栏（或装着它的面板）挪到另一个窗体上后，它的按钮作用于它现在所在的窗口，不再作用于原窗体：新窗体还没有主栏时，这条栏就成为新窗体的主栏；新窗体已有主栏时，它按 `AutoSecondary` 成为辅助栏或保持独立；挪到普通 `TForm` 上则保持独立。

### 左右分栏与辅助标题栏

在左右面板顶部各放一个 `TTyTitleBar`，中间用 `TTySplitter` 分隔。将窗体的 `TitleBar` 指向始终可见的那一条。另一条自动成为辅助栏。参见 [Splitter 示例](../../examples/classic/splitter/umain.lfm)。

```pascal
TitleBar := RightBar;
LeftBar.Caption := '工作区';
LeftBar.ShowIcon := True;
// LeftBar.Secondary 为 True，RightBar.Secondary 为 False。
```

| 属性 | 默认值 | 用途 |
|---|---|---|
| `Secondary` | 只读 | 由最近的窗体和它的 `TitleBar` 关联推导，不写入 `.lfm`。 |
| `AutoSecondary` | `True` | 设为 `False` 可让未关联的栏保持独立，适用于已有的装饰栏。显式选择为主栏仍然有效。 |
| `ShowIcon`、`Icon` | `False`、空 | 每条栏独立设置。依次使用本栏、窗体和程序的图标。 |

- 辅助栏不显示三个自绘窗口按钮，也不预留它们的空间。原有的按钮开关保持不变，改选主栏时重新生效。没有主栏或置于普通 `TForm` 时，栏保持独立。
- 拖动和双击空白处使用同一窗体的窗口引擎。双击服从 `CaptionAction` 和窗体允许的操作。只在运行期启用，设计器中可正常选取各栏。
- 默认菜单和可用操作取自主栏，右键在点击处弹出。辅助栏自设的 `PopupMenu` 优先。没有自设菜单时沿用主栏的菜单。窗口化子控件保留自己的鼠标输入。
- Windows 和 Linux 上，单击可见图标打开菜单，双击在主栏允许关闭时请求关闭。没有图像的槽位按空白处理。macOS 的自绘应用图标与标题文字使用相同的窗口手势。
- macOS 分栏时，主栏的 `MacTrafficLights` 决定是否使用原生按钮。按钮固定在窗口左上角，各栏只为覆盖的区域留空。左栏收起后，右栏会自动避让。分隔条本身由应用布局，可设置最小展开宽度或把分隔条放在按钮下方。手工定位的子控件也应避开 `CaptionLayout.SystemButtons`。


### 可定制内容区（Q2）

标题栏现在有一个真正的内容区：它覆写了 `AdjustClientRect`，把客户区收缩为**中间条带**——阅读起始侧留出标题/图标内缩、另一侧留出**所有可见系统按钮之和**的内缩（`RightInset`，随 `ShowMinimize`/`ShowMaximize` 变化）。因此放在标题栏上的**对齐（aligned）子控件**会自动被约束在标题/图标与系统按钮之间的中间区域，便于放置 VS-Code 风格的按钮、下拉、菜单等。

这条内缩与按钮的摆放来自**同一个** `CaptionLayout`。它们曾经是两处各自独立的「按钮在右边」声明（`LayoutButtons` 从 `ClientWidth` 往左排，`RightInset` 又从右边减一遍），镜像时只改一处就会把标题和宿主子控件直接铺到按钮上、另一头留个洞——本库反复出过的「画在一边、答在另一边」。

> **范围说明：** 本周期支持运行期放置的、且**对齐**的标题栏子控件。自由放置（`alNone`）的标题栏子控件在设计期的完整 WYSIWYG 与窗体内容区有相同的 `alNone` 注意事项，**已推迟**（未来可能引入一个对称于内容面板的标题栏内层内容子面板）。

## 2. 单元与 typeKey

| 项目 | 值 |
|------|-----|
| 单元 | `tyControls.Form` |
| typeKey | `TyTitleBar` |
| 基类 | `TTyCustomControl`（继承自 `TCustomControl`） |
| 默认尺寸 | 200 × 32（逻辑像素） |

## 3. 属性表

### published 属性

| 属性 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `Caption` | `string` | `''` | 标题栏显示的文本。`ParentCaption` 为 True 时就是窗体的 `Caption`；在这里赋值就是标题栏自己的文字，同时把 `ParentCaption` 关掉。 |
| `ParentCaption` | `Boolean` | `True` | 4.0。True：显示窗体的 `Caption`，运行时改 `Form.Caption` 标题栏跟着变（和 VCL、LCL 窗体一样）。False：显示自己的 `Caption`，可以是空的。用法同 LCL 的 `ParentFont`。 |
| `Align` | `TAlign` | `alNone` | 对齐方式（继承自 LCL，现 published）。新建标题栏时设为 `alTop`。 |
| `Anchors` | `TAnchors` | `[akLeft, akTop]` | 锚定（继承自 LCL，现 published）。 |
| `ButtonWidth` | `Integer` | `46` | 每个系统按钮的宽度（逻辑像素）。写入时重排按钮并刷新右侧内缩（`RightInset`）。 |
| `ShowIcon` | `Boolean` | `False` | 在标题栏阅读起始侧显示图标。默认关，升级后标题栏样子不变。见 §6「图标」。 |
| `Icon` | `TIcon` | 空 | `ShowIcon` 画的图标。空着就用所在窗体的 `Icon`，再没有就用 `Application.Icon`。只在设了图时写进 `.lfm`；对象查看器里用 LCL 自带的图像编辑器（和 `TForm.Icon` 同一个）。 |
| `MacTrafficLights` | `Boolean` | `True` | 仅 macOS 起作用，其他平台忽略。True：用窗口自己的红黄绿按钮，标题栏在起始侧给它们留出槽位，自己的三个按钮隐藏；False：隐藏系统按钮，用标题栏自己的按钮，最小化把窗口收进 Dock，最大化是系统的缩放。只对关联了 `TTyForm` 的标题栏有效（按钮属于那个窗口）。默认值不写进 .lfm。 |

### public 只读属性 / 方法（non-published）

| 成员 | 类型 | 说明 |
|------|------|------|
| `MinButton` | `TTyCaptionButton` | 最小化按钮（`Kind = cbkMin`），由构造函数创建。 |
| `MaxButton` | `TTyCaptionButton` | 最大化/还原按钮（`Kind = cbkMax`，最大化后切换为 `cbkRestore`）。 |
| `CloseButton` | `TTyCaptionButton` | 关闭按钮（`Kind = cbkClose`）。 |
| `CaptionLayout` | `function: TTyCaptionLayout` | 系统按钮簇与内容区当前的几何（`MinBtn`/`MaxBtn`/`CloseBtn`/`Band`/`Content`/`Icon`/`SystemButtons`，均为客户区设备像素；`SystemButtons` 是 macOS 系统按钮的槽位，没有时为空）。**这是按钮 x 的唯一权威**：`LayoutButtons`、`AdjustClientRect`、`CaptionSpan` 全部读它。宿主要在标题栏上放东西时，问它按钮在哪一侧，别自己算。 |
| `WindowMenu` | `function: TPopupMenu` | 标题栏要弹的窗口菜单：设了 `PopupMenu` 就是它，否则是 `DefaultWindowMenu`；窗口什么都不提供（没有一项可见）时为 nil。右键、非 macOS 上单击可见图标或按 Alt+Space 都弹这一个。 |
| `DefaultWindowMenu` | `function: TPopupMenu` | 库自带的窗口菜单（`TTyPopupMenu`），每次调用都按窗口当前状态刷新可见 / 可用，并用标题栏的样式控制器上主题。各项位置见常量 `TyWindowMenuRestoreIndex` … `TyWindowMenuCloseIndex`。**不会**赋给 `PopupMenu`。 |
| `ShowWindowMenu` | `function: Boolean` | 在 `WindowMenuAnchor` 处弹 `WindowMenu`。设计期或没有菜单可弹时返回 False。 |
| `WindowMenuAnchor` | `function: TPoint` | 没有指针位置时菜单挂在哪（屏幕坐标）：显示图标时挂在图标下沿的阅读起始边，否则挂在标题栏阅读起始角的下沿。 |
| `EffectiveIcon` | `function: TIcon` | `ShowIcon` 实际画的那张图：`Icon` → 窗体 `Icon` → `Application.Icon`，都没有时 nil（槽位照留）。 |
| `HostIconChanged` | `procedure` | 告诉标题栏窗体或程序的图标换了，下次重画取新图。`TTyForm` 自己会调；标题栏放在别的窗体上时由宿主调。 |
| `CaptionSpan(AWidth, out ALeft, out ARight)` | `procedure` | 标题文字可用的横向区间：`CaptionLayout.Content` 再避开宿主放在栏上的子控件。子控件把内容区切成几段空隙时，按 `TitleAlignment` 选一段：左对齐取从起始侧数**第一段放得下标题**的空隙，右对齐取最后一段；居中时标题**按整条标题栏居中**（和 macOS、GNOME 的窗口标题一样），只有那样会碰到子控件、图标或标题栏按钮时，才改在最宽的一段里居中。哪段都放不下（或标题为空）时取最宽的。所以标题后面紧跟一条工具栏时，窗口再拉宽，标题也不会跳到工具栏右边去。 |
| `RightInset` | `function: Integer` | 系统按钮簇占用的总**宽度**（= `CaptionLayout.Band` 的宽度）。宽度没有方向，所以镜像不改变它的值——但镜像后它量的那条带在**左**边，名字会骗人。保留原名是因为改公开成员名属破坏性变更，收益不抵成本（见 `plans/2026-08-04-rtl-mirroring-scope.md` §6.3 第 6 条）。 |

这三个按钮的 `Parent` 设为 `TTyTitleBar` 自身（**代码持有**），由 `LayoutButtons` 在构造和 `Resize` 时自动排布。它们是**窗口化子控件**，所以 `LayoutButtons` 写下的 `SetBounds` 同时就是它们的命中区、悬停区和按下区——LCL 按这份 bounds 路由——这也是按钮几何只需要在一个地方正确的原因。

### 继承的通用成员（来自 TTyCustomControl / TTyGraphicControl）

| 成员 | 说明 |
|------|------|
| `StyleClass` | CSS 变体类名 |
| `Controller` | 关联的样式控制器 |
| `Enabled` | 启用/禁用（影响状态渲染） |
| `Align` / `Anchors` | 布局属性 |

## 4. 事件与方法

### public 方法

#### `function GetStyleTypeKey: string`（override）

返回 `'TyTitleBar'`，用于主题样式查找。

### protected 方法（内部使用）

| 方法 | 说明 |
|------|------|
| `procedure LayoutButtons` | 按 `CaptionLayout` 放置可见的 CloseButton、MaxButton、MinButton，每个宽度为 `ButtonWidth`（默认 46px），高度等于 `ClientHeight` 减上下 margin。隐藏的按钮（`ShowMinimize`/`ShowMaximize`/`ShowClose` = False）不占位——按钮簇是**紧凑排布**不是固定槽位，藏掉中间那个，外面两个会靠拢。关联到 `TTyForm` 后，窗体按 `BorderIcons` + `Resizable` 决定窗口**提供**哪些按钮（`OfferedButtons`），按钮只在窗体提供**且**开关为 True 时显示；开关始终保留用户设的值，对象查看器和 `.lfm` 原样往返，窗体的同步不会覆盖它。 |
| `procedure Resize` | 重写 `TCustomControl.Resize`，在控件尺寸变化时调用 `LayoutButtons`。 |
| `procedure CMBiDiModeChanged` | 运行期改 `BiDiMode` 后重排按钮。LCL 自己那层只 `Invalidate` + `AdjustSize`；按钮是用 `SetBounds` 摆的、不是画出来的，少了这一步按钮簇会停在旧的一侧直到下一次重绘。 |
| `procedure AdjustClientRect(var ARect)` | 覆写：按 `CaptionLayout.Content` 收缩客户区——阅读起始侧留标题内缩、另一侧让出整个按钮簇——返回中间内容条带，使对齐子控件自动约束于此。 |
| `procedure RenderTo(...)` | 绘制背景框架和标题文本。文本区间来自 `CaptionSpan`（即 `CaptionLayout.Content` 再避开宿主子控件），并以 `IsRightToLeft` 调用 `BeginPaint`，因此 `TitleAlignment` 是**阅读序**对齐。 |

### 事件

`TTyTitleBar` 本身没有额外的 published 事件，但其 published 的 `OnMouseDown/OnMouseMove/OnMouseUp/OnDblClick` 事件槽位**对用户开放**。

标题栏的窗口交互（拖动移动窗口、双击最大化）不再占用这些事件槽位——`TTyTitleBar` 改为**方法覆写**（`MouseDown/MouseMove/MouseUp/DblClick` 各方法先调 `inherited`，再委托给 `TTyForm` 拥有的 `TTyChromeEngine`）。因此你可以自由挂接 `TitleBar.OnMouseDown/...`，不会破坏拖动 / 最大化逻辑。

三个系统按钮的 `OnClick` 由 `TTyForm` 接线：最小化 → `WindowState := wsMinimized`；最大化/还原 → 引擎 `ToggleMaximize`；关闭 → `Close`。

右键标题栏弹窗口菜单（见下一节）。`OnContextPopup` 先触发，里面置了 `Handled := True` 就不弹。

### 窗口菜单

没设 `PopupMenu` 时，右键标题栏弹出库自带的窗口菜单，项目和 Windows 的系统菜单一样：

| 项 | 显示 | 可用 |
|---|---|---|
| 还原 | 窗口能最小化或能最大化，或者已经最大化 | 已最大化 |
| 最小化 | 同上 | 能最小化 |
| 最大化 | 同上 | 能最大化，且还没最大化 |
| 关闭（Alt+F4） | 能关闭 | 总是 |

「能最小化 / 最大化 / 关闭」就是对应的标题按钮在不在：标题栏的 `ShowMinimize` 等开关，加上窗体按 `BorderIcons` 和 `Resizable` 提供的按钮，两边都允许才算。所以只带关闭按钮的 `TTyDialog` 菜单里只有「关闭」；去掉 `biMaximize` 的窗口，「最大化」显示但灰掉。窗口既不能最小化也不能最大化时，前三项照 Windows 的做法整个去掉；但已经最大化的窗口始终留着「还原」。

每项左边带一个小图标，和对应的标题按钮用同一个字形、同一个主题令牌（`--glyph-restore`、`--glyph-minimize`、`--glyph-maximize`、`--glyph-close`），主题换了按钮的图标，菜单里的跟着换。图标跟随菜单项文字颜色，灰掉的项图标也是灰的；系统或程序关了菜单图标（`Application.ShowMenuGlyphs`）时不画。Windows 上「关闭」加粗，和系统菜单一样，表示双击图标做的就是它。

点菜单项等于点对应的标题按钮，走的是同一条路：在 `TTyForm` 上就是上面那三个接线，独立使用的标题栏就是你给按钮挂的 `OnClick`。

- **设了 `PopupMenu`，用你的。** 右键、非 macOS 上单击可见图标或按 Alt+Space 都弹你的菜单。
- **点在标题栏上的其他窗口化控件上**（菜单栏、主题下拉框之类），标题栏不弹，右键请求照常冒泡到窗体。点在三个标题按钮上、或者标题栏上的图形控件（`TTyLabel` 等）上，算作标题栏本身。
- **菜单键**（键盘上的菜单键）弹在 `WindowMenuAnchor`。焦点在标题栏上的窗口化控件里时不弹，和右键点在它上面一样，请求照常冒泡到窗体。
- **Alt+Space**：`TTyForm` 收到 Alt+Space 时弹同一个菜单，和原生窗口一样。Linux 上不少窗口管理器自己占用了这个组合键（GNOME、KDE 的窗口菜单），这时按键先被它们拿走，到不了程序里。
- **macOS** 上不显示「Alt+F4」，也不接 Alt（Option）+Space：mac 没有这个关窗键，Option+Space 是输入不换行空格。

旧项目如需继续使用窗体的右键菜单，可将 `TitleBar.PopupMenu` 指向该菜单。

### 图标

`ShowIcon := True` 后，标题栏在阅读起始侧（左到右时是最左边）画一个图标：

```
[ 图标  标题文本  ...  ] [ Min ] [ Max ] [ Close ]
```

- **取图顺序**：`Icon` → 所在窗体的 `Icon` → `Application.Icon`（工程选项里的程序图标）。都没有图时什么也不画，但位置照样留着，布局不会因为有没有图而跳动。图标里有多种尺寸时挑最接近的一张，再缩放到格子大小。
- **跟着变**：给标题栏的 `Icon`、窗体的 `Icon` 或 `Application.Icon` 换图，标题栏马上重画成新图（窗体和程序图标的变化由 `TTyForm` 转告；标题栏放在别的窗体上时，换了窗体图标要自己调一下标题栏的 `HostIconChanged`）。缩放好的图标留着复用，不是每次重画都重新缩放。
- **尺寸**走主题令牌，逻辑像素，按 DPI 缩放：`--titlebar-icon-size`（图标边长，经典 16、现代 20）、`--titlebar-icon-gap`（图标与标题的间距，经典 6、现代 8）；图标前面的边距沿用 `--titlebar-padding`。图标不会比标题栏高，垂直居中。
- **让位**：标题文字和标题栏上**对齐的**子控件（`Align = alLeft` 等）一起往后挪出图标的位置。自由放置（`alNone`）的子控件保持你写的坐标，不会被挪动（与 §1「范围说明」一致）——标题栏里放菜单栏又要开图标的话，把菜单栏设成 `alLeft`，参考 `examples/classic/toolwindows`。
- 图标手势见上文的分栏规则。Windows 和 Linux 上，菜单展开时再单击图标只会收起菜单。
- **右到左**：图标随整条栏镜像到右边，菜单挂在图标的右下角。
- `ShowIcon = False` 时布局与没有这个功能时逐像素一致（`TyTitleBarLayoutFor` 收到的图标尺寸为 0，就是原来的 `TyCaptionLayoutFor`）。

## 5. 状态与主题

### 状态

TTyTitleBar 继承 `TTyCustomControl` 的状态机制，但实际使用中通常处于 `tysNormal` 状态（不需要 hover/focus 效果）：

| 状态常量 | 触发条件 |
|----------|----------|
| `tysNormal` | 正常 |
| `tysHover` | 鼠标悬停 |
| `tysActive` | 鼠标左键按下 |
| `tysFocused` | 键盘焦点（罕见） |
| `tysDisabled` | `Enabled = False` |

### light.tycss 内置规则

```css
TyTitleBar {
  background: darken(--surface, 6%);  /* 略深于窗体背景 */
  color: var(--on-surface);           /* #1F2937 */
  border-color: var(--border);        /* #D1D5DB */
  border-width: 1px;
  font-size: 10px;
  font-weight: 700;                   /* 标题加粗 */
}
```

内置主题没有定义 `:hover`、`:active`、`:focus` 或命名变体规则（标题栏通常不需要交互状态样式）。

### 按钮布局

可见的按钮从右到左排列，右边对齐控件右边缘（每个宽度 `ButtonWidth`，默认 46px）：

```
[  标题文本  ...  ] [ Min ] [ Max ] [ Close ]
```

文本区域从左侧内边距（`--titlebar-padding`，默认 8px）开始（显示图标时再加图标与间距），到按钮簇占用的那条带（`RightInset`）为止。`RightInset` = 两侧边距（`--caption-button-margin`）+ 可见按钮数 × `ButtonWidth` + 按钮间距（`--caption-button-gap`）；内置主题边距和间距都是 0，三个按钮全可见时就是 138px = 3 × 46。隐藏的按钮不占位，内缩相应变小。

### macOS 的系统按钮槽位

macOS 上 `TTyForm` 是带标题栏的系统窗口，红黄绿按钮由系统画。标题栏（`MacTrafficLights = True` 时）不显示自己的三个按钮，而是在起始侧给系统按钮留出一个槽位：

```
[ ● ● ● ] [  图标  标题文本  ...                          ]
```

- 槽位宽度 = 系统按钮组的宽度 + 两侧边距。边距取 `--caption-button-margin`，但不小于系统自己标题栏里按钮离窗口边的距离（约 7 点）——内置主题的这个边距是 0，适合方形按钮，照搬会让圆按钮贴着窗口边。
- 系统按钮在标题栏高度内垂直居中；标题栏比系统默认的高，按钮也跟着居中。
- 图标、标题、靠左停靠的子控件都从槽位后面（再加 `--titlebar-padding`）开始排。
- 槽位的背景照常由标题栏画，和整条标题栏一样是主题的背景色、渐变或图片。
- 从右到左（`BiDiMode = bdRightToLeft`）时槽位在右侧。
- 其他平台、`MacTrafficLights = False`、或标题栏没有关联 `TTyForm` 时没有槽位，布局和以前完全一样。

### 右到左（`BiDiMode = bdRightToLeft`）

整条标题栏跟着窗口的阅读方向走：

```
[ Close ] [ Max ] [ Min ] [  ...  标题文本  ]
```

按钮簇移到**前导边**（左），并且**内部顺序一起翻**——关闭按钮占住窗口角，然后最大化，然后最小化。按阅读方向读，序列仍然是「最小化 → 最大化 → 关闭」，和左到右时一模一样；这正是 Windows 对 RTL 窗口做的事（`WS_EX_LAYOUTRTL` 整体镜像非客户区）。只平移不翻序会把最小化按钮丢进窗口角、关闭按钮丢到中间，那个顺序在任何平台上都不存在。

实现上这是**一次反射**：`TyCaptionLayoutFor` 先按左到右算完，再用 LCL 的 `BidiFlipRect` 把记录里的每个矩形（三个按钮 + `Band` + `Content`）一起翻过去。侧别、顺序、margin、gap 全都是这一步的推论，所以不可能只翻一半。

`TitleAlignment` 是**阅读序**对齐，不是物理对齐：镜像后 `taLeftJustify` 落在内容区的**右**边缘，`taRightJustify` 落在左边缘，`taCenter` 不动。这与全库的规则一致——作者显式写下的 `Alignment` 是被**覆盖**而非被默认（见 `docs/rtl.md`）。

**不跟着翻的两件事**（都是有意的）：

- **窗口边角码。** `HTBOTTOMLEFT` / `HTBOTTOMRIGHT` 命名的是真实窗口角，一个窗口的左下角在哪个阅读方向下都是左下角。`TyNcHitTest` 因此根本没有方向参数。这与 `TTyStatusBar` 的 size grip 早先做的决定一致。
- **`cbkRestore` 的字形。** 还原图标（两个叠起来的方框，后面那个在右上）目前没有镜像伙伴——`tyControls.Painter.pas` 里没有 `tgRestoreLeft`。它是纯字形，绘制与命中不会因此分叉。

标题栏上**宿主自己放的子控件**不会被镜像（`Align`/`Anchors` 由 LCL 的对齐引擎管，而 LCL 不认 BiDi）。标题文本仍然只放在这些子控件让出的空隙里，所以不会被压在它们下面；选哪段空隙同样按阅读序：镜像后左对齐的标题从**右**边数起（见上表 `CaptionSpan`）。

### 跨显示器 DPI（PerMonitorV2）

把窗口从 100% 显示器拖到 250% 显示器，标题栏高度和按钮宽度都要跟着变，**再拖回来必须一模一样地回到原值**。

做法是**推导，不是累乘**。高度永远由「与 DPI 无关的输入」现算：

```
设备高度 = MulDiv(逻辑高度, 当前 PPI, 96)
逻辑高度 = 显式 TitleHeight（按逻辑 px 记住）或主题的 --titlebar-height
```

`ButtonWidth` 同理：显式设置时会连同**设置那一刻的 PPI** 一起记住，之后由这对 `(值, PPI)` 推导，所以在设置它的那台显示器上它就是你写的那个数，换到别的显示器则只缩放一次。

> **为什么强调「不累乘」。** LCL 自己已经缩放过一遍了：`WM_DPICHANGED` → `TCustomForm.WMDPIChanged` → `AutoAdjustLayout` → `TControl.DoAutoAdjustLayout` 会把每个 `alTop`、`AutoSize=False` 子控件的 bounds 乘上 `新PPI/旧PPI`。早先 `TTyChromeEngine.HandleChangeBounds` 又在此基础上把**当前**高度再乘一次，一次跨屏就乘了两遍：32px 的标题栏在 100%→250% 后变成 216px 而不是 83px——这就是论坛反馈里「高 DPI 下标题栏高得离谱」的来源。
>
> 顺带纠正一个容易想当然的猜测：**四舍五入不是元凶**。`TyRescaleChromeMetric` 半入取整，在 16..120px 高度 × 120/144/240/250 PPI 的全组合上，来回三趟都精确回到原值。真正的问题只有「同一次跨屏被应用了两次」。`TTitleBarDpiTest.TestAccumulatingRescaleSquares` 把这两点都钉住了。

推导式写法还顺带保证了**幂等**：同一个 PPI 上算两次和算一次结果相同，所以即使某条路径重复触发也不会越长越高。

## 6. 代码示例

### 配合 TTyForm（推荐方式）

```pascal
// 在设计器中把 TitleBar 指向一条 TTyTitleBar。
type
  TMainForm = class(TTyForm)
  end;

procedure TMainForm.FormCreate(Sender: TObject);
begin
  TitleBar.Caption := Application.Title;     // 同步标题
  TitleBar.ButtonWidth := 40;                // 可选：调整系统按钮宽度
  // 隐藏最大化按钮（即时重排按钮与内容区右侧内缩）。在对象查看器里设也一样，
  // 窗体按 BorderIcons 做的同步不会把它改回来。按钮藏掉的同时，双击标题栏和
  // 系统的贴顶 / Win+↑ 最大化也一并关闭，与原生窗口去掉最大化框的语义一致。
  TitleBar.ShowMaximize := False;
end;
```

### 独立使用（装饰性标题区域）

```pascal
uses tyControls.Form;

var
  TBar: TTyTitleBar;
begin
  TBar := TTyTitleBar.Create(Self);
  TBar.Parent := Self;
  TBar.Align := alTop;
  TBar.Caption := '我的窗口';
  // 独立使用时需自行绑定系统按钮的 OnClick：
  TBar.CloseButton.OnClick := @CloseButtonClick;
end;

procedure TForm1.CloseButtonClick(Sender: TObject);
begin
  Close;
end;
```

## 7. 注意事项

1. 主栏通过窗体的 `TitleBar` 属性指定，可以放在窗体的子容器内。
2. **按钮宽度可配：** `ButtonWidth` 现为 published 属性（默认 46）；写入后自动重排按钮并刷新右侧内缩，无需子类化。
3. **Caption 与窗体 Caption 不同步：** `TTyTitleBar.Caption` 与窗体 `Caption` 是独立属性，修改窗体 `Caption` 不会自动更新标题栏，需手动赋值 `TitleBar.Caption := Caption`。
4. **子按钮 StyleClass 自动设置：** 三个 `TTyCaptionButton` 子控件的 `StyleClass` 由其 `Kind` 属性自动设置（`'min'`、`'max'`/`'restore'`、`'close'`），无需手动干预。
5. **设计期皮肤未换肤：** 与全库一致，标题栏自绘**皮肤**在 Lazarus 设计器中以内置默认外观呈现（设计器无运行期主题），布局/几何则是 WYSIWYG 的。详见 [ttyform.md](ttyform.md) 第 6 节。
6. **macOS 的设计期与运行期：** 设计器里只有主栏或独立栏显示自己的按钮，没有系统按钮的槽位；运行时（`MacTrafficLights = True`）换成窗口的红黄绿按钮，标题和左侧子控件会右移一个槽位的宽度。在 macOS 上布置靠左的标题栏子控件时，留意运行时这段位移。
7. **窗体放进页签时：** 标题栏所在的 `TTyForm` 被放到另一个控件上（嵌入）时，标题栏只是一个标题条：拖不动、顶边不缩放、双击没有反应，最小化和最大化按钮隐藏，关闭按钮调用窗体的 `Close`；它从不作用到宿主窗口。窗体拿下来变回窗口后一切恢复。见 [ttyform.md](ttyform.md) 第 9 节。
