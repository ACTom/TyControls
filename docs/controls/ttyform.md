# TTyForm — API 参考

## 1. 概述

`TTyForm` 是 TyControls 自绘窗口（自定义窗框）的**唯一**入口：要让窗口拥有自绘标题栏、保留的内容区以及未来的 ribbon/菜单/工具栏条带，**让你的窗体类从 `TTyForm` 继承**即可：

```pascal
type
  TMainForm = class(TTyForm)   // 自绘窗框窗口
    // ... 你的控件（拖到内容区中）
  end;
```

需要**原生**（系统标题栏、系统边框、无自绘）的窗口时，仍然继承普通的 `TForm`——这是原生路径，不需要 TyControls 做任何处理。一句话：

> **要原生 → 用 `TForm`；要自绘窗框 → 继承 `TTyForm`。**

`TTyForm` 自出生即为无边框窗口（`BorderStyle = bsNone`）。标题栏和控件都直接放在窗体上：

- **`TitleBar: TTyCustomTitleBar`**——可关联的标题栏，走的是 `Form.Menu` 那种「属性指向一个组件」的模式，
  不是硬塞的子组件。它是窗体的子控件，`Align = alTop`。
- **你的控件**放在标题栏下面，和普通窗体一样。`TTyLabel`、`TTyShape` 这类图形控件也直接放在窗体上。
- **非可视组件**（样式控制器、定时器、对话框组件、图像列表、菜单）也在窗体上。

File > New 的 *TyControls Form / Application* 模板已经放好标题栏，并写好了 `TitleBar =`。

> **历史变更：** 旧的窗框控制器 `TTyFormChrome`（挂在普通 `TForm` 上的非可视 `TComponent`）已被**移除**，由 `TTyForm` 取代。若你在迁移旧代码，请参见 [formchrome.md](formchrome.md)。

### 从 3.x 过来：`Surface`

3.x 的窗体把标题栏和控件都放在一个 `TTyFormSurface`（名叫 `Surface`）里。以前在 Windows 上，窗体画不到自己的右边缘和下边缘；现在能画到了，所以 4.x 不再需要它。

- 这样的窗体在 4.x 里照常加载、照常工作。
- 单元里还声明着 `Surface: TTyFormSurface;` 时，编译会有一条警告：`TTyFormSurface` 已废弃，5.0 删除。
- 设计期迁移：在窗体或 `Surface` 上点右键，选「把控件移出 Surface」（英文界面是 *Move controls out of the Surface*）。控件变成窗体自己的，在 Windows 和 macOS 上位置和 Tab 顺序不变；`Surface` 随后删除，单元里的字段也一起去掉。`Surface` 没有正好铺满窗体时，这个命令不执行。撤销（Ctrl+Z）不一定能恢复原来的 Tab 顺序，运行前先保存窗体。
- 批量迁移：`python scripts/remove-form-surface.py [--dry-run] <文件或目录>...`，改 `.lfm` 和同名的单元。处理不了的窗体会列出原因，文件不动。
- 两种办法遇到下面的情况都不动，并说明原因。先把它改回默认，或者手工移：
  - 窗体继承自别的窗体，或者 `Surface` 是继承来的；
  - 窗体上有不止一个 `Surface`；
  - `Surface` 没有正好铺满窗体：不是 `alClient`、位置或大小不是窗体的客户区，或者窗体自己设了 `BorderWidth`、`ChildSizing`、滚动范围；
  - `Surface` 隐藏或禁用；
  - 窗体上 `Surface` 旁边还有别的控件（不管对不对齐、显不显示）；
  - `Surface` 自己设了会传给控件或者看得见的东西：`Color`、`Font`、`ShowHint`、`BiDiMode`、`Hint`、`TabStop`、`PopupMenu`、`StyleClass`、`StyleOverride`、`Cursor`、`ChildSizing`；脚本对 `Surface` 上任何别的属性也一样；
  - `Surface` 上挂了事件；
  - 有别的属性指向 `Surface`，比如窗体的 `ActiveControl`、控件的锚点。
- `TTyFormSurface` 在 5.0 删除。

## 2. 单元

| 项目 | 值 |
|------|-----|
| 单元 | `tyControls.Form` |
| 基类 | `TForm` |
| 出生边框样式 | `bsNone`（无边框） |
| 设计期可用 | 是（作为窗体祖类，从它继承；它不是放在调色板上的组件） |

## 3. 架构

```
TTyForm = class(TForm)                      // 构造时即 bsNone
  ├─ TitleBar : TTyTitleBar  (alTop)        // 条带 0：标题栏（由 Form.TitleBar 关联）
  │     ├─ 系统按钮（最小化/最大化/关闭）—— 代码持有，位于右侧空槽
  │     └─ 可定制内容区（左侧标题/图标 + AdjustClientRect 中间条）
  ├─ （其他条带：菜单 / ribbon / 工具栏 —— alTop，按自上而下顺序创建）
  └─ 你的控件放这里

TTyChromeEngine（由 TTyForm 拥有/释放）     // 与窗体无关的窗口行为
  拖动移动 · 边缘缩放 + 悬停光标 · 自绘无边框最大化/还原 · 跨屏 DPI 重缩放
```

窗口行为本身（标题栏拖动移动、8 向边缘缩放、自绘无边框最大化/还原、跨显示器 DPI 重缩放）被抽取到一个**与窗体无关**的辅助对象 `TTyChromeEngine` 中，`TTyForm` 拥有它并把事件委托给它。这让 `TTyForm` 保持轻薄，也保留了无头（headless）测试能力。

