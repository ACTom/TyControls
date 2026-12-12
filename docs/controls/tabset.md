# TTyTabSet

## 1. 概述

`TTyTabSet` 是 TyControls 库中的**纯页签条**控件，继承自 `TTyCustomTabStrip`（SP1 页签头引擎，位于 `tyControls.TabStrip`）。它**只是一条页签标题栏**——渲染 / 悬停 / 溢出滚动 / 关闭 × / 拖拽重排 / 键盘导航全由引擎负责，但它**不承载任何页面容器**（与 `TTyPageControl` 不同）。页签是一个设计期可编辑的集合（`TabItems`，4.0 起），`Tabs` 是它们标题的 `TStrings` 视图；"选中态"由 `TabIndex` + `OnChange` 表达。典型用途：需要一排可切换标签、但内容切换由业务代码自行处理的场景（如自定义视图切换器、筛选条）。

---

## 2. 单元与 typeKey

| 项目 | 值 |
|------|-----|
| 单元 | `tyControls.TabSet` |
| `GetStyleTypeKey` 返回值 | `'TyTabSet'`（自己的键） |
| 基类 | `TTyCustomTabSet` → `TTyCustomTabStrip`（`tyControls.TabStrip`，继承自 `TTyCustomControl`） |
| 默认尺寸 | 240 × 32（逻辑像素，`Create` 中设置） |

| typeKey | 画什么 |
|---|---|
| `TyTabSet` | 外框键。**但本控件是"纯标题条"，只用到它的 `border-color` + `border-width`**——那条页签下方的基线。见下方说明 |
| `TyTab` | 每个页签头：`:normal` / `:hover` / `:active`（选中）。溢出时的左右滚动箭头也取 `TyTab:normal` 的文字色 |
| `TyTab.preview` | 预览页签（状态里 `Preview = True`）的页签头；内置主题不写这条规则，斜体来自令牌 `--tab-preview-font-style` |
| `TyTabClose` | 关闭 × 悬停时垫在字形下的底片（底色、圆角；图钉上也有）。关闭按钮的其余样式用 `--tab-close-*` 令牌，见 §5「关闭按钮」 |
| `TyTabButton` | 页签条末端的「新建页签」「全部页签」两个按钮：平时只画符号（`color`），`:hover` 垫一块底片，`:active` 是按下时。见 §6「新建页签和全部页签按钮」 |
| `TyTabSelection` | 多选（`MultiSelect`）时，当前页签以外被选中的页签上再叠一层（默认 `--selection`）。见 §6「多选」 |

> **它此前借的 `'TyTabControl'` 是一个不对应任何控件的名字。** 全库只有三个页签族键声明：
> `TyPageControl`（`TTyPageControl`）、`TyTabSheet`（`TTyTabSheet`）、以及本控件——库里根本没有
> `TTyTabControl` 这个类。也就是说，皮肤作者最自然会去写的 `TyTabSet` 从前解析不到任何东西，
> 而真正生效的键叫着一个不存在的控件的名。现在两者归一。
> 内建主题把 `TyTabControl, TyTabSet` 写在同一条规则里，解析值一个没变。

> **纯标题条只吃 `border-color` / `border-width`。** 因为 `HasPageBody = False`，
> 引擎会**跳过 `DrawFrame`**，只用外框的边框色与边框宽在页签条底部铺一条基线轨。
> 所以写在 `TyTabSet` 上的 `background` / `border-radius` / `shadow` / `outline` **不会被画出来**
> （图片主题下的 `glass` 是例外，它参与内容区的玻璃底）。
> 想做 Material 那种"2px 强调色下划线"，现在改 `TyTabSet { border-width; border-color }` 即可，
> 不必再去加粗 `TyTabControl` 从而连页面容器的外框一起改。
>
> 那条基线轨目前还**没有**自己的键：`TyTabSetRail` 属于**有意推迟**的子部件键，现在**并不存在**，
> 写进皮肤不会被解析。
>
> `TyTab` / `TyTabClose` 与 `TTyPageControl` **共享**（同一个页签头引擎画的就是同一种页签头），
> 这是刻意的：改它们会同时改到 PageControl 的页签。

```pascal
uses tyControls.TabSet;
```

---

## 3. 属性表

### 自有 published 属性

`TTyTabSet` 在**本类**上新增 `Tabs` / `TabIndex` 两个 published 属性，并把引擎里 `public` 的 `TabPosition` / `MultiLine` / `RaggedRight` 在这里 published（它们不在基类 published，是为了不让 `TTyRibbon` 的对象检查器出现一堆它的 chrome 跟不上的开关）。`RowCount` 是只读的，只能 public，列在这里方便对照：

