# TTyPageControl

## 1. 概述

`TTyPageControl` 是 TyControls 的主题化多页容器，对标 Lazarus 的 `TPageControl`：顶部一排标签页头，每个页签对应一个 `TTyTabSheet` 页面板；同一时刻只显示当前活动页。它**取代了旧的 `TTyTabControl`**——旧控件是“运行期分页面板”，页由控件自身拥有、随 `Tabs` 集合流式化，导致在 IDE 设计器里无法把控件拖进页里。新模型让页成为**窗体拥有、命名、走标准 `GetChildren` 流式化**的真正设计器容器：在设计器里可以直接往每页拖放控件并随 `.lfm` 持久化。

三个单元各司其职：

| 单元 | 类 | 职责 |
|---|---|---|
| `tyControls.TabStrip` | `TTyCustomTabStrip` | 共享的标签头引擎（布局/悬停/横向滚动/关闭×/拖拽重排/活动页交叉淡入/键盘）。与“页”无关，标签数据靠抽象方法供给 |
| `tyControls.TabSheet` | `TTyTabSheet` | 一个页：主题化背景面板 + published `Caption`（页签文字，不画在页面体上）+ 设计期 `ControlStyle` 标志 |
| `tyControls.PageControl` | `TTyPageControl` | 容器：`TTyTabSheet` 页 + 设计器集成（窗体拥有、`GetChildren` 流式化、`csNoDesignVisible` 切换、组件编辑器） |

## 2. typeKey

| 部件 | typeKey | 说明 |
|---|---|---|
| 页控件外框 | `TyPageControl` | `.tycss` 中控件本体的选择器前缀 |
| 没有可见当前页签时的外框 | `TyPageControl.no-active-tab` | 控件自动给外框加上的类，只在没有可见的当前页签时存在（见下文「焦点画在哪里」） |
| 页面板 | `TyTabSheet` | 每页背景 |
| 页签头 | `TyTab` | 单个标签头（`:active` 为当前页，`:focus` 在控件获得焦点时标记当前页签） |
| 预览页签头 | `TyTab.preview` | 状态里 `Preview = True` 的页签头用这个变体；内置主题没有写这条规则，斜体来自令牌 `--tab-preview-font-style`（见 §6「逐页签状态」） |
| 关闭 × 底片 | `TyTabClose` | `TabsClosable = True` 时悬停底片。按钮的其余样式用 `--tab-close-*` 令牌 |
| 末端按钮 | `TyTabButton` | `ShowAddTabButton` / `ShowTabsMenuButton` 的两个按钮（`:hover`、`:active`）。见 [`tabset.md` §6「新建页签和全部页签按钮」](tabset.md) |

（标签头沿用 `TyTab` / `TyTabClose` 选择器；控件本体用 `TyPageControl`，主题未显式定义时由 seed 派生默认值。）

页签可见时，页面外框贴着页签的两个角是直角，另一侧保留主题的 `border-radius`。切换 `TabPosition` 或从右向左布局时，直角随页签移动。隐藏页签条（`TabHeight = 0`）或所有页签后，四个角都按主题绘制。

### 焦点画在哪里

默认主题把焦点提示画在当前页签头上，页面外框使用普通边框。焦点移入页内的编辑器时，页签上的提示随即消失。焦点回到页签时，提示恢复。自定义主题仍可用 `TyPageControl:focus` 设置获得焦点时的页面外框。

页控件获得焦点时，方向键切换的是页签，所以提示放在按键作用的地方，和系统自带的页签控件一样。外框围着的是整页内容，里面还有别的控件；在外框上画焦点环，看上去像是整页被选中了，而且离按键起作用的页签很远。`TTyTabSet` 没有页面，整个控件就是一条页签条，所以它（和旧键 `TyTabControl`）仍沿用 `:focus { border-color: var(--accent); outline: 2px var(--focus-ring); }`，提示落在页签条自己身上。

有时没有可见的当前页签能显示焦点：`TabHeight = 0`、一页都没有、所有页签都隐藏、没有选中页，或者页签太多、当前页签被滚出了页签条。这时外框会带上 `no-active-tab` 类，内置主题用这条规则在外框上画焦点环：

```css
TyPageControl.no-active-tab:focus { outline: 2px var(--focus-ring); }
```

颜色用的是该主题 `TyTab:focus` 用的那个令牌：大多数主题是 `--focus-ring`，classic 是 `--accent`。只要又出现了可见的当前页签（条带恢复、页签显示出来、滚回来），焦点就只画在页签上。当前页签只露出一部分时也算可见。

自定义主题可以改这条规则，也可以不写；不写就表示这几种情况下不显示焦点。注意：主题只要为 `TyPageControl` 写了任何规则，内置主题里 `TyPageControl` 的规则（包括这一条）就整套不再生效，需要的话要自己写上。

## 3. 属性与方法

### TTyPageControl