> **缩放区（resize zone）：** Windows 和 macOS 上窗口边缘由系统负责缩放；Windows 10 及更早的版本上缩放区是窗口自己最外面的 6px，见 §8「Windows 上的窗口外框」。GTK、Qt 不给无边框窗口画边框，窗体自己沿窗口四边留 **6px**（按 DPI 缩放；私有字段，默认 6，引擎的 `BorderZone`，宽度只由它决定）给边缘缩放，最大化、`Resizable = False`、卷起、全屏时没有。它不是可发布属性。
>
> - **GTK2：** 这一圈在窗口里、客户区外面，像系统边框一样：所有控件（对齐的、按 `Left`/`Top` 摆的）都在客户区里，布局和 Windows、macOS 一致。这圈用窗体的 `Color` 填充，鼠标移上去显示缩放光标，按下后交给窗口管理器缩放（模态对话框由窗体自己缩放）。LCL-GTK2 的 `Width`/`Height` 指客户区，所以窗口比 `Width`×`Height` 各大 12px（两圈）。
> - **Qt5、Qt6：** 不留圈。客户区就是整个窗口，和 Windows 一样，布局一致；窗口外沿 6px 盖在那里的控件上面（标题栏、面板、任何控件都一样）：鼠标在这里时显示缩放光标，下面的控件收不到这次移动和点击，按下左键就缩放窗口。在控件里按下、拖到边上（选文字、拖滚动条、拖分隔条）照常归控件，不会变成缩放。所以：
>   - 3.x 带 `Surface` 的窗体原来四周那圈 6px 没有了，`Surface` 铺满窗口；
>   - 贴着窗口边缘的控件，最外 6px 用来缩放、点不到（比如窗口边上滚动条的外侧一条）。
> - **GTK3** 的客户区铺满窗口。有无 `Surface`，按坐标摆放的控件与标题栏都保持相同的相对位置。窗口四边和四角最外侧的 6px（随 DPI 缩放）用于拖边，显示缩放光标。这里的左键按下由窗口管理器处理，覆盖范围内的子控件收不到这次点击。从子控件内部开始的拖动仍归该控件。模态窗体（如可调整大小的 `TTyDialog`）和 GTK2 一样由窗体自己缩放，因为管理对话框的窗口管理器可能不让交互缩放它们。窗口管理器会拿到窗体的最小尺寸（`Constraints.MinWidth` / `MinHeight`，以及标题栏内容需要的最小宽度），拖边不会缩到更小。
> - **设计期：** 设计器里没有缩放区，窗体按客户区排版，`ClientWidth`/`ClientHeight` 和其他平台一样写进 `.lfm`。

## 4. 属性表

### published 属性

| 属性 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `TitleHeight` | `Integer` | `32` | 标题栏高度（逻辑像素）。写入时重新布局顶部条带（`TitleBar.Height`）。 |
| `BorderIcons` | `TBorderIcons` | `[biSystemMenu, biMinimize, biMaximize]` | 决定窗口**提供**哪些标题栏按钮：`biSystemMenu`→关闭、`biMinimize`→最小化、`biMaximize`→最大化（仅当 `Resizable`）。变更时即时同步到关联的标题栏。标题栏自己的 `ShowMinimize`/`ShowMaximize`/`ShowClose` 是另一道门：按钮只在两边都允许时显示，这里的同步不覆盖它们。 |
| `Resizable` | `Boolean` | `True` | 是否允许边缘拖拽缩放；同时门控最大化按钮（`False` 时即使含 `biMaximize` 也隐藏最大化）。 |
| `BorderStyle` | `TFormBorderStyle` | `bsNone` | 窗口本身永远无边框、自绘窗框；4.0 起 `BorderStyle` 决定这个窗框提供什么，照 VCL 的边框样式（见 §4.1）。`bsNone` 是到目前为止所有 `TTyForm` 存的值，行为不变。 |
| `TransparentColor` | `Boolean` | `False` | VCL 的颜色键：窗口里**正好**是 `TransparentColorValue` 这个颜色的像素不画出来，点上去也穿到后面的窗口。见 §8.1。 |
| `TransparentColorValue` | `TColor` | `clBlack` | 颜色键用的颜色（取 RGB；系统色按设置那一刻的值）。 |
| `AlphaBlend` / `AlphaBlendValue` | `Boolean` / `Byte` | `False` / `255` | LCL 的整窗半透明，和 `TForm` 一样。Windows 上它和颜色键共用一个分层窗口，改它时颜色键保持不变。 |

> 缩放边框宽度（旧 `TTyFormChrome.BorderZone`）在 `TTyForm` 上**不再是 published 属性**；它是固定的 6px（见上面的「缩放区」）。

### 4.1 `BorderStyle`（4.0）

VCL 窗体靠 `BorderStyle` 定能不能拉大小、有没有最小化最大化按钮。从前 `TTyForm` 把它一律改回 `bsNone`，
移植过来的对话框于是能拉大小、带着最小化最大化。现在它照 VCL 的意思生效：

| `BorderStyle` | 拉大小 | 最小化 | 最大化 |
|---|---|---|---|
| `bsNone`、`bsSizeable` | 看 `Resizable` | 看 `BorderIcons` | 看 `BorderIcons` 和 `Resizable` |
| `bsSingle` | 不能 | 看 `BorderIcons` | 看 `BorderIcons` 和 `Resizable` |
| `bsDialog` | 不能 | 没有 | 没有 |
| `bsToolWindow` | 不能 | 没有 | 没有 |
| `bsSizeToolWin` | 看 `Resizable` | 没有 | 没有 |

- **不改写别的属性。** `BorderStyle` 是叠在 `Resizable`、`BorderIcons` 上的一道门，不去改它们的值；改回
  `bsNone`，窗体就照那两个属性来。两个只读函数给出此刻生效的结果：`ResizableInForce`、`BorderIconsInForce`。
- **窗口本身还是无边框的。** 系统的边框、标题栏都不会出现（`inherited BorderStyle` 一直是 `bsNone`），变的只是
  自绘窗框提供的操作：边缘拖拽、双击标题栏最大化、最小化和最大化按钮。Windows 自己的最小化（Win+↓、点任务栏
  按钮）也跟着：没有最小化按钮的窗口，Windows 也不让它最小化。
- **`WindowState := wsMaximized` 什么样式都能最大化**，和 VCL 的 `SetWindowState` 一样：没有最大化按钮的
  对话框也可以在代码里或在设计器里设成最大化显示。`Resizable = False` 的窗体照旧不最大化。
- `bsSingle` 是 VCL 的「固定大小但能最大化」：边缘拖不动，最大化按钮、双击标题栏仍按 `BorderIcons`。
- **工具窗口的小标题栏没有做。** 标题栏没有「小号」模式，`bsToolWindow` / `bsSizeToolWin` 只管按钮和拉大小，
  标题栏照常高；要矮一些，设 `TitleHeight`。也不改任务栏按钮。
- **`bsNone` 不是「没有标题栏」。** 到 3.x 为止所有 `TTyForm` 都存的是 `bsNone`（或者不存），它们都有自绘标题栏，
  所以 `bsNone` 保留原来的意思。不要标题栏就不放 `TTyTitleBar`。