| 属性 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `TabItems` | `TTyTabItems` | 空 | 页签集合（4.0 起），在对象检查器里逐个编辑。每项有 `Caption`、`ImageName` / `ImageIndex`、`Hint`、`Width`、`Visible`、`Closable`、`Modified`、`Preview`、`Pinned`、`Tag`、`Control`，代码里还有 `Data`、`Selected`。使用逐项设置时，窗体文件会保存此集合。见 §6「页签集合」。 |
| `Tabs` | `TStrings` | `[]`（空列表） | 页签标题的视图：增删改、移动一个字符串，就是增删改、移动对应的那一项，`Objects[I]` 就是 `TabItems[I].Data`。在 `BeginUpdate` / `EndUpdate` 之间，页签立即可用，列表编辑引发的布局刷新和切换通知在结束时合并。`Assign` 和 `Text` 会保留匹配的项及其设置。只有标题的页签仍以 `Tabs.Strings` 存入窗体。选中留在**原来那个页签**上：插入、删除、移动都按项认；在一次 `Assign` 里按标题认，标题对不上的新项若所在位置上的旧项也已不在了，就当作改了名。选中的页签被删掉（或被关闭按钮关掉），就选它位置上的那一个（没有就选最后一个），并触发 `OnChange`。 |
| `TabIndex` | `Integer` | `-1` | 当前选中页签索引；`-1` 表示无选中。写入等价于调用 `SetTabIndex`（夹紧、触发 `OnChanging` 否决钩子、`DoSelectTab`、`OnChange`）。声明了 `default -1`。 |
| `TabPosition` | `TTabPosition` | `tpTop` | 标签条贴哪条边。在标签头引擎上是 `public`，在 `TTyTabSet` 与 `TTyPageControl` 上才 published（`TTyRibbon` 是同一引擎的第三个子类，它的 File 页签与 KeyTip 角标钉死在顶边）。`tpLeft` 的纯页签条正是"侧边栏"那个形态，也是本属性在这个控件上最主要的用途。**侧边标签不旋转文字**，条带宽度取最宽的标题——完整规则与和 LCL 的分歧见 [`pagecontrol.md` §6](pagecontrol.md)。 |
| `MultiLine` | `Boolean` | `False` | 页签放不下时**折行**填满整条带，而不是留溢出箭头横向滚动。打开后**溢出箭头一定消失**、滚动偏移归零——两者互斥。条带厚度变成 `RowCount ×` 一行（`AutoSize` 时控件要的就是这么高；`tpLeft` / `tpRight` 时要的是条带的宽度）。纯页签条是最适合折行的形态：它没有页面体来跟它抢空间，多出来的行只花掉控件自己的高度。published 的位置与 `TabPosition` 同理。完整规则见 [`pagecontrol.md` §6](pagecontrol.md)。 |
| `RaggedRight` | `Boolean` | `False` | `MultiLine` 打开时，每行是否保持自然宽度、行尾留白。**默认 `False` = 拉伸铺满整行**（LCL 的极性：`TCS_RAGGEDRIGHT` 是属性为 `True` 时才设的样式位）。余数逐像素发到行内各页签上，所以行尾正好落在条带边缘。 |
| `RowCount` | `Integer` | — | **只读**（public，不 published）。折出来的行数：无页签 0，`MultiLine` 关着恒 1。行数是布局的结果不是输入。 |
| `TabWordWrap` | `Boolean` | `False` | 标题放不下时折成几行，条带随之变高；见 §6「页签宽度和标题换行」。和 `MultiLine` 不是一回事：`MultiLine` 是把**页签**排成几行。引擎上是 protected（`TTyRibbon` 的 chrome 只有一行高），在这里公开。4.0 起。 |
| `MultiSelect` | `Boolean` | `False` | Ctrl+单击可以选中多个页签；配套的 `Selected[]`、`SelCount`、`ClearSelection`、`SelectAll`（public）和 `OnSelectionChange`。见 §6「多选」。4.0 起。 |
| `BackgroundHitTestTransparent` | `Boolean` | `True` | 放在 `TTyTitleBar` 里时，页签条的空白处按下就是按在标题栏上：拖得动窗口，双击最大化。不在标题栏里时没有作用。见 §6「放进标题栏」。4.0 起。 |

> **不提供 `ScrollOpposite`**，而且是刻意的：它只在"选中的那一行会被重排到贴着页面体"这个 comctl32 行为存在时才有意义，而本库不做那个重排——它会把选中从渲染状态变成布局输入，并在拖拽重排的过程中把页签从指针底下挪走。理由与代价见 [`pagecontrol.md` §6](pagecontrol.md)。

### 来自 `TTyCustomTabStrip` 的成员

以下成员声明在引擎基类 `TTyCustomTabStrip`，由 `TTyTabSet` 发布：

| 属性 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `TabHeight` | `Integer` | 不设时跟随主题（经典 `28` / 现代 `38`） | 页签条高度（逻辑像素）。`0` = 完全不要条带；`TyTabHeightAuto`（`-1`，任意负值同义）= 交回主题。完整取值表与和 LCL 的差异见 [`pagecontrol.md` §6](pagecontrol.md)。 |
| `TabsClosable` | `Boolean` | `False` | 为 `True` 时每个页签头右侧渲染关闭 × 字形，点击触发 `OnTabClose`。只让当前页签显示、换颜色或换图标，用 `CloseButton` 属性或 `--tab-close-*` 令牌，见 §5「关闭按钮」。 |
| `CloseButton` | `TTyTabCloseButton` | 全部跟随主题 | 关闭按钮显示在哪些页签上，以及它的颜色、圆角和大小，在对象检查器里展开来改。读写的是本控件 `StyleOverride` 里的 `--tab-close-*` 令牌，自己不存值。见 §5「关闭按钮」。4.0 起。 |
| `MiddleClickClose` | `Boolean` | `True` | 鼠标中键点页签即关闭它，走的是关闭 × 的同一条路（`OnTabClose` 照样可以否决）。只在 `TabsClosable = True` 时生效，固定（Pinned）的页签不会被中键关掉。见 §6。 |
| `Images` | `TCustomImageList` | `nil` | 页签图标来源，按各项的 `ImageName` / `ImageIndex` 取（4.0 起；以前没有逐项对象，图标只能由 `OnGetImageIndex` 给）。`OnGetImageIndex` 仍然最后说了算。类型与 `FreeNotification` 语义见 [`pagecontrol.md` §3](pagecontrol.md)。 |
| `ImagesWidth` | `Integer` | `0` | 图标边长（逻辑像素），`0` = 跟随 `--tab-icon-size`。 |
| `OnGetImageIndex` | 事件 | `nil` | `procedure(Sender; AIndex; var AImageIndex)`；`-1` = 无图标。 |
| `TabWidth` | `Integer` | `-1` | 每个页签都这么宽（逻辑像素，含关闭槽位和图标）；`0` = 按标题自己的宽度。是本控件 `StyleOverride` 里 `--tab-width` 的视图，`-1` 表示没写、跟随主题。见 §6「页签宽度和标题换行」。4.0 起。 |
| `TabMinWidth` | `Integer` | `-1` | 按标题算宽度的页签最窄多宽；`0` = 不设下限。`--tab-min-width` 的视图，主题默认 `48px`。4.0 起。 |
| `TabMaxWidth` | `Integer` | `-1` | 按标题算宽度的页签最宽多宽，长标题以省略号结尾（或折行）；`0` = 不设上限。`--tab-max-width` 的视图。4.0 起。 |
| `ShowAddTabButton` | `Boolean` | `False` | 页签条末端显示「+」按钮，点一下新建页签（`NewTab`，`OnInitTab` 给它起名）。见 §6「新建页签和全部页签按钮」。4.0 起。 |
| `ShowTabsMenuButton` | `Boolean` | `False` | 页签条末端显示下拉按钮，弹出菜单列出所有页签，选一个就切过去。4.0 起。 |
| `TabStop` | `Boolean` | `True` | 参与键盘 Tab 焦点循环（`Create` 中设 `True`）。 |
| `Align` | `TAlign` | — | 父容器内的停靠方式。 |
| `Anchors` | `TAnchors` | — | 锚点布局。 |