| 成员 | 类型 | 说明 |
|---|---|---|
| `ActivePageIndex` | `Integer`（published, 默认 -1） | 当前活动页零基索引；-1 表示无；赋值裁剪越界；真变化才触发 `OnChange`；随 `.lfm` 往返（载入期写入的值在 `Loaded` 应用）。切页时如果焦点在旧页里，它移到新页第一个能接焦点的控件（新页上没有就落在页控件本身），与 LCL 相同；焦点在页签条上或在页控件外面时不动 |
| `ActivePage` | `TTyCustomTabSheet`（published） | 当前活动页（读/写；写入即切到该页）。4.0 起类型是 `TTyCustomTabSheet`：宿主收任何 `TTyCustomTabSheet` 后代的页，交出来的就只能说是它；确知是内置页、要用 `TTyTabSheet` 才有的东西时写 `as TTyTabSheet`。与 `TPageControl` 一致已 published：设计器与 `.lfm` 从此能按**页引用**指定显示哪一页——按索引指定的话，一旦有人重排页签，索引就悄悄指向了另一页。二者指的是同一个选择，`ActivePageIndex` 保留给更方便用索引的代码。写 `nil` 等于 `ActivePageIndex := -1` |
| `Pages[i]` | `TTyCustomTabSheet`（public, 只读 indexed） | 第 i 页；越界返回 `nil`。类型同 `ActivePage`；`AddPage` / `AddTab` / `AddTabSheet` 建的就是 `TTyTabSheet`，仍返回 `TTyTabSheet` |
| `PageCount` | `Integer` | 页数 |
| `AddPage(caption)` / `AddTab(caption)` | `: TTyTabSheet` | 追加一页（`Owner` = 控件的 Owner，即窗体；`Parent` = 控件），返回该页；首次追加自动选中 |
| `AddTabSheet` | `: TTyTabSheet` | LCL 的写法与签名（`TPageControl.AddTabSheet`）：不带 caption 参数，返回新页。这是现有 Delphi / Lazarus 代码里建页最常见的一种写法，也是本类此前唯一不认的一种。caption 留空而不是自动生成 `TabSheet1`——LCL 也留空，凭空造一个标签只会变成宿主还得注意去清掉的文字 |
| `RemovePage(i)` | 方法 | 移除并释放第 i 页，自动修正活动页 |
| `MovePage(from, to)` | 方法 | 把某页（连同它的页签）从一个位置挪到另一个位置。重排原语一直存在，但只是个由页签拖拽驱动的 **protected** 钩子，应用代码根本无从排序页面。两端都会裁剪，越界或原地不动直接忽略。`TTyTabSheet.PageIndex` 的公开入口。活动页跟着页走（与 LCL 的 `ActivePage` 一致）：挪的是活动页，`ActivePageIndex` 跟到它的新位置；活动页还是同一页，所以不触发 `OnChanging` / `OnChange` |
| `IndexOfPageAt(X, Y)` / `IndexOfPageAt(P)` | `: Integer` | 某点落在哪一**页**上，无则 -1。与 `IndexOfTabAt` 问的是不同的问题：那个问页签头，这个问页面体，所以落在页签条上不算页命中，反之亦然。只有活动页有像素，因此最多只有一个索引会应答 |
| `TabHeight` | `Integer`（不设时跟随主题：经典 28 / 现代 38） | 页签头条带逻辑高度（按 PPI 缩放）。`0` = **完全不要条带**（页面铺满控件，由宿主自己驱动切页）；`TyTabHeightAuto`（-1，含任意负值）= 交回主题的 `--control-height`。详见 §注意事项 |
| `TabPosition` | `TTabPosition`（published, 默认 `tpTop`） | 标签条贴在哪条边：`tpTop` / `tpBottom` / `tpLeft` / `tpRight`。LCL 的类型与 LCL 的四个取值，所以移植过来的 `TabPosition := tpBottom` 直接编译、`.lfm` 直接流入。**与 LCL 的一处刻意分歧见 §6「侧边标签不旋转文字」** |
| `MultiLine` | `Boolean`（published, 默认 False） | 标签放不下时**折行**而不是溢出滚动：填满一行就换下一行，条带随之变厚。打开后**溢出箭头一定消失**、滚动偏移归零（两条互斥的路，见 §6「折行」）。LCL 的名字与默认值 |
| `RaggedRight` | `Boolean`（published, 默认 False） | `MultiLine` 打开时，一行内的页签是否保持自然宽度、行尾留白。**默认 False = 拉伸铺满整行**——这是 LCL 的极性（`TCS_RAGGEDRIGHT` 这个样式位是属性为 **True** 时才设的，不设它 comctl32 才拉伸）。`MultiLine` 关着时无效 |
| `RowCount` | `Integer`（public, **只读**） | 折出来的行数：无页签时 0，`MultiLine` 关着时恒 1。行数是布局的**结果**不是输入，所以没有 setter；也正因为没有 setter 才不能 published（`TWriter.WriteProperty` 会跳过无 setter 的属性，对象检查器则报"无法读取"） |
| `TabsClosable` | `Boolean`（默认 False） | 页签头是否显示关闭 × |
| `CloseButton` | `TTyTabCloseButton`（published） | 关闭 × 显示在哪些页签上，以及它的颜色、圆角和大小。读写的是本控件 `StyleOverride` 里的 `--tab-close-*` 令牌，自己不存值。见 [`tabset.md` §5「关闭按钮」](tabset.md)。4.0 起 |
| `MiddleClickClose` | `Boolean`（published, 默认 True） | 鼠标中键点页签即关闭它，与点关闭 × 走同一条路（`OnTabClose` 照样可以否决）。只在 `TabsClosable = True` 时生效；固定的页签不会被中键关掉。见 §6「逐页签状态」 |
| `OnGetTabState` | `procedure(Sender; AIndex; var AState: TTyTabState)` | 逐个页签提供状态：未保存、预览、固定、提示文字、文字颜色。见 §6「逐页签状态」 |
| `OnTabPinClick` | `procedure(Sender; AIndex)` | 点了固定页签上的图钉。控件自己什么都不做，要不要取消固定由宿主决定 |
| `TabState(i)` / `TabSlotMark(i)` / `TabSlotRect(i)` / `InvalidateTabStates` | public 方法 | 读某个页签此刻的状态、它的槽位此刻画的是什么、槽位的矩形；状态变了叫控件重新来问。见 §6「逐页签状态」 |
| `Images` | `TCustomImageList`（published, 默认 nil） | 页签图标的来源，按各页的 `ImageIndex` 取。类型照 LCL 写 `TCustomImageList`：本库的 `TTyVirtualImageList`（和 Lucide 图像列表）是它的后代，按需渲染矢量图；LCL 自己的 `TImageList` 也能赋，按位图画。赋值会注册 `FreeNotification`，列表先被释放时引用自动置 nil。列表自己发出的变化（换图、删图、挪图）同样会重新量页签并重画 |
| `ImagesWidth` | `Integer`（published, 默认 0） | 图标渲染边长（逻辑像素）。`0` = 跟随主题令牌 `--tab-icon-size`（默认 16），密度换挡时图标跟着走；非 0 = 钉死。LCL 的 `ImagesWidth` 是从多分辨率列表里**挑一档**，本库的虚拟列表要多大画多大，所以这里是一个尺寸请求。负值按 0 处理 |
| `OnGetImageIndex` | `procedure(Sender; AIndex; var AImageIndex)` | 图标索引的**最终决定权**。在读过该页自己的 `ImageIndex` **之后**触发，`AImageIndex` 以那个值作**种子**——所以处理器看得见自己在覆盖什么，没有处理器时逐页的值原样生效。与 `TTyTreeView.OnGetImageIndex` 同一条优先级规则（控件级列表 → 逐项覆盖 → 事件最后），不另立第三套 |
| `AnimationsEnabled` | `Boolean`（默认 True） | 切页时活动页签头是否交叉淡入（无窗口句柄时直接定格，保证 headless 测试稳定） |
| `TabWidth` / `TabMinWidth` / `TabMaxWidth` | `Integer`（published, 默认 -1） | 页签固定宽度、按标题算宽度时的下限和上限（逻辑像素）；`0` 表示不固定 / 不设下限 / 不设上限。三者都是本控件 `StyleOverride` 里 `--tab-width` / `--tab-min-width` / `--tab-max-width` 的视图，`-1` = 跟随主题。某一页单独的宽度用 `TTyTabSheet.TabWidth`。规则见 [`tabset.md` §6「页签宽度和标题换行」](tabset.md)。4.0 起 |
| `TabWordWrap` | `Boolean`（published, 默认 False） | 标题放不下时折成几行，条带变高，页面跟着往下挪。4.0 起 |
| `OnDrawTab` / `OnDrawTabContent` | 事件 | 自绘整个页签 / 只自绘页签内容；`DefaultDrawTab`、`TabContentRect`、`TabDrawState` 是配套的 public 方法。见 [`tabset.md` §6「自绘页签」](tabset.md)。4.0 起 |
| `ShowAddTabButton` / `ShowTabsMenuButton` | `Boolean`（published, 默认 False） | 页签条末端的「+」（`NewTab` 加一页：`AddTabSheet`，再触发 `OnInitTab` 让你填内容，然后切过去）和列出所有页签的下拉按钮。见 [`tabset.md` §6「新建页签和全部页签按钮」](tabset.md)。4.0 起 |
| `OnInitTab` | `procedure(Sender; AIndex)` | 「+」刚加了第 AIndex 页；在这里设 `Pages[AIndex].Caption`、往页上放控件。4.0 起 |
| `OnChange` / `OnChanging` / `OnTabClose` / `OnReorder` | 事件 | 切换后 / 切换前可否决 / 点关闭×可否决 / 拖拽重排提交后 |