- 旧窗体：都存 `bsNone` 或不存，读进来行为和以前一样。

### public 只读属性（non-published）

| 属性 | 类型 | 说明 |
|------|------|------|
| `TitleBar` | `TTyCustomTitleBar` | **可关联**的标题栏——指向窗体上某个 `TTyTitleBar` 实例（`Form.Menu` 模式），不是构造时硬创建的子组件。4.0 起类型是 `TTyCustomTitleBar`：从它派生的第三方标题栏同样挂得上、放上窗体同样自动关联（`MenuBar` 同理是 `TTyCustomMenuBar`）。流式化的 `.lfm` **必须显式写 `TitleBar = <名字>`**，否则窗口拖不动。 |
| `MenuBar` | `TTyCustomMenuBar` | 窗体的主菜单栏，指向窗体上某个 `TTyMenuBar`。设了之后，菜单项的快捷键（`ShortCut`）才会生效；macOS 上这个菜单交给系统，显示在屏幕顶端的全局菜单栏，窗口里的菜单栏隐藏。不设的话菜单栏照样显示、能点，只是快捷键不起作用。 |

> **不用 `Menu`。** `TTyForm` 不把继承来的 `Menu` 当原生菜单栏用（macOS 上由 `MenuBar` 负责交给系统）。对象检查器里不显示它，往窗体上放 `TMainMenu` 时设计器也不会自动设它。从 `.lfm` 读进来的、或窗口创建前在代码里设的菜单，会被移出 `Menu`，没设 `MenuBar` 时它的快捷键照常有效。菜单请用 `TTyMenuBar` 加 `MenuBar`。

### 继承的标准 TForm 生命周期事件

`TTyForm` **就是**一个 `TForm`，因此 `OnCloseQuery`、`OnClose`、`OnShow`、`OnActivate`、`WindowState` 等都是标准的、已 published 的窗体事件，可在对象查看器里直接挂接。`OnPaint` 在窗体整个画完之后触发——主题背景，以及派生类在 `inherited Paint` 之后自己画的东西（比如对话框的图标）——每次绘制一次，所以事件里画的在最上面（4.0 起；之前 `TTyForm` 从不触发它）；设计期不触发。旧 `TTyFormChrome` 的自定义 `OnMinimize/OnMaximize/OnRestore` 事件**已废弃**——标准窗体生命周期已经覆盖这些需求（最大化由引擎处理，最小化即 `WindowState := wsMinimized`）。

## 5. 方法

### public 方法

#### `procedure ApplyChromeTheme(AController: TTyCustomStyleController)`

从 `TyForm` 主题令牌解析窗体背景：调用 `AController.Model.ResolveStyle('TyForm', '', [])`，若解析出 `tpBackground` 且为纯色（`tfkSolid`），将该颜色赋给窗体 `Color`/背景。用于让无边框窗体的背景与主题保持一致（遵守"视觉由主题令牌驱动"的硬性原则——背景不在控件代码里写死）。

通常在窗体的 `OnCreate`/`OnShow` 中、加载主题后调用一次：

```pascal
procedure TMainForm.FormCreate(Sender: TObject);
begin
  StyleCtrl := TTyStyleController.Create(Self);
  StyleCtrl.LoadThemeCss(GetThemesDir + 'light.tycss');
  ApplyChromeTheme(StyleCtrl);     // 背景取自 TyForm 主题令牌
  TitleBar.Caption := Caption;     // 同步窗体标题到标题栏
end;
```

### 标题栏系统按钮的行为接线

标题栏上三个系统按钮的 `OnClick` 由框架接线（按 identity 接，不按位置），行为如下：

| 按钮 | 行为 |
|------|------|
| 最小化（Min） | macOS：把这个窗口收进 Dock。其他平台：主窗体最小化整个程序（任务栏按钮），其他窗体 `WindowState := wsMinimized` |
| 最大化/还原（Max） | 引擎 `ToggleMaximize`。Windows、Linux：自绘无边框最大化/还原，避让任务栏工作区；macOS：系统的缩放（zoom） |
| 关闭（Close） | `Close`（走标准 `OnCloseQuery` → `OnClose` 流程） |

macOS 上默认显示的是窗口自己的红黄绿按钮（`TTyTitleBar.MacTrafficLights = True`），行为由系统负责：绿灯默认全屏、按住 Option 是缩放。设 `MacTrafficLights := False` 才显示上面这三个按钮。

### 窗口菜单与 Alt+Space

右键标题栏弹出窗口菜单（还原、最小化、最大化、关闭），按 `BorderIcons`、`Resizable` 和是否已最大化决定哪些项显示、哪些灰掉；点菜单项等于点对应的标题按钮。窗体收到 **Alt+Space** 时也弹这个菜单，和原生窗口的系统菜单一样（macOS 除外，那里 Option+Space 是输入字符）。给 `TitleBar.PopupMenu` 设了自己的菜单，三处都换成你的。标题栏开了 `ShowIcon` 时，单击图标同样弹它，双击图标关闭窗口。规则细节见 [titlebar.md](titlebar.md)「窗口菜单」「图标」。

**从 3.0 升级：** 右键标题栏不再冒泡到窗体的 `PopupMenu`——3.0 时给窗体设的右键菜单在标题栏上也会弹，4.0 起标题栏弹自己的窗口菜单。要旧行为，把 `TitleBar.PopupMenu` 设成窗体的菜单（`TitleBar.PopupMenu := PopupMenu;`），单击图标和 Alt+Space 也会跟着弹它。

### 右到左（`BiDiMode = bdRightToLeft`）

把窗体的 `BiDiMode` 设成 `bdRightToLeft`（它会经 `ParentBiDiMode` 传播到标题栏），**窗框跟着一起镜像**：标题文本移到右边，系统按钮簇移到左边并翻转内部顺序（关闭占窗口角）。细节与理由见 [titlebar.md](titlebar.md) §5「右到左」。

窗框里**不跟着翻**的部分，都是有意的：