> `AnimationsEnabled`（`Boolean`，默认 `True`）在基类声明为 **`public` 而非 `published`**——可在运行时读写，但**不写入 `.lfm`/`.dfm`**。作用：切换页签时是否对新激活页签头做背景交叉淡入；无窗口句柄时直接吸附到终态（保证无头像素测试稳定）。

### 继承的通用成员

`TTyCustomTabStrip` 继承自 `TTyCustomControl`：

| 属性 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `StyleClass` | `string` | `''` | CSS 类名，对应 `.tycss` 选择器的 `.classname` 部分 |
| `Controller` | `TTyCustomStyleController` | `nil`（使用全局 `TyDefaultController`） | 指定使用哪个样式控制器 |

### 状态跟踪字段（protected，不 published）

引擎在基类维护交互状态，`TTyTabSet` 渲染时读取：

| 字段 | 类型 | 说明 |
|------|------|------|
| `FTabIndex` | `Integer` | 当前选中索引（`Tabs` 中命中的页签渲染为 `TyTab:active`） |
| `FHoverTab` | `Integer` | 鼠标悬停的页签索引（`-1`=无），触发该页签的 `TyTab:hover` |
| `FHoverClose` | `Integer` | 关闭 × 被悬停的页签索引（`-1`=无），只读暴露为 `TyTabHoverClose` |
| `FTabsClosable` | `Boolean` | `TabsClosable` 的后备字段 |
| `FDragTab` / `FDragging` / `FDragOrigin` | `Integer` / `Boolean` / `Integer` | 拖拽重排手势状态 |
| `FHeaderScroll` / `FShowScrollAffordance` | `Integer` / `Boolean` | 页签溢出时的横向滚动偏移与左右箭头显隐 |

---

## 4. 事件

`TTyTabSet` 自己只加了 `OnSelectionChange`；其余专有事件声明在引擎基类 `TTyCustomTabStrip`，由 `TTyTabSet` 发布：

| 事件 | 类型 | 触发时机 |
|------|------|----------|
| `OnChange` | `TNotifyEvent` | `TabIndex` 实际改变（选中另一页签）后触发；被 `OnChanging` 否决或设为当前值不触发。 |
| `OnChanging` | `TTyTabChangingEvent` | 切换**之前**；签名 `(Sender; ANewIndex: Integer; var AllowChange: Boolean)`，把 `AllowChange := False` 即可**否决**切换（不改 `TabIndex`、不触发 `OnChange`、无淡入）。`csLoading` 流式加载期间**不**触发。 |
| `OnTabClose` | `TTyTabCloseEvent` | 点击页签头关闭 × 时触发；签名 `(Sender; AIndex: Integer; var AllowClose: Boolean)`，进入时 `AllowClose = True`。放行则控件自动从 `Tabs` 移除该页签并修正 `TabIndex`；置 `False` 否决关闭。 |
| `OnReorder` | `TTyTabReorderEvent` | 一次拖拽重排手势提交后触发一次；签名 `(Sender; AFromIndex, AToIndex: Integer)` 报告净移动。纯点击不触发。 |
| `OnGetTabState` | `TTyTabGetStateEvent` | 逐个页签提供状态；签名 `(Sender; AIndex: Integer; var AState: TTyTabState)`。控件每次量尺寸、绘制、命中测试都会来问，不保存答案，所以处理器必须便宜、不能有副作用。见 §6「逐页签状态」。 |
| `OnTabPinClick` | `TTyTabPinClickEvent` | 点了固定页签上的图钉；签名 `(Sender; AIndex: Integer)`。控件自己什么都不做（不关闭、不切换），要不要取消固定由宿主决定。 |
| `OnDrawTab` | `TTyTabStripDrawTabEvent` | 自绘整个页签；签名 `(Sender; ACanvas: TCanvas; AIndex: Integer; ARect: TRect; AState: TTyTabDrawState)`。见 §6「自绘页签」。4.0 起。 |
| `OnDrawTabContent` | `TTyTabStripDrawTabContentEvent` | 只自绘页签里面的内容，底色和关闭槽位还是控件画；多一个 `var DefaultDraw: Boolean`，留 `True` 控件会接着画图标和标题。4.0 起。 |
| `OnInitTab` | `TTyTabInitEvent` | 「+」按钮（或 `NewTab`、Ctrl+T）刚加了一个页签；签名 `(Sender; AIndex: Integer)`，在这里给它起名。随后它成为当前页签。4.0 起。 |
| `OnSelectionChange` | `TSelectionChangeEvent` | 多选的选中集合变了（当前页签以外的那些）；签名 `(Sender; User: Boolean)`，用户点出来的是 `True`，代码改的是 `False`。只换当前页签走的是 `OnChange`。LCL 列表框的同名事件。4.0 起。 |