页签文字来自各页的 `TTyTabSheet.Caption`（没有 `Tabs` 集合）。

### TTyTabSheet

| 成员 | 说明 |
|---|---|
| `Caption`（published） | 该页的**标签文字**；改动时通知宿主重排标签头（经重写 `TextChanged`）；**不**画在页面体上。**它就是 `TControl.Caption`**：`Caption` 与 `Text` 是同一个字符串，早先的 `FCaption` 影子字段已去掉 |
| `ImageIndex`（published, 默认 -1） | 该页页签的图标，索引进宿主的 `Images`；-1 = 无图标。名字、类型、默认值都与 `TTabSheet.ImageIndex` 一致。**它长在页上而不是宿主的一个平行数组里**，理由与 `Caption` 相同：重排必须把图标连同页一起带走，而按位置索引的第二个数组会把 2 号槽的图标悄悄交给挪进 2 号槽的那一页 |
| `TabWidth`（published, 默认 0） | 本页页签的宽度（逻辑像素，含关闭槽位和图标）。`0` = 照宿主的规则（`TabWidth`，或标题宽度夹在 `TabMinWidth`、`TabMaxWidth` 之间）。单独指定的宽度比宿主的 `TabWidth` 优先，也不受上下限约束。对应 `TTabView` 页签项的 `Width`。宿主的 `OnGetTabState` 仍可改（`TTyTabState.Width`）。4.0 起 |
| `PageIndex`（published, `stored False`） | 该页在宿主里的位置，**可写**：赋值即**移动**该页（连同页签）。此前排序只能靠用户拖页签——重排原语是 protected 且没有任何入口——所以"最近使用顺序""按文档名排序"这类由数据决定的顺序，从代码里完全表达不出来。`stored False`（与 `TTabSheet` 一致）：顺序已经由页流式化的先后承载，再存一份就是同一个事实有两个真相来源 |
| `TabVisible`（published, 默认 `True`） | 是否在页签条上**显示本页的页签**——名字与规则都照 `TTabSheet.TabVisible`：设 `False` 页签消失（不占宽、不可点、键盘导航跳过),**页和内容都留着**;隐藏当前活动页的页签会自动切到最近的可见页(先向后再向前);代码里 `ActivePageIndex := 隐藏页` 依然合法——全部隐藏 + 程序翻页 = 向导模式;设计期所有页签照常显示(点不到就没法设计)。典型用途:按权限隐藏功能页。注意与 `Visible` 无关:`Visible` 是切页机制的内部状态,别手动设它 |
| `PageControl`（public, 读/写） | 该页所属的宿主，**读/写**——赋值即把页搬到另一个宿主，与 `TTabSheet.PageControl` 一致。此前只能读 `Parent` 再硬转型，那对任何 parent 都编译得过、只在运行期才炸。类型是 `TTyCustomTabStrip` 而非 `TTyPageControl`，这一点由单元依赖图决定：`tyControls.PageControl` 的 **interface** 需要 `TTyTabSheet`（页数组、`AddPage` 的返回类型），所以具体宿主类型无法出现在本单元的 interface 里，否则 interface 段循环引用。标签条基类是编译期能表达"这是个标签宿主"的最近类型；页级成员仍需转型 |
| `OnShow` / `OnHide`（published） | 本页成为 / 不再是活动页时触发。此前逐页的进入/离开逻辑（延迟加载内容、离开时校验）只能集中到宿主的 `OnChange` 里再按索引 if/case 分发，页无法拥有自己的行为；移植过来的 `OnShow`/`OnHide` 处理器也无处可挂。名字、签名与触发时机都与 `TCustomPage` 一致（经 `CM_VISIBLECHANGED`） |
| `Left` / `Top` / `Width` / `Height` / `TabOrder` / `Visible` | 六个都重声明为 `stored False`（与 `TCustomPage` 一致）。它们统统归宿主管：构造时强制 `Align := alClient` 与 `Visible := False`，宿主每次切页都会重写 `Visible`。序列化的话，每一页都会往 `.lfm` 里写一个 `Visible = False` 和一组载入时会被对齐引擎覆盖掉的 bounds——纯噪声，每次进设计器都让 diff 再翻腾一遍，而且那个被持久化的 `Visible = False` 要靠 `Loaded` 跑起来才被撤销，而不是压根就没写过。**只影响写入**；已经带着这些值的旧 `.lfm` 照常读取 |
| `ControlStyle` | 构造时加 `csAcceptsControls, csDesignFixedBounds, csNoDesignVisible, csNoFocus`；`Align = alClient` |