- **原生窗口边角码。** `TyNcHitTest` / `TyResolveNcHit` 交给 OS 的 `HTBOTTOMLEFT` / `HTLEFT` 等命名的是**真实窗口边角**，与阅读方向无关，因此这两个纯函数根本没有方向参数。镜像窗口若从被抓那一角的镜像位置缩放，窗口会没法用。
- **交给 OS 的标题拖拽带。** 它只是一个**高度**（`ACaptionHeight`），对 x 全程不敏感——整条顶栏一律回答 `HTCAPTION`。系统按钮是窗口化子控件，OS 按它们各自的 HWND 路由，所以按钮的 x **从来没有**报给过 OS，镜像按钮簇不需要同步任何第二份几何。
- **窗体上子控件的 `Align` / `Anchors` 布局。** LCL 自己的对齐引擎不认 BiDi（见 [../rtl.md](../rtl.md)）。

## 6. 设计期行为（重要）

`TTyForm` 在 Lazarus 设计器中是**布局级 WYSIWYG**：

- **几何/布局是真实的**——标题栏占据顶部条带；你拖到窗体上的控件在设计期就位于条带**下方**，与运行期一致。这正是用 `TTyForm` 取代控制器方案的核心收益。
- **标题栏皮肤在设计期是未换肤（unthemed）的**——和**所有**其它 tyControl 一样，设计器没有运行期主题上下文，因此标题栏的自绘**皮肤**在设计期以内置默认外观呈现，而非你运行时加载的 `.tycss` 主题。**这不是 bug**，请勿把设计期未换肤的标题栏当成缺陷。

> **流式化（streaming）说明：** 标题栏来自 `.lfm`，不是构造函数创建的。这一点很要紧：
> **`.lfm` 必须显式写 `TitleBar = <标题栏名字>`**——那是一个关联属性，不写则窗体没有标题栏可拖，
> 窗口拖不动。新建窗体用 File > New 的模板即可，模板已经写好。
> 参考 [examples/classic/button/umain.lfm](../../examples/classic/button/umain.lfm)。3.x 的窗体见上面「从 3.x 过来」。

## 7. 状态与主题

`TTyForm` 自身的窗体背景来自 `TyForm` 主题令牌（经 `ApplyChromeTheme` 应用）。其两个子组件各有自己的 typeKey 与主题规则：

| typeKey | 子组件 | 内置默认 |
|---------|--------|----------|
| `TyTitleBar` | `TitleBar`（`TTyTitleBar`） | 略深于窗体背景的标题条 —— 详见 [titlebar.md](titlebar.md) |
| `TyFormSurface` | 3.x 窗体的 `Surface`（`TTyFormSurface`，已废弃） | **随库主题刻意不定义**——`Surface` 画的就是窗体自己的主题背景（`TyForm` 令牌），它自身不该再叠一层表面色。见 [tycss-reference §8.4](../tycss-reference.md) |
| `TyCaptionButton` | 标题栏系统按钮 | 透明背景，hover/active 着色；`close` 变体 hover 变红 —— 详见 [captionbutton.md](captionbutton.md) |

`TyForm` 令牌在内置主题中为 `background: darken(--surface, 4%)`（窗体背景）。

## 8. 窗口圆角与原生投影阴影

无边框的 `TTyForm` 在支持的平台上**默认**拥有抗锯齿圆角与原生投影阴影——**无需任何主题令牌**。视觉由两个 `TyForm` 令牌驱动，可在 `.tycss` 中覆盖或关闭：

```css
TyForm {
  border-radius: 12px;     /* 圆角半径（默认 8）；逻辑像素 */
  border-radius: 0;        /* 关闭圆角（方角窗口）       */
  window-shadow: false;    /* 关闭原生窗口阴影           */
}
```

> **默认开启：** 内置主题的 `TyForm` 规则未设置这两个令牌，因此走代码默认值（半径 8 + 阴影开）。要关闭就显式写 `border-radius: 0` / `window-shadow: false`。默认半径常量 `TyDefaultWindowRadiusPx` 是代码里唯一的视觉默认值，且完全可被 css 覆盖——仍符合"视觉由主题令牌驱动"的原则。

### 运行时按窗覆盖：`StyleOverride`

`TTyForm` 与所有 Ty 控件一样发布了 `StyleOverride`（无选择器的裸 CSS 声明块，叠加在解析后的 `TyForm` 样式**之上**，仅作用于这一个窗口实例；同一套解析/合并引擎，`var(--x)` 绑定当前主题并随换肤重绑）。运行时赋值**立即生效**——包括实时开关原生阴影/圆角：

```pascal
Form1.StyleOverride := 'window-shadow: false; border-radius: 0;';  // 本窗关阴影+方角
Form1.StyleOverride := '';                                         // 恢复主题默认
```

覆盖会到达窗体背景绘制、玻璃底图重建、标题栏回退色、`ThemedBgColor` 与 OS 窗口特效的**全部**消费点。注意：主题化背景绘制仍遵守既有规则（仅在赋了 `Controller` 时绘制）；OS 阴影/圆角路径无 Controller 时也生效（走内置默认控制器）。

### 8.1 颜色键：`TransparentColor`（4.0）

VCL 做异形窗口的老办法：把要挖掉的地方涂成一个专用颜色，`TransparentColor := True`，
`TransparentColorValue := 那个颜色`。

```pascal
Form1.StyleOverride := 'background: #FF00FF;';   // 窗体底色就是要挖掉的颜色
Form1.TransparentColorValue := $FF00FF;
Form1.TransparentColor := True;                    // 只剩上面的控件和图
```

- 颜色要**完全一样**。抗锯齿的边缘和这个颜色混过，会留下一圈带颜色的毛边，VCL 也一样；做圆角或斜边时选一个
  和周围接近的键色，或者用 `SetShape`。
- 打开后窗口**没有阴影、是方角**：阴影和 DWM 圆角都是围着整个矩形画的，挖空之后只会在空处画出一个框。关掉
  颜色键，阴影和圆角回来。
- 和 `AlphaBlend` 可以同时用（Windows 的分层窗口两样都支持）。LCL 自己设 `AlphaBlend` 时只设透明度、会把颜色键
  冲掉，所以 `TTyForm` 自己发布了 `AlphaBlend` / `AlphaBlendValue`，改它们之后把颜色键补回去。通过 `TForm`
  类型的引用去改，补不回来。
- 窗口重建（换父控件、改某些样式）后自动再设一次；设计期不生效（和 LCL 的 `AlphaBlend` 一样）；嵌进页签或面板
  的窗体不生效。