> 除上表外，`TTyTabSet` 还暴露**基线事件集**（Tier A 鼠标 / 通用事件 + Tier B 键盘 / 焦点事件，因其为可聚焦的 `TTyCustomControl`）。完整清单见 [../events.md](../events.md)。

---

## 5. 状态与主题

### 支持的伪类状态

外框（`TyTabSet`）与页签头（`TyTab`）使用不同的状态：

| 选择器 | 伪类 | 触发条件 |
|--------|------|----------|
| `TyTabSet` | `:hover` | 鼠标悬停控件 |
| `TyTabSet` | `:focus` | 获得键盘焦点 |
| `TyTabSet` | `:disabled` | `Enabled = False` |
| `TyTab` | `:hover` | 鼠标悬停在该页签头（`FHoverTab`） |
| `TyTab` | `:active` | 该页签为当前选中项（`I = FTabIndex`） |

> 外框那三个伪类里，只有会改到 `border-color` / `border-width` 的部分对本控件可见（见上一节）。

> **`TyTab:active` = 选中态：** 引擎渲染时把 `I = FTabIndex` 的页签头解析为 `[tysActive]`，因此"选中"用 `:active` 表达；悬停但未选中的页签用 `:hover`，其余用 `:normal`。切换页签时新激活头的背景从 inactive 交叉淡入到 active（约 120ms，`AnimationsEnabled` 控制，无句柄时吸附）。

### light.tycss 内置规则摘要

外框（`TyTabSet` 与 `TyTabControl` 目前共写一条规则，值完全相同）：

```css
TyTabControl, TyTabSet {
  background: var(--surface);          /* 本控件不画 —— 无页面容器 */
  color: var(--on-surface);
  border-color: var(--border);         /* ← 基线轨的颜色 */
  border-width: var(--input-border-width);  /* ← 基线轨的粗细 */
  border-radius: var(--radius);        /* 本控件不画 */
}
TyTabControl:hover, TyTabSet:hover    { border-color: var(--input-border-hover); }
TyTabControl:focus, TyTabSet:focus    { border-color: var(--accent); outline: 2px var(--focus-ring); }
TyTabControl:disabled, TyTabSet:disabled { opacity: var(--disabled-opacity); }
```

页签头与关闭片：

```css
TyTab {
  background: var(--surface-tab-rest);
  color: var(--on-surface);
  padding: 4px;
  border-radius: var(--radius) var(--radius) 0 0;  /* 顶部圆角 */
}
TyTab:hover  { background: var(--surface-tab-hover); }
TyTab:active { background: var(--surface); color: var(--accent); }  /* 选中：白底 + accent 文字 */
/* TyTabClose：关闭 × 悬停时的令牌驱动底片（--overlay-hover 填充 + --radius 圆角） */
```

### 关闭按钮

`TabsClosable = True` 时，默认每个页签都有关闭按钮：一个 ×，颜色跟页签文字，指针移上去时垫一块 `TyTabClose` 底片。下面的令牌可以改这些。写在主题的 `:root` 里，对所有页签条、`TTyPageControl` 和 `TTyRibbon` 的页签生效；写在某个控件的 `StyleOverride` 里，只对它生效。

| 令牌 | 取值 | 默认 | 含义 |
|------|------|------|------|
| `--tab-close-show` | `always` / `active` / `hover` | `always` | 哪些可关闭的页签显示按钮。`always`：全部。`active`：只有当前页签。`hover`：当前页签，加上指针所在的页签。 |
| `--tab-close-size` | 长度 | `14px` | 按钮槽位的边长。 |
| `--tab-close-color` | 颜色 | 页签的文字色 | 关闭符号的颜色。 |
| `--tab-close-background` | 颜色 | 没有 | 指针不在按钮上时，垫在符号下面的底片。 |
| `--tab-close-hover-color` | 颜色 | `--tab-close-color` | 指针在按钮上时符号的颜色。 |
| `--tab-close-hover-background` | 颜色 | `TyTabClose` 的 `background` | 指针在按钮上时的底片。设了就只画它；不设就画 `TyTabClose` 的底色，平时有底片的话叠在那上面。 |
| `--tab-close-radius` | 长度 | `TyTabClose` 的 `border-radius` | 底片的圆角。超过槽位边长的一半就是圆形，比如 `999px`。 |
| `--glyph-tab-close` | 图标字体字形 | `--glyph-close`，再没有就是内置的 × | 页签上的关闭符号，写法是 `"字体族名" "\码点"`。 |

按钮不显示时槽位照留：页签的宽度不变，切换页签、移动指针时页签不会左右跳。按钮没显示的位置点下去是选中这个页签，不触发 `OnTabClose`，`TyTabHoverClose` 也不会指向它。

未保存圆点和图钉（见 §6「逐页签状态」）也画在这个槽位里。这些令牌只管关闭符号：按钮被藏起来的未保存页签一直显示圆点；图钉照常显示、照常响应点击，颜色跟页签文字，指针移上去垫的是 `TyTabClose` 的底片；`MiddleClickClose` 的中键关闭不受 `--tab-close-show` 影响。

```pascal
// 只有当前页签显示关闭按钮
Bar.StyleOverride := '--tab-close-show: active;';

// 红色圆形按钮，指针移上去颜色加深
Bar.StyleOverride :=
  '--tab-close-background: #e5484d; --tab-close-color: #ffffff; ' +
  '--tab-close-radius: 999px; --tab-close-hover-background: #c62828;';

// 平时和别的页签条一样，指针移上去才变红
Bar.StyleOverride :=
  '--tab-close-hover-background: #e5484d; --tab-close-hover-color: #ffffff; ' +
  '--tab-close-radius: 999px;';

// 换成 Lucide 的 circle-x 图标。这个字体要程序里用了 Lucide 才注册：
// 窗体上有 TTyLucideImageList 或 TTyLucideIconFont，或者代码里调用过 TyLucideFont
Bar.StyleOverride := '--glyph-tab-close: "lucide" "\e084";';
```

