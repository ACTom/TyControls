# TTyStringGrid / TTyDrawGrid / TTyCustomGrid — 自绘数据网格

单元:`tyControls.Grid`(几何层在 `tyControls.Grid.Layout`)
示例:[examples/classic/grid](../../examples/classic/grid/)
设计:[2026-07-18-grid-control.md](../design/2026-07-18-grid-control.md)

三层结构,按需取用:

| 类 | 定位 |
|---|---|
| `TTyCustomGrid` | 基类:几何 / 窗格 / 滚动 / 绘制 / 主题。**不规定数据从哪来** |
| `TTyDrawGrid` | 纯自绘:文字由 `OnGetCellText` 现问宿主要,整格也可以用 `OnDrawCell` 自己画 —— 天然虚拟,百万行不占内存 |
| `TTyStringGrid` | 完整体:自带**稀疏**单元格存储 + 二维光标 + 键鼠导航 + 单元格编辑 |

## 快速开始

```pascal
uses tyControls.Columns, tyControls.Grid;

var c: TTyColumn;
begin
  c := Grid.Header.Columns.Add as TTyColumn;
  c.Text := '产品';  c.Width := 120;
  c := Grid.Header.Columns.Add as TTyColumn;
  c.Text := '金额';  c.Width := 100;  c.Alignment := taRightJustify;

  Grid.RowCount := 200;
  Grid.Cells[0, 0] := '云主机';
  Grid.Cells[1, 0] := '1285.00';
  Grid.FixedCols := 1;        // 冻结首列:横向滚动时它钉住不动
end;
```

## 主要属性

| 属性 | 说明 |
|---|---|
| `Header` | 列模型(`TTyGridHeader`,和列表、树的 `TTyHeader` 同属 `TTyCustomHeader`,只是不发布网格用不上的 `MainColumn`),含 `Columns` 集合、列头高度、排序列、自动适宽列 |
| `RowCount` | 数据行数。拉到一百万也没关系 —— 只绘制可视窗口内的几十行 |
| `DefaultRowHeight` | 统一行高(逻辑像素) |
| `FixedCols` | 冻结在左侧、**不随横向滚动**的列数 |
| `FixedRows` | 冻结在顶部的数据行数(列头带另计) |
| `ShowIndicator` / `IndicatorWidth` | 最左侧的行号/行头槽 |
| `GridLines` | 单元格格线。颜色取 `TyGridLine`,主题没定义则退回本体 `border-color` |
| `StyleOverride` | 在对象查看器中填入 `--grid-hover: none`，即可关闭这张表的正文悬停高亮 |
| `Cells[列, 行]` | **稀疏**存储:只有写过的格才占内存;写空串即删除该条目 |
| `Objects[列, 行]` | 挂在这一格上的任意对象("这一行是哪条记录")。网格**不拥有**它:不释放、不复制、不流式化;设 `nil` 即取下。排序 / 插删行 / 换行 / 拖行都带着它走。**不进撤销栈** —— 见下面《对象槽与撤销》 |
| `Cols[列]` / `Rows[行]` | 整列 / 整行的 `TStrings` **活视图**(可读可写、可赋值)。`Memo.Lines := Grid.Cols[2]`、`Grid.Rows[3] := MyList`、`Rows[r].CommaText` 都能用。赋值**不改网格结构**,见下面《整行整列赋值》 |
| `Col` / `Row` | 当前单元格(二维光标) |
| `Options` | 行为开关的集合(`TTyGridOptions`),对标 LCL 的 `TCustomGrid.Options`。设计器里一次看全所有交互开关 —— 见下面《`Options` 与 LCL 标志对照》 |
| `ReadOnly` | 整表只读:**用户手势写不进数据**——编辑器开不出来,粘贴被拒,剪切退化为复制,填充柄消失(等价于 `Options` 里去掉 `goEditing`)。程序化写入(`Cells[..] :=` 等)不受管 —— 边界详见下文《`ReadOnly` / `goEditing` 的边界》 |
| `SortColumn` / `SortDirection` | 当前排序列与方向(只读;用 `SortByColumn` / `ToggleSortColumn` 改) |
| `ShowFooter` / `FooterHeight` | 底部汇总带 |
| `FixedRowsBottom` | 冻结在**底部**的显示行数(与 `FixedRows` 对称)。常见用途是把合计行钉在视口下沿。这几行从视口下沿往上排,所以改行高拖的是它们的**上**边线,往上拖变高;贴着视口下沿的那条线不能拖 |
| `FixedColsRight` | 冻结在**右侧**的列数(与 `FixedCols` 对称)。这几列从视口右沿往左排,所以改列宽拖的是它们的**左**边线,往左拖变宽;贴着视口右沿的那条线不能拖 |
| `ShowRowNumbers` | 在行头槽里画行号(按**显示序**,排序后屏幕第一行仍是 1)。需要 `ShowIndicator` 也打开 |
| `ShowGroupSubtotals` | 分组行上按列显示小计(默认开)。哪些列有小计,看列的汇总方式,和汇总带用同一份设置。见下面《分组与汇总》 |
| `GroupFooters` | 每组末尾加不加一行组尾,把小计写在各自的列下面:`gfNone`(不加)/ `gfWhenExpanded`(默认)/ `gfAlways`。见下面《分组与汇总》 |
| `GroupRowFormat` | 分组行标题的格式串,默认 `'%s  (%d)'`。见下面《分组与汇总》 |
| `HideGroupedColumns` | 分组期间把被分组的列收起来(默认关),列的 `Visible` 不变。见下面《分组与汇总》 |
| `TreeColumn` / `TreeIndent` | 画成树的那一列(默认 -1,不画)和每级缩进(默认 16)。只有 `TTyStringGrid` 有。见下面《树形列》 |
| `TreeFilterMode` | 有树形列时筛选显示哪些行,默认 `tfmWithAncestors`(连同祖先)。见下面《树形列》 |
| `TreeLines` / `TreeExpander` / `ShowTreeButtons` / `ShowTreeRoot` | 树形列的连线、展开符号、要不要展开符号、根层要不要展开符号。都是 `--grid-tree-*` 令牌的视图,窗体里只存 `StyleOverride`。见下面《树线和展开符号》 |
| `TreeKeyColumn` / `TreeParentColumn` | 编号列和父编号列(默认 -1)。两个都设了,表格按它们建树,行可以是任意顺序。见下面《编号列和父编号列》 |
| `TreeExpandedLevels` | 树一开始展开几层(默认 -1,全部展开;0 = 全部折叠)。见下面《展开和折叠》 |
| `ShowFilterButtons` | 列头上显示筛选漏斗,点开是带搜索框与逐值计数的下拉 |
| `MinEditorWidth` | 编辑器的最小宽度(逻辑像素)。0 = 完全跟着格走。设大于 0 后,窄列上的编辑器会向右加宽到这个宽度 —— 加宽的是**编辑器**,列宽一点没动,也不会越过网格右缘 |
| `SelectionMode` | `gsmCell`(默认)/ `gsmRow` / `gsmColumn` |
| `Images` | `gcdImage` 用的图像列表(`TCustomImageList`,本库的 `TTyVirtualImageList` 或 LCL 的 `TImageList` 都行) |
| `OnGetRowHeight` | 逐行行高。**接了它才启用可变行高**;不接则全表等高,几何层走整除快路径(百万行时省下一个百万项的前缀和数组) |
| `SortKind` | `gskText` 还是 `gskNumber`。数值列用文本排会得到 `'10' < '9'` |
| `DefaultEditorKind` | 默认编辑器种类,见下表 |
| `DefaultColWidth` | 新建列的宽度(`InsertColumn` / `InsertCols` 用它起宽)。不设时跟着主题的 `--column-width` 走,与 `DefaultRowHeight` 同一套规则。**不追溯改已有列** |
| `ColWidths[列]` | 列宽(逻辑像素),`RowHeights[行]` 的列轴对偶。写入的钳制与拖动改宽完全一样 |
| `ColCount` | 有几列,就是 `Header.Columns.Count`(LCL 的名字)。冻结列(`FixedCols` / `FixedColsRight`)也算在内,它们在这里装的是数据。写入时在末尾加列(按 `DefaultColWidth` 起宽)或去掉最后几列;字符串表格去掉列时连那几列的格子一起去掉,再加回来是空的。public、不发布:列以 `Header.Columns` 写进窗体文件。**和 LCL 下标的差别**:LCL 的 `ColCount` 还算上它的固定标题列,这里那个位置是指示列(`ShowIndicator` / `ShowRowNumbers`),不是一列;所以 LCL 里 `FixedCols = 1` 的标题列不算、`Cells[1, r]` 的那一列在这里是第 0 列。行也一样:列头是单独的表头带,不是第 0 行,LCL 里 `FixedRows = 1` 时的 `Cells[c, 1]` 在这里是 `Cells[c, 0]` |
| `GridWidth` / `GridHeight` | 全部列 / 全部行加起来有多大(设备像素)。用来判断内容有没有溢出,或者把面板收到刚好包住表格 |
| `LeftCol` / `TopRow` | 视口左上角那一格(列下标 / **显示位置**)。可读可写;写它只挪视野,**不动光标**——这正是它相对 `ScrollIntoView` 的价值 |
| `VisibleColCount` | 视口里现在装得下几列,`VisibleRowCount` 的列轴对偶 |
| `AutoFillColumns` | 让**每一列**分掉多余的宽度,按各自的 `SizePriority` 加权。与 `hoAutoResize` + `AutoSizeIndex` 的区别:那一对只让**指定的一列**吸收剩余宽度 |
| `ScrollBars` | `ssNone` / `ssHorizontal` / `ssVertical` / `ssBoth` / `ssAuto*`。存储仍是 `VertScrollBarMode` / `HorzScrollBarMode` 那一对(现已 published),这个是 LCL 同名同类型的视图 |
| `ScrollBarAutoHide` | 两条内嵌滚动条闲下来之后要不要淡出。属性在 `TTyCustomGrid` 上,`TTyStringGrid` 与 `TTyDrawGrid` 都有。默认 `sbahDefault` = 跟主题走,三个值的含义与主题令牌见 [scrollbar.md](scrollbar.md) §7 |
| `ShowFocusCell` / `FocusRectVisible` | 焦点格要不要铺一层区分底色(`TyGridActiveCell`;同一个存储,后者是 LCL 的名字)。选区不止光标这一格时(整行/整列模式、拉出的范围、`Ctrl+点` 攒的块),光标格不铺选区底色,露出自己的底色和文字色;只选中光标这一格时,它就是选区本身,照选区画。**默认 True** —— 两个属性一直都写着 `default True`,但构造函数从来没设过它,所以在此之前出厂的网格里这层底色是熄的;`Options` 的出厂值断言把它照了出来。`Options` 里的对应位是 `goDrawFocusSelected` |
| `HideSelectionWhenInactive` / `FadeUnfocusedSelection` | 失去焦点时选区变淡(同上)。**现已 published** |
| `Modified` | 自建表 / 上次装载以来有没有被改过。收口在 `Cells[]` 与结构性增删行,所以粘贴、填充柄、撤销、勾选框、CSV 装载都算数。存过盘之后宿主自己写 `False` 复位 |
| `EditorMode` | 开/关编辑器的**一个布尔**(读 = `Editing`;写 `False` 是**提交**,不是丢弃)。工具栏按钮要绑的就是它 |
| `InplaceEditor` | 此刻真正在用的编辑器(没在编辑时 nil)。注意 `Editor` 恒指内建的那个 `TTyEdit`,哪怕当前编辑的是下拉列表格 |
| `SelectedColumn` | 光标所在那一列的列对象 |
| `RangeSelectMode` | `rsmMulti`(默认,= 从前的行为)/ `rsmSingle`。**默认与 LCL 不同**是有意的:本库一直无条件支持离散多选,改默认会从每个既有窗体上悄悄拿掉一个功能 |

### 编辑器种类