- **只有 Windows。** 其它平台的窗口系统没有颜色键，这两个属性在那里什么都不做。要在 macOS / Linux 上做异形
  窗口，用 LCL 的 `SetShape`（按区域或单色位图给窗口定形），Windows 上它同样可用。

### 平台支持矩阵

| 平台 | 圆角 | 阴影（开） | 阴影（关，`window-shadow: false`） |
|------|------|------|------|
| Windows 11 | 抗锯齿（DWM 圆角偏好） | DWM 标准窗框阴影 | 关闭 per-window DWM 非客户区渲染（**待 Win11 真机验证**：预计连带失去 DWM 圆角与 1px 边框） |
| Windows Vista–10 | 方角（不上锯齿 region） | 可缩放窗口=DWM **标准窗框阴影**（客户区铺满整个窗口时阴影不变，Win10 19044 实测）；固定尺寸窗口=玻璃扩展阴影（`DWMNCRP_ENABLED` + `DwmExtendFrameIntoClientArea` 顶部 1px） | 关闭 per-window DWM 非客户区渲染 + 全窗框吞并（Win10 19044 实测：干净直角边缘，无阴影无残框） |
| Windows XP | 方角 | 无（无 DWM 合成器） | 本来就无 |
| macOS | 系统窗口圆角（随系统版本，对话框一样；`border-radius` 在 macOS 上不起作用） | 系统阴影，形状跟着圆角 | `NSWindow.hasShadow := false` |
| Linux（GTK / Qt） | 由桌面环境决定 | 由桌面环境决定 | 由桌面环境决定 |

### 实现要点

- **抗锯齿优先：** 只在能做出**平滑**圆角的平台圆角（Win11；macOS 的圆角是系统窗口自带的）；老版 Windows 保持方角，但仍可加原生阴影。这是经过权衡的取舍——锯齿圆角比方角更难看。
- **不限定 Win10+：** Windows 路径通过运行期 `GetProcAddress` 动态加载 `dwmapi.dll`（绝不静态 `external`），因此可执行文件在 Win7/XP 上**照常启动**，查不到 DWM 函数时优雅降级。
- **半径映射：** Win11 的 DWM 只接受枚举（round≈8px / small≈4px / none），无法精确到任意像素，`border-radius` 据此映射到 round/small。macOS 的圆角由系统决定，不读 `border-radius`。
- **阴影开关的真实机制（Windows）：** 可缩放的 `TTyForm` 是 `WS_CAPTION|WS_THICKFRAME` 窗口，其阴影是 DWM 为"有窗框的窗口"画的**标准窗框阴影**，与 `DwmExtendFrameIntoClientArea` 的 margins 完全无关——这正是 3.0-alpha 里 `window-shadow: false` 曾经完全无效的根因（margins 清零根本删不掉标准阴影）。现在关阴影 = `DWMWA_NCRENDERING_POLICY := DISABLED`（per-window 关掉 DWM 非客户区渲染）；同时由于关渲染后留给系统的窗框带会被旧式 GDI 画成一圈经典残框，`WM_NCCALCSIZE` 在关阴影期间改为**全窗框吞并**（client = 整个窗口矩形），残框带不复存在。关阴影后，窗口边缘照样能拖动缩放：拖边区里的子窗口把鼠标让给窗体（见上面的"Windows 上的窗口外框"）。开阴影 = `ENABLED`（显式设置，同一 HWND 上可反复实时翻转）；`ENABLED` 而非默认值还顺带修好了固定尺寸窗口（`WS_POPUP`）从未有过阴影的老缺口——弹出式窗框不渲染非客户区，玻璃扩展在默认策略下是死的。
- **最大化变方角：** 最大化时圆角自动关闭（否则四角会露出桌面），还原时恢复——由 chrome 引擎的 `ToggleMaximize` 触发重新应用。
- **应用时机：** 首次显示（`DoShow`）、`Loaded`、主题切换（`ApplyChromeTheme`）、`StyleOverride` 赋值、最大化/还原时各应用一次。半径为逻辑像素，故 DPI 变化无需重新应用。
- **架构隔离：** 窗体只调 `TyApplyWindowEffects` 一个入口。Windows 的 DWM 代码在 `tyControls.WindowEffects`；macOS 的代码在 `tyControls.CocoaWS`，经 `tyControls.PlatformWS` 的门面调用（`TyApplyWindowAppearance`）。Linux 各 widgetset 留有 widgetset-aware 扩展口（Qt 透明窗 + 自绘抗锯齿圆角 + 自定义阴影是未来最有希望的路径）。

### Windows 上的窗口外框（`window-frame`）

可调整大小的 `TTyForm` 在 Windows 上留不留系统窗框，按 Windows 版本定：

| Windows | 默认（`window-frame: auto`） | `window-frame: system` |
|------|------|------|
| 11 | 左、右、下保留系统窗框（只去掉顶部）。系统那条 1px 边线由 `DWMWA_BORDER_COLOR` 隐藏，拖边区在窗口**外侧** | 同左 |
| 8 / 8.1 / 10 | **没有系统窗框**：客户区就是整个窗口，标题栏和控件铺到窗口边缘，不再有系统颜色的 1px 边线。阴影、八个方向拖边（系统自己的缩放循环）、贴靠、最大化都保留。拖边区是窗口自己最外面的 `BorderZone` 像素 | 左、右、下保留系统窗框（#313 之前的样子），有那条 1px 边线 |
| Vista / 7 | 同 8 / 10，不再有毛玻璃窗框。DWM 合成被关掉时（经典主题）去掉 `WS_CAPTION`，以免系统在失焦时把经典标题栏画在我们的标题栏上；合成在运行中开关会重新选择 | 四边都是系统的毛玻璃窗框（#313 之前的样子） |
| XP | 没有系统窗框，没有 `WS_CAPTION`（不变） | 同左 |

`window-shadow: false` 在所有版本上都是"没有系统窗框、没有 `WS_CAPTION`"，与 `window-frame` 无关。

`window-frame` 是 `TyForm` 令牌，取值 `auto`（默认）或 `system`，写在主题里或 `StyleOverride` 里都行，运行时赋值立即生效：

```pascal
Form1.StyleOverride := 'window-frame: system';   // 本窗要回系统窗框
```