整个应用都这样，就写进主题：

```css
:root {
  --tab-close-show: hover;
  --tab-close-hover-background: #e5484d;
  --tab-close-hover-color: #ffffff;
}
```

3.0.5 以前只有 `--tab-close-size` 和 `TyTabClose` 规则，`--tab-close-size` 只认主题里的值，页签上的关闭符号也不认 `--glyph-close`。

#### 在对象检查器里改：`CloseButton`

4.0 起，不想手写 tycss 的话，在对象检查器里展开 `CloseButton` 就行。`TTyTabSet`、`TTyPageControl`、`TTyRibbon` 都有这个属性。

| 子属性 | 类型 | 表示「跟随主题」的值 | 对应的令牌 |
|--------|------|----------------------|------------|
| `Visibility` | `tcvTheme` / `tcvAlways` / `tcvActive` / `tcvHover` | `tcvTheme` | `--tab-close-show` |
| `Color` | `TColor` | `clDefault` | `--tab-close-color` |
| `Background` | `TColor` | `clDefault` | `--tab-close-background` |
| `HoverColor` | `TColor` | `clDefault` | `--tab-close-hover-color` |
| `HoverBackground` | `TColor` | `clDefault` | `--tab-close-hover-background` |
| `Radius` | `Integer` | `-1` | `--tab-close-radius` |
| `Size` | `Integer` | `-1` | `--tab-close-size` |

这些属性自己不存值，读写的就是本控件 `StyleOverride` 里对应的那条声明：

```pascal
Bar.CloseButton.Visibility := tcvActive;   // StyleOverride 里多了一条 --tab-close-show: active;
Bar.CloseButton.Color := clRed;            // 又多了一条 --tab-close-color: #FF0000;
Bar.CloseButton.Visibility := tcvTheme;    // --tab-close-show 那条删掉了，回到主题的值
```

- 属性和 `StyleOverride` 是同一份数据。在 `StyleOverride` 里手写令牌，属性跟着变；改属性，`StyleOverride` 跟着变。`StyleOverride` 里的其他内容原样不动。
- 窗体文件里只存 `StyleOverride`，不存 `CloseButton`。
- 属性显示的是本控件自己设的值，不是主题的值。主题里写了 `--tab-close-show: active` 而本控件没写，`Visibility` 仍然是 `tcvTheme`。
- `tcvAlways` 会写出 `--tab-close-show: always`。主题只让当前页签显示按钮、而这个控件要全部显示时用它。
- `TColor` 不带透明度。手写的半透明色（`#FF000080`）或 `var(--accent)` 照常生效，属性里看到的是它的不透明色；在属性里换成别的颜色，写进去的就是不透明的 `#RRGGBB`。
- `clNone` 写成 `transparent`，也就是不画。`clHighlight` 这类系统颜色，按设置那一刻的实际颜色写入。
- `Radius` 的 `0` 是直角。`Size` 的 `0` 和负数一样，表示跟随主题。
- 换图标（`--glyph-tab-close`）没有对应的属性，仍然写在 `StyleOverride` 里。

**渲染细节：** 控件顶部为高 `TabHeight` 的页签条，其下**只画一条基线**（用 `TyTabSet` 的 `border-color` / `border-width`，落在页签条底部上叠 1px 处），**不画内容区外框** —— 本控件不承载页面，画框只会在页签下方留一个空盒子（`Height > TabHeight` 时尤其明显）。托管页面的 `TTyPageControl` 仍然画完整外框，两者由基类 `HasPageBody` 区分。因此把 `Height` 设成等于 `TabHeight` 最干净：页签条就是控件本身，下方内容由宿主自己摆放。页签头宽度 = 文本宽度 + `2×padding`，最小 `TyTabMinWidth`；可关闭时右侧预留关闭 × 槽位。页签总宽超过控件宽度时，两端出现左右箭头（`tgArrowLeft`/`tgArrowRight`），支持点击箭头、滚轮、`ScrollTabIntoView` 横向滚动。关闭 × 默认用 `tgClose` 字形以 `TextColor` 绘制，悬停时其下垫一块 `TyTabClose` 令牌片，都可以用上面「关闭按钮」的令牌改。**只有页签头背景参与淡入动画**，文本 / 字形 / 几何不受影响。

---

## 6. 代码示例

```pascal
uses
  tyControls.Controller, tyControls.TabSet;

// 加载主题
TyDefaultController.LoadTheme('themes/light.tycss');

var Bar: TTyTabSet;
Bar := TTyTabSet.Create(Self);
Bar.Parent := Self;
Bar.SetBounds(20, 56, 480, 34);
Bar.TabHeight := 32;

// Tabs：TStrings，逐条添加标题
Bar.Tabs.Add('概览');
Bar.Tabs.Add('详情');
Bar.Tabs.Add('通知(锁定)');
Bar.Tabs.Add('设置');

Bar.TabIndex := 0;          // 初始选中第一个页签
Bar.TabsClosable := True;   // 页签头显示关闭 ×

Bar.OnChange   := @TabChanged;
Bar.OnChanging := @TabChanging;   // 切换前否决钩子
Bar.OnTabClose := @TabClosing;    // 关闭否决钩子
Bar.OnReorder  := @TabReordered;  // 拖拽重排提交

// 切换回调：读取当前页签
procedure TMainForm.TabChanged(Sender: TObject);
begin
  ShowMessage(Format('当前页签：%s（TabIndex=%d）',
    [Bar.TabCaption(Bar.TabIndex), Bar.TabIndex]));
end;

// 否决切换到第 3 页
procedure TMainForm.TabChanging(Sender: TObject; ANewIndex: Integer;
  var AllowChange: Boolean);
begin
  if ANewIndex = 2 then AllowChange := False;
end;
```