| 种类 | 行为 |
|---|---|
| `gekNone` | 该格只读,开不了编辑 |
| `gekText` | 普通文本框 |
| `gekNumeric` | 右对齐;提交时校验,非法值不写回 |
| `gekCheckBox` | **不弹编辑器** —— 点方块 / 空格 / F2 直接切换。读值宽松(`1`/`true`/`yes`/`是` 都算勾上),写回统一成 `1`/空串。只读的勾选格(列或单格 `ReadOnly`)照样画方块,只是点不动 |
| `gekPickList` | 下拉选取,候选来自 `OnGetPickList`;**选中即提交** |
| `gekDate` | 弹日期选择器 |
| `gekColor` | 弹取色对话框,值存 `#RRGGBB` |
| `gekSpin` | 数值微调(带上下按钮),范围取列的 `MinValue` / `MaxValue` |
| `gekSlider` | 滑动条,范围同上。编辑时自带数值读数,拖到哪儿一眼看得见 |
| `gekRating` | **不弹编辑器** —— 点第几颗星就是几分(与勾选框同一种手感);光标停在格上时直接敲 0–5 也行,0 清空,敲完按 Enter / ↓ 去下一行 |
| `gekMemo` | 多行文本,编辑器向下撑开 |
| `gekMask` | 掩码输入,掩码取列的 `EditMask` —— 交给 [`TTyMaskEdit`](maskedit.md) 解释,**写法就是 LCL / Delphi 的掩码语言**(`0` 必填数字、`9` 可选数字、`#` 可选的数字或正负号、`L` 字母……),详见 [maskedit.md 3](maskedit.md#3-掩码语言)。必填位还空着就不让提交,改没改过都一样(原值没填满、空格子也算):编辑器留着、不写回,按 Enter、↑↓ 或点别的格时报掩码框自己的那条错误,跟 `OnValidateCell` 拒绝一样;按 Esc 放弃,格子保持原样 |
| `gekTime` | 只选时间 |
| `gekPassword` | 输入时打点 |
| `gekCalculator` | 带计算器的数值输入 |
| `gekEllipsis` | 文本 + 右缘一个 `…` 按钮;点它走 `OnEllipsisClick`,宿主爱弹什么对话框弹什么。这是"自定义编辑"的一等公民入口。每一行都画按钮,格子的文字给按钮让位(右对齐的数字不会被按钮盖住) |

### 单元格显示方式

与编辑方式**正交**——一个格可以显示成进度条,双击仍按数值编辑。经 `OnGetCellDisplay` 逐格指定:

| 显示 | 说明 |
|---|---|
| `gcdText` | 默认:文字 |
| `gcdProgress` | 进度条,值取 0..100(借 `TyProgressBar` 的 token) |
| `gcdRating` | 评分标记,值取 0..5 |
| `gcdImage` | 图片,值是 `Images` 里的索引 |
| `gcdButton` | 画成按钮,点击走 `OnCellButtonClick` |
| `gcdColor` | 画成色块(值是 `#RRGGBB`)。不这么做的话那一列看起来就是一堆脏数据 |

## 主要事件

| 事件 | 用途 |
|---|---|
| `OnGetCellText` | (`TTyDrawGrid`)虚拟模式下现取单元格文本 |
| `OnSelectCell` | 光标即将移动;`ACanSelect := False` 可否决 |
| `OnGetEditorKind` | **逐格**指定编辑器种类(比如金额列用 `gekNumeric`、主键列用 `gekNone`) |
| `OnValidateCell` | 编辑**关闭前**;`AValid := False` 拒绝离开 —— 编辑器留在原格、光标不动,直到改对或按 `Esc` 放弃 |
| `OnInvalidEditExit` | 焦点离开**整个网格**而编辑仍被拦着;`AKeep := True` 留住编辑器(默认放弃、回旧值)。可在此弹框让用户选 |
| `OnCellEdited` | 编辑提交前;`AAccept := False` 可否决写回 |
| `OnCompareCells` | 自定义排序比较;置 `AResult` 即接管该列 |
| `OnGetPickList` | `gekPickList` 的候选项 |
| `OnFilterRow` | 逐行过滤;在列过滤的结果上再否决 |
| `OnDrawCell` | **完全接管**某格绘制(置 `AHandled`);背景与选中底色已由控件铺好。两种表格都有。`ARect` 是整格的矩形,格子被固定列或表格边缘遮住一部分时也是;画出来的东西自动裁到露出的部分,所以按 `ARect` 排版即可。直接画 `APainter.Bitmap` 时注意 Retina 屏的换算,见[事件与属性约定](../events.md) |
| `OnGetCellHint` | 逐格提示文本(悬停显示);只在换格时回调 |

`OnValidateCell` 管"能不能离开",`OnCellEdited` 管"写不写回",两者独立。校验只对**用户驱动**的关闭生效(回车 / `Tab` / 方向键 / 点别的格 / 编辑器失焦,以及在表格上的任何点按:点列头排序、拖列宽行高、拖动列、双击分隔线等,这些都先离开正在编辑的格,被拦下时整个操作不执行);代码里调用的排序、插删行列、载入 CSV、`EditorMode := False` 这类结构性关闭挡不住,但校验没过的值会被丢弃而不是写回 —— 非法值不管走哪条路都进不了单元格。没改过的格不会触发校验;同一段文本只问一次(单击别的格会经失焦和光标移动两条路到达校验)。编辑时可以滚动,编辑框跟着它的格子走,格子滚出可视区时先挪到控件外面(仍保留焦点和已输入的内容),滚回来再出现;代码里改列宽、行高或窗体大小时同样跟着走。焦点离开整个网格时,被拦下的编辑默认视同放弃、回到旧值,`OnInvalidEditExit` 可改为留住——用户回到网格再点任意一格,焦点会回到那个编辑器。

## 交互

- **鼠标**:点选单元格;拖列头分隔条改列宽;滚轮纵向滚动(一格三行),`Shift+滚轮` 和横向滚轮(倾斜滚轮)横向滚动
- **`TTyDrawGrid` 的键盘**:它没有光标，按键滚动视图 —— 方向键滚一行或一列,`PageUp` / `PageDown` 滚一页,`Home` / `End` 到首列 / 末列,`Ctrl+Home` / `Ctrl+End` 到首行 / 末行。以下是 `TTyStringGrid` 的
- **键盘**:方向键 / `Home` / `End` / `PageUp` / `PageDown` 移动光标;`F2` 开始编辑。`PageUp` / `PageDown` 一次翻「完整可见的行数减一」(与 LCL 的 `TStringGrid` 相同):从屏幕顶行按 `PageDown` 先落到这一屏最后一个完整可见的行,之后每页留一行重叠;一屏放不下两整行时仍移一行。`PageRowStep` 给出这个步长
- **区域多选**:`Shift+方向键` 或 `Shift+点击` 拉出矩形选区;普通方向键/点击收回一格
- **排序**:列头选项加上 `hoHeaderClickAutoSort` 后,点列头即 升序 → 降序 → 取消。排序在**松开**时触发:按在分隔线上(改宽)、把列拖走、或松开在别的地方,都不算点了列头
- **过滤**:`SetColumnFilter(列, 文本)` 做包含匹配(不区分大小写);`OnFilterRow` 可逐行否决
- **剪贴板**:`Ctrl+C` / `Ctrl+X` / `Ctrl+V` / `Ctrl+A`。制表符分隔 = Excel 剪贴板格式,可直接互粘。`ReadOnly` 下 `Ctrl+V` 被拒、`Ctrl+C` 照常、`Ctrl+X` 退化为复制(剪贴板照拿选区,表里一格不清);剪切一片 = 一条撤销记录
- **汇总**:`ShowFooter` 打开底部汇总带。每列一种汇总方式,设在列的 `Aggregate` 上,或者 `SetColumnAggregate(列, 方式)`(压过列上的;`gagNone` 关掉);运行时改列的 `Aggregate` 汇总带立刻跟着变。统计的是通过筛选的全部数据行,折叠的组和节点里的也算。方式和写法见下面《分组与汇总》
- **列头筛选**:`ShowFilterButtons := True` 后列头出现 ▾,点开是 Excel 式的下拉:
  搜索框 + 逐值行数 + `(全选)` + `(空白)` + 确定/取消。候选与计数都取自**全部数据行**
  (不受本列自身筛选影响,否则勾掉一个值它的计数变 0、就再也判断不出该不该勾回来)。
  勾选状态按**值**记而不是按列表下标 —— 搜索框会 narrow 列表,按下标记账会把勾打到别的值上。
  取数用 `DistinctColumnValueCounts`
- **填充柄**:选区右下角的小方块,往下拖把选区的值铺开 ——
  单格复制、整数等差外推、其余按源区循环重复;`OnFillCells` 可接管做自定义序列。
  只做纵向:横向拖柄少见得多,而半成品的可供性比没有更糟。
  `ReadOnly` 下柄不出现;逐格/逐列只读的目标格被跳过(位置阶梯不乱)
- **列宽/列序**:拖列头右边缘改宽(右侧冻结列拖左边缘);拖列头本体换位(需 `hoDrag` + `coDraggable`,位移超阈值才生效)。
  列的 `Position` 是它在屏幕上的位置,下标仍是它的身份:单元格、`Cells[]`、各事件的列参数都按下标,
  换位不搬数据。换位后方向键、Tab、Home/End、`LeftCol`、选区、复制粘贴、填充柄、查找替换都按屏幕次序走;
  `Selection` 的 `Left` / `Right` 是屏幕两头那两列的下标(可能 `Left > Right`)。
  列只能在自己的冻结带(左固定 / 正文 / 右冻结)和自己的分组表头里换位,`MoveColumn` 同样;
  拖不过去的位置不触发 `OnColumnMove`。CSV / HTML 导出仍按下标顺序,保证 CSV 往返不变
- **分组**:`GroupByColumn(列)`,多级用 `GroupByColumns([地区列, 城市列])`(从外到内)。双击分组行或点它的展开符号
  折叠/展开,光标也能停在分组行上用键盘展开折叠。见下面《分组与汇总》
  设计期在列上设 `GroupIndex` / `GroupDirection` 也行,存进窗体
- **树形列**:`TreeColumn` 指定一列画成树,层级由 `OnGetNodeLevel` 给。见下面《树形列》
- **版式持久化**:`SaveLayoutToString` / `LoadLayoutFromString` 把列宽、列序、
  可见性、排序键、四向冻结数存成一个字符串;存到哪由宿主决定。
  读回来是**全有或全无**:版本认不出、字段不是数字、列数对不上,一律返回 False
  且**一点不改**现状 —— 半套版式比完全不还原更难排查。
  **不含行高与筛选**:行高可以有 RowCount 那么多条(那是数据不是版式);
  筛选是"此刻想看什么",不该被版式一并复活。
  4.0 起分过组的表格(现在分着,或者分过又取消了)存的版式串头是 `TYGRIDLAYOUT/2`,还带分组:每个分组列的
  层级和方向,以及哪些组折叠着(包括此刻被筛掉、看不到的组);`GroupsExpandedLevels` >= 0 时还带上哪些组展开着。
  载入后,版式里记着的组不管是当时就在、数据后来才填进来、还是筛选放开后才出现,都照记下的状态;没记着的组
  照 `GroupsExpandedLevels`。组键里有 `|`、`,`、`:` 也照样存得下。从没分过组的表格存的仍是 `TYGRIDLAYOUT/1`,
  和 3.x 存的一字不差,3.x 也读得了。`TYGRIDLAYOUT/1` 的串照样能读,读它时分组不动。`SaveToStream` 的全状态里
  带的就是这个版式串
- **排序模式**:`SortMode` 默认 `gsmDisplay`(只换显示序,数据不动)。
  设成 `gsmData` 后,排序会像 Excel 那样**真的把数据换位置**(文字、逐格属性、
  行高一起搬),排完显示序 == 数据序 —— 于是"排过序就不让合并/不让拖行"那几条
  限制自动解除。有筛选/分组/虚拟数据源时自动退回 `gsmDisplay` 的行为
  (被筛掉的行一起搬 = 数据损坏;虚拟源下控件根本不持有数据)。
  物理排序**是可撤销的**,一次 Ctrl+Z 退回排序前 —— 这也是它必须建立在撤销之上的原因
- **撤销 / 重做**:`Undo` / `Redo` / `CanUndo` / `CanRedo` / `ClearUndo` / `UndoLimit`
  (默认 100 条,0 = 关掉;调低时当场丢掉最老的几条)。Ctrl+Z / Ctrl+Y 已接在键盘上。
  **退回来的不只是文字**:底色、文字色、只读、合并跨度、行高、整表清空
  都一起退回原状 —— 否则撤销之后会得到一个**从未存在过的状态**
  (文字回来了、涂的颜色留在别处)。
  做法是每种存储各有一个记录点,而不是给每个功能各写一段:
  改数据走 `SetCells`,行数走 `SetRowCount`,行高走 `SetRowHeights`,
  逐格属性走属性存储的"即将改动"通知。**所有**改这些东西的路径都得经过它们。
  **一次批量操作 = 一条记录**:事务边界直接用 `BeginUpdate`/`EndUpdate` ——
  凡是值得"一次重画"的批量操作,也正是值得"一次撤销"的操作。
  粘贴一片、剪切一片、一次插/删多行、导入一份 CSV,都是**按一次** Ctrl+Z 全退回。
  单条记录过大(往十万行灌数据那种)时**整条作废并清空栈**:
  半条撤销记录还原出来是一张四不像的表,比"这一步撤销不了"危险得多。
  唯一不进撤销栈的是排序键与筛选条件 —— 那是"我此刻想怎么看",不是数据
- **编辑器微调**:列上的 `DropDownWidth` 单独放宽 `gekPickList` 的下拉(0 = 跟列宽);
  `OnGetEditorProp` 在编辑器建好之后、交回调用方之前触发,拿到的是真正那个控件 ——
  想改字体/限长/宽度都来得及,不必为了一点微调去写整个 `OnCreateEditLink`
- **行拖动**:在**行头槽**里按下并拖过阈值即可重排行(与列头拖列对称;
  单元格上是框选,不抢那个手势;行高分隔线优先)。`OnRowMove` 可否决。
  排过序/分过组/藏过行时**拖不动** —— 显示序不是数据序时,把行拖到某个屏幕位置
  没有意义,松手排序就会把它放回去
- **合并**:`MergeSelection` 由网格自己从选区算跨度。宿主**别**自己算 ——
  选区矩形活在显示序空间,而 `Selection` 给的是数据行坐标,两者之差不是"几行"
  (排过序的表上这么算会吞掉几十行,真实发生过)。
  合并块记的是一段**数据行**,只在这段行连续升序显示时成立;排序打散它时它自动失效,排回来又恢复。
  列同理:跨的是一段列下标,这几列被拖开或换了先后就失效,拖回来又恢复
- **合并**:`MergeCells(列, 行, 跨列, 跨行)`;基准格跨满整区,被覆盖格无矩形,点区内任意处都归基准格
- **行列增删**:`InsertRow` / `DeleteRow` / `InsertColumn` / `DeleteColumn`,内容随之整体搬移。增删列时,按列号记的状态跟着各自的列走 —— 排序键、分组列、`TreeColumn`、`HeaderGroups`、`AutoSizeIndex`、光标与选区锚点;删掉的那一列上的排序和分组随之取消
- **清空**:分**结构**与**内容**两类,名字必须分得开 ——
  `ClearRows` / `ClearCols`(无参,返回是否真清了什么)删掉全部行/列,与 LCL 同义;
  `ClearRowContents(起, 几行)` / `ClearColContents(起, 几列)` 只把一片格子写空,行列还在
  (它们从前叫 `ClearRows` / `ClearCols` —— 同名反义)
- **自动适宽**:`AutoFitColumn(列)` 取表头与**已写入**单元格里最宽的;只量写过的格,百万行空表也不扫全表。`AutoSizeColumns` 对所有可见列各做一次(LCL 的同名方法)
- **查找/替换**:`FindNext` / `ReplaceCells`,按**显示序**从光标之后**环绕**查找,隐藏列不查不换;替换跳过只读格,`ReadOnly` 的表一格不换。单次替换(`AAll = False`)换的是光标之后的下一处,光标随之移过去,连着调用就一处处往下换
- **HTML 导出**:`SaveToHTMLText/File`,特殊字符转义,同样走显示序
- **CSV**:`SaveToCSVText/File/Stream`、`LoadFromCSVText/File/Stream`。含分隔符/引号/换行的字段自动加引号。
  表头行**两边都可关**(`AWriteTitles` / `AUseTitles`,默认开)—— 对应 LCL 的
  `WriteTitles` / `UseTitles`,无表头的分片文件不会再被吃掉第一条记录。
  替换载入(`AAppend = False`)换掉的是整张表:旧的合并、只读格、隐藏行、行高一并清掉,
  多出 CSV 字段数的列删掉(与 LCL 相同);追加载入什么都不动
- **全状态流**:`SaveToStream` / `LoadFromStream` 存的是**整张表** —— 结构(行数、
  列宽/可见性/列序、冻结数)+ 内容(按数据行序,被筛掉的行也在里面)+ 位置
  (光标、滚动、选区)。**不含**逐格颜色/批注/只读/合并(与 LCL 默认的
  `SaveOptions` 一致)。喂进来的流认不出格式会**抛异常**而不是回退去当 CSV 读
- **编辑**:`F2` 或双击进入;`Delete` / `Backspace` 也进入,但先把格子清空(与 LCL 相同,`Esc` 还原原文);`Enter` 提交、`Esc` 丢弃;**光标一动就先自动提交**。编辑器自己不用的 `↑`/`↓`(单行文本框就不用)提交并移到上一行/下一行,焦点回到网格;校验没过就留在编辑器里。下拉选取格在列表收起时也是这样,不会拿 `↑`/`↓` 去换选项(`Alt+↓` 或 `F4` 展开列表,展开后 `↑`/`↓` 归列表);选中即提交,焦点同样回到网格
- **编辑器常开**(`Options` 里的 `goAlwaysShowEditor`,出厂关):网格拿着焦点时,光标所在的格一直开着编辑器,不用先按 `F2`、双击或敲第一个字。光标走到哪,编辑器跟到哪(方向键、`Tab`、`Enter`、点击、代码里改 `Row` / `Col` 都算);`Esc` 丢掉刚敲的内容,编辑器留在原格、重新显示格子的值。编辑器里的文字两头接着走格:光标在文字开头按 `←` / `Home`、在末尾按 `→` / `End`(整段选中时两头都算)移到相邻的格,`Ctrl+Home` / `Ctrl+End` 和 `PageUp` / `PageDown` 照网格自己的规矩走;文字中间的方向键还是编辑器自己的。
  - 开不了编辑器的格就不开:整表只读(`ReadOnly`,即去掉 `goEditing`)、只读的列或格、`OnCanEditCell` 拒绝的格;勾选框、星级、取色这三种本来就没有常驻编辑器(点一下就切换或弹对话框),光标停在上面时也不开。
  - 不抢焦点:焦点在网格外时什么都不开,改 `Options`、改 `Row` 也一样;焦点离开网格时编辑照常提交并关闭,焦点回来再打开。
  - 省略号格(`gekEllipsis`)的编辑器让出右边的 `…` 按钮,常开时这个按钮照样点得到。
  - `TTyDrawGrid` 没有光标也没有编辑器,这一位在它上面不起作用(`goEditing`、`goTabs` 同理)。
- 光标走出视口时视口自动跟随(最小移动量)

## 主题 token

`GetStyleTypeKey` 返回 **`'TyGrid'`**。网格自成一套键,**不借用树/列表的键** —— 借来的键在外观主题层
够不着,而且改它会波及那些控件。

`TTyDrawGrid` 与 `TTyStringGrid` **都不重写** `GetStyleTypeKey`,三个类一律解析 `TyGrid` 及下面这套
子部件键。这个"借用"是对的:它们是同一个网格的三层能力切片,画的是同一批部件,拆成三个键只会逼着
皮肤把同一套规则抄三遍。

下面每个键都是绘制路径**真的会解析**的(解析时**带上本控件的 `StyleClass`**,所以 `TyGridCell.compact`
这类变体在子部件上一样管用):

```
TyGrid                      整体表面 / 边框 / 字体
TyGridCell                  正文单元格(:hover / :selected)
TyGridCellSelectedHover     选中且鼠标在上面的格
TyGridCellSorted            排序列的正文底色(默认不上色)
TyGridCellAlt               斑马纹的隔行底色(AlternateRows)
TyGridCellSelectedInactive  失焦时的选区底色(HideSelectionWhenInactive)—— 独立的键,
                            不写成 TyGridCell:selected:disabled,因为一个选择器只认一个 :state
TyGridActiveCell            焦点格(光标所在)—— 整行选中模式下靠它看出光标在哪一格
TyGridCellMarked            选区盖在"用户显式指定了底色"的格上时用的半透明层
TyGridFixed                 冻结区(固定行列)
TyGridIndicator             行头 / 行号槽
TyGridIndicatorActive       光标所在行的行号
TyGridHeader                列头带
TyGridHeaderSection         列头分段(:hover / :selected / :active)
                            :active = 被按住的那一段,只在 goHeaderPushedLook 开着时解析。
                            **它不吃控件级的按下态**:CurrentStates 是整个表格的状态,
                            鼠标在表里任何地方按下都会带上 tysActive,若不剔掉,随便点一下
                            正文就会让整条列头换底(RenderHeaderSections 里显式减掉了它)。
                            控件级的悬停同样减掉::hover 只给 hoHotTrack 判定的那一段。
TyGridHeaderSorted          正在排序的那一段(默认不上色)
TyGridHeaderFiltered        正在筛选的那一段(默认不上色)
TyGridHeaderGroup           分组表头带(横跨若干列的上层标题)
TyGridFilterRow             内嵌筛选行的底色与文字色
TyGridLine                  格线(读 background)
TyGridSelectionFrame        选区外框 + 填充柄(color: 是柄的描边色)
TyGridGroupRow              分组行的底色与文字色(折叠三角也用这个文字色)
TyGridGroupFooter           组尾行(GroupFooters)的底色与文字色
TyGridGroupPanel            分组面板(ShowGroupPanel)的底色、提示文字色、底边线色
TyGridGroupChip             分组面板里的标签(:hover;按住或拖着时 :active)
TyGridSummaryRow            汇总带的文字色与字体(带底走 FillRegion 的同一个键)
TyGridCheckBox              勾选框单元格(:selected = 已勾选)
TyGridProgress / TyGridProgressFill   进度条单元格的槽与填充
TyGridRating                评分单元格里**已评**的星(读 color)
TyGridRatingEmpty           评分单元格里**未评**的空星(读 color)—— 配成淡色,
                            用户才看得出"第 5 颗还能点"
TyGridHyperlink             gcdHyperlink 单元格的链接文字色
TyGridCommentMark           批注格右上角那个小三角的颜色
TyGridButton                按钮单元格(:hover / :active)
```

这些键的颜色和字体都来自 `--grid-*` 令牌,皮肤可以设令牌也可以直接写规则。单个表格在
`StyleOverride` 里写同样的名字。表格线、表头分隔线、排序标记、悬停范围、焦点框、冻结线和阴影
也都有令牌,完整列表见 [tycss 参考 §3.7](../tycss-reference.md#37-数据表格)。树形列的线和展开符号用
`--grid-tree-*`,组尾行用 `--grid-group-footer-*`,见下面《树形列》《分组与汇总》。

正文悬停范围由 `--grid-hover` 控制，支持 `cell`、`row`、`column`、`cross` 和 `none`。
也可以在代码中设置 `Grid.StyleOverride := '--grid-hover: none';`，或将这条声明追加到已有的 `StyleOverride`。
`none` 会关闭普通单元格和按钮单元格的悬停样式。列头分段高亮由 `Header.Options` 中的 `hoHotTrack` 控制。

基层(`themes/light.tycss`)已给全套键,所以**新皮肤一条网格规则都不写也能正常显示**。

> **`TyGridGroupRow` / `TyGridSummaryRow` 现在真的被定义了。** 这两个键网格从支持分组那天起就在解析,
> 但**没有任何主题定义过它们**,于是解析出一个空样式:分组带/汇总带根本不铺底,文字色也只能回落去借
> 网格外框的颜色。现在 `themes/light.tycss` 把这件事**写出来**了,而不是留给一次静默回落。
> 两条规则目前都写成 `background: none` —— 这是**刻意保持现状**(给它们上惯例的 chrome 色调是外观变更,
> 而那一轮是纯粹的可主题化重构);皮肤想要那层底色,自己写 `background: var(--surface-chrome)` 即可。
> 字体一律不声明(与 `TyGridCell` 一致),两条带因此跟着网格自身的字体走;但**只要皮肤声明了**
> `font-name` / `font-size` / `font-weight`,两个键都会读。
> 汇总带上方的线用 `--grid-footer-rule-width` 和 `--grid-footer-rule-color`。

## 能力一览

### 外观
- 逐格外观钩子 `OnGetCellStyle`(底色 / 文字色 / 字体 / 两轴对齐,一个钩子全包)
- 逐格**持久**外观 `CellColors[c,r]` / `CellTextColors[c,r]` / `SetRowColor`
  —— 与钩子的区别是它落盘:用户手工涂黄的格,存下来还得是黄的
- 逐格边框 `OnGetCellBorder`(四支笔各自可开可关)—— 报表的分区块粗线、小计行双线
- 斑马纹 `AlternateRows`(按**显示行号**取奇偶,排序筛选后条纹仍然隔行)
- 行号 `ShowRowNumbers`(画在行头槽里,按**显示序** —— 排序后屏幕第一行仍是 1)
- 焦点格与选区区分(`TyGridActiveCell`)
- 格线 `GridLineStyle`(none / 只横 / 只竖 / 全)+ `GridLineWidth`。保持默认值(`glsBoth`、`1`)时由主题的 `--grid-line-*` 决定
  —— 线**不占布局像素**,压在边界上,列宽不因线变粗而挪位
  —— ⚠ **与 LCL 同名不同义**:LCL 的 `TCustomGrid.GridLineStyle` 是 `TPenStyle`
  (`psSolid` / `psDash` / `psDot`,即线**怎么画**);这里是线**画哪几轴**。
  故意保留这处分歧:两边枚举类型不同,移植过来的 `:= psDash` 一律**编译不过**,
  不会像别的同名冲突那样悄悄跑错;而这个属性已经流进了 .lfm,改名要拿"零安全收益"
  去换掉所有现存窗体。虚线格线是**功能请求**,不是改名 —— 格线现在是 BGRA 上的
  `FillRect`,根本没有笔。
- 表头自绘钩子 `OnGetHeaderStyle`;列头图标走 `TTyGridColumn.ImageIndex` + `Images`,
  `Header.Images` 有货时**它优先**(覆盖关系,与 `TTyListView` 同一套规则)
- 逐列的外观:`TTyGridColumn.Color`(整列底色)、`Layout`(整列**垂直**对齐;
  `Alignment` 管水平)。这两个都能在设计器里设 —— 从前只能写 `OnGetCellStyle` 事件代码
- 逐列的文字(VCL / LCL 的 `TColumn.Font`、`Title.Font`):`TextColor`(0 = 跟主题)和 `FontStyle`(在主题字重上加粗、斜体、下划线、删除线)管这一列的格子,`TitleTextColor` 和 `TitleFontStyle` 管这一列的标题。它们是单元格和表头样式上的一层:斑马纹、列底色之后,行色、逐格色、`OnGetCellStyle` 之前;选中的格子照样换成选区的文字色;标题的悬停、按下、排序、筛选样子之后,`OnGetHeaderStyle` 仍然说了算。不设的时候什么都不写进窗体文件

### 表头
- 分组表头 `HeaderGroups`(横跨若干相邻列的上层标题)+ `GroupHeaderHeight`
- 排序/筛选按钮**只在叶子级** —— 点分组标题不会把下面某一列排序掉
- 拖列宽 / 拖动重排 / 双击分隔线自适应列宽
- `hoHotTrack` 会让鼠标底下那一段列头点亮(主题键 `TyGridHeaderSection:hover`)。
  这个标志一直是 published 的,而网格从前**根本没读过它**
- 正在过滤的列漏斗**点亮**;多列排序时表头显示顺位徽标

### 数据与交互
- **行为开关总入口** `Options`(`TTyGridOptions`,对标 LCL `TCustomGrid.Options`):
  改行高 / 拖行 / 拖选 / Tab 走格 / 双击适宽 / 冻结列改宽 / 逐格提示 /
  截断提示 / 省略号 / 整行高亮 / 滚动带光标 / 点半露格不滚,一处全在。
  其中一半的位是 `GridLineStyle`、`Header.Options`、`ReadOnly`、`SelectionMode`、
  `ShowRowNumbers` 的**视图**(两边同步,不是第二份存储)——
  见下面《`Options` 与 LCL 标志对照》
- 多列排序:`SortByColumn` 单列、`AddSortColumn` 追加次级列(Shift+点列头)
- 排序方式**跟着列走**(`TTyGridColumn.SortKind`:文本 / 数值 / 日期)
- 排序细则:`BlanksPosition`(空值排前/后,**翻方向时位置不变**)、
  `SortIgnoreCase`、`OnCanSort`(接服务端排序)。`SortKind`、`BlanksPosition`、`SortIgnoreCase`
  和列的 `SortKind` 改了,当前的排序立刻按新规则重排
- 过滤:条件类型化(包含 / 等于 / 开头是 / 结尾是 / > >= < <=)
  `SetColumnFilterEx`;`ColumnIsFiltered` / `FilteredRowCount`
- 分组、组小计、组尾行,按宿主给的键分组:见下面《分组与汇总》
- **列**的显式隐藏 `HideColumn` / `ShowColumn` / `IsHiddenColumn`
  —— 隐藏列不占宽度、不被绘制、光标也不会停上去;藏起光标所在的列(或正在编辑的列)时,
  编辑先提交,光标移到右边下一个可见列,右边没有就移到左边
- 行的显式隐藏 `HideRow` / `UnHideRow` / `NumHiddenRows`
  —— 与过滤是**两回事**:过滤是条件,隐藏是事实,`ClearFilters` 不会把它放出来
- 批量:`InsertRows` / `RemoveRows` / `InsertCols` / `RemoveCols` /
  `MoveRow` / `SwapRows` / `MoveColumn`
- 每格一个对象槽 `Objects[c, r]`,以及整列/整行的 `TStrings` 活视图
  `Cols[c]` / `Rows[r]`(可赋值)—— 见下面《对象槽与整行整列赋值》
- 剪贴板:复制 / 剪切 / **智能粘贴**(按剪贴板块大小自动扩行扩列),
  事件族 `OnClipboardCopy/Paste` / `OnBeforePasteCell` / `OnAfterPasteCell`
- CSV 往返(引号内的换行不会串数据)。可选项对标 LCL:
  `AWriteTitles` / `AUseTitles`(表头行可有可无)、
  `AVisibleColumnsOnly`(**跳过隐藏列** —— 用户藏起来的列不该被导出去)、
  `ASkipEmptyLines`(空行不再变成幻影空行)。后两个默认关,保持既有行为
- 整表持久化:`SaveToStream` / `LoadFromStream` 与 `SaveToFile` / `LoadFromFile`
  存的是**整张表**(结构 + 内容 + 光标/选区/滚动位置);只要 CSV 请用
  `SaveToCSVStream` / `LoadFromCSVStream`
- `Clear` = 行、列、内容一起没(LCL 语义)。只清内容请用 `ClearCells`;
  只清一段用 `ClearRowContents` / `ClearColContents`
- `HideSortArrow` 只熄掉表头的排序指示器,**一行都不重排** ——
  接服务端排序时用它;`ClearSortColumns` 与 `SortByColumn(-1)` 会把顺序退回去
- 逐列勾选词汇 `TTyGridColumn.ValueChecked` / `ValueUnchecked`:
  一张 `'Y'`/`'N'` 的表被点一下勾选框,从前会被写进一个 `'1'` ——
  宿主的数据词汇被控件换掉了。两个都留空时行为与从前逐字节相同
- 本地化真值词 `TyGridCheckedWord`(单元级全局):出厂是哨兵
  `TyGridCheckedWordFollowRs` = 判定时**实时**读 `rsGridCheckedWord`(zh_CN 目录给
  `是`,**目录晚于单元初始化装载也生效** —— 从前 initialization 里的一份拷贝把这条
  契约废掉了,拷到的永远是英文);赋值即 override,空串 = 明确禁用。
  通用真值 `1`/`true`/`yes`/`y` 永远认

### 选择
- `SelectAll` / `SelectRange` / `SelectRows` / `ClearSelection` /
  `Selection`(**可读可写**:存下来的矩形直接赋回去即可恢复;全负矩形 = 取消选区,
  与 LCL 一致)/ `SelectedCellCount` + `OnSelectionChanged`(鼠标、键盘改了选区都会触发)
- 离散多选(Ctrl+点)、拖选、`SelectionMode`(格 / 行 / 列)
- 离散多选**能枚举**了:`SelectedRangeCount` / `SelectedRange[i]` / `HasMultiSelection`
  (索引 0 恒为活动矩形)。从前对外只有 `Selection`,而它只给最后那一块 ——
  宿主遍历"选区"会静默丢掉前面几片
- `ClearSelections` 是 `ClearSelection` 的 LCL 拼法(复数),同义
- 选区聚合 `SelectionSum` / `Avg` / `Min` / `Max`(非数值格跳过)
- 给整个选区上色:`SetSelectionColor` / `SetSelectionTextColor`(传 0 = 清除,
  返回改了几格)。**别自己写循环** —— 遍历选区要走显示序、跳过分组行、按数据行
  寻址(排序筛选之后颜色才跟着数据走),而且整批必须算**一次**操作,
  否则撤销是一格一格退的。这两个函数把这些都包好了

### 内嵌筛选行
- `ShowFilterRow` 打开列头下面那条带,每列一个输入位;`FilterRowHeight`(0 = 跟列头同高)
- 表达式:`>100` `>=100` `<5` `<=5` `<>x` `=x` · `a..b` 闭区间 · 其余是包含(不区分大小写)
  · `;` 分隔的多个条件之间是 **OR**(列与列之间仍是 AND)
- 半截输入(`>`、`..`、`10..`)一律**不过滤** —— 用户正打到一半时不该把整列筛没
- 输入即筛(防抖),回车立刻生效,Esc 放弃这次修改;`SetFilterText` / `FilterText` 供代码使用
- 它是**自己一条带,不是数据行** —— 行数、寻址、导出都不把它算进去
- 筛选位用的是**独立于单元格编辑器**的那个控件:两者的提交去向完全不同,
  让一个控件服务两种语义正是本控件出过事的地方

### 树形单元格
- 树形列:缩进、展开符号、树线,按树排序和筛选,按需加载子节点。见下面《树形列》
- 节点图标、三态勾选框(父节点跟着孩子走)、父行小计(画在父行上,或者每个父节点一行尾行)

### 编辑
- 列级声明:`EditorKind` / `ReadOnly` / `PickList` / `Aggregate` / `AggregateFormat` / `Format` /
  `ValidChars` / `MaxEditLength` / `MinValue` / `MaxValue` / `EditMask`
  —— **设计期配好列,不用接任何事件**
- 内建编辑器(`TTyGridEditorKind`):文本 / 数值 / **微调** / **滑动条** / 下拉 /
  日历 / **时间** / 取色 / 勾选框 / **星级**(点第几颗就是几分,不弹编辑器)/
  **多行** / **掩码** / **密码** / **带计算器的数值**
  —— 全是把库里**现成的控件**接进来(`TTySpinEdit` / `TTyTrackBar` / `TTyMemo` /
  `TTyMaskEdit` / `TTyCalcEdit` / `TTyDateTimePicker`),不另造一套。
  另有列级 `CharCase`(输入强制大小写)。
- 走 `OnCreateEditLink` 的:省略号按钮弹任意对话框、子表格、图片选择器 ——
  这些的"编辑器"本体是宿主的业务 UI,内建反而限制人
- 逐格 `CellReadOnly[c,r]`
- 键盘手感:直接敲字进编辑(这一笔即第一个字符,各编辑器按自己的规矩接:微调只收数字、
  掩码填进第一个空位、日期时间从第一个字段输起、下拉按首字母选中;经 `OnCreateEditLink`
  接入的宿主编辑器收不到这一笔)、Enter 向下、Tab 按格推进折行
- 输入约束按键级过滤(非法字符**连编辑都不进**)
- 宿主自带编辑器:`OnCreateEditLink` + `TTyGridEditLink`
- 单元格类型:文本 / 数值 / 下拉 / 日期 / 颜色 / 勾选框 / 进度条 / 评分 / 图片 / 按钮
  —— **显示**方式(`TTyGridCellDisplay`)与**编辑**方式(`TTyGridEditorKind`)正交:
  一列可以显示成进度条、双击仍按数值编辑;`gcdColor` 把 `#RRGGBB` 画成色块
  (从前只有 `gekColor` 编辑器、没有显示侧,那一列看起来就是一串没格式化的脏数据)
- 换行 `WordWrap` + `OnGetCellWordWrap`;行高三件套(可写 `RowHeights[]`、
  拖行分隔线、`AutoFitRow` / `AutoFitRows`)+ 全局上下限

### 视口
- `OnTopLeftChanged` —— 视口左上角换格时触发。在此之前网格**没有任何**滚动通知,
  两个表格同步滚动 / 按可视窗口取数 / 记住滚到哪儿都只能轮询
- 按**格**触发而不按像素:我们是平滑的像素滚动,滚三个像素并不换行

### 只重画改了的格(#255,3.0.5)

数据在宿主手里的表格(`TTyDrawGrid` 靠 `OnGetCellText` 取数),表格不知道哪一格的内容变了,
以前只能 `Invalidate`,视野里每一格都重画一遍。现在可以只点名变了的那几格:

```pascal
Grid.InvalidateCell(Col, Row);                 // 一格
Grid.InvalidateRow(Row);                       // 一整行
Grid.InvalidateCol(Col);                       // 一整列
Grid.InvalidateRange(Rect(c1, r1, c2, r2));    // 一块,四个数都算在内,写反了也行
```

名字和含义与 LCL 的 `TCustomGrid` 一致,都是 public 方法。

- `Col` 是列下标,`Row` 是**数据行号**(和 `OnGetCellText`、`Cells[列, 行]` 里的一样)。
  排过序、筛过之后这一行显示在哪儿,表格自己去找
- 和 `Invalidate` 一样只是提出要求,真正的绘制在下一次绘制消息里;一帧里点名多少次都只画一次。
  要马上上屏就接着调 `Update`
- 不在视野里的格什么也不做;列号、行号超出范围直接忽略,不报错
- 画出来的结果和整表重画逐像素相同(半透明的主题也一样:那一格先清空再画)
- 下面几种情况会自动改成整表重画,调用方不用判断:表格还没画过第一帧,或者画面本来就已经
  作废(刚换过主题、改过尺寸、调过 `Invalidate`);在 `BeginUpdate` … `EndUpdate` 之间;
  一帧里点名超过 64 处;表里有跨行合并的格
- `TTyStringGrid` 的 `Cells[列, 行] := …` 和以前一样是整表重画 —— 汇总行、别的格的样式都可能
  跟着这个值变。这四个方法在它身上也能用,适合值没动、只是显示变了的场合
  (比如 `OnGetFormat`、`OnGetCellStyle` 依据的外部状态变了)

实测(真窗口,12 列 × 20 行,每帧只改一格):`Invalidate` 约 43 ms 一帧,向宿主要 240 次文字;
`InvalidateCell` 约 8 ms 一帧,只要 1 次。整行、整列也是 8 – 10 ms。

### 事件
单元格级鼠标(`OnClickCell` / `OnDblClickCell` / `OnRightClickCell` / `OnCanClickCell`)、
表头(`OnHeaderClick` / `OnHeaderRightClick` / `OnColumnMove`;`OnHeaderClick` 在同一段列头上按下再松开时触发,拖列、点筛选按钮都不算,列去掉 `coAllowClick` 也不触发)、
尺寸(`OnColumnSizing` / `OnEndColumnSize` / `OnRowSizing` / `OnEndRowSize`;`OnEnd…Size` 只在真的拖动过之后触发,在分隔线上点一下不算)、
内建控件(`OnCanToggleCheck` / `OnCheckBoxChange` / `OnCellButtonClick`)。

## 树形列

`TTyStringGrid` 可以把一列画成树:每行按层级缩进,有孩子的行前面画展开符号,折叠的节点藏起它下面的行。
树不存在表格里,每一行是第几级由宿主在 `OnGetNodeLevel` 里回答;数据带编号和父编号的,也可以交给表格按这两列建树(见下面《编号列和父编号列》)。

```pascal
Grid.TreeColumn := 0;
Grid.OnGetNodeLevel := @GridGetNodeLevel;

procedure TForm1.GridGetNodeLevel(Sender: TObject; ARow: Integer;
  var ALevel: Integer);
begin
  ALevel := FLevels[ARow];      // 0 是根
end;
```

### 层级怎么读

- 表格把所有行的层级读一遍,建成一份树的索引,之后都从索引里答。行数、单元格内容、显示顺序、
  `TreeColumn` 或两个树事件变了,索引作废,下次用到时再把每一行读一遍。所以 `OnGetNodeLevel` 要快,
  别在里面查数据库。
- 一行的父节点是它上面最近的、比它浅一级的行。比上一行深出不止一级的,按深一级算;负数按 0 算。
- 层级在表格外面变了(数据不在表格里),调 `TreeChanged`:重读层级、重排、重画。
- 没接 `OnGetHasChildren` 时,下面紧跟着更深一级的行就是有孩子,不用接这个事件也有展开符号。
  接了它就全听它的,`AHas` 进来是 `False`。还没加载孩子的节点可以在这里答 `True`。

### 编号列和父编号列

数据常常是一行一条记录,带自己的编号和父记录的编号,顺序也不定。这时不用写 `OnGetNodeLevel`:
设 `TreeKeyColumn`(编号在哪一列)和 `TreeParentColumn`(父编号在哪一列),表格自己按这两列的值找出每一行的父行和层级,
按树的顺序显示。行在数据里是什么顺序都行。

```pascal
Grid.TreeColumn := 1;           // 名称列画成树
Grid.TreeKeyColumn := 0;        // 编号
Grid.TreeParentColumn := 2;     // 父编号
```

- 比的是格子的文字(和筛选、排序读的一样,先问 `OnGetCellText`),原样比,区分大小写,不去空格。
- 父编号为空、找不到对应的行、或者就是自己的编号,这一行是根。
- 父子成环(A 的父是 B,B 的父是 A)时,环上的每一行都当作根显示,一行也不丢;挂在环上某一行下面的行照样在它下面。
- 两行编号相同时,孩子挂到数据里靠前的那一行下面。编号为空的行不能当谁的父行。
- 两个都设了才按编号建树,只设一个时照旧用 `OnGetNodeLevel`。
- 显示顺序是这片森林的先序:一行,然后它的整棵子树;同一个父行的孩子按数据顺序,排序时按排序键排(见下面《排序和筛选》)。
- 改了编号或父编号所在列的格子、增删行、搬行,树会重读、重排。折叠状态记在行上,跟着行走。
  改别的列的格子(编辑、勾选、粘贴)树不重读;编号要是 `OnGetCellText` 从别的列算出来的,改完调一次 `TreeChanged`。
  增删列时这两个属性跟着各自的列走,删掉的那一列就变回 -1。只是跟着列挪了位置,还是那棵树,节点的折叠状态不变;
  删掉的是其中一列,树就换了,节点按 `TreeExpandedLevels` 从头来。
- 节点查询(`NodeParent`、`NodeChildCount`、`NodeHasNextSibling`……)、筛选、折叠、按键都照常。`NodeHasNextSibling` 问的是数据顺序里后面还有没有同一个父行的行。
- 十万行、顺序打乱的数据,建树和排出显示顺序在本机约 0.4 秒,和行数大致成正比。

### 属性和事件

| 成员 | 类型 / 取值 | 默认 | 说明 |
|---|---|---|---|
| `TreeColumn` | `Integer` | `-1` | 画成树的列。-1 不画 |
| `TreeIndent` | `Integer` | `16` | 每级缩进,逻辑像素。展开符号画在本级的那一格缩进里 |
| `TreeFilterMode` | `tfmWithAncestors` / `tfmMatchOnly` / `tfmFullBranch` | `tfmWithAncestors` | 筛选时显示哪些行,见下面《排序和筛选》 |
| `TreeLines` | `tlTheme` / `tlNone` / `tlGuides` / `tlClassic` | `tlTheme` | 连线,见下面《树线和展开符号》 |
| `TreeExpander` | `teTheme` / `teChevron` / `tePlusMinus` | `teTheme` | 展开符号 |
| `ShowTreeButtons` | `Boolean` | `True` | 画不画展开符号 |
| `ShowTreeRoot` | `Boolean` | `True` | 根层画不画展开符号、占不占缩进 |
| `TreeKeyColumn` / `TreeParentColumn` | `Integer` | `-1` | 编号列和父编号列。两个都设了就按它们建树,见上面《编号列和父编号列》 |
| `TreeExpandedLevels` | `Integer` | `-1` | 开头展开几层:层级小于它的节点一开始展开,其余一开始折叠。0 = 全部折叠,-1 = 全部展开。见下面《展开和折叠》 |
| `TreeImages` | `TCustomImageList` | `nil` | 节点图标从哪个图像列表取,见下面《节点图标》 |
| `TreeCheckBoxes` | `Boolean` | `False` | 每个节点一个勾选框,见下面《勾选框》 |
| `TreeSubtotals` | `gtsNone` / `gtsOnParent` / `gtsFooter` | `gtsNone` | 父节点显示子孙的汇总,见下面《父行小计》 |
| `OnGetNodeImage` | `(Sender: TObject; ARow: Integer; var AImageIndex: Integer; var AImageName: string)` | | 这一行的图标 |
| `OnNodeChecking` | `(Sender: TObject; ARow: Integer; var AAllow: Boolean)` | | 用户要切换这一行的勾选框了。`AAllow := False` 不让 |
| `OnNodeChecked` | `(Sender: TObject; ARow: Integer)` | | 用户切换了这一行的勾选框 |
| `OnGetNodeLevel` | `(Sender: TObject; ARow: Integer; var ALevel: Integer)` | | 这一行的层级 |
| `OnGetHasChildren` | `(Sender: TObject; ARow: Integer; var AHas: Boolean)` | | 这一行有没有孩子。可以不接 |
| `OnNodeExpanding` / `OnNodeCollapsing` | `(Sender: TObject; ARow: Integer; var AAllow: Boolean)` | | 节点要展开 / 折叠了。`AAllow := False` 不让 |
| `OnNodeExpanded` / `OnNodeCollapsed` | `(Sender: TObject; ARow: Integer)` | | 节点已经展开 / 折叠 |

`ARow` 和下面方法里的行号都是数据行,和 `Cells[列, 行]` 的一样。

### 方法

| 方法 | 说明 |
|---|---|
| `NodeLevelOf(行)` | 索引里的层级(按上面的规则修正过) |
| `NodeHasChildren(行)` | 有没有孩子 |
| `NodeParent(行)` | 父节点的行号。根是 -1,没有树形列时每行都是 -1 |
| `NodeChildCount(行)` | 直接孩子的个数(数据里的,不管显示没显示) |
| `NodeHasNextSibling(行)` | 数据里后面还有没有同一个父节点的行 |
| `TreeChanged` | 层级在表格外面变了:重读、重排、重画 |
| `NodeCollapsed(行)` | 这个节点折叠着没有 |
| `RowCollapsedByTree(行)` | 这一行是不是被某个祖先折叠藏起来了 |
| `ToggleNode(行)` | 切换 |
| `ExpandNode(行, ARecursive = False)` / `CollapseNode(行, ARecursive = False)` | 展开 / 折叠。`ARecursive` 连它下面的每个节点一起 |
| `ExpandNodesToLevel(ALevel)` | 层级小于 `ALevel` 的节点展开,其余折叠。0 = 全部折叠 |
| `ExpandAllNodes` / `CollapseAllNodes` | 全部展开 / 全部折叠 |
| `TreeContentLeft(列, 行)` / `TreeToggleRect(行)` | 文字的左边界、展开符号的点击矩形。宿主自绘或自己做命中时用,和表格画的是同一份 |
| `NodeChecked[行]` / `NodeCheckState[行]` | 节点的勾选状态,可读写。见下面《勾选框》 |
| `TreeCheckRect(行)` | 勾选框的点击矩形,只算看得见的那部分;没有勾选框时是空矩形 |
| `NodeImageIndex(行)` | 这一行画的是 `TreeImages` 的第几项,没有图标是 -1 |
| `NodeSubtotalValue(行, 列)` / `NodeSubtotalText(行, 列)` | 节点在这一列的小计的值 / 文字。注意参数顺序:行在前 |

### 展开和折叠

- 点展开符号,或者用下面的键。
- 状态真的变了的节点,先问 `OnNodeExpanding` / `OnNodeCollapsing`,再发 `OnNodeExpanded` / `OnNodeCollapsed`。
  不管是点的、按键、双击,还是调上面的方法,都一样。
- 一次调用改好几个节点时(`ExpandNodesToLevel`、`CollapseAllNodes`、`ARecursive`),被拒的节点不变,其余照做。
  `…ed` 事件在整次调用的显示顺序排好之后才发。
- 折叠状态记在节点自己那一行上:`InsertRow`、`DeleteRow`、`MoveRow`、物理排序、撤销、重做之后还在原来那个节点上。
- `TreeExpandedLevels` 定节点一开始的样子:设成 N,层级小于 N 的节点展开,N 级和更深的折叠(没有孩子的行没有这个状态;
  `--grid-tree-root: 0` 时根照旧永远展开)。0 = 全部折叠,-1(默认)= 全部展开。
  - 用户或代码展开、折叠过的节点(点、按键、双击、`ToggleNode`、`ExpandNode`、`CollapseAllNodes`……,
    要的就是它现在的样子也算)从此保持给它的样子;没人动过的节点一直按自己的层级来,
    所以后来插入的行、后来才有了孩子的行、层级改了的行,都按层级定。
    显示出来的行跟着变:比如设计期设了 `TreeExpandedLevels`,代码先设 `RowCount`、再往格子里写层级,
    写完显示的就是按层级折好的树,不会出现节点画成折叠、下面的行却还显示着的情况。
  - 一个节点有没有孩子:下面有行的就算有,不问 `OnGetHasChildren`;下面还没有行的(展开时才加载的那种)
    才问它,而且在表格本来就要问这一行的时候问(画到这一行、按键或代码要它的状态、`ExpandAllNodes`),
    不会每次重读树都把每一行问一遍。
  - 从头再来(每个节点都按层级)的时候:载入窗体、第一次设 `TreeColumn`、设 `TreeKeyColumn` / `TreeParentColumn`、
    设 `TreeExpandedLevels` 本身、行重新装进来(`RowCount` 从 0 起、`Clear`、导入 CSV)。树换到另一列不算,
    增删列让 `TreeKeyColumn` / `TreeParentColumn` 跟着列挪位置也不算。
  - 这是一开始的状态,不是一次折叠:不发 `OnNodeCollapsing` / `OnNodeCollapsed`,也不进撤销。
  - 运行时把它设回 -1,所有节点马上展开。
- 代码把光标放到折叠的节点下面(`Row := …`)时,表格从外到内展开它上面折叠的节点,照常发事件;被拒的话这一行就还藏着。
  被筛掉的行不会因此显示出来。
- 展开符号和树线按整个格子排,和文字一样。格子被冻结列遮住一部分时,只画露出来的部分,点被遮住的那部分什么也点不到。

| 键 | 作用 |
|---|---|
| `Alt+→` | 光标所在行的节点折叠着,就展开它 |
| `Alt+←` | 展开着就折叠;不能折叠时光标移到父节点 |
| 小键盘 `+` / `-` | 同 `Alt+→` / `Alt+←`。只在光标所在的格不能编辑时(表格 `ReadOnly`,或者这一格开不了编辑器)起作用,能编辑的格里照常输入 |
| 小键盘 `*` | 展开这个节点和它下面的所有节点。条件同上 |
| 双击树形格 | 格子不能编辑时折叠 / 展开;能编辑时照常进编辑 |

光标在哪一列都行。从右往左的布局里 `Alt+←` 和 `Alt+→` 对调。

### 按需加载

一开始只放第一层,孩子在节点第一次展开时再加。`OnNodeExpanding` 里可以往节点下面插行,
插完表格重读树,展开的还是这个节点。

```pascal
type
  TNodeInfo = class
    Level: Integer;
    HasKids, Loaded: Boolean;
  end;

// 层级和"有没有孩子"都从挂在行上的对象里读,插行、排序时它跟着行走
procedure TForm1.GridGetNodeLevel(Sender: TObject; ARow: Integer;
  var ALevel: Integer);
begin
  if Grid.Objects[0, ARow] <> nil then
    ALevel := TNodeInfo(Grid.Objects[0, ARow]).Level;
end;

procedure TForm1.GridGetHasChildren(Sender: TObject; ARow: Integer;
  var AHas: Boolean);
begin
  if Grid.Objects[0, ARow] <> nil then
    AHas := TNodeInfo(Grid.Objects[0, ARow]).HasKids;
end;

procedure TForm1.GridNodeExpanding(Sender: TObject; ARow: Integer;
  var AAllow: Boolean);
var
  info: TNodeInfo;
  kids: TStringList;
  i: Integer;
begin
  info := TNodeInfo(Grid.Objects[0, ARow]);
  if (info = nil) or info.Loaded then Exit;
  info.Loaded := True;
  kids := TStringList.Create;
  try
    LoadChildren(info, kids);     // 宿主自己的数据:名字 + TNodeInfo
    for i := kids.Count - 1 downto 0 do
    begin
      Grid.InsertRow(ARow + 1);
      Grid.Cells[0, ARow + 1] := kids[i];
      Grid.Objects[0, ARow + 1] := kids.Objects[i];
    end;
  finally
    kids.Free;
  end;
end;
```

第一层放好后调一次 `Grid.CollapseAllNodes`:表格里的节点默认是展开的,还没加载的节点要先折起来。
也可以一开始就设 `TreeExpandedLevels := 0`,之后插进来的行同样按层级折着。
`Objects` 不归表格管,`TNodeInfo` 由宿主释放。

### 排序和筛选

- 有树形列、没分组时,排序只在同一个父节点的孩子之间排(稳定排序),每个节点下面始终是它的整棵子树。
  没有排序键时按数据顺序。`SortMode = gsmData` 按这个顺序搬数据,层级要是从格子或 `Objects` 里读的,搬完树不变。
- 筛选时显示哪些行由 `TreeFilterMode` 决定:

| 取值 | 显示 |
|---|---|
| `tfmWithAncestors`(默认) | 符合条件的行,加上它们的每一级祖先(祖先本身不符合也显示) |
| `tfmMatchOnly` | 只有符合条件的行,各显示各的 |
| `tfmFullBranch` | 符合条件的行、它的祖先,以及它下面的所有行 |

  三种模式下,`HideRow` 藏起的行都不显示,折叠的节点照样藏着它下面的行。
- 底部汇总带统计所有通过筛选的数据行,折叠的节点下面的也算。

### 树线和展开符号

这几个令牌写在表格的 `StyleOverride` 里只管这一个表格,写在主题的 `:root` 里管所有表格。
默认跟树视图(`TTyTreeView`)一样:在每一套主题和皮肤下,树形列的连线、线型、展开符号和根层都和同一主题下的树视图画得一样。
基础主题里这几个令牌就写成树视图令牌的 `var()`,所以皮肤改了树视图,表格跟着变 —— 默认主题是引导线加三角,
`classic` 和 `xp` 皮肤是点线连线加方框 +/-。和树视图一样,根节点自己那一行不画线;
有下一个兄弟的根,它的竖线照样穿过它的子孙。要原来那样只画缩进和三角,设 `TreeLines := tlNone`。

| 令牌 | 取值 | 默认 | 属性 |
|---|---|---|---|
| `--grid-tree-lines` | `none` / `guides` / `classic` | 树视图的,`var(--treeview-lines)` | `TreeLines` |
| `--grid-tree-lines-style` | `solid` / `dotted` / `dashed` / 一到两个长度 | 树视图的,`var(--treeview-lines-style)` | |
| `--grid-tree-lines-color` | 颜色 | 树视图的线色:`--treeview-lines-color`,没设就是树视图的边框色 | |
| `--grid-tree-expander` | `chevron` / `plus-minus` | 树视图的,`var(--treeview-expander)` | `TreeExpander` |
| `--grid-tree-buttons` | `1` / `0` | `1` | `ShowTreeButtons` |
| `--grid-tree-root` | `1` / `0` | `1` | `ShowTreeRoot` |

```text
--grid-tree-lines: classic; --grid-tree-lines-style: dotted; --grid-tree-expander: plus-minus;
```

`--grid-tree-root: 0` 时根节点不画展开符号,也不占缩进,永远展开:代码、按键、双击都折不起来,也没有事件。
`--grid-tree-buttons: 0` 时不画展开符号,在原来画符号的地方点击什么也不做;缩进照留,按键和双击照样展开、折叠。

对象检查器里设的四个属性是这几个令牌的视图(和 `TTyToolBar.Display` 一个做法):设属性就是往表格自己的
`StyleOverride` 里写那个令牌,窗体文件里只存 `StyleOverride`,两边不会对不上。

- `TreeLines`(`tlTheme` / `tlNone` / `tlGuides` / `tlClassic`)和 `TreeExpander`(`teTheme` / `teChevron` / `tePlusMinus`):
  `tlTheme` / `teTheme` 是表格自己不说,用主题的;设回它就从 `StyleOverride` 里拿掉那条声明。读到的是表格自己 `StyleOverride` 里写的。
- `ShowTreeButtons`、`ShowTreeRoot`:读到的是当前生效的值(表格自己没写就是主题的)。设成主题本来给的值,表格自己的那条声明就拿掉。

```pascal
Grid.TreeLines := tlClassic;        // StyleOverride 里多一条 --grid-tree-lines: classic
Grid.TreeExpander := tePlusMinus;
Grid.ShowTreeRoot := False;         // --grid-tree-root: 0
Grid.TreeLines := tlTheme;          // 那条声明又拿掉了
```
各个取值的含义和树视图的 `--treeview-*` 一样,见 [tycss 参考 §3.7](../tycss-reference.md#37-数据表格)。

### 节点图标

`TreeImages` 设一个图像列表,`OnGetNodeImage` 告诉表格每一行显示列表里的哪一项:

```pascal
Grid.TreeImages := VirtualImageList1;
Grid.OnGetNodeImage := @GridGetNodeImage;

procedure TForm1.GridGetNodeImage(Sender: TObject; ARow: Integer;
  var AImageIndex: Integer; var AImageName: string);
begin
  if Grid.NodeChildCount(ARow) = 0 then
    AImageName := 'file'
  else if Grid.NodeCollapsed(ARow) then
    AImageName := 'folder'
  else
    AImageName := 'folder-open';
end;
```

- 图标画在展开符号(有勾选框时在勾选框)后面、文字前面。列表里有图像时,每个树形格都给图标留出位置,宽度是列表图像的宽度,文字往后让;
  这一行没给图标的,位置空着,同级的文字照样对齐。图标和文字之间隔开 `--treeview-icon-gap`(树视图的令牌,默认 2px)。
- 名字和序号都可以给:列表认得这个名字就用名字(列表重排之后还是那一个),否则用序号。`AImageIndex` 进来是 -1、`AImageName` 是空串,
  都不改就没有图标。
- 按当前的 DPI 画,大小是列表图像的宽度乘上缩放。字体图标(比如 `TTyVirtualImageList` 的 `IconFont`)用这一格文字的颜色画,
  选中的行跟着换成选中的文字色。
- 画到一行就问一次 `OnGetNodeImage`,所以图标可以跟着节点变,比如上面展开和折叠用两个图标。
- `NodeImageIndex(行)` 是这一行实际画的那一项,没有图标时是 -1。

### 勾选框

`TreeCheckBoxes := True` 给每个节点一个勾选框,画在展开符号后面,样子和树视图(`TTyTreeView`)的勾选框一样:
同一个主题键 `TyTreeCheckBox`,勾上时 `:active`,在选中的格子上 `:selected`,同样的大小。

- 父节点跟着孩子走:孩子都勾上就是勾上,都没勾就是没勾,不一样就是半选。勾上或者清掉一个父节点,它下面所有的行跟着勾上或者清掉。
- 点勾选框,或者按空格(光标所在的那一行),切换这个节点:勾上的清掉,没勾的和半选的勾上。点勾选框不挪光标、不进编辑,
  和点展开符号一样。光标所在的格子是能编辑的勾选框格(`gekCheckBox`)时,空格照旧切换那一格;只读的勾选框格切换不了,
  空格就切换节点。开了 `TreeCheckBoxes` 以后,
  空格不再用来开编辑器,敲别的字照样开。
- `OnNodeChecking` 先问,`AAllow := False` 就不切换;切换之后发一次 `OnNodeChecked`,`ARow` 是用户点的那一行,
  这时它的子孙和祖先都已经跟着变了。和树视图的 `OnChecking` / `OnChecked` 一样,一次切换只发一次,不为跟着变的每一行各发一次;
  代码改状态不发事件。
- 代码里用 `NodeChecked[行]`(只有勾上时是 `True`)和 `NodeCheckState[行]`(`cbUnchecked` / `cbChecked` / `cbGrayed`,
  和勾选框格的 `CellCheckState` 同一个类型)读写。给有孩子的节点写 `cbGrayed` 不起作用 —— 它的状态由孩子定;
  没有孩子的节点可以是半选,它的祖先也就跟着是半选。
- 状态记在行上:插行、删行、搬行、物理排序、撤销、重做之后还在原来那个节点上。切换本身不进撤销,和折叠一样。
- 新加的行在下一次用到状态时定下来:加在勾上的节点下面就是勾上(展开时才加载的孩子跟着父节点走),其余的没勾。
- 按编号列和父编号列建的树也一样;改了父编号,节点挪到新的父节点下面,新旧两个父节点都重新跟着孩子算。
  没有孩子了的父节点保留它最后的状态。
- 不显示勾选框时状态也在,`NodeChecked` 照样能读写。
- `TreeCheckRect(行)` 是勾选框的点击矩形(只算看得见的那部分),宿主自己做命中时用。

### 父行小计

`TreeSubtotals` 让父节点显示它下面各行的汇总。汇总方式用列的 `Aggregate`(或 `SetColumnAggregate`),
和底部汇总带、分组小计是同一份设置,写法也一样(`AggregateFormat`,见《分组与汇总》的《汇总方式》)。

| 取值 | 效果 |
|---|---|
| `gtsNone`(默认) | 不显示 |
| `gtsOnParent` | 父行在设了汇总方式的每一列里画它所有子孙的汇总,代替格子里的值 |
| `gtsFooter` | 每个展开的父节点,在它最后一个子孙后面加一行尾行,汇总画在各自的列下面 |

```pascal
Grid.SetColumnAggregate(colAmount, gagSum);
TTyGridColumn(Grid.Header.Columns.Items[colAmount]).AggregateFormat := '#,##0.00';
Grid.TreeSubtotals := gtsOnParent;
```

- 算的是这个节点所有子孙格子里的值,中间几级父行自己格子里的值也算(`gtsOnParent` 下那些格子画的是它们自己的小计,
  但汇总读的是值)。所以父行的格子一般留空。被筛掉的行、`HideRow` 藏起的行不算,折叠的节点下面的照算 ——
  和底部汇总带数的是同一批行。
- `gtsOnParent` 只改画出来的文字,格子的值不变:编辑、复制、导出、筛选看到的都是值。树形列不换(那是节点的名字),
  没设汇总方式的列不换,没有孩子的行画它自己的值;孩子全被筛掉或藏起的父行也画自己的值(没有可汇总的行,和这时不加尾行一样)。
- 排序按画出来的排(#368):`gtsOnParent` 时，按一列排序，父行在这一列显示小计的，就用小计和兄弟比 ——
  按数值排的列比小计的值(`gagCustom` 比 `OnAggregate` 给的 `AValue`),别的列比画出来的文字(`AggregateFormat`、
  前缀、`OnGetGroupFooterText` 都算在内)。叶子行、画自己的值的父行照旧比格子里的值;空值照旧不论升降序都排在 `BlanksPosition` 那头;
  `OnCompareCells` 照旧先问(它拿到的是行号，要按小计比就自己读 `NodeSubtotalValue`)。切换 `TreeSubtotals`、改汇总方式会重新排;
  改格子不重排，和普通排序一样。尾行模式(`gtsFooter`)父行画的是自己的值，按格子排。
- 尾行和组尾行一个样子,用同一个主题键 `TyGridGroupFooter` 和同一组令牌 `--grid-group-footer-*`。顶上那条线从这个节点的展开符号那一格之后开始。
  树线从线的左边穿过尾行:祖先的引导线照画,`classic` 下这个节点后面还有兄弟时,它那一级的竖线也接着往下;它自己孩子的引导线到最后一个孩子为止。
- 尾行不是数据行:不占行号,光标、选区、复制、导出都跳过它,点它点不到格子。折叠的节点没有尾行,子孙全被筛掉的节点也没有;
  没有一列设了汇总方式时一行尾行也不加。`RowKindAt(位置, out 组号)` 对尾行答 `grkTreeFooter`,这时 `组号` 是那个节点的行号。
- 汇总跟着变:改格子、筛选、改层级(或者编号、父编号)、增删行之后都重新算,尾行也跟着挪到新的位置。
- `NodeSubtotalValue(行, 列)` / `NodeSubtotalText(行, 列)` 就是画出来的值和文字。
- `gagCustom` 列:每个父节点问一次 `OnAggregate`,`AGroupIndex` 是这个节点的行号(数据行,和 `Cells[列, 行]` 的一样),
  `ARows` 是参与汇总的子孙,按树的先序排。最后一道 `OnGetGroupFooterText` 的 `AGroupIndex` 也是节点的行号。
  表格分组期间没有父行小计,所以行号不会和组号混在一起;处理函数里要分辨,看 `Grid.GroupCount > 0`。
  数据来自 `OnGetCellText` 的表格不留小计,每次都重新算,和组小计一样。

### 和分组同时用

分组和树形列可以都设,但同一时间只有分组起作用:

- 表格分组期间,树形列当普通列:不缩进,不画展开符号和树线。点原来画符号的地方、双击、小键盘 `+` `-` `*`
  都不动节点;`Alt+←` / `Alt+→` 折叠、展开的是分组。
- 折叠的节点不藏行:每一组的行、行数、小计、组尾,还有底部汇总带,都算上所有通过筛选的行。
  显示顺序按分组排,树的排序和 `TreeFilterMode` 不起作用,`TreeExpandedLevels` 也不定节点一开始的样子。
- 树形列当普通列,所以也没有节点图标和勾选框(不问 `OnGetNodeImage`,点原来的位置、按空格都不切换),没有父行小计和树的尾行。
  图标虽然不是树的结构,还是归树形列管:它由 `TreeImages` 和按节点回答的 `OnGetNodeImage` 给出,常常就是在说节点展开还是折叠;
  普通列要图标,用显示方式 `gcdImage` 的列。
- 节点的状态留着。取消分组后树回来,哪些节点折叠、哪些展开,和分组前一样;没人动过的节点照旧按层级来。
  勾选状态也留着,分组期间 `NodeChecked` 照样能读写,取消分组后一起回来。
  分组期间光标挪到折叠的组里,打开的只是组。代码调 `CollapseNode`、`ExpandNode` 这些方法照样改节点的状态,
  取消分组后看得到。
- 结果跟属性设的先后无关:先设 `TreeColumn` 还是先给列设 `GroupIndex`、窗体文件里这些属性按什么顺序存,都一样。

### 不支持的

- 分组和树形列不同时起作用,分组期间树形列当普通列,见上面《和分组同时用》。
- `TTyDrawGrid` 没有树形列。

## 分组与汇总

### 汇总方式

每列一种汇总方式。设在列的 `Aggregate` 上(设计期就能设),或者运行时调 `SetColumnAggregate(列, 方式)`。
运行时设的优先,`gagNone` 也算,用来关掉列上设的那个。底部汇总带(`ShowFooter`)、分组行上的小计、
组尾行用的都是这一份设置。

| 方式 | 算什么 | 默认写法(英文 / 中文目录) |
|---|---|---|
| `gagNone` | 不算 | |
| `gagSum` | 和 | `Sum ` / `合计 ` + 数 |
| `gagAvg` | 平均 | `Avg ` / `均值 ` + 数 |
| `gagMin` / `gagMax` | 最小 / 最大 | `Min ` / `最小 `、`Max ` / `最大 ` + 数 |
| `gagCount` | 行数 | `Count ` / `计数 ` + 整数 |
| `gagCountDistinct` | 有几种不同的文字(去掉首尾空白,空的格不算,区分大小写) | `Distinct ` / `不重复 ` + 整数 |
| `gagCountFilled` | 有几格不是空的 | `Filled ` / `非空 ` + 整数 |
| `gagCustom` | 宿主在 `OnAggregate` 里算 | 没有前缀 |

- 和、平均、最小、最大只认数字,空的格和不是数字的格跳过。两种计数也数文字格。
- 列的 `AggregateFormat` 是一个 `FormatFloat` 格式串,设了就用它写出整段文字,不再加前缀,比如
  `'#,##0.00'`、`'"合计 "#,##0.00'`。空(默认)时是前缀加 `'0.##'`,计数是整数。
  汇总带、分组行、组尾行都用它。
- `OnGetFooterText` 最后改一次汇总带上的文字,`OnGetGroupFooterText` 最后改一次每个组小计的文字
  (分组行上、组尾行上、标题里的都经过它)。
- 汇总带统计通过筛选的全部数据行:折叠的组和节点里的行也算,`HideRow` 藏起的行不算,分组行和组尾行不算。
- 组小计按这一组的数据行算,组折叠着也照算。
- 组小计算过一次就留着,数据、筛选、分组或汇总方式变了才重算。数据来自 `OnGetCellText` 的表格不留,
  `gagCustom` 也不留(每次都问 `OnAggregate`)。宿主改了表格不知道的东西,调 `CalcFooter(列)`
  重算这一列的汇总带和各组小计,`CalcFooter(-1)` 全部重算。

`gagCustom` 的例子,按数量加权的平均单价:

```pascal
procedure TForm1.GridAggregate(Sender: TObject; ACol, AGroupIndex: Integer;
  const ARows: array of Integer; var AValue: Double; var AText: string);
var
  i: Integer;
  q, qty, amount: Double;
begin
  if ACol <> colPrice then Exit;
  qty := 0;
  amount := 0;
  for i := 0 to High(ARows) do
  begin
    q := StrToFloatDef(Grid.Cells[colQty, ARows[i]], 0);
    qty := qty + q;
    amount := amount + q * StrToFloatDef(Grid.Cells[colPrice, ARows[i]], 0);
  end;
  if qty > 0 then AValue := amount / qty;
end;
```

汇总带调它一次,`AGroupIndex` 是 -1,`ARows` 是汇总带统计的那些行;每个组各调一次,`ARows` 是这一组的行。
`AText` 不是空的就原样显示,否则 `AValue` 按 `AggregateFormat`(或 `'0.##'`)写出来。
没接 `OnAggregate` 时 `gagCustom` 列什么也不显示,也不会因为它多出组尾行。

### 分组

```pascal
Grid.GroupByColumns([colRegion, colRep]);         // 先按地区,再按业务员
Grid.GroupRowFormat := '%2:s: %0:s (%1:d)';       // 地区: 华东 (12)
Grid.SetColumnAggregate(colAmount, gagSum);
TTyGridColumn(Grid.Header.Columns.Items[colAmount]).AggregateFormat := '#,##0.00';
```

- 分组记在列上:列的 `GroupIndex`(-1 不分组,0 是最外层,1 是下一层……)和 `GroupDirection`(这一级各组的顺序,
  `sdAscending` / `sdDescending`)。在对象检查器里设了就存进窗体,载入时生效。层级按 `GroupIndex` 从小到大排,
  中间空着的数不算一层(0 和 2 是两层),相同的按列序。`GroupByColumns` 是写这两个列属性的快捷方法:给的列依次写
  0、1、2……,其余的列写 -1,`GroupDirection` 不动;它照旧忘掉所有折叠的组。
- 每一级的组按自己那一列的 `GroupDirection` 排。点列头排序只排组里面的行,不改变组的顺序。
- `HideGroupedColumns := True`:按哪一列分组,那一列就从表里收起来(不画、点不到、光标和键盘跳过它、
  `AutoFillColumns` 把它的宽度分给别的列、只导可见列时不导它),取消分组后回来。它的 `Visible` 不改,
  所以保存版式、保存窗体时还是用户原来设的样子。
- 分组后行先按分组列排在一起(外层在前),组内按用户的排序键排。
- 分组列的格子写了新值(`Cells[]`、编辑、粘贴),这一行就挪到它的新组里(别的列的格子写了不重排)。所以窗体里设好
  分组、数据之后才在 `FormCreate` 里填进来,也照样分好组。用户编辑分组列、提交之后,光标跟着这一行走,新组折叠着
  就展开它。
- 分组键文字相同的行是一组。`SortIgnoreCase` 开着(默认)时不分大小写,组的标题用这一组遇到的第一个键。
- `OnGetGroupKey` 换掉分组键,比如日期按月、名字按首字母、金额按区间分。每次重排时,每一行、每个分组列各问一次,
  `AKey` 进来是格子里的文字。键都能读成这一列的排序方式(数字、日期)时按它排,否则按文字排。

```pascal
// 日期列按月分组:2026-11-30 → 2026-11
procedure TForm1.GridGetGroupKey(Sender: TObject; ACol, ARow: Integer;
  var AKey: string);
begin
  if (ACol = colDate) and (Length(AKey) >= 7) then AKey := Copy(AKey, 1, 7);
end;
```

- 没分组的表格没有组:`GroupCount` 是 0,`GroupFooterText` 返回空串。

#### 按年、月、日或首字母分组

按月、按首字母这几种最常用的分法不用写 `OnGetGroupKey`,在列上设 `GroupInterval` 就行(设计期也能设):

```pascal
TTyGridColumn(Grid.Header.Columns.Items[colDate]).GroupInterval := giMonth;
Grid.GroupByColumn(colDate);          // 2026年1月、2026年2月……
```

| 取值 | 按什么分 | 组标题 |
|---|---|---|
| `giValue`(默认) | 格子里的文字,和以前一样 | 文字本身 |
| `giFirstLetter` | 去掉首尾空白后的第一个字符,转成大写。按整个字符算,一个汉字就是一个“字母” | 那个字母 |
| `giYear` / `giMonth` / `giDay` | 格子里日期的年 / 年月 / 年月日 | 年(资源串 `rsGridGroupYear`,中文目录是 `2026年`)、月(`rsGridGroupMonth`,英文是 `November 2026` 这样,月份名取用户系统的语言;中文目录写成 `2026年1月`)、日(短日期格式)。两个资源串都是 `FormatDateTime` 的格式(`yyyy`、`mmmm yyyy`),翻译时可以随意调换年和月的位置 |

- 日期按表格的日期排序(`SortKind = gskDate`)那样读:先认 ISO 8601(`2026-07-03`,月、日可以是一位数,后面可以跟 `T` 或空格和
  `hh:nn` / `hh:nn:ss`),不管用户的日期格式是什么;不是这个样子的再按用户的日期格式(`DefaultFormatSettings`)读。
  样子像 ISO 却不是真日期的(`2026-13-01`)不算日期。读不成日期的格子进空值组,
  空值组排在哪由 `BlanksPosition` 决定。
- 日期组按日期排,不按标题文字排:组的键(`GroupInfo.Key`)是 `yyyy`、`yyyy-mm`、`yyyy-mm-dd`,与语言和日期格式无关,
  折叠状态、保存的版式记的也是它;标题才是按语言写出来的。
- 组里的行按列头排序排,和用 `OnGetGroupKey` 时一样,不按这一列的完整日期排。
- 接了 `OnGetGroupKey` 时它照样先问,`AKey` 进来仍是格子里的文字。它改了键,就用它的键(标题照写这个键);
  没改,就按 `GroupInterval` 分。所以一个事件管别的列、`GroupInterval` 管日期列,两者可以并用。
- 改 `GroupInterval` 会立即重新分组。

#### 按小计给组排序

```pascal
Grid.SetColumnAggregate(colAmount, gagSum);
Grid.GroupSortColumn := colAmount;    // 各地区按金额合计排
TTyGridColumn(Grid.Header.Columns.Items[colRegion]).GroupDirection := sdDescending;   // 卖得最多的在前
```

- `GroupSortColumn`(默认 -1,按键排)指向一个设了汇总方式的列时,每一级的组都按这一列的小计排,方向用该级的
  `GroupDirection`。小计相同的组保持按键排出来的先后(也就是该级方向上的键序)。
- 小计就是组尾行、分组行上显示的那个数:计数类按个数,`gagCustom` 用 `OnAggregate` 给的 `AValue`(不看 `AText`)。
  `OnAggregate` 返回 NaN 的组当空值处理,排在哪由 `BlanksPosition` 决定,与方向无关。
- 这一列的格子改了(编辑、粘贴、`Cells[]`)、筛选变了、汇总方式变了、调了 `CalcFooter`,组的顺序跟着变。汇总方式是
  `gagCustom` 时宿主可能读任何列,所以任何格子写了新值都会重排。数据来自 `OnGetCellText` 的表格,宿主改了数据要调
  `CalcFooter(列)`。
- 这一列没有汇总方式(或者是 `gagCustom` 却没接 `OnAggregate`)时组还是按键排,也不多花时间。
- 插列、删列时它跟着自己那一列走,那一列被删了就变回 -1。
- 折叠的组还是折叠的(折叠按键记,不按位置)。

### 分组面板

`ShowGroupPanel := True` 在列头上方加一条带,终端用户自己就能分组:

- 带里按层级顺序列出分组列,每列一个标签:列标题加一个表示方向的箭头。没有分组时显示一句提示
  (资源串 `rsGridGroupPanelHint`,可翻译)。
- 把列头拖进带里,就按这一列分组;放在哪两个标签之间,它就是那一级(拖的时候有一条竖线标出落点)。
  横着在列头上拖照旧是换列序。
- 在带里拖动标签换级;拖出带外取消按它分组;单击标签切换这一级的方向(`GroupDirection`)。
- 表格自己没有 `PopupMenu` 时,右击列头弹出菜单:按此列分组 / 取消分组 / 全部展开 / 全部折叠(可翻译)。
  这时窗体的 `PopupMenu` 不会跟着再弹一个。
  `OnHeaderRightClick` 照旧先发。
- 列的 `Groupable := False` 不让这一列拖进带里,菜单里也没有「按此列分组」;代码照样能按它分组。
- 带的高度是令牌 `--grid-group-panel-height`(36px),在上冻结带里,列头、筛选行、固定行都在它下面。
  RTL 下标签从右往左排。
- 主题键 `TyGridGroupPanel`(带的底色、提示文字色、底边线色)和 `TyGridGroupChip`(标签;`:hover`、按住或拖着时
  `:active`),令牌 `--grid-group-panel-bg`、`--grid-group-panel-color`、`--grid-group-panel-marker-color`、
  `--grid-group-chip-bg`、`--grid-group-chip-color`、`--grid-group-chip-border`、`--grid-group-chip-hover-bg`、
  `--grid-group-chip-active-bg`。

### 分组行的标题

`GroupRowFormat` 是 `Format` 的格式串,有四个参数:

| 参数 | 内容 |
|---|---|
| `%0:s` | 分组键。空的键写成 `(blank)`(资源串 `rsGridGroupBlank`,中文目录是 `(空)`) |
| `%1:d` | 组里的行数 |
| `%2:s` | 这一级分组列的列标题 |
| `%3:s` | 各列的小计,按屏幕上的列序,用 `', '` 连起来;隐藏的列不算 |

- 默认是 `'%s  (%d)'`,取自可翻译的资源串 `rsGridGroupRow`。只用前两个参数的格式串照旧能用。
  `Format` 处理不了的格式串不会报错,退回写键和行数。
- `OnGetGroupText(Sender: TObject; AGroupIndex: Integer; var AText: string)` 最后改一次标题。
- 标题按自己的宽度整段画出来,到了行的尽头才截断。`ShowGroupSubtotals` 开着时,被标题盖住的那几列的小计
  不画在列下面,改成加在标题后面的括号里。格式串用了 `%3:s`、而且标题里已经有这个小计的,不再加。
- `GroupCaption(组号)` 返回分组行实际写的标题,括号里加上的也在内。
- 分组行标题下面不画竖格线。

### 三种样子

| 样子 | `ShowGroupSubtotals` | `GroupFooters` |
|---|---|---|
| 组名占满整行,展开的组末尾一行组尾行写小计;折叠的组把小计写在自己那一行上(默认) | `True` | `gfWhenExpanded` |
| 小计写在分组行上、对齐在各自的列下,没有组尾行(4.0 之前的默认) | `True` | `gfNone` |
| 分组行只写标题,小计都在组尾行上,折叠的组下面也有一行 | 不论 | `gfAlways` |
| 分组行只写标题,折叠的组看不到小计 | `False` | `gfWhenExpanded` |

分组行只在没有组尾行替它写小计时才写小计,同一组的小计不会两处都写;不写小计的分组行,标题一直铺到行尾。

`GroupFooters` 的取值:

| 取值 | 组尾行 |
|---|---|
| `gfNone` | 不加 |
| `gfWhenExpanded`(默认) | 展开的组末尾加一行 |
| `gfAlways` | 也加在折叠的组的分组行下面 |

- 多级分组时每一级各有组尾行,内层的在前。祖先折叠着的组没有组尾行。
- 没有一列设了汇总方式时不加组尾行。
- 组尾行的底色和分组行一样铺满整行,顶上那条细线按层级缩进(从这一组分组行的展开符号那里起)。它不占行号;
  点击、光标、选区、查找、导出都跳过它。
- 分组行和组尾行滚到冻结行、汇总带下面时,和数据行一样被盖住。

显示位置上是哪种行,用 `RowKindAt(位置, out 组号)` 问:`grkData`(数据行)、`grkGroup`(分组行)、
`grkGroupFooter`(组尾行)。`IsGroupRow` 只认分组行,`IsGroupFooterRow` 只认组尾行。

### 展开和折叠

- 单击分组行是把光标放到这一行上;双击它、或者点它的展开符号才切换。`GroupToggle := gtRowClick` 改回单击整行
  任何地方都切换(4.0 之前的样子),这时单击也照样把光标放上去。
- 光标可以停在分组行上:上 / 下、Page Up / Page Down、Ctrl+Home / Ctrl+End 会停在分组行上(在数据行上,回车和
  Tab 照旧从数据行走到数据行),组尾行不停。光标在分组行上时:
  - ← 或 `-`(小键盘的和主键盘的都算)折叠;已经折叠的组,← 移到上一级的分组行;→ 或 `+` 展开;
    `*` 展开这个组和它下面的所有组;回车切换;Home / End 到第一行 / 最后一行。RTL 下 ← → 对调。
  - 不能编辑:F2、打字、Delete、空格、粘贴都不起作用。选区里没有单元格,`SelectAll` 把光标放回数据行。
  - `FocusedGroup` 是这一组的组号(光标在数据行上时是 -1),变了就发 `OnFocusedGroupChange`。`Row` 仍然是
    光标最后待过的那个数据行。
  - Tab / Shift+Tab 走到屏幕上的下一行 / 上一行(和下 / 上一样,分组行也停),落在那一行的第一列 / 最后一列;
    已经是最后一行 / 第一行时 Tab 不拦,焦点照常移到下一个控件。
  - 设 `Col`、Ctrl+← / →(Alt+← / → 同)、Shift+Home / End 只记下这一列,光标还在分组行上,不会走到 `Row` 那个数据行去、
    也不会展开折叠着的组;之后走到数据行上时落在这一列。
  - 这一行用选中的数据行那套外观画(`TyGridCell:selected`,不在焦点上又开着 `HideSelectionWhenInactive`
    时用 `TyGridCellSelectedInactive`)。
  - 这一组因为筛选、重新分组没了的话,光标落到还显示着的上一级分组行;都没有就回到 `Row`,`Row` 也没显示
    就到第一行。光标先落好,再发 `OnFocusedGroupChange`;落位发生在绘制当中(改了格子、下一次绘制才重排)时,
    事件等绘制完、经消息循环再发,中间又变了几次也只发一次。
- 光标在数据行上时,Alt+← 折叠包着它的最内层分组,光标落到那个分组行上;Alt+→ 展开它。
- `GroupsExpandedLevels`:一开始展开几级。-1(默认)全部展开;N 是前 N 级展开、更深的折叠(0 = 全部折叠)。
  设置分组、改分组、载入窗体时生效,之后新出现的组(数据里来了新的键,包括窗体载入之后才填进来的数据)也照此
  处理;用户或代码展开、折叠过的组
  保持它自己的状态。再设一次这个属性,所有组按它重新来过。`ExpandAllGroups` 等方法照旧。
- 每个组的折叠状态各记各的(按从外到内的键记),重新排序、筛选之后还在原来那个组上。
- 状态真的变了的组,先问 `OnGroupExpanding` / `OnGroupCollapsing`,再发 `OnGroupExpanded` / `OnGroupCollapsed`,
  不管是点的还是调的方法。一次调用改好几个组时,被拒的组不变,其余照做;`…ed` 事件在显示顺序排好之后才发,
  `AGroupIndex` 是排好之后的组号。
- 组号每次重排都可能变。要记住某个组,记 `GroupInfo(组号).Key` 或 `.Path`。
- 代码把光标放到折叠的组里的行上(`Row := …`)时,表格展开包着它的每一级组,照常发事件;被拒的话这一行就还藏着。
  被筛掉的行不会因此显示出来。

### 分组行吸顶

`StickyGroupRows := True` 后,滚动浏览一个大组时它的分组行不会跟着滚走:

- 正文最上面那些行所属的分组行固定在列头下方(分组面板、筛选行、冻结行也都在它上面),每级一行,外层在上。
  这些行滚出视野之前一直在那里;下一组的标题滚上来时把它推上去,内层的从外层下面滑走。组尾行算这一组的,
  组尾行滚过去之前分组行不会被推走。本来就在冻结行里的分组行不再固定一份。
- 固定的分组行就是那个分组行画在这里的样子:底色、展开符号、标题、小计、格线、光标在它上面时的选中外观、冻结列、
  RTL、各种 PPI 都一样;被它盖住的行透不出来。最下面一行的下沿画冻结带那条边(`--grid-frozen-line-width` /
  `-color`,有阴影时 `--grid-frozen-shadow-size` / `-color`),没有新的令牌。
- 它和普通分组行一样能点:单击把光标放上去(不滚动,它就在屏幕上),点展开符号或双击切换,光标在它上面时的按键也一样。
  从固定的分组行上展开、折叠一个组之后,这个组自己的分组行正好落在固定行原来的位置,不会一折叠就滚到看不见的地方。
  被推上去、一半藏在外层下面的那一行,光标落到它上面时会整行滚进来。
- 键盘、`ScrollIntoView`、`Row := …` 把一行滚进来时,停在会固定在它上面的那几行分组行下面,不会被盖住。
- 只在打开时多花一点:重排时多记每个位置属于哪个组。没分组时这个属性什么也不做。

### 导出和复制

`ExportGroupRows := True` 后,CSV 导出(`SaveToCSVText` 和以它为基础的流、文件版本)、HTML 导出(`SaveToHTMLText` /
`SaveToHTMLFile`)和复制(`SelectionAsText`、`CopySelectionToClipboard`、剪切)在表格里显示分组行、组尾行的地方各写一行:

| 行 | 写什么 |
|---|---|
| 分组行 | 第一个导出的列写组标题(`GroupRowFormat` 和 `OnGetGroupText` 写出来的那段文字);这一行在表格里显示小计时(折叠的组、`gfNone`),小计写在各自的列下。第一个导出的列自己的小计加在标题后面的括号里,和表格把被标题盖住的小计并进标题一样 |
| 组尾行 | 小计写在各自的列下,别的格子空着 |

- 写哪几列跟着各个导出自己的规则走:CSV 的列范围和“只导可见列”、复制按屏幕上的列序;标题写在其中第一列。
  文字和数据一样加引号、转义。
- 折叠的组里的行照旧不导出(只有它的分组行,开着组尾行 `gfAlways` 时还有组尾行)。
- 默认 `False`:只导数据行,和以前一样。
- 树形列的组尾行(`TreeSubtotals = gtsFooter`)也一样:那一行写节点的小计,各在各的列下。
- JSON 导出(`SaveToJSONText`)不受影响,永远只写数据行 —— 分组行在 JSON 里没有合适的形状。

### 成员

| 成员 | 类型 / 取值 | 默认 | 说明 |
|---|---|---|---|
| `GroupRowFormat` | `string` | `'%s  (%d)'` | 分组行标题 |
| `ShowGroupSubtotals` | `Boolean` | `True` | 分组行上画小计 |
| `GroupFooters` | `gfNone` / `gfWhenExpanded` / `gfAlways` | `gfWhenExpanded` | 组尾行 |
| `HideGroupedColumns` | `Boolean` | `False` | 分组期间收起被分组的列,`Visible` 不变 |
| `GroupToggle` | `gtButton` / `gtRowClick` | `gtButton` | 单击分组行是选中它,还是切换它 |
| `GroupsExpandedLevels` | `Integer` | `-1` | 一开始展开几级,-1 全部展开 |
| `FocusedGroup` | `Integer`,只读 | | 光标所在的分组行的组号,不在分组行上时 -1 |
| `OnFocusedGroupChange` | `TNotifyEvent` | | `FocusedGroup` 变了 |
| 列的 `GroupIndex` | `Integer` | `-1` | 按这一列分组的层级,-1 不分组 |
| 列的 `GroupDirection` | `sdAscending` / `sdDescending` | `sdAscending` | 这一级各组的顺序 |
| 列的 `Groupable` | `Boolean` | `True` | 用户能不能从分组面板、列头菜单按这一列分组 |
| `ShowGroupPanel` | `Boolean` | `False` | 列头上方的分组面板 |
| `GroupSortColumn` | `Integer` | `-1` | 按这一列的小计给各级的组排序,-1 按键排 |
| `StickyGroupRows` | `Boolean` | `False` | 滚动时分组行固定在列头下方 |
| `ExportGroupRows` | `Boolean` | `False` | CSV、HTML 导出和复制带上分组行、组尾行 |
| 列的 `GroupInterval` | `giValue` / `giFirstLetter` / `giYear` / `giMonth` / `giDay` | `giValue` | 按值、首字母、年、月、日分组 |
| 列的 `Aggregate` | `TTyGridAggregate` | `gagNone` | 这一列的汇总方式 |
| 列的 `AggregateFormat` | `string` | 空 | 汇总文字的 `FormatFloat` 格式串 |
| `OnGetGroupKey` | `(Sender: TObject; ACol, ARow: Integer; var AKey: string)` | | 分组键 |
| `OnGetGroupText` | `(Sender: TObject; AGroupIndex: Integer; var AText: string)` | | 分组行标题 |
| `OnAggregate` | `(Sender: TObject; ACol, AGroupIndex: Integer; const ARows: array of Integer; var AValue: Double; var AText: string)` | | `gagCustom` 列的值 |
| `OnGetFooterText` | `(Sender: TObject; ACol: Integer; var AText: string)` | | 汇总带上的文字 |
| `OnGetGroupFooterText` | `(Sender: TObject; ACol, AGroupIndex: Integer; var AText: string)` | | 组小计的文字 |
| `OnGroupExpanding` / `OnGroupCollapsing` | `(Sender: TObject; AGroupIndex: Integer; var AAllow: Boolean)` | | 组要展开 / 折叠了。`AAllow := False` 不让 |
| `OnGroupExpanded` / `OnGroupCollapsed` | `(Sender: TObject; AGroupIndex: Integer)` | | 组已经展开 / 折叠 |

| 方法 | 说明 |
|---|---|
| `GroupByColumn(列)` / `GroupByColumns([列, …])` | 分组。空数组 = 取消分组。写的是各列的 `GroupIndex` |
| `UngroupRows` | 取消分组 |
| `GroupColumn` / `GroupColumns` | 第一级分组列(没分组时 -1)/ 全部分组列,从外到内 |
| `GroupCount` / `GroupInfo(组号)` | 组的个数 / 一个组的 `Key`、`Count`、`Collapsed`、`Rows`(数据行)、`Level`(0 是最外层)、`Path` |
| `GroupCaption(组号)` | 分组行实际写的标题 |
| `RowKindAt(位置, out 组号)` / `IsGroupRow(位置, out 组号)` / `IsGroupFooterRow(位置, out 组号)` | 显示位置上是哪种行 |
| `ToggleGroup(组号)` / `ExpandGroup(组号)` / `CollapseGroup(组号)` | 切换 / 展开 / 折叠一个组 |
| `ExpandGroupsToLevel(ALevel)` | 层级小于 `ALevel` 的组展开,其余折叠。0 = 全部折叠 |
| `ExpandAllGroups` / `CollapseAllGroups` | 全部展开 / 全部折叠 |
| `SetColumnAggregate(列, 方式)` / `ColumnAggregate(列)` | 设 / 读一列的汇总方式 |
| `AggregateValue(列)` / `FooterText(列)` | 汇总带上的值 / 文字 |
| `GroupAggregateValue(组号, 列)` / `GroupFooterText(组号, 列)` | 一个组的小计的值 / 文字。注意参数顺序:组号在前 |
| `CalcFooter(列)` | 重算一列的汇总带和各组小计;-1 = 全部 |

### 主题

分组行用 `TyGridGroupRow`,组尾行用 `TyGridGroupFooter`。令牌:`--grid-group-bg`、`--grid-group-color`、
`--grid-group-indent`,`--grid-group-footer-bg`、`--grid-group-footer-color`、`--grid-group-footer-rule-color`、
`--grid-group-footer-rule-width`。默认值见 [tycss 参考 §3.7](../tycss-reference.md#37-数据表格)。

4.0 起默认主题和内置皮肤给分组行一层淡底色、半粗的标题(`--grid-group-font-weight`,默认 600),组尾行更淡的底色、
顶上一条线。`classic`、`xp` 皮肤是按钮面那种灰 / 窗口色的整条色带,组尾行不铺底色。想回到没有底色的样子:

```text
--grid-group-bg: none; --grid-group-footer-bg: none; --grid-group-font-weight: 400;
```

### 不支持的

- 一列只有一种汇总方式。同一列又要和又要平均,用 `gagCustom` 自己写,或者再加一列。
- 分组和树形列不同时起作用:分组期间分组优先,树形列当普通列,折叠的节点不藏行;取消分组后树照原样回来。
  见 [树形列《和分组同时用》](#和分组同时用)。
- 数据表格(`TTyDBGrid`)不分组,见 [dbgrid.md](dbgrid.md#9-排序与筛选)。
- `TTyDrawGrid` 不分组。

## 对象槽与整行整列赋值

### `Objects[列, 行]` —— 每格挂一个对象

```pascal
Grid.Cells[0, r]   := Rec.Name;
Grid.Objects[0, r] := Rec;          // "这一行是哪条记录"
...
Rec := TMyRecord(Grid.Objects[0, Grid.Row]);
```

**网格不拥有它。** 不释放、不复制、不写进 `.lfm`,也不写进 `SaveToStream`
(那是一个指针,存不下来)。设 `nil` 即取下。

它与这一格的底色 / 合并跨度 / 批注住在**同一条稀疏记录**里,所以
物理排序(`SortMode := gsmData`)、`InsertRow` / `DeleteRow`、`MoveRow` /
`SwapRows`、拖行**都带着它一起搬** —— 宿主不必再维护一张按行下标记账的平行表
并在每次结构变动后重新对齐。那张表正是这个属性要消灭的东西。

**代价**:那条属性记录从 64 字节变成 72 字节(x86_64 实测,净增正好一个指针,
没有伴随的"有没有设过"标志 —— `nil` 本身就是没有)。付这笔钱的只有**已经有属性的格**;
稀疏存储里没有条目的格一分钱不花,`Objects[c,r] := nil` 还会把只剩空壳的条目还回去。
一百万行、每行挂一个对象 = 一百万条记录 ≈ 72 MB + 键的开销 —— 这与
"一百万行的表本身几乎不占内存"是两码事,按行挂对象的表请自己掂量。
(为它单开一张稀疏表能省下那 64 字节的共用部分,但要把排序 / 插删行 / 换行 /
拖行四条搬家路径**逐条重写一遍**,而漏搬一条的症状是"排完序拿到别人的记录"
且一声不响 —— 合并区当年就是这么漏的。共用一条记录是拿内存换正确性。)

#### 对象槽与撤销:**不进撤销栈**

这是一条明确的取舍。撤销栈是**值语义**的(它连 `TTyGridCellAttr` 的引用都不敢存,
因为那个对象会被后来的搬家就地改写),而对象槽装的是**宿主的指针**、网格不拥有它。
把它记进撤销栈,就等于允许一次 Ctrl+Z 交还一个宿主在删掉那一行时已经释放掉的地址
—— 撤销变成 use-after-free,而且是网格无从察觉的那一种。

于是:

- 挂 / 取对象**本身不是一次可撤销的操作**,不会在栈上压记录,也不会作废重做链;
- 撤销**绝不销毁**对象槽 —— 哪怕它要还原的是"当时这一格根本没有属性记录",
  也只把可撤销的字段清回默认值,把对象留着;
- 但撤销**也不把对象槽搬回原位**。撤销一次结构性编辑(插行 / 删行)之后,
  文字与属性都回到原位,而对象槽停在正向操作把它放下的地方。
  需要精确还原的宿主,请在撤销后照自己的数据重挂一遍。

### `Cols[列]` / `Rows[行]` —— 整列 / 整行当 `TStrings`

```pascal
Memo.Lines   := Grid.Cols[2];        // 读:一列变成多行文本
Grid.Rows[3] := MyList;              // 写:一次填一行
Grid.Rows[3].CommaText := 'a,b,c';
Rec := TMyRecord(Grid.Rows[3].Objects[0]);   // 对象也通过它可达
```

交出来的是**活视图**(`TTyGridStrings`),不是副本:读写都直接落到格子上,
长度跟着网格走(列视图 = `RowCount`,行视图 = 列数)。
视图对象**归网格所有**,按下标缓存 —— 同一个下标每次给同一个实例,随网格一起释放。
代价是"碰过多少个不同下标就留下多少个空壳视图",所以**别拿它遍历百万行的表**;
那条路是 CSV / 剪贴板。缓存按下标记账(与 LCL 同),删列之后旧视图指的是
那个**下标**,不是原来那一列;拖列换位不改下标,视图仍是原来那一列。

#### 长度不匹配时会发生什么

**网格的尺寸说了算,赋值绝不改网格的结构。** 与 LCL 逐字一致:

| 情形 | 结果 |
|---|---|
| 源列表比视图**短** | 前 N 格被覆盖,**后面那几格原样留着**(不清空) |
| 源列表比视图**长** | 多出来的项**丢掉**,不加行、不加列 |
| 想真的"整行换掉" | 先 `Rows[r].Clear` 再赋值 |

"赋一个短列表"在 LCL 那边从来就不是"整行换掉",移植过来的代码依赖的正是这个行为。
不在赋值里偷偷改行数/列数还有第二个理由:结构变更在撤销栈里是另一种记录,
让一次数据赋值顺手做结构变更,两者混在一起就撤不干净。

整次赋值算**一条**撤销记录(内部包了 `BeginUpdate` / `EndUpdate`)。

#### 其余约定

- `Clear` 清的是**内容**(整行/整列的文字与对象),长度不变 —— 那是网格的结构;
- `Insert` / `Delete` 抛 `EListError`(LCL 同样)。改结构请走
  `InsertRow` / `DeleteRow` / `Header.Columns`;
- `Add` 是例外,而且是必须的:`CommaText` / `DelimitedText` 的赋值走的是
  `Clear` + `Add`,所以 `Add` 往"下一个还没被 `Add` 写过的槽"里写,写满返回 `-1`
  而不抛异常(`Clear` 把这个游标归零);
- 越界**读**给空串 / `nil`,越界**写**抛 `EListError` ——
  静静丢掉一次写入是最难查的那种 bug。

## 两条不变量(改这个控件前先读)

### 1. 命中 = 矩形的逆

命中测试必须由矩形函数取逆得到(`CellAt` = `CellVisibleRect` + `PtInRect`),
这样绘制几何与命中几何在机械上就不可能漂移。

注意是 **`CellVisibleRect` 而不是 `CellRect`** —— 被冻结带盖住的那部分不该点得到。

### 2. 行序间接层

排序/过滤/分组**只置换显示序**;`Cells[列,行]`、`Col`/`Row`、编辑、选择
都按**稳定的数据行**记账。所以排序之后光标仍然盯着同一条数据(只是显示位置变了),
内容也绝不会串位。

- `OnCompareCells` 拿到的 `ARow1/ARow2` 是**数据行**
- **导出/复制一律走显示序**(所见即所得):被过滤掉的行不出现,排序后的次序被保留
- 离散选区用显示序坐标(屏幕上那几条),但 `Selection` 对外一律翻回数据行坐标

### 3. 横轴只有一个变换

RTL 之后又多了一条:**从"阅读坐标"到"屏幕坐标"的变换只有一个**
(`ToScreenRect`),它的逆是同一次反射(`ToReadingRect` / `ToReadingX`)。
凡是判据里带方向性比较符(`>` / `<`)、或者要把一个槽位钉在"某一侧"的地方,
一律先反射回阅读空间、用原来那个式子比,再反射回来 —— 式子一个字不用改,
LTR 因此逐字节不变。**不要在控件里写第二组 `if RtlLayout then ... else ...` 的坐标分支**:
每多一组就多一个"绘制翻了、命中没翻"的机会,而那正是本库反复栽过的那个跟头。

文字对齐有**两条**路径,加新的绘制点时要认清走的是哪一条:
`P.DrawText` 由画笔在 `BeginPaint` 收到的 RTL 标志统一翻(表头、分组带、分组行、页脚),
而 `DrawCellText` **不经过画笔** —— 它把文字排进自己的缓存位图,所以在函数开头
自己翻一次(单元格、行号、筛选位、换行表头)。两条都恰好翻一次,别再加第三次。

## 从右往左(RTL)

`BiDiMode := bdRightToLeft`(从窗体继承;`BiDiMode` **不 published**)之后,
整条横轴镜像:

- 第 0 列贴**右**边缘,列往左排;行头槽 / 行号也在右
- 冻结列(`FixedCols`)钉右边缘;`FixedColsRight` 那一带跑到左边
- 横向滚动条的 `Position = Min` 在**右**端(阅读起点)。
  **`ScrollX` 的语义一个字没变** —— 它恒是"正文列离开阅读起点多远",
  所以存下来的 `ScrollX` 换个方向重新加载仍然指着同一列
- 拖宽抓的是列的**左**缘,往左拖是变宽;`FixedColsRight` 那一带反过来,抓右缘(朝正文的那一边),往右拖变宽
- 表头文字、单元格文字、排序三角、筛选漏斗、树形三角、缩进与树线、评分星、省略号按钮、
  批注角标、下拉箭头、进度条填充方向、填充柄 —— 全部换边
- `←`/`→` 跟着眼睛走(布局方向,不是文字方向);`Home`/`End` 仍是**逻辑**首尾;
  选区的锚点与对角存的是**列下标**,不镜像
- **每一处命中都与绘制出自同一个函数**,所以点到的就是画在指针底下的那一格

**这些不镜像**(是决定,不是遗漏,都有测试钉着 —— `TRtlExclusionTest`):

- **纵向滚动条仍在右边。** 网格的所有几何都画在一条原点为 x=0、宽 `ViewportW`
  的视口里,镜像就是把这条带反射到它自己身上(LTR 因此逐字节不变)。
  把条挪到左边就等于给视口一个非零原点,而现在有十来处整幅带写的是
  `Rect(0, .., M.ClientW, ..)`(行带、表头底、筛选行、格线、页脚、滚动快路径),
  每一处都要加同一个常量 —— 十来个"翻九个"的机会。
  镜像摸底文档把"条还在右边"列为**最显眼、因而最安全**的漏项(§5 第 7 条)。
- **列筛选下拉的行不镜像。** 它把每个值的计数钉在行的右端,而继承来的勾选框在行的
  阅读起点 —— 镜像会把两者叠到同一边。
> **折叠三角已经会转向了**(曾经是本节里的第三条)。字形集补上了
> `tgChevronRight` 的镜像伙伴 `tgChevronLeft`(`tyControls.Painter.pas`),
> 树形列与分组行的两处三角改走同一个 `DrawToggleGlyph`:折叠态朝**阅读前进的
> 方向**(LTR 朝右、RTL 朝左),展开态一律朝下 —— 向下是"已经展开在下面"这条
> 竖轴上的事实,与从哪一头读无关。皮肤要换这一向的字形,用 `--glyph-chevron-left`
> (与 `--glyph-chevron-right` / `--glyph-chevron-down` 同一套 v3/C5 令牌)。

## 性能笔记

- 虚拟化:只遍历可视窗口,百万行的表每帧也只画几十行
- **跨帧文本位图缓存**:单元格文字曾占渲染时间的 94%
  (每格一次 `TextSize` 做省略号测量 + 一次 `TextRect`,都是 BGRA 的重活)。
  按外观整体缓存后降到约 1/20。键含文字/字体/字号/字重/颜色/尺寸/对齐/PPI ——
  任何一项变了都是新条目,所以换主题、改列宽、切深色都不需要显式失效
- **缓存的文字放在普通内存里,不占 GDI 对象(#252,3.0.5)**。每个表格最多留 8192 段文字
  (另有 32M 像素的上限,超了整表清空)。之前每段文字是一张 `TBGRABitmap`,在 Windows 上就是一个
  DIB section —— 一个 GDI 对象,而一个进程总共只能有 10000 个:一个表格滚久了占掉 8000 多个,
  两个表格轮流滚动半分钟,或者把列宽来回拖(每个宽度都是新条目),`CreateDIBSection` 就再也要不到,
  下一次绘制抛 `EOutOfMemory`,而内存其实还很富余。现在文字画好后只把像素拷出来保存
  (`TyKeptTextOf`),画用的位图当场释放:缓存再满也只多几个 GDI 对象
- 逐格样式解析按**状态组合**记忆化:绝大多数格状态相同,整帧只解析一两次
- `GridMetrics` 整帧只算一次(`CellRect`/`CellVisibleRect`/`CellPane` 每格要问三四次)
- 排序是**稳定归并排序**;单元格用哈希表寻址(早先线性查找 + 插入排序,1000 行就卡死)
- **滚动走脏区重绘**:正文像素整体平移复用,只重画滚进来的那一条带(37ms/帧 → 5.7ms/帧)。
  正确性靠**默认作废**:`Invalidate` 一律熄灭表面新鲜度,纯滚动是唯一例外
- **点名重画(#255)**走的是同一条路:`InvalidateCell` / `Row` / `Col` / `Range` 记下点到的格,
  下一帧把它们所在的矩形各当一条带来画(上下相邻、左右对齐的行并成一个矩形),画面其余部分不动。
  这是第二个不熄灭新鲜度的例外
- **列头标题每帧都是现画的**,没有像单元格文字那样留着:12 列的表头占整帧的一半以上(约 20 ms),
  而且被裁剪掉也还要付一半的钱。所以一条带够不着表头时就整个跳过表头(#255) ——
  点名重画和滚动露出来的那一条都在表头下面
- **批量写数据一定要用 `BeginUpdate` / `EndUpdate`**(可嵌套)。
  `Cells[c,r] := ...` 每写一格就往 LCL 送一次失效;灌 10 万行 x 9 列 = 90 万次,界面看起来就是死的。
  加锁后整批只重画一次。这是本控件**最容易踩、也最容易漏掉**的性能点

## `Options` 与 LCL 标志对照

`Options: TTyGridOptions` 是从 LCL `TCustomGrid.Options`(`grids.pas:86`)移过来的
行为开关集合。在它之前,这些开关散在四个不同的对象上 —— 格线在 `GridLineStyle`,
改列宽/拖列/列头点亮埋在 `Header.Options` 里(设计器要展开子对象才看得到),
只读在 `ReadOnly`,整行选择在 `SelectionMode`,行号在 `ShowRowNumbers` ——
而**改行高、拖行、双击适宽、"…" 截断这几条根本没有开关**。

### 三条纪律

1. **只收我们真的照办的标志。** LCL 有 32 个,这里 24 个。少掉的 8 个不是漏了:
   一个勾得动却没人理的开关比根本没有它更坏,因为用户会以为自己已经关掉了
   某个行为。`test.grid.options` 里的 `NoInertOptionMembers` 逐个成员去源码里
   找强制点,找不到就红。
2. **一半的位是视图,不是第二份存储。** `goColSizing` 就是
   `Header.Options` 里的 `hoColumnResize`,`goEditing` 就是 `ReadOnly` 取反。
   这些位**不另存一份**:`Options` 读它们时现算,写它们时推回原主。所以
   `GridLineStyle := glsNone` 之后 `goVertLine in Options` 立刻是 `False`,
   反之亦然。
3. **只增不改序。** 集合成员在 `.lfm` 里按**名字**写(`Options = [goVertLine, …]`),
   所以插入成员不会让老窗体读错;但**改名或删名**会让老窗体加载时抛
   `Invalid property value`。新成员一律追加在末尾。

### 出厂值

```pascal
TyDefaultGridOptions =
  [goVertLine, goHorzLine, goRangeSelect, goDrawFocusSelected, goRowSizing,
   goColSizing, goRowMoving, goColMoving, goEditing, goTabs,
   goDblClickAutoSize, goFixedColSizing, goCellHints, goCellEllipsis,
   goThumbTracking];
```

出厂值**逐位复刻加这个属性之前的行为**,不是复刻 LCL 的 `DefaultGridOptions`。
三处刻意与 LCL 不同(见下表 ⚠ 标记):`goDblClickAutoSize`、`goFixedColSizing`、
`goCellEllipsis` 在 LCL 里默认关,而我们一直是开的。改成 LCL 的默认值等于
给每一张现有窗体换行为 —— 这个属性是来**描述**现状的,不是来偷偷改现状的。

### 对照表

`归属` 一列的含义:

- **视图** —— 这一位在别处已经有名字了,`Options` 只是它的另一个入口,两边同步;
- **自有** —— `Options` 是这个行为唯一的开关,以前没有;
- **不收** —— 不在 `TTyGridOption` 里,理由在备注。

| LCL 标志 | 归属 | 我们的 | 出厂 | 备注 |
|---|---|---|---|---|
| `goVertLine` | 视图 | `GridLineStyle` 含 `glsVertical` | 开 | 两位 ↔ 四态,双射不丢信息 |
| `goHorzLine` | 视图 | `GridLineStyle` 含 `glsHorizontal` | 开 | 同上 |
| `goFixedVertLine` | 不收 | — | — | 我们的列头/冻结带是**主题绘制的 chrome**,分隔线取自 `TyGridHeaderSection` 的 `border-color`,不是"固定单元格的格线"。真要拆开:`RenderGridLines` 的纵向循环已经以 `M.FrozenTop` 为界,那就是现成的 seam;列头带那一段还要在 `RenderHeaderSections` 再开一处 |
| `goFixedHorzLine` | 不收 | — | — | 同上。今天顶部固定行走正文那条横线路径,而列头带的横线是无条件画的 |
| `goRangeSelect` | 自有 | `goRangeSelect` | 开 | 关掉后拖动/Shift 仍移动光标,但选区收在当前格。只管**手势**,`SelectRange` 等 API 不受影响 |
| `goDrawFocusSelected` | 视图 | `ShowFocusCell` / `FocusRectVisible` | 开 | 我们的选区**恒含光标格**(`ClearSelection` 收缩到光标)。开着时,选区一旦不止光标这一格,光标格就不按选中画、显示 `TyGridActiveCell`。⚠ 方向与 LCL 相反:LCL 打开这一位是"焦点格也按选中画",关着(它的默认)时焦点格画成未选中 —— 我们出厂开的样子,相当于 LCL 出厂关的样子 |
| `goRowSizing` | 自有 | `goRowSizing` | 开 | 仍需 `ShowIndicator` —— 行分隔线只在行头槽里认(放在单元格上会和框选抢手势) |
| `goColSizing` | 视图 | `Header.Options` 含 `hoColumnResize` | 开 | |
| `goRowMoving` | 自有 | `goRowMoving` | 开 | 仍需 `ShowIndicator`,且排序/过滤生效时不可拖(显示序 ≠ 数据序) |
| `goColMoving` | 视图 | `Header.Options` 含 `hoDrag` | 开 | 单列还要 `coDraggable` |
| `goEditing` | 视图 | `ReadOnly` 取反 | 开 | 关掉 = 用户手势写不进数据:编辑器七条路 + 粘贴 + 剪切的清空半边 + 填充柄,全部认它。程序化写入不受管 —— 边界见《`ReadOnly` / `goEditing` 的边界》 |
| `goAutoAddRows` | 不收 | — | — | **可以做,但语义要先定。** 我们有排序/过滤/分组的显示序,在最后一行编辑完自动追加的那一行该出现在**显示序**的哪儿并不显然;而且要不要进撤销栈也得定。seam 在 `TTyStringGrid.EndEdit` |
| `goAutoAddRowsSkipContentCheck` | 不收 | — | — | 上一条的修饰位,一起等 |
| `goTabs` | 自有 | `goTabs` | 开 | 关掉后 Tab 交给对话框换焦点(不置 `Key := 0`) |
| `goRowSelect` | 视图 | `SelectionMode = gsmRow` | 关 | 三态压两态:`Options` 只在这一位**真的翻了**时才写回,所以 `gsmColumn` 不会被一次无变化的写压成 `gsmCell` |
| `goAlwaysShowEditor` | 自有 | `goAlwaysShowEditor` | 关 | **曾经不收**,理由是编辑器是共享的隐藏子控件、`MoveCursor` 每次都先 `EndEdit`。#462 补上了:编辑器仍然是那一个,光标每动一次先照常提交,落定之后再在新格上打开,所以校验、`OnCellEdited`、撤销都走原来那条路。只在网格自己拿着焦点、或者刚才开着的编辑跟着光标走时才打开,不从网格外面抢焦点。细节见上文《交互》里的「编辑器常开」。`TTyDrawGrid` 没有编辑器,这一位在它上面不起作用 |
| `goThumbTracking` | 视图 | 两条内嵌滚动条的 `LiveTracking` | 开 | **曾经不收**,理由是"我们的 `TTyScrollBar` 恒为实时拖动,seam 在 ScrollBar 不在本控件" —— 发布一个控件办不到的标志就是"说谎的属性"。缝已补上(`af73f18`):`TTyScrollBar.LiveTracking`(published,default `True` = 一直以来的行为)加只读 `TrackPosition`。关掉后滑块照样跟手、`OnScroll(scTrack)` 仍带着提议值发出,但 `Position` / `OnChange` / `scPosition` 推迟到松手,两种模式落在同一个终值上;方向键、翻页、滚轮**不受影响**(它们是离散步,原生滚动条也不推迟)。出厂**开**,因为滚动条出厂 `LiveTracking=True`。写的时候**两条一起写**——只写纵向那条的话横向拖动照样实时提交,属性只生效一半。且只在这一位**真的翻了**时才写:`GetOptions` 只问纵向那条,所以"纵开横关"在 `Options` 里读出来是开,无条件写回会把宿主直接设的 `HScrollBar.LiveTracking := False` 悄悄扳回去(与 `goRowSelect` 三态压两态同一个坑,`NoOpWriteKeepsAOneSidedLiveTracking` 钉着)。宿主要单独控制一条,仍可直接设 `Grid.VScrollBar.LiveTracking` |
| `goColSpanning` | 不收 | — | — | 合并格是**按需自动**的:`HasMergedCells` 看 `FMergeCount > 0`,没有合并就不走那条路径。一个开关只能用来"禁用用户显式请求的合并",没有意义 |
| `goRelaxedRowSelect` | 不收 | — | — | 我们**恒为 relaxed**:`FCol` 始终被跟踪,`SelectionMode` 的 setter 不动光标,`gsmRow` 下焦点格照样有自己的底色 |
| `goDblClickAutoSize` | 自有 | `goDblClickAutoSize` | ⚠ 开 | LCL 默认关。关掉后双击**落到普通拖拽改宽**上,不是被吞掉 |
| `goSmoothScroll` | 不收 | — | — | 我们**恒为像素级平滑滚动**(`ScrollX`/`ScrollY` 是设备像素,不按格吸附)。逐格滚动是功能倒退,不提供 |
| `goFixedRowNumbering` | 视图 | `ShowRowNumbers` | 关 | 还需 `ShowIndicator` 才有槽可画;行号按**显示序**、1 起 |
| `goScrollKeepVisible` | 自有 | `goScrollKeepVisible` | 关 | 默认视口与光标解耦(滚走了光标留在原地)。打开后滚动落定时把光标拖进新视口,横纵都管 |
| `goHeaderHotTracking` | 视图 | `Header.Options` 含 `hoHotTrack` | 关 | |
| `goHeaderPushedLook` | 自有 | `goHeaderPushedLook` | 关 | 按住的列头段画成"按下去"。**曾经不收**,理由是缺主题 token(列头段只有 `:hover` / `:selected`,按下态会退回 base 而毫无变化 —— 与其发布一个不照办的标志,不如先补缝)。缝已补上:`themes/light.tycss` 的 `TyGridHeaderSection:active` 走 `--surface-active`,只写在**基层**一份,各模式 seed 自己换。出厂**关**:这个观感以前根本不存在,默认开等于改掉每一张现有窗体 |
| `goSelectionActive` | 不收 | — | — | 我们**恒为 active**:`SetSelection` → `SelectRange` 直接写 `FCol`/`FRow` |
| `goFixedColSizing` | 自有 | `goFixedColSizing` | ⚠ 开 | LCL 默认关。关掉后冻结列(前 `FixedCols` + 后 `FixedColsRight`)的分隔线不再命中,可滚动列不受影响 |
| `goDontScrollPartCell` | 自有 | `goDontScrollPartCell` | 关 | 只管**点击**;键盘导航仍然把光标滚进视口 |
| `goCellHints` | 自有 | `goCellHints` | 开 | 总闸。关掉时连**已经挂上**的提示也摘掉 |
| `goTruncCellHints` | 自有 | `goTruncCellHints` | 关 | 放不下的文字用全文当提示。**现量不记账**:量的口径与绘制是同一个函数(`TyGridEllipsisFit`),所以"提示说放不下"与"屏幕上真加了…"不可能对不上。优先级:截断全文 < 批注 < `OnGetCellHint` |
| `goCellEllipsis` | 自有 | `goCellEllipsis` | ⚠ 开 | LCL 默认关。关掉后单行文字硬裁(末字被切一半) |
| `goRowHighlight` | 自有 | `goRowHighlight` | 关 | 高亮光标所在**整行**。底色复用 `TyGridActiveCell`(本控件自己的键)—— 代价是主题分不开"焦点格"与"高亮行",要分开得加一个 `TyGridRowHighlight` 键 |

### `ReadOnly` / `goEditing` 的边界:用户手势 vs 程序化写入

规则一句话:**用户手势写不进只读表,程序化写入不受管。** 与本库每个编辑控件的
`ReadOnly` 同义(`TTyEdit` / `TTyMemo`),也与 LCL 网格一致(它的粘贴/剪切由
`EditingAllowed` 把门,`grids.pas:11753/11768`)。

用户侧,`ReadOnly := True`(= `Options - [goEditing]`)之后:

- **编辑器七条路**开不出来(双击 / F2 / 直接打字 / 勾选框 / 评分 / 颜色 / "…")。
- **粘贴整体被拒**(`PasteFromText`,Ctrl+V 与宿主接的"粘贴"菜单同一入口),
  `OnClipboardPaste` 不触发(不请宿主否决一个不会发生的操作),不留撤销记录。
- **剪切退化为复制**(`CutToClipboard`):剪贴板照拿选区,表里一格不清 ——
  与 `TTyEdit.CutToClipboard` 同规;LCL 的网格是整个不做,我们跟自己库里的
  编辑控件对齐,不跟它。Ctrl+C 复制**始终可用**。
- **填充柄消失**(`FillHandleRect` 返回空矩形,绘制与命中同源,所以不画也点不中
  —— 画一个拖了没反应的柄是"published 却不照办"的像素版);`FillFromSelectionTo`
  的 API 直调同样被拒。

宿主侧,`Cells[..] :=`、`LoadFromCSVText`、`Undo`/`Redo` 等程序化路径**照旧可写**
—— "宿主主动调 `PasteFromClipboard` 要不要也挡"当年悬着的那个决定,答案是**挡**:
它们就是粘贴/剪切/填充这三个**操作本身**,宿主把自己的菜单项接上去,接出来的必须
还是只读表;宿主想绕开语义,走的路是 `Cells[..] :=`。

逐格 / 逐列的只读(`CellReadOnly[c,r]` / 列的 `ReadOnly`)三条路径同样认:粘贴与
剪切一直走 `EditorKindFor` 这道门逐格跳过,填充柄从前**不走**、现在同门 —— 且跳过
的只是**写入**,位置计数照走,等差外推隔着锁定格仍按位置续(10,20 铺过锁定的
第 3 行得到 30,\_,50,不是 30,\_,40)。守卫在 `tests/test.grid.pas` 的四条
`TestReadOnly*` / `TestFillSkips*`。

`TGridOptions2`(`goScrollToLastCol` / `goScrollToLastRow` / `goEditorParentColor` /
`goEditorParentFont` / `goCopyWithoutTrailingLinebreak`)整套不收:前两个是 LCL 逐格
滚动模型下的边界修补,后三个是它那套编辑器父属性继承的产物 —— 我们的编辑器走
主题,没有 `ParentColor` 这一层。

## 明确不做

XLS 原生读写、PDF 导出与打印子系统、RichEdit / HTML 富文本单元格 ——
它们是文件格式库与输出子系统,不属于网格控件本体。

预置外观样式集(对标品在控件里硬编码几千行 case 上色)也不做:
我们的等价物就是 `.tycss` + typeKey,照抄等于把皮肤职责搬回控件。

### 编辑与提示事件补充

- `OnEditChange`:每一种内建编辑器(文本、数字、密码、掩码、多行、计算器、数值、滑块、日期、下拉)改动时都触发,文字与提交时读的一致;编辑器打开时填进去的初值不算。
- `OnCanEditCell`:除了打开编辑器,粘贴、剪切、填充柄、查找替换、点评分星改格子时也都会问它。
- `OnCanSort`:`AddSortColumn`(Shift+点列头追加次级排序)也会问它。
- `OnScrollHint`:拖纵向滚动条的滑块时,按滑块位置对应的顶行问宿主要提示文字,非空就在滑块旁边显示。
- 双击:只有双击在光标所在的那一格上才进编辑;`OnSelectCell` 拦下的格、树形三角上的双击都不进编辑;勾选格双击就是两次切换,不会多切一次。`OnCanClickCell` 拦下的格不触发 `OnDblClickCell`。不能编辑的树形格上双击是折叠/展开这个节点。