> **换宿主时的注销（一个真实缺陷的修复）**：离开一个宿主与加入一个宿主同样是页列表事件，而此前只接了加入那一半——注销挂在 `Notification(opRemove)` 上，那是页被**释放**时触发的，不是被重新 parent 时。于是把一页搬到第二个宿主，会让它同时被两个宿主计数、画页签、并从 `Pages[]` 里发出来：旧宿主还在为一个已经不在它里面的控件画标签页。现在 `TTyTabSheet.SetParent` 两半都做（拆除过程中跳过——`Notification` 已经覆盖释放路径）。

## 4. 设计器里使用

1. 从 “TyControls” 调色板拖一个 `TTyPageControl` 到窗体。
2. 右键控件 → 组件编辑器动词：
   - **Add Page** —— 新建一页（窗体拥有、自动命名、设为活动页）。
   - **Delete Page** —— 删除当前活动页。
   - **Show Next Page / Show Previous Page** —— 切换活动页。
   - 也可在对象检查器改 `ActivePageIndex` 或 `ActivePage` 切页（两者都已 published）。
3. 把控件拖到**当前可见页**的主体上——落在该 `TTyTabSheet` 上，随 `.lfm` 持久化（嵌套在该页的 `object` 块里）。切到别的页继续拖，逐页布局。

> **没有“点页签头切页”**：本控件是自绘的，不像原生 `TPageControl` 能靠 OS 原生控件在设计期点 tab 切页；自绘控件无法既让设计器转发点击切页、又保留正常的选中/拖放（详见设计的根因分析）。因此设计期切页一律用组件编辑器动词 / 对象检查器。

改动控件库代码后需重新编译/安装 `tycontrols_dt.lpk` 并重启 Lazarus，调色板与设计器才用上新行为。

## 5. 给每页添加控件（代码）