`TabCaption(AIndex)`（基类 public 方法）安全返回指定索引的标题，越界返回 `''`。

### 页签集合

4.0 起，页签是 `TabItems` 集合里的项（`TTyTabItem`），在对象检查器里展开 `TabItems` 就能逐个编辑，每个页签自己的设置都存进窗体文件，不再只能靠 `OnGetTabState` 在代码里给。

| 项的属性 | 含义 |
|------|------|
| `Caption` | 标题 |
| `ImageName` / `ImageIndex` | 图标，按名字在控件的 `Images` 里找（库里统一的图标规则） |
| `Hint` | 指针停在这个页签上时的提示（要 `ShowHint`） |
| `Width` | 这个页签的宽度（逻辑像素），`0` 照控件的规则 |
| `Visible` | 是否显示；隐藏当前页签时选中挪到最近的可见页签。设计期全部显示 |
| `Closable` | `TabsClosable` 打开时，这个页签有没有关闭按钮 |
| `Modified` / `Preview` / `Pinned` | 未保存圆点、预览样子、图钉（见下一节） |
| `Tag` | 整数，随你用 |
| `Control` | 和这个页签关联的控件，只是一个引用（`TTabView` 的 `Control`）；控件释放时自动清空。切页签时显示哪个控件仍由你在 `OnChange` 里决定 |
| `Data`（代码） | 随你用的指针，就是 `Tabs.Objects[I]` |
| `Selected`（代码） | 是否在多选的选中集合里 |

`Tabs` 还在，是这些项标题的视图，原来的代码照常工作：`Tabs.Add`、`Tabs[I] := …`、`Tabs.Objects[I]`、`Tabs.Delete`、`Tabs.Move` 都直接作用在项上。`TStringList(Bar.Tabs).OwnsObjects := True` 这种写法也照旧：删掉页签或替换列表时，已经离开列表的对象会被释放。`TStringList(Bar.Tabs).Sort` 按标题给项排序。`Sorted = True` 也会排序，通过 `Tabs.Add` 新增时会按顺序插入。如果从 `TabItems` 直接改标题或调整顺序，可调用 `Sort` 恢复排序；`IndexOf` 仍能找到当前标题。

只设置标题的窗体继续读写 `Tabs.Strings`，3.0 可以打开。任一页签使用非默认的图标、提示、宽度、可见性等设置时，窗体会改写为 `TabItems`，需用 4.0 或更高版本打开。

`OnGetTabState` 仍然最后说了算：处理器给的值盖过项上设的。

```pascal
var
  it: TTyTabItem;
begin
  it := Bar.TabItems.Add;
  it.Caption := '报表';
  it.ImageName := 'chart';
  it.Hint := '本月的报表';
  it.Width := 120;
  it.Closable := False;
end;
```

### 逐页签状态

未保存、预览、固定、提示在 `TabItems` 的项上就能设（上一节）。随数据变化、或者要给文字颜色的，用 `OnGetTabState` 现问现答，它盖过项上的值：

```pascal
uses tyControls.Types, tyControls.TabStrip, tyControls.TabSet;

Bar.TabsClosable    := True;
Bar.OnGetTabState   := @BarGetTabState;
Bar.OnTabPinClick   := @BarTabPinClick;

procedure TMainForm.BarGetTabState(Sender: TObject; AIndex: Integer; var AState: TTyTabState);
var
  doc: TDocument;
begin
  doc := FDocuments[AIndex];            // 自己的数据，和 Tabs 同序
  AState.Modified := doc.Dirty;         // 关闭 × 的位置画圆点，指针移上来变回 ×
  AState.Preview  := doc.IsPreview;     // 标题斜体（主题的 --tab-preview-font-style）
  AState.Pinned   := doc.Pinned;        // 关闭 × 的位置画图钉
  AState.Hint     := doc.FileName;      // 指针停在这个页签上时的提示（要 ShowHint）
  if doc.ReadOnly then AState.TextColor := TyRGB(160, 110, 0);
end;

procedure TMainForm.BarTabPinClick(Sender: TObject; AIndex: Integer);
begin
  FDocuments[AIndex].Pinned := False;   // 点图钉不会关闭页签，做什么由这里决定
  Bar.InvalidateTabStates;              // 数据变了，叫控件重新来问
end;
```

处理器会被调用得很频繁，只做读取；数据变了调 `InvalidateTabStates`。控件**不会**把固定的页签自己排到前面——顺序是 `Tabs` 的，固定时由程序 `Tabs.Move` 到前面；拖拽时固定的那一段不会被拖散。中键点页签关闭它（`MiddleClickClose`，默认开，要 `TabsClosable = True`，固定的页签不关）。完整规则、主题令牌和扩展点见 [`pagecontrol.md` §6「逐页签状态」](pagecontrol.md)。

### 页签宽度和标题换行

默认每个页签和标题一样宽，最窄 `--tab-min-width`（48px）。4.0 起可以改：

| 属性 | 令牌 | 取值 |
|------|------|------|
| `TabWidth` | `--tab-width` | 每个页签都这么宽，关闭槽位和图标算在里面。`0`：和标题一样宽。 |
| `TabMinWidth` | `--tab-min-width` | 按标题算宽度时最窄多宽。`0`：不设下限。 |
| `TabMaxWidth` | `--tab-max-width` | 按标题算宽度时最宽多宽。`0`：不设上限。 |