**拖边区在窗口里面时（8 / 10、Vista / 7、XP、关阴影）：** 位于拖边区的子窗口把鼠标让给窗体，在那里按下就是系统的缩放。之后才创建、句柄重建、或者用 `SetParent` 挪进窗体的子窗口也一样；挪出去的、窗体换成系统窗框的，就不再让。鼠标被某个子窗口捕获时（例如在编辑框里拖选文字拖到了边上）不让。窗口最大化、`Resizable = False`、卷起时没有拖边区。

**`Width` / `Height` 就是看得见的窗口：** 在 Windows 上，顶层 `TTyForm` 运行时的 `Width` / `Height`（代码里写的、读回来的）都是屏幕上看得见的那个窗口的大小，三种模型都一样；`ClientWidth` / `ClientHeight` 是看得见的客户区（没有系统窗框时等于 `Width` / `Height`），`Constraints` 也按这个大小算。设计期的窗体照 LCL 的规矩读写（IDE 存进 .lfm 的数和 `TForm` 一样）；嵌入的 `TTyForm` 没有窗框，窗口就是它的大小。

- 以前 LCL 按窗口样式推算一圈 TTyForm 实际没有的系统边框：读回的 `Width` / `Height` 比写进去的小 16×39（96 dpi），程序关闭时保存、下次启动再设回去，窗口每次缩小一圈；`Width := 800` 实际得到 816 宽。现在保存再设回是同一个大小。以前为这个漂移在代码里自己补偿过的程序，要把补偿去掉。
- 和 3.x 比：有阴影、可调大小、按"只去顶部"模型显示的窗体（3.x 在 Windows 上都是这个模型）现在比 3.x 大 14×7：设计成 420×300 的窗口，3.x 显示 406×293，现在 420×300。固定大小和 `window-shadow: false` 的窗体大小不变。3.x 保存下来的大小（读回的数比当时看到的小 2×32）第一次设回时，窗口比上次看到的小 2×32，之后就稳定了。
- `Left` / `Top` 是窗口的坐标，不是看得见的部分的：在"只去顶部"模型上，窗口左边和下边还有一圈看不见的边框（96 dpi 下左右各 7、下边 7），所以看得见的左边在 `Left + 7`。`poScreenCenter` / `poMainFormCenter` 居中的是窗口矩形：水平方向左右对称，结果和看得见的部分一样；竖直方向看得见的部分偏上 3 px，没有另作处理（LCL 按窗口坐标算位置，要改得接管它的居中逻辑）。换模型（`window-frame`、`Resizable`）时窗口会跟着挪，保持看得见的左上角不动。
- 引擎的最大化把看得见的部分正好放在工作区上（窗口比工作区多出看不见的那圈边框）。
- 这些在 Windows 10 上、隐藏桌面里、96 dpi 下测过；144 dpi 的边框宽度通过测试接口算过（测试程序不感知 DPI），没有在真的 144 dpi 屏幕上量过。

**可见的变化：** 贴边控件最外面那几像素按下去是缩放，不再是点击；别的线程或进程的子窗口（例如嵌入的浏览器）让不了鼠标，它盖住的那段边拖不动；窗口外侧不再有拖边区。需要以前的样子就写 `window-frame: system`。

### macOS 上的窗口外框

macOS 上 `TTyForm` 不是无边框窗口：LCL 照常创建窗口后，它被改成带标题栏的系统窗口，标题栏透明、不显示标题文字，内容铺满整个窗口。标题栏仍然由 `TTyTitleBar` 画，所以外观和别的平台一致；窗口本身的这些事交给系统：

- **圆角和阴影**：系统窗口自带，对话框一样，全屏时系统去掉圆角。`window-shadow: false` 照样关阴影。
- **窗口外观**：窗口的浅色/深色外观跟着主题背景的明暗走，深色主题下系统画的那圈细边框不会发亮。换主题时一起换。
- **缩放和拖动**：四边四角拖拽缩放（`Resizable = False` 时不能缩放）；拖标题栏走系统的拖动，能拖到屏幕边缘平铺、跨显示器。
- **最大化**：系统的缩放（zoom）。用户点绿灯或双击造成的缩放，最大化/还原图标会跟着变。
- **双击标题栏**：`CaptionAction = tcaMaximize`（默认）时跟随系统设置（「桌面与程序坞」里的「连按窗口标题栏以」：缩放 / 最小化 / 不执行任何操作）；设成 `tcaRollUp` 或 `tcaNone` 时以你的设置为准。
- **最小化**：把这个窗口收进 Dock。
- **全屏**：指针移到屏幕顶端时系统滑下来的标题栏是系统原样（不透明、显示窗口标题）；我们的标题栏照常在下面，不变。
- **最小宽度**：窗口拖不到比标题栏内容更窄——左边是红黄绿槽位、起始内边距和固定在左边的控件，右边是固定在右边的控件（`alRight`，或只锚定右边），两组碰头就停住，否则右边的控件会被挤到左边的控件和红黄绿底下。两边都锚定的控件（比如占满空位的搜索框）会先缩到它自己的 `Constraints.MinWidth`。`Constraints.MinWidth` 更大时以它为准；`Constraints` 在 macOS 上拖动时直接停住，不再拖过头再弹回。
- **系统按钮**：见 [titlebar.md](titlebar.md) 的「macOS 的系统按钮槽位」。没有关联标题栏的 `TTyForm` 不显示系统按钮；`BorderIcons`、`Resizable` 和标题栏的 `ShowMinimize` / `ShowMaximize` / `ShowClose` 关掉的按钮显示为灰色（macOS 的惯例），不隐藏。

## 9. 把窗体放进页签或面板（嵌入）

从 Delphi 迁过来的程序常把一个业务窗体放进页签里用，窗体自己的 `OnCreate`、`OnShow`、`OnClose` 和可视继承都照旧。`TTyForm` 支持这种用法，不需要设任何属性：运行时有父控件（`Parent`，或者 `ParentWindow`）的 `TTyForm` 就是一个带主题的容器，不再是窗口。

### 怎么放

先设 `Parent`，再 `Show`：

```pascal
procedure TMainForm.OpenCustomers;
var
  Sheet: TTyTabSheet;
begin
  Sheet := PageControl1.AddTabSheet;
  Sheet.Caption := '客户';
  FCustomers := TCustomerForm.Create(Self);
  FCustomers.Parent := Sheet;
  FCustomers.Align := alClient;
  FCustomers.Show;
end;
```