```pascal
var Pg: TTyTabSheet;
Pg := PageCtrl.AddPage('设置');     // 返回新页
MyEdit.Parent := Pg;                 // 往该页放控件
MyEdit2.Parent := PageCtrl.Pages[0]; // 或按索引
PageCtrl.ActivePage := Pg;           // 切到该页
```

## 6. 标签头能力（继承自 TTyCustomTabStrip）

- **横向滚动**：标签头溢出时显示左右箭头；`ScrollTabIntoView`/`SetHeaderScroll`/`TyMaxHeaderScroll` 等几何 API（设备像素）供测试与自定义命中。
- **拖拽重排**：按住页签头拖动可重排页顺序，提交后触发 `OnReorder(从, 到)`。选中跟着**页**走（与 `MovePage` 相同）：拖的是活动页，它到哪儿选中就到哪儿；拖别的页越过它，`ActivePageIndex` 跟着让位。从前选中钉在**位置**上，拖一页越过选中页就悄悄换了活动页，而且不发 `OnChanging` / `OnChange`。

### 带 LCL 名字的几何 / 命中 / 滚动成员

这三个（加上 `TTyPageControl.IndexOfPageAt`）用的是 LCL 的名字，因此必须承担 LCL 的**语义**——引擎里本来就各有一个近似的孪生成员，而三处的孪生成员回答的都是**另一个问题**，那正是移植过来的调用点绑错成员、拿到一个貌似合理的错误答案而非编译错误的方式。

| 成员 | 语义，以及它不是哪个孪生成员 |
|---|---|
| `TabRect(i)` | 页签头**绘制时**的矩形——已应用滚动偏移与左侧内缩。`TyTabHeaderRect` 是**未偏移**的内容空间矩形：标签条放得下时两者相同，放不下时正好差一个滚动偏移——而那恰恰是调用方要把菜单/浮层放到某个页签上时需要区分的时刻 |
| `DisplayRect` | 页面**体**在控件内占的矩形（控件局部设备像素，标签条以下）。此前这个内缩只存在于 `AdjustClientRect` 内部，没有任何对外访问点 |
| `IndexOfTabAt(X, Y)` / `IndexOfTabAt(P)` | 某点下是哪个页签，无则 **-1**。`TyDropIndexAt` 不是它、也不能拿来当它用：那是拖拽重排的落点解析器，按偏移后的中点找**最近的槽位**并裁剪进 `[0, Count-1]`，因此**永远说不出"这里没有页签"**——问它"右键点在最后一个页签之后的空白条带上是哪个"，它会回答最后一个页签。基于它做右键菜单或逐页签 tooltip，菜单就会开在用户根本没瞄准的页签上。本方法命中的是真实的偏移后页签矩形，要求点落在条带内，其余一律返回 -1（含两个溢出箭头——它们不是页签） |
| `ScrollTabs(Delta)` | 按 **Delta 个页签**滚动标签条——LCL 的单位（`comctrls.pp:711/862`），不是我们的。`SetHeaderScroll` 收的是**设备像素**，所以把移植来的 `ScrollTabs(2)` 机械改名过去会滚动两个像素，看上去像什么都没发生。实现落在页签边界上而不是按平均页签宽度换算，因为各页签的标题宽度通常差别很大 |
- **可关闭页签**：`TabsClosable = True` 时每页签头右侧有关闭 ×，点击触发 `OnTabClose`（可否决）。只让当前页签显示按钮（`--tab-close-show: active`）、换颜色、做成圆形或换图标，用 `--tab-close-*` 令牌，写在主题里或本控件的 `StyleOverride` 里；令牌表和写法见 [`tabset.md` §5「关闭按钮」](tabset.md)，两个控件完全一样。
- **活动页交叉淡入**：切页时活动页签头背景从非活动样式淡入活动样式（仅页签头颜色淡入，页内容瞬时切换）。
- **键盘**：`←/→` 上一/下一页（右到左镜像时两键对调，见下），`Home/End` 首/末页，`Ctrl+Tab` / `Ctrl+PageUp/PageDown` 切页。
- **`TabPosition`——标签条贴哪条边**：`tpTop`（默认）/ `tpBottom` / `tpLeft` / `tpRight`。四种形态走**同一套布局与同一个坐标变换**：`RebuildLayout` 始终把标签排成一条**一维的行程**（沿"主轴"，阅读序，第 0 个在起点），`ToScreenRect` 再把这条行程嵌进控件的方框里。`tpTop` 时那个嵌入是恒等映射，所以默认形态与加这个属性之前**逐字节相同**。
  - 顶/底：主轴是横的，每个页签**宽度**=标题盒，条带**厚度**=一个 `TabHeight`。
  - 左/右：主轴是竖的，每个页签**高度**=一个 `TabHeight`，条带**厚度**=**最宽的那个标题盒**。
  - **侧边标签不旋转文字（与 LCL 的刻意分歧）**：LCL 的 `tpLeft/tpRight` 转交给 comctl32 的 `TCS_VERTICAL`，那会把标题**旋转 90°**；本库不旋转——侧边条带是一摞等高、文字正立的行，宽度取最长的标题。这既是当代主题化侧边栏（VS Code、Ant Design 的 `tabPosition="left"`）的做法，也是本库画笔在任意 DPI 下能画清楚的做法；转一次 90° 的文字在自绘管线里要么糊要么得另开一条渲染路径。
  - `AdjustClientRect` / `DisplayRect` 跟着扣**对应那条边**：`tpBottom` 扣底、`tpLeft` 扣左、`tpRight` 扣右。
  - **键盘**：主轴是竖的时候 `↑/↓` 走上一/下一页；主轴是横的时候 `↑/↓` **不被吞掉**（顶部条带上的 `↑/↓` 一直是留给宿主/页内容的，加了侧边形态也不能改这一点）。`←/→` 四种形态下都走。
  - **溢出箭头**跟着主轴转向：侧边条带上是"上/下"两个 V 形，分别贴在条带的上下两端。
  - `TTyRibbon` 也是这套标签头引擎的子类，但它自己的 File 页签、折叠 V 形与 KeyTip 角标都钉死在顶边，所以 `TabPosition` **只在 `TTyPageControl` / `TTyTabSet` 上 published**，功能区的对象检查器里看不到它。

