{ 自绘数据网格 —— 控件本体。

  设计见 docs/design/2026-07-18-grid-control.md。类层次:
      TTyCustomGrid   本单元:几何/窗格/滚动/选择/绘制管线/键鼠/主题(不含数据)
        TTyDrawGrid   纯自绘:内容由 OnDrawCell / OnGetCellText 提供
        TTyStringGrid 完整体:单元格存储 + 编辑 + 排序/过滤/分组/合并 + 剪贴板

  刻意的分工:
  * **列模型**整份复用 tyControls.Columns(TTyHeader/TTyColumns)—— 列宽约束、位置↔索引
    映射、分隔条命中、自动适宽、弹性分配都已在那里实现且有无头测试。
  * **纯几何**放在 tyControls.Grid.Layout(窗格切分、行矩形、虚拟化窗口、行轴命中),
    本单元只负责把控件状态装配成 TTyGridMetrics 再调用它。

  本控件为独立实现,不含任何第三方网格的代码。 }
unit tyControls.Grid;

{$mode objfpc}{$H+}
{ 嵌套过程可以当值传 —— DrawInRowBand 靠它把"绘制动作"收进一个统一的裁剪入口,
  而绘制动作要读绘制循环里的局部变量。 }
{$modeswitch nestedprocvars}

interface

uses
  Classes, SysUtils, ImgList, Types, Math, contnrs, Clipbrd, Controls, Graphics, LCLType, LMessages, StdCtrls,
  ExtCtrls, LazUTF8,
  BGRABitmap, BGRABitmapTypes, BGRATextBidi,
  tyControls.Types, tyControls.Painter, tyControls.Base, tyControls.Columns,
  tyControls.ScrollBar, tyControls.Edit, tyControls.ComboBox, tyControls.DateTimePicker, tyControls.Popover, tyControls.CheckListBox, tyControls.ColorMath,
  tyControls.SpinEdit, tyControls.TrackBar, tyControls.Memo, tyControls.MaskEdit,
  tyControls.CalcEdit, tyControls.Panel, tyControls.Button, tyControls.CheckBox,
  tyControls.Css.Values, tyControls.ImageCollection, tyControls.ImageDraw, tyControls.Dialogs.Color,
  tyControls.StrConsts, tyControls.Controller,
  tyControls.Grid.Layout, tyControls.Grid.Csv;

type
  { 列头筛选下拉里的值列表:每个值右侧显示"有多少行是这个值"。

    计数不能存进 Items.Objects —— 那里放的是勾选状态(TTyCheckListBox 就是这么
    存的,好让状态跟着 Sorted/Delete 一起走)。所以另存一份平行数组,
    与 Items 一起整体重建(搜索框每改一次就重建一次,不存在漂移窗口)。 }
  TTyGridFilterList = class(TTyCheckListBox)
  private
    FCounts: array of Integer;
  protected
    procedure PaintItemContent(P: TTyPainter; const ARowRect: TRect; AIndex: Integer;
      const AStyle: TTyStyleSet); override;
    { **这个下拉不镜像。** 它下面那行 PaintItemContent 把计数列钉在 ARowRect.Right,
      而基类的勾选框槽是 TyCheckBoxSlotRect 从行的**起点**那一侧算的 —— 镜像之后
      两者会挤到同一边:计数压在勾选框上。收口成一个来源之前不该动它,
      而这一句就是那个决定(与 TTyValueListEditor 同样的围栏,见 5c2ceca)。 }
    function RtlRowLayout: Boolean; override;
  public
    procedure SetCounts(const ACounts: array of Integer);
  end;

  { 滚动条三态。"隐藏"只管**显示**,不管能不能滚 ——
    把"不显示"做成"不能滚"是这类开关最常见的错。 }
  TTyGridScrollBarMode = (gsbAuto, gsbAlways, gsbNever);

  { 背景图怎么铺 / 铺到哪。 }
  TTyGridBackgroundMode  = (gbmTile, gbmStretch, gbmCenter);
  TTyGridBackgroundScope = (gbsWholeGrid, gbsBodyOnly);

  TTyGridCellDisplay = (
    gcdText,      { 默认:文字 }
    gcdProgress,  { 进度条,值取 0..100 }
    gcdRating,    { 评分星,值取 0..5 }
    gcdImage,     { 图片:值是 Images 里的索引 }
    gcdButton,    { 按钮:文字是按钮标题,点击走 OnCellButtonClick }
    gcdHyperlink, { 超链接:带下划线的强调色,悬停手型,点击走 OnCellLinkClick。
                    视觉全走 TyGridHyperlink 这个 typeKey —— 不硬编码蓝色。 }
    gcdColor      { 色块:值是 '#RRGGBB'。与 gekColor 编辑器配对 ——
                    从前只有编辑侧、没有显示侧,那一列看起来就是一串脏数据 }
  );

  { 编辑器种类与聚合方式 —— 放在 type 段最前面,因为列类要用它们。 }
  TTyGridEditorKind = (
    gekNone,      { 该格只读 }
    gekText,      { 普通文本 }
    gekNumeric,   { 只收数字(含负号与小数点) }
    gekCheckBox,  { 勾选框:不弹编辑器,点一下就切换 }
    gekPickList,  { 下拉选取:从 OnGetPickList 给的候选里选 }
    gekDate,      { 日期:弹日期选择器 }
    gekColor,     { 颜色:弹取色对话框,值存 #RRGGBB }
    { 以下几种都是把库里**现成的控件**接进来当编辑器,不是另造一套。 }
    gekSpin,      { 数值微调:TTySpinEdit,范围取列的 MinValue/MaxValue }
    gekSlider,    { 滑动条:TTyTrackBar,范围同上 }
    gekRating,    { 星级:**点哪颗星就是几分**,不弹编辑器(与勾选框同一种手感) }
    gekMemo,      { 多行文本:TTyMemo }
    gekMask,      { 掩码:TTyMaskEdit,掩码取列的 EditMask }
    gekTime,      { 时间:TTyDateTimePicker 的 dtkTime }
    gekPassword,  { 密码:TTyEdit 的 PasswordChar }
    gekCalculator,{ 带计算器的数值:TTyCalcEdit }
    gekEllipsis   { 文本 + 格右缘一个"…"按钮:点按钮走 OnEllipsisClick,
                    宿主爱弹什么对话框弹什么。对标 AdvGrid 的 edEditBtn ——
                    它那一族里最常用的一个。文字本身照常可以行内编辑。 }
  );

  { 单元格的**显示**方式(与编辑方式正交:一个格可以显示成进度条、编辑时仍是数值框)。 }
  TTyGridGetCellDisplayEvent = procedure(Sender: TObject; ACol, ARow: Integer;
    var ADisplay: TTyGridCellDisplay) of object;

  { 完全自绘一个单元格。置 AHandled:=True 即接管该格,控件不再画它的内容
    (背景与选中底色仍由控件先铺好,所以宿主只需画自己那部分)。
    ARect 是**整格**的矩形(#267),不管它露出多少;调用期间绘制被裁到这一格可见的部分,
    所以按 ARect 排版就行,不必自己处理被冻结带或边缘遮住的那一段。 }
  TTyGridDrawCellEvent = procedure(Sender: TObject; ACol, ARow: Integer;
    const ARect: TRect; APainter: TTyPainter; var AHandled: Boolean) of object;

  { 单元格提示(悬停显示)。返回空串 = 该格无提示。 }
  TTyGridGetCellHintEvent = procedure(Sender: TObject; ACol, ARow: Integer;
    var AHint: string) of object;

  { 逐行行高(逻辑像素)。不接 = 全部用 DefaultRowHeight。 }
  TTyGridGetRowHeightEvent = procedure(Sender: TObject; ARow: Integer;
    var AHeight: Integer) of object;

  { 排序比较方式。 }
  { 排序时怎么比。gskAuto 只在**列级**有意义 —— 表示"沿用网格的 SortKind"。 }
  TTyGridSortKind = (gskText, gskNumber, gskDate, gskAuto);

  { 选择粒度。gsmCell = 单元格矩形选区(默认);gsmRow = 整行;gsmColumn = 整列。 }
  TTyGridSelectionMode = (gsmCell, gsmRow, gsmColumn);

  { 选区能不能有**好几块**。对标 LCL 的 TRangeSelectMode(grids.pas:150)。
    与 TTyGridSelectionMode 正交:那个说的是"一块选区的粒度是格/行/列",
    这个说的是"能不能同时有好几块"。 }
  TTyGridRangeSelectMode = (rsmSingle, rsmMulti);

  { 行为开关的集合,对标 LCL 的 TGridOption(grids.pas:86)。

    **只收我们真的照办的标志。** LCL 有 32 个;这里 21 个。少掉的 11 个不是
    漏了 —— 是"发布了却不照办"这一类缺陷的唯一防法:一个存在于类型里、
    IDE 里勾得动、控件却当没看见的标志,比根本没有它更坏,因为用户会
    以为自己已经关掉了某个行为。逐条的去留理由与 seam 在
    docs/controls/grid.md 的对照表里。

    **一半的标志在别处已经有名字了。** goColSizing 就是
    `Header.Options` 里的 hoColumnResize,goEditing 就是 `ReadOnly` 取反,
    goRowSelect 就是 `SelectionMode = gsmRow`。这些位在这里**不另存一份** ——
    Options 读它们、写它们,但真相始终只有一处(见 TyGridDerivedOptions
    与 GetOptions/SetOptions)。两处存储一个行为,结果必然是设计器说一套、
    控件做另一套。

    **只增不改序。** 集合成员在 .lfm 里是按**名字**写的(TWriter.WriteSet 走
    GetEnumName),所以插一个成员不会让老窗体读错;但**改名或删名**会让老
    窗体在加载时抛 "Invalid property value",而序号仍然被编译期的 default
    子句和一切 Integer() 强转吃进去。所以:只在末尾追加,不改名、不删除。
    test.grid.options 里的 OptionOrdinalsAreAppendOnly 钉着这条。 }
  TTyGridOption = (
    goVertLine,            { 纵向格线 —— GridLineStyle 的视图 }
    goHorzLine,            { 横向格线 —— GridLineStyle 的视图 }
    goRangeSelect,         { 鼠标/Shift 能拉出一块矩形选区;关掉只剩当前格 }
    goDrawFocusSelected,   { 焦点格在选区里也照画 —— ShowFocusCell 的视图 }
    goRowSizing,           { 在行头槽里拖分隔线改行高(仍需 ShowIndicator) }
    goColSizing,           { 在列头里拖分隔线改列宽 —— hoColumnResize 的视图 }
    goRowMoving,           { 在行头槽里拖动整行重排(仍需 ShowIndicator) }
    goColMoving,           { 拖动列头重排列 —— hoDrag 的视图 }
    goEditing,             { 用户手势能改数据(编辑器 + 粘贴/剪切/填充柄)——
                             ReadOnly 的**反**视图,范围见 ReadOnly 声明处 }
    goTabs,                { Tab 在格之间走;关掉则 Tab 把焦点交给下一个控件 }
    goRowSelect,           { 整行选择 —— SelectionMode = gsmRow 的视图 }
    goDblClickAutoSize,    { 双击列分隔线按内容适宽 }
    goFixedRowNumbering,   { 行头槽里画行号 —— ShowRowNumbers 的视图 }
    goScrollKeepVisible,   { 滚动时把光标格拖进新视口 }
    goHeaderHotTracking,   { 鼠标下的列头段点亮 —— hoHotTrack 的视图 }
    goFixedColSizing,      { 冻结列也能改宽 }
    goDontScrollPartCell,  { 点一个半露的格时**不**把它滚进来 }
    goCellHints,           { 逐格提示(批注 + OnGetCellHint) }
    goTruncCellHints,      { 文字放不下时用完整文本当提示 }
    goCellEllipsis,        { 放不下的单行文字末尾加"…";关掉则硬裁 }
    goRowHighlight,        { 高亮光标所在的整行 }
    { 按住的列头段画成"按下去"的样子。**追加在末尾**(见上面的序号约定)。
      自有位,不是视图:按下态的观感在别处没有第二个开关,FDragCol 也不是它 ——
      那个字段只有在 hoDrag 且该列 coDraggable 时才置位,而"按住了"与"能不能拖"
      是两件事。出厂**关**:这个观感以前根本不存在,默认开会改掉每一张现有窗体,
      而这个属性是来描述现状的,不是来偷偷改现状的。 }
    goHeaderPushedLook,
    { 拖滑块时是不是**边拖边滚**。**追加在末尾**(见上面的序号约定)。

      派生位,真相在两条内嵌滚动条的 `LiveTracking` 上 —— 见 TyGridDerivedOptions。
      关掉之后滑块照样跟手、`OnScroll(scTrack)` 照样发,但 `Position`/`OnChange`
      推迟到松手;方向键、翻页、滚轮不受影响(它们是离散步,原生滚动条也不推迟)。
      出厂**开**:滚动条一直就是实时滚的,出厂值描述现状,不改现状。 }
    goThumbTracking,
    { #462: the cell editor stays open on the cursor's cell while the grid has the focus --
      no F2, double click or first key to start it. **Appended at the end** (see the
      ordinal rule above). An own bit, read by EditorAlwaysShown. It opens only where an
      editor can (ReadOnly, a read-only cell or column, OnCanEditCell and the editor kinds
      that have no resident editor -- check box, rating, colour -- keep it closed), follows
      the cursor, and never takes the focus from outside the grid: with the focus elsewhere
      the edit is closed as before, and it opens again when the focus comes back. Off by
      default: the behaviour is new. A TTyDrawGrid has no cursor and no editor, so it has
      nothing to keep open (as goEditing and goTabs have nothing to act on there). }
    goAlwaysShowEditor
  );
  TTyGridOptions = set of TTyGridOption;

const
  { **别处已经有名字**的那些位。Options 对它们只是一个视图:
    读的时候现算,写的时候推回它们真正的属性去,`FOptions` 里**从不**留副本。

    这条边界是整个设计的支点。留副本的话,`GridLineStyle := glsNone` 之后
    `Options` 里还挂着 goVertLine,设计器于是显示"纵线开着"而屏幕上一根没有
    —— 一个行为两处存储,永远会走岔。

    **无类型常量**(不是 `: TTyGridOptions = ...`):published 属性的 default
    子句只吃编译期常量,加了类型标注在 FPC 里就成了**变量**,那一行编译不过
    ("The default value of a property must be constant")。LCL 的
    DefaultGridOptions(grids.pas:189)是同一个写法。
    也因此这两个常量必须声明在 TTyCustomGrid **之前** —— Pascal 先声明后使用。 }
  TyGridDerivedOptions =
    [goVertLine, goHorzLine, goDrawFocusSelected, goColSizing, goColMoving,
     goEditing, goRowSelect, goFixedRowNumbering, goHeaderHotTracking,
     goThumbTracking];

  { 出厂值。**逐位复刻加这个属性之前的行为** —— 不是复刻 LCL 的
    DefaultGridOptions(grids.pas:189)。三处刻意与 LCL 不同,原因写在
    docs/controls/grid.md 的对照表里:

      goDblClickAutoSize —— LCL 默认关,我们从来就是开的;
      goFixedColSizing   —— LCL 默认关,我们从来没挡过冻结列改宽;
      goCellEllipsis     —— LCL 默认关(硬裁),我们从来就加"…"。

    把这三位改成 LCL 的默认值等于给每一张现有窗体换行为,而这个属性
    本来是要**描述**现状的,不是要偷偷改现状。

    goVertLine/goHorzLine 跟着 GridLineStyle 的 glsBoth 走;
    goColSizing/goColMoving 跟着 TTyHeader 出厂的 [hoColumnResize, hoDrag] 走;
    goHeaderHotTracking 不在里面,因为 hoHotTrack 也不在列头的出厂集合里;
    goThumbTracking **在**里面,因为 TTyScrollBar 出厂 LiveTracking=True。
    这几位是**算出来的**,写在这里只是为了让 default 子句与新控件的实际读数
    一致 —— 不一致的话 TWriter 会漏写或多写。DefaultsMatchAFreshGrid 钉着它。 }
  TyDefaultGridOptions =
    [goVertLine, goHorzLine, goRangeSelect, goDrawFocusSelected, goRowSizing,
     goColSizing, goRowMoving, goColMoving, goEditing, goTabs,
     goDblClickAutoSize, goFixedColSizing, goCellHints, goCellEllipsis,
     goThumbTracking];

type
  { 列聚合方式(汇总带用)。一律只统计**通过过滤的行** —— 筛完总计要跟着变。 }
  { #276: three appended at the end -- the ordinals before them are stored by number
    (SetColumnAggregate) and must not move. gagCountDistinct: how many different trimmed,
    non-empty texts; gagCountFilled: how many non-empty cells (both count text cells too);
    gagCustom: what OnAggregate answers. }
  TTyGridAggregate = (gagNone, gagSum, gagAvg, gagMin, gagMax, gagCount,
                      gagCountDistinct, gagCountFilled, gagCustom);

  { What a display position of a grouped grid holds: a data row, a group's heading row, or
    a group's footer row (#274). The last two are synthetic -- no data row behind them.
    #358: grkTreeFooter, the footer row of a tree node (TreeSubtotals = gtsFooter), synthetic
    too; only a grid that is not grouped has them. }
  TTyGridRowKind = (grkData, grkGroup, grkGroupFooter, grkTreeFooter);
  { When a group gets a footer row of its own, with its subtotals under their columns:
    never (gfNone, the default), only while it is expanded, or also right under the heading
    of a collapsed group. A group under a collapsed ancestor never shows one. }
  TTyGridGroupFooters = (gfNone, gfWhenExpanded, gfAlways);
  { #346: what a click on a group row does. gtButton (the default): the click puts the cursor
    on the row; a double-click, or a click on its expand mark, toggles it. gtRowClick: any
    click toggles it, as every click did before 4.0 (and puts the cursor on it as well). }
  TTyGridGroupToggle = (gtButton, gtRowClick);
  { #354: what a grouped column's rows are grouped by: the cell's text (giValue, the
    default), its first letter, or the year, month or day of the date it holds. }
  TTyGridGroupInterval = (giValue, giFirstLetter, giYear, giMonth, giDay);

  { 宿主自带编辑器的扩展点。

    内建的三种编辑器(文本 / 下拉 / 日期)与两个模态动作(颜色 / 勾选)继续走
    网格自己那条路 —— **刻意不把它们改写成 EditLink**:它们已经被一整批测试盯着,
    重写只为"形式统一"而没有用户可见的收益,风险却是实打实的。
    EditLink 是给"网格答不上来的编辑器"准备的逃生口(自定义控件、第三方控件)。

    生命周期:BeginEdit 时 CreateEditor → SetBounds → SetValue → FocusEditor;
    EndEdit(True) 时 GetValue 写回;控件由 EditLink 自己负责释放。 }
  TTyGridEditLink = class
  public
    { 造一个编辑控件并挂到 AParent 上。返回 nil = 放弃编辑。 }
    function  CreateEditor(AParent: TWinControl; ACol, ARow: Integer): TWinControl; virtual; abstract;
    procedure SetBounds(const ARect: TRect); virtual; abstract;
    function  GetValue: string; virtual; abstract;
    procedure SetValue(const AValue: string); virtual; abstract;
    procedure FocusEditor; virtual; abstract;
    { 返回 True = 这个键被编辑器吃掉了,网格不再处理。 }
    function  HandleKey(var AKey: Word; AShift: TShiftState): Boolean; virtual;
    procedure ReleaseEditor; virtual; abstract;
  end;

  { 宿主给某一格提供 EditLink。留 nil = 用内建编辑器。 }
  TTyGridCreateEditLinkEvent = procedure(Sender: TObject; ACol, ARow: Integer;
    var ALink: TTyGridEditLink) of object;

  { 一条**表头分组**:横跨若干相邻列的上层标题。

    模型刻意做成"平铺一层组"而不是任意深的树:真实报表里两级(分组 + 列)覆盖了
    绝大多数场景,而任意深的树会把命中、拖列、排序按钮归属全部复杂化一个量级。
    需要三级时把组再套一层即可(Level 属性留着),但默认只画两级。

    FirstCol/LastCol 是**列索引**区间(闭区间)。列被拖动重排后组会跟着断开 ——
    这是对的:组的含义是"这几列属于同一类",顺序变了就不再是同一类。 }
  TTyGridHeaderGroup = class(TCollectionItem)
  private
    FText:      TCaption;
    FFirstCol:  Integer;
    FLastCol:   Integer;
    FLevel:     Integer;
    FAlignment: TAlignment;
    procedure Changed;
    procedure SetText(const AValue: TCaption);
    procedure SetFirstCol(AValue: Integer);
    procedure SetLastCol(AValue: Integer);
    procedure SetLevel(AValue: Integer);
    procedure SetAlignment(AValue: TAlignment);
  public
    constructor Create(ACollection: TCollection); override;
    procedure Assign(ASource: TPersistent); override;
  published
    property Text: TCaption read FText write SetText;
    property FirstCol: Integer read FFirstCol write SetFirstCol default 0;
    property LastCol: Integer read FLastCol write SetLastCol default 0;
    { 第几级(0 = 最上面那条带)。目前只画 0 级。 }
    property Level: Integer read FLevel write SetLevel default 0;
    property Alignment: TAlignment read FAlignment write SetAlignment default taCenter;
  end;

  TTyGridHeaderGroups = class(TCollection)
  private
    FOnChange: TNotifyEvent;
  protected
    procedure Update(AItem: TCollectionItem); override;
  public
    constructor Create;
    function Add: TTyGridHeaderGroup;
    { 覆盖 ACol 的那条组(没有就返回 nil)。 }
    function GroupAt(ALevel, ACol: Integer): TTyGridHeaderGroup;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

  { 网格线要画哪几轴。只要横线的报表式表格很常见,从前只有一个全有/全无的开关。 }
  TTyGridLineStyle = (glsNone, glsHorizontal, glsVertical, glsBoth);

  { 空值排在最前还是最后。翻方向时**位置不变** —— 否则一翻向,空行就冒到最上面。 }
  TTyGridBlanksPosition = (gbpLast, gbpFirst);

  { 过滤条件的比较方式。从前只有"包含"一种 —— 数值列想筛 >1000 完全做不到。 }
  TTyGridFilterOp = (
    gfoContains,     { 默认:包含(不区分大小写) }
    gfoEquals,
    gfoNotEquals,
    gfoStartsWith,
    gfoEndsWith,
    gfoGreater,      { 以下四个按**数值**比;非数值格一律不通过 }
    gfoGreaterEqual,
    gfoLess,
    gfoLessEqual,
    { 闭区间(两端都算),按数值比。值里用 TyFilterRangeSep 分隔两个边界。
      为什么是一个独立的比较方式而不是拆成两条 >=/<= :同列多条件之间是 **OR**,
      拆开就变成 OR 了,区间的语义正好相反。 }
    gfoBetween);

  { 一个排序键。多列排序 = 一串键,前面的相等才看后面的。 }
  TTyGridSortKey = record
    Col: Integer;
    Dir: TTySortDirection;
  end;
  TTyGridSortKeys = array of TTyGridSortKey;

  { 网格自己的列。

    **不往共享的 TTyColumn 里塞网格专属字段** —— 它同时被 ListView / TreeView 用着,
    多一个字段就多一份"这三个控件都得管"的负担。派生一个网格自己的列类,
    网格的 TTyColumns 创建它;共享单元只多了一个"可以指定列类"的构造重载。

    有了列级属性,设计期不接任何事件就能配出"这列数字、那列下拉、这列只读"。 }
  TTyGridColumn = class(TTyColumn)
  private
    FEditorKind: TTyGridEditorKind;
    FReadOnly:   Boolean;
    FPickList:   TStrings;
    FAggregate:  TTyGridAggregate;
    FAggregateFormat: string;
    FValidChars: string;
    FMaxEditLength: Integer;
    FSortKind: TTyGridSortKind;
    FMinValue: Integer;
    FMaxValue: Integer;
    FEditMask: string;
    FCharCase: TEditCharCase;
    FDropDownWidth: Integer;
    FUseEditorKind: Boolean;
    FCellDisplay: TTyGridCellDisplay;
    FUseCellDisplay: Boolean;
    FColor:      TTyColor;
    FLayout:     TTextLayout;
    { #488 }
    FTextColor:      TTyColor;
    FFontStyle:      TFontStyles;
    FTitleTextColor: TTyColor;
    FTitleFontStyle: TFontStyles;
    FValueChecked:   string;
    FValueUnchecked: string;
    { #343: GroupIndex + 1, so that a column not yet through its constructor -- the header
      hears of a new column from inside TCollectionItem.Create -- reads as not grouped }
    FGroupLevel: Integer;
    FGroupDirection: TTySortDirection;
    FGoing: Boolean;     { #343: being destroyed -- see TTyCustomStringGrid.ColumnsGroupCols }
    FNotGroupable: Boolean;    { #345: Groupable, stored the other way round (zero = True) }
    FGroupInterval: TTyGridGroupInterval;    { #354 }
    procedure SetGroupInterval(AValue: TTyGridGroupInterval);
    function  GetGroupable: Boolean;
    procedure SetGroupable(AValue: Boolean);
    function  GetGroupIndex: Integer;
    procedure SetGroupIndex(AValue: Integer);
    procedure SetGroupDirection(AValue: TTySortDirection);
    procedure SetPickList(AValue: TStrings);
    procedure SetEditorKind(AValue: TTyGridEditorKind);
    procedure SetCellDisplay(AValue: TTyGridCellDisplay);
    procedure SetColor(AValue: TTyColor);
    procedure SetLayout(AValue: TTextLayout);
    procedure SetTextColor(AValue: TTyColor);
    procedure SetFontStyle(AValue: TFontStyles);
    procedure SetTitleTextColor(AValue: TTyColor);
    procedure SetTitleFontStyle(AValue: TFontStyles);
    procedure SetSortKind(AValue: TTyGridSortKind);
    procedure SetAggregate(AValue: TTyGridAggregate);
    procedure SetAggregateFormat(const AValue: string);
  public
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;
    procedure Assign(ASource: TPersistent); override;
    { 有没有显式设过 EditorKind。没设过就让宿主事件/网格默认值说了算 ——
      光看"等于 gekText"分不清"没设"和"显式设成文本"。 }
    property UseEditorKind: Boolean read FUseEditorKind write FUseEditorKind;
  published
    { gekSpin / gekSlider 的取值范围。 }
    property MinValue: Integer read FMinValue write FMinValue default 0;
    property MaxValue: Integer read FMaxValue write FMaxValue default 100;
    { gekMask 的掩码 —— 交给 TTyMaskEdit 解释,不自造一套掩码语法。 }
    property EditMask: string read FEditMask write FEditMask;
    { gekPickList 下拉的宽度(逻辑像素)。0 = 跟列宽走。
      窄列上的下拉按列宽显示会把候选项截成一小截,这时单独放宽它就够了 ——
      不必为了看清候选去改列宽。 }
    property DropDownWidth: Integer read FDropDownWidth write FDropDownWidth
      default 0;
    { 输入时强制大小写(对标 AdvGrid 的 edUpperCase / edLowerCase)。 }
    property CharCase: TEditCharCase read FCharCase write FCharCase default ecNormal;
    { 只允许输入这些字符(空 = 不限)。按键级过滤,非法键直接不进编辑框。 }
    property ValidChars: string read FValidChars write FValidChars;
    { 编辑框最多输入几个字符(0 = 不限)。 }
    property MaxEditLength: Integer read FMaxEditLength write FMaxEditLength default 0;
    { 这一列的单元格怎么显示。设过之后压过 DefaultCellDisplay,低于逐格与事件。
      "有没有显式设过"用 UseCellDisplay 记 —— 光看"等于 gcdText"分不清
      "没设"和"显式设成文本"(与 UseEditorKind 一模一样的教训)。 }
    property CellDisplay: TTyGridCellDisplay
      read FCellDisplay write SetCellDisplay default gcdText;
    property UseCellDisplay: Boolean
      read FUseCellDisplay write FUseCellDisplay default False;
    { 这一列用什么编辑器。设过之后优先级高于 DefaultEditorKind,低于 OnGetEditorKind。 }
    { #152: saved whenever it was set, gekText included -- that one is the default, so it was
      never written, and a column set to text under a DefaultEditorKind of something else came
      back following the grid. }
    property EditorKind: TTyGridEditorKind read FEditorKind write SetEditorKind
      stored FUseEditorKind nodefault;
    { 整列只读。 }
    property ReadOnly: Boolean read FReadOnly write FReadOnly default False;
    { gekPickList 的候选项(不接 OnGetPickList 时用这个)。 }
    property PickList: TStrings read FPickList write SetPickList;
    { 这一列按什么比。混合表里日期列按文本排会得到 '10/1' < '2/1' —— 排序方式
      本来就该跟着列走,而不是全表一个开关。gskAuto = 沿用网格的 SortKind。 }
    property SortKind: TTyGridSortKind read FSortKind write SetSortKind default gskAuto;
    { 汇总带上这一列显示什么统计。 }
    property Aggregate: TTyGridAggregate read FAggregate write SetAggregate
      default gagNone;
    { #275: a FormatFloat mask for this column's total and subtotals, which may carry its own
      text ('Total: #,##0.00'); it replaces the kind's prefix. Empty (the default) keeps the
      prefix and '0.##' (a count: a whole number). The footer band, the group rows and the
      group footers all write it. }
    property AggregateFormat: string read FAggregateFormat write SetAggregateFormat;
    { 整列的单元格底色。TyColorNone(0,默认)= 不指定,走主题。
      对标 LCL TGridColumn.Color (grids.pas:613)。

      为什么这不违反"视觉值必须走主题令牌":令牌管的是**控件自己**画成什么样,
      而这是宿主给自己的数据上色 —— 与 CellColors[c,r] / SetRowColor 完全同一类,
      那两个早就在了。缺的只是"整列"这一档,而它偏偏是唯一能在设计器里设的一档
      (从前只能写 OnGetCellStyle 事件代码)。

      优先级夹在斑马纹与逐格色之间:主题 → 斑马纹 → **列色** → 行色/格色 → 宿主钩子。
      越靠后越具体。列色不算 HasExplicitBackground —— 它是一整列的背景基调,
      不该像用户手工标黄的那一格那样去压住焦点格底色。 }
    property Color: TTyColor read FColor write SetColor default 0;
    { #488: the column's text colour and font style (VCL's and LCL's TColumn.Font) -- views
      of the cell style: the theme's ink and weight stay unless these say otherwise.
      TextColor 0 (the default) = the theme's; FontStyle is added to the theme's weight
      (bold) and drawn with it (italic, underline, strike-out). After the theme, the
      alternate rows and the column colour, before a row's or a cell's own colour and
      OnGetCellStyle; a selected cell still takes the selection's ink. }
    property TextColor: TTyColor read FTextColor write SetTextColor default 0;
    property FontStyle: TFontStyles read FFontStyle write SetFontStyle default [];
    { #488: the same for the column's title (VCL's and LCL's TColumn.Title.Font), over the
      header section's style (its hover, pressed, sorted and filtered looks included);
      OnGetHeaderStyle still has the last word. }
    property TitleTextColor: TTyColor read FTitleTextColor write SetTitleTextColor default 0;
    property TitleFontStyle: TFontStyles read FTitleFontStyle write SetTitleFontStyle
      default [];
    { 整列的**垂直**对齐(Alignment 管水平)。对标 LCL TGridColumn.Layout
      (grids.pas:617)。从前 VAlign 在 CellAppearance 里写死 tlCenter,
      要改只能接 OnGetCellStyle —— 而 WordWrap 的长文本列想顶端对齐是常事。 }
    property Layout: TTextLayout read FLayout write SetLayout default tlCenter;
    { 这一列的勾选框在数据里写成什么。对标 LCL TGridColumn.ValueChecked /
      ValueUnchecked (grids.pas:627-630)。

      两个都留空(默认)时行为与从前**逐字节相同**:读认 1/true/yes/y 加一个全局的
      TyGridCheckedWord,写 '1' / ''。

      非空时这一列改说宿主的话。修的是写那一侧:ToggleCellChecked 从前不管这一列
      装的是 'Y'/'N' 还是 'true'/'false',一律写 '1' —— 也就是说用户点一下勾选框,
      宿主的数据词汇就被换掉了,而 OnCellEdited 的 ANewText 是 const,连改回来的
      口子都没有。读那一侧是**叠加**:先按本列词汇认,认不出再走内建宽松词表,
      所以已经能读对的表不会因为设了这一对而读错。

      三态的灰显仍写 '2':LCL 的这一对本来就只有两个词,给灰显再加第三个属性
      是本库自己的三态功能的事,不是这条对标的事。 }
    property ValueChecked: string read FValueChecked write FValueChecked;
    property ValueUnchecked: string read FValueUnchecked write FValueUnchecked;
    { #343: the rows are grouped by this column at this level: -1 (the default) not at all,
      0 the outermost level, 1 the next, and so on. The levels are the columns' GroupIndex
      values in ascending order -- a gap is no level (0 and 2 are two levels), and two
      columns with the same value are taken in column order. A TTyStringGrid groups by
      them; GroupByColumns writes them. }
    property GroupIndex: Integer read GetGroupIndex write SetGroupIndex default -1;
    { #343: the order of this level's groups. The header sort orders the rows inside the
      groups and never the groups. }
    property GroupDirection: TTySortDirection read FGroupDirection write SetGroupDirection
      default sdAscending;
    { #345: may the user group by this column -- drag its header into the grouping panel, or
      choose "Group by this column" in the header menu? Code may group by any column. (A
      property of its own, not a member of Options: a set member would make every column
      saved with an explicit Options non-groupable when loaded.) }
    property Groupable: Boolean read GetGroupable write SetGroupable default True;
    { #354: what the rows are grouped by while this column is grouped: the cell's text
      (giValue, the default); its first character, trimmed and upper-cased (a letter of any
      script, a Chinese character is one); or the year, month or day of the date the cell
      holds, read as the grid's date sort reads one (the user's date format). Date groups
      are ordered by date, headed by the year (rsGridGroupYear), the month in the user's
      language (rsGridGroupMonth) or the day (the short date format); their keys
      (GroupInfo.Key) are 'yyyy', 'yyyy-mm', 'yyyy-mm-dd'. A cell that is no date goes into
      the blank group. An OnGetGroupKey that changes a key has the last word for it. }
    property GroupInterval: TTyGridGroupInterval read FGroupInterval write SetGroupInterval
      default giValue;
  end;

  { The column class a grid's header creates (TTyCustomGrid.ColumnClass). }
  TTyGridColumnClass = class of TTyGridColumn;

  { 一格显示成什么。放在这里(而不是 TTyStringGrid 那段)是因为基类要用它
    判断按钮格的命中矩形。 }

  { 单元格级鼠标事件。ACol/ARow 是**数据行**。 }
  TTyGridCellMouseEvent = procedure(Sender: TObject; ACol, ARow: Integer) of object;
  { 否决一次点击。置 ACanClick:=False 会让**整次点击**作废 ——
    光标不动、不进编辑、不切勾选、不触发 OnClickCell。
    只挡住 OnClickCell 而让光标照样跑,是最容易写出来的半吊子实现。 }
  TTyGridCanClickCellEvent = procedure(Sender: TObject; ACol, ARow: Integer;
    var ACanClick: Boolean) of object;
  TTyGridHeaderMouseEvent = procedure(Sender: TObject; ACol: Integer) of object;
  { 能不能按这一列排。置 AAllow:=False 拦下 —— 接服务端排序时的必需品。 }
  TTyGridCanSortEvent = procedure(Sender: TObject; ACol: Integer;
    var AAllow: Boolean) of object;
  { 逐格边框。四支笔各自可开可关,宽度/颜色独立 —— 报表要画分区块粗线、小计行双线。 }
  TTyGridCellBorders = record
    Left, Top, Right, Bottom: Boolean;
    Width: Integer;
    Color: TTyColor;
  end;
  TTyGridGetCellBorderEvent = procedure(Sender: TObject; ACol, ARow: Integer;
    var ABorders: TTyGridCellBorders) of object;

  { 表头格自绘钩子:必填列表头标红、当前排序列高亮。 }
  TTyGridGetHeaderStyleEvent = procedure(Sender: TObject; ACol: Integer;
    var ABackground: TTyFill; var ATextColor: TTyColor;
    var AFontName: string; var AFontSize, AFontWeight: Integer) of object;

  { 列宽 / 行高的交互事件。ASizing 阶段可以改 ANewSize 或否决。 }
  TTyGridSizingEvent = procedure(Sender: TObject; AIndex: Integer;
    var ANewSize: Integer; var AAllow: Boolean) of object;
  TTyGridSizedEvent = procedure(Sender: TObject; AIndex, ANewSize: Integer) of object;
  { 列被拖动重排。 }
  TTyGridColumnMoveEvent = procedure(Sender: TObject; AFromCol, AToCol: Integer;
    var AAllow: Boolean) of object;

  { 内置控件单元格的交互事件。勾选框一勾就该能触发宿主逻辑,
    而不是逼宿主去 OnCellEdited 里认字符串。 }
  TTyGridCanToggleEvent = procedure(Sender: TObject; ACol, ARow: Integer;
    var AAllow: Boolean) of object;
  { --- 撤销栈 ---
    一条记录只记**逆操作需要的最小信息**:哪一格、改之前是什么。
    结构性操作(增删行)也落到这里 —— 它们搬单元格时走的就是 Cells[],
    于是自动被记下来;额外再记一条行数即可。 }
  { 排序怎么排。
      gsmDisplay —— 只置换**显示序**,数据一动不动(默认,今天的行为)。
      gsmData    —— 像 Excel 那样**真的把数据换位置**。排完显示序 == 数据序,
                    于是"排过序就不让合并/不让拖行"那几条限制自动失效。
    gsmData 只在**能安全做到**时才真的物理排:有筛选(会把筛掉的行一起搬)、
    有分组、或数据由回调提供(控件根本不持有数据)时一律退回 gsmDisplay 的行为。
    物理排序是可撤销的 —— 这也是它必须排在撤销功能之后做的原因。 }
  TTyGridSortMode = (gsmDisplay, gsmData);

  { #270: which rows a filter shows in a grid with a tree column.
    tfmWithAncestors: a row that matches, and every ancestor of one (shown though they do
                      not match) -- the default;
    tfmMatchOnly:     the rows that match, each on its own;
    tfmFullBranch:    a row that matches, its ancestors and all its descendants.
    A row hidden with HideRow stays hidden in every mode, and a collapsed node still hides
    what is under it. }
  TTyGridTreeFilterMode = (tfmWithAncestors, tfmMatchOnly, tfmFullBranch);

  { #347: the tree column's lines, a view of --grid-tree-lines (TTyStringGrid.TreeLines).
    tlTheme: this grid says nothing, the theme's value holds; the others name a value. }
  TTyGridTreeLines = (tlTheme, tlNone, tlGuides, tlClassic);
  { #347: the tree column's expand mark, a view of --grid-tree-expander. }
  TTyGridTreeExpander = (teTheme, teChevron, tePlusMinus);
  { #358: where a tree's parents show the aggregates of their descendants: nowhere (gtsNone),
    in the parent row's own cells (gtsOnParent: only the text drawn there changes), or in a
    footer row after the last descendant of each expanded parent (gtsFooter). The prefix keeps
    the names off ComCtrls' TTickStyle (tsNone). }
  TTyGridTreeSubtotals = (gtsNone, gtsOnParent, gtsFooter);

  TTyGridUndoKind = (gukCell, gukRowCount, gukCellAttr, gukRowHeight,
                     gukRowHidden,
                     { 列结构。删列记 gukColDelete(带整列的快照,撤销 = 插回去),
                       插列记 gukColInsert(只需下标,撤销 = 删掉),
                       换位记 gukColMove。三者互为对方的反记录,所以重做也成立。 }
                     gukColDelete, gukColInsert, gukColMove,
                     { #268: a tree node's collapsed flag, written when rows are inserted,
                       deleted or moved (Row, OldHidden = the flag before). }
                     gukTreeCollapsed,
                     { #268: the collapsed flags shifted as rows were inserted or deleted:
                       Row = where, OldCount = +1 (a row went in) or -1 (one came out),
                       OldHidden = the flag of the row that came out. Undone by the opposite
                       shift of the flags as they are THEN, so a node toggled in between keeps
                       its state, and one entry stands for any number of collapsed nodes. }
                     gukTreeRowShift,
                     { #268: the collapsed flags moved with rows that changed places (MoveRow,
                       a physical sort): Rows = pairs (from, to) of the rows that moved. }
                     gukTreeRowMove,
                     { #268: the flags of rows an undo took away, given back when the redo
                       brings the rows back (Rows = those rows). }
                     gukTreeFlagsBack,
                     { #357: the check states of the rows a smaller row count took away, the
                       states before (Rows: each row shl 2 or its state), as gukTreeCollapsed --
                       one entry for them all: every row has a state once the tree was read,
                       and an entry each would overflow the step on a large grid.
                       gukTreeRowShift carries the check state of the row that came out in
                       OldCheck, gukTreeRowMove moves the check states with the flags. }
                     gukTreeCheck,
                     { #357: the check states of rows an undo took away, given back when the
                       redo brings the rows back (Rows as gukTreeCheck's), as gukTreeFlagsBack. }
                     gukTreeCheckBack);

  { 逐格属性的**值快照**。撤销栈不能存 TTyGridCellAttr 的引用 ——
    那个对象会被后来的 MoveEntry 就地改写、被 Remove 释放。

    **Obj 故意不在这里。** 这个栈是值语义的(上面那句就是它的立身之本),
    而 Obj 是宿主的指针、网格不拥有它:把它记进来,就等于允许一次 Ctrl+Z
    交还一个宿主在删掉那一行时已经释放掉的地址 —— 撤销变成 use-after-free,
    而且是网格无从察觉的那一种。代价是撤销**不**把对象槽搬回原位;
    那顶多是"槽位需要宿主照自己的数据重挂一遍",比崩溃便宜得多。
    RestoreAttr 因此也不许**销毁**对象槽,见那里。 }
  TTyGridAttrSnapshot = record
    Present:          Boolean;      { False = 当时这一格根本没有属性条目 }
    ColSpan, RowSpan: Integer;
    HasBackground:    Boolean;
    Background:       TTyColor;
    HasTextColor:     Boolean;
    TextColor:        TTyColor;
    HasAlignment:     Boolean;
    Alignment:        TAlignment;
    HasFontStyle:     Boolean;
    FontStyle:        TFontStyles;
    ReadOnly:         Boolean;
    HasCellDisplay:   Boolean;
    CellDisplay:      TTyGridCellDisplay;
    Comment:          string;
  end;

  { 一整列的**值快照**。撤销栈是值语义的(见 TTyGridAttrSnapshot 的说明),
    所以列也按值存,而不是往栈里塞一个 TTyGridColumn 引用 ——
    那会把对象所有权引进一个纯值的栈,而栈会被裁剪、会被清空。

    新增列属性时**这里要跟着加**,否则删了列再撤销,那个属性会悄悄回到默认值。
    (与 SaveLayoutToString 是同一类约定,但那边只需要"版式"三项,这边要的是
    列的全部身份 —— 两者刻意不共用,免得一边的需求改动牵连另一边。) }
  TTyGridColumnSnapshot = record
    Index:            Integer;      { 原来在第几列 }
    Width:            Integer;
    MinWidth:         Integer;
    MaxWidth:         Integer;
    Position:         Cardinal;
    Alignment:        TAlignment;
    CaptionAlignment: TAlignment;
    Text:             string;
    ImageIndex:       Integer;
    Options:          TTyColumnOptions;
    Tag:              NativeInt;
    { --- TTyGridColumn 自己的 --- }
    EditorKind:       TTyGridEditorKind;
    UseEditorKind:    Boolean;
    ReadOnly:         Boolean;
    PickList:         string;       { 换行分隔 }
    Aggregate:        TTyGridAggregate;
    AggregateFormat:  string;
    ValidChars:       string;
    MaxEditLength:    Integer;
    SortKind:         TTyGridSortKind;
    MinValue:         Integer;
    MaxValue:         Integer;
    EditMask:         string;
    CharCase:         TEditCharCase;
    DropDownWidth:    Integer;
    GroupIndex:       Integer;      { #343 }
    GroupDirection:   TTySortDirection;
    NotGroupable:     Boolean;      { #345: Groupable the other way round, so a zeroed one is True }
    GroupInterval:    TTyGridGroupInterval;    { #354; zeroed = giValue }
    { --- 那一列上的旁挂状态(按列记账的三张表) --- }
    FilterExpr:       string;
    ColFilter:        string;
    ValFilter:        string;
  end;

  TTyGridUndoEntry = record
    Kind:      TTyGridUndoKind;
    Col, Row:  Integer;
    OldText:   string;
    OldCount:  Integer;
    OldHeight: Integer;
    OldHidden: Boolean;
    OldCheck:  Byte;         { #357: a tree node's stored check state (see FTreeChecks) }
    AttrKey:   string;
    Attr:      TTyGridAttrSnapshot;
    { 列结构:gukColDelete 用 Col(插回哪儿)+ ColSnap(整列的身份);
      gukColInsert 只用 Col;gukColMove 用 Col(哪一列)与 OldCount(它要回到的 Position)。 }
    ColSnap:   TTyGridColumnSnapshot;
    { #268: gukTreeRowMove's pairs, gukTreeFlagsBack's rows }
    Rows:      array of Integer;
  end;

  { 属性存储"某一条即将被改动"的通知 —— 撤销记录点挂在它上面。 }
  TTyGridAttrChangingEvent = procedure(const AKey: string) of object;

  { 交给 DrawInRowBand 的绘制动作。用**嵌套过程**类型是因为它要读绘制循环里的
    局部变量(当前行、当前矩形),而这些东西没必要为了传参再抽一个记录出来。 }
  TTyGridBandDraw = procedure is nested;

  { 一次可撤销的操作 = 一串条目。批量操作(粘贴、填充、删行)天然是一条,
    因为它们本来就被 BeginUpdate/EndUpdate 包着。 }
  TTyGridUndoStep = array of TTyGridUndoEntry;

  { 编辑器**显示之前**交给宿主微调一下(改字体、限长、加自定义提示…)。
    拿到的是真正要用的那个控件。比"要么用内建、要么自己写一整个 EditLink"细一档。 }
  TTyGridEditorPropEvent = procedure(Sender: TObject; ACol, ARow: Integer;
    AEditor: TControl) of object;

  { 用鼠标把某一行拖到别处之前问一句。置 AAllow := False 可否决。
    AFrom / ATo 都是**数据行**。 }
  TTyGridRowMoveEvent = procedure(Sender: TObject; AFrom, ATo: Integer;
    var AAllow: Boolean) of object;

  { --- 树形单元格(P8)---
    **控件不持有树**:层级与"有没有孩子"都由宿主回答,与虚拟数据源同一条道理。
    这样百万行的树也不需要控件先把整棵树建起来。 }
  TTyGridNodeLevelEvent = procedure(Sender: TObject; ARow: Integer;
    var ALevel: Integer) of object;
  TTyGridHasChildrenEvent = procedure(Sender: TObject; ARow: Integer;
    var AHas: Boolean) of object;
  { #279: a tree node is about to expand or collapse (AAllow := False keeps it as it is),
    or has. ARow is a data row. }
  TTyGridNodeAllowEvent = procedure(Sender: TObject; ARow: Integer;
    var AAllow: Boolean) of object;
  TTyGridNodeEvent = procedure(Sender: TObject; ARow: Integer) of object;
  { #357: the icon of tree node ARow, an item of TreeImages. AImageIndex arrives -1 and
    AImageName ''; a name the list resolves wins over the index, as everywhere an icon has
    both. }
  TTyGridNodeImageEvent = procedure(Sender: TObject; ARow: Integer;
    var AImageIndex: Integer; var AImageName: string) of object;

  { 拖填充柄产生的一次填充。宿主可以接管(自定义序列、跨列规则等):
    置 AHandled := True 之后控件就不再动数据了。 }
  TTyGridFillEvent = procedure(Sender: TObject; const ASource, ATarget: TRect;
    var AHandled: Boolean) of object;

  { 省略号按钮被点。宿主在这里弹自己的对话框,把结果写进 ANewText;
    置 AAccept:=False 表示用户取消了。 }
  TTyGridEllipsisEvent = procedure(Sender: TObject; ACol, ARow: Integer;
    var ANewText: string; var AAccept: Boolean) of object;
  TTyGridCheckChangeEvent = procedure(Sender: TObject; ACol, ARow: Integer;
    AChecked: Boolean) of object;
  TTyGridRatingChangeEvent = procedure(Sender: TObject; ACol, ARow: Integer;
    AValue: Integer) of object;

  { 复制/粘贴前后的钩子。置 AAllow:=False 可整体拦下。 }
  TTyGridClipboardEvent = procedure(Sender: TObject; var AText: string;
    var AAllow: Boolean) of object;
  { 逐格粘贴。ANewText 可改写,AAllow:=False 跳过这一格。 }
  TTyGridPasteCellEvent = procedure(Sender: TObject; ACol, ARow: Integer;
    var ANewText: string; var AAllow: Boolean) of object;

  { --- B 组:编辑与否决钩子(T6-T10)--- }

  { 这一格能不能编辑。置 AAllow := False 拦下。
    刻意**不复用** OnGetEditorKind 返回 gekNone:那样连显示也一起改掉了
    (勾选框会退化成文本)。"不能改"和"没有编辑器"是两件事。 }
  TTyGridCanEditEvent = procedure(Sender: TObject; ACol, ARow: Integer;
    var AAllow: Boolean) of object;
  { 编辑器内容每变一次发一次(不是提交时)。宿主用它做即时校验/联动。 }
  TTyGridEditChangeEvent = procedure(Sender: TObject; ACol, ARow: Integer;
    const AText: string) of object;
  { 插入 / 删除某一行之前问一句。置 AAllow := False 可否决。 }
  TTyGridCanRowEvent = procedure(Sender: TObject; ARow: Integer;
    var AAllow: Boolean) of object;
  { 非编辑态的回车 / Ctrl+回车。常见诉求:回车 = 打开明细。 }
  TTyGridCellKeyEvent = procedure(Sender: TObject; ACol, ARow: Integer) of object;
  { 拖纵向滚动条时的提示文字。返回空串 = 不显示提示。 }
  TTyGridScrollHintEvent = procedure(Sender: TObject; ARow: Integer;
    var AHint: string) of object;

  { 宿主接管某列的汇总值(中位数、加权平均、来自服务端的数……)。
    置 AHandled := True 之后控件就不再自己算了。 }
  TTyGridColumnCalcEvent = procedure(Sender: TObject; ACol: Integer;
    var AValue: Double; var AHandled: Boolean) of object;

  { 逐格显示格式化(T21)。只改**显示** —— 数据、编辑器里的值、导出
    一律用原值,否则一进编辑就看到格式化后的串,一提交就套两层。 }
  TTyGridGetFormatEvent = procedure(Sender: TObject; ACol, ARow: Integer;
    var AText: string) of object;
  { 宿主接管筛选下拉的候选值(虚拟表 / 只列服务端已知取值)。 }
  TTyGridGetFilterValuesEvent = procedure(Sender: TObject; ACol: Integer;
    AItems: TStrings; var AHandled: Boolean) of object;

  { 超链接单元格被点(T12)。 }
  TTyGridCellLinkEvent = procedure(Sender: TObject; ACol, ARow: Integer) of object;

  { 这一格要不要换行显示。 }
  TTyGridGetCellWordWrapEvent = procedure(Sender: TObject; ACol, ARow: Integer;
    var AWordWrap: Boolean) of object;

  { 逐格外观钩子:宿主按数据决定某一格长什么样(负数标红、超期标黄……)。
    一个钩子覆盖底色/文字色/字体/两轴对齐 —— 分成七八个事件对宿主更难用。
    ARow 是**数据行**,不是显示行:宿主关心的是"这条记录",排序筛选不该影响判断。 }
  TTyGridGetCellStyleEvent = procedure(Sender: TObject; ACol, ARow: Integer;
    var ABackground: TTyFill; var ATextColor: TTyColor;
    var AFontName: string; var AFontSize, AFontWeight: Integer;
    var AHAlign: TAlignment; var AVAlign: TTextLayout) of object;

  { 一格最终的外观。背景那趟与文字那趟都从这里取,**两趟不可能各算各的**。 }
  TTyGridCellAppearance = record
    HasBackground: Boolean;
    Background:    TTyFill;
    { 底色是不是**用户显式指定的**(逐格色/行色/宿主钩子),而不是主题装饰
      (斑马纹、焦点格、选区)。装饰层不许把它抹掉 —— 用户标的颜色是这一格
      最具体的一句话,盖掉它等于把信息弄丢了。 }
    HasExplicitBackground: Boolean;
    { 文字色是不是主题明确给的。没给就退回控件本体的前景色 ——
      这个判断从前每格重做一次,现在随基础外观一起缓存。 }
    HasTextColor:  Boolean;
    TextColor:     TTyColor;
    FontName:      string;
    FontSize:      Integer;
    FontWeight:    Integer;
    HAlign:        TAlignment;
    VAlign:        TTextLayout;
    WordWrap:      Boolean;
  end;

  { 一格的**附加属性**。稀疏:绝大多数格根本没有条目。

    这里把从前散在各处的逐格信息并到一起。分家的直接后果是增删行时容易漏搬其中一种
    —— `ShiftCells` 就只搬了文字、没搬合并区,在合并块上方插一行会让内容跟着走、
    合并框留在原地。并进同一份存储后,搬家是一趟走完的事。

    Background/TextColor/Alignment/FontStyle/ReadOnly 是给后面几批留的槽位,
    现在先只有合并跨度在用。 }
  TTyGridCellAttr = class
  public
    ColSpan, RowSpan: Integer;      { 1,1 = 未合并 }
    HasBackground:    Boolean;
    Background:       TTyColor;
    HasTextColor:     Boolean;
    TextColor:        TTyColor;
    HasAlignment:     Boolean;
    Alignment:        TAlignment;
    HasFontStyle:     Boolean;
    FontStyle:        TFontStyles;
    ReadOnly:         Boolean;
    { 逐格的显示类型(T14)与批注(T13)。放在这里而不是各自开一张表:
      属性存储已经会跟着行置换搬家、会进撤销快照,新开一张表这两件事都得重做。 }
    HasCellDisplay:   Boolean;
    CellDisplay:      TTyGridCellDisplay;
    Comment:          string;
    { 宿主挂在这一格上的任意对象(Objects[ACol,ARow])。放这里而不是另开一张表:
      属性存储已经会跟着行置换搬家 —— 排序、插删行、换行、拖行全都经过
      MoveEntry/Assign,所以对象**不用再写一遍搬家逻辑**就跟着走了。
      另开一张表得把那几条路径逐条重做,而漏搬一条的症状是"排完序拿到别人的记录"
      且一声不响(合并区当年就是这么漏的,见本类开头那段)。

      代价:每条**已有属性**的记录多一个指针(64 位 8 字节)。没有属性的格子
      一分钱不花 —— 稀疏存储里它根本没有条目。

      **网格不拥有它**:不释放、不复制。也正因为它是别人的指针,它不进撤销栈
      (见 TTyGridAttrSnapshot 的说明)。 }
    Obj:              TObject;
    constructor Create;
    { 全是默认值 = 这条可以丢掉,别让稀疏存储攒垃圾。 }
    function IsDefault: Boolean;
    procedure Assign(ASrc: TTyGridCellAttr);
    { 把**可撤销的那些字段**清回默认值,保留 Obj。撤销要还原"当时没有这一条"
      时用它 —— 整条删掉会连宿主挂的对象一起删,而对象不在撤销模型里。 }
    procedure ResetKeepingObject;
  end;

  { 逐格属性的稀疏存储,键空间与单元格文本一致('col:row')。 }
  TTyGridCellAttrStore = class
  private
    FItems: TStringList;      { Sorted + OwnsObjects → 二分查找、自动释放 }
    FOnChanging: TTyGridAttrChangingEvent;
    procedure Changing(const AKey: string);
  public
    constructor Create;
    destructor Destroy; override;
    { 没有条目时返回 nil —— **查询不要凭空建条目**,否则遍历一遍表就把稀疏性毁了。
      Find 拿到的对象**只读**:要改字段就得走 Mutate/Ensure,那两个会先发
      Changing 通知(撤销记录点挂在那里)。绕过它们就地改 = 那次改动撤销不了。 }
    function  Find(const AKey: string): TTyGridCellAttr;
    { 已有条目 → 通知一次并交出对象;没有则 nil。"我要改这条现成的"。 }
    function  Mutate(const AKey: string): TTyGridCellAttr;
    function  Ensure(const AKey: string): TTyGridCellAttr;
    { 与 Ensure 一样建/取条目,但**不发 Changing**。只给撤销模型之外的槽位用
      —— 目前只有 Obj。发通知就等于往撤销栈压一条记录,而那条记录会带着
      一个网格不拥有的指针(见 TTyGridAttrSnapshot)。 }
    function  EnsureQuiet(const AKey: string): TTyGridCellAttr;
    property OnChanging: TTyGridAttrChangingEvent read FOnChanging write FOnChanging;
    procedure Remove(const AKey: string);
    { 条目退化成全默认值时把它丢掉。 }
    procedure DropIfDefault(const AKey: string);
    procedure Clear;
    procedure MoveEntry(const AFrom, ATo: string);
    function  IsEmpty: Boolean;
    function  Count: Integer;
    procedure SnapshotKeys(ADest: TStrings);
  end;

  TTyCustomGrid = class;

  { 网格的表头。TTyHeader 发布的它都发布,只差 MainColumn(#130):那一项在树/列表上决定哪一列
    画树线与图标,网格里没有任何代码读它,4.0 起不再发布。 }
  TTyGridHeader = class(TTyCustomHeader)
  private
    { #169: the grid it heads -- a column's SortKind is a setting the grid has to act on. }
    FGrid: TTyCustomGrid;
  published
    property Height;
    property Columns;
    property SortColumn;
    property SortDirection;
    property AutoSizeIndex;
    property Images;
    property Options;
  end;

  { 网格基类:有几何、有外观,但不规定数据从哪来。 }
  { --grid-hover: what the pointer lights. Read once per frame. }
  TTyGridHoverKind = (ghkCell, ghkRow, ghkColumn, ghkCross, ghkNone);

  TTyCustomGrid = class(TTyCustomControl, ITyScrollBarFrameHost)
  private
    FHeader:           TTyGridHeader;
    FRowCount:         Integer;
    FDefaultRowHeight: Integer;
    FDefaultRowHeightExplicit: Boolean;   { True once set; False = follow --row-height (density) }
    FFixedCols:        Integer;
    FFixedRows:        Integer;
    FFixedRowsBottom:  Integer;
    FFixedColsRight:   Integer;
    FIndicatorWidth:   Integer;
    FShowIndicator:    Boolean;
    FGridLineStyle:    TTyGridLineStyle;
    { 分组表头。空 = 只有一条列头带,与从前完全一致。 }
    FHeaderGroups:     TTyGridHeaderGroups;
    FGroupHeaderHeight:Integer;
    { 内嵌筛选行:列头下面一条带,每列一个输入位。它**不是数据行** ——
      占的是表头那一侧的高度,与分组带同族。 }
    FShowFilterRow:    Boolean;
    FFilterRowHeight:  Integer;   { 0 = 跟列头同高 }
    { 树形列:哪一列画成树(-1 = 不画)。缩进与三角只出现在这一列。 }
    FTreeColumn:       Integer;
    FTreeIndent:       Integer;   { 每一级缩进多少逻辑像素 }
    { #280: --grid-tree-root is 0 -- the roots are drawn flat and always show their children.
      A style value, read once per style change (StyleLayoutChanged), not once per row. }
    FTreeRootFlat:     Boolean;
    FOnGetNodeLevel:   TTyGridNodeLevelEvent;
    FOnGetHasChildren: TTyGridHasChildrenEvent;
    { The tree index (#271): each data row's level, parent, child count and whether a
      sibling follows it, read in one pass over OnGetNodeLevel from row 0 down. Dropped by
      DropTreeIndex whenever the row order, the row count, the data, the tree column or a
      tree event changes, and by TreeChanged; rebuilt on the next question. }
    FTreeIdxValid:     Boolean;
    FTreeIdxBuilding:  Boolean;
    FTreeLevels:       array of Integer;
    FTreeParents:      array of Integer;
    FTreeChildCounts:  array of Integer;
    FTreeNextSibling:  array of Boolean;
    { #348: a tree from a key and a parent column (TreeFromKeys) has its rows in any order:
      FTreePre lists them in the tree's pre-order (a row, then its subtree) and FTreePrePos is
      its inverse. Both empty when the rows are in pre-order themselves (OnGetNodeLevel). }
    FTreePre:          array of Integer;
    FTreePrePos:       array of Integer;
    { #352: counts the builds of the tree index }
    FTreeIdxGen:       Cardinal;
    { 隔行底色。按**显示行号**取,不是数据行号 —— 否则排序筛选之后条纹会跟着
      数据行乱跳,看起来像随机涂色。 }
    FAlternateRows:    Boolean;
    { 行头槽里显示行号(按**显示序**,排序后屏幕第一行仍是 1)。
      从前那条槽只铺了个底、一个数字都不画,而文档管它叫"行号槽"。 }
    FShowRowNumbers:   Boolean;
    FOnGetCellStyle:   TTyGridGetCellStyleEvent;
    FOnGetCellBorder:  TTyGridGetCellBorderEvent;
    FOnGetHeaderStyle: TTyGridGetHeaderStyleEvent;
    FOnColumnSizing:   TTyGridSizingEvent;
    FOnEndColumnSize:  TTyGridSizedEvent;
    FOnRowSizing:      TTyGridSizingEvent;
    FOnEndRowSize:     TTyGridSizedEvent;
    FOnColumnMove:     TTyGridColumnMoveEvent;
    { 全局上下限 —— 自动行高/自适应列宽的护栏,否则一条超长文本能把行撑爆。 }
    FMinRowHeight:     Integer;
    FMaxRowHeight:     Integer;
    FMinColWidth:      Integer;
    FMaxColWidth:      Integer;
    FOnClickCell:      TTyGridCellMouseEvent;
    FOnDblClickCell:   TTyGridCellMouseEvent;
    FOnRightClickCell: TTyGridCellMouseEvent;
    FOnCanClickCell:   TTyGridCanClickCellEvent;
    FOnCellButtonClick:TTyGridCellMouseEvent;
    FOnCanToggleCheck: TTyGridCanToggleEvent;
    FOnCheckBoxChange: TTyGridCheckChangeEvent;
    FOnRatingChange:   TTyGridRatingChangeEvent;
    FOnEllipsisClick:  TTyGridEllipsisEvent;
    FOnGetCellWordWrap:TTyGridGetCellWordWrapEvent;
    FWordWrap:         Boolean;
    { 显式行高的稀疏存储:行号 -> 高度(逻辑像素)。
      从前只有 OnGetRowHeight 回调,网格自己不存 —— 于是拖拽改行高、自动行高
      都**无处落盘**。优先级:显式存储 > 回调 > DefaultRowHeight。 }
    FRowHeights:       TStringList;
    { 正在拖的行分隔线(-1 = 没在拖)。与列那套 FResizeCol 对称。 }
    FResizeRow:        Integer;
    FResizeStartY:     Integer;
    FResizeStartH:     Integer;
    FOnHeaderClick:    TTyGridHeaderMouseEvent;
    FOnHeaderRightClick: TTyGridHeaderMouseEvent;
    { 正被按下的按钮格(-1 = 无)。三态里的 pressed 靠它。 }
    FPressedBtnCol:    Integer;
    FPressedBtnRow:    Integer;
    FGridLineWidth:    Integer;
    { 鼠标当前所在的格(-1 = 不在任何格上)。`TyGridCell:hover` 这条主题规则
      从前永远不会触发,就是因为没人记这个。 }
    FHoverKind:        TTyGridHoverKind;
    FHoverCol:         Integer;
    FHoverRow:         Integer;
    { 鼠标底下的**列头段**(-1 = 不在任何列头上)。与 FHoverCol 分开记:
      那个只在正文格上有值,而列头带上根本不是格 —— 合成一个的话,
      鼠标移到列头会把正文里的 hover 一起点亮。 }
    FHoverHeaderCol:   Integer;
    FHoverCursor:      TTyCursorLoan;   { the hover cursor, lent from Cursor (#154) }
    { 正被**按住**的列头段(-1 = 没有)。goHeaderPushedLook 的状态源。
      与 FHoverHeaderCol 分开:鼠标停在一段上和把它按下去是两回事,按下的那段
      要压过 hover 的观感。也与 FDragCol 分开:后者只在 hoDrag + coDraggable
      时才置位,是"这一列可能要被拖走"的候选,不是"这一段被按住了"。 }
    FPressedHeaderCol: Integer;
    FSpringW:          Integer;   { #155:coAutoSpring 上次分配时的宽度(逻辑像素) }
    { 逐格样式解析的记忆化。**这是 A2 渲染管线逐格化能不掉速的全部原因**:
      按状态组合缓存,绝大多数格状态相同(空集)于是整帧只解析一次;
      只有 hover/选中/被钩子改过的那几格才多解析几次。 }
    FCellStyleStates:  array of TTyStateSet;
    FCellStyleCache:   array of TTyStyleSet;
    { 与 FCellStyleCache 一一对应的**基础外观**(底色/文字色/字体名/字号/字重)。

      单独缓存字号的理由:`ResolveFontSize` 在样式没写 font-size 时会去查
      `--font-size-base` 这个主题变量 —— **按字符串名查表**。它只取决于已经
      记忆化的样式,却被放在逐格路径上,实测每格 32 微秒、占整帧一半。 }
    FCellBaseCache:    array of TTyGridCellAppearance;
    { **跨帧**的单元格文本位图缓存。
      实测(60 帧 x 20 列 x 约 40 行)里,单元格文字占了 94% 的渲染时间:
      每格一次 TextSize(省略号测量,占 57%)+ 一次 TextRect。两者都是
      BGRA 的重活(每次要配字体、走 LCL 字体引擎)。数据静止时同一格
      每帧画的是**一模一样**的东西,所以按外观整体缓存成小位图直接 blit。
      键含文字/字体/字号/字重/颜色/尺寸/对齐 —— 任何一项变了都是新条目,
      因此换主题、改列宽、切深色都不需要显式失效。 }
    FTextCache:        TStringList;   { Sorted;Objects 存 TyKeptTextOf 给的条目(普通内存,不占 GDI 对象,#252),自己拥有 }
    FTextCachePixels:  Int64;         { the pixels FTextCache holds (#83: S^2 per entry at S) }
    FTextCachePixelBudget: Int64;
    FBgTile:           TBGRABitmap;   { the background picture at FBgTileScale times (#83) }
    FBgTileScale:      Integer;
    FBgTileBuilds:     Integer;
    FBidiLayouts:      Integer;       { 建过几次 TBidiTextLayout —— 只给测试,见 BidiLayoutCount }
    { 一次绘制期间的 GridMetrics 记忆化。CellRect/CellVisibleRect/CellPane 都要它,
      于是每格要重算三四次;而每次都得遍历列求冻结带宽、还要为 HeaderBands 分配数组。
      一帧内网格状态不可能变,所以整帧只算一次 —— 实测这是文字之外最大的一块开销。 }
    FMetricsCached:    Boolean;
    FMetricsCache:     TTyGridMetrics;
    { 列的**未加滚动**左缘与宽度(设备像素),按列索引。
      从前 ColumnLeftPx 每次都要从头累加一遍可见列宽,而它在每格要被调好几次
      (CellRect / CellVisibleRect / 格线 / 表头)—— 于是每帧是 O(格数 x 列数)
      次带虚方法的 Items[] 访问。横向滚动**不影响**这份缓存(滚动量在读取时才减),
      所以滚动不必重建它。 }
    FColBasePx:        array of Integer;
    FColWidthPx:       array of Integer;
    { 列的**屏幕次序**(阅读起点那一头是 0)与它的逆:FColOrder[次序] = 列下标,
      FColPlace[列下标] = 次序。与上面两份同时建、同时作废(#111)。 }
    FColOrder:         array of Integer;
    FColPlace:         array of Integer;
    FColCacheValid:    Boolean;
    FColCachePPI:      Integer;
    { --- 脏区重绘 ---
      上一帧的完整表面。滚动时正文那一大块像素是可以整体平移复用的,
      只有露出来的那一条带需要重画。

       Invalidate makes the entire surface stale. A scroll or a paint of known regions
       can reuse it by asking for paint through its own path. }
    FSurface:          TBGRABitmap;
    FSurfaceFresh:     Boolean;
    FSurfacePendingDy: Integer;
    { #255: ranges of columns and data rows, both ends counted. The regions become client
      rectangles at paint time, after any pending scroll has moved the surface. }
    FDirtyCells:       TTyRectArray;
    FDirtyHeader:      Boolean;
    FCellPaintFrames:  Integer;
    FCellPaintBands:   Integer;
    { 批量更新锁。宿主往表里灌数据时,每写一格都 Invalidate 一次:
      没有窗口句柄时几乎免费(headless 测试量不到它),真实窗口上却是一次
      失效调用 —— 灌 90 万格就是 90 万次,界面像死了一样。
      锁住期间只记一笔"欠一次重画",解锁时补上。 }
    FUpdateCount: Integer;
    FPendingInvalidate: Boolean;
    { 真正送到 LCL 的重画次数。批量更新从画面上看不出效果,
      只表现为快慢 —— 给测试一个能直接观测的口子。 }
    FRealInvalidates: Integer;
    { 走过快路径的帧数。脏区重绘从画面上完全看不出来 —— 它要是被
      静默关掉,只会变慢。给测试一个能直接观测"这一帧到底走没走快路径"的口子。 }
    FFastScrollFrames: Integer;
    { 上一次鼠标按下命中的是哪儿。DblClick 拿不到坐标(LCL 的签名里没有),
      而"双击落在哪"决定了它该做什么 —— 双击总是紧跟在一次按下之后,
      所以在按下时记账是**准确**的,比在 DblClick 里回读光标位置可靠。 }
    FLastDownHit: TTyGridHit;
    FShowFooter:       Boolean;
    { 列头图标与 gcdImage 单元格共用的图像源。
      当初自带一份是因为共享单元里的 TTyHeader.Images 声明成了 LCL 的
      TCustomImageList,而 TTyVirtualImageList 并非它的后代 —— 那个属性根本赋不进去。
      该属性现已改成 TTyVirtualImageList,那条理由不再成立;网格仍自带一份,是因为
      这份列表**同时**喂 gcdImage 单元格,不只是列头,两个角色合并要另算一次破坏性变更。
      索引仍走共享的 TTyColumn.ImageIndex。 }
    FImages:           TCustomImageList;
    FFooterHeight:     Integer;
    FScrollX:          Integer;
    FScrollY:          Integer;
    FDragCol:          Integer;   { 正在拖动的列索引;-1 = 没在拖 }
    FDragStartX:       Integer;
    { 这次按住列头期间,列拖动是否已经越过阈值(真的拖过了)。
      "点击列头"的语义(自动排序)挂在**松开**上,而松开时要能区分
      "按下、原地松开"与"按下、把列拖走、再松开" —— 后者不是点击。 }
    FHeaderDragMoved:  Boolean;
    { 行拖动。与列拖动对称:在**行头槽**里按下并越过阈值才算数。
      放在行头槽而不是单元格上 —— 单元格上是框选,不能抢那个手势。 }
    FDragRow:          Integer;   { 正在拖动的**数据行**;-1 = 没在拖 }
    FDragStartY:       Integer;
    FOnRowMove:        TTyGridRowMoveEvent;
    { 编辑器的最小宽度(逻辑像素)。0 = 完全跟着格走(老行为)。
      设大于 0 之后,窄列上的编辑器会自己向右加宽到这个宽度 —— 加宽的是**编辑器**,
      列宽一点没变。加宽不会越过网格右缘。 }
    FMinEditorWidth:   Integer;
    { --- 撤销/重做 ---
      记录点收口在 SetCells 与 SetRowCount 两处:所有改数据的路径最终都经过它们
      (增删行搬格子、粘贴、填充、编辑提交都一样),所以不必去每个功能里各记一遍
      —— 那正是本控件反复漏东西的方式。 }
    FUndoStack, FRedoStack: array of TTyGridUndoStep;
    FUndoOpen:      TTyGridUndoStep;   { 正在攒的这一条 }
    FUndoDepth:     Integer;           { >0 = 在事务里 }
    FUndoBusy:      Boolean;           { 正在撤销/重做 —— 此时不再记录,否则自噬 }
    FUndoLimit:     Integer;
    FUndoOverflow:  Boolean;           { 这一条大到记不下,整条作废 }
    FSortMode:      TTyGridSortMode;
    { 显示序此刻是不是恒等。RebuildOrder 顺手算出来 ——
      比"没排序 and 没分组 and 没筛选"那种启发式判断**更准**:
      按一个本来就有序的列排,结果同样是恒等,启发式却会当成"排过序了"。 }
    FOrderIsIdentity: Boolean;
    FOnGetEditorProp:  TTyGridEditorPropEvent;
    FResizeCol:        Integer;   { 正在拖宽的列;-1 = 没在拖 }
    FResizeMoved:      Boolean;   { #168:按住分隔线之后真的拖动过 }
    FResizeStartX:     Integer;
    FResizeStartW:     Integer;
    FVertScrollBarMode: TTyGridScrollBarMode;
    FHorzScrollBarMode: TTyGridScrollBarMode;
    FBackgroundBitmap: TBGRABitmap;
    FBackgroundMode:   TTyGridBackgroundMode;
    FBackgroundScope:  TTyGridBackgroundScope;
    FHeaderWordWrap:   Boolean;
    FHeaderAutoHeight: Boolean;
    FShowFocusCell:    Boolean;
    { goDontScrollPartCell:MouseDown 期间把 MoveCursor 尾巴上那次
      ScrollIntoView 摁住。做成一个瞬时闸而不是在 MoveCursor 里读标志,
      是因为 LCL 的这个标志只管**点击**,键盘导航照样要把光标滚进视口。 }
    FSuppressScrollIntoView: Boolean;
    FHideSelectionWhenInactive: Boolean;
    FVScroll:          TTyScrollBar;
    FHScroll:          TTyScrollBar;
    FScrollBarAutoHide: TTyScrollBarAutoHide;
    FSyncingScroll:    Boolean;      { 防止程序改 Position 反弹回来 }
    FAutoFillColumns:  Boolean;
    FDefaultColWidth:  Integer;
    FDefaultColWidthExplicit: Boolean;  { True once a host/.lfm pins it; False = follow --column-width }
    FOnTopLeftChanged: TNotifyEvent;
    { 上一次通知过的左上角(列下标 / 显示行位置)。OnTopLeftChanged 按**格**而不是
      按像素触发,所以必须记住上一次是哪一格 —— 我们的滚动是平滑的像素滚动,
      滚三个像素并不换行,那种时候 LCL 里根本不会有事件。 }
    FLastLeftCol:      Integer;
    FLastTopRow:       Integer;
    function  GetColWidths(ACol: Integer): Integer;
    procedure SetColWidths(ACol, AValue: Integer);
    function  GetColCount: Integer;
    function  GetDefaultColWidth: Integer;
    procedure SetDefaultColWidth(AValue: Integer);
    function  GetLeftCol: Integer;
    procedure SetLeftCol(AValue: Integer);
    function  GetTopRow: Integer;
    procedure SetTopRow(AValue: Integer);
    function  GetScrollBars: TScrollStyle;
    procedure SetScrollBars(AValue: TScrollStyle);
    procedure SetAutoFillColumns(AValue: Boolean);
    { GridWidth/GridHeight 的取值器。**必须**是这里的私有方法而不是直接
      `read ContentWidthPx` —— 那两个虚方法声明在下面的 protected 段里,
      属性子句在解析时还看不见它们(FPC 报 "Unknown class field or method")。 }
    function  GetGridWidth: Integer;
    function  GetGridHeight: Integer;
    { 左上角换格了就通知宿主。每一条改变滚动量的路径都要经过它 ——
      少接一条就是"用滚轮滚不发、拖滑块才发"这种最难查的半吊子事件。 }
    procedure NotifyTopLeftChanged;
    procedure SetOnTopLeftChanged(AValue: TNotifyEvent);
    procedure SetHeaderWordWrap(AValue: Boolean);
    procedure SetHeaderAutoHeight(AValue: Boolean);
    procedure SetShowFocusCell(AValue: Boolean);
    function  GetOptions: TTyGridOptions;
    procedure SetOptions(AValue: TTyGridOptions);
    procedure SetHideSelectionWhenInactive(AValue: Boolean);
    procedure SetVertScrollBarMode(AValue: TTyGridScrollBarMode);
    procedure SetHorzScrollBarMode(AValue: TTyGridScrollBarMode);
    procedure SetBackgroundBitmap(AValue: TBGRABitmap);
    procedure SetBackgroundMode(AValue: TTyGridBackgroundMode);
    procedure SetBackgroundScope(AValue: TTyGridBackgroundScope);
    procedure VScrollChange(Sender: TObject);
    procedure VScrollScroll(Sender: TObject; ScrollCode: TScrollCode; var ScrollPos: Integer);
    procedure HScrollChange(Sender: TObject);
    procedure SetScrollBarAutoHide(const AValue: TTyScrollBarAutoHide);
    { 把「指针在本控件身上」转发给两条内嵌条。见 MouseEnter。 }
    procedure NoteHostHover(AHovered: Boolean);
    procedure HeaderChanged(Sender: TObject);
    { #127: 新列起多宽 —— 网格的 DefaultColWidth;装载窗体时答 0,让读进来的列保持原样。 }
    function  NewColumnWidth: Integer;
    procedure SetHeader(AValue: TTyGridHeader);
    procedure SetRowCount(AValue: Integer);
    function  GetDefaultRowHeight: Integer;
    procedure SetDefaultRowHeight(AValue: Integer);
    procedure SetFixedCols(AValue: Integer);
    procedure SetFixedRows(AValue: Integer);
    procedure SetFixedRowsBottom(AValue: Integer);
    procedure SetFixedColsRight(AValue: Integer);
    { 右侧冻结带的像素宽度(末尾 FixedColsRight 个**可见**列的宽度和)。 }
    function  FrozenRightPx: Integer;
    { 实际生效的右冻结列数(不与左固定列重叠)。 }
    function  EffectiveFixedColsRight: Integer;
    { 底部冻结带的像素高度(末尾 FixedRowsBottom 个显示行的高度和)。 }
    function  FrozenBottomPx: Integer;
    procedure SetIndicatorWidth(AValue: Integer);
    procedure SetShowIndicator(AValue: Boolean);
    procedure SetShowGridLines(AValue: Boolean);
    procedure SetShowFooter(AValue: Boolean);
    procedure SetImages(AValue: TCustomImageList);
    procedure SetGridLineWidth(AValue: Integer);
    procedure SetGridLineStyle(AValue: TTyGridLineStyle);
    procedure HeaderGroupsChanged(Sender: TObject);
    procedure SetHeaderGroups(AValue: TTyGridHeaderGroups);
    procedure SetGroupHeaderHeight(AValue: Integer);
    procedure SetAlternateRows(AValue: Boolean);
    { 把"以行下标为键"的旁挂表整体平移(行高、隐藏行)。 }
    { 行数缩小时,把落在新行数之外的**按行记账的状态**清掉。走各自的记录点,
      所以这一步跟着 RowCount 一起可撤销。

      不清的话:换一个更小的数据集再换回大的,行高与隐藏标记会**复活**到
      不相干的行上,而用户没有任何操作产生过它们。
      基类只知道行高;隐藏标记在 TTyStringGrid,由它覆写补上。 }
    procedure TrimRowStateTo(ANewCount: Integer); virtual;
    procedure ShiftRowKeyedTable(AList: TStringList; AFromIndex, ADelta: Integer);
    { 上一个的**列轴对偶**:把"列下标 = 值"的 Name=Value 表整体平移。
      ADelta < 0 时,正落在 AFromIndex 上的那条丢弃(那一列没了)。

      为什么要单独一个:行那边的键是整条字符串(或带 Objects),
      这边是 Name=Value 的 Name —— 存法不同,但规则是同一条。
      **新增一张按列记账的旁挂表时,这里和 ShiftCells 的列分支都要加。** }
    procedure ShiftColKeyedTable(AList: TStringList; AFromIndex, ADelta: Integer);
  protected
    procedure SetShowRowNumbers(AValue: Boolean); virtual;
    { 把行号画进行头槽。ShowRowNumbers 关着时整段跳过。 }
    { 行号画在**调用方给的那条屏幕槽**里(ASlotLeft..ASlotRight),不自己再算一遍 ——
      那条槽与铺底色用的是同一个 IndicatorBandX。 }
    procedure RenderRowNumbers(P: TTyPainter; const M: TTyGridMetrics;
      AHeaderH, ASlotLeft, ASlotRight: Integer); virtual;
    { Does display position APos get a number in the row header? Every position does here;
      the string grid leaves its group footer rows (#274) without one. }
    function  ShowsRowNumber(APos: Integer): Boolean; virtual;
    { The number display position APos shows in the row header: APos + 1 here; the string
      grid's group footer rows (#274) use up none. }
    function  RowNumberAt(APos: Integer): Integer; virtual;
  private
    { #273: a row that is one band rather than cells (a group heading) can ask the vertical
      grid lines to leave out [AFrom, ATo) in screen x. HasRowLineGaps says whether any row
      may, so that a grid without such rows keeps drawing each line in one stroke. }
    function  HasRowLineGaps: Boolean; virtual;
    function  RowLineGap(APos: Integer; const M: TTyGridMetrics;
      out AFrom, ATo: Integer): Boolean; virtual;
    procedure SetWordWrap(AValue: Boolean);
    function  GetRowHeights(ARow: Integer): Integer;
    procedure SetRowHeights(ARow, AValue: Integer); virtual;
    function  GetGridLines: Boolean;
    procedure SetFooterHeight(AValue: Integer);
  protected
    { Options 里没有别处安身的那几位。**protected 而不是 private**:
      派生类与测试都要能看见"自有存储里究竟躺着什么" —— 那条
      "派生位一份副本都不许留" 的不变量,从外面只看 Options 是验不出来的
      (读数是现算的,副本躺在里面也照样对)。 }
    FOptions: TTyGridOptions;
    { Y 落在哪一行的下边界附近(行头槽内才算;底部固定行是上边界,见 RowResizeEdgeY)。
      不在分隔线上返回 -1。
      与列那边的 DividerAtX 对称,所以可见性也跟它一样是 protected ——
      行高拖拽的闸(goRowSizing)收口在这里,派生类要能问、测试要能钉。 }
    function  RowDividerAtY(AX, AY: Integer): Integer;
    { #373: a row frozen at the bottom (FixedRowsBottom) is laid out from the viewport's lower
      side upwards. When it grows its lower edge stays against the viewport and its top edge
      moves, so the top edge is the one it is sized by (RowResizeEdgeY) and a drag upwards makes
      it taller (MouseMove). APos is a display position. }
    function  RowPinnedToFarEnd(APos: Integer; const M: TTyGridMetrics): Boolean;
    { The edge row APos is sized by: its lower one, its top one if RowPinnedToFarEnd. }
    function  RowResizeEdgeY(APos: Integer; const M: TTyGridMetrics): Integer;
    function GetStyleTypeKey: string; override;
    { 行数变了 → 行序间接层失效。基类无序可失效,派生类改写。 }
    procedure InvalidateGridOrder; virtual;

    { 逻辑像素 → 设备像素。几何层收的全是设备像素。 }
    function Dpi: Integer;
    function ScaleI(AValue: Integer): Integer;
    function UnscaleI(AValue: Integer): Integer;

    { 冻结带宽度(设备像素)= 行头槽 + 各固定列宽之和。 }
    { 网格线宽(设备像素)。关掉格线时为 0 —— 这样几何层无需再判 GridLines。 }
    { 某一格自己的状态。**刻意不掺入网格的 CurrentStates** —— 掺进去的话
      鼠标一按下网格进 :active,满屏单元格会跟着集体变样(勾选框那次就是这么栽的)。 }
    function CellStates(ACol, ARow: Integer): TTyStateSet; virtual;
    { 逐格解析 TyGridCell,带记忆化。每帧开头调 ResetCellStyleCache。 }
    function ResolveCellStyle(ACol, ARow: Integer): TTyStyleSet;
    { 该格状态组合在缓存里的槽位(顺带把基础外观算好)。 }
    function CellStyleSlot(ACol, ARow: Integer): Integer;
    procedure ResetCellStyleCache;
    procedure UpdateHoverCell(X, Y: Integer);
    procedure SetHoverTarget(ACol, ARow, AHeaderCol: Integer; ARepaint: Boolean = True);
    function HeaderPaintRect: TRect;
    procedure InvalidateRegions(const ACells: TTyRectArray; AHeader: Boolean);
    { 指针形状跟着"这里能不能拖"走。**必须与命中判定同源** ——
      指针承诺了能拖就得真能拖,否则用户会对着一个假暗示较劲。
      (ListView / TreeView 早就这么做了,网格一直漏着。) }
    function  HoverIsHyperlink(X, Y: Integer): Boolean; virtual;
    procedure UpdateHoverCursor(X, Y: Integer);
    { 把一格文字画出来,尽量走缓存。语义与 P.DrawText 一致(含省略号截断)。 }
    procedure DrawCellText(P: TTyPainter; const ARect: TRect; const AText: string;
      const AFontName: string; AFontSize, AFontWeight: Integer; AColor: TTyColor;
      AHAlign: TAlignment; AVAlign: TTextLayout; AWordWrap: Boolean = False);
    { 含右到左码点的那一份格子文本,走 BGRA 的双向布局排。 }
    procedure DrawCellTextBidi(ABmp: TBGRABitmap; AW, AH: Integer;
      const AText: string; AColor: TTyColor; AHAlign: TAlignment;
      AVAlign: TTextLayout; AWordWrap: Boolean);
    procedure ClearTextCache;
    { 作废持久表面(下一帧整幅重画)。 }
    procedure InvalidateSurface;
    property FastScrollFrames: Integer read FFastScrollFrames;
    { 纵向滚动 ADy 像素,并让下一帧走快路径。 }
    procedure ScrollVerticallyBy(ADy: Integer);
    { 把表面上 [ATop, ABottom) 这一段整体上移/下移 ADy 像素(逐扫描行 Move)。 }
    procedure ShiftSurfaceRows(ATop, ABottom, ADy: Integer);
    { 单元格最多跨几行。基类不认识合并,给 1;TTyStringGrid 覆盖成真实跨度。
      脏区重绘用它来决定接缝处要多让出几行。 }
    { 两个**只给测试用**的探针:批量更新与脏区重绘从画面上都看不出效果,
      失效只表现为变慢或留下陈旧像素,必须有能直接观测的口子。
      放 protected —— 测试经访问子类够得着,而它们不该成为对外支持的 API。 }
    property RealInvalidateCount: Integer read FRealInvalidates;
    property SurfaceFresh: Boolean read FSurfaceFresh;
    { #255, for the tests like the two above: how many paints repainted named cells and no
      more, and how many named places wait for the next paint. }
    property CellPaintFrames: Integer read FCellPaintFrames;
    property CellPaintBands: Integer read FCellPaintBands;   { rectangles those paints painted }
    function PendingCellPaints: Integer;
    { The window is asked to paint ARect of the grid again, the picture not being called stale.
      Virtual for the tests, which have no window to ask and want to know what was asked. }
    procedure AskToPaint(const ARect: TRect); virtual;
    { Where the cells of ACells stand now, as rectangles in client coordinates: one for each
      row in view that a range reaches, as wide as the range's cells that show there; rows
      one under the other with the same sides are one rectangle. Empty when none of them is
      in view. M is the frame's geometry, with no band set on it. }
    function RectsOfNamedCells(const ACells: TTyRectArray; const M: TTyGridMetrics): TTyRectArray;
    { 第三个探针,同样只给测试用:文字缓存里有几条。
      双向文字要建 TBidiTextLayout,那是**每串一次**还是**每帧每格一次**,
      画面上看不出任何差别(缓存的位图和刚排好的位图一模一样),
      只表现为变慢 —— TTyMemo 那次每键半秒就是这个形状。
      所以"排版发生在缓存未命中的分支里"这条契约,只能在这里断言。 }
    function TextCacheCount: Integer;
    { The pixels the text cache holds, and the most it may (FOR THE TESTS to lower). }
    function TextCachePixels: Int64;
    property TextCachePixelBudget: Int64 read FTextCachePixelBudget write FTextCachePixelBudget;
    { How many times the background picture has been scaled for a device scale. }
    property BackgroundTileBuilds: Integer read FBgTileBuilds;
    { 第四个探针,同样只给测试用:一共建过几次 TBidiTextLayout。
      **像素证明不了这件事**。双向布局对只有一个 run 的文字(纯拉丁、纯 CJK、
      纯阿拉伯)排出来的结果与裸 TextRect 逐像素相同 —— 把闸门改成恒真,
      "拉丁输出没变"那条断言依旧全绿(实测如此,与 test.bidi.pas 记的
      是同一个陷阱)。所以"拉丁文根本走不到这条路"只能数出来,不能看出来。 }
    property BidiLayoutCount: Integer read FBidiLayouts;
    procedure ResetBidiLayoutCount;
    { 把数据行 AFrom 移到 ATo。基类不持有单元格,什么都不做;
      TTyStringGrid 覆盖成真正的 MoveRow(它会把底色/行高/合并跨度一起搬)。 }
    { 撤销事务的开合。批量更新与撤销事务是**同一对边界** ——
      凡是值得"一次重画"的批量操作,也正是值得"一次撤销"的操作。
      栈住在 TTyStringGrid(基类不持有单元格),所以这里是空钩子。 }
    { 记一笔"行数原来是多少"。栈住在 TTyStringGrid,基类是空钩子。 }
    procedure RecordRowCountUndo(AOldCount: Integer); virtual;
    procedure OpenUndoGroup; virtual;
    procedure CloseUndoGroup; virtual;
    procedure DoRowDragMove(AFrom, ATo: Integer); virtual;
    { 显示序此刻是不是就是数据序(没排序、没分组、没筛选、没隐藏行)。
      不是的话**不允许拖行** —— 把行拖到某个屏幕位置在排过序的表上没有意义:
      松手之后排序会立刻把它放回去,用户只会觉得"拖了没反应"。
      与 MergeSelection 拒绝非数据连续的选区是同一条道理。 }
    function DisplayOrderIsDataOrder: Boolean; virtual;
    function MaxRowSpanHint: Integer; virtual;
    { 行高变了 → 行几何的缓存(前缀和)要失效。基类没有缓存;TTyStringGrid 改写。 }
    procedure InvalidateRowMetrics; virtual;
    { 有没有任何一行设过显式行高。 }
    function  HasExplicitRowHeights: Boolean;
    { 一格最终外观 = 主题 TyGridCell(按状态) → 斑马纹 → 逐格属性 → 宿主钩子。
      ADisplayPos 只用于斑马纹;ARow 是数据行。 }
    function CellAppearance(ACol, ARow, ADisplayPos: Integer;
      const AFrame: TTyStyleSet): TTyGridCellAppearance; virtual;
    { The text colour for a cell painted under the selection fill, when it is one. The base
      grid has no selection, so never; TTyStringGrid answers for the cells it fills. }
    function SelectionInk(ACol, ARow: Integer; const AAppearance: TTyGridCellAppearance;
      out AInk: TTyColor): Boolean; virtual;
    procedure DoGetCellStyle(ACol, ARow: Integer;
      var AAppearance: TTyGridCellAppearance); virtual;
    { 逐格边框:宿主没接钩子时四支笔全关,一个像素都不多画。 }
    procedure RenderCellBorders(P: TTyPainter; const M: TTyGridMetrics); virtual;
    { 这一格能不能点。所有点击路径都必须先问它。 }
    { #168:纵向滑块正被拖(AActive,APos 是提议的 ScrollY)或刚松手。默认什么都不做。 }
    procedure ThumbTracking(AActive: Boolean; APos: Integer); virtual;
    function  CanClickCell(ACol, ARow: Integer): Boolean;
    { 这一格是不是"焦点格"(光标所在)。基类没有光标概念,恒 False。 }
    function  IsActiveCell(ACol, ARow: Integer): Boolean; virtual;
    { 这一**行**是不是光标所在的行(goRowHighlight 用)。基类恒 False。
      与 IsActiveCell 分开而不是拿 `IsActiveCell(FCol, ARow)` 凑:基类根本没有
      FCol 这个东西,凑出来的写法在 TTyDrawGrid 上会答错。 }
    function  IsActiveRow(ARow: Integer): Boolean; virtual;
    function  SelectionIsActive: Boolean; virtual;

    { ---- Options 里落在派生类属性上的那几位 ----

      goEditing 的真身是 TTyStringGrid.ReadOnly,goRowSelect 的真身是
      TTyStringGrid.SelectionMode —— 两个都不在基类上。Options 却必须发布在
      TTyCustomGrid 上(TTyDrawGrid 也要有),所以中间隔一对可改写的钩子。

      基类的实现描述**基类的事实**:没有 ReadOnly 概念 = 永远"可编辑"、
      永远按格选。这不是占位,是真话 —— 所以基类上这两位读出来是常量,
      写进去是空操作,而不是假装存下来了。 }
    function  GetOptEditing: Boolean; virtual;
    procedure SetOptEditing(AValue: Boolean); virtual;
    function  GetOptRowSelect: Boolean; virtual;
    procedure SetOptRowSelect(AValue: Boolean); virtual;
    { #488: ColCount's write. The base adds columns at the end (DefaultColWidth wide) or
      deletes the last ones; TTyStringGrid moves their cells with them. }
    procedure SetColCount(AValue: Integer); virtual;
    { #462: Options has just changed (SetOptions, after every bit is in place). The base
      does nothing; TTyStringGrid opens the editor goAlwaysShowEditor keeps open. }
    procedure OptionsChanged; virtual;
    { goScrollKeepVisible:滚动落定之后把光标拖进新视口。基类没有光标,空实现。 }
    procedure KeepCursorVisible; virtual;
    { 逐格属性查询。基类没有属性存储,恒 nil;TTyStringGrid 改写。 }
    function  FAttrs2Find(ACol, ARow: Integer): TTyGridCellAttr; virtual;
    { 网格自己的列类;列还没建时返回 nil。 }
    function  GridColumn(ACol: Integer): TTyGridColumn;
  protected
    { #344: does the grid keep this Visible column out of the layout? The default keeps
      none. Wired to Header.Columns.ColumnHidden, so the column model's own layout (auto
      fill, auto size, spring, hit) leaves it out as well. A change of the answer is the
      descendant's to announce (ColumnsShownChanged). }
    function  ColumnKeptOut(AColumn: TTyColumn): Boolean; virtual;
    { #344: the columns ColumnKeptOut keeps out have changed: lay the columns out again. }
    procedure ColumnsShownChanged;
    { #114: what AutoSize asks for -- see the body. }
    procedure CalculatePreferredSize(var PreferredWidth, PreferredHeight: Integer;
      WithThemeSpace: Boolean); override;
  public
    { --- 列的显式隐藏 ---
      底层就是 TTyColumn.Options 里的 coVisible;这三个方法只是免得宿主
      自己去记集合运算。隐藏列不占宽度、不被绘制、光标也不会停上去。 }
    procedure HideColumn(ACol: Integer);
    procedure ShowColumn(ACol: Integer);
    { #344: True also for a column the grid keeps out of the layout itself although its
      Visible is on (a grouped column under TTyStringGrid.HideGroupedColumns). }
    function  IsHiddenColumn(ACol: Integer): Boolean;
    { #344: the column takes part in the layout: Visible, and not kept out (ColumnKeptOut).
      Laying out, painting, hitting, the cursor and the visible-only export all ask this. }
    function  ColumnShown(ACol: Integer): Boolean;
    { 从 AFrom 起沿 AStep(+1 = 往阅读终点那头)**按屏幕次序**找第一个**可见**列;
      找不到就原样返回。 }
    function  NextVisibleCol(AFrom, AStep: Integer): Integer;
    { 屏幕上第一个 / 最后一个可见列。 }
    function  FirstVisibleCol: Integer;
    function  LastVisibleCol: Integer;
    { 列在屏幕上排第几(阅读起点那头是 0),以及它的逆。列被拖过之后次序与下标
      就分叉了:下标是列的身份(单元格、事件都按它),次序是它站在哪儿(#111)。
      越界时原样返回传入值。 }
    function  ColumnPlace(ACol: Integer): Integer;
    function  ColumnAtPlace(APlace: Integer): Integer;
    { 从 ACol 起按屏幕次序走 ADelta 步,钳在第一列与最后一列之间。 }
    function  ColumnStep(ACol, ADelta: Integer): Integer;
    { 把 AFrom 拖到 ATo 那儿去行不行:两列得在同一条冻结带里(左固定 / 正文 /
      右冻结),也得在同样的那几个分组表头底下 —— 带与分组都按下标划,拖出去
      就画在别人的地盘上了。 }
    function  ColumnMoveAllowed(AFrom, ATo: Integer): Boolean;

  public
    { 显式行高。设为 <= 0 表示"清掉,回到回调/默认值"。
      **public**:宿主按行设高度是正常用法(示例里"恢复行高"就靠它)。 }
    property RowHeights[ARow: Integer]: Integer read GetRowHeights write SetRowHeights;
    { 列宽,逻辑像素 —— RowHeights 的**列轴对偶**,对标 LCL 的 ColWidths[aCol]
      (grids.pas:1236,与 RowHeights[aRow] 并排声明)。

      从前只有行那一半:改一列的宽度得写
      `TTyColumn(Grid.Header.Columns.Items[i]).Width := 40`,而同一段代码里改行高
      只要 `Grid.RowHeights[r] := 20`。ColumnWidthPx 不算数 —— 它只读、吃的是
      设备像素,而且在 protected 段里,宿主够不着。

      写入走的钳制与拖动改宽**完全一样**:先网格级的 MinColWidth/MaxColWidth,
      再列自己的 MinWidth/MaxWidth(在 TTyColumn.SetWidth 里)。两条路一致,
      不会出现"手拖到 60 是下限、代码写 10 却进去了"。列下标越界不抛异常,
      读回 0、写则忽略(与本单元其余钳制同一条纪律)。 }
    property ColWidths[ACol: Integer]: Integer read GetColWidths write SetColWidths;
    { #488: how many columns there are -- Header.Columns.Count, LCL's name. Every column
      counts, the frozen ones (FixedCols, FixedColsRight) too: they hold data here. LCL's
      ColCount also counts its fixed title column, which here is no column at all (the
      indicator, ShowIndicator / ShowRowNumbers), so an LCL index ACol is ACol - FixedCols
      here when LCL's fixed column is that title column. Written, it adds columns at the
      end, DefaultColWidth wide, or drops the last ones (a string grid drops their cells as
      well). Public, not published: the columns are written to the form file as
      Header.Columns. }
    property ColCount: Integer read GetColCount write SetColCount;
    { 视口里现在装得下几列 —— VisibleRowCount 的列轴对偶(LCL grids.pas:1300)。
      按**看得见的像素**算:横向滚到一半的那一列也算在内,与行那边一致。
      冻结列恒可见,一律计入。 }
    function VisibleColCount: Integer;
    { 全部列 / 全部行加起来有多大(设备像素,与 ClientWidth/ClientHeight 同一坐标空间)。
      对标 LCL 的 GridWidth / GridHeight(grids.pas:1264/:1268)。

      内部一直叫 ContentWidthPx / ContentHeightPx,但那两个在 protected 段里 ——
      宿主想问"内容溢出了没有""把面板收到刚好包住表格"只能自己把列宽再加一遍,
      而那份加法要处理隐藏列和行头槽,正是最容易加错的地方。 }
    property GridWidth: Integer read GetGridWidth;
    property GridHeight: Integer read GetGridHeight;
    { 视口左上角那一格。LeftCol 是**列下标**,TopRow 是**显示位置**(不是数据行:
      排序筛选之后"屏幕最上面那一行"本来就是显示序里的概念,而滚动条也按显示序走)。
      对标 LCL grids.pas:1278/:1297。

      读:第一个不在左冻结带里、且有像素落在正文区的列 / 行。
      写:滚到让那一格贴着正文区左上角;越界钳制,不改光标、不改选区
      —— "把视野挪过去但别动光标"正是它相对 ScrollIntoView 的价值。
      固定列/固定行钉在冻结带里,永远不是滚动窗口的一部分,写进去等于写第一个可滚的。 }
    property LeftCol: Integer read GetLeftCol write SetLeftCol;
    property TopRow: Integer read GetTopRow write SetTopRow;
  protected
    { 表头(列、排序键……)变了之后。基类什么都不做;TTyStringGrid 用它跟随宿主写的
      Header.SortColumn / SortDirection(#127)。 }
    procedure DoHeaderChanged; virtual;
    { 按内容自适应列宽。基类没有数据、什么都不做;TTyStringGrid 改写。 }
    procedure AutoFitColumnWidth(ACol: Integer); virtual;
    { 把点在星级格上的坐标翻成分值并写回。 }
    procedure SetRatingByPoint(ACol, ARow, X, Y: Integer); virtual;
    procedure SetPressedButton(ACol, ARow: Integer);
    procedure GetPressedButton(out ACol, ARow: Integer);
    { 按钮格的按钮矩形(单元格内缩 2 逻辑像素)。不是按钮格时返回空矩形。 }
    function  CellButtonRect(ACol, ARow: Integer): TRect; virtual;
    function  CellDisplayOf(ACol, ARow: Integer): TTyGridCellDisplay; virtual;
    procedure RenderButtonCell(P: TTyPainter; ACol, ARow: Integer;
      const AText: string; const AFrame: TTyStyleSet); virtual;
    { 列头带的高度(设备像素)。**唯一出处** —— 从前 HeaderHeightPx
      在 13 处内联,自适应高度这种"要在每处都成立"的规则没处加。
      (与列轴收口到 ColumnLeftPx、行带收口到 TyGridRowBandRect 同一条纪律。) }
    function HeaderHeightPx: Integer; virtual;
    function GroupLevelCount: Integer;
    function GroupBandHeightPx: Integer; virtual;
    { #345: a band the grid draws above the whole header stack (the string grid's grouping
      panel); 0 = none. The header bands, the filter row and the frozen rows are measured
      from below it; RenderTopBand paints it. }
    function HeaderTopPx: Integer; virtual;
    procedure RenderTopBand(P: TTyPainter; const M: TTyGridMetrics); virtual;
    { 内嵌筛选行那条带的高度(设备像素);关着时 0。 }
    function FilterRowHeightPx: Integer; virtual;
    procedure SetShowFilterRow(AValue: Boolean);
    procedure SetFilterRowHeight(AValue: Integer);
    { 重建列几何缓存。列增删/改宽、行头槽变化、PPI 变化都要让它失效。 }
    procedure BuildColumnCache;
    procedure InvalidateColumnCache;
    function GridLineWidthPx: Integer; virtual;
    procedure Invalidate; override;
    procedure DblClick; override;
    procedure CMMouseLeave(var Msg: TLMessage); message CM_MOUSELEAVE;
    { 阅读方向变了,整幅几何都换了边 —— 列缓存按**逻辑**像素存(那一份不变),
      但横向滚动条的镜像开关、以及所有画出来的东西都得重来一遍。
      LCL 自己只 Invalidate + AdjustSize,不会回头重跑我们手写的滚动条装配;
      与 TTyListBox.CMBiDiModeChanged 同一个缺口、同一个补法。 }
    procedure CMBiDiModeChanged(var Msg: TLMessage); message CM_BIDIMODECHANGED;
    function FrozenWidthPx: Integer; virtual;
    { 冻结带高度(设备像素)= 列头带 + 固定行 * 行高。 }
    function FrozenHeightPx: Integer; virtual;
    { 页脚汇总带高度(设备像素)。它钉在视口底部、不参与滚动。 }
    function FooterHeightPx: Integer; virtual;
    { 逐行行高(逻辑像素)。基类恒为 DefaultRowHeight;派生类可按行覆盖。
      **吃数据行** —— 显式行高与 OnGetRowHeight 都按数据行记账。 }
    function RowHeightOf(ARow: Integer): Integer; virtual;
    { 同上,但吃**显示位置**。冻结带的厚度是按"显示在带子里的那几行"算的,
      直接把显示位置喂给 RowHeightOf 就会取到另外几行的高度(排序后必然错)。
      分组行没有数据行,按默认行高 —— 与 RowTops 同一条规则。 }
    function RowHeightOfDisplay(APos: Integer): Integer;
    { 行高前缀和(设备像素),喂给几何层。全等高时返回空数组 = 走统一行高快路径。 }
    function RowTops: TTyIntArray; virtual;

    { 把控件当前状态装配成纯几何层要的度量。所有几何都必须经由它,
      不允许任何地方另算一套 —— 那正是绘制/命中漂移的源头。 }
    function GridMetrics: TTyGridMetrics; virtual;

    { **在第 APos 行所属的那条横向带里**画点什么。裁剪与外层求交(脏区重画
      限定的那条带),完全不相交时**根本不调用** ADraw。

      为什么要包一层而不是"记得先设 ClipRect":这条规则此前在四处各写一遍
      (行号 / 横格线 / 选区外框 / 填充柄),每一处都是漏了才发现的。
      把绘制动作交进来之后,"忘了裁剪"这件事在结构上不再可能发生 ——
      不经过这里就压根画不出来。 }
    procedure DrawInRowBand(P: TTyPainter; APos: Integer;
      const M: TTyGridMetrics; ADraw: TTyGridBandDraw);
    { 同上,但裁到某个**九宫格窗格**(行轴 + 列轴都管)。跨满整幅宽度的 chrome
      走 DrawInRowBand,而有列归属的(选区外框、填充柄)走这个 ——
      用行带的话,冻结列那一侧就漏掉了。 }
    procedure DrawInPane(P: TTyPainter; APane: TTyGridPane;
      const M: TTyGridMetrics; ADraw: TTyGridBandDraw);
    { #355: the display position hit at client height AY -- TyGridRowAt, unless a descendant
      draws something over the rows there (pinned group rows), whose position it answers
      then. CellAt and the other hit tests ask this. }
    function  RowPosAt(AY: Integer; const M: TTyGridMetrics): Integer; virtual;
    { #355: how far down the client a row at display position APos must lie to be seen -- the
      body's top, unless rows are pinned over the top of the body. ScrollIntoView brings a
      row below it. }
    function  RowViewTop(APos: Integer; const M: TTyGridMetrics): Integer; virtual;
    { #355: the bottom of the band at the top of the body that a scroll's fast path draws
      anew instead of moving its pixels (rows pinned there); 0 when there is none. }
    function  PinnedBandBottom(const M: TTyGridMetrics): Integer; virtual;

    { --- 横轴镜像(RTL)-------------------------------------------------------

      本控件这一帧的横轴要不要镜像。**按类回答,不按实例**:默认跟着窗体的阅读方向
      (TControl.IsRightToLeft),后代在自己的 x 命中还没和绘制收口成一个来源之前
      覆写成 False。与 TTyListBox.RtlRowLayout 同一条约定,
      `grep -n "RtlLayout"` 就是"谁镜像了"的诚实清单。

      **BiDiMode 不 published** —— 见 tests/test.parity.pas 的
      LyingPropertiesStayUnpublished。阅读方向从窗体继承,不在网格上单独摆一个开关。 }
    function RtlLayout: Boolean; virtual;

    { 逻辑 x(恒从左往右累加)→ **屏幕 x** 的唯一变换,以及它的精确逆。

      做的是"把已经排好的一份平铺整体反射一次",而不是"倒着再累加一遍":
      反射一份无缝平铺仍然无缝,两列之间不可能长出一道 1px 的缝;凡是由列矩形
      派生出来的东西(单元格、格线、表头段、筛选位)自动落在对的地方,不必各写
      第二个公式。反射用 LCL 的 BidiFlipRect(controls.pp:2966)—— 那五行算术
      别人已经写对了,重抄一遍只是多一个可能写错的减号。

      逆走 1px 宽矩形的同一个 BidiFlipRect,不是手写 `VW-1-X`:
      "X 落在 ToScreenRect(R) 里"与"ToReadingX(X) 落在 R 里"必须是**同一个谓词**,
      手写的那一版差半格就是"画在右边、点在左边"。

      LTR 下两者都是恒等 —— 所以 LTR 的每一个像素与本次改动之前逐字节相同。 }
    function ToScreenRect(const ARect: TRect): TRect;
    function ToReadingX(AX: Integer): Integer;
    { 屏幕矩形 → 阅读空间。反射是**对合**(反射两次回到原处),所以它的实现就是
      ToScreenRect —— 单独起个名字是为了让调用点读得出方向,免得下一个人以为
      那里少了一个逆函数。凡是判据里带方向性比较符(`>` / `<`)的地方都先经过它,
      比较符本身就一个字都不用改。 }
    function ToReadingRect(const ARect: TRect): TRect;

    { 行头/行号槽在**屏幕**上的 x 区间(半开)。返回 False = 不显示。

      从前这条边界在四处各写一遍 `x < ScaleI(FIndicatorWidth)`:绘制底色
      (RenderChrome)、行号槽(RenderRowNumbers)、命中(CellAt)、行高拖拽
      (RowDividerAtY)、拖行手势(MouseDown)。LTR 下四份都从 x=0 起算,
      写几遍都一样;RTL 下这条槽整条换到右边,**漏掉任何一份就是一处画在一边、
      答在另一边**。收口在这里之后,换边只写一次。 }
    function IndicatorBandX(out ALeft, ARight: Integer): Boolean;

    { **前导**冻结带(行头槽 + 左固定列)在屏幕上的 x 区间。LTR 下 = [0, FrozenWidthPx),
      RTL 下整条钉在视口右沿。返回 False = 没有冻结带。
      它与 IndicatorBandX 是同一条带的两截,反射的是同一次。 }
    function LeadFrozenBandX(out ALeft, ARight: Integer): Boolean;

    { 正文(可滚动列)那条横带的 x 区间。等价于 gpBody 窗格的横向范围。
      冻结带盖住滚过来的正文列这条规则原先在四处各写一遍
      (ColumnAtX 的守卫、GetLeftCol、列头段裁剪、页脚/分组小计裁剪),
      RTL 下"被盖住的是哪一侧"跟着换边 —— 同样只该写一次。 }
    procedure BodyBandX(const M: TTyGridMetrics; out ALeft, ARight: Integer);
    { 把第 ACol 列(可滚动列)的可见段裁进正文带。返回 False = 整列都被冻结带盖住。
      ALeft/AWidth 传入的是完整列矩形,传出的是裁过的那一段。 }
    function ClipColToBody(const M: TTyGridMetrics; ACol: Integer;
      var ALeft, AWidth: Integer): Boolean;

    { 从第 AFirst 列到第 ALast 列(含)的横向跨度,屏幕像素。
      RTL 下首列在右、末列在左,直接 `Left(first) .. Left(last)+Width(last)`
      会写出一个**反向矩形**(分组表头整条消失、跨列合并格画成空)。
      两个调用方(表头分组带、跨列合并)都走这里,方向无关。 }
    function ColumnSpanX(AFirst, ALast: Integer; out ALeft, ARight: Integer): Boolean;

    { 第 ACol 列的**尾缘** —— 拖它改的就是这一列的宽度。
      LTR 下是右缘,RTL 下是左缘。DividerAtX 与拖动位移都走它,
      于是"看得见的那条分隔线"和"拖起来变宽的那一列"不可能是两列。
      #374: a column pinned to the far end (ColumnPinnedToFarEnd) takes its leading edge instead. }
    function ColumnResizeEdgeX(ACol: Integer): Integer;
    { #374: a column frozen on the right (FixedColsRight) is laid out from the viewport's far
      side inwards. When it widens its outer edge stays against the viewport and the edge facing
      the body moves, so that inner edge is the one it is sized by (ColumnResizeEdgeX) and a drag
      away from the far side widens it (MouseMove). The rows frozen at the bottom do the same
      (RowPinnedToFarEnd, #373). }
    function ColumnPinnedToFarEnd(ACol: Integer): Boolean;

    { 方向键在列上走一步的**次序增量**。ADelta 是"往屏幕右边走 +1 / 左边走 -1",
      返回的是屏幕次序(ColumnPlace,阅读起点那头是 0)该加多少 —— RTL 下取反。
      抽成一个函数而不是在 KeyDown 里
      写两个 `if RtlLayout`:方向键漏翻是本程序记在案的第三号静默故障,
      而每一处都只是一个减号,review 时几乎看不出来。 }
    function ArrowColStep(ADelta: Integer): Integer;

    { 第 ACol 列左边界的客户区横坐标(设备像素)——**列轴几何的唯一出处**。
      固定列钉在冻结带里不随横向滚动;正文列随 ScrollX 平移。
      CellRect 与 ColumnAtX 都必须走它,否则绘制与命中会分叉。
      RTL 下它在出口反射一次,于是十六个消费者一起换边。 }
    { ColumnLeftPx 的出口反射。抽出来只为一件事:两条 return 路径
      (右冻结列 / 其余列)必须反射同一次 —— 只反射一条就是右冻结带留在原地。 }
    function MirrorColX(ALogicalLeft, ACol: Integer): Integer;
    function ColumnLeftPx(ACol: Integer): Integer; virtual;
    function ColumnWidthPx(ACol: Integer): Integer;
    { 横坐标落在哪一列 —— ColumnLeftPx 的逆;不在任何列上时答 -1。 }
    function ColumnAtX(AX: Integer): Integer; virtual;

    { 网格线颜色:优先取 TyGridLine 的 background,主题没定义时退回本体的 border-color
      —— 让只写了 TyGrid 一条规则的皮肤也能画出可辨认的格子。 }
    function GridLineColor(const AFrame: TTyStyleSet): TBGRAPixel;
    { #197. The width of one direction's lines. GridLineWidth at its default leaves it to the theme
      (--grid-line-h-width, --grid-line-v-width; 0 hides them); anything else is the host's word.
      glsHorizontal and glsVertical are the host asking for that direction, so a skin that hides it
      does not get the last word; glsBoth, which is the default, leaves both to the theme. }
    function GridLinePx(AHorizontal: Boolean): Integer;
    { #197. One part as the theme gives it, then this grid's own '--grid-*' tokens. The theme's
      rules read the same names through var(), but a rule is resolved once for the whole theme,
      so one control's override is laid over what comes back. GridPart is PartStyle's view (the
      control's font and ink), GridPartPlain the model's. }
    procedure ApplyPartTokens(var AStyle: TTyStyleSet; const AKey: string; const AStates: TTyStateSet);
    function GridPart(const AKey: string; const AStates: TTyStateSet): TTyStyleSet;
    function GridPartPlain(const AKey: string; const AStates: TTyStateSet): TTyStyleSet;
    { AName from this grid's StyleOverride alone: the theme's value of that name is already in the
      rule it feeds, and asking it here too would undo a skin that writes the rule outright. }
    function OverrideColor(const AName: string; ADefault: TTyColor): TTyColor;
    { One straight rule, ARect in layout pixels. AOn/AOff: its dash, 0 for solid, the pattern
      starting from APhase along its length. }
    procedure PutRule(P: TTyPainter; const ARect: TRect; AHorizontal: Boolean; const AColor: TBGRAPixel;
      AOn, AOff, APhase: Integer);
    { The lines where a frozen band meets the scrolling body, and the shadow under them. }
    procedure RenderFrozenEdges(P: TTyPainter; const M: TTyGridMetrics);
    { What goes over the cells and the grid lines. }
    procedure RenderOverlay(P: TTyPainter; const M: TTyGridMetrics; const AFrame: TTyStyleSet); virtual;

    { 用某个 typeKey 的 background 填一块区域;该键没定义背景就什么都不画
      (于是那块区域透出网格表面本色 —— 这正是"皮肤没写就优雅退化"的做法)。 }
    procedure FillRegion(P: TTyPainter; const ARect: TRect; const AKey: string);

    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    { 指针进/出本控件 = 内嵌滚动条显示 / 开始倒计时。规则见
      docs/controls/scrollbar.md §7。 }
    procedure MouseEnter; override;
    procedure MouseLeave; override;
    { 列头上 X 处的分隔条索引(拖它改列宽);没命中返回 -1。 }
    function  DividerAtX(AX: Integer): Integer;

    { 该列是否显示筛选按钮。基类不筛,恒 False。 }
    function ShowsFilterButton(ACol: Integer): Boolean; virtual;
    { 这一列在不在过滤中 / 是第几顺位的排序键 / 一共几个排序键。
      基类没有数据模型,一律答"没有";TTyStringGrid 改写。
      放在基类是因为**表头渲染在基类**,而它需要这三个答案。 }
    { 全表有没有任何合并区。没有就让格线走"整条画完"的快路径 ——
      逐段画要多出 列数 x 行数 次 FillRect,不能让没用合并的表白白付这个钱。 }
    function HasMergedCells: Boolean; virtual;
    { 两个格是不是属于**同一个**合并区。是的话它们之间的那条边界不该画线。 }
    function SameMergedCell(ACol1, ARow1, ACol2, ARow2: Integer): Boolean; virtual;
    function ColumnFilterActive(ACol: Integer): Boolean; virtual;
    function SortRankOf(ACol: Integer): Integer; virtual;
    function SortColumnCountOf: Integer; virtual;
    { 列头上筛选按钮的槽(命中与绘制共用)。 }
    { 排序三角在这一段里占掉的宽度(没有排序时为 0)。绘制端与漏斗定位端
      从前各算一遍 —— 同一个式子的两份拷贝。 }
    function HeaderSortGlyphW(ACol: Integer): Integer;
    { 表头漏斗(筛选按钮)的圆心横坐标,屏幕像素。**绘制与命中的唯一出处**。 }
    function HeaderFunnelCenterX(ACol: Integer): Integer;
    function HeaderFilterRect(ACol, AHeaderH: Integer): TRect;

    { 列头图标从哪份图像列表取。Header.Images 有货就用它,否则用网格自己的 Images。

      从前列头图标只认 FImages,而 TTyHeader.Images 是**published** 的 ——
      设计器里给它赋一份列表,什么都不会发生,也没有任何提示。那不是"没实现",
      是一个骗人的属性。回落到 Images 是因为 gcdImage 单元格与列头共用一份列表
      是这里的常态(声明处有说明),一份接好就够用;Header.Images 是**覆盖**,
      与 TTyListView.HeaderImageList 同一套规则。

      一旦设了 Header.Images 就它说了算,哪怕那个下标它画不出来 ——
      会静默回落的覆盖不叫覆盖。 }
    function HeaderImageList: TCustomImageList; virtual;
    { 列头里每一列的分段:底色、标题文字、排序字形。 }
    procedure RenderHeaderSections(P: TTyPainter; const M: TTyGridMetrics;
      AHeaderH: Integer); virtual;

    { 列头带 / 行头槽 / 固定列区的填充。绘制次序即遮挡次序,必须与 CellAt 的判定次序一致:
      列头横跨整幅并盖住左上角 → 行头槽 → 固定列。 }
    procedure RenderBackgroundBitmap(P: TTyPainter; const M: TTyGridMetrics;
      const R: TRect); virtual;
    procedure RenderChrome(P: TTyPainter; const M: TTyGridMetrics); virtual;
    { 逐格背景。与文字分成两趟:文字那趟在派生类里(基类不知道数据从哪来),
      而背景只取决于格的**状态**,基类就能画完 —— hover/选中/斑马纹/逐格底色
      因此对三层都自动生效。 }
    procedure RenderCellBackgrounds(P: TTyPainter; const M: TTyGridMetrics); virtual;
    { 分组表头带。没有分组时什么都不画。 }
    procedure RenderHeaderGroups(P: TTyPainter; const M: TTyGridMetrics); virtual;
    { 内嵌筛选行:每列一个输入位,显示该列当前的过滤表达式。
      ATop = 它的顶边(列头带之下)。基类不知道过滤条件是什么,
      文字由 FilterRowText 提供 —— TTyStringGrid 改写它。 }
    procedure RenderFilterRow(P: TTyPainter; const M: TTyGridMetrics;
      ATop: Integer); virtual;
    { 某列筛选位里要显示的文字。基类恒空。 }
    function  FilterRowText(ACol: Integer): string; virtual;

    { 这一行折起来没有。基类没有折叠状态,恒 False;TTyStringGrid 改写。
      绘制在 TTyDrawGrid 这一层,而状态在派生类 —— 靠它把两边接起来。 }
    function  NodeCollapsedOf(ARow: Integer): Boolean; virtual;
    { #359. The tree column is drawn, hit and keyed as a tree: a tree column is set and,
      in TTyStringGrid, the grid is not grouped -- while it is, grouping wins and the tree
      column is a plain column (no indent, mark or lines; a click or a tree key acts on no
      node). The base grid has no grouping. }
    function  TreeInForce: Boolean; virtual;
    procedure SetTreeColumn(AValue: Integer);
    procedure SetTreeIndent(AValue: Integer);
    procedure SetOnGetNodeLevel(AValue: TTyGridNodeLevelEvent);
    procedure SetOnGetHasChildren(AValue: TTyGridHasChildrenEvent);
    { The tree index is stale: the next question rebuilds it. Cheap; call it freely. }
    procedure DropTreeIndex;
    procedure EnsureTreeIndex;
    { #348. True when the tree is built from a key and a parent column instead of
      OnGetNodeLevel; TreeKeyText gives a row's key (AParent False) or its parent's key. The
      base grid has no such columns. }
    function  TreeFromKeys: Boolean; virtual;
    function  TreeKeyText(ARow: Integer; AParent: Boolean): string; virtual;
    { #348. The index from the keys: a row's parent is the first row whose key is its parent
      text (none, or itself: a root); a row in a loop of parents is a root; levels and the
      pre-order follow, siblings in data order. About linear in the rows. }
    procedure BuildTreeIndexFromKeys;
    { #348. The row at position APos of the tree's pre-order, and the position of row ARow:
      the data order itself when the rows are in tree order (OnGetNodeLevel). }
    function  TreePreRow(APos: Integer): Integer;
    function  TreePrePos(ARow: Integer): Integer;
    { #352. The tree comes into being or is made of other rows: the string grid works its
      nodes' start states (TreeExpandedLevels) out again from scratch. Nothing in the base. }
    procedure TreeStartOver; virtual;
    { #280. The indent slot a row's mark and own line sit in: its level, one less under
      --grid-tree-root: 0, where a root (-1) has neither mark nor slot. }
    function  TreeSlotLevel(ARow: Integer): Integer;
    { The x, in reading space of the cell ACellR, of the line through slot ALevel: the
      centre of a mark ASize wide placed at the slot's start, as TreeToggleRect places it. }
    function  TreeSlotLineX(const ACellR: TRect; ALevel, ASize: Integer): Integer;
    { --grid-tree-expander: plus-minus }
    function  TreeMarkBoxed: Boolean;
    { #347: the lines --grid-tree-lines gives this grid: tlNone, tlGuides or tlClassic, never
      tlTheme. What DrawTreeLines draws. }
    function  TreeLinesInForce: TTyGridTreeLines;
    { #347: --grid-tree-buttons is not 0: the expand marks are drawn and can be clicked. }
    function  TreeButtonsShown: Boolean;
    { --grid-tree-lines-color; #350: without it the colour a tree view's lines have in the
      same theme -- --treeview-lines-color, or a tree view's border colour }
    function  TreeLineColor(const AFrame: TTyStyleSet): TBGRAPixel;
    { The tree lines through row ARow's tree cell (--grid-tree-lines), clipped to it; drawn
      under its text. #350: what a tree view draws in the same theme (the base theme gives the
      grid's tokens the tree view's values); a root has no line of its own. }
    procedure DrawTreeLines(P: TTyPainter; ARow: Integer; const AFrame: TTyStyleSet);
    { The lines of DrawTreeLines through the tree cell ACell (in view: AVis) of display position
      APos: node ANode's ancestors' verticals and, with AOwn, ANode's own elbow. #358: a tree
      footer row of ANode carries its ancestors' lines only. }
    procedure DrawTreeLinesIn(P: TTyPainter; ANode, APos: Integer; const ACell, AVis: TRect;
      AOwn: Boolean; const AFrame: TTyStyleSet);
    { #280. classic: whether the line of node ANode's level goes on below display position
      APos -- a row with ANode's parent is SHOWN after APos. NodeHasNextSibling answers for
      the data; after a sort, a filter or hidden rows the shown rows are what the lines are
      drawn from. }
    function  TreeLineContinues(ANode, APos: Integer): Boolean; virtual;
    { Row ARow's mark in ARect (TreeMarkRect): the chevron, or under plus-minus the boxed
      +/- on the row's own line; clipped to the part of the cell in view. }
    procedure DrawTreeMark(P: TTyPainter; ARow: Integer; const ARect: TRect;
      ACollapsed: Boolean; AColor: TTyColor; const AFrame: TTyStyleSet);
    { #287. The rectangle of row ARow's mark in the WHOLE tree cell, as its text is laid out
      in it, in screen coordinates; empty when the row has no mark. TreeToggleRect is this
      cut to the part of the cell in view. }
    function  TreeMarkRect(ARow: Integer): TRect;
    { #280. The largest half a boxed +/- on row ARow's line can have and stay inside its mark
      rectangle (its indent slot, cut by the cell's edge and the row's height); below 1 it
      does not fit at all. }
    function  TreeBoxLimit(ARow: Integer): Integer;
    { the half of row ARow's boxed +/-: the default size, smaller when the slot is }
    function  TreeBoxHalf(P: TTyPainter; ARow: Integer): Integer;
    { #357. Where row ARow's mark slot ends in its tree cell, in the cell's reading space and
      before the cell's padding: what follows it (the string grid's check box and icon slots,
      then the text) starts there. The classic elbow runs to it. }
    function  TreeMarkEnd(ARow: Integer): Integer;
    { #357. How much the check box and icon slots of row ARow's tree cell take, gap included:
      the text moves right by it (TreeContentLeft). None in the base grid. }
    function  TreeAdornWidth(ARow: Integer): Integer; virtual;
    { #357. Draws those slots of row ARow (shown at display position ADisplayPos) in its tree
      cell, after the lines and the mark; AInk is the colour of the cell's text. Nothing in
      the base grid. }
    procedure DrawTreeAdornments(P: TTyPainter; ARow, ADisplayPos: Integer; AInk: TTyColor;
      const AFrame: TTyStyleSet); virtual;

    { 单元格内容。基类不画任何内容(它不知道数据从哪来)——由派生类改写。
      在 chrome 之后、格线之前调用。 }
    procedure RenderCells(P: TTyPainter; const M: TTyGridMetrics;
      const AFrame: TTyStyleSet); virtual;
    { 底部汇总带。基类只铺底色,内容由派生类填。 }
    procedure RenderFooter(P: TTyPainter; const M: TTyGridMetrics;
      const AFooterRect: TRect; const AFrame: TTyStyleSet); virtual;

    { ITyScrollBarFrameHost:两条内嵌条贴边摆,由它们把本控件的框画回自己那块矩形上。
      必须与 RenderTo 里 DrawFrame 用的是同一份样式。 }
    function ScrollBarFrameStyle: TTyStyleSet;
    { ITyScrollBarFrameHost:这两条是本控件自己的内嵌条(点它们焦点归本控件)。 }
    function EmbedsScrollBar(ABar: TTyScrollBar): Boolean;
    { 分窗格绘制的总入口。无头可测:直接对着任意 canvas 画,不需要窗口句柄。 }
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer); virtual;
    procedure RenderGridLines(P: TTyPainter; const M: TTyGridMetrics;
      const AFrame: TTyStyleSet); virtual;
    procedure Paint; override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;

    procedure SetScrollX(AValue: Integer);
    procedure SetScrollY(AValue: Integer);
    property ScrollX: Integer read FScrollX write SetScrollX;
    property ScrollY: Integer read FScrollY write SetScrollY;

    { 内容总尺寸与最大可滚距离(设备像素)。滚动量必须钳在 [0, Max],
      否则能把内容滚出视口、留下一片空白还回不来。 }
    function ContentHeightPx: Integer; virtual;
    function ContentWidthPx: Integer; virtual;
    function MaxScrollY: Integer;
    { #170:顶部固定行的高度(设备像素),滚动范围里要扣掉它。 }
    function FixedRowsHeightPx: Integer;
    function MaxScrollX: Integer;

    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer;
      MousePos: TPoint): Boolean; override;
    function DoMouseWheelHorz(Shift: TShiftState; WheelDelta: Integer;
      MousePos: TPoint): Boolean; override;

    { 视口 = 客户区扣掉可见滚动条占去的那条。所有几何都用它,而不是 ClientWidth/Height,
      否则最后一行/列会钻到滚动条底下。 }
    function ViewportW: Integer;
    function ViewportH: Integer;
    { 按内容与视口决定两条滚动条的可见性、范围与位置。 }
    procedure UpdateScrollBars; virtual;
    { 把当前滚动量推给滑块。**每一次程序性滚动都必须调它** —— 滚轮、键盘跟随、
      ScrollIntoView 改的都只是 FScrollX/Y,不同步的话内容滚了滑块还停在原处。

      virtual 的理由和旁边的 UpdateScrollBars 一样,而且是被这一条逼出来的:
      这两个方法头上原本各有一句 `if (FVScroll = nil) or (FHScroll = nil) then Exit`,
      而"那扇窗到底开不开"只能拿探针去数,数不到就没法判它是守卫还是死码
      (测量记录在实现处)。没有这个座,SyncScrollBars 那一条就只能靠读代码猜。 }
    procedure SyncScrollBars; virtual;
    { The vertical bar moved under the user's hand (a drag, a click on the track or an
      arrow, a wheel or key routed to the bar): APosition is the bar's new Position. The
      default scrolls the grid there by pixels, which is all the grid ever did. A subclass
      that scrolls by something else (a data-aware grid moving whole records) overrides it
      and sets the bar's range and position itself in UpdateScrollBars / SyncScrollBars.
      Not called while the grid itself is pushing a value into the bar; a subclass that
      writes the bar's Position outside those two methods guards its own override. }
    procedure DoVScroll(APosition: Integer); virtual;
    { The column class the header is built with. Called once, from the constructor, before
      any field of a subclass has been set up -- an override returns a class and touches
      nothing else. }
    function ColumnClass: TTyGridColumnClass; virtual;
    { The collection class the header is built with -- a TTyColumns descendant with typed
      accessors of its own (a data-aware grid's Columns). Same rules as ColumnClass. }
    function ColumnsClass: TTyColumnsClass; virtual;
    procedure Resize; override;
    procedure Loaded; override;   { #155 }
    { #280: the style changed (a theme, StyleOverride, a controller): --grid-tree-root is read
      again here, and the row order rebuilt when it changed }
    procedure StyleLayoutChanged; override;
    { #280: --grid-tree-root: 0 }
    function  TreeRootFlat: Boolean;
    { An open in-place editor follows its cell after the layout moved: a scroll, a column
      or row size, the control's own size. Called where those settle (UpdateScrollBars,
      the two scroll setters) and again before every paint, so a path that changes the
      layout without passing through them is caught on the next frame. The base grid has
      no editor. }
    procedure EditorFollowCell; virtual;
    { Header gestures that have finished, for a subclass to report in its own terms (a
      data-aware grid's OnTitleClick, OnColumnSized, OnColumnMoved). The defaults do nothing;
      the grid's own events are unchanged and fire as before.
      HeaderSectionClicked: a left press on the body of section ACol (not on a divider) was
      released on the same section without dragging the column away -- a click on the title.
      ColumnSized: the user let go of a column's divider after dragging ACol's width.
      ColumnMoved: the user's drag has just moved a column from display position AFromPos to
      AToPos (Header.Columns' Position). }
    procedure HeaderSectionClicked(ACol: Integer); virtual;
    procedure ColumnSized(ACol: Integer); virtual;
    procedure ColumnMoved(AFromPos, AToPos: Integer); virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    { 整表背景图。控件**不持有**这张位图的所有权 —— 宿主给什么用什么,
      宿主负责释放(与 Images 同一约定,免得两边都以为对方会 Free)。 }
    property BackgroundBitmap: TBGRABitmap
      read FBackgroundBitmap write SetBackgroundBitmap;
    property BackgroundMode: TTyGridBackgroundMode
      read FBackgroundMode write SetBackgroundMode default gbmStretch;
    property BackgroundScope: TTyGridBackgroundScope
      read FBackgroundScope write SetBackgroundScope default gbsWholeGrid;
    { 列头标题换行显示。 }
    property HeaderWordWrap: Boolean
      read FHeaderWordWrap write SetHeaderWordWrap default False;
    { 列头带高度按最高的那个标题自适应(Header.Height 当作下限)。 }
    property HeaderAutoHeight: Boolean
      read FHeaderAutoHeight write SetHeaderAutoHeight default False;
    property VScrollBar: TTyScrollBar read FVScroll;
    property HScrollBar: TTyScrollBar read FHScroll;

    { **行序间接层** —— 全设计的中心不变量。
      排序/过滤只置换"显示序",而选择、光标、编辑一律按**稳定的数据行**记账,
      于是重排之后光标不会跑到别的数据上去。基类是恒等映射;TTyStringGrid 排序后覆写。

      约定:所有对外 API(CellRect / CellAt / Col,Row / Cells)吃的都是**数据行**;
      只有几何层(TyGridRowRect / TyGridVisibleRows)按显示序工作。 }
    function DisplayToData(APos: Integer): Integer; virtual;
    { 数据行 → 显示序。**被过滤掉的行返回 -1**(它没有显示位置)。 }
    function DataToDisplay(ARow: Integer): Integer; virtual;
    { 实际参与显示的行数。过滤后 < RowCount;几何层用的是它,不是 RowCount。 }
    function DisplayRowCount: Integer; virtual;

    { How many rows the VIEWPORT currently holds -- a viewport metric, the same thing
      LCL's TCustomGrid.VisibleRowCount means (grids.pas:1301, body at 2274). LCL's own
      PageUp/PageDown do NOT page by it: they count only the rows FULLY on screen -- see
      PageRowStep (#57).

      It is NOT "how many rows survived the filter". That is DisplayRowCount (or its
      alias FilteredRowCount), and it used to be what this name returned on
      TTyStringGrid -- so paging maths ported from LCL compiled and computed garbage:
      with 10000 filtered-in rows it paged 10000 rows at a time. Both metrics are
      Integer, so nothing warned anybody. Hence the split, and hence the guard in
      test.parity.grid.

      Faithful to LCL down to the off-by-one: LCL answers
      `VisibleGrid.Bottom - VisibleGrid.Top`, i.e. one LESS than the number of rows
      touching the viewport, so a page leaves one row of overlap -- that is why the
      last row of a screen is still the first row of the next one after PageDown. The
      overlap is dropped when the whole grid fits, exactly as LCL's
      `if GridHeight<=ClientHeight then inc(Result)` does. }
    function VisibleRowCount: Integer;
    { How many rows PageUp/PageDown move: the rows FULLY on screen, minus one, exactly as
      LCL's TCustomGrid pages (grids.pas VK_PRIOR/VK_NEXT: FullVisibleGrid.Bottom -
      FullVisibleGrid.Top). From the top row of a screen, PageDown lands on its last full
      row, and each page keeps one row of overlap. A partly shown row at either edge does
      not count, so a page never jumps past what the user could read. At least 1: LCL moves
      nothing when fewer than two rows fit, which leaves the key dead. (#57) }
    function PageRowStep: Integer;
    { The data row ADelta rows from ARow ON SCREEN (#139). Keys move by what the user sees:
      on a sorted, filtered or grouped grid, or one with hidden rows, the data row next to the
      cursor's is not the one shown next to it. Group headings are stepped over; a step past
      either end stops at the last row shown there. ARow itself when no other row is shown. }
    function RowStep(ARow, ADelta: Integer): Integer;
    { True when every row is shown, in data order: what the fill handle and row dragging,
      which work on runs of data rows, need. DisplayOrderIsDataOrder alone also answers True
      when only the last rows are filtered out. }
    function RowsShownInDataOrder: Boolean;

    { 单元格所属窗格。**吃的是显示位置 APos,不是数据行** —— 这里的两个判据
      (`< FixedRows` / `>= DisplayRowCount - FixedRowsBottom`)本来就只在显示序里
      成立;从前喂数据行,没排序时两者相等所以看不出来,一排序就把格子判进错的窗格,
      求交后成空矩形、行静默变空白。空间写进签名,别再靠约定。
      被筛掉的行(APos < 0)没有显示位置,只按列分窗格。
      RTL 下答案在出口整体换边 —— 见 CellPaneLtr。 }
    function CellPane(ACol, APos: Integer): TTyGridPane;
    { 上面那一个按**列的角色**(左固定 / 右固定 / 正文)选带的那一半,
      不带镜像。拆开是为了让"换边"只有一处。 }
    function CellPaneLtr(ACol, APos: Integer): TTyGridPane;

    { 单元格的几何矩形,客户区坐标 —— **未裁剪**。派生类可覆写(合并区)。绘制时要先裁到所属窗格;
      正文列横向滚到冻结带底下的那一段就在这里被裁掉。 }
    function CellRect(ACol, ARow: Integer): TRect; virtual;

    { 单元格**实际可见**的矩形 = CellRect ∩ 所属窗格。CellAt 正是它的逆:
      被冻结带盖住的部分本来就点不到,所以不变量必须以可见矩形表述,而非几何矩形。 }
    function CellVisibleRect(ACol, ARow: Integer): TRect;

    { #255: PAINT THESE CELLS AGAIN, AND LEAVE THE REST OF THE PICTURE. LCL's four, by LCL's
      names. ACol is a column's index and ARow a DATA row, as in CellRect and Cells[]; a
      range counts both its ends (Left..Right columns, Top..Bottom rows). A name outside the
      grid is passed over, and so is a cell that is not in view: nothing of it is shown.

      For a host that changes what a cell shows without telling the grid any other way -- a
      draw grid's host above all, whose data the grid never sees. Invalidate paints every
      cell in view; these paint the ones named, into the picture the grid keeps between
      paints, and what is on screen afterwards is pixel for pixel what Invalidate would have
      left. While that picture is not good anyway -- before the first paint, after an
      Invalidate, inside BeginUpdate -- they are an Invalidate. }
    procedure InvalidateCell(ACol, ARow: Integer);
    procedure InvalidateRow(ARow: Integer);
    procedure InvalidateCol(ACol: Integer);
    procedure InvalidateRange(const ARange: TRect);

    { --- 树形单元格的几何与查询 ---
      层级由宿主给(OnGetNodeLevel);控件只负责缩进、三角的几何、
      以及把折叠翻译成显示序。**public**:宿主要自绘树形列、或者自己做命中,
      拿到的必须是控件正在用的那一份几何。 }
    function  NodeLevelOf(ARow: Integer): Integer;
    { OnGetHasChildren when it is assigned (a node loaded on demand may say True with no
      rows under it yet); otherwise whether the row has a child among the data rows. }
    function  NodeHasChildren(ARow: Integer): Boolean;
    { From the tree index (#271). A level more than one deeper than the row above counts as
      one deeper; a negative level counts as 0. NodeParent is -1 for a root, and for every
      row when there is no tree. NodeChildCount counts direct children among the data rows. }
    function  NodeParent(ARow: Integer): Integer;
    function  NodeChildCount(ARow: Integer): Integer;
    function  NodeHasNextSibling(ARow: Integer): Boolean;
    { The host's levels changed without the grid knowing (a tree fed by OnGetNodeLevel
      from data the grid does not hold): read them again, rebuild the order, repaint. }
    procedure TreeChanged;
    { 这一格的内容左边界(树形列上要为缩进和三角让位)。 }
    function  TreeContentLeft(ACol, ARow: Integer): Integer;
    { 展开/折叠三角的矩形。**命中与绘制共用它** —— 分成两份迟早对不上
      (本库在填充柄、分组三角上都是这么守的)。没孩子时返回空矩形。 }
    function  TreeToggleRect(ARow: Integer): TRect;
    { 展开/折叠三角**那一笔**。树形列与分组行各画一次,所以方向判断只写在这里 ——
      两处各写一遍,正是分组行的三角上次被漏掉的原因。

      折叠态朝**阅读前进的方向**(LTR 朝右、RTL 朝左),展开态一律朝下:向下是
      "已经展开在下面"这条竖轴上的事实,与从哪一头读无关。 }
    procedure DrawToggleGlyph(P: TTyPainter; const ARect: TRect; ACollapsed: Boolean;
      AColor: TTyColor);
    { 落在合并区内的坐标归到基准格。基类无合并,原样返回。 }
    procedure MapToBaseCell(var ACol, ARow: Integer); virtual;

    { 点命中,客户区坐标 —— **CellVisibleRect 的逆**(见上:被冻结带盖住的部分点不到)。 }
    { 批量改数据时把重画锁住,结束后只重画一次。可嵌套。
      任何要连续写很多格/很多行的宿主都该用它。 }
    procedure BeginUpdate;
    procedure EndUpdate;
    function CellAt(AX, AY: Integer): TTyGridHit;

    { 把某个单元格滚进可视区(最小移动量)。光标一旦走出视口就得靠它跟上,
      否则按方向键会"把光标走丢"。 }
    procedure ScrollIntoView(ACol, ARow: Integer);
    property TabStop default True;
    { 主题接线。 }
    { LCL 标准布局属性 —— 基类没有发布它们,必须在这里发布。
      漏发布的后果只在**运行时流式化**才暴露(设计器里写了 Anchors,启动时报
      "Unknown property: Anchors"),编译期完全看不出来。 }
  protected
    { 列模型(含列集合、列头高度、排序列、自动适宽列)。 }
    property Header: TTyGridHeader read FHeader write SetHeader;
    { 数据行数(不含列头与固定行)。 }
    property RowCount: Integer read FRowCount write SetRowCount default 0;
    { 统一行高,逻辑像素(P0 不支持可变行高)。 }
    { Left unset it follows the theme's --row-height (22 classic / 32 modern); set it and that
      value wins and is streamed (a dense report grid can still pin its own). See TTyListView. }
    property DefaultRowHeight: Integer read GetDefaultRowHeight write SetDefaultRowHeight stored FDefaultRowHeightExplicit;
    { 新建列的宽度 —— DefaultRowHeight 的列轴对偶,对标 LCL 的 DefaultColWidth
      (grids.pas:1237)。InsertColumn / InsertCols 建出来的列按它起宽。

      与 DefaultRowHeight 同一套规则:没被显式写过时跟着主题的 `--column-width`
      走(密度轴因此也能管列宽),写过之后那个值说了算并被写进 .lfm。
      主题没定义这个变量就是 100 —— 与从前 TTyColumn.Width 的 `default 100` 一致,
      所以什么都不设时行为逐字节不变。

      **不追溯改已有列**:LCL 的 SetDefColWidth 会把所有没被显式设过宽的列一起改,
      而我们的列没有"这一列的宽度是不是显式设过"这一位可查 —— 追溯就得靠猜,
      猜错的代价是用户调好的列宽被抹掉。要统一改宽请遍历 ColWidths[]。 }
    property DefaultColWidth: Integer read GetDefaultColWidth write SetDefaultColWidth
      stored FDefaultColWidthExplicit;
    { 让**每一列**分掉多余的宽度,按各自的 TTyColumn.SizePriority 加权。
      对标 LCL 的 AutoFillColumns(grids.pas:1224,默认 False)。

      与 hoAutoResize / Header.AutoSizeIndex 的区别:那一对只让**指定的一列**
      吸收剩余宽度,别的列纹丝不动。真要"表格随窗口一起变宽、各列按比例跟着变",
      从前只能宿主自己在 OnResize 里遍历改列宽 —— 而多列分配的算法
      (TTyColumns.DistributeSpring)其实早就在库里,只是**零调用点**,
      从来没有任何控件够得着它。

      两个开关都开时 AutoFillColumns 先跑、AutoSizeIndex 后跑,后者压前者
      —— "整体铺满,再让某一列吃掉最后的零头"是能讲通的组合,反过来不是。 }
    property AutoFillColumns: Boolean read FAutoFillColumns write SetAutoFillColumns
      default False;
    { 滚动条三态,横纵各一。gsbNever 只是不显示 —— 键盘/滚轮照样能滚到底。
      **published** 而不是 public:从前它们在 public 段里,于是设计器上根本
      看不到这两个属性 —— 一个只用设计器的用户压根没法关掉网格的滚动条。 }
    property VertScrollBarMode: TTyGridScrollBarMode
      read FVertScrollBarMode write SetVertScrollBarMode default gsbAuto;
    property HorzScrollBarMode: TTyGridScrollBarMode
      read FHorzScrollBarMode write SetHorzScrollBarMode default gsbAuto;
    { LCL 用一个 TScrollStyle 表达上面那两个(grids.pas:1293,默认 ssAutoBoth)。
      同名同类型地补上,于是 `ScrollBars := ssNone` 与 .lfm 里的 ScrollBars=ssNone
      都能用。存储仍是上面那一对,所以 `stored False` —— 两处都写进 .lfm 的话,
      后读到的那一行会静默推翻先读到的(与 GridLines/GridLineStyle 同一条纪律)。

      映射:ssNone=两条都 Never;ssHorizontal/ssVertical=那一条 Always、另一条 Never;
      ssBoth=两条 Always;ssAuto* 同理但用 Auto。读回时找不到对应组合
      (比如横 Auto 纵 Always)就答最接近的 ssAutoBoth —— 这是 LCL 表达不了的状态,
      而我们的两个属性才是真相。 }
    property ScrollBars: TScrollStyle read GetScrollBars write SetScrollBars
      stored False default ssAutoBoth;
    { 行为开关的总入口,对标 LCL 的 TCustomGrid.Options(grids.pas:1280)。

      **这是设计器里唯一一处能把网格的交互行为一次看全的地方。** 在此之前
      这些开关散在四个不同的对象上:格线在 GridLineStyle,改列宽/拖列/列头
      点亮在 `Header.Options` 里(要展开子对象才看得到),只读在 ReadOnly,
      整行选择在 SelectionMode,行号在 ShowRowNumbers —— 而改行高、拖行、
      双击适宽、"…"截断这几条**根本没有开关**,想关掉只能改库。

      **它不是第二份存储。** 一半的位没有别的家,存在 FOptions 里;另一半
      (TyGridDerivedOptions)现读现算、写回原主。所以
      `GridLineStyle := glsNone` 之后 `goVertLine in Options` 立刻是 False,
      `Options := Options - [goColSizing]` 之后 `Header.Options` 里的
      hoColumnResize 立刻没了 —— 两个方向都真的通,各有一条测试钉着。

      **.lfm 会同时写 Options 和那几个具名属性**,这是有意的,不是遗漏:
      两边都由 TWriter 从**同一份状态**算出来,不可能互相矛盾,谁后读到都
      收敛到同一个值(SetOptions 只在某一位**真的翻了**时才写回原主,所以
      重复赋值是幂等的)。手改 .lfm 把两边写拧了才会有歧义,那时后读到的赢。

      与 GridLines/ScrollBars 那几个**别名**不同:那些是同一个概念的另一个
      名字,所以 `stored False`;Options 里有一半是它自己的存储,`stored False`
      会让 goRangeSelect 之类整个流不出去。 }
    property Options: TTyGridOptions read GetOptions write SetOptions
      default TyDefaultGridOptions;
    { 焦点格要不要画外框。gsmRow 模式下整行都是选中底色,不画外框就
      看不出光标在哪一格 —— 所以默认开着。
      **published**:从前在 public 段,设计器里看不见。 }
    property ShowFocusCell: Boolean
      read FShowFocusCell write SetShowFocusCell default True;
    { LCL 管这件事叫 FocusRectVisible(grids.pas:1261,同样 default true)。
      别名,存储是 ShowFocusCell。 }
    property FocusRectVisible: Boolean
      read FShowFocusCell write SetShowFocusCell stored False default True;
    { 控件失去焦点时选区要不要变淡。**published**:同上。 }
    property HideSelectionWhenInactive: Boolean
      read FHideSelectionWhenInactive write SetHideSelectionWhenInactive
      default False;
    { LCL 管这件事叫 FadeUnfocusedSelection(grids.pas:1290,同样 default false)。
      别名,存储是 HideSelectionWhenInactive。 }
    property FadeUnfocusedSelection: Boolean
      read FHideSelectionWhenInactive write SetHideSelectionWhenInactive
      stored False default False;
    { 冻结在左侧、不随横向滚动的列数。 }
    property FixedCols: Integer read FFixedCols write SetFixedCols default 0;
    { 冻结在顶部、不随纵向滚动的数据行数(列头带另计)。 }
    property FixedRows: Integer read FFixedRows write SetFixedRows default 0;
    { 钉在底部、不随纵向滚动的显示行数(与 FixedRows 对称)。
      常见用途是把一条"合计行"钉在视口下沿 —— 若只是要整表汇总,
      现成的汇总带(ShowFooter + SetColumnAggregate)更省事。 }
    property FixedRowsBottom: Integer read FFixedRowsBottom write SetFixedRowsBottom
      default 0;
    { 钉在右侧、不随横向滚动的列数(与 FixedCols 对称)。 }
    property FixedColsRight: Integer read FFixedColsRight write SetFixedColsRight
      default 0;
    { 最左侧的行头/行号槽。 }
    property ShowIndicator: Boolean read FShowIndicator write SetShowIndicator default False;
    { 在行头槽里画行号(按显示序)。需要 ShowIndicator 也打开。 }
    property ShowRowNumbers: Boolean read FShowRowNumbers write SetShowRowNumbers
      default False;
    property IndicatorWidth: Integer read FIndicatorWidth write SetIndicatorWidth default 30;
    { 单元格之间的格线。颜色取 TyGridLine 的 background,主题没定义则退回本体的 border-color。
      **兼容别名** —— 真正的存储是 GridLineStyle。`stored False` 保证它不会被写进 .lfm
      (两个属性都写进去会互相打架),但老 .lfm 里的 GridLines=False 照样读得进来。 }
    property GridLines: Boolean read GetGridLines write SetShowGridLines
      stored False default True;
    { 分组表头:横跨若干相邻列的上层标题。空集合 = 只有一条列头带(默认)。 }
    property HeaderGroups: TTyGridHeaderGroups read FHeaderGroups write SetHeaderGroups;
    { 分组带的高度(逻辑像素)。 }
    property GroupHeaderHeight: Integer read FGroupHeaderHeight
      write SetGroupHeaderHeight default 22;
    { 格线画哪几轴。

      **NOT LCL's GridLineStyle.** LCL's TCustomGrid.GridLineStyle (grids.pas:1266) is
      a TPenStyle -- psSolid / psDash / psDot, i.e. HOW the line is drawn. Ours says
      WHICH AXES get a line at all. Same name, unrelated meaning, and this one is kept
      rather than renamed:

        - the enum types are different, so every ported use (`:= psDash`,
          `= psSolid`) is a COMPILE ERROR. Unlike the other collisions in this unit
          this one cannot bite silently, so renaming buys no safety;
        - the property is published and already streamed into .lfm files, so a rename
          breaks every form that carries it, for that same zero safety;
        - and taking the name over for a real TPenStyle would mean teaching the
          painter to rasterise dashes -- grid lines are FillRect calls on a BGRA
          bitmap (RenderGridLines), there is no pen involved anywhere.

      So it is documented instead, here and in docs/controls/grid.md -- and a guard in
      test.parity.grid keeps that note from quietly disappearing. Want dashed grid
      lines? That is a feature request, not a rename. }
    property GridLineStyle: TTyGridLineStyle read FGridLineStyle write SetGridLineStyle
      default glsBoth;
    { 隔行底色(主题键 TyGridCellAlt)。 }
    property AlternateRows: Boolean read FAlternateRows write SetAlternateRows default False;
    { 单元格文字换行的默认值;OnGetCellWordWrap 可逐格覆盖。 }
    property WordWrap: Boolean read FWordWrap write SetWordWrap default False;
    { 格线粗细,逻辑像素。**不占布局像素** —— 线画在单元格边界上、压住两侧各一半,
      列宽就是列宽,不会因为线变粗而挪位(与 LCL TCustomGrid / 常见商业网格一致)。
      粗线只会让单元格**内容**相应内缩,免得文字压在线底下。 }
    property GridLineWidth: Integer read FGridLineWidth write SetGridLineWidth default 1;
    { 列头图标(TTyColumn.ImageIndex)与 gcdImage 单元格共用的图像源。 }
    property Images: TCustomImageList read FImages write SetImages;
    { 逐格外观钩子。 }
    property OnGetCellStyle: TTyGridGetCellStyleEvent
      read FOnGetCellStyle write FOnGetCellStyle;
    { 逐格边框(四支笔)。 }
    property OnGetCellBorder: TTyGridGetCellBorderEvent
      read FOnGetCellBorder write FOnGetCellBorder;
    { 表头格自绘。 }
    property OnGetHeaderStyle: TTyGridGetHeaderStyleEvent
      read FOnGetHeaderStyle write FOnGetHeaderStyle;
    { 列宽/行高的交互事件 —— 有了它们,列宽偏好能保存恢复,不用轮询。 }
    property OnColumnSizing: TTyGridSizingEvent read FOnColumnSizing write FOnColumnSizing;
    property OnEndColumnSize: TTyGridSizedEvent read FOnEndColumnSize write FOnEndColumnSize;
    property OnRowSizing: TTyGridSizingEvent read FOnRowSizing write FOnRowSizing;
    property OnEndRowSize: TTyGridSizedEvent read FOnEndRowSize write FOnEndRowSize;
    property OnColumnMove: TTyGridColumnMoveEvent read FOnColumnMove write FOnColumnMove;
    { 行被鼠标从行头槽拖动重排之前问一句;置 AAllow := False 可否决。 }
    property OnRowMove: TTyGridRowMoveEvent read FOnRowMove write FOnRowMove;
    { 编辑器显示之前交给宿主微调。 }
    property OnGetEditorProp: TTyGridEditorPropEvent
      read FOnGetEditorProp write FOnGetEditorProp;
    { 编辑器最小宽度(逻辑像素);0 = 跟着格走。 }
    property MinEditorWidth: Integer read FMinEditorWidth write FMinEditorWidth
      default 0;
    { 行高/列宽的全局上下限(逻辑像素)。0 = 不限。 }
    property MinRowHeight: Integer read FMinRowHeight write FMinRowHeight default 0;
    property MaxRowHeight: Integer read FMaxRowHeight write FMaxRowHeight default 0;
    property MinColWidth: Integer read FMinColWidth write FMinColWidth default 0;
    property MaxColWidth: Integer read FMaxColWidth write FMaxColWidth default 0;
    { 单元格级鼠标事件。 }
    property OnClickCell: TTyGridCellMouseEvent read FOnClickCell write FOnClickCell;
    property OnDblClickCell: TTyGridCellMouseEvent read FOnDblClickCell write FOnDblClickCell;
    property OnRightClickCell: TTyGridCellMouseEvent read FOnRightClickCell write FOnRightClickCell;
    property OnCanClickCell: TTyGridCanClickCellEvent read FOnCanClickCell write FOnCanClickCell;
    property OnCellButtonClick: TTyGridCellMouseEvent read FOnCellButtonClick write FOnCellButtonClick;
    { 勾选框:能否决、也能在切换后收到通知。 }
    property OnCanToggleCheck: TTyGridCanToggleEvent
      read FOnCanToggleCheck write FOnCanToggleCheck;
    property OnCheckBoxChange: TTyGridCheckChangeEvent
      read FOnCheckBoxChange write FOnCheckBoxChange;
    property OnRatingChange: TTyGridRatingChangeEvent
      read FOnRatingChange write FOnRatingChange;
    { gekEllipsis 的"…"按钮被点。 }
    property OnEllipsisClick: TTyGridEllipsisEvent
      read FOnEllipsisClick write FOnEllipsisClick;
    property OnGetCellWordWrap: TTyGridGetCellWordWrapEvent
      read FOnGetCellWordWrap write FOnGetCellWordWrap;
    property OnHeaderClick: TTyGridHeaderMouseEvent read FOnHeaderClick write FOnHeaderClick;
    property OnHeaderRightClick: TTyGridHeaderMouseEvent read FOnHeaderRightClick write FOnHeaderRightClick;
    { 视口的左上角换格了。对标 LCL 的 OnTopLeftChanged(grids.pas:1315)。

      在此之前网格**没有任何**滚动通知:唯一沾边的 OnScrollHint 只是在拖纵向滑块
      时问宿主要一句提示文字,滚轮、键盘、ScrollIntoView 一概不发。于是"两个表格
      同步滚动""按可视窗口去后台取数""退出时记住滚到哪儿"都只能轮询。

      按**格**触发,不按像素:我们是平滑的像素滚动,滚三个像素并不换行,而 LCL 按
      整格滚动所以每次滚动必然换格 —— 照名字办事,LeftCol/TopRow 真的变了才发。 }
    property OnTopLeftChanged: TNotifyEvent
      read FOnTopLeftChanged write SetOnTopLeftChanged;
    { 这个网格的两条滚动条要不要在没人用的时候淡出。转发给内嵌条,
      语义见 TTyScrollBar.AutoHide。 }
    property ScrollBarAutoHide: TTyScrollBarAutoHide
      read FScrollBarAutoHide write SetScrollBarAutoHide default sbahDefault;
    { 底部汇总带。内容由派生类给(TTyStringGrid 按列聚合)。 }
    property ShowFooter: Boolean read FShowFooter write SetShowFooter default False;
    property FooterHeight: Integer read FFooterHeight write SetFooterHeight default 24;
  end;

  { 单元格文本由宿主提供 —— 对齐 LCL TDrawGrid 的"内容不归控件管"的定位。 }
  TTyGridGetCellTextEvent = procedure(Sender: TObject; ACol, ARow: Integer;
    var AText: string) of object;

  { 纯自绘网格:自己不存任何数据,每个单元格的文本现问宿主要。
    因为不存数据,它天然就是"虚拟"的 —— 一百万行也不占内存。 }
  TTyCustomDrawGrid = class(TTyCustomGrid)
  private
    FOnGetCellText: TTyGridGetCellTextEvent;
    FOnDrawCell: TTyGridDrawCellEvent;
  protected
    { #109: a draw grid has no cursor, so a click on it is only reported -- OnClickCell,
      OnRightClickCell, OnHeaderRightClick, OnCellButtonClick, by TTyStringGrid's rules.
      TTyStringGrid reports from its own handler, after it moves its cursor, and clears this
      so that a click is reported once. }
    FReportsClicks: Boolean;
    { #130: reads past the values a 3.x form holds for properties no longer published. }
    procedure DefineProperties(Filer: TFiler); override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    { #143: a draw grid has no cursor either, so the keys scroll it: the arrows by a row or a
      column, Page Up/Down by a page, Home/End to the first or last column, Ctrl+Home/End to
      the first or last row. TTyStringGrid moves its cursor with them instead (FReportsClicks
      is off there). }
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
  protected
    { 取一个单元格要显示的文本。派生类可改写以接自己的存储。 }
    function GetCellText(ACol, ARow: Integer): string; virtual;
    { **画出来的**那串文字。与 GetCellText(原始值)分开:格式化只作用于显示,
      编辑器/导出/排序一律走原始值。绘制路径只能走这个。
      基类没有格式化钩子,原样返回;TTyStringGrid 改写去问 OnGetFormat。 }
    function DisplayCellText(ACol, ARow: Integer): string; virtual;
    { 该格要不要画文字。自己画图形的格返回 False。 }
    function ShouldDrawCellText(ACol, ARow: Integer): Boolean; virtual;
    { #489: device px the cell's text keeps clear of at its trailing (reading-end) side --
      a button drawn there. 0 by default. }
    function CellTextTrailingReserve(ACol, ARow: Integer): Integer; virtual;
    { 给宿主一次完全接管该格绘制的机会(问 OnDrawCell);返回 True 表示已被接管。 }
    function DoDrawCell(P: TTyPainter; ACol, ARow: Integer): Boolean; virtual;
    procedure RenderCells(P: TTyPainter; const M: TTyGridMetrics;
      const AFrame: TTyStyleSet); override;
  public
    constructor Create(AOwner: TComponent); override;
    { Promoted to public at this level, as TCustomDrawGrid promotes them over TCustomGrid
      (grids.pas:1397); TTyCustomGrid keeps them protected, as TCustomGrid does. }
    property RowCount;
    property DefaultRowHeight;
    property DefaultColWidth;
    property AutoFillColumns;
    property ScrollBars;
    property Options;
    property FocusRectVisible;
    property FadeUnfocusedSelection;
    property FixedCols;
    property FixedRows;
    property GridLineStyle;
    property GridLineWidth;
    property OnTopLeftChanged;
    property OnHeaderClick;
    property OnGetCellText: TTyGridGetCellTextEvent
      read FOnGetCellText write FOnGetCellText;
    { #266: the host paints a cell itself. Asked once for each cell being painted, after the
      cell's ground is laid; AHandled := True and the grid draws nothing more in that cell.
      ARect is the whole cell, and the drawing is cut to the part of it in view (#267).
      Declared here for both grids; TTyDrawGrid and TTyStringGrid publish it. }
    property OnDrawCell: TTyGridDrawCellEvent read FOnDrawCell write FOnDrawCell;
  end;

  { TTyDrawGrid publishes TTyCustomDrawGrid's properties; everything lives in TTyCustomDrawGrid. }
  TTyDrawGrid = class(TTyCustomDrawGrid)
  published
    property Version;
    property Enabled;
    property Visible;
    property Font;
    property ShowHint;
    property TabOrder;
    property TabStop;
    property OnClick;
    property OnDblClick;
    property OnMouseDown;
    property OnMouseUp;
    property OnMouseMove;
    property OnMouseEnter;
    property OnMouseLeave;
    property OnMouseWheel;
    property OnMouseWheelUp;
    property OnMouseWheelDown;
    property OnContextPopup;
    property OnResize;
    property OnChangeBounds;
    property AutoSize;
    property BorderWidth;
    property ChildSizing;
    property DragMode;
    property DragKind;
    property DragCursor;
    property OnDragOver;
    property OnDragDrop;
    property OnStartDrag;
    property OnEndDrag;
    property OnMouseWheelHorz;
    property OnMouseWheelLeft;
    property OnMouseWheelRight;
    property OnShowHint;
    property PopupMenu;
    property Constraints;
    property BorderSpacing;
    property ParentShowHint;
    property Action;
    property OnPaint;
    property OnKeyDown;
    property OnKeyUp;
    property OnKeyPress;
    property OnUTF8KeyPress;
    property OnEnter;
    property OnExit;
    property OnEditingDone;
    property StyleClass;
    property StyleOverride;
    property Controller;
    property Header;
    property RowCount;
    property DefaultRowHeight;
    property DefaultColWidth;
    property AutoFillColumns;
    property VertScrollBarMode;
    property HorzScrollBarMode;
    property ScrollBars;
    property Options;
    property ShowFocusCell;
    property FocusRectVisible;
    property FixedCols;
    property FixedRows;
    property FixedRowsBottom;
    property FixedColsRight;
    property ShowIndicator;
    property ShowRowNumbers;
    property IndicatorWidth;
    property GridLines;
    property HeaderGroups;
    property GroupHeaderHeight;
    property GridLineStyle;
    property AlternateRows;
    property WordWrap;
    property GridLineWidth;
    property Images;
    property OnGetCellStyle;
    property OnGetCellBorder;
    property OnGetHeaderStyle;
    property OnColumnSizing;
    property OnEndColumnSize;
    property OnRowSizing;
    property OnEndRowSize;
    property OnColumnMove;
    property OnRowMove;
    property OnGetEditorProp;
    property MinRowHeight;
    property MaxRowHeight;
    property MinColWidth;
    property MaxColWidth;
    property OnClickCell;
    property OnDblClickCell;
    property OnRightClickCell;
    property OnCanClickCell;
    property OnCellButtonClick;
    property OnCanToggleCheck;
    property OnCheckBoxChange;
    property OnRatingChange;
    property OnEllipsisClick;
    property OnGetCellWordWrap;
    property OnHeaderClick;
    property OnHeaderRightClick;
    property OnTopLeftChanged;
    property ScrollBarAutoHide;
    property ShowFooter;
    property FooterHeight;
    property Align;
    property Anchors;
    property OnGetCellText;
    property OnDrawCell;
  end;

  TTyGridSelectCellEvent = procedure(Sender: TObject; ACol, ARow: Integer;
    var ACanSelect: Boolean) of object;

  { 单元格编辑器种类。AdvGrid 那一长串编辑器类型其实是"少量控件 x 修饰符"的笛卡尔积,
    这里先落地最常用的一档;浮层类(颜色/备忘/计算器…)将来统一由 TTyPopover 承载。 }

  { 分组行(合成行,不对应任何数据行)。 }
  TTyGridGroupInfo = record
    Key:      string;    { 分组值 }
    Count:    Integer;   { 组内行数 }
    Collapsed: Boolean;
    { 组内的**数据行**。分组小计要按它统计 —— 不能按显示序算:
      组一折叠,成员行就不在显示序里了,小计会变成 0。
      多级分组时,一行会同时算进它**所有祖先**组里,于是每一级的小计各自成立。 }
    Rows:     array of Integer;
    { 第几级(0 = 最外层)。分组行按它缩进。 }
    Level:    Integer;
    { 从最外层到本级的键拼起来。折叠状态按**路径**记账 ——
      按单个键记的话,不同地区下的同名城市会被一起折叠。
      #289: each level is written as the key's length, ':' and the key (folded to lower
      case when the groups ignore case), so every group has a path of its own. }
    Path:     string;
  end;

  { #355: a group heading pinned under the column headers (StickyGroupRows): its display
    position, its group, and where it is drawn -- Top and Height in client pixels, across the
    whole width; Top may lie above the body while the next heading pushes it out. }
  TTyGridPinnedRow = record
    Pos, Group: Integer;
    Top, Height: Integer;
    { the end of its group has pushed it up from its place: it may lie partly under an outer
      pinned row, or above the body }
    Pushed: Boolean;
  end;
  TTyGridPinnedRows = array of TTyGridPinnedRow;

  { 覆盖某列汇总文字的钩子(比如加货币符号、或做自定义统计)。 }
  TTyGridGetFooterTextEvent = procedure(Sender: TObject; ACol: Integer;
    var AText: string) of object;

  { #277: the last word on a group heading's caption. AText arrives formatted with
    GroupRowFormat. }
  TTyGridGroupTextEvent = procedure(Sender: TObject; AGroupIndex: Integer;
    var AText: string) of object;

  { #275: the last word on a group's subtotal for one column -- the counterpart of
    OnGetFooterText. AText arrives formatted (AggregateFormat, or prefix + value). }
  TTyGridGroupFooterTextEvent = procedure(Sender: TObject; ACol, AGroupIndex: Integer;
    var AText: string) of object;

  { #276: a gagCustom column's aggregate, computed by the host: once for the footer band
    (AGroupIndex = -1, ARows the data rows the band totals) and once per group (ARows its
    data rows). A non-empty AText is shown as it is; otherwise AValue is written like any
    other aggregate (AggregateFormat, or '0.##'). }
  TTyGridAggregateEvent = procedure(Sender: TObject; ACol, AGroupIndex: Integer;
    const ARows: array of Integer; var AValue: Double; var AText: string) of object;

  { #278: the key data row ARow is grouped by in grouped column ACol. AKey arrives as the
    cell's text; a month of a date, a first letter or an amount's band go here. }
  TTyGridGroupKeyEvent = procedure(Sender: TObject; ACol, ARow: Integer;
    var AKey: string) of object;

  { #279: a group is about to expand or collapse; AAllow := False keeps it as it is. }
  TTyGridGroupAllowEvent = procedure(Sender: TObject; AGroupIndex: Integer;
    var AAllow: Boolean) of object;
  { #279: a group has expanded or collapsed. AGroupIndex is its index in the order rebuilt
    for the change. }
  TTyGridGroupEvent = procedure(Sender: TObject; AGroupIndex: Integer) of object;

  TTyGridCompareEvent = procedure(Sender: TObject; ACol, ARow1, ARow2: Integer;
    var AResult: Integer) of object;

  { 逐行过滤钩子。AVisible 进来是"已通过列过滤"的结果,可再否决。 }
  TTyGridFilterRowEvent = procedure(Sender: TObject; ARow: Integer;
    var AVisible: Boolean) of object;

  TTyGridGetEditorKindEvent = procedure(Sender: TObject; ACol, ARow: Integer;
    var AKind: TTyGridEditorKind) of object;
  { gekPickList 的候选项。宿主往 AItems 里填。 }
  TTyGridGetPickListEvent = procedure(Sender: TObject; ACol, ARow: Integer;
    AItems: TStrings) of object;
  TTyGridCellEditedEvent = procedure(Sender: TObject; ACol, ARow: Integer;
    const AOldText, ANewText: string; var AAccept: Boolean) of object;
  { 在编辑**被允许关闭之前**触发,带着编辑器此刻的文本。置 AValid := False 就是拒绝:
    编辑器留在原格、光标不动、不抢焦点,用户要么改对要么按 Esc 放弃。
    只在文本确实改过时才问(没动过的格永远可以离开);只对**用户驱动**的关闭生效
    (回车/Tab/方向键/点别的格/编辑器失焦)。结构性关闭(排序、插删行列、CSV 载入、
    EditorMode := False)挡不住,但校验没过的值会被**丢弃**而不是写回 ——
    所以非法值不管走哪条路都进不了单元格。本事件管"能不能离开";OnCellEdited 仍管"写不写"。 }
  TTyGridValidateCellEvent = procedure(Sender: TObject; ACol, ARow: Integer;
    const AOldText, ANewText: string; var AValid: Boolean) of object;
  { 焦点离开**整个网格**时,一个被校验拦下的编辑该怎么办。默认(AKeep = False)视同放弃,
    回到旧值;置 AKeep := True 则编辑器留在原地,用户回到网格再点任意一格,焦点会回到它。
    宿主可以在这里弹框让最终用户选 —— 但要知道:在失焦通知里弹模态框会**吞掉引发离开的
    那次点击**(用户点的那个按钮不会触发 Click),Excel 的校验提示也是同样的表现。 }
  TTyGridInvalidEditExitEvent = procedure(Sender: TObject; ACol, ARow: Integer;
    const AText: string; var AKeep: Boolean) of object;

  { 完整体:自带**稀疏**单元格存储 + 二维光标 + 键鼠导航。
    稀疏的意思是只有写过的单元格才占内存 —— 100 万 x 100 的空表不花一分钱。 }
  TTyCustomStringGrid = class(TTyCustomDrawGrid)
  private
    { 'col:row' -> 文本,只存写过的格。
      **必须是哈希表**:早先用有序 TStringList + Values[] 查找,而 IndexOfName 是
      **线性扫描** —— 排序时 O(n^2) 次比较里每次再套一次 O(n) 查找,1000 行直接卡死。 }
    FCells: TFPStringHashTable;
    { 与 FCells 同步的键表。哈希表本身不提供好用的键枚举(Iterate 要全局回调),
      而行列增删与自动适宽都需要遍历"写过的格" —— 单独维护一份键更简单也更快。 }
    { 枚举"写过的格"的键时用的临时目标(SnapshotCellKeys 的接收方)。
      从前这里挂着一份**有序的** FCellKeys 平行表,每写一格 Add 一次:
      有序 TStringList 的插入要 memmove 半个表,于是填表整体是 O(n²) ——
      10 万行填到一半就像卡死。稀疏存储本身(FCells 哈希表)就知道写过哪些格,
      那份平行表是多余的。 }
    FKeySink: TStrings;
    FCol: Integer;                { 当前单元格(光标) }
    FRow: Integer;
    FOnSelectCell: TTyGridSelectCellEvent;
    FEditor: TTyEdit;
    FEditing: Boolean;
    { 筛选行的编辑器 —— 与单元格编辑器**分开**。
      A4 的教训:让一个控件服务两种语义(那次是日期/时间共用一个选择器),
      开的时候按种类分派、关的时候按可见性分派,迟早对不上。
      这里两种编辑的提交去向完全不同(一个写单元格,一个改过滤条件),
      分开两个控件是最便宜的隔离。 }
    FFilterEditor: TTyEdit;
    FFilterEditCol: Integer;
    FFilterEditOrig: string;    { #169: the column's filter when the box opened -- Esc goes back to it }
    { 输入即筛要防抖:百万行的表每敲一个键就重建一次显示序会卡死。 }
    FFilterTimer: TTimer;
    FEditCol: Integer;
    FEditRow: Integer;
    FEndingEdit: Boolean;         { 防重入:提交过程里又触发提交 }
    FReadOnly: Boolean;
    FDefaultEditorKind: TTyGridEditorKind;
    FOnGetEditorKind: TTyGridGetEditorKindEvent;
    FOnCellEdited: TTyGridCellEditedEvent;
    FOnValidateCell: TTyGridValidateCellEvent;
    FValidatedPending: Boolean;   { TryEndEdit 刚问过宿主 —— EndEdit 别再问第二遍(宿主可能在弹框) }
    FOnInvalidEditExit: TTyGridInvalidEditExitEvent;
    { 上一次被拒绝的文本。同一段文本只问宿主一次:单击别的格会先经失焦、再经 MoveCursor
      两条路到达校验,不记住的话宿主的提示框会连弹两次。文本一变就作废。 }
    FRefusedText: string;
    { What the editor showed when it opened (#140); see EditedText. Only when it opened on
      the cell's own value (FEditOpenOnCell), not on a draft a descendant put back. }
    FEditOpenText: string;
    FEditOpenOnCell: Boolean;
    FRefused: Boolean;
    FOnCanEditCell:  TTyGridCanEditEvent;
    FOnEditChange:   TTyGridEditChangeEvent;
    FOnCanInsertRow: TTyGridCanRowEvent;
    FOnCanDeleteRow: TTyGridCanRowEvent;
    FOnReturn:       TTyGridCellKeyEvent;
    FOnCtrlReturn:   TTyGridCellKeyEvent;
    FOnScrollHint:   TTyGridScrollHintEvent;
    FOnCellLinkClick: TTyGridCellLinkEvent;
    FOnColumnCalc:    TTyGridColumnCalcEvent;
    FOnGetFormat:     TTyGridGetFormatEvent;
    FOnGetFilterValues: TTyGridGetFilterValuesEvent;
    FAllowGrayed:    Boolean;
    { 全表有没有批注。渲染与悬停路径都要问一次"这格有批注吗",
      没有批注的表不该为此每格建一个临时键(与 FAttrs.IsEmpty 同一条理由)。 }
    FHasComments:    Boolean;
    FPickEditor: TTyComboBox;
    { A pick from the open list ended the edit: the grid takes the focus when the list has
      closed (PickEditorChange / PickEditorCloseUp, #59). Only a pick: on win32 a list left
      for another control closes before the edit ends, so "not editing" alone would hold
      there, but the flag does not depend on the order a widgetset closes things in. }
    FPickEndedTheEdit: Boolean;
    { #462 goAlwaysShowEditor. FAutoOpening: the editor being opened is the one the option
      keeps open (a descendant answers CanEditCell for it, OpeningAlwaysShownEditor).
      FPressOpensEditor: a press on a cell is under way, and its release opens the editor
      (MouseUp) -- the moves of a drag-select do not open and close it on every cell.
      FInPress: MouseDown is running; the focus it gives the grid is not an entry that opens
      the editor on the cell being left (DoEnter). FAutoEditorHold: HoldAlwaysShownEditor's
      count. }
    FAutoOpening: Boolean;
    FPressOpensEditor: Boolean;
    FInPress: Boolean;
    FAutoEditorHold: Integer;
    FOnGetPickList: TTyGridGetPickListEvent;
    FOnCreateEditLink: TTyGridCreateEditLinkEvent;
    FOnClipboardCopy:  TTyGridClipboardEvent;
    FOnClipboardPaste: TTyGridClipboardEvent;
    FOnBeforePasteCell: TTyGridPasteCellEvent;
    FOnAfterPasteCell:  TTyGridCellMouseEvent;
    { 粘贴超出网格时自动扩行/扩列。默认开 —— 静默丢数据比多几行空行糟糕得多。 }
    FAutoGrowOnPaste:  Boolean;
    { 当前正在用的宿主 EditLink(nil = 走内建编辑器)。 }
    FEditLink: TTyGridEditLink;
    { 内建编辑器。都是库里现成的控件,网格只负责摆位置、灌值、取值。 }
    FSpinEditor:   TTySpinEdit;
    FSliderEditor: TTyTrackBar;
    FMemoEditor:   TTyMemo;
    FMaskEditor:   TTyMaskEdit;
    FCalcEditor:   TTyCalcEdit;
    FEditLinkCtl: TWinControl;
    FDateEditor: TTyDateTimePicker;
    FOnGetCellDisplay: TTyGridGetCellDisplayEvent;
    FDefaultCellDisplay: TTyGridCellDisplay;
    FOnGetRowHeight: TTyGridGetRowHeightEvent;
    FOnGetCellHint: TTyGridGetCellHintEvent;
    FHintCol: Integer;
    FHintRow: Integer;
    { #154: a cell hint borrows Hint and ShowHint; these are the grid's own, given back off the
      hinted cells and when the mouse leaves -- they were overwritten for good. }
    FHintLent: Boolean;
    FOwnHint: string;
    FOwnShowHint: Boolean;
    FOwnParentShowHint: Boolean;
    procedure LendCellHint(const AText: string);
    procedure GiveHintBack;
  private
    FRowTopsCache: TTyIntArray;
    FRowTopsValid: Boolean;
    FAggregates: TStringList;      { 列索引 -> 聚合方式序号 }
    { 逐列的汇总缓存。页脚每帧都要问一次,而算一次要遍历全部显示行。
      长度 <> 列数 = 整体失效(见 InvalidateAggregates)。 }
    FAggCache: array of Double;
    FAggValid: array of Boolean;
    FAggKind: array of TTyGridAggregate;   { #169: what each cached value was counted as }
    { #272: each group's subtotal per column, at [group * columns + column]. Dropped with
      the footer band's (InvalidateAggregates) and whenever the groups are rebuilt; a length
      that is not groups x columns means nothing is cached. }
    FGroupAggCache: array of Double;
    FGroupAggValid: array of Boolean;
    FGroupAggText: array of string;   { #276: a gagCustom value's text, as the host gave it }
    { #276: bumped whenever the subtotal cache is dropped, so a value worked out across a
      host event is written back only into the cache it was worked out for. }
    FGroupAggGen: Cardinal;
    { bumped whenever FGroups is rebuilt: a group index taken before a host event names
      the same group after it only if this has not moved }
    FGroupsGen: Cardinal;
    { bumped whenever the grouped columns are set: a path from before names nothing after }
    FGroupingGen: Cardinal;
    { set while RebuildOrder runs: a host event inside it that asks for the order gets it as
      it stands, and one that invalidates it leaves the order to be built again }
    FBuildingOrder: Boolean;
    FOrderChangedWhileBuilding: Boolean;
    { #288: the data rows the footer band totals (FooterBandRows), kept until the
      aggregates are dropped }
    FBandRows: TTyIntArray;
    FBandRowsValid: Boolean;
    { 逐格附加属性(合并跨度、以及留给后面几批的底色/字体/只读)。
      与 FCells 同一套键。**合并信息从前是自己一张表**,增删行时漏搬,已并进来。 }
    FAttrs: TTyGridCellAttrStore;
    { Cols[]/Rows[] 交出去的活视图,按下标缓存(键是 IntToStr(下标),
      **只用来查,从不按这个顺序遍历** —— 字典序下 "9" 排在 "10" 后面,
      拿它当次序用就会踩到那个老坑)。缓存是必须的:视图对象归网格所有,
      每次取都新建一个等于每次调用泄漏一个。惰性建,随网格释放。 }
    FColViews: TStringList;
    FRowViews: TStringList;
    FOnGetFooterText: TTyGridGetFooterTextEvent;
    { 分组列,从外到内。空 = 不分组。
      单列分组是它只有一项的退化情形,所以老的 GroupByColumn / GroupColumn
      原样还能用 —— 不必让既有代码跟着改。 }
    FGroupCols: array of Integer;
    { #343: the columns are the truth (GroupIndex, GroupDirection); FGroupCols is worked out
      from them (ColumnsGroupCols). Held while GroupByColumns writes the columns, so they
      are taken in once. }
    FGroupColsSync: Integer;
    { #343: a column left a grouped grid; FGroupCols is worked out again at the next
      question (GroupColsNow) -- not while the column is still on its way out. }
    FGroupColsStale: Boolean;
    { #351: the rows have been grouped at some time: a layout saved ungrouped then says so
      (TYGRIDLAYOUT/2 with no groups); one of a grid never grouped is the /1 string 3.x reads }
    FGroupedOnce: Boolean;
    FFilterPopup: TTyPopover;
    FFilterList: TTyGridFilterList;
    FFilterCol: Integer;
    { --- Excel 式筛选下拉的部件 --- }
    FFilterPanel:  TTyPanel;      { Popover.Content 只收**一个**控件,得有个容器 }
    FFilterSearch: TTyEdit;
    FFilterSelAll: TTyCheckBox;
    FSyncingSelectAll: Boolean;   // #188: SyncFilterSelectAll is setting FFilterSelAll
    FFilterOk, FFilterCancel: TTyButton;
    { 全部候选值(Objects 里放该值的行数),与当前勾选集合。

      **勾选状态必须按"值"记,不能按列表下标记** —— 搜索框一narrow,
      下标就全变了;按下标记账的话,搜完再勾会勾到别的值上。 }
    FFilterAllValues: TStringList;
    FFilterChecked:   TStringList;
    FFilterAccepted:  Boolean;    { 点了确定才提交;取消/点空白处丢弃 }
    { Shift 扩选期间置位:此时 MoveCursor **不**重锚,选区才拉得长。
      默认(不置位)是重锚 —— 见 MoveCursor 里的说明。 }
    FExtendingSelection: Boolean;
    { 正在拖填充柄;FFillToRow/Col 是当前拖到的格。 }
    { 这次编辑**实际打开**的是哪一种编辑器。
      关编辑时按它分派 —— 不能从"哪个控件可见"反推:日期与时间共用一个控件,
      可见性根本区分不出它们(时间格因此被当日期提交,写坏了数据)。 }
    FEditKind: TTyGridEditorKind;
    FPlacedEditorRect: TRect;   { where EditorFollowCell last put the editor }
    FGestureRefused: Boolean;   { this press was refused: its moves and release go nowhere }
    FPressOnToggle: Boolean;    { #168: this press toggled a tree node -- its double-click edits nothing }
    FSelChanges: Cardinal;      { #168: bumped by every SelectionChanged }
    FScrollHintWnd: TWinControl;   { #168: OnScrollHint's text while the thumb is dragged (a THintWindow) }
    FFillDragging: Boolean;
    FFillToCol, FFillToRow: Integer;
    { 这次按住是从**单元格**上按下的 —— 拖选只认这种按住。列头/分隔线/行头槽上
      按下再滑进正文的是改宽、拖列、拖行,正文的格子只是被路过,不能选。 }
    FCellPress: Boolean;
    { 按下时武装、松开时才排序的那一列(-1 = 没武装)。排序是"点击"语义:
      按下与松开都落在同一列头、中间没把列拖走,才算点了一下 —— 与资源管理器一致。 }
    FSortArmedCol: Integer;
    FOnFillCells: TTyGridFillEvent;
    FShowFilterButtons: Boolean;
    FShowGroupSubtotals: Boolean;
    FHideGroupedColumns: Boolean;    { #344 }
    FSelectionMode: TTyGridSelectionMode;
    FGroups: array of TTyGridGroupInfo;
    { #274: footer rows. A footer sits in FOrder as -(Length(FGroups) + group + 1), after
      every heading code -(group + 1); FGroupFooterCount is how many FOrder holds. }
    FGroupFooters: TTyGridGroupFooters;
    { #346: the cursor on a group's heading row: FGroupFocused, and that group's path (its
      index moves with every rebuild; FFocusGroupHint is where it was last found). Row keeps
      the data row the cursor last had. }
    FGroupFocused: Boolean;
    FFocusGroupPath: string;
    FFocusGroupHint: Integer;
    FKeepingGroupFocus: Boolean;
    { #346: KeepGroupFocusValid moved the cursor -- silently, as it runs inside EnsureOrder, which
      a paint may call. The cursor as it stood before (FReportCol ... FReportPath) is reported
      against where it is now by ReportGroupFocus: outside a paint, once. FRendering counts the
      paints in progress; FReportQueued: a report waits for the message loop. }
    FReportPending, FReportQueued, FReporting: Boolean;
    FReportCol, FReportRow: Integer;
    FReportFocused: Boolean;
    FReportPath: string;
    FRendering: Integer;
    FGroupToggle: TTyGridGroupToggle;
    FOnFocusedGroupChange: TNotifyEvent;
    FGroupPadKey: Char;          { #346: the pad key KeyDown acted on -- its character is not }
    FPressOnGroup: Boolean;      { #346: this press landed on a group row }
    FHeadPos: array of Integer;  { #346: each group's heading position, -1 = not shown }
    FGroupFooterCount: Integer;
    FFooterPos: array of Integer;   { the footers' display positions, ascending }
    FOnGetGroupText: TTyGridGroupTextEvent;
    FOnGetGroupFooterText: TTyGridGroupFooterTextEvent;
    FOnAggregate: TTyGridAggregateEvent;
    FOnGetGroupKey: TTyGridGroupKeyEvent;
    FOnGroupExpanding, FOnGroupCollapsing: TTyGridGroupAllowEvent;
    FOnGroupExpanded, FOnGroupCollapsed: TTyGridGroupEvent;
    { #278: OnGetGroupKey's answers of the last rebuild, [level][data row]; empty without
      the event. Asked once per row and level, read by the sort and by BuildGroups. }
    FGroupKeys: array of array of string;
    { #278: per level, how its keys are compared: the column's kind when every key reads
      as that kind, else text }
    FGroupKeyKinds: array of TTyGridSortKind;
    { #354: per level of a date interval, [level][data row]: the key is the interval's (not one
      OnGetGroupKey changed), so its heading is the year, month or day it stands for }
    FGroupKeyByInterval: array of array of Boolean;
    { #277: the group GroupRowText is being asked for, so that its default can fill the
      column's caption and the subtotals in; -1 when a caller asks it directly. }
    FCaptionGroup: Integer;
    FCollapsed: TStringList;                   { 记住哪些组被折叠(按分组值) }
    { #352: GroupsExpandedLevels (-1 = every group starts expanded), and the groups at a level
      it starts collapsed that the user or code has expanded since, by path. A group's state:
      at a level below it, collapsed when FCollapsed has its path; at or below it, collapsed
      unless FOpenedGroups has it (IsPathCollapsed). SetPathCollapsed keeps both lists. }
    FGroupsExpandedLevels: Integer;
    FOpenedGroups: TStringList;
    { #345: the grouping panel. A header pressed while it is shown (FPanelDragCol), the chip
      pressed (FChipPress, by level) and where a drop into the panel would land
      (FPanelDropIndex, an insertion index among the chips; -1 = no drop). }
    FShowGroupPanel: Boolean;
    FPanelDragCol: Integer;
    FPanelDropIndex: Integer;
    FChipPress: Integer;
    FChipPressX, FChipPressY: Integer;
    FChipDragging: Boolean;
    FReleasingLeft: Boolean;     { #345: see CancelChipPress }
    FChipHover: Integer;
    FHeaderMenu: TComponent;      { a TTyPopupMenu, made on first use }
    { #353: the column whose subtotal orders the groups at every level, -1 = by key }
    FGroupSortColumn: Integer;
    { #356: CSV / HTML export and copying write a line per group heading and footer }
    FExportGroupRows: Boolean;
    { #355: the headings of the groups the top rows belong to stay pinned under the headers.
      While it is on, BuildGroups also keeps, for each display position, the innermost group
      it belongs to (FPosGroup), and for each group its parent and its last position. }
    FStickyGroupRows: Boolean;
    FPosGroup: array of Integer;
    FGroupParent: array of Integer;
    FGroupEndPos: array of Integer;
    FPinnedPass: Boolean;     { the pinned rows are being drawn (RenderPinnedGroupRows) }
    { 行序间接层。FOrder[显示序]=数据行(**只含通过过滤的行**);
      FRank[数据行]=显示序,被过滤掉的行为 -1。两者互为逆。
      惰性重建:改行数/改过滤/排序才失效,改单元格内容**不**失效
      —— 否则编辑一格就当场重排,用户会看着行乱跳。 }
    FOrder: array of Integer;
    FRank: array of Integer;
    FOrderValid: Boolean;
    { 用户在筛选行里**打的原文**(列索引 -> 表达式)。与 FColFilters 分开存:
      那边是编码后的条件,回显给用户看的必须是他自己打的那一串。 }
    { 树形:折叠了哪些**数据行**。与分组的折叠分开 ——
      那边按层级路径记,这边按行,两者可以同时开着。
      #268: one flag per data row (the array may be shorter than RowCount: missing = not
      collapsed), moved with its row wherever row heights and hidden marks are moved
      (ShiftRowStateWithUndo, PermuteRowState, TrimRowStateTo), through SetNodeCollapsedFlag
      and ShiftTreeFlags. }
    FTreeCollapsedRows: array of Boolean;
    FTreeCollapsedCount: Integer;
    { #352: the nodes the user or code expanded or collapsed (SetNodeState), one flag per data
      row, moved with it as FTreeCollapsedRows is (missing = not). The others start, and stay,
      as TreeExpandedLevels says for their level, worked out again each time the tree index
      is (ApplyTreeStart). }
    FTreeSettled: array of Boolean;
    FTreeExpandedLevels: Integer;
    FTreeStartFor: Cardinal;      { the index build ApplyTreeStart last ran for, plus one }
    FTreeStarting: Boolean;
    { review: with OnGetHasChildren, the rows with no rows under them whose start state was
      worked out (the host asked) since the index build ApplyTreeStart last ran for; empty
      without the event. See LeafStart. }
    FTreeLeafAsked: array of Boolean;
    { review: the tree index build a tree's order was last built from (or followed,
      SyncTreeOrder), plus one; 0 = none. FOrderParents: that index's parents. }
    FOrderTreeGen: Cardinal;
    FOrderParents: array of Integer;
    { set while a physical sort takes the order of every row, collapsed or not }
    FTreeOrderIgnoresCollapse: Boolean;
    { #280: what the tree lines need to know about the rows SHOWN, worked out once per build
      of the order (FOrderBuilds counts them; FTreeShownFor = the build it was worked out for,
      plus one): per parent (slot p + 1, slot 0 for the roots) the display position of its
      last child shown, -1 for none. }
    FOrderBuilds:      Cardinal;
    FTreeShownFor:     Cardinal;
    FTreeLastShown:    array of Integer;
    FTreeFilterMode: TTyGridTreeFilterMode;
    { #348: the tree from an ID column and a parent ID column, -1 = not used }
    FTreeKeyColumn:    Integer;
    FTreeParentColumn: Integer;
    { #279: the nodes one call changed, told after the order is rebuilt once for all }
    FOnNodeExpanding:  TTyGridNodeAllowEvent;
    FOnNodeCollapsing: TTyGridNodeAllowEvent;
    FOnNodeExpanded:   TTyGridNodeEvent;
    FOnNodeCollapsed:  TTyGridNodeEvent;
    FNodeChangeDepth:  Integer;
    FNodeChangeCount:  Integer;
    FNodeChanges:      array of record Row: Integer; Collapsed: Boolean; end;
    { #357: the node icons and check boxes }
    FTreeImages:       TCustomImageList;
    FTreeImagesLink:   TChangeLink;
    FOnGetNodeImage:   TTyGridNodeImageEvent;
    FTreeCheckBoxes:   Boolean;
    FOnNodeChecking:   TTyGridNodeAllowEvent;
    FOnNodeChecked:    TTyGridNodeEvent;
    { #357: each data row's check state, moved with its row wherever FTreeCollapsedRows is
      (missing = 0): 0 a row nobody has decided for yet, which takes its parent's state when
      the tree is next read (SyncTreeChecks: checked under a checked node, else unchecked);
      1 unchecked, 2 checked, 3 mixed. A node with rows under it holds what its children
      say, worked out again each time the tree is read, and at the next question after a
      state is written. }
    FTreeChecks:       array of Byte;
    FTreeChecksFor:    Cardinal;   { the index build SyncTreeChecks last ran for, plus one }
    FTreeChecksSyncing: Boolean;
    { a state was written since: the parents follow at the next question (SyncTreeChecks) }
    FTreeChecksStale:  Boolean;
    FTreeSpaceKey:     Boolean;    { #357: KeyDown toggled a node with Space: its character is not typed }
    { #358: the parents' subtotals. FTreeFooters: the order holds tree footer rows, coded as
      -(node + 1) (a tree's order has no groups to share the codes with). The cache of
      the subtotals, [column][node], is of aggregate generation FTreeAggFor (plus one) -- the
      data, the filter, the order and the tree do not change without a new one; FTreeCounted:
      the rows the footer band counts, the only ones a subtotal counts too. }
    FTreeSubtotals:    TTyGridTreeSubtotals;
    FTreeFooters:      Boolean;
    FTreeAggValid:     array of array of Boolean;
    FTreeAggCache:     array of array of Double;
    FTreeCounted:      array of Boolean;
    { #358 review: per node, how many of its descendants FTreeCounted marks -- none: no
      subtotal (nothing to aggregate), the node shows its own value }
    FTreeCountedBelow: array of Integer;
    FTreeAggFor:       Cardinal;
    { #368: while a tree's siblings are sorted under gtsOnParent, per sort key the text each
      parent row is compared by -- the subtotal it shows -- and which rows have one. A key whose
      column shows no subtotal has none: its rows are compared by their cells. }
    FSubSortTexts:     array of array of string;
    FSubSortSet:       array of array of Boolean;
    FFilterText: TStringList;
    FColFilters: TStringList;     { 列索引 -> 过滤文本(包含匹配,不区分大小写) }
    FValFilters: TStringList;     { 列索引 -> 允许值集合(换行分隔);空 = 该列不按值过滤 }
    FOnFilterRow: TTyGridFilterRowEvent;
    FSelAnchorCol: Integer;       { 选区锚点(数据行),与光标一起决定**活动**矩形选区 }
    FSelAnchorRow: Integer;
    { 已提交的离散选区,**显示序空间**(Left/Right = 列,Top/Bottom = 显示行)。
      单矩形选区是它为空时的退化情形 —— 所以老行为天然 0 回归。
      用显示序而不是数据行:Ctrl+点出来的"这几行"在用户眼里就是屏幕上那几条,
      排序之后跟着屏幕走才符合直觉。 }
    FSelRects: array of TRect;
    FRangeSelectMode: TTyGridRangeSelectMode;
    FOnSelectionChanged: TNotifyEvent;
    { 有没有被编辑过(自建表/装载以来)。见 Modified 属性的说明。 }
    FModified: Boolean;
    { 排序指示器被 HideSortArrow 熄掉了。排序键**没有**被清 —— 见 HideSortArrow。 }
    FSortArrowHidden: Boolean;
    FSortCol: Integer;
    { 完整的排序键序列;FSortCol/FSortDir 是它的第 0 项(保留成兼容视图)。 }
    FSortKeys: TTyGridSortKeys;
    FBlanksPosition: TTyGridBlanksPosition;
    FSortIgnoreCase: Boolean;
    FOnCanSort: TTyGridCanSortEvent;
    FUpdatingOrder: Integer;
    { 显式隐藏的行(数据行号)。 }
    FHiddenRows: TStringList;
    { 当前有多少个合并区。只为了让格线绘制能 O(1) 地判断"要不要走逐段慢路径"。 }
    FMergeCount: Integer;
    FMaxColSpan: Integer;
    FMaxRowSpan: Integer;
    { Cols[] 与 Rows[] 只差"哪条轴",取视图的那一段一模一样 —— 合成一处,
      免得将来只改一边(缓存的两份逻辑走散是这类代码最常见的坏法)。 }
    function  ColsRowsView(var ACache: TStringList; AIsCol: Boolean;
      AIndex: Integer): TStrings;
  protected
    procedure FilterSearchChanged(Sender: TObject);
    procedure FilterItemChecked(Sender: TObject);
    procedure FilterSelectAllClick(Sender: TObject);
    procedure FilterOkClick(Sender: TObject);
    procedure FilterCancelClick(Sender: TObject);
    procedure RebuildFilterList;
    procedure SyncFilterSelectAll;
    function MaxRowSpanHint: Integer; override;
    { 这段数据行此刻是不是正连续升序地显示着。 }
    function RowsDisplayedConsecutively(ABaseRow, ACount: Integer): Boolean;
    { 列的同一个问题:从 ABaseCol 起这几列此刻是不是按下标顺序挨着站(#111)。 }
    function ColsDisplayedConsecutively(ABaseCol, ACount: Integer): Boolean;
    function WidenEditorRect(ACol, ARow: Integer; const ARect: TRect): TRect;
    function DoBeginEdit(ACol, ARow: Integer): Boolean;
    { The value a cell EDITS as, and where an edit of it lands. Every editor opens with
      GetEditText (text, pick list, date, time, spin, slider, memo, mask, calculator, a
      host EditLink) and every user edit is written through SetEditText: the editor's
      commit, the check box and colour toggles, the ellipsis and the rating stars, paste,
      the fill handle, cut, find-and-replace, ClearRowContents / ClearColContents. The
      defaults read and write Cells, so a plain string grid is exactly what it was.

      A subclass that keeps its values elsewhere (a data-aware grid) overrides both and
      never touches the cell store. Undo is still recorded against the store, through
      Cells; such a subclass sets UndoLimit := 0. What stays on the store: ClearCells
      (it empties the store as a whole), the row and column moves and swaps, a physical
      sort, CSV loading and undo / redo themselves -- those ARE operations on the store. }
    function GetEditText(ACol, ARow: Integer): string; virtual;
    procedure SetEditText(ACol, ARow: Integer; const AText: string); virtual;
    { The cursor has moved: MoveCursor changed Col or Row, from (AOldCol, AOldRow). Not
      called when nothing moved, nor when OnSelectCell (or a refused edit) kept it where
      it was. The default does nothing. }
    procedure CursorMoved(AOldCol, AOldRow: Integer); virtual;
    { May the user's toggle of a check box cell go ahead? Asked by ToggleCellChecked after
      OnCanToggleCheck said yes, before anything is read or written; False drops the toggle
      whole -- no OnCellEdited, no write, no OnCheckBoxChange. The default says yes. A
      subclass whose values can refuse a change (a dataset that will not edit) answers it. }
    function CanToggleCellCheck(ACol, ARow: Integer): Boolean; virtual;
    procedure RecordRowCountUndo(AOldCount: Integer); override;
    procedure OpenUndoGroup; override;
    procedure CloseUndoGroup; override;
    procedure DoRowDragMove(AFrom, ATo: Integer); override;
    function DisplayOrderIsDataOrder: Boolean; override;
    function CanSortPhysically: Boolean;
    procedure ApplyOrderToData;
    function SelectionBoundsRect: TRect;
    function ArithmeticStep(ACol, AFrom, ATo: Integer;
      out AFirst, AStep: Integer): Boolean;
    { #67: the open edit is in the mask editor and leaves a required slot empty. }
    function MaskUnfilled: Boolean;
    { #67: report the mask's own error for an edit that was just refused because of it. It is
      raised, so call it only from a key or mouse handler: LCL reports it from there as it
      reports the mask editor's own -- or from a post the refusal stops (the DB grid). }
    procedure ReportUnfilledMask;
  private
    FSkipReadOnly: Boolean;
    { 窗体文件里先于列 / 行数读到的 Col / Row,留给 Loaded 落位。见 SetCol。 }
    FStreamedCol, FStreamedRow: Integer;
    FColWaits, FRowWaits: Boolean;
    FGroupRowFormat: string;
    FSortDir: TTySortDirection;
    FSortKind: TTyGridSortKind;
    FOnCompareCells: TTyGridCompareEvent;
    { #127:正在由网格自己写 Header.SortColumn/SortDirection —— 那不是宿主在改排序。 }
    FHeaderSortSync: Integer;
    { #127:网格级 SortKind = gskAuto 时每列判定出来的比较方式,一次排序内有效。 }
    FAutoKinds: array of TTyGridSortKind;
    FAutoKindsValid: Boolean;
    FColumnsReshaping: Integer;   { #169: InsertColumn/DeleteColumn under way -- indexes in flux }
    procedure CollectKey(Item: string; const Key: string; var AContinue: Boolean);
    procedure SnapshotCellKeys(ADest: TStrings);
    procedure ShiftCells(AFromIndex, ADelta: Integer; ARows: Boolean);
    procedure FilterPopupClosed(Sender: TObject);
    procedure InvalidateOrder;
    procedure RebuildOrder;
    procedure BuildGroups;
    { #269, #270: a tree column and no grouping -- the order is the tree's own. }
    function  TreeOrderApplies: Boolean;
    { The display order of a tree: the rows TreeFilterMode shows, less those under a
      collapsed node, in a pre-order walk where the children of each parent are sorted among
      themselves by the sort keys (stable; none = the data order). Fills FOrder. }
    procedure BuildTreeOrder(const AKeys: TTyGridSortKeys);
    procedure SetTreeFilterMode(AValue: TTyGridTreeFilterMode);
    { #347: the tree look properties, views of the --grid-tree-* tokens }
    function  GetTreeLines: TTyGridTreeLines;
    procedure SetTreeLines(AValue: TTyGridTreeLines);
    function  GetTreeExpander: TTyGridTreeExpander;
    procedure SetTreeExpander(AValue: TTyGridTreeExpander);
    function  GetShowTreeButtons: Boolean;
    procedure SetShowTreeButtons(AValue: Boolean);
    function  GetShowTreeRoot: Boolean;
    procedure SetShowTreeRoot(AValue: Boolean);
    { #347: a 1/0 token as a Boolean view: written into StyleOverride, or taken out of it when
      the value is the one the theme gives without it }
    procedure SetTreeSwitchToken(const AName: string; AValue: Boolean);
    procedure SetTreeKeyColumn(AValue: Integer);
    procedure SetTreeParentColumn(AValue: Integer);
    { #348: the key or the parent column changed -- the tree is read again and reordered }
    procedure TreeKeysChanged;
    procedure SetTreeExpandedLevels(AValue: Integer);
    { #352. The start state of every node nobody has expanded or collapsed: collapsed from
      level TreeExpandedLevels down (never a root --grid-tree-root: 0 keeps open), expanded
      above it. Once per build of the tree index, as the order is built (RebuildOrder) or
      made to follow it (SyncTreeOrder); no event, no undo -- a node starts so. #359: not while
      the grid is grouped, nor while a form is read (whether it is grouped is not known yet).
      Review: a row with rows under it has children -- the index says so, OnGetHasChildren is
      not asked; a row with none is left to LeafStart. True = a flag the order hangs on (a
      row with rows under it) changed. }
    function  ApplyTreeStart: Boolean;
    { Review. The order stands, and the tree index was read again since it was built (a cell
      written while the levels come from OnGetNodeLevel): the start states of the index as it
      is (ApplyTreeStart), and whether the order is stale for them -- a node started
      otherwise, or, with a node collapsed, a row went under another parent. True = stale
      (FOrderValid is False now). Not for every question about the order (a loop that writes
      and asks would read the tree again each time): a paint and the questions about a
      node's state ask, through FollowTree. }
    function  SyncTreeOrder: Boolean;
    { Review. SyncTreeOrder, and when the order was stale, the order, the scroll range and
      the picture rebuilt for it. }
    procedure FollowTree;
    { Review. The start states for the tree as it is now, before a node's state is asked:
      while the order is to be built anyway, ApplyTreeStart; while it stands, FollowTree. }
    procedure TreeStartNow;
    { Review. The start state of a row with no rows under it, which only OnGetHasChildren can
      say has children (to be loaded as it opens): worked out the first time the grid asks
      about the row after ApplyTreeStart (painting its mark, a key, a call), so that the host
      is asked about the rows the grid asks about anyway. Its flag hides no row. }
    procedure LeafStart(ARow: Integer);
    { a node's collapsed flag as it is stored, without ApplyTreeStart first }
    function  TreeFlag(ARow: Integer): Boolean;
    { #352: the user or code decided this node's state: TreeExpandedLevels leaves it alone }
    procedure SettleTreeRow(ARow: Integer);
    { #352: the settled marks move with their rows as the collapsed flags do }
    procedure ShiftTreeSettled(AFrom, ADelta: Integer);
    { --- #357: node icons and check boxes --- }
    procedure SetTreeImages(AValue: TCustomImageList);
    procedure TreeImagesChanged(Sender: TObject);
    procedure SetOnGetNodeImage(AValue: TTyGridNodeImageEvent);
    procedure SetTreeCheckBoxes(AValue: Boolean);
    function  GetNodeChecked(ARow: Integer): Boolean;
    procedure SetNodeChecked(ARow: Integer; AValue: Boolean);
    function  GetNodeCheckState(ARow: Integer): TCheckBoxState;
    procedure SetNodeCheckState(ARow: Integer; AValue: TCheckBoxState);
    { the icon slot is there: TreeImages has items }
    function  TreeIconsShown: Boolean;
    { row ARow's stored check state (FTreeChecks), as it is }
    function  TreeCheckByte(ARow: Integer): Byte;
    { #357: the one writer of FTreeChecks }
    procedure SetTreeCheckByte(ARow: Integer; AValue: Byte);
    { #357: an entry of kind AKind holding the check states of the rows from AFrom on that have
      one (Rows: each row shl 2 or its state; none: no Rows), and recording it on the undo stack
      (RecordTreeChecks) }
    function  TreeChecksEntry(AKind: TTyGridUndoKind; AFrom: Integer): TTyGridUndoEntry;
    procedure RecordTreeChecks(AKind: TTyGridUndoKind; AFrom: Integer);
    { #357: the check states from AFrom on move by one row, as ShiftTreeFlags moves the
      collapsed flags: ADelta = +1 opens a row at AFrom holding AValue, -1 takes row AFrom's
      out and returns it. Nothing is recorded. }
    function  ShiftTreeChecks(AFrom, ADelta: Integer; AValue: Byte): Byte;
    { #357: the states for the tree as it is now: rows nobody decided for yet take their
      parent's (checked under a checked node, else unchecked), and every node with rows under
      it holds what its children say -- all checked, none, or mixed. Once per build of the tree
      index and once after any number of writes; asked before any state is read. }
    procedure SyncTreeChecks;
    { #357: the states of the tree as it is now, the parents left for later: SyncTreeChecks
      when the tree was read again since it last ran (rows nobody decided for are given their
      parent's state before anything is written, as the parent is then) }
    procedure PrepareTreeChecks;
    { #357: node ARow set to AValue (1 unchecked, 2 checked, 3 mixed): a node with rows under it
      takes 1 or 2 down to every descendant and keeps what they then say; its ancestors follow. }
    procedure PutNodeCheck(ARow: Integer; AValue: Byte);
    { #357: the user's toggle of node ARow (a click on its box, Space): OnNodeChecking may
      refuse it; a node that is checked is cleared, any other is checked, with its subtree, and
      OnNodeChecked tells it once, after its parents followed. }
    procedure UserToggleNodeCheck(ARow: Integer);
    { --- #358: the parents' subtotals --- }
    procedure SetTreeSubtotals(AValue: TTyGridTreeSubtotals);
    { gtsFooter with an aggregate somebody computes: a tree's own order gets footer rows }
    function  TreeFootersWanted: Boolean;
    { a node's subtotal of column ACol over its descendants the footer band counts; AText the
      host's text for gagCustom (OnAggregate) }
    function  NodeSubtotal(ARow, ACol: Integer; out AText: string): Double;
    { the aggregate AKind of column ACol over ARows, as node ARow's subtotal (gagCustom asks
      OnAggregate with ARow as the group index); AText the host's text }
    function  SubtotalOfRows(ARow, ACol: Integer; AKind: TTyGridAggregate;
      const ARows: TTyIntArray; out AText: string): Double;
    { #368: FSubSortTexts / FSubSortSet for AKeys, from the rows the band counts (ACounted) --
      taken while the order is built, where NodeSubtotal cannot ask for the band }
    procedure PrepareSubtotalSort(const AKeys: TTyGridSortKeys; const ACounted: array of Boolean);
    { #368: an on-parent subtotal changes what the tree's sort compares }
    function  SubtotalsSortTree: Boolean;
    { the descendants of node ARow the footer band counts, in the tree's pre-order }
    function  NodeSubtotalRows(ARow: Integer): TTyIntArray;
    { FTreeCounted and FTreeCountedBelow for the data and the tree as they are (one pass, kept
      until the aggregates change) }
    procedure EnsureTreeCounted;
    { #358 review: node ARow has descendants the footer band counts -- a subtotal of something }
    function  NodeHasSubtotal(ARow: Integer): Boolean;
    { the parent row ARow draws its subtotal in column ACol instead of its value (gtsOnParent) }
    function  ShowsSubtotalOnParent(ACol, ARow: Integer): Boolean;
    procedure RenderTreeFooter(P: TTyPainter; APos, ANode: Integer; const M: TTyGridMetrics;
      const AFrame: TTyStyleSet);
    function  AnyAncestorCollapsed(const AOpen: array of Integer;
      ALevel: Integer): Boolean;
    function  GetGroupCol: Integer;
    function  IsGroupColumn(ACol: Integer): Boolean;
    { #343: the grouped columns as the columns name them: GroupIndex >= 0, by GroupIndex,
      a tie by the column's index. }
    function  ColumnsGroupCols: TTyIntArray;
    { #343: level ALevel's GroupDirection (its column's). }
    function  GroupLevelDirection(ALevel: Integer): TTySortDirection;
    { #343: the grid groups by ACols from now on. AForce: even when they are the grouped
      columns already (GroupByColumns forgets the collapsed groups whatever it is given). }
    procedure ApplyGroupCols(const ACols: TTyIntArray; AForce: Boolean);
    function  RowPassesFilter(ARow: Integer): Boolean;
    procedure EnsureOrder;
    procedure ResetOrder;
    function  CompareRows(ACol, ARow1, ARow2: Integer): Integer;
    procedure MergeSortOrder(ACol: Integer; ADirection: TTySortDirection);
    procedure MergeSortOrderByKeys(const AKeys: TTyGridSortKeys);
    { #127:这一列按什么比 —— 列自己的,其次网格的;gskAuto 看这一列的内容。 }
    function  SortKindOf(ACol: Integer): TTyGridSortKind;
    function  DetectSortKind(ACol: Integer): TTyGridSortKind;
    procedure ShowSortInHeader(ACol: Integer; ADir: TTySortDirection);
    procedure SetGroupRowFormat(const AValue: string);
    procedure SeedSort(ACol: Integer; ADir: TTySortDirection);
    procedure SetSortKind(AValue: TTyGridSortKind);
    procedure SetBlanksPosition(AValue: TTyGridBlanksPosition);
    procedure SetSortIgnoreCase(AValue: Boolean);
    procedure ReapplySort;
    procedure ColumnSortKindChanged(ACol: Integer);
    { #343: a column's GroupIndex (ADirectionOnly False) or a grouped column's
      GroupDirection changed. Waits for Loaded while the form is read. }
    procedure ColumnGroupingChanged(ADirectionOnly: Boolean);
    { #343: a column of this grid is being destroyed. }
    procedure GroupColumnGoing;
    { #343: FGroupCols brought up to date after a column left (see FGroupColsStale). }
    procedure GroupColsNow;
    { --- #346: the cursor on a group row --- }
    function  GetFocusedGroup: Integer;
    { where group AGroupIndex's heading is shown (-1: not shown); after EnsureOrder }
    function  GroupHeadingPos(AGroupIndex: Integer): Integer;
    { the path of the group around APath's group ('' for an outermost one) }
    function  GroupParentPath(const APath: string): string;
    { the display position of the cursor: the focused heading's, or its data row's (-1) }
    function  CursorPos: Integer;
    { the display position ADelta stops away from APos, the stops being the data rows and
      the group headings (a footer row is passed over), clamped to the first / last stop.
      APos -1 (not shown): a step down starts before the first row, a step up after the last. }
    function  StopStep(APos, ADelta: Integer): Integer;
    { the cursor onto display position APos: a heading takes the group focus, a data row is
      MoveCursor(ACol, its row) }
    procedure MoveCursorToPos(ACol, APos: Integer);
    procedure FocusGroupRow(AGroupIndex: Integer);
    { the cursor off the group row, back on Row; ANotify: OnFocusedGroupChange }
    procedure LeaveGroupFocus(ANotify: Boolean);
    procedure FocusedGroupChanged;
    { after a rebuild: a focused heading that is no longer shown hands the cursor to the
      nearest heading above it that is, else to Row, else to the first row shown }
    procedure KeepGroupFocusValid;
    { the move KeepGroupFocusValid made, reported as MoveCursor reports one: CursorMoved, then
      OnFocusedGroupChange. Inside a paint it is put off to the message loop (AsyncGroupFocus);
      a change made while one waits is reported with it, once. }
    procedure ReportGroupFocus;
    procedure AsyncGroupFocus(Data: PtrInt);
    procedure ScrollPosIntoView(APos: Integer);
    { Up / Down, PgUp / PgDn, Ctrl+Home / End (and Home / End on a group row) over the stops
      of a grouped grid }
    function  GroupNavKeyDown(var Key: Word; Shift: TShiftState): Boolean;
    { the keys of a focused group row }
    function  GroupRowKeyDown(var Key: Word; Shift: TShiftState): Boolean;
    { a column move on a group row (Col :=, Ctrl+Left / Right, Shift+Home / End): only the
      column is remembered -- no data row is entered, no collapsed group opened }
    procedure RememberGroupRowCol(ACol: Integer);
    { '-' collapse (or up to the parent), '+' expand, '*' expand all below, 't' toggle }
    procedure GroupRowAction(AGroupIndex: Integer; AAction: Char);
    { --- #352: groups that start collapsed --- }
    procedure SetGroupsExpandedLevels(AValue: Integer);
    { the level of the group a path names (0 = outermost) }
    function  GroupPathLevel(const APath: string): Integer;
    function  IsPathCollapsed(const APath: string; ALevel: Integer): Boolean;
    procedure SetPathCollapsed(const APath: string; ACollapsed: Boolean);
    { #343: the rows are grouped by column ACol (FGroupCols as it stands) }
    function  CellGroupsRows(ACol: Integer): Boolean;
    { #351: the paths of the groups the grid has now, sorted for a binary search (the caller
      frees it); after EnsureOrder }
    function  GroupPathSet: TStringList;
    { #351, #352: the layout's lists of collapsed and of open groups -- the groups the grid has
      now and the states it remembers for the ones it has not (filtered out); '' ungrouped }
    procedure LayoutGroupStates(out ACollapsed, AOpened: string);
    { --- #345: the grouping panel and the header menu --- }
    procedure SetShowGroupPanel(AValue: Boolean);
    function  GroupPanelChipText(ALevel: Integer): string;
    { groups by ACols (outer first) as GroupByColumns does, the directions kept }
    procedure RegroupAs(const ACols: TTyIntArray);
    { column ACol into the grouping at insertion index AIndex (out of it with AIndex -1) }
    procedure PlaceGroupColumn(ACol, AIndex: Integer);
    procedure HeaderMenuClick(Sender: TObject);
    procedure ShowHeaderMenu(ACol, X, Y: Integer);
    { #345: a chip press ends without acting: its release was lost (another press came, cancel
      mode, the capture taken away). FReleasingLeft: inside LM_LBUTTONUP, where LCL lets go of
      the capture before MouseUp -- that release is the chip's own. }
    procedure CancelChipPress;
    procedure WMLButtonUp(var Message: TLMLButtonUp); message LM_LBUTTONUP;
    procedure LMGridCancelMode(var Message: TLMessage); message LM_CANCELMODE;
    { --- #353: groups ordered by a subtotal --- }
    procedure SetGroupSortColumn(AValue: Integer);
    { GroupSortColumn names a column with an aggregate someone computes, on a grouped grid }
    function  GroupSortApplies: Boolean;
    { inside RebuildOrder, after BuildGroups: each level's groups in the order of their
      subtotals, and the groups cut again }
    procedure OrderGroupsBySubtotal;
    { --- #355: sticky group rows --- }
    procedure SetStickyGroupRows(AValue: Boolean);
    { the group of level ALevel display position APos belongs to (a heading: its own group
      at its level; a footer: its group's), -1 for none; from FPosGroup (StickyGroupRows) }
    function  GroupAtLevel(APos, ALevel: Integer): Integer;
    { display position APos is a heading pinned now; ARow where and how }
    function  PinnedRowOf(APos: Integer; out ARow: TTyGridPinnedRow): Boolean;
    { the pinned rows drawn over the rows: each as its group row would be drawn there (the
      frame's ground, then what the frame paints, with the metrics of a scroll that puts its
      heading there), then the frozen band's edge under them }
    procedure RenderPinnedGroupRows(P: TTyPainter; const M: TTyGridMetrics;
      const AFrame: TTyStyleSet);
    { --- #356: exports that carry the group rows --- }
    { the texts of the line an export writes for display position APos, one per column of
      ACols (the columns written, in their order), when it holds a group heading or footer
      or a tree node's footer (#358) and ExportGroupRows is on; False for a data row }
    function  GroupLineCells(APos: Integer; const ACols: array of Integer;
      out ACells: TStringArray): Boolean;
    { --- #354: group intervals --- }
    { the interval of level ALevel's column }
    function  LevelInterval(ALevel: Integer): TTyGridGroupInterval;
    { the keys are asked for row by row (OnGetGroupKey, or an interval on some level) rather
      than read off the cells }
    function  GroupKeysAsked: Boolean;
    { a group's key as its heading shows it: a date interval's key as its year, month or day }
    function  GroupKeyCaption(AGroupIndex: Integer): string;
    procedure KeepCursorOffHiddenColumn;
    procedure ShiftColumnState(ACol, ADelta: Integer);
    function  NextMatch(const AText: string; ACaseSensitive, AWholeCell, AEditable: Boolean;
      out ACol, ARow: Integer): Boolean;
    function  EmptyIntoCell: Boolean;
    function  CompareRowsByKeys(const AKeys: TTyGridSortKeys;
      ARow1, ARow2: Integer): Integer;
    function  BlankVerdict(ACol, ARow1, ARow2: Integer;
      out ACmp: Integer): Boolean;
    { #278: the two above on texts rather than rows, for keys that are no cells }
    function  CompareCellTexts(AKind: TTyGridSortKind; const a, b: string): Integer;
    function  BlankVerdictOfTexts(AKind: TTyGridSortKind; const a, b: string;
      out ACmp: Integer): Boolean;
    { 实际生效的排序键 = (分组列,如果有) + 用户的排序键。
      **分组不再改写 FSortCol** —— 从前 BuildGroups 直接把 FSortCol 赋成分组列,
      于是一分组就悄悄丢掉用户选的排序列。 }
    function  EffectiveSortKeys: TTyGridSortKeys;
    procedure DateEditorExit(Sender: TObject);
    procedure PickEditorChange(Sender: TObject);
    procedure PickEditorExit(Sender: TObject);
    procedure PickEditorCloseUp(Sender: TObject);
    procedure EditorKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    { Esc ONLY, for the editors that cannot share EditorKeyDown because they spend Enter on
      their own content: the memo (Enter is a newline), the spin/slider/calc/date pickers
      (Enter and the arrows drive their value). Abandoning an edit is the one gesture every
      editor owes the user, and it was reaching only two of them. }
    procedure EditorCancelKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    { The combo's Esc: an OPEN dropdown eats it to close itself, which is what the user meant;
      only a closed one abandons the edit. }
    procedure PickEditorKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);

    procedure FilterEditorChange(Sender: TObject);
    procedure FilterEditorExit(Sender: TObject);
    procedure FilterDebounceTick(Sender: TObject);
    procedure EditorExit(Sender: TObject);
    { 当前打开的编辑器此刻持有的文本,**不关闭任何东西**地读出来。EndEdit 也经它取值,
      于是宿主校验时看到的字符串和最终写回的是同一个,不可能漂成两个。 }
    function PendingEditText: string;
    { #140: what the edit writes to the cell. An editor that opens showing the cell in its own
      form -- a spin edit shows '' as 0, a date editor shows today, a slider clamps 250 to 100 --
      wrote that form back although the user changed nothing; the cell is then left as it is. }
    function EditedText: string;
    { #140: the block Copy puts on the clipboard, in display space; Cut clears exactly this. A
      row selection is whole rows, a column selection whole columns. }
    function ClipboardRect: TRect;
    procedure SetReadOnly(AValue: Boolean);
    { 把焦点还给正在打开的编辑器。只从**手势处理**里调(点击/按键之后,焦点变化已经完成);
      绝不从 EditorExit 这类失焦回调里调 —— 那是 widgetset 层的焦点递归陷阱。 }
    procedure RefocusEditor;
    { #52: an arrow one of the grid's own children leaves standing. See the implementation. }
    function ChildKey(var Message: TLMKey): Boolean; override;
    { Tab's cell-to-cell move (goTabs). False at the last cell (the first with ABack), where
      Tab leaves the grid, as in LCL. }
    function TabMove(ABack: Boolean): Boolean;
    { MoveCursor's work; MoveCursor adds the editor goAlwaysShowEditor keeps open (#462). }
    procedure PlaceCursor(ACol, ARow: Integer);
    function  EditorTargetRect: TRect;
    function  CellKey(ACol, ARow: Integer): string;
    function  GetCells(ACol, ARow: Integer): string;
    procedure SetCells(ACol, ARow: Integer; const AValue: string);
    { SetCells without the range check (#140): for the grid's own moves -- inserting or deleting
      rows and columns carries the cells across a count that is changing -- and for undo. }
    procedure StoreCell(ACol, ARow: Integer; const AValue: string);
    { #140: raises EListError for a cell outside the columns and RowCount, as LCL raises
      (grids.pas, TVirtualGrid.GetCells). A write there was stored, and turned up later when rows
      or columns were added. }
    procedure CheckCellIndex(ACol, ARow: Integer);
    procedure SetCol(AValue: Integer);
    procedure SetSelectionMode(AValue: TTyGridSelectionMode);
    function  GetCellColor(ACol, ARow: Integer): TTyColor;
    procedure SetCellColor(ACol, ARow: Integer; AValue: TTyColor);
    function  GetCellTextColor(ACol, ARow: Integer): TTyColor;
    procedure SetCellTextColor(ACol, ARow: Integer; AValue: TTyColor);
    function  GetCellReadOnly(ACol, ARow: Integer): Boolean;
    procedure SetCellReadOnly(ACol, ARow: Integer; AValue: Boolean);
    { 把当前的活动矩形固化进 FSelRects(Ctrl+点时用)。 }
    procedure CommitActiveSelection;
    function  ActiveSelectionRect: TRect;   { 显示序空间 }
    procedure SelectionChanged;
    function  GetSelectedRange(AIndex: Integer): TRect;
    function  GetSelectedRangeCount: Integer;
    function  GetEditorMode: Boolean;
    procedure SetEditorMode(AValue: Boolean);
    function  GetSelectedColumn: TTyGridColumn;
    function  GetModified: Boolean;
    procedure SetModified(AValue: Boolean);
    { Backing pair for the read/write Selection property (declared further down --
      Object Pascal wants the accessors first). }
    function  GetSelection: TRect;
    procedure SetSelection(const AValue: TRect);
    { 全状态流的内容段(数据行序)。见实现处的说明。 }
    function  StateContentText: string;
    procedure SetRow(AValue: Integer);
  protected
    { #127:宿主写的 Header.SortColumn / SortDirection 真的排序(从前只动了那个三角);
      窗体里存着的排序在 Loaded 里种下排序键。 }
    procedure DoHeaderChanged; override;
  protected
    { #140: True when the editor BeginEdit is opening shows the cell's own value. False when
      a descendant opens it on a draft of the user's -- the DB grid, on a value its field
      refused -- which then is a change, written as typed. }
    function EditorOpensOnTheCell: Boolean; virtual;
    { #139: Enter in the cell editor goes on to the next row, as Enter on the grid does.
      False: it only writes the cell, and the cursor stays (the DB grid's record). }
    function EnterInTheEditorMovesDown: Boolean; virtual;
    { #462 goAlwaysShowEditor.
      ShowAlwaysShownEditor opens the editor on the cursor's cell when the option keeps one
      open there and none is: while the grid itself holds the focus, or, with AFollowing, when
      the edit that was just open on the cell the cursor left follows it (its editor held the
      focus, and closing it handed the focus away). It never opens one that would take the
      focus from outside the grid. Called after every gesture that can close the editor --
      a move, a press, a key, Esc, Enter, a pick, the focus coming back.
      HoldAlwaysShownEditor / ReleaseAlwaysShownEditor (counted) keep it from opening
      meanwhile: the DB grid holds it while its data link reports a change, and opens it
      once the record is settled.
      OpeningAlwaysShownEditor is True while it opens one: the DB grid leaves the dataset
      browsing until the first change (EditedTextChanged), as LCL's grid does. }
    procedure ShowAlwaysShownEditor(AFollowing: Boolean);
    procedure HoldAlwaysShownEditor;
    procedure ReleaseAlwaysShownEditor;
    property OpeningAlwaysShownEditor: Boolean read FAutoOpening;
    { #462: the user has changed what the open editor holds -- every editor's change, before
      OnEditChange. The default does nothing; the DB grid puts the dataset in dsEdit here
      when the editor opened without (OpeningAlwaysShownEditor). }
    procedure EditedTextChanged; virtual;
    { #463: the texts AutoFitColumn measures in column ACol, besides its title: the cells
      written to it (the store is sparse, so a million empty rows cost nothing). A grid whose
      cells live elsewhere lists its own -- the DB grid, the records in its window. }
    procedure CollectColumnTexts(ACol: Integer; ATexts: TStrings); virtual;
    { #463: the width (logical px) that fits column ACol's title and CollectColumnTexts in
      the cell and header fonts, with the cell's padding -- what AutoFitColumn gives it. }
    function ContentFitWidth(ACol: Integer): Integer;
    { #462: the focus has come to the grid: the editor goAlwaysShowEditor keeps open. }
    procedure DoEnter; override;
    procedure OptionsChanged; override;
    function  GetCellText(ACol, ARow: Integer): string; override;
    procedure RenderCells(P: TTyPainter; const M: TTyGridMetrics;
      const AFrame: TTyStyleSet); override;
    { 先于列 / 行数读到的 Col / Row 在这里落位 —— SetCol / SetRow 读窗体时那一半的另一半。 }
    procedure Loaded; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    { #345: the capture taken away while a chip is held: the chip is let go (CancelChipPress) }
    procedure CaptureChanged; override;
    { #346: counted in FRendering -- what the order built in a paint moves is reported after it.
      (Paint asks for the order before RenderTo only for an open editor, on a data row.)
      Review: the order follows a tree index read again since it was built before a pixel is
      painted (FollowTree) -- inside that count too. }
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer); override;
    { #345: the right-click on a header that showed the grid's own header menu (MouseDown) is
      handled -- left unhandled, the window passes it on to its parent, and the form's
      PopupMenu showed as well }
    procedure DoContextPopup(MousePos: TPoint; var Handled: Boolean); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure ThumbTracking(AActive: Boolean; APos: Integer); override;
    { #168 }
    procedure NavKeyDown(var Key: Word; Shift: TShiftState);
    procedure AnyEditorChanged(Sender: TObject);
    function AskCanSort(ACol: Integer): Boolean;
    { 焦点离开了**整个网格**才会到这里 —— 移到网格里的另一格时 LCL 的 CM_EXIT 只送到
      编辑器为止。被校验拦下的编辑到这里就算放弃:走开和按 Esc 是同一种表态。 }
    procedure DoExit; override;
    { 直接敲可打印字符就进编辑并把这个字符当作第一笔 —— 表格录入的基本手感。
      从前只有 KeyDown、没有 KeyPress 覆写,必须先按 F2 或双击才能输入。 }
    procedure KeyPress(var Key: Char); override;
    { 多字节按键(中日韩输入法提交的字)**只能**从这里进来。LCL 递给 KeyPress 的是
      Char(Message.CharCode),而 CharCode 是一个 UTF-16 码元:'中'(U+4E2D)在这一步
      被压成单字节,按系统代码页转不出来就成了 '?' —— 敲中文开编辑,格子里躺着的就是
      那个 '?'。UTF8KeyPress 拿到的才是完整的 UTF-8 字。
      单字节仍旧走 KeyPress(那边 Key := #0 的吞键语义原封不动),这里只补它接不住的
      那一半;接住之后 FEditing 已经是 True,随后到达的 KeyPress 第一句就退出去了。 }
    procedure UTF8KeyPress(var UTF8Key: TUTF8Char); override;
    { 用 AChar 作为第一笔开编辑。KeyPress 与 UTF8KeyPress 共用,免得"覆盖原值"
      这条与 Excel 对齐的规则写两遍、走两样。 }
    function  TypeIntoCell(const AChar: string): Boolean; virtual;
    { 这一格允许输入哪些字符(空 = 不限)。取自列级 ValidChars。 }
    { gekSpin / gekSlider 的范围与 gekMask 的掩码,取自列;列没配就用默认。 }
    function  EditorMinFor(ACol: Integer): Integer; virtual;
    function  EditorMaxFor(ACol: Integer): Integer; virtual;
    function  EditMaskFor(ACol: Integer): string; virtual;
    function  CharCaseFor(ACol: Integer): TEditCharCase; virtual;
    function  ValidCharsFor(ACol, ARow: Integer): string; virtual;
    function  MaxEditLengthFor(ACol, ARow: Integer): Integer; virtual;
    { 内建的行内文本编辑器。protected 暴露给派生类与测试 —— 用来断言
      "宿主 EditLink 接管时内建编辑器不出场"。 }
    property InlineEditor: TTyEdit read FEditor;
    { 筛选行的编辑器。与上面那个是**两个**控件 —— 见字段处的说明。 }
    property FilterEditor: TTyEdit read FFilterEditor;
    { 列头筛选下拉的面板:**只建不显示**。显示要开一个真窗口,而面板里每个数都是
      代码摆出来的 —— protected 暴露给测试,好在没有窗口的地方量它。 }
    procedure EnsureFilterDropDown;
    property FilterDropDownPanel: TTyPanel read FFilterPanel;
    { protected 暴露给测试 —— 回车/Esc 的分派是筛选行唯一的键盘契约。 }
    procedure FilterEditorKeyDown(Sender: TObject; var Key: Word;
      Shift: TShiftState);
    { 编辑器里的按键级过滤。**必须挂在编辑器上** —— 网格自己的 KeyPress
      开头就 `if FEditing then Exit`,所以它只管得到开编辑的第一个字符;
      F2/双击进来之后的每一次敲击都到不了那里。
      protected:测试要从编辑器这一侧敲键。 }
    procedure EditorKeyPress(Sender: TObject; var Key: Char);
    property SpinEditor: TTySpinEdit read FSpinEditor;
    property SliderEditor: TTyTrackBar read FSliderEditor;
    property MemoEditor: TTyMemo read FMemoEditor;
    property MaskEditor: TTyMaskEdit read FMaskEditor;
    property CalcEditor: TTyCalcEdit read FCalcEditor;
    property DateEditor: TTyDateTimePicker read FDateEditor;
    { 星级格里第 AStar 颗星(1-based)的矩形。绘制与命中共用它。 }
    function RatingStarRect(ACol, ARow, AStar: Integer): TRect;
    procedure SetRatingByPoint(ACol, ARow, X, Y: Integer); override;
    { 星级格写成 AValue 分(0..TyGridRatingMax):点星和敲数字都走这里,
      照常经 OnCellEdited(可否决)、SetEditText、OnRatingChange。 }
    procedure SetRatingValue(ACol, ARow, AValue: Integer); virtual;
    { 触发省略号按钮:问宿主要新值,接受就写回(照常走 OnCellEdited)。 }
    procedure InvokeEllipsis(ACol, ARow: Integer); virtual;
    procedure DblClick; override;
    { 该格该用哪种编辑器。默认取 DefaultEditorKind,OnGetEditorKind 可逐格覆盖。 }
    function EditorKindFor(ACol, ARow: Integer): TTyGridEditorKind; virtual;
    { 这一格能不能编辑(T6)。与 EditorKindFor 分开:那个管**长什么样**,
      这个管**能不能动**。 }
    function CanEditCell(ACol, ARow: Integer): Boolean; virtual;
    { 拖纵向滚动条时的提示文字(T10)。没挂钩子返回空串。 }
    function ScrollHintFor(ATopRow: Integer): string; virtual;
    procedure EditorTextChanged(Sender: TObject);
    { 勾选框语义:'1'/'true'/'是'/'y' 都算勾上。写回时统一成 '1'/''。 }
    function  CellDisplayFor(ACol, ARow: Integer): TTyGridCellDisplay; virtual;
    { 基类的问法(按钮矩形/命中要用),转给上面这个。 }
    function  CellDisplayOf(ACol, ARow: Integer): TTyGridCellDisplay; override;
    function  IsActiveCell(ACol, ARow: Integer): Boolean; override;
    function  IsActiveRow(ARow: Integer): Boolean; override;
    { Options 的 goEditing / goRowSelect 两位在这里才有真身。
      goEditing 是 ReadOnly 的**反**面 —— 名字反过来是 LCL 的选择,不是我们的,
      同名同义比"我们觉得哪个更顺"重要。 }
    function  GetOptEditing: Boolean; override;
    procedure SetOptEditing(AValue: Boolean); override;
    function  GetOptRowSelect: Boolean; override;
    procedure SetOptRowSelect(AValue: Boolean); override;
    { #488: the cells of the columns dropped go with them (RemoveCols), so a column added
      again is empty; columns added go through InsertCols. }
    procedure SetColCount(AValue: Integer); override;
    procedure KeepCursorVisible; override;
    function  FAttrs2Find(ACol, ARow: Integer): TTyGridCellAttr; override;
    function  ShouldDrawCellText(ACol, ARow: Integer): Boolean; override;
    { #170: a check cell, editable or not -- what draws the box. }
    function  IsCheckCell(ACol, ARow: Integer): Boolean;
    { **画出来的**那串文字。与 GetCellText(原始值)分开:
      格式化只作用于显示,编辑器/导出/排序一律走原始值。
      绘制路径**只能**走这个,否则"哪些地方算显示"会散成一堆判断。 }
    function  DisplayCellText(ACol, ARow: Integer): string; override;
    { goTruncCellHints 用:这一格的文字放不下就答全文,放得下答空串。
      protected 而不是 private —— 派生类改写了 DisplayCellText / 列宽的话
      也该能改写"什么算放不下"。 }
    function  TruncatedCellHint(ACol, ARow: Integer): string; virtual;
    function  CellAppearance(ACol, ARow, ADisplayPos: Integer;
      const AFrame: TTyStyleSet): TTyGridCellAppearance; override;
    function  SelectionInk(ACol, ARow: Integer; const AAppearance: TTyGridCellAppearance;
      out AInk: TTyColor): Boolean; override;
    { The selection fill's style: TyGridCell:selected, or TyGridCellSelectedInactive while
      the grid is unfocused and HideSelectionWhenInactive is on. The fill and the ink read it
      from here, so they cannot come from two different states. }
    function  SelectionFillStyle: TTyStyleSet;
    { #60: the cursor cell keeps its own look (TyGridActiveCell) instead of the selection's,
      because the selection holds more than that one cell. }
    function  CursorStandsOut(ACol, ARow: Integer): Boolean;
    procedure EditorFollowCell; override;
    function  HoverIsHyperlink(X, Y: Integer): Boolean; override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    { #154: the borrowed Hint and ShowHint given back. }
    procedure MouseLeave; override;
    function  RowHeightOf(ARow: Integer): Integer; override;
    function  RowTops: TTyIntArray; override;
    procedure InvalidateRowMetrics; override;
    procedure RenderColorCell(P: TTyPainter; ACol, ARow: Integer;
      const AFrame: TTyStyleSet); virtual;
    procedure RenderImageCell(P: TTyPainter; ACol, ARow: Integer;
      const AFrame: TTyStyleSet); virtual;
    procedure RenderProgressCell(P: TTyPainter; ACol, ARow: Integer;
      const AFrame: TTyStyleSet); virtual;
    procedure RenderRatingCell(P: TTyPainter; ACol, ARow: Integer;
      const AFrame: TTyStyleSet); virtual;
    function  HyperlinkTextColor(const AFallback: TTyColor): TTyColor;
    { 超链接单元格的下划线 + 批注标记。文字本身仍走通用的文字层
      (链接色由 CellAppearance 从 TyGridHyperlink 取)。 }
    procedure RenderHyperlinkCell(P: TTyPainter; ACol, ARow: Integer;
      const AFrame: TTyStyleSet);
    procedure RenderCommentMark(P: TTyPainter; ACol, ARow: Integer;
      const AFrame: TTyStyleSet);
    procedure RenderPickListArrow(P: TTyPainter; ACol, ARow: Integer;
      const AFrame: TTyStyleSet);
    { 弹取色对话框改这一格的颜色(值存 #RRGGBB)。 }
    procedure ToggleCellColor(ACol, ARow: Integer);
    { 勾选框的绘制槽(单元格内居中的小方块)。命中与绘制共用它。 }
    function  CheckBoxRect(ACol, ARow: Integer): TRect;
    { 省略号按钮的矩形(贴格右缘)。不是省略号格时返回空矩形;与绘制同源。 }
    function  EllipsisRect(ACol, ARow: Integer): TRect;
    { #489: does this gekEllipsis cell show its button? Every row by default (the string
      grid's look); the DB grid shows it in the current cell only, as LCL's and VCL's do.
      EllipsisRect is empty where it answers False, so the paint and the click agree. }
    function  ShowsEllipsisButton(ACol, ARow: Integer): Boolean; virtual;
    { #489: a cell that shows its ellipsis button keeps its text clear of it. }
    function  CellTextTrailingReserve(ACol, ARow: Integer): Integer; override;
    procedure RenderEllipsisCell(P: TTyPainter; ACol, ARow: Integer;
      const AFrame: TTyStyleSet); virtual;
    procedure RenderCheckCell(P: TTyPainter; ACol, ARow: Integer;
      const AFrame: TTyStyleSet); virtual;
    procedure RenderFooter(P: TTyPainter; const M: TTyGridMetrics;
      const AFooterRect: TRect; const AFrame: TTyStyleSet); override;
    { 把一格喂进累加器。virtual:派生类可以换聚合口径,
      测试也靠它数"一帧扫了多少格"(汇总缓存的守卫)。 }
    procedure AccumulateCell(ACol, ADataRow: Integer; AKind: TTyGridAggregate;
      var AAcc: Double; var ACount: Integer; var AStarted: Boolean); virtual;
    function  AggregatePrefix(AKind: TTyGridAggregate): string;
    { #275: an aggregate's value as the band, a heading or a footer row writes it: the
      column's AggregateFormat when it has one, otherwise the kind's prefix and '0.##'. }
    function  AggregateText(ACol: Integer; AKind: TTyGridAggregate; AValue: Double): string;
    { #276: the rows the footer band totals -- the data rows of the display order. }
    function  FooterBandRows: TTyIntArray;
    { #276: gagCountFilled (ADistinct False) and gagCountDistinct over ARows. }
    function  CountCellsOf(ACol: Integer; const ARows: array of Integer;
      ADistinct: Boolean): Integer;
    { #276: a gagCustom value and text from OnAggregate (0 and '' without it). }
    procedure CustomAggregate(ACol, AGroupIndex: Integer; const ARows: array of Integer;
      out AValue: Double; out AText: string);
    { A group's value for a column, cached (#272), and for gagCustom the host's text. }
    function  GroupAggregate(AGroupIndex, ACol: Integer; out AText: string): Double;
    { 选区外框 + 填充柄,和焦点框。画在格线之上:外框的右缘和下缘就在格线那一像素上,
      画在格线之前会被盖掉。 }
    procedure RenderOverlay(P: TTyPainter; const M: TTyGridMetrics; const AFrame: TTyStyleSet); override;
    { #355: the group headings pinned under the column headers at the scroll position of M,
      outer level first (StickyGroupRows; empty otherwise). The probe goes down the body one
      level at a time: the row under the levels pinned so far belongs to a group of the next
      level whose heading has scrolled above that line -- that heading is pinned there, and
      the next probe goes below it. A pinned row never reaches below the end of its group
      (its last row or its footer): the next heading pushes it up as it arrives. }
    function  PinnedGroupRows(const M: TTyGridMetrics): TTyGridPinnedRows;
    function  RowPosAt(AY: Integer; const M: TTyGridMetrics): Integer; override;
    function  RowViewTop(APos: Integer; const M: TTyGridMetrics): Integer; override;
    function  PinnedBandBottom(const M: TTyGridMetrics): Integer; override;
    procedure RenderSelectionFrame(P: TTyPainter; const M: TTyGridMetrics;
      const AFrame: TTyStyleSet); virtual;
    procedure RenderGroupRow(P: TTyPainter; APos, AGroupIndex: Integer;
      const M: TTyGridMetrics; const AFrame: TTyStyleSet); virtual;
    { #274: a group's footer row -- its subtotals under their columns, in TyGridGroupFooter. }
    procedure RenderGroupFooter(P: TTyPainter; APos, AGroupIndex: Integer;
      const M: TTyGridMetrics; const AFrame: TTyStyleSet); virtual;
    { The subtotals of one group, each right-aligned under its column inside ARow. The
      heading row and the footer row draw them with this one routine. }
    procedure DrawGroupSubtotals(P: TTyPainter; AGroupIndex: Integer; const ARow: TRect;
      const M: TTyGridMetrics; const AStyle: TTyStyleSet; AInk: TTyColor;
      const ASkip: TBooleanDynArray);
    { #277: GroupRowFormat with its four arguments, the blank key named, then
      OnGetGroupText. }
    function  GroupBaseCaption(AGroupIndex: Integer): string;
    { #273: a heading's caption and the columns whose subtotals it lies over. The caption
      starts after the mark (GroupCaptionLeft, reading space) and is measured at its own
      width; a column whose rectangle it reaches, plus a 6 px gap, does not draw its subtotal
      -- that is appended to the caption in brackets instead, unless GroupRowFormat writes
      the subtotals itself (argument 3). Worked out again until it settles: appending makes
      the caption wider. Painting and GroupCaption both ask this. }
    function  GroupCaptionLayout(AGroupIndex: Integer; const M: TTyGridMetrics;
      const AStyle: TTyStyleSet; out ACovered: TBooleanDynArray): string;
    function  GroupCaptionLeft(AGroupIndex: Integer): Integer;
    { The subtotals of a group's aggregated columns, in screen order, joined with ', '.
      AOnly limits them to the columns it marks (empty: all). }
    function  JoinedSubtotals(AGroupIndex: Integer; const AOnly: TBooleanDynArray): string;
    { Does any column have an aggregate? No footer rows without one. }
    function  HasAnyAggregate: Boolean;
    { #349: does group AGroupIndex's row draw its subtotals? Only where they show once:
      ShowGroupSubtotals, and no footer row of its own carries them -- footers off (gfNone,
      or no aggregate), or gfWhenExpanded with the group collapsed. Never under gfAlways.
      A row that draws none runs its caption across. Painting and GroupCaption ask this. }
    function  GroupRowShowsSubtotals(AGroupIndex: Integer): Boolean;
    { The aggregates changed: drop the cached values, and the order too when footers depend
      on there being an aggregate at all. }
    procedure AggregatesChanged;
    function  ShowsRowNumber(APos: Integer): Boolean; override;
    function  RowNumberAt(APos: Integer): Integer; override;
    function  HasRowLineGaps: Boolean; override;
    function  RowLineGap(APos: Integer; const M: TTyGridMetrics;
      out AFrom, ATo: Integer): Boolean; override;
    procedure SetGroupFooters(AValue: TTyGridGroupFooters);
    procedure SetHideGroupedColumns(AValue: Boolean);
    { #344: a grouped column is kept out of the layout while HideGroupedColumns is on. }
    function  ColumnKeptOut(AColumn: TTyColumn): Boolean; override;
    { #345: the grouping panel is the band above the header stack. }
    function  HeaderTopPx: Integer; override;
    procedure RenderTopBand(P: TTyPainter; const M: TTyGridMetrics); override;
    { #345: chip ALevel's rectangle in the panel (screen; empty when there is none). Chips
      run from the reading start in level order: a caption and the direction's arrow. Painting
      and hitting both read it. }
    function  GroupChipRect(ALevel: Integer): TRect;
    function  GroupChipAt(X, Y: Integer): Integer;
    { #345: the insertion index (0 .. levels) a drop at X lands on -- before the first chip
      whose middle is further along the reading direction -- and the x its marker is drawn at }
    function  GroupPanelDropIndex(X: Integer): Integer;
    function  GroupPanelMarkerX(AIndex: Integer): Integer;
    { #345: the header menu for column ACol (a TTyPopupMenu the grid owns): Group by this
      column / Ungroup / Expand all groups / Collapse all groups }
    function  HeaderMenuFor(ACol: Integer): TComponent;
    property  PanelDropIndex: Integer read FPanelDropIndex;
    procedure SetOnGetGroupKey(AValue: TTyGridGroupKeyEvent);
    { #274: whether a gagCustom column has an aggregate at all depends on it }
    procedure SetOnAggregate(AValue: TTyGridAggregateEvent);
    { #279: the one way a group's collapsed state changes. APaths / ACollapse: each group
      (by path) and the state it is to end in. A group already in that state is skipped
      without an event; the others are asked (OnGroupExpanding / OnGroupCollapsing) one by
      one, a refused one keeps its state; then the order is rebuilt once, and the done
      events fire with each changed group's index in it. }
    { AHints[i]: the index APaths[i]'s group had when the caller took the path, so that it
      is found without a scan while nothing has moved (#289: it used to be handed the
      position in APaths) }
    procedure ChangeGroups(const APaths: array of string; const ACollapse: array of Boolean;
      const AHints: array of Integer);
    function  GroupIndexOfPath(const APath: string; AHint: Integer = -1): Integer;
    { #278: with OnGetGroupKey, ask each displayed row's key once per level and order the
      rows by them, stably, so the user's own order stays inside equal keys. Without the
      event, #289: only the ties of the grouped columns are ordered by their text. Nothing
      without grouping. Called from RebuildOrder between the sort and BuildGroups. }
    procedure OrderByGroupKeys;
    { The key of data row ARow at grouping level ALevel: the event's answer of the last
      rebuild, or the cell's text. }
    function  GroupKeyOf(ALevel, ARow: Integer): string;
    { #289: how two data rows' keys at grouping level ALevel compare in ADir -- the
      comparison the rows are sorted with (its ties are then ordered by the key text,
      CompareGroupKeyTexts, which is what cuts the groups). With OnGetGroupKey the keys the host answered; else the grouped column as the sort
      compares it (SortKind, SortIgnoreCase, blanks, OnCompareCells). }
    function  CompareGroupKeys(ALevel, ARowA, ARowB: Integer;
      ADir: TTySortDirection = sdAscending): Integer;
    { #289: the two rows' key texts at ALevel, exactly or ignoring case with SortIgnoreCase.
      0 = one group. }
    function  CompareGroupKeyTexts(ALevel, ARowA, ARowB: Integer): Integer;
    { #289: one level's part of a group's path (the name its collapsed state is kept by):
      the key's length, a colon and the key, so that the parts of a path can be told apart
      whatever the keys hold and each level is a part of its own (an empty outer key is
      '0:'). Folded to lower case when the groups ignore case, as they then do. }
    function  GroupPathPart(const AKey: string): string;
    { 分组行上的折叠三角槽。命中与绘制共用。 }
    function  GroupToggleRect(APos: Integer): TRect;
    function DisplayToData(APos: Integer): Integer; override;
    function DataToDisplay(ARow: Integer): Integer; override;
    function DisplayRowCount: Integer; override;
    procedure SetShowGroupSubtotals(AValue: Boolean);
    procedure SetUndoLimit(AValue: Integer);
    { 记一笔。不在事务里时自成一条(单格编辑就是这种)。 }
    procedure RecordUndo(const AEntry: TTyGridUndoEntry);
    { **所有按行下标记账的旁挂状态**在纯置换时的收口。AMap[旧行] = 新行,
      AMap[i] < 0 表示那一行没了(条目丢弃)。

      为什么要收口:两条纯置换路径(SwapRows / ApplyOrderToData)此前各搬各的,
      各漏了不同的东西 —— 交换漏了隐藏标记(藏着的行换个位置就冒出来),
      物理排序漏过格属性(A3)。**新增一种按行记账的存储时,改这里一处。**

      没做成"登记表 + 回调"的原因:这类存储只有两张,而它们的写回路径本就不同 ——
      行高必须走 SetRowHeights(撤销的记录点在那儿),隐藏标记直接进表。
      为两张表建一套注册框架,读起来比它替掉的重复更难。
      增删行是另一类(行数会变),收口在 ShiftRowKeyedTable —— 加表时那里也要加。 }
    procedure PermuteRowState(const AMap: array of Integer);
    { 上一个的**增删版**:行数会变,所以不是置换而是平移。
      从 AFromIndex 起整体挪 ADelta;ADelta < 0 时正落在 AFromIndex 上的那条丢弃。

      为什么不直接用 `ShiftRowKeyedTable` 重建两张表:那样绕过了
      `SetRowHeights` / `SetRowHidden` 两个记录点 —— 撤销一次增/删行之后,
      文字回来了而行高和隐藏标记**永久错位一格**,被删那一条更是无处可还。 }
    procedure ShiftRowStateWithUndo(AFromIndex, ADelta: Integer);
    { 增删行**穿过**某个合并块时,把它的行跨度跟着改掉。

      搬迁本身早就对了(基准格与属性一起走),漏的是跨度:在块内部插一行,
      块还是原来那么高 —— 插进来的空行被吞进块里,块尾那一行反被挤出块外。
      删除是反过来:块该缩小,却把块外的一行吸进来。 }
    procedure GrowMergesSpanningRow(AFromIndex, ADelta: Integer);
    { 增删列之后把撤销栈整个丢掉。

      **列结构本身进不了撤销栈**:记录点是 SetCells 与 SetRowCount,
      而列的增删改的是 Header.Columns —— 两个口子都够不着。于是格子内容
      被记下了、承载它们的那一列没有,撤销会把内容还原到一张列数不同的表上,
      得到一个从未存在过的状态。

      与其还原出一张四不像的表,不如明说这一步撤不了 ——
      与"超大记录整条作废"是同一条原则。
      (让列结构真正可撤销是独立的一件事,记在 grid-remaining 计划里。) }
    { 把一列的全部身份取成值快照 / 按快照把一列还原成那个样子。 }
    function  SnapshotColumn(ACol: Integer): TTyGridColumnSnapshot;
    procedure ApplyColumnSnapshot(ACol: Integer;
      const ASnap: TTyGridColumnSnapshot);
    { 记一笔列结构的改动。三种用法见 TTyGridUndoKind 的说明。 }
    procedure RecordColumnUndo(AKind: TTyGridUndoKind; ACol: Integer;
      ATo: Integer; const ASnap: TTyGridColumnSnapshot); overload;
    procedure RecordColumnUndo(AKind: TTyGridUndoKind; ACol: Integer;
      ATo: Integer = -1); overload;
    { 汇总缓存整体失效。三处汇过来:数据改(SetCells)、显示序变(InvalidateOrder,
      筛选/隐藏/分组/行数都归它)、换聚合口径(SetColumnAggregate)。 }
    procedure InvalidateAggregates;
    { 属性存储的记录点。挂在 TTyGridCellAttrStore.OnChanging 上 ——
      于是改底色/文字色/只读/合并跨度、以及三条行置换路径搬属性,
      **一律**自动进撤销栈,不必每个功能各写一段(那正是本控件反复漏东西的方式)。 }
    { 隐藏标记的记录点。`PermuteRowState` 搬四样东西,前三样都有记录点、
      这一样从前没有 —— 拖完行按 Ctrl+Z,文字回来了而藏着的还是换过去那一行。
      HideRow / UnHideRow / 行置换全部经由它。 }
    { 基类只清行高;隐藏标记在这里,补上。 }
    procedure TrimRowStateTo(ANewCount: Integer); override;
    procedure SetRowHidden(ARow: Integer; AHidden: Boolean);
    { #268: the one writer of a node's collapsed flag. ARecord = the write is part of moving
      rows (insert, delete, move, physical sort) and goes on the undo stack with them; a
      toggle by the user or from code is view state and is not recorded. }
    procedure SetNodeCollapsedFlag(ARow: Integer; AValue: Boolean; ARecord: Boolean);
    { #268: the flags from AFrom on move by one row: ADelta = +1 opens a row at AFrom with
      AFlag, -1 takes row AFrom's out and returns it. Only the flags at or after AFrom move,
      and nothing is recorded: the caller records the shift itself. }
    function  ShiftTreeFlags(AFrom, ADelta: Integer; AFlag: Boolean): Boolean;
    { #268: the flags of the pairs (from, to) in APairs go from 'from' to 'to' (AInverse:
      back from 'to' to 'from'). The pairs are a permutation of the rows they name. }
    procedure MoveTreeFlags(const APairs: array of Integer; AInverse: Boolean);
    { the data rows whose flag is set, ascending }
    function  CollapsedNodeRows: TTyIntArray;
    { #279: one call that expands or collapses nodes runs between these two. SetNodeState
      asks the host and, when allowed and the state really changes, sets it and remembers
      the node; the outermost EndNodeChanges rebuilds the order once and then tells the host
      about every node it remembered. }
    procedure BeginNodeChanges;
    procedure EndNodeChanges;
    function  SetNodeState(ARow: Integer; ACollapse: Boolean): Boolean;
    { #285: opens what hides ARow -- every collapsed group it belongs to, every collapsed
      node above it -- and nothing else. A row the filter hides is left hidden. The host is
      asked and told as for any other expanding; a refusal leaves the row hidden. }
    procedure RevealRow(ARow: Integer); virtual;
    { #281. The tree's keys on the cursor row, with a tree column: Alt+Right expands a
      collapsed node, Alt+Left collapses an expanded one and otherwise goes to the parent
      (neither moves sideways); numpad + - * do the same (* the whole subtree) where the
      cell under the cursor cannot be edited -- in one that can, they type. True = the key
      was the tree's (Key is 0). }
    function  TreeKeyDown(var Key: Word; Shift: TShiftState): Boolean;
    { #346. On a data row of a grouped grid, Alt+Left collapses the innermost group around it
      and puts the cursor on that group's row; Alt+Right expands it. Mirrored under RTL, as
      the tree's. True = the key was the grouping's (Key is 0). }
    function  GroupAltKeyDown(var Key: Word; Shift: TShiftState): Boolean;
    { #281. A double-click on a tree cell that cannot be edited toggles its node -- unless
      its presses were on the mark, which toggled it already. True = it was the tree's. }
    function  TreeDblClick: Boolean;
    { the cursor's cell cannot be edited: a read-only grid, or CanEditCell says no }
    function  TreeCellIsReadOnly(ACol, ARow: Integer): Boolean;
    { #280: the shown rows' facts for the tree lines, worked out again after the order was
      rebuilt }
    procedure EnsureTreeShown;
    function  TreeLineContinues(ANode, APos: Integer): Boolean; override;
    { #348: TreeKeyColumn and TreeParentColumn are both set; the texts are the cells' }
    function  TreeFromKeys: Boolean; override;
    function  TreeKeyText(ARow: Integer; AParent: Boolean): string; override;
    { #352: every node starts again as TreeExpandedLevels says }
    procedure TreeStartOver; override;
    { #359: a tree column and no grouping (TreeOrderApplies) }
    function  TreeInForce: Boolean; override;
    { #357: the check box slot (TreeCheckBoxes), the icon slot (TreeImages with items) and the
      tree view's icon gap after them; none while the grid is grouped }
    function  TreeAdornWidth(ARow: Integer): Integer; override;
    procedure DrawTreeAdornments(P: TTyPainter; ARow, ADisplayPos: Integer; AInk: TTyColor;
      const AFrame: TTyStyleSet); override;
    { #357: TreeImages freed or taken off its owner }
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure HandleAttrChanging(const AKey: string);
    function  SnapshotAttr(const AKey: string): TTyGridAttrSnapshot;
    procedure RestoreAttr(const AKey: string; const ASnap: TTyGridAttrSnapshot);
    { 行高的记录点。行高是**行**的属性,不经过 Cells[],所以 SetCells 那个
      收口点够不着它 —— 拖完行 Ctrl+Z 只回来文字就是这么来的。 }
    procedure SetRowHeights(ARow, AValue: Integer); override;
    procedure PushUndoStep(const AStep: TTyGridUndoStep);
    { 把一条记录逆着放回去,并返回它的"反记录"(供重做用)。 }
    function  ApplyUndoStep(const AStep: TTyGridUndoStep): TTyGridUndoStep;
    { test seam: how many entries the step on top of the undo stack holds (0 = none) }
    function  UndoTopStepSize: Integer;
    procedure SetShowFilterButtons(AValue: Boolean);
    function ShowsFilterButton(ACol: Integer): Boolean; override;
    function HasMergedCells: Boolean; override;
    function SameMergedCell(ACol1, ARow1, ACol2, ARow2: Integer): Boolean; override;
    function ColumnFilterActive(ACol: Integer): Boolean; override;
    function SortRankOf(ACol: Integer): Integer; override;
    function SortColumnCountOf: Integer; override;
    procedure InvalidateGridOrder; override;
    { 合并区:基准格的矩形跨满整个区,被它覆盖的格没有自己的矩形。 }
    function CellRect(ACol, ARow: Integer): TRect; override;
    procedure MapToBaseCell(var ACol, ARow: Integer); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { --- 行列增删 ---
      按**数据行**下标操作;内容随之整体搬移(稀疏存储只搬写过的格)。 }
    { 插入 / 删除某一行的否决闸(T8)。复数版的 InsertRows / DeleteRows
      也走它们 —— 逐行问,任何一行被否决就整批不做。 }
    function  CanInsertRow(ARow: Integer): Boolean; virtual;
    function  CanDeleteRow(ARow: Integer): Boolean; virtual;
    procedure InsertRow(ARow: Integer);
    procedure DeleteRow(ARow: Integer);
    procedure InsertColumn(ACol: Integer);
    procedure DeleteColumn(ACol: Integer);
    { 复数版。一次搬完再重排一次显示序,比循环调单数版快得多
      —— 后者每插一行都要重建一遍 FOrder。 }
    { 批量期间挂起显示序重建 —— 否则每插一行都要重建一遍 FOrder。
      成对使用,可嵌套。 }
    procedure BeginUpdateOrder;
    procedure EndUpdateOrder;
    procedure InsertRows(ARow, ACount: Integer);
    procedure RemoveRows(ARow, ACount: Integer);
    procedure InsertCols(ACol, ACount: Integer);
    procedure RemoveCols(ACol, ACount: Integer);
    { 按**数据行**搬动。显示序会在下一次重建时自然跟上。 }
    procedure MoveRow(AFrom, ATo: Integer);
    procedure SwapRows(ARow1, ARow2: Integer);
    procedure MoveColumn(AFrom, ATo: Integer);
    { 剪切 = 复制 + 清空(只读格不清)。键盘手势 Ctrl+X(KeyDown 里与 C/V 一排)。 }
    procedure CutToClipboard;

    { 把某列宽度自动适配到内容(取表头与**已写入**单元格里最宽的那个)。
      只量已写过的格,所以百万行空表也不会扫全表。 }
    procedure AutoFitColumn(ACol: Integer);
    procedure AutoFitColumnWidth(ACol: Integer); override;
    { #463: every visible column fitted to its content, as AutoFitColumn fits one -- LCL's
      TCustomStringGrid.AutoSizeColumns. }
    procedure AutoSizeColumns;

    { 清空全部单元格内容(不动行列结构)。 }
    procedure ClearCells;
    { 只清一段行 / 一段列(T5)。此前只有整表的 ClearCells,
      想清一片只能宿主逐格写空串 —— 而那样撤销是一格一格退的。
      走 SetCells 收口点 → 自动可撤销;整批算**一条**记录。
      范围越界一律钳到表内,不抛异常(与列宽/跨度的钳制同一条纪律)。 }
    { --- 逐格能力与汇总重算:**必须在 public**,这些是给宿主用的。
      它们一度被插在 protected 段的 CellChecked 旁边,于是测试(走子类)
      全绿而宿主一行都调不到。TestNewApiIsReachableByHost 用裸
      TTyStringGrid 变量守着这条。 }
    function  CellChecked(ACol, ARow: Integer): Boolean;
    { 这一列的勾选词汇(见 TTyGridColumn.ValueChecked)。列没设时两个都是空串。
      **public** 是因为宿主接了 OnGetCellText 的虚拟表也要按同一套词汇写回去 ——
      让它去猜控件此刻用的是哪两个词,就是下一次数据被换掉的写法。 }
    procedure CheckWordsOf(ACol: Integer; out AChecked, AUnchecked: string);
    { 三态读值(T11)。语义**复用 TTyCheckBox** 的 TCheckBoxState,
      不在网格里另定义一套。 }
    function  CellCheckState(ACol, ARow: Integer): TCheckBoxState;
    procedure ToggleCellChecked(ACol, ARow: Integer);
    { 逐格批注(T13)。存进逐格属性存储 → 自动可撤销、自动跟着行置换走。 }
    function  GetCellComment(ACol, ARow: Integer): string;
    procedure SetCellComment(ACol, ARow: Integer; const AValue: string);
    property  CellComment[ACol, ARow: Integer]: string
      read GetCellComment write SetCellComment;
    { 逐格显示类型(T14)。同上,存属性存储。 }
    { 逐格字体样式(T20)。存储槽(HasFontStyle / FontStyle)早就在属性
      存储和撤销快照里了 —— 缺的只是公开属性和"在 CellAppearance 里读它"。 }
    function  GetCellFontStyles(ACol, ARow: Integer): TFontStyles;
    procedure SetCellFontStyles(ACol, ARow: Integer; AValue: TFontStyles);
    property  CellFontStyles[ACol, ARow: Integer]: TFontStyles
      read GetCellFontStyles write SetCellFontStyles;
    function  GetCellDisplay(ACol, ARow: Integer): TTyGridCellDisplay;
    procedure SetCellDisplay(ACol, ARow: Integer; AValue: TTyGridCellDisplay);
    property  CellDisplays[ACol, ARow: Integer]: TTyGridCellDisplay
      read GetCellDisplay write SetCellDisplay;
    { 宿主挂在某一格上的任意对象 —— LCL 的 TCustomStringGrid.Objects[ACol,ARow]
      (grids.pas:1795)。"这一行是哪一条记录"的标准落点。

      **网格不拥有它**:不释放、不复制、不流式化。设成 nil 即取下。

      它与这一格的其他属性住同一条稀疏记录里,所以物理排序(SortMode = gsmData)、
      插行、删行、换行、拖行**都会带着它一起搬** —— 宿主不必再维护一张按行下标
      记账的平行表并在每次结构变动后重新对齐,那张表正是这个属性要消灭的东西。

      **不进撤销栈**:撤销栈是值语义的,而这是别人的指针 —— 记进去就等于允许
      Ctrl+Z 交还一个宿主可能已经释放的地址。因此撤销既不把对象槽搬回原位,
      也绝不销毁它;结构性编辑撤销之后,槽位停在正向操作把它放下的地方,
      需要精确还原的宿主请照自己的数据重挂一遍。 }
    function  GetObjects(ACol, ARow: Integer): TObject;
    procedure SetObjects(ACol, ARow: Integer; AValue: TObject);
    property  Objects[ACol, ARow: Integer]: TObject
      read GetObjects write SetObjects;
    { 批注标记的矩形(格子右上角的小三角)。没有批注时是空矩形。 }
    function  CommentMarkRect(ACol, ARow: Integer): TRect;
    { 强制重算**某一列**的汇总。宿主改了外部数据源时需要一个明确的入口 ——
      InvalidateAggregates 是整表失效,拿来做这件事太钝。
      ACol < 0 = 整表(等价于 InvalidateAggregates)。 }
    procedure CalcFooter(ACol: Integer);

    { --- 清空:内容 vs 结构 ---
      These two pairs do OPPOSITE KINDS of thing and the naming has to say so.

      ClearRowContents / ClearColContents blank the cell CONTENT over a band; the rows
      and columns stay. They were called ClearRows / ClearCols, which are LCL's names
      for the structural DELETE (grids.pas:10285-10316, `function ClearRows: Boolean`).
      Same name, opposite kind: any host wrapper forwarding ClearRows silently changed
      meaning, and adding the LCL member as a zero-argument overload would have made
      "delete every row" and "blank two rows" differ only by argument count. So the band
      blanking was renamed instead -- ClearRows can no longer be reached by accident. }
    procedure ClearRowContents(AFrom, ACount: Integer);
    procedure ClearColContents(AFrom, ACount: Integer);

    { Structural clear, LCL semantics: drop every row / every column and answer whether
      anything actually changed (False = it was already empty), as LCL does.

      Content goes with the structure. Our cell store is sparse and keyed by (col,row),
      so leaving the strings behind would resurrect the old contents the moment RowCount
      grew again -- LCL has no such hazard because its rows OWN their cells. }
    function  ClearRows: Boolean;
    function  ClearCols: Boolean;
    { 整表清空:行、列、内容一起没。LCL grids.pas:1342,body at :10302 = ClearRows +
      ClearCols,这里逐字照做。

      别与 ClearCells 混:那个只清内容、行列结构原封不动。把 LCL 的 Clear 映射到
      ClearCells 是最自然的误译,而它会把列留在原地 —— 于是"清空后重新装载"的表
      每装载一次就多一批旧列。 }
    procedure Clear;
    { 写过的单元格个数 —— 稀疏性的可观测证据。 }
    function StoredCellCount: Integer;
    { 逐格属性记录的条数 —— 上一条在属性侧的对偶。合并、底色、批注、
      对象槽…… 每一格顶多占一条,而"设了又清"必须把条目还回来。 }
    function StoredCellAttrCount: Integer;

    { 开始编辑当前(或指定)单元格。只读、或该格编辑器为 gekNone 时不开。 }
    function BeginEdit: Boolean; overload;
    function BeginEdit(ACol, ARow: Integer): Boolean; overload;
    { 结束编辑。ACommit=True 写回存储(经 OnCellEdited 可否决)。 }
    procedure EndEdit(ACommit: Boolean);
    { 可被否决的结束编辑:先问 OnValidateCell,不过就返回 False 并**什么都不动**
      (编辑器留着、光标不动、不抢焦点);过了才真的 EndEdit。ACommit=False(放弃)
      从不被否决。用户驱动的关闭走这里;结构性关闭仍走 EndEdit,那条路挡不住。 }
    function TryEndEdit(ACommit: Boolean): Boolean;
    { 某个单元格是否在当前矩形选区内(锚点 ↔ 光标)。
      纵向按**显示序**判定 —— 选区是屏幕上的一块矩形,不是数据行号的区间;
      排序后行的相对位置变了,选区自然跟着屏幕走。 }
    function IsCellSelected(ACol, ARow: Integer): Boolean;
    { 把选区锚点钉在当前光标处(单击时调用),之后 Shift+点/Shift+方向键即可拉出区域。 }
    procedure AnchorSelection;
    { 把光标移到 (ACol,ARow),越界自动钳制;OnSelectCell 可否决。
      **public**:用代码定位光标(跳转到某条记录)是最常见的宿主动作之一。 }
    procedure MoveCursor(ACol, ARow: Integer); virtual;
    { 按内容(含换行)把一行/所有行的高度调到刚好放得下。 }
    procedure AutoFitRow(ARow: Integer);
    procedure AutoFitRows;

    { --- 选择 API(从前一个 public 的都没有) --- }
    procedure SelectAll;
    { 数据行坐标;越界自动钳制。 }
    procedure SelectRange(ACol1, ARow1, ACol2, ARow2: Integer);
    procedure SelectRows(ARow1, ARow2: Integer);
    { --- 行的显式隐藏 ---
      与"用过滤间接隐藏"不是一回事:过滤是条件,隐藏是**事实**;
      ClearFilters 会把过滤抹掉,却不该把用户手工隐藏的行放出来。 }
    procedure HideRow(ARow: Integer);
    procedure UnHideRow(ARow: Integer);
    function  IsHiddenRow(ARow: Integer): Boolean;
    function  NumHiddenRows: Integer;
    procedure UnHideAllRows;
    procedure ClearSelection;
    { LCL 拼的是复数(grids.pas:1343 `procedure ClearSelections`)。同义,
      单数那个是本库的原名并保留 —— 一个字母的差别不值得让老代码全改一遍,
      但也不值得让移植过来的代码编不过。 }
    procedure ClearSelections;
    { 活动选区(数据行坐标)。离散多选时只代表最后那一块。

      READ/WRITE, like LCL's TCustomGrid.Selection (grids.pas:1292). It used to be a
      read-only `function Selection: TRect`, with SelectRange/SelectRows as the only way
      in -- so the most ordinary thing a host does with a selection, save it and put it
      back later, was a rewrite rather than an assignment. Reading is unchanged
      (`R := Grid.Selection` still compiles), so this only adds the missing half.

      Writing takes DATA-ROW coordinates, symmetric with what reading gives back;
      out-of-range values are clamped and a reversed rect is normalised, so
      `Grid.Selection := Grid.Selection` is a no-op. An all-negative rect cancels the
      selection (LCL's SetSelection -> CancelSelection) -- which matters because that is
      exactly the shape an empty selection reads back as. }
    property  Selection: TRect read GetSelection write SetSelection;
    { --- 离散多选的枚举 ---
      对标 LCL 的 SelectedRange[] / SelectedRangeCount / HasMultiSelection
      (grids.pas:1377/:1378/:1356)。

      Ctrl+点可以选出好几块,这一直是成立的 —— 但对外唯一的读口子是 Selection,
      而它只给**最后**那一块。于是宿主遍历"选区"时,前面几块被静默丢掉:
      用户明明选了三片、复制出来只有一片,而控件不觉得有什么不对。

      索引 0 恒为**活动**矩形(锚点<->光标的那一块),之后才是已固化的那些,
      顺序与用户 Ctrl+点的先后一致。坐标与 Selection 一样是**数据行**。
      Count 至少为 1:网格总有一个当前格,"一块都没有"不是它的状态。 }
    property  SelectedRange[AIndex: Integer]: TRect read GetSelectedRange;
    property  SelectedRangeCount: Integer read GetSelectedRangeCount;
    function  HasMultiSelection: Boolean;
    { 选中的单元格总数(0 表示只有光标那一格)。 }
    function SelectedCellCount: Integer;
    { 选区聚合 —— 状态栏那句"已选 12 项,合计 3400"。
      只统计**数值可解析**的格,非数值格直接跳过(与列聚合同一条规则)。 }
    function SelectionSum: Double;
    function SelectionAvg: Double;
    function SelectionMin: Double;
    function SelectionMax: Double;

    { 给**整个选区**设底色 / 文字色。传 0(TyColorNone)= 清除。返回改了几格。

      为什么要有这一对而不是让宿主自己写循环:遍历选区这件事有讲究 ——
      要走显示序、要跳过分组行、寻址要用数据行(排序筛选之后颜色才跟着数据走)。
      只读那半边早就收口在 `ForEachSelectedNumber` 了(四个聚合入口共用,
      注释写着"免得四份几乎一样的遍历各自跑偏"),写这半边却一直空着,
      于是每个宿主各写一遍 —— 而**没有人会记得包事务**,结果就是
      涂了一片、撤销时一格一格退。这一对内部走 BeginUpdate,一次涂色一次撤销。 }
    function SetSelectionColor(AColor: TTyColor): Integer;
    function SetSelectionTextColor(AColor: TTyColor): Integer;
  private
    procedure ForEachSelectedNumber(out ACount: Integer;
      out ASum, AMin, AMax: Double);
    { 写侧的选区遍历骨架。ATextColor = False 时设底色,True 时设文字色。 }
    function  ApplySelectionColor(AColor: TTyColor; ATextColor: Boolean): Integer;
  public

    { 该列出现过的**去重值**(按显示序的原始数据,不受本列自身过滤影响)——
      列头筛选下拉就是拿它当候选。 }
    procedure DistinctColumnValues(ACol: Integer; AItems: TStrings);
    { 打开某列的列头筛选下拉。 }
    procedure ShowColumnFilterDropDown(ACol: Integer);

    { 给某列设"包含"过滤(不区分大小写)。传空串即清掉该列的过滤。 }
    { --- 树形单元格 ---
      折叠/展开某一行(它必须是有孩子的那种)。折叠 = 它的子孙从显示序里消失。 }
    procedure ToggleNode(ARow: Integer);
    function  NodeCollapsed(ARow: Integer): Boolean;
    function  NodeCollapsedOf(ARow: Integer): Boolean; override;
    procedure ExpandAllNodes;
    procedure CollapseAllNodes;
    { #279. Expand / collapse one node; ARecursive does the same to every node under it.
      ExpandNodesToLevel: nodes of a level below ALevel end expanded, the rest collapsed
      (0 collapses all). Every node whose state really changes -- whichever of these, the
      toggle, the click, ExpandAllNodes or CollapseAllNodes changed it -- is asked first
      (OnNodeExpanding / OnNodeCollapsing; a refused node keeps its state, the others go on)
      and told after (OnNodeExpanded / OnNodeCollapsed), once the order has been rebuilt for
      the whole call. A host may add a node's rows inside OnNodeExpanding, below the node:
      the tree is read again and the node stays the one that expands. }
    procedure ExpandNode(ARow: Integer; ARecursive: Boolean = False);
    procedure CollapseNode(ARow: Integer; ARecursive: Boolean = False);
    procedure ExpandNodesToLevel(ALevel: Integer);
    { #357. A node's check state, as TTyTreeView's Checked / CheckState with its tri-state
      tracking: a node with rows under it follows its children -- checked when all are, unchecked
      when none is, cbGrayed (mixed) otherwise -- and writing cbChecked or cbUnchecked to it
      writes that to every descendant. A node with none holds what it is given, cbGrayed too.
      NodeChecked is True only for cbChecked. A write from code fires no event (as the tree
      view's); the states are kept whether TreeCheckBoxes shows them or not, and while the
      grid is grouped. They move with their rows: inserted, deleted, moved, sorted, undone. }
    property  NodeChecked[ARow: Integer]: Boolean read GetNodeChecked write SetNodeChecked;
    property  NodeCheckState[ARow: Integer]: TCheckBoxState
      read GetNodeCheckState write SetNodeCheckState;
    { #357. Row ARow's check box slot in its tree cell, in screen coordinates and cut to the
      part of the cell in view, as TreeToggleRect is: what a click toggles. Empty without
      TreeCheckBoxes, without a tree in force, or out of view. }
    function  TreeCheckRect(ARow: Integer): TRect;
    { #357. The item of TreeImages drawn for row ARow (OnGetNodeImage resolved through the
      list), -1 for none. }
    function  NodeImageIndex(ARow: Integer): Integer;
    { #358. Node ARow's subtotal of column ACol: the column's aggregate over the node's
      descendants that the footer band counts (filtered out or hidden ones are not), collapsed
      or not -- what TreeSubtotals draws. 0 / '' for a row with no rows under it, or none the
      band counts (all filtered out or hidden: such a parent draws its own value), or a column
      without an aggregate. The text is the subtotal's as drawn: AggregateFormat (or the
      prefix), OnAggregate's text for gagCustom, then OnGetGroupFooterText. }
    function  NodeSubtotalValue(ARow, ACol: Integer): Double;
    function  NodeSubtotalText(ARow, ACol: Integer): string;

    { --- 内嵌筛选行 ---
      在筛选行里打的**表达式**(`>100`、`a..b`、`x;y`……见 TyGridParseFilterExpr)。
      设进去就立刻按它筛;传空串清掉这一列。
      与 SetColumnFilter 的区别:那个吃的是已经定好比较方式的单条条件,
      这个吃的是用户打的一串,自己解析。 }
    { 在某列的筛选位里开编辑器(点筛选行就走它)。 }
    { 这一行是不是被某个**祖先**折叠了(它自己折没折不影响它显不显示)。 }
    function  RowCollapsedByTree(ARow: Integer): Boolean;
    procedure BeginFilterEdit(ACol: Integer);
    { 收掉筛选行编辑器;AApply=True 时把当前输入立刻生效。 }
    procedure EndFilterEdit(AApply: Boolean);
    procedure SetFilterText(ACol: Integer; const AExpr: string);
    { 那一列筛选行里显示的原文(用户打的那一串,不是编码后的条件)。 }
    function  FilterText(ACol: Integer): string;
    function  FilterRowText(ACol: Integer): string; override;
    procedure SetColumnFilter(ACol: Integer; const AText: string);
    { 带比较方式的过滤。SetColumnFilter 等价于 gfoContains。 }
    procedure SetColumnFilterEx(ACol: Integer; AOp: TTyGridFilterOp;
      const AText: string);
    function  ColumnFilterOp(ACol: Integer): TTyGridFilterOp;
    { 这一列现在有没有在过滤(漏斗要不要点亮)。 }
    function  ColumnIsFiltered(ACol: Integer): Boolean;
    { 过滤之后还剩多少行。 }
    function  FilteredRowCount: Integer;
    function  ColumnFilter(ACol: Integer): string;
    { 按**值集合**过滤某列(列头下拉勾选用)。AValues=nil 或空即清掉。
      与文本包含过滤是 AND 关系。 }
    procedure SetColumnValueFilter(ACol: Integer; AValues: TStrings);
    { 候选值 + 每个值的行数(计数放在 AItems.Objects 里)。 }
    procedure DistinctColumnValueCounts(ACol: Integer; AItems: TStrings);
    procedure ColumnValueFilter(ACol: Integer; AOut: TStrings);
    procedure ClearFilters;
    { There used to be a `VisibleRowCount` here returning DisplayRowCount -- a third
      spelling of a metric that already had two (DisplayRowCount, FilteredRowCount)
      while squatting on LCL's name for a viewport metric. It is gone; the name now
      means what LCL means by it, on TTyCustomGrid. }

    { --- 分组 ---
      按某列分组:显示序里插入**合成的分组行**(它不对应任何数据行)。
      FOrder 里 >=0 是数据行,<0 是分组行(编码为 -(组号+1))。 }
    procedure GroupByColumn(ACol: Integer);
    procedure UngroupRows;
    { 第一级分组列(没分组时 -1)。多级请用 GroupByColumns / GroupColumns。 }
    property  GroupColumn: Integer read GetGroupCol;
    { 全部分组列,从外到内。 }
    function  GroupColumns: TTyIntArray;
    { 按多列分组(从外到内)。传空数组等于取消分组。
      #343: a shortcut that writes the columns' GroupIndex (0, 1, ... on ACols, -1 on every
      other column), which is where the grouping lives and is saved; GroupDirection is left
      alone. It always forgets the collapsed groups, as it always did. }
    procedure GroupByColumns(const ACols: array of Integer);
    { 该显示位置是不是分组行;是则给出组号。 }
    function  IsGroupRow(APos: Integer; out AGroupIndex: Integer): Boolean;
    { #274: what display position APos holds, and for a heading or footer row, whose group
      it is (-1 for a data row or a position out of range, which answers grkData). }
    function  RowKindAt(APos: Integer; out AGroupIndex: Integer): TTyGridRowKind;
    { Is APos a group's footer row? Then AGroupIndex is that group. }
    function  IsGroupFooterRow(APos: Integer; out AGroupIndex: Integer): Boolean;
    { #277: what the group's heading row writes -- GroupRowFormat with the key (an empty one
      named rsGridGroupBlank), the row count, the grouped column's caption and the
      subtotals, then OnGetGroupText; #273: then, in brackets, the subtotals of the columns
      the caption lies over at the grid's current scroll position and widths. }
    function  GroupCaption(AGroupIndex: Integer): string;
    function  GroupInfo(AIndex: Integer): TTyGridGroupInfo;
    function  GroupCount: Integer;
    procedure ToggleGroup(AIndex: Integer);
    { #279: expand / collapse one group (nothing when it already is, or out of range). }
    procedure ExpandGroup(AIndex: Integer);
    procedure CollapseGroup(AIndex: Integer);
    { #279: the groups of a level below ALevel end expanded, the others collapsed;
      0 collapses all. }
    procedure ExpandGroupsToLevel(ALevel: Integer);

    { --- 汇总 ---
      聚合只统计**通过过滤的行**,所以筛完总计会跟着变(这才是用户要的)。 }
    procedure SetColumnAggregate(ACol: Integer; AKind: TTyGridAggregate);
    function  ColumnAggregate(ACol: Integer): TTyGridAggregate;
    { 某列的聚合结果。gagCount 返回通过筛选的数据行数(折叠的组和节点里的行也算,#288);
      其余按数值统计,非数值格跳过。 }
    function  AggregateValue(ACol: Integer): Double;
    { 某一组内、某一列的小计(按组的成员数据行算,折叠着也算得出来)。 }
    function  GroupAggregateValue(AGroupIndex, ACol: Integer): Double;
    { 分组行上该列显示的小计文字(与页脚同一套前缀与格式)。 }
    function  GroupFooterText(AGroupIndex, ACol: Integer): string;
    { 汇总带上该列显示的文字(已格式化;OnGetFooterText 可覆盖)。 }
    function  FooterText(ACol: Integer): string;

    { --- 逐格持久外观 ---
      与钩子的区别:钩子是"每次画都问一遍"的规则,这里是**落盘**的事实 ——
      用户手工把某几格涂黄,关掉再打开还得是黄的。设成 clNone 即清除。 }
    property CellColors[ACol, ARow: Integer]: TTyColor
      read GetCellColor write SetCellColor;
    property CellTextColors[ACol, ARow: Integer]: TTyColor
      read GetCellTextColor write SetCellTextColor;
    { 整行底色 —— 内部就是把该行每一格都设一遍(行数远少于格数,不心疼)。 }
    procedure SetRowColor(ARow: Integer; AColor: TTyColor);
    { 逐格只读。比"整列只读"更细,用于"已审核的这几行不可改"。 }
    property CellReadOnly[ACol, ARow: Integer]: Boolean
      read GetCellReadOnly write SetCellReadOnly;

    { --- 单元格合并 ---
      只记基准格的跨度;被覆盖的格没有自己的矩形,命中时归到基准格。 }
    { 把**当前选区**合并成一块。返回 False = 没合(选区不足一块,
      或者它在数据行上不连续 —— 见实现里的说明)。

      宿主**不要**自己算跨度:选区矩形活在显示序空间,而 Selection 对外给的是
      数据行坐标,两个数据行下标之差在任何空间里都不是"几行"。
      这个陷阱已经真实咬过一次(排过序的表上合并,吞掉几十行)。 }
    function  MergeSelection: Boolean;
    { 填充柄的矩形(客户区坐标)。没有可填充的选区时返回空矩形。
      **命中与绘制同源** —— 绘制也用它,所以点得到的就是看得见的那一块。 }
    function  FillHandleRect: TRect;
    { 把当前选区的内容填充到 (ACol, ARow) 为止。
      语义:源区单格 = 复制;源区构成等差数列 = 外推;其余 = 按源区循环重复。 }
    procedure FillFromSelectionTo(ACol, ARow: Integer);
    { --- 版式持久化 ---
      把"用户把表调成什么样"存成一个字符串:列宽、列序、可见性、排序键、冻结数。
      存到哪由宿主决定(注册表 / ini / 数据库都行)—— 控件不该替宿主选存储介质。

      **不包含行高**:行高可以有 RowCount 那么多条,把一百万行的表存成一个字符串
      不是"版式",那是数据。行高更贴近数据而不是版式,宿主要存自己存。

      读回来是**全有或全无**:版本认不出、或串坏了,直接返回 False 且**一点不改**
      现状 —— 半套版式(列宽还原了、列序没还原)比完全不还原更难排查。 }
    function  SaveLayoutToString: string;
    function  LoadLayoutFromString(const AText: string): Boolean;

    { --- 撤销 / 重做 ---
      一次批量操作(粘贴、填充、删行)算**一条**,因为它们都在 BeginUpdate 里跑。 }
    procedure Undo;
    procedure Redo;
    function  CanUndo: Boolean;
    function  CanRedo: Boolean;
    procedure ClearUndo;
    { 栈里现有多少条(给宿主的状态栏/按钮可用性用)。 }
    function  UndoCount: Integer;
    { 当前正在用的编辑器控件(没在编辑时为 nil)。 }
    function  EditorControl: TControl;
    { 测试缝。当前打开的这个编辑器有没有接键盘处理 —— 也就是 Esc 能不能放弃这次编辑。
      这个缺口从外面看不见:OnKeyDown 在 TWinControl 上是 protected,测试问不到控件本身,
      所以九个编辑器里有七个压根没有放弃路径这件事一直没人发现。宿主自带的 EditLink
      编辑器不算在内 —— 那是宿主自己的键盘。 }
    function  EditorCanCancelForTest: Boolean;
    procedure MergeCells(ACol, ARow, AColSpan, ARowSpan: Integer);
    procedure UnmergeCells(ACol, ARow: Integer);
    procedure ClearMerges;
    { (ACol,ARow) 是不是某个合并区的**基准格**(左上角)。 }
    function  IsBaseCell(ACol, ARow: Integer): Boolean;
    { 取 (ACol,ARow) 所属合并区的基准格;不在任何合并区里就是它自己。 }
    procedure BaseCellOf(ACol, ARow: Integer; out ABaseCol, ABaseRow: Integer);
    function  CellSpan(ACol, ARow: Integer; out AColSpan, ARowSpan: Integer): Boolean;

    { --- 查找 / 替换 ---
      按**显示序**从当前光标之后环绕查找 —— 用户找的是他看到的顺序,不是数据行号。 }
    function  FindCell(const AText: string; ACaseSensitive, AWholeCell: Boolean;
      out ACol, ARow: Integer): Boolean;
    { 找到就把光标移过去并滚进视野。 }
    function  FindNext(const AText: string; ACaseSensitive, AWholeCell: Boolean): Boolean;
    { 替换;AAll=True 替换全部,返回替换个数。只读格跳过。 }
    function  ReplaceCells(const AFind, AReplace: string;
      ACaseSensitive, AWholeCell, AAll: Boolean): Integer;

    { --- 剪贴板 / CSV ---
      导出走**显示序**(所见即所得:过滤掉的行不出现,排序后的次序被保留);
      而寻址仍是数据行 —— 两者由行序间接层桥接。 }
    { 当前选区导出为制表符分隔文本(Excel 剪贴板即这种格式,可直接粘进去)。 }
    function  SelectionAsText: string;
    procedure CopySelectionToClipboard;
    { 从制表符/换行分隔的文本粘贴到以当前光标为左上角的区域。 }
    procedure PasteFromText(const AText: string);
    procedure PasteFromClipboard;
    { CSV。ADelimiter 默认逗号;含分隔符/引号/换行的字段自动加引号。 }
    { CSV 导出。范围参数(T2)缺省 = 全表 —— 加参数不能改变既有调用的行为。
      越界一律钳到表内。范围走**显示序**,与不带范围时一致。

      AWriteTitles is LCL's WriteTitles (SaveToCSVStream, grids.pas:1815): the column
      captions were an unconditional line 0 here, so a headerless CSV -- an appendable
      log, a chunk of a larger file -- simply could not be produced. Defaults to True,
      which is both the old behaviour and LCL's default.

      AVisibleColumnsOnly is LCL's VisibleColumnsOnly (SaveToCSVStream, grids.pas:1815):
      the exporter walked every column index in range with no coVisible test, so a grid
      whose user hid two columns still dumped their contents -- a surprise at best and,
      for a column hidden BECAUSE it holds something private, a leak. Defaults to False,
      which is both the old behaviour and LCL's default. }
    function  SaveToCSVText(ADelimiter: Char = ',';
      AFromRow: Integer = -1; ARowCount: Integer = -1;
      AFromCol: Integer = -1; AColCount: Integer = -1;
      AWriteTitles: Boolean = True;
      AVisibleColumnsOnly: Boolean = False): string;
    { 导出 HTML 表格(含表头)。与 CSV 一致走显示序:所见即所得。 }
    function  SaveToHTMLText: string;
    procedure SaveToHTMLFile(const AFileName: string);
    { JSON 导出(T4)。每行一个对象,键取列标题;标题为空时退回 `colN`。
      **只做导出不做导入**:导入要面对任意 JSON 结构(嵌套、类型、数组),
      那是文件格式库的范畴 —— 与当初 SKIP 掉 XLS 是同一条理由。
      宿主要导入自己解析成二维文本再喂给 LoadFromCSVText。 }
    function  SaveToJSONText: string;
    { CSV 导入。默认是**替换式**(先清空)—— 那是既有行为,不能改。
      AAppend=True 时接在现有数据后面;AMaxRows 限制读多少条(-1 = 不限);
      AIgnoreRows 跳过表头之后的前几条(说明行)。

      AUseTitles is LCL's UseTitles (LoadFromCSVStream, grids.pas:1811): line 0 was
      always eaten as column captions, so a headerless file silently lost its first
      RECORD. Off, every line is data and the captions are left alone.

      ASkipEmptyLines is LCL's SkipEmptyLines (LoadFromCSVStream, grids.pas:1811):
      blank separator lines used to import as phantom empty ROWS. Defaults to False
      rather than LCL's True -- keeping every line is what this method has always done,
      and a blank line is a legitimate record in some tables. }
    procedure LoadFromCSVText(const AText: string; ADelimiter: Char = ',';
      AAppend: Boolean = False; AMaxRows: Integer = -1;
      AIgnoreRows: Integer = 0; AUseTitles: Boolean = True;
      ASkipEmptyLines: Boolean = False);
    procedure SaveToCSVFile(const AFileName: string; ADelimiter: Char = ',';
      AWriteTitles: Boolean = True; AVisibleColumnsOnly: Boolean = False);
    procedure LoadFromCSVFile(const AFileName: string; ADelimiter: Char = ',';
      AUseTitles: Boolean = True; ASkipEmptyLines: Boolean = False);

    { CSV 的流式读写。内部走的就是上面那套 CSV 文本 —— 只多一层流封装,
      **刻意不新造第二套序列化**:两套转义规则迟早走样,而含逗号/换行/引号
      的字段正是最容易走样的地方。
      编码固定 UTF-8 无 BOM,显式声明,别让宿主猜。

      These carry LCL's names for exactly this operation (grids.pas:1811/1815). They
      used to be called SaveToStream / LoadFromStream, which in LCL mean something
      else entirely -- and because ADelimiter had a DEFAULT, a ported one-argument
      `Grid.SaveToStream(ms)` compiled and quietly produced bare CSV: no column widths,
      no visibility, no frozen counts, no cursor, no selection. A signature that
      accepts a ported call and does something else is worse than one that will not
      compile, so the CSV pair moved to the name that describes it and SaveToStream /
      LoadFromStream below became the full-state pair LCL says they are. }
    procedure SaveToCSVStream(AStream: TStream; ADelimiter: Char = ',';
      AWriteTitles: Boolean = True; AVisibleColumnsOnly: Boolean = False);
    procedure LoadFromCSVStream(AStream: TStream; ADelimiter: Char = ',';
      AUseTitles: Boolean = True; ASkipEmptyLines: Boolean = False);

    { 全状态流式读写 —— 与 LCL TCustomGrid.SaveToStream / LoadFromStream 同义
      (grids.pas:1365/1372):存的是**整张表**,而不只是文字。

      Carried: structure (row count, columns with widths / visibility / order, frozen
      counts), content (every cell), and position (cursor, scroll offset, selection).
      NOT carried: per-cell colours, comments, read-only flags and merges -- LCL puts
      those behind soAttributes, which is not in the default SaveOptions either.

      Format is a small versioned text container: a few `key=value` header lines, a
      line reading `csv`, then the content. LCL uses XMLConfig; the files are not
      interchangeable across the two libraries in any case, so this reuses the CSV
      escaper already in the unit rather than growing a second set of quoting rules
      for the fields (comma / quote / newline) that are hardest to get right.

      A stream that is not in this format RAISES rather than falling back to CSV:
      guessing would put us straight back to "one call, two formats, no way to know
      which one you got". An EMPTY stream raises too -- it is not a saved grid, it is
      a caller who lost one. (LoadFromCSVStream keeps the old "empty stream = empty
      table" reading, where it is a sensible answer.) }
    procedure SaveToStream(AStream: TStream);
    procedure LoadFromStream(AStream: TStream);
    { 同一份东西写进/读出一个文件。对标 LCL 的 SaveToFile / LoadFromFile
      (grids.pas:1371/:1364,同样是 SaveToStream/LoadFromStream 的薄封装)。
      参数带 const —— LCL 那边是传值的 `FileName: string`,而按值传字符串在这里
      没有任何理由。格式与 SaveToStream 完全相同,不是 XMLConfig(见上)。 }
    procedure SaveToFile(const AFileName: string);
    procedure LoadFromFile(const AFileName: string);

    { 按某列排序。ACol < 0 表示取消排序、回到原始数据顺序。 }
    procedure SortByColumn(ACol: Integer; ADirection: TTySortDirection);
    { 点列头的默认行为:同列则反向,换列则升序;再点第三次取消排序。 }
    procedure ToggleSortColumn(ACol: Integer);
    property SortColumn: Integer read FSortCol;
    { 追加一个次级排序列(Shift+点列头就是它);已在键里就翻转它的方向。 }
    procedure AddSortColumn(ACol: Integer; ADirection: TTySortDirection);
    procedure ClearSortColumns;
    function  SortColumnCount: Integer;
    function  SortColumnAt(AIndex: Integer): TTyGridSortKey;
    { 某一列当前的排序方向;不是排序键时答升序。 }
    function  SortDirectionOf(ACol: Integer): TTySortDirection;
    { 分组行显示成什么。默认走 GroupRowFormat(初值取自 resourcestring,可翻译);
      派生类可以整个改写。 }
    function  GroupRowText(const AKey: string; ACount: Integer): string; virtual;
    { 分组全展开 / 全折叠。 }
    { 导航时跳过不可编辑的格。默认关 —— 打开后方向键/Tab 会掠过只读列,
      录入长表时手指不用一直"撞墙"。 }
    property SkipReadOnlyCells: Boolean read FSkipReadOnly write FSkipReadOnly
      default False;
    function  NextEditableCol(AFrom, AStep, ARow: Integer): Integer;
    procedure ExpandAllGroups;
    procedure CollapseAllGroups;
    property SortDirection: TTySortDirection read FSortDir;

    property Editing: Boolean read FEditing;
    { **内建文本编辑器**这一个具体控件。注意它与 LCL 的 Editor 同名而窄得多:
      LCL 的 TCustomGrid.Editor (grids.pas:1243) 是可读可写的 TWinControl,指的是
      "此刻在用的编辑器";这个恒指那一个 TTyEdit,哪怕当前编辑的是下拉列表格。
      要"此刻在用的那一个"请用 InplaceEditor / EditorControl。 }
    property Editor: TTyEdit read FEditor;
    { 此刻真正在用的编辑器,没在编辑时 nil —— LCL 的 InplaceEditor
      (grids.pas:1276)就是这个意思,只读。
      与 EditorControl 同一个答案,类型是 TWinControl 而非 TControl:LCL 那边的
      类型是 TWinControl,而编辑器一定是窗口化控件,收窄不会丢东西。 }
    function  InplaceEditor: TWinControl;
    { 开/关编辑器的**一个布尔**,对标 LCL 的 EditorMode(grids.pas:1245)。
      读 = Editing;写 True = BeginEdit,写 False = EndEdit(True)(提交)。
      工具栏按钮 / Action 要绑的正是这么一个可写属性 —— 从前只有一读一双方法。 }
    property  EditorMode: Boolean read GetEditorMode write SetEditorMode;
    { #462: does goAlwaysShowEditor keep an editor open here now? The option is on, the grid
      is editable (not ReadOnly), enabled and not in the designer, and has cells. Whether a
      given cell gets one is still the cell's (CanEditCell, its editor kind). LCL's name
      (grids.pas, TCustomGrid.EditorAlwaysShown). }
    function  EditorAlwaysShown: Boolean;
    { 光标所在那一列的列对象(没有列时 nil)。LCL grids.pas:1291。
      从前得写 TTyGridColumn(Grid.Header.Columns.Items[Grid.Col]),而干这件事的
      现成助手 GridColumn 在 protected 段里,宿主够不着。 }
    property  SelectedColumn: TTyGridColumn read GetSelectedColumn;
    property PickEditor: TTyComboBox read FPickEditor;
    { A write outside the grid -- a column past Header.Columns, a row past RowCount -- raises
      EListError, as LCL raises (#140). }
    property Cells[ACol, ARow: Integer]: string read GetCells write SetCells;
    { 一整列 / 一整行,当成 TStrings 交出去 —— LCL 的 Cols[]/Rows[]
      (grids.pas:1794/1798)。`Memo.Lines := Grid.Cols[2]` 与
      `Grid.Rows[3] := MyList` 这两条几乎每个移植程序都有的写法就靠它们。

      交出来的是**活视图**,不是副本:读写都直接落到格子上,长度跟着网格走。
      对象也通过它可达(视图的 Objects[i] 就是那一格的 Objects[])。

      **赋值不改网格的结构**,逐字照 LCL(grids.pas:10882):只覆盖
      min(源长度, 视图长度) 项 —— 源短了,尾巴上那几格**原样留着**(不清空);
      源长了,多出来的项丢掉(不加行、不加列)。要"整行换掉"请先
      `Rows[r].Clear` 再赋值。整次赋值算**一条**撤销记录。

      视图对象归网格所有,按下标缓存 —— 同一个下标每次交出同一个对象,
      随网格一起释放。代价是"碰过多少个不同下标就留下多少个空壳视图",
      所以**别拿它遍历百万行的表**:那条路是 CSV / 剪贴板。
      缓存按下标而不是按列对象记账(与 LCL 同),删列/移列之后旧视图指的是
      那个**位置**,不是原来那一列。 }
    function  GetCols(AIndex: Integer): TStrings;
    procedure SetCols(AIndex: Integer; AValue: TStrings);
    function  GetRows(AIndex: Integer): TStrings;
    procedure SetRows(AIndex: Integer; AValue: TStrings);
    property Cols[AIndex: Integer]: TStrings read GetCols write SetCols;
    property Rows[AIndex: Integer]: TStrings read GetRows write SetRows;
    { 自建表 / 上一次装载或清零以来,有没有格子被改过。对标 LCL 的
      TCustomStringGrid.Modified(grids.pas:1797,在 TStringGrid 上 published)。

      收口在 SetCells 与结构性增删行,所以粘贴、填充柄、撤销/重做、勾选框、CSV
      装载——凡是改数据的路径——都算数,宿主不必逐个功能去接事件记账。
      **不是** CanUndo:撤销栈会被 ClearUndo 清、UndoLimit=0 时压根不记,而且撤到
      底也不代表"回到存盘时的样子"。宿主存过盘之后自己写 False 复位。
      LoadFromStream / LoadFromCSVText 装载完置 False:刚读进来的表不叫"改过"。 }
    property  Modified: Boolean read GetModified write SetModified;
    { 只熄掉表头的排序指示器,**一行都不重排**。LCL grids.pas:1357(body 3359:
      `FSortColumn := -1; InvalidateGrid`)。

      服务端排序的表要的正是这个:顺序由服务器定,控件只管画不画那个三角。
      ClearSortColumns 与 SortByColumn(-1) 都会把显示序退回原始数据顺序,
      所以都不能拿来做这件事。下一次真的排序时指示器自己回来。 }
    procedure HideSortArrow;
    { 当前单元格。 }
    property Col: Integer read FCol write SetCol default 0;
    property Row: Integer read FRow write SetRow default 0;
    property OnSelectCell: TTyGridSelectCellEvent read FOnSelectCell write FOnSelectCell;
    { 整表只读:**用户手势写不进数据**。编辑器七条路都问它(双击 / F2 / 直接打字 /
      勾选框 / 评分 / 颜色 / "…"),三条非编辑器的写入手势也问它 —— 粘贴整体被拒
      (PasteFromText,含 Ctrl+V)、剪切退化为复制(CutToClipboard,与 TTyEdit 同规)、
      填充柄消失且 API 直调被拒(FillHandleRect / FillFromSelectionTo)。
      程序化写入(Cells[..] :=、LoadFromCSVText、Undo/Redo)**不受它管** ——
      ReadOnly 管用户,不管宿主,与本库每个编辑控件的含义一致。
      `Options` 里的 goEditing 是它的反视图。 }
    property ReadOnly: Boolean read FReadOnly write SetReadOnly default False;
    { 分组行的格式串:%s = 分组值,%d = 组内行数。
      #277: two more arguments, %2:s the grouped column's caption and %3:s the subtotals of
      every aggregated column joined with ', '. A format of the first two keeps working. }
    property GroupRowFormat: string read FGroupRowFormat write SetGroupRowFormat;
    property OnGetGroupText: TTyGridGroupTextEvent read FOnGetGroupText write FOnGetGroupText;
    { 选择粒度:单元格矩形 / 整行 / 整列。 }
    property SelectionMode: TTyGridSelectionMode
      read FSelectionMode write SetSelectionMode default gsmCell;
    property OnSelectionChanged: TNotifyEvent
      read FOnSelectionChanged write FOnSelectionChanged;
    property DefaultEditorKind: TTyGridEditorKind
      read FDefaultEditorKind write FDefaultEditorKind default gekText;
    property OnGetEditorKind: TTyGridGetEditorKindEvent
      read FOnGetEditorKind write FOnGetEditorKind;
    property OnCellEdited: TTyGridCellEditedEvent read FOnCellEdited write FOnCellEdited;
    property OnValidateCell: TTyGridValidateCellEvent read FOnValidateCell write FOnValidateCell;
    property OnInvalidEditExit: TTyGridInvalidEditExitEvent read FOnInvalidEditExit write FOnInvalidEditExit;
    property OnCanEditCell: TTyGridCanEditEvent
      read FOnCanEditCell write FOnCanEditCell;
    property OnEditChange: TTyGridEditChangeEvent
      read FOnEditChange write FOnEditChange;
    property OnCanInsertRow: TTyGridCanRowEvent
      read FOnCanInsertRow write FOnCanInsertRow;
    property OnCanDeleteRow: TTyGridCanRowEvent
      read FOnCanDeleteRow write FOnCanDeleteRow;
    property OnReturn: TTyGridCellKeyEvent read FOnReturn write FOnReturn;
    property OnCtrlReturn: TTyGridCellKeyEvent read FOnCtrlReturn write FOnCtrlReturn;
    property OnScrollHint: TTyGridScrollHintEvent
      read FOnScrollHint write FOnScrollHint;
    property OnCellLinkClick: TTyGridCellLinkEvent
      read FOnCellLinkClick write FOnCellLinkClick;
    property OnColumnCalc: TTyGridColumnCalcEvent
      read FOnColumnCalc write FOnColumnCalc;
    property OnGetFormat: TTyGridGetFormatEvent
      read FOnGetFormat write FOnGetFormat;
    property OnGetFilterValues: TTyGridGetFilterValuesEvent
      read FOnGetFilterValues write FOnGetFilterValues;
    { 勾选框单元格允许第三态(灰显)。关着时切换只在两态间走 ——
      灰显不能凭空冒出来。 }
    property AllowGrayed: Boolean read FAllowGrayed write FAllowGrayed default False;
    { 排序比较方式:文本还是数值。数值列用 gskText 排会得到 '10' < '9' 这种结果。
      gskAuto(#127):每列看自己的内容 —— 非空格都是数就按数,都是日期就按日期,否则按文本。 }
    property SortKind: TTyGridSortKind read FSortKind write SetSortKind default gskText;
    { 空值排最前还是最后(翻方向时位置不变)。 }
    property BlanksPosition: TTyGridBlanksPosition read FBlanksPosition
      write SetBlanksPosition default gbpLast;
    { 文本比较区不区分大小写。从前写死 CompareText(恒不区分)。 }
    property SortIgnoreCase: Boolean read FSortIgnoreCase write SetSortIgnoreCase
      default True;
    property OnCanSort: TTyGridCanSortEvent read FOnCanSort write FOnCanSort;
    { 自定义比较;置 AResult 即接管该列的比较。 }
    property OnCompareCells: TTyGridCompareEvent read FOnCompareCells write FOnCompareCells;
    property OnFilterRow: TTyGridFilterRowEvent read FOnFilterRow write FOnFilterRow;
    property OnGetPickList: TTyGridGetPickListEvent read FOnGetPickList write FOnGetPickList;
    { 宿主自带编辑器的扩展点。留 nil 就走内建编辑器。 }
    property OnCreateEditLink: TTyGridCreateEditLinkEvent
      read FOnCreateEditLink write FOnCreateEditLink;
    { 粘贴块超出网格时自动扩行/扩列。 }
    property AutoGrowOnPaste: Boolean read FAutoGrowOnPaste write FAutoGrowOnPaste
      default True;
    property OnClipboardCopy: TTyGridClipboardEvent
      read FOnClipboardCopy write FOnClipboardCopy;
    property OnClipboardPaste: TTyGridClipboardEvent
      read FOnClipboardPaste write FOnClipboardPaste;
    property OnBeforePasteCell: TTyGridPasteCellEvent
      read FOnBeforePasteCell write FOnBeforePasteCell;
    property OnAfterPasteCell: TTyGridCellMouseEvent
      read FOnAfterPasteCell write FOnAfterPasteCell;
    property OnGetFooterText: TTyGridGetFooterTextEvent
      read FOnGetFooterText write FOnGetFooterText;
    { #275: asked for each column of a group's subtotals (on the heading, on the footer row
      and in the caption alike), after the text is computed. }
    property OnGetGroupFooterText: TTyGridGroupFooterTextEvent
      read FOnGetGroupFooterText write FOnGetGroupFooterText;
    { #276: computes the gagCustom columns' aggregates. }
    property OnAggregate: TTyGridAggregateEvent read FOnAggregate write SetOnAggregate;
    { #278: groups by a key of the host's choosing instead of the cell's text. The rows are
      ordered by the keys (the way the column's cells are when every key of a level reads as
      the column's kind, as text otherwise; honouring SortIgnoreCase and the grid's sort
      direction) before the user's sort keys, so equal keys are adjacent whatever the cells hold; a
      grouped column that is also one of the user's sort keys orders the rows inside a group
      by their real value. The caption shows the key. }
    property OnGetGroupKey: TTyGridGroupKeyEvent read FOnGetGroupKey write SetOnGetGroupKey;
    { #279: every group whose state really changes gets its two events, whichever call or
      click changed it (ToggleGroup, a click on the heading, ExpandGroup, CollapseGroup,
      ExpandGroupsToLevel, ExpandAllGroups, CollapseAllGroups). The ...ing events may refuse;
      the ...ed ones fire once the order has been rebuilt for the whole call. }
    property OnGroupExpanding: TTyGridGroupAllowEvent
      read FOnGroupExpanding write FOnGroupExpanding;
    property OnGroupCollapsing: TTyGridGroupAllowEvent
      read FOnGroupCollapsing write FOnGroupCollapsing;
    property OnGroupExpanded: TTyGridGroupEvent read FOnGroupExpanded write FOnGroupExpanded;
    property OnGroupCollapsed: TTyGridGroupEvent read FOnGroupCollapsed write FOnGroupCollapsed;
    { 单元格显示方式(与编辑方式正交)。 }
    property DefaultCellDisplay: TTyGridCellDisplay
      read FDefaultCellDisplay write FDefaultCellDisplay default gcdText;
    property OnGetCellDisplay: TTyGridGetCellDisplayEvent
      read FOnGetCellDisplay write FOnGetCellDisplay;
    { 逐行行高。接了它即启用可变行高;不接则全表等高(走整除快路径)。 }
    property OnGetRowHeight: TTyGridGetRowHeightEvent
      read FOnGetRowHeight write FOnGetRowHeight;
    { 列头上显示筛选按钮(点它弹出去重值的勾选下拉)。 }
    property ShowFilterButtons: Boolean
      read FShowFilterButtons write SetShowFilterButtons default False;
    { 哪一列画成树:缩进 + 展开三角。-1 = 不画(默认)。
      层级与"有没有孩子"由 OnGetNodeLevel / OnGetHasChildren 回答 ——
      **控件不持有树**,所以百万行的树也不必先在控件里建起来。 }
    property TreeColumn: Integer read FTreeColumn write SetTreeColumn default -1;
    { 每一级缩进多少(逻辑像素)。三角画在它自己那一级的缩进槽里。 }
    property TreeIndent: Integer read FTreeIndent write SetTreeIndent default 16;
    property OnGetNodeLevel: TTyGridNodeLevelEvent
      read FOnGetNodeLevel write SetOnGetNodeLevel;
    property OnGetHasChildren: TTyGridHasChildrenEvent
      read FOnGetHasChildren write SetOnGetHasChildren;
    { #270: which rows a filter shows when there is a tree column. See TTyGridTreeFilterMode. }
    property TreeFilterMode: TTyGridTreeFilterMode
      read FTreeFilterMode write SetTreeFilterMode default tfmWithAncestors;
    { #279: see ExpandNode. }
    property OnNodeExpanding: TTyGridNodeAllowEvent
      read FOnNodeExpanding write FOnNodeExpanding;
    property OnNodeCollapsing: TTyGridNodeAllowEvent
      read FOnNodeCollapsing write FOnNodeCollapsing;
    property OnNodeExpanded: TTyGridNodeEvent read FOnNodeExpanded write FOnNodeExpanded;
    property OnNodeCollapsed: TTyGridNodeEvent read FOnNodeCollapsed write FOnNodeCollapsed;
    { #347. How the tree column looks, as views of its tokens in this grid's own StyleOverride
      (the TTyToolBar.Display pattern): setting one writes the token there, so a form file
      holds StyleOverride and nothing else (`stored False`), and the two cannot disagree.
      TreeLines / TreeExpander: the theme value (tlTheme / teTheme) is this grid saying
      nothing; reading gives what this grid's StyleOverride says. ShowTreeButtons /
      ShowTreeRoot read the value in force; set to what the theme gives, the grid's own
      declaration is taken out again.
        TreeLines        --grid-tree-lines      none / guides / classic
        TreeExpander     --grid-tree-expander   chevron / plus-minus
        ShowTreeButtons  --grid-tree-buttons    1 / 0: no expand marks; a click where one
                                                would be does nothing, keys and double-click
                                                still expand and collapse
        ShowTreeRoot     --grid-tree-root       1 / 0: the roots have no mark and no indent
                                                and always show their children }
    property TreeLines: TTyGridTreeLines read GetTreeLines write SetTreeLines stored False
      default tlTheme;
    property TreeExpander: TTyGridTreeExpander read GetTreeExpander write SetTreeExpander
      stored False default teTheme;
    property ShowTreeButtons: Boolean read GetShowTreeButtons write SetShowTreeButtons
      stored False default True;
    property ShowTreeRoot: Boolean read GetShowTreeRoot write SetShowTreeRoot stored False
      default True;
    { #348. A tree from the data: with both set (and TreeColumn), each row's parent is the
      first row whose text in TreeKeyColumn equals its text in TreeParentColumn, the rows may
      come in any order, and the grid shows them in tree order itself; OnGetNodeLevel is not
      asked. A row whose parent text is empty, names no row or names itself is a root, and so
      is every row of a loop of parents. Editing a cell of either column reads the tree again. }
    property TreeKeyColumn: Integer read FTreeKeyColumn write SetTreeKeyColumn default -1;
    property TreeParentColumn: Integer read FTreeParentColumn write SetTreeParentColumn
      default -1;
    { #352. How many levels start expanded: a node of this level or deeper starts collapsed,
      one above it expanded; 0 = every node starts collapsed, -1 (the default) = all start
      expanded. A node keeps that start until the user or code expands or collapses it (a
      click, a key, ToggleNode, ExpandNode, ExpandAllNodes, ...): from then on it keeps what
      it was given. The tree starts over -- every node as the levels say -- when the form
      loads, when TreeColumn is first set, when TreeKeyColumn or TreeParentColumn or this
      property is set, and when the rows are loaded again (RowCount from 0, Clear, a CSV
      load); a row added later starts as its level says. No event tells a start state. }
    property TreeExpandedLevels: Integer read FTreeExpandedLevels write SetTreeExpandedLevels
      default -1;
    { #357. The image list the nodes' icons come from. With items in it, every tree cell has an
      icon slot after the mark (and the check box), as wide as the list's images, and the text
      moves right past it; OnGetNodeImage says which item each row shows (none: the slot stays
      empty, so siblings line up). Drawn at the device's size in the cell text's ink (an icon
      glyph takes the selection's ink on a selected row). }
    property TreeImages: TCustomImageList read FTreeImages write SetTreeImages;
    property OnGetNodeImage: TTyGridNodeImageEvent read FOnGetNodeImage write SetOnGetNodeImage;
    { #357. A check box in every tree cell, after the mark, drawn as TTyTreeView draws its own
      (TyTreeCheckBox). A click on it, or Space on the cursor's row, toggles the node: a
      checked node is cleared, any other checked, its descendants with it; OnNodeChecking may
      refuse, OnNodeChecked tells it once per toggle, for the node toggled. Space on a check-box
      cell that can be edited toggles that cell, as before; elsewhere it no longer opens the
      editor. See NodeChecked. }
    property TreeCheckBoxes: Boolean read FTreeCheckBoxes write SetTreeCheckBoxes default False;
    property OnNodeChecking: TTyGridNodeAllowEvent read FOnNodeChecking write FOnNodeChecking;
    property OnNodeChecked: TTyGridNodeEvent read FOnNodeChecked write FOnNodeChecked;
    { #358. Where the tree's parents show the aggregates of their descendants (every column
      with an Aggregate): see TTyGridTreeSubtotals and NodeSubtotalValue. gtsOnParent draws them
      in the parent row's cells instead of its values -- never in the tree column, which keeps
      the node's caption -- and changes no value (an edit, an export see the value). A sort
      compares a parent by the subtotal it shows (#368): a column sorted as numbers by its value,
      another by the text drawn.
      gtsFooter adds a footer row after the last descendant of each expanded parent, drawn as a
      group footer row (TyGridGroupFooter): it is no data row, takes no row number, and the
      cursor, a selection, a copy and an export pass it over. While the grid is grouped there
      are none (#359). }
    property TreeSubtotals: TTyGridTreeSubtotals read FTreeSubtotals write SetTreeSubtotals
      default gtsNone;
    { 列头下面一条**内嵌筛选行**:每列一个输入位,打进去就按那一列筛。
      支持 `>100` `<=5` `<>x` `a..b`,`;` 分隔的多个条件之间是 OR。
      它是自己一条带,不是数据行 —— 行数、寻址、导出都不受影响。 }
    property ShowFilterRow: Boolean
      read FShowFilterRow write SetShowFilterRow default False;
    { 筛选行的高度(逻辑像素)。0 = 跟列头同高。 }
    property FilterRowHeight: Integer
      read FFilterRowHeight write SetFilterRowHeight default 0;
    { 分组行上按列显示小计。哪些列有小计,由 SetColumnAggregate 决定 ——
      与页脚汇总用的是同一份配置,不必再配一遍。 }
    property ShowGroupSubtotals: Boolean
      read FShowGroupSubtotals write SetShowGroupSubtotals default True;
    { #274: a footer row at the end of each group with its subtotals under their columns.
      Only when some column has an aggregate. With several levels each level has its own,
      the inner ones first. #349 (4.0): gfWhenExpanded by default -- the group's name runs
      across its row and its subtotals go into its footer while it is expanded, onto its row
      while it is collapsed; gfNone is the grid as it was before. }
    property GroupFooters: TTyGridGroupFooters
      read FGroupFooters write SetGroupFooters default gfWhenExpanded;
    { #344: a column the rows are grouped by leaves the columns while it is grouped by -- not
      painted, not hit, passed over by the cursor, left out of the visible-only export -- and
      comes back when it is ungrouped. Its Visible is never written, so a saved layout or form
      keeps what the user set. }
    property HideGroupedColumns: Boolean
      read FHideGroupedColumns write SetHideGroupedColumns default False;
    { #346: what a click on a group row does -- see TTyGridGroupToggle. }
    property GroupToggle: TTyGridGroupToggle read FGroupToggle write FGroupToggle
      default gtButton;
    { #352: how many grouping levels start expanded: -1 (the default) every level, N the
      first N (0 = every group starts collapsed). Applied when the grouping is set or changes
      (Loaded included) and to groups that turn up later (a new key); a group the user or
      code expanded or collapsed keeps its state. Setting it applies it to every group again.
      ExpandAllGroups, CollapseAllGroups, ExpandGroupsToLevel work as before. }
    property GroupsExpandedLevels: Integer read FGroupsExpandedLevels
      write SetGroupsExpandedLevels default -1;
    { #345: a band above the column headers that lists the grouped columns as chips, in level
      order, each with its direction (a short hint when nothing is grouped). Drag a column
      header into it to group by that column at the place it is dropped; drag a chip along
      it to change its level, out of it to ungroup; click a chip to flip its direction. With
      it shown and no PopupMenu of the grid's own, a right click on a column header opens a
      menu: Group by this column / Ungroup / Expand all groups / Collapse all groups.
      TTyGridColumn.Groupable keeps a column out of both. Theme keys TyGridGroupPanel and
      TyGridGroupChip (:hover, :active). }
    property ShowGroupPanel: Boolean read FShowGroupPanel write SetShowGroupPanel default False;
    { #353: the column whose subtotal orders the groups, -1 (the default) = by their keys.
      With a column that has an aggregate (Aggregate or SetColumnAggregate; gagCustom with an
      OnAggregate, whose AValue counts), the groups of every level are ordered by that
      column's subtotal in the level's GroupDirection; groups with equal subtotals keep the
      order their keys give them. The order follows edits of that column (of any column for
      gagCustom), filtering, a change of the aggregate and CalcFooter. Without an aggregate
      on it the groups stay in key order. Follows its column when columns are inserted or
      deleted. }
    property GroupSortColumn: Integer read FGroupSortColumn write SetGroupSortColumn
      default -1;
    { #356: CSV and HTML export (SaveToCSVText / SaveToHTMLText and the stream and file forms)
      and copying (SelectionAsText, CopySelectionToClipboard) write a line where the grid
      shows a group heading -- its caption in the first column written, and the subtotals
      the heading row shows under their columns (a subtotal of the caption's own column in
      brackets after it) -- and where it shows a footer row: its subtotals under their
      columns. Rows inside collapsed groups are left out as before. Off (the default): data
      rows only. JSON export never writes group rows. }
    property ExportGroupRows: Boolean read FExportGroupRows write FExportGroupRows
      default False;
    { #355: the group rows of the rows at the top of the body stay pinned under the column
      headers (and the grouping panel, the filter row and the frozen rows), one per level,
      while those rows are in view; the next group's heading pushes them up as it arrives.
      A pinned row is drawn as its group row would be there, and is clicked, double-clicked
      and toggled like it -- toggled, the group's own heading takes its place. The keys and
      ScrollIntoView bring a row into view below the pinned rows. The bottom of the pinned
      rows takes the frozen band's edge (--grid-frozen-line-width / -color,
      --grid-frozen-shadow-size / -color). }
    property StickyGroupRows: Boolean read FStickyGroupRows write SetStickyGroupRows
      default False;
    { #346: the group whose row the cursor is on; -1 while it is on a data row. Up / Down,
      PgUp / PgDn and Ctrl+Home / End stop on group rows (Enter and Tab do not, they go on
      from data row to data row). Row keeps the data row the cursor last had, and nothing on
      a group row edits. A group that goes away under the cursor (a filter, a regrouped edit)
      hands it to the nearest group row above it that is shown, else to Row, else to the
      first row shown. A footer row never holds the cursor. }
    property FocusedGroup: Integer read GetFocusedGroup;
    { #346: FocusedGroup changed (also when the cursor leaves a group row). }
    property OnFocusedGroupChange: TNotifyEvent
      read FOnFocusedGroupChange write FOnFocusedGroupChange;
    { 撤销栈最多留多少条;超出丢最老的。0 = 不记录(彻底关掉撤销)。 }
    property UndoLimit: Integer read FUndoLimit write SetUndoLimit default 100;
    { 排序是只换显示序,还是像 Excel 那样真的换数据。见 TTyGridSortMode。 }
    property SortMode: TTyGridSortMode read FSortMode write FSortMode
      default gsmDisplay;
    { 拖填充柄产生的一次填充;置 AHandled 可接管(自定义序列)。 }
    property OnFillCells: TTyGridFillEvent read FOnFillCells write FOnFillCells;
  protected
    { 能不能 Ctrl+点选出好几块。对标 LCL 的 RangeSelectMode(grids.pas:1282)。

      **默认与 LCL 不同**,而且是有意的:LCL 默认 rsmSingle,本库一直无条件支持
      离散多选,把默认改成 rsmSingle 会从每一个既有窗体上悄悄拿掉一个功能。
      所以默认 rsmMulti(= 从前的行为),要单块的表显式设 rsmSingle。
      rsmSingle 下 Ctrl+点只是把选区挪过去,不再叠加。 }
    property RangeSelectMode: TTyGridRangeSelectMode
      read FRangeSelectMode write FRangeSelectMode default rsmMulti;
    { 逐格提示文本(悬停显示)。 }
    property OnGetCellHint: TTyGridGetCellHintEvent
      read FOnGetCellHint write FOnGetCellHint;
  end;

  { TTyStringGrid publishes TTyCustomStringGrid's properties; everything lives in TTyCustomStringGrid. }
  TTyStringGrid = class(TTyCustomStringGrid)
  published
    property Version;
    property Enabled;
    property Visible;
    property Font;
    property ShowHint;
    property TabOrder;
    property TabStop;
    property OnClick;
    property OnDblClick;
    property OnMouseDown;
    property OnMouseUp;
    property OnMouseMove;
    property OnMouseEnter;
    property OnMouseLeave;
    property OnMouseWheel;
    property OnMouseWheelUp;
    property OnMouseWheelDown;
    property OnContextPopup;
    property OnResize;
    property OnChangeBounds;
    property AutoSize;
    property BorderWidth;
    property ChildSizing;
    property DragMode;
    property DragKind;
    property DragCursor;
    property OnDragOver;
    property OnDragDrop;
    property OnStartDrag;
    property OnEndDrag;
    property OnMouseWheelHorz;
    property OnMouseWheelLeft;
    property OnMouseWheelRight;
    property OnShowHint;
    property PopupMenu;
    property Constraints;
    property BorderSpacing;
    property ParentShowHint;
    property Action;
    property OnPaint;
    property OnKeyDown;
    property OnKeyUp;
    property OnKeyPress;
    property OnUTF8KeyPress;
    property OnEnter;
    property OnExit;
    property OnEditingDone;
    property StyleClass;
    property StyleOverride;
    property Controller;
    property Header;
    property RowCount;
    property DefaultRowHeight;
    property DefaultColWidth;
    property AutoFillColumns;
    property VertScrollBarMode;
    property HorzScrollBarMode;
    property ScrollBars;
    property Options;
    property ShowFocusCell;
    property FocusRectVisible;
    property HideSelectionWhenInactive;
    property FadeUnfocusedSelection;
    property FixedCols;
    property FixedRows;
    property FixedRowsBottom;
    property FixedColsRight;
    property ShowIndicator;
    property ShowRowNumbers;
    property IndicatorWidth;
    property GridLines;
    property HeaderGroups;
    property GroupHeaderHeight;
    property GridLineStyle;
    property AlternateRows;
    property WordWrap;
    property GridLineWidth;
    property Images;
    property OnGetCellStyle;
    property OnGetCellBorder;
    property OnGetHeaderStyle;
    property OnColumnSizing;
    property OnEndColumnSize;
    property OnRowSizing;
    property OnEndRowSize;
    property OnColumnMove;
    property OnRowMove;
    property OnGetEditorProp;
    property MinEditorWidth;
    property MinRowHeight;
    property MaxRowHeight;
    property MinColWidth;
    property MaxColWidth;
    property OnClickCell;
    property OnDblClickCell;
    property OnRightClickCell;
    property OnCanClickCell;
    property OnCellButtonClick;
    property OnCanToggleCheck;
    property OnCheckBoxChange;
    property OnRatingChange;
    property OnEllipsisClick;
    property OnGetCellWordWrap;
    property OnHeaderClick;
    property OnHeaderRightClick;
    property OnTopLeftChanged;
    property ScrollBarAutoHide;
    property ShowFooter;
    property FooterHeight;
    property Align;
    property Anchors;
    property OnGetCellText;
    property Col;
    property Row;
    property OnSelectCell;
    property ReadOnly;
    property GroupRowFormat;
    property OnGetGroupText;
    property SelectionMode;
    property RangeSelectMode;
    property OnSelectionChanged;
    property DefaultEditorKind;
    property OnGetEditorKind;
    property OnCellEdited;
    property OnValidateCell;
    property OnInvalidEditExit;
    property OnCanEditCell;
    property OnEditChange;
    property OnCanInsertRow;
    property OnCanDeleteRow;
    property OnReturn;
    property OnCtrlReturn;
    property OnScrollHint;
    property OnCellLinkClick;
    property OnColumnCalc;
    property OnGetFormat;
    property OnGetFilterValues;
    property AllowGrayed;
    property SortKind;
    property BlanksPosition;
    property SortIgnoreCase;
    property OnCanSort;
    property OnCompareCells;
    property OnFilterRow;
    property OnGetPickList;
    property OnCreateEditLink;
    property AutoGrowOnPaste;
    property OnClipboardCopy;
    property OnClipboardPaste;
    property OnBeforePasteCell;
    property OnAfterPasteCell;
    property OnGetFooterText;
    property OnGetGroupFooterText;
    property OnAggregate;
    property OnGetGroupKey;
    property OnGroupExpanding;
    property OnGroupCollapsing;
    property OnGroupExpanded;
    property OnGroupCollapsed;
    property DefaultCellDisplay;
    property OnGetCellDisplay;
    property OnGetRowHeight;
    property OnDrawCell;
    property OnGetCellHint;
    property ShowFilterButtons;
    property TreeColumn;
    property TreeIndent;
    property OnGetNodeLevel;
    property OnGetHasChildren;
    property TreeFilterMode;
    property OnNodeExpanding;
    property OnNodeCollapsing;
    property OnNodeExpanded;
    property OnNodeCollapsed;
    property TreeLines;
    property TreeExpander;
    property ShowTreeButtons;
    property ShowTreeRoot;
    property TreeKeyColumn;
    property TreeParentColumn;
    property TreeExpandedLevels;
    property TreeImages;
    property OnGetNodeImage;
    property TreeCheckBoxes;
    property OnNodeChecking;
    property OnNodeChecked;
    property TreeSubtotals;
    property ShowFilterRow;
    property FilterRowHeight;
    property ShowGroupSubtotals;
    property GroupFooters;
    property HideGroupedColumns;
    property GroupToggle;
    property OnFocusedGroupChange;
    property GroupsExpandedLevels;
    property ShowGroupPanel;
    property GroupSortColumn;
    property ExportGroupRows;
    property StickyGroupRows;
    property UndoLimit;
    property SortMode;
    property OnFillCells;
  end;

  { 一整列 / 一整行的 TStrings **活视图** —— 对标 LCL 的 TStringGridStrings
    (grids.pas:1724)。Cols[] / Rows[] 交出来的就是它。

    它自己**一个字符串都不存**:Get/Put 直接落到网格的格子上,GetObject/PutObject
    直接落到 Objects[]。所以它永远看得见网格此刻的样子,而不是取的那一刻。

    长度 = 网格在那条轴上的尺寸(列视图 = RowCount,行视图 = 列数),**不可改**:
    Insert / Delete 一律抛 EListError(LCL 同样,grids.pas:10902/10907)——
    视图的长度是网格的**结构**,不该被一次数据操作悄悄改掉。
    要加行加列请走 InsertRow / Header.Columns.Add。

    Add 是个例外,而且是必须的:CommaText / DelimitedText 的赋值走的是
    Clear + Add,所以 Add 必须"往下一个还没被 Add 写过的槽里写",写满了返回 -1
    而不抛异常(逐字照 LCL 的 FAddedCount,grids.pas:10791)。 }
  TTyGridStrings = class(TStrings)
  private
    FGrid:   TTyCustomStringGrid;
    FIsCol:  Boolean;
    FIndex:  Integer;
    { Add 写到哪儿了。Clear 归零 —— 这就是 CommaText 赋值能从头填的原因。
      Put 不动它:直接按下标写与"顺序追加"是两回事。 }
    FAdded:  Integer;
    { 把视图下标翻成格坐标;越界返回 False(调用方各自决定是给空值还是抛)。 }
    function Locate(AIndex: Integer; out ACol, ARow: Integer): Boolean;
  protected
    function  Get(AIndex: Integer): string; override;
    function  GetCount: Integer; override;
    function  GetObject(AIndex: Integer): TObject; override;
    procedure Put(AIndex: Integer; const S: string); override;
    procedure PutObject(AIndex: Integer; AObject: TObject); override;
  public
    constructor Create(AGrid: TTyCustomStringGrid; AIsCol: Boolean; AIndex: Integer);
    function  Add(const S: string): Integer; override;
    procedure Clear; override;
    procedure Delete(AIndex: Integer); override;
    procedure Insert(AIndex: Integer; const S: string); override;
    procedure Assign(ASource: TPersistent); override;
    { 这个视图看的是哪条轴的第几根。删列 / 移列之后它指的是那个**位置**,
      不是原来那一列 —— 与 LCL 一样按下标记账。 }
    property IsColumn: Boolean read FIsCol;
    property Index: Integer read FIndex;
  end;

const
  { TyGridCheckedWord 的出厂值:哨兵,含义是"跟随 resourcestring"(判定时**实时**读
    rsGridCheckedWord,随语言目录走)。控制字符不可能是用户的真值词 ——
    与下面 TyFilterOrSep 用 #1 是同一个论证。 }
  TyGridCheckedWordFollowRs = #1;

var
  { 勾选框额外认作"真"的**本地化**词(中文表里常见 '是')。

    这是一个 OVERRIDE 槽:出厂是上面的哨兵 = 判定时实时读 rsGridCheckedWord;
    宿主运行时赋任何别的值就改说宿主的话,**空串 = 明确禁用**本地化词
    (三态都有测试钉着)。通用真值 1/true/yes/y 永远认,不受它影响。
    运行时可改这一点与本库 TyFallbackFontName 同一惯例。

    它**不能**在 initialization 里 `:= rsGridCheckedWord` 播种(从前正是这么写的):
    语言目录装载在单元初始化**之后**(SetDefaultLang 跑在 .lpr 主体里),那份拷贝
    抓到的永远是未翻译的英文 'yes',zh_CN 目录里的 '是' 就此永远生效不了 ——
    "从 resourcestring 播种、可运行时改"的契约被初始化顺序整个废掉。钉住这条的
    守卫:test.grid.pas 的 TestCheckedWordFollowsACatalogueLoadedAfterUnitInit,
    它模拟"目录晚于单元初始化才装载"并要求判定仍然跟上。 }
  TyGridCheckedWord: string = TyGridCheckedWordFollowRs;

const
  { 同列多条件之间的分隔(编码里用,不是用户打的那个分号)。
    用控制字符是因为它不可能出现在用户输入的过滤文本里。 }
  TyFilterOrSep = #1;
  { gfoBetween 的两个边界之间的分隔。 }
  TyFilterRangeSep = #2;
  { 批注标记的边长(逻辑像素)。视觉尺寸本该走主题,但主题里没有
    "标记大小"这一层 token;这里退而求其次用一个具名常量,
    至少不是散落在绘制代码里的裸数字。颜色仍然走 token。 }
  TyGridCommentMarkSize = 7;

{ 把一条过滤表达式编码成过滤条件。语法刻意小,见 grid.md:
    >100  >=100  <5  <=5  <>x  =x   前缀比较
    a..b                            闭区间(两端都算)
    其余                            包含(默认,不区分大小写)
    ;                               同列多条件,之间是 **OR**
  只有运算符没有值(`>`、`..`、`10..`)一律当**不过滤** ——
  用户正打到一半时不该把整列筛没。 }
function TyGridParseFilterExpr(const AExpr: string): string;

{ 一个格值符不符合一条(可能含多个 OR 子条件的)过滤条件。 }
function TyGridFilterMatches(const ACellText, AEncoded: string): Boolean;

function TyGridEncodeFilter(AOp: TTyGridFilterOp; const AText: string): string;
procedure TyGridDecodeFilter(const AEncoded: string; out AOp: TTyGridFilterOp;
  out AText: string);

{ 把 AText 砍到在 ABmp 当前字体下画得进 AMaxWidthPx,砍过就在末尾补 '...';
  放得下就原样还回去。ABmp 必须已经配好目标字体(TyConfigureTextFont),
  否则量的不是要画的那支字。

  砍的单位是**字符**不是字节:一个汉字占三个字节,按字节砍必然留下半截 UTF-8
  序列,真机把它画成一个 '?'。列宽窄、中文格几乎必被截,所以这是网格上最常撞见的
  那个 '?'。

  独立成一个函数、放进 interface,是为了能直接断言**字符串**:headless 的 BGRA
  会把半截序列悄悄吞掉,像素比不出来。 }
function TyGridEllipsisFit(ABmp: TBGRABitmap; const AText: string;
  AMaxWidthPx: Integer): string;

implementation

uses
  Forms,   { #168: THintWindow, HintWindowClass, Mouse }
  LCLIntf, { #255: InvalidateRect }
  Menus, tyControls.Menu,  { #345: the header menu }
  tyControls.TreeLines,   { #280: the tree view's lines and boxed +/- }
  tyControls.Css.Parser;  { #347: TyOverrideWith -- the tree look properties write StyleOverride }

const
  { "没设颜色"的哨兵:alpha = 0 的颜色在本库里恒不可见,拿来当"无"最省事,
    不必再多一个平行的 Boolean。 }
  TyColorNone: TTyColor = 0;

  { "这不是个日期"的哨兵。用一个不可能出现的 TDateTime 值,
    比再拿一个 Boolean 数组去记省事,也不会和真实日期撞上。 }
  NoDateSentinel = -1.0e18;
  { 星级的满分。绘制与命中都用它,别各写一个 5。 }
  TyGridRatingMax = 5;
  { #357: what TTyCustomStringGrid.FTreeChecks holds for a row: nobody decided for it yet,
    unchecked, checked, mixed }
  TyNodeCheckNew       = 0;
  TyNodeCheckUnchecked = 1;
  TyNodeCheckChecked   = 2;
  TyNodeCheckMixed     = 3;

type
  { UTF8KeyPress is protected on TWinControl: TypeIntoCell hands the key that opened an
    editor to it through this. }
  TTyEditorKeyAccess = class(TWinControl);

  { #67. The grid's mask editor. A mask editor checks itself when it loses the focus and
    raises on a required slot left empty (maskedit.md 5.2) -- in a cell, at the wrong times.
    Hiding the editor at the end of an edit ran the check: on a value being thrown away, or
    one the grid had already refused. Leaving the grid raised it in the middle of LCL's focus
    change, which then never told the grid the focus had gone, and an editor was left open on
    a grid without the focus. Here the grid owns the check: ValidateEdit raises only when the
    grid reports an edit it refused (Report). }
  TTyGridMaskEdit = class(TTyMaskEdit)
  private
    FReporting: Boolean;
  public
    procedure ValidateEdit; override;
    procedure Report;
  end;

procedure TTyGridMaskEdit.ValidateEdit;
begin
  if FReporting then inherited ValidateEdit;
end;

procedure TTyGridMaskEdit.Report;
begin
  FReporting := True;
  try
    ValidateEdit;
  finally
    FReporting := False;
  end;
end;

{ 过滤表达式的存储格式是 '<op序号>|<文本>' —— 一条字符串装下两样东西,
  沿用既有的 name=value 存储,不必再开一张表。 }
function TyGridEncodeFilter(AOp: TTyGridFilterOp; const AText: string): string;
begin
  Result := IntToStr(Ord(AOp)) + '|' + AText;
end;

procedure TyGridDecodeFilter(const AEncoded: string; out AOp: TTyGridFilterOp;
  out AText: string);
var
  bar: Integer;
begin
  AOp := gfoContains;
  AText := AEncoded;
  bar := Pos('|', AEncoded);
  if bar <= 0 then Exit;              { 老格式(纯文本)= 包含 }
  AOp := TTyGridFilterOp(StrToIntDef(Copy(AEncoded, 1, bar - 1), 0));
  AText := Copy(AEncoded, bar + 1, MaxInt);
end;

{ 一个格值符不符合一条过滤表达式。 }
{ 单条子条件的求值(不含 OR)。 }
function TyGridFilterMatchesOne(const ACellText, AEncoded: string): Boolean;
var
  op: TTyGridFilterOp;
  pat, a, b, lo, hi: string;
  va, vb, vlo, vhi: Double;
  sep: Integer;
begin
  TyGridDecodeFilter(AEncoded, op, pat);
  if pat = '' then Exit(True);

  a := UpperCase(ACellText);
  b := UpperCase(pat);
  case op of
    gfoEquals:     Exit(a = b);
    gfoNotEquals:  Exit(a <> b);
    gfoStartsWith: Exit(Copy(a, 1, Length(b)) = b);
    gfoEndsWith:   Exit((Length(a) >= Length(b)) and
                        (Copy(a, Length(a) - Length(b) + 1, Length(b)) = b));
    gfoBetween:
      begin
        sep := Pos(TyFilterRangeSep, pat);
        if sep <= 0 then Exit(True);          { 残缺区间 = 不过滤 }
        lo := Copy(pat, 1, sep - 1);
        hi := Copy(pat, sep + 1, MaxInt);
        vlo := StrToFloatDef(Trim(lo), NaN);
        vhi := StrToFloatDef(Trim(hi), NaN);
        if IsNan(vlo) or IsNan(vhi) then Exit(True);
        va := StrToFloatDef(Trim(ACellText), NaN);
        if IsNan(va) then Exit(False);        { 非数值格进不了数值区间 }
        { 边界写反了就当写对了 —— 用户打 "20..10" 的意思显然还是那一段。 }
        if vlo > vhi then
        begin
          vb := vlo; vlo := vhi; vhi := vb;
        end;
        Exit((va >= vlo) and (va <= vhi));    { 闭区间,两端都算 }
      end;
    gfoGreater, gfoGreaterEqual, gfoLess, gfoLessEqual:
      begin
        { 数值比较:格里不是数就一律不通过 —— 把 'abc' 算作 0 会让
          "筛 >-1"把整列文本都放进来,那不是用户要的。 }
        va := StrToFloatDef(Trim(ACellText), NaN);
        vb := StrToFloatDef(Trim(pat), NaN);
        if IsNan(vb) then Exit(True);         { 只有运算符没有值 = 不过滤 }
        if IsNan(va) then Exit(False);
        case op of
          gfoGreater:      Exit(va > vb);
          gfoGreaterEqual: Exit(va >= vb);
          gfoLess:         Exit(va < vb);
        else               Exit(va <= vb);
        end;
      end;
  end;
  Result := Pos(b, a) > 0;            { gfoContains }
end;

function TyGridFilterMatches(const ACellText, AEncoded: string): Boolean;
var
  parts: TStringArray;
  i: Integer;
begin
  if AEncoded = '' then Exit(True);
  { 多个子条件之间是 **OR** —— 任意一条成立就放行。
    (列与列之间仍是 AND,那在 RowPassesFilter 里。) }
  if Pos(TyFilterOrSep, AEncoded) <= 0 then
    Exit(TyGridFilterMatchesOne(ACellText, AEncoded));
  parts := AEncoded.Split(TyFilterOrSep);
  Result := False;
  for i := 0 to High(parts) do
    if TyGridFilterMatchesOne(ACellText, parts[i]) then Exit(True);
end;

function TyGridParseFilterExpr(const AExpr: string): string;

  { 一个子条件(不含分号)。 }
  function One(const ASrc: string): string;
  var
    s, lo, hi: string;
    dots: Integer;
  begin
    s := Trim(ASrc);
    if s = '' then Exit('');

    { 区间要先认 —— 否则 "10..20" 会被当成包含 "10..20" 的文本。 }
    dots := Pos('..', s);
    if dots > 0 then
    begin
      lo := Trim(Copy(s, 1, dots - 1));
      hi := Trim(Copy(s, dots + 2, MaxInt));
      { 半个区间(缺一端)当不过滤 —— 用户正打到一半。 }
      if (lo = '') or (hi = '') then Exit('');
      Exit(TyGridEncodeFilter(gfoBetween, lo + TyFilterRangeSep + hi));
    end;

    { 前缀比较。两字符的要先判,否则 ">=" 会被 ">" 抢走。 }
    if Copy(s, 1, 2) = '>=' then Exit(TyGridEncodeFilter(gfoGreaterEqual, Trim(Copy(s, 3, MaxInt))));
    if Copy(s, 1, 2) = '<=' then Exit(TyGridEncodeFilter(gfoLessEqual, Trim(Copy(s, 3, MaxInt))));
    if Copy(s, 1, 2) = '<>' then Exit(TyGridEncodeFilter(gfoNotEquals, Trim(Copy(s, 3, MaxInt))));
    if Copy(s, 1, 1) = '>'  then Exit(TyGridEncodeFilter(gfoGreater, Trim(Copy(s, 2, MaxInt))));
    if Copy(s, 1, 1) = '<'  then Exit(TyGridEncodeFilter(gfoLess, Trim(Copy(s, 2, MaxInt))));
    if Copy(s, 1, 1) = '='  then Exit(TyGridEncodeFilter(gfoEquals, Trim(Copy(s, 2, MaxInt))));

    Result := TyGridEncodeFilter(gfoContains, s);
  end;

var
  parts: TStringArray;
  i: Integer;
  one1: string;
begin
  Result := '';
  if Trim(AExpr) = '' then Exit;
  parts := AExpr.Split(';');
  for i := 0 to High(parts) do
  begin
    one1 := One(parts[i]);
    { 空子条件(比如 "华东;")直接丢掉,别让它变成一条"匹配一切"的 OR 分支
      —— 那会让整个表达式失效。 }
    if one1 = '' then Continue;
    if Result <> '' then Result := Result + TyFilterOrSep;
    Result := Result + one1;
  end;
end;

function TyGridEllipsisFit(ABmp: TBGRABitmap; const AText: string;
  AMaxWidthPx: Integer): string;
{ 与 TTyPainter.DrawText 用同一套规则 —— 连"砍到几个字"这一步都调它那支
  TyEllipsisPrefix,免得两条路径排出来的字不一样。
  从前这里是 Delete(txt, Length(txt), 1):砍掉的是一个**字节**。 }
begin
  { 现在直接就是 DrawText 的那一支(TyEllipsisFit):同一套截法,也同样不再逐字重量整段(#18)。 }
  Result := TyEllipsisFit(ABmp, AText, AMaxWidthPx);
end;

{ 一段文字在给定宽度下会占几行 —— 与 BGRA 的 Wordbreak 断法保持一致:
  在空格处断,单个"词"仍超宽时按字符硬断(CJK 没有空格,靠的就是这条)。

  测量与绘制必须用**同一支已配置好的位图字体**(ABmp),否则算出来的行数
  和画出来的对不上。 }
function TyCountWrappedLines(ABmp: TBGRABitmap; const AText: string;
  AMaxWidth: Integer): Integer;
var
  i, lineW, chW, n: Integer;
  ch: string;
  lastSpace, lineStart: Integer;
  cur: string;
begin
  Result := 1;
  if (AText = '') or (AMaxWidth <= 0) then Exit;
  cur := '';
  i := 1;
  n := Length(AText);
  lineW := 0;
  lastSpace := 0;
  lineStart := 1;
  while i <= n do
  begin
    { 按 UTF-8 字符前进,别把多字节切开。 }
    chW := 1;
    if Byte(AText[i]) >= $C0 then
    begin
      if Byte(AText[i]) >= $F0 then chW := 4
      else if Byte(AText[i]) >= $E0 then chW := 3
      else chW := 2;
    end;
    ch := Copy(AText, i, chW);
    if ch = ' ' then lastSpace := i;

    Inc(lineW, ABmp.TextSize(ch).cx);
    if lineW > AMaxWidth then
    begin
      Inc(Result);
      if lastSpace > lineStart then
      begin
        i := lastSpace + 1;      { 回退到上一个空格处断行 }
        lineStart := i;
        lastSpace := 0;
        lineW := 0;
        Continue;
      end;
      lineStart := i;
      lineW := ABmp.TextSize(ch).cx;
    end;
    Inc(i, chW);
  end;
end;

{ ---- 表头分组 ------------------------------------------------------------- }

constructor TTyGridHeaderGroup.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);
  FAlignment := taCenter;
end;

procedure TTyGridHeaderGroup.Changed;
begin
  if (Collection <> nil) and (Collection is TTyGridHeaderGroups) then
    if Assigned(TTyGridHeaderGroups(Collection).OnChange) then
      TTyGridHeaderGroups(Collection).OnChange(Collection);
end;

procedure TTyGridHeaderGroup.SetText(const AValue: TCaption);
begin
  if FText = AValue then Exit;
  FText := AValue;
  Changed;
end;

procedure TTyGridHeaderGroup.SetFirstCol(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FFirstCol = AValue then Exit;
  FFirstCol := AValue;
  Changed;
end;

procedure TTyGridHeaderGroup.SetLastCol(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FLastCol = AValue then Exit;
  FLastCol := AValue;
  Changed;
end;

{ 改了要通知网格重画(#127)—— 从前直写字段,换级/换对齐都得等下一次别的重画。 }
procedure TTyGridHeaderGroup.SetLevel(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FLevel = AValue then Exit;
  FLevel := AValue;
  Changed;
end;

procedure TTyGridHeaderGroup.SetAlignment(AValue: TAlignment);
begin
  if FAlignment = AValue then Exit;
  FAlignment := AValue;
  Changed;
end;

procedure TTyGridHeaderGroup.Assign(ASource: TPersistent);
begin
  if ASource is TTyGridHeaderGroup then
  begin
    FText := TTyGridHeaderGroup(ASource).Text;
    FFirstCol := TTyGridHeaderGroup(ASource).FirstCol;
    FLastCol := TTyGridHeaderGroup(ASource).LastCol;
    FLevel := TTyGridHeaderGroup(ASource).Level;
    FAlignment := TTyGridHeaderGroup(ASource).Alignment;
    Changed;
  end
  else
    inherited Assign(ASource);
end;

constructor TTyGridHeaderGroups.Create;
begin
  inherited Create(TTyGridHeaderGroup);
end;

function TTyGridHeaderGroups.Add: TTyGridHeaderGroup;
begin
  Result := TTyGridHeaderGroup(inherited Add);
end;

procedure TTyGridHeaderGroups.Update(AItem: TCollectionItem);
begin
  inherited Update(AItem);
  if Assigned(FOnChange) then FOnChange(Self);
end;

function TTyGridHeaderGroups.GroupAt(ALevel, ACol: Integer): TTyGridHeaderGroup;
var
  i: Integer;
  g: TTyGridHeaderGroup;
begin
  Result := nil;
  for i := 0 to Count - 1 do
  begin
    g := TTyGridHeaderGroup(Items[i]);
    if (g.Level = ALevel) and (ACol >= g.FirstCol) and (ACol <= g.LastCol) then
      Exit(g);
  end;
end;

{ ---- #354: dates and group intervals ---------------------------------------- }

{ ISO 8601 as data is written in whatever the locale: yyyy-mm-dd (a month or a day of one or two
  digits), optionally 'T' or a space and hh:nn or hh:nn:ss; spaces around it are ignored.
  1 = it is one and ADate holds it; 0 = it is shaped like one but names no day or no time
  (2026-13-01, 25:00); -1 = it is not shaped like one. }
function TyGridIsoDate(const AText: string; out ADate: TDateTime): Integer;
var
  s: string;
  p, n, y, m, d, hh, nn, ss: Integer;
  t: TDateTime;

  { AMin to AMax digits at p }
  function Num(AMin, AMax: Integer; out AValue: Integer): Boolean;
  var
    start: Integer;
  begin
    start := p;
    AValue := 0;
    while (p <= n) and (s[p] in ['0'..'9']) and (p - start < AMax) do
    begin
      AValue := AValue * 10 + Ord(s[p]) - Ord('0');
      Inc(p);
    end;
    Result := p - start >= AMin;
  end;

  function Take(ACh: Char): Boolean;
  begin
    Result := (p <= n) and (s[p] = ACh);
    if Result then Inc(p);
  end;

begin
  Result := -1;
  ADate := 0;
  s := Trim(AText);
  n := Length(s);
  p := 1;
  if not (Num(4, 4, y) and Take('-') and Num(1, 2, m) and Take('-') and Num(1, 2, d)) then Exit;
  hh := 0;
  nn := 0;
  ss := 0;
  if p <= n then
  begin
    if not (s[p] in ['T', 't', ' ']) then Exit;
    Inc(p);
    if not (Num(1, 2, hh) and Take(':') and Num(2, 2, nn)) then Exit;
    if Take(':') and not Num(2, 2, ss) then Exit;
    if p <= n then Exit;
  end;
  Result := 0;
  if not TryEncodeDate(y, m, d, ADate) then Exit;
  if not TryEncodeTime(hh, nn, ss, 0, t) then Exit;
  ADate := ADate + t;
  Result := 1;
end;

{ A cell's text read as a date, NoDateSentinel when it is none -- the one reading the date sort
  (gskDate) and the date intervals share: ISO 8601 (TyGridIsoDate) whatever the locale, else
  the user's date format (DefaultFormatSettings). A text shaped like ISO that names no date is
  none; it is not read again in the user's format. }
function TyGridDateOf(const AText: string): TDateTime;
begin
  case TyGridIsoDate(AText, Result) of
    1: Exit;
    0: Exit(NoDateSentinel);
  end;
  Result := StrToDateTimeDef(AText, NoDateSentinel);
end;

{ The key a cell's text is grouped by under AInterval: its first character, trimmed and
  upper-cased (a whole UTF-8 character); or 'yyyy', 'yyyy-mm', 'yyyy-mm-dd' of the date it
  holds, which order as text the way the dates do. '' (the blank group) when there is no
  letter or no date. }
function TyGridIntervalKey(AInterval: TTyGridGroupInterval; const AText: string): string;
var
  t: string;
  d: TDateTime;
  y, m, dd: Word;
begin
  case AInterval of
    giFirstLetter:
      begin
        t := Trim(AText);
        if t = '' then Exit('');
        Result := UTF8UpperCase(UTF8Copy(t, 1, 1));
      end;
    giYear, giMonth, giDay:
      begin
        d := TyGridDateOf(AText);
        if d = NoDateSentinel then Exit('');
        DecodeDate(d, y, m, dd);
        case AInterval of
          giYear:  Result := Format('%.4d', [y]);
          giMonth: Result := Format('%.4d-%.2d', [y, m]);
        else
          Result := Format('%.4d-%.2d-%.2d', [y, m, dd]);
        end;
      end;
  else
    Result := AText;
  end;
end;

{ The heading a date interval's key is shown as: the year (rsGridGroupYear), the month in the
  user's language (rsGridGroupMonth) -- date patterns of the group's first day -- or the day
  in the short date format. A key that is not one the interval made is shown as it is. }
function TyGridIntervalCaption(AInterval: TTyGridGroupInterval; const AKey: string): string;
var
  y, m, d: Integer;
  dt: TDateTime;
begin
  Result := AKey;
  y := StrToIntDef(Copy(AKey, 1, 4), -1);
  m := StrToIntDef(Copy(AKey, 6, 2), -1);
  d := StrToIntDef(Copy(AKey, 9, 2), -1);
  try
    case AInterval of
      giYear:
        if (Length(AKey) = 4) and TryEncodeDate(y, 1, 1, dt) then
          Result := FormatDateTime(rsGridGroupYear, dt);
      giMonth:
        if (Length(AKey) = 7) and TryEncodeDate(y, m, 1, dt) then
          Result := FormatDateTime(rsGridGroupMonth, dt);
      giDay:
        if (Length(AKey) = 10) and (y >= 1) and (m >= 1) and (d >= 1)
           and TryEncodeDate(y, m, d, dt) then
          Result := DateToStr(dt);
    end;
  except
    { a translation Format cannot follow is no reason to raise inside a paint }
    on E: Exception do Result := AKey;
  end;
end;

{ ---- TTyGridColumn -------------------------------------------------------- }

constructor TTyGridColumn.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);
  FEditorKind := gekText;
  FAggregate := gagNone;
  FSortKind := gskAuto;
  FMinValue := 0;
  FMaxValue := 100;
  FLayout := tlCenter;      { 与从前写死在 CellAppearance 里的那个值一致 }
  FPickList := TStringList.Create;
  FGroupLevel := 0;            { GroupIndex -1 }
  FGroupDirection := sdAscending;
end;

function TTyGridColumn.GetGroupIndex: Integer;
begin
  Result := FGroupLevel - 1;
end;

function TTyGridColumn.GetGroupable: Boolean;
begin
  Result := not FNotGroupable;
end;

procedure TTyGridColumn.SetGroupable(AValue: Boolean);
begin
  FNotGroupable := not AValue;
end;

procedure TTyGridColumn.SetGroupIndex(AValue: Integer);
var
  g: TTyCustomGrid;
begin
  if AValue < -1 then AValue := -1;
  if FGroupLevel = AValue + 1 then Exit;
  FGroupLevel := AValue + 1;
  { #343: the grid's grouped columns are worked out from the columns again }
  g := nil;
  if (Collection <> nil) and (Collection.Owner is TTyGridHeader) then
    g := TTyGridHeader(Collection.Owner).FGrid;
  if g is TTyCustomStringGrid then TTyCustomStringGrid(g).ColumnGroupingChanged(False);
end;

procedure TTyGridColumn.SetGroupInterval(AValue: TTyGridGroupInterval);
var
  g: TTyCustomGrid;
begin
  if FGroupInterval = AValue then Exit;
  FGroupInterval := AValue;
  { #354: a grouped column's rows are cut by other keys now -- the same columns at the same
    levels, so it is regrouped as a direction change is (the order built again) }
  g := nil;
  if (Collection <> nil) and (Collection.Owner is TTyGridHeader) then
    g := TTyGridHeader(Collection.Owner).FGrid;
  if (FGroupLevel > 0) and (g is TTyCustomStringGrid) then
    TTyCustomStringGrid(g).ColumnGroupingChanged(True);
end;

procedure TTyGridColumn.SetGroupDirection(AValue: TTySortDirection);
var
  g: TTyCustomGrid;
begin
  if FGroupDirection = AValue then Exit;
  FGroupDirection := AValue;
  { #343: a grouped column's level is ordered the other way now }
  g := nil;
  if (Collection <> nil) and (Collection.Owner is TTyGridHeader) then
    g := TTyGridHeader(Collection.Owner).FGrid;
  if (FGroupLevel > 0) and (g is TTyCustomStringGrid) then
    TTyCustomStringGrid(g).ColumnGroupingChanged(True);
end;

destructor TTyGridColumn.Destroy;
var
  g: TTyCustomGrid;
begin
  { #343: a column leaving a grouped grid moves the indexes of the columns after it; the
    grid works its grouped columns out again once the column is gone }
  g := nil;
  if (Collection <> nil) and (Collection.Owner is TTyGridHeader) then
    g := TTyGridHeader(Collection.Owner).FGrid;
  FGoing := True;
  if g is TTyCustomStringGrid then TTyCustomStringGrid(g).GroupColumnGoing;
  FPickList.Free;
  inherited Destroy;
end;

procedure TTyGridColumn.SetPickList(AValue: TStrings);
begin
  FPickList.Assign(AValue);
end;

procedure TTyGridColumn.SetEditorKind(AValue: TTyGridEditorKind);
begin
  FEditorKind := AValue;
  { 一旦被写过就算"显式设过" —— 包括显式写成 gekText。 }
  FUseEditorKind := True;
end;

procedure TTyGridColumn.SetCellDisplay(AValue: TTyGridCellDisplay);
begin
  FCellDisplay := AValue;
  FUseCellDisplay := True;    { 见 SetEditorKind:写过就算设过 }
end;

procedure TTyGridColumn.SetTextColor(AValue: TTyColor);
begin
  if FTextColor = AValue then Exit;
  FTextColor := AValue;
  ColumnChanged;
end;

procedure TTyGridColumn.SetFontStyle(AValue: TFontStyles);
begin
  if FFontStyle = AValue then Exit;
  FFontStyle := AValue;
  ColumnChanged;
end;

procedure TTyGridColumn.SetTitleTextColor(AValue: TTyColor);
begin
  if FTitleTextColor = AValue then Exit;
  FTitleTextColor := AValue;
  ColumnChanged;
end;

procedure TTyGridColumn.SetTitleFontStyle(AValue: TFontStyles);
begin
  if FTitleFontStyle = AValue then Exit;
  FTitleFontStyle := AValue;
  ColumnChanged;
end;

procedure TTyGridColumn.SetColor(AValue: TTyColor);
begin
  if FColor = AValue then Exit;
  FColor := AValue;
  { 列色改了整列都要重画。#170:从前走 Changed(False),而 TTyColumns 没有自己的
    Update,那条通知谁都收不到,运行时改了看不出来。ColumnChanged 走的是改列宽那条链
    (header 的 OnChange)。 }
  ColumnChanged;
end;

procedure TTyGridColumn.SetLayout(AValue: TTextLayout);
begin
  if FLayout = AValue then Exit;
  FLayout := AValue;
  ColumnChanged;   { #170 }
end;

procedure TTyGridColumn.SetSortKind(AValue: TTyGridSortKind);
var
  g: TTyCustomGrid;
begin
  if FSortKind = AValue then Exit;
  FSortKind := AValue;
  { #169:从前直写字段 —— 当前的排序照旧按老办法比,直到下一次点列头。 }
  g := nil;
  if (Collection <> nil) and (Collection.Owner is TTyGridHeader) then
    g := TTyGridHeader(Collection.Owner).FGrid;
  if g is TTyStringGrid then TTyStringGrid(g).ColumnSortKindChanged(Index);
end;

procedure TTyGridColumn.SetAggregate(AValue: TTyGridAggregate);
var
  g: TTyCustomGrid;
begin
  if FAggregate = AValue then Exit;
  FAggregate := AValue;
  { #169:页脚重画;缓存里的数记着它是按什么口径算的,口径一变自己就不作数了。 }
  ColumnChanged;
  { #274: group footers exist only while some column has an aggregate. }
  g := nil;
  if (Collection <> nil) and (Collection.Owner is TTyGridHeader) then
    g := TTyGridHeader(Collection.Owner).FGrid;
  if g is TTyCustomStringGrid then TTyCustomStringGrid(g).AggregatesChanged;
end;

procedure TTyGridColumn.SetAggregateFormat(const AValue: string);
begin
  if FAggregateFormat = AValue then Exit;
  FAggregateFormat := AValue;
  ColumnChanged;    { repaint: the values are kept, only their text changes }
end;

procedure TTyGridColumn.Assign(ASource: TPersistent);
begin
  inherited Assign(ASource);
  if ASource is TTyGridColumn then
  begin
    FColor := TTyGridColumn(ASource).Color;
    FLayout := TTyGridColumn(ASource).Layout;
    FTextColor := TTyGridColumn(ASource).TextColor;            { #488 }
    FFontStyle := TTyGridColumn(ASource).FontStyle;
    FTitleTextColor := TTyGridColumn(ASource).TitleTextColor;
    FTitleFontStyle := TTyGridColumn(ASource).TitleFontStyle;
    FValueChecked := TTyGridColumn(ASource).ValueChecked;
    FValueUnchecked := TTyGridColumn(ASource).ValueUnchecked;
    FEditorKind := TTyGridColumn(ASource).EditorKind;
    FUseEditorKind := TTyGridColumn(ASource).UseEditorKind;
    FReadOnly := TTyGridColumn(ASource).ReadOnly;
    FPickList.Assign(TTyGridColumn(ASource).PickList);
    FAggregate := TTyGridColumn(ASource).Aggregate;
    FAggregateFormat := TTyGridColumn(ASource).AggregateFormat;
    FValidChars := TTyGridColumn(ASource).ValidChars;
    FMaxEditLength := TTyGridColumn(ASource).MaxEditLength;
    FSortKind := TTyGridColumn(ASource).SortKind;
    FMinValue := TTyGridColumn(ASource).MinValue;
    FMaxValue := TTyGridColumn(ASource).MaxValue;
    FEditMask := TTyGridColumn(ASource).EditMask;
    FCharCase := TTyGridColumn(ASource).CharCase;
    FDropDownWidth := TTyGridColumn(ASource).DropDownWidth;
    FCellDisplay := TTyGridColumn(ASource).CellDisplay;
    FUseCellDisplay := TTyGridColumn(ASource).UseCellDisplay;
    FNotGroupable := not TTyGridColumn(ASource).Groupable;     { #345 }
    { #343: through the setters, so the grid regroups (#354: the interval too) }
    GroupInterval := TTyGridColumn(ASource).GroupInterval;
    GroupDirection := TTyGridColumn(ASource).GroupDirection;
    GroupIndex := TTyGridColumn(ASource).GroupIndex;
  end;
end;

{ ---- TTyGridCellAttr / Store ---------------------------------------------- }

constructor TTyGridCellAttr.Create;
begin
  inherited Create;
  ColSpan := 1;
  RowSpan := 1;
  Alignment := taLeftJustify;
end;

function TTyGridCellAttr.IsDefault: Boolean;
begin
  Result := (ColSpan = 1) and (RowSpan = 1)
    and not HasBackground and not HasTextColor
    and not HasAlignment and not HasFontStyle
    and not ReadOnly
    and not HasCellDisplay and (Comment = '')
    { 挂着对象的条目**不是**可回收的默认条目 —— 漏了这一条,
      "涂个底色再清掉"就会连宿主的指针一起被 DropIfDefault 抹了。 }
    and (Obj = nil);
end;

procedure TTyGridCellAttr.Assign(ASrc: TTyGridCellAttr);
begin
  if ASrc = nil then Exit;
  ColSpan := ASrc.ColSpan;           RowSpan := ASrc.RowSpan;
  HasBackground := ASrc.HasBackground; Background := ASrc.Background;
  HasTextColor := ASrc.HasTextColor;   TextColor := ASrc.TextColor;
  HasAlignment := ASrc.HasAlignment;   Alignment := ASrc.Alignment;
  HasFontStyle := ASrc.HasFontStyle;   FontStyle := ASrc.FontStyle;
  ReadOnly := ASrc.ReadOnly;
  HasCellDisplay := ASrc.HasCellDisplay; CellDisplay := ASrc.CellDisplay;
  Comment := ASrc.Comment;
  { 搬家走的就是这一句(MoveEntry / 物理排序 / SwapRows 都调它)——
    漏抄 Obj 的症状是排完序文字换了位置、对象留在原地。 }
  Obj := ASrc.Obj;
end;

procedure TTyGridCellAttr.ResetKeepingObject;
var
  keep: TObject;
begin
  keep := Obj;
  ColSpan := 1;               RowSpan := 1;
  HasBackground := False;     Background := 0;
  HasTextColor := False;      TextColor := 0;
  HasAlignment := False;      Alignment := taLeftJustify;
  HasFontStyle := False;      FontStyle := [];
  ReadOnly := False;
  HasCellDisplay := False;    CellDisplay := gcdText;
  Comment := '';
  Obj := keep;
end;

constructor TTyGridCellAttrStore.Create;
begin
  inherited Create;
  FItems := TStringList.Create;
  FItems.Sorted := True;
  FItems.Duplicates := dupIgnore;
  FItems.OwnsObjects := True;
end;

destructor TTyGridCellAttrStore.Destroy;
begin
  FItems.Free;
  inherited Destroy;
end;

function TTyGridCellAttrStore.Find(const AKey: string): TTyGridCellAttr;
var
  i: Integer;
begin
  i := FItems.IndexOf(AKey);
  if i < 0 then Result := nil else Result := TTyGridCellAttr(FItems.Objects[i]);
end;

procedure TTyGridCellAttrStore.Changing(const AKey: string);
begin
  if Assigned(FOnChanging) then FOnChanging(AKey);
end;

function TTyGridCellAttrStore.Mutate(const AKey: string): TTyGridCellAttr;
begin
  Result := Find(AKey);
  if Result <> nil then Changing(AKey);
end;

function TTyGridCellAttrStore.Ensure(const AKey: string): TTyGridCellAttr;
begin
  { 已存在也要通知 —— 调用方接着就要改它的字段。
    不存在时同样通知:"原本没有这一条"本身就是要恢复的状态。 }
  Changing(AKey);
  Result := EnsureQuiet(AKey);
end;

function TTyGridCellAttrStore.EnsureQuiet(const AKey: string): TTyGridCellAttr;
var
  i: Integer;
begin
  Result := Find(AKey);
  if Result <> nil then Exit;
  Result := TTyGridCellAttr.Create;
  i := FItems.AddObject(AKey, Result);
  { dupIgnore 时重复键不会收下对象 —— 不管的话就是内存泄漏(文本缓存那里踩过)。 }
  if (i < 0) or (FItems.Objects[i] <> Result) then
  begin
    Result.Free;
    if i < 0 then Exit(nil);
    Result := TTyGridCellAttr(FItems.Objects[i]);
  end;
end;

procedure TTyGridCellAttrStore.Remove(const AKey: string);
var
  i: Integer;
begin
  i := FItems.IndexOf(AKey);
  if i < 0 then Exit;                  { 没这一条 —— 没有状态变化,别记 }
  Changing(AKey);
  i := FItems.IndexOf(AKey);           { 通知之后重新定位,别拿着可能过期的下标删 }
  if i >= 0 then FItems.Delete(i);     { OwnsObjects → 顺带释放 }
end;

procedure TTyGridCellAttrStore.DropIfDefault(const AKey: string);
var
  a: TTyGridCellAttr;
  i: Integer;
begin
  a := Find(AKey);
  if (a = nil) or (not a.IsDefault) then Exit;
  { 只是把退化成全默认值的条目回收掉 —— 语义上"全默认值"和"没有这一条"
    是同一个状态,所以**不**发 Changing:调用方在动字段之前已经发过一次了。
    再发一次会把一次操作拆成两条撤销记录,用户按一次 Ctrl+Z 只退回一半。 }
  i := FItems.IndexOf(AKey);
  if i >= 0 then FItems.Delete(i);
end;

procedure TTyGridCellAttrStore.Clear;
begin
  FItems.Clear;
end;

procedure TTyGridCellAttrStore.MoveEntry(const AFrom, ATo: string);
var
  src, dst: TTyGridCellAttr;
begin
  src := Find(AFrom);
  if src = nil then
  begin
    Remove(ATo);      { 源没有属性 → 目标也不该留着旧的 }
    Exit;
  end;
  dst := Ensure(ATo);
  if dst = nil then Exit;
  dst.Assign(src);
  Remove(AFrom);
end;

function TTyGridCellAttrStore.IsEmpty: Boolean;
begin
  Result := FItems.Count = 0;
end;

function TTyGridCellAttrStore.Count: Integer;
begin
  Result := FItems.Count;
end;

procedure TTyGridCellAttrStore.SnapshotKeys(ADest: TStrings);
begin
  ADest.Assign(FItems);
end;

constructor TTyCustomGrid.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  { 网格要接键盘。这行以前只在 TTyStringGrid 里写,于是 TTyDrawGrid 明明 published 了
    `TabStop default True`,构造出来却是 False —— 声明的默认值和实际值对不上,设计器
    还会把 TabStop=False 写进每个 .lfm。焦点也一样收不到:TTyCustomControl.MouseDown
    的点击取焦点是拿 TabStop 当闸门的。放到基类,两个派生网格一起对。 }
  TabStop := True;
  { 让表头造网格自己的列类。 }
  FHeader := TTyGridHeader.Create(ColumnClass, ColumnsClass);
  FHeader.Host := Self;
  TTyGridHeader(FHeader).FGrid := Self;   { #169 }
  FHeader.Columns.NewColumnWidth := @NewColumnWidth;   { #127 }
  FHeader.Columns.ColumnHidden := @ColumnKeptOut;      { #344 }
  FHeader.OnChange := @HeaderChanged;
  FRowCount := 0;
  FDefaultRowHeight := 22;              { fallback; unused while FDefaultRowHeightExplicit=False }
  FDefaultRowHeightExplicit := False;   { follow --row-height (density-aware) until set }
  FDefaultColWidth := 100;              { same shape on the column axis; see GetDefaultColWidth }
  FDefaultColWidthExplicit := False;
  FLastLeftCol := -1;                   { -1 = 还没通知过任何位置 }
  FLastTopRow := -1;
  FFixedCols := 0;
  FFixedRows := 0;
  FFixedRowsBottom := 0;
  FUndoLimit := 100;
  FFixedColsRight := 0;
  FIndicatorWidth := 30;
  FShowIndicator := False;
  FGridLineStyle := glsBoth;
  { **构造函数从来没设过它**,而 ShowFocusCell 与它的 LCL 别名 FocusRectVisible
    都写着 `default True`。于是出厂的网格里焦点格底色是熄的 —— 属性文档说
    "默认开着"、LCL 的 FocusRectVisible 也确实默认 true,只有代码不是。

    两个后果:一是 gsmRow 下看不出光标停在哪一格(那正是这块底色存在的理由);
    二是每一张窗体都会被 TWriter 多写一行 `ShowFocusCell = False` ——
    实际值与 default 子句不符时它必写。
    是 Options 那条 default 断言把它照出来的:goDrawFocusSelected 是它的视图。 }
  FShowFocusCell := True;
  { 只留自己那一半 —— 派生位由 GridLineStyle / Header.Options / ReadOnly /
    SelectionMode / ShowRowNumbers 各自的出厂值现算出来。
    这里若把整个 TyDefaultGridOptions 存进去,FOptions 就多了一份会发霉的副本。 }
  FOptions := TyDefaultGridOptions - TyGridDerivedOptions;
  FHeaderGroups := TTyGridHeaderGroups.Create;
  FHeaderGroups.OnChange := @HeaderGroupsChanged;
  FGroupHeaderHeight := 22;
  FGridLineWidth := 1;
  FHoverCol := -1;
  FHoverRow := -1;
  FHoverHeaderCol := -1;
  FPressedHeaderCol := -1;
  FPressedBtnCol := -1;
  FPressedBtnRow := -1;
  FResizeRow := -1;
  FRowHeights := TStringList.Create;
  FRowHeights.Sorted := True;
  FRowHeights.Duplicates := dupIgnore;
  FTextCache := TStringList.Create;
  FTextCache.Sorted := True;          { 排序 → IndexOf 走二分 }
  FTextCache.Duplicates := dupIgnore;
  FTextCache.OwnsObjects := True;
  FTextCachePixelBudget := 32 * 1024 * 1024;
  FShowFooter := False;
  FFooterHeight := 24;
  FScrollX := 0;
  FScrollY := 0;
  FDragCol := -1;
  FDragRow := -1;
  FResizeCol := -1;
  FScrollBarAutoHide := sbahDefault;   { 与 published 的 default 一致;两条条在下面才建,所以要先于它们 }

  { 两条内嵌滚动条。csNoDesignVisible:内部子控件不该出现在设计器的对象树里。
    TabStop:=False:独立摆放的 TTyScrollBar 是可聚焦的(它自己有方向键/翻页键),但
    嵌在网格里的这两条不能是 —— 否则拖滚动条会把焦点从网格身上抢走,网格随即失去
    焦点环和方向键导航,Tab 也会在一个网格里停三次。 }
  FVScroll := TTyScrollBar.Create(Self);
  FVScroll.Parent := Self;
  FVScroll.Kind := tyControls.ScrollBar.sbVertical;   { Forms has one too }
  FVScroll.TabStop := False;
  FVScroll.AnimationsEnabled := False;
  { 这里读的必然是刚赋的 sbahDefault(谁也没机会先设属性),写它是为了这一行
    跟 ListBox/Memo 那两个惰性宿主长得一样:哪天这两条改成惰性建,值不会悄悄丢。 }
  FVScroll.AutoHide := FScrollBarAutoHide;
  FVScroll.OnChange := @VScrollChange;
  FVScroll.OnScroll := @VScrollScroll;   { #168 }
  FVScroll.ControlStyle := FVScroll.ControlStyle + [csNoDesignVisible];
  FVScroll.Visible := False;

  FHScroll := TTyScrollBar.Create(Self);
  FHScroll.Parent := Self;
  FHScroll.Kind := tyControls.ScrollBar.sbHorizontal;
  FHScroll.TabStop := False;
  FHScroll.AnimationsEnabled := False;
  FHScroll.AutoHide := FScrollBarAutoHide;   { 同上 }
  FHScroll.OnChange := @HScrollChange;
  FHScroll.ControlStyle := FHScroll.ControlStyle + [csNoDesignVisible];
  FHScroll.Visible := False;
end;

procedure TTyCustomGrid.CalculatePreferredSize(var PreferredWidth, PreferredHeight: Integer;
  WithThemeSpace: Boolean);
begin
  { No natural size, as LCL's own has none: 0 x 0 keeps the bounds, where TWinControl would
    otherwise size the control to its internal scroll bars or editor. }
  PreferredWidth := 0;
  PreferredHeight := 0;
end;

destructor TTyCustomGrid.Destroy;
begin
  { 先摘监听再释放:否则析构过程中列集合的变更会回调到半毁的控件上。 }
  FHeader.OnChange := nil;
  FHeader.Free;
  FTextCache.Free;      { OwnsObjects → 顺带释放缓存的位图 }
  FSurface.Free;
  FBgTile.Free;
  FRowHeights.Free;
  FHeaderGroups.Free;
  inherited Destroy;
end;

function TTyCustomGrid.GetStyleTypeKey: string;
begin
  { 自己的 typeKey,绝不借用树/列表的键 —— 借来的键在外观主题层够不着,
    而且改它会波及那些控件。 }
  Result := 'TyGrid';
end;

function TTyCustomGrid.Dpi: Integer;
begin
  Result := Font.PixelsPerInch;
  if Result <= 0 then Result := 96;
end;

function TTyCustomGrid.ScaleI(AValue: Integer): Integer;
begin
  Result := MulDiv(AValue, Dpi, 96);
end;

function TTyCustomGrid.UnscaleI(AValue: Integer): Integer;
begin
  Result := MulDiv(AValue, 96, Dpi);
end;

procedure TTyCustomGrid.HeaderChanged(Sender: TObject);
begin
  InvalidateColumnCache;   { 列宽/列数/可见性变了 → 列几何缓存作废 }
  UpdateScrollBars;   { 列宽/列数变了,横向内容量随之变 }
  Invalidate;
  DoHeaderChanged;
end;

procedure TTyCustomGrid.DoHeaderChanged;
begin
end;

function TTyCustomGrid.NewColumnWidth: Integer;
begin
  if csLoading in ComponentState then Exit(0);
  Result := GetDefaultColWidth;
end;


procedure TTyCustomGrid.SetHeader(AValue: TTyGridHeader);
begin
  FHeader.Assign(AValue);
end;

procedure TTyCustomGrid.SetRowCount(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FRowCount = AValue then Exit;
  { 行数变化也是可撤销的一步 —— 删行时单元格的搬移会自己被记下来(它们走 Cells[]),
    但行数不走那条路,得单独记一笔,否则撤销完剩一张缺了一行的表。 }
  BeginUpdate;      { 行数 + 越界状态的清理算**一条** }
  try
    RecordRowCountUndo(FRowCount);
    { 缩小时先把越界的按行状态清掉(在 FRowCount 变小**之前**,那时它们还在范围内)。 }
    if AValue < FRowCount then TrimRowStateTo(AValue);
    FRowCount := AValue;
  finally
    EndUpdate;
  end;
  InvalidateGridOrder;
  UpdateScrollBars;
  Invalidate;
end;

{ Effective default row height: an explicit set wins; otherwise follow the theme's
  --row-height token (density pack raises it for modern). Resolved live so toggling
  Controller.Density re-heights every row on the next layout. }
function TTyCustomGrid.GetDefaultRowHeight: Integer;
begin
  if FDefaultRowHeightExplicit then
    Result := FDefaultRowHeight
  else
    Result := ActiveController.Metric('--row-height', 22);
end;

procedure TTyCustomGrid.SetDefaultRowHeight(AValue: Integer);
begin
  if AValue < 1 then AValue := 1;
  FDefaultRowHeightExplicit := True;   { the host meant to pin it, even at the fallback value }
  if FDefaultRowHeight = AValue then Exit;
  FDefaultRowHeight := AValue;
  { #170:有一行有了自己的行高之后,行位置走缓存 —— 默认行高变了缓存也得作废,
    否则其余各行还按旧高度排。 }
  InvalidateRowMetrics;
  UpdateScrollBars;
  Invalidate;
end;

function TTyCustomGrid.GetGridWidth: Integer;
begin
  Result := ContentWidthPx;
end;

function TTyCustomGrid.GetGridHeight: Integer;
begin
  Result := ContentHeightPx;
end;

procedure TTyCustomGrid.SetAutoFillColumns(AValue: Boolean);
begin
  if FAutoFillColumns = AValue then Exit;
  FAutoFillColumns := AValue;
  { 立刻铺一次 —— 不然打开这个开关之后要等到下一次 Resize 才看得出效果,
    在设计器里就表现为"勾了没反应"。 }
  UpdateScrollBars;
  Invalidate;
end;

function TTyCustomGrid.GetDefaultColWidth: Integer;
begin
  { 与 GetDefaultRowHeight 一模一样的形状:没被钉住就跟着主题走。
    主题里没有 --column-width 时答 100 —— 正是 TTyColumn.Width 的 default。 }
  if FDefaultColWidthExplicit then
    Result := FDefaultColWidth
  else
    Result := ActiveController.Metric('--column-width', 100);
end;

procedure TTyCustomGrid.SetDefaultColWidth(AValue: Integer);
begin
  if AValue < 1 then AValue := 1;
  FDefaultColWidthExplicit := True;   { 写过就算钉住,哪怕写的正好是回落值 }
  if FDefaultColWidth = AValue then Exit;
  FDefaultColWidth := AValue;
end;

function TTyCustomGrid.GetColCount: Integer;
begin
  Result := FHeader.Columns.Count;
end;

procedure TTyCustomGrid.SetColCount(AValue: Integer);
var
  c: TTyColumn;
begin
  if AValue < 0 then AValue := 0;
  if AValue = FHeader.Columns.Count then Exit;
  FHeader.Columns.BeginUpdate;
  try
    while FHeader.Columns.Count > AValue do FHeader.Columns.Delete(FHeader.Columns.Count - 1);
    while FHeader.Columns.Count < AValue do
    begin
      c := FHeader.Columns.Add;
      c.Width := GetDefaultColWidth;
    end;
  finally
    FHeader.Columns.EndUpdate;
  end;
  Invalidate;
end;

function TTyCustomGrid.GetColWidths(ACol: Integer): Integer;
begin
  if (ACol < 0) or (ACol >= FHeader.Columns.Count) then Exit(0);
  Result := FHeader.Columns.Items[ACol].Width;
end;

procedure TTyCustomGrid.SetColWidths(ACol, AValue: Integer);
begin
  if (ACol < 0) or (ACol >= FHeader.Columns.Count) then Exit;
  { 网格级的上下限先钳 —— 与拖动改宽那条路(MouseMove 的 FResizeCol 分支)用的是
    同两行,列自己的 MinWidth/MaxWidth 随后在 TTyColumn.SetWidth 里再钳一次。
    两条路必须同规则,否则"手拖到 60 是下限、代码写 10 却进去了"。 }
  if (FMinColWidth > 0) and (AValue < FMinColWidth) then AValue := FMinColWidth;
  if (FMaxColWidth > 0) and (AValue > FMaxColWidth) then AValue := FMaxColWidth;
  if FHeader.Columns.Items[ACol].Width = AValue then Exit;
  FHeader.Columns.Items[ACol].Width := AValue;
  UpdateScrollBars;
  Invalidate;
end;

procedure TTyCustomGrid.SetFixedCols(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FFixedCols = AValue then Exit;
  FFixedCols := AValue;
  InvalidateColumnCache;   { 屏幕次序先按冻结带分(#111) }
  Invalidate;
end;

function TTyCustomGrid.FrozenBottomPx: Integer;
var
  i, n: Integer;
begin
  Result := 0;
  n := FFixedRowsBottom;
  if n <= 0 then Exit;
  if n > DisplayRowCount - FFixedRows then n := DisplayRowCount - FFixedRows;
  if n <= 0 then Exit;
  { i 是**显示位置** —— 带子里装的是哪几行数据由显示序说了算。 }
  for i := DisplayRowCount - n to DisplayRowCount - 1 do
    Inc(Result, ScaleI(RowHeightOfDisplay(i)));
end;

function TTyCustomGrid.EffectiveFixedColsRight: Integer;
begin
  Result := FFixedColsRight;
  if Result < 0 then Result := 0;
  { 左固定列优先 —— 同一列不能既钉左又钉右。 }
  if Result > FHeader.Columns.Count - FFixedCols then
    Result := FHeader.Columns.Count - FFixedCols;
  if Result < 0 then Result := 0;
end;

function TTyCustomGrid.FrozenRightPx: Integer;
var
  i, n: Integer;
begin
  Result := 0;
  n := EffectiveFixedColsRight;
  if n <= 0 then Exit;
  if not FColCacheValid then BuildColumnCache;
  for i := FHeader.Columns.Count - n to FHeader.Columns.Count - 1 do
    if i < Length(FColWidthPx) then Inc(Result, FColWidthPx[i]);
end;

procedure TTyCustomGrid.SetFixedColsRight(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FFixedColsRight = AValue then Exit;
  FFixedColsRight := AValue;
  InvalidateColumnCache;
  UpdateScrollBars;
  Invalidate;
end;

procedure TTyCustomGrid.SetFixedRowsBottom(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FFixedRowsBottom = AValue then Exit;
  FFixedRowsBottom := AValue;
  UpdateScrollBars;
  Invalidate;
end;

procedure TTyCustomGrid.SetFixedRows(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FFixedRows = AValue then Exit;
  FFixedRows := AValue;
  UpdateScrollBars;   { #170:滚动范围跟着变 }
  Invalidate;
end;

procedure TTyCustomGrid.SetIndicatorWidth(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FIndicatorWidth = AValue then Exit;
  FIndicatorWidth := AValue;
  InvalidateColumnCache;   { 行头槽宽度进了每列的基准左缘 }
  UpdateScrollBars;        { #127: 横向内容量随之变 }
  Invalidate;
end;

procedure TTyCustomGrid.SetShowIndicator(AValue: Boolean);
begin
  if FShowIndicator = AValue then Exit;
  FShowIndicator := AValue;
  InvalidateColumnCache;
  UpdateScrollBars;        { #127: the slot is part of how wide the content is }
  Invalidate;
end;

function TTyCustomGrid.FrozenWidthPx: Integer;
var
  n, i, logical: Integer;
  c: TTyColumn;
begin
  logical := 0;
  if FShowIndicator then Inc(logical, FIndicatorWidth);

  { 固定列数可能被设得比实际列数还多(设计期先设 FixedCols 再加列很常见),
    按实际列数封顶,别越界求和。 }
  n := FFixedCols;
  if n > FHeader.Columns.Count then n := FHeader.Columns.Count;
  for i := 0 to n - 1 do
  begin
    c := TTyColumn(FHeader.Columns.Items[i]);
    if FHeader.Columns.Shown(c) then   { #344 }
      Inc(logical, c.Width);
  end;

  Result := ScaleI(logical);
end;

function TTyCustomGrid.FrozenHeightPx: Integer;
var
  i, px: Integer;
begin
  px := HeaderTopPx;      { #345: the grouping panel, above everything }
  if hoVisible in FHeader.Options then Inc(px, HeaderHeightPx);
  { 分组带也在上冻结带里 —— 漏了它固定行和正文都会往上顶,压住分组标题。 }
  Inc(px, GroupBandHeightPx);
  { 内嵌筛选行同理:它钉在列头之下、不随滚动。 }
  Inc(px, FilterRowHeightPx);
  { 逐行累加真实高度(而非 行数×默认行高)—— 可变行高时固定行也可能各不相同。
    i 是**显示位置**:冻结带里钉的是显示序最前的那几行,不是数据行 0..n。 }
  for i := 0 to FFixedRows - 1 do
    Inc(px, ScaleI(RowHeightOfDisplay(i)));
  Result := px;
end;

procedure TTyCustomGrid.SetShowGridLines(AValue: Boolean);
begin
  { 布尔别名:开 = 两轴都画,关 = 都不画。 }
  if AValue then SetGridLineStyle(glsBoth) else SetGridLineStyle(glsNone);
  Exit;
  Invalidate;
end;

function TTyCustomGrid.ViewportW: Integer;
begin
  Result := ClientWidth;
  if (FVScroll <> nil) and FVScroll.Visible then Dec(Result, FVScroll.Width);
  if Result < 0 then Result := 0;
end;

function TTyCustomGrid.ViewportH: Integer;
begin
  Result := ClientHeight;
  if (FHScroll <> nil) and FHScroll.Visible then Dec(Result, FHScroll.Height);
  { 汇总带钉在底部、不滚动 —— 从视口里扣掉,否则最后一行会钻到它底下。 }
  Dec(Result, FooterHeightPx);
  if Result < 0 then Result := 0;
end;

procedure TTyCustomGrid.VScrollChange(Sender: TObject);
begin
  if FSyncingScroll then Exit;
  DoVScroll(FVScroll.Position);
end;

procedure TTyCustomGrid.DoVScroll(APosition: Integer);
begin
  ScrollY := APosition;   { 走收口点,拿到脏区重绘 }
end;

function TTyCustomGrid.ColumnClass: TTyGridColumnClass;
begin
  Result := TTyGridColumn;
end;

function TTyCustomGrid.ColumnsClass: TTyColumnsClass;
begin
  Result := TTyColumns;
end;

procedure TTyCustomGrid.VScrollScroll(Sender: TObject; ScrollCode: TScrollCode; var ScrollPos: Integer);
begin
  { #168:拖纵向滑块的过程(scTrack)与收尾(scEndScroll)交给 ThumbTracking —— 字符串网格
    在那里问宿主要提示文字(OnScrollHint),从前那个钩子没有调用点。 }
  case ScrollCode of
    scTrack:     ThumbTracking(True, ScrollPos);
    scEndScroll: ThumbTracking(False, ScrollPos);
  end;
end;

procedure TTyCustomGrid.ThumbTracking(AActive: Boolean; APos: Integer);
begin
end;

procedure TTyCustomGrid.HScrollChange(Sender: TObject);
begin
  if FSyncingScroll then Exit;
  { 走收口点 SetScrollX,不再直接写 FScrollX —— 直接写会绕过钳制,也绕过
    OnTopLeftChanged,于是"用滚轮滚会发事件、拖横向滑块不发"。纵向那一侧的
    同一个 bug 在 SetScrollY 的注释里记着。
    回弹不用担心:SetScrollX -> SyncScrollBars 期间 FSyncingScroll 为真,
    再进到这里第一行就退出去了。 }
  ScrollX := FHScroll.Position;
end;

procedure TTyCustomGrid.NoteHostHover(AHovered: Boolean);
begin
  { **两条都要告诉**——转发只写一半是本库反复出过的那种故障。
    两条都从构造函数起就存在，nil 判断是防御。 }
  if FVScroll <> nil then FVScroll.SetHostHovered(AHovered);
  if FHScroll <> nil then FHScroll.SetHostHovered(AHovered);
end;

procedure TTyCustomGrid.MouseEnter;
begin
  { 必须 inherited：吞掉 LCL 那层的 hover 状态是本库出过好几次的故障。 }
  inherited MouseEnter;
  NoteHostHover(True);
end;

procedure TTyCustomGrid.MouseLeave;
begin
  inherited MouseLeave;
  { 只是起倒计时，不当场隐藏：指针从单元格挪到条上时这里也会走一趟。 }
  NoteHostHover(False);
end;

procedure TTyCustomGrid.SetScrollBarAutoHide(const AValue: TTyScrollBarAutoHide);
begin
  if FScrollBarAutoHide = AValue then Exit;
  FScrollBarAutoHide := AValue;
  { 两条条在构造函数里就建好了,所以这里的 nil 判断只是防御 —— 真正把值
    送出去的就是这两句。 }
  if FVScroll <> nil then FVScroll.AutoHide := AValue;
  if FHScroll <> nil then FHScroll.AutoHide := AValue;
end;

procedure TTyCustomGrid.Resize;
begin
  inherited Resize;
  { #155:coAutoSpring 的列分掉宽度的变化 —— DistributeSpring 从前没有调用点。
    AutoFillColumns 开着时整行由它铺满,弹簧就不再插手。 }
  if not FAutoFillColumns and not (csLoading in ComponentState) then
    FHeader.Columns.SpringTo(UnscaleI(ClientWidth), FSpringW);
  UpdateScrollBars;
end;

procedure TTyCustomGrid.Loaded;
begin
  inherited Loaded;
  FSpringW := UnscaleI(ClientWidth);   { #155:读进来的列宽是按这个宽度定的 }
end;

const
  { #347: the tree column's tokens the published tree properties are views of }
  TyGridTreeLinesToken    = '--grid-tree-lines';
  TyGridTreeExpanderToken = '--grid-tree-expander';
  TyGridTreeRootToken     = '--grid-tree-root';
  TyGridTreeButtonsToken  = '--grid-tree-buttons';
  TyGridTreeLinesWords: array[TTyGridTreeLines] of string =
    ('', 'none', 'guides', 'classic');
  TyGridTreeExpanderWords: array[TTyGridTreeExpander] of string =
    ('', 'chevron', 'plus-minus');

{ #347. The lines a word of --grid-tree-lines names; any other word, and none, tlTheme. }
function TyGridTreeLinesOf(const AText: string): TTyGridTreeLines;
var
  v: TTyGridTreeLines;
begin
  for v := Succ(tlTheme) to High(TTyGridTreeLines) do
    if SameText(Trim(AText), TyGridTreeLinesWords[v]) then Exit(v);
  Result := tlTheme;
end;

{ #347. The expander a word of --grid-tree-expander names; any other word, teTheme. }
function TyGridTreeExpanderOf(const AText: string): TTyGridTreeExpander;
var
  v: TTyGridTreeExpander;
begin
  for v := Succ(teTheme) to High(TTyGridTreeExpander) do
    if SameText(Trim(AText), TyGridTreeExpanderWords[v]) then Exit(v);
  Result := teTheme;
end;

procedure TTyCustomGrid.StyleLayoutChanged;
var
  flat: Boolean;
begin
  inherited StyleLayoutChanged;
  flat := Trim(StyleToken(TyGridTreeRootToken, '1')) = '0';
  if flat = FTreeRootFlat then Exit;
  FTreeRootFlat := flat;
  if FTreeColumn < 0 then Exit;
  { a root's collapsed flag counts in the order again, or no longer }
  InvalidateGridOrder;
  UpdateScrollBars;
  Invalidate;
end;

function TTyCustomGrid.TreeRootFlat: Boolean;
begin
  Result := FTreeRootFlat;
end;

procedure TTyCustomGrid.EditorFollowCell;
begin
end;

procedure TTyCustomGrid.HeaderSectionClicked(ACol: Integer);
begin
end;

procedure TTyCustomGrid.ColumnSized(ACol: Integer);
begin
end;

procedure TTyCustomGrid.ColumnMoved(AFromPos, AToPos: Integer);
begin
end;

procedure TTyCustomGrid.SyncScrollBars;
begin
  { **这里原来有一句 `if (FVScroll = nil) or (FHScroll = nil) then Exit`,量过之后删的。**

    两个字段能是 nil 的窗口只有一个:构造函数里,两条条是**最末尾**才建的,而在它们
    之前构造函数已经跑了一大段(FHeader.OnChange、FRowCount、各种默认值)。除此之外
    再无窗口 —— 网格没有为这两条写 Notification,析构里也不置 nil。所以析构之后它们是
    **野指针而不是 nil**,判空在那边一点忙都帮不上;那一侧真正的护栏是
    UpdateScrollBars 头上的 csDestroying(而 SyncScrollBars 够不着析构:它只有
    SetScrollX / SetScrollY 两个调用者,TTyScrollBar 的析构不发 OnChange)。

    实测(tests/test.grid.pas 的 TTyGridScrollBarNilWindowTest):拿一个把两个方法都
    覆写掉的探针网格去数,**整个构造过程中这两个方法各进了 0 次** —— 挂 Parent 那一下
    LCL 因为网格自己还没有 Parent 和句柄而把对齐整个推迟了(AutoSizeDelayed)。同一个
    探针在随后的完整生命周期里数到 UpdateScrollBars 27 次、SyncScrollBars 3 次,
    带 nil 的 0 次。留着就是一条永远走不到、也没法让它变红的分支。

    真要有人在 `FHeader.OnChange := @HeaderChanged` 与
    `FVScroll := TTyScrollBar.Create(Self)` 之间插一句会碰表头/行数的代码
    (HeaderChanged / SetRowCount 都通向 UpdateScrollBars),窗口就活了 —— 那时探针
    那条测试先红,而修法是把两条滚动条挪到构造函数**前面**去,不是在这里补 nil。
    同一段推理见 GetOptions 里 goThumbTracking 那一行(30da2e0)。 }
  if FSyncingScroll then Exit;      { 正在由 UpdateScrollBars 推值,别自己撞自己 }
  FSyncingScroll := True;
  try
    { **落位,不缓动** —— 这里是"网格已经滚过去了,把结果同步给滑块"。
      走普通的 Position 赋值会触发缓动,滑块要慢半拍才追上内容。 }
    if FVScroll.Visible and not FVScroll.Dragging then
      FVScroll.SetPositionSnapped(FScrollY);
    if FHScroll.Visible and not FHScroll.Dragging then
      FHScroll.SetPositionSnapped(FScrollX);
  finally
    FSyncingScroll := False;
  end;
end;

{ 选区"活跃"= 控件有焦点。抽成一个可覆写的方法而不是直接读 Focused:
  无头测试里控件永远拿不到真焦点,不留这个座就没法测。 }
function TTyCustomGrid.SelectionIsActive: Boolean;
begin
  Result := Focused;
end;

procedure TTyCustomGrid.SetHeaderWordWrap(AValue: Boolean);
begin
  if FHeaderWordWrap = AValue then Exit;
  FHeaderWordWrap := AValue;
  InvalidateSurface;
  Realign;
  Invalidate;
end;

procedure TTyCustomGrid.SetHeaderAutoHeight(AValue: Boolean);
begin
  if FHeaderAutoHeight = AValue then Exit;
  FHeaderAutoHeight := AValue;
  InvalidateSurface;
  UpdateScrollBars;
  Invalidate;
end;

procedure TTyCustomGrid.SetShowFocusCell(AValue: Boolean);
begin
  if FShowFocusCell = AValue then Exit;
  FShowFocusCell := AValue;
  ResetCellStyleCache;      { 外观缓存里有焦点格那一格 }
  InvalidateSurface;
  Invalidate;
end;

{ ---- Options:一半是存储,一半是别处状态的视图 ---- }

{ 派生位现读现算,**永远不从 FOptions 取** —— 那是这个属性不会说谎的全部原因。 }
function TTyCustomGrid.GetOptions: TTyGridOptions;
begin
  Result := FOptions - TyGridDerivedOptions;   { 防御:存储侧不该沾派生位 }
  if FGridLineStyle in [glsVertical, glsBoth]   then Include(Result, goVertLine);
  if FGridLineStyle in [glsHorizontal, glsBoth] then Include(Result, goHorzLine);
  if FShowFocusCell                             then Include(Result, goDrawFocusSelected);
  if FShowRowNumbers                            then Include(Result, goFixedRowNumbering);
  if hoColumnResize in FHeader.Options          then Include(Result, goColSizing);
  if hoDrag         in FHeader.Options          then Include(Result, goColMoving);
  if hoHotTrack     in FHeader.Options          then Include(Result, goHeaderHotTracking);
  if GetOptEditing                              then Include(Result, goEditing);
  if GetOptRowSelect                            then Include(Result, goRowSelect);
  { **这里不加 nil 判断,是量过的,不是忘了。** 两条滚动条确实是构造函数
    **最末尾**才建的(其余派生位读的 FHeader/FGridLineStyle/FShowFocusCell 都在
    开头),所以"构造到一半有人读 Options"这个窗口理论上存在;而 SyncScrollBars
    与 UpdateScrollBars 里那两句 `if (FVScroll = nil) ... then Exit` 看着像证据。
    实测**不成立**:拿一个覆写 UpdateScrollBars 的探针网格去数,构造全程一次
    都没有在 nil 状态下进去过 —— 挂 Parent 那一下 LCL 因为网格自己还没有 Parent
    和句柄而把对齐整个推迟了(AutoSizeDelayed)。加了判断就是一条永远走不到、
    也没法让它变红的分支。
    后话:那两句"看着像证据"的判空后来也各自量过,同样进不去,已经删掉 ——
    完整测量记在 SyncScrollBars 的实现处。所以现在这三处是一条推理,不是三条。
    真要有人在构造函数里 `FHeader.OnChange := @HeaderChanged` 与
    `FVScroll := TTyScrollBar.Create(Self)` 之间插一句会碰表头/行数的代码
    (HeaderChanged / SetRowCount 都通向 UpdateScrollBars),这个窗口才会活过来
    —— 那时这一行会 AV,而修法是把两条滚动条挪到构造函数前面去,不是在这里补 nil。 }
  if FVScroll.LiveTracking                      then Include(Result, goThumbTracking);
end;

procedure TTyCustomGrid.SetOptions(AValue: TTyGridOptions);
var
  cur: TTyGridOptions;
  ls: TTyGridLineStyle;
  ho: TTyHeaderOptions;
begin
  cur := GetOptions;
  if cur = AValue then Exit;

  { 自己那一半直接换。 }
  FOptions := AValue - TyGridDerivedOptions;

  { 派生那一半:**只在这一位真的翻了的时候才写回去**。

    这个 `if` 不是省一次赋值那么简单,它是三态属性的救命绳:
    SelectionMode 有 gsmCell/gsmRow/gsmColumn 三态,而 goRowSelect 只有两态。
    无条件写回的话,一次 `Options := Options`(设计器每次流式化都会做的事)
    就会把 gsmColumn 压成 gsmCell —— 用户设的"按列选"莫名其妙变回按格选。
    改成"翻位才写"之后,goRowSelect 那一位在 gsmColumn 下读出来是 False、
    写进去也是 False,没翻,于是 gsmColumn 原封不动。 }
  if ((goVertLine in cur) <> (goVertLine in AValue))
     or ((goHorzLine in cur) <> (goHorzLine in AValue)) then
  begin
    { 两位 → 四态,双射,不丢信息。 }
    if (goVertLine in AValue) and (goHorzLine in AValue) then ls := glsBoth
    else if goVertLine in AValue then ls := glsVertical
    else if goHorzLine in AValue then ls := glsHorizontal
    else ls := glsNone;
    SetGridLineStyle(ls);
  end;

  if (goDrawFocusSelected in cur) <> (goDrawFocusSelected in AValue) then
    SetShowFocusCell(goDrawFocusSelected in AValue);

  if (goFixedRowNumbering in cur) <> (goFixedRowNumbering in AValue) then
    SetShowRowNumbers(goFixedRowNumbering in AValue);

  ho := FHeader.Options;
  if (goColSizing in cur) <> (goColSizing in AValue) then
    if goColSizing in AValue then Include(ho, hoColumnResize)
    else Exclude(ho, hoColumnResize);
  if (goColMoving in cur) <> (goColMoving in AValue) then
    if goColMoving in AValue then Include(ho, hoDrag) else Exclude(ho, hoDrag);
  if (goHeaderHotTracking in cur) <> (goHeaderHotTracking in AValue) then
    if goHeaderHotTracking in AValue then Include(ho, hoHotTrack)
    else Exclude(ho, hoHotTrack);
  { 一次写回去,不是三次 —— TTyHeader.SetOptions 每次都会重排/重画。 }
  if ho <> FHeader.Options then FHeader.Options := ho;

  if (goEditing in cur) <> (goEditing in AValue) then
    SetOptEditing(goEditing in AValue);
  if (goRowSelect in cur) <> (goRowSelect in AValue) then
    SetOptRowSelect(goRowSelect in AValue);

  { **两条都要写。** 只写纵向的那条,横向拖动照样实时提交 —— 一个属性只生效
    一半,比根本没有它更坏,因为用户会以为自己已经关掉了。
    这一位同样只在**真的翻了**的时候才写(与上面那些派生位同一条规矩):
    无条件写回会让每一次流式化的 `Options := Options` 都去碰两条滚动条,
    而宿主完全可以绕过 Options 直接设 `VScrollBar.LiveTracking` —— 那份设置
    会被下一次空写抹掉。 }
  if (goThumbTracking in cur) <> (goThumbTracking in AValue) then
  begin
    FVScroll.LiveTracking := goThumbTracking in AValue;
    FHScroll.LiveTracking := goThumbTracking in AValue;
  end;

  { 自己存的那一半里有影响外观的(goCellEllipsis / goRowHighlight),
    而上面那些具名 setter 只在自己翻位时才重画 —— 所以这里补一次。

    **两级缓存都要掀,少掀一级就是一个只在换肤时才现形的 bug**:
    整行高亮进的是外观缓存(ResetCellStyleCache),而省略号进的是**文字位图**
    缓存 —— 那个缓存的键里只有文字、宽高、颜色,没有"当时截没截断"。
    只掀外观缓存的话,关掉 goCellEllipsis 之后每一格还是从缓存里取出那张
    带"…"的旧位图,属性看着生效了、屏幕上一个字没变。 }
  ResetCellStyleCache;
  ClearTextCache;
  InvalidateSurface;
  Invalidate;
  OptionsChanged;   { #462 }
end;

procedure TTyCustomGrid.OptionsChanged;
begin
end;

{ 基类没有 ReadOnly / SelectionMode 这两个概念,答的是**基类的事实**:
  永远可编辑、永远按格选。写进去是空操作 —— 假装存下来才是说谎。 }
function TTyCustomGrid.GetOptEditing: Boolean;
begin
  Result := True;
end;

procedure TTyCustomGrid.SetOptEditing(AValue: Boolean);
begin
  { 基类无处安放。 }
end;

function TTyCustomGrid.GetOptRowSelect: Boolean;
begin
  Result := False;
end;

procedure TTyCustomGrid.SetOptRowSelect(AValue: Boolean);
begin
  { 基类无处安放。 }
end;

procedure TTyCustomGrid.KeepCursorVisible;
begin
  { 基类没有光标。 }
end;

procedure TTyCustomGrid.SetHideSelectionWhenInactive(AValue: Boolean);
begin
  if FHideSelectionWhenInactive = AValue then Exit;
  FHideSelectionWhenInactive := AValue;
  ResetCellStyleCache;
  InvalidateSurface;
  Invalidate;
end;

procedure TTyCustomGrid.SetVertScrollBarMode(AValue: TTyGridScrollBarMode);
begin
  if FVertScrollBarMode = AValue then Exit;
  FVertScrollBarMode := AValue;
  UpdateScrollBars;
  Invalidate;
end;

procedure TTyCustomGrid.SetHorzScrollBarMode(AValue: TTyGridScrollBarMode);
begin
  if FHorzScrollBarMode = AValue then Exit;
  FHorzScrollBarMode := AValue;
  UpdateScrollBars;
  Invalidate;
end;

procedure TTyCustomGrid.SetBackgroundBitmap(AValue: TBGRABitmap);
begin
  if FBackgroundBitmap = AValue then Exit;
  FBackgroundBitmap := AValue;
  InvalidateSurface;      { 背景变了,持久表面上那一帧作废 }
  Invalidate;
end;

procedure TTyCustomGrid.SetBackgroundMode(AValue: TTyGridBackgroundMode);
begin
  if FBackgroundMode = AValue then Exit;
  FBackgroundMode := AValue;
  InvalidateSurface;
  Invalidate;
end;

procedure TTyCustomGrid.SetBackgroundScope(AValue: TTyGridBackgroundScope);
begin
  if FBackgroundScope = AValue then Exit;
  FBackgroundScope := AValue;
  InvalidateSurface;
  Invalidate;
end;

function TTyCustomGrid.ScrollBarFrameStyle: TTyStyleSet;
begin
  Result := CurrentStyle;   // RenderTo's DrawFrame uses exactly this
end;

function TTyCustomGrid.EmbedsScrollBar(ABar: TTyScrollBar): Boolean;
begin
  Result := (ABar = FVScroll) or (ABar = FHScroll);
end;

procedure TTyCustomGrid.UpdateScrollBars;
var
  sb, vw, vh, pass, bodyH, bodyW, maxV, maxH: Integer;
  needV, needH: Boolean;
begin
  { csDestroying 留着,判空删了 —— 两句看着像一对,实际管的是**两件事**。
    析构那一侧:两个字段那时是野指针而不是 nil,判空救不了,csDestroying 才是护栏。
    构造那一侧:那扇窗量过,一次都没开过 —— 完整的测量与"窗口真活了要怎么修"
    记在 SyncScrollBars 的实现处,一处,别再抄一份。 }
  if csDestroying in ComponentState then Exit;

  sb := ScaleI(ActiveController.Metric('--scrollbar-size', TyScrollbarSize));
  needV := False;
  needH := False;

  { 自动列宽。两条都放在两趟收敛**之前**:列宽变了会影响横向内容量,
    进而影响横条是否出现。

    先整体铺满(AutoFillColumns),再让 AutoSizeIndex 那一列吃掉零头 ——
    见 AutoFillColumns 的声明处。ApplyAutoSize 此前是**零调用**,
    DistributeFill 那条更是连入口都没有。

    喂给 DistributeFill 的是**列可用的**宽度,即视口宽减去行头槽 ——
    ContentWidthPx 正是 `行头槽 + 各可见列宽之和`,两边必须按同一个式子算,
    否则铺完仍差一条槽那么宽。冻结列也是列,一起参与。
    用 ViewportW 而不是 ClientWidth:纵向滚动条占掉的那一条不能算进去,
    否则最后一列会钻到它底下。

    #372: the width handed over is TyFitLogicalWidth's, not UnscaleI's. UnscaleI rounds,
    and at a fractional scale (120, 144 PPI) the logical width it gives can scale back one
    pixel wider than the viewport. That pixel brought a horizontal bar; when the rows only
    fit without that bar's strip it brought the vertical one too; the narrower viewport was
    then filled exactly, both bars went, and the next layout round found the pixel again --
    LCL gave up after 2000 rounds ("InvalidatePreferredSize loop detected"). Filled columns
    that never overshoot keep the horizontal bar out, so the vertical bar depends on the
    rows alone and the bars settle. }
  if FAutoFillColumns and not FSyncingScroll then
    FHeader.Columns.DistributeFill(TyFitLogicalWidth(ViewportW, Dpi)
      - IfThen(FShowIndicator, FIndicatorWidth, 0), FMinColWidth, FMaxColWidth);   { #127 }
  { #127:喂给 ApplyAutoSize 的也是列可用的宽度(与铺满同一个式子)。从前给的是
    ClientWidth - 冻结列宽,而 ApplyAutoSize 自己又减了一遍所有可见列(冻结列在内),
    冻结列就被减了两次;用 ClientWidth 也没让出纵向滚动条那一条。 }
  if (hoAutoResize in FHeader.Options) and (FHeader.AutoSizeIndex >= 0)
     and not FSyncingScroll then
    FHeader.Columns.ApplyAutoSize(TyFitLogicalWidth(ViewportW, Dpi)
      - IfThen(FShowIndicator, FIndicatorWidth, 0), FHeader.AutoSizeIndex,
      FMinColWidth, FMaxColWidth);

  { 两趟收敛"互夺":一条轴出现滚动条会吃掉另一条轴的可用空间,可能反过来又逼出对方。 }
  for pass := 0 to 1 do
  begin
    vw := ClientWidth  - IfThen(needV, sb, 0);
    vh := ClientHeight - IfThen(needH, sb, 0);
    if vw < 0 then vw := 0;
    if vh < 0 then vh := 0;
    needV := (ContentHeightPx - FixedRowsHeightPx) > (vh - FrozenHeightPx);   { #170 }
    needH := ContentWidthPx  > vw;
  end;

  vw := ClientWidth  - IfThen(needV, sb, 0);
  vh := ClientHeight - IfThen(needH, sb, 0);
  if vw < 0 then vw := 0;
  if vh < 0 then vh := 0;

  bodyH := vh - FrozenHeightPx; if bodyH < 0 then bodyH := 0;
  bodyW := vw - FrozenWidthPx;  if bodyW < 0 then bodyW := 0;
  maxV := (ContentHeightPx - FixedRowsHeightPx) - bodyH;   if maxV < 0 then maxV := 0;   { #170 }
  maxH := (ContentWidthPx - FrozenWidthPx) - bodyW; if maxH < 0 then maxH := 0;

  if FScrollY > maxV then FScrollY := maxV;
  if FScrollX > maxH then FScrollX := maxH;

  { 两条都**贴边**:竖条 (ClientWidth-sb, 0) 高 vh,横条 (0, ClientHeight-sb) 宽 vw。vh/vw
    已经各自让过对方的槽,所以竖条的下沿正好是横条的上沿,右下角那一格两条都不占。
    条盖住的那几个像素上的边框和焦点环由条自己画回去(ITyScrollBarFrameHost,见
    TTyScrollBar.RenderTo)—— 从前的办法是把条内缩、圆角上再截短两端,真机上读出来是
    「条飘着的,不够紧凑」。 }
  FSyncingScroll := True;
  try
    if needV then
    begin
      FVScroll.Controller := Self.Controller;
      FVScroll.Width := sb;
      if not FVScroll.Dragging then
        FVScroll.SetBounds(ClientWidth - sb, 0, sb, vh);
      FVScroll.Min := 0;
      { Max = **最大位置**而非内容尺寸 —— 滑块按 PageSize/((Max-Min)+PageSize) 定大小,
        喂内容尺寸会让滑块偏小、底部永远留一截、拖到底还会弹回。与列表/树同一约定。 }
      FVScroll.Max := maxV;
      FVScroll.PageSize := bodyH;
      { 同样是镜像:落位。而且要避开用户正在拖的那一刻 —— 原先这里没判 Dragging,
        重算滚动范围时会把滑块从用户手里抢走。 }
      if not FVScroll.Dragging then FVScroll.SetPositionSnapped(FScrollY);
    end;
    { 三态在**最后**落到 Visible 上 —— 上面那两趟"互夺"收敛仍按真实需要算,
      否则常显模式下的空间预留会算错。 }
    case FVertScrollBarMode of
      gsbAlways: FVScroll.Visible := True;
      gsbNever:  FVScroll.Visible := False;
      else       FVScroll.Visible := needV;
    end;
    { 常显时即便内容装得下也要摆好位置,否则它出现在 (0,0) 上。 }
    if FVScroll.Visible and (not needV) and (not FVScroll.Dragging) then
    begin
      FVScroll.Controller := Self.Controller;
      FVScroll.Width := sb;
      FVScroll.SetBounds(ClientWidth - sb, 0, sb, vh);
      FVScroll.Min := 0;
      FVScroll.Max := maxV;
      FVScroll.PageSize := bodyH;
    end;

    { **横向条的原点跟着阅读方向走。** FScrollX 的语义一个字没变 ——
      它恒是"正文列离开阅读起点多远",FScrollX = 0 就是"第 0 列贴着冻结带"。
      变的只是这个位置画在条的哪一头:Position = Min 必须落在阅读起点,
      RTL 下那是条的右端。TTyScrollBar 刻意**不读** BiDiMode(见 5c2ceca),
      正是把这个判断留给宿主 —— 网格在这里替它做,一处。
      每次装配都设,不是只在创建时设:BiDiMode 运行时可写,
      CMBiDiModeChanged 直接回到这里。 }
    FHScroll.MirrorHorizontal := RtlLayout;

    if needH then
    begin
      FHScroll.Controller := Self.Controller;
      FHScroll.Height := sb;
      if not FHScroll.Dragging then
        FHScroll.SetBounds(0, ClientHeight - sb, vw, sb);
      FHScroll.Min := 0;
      FHScroll.Max := maxH;
      FHScroll.PageSize := bodyW;
      if not FHScroll.Dragging then FHScroll.SetPositionSnapped(FScrollX);
    end;
    case FHorzScrollBarMode of
      gsbAlways: FHScroll.Visible := True;
      gsbNever:  FHScroll.Visible := False;
      else       FHScroll.Visible := needH;
    end;
    if FHScroll.Visible and (not needH) and (not FHScroll.Dragging) then
    begin
      FHScroll.Controller := Self.Controller;
      FHScroll.Height := sb;
      FHScroll.SetBounds(0, ClientHeight - sb, vw, sb);
      FHScroll.Min := 0;
      FHScroll.Max := maxH;
      FHScroll.PageSize := bodyW;
    end;
  finally
    FSyncingScroll := False;
  end;
  EditorFollowCell;
end;

function TTyCustomGrid.ContentHeightPx: Integer;
begin
  { 走几何层,这样可变行高时自然取前缀和末项,不必在这里再算一遍。 }
  Result := TyGridContentHeight(GridMetrics);
end;

function TTyCustomGrid.ContentWidthPx: Integer;
var
  i, logical: Integer;
  c: TTyColumn;
begin
  logical := 0;
  if FShowIndicator then Inc(logical, FIndicatorWidth);
  for i := 0 to FHeader.Columns.Count - 1 do
  begin
    c := TTyColumn(FHeader.Columns.Items[i]);
    if FHeader.Columns.Shown(c) then Inc(logical, c.Width);   { #344 }
  end;
  Result := ScaleI(logical);
end;

function TTyCustomGrid.FixedRowsHeightPx: Integer;
var i: Integer;
begin
  Result := 0;
  for i := 0 to FFixedRows - 1 do
    Inc(Result, ScaleI(RowHeightOfDisplay(i)));
end;

function TTyCustomGrid.MaxScrollY: Integer;
var
  body: Integer;
begin
  body := ViewportH - FrozenHeightPx;
  { #170:能滚的内容是固定行之后的那些行 —— 固定行已经算在冻结带(body 扣掉了),
    内容里再算一遍,底部就多出一截空白、还多出一条用不着的滚动条。与 MaxScrollX 同一个式子。 }
  Result := (ContentHeightPx - FixedRowsHeightPx) - body;
  if Result < 0 then Result := 0;
end;

function TTyCustomGrid.MaxScrollX: Integer;
var
  body: Integer;
begin
  { 正文区可用宽 = 客户区 - 冻结带;内容里同样要扣掉冻结部分(它不参与滚动)。 }
  body := ViewportW - FrozenWidthPx;
  Result := (ContentWidthPx - FrozenWidthPx) - body;
  if Result < 0 then Result := 0;
end;

procedure TTyCustomGrid.ScrollIntoView(ACol, ARow: Integer);
var
  M: TTyGridMetrics;
  body, r, cell: TRect;
  pos, viewTop: Integer;
begin
  { 被筛掉/藏起来的行**没有可滚到的位置**。不挡的话 -1 会被几何层钳到内容顶端,
    于是视口"跳回表格最上面",而用户根本没要求滚动。 }
  pos := DataToDisplay(ARow);
  if pos < 0 then Exit;

  M := GridMetrics;
  body := TyGridPaneRect(M, gpBody);

  { 纵向:用行矩形判断,最小移动量把它拉进正文区。#355: below the rows a descendant pins
    over the top of the body (RowViewTop). }
  r := TyGridRowRect(pos, M);
  viewTop := RowViewTop(pos, M);
  if r.Top < viewTop then
    SetScrollY(FScrollY - (viewTop - r.Top))
  else if r.Bottom > body.Bottom then
    SetScrollY(FScrollY + (r.Bottom - body.Bottom));

  { 横向:固定列本来就在冻结带里,不需要也不能滚。
    两个矩形一起反射回阅读空间再比 —— 判据与滚动量的符号一个字没改,
    LTR 逐字节等价;RTL 下"探出去的是哪一头"自动跟着换,
    不必写第二组 `if rtl then` 分支(那正是滚动原点最常漏的地方)。 }
  if ACol >= FFixedCols then
  begin
    cell := ToReadingRect(CellRect(ACol, ARow));
    body := ToReadingRect(body);
    if cell.Left < body.Left then
      SetScrollX(FScrollX - (body.Left - cell.Left))
    else if cell.Right > body.Right then
      SetScrollX(FScrollX + (cell.Right - body.Right));
  end;
end;

function TTyCustomGrid.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer;
  MousePos: TPoint): Boolean;
var
  step: Integer;
begin
  { The application's OnMouseWheel, then OnMouseWheelUp/Down -- TControl fires them -- and a
    handler that sets Handled keeps the notch, as in LCL's TCustomGrid. This override never
    called inherited, so none of the three ever fired (#62). }
  if inherited DoMouseWheel(Shift, WheelDelta, MousePos) then Exit(True);
  { #170:Shift+滚轮横着滚 —— 列表、树都是这个手势,触控板用户横向只有它。 }
  if ssShift in Shift then
  begin
    step := 3 * ScaleI(16);
    if WheelDelta > 0 then SetScrollX(FScrollX - step)
    else SetScrollX(FScrollX + step);
    Exit(True);
  end;
  { 一格滚轮走三行 —— 与列表/树保持一致的手感。 }
  step := 3 * ScaleI(GetDefaultRowHeight);
  if WheelDelta > 0 then SetScrollY(FScrollY - step)
  else SetScrollY(FScrollY + step);
  Result := True;
end;

function TTyCustomGrid.DoMouseWheelHorz(Shift: TShiftState; WheelDelta: Integer;
  MousePos: TPoint): Boolean;
begin
  if inherited DoMouseWheelHorz(Shift, WheelDelta, MousePos) then Exit(True);
  { #170:倾斜滚轮。LCL 的符号:WheelDelta > 0 是往右(control.inc DoMouseWheelHorz)。 }
  if WheelDelta > 0 then SetScrollX(FScrollX + 3 * ScaleI(16))
  else SetScrollX(FScrollX - 3 * ScaleI(16));
  Result := True;
end;

procedure TTyCustomGrid.SetShowFooter(AValue: Boolean);
begin
  if FShowFooter = AValue then Exit;
  FShowFooter := AValue;
  UpdateScrollBars;
  Invalidate;
end;

function TTyCustomGrid.CellStates(ACol, ARow: Integer): TTyStateSet;
begin
  Result := [];
  if (FHoverCol < 0) or (FHoverRow < 0) then Exit;
  case FHoverKind of
    ghkCell:   if (ACol = FHoverCol) and (ARow = FHoverRow) then Include(Result, tysHover);
    ghkRow:    if ARow = FHoverRow then Include(Result, tysHover);
    ghkColumn: if ACol = FHoverCol then Include(Result, tysHover);
    ghkCross:  if (ACol = FHoverCol) or (ARow = FHoverRow) then Include(Result, tysHover);
  end;
end;

function TyGridPartTokens(const AKey: string; const AStates: TTyStateSet): string;
begin
  if AKey = 'TyGridHeader' then Result := '--grid-header'
  else if AKey = 'TyGridHeaderSection' then
  begin
    if tysActive in AStates then Result := '--grid-header-pressed'
    else if tysHover in AStates then Result := '--grid-header-hover'
    else if tysSelected in AStates then Result := '--grid-header-selected'
    else Result := '--grid-header';
  end
  else if AKey = 'TyGridHeaderSorted' then Result := '--grid-header-sorted'
  else if AKey = 'TyGridHeaderFiltered' then Result := '--grid-header-filtered'
  else if AKey = 'TyGridHeaderGroup' then Result := '--grid-header-group'
  else if AKey = 'TyGridFilterRow' then Result := '--grid-filter'
  else if AKey = 'TyGridFixed' then Result := '--grid-fixed'
  else if AKey = 'TyGridIndicator' then Result := '--grid-indicator'
  else if AKey = 'TyGridIndicatorActive' then Result := '--grid-indicator-active'
  else if AKey = 'TyGridCell' then
  begin
    if tysSelected in AStates then Result := '--grid-selected'
    else if tysHover in AStates then Result := '--grid-hover'
    else Result := '--grid-cell';
  end
  else if AKey = 'TyGridCellSelectedInactive' then Result := '--grid-selected-inactive'
  else if AKey = 'TyGridCellSelectedHover' then Result := '--grid-selected-hover'
  else if AKey = 'TyGridCellAlt' then Result := '--grid-alt'
  else if AKey = 'TyGridCellSorted' then Result := '--grid-sorted-cell'
  else if AKey = 'TyGridActiveCell' then Result := '--grid-active-cell'
  else if AKey = 'TyGridSelectionFrame' then Result := '--grid-selection-frame'
  else if AKey = 'TyGridGroupRow' then Result := '--grid-group'
  else if AKey = 'TyGridGroupFooter' then Result := '--grid-group-footer'
  else if AKey = 'TyGridSummaryRow' then Result := '--grid-footer'
  else Result := '';
end;

procedure TTyCustomGrid.ApplyPartTokens(var AStyle: TTyStyleSet; const AKey: string;
  const AStates: TTyStateSet);
var
  pre, word: string;
  c: TTyColor;
  v: Integer;
begin
  if Pos('--grid-', StyleOverride) = 0 then Exit;
  pre := TyGridPartTokens(AKey, AStates);
  if pre = '' then Exit;
  { #225: asked through OwnStyle..., which keep what the override answered. A paint comes
    here for some thirty part styles; asking the model each time parsed the override about
    130 times a paint. }
  if OwnStyleColor(pre + '-bg', c) then
  begin
    AStyle.Background := Default(TTyFill);
    AStyle.Background.Kind := tfkSolid;
    AStyle.Background.Color := c;
    Include(AStyle.Present, tpBackground);
  end
  else if OwnStyleToken(pre + '-bg', word) and SameText(Trim(word), 'none') then
  begin
    AStyle.Background := Default(TTyFill);
    AStyle.Background.Kind := tfkNone;
    Include(AStyle.Present, tpBackground);
  end;
  if OwnStyleColor(pre + '-color', c) then
  begin
    AStyle.TextColor := c;
    Include(AStyle.Present, tpTextColor);
  end;
  if OwnStyleColor(pre + '-border-color', c) then
  begin
    AStyle.BorderColor := c;
    Include(AStyle.Present, tpBorderColor);
  end;
  if OwnStyleMetric(pre + '-border-width', v) then
  begin
    AStyle.BorderWidth := v;
    Include(AStyle.Present, tpBorderWidth);
  end;
  if OwnStyleMetric(pre + '-font-size', v) then
  begin
    AStyle.FontSize := v;
    Include(AStyle.Present, tpFontSize);
  end;
  if OwnStyleMetric(pre + '-font-weight', v) then
  begin
    AStyle.FontWeight := v;
    Include(AStyle.Present, tpFontWeight);
  end;
end;

function TTyCustomGrid.GridPart(const AKey: string; const AStates: TTyStateSet): TTyStyleSet;
begin
  Result := PartStyle(AKey, StyleClass, AStates);
  ApplyPartTokens(Result, AKey, AStates);
end;

function TTyCustomGrid.GridPartPlain(const AKey: string; const AStates: TTyStateSet): TTyStyleSet;
begin
  Result := ActiveController.Model.ResolveStyle(AKey, StyleClass, AStates);
  ApplyPartTokens(Result, AKey, AStates);
end;

function TTyCustomGrid.OverrideColor(const AName: string; ADefault: TTyColor): TTyColor;
begin
  if (Pos('--grid-', StyleOverride) = 0) or not OwnStyleColor(AName, Result) then
    Result := ADefault;
end;

procedure TTyCustomGrid.PutRule(P: TTyPainter; const ARect: TRect; AHorizontal: Boolean;
  const AColor: TBGRAPixel; AOn, AOff, APhase: Integer);
var
  mode: TDrawMode;
  lo, hi, period, pos: Integer;
  seg: TRect;
begin
  if AColor.alpha = 0 then Exit;
  { Opaque is a plain write, as the grid lines have always been; a translucent colour blends with
    what is there, or it would leave a hole in the surface down to whatever is behind the control. }
  if AColor.alpha = 255 then mode := dmSet else mode := dmDrawWithTransparency;
  if (AOn <= 0) or (AOff < 0) then
  begin
    P.Bitmap.FillRect(P.Dev(ARect), AColor, mode);
    Exit;
  end;
  if AHorizontal then
  begin
    lo := ARect.Left;
    hi := ARect.Right;
  end
  else
  begin
    lo := ARect.Top;
    hi := ARect.Bottom;
  end;
  period := AOn + AOff;
  pos := APhase + Floor((lo - APhase) / period) * period;
  while pos < hi do
  begin
    if AHorizontal then
      seg := Rect(Max(pos, lo), ARect.Top, Min(pos + AOn, hi), ARect.Bottom)
    else
      seg := Rect(ARect.Left, Max(pos, lo), ARect.Right, Min(pos + AOn, hi));
    if not IsRectEmpty(seg) then
      P.Bitmap.FillRect(P.Dev(seg), AColor, mode);
    Inc(pos, period);
  end;
end;

procedure TTyCustomGrid.ResetCellStyleCache;
var
  hover: string;
begin
  hover := LowerCase(Trim(StyleToken('--grid-hover', 'cell')));
  if hover = 'row' then FHoverKind := ghkRow
  else if hover = 'column' then FHoverKind := ghkColumn
  else if hover = 'cross' then FHoverKind := ghkCross
  else if hover = 'none' then FHoverKind := ghkNone
  else FHoverKind := ghkCell;
  SetLength(FCellStyleStates, 0);
  SetLength(FCellStyleCache, 0);
  SetLength(FCellBaseCache, 0);
end;

function TTyCustomGrid.CellStyleSlot(ACol, ARow: Integer): Integer;
var
  st: TTyStateSet;
  n: Integer;
  i: Integer;
  sty: TTyStyleSet;
begin
  st := CellStates(ACol, ARow);
  { 线性找:状态组合的种类是个位数(空集/hover/选中/两者),
    线性扫比建哈希快,也不产生分配。 }
  for i := 0 to High(FCellStyleStates) do
    if FCellStyleStates[i] = st then Exit(i);

  sty := GridPart('TyGridCell', st);
  n := Length(FCellStyleStates);
  SetLength(FCellStyleStates, n + 1);
  SetLength(FCellStyleCache, n + 1);
  SetLength(FCellBaseCache, n + 1);
  FCellStyleStates[n] := st;
  FCellStyleCache[n] := sty;

  { **每个状态组合只算一次**:字号解析(可能要查主题变量)就在这里落地。 }
  FCellBaseCache[n] := Default(TTyGridCellAppearance);
  FCellBaseCache[n].HasBackground :=
    (tpBackground in sty.Present) and (sty.Background.Kind <> tfkNone);
  FCellBaseCache[n].Background := sty.Background;
  FCellBaseCache[n].HasTextColor := tpTextColor in sty.Present;
  FCellBaseCache[n].TextColor := sty.TextColor;
  FCellBaseCache[n].FontName := sty.FontName;
  FCellBaseCache[n].FontSize := ResolveFontSize(sty);
  FCellBaseCache[n].FontWeight := sty.FontWeight;
  Result := n;
end;

function TTyCustomGrid.ResolveCellStyle(ACol, ARow: Integer): TTyStyleSet;
var
  slot: Integer;
begin
  { **必须先把槽位算出来再索引数组。**
    写成 FCellStyleCache[CellStyleSlot(...)] 是有坑的:编译器可以先取数组的
    基址、再调用那个函数,而函数内部的 SetLength 会重新分配数组 ——
    先取到的基址就成了悬垂指针。表现是随机的内存损坏(我这次看到的是
    后续测试大面积"创建 win32 控件失败"),而不是干脆的越界报错。 }
  slot := CellStyleSlot(ACol, ARow);
  Result := FCellStyleCache[slot];
end;

{ 基类不知道显示类型;TTyStringGrid 改写去问 CellDisplayFor。 }
function TTyCustomGrid.HoverIsHyperlink(X, Y: Integer): Boolean;
begin
  Result := False;
end;

procedure TTyCustomGrid.UpdateHoverCursor(X, Y: Integer);
var
  want: TCursor;
  hdrH: Integer;
begin
  want := crDefault;

  hdrH := HeaderTopPx;    { #345 }
  if hoVisible in FHeader.Options then
    hdrH := HeaderTopPx + HeaderHeightPx + GroupBandHeightPx;

  { 列分隔线:只在列头带里认(与 MouseDown 同一条判定)。 }
  if (hoColumnResize in FHeader.Options) and (hdrH > HeaderTopPx) and (Y < hdrH)
     and (Y >= HeaderTopPx + GroupBandHeightPx) and (DividerAtX(X) >= 0) then
    want := crHSplit
  { 行分隔线:只在行头槽里认(同样与 MouseDown 同源)。 }
  else if (Y >= hdrH) and (RowDividerAtY(X, Y) >= 0) then
    want := crVSplit
  { 链接格:手型。放在分隔线之后 —— 骑在分隔线上时该优先给调整光标,
    那是个更"贵"的操作(点错了列宽就变了)。 }
  else if HoverIsHyperlink(X, Y) then
    want := crHandPoint;

  TyLendCursor(Self, FHoverCursor, want <> crDefault, want);   { #154: the own Cursor given back }
end;

procedure TTyCustomGrid.UpdateHoverCell(X, Y: Integer);
var
  hit: TTyGridHit;
  c, r, hc: Integer;
begin
  hit := CellAt(X, Y);
  if hit.Part = ghpCell then
  begin
    c := hit.Col;
    r := hit.Row;
  end
  else
  begin
    c := -1;
    r := -1;
  end;
  { 列头段的 hover 与格的 hover 一起在这里算 —— 两处各算一遍迟早对不上,
    而它们本来就是同一次命中判定的两个答案。 }
  if hit.Part = ghpHeader then hc := hit.Col else hc := -1;
  SetHoverTarget(c, r, hc);
end;

procedure TTyCustomGrid.SetHoverTarget(ACol, ARow, AHeaderCol: Integer; ARepaint: Boolean);
var
  oldCol, oldRow, oldHeaderCol: Integer;
  repaintRow, repaintCol, repaintHeader: Boolean;
  cells: TTyRectArray;

  procedure AddCellRange(const ARange: TRect);
  var
    n: Integer;
  begin
    n := Length(cells);
    SetLength(cells, n + 1);
    cells[n] := ARange;
  end;

  procedure AddBodyRanges(C, R: Integer);
  begin
    if (C < 0) or (R < 0) or (C >= FHeader.Columns.Count) or (R >= FRowCount) then Exit;
    if repaintRow then AddCellRange(Rect(0, R, FHeader.Columns.Count - 1, R));
    if repaintCol then AddCellRange(Rect(C, 0, C, MaxInt));
    { A button's own hover follows the pointer even within an already highlighted row or column. }
    if not (repaintRow or repaintCol) and
      ((FHoverKind = ghkCell) or (CellDisplayOf(C, R) = gcdButton)) then
      AddCellRange(Rect(C, R, C, R));
  end;

begin
  oldCol := FHoverCol;
  oldRow := FHoverRow;
  oldHeaderCol := FHoverHeaderCol;
  FHoverCol := ACol;
  FHoverRow := ARow;
  FHoverHeaderCol := AHeaderCol;
  if not ARepaint then Exit;

  cells := nil;
  if (FHoverKind <> ghkNone) and ((oldCol <> ACol) or (oldRow <> ARow)) then
  begin
    repaintRow := (oldRow <> ARow) and (FHoverKind in [ghkRow, ghkCross]);
    repaintCol := (oldCol <> ACol) and (FHoverKind in [ghkColumn, ghkCross]);
    AddBodyRanges(oldCol, oldRow);
    AddBodyRanges(ACol, ARow);
  end;
  repaintHeader := (oldHeaderCol <> AHeaderCol) and ((hoHotTrack in FHeader.Options) or
    ((hoShowSortGlyphs in FHeader.Options) and
      SameText(Trim(StyleToken('--sort-glyph-unsorted', 'none')), 'hover')));
  InvalidateRegions(cells, repaintHeader);
end;

function TTyCustomGrid.HeaderPaintRect: TRect;
begin
  Result := Rect(0, 0, ClientWidth, 0);
  if hoVisible in FHeader.Options then
    Result.Bottom := Min(ClientHeight, HeaderTopPx + GroupBandHeightPx + HeaderHeightPx);
end;

procedure TTyCustomGrid.CMMouseLeave(var Msg: TLMessage);
var
  wasHover: Boolean;
begin
  wasHover := FHover;
  inherited;
  TyLendCursor(Self, FHoverCursor, False, crDefault);
  { MouseLeave already invalidates for the control-wide :hover state. }
  SetHoverTarget(-1, -1, -1, not wasHover or FHover);
end;

procedure TTyCustomGrid.CMBiDiModeChanged(var Msg: TLMessage);
begin
  inherited;
  { 列缓存存的是**逻辑**像素(BuildColumnCache 按索引累加),换向不影响它 ——
    反射发生在 ColumnLeftPx 的出口。要重来的是横向条的镜像开关(它由
    UpdateScrollBars 装配,LCL 换向时不会回头重跑)和整幅像素。 }
  UpdateScrollBars;
  Invalidate;
end;

procedure TTyCustomGrid.ClearTextCache;
begin
  if FTextCache <> nil then FTextCache.Clear;
  FTextCachePixels := 0;
end;

procedure TTyCustomGrid.InvalidateSurface;
begin
  FSurfaceFresh := False;
  FSurfacePendingDy := 0;
end;

{ 双击。**先看落在哪** —— 从前 TTyStringGrid.DblClick 无条件进编辑,
  于是在行号槽/列头/末行以下空白处双击,光标格都会莫名开始编辑。 }
procedure TTyCustomGrid.DblClick;
begin
  inherited DblClick;
  { #168:OnCanClickCell 拦下的格,双击也不报 —— 与单击同一道门。 }
  if (FLastDownHit.Part = ghpCell) and Assigned(FOnDblClickCell)
     and CanClickCell(FLastDownHit.Col, FLastDownHit.Row) then
    FOnDblClickCell(Self, FLastDownHit.Col, FLastDownHit.Row);
end;

procedure TTyCustomGrid.Invalidate;
begin
  { 表面新鲜度**照常**熄灭 —— 即使被锁住也不能留下"还新鲜"的错觉,
    否则解锁后那一次重画会走脏区快路径,复用上一帧的陈旧像素。 }
  FSurfaceFresh := False;
  FSurfacePendingDy := 0;
  { The background picture scaled for the device scale is kept between frames, never past an
    Invalidate: a new picture, or the same one repainted in place, scales again (#83). }
  FreeAndNil(FBgTile);
  if FUpdateCount > 0 then
  begin
    FPendingInvalidate := True;
    Exit;
  end;
  Inc(FRealInvalidates);
  inherited Invalidate;
end;

procedure TTyCustomGrid.BeginUpdate;
begin
  Inc(FUpdateCount);
  OpenUndoGroup;
end;

procedure TTyCustomGrid.EndUpdate;
begin
  if FUpdateCount = 0 then Exit;
  Dec(FUpdateCount);
  CloseUndoGroup;
  if FUpdateCount > 0 then Exit;
  if not FPendingInvalidate then Exit;
  FPendingInvalidate := False;
  Invalidate;
end;

{ 逐扫描行 memmove。比"整幅拷到临时位图再拷回来"省一半带宽,也不必额外分配。
  方向要选对:上移时从上往下搬,下移时从下往上搬 —— 反了会自己覆盖自己。 }
function TTyCustomGrid.MaxRowSpanHint: Integer;
begin
  Result := 1;
end;

procedure TTyCustomGrid.DoRowDragMove(AFrom, ATo: Integer);
begin
  { 基类不持有数据,拖不动任何东西。 }
end;

procedure TTyCustomGrid.RecordRowCountUndo(AOldCount: Integer);
begin
end;

procedure TTyCustomGrid.OpenUndoGroup;
begin
end;

procedure TTyCustomGrid.CloseUndoGroup;
begin
end;

function TTyCustomGrid.DisplayOrderIsDataOrder: Boolean;
begin
  Result := True;   { 基类没有行序间接层 }
end;

procedure TTyCustomGrid.ShiftSurfaceRows(ATop, ABottom, ADy: Integer);
var
  y, n: Integer;
begin
  if (FSurface = nil) or (ADy = 0) then Exit;
  if ATop < 0 then ATop := 0;
  if ABottom > FSurface.Height then ABottom := FSurface.Height;
  if ABottom - ATop <= Abs(ADy) then Exit;      { 没有可复用的部分 }
  n := FSurface.Width * SizeOf(TBGRAPixel);

  if ADy > 0 then
    for y := ATop to ABottom - 1 - ADy do
      Move(FSurface.ScanLine[y + ADy]^, FSurface.ScanLine[y]^, n)
  else
    for y := ABottom - 1 downto ATop - ADy do
      Move(FSurface.ScanLine[y + ADy]^, FSurface.ScanLine[y]^, n);

  FSurface.InvalidateBitmap;
end;

procedure TTyCustomGrid.ScrollVerticallyBy(ADy: Integer);
begin
  ScrollY := FScrollY + ADy;
end;

{ 一行(或一块换行)**含右到左文字**的格子文本,走 BGRA 的 TBidiTextLayout 排,
  而不是一次 TextRect。

  为什么必须另开一条路:裸 TextRect 永远按**隐含的左到右段落基准**排版。调用里
  widgetset 的引擎确实会重排 run、也会把阿拉伯字母连写(这半边从来没坏过),
  但它**不问这一段到底是谁的段落**。于是 "<阿拉伯短语> Acme 3.0" —— 一个本地化
  报表里再普通不过的单元格 —— 两半被调了个个儿:阿拉伯文跑到左边,拉丁文尾巴
  跑到右边,正好是母语读者预期的反面。而**同一个字符串**放在旁边的标签里却是对的,
  因为 TTyPainter.DrawText 早就这么修过了(见 tyControls.Painter.pas 的
  DrawTextLineBidi,以及 tests/test.bidi.pas)。网格是唯一漏网的那条路径,
  因为 DrawCellText 为了那份文字缓存(十万行能滚起来全靠它)自己排字。

  TBidiTextLayout 用 fbmAuto:段落方向取自**第一个强方向字符**,也就是"用户写的是
  一句阿拉伯话"的意思。注意这**不是**控件的 BiDiMode —— 那个问的是"这个窗体朝哪边读",
  已由 RtlLayout 经 BidiFlipAlignment 折进 AHAlign 了,是另一个问题;
  把两者混为一谈会把右到左窗体上一个拉丁标题的两半也调过来。

  换行时才设 AvailableWidth:设了它布局自己就会按段落对齐,所以必须同时把
  ParagraphAlignment 钉死成调用方的 AHAlign,否则"块往哪边靠"这个决定会从
  控件手里偷偷跑到布局引擎手里(painter 那边留了同样的告诫)。
  不换行时**故意不设**,BGRA 读作"无限宽",块宽正好等于文字宽,由下面自己摆位 ——
  与 TTyPainter.BuildLineLayout 逐字同构。

  裁剪不用管:ABmp 就是这一格的大小,画出界的部分自然被位图边界切掉。 }
procedure TTyCustomGrid.DrawCellTextBidi(ABmp: TBGRABitmap; AW, AH: Integer;
  const AText: string; AColor: TTyColor; AHAlign: TAlignment;
  AVAlign: TTextLayout; AWordWrap: Boolean);
var
  lay: TBidiTextLayout;
  x, y, i: Integer;
  bta: TBidiTextAlignment;
begin
  Inc(FBidiLayouts);      { 只给测试的计数器,见 BidiLayoutCount }
  lay := TBidiTextLayout.Create(ABmp.FontRenderer, AText);
  try
    if AWordWrap then
    begin
      lay.AvailableWidth := AW;
      case AHAlign of
        taCenter:       bta := btaCenter;
        taRightJustify: bta := btaRightJustify;
      else
        bta := btaLeftJustify;
      end;
      for i := 0 to lay.ParagraphCount - 1 do
        lay.ParagraphAlignment[i] := bta;
      x := 0;
    end
    else
      case AHAlign of
        taCenter:       x := (AW - Ceil(lay.UsedWidth)) div 2;
        taRightJustify: x := AW - Ceil(lay.UsedWidth);
      else
        x := 0;
      end;
    case AVAlign of
      tlCenter: y := (AH - Ceil(lay.TotalTextHeight)) div 2;
      tlBottom: y := AH - Ceil(lay.TotalTextHeight);
    else
      y := 0;
    end;
    lay.TopLeft := PointF(x, y);
    lay.DrawText(ABmp, TyColorToBGRA(AColor));
  finally
    lay.Free;
  end;
end;

procedure TTyCustomGrid.DrawCellText(P: TTyPainter; const ARect: TRect;
  const AText: string; const AFontName: string; AFontSize, AFontWeight: Integer;
  AColor: TTyColor; AHAlign: TAlignment; AVAlign: TTextLayout;
  AWordWrap: Boolean);
var
  w, h, idx, sz, weight: Integer;
  key, fname, txt: string;
  bmp: TBGRABitmap;
  kept: TBGRACustomBitmap;
  st: TTextStyle;
  bySubpixels: Boolean;
  drawWith: TTyColor;
begin
  { The text is laid out on its own bitmap at the RASTER size and PPI (#83): w x h below are
    device pixels, ARect is layout. }
  w := P.Dev(ARect.Right - ARect.Left);
  h := P.Dev(ARect.Bottom - ARect.Top);
  if (w <= 0) or (h <= 0) or (AText = '') then Exit;

  { **本函数不走 TTyPainter.DrawText**,所以画笔那一层的 RTL 对齐翻转够不着它 ——
    文字是画进自己的缓存位图、用 bmp.TextRect 排的(见下面)。于是这一句必须在这里
    自己翻一次,否则网格里几乎所有文字(单元格、行号、页脚、筛选位、换行表头)
    都会贴在镜像后单元格的**错误**一侧:列的位置全对,只有字靠错了边。
    翻在 key 之前:缓存键含 Ord(AHAlign),翻过再算键,运行时换向自然不会命中旧条目。
    LTR 下 BidiFlipAlignment 是恒等,像素逐一不变。 }
  AHAlign := BidiFlipAlignment(AHAlign, RtlLayout);

  fname := AFontName;
  sz := AFontSize;
  weight := AFontWeight;
  bySubpixels := TyKeptTextBySubpixels;

  { 键 = 这块文字的**全部外观输入**。任何一项变了都是新条目,
    所以换主题/改列宽/切深色都不需要显式失效 —— 旧条目自然不再被命中。

    goCellEllipsis 也是一项外观输入 —— 同一串文字"加省略号"和"硬裁"画出来
    是两张不同的位图 —— 所以也进键。

    今天 SetOptions 里那句 ClearTextCache 已经够用了,这一项是**把失效变成
    结构性的**:不进键的话,正确性就挂在"每一条会改这个标志的路径都记得清缓存"
    上,而那是一条随时会被下一个人漏掉的口头约定。代价是每次缓存未命中多拼
    一个字符。 }
  key := AText + #1 + fname + #1 + IntToStr(sz) + #1 + IntToStr(weight) + #1 +
         IntToStr(AColor) + #1 + IntToStr(w) + 'x' + IntToStr(h) + #1 +
         IntToStr(Ord(AHAlign)) + #1 + IntToStr(Ord(AVAlign)) + #1 +
         IntToStr(Ord(AWordWrap)) + #1 + IntToStr(P.RasterPPI) + #1 +
         IntToStr(Ord(goCellEllipsis in Options)) + #1 + IntToStr(Ord(bySubpixels));

  idx := FTextCache.IndexOf(key);
  if idx >= 0 then
    kept := TBGRACustomBitmap(FTextCache.Objects[idx])
  else
  begin
    { 上限只是防失控(滚动久了键会一直增长);视口内的格数远小于它。
      整表清空比 LRU 简单,代价是清空后那一帧要重画 —— 可以接受。 }
    { ... and a pixel budget: at a device scale every entry holds S^2 the pixels (#83). }
    if (FTextCache.Count > 8192) or (FTextCachePixels + Int64(w) * h > FTextCachePixelBudget) then
    begin
      FTextCache.Clear;
      FTextCachePixels := 0;
    end;

    { #252: the words are drawn on a bitmap and what is kept is their pixels, in plain memory
      (TyKeptTextOf). Kept as it was, each text held a GDI object on Windows, and a process
      has 10 000 of those for everything it does. }
    bmp := TyKeptTextBitmap(w, h, AColor, bySubpixels, drawWith);
    try
      TyConfigureTextFont(bmp, fname, sz, weight, P.RasterPPI);

      txt := AText;
      if (not AWordWrap) and (goCellEllipsis in Options) then
      begin
        { 省略号截断走 TyGridEllipsisFit —— 那里连"砍到几个字"都用 TTyPainter 的
          TyEllipsisPrefix,两条路径排出来的字因此一模一样,而且砍的是字不是字节。
          换行时**不截断** —— 放不下就往下一行走,这正是换行的意义。
          goCellEllipsis 关掉时不截断,靠下面 st.Clipping 硬裁 —— 于是最后一个字
          会被切成半个,这正是 LCL 关掉 goCellEllipsis 时的样子。 }
        txt := TyGridEllipsisFit(bmp, txt, w);
      end;

      { 双向文字的闸门,和 TTyPainter.DrawTextLine 用的是同一个:一次字节扫描,
        ASCII 一比就否,CJK / 西里尔 / 希腊看首字节就否。问的是"这串**文字本身**
        有没有右到左的码点",与上面那次 BidiFlipAlignment(问的是"这个**窗体**朝哪边读")
        是两个独立的问题 —— 右到左窗体上的拉丁文照样不重排,左到右窗体上的阿拉伯文
        照样重排。
        排版发生在**缓存未命中的分支里**,这是有意的:TBidiTextLayout 建一次约 3.3ms,
        每帧每格建一次正是当年 TTyMemo 每键半秒的那个形状,而网格一帧要画几百格。
        键里含 AText,所以同一串文字全程只排一次。 }
      if TyTextHasRTL(txt) then
        DrawCellTextBidi(bmp, w, h, txt, drawWith, AHAlign, AVAlign, AWordWrap)
      else
      begin
        st := Default(TTextStyle);
        st.Alignment := AHAlign;
        st.Layout := AVAlign;
        st.SingleLine := not AWordWrap;
        st.Wordbreak := AWordWrap;
        st.Clipping := True;
        bmp.TextRect(Rect(0, 0, w, h), 0, 0, txt, st, TyColorToBGRA(drawWith));
      end;
      kept := TyKeptTextOf(bmp);
    finally
      bmp.Free;
    end;

    { 排序表 + dupIgnore:键重复时 AddObject **不会收下这个对象**,
      直接走人就把位图漏了(上面刚 IndexOf 过,理论上碰不到;但漏内存的代价
      是几百 MB,值得这三行)。 }
    idx := FTextCache.AddObject(key, kept);
    Inc(FTextCachePixels, Int64(w) * h);
    if (idx < 0) or (FTextCache.Objects[idx] <> kept) then
    begin
      kept.Free;
      if idx < 0 then Exit;
      kept := TBGRACustomBitmap(FTextCache.Objects[idx]);
    end;
  end;

  { Keeps to the ClipRect: a half-covered cell is cut, not squeezed. #198: and it is the ink the
    same words leave anywhere else, not a blend of its own. }
  TyLayKeptText(P.Bitmap, kept, P.Dev(ARect.Left), P.Dev(ARect.Top), AColor, bySubpixels);
end;

function TTyGridEditLink.HandleKey(var AKey: Word; AShift: TShiftState): Boolean;
begin
  Result := False;      { 默认什么都不吃,网格照常处理导航键 }
end;

function TTyCustomGrid.TextCachePixels: Int64;
begin
  Result := FTextCachePixels;
end;

function TTyCustomGrid.PendingCellPaints: Integer;
begin
  Result := Length(FDirtyCells);
end;

procedure TTyCustomGrid.InvalidateCell(ACol, ARow: Integer);
begin
  InvalidateRange(Rect(ACol, ARow, ACol, ARow));
end;

procedure TTyCustomGrid.InvalidateRow(ARow: Integer);
begin
  InvalidateRange(Rect(0, ARow, MaxInt, ARow));
end;

procedure TTyCustomGrid.InvalidateCol(ACol: Integer);
begin
  InvalidateRange(Rect(ACol, 0, ACol, MaxInt));
end;

function TTyCustomGrid.RectsOfNamedCells(const ACells: TTyRectArray;
  const M: TTyGridMetrics): TTyRectArray;
var
  firstSlot, lastSlot, slot, pos, dataRow, i, c, n: Integer;
  cell, rowR: TRect;
begin
  Result := nil;
  { The rows a paint walks: the fixed ones and the window of the body. A named row is a data
    row, and where it stands on screen is the display order's to say (sorted, filtered,
    grouped), so the rows in view are asked which of them is named, not the other way. }
  if not TyGridDrawSlots(M, firstSlot, lastSlot) then Exit;
  for i := 0 to High(ACells) do
    for slot := firstSlot to lastSlot do
    begin
      pos := TyGridRowAtSlot(slot, M);
      if pos < 0 then Continue;
      dataRow := DisplayToData(pos);
      if (dataRow < ACells[i].Top) or (dataRow > ACells[i].Bottom) then Continue;
      rowR := Rect(0, 0, 0, 0);
      for c := ACells[i].Left to ACells[i].Right do
      begin
        cell := CellVisibleRect(c, dataRow);
        if IsRectEmpty(cell) then Continue;
        if IsRectEmpty(rowR) then rowR := cell
        else UnionRect(rowR, rowR, cell);
      end;
      if IsRectEmpty(rowR) then Continue;
      n := Length(Result);
      if (n > 0) and (Result[n - 1].Left = rowR.Left) and (Result[n - 1].Right = rowR.Right)
         and (Result[n - 1].Bottom = rowR.Top) then
        Result[n - 1].Bottom := rowR.Bottom
      else
      begin
        SetLength(Result, n + 1);
        Result[n] := rowR;
      end;
    end;
end;

procedure TTyCustomGrid.InvalidateRange(const ARange: TRect);
var
  r: TRect;
  cells: TTyRectArray;
begin
  { The range as it lies in the grid: either way round, and its columns no further than the
    grid's first and last -- the loop over them is as long as the range says, and InvalidateRow
    says every column there could be. }
  r := Rect(Min(ARange.Left, ARange.Right), Min(ARange.Top, ARange.Bottom),
    Max(ARange.Left, ARange.Right), Max(ARange.Top, ARange.Bottom));
  if r.Left < 0 then r.Left := 0;
  if r.Right > FHeader.Columns.Count - 1 then r.Right := FHeader.Columns.Count - 1;
  if r.Left > r.Right then Exit;   { it names no column of this grid }
  { Its rows need no such care: the rows in view are asked whether they are in it. }
  cells := TTyRectArray.Create(r);
  InvalidateRegions(cells, False);
end;

procedure TTyCustomGrid.InvalidateRegions(const ACells: TTyRectArray; AHeader: Boolean);
const
  MaxWaiting = 64;
var
  rects: TTyRectArray;
  headerRect: TRect;
  i, n: Integer;
begin
  if (Length(ACells) = 0) and not AHeader then Exit;

  { Rows inside a vertical merge are painted from the merge's first row. Use the whole
    grid for those cells, for an invalid surface, or when too many ranges are pending. }
  if (not FSurfaceFresh) or (FUpdateCount > 0) or ((Length(ACells) > 0) and
    ((Length(FDirtyCells) + Length(ACells) > MaxWaiting) or (MaxRowSpanHint > 1))) then
  begin
    Invalidate;
    Exit;
  end;

  if Length(ACells) > 0 then
  begin
    FMetricsCache := GridMetrics;
    FMetricsCached := True;
    try
      rects := RectsOfNamedCells(ACells, FMetricsCache);
    finally
      FMetricsCached := False;
    end;
    if Length(rects) > 0 then
    begin
      n := Length(FDirtyCells);
      SetLength(FDirtyCells, n + Length(ACells));
      for i := 0 to High(ACells) do
        FDirtyCells[n + i] := ACells[i];
    end;
  end;
  if AHeader and not FDirtyHeader then
  begin
    headerRect := HeaderPaintRect;
    if not IsRectEmpty(headerRect) then
    begin
      FDirtyHeader := True;
      AskToPaint(headerRect);
    end;
  end;
  for i := 0 to High(rects) do
    AskToPaint(rects[i]);
end;

procedure TTyCustomGrid.AskToPaint(const ARect: TRect);
begin
  if HandleAllocated then
    LCLIntf.InvalidateRect(Handle, @ARect, False);
end;

function TTyCustomGrid.TextCacheCount: Integer;
begin
  if FTextCache = nil then Result := 0 else Result := FTextCache.Count;
end;

procedure TTyCustomGrid.ResetBidiLayoutCount;
begin
  FBidiLayouts := 0;
end;

function TTyCustomGrid.IsActiveCell(ACol, ARow: Integer): Boolean;
begin
  Result := False;
end;

function TTyCustomGrid.IsActiveRow(ARow: Integer): Boolean;
begin
  Result := False;
end;

function TTyCustomGrid.FAttrs2Find(ACol, ARow: Integer): TTyGridCellAttr;
begin
  Result := nil;
end;

function TTyCustomGrid.CanClickCell(ACol, ARow: Integer): Boolean;
begin
  Result := True;
  if Assigned(FOnCanClickCell) then FOnCanClickCell(Self, ACol, ARow, Result);
end;

procedure TTyCustomGrid.AutoFitColumnWidth(ACol: Integer);
begin
  { 基类不知道数据从哪来。 }
end;

procedure TTyCustomGrid.SetRatingByPoint(ACol, ARow, X, Y: Integer);
begin
  { 基类没有数据存储;TTyStringGrid 改写。 }
end;

procedure TTyCustomGrid.SetPressedButton(ACol, ARow: Integer);
begin
  FPressedBtnCol := ACol;
  FPressedBtnRow := ARow;
end;

procedure TTyCustomGrid.GetPressedButton(out ACol, ARow: Integer);
begin
  ACol := FPressedBtnCol;
  ARow := FPressedBtnRow;
end;

function TTyCustomGrid.CellDisplayOf(ACol, ARow: Integer): TTyGridCellDisplay;
begin
  Result := gcdText;    { 基类不知道数据从哪来;TTyStringGrid 改写去问宿主 }
end;

function TTyCustomGrid.CellButtonRect(ACol, ARow: Integer): TRect;
var
  cell: TRect;
  pad: Integer;
begin
  Result := Rect(0, 0, 0, 0);
  if CellDisplayOf(ACol, ARow) <> gcdButton then Exit;
  cell := CellRect(ACol, ARow);
  if IsRectEmpty(cell) then Exit;
  pad := ScaleI(2);
  Result := Rect(cell.Left + pad, cell.Top + pad,
                 cell.Right - pad, cell.Bottom - pad);
  if (Result.Right <= Result.Left) or (Result.Bottom <= Result.Top) then
    Result := Rect(0, 0, 0, 0);
end;

procedure TTyCustomGrid.RenderButtonCell(P: TTyPainter; ACol, ARow: Integer;
  const AText: string; const AFrame: TTyStyleSet);
var
  r, vis: TRect;
  st: TTyStateSet;
  bS: TTyStyleSet;
  ink: TTyColor;
begin
  r := CellButtonRect(ACol, ARow);
  if IsRectEmpty(r) then Exit;
  vis := CellVisibleRect(ACol, ARow);
  if IsRectEmpty(vis) then Exit;

  { 状态**只由这个按钮自己**决定 —— 掺进网格的 CurrentStates,鼠标一按下
    满屏按钮会集体变成按下态(勾选框那次就是这么栽的)。 }
  st := [];
  if (ACol = FPressedBtnCol) and (ARow = FPressedBtnRow) then Include(st, tysActive)
  else if (FHoverKind <> ghkNone) and (ACol = FHoverCol) and (ARow = FHoverRow) then
    Include(st, tysHover);

  bS := PartStyle('TyGridButton', StyleClass, st);
  if tpBackground in bS.Present then
    P.FillBackground(r, bS.Background, TyEffectiveCorners(bS), TyBorderVisible(bS));
  if TyBorderVisible(bS) then
    P.StrokeBorder(r, TyEffectiveCorners(bS), bS.BorderWidth, bS.BorderColor);

  if tpTextColor in bS.Present then ink := bS.TextColor else ink := AFrame.TextColor;
  DrawCellText(P, r, AText, bS.FontName, ResolveFontSize(bS), bS.FontWeight,
    ink, taCenter, tlCenter);
end;

procedure TTyCustomGrid.InvalidateRowMetrics;
begin
  { 基类全等高,没有可失效的缓存。 }
end;

function TTyCustomGrid.HasExplicitRowHeights: Boolean;
begin
  Result := FRowHeights.Count > 0;
end;

procedure TTyCustomGrid.SetWordWrap(AValue: Boolean);
begin
  if FWordWrap = AValue then Exit;
  FWordWrap := AValue;
  ClearTextCache;
  Invalidate;
end;

procedure TTyCustomGrid.HideColumn(ACol: Integer);
var c: TTyColumn;
begin
  if (ACol < 0) or (ACol >= FHeader.Columns.Count) then Exit;
  c := TTyColumn(FHeader.Columns.Items[ACol]);
  if not (coVisible in c.Options) then Exit;
  c.Options := c.Options - [coVisible];
end;

procedure TTyCustomGrid.ShowColumn(ACol: Integer);
var c: TTyColumn;
begin
  if (ACol < 0) or (ACol >= FHeader.Columns.Count) then Exit;
  c := TTyColumn(FHeader.Columns.Items[ACol]);
  if coVisible in c.Options then Exit;
  c.Options := c.Options + [coVisible];
end;

function TTyCustomGrid.IsHiddenColumn(ACol: Integer): Boolean;
begin
  Result := False;
  if (ACol < 0) or (ACol >= FHeader.Columns.Count) then Exit;
  Result := not ColumnShown(ACol);
end;

function TTyCustomGrid.ColumnShown(ACol: Integer): Boolean;
begin
  Result := (ACol >= 0) and (ACol < FHeader.Columns.Count)
    and FHeader.Columns.Shown(FHeader.Columns.Items[ACol]);
end;

function TTyCustomGrid.ColumnKeptOut(AColumn: TTyColumn): Boolean;
begin
  Result := False;
end;

procedure TTyCustomGrid.ColumnsShownChanged;
begin
  InvalidateColumnCache;
  FHeader.Columns.UpdatePositions;
  UpdateScrollBars;     { the auto fill and the horizontal range follow the columns shown }
  Invalidate;
end;

function TTyCustomGrid.NextVisibleCol(AFrom, AStep: Integer): Integer;
var
  p: Integer;
begin
  Result := AFrom;
  if AStep = 0 then Exit;
  if (AFrom < 0) or (AFrom >= FHeader.Columns.Count) then Exit;
  { 按**屏幕次序**走,不按下标 —— 拖过列之后,下标相邻的两列未必挨着站。 }
  p := ColumnPlace(AFrom);
  while (p >= 0) and (p < FHeader.Columns.Count) do
  begin
    if not IsHiddenColumn(ColumnAtPlace(p)) then Exit(ColumnAtPlace(p));
    Inc(p, AStep);
  end;
end;

function TTyCustomGrid.FirstVisibleCol: Integer;
begin
  Result := NextVisibleCol(ColumnAtPlace(0), 1);
end;

function TTyCustomGrid.LastVisibleCol: Integer;
begin
  Result := NextVisibleCol(ColumnAtPlace(FHeader.Columns.Count - 1), -1);
end;

function TTyCustomGrid.ColumnPlace(ACol: Integer): Integer;
begin
  Result := ACol;
  if not FColCacheValid then BuildColumnCache;
  if (ACol >= 0) and (ACol < Length(FColPlace)) then Result := FColPlace[ACol];
end;

function TTyCustomGrid.ColumnAtPlace(APlace: Integer): Integer;
begin
  Result := APlace;
  if not FColCacheValid then BuildColumnCache;
  if (APlace >= 0) and (APlace < Length(FColOrder)) then Result := FColOrder[APlace];
end;

function TTyCustomGrid.ColumnStep(ACol, ADelta: Integer): Integer;
var
  p: Integer;
begin
  Result := ACol;
  if (ACol < 0) or (ACol >= FHeader.Columns.Count) then Exit;
  p := ColumnPlace(ACol) + ADelta;
  if p < 0 then p := 0;
  if p > FHeader.Columns.Count - 1 then p := FHeader.Columns.Count - 1;
  Result := ColumnAtPlace(p);
end;

function TTyCustomGrid.ColumnMoveAllowed(AFrom, ATo: Integer): Boolean;

  function Band(ACol: Integer): Integer;
  begin
    if ACol < FFixedCols then Result := 0
    else if ACol >= FHeader.Columns.Count - EffectiveFixedColsRight then Result := 2
    else Result := 1;
  end;

var
  i: Integer;
  g: TTyGridHeaderGroup;
begin
  Result := False;
  if (AFrom < 0) or (AFrom >= FHeader.Columns.Count) then Exit;
  if (ATo < 0) or (ATo >= FHeader.Columns.Count) then Exit;
  if Band(AFrom) <> Band(ATo) then Exit;
  { 每一级分组都要"同进同出"。这样一列只在自己那组里挪,组里的几列始终挨着,
    分组表头才画得出一整条;不在任何组里的列也不会插进一个组的中间。 }
  for i := 0 to FHeaderGroups.Count - 1 do
  begin
    g := TTyGridHeaderGroup(FHeaderGroups.Items[i]);
    if ((AFrom >= g.FirstCol) and (AFrom <= g.LastCol))
       <> ((ATo >= g.FirstCol) and (ATo <= g.LastCol)) then Exit;
  end;
  Result := True;
end;

function TTyCustomGrid.GetRowHeights(ARow: Integer): Integer;
var
  i: Integer;
begin
  Result := 0;
  i := FRowHeights.IndexOf(IntToStr(ARow));
  if i >= 0 then Result := PtrInt(FRowHeights.Objects[i]);
end;

procedure TTyCustomGrid.SetRowHeights(ARow, AValue: Integer);
var
  i: Integer;
  k: string;
begin
  if ARow < 0 then Exit;
  { 上下限在**存储入口**钳一次,而不是在每个调用方各钳一次 ——
    拖拽、AutoFitRow、宿主直接赋值走的都是这里。 }
  if AValue > 0 then
  begin
    if (FMinRowHeight > 0) and (AValue < FMinRowHeight) then AValue := FMinRowHeight;
    if (FMaxRowHeight > 0) and (AValue > FMaxRowHeight) then AValue := FMaxRowHeight;
  end;
  k := IntToStr(ARow);
  i := FRowHeights.IndexOf(k);
  if AValue <= 0 then
  begin
    { <= 0 = 清掉这一条,回到回调/默认值。别存 0 —— 那会变成"行高 0"。 }
    if i >= 0 then FRowHeights.Delete(i);
  end
  else if i >= 0 then
    FRowHeights.Objects[i] := TObject(PtrInt(AValue))
  else
    FRowHeights.AddObject(k, TObject(PtrInt(AValue)));
  InvalidateRowMetrics;
  UpdateScrollBars;
  Invalidate;
end;

function TTyCustomGrid.RowPinnedToFarEnd(APos: Integer; const M: TTyGridMetrics): Boolean;
var
  n: Integer;
begin
  n := TyGridFixedBottom(M);
  Result := (n > 0) and (APos >= M.RowCount - n) and (APos < M.RowCount);
end;

function TTyCustomGrid.RowResizeEdgeY(APos: Integer; const M: TTyGridMetrics): Integer;
var
  r: TRect;
begin
  r := TyGridRowRect(APos, M);
  if RowPinnedToFarEnd(APos, M) then Result := r.Top
  else Result := r.Bottom;
end;

function TTyCustomGrid.RowDividerAtY(AX, AY: Integer): Integer;
var
  slot: Integer;   { 绘制槽位 }
  M: TTyGridMetrics;
  first, last, pos, pass, edge: Integer;
  r: TRect;
  frozen: Boolean;
  tol, ib0, ib1: Integer;
begin
  Result := -1;
  { goRowSizing。收口在这里而不是在 MouseDown 里,是因为**光标形状**
    (UpdateHoverCursor)问的也是这个函数 —— 分两处写的话会出现
    "指针变成了上下箭头,按下去却不动"的那种最招人烦的假动作。
    列那边(DividerAtX)的 hoColumnResize 也是同一个位置、同一条理由。 }
  if not (goRowSizing in Options) then Exit;
  { 只在行头槽里认分隔线 —— 在单元格上认的话会和框选拖拽抢手势。
    槽的位置走 IndicatorBandX(唯一出处),不再自己写一遍 `AX < IndicatorWidth`。 }
  if not IndicatorBandX(ib0, ib1) then Exit;
  if (AX < ib0) or (AX >= ib1) then Exit;

  M := GridMetrics;
  { #355: a row drawn over by a pinned group row is not there to be resized }
  if RowPosAt(AY, M) <> TyGridRowAt(AY, M) then Exit;
  { 走绘制槽位:顶部固定行 + 正文窗口 + 底部固定行(固定行不在正文窗口里)。 }
  if not TyGridDrawSlots(M, first, last) then Exit;
  tol := ScaleI(3);
  { #373: the frozen rows first. Their bands are drawn over the body, so where a frozen row's
    edge and a body row's are both within reach -- the band's own boundary -- the frozen one is
    what is in sight. Then the body rows. }
  for pass := 0 to 1 do
    for slot := first to last do
    begin
      pos := TyGridRowAtSlot(slot, M);
      if pos < 0 then Continue;
      frozen := (pos < M.FixedRows) or RowPinnedToFarEnd(pos, M);
      if frozen <> (pass = 0) then Continue;
      r := TyGridRowRect(pos, M);
      { #355: nor is a row whose bottom a pinned row covers -- the pointer may be just below.
        #373: the same test leaves out a body row scrolled under the bottom band: the pixel
        above its lower edge is in the band, where TyGridRowAt answers a bottom row. }
      if (r.Bottom > r.Top) and (RowPosAt(r.Bottom - 1, M) <> pos) then Continue;
      edge := RowResizeEdgeY(pos, M);
      if Abs(AY - edge) <= tol then Exit(pos);
    end;
end;

procedure TTyCustomGrid.HeaderGroupsChanged(Sender: TObject);
begin
  UpdateScrollBars;
  Invalidate;
end;

procedure TTyCustomGrid.SetHeaderGroups(AValue: TTyGridHeaderGroups);
begin
  FHeaderGroups.Assign(AValue);
end;

procedure TTyCustomGrid.SetGroupHeaderHeight(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FGroupHeaderHeight = AValue then Exit;
  FGroupHeaderHeight := AValue;
  UpdateScrollBars;
  Invalidate;
end;

{ 分组带的高度(设备像素)。没有分组时为 0 —— 于是几何完全退回单级表头。 }
function TTyCustomGrid.HeaderHeightPx: Integer;
var
  i, need, w, lines: Integer;
  hdrS: TTyStyleSet;
  col: TTyColumn;
  sz: TSize;
  bmp: TBGRABitmap;
begin
  { The band's floor follows the density axis when the host did not pin Header.Height:
    classic 22 / modern --header-height (36). An explicit pin is honoured verbatim. }
  if FHeader.HeightIsExplicit then
    Result := ScaleI(FHeader.Height)
  else
    Result := ScaleI(TyDensityMetric(ActiveController, FHeader.Height, '--header-height'));
  if not FHeaderAutoHeight then Exit;
  if not (hoVisible in FHeader.Options) then Exit;
  if FHeader.Columns.Count = 0 then Exit;

  { 量最高的那个标题。Header.Height 当**下限** —— 自适应只往上撑,
    不会把一条正常高度的列头压扁。 }
  hdrS := GridPart('TyGridHeader', []);
  bmp := TBGRABitmap.Create(1, 1);
  try
    TyConfigureTextFont(bmp, hdrS.FontName, ResolveFontSize(hdrS),
      hdrS.FontWeight, Dpi);
    for i := 0 to FHeader.Columns.Count - 1 do
    begin
      col := TTyColumn(FHeader.Columns.Items[i]);
      if not FHeader.Columns.Shown(col) then Continue;   { #344 }
      if col.Text = '' then Continue;
      sz := bmp.TextSize(col.Text);
      if sz.cy <= 0 then Continue;
      lines := 1;
      if FHeaderWordWrap then
      begin
        w := ColumnWidthPx(i) - ScaleI(10);
        if w <= 0 then Continue;
        { 行数按"整条文字宽 / 可用宽"上取整估。真正的断行由绘制层做,
          这里只需要一个**随标题变长而变高**的下界;估多了会留白,
          估少了才会截断,所以宁可向上取整。 }
        lines := (sz.cx + w - 1) div w;
        if lines < 1 then lines := 1;
      end;
      need := sz.cy * lines + ScaleI(8);
      if need > Result then Result := need;
    end;
  finally
    bmp.Free;
  end;
end;

{ 分组带一共多少级(用到的最大 Level + 1)。0 = 没有分组。 }
function TTyCustomGrid.GroupLevelCount: Integer;
var
  i, lv: Integer;
begin
  Result := 0;
  for i := 0 to FHeaderGroups.Count - 1 do
  begin
    lv := TTyGridHeaderGroup(FHeaderGroups.Items[i]).Level;
    if lv < 0 then Continue;
    if lv + 1 > Result then Result := lv + 1;
  end;
end;

function TTyCustomGrid.GroupBandHeightPx: Integer;
begin
  if (FHeaderGroups.Count = 0) or not (hoVisible in FHeader.Options) then Exit(0);
  { 每一级占一条 —— 从前这里只乘 1,于是 Level>0 的组没有地方画,
    渲染循环索性把它们整个跳过:Level 是 published 却设了等于没设。 }
  Result := ScaleI(FGroupHeaderHeight) * GroupLevelCount;
end;

function TTyCustomGrid.HeaderTopPx: Integer;
begin
  Result := 0;
end;

procedure TTyCustomGrid.RenderTopBand(P: TTyPainter; const M: TTyGridMetrics);
begin
end;

function TTyCustomGrid.FilterRowHeightPx: Integer;
begin
  { 跟着列头一起藏 —— 没有列头的时候一条孤零零的筛选行没有依托。 }
  if (not FShowFilterRow) or not (hoVisible in FHeader.Options) then Exit(0);
  if FFilterRowHeight > 0 then Result := ScaleI(FFilterRowHeight)
  else Result := HeaderHeightPx;      { 0 = 跟列头同高 }
end;

procedure TTyCustomGrid.SetShowFilterRow(AValue: Boolean);
begin
  if FShowFilterRow = AValue then Exit;
  FShowFilterRow := AValue;
  UpdateScrollBars;      { 冻结带厚度变了 → 可滚范围跟着变 }
  Invalidate;
end;

procedure TTyCustomGrid.SetFilterRowHeight(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FFilterRowHeight = AValue then Exit;
  FFilterRowHeight := AValue;
  if FShowFilterRow then
  begin
    UpdateScrollBars;
    Invalidate;
  end;
end;

function TTyCustomGrid.GetGridLines: Boolean;
begin
  Result := FGridLineStyle <> glsNone;
end;

procedure TTyCustomGrid.SetGridLineStyle(AValue: TTyGridLineStyle);
begin
  if FGridLineStyle = AValue then Exit;
  FGridLineStyle := AValue;
  Invalidate;
end;

procedure TTyCustomGrid.SetAlternateRows(AValue: Boolean);
begin
  if FAlternateRows = AValue then Exit;
  FAlternateRows := AValue;
  Invalidate;
end;

procedure TTyCustomGrid.SetShowRowNumbers(AValue: Boolean);
begin
  if FShowRowNumbers = AValue then Exit;
  FShowRowNumbers := AValue;
  Invalidate;
end;

procedure TTyCustomGrid.RenderRowNumbers(P: TTyPainter; const M: TTyGridMetrics;
  AHeaderH, ASlotLeft, ASlotRight: Integer);
var
  slot: Integer;   { 绘制槽位 }
  first, last, pos: Integer;
  r: TRect;
  { 别取名 iS —— Pascal 大小写不敏感,它就是保留字 is。
    (和当初 col↔Col、cellS↔Cells 同一类坑。) }
  indS: TTyStyleSet;
  ink: TTyColor;

  { 交给 DrawInRowBand 执行 —— 裁剪由它负责,这里只管画。 }
  procedure DrawOneNumber;
  var
    slot: TRect;
    numS: TTyStyleSet;
    numInk: TTyColor;
  begin
    { 槽是**调用方给的那一条**(RenderChrome 用同一条铺底色),这里只在它的
      尾缘让出 4px 气口 —— 回到阅读空间做那一次内缩,再送回屏幕。
      写成第二份 `Rect(0, .., IndicatorWidth - 4, ..)` 就又是两个表达式了,
      而这条槽的位置正是本次改动收口掉的那四份之一。
      taRightJustify 由画笔那一层(BeginPaintOn 收到的 RTL 标志)翻成
      taLeftJustify —— 槽换了边而对齐没换,号码会贴到槽外那一侧去。 }
    slot := ToReadingRect(Rect(ASlotLeft, r.Top, ASlotRight, r.Bottom));
    { #197: the number of the row the cursor is on. }
    numS := indS;
    numInk := ink;
    if IsActiveRow(DisplayToData(pos)) then
    begin
      numS := GridPart('TyGridIndicatorActive', []);
      if tpBackground in numS.Present then
        P.FillBackground(Rect(ASlotLeft, r.Top, ASlotRight, r.Bottom), numS.Background, 0);
      if tpTextColor in numS.Present then numInk := numS.TextColor;
      if not (tpFontWeight in numS.Present) then numS.FontWeight := indS.FontWeight;
    end;
    Dec(slot.Right, ScaleI(4));
    DrawCellText(P, ToScreenRect(slot),
      IntToStr(RowNumberAt(pos)), numS.FontName, ResolveFontSize(numS), numS.FontWeight,
      numInk, taRightJustify, tlCenter);
  end;

begin
  if not FShowRowNumbers then Exit;
  if ASlotRight <= ASlotLeft then Exit;
  { 走绘制槽位:顶部固定行 + 正文窗口(固定行不在正文窗口里)。 }
  if not TyGridDrawSlots(M, first, last) then Exit;

  { 复用行头槽自己的 typeKey 取墨色与字体 —— 不硬编码任何视觉值,
    也不借别的控件的键。 }
  indS := GridPart('TyGridIndicator', []);
  if tpTextColor in indS.Present then ink := indS.TextColor
  else ink := CurrentStyle.TextColor;

  { 行号按**显示序**给:排序/筛选之后,屏幕第一行仍然是 1。
    (给数据行号的话,排一次序行号就乱跳,那不是行号该有的样子。) }
  for slot := first to last do
  begin
    pos := TyGridRowAtSlot(slot, M);
    if pos < 0 then Continue;
    if not ShowsRowNumber(pos) then Continue;
    r := TyGridRowRect(pos, M);
    { 裁到这一行**所属的那条带**。一把大裁剪会让正文行的行号漏进冻结带:
      滚到上冻结带底下的行会把号码画到固定行的槽位上,滚到下冻结带底下的
      画到底部固定行的槽位上。 }
    DrawInRowBand(P, pos, M, @DrawOneNumber);
  end;
end;

function TTyCustomGrid.ShowsRowNumber(APos: Integer): Boolean;
begin
  Result := True;
end;

function TTyCustomGrid.RowNumberAt(APos: Integer): Integer;
begin
  Result := APos + 1;
end;

function TTyCustomGrid.HasRowLineGaps: Boolean;
begin
  Result := False;
end;

function TTyCustomGrid.RowLineGap(APos: Integer; const M: TTyGridMetrics;
  out AFrom, ATo: Integer): Boolean;
begin
  AFrom := 0;
  ATo := 0;
  Result := False;
end;

procedure TTyCustomGrid.DoGetCellStyle(ACol, ARow: Integer;
  var AAppearance: TTyGridCellAppearance);
var
  before: TTyFill;
begin
  if not Assigned(FOnGetCellStyle) then Exit;
  before := AAppearance.Background;
  FOnGetCellStyle(Self, ACol, ARow, AAppearance.Background, AAppearance.TextColor,
    AAppearance.FontName, AAppearance.FontSize, AAppearance.FontWeight,
    AAppearance.HAlign, AAppearance.VAlign);
  { 钩子把底色从 none 改成实色 = 它要画背景。反过来也成立。 }
  AAppearance.HasBackground := AAppearance.Background.Kind <> tfkNone;
  { 钩子**动过**底色才算"用户显式指定"(条件着色是宿主对这一格的明确判断,
    和逐格色一样不该被选区抹掉)。没动过就别抢:斑马纹铺的底色不是显式指定,
    比较前后值才分得清 —— 只看 HasBackground 会把斑马纹一并算进去。 }
  if AAppearance.HasBackground
    and ((before.Kind <> AAppearance.Background.Kind)
         or (before.Color <> AAppearance.Background.Color)) then
    AAppearance.HasExplicitBackground := True;
end;

function TTyCustomGrid.SelectionInk(ACol, ARow: Integer;
  const AAppearance: TTyGridCellAppearance; out AInk: TTyColor): Boolean;
begin
  AInk := AAppearance.TextColor;
  Result := False;
end;

function TTyCustomGrid.CellAppearance(ACol, ARow, ADisplayPos: Integer;
  const AFrame: TTyStyleSet): TTyGridCellAppearance;
var
  altS, actS: TTyStyleSet;
  col: TTyColumn;
  attr: TTyGridCellAttr;
  slot: Integer;
  inkBefore, ink: TTyColor;
begin
  { 基础外观按状态组合记忆化 —— 逐格路径上不再做样式解析,也不再查主题变量。 }
  slot := CellStyleSlot(ACol, ARow);   { 先算槽位,再索引 —— 见 ResolveCellStyle 的说明 }
  Result := FCellBaseCache[slot];
  if not Result.HasTextColor then Result.TextColor := AFrame.TextColor;
  Result.VAlign := tlCenter;
  Result.WordWrap := FWordWrap;
  if Assigned(FOnGetCellWordWrap) then
    FOnGetCellWordWrap(Self, ACol, ARow, Result.WordWrap);

  Result.HAlign := taLeftJustify;
  if (ACol >= 0) and (ACol < FHeader.Columns.Count) then
  begin
    col := FHeader.Columns.Items[ACol];
    Result.HAlign := col.Alignment;
    { 垂直对齐同样跟着列走(TTyGridColumn.Layout);别的控件共用的 TTyColumn
      没有这个成员,所以要判类型 —— 不是网格的列就仍是 tlCenter。 }
    if col is TTyGridColumn then Result.VAlign := TTyGridColumn(col).Layout;
  end;

  { 斑马纹按**显示行号**取奇偶。用自己的 typeKey 而不是 `TyGridCell:alternate`:
    加一个伪类要动共享的 TTyState 枚举与 CSS 解析器,会波及每一个控件;
    而库里网格的各个部件(TyGridCheckBox / TyGridProgress / TyGridGroupRow…)
    本来就各有各的键,这条更一致、也够得着外观主题层。 }
  if FAlternateRows and Odd(ADisplayPos) then
  begin
    altS := GridPartPlain('TyGridCellAlt', []);
    if (tpBackground in altS.Present) and (altS.Background.Kind <> tfkNone) then
    begin
      Result.HasBackground := True;
      Result.Background := altS.Background;
    end;
    if tpTextColor in altS.Present then Result.TextColor := altS.TextColor;
  end;

  { #197: the sorted column's body. A skin leaves it alone unless it writes the token. }
  if (ACol = FHeader.SortColumn) and (hoShowSortGlyphs in FHeader.Options) then
  begin
    altS := GridPartPlain('TyGridCellSorted', []);
    if (tpBackground in altS.Present) and (altS.Background.Kind <> tfkNone) then
    begin
      Result.HasBackground := True;
      Result.Background := altS.Background;
    end;
  end;

  { 整列底色(TTyGridColumn.Color)。排在斑马纹**之后** —— 列色是宿主对这一列
    数据的判断("只读列灰底"),比装饰性的隔行条纹具体;排在逐格/行色**之前** ——
    那两个更具体。刻意不置 HasExplicitBackground:那面旗子的意思是"用户手工标了
    这一格",焦点格底色因此避让;整列的基调不该让焦点框在这一列上消失。 }
  if (ACol >= 0) and (ACol < FHeader.Columns.Count) then
  begin
    col := FHeader.Columns.Items[ACol];
    if (col is TTyGridColumn) and (TTyGridColumn(col).Color <> 0) then
    begin
      Result.HasBackground := True;
      Result.Background := Default(TTyFill);
      Result.Background.Kind := tfkSolid;
      Result.Background.Color := TTyGridColumn(col).Color;
    end;
    { #488: the column's ink and font style, at the same rank as its colour }
    if col is TTyGridColumn then
    begin
      if TTyGridColumn(col).TextColor <> 0 then Result.TextColor := TTyGridColumn(col).TextColor;
      if TTyGridColumn(col).FontStyle <> [] then
        Result.FontWeight := TyFontWeightWithStyle(Result.FontWeight, TTyGridColumn(col).FontStyle);
    end;
  end;

  { 逐格**持久**外观(Colors[c,r] / TextColors[c,r] / RowColor[r] 落在属性存储里)。
    优先级:主题 → 斑马纹 → 列色 → 行色 → 逐格色 → 宿主钩子。
    越靠后越具体,所以越晚覆盖。 }
  attr := FAttrs2Find(ACol, ARow);
  if attr <> nil then
  begin
    if attr.HasBackground then
    begin
      Result.HasBackground := True;
      Result.Background := Default(TTyFill);
      Result.Background.Kind := tfkSolid;
      Result.Background.Color := attr.Background;
      Result.HasExplicitBackground := True;
    end;
    if attr.HasTextColor then Result.TextColor := attr.TextColor;
    if attr.HasAlignment then Result.HAlign := attr.Alignment;
    { 逐格字体样式:粗体走字重;斜体、下划线、删除线作为标志位跟在字重上
      (TyFontItalic 等,#92),文字层画的时候一起画出来。没勾粗体就保留原字重。 }
    if attr.HasFontStyle then
      Result.FontWeight := TyFontWeightWithStyle(Result.FontWeight, attr.FontStyle);
  end;

  { **焦点格**要和选区区分开:gsmRow 模式下整行都是选中底色,不区分的话
    根本看不出光标在哪一格。用自己的 typeKey,主题没定义就什么都不做。

    goRowHighlight 把这块底色从"光标那一格"摊到"光标那一行"。共用
    TyGridActiveCell 这个键是有意的:它已经是**本控件自己的**键(不是借来的),
    语义也正是"光标落点的底色"。代价是主题分不开"焦点格"和"高亮行"两档 ——
    真要分开得加一个 TyGridRowHighlight 键,那要动 themes/,记在 grid.md 里。 }
  if FShowFocusCell
     and (IsActiveCell(ACol, ARow)
          or ((goRowHighlight in Options) and IsActiveRow(ARow))) then
  begin
    actS := GridPartPlain('TyGridActiveCell', []);
    { 用户给这格指定了底色时**不铺焦点底色** —— 否则光标停在哪一格,
      哪一格的颜色就看不见了(而光标恰恰总停在刚被上色的那一格上)。
      焦点仍靠文字色与选区层区分得出来。 }
    if (not Result.HasExplicitBackground)
      and (tpBackground in actS.Present) and (actS.Background.Kind <> tfkNone) then
    begin
      Result.HasBackground := True;
      Result.Background := actS.Background;
    end;
    if tpTextColor in actS.Present then Result.TextColor := actS.TextColor;
  end;

  { 宿主钩子最后说了算(它自己判断动没动过底色,见 DoGetCellStyle)。 }
  inkBefore := Result.TextColor;
  DoGetCellStyle(ACol, ARow, Result);

  { 选区底色铺在格子自己的底色**之上**(TTyStringGrid.RenderCells),所以选中格的文字
    要换成选区那一档的文字色(主题里 TyGridCell:selected 的 color)。从前一直用的是
    未选中的文字色:默认主题的强调色偏亮,深字勉强读得出来;强调色一深(classic 的
    #10318C),深字落在深底上就看不见了。放在钩子**之后**、且只在钩子没碰文字色时才换:
    钩子是宿主对这一格的明确判断(和 LCL 的 OnPrepareCanvas 一样,宿主说了算)。 }
  if (Result.TextColor = inkBefore) and SelectionInk(ACol, ARow, Result, ink) then
    Result.TextColor := ink;
end;

function TTyCustomGrid.GridLineWidthPx: Integer;
begin
  if FGridLineStyle = glsNone then Exit(0);
  Result := ScaleI(FGridLineWidth);
  if Result < 1 then Result := 1;
end;

procedure TTyCustomGrid.SetGridLineWidth(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FGridLineWidth = AValue then Exit;
  FGridLineWidth := AValue;
  Invalidate;
end;

procedure TTyCustomGrid.SetImages(AValue: TCustomImageList);
begin
  if FImages = AValue then Exit;
  { #357: the free notification stays on the old list -- the string grid's TreeImages may be
    the same list and rely on it (a component is on a list's notification list once, so one
    property's RemoveFreeNotification took it from the other's); one more costs nothing }
  FImages := AValue;
  { An image list on another form, or with no owner, is freed without the owner's broadcast
    ever reaching the grid; the next paint then drew from freed memory. }
  if FImages <> nil then FImages.FreeNotification(Self);
  Invalidate;
end;

procedure TTyCustomGrid.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FImages) then FImages := nil;
end;

procedure TTyCustomGrid.SetFooterHeight(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FFooterHeight = AValue then Exit;
  FFooterHeight := AValue;
  UpdateScrollBars;
  Invalidate;
end;

function TTyCustomGrid.FooterHeightPx: Integer;
begin
  if FShowFooter then Result := ScaleI(FFooterHeight) else Result := 0;
end;

procedure TTyCustomGrid.SetScrollX(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if AValue > MaxScrollX then AValue := MaxScrollX;
  if FScrollX = AValue then Exit;
  FScrollX := AValue;
  SyncScrollBars;
  { goScrollKeepVisible:视口已经落定(FScrollX 先赋值)才去拖光标 ——
    反过来的话 KeepCursorVisible 算的是**旧**视口,永远拖不对。 }
  if goScrollKeepVisible in Options then KeepCursorVisible;
  Invalidate;
  EditorFollowCell;
  NotifyTopLeftChanged;
end;

{ **所有纵向滚动的唯一入口** —— 滚动条、滚轮、键盘导航、EnsureVisible 都落到这里。
  从前 VScrollChange 直接写 FScrollY,于是脏区重绘那条路在实机上一次都不会触发:
  画面完全正确,只是白做了。 }
procedure TTyCustomGrid.SetScrollY(AValue: Integer);
var
  dy: Integer;
begin
  if AValue < 0 then AValue := 0;
  if AValue > MaxScrollY then AValue := MaxScrollY;
  if FScrollY = AValue then Exit;
  dy := AValue - FScrollY;
  FScrollY := AValue;
  SyncScrollBars;

  { 纯滚动是**唯一**不作废表面的改动:上一帧的像素只是位置变了。
    所以这里刻意绕过 Invalidate 覆盖(它会把新鲜度熄掉),只累加位移量。
    累加而不是赋值 —— 一帧里可能滚不止一次。 }
  Inc(FSurfacePendingDy, dy);
  inherited Invalidate;
  { 同 SetScrollX:FScrollY 先落定再问"光标该去哪",否则算的是旧视口。

    光标真的动了的时候,KeepCursorVisible 里的 SelectionChanged 会走一次
    **普通** Invalidate,于是上面那份平移复用的许可被熄掉、这一帧整幅重画。
    那是对的:换了当前格,焦点底色和选区都变了,平移旧像素本来就不成立。
    没开这个标志时一行都不多跑。 }
  if goScrollKeepVisible in Options then KeepCursorVisible;
  EditorFollowCell;
  NotifyTopLeftChanged;
end;

procedure TTyCustomGrid.InvalidateColumnCache;
begin
  FColCacheValid := False;
end;

procedure TTyCustomGrid.BuildColumnCache;
var
  i, n, k, nl, nr, logical: Integer;
  c: TTyColumn;

  { 把 [ALo, AHi] 这一段次序按 Position 排(相同时按下标)。插入排序:
    没拖过的表本来就是有序的,一趟扫过去就完。 }
  procedure SortBand(ALo, AHi: Integer);
  var
    a, b, v: Integer;
    pv: Cardinal;
  begin
    for a := ALo + 1 to AHi do
    begin
      v := FColOrder[a];
      pv := TTyColumn(FHeader.Columns.Items[v]).Position;
      b := a - 1;
      while (b >= ALo)
        and ((TTyColumn(FHeader.Columns.Items[FColOrder[b]]).Position > pv)
          or ((TTyColumn(FHeader.Columns.Items[FColOrder[b]]).Position = pv)
              and (FColOrder[b] > v))) do
      begin
        FColOrder[b + 1] := FColOrder[b];
        Dec(b);
      end;
      FColOrder[b + 1] := v;
    end;
  end;

begin
  n := FHeader.Columns.Count;
  SetLength(FColBasePx, n);
  SetLength(FColWidthPx, n);
  SetLength(FColOrder, n);
  SetLength(FColPlace, n);

  { **屏幕次序**:先按冻结带分(左固定 / 正文 / 右冻结,带的归属看下标 ——
    全网格的冻结判定都按下标),带内再按列的 Position 排。拖动不许出带
    (ColumnMoveAllowed),所以带内的先后就是用户拖出来的那个顺序。
    从前这里只按下标累加、从不读 Position:列模型里换了位,屏幕上一动不动(#111)。 }
  nl := FFixedCols;
  if nl > n then nl := n;
  nr := EffectiveFixedColsRight;
  for k := 0 to n - 1 do FColOrder[k] := k;
  SortBand(0, nl - 1);
  SortBand(nl, n - nr - 1);
  SortBand(n - nr, n - 1);
  for k := 0 to n - 1 do FColPlace[FColOrder[k]] := k;

  { 行头槽之后,按屏幕次序累加本列之前所有可见列的宽度。 }
  logical := 0;
  if FShowIndicator then Inc(logical, FIndicatorWidth);
  for k := 0 to n - 1 do
  begin
    i := FColOrder[k];
    c := TTyColumn(FHeader.Columns.Items[i]);
    FColBasePx[i] := ScaleI(logical);
    { **隐藏列宽度记 0**。这是整条隐藏链路的收口点:
      CellRect 本来就有 `w <= 0 then Exit` 的空矩形出口,于是渲染那几个
      没有 coVisible 守卫的循环(选区底色、勾选框/进度条/评分/色块)
      会自动变对 —— 不必去每个循环里补守卫,那样迟早漏一个。
      从前这里记的是整宽,于是隐藏列拿到一个**压在下一个可见列位置上**的矩形。
      #344: a column the grid keeps out (ColumnKeptOut) is hidden here alike. }
    if FHeader.Columns.Shown(c) then
    begin
      FColWidthPx[i] := ScaleI(c.Width);
      Inc(logical, c.Width);
    end
    else
      FColWidthPx[i] := 0;
  end;
  FColCacheValid := True;
end;

function TTyCustomGrid.RtlLayout: Boolean;
begin
  Result := IsRightToLeft;
end;

function TTyCustomGrid.ToScreenRect(const ARect: TRect): TRect;
begin
  Result := ARect;
  if RtlLayout then
    Result := BidiFlipRect(Result, Rect(0, 0, ViewportW, 0), True);
end;

function TTyCustomGrid.ToReadingX(AX: Integer): Integer;
begin
  Result := AX;
  if RtlLayout then
    Result := BidiFlipRect(Rect(AX, 0, AX + 1, 0), Rect(0, 0, ViewportW, 0), True).Left;
end;

function TTyCustomGrid.ToReadingRect(const ARect: TRect): TRect;
begin
  Result := ToScreenRect(ARect);   { 反射自逆 —— 见声明处 }
end;

function TTyCustomGrid.IndicatorBandX(out ALeft, ARight: Integer): Boolean;
var
  r: TRect;
begin
  ALeft := 0;
  ARight := 0;
  Result := False;
  if not FShowIndicator then Exit;
  if FIndicatorWidth <= 0 then Exit;
  { 逻辑上恒是"最前面那条槽" —— 从阅读起点起算。反射交给唯一那个变换。 }
  r := ToScreenRect(Rect(0, 0, ScaleI(FIndicatorWidth), 0));
  ALeft := r.Left;
  ARight := r.Right;
  Result := ARight > ALeft;
end;

function TTyCustomGrid.LeadFrozenBandX(out ALeft, ARight: Integer): Boolean;
var
  r: TRect;
begin
  r := ToScreenRect(Rect(0, 0, FrozenWidthPx, 0));
  ALeft := r.Left;
  ARight := r.Right;
  Result := ARight > ALeft;
end;

procedure TTyCustomGrid.BodyBandX(const M: TTyGridMetrics;
  out ALeft, ARight: Integer);
var
  r: TRect;
begin
  { 直接问窗格函数。它已经把两条冻结带钳到视口内、且保证九格无缝铺满 ——
    在这里另写一遍 `FrozenLeft .. ClientW - FrozenRight` 就是第二份钳制规则。 }
  r := TyGridPaneRect(M, gpBody);
  ALeft := r.Left;
  ARight := r.Right;
end;

function TTyCustomGrid.ClipColToBody(const M: TTyGridMetrics; ACol: Integer;
  var ALeft, AWidth: Integer): Boolean;
var
  bl, br, right: Integer;
begin
  Result := AWidth > 0;
  if not Result then Exit;
  right := ALeft + AWidth;
  { 固定列本来就画在冻结带里,不裁。 }
  if (ACol < FFixedCols)
     or (ACol >= FHeader.Columns.Count - EffectiveFixedColsRight) then Exit;
  BodyBandX(M, bl, br);
  if ALeft < bl then ALeft := bl;
  if right > br then right := br;
  AWidth := right - ALeft;
  Result := AWidth > 0;
end;

function TTyCustomGrid.ColumnSpanX(AFirst, ALast: Integer;
  out ALeft, ARight: Integer): Boolean;
var
  i, a0, a1: Integer;
  any: Boolean;
begin
  ALeft := 0;
  ARight := 0;
  Result := False;
  if (AFirst < 0) or (AFirst >= FHeader.Columns.Count) then Exit;
  if ALast < AFirst then ALast := AFirst;
  if ALast >= FHeader.Columns.Count then ALast := FHeader.Columns.Count - 1;
  { 取**每一列**的并集,不只是两端:列可以在组里换位(#111),首尾两列未必站在两头。
    也不是 `首列左缘 .. 末列右缘` —— 那在 RTL 下是反向矩形。 }
  any := False;
  for i := AFirst to ALast do
  begin
    a0 := ColumnLeftPx(i);
    a1 := a0 + ColumnWidthPx(i);
    if not any then
    begin
      ALeft := a0;
      ARight := a1;
      any := True;
    end
    else
    begin
      if a0 < ALeft then ALeft := a0;
      if a1 > ARight then ARight := a1;
    end;
  end;
  Result := ARight > ALeft;
end;

function TTyCustomGrid.ColumnPinnedToFarEnd(ACol: Integer): Boolean;
begin
  Result := (ACol >= FHeader.Columns.Count - EffectiveFixedColsRight)
    and (ACol < FHeader.Columns.Count);
end;

function TTyCustomGrid.ColumnResizeEdgeX(ACol: Integer): Integer;
begin
  { Screen left: the trailing edge mirrored, or the leading edge of a pinned column unmirrored. }
  if RtlLayout <> ColumnPinnedToFarEnd(ACol) then Result := ColumnLeftPx(ACol)
  else Result := ColumnLeftPx(ACol) + ColumnWidthPx(ACol);
end;

function TTyCustomGrid.MirrorColX(ALogicalLeft, ACol: Integer): Integer;
var
  w: Integer;
begin
  Result := ALogicalLeft;
  if not RtlLayout then Exit;      { LTR:恒等,一个像素都不动 }
  w := 0;
  if (ACol >= 0) and (ACol < Length(FColWidthPx)) then w := FColWidthPx[ACol];
  Result := ToScreenRect(Rect(ALogicalLeft, 0, ALogicalLeft + w, 0)).Left;
end;

function TTyCustomGrid.ArrowColStep(ADelta: Integer): Integer;
begin
  if RtlLayout then Result := -ADelta else Result := ADelta;
end;

function TTyCustomGrid.ColumnLeftPx(ACol: Integer): Integer;
var
  i, n: Integer;
begin
  Result := 0;
  if (ACol < 0) or (ACol >= FHeader.Columns.Count) then Exit;
  if not FColCacheValid then BuildColumnCache;
  if ACol >= Length(FColBasePx) then Exit;

  { 右侧冻结列:钉在视口右沿,自右往左排。与左固定列对称。 }
  n := EffectiveFixedColsRight;
  if (n > 0) and (ACol >= FHeader.Columns.Count - n) then
  begin
    { 锚在**视口**右沿,不是控件右沿 —— 纵向滚动条占掉的那十几像素不属于视口。
      用 ClientWidth 的话整条右冻结带右移一个滚动条宽,最右那一列被裁掉一截
      (窗格矩形走的是 M.ClientW = ViewportW,两边必须同源)。
      扣的是**屏幕次序**在它之后(含它)的那几列 —— 右冻结列占着最后几个次序,
      带内的先后归 Position 管(#111)。 }
    Result := ViewportW;
    for i := FHeader.Columns.Count - 1 downto FColPlace[ACol] do
      Dec(Result, FColWidthPx[FColOrder[i]]);
    Result := MirrorColX(Result, ACol);
    Exit;
  end;

  Result := FColBasePx[ACol];
  { 固定列钉在冻结带里不随横向滚动;正文列才平移 —— 这正是"冻结"的全部含义。
    滚动量在**读取时**才减,所以横向滚动不必让缓存失效。 }
  if ACol >= FFixedCols then
    Dec(Result, FScrollX);
  Result := MirrorColX(Result, ACol);
end;

function TTyCustomGrid.ColumnWidthPx(ACol: Integer): Integer;
begin
  Result := 0;
  if (ACol < 0) or (ACol >= FHeader.Columns.Count) then Exit;
  if not FColCacheValid then BuildColumnCache;
  if ACol >= Length(FColWidthPx) then Exit;
  Result := FColWidthPx[ACol];
end;

function TTyCustomGrid.ColumnAtX(AX: Integer): Integer;
var
  i, l, w, lb0, lb1: Integer;
begin
  Result := -1;
  { 取逆:逐列用 ColumnLeftPx/ColumnWidthPx 判定,而不是另写一套累加。
    列数通常只有几十,线性扫足够;要紧的是它与绘制用的是同一个出处。

    倒序扫:固定列画在正文列**之上**(冻结带会盖住滚过来的正文列),
    所以重叠处必须让固定列赢 —— 与绘制顺序保持一致。 }
  for i := FHeader.Columns.Count - 1 downto 0 do
  begin
    if not ColumnShown(i) then Continue;   { #344 }
    l := ColumnLeftPx(i);
    w := ColumnWidthPx(i);
    if (w > 0) and (AX >= l) and (AX < l + w) then
    begin
      { 被**前导**冻结带(行头槽 + 左固定列)盖住。RTL 下这条带整条挪到视口右沿,
        于是判据不能再写成 `AX < FrozenWidthPx`;走 LeadFrozenBandX 之后
        LTR 下它逐字节还原成那一句,RTL 下自动变成"落在右沿那条带里"。
        右冻结带仍然**不需要**对称的守卫 —— 见下方说明,那条规则也镜像了。 }
      if (i >= FFixedCols) and LeadFrozenBandX(lb0, lb1)
         and (AX >= lb0) and (AX < lb1) then Continue;
      { 右冻结带**不需要**对称的守卫:这里是倒序扫,而右冻结列就是最后那几列,
        落在右带里的点必然先命中它们。加过一条,变异测试证明它无法被区分
        (删掉没有任何测试变红)—— 够不着的代码不留。 }
      Result := i;
      Exit;
    end;
  end;
end;

function TTyCustomGrid.CellRect(ACol, ARow: Integer): TRect;
var
  rowR: TRect;
  l, w: Integer;
begin
  Result := Rect(0, 0, 0, 0);
  if (ACol < 0) or (ACol >= FHeader.Columns.Count) then Exit;
  if (ARow < 0) or (ARow >= FRowCount) then Exit;

  { 纵轴交给纯几何层(按**显示序**),横轴走列轴唯一出处 —— 两边都不另算。 }
  rowR := TyGridRowRect(DataToDisplay(ARow), GridMetrics);
  l := ColumnLeftPx(ACol);
  w := ColumnWidthPx(ACol);
  if w <= 0 then Exit;

  Result := Rect(l, rowR.Top, l + w, rowR.Bottom);
end;

function TTyCustomGrid.DisplayToData(APos: Integer): Integer;
begin
  Result := APos;      { 未排序:显示序就是数据行 }
end;

function TTyCustomGrid.DataToDisplay(ARow: Integer): Integer;
begin
  Result := ARow;
end;

procedure TTyCustomGrid.InvalidateGridOrder;
begin
  { 基类没有间接层,什么都不用做。The tree index goes with the order. }
  DropTreeIndex;
end;

function TTyCustomGrid.DisplayRowCount: Integer;
begin
  Result := FRowCount;
end;

function TTyCustomGrid.VisibleRowCount: Integer;
var
  M: TTyGridMetrics;
  first, last: Integer;
begin
  Result := 0;
  M := GridMetrics;
  if not TyGridVisibleRows(M, first, last) then Exit;
  { `last - first`, not `last - first + 1`: see the declaration -- LCL keeps one row
    of overlap so a page turn does not skip the seam row. }
  Result := last - first;
  { The whole grid on screen means there is nothing to page, so no overlap is kept.
    HeaderH + content, not FrozenTop + content: FrozenTop already contains the header
    bands AND the fixed rows, and the fixed rows are part of the content height too --
    adding both would count them twice and hide the "it fits" case on every grid that
    has a frozen row. }
  if TyGridHeaderH(M) + TyGridContentHeight(M) <= M.ClientH then Inc(Result);
  if Result < 0 then Result := 0;
end;

function TTyCustomGrid.RowStep(ARow, ADelta: Integer): Integer;
var
  cnt, pos, p, dir: Integer;
begin
  Result := ARow;
  cnt := DisplayRowCount;
  if cnt <= 0 then Exit;
  pos := DataToDisplay(ARow);
  if pos < 0 then
  begin
    { The cursor's row is not shown: a step down starts above the first row shown, a step
      up below the last. }
    if ADelta >= 0 then pos := -1 else pos := cnt;
  end;
  if ADelta > cnt then ADelta := cnt
  else if ADelta < -cnt then ADelta := -cnt;
  pos := pos + ADelta;
  if pos < 0 then pos := 0;
  if pos > cnt - 1 then pos := cnt - 1;
  if ADelta >= 0 then dir := 1 else dir := -1;
  p := pos;
  while (p >= 0) and (p < cnt) and (DisplayToData(p) < 0) do Inc(p, dir);
  if (p < 0) or (p >= cnt) then
  begin
    p := pos;   // the end is a heading: the nearest data row back from it
    while (p >= 0) and (p < cnt) and (DisplayToData(p) < 0) do Dec(p, dir);
  end;
  if (p >= 0) and (p < cnt) then Result := DisplayToData(p);
end;

function TTyCustomGrid.RowsShownInDataOrder: Boolean;
begin
  Result := DisplayOrderIsDataOrder and (DisplayRowCount = FRowCount);
end;

function TTyCustomGrid.PageRowStep: Integer;
var
  M: TTyGridMetrics;
  first, last, rowTop, rowH, fixedTop, fixedH, viewTop, viewBottom: Integer;
  body: TRect;
begin
  Result := 1;
  M := GridMetrics;
  if not TyGridVisibleRows(M, first, last) then Exit;
  { The body pane's window in content coordinates, as TyGridVisibleRows reads it: the
    scroll offset past the fixed rows, as tall as the pane. A row is fully on screen when
    its whole extent lies inside. }
  body := TyGridPaneRect(M, gpBody);
  fixedTop := 0;
  if M.FixedRows > 0 then TyGridRowExtent(M.FixedRows, M, fixedTop, fixedH);
  viewTop := M.ScrollY + fixedTop;
  viewBottom := viewTop + (body.Bottom - body.Top);
  TyGridRowExtent(first, M, rowTop, rowH);
  if rowTop < viewTop then Inc(first);
  TyGridRowExtent(last, M, rowTop, rowH);
  if rowTop + rowH > viewBottom then Dec(last);
  if last - first > Result then Result := last - first;
end;

function TTyCustomGrid.GetLeftCol: Integer;
var
  i, p, l, w, frozen: Integer;
begin
  { 第一个"有像素落在正文区里"的可滚动列。倒序扫不行 —— 要的是最靠阅读起点的那个,
    而 ColumnAtX(冻结带边缘) 也不行:那一点归属谁,取决于 ColumnAtX 里
    "被冻结带盖住的正文列跳过"那条规则,答出来会是冻结列本身。

    判据本身一个字没改(`列的尾缘 > 正文带的首缘`),改的只是**先把列反射回
    阅读空间再比** —— 比较符号里写死一个方向,是 RTL 下最难看出来的一类错。
    在阅读空间里,正文带的首缘恒是 FrozenWidthPx(两个方向同一个数),
    所以这一句在 LTR 下逐字节等价于从前的 `右缘 > FrozenWidthPx`。
    (不走 GridMetrics:本函数在每次滚动时都被调,而那个记录要装配行高前缀和。) }
  frozen := FrozenWidthPx;
  { 按**屏幕次序**扫(#111):要的是站在阅读起点那头的,不是下标最小的。
    左固定列占着最前面那 FixedCols 个次序。 }
  for p := FFixedCols to FHeader.Columns.Count - 1 do
  begin
    i := ColumnAtPlace(p);
    if not ColumnShown(i) then Continue;   { #344 }
    l := ColumnLeftPx(i);
    w := ColumnWidthPx(i);
    if ToReadingRect(Rect(l, 0, l + w, 0)).Right > frozen then Exit(i);
  end;
  { 一列都没有(或全滚过去了):答第一个可滚列,别答 -1 —— 这是个"视口在哪"的
    坐标,不是命中判定,给个界外值只会让宿主拿去当下标。 }
  Result := NextVisibleCol(ColumnAtPlace(FFixedCols), 1);
end;

procedure TTyCustomGrid.SetLeftCol(AValue: Integer);
begin
  { 落在左固定带里的,换成正文里站在最前面的那一列(#111)。 }
  if (AValue < FFixedCols) and (FFixedCols < FHeader.Columns.Count) then
    AValue := ColumnAtPlace(FFixedCols)
  else if AValue < FFixedCols then AValue := FFixedCols;
  if AValue > FHeader.Columns.Count - 1 then AValue := FHeader.Columns.Count - 1;
  if AValue < 0 then Exit;
  if not FColCacheValid then BuildColumnCache;
  if AValue >= Length(FColBasePx) then Exit;
  { FColBasePx 是**未减滚动量**的左缘;让它正好落在冻结带右缘,
    那一列就贴着正文区左边了。SetScrollX 负责钳到 [0, MaxScrollX]。 }
  SetScrollX(FColBasePx[AValue] - FrozenWidthPx);
end;

function TTyCustomGrid.GetTopRow: Integer;
var
  M: TTyGridMetrics;
  first, last: Integer;
begin
  M := GridMetrics;
  if TyGridVisibleRows(M, first, last) then Exit(first);
  { 滚动窗口是空的(整表都在冻结带里、或者没有行):第一个可滚的显示位置。 }
  Result := FFixedRows;
  if Result > DisplayRowCount - 1 then Result := DisplayRowCount - 1;
  if Result < 0 then Result := 0;
end;

procedure TTyCustomGrid.SetTopRow(AValue: Integer);
var
  M: TTyGridMetrics;
  fixedTop, fixedH, rowTop, dummy: Integer;
begin
  if AValue < FFixedRows then AValue := FFixedRows;
  if AValue > DisplayRowCount - 1 then AValue := DisplayRowCount - 1;
  if AValue < 0 then Exit;

  M := GridMetrics;
  { 目标行在**内容坐标**里的顶边,减掉固定行占掉的那一段 —— 那一段不参与滚动,
    ScrollY=0 时正文区显示的就是第 FixedRows 行,不是第 0 行。
    (局部变量不叫 top:TControl 已经有 Top 属性,同名会被判重。) }
  TyGridRowExtent(AValue, M, rowTop, dummy);
  fixedTop := 0;
  if FFixedRows > 0 then TyGridRowExtent(FFixedRows, M, fixedTop, fixedH);
  SetScrollY(rowTop - fixedTop);
end;

function TTyCustomGrid.VisibleColCount: Integer;
var
  i, frozen, right: Integer;
  l, w: Integer;
  colR: TRect;
begin
  { 与 VisibleRowCount 同一条口径:有像素落在视口里就算看得见(半列也算)。
    冻结列恒可见,所以从 0 数起而不是从 FixedCols。

    两条判据都带方向性比较符,所以列与视口一起反射回阅读空间再比 ——
    式子一个字不改,LTR 逐字节等价。 }
  Result := 0;
  frozen := FrozenWidthPx;
  right := ViewportW;
  for i := 0 to FHeader.Columns.Count - 1 do
  begin
    if not ColumnShown(i) then Continue;   { #344 }
    l := ColumnLeftPx(i);
    w := ColumnWidthPx(i);
    if w <= 0 then Continue;
    colR := ToReadingRect(Rect(l, 0, l + w, 0));
    if i >= FFixedCols then
    begin
      { 滚到冻结带底下的那一段看不见 —— 整列都在下面就不算。 }
      if colR.Right <= frozen then Continue;
    end;
    if colR.Left >= right then Continue;
    Inc(Result);
  end;
end;

function TTyCustomGrid.GetScrollBars: TScrollStyle;
begin
  { 两个三态属性有九种组合,TScrollStyle 只表达得了其中六种。表达不了的组合
    答 ssAutoBoth(它的默认值)—— 别拿一个错的具体值糊弄宿主。 }
  if (FVertScrollBarMode = gsbNever) and (FHorzScrollBarMode = gsbNever) then
    Exit(ssNone);
  if FHorzScrollBarMode = gsbNever then
  begin
    if FVertScrollBarMode = gsbAlways then Exit(ssVertical);
    Exit(ssAutoVertical);
  end;
  if FVertScrollBarMode = gsbNever then
  begin
    if FHorzScrollBarMode = gsbAlways then Exit(ssHorizontal);
    Exit(ssAutoHorizontal);
  end;
  if (FVertScrollBarMode = gsbAlways) and (FHorzScrollBarMode = gsbAlways) then
    Exit(ssBoth);
  Result := ssAutoBoth;
end;

procedure TTyCustomGrid.SetScrollBars(AValue: TScrollStyle);
begin
  case AValue of
    ssNone:
      begin
        SetVertScrollBarMode(gsbNever);
        SetHorzScrollBarMode(gsbNever);
      end;
    ssHorizontal:
      begin
        SetVertScrollBarMode(gsbNever);
        SetHorzScrollBarMode(gsbAlways);
      end;
    ssVertical:
      begin
        SetVertScrollBarMode(gsbAlways);
        SetHorzScrollBarMode(gsbNever);
      end;
    ssBoth:
      begin
        SetVertScrollBarMode(gsbAlways);
        SetHorzScrollBarMode(gsbAlways);
      end;
    ssAutoHorizontal:
      begin
        SetVertScrollBarMode(gsbNever);
        SetHorzScrollBarMode(gsbAuto);
      end;
    ssAutoVertical:
      begin
        SetVertScrollBarMode(gsbAuto);
        SetHorzScrollBarMode(gsbNever);
      end;
    else   { ssAutoBoth }
      begin
        SetVertScrollBarMode(gsbAuto);
        SetHorzScrollBarMode(gsbAuto);
      end;
  end;
end;

procedure TTyCustomGrid.SetOnTopLeftChanged(AValue: TNotifyEvent);
begin
  FOnTopLeftChanged := AValue;
  { 挂上钩子时把"上一次的左上角"播种成**现在**的位置。不播的话缓存还停在 -1
    (构造时的哨兵,因为没挂钩子时 NotifyTopLeftChanged 一步都不走),于是挂完
    之后的第一次滚动必然与 -1 不等 —— 哪怕那次滚动根本没换行,事件照发。 }
  if Assigned(AValue) then
  begin
    FLastLeftCol := GetLeftCol;
    FLastTopRow := GetTopRow;
  end;
end;

procedure TTyCustomGrid.NotifyTopLeftChanged;
var
  l, t: Integer;
begin
  { 没接钩子就一步也别走 —— GetTopRow 要算一次 GridMetrics,而这里是滚动路径。 }
  if not Assigned(FOnTopLeftChanged) then Exit;
  l := GetLeftCol;
  t := GetTopRow;
  if (l = FLastLeftCol) and (t = FLastTopRow) then Exit;
  FLastLeftCol := l;
  FLastTopRow := t;
  FOnTopLeftChanged(Self);
end;

procedure TTyCustomGrid.MapToBaseCell(var ACol, ARow: Integer);
begin
  { 基类没有合并。 }
end;

{ 屏幕左带 <-> 屏幕右带。CellPane 按**列的角色**(左固定 / 右固定)选带,
  而带的名字说的是屏幕位置 —— RTL 下两者对不上,在出口换一次。
  与 GridMetrics 里换 FrozenLeft/FrozenRight 是同一次换边的两半:
  只换一半,格子就会被裁到对面那条带上,结果是一个空矩形(整列消失)。 }
function TyMirrorPane(APane: TTyGridPane): TTyGridPane;
begin
  case APane of
    gpTopLeft:     Result := gpTopRight;
    gpTopRight:    Result := gpTopLeft;
    gpLeft:        Result := gpRight;
    gpRight:       Result := gpLeft;
    gpBottomLeft:  Result := gpBottomRight;
    gpBottomRight: Result := gpBottomLeft;
  else             Result := APane;    { 中间那一列(gpTop/gpBody/gpBottom)自镜像 }
  end;
end;

function TTyCustomGrid.CellPane(ACol, APos: Integer): TTyGridPane;
begin
  Result := CellPaneLtr(ACol, APos);
  if RtlLayout then Result := TyMirrorPane(Result);
end;

function TTyCustomGrid.CellPaneLtr(ACol, APos: Integer): TTyGridPane;
begin
  { 行也要分窗格,不只是列。固定行的矩形钉在上冻结带里,而正文窗格从冻结带
    **之下**才开始 —— 把它们一律算作正文窗格的话,可见矩形恒为空,
    于是固定行连一个像素都画不出来(占着高度的空白带就是这么来的)。

    APos 是**显示位置**。被筛掉的行没有显示位置(-1),不该被 `-1 < FixedRows`
    误判进顶部冻结带 —— 只按列分。 }
  if (APos >= 0) and (APos < FFixedRows) then
  begin
    { 三路,与底部带对称。原先只分左/中,于是同时开右冻结列时,
      右上角那一格被判成 gpTop,与**不含**右冻结列的顶部带求交后成了空矩形 ——
      那一格凭空消失。`gpTopRight` 在枚举里躺着,一直没有生产者。 }
    if ACol < FFixedCols then Result := gpTopLeft
    else if ACol >= FHeader.Columns.Count - EffectiveFixedColsRight then
      Result := gpTopRight
    else Result := gpTop;
    Exit;
  end;
  if (FFixedRowsBottom > 0) and (APos >= 0)
     and (APos >= DisplayRowCount - FFixedRowsBottom) then
  begin
    if ACol < FFixedCols then Result := gpBottomLeft
    else if ACol >= FHeader.Columns.Count - EffectiveFixedColsRight then
      Result := gpBottomRight
    else Result := gpBottom;
    Exit;
  end;
  if ACol >= FHeader.Columns.Count - EffectiveFixedColsRight then
  begin
    Result := gpRight;
    Exit;
  end;
  if ACol < FFixedCols then Result := gpLeft else Result := gpBody;
end;

function TTyCustomGrid.CellVisibleRect(ACol, ARow: Integer): TRect;
var
  cell, pane: TRect;
begin
  cell := CellRect(ACol, ARow);
  if IsRectEmpty(cell) then
  begin
    Result := Rect(0, 0, 0, 0);
    Exit;
  end;
  { 数据行 → 显示位置的转换**只在这里做一次**。CellPane 收显示位置。 }
  pane := TyGridPaneRect(GridMetrics, CellPane(ACol, DataToDisplay(ARow)));
  if not IntersectRect(Result, cell, pane) then
    Result := Rect(0, 0, 0, 0);
end;

function TTyCustomGrid.CellAt(AX, AY: Integer): TTyGridHit;
var
  M: TTyGridMetrics;
  ib0, ib1, topH: Integer;
begin
  Result.Part := ghpNowhere;
  Result.Col := -1;
  Result.Row := -1;

  M := GridMetrics;
  if (AX < 0) or (AY < 0) or (AX >= M.ClientW) or (AY >= M.ClientH) then Exit;

  { 列头带优先:它横跨整幅宽度,盖在行头槽之上。 }
  { 表头整体(分组带 + 列头带)。**排序/筛选按钮只在叶子级**,所以落在分组带里
    不返回列头命中 —— 否则点一下分组标题会把下面某一列排序掉。 }
  { 内嵌筛选行:紧贴在列头之下、还在冻结带里。**先于**单元格判定,
    否则它下面那条判断会把它当成正文的第一行。 }
  { #345: the band above the header stack (the grouping panel) is no part of the table }
  topH := HeaderTopPx;
  if AY < topH then Exit;
  if (FilterRowHeightPx > 0)
     and (AY >= topH + HeaderHeightPx + GroupBandHeightPx)
     and (AY < topH + HeaderHeightPx + GroupBandHeightPx + FilterRowHeightPx) then
  begin
    Result.Part := ghpFilterRow;
    Result.Col := ColumnAtX(AX);
    Exit;
  end;

  if (hoVisible in FHeader.Options)
     and (AY < topH + HeaderHeightPx + GroupBandHeightPx) then
  begin
    if AY < topH + GroupBandHeightPx then Exit;   { 分组带:不是叶子列头 }
    Result.Part := ghpHeader;
    Result.Col := ColumnAtX(AX);
    Exit;
  end;

  { 行头槽:列头之下、冻结带最前那条(RTL 下在右)。走 IndicatorBandX ——
    这一条判断从前在四处各写一遍。 }
  if IndicatorBandX(ib0, ib1) and (AX >= ib0) and (AX < ib1) then
  begin
    Result.Part := ghpIndicator;
    Result.Row := RowPosAt(AY, M);     { #355: a pinned group row over the rows }
    if Result.Row >= 0 then Result.Row := DisplayToData(Result.Row);
    Exit;
  end;

  Result.Row := RowPosAt(AY, M);     { #355 }
  if Result.Row < 0 then Exit;      { 末行之后的空白 }
  Result.Row := DisplayToData(Result.Row);   { 对外一律给数据行 }
  if Result.Row < 0 then                     { 分组行:不是单元格 }
  begin
    Result.Part := ghpNowhere;
    Result.Col := -1;
    Exit;
  end;
  Result.Col := ColumnAtX(AX);
  if Result.Col < 0 then Exit;      { 末列之后的空白 }
  MapToBaseCell(Result.Col, Result.Row);   { 合并区里点哪都算基准格 }
  Result.Part := ghpCell;
end;

function TTyCustomGrid.GridLineColor(const AFrame: TTyStyleSet): TBGRAPixel;
var
  lineS: TTyStyleSet;
begin
  lineS := ActiveController.Model.ResolveStyle('TyGridLine', StyleClass, CurrentStates);
  if tpBackground in lineS.Present then
    Result := TyColorToBGRA(OverrideColor('--grid-line-color', lineS.Background.Color))
  else
    Result := TyColorToBGRA(OverrideColor('--grid-line-color', AFrame.BorderColor));
end;

function TTyCustomGrid.GridLinePx(AHorizontal: Boolean): Integer;
begin
  Result := 0;
  case FGridLineStyle of
    glsNone: Exit;
    glsHorizontal: if not AHorizontal then Exit;
    glsVertical: if AHorizontal then Exit;
  end;
  if FGridLineWidth <> 1 then
    Result := ScaleI(FGridLineWidth)
  else if AHorizontal then
    Result := ScaleI(StyleMetric('--grid-line-h-width', 1))
  else
    Result := ScaleI(StyleMetric('--grid-line-v-width', 1));
  if (Result < 1) and (FGridLineStyle <> glsBoth) then Result := 1;
end;

procedure TTyCustomGrid.RenderGridLines(P: TTyPainter; const M: TTyGridMetrics;
  const AFrame: TTyStyleSet);
var
  slot: Integer;   { 绘制槽位 }
  first, last, row, i, x, hw, vw, hHalf, vHalf, hOn, hOff, vOn, vOff, x0, x1, l, y0: Integer;
  r: TRect;
  lineMetrics: TTyGridMetrics;
  base: TTyColor;
  hLine, vLine: TBGRAPixel;
  col: TTyColumn;
  merged, gaps, keep: Boolean;
  gapFrom, gapTo: array of Integer;   { #273: per slot, from first }

  { 一条横线。交给 DrawInRowBand 执行 —— 裁剪由它负责。 }
  procedure DrawOneRowLine;
  var
    j, cx: Integer;
    c: TTyColumn;
  begin
    if not merged then
    begin
      PutRule(P, Rect(x0, r.Bottom - 1 - hHalf, x1, r.Bottom - 1 - hHalf + hw), True, hLine, hOn, hOff, 0);
      Exit;
    end;
    { 逐列分段:本行与下一行在这一列上属于同一个合并区时,跳过这一段。 }
    for j := 0 to FHeader.Columns.Count - 1 do
    begin
      c := TTyColumn(FHeader.Columns.Items[j]);
      if not FHeader.Columns.Shown(c) then Continue;   { #344 }
      if SameMergedCell(j, DisplayToData(row), j, DisplayToData(row + 1)) then Continue;
      cx := ColumnLeftPx(j);
      PutRule(P, Rect(cx, r.Bottom - 1 - hHalf, cx + ColumnWidthPx(j), r.Bottom - 1 - hHalf + hw),
        True, hLine, hOn, hOff, 0);
    end;
  end;

begin
  hLine := GridLineColor(AFrame);
  base := TyRGBA(hLine.red, hLine.green, hLine.blue, hLine.alpha);
  hLine := TyColorToBGRA(StyleColor('--grid-line-h-color', base));
  vLine := TyColorToBGRA(StyleColor('--grid-line-v-color', base));
  TyParseLineDash(StyleToken('--grid-line-h-style', 'solid'), hOn, hOff);
  TyParseLineDash(StyleToken('--grid-line-v-style', 'solid'), vOn, vOff);
  hOn := ScaleI(hOn); hOff := ScaleI(hOff);
  vOn := ScaleI(vOn); vOff := ScaleI(vOff);

  { 线压在边界上、两侧各占一半:lw=1 时就是从前那条 r.Bottom-1 的发丝线,
    加粗时向两边长而不是把边界推走(列宽/行高不因线粗而改变)。 }
  hw := GridLinePx(True);
  vw := GridLinePx(False);
  hHalf := hw div 2;
  vHalf := vw div 2;

  { 有没有合并区决定走哪条路:没有就整条画完(绝大多数表),
    有才逐列/逐行分段、跳过合并区内部的边界。
    分段要多出 列数 x 行数 次 FillRect,不能让没用合并的表白白付这个钱。 }
  merged := HasMergedCells;

  { #197: a row's line runs across the whole width, or with --grid-line-extend: columns, stops
    where the columns stop. }
  x0 := 0;
  x1 := M.ClientW;
  if SameText(Trim(StyleToken('--grid-line-extend', 'full')), 'columns') then
  begin
    x0 := M.ClientW;
    x1 := 0;
    for i := 0 to FHeader.Columns.Count - 1 do
    begin
      if not ColumnShown(i) then Continue;   { #344 }
      l := ColumnLeftPx(i);
      if l < x0 then x0 := l;
      if l + ColumnWidthPx(i) > x1 then x1 := l + ColumnWidthPx(i);
    end;
    if x1 > M.ClientW then x1 := M.ClientW;
    if x0 < 0 then x0 := 0;
    { RTL or LTR, the empty side is the one past the columns; the frozen slot stays in the line. }
    if not RtlLayout then x0 := 0 else x1 := M.ClientW;
  end;

  { 横线:每一可见行的下沿。只走绘制槽位 —— 百万行的表在这里也只画几十条。
    每条线都裁到它那一行所属的带,否则滚到冻结带底下的行会把线画进冻结带里
    (单元格内容靠 CellVisibleRect 挡住了,线这条路径没有)。 }
  if hw > 0 then
  begin
    lineMetrics := M;
    { A thick rule can cross a row boundary into the dirty rectangle. Include the
      neighboring rows when finding horizontal rules while keeping the bitmap clip. }
    if (hw > 1) and (M.ClipBottom > M.ClipTop) and (M.ClipBottom > TyGridHeaderH(M)) then
    begin
      Dec(lineMetrics.ClipTop, hw - hHalf - 1);
      Inc(lineMetrics.ClipBottom, hHalf);
    end;
    if TyGridDrawSlots(lineMetrics, first, last) then
      for slot := first to last do
      begin
        row := TyGridRowAtSlot(slot, lineMetrics);
        if row < 0 then Continue;
        r := TyGridRowRect(row, M);
        DrawInRowBand(P, row, M, @DrawOneRowLine);
      end;
  end;

  { 竖线:每一可见列的右缘。位置走 ColumnLeftPx(列轴唯一出处),
    绝不另算 —— 否则线会和单元格边界差一像素。 }
  if vw <= 0 then Exit;
  { #273: rows that are one band (group headings) leave a stretch without vertical lines;
    the rows are then gone through one by one, as for merged cells. Asked once per row. }
  gaps := HasRowLineGaps and TyGridDrawSlots(M, first, last);
  if gaps then
  begin
    SetLength(gapFrom, last - first + 1);
    SetLength(gapTo, last - first + 1);
    for slot := first to last do
    begin
      gapFrom[slot - first] := 0;
      gapTo[slot - first] := 0;
      row := TyGridRowAtSlot(slot, M);
      if row >= 0 then
        RowLineGap(row, M, gapFrom[slot - first], gapTo[slot - first]);
    end;
  end;
  for i := 0 to FHeader.Columns.Count - 1 do
  begin
    col := TTyColumn(FHeader.Columns.Items[i]);
    if not FHeader.Columns.Shown(col) then Continue;   { #344 }
    x := ColumnLeftPx(i) + ColumnWidthPx(i);
    if (x <= 0) or (x > M.ClientW) then Continue;
    { the edge of a frozen band keeps its line across every row }
    keep := (x = M.FrozenLeft) or (x = M.ClientW - M.FrozenRight);
    if (not merged) and (vOn <= 0) and not gaps then
      PutRule(P, Rect(x - 1 - vHalf, M.FrozenTop, x - 1 - vHalf + vw, M.ClientH), False, vLine, 0, 0, 0)
    else if (not merged) and (vOn <= 0) then
    begin
      { #273: the same one stroke, broken where a row's gap lies over it }
      y0 := M.FrozenTop;
      if not keep then
        for slot := first to last do
        begin
          if not ((x - 1 - vHalf + vw > gapFrom[slot - first])
                  and (x - 1 - vHalf < gapTo[slot - first])) then Continue;
          row := TyGridRowAtSlot(slot, M);
          if row < 0 then Continue;
          r := TyGridRowRect(row, M);
          if r.Top > y0 then
            PutRule(P, Rect(x - 1 - vHalf, y0, x - 1 - vHalf + vw, r.Top), False, vLine, 0, 0, 0);
          if r.Bottom > y0 then y0 := r.Bottom;
        end;
      if y0 < M.ClientH then
        PutRule(P, Rect(x - 1 - vHalf, y0, x - 1 - vHalf + vw, M.ClientH), False, vLine, 0, 0, 0);
    end
    else
      { 逐行分段:本列与右邻列在这一行上属于同一个合并区时,跳过这一段。
        A dash starts again at each row's top: it moves with the row, so a scroll that reuses the
        rows' pixels shows the pattern a full repaint would. }
      if TyGridDrawSlots(M, first, last) then
        for slot := first to last do
        begin
          row := TyGridRowAtSlot(slot, M);
          if row < 0 then Continue;
          if merged and SameMergedCell(i, DisplayToData(row), i + 1, DisplayToData(row)) then Continue;
          if gaps and not keep and (x - 1 - vHalf + vw > gapFrom[slot - first])
             and (x - 1 - vHalf < gapTo[slot - first]) then Continue;
          r := TyGridRowRect(row, M);
          if r.Top < M.FrozenTop then r.Top := M.FrozenTop;
          PutRule(P, Rect(x - 1 - vHalf, r.Top, x - 1 - vHalf + vw, r.Bottom), False, vLine, vOn, vOff,
            TyGridRowRect(row, M).Top);
        end;
  end;
end;

{ #197. }
procedure TTyCustomGrid.RenderFrozenEdges(P: TTyPainter; const M: TTyGridMetrics);
var
  w, shadow, i, a, band, bandTop, y: Integer;
  line, sc: TBGRAPixel;
  c: TTyColor;
  frame: TTyStyleSet;

  procedure ShadowStrip(const AStrip: TRect);
  begin
    P.Bitmap.FillRect(P.Dev(AStrip), sc, dmDrawWithTransparency);
  end;

begin
  w := ScaleI(StyleMetric('--grid-frozen-line-width', 1));
  shadow := ScaleI(StyleMetric('--grid-frozen-shadow-size', 0));
  if (w <= 0) and (shadow <= 0) then Exit;
  frame := CurrentStyle;
  line := TyColorToBGRA(StyleColor('--grid-frozen-line-color', frame.BorderColor));
  c := StyleColor('--grid-frozen-shadow-color', TyRGBA(0, 0, 0, 40));
  bandTop := HeaderTopPx + GroupBandHeightPx + FilterRowHeightPx;    { #345 }
  if hoVisible in FHeader.Options then Inc(bandTop, HeaderHeightPx);
  band := M.ClientW - M.FrozenRight;

  if shadow > 0 then
    for i := 0 to shadow - 1 do
    begin
      { Fading out from the edge. Only where something has really scrolled under the band. }
      a := TyAlphaOf(c) * (shadow - i) div shadow;
      sc := TyColorToBGRA(c);
      sc.alpha := a;
      if (M.FrozenLeft > 0) and ((M.ScrollX > 0) or RtlLayout) then
        ShadowStrip(Rect(M.FrozenLeft + i, bandTop, M.FrozenLeft + i + 1, M.ClientH));
      if (M.FrozenRight > 0) and ((M.ScrollX > 0) or not RtlLayout) then
        ShadowStrip(Rect(band - 1 - i, bandTop, band - i, M.ClientH));
      if (M.FrozenTop > bandTop) and (M.ScrollY > 0) then
        ShadowStrip(Rect(0, M.FrozenTop + i, M.ClientW, M.FrozenTop + i + 1));
    end;

  if w > 0 then
  begin
    if M.FrozenLeft > 0 then
      PutRule(P, Rect(M.FrozenLeft - w, bandTop, M.FrozenLeft, M.ClientH), False, line, 0, 0, 0);
    if M.FrozenRight > 0 then
      PutRule(P, Rect(band, bandTop, band + w, M.ClientH), False, line, 0, 0, 0);
    if M.FrozenTop > bandTop then
      PutRule(P, Rect(0, M.FrozenTop - w, M.ClientW, M.FrozenTop), True, line, 0, 0, 0);
    y := M.ClientH - M.FrozenBottom;
    if M.FrozenBottom > 0 then
      PutRule(P, Rect(0, y, M.ClientW, y + w), True, line, 0, 0, 0);
  end;
end;

procedure TTyCustomGrid.RenderOverlay(P: TTyPainter; const M: TTyGridMetrics; const AFrame: TTyStyleSet);
begin
  { 基类没有光标,也没有选区。 }
end;

procedure TTyCustomGrid.FillRegion(P: TTyPainter; const ARect: TRect; const AKey: string);
var
  S: TTyStyleSet;
begin
  if IsRectEmpty(ARect) then Exit;
  S := GridPartPlain(AKey, CurrentStates);
  if not (tpBackground in S.Present) then Exit;   { 皮肤没写这块 → 透出表面本色 }
  P.FillBackground(ARect, S.Background, 0);
end;

function TTyCustomGrid.DividerAtX(AX: Integer): Integer;
var
  i, pass, edge, tol, l, w: Integer;
  frozen: Boolean;
  M: TTyGridMetrics;
begin
  Result := -1;
  if not (hoColumnResize in FHeader.Options) then Exit;
  tol := ScaleI(4);
  M := GridMetrics;
  { #374: the frozen columns first. Their bands are drawn over the body, so where a frozen
    column's edge and a body column's are both within reach -- a band's own boundary -- the
    frozen one is what is in sight (the rows do the same, #373). }
  for pass := 0 to 1 do
    for i := 0 to FHeader.Columns.Count - 1 do
    begin
      frozen := (i < FFixedCols) or ColumnPinnedToFarEnd(i);
      if frozen <> (pass = 0) then Continue;
      if not ColumnShown(i) then Continue;   { #344 }
      { #155:coResizable 关掉的列,分隔线不认 —— 从前照样能拖宽。 }
      if not (coResizable in TTyColumn(FHeader.Columns.Items[i]).Options) then Continue;
      { goFixedColSizing:关掉时冻结列的分隔线不认。判据与 ClipColToBody
        用的是同一对(前导 FixedCols + 尾部 FixedColsRight),两边不同步的话
        会出现"能拖的列"和"画在冻结带里的列"对不上。 }
      if frozen and not (goFixedColSizing in Options) then Continue;
      { 抓的是这一列的**尾缘** —— LTR 右缘、RTL 左缘(右侧冻结列反过来,#374)。
        走 ColumnResizeEdgeX,拖动的位移(MouseMove)读的也是同一个定义,
        所以"抓住的线"与"变宽的列"不可能是两列。 }
      edge := ColumnResizeEdgeX(i);
      { #374: a body column scrolled under a frozen band has its edge in there, out of sight;
        only an edge in what ClipColToBody leaves of the column is a divider. }
      if not frozen then
      begin
        l := ColumnLeftPx(i);
        w := ColumnWidthPx(i);
        if not (ClipColToBody(M, i, l, w) and (edge >= l) and (edge <= l + w)) then Continue;
      end;
      if Abs(AX - edge) <= tol then Exit(i);
    end;
end;

procedure TTyCustomGrid.MouseDown(Button: TMouseButton; Shift: TShiftState;
  X, Y: Integer);
var
  hdrH, d, ib0, ib1: Integer;
  col: TTyColumn;
begin
  inherited MouseDown(Button, Shift, X, Y);
  { 无条件记账 —— 要在所有提前 Exit 之前,否则分隔条/右键那几条路径上
    留下的是上一次的陈旧命中。 }
  FLastDownHit := CellAt(X, Y);
  if Button <> mbLeft then Exit;

  { #345: a press in the band above the header stack is the descendant's (the grouping panel) }
  if Y < HeaderTopPx then Exit;
  hdrH := 0;
  if hoVisible in FHeader.Options then
    hdrH := HeaderTopPx + HeaderHeightPx + GroupBandHeightPx;

  { 行分隔线在**行头槽**里拖 —— 与列分隔线在列头里拖对称。
    放在单元格上会和框选拖拽抢手势。 }
  if Y >= hdrH then
  begin
    d := RowDividerAtY(X, Y);
    { 分组行没有"行高"可拖(它的数据行号是负的,写回去会被存储挡掉)。
      不在这里挡住的话:手势看着是启动了(指针变了、能拖),实际一动不动,
      而 `OnRowSizing` 每次鼠标移动都会被喂一个**负行号**。 }
    if (d >= 0) and (DisplayToData(d) >= 0) then
    begin
      FResizeRow := d;
      FResizeMoved := False;
      FResizeStartY := Y;
      FResizeStartH := RowHeightOf(DisplayToData(d));
      Exit;
    end;

    { 行头槽里按下(且不在分隔线上)= 准备拖行。
      分隔线优先:边缘那几像素上用户的意图是改行高,不是搬行。
      槽位走 IndicatorBandX —— 第四处、也是最后一处 `X < IndicatorWidth`。 }
    if (Button = mbLeft) and (goRowMoving in Options)
       and IndicatorBandX(ib0, ib1)
       and (X >= ib0) and (X < ib1)
       and DisplayOrderIsDataOrder then
    begin
      d := TyGridRowAt(Y, GridMetrics);
      if d >= 0 then
      begin
        FDragRow := DisplayToData(d);
        FDragStartY := Y;
      end;
    end;
    Exit;
  end;

  if hdrH <= 0 then Exit;

  { 分隔条优先于列体 —— 边缘那几像素上,用户的意图是改宽而不是排序。 }
  d := DividerAtX(X);
  if d >= 0 then
  begin
    { 双击分隔线 = 按内容自适应列宽,是表格的通用手势。
      LCL 在第二次按下时把 ssDouble 塞进 Shift。
      goDblClickAutoSize 关掉时**不是什么都不做**,而是落到下面那条普通的
      拖拽改宽上去 —— 双击的第二下本来就是一次按下,吞掉它会让用户觉得
      "双击之后列头就卡住了"。 }
    if (ssDouble in Shift) and (goDblClickAutoSize in Options) then
    begin
      AutoFitColumnWidth(d);
      Exit;
    end;
    FResizeCol := d;
    FResizeMoved := False;
    FResizeStartX := X;
    FResizeStartW := TTyColumn(FHeader.Columns.Items[d]).Width;
    Exit;
  end;

  { 否则记下"可能是拖动列"——真正的重排等 MouseMove 越过阈值才算数,
    这样单纯点一下列头仍然是排序。 }
  d := ColumnAtX(X);
  if d >= 0 then
  begin
    { #155:OnHeaderClick 挪到松开时(MouseUp),与排序同一个点击语义。 }
    { 记下被按住的那一段。**状态总是记**、重绘只在 goHeaderPushedLook 开着时做:
      标志关掉时这条路径与从前逐位一致(连重绘次数都一样),不给现有窗体添一帧。 }
    FPressedHeaderCol := d;
    FHeaderDragMoved := False;
    if goHeaderPushedLook in Options then Invalidate;
    col := TTyColumn(FHeader.Columns.Items[d]);
    if (hoDrag in FHeader.Options) and (coDraggable in col.Options) then
    begin
      FDragCol := d;
      FDragStartX := X;
    end;
  end;
end;

procedure TTyCustomGrid.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  target, delta, newSize, fromPos: Integer;
  allow: Boolean;
begin
  inherited MouseMove(Shift, X, Y);

  UpdateHoverCell(X, Y);
  { 正在拖的时候别改指针 —— 手上已经在拖了,形状应当保持。 }
  if (FResizeCol < 0) and (FResizeRow < 0) then UpdateHoverCursor(X, Y);

  if FResizeRow >= 0 then
  begin
    delta := UnscaleI(Y - FResizeStartY);
    if delta <> 0 then FResizeMoved := True;
    { #373: a row frozen at the bottom is held by its top edge: upwards is taller. }
    if RowPinnedToFarEnd(FResizeRow, GridMetrics) then delta := -delta;
    newSize := FResizeStartH + delta;
    { #170:拖过行的上沿不能变成 0 或负数 —— 那是"清掉行高",行会弹回默认高度,
      OnRowSizing 还收到一个负数。最小就是 1(或 MinRowHeight)。 }
    if newSize < 1 then newSize := 1;
    if (FMinRowHeight > 0) and (newSize < FMinRowHeight) then newSize := FMinRowHeight;
    allow := True;
    if Assigned(FOnRowSizing) then
      FOnRowSizing(Self, DisplayToData(FResizeRow), newSize, allow);
    { 上下限的钳制在 SetRowHeights 里统一做 —— 这里不重复。 }
    if allow then RowHeights[DisplayToData(FResizeRow)] := newSize;
    Exit;
  end;

  if FResizeCol >= 0 then
  begin
    { **位移也要反射**。RTL 下往左拖是变宽,而这里从前是一个裸减号 ——
      静态截图完全正确、一拖列宽就朝反方向变,任何绘制测试都红不了。
      两端各过一次 ToReadingX(而不是加一个 `if rtl then -delta`):
      它与 ColumnResizeEdgeX 用的是同一个反射,不可能差半格。 }
    delta := UnscaleI(ToReadingX(X) - ToReadingX(FResizeStartX));
    if delta <> 0 then FResizeMoved := True;
    { #374: a column frozen on the right is held by its inner edge: towards the reading start
      is wider. }
    if ColumnPinnedToFarEnd(FResizeCol) then delta := -delta;
    newSize := FResizeStartW + delta;
    { 上下限 + 宿主否决,都在**赋值之前** —— 赋完再回退会闪一下。 }
    if (FMinColWidth > 0) and (newSize < FMinColWidth) then newSize := FMinColWidth;
    if (FMaxColWidth > 0) and (newSize > FMaxColWidth) then newSize := FMaxColWidth;
    allow := True;
    if Assigned(FOnColumnSizing) then FOnColumnSizing(Self, FResizeCol, newSize, allow);
    if allow then
    begin
      TTyColumn(FHeader.Columns.Items[FResizeCol]).Width := newSize;
      UpdateScrollBars;
      Invalidate;
    end;
    Exit;
  end;

  if FDragRow >= 0 then
  begin
    { 越过阈值才算拖动 —— 否则手抖一像素就把行挪了。 }
    if Abs(Y - FDragStartY) < ScaleI(8) then Exit;
    target := TyGridRowAt(Y, GridMetrics);
    if target >= 0 then target := DisplayToData(target);
    if (target >= 0) and (target <> FDragRow) then
    begin
      allow := True;
      if Assigned(FOnRowMove) then FOnRowMove(Self, FDragRow, target, allow);
      if allow then
      begin
        DoRowDragMove(FDragRow, target);
        FDragRow := target;
        FDragStartY := Y;
        Invalidate;
      end;
    end;
    Exit;
  end;

  if FDragCol >= 0 then
  begin
    { 越过阈值才算拖动 —— 否则手抖一像素就把列挪了。 }
    if Abs(X - FDragStartX) < ScaleI(8) then Exit;
    FHeaderDragMoved := True;   { 越过阈值 = 这一下已经是拖动,松开时不再算点击 }
    target := ColumnAtX(X);
    { 出带、出组的落点不算数,也不去问宿主 —— 问了它也挪不过去(#111)。 }
    if (target >= 0) and (target <> FDragCol)
       and ColumnMoveAllowed(FDragCol, target) then
    begin
      { 复用列模型现成的位置调整(coDraggable/AdjustPosition 早就建好了,
        一直没人接线 —— 这里就是那根线)。 }
      allow := True;
      if Assigned(FOnColumnMove) then FOnColumnMove(Self, FDragCol, target, allow);
      if allow then
      begin
        fromPos := TTyColumn(FHeader.Columns.Items[FDragCol]).Position;
        FHeader.Columns.AdjustPosition(TTyColumn(FHeader.Columns.Items[FDragCol]),
          TTyColumn(FHeader.Columns.Items[target]).Position);
        FDragStartX := X;
        Invalidate;
        ColumnMoved(fromPos, TTyColumn(FHeader.Columns.Items[FDragCol]).Position);
      end;
    end;
  end;
end;

procedure TTyCustomGrid.MouseUp(Button: TMouseButton; Shift: TShiftState;
  X, Y: Integer);
var
  clicked, sized: Integer;
  hit: TTyGridHit;
begin
  { What a subclass hears about (HeaderSectionClicked / ColumnSized), worked out before the
    gesture's state is reset below; told after it, so the grid is at rest again. }
  clicked := -1;
  if (Button = mbLeft) and (FPressedHeaderCol >= 0) and not FHeaderDragMoved then
  begin
    hit := CellAt(X, Y);
    if (hit.Part = ghpHeader) and (hit.Col = FPressedHeaderCol) then
      clicked := FPressedHeaderCol;
  end;
  sized := FResizeCol;
  { 拖完了才发"结束"事件 —— 宿主拿它保存列宽偏好,拖动过程中发是噪音。 }
  { #168:只有真的拖过才算"改完了" —— 在分隔线上点一下不是一次改宽。 }
  if (FResizeCol >= 0) and FResizeMoved and Assigned(FOnEndColumnSize) then
    FOnEndColumnSize(Self, FResizeCol,
      TTyColumn(FHeader.Columns.Items[FResizeCol]).Width);
  if (FResizeRow >= 0) and FResizeMoved and Assigned(FOnEndRowSize) then
    FOnEndRowSize(Self, DisplayToData(FResizeRow),
      RowHeightOf(DisplayToData(FResizeRow)));

  { #155:列头点击 = 按下并在同一段列头上松开,中间没把列拖走 —— 与排序一致。
    从前在按下时就发:拖列、点筛选按钮的那一下也算点击,而且不看 coAllowClick。 }
  if (Button = mbLeft) and (FPressedHeaderCol >= 0) and not FHeaderDragMoved
     and Assigned(FOnHeaderClick) then
  begin
    hit := CellAt(X, Y);
    if (hit.Part = ghpHeader) and (hit.Col = FPressedHeaderCol)
       and (coAllowClick in TTyColumn(FHeader.Columns.Items[FPressedHeaderCol]).Options) then
      FOnHeaderClick(Self, FPressedHeaderCol);
  end;
  FResizeCol := -1;
  FResizeRow := -1;
  FDragCol := -1;
  FDragRow := -1;
  FHeaderDragMoved := False;
  { 松手 = 不再按住。同样只在标志开着时重绘(见 MouseDown)。 }
  if FPressedHeaderCol >= 0 then
  begin
    FPressedHeaderCol := -1;
    if goHeaderPushedLook in Options then Invalidate;
  end;
  inherited MouseUp(Button, Shift, X, Y);
  if sized >= 0 then ColumnSized(sized);
  if clicked >= 0 then HeaderSectionClicked(clicked);
end;

function TTyCustomGrid.ShowsFilterButton(ACol: Integer): Boolean;
begin
  Result := False;
end;

function TTyCustomGrid.HasMergedCells: Boolean;
begin
  Result := False;      { 基类没有合并概念 }
end;

function TTyCustomGrid.SameMergedCell(ACol1, ARow1, ACol2, ARow2: Integer): Boolean;
begin
  Result := False;
end;

function TTyCustomGrid.ColumnFilterActive(ACol: Integer): Boolean;
begin
  Result := False;
end;

function TTyCustomGrid.SortRankOf(ACol: Integer): Integer;
begin
  Result := 0;
end;

function TTyCustomGrid.SortColumnCountOf: Integer;
begin
  Result := 0;
end;

function TTyCustomGrid.HeaderSortGlyphW(ACol: Integer): Integer;
var
  unsorted: string;
begin
  Result := 0;
  if not (hoShowSortGlyphs in FHeader.Options) then Exit;
  if ACol = FHeader.SortColumn then Exit(ScaleI(12));
  unsorted := LowerCase(Trim(StyleToken('--sort-glyph-unsorted', 'none')));
  if (unsorted = 'always') or ((unsorted = 'hover') and (ACol = FHoverHeaderCol)) then
    if coAllowClick in TTyColumn(FHeader.Columns.Items[ACol]).Options then
      Result := ScaleI(12);
end;

function TTyCustomGrid.HeaderFunnelCenterX(ACol: Integer): Integer;
var
  l, w: Integer;
  sec: TRect;
begin
  l := ColumnLeftPx(ACol);
  w := ColumnWidthPx(ACol);
  { 漏斗贴在这一段的**尾缘**,排序三角占掉的那一格之前。写在段自己的
    阅读空间里再反射回来 —— 于是"尾缘在哪一边"只回答一次。 }
  sec := ToReadingRect(Rect(l, 0, l + w, 0));
  { ToReadingX 在这里当"阅读 -> 屏幕"用:反射是对合,两个方向是同一个函数。
    绘制盒(±5x±4)与命中盒(±7)围绕的是**同一个** cx,所以无论反射差不差
    半个像素,两者恒同心 —— 这正是把它收口成一个函数要保证的东西。 }
  Result := ToReadingX(sec.Right - ScaleI(10) - HeaderSortGlyphW(ACol));
end;

function TTyCustomGrid.HeaderFilterRect(ACol, AHeaderH: Integer): TRect;
var
  w, cx, cy: Integer;
begin
  Result := Rect(0, 0, 0, 0);
  if not ShowsFilterButton(ACol) then Exit;
  w := ColumnWidthPx(ACol);
  if w <= 0 then Exit;
  { 圆心走 HeaderFunnelCenterX —— **绘制端读的是同一个函数**。
    从前这里写 `l + w - 10 - gs`,而 RenderHeaderSections 写 `r.Right - 10 - gs`:
    两条独立的表达式,靠 `r.Right = l + w` 恰好相等。LTR 下永远看不出来,
    换边时只要有一处漏改就是"漏斗画在一头、点在另一头"。 }
  cx := HeaderFunnelCenterX(ACol);
  { #345: where the band is drawn -- below the grouping panel and the header groups, as
    RenderHeaderSections puts it (bandTop + AHeaderH div 2) }
  cy := HeaderTopPx + GroupBandHeightPx + AHeaderH div 2;
  Result := Rect(cx - ScaleI(7), cy - ScaleI(7), cx + ScaleI(7), cy + ScaleI(7));
end;

function TTyCustomGrid.HeaderImageList: TCustomImageList;
begin
  Result := FHeader.Images;
  if Result = nil then Result := FImages;
end;

procedure TTyCustomGrid.RenderHeaderSections(P: TTyPainter; const M: TTyGridMetrics;
  AHeaderH: Integer);
var
  i, l, w, cx, cy, gs, imgIdx, imgSz, imgPad, bandTop: Integer;
  rr, imgR: TRect;   { rr = 本段在阅读空间里的矩形;见循环体开头 }
  hdrBg: TTyFill;
  hdrHasBg: Boolean;
  hdrInk, accentInk, funnelInk: TTyColor;
  hdrFontName: string;
  hdrFontSize, hdrFontWeight: Integer;
  col: TTyColumn;
  imgList: TCustomImageList;
  secS, hdrS, actHdrS, hotS, pushS, sortedS, filteredS: TTyStyleSet;
  hotTrack, pushed, bevel: Boolean;
  ink, bevelLight, bevelDark: TTyColor;
  r, textR: TRect;
  line: TBGRAPixel;
  sepW, sepOn, sepOff, sepPx, sepTop, padStart, padEnd: Integer;
  sepH: string;
begin
  { **`tysActive` 必须从这两趟里剔掉。** CurrentStates 是**整个控件**的状态:鼠标在
    表格里任何地方按下去,控件就带上 tysActive。列头带和列头段是 chrome,不是按钮 ——
    "用户正在这张表上按着鼠标"不等于"这一段被按下去了"。

    不剔的话,新加的 TyGridHeaderSection:active 规则会从这里漏进来:随便点一下正文,
    整条列头带的每一段都换底,而且 goHeaderPushedLook 关着也照样发生。按下去的观感
    **只有一个来源** —— 下面那趟按 FPressedHeaderCol 逐段判定、且由标志把门的解析。
    (加这条规则之前 :active 不存在,所以剔掉它对既有主题逐像素无影响。) }
  { #197: and tysHover the same way. The pointer anywhere over the table put every section into
    its :hover look; the one under the pointer takes that below, by hoHotTrack. }
  hdrS := GridPart('TyGridHeader', CurrentStates - [tysActive, tysHover]);
  secS := GridPart('TyGridHeaderSection', CurrentStates - [tysActive, tysHover]);
  if tpTextColor in secS.Present then ink := secS.TextColor
  else if tpTextColor in hdrS.Present then ink := hdrS.TextColor
  else ink := CurrentStyle.TextColor;
  { #197: the separator, from the theme: width (0 for none), height ('100%', '60%', '16px'), its
    style, and the colour TyGridHeader's border has. }
  line := TyColorToBGRA(OverrideColor('--grid-header-separator-color', hdrS.BorderColor));
  sepW := ScaleI(StyleMetric('--grid-header-separator-width', 1));
  TyParseLineDash(StyleToken('--grid-header-separator-style', 'solid'), sepOn, sepOff);
  sepOn := ScaleI(sepOn);
  sepOff := ScaleI(sepOff);
  sepH := Trim(StyleToken('--grid-header-separator-height', '100%'));
  sepPx := AHeaderH;
  if (sepH <> '') and (sepH[Length(sepH)] = '%') then
    sepPx := AHeaderH * StrToIntDef(Copy(sepH, 1, Length(sepH) - 1), 100) div 100
  else if sepH <> '' then
    sepPx := ScaleI(StyleMetric('--grid-header-separator-height', AHeaderH));
  if sepPx > AHeaderH then sepPx := AHeaderH;
  sepTop := (AHeaderH - sepPx) div 2;
  bevel := SameText(Trim(StyleToken('--grid-header-bevel', 'none')), 'raised');
  if bevel then
  begin
    bevelLight := StyleColor('--grid-header-bevel-light', TyRGBA(255, 255, 255, 255));
    bevelDark := StyleColor('--grid-header-bevel-dark', TyRGBA(128, 128, 128, 255));
  end;
  padStart := ScaleI(StyleMetric('--grid-header-padding-start', 6));
  padEnd := ScaleI(StyleMetric('--grid-header-padding-end', 4));
  { 激活态漏斗的颜色走主题(选中态的表头文字色);主题没给就退回普通墨色 ——
    绝不自己发明一个颜色。 }
  actHdrS := GridPart('TyGridHeaderSection', [tysSelected]);
  if tpTextColor in actHdrS.Present then accentInk := actHdrS.TextColor
  else accentInk := ink;

  { 鼠标底下那一段要不要点亮 —— hoHotTrack。这个标志一直是 published 的
    (TTyHeader.Options),而网格从来没读过它:用户在对象查看器里勾上它,
    列头一点反应都没有,于是整条列头看起来根本不像能点。
    (TTyTreeView 早就认这个标志了,网格一直漏着。)

    悬停样式**在循环外解析一次**:每段各解析一遍会把逐格样式那套记忆化带来的
    好处在列头上全赔掉。没在 hot-track 或者鼠标不在列头上时一次都不解析。 }
  hotTrack := (hoHotTrack in FHeader.Options) and (FHoverHeaderCol >= 0);
  if hotTrack then
    hotS := GridPart('TyGridHeaderSection', [tysHover]);

  { 按下去的那一段 —— goHeaderPushedLook。这个标志从前**没有进枚举**,理由写在
    docs/controls/grid.md 的对照表里:主题当时没有 TyGridHeaderSection:active,
    按下态解析出来会退回 base 的 `background: none`,与静止态一模一样 ——
    发布一个控件不照办的标志正是这一轮要清掉的缺陷类。规则补上了(themes/light.tycss),
    这里才是接线的地方。
    与 hotS 同样**在循环外解析一次**:每段各解析一遍会把逐格记忆化的好处全赔掉。 }
  pushed := (goHeaderPushedLook in Options) and (FPressedHeaderCol >= 0);
  if pushed then
    pushS := GridPart('TyGridHeaderSection', [tysActive]);
  { #197: a sorted and a filtered section may have a look of their own. }
  sortedS := GridPart('TyGridHeaderSorted', []);
  filteredS := GridPart('TyGridHeaderFiltered', []);

  imgList := HeaderImageList;

  { 列头带**在分组带之下**。没有分组时 bandTop = 0,与从前逐像素一致。 }
  bandTop := HeaderTopPx + GroupBandHeightPx;     { #345: below the grouping panel }

  for i := 0 to FHeader.Columns.Count - 1 do
  begin
    col := FHeader.Columns.Items[i];
    if not FHeader.Columns.Shown(col) then Continue;   { #344 }
    l := ColumnLeftPx(i);
    w := ColumnWidthPx(i);
    if (w <= 0) or (l >= M.ClientW) or (l + w <= 0) then Continue;
    { 正文列滚到冻结带底下的那一截不该露出来 —— 与单元格同一条裁剪规则。
      三个渲染器(这里、分组小计、页脚)从前各写一遍;RTL 下"被盖住的是哪一侧"
      跟着换边,三份里漏一份就是一条画反的裁剪。收口在 ClipColToBody。 }
    if not ClipColToBody(M, i, l, w) then Continue;

    r := Rect(l, bandTop, l + w, bandTop + AHeaderH);

    { 表头格自绘钩子:必填列标红、当前排序列高亮。
      从主题解析出来的值打底,宿主想改哪个改哪个。 }
    hdrBg := secS.Background;
    hdrHasBg := tpBackground in secS.Present;
    hdrInk := ink;
    if (i = FHeader.SortColumn) and (hoShowSortGlyphs in FHeader.Options) then
    begin
      if (tpBackground in sortedS.Present) and (sortedS.Background.Kind <> tfkNone) then
      begin
        hdrBg := sortedS.Background;
        hdrHasBg := True;
      end;
      if tpTextColor in sortedS.Present then hdrInk := sortedS.TextColor;
    end;
    if ColumnFilterActive(i) then
    begin
      if (tpBackground in filteredS.Present) and (filteredS.Background.Kind <> tfkNone) then
      begin
        hdrBg := filteredS.Background;
        hdrHasBg := True;
      end;
      if tpTextColor in filteredS.Present then hdrInk := filteredS.TextColor;
    end;
    { 鼠标底下那一段用 :hover 的那份。主题没给 hover 背景就退回普通那份 ——
      与本单元其余"皮肤没写就优雅退化"的地方同一条规矩。宿主钩子在后面,
      仍然压得过它。 }
    if hotTrack and (i = FHoverHeaderCol) then
    begin
      if (tpBackground in hotS.Present) and (hotS.Background.Kind <> tfkNone) then
      begin
        hdrBg := hotS.Background;
        hdrHasBg := True;
      end;
      if tpTextColor in hotS.Present then hdrInk := hotS.TextColor;
    end;
    { 按住的那一段压过 hover:鼠标当然还停在它上面,但"按下去"是更强的状态。
      顺序即优先级 —— 这一段必须在 hover 之后、宿主钩子之前。 }
    if pushed and (i = FPressedHeaderCol) then
    begin
      if (tpBackground in pushS.Present) and (pushS.Background.Kind <> tfkNone) then
      begin
        hdrBg := pushS.Background;
        hdrHasBg := True;
      end;
      if tpTextColor in pushS.Present then hdrInk := pushS.TextColor;
    end;
    hdrFontName := hdrS.FontName;
    hdrFontSize := ResolveFontSize(hdrS);
    hdrFontWeight := hdrS.FontWeight;
    { #488: the column title's own ink and font style; the host's hook still has the last word }
    if col is TTyGridColumn then
    begin
      if TTyGridColumn(col).TitleTextColor <> 0 then hdrInk := TTyGridColumn(col).TitleTextColor;
      if TTyGridColumn(col).TitleFontStyle <> [] then
        hdrFontWeight := TyFontWeightWithStyle(hdrFontWeight, TTyGridColumn(col).TitleFontStyle);
    end;
    if Assigned(FOnGetHeaderStyle) then
    begin
      FOnGetHeaderStyle(Self, i, hdrBg, hdrInk, hdrFontName, hdrFontSize, hdrFontWeight);
      hdrHasBg := hdrBg.Kind <> tfkNone;
    end;

    if hdrHasBg then
      P.FillBackground(r, hdrBg, 0);
    { #197: --grid-header-bevel: raised -- a button for a section, sunk while it is pressed. }
    if bevel then
      if pushed and (i = FPressedHeaderCol) then
        P.DrawEdge(r, 1, bevelDark, bevelLight)
      else
        P.DrawEdge(r, 1, bevelLight, bevelDark);

    { 这一段自己的**阅读空间**矩形。图标 / 标题 / 漏斗 / 排序徽标 / 排序三角
      五个槽位全部在它里面算,最后各自反射回屏幕 —— 一处定方向,五个槽一起换边。 }
    rr := ToReadingRect(r);

    { 排序列留出字形的位置,标题文字缩进一点。走 HeaderSortGlyphW ——
      HeaderFunnelCenterX 读的是同一个函数,不再各算一遍。 }
    gs := HeaderSortGlyphW(i);
    imgPad := 0;

    { 列头图标必须**先画、先累加 imgPad**,下面算 textR 时标题才让得出位。
      原先这一段在 textR 之后,于是 imgPad 恒为 0、标题不缩进,
      图标直接压在标题左端的字上。
      (当初那条测试只数"表头带里有没有红像素",图标画在字**上面**照样满足 ——
      测试对"压字"是瞎的。现在改成同时看标题墨的左右两端。) }
    imgIdx := col.ImageIndex;
    if (imgList <> nil) and (imgIdx >= 0) then
    begin
      imgSz := ScaleI(16);
      if imgSz > AHeaderH - ScaleI(4) then imgSz := AHeaderH - ScaleI(4);
      if imgSz > 0 then
      begin
        if imgIdx < TyImageCount(imgList) then
        begin
          { 图标贴在段的**起点**那一侧,与标题同侧。两分支同一条路。 }
          imgR := ToScreenRect(Rect(rr.Left + ScaleI(4), 0,
            rr.Left + ScaleI(4) + imgSz, 0));
          TyBlitImageScaled(P, imgList, imgIdx,
            imgR.Left, bandTop + (AHeaderH - imgSz) div 2, imgSz, False, hdrInk);
          Inc(imgPad, imgSz + ScaleI(4));
        end;
      end;
    end;

    textR := ToScreenRect(Rect(rr.Left + padStart + imgPad, r.Top,
      rr.Right - padEnd - gs, r.Bottom));
    if (col.Text <> '') and (textR.Right > textR.Left) then
      { 换行时不省略号截断 —— 两者一起开的话第二行永远画不出来。
        (B6 勾了"换行绘制(表头格同享)",但表头走的 P.DrawText
         没有 wordwrap 参数,于是那半句一直没落地。) }
      if FHeaderWordWrap then
        { 走网格自己的 DrawCellText —— 它已经支持换行且带文字缓存,
          在画笔上另造一个 wrapped 变体是重复第二条实现。 }
        DrawCellText(P, textR, col.Text, hdrFontName, hdrFontSize,
          hdrFontWeight, hdrInk, col.CaptionAlignment, tlCenter, True)
      else
        P.DrawText(textR, col.Text, hdrFontName, hdrFontSize,
          hdrFontWeight, hdrInk, col.CaptionAlignment, tlCenter, True);

    { 该列有筛选时,标题右侧留一个漏斗位(用向下箭头示意)。
      **正在过滤的列要点亮** —— 用户得一眼看出哪列在过滤中,
      否则"为什么少了几行"会变成一次排查。 }
    if ShowsFilterButton(i) then
    begin
      { **命中读的是同一个 HeaderFunnelCenterX**(HeaderFilterRect)。
        从前这里和那里各写一个式子,靠 `r.Right = l + w` 恰好相等。 }
      cx := HeaderFunnelCenterX(i);
      cy := bandTop + AHeaderH div 2;
      if ColumnFilterActive(i) then
        funnelInk := StyleColor('--grid-filter-icon-active-color', accentInk)
      else
        funnelInk := StyleColor('--grid-filter-icon-color', ink);
      TyDrawChevron(P, ActiveController,
        Rect(cx - ScaleI(5), cy - ScaleI(4), cx + ScaleI(5), cy + ScaleI(4)),
        tgChevronDown, funnelInk);
    end;

    { 多列排序徽标:第几顺位。做完多列排序不配套它,
      用户根本看不出"到底按哪几列排的、谁优先"。单列排序时不显示(没有歧义)。 }
    if (hoShowSortGlyphs in FHeader.Options) and (SortColumnCountOf > 1)
       and (SortRankOf(i) > 0) then
    begin
      textR := ToScreenRect(Rect(rr.Right - ScaleI(24), r.Top,
        rr.Right - ScaleI(14), r.Bottom));
      if textR.Right > textR.Left then
        P.DrawText(textR, IntToStr(SortRankOf(i)), hdrFontName,
          hdrFontSize - 2, hdrFontWeight, hdrInk, taCenter, tlCenter, False);
    end;

    { 排序方向的标记。 }
    if gs > 0 then
    begin
      cx := ToReadingX(rr.Right - ScaleI(10));   { 反射自逆,见 HeaderFunnelCenterX }
      cy := bandTop + AHeaderH div 2;
      if i = FHeader.SortColumn then
        DrawSortMark(P, Rect(cx - ScaleI(5), cy - ScaleI(4), cx + ScaleI(5), cy + ScaleI(4)),
          FHeader.SortDirection = sdAscending, ink)
      else
        { #197: --sort-glyph-unsorted: the hint that this column can be sorted. }
        DrawSortMark(P, Rect(cx - ScaleI(5), cy - ScaleI(4), cx + ScaleI(5), cy + ScaleI(4)),
          False, ink, True);
    end;

    { 分段之间的竖分隔线。 }
    if (sepW > 0) and (r.Right - sepW < M.ClientW) and (sepPx > 0) then
      PutRule(P, Rect(r.Right - sepW, bandTop + sepTop, r.Right, bandTop + sepTop + sepPx), False, line,
        sepOn, sepOff, bandTop + sepTop);
  end;
end;

{ 整表背景图。范围只影响**铺到哪个矩形**,不影响铺法 ——
  两件事分开,免得 3 种铺法 x 2 种范围写成 6 个分支。 }
procedure TTyCustomGrid.RenderBackgroundBitmap(P: TTyPainter;
  const M: TTyGridMetrics; const R: TRect);
var
  area, dst, oldClip: TRect;
  x, y, bw, bh: Integer;
  tile: TBGRABitmap;
begin
  if FBackgroundBitmap = nil then Exit;
  bw := FBackgroundBitmap.Width;
  bh := FBackgroundBitmap.Height;
  if (bw <= 0) or (bh <= 0) then Exit;

  area := R;
  if FBackgroundScope = gbsBodyOnly then
  begin
    { 正文窗格 = 除去列头/分组带/筛选行(上)与底部冻结带(下)。
      左边的行号槽/冻结列不减 —— 那些仍是"正文"的一部分。 }
    area.Top := M.FrozenTop;
    area.Bottom := M.ClientH - M.FrozenBottom;
  end;
  if (area.Right <= area.Left) or (area.Bottom <= area.Top) then Exit;

  oldClip := P.Bitmap.ClipRect;
  { 与外层裁剪**求交**,不覆盖 —— 快路径下外层夹着那条露出来的带。 }
  { area and the picture's size are layout pixels: one picture pixel is one layout pixel, as at
    S = 1, so on a 2x layer it is drawn S times its size (#83) -- scaled once and kept. }
  if not IntersectRect(dst, oldClip, P.Dev(area)) then Exit;
  P.Bitmap.ClipRect := dst;
  tile := FBackgroundBitmap;
  if (P.DeviceScale > 1) and (FBackgroundMode <> gbmStretch) then
  begin
    if (FBgTile = nil) or (FBgTileScale <> P.DeviceScale) then
    begin
      FreeAndNil(FBgTile);
      FBgTile := FBackgroundBitmap.Resample(P.Dev(bw), P.Dev(bh), rmSimpleStretch) as TBGRABitmap;
      FBgTileScale := P.DeviceScale;
      Inc(FBgTileBuilds);
    end;
    tile := FBgTile;
  end;
  try
    case FBackgroundMode of
      gbmStretch:
        P.Bitmap.StretchPutImage(P.Dev(area), FBackgroundBitmap, dmDrawWithTransparency);
      gbmCenter:
        begin
          dst := Rect(0, 0, bw, bh);
          OffsetRect(dst, (area.Left + area.Right - bw) div 2,
                          (area.Top + area.Bottom - bh) div 2);
          P.Bitmap.PutImage(P.Dev(dst.Left), P.Dev(dst.Top), tile, dmDrawWithTransparency);
        end;
      else
        begin
          y := area.Top;
          while y < area.Bottom do
          begin
            x := area.Left;
            while x < area.Right do
            begin
              P.Bitmap.PutImage(P.Dev(x), P.Dev(y), tile, dmDrawWithTransparency);
              Inc(x, bw);
            end;
            Inc(y, bh);
          end;
        end;
    end;
  finally
    P.Bitmap.ClipRect := oldClip;
  end;
end;

procedure TTyCustomGrid.RenderChrome(P: TTyPainter; const M: TTyGridMetrics);
var
  headerH, indW, bandH, ind0, ind1, ruleW, topH: Integer;
  fixR, shown: TRect;
begin
  { #345: the band above the header stack (the grouping panel) first; headerH is where the
    header stack ends, measured from the top of the control }
  topH := HeaderTopPx;
  if topH > 0 then RenderTopBand(P, M);
  headerH := topH;
  if hoVisible in FHeader.Options then
    headerH := topH + HeaderHeightPx + GroupBandHeightPx;
  { 行头槽与固定列区要从**整条表头区之下**开始 —— 筛选行也在表头这一侧,
    不减掉它的话行头槽会从筛选行底下钻上来。 }
  bandH := headerH + FilterRowHeightPx;

  { 次序 = 遮挡次序,且必须与 CellAt 的判定次序一致,否则"看到的"和"点到的"会错位。
    先画下层的行头槽与固定列,最后让列头带横跨整幅盖上去(含左上角)。 }

  { 行头槽:列头之下、阅读起点那一条(RTL 下在右)。位置走 IndicatorBandX ——
    与 CellAt / RowDividerAtY / MouseDown 的拖行手势读的是同一个来源。 }
  indW := 0;
  if FShowIndicator then indW := ScaleI(FIndicatorWidth);
  if IndicatorBandX(ind0, ind1) then
  begin
    FillRegion(P, Rect(ind0, bandH, ind1, M.ClientH), 'TyGridIndicator');
    RenderRowNumbers(P, M, bandH, ind0, ind1);
  end;

  { 固定列区:行头槽之后到冻结带尾缘。这一句写在**阅读空间**里
    (`[行头槽宽, 冻结带宽)` 与方向无关)再整条反射 —— 于是它必定与行头槽同侧,
    不会一块在左一块在右。写成 `Rect(indW, .., M.FrozenLeft, ..)` 就做不到:
    M.FrozenLeft 在 RTL 下装的是**右**冻结列。 }
  fixR := ToScreenRect(Rect(indW, bandH, FrozenWidthPx, M.ClientH));
  if fixR.Right > fixR.Left then FillRegion(P, fixR, 'TyGridFixed');

  { 列头带:横跨整幅宽度,盖住左上角 —— 与 CellAt 里"列头优先"一致。 }
  { #255: and only where the band being painted reaches it. A caption is drawn anew in every
    frame -- nothing keeps it, as the cells' texts are kept -- and one the clip cuts away
    whole still costs half of what it costs shown: with twelve columns that was most of the
    time a paint of one cell took, and of the strip a scroll uncovers. Everything the header
    draws lies inside this rectangle, so leaving it out changes no pixel. }
  if (headerH > topH)
     and IntersectRect(shown, P.Dev(Rect(0, topH, M.ClientW, headerH)), P.Bitmap.ClipRect) then
  begin
    FillRegion(P, Rect(0, topH, M.ClientW, headerH), 'TyGridHeader');
    { 分组带先画(在上),列头带画在它下面。 }
    RenderHeaderGroups(P, M);
    RenderHeaderSections(P, M, HeaderHeightPx);
    { #197: the rule under the band. Without a fill of its own a header needs it to read as one. }
    ruleW := ScaleI(StyleMetric('--grid-header-rule-width', 1));
    if ruleW > 0 then
      PutRule(P, Rect(0, headerH - ruleW, M.ClientW, headerH), True,
        TyColorToBGRA(StyleColor('--grid-header-rule-color', CurrentStyle.BorderColor)), 0, 0, 0);
  end;

  { 内嵌筛选行:紧贴列头之下,同样横跨整幅宽度。 }
  if FilterRowHeightPx > 0 then
    RenderFilterRow(P, M, headerH);
end;

procedure TTyCustomGrid.RenderCells(P: TTyPainter; const M: TTyGridMetrics;
  const AFrame: TTyStyleSet);
begin
  { 基类不画内容:它不知道数据从哪来。TTyDrawGrid / TTyStringGrid 改写。 }
end;

function TTyCustomGrid.FilterRowText(ACol: Integer): string;
begin
  Result := '';      { 基类没有过滤模型 }
end;

function TTyCustomGrid.NodeLevelOf(ARow: Integer): Integer;
begin
  Result := 0;
  if (FTreeColumn < 0) or (ARow < 0) or (ARow >= FRowCount) then Exit;
  { #271: from the index, read once for all rows -- not one host call per question }
  EnsureTreeIndex;
  if ARow < Length(FTreeLevels) then Result := FTreeLevels[ARow];
end;

function TTyCustomGrid.NodeHasChildren(ARow: Integer): Boolean;
begin
  Result := False;
  if (FTreeColumn < 0) or (ARow < 0) or (ARow >= FRowCount) then Exit;
  if Assigned(FOnGetHasChildren) then FOnGetHasChildren(Self, ARow, Result)
  else Result := NodeChildCount(ARow) > 0;
end;

function TTyCustomGrid.NodeCollapsedOf(ARow: Integer): Boolean;
begin
  Result := False;
end;

function TTyCustomGrid.TreeInForce: Boolean;
begin
  Result := FTreeColumn >= 0;
end;

procedure TTyCustomGrid.DropTreeIndex;
begin
  FTreeIdxValid := False;
end;

procedure TTyCustomGrid.EnsureTreeIndex;
var
  i, raw, lvl, prev, depth: Integer;
  { last[d] = the latest row seen at depth d; only depths 0..depth-1 are live }
  last: array of Integer;
begin
  if FTreeIdxValid and (Length(FTreeLevels) = FRowCount) then Exit;
  if FTreeIdxBuilding then Exit;       { a host that asks inside OnGetNodeLevel }
  FTreeIdxBuilding := True;
  try
    SetLength(FTreeLevels, FRowCount);
    SetLength(FTreeParents, FRowCount);
    SetLength(FTreeChildCounts, FRowCount);
    SetLength(FTreeNextSibling, FRowCount);
    Inc(FTreeIdxGen);                          { #352 }
    if TreeFromKeys then
    begin
      BuildTreeIndexFromKeys;                  { #348 }
      FTreeIdxValid := True;
      Exit;
    end;
    SetLength(FTreePre, 0);                    { the rows are in pre-order themselves }
    SetLength(FTreePrePos, 0);
    SetLength(last, 16);
    depth := 0;
    prev := -1;
    for i := 0 to FRowCount - 1 do
    begin
      raw := 0;
      if Assigned(FOnGetNodeLevel) then FOnGetNodeLevel(Self, i, raw);
      { a negative level is a root; a jump of more than one counts as one deeper }
      lvl := raw;
      if lvl < 0 then lvl := 0;
      if lvl > prev + 1 then lvl := prev + 1;
      prev := lvl;
      FTreeLevels[i] := lvl;
      FTreeChildCounts[i] := 0;
      FTreeNextSibling[i] := False;
      { live depths are 0..depth-1, so last[lvl] is this row's previous sibling when
        lvl < depth; deeper ones belonged to that sibling's subtree and are closed }
      if lvl < depth then FTreeNextSibling[last[lvl]] := True;
      if lvl > 0 then
      begin
        FTreeParents[i] := last[lvl - 1];
        Inc(FTreeChildCounts[last[lvl - 1]]);
      end
      else
        FTreeParents[i] := -1;
      if lvl >= Length(last) then SetLength(last, Length(last) * 2);
      last[lvl] := i;
      depth := lvl + 1;
    end;
    FTreeIdxValid := True;
  finally
    FTreeIdxBuilding := False;
  end;
end;

function TTyCustomGrid.TreeFromKeys: Boolean;
begin
  Result := False;
end;

function TTyCustomGrid.TreeKeyText(ARow: Integer; AParent: Boolean): string;
begin
  Result := '';
end;

procedure TTyCustomGrid.TreeStartOver;
begin
end;

{$push}{$Q-}{$R-}
{ FNV-1a over the bytes of AText: the key table's hash }
function TyGridKeyHash(const AText: string): LongWord;
var
  k: Integer;
begin
  Result := 2166136261;
  for k := 1 to Length(AText) do
    Result := (Result xor Ord(AText[k])) * 16777619;
end;
{$pop}

procedure TTyCustomGrid.BuildTreeIndexFromKeys;
var
  n, i, j, p, d, len, mask, sp, pos, cur: Integer;
  h: LongWord;
  keys, pars: array of string;
  { open addressing: 1 + the first row with a key, 0 for an empty slot }
  table: array of Integer;
  { 0 not yet walked, 1 on the walk under way, 2 settled }
  state, path, pathAt: array of Integer;
  firstKid, lastKid, nextSib, stack: array of Integer;

  function RowOfKey(const AKey: string): Integer;
  var s: LongWord;
  begin
    s := TyGridKeyHash(AKey) and LongWord(mask);
    while table[s] <> 0 do
    begin
      if keys[table[s] - 1] = AKey then Exit(table[s] - 1);
      s := (s + 1) and LongWord(mask);
    end;
    Result := -1;
  end;

begin
  n := FRowCount;
  SetLength(keys, n);
  SetLength(pars, n);
  for i := 0 to n - 1 do
  begin
    keys[i] := TreeKeyText(i, False);
    pars[i] := TreeKeyText(i, True);
  end;
  { the key table, at most half full; a key two rows share names the first of them }
  len := 16;
  while len < 2 * n do len := len * 2;
  mask := len - 1;
  SetLength(table, len);
  for i := 0 to len - 1 do table[i] := 0;
  for i := 0 to n - 1 do
  begin
    if keys[i] = '' then Continue;           { an empty key names no row }
    h := TyGridKeyHash(keys[i]) and LongWord(mask);
    while (table[h] <> 0) and (keys[table[h] - 1] <> keys[i]) do
      h := (h + 1) and LongWord(mask);
    if table[h] = 0 then table[h] := i + 1;
  end;
  { each row's parent: the row its parent text names; empty or nobody is a root (and itself
    is a loop of one, below) }
  for i := 0 to n - 1 do
  begin
    p := -1;
    if pars[i] <> '' then p := RowOfKey(pars[i]);
    FTreeParents[i] := p;
    FTreeChildCounts[i] := 0;
    FTreeNextSibling[i] := False;
  end;
  { loops: walk up from each row not yet walked; a walk that comes back to a row of its own
    found a loop, and every row of that loop becomes a root -- shown, not lost }
  SetLength(state, n);
  SetLength(path, n);
  SetLength(pathAt, n);
  for i := 0 to n - 1 do state[i] := 0;
  for i := 0 to n - 1 do
  begin
    if state[i] <> 0 then Continue;
    len := 0;
    j := i;
    while (j >= 0) and (state[j] = 0) do
    begin
      state[j] := 1;
      path[len] := j;
      pathAt[j] := len;
      Inc(len);
      j := FTreeParents[j];
    end;
    if (j >= 0) and (state[j] = 1) then
      for d := pathAt[j] to len - 1 do FTreeParents[path[d]] := -1;
    for d := 0 to len - 1 do state[path[d]] := 2;
  end;
  { children lists in data order (slot p + 1, slot 0 the roots), counts, next siblings }
  SetLength(firstKid, n + 1);
  SetLength(lastKid, n + 1);
  SetLength(nextSib, n);
  for i := 0 to n do begin firstKid[i] := -1; lastKid[i] := -1; end;
  for i := 0 to n - 1 do
  begin
    nextSib[i] := -1;
    p := FTreeParents[i];
    if p >= 0 then Inc(FTreeChildCounts[p]);
    if lastKid[p + 1] < 0 then
      firstKid[p + 1] := i
    else
    begin
      nextSib[lastKid[p + 1]] := i;
      FTreeNextSibling[lastKid[p + 1]] := True;
    end;
    lastKid[p + 1] := i;
  end;
  { the pre-order walk gives each row its level and its place }
  SetLength(FTreePre, n);
  SetLength(FTreePrePos, n);
  SetLength(stack, 16);
  pos := 0;
  sp := 0;
  cur := firstKid[0];
  repeat
    while cur >= 0 do
    begin
      p := FTreeParents[cur];
      if p < 0 then FTreeLevels[cur] := 0 else FTreeLevels[cur] := FTreeLevels[p] + 1;
      FTreePre[pos] := cur;
      FTreePrePos[cur] := pos;
      Inc(pos);
      if firstKid[cur + 1] >= 0 then
      begin
        if sp >= Length(stack) then SetLength(stack, 2 * Length(stack));
        stack[sp] := nextSib[cur];
        Inc(sp);
        cur := firstKid[cur + 1];
      end
      else
        cur := nextSib[cur];
    end;
    if sp = 0 then Break;
    Dec(sp);
    cur := stack[sp];
  until False;
end;

function TTyCustomGrid.TreePreRow(APos: Integer): Integer;
begin
  EnsureTreeIndex;
  if (APos >= 0) and (APos < Length(FTreePre)) then
    Result := FTreePre[APos]
  else
    Result := APos;
end;

function TTyCustomGrid.TreePrePos(ARow: Integer): Integer;
begin
  EnsureTreeIndex;
  if (ARow >= 0) and (ARow < Length(FTreePrePos)) then
    Result := FTreePrePos[ARow]
  else
    Result := ARow;
end;

function TTyCustomGrid.NodeParent(ARow: Integer): Integer;
begin
  Result := -1;
  if (FTreeColumn < 0) or (ARow < 0) or (ARow >= FRowCount) then Exit;
  EnsureTreeIndex;
  if ARow < Length(FTreeParents) then Result := FTreeParents[ARow];
end;

function TTyCustomGrid.NodeChildCount(ARow: Integer): Integer;
begin
  Result := 0;
  if (FTreeColumn < 0) or (ARow < 0) or (ARow >= FRowCount) then Exit;
  EnsureTreeIndex;
  if ARow < Length(FTreeChildCounts) then Result := FTreeChildCounts[ARow];
end;

function TTyCustomGrid.NodeHasNextSibling(ARow: Integer): Boolean;
begin
  Result := False;
  if (FTreeColumn < 0) or (ARow < 0) or (ARow >= FRowCount) then Exit;
  EnsureTreeIndex;
  if ARow < Length(FTreeNextSibling) then Result := FTreeNextSibling[ARow];
end;

procedure TTyCustomGrid.TreeChanged;
begin
  DropTreeIndex;
  InvalidateGridOrder;
  UpdateScrollBars;
  Invalidate;
end;

procedure TTyCustomGrid.SetOnGetNodeLevel(AValue: TTyGridNodeLevelEvent);
begin
  FOnGetNodeLevel := AValue;
  { without a tree column nothing reads it (setting TreeColumn drops the index), and while a
    form loads nothing is shown yet: no rebuild and no repaint then }
  if FTreeColumn < 0 then Exit;
  if csLoading in ComponentState then
  begin
    DropTreeIndex;
    Exit;
  end;
  TreeChanged;
end;

procedure TTyCustomGrid.SetOnGetHasChildren(AValue: TTyGridHasChildrenEvent);
begin
  FOnGetHasChildren := AValue;
  if FTreeColumn < 0 then Exit;       { as SetOnGetNodeLevel }
  if csLoading in ComponentState then
  begin
    DropTreeIndex;
    Exit;
  end;
  TreeChanged;
end;

function TTyCustomGrid.TreeContentLeft(ACol, ARow: Integer): Integer;
begin
  Result := 0;
  { #359: a grouped string grid's tree column is a plain column -- no indent }
  if not TreeInForce or (ACol <> FTreeColumn) then Exit;
  { 每一级缩进一格,再给三角留出一格宽 —— 有没有孩子都留,
    否则同级的兄弟会因为"有没有孩子"而左右错开。
    #280: under --grid-tree-root: 0 every level one step less -- a root none at all.
    #357: then the check box and icon slots, when the string grid has them. }
  Result := TreeMarkEnd(ARow) + TreeAdornWidth(ARow);
end;

function TTyCustomGrid.TreeMarkEnd(ARow: Integer): Integer;
begin
  Result := (TreeSlotLevel(ARow) + 1) * ScaleI(FTreeIndent);
end;

function TTyCustomGrid.TreeAdornWidth(ARow: Integer): Integer;
begin
  Result := 0;
end;

procedure TTyCustomGrid.DrawTreeAdornments(P: TTyPainter; ARow, ADisplayPos: Integer;
  AInk: TTyColor; const AFrame: TTyStyleSet);
begin
end;

function TTyCustomGrid.TreeSlotLevel(ARow: Integer): Integer;
begin
  Result := NodeLevelOf(ARow);
  if FTreeRootFlat then Dec(Result);
end;

function TTyCustomGrid.TreeSlotLineX(const ACellR: TRect; ALevel, ASize: Integer): Integer;
begin
  Result := ACellR.Left + ALevel * ScaleI(FTreeIndent) + ASize div 2;
end;

function TTyCustomGrid.TreeMarkBoxed: Boolean;
begin
  Result := TyGridTreeExpanderOf(StyleToken(TyGridTreeExpanderToken, 'chevron')) = tePlusMinus;
end;

function TTyCustomGrid.TreeLinesInForce: TTyGridTreeLines;
begin
  Result := TyGridTreeLinesOf(StyleToken(TyGridTreeLinesToken, 'none'));
  if Result = tlTheme then Result := tlNone;      { a word it does not know: none, as before }
end;

function TTyCustomGrid.TreeButtonsShown: Boolean;
begin
  Result := Trim(StyleToken(TyGridTreeButtonsToken, '1')) <> '0';
end;

function TTyCustomGrid.TreeLineColor(const AFrame: TTyStyleSet): TBGRAPixel;
var
  tv: TTyStyleSet;
begin
  if StyleToken('--grid-tree-lines-color', '') <> '' then
    Exit(TyColorToBGRA(StyleColor('--grid-tree-lines-color', AFrame.BorderColor)));
  { #350: the colour a tree view's lines have in the same theme, as the tree view works it
    out -- its --treeview-lines-color, or its border colour. It was the grid lines' colour,
    which a tree view next to the grid does not use. }
  tv := ActiveController.Model.ResolveStyle('TyTreeView', '', []);
  Result := TyColorToBGRA(StyleColor('--treeview-lines-color', tv.BorderColor));
end;

procedure TTyCustomGrid.DrawTreeLines(P: TTyPainter; ARow: Integer;
  const AFrame: TTyStyleSet);
var
  vis: TRect;
begin
  if FTreeColumn < 0 then Exit;
  if not (TreeLinesInForce in [tlGuides, tlClassic]) then Exit;
  vis := CellVisibleRect(FTreeColumn, ARow);
  if IsRectEmpty(vis) then Exit;
  { the geometry TreeMarkRect gives the mark, so that the lines meet it: laid out in the
    whole cell (#287), as its text is, and cut below to the part in view }
  DrawTreeLinesIn(P, ARow, DataToDisplay(ARow), CellRect(FTreeColumn, ARow), vis, True, AFrame);
end;

procedure TTyCustomGrid.DrawTreeLinesIn(P: TTyPainter; ANode, APos: Integer;
  const ACell, AVis: TRect; AOwn: Boolean; const AFrame: TTyStyleSet);
var
  kind: TTyTreeLinesKind;
  pen: TTyTreeLinePen;
  cell, cellR, oldClip, clipR: TRect;
  sz, slot, a, aSlot, half, rowTop, rowH, contentTop, pos: Integer;

  { a reading-space x on screen: one pixel reflected as ToScreenRect reflects a rect }
  function PX(AX: Integer): Integer;
  begin
    Result := ToScreenRect(Rect(AX, 0, AX + 1, 1)).Left;
  end;

begin
  case TreeLinesInForce of
    tlGuides:  kind := tlkGuides;
    tlClassic: kind := tlkClassic;
  else
    Exit;
  end;
  cell := ACell;
  cellR := ToReadingRect(cell);
  rowTop := cell.Top;
  rowH := cell.Bottom - cell.Top;
  sz := ScaleI(FTreeIndent);
  if sz > rowH then sz := rowH;
  { #280: the dash pattern is anchored to the content, as the tree view's is: its origin is
    where the content's top and this cell's left edge are on screen. It was the screen's top
    edge, and a grid keeps its picture when it scrolls and paints only the strip that comes
    into view -- the dashes of that strip did not meet the ones kept unless the scroll was a
    whole number of dash periods. }
  TyGridRowExtent(APos, GridMetrics, contentTop, a);
  pen := TyTreeLinePen(P, TreeLineColor(AFrame),
    Trim(StyleToken('--grid-tree-lines-style', 'solid')), cell.Left, cell.Top - contentTop);
  oldClip := P.Bitmap.ClipRect;
  if not IntersectRect(clipR, oldClip, P.Dev(AVis)) then Exit;
  P.Bitmap.ClipRect := clipR;
  try
    { the ancestors' verticals: guides always, classic while the ancestor has a sibling SHOWN
      below this row (not one in the data: after a sort or a filter the line ran on past the
      last shown sibling to the bottom of the grid) }
    pos := APos;
    { #358: through a footer row of ANode, classic lines take ANode's own level too -- its line
      runs on to a sibling shown below; its children's guide ends at its last child }
    if AOwn or (kind <> tlkClassic) then a := NodeParent(ANode) else a := ANode;
    while a >= 0 do
    begin
      aSlot := TreeSlotLevel(a);
      if aSlot >= 0 then
        TyTreeAncestorLine(pen, kind, PX(TreeSlotLineX(cellR, aSlot, sz)), rowTop, rowH,
          (kind = tlkClassic) and TreeLineContinues(a, pos));
      a := NodeParent(a);
    end;
    { classic: the row's own elbow, to where its content starts. #350: a root has none, as a
      root of the tree view has none -- the roots were joined by a line of their own, which
      the tree view never drew. }
    slot := TreeSlotLevel(ANode);
    if AOwn and (kind = tlkClassic) and (slot >= 0) and (NodeParent(ANode) >= 0) then
    begin
      half := 0;
      { #347: no box where no mark is drawn -- the elbow runs through the junction }
      if TreeMarkBoxed and TreeButtonsShown and NodeHasChildren(ANode) then
      begin
        half := TreeBoxHalf(P, ANode);    { the box as DrawTreeMark sizes it }
        if half < 1 then half := 0;
      end;
      { a node's line always comes down from its parent's row. #357: to the end of the mark's
        slot, as the tree view's runs to its indent: a check box or an icon is not crossed }
      TyTreeOwnElbow(pen, PX(TreeSlotLineX(cellR, slot, sz)), rowTop, rowH,
        PX(cellR.Left + TreeMarkEnd(ANode)), TreeLineContinues(ANode, pos),
        half);
    end;
  finally
    P.Bitmap.ClipRect := oldClip;
  end;
end;

function TTyCustomGrid.TreeLineContinues(ANode, APos: Integer): Boolean;
begin
  { the base grid shows every row in data order }
  Result := NodeHasNextSibling(ANode);
end;

procedure TTyCustomGrid.DrawTreeMark(P: TTyPainter; ARow: Integer; const ARect: TRect;
  ACollapsed: Boolean; AColor: TTyColor; const AFrame: TTyStyleSet);
var
  vis, cell, cellR, oldClip, clipR: TRect;
  sz, half: Integer;
begin
  { #287: laid out in the whole cell, drawn only where the cell is in view (and where this
    paint paints) }
  vis := CellVisibleRect(FTreeColumn, ARow);
  oldClip := P.Bitmap.ClipRect;
  if not IntersectRect(clipR, oldClip, P.Dev(vis)) then Exit;
  P.Bitmap.ClipRect := clipR;
  try
    if not TreeMarkBoxed then
    begin
      DrawToggleGlyph(P, ARect, ACollapsed, AColor);
      Exit;
    end;
    { the box sits on the row's own line, where the classic elbow stops at its edges }
    half := TreeBoxHalf(P, ARow);
    if half < 1 then Exit;
    cell := CellRect(FTreeColumn, ARow);
    cellR := ToReadingRect(cell);
    sz := ScaleI(FTreeIndent);
    if sz > cell.Bottom - cell.Top then sz := cell.Bottom - cell.Top;
    TyTreeExpanderBox(P,
      ToScreenRect(Rect(TreeSlotLineX(cellR, TreeSlotLevel(ARow), sz), 0,
        TreeSlotLineX(cellR, TreeSlotLevel(ARow), sz) + 1, 1)).Left,
      cell.Top + (cell.Bottom - cell.Top) div 2,
      half, TreeLineColor(AFrame), AColor, not ACollapsed);
  finally
    P.Bitmap.ClipRect := oldClip;
  end;
end;

function TTyCustomGrid.TreeToggleRect(ARow: Integer): TRect;
begin
  { #287: what is drawn of the mark, and so what can be clicked: the mark's rectangle in the
    whole cell cut to the part of the cell in view. A click on the part of a mark that is
    under the frozen columns or out of view hits nothing. }
  if not IntersectRect(Result, TreeMarkRect(ARow), CellVisibleRect(FTreeColumn, ARow)) then
    Result := Rect(0, 0, 0, 0);
end;

function TTyCustomGrid.TreeMarkRect(ARow: Integer): TRect;
var
  cell, cellR: TRect;
  ind, sz, cx, cy, slot: Integer;
begin
  Result := Rect(0, 0, 0, 0);
  { #359: no mark on a grouped grid's tree column, and so none to click }
  if not TreeInForce then Exit;
  { #347: --grid-tree-buttons: 0 -- no mark is drawn, and none is there to click }
  if not TreeButtonsShown then Exit;
  if not NodeHasChildren(ARow) then Exit;      { 没孩子就没有三角可点 }
  slot := TreeSlotLevel(ARow);
  if slot < 0 then Exit;                       { #280: --grid-tree-root: 0, a root }

  { #287: the whole cell, as the text is laid out in it -- not the part in view, which put the
    mark of a cell half under the frozen columns 30 px further in, on top of its text }
  cell := CellRect(FTreeColumn, ARow);
  if IsRectEmpty(cell) then Exit;

  ind := ScaleI(FTreeIndent);
  sz := ind;
  if sz > cell.Bottom - cell.Top then sz := cell.Bottom - cell.Top;
  { 三角落在**它这一级的缩进槽**里 —— 也就是内容起点往回那一格。
    格子内部先在**格子自己的阅读空间**里算(cellR),最后整块反射回屏幕:
    缩进方向、三角、以及 RenderCells 里 `Inc(textR.Left, TreeContentLeft)`
    那一步于是同时换向,不会出现"缩进往右、三角在左"。
    绘制与命中读的都是这一个矩形,所以换边时点击面一定跟着。 }
  cellR := ToReadingRect(cell);
  cx := cellR.Left + slot * ind;
  cy := cell.Top + ((cell.Bottom - cell.Top) - sz) div 2;
  Result := Rect(cx, cy, cx + sz, cy + sz);
  if Result.Right > cellR.Right then Result.Right := cellR.Right;
  if Result.Right <= Result.Left then Exit(Rect(0, 0, 0, 0));
  { #280: a boxed +/- that cannot be drawn inside the mark's rectangle is not drawn, and so
    is not there to click either }
  if TreeMarkBoxed and (TreeBoxLimit(ARow) < 1) then Exit(Rect(0, 0, 0, 0));
  Result := ToScreenRect(Result);
end;

function TTyCustomGrid.TreeBoxLimit(ARow: Integer): Integer;
var
  cell, cellR: TRect;
  ind, sz, slot, slotL, slotR, markT, cx, cy: Integer;
begin
  Result := 0;
  if FTreeColumn < 0 then Exit;
  slot := TreeSlotLevel(ARow);
  if slot < 0 then Exit;
  cell := CellRect(FTreeColumn, ARow);
  if IsRectEmpty(cell) then Exit;
  { the geometry of TreeMarkRect, and the centre DrawTreeMark gives the box (the row's line),
    in the cell's reading space; the box reaches Result px from the centre each way }
  cellR := ToReadingRect(cell);
  ind := ScaleI(FTreeIndent);
  sz := ind;
  if sz > cell.Bottom - cell.Top then sz := cell.Bottom - cell.Top;
  slotL := cellR.Left + slot * ind;
  slotR := slotL + sz;
  { short of the cell's far edge by a pixel: the grid line between two columns lies on it }
  if slotR > cellR.Right - 1 then slotR := cellR.Right - 1;
  markT := cell.Top + ((cell.Bottom - cell.Top) - sz) div 2;
  cx := TreeSlotLineX(cellR, slot, sz);
  cy := cell.Top + (cell.Bottom - cell.Top) div 2;
  Result := Math.Min(Math.Min(cx - slotL, slotR - 1 - cx),
                     Math.Min(cy - markT, markT + sz - 1 - cy));
end;

function TTyCustomGrid.TreeBoxHalf(P: TTyPainter; ARow: Integer): Integer;
var
  cell: TRect;
begin
  { the tree view's size (TyTreeBoxHalf: 9 px at 96 dpi, less in a low row), but never more
    than the slot holds: under a TreeIndent below 9 or in a column cut short it spilled into
    the next slot or the text, and past the rectangle that is clicked }
  cell := CellRect(FTreeColumn, ARow);
  Result := Math.Min(TyTreeBoxHalf(P, cell.Bottom - cell.Top), TreeBoxLimit(ARow));
end;

procedure TTyCustomGrid.DrawToggleGlyph(P: TTyPainter; const ARect: TRect;
  ACollapsed: Boolean; AColor: TTyColor);
begin
  { 全库同一个展开标记:大小取 --glyph-chevron-size,槽位只管放在哪。 }
  if not ACollapsed then
    TyDrawChevron(P, ActiveController, ARect, tgChevronDown, AColor)
  else if RtlLayout then
    { 令牌显式写出 —— 与 CheckBox/CheckComboBox 的勾选框同一种写法。皮肤要能替换
      这一向,和它能替换其余每一个 glyph 一样;而 tyControls.Base 里那张
      kind→token 派生表还没有收录它,这里就不去赌它收录了没有。 }
    TyDrawChevron(P, ActiveController, ARect, tgChevronLeft, AColor)
  else
    TyDrawChevron(P, ActiveController, ARect, tgChevronRight, AColor);
end;

procedure TTyCustomGrid.SetTreeColumn(AValue: Integer);
begin
  if AValue < -1 then AValue := -1;
  if FTreeColumn = AValue then Exit;
  { #352: a tree comes into being; moved to another column it is the same tree }
  if (FTreeColumn < 0) and (AValue >= 0) then TreeStartOver;
  FTreeColumn := AValue;
  InvalidateGridOrder;      { 折叠会改变显示序 }
  UpdateScrollBars;
  Invalidate;
end;

procedure TTyCustomGrid.SetTreeIndent(AValue: Integer);
begin
  if AValue < 1 then AValue := 1;
  if FTreeIndent = AValue then Exit;
  FTreeIndent := AValue;
  Invalidate;
end;

procedure TTyCustomGrid.RenderFilterRow(P: TTyPainter; const M: TTyGridMetrics;
  ATop: Integer);
var
  fs: TTyStyleSet;
  i, l, w, h: Integer;
  col: TTyColumn;
  r, inner: TRect;
  txt: string;
  ink: TTyColor;
begin
  h := FilterRowHeightPx;
  if h <= 0 then Exit;

  fs := GridPart('TyGridFilterRow', []);

  { 整条带先铺底 —— 与列头带一样横跨整幅宽度(含行头槽上方那一块)。 }
  r := Rect(0, ATop, M.ClientW, ATop + h);
  if (tpBackground in fs.Present) and (fs.Background.Kind <> tfkNone) then
    P.FillBackground(r, fs.Background, 0);

  if tpTextColor in fs.Present then ink := fs.TextColor
  else ink := CurrentStyle.TextColor;

  for i := 0 to FHeader.Columns.Count - 1 do
  begin
    col := TTyColumn(FHeader.Columns.Items[i]);
    if not FHeader.Columns.Shown(col) then Continue;   { #344 }
    l := ColumnLeftPx(i);
    w := ColumnWidthPx(i);
    if w <= 0 then Continue;
    if (l >= M.ClientW) or (l + w <= 0) then Continue;

    { 每列一个输入位。内缩一点,让它看起来是个可以打字的框而不是一格表头。
      内缩量是逻辑像素:BeginFilterEdit 把真正的编辑框摆在同一个矩形上,两边用同一个
      ScaleI(2),画出来的框和点出来的框才是同一个。 }
    inner := Rect(l + ScaleI(2), ATop + ScaleI(2), l + w - ScaleI(2), ATop + h - ScaleI(2));
    if inner.Right <= inner.Left then Continue;
    if tpBorderColor in fs.Present then
      P.StrokeBorder(inner, 0, 1, fs.BorderColor);

    txt := FilterRowText(i);
    if txt = '' then Continue;
    DrawCellText(P, Rect(inner.Left + ScaleI(4), inner.Top, inner.Right - ScaleI(4), inner.Bottom),
      txt, fs.FontName, ResolveFontSize(fs), fs.FontWeight,
      ink, taLeftJustify, tlCenter);
  end;
end;

procedure TTyCustomGrid.RenderHeaderGroups(P: TTyPainter; const M: TTyGridMetrics);
var
  i, l, r0, h, lvlH, lastCol: Integer;
  g: TTyGridHeaderGroup;
  secS, hdrS: TTyStyleSet;
  ink: TTyColor;
  rc: TRect;
  line: TBGRAPixel;
begin
  h := GroupBandHeightPx;
  if h <= 0 then Exit;

  hdrS := GridPart('TyGridHeader', CurrentStates);
  secS := GridPart('TyGridHeaderGroup', CurrentStates);
  if tpTextColor in secS.Present then ink := secS.TextColor
  else if tpTextColor in hdrS.Present then ink := hdrS.TextColor
  else ink := CurrentStyle.TextColor;
  line := TyColorToBGRA(OverrideColor('--grid-header-separator-color', hdrS.BorderColor));

  lvlH := ScaleI(FGroupHeaderHeight);
  for i := 0 to FHeaderGroups.Count - 1 do
  begin
    g := TTyGridHeaderGroup(FHeaderGroups.Items[i]);
    { 每一级画在自己那一条里(0 级最上)。从前这里是
      `if g.Level <> 0 then Continue` —— 非零级直接被丢掉。 }
    if (g.Level < 0) or (g.Level >= GroupLevelCount) then Continue;
    if (g.FirstCol < 0) or (g.FirstCol >= FHeader.Columns.Count) then Continue;

    { 跨列 = 首列与末列的并集。列宽/拖动重排都自动跟着走,
      因为两端都取自 ColumnLeftPx —— 列轴的唯一出处。
      走 ColumnSpanX 而不是 `首列左缘 .. 末列右缘`:RTL 下首列在右,
      后者是一个反向矩形,整条分组带一个像素都画不出来。 }
    if g.LastCol < FHeader.Columns.Count then
      lastCol := g.LastCol
    else
      lastCol := FHeader.Columns.Count - 1;
    if not ColumnSpanX(g.FirstCol, lastCol, l, r0) then Continue;

    rc := Rect(l, HeaderTopPx + g.Level * lvlH, r0, HeaderTopPx + (g.Level + 1) * lvlH);   { #345 }
    if tpBackground in secS.Present then
      P.FillBackground(rc, secS.Background, 0);
    if g.Text <> '' then
      P.DrawText(Rect(rc.Left + ScaleI(4), rc.Top, rc.Right - ScaleI(4), rc.Bottom),
        g.Text, hdrS.FontName, ResolveFontSize(hdrS), hdrS.FontWeight, ink,
        g.Alignment, tlCenter, True);
    if rc.Right - 1 < M.ClientW then
      P.DrawRule(rc.Right - 1, rc.Top, rc.Right - 1, rc.Bottom, line);
    { 级与级之间也要有分隔,否则两级看起来是一整块。 }
    if rc.Bottom < HeaderTopPx + h then
      P.DrawRule(rc.Left, rc.Bottom - 1, rc.Right, rc.Bottom - 1, line);
  end;

  { 分组带与列头带之间的横分隔线。 }
  P.DrawRule(0, HeaderTopPx + h - 1, M.ClientW, HeaderTopPx + h - 1, line);
end;

procedure TTyCustomGrid.RenderCellBorders(P: TTyPainter; const M: TTyGridMetrics);
var
  slot: Integer;   { 绘制槽位 }
  firstRow, lastRow, row, i, dataRow, w: Integer;
  col: TTyColumn;
  b: TTyGridCellBorders;
  cell: TRect;
  px: TBGRAPixel;
begin
  { 没人接钩子 = 没有逐格边框。整个遍历都省掉。 }
  if not Assigned(FOnGetCellBorder) then Exit;
  { 走绘制槽位:顶部固定行 + 正文窗口(固定行不在正文窗口里)。 }
  if not TyGridDrawSlots(M, firstRow, lastRow) then Exit;

  for slot := firstRow to lastRow do
  begin
    row := TyGridRowAtSlot(slot, M);
    if row < 0 then Continue;
    for i := 0 to FHeader.Columns.Count - 1 do
    begin
      col := TTyColumn(FHeader.Columns.Items[i]);
      if not FHeader.Columns.Shown(col) then Continue;   { #344 }
      dataRow := DisplayToData(row);
      { 分组行不是数据行(它的"数据行号"是负数),它有自己的渲染路径。
        不挡的话宿主的钩子每帧都会收到 ARow = -1, -2 …,
        而按行号索引自己的数据正是这个钩子最正常的用法 —— 于是在**绘制里**崩。 }
      if dataRow < 0 then Continue;

      b := Default(TTyGridCellBorders);
      b.Width := 1;
      b.Color := CurrentStyle.BorderColor;
      FOnGetCellBorder(Self, i, dataRow, b);
      if not (b.Left or b.Top or b.Right or b.Bottom) then Continue;

      cell := CellVisibleRect(i, dataRow);
      if IsRectEmpty(cell) then Continue;
      w := ScaleI(b.Width);
      if w < 1 then w := 1;
      px := TyColorToBGRA(b.Color);

      { 边框画在单元格**内侧** —— 与 StrokeBorder 同一条约定,
        免得相邻两格的边框互相盖住半个像素。 }
      if b.Top then
        P.Bitmap.FillRect(P.Dev(Rect(cell.Left, cell.Top, cell.Right, cell.Top + w)), px, dmSet);
      if b.Bottom then
        P.Bitmap.FillRect(P.Dev(Rect(cell.Left, cell.Bottom - w, cell.Right, cell.Bottom)), px, dmSet);
      if b.Left then
        P.Bitmap.FillRect(P.Dev(Rect(cell.Left, cell.Top, cell.Left + w, cell.Bottom)), px, dmSet);
      if b.Right then
        P.Bitmap.FillRect(P.Dev(Rect(cell.Right - w, cell.Top, cell.Right, cell.Bottom)), px, dmSet);
    end;
  end;
end;

procedure TTyCustomGrid.RenderCellBackgrounds(P: TTyPainter; const M: TTyGridMetrics);
var
  slot: Integer;   { 绘制槽位 }
  firstRow, lastRow, row, i, dataRow: Integer;
  col: TTyColumn;
  ap: TTyGridCellAppearance;
  vis: TRect;
  AFrame: TTyStyleSet;
begin
  AFrame := CurrentStyle;
  { 只遍历可视窗口 —— 与 RenderCells 同一条虚拟化路径。 }
  { 走绘制槽位:顶部固定行 + 正文窗口(固定行不在正文窗口里)。 }
  if not TyGridDrawSlots(M, firstRow, lastRow) then Exit;

  for slot := firstRow to lastRow do
  begin
    row := TyGridRowAtSlot(slot, M);
    if row < 0 then Continue;
    for i := 0 to FHeader.Columns.Count - 1 do
    begin
      col := TTyColumn(FHeader.Columns.Items[i]);
      if not FHeader.Columns.Shown(col) then Continue;   { #344 }

      dataRow := DisplayToData(row);
      if dataRow < 0 then Continue;     { 分组行:见 RenderCellBorders 里的说明 }
      ap := CellAppearance(i, dataRow, row, AFrame);
      { `background: none` 是默认态 —— 一个像素都不画,整帧的开销就只有
        一次 ResolveStyle(缓存命中)加一次判断。 }
      if not ap.HasBackground then Continue;

      vis := CellVisibleRect(i, dataRow);
      if IsRectEmpty(vis) then Continue;
      P.FillBackground(vis, ap.Background, 0);
    end;
  end;
end;

procedure TTyCustomGrid.RenderFooter(P: TTyPainter; const M: TTyGridMetrics;
  const AFooterRect: TRect; const AFrame: TTyStyleSet);
var
  w: Integer;
begin
  FillRegion(P, AFooterRect, 'TyGridSummaryRow');
  { #197. }
  w := ScaleI(StyleMetric('--grid-footer-rule-width', 1));
  if w > 0 then
    PutRule(P, Rect(AFooterRect.Left, AFooterRect.Top, AFooterRect.Right, AFooterRect.Top + w), True,
      TyColorToBGRA(StyleColor('--grid-footer-rule-color', AFrame.BorderColor)), 0, 0, 0);
end;

procedure TTyCustomGrid.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
var
  P: TTyPainter;
  S: TTyStyleSet;
  R, band, oldClip: TRect;
  M: TTyGridMetrics;
  fastDy, bodyTop, seamPos, sc, edge, edgeTop, edgeBottom: Integer;
  seamR: TRect;
  canFast, dirtyHeader: Boolean;
  corners: TTyCorners;
  named: TTyRectArray;

  { One pass of the whole frame, or of one band with the clip set: the same calls either way, so
    that what the fast path redraws is pixel for pixel what a full repaint would. }
  procedure PaintAll;
  var
    ground: TBGRABitmap;
  begin
    ground := DrawFrameUnderContent(P, R, S);
    try
      { 背景图铺在本体底色**之上**、任何内容之下。 }
      RenderBackgroundBitmap(P, M, R);

      RenderChrome(P, M);
      RenderCellBackgrounds(P, M);
      if FooterHeightPx > 0 then
        RenderFooter(P, M, Rect(0, M.ClientH, M.ClientW, M.ClientH + FooterHeightPx), S);
      RenderCells(P, M, S);
      if FGridLineStyle <> glsNone then
        RenderGridLines(P, M, S);
      { 逐格边框压在格线之上、文字之上 —— 它表达的是"分区",应当最显眼。 }
      RenderCellBorders(P, M);
      RenderFrozenEdges(P, M);
      RenderOverlay(P, M, S);
    except
      ground.Free;
      raise;
    end;
    { #197: the header band and the rows run to the control's edges. }
    DrawFrameOverContent(P, R, S, ground);
  end;

  procedure PaintBand(const ABand: TRect);
  begin
    M.ClipTop := ABand.Top;
    M.ClipBottom := ABand.Bottom;
    FMetricsCache := M;
    oldClip := P.Bitmap.ClipRect;
    P.Bitmap.ClipRect := P.Dev(ABand);
    PaintAll;
    P.Bitmap.ClipRect := oldClip;
  end;

  procedure RepaintRect(const ARect: TRect);
  begin
    FSurface.FillRect(P.Dev(ARect), BGRAPixelTransparent, dmSet);
    PaintBand(ARect);
  end;

  { Repaint each region over a cleared surface so translucent styles have the same pixels
    as in a whole repaint. Resolve the named cells at their current scrolled positions. }
  procedure PaintDirtyRegions;
  var
    rects: TTyRectArray;
    headerRect: TRect;
    i: Integer;
  begin
    if dirtyHeader then
    begin
      headerRect := HeaderPaintRect;
      if not IsRectEmpty(headerRect) then RepaintRect(headerRect);
    end;
    if Length(named) = 0 then Exit;
    M.ClipTop := 0;      { a band painted before this one left its limits behind }
    M.ClipBottom := 0;
    rects := RectsOfNamedCells(named, M);
    for i := 0 to High(rects) do
    begin
      RepaintRect(rects[i]);
      Inc(FCellPaintBands);
    end;
  end;

begin
  { 持久表面:滚动时正文那一大块像素可以整体平移复用。尺寸变了就重建。
    The surface holds DEVICE pixels, DeviceScale times the layout size (#83); a change of the
    scale -- a window moved to another screen -- is a change of size, and rebuilds it. }
  R := Rect(0, 0, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top);
  sc := TyCanvasDeviceScale(ACanvas).Scale;
  if sc < 1 then sc := 1;
  if (FSurface = nil) or (FSurface.Width <> R.Right * sc) or (FSurface.Height <> R.Bottom * sc) then
  begin
    FreeAndNil(FSurface);
    FSurface := TBGRABitmap.Create(R.Right * sc, R.Bottom * sc);
    FSurfaceFresh := False;
  end;

  { 取走本帧的快路径许可,并立刻熄灭它 —— 本帧画完了才重新点亮。
    这样中途 Exit(比如主题没给背景)不会留下一个"新鲜"却没画的表面。 }
  fastDy := 0;
  named := nil;
  dirtyHeader := FSurfaceFresh and FDirtyHeader;
  if FSurfaceFresh then
  begin
    fastDy := FSurfacePendingDy;
    named := FDirtyCells;   { #255: they mean something only while the picture is good }
  end;
  FDirtyCells := nil;
  FDirtyHeader := False;
  FSurfaceFresh := False;
  FSurfacePendingDy := 0;

  P := TTyPainter.Create;
  try
    { 最后一个参数是这一帧的镜像开关(phase 0 的约定)。它只做一件事:
      把每一次 DrawText 的水平对齐过一遍 BidiFlipAlignment。
      网格的每一个文字矩形都是由已经镜像过的列/单元格矩形派生出来的,
      所以在这里翻对齐是对的 —— 反过来,凡是自己切好槽位又不镜像槽位的调用方
      都不能这么翻(那正是 phase 0 否掉"无条件翻"的理由)。 }
    P.BeginPaintOn(ACanvas, ARect, APPI, FSurface, RtlLayout);

    S := CurrentStyle;
    { 主题没给 TyGrid 定义背景 → 一个像素都不画。降级成空白区域,
      既不崩溃也不自己发明外观 —— 与库内其他控件一致。
      (EndPaint 在 finally 里;此时位图全透明,alpha 混合不会碰到画布。) }
    if not (tpBackground in S.Present) then Exit;

    { 每帧清一次逐格样式的记忆化 —— 主题可能在两帧之间换掉了。 }
    ResetCellStyleCache;
    { 列几何缓存按设备像素存,PPI 变了(换屏/缩放)必须重建。 }
    if FColCachePPI <> APPI then
    begin
      FColCachePPI := APPI;
      InvalidateColumnCache;
    end;
    { 整帧只算一次几何(见 FMetricsCached 处的说明)。 }
    M := GridMetrics;
    FMetricsCache := M;
    FMetricsCached := True;

    { --- 滚动快路径 ---
      正文带整体平移,只有露出来的那一条需要重画。
      重画走的是**与整幅重画完全相同的那串调用**,只是:
        ① 位图裁剪到那条带 → 带外一个像素都不会被碰;
        ② 几何里的 ClipTop/ClipBottom 把逐行循环夹到那条带 → 真正省掉 CPU。
      正因为代码路径没有分叉,结果才能与整幅重画逐像素相同(有测试守着)。 }
    bodyTop := M.FrozenTop;
    { #197: the frame lies over the content, so the rows it crosses at the top and the bottom of
      the control, and the band a frozen edge's shadow falls on, cannot be moved with the rest:
      they are redrawn on every scroll, and stay out of the part that moves. }
    corners := TyEffectiveCorners(S);
    edge := Max(Max(corners.TL, corners.TR), Max(corners.BR, corners.BL));
    if TyBorderVisible(S) then edge := Max(edge, S.BorderWidth);
    edge := ScaleI(edge);
    edgeTop := Max(bodyTop, edge);
    if M.ScrollY > 0 then
      edgeTop := Max(edgeTop, bodyTop + ScaleI(StyleMetric('--grid-frozen-shadow-size', 0)));
    { #355: rows pinned at the top of the body stay where they are while the rest moves }
    edgeTop := Max(edgeTop, PinnedBandBottom(M));
    edgeBottom := Min(M.ClientH - M.FrozenBottom, R.Bottom - edge);
    canFast := (fastDy <> 0) and (edgeBottom - edgeTop > Abs(fastDy));
    if canFast then
    begin
      Inc(FFastScrollFrames);
      { 平移带的下沿是**正文窗格**的下沿,不是视口下沿 ——
        底部冻结带不随滚动,搬了它就会跟着一起跑。 }
      ShiftSurfaceRows(P.Dev(edgeTop), P.Dev(edgeBottom), P.Dev(fastDy));
      if fastDy > 0 then
        band := Rect(0, edgeBottom - fastDy, M.ClientW, edgeBottom)
      else
        band := Rect(0, edgeTop, M.ClientW, edgeTop - fastDy);

      { **接缝那一行必须一起重画,不能只复用它。**
        上一帧里,骑在正文窗格边缘上的那一行是被**裁着**画的 —— 只画了露在
        窗格里的那一截。平移之后它整体进入了窗格,复用过来就少了半行文字。
        所以把带的内边沿往外吸附到行边界;跨行合并的格同理,再多让出
        MaxRowSpanHint 行,否则骑在接缝上的合并块也会缺一块。 }
      if fastDy > 0 then seamPos := TyGridRowAt(band.Top, M)
      else seamPos := TyGridRowAt(band.Bottom - 1, M);
      if seamPos >= 0 then
      begin
        if fastDy > 0 then
        begin
          seamPos := seamPos - MaxRowSpanHint;
          if seamPos < 0 then seamPos := 0;
          seamR := TyGridRowRect(seamPos, M);
          if seamR.Top < band.Top then band.Top := seamR.Top;
        end
        else
        begin
          seamPos := seamPos + MaxRowSpanHint;
          if seamPos >= DisplayRowCount then seamPos := DisplayRowCount - 1;
          seamR := TyGridRowRect(seamPos, M);
          if seamR.Bottom > band.Bottom then band.Bottom := seamR.Bottom;
        end;
      end;
      if band.Top < bodyTop then band.Top := bodyTop;
      if band.Bottom > M.ClientH - M.FrozenBottom then
        band.Bottom := M.ClientH - M.FrozenBottom;
      { The frame first, on the fast path too: there the clip holds the strip that came into
        view, so the full repaint's own call repaints just that strip, pixel for pixel. Filling
        the strip with the body colour instead covered the frame's left edge across the view's
        width and never drew it back -- a gap in the border after every scroll (#86). }
      PaintBand(band);
      if bodyTop < edgeTop then
        PaintBand(Rect(0, bodyTop, M.ClientW, edgeTop));
      if edgeBottom < M.ClientH - M.FrozenBottom then
        PaintBand(Rect(0, edgeBottom, M.ClientW, M.ClientH - M.FrozenBottom));
      PaintDirtyRegions;
    end
    else if (fastDy = 0) and ((Length(named) > 0) or dirtyHeader) then
    begin
      if Length(named) > 0 then Inc(FCellPaintFrames);
      PaintDirtyRegions;
    end
    else
    begin
      FSurface.Fill(BGRAPixelTransparent);
      PaintAll;
    end;

    FSurfaceFresh := True;
  finally
    FMetricsCached := False;
    P.EndPaint;
    P.Free;
  end;
end;

procedure TTyCustomGrid.Paint;
begin
  EditorFollowCell;   { a no-op unless the editor's place changed since it was last put }
  RenderTo(Canvas, ClientRect, Dpi);
end;

function TTyCustomGrid.RowHeightOf(ARow: Integer): Integer;
begin
  { 优先级:显式存储 > 默认。派生类再插进回调。 }
  Result := GetRowHeights(ARow);
  if Result <= 0 then Result := GetDefaultRowHeight;
end;

procedure TTyCustomGrid.DrawInRowBand(P: TTyPainter; APos: Integer;
  const M: TTyGridMetrics; ADraw: TTyGridBandDraw);
var
  oldClip, clip: TRect;
begin
  if not Assigned(ADraw) then Exit;
  oldClip := P.Bitmap.ClipRect;
  { **求交**而不是覆盖 —— 外层可能是脏区重画限定的那条横带,覆盖掉它就会
    在带外重画一遍:同一段文字叠两次、抗锯齿变深。 }
  if not IntersectRect(clip, oldClip, P.Dev(TyGridRowBandRect(APos, M))) then Exit;
  P.Bitmap.ClipRect := clip;
  try
    ADraw();
  finally
    P.Bitmap.ClipRect := oldClip;
  end;
end;

procedure TTyCustomGrid.DrawInPane(P: TTyPainter; APane: TTyGridPane;
  const M: TTyGridMetrics; ADraw: TTyGridBandDraw);
var
  oldClip, clip: TRect;
begin
  if not Assigned(ADraw) then Exit;
  oldClip := P.Bitmap.ClipRect;
  if not IntersectRect(clip, oldClip, P.Dev(TyGridPaneRect(M, APane))) then Exit;
  P.Bitmap.ClipRect := clip;
  try
    ADraw();
  finally
    P.Bitmap.ClipRect := oldClip;
  end;
end;

function TTyCustomGrid.RowPosAt(AY: Integer; const M: TTyGridMetrics): Integer;
begin
  Result := TyGridRowAt(AY, M);
end;

function TTyCustomGrid.RowViewTop(APos: Integer; const M: TTyGridMetrics): Integer;
begin
  Result := TyGridPaneRect(M, gpBody).Top;
end;

function TTyCustomGrid.PinnedBandBottom(const M: TTyGridMetrics): Integer;
begin
  Result := 0;
end;

function TTyCustomGrid.RowHeightOfDisplay(APos: Integer): Integer;
var
  d: Integer;
begin
  d := DisplayToData(APos);
  if d < 0 then Result := GetDefaultRowHeight    { 分组行 / 越界 }
  else Result := RowHeightOf(d);
end;

function TTyCustomGrid.RowTops: TTyIntArray;
begin
  Result := nil;      { 基类全等高 —— 返回空数组让几何层走整除快路径 }
end;

function TTyCustomGrid.GridMetrics: TTyGridMetrics;
begin
  if FMetricsCached then Exit(FMetricsCache);
  Result := Default(TTyGridMetrics);
  Result.ClientW := ViewportW;
  Result.ClientH := ViewportH;
  Result.FrozenTop  := FrozenHeightPx;
  Result.FrozenBottom := FrozenBottomPx;
  { **两条竖冻结带在 RTL 下换边。** 几何层的字段名说的是"屏幕的左/右",而
    FrozenWidthPx 说的是"阅读起点那一侧"(行头槽 + 左固定列)—— 镜像之后
    那一侧是屏幕的右。在这里换一次,九宫格、窗格裁剪、正文带边界全部跟着走;
    唯一还要一起换的是 CellPane 答的窗格名(gpLeft <-> gpRight),
    只换一处就会出现"格子画在右带、裁剪按左带"的空矩形。 }
  if RtlLayout then
  begin
    Result.FrozenLeft  := FrozenRightPx;
    Result.FrozenRight := FrozenWidthPx;
  end
  else
  begin
    Result.FrozenLeft  := FrozenWidthPx;
    Result.FrozenRight := FrozenRightPx;
  end;
  Result.GridLineWidth := GridLineWidthPx;
  Result.RowH := ScaleI(GetDefaultRowHeight);
  Result.RowCount := DisplayRowCount;
  Result.RowTops := RowTops;
  Result.FixedRows := FFixedRows;
  Result.FixedRowsBottom := FFixedRowsBottom;
  { 列头带。有分组时是两条(分组带在上、列头带在下),否则一条。
    B2 把 HeaderH 拆成 HeaderBands 数组,就是为了这里。 }
  if hoVisible in FHeader.Options then
  begin
    { 自上而下堆:分组带 → 列头带 → 筛选行。三者都在上冻结带里,
      都不随滚动。HeaderBands 是数组正是为了这个 —— 加一条带就是多一项。 }
    if (GroupBandHeightPx > 0) and (FilterRowHeightPx > 0) then
      Result.HeaderBands := TTyIntArray.Create(
        GroupBandHeightPx, HeaderHeightPx, FilterRowHeightPx)
    else if GroupBandHeightPx > 0 then
      Result.HeaderBands := TTyIntArray.Create(GroupBandHeightPx, HeaderHeightPx)
    else if FilterRowHeightPx > 0 then
      Result.HeaderBands := TTyIntArray.Create(HeaderHeightPx, FilterRowHeightPx)
    else
      Result.HeaderBands := TTyIntArray.Create(HeaderHeightPx);
  end
  else
    SetLength(Result.HeaderBands, 0);
  { #345: the grouping panel is the band above them all }
  if HeaderTopPx > 0 then
    Insert(HeaderTopPx, Result.HeaderBands, 0);
  Result.ScrollX := FScrollX;
  Result.ScrollY := FScrollY;
end;

{ ---- TTyDrawGrid ---------------------------------------------------------- }

constructor TTyCustomDrawGrid.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FReportsClicks := True;
end;

{ What TTyStringGrid.MouseDown reports, without the cursor, the editor and the selection a
  draw grid does not have: a right click on the header or a cell, a left click on a cell, a
  press on a cell button (fired on the release, as a button is). OnCanClickCell vetoes a cell. }
procedure TTyCustomDrawGrid.DefineProperties(Filer: TFiler);
begin
  inherited DefineProperties(Filer);
  { #130: published on TTyDrawGrid, which has no selection and no cell editor (TTyStringGrid
    still publishes them). }
  TyDefineRetiredProperties(Filer, ['HideSelectionWhenInactive', 'FadeUnfocusedSelection', 'MinEditorWidth']);
end;

procedure TTyCustomDrawGrid.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  hit: TTyGridHit;
begin
  inherited MouseDown(Button, Shift, X, Y);
  if not FReportsClicks or not IsEnabled then Exit;
  hit := CellAt(X, Y);
  if Button = mbRight then
  begin
    if (hit.Part = ghpHeader) and (hit.Col >= 0) then
    begin
      if Assigned(OnHeaderRightClick) then OnHeaderRightClick(Self, hit.Col);
    end
    else if (hit.Part = ghpCell) and CanClickCell(hit.Col, hit.Row) then
      if Assigned(OnRightClickCell) then OnRightClickCell(Self, hit.Col, hit.Row);
    Exit;
  end;
  if (Button <> mbLeft) or (hit.Part <> ghpCell) then Exit;
  if not CanClickCell(hit.Col, hit.Row) then Exit;
  if (CellDisplayOf(hit.Col, hit.Row) = gcdButton)
     and PtInRect(CellButtonRect(hit.Col, hit.Row), Point(X, Y)) then
  begin
    SetPressedButton(hit.Col, hit.Row);
    Invalidate;
  end;
  if Assigned(OnClickCell) then OnClickCell(Self, hit.Col, hit.Row);
end;

procedure TTyCustomDrawGrid.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited KeyDown(Key, Shift);
  if not FReportsClicks or (Key = 0) or not IsEnabled or (ssAlt in Shift) then Exit;
  case Key of
    VK_UP:    TopRow := TopRow - 1;
    VK_DOWN:  TopRow := TopRow + 1;
    VK_LEFT:  LeftCol := ColumnStep(LeftCol, ArrowColStep(-1));
    VK_RIGHT: LeftCol := ColumnStep(LeftCol, ArrowColStep(1));
    VK_PRIOR: TopRow := TopRow - PageRowStep;
    VK_NEXT:  TopRow := TopRow + PageRowStep;
    VK_HOME:  if ssCtrl in Shift then TopRow := 0 else LeftCol := FirstVisibleCol;
    VK_END:   if ssCtrl in Shift then TopRow := DisplayRowCount - 1 else LeftCol := LastVisibleCol;
  else
    Exit;
  end;
  Key := 0;
end;

procedure TTyCustomDrawGrid.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  bc, br: Integer;
  hit: TTyGridHit;
begin
  if FReportsClicks and (Button = mbLeft) then
  begin
    GetPressedButton(bc, br);
    if bc >= 0 then
    begin
      SetPressedButton(-1, -1);
      Invalidate;
      { only a press and a release on the same button: one dragged away is dropped }
      hit := CellAt(X, Y);
      if (hit.Part = ghpCell) and (hit.Col = bc) and (hit.Row = br)
         and PtInRect(CellButtonRect(bc, br), Point(X, Y)) then
        if Assigned(OnCellButtonClick) then OnCellButtonClick(Self, bc, br);
    end;
  end;
  inherited MouseUp(Button, Shift, X, Y);
end;

function TTyCustomDrawGrid.GetCellText(ACol, ARow: Integer): string;
begin
  Result := '';
  if Assigned(FOnGetCellText) then
    FOnGetCellText(Self, ACol, ARow, Result);
end;

function TTyCustomDrawGrid.DisplayCellText(ACol, ARow: Integer): string;
begin
  Result := GetCellText(ACol, ARow);
end;

function TTyCustomDrawGrid.CellTextTrailingReserve(ACol, ARow: Integer): Integer;
begin
  Result := 0;
end;

function TTyCustomDrawGrid.ShouldDrawCellText(ACol, ARow: Integer): Boolean;
begin
  Result := True;
end;

function TTyCustomDrawGrid.DoDrawCell(P: TTyPainter; ACol, ARow: Integer): Boolean;
var
  vis, clip, oldClip: TRect;
begin
  { #266: asked here, for both grids. The event was TTyStringGrid's and this returned False:
    a draw grid's host could give a cell its text and its style, and could not paint it. }
  Result := False;
  if not Assigned(FOnDrawCell) then Exit;
  vis := CellVisibleRect(ACol, ARow);
  if IsRectEmpty(vis) then Exit;
  { #267: the host is handed the WHOLE cell, and what it draws is cut to the part in view --
    as the grid's own text is (RenderCells). It was handed the part in view: a bar drawn as
    a share of the rectangle's width grew shorter as its column went under the fixed
    columns, and whatever stood in the middle moved. The cut is to what is being painted as
    well: the clip that is already set may be the band of a cell that was named (#255) or
    the strip a scroll uncovered, and ink laid outside it lands on pixels that are not being
    painted again. }
  oldClip := P.Bitmap.ClipRect;
  if not IntersectRect(clip, oldClip, P.Dev(vis)) then Exit;
  P.Bitmap.ClipRect := clip;
  try
    { 背景与选中底色已由控件铺好,宿主只需画自己那部分。 }
    FOnDrawCell(Self, ACol, ARow, CellRect(ACol, ARow), P, Result);
  finally
    P.Bitmap.ClipRect := oldClip;
  end;
end;

procedure TTyCustomDrawGrid.RenderCells(P: TTyPainter; const M: TTyGridMetrics;
  const AFrame: TTyStyleSet);
var
  firstRow, lastRow, row, colIdx, dataRow: Integer;
  slot, firstSlot, lastSlot: Integer;   { 绘制槽位 }
  clipR: TRect;
  cellS: TTyStyleSet;
  col: TTyColumn;
  cell, vis, textR, oldClip, treeTg: TRect;
  ink: TTyColor;
  txt: string;
  padL, padR: Integer;
  ap: TTyGridCellAppearance;
  isTree: Boolean;
begin
  { 只遍历可视窗口 —— 一百万行的表在这里也只走几十行。这是虚拟化的全部实现:
    控件从不持有数据,也从不遍历全部行。 }
  { 遍历**绘制槽位**:顶部固定行 + 正文窗口。固定行不在正文窗口里,
    只走 TyGridVisibleRows 的话它们一个字都不会画(从前正是如此)。 }
  if not TyGridDrawSlots(M, firstSlot, lastSlot) then Exit;

  { 同上:内边距也别跟着网格自身的状态变,否则鼠标进出会让文字左右挪一下。 }
  cellS := GridPart('TyGridCell', []);
  if tpTextColor in cellS.Present then ink := cellS.TextColor
  else ink := AFrame.TextColor;
  padL := ScaleI(cellS.Padding.Left);
  padR := ScaleI(cellS.Padding.Right);

  { row 是**显示序**;下面每一步都立刻翻成数据行再去取内容。 }
  for slot := firstSlot to lastSlot do
  begin
    row := TyGridRowAtSlot(slot, M);
    if row < 0 then Continue;
    for colIdx := 0 to Header.Columns.Count - 1 do
    begin
      col := TTyColumn(Header.Columns.Items[colIdx]);
      if not FHeader.Columns.Shown(col) then Continue;   { #344 }

      { 可见矩形为空 = 完全被冻结带盖住或滚出视口 → 连问都不必问宿主。 }
      dataRow := DisplayToData(row);
      vis := CellVisibleRect(colIdx, dataRow);
      if IsRectEmpty(vis) then Continue;
      { #255: nor about a cell no pixel of which is being painted. A band is as tall as its
        rows and may be as narrow as one cell; the other cells of those rows would be drawn
        and clipped away, after the host had been asked for the text of each. }
      if not IntersectRect(clipR, P.Dev(vis), P.Bitmap.ClipRect) then Continue;

      { 宿主完全接管这一格? }
      if DoDrawCell(P, colIdx, dataRow) then Continue;

      { 自己画图形的格(勾选框/进度条/评分)不该再叠一层文字。 }
      if not ShouldDrawCellText(colIdx, dataRow) then Continue;

      { #280: the tree lines, under the text -- on an empty cell too, or they would break }
      isTree := (colIdx = FTreeColumn) and TreeInForce;          { #359 }
      if isTree then
      begin
        DrawTreeLines(P, dataRow, AFrame);
        { the mark too, text or no text: it was drawn after the check for an empty cell, so
          a node whose cell was empty had its lines (and the gap for its box) and a mark
          that could be clicked, but no mark to see (#280) }
        ap := CellAppearance(colIdx, dataRow, row, AFrame);
        { #287: the whole mark, laid out in the whole cell; DrawTreeMark cuts it to the part
          in view, which is what TreeToggleRect answers for a click }
        treeTg := TreeMarkRect(dataRow);
        if not IsRectEmpty(treeTg) then
          { 展开时朝下、折叠时朝阅读前进的方向 —— 与分组行的三角同一个约定,
            也确实是同一个函数(见 DrawToggleGlyph)。 }
          DrawTreeMark(P, dataRow, treeTg, NodeCollapsedOf(dataRow), ap.TextColor, AFrame);
        { #357: the check box and the icon, between the mark and the text }
        DrawTreeAdornments(P, dataRow, row, ap.TextColor, AFrame);
      end;

      txt := DisplayCellText(colIdx, dataRow);
      if txt = '' then Continue;

      { 先让开格线(线压在边界上、两侧各一半),再上左右内边距。
        线宽 <= 1 时 TyGridCellContentRect 是恒等的,与从前逐像素一致。 }
      if not isTree then ap := CellAppearance(colIdx, dataRow, row, AFrame);
      cell := TyGridCellContentRect(CellRect(colIdx, dataRow), M);
      { 内边距与缩进都在**格子的阅读空间**里加,最后整块反射回屏幕。
        padL/padR 是主题给的左右内边距,RTL 下"起点那一侧"是右 ——
        直接写 `cell.Left + padL` 会让非对称内边距翻个个儿。 }
      textR := ToReadingRect(cell);
      textR := Rect(textR.Left + padL, cell.Top, textR.Right - padR, cell.Bottom);
      { 树形列:文字为缩进和三角让位。缩进只推**起点**边界,不改另一端 ——
        深层节点的文字该被截断就截断,不该反过来把列撑宽。 }
      if (FTreeColumn >= 0) and (colIdx = FTreeColumn) then
        Inc(textR.Left, TreeContentLeft(colIdx, dataRow));
      Dec(textR.Right, CellTextTrailingReserve(colIdx, dataRow));   { #489 }
      textR := ToScreenRect(textR);
      if textR.Right <= textR.Left then Continue;

      { 文字按**完整**单元格排版,再裁到可见部分 —— 半掩的单元格应当被裁掉一截,
        而不是把文字挤进剩余空间里(挤压会让同一列的文字忽宽忽窄)。 }
      oldClip := P.Bitmap.ClipRect;
      { **与外层裁剪求交**,不是覆盖它。外层可能是脏区重绘限定的那条横带;
        直接覆盖的话这一格会画到带外去 —— 那里上一帧的像素还在,
        同一段文字叠画两次,抗锯齿边缘变深,于是"快路径与整幅重画逐像素相同"
        这条守卫就红了。(固定行从前根本不画,所以这个坑一直没露头。) }
      if not IntersectRect(clipR, oldClip, P.Dev(vis)) then
      begin
        P.Bitmap.ClipRect := oldClip;
        Continue;
      end;
      P.Bitmap.ClipRect := clipR;
      try
        DrawCellText(P, textR, txt, ap.FontName, ap.FontSize, ap.FontWeight,
          ap.TextColor, ap.HAlign, ap.VAlign, ap.WordWrap);
      finally
        P.Bitmap.ClipRect := oldClip;
      end;
    end;
  end;
end;

{ ---- TTyStringGrid -------------------------------------------------------- }

{ #351: a list of group paths: one entry per path, sorted byte by byte (no locale: a path names
  exactly one group, #289), so that IndexOf is a binary search. A list assigned to another
  passes these on (TStrings.Assign copies the options). }
procedure TyGroupPathList(AList: TStringList);
begin
  AList.CaseSensitive := True;
  AList.UseLocale := False;
  AList.Duplicates := dupIgnore;
  AList.Sorted := True;
end;

constructor TTyCustomStringGrid.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FReportsClicks := False;   // its own MouseDown/MouseUp report, after moving the cursor (#109)
  FCells := TFPStringHashTable.Create;
  FFilterText := TStringList.Create;
  FColFilters := TStringList.Create;
  FValFilters := TStringList.Create;
  FAggregates := TStringList.Create;
  FCollapsed := TStringList.Create;
  { #289: a path names exactly one group -- it is folded already when the groups ignore
    case, and the list must not fold it again when they do not }
  FCollapsed.CaseSensitive := True;
  FOpenedGroups := TStringList.Create;     { #352 }
  FOpenedGroups.CaseSensitive := True;
  { #351: both are asked once per group at every rebuild and may hold every group's path (a
    layout's): kept sorted byte by byte, so that a path is found by a binary search }
  TyGroupPathList(FCollapsed);
  TyGroupPathList(FOpenedGroups);
  FGroupsExpandedLevels := -1;
  FAttrs := TTyGridCellAttrStore.Create;
  { 撤销的记录点。挂在存储上而不是挂在每个功能上 —— 收口一处、漏不掉。 }
  FAttrs.OnChanging := @HandleAttrChanging;
  FHiddenRows := TStringList.Create;
  FHiddenRows.Sorted := True;
  FHiddenRows.Duplicates := dupIgnore;
  FCol := 0;
  FRow := 0;
  TabStop := True;                      { 要接键盘 }
  FReadOnly := False;
  FDefaultEditorKind := gekText;
  FSelAnchorCol := 0;
  FSelAnchorRow := 0;
  FSelectionMode := gsmCell;
  { 默认 rsmMulti = 从前的行为(离散多选一直无条件开着)。见属性声明处
    为什么这里刻意不跟 LCL 的 rsmSingle 默认值。 }
  FRangeSelectMode := rsmMulti;
  FModified := False;
  FHintCol := -1;
  FHintRow := -1;
  FSortCol := -1;
  FSortArmedCol := -1;
  FSortDir := sdAscending;
  FSortKind := gskText;
  FBlanksPosition := gbpLast;
  FSortIgnoreCase := True;
  { resourcestring 在 FPC 里不可赋值给常量表达式,但可以读 —— 这里当初值用。
    (与 TyFallbackFontName 同一套做法。) }
  FGroupRowFormat := rsGridGroupRow;
  FAutoGrowOnPaste := True;
  SetLength(FGroupCols, 0);
  FFilterCol := -1;
  FShowFilterButtons := False;
  FShowGroupSubtotals := True;
  FGroupFooters := gfWhenExpanded;      { #349 }
  FGroupToggle := gtButton;     { #346 }
  FFocusGroupHint := -1;
  FPanelDragCol := -1;          { #345 }
  FPanelDropIndex := -1;
  FChipPress := -1;
  FChipHover := -1;
  FGroupSortColumn := -1;       { #353 }
  FCaptionGroup := -1;
  FFilterAllValues := TStringList.Create;
  FFilterChecked := TStringList.Create;
  FFilterChecked.Sorted := True;
  FFilterChecked.Duplicates := dupIgnore;
  FTreeColumn := -1;        { 默认不画树 }
  FTreeIndent := 16;
  FTreeKeyColumn := -1;     { #348 }
  FTreeParentColumn := -1;
  FTreeExpandedLevels := -1; { #352: every node starts expanded }
  FDefaultCellDisplay := gcdText;

  { 一个复用的内联编辑器,盖在被编辑的单元格上。 }
  FEditor := TTyEdit.Create(Self);
  FEditor.Parent := Self;
  FEditor.Visible := False;
  FEditor.ControlStyle := FEditor.ControlStyle + [csNoDesignVisible];
  FEditor.OnKeyDown := @EditorKeyDown;
  FEditor.OnChange := @EditorTextChanged;
  FEditor.OnKeyPress := @EditorKeyPress;
  FEditor.OnExit := @EditorExit;

  { 筛选行的编辑器。独立于上面那个 —— 见字段处的说明。
    csNoDesignVisible:内部子控件不能泄漏进 IDE 设计器(v2.1.1 踩过)。 }
  FFilterEditCol := -1;
  FFilterEditor := TTyEdit.Create(Self);
  FFilterEditor.Parent := Self;
  FFilterEditor.Visible := False;
  FFilterEditor.ControlStyle := FFilterEditor.ControlStyle + [csNoDesignVisible];
  FFilterEditor.OnChange := @FilterEditorChange;
  FFilterEditor.OnKeyDown := @FilterEditorKeyDown;
  FFilterEditor.OnExit := @FilterEditorExit;

  FFilterTimer := TTimer.Create(Self);
  FFilterTimer.Enabled := False;
  FFilterTimer.Interval := 300;      { 防抖:停手约三百毫秒才真的去筛 }
  FFilterTimer.OnTimer := @FilterDebounceTick;

  { 以下几个都是把库里**现成的控件**接进来当编辑器 —— 网格只负责摆位置、
    灌值、取值,不重造轮子。生命周期规则与文本编辑器一致。 }
  FSpinEditor := TTySpinEdit.Create(Self);
  FSpinEditor.Parent := Self;
  FSpinEditor.Visible := False;
  FSpinEditor.ControlStyle := FSpinEditor.ControlStyle + [csNoDesignVisible];
  FSpinEditor.OnKeyDown := @EditorCancelKeyDown;
  FSpinEditor.OnExit := @EditorExit;
  FSpinEditor.OnChange := @AnyEditorChanged;   { #168 }

  FSliderEditor := TTyTrackBar.Create(Self);
  FSliderEditor.Parent := Self;
  FSliderEditor.Visible := False;
  FSliderEditor.ControlStyle := FSliderEditor.ControlStyle + [csNoDesignVisible];
  FSliderEditor.OnKeyDown := @EditorCancelKeyDown;
  FSliderEditor.OnExit := @EditorExit;
  FSliderEditor.OnChange := @AnyEditorChanged;   { #168 }

  FMemoEditor := TTyMemo.Create(Self);
  FMemoEditor.Parent := Self;
  FMemoEditor.Visible := False;
  FMemoEditor.ControlStyle := FMemoEditor.ControlStyle + [csNoDesignVisible];
  FMemoEditor.OnKeyDown := @EditorCancelKeyDown;
  FMemoEditor.OnExit := @EditorExit;
  FMemoEditor.OnChange := @AnyEditorChanged;   { #168 }

  FCalcEditor := TTyCalcEdit.Create(Self);
  FCalcEditor.Parent := Self;
  FCalcEditor.Visible := False;
  FCalcEditor.ControlStyle := FCalcEditor.ControlStyle + [csNoDesignVisible];
  FCalcEditor.OnKeyDown := @EditorCancelKeyDown;
  FCalcEditor.OnExit := @EditorExit;
  FCalcEditor.OnChange := @AnyEditorChanged;   { #168 }

  FMaskEditor := TTyGridMaskEdit.Create(Self);   { #67: the grid owns its exit check }
  FMaskEditor.Parent := Self;
  FMaskEditor.Visible := False;
  FMaskEditor.ControlStyle := FMaskEditor.ControlStyle + [csNoDesignVisible];
  FMaskEditor.OnKeyDown := @EditorKeyDown;
  FMaskEditor.OnExit := @EditorExit;
  FMaskEditor.OnChange := @AnyEditorChanged;   { #168 }

  { 第二个复用编辑器:下拉选取。与文本编辑器同一套生命周期规则。 }
  FPickEditor := TTyComboBox.Create(Self);
  FPickEditor.Parent := Self;
  FPickEditor.Visible := False;
  FPickEditor.ControlStyle := FPickEditor.ControlStyle + [csNoDesignVisible];
  FPickEditor.OnKeyDown := @PickEditorKeyDown;
  FPickEditor.OnChange := @PickEditorChange;
  FPickEditor.OnExit := @PickEditorExit;
  FPickEditor.OnCloseUp := @PickEditorCloseUp;

  { 第三个复用编辑器:日期选择器。 }
  FDateEditor := TTyDateTimePicker.Create(Self);
  FDateEditor.Parent := Self;
  FDateEditor.Visible := False;
  FDateEditor.ControlStyle := FDateEditor.ControlStyle + [csNoDesignVisible];
  FDateEditor.OnKeyDown := @EditorCancelKeyDown;
  FDateEditor.OnExit := @DateEditorExit;
  FDateEditor.OnChange := @AnyEditorChanged;   { #168 }
end;

destructor TTyCustomStringGrid.Destroy;
begin
  if FReportQueued then Application.RemoveAsyncCalls(Self);    { #346 }
  { #357: off the tree images' change list before the link goes }
  if (FTreeImages <> nil) and (FTreeImagesLink <> nil) then
    FTreeImages.UnRegisterChanges(FTreeImagesLink);
  FTreeImages := nil;
  FreeAndNil(FTreeImagesLink);
  { 先摘回调,别在半毁对象上回调。**每一个**编辑器都要摘:漏掉的那几个
    (spin/slider/memo/calc/mask)的 OnExit 仍指着 EditorExit,焦点恰好在它们
    身上时会把 EndEdit(True) 打进一个已经拆了一半的网格。 }
  FEditor.OnKeyDown := nil;
  FEditor.OnChange := nil;
  FEditor.OnKeyPress := nil;
  FEditor.OnExit := nil;
  FSpinEditor.OnKeyDown := nil;   FSpinEditor.OnExit := nil;   FSpinEditor.OnChange := nil;
  FSliderEditor.OnKeyDown := nil; FSliderEditor.OnExit := nil; FSliderEditor.OnChange := nil;
  FMemoEditor.OnKeyDown := nil;   FMemoEditor.OnExit := nil;   FMemoEditor.OnChange := nil;
  FCalcEditor.OnKeyDown := nil;   FCalcEditor.OnExit := nil;   FCalcEditor.OnChange := nil;
  FMaskEditor.OnKeyDown := nil;   FMaskEditor.OnExit := nil;   FMaskEditor.OnChange := nil;
  FPickEditor.OnKeyDown := nil;
  FPickEditor.OnChange := nil;
  FPickEditor.OnExit := nil;
  FPickEditor.OnCloseUp := nil;
  FDateEditor.OnKeyDown := nil;
  FDateEditor.OnExit := nil;
  FDateEditor.OnChange := nil;
  FFilterEditor.OnKeyDown := nil;
  FFilterEditor.OnChange := nil;
  FFilterEditor.OnExit := nil;
  FCells.Free;
  FFilterText.Free;
  FColFilters.Free;
  FValFilters.Free;
  FAggregates.Free;
  FCollapsed.Free;
  FOpenedGroups.Free;
  FHeaderMenu.Free;    { #345 }
  FAttrs.Free;
  FFilterAllValues.Free;   // 列值筛选的两张表,构造里建了,这里原先漏了(#16)
  FFilterChecked.Free;
  { 视图对象归网格所有(OwnsObjects),交给宿主的引用随网格一起失效 ——
    与 LCL 的 MapFree 同一条所有权(grids.pas:11324)。 }
  FColViews.Free;
  FRowViews.Free;
  FHiddenRows.Free;
  inherited Destroy;
end;

function TTyCustomStringGrid.CellKey(ACol, ARow: Integer): string;
begin
  Result := IntToStr(ACol) + ':' + IntToStr(ARow);
end;

function TTyCustomStringGrid.GetCells(ACol, ARow: Integer): string;
begin
  Result := FCells.Items[CellKey(ACol, ARow)];   { 哈希查找,O(1) }
end;

procedure TTyCustomStringGrid.SetUndoLimit(AValue: Integer);
var
  i, n: Integer;
begin
  if AValue < 0 then AValue := 0;
  if FUndoLimit = AValue then Exit;
  FUndoLimit := AValue;
  if FUndoLimit = 0 then ClearUndo;
  { #169:调低上限当场丢掉最老的那几条(栈底在下标 0)—— 从前要等新步骤一条条挤出去。 }
  n := Length(FUndoStack) - FUndoLimit;
  if (FUndoLimit > 0) and (n > 0) then
  begin
    for i := 0 to FUndoLimit - 1 do FUndoStack[i] := FUndoStack[i + n];
    SetLength(FUndoStack, FUndoLimit);
  end;
end;

function TTyCustomStringGrid.UndoCount: Integer;
begin
  Result := Length(FUndoStack);
end;

function TTyCustomStringGrid.UndoTopStepSize: Integer;
begin
  Result := 0;
  if Length(FUndoStack) > 0 then Result := Length(FUndoStack[High(FUndoStack)]);
end;

function TTyCustomStringGrid.CanUndo: Boolean;
begin
  Result := Length(FUndoStack) > 0;
end;

function TTyCustomStringGrid.CanRedo: Boolean;
begin
  Result := Length(FRedoStack) > 0;
end;

procedure TTyCustomStringGrid.ClearUndo;
begin
  SetLength(FUndoStack, 0);
  SetLength(FRedoStack, 0);
  SetLength(FUndoOpen, 0);
  FUndoOverflow := False;
end;

procedure TTyCustomStringGrid.PushUndoStep(const AStep: TTyGridUndoStep);
var
  i, n: Integer;
begin
  if Length(AStep) = 0 then Exit;
  n := Length(FUndoStack);
  SetLength(FUndoStack, n + 1);
  FUndoStack[n] := AStep;
  { 超过上限丢**最老**的那条 —— 丢最新的等于用户刚做的操作撤不了,更违反直觉。 }
  if (FUndoLimit > 0) and (Length(FUndoStack) > FUndoLimit) then
  begin
    for i := 0 to Length(FUndoStack) - 2 do
      FUndoStack[i] := FUndoStack[i + 1];
    SetLength(FUndoStack, Length(FUndoStack) - 1);
  end;
end;

procedure TTyCustomStringGrid.PermuteRowState(const AMap: array of Integer);
var
  heights: array of record R, H: Integer; end;
  hidden: array of Integer;
  pairs: array of Integer;
  e: TTyGridUndoEntry;
  i, n, dst: Integer;
begin
  { 先把两张表都快照下来再动手 —— 边搬边写会覆盖尚未搬走的条目
    (与 ShiftCells 里那条"增时从大到小搬"是同一个道理)。 }
  SetLength(heights, 0);
  n := 0;
  for i := 0 to High(AMap) do
    if GetRowHeights(i) > 0 then
    begin
      SetLength(heights, n + 1);
      heights[n].R := i;
      heights[n].H := GetRowHeights(i);
      Inc(n);
    end;

  SetLength(hidden, 0);
  n := 0;
  for i := 0 to High(AMap) do
    if IsHiddenRow(i) then
    begin
      SetLength(hidden, n + 1);
      hidden[n] := i;
      Inc(n);
    end;

  { 行高走 SetRowHeights,不直接改表 —— 撤销的记录点在那儿。 }
  for i := 0 to High(heights) do
    SetRowHeights(heights[i].R, 0);
  for i := 0 to High(heights) do
  begin
    dst := AMap[heights[i].R];
    if dst >= 0 then SetRowHeights(dst, heights[i].H);
  end;

  if Length(hidden) > 0 then
  begin
    { 走 SetRowHidden 而不是直接改表 —— 记录点在那儿。
      直接 Clear 再 Add 的话,拖完行按 Ctrl+Z 文字回来了、
      藏着的还是换过去那一行(A7 的同一个缺陷换个位置)。 }
    for i := 0 to High(hidden) do
      SetRowHidden(hidden[i], False);
    for i := 0 to High(hidden) do
    begin
      dst := AMap[hidden[i]];
      if dst >= 0 then SetRowHidden(dst, True);
    end;
    InvalidateOrder;      { 显示序变了 }
  end;

  { #268: a tree node's collapsed flag goes with its row as well -- the flags of the rows
    that move, and nothing else, recorded as that move (see ShiftRowStateWithUndo). }
  n := 0;
  SetLength(pairs, 0);
  for i := 0 to High(AMap) do
    if (AMap[i] >= 0) and (AMap[i] <> i) then
    begin
      if 2 * n + 1 >= Length(pairs) then SetLength(pairs, 4 * n + 8);
      pairs[2 * n] := i;
      pairs[2 * n + 1] := AMap[i];
      Inc(n);
    end;
  if n > 0 then
  begin
    SetLength(pairs, 2 * n);
    MoveTreeFlags(pairs, False);
    if not FUndoBusy and (FUndoLimit <> 0) then
    begin
      e := Default(TTyGridUndoEntry);
      e.Kind := gukTreeRowMove;
      e.Rows := pairs;
      RecordUndo(e);
    end;
    if FTreeCollapsedCount > 0 then InvalidateOrder;
  end;
end;

function TTyCustomStringGrid.SnapshotColumn(ACol: Integer): TTyGridColumnSnapshot;
var
  c: TTyGridColumn;
  b: TTyColumn;
  k: string;
begin
  Result := Default(TTyGridColumnSnapshot);
  Result.GroupIndex := -1;    { #343 }
  if (ACol < 0) or (ACol >= Header.Columns.Count) then Exit;
  b := TTyColumn(Header.Columns.Items[ACol]);

  Result.Index := ACol;
  Result.Width := b.Width;
  Result.MinWidth := b.MinWidth;
  Result.MaxWidth := b.MaxWidth;
  Result.Position := b.Position;
  Result.Alignment := b.Alignment;
  Result.CaptionAlignment := b.CaptionAlignment;
  Result.Text := b.Text;
  Result.ImageIndex := b.ImageIndex;
  Result.Options := b.Options;
  Result.Tag := b.Tag;

  if b is TTyGridColumn then
  begin
    c := TTyGridColumn(b);
    Result.EditorKind := c.EditorKind;
    Result.UseEditorKind := c.UseEditorKind;
    Result.ReadOnly := c.ReadOnly;
    if c.PickList <> nil then Result.PickList := c.PickList.Text;
    Result.Aggregate := c.Aggregate;
    Result.AggregateFormat := c.AggregateFormat;
    Result.ValidChars := c.ValidChars;
    Result.MaxEditLength := c.MaxEditLength;
    Result.SortKind := c.SortKind;
    Result.MinValue := c.MinValue;
    Result.MaxValue := c.MaxValue;
    Result.EditMask := c.EditMask;
    Result.CharCase := c.CharCase;
    Result.DropDownWidth := c.DropDownWidth;
    Result.GroupIndex := c.GroupIndex;           { #343 }
    Result.GroupDirection := c.GroupDirection;
    Result.NotGroupable := not c.Groupable;      { #345 }
    Result.GroupInterval := c.GroupInterval;     { #354 }
  end;

  { 那一列上的旁挂状态也是它身份的一部分 —— 列回来了而筛选没回来,
    等于回到一个从未存在过的状态。 }
  k := IntToStr(ACol);
  Result.FilterExpr := FFilterText.Values[k];
  Result.ColFilter := FColFilters.Values[k];
  Result.ValFilter := FValFilters.Values[k];
end;

procedure TTyCustomStringGrid.ApplyColumnSnapshot(ACol: Integer;
  const ASnap: TTyGridColumnSnapshot);
var
  c: TTyGridColumn;
  b: TTyColumn;
  k: string;

  procedure PutKeyed(AList: TStringList; const AValue: string);
  var
    i: Integer;
  begin
    i := AList.IndexOfName(k);
    if i >= 0 then AList.Delete(i);
    if AValue <> '' then AList.Add(k + '=' + AValue);
  end;

begin
  if (ACol < 0) or (ACol >= Header.Columns.Count) then Exit;
  b := TTyColumn(Header.Columns.Items[ACol]);

  b.Width := ASnap.Width;
  b.MinWidth := ASnap.MinWidth;
  b.MaxWidth := ASnap.MaxWidth;
  b.Alignment := ASnap.Alignment;
  b.CaptionAlignment := ASnap.CaptionAlignment;
  b.Text := ASnap.Text;
  b.ImageIndex := ASnap.ImageIndex;
  b.Options := ASnap.Options;
  b.Tag := ASnap.Tag;
  { 快照里一直记着它站在哪儿,只是从没放回去:撤销删列后,列回到的是下标的位置,
    拖过的表里那不是它原来站的地方(#111)。 }
  b.Position := ASnap.Position;

  if b is TTyGridColumn then
  begin
    c := TTyGridColumn(b);
    c.EditorKind := ASnap.EditorKind;
    c.UseEditorKind := ASnap.UseEditorKind;
    c.ReadOnly := ASnap.ReadOnly;
    if c.PickList <> nil then c.PickList.Text := ASnap.PickList;
    c.Aggregate := ASnap.Aggregate;
    c.AggregateFormat := ASnap.AggregateFormat;
    c.ValidChars := ASnap.ValidChars;
    c.MaxEditLength := ASnap.MaxEditLength;
    c.SortKind := ASnap.SortKind;
    c.MinValue := ASnap.MinValue;
    c.MaxValue := ASnap.MaxValue;
    c.EditMask := ASnap.EditMask;
    c.CharCase := ASnap.CharCase;
    c.DropDownWidth := ASnap.DropDownWidth;
    { #343: the column comes back at the level it was grouped at (its setter regroups) }
    c.GroupInterval := ASnap.GroupInterval;      { #354 }
    c.GroupDirection := ASnap.GroupDirection;
    c.GroupIndex := ASnap.GroupIndex;
    c.Groupable := not ASnap.NotGroupable;       { #345 }
  end;

  k := IntToStr(ACol);
  PutKeyed(FFilterText, ASnap.FilterExpr);
  PutKeyed(FColFilters, ASnap.ColFilter);
  PutKeyed(FValFilters, ASnap.ValFilter);
  InvalidateOrder;
end;

procedure TTyCustomStringGrid.RecordColumnUndo(AKind: TTyGridUndoKind; ACol: Integer;
  ATo: Integer);
var
  empty: TTyGridColumnSnapshot;
begin
  empty := Default(TTyGridColumnSnapshot);
  empty.GroupIndex := -1;     { #343: a zeroed snapshot is no grouped column }
  RecordColumnUndo(AKind, ACol, ATo, empty);
end;

procedure TTyCustomStringGrid.RecordColumnUndo(AKind: TTyGridUndoKind; ACol: Integer;
  ATo: Integer; const ASnap: TTyGridColumnSnapshot);
var
  e: TTyGridUndoEntry;
begin
  if FUndoBusy or (FUndoLimit = 0) then Exit;
  e := Default(TTyGridUndoEntry);
  e.Kind := AKind;
  e.Col := ACol;
  e.OldCount := ATo;                    { gukColMove 用它当"回到哪个 Position" }
  e.ColSnap := ASnap;
  RecordUndo(e);
end;

procedure TTyCustomStringGrid.GrowMergesSpanningRow(AFromIndex, ADelta: Integer);
var
  keys: TStringList;
  i, sep, r: Integer;
  a: TTyGridCellAttr;
begin
  if (ADelta = 0) or FAttrs.IsEmpty then Exit;
  keys := TStringList.Create;
  try
    FAttrs.SnapshotKeys(keys);
    for i := 0 to keys.Count - 1 do
    begin
      a := FAttrs.Find(keys[i]);
      if (a = nil) or (a.RowSpan <= 1) then Continue;

      sep := Pos(':', keys[i]);
      r := StrToIntDef(Copy(keys[i], sep + 1, MaxInt), -1);
      if r < 0 then Continue;

      { 这里读到的 r 已经是**搬迁之后**的基准行:插入点在基准行之前时
        基准格自己被搬走了,块整体平移、跨度不变;只有插入点落在
        基准行**之后、块尾之内**时,块才被穿过。 }
      if AFromIndex <= r then Continue;
      if AFromIndex > r + a.RowSpan - 1 then Continue;

      a := FAttrs.Mutate(keys[i]);        { 走记录点 }
      Inc(a.RowSpan, ADelta);
      if a.RowSpan < 1 then a.RowSpan := 1;
      if a.RowSpan > FMaxRowSpan then FMaxRowSpan := a.RowSpan;
      if (a.ColSpan <= 1) and (a.RowSpan <= 1) then
      begin
        Dec(FMergeCount);                 { 缩没了就不再是合并区 }
        if FMergeCount < 0 then FMergeCount := 0;
      end;
      FAttrs.DropIfDefault(keys[i]);
    end;
  finally
    keys.Free;
  end;
end;

procedure TTyCustomStringGrid.ShiftRowStateWithUndo(AFromIndex, ADelta: Integer);
var
  heights: array of record R, H: Integer; end;
  hidden: array of Integer;
  e: TTyGridUndoEntry;
  i, n, dst, hi: Integer;

  { 平移后的新下标;-1 = 这一条随着被删的行一起没了。 }
  function Shifted(ARow: Integer): Integer;
  begin
    Result := ARow;
    if ARow < AFromIndex then Exit;
    if (ADelta < 0) and (ARow = AFromIndex) then Exit(-1);
    Inc(Result, ADelta);
    if Result < 0 then Result := -1;
  end;

begin
  if ADelta = 0 then Exit;

  { 先全部快照再动手 —— 边搬边写会覆盖尚未搬走的条目。
    上界取**旧的** RowCount 那一段:ShiftCells 跑在 RowCount 改变之前。 }
  hi := RowCount;
  if ADelta < 0 then Inc(hi, -ADelta);      { 删除时旧表可能还有更靠后的条目 }

  SetLength(heights, 0);
  n := 0;
  for i := 0 to hi do
    if GetRowHeights(i) > 0 then
    begin
      SetLength(heights, n + 1);
      heights[n].R := i;
      heights[n].H := GetRowHeights(i);
      Inc(n);
    end;

  SetLength(hidden, 0);
  n := 0;
  for i := 0 to hi do
    if IsHiddenRow(i) then
    begin
      SetLength(hidden, n + 1);
      hidden[n] := i;
      Inc(n);
    end;

  { 清掉再按新位置写回 —— 两趟都走记录点。 }
  for i := 0 to High(heights) do
    SetRowHeights(heights[i].R, 0);
  for i := 0 to High(heights) do
  begin
    dst := Shifted(heights[i].R);
    if dst >= 0 then SetRowHeights(dst, heights[i].H);
  end;

  for i := 0 to High(hidden) do
    SetRowHidden(hidden[i], False);
  for i := 0 to High(hidden) do
  begin
    dst := Shifted(hidden[i]);
    if dst >= 0 then SetRowHidden(dst, True);
  end;

  { #268: a tree node's collapsed flag is kept by row too, and goes the same way -- but as one
    shift of the flags from AFromIndex on, recorded as that shift. It was every flag cleared
    and set again, each write recorded: with a hundred thousand collapsed nodes one InsertRow
    put two hundred thousand entries on the undo step, which overflowed and wiped the undo
    and redo stacks. And an undo that wrote the flags back by row number put a flag toggled
    after the insert on whatever node then had that row. }
  for i := 1 to Abs(ADelta) do
  begin
    e := Default(TTyGridUndoEntry);
    e.Kind := gukTreeRowShift;
    e.Row := AFromIndex;
    if ADelta > 0 then e.OldCount := 1 else e.OldCount := -1;
    e.OldHidden := ShiftTreeFlags(AFromIndex, e.OldCount, False);
    e.OldCheck := ShiftTreeChecks(AFromIndex, e.OldCount, TyNodeCheckNew);     { #357 }
    if not FUndoBusy and (FUndoLimit <> 0) then RecordUndo(e);
  end;
end;

function TTyCustomStringGrid.ShiftTreeFlags(AFrom, ADelta: Integer; AFlag: Boolean): Boolean;
var
  len, i: Integer;
begin
  Result := False;
  if AFrom < 0 then Exit;
  ShiftTreeSettled(AFrom, ADelta);           { #352 }
  len := Length(FTreeCollapsedRows);
  if ADelta > 0 then
  begin
    if AFrom >= len then
    begin
      { nothing at or after AFrom: nothing moves; a flag for the new row is written }
      if AFlag then SetNodeCollapsedFlag(AFrom, True, False);
      Exit;
    end;
    SetLength(FTreeCollapsedRows, len + 1);
    for i := len downto AFrom + 1 do
      FTreeCollapsedRows[i] := FTreeCollapsedRows[i - 1];
    FTreeCollapsedRows[AFrom] := AFlag;
    if AFlag then Inc(FTreeCollapsedCount);
  end
  else
  begin
    if AFrom >= len then Exit;
    Result := FTreeCollapsedRows[AFrom];
    for i := AFrom to len - 2 do
      FTreeCollapsedRows[i] := FTreeCollapsedRows[i + 1];
    SetLength(FTreeCollapsedRows, len - 1);
    if Result then Dec(FTreeCollapsedCount);
  end;
end;

procedure TTyCustomStringGrid.MoveTreeFlags(const APairs: array of Integer;
  AInverse: Boolean);
var
  vals, settled: array of Boolean;
  checks: array of Byte;
  i, n, src, dst: Integer;
begin
  n := Length(APairs) div 2;
  if n = 0 then Exit;
  { read every flag first, then write: the rows that move are each other's destinations }
  SetLength(vals, n);
  SetLength(settled, n);
  SetLength(checks, n);
  for i := 0 to n - 1 do
  begin
    if AInverse then src := APairs[2 * i + 1] else src := APairs[2 * i];
    vals[i] := TreeFlag(src);
    settled[i] := (src < Length(FTreeSettled)) and FTreeSettled[src];   { #352 }
    checks[i] := TreeCheckByte(src);                                   { #357 }
  end;
  for i := 0 to n - 1 do
  begin
    if AInverse then dst := APairs[2 * i] else dst := APairs[2 * i + 1];
    SetNodeCollapsedFlag(dst, vals[i], False);
    SetTreeCheckByte(dst, checks[i]);
    if settled[i] then SettleTreeRow(dst)
    else if dst < Length(FTreeSettled) then FTreeSettled[dst] := False;
  end;
end;

function TTyCustomStringGrid.SnapshotAttr(const AKey: string): TTyGridAttrSnapshot;
var
  a: TTyGridCellAttr;
begin
  Result := Default(TTyGridAttrSnapshot);
  a := FAttrs.Find(AKey);
  if a = nil then Exit;              { Present 留 False = "当时没有这一条" }
  Result.Present := True;
  Result.ColSpan := a.ColSpan;
  Result.RowSpan := a.RowSpan;
  Result.HasBackground := a.HasBackground;
  Result.Background := a.Background;
  Result.HasTextColor := a.HasTextColor;
  Result.TextColor := a.TextColor;
  Result.HasAlignment := a.HasAlignment;
  Result.Alignment := a.Alignment;
  Result.HasFontStyle := a.HasFontStyle;
  Result.FontStyle := a.FontStyle;
  Result.ReadOnly := a.ReadOnly;
  Result.HasCellDisplay := a.HasCellDisplay;
  Result.CellDisplay := a.CellDisplay;
  Result.Comment := a.Comment;
end;

procedure TTyCustomStringGrid.RestoreAttr(const AKey: string;
  const ASnap: TTyGridAttrSnapshot);
var
  a: TTyGridCellAttr;
  wasMerged, nowMerged: Boolean;
begin
  a := FAttrs.Find(AKey);
  wasMerged := (a <> nil) and ((a.ColSpan > 1) or (a.RowSpan > 1));
  nowMerged := ASnap.Present and ((ASnap.ColSpan > 1) or (ASnap.RowSpan > 1));

  if not ASnap.Present then
  begin
    { "当时根本没有这一条"从前是整条删掉来还原的 —— 而那会把**后来**挂上去的
      Obj 一起删掉,而 Obj 不在撤销模型里(见 TTyGridAttrSnapshot):撤销既不
      恢复它,就更不该销毁它。留一个只剩 Obj 的空壳条目,语义上与"没有这一条"
      等价 —— IsDefault 只多认一个 Obj,其余查询读到的都是默认值。 }
    a := FAttrs.Find(AKey);
    if (a <> nil) and (a.Obj <> nil) then
      a.ResetKeepingObject
    else
      FAttrs.Remove(AKey);
  end
  else
  begin
    a := FAttrs.Ensure(AKey);
    if a = nil then Exit;
    a.ColSpan := ASnap.ColSpan;
    a.RowSpan := ASnap.RowSpan;
    a.HasBackground := ASnap.HasBackground;
    a.Background := ASnap.Background;
    a.HasTextColor := ASnap.HasTextColor;
    a.TextColor := ASnap.TextColor;
    a.HasAlignment := ASnap.HasAlignment;
    a.Alignment := ASnap.Alignment;
    a.HasFontStyle := ASnap.HasFontStyle;
    a.FontStyle := ASnap.FontStyle;
    a.ReadOnly := ASnap.ReadOnly;
    a.HasCellDisplay := ASnap.HasCellDisplay;
    a.CellDisplay := ASnap.CellDisplay;
    a.Comment := ASnap.Comment;
    { 跨度提示只增不减 —— 恢复出一个更大的跨度时得让回扫够得着它,
      否则 BaseCellOf 扫不到基准格,合并区就散了。 }
    if ASnap.ColSpan > FMaxColSpan then FMaxColSpan := ASnap.ColSpan;
    if ASnap.RowSpan > FMaxRowSpan then FMaxRowSpan := ASnap.RowSpan;
  end;

  { 合并计数是旁挂的汇总,不在属性对象里 —— 恢复属性时得跟着对账,
    否则 HasMergedCells 会与实际的跨度对不上。 }
  if nowMerged and not wasMerged then Inc(FMergeCount)
  else if wasMerged and not nowMerged then Dec(FMergeCount);
  if FMergeCount < 0 then FMergeCount := 0;
end;

procedure TTyCustomStringGrid.TrimRowStateTo(ANewCount: Integer);
var
  i, r: Integer;
  doomed: array of Integer;
begin
  inherited TrimRowStateTo(ANewCount);    { 行高 }
  { #140: an edit on a row that goes is dropped, and the cursor and the selection anchor come
    back inside the grid -- left past the end, the next key or paint worked on no row. }
  if FEditing and (FEditRow >= ANewCount) then EndEdit(False);
  if FRow >= ANewCount then
    if ANewCount > 0 then FRow := ANewCount - 1 else FRow := 0;
  if FSelAnchorRow >= ANewCount then FSelAnchorRow := FRow;

  SetLength(doomed, 0);
  for i := 0 to FHiddenRows.Count - 1 do
  begin
    r := StrToIntDef(FHiddenRows[i], -1);
    if r >= ANewCount then
    begin
      SetLength(doomed, Length(doomed) + 1);
      doomed[High(doomed)] := r;
    end;
  end;
  for i := 0 to High(doomed) do
    SetRowHidden(doomed[i], False);       { 走记录点 → 可撤销 }
  { #268: so do the collapsed flags of the rows that go -- but not while an undo or a redo
    runs: there the step may still shift rows back under the count (undoing an insert sets
    the row count back before it shifts the flags back), and ApplyUndoStep takes the flags
    left past the end once the whole step is done. }
  if not FUndoBusy then
    for i := ANewCount to High(FTreeCollapsedRows) do
      if FTreeCollapsedRows[i] then SetNodeCollapsedFlag(i, False, True);
  { #357: their check states as well, in one entry (see gukTreeCheck); the array is trimmed
    with them }
  if not FUndoBusy and (Length(FTreeChecks) > ANewCount) then
  begin
    RecordTreeChecks(gukTreeCheck, ANewCount);
    SetLength(FTreeChecks, ANewCount);
  end;
  { #352: rows that come again start as their levels say (an undo trims them once its step is
    done, as it does the flags) }
  if not FUndoBusy and (Length(FTreeSettled) > ANewCount) then
    SetLength(FTreeSettled, ANewCount);
end;

procedure TTyCustomStringGrid.SetRowHidden(ARow: Integer; AHidden: Boolean);
var
  i: Integer;
  e: TTyGridUndoEntry;
  k: string;
begin
  { 只挡负数。**不挡上界** —— 增删行时这里会短暂地写到"即将存在"的那一行
    (ShiftCells 跑在 RowCount 改变之前),按当时的 RowCount 挡掉的话
    标记就丢了。公开入口 HideRow 自己有边界检查。 }
  if ARow < 0 then Exit;
  k := IntToStr(ARow);
  i := FHiddenRows.IndexOf(k);
  if (i >= 0) = AHidden then Exit;      { 已经是这个状态 —— 不是一次改动 }

  if (not FUndoBusy) and (FUndoLimit <> 0) then
  begin
    e := Default(TTyGridUndoEntry);
    e.Kind := gukRowHidden;
    e.Row := ARow;
    e.OldHidden := i >= 0;
    RecordUndo(e);
  end;

  if AHidden then FHiddenRows.Add(k) else FHiddenRows.Delete(i);
  { 藏/放一行就改变了参与显示的行集合 —— 显示序、行高前缀和、汇总统统失效。
    **放在这里**而不是放在调用方:撤销走的是 ApplyUndoStep,它够不着
    HideRow/UnHideRow 里那一句。(批量期间只置标志,EndUpdateOrder 统一重建。) }
  InvalidateOrder;
end;

procedure TTyCustomStringGrid.HandleAttrChanging(const AKey: string);
var
  e: TTyGridUndoEntry;
begin
  if FUndoBusy or (FUndoLimit = 0) then Exit;
  e := Default(TTyGridUndoEntry);
  e.Kind := gukCellAttr;
  e.AttrKey := AKey;
  e.Attr := SnapshotAttr(AKey);
  RecordUndo(e);
end;

procedure TTyCustomStringGrid.SetRowHeights(ARow, AValue: Integer);
var
  old: Integer;
  e: TTyGridUndoEntry;
begin
  old := GetRowHeights(ARow);
  inherited SetRowHeights(ARow, AValue);
  if FUndoBusy or (FUndoLimit = 0) then Exit;
  { 拿**钳制之后**的实际值比 —— 撞上 MinRowHeight/MaxRowHeight 时
    什么都没变,别往栈里塞一条按下去没反应的记录。 }
  if GetRowHeights(ARow) = old then Exit;
  e := Default(TTyGridUndoEntry);
  e.Kind := gukRowHeight;
  e.Row := ARow;
  e.OldHeight := old;
  RecordUndo(e);
end;

procedure TTyCustomStringGrid.RecordUndo(const AEntry: TTyGridUndoEntry);
var
  n: Integer;
  step: TTyGridUndoStep;
begin
  if FUndoBusy or (FUndoLimit = 0) then Exit;

  { 一条记录攒得过大(比如往十万行里灌数据)—— 与其留一条**残缺**的记录,
    不如整条作废并清空栈:半条撤销记录还原出来的是一张四不像的表,
    比"这一步撤销不了"危险得多。 }
  if FUndoDepth > 0 then
  begin
    if FUndoOverflow then Exit;
    if Length(FUndoOpen) >= 200000 then
    begin
      { **别调 ClearUndo** —— 它顺手把 FUndoOverflow 清成 False,于是这条
        "本条作废"的标志自己把自己抹掉:后面的条目继续往 FUndoOpen 里攒,
        CloseUndoGroup 时 `if not FUndoOverflow` 成立,**正好把那半条残缺记录
        推进了栈**,设计要防的事照样发生。清栈的三行在这里内联。 }
      SetLength(FUndoOpen, 0);
      SetLength(FUndoStack, 0);
      SetLength(FRedoStack, 0);
      FUndoOverflow := True;      { 必须在清栈**之后**置位 }
      Exit;
    end;
    n := Length(FUndoOpen);
    SetLength(FUndoOpen, n + 1);
    FUndoOpen[n] := AEntry;
    Exit;
  end;

  { 不在事务里:自成一条(单格编辑走的就是这条路)。 }
  SetLength(step, 1);
  step[0] := AEntry;
  PushUndoStep(step);
  SetLength(FRedoStack, 0);     { 新操作让重做链作废 —— 与所有编辑器一致 }
end;

{ 逆着放回去。返回的是"反记录":把当前值记下来,于是重做就是再逆一次。
  条目要**倒着**走 —— 同一格被改过多次时,最早那次才是真正的原值。 }
function TTyCustomStringGrid.ApplyUndoStep(const AStep: TTyGridUndoStep): TTyGridUndoStep;
var
  i, n, i2: Integer;
  back: TTyGridUndoEntry;
  e: TTyGridUndoEntry;
  gone: array of Integer;
begin
  SetLength(Result, Length(AStep));
  n := 0;
  for i := Length(AStep) - 1 downto 0 do
  begin
    e := AStep[i];
    case e.Kind of
      gukCell:
        begin
          Result[n].Kind := gukCell;
          Result[n].Col := e.Col;
          Result[n].Row := e.Row;
          Result[n].OldText := GetCells(e.Col, e.Row);
          { Not range-checked: a column the code removed since is not recorded, and Ctrl+Z
            must not raise for it. }
          StoreCell(e.Col, e.Row, e.OldText);
        end;
      gukRowCount:
        begin
          Result[n].Kind := gukRowCount;
          Result[n].OldCount := RowCount;
          RowCount := e.OldCount;
        end;
      gukCellAttr:
        begin
          Result[n].Kind := gukCellAttr;
          Result[n].AttrKey := e.AttrKey;
          Result[n].Attr := SnapshotAttr(e.AttrKey);
          RestoreAttr(e.AttrKey, e.Attr);
        end;
      gukRowHeight:
        begin
          Result[n].Kind := gukRowHeight;
          Result[n].Row := e.Row;
          Result[n].OldHeight := GetRowHeights(e.Row);
          SetRowHeights(e.Row, e.OldHeight);
        end;
      gukRowHidden:
        begin
          Result[n].Kind := gukRowHidden;
          Result[n].Row := e.Row;
          Result[n].OldHidden := IsHiddenRow(e.Row);
          SetRowHidden(e.Row, e.OldHidden);
        end;
      gukTreeCollapsed:
        begin
          Result[n].Kind := gukTreeCollapsed;
          Result[n].Row := e.Row;
          Result[n].OldHidden := TreeFlag(e.Row);
          SetNodeCollapsedFlag(e.Row, e.OldHidden, False);
          InvalidateOrder;
        end;
      gukTreeRowShift:
        begin
          { the opposite shift, on the flags as they are now; its own opposite is the redo }
          Result[n].Kind := gukTreeRowShift;
          Result[n].Row := e.Row;
          Result[n].OldCount := -e.OldCount;
          if e.OldCount > 0 then
          begin
            Result[n].OldHidden := ShiftTreeFlags(e.Row, -1, False);
            Result[n].OldCheck := ShiftTreeChecks(e.Row, -1, TyNodeCheckNew);   { #357 }
          end
          else
          begin
            ShiftTreeFlags(e.Row, 1, e.OldHidden);
            ShiftTreeChecks(e.Row, 1, e.OldCheck);
          end;
          InvalidateOrder;
        end;
      gukTreeRowMove:
        begin
          Result[n].Kind := gukTreeRowMove;
          SetLength(Result[n].Rows, Length(e.Rows));
          for i2 := 0 to High(e.Rows) div 2 do
          begin
            Result[n].Rows[2 * i2] := e.Rows[2 * i2 + 1];
            Result[n].Rows[2 * i2 + 1] := e.Rows[2 * i2];
          end;
          MoveTreeFlags(e.Rows, True);
          InvalidateOrder;
        end;
      gukTreeFlagsBack:
        begin
          { the redo brought the rows back: so their flags; the next undo takes them again
            as it takes any row's (below), so there is nothing to record for it here }
          for i2 := 0 to High(e.Rows) do SetNodeCollapsedFlag(e.Rows[i2], True, False);
          InvalidateOrder;
          Continue;
        end;
      gukTreeCheck:
        begin
          { #357: as gukTreeCollapsed; the opposite holds the states as they are now }
          Result[n].Kind := gukTreeCheck;
          SetLength(Result[n].Rows, Length(e.Rows));
          for i2 := 0 to High(e.Rows) do
            Result[n].Rows[i2] := (e.Rows[i2] shr 2) shl 2 or TreeCheckByte(e.Rows[i2] shr 2);
          for i2 := 0 to High(e.Rows) do
            SetTreeCheckByte(e.Rows[i2] shr 2, e.Rows[i2] and 3);
          FTreeChecksStale := True;          { the parents follow }
        end;
      gukTreeCheckBack:
        begin
          { #357: as gukTreeFlagsBack -- the next undo takes the states again with their rows }
          for i2 := 0 to High(e.Rows) do
            SetTreeCheckByte(e.Rows[i2] shr 2, e.Rows[i2] and 3);
          FTreeChecksStale := True;
          Continue;
        end;
      { --- 列结构。三种互为对方的反记录,所以重做自然成立。 --- }
      gukColDelete:
        begin
          { 撤销"删列" = 把它插回去并还原它的全部身份。
            反记录是"插列",于是重做会把它再删掉。 }
          Result[n].Kind := gukColInsert;
          Result[n].Col := e.Col;
          InsertColumn(e.Col);
          ApplyColumnSnapshot(e.Col, e.ColSnap);
        end;
      gukColInsert:
        begin
          { 撤销"插列" = 删掉它。反记录带上它此刻的样子,重做才插得回来。 }
          Result[n].Kind := gukColDelete;
          Result[n].Col := e.Col;
          Result[n].ColSnap := SnapshotColumn(e.Col);
          DeleteColumn(e.Col);
        end;
      gukColMove:
        begin
          { 撤销"换位" = 把那一列放回它原来站的位置;反记录记下它此刻的位置,
            重做时同一段代码再放回来(#111)。 }
          Result[n].Kind := gukColMove;
          Result[n].Col := e.Col;
          if (e.Col >= 0) and (e.Col < Header.Columns.Count) then
          begin
            Result[n].OldCount := TTyColumn(Header.Columns.Items[e.Col]).Position;
            TTyColumn(Header.Columns.Items[e.Col]).Position := e.OldCount;
          end;
        end;
    end;
    Inc(n);
  end;
  SetLength(Result, n);
  { #268: a flag still past the last row now belongs to a row this step took away (undoing an
    insert, or a row count that grew). It goes with its row, and comes back with it: an entry
    that the redo applies last -- the first of the opposite step, which runs backwards. }
  SetLength(gone, 0);
  for i2 := RowCount to High(FTreeCollapsedRows) do
    if FTreeCollapsedRows[i2] then
    begin
      SetLength(gone, Length(gone) + 1);
      gone[High(gone)] := i2;
    end;
  if Length(gone) > 0 then
  begin
    for i2 := 0 to High(gone) do SetNodeCollapsedFlag(gone[i2], False, False);
    SetLength(Result, n + 1);
    for i2 := n downto 1 do Result[i2] := Result[i2 - 1];
    Result[0] := Default(TTyGridUndoEntry);
    Result[0].Kind := gukTreeFlagsBack;
    Result[0].Rows := gone;
  end;
  { #357: so do the check states, in one entry }
  back := TreeChecksEntry(gukTreeCheckBack, RowCount);
  if Length(back.Rows) > 0 then
  begin
    SetLength(Result, Length(Result) + 1);
    for i2 := High(Result) downto 1 do Result[i2] := Result[i2 - 1];
    Result[0] := back;
  end;
  if Length(FTreeCollapsedRows) > RowCount then SetLength(FTreeCollapsedRows, RowCount);
  if Length(FTreeSettled) > RowCount then SetLength(FTreeSettled, RowCount);   { #352 }
  if Length(FTreeChecks) > RowCount then SetLength(FTreeChecks, RowCount);     { #357 }
  { 反记录也要倒着存,这样重做时再倒一次就回到原顺序。 }
end;

procedure TTyCustomStringGrid.Undo;
var
  n: Integer;
  inv: TTyGridUndoStep;
begin
  if not CanUndo then Exit;
  FUndoBusy := True;
  BeginUpdate;
  try
    n := Length(FUndoStack) - 1;
    inv := ApplyUndoStep(FUndoStack[n]);
    SetLength(FUndoStack, n);
    n := Length(FRedoStack);
    SetLength(FRedoStack, n + 1);
    FRedoStack[n] := inv;
  finally
    EndUpdate;
    FUndoBusy := False;
  end;
end;

procedure TTyCustomStringGrid.Redo;
var
  n: Integer;
  inv: TTyGridUndoStep;
begin
  if not CanRedo then Exit;
  FUndoBusy := True;
  BeginUpdate;
  try
    n := Length(FRedoStack) - 1;
    inv := ApplyUndoStep(FRedoStack[n]);
    SetLength(FRedoStack, n);
    PushUndoStep(inv);
  finally
    EndUpdate;
    FUndoBusy := False;
  end;
end;

procedure TTyCustomStringGrid.CheckCellIndex(ACol, ARow: Integer);
begin
  if (ACol < 0) or (ACol >= Header.Columns.Count) or (ARow < 0) or (ARow >= RowCount) then
    raise EListError.CreateFmt(
      '%s: cell [%d, %d] is outside the grid (%d columns, %d rows)',
      [ClassName, ACol, ARow, Header.Columns.Count, RowCount]);
end;

procedure TTyCustomStringGrid.SetCells(ACol, ARow: Integer; const AValue: string);
begin
  CheckCellIndex(ACol, ARow);
  StoreCell(ACol, ARow, AValue);
end;

procedure TTyCustomStringGrid.StoreCell(ACol, ARow: Integer; const AValue: string);
var
  k: string;
  e: TTyGridUndoEntry;
begin
  k := CellKey(ACol, ARow);
  { 脏标记挂在这个收口点上 —— 编辑提交、粘贴、填充柄、勾选框、撤销/重做、
    行列增删搬格子,统统经过这里(与撤销的记录点是同一处口子)。
    只在值**真的**变了时置位:重复写同一个值不算改过。 }
  if GetCells(ACol, ARow) <> AValue then FModified := True;
  if not FUndoBusy then
  begin
    e.Kind := gukCell;
    e.Col := ACol;
    e.Row := ARow;
    e.OldText := GetCells(ACol, ARow);
    e.OldCount := 0;
    if e.OldText <> AValue then RecordUndo(e);
  end;
  if AValue = '' then
  begin
    FCells.Delete(k)                  { 写空串 = 删除条目,稀疏存储不为空值留位置 }
  end
  else
    FCells.Items[k] := AValue;        { 已存在则覆写,不存在则新增 }
  { 数据变了 → 汇总要重算。挂在这个收口点上,于是编辑、粘贴、填充、
    行置换、撤销全都自动失效 —— 与撤销的记录点是同一处口子。 }
  InvalidateAggregates;
  { #271: a host may keep the levels in any cell: the tree is read again on the next
    question (the order is not rebuilt for an edit, as before). Review: a tree from the key
    and the parent column is read from those two only -- a write to another column (an edit,
    a check box, a paste) leaves it as it is instead of reading and hashing every row again. }
  if not TreeFromKeys then DropTreeIndex
  { #348: a key or a parent of a tree from the data moves rows within the tree: so its order }
  else if (ACol = FTreeKeyColumn) or (ACol = FTreeParentColumn) then
    InvalidateOrder;
  { #343: the rows are grouped by the cells of the grouped columns: a write to one regroups --
    data filled in after the grouping was set (a form's) goes into its groups }
  if CellGroupsRows(ACol) then InvalidateOrder;
  Invalidate;
  { #140: written while the user edits it, the cell's new value goes into the editor, as LCL's
    EditorDoSetValue does -- the commit used to write the user's draft over it. }
  if FEditing and not FEndingEdit and (ACol = FEditCol) and (ARow = FEditRow) then
  begin
    EndEdit(False);
    BeginEdit(ACol, ARow);
  end;
end;

procedure TTyCustomStringGrid.ClearRowContents(AFrom, ACount: Integer);
var
  r, c: Integer;
begin
  if ACount <= 0 then Exit;
  if AFrom < 0 then AFrom := 0;
  if AFrom >= RowCount then Exit;
  if AFrom + ACount > RowCount then ACount := RowCount - AFrom;

  BeginUpdate;                { 整批一条撤销记录 }
  try
    for r := AFrom to AFrom + ACount - 1 do
      for c := 0 to Header.Columns.Count - 1 do
        SetEditText(c, r, '');
  finally
    EndUpdate;
  end;
end;

procedure TTyCustomStringGrid.ClearColContents(AFrom, ACount: Integer);
var
  r, c: Integer;
begin
  if ACount <= 0 then Exit;
  if AFrom < 0 then AFrom := 0;
  if AFrom >= Header.Columns.Count then Exit;
  if AFrom + ACount > Header.Columns.Count then
    ACount := Header.Columns.Count - AFrom;

  BeginUpdate;
  try
    for c := AFrom to AFrom + ACount - 1 do
      for r := 0 to RowCount - 1 do
        SetEditText(c, r, '');
  finally
    EndUpdate;
  end;
end;

function TTyCustomStringGrid.ClearRows: Boolean;
begin
  Result := RowCount > 0;
  if not Result then Exit;          { already empty -- LCL answers False here too }
  EndEdit(False);                   { an editor open over a row that is about to vanish }
  BeginUpdate;                      { structure + content = ONE undo record }
  try
    ClearCells;                     { see the declaration: sparse storage would resurrect }
    FixedRows := 0;                 { frozen counts describe rows that no longer exist }
    FixedRowsBottom := 0;
    RowCount := 0;
  finally
    EndUpdate;
  end;
  { The cursor and the selection addressed rows that are gone. Park them at the origin
    rather than leaving Row pointing past the end -- MoveCursor is not used because it
    would ask OnSelectCell about a cell that does not exist. }
  FRow := 0;
  ClearSelection;
end;

function TTyCustomStringGrid.ClearCols: Boolean;
begin
  Result := Header.Columns.Count > 0;
  if not Result then Exit;
  EndEdit(False);
  BeginUpdate;
  try
    ClearCells;
    { Sort keys and filters name columns by index; with no columns left every one of
      them dangles, and the display order would be rebuilt against them on the next
      paint. Drop them with the columns they refer to. }
    ClearSortColumns;
    ClearFilters;
    FixedCols := 0;
    FixedColsRight := 0;
    Header.Columns.Clear;
  finally
    EndUpdate;
  end;
  FCol := 0;
  ClearSelection;
  InvalidateColumnCache;
  UpdateScrollBars;
  Invalidate;
end;

procedure TTyCustomStringGrid.Clear;
begin
  { LCL 的 body(grids.pas:10302)就是这两句。包一层 BeginUpdate,于是整表清空
    算**一条**撤销记录而不是两条 —— 与本单元其余批量操作同一条纪律。 }
  BeginUpdate;
  try
    ClearRows;
    ClearCols;
  finally
    EndUpdate;
  end;
end;

procedure TTyCustomStringGrid.ClearCells;
var
  keys: TStringList;
  i, sep, c, r: Integer;
  e: TTyGridUndoEntry;
begin
  { 从前这里直接 `FCells.Clear` —— 绕过 SetCells 那个记录点,于是清空不可撤销,
    连带**导入 CSV**整件事也撤不回来(导入的第一步就是清空)。
    收口点保证的只是**经过它的**改动:绕过去就什么都不剩。

    做法是"先逐条记原值,再整表清掉",而不是逐格走 Cells[] ——
    记下的东西一模一样,但省掉了逐格拆字典的开销。
    条数超上限时 RecordUndo 自己会整条作废并清栈(既有的溢出保护)。 }
  if (not FUndoBusy) and (FUndoLimit <> 0) then
  begin
    BeginUpdate;                { 整个清空 = 一条记录 }
    try
      keys := TStringList.Create;
      try
        SnapshotCellKeys(keys);
        for i := 0 to keys.Count - 1 do
        begin
          sep := Pos(':', keys[i]);
          c := StrToIntDef(Copy(keys[i], 1, sep - 1), -1);
          r := StrToIntDef(Copy(keys[i], sep + 1, MaxInt), -1);
          if (c < 0) or (r < 0) then Continue;
          e := Default(TTyGridUndoEntry);
          e.Kind := gukCell;
          e.Col := c;
          e.Row := r;
          e.OldText := GetCells(c, r);
          RecordUndo(e);
        end;
      finally
        keys.Free;
      end;
      FCells.Clear;
    finally
      EndUpdate;
    end;
  end
  else
    FCells.Clear;

  { 数据没了 → 汇总也得重算。SetCells 上挂的那处失效同样够不着这里。 }
  InvalidateAggregates;
  Invalidate;
end;

{ 把"写过的格"的键快照到 ADest。顺序不定 —— 两个调用方都不关心顺序
  (ShiftCells 自己按数值重排,AutoFitColumnWidth 只是扫一遍)。 }
procedure TTyCustomStringGrid.CollectKey(Item: string; const Key: string;
  var AContinue: Boolean);
begin
  if FKeySink <> nil then FKeySink.Add(Key);
  AContinue := True;
end;

procedure TTyCustomStringGrid.SnapshotCellKeys(ADest: TStrings);
begin
  FKeySink := ADest;
  try
    FCells.Iterate(@CollectKey);
  finally
    FKeySink := nil;
  end;
end;

function TTyCustomStringGrid.StoredCellCount: Integer;
begin
  Result := FCells.Count;
end;

function TTyCustomStringGrid.StoredCellAttrCount: Integer;
begin
  Result := FAttrs.Count;
end;

function TTyCustomStringGrid.GetCellText(ACol, ARow: Integer): string;
begin
  { 先给宿主事件机会(虚拟模式);没接事件就用自带存储。 }
  Result := inherited GetCellText(ACol, ARow);
  if Result = '' then
    Result := GetCells(ACol, ARow);
end;

function TTyCustomStringGrid.GetEditText(ACol, ARow: Integer): string;
begin
  Result := GetCells(ACol, ARow);
end;

procedure TTyCustomStringGrid.SetEditText(ACol, ARow: Integer; const AText: string);
begin
  Cells[ACol, ARow] := AText;
end;

procedure TTyCustomStringGrid.CursorMoved(AOldCol, AOldRow: Integer);
begin
end;

procedure TTyCustomStringGrid.SetSelectionMode(AValue: TTyGridSelectionMode);
begin
  if FSelectionMode = AValue then Exit;
  FSelectionMode := AValue;
  Invalidate;
end;

{ 读窗体文件时,Col / Row 可能先于它们指向的列(Header)和行数(RowCount)读到:第三方的
  TTyCustomStringGrid 按自己的顺序发布(库里的 TTyStringGrid 先发布 Header 和 RowCount)。
  那时还没有列和行,MoveCursor 会把它钳到 0,存下的光标位置就丢了。所以先记着,Loaded 时
  按读进来的列和行再落位;读进来时就落得下的照旧当场生效。 }
procedure TTyCustomStringGrid.SetCol(AValue: Integer);
begin
  if csLoading in ComponentState then
  begin
    FColWaits := AValue > Header.Columns.Count - 1;
    if FColWaits then
    begin
      FStreamedCol := AValue;
      Exit;
    end;
  end;
  { #346: on a group row Col is only remembered -- moving to the data row Row keeps would open
    the group the user collapsed around it }
  if FGroupFocused then
  begin
    RememberGroupRowCol(AValue);
    Exit;
  end;
  MoveCursor(AValue, FRow);
end;

procedure TTyCustomStringGrid.SetRow(AValue: Integer);
begin
  if csLoading in ComponentState then
  begin
    FRowWaits := AValue > RowCount - 1;
    if FRowWaits then
    begin
      FStreamedRow := AValue;
      Exit;
    end;
  end;
  MoveCursor(FCol, AValue);
end;

procedure TTyCustomStringGrid.Loaded;
var
  c, r: Integer;
begin
  inherited Loaded;
  { #357: the wrong-class image lists refused while this form was read (TreeImages) }
  TyImageListGuardLoaded(Self);
  { #343: the grouping the form's columns were saved with }
  ColumnGroupingChanged(False);
  { #127:窗体里存着的排序在这里种下排序键(见 SeedSort)。 }
  if Header.SortColumn <> NoColumn then
    SeedSort(Header.SortColumn, Header.SortDirection);
  if not (FColWaits or FRowWaits) then Exit;
  if FColWaits then c := FStreamedCol else c := FCol;
  if FRowWaits then r := FStreamedRow else r := FRow;
  FColWaits := False;
  FRowWaits := False;
  { 走 MoveCursor:光标的钳制、隐藏列、选区锚点都只在那一处,读窗体时当场生效的值也走它。 }
  MoveCursor(c, r);
end;

{ 从 AFrom 起沿 AStep 方向(屏幕次序,#111)找第一个可编辑的列;找不到就原样返回。 }
function TTyCustomStringGrid.NextEditableCol(AFrom, AStep, ARow: Integer): Integer;
var
  p: Integer;
begin
  Result := AFrom;
  if AStep = 0 then Exit;
  if (AFrom < 0) or (AFrom >= Header.Columns.Count) then Exit;
  p := ColumnPlace(AFrom);
  while (p >= 0) and (p < Header.Columns.Count) do
  begin
    if EditorKindFor(ColumnAtPlace(p), ARow) <> gekNone then Exit(ColumnAtPlace(p));
    Inc(p, AStep);
  end;
end;

function TTyCustomStringGrid.TabMove(ABack: Boolean): Boolean;
var
  r: Integer;
begin
  { 折行时也要落在**可见**列上,别折到一个隐藏列里去。
    前后、行首行尾都按屏幕次序(#111);行按屏幕上的上下(#139)。 }
  Result := True;
  if ABack then
  begin
    if ColumnPlace(FCol) > ColumnPlace(FirstVisibleCol) then
      MoveCursor(ColumnStep(FCol, -1), FRow)
    else
    begin
      r := RowStep(FRow, -1);
      if r = FRow then Exit(False);
      MoveCursor(LastVisibleCol, r);
    end;
  end
  else
  begin
    if ColumnPlace(FCol) < ColumnPlace(LastVisibleCol) then
      MoveCursor(ColumnStep(FCol, 1), FRow)
    else
    begin
      r := RowStep(FRow, 1);
      if r = FRow then Exit(False);
      MoveCursor(FirstVisibleCol, r);
    end;
  end;
end;

procedure TTyCustomStringGrid.MoveCursor(ACol, ARow: Integer);
var
  wasEditing: Boolean;
begin
  wasEditing := FEditing;
  PlaceCursor(ACol, ARow);
  { #462: the editor follows the cursor -- or comes back on the cell the cursor stayed on
    (OnSelectCell refused the move), as LCL's MoveNextSelectable reopens it "whether or not
    a movement was valid". A press opens it on its release instead (MouseUp). }
  ShowAlwaysShownEditor(wasEditing);
end;

procedure TTyCustomStringGrid.PlaceCursor(ACol, ARow: Integer);
var
  canSel, wasGroup: Boolean;
  oldCol, oldRow: Integer;
begin
  { #346: a move a paint's rebuild made and has not told yet is told before this one }
  if FReportPending then ReportGroupFocus;
  { 钳制到合法范围 —— 越界的光标会让绘制与命中都失去参照。 }
  if ACol < 0 then ACol := 0;
  if ARow < 0 then ARow := 0;
  if ACol > Header.Columns.Count - 1 then ACol := Header.Columns.Count - 1;
  if ARow > RowCount - 1 then ARow := RowCount - 1;
  { #346: from a group row onto the data row Row still names is a move all the same }
  if (ACol = FCol) and (ARow = FRow) and not FGroupFocused then Exit;

  { **隐藏列上不能停光标** —— 停上去的话编辑器会在一个看不见的地方打开。
    沿本次移动的方向找下一个可见列;方向不明(直接赋值)时先往右找、再往左找。
    "方向"是**屏幕上**的方向:比的是两列的次序,不是下标(#111)。 }
  if IsHiddenColumn(ACol) then
  begin
    if ACol <> FCol then
      ACol := NextVisibleCol(ACol, Sign(ColumnPlace(ACol) - ColumnPlace(FCol)))
    else
      ACol := NextVisibleCol(ACol, 1);
    if IsHiddenColumn(ACol) then ACol := NextVisibleCol(ACol, -1);
  end;

  { 跳过不可编辑的格:沿**本次移动的方向**继续找,而不是原地不动 ——
    原地不动的话方向键会像撞墙,用户以为网格卡了。
    找不到就落回原来的目标(总得有个当前格)。 }
  if FSkipReadOnly and (ARow = FRow) and (ACol <> FCol) then
    ACol := NextEditableCol(ACol, Sign(ColumnPlace(ACol) - ColumnPlace(FCol)), ARow);

  { 光标要动了 —— 先把正在编辑的格提交掉,否则编辑框会悬在旧位置。
    提交被校验拦下就**不动**:FCol/FRow 保持原样,这正是 OnSelectCell 否决时
    调用方早已在读的那个"没动"信号(BeginEdit 靠它退出)。
    被拦下时把焦点还给编辑器:到这里的是点击/按键,焦点变化已经完成,抢回来是安全的。 }
  if FEditing and not TryEndEdit(True) then begin RefocusEditor; Exit; end;

  canSel := True;
  if Assigned(FOnSelectCell) then FOnSelectCell(Self, ACol, ARow, canSel);
  if not canSel then Exit;

  oldCol := FCol;
  oldRow := FRow;
  wasGroup := FGroupFocused;
  FCol := ACol;
  FRow := ARow;
  LeaveGroupFocus(False);      { #346: told below, once the cursor stands on its row }

  { **光标一动,选区锚点就跟着走** —— 除非正在 Shift 扩选。

    从前重锚这件事散落在 MouseDown / KeyDown / FindAndSelect / ClearSelection
    四个调用点上各写一遍,MoveCursor 自己不管。于是任何**没走这四条路**的移动
    (上移/下移、跳转、直接赋 Row/Col)都留下一个陈旧锚点,选区从旧位置一路
    拉到新位置 —— 用户看到的是"上移一下,莫名多选了一格"。
    收口在这里之后,漏掉是不可能的:要拉长必须显式声明在扩选。 }
  if not FExtendingSelection then AnchorSelection;

  { #285: a cursor sent to a row inside a collapsed group or under a collapsed node was
    nowhere on screen. Only when the ROW changed: a step sideways on a row the user has just
    collapsed away must not open it again. }
  { #346: and when it comes off a group row: Row was kept, not revealed, while it was there. }
  if (FRow <> oldRow) or wasGroup then RevealRow(FRow);

  { 光标走到哪,视口跟到哪 —— 除非这一次是被 goDontScrollPartCell 摁住的点击。 }
  if not FSuppressScrollIntoView then ScrollIntoView(FCol, FRow);
  Invalidate;
  { The hidden-column and read-only skips above can land the cursor back where it was. }
  if (FCol <> oldCol) or (FRow <> oldRow) then CursorMoved(oldCol, oldRow);
  if wasGroup then FocusedGroupChanged;    { #346 }
end;

procedure TTyCustomStringGrid.MouseDown(Button: TMouseButton; Shift: TShiftState;
  X, Y: Integer);
var
  hit: TTyGridHit;
  gPos, gIdx: Integer;
  gPath: string;
  onMark: Boolean;
begin
  { #462: see the fields. }
  FInPress := True;
  FPressOpensEditor := False;
  try
  { #48. A press on the grid first leaves the edited cell, the way moving to another cell
    does: a valid value is committed and the gesture goes on; one OnValidateCell refuses
    keeps the editor where it is and the whole gesture is dropped -- the base class's half
    too (dragging a column wider, moving a column, the double-click auto-fit), or the grid
    would change shape under an editor that stays. Scrolling does not come through here;
    the editor follows its cell instead (EditorFollowCell). }
  { #345: a chip pressed before whose release never came (the capture went elsewhere) is not
    this press's: left armed, this press's release would flip or move its level }
  CancelChipPress;
  FGestureRefused := False;
  if FEditing and not TryEndEdit(True) then
  begin
    FGestureRefused := True;
    RefocusEditor;
    ReportUnfilledMask;   { #67 }
    Exit;
  end;
  inherited MouseDown(Button, Shift, X, Y);
  { 每次按下都从头记:上一次按住的来历不能带到这一次。 }
  FCellPress := False;
  FSortArmedCol := -1;
  FPressOnToggle := False;
  FPressOnGroup := False;
  FPanelDragCol := -1;
  if not IsEnabled then Exit;

  { #345: a press in the grouping panel: on a chip it may be a click (flip its direction) or
    the start of a drag (re-level, or out to ungroup) -- MouseMove / MouseUp tell }
  if FShowGroupPanel and (Y >= 0) and (Y < HeaderTopPx) then
  begin
    if Button = mbLeft then
    begin
      FChipPress := GroupChipAt(X, Y);
      FChipPressX := X;
      FChipPressY := Y;
      FChipDragging := False;
      if FChipPress >= 0 then Invalidate;
    end;
    Exit;
  end;

  { 填充柄优先于一切:它压在选区右下角那一格上,不先判它就会被当成
    "在那一格上按下"而重置选区。 }
  if (Button = mbLeft) and PtInRect(FillHandleRect, Point(X, Y)) then
  begin
    FFillDragging := True;
    FFillToCol := FCol;
    FFillToRow := FRow;
    Exit;
  end;

  { 右键:只**报告**点在哪,不动光标、不进编辑 —— 与资源管理器一致,
    右键是"问",不是"选"。从前整条右键路径被开头的 `Button <> mbLeft` 全挡掉了。 }
  if Button = mbRight then
  begin
    hit := CellAt(X, Y);
    if (hit.Part = ghpHeader) and (hit.Col >= 0) then
    begin
      if Assigned(OnHeaderRightClick) then OnHeaderRightClick(Self, hit.Col);
      { #345: with the grouping panel shown and no menu of the grid's own, its header menu }
      if FShowGroupPanel and (PopupMenu = nil) then ShowHeaderMenu(hit.Col, X, Y);
    end
    else if hit.Part = ghpCell then
    begin
      if not CanClickCell(hit.Col, hit.Row) then Exit;
      if Assigned(OnRightClickCell) then OnRightClickCell(Self, hit.Col, hit.Row);
    end;
    Exit;
  end;

  if Button <> mbLeft then Exit;

  { 命中走 CellAt —— 与绘制同源,所以点哪格就选哪格,不会错位。 }
  { #346: a press on a group row puts the cursor on it. It toggles the group only on its
    expand mark (GroupToggleRect, the rectangle the mark is drawn in) -- or anywhere on the
    row under gtRowClick, as every press did before; a double-click toggles it (DblClick). }
  if GetGroupCol >= 0 then
  begin
    gPos := RowPosAt(Y, GridMetrics);      { #355: a pinned group row is this row }
    if (gPos >= 0) and IsGroupRow(gPos, gIdx) then
    begin
      FPressOnGroup := True;
      gPath := FGroups[gIdx].Path;
      { #355: on its mark where it is drawn now -- putting the cursor on it may scroll it (a
        pinned row pushed up under another, a row half out of view) }
      onMark := (FGroupToggle = gtRowClick) or PtInRect(GroupToggleRect(gPos), Point(X, Y));
      if HandleAllocated and CanFocus then SetFocus;
      FocusGroupRow(gIdx);
      if onMark then
      begin
        FPressOnToggle := True;
        gIdx := GroupIndexOfPath(gPath, gIdx);
        if gIdx >= 0 then ToggleGroup(gIdx);
      end;
      Exit;
    end;
  end;

  hit := CellAt(X, Y);
  { 树形三角优先于单元格 —— 它压在树形列那一格的左侧,
    不先判就会被当成"在那一格上按下"而只是移动光标。
    命中用的就是绘制用的那个矩形(TreeToggleRect),两者不可能分叉。 }
  if (Button = mbLeft) and (TreeColumn >= 0) and (hit.Part = ghpCell)
     and PtInRect(TreeToggleRect(hit.Row), Point(X, Y)) then
  begin
    FPressOnToggle := True;   { #168 }
    ToggleNode(hit.Row);
    Exit;
  end;
  { #357: so is a node's check box -- and, as on TTyTreeView, a click on it only toggles it:
    the cursor stays, nothing is edited (nor by the double-click its presses make) }
  if (Button = mbLeft) and FTreeCheckBoxes and (TreeColumn >= 0) and (hit.Part = ghpCell)
     and PtInRect(TreeCheckRect(hit.Row), Point(X, Y)) then
  begin
    FPressOnToggle := True;
    UserToggleNodeCheck(hit.Row);
    Exit;
  end;
  { 点筛选行 = 在那一列的筛选位里开编辑器。 }
  if (hit.Part = ghpFilterRow) and (hit.Col >= 0) then
  begin
    BeginFilterEdit(hit.Col);
    Exit;
  end;
  if (hit.Part = ghpHeader) and (hit.Col >= 0)
     and ShowsFilterButton(hit.Col)
     and PtInRect(HeaderFilterRect(hit.Col, HeaderHeightPx), Point(X, Y)) then
  begin
    FPressedHeaderCol := -1;   { #155:点筛选按钮不是点列头 }
    ShowColumnFilterDropDown(hit.Col);
    Exit;
  end;
  { #345: a header pressed while the grouping panel is shown may be dragged into it }
  if (hit.Part = ghpHeader) and (hit.Col >= 0) and FShowGroupPanel
     and (FPressedHeaderCol >= 0) and (GridColumn(hit.Col) <> nil)
     and GridColumn(hit.Col).Groupable then
    FPanelDragCol := hit.Col;
  if (hit.Part = ghpHeader) and (hit.Col >= 0)
     and (hoHeaderClickAutoSort in Header.Options)
     and (coAllowClick in TTyColumn(Header.Columns.Items[hit.Col]).Options) then   { #155 }
  begin
    { 这里只**武装**,排序在 MouseUp 里做:排序是点击语义,点击 = 按下并在同一处
      松开。从前在按下时就排,于是按在分隔线上准备拖宽的那一下先把表排了一遍
      (基类刚把它武装成拖宽,这里用 CellAt 重新命中、一看是列头就排),双击
      分隔线自适应列宽也顺带排一次。
      FPressedHeaderCol >= 0 是基类"这一下按在列体上"的记账 —— 分隔线那几像素
      它在更早处就 Exit 了,连按下态都不记,拿它来排除分隔线最准。 }
    if FPressedHeaderCol >= 0 then FSortArmedCol := hit.Col;
    Exit;
  end;
  if hit.Part = ghpCell then
  begin
    { 否决要在**任何副作用之前** —— 只挡住 OnClickCell 而让光标照样跑,
      对宿主来说等于没挡住。 }
    if not CanClickCell(hit.Col, hit.Row) then Exit;
    FCellPress := True;   { 从这一格按下的 —— 之后按住移动才是拖选 }

    { 链接:点一下发事件,然后**照常往下走** —— 链接格也是格子,
      点了该选中、该拿到焦点。Exit 掉的话点链接会让选区停在别处。 }
    if (CellDisplayFor(hit.Col, hit.Row) = gcdHyperlink)
       and Assigned(FOnCellLinkClick) then
      FOnCellLinkClick(Self, hit.Col, hit.Row);

    { 按钮格:点在按钮上就进按下态,松开时才算触发(与真按钮一致)。 }
    if (CellDisplayFor(hit.Col, hit.Row) = gcdButton)
       and PtInRect(CellButtonRect(hit.Col, hit.Row), Point(X, Y)) then
    begin
      SetPressedButton(hit.Col, hit.Row);
      Invalidate;
    end;

    { 无头环境(无窗口句柄)下 SetFocus 会抛异常 —— 句柄没落地就别抢焦点。 }
    if HandleAllocated and CanFocus then SetFocus;

    { Ctrl+点 = 把当前这块**固化**下来,再从新格开一块 —— 这就是离散多选。
      Shift+点 = 从原锚点拉到这里;普通点 = 清掉离散区并把锚点收到当前格。

      固化必须在 **MoveCursor 之前**:光标是活动矩形的另一个角,先挪光标的话
      固化下来的是已经被拉长的那一块(Ctrl+点第 4 行会把 1..4 整段吞进去)。 }
    if ssCtrl in Shift then
      CommitActiveSelection
    else if not (ssShift in Shift) then
      SetLength(FSelRects, 0);

    FExtendingSelection := (ssShift in Shift) and (goRangeSelect in Options);
    { goDontScrollPartCell:半露的格被点中时不把它滚进来。
      闸只罩住**这一次** MoveCursor —— 键盘导航仍然要滚,LCL 的这个标志
      管的也只是点击。 }
    FSuppressScrollIntoView := goDontScrollPartCell in Options;
    { #462: the editor goAlwaysShowEditor keeps open comes on the release (MouseUp). }
    FPressOpensEditor := True;
    try
      MoveCursor(hit.Col, hit.Row);
    finally
      FExtendingSelection := False;
      FSuppressScrollIntoView := False;
    end;
    SelectionChanged;
    { 勾选框:点在方块上就切换。命中用的是绘制同一个槽,所以点哪切哪。 }
    if (EditorKindFor(hit.Col, hit.Row) = gekCheckBox)
       and PtInRect(CheckBoxRect(hit.Col, hit.Row), Point(X, Y)) then
      ToggleCellChecked(hit.Col, hit.Row);

    { 星级:点第几颗星就是几分。命中同样走绘制那套矩形。 }
    if EditorKindFor(hit.Col, hit.Row) = gekRating then
      SetRatingByPoint(hit.Col, hit.Row, X, Y);

    { 省略号按钮:点它就把控制权交给宿主(弹什么对话框是宿主的事)。
      点格的其它地方仍然是普通行内编辑。 }
    if (EditorKindFor(hit.Col, hit.Row) = gekEllipsis)
       and PtInRect(EllipsisRect(hit.Col, hit.Row), Point(X, Y)) then
    begin
      InvokeEllipsis(hit.Col, hit.Row);
      Exit;
    end;

    if Assigned(OnClickCell) then OnClickCell(Self, hit.Col, hit.Row);
  end;
  finally
    FInPress := False;
  end;
end;


procedure TTyCustomStringGrid.MouseUp(Button: TMouseButton; Shift: TShiftState;
  X, Y: Integer);
var
  bc, br, sc, lvl: Integer;
  hit: TTyGridHit;
  gcols: TTyIntArray;
  gc: TTyGridColumn;
begin
  try
  if FGestureRefused then
  begin
    FGestureRefused := False;   { the release of a refused press ends nothing it never began }
    Exit;
  end;
  { #345: a chip let go of: a click flips its direction; dragged, it goes where it was
    dropped in the panel, or out of the grouping when dropped outside it }
  if FChipPress >= 0 then
  begin
    lvl := FChipPress;
    FChipPress := -1;
    gcols := GroupColumns;
    if (Button = mbLeft) and (lvl <= High(gcols)) then
      if not FChipDragging then
      begin
        gc := GridColumn(gcols[lvl]);
        if gc <> nil then
          if gc.GroupDirection = sdAscending then gc.GroupDirection := sdDescending
          else gc.GroupDirection := sdAscending;
      end
      else if (Y >= 0) and (Y < HeaderTopPx) and (X >= 0) and (X < ClientWidth) then
        PlaceGroupColumn(gcols[lvl], GroupPanelDropIndex(X))
      else
        PlaceGroupColumn(gcols[lvl], -1);
    FChipDragging := False;
    FPanelDropIndex := -1;
    Invalidate;
    inherited MouseUp(Button, Shift, X, Y);
    Exit;
  end;
  { #345: a header dropped into the grouping panel groups by its column there }
  if FPanelDragCol >= 0 then
  begin
    lvl := FPanelDragCol;
    FPanelDragCol := -1;
    if (Button = mbLeft) and (FPanelDropIndex >= 0) and (Y >= 0) and (Y < HeaderTopPx) then
    begin
      FSortArmedCol := -1;
      PlaceGroupColumn(lvl, FPanelDropIndex);
    end;
    if FPanelDropIndex >= 0 then
    begin
      FPanelDropIndex := -1;
      Invalidate;
    end;
  end;
  { 松开才真正填 —— 拖的过程里只记目标。 }
  if FFillDragging then
  begin
    FFillDragging := False;
    FillFromSelectionTo(FFillToCol, FFillToRow);
    Exit;
  end;

  GetPressedButton(bc, br);
  if (Button = mbLeft) and (bc >= 0) then
  begin
    SetPressedButton(-1, -1);
    Invalidate;
    { 只有"按下与松开落在同一个按钮上"才算一次点击 —— 按下后拖走再松开应当作废。 }
    hit := CellAt(X, Y);
    if (hit.Part = ghpCell) and (hit.Col = bc) and (hit.Row = br)
       and PtInRect(CellButtonRect(bc, br), Point(X, Y)) then
      if Assigned(OnCellButtonClick) then OnCellButtonClick(Self, bc, br);
  end;

  { 列头点击 = 按下并在**同一列头**上松开,中间没把列拖走。排序挂在这儿而不是
    按下(理由见 MouseDown 里武装的地方)。修饰键读松开这一刻的。 }
  if FSortArmedCol >= 0 then
  begin
    sc := FSortArmedCol;
    FSortArmedCol := -1;
    if (Button = mbLeft) and not FHeaderDragMoved then
    begin
      hit := CellAt(X, Y);
      if (hit.Part = ghpHeader) and (hit.Col = sc) then
      begin
        { Shift+点 = **追加**次级排序列(先按 A 排、A 相同再按 B 排),
          普通点 = 重置成单列排序。与文件管理器/Excel 一致。 }
        if ssShift in Shift then
        begin
          if SortDirectionOf(sc) = sdAscending then
            AddSortColumn(sc, sdDescending)
          else
            AddSortColumn(sc, sdAscending);
        end
        else
          ToggleSortColumn(sc);
      end;
    end;
  end;
  FCellPress := False;
  inherited MouseUp(Button, Shift, X, Y);
  finally
    { #462: whatever the press did -- moved the cursor, sorted, dragged a column -- the editor
      goAlwaysShowEditor keeps open is back on the cursor's cell once it is over. }
    if Button = mbLeft then
    begin
      FPressOpensEditor := False;
      ShowAlwaysShownEditor(False);
    end;
  end;
end;

function TTyCustomStringGrid.EditorMinFor(ACol: Integer): Integer;
var c: TTyGridColumn;
begin
  c := GridColumn(ACol);
  if c <> nil then Result := c.MinValue else Result := 0;
end;

function TTyCustomStringGrid.EditorMaxFor(ACol: Integer): Integer;
var c: TTyGridColumn;
begin
  c := GridColumn(ACol);
  if c <> nil then Result := c.MaxValue else Result := 100;
end;

function TTyCustomStringGrid.EditMaskFor(ACol: Integer): string;
var c: TTyGridColumn;
begin
  Result := '';
  c := GridColumn(ACol);
  if c <> nil then Result := c.EditMask;
end;

function TTyCustomStringGrid.CharCaseFor(ACol: Integer): TEditCharCase;
var c: TTyGridColumn;
begin
  Result := ecNormal;
  c := GridColumn(ACol);
  if c <> nil then Result := c.CharCase;
end;

function TTyCustomStringGrid.ValidCharsFor(ACol, ARow: Integer): string;
var
  c: TTyGridColumn;
begin
  Result := '';
  c := GridColumn(ACol);
  if c <> nil then Result := c.ValidChars;
  { 数值列即使没显式配 ValidChars,也不该让人敲进字母。 }
  if (Result = '') and (EditorKindFor(ACol, ARow) = gekNumeric) then
    Result := '0123456789+-.,eE';
end;

function TTyCustomStringGrid.MaxEditLengthFor(ACol, ARow: Integer): Integer;
var
  c: TTyGridColumn;
begin
  Result := 0;
  c := GridColumn(ACol);
  if c <> nil then Result := c.MaxEditLength;
end;

procedure TTyCustomStringGrid.KeyPress(var Key: Char);
var
  vc: string;
begin
  inherited KeyPress(Key);
  { #357: the space of the Space that toggled a node is not typed into the cell }
  if FTreeSpaceKey then
  begin
    FTreeSpaceKey := False;
    if Key = ' ' then
    begin
      Key := #0;
      Exit;
    end;
  end;
  if not IsEnabled then Exit;
  if FEditing then Exit;              { 编辑器自己收键 }
  { #346: on a group row - + * act on the group, and nothing types. The character a pad key
    sends after KeyDown acted on it is passed over. }
  if FGroupFocused then
  begin
    if (FGroupPadKey <> #0) and (Key = FGroupPadKey) then
      FGroupPadKey := #0
    else if Key in ['-', '+', '*'] then
      GroupRowAction(GetFocusedGroup, Key);
    if Key >= #32 then Key := #0;
    Exit;
  end;
  if Key < #32 then Exit;             { 控制字符不算录入 }
  if EditorKindFor(FCol, FRow) in [gekNone, gekCheckBox] then Exit;

  { 星级格:敲数字就是几分(#61),0 清空,超过 TyGridRatingMax 的不理。不开编辑器,
    光标也不动 —— 连着录入时和文本格一样,敲完按 Enter / ↓ 去下一行。 }
  if EditorKindFor(FCol, FRow) = gekRating then
  begin
    if (Key >= '0') and (Key <= Chr(Ord('0') + TyGridRatingMax)) then
      SetRatingValue(FCol, FRow, Ord(Key) - Ord('0'));
    Key := #0;
    Exit;
  end;

  { 按键级过滤:非法字符连编辑都不进,而不是等提交时再退回 ——
    "敲进去了又被弹回来"比"根本敲不进去"更让人困惑。 }
  vc := ValidCharsFor(FCol, FRow);
  if (vc <> '') and (Pos(Key, vc) = 0) then
  begin
    Key := #0;
    Exit;
  end;

  if not TypeIntoCell(Key) then Exit;
  Key := #0;
end;

function TTyCustomStringGrid.EmptyIntoCell: Boolean;
begin
  Result := False;
  if EditorKindFor(FCol, FRow) in [gekNone, gekCheckBox, gekRating] then Exit;
  Result := BeginEdit;
  if not Result then Exit;
  if FEditor.Visible then FEditor.Text := ''
  else if FMemoEditor.Visible then FMemoEditor.Text := ''
  else if FCalcEditor.Visible then FCalcEditor.Text := ''
  else if FMaskEditor.Visible then FMaskEditor.Text := '';
end;

function TTyCustomStringGrid.TypeIntoCell(const AChar: string): Boolean;
var
  key: TUTF8Char;
  was: string;
  home: Word;
begin
  Result := BeginEdit;
  if not Result then Exit;
  key := AChar;
  { 这一笔就是新内容的第一个字符 —— 覆盖原值,与 Excel 一致。 }
  if FEditor.Visible then
  begin
    FEditor.Text := AChar;
    FEditor.MaxLength := MaxEditLengthFor(FCol, FRow);
    { AChar 按约定就是**一个**字符,所以光标位置是 1 —— TTyEdit 的 SelStart 数的是
      码点不是字节,一个汉字在这里同样只算 1。 }
    FEditor.SelStart := 1;
  end
  { #64. Every other editor opened and never saw the key. It now gets it through its own
    UTF8KeyPress -- the way a real key arrives -- so its own rules decide what the key does:
    the spin and calculator edits take digits, the mask fills its first slot, the date picker
    types into a field, the pick list finds the item by its letter (and commits, #59). LCL's
    grid does the same (grids.pas EditorShowChar -> SendCharToEditor).
    The key replaces what was there, as above: an editor with a selection selects everything
    first. (The calculator and the mask, both TTyEdits, have done so already when the focus
    came from the keyboard, as it did here -- AutoSelect; said again so the replacing does not
    hang on how the focus arrived. The memo has no AutoSelect.) The spin edit has no
    selection, so it is emptied -- and given its number back when it does not take the key,
    or a key it refuses would leave the cell blank.
    A host editor (OnCreateEditLink) is none of these and keeps the key out: there is no way
    to hand it one. Neither do the cells with nothing to type into (check box, rating, slider,
    colour) -- none of these editors is showing for them. }
  else if FSpinEditor.Visible then
  begin
    was := FSpinEditor.Text;
    FSpinEditor.Text := '';
    TTyEditorKeyAccess(FSpinEditor).UTF8KeyPress(key);
    if FSpinEditor.Text = '' then FSpinEditor.Text := was;
  end
  else if FMemoEditor.Visible then
  begin
    FMemoEditor.SelectAll;
    TTyEditorKeyAccess(FMemoEditor).UTF8KeyPress(key);
  end
  else if FCalcEditor.Visible then
  begin
    FCalcEditor.SelectAll;
    TTyEditorKeyAccess(FCalcEditor).UTF8KeyPress(key);
  end
  else if FMaskEditor.Visible then
  begin
    FMaskEditor.SelectAll;
    TTyEditorKeyAccess(FMaskEditor).UTF8KeyPress(key);
  end
  else if FDateEditor.Visible then
  begin
    { Every date and time cell shares this one picker, and it keeps the field the last edit
      left it on. The key starts what the cell will hold, so it goes where Home and then the
      key would put it: into the first field. }
    home := VK_HOME;
    TTyEditorKeyAccess(FDateEditor).KeyDown(home, []);
    TTyEditorKeyAccess(FDateEditor).UTF8KeyPress(key);
  end
  else if FPickEditor.Visible then
    TTyEditorKeyAccess(FPickEditor).UTF8KeyPress(key);
end;

procedure TTyCustomStringGrid.UTF8KeyPress(var UTF8Key: TUTF8Char);
var
  vc: string;
begin
  inherited UTF8KeyPress(UTF8Key);
  { 单字节留给 KeyPress —— 那条路上的吞键语义(Key := #0)这里给不出来,
    而且两条都跑一遍会开两次编辑。 }
  if Length(UTF8Key) <= 1 then Exit;
  if not IsEnabled then Exit;
  if FEditing then Exit;              { 编辑器自己收键 }
  if FGroupFocused then Exit;         { #346: nothing types on a group row }
  if EditorKindFor(FCol, FRow) in [gekNone, gekCheckBox] then Exit;
  { ValidChars 是一串**字符**,所以用整字去找:一个汉字要么整个在里面,要么不在。
    逐字节找会把汉字的某个字节当成 ASCII 命中。 }
  vc := ValidCharsFor(FCol, FRow);
  if (vc <> '') and (Pos(string(UTF8Key), vc) = 0) then Exit;
  TypeIntoCell(UTF8Key);
end;

{ 按住 Shift 的导航键是**扩选**:锚点不动,选区从锚点拉到新光标。
  其余情况一律由 MoveCursor 自己重锚(选区退化成一格)——
  从前这里在末尾补一句 AnchorSelection,而它只覆盖导航键这一小撮;
  程序化移动光标压根走不到这儿,锚点就陈旧了。收口到 MoveCursor 之后,
  这里只需要声明"这一次是扩选"。 }
procedure TTyCustomStringGrid.KeyDown(var Key: Word; Shift: TShiftState);
var
  changes: Cardinal;
  r0: TRect;
  n0, c0, w0: Integer;
begin
  changes := FSelChanges;
  r0 := ActiveSelectionRect;
  n0 := Length(FSelRects);
  c0 := FCol;
  w0 := FRow;
  FGroupPadKey := #0;     { #346: a new key; the last one's character has come or never will }
  FTreeSpaceKey := False; { #357: the same }
  NavKeyDown(Key, Shift);
  { #168:键盘挪了选区也是选区变了 —— 从前只有鼠标那条路发 OnSelectionChanged。
    途中已经发过(Ctrl+A 之类)就不再发第二遍。 }
  if (FSelChanges = changes) and ((FCol <> c0) or (FRow <> w0)
     or not EqualRect(r0, ActiveSelectionRect) or (n0 <> Length(FSelRects))) then
    SelectionChanged;
  { #462: a key on the grid itself (the cell had no editor, or the key closed it) }
  ShowAlwaysShownEditor(False);
end;

procedure TTyCustomStringGrid.NavKeyDown(var Key: Word; Shift: TShiftState);
var
  navKey: Word;
  oldCol, oldRow: Integer;
begin
  oldCol := FCol;
  oldRow := FRow;
  { Key 会在下面被置 0(表示已消费),所以想知道"按的是哪个键"必须先存一份。 }
  navKey := Key;
  inherited KeyDown(Key, Shift);
  if not IsEnabled then Exit;
  { #346: a grouped grid's keys first -- the grouping wins over a tree column }
  if GroupRowKeyDown(Key, Shift) then Exit;
  if GroupAltKeyDown(Key, Shift) then Exit;
  if not FEditing and GroupNavKeyDown(Key, Shift) then Exit;
  if TreeKeyDown(Key, Shift) then Exit;     { #281: after the host's OnKeyDown }

  { 只有**导航键 + Shift** 才算扩选。Ctrl+A / Ctrl+C / Ctrl+V 都不该动锚点
    (Ctrl+A 尤其:从前末尾那句无差别的 AnchorSelection 会把刚拉满的选区
     立刻收回成一格,全选看上去完全没反应)。 }
  FExtendingSelection := (ssShift in Shift) and (goRangeSelect in Options)
    and (navKey in [VK_LEFT, VK_RIGHT,
    VK_UP, VK_DOWN, VK_HOME, VK_END, VK_PRIOR, VK_NEXT]);
  try

  case Key of
    { 左/右在这里是**布局方向**,不是文字方向 —— 网格里方向键跟着眼睛走,
      所以 RTL 下它们对调(镜像范围文档 §6.3 第 4 条画的正是这条线:
      文本编辑里的左右归 BiDi 层管,列表/网格/标签页/菜单里的归镜像层管)。
      Home/End 不翻:它们是**逻辑**首尾,答的恒是第一/最后一列
      (RTL 下第一列在屏幕右边,Home 仍然去那里)。
      选区锚点与角落也不翻:它们存的是列**下标**,和像素无关。 }
    { The backstop for abandoning an edit. Every editor now cancels on Esc itself, but a
      HOST editor supplied through OnCreateEditLink is the grid's guest and carries no such
      wiring -- when focus is on the grid rather than inside that guest, this is the way out. }
    VK_ESCAPE: if FEditing then begin EndEdit(False); Key := 0; end;
    VK_LEFT:  begin MoveCursor(ColumnStep(FCol, ArrowColStep(-1)), FRow); Key := 0; end;
    VK_RIGHT: begin MoveCursor(ColumnStep(FCol, ArrowColStep(1)), FRow); Key := 0; end;
    VK_UP:    begin MoveCursor(FCol, RowStep(FRow, -1)); Key := 0; end;
    VK_DOWN:  begin MoveCursor(FCol, RowStep(FRow, 1)); Key := 0; end;
    { Ctrl+Home / Ctrl+End: the first and the last cell, as in LCL (grids.pas VK_HOME). }
    VK_HOME:  begin
                if ssCtrl in Shift then MoveCursor(FirstVisibleCol, RowStep(FRow, -RowCount))
                else MoveCursor(FirstVisibleCol, FRow);
                Key := 0;
              end;
    VK_END:   begin
                if ssCtrl in Shift then MoveCursor(LastVisibleCol, RowStep(FRow, RowCount))
                else MoveCursor(LastVisibleCol, FRow);
                Key := 0;
              end;
    { A page, as LCL turns it: the rows fully on screen, minus one (#57). }
    VK_PRIOR: begin MoveCursor(FCol, RowStep(FRow, -PageRowStep)); Key := 0; end;
    VK_NEXT:  begin MoveCursor(FCol, RowStep(FRow, PageRowStep)); Key := 0; end;
    VK_F2:    begin BeginEdit; Key := 0; end;
    { #169: on a cell not being edited they open its editor emptied, as in LCL (grids.pas
      VK_DELETE, VK_BACK): Enter keeps the empty cell, Esc gives the text back. }
    VK_DELETE, VK_BACK:
      if (Shift = []) and not FEditing and EmptyIntoCell then Key := 0;
    { Enter = 提交并**向下推进一格**。表格录入是一列一列往下敲的,
      停在原地会让用户每敲一格都得再按一次方向键。 }
    VK_RETURN: begin
                 { **非编辑态**才把回车交给宿主。编辑态的回车仍旧是
                   "提交并下移" —— 那条手感不能被这个钩子改掉。 }
                 if not FEditing then
                 begin
                   if (ssCtrl in Shift) and Assigned(FOnCtrlReturn) then
                   begin
                     FOnCtrlReturn(Self, FCol, FRow);
                     Key := 0;
                     Exit;
                   end;
                   if (not (ssCtrl in Shift)) and Assigned(FOnReturn) then
                   begin
                     FOnReturn(Self, FCol, FRow);
                     Key := 0;
                     Exit;
                   end;
                 end;
                 if FEditing and not TryEndEdit(True) then begin Key := 0; RefocusEditor; Exit; end;
                 MoveCursor(FCol, RowStep(FRow, 1));
                 Key := 0;
               end;
    { Tab = 按**格**推进,到行尾折到下一行行首。
      不拦的话 Tab 会把焦点整个弹出网格 —— 表格里这是最让人措手不及的一下。 }
    VK_TAB:   begin
                { goTabs 关掉 = 把 Tab 还给对话框。**不置 Key := 0** 才是关键:
                  LCL 靠 Key 还在不在来决定要不要换焦点,吞掉它就等于
                  "关了也还是不放行"。外面是 try..finally,直接 Exit 安全。 }
                if not (goTabs in Options) then Exit;
                if FEditing and not TryEndEdit(True) then begin Key := 0; RefocusEditor; Exit; end;
                { #139: at the last cell (the first, going back) Tab is left alone, and the
                  focus moves on out of the grid -- otherwise the keyboard could never leave. }
                if not TabMove(ssShift in Shift) then Exit;
                Key := 0;
              end;
    VK_SPACE: if EditorKindFor(FCol, FRow) = gekCheckBox then
              begin ToggleCellChecked(FCol, FRow); Key := 0; end;
    Ord('C'): if ssCtrl in Shift then begin CopySelectionToClipboard; Key := 0; end;
    { 手势层从前接了 C/V/Z/Y/A,唯独漏了 X —— CutToClipboard 方法早就在
      (ReadOnly 退化为复制),但键盘上按 Ctrl+X 一直无声。修饰键跟自己库的
      C/V 同规(Ctrl);LCL 的网格绑的是 Shift+X(grids.pas:7815-7817,
      它家 C/V 都用 ssModifier,X 却写成 ssShift),不跟。 }
    Ord('X'): if ssCtrl in Shift then begin CutToClipboard; Key := 0; end;
    Ord('V'): if ssCtrl in Shift then begin PasteFromClipboard; Key := 0; end;
    { #140: not on a read-only grid -- the keys are the user's, and ReadOnly is what the user
      may not change (Undo and Redo from code still work, as Cells[] := does). }
    Ord('Z'): if (ssCtrl in Shift) and not FReadOnly then begin Undo; Key := 0; end;
    Ord('Y'): if (ssCtrl in Shift) and not FReadOnly then begin Redo; Key := 0; end;
    Ord('A'): if ssCtrl in Shift then
              begin
                { **走 SelectAll,不要在这里内联抄一遍。**
                  从前这里是抄的,于是漏了两件事:不清离散选区(Ctrl+点出来的块
                  会残留)、不发 OnSelectionChanged。同一个动作两条不等价的实现,
                  是最难查的一类不一致。 }
                SelectAll;
                Key := 0;
              end;
  end;

    { #140: a move that is not extending the selection drops the Ctrl+click blocks, as a plain
      click does -- left selected, a later Cut cleared them. }
    if ((FCol <> oldCol) or (FRow <> oldRow)) and not FExtendingSelection
       and (Length(FSelRects) > 0) then
    begin
      SetLength(FSelRects, 0);
      Invalidate;
    end;
  finally
    FExtendingSelection := False;
  end;
end;



{ ---- 行序间接层与排序 ---- }

procedure TTyCustomStringGrid.ResetOrder;
begin
  SetLength(FOrder, 0);
  SetLength(FRank, 0);
  FOrderValid := False;
end;

procedure TTyCustomStringGrid.CalcFooter(ACol: Integer);
var
  g, nCols: Integer;
begin
  { #353: the subtotals the groups are ordered by are among the ones asked for again }
  if ((ACol < 0) or (ACol = FGroupSortColumn)) and GroupSortApplies then
  begin
    InvalidateOrder;
    UpdateScrollBars;
  end;
  if ACol < 0 then
  begin
    InvalidateAggregates;
    Exit;
  end;
  { 只掀掉这一列的有效位。数组长度不对(还没建过缓存)就什么都不用做。 }
  if (ACol <= High(FAggValid)) then FAggValid[ACol] := False;
  { #272: "this column changed" is said of the groups' subtotals of it too }
  nCols := Header.Columns.Count;
  if (ACol < nCols) and (Length(FGroupAggValid) = Length(FGroups) * nCols) then
    for g := 0 to High(FGroups) do FGroupAggValid[g * nCols + ACol] := False;
  Inc(FGroupAggGen);
  Invalidate;
end;

procedure TTyCustomStringGrid.InvalidateAggregates;
begin
  { 长度归零 = 全部失效。下次用到时按当时的列数重建 ——
    列增删之后也就不必单独再失效一次。 }
  SetLength(FAggValid, 0);
  SetLength(FAggCache, 0);
  SetLength(FAggKind, 0);
  SetLength(FGroupAggValid, 0);    { #272 }
  SetLength(FGroupAggCache, 0);
  Inc(FGroupAggGen);
  FBandRowsValid := False;    { #288 }
end;

procedure TTyCustomStringGrid.InvalidateOrder;
begin
  { 显示序变了 → 参与统计的行集合就变了。筛选、隐藏行、分组、行数增删
    最终都汇到这里,所以汇总的失效也挂在这一处。 }
  InvalidateAggregates;
  DropTreeIndex;        { #271: rows came, went or moved -- the tree is read again }
  { a host event inside the build changed what the order is built from }
  if FBuildingOrder then FOrderChangedWhileBuilding := True;
  { 批量期间不重建 —— EndUpdateOrder 里统一来一次。 }
  if FUpdatingOrder > 0 then
  begin
    FOrderValid := False;
    FRowTopsValid := False;
    Exit;
  end;
  FOrderValid := False;
  FRowTopsValid := False;    { 显示序变了 → 行高前缀和也失效 }
end;

procedure TTyCustomStringGrid.InvalidateGridOrder;
begin
  InvalidateOrder;
end;

procedure TTyCustomStringGrid.HideRow(ARow: Integer);
begin
  if (ARow < 0) or (ARow >= RowCount) then Exit;   { 公开入口的边界 }
  SetRowHidden(ARow, True);      { 记录点在那儿 }
  InvalidateOrder;
  UpdateScrollBars;
  Invalidate;
end;

procedure TTyCustomStringGrid.UnHideRow(ARow: Integer);
begin
  SetRowHidden(ARow, False);
  InvalidateOrder;
  UpdateScrollBars;
  Invalidate;
end;

function TTyCustomStringGrid.IsHiddenRow(ARow: Integer): Boolean;
begin
  Result := FHiddenRows.IndexOf(IntToStr(ARow)) >= 0;
end;

function TTyCustomStringGrid.NumHiddenRows: Integer;
begin
  Result := FHiddenRows.Count;
end;

procedure TTyCustomStringGrid.UnHideAllRows;
var
  i: Integer;
  hidden: array of Integer;   { 别叫 rows —— 与 Rows[] 属性撞名 }
begin
  if FHiddenRows.Count = 0 then Exit;
  { 逐行走记录点,而不是把表 Clear 掉 —— 直接清表的话这一步撤销不了
    (栈里那些 HideRow 的记录还原的是"本来就没藏"的行,按下去毫无动静)。
    整批算一条。 }
  SetLength(hidden, FHiddenRows.Count);
  for i := 0 to FHiddenRows.Count - 1 do
    hidden[i] := StrToIntDef(FHiddenRows[i], -1);
  BeginUpdate;
  try
    for i := 0 to High(hidden) do
      if hidden[i] >= 0 then SetRowHidden(hidden[i], False);
  finally
    EndUpdate;
  end;
  InvalidateOrder;
  UpdateScrollBars;
  Invalidate;
end;

function TTyCustomStringGrid.RowPassesFilter(ARow: Integer): Boolean;
var
  i, colIdx: Integer;
  flt, vals: string;
begin
  Result := True;
  { 列过滤:所有设了过滤的列都要匹配(AND 关系)。 }
  for i := 0 to FColFilters.Count - 1 do
  begin
    flt := FColFilters.ValueFromIndex[i];
    if flt = '' then Continue;
    colIdx := StrToIntDef(FColFilters.Names[i], -1);
    if colIdx < 0 then Continue;
    if not TyGridFilterMatches(GetCellText(colIdx, ARow), flt) then
    begin
      Result := False;
      Exit;
    end;
  end;
  { 值集合过滤(列头下拉勾的那些)—— 与文本过滤 AND。 }
  for i := 0 to FValFilters.Count - 1 do
  begin
    colIdx := StrToIntDef(FValFilters.Names[i], -1);
    if colIdx < 0 then Continue;
    vals := FValFilters.ValueFromIndex[i];
    if vals = '' then Continue;
    { vals 两头本来就带分隔符,这里不用再补。 }
    if Pos('|^|' + GetCellText(colIdx, ARow) + '|^|', vals) = 0 then
    begin
      Result := False;
      Exit;
    end;
  end;

  if Assigned(FOnFilterRow) then FOnFilterRow(Self, ARow, Result);
  { 显式隐藏压过一切 —— 它是用户的直接动作,不是条件。
    放在最后,连 OnFilterRow 说"要"也盖不过去。 }
  if Result and IsHiddenRow(ARow) then Result := False;
end;

procedure TTyCustomStringGrid.RebuildOrder;
var
  i, n: Integer;
  keys: TTyGridSortKeys;
begin
  { #276: a host event called while the order is built (OnGetGroupKey, OnFilterRow, ...)
    that asks for the order gets it as it stands -- a second build inside this one would
    pull the arrays from under it. One that changes the grid leaves the order invalid, so
    the next question builds it again. }
  if FBuildingOrder then Exit;
  FBuildingOrder := True;
  FOrderChangedWhileBuilding := False;
  { #358: no footer rows until a build puts some in (BuildGroups, BuildTreeOrder) -- a count
    left from an order of another kind numbered the rows of this one }
  FTreeFooters := False;
  FGroupFooterCount := 0;
  SetLength(FFooterPos, 0);
  try
  { #352: the nodes' start states, before the order is built from them -- here, or where the
    order is made to follow them (SyncTreeOrder), so that the order always has the states
    the nodes have. #359: none while the grid is grouped. }
  ApplyTreeStart;
  SetLength(FOrder, RowCount);
  SetLength(FRank, RowCount);
  for i := 0 to RowCount - 1 do FRank[i] := -1;   { 默认"不显示" }

  { #269, #270: a tree has an order of its own -- filtered with its ancestors in mind,
    sorted among siblings. The flat path below is left unindented inside the else so that
    its lines stay as they were. }
  if TreeOrderApplies then
  begin
    BuildTreeOrder(EffectiveSortKeys);
    { review: the tree the order was built from, for SyncTreeOrder }
    FOrderTreeGen := FTreeIdxGen + 1;
    FOrderParents := Copy(FTreeParents, 0, Length(FTreeParents));
  end
  else
  begin
  n := 0;
  for i := 0 to RowCount - 1 do
    { #359: no node hides a row here. This is a grid without a tree column, or a grouped
      one, and while a grid is grouped grouping wins: its tree column is a plain column,
      its groups, their counts and subtotals hold every row the filter lets through. }
    if RowPassesFilter(i) then
    begin
      FOrder[n] := i;
      Inc(n);
    end;
  SetLength(FOrder, n);

  { 一次排完:分组列(如果有)在前,用户的排序键在后。
    从前是"先按 FSortCol 排一遍,BuildGroups 里再按分组列排一遍" ——
    第二遍会把第一遍的结果整个盖掉,用户的排序列就这么没了。 }
  keys := EffectiveSortKeys;
  if Length(keys) > 0 then MergeSortOrderByKeys(keys);
  OrderByGroupKeys;       { #278, #289: the grouping's own order of its keys }

  { 分组:在排好序的显示序上,按分组列的值切段并插入合成分组行。
    必须在排序**之后** —— 否则同组的行不相邻,切不出段。 }
  if GetGroupCol >= 0 then
    BuildGroups;
  { #353: the groups in the order of a subtotal -- worked out from the groups just cut }
  if GroupSortApplies then OrderGroupsBySubtotal;
  end;

  { 顺手记下"显示序是不是恒等"。合并、拖行都要问这件事,
    而每次现算是 O(n) —— 在这里算是顺路的。 }
  FOrderIsIdentity := True;
  for i := 0 to High(FOrder) do
    if FOrder[i] <> i then
    begin
      FOrderIsIdentity := False;
      Break;
    end;

  for i := 0 to High(FOrder) do
    if (FOrder[i] >= 0) and (FOrder[i] <= High(FRank)) then FRank[FOrder[i]] := i;

  FOrderValid := not FOrderChangedWhileBuilding;
  Inc(FOrderBuilds);      { #280: what the tree lines worked out from the old order is stale }
  finally
    FBuildingOrder := False;
  end;
end;

procedure TTyCustomStringGrid.BuildGroups;
var
  i, lvl, n, depth: Integer;
  src, dst: array of Integer;
  { 当前这一串祖先组的下标(每级一个),以及它们的键。 }
  openIdx: array of Integer;
  prevRow: array of Integer;     { the first row of the group open at each level }
  keys: array of string;
  key, path: string;
  anyCollapsed, footers: Boolean;
  firstDiff: Integer;
  { #274: where in dst the footers went; their codes are final only once the number of
    groups is known (a footer is coded after every heading). }
  footPos: array of Integer;
  nFoot: Integer;
  { #355: with StickyGroupRows, each position's innermost group }
  sticky: Boolean;
  posGroup: array of Integer;

  procedure Emit(AValue, AGroup: Integer);
  begin
    if n >= Length(dst) then SetLength(dst, 2 * n + 16);
    dst[n] := AValue;
    if sticky then
    begin
      if n >= Length(posGroup) then SetLength(posGroup, Length(dst));
      posGroup[n] := AGroup;
    end;
    Inc(n);
  end;

  { #274: the group open at ALevel ends here. Its footer goes in when footers are asked
    for, no ancestor is collapsed, and it is expanded (or gfAlways shows it anyway). }
  procedure CloseGroup(ALevel: Integer);
  var g: Integer;
  begin
    g := openIdx[ALevel];
    if g < 0 then Exit;
    if footers and not AnyAncestorCollapsed(openIdx, ALevel)
       and (not FGroups[g].Collapsed or (FGroupFooters = gfAlways)) then
    begin
      if nFoot >= Length(footPos) then SetLength(footPos, 2 * nFoot + 8);
      footPos[nFoot] := n;
      Inc(nFoot);
      Emit(-(g + 1), g);
    end;
    if sticky then FGroupEndPos[g] := n - 1;    { #355: its last position, footer and all }
  end;

  procedure OpenGroup(ALevel: Integer; const AKey, APath: string);
  var g: Integer;
  begin
    g := Length(FGroups);
    SetLength(FGroups, g + 1);
    SetLength(FHeadPos, g + 1);
    FHeadPos[g] := -1;
    FGroups[g].Key := AKey;
    FGroups[g].Count := 0;
    FGroups[g].Level := ALevel;
    FGroups[g].Path := APath;
    FGroups[g].Collapsed := IsPathCollapsed(APath, ALevel);     { #352 }
    SetLength(FGroups[g].Rows, 0);
    openIdx[ALevel] := g;
    if sticky then             { #355 }
    begin
      SetLength(FGroupParent, g + 1);
      SetLength(FGroupEndPos, g + 1);
      if ALevel > 0 then FGroupParent[g] := openIdx[ALevel - 1] else FGroupParent[g] := -1;
      FGroupEndPos[g] := -1;
    end;
    { 分组行进显示序 —— 但只有在**所有祖先都展开**时才看得见。 }
    if not AnyAncestorCollapsed(openIdx, ALevel) then
    begin
      FHeadPos[g] := n;       { #346 }
      Emit(-(g + 1), g);
    end;
  end;

begin
  SetLength(FGroups, 0);
  SetLength(FHeadPos, 0);          { #346 }
  SetLength(FPosGroup, 0);         { #355 }
  SetLength(FGroupParent, 0);
  SetLength(FGroupEndPos, 0);
  sticky := FStickyGroupRows;
  SetLength(posGroup, 0);
  SetLength(FGroupAggValid, 0);    { #272: the groups are new, so are their subtotals }
  SetLength(FGroupAggCache, 0);
  Inc(FGroupAggGen);
  Inc(FGroupsGen);
  FGroupFooterCount := 0;
  depth := Length(FGroupCols);
  if (Length(FOrder) = 0) or (depth = 0) then Exit;
  footers := (FGroupFooters <> gfNone) and HasAnyAggregate;
  nFoot := 0;
  SetLength(footPos, 0);

  { 这里**不再排序**。分组列已经由 EnsureOrder 通过 EffectiveSortKeys 排在最前面了,
    同值的行必然相邻。从前这里 `FSortCol := FGroupCol` 是个真 bug ——
    它把用户选的排序列永久抹掉,而且是静默的。 }

  src := FOrder;
  SetLength(dst, 0);
  SetLength(openIdx, depth);
  SetLength(prevRow, depth);
  SetLength(keys, depth);
  for lvl := 0 to depth - 1 do
  begin
    openIdx[lvl] := -1;
    prevRow[lvl] := -1;               { no group open at this level yet }
  end;
  n := 0;
  { a column of gskAuto is judged once for the whole cut, as for a sort }
  SetLength(FAutoKinds, Header.Columns.Count);
  for i := 0 to High(FAutoKinds) do FAutoKinds[i] := gskAuto;
  FAutoKindsValid := True;
  try

  for i := 0 to High(src) do
  begin
    { 从最外层往里比:第一处不同的那一级起,后面每一级都要开新组。
      (只比本级的话,"华东/上海"换成"华北/上海"时上海那一级不会重开。)
      #289: a group is the rows of one key text -- exactly, or ignoring case with
      SortIgnoreCase (then a, A, a are one group, named by the first key met). Nothing
      coarser: '1' and '1.0' in a number column, which the sort ties on, are two groups.
      OrderByGroupKeys breaks such ties by the text, so each text's rows stand together. }
    firstDiff := depth;
    for lvl := 0 to depth - 1 do
    begin
      keys[lvl] := GroupKeyOf(lvl, src[i]);    { #278 }
      if (firstDiff = depth)
         and ((prevRow[lvl] < 0) or (CompareGroupKeyTexts(lvl, prevRow[lvl], src[i]) <> 0)) then
        firstDiff := lvl;
    end;
    { #274: the groups that end here end innermost first, so their footers come in that
      order -- before the next group's heading. }
    for lvl := depth - 1 downto firstDiff do
      CloseGroup(lvl);
    path := '';
    for lvl := 0 to depth - 1 do
    begin
      key := keys[lvl];
      { a group still open is named by its own first key, not by this row's spelling }
      if lvl < firstDiff then path := FGroups[openIdx[lvl]].Path
      else path := path + GroupPathPart(key);
      if lvl >= firstDiff then
      begin
        OpenGroup(lvl, key, path);    { captioned with the first key met }
        prevRow[lvl] := src[i];
      end;
    end;

    { 这一行算进**所有**祖先组 —— 于是每一级的小计各自成立。 }
    anyCollapsed := False;
    for lvl := 0 to depth - 1 do
    begin
      Inc(FGroups[openIdx[lvl]].Count);
      SetLength(FGroups[openIdx[lvl]].Rows, FGroups[openIdx[lvl]].Count);
      FGroups[openIdx[lvl]].Rows[FGroups[openIdx[lvl]].Count - 1] := src[i];
      if FGroups[openIdx[lvl]].Collapsed then anyCollapsed := True;
    end;

    { 任何一级折叠着,这一行就不进显示序。 }
    if not anyCollapsed then
      Emit(src[i], openIdx[depth - 1]);
  end;
  finally
    FAutoKindsValid := False;
  end;
  for lvl := depth - 1 downto 0 do
    CloseGroup(lvl);

  { #274: a footer's code comes after every heading's: -(groups + g + 1). }
  for i := 0 to nFoot - 1 do
    dst[footPos[i]] := dst[footPos[i]] - Length(FGroups);
  FGroupFooterCount := nFoot;
  FFooterPos := Copy(footPos, 0, nFoot);    { #274: for RowNumberAt }
  SetLength(dst, n);
  FOrder := dst;
  if sticky then FPosGroup := Copy(posGroup, 0, n);    { #355 }
end;

{ 这一级的**祖先**里有没有折叠着的(不含自己)。折叠的组下面连子分组行都不该露出来。 }
function TTyCustomStringGrid.AnyAncestorCollapsed(const AOpen: array of Integer;
  ALevel: Integer): Boolean;
var lvl: Integer;
begin
  Result := False;
  for lvl := 0 to ALevel - 1 do
    if (AOpen[lvl] >= 0) and FGroups[AOpen[lvl]].Collapsed then Exit(True);
end;

function TTyCustomStringGrid.TreeOrderApplies: Boolean;
begin
  { A grouped grid keeps the order it has always had: grouping wins. }
  Result := (TreeColumn >= 0) and (GetGroupCol < 0);
end;

function TTyCustomStringGrid.TreeInForce: Boolean;
begin
  { #359: while the grid is grouped its tree column is a plain column. The nodes keep their
    states meanwhile, and the tree comes back with them when it is ungrouped. }
  Result := TreeOrderApplies;
end;

procedure TTyCustomStringGrid.BuildTreeOrder(const AKeys: TTyGridSortKeys);
var
  cnt, i, p, n, cur, sp, r: Integer;
  match, hidden, below, above, counted: array of Boolean;
  { children lists in data order, slot p + 1 for parent p (slot 0: the roots) }
  firstKid, lastKid, nextSib: array of Integer;
  kids, buf, stack: array of Integer;

  function Shows(ARow: Integer): Boolean;
  begin
    Result := match[ARow];
    if Result or hidden[ARow] then Exit;
    case FTreeFilterMode of
      tfmWithAncestors: Result := below[ARow];
      tfmFullBranch:    Result := below[ARow] or above[ARow];
    else
      Result := False;
    end;
  end;

  function Opens(ARow: Integer): Boolean;
  begin
    { #280: under --grid-tree-root: 0 a root has no mark: it shows its children whatever
      its flag says }
    Result := (firstKid[ARow + 1] >= 0)
      and (FTreeOrderIgnoresCollapse or not NodeCollapsed(ARow)
           or (TreeRootFlat and (NodeParent(ARow) < 0)));
  end;

  procedure MergeRun(lo, mid, hi: Integer);
  var a, b, j: Integer;
  begin
    for j := lo to hi do buf[j] := kids[j];
    a := lo; b := mid + 1;
    for j := lo to hi do
      if a > mid then begin kids[j] := buf[b]; Inc(b); end
      else if b > hi then begin kids[j] := buf[a]; Inc(a); end
      { <= 0 takes the left one: equal siblings keep their data order }
      else if CompareRowsByKeys(AKeys, buf[a], buf[b]) <= 0 then
        begin kids[j] := buf[a]; Inc(a); end
      else begin kids[j] := buf[b]; Inc(b); end;
  end;

  procedure SortRun(lo, hi: Integer);
  var mid: Integer;
  begin
    if lo >= hi then Exit;
    mid := lo + (hi - lo) div 2;
    SortRun(lo, mid);
    SortRun(mid + 1, hi);
    if CompareRowsByKeys(AKeys, kids[mid], kids[mid + 1]) <= 0 then Exit;
    MergeRun(lo, mid, hi);
  end;

  procedure SortSiblings(ASlot: Integer);
  var c, m: Integer;
  begin
    m := 0;
    c := firstKid[ASlot];
    while c >= 0 do begin kids[m] := c; Inc(m); c := nextSib[c]; end;
    if m < 2 then Exit;
    SortRun(0, m - 1);
    firstKid[ASlot] := kids[0];
    for c := 0 to m - 2 do nextSib[kids[c]] := kids[c + 1];
    nextSib[kids[m - 1]] := -1;
    lastKid[ASlot] := kids[m - 1];
  end;

  { #358. After the last row shown of each node that is shown and has rows shown under it --
    an open one: a collapsed node has none -- that node's footer row, -(node + 1); nested ones
    close innermost first. The nodes around the row being placed are a chain of ancestors (a
    stack): each row closes those it is not under. }
  procedure AddFooters;
  var
    dst, open, openAt, footPos: array of Integer;
    m, nOpen, nFoot, k, r, lvl: Integer;

    function Under(ARow, AAncestor: Integer): Boolean;
    var x: Integer;
    begin
      lvl := NodeLevelOf(AAncestor);
      x := NodeParent(ARow);
      while (x >= 0) and (x <> AAncestor) and (NodeLevelOf(x) > lvl) do x := NodeParent(x);
      Result := x = AAncestor;
    end;

    procedure Close;
    begin
      Dec(nOpen);
      { a footer only for a node that had a row shown after it }
      if m <= openAt[nOpen] then Exit;
      if nFoot >= Length(footPos) then SetLength(footPos, 2 * nFoot + 8);
      footPos[nFoot] := m;
      Inc(nFoot);
      if m >= Length(dst) then SetLength(dst, 2 * m + 8);
      dst[m] := -(open[nOpen] + 1);
      Inc(m);
    end;

  begin
    SetLength(dst, n + 16);
    SetLength(open, 16);
    SetLength(openAt, 16);
    SetLength(footPos, 0);
    m := 0;
    nOpen := 0;
    nFoot := 0;
    for k := 0 to n - 1 do
    begin
      r := FOrder[k];
      while (nOpen > 0) and not Under(r, open[nOpen - 1]) do Close;
      if m >= Length(dst) then SetLength(dst, 2 * m + 8);
      dst[m] := r;
      Inc(m);
      if firstKid[r + 1] >= 0 then
      begin
        if nOpen >= Length(open) then
        begin
          SetLength(open, 2 * nOpen);
          SetLength(openAt, 2 * nOpen);
        end;
        open[nOpen] := r;
        openAt[nOpen] := m;
        Inc(nOpen);
      end;
    end;
    while nOpen > 0 do Close;
    if nFoot = 0 then Exit;
    SetLength(dst, m);
    FOrder := dst;
    FTreeFooters := True;
    { RowNumberAt and ShowsRowNumber read the footers as they read a grouped grid's }
    FGroupFooterCount := nFoot;
    FFooterPos := Copy(footPos, 0, nFoot);
  end;

begin
  cnt := RowCount;
  EnsureTreeIndex;
  SetLength(match, cnt);
  SetLength(hidden, cnt);
  SetLength(below, cnt);
  SetLength(above, cnt);
  SetLength(firstKid, cnt + 1);
  SetLength(lastKid, cnt + 1);
  SetLength(nextSib, cnt);
  for i := 0 to cnt do begin firstKid[i] := -1; lastKid[i] := -1; end;

  { what the filter says of each row on its own, and the children lists }
  for i := 0 to cnt - 1 do
  begin
    match[i] := RowPassesFilter(i);
    hidden[i] := (not match[i]) and IsHiddenRow(i);
    below[i] := False;
    nextSib[i] := -1;
    p := NodeParent(i) + 1;
    if lastKid[p] < 0 then firstKid[p] := i else nextSib[lastKid[p]] := i;
    lastKid[p] := i;
  end;
  { a descendant matches: children come after their parent in the tree's pre-order, so one
    pass upwards along it (#348: a tree from the data has its rows in any order) }
  if FTreeFilterMode <> tfmMatchOnly then
    for i := cnt - 1 downto 0 do
    begin
      r := TreePreRow(i);
      p := NodeParent(r);
      if (p >= 0) and (match[r] or below[r]) then below[p] := True;
    end;
  { an ancestor matches: one pass downwards }
  for i := 0 to cnt - 1 do
  begin
    r := TreePreRow(i);
    p := NodeParent(r);
    above[r] := (FTreeFilterMode = tfmFullBranch) and (p >= 0)
      and (match[p] or above[p]);
  end;

  { #269: the children of each parent sorted among themselves. A collapsed node's are not
    shown, so they are left as they are. }
  if Length(AKeys) > 0 then
  begin
    SetLength(kids, cnt);
    SetLength(buf, cnt);
    SetLength(FAutoKinds, Header.Columns.Count);
    for i := 0 to High(FAutoKinds) do FAutoKinds[i] := gskAuto;
    FAutoKindsValid := True;
    try
      { #368: a parent showing a subtotal is sorted by it. The rows a subtotal counts are the
        band's -- those this order shows with every node open, which is Shows -- worked out
        here: the band itself is taken from the order being built. }
      if SubtotalsSortTree then
      begin
        SetLength(counted, cnt);
        for i := 0 to cnt - 1 do counted[i] := Shows(i);
        PrepareSubtotalSort(AKeys, counted);
      end;
      SortSiblings(0);
      for i := 0 to cnt - 1 do
        if Opens(i) then SortSiblings(i + 1);
    finally
      FAutoKindsValid := False;
      SetLength(FSubSortTexts, 0);
      SetLength(FSubSortSet, 0);
    end;
  end;

  { the pre-order walk: a row, then its subtree when it is open, then its next sibling }
  SetLength(FOrder, cnt);
  SetLength(stack, 16);
  n := 0;
  sp := 0;
  cur := firstKid[0];
  repeat
    while cur >= 0 do
    begin
      if Shows(cur) then
      begin
        FOrder[n] := cur;
        Inc(n);
      end;
      if Opens(cur) then
      begin
        if sp >= Length(stack) then SetLength(stack, Length(stack) * 2);
        stack[sp] := nextSib[cur];
        Inc(sp);
        cur := firstKid[cur + 1];
      end
      else
        cur := nextSib[cur];
    end;
    if sp = 0 then Break;
    Dec(sp);
    cur := stack[sp];
  until False;
  SetLength(FOrder, n);
  { #358: footer rows. Not in the order a physical sort or the footer band takes (every node
    open), which is of rows only. }
  if not FTreeOrderIgnoresCollapse and TreeFootersWanted then AddFooters;
end;

procedure TTyCustomStringGrid.SetTreeFilterMode(AValue: TTyGridTreeFilterMode);
begin
  if FTreeFilterMode = AValue then Exit;
  FTreeFilterMode := AValue;
  if TreeColumn < 0 then Exit;
  InvalidateOrder;
  UpdateScrollBars;
  Invalidate;
end;

function TTyCustomStringGrid.GetTreeLines: TTyGridTreeLines;
var
  s: string;
begin
  if OwnStyleToken(TyGridTreeLinesToken, s) then
    Result := TyGridTreeLinesOf(s)      { read as DrawTreeLines reads it }
  else
    Result := tlTheme;
end;

procedure TTyCustomStringGrid.SetTreeLines(AValue: TTyGridTreeLines);
begin
  { Set to the value it shows, nothing is rewritten: the Object Inspector, a copy and Assign
    all do that, and a word written by hand -- another case -- has to survive it (as
    TTyToolBar.Display). tlTheme's word is '': the declaration is taken out. }
  if GetTreeLines = AValue then Exit;
  StyleOverride := TyOverrideWith(StyleOverride, TyGridTreeLinesToken,
    TyGridTreeLinesWords[AValue]);
end;

function TTyCustomStringGrid.GetTreeExpander: TTyGridTreeExpander;
var
  s: string;
begin
  if OwnStyleToken(TyGridTreeExpanderToken, s) then
    Result := TyGridTreeExpanderOf(s)
  else
    Result := teTheme;
end;

procedure TTyCustomStringGrid.SetTreeExpander(AValue: TTyGridTreeExpander);
begin
  if GetTreeExpander = AValue then Exit;     { see SetTreeLines }
  StyleOverride := TyOverrideWith(StyleOverride, TyGridTreeExpanderToken,
    TyGridTreeExpanderWords[AValue]);
end;

function TTyCustomStringGrid.GetShowTreeButtons: Boolean;
begin
  Result := TreeButtonsShown;
end;

procedure TTyCustomStringGrid.SetShowTreeButtons(AValue: Boolean);
begin
  if GetShowTreeButtons = AValue then Exit;  { see SetTreeLines }
  SetTreeSwitchToken(TyGridTreeButtonsToken, AValue);
end;

function TTyCustomStringGrid.GetShowTreeRoot: Boolean;
begin
  Result := Trim(StyleToken(TyGridTreeRootToken, '1')) <> '0';
end;

procedure TTyCustomStringGrid.SetShowTreeRoot(AValue: Boolean);
begin
  if GetShowTreeRoot = AValue then Exit;     { see SetTreeLines }
  SetTreeSwitchToken(TyGridTreeRootToken, AValue);
end;

procedure TTyCustomStringGrid.SetTreeSwitchToken(const AName: string; AValue: Boolean);
var
  themed: string;
begin
  { What the theme gives without this grid's own declaration: when that is the value asked
    for, the declaration goes, and StyleOverride is what it was before the grid said
    anything. Otherwise 1 or 0 is written. }
  themed := Trim(ActiveController.Model.ResolveToken(AName));
  if (themed <> '0') = AValue then
    StyleOverride := TyOverrideWith(StyleOverride, AName, '')
  else if AValue then
    StyleOverride := TyOverrideWith(StyleOverride, AName, '1')
  else
    StyleOverride := TyOverrideWith(StyleOverride, AName, '0');
end;

procedure TTyCustomStringGrid.SetTreeKeyColumn(AValue: Integer);
begin
  if AValue < -1 then AValue := -1;
  if FTreeKeyColumn = AValue then Exit;
  FTreeKeyColumn := AValue;
  TreeKeysChanged;
end;

procedure TTyCustomStringGrid.SetTreeParentColumn(AValue: Integer);
begin
  if AValue < -1 then AValue := -1;
  if FTreeParentColumn = AValue then Exit;
  FTreeParentColumn := AValue;
  TreeKeysChanged;
end;

procedure TTyCustomStringGrid.TreeKeysChanged;
begin
  TreeStartOver;            { #352: a tree of other rows }
  if csLoading in ComponentState then
  begin
    DropTreeIndex;          { nothing is shown yet: read when it is }
    Exit;
  end;
  InvalidateOrder;          { the tree's order is a new one }
  UpdateScrollBars;
  Invalidate;
end;

function TTyCustomStringGrid.TreeFromKeys: Boolean;
begin
  Result := (FTreeKeyColumn >= 0) and (FTreeParentColumn >= 0);
end;

procedure TTyCustomStringGrid.TreeStartOver;
begin
  SetLength(FTreeSettled, 0);
  FTreeStartFor := 0;       { worked out again on the next question, whatever the index }
  SetLength(FTreeLeafAsked, 0);
end;

procedure TTyCustomStringGrid.SetTreeExpandedLevels(AValue: Integer);
var
  r: Integer;
begin
  if AValue < -1 then AValue := -1;
  if FTreeExpandedLevels = AValue then Exit;
  FTreeExpandedLevels := AValue;
  TreeStartOver;
  if (csLoading in ComponentState) or (TreeColumn < 0) then Exit;
  { -1 on a tree that is shown: every node expanded now, as every node starts so }
  if AValue < 0 then
    for r := 0 to High(FTreeCollapsedRows) do
      if FTreeCollapsedRows[r] then SetNodeCollapsedFlag(r, False, False);
  InvalidateOrder;
  UpdateScrollBars;
  Invalidate;
end;

function TTyCustomStringGrid.TreeFlag(ARow: Integer): Boolean;
begin
  Result := (ARow >= 0) and (ARow < Length(FTreeCollapsedRows)) and FTreeCollapsedRows[ARow];
end;

procedure TTyCustomStringGrid.SettleTreeRow(ARow: Integer);
var
  n, i: Integer;
begin
  if ARow < 0 then Exit;
  if ARow >= Length(FTreeSettled) then
  begin
    n := Length(FTreeSettled);
    SetLength(FTreeSettled, ARow + 1);
    for i := n to ARow do FTreeSettled[i] := False;
  end;
  FTreeSettled[ARow] := True;
end;

procedure TTyCustomStringGrid.ShiftTreeSettled(AFrom, ADelta: Integer);
var
  len, i: Integer;
begin
  len := Length(FTreeSettled);
  if ADelta > 0 then
  begin
    { a row an undo brings back keeps the state it is given; a new row starts as its level
      says }
    if AFrom >= len then
    begin
      if FUndoBusy then SettleTreeRow(AFrom);
      Exit;
    end;
    SetLength(FTreeSettled, len + 1);
    for i := len downto AFrom + 1 do FTreeSettled[i] := FTreeSettled[i - 1];
    FTreeSettled[AFrom] := FUndoBusy;
  end
  else if AFrom < len then
  begin
    for i := AFrom to len - 2 do FTreeSettled[i] := FTreeSettled[i + 1];
    SetLength(FTreeSettled, len - 1);
  end;
end;

function TTyCustomStringGrid.ApplyTreeStart: Boolean;
var
  r, n: Integer;
  want, lazy: Boolean;
begin
  Result := False;
  if (FTreeExpandedLevels < 0) or (TreeColumn < 0) or FTreeStarting
     or FTreeIdxBuilding then Exit;
  { #359: a grouped grid's tree column is a plain column -- no node starts any way until it
    is a tree again, and then the nodes start as the index is then. While a form is read the
    columns' grouping is not taken in yet (Loaded), so nothing starts either. }
  if (csLoading in ComponentState) or not TreeOrderApplies then Exit;
  EnsureTreeIndex;
  if FTreeStartFor = FTreeIdxGen + 1 then Exit;
  FTreeStarting := True;
  try
    n := RowCount;
    { review: a row with no rows under it has children only when OnGetHasChildren says so;
      it is asked about such a row when the grid asks about the row anyway (LeafStart) }
    lazy := Assigned(FOnGetHasChildren);
    if lazy then
    begin
      SetLength(FTreeLeafAsked, n);
      for r := 0 to n - 1 do FTreeLeafAsked[r] := False;
    end
    else
      SetLength(FTreeLeafAsked, 0);
    for r := 0 to n - 1 do
    begin
      if (r < Length(FTreeSettled)) and FTreeSettled[r] then Continue;
      { asked each build, so a row follows its level until somebody decides for it: a leaf
        that gets children, a row whose level is still being written }
      if NodeChildCount(r) > 0 then
      begin
        { review: rows under it (the next row of the tree's pre-order is deeper): it has
          children, the index says so -- OnGetHasChildren is not asked about every row }
        want := (NodeLevelOf(r) >= FTreeExpandedLevels)
          and not (TreeRootFlat and (NodeParent(r) < 0));
        if want <> TreeFlag(r) then
        begin
          SetNodeCollapsedFlag(r, want, False);
          Result := True;
        end;
      end
      else if not lazy and TreeFlag(r) then
        SetNodeCollapsedFlag(r, False, False);     { a leaf has no state; it hides nothing }
    end;
    FTreeStartFor := FTreeIdxGen + 1;
  finally
    FTreeStarting := False;
  end;
end;

function TTyCustomStringGrid.SyncTreeOrder: Boolean;
var
  i: Integer;
begin
  Result := False;
  if FBuildingOrder or not FOrderValid then Exit;
  { nothing to follow: no node starts any way, none is collapsed, and no footer row (#358)
    follows the tree's shape }
  if (FTreeExpandedLevels < 0) and (FTreeCollapsedCount = 0) and not TreeFootersWanted then
    Exit;
  { the common case: the order was built from the tree index as it is }
  if FTreeIdxValid and (FOrderTreeGen = FTreeIdxGen + 1)
     and ((FTreeExpandedLevels < 0) or (FTreeStartFor = FTreeIdxGen + 1)) then Exit;
  if FTreeStarting or FTreeIdxBuilding or not TreeOrderApplies then Exit;
  EnsureTreeIndex;
  Result := ApplyTreeStart;
  { a row that went under another node (its level written) is hidden or shown as that
    node is collapsed or not: the order follows a tree of other parents as well. #358: and the
    footer rows go after other rows }
  if not Result and ((FTreeCollapsedCount > 0) or TreeFootersWanted) then
    if Length(FOrderParents) <> Length(FTreeParents) then
      Result := True
    else
      for i := 0 to High(FTreeParents) do
        if FTreeParents[i] <> FOrderParents[i] then
        begin
          Result := True;
          Break;
        end;
  if Result then
  begin
    { rebuilt from the index as it is -- not read again, as InvalidateOrder would have it }
    FOrderValid := False;
    FRowTopsValid := False;
    InvalidateAggregates;
  end
  else
  begin
    { the order stands for this index too }
    FOrderTreeGen := FTreeIdxGen + 1;
    FOrderParents := Copy(FTreeParents, 0, Length(FTreeParents));
  end;
end;

procedure TTyCustomStringGrid.FollowTree;
begin
  if not SyncTreeOrder then Exit;
  EnsureOrder;
  UpdateScrollBars;       { other rows are shown: the range follows }
  Invalidate;
end;

procedure TTyCustomStringGrid.TreeStartNow;
begin
  if FTreeExpandedLevels < 0 then Exit;
  if FOrderValid and not FBuildingOrder then
    FollowTree         { the order follows a node that starts otherwise }
  else
    ApplyTreeStart;    { the order is built from them, now or on its next question }
end;

procedure TTyCustomStringGrid.LeafStart(ARow: Integer);
var
  want: Boolean;
begin
  if (ARow < 0) or (ARow >= Length(FTreeLeafAsked)) or FTreeLeafAsked[ARow] then Exit;
  { the marks belong to the index ApplyTreeStart last ran for, and to a tree in force }
  if FTreeStarting or not FTreeIdxValid or (FTreeStartFor <> FTreeIdxGen + 1)
     or not TreeOrderApplies then Exit;
  FTreeLeafAsked[ARow] := True;
  if (ARow < Length(FTreeSettled)) and FTreeSettled[ARow] then Exit;
  if NodeChildCount(ARow) > 0 then Exit;                 { ApplyTreeStart's }
  { the host last, and only where its answer decides }
  want := (NodeLevelOf(ARow) >= FTreeExpandedLevels)
    and not (TreeRootFlat and (NodeParent(ARow) < 0))
    and NodeHasChildren(ARow);
  if want <> TreeFlag(ARow) then SetNodeCollapsedFlag(ARow, want, False);
end;

{ ---- #357: node icons and check boxes ---------------------------------------- }

const
  { the tree view's check box: a 16 px slot, a 12 px box in it (TTyTreeView.NodeCaptionSlots,
    RenderTo), the box inset by 3 px for the mixed mark }
  TyGridTreeCheckSlot  = 16;
  TyGridTreeCheckBox   = 12;
  TyGridTreeMixedInset = 3;
  { what TTyTreeView reads for the gap between its check box or icon and its caption }
  TyGridTreeIconGap    = 2;

procedure TTyCustomStringGrid.SetTreeImages(AValue: TCustomImageList);
begin
  if FTreeImages = AValue then Exit;
  { a form file names a component for it, and the reader does not check its class }
  if not TyAcceptImageList(Self, TObject(AValue), 'TreeImages') then Exit;
  if FTreeImagesLink = nil then
  begin
    FTreeImagesLink := TChangeLink.Create;
    FTreeImagesLink.OnChange := @TreeImagesChanged;
  end;
  { the free notification stays on the old list: Images may be the same list and rely on it,
    and one more notification costs nothing }
  if FTreeImages <> nil then FTreeImages.UnRegisterChanges(FTreeImagesLink);
  FTreeImages := AValue;
  if FTreeImages <> nil then
  begin
    FTreeImages.RegisterChanges(FTreeImagesLink);
    { a list on another form, or with no owner, is freed without the owner's broadcast ever
      reaching the grid }
    FTreeImages.FreeNotification(Self);
  end;
  TreeImagesChanged(nil);
end;

procedure TTyCustomStringGrid.TreeImagesChanged(Sender: TObject);
begin
  { the icons, and with the list's items the slot and the text's place, may be others now }
  if (TreeColumn >= 0) and not (csDestroying in ComponentState) then Invalidate;
end;

procedure TTyCustomStringGrid.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent <> nil) and (AComponent = FTreeImages) then
  begin
    { off its change list first: a list taken off its owner lives on, and would call a freed
      link after the grid is gone }
    if FTreeImagesLink <> nil then FTreeImages.UnRegisterChanges(FTreeImagesLink);
    FTreeImages := nil;
    TreeImagesChanged(nil);
  end;
end;

procedure TTyCustomStringGrid.SetOnGetNodeImage(AValue: TTyGridNodeImageEvent);
begin
  FOnGetNodeImage := AValue;
  if (TreeColumn >= 0) and (FTreeImages <> nil) then Invalidate;
end;

procedure TTyCustomStringGrid.SetTreeCheckBoxes(AValue: Boolean);
begin
  if FTreeCheckBoxes = AValue then Exit;
  FTreeCheckBoxes := AValue;
  if TreeColumn >= 0 then Invalidate;    { the slot moves the text }
end;

function TTyCustomStringGrid.TreeIconsShown: Boolean;
begin
  Result := (FTreeImages <> nil) and (FTreeImages.Width > 0) and (TyImageCount(FTreeImages) > 0);
end;


function TTyCustomStringGrid.TreeAdornWidth(ARow: Integer): Integer;
begin
  { asked by TreeContentLeft only for a tree in force: #359, a grouped grid's tree column is a
    plain column, with no check box and no icon }
  Result := 0;
  if FTreeCheckBoxes then Inc(Result, ScaleI(TyGridTreeCheckSlot));
  if TreeIconsShown then Inc(Result, ScaleI(FTreeImages.Width));
  { the tree view's gap between them and the caption (--treeview-icon-gap): the tree column
    looks like a tree view (#350) }
  if Result > 0 then Inc(Result, ScaleI(StyleMetric('--treeview-icon-gap', TyGridTreeIconGap)));
end;

{ The slot AOffset px past the end of row ARow's mark slot, AWidth wide, as tall (at most the
  row's height) and centred in the row, in screen coordinates. Laid out in the whole cell, as
  its text is (from its content rectangle and the cell's padding), and reflected once. }
function TreeSlotRectOf(AGrid: TTyCustomStringGrid; ARow, AOffset, AWidth: Integer): TRect;
var
  cell, cellR: TRect;
  h, x: Integer;
begin
  Result := Rect(0, 0, 0, 0);
  cell := TyGridCellContentRect(AGrid.CellRect(AGrid.TreeColumn, ARow), AGrid.GridMetrics);
  if IsRectEmpty(cell) then Exit;
  cellR := AGrid.ToReadingRect(cell);
  x := cellR.Left + AGrid.ScaleI(AGrid.GridPart('TyGridCell', []).Padding.Left)
    + AGrid.TreeMarkEnd(ARow) + AOffset;
  h := AWidth;
  if h > cell.Bottom - cell.Top then h := cell.Bottom - cell.Top;
  Result := Rect(x, cell.Top + ((cell.Bottom - cell.Top) - h) div 2, x + AWidth,
    cell.Top + ((cell.Bottom - cell.Top) - h) div 2 + h);
  if Result.Right > cellR.Right then Result.Right := cellR.Right;
  if Result.Right <= Result.Left then Exit(Rect(0, 0, 0, 0));
  Result := AGrid.ToScreenRect(Result);
end;

function TTyCustomStringGrid.TreeCheckRect(ARow: Integer): TRect;
begin
  Result := Rect(0, 0, 0, 0);
  if not FTreeCheckBoxes or not TreeInForce or (ARow < 0) or (ARow >= RowCount) then Exit;
  { what is drawn of it, and so what can be clicked: the part of the cell in view (#287) }
  if not IntersectRect(Result, TreeSlotRectOf(Self, ARow, 0, ScaleI(TyGridTreeCheckSlot)),
    CellVisibleRect(TreeColumn, ARow)) then
    Result := Rect(0, 0, 0, 0);
end;

function TTyCustomStringGrid.NodeImageIndex(ARow: Integer): Integer;
var
  nm: string;
  n: Integer;
begin
  Result := -1;
  if (FTreeImages = nil) or (TreeColumn < 0) or (ARow < 0) or (ARow >= RowCount) then Exit;
  if not Assigned(FOnGetNodeImage) then Exit;
  nm := '';
  FOnGetNodeImage(Self, ARow, Result, nm);
  if FTreeImages = nil then Exit(-1);       { the host let go of the list in there }
  { the name is the durable key, the index its fallback (TTyImageRef's rule) }
  if nm <> '' then
  begin
    n := TyImageIndexOfName(FTreeImages, nm);
    if n >= 0 then Result := n;
  end;
  if (Result < 0) or (Result >= TyImageCount(FTreeImages)) then Result := -1;
end;

procedure TTyCustomStringGrid.DrawTreeAdornments(P: TTyPainter; ARow, ADisplayPos: Integer;
  AInk: TTyColor; const AFrame: TTyStyleSet);
var
  vis, oldClip, clipR, slot, box: TRect;
  x, sz, idx, h: Integer;
  state: TCheckBoxState;
  states: TTyStateSet;
  cb, tv, node: TTyStyleSet;
  ink: TTyColor;
begin
  if not (FTreeCheckBoxes or TreeIconsShown) then Exit;
  vis := CellVisibleRect(TreeColumn, ARow);
  if IsRectEmpty(vis) then Exit;
  { laid out in the whole cell, drawn where the cell is in view and this paint paints }
  oldClip := P.Bitmap.ClipRect;
  if not IntersectRect(clipR, oldClip, P.Dev(vis)) then Exit;
  P.Bitmap.ClipRect := clipR;
  try
    x := 0;
    if FTreeCheckBoxes then
    begin
      slot := TreeSlotRectOf(Self, ARow, 0, ScaleI(TyGridTreeCheckSlot));
      x := ScaleI(TyGridTreeCheckSlot);
      if not IsRectEmpty(slot) then
      begin
        { TTyTreeView's box, drawn as it draws it (RenderTo, the check slot): its key and
          states -- checked is :active, a box on the selection's fill :selected -- its size,
          and where a skin leaves a part out, the tree view's own colours (#350: the tree
          column looks like the tree view in every skin) }
        state := GetNodeCheckState(ARow);
        if state = cbChecked then
          states := [tysActive]
        else if IsCellSelected(TreeColumn, ARow) and not CursorStandsOut(TreeColumn, ARow) then
          states := [tysSelected]
        else
          states := [];
        cb := GridPart('TyTreeCheckBox', TyStatesUnlessDisabled(Self, states));
        tv := ActiveController.Model.ResolveStyle('TyTreeView', '', TyStatesUnlessDisabled(Self, []));
        node := ActiveController.Model.ResolveStyle('TyTreeNode', '', TyStatesUnlessDisabled(Self, []));
        h := ScaleI(TyGridTreeCheckBox);
        if h > (slot.Bottom - slot.Top) - ScaleI(2) then h := (slot.Bottom - slot.Top) - ScaleI(2);
        if h < 4 then h := 4;
        box.Left := slot.Left + ((slot.Right - slot.Left) - h) div 2;
        box.Top := slot.Top + ((slot.Bottom - slot.Top) - h) div 2;
        box.Right := box.Left + h;
        box.Bottom := box.Top + h;
        if tpBackground in cb.Present then
          P.FillBackground(box, cb.Background, cb.BorderRadius, True)
        else
          P.FillBackground(box, tv.Background, 2, True);
        if tpBorderColor in cb.Present then
          P.StrokeBorder(box, cb.BorderRadius, cb.BorderWidth, cb.BorderColor)
        else
          P.StrokeBorder(box, 2, 1, tv.BorderColor);
        if state = cbChecked then
        begin
          if tpTextColor in cb.Present then ink := cb.TextColor else ink := node.TextColor;
          P.DrawGlyph(box, tgCheck, ink, 2);
        end
        else if state = cbGrayed then
        begin
          if tpTextColor in cb.Present then ink := cb.TextColor else ink := tv.TextColor;
          P.Bitmap.FillRect(P.Dev(Rect(
            box.Left + ScaleI(TyGridTreeMixedInset), box.Top + ScaleI(TyGridTreeMixedInset),
            box.Right - ScaleI(TyGridTreeMixedInset), box.Bottom - ScaleI(TyGridTreeMixedInset))),
            TyColorToBGRA(ink));
        end;
      end;
    end;
    if TreeIconsShown then
    begin
      idx := NodeImageIndex(ARow);
      if (idx >= 0) and (FTreeImages <> nil) then
      begin
        sz := ScaleI(FTreeImages.Width);
        slot := TreeSlotRectOf(Self, ARow, x, sz);
        if not IsRectEmpty(slot) then
        begin
          { the list's size at this PPI, no taller than the row; in the cell text's ink, so a
            glyph of the list follows the theme and the selection as the text does }
          h := sz;
          if h > (slot.Bottom - slot.Top) then h := slot.Bottom - slot.Top;
          if h > 0 then
            TyBlitImageScaled(P, FTreeImages, idx,
              slot.Left + ((slot.Right - slot.Left) - h) div 2,
              slot.Top + ((slot.Bottom - slot.Top) - h) div 2, h, False, AInk);
        end;
      end;
    end;
  finally
    P.Bitmap.ClipRect := oldClip;
  end;
end;

function TTyCustomStringGrid.TreeCheckByte(ARow: Integer): Byte;
begin
  if (ARow >= 0) and (ARow < Length(FTreeChecks)) then
    Result := FTreeChecks[ARow]
  else
    Result := TyNodeCheckNew;
end;

procedure TTyCustomStringGrid.SetTreeCheckByte(ARow: Integer; AValue: Byte);
var
  n, i: Integer;
begin
  if ARow < 0 then Exit;
  if TreeCheckByte(ARow) = AValue then Exit;
  if ARow >= Length(FTreeChecks) then
  begin
    n := Length(FTreeChecks);
    SetLength(FTreeChecks, ARow + 1);
    for i := n to ARow do FTreeChecks[i] := TyNodeCheckNew;
  end;
  FTreeChecks[ARow] := AValue;
end;

function TTyCustomStringGrid.TreeChecksEntry(AKind: TTyGridUndoKind;
  AFrom: Integer): TTyGridUndoEntry;
var
  i, n: Integer;
begin
  Result := Default(TTyGridUndoEntry);
  Result.Kind := AKind;
  if AFrom < 0 then AFrom := 0;
  n := 0;
  for i := AFrom to High(FTreeChecks) do
    if FTreeChecks[i] <> TyNodeCheckNew then Inc(n);
  SetLength(Result.Rows, n);
  n := 0;
  for i := AFrom to High(FTreeChecks) do
    if FTreeChecks[i] <> TyNodeCheckNew then
    begin
      Result.Rows[n] := i shl 2 or FTreeChecks[i];
      Inc(n);
    end;
end;

procedure TTyCustomStringGrid.RecordTreeChecks(AKind: TTyGridUndoKind; AFrom: Integer);
var
  e: TTyGridUndoEntry;
begin
  if FUndoBusy or (FUndoLimit = 0) then Exit;
  e := TreeChecksEntry(AKind, AFrom);
  if Length(e.Rows) > 0 then RecordUndo(e);
end;

function TTyCustomStringGrid.ShiftTreeChecks(AFrom, ADelta: Integer; AValue: Byte): Byte;
var
  len, i: Integer;
begin
  Result := TyNodeCheckNew;
  if AFrom < 0 then Exit;
  len := Length(FTreeChecks);
  if ADelta > 0 then
  begin
    if AFrom >= len then
    begin
      { nothing at or after AFrom: nothing moves; a state for the new row is written }
      SetTreeCheckByte(AFrom, AValue);
      Exit;
    end;
    SetLength(FTreeChecks, len + 1);
    for i := len downto AFrom + 1 do FTreeChecks[i] := FTreeChecks[i - 1];
    FTreeChecks[AFrom] := AValue;
  end
  else
  begin
    if AFrom >= len then Exit;
    Result := FTreeChecks[AFrom];
    for i := AFrom to len - 2 do FTreeChecks[i] := FTreeChecks[i + 1];
    SetLength(FTreeChecks, len - 1);
  end;
end;

procedure TTyCustomStringGrid.SyncTreeChecks;
var
  n, i, r, p: Integer;
  { per row, what its children hold: 1 one is checked, 2 one is not (a mixed one is both);
    in the first pass only the children decided for count }
  kids: array of Byte;

  function Verdict(AKids: Byte): Byte;
  begin
    case AKids of
      1: Result := TyNodeCheckChecked;
      2: Result := TyNodeCheckUnchecked;
    else
      Result := TyNodeCheckMixed;
    end;
  end;

  procedure Tell(AParent: Integer; AValue: Byte);
  begin
    if AParent < 0 then Exit;
    case AValue of
      TyNodeCheckChecked:   kids[AParent] := kids[AParent] or 1;
      TyNodeCheckUnchecked: kids[AParent] := kids[AParent] or 2;
      TyNodeCheckMixed:     kids[AParent] := kids[AParent] or 3;
    end;
  end;

begin
  if (TreeColumn < 0) or FTreeChecksSyncing or FTreeIdxBuilding then Exit;
  EnsureTreeIndex;
  if (FTreeChecksFor = FTreeIdxGen + 1) and not FTreeChecksStale then Exit;
  FTreeChecksSyncing := True;
  try
    n := RowCount;
    if Length(FTreeChecks) < n then
    begin
      i := Length(FTreeChecks);
      SetLength(FTreeChecks, n);
      for r := i to n - 1 do FTreeChecks[r] := TyNodeCheckNew;
    end;
    SetLength(kids, n);
    { 1. up the tree, the children decided for so far: a node's state as its children said it
      before the rows nobody decided for came (a row added under a node that has since become
      mixed is not checked because the node once was) }
    for i := 0 to n - 1 do kids[i] := 0;
    for i := n - 1 downto 0 do
    begin
      r := TreePreRow(i);
      if (kids[r] <> 0) and (NodeChildCount(r) > 0) then FTreeChecks[r] := Verdict(kids[r]);
      if FTreeChecks[r] <> TyNodeCheckNew then Tell(NodeParent(r), FTreeChecks[r]);
    end;
    { 2. down the tree: a row nobody decided for takes a checked parent's state (a node
      checked before its children were loaded keeps them checked), else unchecked }
    for i := 0 to n - 1 do
    begin
      r := TreePreRow(i);
      if FTreeChecks[r] <> TyNodeCheckNew then Continue;
      p := NodeParent(r);
      if (p >= 0) and (FTreeChecks[p] = TyNodeCheckChecked) then
        FTreeChecks[r] := TyNodeCheckChecked
      else
        FTreeChecks[r] := TyNodeCheckUnchecked;
    end;
    { 3. up again, every child counted: a node with rows under it holds what they say }
    for i := 0 to n - 1 do kids[i] := 0;
    for i := n - 1 downto 0 do
    begin
      r := TreePreRow(i);
      if NodeChildCount(r) > 0 then FTreeChecks[r] := Verdict(kids[r]);
      Tell(NodeParent(r), FTreeChecks[r]);
    end;
    FTreeChecksFor := FTreeIdxGen + 1;
    FTreeChecksStale := False;
  finally
    FTreeChecksSyncing := False;
  end;
end;

procedure TTyCustomStringGrid.PrepareTreeChecks;
begin
  if TreeColumn < 0 then Exit;
  EnsureTreeIndex;
  if FTreeChecksFor <> FTreeIdxGen + 1 then SyncTreeChecks;
end;

procedure TTyCustomStringGrid.PutNodeCheck(ARow: Integer; AValue: Byte);
var
  i, lvl, n: Integer;
begin
  if (ARow < 0) or (ARow >= RowCount) then Exit;
  if TreeColumn < 0 then
  begin
    SetTreeCheckByte(ARow, AValue);      { no tree: every row is a node of its own }
    Invalidate;
    Exit;
  end;
  { the rows nobody decided for take their parents' states before this write changes them }
  PrepareTreeChecks;
  if NodeChildCount(ARow) > 0 then
  begin
    { a node with rows under it holds what they say: mixed is theirs to make }
    if AValue = TyNodeCheckMixed then Exit;
    { checked or cleared, its whole subtree with it: the rows after it in the tree's pre-order
      while they are deeper }
    n := RowCount;
    lvl := NodeLevelOf(ARow);
    i := TreePrePos(ARow) + 1;
    while (i < n) and (NodeLevelOf(TreePreRow(i)) > lvl) do
    begin
      SetTreeCheckByte(TreePreRow(i), AValue);
      Inc(i);
    end;
  end;
  SetTreeCheckByte(ARow, AValue);
  { the parents follow at the next question about a state (SyncTreeChecks, once for any number
    of writes): a loop that writes every row costs one pass, not one per row }
  FTreeChecksStale := True;
  Invalidate;
end;

function TTyCustomStringGrid.GetNodeCheckState(ARow: Integer): TCheckBoxState;
var
  v: Byte;
begin
  Result := cbUnchecked;
  if (ARow < 0) or (ARow >= RowCount) then Exit;
  SyncTreeChecks;
  v := TreeCheckByte(ARow);
  if v = TyNodeCheckChecked then Result := cbChecked
  else if v = TyNodeCheckMixed then Result := cbGrayed;
end;

procedure TTyCustomStringGrid.SetNodeCheckState(ARow: Integer; AValue: TCheckBoxState);
begin
  case AValue of
    cbChecked: PutNodeCheck(ARow, TyNodeCheckChecked);
    cbGrayed:  PutNodeCheck(ARow, TyNodeCheckMixed);
  else
    PutNodeCheck(ARow, TyNodeCheckUnchecked);
  end;
end;

function TTyCustomStringGrid.GetNodeChecked(ARow: Integer): Boolean;
begin
  Result := GetNodeCheckState(ARow) = cbChecked;
end;

procedure TTyCustomStringGrid.SetNodeChecked(ARow: Integer; AValue: Boolean);
begin
  if AValue then PutNodeCheck(ARow, TyNodeCheckChecked)
  else PutNodeCheck(ARow, TyNodeCheckUnchecked);
end;

procedure TTyCustomStringGrid.UserToggleNodeCheck(ARow: Integer);
var
  allow: Boolean;
begin
  if not FTreeCheckBoxes or not TreeInForce or (ARow < 0) or (ARow >= RowCount) then Exit;
  { TTyTreeView's ToggleCheck: asked first, told once after, for the node toggled }
  allow := True;
  if Assigned(FOnNodeChecking) then FOnNodeChecking(Self, ARow, allow);
  if not allow or (ARow >= RowCount) then Exit;
  if GetNodeCheckState(ARow) = cbChecked then
    PutNodeCheck(ARow, TyNodeCheckUnchecked)
  else
    PutNodeCheck(ARow, TyNodeCheckChecked);       { a mixed node is checked, as the tree view's }
  if Assigned(FOnNodeChecked) then FOnNodeChecked(Self, ARow);
end;

{ ---- #358: the parents' subtotals --------------------------------------------- }

procedure TTyCustomStringGrid.SetTreeSubtotals(AValue: TTyGridTreeSubtotals);
var
  footers: Boolean;
begin
  if FTreeSubtotals = AValue then Exit;
  { footer rows come or go; #368: or a sort compares parents by their subtotals, or stops }
  footers := (FTreeSubtotals in [gtsFooter, gtsOnParent]) or (AValue in [gtsFooter, gtsOnParent]);
  FTreeSubtotals := AValue;
  if TreeColumn < 0 then Exit;
  if footers then
  begin
    InvalidateOrder;
    UpdateScrollBars;
  end;
  Invalidate;
end;

function TTyCustomStringGrid.TreeFootersWanted: Boolean;
begin
  { #274's rule: no footer rows when no column has an aggregate anybody computes. (Asked
    where a tree's own order is built or followed: a grouped grid's is not.) }
  Result := (FTreeSubtotals = gtsFooter) and HasAnyAggregate;
end;

function TTyCustomStringGrid.ShowsSubtotalOnParent(ACol, ARow: Integer): Boolean;
var
  kind: TTyGridAggregate;
begin
  { the cheap questions first: this is asked of every cell painted }
  Result := (FTreeSubtotals = gtsOnParent) and (ACol <> TreeColumn) and TreeInForce
    and (ARow >= 0) and (ARow < RowCount) and (NodeChildCount(ARow) > 0);
  if not Result then Exit;
  kind := ColumnAggregate(ACol);
  Result := (kind <> gagNone) and ((kind <> gagCustom) or Assigned(FOnAggregate))
    { #358 review: and the aggregate is of something -- a parent whose descendants are all
      filtered out or hidden draws its own value, as it gets no footer row then }
    and NodeHasSubtotal(ARow);
end;

{ The rows the footer band counts, as marks: a subtotal counts those of a node's descendants. }
procedure TyGridMarkCounted(AGrid: TTyCustomStringGrid; var AMarks: array of Boolean;
  const ARows: TTyIntArray);
var
  i: Integer;
begin
  for i := 0 to High(AMarks) do AMarks[i] := False;
  for i := 0 to High(ARows) do
    if (ARows[i] >= 0) and (ARows[i] <= High(AMarks)) then AMarks[ARows[i]] := True;
end;

procedure TTyCustomStringGrid.EnsureTreeCounted;
var
  i, n, r, p: Integer;
begin
  n := RowCount;
  if (FTreeAggFor = FGroupAggGen + 1) and (Length(FTreeCounted) = n)
     and (Length(FTreeCountedBelow) = n) then Exit;
  { the band's rows: those the filter lets through, as the tree shows them with every node
    open (#288) -- a node's subtotal adds up to what the band adds up }
  SetLength(FTreeCounted, n);
  TyGridMarkCounted(Self, FTreeCounted, FooterBandRows);
  { up the tree's pre-order: each node's count is its children's, theirs included }
  SetLength(FTreeCountedBelow, n);
  for i := 0 to n - 1 do FTreeCountedBelow[i] := 0;
  for i := n - 1 downto 0 do
  begin
    r := TreePreRow(i);
    p := NodeParent(r);
    if (p >= 0) and (p < n) then
      Inc(FTreeCountedBelow[p], FTreeCountedBelow[r] + Ord(FTreeCounted[r]));
  end;
  SetLength(FTreeAggValid, 0);           { the subtotals counted other rows }
  SetLength(FTreeAggCache, 0);
  FTreeAggFor := FGroupAggGen + 1;
end;

function TTyCustomStringGrid.NodeHasSubtotal(ARow: Integer): Boolean;
begin
  Result := False;
  if (TreeColumn < 0) or (ARow < 0) or (ARow >= RowCount) then Exit;
  EnsureTreeIndex;
  EnsureTreeCounted;
  Result := (ARow < Length(FTreeCountedBelow)) and (FTreeCountedBelow[ARow] > 0);
end;

function TTyCustomStringGrid.NodeSubtotalRows(ARow: Integer): TTyIntArray;
var
  i, n, cnt, lvl, r: Integer;
begin
  SetLength(Result, 0);
  if (TreeColumn < 0) or (ARow < 0) or (ARow >= RowCount) then Exit;
  n := RowCount;
  EnsureTreeCounted;
  { the node's descendants: the rows after it in the tree's pre-order while they are deeper }
  lvl := NodeLevelOf(ARow);
  SetLength(Result, 16);
  cnt := 0;
  i := TreePrePos(ARow) + 1;
  while i < n do
  begin
    r := TreePreRow(i);
    if NodeLevelOf(r) <= lvl then Break;
    if (r <= High(FTreeCounted)) and FTreeCounted[r] then
    begin
      if cnt >= Length(Result) then SetLength(Result, 2 * cnt);
      Result[cnt] := r;
      Inc(cnt);
    end;
    Inc(i);
  end;
  SetLength(Result, cnt);
end;

function TTyCustomStringGrid.SubtotalOfRows(ARow, ACol: Integer; AKind: TTyGridAggregate;
  const ARows: TTyIntArray; out AText: string): Double;
var
  i, n: Integer;
  acc: Double;
  started: Boolean;
begin
  Result := 0;
  AText := '';
  case AKind of
    gagCount:         Result := Length(ARows);
    gagCountDistinct: Result := CountCellsOf(ACol, ARows, True);
    gagCountFilled:   Result := CountCellsOf(ACol, ARows, False);
    { #358: the node's own row as the group index -- a tree's subtotals are only there while
      the grid is not grouped, so there is no group it could be taken for }
    gagCustom:        CustomAggregate(ACol, ARow, ARows, Result, AText);
  else
    acc := 0;
    n := 0;
    started := False;
    for i := 0 to High(ARows) do
      AccumulateCell(ACol, ARows[i], AKind, acc, n, started);
    if n > 0 then
      if AKind = gagAvg then Result := acc / n else Result := acc;
  end;
end;

function TTyCustomStringGrid.SubtotalsSortTree: Boolean;
begin
  Result := (FTreeSubtotals = gtsOnParent) and (TreeColumn >= 0);
end;

{ #368. Each sort key whose column shows a subtotal on a parent row (gtsOnParent, an aggregate
  somebody computes, not the tree column) gets, for every parent with rows counted under it, the
  text it is compared by: the subtotal's value where the column sorts as numbers (gagCustom:
  OnAggregate's AValue), else the text drawn (the host's, or the aggregate's with its prefix or
  AggregateFormat, then OnGetGroupFooterText's last word). A parent with none counted shows its
  own value and is compared by it. The rows counted are those the order shows with every node
  open -- the band's rows -- worked out by the caller while it builds the order. }
procedure TTyCustomStringGrid.PrepareSubtotalSort(const AKeys: TTyGridSortKeys;
  const ACounted: array of Boolean);
var
  k, kc, p, i, r, n, lvl, cnt: Integer;
  agg: TTyGridAggregate;
  kind: TTyGridSortKind;
  under: TTyIntArray;
  v: Double;
  txt: string;
begin
  SetLength(FSubSortTexts, 0);
  SetLength(FSubSortSet, 0);
  if not SubtotalsSortTree or (Length(AKeys) = 0) then Exit;
  n := RowCount;
  SetLength(FSubSortTexts, Length(AKeys));
  SetLength(FSubSortSet, Length(AKeys));
  SetLength(under, n);
  for k := 0 to High(AKeys) do
  begin
    kc := AKeys[k].Col;
    if (kc < 0) or (kc = TreeColumn) or (kc >= Header.Columns.Count) then Continue;
    agg := ColumnAggregate(kc);
    if (agg = gagNone) or ((agg = gagCustom) and not Assigned(FOnAggregate)) then Continue;
    kind := SortKindOf(kc);
    SetLength(FSubSortTexts[k], n);
    SetLength(FSubSortSet[k], n);
    for p := 0 to n - 1 do
    begin
      FSubSortSet[k][p] := False;
      if NodeChildCount(p) = 0 then Continue;
      { its descendants the band counts, in the tree's pre-order, as NodeSubtotalRows takes them }
      lvl := NodeLevelOf(p);
      cnt := 0;
      i := TreePrePos(p) + 1;
      while i < n do
      begin
        r := TreePreRow(i);
        if NodeLevelOf(r) <= lvl then Break;
        if (r <= High(ACounted)) and ACounted[r] then
        begin
          under[cnt] := r;
          Inc(cnt);
        end;
        Inc(i);
      end;
      if cnt = 0 then Continue;
      v := SubtotalOfRows(p, kc, agg, Copy(under, 0, cnt), txt);
      if kind = gskNumber then
      begin
        if IsNan(v) then txt := '' else txt := FloatToStr(v);
      end
      else
      begin
        if txt = '' then txt := AggregateText(kc, agg, v);
        if Assigned(FOnGetGroupFooterText) then FOnGetGroupFooterText(Self, kc, p, txt);
      end;
      FSubSortTexts[k][p] := txt;
      FSubSortSet[k][p] := True;
    end;
  end;
end;

function TTyCustomStringGrid.NodeSubtotal(ARow, ACol: Integer; out AText: string): Double;
var
  kind: TTyGridAggregate;
  kidRows: TTyIntArray;
  i, nCols, slot: Integer;
  cacheable: Boolean;
  gen: Cardinal;
begin
  Result := 0;
  AText := '';
  nCols := Header.Columns.Count;
  if (TreeColumn < 0) or (ARow < 0) or (ARow >= RowCount) or (ACol < 0) or (ACol >= nCols) then
    Exit;
  kind := ColumnAggregate(ACol);
  if kind = gagNone then Exit;
  EnsureTreeIndex;
  kidRows := NodeSubtotalRows(ARow);         { brings the band's kidRows up to date first }
  { kept until the data, the filter, the order or the tree changes -- #272's rules: not on a grid
    fed by OnGetCellText, never for gagCustom (the host answers as it likes) }
  slot := -1;
  cacheable := not Assigned(FOnGetCellText) and (kind <> gagCustom);
  if cacheable then
  begin
    { per column, one value per row -- only the columns asked about take room }
    if Length(FTreeAggValid) <> nCols then
    begin
      SetLength(FTreeAggValid, 0);
      SetLength(FTreeAggCache, 0);
      SetLength(FTreeAggValid, nCols);
      SetLength(FTreeAggCache, nCols);
    end;
    if Length(FTreeAggValid[ACol]) <> RowCount then
    begin
      SetLength(FTreeAggValid[ACol], RowCount);
      SetLength(FTreeAggCache[ACol], RowCount);
      for i := 0 to RowCount - 1 do FTreeAggValid[ACol][i] := False;
    end;
    slot := ARow;
    if FTreeAggValid[ACol][slot] then Exit(FTreeAggCache[ACol][slot]);
  end;
  gen := FGroupAggGen;
  Result := SubtotalOfRows(ARow, ACol, kind, kidRows, AText);
  { a host asked in between that changed the grid dropped the cache: this answers the question,
    it is not kept }
  if (slot >= 0) and (gen = FGroupAggGen) and (ACol <= High(FTreeAggValid))
     and (slot <= High(FTreeAggValid[ACol])) then
  begin
    FTreeAggCache[ACol][slot] := Result;
    FTreeAggValid[ACol][slot] := True;
  end;
end;

function TTyCustomStringGrid.NodeSubtotalValue(ARow, ACol: Integer): Double;
var
  txt: string;
begin
  Result := 0;
  if not NodeHasSubtotal(ARow) then Exit;    { no rows under it, or none counted }
  Result := NodeSubtotal(ARow, ACol, txt);
end;

function TTyCustomStringGrid.NodeSubtotalText(ARow, ACol: Integer): string;
var
  kind: TTyGridAggregate;
  v: Double;
  txt: string;
begin
  Result := '';
  { no rows under it, or none the band counts (all filtered out or hidden): nothing to aggregate }
  if not NodeHasSubtotal(ARow) then Exit;
  kind := ColumnAggregate(ACol);
  if (kind = gagCustom) and not Assigned(FOnAggregate) then kind := gagNone;
  if kind <> gagNone then
  begin
    v := NodeSubtotal(ARow, ACol, txt);
    if txt <> '' then Result := txt else Result := AggregateText(ACol, kind, v);
  end;
  { the last word a group's subtotal has (#275), with the node's row as the group index }
  if Assigned(FOnGetGroupFooterText) then FOnGetGroupFooterText(Self, ACol, ARow, Result);
end;

procedure TTyCustomStringGrid.RenderTreeFooter(P: TTyPainter; APos, ANode: Integer;
  const M: TTyGridMetrics; const AFrame: TTyStyleSet);
var
  r, band, colR, sub: TRect;
  fS: TTyStyleSet;
  ink: TTyColor;
  w, l, i: Integer;
  txt: string;
begin
  r := TyGridRowRect(APos, M);
  { #358 review: a row among the fixed rows ends above the frozen band's bottom too -- not
    left out for it; DrawInRowBand cuts each row to its band }
  if r.Top >= M.ClientH then Exit;
  if (ANode < 0) or (ANode >= RowCount) then Exit;
  { a group footer row's look and key (#274, #349) }
  fS := GridPart('TyGridGroupFooter', CurrentStates);
  if tpTextColor in fS.Present then ink := fS.TextColor else ink := AFrame.TextColor;
  if tpBackground in fS.Present then
    P.FillBackground(r, fS.Background, 0);
  { the rule starts where the node's mark slot ends in the tree column, under what its row
    shows after the mark -- as a group footer's starts under its heading -- and runs to the
    row's end: the lines through the row (below) pass before it. Reading space, reflected once. }
  l := ColumnLeftPx(TreeColumn);
  w := ColumnWidthPx(TreeColumn);
  colR := ToReadingRect(Rect(l, 0, l + w, 0));
  band := ToReadingRect(r);
  band.Left := colR.Left + TreeMarkEnd(ANode);
  band := ToScreenRect(band);
  if band.Right > band.Left then
  begin
    w := ScaleI(StyleMetric('--grid-group-footer-rule-width', 1));
    if w > 0 then
      PutRule(P, Rect(band.Left, band.Top, band.Right, band.Top + w), True,
        TyColorToBGRA(StyleColor('--grid-group-footer-rule-color', AFrame.BorderColor)), 0, 0, 0);
  end;
  { the tree's lines through it: the node's ancestors' verticals, as through the node's own row
    (the node's own children's line ends at its last child) }
  l := ColumnLeftPx(TreeColumn);
  w := ColumnWidthPx(TreeColumn);
  colR := Rect(l, r.Top, l + w, r.Bottom);
  if ClipColToBody(M, TreeColumn, l, w) then
    DrawTreeLinesIn(P, ANode, APos, colR, Rect(l, r.Top, l + w, r.Bottom), False, AFrame);
  { the subtotals under their columns, as a group footer's (DrawGroupSubtotals) }
  for i := 0 to Header.Columns.Count - 1 do
  begin
    if not ColumnShown(i) then Continue;
    txt := NodeSubtotalText(ANode, i);
    if txt = '' then Continue;
    l := ColumnLeftPx(i);
    w := ColumnWidthPx(i);
    if not ClipColToBody(M, i, l, w) then Continue;
    if (l >= M.ClientW) or (l + w <= 0) then Continue;
    sub := Rect(l + ScaleI(4), r.Top, l + w - ScaleI(4), r.Bottom);
    if sub.Right > sub.Left then
      P.DrawText(sub, txt, fS.FontName, ResolveFontSize(fS), fS.FontWeight,
        ink, taRightJustify, tlCenter, True);
  end;
end;

function TTyCustomStringGrid.TreeKeyText(ARow: Integer; AParent: Boolean): string;
begin
  { the cell's text, as a filter and a sort read it (OnGetCellText first) }
  if AParent then
    Result := GetCellText(FTreeParentColumn, ARow)
  else
    Result := GetCellText(FTreeKeyColumn, ARow);
end;

procedure TTyCustomStringGrid.EnsureOrder;
begin
  { asked from inside the build (#353's subtotals, a host event): the order is the one being
    built, half done -- nothing is rebuilt, and the cursor is not handed on from it (Row has
    no position yet); the build's own caller does that once it is done }
  if FBuildingOrder then Exit;
  GroupColsNow;     { #343 }
  if not (FOrderValid and (Length(FRank) = RowCount)) then
  begin
    RebuildOrder;
    if FGroupFocused then KeepGroupFocusValid;    { #346 }
  end;
  { #346: a move KeepGroupFocusValid made (here, or in a paint since) is told now -- or, inside
    a paint, once it is over }
  if FReportPending then ReportGroupFocus;
end;

function TTyCustomStringGrid.DisplayToData(APos: Integer): Integer;
begin
  EnsureOrder;
  if (APos >= 0) and (APos < Length(FOrder)) then
    Result := FOrder[APos]
  else
    Result := -1;
end;

function TTyCustomStringGrid.DataToDisplay(ARow: Integer): Integer;
begin
  EnsureOrder;
  if (ARow >= 0) and (ARow < Length(FRank)) then
    Result := FRank[ARow]      { 被过滤掉的行是 -1 }
  else
    Result := -1;
end;

function TTyCustomStringGrid.DisplayRowCount: Integer;
begin
  EnsureOrder;
  Result := Length(FOrder);
end;

procedure TTyCustomStringGrid.SetColumnFilterEx(ACol: Integer; AOp: TTyGridFilterOp;
  const AText: string);
begin
  SetColumnFilter(ACol, TyGridEncodeFilter(AOp, AText));
end;

function TTyCustomStringGrid.ColumnFilterOp(ACol: Integer): TTyGridFilterOp;
var
  txt: string;
begin
  TyGridDecodeFilter(FColFilters.Values[IntToStr(ACol)], Result, txt);
end;

function TTyCustomStringGrid.ColumnIsFiltered(ACol: Integer): Boolean;
var
  op: TTyGridFilterOp;
  txt: string;
begin
  TyGridDecodeFilter(FColFilters.Values[IntToStr(ACol)], op, txt);
  Result := txt <> '';
  if not Result then Result := FValFilters.Values[IntToStr(ACol)] <> '';
end;

function TTyCustomStringGrid.FilteredRowCount: Integer;
var
  i: Integer;
begin
  Result := 0;
  for i := 0 to RowCount - 1 do
    if RowPassesFilter(i) then Inc(Result);
end;

procedure TTyCustomStringGrid.SetColumnFilter(ACol: Integer; const AText: string);
var
  k: string;
  i: Integer;
begin
  k := IntToStr(ACol);
  i := FColFilters.IndexOfName(k);
  if i >= 0 then FColFilters.Delete(i);
  if AText <> '' then FColFilters.Add(k + '=' + AText);
  InvalidateOrder;
  UpdateScrollBars;
  Invalidate;
end;

function TTyCustomStringGrid.RowCollapsedByTree(ARow: Integer): Boolean;
var
  p: Integer;
begin
  Result := False;
  { #359: while the grid is grouped its tree column is a plain column: no node hides a row }
  if not TreeOrderApplies then Exit;
  { #348: row 0 is a root only when the rows are in tree order -- in a tree from the data it
    may be anyone's child }
  TreeStartNow;           { #352: before the count says "none"; review: the order follows }
  if (FTreeCollapsedCount = 0) or (ARow < 0) then Exit;
  { 只要祖先链上有任何一个是折叠的,这一行就不显示。#271: the chain comes from the tree
    index, not from an upward scan asking the host about every row above. }
  p := NodeParent(ARow);
  while p >= 0 do
  begin
    { #280: under --grid-tree-root: 0 a root shows its children whatever its flag says }
    if NodeCollapsed(p) and not (TreeRootFlat and (NodeParent(p) < 0)) then Exit(True);
    p := NodeParent(p);
  end;
end;

function TTyCustomStringGrid.NodeCollapsed(ARow: Integer): Boolean;
begin
  if FTreeExpandedLevels >= 0 then
  begin
    TreeStartNow;         { #352: the start states first; review: the order follows them }
    LeafStart(ARow);      { review: a row with no rows under it, asked about now }
  end;
  Result := TreeFlag(ARow);
end;

function TTyCustomStringGrid.NodeCollapsedOf(ARow: Integer): Boolean;
begin
  Result := NodeCollapsed(ARow);
end;

procedure TTyCustomStringGrid.SetNodeCollapsedFlag(ARow: Integer; AValue: Boolean;
  ARecord: Boolean);
var
  e: TTyGridUndoEntry;
  n, i: Integer;
begin
  if ARow < 0 then Exit;
  if TreeFlag(ARow) = AValue then Exit;
  if ARecord and not FUndoBusy and (FUndoLimit <> 0) then
  begin
    e := Default(TTyGridUndoEntry);
    e.Kind := gukTreeCollapsed;
    e.Row := ARow;
    e.OldHidden := not AValue;       { the state before this write }
    RecordUndo(e);
  end;
  if ARow >= Length(FTreeCollapsedRows) then
  begin
    n := Length(FTreeCollapsedRows);
    SetLength(FTreeCollapsedRows, ARow + 1);
    for i := n to ARow do FTreeCollapsedRows[i] := False;
  end;
  FTreeCollapsedRows[ARow] := AValue;
  if AValue then Inc(FTreeCollapsedCount) else Dec(FTreeCollapsedCount);
end;

function TTyCustomStringGrid.CollapsedNodeRows: TTyIntArray;
var
  i, n: Integer;
begin
  SetLength(Result, FTreeCollapsedCount);
  n := 0;
  for i := 0 to High(FTreeCollapsedRows) do
    if FTreeCollapsedRows[i] and (n < Length(Result)) then
    begin
      Result[n] := i;
      Inc(n);
    end;
  SetLength(Result, n);
end;

procedure TTyCustomStringGrid.BeginNodeChanges;
begin
  if FNodeChangeDepth = 0 then FNodeChangeCount := 0;
  Inc(FNodeChangeDepth);
end;

procedure TTyCustomStringGrid.EndNodeChanges;
var
  told: array of record Row: Integer; Collapsed: Boolean; end;
  i: Integer;
begin
  Dec(FNodeChangeDepth);
  if FNodeChangeDepth > 0 then Exit;
  if FNodeChangeCount = 0 then Exit;
  { taken before telling: a host that changes nodes from the event starts a call of its own }
  SetLength(told, FNodeChangeCount);
  for i := 0 to FNodeChangeCount - 1 do
  begin
    told[i].Row := FNodeChanges[i].Row;
    told[i].Collapsed := FNodeChanges[i].Collapsed;
  end;
  FNodeChangeCount := 0;
  InvalidateOrder;
  UpdateScrollBars;
  Invalidate;
  EnsureOrder;          { once for the whole call, before the host hears of it }
  for i := 0 to High(told) do
  begin
    { a host that changed the grid in an earlier event of this call (fewer rows, or the
      node toggled back) is not told about a row that is gone or a state it no longer has }
    if (told[i].Row >= RowCount) or (NodeCollapsed(told[i].Row) <> told[i].Collapsed) then
      Continue;
    if told[i].Collapsed then
    begin
      if Assigned(FOnNodeCollapsed) then FOnNodeCollapsed(Self, told[i].Row);
    end
    else if Assigned(FOnNodeExpanded) then FOnNodeExpanded(Self, told[i].Row);
  end;
end;

function TTyCustomStringGrid.SetNodeState(ARow: Integer; ACollapse: Boolean): Boolean;
var
  allow: Boolean;
  n: Integer;
begin
  Result := False;
  if (TreeColumn < 0) or (ARow < 0) or (ARow >= RowCount) then Exit;
  if NodeCollapsed(ARow) = ACollapse then
  begin
    { no change, no event -- but asked for: TreeExpandedLevels no longer decides it (#352) }
    if NodeHasChildren(ARow) then SettleTreeRow(ARow);
    Exit;
  end;
  { #280: under --grid-tree-root: 0 a root has no mark to open it again with, so nothing
    collapses one -- not a call, a key or a double-click -- and no event says it did }
  if ACollapse and TreeRootFlat and (NodeParent(ARow) < 0) then Exit;
  if not NodeHasChildren(ARow) then
  begin
    { a flag left on a row that has no children now: dropped without a word }
    if not ACollapse then SetNodeCollapsedFlag(ARow, False, False);
    Exit;
  end;
  allow := True;
  if ACollapse then
  begin
    if Assigned(FOnNodeCollapsing) then FOnNodeCollapsing(Self, ARow, allow);
  end
  else if Assigned(FOnNodeExpanding) then
    { the host may add the node's rows here, below it: they move what is after ARow,
      not ARow, and the tree index is read again on the next question }
    FOnNodeExpanding(Self, ARow, allow);
  if not allow then Exit;
  if (ARow >= RowCount) or (NodeCollapsed(ARow) = ACollapse) then Exit;
  SetNodeCollapsedFlag(ARow, ACollapse, False);
  SettleTreeRow(ARow);                                 { #352 }
  n := FNodeChangeCount;
  if n >= Length(FNodeChanges) then SetLength(FNodeChanges, 2 * n + 8);
  FNodeChanges[n].Row := ARow;
  FNodeChanges[n].Collapsed := ACollapse;
  FNodeChangeCount := n + 1;
  Result := True;
end;

procedure TTyCustomStringGrid.RevealRow(ARow: Integer);
var
  chain, hints: array of Integer;
  paths: array of string;
  states: array of Boolean;
  i, j, n, p, guard: Integer;
begin
  if (ARow < 0) or (ARow >= RowCount) then Exit;
  if DataToDisplay(ARow) >= 0 then Exit;        { shown already }
  if not RowPassesFilter(ARow) then Exit;       { the user asked not to see it }

  { #359: no node hides a row of a grouped grid -- its nodes are left as they are }
  if TreeInForce then
  begin
    { outermost first, so that a host that fills a node as it opens has filled the parent
      before it is asked about the child }
    SetLength(chain, 0);
    n := 0;
    guard := RowCount;
    p := NodeParent(ARow);
    while (p >= 0) and (guard > 0) do
    begin
      SetLength(chain, n + 1);
      chain[n] := p;
      Inc(n);
      Dec(guard);
      p := NodeParent(p);
    end;
    if n > 0 then
    begin
      BeginNodeChanges;
      try
        for i := n - 1 downto 0 do SetNodeState(chain[i], False);
      finally
        EndNodeChanges;
      end;
    end;
  end;

  if Length(FGroupCols) > 0 then
  begin
    EnsureOrder;
    SetLength(paths, 0);
    n := 0;
    { FGroups lists an outer group before the groups inside it }
    for i := 0 to High(FGroups) do
    begin
      if not FGroups[i].Collapsed then Continue;
      for j := 0 to High(FGroups[i].Rows) do
        if FGroups[i].Rows[j] = ARow then
        begin
          SetLength(paths, n + 1);
          SetLength(hints, n + 1);
          paths[n] := FGroups[i].Path;
          hints[n] := i;
          Inc(n);
          Break;
        end;
    end;
    if n > 0 then
    begin
      SetLength(states, n);
      for i := 0 to n - 1 do states[i] := False;
      ChangeGroups(paths, states, hints);
    end;
  end;
end;

procedure TTyCustomStringGrid.ExpandNode(ARow: Integer; ARecursive: Boolean);
var
  r, lv: Integer;
begin
  if (TreeColumn < 0) or (ARow < 0) or (ARow >= RowCount) then Exit;
  BeginNodeChanges;
  try
    SetNodeState(ARow, False);
    if ARecursive then
    begin
      { the subtree is the rows after ARow in the tree's pre-order that are deeper (#348: the
        data order, unless the tree is from the data); asked again each step, since an
        expanding node may add rows }
      lv := NodeLevelOf(ARow);
      r := TreePrePos(ARow) + 1;
      while (r < RowCount) and (NodeLevelOf(TreePreRow(r)) > lv) do
      begin
        SetNodeState(TreePreRow(r), False);
        Inc(r);
      end;
    end;
  finally
    EndNodeChanges;
  end;
end;

procedure TTyCustomStringGrid.CollapseNode(ARow: Integer; ARecursive: Boolean);
var
  r, lv: Integer;
begin
  if (TreeColumn < 0) or (ARow < 0) or (ARow >= RowCount) then Exit;
  BeginNodeChanges;
  try
    SetNodeState(ARow, True);
    if ARecursive then
    begin
      lv := NodeLevelOf(ARow);
      r := TreePrePos(ARow) + 1;                { see ExpandNode }
      while (r < RowCount) and (NodeLevelOf(TreePreRow(r)) > lv) do
      begin
        SetNodeState(TreePreRow(r), True);
        Inc(r);
      end;
    end;
  finally
    EndNodeChanges;
  end;
end;

procedure TTyCustomStringGrid.ExpandNodesToLevel(ALevel: Integer);
var
  r: Integer;
begin
  if TreeColumn < 0 then Exit;
  BeginNodeChanges;
  try
    r := 0;
    while r < RowCount do
    begin
      if NodeHasChildren(r) then SetNodeState(r, NodeLevelOf(r) >= ALevel);
      Inc(r);
    end;
  finally
    EndNodeChanges;
  end;
end;

function TTyCustomStringGrid.TreeCellIsReadOnly(ACol, ARow: Integer): Boolean;
begin
  Result := FReadOnly or not CanEditCell(ACol, ARow);
end;

procedure TTyCustomStringGrid.EnsureTreeShown;
var
  pos, r, p: Integer;
begin
  EnsureOrder;
  if FTreeShownFor = FOrderBuilds + 1 then Exit;
  { one pass over the rows shown; the last write for a parent is its last child shown }
  SetLength(FTreeLastShown, RowCount + 1);
  for p := 0 to High(FTreeLastShown) do FTreeLastShown[p] := -1;
  for pos := 0 to High(FOrder) do
  begin
    r := FOrder[pos];
    if r < 0 then Continue;               { a group row }
    p := NodeParent(r);
    FTreeLastShown[p + 1] := pos;
  end;
  FTreeShownFor := FOrderBuilds + 1;
end;

function TTyCustomStringGrid.TreeLineContinues(ANode, APos: Integer): Boolean;
var
  p: Integer;
begin
  Result := False;
  if (ANode < 0) or (ANode >= RowCount) then Exit;
  EnsureTreeShown;
  p := NodeParent(ANode);
  if p + 1 < Length(FTreeLastShown) then Result := FTreeLastShown[p + 1] > APos;
end;

function TTyCustomStringGrid.TreeKeyDown(var Key: Word; Shift: TShiftState): Boolean;
var
  dr, p: Integer;
  alt, pad: Boolean;
begin
  Result := False;
  { #359: a grouped grid's tree column is a plain column -- its keys are not the tree's }
  if not TreeInForce or FEditing then Exit;
  { #357: Space toggles the cursor row's check box, as TTyTreeView's -- unless the cell under
    the cursor is a check-box cell Space toggles, whose own key it is (NavKeyDown). Review: one
    that cannot be edited (EditorKindFor answers it gekNone) cannot take it, so the node does.
    Its character is then not typed (KeyPress). }
  if (Key = VK_SPACE) and FTreeCheckBoxes
     and (Shift * [ssShift, ssCtrl, ssAlt] = [])
     and (FRow >= 0) and (FRow < RowCount) and (EditorKindFor(FCol, FRow) <> gekCheckBox) then
  begin
    UserToggleNodeCheck(FRow);
    FTreeSpaceKey := True;
    Key := 0;
    Exit(True);
  end;
  alt := (Shift * [ssAlt, ssCtrl, ssShift] = [ssAlt]) and (Key in [VK_LEFT, VK_RIGHT]);
  pad := (Shift * [ssAlt, ssCtrl] = []) and (Key in [VK_ADD, VK_SUBTRACT, VK_MULTIPLY]);
  if not (alt or pad) then Exit;
  dr := FRow;
  if (dr < 0) or (dr >= RowCount) then Exit;
  if pad and not TreeCellIsReadOnly(FCol, dr) then Exit;    { it types, as before }
  Result := True;
  if alt then
  begin
    { the arrows follow the eye, as the cursor's do: mirrored, Left opens }
    if RtlLayout then
      if Key = VK_LEFT then Key := VK_RIGHT else Key := VK_LEFT;
    if Key = VK_RIGHT then Key := VK_ADD else Key := VK_SUBTRACT;
  end;
  case Key of
    VK_ADD:
      if NodeHasChildren(dr) and NodeCollapsed(dr) then ExpandNode(dr);
    VK_MULTIPLY:
      if NodeHasChildren(dr) then ExpandNode(dr, True);
    VK_SUBTRACT:
      if NodeHasChildren(dr) and not NodeCollapsed(dr) then
        CollapseNode(dr)
      else
      begin
        p := NodeParent(dr);
        if (p >= 0) and (DataToDisplay(p) >= 0) then MoveCursor(FCol, p);
      end;
  end;
  Key := 0;
end;

function TTyCustomStringGrid.GroupAltKeyDown(var Key: Word; Shift: TShiftState): Boolean;
var
  p, gi, dir: Integer;
  path: string;
begin
  Result := False;
  if (GetGroupCol < 0) or FEditing or FGroupFocused then Exit;
  if (Shift * [ssAlt, ssCtrl, ssShift] <> [ssAlt]) or not (Key in [VK_LEFT, VK_RIGHT]) then Exit;
  p := DataToDisplay(FRow);
  if p < 0 then Exit;
  { the innermost group around a row shown is the nearest heading above it }
  gi := -1;
  Dec(p);
  while (p >= 0) and (RowKindAt(p, gi) <> grkGroup) do Dec(p);
  if p < 0 then Exit;
  Result := True;
  if Key = VK_LEFT then dir := ArrowColStep(-1) else dir := ArrowColStep(1);
  Key := 0;
  if dir < 0 then
  begin
    path := FGroups[gi].Path;
    CollapseGroup(gi);
    gi := GroupIndexOfPath(path);
    if gi >= 0 then FocusGroupRow(gi);
  end
  else
    ExpandGroup(gi);
end;

function TTyCustomStringGrid.TreeDblClick: Boolean;
var
  dr: Integer;
begin
  Result := False;
  if not TreeInForce or FPressOnToggle then Exit;      { the presses on the mark toggled it }
  if (FLastDownHit.Part <> ghpCell) or (FLastDownHit.Col <> TreeColumn) then Exit;
  dr := FLastDownHit.Row;
  if (dr < 0) or (dr >= RowCount) or not NodeHasChildren(dr) then Exit;
  if not TreeCellIsReadOnly(FLastDownHit.Col, dr) then Exit;   { it edits, as before }
  ToggleNode(dr);
  Result := True;
end;

procedure TTyCustomStringGrid.ToggleNode(ARow: Integer);
begin
  if (TreeColumn < 0) or (ARow < 0) or (ARow >= RowCount) then Exit;
  if not NodeHasChildren(ARow) then Exit;     { 没孩子的行没有折叠状态 }
  BeginNodeChanges;
  try
    SetNodeState(ARow, not NodeCollapsed(ARow));
  finally
    EndNodeChanges;
  end;
end;

procedure TTyCustomStringGrid.ExpandAllNodes;
var
  r: Integer;
begin
  if FTreeExpandedLevels >= 0 then
  begin
    TreeStartNow;         { #352: before the count says "none" }
    { review: the rows with no rows under them nothing has asked about yet too -- this call
      is about every row (a node still to be loaded starts collapsed, and opens here) }
    for r := 0 to High(FTreeLeafAsked) do LeafStart(r);
  end;
  if FTreeCollapsedCount = 0 then Exit;
  BeginNodeChanges;
  try
    { row by row rather than from a list: a node that expands may add rows below it,
      and the flags after it move with them }
    r := 0;
    while (r < Length(FTreeCollapsedRows)) and (FTreeCollapsedCount > 0) do
    begin
      if FTreeCollapsedRows[r] then SetNodeState(r, False);
      Inc(r);
    end;
  finally
    EndNodeChanges;
  end;
end;

procedure TTyCustomStringGrid.CollapseAllNodes;
var
  r: Integer;
begin
  if TreeColumn < 0 then Exit;
  BeginNodeChanges;
  try
    r := 0;
    while r < RowCount do
    begin
      if NodeHasChildren(r) then SetNodeState(r, True)
      else if NodeCollapsed(r) then SetNodeCollapsedFlag(r, False, False);   { stale }
      Inc(r);
    end;
  finally
    EndNodeChanges;
  end;
end;

procedure TTyCustomStringGrid.BeginFilterEdit(ACol: Integer);
var
  l, w, bandTop, h: Integer;
begin
  if (ACol < 0) or (ACol >= Header.Columns.Count) then Exit;
  if FilterRowHeightPx <= 0 then Exit;

  { 换列时先把上一列的输入落地,别让它随着控件移动而丢掉。 }
  if FEditing and not TryEndEdit(True) then begin RefocusEditor; Exit; end;   { 拦下的编辑上面不开筛选框 }
  if FFilterEditCol >= 0 then EndFilterEdit(True);

  { HeaderHeightPx, the one source for the band's height: the raw Header.Height is only
    its floor -- density and an auto-height caption raise it -- and the filter row is
    PAINTED below the band as it really is. }
  bandTop := HeaderTopPx + HeaderHeightPx + GroupBandHeightPx;     { #345 }
  h := FilterRowHeightPx;
  l := ColumnLeftPx(ACol);
  w := ColumnWidthPx(ACol);
  if w <= 0 then Exit;

  FFilterEditCol := ACol;
  FFilterEditOrig := FilterText(ACol);   { #169 }
  FFilterEditor.SetBounds(l + ScaleI(2), bandTop + ScaleI(2), w - 2 * ScaleI(2),
    h - 2 * ScaleI(2));
  { 先摆好位置再灌值 —— 灌值会触发 OnChange,而它要用到 FFilterEditCol。 }
  FFilterEditor.Text := FilterText(ACol);
  FFilterEditor.Visible := True;
  FFilterEditor.BringToFront;
  if HandleAllocated and FFilterEditor.CanFocus then FFilterEditor.SetFocus;
end;

procedure TTyCustomStringGrid.EndFilterEdit(AApply: Boolean);
var
  which: Integer;
begin
  if FFilterEditCol < 0 then Exit;
  FFilterTimer.Enabled := False;
  which := FFilterEditCol;
  FFilterEditCol := -1;              { 先清,免得 OnExit 递归回来 }
  FFilterEditor.Visible := False;
  if AApply then SetFilterText(which, FFilterEditor.Text)
  { #169:防抖可能已经把敲的字筛上去了 —— 放弃就得回到打开时的那一条。 }
  else if FilterText(which) <> FFilterEditOrig then SetFilterText(which, FFilterEditOrig);
  Invalidate;
end;

procedure TTyCustomStringGrid.FilterEditorChange(Sender: TObject);
begin
  if FFilterEditCol < 0 then Exit;
  { 输入即筛,但要防抖 —— 每敲一个键就重建一次显示序,百万行的表会卡死。
    重启计时器:手停下来才真的去筛。 }
  FFilterTimer.Enabled := False;
  FFilterTimer.Enabled := True;
end;

procedure TTyCustomStringGrid.FilterDebounceTick(Sender: TObject);
begin
  FFilterTimer.Enabled := False;
  if FFilterEditCol < 0 then Exit;
  SetFilterText(FFilterEditCol, FFilterEditor.Text);
end;

procedure TTyCustomStringGrid.FilterEditorKeyDown(Sender: TObject; var Key: Word;
  Shift: TShiftState);
begin
  case Key of
    VK_RETURN:
      begin
        { 立刻生效并收工 —— 不等防抖。 }
        EndFilterEdit(True);
        Key := 0;
        if HandleAllocated and CanFocus then SetFocus;
      end;
    VK_ESCAPE:
      begin
        { 放弃这一次的输入,回到打开编辑器之前的那条过滤条件。 }
        EndFilterEdit(False);
        Key := 0;
        if HandleAllocated and CanFocus then SetFocus;
      end;
  end;
end;

procedure TTyCustomStringGrid.FilterEditorExit(Sender: TObject);
begin
  EndFilterEdit(True);      { 焦点离开 = 提交,与单元格编辑器一致 }
end;

procedure TTyCustomStringGrid.SetFilterText(ACol: Integer; const AExpr: string);
var
  k: string;
  i: Integer;
begin
  if ACol < 0 then Exit;
  k := IntToStr(ACol);

  { 原文与条件分开存:回显给用户的必须是他打的那一串,
    而求值用的是解析后的编码。 }
  i := FFilterText.IndexOfName(k);
  if i >= 0 then FFilterText.Delete(i);
  if Trim(AExpr) <> '' then FFilterText.Add(k + '=' + AExpr);

  SetColumnFilter(ACol, TyGridParseFilterExpr(AExpr));
end;

function TTyCustomStringGrid.FilterText(ACol: Integer): string;
begin
  Result := FFilterText.Values[IntToStr(ACol)];
end;

function TTyCustomStringGrid.FilterRowText(ACol: Integer): string;
begin
  Result := FilterText(ACol);      { 显示用户打的原文,不是编码后的条件 }
end;

function TTyCustomStringGrid.ColumnFilter(ACol: Integer): string;
begin
  Result := FColFilters.Values[IntToStr(ACol)];
end;

procedure TTyCustomStringGrid.SetColumnValueFilter(ACol: Integer; AValues: TStrings);
var
  k, joined: string;
  i: Integer;
begin
  k := IntToStr(ACol);
  i := FValFilters.IndexOfName(k);
  if i >= 0 then FValFilters.Delete(i);
  if (AValues <> nil) and (AValues.Count > 0) then
  begin
    { 值里可能带各种字符,用 |^| 当分隔(实际数据里不会出现)。

      **两头也带上分隔符**,而不是 Trim(AValues.Text) 那样只在中间放。
      因为"只勾了空白值"是一个合法的过滤(下拉里就有「(空白)」这一项),
      而它 Trim 完是空串,会被下游当成"这列没有过滤" —— 于是勾了等于没勾。
      两头都带的话,只勾空白得到的是 '|^||^|',非空,语义就保住了。 }
    joined := '|^|';
    for i := 0 to AValues.Count - 1 do
      joined := joined + AValues.Strings[i] + '|^|';
    FValFilters.Add(k + '=' + joined);
  end;
  InvalidateOrder;
  UpdateScrollBars;
  Invalidate;
end;

procedure TTyCustomStringGrid.ColumnValueFilter(ACol: Integer; AOut: TStrings);
var
  v: string;
  i: Integer;
  parts: TStringList;
begin
  AOut.Clear;
  v := FValFilters.Values[IntToStr(ACol)];
  if v = '' then Exit;
  { 按分隔符切开,丢掉**首尾**那两个片段 —— 它们是两头哨兵造出来的空串。
    不能用"掐掉两头再整体替换":那样"只有一个空值"会塌成空串,读回来变成
    零个条目,而正确答案是一个空条目。
      '|^|a|^|b|^|' -> ['', 'a', 'b', '']  -> ['a','b']
      '|^||^|'      -> ['', '', '']        -> ['']      }
  parts := TStringList.Create;
  try
    parts.Text := StringReplace(v, '|^|', LineEnding, [rfReplaceAll]);
    { TStringList.Text 会吃掉末尾那个空行,所以只丢首片段、末片段按需补。 }
    if parts.Count > 0 then parts.Delete(0);
    for i := 0 to parts.Count - 1 do AOut.Add(parts[i]);
    if (parts.Count = 0) and (v <> '') then AOut.Add('');
  finally
    parts.Free;
  end;
end;

procedure TTyCustomStringGrid.ClearFilters;
begin
  if (FColFilters.Count = 0) and (FValFilters.Count = 0)
     and (FFilterText.Count = 0) then Exit;
  FColFilters.Clear;
  FValFilters.Clear;
  FFilterText.Clear;      { 筛选行里的原文也要跟着清,否则框里还留着字 }
  InvalidateOrder;
  UpdateScrollBars;
  Invalidate;
end;

function TTyCustomStringGrid.CompareRows(ACol, ARow1, ARow2: Integer): Integer;
begin
  Result := 0;
  if Assigned(FOnCompareCells) then
  begin
    FOnCompareCells(Self, ACol, ARow1, ARow2, Result);
    if Result <> 0 then Exit;
  end;
  { 排序方式**跟着列走**;列没配(gskAuto)才回落到网格的 SortKind。
    混合表里日期列按文本排会得到 '10/1' < '2/1' —— 这本来就该是列的属性,
    而不是全表一个开关。 }
  Result := CompareCellTexts(SortKindOf(ACol), GetCellText(ACol, ARow1),
    GetCellText(ACol, ARow2));
end;

{ #278: the comparison of two cell texts of a column of AKind, as CompareRows makes it once
  the host's OnCompareCells has had its say -- taken out so that keys that are no cells
  (OnGetGroupKey's) are ordered by the same rules. }
function TTyCustomStringGrid.CompareCellTexts(AKind: TTyGridSortKind;
  const a, b: string): Integer;
var
  fa, fb: Double;
  da, db: TDateTime;
  kind: TTyGridSortKind;
begin
  Result := 0;
  kind := AKind;

  if kind = gskDate then
  begin
    { 空/非法排最后,且与升降序无关 —— 与数值那条一致。 }
    da := TyGridDateOf(a);      { #354: the reading the date intervals share }
    db := TyGridDateOf(b);
    if (da = NoDateSentinel) and (db = NoDateSentinel) then Result := 0
    else if da = NoDateSentinel then Result := 1
    else if db = NoDateSentinel then Result := -1
    else if da < db then Result := -1
    else if da > db then Result := 1
    else Result := 0;
    Exit;
  end;

  { 空值的位置**与升降序无关** —— 由 BlanksPosition 单独决定。
    (若参与正常比较,一翻向空行就会整块冒到最上面。) }
  if (a = '') or (b = '') then
  begin
    if (a = '') and (b = '') then Exit(0);
    if FBlanksPosition = gbpLast then
    begin
      if a = '' then Exit(1) else Exit(-1);
    end
    else
    begin
      if a = '' then Exit(-1) else Exit(1);
    end;
  end;

  if kind = gskNumber then
  begin
    { 数值列必须按数值比 —— 按文本比会得到 '10' < '9'。
      空/非法值一律排在最后,且**与升降序无关**(否则一翻向,空行就冒到最上面)。 }
    fa := StrToFloatDef(a, NaN);
    fb := StrToFloatDef(b, NaN);
    if IsNan(fa) and IsNan(fb) then Result := 0
    else if IsNan(fa) then Result := 1
    else if IsNan(fb) then Result := -1
    else if fa < fb then Result := -1
    else if fa > fb then Result := 1
    else Result := 0;
    Exit;
  end;
  { 从前写死 CompareText —— 恒不区分大小写,想按 ASCII 序排根本做不到。 }
  if FSortIgnoreCase then Result := CompareText(a, b)
  else Result := CompareStr(a, b);
end;

{ 按一串键比:前面的相等才看后面的。单键是它的退化情形。 }
{ 空值/非法数值的胜负**与升降序无关** —— 返回 True 表示这一对已经由位置规则定了,
  调用方**不许再翻方向**。

  这件事必须在这一层做:方向翻转发生在 CompareRows **之后**,
  把规则写在 CompareRows 里的话,一翻向空行就整块冒到最上面。 }
function TTyCustomStringGrid.BlankVerdict(ACol, ARow1, ARow2: Integer;
  out ACmp: Integer): Boolean;
begin
  Result := BlankVerdictOfTexts(SortKindOf(ACol), GetCellText(ACol, ARow1),
    GetCellText(ACol, ARow2), ACmp);
end;

{ #278: BlankVerdict on two texts of a column of AKind (see CompareCellTexts). }
function TTyCustomStringGrid.BlankVerdictOfTexts(AKind: TTyGridSortKind; const a, b: string;
  out ACmp: Integer): Boolean;
var
  kind: TTyGridSortKind;
  blankA, blankB: Boolean;
  va, vb: Double;
begin
  ACmp := 0;
  kind := AKind;

  blankA := Trim(a) = '';
  blankB := Trim(b) = '';
  { 数值/日期列里"解析不出来"与"空"同等对待 —— 都属于"没有可比的值"。 }
  if kind = gskNumber then
  begin
    va := StrToFloatDef(Trim(a), NaN);
    vb := StrToFloatDef(Trim(b), NaN);
    blankA := blankA or IsNan(va);
    blankB := blankB or IsNan(vb);
  end
  else if kind = gskDate then
  begin
    blankA := blankA or (TyGridDateOf(a) = NoDateSentinel);
    blankB := blankB or (TyGridDateOf(b) = NoDateSentinel);
  end;

  Result := blankA or blankB;
  if not Result then Exit;
  if blankA and blankB then Exit;      { 都空 → 平手,交给下一个键 }

  if FBlanksPosition = gbpLast then
  begin
    if blankA then ACmp := 1 else ACmp := -1;
  end
  else
  begin
    if blankA then ACmp := -1 else ACmp := 1;
  end;
end;

function TTyCustomStringGrid.CompareRowsByKeys(const AKeys: TTyGridSortKeys;
  ARow1, ARow2: Integer): Integer;
var
  i, cmp: Integer;
  a, b: string;
  kind: TTyGridSortKind;
begin
  Result := 0;
  for i := 0 to High(AKeys) do
  begin
    if AKeys[i].Col < 0 then Continue;

    if (i <= High(FSubSortSet)) and (Length(FSubSortSet[i]) > 0) then
    begin
      { #368: a parent showing a subtotal is compared by it, by the same rules -- blanks
        placed whatever the direction, the host's OnCompareCells asked first }
      if (ARow1 >= 0) and (ARow1 <= High(FSubSortSet[i])) and FSubSortSet[i][ARow1] then
        a := FSubSortTexts[i][ARow1]
      else
        a := GetCellText(AKeys[i].Col, ARow1);
      if (ARow2 >= 0) and (ARow2 <= High(FSubSortSet[i])) and FSubSortSet[i][ARow2] then
        b := FSubSortTexts[i][ARow2]
      else
        b := GetCellText(AKeys[i].Col, ARow2);
      kind := SortKindOf(AKeys[i].Col);
      if BlankVerdictOfTexts(kind, a, b, cmp) then
      begin
        if cmp <> 0 then Exit(cmp);
        Continue;
      end;
      Result := 0;
      if Assigned(FOnCompareCells) then
        FOnCompareCells(Self, AKeys[i].Col, ARow1, ARow2, Result);
      if Result = 0 then Result := CompareCellTexts(kind, a, b);
      if AKeys[i].Dir = sdDescending then Result := -Result;
      if Result <> 0 then Exit;
      Continue;
    end;

    { 空值先判,且**不翻方向**。 }

    if BlankVerdict(AKeys[i].Col, ARow1, ARow2, cmp) then
    begin
      if cmp <> 0 then Exit(cmp);
      Continue;                        { 都空 → 这一键分不出,看下一键 }
    end;

    Result := CompareRows(AKeys[i].Col, ARow1, ARow2);
    if AKeys[i].Dir = sdDescending then Result := -Result;
    if Result <> 0 then Exit;
  end;
end;

procedure TTyCustomStringGrid.MergeSortOrder(ACol: Integer; ADirection: TTySortDirection);
var
  keys: TTyGridSortKeys;
begin
  { 单键 = 多键的退化情形。留着这个入口是因为库里已有一堆调用点。 }
  SetLength(keys, 1);
  keys[0].Col := ACol;
  keys[0].Dir := ADirection;
  MergeSortOrderByKeys(keys);
end;

procedure TTyCustomStringGrid.MergeSortOrderByKeys(const AKeys: TTyGridSortKeys);
var
  buf: array of Integer;

  function Less(A, B: Integer): Integer;
  begin
    Result := CompareRowsByKeys(AKeys, A, B);
  end;

  procedure MergeRun(lo, mid, hi: Integer);
  var i, j, k: Integer;
  begin
    for k := lo to hi do buf[k] := FOrder[k];
    i := lo; j := mid + 1;
    for k := lo to hi do
    begin
      if i > mid then          begin FOrder[k] := buf[j]; Inc(j); end
      else if j > hi then      begin FOrder[k] := buf[i]; Inc(i); end
      { <=0 取左边 —— 这一步就是"稳定"的全部来源:等值时左边(原序靠前)先出。 }
      else if Less(buf[i], buf[j]) <= 0 then begin FOrder[k] := buf[i]; Inc(i); end
      else                     begin FOrder[k] := buf[j]; Inc(j); end;
    end;
  end;

  procedure SortRun(lo, hi: Integer);
  var mid: Integer;
  begin
    if lo >= hi then Exit;
    mid := lo + (hi - lo) div 2;
    SortRun(lo, mid);
    SortRun(mid + 1, hi);
    if Less(FOrder[mid], FOrder[mid + 1]) <= 0 then Exit;   { 已有序,省一次归并 }
    MergeRun(lo, mid, hi);
  end;

var
  i: Integer;
begin
  if Length(FOrder) < 2 then Exit;
  SetLength(buf, Length(FOrder));
  { gskAuto 的判定一列一次,不是一次比较一次。 }
  SetLength(FAutoKinds, Header.Columns.Count);
  for i := 0 to High(FAutoKinds) do FAutoKinds[i] := gskAuto;   { gskAuto = 还没判 }
  FAutoKindsValid := True;
  try
    SortRun(0, High(FOrder));
  finally
    FAutoKindsValid := False;
  end;
end;

function TTyCustomStringGrid.SortKindOf(ACol: Integer): TTyGridSortKind;
begin
  Result := FSortKind;
  if (GridColumn(ACol) <> nil) and (GridColumn(ACol).SortKind <> gskAuto) then
    Result := GridColumn(ACol).SortKind;
  if Result <> gskAuto then Exit;
  if FAutoKindsValid and (ACol >= 0) and (ACol <= High(FAutoKinds)) then
  begin
    if FAutoKinds[ACol] = gskAuto then FAutoKinds[ACol] := DetectSortKind(ACol);
    Result := FAutoKinds[ACol];
  end
  else
    Result := DetectSortKind(ACol);
end;

function TTyCustomStringGrid.DetectSortKind(ACol: Integer): TTyGridSortKind;
var
  keys: TStringList;
  i, sep, c, r: Integer;
  s: string;
  allNum, allDate, any: Boolean;
begin
  { 只看**写过的**格(稀疏存储),与 AutoFitColumn 同一个做法。空格不投票。 }
  allNum := True;
  allDate := True;
  any := False;
  keys := TStringList.Create;
  try
    SnapshotCellKeys(keys);
    for i := 0 to keys.Count - 1 do
    begin
      sep := Pos(':', keys[i]);
      c := StrToIntDef(Copy(keys[i], 1, sep - 1), -1);
      if c <> ACol then Continue;
      r := StrToIntDef(Copy(keys[i], sep + 1, MaxInt), -1);
      s := Trim(GetCellText(ACol, r));
      if s = '' then Continue;
      any := True;
      if allNum and IsNan(StrToFloatDef(s, NaN)) then allNum := False;
      if allDate and (TyGridDateOf(s) = NoDateSentinel) then allDate := False;
      if not (allNum or allDate) then Break;
    end;
  finally
    keys.Free;
  end;
  if any and allNum then Result := gskNumber
  else if any and allDate then Result := gskDate
  else Result := gskText;
end;

procedure TTyCustomStringGrid.SetGroupRowFormat(const AValue: string);
begin
  if FGroupRowFormat = AValue then Exit;
  FGroupRowFormat := AValue;
  Invalidate;   { #127:分组行马上换上新格式 }
end;

procedure TTyCustomStringGrid.DoHeaderChanged;
begin
  inherited DoHeaderChanged;
  { #343: columns added, removed or replaced straight through Header.Columns -- the grouped
    columns are worked out again (nothing happens when they are the same) }
  ColumnGroupingChanged(False);
  if FHeaderSortSync > 0 then Exit;
  if [csLoading, csDestroying] * ComponentState <> [] then Exit;
  if FColumnsReshaping = 0 then KeepCursorOffHiddenColumn;
  { NoColumn 只是熄掉三角(与 HideSortArrow 同义,顺序留着),不动排序键。 }
  if Header.SortColumn = NoColumn then Exit;
  if (Header.SortColumn <> FSortCol) or (Header.SortDirection <> FSortDir) then
    if RowCount = 0 then
      SeedSort(Header.SortColumn, Header.SortDirection)   { 空表:见 SeedSort }
    else
      SortByColumn(Header.SortColumn, Header.SortDirection);
end;

{ #169: a hidden column holds no cursor. HideColumn on the cursor's column, or on the cell being
  edited, left the cursor -- and the editor -- in a column nobody can see. The edit is committed,
  as a sort commits it, and the cursor goes to the next column on screen, or the one before. }
procedure TTyCustomStringGrid.KeepCursorOffHiddenColumn;
var
  c: Integer;
begin
  if not IsHiddenColumn(FCol) then Exit;
  if FEditing then EndEdit(True);
  c := NextVisibleCol(FCol, 1);
  if IsHiddenColumn(c) then c := NextVisibleCol(FCol, -1);
  if IsHiddenColumn(c) then Exit;    { every column hidden }
  { #346: on a group row the cursor stays there; only the column it comes back to moves }
  if FGroupFocused then
  begin
    FCol := c;
    AnchorSelection;
    Exit;
  end;
  MoveCursor(c, FRow);
  AnchorSelection;
end;

{ #169: SortKind, BlanksPosition, SortIgnoreCase and a sort column's SortKind change how the
  rows compare -- the sort in force is redone with them. They were fields written straight, read
  only by the next click on a header. }
procedure TTyCustomStringGrid.ReapplySort;
begin
  if [csLoading, csDestroying] * ComponentState <> [] then Exit;
  if Length(FSortKeys) = 0 then
  begin
    { #289: a grouped grid is sorted by its grouped columns whatever the user's keys are,
      and its groups are cut with the same comparison -- both change with it }
    if Length(FGroupCols) > 0 then
    begin
      InvalidateOrder;
      UpdateScrollBars;
      Invalidate;
    end;
    Exit;
  end;
  EndEdit(True);
  InvalidateOrder;
  EnsureOrder;
  if CanSortPhysically then
  begin
    ApplyOrderToData;
    EnsureOrder;
  end;
  UpdateScrollBars;
  Invalidate;
end;

procedure TTyCustomStringGrid.ColumnSortKindChanged(ACol: Integer);
var
  i: Integer;
begin
  for i := 0 to High(FSortKeys) do
    if FSortKeys[i].Col = ACol then
    begin
      ReapplySort;
      Exit;
    end;
  if IsGroupColumn(ACol) then    { 分组列也按它排 }
  begin
    InvalidateOrder;
    Invalidate;
  end;
end;

procedure TTyCustomStringGrid.SetSortKind(AValue: TTyGridSortKind);
begin
  if FSortKind = AValue then Exit;
  FSortKind := AValue;
  ReapplySort;
end;

procedure TTyCustomStringGrid.SetBlanksPosition(AValue: TTyGridBlanksPosition);
begin
  if FBlanksPosition = AValue then Exit;
  FBlanksPosition := AValue;
  ReapplySort;
end;

procedure TTyCustomStringGrid.SetSortIgnoreCase(AValue: Boolean);
begin
  if FSortIgnoreCase = AValue then Exit;
  FSortIgnoreCase := AValue;
  ReapplySort;
end;

{ 只种下排序键,不立即排:窗体刚读进来时多半还没有行(SortByColumn 遇到空表会把排序清掉),
  行和格子到了之后重建显示序时按它排。 }
procedure TTyCustomStringGrid.SeedSort(ACol: Integer; ADir: TTySortDirection);
begin
  if (ACol < 0) or (ACol >= Header.Columns.Count) then Exit;
  SetLength(FSortKeys, 1);
  FSortKeys[0].Col := ACol;
  FSortKeys[0].Dir := ADir;
  FSortCol := ACol;
  FSortDir := ADir;
  InvalidateOrder;
end;

procedure TTyCustomStringGrid.ShowSortInHeader(ACol: Integer; ADir: TTySortDirection);
begin
  Inc(FHeaderSortSync);
  try
    Header.SortColumn := ACol;
    if ACol <> NoColumn then Header.SortDirection := ADir;
  finally
    Dec(FHeaderSortSync);
  end;
end;





function TTyCustomStringGrid.RowHeightOf(ARow: Integer): Integer;
begin
  { 优先级:**显式存储 > 回调 > 默认**。
    显式的最高,是因为它来自用户的直接动作(拖分隔线 / AutoFitRow),
    而回调是宿主给的通用规则 —— 直接动作压过通用规则。 }
  Result := RowHeights[ARow];
  if Result > 0 then Exit;

  Result := DefaultRowHeight;
  if Assigned(FOnGetRowHeight) then FOnGetRowHeight(Self, ARow, Result);
  if Result < 1 then Result := 1;
end;

procedure TTyCustomStringGrid.InvalidateRowMetrics;
begin
  FRowTopsValid := False;
end;

function TTyCustomStringGrid.RowTops: TTyIntArray;
var
  pos, n, acc, dataRow: Integer;
begin
  { 既没有回调、也没有任何显式行高 = 全表等高 —— 返回空数组,几何层走整除快路径,
    百万行时省下一个百万项的数组。**显式行高也要算进来**,否则拖出来的行高
    在几何层根本不生效(只改了存储、行还是老样子)。 }
  if not Assigned(FOnGetRowHeight) and not HasExplicitRowHeights then Exit(nil);

  n := DisplayRowCount;
  if FRowTopsValid and (Length(FRowTopsCache) = n + 1) then Exit(FRowTopsCache);

  SetLength(FRowTopsCache, n + 1);
  acc := 0;
  for pos := 0 to n - 1 do
  begin
    FRowTopsCache[pos] := acc;
    dataRow := DisplayToData(pos);
    { 分组行(dataRow < 0)按默认行高;它不是数据行,问宿主要行高没有意义。 }
    if dataRow >= 0 then
      Inc(acc, ScaleI(RowHeightOf(dataRow)))
    else
      Inc(acc, ScaleI(DefaultRowHeight));
  end;
  FRowTopsCache[n] := acc;
  FRowTopsValid := True;
  Result := FRowTopsCache;
end;

{ 色块:把 '#RRGGBB' 画成一小块颜色,而不是把那串字显示出来。
  解析不出颜色时什么都不画(留空格),不要退回去显示原文 ——
  那样一列里会混着色块和乱码,比统一留空更难看懂。 }
{ 一块纯色填充。本单元里"画一根线/一个色块"要的都是这个,
  从前每处各自 Default(TTyFill) + 两行赋值 —— 抄三遍就该收成函数。 }
function TySolidFill(AColor: TTyColor): TTyFill;
begin
  Result := Default(TTyFill);
  Result.Kind := tfkSolid;
  Result.Color := AColor;
end;

procedure TTyCustomStringGrid.RenderHyperlinkCell(P: TTyPainter; ACol, ARow: Integer;
  const AFrame: TTyStyleSet);
var
  r, rr, line: TRect;
  ap: TTyGridCellAppearance;
  txt: string;
  tw: TSize;
  pos: Integer;
begin
  r := CellVisibleRect(ACol, ARow);
  if IsRectEmpty(r) then Exit;
  txt := GetCellText(ACol, ARow);
  if Trim(txt) = '' then Exit;

  pos := DataToDisplay(ARow);
  if pos < 0 then Exit;              { 被筛掉/折起来的行没有显示位置 }
  ap := CellAppearance(ACol, ARow, pos, AFrame);
  tw := P.MeasureText(txt, ap.FontName, ap.FontSize, ap.FontWeight);
  if tw.cx <= 0 then Exit;

  { 下划线画在文字底下一点点,宽度按**量出来的文字宽**,不是整个格宽 ——
    整格宽的下划线看起来像一条分隔线,不像链接。 }
  rr := ToReadingRect(r);
  line := Rect(rr.Left + ScaleI(4), 0, rr.Left + ScaleI(4) + tw.cx, 0);
  if line.Right > rr.Right then line.Right := rr.Right;
  line := ToScreenRect(line);
  line.Top := (r.Top + r.Bottom) div 2 + tw.cy div 2;
  line.Bottom := line.Top + ScaleI(1);
  if (line.Right <= line.Left) or (line.Bottom > r.Bottom) then Exit;
  P.FillBackground(line, TySolidFill(ap.TextColor), 0);
end;

procedure TTyCustomStringGrid.RenderCommentMark(P: TTyPainter; ACol, ARow: Integer;
  const AFrame: TTyStyleSet);
var
  mark, vis: TRect;
  st: TTyStyleSet;
  ink: TTyColor;
  i: Integer;
  bar: TRect;
begin
  mark := CommentMarkRect(ACol, ARow);
  if IsRectEmpty(mark) then Exit;
  { 标记也得受可见矩形约束 —— 否则冻结带边上会画到别人身上。 }
  vis := CellVisibleRect(ACol, ARow);
  if not IntersectRect(mark, mark, vis) then Exit;

  st := ActiveController.Model.ResolveStyle('TyGridCommentMark', StyleClass, []);
  if tpTextColor in st.Present then ink := st.TextColor
  else ink := AFrame.TextColor;

  { 右上角的小三角:一行比一行短的横杠堆出来。
    (画布没有多边形填充原语,用横杠堆是本库里画三角的既有做法。) }
  for i := 0 to (mark.Bottom - mark.Top) - 1 do
  begin
    bar := Rect(mark.Left + i, mark.Top + i, mark.Right, mark.Top + i + 1);
    if bar.Right <= bar.Left then Break;
    P.FillBackground(bar, TySolidFill(ink), 0);
  end;
end;

procedure TTyCustomStringGrid.RenderPickListArrow(P: TTyPainter; ACol, ARow: Integer;
  const AFrame: TTyStyleSet);
var
  r, rr, tg: TRect;
  sz: Integer;
begin
  { 正在编辑这一格时不画 —— 编辑器自己带箭头,两个叠着难看。 }
  if FEditing and (ACol = FEditCol) and (ARow = FEditRow) then Exit;
  r := CellVisibleRect(ACol, ARow);
  if IsRectEmpty(r) then Exit;

  sz := ScaleI(8);
  if sz > (r.Bottom - r.Top) then sz := r.Bottom - r.Top;
  if (sz <= 0) or (r.Right - r.Left < sz + ScaleI(4)) then Exit;
  { 箭头贴在格子的**尾缘**。格内槽位一律"在格子的阅读空间里算好再整块反射",
    这一条在本单元里出现十来次,写法相同才不会漏掉其中一处。 }
  rr := ToReadingRect(r);
  tg := ToScreenRect(Rect(rr.Right - sz - ScaleI(3), (r.Top + r.Bottom - sz) div 2,
             rr.Right - ScaleI(3), (r.Top + r.Bottom + sz) div 2));
  { 这是下拉标记:和下拉字段同一个 V(大小、墨色、--glyph-dropdown 覆盖都一样)。 }
  TyDrawDropChevron(P, ActiveController, tg, AFrame.TextColor);
end;

procedure TTyCustomStringGrid.RenderColorCell(P: TTyPainter; ACol, ARow: Integer;
  const AFrame: TTyStyleSet);
var
  r, sw: TRect;
  c: TTyColor;
  txt: string;
  pad: Integer;
  fill: TTyFill;
begin
  r := CellVisibleRect(ACol, ARow);
  if IsRectEmpty(r) then Exit;
  txt := Trim(GetCellText(ACol, ARow));
  if txt = '' then Exit;

  { 走与 gekColor 编辑器同一个解析器 —— 显示侧和编辑侧对"什么算颜色"必须同口径。 }
  c := TyParseColor(txt);

  pad := ScaleI(4);
  sw := Rect(r.Left + pad, r.Top + pad, r.Right - pad, r.Bottom - pad);
  if (sw.Right <= sw.Left) or (sw.Bottom <= sw.Top) then Exit;

  fill := Default(TTyFill);
  fill.Kind := tfkSolid;
  fill.Color := c;
  { 圆角半径是逻辑像素,画家自己缩放;传 ScaleI(2) 就缩放了两次。 }
  P.FillBackground(sw, fill, 2, True);
  { 描一圈边,免得浅色块在浅色底上看不见边界。 }
  P.StrokeBorder(sw, 2, 1, AFrame.BorderColor);
end;

procedure TTyCustomStringGrid.RenderImageCell(P: TTyPainter; ACol, ARow: Integer;
  const AFrame: TTyStyleSet);
var
  r: TRect;
  idx, sz, cx, cy, pos: Integer;
  ink: TTyColor;
begin
  if FImages = nil then Exit;
  r := CellVisibleRect(ACol, ARow);
  if IsRectEmpty(r) then Exit;
  idx := StrToIntDef(Trim(GetCellText(ACol, ARow)), -1);
  if (idx < 0) or (idx >= TyImageCount(FImages)) then Exit;
  { The ink this cell's text would have, for a font glyph of our own list. }
  ink := TyGlyphColorDefault;
  pos := DataToDisplay(ARow);
  if pos >= 0 then ink := CellAppearance(ACol, ARow, pos, AFrame).TextColor;

  sz := ScaleI(16);
  if sz > (r.Bottom - r.Top) - ScaleI(2) then sz := (r.Bottom - r.Top) - ScaleI(2);
  if sz > (r.Right - r.Left) - ScaleI(2) then sz := (r.Right - r.Left) - ScaleI(2);
  if sz <= 0 then Exit;
  cx := (r.Left + r.Right) div 2;
  cy := (r.Top + r.Bottom) div 2;
  TyBlitImageScaled(P, FImages, idx, cx - sz div 2, cy - sz div 2, sz, False, ink);
end;

{ ---- 单元格图形 ----------------------------------------------------------- }

function TTyCustomStringGrid.CellDisplayOf(ACol, ARow: Integer): TTyGridCellDisplay;
begin
  Result := CellDisplayFor(ACol, ARow);
end;

function TTyCustomStringGrid.IsActiveCell(ACol, ARow: Integer): Boolean;
begin
  { #346: while a group row has the cursor, the data row Row keeps is not the cursor's }
  Result := (ACol = FCol) and (ARow = FRow) and not FGroupFocused;
end;

function TTyCustomStringGrid.IsActiveRow(ARow: Integer): Boolean;
begin
  Result := (ARow = FRow) and not FGroupFocused;    { #346 }
end;

{ goEditing = not ReadOnly。**直接读写 FReadOnly** 而不是走属性:
  ReadOnly 的 setter 就是字段(声明处 `write FReadOnly`),绕一圈没有区别,
  而写成 `ReadOnly := ...` 会让人以为那边还有别的动作。 }
function TTyCustomStringGrid.GetOptEditing: Boolean;
begin
  Result := not FReadOnly;
end;

procedure TTyCustomStringGrid.SetOptEditing(AValue: Boolean);
begin
  SetReadOnly(not AValue);
end;

procedure TTyCustomStringGrid.SetReadOnly(AValue: Boolean);
begin
  if FReadOnly = AValue then Exit;
  FReadOnly := AValue;
  { #140: an editor open when the grid turns read-only closes without writing -- its commit
    went on writing into the read-only grid. }
  if FReadOnly and FEditing then EndEdit(False);
  Invalidate;   // the fill handle goes with it
  if not FReadOnly then ShowAlwaysShownEditor(False);   { #462 }
end;

function TTyCustomStringGrid.GetOptRowSelect: Boolean;
begin
  Result := FSelectionMode = gsmRow;
end;

{ 三态压两态的那一半。**只在 SetOptions 判定"这一位真的翻了"之后才会被调到** ——
  所以 gsmColumn 走不到这里,不会被压成 gsmCell。要是哪天有人直接调这个方法,
  行为仍然是明确的:开 = gsmRow,关 = gsmCell。 }
procedure TTyCustomStringGrid.SetOptRowSelect(AValue: Boolean);
begin
  if AValue then SetSelectionMode(gsmRow) else SetSelectionMode(gsmCell);
end;

{ goScrollKeepVisible:视口刚挪完,把光标拖回可见范围里。

  **不能走 MoveCursor** —— 它尾巴上那句 ScrollIntoView 会立刻把视口拽回光标
  原来的位置,于是滚动条一放手画面就弹回去,看起来像滚不动。所以这里直接
  改 FCol/FRow 再重锚,跳过滚动那一步。 }
procedure TTyCustomStringGrid.KeepCursorVisible;
var
  M: TTyGridMetrics;
  firstRow, lastRow, pos, d, lc, vc, newCol, newRow: Integer;
begin
  if (Header.Columns.Count = 0) or (RowCount = 0) then Exit;
  if FGroupFocused then Exit;    { #346: a group row is no cell to pull into view }
  newCol := FCol;
  newRow := FRow;

  M := GridMetrics;
  { 纵向:可见的**显示位置**区间。用显示序而不是数据行 —— 排序/过滤之后
    数据行号与屏幕位置根本不是一回事。 }
  if TyGridVisibleRows(M, firstRow, lastRow) then
  begin
    pos := DataToDisplay(FRow);
    { pos < 0 = 光标那一行被筛掉了。这时候没有"把它拉进视口"这回事,别动。 }
    if pos >= 0 then
    begin
      if pos < firstRow then pos := firstRow
      else if pos > lastRow then pos := lastRow;
      d := DisplayToData(pos);
      if d >= 0 then newRow := d;    { 组标题行的 DisplayToData 是负的,跳过 }
    end;
  end;

  { 横向:冻结列永远可见,所以只在光标落在可滚动区时才管。 }
  if FCol >= FFixedCols then
  begin
    { 前后按**屏幕次序**比(#111):拖过列之后,下标大的未必站在右边。 }
    lc := ColumnPlace(GetLeftCol);
    vc := VisibleColCount;
    if vc < 1 then vc := 1;
    if ColumnPlace(FCol) < lc then newCol := ColumnAtPlace(lc)
    else if ColumnPlace(FCol) > lc + vc - 1 then
      newCol := ColumnAtPlace(Min(lc + vc - 1, Header.Columns.Count - 1));
    if (newCol < FFixedCols) and (FFixedCols < Header.Columns.Count) then
      newCol := ColumnAtPlace(FFixedCols);
  end;

  if (newCol = FCol) and (newRow = FRow) then Exit;
  FCol := newCol;
  FRow := newRow;
  if not FExtendingSelection then AnchorSelection;
  SelectionChanged;
end;

function TTyCustomStringGrid.FAttrs2Find(ACol, ARow: Integer): TTyGridCellAttr;
begin
  { 同上:逐格属性是稀疏的例外,常态不该为它建字符串。 }
  if FAttrs.IsEmpty then Exit(nil);
  Result := FAttrs.Find(CellKey(ACol, ARow));
end;

function TTyCustomStringGrid.GetCellColor(ACol, ARow: Integer): TTyColor;
var a: TTyGridCellAttr;
begin
  Result := TyColorNone;
  a := FAttrs.Find(CellKey(ACol, ARow));
  if (a <> nil) and a.HasBackground then Result := a.Background;
end;

procedure TTyCustomStringGrid.SetCellColor(ACol, ARow: Integer; AValue: TTyColor);
var
  k: string;
  a: TTyGridCellAttr;
begin
  k := CellKey(ACol, ARow);
  if AValue = TyColorNone then
  begin
    a := FAttrs.Find(k);
    if (a = nil) or (not a.HasBackground) then Exit;   { 本来就没有 —— 不是一次改动 }
    a := FAttrs.Mutate(k);
    a.HasBackground := False;
    FAttrs.DropIfDefault(k);
  end
  else
  begin
    { **设成它已经是的那个值 = 不是一次改动。**
      Ensure 会发"即将改动"通知,而记录点在那儿 —— 不先挡一下的话
      同色再设一次也压一条空记录:Ctrl+Z 按下去没反应,
      更糟的是那条空记录把重做链清掉了。`SetCells` 一直有这道保护。 }
    if GetCellColor(ACol, ARow) = AValue then Exit;
    a := FAttrs.Ensure(k);
    if a = nil then Exit;
    a.HasBackground := True;
    a.Background := AValue;
  end;
  Invalidate;
end;

function TTyCustomStringGrid.GetCellTextColor(ACol, ARow: Integer): TTyColor;
var a: TTyGridCellAttr;
begin
  Result := TyColorNone;
  a := FAttrs.Find(CellKey(ACol, ARow));
  if (a <> nil) and a.HasTextColor then Result := a.TextColor;
end;

procedure TTyCustomStringGrid.SetCellTextColor(ACol, ARow: Integer; AValue: TTyColor);
var
  k: string;
  a: TTyGridCellAttr;
begin
  k := CellKey(ACol, ARow);
  if AValue = TyColorNone then
  begin
    a := FAttrs.Find(k);
    if (a = nil) or (not a.HasTextColor) then Exit;
    a := FAttrs.Mutate(k);
    a.HasTextColor := False;
    FAttrs.DropIfDefault(k);
  end
  else
  begin
    if GetCellTextColor(ACol, ARow) = AValue then Exit;   { 见 SetCellColor }
    a := FAttrs.Ensure(k);
    if a = nil then Exit;
    a.HasTextColor := True;
    a.TextColor := AValue;
  end;
  Invalidate;
end;

procedure TTyCustomStringGrid.SetRowColor(ARow: Integer; AColor: TTyColor);
var
  j: Integer;
begin
  if (ARow < 0) or (ARow >= RowCount) then Exit;
  { 整行上色 = 一条撤销记录(与 SetSelectionColor 同一条规矩)。 }
  BeginUpdate;
  try
    for j := 0 to Header.Columns.Count - 1 do
      CellColors[j, ARow] := AColor;
  finally
    EndUpdate;
  end;
end;

function TTyCustomStringGrid.GetCellReadOnly(ACol, ARow: Integer): Boolean;
var a: TTyGridCellAttr;
begin
  Result := False;
  { 没有任何逐格属性时直接走人 —— 连 CellKey 那个临时字符串都别建。
    这条在渲染路径上每格都要走(EditorKindFor → ShouldDrawCellText)。 }
  if FAttrs.IsEmpty then Exit;
  a := FAttrs.Find(CellKey(ACol, ARow));
  if a <> nil then Result := a.ReadOnly;
end;

procedure TTyCustomStringGrid.SetCellReadOnly(ACol, ARow: Integer; AValue: Boolean);
var
  k: string;
  a: TTyGridCellAttr;
begin
  k := CellKey(ACol, ARow);
  if not AValue then
  begin
    a := FAttrs.Find(k);
    if (a = nil) or (not a.ReadOnly) then Exit;
    a := FAttrs.Mutate(k);
    a.ReadOnly := False;
    FAttrs.DropIfDefault(k);
  end
  else
  begin
    if GetCellReadOnly(ACol, ARow) then Exit;             { 见 SetCellColor }
    a := FAttrs.Ensure(k);
    if a = nil then Exit;
    a.ReadOnly := True;
  end;
end;

function TTyCustomStringGrid.CellDisplayFor(ACol, ARow: Integer): TTyGridCellDisplay;
var
  c: TTyGridColumn;
  a: TTyGridCellAttr;
begin
  { 优先级:**逐格 > 事件 > 列 > 网格默认** —— 与 EditorKindFor 同一条链,
    越具体的越晚被覆盖。逐格排在事件之上:显式为某一格设过的东西
    不该被一个逐格回调无差别地抹掉。 }
  Result := FDefaultCellDisplay;
  c := GridColumn(ACol);
  if (c <> nil) and c.UseCellDisplay then Result := c.CellDisplay;
  if Assigned(FOnGetCellDisplay) then FOnGetCellDisplay(Self, ACol, ARow, Result);
  if not FAttrs.IsEmpty then          { 见 GetCellReadOnly:空存储别建临时键 }
  begin
    a := FAttrs.Find(CellKey(ACol, ARow));
    if (a <> nil) and a.HasCellDisplay then Result := a.CellDisplay;
  end;
end;

procedure TTyCustomStringGrid.MouseLeave;
begin
  inherited MouseLeave;
  FHintCol := -1;
  FHintRow := -1;
  GiveHintBack;
end;

procedure TTyCustomStringGrid.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  hit: TTyGridHit;
  txt, cmt: string;
  h: Integer;
begin
  if FGestureRefused and (ssLeft in Shift) then Exit;   { the refused press is still held }
  { #345: a chip held: past 4 px it is dragged -- the marker shows where it would go, none
    outside the panel (it would ungroup) }
  if FChipPress >= 0 then
  begin
    if not FChipDragging and ((Abs(X - FChipPressX) >= ScaleI(4))
       or (Abs(Y - FChipPressY) >= ScaleI(4))) then
      FChipDragging := True;
    if FChipDragging then
    begin
      if (Y >= 0) and (Y < HeaderTopPx) then FPanelDropIndex := GroupPanelDropIndex(X)
      else FPanelDropIndex := -1;
      Invalidate;
    end;
    Exit;
  end;
  { #345: a header dragged up into the panel: the marker, and no column reordering meanwhile }
  if (FPanelDragCol >= 0) and (ssLeft in Shift) then
    if (Y >= 0) and (Y < HeaderTopPx) then
    begin
      FPanelDropIndex := GroupPanelDropIndex(X);
      FHeaderDragMoved := True;     { a drag, not a click: no sort when it is let go }
      Invalidate;
      Exit;
    end
    else if FPanelDropIndex >= 0 then
    begin
      FPanelDropIndex := -1;
      Invalidate;
    end;
  if FShowGroupPanel then
  begin
    h := GroupChipAt(X, Y);
    if h <> FChipHover then
    begin
      FChipHover := h;
      Invalidate;
    end;
  end;
  inherited MouseMove(Shift, X, Y);
  if not IsEnabled then Exit;

  { 正在拖填充柄:只记目标行,松开才真正填 ——
    拖过程中就写数据的话,往回拖一格就再也退不回来了。 }
  if FFillDragging then
  begin
    hit := CellAt(X, Y);
    if hit.Part = ghpCell then
    begin
      FFillToCol := hit.Col;
      FFillToRow := hit.Row;
      Invalidate;
    end;
    Exit;
  end;

  { 按住左键在格上移动 = 拖选,这是**扩选**手势:只挪光标、不动锚点,
    活动矩形因此从按下那一格一直拉到这里。
    (MoveCursor 默认会重锚 —— 见它那里的说明 —— 所以这里要显式声明在扩选。)
    放在 hint 那段之前:拖选期间不该再弹提示。 }
  if ssLeft in Shift then
  begin
    { 拖选只认**从单元格按下**的那次按住(FCellPress)。按在列头、分隔线、行头槽上
      再滑进正文的不是拖选 —— 那是改宽、拖列、拖行,正文的格子只是被路过。
      从前这里只看 ssLeft,于是拖列宽时指针一进正文就把一大片格子选上了。
      不管是不是拖选,按住期间都不弹提示,所以 Exit 在外面。 }
    if FCellPress then
    begin
      hit := CellAt(X, Y);
      if (hit.Part = ghpCell) and ((hit.Col <> FCol) or (hit.Row <> FRow)) then
      begin
        { goRangeSelect 关掉时拖动仍然移动光标(那是"点着走"的手感,
          LCL 也如此),只是不再把选区拉长 —— 选区始终收在当前格。 }
        FExtendingSelection := goRangeSelect in Options;
        try
          MoveCursor(hit.Col, hit.Row);
        finally
          FExtendingSelection := False;
        end;
        SelectionChanged;
      end;
    end;
    Exit;
  end;

  { goCellHints 是总闸。关掉时还要把**已经挂上**的那条提示摘掉,
    否则鼠标停在某格上时关掉开关,那条提示会一直悬在那儿。 }
  if not (goCellHints in Options) then
  begin
    if (FHintCol <> -1) or (FHintRow <> -1) then
    begin
      FHintCol := -1;
      FHintRow := -1;
      GiveHintBack;
    end;
    Exit;
  end;

  { 批注也要出提示,所以**不能**因为没挂 OnGetCellHint 就走人 ——
    那样批注在没挂钩子的表上永远显示不出来(存了却看不见 = 等于没存)。
    goTruncCellHints 是第三个来源(放不下的文字用全文当提示),
    所以它也算"有理由继续往下走"。 }
  if (not Assigned(FOnGetCellHint)) and (not FHasComments)
     and not (goTruncCellHints in Options) then Exit;

  hit := CellAt(X, Y);
  if hit.Part <> ghpCell then
  begin
    if (FHintCol <> -1) or (FHintRow <> -1) then
    begin
      FHintCol := -1;
      FHintRow := -1;
      GiveHintBack;
    end;
    Exit;
  end;

  { 只在**换格**时才问宿主 —— 否则鼠标每动一像素都要回调一次。 }
  if (hit.Col = FHintCol) and (hit.Row = FHintRow) then Exit;
  FHintCol := hit.Col;
  FHintRow := hit.Row;
  { 三层,由弱到强:截断全文 → 批注 → 宿主钩子。宿主永远是最具体的那一层
    (与别处的优先级同向),截断全文最弱 —— 它只是"没有别的可说时"的兜底。 }
  txt := '';
  if goTruncCellHints in Options then txt := TruncatedCellHint(hit.Col, hit.Row);
  cmt := GetCellComment(hit.Col, hit.Row);
  if cmt <> '' then txt := cmt;
  if Assigned(FOnGetCellHint) then FOnGetCellHint(Self, hit.Col, hit.Row, txt);
  LendCellHint(txt);
end;

procedure TTyCustomStringGrid.LendCellHint(const AText: string);
begin
  if AText = '' then
  begin
    GiveHintBack;   // no cell hint: the grid's own shows, as in LCL
    Exit;
  end;
  if not FHintLent then
  begin
    FOwnHint := Hint;
    FOwnShowHint := ShowHint;
    FOwnParentShowHint := ParentShowHint;
    FHintLent := True;
  end;
  Hint := AText;
  ShowHint := True;
end;

procedure TTyCustomStringGrid.GiveHintBack;
begin
  if not FHintLent then Exit;
  FHintLent := False;
  Hint := FOwnHint;
  ShowHint := FOwnShowHint;
  ParentShowHint := FOwnParentShowHint;   // ShowHint := took it off
end;

{ goTruncCellHints:这一格的文字放得下就答空串,放不下就答**全文**。

  **现量,不在绘制时记账。** 绘制那条路一帧要走几百格,给每格记一位
  "截没截断"要么多一张随时可能与实际不同步的表,要么把这一位塞进文字位图
  缓存的键里(那会让缓存命中率掉一半)。而这里一次只问一格、只在**换格**时问
  (上面那道 FHintCol/FHintRow 闸),量一次的代价可以忽略。

  量的口径与绘制**同一个函数**(TyGridEllipsisFit),所以"提示说放不下"
  与"屏幕上真的加了…"不可能对不上 —— 这正是自己另写一遍宽度比较会踩的坑。 }
function TTyCustomStringGrid.TruncatedCellHint(ACol, ARow: Integer): string;
var
  bmp: TBGRABitmap;
  { 不叫 cellS —— Pascal 不分大小写,那个名字与 TTyStringGrid.Cells 属性同名,
    编译器直接报 "Duplicate identifier Cells"。 }
  cellSty: TTyStyleSet;
  ap: TTyGridCellAppearance;
  M: TTyGridMetrics;
  cell, textR: TRect;
  w, pos: Integer;
  full: string;
begin
  Result := '';
  full := DisplayCellText(ACol, ARow);
  if full = '' then Exit;

  { WordWrap 逐格可被 OnGetCellWordWrap 改写,所以必须问 CellAppearance,
    不能只看网格的 FWordWrap。换行的格放不下就往下一行走,没有"截断"这回事。 }
  pos := DataToDisplay(ARow);
  if pos < 0 then Exit;                     { 被筛掉的行不在屏幕上 }
  { 传 CurrentStyle 而不是自己现解析一次 'TyGrid' —— 绘制那条路
    (RenderTo:`AFrame := CurrentStyle`)喂给 CellAppearance 的就是它。
    换一个来源就等于换一套字体,量出来的宽度会与屏幕上的不是一回事。 }
  ap := CellAppearance(ACol, ARow, pos, CurrentStyle);
  if ap.WordWrap then Exit;

  { **宽度预算与 RenderCells 逐字算同一份**:让开格线 → 减主题左右内边距 →
    树形列再减缩进。少减一项就会出现"提示说放得下、屏幕上却带着…"。 }
  M := GridMetrics;
  cell := TyGridCellContentRect(CellRect(ACol, ARow), M);
  cellSty := GridPart('TyGridCell', []);
  textR := ToReadingRect(cell);
  textR := Rect(textR.Left + ScaleI(cellSty.Padding.Left), cell.Top,
                textR.Right - ScaleI(cellSty.Padding.Right), cell.Bottom);
  if (FTreeColumn >= 0) and (ACol = FTreeColumn) then
    Inc(textR.Left, TreeContentLeft(ACol, ARow));
  w := textR.Right - textR.Left;
  if w <= 0 then Exit;

  { 1x1 的临时位图只用来量文字 —— 与 AutoFitColumn 同一个手法。 }
  bmp := TBGRABitmap.Create(1, 1);
  try
    TyConfigureTextFont(bmp, ap.FontName, ap.FontSize, ap.FontWeight, Dpi);
    if TyGridEllipsisFit(bmp, full, w) <> full then Result := full;
  finally
    bmp.Free;
  end;
end;

{ 链接格的文字色从 TyGridHyperlink 取 —— 不硬编码蓝色。
  主题没定义这个键时退回强调色的常规解析(base 层会垫底,见主题回退机制)。 }
{ 链接格换文字色。放在 CellAppearance 而不是绘制处:那样连宿主的
  OnGetCellStyle 都还能再压过它 —— 优先级链就一条,不另开分支。 }
function TTyCustomStringGrid.CellAppearance(ACol, ARow, ADisplayPos: Integer;
  const AFrame: TTyStyleSet): TTyGridCellAppearance;
var
  ink: TTyColor;
begin
  Result := inherited CellAppearance(ACol, ARow, ADisplayPos, AFrame);
  { 选中的链接格同样用选区的文字色:链接色多半就是强调色,落在强调色的选区底上看不见。 }
  if (CellDisplayFor(ACol, ARow) = gcdHyperlink)
     and not SelectionInk(ACol, ARow, Result, ink) then
    Result.TextColor := HyperlinkTextColor(Result.TextColor);
end;

function TTyCustomStringGrid.SelectionFillStyle: TTyStyleSet;
begin
  if FHideSelectionWhenInactive and (not SelectionIsActive) then
    Result := GridPartPlain('TyGridCellSelectedInactive', [])
  else
    Result := GridPartPlain('TyGridCell', [tysSelected]);
end;

{ #60. The selection always holds the cursor cell, and its fill went over that cell with the
  rest, after the cell backgrounds -- TyGridActiveCell's included. With an opaque fill (the
  shipped themes have one) a row-select grid showed a band and no cursor, while Left/Right, F2
  and typing went on working on a cell nobody could see. So whenever the selection holds more
  than the cursor cell -- a row or column band, a dragged range, cells gathered with Ctrl -- the
  cursor cell takes no selection layer and keeps its own background and ink. A selection that
  IS the cursor cell is painted as the selection: there is nothing to tell apart. Off with
  ShowFocusCell, like the focus background itself. }
function TTyCustomStringGrid.CursorStandsOut(ACol, ARow: Integer): Boolean;
var
  r: TRect;
begin
  Result := False;
  if not FShowFocusCell or not IsActiveCell(ACol, ARow) then Exit;
  if Length(FSelRects) > 0 then Exit(True);
  r := ActiveSelectionRect;
  case FSelectionMode of
    gsmRow:    Result := (r.Bottom > r.Top) or (Header.Columns.Count > 1);
    gsmColumn: Result := (r.Right > r.Left) or (DisplayRowCount > 1);
  else         Result := (r.Bottom > r.Top) or (r.Right > r.Left);
  end;
end;

function TTyCustomStringGrid.SelectionInk(ACol, ARow: Integer;
  const AAppearance: TTyGridCellAppearance; out AInk: TTyColor): Boolean;
var
  selS: TTyStyleSet;
begin
  AInk := AAppearance.TextColor;
  Result := False;
  { 用户给这一格上了底色的,选区只盖一层半透明的标记(RenderCells),格子自己的颜色
    还透得出来 —— 文字也保持它自己的。 }
  if AAppearance.HasExplicitBackground then Exit;
  if not IsCellSelected(ACol, ARow) then Exit;
  if CursorStandsOut(ACol, ARow) then Exit;   { #60: no selection layer, so its own ink }
  selS := SelectionFillStyle;
  { 没有选区底色就没有可配的文字色:主题没定义就什么都不换。 }
  if not ((tpBackground in selS.Present) and (tpTextColor in selS.Present)) then Exit;
  AInk := selS.TextColor;
  Result := True;
end;

function TTyCustomStringGrid.HoverIsHyperlink(X, Y: Integer): Boolean;
var hit: TTyGridHit;
begin
  hit := CellAt(X, Y);
  Result := (hit.Part = ghpCell) and (hit.Col >= 0) and (hit.Row >= 0)
        and (CellDisplayFor(hit.Col, hit.Row) = gcdHyperlink);
end;

function TTyCustomStringGrid.HyperlinkTextColor(const AFallback: TTyColor): TTyColor;
var st: TTyStyleSet;
begin
  st := ActiveController.Model.ResolveStyle('TyGridHyperlink', StyleClass, []);
  if tpTextColor in st.Present then Result := st.TextColor
  else Result := AFallback;
end;

function TTyCustomStringGrid.DisplayCellText(ACol, ARow: Integer): string;
begin
  { #358: a tree's parent row draws its descendants' subtotal (TreeSubtotals = gtsOnParent) in
    a column with an aggregate -- the drawn text only: the value, which an edit, an export and
    a sort read, is the cell's. OnGetFormat formats a value, so not this. }
  if ShowsSubtotalOnParent(ACol, ARow) then Exit(NodeSubtotalText(ARow, ACol));
  Result := GetCellText(ACol, ARow);
  if Assigned(FOnGetFormat) then FOnGetFormat(Self, ACol, ARow, Result);
end;

function TTyCustomStringGrid.ShouldDrawCellText(ACol, ARow: Integer): Boolean;
begin
  { 链接格的文字仍走通用文字层(只有颜色和下划线是它自己的),
    所以它和 gcdText 一样要画字 —— 漏掉它就是一格空白。 }
  Result := (not IsCheckCell(ACol, ARow))   { #170 }
        and (CellDisplayFor(ACol, ARow) in [gcdText, gcdHyperlink]);
end;

function TTyCustomStringGrid.IsCheckCell(ACol, ARow: Integer): Boolean;
var
  k: TTyGridEditorKind;
  c: TTyGridColumn;
begin
  { #170:这一格**是不是**勾选格,与能不能改无关。EditorKindFor 把只读格答成
    gekNone(只读 = 不能编辑),画的时候就成了原文 '1'。这里同一条优先级链,
    只是不过只读那一关。 }
  k := FDefaultEditorKind;
  c := GridColumn(ACol);
  if (c <> nil) and c.UseEditorKind then k := c.EditorKind;
  if Assigned(FOnGetEditorKind) then FOnGetEditorKind(Self, ACol, ARow, k);
  Result := k = gekCheckBox;
end;

procedure TTyCustomStringGrid.RenderProgressCell(P: TTyPainter; ACol, ARow: Integer;
  const AFrame: TTyStyleSet);
var
  r, bar, fill: TRect;
  pct: Double;
  trackS, fillS: TTyStyleSet;
begin
  r := CellVisibleRect(ACol, ARow);
  if IsRectEmpty(r) then Exit;
  pct := StrToFloatDef(Trim(GetCellText(ACol, ARow)), NaN);
  if IsNan(pct) then Exit;
  if pct < 0 then pct := 0;
  if pct > 100 then pct := 100;

  bar := Rect(r.Left + ScaleI(4), r.Top + ScaleI(5),
              r.Right - ScaleI(4), r.Bottom - ScaleI(5));
  if bar.Right <= bar.Left then Exit;

  { 网格自己的 token。此前误写成 'TyProgressBarFill'(真实的键叫 TyProgressFill),
    于是填充**从来没画过** —— 进度条永远是空槽,改值也没动静。 }
  trackS := ActiveController.Model.ResolveStyle('TyGridProgress', StyleClass, []);
  fillS  := ActiveController.Model.ResolveStyle('TyGridProgressFill', StyleClass, []);
  if tpBackground in trackS.Present then
    P.FillBackground(bar, trackS.Background, TyEffectiveCorners(trackS));

  { 填充从**阅读起点**长出去,不是从左边长。在阅读空间里算完再反射回来 ——
    RTL 下 30% 的进度条应当是右边那 30% 被填满。 }
  fill := ToReadingRect(bar);
  fill.Right := fill.Left + Round((bar.Right - bar.Left) * pct / 100);
  fill := ToScreenRect(fill);
  if fill.Right > fill.Left then
  begin
    { 填充色取 TyProgressBarFill;主题没定义就不画填充(优雅退化,不自己发明颜色)。 }
    if tpBackground in fillS.Present then
      P.FillBackground(fill, fillS.Background, TyEffectiveCorners(trackS));
  end;
end;

{ 第 AStar 颗星(1-based)的矩形。**绘制与命中共用它** ——
  两边各算一套的话,"点第 3 颗给出第 2 颗"这种错早晚会出现。 }
procedure TTyCustomStringGrid.InvokeEllipsis(ACol, ARow: Integer);
var
  oldTxt, newTxt: string;
  accept: Boolean;
begin
  if not Assigned(FOnEllipsisClick) then Exit;
  if FReadOnly then Exit;
  if FEditing and not TryEndEdit(True) then begin RefocusEditor; Exit; end;   { 先把拦下的值改对,再谈省略号 }
  oldTxt := GetCellText(ACol, ARow);
  newTxt := oldTxt;
  accept := True;
  FOnEllipsisClick(Self, ACol, ARow, newTxt, accept);
  if not accept then Exit;
  if newTxt = oldTxt then Exit;
  { 写回照常走 OnCellEdited —— 省略号只是换了个"值从哪来",
    不该绕过宿主已有的校验。 }
  accept := True;
  if Assigned(FOnCellEdited) then
    FOnCellEdited(Self, ACol, ARow, oldTxt, newTxt, accept);
  if accept then SetEditText(ACol, ARow, newTxt);
end;

procedure TTyCustomStringGrid.SetRatingByPoint(ACol, ARow, X, Y: Integer);
var
  i: Integer;
begin
  if FReadOnly then Exit;
  if not CanEditCell(ACol, ARow) then Exit;   { #168:点星也是改这一格 }
  for i := 1 to TyGridRatingMax do
    if PtInRect(RatingStarRect(ACol, ARow, i), Point(X, Y)) then
    begin
      SetRatingValue(ACol, ARow, i);
      Exit;
    end;
end;

procedure TTyCustomStringGrid.SetRatingValue(ACol, ARow, AValue: Integer);
var
  oldTxt, newTxt: string;
  accept: Boolean;
begin
  if FReadOnly then Exit;
  if (AValue < 0) or (AValue > TyGridRatingMax) then Exit;
  oldTxt := GetCellText(ACol, ARow);
  newTxt := IntToStr(AValue);
  if newTxt = oldTxt then Exit;
  accept := True;
  if Assigned(FOnCellEdited) then
    FOnCellEdited(Self, ACol, ARow, oldTxt, newTxt, accept);
  if accept then
  begin
    SetEditText(ACol, ARow, newTxt);
    if Assigned(FOnRatingChange) then FOnRatingChange(Self, ACol, ARow, AValue);
  end;
end;

function TTyCustomStringGrid.RatingStarRect(ACol, ARow, AStar: Integer): TRect;
var
  r, rr: TRect;
  box, cy, x0, i: Integer;
begin
  Result := Rect(0, 0, 0, 0);
  if (AStar < 1) or (AStar > TyGridRatingMax) then Exit;
  r := CellVisibleRect(ACol, ARow);
  if IsRectEmpty(r) then Exit;

  box := ScaleI(12);
  cy := (r.Top + r.Bottom) div 2;
  { 星星从阅读起点排起。RenderRatingCell 画的就是本函数的返回值,
    SetRatingByPoint 命中的也是它 —— 一个来源,三个消费者。 }
  rr := ToReadingRect(r);
  x0 := rr.Left + ScaleI(4);
  i := AStar - 1;
  Result := Rect(x0 + i * (box + ScaleI(2)), cy - box div 2,
                 x0 + i * (box + ScaleI(2)) + box, cy - box div 2 + box);
  if Result.Right > rr.Right then Exit(Rect(0, 0, 0, 0));
  Result := ToScreenRect(Result);
end;

procedure TTyCustomStringGrid.RenderRatingCell(P: TTyPainter; ACol, ARow: Integer;
  const AFrame: TTyStyleSet);
var
  r, star: TRect;
  n, i, box, cy, x0: Integer;
  ink, emptyInk: TTyColor;
  rS, eS: TTyStyleSet;
begin
  r := CellVisibleRect(ACol, ARow);
  if IsRectEmpty(r) then Exit;
  { 空内容 / 非数值 → 0 分,仍然画 5 颗空星(那是可点的位置)。 }
  n := StrToIntDef(Trim(GetCellText(ACol, ARow)), 0);
  if n < 0 then n := 0;
  if n > TyGridRatingMax then n := TyGridRatingMax;

  rS := ActiveController.Model.ResolveStyle('TyGridRating', StyleClass, []);
  if tpTextColor in rS.Present then ink := rS.TextColor else ink := AFrame.TextColor;
  { 未评的那几颗用另一个键,主题里配成淡色 —— 只有把空星也画出来,
    用户才看得出"这里还能点到第 5 颗"。从前只画已评的 n 颗,
    等于把可点的位置藏起来了。 }
  eS := ActiveController.Model.ResolveStyle('TyGridRatingEmpty', StyleClass, []);
  if tpTextColor in eS.Present then emptyInk := eS.TextColor else emptyInk := ink;

  box := ScaleI(12);
  cy := (r.Top + r.Bottom) div 2;
  x0 := r.Left + ScaleI(4);
  for i := 0 to TyGridRatingMax - 1 do
  begin
    star := RatingStarRect(ACol, ARow, i + 1);
    if IsRectEmpty(star) then Break;
    { 实心 = 已评,空心 = 可点但未评。星形与评分控件共用 TTyPainter.StarPath。 }
    P.DrawStar(star, IfThen(i < n, ink, emptyInk), i < n);
  end;
end;

{ ---- 勾选框单元格 --------------------------------------------------------- }

{ 这一列的勾选词汇。列没设(或根本不是网格自己的列类)时两个都回空串,
  于是所有调用点自动退回内建的那套 —— 判空一次,别在四处各判一次。 }
procedure TTyCustomStringGrid.CheckWordsOf(ACol: Integer;
  out AChecked, AUnchecked: string);
var
  gc: TTyGridColumn;
begin
  AChecked := '';
  AUnchecked := '';
  { 局部变量刻意不叫 col —— TTyStringGrid 发布了 Col 属性,同名局部会遮蔽它。 }
  gc := GridColumn(ACol);
  if gc = nil then Exit;
  AChecked := gc.ValueChecked;
  AUnchecked := gc.ValueUnchecked;
end;

function TTyCustomStringGrid.CellChecked(ACol, ARow: Integer): Boolean;
var
  v, wc, wu, w: string;
begin
  v := LowerCase(Trim(GetCellText(ACol, ARow)));
  { 本列自己的词汇先说话 —— 'Y'/'N' 那种表里 'n' 落不进内建词表算是碰巧对了,
    而 ValueChecked='N' 这种(合法但少见的)配置只有问过列才答得对。 }
  CheckWordsOf(ACol, wc, wu);
  if (wc <> '') and (v = LowerCase(Trim(wc))) then Exit(True);
  if (wu <> '') and (v = LowerCase(Trim(wu))) then Exit(False);

  { 宽松识别:从 CSV/外部系统进来的真值写法五花八门,读的时候都认。 }
  Result := (v = '1') or (v = 'true') or (v = 'yes') or (v = 'y');
  { 再认一个本地化的真值写法(中文表里常见 '是')。哨兵 = **实时**读 resourcestring
    —— 不能读初始化时抓的拷贝,语言目录装载晚于单元初始化(见 TyGridCheckedWord
    声明处)。空的本地化词(显式 override 成空)不参与判定。 }
  if not Result then
  begin
    w := TyGridCheckedWord;
    if w = TyGridCheckedWordFollowRs then w := rsGridCheckedWord;
    if w <> '' then Result := v = LowerCase(w);
  end;
end;

function TTyCustomStringGrid.CellCheckState(ACol, ARow: Integer): TCheckBoxState;
var
  v, wc, wu: string;
begin
  { 读值宽松(与 CellChecked 同一条纪律:进来的写法五花八门,都认)。
    灰显认 '2' / 'grayed' / 'null' —— 三态最常见的三种外部表示。 }
  v := LowerCase(Trim(GetCellText(ACol, ARow)));
  { 本列词汇里的那两个词优先于灰显词表:一列真值写成 '2' 的表(评分/等级导出来的
    很常见)如果先撞上灰显判定,就永远读不出"勾上"。 }
  CheckWordsOf(ACol, wc, wu);
  if (wc <> '') and (v = LowerCase(Trim(wc))) then Exit(cbChecked);
  if (wu <> '') and (v = LowerCase(Trim(wu))) then Exit(cbUnchecked);
  if (v = '2') or (v = 'grayed') or (v = 'null') then Exit(cbGrayed);
  if CellChecked(ACol, ARow) then Exit(cbChecked);
  Result := cbUnchecked;
end;

function TTyCustomStringGrid.CanToggleCellCheck(ACol, ARow: Integer): Boolean;
begin
  Result := True;
end;

procedure TTyCustomStringGrid.ToggleCellChecked(ACol, ARow: Integer);
var
  accept: Boolean;
  oldTxt, newTxt, wordC, wordU: string;
begin
  if FReadOnly then Exit;

  { 宿主可以否决这一次切换("已锁定的行不许改")。 }
  accept := True;
  if Assigned(FOnCanToggleCheck) then FOnCanToggleCheck(Self, ACol, ARow, accept);
  if not accept then Exit;
  if not CanToggleCellCheck(ACol, ARow) then Exit;

  oldTxt := GetCellText(ACol, ARow);
  { 写回收敛成本列的词汇;列没定义就还是从前那套 '1'/'2'/''。
    从前这里**无条件**写 '1'/'',于是一张 'Y'/'N' 的表被点一下就多出个 '1' ——
    宿主的数据词汇被控件换掉了,而 OnCellEdited 的 ANewText 是 const,拦不住也改不回。
    循环顺序**照抄 TTyCheckBox.Click**(空→勾→灰→空),不另定义一套:
    同一个视觉部件在两处走不同的顺序是最容易被当成 bug 的那种不一致。 }
  CheckWordsOf(ACol, wordC, wordU);
  if wordC = '' then wordC := '1';
  if FAllowGrayed then
    case CellCheckState(ACol, ARow) of
      cbUnchecked: newTxt := wordC;
      { 灰显没有列词汇可用(LCL 那一对本来就只有两个词),仍写 '2'。 }
      cbChecked:   newTxt := '2';
      else         newTxt := wordU;
    end
  else
    if CellChecked(ACol, ARow) then newTxt := wordU else newTxt := wordC;
  accept := True;
  if Assigned(FOnCellEdited) then
    FOnCellEdited(Self, ACol, ARow, oldTxt, newTxt, accept);
  if accept then
  begin
    SetEditText(ACol, ARow, newTxt);
    { 切换成功了才通知 —— 让宿主不用自己再判一次有没有真的变。
      判据是"不等于**未勾的那个词**",不是"不等于空串":列词汇里未勾写成 'N' 时
      空串判法会把 'N' 当成勾上了。词汇没设时 wordU 就是 '',与从前一模一样
      (灰显的 '2' 仍报 True)。 }
    if Assigned(FOnCheckBoxChange) then
      FOnCheckBoxChange(Self, ACol, ARow, newTxt <> wordU);
  end;
end;

procedure TTyCustomStringGrid.ToggleCellColor(ACol, ARow: Integer);
var
  c: TTyColor;
  accept: Boolean;
  oldTxt, newTxt: string;
begin
  if FReadOnly then Exit;
  oldTxt := GetCellText(ACol, ARow);
  if oldTxt <> '' then c := TyParseColor(oldTxt) else c := TyRGB(255, 255, 255);
  if not TySelectColor(rsGridPickColor, c) then Exit;
  newTxt := TyColorToHex(c, False);
  accept := True;
  if Assigned(FOnCellEdited) then
    FOnCellEdited(Self, ACol, ARow, oldTxt, newTxt, accept);
  if accept then SetEditText(ACol, ARow, newTxt);
end;

{ 省略号按钮:贴在格的右缘,方形。与绘制同源 —— 画在哪就点在哪。 }
function TTyCustomStringGrid.EllipsisRect(ACol, ARow: Integer): TRect;
var
  r, rr: TRect;
  box: Integer;
begin
  Result := Rect(0, 0, 0, 0);
  if EditorKindFor(ACol, ARow) <> gekEllipsis then Exit;
  if not ShowsEllipsisButton(ACol, ARow) then Exit;   { #489 }
  r := CellVisibleRect(ACol, ARow);
  if IsRectEmpty(r) then Exit;
  box := (r.Bottom - r.Top) - ScaleI(4);
  if box > ScaleI(18) then box := ScaleI(18);
  if box <= 0 then Exit;
  if box > (r.Right - r.Left) - ScaleI(2) then Exit;
  rr := ToReadingRect(r);
  Result := ToScreenRect(Rect(rr.Right - box - ScaleI(2), (r.Top + r.Bottom - box) div 2,
                 rr.Right - ScaleI(2), (r.Top + r.Bottom - box) div 2 + box));
end;

{ 画省略号按钮。样式走 TyGridButton(与按钮单元格同一个键 —— 它们在视觉上
  本来就该是同一种东西),点在上面的态由 FPressedBtn 记。 }
function TTyCustomStringGrid.ShowsEllipsisButton(ACol, ARow: Integer): Boolean;
begin
  Result := True;
end;

function TTyCustomStringGrid.CellTextTrailingReserve(ACol, ARow: Integer): Integer;
var
  r: TRect;
begin
  Result := inherited CellTextTrailingReserve(ACol, ARow);
  if EditorKindFor(ACol, ARow) <> gekEllipsis then Exit;
  r := EllipsisRect(ACol, ARow);
  if not IsRectEmpty(r) then Result := Result + (r.Right - r.Left) + ScaleI(2);
end;

procedure TTyCustomStringGrid.RenderEllipsisCell(P: TTyPainter; ACol, ARow: Integer;
  const AFrame: TTyStyleSet);
var
  r: TRect;
  st: TTyStateSet;
  bS: TTyStyleSet;
  ink: TTyColor;
  bc, br: Integer;
begin
  r := EllipsisRect(ACol, ARow);
  if IsRectEmpty(r) then Exit;

  st := [];
  GetPressedButton(bc, br);
  if (ACol = bc) and (ARow = br) then Include(st, tysActive);

  bS := PartStyle('TyGridButton', StyleClass, st);
  if tpBackground in bS.Present then
    P.FillBackground(r, bS.Background, TyEffectiveCorners(bS), TyBorderVisible(bS));
  if TyBorderVisible(bS) then
    P.StrokeBorder(r, TyEffectiveCorners(bS), bS.BorderWidth, bS.BorderColor);
  if tpTextColor in bS.Present then ink := bS.TextColor else ink := AFrame.TextColor;
  DrawCellText(P, r, '...', bS.FontName, ResolveFontSize(bS), bS.FontWeight,
    ink, taCenter, tlCenter);
end;

function TTyCustomStringGrid.GetCellComment(ACol, ARow: Integer): string;
var a: TTyGridCellAttr;
begin
  Result := '';
  if FAttrs.IsEmpty then Exit;      { 见 GetCellReadOnly }
  a := FAttrs.Find(CellKey(ACol, ARow));
  if a <> nil then Result := a.Comment;
end;

procedure TTyCustomStringGrid.SetCellComment(ACol, ARow: Integer; const AValue: string);
var
  k: string;
  a: TTyGridCellAttr;
begin
  if GetCellComment(ACol, ARow) = AValue then Exit;
  k := CellKey(ACol, ARow);
  if AValue = '' then
  begin
    a := FAttrs.Mutate(k);          { Mutate 先发 Changing → 撤销记得住 }
    if a = nil then Exit;
    a.Comment := '';
    FAttrs.DropIfDefault(k);
  end
  else
  begin
    a := FAttrs.Ensure(k);
    if a = nil then Exit;
    a.Comment := AValue;
    FHasComments := True;   { 只增不减:删光批注后多问几次而已,不会画错 }
  end;
  Invalidate;
end;

function TTyCustomStringGrid.GetCellFontStyles(ACol, ARow: Integer): TFontStyles;
var a: TTyGridCellAttr;
begin
  Result := [];
  if FAttrs.IsEmpty then Exit;
  a := FAttrs.Find(CellKey(ACol, ARow));
  if (a <> nil) and a.HasFontStyle then Result := a.FontStyle;
end;

procedure TTyCustomStringGrid.SetCellFontStyles(ACol, ARow: Integer; AValue: TFontStyles);
var
  k: string;
  a: TTyGridCellAttr;
begin
  if GetCellFontStyles(ACol, ARow) = AValue then Exit;
  k := CellKey(ACol, ARow);
  if AValue = [] then
  begin
    a := FAttrs.Mutate(k);          { Mutate 先发 Changing → 撤销记得住 }
    if a = nil then Exit;
    a.HasFontStyle := False;
    a.FontStyle := [];
    FAttrs.DropIfDefault(k);
  end
  else
  begin
    a := FAttrs.Ensure(k);
    if a = nil then Exit;
    a.HasFontStyle := True;
    a.FontStyle := AValue;
  end;
  ResetCellStyleCache;
  InvalidateSurface;
  Invalidate;
end;

function TTyCustomStringGrid.GetCellDisplay(ACol, ARow: Integer): TTyGridCellDisplay;
var a: TTyGridCellAttr;
begin
  Result := gcdText;
  if FAttrs.IsEmpty then Exit;
  a := FAttrs.Find(CellKey(ACol, ARow));
  if (a <> nil) and a.HasCellDisplay then Result := a.CellDisplay;
end;

function TTyCustomStringGrid.GetObjects(ACol, ARow: Integer): TObject;
var a: TTyGridCellAttr;
begin
  Result := nil;
  if FAttrs.IsEmpty then Exit;      { 见 GetCellReadOnly:空存储别建临时键 }
  a := FAttrs.Find(CellKey(ACol, ARow));
  if a <> nil then Result := a.Obj;
end;

procedure TTyCustomStringGrid.SetObjects(ACol, ARow: Integer; AValue: TObject);
var
  k: string;
  a: TTyGridCellAttr;
begin
  CheckCellIndex(ACol, ARow);   { #140: as Cells[] }
  if GetObjects(ACol, ARow) = AValue then Exit;   { 见 SetCellColor }
  k := CellKey(ACol, ARow);
  if AValue = nil then
  begin
    a := FAttrs.Find(k);
    if a = nil then Exit;
    a.Obj := nil;
    FAttrs.DropIfDefault(k);        { 只剩空壳就还回去,别让稀疏存储攒垃圾 }
  end
  else
  begin
    { **EnsureQuiet,不是 Ensure。** 挂一个对象不是一次可撤销的改动
      (见 Objects[] 属性的说明),走 Ensure 就会在撤销栈上压一条带着
      宿主指针的记录。 }
    a := FAttrs.EnsureQuiet(k);
    if a = nil then Exit;
    a.Obj := AValue;
  end;
  { 对象槽不参与任何绘制 —— **不要** Invalidate:给十万行逐行挂对象
    就会变成十万次重画请求。 }
end;

{ ---- Cols[] / Rows[] ------------------------------------------------------- }

function TTyCustomStringGrid.ColsRowsView(var ACache: TStringList; AIsCol: Boolean;
  AIndex: Integer): TStrings;
var
  i: Integer;
  k: string;
begin
  if ACache = nil then
  begin
    ACache := TStringList.Create;
    ACache.Sorted := True;          { 二分查找;这里**只查不遍历**,见字段处说明 }
    ACache.Duplicates := dupIgnore;
    ACache.OwnsObjects := True;
  end;
  k := IntToStr(AIndex);
  i := ACache.IndexOf(k);
  if i >= 0 then Exit(TStrings(ACache.Objects[i]));

  Result := TTyGridStrings.Create(Self, AIsCol, AIndex);
  i := ACache.AddObject(k, Result);
  { dupIgnore 时重复键不会收下对象 —— 不管的话就是内存泄漏(与 Ensure 同坑)。 }
  if (i < 0) or (ACache.Objects[i] <> Result) then
  begin
    Result.Free;
    if i < 0 then Exit(nil);
    Result := TStrings(ACache.Objects[i]);
  end;
end;

function TTyCustomStringGrid.GetCols(AIndex: Integer): TStrings;
begin
  Result := ColsRowsView(FColViews, True, AIndex);
end;

function TTyCustomStringGrid.GetRows(AIndex: Integer): TStrings;
begin
  Result := ColsRowsView(FRowViews, False, AIndex);
end;

procedure TTyCustomStringGrid.SetCols(AIndex: Integer; AValue: TStrings);
begin
  GetCols(AIndex).Assign(AValue);
end;

procedure TTyCustomStringGrid.SetRows(AIndex: Integer; AValue: TStrings);
begin
  GetRows(AIndex).Assign(AValue);
end;

procedure TTyCustomStringGrid.SetCellDisplay(ACol, ARow: Integer;
  AValue: TTyGridCellDisplay);
var
  k: string;
  a: TTyGridCellAttr;
begin
  k := CellKey(ACol, ARow);
  a := FAttrs.Ensure(k);
  if a = nil then Exit;
  a.HasCellDisplay := True;
  a.CellDisplay := AValue;
  Invalidate;
end;

{ 批注标记:格子右上角一个小三角。尺寸走主题(标记也是视觉),
  没有批注就返回空矩形 —— 调用方靠"空不空"判断要不要画。 }
function TTyCustomStringGrid.CommentMarkRect(ACol, ARow: Integer): TRect;
var
  r, rr: TRect;
  sz: Integer;
begin
  Result := Rect(0, 0, 0, 0);
  if not FHasComments then Exit;      { 无批注的表:渲染路径每格都走这里 }
  if GetCellComment(ACol, ARow) = '' then Exit;
  r := CellRect(ACol, ARow);
  if IsRectEmpty(r) then Exit;
  sz := ScaleI(ActiveController.Metric('--grid-comment-mark-size', TyGridCommentMarkSize));
  if sz > (r.Bottom - r.Top) then sz := r.Bottom - r.Top;
  if sz > (r.Right - r.Left) then sz := r.Right - r.Left;
  if sz <= 0 then Exit;
  { 批注角标钉在格子的**尾上角**。绘制(RenderCommentMark)与提示命中读的
    都是这一个矩形,所以换边时两者一起换。 }
  rr := ToReadingRect(r);
  Result := ToScreenRect(Rect(rr.Right - sz, r.Top, rr.Right, r.Top + sz));
end;

function TTyCustomStringGrid.CheckBoxRect(ACol, ARow: Integer): TRect;
var
  r: TRect;
  box, cx, cy: Integer;
begin
  Result := Rect(0, 0, 0, 0);
  r := CellVisibleRect(ACol, ARow);
  if IsRectEmpty(r) then Exit;
  box := ScaleI(14);
  if box > (r.Bottom - r.Top) - ScaleI(2) then box := (r.Bottom - r.Top) - ScaleI(2);
  if box > (r.Right - r.Left) - ScaleI(2) then box := (r.Right - r.Left) - ScaleI(2);
  if box <= 0 then Exit;
  cx := (r.Left + r.Right) div 2;
  cy := (r.Top + r.Bottom) div 2;
  Result := Rect(cx - box div 2, cy - box div 2, cx - box div 2 + box, cy - box div 2 + box);
end;

procedure TTyCustomStringGrid.RenderCheckCell(P: TTyPainter; ACol, ARow: Integer;
  const AFrame: TTyStyleSet);
var
  box: TRect;
  boxS: TTyStyleSet;
  ink: TTyColor;
  dash: TRect;
begin
  box := CheckBoxRect(ACol, ARow);
  if IsRectEmpty(box) then Exit;

  { 状态**只由该格自己勾没勾决定**,绝不掺入网格的 CurrentStates ——
    否则鼠标一按下网格进入 :active,满屏未勾选的框会集体闪成实心再变回去。
    （用自己的 typeKey,不借 TyCheckBox:借来的键在外观层够不着,改它还会波及复选框控件。） }
  if CellChecked(ACol, ARow) then
    boxS := ActiveController.Model.ResolveStyle('TyGridCheckBox', StyleClass, [tysSelected])
  else
    boxS := ActiveController.Model.ResolveStyle('TyGridCheckBox', StyleClass, []);

  if tpBackground in boxS.Present then
    P.FillBackground(box, boxS.Background, TyEffectiveCorners(boxS), TyBorderVisible(boxS));
  if TyBorderVisible(boxS) then
    P.StrokeBorder(box, TyEffectiveCorners(boxS), boxS.BorderWidth, boxS.BorderColor);

  if CellCheckState(ACol, ARow) <> cbUnchecked then
  begin
    if tpTextColor in boxS.Present then ink := boxS.TextColor
    else ink := AFrame.TextColor;
    { 灰显画一根横杠(与 TTyCheckBox 的三态一个样子),勾上才画对勾 ——
      两个态如果画得一样,用户根本分不出来。 }
    if CellCheckState(ACol, ARow) = cbGrayed then
    begin
      dash := box;
      InflateRect(dash, -(box.Right - box.Left) div 4, 0);
      dash.Top := (box.Top + box.Bottom) div 2 - ScaleI(1);
      dash.Bottom := dash.Top + ScaleI(2);
      if dash.Bottom > dash.Top then
        P.FillBackground(dash, TySolidFill(ink), 0);
    end
    else
      { 槽位式调用传 pad=1:默认每边内缩 4 逻辑像素,14px 的槽会只剩个糊点。 }
      TyDrawGlyph(P, ActiveController, box, tgCheck, ink, 1, 1);
  end;
end;




{ ---- 列头筛选下拉 --------------------------------------------------------- }

procedure TTyCustomStringGrid.SetShowGroupSubtotals(AValue: Boolean);
begin
  if FShowGroupSubtotals = AValue then Exit;
  FShowGroupSubtotals := AValue;
  Invalidate;
end;

procedure TTyCustomStringGrid.SetShowFilterButtons(AValue: Boolean);
begin
  if FShowFilterButtons = AValue then Exit;
  FShowFilterButtons := AValue;
  Invalidate;      { 直写字段的话,运行期开关筛选按钮不会重绘 }
end;

function TTyCustomStringGrid.HasMergedCells: Boolean;
begin
  Result := FMergeCount > 0;
end;

function TTyCustomStringGrid.SameMergedCell(ACol1, ARow1, ACol2, ARow2: Integer): Boolean;
var
  b1c, b1r, b2c, b2r, cs, rs: Integer;
begin
  Result := False;
  if FMergeCount = 0 then Exit;
  BaseCellOf(ACol1, ARow1, b1c, b1r);
  BaseCellOf(ACol2, ARow2, b2c, b2r);
  if (b1c <> b2c) or (b1r <> b2r) then Exit;
  { 归到同一个基准格还不够 —— 那个基准格得**真的**是合并的
    (不然两个格各自归到自己身上、坐标相同时会误判)。 }
  Result := CellSpan(b1c, b1r, cs, rs);
end;

function TTyCustomStringGrid.ColumnFilterActive(ACol: Integer): Boolean;
begin
  Result := ColumnIsFiltered(ACol);
end;

function TTyCustomStringGrid.SortRankOf(ACol: Integer): Integer;
var
  i: Integer;
begin
  Result := 0;
  { HideSortArrow 熄的是**整个指示器**,不只是那个三角:多列排序时列头上还有
    "1/2/3" 的顺位徽标,只清 Header.SortColumn 的话三角没了、徽标还在,
    看起来像画坏了。 }
  if FSortArrowHidden then Exit;
  for i := 0 to High(FSortKeys) do
    if FSortKeys[i].Col = ACol then Exit(i + 1);   { 1-based:徽标上显示的就是它 }
end;

function TTyCustomStringGrid.SortColumnCountOf: Integer;
begin
  Result := Length(FSortKeys);
end;

function TTyCustomStringGrid.ShowsFilterButton(ACol: Integer): Boolean;
begin
  { 列头开了 hoColumnResize 之类无关;这里只看网格自己的开关。 }
  Result := FShowFilterButtons and (ACol >= 0) and (ACol < Header.Columns.Count);
end;

{ 候选值 + 每个值有多少行(计数放在 AItems.Objects 里)。

  和候选值一样按**全部数据行**算,不受本列自己的过滤影响 —— 否则勾掉一个值
  之后它的计数就变成 0,用户再也判断不出该不该勾回来。 }
procedure TTyCustomStringGrid.DistinctColumnValueCounts(ACol: Integer; AItems: TStrings);
var
  i, idx: Integer;
  v: string;
  tally: TStringList;
begin
  AItems.Clear;
  tally := TStringList.Create;
  try
    tally.Sorted := True;
    tally.Duplicates := dupIgnore;
    for i := 0 to RowCount - 1 do
    begin
      v := GetCellText(ACol, i);
      idx := tally.IndexOf(v);
      if idx < 0 then tally.AddObject(v, TObject(PtrInt(1)))
      else tally.Objects[idx] := TObject(PtrInt(tally.Objects[idx]) + 1);
    end;
    for i := 0 to tally.Count - 1 do
      AItems.AddObject(tally[i], tally.Objects[i]);
  finally
    tally.Free;
  end;
end;

procedure TTyCustomStringGrid.DistinctColumnValues(ACol: Integer; AItems: TStrings);
var
  i: Integer;
  seen: TStringList;
  v: string;
  handled: Boolean;
begin
  AItems.Clear;
  { 宿主接管?百万行的虚拟表遍历全表取候选是走不通的,
    而且服务端往往知道一份权威的取值集合。 }
  if Assigned(FOnGetFilterValues) then
  begin
    handled := False;
    FOnGetFilterValues(Self, ACol, AItems, handled);
    if handled then Exit;
    AItems.Clear;     { 没接管就当没动过 —— 宿主可能已经往里塞了东西 }
  end;
  seen := TStringList.Create;
  try
    seen.Sorted := True;
    seen.Duplicates := dupIgnore;
    { 遍历**全部数据行**(不是显示序)—— 否则本列自己的过滤会把候选也筛没了,
      用户就再也选不回来。 }
    for i := 0 to RowCount - 1 do
    begin
      v := GetCellText(ACol, i);
      if seen.IndexOf(v) < 0 then seen.Add(v);
    end;
    AItems.Assign(seen);
  finally
    seen.Free;
  end;
end;

{ 关掉下拉时提交。**只有点了"确定"才算数** —— 取消、点空白处一律丢弃。
  从前是"一关就提交";加了取消按钮之后再那样,取消也会生效。 }
procedure TTyCustomStringGrid.FilterPopupClosed(Sender: TObject);
var
  wasCol: Integer;                { 别叫 col/fcol —— 与 Col / FCol 撞名 }
begin
  wasCol := FFilterCol;
  FFilterCol := -1;               { 先清 —— 免得下面的失效链再绕回来 }
  if wasCol < 0 then Exit;
  if not FFilterAccepted then Exit;

  { 全勾 = 不过滤(而不是"逐值 OR 一遍")—— 语义更干净,也省一次全表扫描。
    注意比的是**全部候选值**,不是列表里当前显示的那几条:搜索把列表 narrow
    之后,"列表里都勾着"完全不等于"没有过滤"。 }
  if (FFilterChecked.Count = 0)
     or (FFilterChecked.Count = FFilterAllValues.Count) then
    SetColumnValueFilter(wasCol, nil)
  else
    SetColumnValueFilter(wasCol, FFilterChecked);
end;

{ 搜索框只 narrow 列表,不动勾选集合 —— 勾选是按**值**记的,
  所以"搜出来、勾上、清空搜索"之后,之前勾的还在。 }
procedure TTyCustomStringGrid.FilterSearchChanged(Sender: TObject);
begin
  RebuildFilterList;
end;

procedure TTyCustomStringGrid.FilterItemChecked(Sender: TObject);
var
  i, idx: Integer;
  v: string;
begin
  for i := 0 to FFilterList.Items.Count - 1 do
  begin
    v := FFilterList.Items.Strings[i];
    if v = rsGridFilterBlank then v := '';
    idx := FFilterChecked.IndexOf(v);
    if FFilterList.Checked[i] then
    begin
      if idx < 0 then FFilterChecked.Add(v);
    end
    else
      if idx >= 0 then FFilterChecked.Delete(idx);
  end;
  SyncFilterSelectAll;
end;

{ 「全选」作用于**当前列表里看得见的那些**(Excel 就是这样:搜出来一批,一键全勾)。
  看不见的值维持原状。 }
procedure TTyCustomStringGrid.FilterSelectAllClick(Sender: TObject);
var
  i: Integer;
begin
  if FSyncingSelectAll then Exit;   // #188: kept in step from SyncFilterSelectAll, not clicked
  for i := 0 to FFilterList.Items.Count - 1 do
    FFilterList.Checked[i] := FFilterSelAll.Checked;
  FilterItemChecked(nil);
end;

procedure TTyCustomStringGrid.FilterOkClick(Sender: TObject);
begin
  FFilterAccepted := True;
  FFilterPopup.Hide;
end;

procedure TTyCustomStringGrid.FilterCancelClick(Sender: TObject);
begin
  FFilterAccepted := False;
  FFilterPopup.Hide;
end;

procedure TTyCustomStringGrid.SyncFilterSelectAll;
var
  i, onCount: Integer;
begin
  onCount := 0;
  for i := 0 to FFilterList.Items.Count - 1 do
    if FFilterList.Checked[i] then Inc(onCount);
  { #188: a change of Checked clicks the box, as in LCL; this one follows the list }
  FSyncingSelectAll := True;
  try
    FFilterSelAll.Checked := (FFilterList.Items.Count > 0)
                             and (onCount = FFilterList.Items.Count);
  finally
    FSyncingSelectAll := False;
  end;
end;

{ 按搜索词重建列表。勾选状态从**值集合**回填,而不是从旧的列表下标 ——
  narrow 之后下标全变了,按下标回填会把勾打到别的值上。 }
procedure TTyCustomStringGrid.RebuildFilterList;
var
  i, n: Integer;
  q, v, disp: string;
  counts: array of Integer;
begin
  q := LowerCase(Trim(FFilterSearch.Text));
  FFilterList.Items.BeginUpdate;
  try
    FFilterList.Items.Clear;
    SetLength(counts, FFilterAllValues.Count);
    n := 0;
    for i := 0 to FFilterAllValues.Count - 1 do
    begin
      v := FFilterAllValues.Strings[i];
      if (q <> '') and (Pos(q, LowerCase(v)) = 0) then Continue;
      { 空白值也得能选 —— 它是一个真实的取值,不是"没有值"。 }
      if v = '' then disp := rsGridFilterBlank else disp := v;
      FFilterList.Items.AddObject(disp,
        TObject(PtrInt(Ord(FFilterChecked.IndexOf(v) >= 0))));
      counts[n] := PtrInt(FFilterAllValues.Objects[i]);
      Inc(n);
    end;
    SetLength(counts, n);
    FFilterList.SetCounts(counts);
  finally
    FFilterList.Items.EndUpdate;
  end;
  SyncFilterSelectAll;
  FFilterList.Invalidate;
end;

procedure TTyCustomStringGrid.EnsureFilterDropDown;
var
  pad, y, bh, sw: Integer;
begin
  if FFilterPopup <> nil then Exit;
  FFilterPopup := TTyPopover.Create(Self);
  { 不要淡出动画:FilterPopupClosed 挂在 OnHide 上,读的是 FFilterCol / FFilterAccepted
    这两个**此刻**的值。淡出时 OnHide 要等动画播完才来,这期间再点另一列的漏斗,
    ShowColumnFilterDropDown 已经把 FFilterCol 换成新列、FFilterAccepted 清成 False,
    迟到的 OnHide 就会把上一列「确定」的结果丢掉,还把新列的 FFilterCol 清成 -1。 }
  FFilterPopup.AnimationsEnabled := False;
  { Popover.Content 只收**一个**控件,而且不按子控件自动定尺寸 ——
    所以自己摆一个固定尺寸的面板。 }
  FFilterPanel := TTyPanel.Create(FFilterPopup);
  { 面板此刻还没有父控件 —— 弹层显示时才收养它 —— 所以它的 PPI 还是出生时的 96,
    里面的控件会按 96 算自己的尺寸下限,而下面是按网格的 PPI 在摆。先把 PPI 交给它。 }
  FFilterPanel.Font.PixelsPerInch := Font.PixelsPerInch;
  { 下面每个数都是 96 PPI 的设计值,经 ScaleI 变成设备像素:这个面板是代码摆出来的,
    没有任何 DPI pass 会替它缩放。高度在摆完之后按最后一行的真实位置定。 }
  FFilterPanel.Width := ScaleI(232);
  FFilterPanel.Height := ScaleI(306);

  FFilterSearch := TTyEdit.Create(FFilterPanel);
  FFilterSearch.Parent := FFilterPanel;
  FFilterSearch.TextHint := rsGridFilterSearchHint;
  FFilterSearch.OnChange := @FilterSearchChanged;

  FFilterSelAll := TTyCheckBox.Create(FFilterPanel);
  FFilterSelAll.Parent := FFilterPanel;
  FFilterSelAll.Caption := rsGridFilterSelectAll;
  FFilterSelAll.OnClick := @FilterSelectAllClick;

  FFilterList := TTyGridFilterList.Create(FFilterPanel);
  FFilterList.Parent := FFilterPanel;
  FFilterList.OnClickCheck := @FilterItemChecked;

  FFilterOk := TTyButton.Create(FFilterPanel);
  FFilterOk.Parent := FFilterPanel;
  FFilterOk.Caption := rsGridFilterOk;
  FFilterOk.OnClick := @FilterOkClick;

  FFilterCancel := TTyButton.Create(FFilterPanel);
  FFilterCancel.Parent := FFilterPanel;
  FFilterCancel.Caption := rsGridFilterCancel;
  FFilterCancel.OnClick := @FilterCancelClick;

  pad := ScaleI(8);
  sw := FFilterPanel.Width - 2 * pad;
  bh := ScaleI(26);
  y := pad;
  { 每一行从上一行**真实的**底边往下排:SetBounds 会把控件夹到它自己的尺寸下限,
    按字面高度累加的话,下一行就压在上一行上。 }
  FFilterSearch.SetBounds(pad, y, sw, bh);
  y := FFilterSearch.Top + FFilterSearch.Height + ScaleI(6);
  FFilterSelAll.SetBounds(pad, y, sw, ScaleI(20));
  y := FFilterSelAll.Top + FFilterSelAll.Height + ScaleI(4);
  FFilterList.SetBounds(pad, y, sw, ScaleI(200));
  y := FFilterList.Top + FFilterList.Height + ScaleI(8);
  { #241: the two buttons at their comfortable height when that is more than the row --
    what SetBounds used to clamp them up to. }
  bh := Max(bh, Max(FFilterOk.ComfortableHeight, FFilterCancel.ComfortableHeight));
  FFilterOk.SetBounds(FFilterPanel.Width - pad - 2 * ScaleI(68) - ScaleI(6), y,
    ScaleI(68), bh);
  FFilterCancel.SetBounds(FFilterPanel.Width - pad - ScaleI(68), y, ScaleI(68), bh);
  FFilterPanel.Height := Max(FFilterOk.Top + FFilterOk.Height,
    FFilterCancel.Top + FFilterCancel.Height) + pad;

  FFilterPopup.Content := FFilterPanel;
  FFilterPopup.OnHide := @FilterPopupClosed;
end;

procedure TTyCustomStringGrid.ShowColumnFilterDropDown(ACol: Integer);
var
  i: Integer;
  allowed: TStringList;
  scr: TRect;
  l, w: Integer;
begin
  if (ACol < 0) or (ACol >= Header.Columns.Count) then Exit;
  { 下拉开着时点了**别的列**的漏斗:先把上一列结束掉。否则 FFilterCol 会先被
    改成新列,旧列的勾选随后写到新列头上。 }
  if (FFilterCol >= 0) and (FFilterPopup <> nil) and FFilterPopup.Showing then
  begin
    FFilterAccepted := False;
    FFilterPopup.Hide;
  end;

  EnsureFilterDropDown;
  FFilterPopup.Controller := ActiveController;
  FFilterPanel.Controller := Self.Controller;
  FFilterSearch.Controller := Self.Controller;
  FFilterSelAll.Controller := Self.Controller;
  FFilterList.Controller := Self.Controller;
  FFilterOk.Controller := Self.Controller;
  FFilterCancel.Controller := Self.Controller;

  FFilterCol := ACol;
  FFilterAccepted := False;
  FFilterSearch.Text := '';
  DistinctColumnValueCounts(ACol, FFilterAllValues);

  { 已生效的值过滤回填成勾选;没有过滤则全勾。 }
  FFilterChecked.Clear;
  allowed := TStringList.Create;
  try
    ColumnValueFilter(ACol, allowed);
    for i := 0 to FFilterAllValues.Count - 1 do
      if (allowed.Count = 0)
         or (allowed.IndexOf(FFilterAllValues.Strings[i]) >= 0) then
        FFilterChecked.Add(FFilterAllValues.Strings[i]);
  finally
    allowed.Free;
  end;
  RebuildFilterList;

  { 锚在该列列头上。 }
  l := ColumnLeftPx(ACol);
  w := ColumnWidthPx(ACol);
  scr.TopLeft := ClientToScreen(Point(l, HeaderTopPx));     { #345: below the panel }
  scr.BottomRight := ClientToScreen(Point(l + w, HeaderTopPx + HeaderHeightPx));
  FFilterPopup.ShowAt(scr);
end;

procedure TTyGridFilterList.SetCounts(const ACounts: array of Integer);
var i: Integer;
begin
  SetLength(FCounts, Length(ACounts));
  for i := 0 to High(ACounts) do FCounts[i] := ACounts[i];
end;

function TTyGridFilterList.RtlRowLayout: Boolean;
begin
  Result := False;      { 见声明处 —— 这是一处刻意的不镜像,不是漏掉的 }
end;

procedure TTyGridFilterList.PaintItemContent(P: TTyPainter; const ARowRect: TRect;
  AIndex: Integer; const AStyle: TTyStyleSet);
var
  cw: Integer;
  txt: string;
begin
  if (AIndex < 0) or (AIndex > High(FCounts)) then
  begin
    inherited PaintItemContent(P, ARowRect, AIndex, AStyle);
    Exit;
  end;
  txt := IntToStr(FCounts[AIndex]);
  cw := P.MeasureText(txt, AStyle.FontName, ResolveFontSize(AStyle),
    AStyle.FontWeight).cx + P.Scale(10);
  { 把行矩形右缘收窄再交给基类 —— 值文字(带省略号)自己就让出了计数那一条,
    勾选框在左缘不受影响。省得把基类那套勾选框绘制抄一遍。 }
  inherited PaintItemContent(P, Rect(ARowRect.Left, ARowRect.Top,
    ARowRect.Right - cw, ARowRect.Bottom), AIndex, AStyle);
  P.DrawText(Rect(ARowRect.Right - cw, ARowRect.Top,
    ARowRect.Right - P.Scale(4), ARowRect.Bottom),
    txt, AStyle.FontName, ResolveFontSize(AStyle), AStyle.FontWeight,
    AStyle.TextColor, taRightJustify, tlCenter, False);
end;

{ ---- 行列增删 ------------------------------------------------------------- }

procedure TTyCustomStringGrid.ShiftCells(AFromIndex, ADelta: Integer; ARows: Boolean);
type
  TCellPos = record C, R: Integer; end;
var
  attrKeys, merged: TStringList;
  order: array of TCellPos;
  n, i, c, r, sep: Integer;
  k: string;

  procedure MoveKey(AOldC, AOldR, ANewC, ANewR: Integer);
  var ov: string;
  begin
    ov := Cells[AOldC, AOldR];
    StoreCell(AOldC, AOldR, '');
    StoreCell(ANewC, ANewR, ov);
    { 属性(合并跨度等)必须**跟着文字一起搬** —— 从前只搬文字,
      于是在合并块上方插一行,内容跟着走了、合并框留在原地。 }
    FAttrs.MoveEntry(CellKey(AOldC, AOldR), CellKey(ANewC, ANewR));
  end;

  procedure DropCell(AC, AR: Integer);
  var
    a: TTyGridCellAttr;
  begin
    StoreCell(AC, AR, '');
    { 合并计数是旁挂的汇总,不在属性对象里 —— 丢掉一个合并基准格必须跟着减。
      不减的话 `HasMergedCells` 会一直答"有合并区"而实际一个都没有,
      于是格线绘制永远走那条慢的逐列分段路径,取消合并也清不掉这个状态。 }
    a := FAttrs.Find(CellKey(AC, AR));
    if (a <> nil) and ((a.ColSpan > 1) or (a.RowSpan > 1)) then
    begin
      Dec(FMergeCount);
      if FMergeCount < 0 then FMergeCount := 0;
    end;
    FAttrs.Remove(CellKey(AC, AR));
  end;

  { 取被搬那条轴上的下标(排序键)。 }
  function AxisOf(const AP: TCellPos): Integer;
  begin
    if ARows then Result := AP.R else Result := AP.C;
  end;

  { 按被搬轴的下标**数值升序**排。
    从前这里是 TStringList.Sort —— 字典序。而键是 IntToStr 拼出来的无填充十进制,
    于是 "9" 排在 "10" 之后:增序搬时第 9 行会先搬进还没腾空的第 10 行,
    把第 10 行的数据**直接销毁**,第 10 行随后腾空成一条空行。
    行数 <= 10 的表看不出来 —— 整套增删测试当初就是这么假绿的。 }
  procedure SortByAxis(ALo, AHi: Integer);
  var lo, hi, pivot: Integer; t: TCellPos;
  begin
    if ALo >= AHi then Exit;
    lo := ALo; hi := AHi;
    pivot := AxisOf(order[(ALo + AHi) div 2]);
    repeat
      while AxisOf(order[lo]) < pivot do Inc(lo);
      while AxisOf(order[hi]) > pivot do Dec(hi);
      if lo <= hi then
      begin
        t := order[lo]; order[lo] := order[hi]; order[hi] := t;
        Inc(lo); Dec(hi);
      end;
    until lo > hi;
    SortByAxis(ALo, hi);
    SortByAxis(lo, AHi);
  end;

begin
  { 稀疏存储:只搬**写过的**格。先快照键表再改,避免边遍历边改。
    键取"有文字的格"与"有属性的格"的**并集** —— 只有合并、没有文字的格也得搬。 }
  attrKeys := TStringList.Create;
  try
    attrKeys.Sorted := False;
    SnapshotCellKeys(attrKeys);
    attrKeys.Sorted := True;      { 只为去重,**不**作为搬移顺序 }
    attrKeys.Duplicates := dupIgnore;
    merged := TStringList.Create;
    try
      FAttrs.SnapshotKeys(merged);
      for i := 0 to merged.Count - 1 do
        attrKeys.Add(merged[i]);
    finally
      merged.Free;
    end;

    n := attrKeys.Count;
    SetLength(order, n);
    for i := 0 to n - 1 do
    begin
      k := attrKeys[i];
      sep := Pos(':', k);
      order[i].C := StrToIntDef(Copy(k, 1, sep - 1), 0);
      order[i].R := StrToIntDef(Copy(k, sep + 1, MaxInt), 0);
    end;
  finally
    attrKeys.Free;
  end;

  if n > 1 then SortByAxis(0, n - 1);

  { 增(ADelta>0)时从大到小搬,否则会覆盖尚未搬走的格;删时从小到大。 }
  if ADelta > 0 then
    for i := n - 1 downto 0 do
    begin
      c := order[i].C; r := order[i].R;
      if ARows then
      begin
        if r >= AFromIndex then MoveKey(c, r, c, r + ADelta);
      end
      else
        if c >= AFromIndex then MoveKey(c, r, c + ADelta, r);
    end
  else
    for i := 0 to n - 1 do
    begin
      c := order[i].C; r := order[i].R;
      if ARows then
      begin
        if r = AFromIndex then DropCell(c, r)          { 被删那行的内容与属性 }
        else if r > AFromIndex then MoveKey(c, r, c, r + ADelta);
      end
      else
      begin
        if c = AFromIndex then DropCell(c, r)
        else if c > AFromIndex then MoveKey(c, r, c + ADelta, r);
      end;
    end;

  { 按下标存的**旁挂表**也得跟着数据走 —— 它们键的是行下标,而上面只搬了
    文字与格属性。不搬的话:行高粘在原下标上、落到另一行数据头上;
    隐藏标记同理,原来藏着的行冒出来、另一行凭空消失 —— 用户会读成"又多/少一行"。 }
  if ARows then
  begin
    ShiftRowStateWithUndo(AFromIndex, ADelta);
    GrowMergesSpanningRow(AFromIndex, ADelta);
    InvalidateOrder;
  end
  else
  begin
    { **列轴同理** —— 这三张表键的是列下标,上面只搬了格子。
      不搬的话:筛选留在旧列号上,取出来的文字是空 → 每一行都不匹配 →
      **整张表变空**,而漏斗图标已经跟着列走了,用户在界面上找不到地方去清它。
      (做 B2 的行置换收口时只想了行,漏了这一半。) }
    ShiftColKeyedTable(FFilterText, AFromIndex, ADelta);
    ShiftColKeyedTable(FColFilters, AFromIndex, ADelta);
    ShiftColKeyedTable(FValFilters, AFromIndex, ADelta);
    ShiftColKeyedTable(FAggregates, AFromIndex, ADelta);
    ShiftColumnState(AFromIndex, ADelta);   { #169:按列号记的其余状态 }
    InvalidateOrder;          { 筛选变了 → 显示序与汇总都要重算 }
  end;
end;

{ 把"以行下标为键"的旁挂表整体平移。ADelta < 0 时,正落在 AFromIndex 上的那条被丢弃。
  就地改键会撞上重复键,所以整表重建。 }
procedure TTyCustomGrid.TrimRowStateTo(ANewCount: Integer);
var
  i, r: Integer;
  doomed: array of Integer;
begin
  { 先收集再删 —— 边遍历边删会跳过条目。 }
  SetLength(doomed, 0);
  for i := 0 to FRowHeights.Count - 1 do
  begin
    r := StrToIntDef(FRowHeights[i], -1);
    if r >= ANewCount then
    begin
      SetLength(doomed, Length(doomed) + 1);
      doomed[High(doomed)] := r;
    end;
  end;
  for i := 0 to High(doomed) do
    SetRowHeights(doomed[i], 0);        { 走记录点 → 可撤销 }
end;

procedure TTyCustomGrid.ShiftRowKeyedTable(AList: TStringList;
  AFromIndex, ADelta: Integer);
var
  i, r: Integer;
  rebuilt: TStringList;
  wasSorted: Boolean;
begin
  if (AList = nil) or (AList.Count = 0) or (ADelta = 0) then Exit;
  rebuilt := TStringList.Create;
  try
    for i := 0 to AList.Count - 1 do
    begin
      r := StrToIntDef(AList[i], -1);
      if r < 0 then Continue;
      if r >= AFromIndex then
      begin
        if (ADelta < 0) and (r = AFromIndex) then Continue;   { 被删的那一行 }
        Inc(r, ADelta);
        if r < 0 then Continue;
      end;
      rebuilt.AddObject(IntToStr(r), AList.Objects[i]);
    end;
    wasSorted := AList.Sorted;
    AList.Sorted := False;
    AList.Clear;
    for i := 0 to rebuilt.Count - 1 do
      AList.AddObject(rebuilt[i], rebuilt.Objects[i]);
    AList.Sorted := wasSorted;
  finally
    rebuilt.Free;
  end;
end;

procedure TTyCustomGrid.ShiftColKeyedTable(AList: TStringList;
  AFromIndex, ADelta: Integer);
var
  i, c: Integer;
  rebuilt: TStringList;
  v: string;
begin
  if (AList = nil) or (AList.Count = 0) or (ADelta = 0) then Exit;
  rebuilt := TStringList.Create;
  try
    for i := 0 to AList.Count - 1 do
    begin
      c := StrToIntDef(AList.Names[i], -1);
      if c < 0 then Continue;
      v := AList.ValueFromIndex[i];
      if c >= AFromIndex then
      begin
        if (ADelta < 0) and (c = AFromIndex) then Continue;   { 被删的那一列 }
        Inc(c, ADelta);
        if c < 0 then Continue;
      end;
      rebuilt.Add(IntToStr(c) + '=' + v);
    end;
    AList.Assign(rebuilt);
  finally
    rebuilt.Free;
  end;
end;

procedure TTyCustomStringGrid.BeginUpdateOrder;
begin
  Inc(FUpdatingOrder);
end;

procedure TTyCustomStringGrid.EndUpdateOrder;
begin
  if FUpdatingOrder > 0 then Dec(FUpdatingOrder);
  if FUpdatingOrder = 0 then
  begin
    InvalidateOrder;
    UpdateScrollBars;
    Invalidate;
  end;
end;

procedure TTyCustomStringGrid.InsertRows(ARow, ACount: Integer);
var
  i: Integer;
begin
  if ACount <= 0 then Exit;
  if (ARow < 0) or (ARow > RowCount) then Exit;
  { 逐行问,任何一行被否决就整批不做 —— 插一半比一行不插更难收拾。 }
  for i := 0 to ACount - 1 do
    if not CanInsertRow(ARow + i) then Exit;
  EndEdit(True);
  { **两层都要**:BeginUpdateOrder 压重排,BeginUpdate 才开撤销事务。
    单数的 InsertRow 早就这么做了,复数这个漏了 —— 插 3 行压了 25 条记录。 }
  BeginUpdate;
  BeginUpdateOrder;
  try
    { 从后往前搬 ACount 次,等价于一次搬 ACount ——
      ShiftCells 本身已经处理了方向,这里只是省掉每次的重排。 }
    for i := 1 to ACount do ShiftCells(ARow, 1, True);
    RowCount := RowCount + ACount;
  finally
    EndUpdateOrder;
    EndUpdate;
  end;
end;

procedure TTyCustomStringGrid.RemoveRows(ARow, ACount: Integer);
var
  i: Integer;
begin
  if ACount <= 0 then Exit;
  if (ARow < 0) or (ARow >= RowCount) then Exit;
  if ARow + ACount > RowCount then ACount := RowCount - ARow;
  for i := 0 to ACount - 1 do
    if not CanDeleteRow(ARow + i) then Exit;   { 见 InsertRows:整批否决 }
  EndEdit(True);
  BeginUpdate;                { 见 InsertRows:撤销事务与重排是两层 }
  BeginUpdateOrder;
  try
    for i := 1 to ACount do ShiftCells(ARow, -1, True);
    RowCount := RowCount - ACount;
  finally
    EndUpdateOrder;
    EndUpdate;
  end;
end;

procedure TTyCustomStringGrid.SetColCount(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if AValue > Header.Columns.Count then
    InsertCols(Header.Columns.Count, AValue - Header.Columns.Count)
  else if AValue < Header.Columns.Count then
    RemoveCols(AValue, Header.Columns.Count - AValue);
end;

procedure TTyCustomStringGrid.InsertCols(ACol, ACount: Integer);
var
  i: Integer;
begin
  if ACount <= 0 then Exit;
  { **两层都要** —— 与 InsertRows 一模一样的道理:BeginUpdateOrder 压重排,
    BeginUpdate 才开撤销事务。行那边本轮修过了,列这边是它逐字的孪生兄弟。 }
  BeginUpdate;
  BeginUpdateOrder;
  try
    for i := 1 to ACount do InsertColumn(ACol);
  finally
    EndUpdateOrder;
    EndUpdate;
  end;
end;

procedure TTyCustomStringGrid.RemoveCols(ACol, ACount: Integer);
var
  i: Integer;
begin
  if ACount <= 0 then Exit;
  BeginUpdate;                { 见 InsertCols:撤销事务与重排是两层 }
  BeginUpdateOrder;
  try
    for i := 1 to ACount do
    begin
      if ACol >= Header.Columns.Count then Break;
      DeleteColumn(ACol);
    end;
  finally
    EndUpdateOrder;
    EndUpdate;
  end;
end;

{ #169: the state kept by column index follows its column when one is inserted at ACol
  (ADelta = 1) or column ACol is deleted (ADelta = -1) -- the sort keys and Header.SortColumn,
  the group columns, TreeColumn, the header groups, AutoSizeIndex, the cursor and the selection
  anchor. What pointed at the deleted column lets go of it; the cursor and the anchor stay on
  its index, the column that took its place. Called before the column is added or removed, with
  FColumnsReshaping held, so nothing reads the indexes while they are in flux. }
procedure TTyCustomStringGrid.ShiftColumnState(ACol, ADelta: Integer);
var
  i, n, f, l: Integer;
  gone: Boolean;
  g: TTyGridHeaderGroup;

  function Moved(AIdx: Integer): Integer;
  begin
    gone := False;
    Result := AIdx;
    if AIdx < 0 then Exit;
    if ADelta > 0 then
    begin
      if AIdx >= ACol then Inc(Result);
    end
    else if AIdx = ACol then gone := True
    else if AIdx > ACol then Dec(Result);
  end;

begin
  n := 0;
  for i := 0 to High(FSortKeys) do
  begin
    FSortKeys[i].Col := Moved(FSortKeys[i].Col);
    if gone then Continue;
    FSortKeys[n] := FSortKeys[i];
    Inc(n);
  end;
  SetLength(FSortKeys, n);
  if n > 0 then
  begin
    FSortCol := FSortKeys[0].Col;
    FSortDir := FSortKeys[0].Dir;
  end
  else
    FSortCol := -1;
  i := Moved(Header.SortColumn);
  if gone then i := NoColumn;
  if i <> Header.SortColumn then ShowSortInHeader(i, Header.SortDirection);

  { #343: what ColumnsGroupCols will answer once the column is in or out -- the columns keep
    their GroupIndex, only their indexes move. Kept in step here, because the column change
    itself already asks for the order. }
  n := 0;
  for i := 0 to High(FGroupCols) do
  begin
    f := Moved(FGroupCols[i]);
    if gone then Continue;
    FGroupCols[n] := f;
    Inc(n);
  end;
  SetLength(FGroupCols, n);

  i := Moved(TreeColumn);
  if gone then i := -1;
  TreeColumn := i;
  { #348: the key and the parent column go with their columns too. Review: moved, they make
    the same tree -- set silently, as SetTreeColumn leaves a tree that only moves to another
    column, so the nodes the user opened and closed stay so. Gone, the tree is another one:
    through the setter, which starts it over. }
  i := Moved(FTreeKeyColumn);
  if gone then TreeKeyColumn := -1 else FTreeKeyColumn := i;
  i := Moved(FTreeParentColumn);
  if gone then TreeParentColumn := -1 else FTreeParentColumn := i;
  { #353: the column the groups are ordered by goes with its column too; the column change
    itself asks for the order }
  i := Moved(FGroupSortColumn);
  if gone then i := -1;
  FGroupSortColumn := i;

  { 插进一个分组的中间,分组就宽一列;删掉只剩一列的分组,分组就没了。 }
  for i := HeaderGroups.Count - 1 downto 0 do
  begin
    g := TTyGridHeaderGroup(HeaderGroups.Items[i]);
    f := g.FirstCol;
    l := g.LastCol;
    if ADelta > 0 then
    begin
      if f >= ACol then Inc(f);
      if l >= ACol then Inc(l);
    end
    else
    begin
      if (f = ACol) and (l = ACol) then
      begin
        HeaderGroups.Delete(i);
        Continue;
      end;
      if f > ACol then Dec(f);
      if l >= ACol then Dec(l);
    end;
    g.FirstCol := f;
    g.LastCol := l;
  end;

  i := Moved(Header.AutoSizeIndex);
  if gone then i := NoColumn;
  if i <> Header.AutoSizeIndex then Header.AutoSizeIndex := i;

  FCol := Moved(FCol);
  FSelAnchorCol := Moved(FSelAnchorCol);
end;

procedure TTyCustomStringGrid.SwapRows(ARow1, ARow2: Integer);
var
  j: Integer;
  tmp: string;
  a1, a2: TTyGridCellAttr;
  k1, k2: string;
  map: array of Integer;
begin
  { 整个操作算**一条**撤销记录:它内部搬很多格子,逐格记的话
    用户得按几十次 Ctrl+Z 才退得回来。批量重画的边界与撤销事务的边界
    本来就该是同一个。 }
  BeginUpdate;
  try
  if ARow1 = ARow2 then Exit;
  if (ARow1 < 0) or (ARow1 >= RowCount) then Exit;
  if (ARow2 < 0) or (ARow2 >= RowCount) then Exit;
  EndEdit(True);
  BeginUpdateOrder;
  try
    for j := 0 to Header.Columns.Count - 1 do
    begin
      tmp := Cells[j, ARow1];
      Cells[j, ARow1] := Cells[j, ARow2];
      Cells[j, ARow2] := tmp;
      { 属性也要跟着换 —— 只换文字的话合并区/底色会留在原地。 }
      k1 := CellKey(j, ARow1);
      k2 := CellKey(j, ARow2);
      a1 := FAttrs.Find(k1);
      a2 := FAttrs.Find(k2);
      if (a1 <> nil) or (a2 <> nil) then
      begin
        FAttrs.MoveEntry(k1, CellKey(j, -1));       { 借一个不可能的行号当中转 }
        FAttrs.MoveEntry(k2, k1);
        FAttrs.MoveEntry(CellKey(j, -1), k2);
      end;
    end;
    { 行高、隐藏标记这些**按行**记账的东西不是格属性,上面那个循环够不着它们。
      走统一的置换收口 —— 从前这里只手搬了行高,隐藏标记留在旧下标上,
      于是换过去的那一行凭空消失、藏着的那一行冒了出来。 }
    SetLength(map, RowCount);
    for j := 0 to RowCount - 1 do map[j] := j;
    map[ARow1] := ARow2;
    map[ARow2] := ARow1;
    PermuteRowState(map);
    { #169:光标与锚点记的是数据行 —— 跟着那条记录走(MoveRow 与拖行都走这里)。 }
    if FRow = ARow1 then FRow := ARow2
    else if FRow = ARow2 then FRow := ARow1;
    if FSelAnchorRow = ARow1 then FSelAnchorRow := ARow2
    else if FSelAnchorRow = ARow2 then FSelAnchorRow := ARow1;
  finally
    EndUpdateOrder;
  end;
  finally
    EndUpdate;
  end;
end;

procedure TTyCustomStringGrid.MoveRow(AFrom, ATo: Integer);
var
  i: Integer;
begin
  { 整个操作算**一条**撤销记录:它内部搬很多格子,逐格记的话
    用户得按几十次 Ctrl+Z 才退得回来。批量重画的边界与撤销事务的边界
    本来就该是同一个。 }
  BeginUpdate;
  try
  if AFrom = ATo then Exit;
  if (AFrom < 0) or (AFrom >= RowCount) then Exit;
  if (ATo < 0) or (ATo >= RowCount) then Exit;
  { 用相邻交换走过去:比"抽出来再插回去"少一套搬迁逻辑,
    行数级别的移动次数完全够用。 }
  BeginUpdateOrder;
  try
    if ATo > AFrom then
      for i := AFrom to ATo - 1 do SwapRows(i, i + 1)
    else
      for i := AFrom downto ATo + 1 do SwapRows(i, i - 1);
  finally
    EndUpdateOrder;
  end;
  finally
    EndUpdate;
  end;
end;

procedure TTyCustomStringGrid.MoveColumn(AFrom, ATo: Integer);
var
  oldPos: Cardinal;
begin
  if (AFrom < 0) or (AFrom >= Header.Columns.Count) then Exit;
  if (ATo < 0) or (ATo >= Header.Columns.Count) then Exit;
  { 与拖列头同一条规矩:不出冻结带、不出分组(#111)。 }
  if (AFrom = ATo) or not ColumnMoveAllowed(AFrom, ATo) then Exit;
  { 列的顺序交给列模型自己管(AdjustPosition 早就建好了),
    单元格内容按**索引**存,所以不用搬。
    撤销记的是这一列**原来站的位置**,不是"挪到了哪一列那儿":
    跨过不止一列的换位,反着挪一次回不到原样(#111)。 }
  oldPos := TTyColumn(Header.Columns.Items[AFrom]).Position;
  Header.Columns.AdjustPosition(TTyColumn(Header.Columns.Items[AFrom]),
    TTyColumn(Header.Columns.Items[ATo]).Position);
  RecordColumnUndo(gukColMove, AFrom, Integer(oldPos));
  Invalidate;
end;

procedure TTyCustomStringGrid.CutToClipboard;
var
  pos, dataRow, colIdx, p: Integer;
  sel: TRect;
begin
  CopySelectionToClipboard;
  { ReadOnly 下剪切**退化为复制**:剪贴板照拿选区(上一行已经拿了),表里一格不清。
    与 TTyEdit.CutToClipboard 完全同规(Edit.pas:1684 `if FReadOnly then begin
    CopyToClipboard; Exit end`)——"只读=能看能拷、不能改"是本库每个编辑控件的含义。
    LCL 的网格在 EditingAllowed=False 时剪切干脆什么都不做(grids.pas:11753),
    这里保住复制那一半,跟自己库里的编辑控件对齐,不跟 LCL 的网格。
    放在 BeginUpdate 之前:被拒的手势不该开事务(空事务虽被 PushUndoStep 丢弃,
    但"否决在开事务之前"是 InsertRow 起就立下的规矩)。 }
  if FReadOnly then Exit;
  { 剪掉一片 = **一条**撤销记录。逐格记的话,剪 20 格要按 20 次 Ctrl+Z。
    #140: exactly the cells Copy put on the clipboard (ClipboardRect) -- it cleared every
    selected cell, the Ctrl+click blocks and, in row selection, whole rows, while the clipboard
    held one block, or one column. }
  sel := ClipboardRect;
  BeginUpdate;
  try
    for pos := sel.Top to sel.Bottom do
    begin
      dataRow := DisplayToData(pos);
      if dataRow < 0 then Continue;
      for p := sel.Left to sel.Right do
      begin
        colIdx := ColumnAtPlace(p);
        if (colIdx >= 0) and not IsHiddenColumn(colIdx)
           and CanEditCell(colIdx, dataRow) then    { 只读格不清;#168:也问 OnCanEditCell }
          SetEditText(colIdx, dataRow, '');
      end;
    end;
  finally
    EndUpdate;
  end;
  Invalidate;
end;

function TTyCustomStringGrid.CanInsertRow(ARow: Integer): Boolean;
begin
  Result := True;
  if Assigned(FOnCanInsertRow) then FOnCanInsertRow(Self, ARow, Result);
end;

function TTyCustomStringGrid.CanDeleteRow(ARow: Integer): Boolean;
begin
  Result := True;
  if Assigned(FOnCanDeleteRow) then FOnCanDeleteRow(Self, ARow, Result);
end;

procedure TTyCustomStringGrid.InsertRow(ARow: Integer);
begin
  { 整个操作算**一条**撤销记录:它内部搬很多格子,逐格记的话
    用户得按几十次 Ctrl+Z 才退得回来。批量重画的边界与撤销事务的边界
    本来就该是同一个。 }
  if (ARow < 0) or (ARow > RowCount) then Exit;
  if not CanInsertRow(ARow) then Exit;   { 否决要在开事务**之前**,别留个空事务 }
  BeginUpdate;
  try
  EndEdit(True);
  ShiftCells(ARow, 1, True);
  RowCount := RowCount + 1;
  InvalidateOrder;
  Invalidate;
  finally
    EndUpdate;
  end;
end;

procedure TTyCustomStringGrid.DeleteRow(ARow: Integer);
begin
  { 整个操作算**一条**撤销记录:它内部搬很多格子,逐格记的话
    用户得按几十次 Ctrl+Z 才退得回来。批量重画的边界与撤销事务的边界
    本来就该是同一个。 }
  if (ARow < 0) or (ARow >= RowCount) then Exit;
  if not CanDeleteRow(ARow) then Exit;
  BeginUpdate;
  try
  EndEdit(False);
  ShiftCells(ARow, -1, True);
  RowCount := RowCount - 1;
  if FRow > RowCount - 1 then FRow := RowCount - 1;
  if FRow < 0 then FRow := 0;
  InvalidateOrder;
  Invalidate;
  finally
    EndUpdate;
  end;
end;

procedure TTyCustomStringGrid.InsertColumn(ACol: Integer);
var
  c: TTyColumn;
begin
  { 整个操作算**一条**撤销记录:它内部搬很多格子,逐格记的话
    用户得按几十次 Ctrl+Z 才退得回来。批量重画的边界与撤销事务的边界
    本来就该是同一个。 }
  BeginUpdate;
  try
  if (ACol < 0) or (ACol > Header.Columns.Count) then Exit;
  EndEdit(True);
  Inc(FColumnsReshaping);
  try
  ShiftCells(ACol, 1, False);
  c := Header.Columns.Add;
  { 新列按 DefaultColWidth 起宽(LCL 的 DefaultColWidth 就管这件事)。
    TTyColumn.Create 里那个 100 仍在,但那是"没人管的时候的宽度";
    网格有意见时该由网格说了算,否则这个属性只在设计器里好看。 }
  c.Width := GetDefaultColWidth;
  c.Index := ACol;
  finally
    Dec(FColumnsReshaping);
  end;
  { **在格子搬移之后**记 —— 撤销是倒序应用的,这一条要最先跑
    (先把列去掉,后面的 gukCell 条目才有正确的落点)。 }
  RecordColumnUndo(gukColInsert, ACol);
  Invalidate;
  finally
    EndUpdate;
  end;
end;

procedure TTyCustomStringGrid.DeleteColumn(ACol: Integer);
var
  snap: TTyGridColumnSnapshot;
begin
  { 整个操作算**一条**撤销记录:它内部搬很多格子,逐格记的话
    用户得按几十次 Ctrl+Z 才退得回来。批量重画的边界与撤销事务的边界
    本来就该是同一个。 }
  BeginUpdate;
  try
  if (ACol < 0) or (ACol >= Header.Columns.Count) then Exit;
  EndEdit(False);
  { 快照要在**删之前**取(那时列还在),条目要在**删之后**入栈
    (撤销倒序应用,列得先回来,后面的 gukCell 才有地方放)。 }
  snap := SnapshotColumn(ACol);
  Inc(FColumnsReshaping);
  try
    ShiftCells(ACol, -1, False);
    Header.Columns.Delete(ACol);
  finally
    Dec(FColumnsReshaping);
  end;
  if FCol > Header.Columns.Count - 1 then FCol := Header.Columns.Count - 1;
  if FCol < 0 then FCol := 0;
  if FSelAnchorCol > Header.Columns.Count - 1 then FSelAnchorCol := Header.Columns.Count - 1;
  if FSelAnchorCol < 0 then FSelAnchorCol := 0;
  KeepCursorOffHiddenColumn;   { #169:接替它的那一列可能是藏着的 }
  RecordColumnUndo(gukColDelete, ACol, -1, snap);
  Invalidate;
  finally
    EndUpdate;
  end;
end;

{ 按内容(含换行)把行高调到刚好放得下。

  测量用的是**和绘制同一套排版** —— 都走 BGRA 的 TTextStyle + Wordbreak,
  所以不会出现"算出来的高度放不下实际画出来的字"。自己另写一套换行算法
  是这里最容易踩的坑。 }
procedure TTyCustomStringGrid.AutoFitRow(ARow: Integer);
var
  bmp: TBGRABitmap;
  cS: TTyStyleSet;
  colIdx, w, need, best, padL, padR, lineH: Integer;
  txt: string;
  wrap: Boolean;
  ap: TTyGridCellAppearance;
  st: TTextStyle;
  r: TRect;
begin
  if (ARow < 0) or (ARow >= RowCount) then Exit;
  cS := GridPart('TyGridCell', []);
  padL := ScaleI(cS.Padding.Left);
  padR := ScaleI(cS.Padding.Right);

  best := ScaleI(DefaultRowHeight);
  bmp := TBGRABitmap.Create(1, 1);
  try
    TyConfigureTextFont(bmp, cS.FontName, ResolveFontSize(cS), cS.FontWeight, Dpi);
    lineH := bmp.TextSize('Ag').cy;
    if lineH < 1 then lineH := 1;

    for colIdx := 0 to Header.Columns.Count - 1 do
    begin
      if not ColumnShown(colIdx) then Continue;   { #344 }
      txt := GetCellText(colIdx, ARow);
      if txt = '' then Continue;

      w := ColumnWidthPx(colIdx) - padL - padR;
      if w <= 0 then Continue;

      wrap := FWordWrap;
      if Assigned(FOnGetCellWordWrap) then FOnGetCellWordWrap(Self, colIdx, ARow, wrap);
      if not wrap then
      begin
        need := lineH;
      end
      else
      begin
        { 让 BGRA 自己按同样的 TTextStyle 排一遍,量出实际用了几行。
          做法:给一个足够高的框调 TextRect 是量不出高度的,所以按宽度切词 ——
          用同一支字体逐词累加,与 Wordbreak 的断法一致(空格/CJK 处断)。 }
        need := lineH * TyCountWrappedLines(bmp, txt, w);
      end;
      Inc(need, ScaleI(4));      { 上下各留一点气 }
      if need > best then best := need;
    end;
  finally
    bmp.Free;
  end;

  RowHeights[ARow] := UnscaleI(best);
end;

procedure TTyCustomStringGrid.AutoFitRows;
var
  i: Integer;
begin
  { 全表一次自适应 = **一条**撤销记录。行高有记录点,逐行调的话
    十万行的表就是十万条 —— 与涂色/粘贴/批量增删行同一族。 }
  BeginUpdate;
  try
    for i := 0 to RowCount - 1 do AutoFitRow(i);
  finally
    EndUpdate;
  end;
end;

procedure TTyCustomStringGrid.AutoFitColumnWidth(ACol: Integer);
begin
  AutoFitColumn(ACol);
end;

procedure TTyCustomStringGrid.AutoFitColumn(ACol: Integer);
begin
  if (ACol < 0) or (ACol >= Header.Columns.Count) then Exit;
  { 走 ColWidths:网格级的 MinColWidth/MaxColWidth 也管自适应(#127),与拖动同规则。 }
  ColWidths[ACol] := ContentFitWidth(ACol);
  UpdateScrollBars;
  Invalidate;
end;

procedure TTyCustomStringGrid.AutoSizeColumns;
var
  i: Integer;
begin
  BeginUpdate;
  try
    for i := 0 to Header.Columns.Count - 1 do
      if TTyColumn(Header.Columns.Items[i]).Visible then AutoFitColumn(i);
  finally
    EndUpdate;
  end;
end;

procedure TTyCustomStringGrid.CollectColumnTexts(ACol: Integer; ATexts: TStrings);
var
  keys: TStringList;
  i, sep, c, r: Integer;
  k: string;
begin
  { 只量**写过的**格 —— 稀疏存储让百万行空表也只走几条记录,不必扫全表。 }
  keys := TStringList.Create;
  try
    SnapshotCellKeys(keys);
    for i := 0 to keys.Count - 1 do
    begin
      k := keys[i];
      sep := Pos(':', k);
      c := StrToIntDef(Copy(k, 1, sep - 1), -1);
      if c <> ACol then Continue;
      r := StrToIntDef(Copy(k, sep + 1, MaxInt), -1);
      ATexts.Add(GetCellText(ACol, r));
    end;
  finally
    keys.Free;
  end;
end;

function TTyCustomStringGrid.ContentFitWidth(ACol: Integer): Integer;
var
  bmp: TBGRABitmap;
  cSty, hSty: TTyStyleSet;
  texts: TStringList;

  function TextW(const AText: string; const AStyle: TTyStyleSet): Integer;
  begin
    if AText = '' then Exit(0);
    TyConfigureTextFont(bmp, AStyle.FontName, ResolveFontSize(AStyle),
      AStyle.FontWeight, Dpi);
    Result := bmp.TextSize(AText).cx;
  end;

var
  widest, w, i: Integer;
begin
  Result := 0;
  if (ACol < 0) or (ACol >= Header.Columns.Count) then Exit;
  { 1x1 的临时位图只用来量文字 —— 不需要画布,也不需要窗口句柄。 }
  bmp := TBGRABitmap.Create(1, 1);
  texts := TStringList.Create;
  try
    cSty := GridPart('TyGridCell', []);
    hSty := GridPart('TyGridHeader', []);

    widest := TextW(TTyColumn(Header.Columns.Items[ACol]).Text, hSty);
    CollectColumnTexts(ACol, texts);
    for i := 0 to texts.Count - 1 do
    begin
      w := TextW(texts[i], cSty);
      if w > widest then widest := w;
    end;
  finally
    texts.Free;
    bmp.Free;
  end;

  { 加上左右内边距与一点余量,再换回逻辑像素。 }
  widest := widest + ScaleI(cSty.Padding.Left + cSty.Padding.Right) + ScaleI(8);
  Result := UnscaleI(widest);
end;

{ ---- 分组 ----------------------------------------------------------------- }

procedure TTyCustomStringGrid.GroupByColumn(ACol: Integer);
begin
  EndEdit(True);
  { 单列分组就是多列的退化情形 —— 只留一条路径,免得两套实现日后走样。 }
  if (ACol < 0) or (ACol >= Header.Columns.Count) then GroupByColumns([])
  else GroupByColumns([ACol]);
end;

procedure TTyCustomStringGrid.UngroupRows;
begin
  GroupByColumn(-1);
end;

function TTyCustomStringGrid.GroupCount: Integer;
begin
  EnsureOrder;
  Result := Length(FGroups);
end;

function TTyCustomStringGrid.GroupInfo(AIndex: Integer): TTyGridGroupInfo;
begin
  EnsureOrder;
  if (AIndex >= 0) and (AIndex < Length(FGroups)) then
    Result := FGroups[AIndex]
  else
  begin
    Result.Key := '';
    Result.Count := 0;
    Result.Collapsed := False;
  end;
end;

function TTyCustomStringGrid.IsGroupRow(APos: Integer; out AGroupIndex: Integer): Boolean;
begin
  EnsureOrder;
  AGroupIndex := -1;
  Result := RowKindAt(APos, AGroupIndex) = grkGroup;
  if not Result then AGroupIndex := -1;
end;

function TTyCustomStringGrid.RowKindAt(APos: Integer; out AGroupIndex: Integer): TTyGridRowKind;
var
  v: Integer;
begin
  EnsureOrder;
  AGroupIndex := -1;
  Result := grkData;
  if (APos < 0) or (APos >= Length(FOrder)) then Exit;
  v := FOrder[APos];
  if v >= 0 then Exit;
  AGroupIndex := -v - 1;
  Result := grkGroup;
  if FTreeFooters then
  begin
    { #358: a tree's order has no groups: its synthetic rows are its nodes' footers, coded
      -(node + 1) }
    Result := grkTreeFooter;
    Exit;
  end;
  if AGroupIndex >= Length(FGroups) then
  begin
    Dec(AGroupIndex, Length(FGroups));
    Result := grkGroupFooter;
  end;
end;

function TTyCustomStringGrid.IsGroupFooterRow(APos: Integer; out AGroupIndex: Integer): Boolean;
begin
  Result := RowKindAt(APos, AGroupIndex) = grkGroupFooter;
  if not Result then AGroupIndex := -1;
end;

function TTyCustomStringGrid.ShowsRowNumber(APos: Integer): Boolean;
var
  gi: Integer;
begin
  { A footer row is not a row of the table: it has no number. (A heading row keeps the one
    it always had.) #358: nor has a tree's footer row. }
  Result := (FGroupFooterCount = 0)
    or not (RowKindAt(APos, gi) in [grkGroupFooter, grkTreeFooter]);
end;

function TTyCustomStringGrid.HasRowLineGaps: Boolean;
begin
  Result := GetGroupCol >= 0;
end;

{ #273: a heading row is one band: from its leading edge to where its caption ends (the gap
  after it included -- the extent the covered columns are worked out from) no vertical grid
  line crosses it. Further on, where subtotals sit under their columns, the lines stay. }
function TTyCustomStringGrid.RowLineGap(APos: Integer; const M: TTyGridMetrics;
  out AFrom, ATo: Integer): Boolean;
var
  g, ppi, right: Integer;
  gS: TTyStyleSet;
  covered: TBooleanDynArray;
  txt: string;
  r: TRect;
begin
  AFrom := 0;
  ATo := 0;
  Result := IsGroupRow(APos, g);
  if not Result then Exit;
  { #349: a heading that draws no subtotals is one band across the whole row }
  if not GroupRowShowsSubtotals(g) then
  begin
    AFrom := 0;
    ATo := M.ClientW;
    Exit;
  end;
  gS := GridPart('TyGridGroupRow', CurrentStates);
  txt := GroupCaptionLayout(g, M, gS, covered);
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  right := GroupCaptionLeft(g) + TyMeasureRenderedTextWidth(txt, gS.FontName,
    ResolveFontSize(gS), gS.FontWeight, ppi) + ScaleI(6);
  r := ToScreenRect(Rect(0, 0, right, 0));
  AFrom := r.Left;
  ATo := r.Right;
end;

function TTyCustomStringGrid.RowNumberAt(APos: Integer): Integer;
var
  lo, hi, mid: Integer;
begin
  Result := inherited RowNumberAt(APos);
  EnsureOrder;
  if FGroupFooterCount = 0 then Exit;
  { #274: a footer uses up no number -- less one for every footer above APos (FFooterPos is
    in display order) }
  lo := 0;
  hi := High(FFooterPos) + 1;
  while lo < hi do
  begin
    mid := (lo + hi) div 2;
    if FFooterPos[mid] < APos then lo := mid + 1 else hi := mid;
  end;
  Dec(Result, lo);
end;

procedure TTyCustomStringGrid.SetGroupFooters(AValue: TTyGridGroupFooters);
begin
  if FGroupFooters = AValue then Exit;
  FGroupFooters := AValue;
  if Length(FGroupCols) = 0 then Exit;
  InvalidateOrder;
  UpdateScrollBars;
  Invalidate;
end;

procedure TTyCustomStringGrid.SetHideGroupedColumns(AValue: Boolean);
begin
  if FHideGroupedColumns = AValue then Exit;
  FHideGroupedColumns := AValue;
  if Length(FGroupCols) = 0 then Exit;
  ColumnsShownChanged;
  if not (csLoading in ComponentState) then KeepCursorOffHiddenColumn;
end;

function TTyCustomStringGrid.ColumnKeptOut(AColumn: TTyColumn): Boolean;
begin
  Result := False;
  if not FHideGroupedColumns or (AColumn = nil) then Exit;
  { The column's own GroupIndex, which the grouping is worked out from (#343): asked of every
    column on every row painted, so in constant time -- not its Index (a scan of the
    collection) looked up in FGroupCols. Reading it regroups nothing (not GroupColsNow: this
    is asked while the columns are laid out, and a regrouping from in here would drop the
    layout being built). }
  Result := (AColumn is TTyGridColumn) and (TTyGridColumn(AColumn).FGroupLevel > 0);
end;

function TTyCustomStringGrid.GroupCaption(AGroupIndex: Integer): string;
var
  covered: TBooleanDynArray;
begin
  EnsureOrder;
  Result := GroupCaptionLayout(AGroupIndex, GridMetrics,
    GridPart('TyGridGroupRow', CurrentStates), covered);
end;

function TTyCustomStringGrid.GroupCaptionLeft(AGroupIndex: Integer): Integer;
var
  lvl: Integer;
begin
  { The mark's slot (GroupToggleRect: 4 px in, one indent step per level, 12 px wide) and
    a 6 px gap after it. }
  lvl := 0;
  if (AGroupIndex >= 0) and (AGroupIndex <= High(FGroups)) then lvl := FGroups[AGroupIndex].Level;
  Result := ScaleI(4) + lvl * ScaleI(StyleMetric('--grid-group-indent', 14))
    + ScaleI(12) + ScaleI(6);
end;

{ #273: whether Format(AFormat, ...) reaches argument AIndex -- by an index ('%3:s') or in
  sequence (the fourth conversion of '%s %d %s %s'), a '*' width or precision taking one as
  well, as SysUtils.Format counts them. A width ('%3d') is no argument, nor '%%'. }
function FormatUsesArgument(const AFormat: string; AIndex: Integer): Boolean;
var
  i, j, n, arg: Integer;

  function Takes: Boolean;
  begin
    Result := arg = AIndex;
    Inc(arg);
  end;

begin
  Result := False;
  n := Length(AFormat);
  arg := 0;
  i := 1;
  while i <= n do
  begin
    if AFormat[i] <> '%' then begin Inc(i); Continue; end;
    Inc(i);
    if i > n then Break;
    if AFormat[i] = '%' then begin Inc(i); Continue; end;
    { an index: digits (or '*') and a colon }
    j := i;
    while (j <= n) and (AFormat[j] in ['0'..'9']) do Inc(j);
    if (j <= n) and (j > i) and (AFormat[j] = ':') then
    begin
      arg := StrToIntDef(Copy(AFormat, i, j - i), 0);
      i := j + 1;
    end
    else if (i < n) and (AFormat[i] = '*') and (AFormat[i + 1] = ':') then
    begin
      if Takes then Exit(True);
      Inc(i, 2);
    end;
    if (i <= n) and (AFormat[i] = '-') then Inc(i);
    { width }
    if (i <= n) and (AFormat[i] = '*') then
    begin
      if Takes then Exit(True);
      Inc(i);
    end
    else
      while (i <= n) and (AFormat[i] in ['0'..'9']) do Inc(i);
    { precision }
    if (i <= n) and (AFormat[i] = '.') then
    begin
      Inc(i);
      if (i <= n) and (AFormat[i] = '*') then
      begin
        if Takes then Exit(True);
        Inc(i);
      end
      else
        while (i <= n) and (AFormat[i] in ['0'..'9']) do Inc(i);
    end;
    { the conversion itself }
    if i > n then Break;
    if Takes then Exit(True);
    Inc(i);
  end;
end;

function TTyCustomStringGrid.GroupCaptionLayout(AGroupIndex: Integer;
  const M: TTyGridMetrics; const AStyle: TTyStyleSet; out ACovered: TBooleanDynArray): string;
var
  base: string;
  i, l, w, start, right, ppi: Integer;
  colR: TRect;
  appendable, grew, any, anyMissing: Boolean;
  gen: Cardinal;
  missing: TBooleanDynArray;
begin
  SetLength(ACovered, Header.Columns.Count);
  for i := 0 to High(ACovered) do ACovered[i] := False;
  EnsureOrder;
  gen := FGroupsGen;
  base := GroupBaseCaption(AGroupIndex);
  Result := base;
  { no subtotal under any column: nothing to cover. #349: nor when a footer row carries them
    -- the caption then runs across the row }
  if not GroupRowShowsSubtotals(AGroupIndex) then Exit;
  { #276: a host event in the caption regrouped -- AGroupIndex is no group of the grid's now }
  if gen <> FGroupsGen then Exit;
  if (AGroupIndex < 0) or (AGroupIndex > High(FGroups)) then Exit;
  { A format that writes the subtotals itself (argument 3) gets nothing appended; the
    subtotals it covers are still kept from being drawn under it.
    #273: argument 3 is what Format reaches as its fourth argument -- '%3:s', or in
    sequence -- not any '%3' ('%3d' is a width). And a covered subtotal never vanishes: one
    the caption that comes out does not hold (OnGetGroupText may have rewritten it) is
    appended all the same. }
  appendable := not FormatUsesArgument(FGroupRowFormat, 3);
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  start := GroupCaptionLeft(AGroupIndex);
  any := False;
  SetLength(missing, Length(ACovered));
  repeat
    if any then
    begin
      anyMissing := False;
      for i := 0 to High(ACovered) do
      begin
        missing[i] := ACovered[i]
          and (appendable or (Pos(GroupFooterText(AGroupIndex, i), base) = 0));
        if gen <> FGroupsGen then Exit;
        if missing[i] then anyMissing := True;
      end;
      if anyMissing then
        Result := base + ' (' + JoinedSubtotals(AGroupIndex, missing) + ')';
    end;
    right := start + TyMeasureRenderedTextWidth(Result, AStyle.FontName,
      ResolveFontSize(AStyle), AStyle.FontWeight, ppi) + ScaleI(6);
    grew := False;
    for i := 0 to Header.Columns.Count - 1 do
    begin
      if ACovered[i] then Continue;
      if not ColumnShown(i) then Continue;   { #344 }
      if GroupFooterText(AGroupIndex, i) = '' then Continue;
      if gen <> FGroupsGen then Exit;
      l := ColumnLeftPx(i);
      w := ColumnWidthPx(i);
      if not ClipColToBody(M, i, l, w) then Continue;
      if (l >= M.ClientW) or (l + w <= 0) then Continue;
      { The same rectangle the subtotal would be drawn in, in reading space. }
      colR := ToReadingRect(Rect(l, 0, l + w, 0));
      if (colR.Left < right) and (colR.Right > start) then
      begin
        ACovered[i] := True;
        any := True;
        grew := True;
      end;
    end;
  until not grew;
end;

function TTyCustomStringGrid.GroupBaseCaption(AGroupIndex: Integer): string;
var
  info: TTyGridGroupInfo;
  key: string;
  saved: Integer;
  gen: Cardinal;
begin
  Result := '';
  info := GroupInfo(AGroupIndex);    { brings the order up to date }
  if (AGroupIndex < 0) or (AGroupIndex > High(FGroups)) then Exit;
  gen := FGroupsGen;
  key := GroupKeyCaption(AGroupIndex);      { #354: a date interval's year, month or day }
  if Trim(key) = '' then key := rsGridGroupBlank;
  { GroupRowText stays the one place a caption is formatted (a subclass may override it);
    FCaptionGroup lets its default reach the column's caption and the subtotals. }
  saved := FCaptionGroup;
  FCaptionGroup := AGroupIndex;
  try
    Result := GroupRowText(key, info.Count);
  finally
    FCaptionGroup := saved;
  end;
  { #276: a subtotal's host regrouped meanwhile: the index is not handed on }
  if gen <> FGroupsGen then Exit;
  if Assigned(FOnGetGroupText) then FOnGetGroupText(Self, AGroupIndex, Result);
end;

function TTyCustomStringGrid.JoinedSubtotals(AGroupIndex: Integer;
  const AOnly: TBooleanDynArray): string;
var
  p, c: Integer;
  txt: string;
  gen: Cardinal;
begin
  Result := '';
  EnsureOrder;
  gen := FGroupsGen;
  for p := 0 to Header.Columns.Count - 1 do
  begin
    c := ColumnAtPlace(p);
    if (c < 0) or (c >= Header.Columns.Count) then Continue;
    { #282: a hidden column's subtotal is not drawn, so it is not joined either }
    if not ColumnShown(c) then Continue;   { #344 }
    if (Length(AOnly) > 0) and ((c > High(AOnly)) or not AOnly[c]) then Continue;
    txt := GroupFooterText(AGroupIndex, c);
    if gen <> FGroupsGen then Exit;      { #276: a host regrouped: the index is stale }
    if txt = '' then Continue;
    if Result <> '' then Result := Result + ', ';
    Result := Result + txt;
  end;
end;

procedure TTyCustomStringGrid.SetOnGetGroupKey(AValue: TTyGridGroupKeyEvent);
begin
  if (TMethod(FOnGetGroupKey).Code = TMethod(AValue).Code)
     and (TMethod(FOnGetGroupKey).Data = TMethod(AValue).Data) then Exit;
  FOnGetGroupKey := AValue;
  if Length(FGroupCols) = 0 then Exit;
  InvalidateOrder;     { the groups are cut by other keys now }
  UpdateScrollBars;
  Invalidate;
end;

procedure TTyCustomStringGrid.ChangeGroups(const APaths: array of string;
  const ACollapse: array of Boolean; const AHints: array of Integer);
var
  i, g, k, n: Integer;
  allow, isCollapsed: Boolean;
  done: array of string;
  doneCollapse: array of Boolean;
  doneHint: array of Integer;
  grouping: Cardinal;
  paths: array of string;
  keepPath: string;
  keepTop: Integer;
  keepR: TRect;
  keepRow: TTyGridPinnedRow;
begin
  { #276: references of our own -- a caller may hand a group record's own Path, and a host
    event below that rebuilds the groups frees it }
  SetLength(paths, Length(APaths));
  for i := 0 to High(APaths) do paths[i] := APaths[i];
  { #355: a group toggled while its heading is pinned: its heading takes the place of the
    pinned row afterwards (collapsed, it would scroll away above otherwise) }
  keepPath := '';
  keepTop := 0;
  if FStickyGroupRows and (Length(paths) > 0) then
  begin
    EnsureOrder;
    if Length(AHints) > 0 then g := GroupIndexOfPath(paths[0], AHints[0])
    else g := GroupIndexOfPath(paths[0]);
    if (g >= 0) and PinnedRowOf(GroupHeadingPos(g), keepRow) then
    begin
      keepPath := paths[0];
      { where it was pinned -- not higher than it is seen (a row pushed up under an outer one) }
      keepTop := Max(keepRow.Top, RowViewTop(GroupHeadingPos(g), GridMetrics));
    end;
  end;
  SetLength(done, Length(APaths));
  SetLength(doneCollapse, Length(APaths));
  SetLength(doneHint, Length(APaths));
  n := 0;
  { #276: a host that regroups or ungroups inside one of the events ends the call -- the
    paths it was given are of groups that are gone (and the collapsed list went with them). }
  grouping := FGroupingGen;
  for i := 0 to High(APaths) do
  begin
    { The state is read from FCollapsed, not from a group record: an earlier group of this
      very call has already changed it, and a host's ...ing event may have dropped the
      order (rows added under a group it opens). Each group is found again by its path. }
    isCollapsed := IsPathCollapsed(paths[i], GroupPathLevel(paths[i]));    { #352 }
    if isCollapsed = ACollapse[i] then Continue;
    if i <= High(AHints) then g := GroupIndexOfPath(paths[i], AHints[i])
    else g := GroupIndexOfPath(paths[i]);
    if g < 0 then Continue;
    allow := True;
    if ACollapse[i] then
    begin
      if Assigned(FOnGroupCollapsing) then FOnGroupCollapsing(Self, g, allow);
    end
    else if Assigned(FOnGroupExpanding) then FOnGroupExpanding(Self, g, allow);
    if FGroupingGen <> grouping then Exit;
    if not allow then Continue;
    SetPathCollapsed(paths[i], ACollapse[i]);     { #352: both lists; read afresh }
    done[n] := paths[i];
    doneCollapse[n] := ACollapse[i];
    doneHint[n] := g;
    Inc(n);
  end;
  if n = 0 then Exit;
  { One rebuild for the whole call, then the done events with the groups' new indexes. }
  InvalidateOrder;
  UpdateScrollBars;
  Invalidate;
  EnsureOrder;
  if keepPath <> '' then      { #355 }
  begin
    g := GroupIndexOfPath(keepPath);
    if g >= 0 then
    begin
      keepR := TyGridRowRect(GroupHeadingPos(g), GridMetrics);
      if (GroupHeadingPos(g) >= 0) and (keepR.Top <> keepTop) then
        SetScrollY(FScrollY + (keepR.Top - keepTop));
    end;
  end;
  for i := 0 to n - 1 do
  begin
    if FGroupingGen <> grouping then Exit;
    g := GroupIndexOfPath(done[i], doneHint[i]);
    if g < 0 then Continue;
    if doneCollapse[i] then
    begin
      if Assigned(FOnGroupCollapsed) then FOnGroupCollapsed(Self, g);
    end
    else if Assigned(FOnGroupExpanded) then FOnGroupExpanded(Self, g);
  end;
end;

{ ---- #352: groups that start collapsed ----------------------------------- }

procedure TTyCustomStringGrid.SetGroupsExpandedLevels(AValue: Integer);
begin
  if AValue < -1 then AValue := -1;
  if FGroupsExpandedLevels = AValue then Exit;
  FGroupsExpandedLevels := AValue;
  { applied to every group again: the toggles made under the old rule are let go }
  FCollapsed.Clear;
  FOpenedGroups.Clear;
  if Length(FGroupCols) = 0 then Exit;
  InvalidateOrder;
  UpdateScrollBars;
  Invalidate;
end;

function TTyCustomStringGrid.GroupPathLevel(const APath: string): Integer;
var
  i, n: Integer;
begin
  { one 'length:key' part per level (GroupPathPart) }
  Result := -1;
  i := 1;
  while i <= Length(APath) do
  begin
    Inc(Result);
    n := 0;
    while (i <= Length(APath)) and (APath[i] in ['0'..'9']) do
    begin
      n := n * 10 + Ord(APath[i]) - Ord('0');
      Inc(i);
    end;
    Inc(i, n + 1);
  end;
  if Result < 0 then Result := 0;
end;

function TTyCustomStringGrid.IsPathCollapsed(const APath: string; ALevel: Integer): Boolean;
begin
  if (FGroupsExpandedLevels >= 0) and (ALevel >= FGroupsExpandedLevels) then
    Result := FOpenedGroups.IndexOf(APath) < 0
  else
    Result := FCollapsed.IndexOf(APath) >= 0;
end;

procedure TTyCustomStringGrid.SetPathCollapsed(const APath: string; ACollapsed: Boolean);
var
  k: Integer;
begin
  k := FCollapsed.IndexOf(APath);
  if ACollapsed then
  begin
    if k < 0 then FCollapsed.Add(APath);
  end
  else if k >= 0 then FCollapsed.Delete(k);
  k := FOpenedGroups.IndexOf(APath);
  if not ACollapsed then
  begin
    if k < 0 then FOpenedGroups.Add(APath);
  end
  else if k >= 0 then FOpenedGroups.Delete(k);
end;

function TTyCustomStringGrid.CellGroupsRows(ACol: Integer): Boolean;
var
  i: Integer;
begin
  Result := False;
  for i := 0 to High(FGroupCols) do
    if FGroupCols[i] = ACol then Exit(True);
  { #353: the groups are ordered by the subtotals of this column -- or, for gagCustom, by
    what the host makes of any columns it likes }
  if (FGroupSortColumn >= 0) and (Length(FGroupCols) > 0) and GroupSortApplies then
    Result := (ACol = FGroupSortColumn) or (ColumnAggregate(FGroupSortColumn) = gagCustom);
end;

{ ---- #353: groups ordered by a subtotal ------------------------------------ }

procedure TTyCustomStringGrid.SetGroupSortColumn(AValue: Integer);
begin
  if AValue < -1 then AValue := -1;
  if FGroupSortColumn = AValue then Exit;
  FGroupSortColumn := AValue;
  if Length(FGroupCols) = 0 then Exit;
  InvalidateOrder;
  UpdateScrollBars;
  Invalidate;
end;

function TTyCustomStringGrid.GroupSortApplies: Boolean;
begin
  Result := False;
  if (FGroupSortColumn < 0) or (FGroupSortColumn >= Header.Columns.Count) then Exit;
  if Length(FGroupCols) = 0 then Exit;
  case ColumnAggregate(FGroupSortColumn) of
    gagNone: Exit;
    gagCustom: if not Assigned(FOnAggregate) then Exit;    { nobody computes it }
  end;
  Result := True;
end;

{ BuildGroups has cut the groups in key order, in pre-order (a group's children follow it).
  Here the children of each group, and the outermost groups, are put in the order of their
  subtotals -- a stable sort, so equal ones keep the order their keys gave them -- the data
  rows are laid out again group by group, and BuildGroups cuts them once more. The groups are
  the same ones with the same paths: the collapsed stay collapsed. A subtotal that is no
  number (NaN, from OnAggregate) is placed as a blank is, before or after the others whatever
  the direction. }
procedure TTyCustomStringGrid.OrderGroupsBySubtotal;
var
  n, g, i, k, p, sortCol, depth, total, nRows: Integer;
  vals: array of Double;
  dirs: array of TTySortDirection;
  kidCount, kidStart, kids, fill, buf, parentOf, lastAt, laid: array of Integer;
  gen: Cardinal;
  txt: string;

  function Cmp(A, B: Integer): Integer;
  var
    na, nb: Boolean;
  begin
    na := IsNan(vals[A]);
    nb := IsNan(vals[B]);
    if na or nb then
    begin
      if na and nb then Exit(0);
      if (FBlanksPosition = gbpLast) = na then Exit(1) else Exit(-1);
    end;
    if vals[A] < vals[B] then Result := -1
    else if vals[A] > vals[B] then Result := 1
    else Result := 0;
    if dirs[FGroups[A].Level] = sdDescending then Result := -Result;
  end;

  procedure SortRange(ALo, AHi: Integer);
  var
    mid, a, b, j: Integer;
  begin
    if ALo >= AHi then Exit;
    mid := (ALo + AHi) div 2;
    SortRange(ALo, mid);
    SortRange(mid + 1, AHi);
    if Cmp(kids[mid], kids[mid + 1]) <= 0 then Exit;
    for j := ALo to AHi do buf[j] := kids[j];
    a := ALo;
    b := mid + 1;
    for j := ALo to AHi do
      if a > mid then begin kids[j] := buf[b]; Inc(b); end
      else if b > AHi then begin kids[j] := buf[a]; Inc(a); end
      else if Cmp(buf[a], buf[b]) <= 0 then begin kids[j] := buf[a]; Inc(a); end
      else begin kids[j] := buf[b]; Inc(b); end;
  end;

  { slot 0 holds the outermost groups, slot g + 1 the children of group g }
  procedure Lay(ASlot: Integer);
  var
    j, m, gg: Integer;
  begin
    for j := kidStart[ASlot] to kidStart[ASlot] + kidCount[ASlot] - 1 do
    begin
      gg := kids[j];
      if kidCount[gg + 1] > 0 then
        Lay(gg + 1)
      else
        for m := 0 to High(FGroups[gg].Rows) do
        begin
          laid[nRows] := FGroups[gg].Rows[m];
          Inc(nRows);
        end;
    end;
  end;

begin
  n := Length(FGroups);
  depth := Length(FGroupCols);
  if (n = 0) or (depth = 0) then Exit;
  sortCol := FGroupSortColumn;
  SetLength(dirs, depth);
  for i := 0 to depth - 1 do dirs[i] := GroupLevelDirection(i);
  { the subtotals as the grid shows them (gagCustom: OnAggregate's AValue). A host that
    changes the grid from inside OnAggregate leaves the order to be built again. }
  SetLength(vals, n);
  gen := FGroupsGen;
  for g := 0 to n - 1 do
  begin
    vals[g] := GroupAggregate(g, sortCol, txt);
    if (gen <> FGroupsGen) or FOrderChangedWhileBuilding or (Length(FGroups) <> n) then Exit;
  end;
  { each group's parent: the last group opened one level up }
  SetLength(parentOf, n);
  SetLength(lastAt, depth);
  SetLength(kidCount, n + 1);
  for i := 0 to n do kidCount[i] := 0;
  total := 0;
  for g := 0 to n - 1 do
  begin
    if FGroups[g].Level = 0 then
    begin
      p := -1;
      Inc(total, Length(FGroups[g].Rows));
    end
    else
      p := lastAt[FGroups[g].Level - 1];
    lastAt[FGroups[g].Level] := g;
    parentOf[g] := p;
    Inc(kidCount[p + 1]);
  end;
  SetLength(kidStart, n + 1);
  k := 0;
  for i := 0 to n do
  begin
    kidStart[i] := k;
    Inc(k, kidCount[i]);
  end;
  SetLength(kids, n);
  SetLength(fill, n + 1);
  for i := 0 to n do fill[i] := 0;
  for g := 0 to n - 1 do
  begin
    p := parentOf[g] + 1;
    kids[kidStart[p] + fill[p]] := g;
    Inc(fill[p]);
  end;
  SetLength(buf, n);
  for i := 0 to n do SortRange(kidStart[i], kidStart[i] + kidCount[i] - 1);
  SetLength(laid, total);
  nRows := 0;
  Lay(0);
  SetLength(laid, nRows);
  FOrder := laid;
  BuildGroups;
end;

{ ---- #354: group intervals ------------------------------------------------- }

function TTyCustomStringGrid.LevelInterval(ALevel: Integer): TTyGridGroupInterval;
var
  c: TTyGridColumn;
begin
  Result := giValue;
  if (ALevel < 0) or (ALevel > High(FGroupCols)) then Exit;
  c := GridColumn(FGroupCols[ALevel]);
  if c <> nil then Result := c.GroupInterval;
end;

function TTyCustomStringGrid.GroupKeysAsked: Boolean;
var
  lvl: Integer;
begin
  Result := Assigned(FOnGetGroupKey);
  if Result then Exit;
  for lvl := 0 to High(FGroupCols) do
    if LevelInterval(lvl) <> giValue then Exit(True);
end;

function TTyCustomStringGrid.GroupKeyCaption(AGroupIndex: Integer): string;
var
  lvl, first: Integer;
  iv: TTyGridGroupInterval;
begin
  Result := '';
  if (AGroupIndex < 0) or (AGroupIndex > High(FGroups)) then Exit;
  Result := FGroups[AGroupIndex].Key;
  lvl := FGroups[AGroupIndex].Level;
  iv := LevelInterval(lvl);
  if not (iv in [giYear, giMonth, giDay]) or (Result = '') then Exit;
  if Length(FGroups[AGroupIndex].Rows) = 0 then Exit;
  { the group is named by its first row's key (BuildGroups): that row says whose key it is }
  first := FGroups[AGroupIndex].Rows[0];
  if (lvl <= High(FGroupKeyByInterval)) and (first >= 0)
     and (first <= High(FGroupKeyByInterval[lvl])) and FGroupKeyByInterval[lvl][first] then
    Result := TyGridIntervalCaption(iv, Result);
end;

{ ---- #355: sticky group rows ---------------------------------------------- }

procedure TTyCustomStringGrid.SetStickyGroupRows(AValue: Boolean);
begin
  if FStickyGroupRows = AValue then Exit;
  FStickyGroupRows := AValue;
  { the order is built again to keep (or drop) what the pinned rows are worked out from }
  if Length(FGroupCols) > 0 then InvalidateOrder;
  Invalidate;
end;

function TTyCustomStringGrid.GroupAtLevel(APos, ALevel: Integer): Integer;
begin
  Result := -1;
  if (APos < 0) or (APos > High(FPosGroup)) then Exit;
  Result := FPosGroup[APos];
  while (Result >= 0) and (Result <= High(FGroups)) and (FGroups[Result].Level > ALevel) do
    Result := FGroupParent[Result];
  if (Result < 0) or (Result > High(FGroups)) or (FGroups[Result].Level <> ALevel) then
    Result := -1;
end;

function TTyCustomStringGrid.PinnedGroupRows(const M: TTyGridMetrics): TTyGridPinnedRows;
var
  body, hr: TRect;
  y, lvl, pos, g, n, k, depth, hp: Integer;
  ends: array of Integer;
begin
  SetLength(Result, 0);
  if not FStickyGroupRows then Exit;
  depth := Length(FGroupCols);
  { what the order was built with (BuildGroups keeps it while StickyGroupRows is on) }
  if (depth = 0) or (Length(FPosGroup) <> Length(FOrder)) or (M.RowCount <> Length(FOrder))
     or (Length(FGroupEndPos) <> Length(FGroups)) then Exit;
  body := TyGridPaneRect(M, gpBody);
  if body.Bottom <= body.Top then Exit;
  SetLength(Result, depth);
  SetLength(ends, depth);
  n := 0;
  y := body.Top;
  for lvl := 0 to depth - 1 do
  begin
    if y >= body.Bottom then Break;
    pos := TyGridRowAt(y, M);
    if pos < 0 then Break;
    { the row under the levels pinned so far, and its group at this level. Past the end of
      the group pinned one level up the row is a heading or a footer of a level above this
      one: no group of this level, the probe ends. }
    g := GroupAtLevel(pos, lvl);
    if g < 0 then Break;
    hp := GroupHeadingPos(g);
    if hp < 0 then Break;
    if hp < M.FixedRows then Continue;        { a frozen row: on screen already }
    hr := TyGridRowRect(hp, M);
    if hr.Top >= y then Break;                { on screen where it would be pinned }
    Result[n].Pos := hp;
    Result[n].Group := g;
    Result[n].Height := hr.Bottom - hr.Top;
    Result[n].Top := y;
    Result[n].Pushed := False;
    ends[n] := TyGridRowRect(FGroupEndPos[g], M).Bottom;
    Inc(y, Result[n].Height);
    Inc(n);
  end;
  SetLength(Result, n);
  { the next heading pushes a row up: it never reaches below the end of its group }
  for k := 0 to n - 1 do
    if ends[k] - Result[k].Height < Result[k].Top then
    begin
      Result[k].Top := ends[k] - Result[k].Height;
      Result[k].Pushed := True;
    end;
end;

function TTyCustomStringGrid.PinnedRowOf(APos: Integer; out ARow: TTyGridPinnedRow): Boolean;
var
  pinned: TTyGridPinnedRows;
  k: Integer;
begin
  Result := False;
  ARow := Default(TTyGridPinnedRow);
  if not FStickyGroupRows or FPinnedPass or (APos < 0) then Exit;
  pinned := PinnedGroupRows(GridMetrics);
  for k := 0 to High(pinned) do
    if pinned[k].Pos = APos then
    begin
      ARow := pinned[k];
      Exit(True);
    end;
end;

function TTyCustomStringGrid.RowPosAt(AY: Integer; const M: TTyGridMetrics): Integer;
var
  pinned: TTyGridPinnedRows;
  body: TRect;
  k: Integer;
begin
  if FStickyGroupRows and not FPinnedPass then
  begin
    body := TyGridPaneRect(M, gpBody);
    if (AY >= body.Top) and (AY < body.Bottom) then
    begin
      pinned := PinnedGroupRows(M);
      { the outer level first: it is drawn last, over an inner one sliding up under it }
      for k := 0 to High(pinned) do
        if (AY >= pinned[k].Top) and (AY < pinned[k].Top + pinned[k].Height) then
          Exit(pinned[k].Pos);
    end;
  end;
  Result := inherited RowPosAt(AY, M);
end;

{ A row is seen below the headings that would be pinned over it with it right under them: the
  groups it lies in -- all of a data row's, a footer's group and its ancestors, a heading's
  ancestors -- except those whose heading is a frozen row. }
function TTyCustomStringGrid.RowViewTop(APos: Integer; const M: TTyGridMetrics): Integer;
var
  g, gi, hp, h: Integer;
  body, r: TRect;
begin
  Result := inherited RowViewTop(APos, M);
  if not FStickyGroupRows or (Length(FGroupCols) = 0) then Exit;
  if (APos < 0) or (APos > High(FPosGroup)) or (Length(FGroupParent) <> Length(FGroups)) then
    Exit;
  g := FPosGroup[APos];
  if RowKindAt(APos, gi) = grkGroup then g := FGroupParent[g];
  while (g >= 0) and (g <= High(FGroups)) do
  begin
    hp := GroupHeadingPos(g);
    if hp >= M.FixedRows then
    begin
      r := TyGridRowRect(hp, M);
      Inc(Result, r.Bottom - r.Top);
    end;
    g := FGroupParent[g];
  end;
  { a body too short for the headings and the row: as much of the row as there is room for }
  body := TyGridPaneRect(M, gpBody);
  r := TyGridRowRect(APos, M);
  h := r.Bottom - r.Top;
  if Result > body.Bottom - h then Result := body.Bottom - h;
end;

function TTyCustomStringGrid.PinnedBandBottom(const M: TTyGridMetrics): Integer;
var
  body: TRect;
begin
  Result := 0;
  if not FStickyGroupRows or (Length(FGroupCols) = 0) then Exit;
  { as tall as the pinned rows can be, one heading per level: the band drawn anew holds the
    pinned rows of the frame before as well as of this one }
  body := TyGridPaneRect(M, gpBody);
  Result := body.Top + Length(FGroupCols) * M.RowH;
  { and the frozen band's shadow drawn below them }
  Inc(Result, ScaleI(StyleMetric('--grid-frozen-shadow-size', 0)));
  if Result > body.Bottom then Result := body.Bottom;
end;

procedure TTyCustomStringGrid.RenderPinnedGroupRows(P: TTyPainter; const M: TTyGridMetrics;
  const AFrame: TTyStyleSet);
var
  pinned: TTyGridPinnedRows;
  k, i, w, shadow, a, bottom: Integer;
  band, clip, oldClip, devClip: TRect;
  M2, savedM: TTyGridMetrics;
  savedCached: Boolean;
  line, sc: TBGRAPixel;
  c: TTyColor;
begin
  if not FStickyGroupRows or FPinnedPass then Exit;
  pinned := PinnedGroupRows(M);
  if Length(pinned) = 0 then Exit;
  { the body's rows, across the frozen columns too }
  band := Rect(0, M.FrozenTop, M.ClientW, M.ClientH - M.FrozenBottom);
  oldClip := P.Bitmap.ClipRect;
  savedM := FMetricsCache;
  savedCached := FMetricsCached;
  FPinnedPass := True;
  try
    { the inner levels first: an outer row lies over an inner one sliding up under it }
    for k := High(pinned) downto 0 do
    begin
      if not IntersectRect(clip, band,
        Rect(0, pinned[k].Top, M.ClientW, pinned[k].Top + pinned[k].Height)) then Continue;
      if M.ClipBottom > M.ClipTop then
      begin
        { a band of its own being painted (a scroll, a cell): only within it }
        if clip.Top < M.ClipTop then clip.Top := M.ClipTop;
        if clip.Bottom > M.ClipBottom then clip.Bottom := M.ClipBottom;
        if clip.Bottom <= clip.Top then Continue;
      end;
      if not IntersectRect(devClip, oldClip, P.Dev(clip)) then Continue;
      { the metrics of a scroll that puts the heading where it is pinned: everything below
        draws it there as it draws it anywhere -- the row's look, its mark, its lines, the
        cursor on it, the frozen columns, RTL }
      M2 := M;
      M2.ScrollY := M.ScrollY + (TyGridRowRect(pinned[k].Pos, M).Top - pinned[k].Top);
      M2.ClipTop := clip.Top;
      M2.ClipBottom := clip.Bottom;
      FMetricsCache := M2;
      FMetricsCached := True;
      P.Bitmap.ClipRect := devClip;
      { the frame's ground first: the rows under it must not show through a row that is
        not opaque }
      if tpBackground in AFrame.Present then P.FillBackground(clip, AFrame.Background, 0);
      RenderBackgroundBitmap(P, M2, Rect(0, 0, ClientWidth, ClientHeight));
      RenderChrome(P, M2);
      RenderCellBackgrounds(P, M2);
      RenderCells(P, M2, AFrame);
      if GridLineStyle <> glsNone then RenderGridLines(P, M2, AFrame);
      RenderCellBorders(P, M2);
      RenderFrozenEdges(P, M2);
    end;
  finally
    FPinnedPass := False;
    P.Bitmap.ClipRect := oldClip;
    FMetricsCache := savedM;
    FMetricsCached := savedCached;
  end;

  { the edge under the pinned rows: the frozen band's (its line, its shadow) }
  bottom := band.Top;
  for k := 0 to High(pinned) do
    if pinned[k].Top + pinned[k].Height > bottom then bottom := pinned[k].Top + pinned[k].Height;
  if bottom > band.Bottom then bottom := band.Bottom;
  if bottom <= band.Top then Exit;
  w := ScaleI(StyleMetric('--grid-frozen-line-width', 1));
  shadow := ScaleI(StyleMetric('--grid-frozen-shadow-size', 0));
  if (w <= 0) and (shadow <= 0) then Exit;
  if not IntersectRect(devClip, oldClip, P.Dev(band)) then Exit;
  P.Bitmap.ClipRect := devClip;
  try
    if shadow > 0 then
    begin
      c := StyleColor('--grid-frozen-shadow-color', TyRGBA(0, 0, 0, 40));
      for i := 0 to shadow - 1 do
      begin
        a := TyAlphaOf(c) * (shadow - i) div shadow;
        sc := TyColorToBGRA(c);
        sc.alpha := a;
        P.Bitmap.FillRect(P.Dev(Rect(0, bottom + i, M.ClientW, bottom + i + 1)), sc,
          dmDrawWithTransparency);
      end;
    end;
    if w > 0 then
    begin
      line := TyColorToBGRA(StyleColor('--grid-frozen-line-color', AFrame.BorderColor));
      PutRule(P, Rect(0, bottom - w, M.ClientW, bottom), True, line, 0, 0, 0);
    end;
  finally
    P.Bitmap.ClipRect := oldClip;
  end;
end;

{ ---- #345: the grouping panel and the header menu ------------------------- }

procedure TTyCustomStringGrid.SetShowGroupPanel(AValue: Boolean);
begin
  if FShowGroupPanel = AValue then Exit;
  FShowGroupPanel := AValue;
  FPanelDropIndex := -1;
  FChipPress := -1;
  InvalidateRowMetrics;
  UpdateScrollBars;     { the frozen band grew or shrank }
  Invalidate;
end;

function TTyCustomStringGrid.HeaderTopPx: Integer;
begin
  if FShowGroupPanel then
    Result := ScaleI(StyleMetric('--grid-group-panel-height', 36))
  else
    Result := 0;
end;

function TTyCustomStringGrid.GroupPanelChipText(ALevel: Integer): string;
var
  gcols: TTyIntArray;
begin
  Result := '';
  gcols := GroupColumns;
  if (ALevel < 0) or (ALevel > High(gcols)) then Exit;
  Result := TTyColumn(Header.Columns.Items[gcols[ALevel]]).Text;
  if Result = '' then Result := IntToStr(gcols[ALevel] + 1);
end;

function TTyCustomStringGrid.GroupChipRect(ALevel: Integer): TRect;
var
  gcols: TTyIntArray;
  i, x, w, h, m, ppi: Integer;
  cS: TTyStyleSet;
begin
  Result := Rect(0, 0, 0, 0);
  h := HeaderTopPx;
  if h <= 0 then Exit;
  gcols := GroupColumns;
  if (ALevel < 0) or (ALevel > High(gcols)) then Exit;
  cS := GridPart('TyGridGroupChip', []);
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  m := ScaleI(6);
  { reading space: from the start, padding, caption, a gap, the arrow, padding; chips 6 px
    apart. Reflected once. }
  x := ScaleI(8);
  for i := 0 to ALevel do
  begin
    w := ScaleI(8) + TyMeasureRenderedTextWidth(GroupPanelChipText(i), cS.FontName,
      ResolveFontSize(cS), cS.FontWeight, ppi) + ScaleI(6) + ScaleI(10) + ScaleI(8);
    if i = ALevel then
      Result := ToScreenRect(Rect(x, m, x + w, h - m))
    else
      Inc(x, w + ScaleI(6));
  end;
end;

function TTyCustomStringGrid.GroupChipAt(X, Y: Integer): Integer;
var
  i: Integer;
begin
  Result := -1;
  if (Y < 0) or (Y >= HeaderTopPx) then Exit;
  for i := 0 to High(GroupColumns) do
    if PtInRect(GroupChipRect(i), Point(X, Y)) then Exit(i);
end;

function TTyCustomStringGrid.GroupPanelDropIndex(X: Integer): Integer;
var
  i, n, rx: Integer;
  r: TRect;
begin
  n := Length(GroupColumns);
  rx := ToReadingX(X);
  for i := 0 to n - 1 do
  begin
    r := ToReadingRect(GroupChipRect(i));
    if rx < (r.Left + r.Right) div 2 then Exit(i);
  end;
  Result := n;
end;

function TTyCustomStringGrid.GroupPanelMarkerX(AIndex: Integer): Integer;
var
  n, rx: Integer;
begin
  n := Length(GroupColumns);
  if n = 0 then
    rx := ScaleI(8)
  else if AIndex < n then
    rx := ToReadingRect(GroupChipRect(AIndex)).Left - ScaleI(3)
  else
    rx := ToReadingRect(GroupChipRect(n - 1)).Right + ScaleI(3);
  Result := ToReadingX(rx);       { the reflection is its own inverse }
end;

procedure TTyCustomStringGrid.RenderTopBand(P: TTyPainter; const M: TTyGridMetrics);
var
  band, r, rr, tr, ar: TRect;
  pS, cS: TTyStyleSet;
  st: TTyStateSet;
  ink: TTyColor;
  i, n, x, mid, bw, rad: Integer;
  line: TBGRAPixel;
  fill: TTyFill;
  c: TTyGridColumn;
begin
  band := Rect(0, 0, M.ClientW, HeaderTopPx);
  if band.Bottom <= 0 then Exit;
  pS := GridPart('TyGridGroupPanel', CurrentStates);
  if tpBackground in pS.Present then P.FillBackground(band, pS.Background, 0);
  if tpBorderColor in pS.Present then
  begin
    line := TyColorToBGRA(pS.BorderColor);
    PutRule(P, Rect(0, band.Bottom - ScaleI(1), M.ClientW, band.Bottom), True, line, 0, 0, 0);
  end;
  n := Length(GroupColumns);
  if n = 0 then
  begin
    { the hint, from the reading start }
    if tpTextColor in pS.Present then ink := pS.TextColor else ink := CurrentStyle.TextColor;
    tr := ToScreenRect(Rect(ScaleI(10), 0, M.ClientW - ScaleI(10), band.Bottom));
    P.DrawText(tr, rsGridGroupPanelHint, pS.FontName, ResolveFontSize(pS), pS.FontWeight,
      ink, taLeftJustify, tlCenter, True);
  end;
  for i := 0 to n - 1 do
  begin
    st := [];
    if i = FChipHover then Include(st, tysHover);
    if i = FChipPress then Include(st, tysActive);
    cS := GridPart('TyGridGroupChip', st);
    r := GroupChipRect(i);
    rad := cS.BorderRadius;      { logical: FillBackground and StrokeBorder scale it }
    if tpBackground in cS.Present then P.FillBackground(r, cS.Background, rad);
    bw := cS.BorderWidth;
    if bw < 1 then bw := 1;
    if tpBorderColor in cS.Present then P.StrokeBorder(r, rad, bw, cS.BorderColor);
    if tpTextColor in cS.Present then ink := cS.TextColor else ink := CurrentStyle.TextColor;
    rr := ToReadingRect(r);
    tr := ToScreenRect(Rect(rr.Left + ScaleI(8), rr.Top, rr.Right - ScaleI(8 + 10 + 6), rr.Bottom));
    P.DrawText(tr, GroupPanelChipText(i), cS.FontName, ResolveFontSize(cS), cS.FontWeight,
      ink, taLeftJustify, tlCenter, True);
    mid := (rr.Top + rr.Bottom) div 2;
    ar := ToScreenRect(Rect(rr.Right - ScaleI(8 + 10), mid - ScaleI(4), rr.Right - ScaleI(8),
      mid + ScaleI(4)));
    c := GridColumn(GroupColumns[i]);
    DrawSortMark(P, ar, (c = nil) or (c.GroupDirection = sdAscending), ink);
  end;
  { where a drop would land }
  if FPanelDropIndex >= 0 then
  begin
    x := GroupPanelMarkerX(FPanelDropIndex);
    fill := Default(TTyFill);
    fill.Kind := tfkSolid;
    fill.Color := StyleColor('--grid-group-panel-marker-color', CurrentStyle.TextColor);
    P.FillBackground(Rect(x - ScaleI(1), ScaleI(4), x + ScaleI(1), band.Bottom - ScaleI(4)),
      fill, 0);
  end;
end;

procedure TTyCustomStringGrid.RegroupAs(const ACols: TTyIntArray);
var
  a: array of Integer;
  i: Integer;
begin
  SetLength(a, Length(ACols));
  for i := 0 to High(ACols) do a[i] := ACols[i];
  GroupByColumns(a);
end;

procedure TTyCustomStringGrid.PlaceGroupColumn(ACol, AIndex: Integer);
var
  gcols, res: TTyIntArray;
  i, n, at: Integer;
begin
  gcols := GroupColumns;
  { the column comes out of the list first; an index past where it stood moves down one }
  at := AIndex;
  n := 0;
  SetLength(res, Length(gcols) + 1);
  for i := 0 to High(gcols) do
    if gcols[i] = ACol then
    begin
      if (at >= 0) and (i < at) then Dec(at);
    end
    else
    begin
      res[n] := gcols[i];
      Inc(n);
    end;
  SetLength(res, n);
  if at >= 0 then
  begin
    if at > n then at := n;
    Insert(ACol, res, at);
  end;
  { a drop that leaves the grouping as it is changes nothing: regrouping would forget every
    collapsed group and write the columns' GroupIndex afresh }
  if Length(res) = Length(gcols) then
  begin
    i := 0;
    while (i <= High(res)) and (res[i] = gcols[i]) do Inc(i);
    if i > High(res) then Exit;
  end;
  RegroupAs(res);
end;

function TTyCustomStringGrid.HeaderMenuFor(ACol: Integer): TComponent;
var
  menu: TTyPopupMenu;
  c: TTyGridColumn;

  procedure AddItem(const ACaption: string; ATag: Integer; AEnabled: Boolean);
  var
    it: TMenuItem;
  begin
    it := TMenuItem.Create(menu);
    it.Caption := ACaption;
    it.Tag := ATag;
    it.Enabled := AEnabled;
    it.OnClick := @HeaderMenuClick;
    menu.Items.Add(it);
  end;

begin
  if FHeaderMenu = nil then
  begin
    FHeaderMenu := TTyPopupMenu.Create(nil);
    TTyPopupMenu(FHeaderMenu).Controller := ActiveController;
  end;
  menu := TTyPopupMenu(FHeaderMenu);
  menu.Items.Clear;
  menu.Tag := ACol;
  c := GridColumn(ACol);
  { Tag: 1 group by, 2 ungroup, 3 expand all, 4 collapse all }
  if (c <> nil) and c.Groupable and not IsGroupColumn(ACol) then
    AddItem(rsGridMenuGroupBy, 1, True);
  AddItem(rsGridMenuUngroup, 2, IsGroupColumn(ACol));
  AddItem(rsGridMenuExpandAll, 3, GetGroupCol >= 0);
  AddItem(rsGridMenuCollapseAll, 4, GetGroupCol >= 0);
  Result := menu;
end;

procedure TTyCustomStringGrid.HeaderMenuClick(Sender: TObject);
var
  hc: Integer;
begin
  if (FHeaderMenu = nil) or not (Sender is TMenuItem) then Exit;
  hc := TTyPopupMenu(FHeaderMenu).Tag;
  case TMenuItem(Sender).Tag of
    1: PlaceGroupColumn(hc, Length(GroupColumns));       { the innermost level }
    2: PlaceGroupColumn(hc, -1);
    3: ExpandAllGroups;
    4: CollapseAllGroups;
  end;
end;

procedure TTyCustomStringGrid.ShowHeaderMenu(ACol, X, Y: Integer);
var
  pt: TPoint;
begin
  HeaderMenuFor(ACol);
  if not HandleAllocated then Exit;      { nothing to show it from (headless) }
  pt := ClientToScreen(Point(X, Y));
  TTyPopupMenu(FHeaderMenu).PopUp(pt.X, pt.Y);
end;

procedure TTyCustomStringGrid.CancelChipPress;
begin
  if FChipPress < 0 then Exit;
  FChipPress := -1;
  FChipDragging := False;
  FPanelDropIndex := -1;       { the chip's marker }
  Invalidate;
end;

procedure TTyCustomStringGrid.WMLButtonUp(var Message: TLMLButtonUp);
begin
  FReleasingLeft := True;
  try
    inherited;
  finally
    FReleasingLeft := False;
  end;
end;

procedure TTyCustomStringGrid.LMGridCancelMode(var Message: TLMessage);
begin
  inherited;
  CancelChipPress;
end;

procedure TTyCustomStringGrid.CaptureChanged;
begin
  inherited CaptureChanged;
  if not FReleasingLeft and (GetCaptureControl <> Self) then
  begin
    CancelChipPress;
    { #462: a press whose release will not come opens the editor it put off now. }
    if FPressOpensEditor then
    begin
      FPressOpensEditor := False;
      ShowAlwaysShownEditor(False);
    end;
  end;
end;

procedure TTyCustomStringGrid.DoContextPopup(MousePos: TPoint; var Handled: Boolean);
var
  hit: TTyGridHit;
begin
  inherited DoContextPopup(MousePos, Handled);    { OnContextPopup first; it may take it }
  if Handled or (PopupMenu <> nil) or not FShowGroupPanel then Exit;
  if (MousePos.X = -1) and (MousePos.Y = -1) then Exit;    { the menu key: no header menu }
  { where MouseDown showed the header menu (the same hit) }
  hit := CellAt(MousePos.X, MousePos.Y);
  if (hit.Part = ghpHeader) and (hit.Col >= 0) then Handled := True;
end;

function TTyCustomStringGrid.GroupIndexOfPath(const APath: string; AHint: Integer): Integer;
var
  i: Integer;
begin
  EnsureOrder;
  { The callers that go over every group pass its index: found at once, not in a scan. }
  if (AHint >= 0) and (AHint <= High(FGroups)) and (FGroups[AHint].Path = APath) then
    Exit(AHint);
  for i := 0 to High(FGroups) do
    if FGroups[i].Path = APath then Exit(i);
  Result := -1;
end;

procedure TTyCustomStringGrid.ExpandGroup(AIndex: Integer);
begin
  EnsureOrder;
  if (AIndex < 0) or (AIndex > High(FGroups)) then Exit;
  ChangeGroups([FGroups[AIndex].Path], [False], [AIndex]);
end;

procedure TTyCustomStringGrid.CollapseGroup(AIndex: Integer);
begin
  EnsureOrder;
  if (AIndex < 0) or (AIndex > High(FGroups)) then Exit;
  ChangeGroups([FGroups[AIndex].Path], [True], [AIndex]);
end;

procedure TTyCustomStringGrid.ExpandGroupsToLevel(ALevel: Integer);
var
  i: Integer;
  paths: array of string;
  states: array of Boolean;
  hints: array of Integer;
begin
  EnsureOrder;
  SetLength(paths, Length(FGroups));
  SetLength(states, Length(FGroups));
  SetLength(hints, Length(FGroups));
  for i := 0 to High(FGroups) do
  begin
    paths[i] := FGroups[i].Path;
    states[i] := FGroups[i].Level >= ALevel;
    hints[i] := i;
  end;
  ChangeGroups(paths, states, hints);
end;

procedure TTyCustomStringGrid.OrderByGroupKeys;
var
  depth, lvl, i, n, rc: Integer;
  buf, keyCols, keyRows: array of Integer;
  asked: array of array of string;
  key, raw: string;
  dirs: array of TTySortDirection;
  ivs: array of TTyGridGroupInterval;
  byIv: array of array of Boolean;
  isIv: Boolean;

  function Cmp(A, B: Integer): Integer;
  var l: Integer;
  begin
    Result := 0;
    for l := 0 to depth - 1 do
    begin
      { #278: the column's comparison, in the level's direction (#343: its column's
        GroupDirection); #289: where it ties on two different texts ('1' and '1.0', two
        non-numbers in a number column), the text itself -- a group is the rows of one key
        text, and they must stand together }
      Result := CompareGroupKeys(l, A, B, dirs[l]);
      if Result = 0 then
      begin
        Result := CompareGroupKeyTexts(l, A, B);
        if dirs[l] = sdDescending then Result := -Result;
      end;
      if Result <> 0 then Break;
    end;
  end;

  { Stable: a tie keeps the order the user's sort gave. }
  procedure Sort(ALo, AHi: Integer);
  var mid, a, b, k: Integer;
  begin
    if ALo >= AHi then Exit;
    mid := (ALo + AHi) div 2;
    Sort(ALo, mid);
    Sort(mid + 1, AHi);
    if Cmp(FOrder[mid], FOrder[mid + 1]) <= 0 then Exit;
    for k := ALo to AHi do buf[k] := FOrder[k];
    a := ALo;
    b := mid + 1;
    for k := ALo to AHi do
      if a > mid then begin FOrder[k] := buf[b]; Inc(b); end
      else if b > AHi then begin FOrder[k] := buf[a]; Inc(a); end
      else if Cmp(buf[a], buf[b]) <= 0 then begin FOrder[k] := buf[a]; Inc(a); end
      else begin FOrder[k] := buf[b]; Inc(b); end;
  end;

begin
  depth := Length(FGroupCols);
  SetLength(FGroupKeyByInterval, 0);      { #354 }
  if depth = 0 then
  begin
    SetLength(FGroupKeys, 0);
    Exit;
  end;
  SetLength(dirs, depth);
  for lvl := 0 to depth - 1 do dirs[lvl] := GroupLevelDirection(lvl);
  { #354: with an interval on some level the keys are asked for as with OnGetGroupKey }
  if not GroupKeysAsked then
  begin
    { #289: the rows are sorted by the grouped columns already (EffectiveSortKeys); this
      pass only orders their ties by text, stably, so that each text's rows stand together.
      A column of gskAuto is judged once for the pass, as for a sort. }
    SetLength(FGroupKeys, 0);
    SetLength(FGroupKeyKinds, 0);
    SetLength(buf, Length(FOrder));
    SetLength(FAutoKinds, Header.Columns.Count);
    for i := 0 to High(FAutoKinds) do FAutoKinds[i] := gskAuto;
    FAutoKindsValid := True;
    try
      Sort(0, High(FOrder));
    finally
      FAutoKindsValid := False;
    end;
    Exit;
  end;
  { Asked once per displayed row and level -- the sort and BuildGroups read the answers.
    #276: into arrays of this call's own, over the columns and rows it started with: the
    host may change the grid from inside the event. If it did, the answers are not kept
    (the order is built again on the next question, see RebuildOrder). }
  keyCols := Copy(FGroupCols, 0, depth);
  keyRows := Copy(FOrder, 0, Length(FOrder));
  rc := RowCount;
  SetLength(asked, depth);
  SetLength(ivs, depth);
  SetLength(byIv, depth);
  for lvl := 0 to depth - 1 do ivs[lvl] := LevelInterval(lvl);
  for lvl := 0 to depth - 1 do
  begin
    { #354: a level without an interval, and no host to ask, is ordered as before by its
      column's own comparison (OnCompareCells, the column's sort kind) -- no keys of its own }
    if (ivs[lvl] = giValue) and not Assigned(FOnGetGroupKey) then Continue;
    SetLength(asked[lvl], rc);
    if ivs[lvl] in [giYear, giMonth, giDay] then SetLength(byIv[lvl], rc);
    for i := 0 to High(keyRows) do
    begin
      n := keyRows[i];
      if (n < 0) or (n >= rc) then Continue;
      key := GetCellText(keyCols[lvl], n);
      raw := key;
      if Assigned(FOnGetGroupKey) then FOnGetGroupKey(Self, keyCols[lvl], n, key);
      { #354: the interval's key -- unless the host's OnGetGroupKey changed it, which then
        has the last word (the handler is asked with the cell's text, as it always was) }
      isIv := (ivs[lvl] <> giValue) and (key = raw);
      if isIv then key := TyGridIntervalKey(ivs[lvl], raw);
      asked[lvl][n] := key;
      if Length(byIv[lvl]) > 0 then byIv[lvl][n] := isIv;
    end;
  end;
  FGroupKeys := asked;
  if FOrderChangedWhileBuilding or (RowCount <> rc) or (Length(FGroupCols) <> depth)
     or (Length(FOrder) <> Length(keyRows)) then
  begin
    SetLength(FGroupKeys, 0);
    FOrderChangedWhileBuilding := True;
    Exit;
  end;
  FGroupKeyByInterval := byIv;
  { #278: each level's keys are ordered the way its column's cells are (number, date) when
    every key reads as that kind -- a host that left them as they were -- and as text
    otherwise (keys of its own making, a month's name). }
  SetLength(FGroupKeyKinds, depth);
  for lvl := 0 to depth - 1 do
  begin
    FGroupKeyKinds[lvl] := SortKindOf(keyCols[lvl]);
    { #354: an interval's keys (a letter, 'yyyy-mm') are ordered as text -- the way the dates
      they stand for are }
    if ivs[lvl] <> giValue then FGroupKeyKinds[lvl] := gskText;
    if Length(asked[lvl]) = 0 then Continue;      { no keys: compared as cells }
    if FGroupKeyKinds[lvl] in [gskNumber, gskDate] then
      for i := 0 to High(keyRows) do
      begin
        n := keyRows[i];
        if (n < 0) or (n >= rc) then Continue;
        key := Trim(asked[lvl][n]);
        if key = '' then Continue;
        if ((FGroupKeyKinds[lvl] = gskNumber) and IsNan(StrToFloatDef(key, NaN)))
           or ((FGroupKeyKinds[lvl] = gskDate)
               and (TyGridDateOf(key) = NoDateSentinel)) then
        begin
          FGroupKeyKinds[lvl] := gskText;
          Break;
        end;
      end;
  end;
  SetLength(buf, Length(FOrder));
  { a level compared as cells judges a column of gskAuto once for the pass, as a sort does }
  SetLength(FAutoKinds, Header.Columns.Count);
  for i := 0 to High(FAutoKinds) do FAutoKinds[i] := gskAuto;
  FAutoKindsValid := True;
  try
    Sort(0, High(FOrder));
  finally
    FAutoKindsValid := False;
  end;
end;

function TTyCustomStringGrid.CompareGroupKeys(ALevel, ARowA, ARowB: Integer;
  ADir: TTySortDirection): Integer;
var
  key: TTyGridSortKeys;
  kind: TTyGridSortKind;
begin
  if (ALevel <= High(FGroupKeys)) and (ARowA >= 0) and (ARowA <= High(FGroupKeys[ALevel]))
     and (ARowB >= 0) and (ARowB <= High(FGroupKeys[ALevel])) then
  begin
    { #278: the host's keys by the rules the column's cells are sorted by -- blanks placed
      whatever the direction, as CompareRowsByKeys places them }
    if ALevel <= High(FGroupKeyKinds) then kind := FGroupKeyKinds[ALevel] else kind := gskText;
    if BlankVerdictOfTexts(kind, FGroupKeys[ALevel][ARowA], FGroupKeys[ALevel][ARowB],
      Result) then Exit;
    Result := CompareCellTexts(kind, FGroupKeys[ALevel][ARowA], FGroupKeys[ALevel][ARowB]);
    if ADir = sdDescending then Result := -Result;
    Exit;
  end;
  SetLength(key, 1);
  key[0].Col := FGroupCols[ALevel];
  key[0].Dir := ADir;
  Result := CompareRowsByKeys(key, ARowA, ARowB);
end;

function TTyCustomStringGrid.CompareGroupKeyTexts(ALevel, ARowA, ARowB: Integer): Integer;
begin
  { CompareText folds ASCII case only, as GroupPathPart's LowerCase does }
  if FSortIgnoreCase then
    Result := CompareText(GroupKeyOf(ALevel, ARowA), GroupKeyOf(ALevel, ARowB))
  else
    Result := CompareStr(GroupKeyOf(ALevel, ARowA), GroupKeyOf(ALevel, ARowB));
end;

function TTyCustomStringGrid.GroupPathPart(const AKey: string): string;
var
  k: string;
begin
  { LowerCase folds ASCII only -- the letters CompareText ignores the case of }
  if FSortIgnoreCase then k := LowerCase(AKey) else k := AKey;
  Result := IntToStr(Length(k)) + ':' + k;
end;

function TTyCustomStringGrid.GroupKeyOf(ALevel, ARow: Integer): string;
begin
  if (ALevel <= High(FGroupKeys)) and (ARow >= 0) and (ARow <= High(FGroupKeys[ALevel])) then
    Result := FGroupKeys[ALevel][ARow]
  else
    Result := GetCellText(FGroupCols[ALevel], ARow);
end;

function TTyCustomStringGrid.HasAnyAggregate: Boolean;
var
  i: Integer;
begin
  Result := False;
  for i := 0 to Header.Columns.Count - 1 do
    case ColumnAggregate(i) of
      gagNone: ;
      { #274: nobody computes it -- an empty footer row after every group otherwise }
      gagCustom: if Assigned(FOnAggregate) then Exit(True);
    else
      Exit(True);
    end;
end;

function TTyCustomStringGrid.GroupRowShowsSubtotals(AGroupIndex: Integer): Boolean;
begin
  Result := FShowGroupSubtotals;
  if not Result then Exit;
  if (FGroupFooters = gfNone) or not HasAnyAggregate then Exit;     { no footer rows }
  if FGroupFooters = gfAlways then Exit(False);                     { a footer always }
  { gfWhenExpanded: the footer is there while the group is open }
  Result := (AGroupIndex >= 0) and (AGroupIndex <= High(FGroups))
    and FGroups[AGroupIndex].Collapsed;
end;

procedure TTyCustomStringGrid.SetOnAggregate(AValue: TTyGridAggregateEvent);
begin
  if (TMethod(FOnAggregate).Code = TMethod(AValue).Code)
     and (TMethod(FOnAggregate).Data = TMethod(AValue).Data) then Exit;
  FOnAggregate := AValue;
  AggregatesChanged;
  Invalidate;
end;

procedure TTyCustomStringGrid.AggregatesChanged;
begin
  InvalidateAggregates;
  { Whether there are footer rows at all depends on there being an aggregate. #353: and the
    order of the groups on the aggregate of GroupSortColumn. #358: a tree's footer rows too.
    #368: and a sorted tree's order on its parents' subtotals. }
  if (((FGroupFooters <> gfNone) or (FGroupSortColumn >= 0)) and (Length(FGroupCols) > 0))
     or ((FTreeSubtotals = gtsFooter) and (TreeColumn >= 0))
     { #368: a sorted tree compares its parents by their subtotals }
     or (SubtotalsSortTree and (Length(EffectiveSortKeys) > 0)) then
  begin
    InvalidateOrder;
    UpdateScrollBars;
  end;
end;

procedure TTyCustomStringGrid.RenderGroupFooter(P: TTyPainter; APos, AGroupIndex: Integer;
  const M: TTyGridMetrics; const AFrame: TTyStyleSet);
var
  r, band: TRect;
  fS: TTyStyleSet;
  ink: TTyColor;
  ind, w: Integer;
begin
  r := TyGridRowRect(APos, M);
  { #358 review: a row among the fixed rows ends above the frozen band's bottom too -- not
    left out for it; DrawInRowBand cuts each row to its band }
  if r.Top >= M.ClientH then Exit;
  if (AGroupIndex < 0) or (AGroupIndex > High(FGroups)) then Exit;

  fS := GridPart('TyGridGroupFooter', CurrentStates);
  if tpTextColor in fS.Present then ink := fS.TextColor else ink := AFrame.TextColor;
  { The row's ground runs edge to edge, as a heading's does: an inner level's footer filled
    from its indent left a strip of the grid's ground at the reading start. }
  if tpBackground in fS.Present then
    P.FillBackground(r, fS.Background, 0);
  { The footer's rule starts where its heading's mark does, one indent step per level, so
    the nesting reads the same at both ends of a group. Written in reading space, reflected
    once. }
  ind := FGroups[AGroupIndex].Level * ScaleI(StyleMetric('--grid-group-indent', 14));
  band := ToReadingRect(r);
  Inc(band.Left, ind);
  band := ToScreenRect(band);
  if band.Right > band.Left then
  begin
    w := ScaleI(StyleMetric('--grid-group-footer-rule-width', 1));
    if w > 0 then
      PutRule(P, Rect(band.Left, band.Top, band.Right, band.Top + w), True,
        TyColorToBGRA(StyleColor('--grid-group-footer-rule-color', AFrame.BorderColor)), 0, 0, 0);
  end;
  DrawGroupSubtotals(P, AGroupIndex, r, M, fS, ink, nil);
end;

procedure TTyCustomStringGrid.DrawGroupSubtotals(P: TTyPainter; AGroupIndex: Integer;
  const ARow: TRect; const M: TTyGridMetrics; const AStyle: TTyStyleSet; AInk: TTyColor;
  const ASkip: TBooleanDynArray);
var
  i, l, w: Integer;
  cRef: TTyColumn;
  txt: string;
  sub: TRect;
  gen: Cardinal;
begin
  EnsureOrder;
  gen := FGroupsGen;
  for i := 0 to Header.Columns.Count - 1 do
  begin
    cRef := TTyColumn(Header.Columns.Items[i]);
    if not Header.Columns.Shown(cRef) then Continue;   { #344 }
    if (i <= High(ASkip)) and ASkip[i] then Continue;   { #273: in the caption instead }
    txt := GroupFooterText(AGroupIndex, i);
    if gen <> FGroupsGen then Exit;      { #276: a host regrouped: the index is stale }
    if txt = '' then Continue;
    l := ColumnLeftPx(i);
    w := ColumnWidthPx(i);
    if not ClipColToBody(M, i, l, w) then Continue;
    if (l >= M.ClientW) or (l + w <= 0) then Continue;
    sub := Rect(l + ScaleI(4), ARow.Top, l + w - ScaleI(4), ARow.Bottom);
    if sub.Right > sub.Left then
      P.DrawText(sub, txt, AStyle.FontName, ResolveFontSize(AStyle), AStyle.FontWeight,
        AInk, taRightJustify, tlCenter, True);
  end;
end;

procedure TTyCustomStringGrid.ToggleGroup(AIndex: Integer);
var
  key: string;
begin
  EnsureOrder;
  if (AIndex < 0) or (AIndex >= Length(FGroups)) then Exit;
  { 折叠状态按**层级路径**记账,而不是按组号(重排/筛选后组号会变),
    也不是按单个键 —— 按单个键的话,"华东/上海"和"华北/上海"会被一起折叠。 }
  key := FGroups[AIndex].Path;
  { #279: through ChangeGroups, so a toggle (and the click that toggles) has its events. }
  ChangeGroups([key], [not FGroups[AIndex].Collapsed], [AIndex]);    { #352 }
end;

{ ---- #346: the cursor on a group row --------------------------------------- }

function TTyCustomStringGrid.GroupHeadingPos(AGroupIndex: Integer): Integer;
begin
  Result := -1;
  if (AGroupIndex >= 0) and (AGroupIndex <= High(FHeadPos)) then Result := FHeadPos[AGroupIndex];
end;

function TTyCustomStringGrid.GetFocusedGroup: Integer;
begin
  Result := -1;
  if not FGroupFocused then Exit;
  EnsureOrder;                  { may hand the cursor on from a group that is gone }
  if not FGroupFocused then Exit;
  Result := GroupIndexOfPath(FFocusGroupPath, FFocusGroupHint);
  if Result >= 0 then FFocusGroupHint := Result;
end;

function TTyCustomStringGrid.GroupParentPath(const APath: string): string;
var
  i, n, last: Integer;
begin
  { a path is parts of 'length:key' (GroupPathPart); the parent is the path less its last }
  i := 1;
  last := 1;
  while i <= Length(APath) do
  begin
    last := i;
    n := 0;
    while (i <= Length(APath)) and (APath[i] in ['0'..'9']) do
    begin
      n := n * 10 + Ord(APath[i]) - Ord('0');
      Inc(i);
    end;
    Inc(i, n + 1);              { the colon and the key }
  end;
  Result := Copy(APath, 1, last - 1);
end;

function TTyCustomStringGrid.CursorPos: Integer;
begin
  if FGroupFocused then
    Result := GroupHeadingPos(GetFocusedGroup)
  else
    Result := DataToDisplay(FRow);
end;

function TTyCustomStringGrid.StopStep(APos, ADelta: Integer): Integer;
var
  cnt, pos, p, dir, gi: Integer;
begin
  Result := APos;
  cnt := DisplayRowCount;
  if cnt <= 0 then Exit(-1);
  if APos < 0 then
    if ADelta >= 0 then APos := -1 else APos := cnt;
  if ADelta > cnt then ADelta := cnt
  else if ADelta < -cnt then ADelta := -cnt;
  pos := APos + ADelta;
  if pos < 0 then pos := 0;
  if pos > cnt - 1 then pos := cnt - 1;
  if ADelta >= 0 then dir := 1 else dir := -1;
  p := pos;
  while (p >= 0) and (p < cnt) and (RowKindAt(p, gi) = grkGroupFooter) do Inc(p, dir);
  if (p < 0) or (p >= cnt) then
  begin
    p := pos;     { the end is a footer: the nearest stop back from it }
    while (p >= 0) and (p < cnt) and (RowKindAt(p, gi) = grkGroupFooter) do Dec(p, dir);
  end;
  if (p >= 0) and (p < cnt) then Result := p;
end;

procedure TTyCustomStringGrid.MoveCursorToPos(ACol, APos: Integer);
var
  gi: Integer;
begin
  if APos < 0 then Exit;
  case RowKindAt(APos, gi) of
    grkGroup:
      begin
        if (ACol >= 0) and (ACol < Header.Columns.Count) then FCol := ACol;
        FocusGroupRow(gi);
      end;
    grkData: MoveCursor(ACol, DisplayToData(APos));
  end;
end;

procedure TTyCustomStringGrid.FocusGroupRow(AGroupIndex: Integer);
var
  isNew: Boolean;
  pos: Integer;
  pinned: TTyGridPinnedRow;
begin
  EnsureOrder;
  if (AGroupIndex < 0) or (AGroupIndex > High(FGroups)) then Exit;
  { an edit open on a data row is committed first, as a move to another cell commits it }
  if FEditing and not TryEndEdit(True) then begin RefocusEditor; Exit; end;
  if (AGroupIndex > High(FGroups)) then Exit;     { the commit may have regrouped }
  isNew := not FGroupFocused or (FGroups[AGroupIndex].Path <> FFocusGroupPath);
  FGroupFocused := True;
  FFocusGroupPath := FGroups[AGroupIndex].Path;
  FFocusGroupHint := AGroupIndex;
  { no data cell is selected while a group row has the cursor }
  SetLength(FSelRects, 0);
  AnchorSelection;
  pos := GroupHeadingPos(AGroupIndex);
  { #355: a heading pinned in its place is on screen -- not scrolled to; one the next heading
    has pushed up (under an outer one) is }
  if (pos >= 0) and not FSuppressScrollIntoView
     and not (PinnedRowOf(pos, pinned) and not pinned.Pushed) then
    ScrollPosIntoView(pos);
  Invalidate;
  if isNew then FocusedGroupChanged;
end;

procedure TTyCustomStringGrid.LeaveGroupFocus(ANotify: Boolean);
begin
  if ANotify and FReportPending then ReportGroupFocus;    { the earlier move told first }
  if not FGroupFocused then Exit;
  FGroupFocused := False;
  FFocusGroupPath := '';
  FFocusGroupHint := -1;
  Invalidate;
  if ANotify then FocusedGroupChanged;
end;

procedure TTyCustomStringGrid.FocusedGroupChanged;
begin
  if Assigned(FOnFocusedGroupChange) then FOnFocusedGroupChange(Self);
end;

procedure TTyCustomStringGrid.KeepGroupFocusValid;
var
  path, oldPath: string;
  g, p, gi, oldCol, oldRow: Integer;
begin
  if FKeepingGroupFocus or not FGroupFocused then Exit;
  { the state is put in place here, silently -- this runs inside EnsureOrder, which a paint may
    call; ReportGroupFocus tells of it afterwards }
  oldCol := FCol;
  oldRow := FRow;
  oldPath := FFocusGroupPath;
  FKeepingGroupFocus := True;
  try
    path := FFocusGroupPath;
    while path <> '' do
    begin
      g := GroupIndexOfPath(path, FFocusGroupHint);
      if (g >= 0) and (GroupHeadingPos(g) >= 0) then
      begin
        FFocusGroupHint := g;
        if path <> FFocusGroupPath then
        begin
          FFocusGroupPath := path;
          Invalidate;
        end;
        Exit;
      end;
      path := GroupParentPath(path);
    end;
    { neither the group nor one around it is shown: Row, if it is shown, else the first row }
    if DataToDisplay(FRow) < 0 then
    begin
      p := StopStep(-1, 1);
      if (p >= 0) and (RowKindAt(p, gi) = grkGroup) then
      begin
        FFocusGroupPath := FGroups[gi].Path;
        FFocusGroupHint := gi;
        Invalidate;
        Exit;
      end;
      if p >= 0 then
      begin
        FRow := DisplayToData(p);
        AnchorSelection;
      end;
    end;
    LeaveGroupFocus(False);
  finally
    FKeepingGroupFocus := False;
    { what moved, against the cursor as it stood before the first move not yet reported }
    if not FReportPending and ((FCol <> oldCol) or (FRow <> oldRow) or not FGroupFocused
       or (FFocusGroupPath <> oldPath)) then
    begin
      FReportPending := True;
      FReportCol := oldCol;
      FReportRow := oldRow;
      FReportFocused := True;
      FReportPath := oldPath;
    end;
  end;
end;

procedure TTyCustomStringGrid.ReportGroupFocus;
var
  wasOnGroup: Boolean;
  path: string;
  oldCol, oldRow: Integer;
begin
  if not FReportPending or FReporting or FKeepingGroupFocus or FBuildingOrder then Exit;
  if csDestroying in ComponentState then Exit;
  if FRendering > 0 then
  begin
    { a paint: told once it is over, from the message loop }
    if not FReportQueued then
    begin
      FReportQueued := True;
      Application.QueueAsyncCall(@AsyncGroupFocus, 0);
    end;
    Exit;
  end;
  wasOnGroup := FReportFocused;
  path := FReportPath;
  FReporting := True;
  try
    { as MoveCursor tells of a move: CursorMoved, then OnFocusedGroupChange. A move a handler
      makes meanwhile that this settles again is told here with it (the loop), not twice. }
    while FReportPending do
    begin
      FReportPending := False;
      oldCol := FReportCol;
      oldRow := FReportRow;
      if (FCol <> oldCol) or (FRow <> oldRow) then CursorMoved(oldCol, oldRow);
    end;
  finally
    FReporting := False;
  end;
  if (FGroupFocused <> wasOnGroup) or (FGroupFocused and (FFocusGroupPath <> path)) then
    FocusedGroupChanged;
end;

procedure TTyCustomStringGrid.AsyncGroupFocus(Data: PtrInt);
begin
  FReportQueued := False;
  ReportGroupFocus;
end;

procedure TTyCustomStringGrid.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
begin
  Inc(FRendering);
  try
    { review: before the frame is laid out. A tree index read again since the order was built
      (a cell written while the levels come from OnGetNodeLevel) can start nodes otherwise or
      put rows under a collapsed node: the order, the scroll range and the whole picture
      follow here, not halfway through the frame. Inside the paint's count, so what the
      rebuilt order moves is reported after the paint (#346). }
    FollowTree;
    inherited RenderTo(ACanvas, ARect, APPI);
  finally
    Dec(FRendering);
  end;
end;

procedure TTyCustomStringGrid.ScrollPosIntoView(APos: Integer);
var
  M: TTyGridMetrics;
  body, r: TRect;
begin
  if APos < 0 then Exit;
  M := GridMetrics;
  body := TyGridPaneRect(M, gpBody);
  r := TyGridRowRect(APos, M);
  body.Top := RowViewTop(APos, M);        { #355: below the pinned group rows }
  if r.Top < body.Top then
    SetScrollY(FScrollY - (body.Top - r.Top))
  else if r.Bottom > body.Bottom then
    SetScrollY(FScrollY + (r.Bottom - body.Bottom));
end;

function TTyCustomStringGrid.GroupNavKeyDown(var Key: Word; Shift: TShiftState): Boolean;
var
  p, c: Integer;
begin
  Result := False;
  if GetGroupCol < 0 then Exit;
  { Shift extends a selection, which is of data rows: the data-row steps below do that }
  if ssShift in Shift then Exit;
  c := FCol;
  case Key of
    VK_UP:    p := StopStep(CursorPos, -1);
    VK_DOWN:  p := StopStep(CursorPos, 1);
    VK_PRIOR: p := StopStep(CursorPos, -PageRowStep);
    VK_NEXT:  p := StopStep(CursorPos, PageRowStep);
    VK_HOME, VK_END:
      begin
        { on a data row Home / End stay the first / last column; Ctrl takes the first / last
          cell, and on a group row (no columns to go to) the first / last row }
        if not ((ssCtrl in Shift) or FGroupFocused) then Exit;
        if Key = VK_HOME then
        begin
          p := StopStep(-1, 1);
          if ssCtrl in Shift then c := FirstVisibleCol;
        end
        else
        begin
          p := StopStep(DisplayRowCount, -1);
          if ssCtrl in Shift then c := LastVisibleCol;
        end;
      end;
  else
    Exit;
  end;
  Result := True;
  Key := 0;
  if p < 0 then Exit;
  MoveCursorToPos(c, p);
  { a move that is not extending the selection drops the Ctrl+click blocks (#140) }
  if Length(FSelRects) > 0 then
  begin
    SetLength(FSelRects, 0);
    Invalidate;
  end;
end;

procedure TTyCustomStringGrid.GroupRowAction(AGroupIndex: Integer; AAction: Char);
var
  path, up: string;
  i, n, lvl: Integer;
  paths: array of string;
  states: array of Boolean;
  hints: array of Integer;
begin
  EnsureOrder;
  if (AGroupIndex < 0) or (AGroupIndex > High(FGroups)) then Exit;
  path := FGroups[AGroupIndex].Path;
  case AAction of
    '-':
      if not FGroups[AGroupIndex].Collapsed then
        CollapseGroup(AGroupIndex)
      else
      begin
        { a collapsed group: up to the group around it }
        up := GroupParentPath(path);
        if up = '' then Exit;
        i := GroupIndexOfPath(up);
        if (i >= 0) and (GroupHeadingPos(i) >= 0) then FocusGroupRow(i);
      end;
    '+':
      if FGroups[AGroupIndex].Collapsed then ExpandGroup(AGroupIndex);
    '*':
      begin
        { the group and every group below it, in one call (one rebuild, their events) }
        lvl := FGroups[AGroupIndex].Level;
        n := 0;
        SetLength(paths, Length(FGroups));
        SetLength(states, Length(FGroups));
        SetLength(hints, Length(FGroups));
        for i := 0 to High(FGroups) do
          if (i = AGroupIndex) or ((FGroups[i].Level > lvl)
             and (Copy(FGroups[i].Path, 1, Length(path)) = path)) then
          begin
            paths[n] := FGroups[i].Path;
            states[n] := False;
            hints[n] := i;
            Inc(n);
          end;
        SetLength(paths, n);
        SetLength(states, n);
        SetLength(hints, n);
        ChangeGroups(paths, states, hints);
      end;
    't':
      ToggleGroup(AGroupIndex);
  end;
end;

function TTyCustomStringGrid.GroupRowKeyDown(var Key: Word; Shift: TShiftState): Boolean;
var
  g, p: Integer;
  keep: Boolean;      { acted on, and the key left standing (Tab on the last row) }
begin
  Result := False;
  if not FGroupFocused or FEditing then Exit;
  g := GetFocusedGroup;
  if g < 0 then Exit;
  Result := True;
  keep := False;
  case Key of
    { left and right follow the eye, as the cursor's do: mirrored, Left opens }
    VK_LEFT:
      if Shift * [ssAlt, ssCtrl] = [] then
      begin
        if ArrowColStep(-1) < 0 then GroupRowAction(g, '-') else GroupRowAction(g, '+');
      end
      else
        RememberGroupRowCol(ColumnStep(FCol, ArrowColStep(-1)));   { a column move only }
    VK_RIGHT:
      if Shift * [ssAlt, ssCtrl] = [] then
      begin
        if ArrowColStep(1) > 0 then GroupRowAction(g, '+') else GroupRowAction(g, '-');
      end
      else
        RememberGroupRowCol(ColumnStep(FCol, ArrowColStep(1)));
    { Home / End without Ctrl are the first / last row (GroupNavKeyDown); with Shift they are
      the first / last column, which a group row only remembers }
    VK_HOME: if Shift * [ssShift, ssCtrl] = [ssShift] then RememberGroupRowCol(FirstVisibleCol)
             else Result := False;
    VK_END:  if Shift * [ssShift, ssCtrl] = [ssShift] then RememberGroupRowCol(LastVisibleCol)
             else Result := False;
    { Tab / Shift+Tab go on to the next / previous row on screen, as Down / Up do -- to its
      first / last column; on the last / first row the key is left, and the focus moves on }
    VK_TAB:
      if not (goTabs in Options) or (Shift * [ssCtrl, ssAlt] <> []) then Result := False
      else
      begin
        if ssShift in Shift then p := StopStep(CursorPos, -1) else p := StopStep(CursorPos, 1);
        if (p < 0) or (p = CursorPos) then keep := True
        else if ssShift in Shift then MoveCursorToPos(LastVisibleCol, p)
        else MoveCursorToPos(FirstVisibleCol, p);
      end;
    { the pad keys; the character each of them also sends is not acted on again (KeyPress) }
    VK_SUBTRACT: begin GroupRowAction(g, '-'); FGroupPadKey := '-'; end;
    VK_ADD:      begin GroupRowAction(g, '+'); FGroupPadKey := '+'; end;
    VK_MULTIPLY: begin GroupRowAction(g, '*'); FGroupPadKey := '*'; end;
    VK_RETURN:   GroupRowAction(g, 't');
    { nothing on a group row edits, empties, checks or pastes }
    VK_F2, VK_DELETE, VK_BACK, VK_SPACE: ;
    Ord('V'), Ord('X'): Result := ssCtrl in Shift;
  else
    Result := False;
  end;
  if Result and not keep then Key := 0;
end;

procedure TTyCustomStringGrid.RememberGroupRowCol(ACol: Integer);
begin
  { a move a paint's rebuild made and has not told yet is told first: told later, the column
    remembered here would pass for part of it }
  if FReportPending then ReportGroupFocus;
  { the column clamped and kept off hidden columns as MoveCursor keeps it (right, then left) }
  if ACol > Header.Columns.Count - 1 then ACol := Header.Columns.Count - 1;
  if ACol < 0 then ACol := 0;
  if IsHiddenColumn(ACol) then
  begin
    ACol := NextVisibleCol(ACol, 1);
    if IsHiddenColumn(ACol) then ACol := NextVisibleCol(ACol, -1);
  end;
  if ACol = FCol then Exit;
  FCol := ACol;
  Invalidate;
end;

function TTyCustomStringGrid.GroupToggleRect(APos: Integer): TRect;
var
  r: TRect;
  box, cy, ind, gi: Integer;
  pinned: TTyGridPinnedRow;
begin
  Result := Rect(0, 0, 0, 0);
  { #355: a pinned heading's mark is on its pinned row }
  if PinnedRowOf(APos, pinned) then
    r := Rect(0, pinned.Top, GridMetrics.ClientW, pinned.Top + pinned.Height)
  else
    r := TyGridRowRect(APos, GridMetrics);
  if r.Bottom <= r.Top then Exit;
  box := ScaleI(12);
  cy := (r.Top + r.Bottom) div 2;
  { 按层级缩进 —— 多级分组时不缩进的话,两级分组行长得一模一样,
    根本看不出谁包着谁。命中走的也是这个矩形,所以点得到的就是看得见的那一个。 }
  ind := ScaleI(4);
  if IsGroupRow(APos, gi) and (gi >= 0) and (gi <= High(FGroups)) then
    Inc(ind, FGroups[gi].Level * ScaleI(StyleMetric('--grid-group-indent', 14)));
  { 缩进从**阅读起点**起算,反射一次落到屏幕上。绘制与命中读的都是这一个矩形,
    所以三角换边时点击面一起换 —— 它们本来就不可能是两处。 }
  Result := ToScreenRect(Rect(ind, cy - box div 2, ind + box, cy - box div 2 + box));
end;

procedure TTyCustomStringGrid.RenderGroupRow(P: TTyPainter; APos, AGroupIndex: Integer;
  const M: TTyGridMetrics; const AFrame: TTyStyleSet);
var
  r, tr, tg: TRect;
  gS, selS: TTyStyleSet;
  ink: TTyColor;
  info: TTyGridGroupInfo;
  keyRight: Integer;
  txt: string;
  covered: TBooleanDynArray;
  gen: Cardinal;
begin
  r := TyGridRowRect(APos, M);
  { #358 review: a row among the fixed rows ends above the frozen band's bottom too -- not
    left out for it; DrawInRowBand cuts each row to its band }
  if r.Top >= M.ClientH then Exit;

  info := GroupInfo(AGroupIndex);
  gen := FGroupsGen;
  gS := GridPart('TyGridGroupRow', CurrentStates);
  if tpBackground in gS.Present then
    P.FillBackground(r, gS.Background, 0);
  if tpTextColor in gS.Present then ink := gS.TextColor else ink := AFrame.TextColor;
  { #346: the row the cursor is on wears what a selected data row wears (TyGridCell:selected,
    or TyGridCellSelectedInactive while the grid is unfocused and hides it) }
  if FGroupFocused and (AGroupIndex >= 0) and (AGroupIndex <= High(FGroups))
     and (FGroups[AGroupIndex].Path = FFocusGroupPath) then
  begin
    selS := SelectionFillStyle;
    if (tpBackground in selS.Present) and (selS.Background.Kind <> tfkNone) then
      P.FillBackground(r, selS.Background, 0);
    if tpTextColor in selS.Present then ink := selS.TextColor;
  end;

  { 折叠三角:展开时朝下,折叠时朝阅读前进的方向 —— 与树的约定一致,同一个函数。 }
  tg := GroupToggleRect(APos);
  if not IsRectEmpty(tg) then
    DrawToggleGlyph(P, tg, info.Collapsed, ink);

  { 分组小计:哪些列配了汇总方式,就在分组行的那几列上画出本组的小计。
    复用页脚那套列定位与冻结带裁剪 —— 同一个数在两处该长得一样、也该
    对齐在同一列下面。 }
  { keyRight 与后面那条标题矩形整段都写在**阅读空间**里 —— 它是一条
    "标题从三角之后一直铺到第一个小计之前"的规则,与方向无关;
    最后整条反射一次落到屏幕上。分开在两个空间里写就会出现
    "三角在右、标题往左量、小计在左"这种各说各话。 }
  { #273: the caption is laid out at its own width; the subtotals of the columns it lies
    over go into it instead of under their column, so nothing overlaps and nothing is
    lost. (It used to stop where the first subtotal column began -- a count on column 0
    left no caption at all.) The rest are drawn under their columns as before. }
  txt := GroupCaptionLayout(AGroupIndex, M, gS, covered);
  { #276: drawn only while AGroupIndex is still the group this row was laid out for }
  if GroupRowShowsSubtotals(AGroupIndex) and (gen = FGroupsGen) then     { #349 }
    DrawGroupSubtotals(P, AGroupIndex, r, M, gS, ink, covered);

  keyRight := ToReadingRect(Rect(0, 0, M.ClientW, 0)).Right - ScaleI(4);
  tr := ToScreenRect(Rect(GroupCaptionLeft(AGroupIndex), r.Top, keyRight, r.Bottom));
  if tr.Right > tr.Left then
    P.DrawText(tr, txt,
      gS.FontName, ResolveFontSize(gS), gS.FontWeight, ink, taLeftJustify, tlCenter, True);
end;

{ ---- 汇总 ----------------------------------------------------------------- }

procedure TTyCustomStringGrid.SetColumnAggregate(ACol: Integer; AKind: TTyGridAggregate);
var
  k: string;
  i: Integer;
begin
  k := IntToStr(ACol);
  i := FAggregates.IndexOfName(k);
  if i >= 0 then FAggregates.Delete(i);
  { #169:gagNone 也记下 —— 不记的话就落回列的 Aggregate,关不掉。 }
  FAggregates.Add(k + '=' + IntToStr(Ord(AKind)));
  AggregatesChanged;         { 换了口径,缓存里那个数已经不是要的那个了 }
  Invalidate;
end;

function TTyCustomStringGrid.ColumnAggregate(ACol: Integer): TTyGridAggregate;
var
  v: string;
  c: TTyGridColumn;
begin
  { 运行期用 SetColumnAggregate 设过的优先(直接动作),否则看列属性(设计期配的)。 }
  v := FAggregates.Values[IntToStr(ACol)];
  if v <> '' then Exit(TTyGridAggregate(StrToIntDef(v, 0)));
  c := GridColumn(ACol);
  if c <> nil then Result := c.Aggregate else Result := gagNone;
end;

{ 把一行并进累加器。整表汇总与分组小计共用它 —— 否则"非数值格跳过"
  这类规则会在两处各写一遍,迟早走样。 }
procedure TTyCustomStringGrid.AccumulateCell(ACol, ADataRow: Integer;
  AKind: TTyGridAggregate; var AAcc: Double; var ACount: Integer;
  var AStarted: Boolean);
var
  v: Double;
  txt: string;
begin
  if ADataRow < 0 then Exit;
  txt := Trim(GetCellText(ACol, ADataRow));
  if txt = '' then Exit;
  v := StrToFloatDef(txt, NaN);
  if IsNan(v) then Exit;            { 非数值格直接跳过,不污染统计 }
  Inc(ACount);
  case AKind of
    gagSum, gagAvg: AAcc := AAcc + v;
    gagMin: if (not AStarted) or (v < AAcc) then AAcc := v;
    gagMax: if (not AStarted) or (v > AAcc) then AAcc := v;
  end;
  AStarted := True;
end;

{ 某一组内、某一列的小计。按组的**成员数据行**统计,所以折叠着也算得出来。 }
function TTyCustomStringGrid.GroupAggregateValue(AGroupIndex, ACol: Integer): Double;
var
  txt: string;
begin
  Result := GroupAggregate(AGroupIndex, ACol, txt);
end;

function TTyCustomStringGrid.GroupAggregate(AGroupIndex, ACol: Integer;
  out AText: string): Double;
var
  i, n, slot, nCols: Integer;
  acc: Double;
  kind: TTyGridAggregate;
  started: Boolean;
  members: array of Integer;
  gen: Cardinal;
begin
  Result := 0;
  AText := '';
  EnsureOrder;    { the groups asked about are the current ones }
  if (AGroupIndex < 0) or (AGroupIndex > High(FGroups)) then Exit;
  kind := ColumnAggregate(ACol);
  if kind = gagNone then Exit;
  if kind = gagCount then Exit(FGroups[AGroupIndex].Count);
  { #276: a reference of our own -- a host that regroups while it is being asked (OnAggregate,
    or a cell read that reaches it) frees FGroups, and the rows it was handed with it. }
  members := FGroups[AGroupIndex].Rows;

  { #272: computed once, then read until the data, the filter, the grouping or the kind
    changes -- the moments InvalidateAggregates and BuildGroups drop it. An outer group
    holds every row of its inner ones, so without this each paint went over most of the
    grid once per aggregated column. }
  nCols := Header.Columns.Count;
  slot := -1;
  { #272: the footer band's rules exactly (AggregateValue): nothing is kept on a grid fed by
    OnGetCellText -- its host's data changes without the grid being told -- nor for gagCustom,
    which the host answers as it likes whenever it is asked. }
  if (ACol >= 0) and (ACol < nCols) and not Assigned(FOnGetCellText)
     and (kind <> gagCustom) then
  begin
    if Length(FGroupAggValid) <> Length(FGroups) * nCols then
    begin
      SetLength(FGroupAggValid, Length(FGroups) * nCols);
      SetLength(FGroupAggCache, Length(FGroups) * nCols);
      SetLength(FGroupAggText, Length(FGroups) * nCols);
      for i := 0 to High(FGroupAggValid) do FGroupAggValid[i] := False;
    end;
    slot := AGroupIndex * nCols + ACol;
    if FGroupAggValid[slot] then
    begin
      AText := FGroupAggText[slot];
      Exit(FGroupAggCache[slot]);
    end;
  end;

  gen := FGroupAggGen;
  case kind of
    gagCountDistinct: Result := CountCellsOf(ACol, members, True);
    gagCountFilled:   Result := CountCellsOf(ACol, members, False);
    gagCustom:        CustomAggregate(ACol, AGroupIndex, members, Result, AText);
  else
    acc := 0;
    n := 0;
    started := False;
    for i := 0 to High(members) do
      AccumulateCell(ACol, members[i], kind, acc, n, started);
    if n > 0 then
      if kind = gagAvg then Result := acc / n else Result := acc;
  end;
  { #276: the host was asked in between. If it changed the grid, the cache was dropped (or
    rebuilt for other groups): the value is the answer to this question, not a value to keep. }
  if (slot >= 0) and (gen = FGroupAggGen) and (slot <= High(FGroupAggValid)) then
  begin
    FGroupAggCache[slot] := Result;
    FGroupAggText[slot] := AText;
    FGroupAggValid[slot] := True;
  end;
end;

{ #288: every data row that passes the filter (a row hidden with HideRow does not), whether
  a collapsed group or tree node hides it or not -- the band totals the table, not the
  screen. In display order where one is at hand: the order itself when nothing is
  collapsed, the groups' rows one after the other when only groups are, the order a tree
  would have with every node open; data order when it is asked while the order is built.
  #359: a grouped grid's nodes hide nothing, so its collapsed nodes count for nothing here. }
function TTyCustomStringGrid.FooterBandRows: TTyIntArray;
var
  i, j, n: Integer;

  procedure Add(ARow: Integer);
  begin
    if n >= Length(Result) then SetLength(Result, 2 * n + 16);
    Result[n] := ARow;
    Inc(n);
  end;

  procedure TakeOrder;
  var p: Integer;
  begin
    for p := 0 to High(FOrder) do
      if FOrder[p] >= 0 then Add(FOrder[p]);
  end;

begin
  EnsureOrder;
  if FBandRowsValid then Exit(FBandRows);
  SetLength(Result, 0);
  n := 0;
  { #359: a grouped grid's collapsed nodes hide nothing -- its band is a grouped grid's }
  if TreeInForce and (FTreeCollapsedCount > 0) then
  begin
    if TreeOrderApplies and not FBuildingOrder then
    begin
      { the tree's own order (filtered with its ancestors in mind) with every node open,
        as a physical sort takes it (ApplyOrderToData); then the order on screen again }
      FTreeOrderIgnoresCollapse := True;
      try
        RebuildOrder;
        TakeOrder;
      finally
        FTreeOrderIgnoresCollapse := False;
        RebuildOrder;
      end;
    end
    else
      for i := 0 to RowCount - 1 do
        if RowPassesFilter(i) then Add(i);
  end
  else if (Length(FGroupCols) > 0)
     and ((FCollapsed.Count > 0) or (FGroupsExpandedLevels >= 0)) then   { #352 }
  begin
    { a group's rows are all in it, collapsed or not; the outer level holds every row }
    for i := 0 to High(FGroups) do
      if FGroups[i].Level = 0 then
        for j := 0 to High(FGroups[i].Rows) do Add(FGroups[i].Rows[j]);
  end
  else
    TakeOrder;
  SetLength(Result, n);
  FBandRows := Result;
  FBandRowsValid := True;
end;

{ #276: the first ACount strings of AItems in byte order (CompareStr), a merge sort -- equal
  texts end up side by side and nothing else is asked of the order. }
procedure SortStringsOrdinal(var AItems: array of string; ACount: Integer);
var
  buf: array of string;

  procedure Run(ALo, AHi: Integer);
  var mid, a, b, k: Integer;
  begin
    if ALo >= AHi then Exit;
    mid := (ALo + AHi) div 2;
    Run(ALo, mid);
    Run(mid + 1, AHi);
    if CompareStr(AItems[mid], AItems[mid + 1]) <= 0 then Exit;
    for k := ALo to AHi do buf[k] := AItems[k];
    a := ALo;
    b := mid + 1;
    for k := ALo to AHi do
      if a > mid then begin AItems[k] := buf[b]; Inc(b); end
      else if b > AHi then begin AItems[k] := buf[a]; Inc(a); end
      else if CompareStr(buf[a], buf[b]) <= 0 then begin AItems[k] := buf[a]; Inc(a); end
      else begin AItems[k] := buf[b]; Inc(b); end;
  end;

begin
  if ACount < 2 then Exit;
  SetLength(buf, ACount);
  Run(0, ACount - 1);
end;

function TTyCustomStringGrid.CountCellsOf(ACol: Integer; const ARows: array of Integer;
  ADistinct: Boolean): Integer;
var
  i, n: Integer;
  txt: string;
  seen: array of string;
begin
  Result := 0;
  { #276: distinct texts are collected, sorted once and counted by runs -- a sorted list
    that is inserted into shifts its tail on every insert (100 000 values took seconds) }
  SetLength(seen, 0);
  n := 0;
  if ADistinct then SetLength(seen, Length(ARows));
  for i := 0 to High(ARows) do
  begin
    if ARows[i] < 0 then Continue;
    txt := Trim(GetCellText(ACol, ARows[i]));
    if txt = '' then Continue;
    if ADistinct then
    begin
      seen[n] := txt;
      Inc(n);
    end
    else Inc(Result);
  end;
  if not ADistinct or (n = 0) then Exit;
  SortStringsOrdinal(seen, n);
  Result := 1;
  for i := 1 to n - 1 do
    if seen[i] <> seen[i - 1] then Inc(Result);
end;

procedure TTyCustomStringGrid.CustomAggregate(ACol, AGroupIndex: Integer;
  const ARows: array of Integer; out AValue: Double; out AText: string);
begin
  AValue := 0;
  AText := '';
  if Assigned(FOnAggregate) then FOnAggregate(Self, ACol, AGroupIndex, ARows, AValue, AText);
end;

{ 分组行上某列显示的小计文字。与页脚同一套前缀与格式 —— 同一个数在两处
  长得不一样是最没道理的不一致。 }
function TTyCustomStringGrid.GroupFooterText(AGroupIndex, ACol: Integer): string;
var
  kind: TTyGridAggregate;
  v: Double;
  txt: string;
  gen: Cardinal;
begin
  Result := '';
  { #289: a group the grid does not have (an ungrouped grid has none) has no subtotal }
  EnsureOrder;
  if (AGroupIndex < 0) or (AGroupIndex > High(FGroups)) then Exit;
  kind := ColumnAggregate(ACol);
  if (kind = gagCustom) and not Assigned(FOnAggregate) then
    kind := gagNone;                       { #276: nobody to compute it }
  if kind <> gagNone then
  begin
    gen := FGroupsGen;
    v := GroupAggregate(AGroupIndex, ACol, txt);
    { #276: OnAggregate's host regrouped: AGroupIndex names no group of the grid's now, and
      is not handed on to OnGetGroupFooterText. }
    if gen <> FGroupsGen then Exit('');
    if txt <> '' then Result := txt        { #276: the host's text, as it is }
    else Result := AggregateText(ACol, kind, v);
  end;
  { #275: the same last word the footer band has had (OnGetFooterText). }
  if Assigned(FOnGetGroupFooterText) then
    FOnGetGroupFooterText(Self, ACol, AGroupIndex, Result);
end;

function TTyCustomStringGrid.AggregateText(ACol: Integer; AKind: TTyGridAggregate;
  AValue: Double): string;
var
  c: TTyGridColumn;
begin
  { #275: the column's own mask, when it has one, writes the whole text. }
  c := GridColumn(ACol);
  if (c <> nil) and (c.AggregateFormat <> '') then
    Exit(FormatFloat(c.AggregateFormat, AValue));
  if AKind in [gagCount, gagCountDistinct, gagCountFilled] then
    Result := AggregatePrefix(AKind) + IntToStr(Round(AValue))
  else
    Result := AggregatePrefix(AKind) + FormatFloat('0.##', AValue);
end;

function TTyCustomStringGrid.AggregatePrefix(AKind: TTyGridAggregate): string;
begin
  case AKind of
    gagSum:   Result := rsGridSumPrefix;
    gagAvg:   Result := rsGridAvgPrefix;
    gagMin:   Result := rsGridMinPrefix;
    gagMax:   Result := rsGridMaxPrefix;
    gagCount: Result := rsGridCountPrefix;
    gagCountDistinct: Result := rsGridCountDistinctPrefix;   { #276 }
    gagCountFilled:   Result := rsGridCountFilledPrefix;
  else        Result := '';    { gagCustom: the host's value carries no prefix of ours }
  end;
end;

function TTyCustomStringGrid.AggregateValue(ACol: Integer): Double;
var
  pos, dataRow, n: Integer;
  v, acc: Double;
  kind: TTyGridAggregate;
  txt: string;
  started, cacheable, handled: Boolean;
  bandRows: TTyIntArray;
begin
  Result := 0;

  { 宿主接管这一列?接管了就**直接返回**,连 gagNone 的判断都不做 ——
    宿主可能想给一个根本没配聚合口径的列显示合计。
    而且**不进缓存**:值由宿主随时给,控件收不到"外部数据变了"的通知,
    缓存住就是把一个陈旧的数钉在页脚上(与虚拟数据源同一条理由)。 }
  if Assigned(FOnColumnCalc) then
  begin
    handled := False;
    FOnColumnCalc(Self, ACol, Result, handled);
    if handled then Exit;
  end;

  kind := ColumnAggregate(ACol);
  if kind = gagNone then Exit;

  { 只遍历**显示序** —— 被过滤掉的行不参与统计,筛完总计立刻跟着变。 }
  if kind = gagCount then
  begin
    { #288: the data rows the band totals -- not the display positions, which hold heading
      and footer rows and leave out what a collapsed group or node hides }
    Result := Length(FooterBandRows);
    Exit;
  end;

  { #276: the host's own aggregate, over the rows the band totals. Not cached, for the
    reason OnColumnCalc's value is not: the host may change it at any time. }
  if kind = gagCustom then
  begin
    CustomAggregate(ACol, -1, FooterBandRows, Result, txt);
    Exit;
  end;

  { 页脚**每帧**都要问一次,而下面那一趟遍历的是全部显示行 ——
    百万行的表滚动时就是每帧一次 O(n)。缓存按列存,失效收口在
    InvalidateAggregates(数据改 / 显示序变 / 换聚合口径三处汇过去)。

    挂了 OnGetCellText 的表**不缓存**:值由宿主随时给,控件收不到"变了"的
    通知,缓存住就等于把一个陈旧的合计钉在页脚上 —— 那比慢糟得多。
    (与 CanSortPhysically 拒绝虚拟源同一条道理。) }
  cacheable := (ACol >= 0) and (not Assigned(FOnGetCellText));
  if cacheable then
  begin
    if Length(FAggValid) <> Header.Columns.Count then
    begin
      SetLength(FAggValid, Header.Columns.Count);
      SetLength(FAggCache, Header.Columns.Count);
      SetLength(FAggKind, Header.Columns.Count);
      for n := 0 to High(FAggValid) do FAggValid[n] := False;
    end;
    { #169:按别的口径算的数不作数 —— 运行时改了列的 Aggregate,页脚从前一直是旧值。 }
    if (ACol <= High(FAggValid)) and FAggValid[ACol] and (FAggKind[ACol] = kind) then
      Exit(FAggCache[ACol]);
  end;

  if kind in [gagCountDistinct, gagCountFilled] then
    Result := CountCellsOf(ACol, FooterBandRows, kind = gagCountDistinct)   { #276 }
  else
  begin
    acc := 0;
    n := 0;
    started := False;
    bandRows := FooterBandRows;       { #288: every data row that passes the filter }
    for pos := 0 to High(bandRows) do
    begin
      dataRow := bandRows[pos];
      { #169:started 只由 AccumulateCell 置 —— 从前这里每格都置,第一个显示的格子
        是空的或是文字时,Min/Max 就拿 0 去比。 }
      AccumulateCell(ACol, dataRow, kind, acc, n, started);
    end;

    { n = 0(整列一格数值都没有)也要记进缓存,否则空列每帧照样白扫一遍全表。 }
    if n > 0 then
      if kind = gagAvg then Result := acc / n else Result := acc;
  end;

  if cacheable and (ACol <= High(FAggValid)) then
  begin
    FAggCache[ACol] := Result;
    FAggKind[ACol] := kind;
    FAggValid[ACol] := True;
  end;
end;

function TTyCustomStringGrid.FooterText(ACol: Integer): string;
var
  kind: TTyGridAggregate;
  v: Double;
  txt: string;
begin
  Result := '';
  kind := ColumnAggregate(ACol);
  if kind = gagCustom then
  begin
    { #276: one call gives the value and the text; a non-empty text is shown as it is. }
    if Assigned(FOnAggregate) then
    begin
      CustomAggregate(ACol, -1, FooterBandRows, v, txt);
      if txt <> '' then Result := txt else Result := AggregateText(ACol, kind, v);
    end;
  end
  else if kind <> gagNone then
    Result := AggregateText(ACol, kind, AggregateValue(ACol));
  if Assigned(FOnGetFooterText) then FOnGetFooterText(Self, ACol, Result);
end;

procedure TTyCustomStringGrid.RenderFooter(P: TTyPainter; const M: TTyGridMetrics;
  const AFooterRect: TRect; const AFrame: TTyStyleSet);
var
  i, l, w: Integer;
  cRef: TTyColumn;
  fS: TTyStyleSet;
  ink: TTyColor;
  txt: string;
  r: TRect;
begin
  inherited RenderFooter(P, M, AFooterRect, AFrame);

  fS := GridPart('TyGridSummaryRow', CurrentStates);
  if tpTextColor in fS.Present then ink := fS.TextColor else ink := AFrame.TextColor;

  for i := 0 to Header.Columns.Count - 1 do
  begin
    cRef := TTyColumn(Header.Columns.Items[i]);
    if not Header.Columns.Shown(cRef) then Continue;   { #344 }
    txt := FooterText(i);
    if txt = '' then Continue;
    l := ColumnLeftPx(i);
    w := ColumnWidthPx(i);
    { 与单元格同一条裁剪规则:滚到冻结带底下的部分不露出来。收口在 ClipColToBody。 }
    if not ClipColToBody(M, i, l, w) then Continue;
    if (l >= M.ClientW) or (l + w <= 0) then Continue;
    r := Rect(l + ScaleI(4), AFooterRect.Top, l + w - ScaleI(4), AFooterRect.Bottom);
    if r.Right > r.Left then
      P.DrawText(r, txt, fS.FontName, ResolveFontSize(fS), fS.FontWeight,
        ink, cRef.Alignment, tlCenter, True);
  end;
end;

function TTyCustomStringGrid.CellRect(ACol, ARow: Integer): TRect;
var
  cs, rs, bc, br, lastPos, sl, sr: Integer;
  r2: TRect;
begin
  Result := inherited CellRect(ACol, ARow);
  if IsRectEmpty(Result) then Exit;

  if CellSpan(ACol, ARow, cs, rs) then
  begin
    { 基准格:向**阅读方向**吃 cs 列、向下吃 rs 行(按显示序)。
      走 ColumnSpanX:RTL 下末列在左,写 `Result.Right := 末列右缘`
      会得到一个反向矩形 —— 合并格于是整块消失。 }
    if cs > 1 then
      if ColumnSpanX(ACol, Min(ACol + cs, Header.Columns.Count) - 1, sl, sr) then
      begin
        Result.Left := sl;
        Result.Right := sr;
      end;
    if rs > 1 then
    begin
      lastPos := DataToDisplay(ARow) + rs - 1;
      if lastPos > DisplayRowCount - 1 then lastPos := DisplayRowCount - 1;
      r2 := TyGridRowRect(lastPos, GridMetrics);
      Result.Bottom := r2.Bottom;
    end;
    Exit;
  end;

  { 被别人覆盖的格没有自己的矩形 —— 否则会在合并区里画出格线与文字。 }
  BaseCellOf(ACol, ARow, bc, br);
  if (bc <> ACol) or (br <> ARow) then
    Result := Rect(0, 0, 0, 0);
end;

procedure TTyCustomStringGrid.MapToBaseCell(var ACol, ARow: Integer);
var
  bc, br: Integer;
begin
  BaseCellOf(ACol, ARow, bc, br);
  ACol := bc;
  ARow := br;
end;

{ ---- 单元格合并 ----------------------------------------------------------- }

procedure TTyCustomStringGrid.RecordRowCountUndo(AOldCount: Integer);
var
  e: TTyGridUndoEntry;
begin
  { 行数变了也算"改过"。SetCells 那个收口点接不到这一条:往空表里插一行
    一个格子都没搬,可表确实不一样了。撤销/重做也走这里,与 SetCells 同样对待
    (Ctrl+Z 之后仍算改过 —— 它未必回到了存盘时的样子)。 }
  FModified := True;
  if FUndoBusy then Exit;
  e.Kind := gukRowCount;
  e.Col := -1;
  e.Row := -1;
  e.OldText := '';
  e.OldCount := AOldCount;
  RecordUndo(e);
end;

procedure TTyCustomStringGrid.OpenUndoGroup;
begin
  if FUndoBusy or (FUndoLimit = 0) then Exit;
  Inc(FUndoDepth);
  if FUndoDepth = 1 then
  begin
    SetLength(FUndoOpen, 0);
    FUndoOverflow := False;
  end;
end;

procedure TTyCustomStringGrid.CloseUndoGroup;
begin
  if FUndoBusy or (FUndoLimit = 0) then Exit;
  if FUndoDepth = 0 then Exit;
  Dec(FUndoDepth);
  if FUndoDepth > 0 then Exit;          { 嵌套内层不结算 }
  if not FUndoOverflow then
  begin
    PushUndoStep(FUndoOpen);
    if Length(FUndoOpen) > 0 then SetLength(FRedoStack, 0);
  end;
  SetLength(FUndoOpen, 0);
  FUndoOverflow := False;
end;

procedure TTyCustomStringGrid.DoRowDragMove(AFrom, ATo: Integer);
begin
  MoveRow(AFrom, ATo);
end;

{ 直接看**实际的显示序**是不是恒等,而不是猜"有没有排序/分组/筛选"。
  更准:按一个本来就有序的列排出来仍然是恒等,这时没有任何理由拒绝合并或拖行;
  物理排序之后更是必然恒等 —— 那几条限制就此自动解除,不必再逐处去改。 }
function TTyCustomStringGrid.DisplayOrderIsDataOrder: Boolean;
begin
  EnsureOrder;
  Result := FOrderIsIdentity and (Length(FGroupCols) = 0);
end;

function TTyCustomStringGrid.RowsDisplayedConsecutively(ABaseRow, ACount: Integer): Boolean;
var
  i, p0: Integer;
begin
  Result := False;
  p0 := DataToDisplay(ABaseRow);
  if p0 < 0 then Exit;
  for i := 1 to ACount - 1 do
    if DataToDisplay(ABaseRow + i) <> p0 + i then Exit;
  Result := True;
end;

function TTyCustomStringGrid.ColsDisplayedConsecutively(ABaseCol, ACount: Integer): Boolean;
var
  i, p0: Integer;
begin
  p0 := ColumnPlace(ABaseCol);
  for i := 1 to ACount - 1 do
    if ColumnPlace(ABaseCol + i) <> p0 + i then Exit(False);
  Result := True;
end;

{ 选区在客户区里的外接矩形(显示序 → 像素)。 }
function TTyCustomStringGrid.SelectionBoundsRect: TRect;
var
  r: TRect;
  tl, br: TRect;
begin
  Result := Rect(0, 0, 0, 0);
  if Header.Columns.Count = 0 then Exit;
  r := ActiveSelectionRect;                 { 显示序空间(行与列都是) }
  tl := CellRect(ColumnAtPlace(r.Left), DisplayToData(r.Top));
  br := CellRect(ColumnAtPlace(r.Right), DisplayToData(r.Bottom));
  if IsRectEmpty(tl) or IsRectEmpty(br) then Exit;
  { 横轴取两端的并集,不是 `tl.Left .. br.Right`:r.Left / r.Right 是**列的屏幕次序**
    (按阅读方向数,与像素无关,所以它们不镜像),而 RTL 下次序小的那一列在屏幕右边
    —— 直接拼两端会得到一个反向矩形,选区外框与填充柄一起消失。 }
  Result := Rect(tl.Left, tl.Top, br.Right, br.Bottom);
  if br.Left < Result.Left then Result.Left := br.Left;
  if tl.Right > Result.Right then Result.Right := tl.Right;
end;

function TTyCustomStringGrid.FillHandleRect: TRect;
var
  b, bb: TRect;
  sz: Integer;
begin
  Result := Rect(0, 0, 0, 0);
  { 只读表**没有柄**:空矩形让绘制(RenderSelectionFrame)与命中(MouseDown)同时
    消失 —— 两处读的都是这一个矩形。画一个拖了没反应的柄,是"published 却不照办"
    的像素版;数据侧另有 FillFromSelectionTo 自己的守卫接住 API 直调。 }
  if FReadOnly then Exit;
  { No fill handle outside cell-selection mode — keep "what's drawn" == "what's hit". }
  if FSelectionMode <> gsmCell then Exit;
  if FGroupFocused then Exit;     { #346: no cell selected }
  { #139: the fill works on a run of data rows, so it is offered only while the rows on screen
    are that run -- sorted, filtered, grouped or with hidden rows, it wrote into rows the user
    could not see. }
  if not RowsShownInDataOrder then Exit;
  b := SelectionBoundsRect;
  if IsRectEmpty(b) then Exit;
  sz := ScaleI(StyleMetric('--grid-fill-handle-size', 6));
  { 贴在选区的**尾下角**、略微外探一点 —— 与 Excel 的手感一致,也更好点中。
    绘制(RenderSelectionFrame)与命中(MouseDown)读的都是这一个矩形。 }
  bb := ToReadingRect(b);
  Result := ToScreenRect(Rect(bb.Right - sz, b.Bottom - sz, bb.Right + 1, b.Bottom + 1));
end;

{ 源区里某一列是不是等差数列;是则给出首项与公差。
  只认整数:'10','20' 这种。浮点的等差在表格里少见,而误判的代价是把
  用户的数据算错 —— 宁可退回"循环重复"。 }
function TTyCustomStringGrid.ArithmeticStep(ACol, AFrom, ATo: Integer;
  out AFirst, AStep: Integer): Boolean;
var
  r, v, prev, d: Integer;
  started: Boolean;
begin
  Result := False;
  AFirst := 0;
  AStep := 0;
  if ATo <= AFrom then Exit;                 { 单格不算数列 }
  started := False;
  prev := 0;
  d := 0;
  for r := AFrom to ATo do
  begin
    if not TryStrToInt(Trim(GetCellText(ACol, r)), v) then Exit;
    if r = AFrom then AFirst := v
    else
    begin
      if not started then
      begin
        d := v - prev;
        started := True;
      end
      else if v - prev <> d then Exit;       { 不是等差 }
    end;
    prev := v;
  end;
  if not started then Exit;
  AStep := d;
  Result := True;
end;

procedure TTyCustomStringGrid.FillFromSelectionTo(ACol, ARow: Integer);
var
  src: TRect;
  tgt: TRect;
  handled: Boolean;
  c, p, r, n, srcH, idx, first, step: Integer;
  places: TRect;
begin
  { ReadOnly 下填充被拒。柄本身在 FillHandleRect 里已经变空(不画、点不中),
    这一句守的是 API 直调 —— 宿主自己的"向下填充"菜单项也改不了只读表。
    放在 OnFillCells 之前,与粘贴那头同一个理由:不请宿主否决一个不会发生的操作。 }
  if FReadOnly then Exit;
  if not RowsShownInDataOrder then Exit;     { #139: see FillHandleRect }
  src := Selection;                          { 数据行坐标 }
  { 填哪几列看**屏幕上**选中的那一段(#111):列被拖过之后,src 的左右两角是屏幕两头
    那两列的下标,左角的下标可以比右角大,下标区间也不是选中的那几列。 }
  places := ActiveSelectionRect;
  if src.Bottom < src.Top then Exit;
  if ARow < 0 then ARow := 0;
  if ARow > RowCount - 1 then ARow := RowCount - 1;

  { 只支持**纵向**填充 —— 横向拖柄在表格里远没那么常用,而做一半的
    可供性比没有更糟。柄拖到源区之内(往回缩)也不做。 }
  if ARow <= src.Bottom then Exit;
  tgt := Rect(src.Left, src.Bottom + 1, src.Right, ARow);

  handled := False;
  if Assigned(FOnFillCells) then FOnFillCells(Self, src, tgt, handled);
  if handled then Exit;

  srcH := src.Bottom - src.Top + 1;
  BeginUpdate;
  try
    for p := places.Left to places.Right do
    begin
      c := ColumnAtPlace(p);
      { 逐格/逐列只读走 EditorKindFor 这同一道门 —— 粘贴(PasteFromText)与剪切
        (CutToClipboard)一直这么问,填充从前**不问**,于是同一格"不能改"对三条
        路径答两种话。跳过的是**写入**,计数器照走:位置阶梯保持一致,10,20 铺过
        一格锁定的第 3 行得到 30,_,50,而不是 30,_,40(等差的值由**位置**定,
        不由"跳过了几个"定;循环重复分支同理)。 }
      if ArithmeticStep(c, src.Top, src.Bottom, first, step) then
      begin
        { 等差:接着往下推。 }
        n := 1;
        for r := tgt.Top to tgt.Bottom do
        begin
          if CanEditCell(c, r) then   { #168 }
            SetEditText(c, r, IntToStr(first + (srcH - 1 + n) * step));
          Inc(n);
        end;
      end
      else
      begin
        { 其余:按源区循环重复(单格时退化成复制)。 }
        idx := 0;
        for r := tgt.Top to tgt.Bottom do
        begin
          if CanEditCell(c, r) then   { #168 }
            SetEditText(c, r, GetCellText(c, src.Top + (idx mod srcH)));
          Inc(idx);
        end;
      end;
    end;
  finally
    EndUpdate;
  end;

  { 与 Excel 一致:填完之后选区覆盖到新范围。 }
  SelectRange(src.Left, src.Top, src.Right, tgt.Bottom);
end;

const
  { 版式串的头。版本号独立于控件版本 —— 只有**格式**变了才动它。
    #351: /2 adds |groups= and |collapsed=; a /1 string still loads, its grouping untouched. }
  TyGridLayoutTag = 'TYGRIDLAYOUT/2';
  TyGridLayoutTag1 = 'TYGRIDLAYOUT/1';
  { 全状态流(SaveToStream / LoadFromStream)的头。同一条纪律:版本号跟格式走。
    读的时候第一行不等于它就直接抛 —— 有头才分得清"这是我们的流"和
    "这是别人喂来的一段 CSV"。 }
  TyGridStateTag = 'TYGRIDSTATE/1';
  { 头部字段与内容之间的分界行。内容段可以含换行(引号内的),所以它只能是
    "这一行之后全是内容",不能再按行找边界。 }
  TyGridStateContentMark = 'csv';
  { 全状态流内容段的分隔符。固定成逗号(不给调用方选):文件是我们自己读回来的,
    分隔符可配只会多出一个"存的时候用了什么"必须一起存下来的状态。 }
  TyGridStateDelim = ',';

{ #351: a collapsed group's path in the layout string: '%', the string's separators ('|', ',',
  ':', '='), quotes and control characters as %XX, so that any key survives. }
function TyLayoutEscape(const AText: string): string;
var
  i: Integer;
begin
  Result := '';
  for i := 1 to Length(AText) do
    if (AText[i] in ['%', '|', ',', ':', '=', '"', '''']) or (AText[i] < ' ') then
      Result := Result + '%' + IntToHex(Ord(AText[i]), 2)
    else
      Result := Result + AText[i];
end;

{ False for a '%' not followed by two hex digits. }
function TyLayoutUnescape(const AText: string; out AResult: string): Boolean;
var
  i, v: Integer;
begin
  Result := False;
  AResult := '';
  i := 1;
  while i <= Length(AText) do
  begin
    if AText[i] = '%' then
    begin
      if (i + 2 > Length(AText))
         or not TryStrToInt('$' + Copy(AText, i + 1, 2), v) then Exit;
      AResult := AResult + Chr(v);
      Inc(i, 3);
    end
    else
    begin
      AResult := AResult + AText[i];
      Inc(i);
    end;
  end;
  Result := True;
end;

{ #351: the paths of AList, escaped, joined with ',' -- in one string built once (a string grown
  path by path is copied over and over: 50 000 collapsed groups) }
function TyJoinLayoutPaths(AList: TStrings): string;
var
  e: array of string;
  i, n, p: Integer;
begin
  Result := '';
  if AList.Count = 0 then Exit;
  SetLength(e, AList.Count);
  n := -1;
  for i := 0 to AList.Count - 1 do
  begin
    e[i] := TyLayoutEscape(AList[i]);
    Inc(n, Length(e[i]) + 1);
  end;
  SetLength(Result, n);
  p := 1;
  for i := 0 to High(e) do
  begin
    if i > 0 then
    begin
      Result[p] := ',';
      Inc(p);
    end;
    if e[i] <> '' then Move(e[i][1], Result[p], Length(e[i]));
    Inc(p, Length(e[i]));
  end;
end;

function TTyCustomStringGrid.GroupPathSet: TStringList;
var
  i: Integer;
begin
  Result := TStringList.Create;
  Result.CaseSensitive := True;
  Result.UseLocale := False;
  Result.Capacity := Length(FGroups);
  for i := 0 to High(FGroups) do Result.Add(FGroups[i].Path);
  TyGroupPathList(Result);       { sorted once }
end;

procedure TTyCustomStringGrid.LayoutGroupStates(out ACollapsed, AOpened: string);
var
  cur, shut, open: TStringList;
  i: Integer;
begin
  ACollapsed := '';
  AOpened := '';
  if GetGroupCol < 0 then Exit;
  EnsureOrder;
  cur := GroupPathSet;
  shut := TStringList.Create;
  open := TStringList.Create;
  try
    shut.CaseSensitive := True;
    shut.UseLocale := False;
    open.CaseSensitive := True;
    open.UseLocale := False;
    for i := 0 to High(FGroups) do
      if FGroups[i].Collapsed then shut.Add(FGroups[i].Path)
      else open.Add(FGroups[i].Path);
    { the states it remembers for groups it has not now (filtered out) }
    for i := 0 to FCollapsed.Count - 1 do
      if cur.IndexOf(FCollapsed[i]) < 0 then shut.Add(FCollapsed[i]);
    for i := 0 to FOpenedGroups.Count - 1 do
      if cur.IndexOf(FOpenedGroups[i]) < 0 then open.Add(FOpenedGroups[i]);
    shut.Sort;
    open.Sort;
    ACollapsed := TyJoinLayoutPaths(shut);
    AOpened := TyJoinLayoutPaths(open);
  finally
    open.Free;
    shut.Free;
    cur.Free;
  end;
end;

function TTyCustomStringGrid.SaveLayoutToString: string;
var
  i: Integer;
  c: TTyColumn;          { 别叫 col —— 与网格的 Col 属性撞名 }
  colTxt, sorts: string; { 别叫 cols —— 同理,与 Cols[] 属性撞名 }
  grp, shut, open: string;
  gc: TTyGridColumn;
begin
  colTxt := '';
  for i := 0 to Header.Columns.Count - 1 do
  begin
    c := TTyColumn(Header.Columns.Items[i]);
    if colTxt <> '' then colTxt := colTxt + ',';
    colTxt := colTxt + Format('%d:%d:%d',
      [c.Width, Ord(coVisible in c.Options), c.Position]);
  end;

  sorts := '';
  for i := 0 to High(FSortKeys) do
  begin
    if sorts <> '' then sorts := sorts + ',';
    sorts := sorts + Format('%d:%d', [FSortKeys[i].Col, Ord(FSortKeys[i].Dir)]);
  end;

  { #351: the grouped columns as column:GroupIndex:GroupDirection, and the collapsed groups by
    path -- the ones the grid has now and the ones it remembers for keys it has not (filtered
    out), so that they come back collapsed }
  grp := '';
  for i := 0 to Header.Columns.Count - 1 do
  begin
    gc := GridColumn(i);
    if (gc = nil) or (gc.GroupIndex < 0) then Continue;
    if grp <> '' then grp := grp + ',';
    grp := grp + Format('%d:%d:%d', [i, gc.GroupIndex, Ord(gc.GroupDirection)]);
  end;
  LayoutGroupStates(shut, open);

  { #351: a grid that has never been grouped writes the /1 string, byte for byte what 3.x
    writes and reads; /2 only when there is grouping to carry (an ungrouping included) }
  if (grp = '') and not FGroupedOnce then
    Exit(Format('%s|cols=%s|sort=%s|frozen=%d,%d,%d,%d',
      [TyGridLayoutTag1, colTxt, sorts,
       FFixedCols, EffectiveFixedColsRight, FFixedRows, FFixedRowsBottom]));
  Result := Format('%s|cols=%s|sort=%s|frozen=%d,%d,%d,%d|groups=%s|collapsed=%s',
    [TyGridLayoutTag, colTxt, sorts,
     FFixedCols, EffectiveFixedColsRight, FFixedRows, FFixedRowsBottom, grp, shut]);
  { #352: where groups start collapsed (GroupsExpandedLevels), the open ones too -- they come
    back open however late their rows arrive }
  if (FGroupsExpandedLevels >= 0) and (GetGroupCol >= 0) then
    Result := Result + '|opened=' + open;
end;

function TTyCustomStringGrid.LoadLayoutFromString(const AText: string): Boolean;
var
  parts, one, fields: TStringList;
  i, n: Integer;
  colsTxt, sortTxt, frozenTxt: string;
  w, vis, pos: Integer;
  { 先全解析到这里,全部合法了再往控件上写 —— 半套版式比不还原更难查。 }
  newW, newVis, newPos: array of Integer;
  newSortCol, newSortDir: array of Integer;
  fl, fr, ft, fb: Integer;
  { #351 }
  isV2: Boolean;
  newGrpCol, newGrpLevel, newGrpDir: array of Integer;
  newShut: TStringList;
  path: string;
  gc: TTyGridColumn;
  { #352 }
  hasOpened: Boolean;
  newOpen: TStringList;

  function Field(const ASrc, AName: string): string;
  var j: Integer;
  begin
    Result := '';
    for j := 0 to parts.Count - 1 do
      if Copy(parts[j], 1, Length(AName) + 1) = AName + '=' then
        Exit(Copy(parts[j], Length(AName) + 2, MaxInt));
  end;

  function HasField(const AName: string): Boolean;
  var j: Integer;
  begin
    Result := False;
    for j := 0 to parts.Count - 1 do
      if Copy(parts[j], 1, Length(AName) + 1) = AName + '=' then Exit(True);
  end;

  { #351: a list of escaped paths into AList; False for one that is not escaped right }
  function ReadPaths(const AName: string; AList: TStringList): Boolean;
  var j: Integer;
  begin
    Result := False;
    one.DelimitedText := Field(AText, AName);
    if Field(AText, AName) = '' then one.Clear;
    AList.Sorted := False;
    AList.Capacity := one.Count;
    for j := 0 to one.Count - 1 do
    begin
      if not TyLayoutUnescape(one[j], path) then Exit;
      AList.Add(path);
    end;
    TyGroupPathList(AList);      { sorted once }
    Result := True;
  end;

  function ParseIntStrict(const ATxt: string; out AValue: Integer): Boolean;
  begin
    Result := TryStrToInt(Trim(ATxt), AValue);
  end;

begin
  Result := False;
  if AText = '' then Exit;

  parts := TStringList.Create;
  one := TStringList.Create;
  fields := TStringList.Create;
  newShut := TStringList.Create;
  newShut.CaseSensitive := True;     { a path names exactly one group (#289) }
  newOpen := TStringList.Create;     { #352 }
  try
    parts.Delimiter := '|';
    parts.StrictDelimiter := True;
    parts.DelimitedText := AText;
    if parts.Count = 0 then Exit;
    { 版本对不上就**什么都不做** —— 猜着读一个不认识的格式只会读出垃圾。
      #351: /1 (no grouping in it) still reads; the grouping is then left as it is. }
    isV2 := parts[0] = TyGridLayoutTag;
    if not isV2 and (parts[0] <> TyGridLayoutTag1) then Exit;

    colsTxt := Field(AText, 'cols');
    sortTxt := Field(AText, 'sort');
    frozenTxt := Field(AText, 'frozen');

    { --- 列 --- }
    one.Delimiter := ',';
    one.StrictDelimiter := True;
    one.DelimitedText := colsTxt;
    if one.Count <> Header.Columns.Count then Exit;   { 列数对不上,整串作废 }
    SetLength(newW, one.Count);
    SetLength(newVis, one.Count);
    SetLength(newPos, one.Count);
    for i := 0 to one.Count - 1 do
    begin
      fields.Delimiter := ':';
      fields.StrictDelimiter := True;
      fields.DelimitedText := one[i];
      if fields.Count <> 3 then Exit;
      if not ParseIntStrict(fields[0], w) then Exit;
      if not ParseIntStrict(fields[1], vis) then Exit;
      if not ParseIntStrict(fields[2], pos) then Exit;
      if w < 0 then Exit;
      newW[i] := w;
      newVis[i] := vis;
      newPos[i] := pos;
    end;

    { --- 排序键 --- }
    SetLength(newSortCol, 0);
    SetLength(newSortDir, 0);
    if Trim(sortTxt) <> '' then
    begin
      one.DelimitedText := sortTxt;
      SetLength(newSortCol, one.Count);
      SetLength(newSortDir, one.Count);
      for i := 0 to one.Count - 1 do
      begin
        fields.DelimitedText := one[i];
        if fields.Count <> 2 then Exit;
        if not ParseIntStrict(fields[0], w) then Exit;
        if not ParseIntStrict(fields[1], vis) then Exit;
        if (w < 0) or (w >= Header.Columns.Count) then Exit;
        newSortCol[i] := w;
        newSortDir[i] := vis;
      end;
    end;

    { --- 冻结数 --- }
    one.DelimitedText := frozenTxt;
    if one.Count <> 4 then Exit;
    if not ParseIntStrict(one[0], fl) then Exit;
    if not ParseIntStrict(one[1], fr) then Exit;
    if not ParseIntStrict(one[2], ft) then Exit;
    if not ParseIntStrict(one[3], fb) then Exit;
    if (fl < 0) or (fr < 0) or (ft < 0) or (fb < 0) then Exit;

    { --- #351: grouping (/2 only): column:level:direction, and the collapsed paths --- }
    SetLength(newGrpCol, 0);
    SetLength(newGrpLevel, 0);
    SetLength(newGrpDir, 0);
    hasOpened := False;
    if isV2 then
    begin
      one.DelimitedText := Field(AText, 'groups');
      if Trim(Field(AText, 'groups')) = '' then one.Clear;
      SetLength(newGrpCol, one.Count);
      SetLength(newGrpLevel, one.Count);
      SetLength(newGrpDir, one.Count);
      for i := 0 to one.Count - 1 do
      begin
        fields.DelimitedText := one[i];
        if fields.Count <> 3 then Exit;
        if not ParseIntStrict(fields[0], newGrpCol[i]) then Exit;
        if not ParseIntStrict(fields[1], newGrpLevel[i]) then Exit;
        if not ParseIntStrict(fields[2], newGrpDir[i]) then Exit;
        if (newGrpCol[i] < 0) or (newGrpCol[i] >= Header.Columns.Count)
           or (GridColumn(newGrpCol[i]) = nil) then Exit;
        if newGrpLevel[i] < 0 then Exit;
        if (newGrpDir[i] < Ord(Low(TTySortDirection)))
           or (newGrpDir[i] > Ord(High(TTySortDirection))) then Exit;
        for n := 0 to i - 1 do
          if newGrpCol[n] = newGrpCol[i] then Exit;      { a column named twice }
      end;
      if not ReadPaths('collapsed', newShut) then Exit;
      { #352: the open groups, written where groups start collapsed (absent: an older /2) }
      hasOpened := HasField('opened');
      if not ReadPaths('opened', newOpen) then Exit;
    end;

    { --- 全部合法,现在才动控件 --- }
    BeginUpdate;
    try
      for i := 0 to High(newW) do
      begin
        TTyColumn(Header.Columns.Items[i]).Width := newW[i];
        if newVis[i] <> 0 then ShowColumn(i) else HideColumn(i);
      end;
      { 位置按**目标次序**从左往右一个个放:放到第 n 位的那一列只挤动 n 之后的,
        前面放好的不动。从前按下标逐列设,后设的会把先设好的挤开 —— 有些顺序
        (比如 D C A B)存得下、读不回来(#111)。 }
      for n := 0 to High(newPos) do
        for i := 0 to High(newPos) do
          if newPos[i] = n then
            TTyColumn(Header.Columns.Items[i]).Position := n;
      FixedCols := fl;
      FixedColsRight := fr;
      FixedRows := ft;
      FixedRowsBottom := fb;

      SetLength(FSortKeys, Length(newSortCol));
      for i := 0 to High(newSortCol) do
      begin
        FSortKeys[i].Col := newSortCol[i];
        FSortKeys[i].Dir := TTySortDirection(newSortDir[i]);
      end;
      if Length(FSortKeys) > 0 then
      begin
        FSortCol := FSortKeys[0].Col;
        FSortDir := FSortKeys[0].Dir;
        ShowSortInHeader(FSortCol, FSortDir);
      end
      else
      begin
        FSortCol := -1;
        ShowSortInHeader(NoColumn, sdAscending);
      end;
      InvalidateOrder;
      InvalidateColumnCache;

      { #351: the columns are written as GroupByColumns writes them, then the grouping is
        taken in once; it forgets the collapsed groups, and the layout's go in instead }
      if isV2 then
      begin
        Inc(FGroupColsSync);
        try
          for i := 0 to Header.Columns.Count - 1 do
          begin
            gc := GridColumn(i);
            if gc <> nil then gc.GroupIndex := -1;
          end;
          for i := 0 to High(newGrpCol) do
          begin
            gc := GridColumn(newGrpCol[i]);
            gc.GroupDirection := TTySortDirection(newGrpDir[i]);
            gc.GroupIndex := newGrpLevel[i];
          end;
        finally
          Dec(FGroupColsSync);
        end;
        FGroupColsStale := False;
        ApplyGroupCols(ColumnsGroupCols, True);
        { the layout's states go in as paths: they apply to each group whenever it appears --
          one there now, one whose rows come later, one filtered out now }
        FCollapsed.Assign(newShut);
        if hasOpened then
          FOpenedGroups.Assign(newOpen)       { #352 }
        else if FGroupsExpandedLevels >= 0 then
        begin
          { #352: saved where every group started open (no list of open ones): what it does not
            list as collapsed was open -- the groups the grid has now, also at a level
            GroupsExpandedLevels would start collapsed }
          InvalidateOrder;
          EnsureOrder;
          newOpen.Sorted := False;
          for i := 0 to High(FGroups) do
            if newShut.IndexOf(FGroups[i].Path) < 0 then newOpen.Add(FGroups[i].Path);
          TyGroupPathList(newOpen);
          FOpenedGroups.Assign(newOpen);
        end;
        InvalidateOrder;
      end;
    finally
      EndUpdate;
    end;
    UpdateScrollBars;
    Invalidate;
    Result := True;
  finally
    newOpen.Free;
    newShut.Free;
    fields.Free;
    one.Free;
    parts.Free;
  end;
end;

{ 这一列是不是某一级的分组列。去重要按"属于分组列集合"判,
  而不是"等于最外层那个" —— 后者正是上一版漏掉内层的原因。 }
function TTyCustomStringGrid.IsGroupColumn(ACol: Integer): Boolean;
var i: Integer;
begin
  Result := False;
  GroupColsNow;     { #343 }
  for i := 0 to High(FGroupCols) do
    if FGroupCols[i] = ACol then Exit(True);
end;

function TTyCustomStringGrid.GetGroupCol: Integer;
begin
  GroupColsNow;     { #343 }
  if Length(FGroupCols) = 0 then Result := -1 else Result := FGroupCols[0];
end;

function TTyCustomStringGrid.GroupColumns: TTyIntArray;
var i: Integer;
begin
  GroupColsNow;     { #343 }
  SetLength(Result, Length(FGroupCols));
  for i := 0 to High(FGroupCols) do Result[i] := FGroupCols[i];
end;

{ #343: GroupByColumns is a shortcut that writes the columns: GroupIndex 0, 1, ... on the
  columns of ACols (an index out of range and a column named twice are passed over) and -1 on
  every other. GroupDirection is left as it is. }
procedure TTyCustomStringGrid.GroupByColumns(const ACols: array of Integer);
var
  i, n: Integer;
  c: TTyGridColumn;
begin
  Inc(FGroupColsSync);
  try
    for i := 0 to Header.Columns.Count - 1 do
    begin
      c := GridColumn(i);
      if c <> nil then c.GroupIndex := -1;
    end;
    n := 0;
    for i := 0 to High(ACols) do
    begin
      c := GridColumn(ACols[i]);
      if (c = nil) or (c.GroupIndex >= 0) then Continue;
      c.GroupIndex := n;
      Inc(n);
    end;
  finally
    Dec(FGroupColsSync);
  end;
  FGroupColsStale := False;
  ApplyGroupCols(ColumnsGroupCols, True);
end;

function TTyCustomStringGrid.ColumnsGroupCols: TTyIntArray;
var
  i, j, n, v, gone: Integer;
  c: TTyGridColumn;
  levels: array of Integer;
begin
  SetLength(Result, 0);
  n := 0;
  gone := 0;
  for i := 0 to Header.Columns.Count - 1 do
  begin
    c := GridColumn(i);
    { a column being destroyed is still in the collection while it says so (cnExtracting):
      it counts for nothing, and the columns after it are where they will be }
    if (c <> nil) and c.FGoing then
    begin
      Inc(gone);
      Continue;
    end;
    if (c = nil) or (c.GroupIndex < 0) then Continue;
    { insertion by GroupIndex; an equal one goes after (column order breaks the tie) }
    v := c.GroupIndex;
    SetLength(Result, n + 1);
    SetLength(levels, n + 1);
    j := n;
    while (j > 0) and (levels[j - 1] > v) do
    begin
      Result[j] := Result[j - 1];
      levels[j] := levels[j - 1];
      Dec(j);
    end;
    Result[j] := i - gone;
    levels[j] := v;
    Inc(n);
  end;
end;

function TTyCustomStringGrid.GroupLevelDirection(ALevel: Integer): TTySortDirection;
var
  c: TTyGridColumn;
begin
  Result := sdAscending;
  if (ALevel < 0) or (ALevel > High(FGroupCols)) then Exit;
  c := GridColumn(FGroupCols[ALevel]);
  if c <> nil then Result := c.GroupDirection;
end;

procedure TTyCustomStringGrid.ColumnGroupingChanged(ADirectionOnly: Boolean);
begin
  if [csLoading, csDestroying] * ComponentState <> [] then Exit;   { Loaded takes them in }
  if FGroupColsSync > 0 then Exit;     { GroupByColumns takes them in once it is done }
  if FColumnsReshaping > 0 then Exit;  { indexes in flux; ShiftColumnState keeps them }
  if ADirectionOnly then
  begin
    { the same groups in another order: the collapsed ones stay collapsed }
    InvalidateOrder;
    UpdateScrollBars;
    Invalidate;
    Exit;
  end;
  FGroupColsStale := False;
  ApplyGroupCols(ColumnsGroupCols, False);
end;

procedure TTyCustomStringGrid.GroupColumnGoing;
begin
  if csDestroying in ComponentState then Exit;
  if Length(FGroupCols) > 0 then
  begin
    FGroupColsStale := True;
    InvalidateOrder;
  end;
end;

procedure TTyCustomStringGrid.GroupColsNow;
begin
  if not FGroupColsStale then Exit;
  if [csLoading, csDestroying] * ComponentState <> [] then Exit;
  if (FColumnsReshaping > 0) or FBuildingOrder then Exit;
  FGroupColsStale := False;
  ApplyGroupCols(ColumnsGroupCols, False);
  { GroupByColumns took them in meanwhile, or nothing changed: either way they are current }
end;

procedure TTyCustomStringGrid.ApplyGroupCols(const ACols: TTyIntArray; AForce: Boolean);
var
  i, n: Integer;
  same: Boolean;
begin
  n := Length(ACols);
  same := n = Length(FGroupCols);
  if same then
    for i := 0 to n - 1 do
      if ACols[i] <> FGroupCols[i] then
      begin
        same := False;
        Break;
      end;
  if same and not AForce then Exit;
  SetLength(FGroupCols, n);
  for i := 0 to n - 1 do FGroupCols[i] := ACols[i];
  if n > 0 then FGroupedOnce := True;     { #351 }
  FCollapsed.Clear;        { 层级变了,旧的折叠路径不再有意义 }
  FOpenedGroups.Clear;     { #352: GroupsExpandedLevels starts the new groups afresh }
  { a group index or a path taken before this names nothing now }
  Inc(FGroupingGen);
  Inc(FGroupsGen);
  { #289: an ungrouped grid has no groups. The order of an ungrouped grid is built without
    BuildGroups, so the old groups would stay: GroupCount answered the old number, and the
    calls that go over every group found them and fired their events. }
  if n = 0 then
  begin
    SetLength(FGroups, 0);
    SetLength(FHeadPos, 0);
    SetLength(FGroupKeys, 0);
    FGroupFooterCount := 0;
  end;
  { #346: the groups are others now: the cursor leaves the group row it was on }
  if FGroupFocused then LeaveGroupFocus(True);
  InvalidateOrder;
  { #344: other columns are grouped by now -- other columns are hidden }
  if FHideGroupedColumns then
  begin
    ColumnsShownChanged;
    KeepCursorOffHiddenColumn;
  end;
  UpdateScrollBars;
  Invalidate;
end;

function TTyCustomStringGrid.MergeSelection: Boolean;
var
  r: TRect;
  i, baseRow, baseCol, prev, dr: Integer;   { 别叫 top —— 与 TRect.Top 撞名 }
begin
  Result := False;
  r := ActiveSelectionRect;            { 显示序空间 }
  if (r.Right <= r.Left) and (r.Bottom <= r.Top) then Exit;

  { 屏幕上连着的一段,必须同时是**数据行上连续升序的一段**。
    排过序/筛过之后,屏幕上挨着的几行在数据里可能天各一方 —— 把它们合成一块
    没有意义:换个排序块就散了。这种时候宁可什么都不做,也不要吞掉别的行。 }
  baseRow := DisplayToData(r.Top);
  if baseRow < 0 then Exit;
  prev := baseRow;
  for i := r.Top + 1 to r.Bottom do
  begin
    dr := DisplayToData(i);
    if dr <> prev + 1 then Exit;
    prev := dr;
  end;

  { 列同理(#111):屏幕上挨着的几列,得同时是下标连续升序的几列 —— 合并块按下标记。 }
  baseCol := ColumnAtPlace(r.Left);
  for i := r.Left + 1 to r.Right do
    if ColumnAtPlace(i) <> baseCol + (i - r.Left) then Exit;

  MergeCells(baseCol, baseRow, r.Right - r.Left + 1, r.Bottom - r.Top + 1);
  Result := True;
end;

procedure TTyCustomStringGrid.MergeCells(ACol, ARow, AColSpan, ARowSpan: Integer);
var
  cs, rs: Integer;
begin
  if (AColSpan <= 1) and (ARowSpan <= 1) then
  begin
    UnmergeCells(ACol, ARow);
    Exit;
  end;
  if AColSpan < 1 then AColSpan := 1;
  if ARowSpan < 1 then ARowSpan := 1;
  { 越界的跨度直接钳住 —— 让"单位算错了"的调用方拿到一个不吞别人的结果,
    而不是把下面几十行悄悄卷进来。 }
  if ARow + ARowSpan > RowCount then ARowSpan := RowCount - ARow;
  if ACol + AColSpan > FHeader.Columns.Count then
    AColSpan := FHeader.Columns.Count - ACol;
  if (AColSpan <= 1) and (ARowSpan <= 1) then
  begin
    UnmergeCells(ACol, ARow);
    Exit;
  end;
  { 合并成它已经是的那个跨度 = 不是一次改动(见 SetCellColor 里那段说明)。 }
  if CellSpan(ACol, ARow, cs, rs) and (cs = AColSpan) and (rs = ARowSpan) then Exit;
  with FAttrs.Ensure(CellKey(ACol, ARow)) do
  begin
    if (ColSpan <= 1) and (RowSpan <= 1) then Inc(FMergeCount);
    ColSpan := AColSpan;
    RowSpan := ARowSpan;
    { 记住最大跨度 —— BaseCellOf 只需回扫这么远。合并区通常只有 2x2,
      而不收敛的话每格都要扫到 (0,0)。只增不减:拆合并时不缩小,
      顶多让回扫多走几格,不会算错。 }
    if AColSpan > FMaxColSpan then FMaxColSpan := AColSpan;
    if ARowSpan > FMaxRowSpan then FMaxRowSpan := ARowSpan;
  end;
  Invalidate;
end;

procedure TTyCustomStringGrid.UnmergeCells(ACol, ARow: Integer);
var
  k: string;
  a: TTyGridCellAttr;
begin
  k := CellKey(ACol, ARow);
  a := FAttrs.Find(k);
  if a = nil then Exit;
  if (a.ColSpan <= 1) and (a.RowSpan <= 1) then Exit;   { 本来就没合并 }
  a := FAttrs.Mutate(k);
  Dec(FMergeCount);
  a.ColSpan := 1;
  a.RowSpan := 1;
  FAttrs.DropIfDefault(k);      { 只剩默认值就别占着位置 }
  Invalidate;
end;

procedure TTyCustomStringGrid.ClearMerges;
var
  keys: TStringList;
  i: Integer;
  a: TTyGridCellAttr;
begin
  { 只清合并,不能把同一条目上的别的属性(底色/只读)一起清掉。 }
  { 一次清掉所有合并 = **一条**撤销记录。逐格记的话,清 20 处合并
    要按 20 次 Ctrl+Z —— 与粘贴/剪切/批量增删行同一族。 }
  BeginUpdate;
  keys := TStringList.Create;
  try
    FAttrs.SnapshotKeys(keys);
    for i := 0 to keys.Count - 1 do
    begin
      a := FAttrs.Find(keys[i]);
      if a = nil then Continue;
      { 本来就没合并的条目跳过 —— 否则每一条都发一次"即将改动",
        撤销栈里攒一堆什么都没变的条目(Ctrl+Z 一次看不出动静)。 }
      if (a.ColSpan <= 1) and (a.RowSpan <= 1) then Continue;
      a := FAttrs.Mutate(keys[i]);
      a.ColSpan := 1;
      a.RowSpan := 1;
      FAttrs.DropIfDefault(keys[i]);
    end;
    FMergeCount := 0;
  finally
    keys.Free;
    EndUpdate;
  end;
  Invalidate;
end;

function TTyCustomStringGrid.MaxRowSpanHint: Integer;
begin
  Result := FMaxRowSpan;
  if Result < 1 then Result := 1;
end;

function TTyCustomStringGrid.CellSpan(ACol, ARow: Integer;
  out AColSpan, ARowSpan: Integer): Boolean;
var
  a: TTyGridCellAttr;
begin
  AColSpan := 1;
  ARowSpan := 1;
  { 全表一个合并都没有时直接走人 —— 连 CellKey 那个临时字符串都别建。
    这条查询在渲染路径上每格要走好几次。 }
  if FMergeCount = 0 then Exit(False);
  a := FAttrs.Find(CellKey(ACol, ARow));
  if a = nil then Exit(False);
  AColSpan := a.ColSpan;
  ARowSpan := a.RowSpan;
  { 合并块记的是一段**数据行**。只有这段数据行此刻正连续升序地显示着,它才成立
    —— 排序/筛选/隐藏行会把它们打散,那时若还照着"从基准格往下数 rs 个
    **显示行**"去画(CellRect / BaseCellOf 就是这么消费它的),盖住的已经是
    另外几行了:合并块会"糊"到别处去。
    失效不等于销毁:排回去它自己就回来了。 }
  if (ARowSpan > 1) and (not RowsDisplayedConsecutively(ARow, ARowSpan)) then
    ARowSpan := 1;
  { 列同理:跨的是一段**列下标**,列被拖开或倒了个儿就不成立,拖回来又成立(#111)。
    BaseCellOf 按下标往左回扫、格线按 i 与 i+1 问"同一块吗",都靠这一句才对。 }
  if (AColSpan > 1) and (not ColsDisplayedConsecutively(ACol, AColSpan)) then
    AColSpan := 1;
  Result := (AColSpan > 1) or (ARowSpan > 1);
end;

function TTyCustomStringGrid.IsBaseCell(ACol, ARow: Integer): Boolean;
var
  cs, rs: Integer;
begin
  Result := CellSpan(ACol, ARow, cs, rs);
end;

procedure TTyCustomStringGrid.BaseCellOf(ACol, ARow: Integer;
  out ABaseCol, ABaseRow: Integer);
var
  c, r, cs, rs, pos, basePos, minC, minP: Integer;
begin
  ABaseCol := ACol;
  ABaseRow := ARow;
  if ACol < 0 then Exit;
  { **没有任何合并时立刻走人。**

    下面那个双重循环是 O(列 x 显示行) 的,每次迭代还要建一个 CellKey 字符串、
    查一次排序表 —— 而 CellRect 每格都会调到这里。于是"一个合并都没有"的普通表
    也要为合并功能付 O(格数 x 列数 x 行数) 的代价:实测这一条就占了整帧的一半。
    合并本来就是稀疏的例外,不该让常态替它买单。 }
  if FMergeCount = 0 then Exit;
  pos := DataToDisplay(ARow);
  if pos < 0 then Exit;

  { 往左上找覆盖住本格的基准格。**只回扫到最大跨度那么远** ——
    再远的格不可能覆盖到这里。不收敛的话每格都要扫到 (0,0),整体成 O(n^2)。
    纵向按**显示序**判定 —— 合并是屏幕上的一块矩形。 }
  minC := ACol - FMaxColSpan + 1;   if minC < 0 then minC := 0;
  minP := pos - FMaxRowSpan + 1;    if minP < 0 then minP := 0;
  for c := ACol downto minC do
    for basePos := pos downto minP do
    begin
      r := DisplayToData(basePos);
      if r < 0 then Continue;
      if not CellSpan(c, r, cs, rs) then Continue;
      if (ACol < c + cs) and (pos < basePos + rs) then
      begin
        ABaseCol := c;
        ABaseRow := r;
        Exit;
      end;
    end;
end;


{ ---- 查找 / 替换 ----------------------------------------------------------- }

function TyGridMatches(const ACell, AText: string;
  ACaseSensitive, AWholeCell: Boolean): Boolean;
var
  a, b: string;
begin
  if ACaseSensitive then begin a := ACell; b := AText; end
  else begin a := UpperCase(ACell); b := UpperCase(AText); end;
  if AWholeCell then Result := a = b
  else Result := (b <> '') and (Pos(b, a) > 0);
end;

function TTyCustomStringGrid.FindCell(const AText: string;
  ACaseSensitive, AWholeCell: Boolean; out ACol, ARow: Integer): Boolean;
begin
  Result := NextMatch(AText, ACaseSensitive, AWholeCell, False, ACol, ARow);
end;

{ The next cell after the cursor that holds AText, for FindCell/FindNext and a single replace.
  #169: hidden columns are passed over, as nobody sees what is in them; AEditable passes over
  the cells that cannot be changed too. }
function TTyCustomStringGrid.NextMatch(const AText: string; ACaseSensitive, AWholeCell,
  AEditable: Boolean; out ACol, ARow: Integer): Boolean;
var
  startPos, flat, total, n, pos, c, dataRow, i: Integer;
begin
  Result := False;
  ACol := -1;
  ARow := -1;
  if AText = '' then Exit;
  n := Header.Columns.Count;
  if (n = 0) or (DisplayRowCount = 0) then Exit;

  startPos := DataToDisplay(FRow);
  if startPos < 0 then startPos := 0;

  { 把 (显示行, 列) 压成一维序号,从当前光标的下一格起环绕一圈 ——
    这样连按"查找下一个"能不重不漏地走遍全表。
    列这一维也是**显示序**:按屏幕上站的次序往右找(#111)。 }
  total := DisplayRowCount * n;
  for i := 1 to total do
  begin
    flat := (startPos * n + ColumnPlace(FCol) + i) mod total;
    pos := flat div n;
    c := ColumnAtPlace(flat mod n);
    dataRow := DisplayToData(pos);
    if dataRow < 0 then Continue;                 { 分组行跳过 }
    if IsHiddenColumn(c) then Continue;
    if AEditable and not CanEditCell(c, dataRow) then Continue;
    if TyGridMatches(GetCellText(c, dataRow), AText, ACaseSensitive, AWholeCell) then
    begin
      ACol := c;
      ARow := dataRow;
      Exit(True);
    end;
  end;
end;

function TTyCustomStringGrid.FindNext(const AText: string;
  ACaseSensitive, AWholeCell: Boolean): Boolean;
var
  c, r: Integer;
begin
  Result := FindCell(AText, ACaseSensitive, AWholeCell, c, r);
  if Result then
  begin
    MoveCursor(c, r);
    AnchorSelection;
    ScrollIntoView(c, r);
  end;
end;

function TTyCustomStringGrid.ReplaceCells(const AFind, AReplace: string;
  ACaseSensitive, AWholeCell, AAll: Boolean): Integer;
var
  pos, p, c, dataRow: Integer;
  cur: string;
  flags: TReplaceFlags;
begin
  Result := 0;
  if AFind = '' then Exit;
  if FReadOnly then Exit;     { #169 }
  EndEdit(True);
  flags := [rfReplaceAll];
  if not ACaseSensitive then Include(flags, rfIgnoreCase);

  { #169: one replace is the next match, the one FindNext goes to -- it was the first match from
    row 0, the same one each time -- and the cursor goes there, so the next replace goes on. }
  if not AAll then
  begin
    if not NextMatch(AFind, ACaseSensitive, AWholeCell, True, c, dataRow) then Exit;
    cur := GetCellText(c, dataRow);
    if AWholeCell then SetEditText(c, dataRow, AReplace)
    else SetEditText(c, dataRow, StringReplace(cur, AFind, AReplace, flags));
    Result := 1;
    MoveCursor(c, dataRow);
    AnchorSelection;
    ScrollIntoView(c, dataRow);
    Exit;
  end;

  { 全部替换 = **一条**撤销记录。逐格记的话,替换 30 处要按 30 次 Ctrl+Z,
    而且每一条都会清一次重做链;记录数还会把 UndoLimit(默认 100)撑爆,
    把用户之前的操作从栈底挤掉。
    单个替换(AAll = False)一格就结束,包不包都是一条 —— 一起包了更省事。 }
  BeginUpdate;
  try
    for pos := 0 to DisplayRowCount - 1 do
    begin
      dataRow := DisplayToData(pos);
      if dataRow < 0 then Continue;
      for p := 0 to Header.Columns.Count - 1 do
      begin
        c := ColumnAtPlace(p);             { 与 FindCell 同序:屏幕上从左往右(#111) }
        if IsHiddenColumn(c) then Continue;    { #169 }
        cur := GetCellText(c, dataRow);
        if not TyGridMatches(cur, AFind, ACaseSensitive, AWholeCell) then Continue;
        if not CanEditCell(c, dataRow) then Continue;    { 只读格不动;#168:也问 OnCanEditCell }
        if AWholeCell then SetEditText(c, dataRow, AReplace)
        else SetEditText(c, dataRow, StringReplace(cur, AFind, AReplace, flags));
        Inc(Result);
      end;
    end;
  finally
    EndUpdate;
  end;
end;


{ #356: a heading's line is its caption in the first column written -- with the subtotal of
  that column in brackets after it, where the heading row shows subtotals, as the grid puts a
  subtotal its caption covers (unless a GroupRowFormat that writes the subtotals has it
  already) -- and the other subtotals its row shows under their columns. A footer's line is
  its subtotals under their columns, a tree node's footer's (#358) too. }
function TTyCustomStringGrid.GroupLineCells(APos: Integer; const ACols: array of Integer;
  out ACells: TStringArray): Boolean;
var
  kind: TTyGridRowKind;
  g, i: Integer;
  shows: Boolean;
  base, sub: string;
  gen: Cardinal;
begin
  Result := False;
  SetLength(ACells, Length(ACols));
  if not FExportGroupRows then Exit;
  kind := RowKindAt(APos, g);
  if kind = grkData then Exit;
  Result := True;
  if kind = grkTreeFooter then
  begin
    { #358: a tree node's footer row (g is the node's row) -- its subtotals under their
      columns, as the grid shows them }
    for i := 0 to High(ACols) do ACells[i] := NodeSubtotalText(g, ACols[i]);
    Exit;
  end;
  gen := FGroupsGen;
  shows := (kind = grkGroupFooter) or GroupRowShowsSubtotals(g);
  for i := 0 to High(ACols) do
  begin
    if shows then ACells[i] := GroupFooterText(g, ACols[i]);
    if gen <> FGroupsGen then Exit;      { a host regrouped: the index is stale }
  end;
  if (kind <> grkGroup) or (Length(ACols) = 0) then Exit;
  base := GroupBaseCaption(g);
  sub := ACells[0];
  if (sub <> '') and (not FormatUsesArgument(FGroupRowFormat, 3) or (Pos(sub, base) = 0)) then
    base := base + ' (' + sub + ')';
  ACells[0] := base;
end;

function TTyCustomStringGrid.SaveToHTMLText: string;
var
  sb: TStringList;
  pos, cIdx, dataRow: Integer;
  line: string;
  lineCols: array of Integer;
  lineTexts: TStringArray;
begin
  SetLength(lineCols, Header.Columns.Count);
  for cIdx := 0 to High(lineCols) do lineCols[cIdx] := cIdx;
  sb := TStringList.Create;
  try
    sb.Add('<table border="1" cellspacing="0" cellpadding="4">');
    line := '<tr>';
    for cIdx := 0 to Header.Columns.Count - 1 do
      line := line + '<th>' + TyHtmlEscape(TTyColumn(Header.Columns.Items[cIdx]).Text) + '</th>';
    sb.Add(line + '</tr>');

    { 与 CSV 一致:走**显示序** —— 筛掉的行不出现、排序后的次序保留。 }
    for pos := 0 to DisplayRowCount - 1 do
    begin
      dataRow := DisplayToData(pos);
      if dataRow < 0 then
      begin
        { 分组行不导出 -- #356: unless ExportGroupRows asks for them }
        if GroupLineCells(pos, lineCols, lineTexts) then
        begin
          line := '<tr>';
          for cIdx := 0 to High(lineTexts) do
            line := line + '<td>' + TyHtmlEscape(lineTexts[cIdx]) + '</td>';
          sb.Add(line + '</tr>');
        end;
        Continue;
      end;
      line := '<tr>';
      for cIdx := 0 to Header.Columns.Count - 1 do
        line := line + '<td>' + TyHtmlEscape(GetCellText(cIdx, dataRow)) + '</td>';
      sb.Add(line + '</tr>');
    end;
    sb.Add('</table>');
    Result := sb.Text;
  finally
    sb.Free;
  end;
end;

procedure TTyCustomStringGrid.SaveToHTMLFile(const AFileName: string);
var
  sl: TStringList;
begin
  sl := TStringList.Create;
  try
    sl.Text := SaveToHTMLText;
    sl.SaveToFile(AFileName);
  finally
    sl.Free;
  end;
end;

{ ---- 剪贴板 / CSV ---------------------------------------------------------- }

function TTyCustomStringGrid.ClipboardRect: TRect;
begin
  Result := ActiveSelectionRect;
  case FSelectionMode of
    gsmRow:
      begin
        Result.Left := 0;
        Result.Right := Header.Columns.Count - 1;
      end;
    gsmColumn:
      begin
        Result.Top := 0;
        Result.Bottom := DisplayRowCount - 1;
      end;
  end;
end;

function TTyCustomStringGrid.SelectionAsText: string;
var
  sel: TRect;
  pos, p, dataRow, n: Integer;
  sb: TStringList;
  line: string;
  first: Boolean;
  lineCols: array of Integer;
  lineTexts: TStringArray;
begin
  { **用** ActiveSelectionRect,不自己再算一遍 Min/Max ——
    从前这里有第二份同样的算式,而"锚点被筛掉时返回 -1"那个坑只在那一份里修了:
    屏幕上高亮的是一行(绘制走 IsCellSelected → ActiveSelectionRect),
    剪贴板里却是从表顶一路到光标的所有行,还多一行空的。
    粘回去会覆盖用户从没选过的行。 }
  sel := ClipboardRect;               { 显示序空间,-1 已在那里处理过 }
  { #356: the columns copied, in their order on screen -- a group row's line has one text
    for each }
  SetLength(lineCols, 0);
  n := 0;
  for p := sel.Left to sel.Right do
  begin
    if IsHiddenColumn(ColumnAtPlace(p)) then Continue;
    SetLength(lineCols, n + 1);
    lineCols[n] := ColumnAtPlace(p);
    Inc(n);
  end;

  sb := TStringList.Create;
  try
    { 按**显示序**导出 —— 用户复制的是他看到的那块,不是底层行号区间。
      列也一样,按屏幕上站的次序(#111)。 }
    for pos := sel.Top to sel.Bottom do
    begin
      dataRow := DisplayToData(pos);
      if dataRow < 0 then
      begin
        { 分组行不是数据,别导成一行空格子 -- #356: unless ExportGroupRows asks for its line }
        if GroupLineCells(pos, lineCols, lineTexts) then sb.Add(string.Join(#9, lineTexts));
        Continue;
      end;
      line := '';
      first := True;
      for p := sel.Left to sel.Right do
      begin
        if IsHiddenColumn(ColumnAtPlace(p)) then Continue;   { #140: what the user sees }
        if not first then line := line + #9;
        first := False;
        line := line + GetCellText(ColumnAtPlace(p), dataRow);
      end;
      sb.Add(line);
    end;
    Result := sb.Text;
  finally
    sb.Free;
  end;
end;

procedure TTyCustomStringGrid.CopySelectionToClipboard;
var
  txt: string;
  allow: Boolean;
begin
  txt := SelectionAsText;
  allow := True;
  if Assigned(FOnClipboardCopy) then FOnClipboardCopy(Self, txt, allow);
  if not allow then Exit;
  Clipboard.AsText := txt;
end;

procedure TTyCustomStringGrid.PasteFromText(const AText: string);
var
  lines: TStringList;
  i, j, c, targetRow, startPos, startPlace, needRows, needCols, maxCols, nTargets, p,
    oldCount: Integer;
  parts: TStringArray;
  txt, cellTxt: string;
  allow: Boolean;
  targets: array of Integer;
begin
  { ReadOnly 拒绝**整个**粘贴 —— Ctrl+V 手势(PasteFromClipboard)与这个文本入口
    一视同仁:宿主把自己的"粘贴"菜单接到这里,接出来的必须还是只读表。
    与本库编辑控件同规(TTyEdit.PasteFromClipboard 开头就是 `if FReadOnly then
    Exit`,Edit.pas:1704),也与 LCL 网格一致(DoPasteFromClipboard 由
    EditingAllowed 把门,grids.pas:11768)。放在 OnClipboardPaste **之前**:
    不给宿主否决一个本就不会发生的操作的机会。程序化写入(Cells[..] :=、
    LoadFromCSVText)不受影响 —— ReadOnly 管用户,不管宿主。 }
  if FReadOnly then Exit;
  if AText = '' then Exit;
  EndEdit(True);

  txt := AText;
  allow := True;
  if Assigned(FOnClipboardPaste) then FOnClipboardPaste(Self, txt, allow);
  if not allow then Exit;

  lines := TStringList.Create;
  { **两层都要**:BeginUpdateOrder 压的是重排,BeginUpdate 开的才是撤销事务。
    只开前者的话,粘 4 格就压 4 条撤销记录 —— 用户得按 4 次 Ctrl+Z 才退得回去,
    而头文件里一直写着"一次批量操作算一条"。 }
  BeginUpdate;
  BeginUpdateOrder;
  try
    lines.Text := txt;
    { 末尾那个空行是 TStringList.Text 的产物,不是真的一行。 }
    while (lines.Count > 0) and (lines[lines.Count - 1] = '') do
      lines.Delete(lines.Count - 1);
    if lines.Count = 0 then Exit;

    startPos := DataToDisplay(FRow);
    { 光标那一行被筛掉/藏起来时它没有显示位置(-1)。不挡一下的话:
      第一行 `DisplayToData(-1)` = -1 被 Continue **静默丢掉**,其余每行往上错一位。
      退回显示位置 0 —— 与选区那处(SelectionAsText 的 startPos)同一个答案。 }
    if startPos < 0 then startPos := 0;

    { 粘贴按**显示序**落位:从光标所在的显示行往下铺,这样"看到哪就粘到哪",与复制端对称。
      #358 review: line by line onto the data rows shown from there on -- a group's heading or
      footer row, a tree's footer row, takes no line (it used to swallow one, and the rows after
      it got the lines meant for the rows above them). Worked out before anything is written:
      a write may move rows in the order. }
    SetLength(targets, lines.Count);
    nTargets := 0;
    p := startPos;
    while (nTargets < lines.Count) and (p < DisplayRowCount) do
    begin
      targetRow := DisplayToData(p);
      if targetRow >= 0 then
      begin
        targets[nTargets] := targetRow;
        Inc(nTargets);
      end;
      Inc(p);
    end;

    { **智能粘贴**:块比网格大就把网格撑大。
      从前这里是 `if targetRow < 0 then Break` —— 粘 100 行进 10 行的网格,
      **静默丢掉 90 行**。丢数据是最不该静默的一类失败。
      #358 review: as many rows as there are lines left over after the data rows shown, and
      those lines go on the new rows, in their order (a footer row counted as one that took a
      line). }
    if FAutoGrowOnPaste then
    begin
      needRows := lines.Count - nTargets;
      if needRows > 0 then
      begin
        oldCount := RowCount;
        RowCount := RowCount + needRows;
        for i := oldCount to RowCount - 1 do
        begin
          targets[nTargets] := i;
          Inc(nTargets);
        end;
      end;

      maxCols := 0;
      for i := 0 to lines.Count - 1 do
      begin
        j := Length(lines[i].Split(#9));
        if j > maxCols then maxCols := j;
      end;
      needCols := ColumnPlace(FCol) + maxCols - Header.Columns.Count;
      if needCols > 0 then InsertCols(Header.Columns.Count, needCols);
    end;

    { 列也按**屏幕次序**往右铺,与复制端对称(#111)。 }
    startPlace := ColumnPlace(FCol);
    for i := 0 to nTargets - 1 do
    begin
      targetRow := targets[i];
      parts := lines[i].Split(#9);
      for j := 0 to High(parts) do
      begin
        if startPlace + j >= Header.Columns.Count then Break;
        c := ColumnAtPlace(startPlace + j);
        if not CanEditCell(c, targetRow) then Continue;  { 只读列跳过;#168:也问 OnCanEditCell }

        cellTxt := parts[j];
        allow := True;
        if Assigned(FOnBeforePasteCell) then
          FOnBeforePasteCell(Self, c, targetRow, cellTxt, allow);
        if not allow then Continue;

        SetEditText(c, targetRow, cellTxt);
        if Assigned(FOnAfterPasteCell) then
          FOnAfterPasteCell(Self, c, targetRow);
      end;
    end;
  finally
    lines.Free;
    EndUpdateOrder;
    EndUpdate;
  end;
  Invalidate;
end;

procedure TTyCustomStringGrid.PasteFromClipboard;
begin
  if Clipboard.HasFormat(CF_TEXT) then PasteFromText(Clipboard.AsText);
end;

{ 一个 JSON 字符串字面量的转义。 }
function TyJsonQuote(const AValue: string): string;
var
  i: Integer;
  ch: Char;
begin
  Result := '"';
  for i := 1 to Length(AValue) do
  begin
    ch := AValue[i];
    case ch of
      '"':  Result := Result + '\"';
      '\': Result := Result + '\\';
      #8:   Result := Result + '\b';
      #9:   Result := Result + '\t';
      #10:  Result := Result + '\n';
      #12:  Result := Result + '\f';
      #13:  Result := Result + '\r';
    else
      { 其余控制字符走 \u 转义;可见字符(含 UTF-8 多字节)原样输出。 }
      if ch < #32 then Result := Result + Format('\u%.4x', [Ord(ch)])
      else Result := Result + ch;
    end;
  end;
  Result := Result + '"';
end;

function TTyCustomStringGrid.SaveToJSONText: string;
var
  sb: TStringList;
  pos, cIdx, dataRow: Integer;
  line, key: string;
begin
  sb := TStringList.Create;
  try
    for pos := 0 to DisplayRowCount - 1 do
    begin
      dataRow := DisplayToData(pos);
      if dataRow < 0 then Continue;      { 分组行不是数据 —— 与 CSV/HTML 同规矩 }
      line := '  {';
      for cIdx := 0 to Header.Columns.Count - 1 do
      begin
        if cIdx > 0 then line := line + ', ';
        { 键取列标题;空标题退回 colN,否则会导出一个没有键的对象。
          标题重复时也会重复 —— JSON 允许,而"猜哪个是用户要的"更糟。 }
        key := TTyColumn(Header.Columns.Items[cIdx]).Text;
        if Trim(key) = '' then key := 'col' + IntToStr(cIdx);
        line := line + TyJsonQuote(key) + ': ' +
                TyJsonQuote(GetCellText(cIdx, dataRow));
      end;
      line := line + '}';
      sb.Add(line);
    end;
    { a comma after every object but the last -- #358 review: not after every display position
      but the last, for a footer row last on screen (a tree's, a group's) left one before ']' }
    for pos := 0 to sb.Count - 2 do sb[pos] := sb[pos] + ',';

    if sb.Count = 0 then Exit('[]');
    Result := '[' + LineEnding + sb.Text + ']';
  finally
    sb.Free;
  end;
end;

function TTyCustomStringGrid.SaveToCSVText(ADelimiter: Char;
  AFromRow, ARowCount, AFromCol, AColCount: Integer;
  AWriteTitles, AVisibleColumnsOnly: Boolean): string;
var
  sb: TStringList;
  pos, cIdx, dataRow, lastPos, lastCol, n: Integer;
  line: string;
  firstCol: Boolean;
  lineCols: array of Integer;
  lineTexts: TStringArray;

  { 这一列要不要导。AVisibleColumnsOnly 关着时一律导(既有行为)。 }
  function Wanted(AIdx: Integer): Boolean;
  begin
    Result := (not AVisibleColumnsOnly)
              or ColumnShown(AIdx);    { #344: a column the grid hides is not exported }
  end;

begin
  { 范围钳制。-1 = 全表 —— 缺省调用与从前逐字节一致。 }
  if AFromCol < 0 then AFromCol := 0;
  if AFromCol > Header.Columns.Count - 1 then AFromCol := Header.Columns.Count - 1;
  if AColCount < 0 then lastCol := Header.Columns.Count - 1
  else lastCol := AFromCol + AColCount - 1;
  if lastCol > Header.Columns.Count - 1 then lastCol := Header.Columns.Count - 1;

  if AFromRow < 0 then AFromRow := 0;
  if ARowCount < 0 then lastPos := DisplayRowCount - 1
  else lastPos := AFromRow + ARowCount - 1;
  if lastPos > DisplayRowCount - 1 then lastPos := DisplayRowCount - 1;

  { #356: the columns written -- a group row's line has one text for each }
  SetLength(lineCols, 0);
  n := 0;
  for cIdx := AFromCol to lastCol do
  begin
    if not Wanted(cIdx) then Continue;
    SetLength(lineCols, n + 1);
    lineCols[n] := cIdx;
    Inc(n);
  end;

  sb := TStringList.Create;
  try
    { 表头一行(列标题),然后按显示序导出可见行。
      AWriteTitles=False 时**整行不写**(而不是写一行空的):headerless CSV 的
      第 0 行就该是第一条记录,占位空行会在下游变成一条全空的假记录。 }
    if AWriteTitles then
    begin
      line := '';
      firstCol := True;
      for cIdx := AFromCol to lastCol do
      begin
        if not Wanted(cIdx) then Continue;
        if not firstCol then line := line + ADelimiter;
        firstCol := False;
        line := line + TyCsvQuote(Header.Columns.Items[cIdx].Text, ADelimiter);
      end;
      sb.Add(line);
    end;

    for pos := AFromRow to lastPos do
    begin
      dataRow := DisplayToData(pos);
      { 分组行不导出 —— 与 HTML 导出同一条规矩。不跳的话每个组标题都变成
        一条全空的记录(`,,,`),导回来或用 Excel 打开就是凭空多出的空行。
        #356: ExportGroupRows asks for them -- a heading's caption, the subtotals. }
      if dataRow < 0 then
      begin
        if GroupLineCells(pos, lineCols, lineTexts) then
        begin
          line := '';
          for cIdx := 0 to High(lineTexts) do
          begin
            if cIdx > 0 then line := line + ADelimiter;
            line := line + TyCsvQuote(lineTexts[cIdx], ADelimiter);
          end;
          sb.Add(line);
        end;
        Continue;
      end;
      line := '';
      firstCol := True;
      for cIdx := AFromCol to lastCol do
      begin
        if not Wanted(cIdx) then Continue;
        { 分隔符跟着"写过第一列没有"走,而不是跟着 cIdx = AFromCol 走 ——
          跳过隐藏列之后,那个判据会在第一个导出的列前面多写一个分隔符,
          于是整行右移一格、与表头对不上。 }
        if not firstCol then line := line + ADelimiter;
        firstCol := False;
        line := line + TyCsvQuote(GetCellText(cIdx, dataRow), ADelimiter);
      end;
      sb.Add(line);
    end;
    Result := sb.Text;
  finally
    sb.Free;
  end;
end;




procedure TTyCustomStringGrid.LoadFromCSVText(const AText: string; ADelimiter: Char;
  AAppend: Boolean; AMaxRows, AIgnoreRows: Integer; AUseTitles: Boolean;
  ASkipEmptyLines: Boolean);
var
  csvRows: TTyCsvRows;   { 别叫 rows —— 与 Rows[] 属性撞名 }
  i, j, dataRow, first, titleRows, taken, base, keep: Integer;

  { 这一条是不是"空行":没有字段,或者所有字段都是空串。
    `a,,b` 不是空行 —— 那是三个字段,中间那个恰好为空。 }
  function RowIsBlank(const ARow: TStringArray): Boolean;
  var
    k: Integer;
  begin
    for k := 0 to High(ARow) do
      if ARow[k] <> '' then Exit(False);
    Result := True;
  end;

  procedure DropReadOnlyCells;
  var
    keys: TStringList;
    k: Integer;
    a: TTyGridCellAttr;
  begin
    keys := TStringList.Create;
    try
      FAttrs.SnapshotKeys(keys);
      for k := 0 to keys.Count - 1 do
      begin
        a := FAttrs.Find(keys[k]);
        if (a = nil) or not a.ReadOnly then Continue;
        a := FAttrs.Mutate(keys[k]);
        a.ReadOnly := False;
        FAttrs.DropIfDefault(keys[k]);
      end;
    finally
      keys.Free;
    end;
  end;

begin
  EndEdit(False);
  { 字符级解析:引号内的换行不断行(见 TyCsvParse 的说明)。 }
  csvRows := TyCsvParse(AText, ADelimiter);

  { 空行剔除**在数到表头/AIgnoreRows 之前**做,否则"跳过前 2 条说明行"会把
    分隔用的空行数进去,而用户数的是看得见的那几条。
    对标 LCL LoadFromCSVStream 的 SkipEmptyLines(grids.pas:1811,默认 True)——
    这里默认 False,因为无条件保留空行是本库既有的行为,而空行在某些表里
    (定长块之间的分隔)是有意义的记录。 }
  if ASkipEmptyLines then
  begin
    keep := 0;
    for i := 0 to High(csvRows) do
      if not RowIsBlank(csvRows[i]) then
      begin
        csvRows[keep] := csvRows[i];
        Inc(keep);
      end;
    SetLength(csvRows, keep);
  end;

  if Length(csvRows) = 0 then Exit;

  { 第一行当表头:按它建列(列数不足就补)。
    追加模式下不动列标题 —— 追加的是数据,不是重新定义这张表。

    列的**补建**照做,AUseTitles 与否都一样:没有表头行时 csvRows[0] 是数据,但它
    有几个字段仍然就是这张表有几列 —— 不补的话第一条记录会被截掉右半边。 }
  while Header.Columns.Count < Length(csvRows[0]) do
    Header.Columns.Add;
  if AUseTitles and (not AAppend) then
    for j := 0 to High(csvRows[0]) do
      TTyColumn(Header.Columns.Items[j]).Text := csvRows[0][j];

  { 数据从第 1 行起(第 0 行是表头),再跳过 AIgnoreRows 条说明行。
    没有表头行时从第 0 行起 —— 不减这一行就会把第一条**记录**当标题吃掉。 }
  if AUseTitles then titleRows := 1 else titleRows := 0;
  first := titleRows + AIgnoreRows;
  if first < titleRows then first := titleRows;
  taken := Length(csvRows) - first;
  if taken < 0 then taken := 0;
  if (AMaxRows >= 0) and (taken > AMaxRows) then taken := AMaxRows;

  { 清空 + 改行数 + 逐格重填 = **一条**撤销记录。
    不包事务的话撤销一次只退回半张表 —— 那比"撤不回来"更难排查。
    (排序与筛选的重置不进撤销栈:那是"我此刻想怎么看",不是数据。) }
  BeginUpdate;
  try
    if AAppend then
      base := RowCount                   { 接在现有数据后面 }
    else
    begin
      ClearCells;
      { #169:换掉内容就是换掉这张表 —— 旧的合并、只读格、隐藏行、行高与多出来的列
        都是长在旧数据上的,从前全留着,落到新数据头上。 }
      ClearMerges;
      DropReadOnlyCells;
      RowCount := 0;
      while Header.Columns.Count > Length(csvRows[0]) do
        DeleteColumn(Header.Columns.Count - 1);
      ClearFilters;
      SortByColumn(-1, sdAscending);     { 导入后回到原始顺序 }
      base := 0;
    end;
    RowCount := base + taken;

    for i := 0 to taken - 1 do
    begin
      dataRow := base + i;
      for j := 0 to High(csvRows[first + i]) do
      begin
        if j >= Header.Columns.Count then Break;
        Cells[j, dataRow] := csvRows[first + i][j];
      end;
    end;
  finally
    EndUpdate;
  end;

  { 刚装载进来的表不算"改过"。装载途中每写一格都会把 FModified 置位,
    所以复位必须在最后 —— 与 LCL 在 LoadContent 末尾清 FModified 同一处。 }
  FModified := False;

  InvalidateOrder;
  UpdateScrollBars;
  Invalidate;
end;

{ --- 流封装 ---
  两条一模一样的 UTF-8 无 BOM 读写,收口在这里,免得四个入口各写一遍。 }
procedure TyGridWriteUtf8(AStream: TStream; const AText: string);
var
  txt: UTF8String;
begin
  txt := UTF8String(AText);
  if Length(txt) > 0 then
    AStream.WriteBuffer(txt[1], Length(txt));
end;

function TyGridReadUtf8(AStream: TStream): string;
var
  txt: UTF8String;
  n: Int64;
begin
  n := AStream.Size - AStream.Position;
  if n <= 0 then Exit('');
  SetLength(txt, n);
  AStream.ReadBuffer(txt[1], n);
  Result := string(txt);
end;

procedure TTyCustomStringGrid.SaveToCSVStream(AStream: TStream; ADelimiter: Char;
  AWriteTitles, AVisibleColumnsOnly: Boolean);
begin
  if AStream = nil then Exit;
  TyGridWriteUtf8(AStream, SaveToCSVText(ADelimiter, -1, -1, -1, -1,
    AWriteTitles, AVisibleColumnsOnly));
end;

procedure TTyCustomStringGrid.LoadFromCSVStream(AStream: TStream; ADelimiter: Char;
  AUseTitles, ASkipEmptyLines: Boolean);
var
  txt: string;
begin
  if AStream = nil then Exit;
  txt := TyGridReadUtf8(AStream);
  if txt = '' then
  begin
    { 空流 = 空表。别把它当成"什么都不做" —— 那样调用方分不清
      "读了一张空表"和"根本没读"。 }
    ClearCells;
    RowCount := 0;
    Exit;
  end;
  { 位置参数一路数到底:LoadFromCSVText(文本, 分隔符, 追加, 上限, 跳过, 用表头)。
    AUseTitles 是**第六个**参数,别让它落到 AAppend/AMaxRows 上去。 }
  LoadFromCSVText(txt, ADelimiter, False, -1, 0, AUseTitles, ASkipEmptyLines);
end;

{ 全状态流的内容段:按**数据行序**导出,而 CSV 导出走的是显示序。

  这不是风格之争,是正确性:显示序里没有被筛掉的行(存下来就少数据),
  排过序的表读回来行号还会整体换一位,于是同一份文件里存着的光标、选区、
  冻结行数会全部指到别的行上去。全状态存的是"这张表",不是"这一屏"。 }
function TTyCustomStringGrid.StateContentText: string;
var
  sb: TStringList;
  r, c: Integer;
  line: string;
begin
  sb := TStringList.Create;
  try
    line := '';
    for c := 0 to Header.Columns.Count - 1 do
    begin
      if c > 0 then line := line + TyGridStateDelim;
      line := line + TyCsvQuote(TTyColumn(Header.Columns.Items[c]).Text, TyGridStateDelim);
    end;
    sb.Add(line);

    for r := 0 to RowCount - 1 do
    begin
      line := '';
      for c := 0 to Header.Columns.Count - 1 do
      begin
        if c > 0 then line := line + TyGridStateDelim;
        line := line + TyCsvQuote(GetCellText(c, r), TyGridStateDelim);
      end;
      sb.Add(line);
    end;
    Result := sb.Text;
  finally
    sb.Free;
  end;
end;

procedure TTyCustomStringGrid.SaveToStream(AStream: TStream);
var
  sb: TStringList;
begin
  if AStream = nil then Exit;
  sb := TStringList.Create;
  try
    sb.Add(TyGridStateTag);
    sb.Add('layout=' + SaveLayoutToString);
    sb.Add(Format('rows=%d', [RowCount]));
    { 位置存的是**锚点 + 光标**,而不是 Selection 给的那个规范化矩形。
      选区在本控件里就是"锚点到光标"这一对,矩形是它的投影 —— 光标可能落在
      矩形的任意一角。只存矩形的话读回来光标必定落在右下角,于是
      「从下往上选」的表 Shift+↑ 会往反方向走。两个坐标存两次,不多。
      (离散多选的 FSelRects 不存 —— 与逐格颜色同一条理由:见声明处。) }
    sb.Add(Format('anchor=%d,%d', [FSelAnchorCol, FSelAnchorRow]));
    sb.Add(Format('cursor=%d,%d', [FCol, FRow]));
    sb.Add(Format('scroll=%d,%d', [ScrollX, ScrollY]));
    { 内容**最后**写,而且用一行光杆标记开头:字段里可以合法地含换行
      (引号内的),所以内容必须是"从这行之后一直到流尾",不能再指望按行切。 }
    sb.Add(TyGridStateContentMark);
    TyGridWriteUtf8(AStream, sb.Text + StateContentText);
  finally
    sb.Free;
  end;
end;

procedure TTyCustomStringGrid.LoadFromStream(AStream: TStream);
var
  lines, one: TStringList;
  i, mark, savedRows, anchorCol, anchorRow, savedCol, savedRow, sx, sy: Integer;
  layout, content: string;

  function Field(const AName: string): string;
  var
    j: Integer;
  begin
    Result := '';
    for j := 1 to mark - 1 do
      if Copy(lines[j], 1, Length(AName) + 1) = AName + '=' then
        Exit(Copy(lines[j], Length(AName) + 2, MaxInt));
  end;

  function IntField(const AName: string; ADefault: Integer): Integer;
  begin
    if not TryStrToInt(Trim(Field(AName)), Result) then Result := ADefault;
  end;

  { `a,b,c,d` 里的第 AIndex 个整数。缺项/坏项一律退回 ADefault。 }
  function IntAt(const ACsv: string; AIndex, ADefault: Integer): Integer;
  begin
    one.DelimitedText := ACsv;
    if (AIndex < 0) or (AIndex >= one.Count) then Exit(ADefault);
    if not TryStrToInt(Trim(one[AIndex]), Result) then Result := ADefault;
  end;

begin
  if AStream = nil then Exit;
  lines := TStringList.Create;
  one := TStringList.Create;
  try
    one.Delimiter := ',';
    one.StrictDelimiter := True;
    lines.Text := TyGridReadUtf8(AStream);

    { 认不出格式就**抛**,不猜。回退去读 CSV 的话就又回到了
      "同一个调用两种格式,而且分不出拿到的是哪一种"。
      喂 CSV 的调用方要的是 LoadFromCSVStream,消息里直接说。 }
    mark := -1;
    if (lines.Count > 0) and (lines[0] = TyGridStateTag) then
      for i := 1 to lines.Count - 1 do
        if lines[i] = TyGridStateContentMark then
        begin
          mark := i;
          Break;
        end;
    if mark < 0 then
      raise EReadError.Create('TTyStringGrid.LoadFromStream: not a ' + TyGridStateTag
        + ' stream. Plain CSV goes through LoadFromCSVStream.');

    layout := Field('layout');
    savedRows := IntField('rows', -1);
    anchorCol := IntAt(Field('anchor'), 0, 0);
    anchorRow := IntAt(Field('anchor'), 1, 0);
    savedCol := IntAt(Field('cursor'), 0, 0);
    savedRow := IntAt(Field('cursor'), 1, 0);
    sx := IntAt(Field('scroll'), 0, 0);
    sy := IntAt(Field('scroll'), 1, 0);

    content := '';
    for i := mark + 1 to lines.Count - 1 do
      content := content + lines[i] + LineEnding;

    { 顺序是有讲究的:先读内容(它按标题行把列建出来并填满数据),
      版式才有列可落 —— LoadLayoutFromString 要求列数完全对得上,
      先落版式的话它会因为列还没建出来而整串作废。 }
    LoadFromCSVText(content, TyGridStateDelim, False, -1, 0, True);
    { 存的行数说了算:全空的尾行在 CSV 里长得跟"没有这一行"一样。 }
    if (savedRows >= 0) and (savedRows <> RowCount) then RowCount := savedRows;
    if layout <> '' then LoadLayoutFromString(layout);

    { 锚点与光标一次落位。**用 SelectRange 而不是 MoveCursor**:MoveCursor 会
      重锚(选区塌成一格)并且顺手 ScrollIntoView —— 把刚要还原的滚动位置冲掉。 }
    SelectRange(anchorCol, anchorRow, savedCol, savedRow);
    { 滚动**最后**还原,前面几步都可能动它。 }
    ScrollX := sx;
    ScrollY := sy;
    { 刚读进来的表不算改过 —— 见 Modified 与 LoadFromCSVText 里的同一句。 }
    FModified := False;
  finally
    one.Free;
    lines.Free;
  end;
end;

procedure TTyCustomStringGrid.SaveToCSVFile(const AFileName: string; ADelimiter: Char;
  AWriteTitles, AVisibleColumnsOnly: Boolean);
var
  sl: TStringList;
begin
  sl := TStringList.Create;
  try
    sl.Text := SaveToCSVText(ADelimiter, -1, -1, -1, -1,
      AWriteTitles, AVisibleColumnsOnly);
    sl.SaveToFile(AFileName);
  finally
    sl.Free;
  end;
end;

procedure TTyCustomStringGrid.LoadFromCSVFile(const AFileName: string; ADelimiter: Char;
  AUseTitles, ASkipEmptyLines: Boolean);
var
  sl: TStringList;
begin
  sl := TStringList.Create;
  try
    sl.LoadFromFile(AFileName);
    LoadFromCSVText(sl.Text, ADelimiter, False, -1, 0, AUseTitles, ASkipEmptyLines);
  finally
    sl.Free;
  end;
end;

procedure TTyCustomStringGrid.SaveToFile(const AFileName: string);
var
  fs: TFileStream;
begin
  fs := TFileStream.Create(AFileName, fmCreate);
  try
    SaveToStream(fs);
  finally
    fs.Free;
  end;
end;

procedure TTyCustomStringGrid.LoadFromFile(const AFileName: string);
var
  fs: TFileStream;
begin
  fs := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
  try
    LoadFromStream(fs);
  finally
    fs.Free;
  end;
end;

{ 现在能不能安全地物理排序。 }
function TTyCustomStringGrid.CanSortPhysically: Boolean;
begin
  Result := (FSortMode = gsmData)
            { 有筛选就不行:被筛掉的行也在数据里,一起搬会把它们搬乱。 }
            and (FColFilters.Count = 0) and (FValFilters.Count = 0)
            and (FHiddenRows.Count = 0)
            and (Length(FGroupCols) = 0)
            { 数据由回调提供时控件根本不持有它,没什么可搬的。 }
            { 数据由回调提供时控件根本不持有它,物理搬只会搬存储的那一半、
              让两边错位。**这一条目前测不出来**:排序的比较读的是存储而不是
              GetCellText,所以虚拟表根本排不出非恒等的序(见计划文件里记的那条
              缺口)。留着是因为它在"排序开始认回调"的那一天会立刻变成必需的 ——
              删掉等于给那次改动埋一颗雷。 }
            and (not Assigned(OnGetCellText));
end;

{ 按当前显示序把**数据**重排一遍,让数据行顺序与显示顺序一致。

  搬的是文字、逐格属性(底色/合并跨度/只读…)与显式行高 —— 凡是按行下标记账的
  都得跟着走,否则排完序底色会留在原地(这个坑在增删行那边踩过一次)。
  先整体快照再写回:边遍历边改会自己覆盖自己。
  写回走 Cells[] / 属性存储,所以整次排序**自动进撤销栈**;外面包了事务,
  因此是**一条**记录 —— 一次 Ctrl+Z 就退回排序前。 }
procedure TTyCustomStringGrid.ApplyOrderToData;
type
  TCellSnap = record C, R: Integer; V: string; end;
var
  keys: TStringList;
  snap: array of TCellSnap;
  { 格属性按值快照。**不能存 TTyGridCellAttr 引用** —— 那是 FAttrs 持有的对象,
    先删后写会指向已释放的内存。 }
  attrSnap: array of record C, R: Integer; A: TTyGridCellAttr; end;
  attrKeys: TStringList;
  i, sep, c, r: Integer;
  k: string;
begin
  EnsureOrder;
  { #268: the rows a collapsed tree node hides are not in the display order, yet they move
    with the others -- take the order they would have if every node were open. #358: and
    without the footer rows, which are no rows to move anything to. }
  if (TreeColumn >= 0) and ((FTreeCollapsedCount > 0) or FTreeFooters) then
  begin
    FTreeOrderIgnoresCollapse := True;
    try
      RebuildOrder;
    finally
      FTreeOrderIgnoresCollapse := False;
    end;
  end;
  if Length(FRank) <> RowCount then Exit;
  { a row the order leaves out would be written nowhere: move nothing rather than lose it }
  for i := 0 to High(FRank) do
    if FRank[i] < 0 then
    begin
      InvalidateOrder;
      Exit;
    end;

  { --- 快照 --- }
  keys := TStringList.Create;
  try
    SnapshotCellKeys(keys);
    SetLength(snap, keys.Count);
    for i := 0 to keys.Count - 1 do
    begin
      k := keys[i];
      sep := Pos(':', k);
      c := StrToIntDef(Copy(k, 1, sep - 1), -1);
      r := StrToIntDef(Copy(k, sep + 1, MaxInt), -1);
      snap[i].C := c;
      snap[i].R := r;
      snap[i].V := GetCells(c, r);
    end;
  finally
    keys.Free;
  end;

  { 属性快照:先把每条按值拷出来(FAttrs.Find 给的是它自己持有的对象)。 }
  attrKeys := TStringList.Create;
  try
    FAttrs.SnapshotKeys(attrKeys);
    SetLength(attrSnap, attrKeys.Count);
    for i := 0 to attrKeys.Count - 1 do
    begin
      k := attrKeys[i];
      sep := Pos(':', k);
      attrSnap[i].C := StrToIntDef(Copy(k, 1, sep - 1), -1);
      attrSnap[i].R := StrToIntDef(Copy(k, sep + 1, MaxInt), -1);
      attrSnap[i].A := TTyGridCellAttr.Create;
      attrSnap[i].A.Assign(FAttrs.Find(k));
    end;
  finally
    attrKeys.Free;
  end;

  { --- 写回 --- }
  BeginUpdate;
  try
    for i := 0 to High(snap) do
      Cells[snap[i].C, snap[i].R] := '';
    for i := 0 to High(snap) do
      if (snap[i].R >= 0) and (snap[i].R < RowCount) then
        Cells[snap[i].C, FRank[snap[i].R]] := snap[i].V;

    { 行高、隐藏标记等按行记账的旁挂状态 —— FRank 本身就是"旧行 → 新行"的映射。 }
    PermuteRowState(FRank);

    { 格属性:先全清再按新位置写回。分两遍 —— 边删边写会覆盖还没搬走的条目
      (与 ShiftCells 那边同一条道理)。 }
    for i := 0 to High(attrSnap) do
      if (attrSnap[i].R >= 0) and (attrSnap[i].R < RowCount) then
        FAttrs.Remove(CellKey(attrSnap[i].C, attrSnap[i].R));
    for i := 0 to High(attrSnap) do
      if (attrSnap[i].R >= 0) and (attrSnap[i].R < RowCount) then
        FAttrs.Ensure(CellKey(attrSnap[i].C, FRank[attrSnap[i].R]))
          .Assign(attrSnap[i].A);
  finally
    for i := 0 to High(attrSnap) do attrSnap[i].A.Free;
    EndUpdate;
  end;

  InvalidateOrder;    { 数据已经有序,重建出来就是恒等 }
end;

procedure TTyCustomStringGrid.SortByColumn(ACol: Integer; ADirection: TTySortDirection);
var
  i, j, cmp, tmp: Integer;
  canSort: Boolean;
begin
  EndEdit(True);        { 行要重排了 —— 先把编辑提交掉 }

  { 宿主可以拦下某一列的排序(比如它要走服务端排序)。 }
  if not AskCanSort(ACol) then Exit;

  if (ACol < 0) or (ACol >= Header.Columns.Count) or (RowCount <= 0) then
  begin
    FSortCol := -1;
    SetLength(FSortKeys, 0);
    { 表头也要跟着清 —— 排序小三角看的是 Header.SortColumn。 }
    ShowSortInHeader(NoColumn, sdAscending);
    InvalidateOrder;
    UpdateScrollBars;
    Invalidate;
    Exit;
  end;

  { 真的排一次序,指示器就该回来 —— HideSortArrow 说的是"这一次别画",
    不是"从此不画"(LCL 里 Sort 重新写 FSortColumn,效果一样)。 }
  FSortArrowHidden := False;
  { 单列排序 = 把键序列重置成只有这一条。想追加次级列请用 AddSortColumn。 }
  SetLength(FSortKeys, 1);
  FSortKeys[0].Col := ACol;
  FSortKeys[0].Dir := ADirection;
  FSortCol := ACol;
  FSortDir := ADirection;
  { **同步给表头**。此前只写了 FSortCol,而 hoShowSortGlyphs 那个小三角看的是
    Header.SortColumn —— 于是三角永远停在 NoColumn、一次都没画出来过。
    又一个"属性存在却没人写"的洞。 }
  ShowSortInHeader(ACol, ADirection);
  InvalidateOrder;
  EnsureOrder;      { 重建里已按 FSortCol 排过 }

  { gsmData:把数据按刚排出来的显示序**真的搬一遍**(Excel 的做法)。
    搬完之后重建出来的显示序必然是恒等,于是"排过序就不让合并/不让拖行"
    那几条限制自动解除 —— 不需要去每一处逐个放行。 }
  if CanSortPhysically then
  begin
    ApplyOrderToData;
    EnsureOrder;
  end;
  if False then
  begin
  { **稳定归并排序** O(n log n)。早先用插入排序 O(n^2),1000 行要几千万次比较,
    再叠上当时线性的单元格查找就彻底卡死 —— 真实规模的测试把这条压出来了。
    稳定 = 等值行保持原有相对次序,用户连点列头来回切方向时不会乱跳。 }
  MergeSortOrder(ACol, ADirection);
  end;

  { 光标按**数据行**记账,所以它仍然盯着排序前那条数据 —— 但**视口原地不动**。
    用户看着第一屏点排序,期望看到"现在排最前的那些行",而不是被拖去追旧的第一条。
    (跟随只在光标**主动移动**时才该发生,见 MoveCursor。) }
  UpdateScrollBars;      { 行的显示位置全变了,滑块范围/位置要重算 }
  Invalidate;
end;

function TTyCustomStringGrid.EffectiveSortKeys: TTyGridSortKeys;
var
  i, n: Integer;
begin
  { 分组列必须排在**最前面** —— 同组的行不相邻就切不出段来。
    但它只是"临时插在前面",绝不写回 FSortKeys:从前 BuildGroups 直接
    `FSortCol := FGroupCol`,一分组就把用户选的排序列**永久**抹掉了。 }
  SetLength(Result, 0);
  { #278: with OnGetGroupKey the groups are ordered by their keys afterwards
    (OrderByGroupKeys, a stable sort), so here only the user's keys -- the grouped columns
    among them, which then order the rows inside a group by their real value. #354: so with
    an interval on some level. }
  if (Length(FGroupCols) > 0) and GroupKeysAsked then
  begin
    for i := 0 to High(FSortKeys) do
    begin
      if FSortKeys[i].Col < 0 then Continue;
      n := Length(Result);
      SetLength(Result, n + 1);
      Result[n] := FSortKeys[i];
    end;
    Exit;
  end;
  { **每一个**分组列都要按序排在最前面,不能只排最外层。
    BuildGroups 完全靠相邻性切段(见它自己的注释),只排第一列的话第二级的键
    不连续 —— 同一个子组标题会在列表里反复出现,还各带一份错的计数与小计。
    (上一版只 prepend 了 FGroupCols[0];测试数据恰好本来就聚簇,于是全绿。) }
  SetLength(Result, Length(FGroupCols));
  for i := 0 to High(FGroupCols) do
  begin
    Result[i].Col := FGroupCols[i];
    { #343: each level in its own direction; the header sort orders only inside a group }
    Result[i].Dir := GroupLevelDirection(i);
  end;
  for i := 0 to High(FSortKeys) do
  begin
    if FSortKeys[i].Col < 0 then Continue;
    if IsGroupColumn(FSortKeys[i].Col) then Continue;
    n := Length(Result);
    SetLength(Result, n + 1);
    Result[n] := FSortKeys[i];
  end;
end;

function TTyCustomStringGrid.AskCanSort(ACol: Integer): Boolean;
begin
  { 宿主可以拦下某一列的排序(比如它要走服务端排序)。 }
  Result := True;
  if (ACol >= 0) and Assigned(FOnCanSort) then FOnCanSort(Self, ACol, Result);
end;

procedure TTyCustomStringGrid.AddSortColumn(ACol: Integer; ADirection: TTySortDirection);
var
  i, n: Integer;
begin
  if (ACol < 0) or (ACol >= Header.Columns.Count) then Exit;
  if not AskCanSort(ACol) then Exit;   { #168:Shift+点列头追加的排序列也要问 }
  FSortArrowHidden := False;   { 见 SortByColumn }
  for i := 0 to High(FSortKeys) do
    if FSortKeys[i].Col = ACol then
    begin
      { 已经是排序键了 —— 再点一次就翻方向,而不是加一条重复的键。 }
      FSortKeys[i].Dir := ADirection;
      if i = 0 then
      begin
        FSortCol := ACol;
        FSortDir := ADirection;
        { 表头也要同步。从前这一支没写,于是翻方向时小三角的朝向不跟着变
          (三角画的是 Header.SortDirection);HideSortArrow 之后再走到这一支
          还会让三角回不来。 }
        ShowSortInHeader(ACol, ADirection);
      end;
      InvalidateOrder;
      UpdateScrollBars;
      Invalidate;
      Exit;
    end;
  n := Length(FSortKeys);
  SetLength(FSortKeys, n + 1);
  FSortKeys[n].Col := ACol;
  FSortKeys[n].Dir := ADirection;
  if n = 0 then
  begin
    FSortCol := ACol;
    FSortDir := ADirection;
    ShowSortInHeader(ACol, ADirection);
  end;
  InvalidateOrder;
  UpdateScrollBars;
  Invalidate;
end;

procedure TTyCustomStringGrid.ClearSortColumns;
begin
  SetLength(FSortKeys, 0);
  FSortCol := -1;
  FSortArrowHidden := False;   { 没有排序键了,"熄掉指示器"这个状态也就无从谈起 }
  ShowSortInHeader(NoColumn, sdAscending);
  InvalidateOrder;
  UpdateScrollBars;
  Invalidate;
end;

procedure TTyCustomStringGrid.HideSortArrow;
begin
  { 排序键**刻意不动**:显示序是由它们算出来的,清掉就等于把行顺序也退回去了,
    而这个方法的全部意义正是"顺序留着、只是别画那个三角"。
    (LCL 的排序是物理的,顺序留在数据里,所以它只需要清 FSortColumn。) }
  FSortArrowHidden := True;
  ShowSortInHeader(NoColumn, sdAscending);
  Invalidate;
end;

function TTyCustomStringGrid.GetModified: Boolean;
begin
  Result := FModified;
end;

procedure TTyCustomStringGrid.SetModified(AValue: Boolean);
begin
  FModified := AValue;
end;

function TTyCustomStringGrid.InplaceEditor: TWinControl;
var
  c: TControl;
begin
  { 与 EditorControl 同一个答案,只是收窄成 TWinControl(LCL 那边的类型)。
    两处不许各算一遍 —— 那正是"两个属性对不上"的做法。 }
  Result := nil;
  c := EditorControl;
  if c is TWinControl then Result := TWinControl(c);
end;

function TTyCustomStringGrid.GetEditorMode: Boolean;
begin
  Result := FEditing;
end;

procedure TTyCustomStringGrid.SetEditorMode(AValue: Boolean);
begin
  if AValue = FEditing then Exit;
  if AValue then BeginEdit
  else EndEdit(True);      { LCL 的 EditorMode := False 是提交,不是丢弃 }
end;

{ ---- #462 goAlwaysShowEditor -------------------------------------------------------- }

function TTyCustomStringGrid.EditorAlwaysShown: Boolean;
begin
  Result := (goAlwaysShowEditor in Options) and not FReadOnly and IsEnabled
    and not (csDesigning in ComponentState)
    and (Header.Columns.Count > 0) and (RowCount > 0);
end;

procedure TTyCustomStringGrid.ShowAlwaysShownEditor(AFollowing: Boolean);
begin
  { A press opens it on its release (MouseUp), not under the drag that may follow. }
  if (FAutoEditorHold > 0) or FAutoOpening or FPressOpensEditor or FEditing or FEndingEdit
     or FGroupFocused then Exit;
  if [csLoading, csDestroying] * ComponentState <> [] then Exit;
  if not EditorAlwaysShown then Exit;
  { Never from outside: the grid's own focus opens one, or the edit that held it follows the
    cursor. A grid that does not have the focus keeps its cells as they are drawn. }
  if not AFollowing and not (HandleAllocated and Focused) then Exit;
  if (FCol < 0) or (FCol >= Header.Columns.Count) or (FRow < 0) or (FRow >= RowCount) then
    Exit;
  { No editor to keep open: a check box toggles and the stars are set by a click, and a colour
    cell runs a modal dialog -- opening that on every move would be a dialog on every move. }
  if EditorKindFor(FCol, FRow) in [gekNone, gekCheckBox, gekRating, gekColor] then Exit;
  FAutoOpening := True;
  try
    BeginEdit(FCol, FRow);
  finally
    FAutoOpening := False;
  end;
end;

procedure TTyCustomStringGrid.HoldAlwaysShownEditor;
begin
  Inc(FAutoEditorHold);
end;

procedure TTyCustomStringGrid.ReleaseAlwaysShownEditor;
begin
  if FAutoEditorHold > 0 then Dec(FAutoEditorHold);
end;

procedure TTyCustomStringGrid.EditedTextChanged;
begin
end;

procedure TTyCustomStringGrid.DoEnter;
begin
  inherited DoEnter;
  { A press gives the grid the focus on its way to another cell: its release opens the
    editor there (MouseUp), not on the cell being left. }
  if not FInPress then ShowAlwaysShownEditor(False);
end;

procedure TTyCustomStringGrid.OptionsChanged;
begin
  inherited OptionsChanged;
  ShowAlwaysShownEditor(False);
end;

function TTyCustomStringGrid.GetSelectedColumn: TTyGridColumn;
begin
  Result := GridColumn(FCol);
end;

function TTyCustomStringGrid.SortColumnCount: Integer;
begin
  Result := Length(FSortKeys);
end;

function TTyCustomStringGrid.SortColumnAt(AIndex: Integer): TTyGridSortKey;
begin
  Result.Col := -1;
  Result.Dir := sdAscending;
  if (AIndex >= 0) and (AIndex <= High(FSortKeys)) then Result := FSortKeys[AIndex];
end;

function TTyCustomStringGrid.GroupRowText(const AKey: string; ACount: Integer): string;
var
  colCaption, subs: string;
  g, c: Integer;
begin
  { #277: arguments 2 and 3 -- the grouped column's caption and the group's subtotals --
    when the grid is captioning one of its groups; empty when called on its own. }
  colCaption := '';
  subs := '';
  g := FCaptionGroup;
  if (g >= 0) and (g <= High(FGroups)) then
  begin
    if FGroups[g].Level <= High(FGroupCols) then
    begin
      c := FGroupCols[FGroups[g].Level];
      if (c >= 0) and (c < Header.Columns.Count) then
        colCaption := TTyColumn(Header.Columns.Items[c]).Text;
    end;
    subs := JoinedSubtotals(g, nil);
  end;
  { #273: a format Format cannot follow ('%d' for the key, a fifth argument) is the host's
    mistake, not a reason to raise inside a paint: the key and the count instead }
  try
    Result := Format(FGroupRowFormat, [AKey, ACount, colCaption, subs]);
  except
    on E: Exception do
      try
        Result := Format(rsGridGroupRow, [AKey, ACount]);
      except
        on E2: Exception do Result := AKey + ' (' + IntToStr(ACount) + ')';
      end;
  end;
end;

function TTyCustomStringGrid.SortDirectionOf(ACol: Integer): TTySortDirection;
var
  i: Integer;
begin
  Result := sdDescending;      { 没排过 → 下一次点给升序 }
  for i := 0 to High(FSortKeys) do
    if FSortKeys[i].Col = ACol then Exit(FSortKeys[i].Dir);
end;

procedure TTyCustomStringGrid.ExpandAllGroups;
var
  i: Integer;
  cur: TStringList;
begin
  { #279: each collapsed group through ChangeGroups (its events, and it may refuse). }
  ExpandGroupsToLevel(MaxInt);
  { What it always did besides: forget the collapsed paths of groups the grid does not
    have now (filtered out), so they do not come back collapsed. They have no group to ask. }
  EnsureOrder;
  cur := GroupPathSet;        { #351: one lookup per path, not a scan of every group }
  try
    for i := FCollapsed.Count - 1 downto 0 do
      if cur.IndexOf(FCollapsed[i]) < 0 then FCollapsed.Delete(i);
  finally
    cur.Free;
  end;
  InvalidateOrder;
  UpdateScrollBars;
  Invalidate;
end;

procedure TTyCustomStringGrid.CollapseAllGroups;
begin
  { 先确保分组已经切好,再把每个组的**值**记进折叠表
    (折叠按值记账,重排/筛选后组号会变、值不会)。
    #279: through ChangeGroups -- its events, and a group may refuse. }
  ExpandGroupsToLevel(0);
end;

procedure TTyCustomStringGrid.ToggleSortColumn(ACol: Integer);
begin
  if ACol <> FSortCol then
    SortByColumn(ACol, sdAscending)
  else if FSortDir = sdAscending then
    SortByColumn(ACol, sdDescending)
  else
    SortByColumn(-1, sdAscending);   { 第三次点:回到原始顺序 }
end;


function TTyCustomStringGrid.ActiveSelectionRect: TRect;
var
  a, c: Integer;
begin
  { #346: a group row has the cursor -- no row holds a selected cell (Top > Bottom) }
  if FGroupFocused then
  begin
    c := ColumnPlace(FCol);
    Exit(Rect(c, -1, c, -2));
  end;
  a := DataToDisplay(FSelAnchorRow);
  c := DataToDisplay(FRow);
  { 被筛掉的行没有显示位置(-1)。把 -1 直接喂给 Min 的话选区就从 -1 起算,
    一路吃到显示位置 0 —— 筛掉锚点之后,选中范围反而**扩到表头**那边去了。
    锚点没了就退化成"只有光标那一行"。
    两端都没了则两个都还是 -1,行区间 [-1,-1] 里不可能有真实的显示位置
    (调用方喂的 rp 恒 >= 0)—— 那种情况本来就该什么都不选中,不必另开一路。 }
  if a < 0 then a := c;
  if c < 0 then c := a;

  { 列也在**显示序**空间里:锚点与光标存的是列下标(列的身份),框住的是屏幕上
    两者之间站着的那几列 —— 拖过列之后,下标区间与屏幕上的那一段不是一回事(#111)。 }
  Result.Left   := Min(ColumnPlace(FSelAnchorCol), ColumnPlace(FCol));
  Result.Right  := Max(ColumnPlace(FSelAnchorCol), ColumnPlace(FCol));
  Result.Top    := Min(a, c);
  Result.Bottom := Max(a, c);
end;

{ 一格在不在某个矩形里。整行/整列模式下另一轴不参与判定 —— 选中就是整条。 }
function TyGridRectHolds(const R: TRect; ACol, ADisplayRow: Integer;
  AMode: TTyGridSelectionMode): Boolean;
begin
  case AMode of
    gsmRow:    Result := (ADisplayRow >= R.Top) and (ADisplayRow <= R.Bottom);
    gsmColumn: Result := (ACol >= R.Left) and (ACol <= R.Right);
  else         Result := (ACol >= R.Left) and (ACol <= R.Right)
                     and (ADisplayRow >= R.Top) and (ADisplayRow <= R.Bottom);
  end;
end;

function TTyCustomStringGrid.IsCellSelected(ACol, ARow: Integer): Boolean;
var
  rp, cp, i: Integer;
begin
  Result := False;
  if (ACol < 0) or (ARow < 0) then Exit;
  rp := DataToDisplay(ARow);
  if rp < 0 then Exit;               { 被筛掉的行不参与 }

  { 活动矩形 + 已提交的离散矩形。FSelRects 为空时就是从前的单矩形行为。
    矩形在显示序空间里,列也一样 —— 问的是这一列**站在**第几(#111)。 }
  cp := ColumnPlace(ACol);
  if TyGridRectHolds(ActiveSelectionRect, cp, rp, FSelectionMode) then Exit(True);
  for i := 0 to High(FSelRects) do
    if TyGridRectHolds(FSelRects[i], cp, rp, FSelectionMode) then Exit(True);
end;

procedure TTyCustomStringGrid.CommitActiveSelection;
var
  n: Integer;
begin
  { rsmSingle = 只许有一块:固化就是这个功能的入口,在这里挡住比在 MouseDown 里
    判要牢靠 —— 键盘上将来若也有 Ctrl+空格,不必再挡一次。

    goRangeSelect 关掉时更彻底:一块都不许多出来。只挡拖选而放过 Ctrl+点 的话,
    "选区永远只有当前格"这句话就不成立了 —— 用户仍能攒出一把离散的单格。 }
  if FRangeSelectMode = rsmSingle then Exit;
  if not (goRangeSelect in Options) then Exit;
  n := Length(FSelRects);
  SetLength(FSelRects, n + 1);
  FSelRects[n] := ActiveSelectionRect;
end;

procedure TTyCustomStringGrid.SelectionChanged;
begin
  Inc(FSelChanges);
  Invalidate;
  if Assigned(FOnSelectionChanged) then FOnSelectionChanged(Self);
end;

procedure TTyCustomStringGrid.SelectAll;
var
  pos, d, firstData, lastData: Integer;
begin
  SetLength(FSelRects, 0);
  if (Header.Columns.Count = 0) or (RowCount = 0) then Exit;
  LeaveGroupFocus(True);     { #346: the selection is of data rows; the cursor goes to one }

  { 显示序的两端**未必是数据行**:有分组时首行必是组标题,最后一组折叠着的话
    末行也是。组行的 DisplayToData 是负数,直接拿它当锚点的话
    `ActiveSelectionRect` 会把整个选区塌成光标那一格 —— Ctrl+A 只选中一行,
    接着的 Ctrl+C / 删除 / 涂色全都只作用于那一行。
    所以从两头各找**第一个真数据行**。 }
  firstData := -1;
  for pos := 0 to DisplayRowCount - 1 do
  begin
    d := DisplayToData(pos);
    if d >= 0 then begin firstData := d; Break; end;
  end;
  if firstData < 0 then Exit;        { 一行数据都没露出来(全折叠) }

  lastData := firstData;
  for pos := DisplayRowCount - 1 downto 0 do
  begin
    d := DisplayToData(pos);
    if d >= 0 then begin lastData := d; Break; end;
  end;

  { 列的两头也按屏幕次序取(#111)。 }
  FSelAnchorCol := ColumnAtPlace(0);
  FSelAnchorRow := firstData;
  FCol := ColumnAtPlace(Header.Columns.Count - 1);
  FRow := lastData;
  SelectionChanged;
end;

procedure TTyCustomStringGrid.SelectRange(ACol1, ARow1, ACol2, ARow2: Integer);

  function ClampCol(AValue: Integer): Integer;
  begin
    Result := AValue;
    if Result < 0 then Result := 0;
    if Result > Header.Columns.Count - 1 then Result := Header.Columns.Count - 1;
  end;

  function ClampRow(AValue: Integer): Integer;
  begin
    Result := AValue;
    if Result < 0 then Result := 0;
    if Result > RowCount - 1 then Result := RowCount - 1;
  end;

begin
  if (Header.Columns.Count = 0) or (RowCount = 0) then Exit;
  SetLength(FSelRects, 0);
  LeaveGroupFocus(True);     { #346 }
  FSelAnchorCol := ClampCol(ACol1);
  FSelAnchorRow := ClampRow(ARow1);
  FCol := ClampCol(ACol2);
  FRow := ClampRow(ARow2);
  SelectionChanged;
end;

procedure TTyCustomStringGrid.SelectRows(ARow1, ARow2: Integer);
begin
  if Header.Columns.Count = 0 then Exit;
  SelectRange(ColumnAtPlace(0), ARow1, ColumnAtPlace(Header.Columns.Count - 1), ARow2);
end;

procedure TTyCustomStringGrid.ClearSelection;
begin
  SetLength(FSelRects, 0);
  { 选区收缩成光标所在的那一格 —— 网格总有一个当前格,"什么都没选"不是它的状态。 }
  AnchorSelection;
  SelectionChanged;
end;

procedure TTyCustomStringGrid.ClearSelections;
begin
  ClearSelection;
end;

function TTyCustomStringGrid.GetSelectedRangeCount: Integer;
begin
  { 活动矩形恒算一块 —— 见属性声明处。 }
  Result := Length(FSelRects) + 1;
end;

function TTyCustomStringGrid.GetSelectedRange(AIndex: Integer): TRect;
var
  r: TRect;
begin
  Result := Rect(-1, -1, -1, -1);
  if (AIndex < 0) or (AIndex >= GetSelectedRangeCount) then Exit;
  if AIndex = 0 then r := ActiveSelectionRect
  else r := FSelRects[AIndex - 1];
  { 内部按显示序存,对外一律数据行、列下标 —— 与 GetSelection 同一条纪律,
    否则宿主拿到的四个数没法直接索引 Cells。 }
  Result.Left := ColumnAtPlace(r.Left);
  Result.Right := ColumnAtPlace(r.Right);
  Result.Top := DisplayToData(r.Top);
  Result.Bottom := DisplayToData(r.Bottom);
end;

function TTyCustomStringGrid.HasMultiSelection: Boolean;
begin
  Result := Length(FSelRects) > 0;
end;

function TTyCustomStringGrid.GetSelection: TRect;
var
  r: TRect;
begin
  r := ActiveSelectionRect;
  { 对外一律用**数据行**坐标与**列下标**:显示序是内部表示,宿主拿到手要能直接
    索引 Cells。列被拖过之后,Left / Right 是屏幕上两头那两列的下标(#111),
    Left 可能比 Right 大 —— 与排过序的行同理。 }
  Result.Left := ColumnAtPlace(r.Left);
  Result.Right := ColumnAtPlace(r.Right);
  Result.Top := DisplayToData(r.Top);
  Result.Bottom := DisplayToData(r.Bottom);
end;

procedure TTyCustomStringGrid.SetSelection(const AValue: TRect);
begin
  { All four negative = cancel, as in LCL (SetSelection -> CancelSelection). This is
    not a curiosity: an empty grid reads its selection back as (-1,-1,-1,-1), so
    without this branch `Grid.Selection := Saved` after saving "nothing selected"
    would clamp to (0,0,0,0) and select the top-left cell instead. }
  if (AValue.Left < 0) and (AValue.Top < 0)
     and (AValue.Right < 0) and (AValue.Bottom < 0) then
  begin
    ClearSelection;
    Exit;
  end;
  { SelectRange takes (col1, row1, col2, row2) -- NOT a rect -- and does the clamping
    and the OnSelectionChanged notification. Reading normalises via Min/Max, so a
    reversed rect written here comes back normalised. }
  SelectRange(AValue.Left, AValue.Top, AValue.Right, AValue.Bottom);
end;

{ 选区聚合的公共骨架:走一遍选区,把能解析成数值的格喂给累加器。
  四个入口共用它,免得四份几乎一样的遍历各自跑偏。 }
procedure TTyCustomStringGrid.ForEachSelectedNumber(out ACount: Integer;
  out ASum, AMin, AMax: Double);
var
  pos, colIdx, dataRow: Integer;
  v: Double;
  txt: string;
begin
  ACount := 0;
  ASum := 0;
  AMin := 0;
  AMax := 0;
  for pos := 0 to DisplayRowCount - 1 do
  begin
    dataRow := DisplayToData(pos);
    if dataRow < 0 then Continue;
    for colIdx := 0 to Header.Columns.Count - 1 do
    begin
      if not IsCellSelected(colIdx, dataRow) then Continue;
      txt := Trim(GetCellText(colIdx, dataRow));
      if txt = '' then Continue;
      v := StrToFloatDef(txt, NaN);
      if IsNan(v) then Continue;      { 非数值格跳过,不污染统计 }
      if ACount = 0 then
      begin
        AMin := v;
        AMax := v;
      end
      else
      begin
        if v < AMin then AMin := v;
        if v > AMax then AMax := v;
      end;
      ASum := ASum + v;
      Inc(ACount);
    end;
  end;
end;

function TTyCustomStringGrid.ApplySelectionColor(AColor: TTyColor;
  ATextColor: Boolean): Integer;
var
  pos, colIdx, dataRow: Integer;
begin
  Result := 0;
  { 整片 = **一条**撤销记录。逐格记的话,涂 20 格要按 20 次 Ctrl+Z ——
    与粘贴/剪切/批量增删行/ClearMerges 同一族。 }
  BeginUpdate;
  try
    { 遍历走显示序、寻址用数据行 —— 排序/筛选之后颜色仍跟着那一行数据走。
      分组行不是数据行,跳过。(与 ForEachSelectedNumber 同一套规矩。) }
    for pos := 0 to DisplayRowCount - 1 do
    begin
      dataRow := DisplayToData(pos);
      if dataRow < 0 then Continue;
      for colIdx := 0 to Header.Columns.Count - 1 do
      begin
        if not IsCellSelected(colIdx, dataRow) then Continue;
        if ATextColor then SetCellTextColor(colIdx, dataRow, AColor)
        else SetCellColor(colIdx, dataRow, AColor);
        Inc(Result);
      end;
    end;
  finally
    EndUpdate;
  end;
end;

function TTyCustomStringGrid.SetSelectionColor(AColor: TTyColor): Integer;
begin
  Result := ApplySelectionColor(AColor, False);
end;

function TTyCustomStringGrid.SetSelectionTextColor(AColor: TTyColor): Integer;
begin
  Result := ApplySelectionColor(AColor, True);
end;

function TTyCustomStringGrid.SelectionSum: Double;
var n: Integer; mn, mx: Double;
begin
  ForEachSelectedNumber(n, Result, mn, mx);
end;

function TTyCustomStringGrid.SelectionAvg: Double;
var n: Integer; sum, mn, mx: Double;
begin
  ForEachSelectedNumber(n, sum, mn, mx);
  if n = 0 then Result := 0 else Result := sum / n;
end;

function TTyCustomStringGrid.SelectionMin: Double;
var n: Integer; sum, mx: Double;
begin
  ForEachSelectedNumber(n, sum, Result, mx);
end;

function TTyCustomStringGrid.SelectionMax: Double;
var n: Integer; sum, mn: Double;
begin
  ForEachSelectedNumber(n, sum, mn, Result);
end;

function TTyCustomStringGrid.SelectedCellCount: Integer;
var
  pos, colIdx, dataRow: Integer;
begin
  { 逐格数而不是把矩形面积加起来 —— 离散矩形可能互相重叠,加面积会重复计数。 }
  Result := 0;
  for pos := 0 to DisplayRowCount - 1 do
  begin
    dataRow := DisplayToData(pos);
    if dataRow < 0 then Continue;
    for colIdx := 0 to Header.Columns.Count - 1 do
      if IsCellSelected(colIdx, dataRow) then Inc(Result);
  end;
end;

procedure TTyCustomStringGrid.AnchorSelection;
begin
  FSelAnchorCol := FCol;
  FSelAnchorRow := FRow;
end;


{ 取网格自己的列类。列可能还没建、或(理论上)不是网格列类,此时返回 nil。 }
function TTyCustomGrid.GridColumn(ACol: Integer): TTyGridColumn;
begin
  Result := nil;
  if (ACol < 0) or (ACol >= FHeader.Columns.Count) then Exit;
  if FHeader.Columns.Items[ACol] is TTyGridColumn then
    Result := TTyGridColumn(FHeader.Columns.Items[ACol]);
end;

function TTyCustomStringGrid.CanEditCell(ACol, ARow: Integer): Boolean;
begin
  { 先看有没有编辑器 —— 连编辑器都没有就不必打扰宿主。 }
  Result := EditorKindFor(ACol, ARow) <> gekNone;
  if Result and Assigned(FOnCanEditCell) then
    FOnCanEditCell(Self, ACol, ARow, Result);
end;

procedure TTyCustomStringGrid.ThumbTracking(AActive: Boolean; APos: Integer);
var
  M: TTyGridMetrics;
  pos, hintRow: Integer;
  txt: string;
  r: TRect;
  pt: TPoint;
begin
  if not AActive then
  begin
    if FScrollHintWnd <> nil then FScrollHintWnd.Hide;
    Exit;
  end;
  { 提议位置上正文第一行(数据行号)。 }
  M := GridMetrics;
  M.ScrollY := APos;
  pos := TyGridRowAt(M.FrozenTop, M);
  if pos < 0 then Exit;
  hintRow := DisplayToData(pos);
  txt := ScrollHintFor(hintRow);
  if (txt = '') or not HandleAllocated then
  begin
    if FScrollHintWnd <> nil then FScrollHintWnd.Hide;
    Exit;
  end;
  if FScrollHintWnd = nil then FScrollHintWnd := HintWindowClass.Create(Self);
  r := THintWindow(FScrollHintWnd).CalcHintRect(ScaleI(300), txt, nil);
  pt := ClientToScreen(Point(ClientWidth - ScaleI(TyScrollbarSize) - (r.Right - r.Left) - ScaleI(4),
    Mouse.CursorPos.Y - ClientOrigin.Y));
  OffsetRect(r, pt.X, pt.Y);
  THintWindow(FScrollHintWnd).ActivateHint(r, txt);
end;

function TTyCustomStringGrid.ScrollHintFor(ATopRow: Integer): string;
begin
  { 不挂钩子就不编一句出来 —— 控件并不知道哪一列对用户有意义。 }
  Result := '';
  if Assigned(FOnScrollHint) then FOnScrollHint(Self, ATopRow, Result);
end;

procedure TTyCustomStringGrid.AnyEditorChanged(Sender: TObject);
begin
  { #168:每一种编辑器的改动都是 OnEditChange —— 从前只有文本框那一个(文本、数字、密码)
    接了线。文字取 PendingEditText,与提交时读的同一个口径。 }
  if FEditing then EditedTextChanged;   { #462 }
  if FEditing and Assigned(FOnEditChange) then
    FOnEditChange(Self, FEditCol, FEditRow, PendingEditText);
end;

procedure TTyCustomStringGrid.EditorTextChanged(Sender: TObject);
begin
  if FEditing then EditedTextChanged;   { #462 }
  if FEditing and Assigned(FOnEditChange) then
    FOnEditChange(Self, FEditCol, FEditRow, FEditor.Text);
end;

function TTyCustomStringGrid.EditorKindFor(ACol, ARow: Integer): TTyGridEditorKind;
var
  c: TTyGridColumn;
begin
  { 优先级:**列属性 > OnGetEditorKind > DefaultEditorKind**。
    列属性在下面(先取),事件在最后 —— 事件是逐格的、比列级更具体,所以它最终说了算;
    而列级比网格级的默认值具体,所以压过 DefaultEditorKind。

    "有没有显式设过"用 UseEditorKind 记,不能光看"等于 gekText" ——
    那样分不清"没设"和"显式设成文本"。 }
  { 逐格只读优先于一切 —— 它是最具体的那一层("这一格不能改")。 }
  if GetCellReadOnly(ACol, ARow) then Exit(gekNone);

  Result := FDefaultEditorKind;
  c := GridColumn(ACol);
  if (c <> nil) then
  begin
    if c.ReadOnly then Result := gekNone
    else if c.UseEditorKind then Result := c.EditorKind;
  end;
  if Assigned(FOnGetEditorKind) then FOnGetEditorKind(Self, ACol, ARow, Result);
end;

function TTyCustomStringGrid.BeginEdit: Boolean;
begin
  { #346: the cursor is on a group row: there is no cell to edit (Row is only kept) }
  if FGroupFocused then Exit(False);
  Result := BeginEdit(FCol, FRow);
end;

{ 窄列上把编辑器向右加宽,好让人看清自己在输入什么。
  加宽的是编辑器,列宽一点没动;也绝不越过网格右缘(越出去的部分点不到、也画不出)。
  下拉另算:列上配了 DropDownWidth 就按它走。 }
function TTyCustomStringGrid.WidenEditorRect(ACol, ARow: Integer;
  const ARect: TRect): TRect;
var
  want, limit: Integer;
  rd: TRect;
  gcol: TTyGridColumn;   { 别叫 col —— 与网格的 Col 属性撞名 }
  btn: TRect;
begin
  Result := ARect;
  { #462: an editor that stays open (goAlwaysShowEditor) leaves a gekEllipsis cell its '…'
    button, on the reading end; covered, the button of the current cell -- the one the user
    is on -- could never be clicked. }
  if EditorAlwaysShown and (EditorKindFor(ACol, ARow) = gekEllipsis) then
  begin
    btn := EllipsisRect(ACol, ARow);
    if not IsRectEmpty(btn) then
    begin
      rd := ToReadingRect(Result);
      rd.Right := ToReadingRect(btn).Left - ScaleI(1);
      if rd.Right > rd.Left then Result := ToScreenRect(rd);
    end;
    Exit;
  end;
  want := FMinEditorWidth;

  if (ACol >= 0) and (ACol < Header.Columns.Count)
     and (Header.Columns.Items[ACol] is TTyGridColumn) then
  begin
    gcol := TTyGridColumn(Header.Columns.Items[ACol]);
    if (EditorKindFor(ACol, ARow) = gekPickList) and (gcol.DropDownWidth > 0) then
      want := gcol.DropDownWidth;
  end;

  if want <= 0 then Exit;
  want := ScaleI(want);
  if Result.Right - Result.Left >= want then Exit;   { 本来就够宽 }

  { 往**阅读方向**长,不是往右长:反射进阅读空间加宽、钳到视口尾缘、再反射回来。
    RTL 下这一句原样保留就会让编辑器往右长,从格子的起点跑出去。 }
  rd := ToReadingRect(Result);
  limit := ToReadingRect(Rect(0, 0, ViewportW, 0)).Right;
  rd.Right := rd.Left + want;
  if rd.Right > limit then rd.Right := limit;
  Result := ToScreenRect(rd);
end;

{ 当前正在用的编辑器控件。宿主给的 EditLink 优先,其次看内建那几个谁在显示。
  单独一个函数而不是十几处各记一个字段 —— 记账点越多越容易漏。 }
function TTyCustomStringGrid.EditorControl: TControl;
begin
  Result := nil;
  if not FEditing then Exit;
  if FEditLinkCtl <> nil then Exit(FEditLinkCtl);
  if FEditor.Visible then Exit(FEditor);
  if FPickEditor.Visible then Exit(FPickEditor);
  if FDateEditor.Visible then Exit(FDateEditor);
  if FSpinEditor.Visible then Exit(FSpinEditor);
  if FSliderEditor.Visible then Exit(FSliderEditor);
  if FMemoEditor.Visible then Exit(FMemoEditor);
  if FMaskEditor.Visible then Exit(FMaskEditor);
  if FCalcEditor.Visible then Exit(FCalcEditor);
end;

{ 包一层:内建编辑器有十来种分支,每种都自己 SetBounds/Visible/SetFocus 然后 Exit。
  与其去十几个分支里各插一次事件(那正是本控件反复漏掉东西的方式),
  不如在这里统一发一次 —— 收口一处,不可能漏。

  **时机**:编辑器已经建好、摆好、拿到焦点,但还没把控制权交回调用方。
  宿主在这里改属性(字体、限长、宽度)都来得及生效;想在"显示之前"插手的话
  已经晚一步 —— 换来的是这十几种编辑器不可能有一种忘了通知。 }
function TTyCustomStringGrid.BeginEdit(ACol, ARow: Integer): Boolean;
var
  reopened: Boolean;
begin
  { Back to the cell already being edited: the editor keeps what the user typed, and what it
    showed when it opened. }
  reopened := FEditing and (ACol = FEditCol) and (ARow = FEditRow);
  Result := DoBeginEdit(ACol, ARow);
  if Result and FEditing then FPlacedEditorRect := EditorTargetRect;   { where DoBeginEdit put it }
  if Result and Assigned(FOnGetEditorProp) and (EditorControl <> nil) then
    FOnGetEditorProp(Self, FEditCol, FEditRow, EditorControl);
  if Result and FEditing and not reopened then   { #140 }
  begin
    FEditOpenOnCell := EditorOpensOnTheCell;
    FEditOpenText := PendingEditText;
  end;
end;

function TTyCustomStringGrid.EditorOpensOnTheCell: Boolean;
begin
  Result := True;
end;

function TTyCustomStringGrid.EnterInTheEditorMovesDown: Boolean;
begin
  Result := True;
end;

function TTyCustomStringGrid.DoBeginEdit(ACol, ARow: Integer): Boolean;
var
  r: TRect;
begin
  Result := False;
  { 已经在编辑的正是这一格:回到它,别重新初始化。重新初始化会执行
    FEditor.Text := Cells[...],把用户敲了一半的内容冲回旧值 —— 双击当前格就是这样
    丢掉输入的;校验把编辑器留在原地之后,双击别的格也会走到这里(光标没动)。 }
  if FEditing and (ACol = FEditCol) and (ARow = FEditRow) then
  begin
    RefocusEditor;
    Exit(True);
  end;
  if FReadOnly or (not IsEnabled) then Exit;
  if (ACol < 0) or (ACol >= Header.Columns.Count) then Exit;
  if (ARow < 0) or (ARow >= RowCount) then Exit;
  { 这里问 CanEditCell(不是 EditorKindFor):宿主可能只想禁用编辑、
    不想改变这一格的显示样子。 }
  if not CanEditCell(ACol, ARow) then Exit;

  { 先把光标移过去 —— 编辑的永远是当前格,避免"编辑一格、高亮另一格"。 }
  if (ACol <> FCol) or (ARow <> FRow) then
  begin
    { #462: this is the edit opening there; goAlwaysShowEditor's would be a second one. }
    HoldAlwaysShownEditor;
    try
      MoveCursor(ACol, ARow);
    finally
      ReleaseAlwaysShownEditor;
    end;
    if (FCol <> ACol) or (FRow <> ARow) then Exit;   { 被 OnSelectCell 否决 }
  end;

  { 勾选框不弹编辑器 —— 点一下直接切换,这才是勾选框该有的手感。 }
  if EditorKindFor(ACol, ARow) = gekCheckBox then
  begin
    ToggleCellChecked(FCol, FRow);
    Result := True;
    Exit;
  end;

  { 星级同理:值直接由"点了第几颗星"决定,弹个数值框让人输数字太别扭。
    真正的赋值在 MouseDown 里(它才知道点在哪颗星上);这里只是不拦着。 }
  if EditorKindFor(ACol, ARow) = gekRating then
  begin
    Result := True;
    Exit;
  end;

  { 编辑器盖在**可见**矩形上:被冻结带盖住的部分本来就不该露出编辑框。 }
  r := CellVisibleRect(FCol, FRow);
  if IsRectEmpty(r) then Exit;
  r := WidenEditorRect(FCol, FRow, r);

  FEditCol := FCol;
  FEditRow := FRow;
  FEditKind := EditorKindFor(FCol, FRow);

  { 先问宿主要不要用自己的编辑器。给了就整格交给它,内建那几种一概不出场。 }
  FEditLink := nil;
  if Assigned(FOnCreateEditLink) then FOnCreateEditLink(Self, FCol, FRow, FEditLink);
  if FEditLink <> nil then
  begin
    FEditLinkCtl := FEditLink.CreateEditor(Self, FCol, FRow);
    if FEditLinkCtl = nil then
    begin
      FEditLink := nil;      { 宿主临时改主意 —— 当作没编辑 }
      Exit;
    end;
    FEditLink.SetBounds(r);
    FEditLink.SetValue(GetEditText(FCol, FRow));
    FEditLink.FocusEditor;
    FEditing := True;
    Result := True;
    Exit;
  end;
  if EditorKindFor(FCol, FRow) = gekColor then
  begin
    { 颜色是模态对话框,不是驻留编辑器 —— 选完直接写回,不进编辑态。 }
    ToggleCellColor(FCol, FRow);
    Result := True;
    Exit;
  end;

  if EditorKindFor(FCol, FRow) = gekDate then
  begin
    FDateEditor.Controller := Self.Controller;
    { 共享控件:每次都要显式设回去,否则编辑过一次时间格之后,
      日期列会永远弹出时间选择器(dtkDate 从前全文件一次都没被赋过)。
      与 PasswordChar 那处是同一条教训。 }
    FDateEditor.Kind := dtkDate;
    FDateEditor.Date := StrToDateDef(GetEditText(FCol, FRow), SysUtils.Date);
    FDateEditor.BoundsRect := r;
    FDateEditor.Visible := True;
    if HandleAllocated and FDateEditor.CanFocus then FDateEditor.SetFocus;
    FEditing := True;
    Result := True;
    Exit;
  end;

  if EditorKindFor(FCol, FRow) = gekPickList then
  begin
    FPickEditor.Controller := Self.Controller;
    FPickEditor.Items.Clear;
    { 列级候选项打底,宿主事件可以再改 —— 不接事件也能在设计期把下拉配好。 }
    if GridColumn(FCol) <> nil then FPickEditor.Items.Assign(GridColumn(FCol).PickList);
    if Assigned(FOnGetPickList) then FOnGetPickList(Self, FCol, FRow, FPickEditor.Items);
    FPickEditor.ItemIndex := FPickEditor.Items.IndexOf(GetEditText(FCol, FRow));
    FPickEditor.BoundsRect := r;
    FPickEditor.Visible := True;
    if HandleAllocated and FPickEditor.CanFocus then FPickEditor.SetFocus;
    FEditing := True;
    Result := True;
    Exit;
  end;

  { --- 数值微调 --- }
  if EditorKindFor(FCol, FRow) = gekSpin then
  begin
    FSpinEditor.Controller := Self.Controller;
    FSpinEditor.MinValue := EditorMinFor(FCol);
    FSpinEditor.MaxValue := EditorMaxFor(FCol);
    FSpinEditor.Value := StrToIntDef(Trim(GetEditText(FCol, FRow)), FSpinEditor.MinValue);
    FSpinEditor.BoundsRect := r;
    FSpinEditor.Visible := True;
    if HandleAllocated and FSpinEditor.CanFocus then FSpinEditor.SetFocus;
    FEditing := True;
    Result := True;
    Exit;
  end;

  { --- 滑动条 --- }
  if EditorKindFor(FCol, FRow) = gekSlider then
  begin
    FSliderEditor.Controller := Self.Controller;
    { 格子里的滑块必须显示数值 —— 只有一个滑块的话,拖到哪儿了根本读不出来。 }
    FSliderEditor.ShowValue := True;
    FSliderEditor.Min := EditorMinFor(FCol);
    FSliderEditor.Max := EditorMaxFor(FCol);
    FSliderEditor.Position := StrToIntDef(Trim(GetEditText(FCol, FRow)), FSliderEditor.Min);
    FSliderEditor.BoundsRect := r;
    FSliderEditor.Visible := True;
    if HandleAllocated and FSliderEditor.CanFocus then FSliderEditor.SetFocus;
    FEditing := True;
    Result := True;
    Exit;
  end;

  { --- 多行文本 --- }
  if EditorKindFor(FCol, FRow) = gekMemo then
  begin
    FMemoEditor.Controller := Self.Controller;
    FMemoEditor.Text := GetEditText(FCol, FRow);
    { 多行编辑器往下撑开一些,否则一行高的格里根本看不出是多行。 }
    FMemoEditor.BoundsRect := Rect(r.Left, r.Top, r.Right,
      Max(r.Bottom, r.Top + ScaleI(72)));
    FMemoEditor.Visible := True;
    if HandleAllocated and FMemoEditor.CanFocus then FMemoEditor.SetFocus;
    FEditing := True;
    Result := True;
    Exit;
  end;

  { --- 时间:与日期共用同一个选择器,只是把 Kind 切成 dtkTime --- }
  if EditorKindFor(FCol, FRow) = gekTime then
  begin
    FDateEditor.Controller := Self.Controller;
    FDateEditor.Kind := dtkTime;
    FDateEditor.DateTime := StrToTimeDef(GetEditText(FCol, FRow), SysUtils.Time);
    FDateEditor.BoundsRect := r;
    FDateEditor.Visible := True;
    if HandleAllocated and FDateEditor.CanFocus then FDateEditor.SetFocus;
    FEditing := True;
    Result := True;
    Exit;
  end;

  { --- 带计算器的数值 --- }
  if EditorKindFor(FCol, FRow) = gekCalculator then
  begin
    FCalcEditor.Controller := Self.Controller;
    FCalcEditor.Text := GetEditText(FCol, FRow);
    FCalcEditor.BoundsRect := r;
    FCalcEditor.Visible := True;
    if HandleAllocated and FCalcEditor.CanFocus then FCalcEditor.SetFocus;
    FEditing := True;
    Result := True;
    Exit;
  end;

  { --- 掩码 --- }
  if EditorKindFor(FCol, FRow) = gekMask then
  begin
    FMaskEditor.Controller := Self.Controller;
    FMaskEditor.Mask := EditMaskFor(FCol);
    FMaskEditor.Text := GetEditText(FCol, FRow);
    FMaskEditor.BoundsRect := r;
    FMaskEditor.Visible := True;
    if HandleAllocated and FMaskEditor.CanFocus then FMaskEditor.SetFocus;
    FEditing := True;
    Result := True;
    Exit;
  end;

  FEditor.Controller := Self.Controller;
  { 密码列遮字;其余列不遮(每次都要显式设回去,否则上一格的遮罩会留下来)。 }
  if EditorKindFor(FCol, FRow) = gekPassword then FEditor.PasswordChar := '*'
  else FEditor.PasswordChar := '';
  { 大小写强制来自列(对标 edUpperCase / edLowerCase)。 }
  FEditor.CharCase := CharCaseFor(FCol);
  { 数值列右对齐。按键级的数字过滤要等 ValueListEditor 的 TTyValueEdit 泛化出来后再接;
    在那之前由 EndEdit 在**提交时**校验,非法值直接不写回。 }
  if EditorKindFor(FCol, FRow) = gekNumeric then
    FEditor.Alignment := taRightJustify
  else
    FEditor.Alignment := taLeftJustify;
  FEditor.Text := GetEditText(FCol, FRow);
  FEditor.MaxLength := MaxEditLengthFor(FCol, FRow);
  FEditor.BoundsRect := r;
  FEditor.Visible := True;
  if HandleAllocated and FEditor.CanFocus then FEditor.SetFocus;
  FEditing := True;
  Result := True;
end;

function TTyCustomStringGrid.PendingEditText: string;
begin
  { 一次只会有一个编辑器可见,所以按可见性挑;日期与时间共用一个控件,得看开编辑时记下的种类
    (从前一律当日期提交,时间格被写成 1899-12-30 —— 见旧 EndEdit 里的注释)。 }
  if FEditLink <> nil then Exit(FEditLink.GetValue);
  { #66. Not Value: the number being typed sits in the spin edit's text until the spin edit
    commits it -- on Enter, or in its DoExit, which runs after the OnExit that ends the edit
    here. Read it the way that commit will, clamped to the range. }
  if FSpinEditor.Visible   then Exit(IntToStr(FSpinEditor.StrToValue(FSpinEditor.Text)));
  if FSliderEditor.Visible then Exit(IntToStr(FSliderEditor.Position));
  if FMemoEditor.Visible   then Exit(FMemoEditor.Text);
  if FMaskEditor.Visible   then Exit(FMaskEditor.Text);
  if FCalcEditor.Visible   then Exit(FCalcEditor.Text);
  if FDateEditor.Visible then
  begin
    { 用 hh:nn 而不是 TimeToStr —— 后者会补出秒,把用户原样的 '13:45' 改写成 '13:45:00'。
      用户没改值就不该重写它(提交只比文本,格式一变就会当成"改过了"而落盘)。 }
    if FEditKind = gekTime then Exit(FormatDateTime('hh:nn', FDateEditor.DateTime));
    Exit(DateToStr(FDateEditor.Date));
  end;
  if FPickEditor.Visible then
  begin
    if FPickEditor.ItemIndex >= 0 then Exit(FPickEditor.Items[FPickEditor.ItemIndex]);
    Exit(GetEditText(FEditCol, FEditRow));   { 没选 = 没改 }
  end;
  Result := FEditor.Text;
end;

function TTyCustomStringGrid.EditedText: string;
begin
  Result := PendingEditText;
  if FEditOpenOnCell and (Result = FEditOpenText) then Result := GetEditText(FEditCol, FEditRow);
end;

function TTyCustomStringGrid.TryEndEdit(ACommit: Boolean): Boolean;
var
  oldTxt, newTxt: string;
  valid: Boolean;
begin
  Result := True;
  if not FEditing then Exit;
  if FEndingEdit then Exit;
  if not ACommit then begin EndEdit(False); Exit; end;   { 放弃从不被否决 }
  { #67. A required slot left empty is refused the way OnValidateCell refuses a value. The
    gesture that asked reports it (ReportUnfilledMask); this only answers. }
  if MaskUnfilled then Exit(False);
  if Assigned(FOnValidateCell) then
  begin
    oldTxt := GetEditText(FEditCol, FEditRow);
    newTxt := EditedText;
    if newTxt <> oldTxt then          { 没改过的格永远可以离开 —— 不为文件里带来的旧脏值困住用户 }
    begin
      { 同一段文本已经被拒过就不再问:单击别的格会先经失焦、再经 MoveCursor 两次到这里。 }
      if FRefused and (newTxt = FRefusedText) then Exit(False);
      valid := True;
      FOnValidateCell(Self, FEditCol, FEditRow, oldTxt, newTxt, valid);
      if not valid then
      begin
        FRefused := True;
        FRefusedText := newTxt;
        Exit(False);                  { 什么都不动:编辑器留着、光标不动;焦点由手势处理方决定 }
      end;
      FValidatedPending := True;      { 下面的 EndEdit 别再问一遍 }
    end;
  end;
  EndEdit(True);
end;

procedure TTyCustomStringGrid.EndEdit(ACommit: Boolean);
var
  oldTxt, newTxt: string;
  accept, valid, preValidated, maskRefused: Boolean;
begin
  { 先收旗子再过守卫:TryEndEdit 举了旗又被守卫弹回来的话,旗不能留到下一次。 }
  preValidated := FValidatedPending;
  FValidatedPending := False;
  if not FEditing then Exit;
  if FEndingEdit then Exit;          { 重入守卫:提交里若又触发提交会写两次 }
  FEndingEdit := True;
  FRefused := False;                 { 这次编辑到此为止,拒绝记录跟着作废 }
  FRefusedText := '';
  try
    { **先取值,再拆**。宿主 EditLink 的控件一释放值就没了;其它编辑器也没理由等隐藏之后才读。
      取值走 PendingEditText —— 校验时宿主看到的字符串和这里写回的是同一个。 }
    oldTxt := GetEditText(FEditCol, FEditRow);
    if ACommit then newTxt := EditedText else newTxt := oldTxt;
    { #67. Not written, even by a close that nothing can refuse. }
    maskRefused := ACommit and MaskUnfilled;
    FEditing := False;
    if FEditLink <> nil then
    begin
      FEditLink.ReleaseEditor;
      FEditLink := nil;
      FEditLinkCtl := nil;
    end;
    FPickEditor.Visible := False;
    FSpinEditor.Visible := False;
    FSliderEditor.Visible := False;
    FMemoEditor.Visible := False;
    FMaskEditor.Visible := False;
    FCalcEditor.Visible := False;
    FDateEditor.Visible := False;
    FEditor.Visible := False;
    if ACommit and (newTxt <> oldTxt) then
    begin
      accept := not maskRefused;
      { 数值列:非法值一律不写回(总比把 'abc' 存进金额列强)。 }
      if (EditorKindFor(FEditCol, FEditRow) = gekNumeric)
         and (newTxt <> '') and (StrToFloatDef(newTxt, MaxDouble) = MaxDouble) then
        accept := False;
      { 结构性关闭挡不住,但校验没过的值同样不能落盘:这里也问宿主(TryEndEdit 刚问过的
        不重复问 —— 宿主的 handler 可能在弹框),不过就按拒绝写回处理。 }
      if accept and (not preValidated) and Assigned(FOnValidateCell) then
      begin
        valid := True;
        FOnValidateCell(Self, FEditCol, FEditRow, oldTxt, newTxt, valid);
        if not valid then accept := False;
      end;
      if Assigned(FOnCellEdited) then
        FOnCellEdited(Self, FEditCol, FEditRow, oldTxt, newTxt, accept);
      if accept then SetEditText(FEditCol, FEditRow, newTxt);
      { #343: a value that takes the row into another group: the row goes there, and the
        cursor with it -- the group is opened if it is collapsed }
      if accept and CellGroupsRows(FEditCol) and (FEditRow = FRow) and not FGroupFocused then
      begin
        RevealRow(FRow);
        UpdateScrollBars;
        ScrollIntoView(FCol, FRow);
      end;
    end;
    Invalidate;
  finally
    FEndingEdit := False;
  end;
end;

procedure TTyCustomStringGrid.DoExit;
var
  keep: Boolean;
begin
  { 焦点离开了整个网格。被校验拦下的编辑默认到此作废:走开与 Esc 是同一种表态。
    留着它会得到一个趴在失焦网格上的编辑器 —— Editing 为 True 却没人在编辑。
    宿主可以经 OnInvalidEditExit 改主意(留着;用户回到网格点任意一格就会回到它)。
    注意到这里的 FEditing 一定是被拦下的那个:合法的值在编辑器失焦时已经提交掉了。 }
  { #140: a host editor (OnCreateEditLink) has no OnExit of ours to commit it, so it is
    committed here first; only a value it is refused goes the way below. }
  if FEditing and (FEditLink <> nil) then TryEndEdit(True);
  if FEditing then
  begin
    keep := False;
    if Assigned(FOnInvalidEditExit) then
      FOnInvalidEditExit(Self, FEditCol, FEditRow, PendingEditText, keep);
    if not keep then EndEdit(False);
  end;
  inherited DoExit;
end;

procedure TTyCustomStringGrid.RefocusEditor;
var
  w: TWinControl;
begin
  w := InplaceEditor;
  { HandleAllocated 这道守卫别省:句柄没落地时 CanFocus 仍答 True,而 SetFocus 会一路走到
    父窗体上抛 "Can not focus"(无头运行的窗体从没 Show 过)。与 DoBeginEdit 给编辑器
    SetFocus 时的守卫一字不差。 }
  if (w <> nil) and w.HandleAllocated and w.CanFocus then w.SetFocus;
end;

function TTyCustomStringGrid.MaskUnfilled: Boolean;
begin
  { Changed or not (#69): a value that does not fill the mask is not written, whether typed
    now or stored that way -- it came in from a file, or the cell is empty. #67 let an
    untouched one through, and its commit wrote the mask's display of it back (12 became
    12_-____). Escape is the way out.
    The mask is asked for first: with none, IsComplete answers False (no slot is filled),
    and every edit would be refused with nothing to report -- ValidateEdit has no mask to
    report against. The editor shows only while an edit is open, and never beside a host's. }
  Result := FMaskEditor.Visible and (FMaskEditor.Mask <> '')
    and not FMaskEditor.IsComplete;
end;

procedure TTyCustomStringGrid.ReportUnfilledMask;
begin
  { The mask editor's own error, the one it raises when the focus leaves it unfilled. }
  if MaskUnfilled then TTyGridMaskEdit(FMaskEditor).Report;
end;

{ Where the open editor belongs now: on its cell's visible part, widened as BeginEdit
  widens it, and a memo editor taller. A cell scrolled out of view (or filtered out, or
  folded into a group) parks the editor outside the control instead of hiding it: hiding
  the focused control hands focus away, and losing focus commits the edit -- or, while the
  value is refused, pulls focus straight back. Parked, it keeps the focus and the text
  being typed, and comes back with its cell. }
function TTyCustomStringGrid.EditorTargetRect: TRect;
var
  r: TRect;
begin
  r := CellVisibleRect(FEditCol, FEditRow);
  if IsRectEmpty(r) then
  begin
    r := CellRect(FEditCol, FEditRow);
    Exit(Rect(-10000, -10000, -10000 + Max(1, r.Right - r.Left),
      -10000 + Max(1, r.Bottom - r.Top)));
  end;
  r := WidenEditorRect(FEditCol, FEditRow, r);
  if FEditKind = gekMemo then r.Bottom := Max(r.Bottom, r.Top + ScaleI(72));
  Result := r;
end;

{ #48. The editor's place was worked out once, when editing started, and nothing moved it
  afterwards: a scroll, a column dragged wider, a form resized, and it sat over some other
  cell. Only a change is applied, so the host's own adjustments in OnGetEditorProp stand
  until the layout really moves. }
procedure TTyCustomStringGrid.EditorFollowCell;
var
  r: TRect;
  ctl: TControl;
begin
  if (not FEditing) or FEndingEdit then Exit;
  r := EditorTargetRect;
  if EqualRect(r, FPlacedEditorRect) then Exit;
  FPlacedEditorRect := r;
  if FEditLink <> nil then
    FEditLink.SetBounds(r)
  else
  begin
    ctl := EditorControl;
    if ctl <> nil then ctl.BoundsRect := r;
  end;
end;

procedure TTyCustomStringGrid.DateEditorExit(Sender: TObject);
begin
  TryEndEdit(True);
end;

procedure TTyCustomStringGrid.PickEditorChange(Sender: TObject);
var
  fromList: Boolean;
begin
  { 选中即提交 —— 下拉不像文本框那样需要按 Enter 确认。被拦下就留在下拉里。 }
  if not FEditing then Exit;
  AnyEditorChanged(Sender);   { #168 }
  fromList := FPickEditor.DroppedDown;
  if not TryEndEdit(True) then Exit;
  { #59. The pick just hid the editor that held the focus, and LCL clears the form's active
    control with it: left alone, the focus went wherever the system sent it next -- another
    control on the form. Give it back to the grid. A pick from the open list is made inside
    the list's click, in the list's own window, so take the focus once the list has closed
    rather than under that click (TTyComboBox.PopupListChange defers its close-up for the same
    reason). Whether the list was open is read while the editor still shows, before the
    edit ends and hides it. }
  if fromList then FPickEndedTheEdit := True
  else
  begin
    if HandleAllocated and CanFocus then SetFocus;
    ShowAlwaysShownEditor(True);   { #462 }
  end;
end;

procedure TTyCustomStringGrid.PickEditorCloseUp(Sender: TObject);
begin
  if not FPickEndedTheEdit then Exit;
  FPickEndedTheEdit := False;
  { #59: a pick from the list ended the edit (PickEditorChange); the list is closed now. }
  if not FEditing and HandleAllocated and CanFocus then SetFocus;
  ShowAlwaysShownEditor(True);   { #462 }
end;

procedure TTyCustomStringGrid.PickEditorExit(Sender: TObject);
begin
  TryEndEdit(True);
end;

{ #52. A key a child leaves standing is offered to its parents before LCL's own navigation
  (TWinControl.DoRemainingKeyDown asks ChildKey first). An unmodified arrow nobody used goes on
  to TApplication.DoArrowKey, which moves the focus to the child's next sibling -- and inside
  the grid that sibling is the scroll bar. The single-line editor has no use for Up/Down, so
  Up or Down while editing took the focus to the scroll bar; the editor lost it, committed and
  closed, and the user was left with the keyboard on a scroll bar.

  So the grid claims those arrows. While a cell is being edited, Up/Down commit and move the
  cursor, as the grid's own arrows do (MoveCursor commits first and, when validation refuses,
  stays put and hands the focus back to the editor), and when the edit did end the focus comes
  back to the grid, since the control that held it just closed. Any other arrow its children
  decline -- Left/Right at a pick list, Up/Down in the filter box -- goes nowhere: the focus
  stays where it is. Arrows with a modifier are not navigation, and are left alone. }
function TTyCustomStringGrid.ChildKey(var Message: TLMKey): Boolean;
var
  wasEditing, refused, back: Boolean;
begin
  { #139: Tab in a cell editor is the grid's Tab -- commit and go to the next cell -- not the
    form's, which took the focus out of the grid. At the last cell it goes on out. }
  if (Message.CharCode = VK_TAB) and FEditing and (goTabs in Options) and
     (GetKeyShiftState * [ssCtrl, ssAlt, ssMeta] = []) then
  begin
    back := ssShift in GetKeyShiftState;
    if not TryEndEdit(True) then
    begin
      Message.CharCode := VK_UNKNOWN;
      RefocusEditor;
      ReportUnfilledMask;
      Exit(True);
    end;
    if HandleAllocated and CanFocus then SetFocus;
    if TabMove(back) then
    begin
      ShowAlwaysShownEditor(True);   { #462: the edit goes on in the next cell }
      Message.CharCode := VK_UNKNOWN;
      Exit(True);
    end;
  end;
  if (Message.CharCode in [VK_LEFT, VK_RIGHT, VK_UP, VK_DOWN]) and
     (GetKeyShiftState * [ssShift, ssCtrl, ssAlt, ssMeta] = []) then
  begin
    wasEditing := FEditing;
    if FEditing then
      case Message.CharCode of
        VK_UP:   MoveCursor(FCol, RowStep(FRow, -1));
        VK_DOWN: MoveCursor(FCol, RowStep(FRow, 1));
      end;
    if wasEditing and not FEditing and HandleAllocated and CanFocus then SetFocus;
    { #67: an Up/Down the edit turned down. Only Up/Down reach here from the mask editor --
      it takes Left/Right itself, even at either end of its text -- and for any other editor
      ReportUnfilledMask has nothing to say, so the edit still being open is enough. }
    refused := FEditing;
    Message.CharCode := VK_UNKNOWN;
    if refused then ReportUnfilledMask;
    Exit(True);
  end;
  Result := inherited ChildKey(Message);
end;

procedure TTyCustomStringGrid.EditorKeyDown(Sender: TObject; var Key: Word;
  Shift: TShiftState);

  { #462: with the editor kept open (goAlwaysShowEditor) the grid's moves come through it, as
    VCL's in-place editor sends them on (TInplaceEdit.KeyDown, ForwardMovement): Left / Home
    at the start of the text, Right / End at its end -- all of it selected counts as both,
    as LCL's TStringCellEditor counts it -- Ctrl+Home / Ctrl+End, PgUp / PgDn. Inside the
    text they stay the editor's. }
  function ForwardsToTheGrid: Boolean;
  var
    ed: TTyCustomEdit;
    len: Integer;
    atStart, atEnd: Boolean;
  begin
    Result := False;
    if not EditorAlwaysShown or not (Sender is TTyCustomEdit) then Exit;
    if ssAlt in Shift then Exit;
    ed := TTyCustomEdit(Sender);
    len := UTF8Length(ed.Text);
    atStart := ed.SelStart = 0;
    atEnd := ((ed.SelStart >= len) and (ed.SelLength = 0))
      or ((ed.SelLength > 0) and (ed.SelLength = len));
    case Key of
      VK_PRIOR, VK_NEXT: Result := True;
      VK_HOME: Result := (ssCtrl in Shift) or ((Shift = []) and atStart);
      VK_END:  Result := (ssCtrl in Shift) or ((Shift = []) and atEnd);
      VK_LEFT:  Result := (Shift = []) and atStart;
      VK_RIGHT: Result := (Shift = []) and atEnd;
    end;
  end;

begin
  if ForwardsToTheGrid then
  begin
    if not TryEndEdit(True) then
    begin
      Key := 0;
      ReportUnfilledMask;   { #67 }
      Exit;
    end;
    if HandleAllocated and CanFocus then SetFocus;
    KeyDown(Key, Shift);    { the grid's own key: it moves the cursor }
    Key := 0;
    ShowAlwaysShownEditor(True);
    Exit;
  end;
  case Key of
    { HandleAllocated 这道守卫别省:句柄没落地时 SetFocus 会抛异常。
      本文件其余十来处 SetFocus 都带着它,只有这两处漏了。 }
    VK_RETURN: begin Key := 0;
                 { 被拦下就把焦点留给编辑器 —— 不然用户看着编辑器还在,键却敲进了网格。 }
                 if TryEndEdit(True) then
                 begin
                   if HandleAllocated and CanFocus then SetFocus;
                   { #139: and on to the next row, as Enter on the grid itself does. }
                   if EnterInTheEditorMovesDown then MoveCursor(FCol, RowStep(FRow, 1));
                   { #462: at the last row, or on a grid whose Enter stays }
                   ShowAlwaysShownEditor(True);
                 end
                 else
                   ReportUnfilledMask;   { #67 }
               end;
    VK_ESCAPE: begin EndEdit(False); Key := 0;
                 if HandleAllocated and CanFocus then SetFocus;
                 { #462: Esc drops what was typed; the editor that stays shows the cell again,
                   as LCL's and VCL's do. }
                 ShowAlwaysShownEditor(True); end;
  end;
end;

function TTyCustomStringGrid.EditorCanCancelForTest: Boolean;
begin
  Result := False;
  if not FEditing then Exit;
  if FEditLink <> nil then Exit;             { 宿主的编辑器,宿主自己管键 }
  if FPickEditor.Visible   then Exit(Assigned(FPickEditor.OnKeyDown));
  if FDateEditor.Visible   then Exit(Assigned(FDateEditor.OnKeyDown));
  if FSpinEditor.Visible   then Exit(Assigned(FSpinEditor.OnKeyDown));
  if FSliderEditor.Visible then Exit(Assigned(FSliderEditor.OnKeyDown));
  if FMemoEditor.Visible   then Exit(Assigned(FMemoEditor.OnKeyDown));
  if FCalcEditor.Visible   then Exit(Assigned(FCalcEditor.OnKeyDown));
  if FMaskEditor.Visible   then Exit(Assigned(FMaskEditor.OnKeyDown));
  Result := Assigned(FEditor.OnKeyDown);
end;

procedure TTyCustomStringGrid.EditorCancelKeyDown(Sender: TObject; var Key: Word;
  Shift: TShiftState);
begin
  if Key <> VK_ESCAPE then Exit;
  EndEdit(False);
  Key := 0;
  if HandleAllocated and CanFocus then SetFocus;
  ShowAlwaysShownEditor(True);   { #462 }
end;

procedure TTyCustomStringGrid.PickEditorKeyDown(Sender: TObject; var Key: Word;
  Shift: TShiftState);
begin
  { #59. A closed pick list leaves Up/Down to the grid, as LCL's TPickListCellEditor does:
    commit and move a row, as the text editor's arrows do through ChildKey (#52). The list
    took them as "the next item" -- and a pick commits at once, so the cell's value changed
    under a key pressed to move, and the editor closed under the focus. Open, the list has the
    arrows; Alt+Down, a modifier, still opens it. }
  if ((Key = VK_UP) or (Key = VK_DOWN)) and not FPickEditor.DroppedDown and
     (Shift * [ssShift, ssCtrl, ssAlt, ssMeta] = []) then
  begin
    if Key = VK_UP then MoveCursor(FCol, RowStep(FRow, -1))
    else MoveCursor(FCol, RowStep(FRow, 1));
    if not FEditing and HandleAllocated and CanFocus then SetFocus;
    Key := 0;
    Exit;
  end;
  if Key <> VK_ESCAPE then Exit;
  { An open dropdown owns the key -- Esc there means "close the list", not "abandon the cell",
    and swallowing it would make the two gestures indistinguishable. }
  if FPickEditor.DroppedDown then Exit;
  EndEdit(False);
  Key := 0;
  if HandleAllocated and CanFocus then SetFocus;
  ShowAlwaysShownEditor(True);   { #462 }
end;

procedure TTyCustomStringGrid.EditorKeyPress(Sender: TObject; var Key: Char);
var
  vc: string;
begin
  if Key < #32 then Exit;             { 控制字符(退格/回车)不算录入 }
  if not FEditing then Exit;
  vc := ValidCharsFor(FEditCol, FEditRow);
  if (vc <> '') and (Pos(Key, vc) = 0) then Key := #0;   { 吃掉这一击 }
end;

procedure TTyCustomStringGrid.EditorExit(Sender: TObject);
begin
  { 焦点离开 = 提交。与库内其他内联编辑一致:凡是会让单元格移动/失焦的动作,先提交。
    被校验拦下就留着 —— **不把焦点抢回来**(在失焦回调里 SetFocus 是 widgetset 层的
    递归陷阱,LCL 自家的网格也从不这么干)。焦点若是去了网格里的另一格,用户还在网格里,
    点回来接着改;若是离开了整个网格,DoExit 会把这次编辑作废。 }
  TryEndEdit(True);
end;

procedure TTyCustomStringGrid.DblClick;
begin
  if FEditing and not TryEndEdit(True) then begin RefocusEditor; Exit; end;   { #48 }
  inherited DblClick;
  { #346: a double-click on a group row toggles it -- unless its presses did already (on the
    mark, or under gtRowClick) }
  if FPressOnGroup then
  begin
    if not FPressOnToggle and FGroupFocused then GroupRowAction(GetFocusedGroup, 't');
    Exit;
  end;
  if TreeDblClick then Exit;                { #281 }
  { 只有双击**单元格**才进编辑。行号槽、列头、末行以下的空白都不是格子 ——
    在那些地方双击时用户的手根本没碰当前光标格。
    #168:而且得是**光标已经在上面**的那一格 —— OnSelectCell 拦下的格、点在树形三角上
    的那一下,光标都没过去,从前双击就去编辑了光标格。勾选格每次按下已经切过一次,
    双击再进 BeginEdit 就是第三次切换(三个事件、三步撤销)。 }
  if (FLastDownHit.Part = ghpCell) and not FPressOnToggle
     and (FLastDownHit.Col = FCol) and (FLastDownHit.Row = FRow)
     and (EditorKindFor(FCol, FRow) <> gekCheckBox) then
    BeginEdit;
end;

procedure TTyCustomStringGrid.RenderSelectionFrame(P: TTyPainter;
  const M: TTyGridMetrics; const AFrame: TTyStyleSet);
var
  b, r: TRect;
  fS: TTyStyleSet;

  procedure DrawFrameAndHandle;
  var
    h: TRect;
    lw: Integer;
    solid: TTyFill;
  begin
    lw := fS.BorderWidth;
    if lw < 1 then lw := 1;
    P.StrokeBorder(b, 0, lw, fS.BorderColor);

    { 填充柄。用同一个 FillHandleRect —— 命中走的也是它,所以
      "看得见的那一块"和"点得到的那一块"不可能分叉。 }
    h := FillHandleRect;
    if IsRectEmpty(h) then Exit;
    if (tpBackground in fS.Present) and (fS.Background.Kind <> tfkNone) then
      P.FillBackground(h, fS.Background, 0)
    else
    begin
      solid := Default(TTyFill);
      solid.Kind := tfkSolid;
      solid.Color := fS.BorderColor;
      P.FillBackground(h, solid, 0);
    end;
    { 柄要描一圈对比色。不描的话它和选区底色同色 —— 画了等于没画
      (token 里 background 与 border-color 通常都是 accent)。
      对比色走 token 的 color:,不硬编码。 }
    if tpTextColor in fS.Present then
      P.StrokeBorder(h, 0, 1, fS.TextColor);
  end;

begin
  { The cell selection frame + fill handle are a spreadsheet affordance: only the
    default cell-selection mode gets them. Row/column selection reads as a highlighted
    band, not a framed cell. }
  if FSelectionMode <> gsmCell then Exit;
  if FGroupFocused then Exit;     { #346: no cell selected }
  b := SelectionBoundsRect;
  if IsRectEmpty(b) then Exit;
  r := ActiveSelectionRect;

  fS := GridPartPlain('TyGridSelectionFrame', []);
  if not (tpBorderColor in fS.Present) then Exit;   { 主题没定义就不画 }

  { 裁到选区**所属的那个窗格**,而不是笼统裁到正文窗格。
    光标停在固定行上时,柄会探进正文窗格一个像素 —— 而正文窗格是会被
    滚动平移的,那一个像素于是跟着跑,脏区快路径与整幅重画就对不上了。 }
  DrawInPane(P, CellPane(ColumnAtPlace(r.Right), r.Bottom), M, @DrawFrameAndHandle);
end;

procedure TTyCustomStringGrid.RenderOverlay(P: TTyPainter; const M: TTyGridMetrics; const AFrame: TTyStyleSet);
var
  w, onPx, offPx: Integer;
  ring: TRect;
  c: TBGRAPixel;

  procedure DrawRing;
  begin
    PutRule(P, Rect(ring.Left, ring.Top, ring.Right, ring.Top + w), True, c, onPx, offPx, ring.Left);
    PutRule(P, Rect(ring.Left, ring.Bottom - w, ring.Right, ring.Bottom), True, c, onPx, offPx, ring.Left);
    PutRule(P, Rect(ring.Left, ring.Top + w, ring.Left + w, ring.Bottom - w), False, c, onPx, offPx, ring.Top);
    PutRule(P, Rect(ring.Right - w, ring.Top + w, ring.Right, ring.Bottom - w), False, c, onPx, offPx, ring.Top);
  end;

  procedure FocusRing;
  begin
    { #197: the cursor's own ring, for the modes that have no frame of their own to show it by. }
    w := ScaleI(StyleMetric('--grid-focus-ring-width', 0));
    if (w <= 0) or not FShowFocusCell or (FCol < 0) or (FRow < 0) then Exit;
    if FGroupFocused then Exit;     { #346: the group row shows the cursor itself }
    if not IsActiveCell(FCol, FRow) then Exit;   { #490: a row-select DB grid has no cursor cell }
    if (FCol >= Header.Columns.Count) or not (Focused or not FHideSelectionWhenInactive) then Exit;
    ring := CellVisibleRect(FCol, FRow);
    if IsRectEmpty(ring) then Exit;
    c := TyColorToBGRA(StyleColor('--grid-focus-ring-color', AFrame.BorderColor));
    TyParseLineDash(StyleToken('--grid-focus-ring-style', 'solid'), onPx, offPx);
    onPx := ScaleI(onPx);
    offPx := ScaleI(offPx);
    DrawInPane(P, CellPane(FCol, DataToDisplay(FRow)), M, @DrawRing);
  end;

begin
  RenderSelectionFrame(P, M, AFrame);
  FocusRing;
  { #355: the pinned group rows lie over everything the rows have drawn }
  RenderPinnedGroupRows(P, M, AFrame);
end;

procedure TTyCustomStringGrid.RenderCells(P: TTyPainter; const M: TTyGridMetrics;
  const AFrame: TTyStyleSet);
var
  slot: Integer;   { 绘制槽位 }
  selS, markS, selHoverS: TTyStyleSet;
  vis: TRect;
  firstRow, lastRow, pos, dataRow, colIdx, gIdx: Integer;

  procedure DrawSyntheticRow;
  begin
    case RowKindAt(pos, gIdx) of
      grkGroup:       RenderGroupRow(P, pos, gIdx, M, AFrame);
      grkGroupFooter: RenderGroupFooter(P, pos, gIdx, M, AFrame);
      grkTreeFooter:  RenderTreeFooter(P, pos, gIdx, M, AFrame);     { #358 }
    end;
  end;

begin
  { 先铺整个选区的底色,再让基类把文字画上去 —— 次序反了字会被底色盖掉。
    只遍历可视窗口内的行,所以选区再大也不影响绘制开销。 }
  { 选区底色**只由"这一格被选中"决定**,绝不掺入网格自身的 CurrentStates。

    掺进去的后果是肉眼可见的:鼠标从网格上移开的一瞬间,控件的 tysHover 退出
    状态集,选区底色被重新解析成另一个值 —— 选中的格"闪一下"。
    (与当初勾选框闪烁同一个 bug:那次是鼠标按下让整个网格进 :active,
    满屏未勾选的框集体变样。单元格的外观只该由格自己的状态决定。) }
  { 失焦时换一个 typeKey 解析选区底色 —— 控件不自己去调淡一个颜色
    (那就成了硬编码的视觉值)。用独立的键而不是 :selected:disabled:
    .tycss 每个选择器只认一个 :state。 }
  selS := SelectionFillStyle;
  { 盖在"用户显式指定了底色"的格上时改用半透明层。选区底色是不透明的 accent,
    直接铺上去会把用户自己标的颜色**整块抹掉** —— 而光标总是落在刚上色的那一格上,
    于是"上了色却什么都没变"。半透明层让两者都读得出来。 }
  markS := GridPartPlain('TyGridCellMarked', []);
  selHoverS := GridPartPlain('TyGridCellSelectedHover', []);
  if tpBackground in selS.Present then
    if TyGridDrawSlots(M, firstRow, lastRow) then
      for slot := firstRow to lastRow do
      begin
        pos := TyGridRowAtSlot(slot, M);
        if pos < 0 then Continue;
        dataRow := DisplayToData(pos);
        for colIdx := 0 to Header.Columns.Count - 1 do
        begin
          if not IsCellSelected(colIdx, dataRow) then Continue;
          if CursorStandsOut(colIdx, dataRow) then Continue;   { #60 }
          vis := CellVisibleRect(colIdx, dataRow);
          if IsRectEmpty(vis) then Continue;
          if CellAppearance(colIdx, dataRow, pos, AFrame).HasExplicitBackground
            and (tpBackground in markS.Present) then
            P.FillBackground(vis, markS.Background, 0)
          else if (tysHover in CellStates(colIdx, dataRow))
            and (tpBackground in selHoverS.Present) and (selHoverS.Background.Kind <> tfkNone) then
            P.FillBackground(vis, selHoverS.Background, 0)   { #197 }
          else
            P.FillBackground(vis, selS.Background, 0);
        end;
      end;
  { 分组行:整行一条横带,画"值(计数)"和折叠三角。它不对应任何数据行,
    所以必须在普通单元格之前处理掉,否则基类会拿 -1 去取内容。 }
  { #274: clipped to the band the row belongs to, as data cells are -- a heading or footer
    row that has scrolled partly under the frozen rows, the bottom frozen rows or the footer
    band used to be drawn into them (headings did so before footer rows existed). }
  if ((GetGroupCol >= 0) or FTreeFooters) and TyGridDrawSlots(M, firstRow, lastRow) then
    for slot := firstRow to lastRow do
    begin
      pos := TyGridRowAtSlot(slot, M);
      if pos < 0 then Continue;
      if RowKindAt(pos, gIdx) <> grkData then
        DrawInRowBand(P, pos, M, @DrawSyntheticRow);
    end;

  { 勾选框列自己画方块 —— 基类只会画文字,而 '1'/'' 直接显示出来毫无意义。 }
  if TyGridDrawSlots(M, firstRow, lastRow) then
    for slot := firstRow to lastRow do
    begin
      pos := TyGridRowAtSlot(slot, M);
      if pos < 0 then Continue;
      dataRow := DisplayToData(pos);
      if dataRow < 0 then Continue;
      for colIdx := 0 to Header.Columns.Count - 1 do
      begin
        if IsCheckCell(colIdx, dataRow) then   { #170:只读的勾选格也画方块 }
          RenderCheckCell(P, colIdx, dataRow, AFrame);
        { 省略号按钮画在文字**之上**(它贴着右缘,文字该为它让位由列宽决定)。 }
        if EditorKindFor(colIdx, dataRow) = gekEllipsis then
          RenderEllipsisCell(P, colIdx, dataRow, AFrame);
        { 候选列在**非编辑态**也要露一个箭头 —— 否则用户看不出哪一格有候选项
          (M19 的第三项;P5 只做了 MinEditorWidth / DropDownWidth 两项)。 }
        if EditorKindFor(colIdx, dataRow) = gekPickList then
          RenderPickListArrow(P, colIdx, dataRow, AFrame);
        case CellDisplayFor(colIdx, dataRow) of
          gcdProgress: RenderProgressCell(P, colIdx, dataRow, AFrame);
          gcdRating:   RenderRatingCell(P, colIdx, dataRow, AFrame);
          gcdImage:    RenderImageCell(P, colIdx, dataRow, AFrame);
          gcdButton:   RenderButtonCell(P, colIdx, dataRow,
                         GetCellText(colIdx, dataRow), AFrame);
          gcdColor:    RenderColorCell(P, colIdx, dataRow, AFrame);
          gcdHyperlink: RenderHyperlinkCell(P, colIdx, dataRow, AFrame);
        end;
        { 批注标记与显示类型正交 —— 任何一种格子都可能带批注,
          所以它在 case **之外**画。 }
        RenderCommentMark(P, colIdx, dataRow, AFrame);
      end;
    end;
  inherited RenderCells(P, M, AFrame);
end;

{ ---- TTyGridStrings -------------------------------------------------------- }

constructor TTyGridStrings.Create(AGrid: TTyCustomStringGrid; AIsCol: Boolean;
  AIndex: Integer);
begin
  inherited Create;
  FGrid := AGrid;
  FIsCol := AIsCol;
  FIndex := AIndex;
  FAdded := 0;
end;

function TTyGridStrings.Locate(AIndex: Integer; out ACol, ARow: Integer): Boolean;
begin
  ACol := 0; ARow := 0;
  if AIndex < 0 then Exit(False);
  if AIndex >= GetCount then Exit(False);
  if FIsCol then
  begin
    ACol := FIndex;                 { 列视图:视图下标就是行号 }
    ARow := AIndex;
  end
  else
  begin
    ACol := AIndex;                 { 行视图:视图下标就是列号 }
    ARow := FIndex;
  end;
  Result := True;
end;

function TTyGridStrings.GetCount: Integer;
begin
  { 长度**永远现问网格**,不缓存 —— 缓存下来的那一刻它就可能过期
    (行数、列数都可以在视图被人拿着的时候变)。 }
  if FIsCol then Result := FGrid.RowCount
  else Result := FGrid.Header.Columns.Count;
end;

function TTyGridStrings.Get(AIndex: Integer): string;
var c, r: Integer;
begin
  { 越界给空串而不是抛 —— 读一个不存在的槽在 LCL 那边也是空串
    (grids.pas:10803),而 TStrings 的通用代码会去读 Count 之外的位置。 }
  if Locate(AIndex, c, r) then Result := FGrid.Cells[c, r] else Result := '';
end;

function TTyGridStrings.GetObject(AIndex: Integer): TObject;
var c, r: Integer;
begin
  if Locate(AIndex, c, r) then Result := FGrid.Objects[c, r] else Result := nil;
end;

procedure TTyGridStrings.Put(AIndex: Integer; const S: string);
var c, r: Integer;
begin
  { 写越界要吭声:静静丢掉一次写入是最难查的那种 bug(LCL 同样抛,
    grids.pas:10831)。 }
  if not Locate(AIndex, c, r) then
    raise EListError.CreateFmt(
      'TTyGridStrings: index %d is outside the grid (count = %d)',
      [AIndex, GetCount]);
  FGrid.Cells[c, r] := S;
end;

procedure TTyGridStrings.PutObject(AIndex: Integer; AObject: TObject);
var c, r: Integer;
begin
  if not Locate(AIndex, c, r) then
    raise EListError.CreateFmt(
      'TTyGridStrings: index %d is outside the grid (count = %d)',
      [AIndex, GetCount]);
  FGrid.Objects[c, r] := AObject;
end;

function TTyGridStrings.Add(const S: string): Integer;
begin
  { 往"下一个还没被 Add 写过的槽"里写,写满返回 -1 而**不**抛 ——
    CommaText / DelimitedText 的赋值走的正是 Clear + Add,少了这条计数器
    它们一个字都写不进去。逐字照 LCL 的 FAddedCount(grids.pas:10791)。 }
  if (FAdded < 0) or (FAdded >= GetCount) then Exit(-1);
  Put(FAdded, S);
  Result := FAdded;
  Inc(FAdded);
end;

procedure TTyGridStrings.Clear;
var
  i: Integer;
begin
  { 清的是**内容**,不是结构:长度不变(那是网格的行数/列数)。
    整批一条撤销记录 —— 与 SetRowColor / ClearRowContents 同一条规矩。 }
  FGrid.BeginUpdate;
  try
    for i := 0 to GetCount - 1 do
    begin
      Put(i, '');
      PutObject(i, nil);
    end;
  finally
    FGrid.EndUpdate;
  end;
  FAdded := 0;
end;

procedure TTyGridStrings.Delete(AIndex: Integer);
begin
  raise EListError.Create('TTyGridStrings: a row/column view has a fixed length; '
    + 'use TTyStringGrid.DeleteRow / DeleteColumn to change the structure');
end;

procedure TTyGridStrings.Insert(AIndex: Integer; const S: string);
begin
  raise EListError.Create('TTyGridStrings: a row/column view has a fixed length; '
    + 'use TTyStringGrid.InsertRow / InsertColumn to change the structure');
end;

procedure TTyGridStrings.Assign(ASource: TPersistent);
var
  i, n: Integer;
begin
  if ASource is TStrings then
  begin
    { **网格的尺寸说了算**,逐字照 LCL(grids.pas:10882):只覆盖
      min(源长度, 视图长度) 项。源短了,尾巴上那几格**原样留着**;
      源长了,多出来的项丢掉。

      两条都容易吓一跳,但它们是移植代码依赖的行为:`Rows[r] := 短列表`
      在 LCL 那边从来就不是"整行换掉"。真要换掉整行,先 Clear 再赋值。
      更要紧的是**绝不在这里改行数/列数** —— 一次数据赋值偷偷做结构变更,
      而结构变更在撤销栈里是另一种记录,两者混在一起撤不干净。 }
    n := TStrings(ASource).Count;
    if n > GetCount then n := GetCount;
    FGrid.BeginUpdate;              { 整次赋值算一条撤销记录、只重画一次 }
    BeginUpdate;
    try
      for i := 0 to n - 1 do
      begin
        Put(i, TStrings(ASource)[i]);
        PutObject(i, TStrings(ASource).Objects[i]);
      end;
    finally
      EndUpdate;
      FGrid.EndUpdate;
    end;
    Exit;
  end;
  inherited Assign(ASource);
end;

initialization
  { 设计器与 .lfm 流式化按类名查类,必须登记。 }
  RegisterClasses([TTyCustomGrid, TTyDrawGrid, TTyStringGrid]);
  { #67: the grid's own mask editor. A grid streamed as the root writes the editors it owns
    along with it, and reading them back looks each class up by name. }
  RegisterClass(TTyGridMaskEdit);
  { 这里**没有** `TyGridCheckedWord := rsGridCheckedWord;`,并且不能加回来:
    语言目录装载晚于单元初始化,那份拷贝抓到的永远是英文 —— 判定在 CellChecked
    里实时读 resourcestring(见 TyGridCheckedWord 声明处)。 }

end.