先 `Show` 再设 `Parent` 也能用，但窗体会先作为独立窗口出现一下，再被收进页签（换父控件时 LCL 会销毁窗口再重建），事件也多出几个：`OnShow` 触发两次（作为窗口显示一次，进了页签再显示一次），中间还有一对 `OnActivate` / `OnDeactivate`。所以先设 `Parent`。

不要用 `CreateParented(Sheet.Handle)`：那样得到的窗口虽然挂在页签的窗口句柄下，`Parent` 却是 `nil`，LCL 把它当成一个单独的窗体——点进去时它自己被激活，宿主在激活和失活之间来回切换，标题栏跟着闪。只有宿主不是 LCL 控件、手里只有一个窗口句柄时（比如插件放进别的程序的窗口），才用 `ParentWindow`；这时也要在窗口创建之前设，也就是用 `CreateParented`。窗口已经存在后再设 `ParentWindow`，LCL 只是把这个顶层窗口挪到别的窗口下面，`TTyForm` 发现后会马上重建一个子窗口，中间那一下窗口还是顶层的样子。

### 自动处理的事

- **没有窗口外壳。** 没有边框、拖边区、阴影和圆角，窗口大小就是它的 `Bounds`（`alClient` 时正好是页签的客户区）。宿主边缘的拖边区照常能用：嵌入的窗体盖住宿主边缘时，按下去缩放的是宿主。
- **不能最大化、最小化、卷起。** `WindowState` 始终是 `wsNormal`：嵌入期间赋别的值会被忽略（经 `TForm` 类型的变量赋值时 LCL 会先照做，窗体随即恢复原样，不触发 `OnWindowStateChange`；窗体隐藏着时读回来也是 `wsNormal`）；`.lfm` 里设计成 `wsMaximized` 的窗体，嵌入显示时按 `wsNormal` 显示。最大化着的窗口放进页签时，先回到最大化之前的位置和大小。
- **背景跟主题。** 没设 `Controller` 时用默认控制器，和窗体上的 Ty 控件一样，换肤时一起变；窗体自己的 `Controller` 或 `StyleOverride` 优先。窗体和标题栏的 LCL `Color` 跟着画出来的背景走（主题、自己的 `Controller` 换主题、`StyleOverride` 都算），放在上面的普通 LCL 控件不会露出系统灰。拿下来变回窗口时，这两个颜色恢复成嵌入之前的（嵌入期间你自己设过的除外）。
- **标题栏只是一个标题条**（如果放了 `TTyTitleBar`）：拖不动、顶边不能缩放、双击没有反应，最小化和最大化按钮隐藏。关闭按钮保留，点它就是调用窗体的 `Close`：`OnCloseQuery` → `OnClose`（默认 `caHide`）→ 窗体在页签里隐藏。不要关闭按钮，就从 `BorderIcons` 去掉 `biSystemMenu`，或者把标题栏的 `ShowClose` 设成 `False`。右键标题栏的窗口菜单只剩「关闭」；Alt+Space 归宿主窗口。
- **高 DPI。** 跟着宿主一起缩放，标题栏高度按宿主的 PPI。
- **拿下来又是窗口。** `Parent := nil` 之后，它恢复成普通的顶层窗口：边框、拖边区、阴影、标题栏上的三个按钮都回来，和一开始就作为窗口创建的一样（可见的窗体立刻生效，隐藏的在下次 `Show` 时）。再放回页签，又变回容器。
- **设计器不受影响。** 设计器里的窗体（不管设计器怎么承载它）不算嵌入，和以前一样。

### 事件什么时候触发

| 时机 | 嵌入窗体 | 宿主 |
|------|----------|------|
| `Create`，放上页签，`Show`（宿主还没显示） | `OnCreate`；`OnShow` 要等宿主显示 | — |
| 宿主显示 | `OnShow`，然后 `OnResize` | `OnShow`、`OnActivate` |
| 切换页签（切走、切回） | 无 | 无（PageControl 的 `OnChange`） |
| 点进嵌入窗体里的控件 | 无 | 无 |
| 激活另一个顶层窗口，再切回来 | 无 | `OnDeactivate`、`OnActivate` |
| `Close`（或点它标题栏的关闭按钮） | `OnCloseQuery`、`OnClose`（`caHide`）、`OnHide`；窗体隐藏，仍在页签上 | — |
| `Visible := False` / `True` | `OnHide` / `OnShow` | — |
| `Free` | `OnHide`、`OnDestroy` | — |
| 页签被释放 | 无。窗体离开页签、窗口销毁，对象还在，到它的 `Owner` 释放时才 `OnDestroy` | — |
| 宿主被释放（宿主是 `Owner`） | `OnDestroy`，在宿主的 `OnDestroy` 之后 | `OnDestroy` |

两点和 Delphi 不一样，都是 LCL 的规矩：

- **嵌入的窗体不会收到 `OnActivate` / `OnDeactivate`。** 激活是顶层窗口的事，嵌入的窗体不是窗口；焦点在它里面时，激活的是宿主。
- **切换页签不触发 `OnShow` / `OnHide`。** 窗体的 `Visible` 没有变，它只是随页签一起不显示。要在用户切到这个模块时做事（刷新数据、设焦点），用宿主 PageControl 的 `OnChange`，看 `ActivePage` 是哪一页。

### 回车和 Esc 归宿主

在嵌入窗体里按回车，按下的是**宿主**的默认按钮（`Default = True`），嵌入窗体里设了 `Default` 的按钮不起作用；Esc 和 `Cancel` 按钮也一样。LCL 找默认按钮时从获得焦点的控件往上找到最外层的窗体，也就是宿主。

嵌入窗体要有自己的默认按钮，就给它开 `KeyPreview`，在它的 `OnKeyDown` 里自己处理回车，再把 `Key` 设成 0——嵌入窗体比宿主先看到这个键：

```pascal
procedure TCustomerForm.FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if (Key = VK_RETURN) and (Shift = []) then
  begin
    BtnSave.Click;
    Key := 0;   // 宿主的默认按钮就不会再收到
  end;
end;
```

### 什么时候用 `TTyFrame` 更合适