- **`MultiLine`——折行而不是滚动**：`MultiLine := True` 时，行程沿主轴填满一行就**换行**，条带厚度变成 `RowCount ×` 一行的厚度。一行的厚度还是原来那一个值（顶/底是 `TabHeight`，左/右是最宽的标题盒），没有新令牌。
  - **折行与溢出滚动互斥，打开折行就一定关掉箭头**：内容已经全部可见，再留一条箭头带等于凭空吃掉两端各 16px、并把每行的第一个页签推到箭头底下。`TyMaxHeaderScroll` 因此在折行时恒为 0，正在生效的滚动偏移会被**丢弃**（而不是保留一个已经无处可去的偏移）。
  - **一个比整条带还宽的页签独占一行并允许溢出边界**——没有更窄的地方能放它。这条不能省：省掉它，这种页签会在行首就触发折行、被推到下一行，**上面留下一整行空的**。
  - **`RaggedRight = False`（默认）把每一行拉伸铺满**，余数逐个像素发下去而不是丢掉：只用 `extra div n`，一行最多会差 n-1 个像素到不了条带边缘，在有页签边框的皮肤上就是每行行尾一个看得见的缺口。只有一个页签的那一行同样被拉成整条带宽（comctl32 也是如此，这正是多行标签看起来"两端对齐"的原因）。
  - **左/右条带的"多行"是多列**：主轴竖着走，折行就是开一列新的，条带宽度变成 `RowCount ×` 最宽标题盒。同一段代码、同一句话——这是布局本来就是一维的结果，也是这一点上我们与 comctl32（`TCS_MULTILINE` + `TCS_VERTICAL`）**一致**的地方。
  - **命中/拖拽落点在折行下比较两个轴**：命中原来只比主轴（单行时每个页签的次轴范围就是整条带，与两轴等价），折行后两个页签会占同一段主轴，只比主轴会让第 1 行整行**画得出来却点不到**。拖拽落点从"第一个中点在指针之后"变成 `(行, 主轴中点)` 的**字典序**比较；指针的行会被**钳进条带**，所以 `RowCount = 1` 时字典序精确退化成原来那条规则（不是近似）。
  - **不做「选中行重排」，因此也不提供 `ScrollOpposite`（与 LCL 的刻意分歧）**：Delphi/comctl32 在 `MultiLine` 下点了非贴近页面体那一行的页签时会**重排行**，把被选中的那一行挪到贴着页面体，`TCS_SCROLLOPPOSITE` 决定其余的行往哪边走。本库不这么做，理由不是省事：那个重排会把"选中"从一个**渲染状态**变成**布局输入**，而本控件有一件 comctl32 从来没有的事——**拖拽重排**。拖拽时选中跟着页走，所以把选中页拖到另一行会改变"哪一行被选中"，行随即重排，页签在指针底下**换了位置**；这正是本控件历来最容易出问题的那条缝。代价是：`tpTop` 下只有最后一行的页签会与页面体的框融成一体，活动页签在别的行里靠填色区分。若将来要做，`ScrollOpposite` 必须与行重排在**同一次改动**里落地，否则就是一个 published 却什么都不做的属性。
  - 折出来的行会一直吃条带厚度，行数够多时页面体会被挤没（`InsetForBand` 会把体裁到零）。comctl32 同样如此。

- **页签图标**：`Images`（控件级列表）+ 每页的 `ImageIndex`（逐项覆盖）+ `OnGetImageIndex`（最终决定权），三层的顺序与 `TTyListView` / `TTyTreeView` 一致。图标槽位在**测量阶段**就预留进标题盒（`--tab-icon-size` + `--tab-icon-gap`），所以页签会按图标宽度**变宽**，它旁边的页签一个像素都不动。没有 `Images` 时整条路径不产生任何开销、也不改变任何一个像素。`tpLeft` / `tpRight` 或 `MultiLine` 下，标题、图标、页签的显示与增删会改变条带的厚度，页面随即按新厚度重新排布（从前要等下一次改尺寸）。