- 三个属性和 `CloseButton` 一样，自己不存值，读写的是本控件 `StyleOverride` 里的令牌；`-1` 把那条声明删掉，回到主题的值。窗体文件里只存 `StyleOverride`。
- 下限比上限还大时下限说了算，和 CSS 一样。
- 某个页签要单独的宽度，设 `TabItems[I].Width`，或在 `OnGetTabState` 里给 `AState.Width`（逻辑像素，`0` 表示照控件的规则）。它比 `TabWidth` 优先，也不受上下限约束：指定了多宽就是多宽。`TTyPageControl` 的页在 `TTyTabSheet.TabWidth` 上设。
- 标题比页签窄时，标题两边仍留出内边距，放不下的部分变成省略号。
- `TabWordWrap = True` 时不用省略号，改成在空格处（中文在字与字之间）折行，整条带跟着变高，高度取行数最多的那个页签。标题里本来就有换行符的，也按它换行。行数只有一行的页签高度不变。`TabHeight = 0`（没有条带）时什么都不变。
- 条带在左右两边（`TabPosition = tpLeft/tpRight`）时，宽度就是条带的宽度；折行的页签自己往下长，别的页签还是一行高。

```pascal
Bar.TabWidth := 120;                 // StyleOverride 里多了一条 --tab-width: 120px
Bar.TabMaxWidth := 160;              // 或者只给长标题设上限
Bar.TabWordWrap := True;             // 放不下就折行，不要省略号
```

### 自绘页签

两个事件，对应 VCL 的两种写法：

- `OnDrawTab`：整个页签都由你画——底色、图标、标题、关闭槽位里的符号。控件已经画好了条带的底，画布裁剪在这个页签（以及两个溢出箭头之间）。想在默认样子上加点东西，先调 `DefaultDrawTab(ACanvas, AIndex, ARect, AState)` 画出默认的页签，再画你的。
- `OnDrawTabContent`：控件先画页签的底色和关闭槽位，你只画里面。`ARect` 是 `TabContentRect`：去掉两侧内边距和关闭槽位的那块。`DefaultDraw` 留 `True`，控件会在你画的东西上面再画图标和标题；设成 `False` 就全由你画。这里的 `ACanvas` 不是控件的画布，而是这一块页签内容的位图，坐标和控件画布一致；画在 `ARect` 外面的部分可能看不到。这样控件接着画的标题和旁边的页签一样清晰。

两个都设了，只用 `OnDrawTab`。`AState` 是 `TTyTabDrawState`（集合）：

| 值 | 含义 |
|----|------|
| `tdsActive` | 当前页签（`TabIndex`） |
| `tdsHot` | 指针在上面 |
| `tdsPressed` | 左键在它上面按下还没松开 |
| `tdsFocused` | 当前页签，而且页签条有键盘焦点 |
| `tdsDisabled` | 页签条不可用 |
| `tdsSelected` | 在选中集合里：当前页签，以及多选时 Ctrl+单击选上的 |

```pascal
// 默认的页签，当前页签下面再加一条红线
procedure TMainForm.BarDrawTab(Sender: TObject; ACanvas: TCanvas; AIndex: Integer;
  ARect: TRect; AState: TTyTabDrawState);
begin
  Bar.DefaultDrawTab(ACanvas, AIndex, ARect, AState);
  if tdsActive in AState then
  begin
    ACanvas.Brush.Color := clRed;
    ACanvas.FillRect(Rect(ARect.Left + 4, ARect.Bottom - 3, ARect.Right - 4, ARect.Bottom));
  end;
end;

// 标题前画一个彩色圆点，标题自己画
procedure TMainForm.BarDrawTabContent(Sender: TObject; ACanvas: TCanvas; AIndex: Integer;
  ARect: TRect; AState: TTyTabDrawState; var DefaultDraw: Boolean);
var
  cy: Integer;
begin
  cy := (ARect.Top + ARect.Bottom) div 2;
  ACanvas.Brush.Color := DotColors[AIndex];
  ACanvas.Ellipse(ARect.Left, cy - 4, ARect.Left + 8, cy + 4);
  ACanvas.Brush.Style := bsClear;
  ACanvas.TextOut(ARect.Left + 14, cy - ACanvas.TextHeight('A') div 2, Bar.Tabs[AIndex]);
  DefaultDraw := False;
end;
```

页签的大小、点击位置都照布局来，自绘不改变它们；需要别的宽度用上一节的宽度属性。

### 新建页签和全部页签按钮

`ShowAddTabButton` 和 `ShowTabsMenuButton` 在页签条末端（从右往左读时在左端，条带在左右两边时在底部）各放一个按钮，「+」靠近页签，下拉按钮在最末端。它们占的那一段从页签可用的长度里扣掉：页签会更早折行（`MultiLine`）或出溢出箭头，箭头停在按钮前面。

- 「+」：松开鼠标时调 `NewTab`：在末尾加一个标题为空的页签，触发 `OnInitTab(Sender, AIndex)`，然后选中它。在 `OnInitTab` 里给它起名。页签条有焦点时按 **Ctrl+T** 也一样（按钮显示着才有效）。
- 下拉按钮：按下就弹出菜单（库自己的主题化弹出菜单，带页签图标），列出所有页签，当前页签打勾，选哪个就切到哪个。页签条有焦点时按 **Alt+↓** 或 **F4** 也能打开。`ShowTabsMenu` 在代码里打开它；`PopulateTabsMenu` 是虚方法，可以往菜单里加自己的项。
- 外观：`TyTabButton` 规则（平时只有符号，`:hover` 有底片，`:active` 是按下时），宽度 `--tab-button-width`（28px），底片边长 `--tab-button-size`（22px），符号可以用 `--glyph-tab-add`、`--glyph-tab-menu` 换成图标字体。
- 提示：开着 `ShowHint`（控件自己的或父控件的）时，指针停在按钮上显示「新建页签」「全部页签」，跟着界面语言翻译。
- 设计期不起作用。