- 只是一块要复用的界面，用不到窗体的 `OnCreate` / `OnShow` / `OnClose`，也不会单独作为窗口打开：用 [`TTyFrame`](frame.md)。frame 能在设计器里直接放到窗体上，所见即所得；嵌入的窗体只能在运行时放上去。
- frame 默认透出宿主的背景，宿主是渐变时也看不出接缝；嵌入的窗体画的是自己的 `TyForm` 背景。
- 已有的窗体（比如从 Delphi 迁过来的模块窗体），要用它自己的生命周期事件，或者有时还要单独弹出来：用嵌入的 `TTyForm`。

## 10. 未来条带（bands）与 ribbon —— 仅锁定命名/设计

`TTyForm` 的条带模型为**纯增量式（additive）**地添加菜单栏 / ribbon / 工具栏预留了清晰的接缝：

1. **内容区就是窗体本身**——条带下面剩下的区域。
2. **条带就是窗体上停靠在顶部的 `alTop` 普通控件**，按自上而下的顺序创建，每个条带先占据自己的条带区，剩余区域留给内容。**标题栏是条带 0**；ribbon 只是其下方"又一条条带"。条带的创建/对齐顺序是**承重（load-bearing）**的。
3. **预留主题 typeKey** `TyRibbon`、`TyRibbonTab`、`TyRibbonGroup`——**这是命名决策，请勿把这三个名字用于其它任何用途**。

未来的 `TTyRibbon` 将是一个与窗框无关（chrome-agnostic）的、基于 `TTyCustomTabStrip` 的 `alTop` 控件，通过 `AdjustClientRect` 预留自身的主体区，docked 在内容面板之上、标题栏之下——**不**焊死在标题栏里。它在原生有边框的 `TForm` 上也能工作。

> **增量保证：** 添加条带是未来的纯增量步骤——届时会扩展 `TTyForm` 以**注册条带**，使其堆叠在内容面板之上，并被排除在内容区 reparent 之外。本节记录这一意图，使后续 ribbon 工作保持纯增量、不需返工。

## 11. 注意事项

1. **唯一自绘窗框路径：** 自绘窗框只通过继承 `TTyForm` 获得；普通 `TForm` 是原生（无窗框）路径。不存在"把窗框挂到既有 `TForm` 上"的控制器（旧 `TTyFormChrome` 已移除）。
2. **控件直接放在窗体上：** 图形控件（`TTyLabel` / `TTyShape` 等）也一样。3.x 带 `Surface` 的窗体见「从 3.x 过来」。
3. **标题文本独立：** `TitleBar.Caption` 与窗体 `Caption` 是独立属性；修改窗体 `Caption` 不会自动更新标题栏，需手动 `TitleBar.Caption := Caption`。
4. **背景来自主题：** 用 `ApplyChromeTheme` 让窗体背景取自 `TyForm` 令牌，不要在代码里写死颜色。
5. **缩放最小尺寸：** 边缘缩放硬编码最小宽度 80px、高度 60px（在引擎中），不可经属性配置。
6. **设计期标题栏皮肤未换肤：** 见第 6 节——这是 tyControls 全库一致的设计期行为，不是缺陷。
7. **最大化避让任务栏：** 引擎 `ToggleMaximize` 使用当前显示器工作区（`Screen.MonitorFromWindow(...).WorkareaRect`），最大化窗口自然避让任务栏。
8. **原生窗口行为：** Windows Aero Snap（贴边平铺 + 拖到顶端最大化）**已实现**——标题栏拖拽交给系统的原生标题栏移动循环，窗口样式也换成 shell 认可的普通顶层窗口样式；系统自己发起的最大化（Aero Snap / Win+↑ / 任务栏菜单）会被窗框采纳，最大化后仍可拖动（拖动即还原并继续跟随鼠标）。Vista/Win7 与固定尺寸（`Resizable := False`）窗口不参与。Windows DWM 原生投影阴影与圆角**已实现**（见第 8 节「窗口圆角与原生投影阴影」）。
9. **设计期 `WindowState = wsMaximized` 走引擎最大化：** `.lfm` 里（或显示前代码里）设的 `wsMaximized`，首次显示时由窗框交给引擎的工作区最大化——和标题栏最大化按钮同一条路：避让任务栏、记住还原矩形、按钮变还原、圆角变方角。widgetset 显示窗口的那一刻，`WindowState` 暂时是 `wsNormal`——不然它会对一个无边框 `WS_POPUP` 窗口发 `SW_SHOWMAXIMIZED`：Windows 上铺满整个显示器、连任务栏一起盖住，GTK/Qt 的窗口管理器则直接忽略。窗口显示出来后 `WindowState` 回到 `wsMaximized`，不触发 `OnWindowStateChange`（它一直是最大化的）。`Resizable = False` 的窗口照旧不最大化（与按钮规则一致），只复位成 `wsNormal`；设计器里不动这个值。
10. **最大化手势跟着按钮走：** 双击标题栏、Windows 的贴顶 / Win+↑（`WS_MAXIMIZEBOX`）能不能最大化，判据和最大化按钮在不在是同一个（`CanMaximize`）：`Resizable`，且 `BorderIcons` 含 `biMaximize`，且标题栏 `ShowMaximize`。三者任一为否，按钮消失，手势也一并关闭，与原生窗口去掉最大化框的语义一致；已经最大化的窗口仍可还原，不会卡死。
11. **`WindowState` 如实反映最大化：** 不管是系统最大化的（贴顶、Win+↑），还是窗框自己最大化的（按钮、双击标题栏、首次显示时的 `wsMaximized`），`WindowState` 都是 `wsMaximized`，变化时触发 `OnWindowStateChange`，和 LCL 一样。代码里设 `WindowState := wsNormal` 会还原窗框的最大化，回到最大化之前的位置和大小；最小化着的窗口先恢复显示再还原。

## 12. 相关文档

- [titlebar.md](titlebar.md) —— `TTyTitleBar` 标题栏子组件（可定制内容区、`AdjustClientRect`、`ButtonWidth`、右到左镜像）。
- [../rtl.md](../rtl.md) —— 全库双向文本与右到左布局的真实状态。
- [captionbutton.md](captionbutton.md) —— `TTyCaptionButton` 标题栏系统按钮。
- [formchrome.md](formchrome.md) —— 旧 `TTyFormChrome` → `TTyForm` 迁移说明。
- [../events.md](../events.md) —— 全库事件契约；`TTyForm` 使用标准 `TForm` 生命周期事件。
- [../recipes-traffic-lights.md](../recipes-traffic-lights.md) —— traffic-light 风格标题栏按钮配方。