- **逐页签状态（编辑器式页签）**：未保存的圆点、预览页签的斜体、固定页签的图钉、每个页签自己的提示和文字颜色，都由 `OnGetTabState` 一个事件逐个页签提供——和 `OnGetImageIndex` 是同一个思路，所以页签只是一串字符串的 `TTyTabSet` 也用得上。

  ```pascal
  type
    TTyTabState = record
      Modified: Boolean;     // 未保存
      Preview: Boolean;      // 预览页签
      Pinned: Boolean;       // 固定
      Hint: string;          // 指针停在这个页签上时的提示
      TextColor: TTyColor;   // 标题颜色；alpha 为 0（没填过）= 用主题的
    end;

  procedure TMainForm.TabsGetTabState(Sender: TObject; AIndex: Integer; var AState: TTyTabState);
  var
    doc: TDocument;
  begin
    doc := FDocuments[AIndex];
    AState.Modified := doc.Dirty;
    AState.Preview  := doc.IsPreview;
    AState.Pinned   := doc.Pinned;
    AState.Hint     := doc.FileName;
    if doc.ReadOnly then AState.TextColor := TyRGB(160, 110, 0);
  end;
  ```

  - **控件不保存任何状态，每次量尺寸、绘制、命中测试都重新问一遍。** 所以页签重排、关闭、改名之后不会有哪个答案对不上号；代价是处理器会被调用得很频繁，**必须便宜、不能有副作用**：从自己的数据里读出答案就返回，不要在里面查文件、改控件，也不要反过来问控件的几何（`TabRect`、`TabSlotRect` 这些要先布局，而布局正是按状态算的；在处理器里问到的是一份不含任何状态的布局）。读标题用 `TabCaption(i)` 是安全的。进入时 `AState` 是空的（子类可以重写 `GetTabStateAt` 先填上页签自己带的状态，事件仍然最后说了算）。
  - **数据变了要告诉控件**：调 `InvalidateTabStates`。状态会改变页签的宽度（多出一个槽位、换了字体），在侧边或折行的条带上还会改变条带厚度，这个调用把重新布局和重画都做了。
  - **槽位**：关闭 × 所在的那个方块。`Modified` 的页签在这里画一个圆点；指针移到这个页签上，圆点变回关闭 ×，点它照常关闭。`Pinned` 的页签在这里画图钉；既固定又未保存的画圆点，指针移上去变图钉。`TabsClosable = False` 的条带上，有圆点或图钉要画的页签同样会留出这个槽位，位置和关闭 × 的位置一样（只有这几个页签变宽）；那里的圆点只是个标记，点它等于点页签。`TabSlotMark(i)` 返回槽位此刻画的是什么（`tsmNone` / `tsmClose` / `tsmModified` / `tsmPin`），`TabSlotRect(i)` 返回槽位的矩形——画标记用的和判断点击用的是同一个矩形，四个 `TabPosition` 和镜像下都是。
  - **点图钉**触发 `OnTabPinClick(Sender, AIndex)`，**不会关闭页签**，也不切换选中；没接事件就什么都不发生。要不要取消固定由宿主决定（改自己的数据，再调 `InvalidateTabStates`）。
  - **预览**：标题用主题给预览页签的样子。字体样式是令牌 `--tab-preview-font-style`（内置主题里是 `italic`；写 `normal` 就不倾斜），其余的写在变体规则 `TyTab.preview { … }` 里（颜色、字重、字号、背景，以及 `TyTab.preview:hover` / `:active`）。页签的宽度按它实际用的字体量。用令牌而不是规则来管斜体，是因为 tycss 没有 `font-style` 属性；令牌放在基础主题里，所有皮肤都能拿到，也可以在单个控件的 `StyleOverride` 里写 `--tab-preview-font-style: normal;` 单独关掉。
  - **固定的页签不会自己排到前面。** 页签的顺序是宿主的（`Tabs` 里的字符串、加进来的页），控件不会背着程序改索引。固定一个页签时由宿主把它挪到前面（`MovePage` / `Tabs.Move`）。控件管的是拖拽：拖动时，没固定的页签越不过它前面的固定页签，固定的页签也越不过它后面没固定的页签，会停在最后一个不违反这两条的位置——宿主排好的那一段固定页签，用户拖不散。`OnReorder` 报的是实际停下的位置。`TyPinnedDropIndex(from, to)` 是这条规则本身，可以单独调用。
  - **提示**：指针停在一个页签上，而它的 `Hint` 不为空，显示的就是它；为空则显示控件自己的 `Hint`。移到另一个页签会重新问一次。和别的提示一样受 `ShowHint`（或 `ParentShowHint`）控制，`OnShowHint` 仍然最后经手。
  - **文字颜色**：`TextColor` 是这个页签标题的颜色，平时、指针悬停、选中时都用它（悬停时换回主题色的话，靠颜色标出来的页签会随着指针一闪一闪）；未保存的圆点跟标题同色，关闭 × 和图钉保持主题的颜色。控件禁用时一律用主题的颜色。
  - **中键关闭**：`MiddleClickClose`（默认 `True`）。中键在同一个页签上按下并松开，就像点了它的关闭 ×：先问 `OnTabClose`，没被否决才关。只在这个页签本来就能关（`TabsClosable = True`）时有效；固定的页签不关。程序如果早就在自己的 `OnMouseUp` 里处理中键关闭，控件发现页签数在这次松开期间变了，就不会再关一个；不过两处留一处更干净，要么去掉自己的处理，要么把 `MiddleClickClose` 设成 `False`。
  - **主题**：圆点直径是 `--tab-modified-dot-size`（默认 8px）；圆点和图钉可以用图标字体换掉，令牌是 `--glyph-tab-modified` 和 `--glyph-tab-pin`（用法同 `--glyph-close`）。槽位的大小和位置还是 `--tab-close-size` / `--tab-gap` / `--tab-margin`，悬停底片还是 `TyTabClose`（图钉上也有）。要画别的标记（转圈、锁），子类重写 `DrawTabSlotMark`。