```pascal
Bar.ShowAddTabButton := True;
Bar.ShowTabsMenuButton := True;
Bar.OnInitTab := @BarInitTab;

procedure TMainForm.BarInitTab(Sender: TObject; AIndex: Integer);
begin
  Bar.Tabs[AIndex] := Format('未命名 %d', [AIndex + 1]);
end;
```

### 多选

`MultiSelect = True` 时（VCL `TTabControl.MultiSelect`）：

- **Ctrl+单击**把页签加进选中集合，再点一次拿出来；当前页签不动。
- 普通单击：点的那个成为当前页签，选中集合只剩它。
- 当前可见页签总在选中集合里，Ctrl+单击它没有效果。隐藏的页签不计入 `SelCount`，也不参与 `SelectAll`。
- 选中的页签（当前页签除外）上叠一层 `TyTabSelection`（默认 `--selection`，强调色 30%）。自绘时看 `tdsSelected`。
- 选中跟着页签走：`Tabs` 增删改、拖拽重排、关闭页签都不会让选中跑到别的页签上。
- 代码里用 `Selected[I]`（读写；没开多选时，写 `True` 等于把它设成当前页签）、`SelCount`、`ClearSelection`、`SelectAll`。
- `OnSelectionChange(Sender, User)` 在选中集合变化时触发，`User` 表示是不是用户点出来的。只换当前页签不触发它，那是 `OnChange` 的事。
- 关掉 `MultiSelect` 时选中集合清空，只剩当前页签。

页签控件（`TTyPageControl`）一次只显示一页，没有多选。

### 放进标题栏

页签条放在 `TTyTitleBar` 里（浏览器那种标签行）时，`BackgroundHitTestTransparent`（默认 `True`）让页签条的空白处——不在页签、溢出箭头和末端按钮上的地方——按下就等于按在标题栏上：能拖动窗口，双击最大化（或者执行窗体的 `CaptionAction`），标题栏的 `OnMouseDown`、`OnDblClick` 照常收到。页签条自己收不到这一下：不触发它的 `OnMouseDown`、`OnClick`、`OnDblClick`，也不抢焦点。按在页签、关闭按钮、「+」上的一切照旧。

- 不在标题栏里时这个属性没有作用，所以默认开着对别处的窗体没有影响。中间隔着面板之类的容器也算在标题栏里。
- Windows 上，空白处落在可缩放窗口的顶边时，会显示上下调整光标并调整窗口高度，和直接操作标题栏顶边相同。
- 设成 `False` 就回到以前：空白处是页签条自己的。
- 设计期不起作用。
- Delphi 13.2 `TTabView` 的同名属性。VCL 靠 Windows 的 `HTTRANSPARENT` 实现，这里在代码里把鼠标交给标题栏，所以各个平台都一样。
- 右键菜单没有转交：在空白处右键不会弹出标题栏的窗口菜单。

---

## 7. 注意事项

- **纯页签条，无页面容器：** `TTyTabSet` 只画一条标题栏，**不管理任何子页面**——内容切换须由业务代码在 `OnChange` 中自行完成。需要"页签 + 页面"一体的容器请用 `TTyPageControl`。
- **选中态即 `TabIndex`：** 没有 `ActivePage` 之类概念，"选中"完全由 `TabIndex`（`-1` = 无）表达，读取标题用 `Tabs[i]` 或 `TabCaption(i)`。
- **`Tabs` 赋值用 `Assign`：** 写入 `Tabs` 属性时内部调用 `Assign`；标题还在的项保留（连同设在上面的东西），选中留在原来那个页签上，那个页签没了才选它位置上的那一个。
- **关闭页签的 `OnChange` 语义：** 关闭**选中且非末尾**的页签时，`TabIndex` 数值不变（只是底层标题变了），此时**刻意不触发** `OnChange`，仅重绘；关闭会导致 `TabIndex` 变化的情形才通过 `SetTabIndex` 触发 `OnChange`。
- **选中跟着页签走：** 直接 `Tabs.Delete`、`Tabs.Insert`、`Tabs.Move`、拖拽重排，选中都留在原来那个页签上（按项认）。
- **typeKey 为 `TyTabSet`：** 主题化时写 `TyTabSet` / `TyTab` / `TyTabClose` 选择器。它此前借的 `TyTabControl` 不对应库里任何控件；两个键现在共写一条内建规则，但**要单独调本控件请写 `TyTabSet`**。另注意本控件只吃外框的 `border-color` / `border-width`（见 §5）。
- **DFM 序列化：** `TabIndex` 声明 `default -1`、`TabsClosable` 声明 `default False`，取默认值时不写入 `.lfm`/`.dfm`。`TabHeight` 走的是 `stored`（宿主钉过才写），所以显式设的 `0`（不要条带）也会被写进去并原样还原。
- **Alt+助记符：** 页签标题支持 `&` 助记符——`DialogChar` 在 `Enabled` 时扫描标题的加速键并 `SetTabIndex` 切换到匹配页签。
- **右到左镜像：** `BiDiMode := bdRightToLeft` 时整条标签带镜像，行为与 `TTyPageControl` 完全一致（同一个 `TTyCustomTabStrip` 引擎）：第 0 个页签在**最右**、往左排，关闭 × 在每个页签头的**左**边，两个溢出箭头对调两端并各自转向，向后滚动时标签带往**右**滑，`←/→` 跟着眼睛走而 `Home/End`、`Ctrl+Tab` 不翻。取指针坐标用 `TabRect(i)`；`TyTabHeaderRect(i)` 是阅读序的内容空间矩形，镜像时不是屏幕坐标。细节与那个"名字会骗人"的 `TyTabScrollLeftRect` 见 [pagecontrol.md](pagecontrol.md) §6。
  `TabPosition = tpLeft/tpRight` 时镜像是**换边**而不是倒序：条带整条搬到对面那条边，条带内每行的关闭 × / 图标换端，而上下顺序与 `↑/↓` 不变（横向反射不可能给一条竖着走的行程重新排序）。