- **右到左镜像**：`BiDiMode := bdRightToLeft` 时整条标签带镜像——第 0 页的页签在**最右**，往左排；关闭 × 挪到每个页签头的**左**边（图标也跟着挪到右边）；两个溢出箭头对调两端并且各自转向（"上一批"那个永远在阅读起点，也就是镜像时的右端）；向后滚动时标签带往**右**滑；`←/→` 跟着眼睛走（左键=下一页）。`Home/End` 与 `Ctrl+Tab` 是**逻辑**首尾/循环，不翻。
  **左/右边标签的镜像是"换边"，不是"倒序"**：镜像反射的是**屏幕横轴**。顶/底条带的主轴就是横轴，所以反射把页签顺序倒过来（一直如此）；左/右条带的主轴是竖的，横轴反射碰不到它——反射到的是**次轴**，于是 `tpLeft` 的条带整条搬到**右**边（`tpRight` 搬到左边），条带内每一行里的关闭 × 与图标也各自换端，而**上下顺序不变**，`↑/↓` 也不对调。这与"`Home/End` 是逻辑首尾"是同一条判据：横向反射不可能给一条竖着走的行程重新排序。相应地，页面体现在会被扣在**镜像后**的那条边上。
  **页内子控件不镜像**（`Align`/`Anchors` 排布跟随 LCL，见 [panel.md](panel.md)）；但 `BiDiMode` 会按 LCL 的 `ParentBiDiMode` 传播给页里的控件，所以页上的复选框、标签等各自会翻自己的指示器与文字。
  一个**名字会骗人的成员**：`TyTabScrollLeftRect` 是"上一批"箭头，镜像时它在**右**端；`TyTabScrollRightRect` 在左端。改名是破坏性变更，收益不抵成本，所以名字保留、在这里写清楚。取指针坐标请用 `TabRect(i)`（绘制时的矩形），不要用 `TyTabHeaderRect(i)`——后者是**阅读序内容空间**的矩形，镜像时它不是屏幕坐标。
- **`TabHeight` 的三种取值（与 LCL 的差异，刻意保留）**：
  | 取值 | 含义 |
  |------|------|
  | 不设 | 跟随主题 `--control-height`：经典 28、现代 38 |
  | `> 0` | 钉住该逻辑高度，并写入 `.lfm` |
  | `0` | **完全不要条带**——页面铺满控件，宿主自己驱动切页（侧边栏、分段控制器）。会写入 `.lfm`，重新载入后仍然没有条带 |
  | `TyTabHeightAuto`（`-1`，任意负值同义） | **交回主题**，回到"不设"状态 |

  LCL 的 `TabHeight` 是 `Smallint`，`<= 0` 一律表示"按字体自动定高"，且只在 `> 0` 时序列化。本库的 `0` 另有其义：LCL 要"不要条带"得写 `ShowTabs := False`，而我们没有那个属性，`0` 就是它——例子 `examples/classic/tabcontrol` 在运行期来回切换的正是这个。所以 `0` 保持原义，LCL 的"自动"落在 `<= 0` 的**负半边**并有了名字 `TyTabHeightAuto`：从 Lazarus 移植过来的 `TabHeight := -1` 行为与在 Lazarus 里一致，不会静默变成"藏掉条带"。**唯一要注意的是显式写字面量 `0` 却指望"自动"的移植代码**——它想要的是 `TyTabHeightAuto`；Lazarus 生成的 `.lfm` 里永远不会带这个坑，因为 LCL 根本不序列化 `0`。
  - 类型保持 `Integer` 而非 LCL 的 `Smallint`：默认 `{$R-}` 下窄化会让过大的赋值静默回绕，那正是本轮要清理的同一类静默错误。
  - `stored` 条件是"宿主钉过它"而非 LCL 的 `> 0`：设计期定的 `0` 是一个真实决定，用 `> 0` 会在每次重新载入时把它丢掉，条带又悄悄冒回来。

## 7. 流式化（.lfm）

与 `TPageControl` 同构——页是窗体拥有的子控件，走默认 `GetChildren`（`Owner = Root`），页和页内控件都按标准方式嵌套保存：

```
object TabCtrl1: TTyPageControl
  ActivePageIndex = 0
  object TyTabSheet1: TTyTabSheet
    Caption = 'Tab 1'
    object Btn: TTyButton ... end   // 拖到该页的控件，嵌套于此
  end
  object TyTabSheet2: TTyTabSheet
    Caption = 'Tab 2'
  end
end
```

载入时页经 `TTyTabSheet.SetParent` 自动注册到宿主，`ActivePageIndex` 在 `Loaded` 应用。运行期表单加载需要页类已注册——`TTyTabSheet`/`TTyPageControl` 在各自单元 `initialization` 调用 `RegisterClass`。

## 8. 仅要“标签条”而非容器？

若只需要一排标签（不托管页、自己在 `OnChange` 里切内容），请用 **`TTyTabSet`**（SP2，纯标签条，与 `TTyPageControl` 共享 `TTyCustomTabStrip` 基类）。
