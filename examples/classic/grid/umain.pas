unit umain;

{ TTyStringGrid 示例 —— 自绘数据网格。

  **每一页演示一组特性**,页与页之间互不干扰:

    1. 基础与虚拟化 —— 冻结列/固定行、行号槽、汇总带、百万行、稀疏存储、hover、导航
    2. 外观         —— 斑马纹、格线四态与线宽、逐格持久底色、逐格边框、条件着色钩子、
                        表头自绘钩子、列头图标、单元格悬停、换行与自动行高
    3. 排序·筛选   —— 多列排序与顺位徽标、列级排序方式、空值位置、大小写、
                        条件类型化过滤与漏斗激活态、内嵌筛选行、物理排序
       树形列       —— 四层的树(大区 › 国家 › 城市 › 门店)、树线三态与线型、
                        展开符号、根级平铺(全是 StyleOverride 里的令牌)、
                        展开到第几层、排序不拆树、筛选保留祖先、节点事件
       分组         —— 单级/两级/按月(OnGetGroupKey)分组、组尾行、分组行小计、
                        AggregateFormat、去重计数、自定义汇总(OnAggregate)、组事件
    4. 编辑         —— **列级声明**(不接事件)、各种单元格类型、逐格只读、
                        导航跳过只读格、宿主自定义编辑器(EditLink)
    5. 选择·数据·剪贴板 —— 选择模式、离散多选、选区聚合、行的隐藏、批量行操作、
                        合并单元格、剪贴板与智能粘贴、CSV / HTML 导出
    6. 事件与钩子   —— 每个开关对应一个钩子:悬停提示、点击否决、右键、表头点击/右键、
                        列宽行高事件、列换位否决、勾选框事件、剪贴板钩子、查找替换、CSV 导入、
                        回车/滚动提示、编辑否决与逐键校验、增删行否决、光标否决、
                        单击双击、评分、排序否决与自定义比较、逐行过滤、候选值接管
    7. 单元格能力   —— 三态勾选框、批注(角标+悬停)、逐格字体样式、逐格与列级显示类型、
                        超链接列、显示格式化、大小写/合法字符/长度上限
    8. 呈现与表头   —— 滚动条三态、背景图与铺法/范围、焦点格外框、失焦选区变淡、
                        表头换行与高度自适应、多级表头分组、底部固定行/右侧冻结列
    9. 数据进出     —— JSON/HTML/CSV 导出(含只导选区)、流往返、追加导入与行数限制、
                        区域清空、选区文本与文本粘贴、页脚文案钩子与汇总接管、强制重算

  窗口、标题栏、分页与各页控件全部在 umain.lfm 里设计;本文件只放数据与事件。 }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs,
  tyControls.Controller, tyControls.Form, tyControls.BuiltinThemes,
  tyControls.Columns, tyControls.Grid, tyControls.TyLabel, tyControls.ComboBox,
  tyControls.ToggleSwitch, tyControls.Button, tyControls.Edit, tyControls.Panel,
  tyControls.CheckBox, tyControls.SpinEdit, tyControls.PageControl,
  tyControls.TabSheet, tyControls.Painter,
  tyControls.Types, tyControls.ColorMath, tyControls.Dialogs, tyControls.Dialogs.Color,
  tyControls.IconFont, tyControls.ImageCollection, BGRABitmap, BGRABitmapTypes, StdCtrls;

type
  { 宿主自带编辑器的最小实现:用一个多行 TTyMemo 编辑「备注」。
    存在的意义是证明扩展点通了 —— 网格答不上来的编辑需求,宿主自己接。 }
  TNoteEditLink = class(TTyGridEditLink)
  private
    FCtl: TTyEdit;
  public
    function  CreateEditor(AParent: TWinControl; ACol, ARow: Integer): TWinControl; override;
    procedure SetBounds(const ARect: TRect); override;
    function  GetValue: string; override;
    procedure SetValue(const AValue: string); override;
    procedure FocusEditor; override;
    procedure ReleaseEditor; override;
  end;

  TMainForm = class(TTyForm)
    Bar: TTyTitleBar;
    Pages: TTyPageControl;
    LblStatus: TTyLabel;
    ThemeCombo: TTyComboBox;
    DarkSwitch: TTyToggleSwitch;
    BtnAccent: TTyButton;

    PgBasic: TTyTabSheet;
    LblBasicHint: TTyLabel;
    TbBasic: TTyPanel;
    GridBasic: TTyStringGrid;
    BtnRows1W, BtnRows10W, BtnRows100W, BtnRowsReset, BtnGoto: TTyButton;
    ChkFrozenCols, ChkFixedRow, ChkIndicator, ChkFooter: TTyCheckBox;
    BtnSaveLayout, BtnLoadLayout: TTyButton;

    PgLook: TTyTabSheet;
    LblLookHint, LblLines, LblLineW, LblLookTip, LblCellHoverHint: TTyLabel;
    TbLook1, TbLook2: TTyPanel;
    GridLook: TTyStringGrid;
    ChkZebra, ChkCondColor, ChkCellBorder, ChkHdrHilite, ChkHdrIcons,
      ChkCellHover, ChkWordWrap: TTyCheckBox;
    CbLines: TTyComboBox;
    SpLineWidth: TTySpinEdit;
    BtnCellColor, BtnCellUncolor, BtnRowColor, BtnAutoFitRows,
      BtnResetRows: TTyButton;

    PgSort: TTyTabSheet;
    LblSortHint, LblFilterCol: TTyLabel;
    TbSort1, TbSort2: TTyPanel;
    GridSort: TTyStringGrid;
    BtnSortQty, BtnSortQtyD, BtnSortAdd, BtnSortClear, BtnFilterClear: TTyButton;
    ChkPhysicalSort, ChkFilterRow: TTyCheckBox;
    ChkBlanksFirst, ChkCaseSens: TTyCheckBox;
    CbFilterCol, CbFilterOp: TTyComboBox;
    EdFilterVal: TTyEdit;

    PgTree: TTyTabSheet;
    LblTreeHint, LblTreeLines, LblTreeStyle, LblTreeMark, LblTreeTo,
      LblTreeEvent, LblTreeCss: TTyLabel;
    TbTree1, TbTree2, TbTree3: TTyPanel;
    CbTreeLines, CbTreeStyle, CbTreeMark: TTyComboBox;
    ChkTreeRoot, ChkTreeFilter: TTyCheckBox;
    LblTreeSub: TTyLabel;
    CbTreeSub: TTyComboBox;
    BtnTreeExpand, BtnTreeCollapse, BtnTreeLevel1, BtnTreeLevel2,
      BtnTreeLevel3: TTyButton;
    GridTree: TTyStringGrid;

    PgIds: TTyTabSheet;
    LblIdsHint, LblIdsLines, LblIdsMark, LblIdsEvent: TTyLabel;
    TbIds1, TbIds2: TTyPanel;
    CbIdsLines, CbIdsMark: TTyComboBox;
    ChkIdsButtons, ChkIdsRoot, ChkIdsGroup, ChkIdsChecks: TTyCheckBox;
    BtnIdsExpand, BtnIdsCollapse, BtnIdsStart: TTyButton;
    GridIds: TTyStringGrid;
    IdsIcons: TTyIconFont;
    IdsImages: TTyVirtualImageList;

    PgGroup: TTyTabSheet;
    LblGroupHint, LblGrpFooters, LblGroupEvent: TTyLabel;
    TbGroup1, TbGroup2, TbGroup3: TTyPanel;
    BtnGrpRegion, BtnGrpRep, BtnGrpMonth, BtnGrpNone, BtnGrpExpand,
      BtnGrpCollapse, BtnGrpLevel1, BtnGrpCsv: TTyButton;
    CbGrpFooters, CbGrpDates: TTyComboBox;
    ChkGrpSubtotals, ChkGrpHide, ChkGrpSticky, ChkGrpByAmount,
      ChkGrpExport: TTyCheckBox;
    LblGrpDates: TTyLabel;
    GridGroup: TTyStringGrid;

    PgEdit: TTyTabSheet;
    LblEditHint, LblEditTip, LblEditTip2: TTyLabel;
    TbEdit, TbEdit2: TTyPanel;
    GridEdit: TTyStringGrid;
    ChkSkipRO, ChkEditLink, ChkEditByRow: TTyCheckBox;
    BtnCellRO, BtnCellRW: TTyButton;

    PgData: TTyTabSheet;
    LblDataHint, LblSelMode, LblDataTip: TTyLabel;
    TbData1, TbData2, TbData3: TTyPanel;
    LblColTip: TTyLabel;
    GridData: TTyStringGrid;
    CbSelMode: TTyComboBox;
    BtnSelAll, BtnSelNone, BtnMerge, BtnUnmerge, BtnCopy, BtnCut, BtnPaste,
      BtnInsRow, BtnDelRow, BtnRowUp, BtnRowDown, BtnHideRow, BtnUnhideAll,
      BtnExportCsv, BtnExportHtml, BtnUndo, BtnRedo,
      BtnInsCol, BtnDelCol, BtnMoveCol: TTyButton;
    ChkAutoGrow, ChkFillSeries: TTyCheckBox;

    PgEvents: TTyTabSheet;
    LblEvHint, LblEvTip, LblEvValidateTip: TTyLabel;
    TbEv1, TbEv2: TTyPanel;
    GridEvents: TTyStringGrid;
    ChkEvHint, ChkEvLockRow, ChkEvRightClick, ChkEvHeader, ChkEvSize,
      ChkEvColMove, ChkEvCheck, ChkEvClip,
      ChkEvRowMove, ChkEvEditorProp,
      ChkEvReturn, ChkEvScrollHint, ChkEvCanEdit, ChkEvEditChange,
      ChkEvValidate,
      ChkEvCellEdited, ChkEvRowVeto, ChkEvSelectCell,
      ChkEvClick, ChkEvRating, ChkEvCanSort, ChkEvCompare,
      ChkEvFilterRow, ChkEvFilterVals, ChkEvPickList,
      ChkEvDrawCell: TTyCheckBox;
    TbEv3, TbEv4: TTyPanel;
    BtnEvFind, BtnEvReplace, BtnEvImportCsv: TTyButton;
    EdEvFind, EdEvRepl: TTyEdit;

    PgCells: TTyTabSheet;
    LblCellsHint, LblCellDisp, LblCase, LblMaxLen: TTyLabel;
    TbCells1, TbCells2: TTyPanel;
    GridCells: TTyStringGrid;
    ChkTriState, ChkFormat, ChkLinkCol, ChkColProgress,
      ChkDigitsOnly, ChkColImage: TTyCheckBox;
    BtnComment, BtnCommentClear, BtnBold, BtnBoldClear: TTyButton;
    CbCellDisp, CbCase: TTyComboBox;
    SpMaxLen: TTySpinEdit;

    PgView: TTyTabSheet;
    LblViewHint, LblVScroll, LblHScroll: TTyLabel;
    TbView1, TbView2: TTyPanel;
    GridView: TTyStringGrid;
    CbVScroll, CbHScroll, CbBackMode, CbBackScope: TTyComboBox;
    ChkBackImage, ChkFocusCell, ChkDimInactive, ChkHdrWrap, ChkHdrAuto,
      ChkHdrGroups, ChkHdrGroups2, ChkFixBottom, ChkFixRight: TTyCheckBox;
    BtnLongCaption: TTyButton;

    PgIo: TTyTabSheet;
    LblIoHint, LblIoMax, LblIoSkip: TTyLabel;
    TbIo1, TbIo2: TTyPanel;
    GridIo: TTyStringGrid;
    BtnIoJson, BtnIoHtml, BtnIoCsvSel, BtnIoStream, BtnIoSelText,
      BtnIoPasteText, BtnIoClearRows, BtnIoClearCols, BtnIoImport,
      BtnIoRecalc: TTyButton;
    ChkIoAppend, ChkIoFooterHook, ChkIoColCalc: TTyCheckBox;
    SpIoMax, SpIoSkip: TTySpinEdit;

    PgDraw: TTyTabSheet;
    TbDraw: TTyPanel;
    LblDrawTip: TTyLabel;
    GridDraw: TTyDrawGrid;
    BtnDrawEnd, BtnDrawTop: TTyButton;

    procedure FormCreate(Sender: TObject);
    procedure ThemeComboChange(Sender: TObject);
    procedure DarkSwitchChange(Sender: TObject);
    procedure BtnAccentClick(Sender: TObject);
    procedure AnyGridSelectionChanged(Sender: TObject);

    { 页 1 }
    procedure BtnRows1WClick(Sender: TObject);
    procedure BtnRows10WClick(Sender: TObject);
    procedure BtnRows100WClick(Sender: TObject);
    procedure BtnRowsResetClick(Sender: TObject);
    procedure BtnGotoClick(Sender: TObject);
    procedure ChkBasicChange(Sender: TObject);

    { 页 2 }
    procedure ChkLookChange(Sender: TObject);
    procedure ChkCellHoverChange(Sender: TObject);
    procedure CbLinesChange(Sender: TObject);
    procedure SpLineWidthChange(Sender: TObject);
    procedure BtnCellColorClick(Sender: TObject);
    procedure BtnCellUncolorClick(Sender: TObject);
    procedure BtnRowColorClick(Sender: TObject);
    procedure BtnAutoFitRowsClick(Sender: TObject);
    procedure BtnResetRowsClick(Sender: TObject);
    procedure LookGetCellStyle(Sender: TObject; ACol, ARow: Integer;
      var ABackground: TTyFill; var ATextColor: TTyColor;
      var AFontName: string; var AFontSize, AFontWeight: Integer;
      var AHAlign: TAlignment; var AVAlign: TTextLayout);
    procedure LookGetCellBorder(Sender: TObject; ACol, ARow: Integer;
      var ABorders: TTyGridCellBorders);
    procedure LookGetHeaderStyle(Sender: TObject; ACol: Integer;
      var ABackground: TTyFill; var ATextColor: TTyColor;
      var AFontName: string; var AFontSize, AFontWeight: Integer);
    procedure LookGetCellWordWrap(Sender: TObject; ACol, ARow: Integer;
      var AWordWrap: Boolean);

    { 页 3 }
    procedure BtnSortQtyClick(Sender: TObject);
    procedure BtnSortQtyDClick(Sender: TObject);
    procedure BtnSortAddClick(Sender: TObject);
    procedure BtnSortClearClick(Sender: TObject);
    procedure ChkSortChange(Sender: TObject);
    procedure CbFilterChange(Sender: TObject);
    procedure BtnFilterClearClick(Sender: TObject);
    procedure ChkPhysicalSortChange(Sender: TObject);
    procedure ChkFilterRowChange(Sender: TObject);
    procedure BtnSaveLayoutClick(Sender: TObject);
    procedure BtnLoadLayoutClick(Sender: TObject);
    procedure HandleRowMoveVeto(Sender: TObject; AFrom, ATo: Integer;
      var AAllow: Boolean);
    procedure HandleEditorProp(Sender: TObject; ACol, ARow: Integer;
      AEditor: TControl);

    { 树形列页 }
    procedure TreeLookChange(Sender: TObject);
    procedure ChkTreeFilterChange(Sender: TObject);
    procedure BtnTreeExpandClick(Sender: TObject);
    procedure BtnTreeCollapseClick(Sender: TObject);
    procedure BtnTreeLevelClick(Sender: TObject);
    procedure GridTreeGetNodeLevel(Sender: TObject; ARow: Integer;
      var ALevel: Integer);
    procedure GridTreeNodeExpanded(Sender: TObject; ARow: Integer);
    procedure GridTreeNodeCollapsed(Sender: TObject; ARow: Integer);
    procedure CbTreeSubChange(Sender: TObject);
    procedure GridTreeAggregate(Sender: TObject; ACol, AGroupIndex: Integer;
      const ARows: array of Integer; var AValue: Double; var AText: string);

    { 按编号建树页 }
    procedure IdsLookChange(Sender: TObject);
    procedure ChkIdsGroupChange(Sender: TObject);
    procedure BtnIdsExpandClick(Sender: TObject);
    procedure BtnIdsCollapseClick(Sender: TObject);
    procedure BtnIdsStartClick(Sender: TObject);
    procedure GridIdsNodeChanged(Sender: TObject; ARow: Integer);
    procedure ChkIdsChecksChange(Sender: TObject);
    procedure GridIdsGetNodeImage(Sender: TObject; ARow: Integer;
      var AImageIndex: Integer; var AImageName: string);
    procedure GridIdsNodeChecked(Sender: TObject; ARow: Integer);

    { 分组页 }
    procedure BtnGrpByClick(Sender: TObject);
    procedure GroupLookChange(Sender: TObject);
    procedure BtnGrpExpandClick(Sender: TObject);
    procedure BtnGrpCollapseClick(Sender: TObject);
    procedure BtnGrpLevel1Click(Sender: TObject);
    procedure GridGroupAggregate(Sender: TObject; ACol, AGroupIndex: Integer;
      const ARows: array of Integer; var AValue: Double; var AText: string);
    procedure ChkGrpOptChange(Sender: TObject);
    procedure ChkGrpByAmountChange(Sender: TObject);
    procedure CbGrpDatesChange(Sender: TObject);
    procedure BtnGrpCsvClick(Sender: TObject);
    procedure GridGroupExpanded(Sender: TObject; AGroupIndex: Integer);
    procedure GridGroupCollapsed(Sender: TObject; AGroupIndex: Integer);

    { 页 4 }
    procedure ChkEditChange(Sender: TObject);
    procedure BtnCellROClick(Sender: TObject);
    procedure BtnCellRWClick(Sender: TObject);
    procedure EditGetCellDisplay(Sender: TObject; ACol, ARow: Integer;
      var ADisplay: TTyGridCellDisplay);
    procedure EditCellButtonClick(Sender: TObject; ACol, ARow: Integer);
    procedure EditEllipsisClick(Sender: TObject; ACol, ARow: Integer;
      var AText: string; var AAccept: Boolean);
    procedure EditCreateEditLink(Sender: TObject; ACol, ARow: Integer;
      var ALink: TTyGridEditLink);
    procedure EditGetEditorKind(Sender: TObject; ACol, ARow: Integer;
      var AKind: TTyGridEditorKind);

    { 页 5 }
    procedure CbSelModeChange(Sender: TObject);
    procedure BtnSelAllClick(Sender: TObject);
    procedure BtnSelNoneClick(Sender: TObject);
    procedure BtnMergeClick(Sender: TObject);
    procedure BtnUnmergeClick(Sender: TObject);
    procedure BtnCopyClick(Sender: TObject);
    procedure BtnCutClick(Sender: TObject);
    procedure BtnPasteClick(Sender: TObject);
    procedure BtnInsRowClick(Sender: TObject);
    procedure BtnDelRowClick(Sender: TObject);
    procedure BtnRowUpClick(Sender: TObject);
    procedure BtnRowDownClick(Sender: TObject);
    procedure BtnHideRowClick(Sender: TObject);
    procedure BtnUnhideAllClick(Sender: TObject);
    procedure BtnExportCsvClick(Sender: TObject);
    procedure BtnExportHtmlClick(Sender: TObject);
    procedure BtnInsColClick(Sender: TObject);
    procedure BtnDelColClick(Sender: TObject);
    procedure BtnMoveColClick(Sender: TObject);
    procedure BtnUndoClick(Sender: TObject);
    procedure BtnRedoClick(Sender: TObject);
    procedure ChkDataChange(Sender: TObject);
    procedure EvFillCells(Sender: TObject; const ASource, ATarget: TRect;
      var AHandled: Boolean);

    { 页 6 }
    procedure ChkEvChange(Sender: TObject);
    procedure BtnEvFindClick(Sender: TObject);
    procedure BtnEvReplaceClick(Sender: TObject);
    procedure BtnEvImportCsvClick(Sender: TObject);

    { 页 6 补齐的钩子 }
    procedure ChkEv3Change(Sender: TObject);
    procedure EvReturn(Sender: TObject; ACol, ARow: Integer);
    procedure EvCtrlReturn(Sender: TObject; ACol, ARow: Integer);
    procedure EvScrollHint(Sender: TObject; ARow: Integer; var AHint: string);
    procedure EvCanEdit(Sender: TObject; ACol, ARow: Integer;
      var AAllow: Boolean);
    procedure EvEditChange(Sender: TObject; ACol, ARow: Integer;
      const AText: string);
    procedure EvValidateCell(Sender: TObject; ACol, ARow: Integer;
      const AOldText, ANewText: string; var AValid: Boolean);
    procedure EvInvalidEditExit(Sender: TObject; ACol, ARow: Integer;
      const AText: string; var AKeep: Boolean);
    procedure EvCellEdited(Sender: TObject; ACol, ARow: Integer;
      const AOldText, ANewText: string; var AAccept: Boolean);
    procedure EvCanInsertRow(Sender: TObject; ARow: Integer;
      var AAllow: Boolean);
    procedure EvCanDeleteRow(Sender: TObject; ARow: Integer;
      var AAllow: Boolean);
    procedure EvSelectCell(Sender: TObject; ACol, ARow: Integer;
      var ACanSelect: Boolean);
    procedure EvClickCell(Sender: TObject; ACol, ARow: Integer);
    procedure EvDblClickCell(Sender: TObject; ACol, ARow: Integer);
    procedure EvRatingChange(Sender: TObject; ACol, ARow: Integer;
      AValue: Integer);
    procedure EvCanSort(Sender: TObject; ACol: Integer; var AAllow: Boolean);
    procedure EvCompareCells(Sender: TObject; ACol, ARow1, ARow2: Integer;
      var AResult: Integer);
    procedure EvFilterRow(Sender: TObject; ARow: Integer; var AVisible: Boolean);
    procedure EvGetFilterValues(Sender: TObject; ACol: Integer;
      AItems: TStrings; var AHandled: Boolean);
    procedure EvGetPickList(Sender: TObject; ACol, ARow: Integer;
      AItems: TStrings);

    { 页 9 }
    procedure ChkIoChange(Sender: TObject);
    procedure BtnIoJsonClick(Sender: TObject);
    procedure BtnIoHtmlClick(Sender: TObject);
    procedure BtnIoCsvSelClick(Sender: TObject);
    procedure BtnIoStreamClick(Sender: TObject);
    procedure BtnIoSelTextClick(Sender: TObject);
    procedure BtnIoPasteTextClick(Sender: TObject);
    procedure BtnIoClearRowsClick(Sender: TObject);
    procedure BtnIoClearColsClick(Sender: TObject);
    procedure BtnIoImportClick(Sender: TObject);
    procedure BtnIoRecalcClick(Sender: TObject);
    procedure IoGetFooterText(Sender: TObject; ACol: Integer;
      var AText: string);
    procedure IoColumnCalc(Sender: TObject; ACol: Integer;
      var AValue: Double; var AHandled: Boolean);

    { 页 8 }
    procedure ChkViewChange(Sender: TObject);
    procedure CbScrollChange(Sender: TObject);
    procedure CbBackChange(Sender: TObject);
    procedure BtnLongCaptionClick(Sender: TObject);

    { 页 7 }
    procedure ChkCellsChange(Sender: TObject);
    procedure BtnCommentClick(Sender: TObject);
    procedure BtnCommentClearClick(Sender: TObject);
    procedure BtnBoldClick(Sender: TObject);
    procedure BtnBoldClearClick(Sender: TObject);
    procedure CbCellDispChange(Sender: TObject);
    procedure CbCaseChange(Sender: TObject);
    procedure SpMaxLenChange(Sender: TObject);
    procedure CellsGetFormat(Sender: TObject; ACol, ARow: Integer;
      var AText: string);
    procedure CellsLinkClick(Sender: TObject; ACol, ARow: Integer);
    procedure EvGetCellHint(Sender: TObject; ACol, ARow: Integer; var AHint: string);
    procedure EvCanClickCell(Sender: TObject; ACol, ARow: Integer;
      var ACanClick: Boolean);
    procedure EvRightClickCell(Sender: TObject; ACol, ARow: Integer);
    procedure EvHeaderClick(Sender: TObject; ACol: Integer);
    procedure EvHeaderRightClick(Sender: TObject; ACol: Integer);
    procedure EvColumnSizing(Sender: TObject; AIndex: Integer;
      var ANewSize: Integer; var AAllow: Boolean);
    procedure EvEndColumnSize(Sender: TObject; AIndex, ANewSize: Integer);
    procedure EvRowSizing(Sender: TObject; AIndex: Integer;
      var ANewSize: Integer; var AAllow: Boolean);
    procedure EvEndRowSize(Sender: TObject; AIndex, ANewSize: Integer);
    procedure EvColumnMove(Sender: TObject; AFromCol, AToCol: Integer;
      var AAllow: Boolean);
    procedure EvCanToggleCheck(Sender: TObject; ACol, ARow: Integer;
      var AAllow: Boolean);
    procedure EvCheckBoxChange(Sender: TObject; ACol, ARow: Integer;
      AChecked: Boolean);
    procedure EvClipboardCopy(Sender: TObject; var AText: string;
      var AAllow: Boolean);
    procedure EvBeforePasteCell(Sender: TObject; ACol, ARow: Integer;
      var ANewText: string; var AAllow: Boolean);
    procedure EvAfterPasteCell(Sender: TObject; ACol, ARow: Integer);
    procedure EvClipboardPaste(Sender: TObject; var AText: string;
      var AAllow: Boolean);
    procedure EvDrawCell(Sender: TObject; ACol, ARow: Integer;
      const ARect: TRect; APainter: TTyPainter; var AHandled: Boolean);

    { 页 10 }
    procedure DrawGridCellText(Sender: TObject; ACol, ARow: Integer;
      var AText: string);
    procedure BtnDrawEndClick(Sender: TObject);
    procedure BtnDrawTopClick(Sender: TObject);
  private
    FNoteLink: TNoteEditLink;
    { 背景图由**宿主**持有并释放 —— 控件只借用(与 Images 同一约定,
      免得两边都以为对方会 Free)。 }
    FBackBmp: TBGRABitmap;
    FSizingCount, FPasteCount: Integer;
    { 「记住版式」存下来的那一串 —— 真实工程里进注册表或配置文件。
      **必须放 private**:表单类的字段区默认是 published,而字符串不能 published。 }
    FSavedLayout: string;
    { 树形列页的数据:每个**数据行**的层级。树是宿主的 —— 控件只问 OnGetNodeLevel。 }
    FTreeLevels: array of Integer;
    { 一次"全部展开"会给每个变了的节点各发一次事件;按钮按这个数报总数。 }
    FTreeEvents, FGroupEvents: Integer;
    FTreeLastNode: string;
    procedure ReportTreeBatch;
    procedure ReportGroupBatch;
    function  ColorSelectedCells(AColor: TTyColor): Integer;
    procedure VirtualCellText(Sender: TObject; ACol, ARow: Integer;
      var AText: string);
    procedure BuildOrderColumns(AGrid: TTyStringGrid; AWithNote: Boolean;
      AWithEditorCols: Boolean = False);
    procedure FillOrders(AGrid: TTyStringGrid; ACount: Integer; AWithNote: Boolean;
      AWithEditorCols: Boolean = False);
    procedure SetupBasic;
    procedure SetupLook;
    procedure SetupSort;
    procedure SetupTree;
    procedure SetupIds;
    procedure SetupGroup;
    procedure SetGroupEvent(const AText: string);
    procedure SetupEdit;
    procedure SetupData;
    procedure SetupEvents;
    procedure SetupCells;
    procedure SetupView;
    procedure SetupIo;
    procedure SetupDraw;
    procedure ApplyHeaderGroups;
    function  MakeWatermark: TBGRABitmap;
    function  HeaderGroupLevels: Integer;
    function  ActiveGrid: TTyStringGrid;
    procedure Status(const AText: string);
    procedure ShowSelectionInfo;
  end;

var
  MainForm: TMainForm;

implementation

{$R *.lfm}

uses
  Math, Clipbrd;

resourcestring
  { Sample-data pools. They are what the user READS in the cells (and what the
    pick lists / filter examples must match), so they translate with the UI.
    A resourcestring is not a compile-time constant, so the arrays became the
    RegionName / ProductName / NoteText functions below. }
  rsRegionE  = 'East China';
  rsRegionN  = 'North China';
  rsRegionS  = 'South China';
  rsRegionSW = 'Southwest';
  rsRegionNE = 'Northeast';
  rsRegionNW = 'Northwest';
  rsProdHost    = 'Cloud host';
  rsProdStorage = 'Object storage';
  rsProdDb      = 'Database';
  rsProdCdn     = 'CDN';
  rsProdLb      = 'Load balancing';
  rsNoteSplit    = 'The customer requested split shipment; the first batch arrives this week, the rest scheduled for next month; the contact has changed to Engineer Wang.';
  rsNoteContract = 'The contract attachment is missing the stamped page and has been returned for completion.';
  rsNoteExpress  = 'This one goes express, freight on us; note the express reason in the invoice remarks.';
  rsMon = 'Mon'; rsTue = 'Tue'; rsWed = 'Wed'; rsThu = 'Thu';
  rsFri = 'Fri'; rsSat = 'Sat'; rsSun = 'Sun';

  { Column titles (shared by the ten pages). }
  rsColOrderNo  = 'Order No.';
  rsColRegion   = 'Region';
  rsColProduct  = 'Product';
  rsColQty      = 'Quantity';
  rsColAmount   = 'Amount';
  rsColDate     = 'Date';
  rsColDone     = 'Settled';
  rsColRate     = 'Rating';
  rsColMark     = 'Mark colour';
  rsColNote     = 'Notes';
  rsColDiscount = 'Discount%';
  rsColProgress = 'Progress%';
  rsColETA      = 'Lead time';
  rsColPin      = 'Passcode';

  { Status-line and dialog texts composed at run time. }
  rsOn  = 'On';
  rsOff = 'Off';
  rsWelcome = 'Each page demonstrates one feature set — read them left to right';
  rsSelManyFmt = 'Current (col %d, row %d)  ·  %d rows / %d shown / %d cells stored  ·  %d cells selected, sum %.2f, average %.2f';
  rsSelOneFmt  = 'Current (col %d, row %d) = %s  ·  %d rows / %d shown / %d cells stored';
  rs10kRows  = '10k rows — only the few dozen rows in the visible window are drawn; try scrolling';
  rs100kRows = '100k rows — this time all 900k cells are **really filled**; compare "stored cells" against the million-row page above';
  rs1MRows   = '1M rows — content is generated on demand by a callback, "stored cells" is still 0: that is virtualization + sparse storage';
  rsRestored200 = 'Restored 200 rows';
  rsJumped      = 'Jumped to (col 2, row 5000)';
  rsPickCellColor     = 'Pick a background colour for the selected cells';
  rsCellsColoredFmt   = '%d cells coloured — this colour is **persisted** and follows the data row when sorted';
  rsCellsUncoloredFmt = 'Cleared the background of %d cell(s)';
  rsRowColoredFmt     = 'Row %d whole-row coloured';
  rsNeedWrapFirst  = 'Tick "word wrap" first, then click auto row height — without wrapping every row has a single line and there is nothing to expand';
  rsRowsAutoFit    = 'Row height auto-fitted to the wrapped content (bounded by MinRowHeight / MaxRowHeight)';
  rsRowHeightReset = 'Row height restored to default';
  rsSortQtyAsc  = 'Sort "Qty" ascending — column-level SortKind = gskNumber, so 9 comes before 100';
  rsSortQtyDesc = 'Sort "Qty" descending';
  rsSortAddedFmt = 'Added a secondary sort column — there are now %d sort keys, the header shows order badges';
  rsSortCleared  = 'Sort cleared — the row order jumps back to the original import order';
  rsNullPosNote  = 'The null position is **independent** of ascending/descending — flip the sort and the empty-date rows stay at the same end';
  rsFilteredFmt   = '%d rows after filtering / %d total — the column''s funnel is lit';
  rsFilterCleared = 'Filter cleared — the funnel goes dark';
  rsPhysicalOn  = 'Sorting really moves the data (undoable) — after sorting, merge and row-drag are no longer refused; attaching a filter or grouping falls back to ordinary sort automatically';
  rsPhysicalOff = 'Sort only changes the display order, the data does not move (default)';
  rsLayoutSaved    = 'Layout recorded — now drag column widths, reorder columns, change the freeze count, then click "Restore layout"';
  rsLayoutNone     = 'No layout recorded yet — click "Remember layout" first';
  rsLayoutRestored = 'Layout restored (column width / order / visibility / sort keys / freeze count)';
  rsLayoutBad      = 'This layout string is unrecognized — nothing changed';
  rsRowMoveVetoFmt = 'OnRowMove vetoed: row %d may not be dragged to the first row';
  rsEditorPropFmt  = 'OnGetEditorProp: tinted the editor at (%d, %d) red';
  rsFilterRowOn  = 'Filter row on — try typing >20 in the "Qty" column, or East China;North China in the "Region" column (; means OR, a..b means a range)';
  rsFilterRowOff = 'Filter row off';
  { 树形列页的数据:大区 › 国家 › 城市 › 门店。 }
  rsTreeApac     = 'Asia Pacific';
  rsTreeEurope   = 'Europe';
  rsTreeAmericas = 'Americas';
  rsTreeChina    = 'China';
  rsTreeJapan    = 'Japan';
  rsTreeSingapore = 'Singapore';
  rsTreeGermany  = 'Germany';
  rsTreeFrance   = 'France';
  rsTreeUK       = 'United Kingdom';
  rsTreeUSA      = 'United States';
  rsTreeCanada   = 'Canada';
  rsTreeBrazil   = 'Brazil';
  rsTreeShanghai = 'Shanghai';
  rsTreeBeijing  = 'Beijing';
  rsTreeShenzhen = 'Shenzhen';
  rsTreeTokyo    = 'Tokyo';
  rsTreeOsaka    = 'Osaka';
  rsTreeSingaporeCity = 'Singapore City';
  rsTreeBerlin   = 'Berlin';
  rsTreeMunich   = 'Munich';
  rsTreeParis    = 'Paris';
  rsTreeLyon     = 'Lyon';
  rsTreeLondon   = 'London';
  rsTreeManchester = 'Manchester';
  rsTreeNewYork  = 'New York';
  rsTreeSeattle  = 'Seattle';
  rsTreeChicago  = 'Chicago';
  rsTreeToronto  = 'Toronto';
  rsTreeVancouver = 'Vancouver';
  rsTreeSaoPaulo = 'São Paulo';
  rsTreeShopFmt  = '%s shop %d';
  rsNodeExpandedFmt  = 'Expanded: %s  (OnNodeExpanded)';
  rsNodeCollapsedFmt = 'Collapsed: %s  (OnNodeCollapsed)';
  rsNodesChangedFmt  = '%d nodes changed, one event each — the last: %s';
  rsNoNodeChanged    = 'Nothing changed — every node already was that way, so no event fired';
  rsTreeFilterOn  = 'Filter row on — type Paris under Name, or <20000 under Revenue: the rows that match keep their ancestors (TreeFilterMode = tfmWithAncestors)';
  rsTreeFilterOff = 'Filter row off';
  { 按编号建树页的数据。城市沿用树形列页的。 }
  rsOrgAster       = 'Aster Group';
  rsOrgProducts    = 'Products';
  rsOrgSales       = 'Sales';
  rsOrgOperations  = 'Operations';
  rsOrgDesign      = 'Design';
  rsOrgEngineering = 'Engineering';
  rsOrgEurope      = 'Europe';
  rsOrgAsiaPacific = 'Asia Pacific';
  rsOrgAmericas    = 'Americas';
  rsOrgFinance     = 'Finance';
  rsOrgPeople      = 'People';
  rsOrgVisual      = 'Visual design';
  rsOrgResearch    = 'User research';
  rsOrgDesktop     = 'Desktop';
  rsOrgMobile      = 'Mobile';
  rsOrgQuality     = 'Quality';
  rsOrgDach        = 'DACH';
  rsOrgFrance      = 'France & Benelux';
  rsOrgChina       = 'Greater China';
  rsOrgJapan       = 'Japan & Korea';
  rsOrgNorthAm     = 'North America';
  rsOrgLatAm       = 'Latin America';
  rsOrgRecruiting  = 'Recruiting';
  rsOrgLearning    = 'Learning';
  rsHeadSun      = 'Sun Hao';
  rsHeadGao      = 'Gao Jing';
  rsHeadXu       = 'Xu Lin';
  rsHeadMa       = 'Ma Rui';
  rsHeadWeber    = 'Anna Weber';
  rsHeadBraun    = 'Lukas Braun';
  rsHeadDubois   = 'Marie Dubois';
  rsHeadBecker   = 'Jonas Becker';
  rsHeadLaurent  = 'Camille Laurent';
  rsHeadTan      = 'Tan Wei Ming';
  rsHeadSato     = 'Sato Yuki';
  rsHeadJohnson  = 'Emma Johnson';
  rsHeadSmith    = 'Noah Smith';
  rsHeadSilva    = 'Lucas Silva';
  rsHeadWagner   = 'Sophie Wagner';
  rsHeadHoffmann = 'Felix Hoffmann';
  rsIdsGrouped   = 'Grouped by site — "Unit" is a plain column while grouped; the nodes keep their states';
  rsIdsUngrouped = 'Not grouped — the tree is back, every node as it was before';
  rsIdsStartOver = 'TreeExpandedLevels set again: every node starts as its level says, the departments collapsed';
  rsIdsCheckedFmt = 'OnNodeChecked: %s · %d teams ticked, %d staff in them';
  rsIdsChecksFmt  = 'TreeCheckBoxes = %s — the ticks stay while the boxes are hidden';
  rsTreeSubFmt    = 'TreeSubtotals = %s — the rows above the shops have no numbers of their own: Staff, Orders and Revenue are gagSum, Avg order and Opened gagCustom (OnAggregate)';
  rsGroupedInForm = 'Grouped by region — GroupIndex = 0 on the Region column, set in the form';
  { 分组页的数据。 }
  rsRepWang  = 'Wang Fang';
  rsRepLi    = 'Li Na';
  rsRepZhang = 'Zhang Wei';
  rsRepLiu   = 'Liu Yang';
  rsRepChen  = 'Chen Jie';
  rsRepYang  = 'Yang Min';
  rsRepZhao  = 'Zhao Lei';
  rsRepHuang = 'Huang Li';
  rsCustomerFmt = 'Customer %s';
  rsWeightedAvgFmt = 'avg %s';
  rsGroupedByRegion = 'Grouped by region — GroupByColumns([Region])';
  rsGroupedByRep    = 'Grouped by region, then by rep — each level has its own subtotals (and footers)';
  rsGroupedByDateFmt = 'Grouped by date — GroupInterval = %s on the Date column, no OnGetGroupKey needed';
  rsGroupDatesFmt   = 'GroupInterval = %s on the Date column — it regroups at once';
  rsGroupDatesIdleFmt = 'GroupInterval = %s on the Date column — press "By date" or drag Date into the band';
  rsGroupOptFmt     = 'StickyGroupRows = %s · ExportGroupRows = %s';
  rsGroupByAmount   = 'GroupSortColumn = Amount, GroupDirection = sdDescending: the largest Amount subtotal first · click a chip to flip';
  rsGroupByKey      = 'GroupSortColumn = -1: the groups follow their keys again';
  rsGroupCsvFmt     = 'Wrote %d lines to %s next to the program (ExportGroupRows = %s)';
  rsUngroupedNote   = 'Not grouped — the footer band at the bottom still totals every row';
  rsGroupLookFmt    = 'GroupFooters = %s · ShowGroupSubtotals = %s';
  rsGroupExpandedFmt  = 'Group expanded: %s  (OnGroupExpanded)';
  rsGroupCollapsedFmt = 'Group collapsed: %s  (OnGroupCollapsed)';
  rsGroupsChangedFmt  = '%d groups changed — OnGroupExpanded / OnGroupCollapsed fired once for each';
  rsNoGroupChanged    = 'Nothing changed — every group already was that way, so no event fired';
  rsPickProduct    = 'Choose product';
  rsPickProductFmt = 'Product for row %d (available: %s)';
  rsBtnCellFmt   = 'Button cell clicked: (col %d, row %d) — pressing then dragging off the button before releasing does not count';
  rsEditorKindOn = 'OnGetEditorKind is on: double-click "Region" — a settled order gets the picker, an unsettled one a plain text box. The per-cell event beats the kind declared on the column';
  rsCellROFmt = '(col %d, row %d) set read-only — one level finer than "whole column read-only"';
  rsCellRW    = 'This cell is editable again';
  rsSelModeNote = 'In whole-row/whole-column mode the focused cell still has its own background — you can see which cell the cursor is on';
  rsMerged    = 'Merged — note there are **no grid lines running through the inside** of the merged area, the outer edge still has them';
  rsNotMerged = 'Not merged: either you did not drag out a region, or these rows are not actually adjacent in the data (sorted / rows hidden) — merged into one block, they scatter on a different sort';
  rsUnmerged  = 'Unmerged (an existing background colour on the cells is not cleared by association)';
  rsCopiedNote = 'Copied — export follows **display order**, so what you copy after sorting/filtering is that block on screen';
  rsCutNote    = 'Cut (the content of read-only cells is not removed)';
  rsPastedGridFmt = 'Pasted — now %d rows x %d columns';
  rsFillMine    = 'Select a block, then drag the small square at its bottom-right corner downwards: the fill is mine now — weekday names instead of the built-in "repeat / continue the arithmetic run"';
  rsFillBuiltin = 'The built-in fill is back: drag the small square at the bottom-right corner of the selection downwards and it repeats the block, or continues an arithmetic run';
  rsAutoGrowOn  = 'On paste the table grows to fit · drag the small square at the bottom-right corner of the selection to fill downwards (Excel-style)';
  rsAutoGrowOff = 'Auto table growth is off — rows beyond the range are dropped (this is the old silent data-loss behaviour)';
  rsFillWroteFmt = 'OnFillCells wrote %d cell(s) itself — the control did not touch the data (untick the switch to get its built-in series back)';
  rsRowInserted = 'Inserted a row above the current row';
  rsRowDeleted  = 'Current row deleted';
  rsHidRowFmt   = 'Hid row %d — %d row(s) hidden in total. Clearing the filter will not bring it back';
  rsAllUnhidden = 'All unhidden';
  rsInsColFmt  = 'Inserted a column before column %d — Ctrl+Z can undo it';
  rsOneColLeft = 'Only one column left, will not delete';
  rsDelColFmt  = 'Deleted "%s" (width %d) — press Ctrl+Z and it comes back together with its width / title / editor kind / filter';
  rsLastCol    = 'Already the last column';
  rsColSwapped = 'This column swapped places with its right neighbour — swapping can be undone too';
  rsNothingUndo = 'Nothing left to undo';
  rsUndone      = 'Undone — background colour, row height and merge span come back with it';
  rsNothingRedo = 'Nothing left to redo';
  rsRedone      = 'Redone';
  rsExportedCsvFmt  = 'Exported %d rows to %s (display order: filtered-out rows do not appear)';
  rsExportedHtmlFmt = 'Exported HTML to %s';
  rsDrawCellTaken = 'OnDrawCell took the amount column over completely — the control still painted the background and the selection, the host only drew the content';
  rsHintAmountFmt = 'Amount %s (tax incl.)';
  rsHintNoDate    = 'This order is not scheduled yet';
  rsHintDateFmt   = 'Delivery date:%s';
  rsRightClickFmt  = 'Right-clicked at (col %d, row %d) — note the selection box on the left did not follow';
  rsHeaderClickFmt = 'Header click: column %d — the event fires first, the built-in sort proceeds as usual (the host rides along, it does not take over the default)';
  rsHeaderRClickFmt = 'Header right-click: column %d auto-fitted to its content width';
  rsColWidthFmt  = 'Column %d width set to %d — dragging fired %d Sizing events, release fires this single EndSize (the host uses it to save column-width preferences)';
  rsRowHeightFmt = 'Data row %d height set to %d (drag row height in the row-number gutter on the left)';
  rsCol0Pinned  = 'Column 0 is pinned — you cannot drag it, nor drag another column in front of it';
  rsColMovedFmt = 'Column moved: %d → %d';
  rsRowLockedFmt   = 'Row %d is locked and cannot be checked (but the cursor can still move over it)';
  rsRowCheckedFmt  = 'Row %d checked';
  rsRowUncheckedFmt = 'Row %d unchecked';
  rsClipComment  = '// from TTyStringGrid';
  rsClipCopyNote = 'The copied content had a comment line added by a hook — paste it into Notepad and look';
  rsPasteWroteFmt = 'This paste wrote %d cell(s) (changed cells are tinted)';
  rsPasteBlockFmt = 'OnClipboardPaste saw the whole block first: %d line(s), uppercased before the grid parsed it';
  rsFoundFmt      = 'Found — the cursor jumped to (col %d, row %d) and scrolled into view';
  rsNoMoreMatches = 'No more matches';
  rsReplacedFmt   = 'Replaced %d occurrence(s) (read-only cells are skipped automatically)';
  rsImportedCsv   = 'Imported — note that the first row''s note **contains a line break** but did not scramble the row count, and the comma did not split the field';
  rsAccentRestored   = 'Restored the theme''s own accent colour';
  rsChooseAccent     = 'Choose accent colour';
  rsAccentChangedFmt = 'Accent colour changed to %s(click again to restore)';
  rsSampleComment = 'This is a sample comment — hover the small triangle in the top-right to show it';
  rsPage7 = 'Page 7: comments/bold/display type all live in per-cell properties — after sorting and inserting rows they still follow the original record';
  rsCellsSwitchesFmt = 'tri-state=%s · formatting=%s · link column=%s · icon column=%s';
  rsCommentAtFmt   = 'In %s comment added';
  rsGotCommentFmt  = '(%d, %d) got a comment — a small triangle appears top-right, shown on hover; Ctrl+Z to undo';
  rsCommentCleared = 'Comment cleared — the small triangle disappears with it';
  rsBoldedFmt = '(%d, %d) bolded — per-cell font style, also on the undo stack';
  rsUnbolded  = 'Unbolded';
  rsDispTypeFmt = '(%d, %d) changed its display type — per-cell beats per-column and overrides the column-level declaration';
  rsCaseChanged = 'The case rule of the order-no. column changed — double-click into edit to see it';
  rsNoLenLimit  = 'The notes column has no length limit';
  rsMaxLenFmt   = 'The notes column allows up to %d characters';
  rsLinkClickFmt = 'Clicked link: %s (row %d) — in a real app this opens the detail';
  rsPage8 = 'Page 8: scrollbar tri-state, background image, focus/selection display, header wrap and grouping';
  rsHdrGroupOrder  = 'Order info';
  rsHdrGroupAmount = 'Amount & progress';
  rsHdrGroupKey    = 'Key & ownership';
  rsHdrGroupQty    = 'Qty / amount';
  rsViewSwitchesFmt = 'Header wrap=%s · auto row height=%s · grouping levels=%d';
  rsScrollbarNote = 'The scrollbar "hidden" only means it is not shown — the wheel, arrow keys and PageDown still reach the bottom';
  rsBackScopeNote = 'The range decides **which rectangle the image is fitted to** — the header band is repainted every frame, whatever is laid under it is invisible';
  rsLongTitle   = 'This is a very long column title used to demonstrate wrapping and auto height';
  rsHdrWrapHint = 'Also tick "header wrap" and "auto header height" to see the effect';
  rsPage9 = 'Page 9: export/import/stream round-trip/footer takeover · the summary band does count / average / sum / min / max — one aggregate per column';
  rsIoSwitchesFmt = 'Footer hook=%s · amount column takeover=%s';
  rsJsonHead        = 'JSON export (first 800 chars):';
  rsJsonExportedFmt = 'Exported %d bytes of JSON — keys are the column titles, only visible rows exported';
  rsHtmlHead        = 'HTML export (first 800 chars):';
  rsHtmlExportedFmt = 'Exported %d bytes of HTML';
  rsSelCsvHead    = 'Selection CSV:';
  rsSelExportedFmt = 'Exported %d rows x %d columns of the selection';
  rsStreamFmt     = 'Stream round trip: %d rows → %d bytes → %d rows';
  rsSelTextHead   = 'Selection text (tab-separated, clipboard untouched):';
  rsPasted2Lines  = 'Pasted 2 lines from a hardcoded text — via the same path as the clipboard';
  rsClearedRowsFmt = 'Cleared the content of %d row(s) — the whole batch counts as **one** undo record, one Ctrl+Z brings it back';
  rsClearedColFmt  = 'Cleared column %d — also a single undo record';
  rsImportFmt  = 'Import: %d rows → %d rows (%s, up to %s rows, %d note rows skipped)';
  rsImpAppend  = 'Append';
  rsImpReplace = 'Replace';
  rsImpAny     = 'any';
  rsRecalcNote = 'Recompute only the amount column — invalidating the whole table (InvalidateAggregates) is too blunt for this';
  rsFooterTotalFmt = 'Total ¥%s';
  rsHooksApplied = 'Hook switches applied — go operate the grid, this line will say what the hook intervened in';
  rsEnterFmt     = 'Enter: open the detail of row %d (Enter while editing still means "commit and move down", unchanged)';
  rsCtrlEnterFmt = 'Ctrl+Enter: row %d — a separate action, distinct from plain Enter';
  rsScrollHintFmt = 'Row %d / %d total';
  rsRow2NoEdit   = 'Row 2 is not editable — note its checkbox is still drawn as a checkbox, it just cannot be clicked';
  rsTypingFmt    = 'Typing at (%d, %d): "%s" — fired on every keystroke, not on commit';
  rsCommitVetoFmt = '(%d, %d) may not be cleared — the commit was vetoed, the cell still holds "%s"';
  rsCellEditedFmt = '(%d, %d):「%s」→「%s」';
  rsValidateRefusedFmt = 'Qty "%s" refused — a positive whole number is needed. Fix it, or press Esc to abandon';
  rsValidateOkFmt = 'Qty at (%d, %d) accepted: %s';
  rsValidateLeaveFmt = 'Qty "%s" is still invalid. Keep editing it? (No = discard and restore the old value)';
  rsInsertVetoed = 'Insertion vetoed — not a single row was inserted (in the plural version, if any row is vetoed the whole batch is skipped)';
  rsDeleteVetoed = 'Deletion vetoed';
  rsCol0NoCursor = 'The cursor cannot enter column 0 — the arrow keys skip straight over it';
  rsClickFmt    = 'Click (%d, %d)';
  rsDblClickFmt = 'Double-click (%d, %d) — in a real app this usually "opens the detail"';
  rsRatingFmt   = 'Rating changed to %d star(s) (row %d) — the star you click is the score, no editor pops up';
  rsRegionNoSort = 'The region column may not be sorted locally — in a real scenario this would become a server request';
  rsFilterValsMore = '(more on the server)';
  rsDrawEndNote = 'Row 1,000,000 — getting there cost nothing: no rows were ever built, the last screenful was simply asked for';
  rsDrawTopNote = 'Back at the top — TTyDrawGrid holds no cells at all, so there is nothing to reload';

const
  cRegionCount = 6;
  cProductCount = 5;
  cNoteCount = 4;
  cMarkColors: array[0..3] of string =
    ('#3B82F6', '#22C55E', '#F59E0B', '#EF4444');

  { 列索引 —— 用常量而不是散落的魔数,否则加一列就要满文件找 3、4、7。 }
  cOrderNo = 0; cRegion = 1; cProduct = 2; cQty = 3; cAmount = 4;
  cDate = 5;    cDone = 6;   cRate = 7;    cMark = 8; cNote = 9;
  { 只有「编辑与单元格类型」那一页才建的额外列 —— 每一列专门演示一种内建编辑器,
    否则 16 种编辑器里有好几种在示例里根本露不了面。 }
  cDiscount = 10; cProgress = 11; cETA = 12; cPin = 13;

function RegionName(AIndex: Integer): string;
begin
  case AIndex mod cRegionCount of
    0: Result := rsRegionE;
    1: Result := rsRegionN;
    2: Result := rsRegionS;
    3: Result := rsRegionSW;
    4: Result := rsRegionNE;
  else Result := rsRegionNW;
  end;
end;

function ProductName(AIndex: Integer): string;
begin
  case AIndex mod cProductCount of
    0: Result := rsProdHost;
    1: Result := rsProdStorage;
    2: Result := rsProdDb;
    3: Result := rsProdCdn;
  else Result := rsProdLb;
  end;
end;

function NoteText(AIndex: Integer): string;
begin
  case AIndex mod cNoteCount of
    0: Result := rsNoteSplit;
    1: Result := rsNoteContract;
    2: Result := rsNoteExpress;
  else Result := '';
  end;
end;

function AllRegionsCsv: string;
begin
  Result := rsRegionE + ',' + rsRegionN + ',' + rsRegionS + ','
          + rsRegionSW + ',' + rsRegionNE + ',' + rsRegionNW;
end;

{ ============ 宿主自定义编辑器 ============ }

function TNoteEditLink.CreateEditor(AParent: TWinControl;
  ACol, ARow: Integer): TWinControl;
begin
  FCtl := TTyEdit.Create(AParent);
  FCtl.Parent := AParent;
  FCtl.Controller := TTyStringGrid(AParent).Controller;
  Result := FCtl;
end;

procedure TNoteEditLink.SetBounds(const ARect: TRect);
begin
  { 故意比单元格宽一些 —— 长备注在窄列里也看得见自己在打什么。 }
  FCtl.BoundsRect := Rect(ARect.Left, ARect.Top,
    Max(ARect.Right, ARect.Left + 320), ARect.Bottom);
end;

function TNoteEditLink.GetValue: string;
begin
  Result := FCtl.Text;
end;

procedure TNoteEditLink.SetValue(const AValue: string);
begin
  FCtl.Text := AValue;
end;

procedure TNoteEditLink.FocusEditor;
begin
  if FCtl.CanFocus then FCtl.SetFocus;
end;

procedure TNoteEditLink.ReleaseEditor;
begin
  FreeAndNil(FCtl);
end;

{ ============ 公共:建列与灌数据 ============ }

procedure TMainForm.BuildOrderColumns(AGrid: TTyStringGrid; AWithNote: Boolean;
  AWithEditorCols: Boolean);

  function AddCol(const ACaption: string; AWidth: Integer;
    AAlign: TAlignment): TTyGridColumn;
  begin
    Result := AGrid.Header.Columns.Add as TTyGridColumn;
    Result.Text := ACaption;
    Result.Width := AWidth;
    Result.Alignment := AAlign;
  end;

begin
  AGrid.Header.Columns.BeginUpdate;
  try
    AddCol(rsColOrderNo, 108, taLeftJustify);
    AddCol(rsColRegion,    70, taLeftJustify);
    AddCol(rsColProduct,   100, taLeftJustify);
    { 数值列必须按**数值**排,否则会排出 '100' < '9'。这是列的属性,不是全表开关。 }
    AddCol(rsColQty,    70, taRightJustify).SortKind := gskNumber;
    AddCol(rsColAmount,    96, taRightJustify).SortKind := gskNumber;
    AddCol(rsColDate,    96, taLeftJustify).SortKind := gskDate;
    AddCol(rsColDone,  70, taCenter);
    AddCol(rsColRate,    86, taLeftJustify);
    AddCol(rsColMark,  76, taCenter);
    if AWithNote then AddCol(rsColNote, 300, taLeftJustify);
    if AWithEditorCols then
    begin
      AddCol(rsColDiscount, 70, taRightJustify).SortKind := gskNumber;
      AddCol(rsColProgress, 96, taLeftJustify).SortKind := gskNumber;
      AddCol(rsColETA,   80, taCenter);
      AddCol(rsColPin,   90, taLeftJustify);
    end;
  finally
    AGrid.Header.Columns.EndUpdate;
  end;
end;

procedure TMainForm.FillOrders(AGrid: TTyStringGrid; ACount: Integer;
  AWithNote: Boolean; AWithEditorCols: Boolean);
var
  r, qty: Integer;
  amount: Double;
begin
  { 批量灌数据必须锁住重画 —— 不锁的话每写一格就往 LCL 送一次失效,
    10 万行 x 9 列 = 90 万次,界面看起来就是死的。 }
  AGrid.BeginUpdate;
  try
  AGrid.RowCount := ACount;
  for r := 0 to ACount - 1 do
  begin
    qty := 1 + (r * 7) mod 40;
    { 每 9 行来一笔负数金额 —— 页 2 的条件着色要靠它才看得出效果。 }
    amount := qty * 128.5;
    if r mod 9 = 4 then amount := -amount;

    AGrid.Cells[cOrderNo, r] := Format('SO-2026%04d', [r + 1]);
    AGrid.Cells[cRegion,  r] := RegionName(r);
    AGrid.Cells[cProduct, r] := ProductName(r);
    AGrid.Cells[cQty,     r] := IntToStr(qty);
    AGrid.Cells[cAmount,  r] := Format('%.2f', [amount]);
    { 每 11 行留一个空日期 —— 页 3 的"空值排最前/最后"要靠它。 }
    if r mod 11 <> 3 then
      AGrid.Cells[cDate, r] := FormatDateTime('yyyy-mm-dd',
        EncodeDate(2026, 1 + r mod 12, 1 + r mod 28));
    if r mod 3 = 0 then AGrid.Cells[cDone, r] := '1';
    AGrid.Cells[cRate, r] := IntToStr(1 + r mod 5);
    AGrid.Cells[cMark, r] := cMarkColors[r mod Length(cMarkColors)];
    if AWithNote then AGrid.Cells[cNote, r] := NoteText(r);
    if AWithEditorCols then
    begin
      AGrid.Cells[cDiscount, r] := IntToStr(r mod 30);
      AGrid.Cells[cProgress, r] := IntToStr((r * 13) mod 101);
      AGrid.Cells[cETA,      r] := Format('%.2d:%.2d', [8 + r mod 10, (r * 7) mod 60]);
      AGrid.Cells[cPin,      r] := 'pw' + IntToStr(1000 + r);
    end;
  end;
  finally
    AGrid.EndUpdate;
  end;
end;

{ ============ 窗体 ============ }

procedure TMainForm.FormCreate(Sender: TObject);
var
  names: TStringArray;
  i: Integer;
begin
  TyRegisterBuiltinThemes;
  names := TyBuiltinThemeNames;
  for i := 0 to High(names) do
    ThemeCombo.Items.Add(names[i]);
  ThemeCombo.ItemIndex := ThemeCombo.Items.IndexOf('default');
  TyDefaultController.ThemeName := 'default';
  ApplyChromeTheme(TyDefaultController);

  FNoteLink := TNoteEditLink.Create;
  FBackBmp := nil;

  SetupBasic;
  SetupLook;
  SetupSort;
  SetupTree;
  SetupIds;
  SetupGroup;
  SetupEdit;
  SetupData;
  SetupEvents;
  SetupCells;
  SetupView;
  SetupIo;
  SetupDraw;

  Status(rsWelcome);
end;

function TMainForm.ActiveGrid: TTyStringGrid;
begin
  if Pages.ActivePage = PgLook then Result := GridLook
  else if Pages.ActivePage = PgSort then Result := GridSort
  else if Pages.ActivePage = PgTree then Result := GridTree
  else if Pages.ActivePage = PgIds then Result := GridIds
  else if Pages.ActivePage = PgGroup then Result := GridGroup
  else if Pages.ActivePage = PgEdit then Result := GridEdit
  else if Pages.ActivePage = PgData then Result := GridData
  else if Pages.ActivePage = PgEvents then Result := GridEvents
  else if Pages.ActivePage = PgCells then Result := GridCells
  else if Pages.ActivePage = PgView then Result := GridView
  else if Pages.ActivePage = PgIo then Result := GridIo
  else Result := GridBasic;
end;

procedure TMainForm.Status(const AText: string);
begin
  LblStatus.Caption := AText;
end;

{ 选区聚合就是给状态栏这句话准备的。挂在**每个**网格的 OnSelectionChanged 上 ——
  从前这行信息只在少数几个按钮里刷新,一点单元格就被别的文案覆盖掉,等于没有。 }
procedure TMainForm.ShowSelectionInfo;
var
  G: TTyStringGrid;
begin
  G := ActiveGrid;
  if G.SelectedCellCount > 1 then
    Status(Format(rsSelManyFmt,
      [G.Col, G.Row, G.RowCount, G.DisplayRowCount, G.StoredCellCount,
       G.SelectedCellCount, G.SelectionSum, G.SelectionAvg]))
  else
    Status(Format(rsSelOneFmt,
      [G.Col, G.Row, G.Cells[G.Col, G.Row], G.RowCount, G.DisplayRowCount,
       G.StoredCellCount]));
end;

procedure TMainForm.AnyGridSelectionChanged(Sender: TObject);
begin
  ShowSelectionInfo;
end;

{ ============ 页 1:基础与虚拟化 ============ }

procedure TMainForm.SetupBasic;
begin
  BuildOrderColumns(GridBasic, False);
  FillOrders(GridBasic, 200, False);
  GridBasic.SetColumnAggregate(cOrderNo, gagCount);
  GridBasic.SetColumnAggregate(cQty, gagSum);
  GridBasic.SetColumnAggregate(cAmount, gagSum);
end;

procedure TMainForm.BtnRows1WClick(Sender: TObject);
begin
  GridBasic.OnGetCellText := nil;   { 摘掉虚拟数据源 }
  FillOrders(GridBasic, 10000, False);
  Status(rs10kRows);
end;

procedure TMainForm.BtnRows10WClick(Sender: TObject);
begin
  GridBasic.OnGetCellText := nil;   { 摘掉虚拟数据源 }
  FillOrders(GridBasic, 100000, False);
  Status(rs100kRows);
end;

{ 一百万行:**一格都不写**,内容由 OnGetCellText 按需生成。

  这才是虚拟化的正题:表里有数据、"已存格数"仍是 0、滚动照样瞬时。
  从前这里是 ClearCells + 拉大 RowCount —— 技术上没错(确实证明了稀疏存储),
  但用户看到的是一张**空表**,只会读成"表格被清空了"。
  空白证明不了任何东西,能滚的百万行数据才能。 }
procedure TMainForm.VirtualCellText(Sender: TObject; ACol, ARow: Integer;
  var AText: string);
var
  qty: Integer;
begin
  qty := 1 + (ARow * 7) mod 40;
  case ACol of
    cOrderNo: AText := Format('SO-2026%06d', [ARow + 1]);
    cRegion:  AText := RegionName(ARow);
    cProduct: AText := ProductName(ARow);
    cQty:     AText := IntToStr(qty);
    cAmount:  AText := Format('%.2f', [qty * 128.5]);
    cDate:    AText := FormatDateTime('yyyy-mm-dd',
                EncodeDate(2026, 1 + ARow mod 12, 1 + ARow mod 28));
    cDone:    if ARow mod 3 = 0 then AText := '1' else AText := '';
    cRate:    AText := IntToStr(1 + ARow mod 5);
    cMark:    AText := cMarkColors[ARow mod Length(cMarkColors)];
  else
    AText := '';
  end;
end;

procedure TMainForm.BtnRows100WClick(Sender: TObject);
begin
  GridBasic.ClearCells;
  { 挂上虚拟数据源。GetCellText 先问事件,事件给空串才回落到自带存储 ——
    所以挂着它的时候不要再往里写格子(下面几个按钮会先摘掉它)。 }
  GridBasic.OnGetCellText := @VirtualCellText;
  GridBasic.RowCount := 1000000;
  GridBasic.MoveCursor(0, 0);
  Status(rs1MRows);
end;

procedure TMainForm.BtnRowsResetClick(Sender: TObject);
begin
  GridBasic.OnGetCellText := nil;   { 摘掉虚拟数据源,回到自带存储 }
  GridBasic.ClearCells;
  FillOrders(GridBasic, 200, False);
  GridBasic.MoveCursor(0, 0);
  Status(rsRestored200);
end;

{ 跳转:MoveCursor 之后显式 ScrollIntoView。横向滚动会**跳过冻结列**。 }
procedure TMainForm.BtnGotoClick(Sender: TObject);
begin
  GridBasic.OnGetCellText := nil;   { 摘掉虚拟数据源 }
  if GridBasic.RowCount < 5001 then FillOrders(GridBasic, 10000, False);
  GridBasic.MoveCursor(2, 5000);
  GridBasic.ScrollIntoView(2, 5000);
  Status(rsJumped);
end;

procedure TMainForm.ChkBasicChange(Sender: TObject);
begin
  if ChkFrozenCols.Checked then GridBasic.FixedCols := 2
  else GridBasic.FixedCols := 0;
  if ChkFixedRow.Checked then GridBasic.FixedRows := 1
  else GridBasic.FixedRows := 0;
  { 「行号槽」= 那条槽 + 槽里的数字。两件事在控件上是分开的两个属性:
    ShowIndicator 只铺出那条槽,不打开 ShowRowNumbers 的话它是一条空白带。 }
  GridBasic.ShowIndicator := ChkIndicator.Checked;
  GridBasic.ShowRowNumbers := ChkIndicator.Checked;
  GridBasic.ShowFooter := ChkFooter.Checked;
end;

{ ============ 页 2:外观 ============ }

procedure TMainForm.SetupLook;
var
  icf: TTyIconFont;
  coll: TTyImageCollection;
  imgs: TTyVirtualImageList;
  b: TBGRABitmap;
begin
  BuildOrderColumns(GridLook, True);
  FillOrders(GridLook, 60, True);
  GridLook.OnGetCellWordWrap := @LookGetCellWordWrap;

  { 列头图标要有**图标来源**才画得出来 —— 列上的 ImageIndex 只是"用第几个",
    网格的 Images 为 nil 时它是天然无效的(勾了没反应就是这么来的)。
    这里从图标字体渲一个符号进图像集合,再挂成虚拟图像列表。 }
  icf := TTyIconFont.Create(Self);
  icf.FontFamily := 'Segoe UI Symbol';
  coll := TTyImageCollection.Create(Self);
  imgs := TTyVirtualImageList.Create(Self);
  imgs.Collection := coll;
  icf.MapGlyph('money', $00A5);                 { ¥ }
  b := icf.RenderGlyph('money', 32, TyRGB(180, 83, 9));
  try
    coll.AddBitmap('money', b);
  finally
    b.Free;
  end;
  imgs.Names.Add('money');
  GridLook.Images := imgs;

  { 行号槽只铺底不画号 —— 得显式打开。两件事是分开的:
    ShowIndicator 是那条槽,ShowRowNumbers 才是槽里的数字。 }
  GridLook.ShowIndicator := True;
  GridLook.ShowRowNumbers := True;
end;

procedure TMainForm.ChkLookChange(Sender: TObject);
begin
  GridLook.AlternateRows := ChkZebra.Checked;
  GridLook.WordWrap := ChkWordWrap.Checked;

  { 钩子按需挂/摘 —— 没挂时整个逐格遍历直接跳过,是零成本的。 }
  if ChkCondColor.Checked then GridLook.OnGetCellStyle := @LookGetCellStyle
  else GridLook.OnGetCellStyle := nil;

  if ChkCellBorder.Checked then GridLook.OnGetCellBorder := @LookGetCellBorder
  else GridLook.OnGetCellBorder := nil;

  if ChkHdrHilite.Checked then GridLook.OnGetHeaderStyle := @LookGetHeaderStyle
  else GridLook.OnGetHeaderStyle := nil;

  if ChkHdrIcons.Checked then
    TTyColumn(GridLook.Header.Columns.Items[cAmount]).ImageIndex := 0
  else
    TTyColumn(GridLook.Header.Columns.Items[cAmount]).ImageIndex := -1;

  GridLook.Invalidate;
end;

procedure TMainForm.ChkCellHoverChange(Sender: TObject);
begin
  if ChkCellHover.Checked then
    GridLook.StyleOverride := '--grid-hover: cell'
  else
    GridLook.StyleOverride := '--grid-hover: none';
end;

procedure TMainForm.CbLinesChange(Sender: TObject);
begin
  case CbLines.ItemIndex of
    0: GridLook.GridLineStyle := glsNone;
    1: GridLook.GridLineStyle := glsHorizontal;
    2: GridLook.GridLineStyle := glsVertical;
  else GridLook.GridLineStyle := glsBoth;
  end;
end;

{ 线加粗时**列宽不变** —— 线压在边界上、两侧各占一半,只是单元格内容相应内缩。
  盯住某一列的右边缘就能验证这一点。 }
procedure TMainForm.SpLineWidthChange(Sender: TObject);
begin
  GridLook.GridLineWidth := SpLineWidth.Value;
end;

{ 对**整个选区**生效 —— 选了多格却只染一格,是把用户的选择丢掉了。

  这里从前是自己写的双重循环。它遍历得没错(走显示序、寻址用数据行,
  所以排序筛选之后颜色跟着数据走),但**漏了事务** ——
  涂一片之后按 Ctrl+Z 是一格一格退的。
  遍历选区这件事本来就该由控件收口(只读那半边早就收口了),
  现在写这半边也有了:`SetSelectionColor` 内部包事务,一次涂色一次撤销。 }
function TMainForm.ColorSelectedCells(AColor: TTyColor): Integer;
begin
  Result := GridLook.SetSelectionColor(AColor);
end;

procedure TMainForm.BtnCellColorClick(Sender: TObject);
var
  c: TTyColor;
begin
  c := TyRGB(255, 236, 179);
  if TySelectColor(rsPickCellColor, c) then
    Status(Format(rsCellsColoredFmt, [ColorSelectedCells(c)]));
end;

procedure TMainForm.BtnCellUncolorClick(Sender: TObject);
begin
  Status(Format(rsCellsUncoloredFmt, [ColorSelectedCells(0)]));
end;

procedure TMainForm.BtnRowColorClick(Sender: TObject);
begin
  GridLook.SetRowColor(GridLook.Row, TyRGB(209, 250, 229));
  Status(Format(rsRowColoredFmt, [GridLook.Row]));
end;

procedure TMainForm.BtnAutoFitRowsClick(Sender: TObject);
begin
  if not GridLook.WordWrap then
  begin
    Status(rsNeedWrapFirst);
    Exit;
  end;
  GridLook.AutoFitRows;
  Status(rsRowsAutoFit);
end;

procedure TMainForm.BtnResetRowsClick(Sender: TObject);
var
  i: Integer;
begin
  { 赋 <= 0 表示"清掉显式行高、回到默认",不是"行高为 0"。
    包进 BeginUpdate/EndUpdate —— 行高是可撤销的,一次"恢复"就该是一次
    Ctrl+Z 退回去,而不是一行一行退。宿主写批量循环时都要记得这一层。 }
  GridLook.BeginUpdate;
  try
    for i := 0 to GridLook.RowCount - 1 do
      GridLook.RowHeights[i] := 0;
  finally
    GridLook.EndUpdate;
  end;
  Status(rsRowHeightReset);
end;

{ 条件着色:负数金额标红加粗、空日期那行标黄。
  ARow 是**数据行**,所以排序之后着色仍然跟着同一条记录走。 }
procedure TMainForm.LookGetCellStyle(Sender: TObject; ACol, ARow: Integer;
  var ABackground: TTyFill; var ATextColor: TTyColor;
  var AFontName: string; var AFontSize, AFontWeight: Integer;
  var AHAlign: TAlignment; var AVAlign: TTextLayout);
begin
  if (ACol = cAmount) and (StrToFloatDef(GridLook.Cells[cAmount, ARow], 0) < 0) then
  begin
    ABackground.Kind := tfkSolid;
    ABackground.Color := TyRGB(254, 226, 226);
    ATextColor := TyRGB(185, 28, 28);
    AFontWeight := 700;
  end
  else if GridLook.Cells[cDate, ARow] = '' then
  begin
    ABackground.Kind := tfkSolid;
    ABackground.Color := TyRGB(254, 249, 195);
  end;
end;

{ 逐格边框:每 10 行画一条加粗的分隔上边线,做出"小计行"的观感。
  四支笔各自可开可关,所以这里只开 Top。 }
procedure TMainForm.LookGetCellBorder(Sender: TObject; ACol, ARow: Integer;
  var ABorders: TTyGridCellBorders);
begin
  if (ARow > 0) and (ARow mod 10 = 0) then
  begin
    ABorders.Top := True;
    ABorders.Width := 2;
    ABorders.Color := TyRGB(59, 130, 246);
  end;
end;

{ 表头自绘:当前排序列高亮。点不同列头排序,高亮跟着走。 }
procedure TMainForm.LookGetHeaderStyle(Sender: TObject; ACol: Integer;
  var ABackground: TTyFill; var ATextColor: TTyColor;
  var AFontName: string; var AFontSize, AFontWeight: Integer);
begin
  if ACol = GridLook.Header.SortColumn then
  begin
    ABackground.Kind := tfkSolid;
    ABackground.Color := TyRGB(219, 234, 254);
    AFontWeight := 700;
  end;
end;

{ 只让「备注」列换行,其余列保持单行 + 省略号。 }
procedure TMainForm.LookGetCellWordWrap(Sender: TObject; ACol, ARow: Integer;
  var AWordWrap: Boolean);
begin
  AWordWrap := ChkWordWrap.Checked and (ACol = cNote);
end;

{ ============ 页 3:排序 · 筛选 · 分组 ============ }

procedure TMainForm.SetupSort;
begin
  BuildOrderColumns(GridSort, False);
  FillOrders(GridSort, 120, False);
  GridSort.SetColumnAggregate(cOrderNo, gagCount);
  GridSort.SetColumnAggregate(cAmount, gagSum);
  CbFilterChange(nil);
end;

procedure TMainForm.BtnSortQtyClick(Sender: TObject);
begin
  GridSort.SortByColumn(cQty, sdAscending);
  Status(rsSortQtyAsc);
end;

procedure TMainForm.BtnSortQtyDClick(Sender: TObject);
begin
  GridSort.SortByColumn(cQty, sdDescending);
  Status(rsSortQtyDesc);
end;

{ 追加次级排序列:数量相同的行,再按大区排。表头会出现 1 / 2 的顺位徽标。 }
procedure TMainForm.BtnSortAddClick(Sender: TObject);
begin
  if GridSort.SortColumnCount = 0 then GridSort.SortByColumn(cQty, sdAscending);
  GridSort.AddSortColumn(cRegion, sdAscending);
  Status(Format(rsSortAddedFmt, [GridSort.SortColumnCount]));
end;

procedure TMainForm.BtnSortClearClick(Sender: TObject);
begin
  GridSort.ClearSortColumns;
  Status(rsSortCleared);
end;

procedure TMainForm.ChkSortChange(Sender: TObject);
begin
  if ChkBlanksFirst.Checked then GridSort.BlanksPosition := gbpFirst
  else GridSort.BlanksPosition := gbpLast;
  GridSort.SortIgnoreCase := not ChkCaseSens.Checked;
  { 重排一次让改动立刻可见。 }
  if GridSort.SortColumn >= 0 then
    GridSort.SortByColumn(GridSort.SortColumn, sdAscending);
  Status(rsNullPosNote);
end;

procedure TMainForm.CbFilterChange(Sender: TObject);
var
  op: TTyGridFilterOp;
begin
  case CbFilterOp.ItemIndex of
    1: op := gfoEquals;
    2: op := gfoNotEquals;
    3: op := gfoStartsWith;
    4: op := gfoEndsWith;
    5: op := gfoGreater;
    6: op := gfoGreaterEqual;
    7: op := gfoLess;
    8: op := gfoLessEqual;
  else op := gfoContains;
  end;
  GridSort.ClearFilters;
  GridSort.SetColumnFilterEx(CbFilterCol.ItemIndex, op, EdFilterVal.Text);
  Status(Format(rsFilteredFmt, [GridSort.FilteredRowCount, GridSort.RowCount]));
end;

procedure TMainForm.BtnFilterClearClick(Sender: TObject);
begin
  GridSort.ClearFilters;
  EdFilterVal.Text := '';
  Status(rsFilterCleared);
end;

{ 物理排序:点列头时真的把数据换位置(像 Excel)。排完显示序就等于数据序,
  于是"排过序就不许合并 / 不许拖行"那几条限制自动解除。
  有筛选/分组/虚拟源时控件会自动退回普通排序 —— 那时搬数据会损坏数据。 }
procedure TMainForm.ChkPhysicalSortChange(Sender: TObject);
begin
  if ChkPhysicalSort.Checked then
  begin
    GridSort.SortMode := gsmData;
    Status(rsPhysicalOn);
  end
  else
  begin
    GridSort.SortMode := gsmDisplay;
    Status(rsPhysicalOff);
  end;
end;

{ 版式持久化:列宽 / 列序 / 可见性 / 排序键 / 冻结数存成一个字符串。
  存哪儿由宿主决定 —— 这里就放个字段,真实工程里进注册表或配置文件。
  **不含行高与筛选**:行高更贴近数据(百万行的表存成一个字符串不是"版式"),
  筛选是"我此刻想看什么"而不是"我把表调成什么样"。 }
procedure TMainForm.BtnSaveLayoutClick(Sender: TObject);
begin
  FSavedLayout := GridBasic.SaveLayoutToString;
  Status(rsLayoutSaved);
end;

procedure TMainForm.BtnLoadLayoutClick(Sender: TObject);
begin
  if FSavedLayout = '' then
  begin
    Status(rsLayoutNone);
    Exit;
  end;
  { 读回来是**全有或全无**:整串先校验完才动控件。
    半套版式(列宽还原了、列序没还原)比完全不还原更难排查。 }
  if GridBasic.LoadLayoutFromString(FSavedLayout) then
    Status(rsLayoutRestored)
  else
    Status(rsLayoutBad);
end;

{ 拖行之前问一句。返回 False 就否决这一次移动。 }
procedure TMainForm.HandleRowMoveVeto(Sender: TObject; AFrom, ATo: Integer;
  var AAllow: Boolean);
begin
  AAllow := ATo > 0;
  if not AAllow then
    Status(Format(rsRowMoveVetoFmt, [AFrom]));
end;

{ 编辑器建好之后、交回调用方之前触发,拿到的是**真正那个控件**。
  想改字体 / 限长 / 颜色都来得及,不必为了一点微调去写整个 OnCreateEditLink。 }
procedure TMainForm.HandleEditorProp(Sender: TObject; ACol, ARow: Integer;
  AEditor: TControl);
begin
  { Any edit: the grid also builds calc and mask editors, which are TTyCustomEdit
    descendants but not TTyEdit ones. }
  if AEditor is TTyCustomEdit then
  begin
    TTyCustomEdit(AEditor).Font.Color := clRed;
    Status(Format(rsEditorPropFmt, [ACol, ARow]));
  end;
end;

{ 内嵌筛选行:列头下面一条带,每列一个输入位。
  语法走 TyGridParseFilterExpr —— `>1000`、`<=5`、`<>华东`、`300..600`,
  `;` 分隔的多个条件之间是 OR。输入即筛(防抖),回车立刻生效,Esc 放弃。 }
procedure TMainForm.ChkFilterRowChange(Sender: TObject);
begin
  GridSort.ShowFilterRow := ChkFilterRow.Checked;
  if ChkFilterRow.Checked then
    Status(rsFilterRowOn)
  else
    Status(rsFilterRowOff);
end;

{ ============ 树形列 ============ }

const
  { 树形列页的列 }
  ctName = 0; ctStaff = 1; ctOrders = 2; ctRevenue = 3; ctAvg = 4; ctOpened = 5;

{ 数据是一棵四层的树:大区 › 国家 › 城市 › 门店。只有门店有自己的数,上面三层的格子
  空着,画出来的是 TreeSubtotals 加出来的数(各列的 Aggregate 在 umain.lfm 里,
  均单价和开业日期见 GridTreeAggregate)。层级记在 FTreeLevels 里,按**数据行**下标 ——
  点列头排序只改显示序,数据行不动,所以 OnGetNodeLevel 一直答得对。
  树的形状、线和展开符号全在 umain.lfm 里(TreeColumn、TreeIndent、StyleOverride)。 }
procedure TMainForm.SetupTree;
var
  rows, seed: Integer;

  procedure Node(ALevel: Integer; const AName: string);
  begin
    GridTree.Cells[ctName, rows] := AName;
    FTreeLevels[rows] := ALevel;
    Inc(rows);
  end;

  procedure Shop(const ACity: string; ANo: Integer);
  var
    orders: Integer;
    revenue: Double;
  begin
    Inc(seed);
    Node(3, Format(rsTreeShopFmt, [ACity, ANo]));
    orders := 300 + (seed * 137) mod 900;
    revenue := orders * (38 + (seed * 13) mod 40);
    GridTree.Cells[ctStaff, rows - 1] := IntToStr(6 + (seed * 7) mod 15);
    GridTree.Cells[ctOrders, rows - 1] := IntToStr(orders);
    GridTree.Cells[ctRevenue, rows - 1] := Format('%.0f', [revenue]);
    GridTree.Cells[ctAvg, rows - 1] := Format('%.2f', [revenue / orders]);
    GridTree.Cells[ctOpened, rows - 1] := FormatDateTime('yyyy-mm-dd',
      EncodeDate(2014 + (seed * 3) mod 11, 1 + (seed * 5) mod 12, 1 + (seed * 11) mod 28));
  end;

  procedure City(const AName: string; AShops: Integer);
  var
    n: Integer;
  begin
    Node(2, AName);
    for n := 1 to AShops do Shop(AName, n);
  end;

begin
  GridTree.BeginUpdate;
  try
    GridTree.RowCount := 64;
    SetLength(FTreeLevels, 64);
    rows := 0;
    seed := 0;
    Node(0, rsTreeApac);
      Node(1, rsTreeChina);
        City(rsTreeShanghai, 3); City(rsTreeBeijing, 2); City(rsTreeShenzhen, 2);
      Node(1, rsTreeJapan);
        City(rsTreeTokyo, 2); City(rsTreeOsaka, 1);
      Node(1, rsTreeSingapore);
        City(rsTreeSingaporeCity, 2);
    Node(0, rsTreeEurope);
      Node(1, rsTreeGermany);
        City(rsTreeBerlin, 2); City(rsTreeMunich, 1);
      Node(1, rsTreeFrance);
        City(rsTreeParis, 2); City(rsTreeLyon, 1);
      Node(1, rsTreeUK);
        City(rsTreeLondon, 2); City(rsTreeManchester, 1);
    Node(0, rsTreeAmericas);
      Node(1, rsTreeUSA);
        City(rsTreeNewYork, 2); City(rsTreeSeattle, 1); City(rsTreeChicago, 1);
      Node(1, rsTreeCanada);
        City(rsTreeToronto, 1); City(rsTreeVancouver, 1);
      Node(1, rsTreeBrazil);
        City(rsTreeSaoPaulo, 2);
    GridTree.RowCount := rows;
    SetLength(FTreeLevels, rows);
  finally
    GridTree.EndUpdate;
  end;
  { The levels live outside the grid: after changing them, say so. }
  GridTree.TreeChanged;
  TreeLookChange(nil);
  ChkTreeFilterChange(nil);
end;

{ 四个开关只做一件事:把 --grid-tree-* 令牌写进这个表格的 StyleOverride。
  TreeLines、TreeExpander、ShowTreeRoot 这几个属性写的也是这几条令牌(见「按编号建树」页);
  线是实线、点线还是虚线只有令牌。 }
procedure TMainForm.TreeLookChange(Sender: TObject);
const
  cLines: array[0..2] of string = ('none', 'guides', 'classic');
  cStyles: array[0..2] of string = ('solid', 'dotted', 'dashed');
  cMarks: array[0..1] of string = ('chevron', 'plus-minus');
var
  css: string;
begin
  if csLoading in ComponentState then Exit;   { the .lfm's ItemIndex fires this early }
  css := Format('--grid-tree-lines: %s; --grid-tree-lines-style: %s; ' +
    '--grid-tree-expander: %s; --grid-tree-root: %d',
    [cLines[EnsureRange(CbTreeLines.ItemIndex, 0, 2)],
     cStyles[EnsureRange(CbTreeStyle.ItemIndex, 0, 2)],
     cMarks[EnsureRange(CbTreeMark.ItemIndex, 0, 1)],
     Ord(ChkTreeRoot.Checked)]);
  GridTree.StyleOverride := css;
  LblTreeCss.Caption := 'GridTree.StyleOverride := ''' + css + ''';';
end;

procedure TMainForm.ChkTreeFilterChange(Sender: TObject);
begin
  if csLoading in ComponentState then Exit;
  GridTree.ShowFilterRow := ChkTreeFilter.Checked;
  if Sender = nil then Exit;
  if ChkTreeFilter.Checked then
    Status(rsTreeFilterOn)
  else
    Status(rsTreeFilterOff);
end;

procedure TMainForm.CbTreeSubChange(Sender: TObject);
begin
  if csLoading in ComponentState then Exit;
  GridTree.TreeSubtotals := TTyGridTreeSubtotals(EnsureRange(CbTreeSub.ItemIndex, 0, 2));
  Status(Format(rsTreeSubFmt, [CbTreeSub.Items[CbTreeSub.ItemIndex]]));
end;

{ 「均单价」和「开业」是 gagCustom:父行的均单价是营收合计除以订单合计(不能把各店的
  均单价相加或平均),开业取最早的日期。ARows 是这个父节点下面要算的那些行 —— 中间几级
  父行也在里面,它们的格子是空的,不影响结果。日期存成 yyyy-mm-dd,按文字比较就是按日期比较。 }
procedure TMainForm.GridTreeAggregate(Sender: TObject; ACol, AGroupIndex: Integer;
  const ARows: array of Integer; var AValue: Double; var AText: string);
var
  i: Integer;
  orders, revenue: Double;
  d, first: string;
begin
  case ACol of
    ctAvg:
      begin
        orders := 0;
        revenue := 0;
        for i := 0 to High(ARows) do
        begin
          orders := orders + StrToFloatDef(GridTree.Cells[ctOrders, ARows[i]], 0);
          revenue := revenue + StrToFloatDef(GridTree.Cells[ctRevenue, ARows[i]], 0);
        end;
        if orders > 0 then AValue := revenue / orders else AValue := 0;
        AText := FormatFloat('0.00', AValue);
      end;
    ctOpened:
      begin
        first := '';
        for i := 0 to High(ARows) do
        begin
          d := GridTree.Cells[ctOpened, ARows[i]];
          if (d <> '') and ((first = '') or (d < first)) then first := d;
        end;
        AText := first;
      end;
  end;
end;

{ 树是宿主的:控件问一行在第几层,其余(父行、孩子数、线怎么连)它自己从层级推出来。 }
procedure TMainForm.GridTreeGetNodeLevel(Sender: TObject; ARow: Integer;
  var ALevel: Integer);
begin
  if (ARow >= 0) and (ARow <= High(FTreeLevels)) then ALevel := FTreeLevels[ARow];
end;

procedure TMainForm.GridTreeNodeExpanded(Sender: TObject; ARow: Integer);
begin
  Inc(FTreeEvents);
  FTreeLastNode := GridTree.Cells[ctName, ARow];
  LblTreeEvent.Caption := Format(rsNodeExpandedFmt, [FTreeLastNode]);
end;

procedure TMainForm.GridTreeNodeCollapsed(Sender: TObject; ARow: Integer);
begin
  Inc(FTreeEvents);
  FTreeLastNode := GridTree.Cells[ctName, ARow];
  LblTreeEvent.Caption := Format(rsNodeCollapsedFmt, [FTreeLastNode]);
end;

{ 一次调用改了好几个节点:每个节点各有一次事件,这里报个总数。 }
procedure TMainForm.ReportTreeBatch;
begin
  if FTreeEvents = 0 then
    LblTreeEvent.Caption := rsNoNodeChanged
  else if FTreeEvents > 1 then
    LblTreeEvent.Caption := Format(rsNodesChangedFmt, [FTreeEvents, FTreeLastNode]);
end;

procedure TMainForm.BtnTreeExpandClick(Sender: TObject);
begin
  FTreeEvents := 0;
  GridTree.ExpandAllNodes;
  ReportTreeBatch;
end;

procedure TMainForm.BtnTreeCollapseClick(Sender: TObject);
begin
  FTreeEvents := 0;
  GridTree.CollapseAllNodes;
  ReportTreeBatch;
end;

{ 三个按钮共用:Tag 是要露出来的那一层(1 国家、2 城市、3 门店)。
  ExpandNodesToLevel(n):第 n 层以上的节点展开,其余折叠。 }
procedure TMainForm.BtnTreeLevelClick(Sender: TObject);
begin
  FTreeEvents := 0;
  GridTree.ExpandNodesToLevel((Sender as TComponent).Tag);
  ReportTreeBatch;
end;

{ ============ 按编号建树 ============ }

const
  { 按编号建树页的列 }
  ciId = 0; ciParent = 1; ciUnit = 2; ciSite = 3; ciHead = 4; ciStaff = 5; ciBudget = 6;

{ 一张组织表:集团 › 事业部 › 部门 › 小组,四层。每行带自己的编号和上级的编号,
  行的先后故意打乱 —— 表格按 TreeKeyColumn / TreeParentColumn(都在 umain.lfm 里)
  自己排成树,不用 OnGetNodeLevel。TreeExpandedLevels = 2 也在 umain.lfm 里:
  部门一开始是折起来的。这里只灌数据。 }
procedure TMainForm.SetupIds;
var
  r: Integer;

  procedure Add(AId, AParent: Integer; const AUnit, ASite, AHead: string;
    AStaff, ABudget: Integer);
  begin
    GridIds.Cells[ciId, r] := IntToStr(AId);
    if AParent > 0 then GridIds.Cells[ciParent, r] := IntToStr(AParent)
    else GridIds.Cells[ciParent, r] := '';      { 空的上级编号:根 }
    GridIds.Cells[ciUnit, r] := AUnit;
    GridIds.Cells[ciSite, r] := ASite;
    GridIds.Cells[ciHead, r] := AHead;
    GridIds.Cells[ciStaff, r] := IntToStr(AStaff);
    GridIds.Cells[ciBudget, r] := IntToStr(ABudget);
    Inc(r);
  end;

begin
  GridIds.BeginUpdate;
  try
    GridIds.RowCount := 24;
    r := 0;
    Add(20,  1,  rsOrgSales,       rsTreeBerlin,    rsHeadBraun,    5,  640);
    Add(212, 21, rsOrgFrance,      rsTreeParis,     rsHeadLaurent,  7,  430);
    Add(121, 12, rsOrgDesktop,     rsTreeShanghai,  rsRepLiu,       14, 980);
    Add(31,  30, rsOrgFinance,     rsTreeShanghai,  rsHeadXu,       6,  300);
    Add(222, 22, rsOrgJapan,       rsTreeTokyo,     rsHeadSato,     6,  470);
    Add(11,  10, rsOrgDesign,      rsTreeShanghai,  rsRepChen,      4,  240);
    Add(232, 23, rsOrgLatAm,       rsTreeSaoPaulo,  rsHeadSilva,    5,  280);
    Add(321, 32, rsOrgRecruiting,  rsTreeBerlin,    rsHeadHoffmann, 4,  150);
    Add(22,  20, rsOrgAsiaPacific, rsTreeSingapore, rsHeadTan,      3,  200);
    Add(112, 11, rsOrgResearch,    rsTreeBerlin,    rsHeadWeber,    5,  220);
    Add(30,  1,  rsOrgOperations,  rsTreeShanghai,  rsHeadGao,      4,  380);
    Add(1,   0,  rsOrgAster,       rsTreeShanghai,  rsRepWang,      12, 3200);
    Add(122, 12, rsOrgMobile,      rsTreeShenzhen,  rsRepZhao,      11, 760);
    Add(211, 21, rsOrgDach,        rsTreeBerlin,    rsHeadBecker,   9,  520);
    Add(10,  1,  rsOrgProducts,    rsTreeShanghai,  rsRepLi,        6,  860);
    Add(231, 23, rsOrgNorthAm,     rsTreeNewYork,   rsHeadSmith,    10, 610);
    Add(322, 32, rsOrgLearning,    rsTreeShanghai,  rsHeadMa,       3,  120);
    Add(12,  10, rsOrgEngineering, rsTreeShanghai,  rsRepZhang,     5,  420);
    Add(221, 22, rsOrgChina,       rsTreeShanghai,  rsHeadSun,      12, 690);
    Add(111, 11, rsOrgVisual,      rsTreeShanghai,  rsRepYang,      7,  310);
    Add(23,  20, rsOrgAmericas,    rsTreeNewYork,   rsHeadJohnson,  3,  190);
    Add(32,  30, rsOrgPeople,      rsTreeBerlin,    rsHeadWagner,   5,  260);
    Add(123, 12, rsOrgQuality,     rsTreeShenzhen,  rsRepHuang,     8,  410);
    Add(21,  20, rsOrgEurope,      rsTreeBerlin,    rsHeadDubois,   3,  180);
  finally
    GridIds.EndUpdate;
  end;
end;

{ 四个开关对应四个 published 属性。每个属性只是这个表格 StyleOverride 里一条
  --grid-tree-* 令牌的视图:设它就是写那条令牌,窗体文件里也只存 StyleOverride。 }
procedure TMainForm.IdsLookChange(Sender: TObject);
begin
  if csLoading in ComponentState then Exit;   { the .lfm's ItemIndex fires this early }
  GridIds.TreeLines := TTyGridTreeLines(EnsureRange(CbIdsLines.ItemIndex, 0, 3));
  GridIds.TreeExpander := TTyGridTreeExpander(EnsureRange(CbIdsMark.ItemIndex, 0, 2));
  GridIds.ShowTreeButtons := ChkIdsButtons.Checked;
  GridIds.ShowTreeRoot := ChkIdsRoot.Checked;
  LblIdsEvent.Caption := 'GridIds.StyleOverride = ''' + GridIds.StyleOverride + '''';
end;

{ 分组和树形列可以都设,同一时间只有分组起作用:分组期间「单位」列是普通列,
  每一行都显示;节点的折叠状态留着,取消分组后树照原样回来。 }
procedure TMainForm.ChkIdsGroupChange(Sender: TObject);
begin
  if csLoading in ComponentState then Exit;
  if ChkIdsGroup.Checked then
  begin
    TTyGridColumn(GridIds.Header.Columns.Items[ciSite]).GroupIndex := 0;
    LblIdsEvent.Caption := rsIdsGrouped;
  end
  else
  begin
    TTyGridColumn(GridIds.Header.Columns.Items[ciSite]).GroupIndex := -1;
    LblIdsEvent.Caption := rsIdsUngrouped;
  end;
end;

procedure TMainForm.BtnIdsExpandClick(Sender: TObject);
begin
  GridIds.ExpandAllNodes;
end;

procedure TMainForm.BtnIdsCollapseClick(Sender: TObject);
begin
  GridIds.CollapseAllNodes;
end;

{ 设 TreeExpandedLevels 会让每个节点重新按层级来;值没变时什么也不做,
  所以先设成 -1(全部展开)再设回 2。 }
procedure TMainForm.BtnIdsStartClick(Sender: TObject);
begin
  GridIds.TreeExpandedLevels := -1;
  GridIds.TreeExpandedLevels := 2;
  LblIdsEvent.Caption := rsIdsStartOver;
end;

procedure TMainForm.GridIdsNodeChanged(Sender: TObject; ARow: Integer);
begin
  if GridIds.NodeCollapsed(ARow) then
    LblIdsEvent.Caption := Format(rsNodeCollapsedFmt, [GridIds.Cells[ciUnit, ARow]])
  else
    LblIdsEvent.Caption := Format(rsNodeExpandedFmt, [GridIds.Cells[ciUnit, ARow]]);
end;

{ 图标:TreeImages 指向窗体里的 IdsImages(图标字体 IdsIcons 的三个符号,都在 umain.lfm 里),
  OnGetNodeImage 按节点给名字 —— 根是公司,有下级的是部门,没有的是团队。字体图标用这一格
  文字的颜色画,选中的行跟着变。 }
procedure TMainForm.GridIdsGetNodeImage(Sender: TObject; ARow: Integer;
  var AImageIndex: Integer; var AImageName: string);
begin
  if GridIds.Cells[ciParent, ARow] = '' then
    AImageName := 'company'
  else if GridIds.NodeChildCount(ARow) > 0 then
    AImageName := 'department'
  else
    AImageName := 'team';
end;

{ 勾一个节点,它下面的都跟着勾上,上级按下级显示勾上、半选或没勾。一次点击只来一次事件,
  这时整棵树已经跟着变好了,所以可以直接数勾上的团队。 }
procedure TMainForm.GridIdsNodeChecked(Sender: TObject; ARow: Integer);
var
  r, teams, staff: Integer;
begin
  teams := 0;
  staff := 0;
  for r := 0 to GridIds.RowCount - 1 do
    if GridIds.NodeChecked[r] and (GridIds.NodeChildCount(r) = 0) then
    begin
      Inc(teams);
      Inc(staff, StrToIntDef(GridIds.Cells[ciStaff, r], 0));
    end;
  LblIdsEvent.Caption := Format(rsIdsCheckedFmt, [GridIds.Cells[ciUnit, ARow], teams, staff]);
end;

procedure TMainForm.ChkIdsChecksChange(Sender: TObject);
begin
  if csLoading in ComponentState then Exit;
  GridIds.TreeCheckBoxes := ChkIdsChecks.Checked;
  LblIdsEvent.Caption := Format(rsIdsChecksFmt, [BoolToStr(GridIds.TreeCheckBoxes, True)]);
end;

{ ============ 分组 ============ }

const
  { 分组页的列 }
  cgOrderNo = 0; cgRegion = 1; cgRep = 2; cgCustomer = 3; cgProduct = 4;
  cgDate = 5; cgQty = 6; cgPrice = 7; cgAmount = 8;

function RepName(AIndex: Integer): string;
begin
  case AIndex mod 8 of
    0: Result := rsRepWang;
    1: Result := rsRepLi;
    2: Result := rsRepZhang;
    3: Result := rsRepLiu;
    4: Result := rsRepChen;
    5: Result := rsRepYang;
    6: Result := rsRepZhao;
  else Result := rsRepHuang;
  end;
end;

{ 列、汇总方式(Aggregate)、汇总格式(AggregateFormat)、GroupRowFormat 和四个事件
  全在 umain.lfm 里;这里只灌数据。四个大区、每区两名销售、7–10 月。 }
procedure TMainForm.SetupGroup;
const
  cListPrice: array[0..4] of Double = (1280, 320, 2400, 150, 560);
var
  r, reg, qty: Integer;
  price: Double;
begin
  GridGroup.BeginUpdate;
  try
    GridGroup.RowCount := 64;
    for r := 0 to 63 do
    begin
      reg := r mod 4;
      qty := 1 + (r * 5 + r div 3) mod 24;
      price := cListPrice[r mod 5] * (0.9 + 0.05 * ((r div 5 * 3) mod 5));
      GridGroup.Cells[cgOrderNo, r] := Format('SO-2026%.4d', [r + 1]);
      GridGroup.Cells[cgRegion, r] := RegionName(reg);
      GridGroup.Cells[cgRep, r] := RepName(reg * 2 + (r div 4) mod 2);
      GridGroup.Cells[cgCustomer, r] :=
        Format(rsCustomerFmt, [Chr(Ord('A') + (r * 7 + r div 4) mod 10)]);
      GridGroup.Cells[cgProduct, r] := ProductName(r);
      GridGroup.Cells[cgDate, r] := FormatDateTime('yyyy-mm-dd',
        EncodeDate(2026, 7 + (r div 4) mod 4, 1 + (r * 11) mod 28));
      GridGroup.Cells[cgQty, r] := IntToStr(qty);
      GridGroup.Cells[cgPrice, r] := Format('%.2f', [price]);
      GridGroup.Cells[cgAmount, r] := Format('%.2f', [qty * price]);
    end;
  finally
    GridGroup.EndUpdate;
  end;
  { 按大区分组写在 umain.lfm 里:「大区」列的 GroupIndex = 0。数据是之后才灌的,照样分好组。 }
  GroupLookChange(nil);
  SetGroupEvent(rsGroupedInForm);
end;

procedure TMainForm.SetGroupEvent(const AText: string);
begin
  LblGroupEvent.Caption := AText;
end;

{ 四个按钮共用:Tag 1 大区、2 大区 + 销售、3 按日期、0 取消分组。 }
procedure TMainForm.BtnGrpByClick(Sender: TObject);
begin
  case (Sender as TComponent).Tag of
    1: begin
         GridGroup.GroupByColumns([cgRegion]);
         SetGroupEvent(rsGroupedByRegion);
       end;
    2: begin
         GridGroup.GroupByColumns([cgRegion, cgRep]);
         SetGroupEvent(rsGroupedByRep);
       end;
    3: begin
         { 日期列的 GroupInterval 在窗体里设成了 giMonth(「日期列」那个下拉框可以换):
           按月、按年分组不用写 OnGetGroupKey。 }
         GridGroup.GroupByColumns([cgDate]);
         SetGroupEvent(Format(rsGroupedByDateFmt, [CbGrpDates.Items[CbGrpDates.ItemIndex]]));
       end;
  else
    GridGroup.UngroupRows;
    SetGroupEvent(rsUngroupedNote);
  end;
end;

{ 三种样子对比:小计写在分组行上(GroupFooters = gfNone)、分组行只写标题 + 组尾一行
  小计(ShowGroupSubtotals 关、GroupFooters 开)、两处都写。 }
procedure TMainForm.GroupLookChange(Sender: TObject);
const
  cFooterNames: array[TTyGridGroupFooters] of string =
    ('gfNone', 'gfWhenExpanded', 'gfAlways');
begin
  if csLoading in ComponentState then Exit;   { the .lfm's ItemIndex fires this early }
  case CbGrpFooters.ItemIndex of
    1: GridGroup.GroupFooters := gfWhenExpanded;
    2: GridGroup.GroupFooters := gfAlways;
  else GridGroup.GroupFooters := gfNone;
  end;
  GridGroup.ShowGroupSubtotals := ChkGrpSubtotals.Checked;
  GridGroup.HideGroupedColumns := ChkGrpHide.Checked;
  if Sender <> nil then
    SetGroupEvent(Format(rsGroupLookFmt, [cFooterNames[GridGroup.GroupFooters],
      BoolToStr(GridGroup.ShowGroupSubtotals, True)]));
end;

procedure TMainForm.ReportGroupBatch;
begin
  if FGroupEvents = 0 then
    SetGroupEvent(rsNoGroupChanged)
  else if FGroupEvents > 1 then
    SetGroupEvent(Format(rsGroupsChangedFmt, [FGroupEvents]));
end;

procedure TMainForm.BtnGrpExpandClick(Sender: TObject);
begin
  FGroupEvents := 0;
  GridGroup.ExpandAllGroups;
  ReportGroupBatch;
end;

procedure TMainForm.BtnGrpCollapseClick(Sender: TObject);
begin
  FGroupEvents := 0;
  GridGroup.CollapseAllGroups;
  ReportGroupBatch;
end;

{ ExpandGroupsToLevel(1):最外层的组展开,里层的折叠 —— 两级分组时最有用。 }
procedure TMainForm.BtnGrpLevel1Click(Sender: TObject);
begin
  FGroupEvents := 0;
  GridGroup.ExpandGroupsToLevel(1);
  ReportGroupBatch;
end;

{ 「单价」列是 gagCustom:单价不能简单相加或平均 —— 1 台和 20 台各一单,
  平均单价该按数量加权。控件把要算的数据行交过来(页脚带一次、每个组一次)。 }
procedure TMainForm.GridGroupAggregate(Sender: TObject; ACol, AGroupIndex: Integer;
  const ARows: array of Integer; var AValue: Double; var AText: string);
var
  i: Integer;
  q, sumQty, sumAmount: Double;
begin
  if ACol <> cgPrice then Exit;
  sumQty := 0;
  sumAmount := 0;
  for i := 0 to High(ARows) do
  begin
    q := StrToFloatDef(GridGroup.Cells[cgQty, ARows[i]], 0);
    sumQty := sumQty + q;
    sumAmount := sumAmount + q * StrToFloatDef(GridGroup.Cells[cgPrice, ARows[i]], 0);
  end;
  if sumQty > 0 then AValue := sumAmount / sumQty else AValue := 0;
  AText := Format(rsWeightedAvgFmt, [FormatFloat('#,##0.00', AValue)]);
end;

{ StickyGroupRows:滚动时一个组的分组行停在列头下面,下一组上来时把它推走。
  ExportGroupRows:复制、CSV 和 HTML 在表格里显示分组行、组尾行的地方各写一行。 }
procedure TMainForm.ChkGrpOptChange(Sender: TObject);
begin
  if csLoading in ComponentState then Exit;
  GridGroup.StickyGroupRows := ChkGrpSticky.Checked;
  GridGroup.ExportGroupRows := ChkGrpExport.Checked;
  SetGroupEvent(Format(rsGroupOptFmt, [BoolToStr(GridGroup.StickyGroupRows, True),
    BoolToStr(GridGroup.ExportGroupRows, True)]));
end;

{ GroupSortColumn 指向设了汇总方式的列,各级的组就按这一列的小计排;方向是各级的
  GroupDirection,也就是分组带上标签的箭头 —— 这里设成降序(金额大的在前),点标签可以反过来。 }
procedure TMainForm.ChkGrpByAmountChange(Sender: TObject);
var
  i: Integer;
  dir: TTySortDirection;
begin
  if csLoading in ComponentState then Exit;
  if ChkGrpByAmount.Checked then dir := sdDescending else dir := sdAscending;
  GridGroup.BeginUpdate;
  try
    for i := 0 to GridGroup.Header.Columns.Count - 1 do
      TTyGridColumn(GridGroup.Header.Columns.Items[i]).GroupDirection := dir;
    if ChkGrpByAmount.Checked then
      GridGroup.GroupSortColumn := cgAmount
    else
      GridGroup.GroupSortColumn := -1;
  finally
    GridGroup.EndUpdate;
  end;
  if ChkGrpByAmount.Checked then SetGroupEvent(rsGroupByAmount)
  else SetGroupEvent(rsGroupByKey);
end;

{ 日期列按天、按月还是按年分组。正按日期分组时立即重新分组。 }
procedure TMainForm.CbGrpDatesChange(Sender: TObject);
const
  cIntervals: array[0..2] of TTyGridGroupInterval = (giDay, giMonth, giYear);
var
  c: TTyGridColumn;
  nm: string;
begin
  if csLoading in ComponentState then Exit;
  c := TTyGridColumn(GridGroup.Header.Columns.Items[cgDate]);
  c.GroupInterval := cIntervals[EnsureRange(CbGrpDates.ItemIndex, 0, 2)];
  nm := CbGrpDates.Items[CbGrpDates.ItemIndex];
  if c.GroupIndex >= 0 then SetGroupEvent(Format(rsGroupDatesFmt, [nm]))
  else SetGroupEvent(Format(rsGroupDatesIdleFmt, [nm]));
end;

{ 导出的 CSV 写在程序旁边。ExportGroupRows 开着时分组行、组尾行也各占一行
  (折叠的组只有它的分组行),关掉再导一次比比行数。 }
procedure TMainForm.BtnGrpCsvClick(Sender: TObject);
var
  fn: string;
  sl: TStringList;
begin
  fn := ExtractFilePath(ParamStr(0)) + 'grid-groups.csv';
  GridGroup.SaveToCSVFile(fn);
  sl := TStringList.Create;
  try
    sl.Text := GridGroup.SaveToCSVText;
    SetGroupEvent(Format(rsGroupCsvFmt, [sl.Count, ExtractFileName(fn),
      BoolToStr(GridGroup.ExportGroupRows, True)]));
  finally
    sl.Free;
  end;
end;

procedure TMainForm.GridGroupExpanded(Sender: TObject; AGroupIndex: Integer);
begin
  Inc(FGroupEvents);
  SetGroupEvent(Format(rsGroupExpandedFmt, [GridGroup.GroupInfo(AGroupIndex).Key]));
end;

procedure TMainForm.GridGroupCollapsed(Sender: TObject; AGroupIndex: Integer);
begin
  Inc(FGroupEvents);
  SetGroupEvent(Format(rsGroupCollapsedFmt, [GridGroup.GroupInfo(AGroupIndex).Key]));
end;

{ ============ 页 4:编辑与单元格类型 ============ }

procedure TMainForm.SetupEdit;
var
  c: TTyGridColumn;
begin
  BuildOrderColumns(GridEdit, True, True);
  FillOrders(GridEdit, 40, True, True);

  { ---- 全部在**列上**声明,一个事件都没接 ---- }
  c := TTyGridColumn(GridEdit.Header.Columns.Items[cOrderNo]);
  c.ReadOnly := True;                       { 主键不给改 }

  c := TTyGridColumn(GridEdit.Header.Columns.Items[cRegion]);
  c.EditorKind := gekPickList;              { 下拉,候选项也挂在列上 }
  c.PickList.CommaText := AllRegionsCsv;

  c := TTyGridColumn(GridEdit.Header.Columns.Items[cQty]);
  c.EditorKind := gekSpin;                  { 数值微调:带上下按钮 }
  c.MinValue := 0;
  c.MaxValue := 200;

  c := TTyGridColumn(GridEdit.Header.Columns.Items[cDate]);
  c.EditorKind := gekDate;                  { 日期选择器 }

  c := TTyGridColumn(GridEdit.Header.Columns.Items[cDone]);
  c.EditorKind := gekCheckBox;              { 点方块直接切换 }

  c := TTyGridColumn(GridEdit.Header.Columns.Items[cMark]);
  c.EditorKind := gekColor;                 { 弹取色对话框 }

  { 评分:**点第几颗星就是几分**,不弹编辑器(与勾选框同一种手感)。 }
  c := TTyGridColumn(GridEdit.Header.Columns.Items[cRate]);
  c.EditorKind := gekRating;

  { 订单号改成掩码编辑 —— 掩码挂在列上,交给 TTyMaskEdit 解释。
    (它同时还是只读的演示对象,所以这里先放开只读。) }
  c := TTyGridColumn(GridEdit.Header.Columns.Items[cOrderNo]);
  c.ReadOnly := False;
  c.EditorKind := gekMask;
  c.EditMask := 'CC-99999999';

  { 金额:带计算器的数值 —— 金额本来就常要现算一下。
    (从前这里写的是滑动条,而且同一列的 EditorKind 被赋了两遍、前一句是死代码:
     金额是 '%.2f' 文本,滑动条按整数解析,拖出来永远是 0。) }
  c := TTyGridColumn(GridEdit.Header.Columns.Items[cAmount]);
  c.EditorKind := gekCalculator;

  { 产品:省略号按钮 —— 点右边的 … 弹自己的对话框,这是"自定义编辑"的入口。 }
  c := TTyGridColumn(GridEdit.Header.Columns.Items[cProduct]);
  c.EditorKind := gekEllipsis;

  { 折扣:朴素数值输入。 }
  c := TTyGridColumn(GridEdit.Header.Columns.Items[cDiscount]);
  c.EditorKind := gekNumeric;

  { 进度:滑动条 —— 整数、有明确区间,滑块本来就该用在这种列上。
    编辑时滑块自带数值读数,拖到哪儿一眼看得见。 }
  c := TTyGridColumn(GridEdit.Header.Columns.Items[cProgress]);
  c.EditorKind := gekSlider;
  c.MinValue := 0;
  c.MaxValue := 100;

  { 交期:只选时间。 }
  c := TTyGridColumn(GridEdit.Header.Columns.Items[cETA]);
  c.EditorKind := gekTime;

  { 窄列上编辑器自己加宽到看得清 —— 加宽的是编辑器,列宽一点没动。 }
  GridEdit.MinEditorWidth := 160;
  { 大区的下拉单独放宽:列只有 70 宽,候选项按列宽显示会被截成一小截。 }
  TTyGridColumn(GridEdit.Header.Columns.Items[cRegion]).DropDownWidth := 160;

  { 口令:输入时打点。 }
  c := TTyGridColumn(GridEdit.Header.Columns.Items[cPin]);
  c.EditorKind := gekPassword;

  { 备注多行编辑。 }
  c := TTyGridColumn(GridEdit.Header.Columns.Items[cNote]);
  c.EditorKind := gekMemo;

  { 「评分」显示成星标、「备注」当按钮列用 —— 显示方式与编辑方式是正交的。 }
  GridEdit.OnGetCellDisplay := @EditGetCellDisplay;
  GridEdit.OnCellButtonClick := @EditCellButtonClick;
  { 省略号按钮:格子右缘那个 … 。挂上它,宿主爱弹什么对话框弹什么 ——
    这是"网格答不上来的编辑需求"的一等公民入口(比自写 EditLink 轻得多)。 }
  GridEdit.OnEllipsisClick := @EditEllipsisClick;
end;

{ 「评分」画星标,「备注」那一列改画成按钮(标题就是格内容)。 }
procedure TMainForm.EditGetCellDisplay(Sender: TObject; ACol, ARow: Integer;
  var ADisplay: TTyGridCellDisplay);
begin
  if ACol = cRate then ADisplay := gcdRating
  else if ACol = cMark then ADisplay := gcdColor    { 画色块,不是把 '#RRGGBB' 显示出来 }
  else if ACol = cNote then ADisplay := gcdButton
  else ADisplay := gcdText;
end;

{ 省略号按钮被点。改不改、改成什么,全由宿主说了算。 }
procedure TMainForm.EditEllipsisClick(Sender: TObject; ACol, ARow: Integer;
  var AText: string; var AAccept: Boolean);
var
  v: string;
begin
  v := AText;
  AAccept := TyInputQuery(rsPickProduct,
    Format(rsPickProductFmt, [ARow + 1,
      rsProdHost + '/' + rsProdStorage + '/' + rsProdDb + '/' + rsProdCdn + '/' + rsProdLb]), v);
  if AAccept then AText := v;
end;

procedure TMainForm.EditCellButtonClick(Sender: TObject; ACol, ARow: Integer);
begin
  Status(Format(rsBtnCellFmt, [ACol, ARow]));
end;

procedure TMainForm.ChkEditChange(Sender: TObject);
begin
  GridEdit.SkipReadOnlyCells := ChkSkipRO.Checked;
  if ChkEditLink.Checked then GridEdit.OnCreateEditLink := @EditCreateEditLink
  else GridEdit.OnCreateEditLink := nil;

  { 逐格的编辑器种类 —— 本页其余部分全是**列级声明**,这是唯一让编辑器
    随行内数据变的路子。 }
  if ChkEditByRow.Checked then GridEdit.OnGetEditorKind := @EditGetEditorKind
  else GridEdit.OnGetEditorKind := nil;
  if (Sender = ChkEditByRow) and ChkEditByRow.Checked then
    Status(rsEditorKindOn);
end;

{ 编辑器随**行内数据**变:结清的订单只许从候选里选,其余的随便打。
  进来的 AKind 已经是列级声明的结果 —— 这里改写它就等于压过列级。 }
procedure TMainForm.EditGetEditorKind(Sender: TObject; ACol, ARow: Integer;
  var AKind: TTyGridEditorKind);
begin
  if ACol <> cRegion then Exit;
  if Trim(GridEdit.Cells[cDone, ARow]) <> '' then AKind := gekPickList
  else AKind := gekText;
end;

{ 宿主接管「备注」列的编辑器。给了 link 就整格交给它,内建的一概不出场。 }
procedure TMainForm.EditCreateEditLink(Sender: TObject; ACol, ARow: Integer;
  var ALink: TTyGridEditLink);
begin
  if ACol = cNote then ALink := FNoteLink;
end;

procedure TMainForm.BtnCellROClick(Sender: TObject);
begin
  GridEdit.CellReadOnly[GridEdit.Col, GridEdit.Row] := True;
  Status(Format(rsCellROFmt, [GridEdit.Col, GridEdit.Row]));
end;

procedure TMainForm.BtnCellRWClick(Sender: TObject);
begin
  GridEdit.CellReadOnly[GridEdit.Col, GridEdit.Row] := False;
  Status(rsCellRW);
end;

{ ============ 页 5:选择 · 数据 · 剪贴板 ============ }

procedure TMainForm.SetupData;
begin
  BuildOrderColumns(GridData, False);
  FillOrders(GridData, 40, False);
end;

procedure TMainForm.CbSelModeChange(Sender: TObject);
begin
  case CbSelMode.ItemIndex of
    1: GridData.SelectionMode := gsmRow;
    2: GridData.SelectionMode := gsmColumn;
  else GridData.SelectionMode := gsmCell;
  end;
  Status(rsSelModeNote);
end;

procedure TMainForm.BtnSelAllClick(Sender: TObject);
begin
  GridData.SelectAll;
end;

procedure TMainForm.BtnSelNoneClick(Sender: TObject);
begin
  GridData.ClearSelection;
end;

procedure TMainForm.BtnMergeClick(Sender: TObject);
begin
  { 跨度由网格自己从选区算 —— 宿主**别**自己算。
    选区矩形活在显示序空间,而 Selection 对外给的是数据行坐标,
    两个数据行下标之差在任何空间里都不是"几行"(排过序的表上这么算,
    会吞掉几十行)。 }
  if GridData.MergeSelection then
    Status(rsMerged)
  else
    Status(rsNotMerged);
end;

procedure TMainForm.BtnUnmergeClick(Sender: TObject);
begin
  GridData.UnmergeCells(GridData.Col, GridData.Row);
  Status(rsUnmerged);
end;

procedure TMainForm.BtnCopyClick(Sender: TObject);
begin
  GridData.CopySelectionToClipboard;
  Status(rsCopiedNote);
end;

procedure TMainForm.BtnCutClick(Sender: TObject);
begin
  GridData.CutToClipboard;
  Status(rsCutNote);
end;

procedure TMainForm.BtnPasteClick(Sender: TObject);
begin
  GridData.PasteFromClipboard;
  Status(Format(rsPastedGridFmt, [GridData.RowCount, GridData.Header.Columns.Count]));
end;

procedure TMainForm.ChkDataChange(Sender: TObject);
begin
  GridData.AutoGrowOnPaste := ChkAutoGrow.Checked;

  { 拖填充柄产生的那一次填充可以整个被宿主接管 —— 置 AHandled 之后
    控件一格都不写。 }
  if ChkFillSeries.Checked then GridData.OnFillCells := @EvFillCells
  else GridData.OnFillCells := nil;

  if Sender = ChkFillSeries then
  begin
    if ChkFillSeries.Checked then
      Status(rsFillMine)
    else
      Status(rsFillBuiltin);
  end
  else if ChkAutoGrow.Checked then
    Status(rsAutoGrowOn)
  else
    Status(rsAutoGrowOff);
end;

{ 接管一次拖填充。ATarget 是控件算好的目标区(数据行坐标),源区不动。
  写完置 AHandled := True,控件就不再套用它自己那套"等差/循环"规则。 }
procedure TMainForm.EvFillCells(Sender: TObject; const ASource, ATarget: TRect;
  var AHandled: Boolean);
var
  c, r, n: Integer;

  function WeekdayName(AIndex: Integer): string;
  begin
    case AIndex mod 7 of
      0: Result := rsMon;
      1: Result := rsTue;
      2: Result := rsWed;
      3: Result := rsThu;
      4: Result := rsFri;
      5: Result := rsSat;
    else Result := rsSun;
    end;
  end;

begin
  n := 0;
  GridData.BeginUpdate;
  try
    for c := ATarget.Left to ATarget.Right do
      for r := ATarget.Top to ATarget.Bottom do
      begin
        GridData.Cells[c, r] := WeekdayName(r - ATarget.Top);
        Inc(n);
      end;
  finally
    GridData.EndUpdate;
  end;
  AHandled := True;
  Status(Format(rsFillWroteFmt, [n]));
end;

procedure TMainForm.BtnInsRowClick(Sender: TObject);
begin
  GridData.InsertRow(GridData.Row);
  Status(rsRowInserted);
end;

procedure TMainForm.BtnDelRowClick(Sender: TObject);
begin
  GridData.DeleteRow(GridData.Row);
  Status(rsRowDeleted);
end;

{ 上移/下移会把底色、行高、合并跨度一起搬走,不是只换文字。
  也可以**直接在行头槽里拖行**(与列头拖列对称)——
  但排过序/分过组/藏过行时拖不动:那时显示序不是数据序,
  把行拖到某个屏幕位置没有意义,松手排序就会把它放回去。 }
procedure TMainForm.BtnRowUpClick(Sender: TObject);
begin
  if GridData.Row <= 0 then Exit;
  GridData.MoveRow(GridData.Row, GridData.Row - 1);
  GridData.MoveCursor(GridData.Col, GridData.Row - 1);
end;

procedure TMainForm.BtnRowDownClick(Sender: TObject);
begin
  if GridData.Row >= GridData.RowCount - 1 then Exit;
  GridData.MoveRow(GridData.Row, GridData.Row + 1);
  GridData.MoveCursor(GridData.Col, GridData.Row + 1);
end;

{ 隐藏与筛选是**两回事**:筛选是条件,隐藏是事实。清筛选不会把隐藏的行放出来。 }
procedure TMainForm.BtnHideRowClick(Sender: TObject);
begin
  GridData.HideRow(GridData.Row);
  Status(Format(rsHidRowFmt, [GridData.Row, GridData.NumHiddenRows]));
end;

procedure TMainForm.BtnUnhideAllClick(Sender: TObject);
begin
  GridData.UnHideAllRows;
  Status(rsAllUnhidden);
end;

{ 撤销覆盖的不只是格里的字。给某行涂个底色、拖高它、再上移一格,
  然后按这里(或 Ctrl+Z)—— 底色、行高、合并跨度都跟着回原位。
  它们各自有记录点,不是靠"整行交换"记一笔。 }
{ 列的增删与换位 —— 这三个现在都进撤销栈(P3.6)。
  删一列之后按 Ctrl+Z,回来的不只是那些格子:宽度、标题、对齐、编辑器种类、
  只读、下拉候选、以及那一列上的筛选,全都跟着回来。 }
procedure TMainForm.BtnInsColClick(Sender: TObject);
begin
  GridData.InsertColumn(GridData.Col);
  Status(Format(rsInsColFmt, [GridData.Col]));
end;

procedure TMainForm.BtnDelColClick(Sender: TObject);
var
  c: TTyColumn;
begin
  if GridData.Header.Columns.Count <= 1 then
  begin
    Status(rsOneColLeft);
    Exit;
  end;
  c := TTyColumn(GridData.Header.Columns.Items[GridData.Col]);
  Status(Format(rsDelColFmt, [c.Text, c.Width]));
  GridData.DeleteColumn(GridData.Col);
end;

procedure TMainForm.BtnMoveColClick(Sender: TObject);
begin
  if GridData.Col >= GridData.Header.Columns.Count - 1 then
  begin
    Status(rsLastCol);
    Exit;
  end;
  GridData.MoveColumn(GridData.Col, GridData.Col + 1);
  Status(rsColSwapped);
end;

procedure TMainForm.BtnUndoClick(Sender: TObject);
begin
  if not GridData.CanUndo then
  begin
    Status(rsNothingUndo);
    Exit;
  end;
  GridData.Undo;
  Status(rsUndone);
end;

procedure TMainForm.BtnRedoClick(Sender: TObject);
begin
  if not GridData.CanRedo then
  begin
    Status(rsNothingRedo);
    Exit;
  end;
  GridData.Redo;
  Status(rsRedone);
end;

procedure TMainForm.BtnExportCsvClick(Sender: TObject);
var
  fn: string;
begin
  fn := ExtractFilePath(ParamStr(0)) + 'grid-export.csv';
  GridData.SaveToCSVFile(fn);
  Status(Format(rsExportedCsvFmt, [GridData.DisplayRowCount, fn]));
end;

procedure TMainForm.BtnExportHtmlClick(Sender: TObject);
var
  fn: string;
begin
  fn := ExtractFilePath(ParamStr(0)) + 'grid-export.html';
  GridData.SaveToHTMLFile(fn);
  Status(Format(rsExportedHtmlFmt, [fn]));
end;


{ ============ 页 6:事件与钩子 ============ }

procedure TMainForm.SetupEvents;
begin
  BuildOrderColumns(GridEvents, False);
  FillOrders(GridEvents, 60, False);
  { 让「标记色」列画成色块。 }
  GridEvents.OnGetCellDisplay := @EditGetCellDisplay;
  { 拖列换位要开这两个开关(列级的 coDraggable 默认就有)。 }
  GridEvents.Header.Options := GridEvents.Header.Options + [hoDrag];
  ChkEvChange(nil);
end;

{ 每个开关按需挂/摘对应的钩子。没挂时控件走的是完全没有该钩子的那条路径 ——
  这正是"开/关对比"能说明问题的原因。 }
procedure TMainForm.ChkEvChange(Sender: TObject);
begin
  if ChkEvHint.Checked then GridEvents.OnGetCellHint := @EvGetCellHint
  else GridEvents.OnGetCellHint := nil;

  if ChkEvLockRow.Checked then GridEvents.OnCanClickCell := @EvCanClickCell
  else GridEvents.OnCanClickCell := nil;

  if ChkEvRightClick.Checked then GridEvents.OnRightClickCell := @EvRightClickCell
  else GridEvents.OnRightClickCell := nil;

  { 拖行的否决钩子 —— 在行号槽里往上拖到首行会被挡住。 }
  if ChkEvRowMove.Checked then GridEvents.OnRowMove := @HandleRowMoveVeto
  else GridEvents.OnRowMove := nil;

  { 编辑器微调钩子 —— 双击进编辑,字会是红的。 }
  if ChkEvEditorProp.Checked then GridEvents.OnGetEditorProp := @HandleEditorProp
  else GridEvents.OnGetEditorProp := nil;

  if ChkEvHeader.Checked then
  begin
    GridEvents.OnHeaderClick := @EvHeaderClick;
    GridEvents.OnHeaderRightClick := @EvHeaderRightClick;
  end
  else
  begin
    GridEvents.OnHeaderClick := nil;
    GridEvents.OnHeaderRightClick := nil;
  end;

  if ChkEvSize.Checked then
  begin
    GridEvents.OnColumnSizing := @EvColumnSizing;
    GridEvents.OnEndColumnSize := @EvEndColumnSize;
    GridEvents.OnRowSizing := @EvRowSizing;
    GridEvents.OnEndRowSize := @EvEndRowSize;
  end
  else
  begin
    GridEvents.OnColumnSizing := nil;
    GridEvents.OnEndColumnSize := nil;
    GridEvents.OnRowSizing := nil;
    GridEvents.OnEndRowSize := nil;
  end;

  if ChkEvColMove.Checked then GridEvents.OnColumnMove := @EvColumnMove
  else GridEvents.OnColumnMove := nil;

  if ChkEvCheck.Checked then
  begin
    GridEvents.OnCanToggleCheck := @EvCanToggleCheck;
    GridEvents.OnCheckBoxChange := @EvCheckBoxChange;
  end
  else
  begin
    GridEvents.OnCanToggleCheck := nil;
    GridEvents.OnCheckBoxChange := nil;
  end;

  if ChkEvClip.Checked then
  begin
    GridEvents.OnClipboardCopy := @EvClipboardCopy;
    { 整块粘贴的钩子:文本还没被切成行列**之前**先过一遍宿主。
      逐格的 OnBeforePasteCell 到手时块已经拆开了,改不动块本身。 }
    GridEvents.OnClipboardPaste := @EvClipboardPaste;
    GridEvents.OnBeforePasteCell := @EvBeforePasteCell;
    GridEvents.OnAfterPasteCell := @EvAfterPasteCell;
  end
  else
  begin
    GridEvents.OnClipboardCopy := nil;
    GridEvents.OnClipboardPaste := nil;
    GridEvents.OnBeforePasteCell := nil;
    GridEvents.OnAfterPasteCell := nil;
  end;

  { 逐格自绘:控件把背景与选中底色铺好之后问一句"这格你自己画吗"。 }
  if ChkEvDrawCell.Checked then GridEvents.OnDrawCell := @EvDrawCell
  else GridEvents.OnDrawCell := nil;
  GridEvents.Invalidate;

  if (Sender = ChkEvDrawCell) and ChkEvDrawCell.Checked then
    Status(rsDrawCellTaken);
end;

{ 悬停提示:控件只在**换格**时才回调,所以气泡内容跟着格变而不卡顿。 }
procedure TMainForm.EvGetCellHint(Sender: TObject; ACol, ARow: Integer;
  var AHint: string);
begin
  case ACol of
    cAmount: AHint := Format(rsHintAmountFmt, [GridEvents.Cells[cAmount, ARow]]);
    cDate:   if GridEvents.Cells[cDate, ARow] = '' then AHint := rsHintNoDate
             else AHint := Format(rsHintDateFmt, [GridEvents.Cells[cDate, ARow]]);
  else       AHint := '';      { 空串 = 这一列不弹提示 }
  end;
end;

{ 点击否决:被否决的格**光标都不会移过去** —— 不只是不发 OnClickCell。
  左键右键两条路径都过这个钩子。 }
procedure TMainForm.EvCanClickCell(Sender: TObject; ACol, ARow: Integer;
  var ACanClick: Boolean);
begin
  if ARow = 2 then ACanClick := False;
end;

{ 右键只"问"不"选":不动光标、不进编辑(与资源管理器一致)。
  先左键选中某格,再右键别处 —— 选中框不会跑。 }
procedure TMainForm.EvRightClickCell(Sender: TObject; ACol, ARow: Integer);
begin
  Status(Format(rsRightClickFmt, [ACol, ARow]));
end;

procedure TMainForm.EvHeaderClick(Sender: TObject; ACol: Integer);
begin
  Status(Format(rsHeaderClickFmt, [ACol]));
end;

procedure TMainForm.EvHeaderRightClick(Sender: TObject; ACol: Integer);
begin
  { 表头右键的典型用途:自适应列宽 / 隐藏列 / 清除排序。这里演示自适应。 }
  GridEvents.AutoFitColumn(ACol);
  Status(Format(rsHeaderRClickFmt, [ACol]));
end;

{ 拖动过程中每一帧都发 Sizing(可改写尺寸、也可否决),松手才发一次 EndSize。
  这里把宽度吸附到 20 的倍数 —— 拖起来能感到一格一格跳。 }
procedure TMainForm.EvColumnSizing(Sender: TObject; AIndex: Integer;
  var ANewSize: Integer; var AAllow: Boolean);
begin
  Inc(FSizingCount);
  ANewSize := (ANewSize div 20) * 20;
end;

procedure TMainForm.EvEndColumnSize(Sender: TObject; AIndex, ANewSize: Integer);
begin
  Status(Format(rsColWidthFmt, [AIndex, ANewSize, FSizingCount]));
  FSizingCount := 0;
end;

procedure TMainForm.EvRowSizing(Sender: TObject; AIndex: Integer;
  var ANewSize: Integer; var AAllow: Boolean);
begin
  Inc(FSizingCount);
end;

procedure TMainForm.EvEndRowSize(Sender: TObject; AIndex, ANewSize: Integer);
begin
  { AIndex 是**数据行** —— 排序/筛选之后它仍然指向同一条记录。 }
  Status(Format(rsRowHeightFmt, [AIndex, ANewSize]));
  FSizingCount := 0;
end;

{ 钉住第 0 列:序号列永远排第一。 }
procedure TMainForm.EvColumnMove(Sender: TObject; AFromCol, AToCol: Integer;
  var AAllow: Boolean);
begin
  if (AFromCol = 0) or (AToCol = 0) then
  begin
    AAllow := False;
    Status(rsCol0Pinned);
  end
  else
    Status(Format(rsColMovedFmt, [AFromCol, AToCol]));
end;

{ 勾选框否决:点得中、光标会移过去,但勾不上 —— 与 OnCanClickCell 挡住整格不同。 }
procedure TMainForm.EvCanToggleCheck(Sender: TObject; ACol, ARow: Integer;
  var AAllow: Boolean);
begin
  if ARow mod 5 = 0 then
  begin
    AAllow := False;
    Status(Format(rsRowLockedFmt, [ARow]));
  end;
end;

{ 只在**真的切换成功之后**才发 —— 宿主不用自己再判一次有没有变。 }
procedure TMainForm.EvCheckBoxChange(Sender: TObject; ACol, ARow: Integer;
  AChecked: Boolean);
begin
  if AChecked then Status(Format(rsRowCheckedFmt, [ARow]))
  else Status(Format(rsRowUncheckedFmt, [ARow]));
end;

{ 复制前改写将要进剪贴板的文本。 }
procedure TMainForm.EvClipboardCopy(Sender: TObject; var AText: string;
  var AAllow: Boolean);
begin
  AText := rsClipComment + LineEnding + AText;
  Status(rsClipCopyNote);
end;

{ 逐格校验:数量列只收数字,非法的格直接跳过(不是整块放弃)。 }
procedure TMainForm.EvBeforePasteCell(Sender: TObject; ACol, ARow: Integer;
  var ANewText: string; var AAllow: Boolean);
var
  dummy: Double;
begin
  if ACol = cQty then
    AAllow := TryStrToFloat(Trim(ANewText), dummy);
end;

{ 逐格落地后:把被改过的格染色,粘完一眼看出动了哪些。 }
procedure TMainForm.EvAfterPasteCell(Sender: TObject; ACol, ARow: Integer);
begin
  Inc(FPasteCount);
  GridEvents.CellColors[ACol, ARow] := TyRGB(254, 240, 138);
  Status(Format(rsPasteWroteFmt, [FPasteCount]));
end;

{ 整块粘贴:剪贴板文本**还没被切成行列**之前先过宿主一遍 ——
  逐格的 OnBeforePasteCell 拿到手时块早拆开了,改不动块本身。
  置 AAllow := False 可以把整次粘贴拦下。 }
procedure TMainForm.EvClipboardPaste(Sender: TObject; var AText: string;
  var AAllow: Boolean);
var
  i, lines: Integer;
begin
  lines := 0;
  if AText <> '' then
  begin
    lines := 1;
    for i := 1 to Length(AText) do
      if AText[i] = #10 then Inc(lines);
  end;
  { 改写整块 —— 之后控件才去解析行列,所以逐格钩子看到的已经是改过的值。 }
  AText := UpperCase(AText);
  Status(Format(rsPasteBlockFmt, [lines]));
end;

{ 完全接管「金额」那一列的绘制:画一条按比例的数据条,数字自己写。

  背景与选中底色控件已经铺好了 —— 宿主只画自己那份内容,置 AHandled := True
  之后控件就不再画这一格的内容(选中、hover、格线一样都不会丢)。

  挑的是一列**普通文本**格。控件自带的进度条/色块/星级那几种画法走的是
  另一趟遍历、在这个钩子**之前**,接管一个那样的列会得到两层叠画。 }
procedure TMainForm.EvDrawCell(Sender: TObject; ACol, ARow: Integer;
  const ARect: TRect; APainter: TTyPainter; var AHandled: Boolean);
const
  cBarFull = 5200.0;                 { 数据条满格对应的金额 }
var
  fill: TTyFill;
  barR, textR: TRect;
  txt: string;
  ink: TTyColor;
  v, f: Double;
  pad, h, w: Integer;
begin
  if ACol <> cAmount then Exit;      { 只接管这一列,其余照走控件自己那条路 }
  txt := Trim(GridEvents.Cells[cAmount, ARow]);
  if txt = '' then Exit;
  if not TryStrToFloat(txt, v) then Exit;

  { 负数红、正数蓝。两个饱和色在明暗两套主题上都读得出来,所以条和数字
    用同一个颜色 —— 示例里不必写死一个只在浅色主题上成立的墨色。 }
  if v < 0 then ink := TyRGB(220, 38, 38) else ink := TyRGB(37, 99, 235);

  pad := APainter.Scale(4);
  h := APainter.Scale(4);
  f := Abs(v) / cBarFull;
  if f > 1 then f := 1;
  w := Round((ARect.Right - ARect.Left - pad * 2) * f);
  if w > 0 then
  begin
    barR := Rect(ARect.Left + pad, ARect.Bottom - pad - h,
                ARect.Left + pad + w, ARect.Bottom - pad);
    fill := Default(TTyFill);
    fill.Kind := tfkSolid;
    fill.Color := ink;
    APainter.FillBackground(barR, fill, 2);
  end;

  textR := Rect(ARect.Left + pad, ARect.Top, ARect.Right - pad,
                ARect.Bottom - pad - h);
  if textR.Bottom > textR.Top then
    APainter.DrawText(textR, txt, '', 0, 400, ink,
      taRightJustify, tlCenter, True);

  AHandled := True;
end;

{ 从光标下一格起环绕查找,自动把命中处滚进视野;连按能不重不漏走遍全表。 }
procedure TMainForm.BtnEvFindClick(Sender: TObject);
begin
  if GridEvents.FindNext(EdEvFind.Text, False, False) then
    Status(Format(rsFoundFmt, [GridEvents.Col, GridEvents.Row]))
  else
    Status(rsNoMoreMatches);
end;

procedure TMainForm.BtnEvReplaceClick(Sender: TObject);
var
  n: Integer;
begin
  n := GridEvents.ReplaceCells(EdEvFind.Text, EdEvRepl.Text, True, False, False);
  Status(Format(rsReplacedFmt, [n]));
end;

{ 导入:第一行当表头自动建列、清空旧数据、并复位筛选与排序。
  这里故意用一段**带引号内换行**的 CSV —— 那是 Excel 导出的常见形态。 }
procedure TMainForm.BtnEvImportCsvClick(Sender: TObject);
const
  cSample =
    'No.,Customer,Note' + LineEnding +
    '1,Alibaba,"first row' + LineEnding + 'second row"' + LineEnding +
    '2,Tencent,"note with, a comma"' + LineEnding +
    '3,ByteDance,plain note';
begin
  GridEvents.LoadFromCSVText(cSample, ',');
  Status(rsImportedCsv);
end;

{ ============ 换肤 ============ }

procedure TMainForm.ThemeComboChange(Sender: TObject);
begin
  if ThemeCombo.ItemIndex < 0 then Exit;
  TyDefaultController.ThemeName := ThemeCombo.Items[ThemeCombo.ItemIndex];
  ApplyChromeTheme(TyDefaultController);
end;

{ 主题色(强调色):覆盖 --accent,整套交互色跟着走,且跨主题、跨明暗都保持。
  再点一次恢复主题自带的强调色。 }
procedure TMainForm.BtnAccentClick(Sender: TObject);
var
  c: TTyColor;
begin
  if TyDefaultController.AccentOverride <> '' then
  begin
    TyDefaultController.ResetAccent;
    ApplyChromeTheme(TyDefaultController);
    Status(rsAccentRestored);
    Exit;
  end;
  c := TyDefaultController.Model.ResolveStyle('TyButton', 'primary', []).Background.Color;
  if TySelectColor(rsChooseAccent, c) then
  begin
    TyDefaultController.SetAccent(TyColorToHex(c, False));
    ApplyChromeTheme(TyDefaultController);
    Status(Format(rsAccentChangedFmt, [TyColorToHex(c, False)]));
  end;
end;

procedure TMainForm.DarkSwitchChange(Sender: TObject);
begin
  if DarkSwitch.Checked then TyDefaultController.Mode := 'dark'
  else TyDefaultController.Mode := 'light';
  ApplyChromeTheme(TyDefaultController);
end;

{ ============ 页 7:单元格能力 ============

  这一页的共同点:**都挂在格子或列上**,一个绘制事件都不接。
  批注、逐格字体样式、逐格显示类型三样都存进逐格属性存储 ——
  于是它们自动可撤销、自动跟着排序/插行走,宿主什么都不用管。 }

procedure TMainForm.SetupCells;
const
  { gcdImage 那一列要用的四个图标 —— 与四种标记色一一对应。 }
  cMarkGlyphs: array[0..3] of Cardinal = ($25CF, $25A0, $25B2, $2605);
  cMarkInks:   array[0..3] of Cardinal = ($3B82F6, $22C55E, $F59E0B, $EF4444);
var
  c: TTyGridColumn;
  icf: TTyIconFont;
  coll: TTyImageCollection;
  imgs: TTyVirtualImageList;
  b: TBGRABitmap;
  i: Integer;
  nm: string;
begin
  BuildOrderColumns(GridCells, True, False);
  FillOrders(GridCells, 30, True, False);

  { gcdImage 的格里存的是**索引**,图从网格的 Images 里取 —— 与列头图标同一个来源。
    没有 Images 的话 gcdImage 是天然无效的(选了没反应就是这么来的)。 }
  icf := TTyIconFont.Create(Self);
  icf.FontFamily := 'Segoe UI Symbol';
  coll := TTyImageCollection.Create(Self);
  imgs := TTyVirtualImageList.Create(Self);
  imgs.Collection := coll;
  for i := 0 to High(cMarkGlyphs) do
  begin
    nm := 'mark' + IntToStr(i);
    icf.MapGlyph(nm, cMarkGlyphs[i]);
    b := icf.RenderGlyph(nm, 32, TyRGB((cMarkInks[i] shr 16) and $FF,
      (cMarkInks[i] shr 8) and $FF, cMarkInks[i] and $FF));
    try
      coll.AddBitmap(nm, b);
    finally
      b.Free;
    end;
    imgs.Names.Add(nm);
  end;
  GridCells.Images := imgs;

  { 勾选框列 —— 三态开关就作用在它上面。 }
  c := TTyGridColumn(GridCells.Header.Columns.Items[cDone]);
  c.EditorKind := gekCheckBox;

  { 候选列:**非编辑态也会画一个下拉箭头** —— 不点进去也看得出这格有候选项。 }
  c := TTyGridColumn(GridCells.Header.Columns.Items[cRegion]);
  c.EditorKind := gekPickList;
  c.PickList.CommaText := AllRegionsCsv;

  GridCells.OnCellLinkClick := @CellsLinkClick;

  { 开局先放一条批注和一处加粗,免得用户对着一张干净的表猜"该点哪儿"。 }
  GridCells.CellComment[cNote, 2] := rsSampleComment;
  GridCells.CellFontStyles[cProduct, 2] := [fsBold];

  Status(rsPage7);
end;

procedure TMainForm.ChkCellsChange(Sender: TObject);
var
  c: TTyGridColumn;
  i: Integer;
begin
  { 三态:关着时切换只在两态间走,灰显不会凭空冒出来。 }
  GridCells.AllowGrayed := ChkTriState.Checked;

  { 格式化只改**显示** —— 编辑器里、导出里都还是原值。 }
  if ChkFormat.Checked then GridCells.OnGetFormat := @CellsGetFormat
  else GridCells.OnGetFormat := nil;

  { 超链接:整列的显示类型走**列属性**,不是逐格、也不是事件。 }
  c := TTyGridColumn(GridCells.Header.Columns.Items[cOrderNo]);
  if ChkLinkCol.Checked then c.CellDisplay := gcdHyperlink
  else c.CellDisplay := gcdText;

  c := TTyGridColumn(GridCells.Header.Columns.Items[cQty]);
  if ChkColProgress.Checked then c.CellDisplay := gcdProgress
  else c.CellDisplay := gcdText;

  { 数量列只收数字:非法按键根本到不了编辑器。 }
  c := TTyGridColumn(GridCells.Header.Columns.Items[cQty]);
  if ChkDigitsOnly.Checked then c.ValidChars := '0123456789'
  else c.ValidChars := '';

  { 图片格:格里存的是 Images 的**索引**,不是文字 —— 所以显示类型和值得一起换。
    只改显示类型、值还留着 '#3B82F6' 的话,那一列会变成一片空白。
    真变了才动数据:这个处理器是本页每个开关共用的,否则一勾别的也重写一遍。 }
  c := TTyGridColumn(GridCells.Header.Columns.Items[cMark]);
  if (c.CellDisplay = gcdImage) <> ChkColImage.Checked then
  begin
    GridCells.BeginUpdate;
    try
      if ChkColImage.Checked then
      begin
        c.CellDisplay := gcdImage;
        for i := 0 to GridCells.RowCount - 1 do
          GridCells.Cells[cMark, i] := IntToStr(i mod Length(cMarkColors));
      end
      else
      begin
        c.CellDisplay := gcdText;
        for i := 0 to GridCells.RowCount - 1 do
          GridCells.Cells[cMark, i] := cMarkColors[i mod Length(cMarkColors)];
      end;
    finally
      GridCells.EndUpdate;
    end;
  end;

  GridCells.Invalidate;
  Status(Format(rsCellsSwitchesFmt,
    [BoolToStr(ChkTriState.Checked, rsOn, rsOff),
     BoolToStr(ChkFormat.Checked, rsOn, rsOff),
     BoolToStr(ChkLinkCol.Checked, rsOn, rsOff),
     BoolToStr(ChkColImage.Checked, rsOn, rsOff)]));
end;

procedure TMainForm.BtnCommentClick(Sender: TObject);
var
  txt: string;
begin
  txt := Format(rsCommentAtFmt, [FormatDateTime('hh:nn:ss', Now)]);
  GridCells.CellComment[GridCells.Col, GridCells.Row] := txt;
  Status(Format(rsGotCommentFmt, [GridCells.Col, GridCells.Row]));
end;

procedure TMainForm.BtnCommentClearClick(Sender: TObject);
begin
  GridCells.CellComment[GridCells.Col, GridCells.Row] := '';
  Status(rsCommentCleared);
end;

procedure TMainForm.BtnBoldClick(Sender: TObject);
begin
  GridCells.CellFontStyles[GridCells.Col, GridCells.Row] := [fsBold];
  Status(Format(rsBoldedFmt, [GridCells.Col, GridCells.Row]));
end;

procedure TMainForm.BtnBoldClearClick(Sender: TObject);
begin
  GridCells.CellFontStyles[GridCells.Col, GridCells.Row] := [];
  Status(rsUnbolded);
end;

{ 逐格显示类型:比列级更具体,压过列级。 }
procedure TMainForm.CbCellDispChange(Sender: TObject);
const
  { 与 CbCellDisp.Items 一一对应 —— 加一项就得同时加一个枚举值。 }
  kinds: array[0..5] of TTyGridCellDisplay =
    (gcdText, gcdProgress, gcdRating, gcdHyperlink, gcdColor, gcdImage);
begin
  if (CbCellDisp.ItemIndex < 0) or (CbCellDisp.ItemIndex > High(kinds)) then Exit;
  GridCells.CellDisplays[GridCells.Col, GridCells.Row] :=
    kinds[CbCellDisp.ItemIndex];
  Status(Format(rsDispTypeFmt, [GridCells.Col, GridCells.Row]));
end;

procedure TMainForm.CbCaseChange(Sender: TObject);
const
  cases: array[0..2] of TEditCharCase = (ecNormal, ecUpperCase, ecLowerCase);
var
  c: TTyGridColumn;
begin
  if CbCase.ItemIndex < 0 then Exit;
  c := TTyGridColumn(GridCells.Header.Columns.Items[cOrderNo]);
  c.CharCase := cases[CbCase.ItemIndex];
  Status(rsCaseChanged);
end;

procedure TMainForm.SpMaxLenChange(Sender: TObject);
var
  c: TTyGridColumn;
begin
  c := TTyGridColumn(GridCells.Header.Columns.Items[cNote]);
  c.MaxEditLength := SpMaxLen.Value;
  if SpMaxLen.Value = 0 then Status(rsNoLenLimit)
  else Status(Format(rsMaxLenFmt, [SpMaxLen.Value]));
end;

{ 只作用于显示。**别在这里改数据** —— 编辑器、导出、排序拿到的都必须是原值。 }
procedure TMainForm.CellsGetFormat(Sender: TObject; ACol, ARow: Integer;
  var AText: string);
var
  v: Double;
begin
  if ACol <> cAmount then Exit;
  if TryStrToFloat(AText, v) then AText := Format('¥ %.2f', [v]);
end;

procedure TMainForm.CellsLinkClick(Sender: TObject; ACol, ARow: Integer);
begin
  Status(Format(rsLinkClickFmt, [GridCells.Cells[ACol, ARow], ARow]));
end;

{ ============ 页 8:呈现与表头 ============ }

procedure TMainForm.SetupView;
begin
  BuildOrderColumns(GridView, True, False);
  FillOrders(GridView, 40, True, False);
  GridView.Header.Options := GridView.Header.Options + [hoVisible];
  Status(rsPage8);
end;

{ 分组带按勾选重建。**每次重建而不是增量改** —— 组是"哪几列属于同一类"的声明,
  列数/开关一变就该整体重算,增量维护只会攒出对不上的状态。 }
procedure TMainForm.ApplyHeaderGroups;
var
  g: TTyGridHeaderGroup;
begin
  GridView.HeaderGroups.Clear;
  if not ChkHdrGroups.Checked then
  begin
    GridView.Invalidate;
    Exit;
  end;

  g := GridView.HeaderGroups.Add;
  g.Text := rsHdrGroupOrder;
  g.FirstCol := cOrderNo; g.LastCol := cProduct; g.Level := 0;

  g := GridView.HeaderGroups.Add;
  g.Text := rsHdrGroupAmount;
  g.FirstCol := cQty; g.LastCol := cRate; g.Level := 0;

  { 第二级:Level=1 画在 0 级下面那一条里。分组带会自动长高一条。 }
  if ChkHdrGroups2.Checked then
  begin
    g := GridView.HeaderGroups.Add;
    g.Text := rsHdrGroupKey;
    g.FirstCol := cOrderNo; g.LastCol := cRegion; g.Level := 1;

    g := GridView.HeaderGroups.Add;
    g.Text := rsHdrGroupQty;
    g.FirstCol := cQty; g.LastCol := cAmount; g.Level := 1;
  end;
  GridView.Invalidate;
end;

procedure TMainForm.ChkViewChange(Sender: TObject);
begin
  { 背景图:宿主建、宿主释放。 }
  if ChkBackImage.Checked then
  begin
    if FBackBmp = nil then FBackBmp := MakeWatermark;
    GridView.BackgroundBitmap := FBackBmp;
  end
  else
    GridView.BackgroundBitmap := nil;

  GridView.ShowFocusCell := ChkFocusCell.Checked;
  GridView.HideSelectionWhenInactive := ChkDimInactive.Checked;
  GridView.HeaderWordWrap := ChkHdrWrap.Checked;
  GridView.HeaderAutoHeight := ChkHdrAuto.Checked;

  if ChkFixBottom.Checked then GridView.FixedRowsBottom := 1
  else GridView.FixedRowsBottom := 0;
  if ChkFixRight.Checked then GridView.FixedColsRight := 1
  else GridView.FixedColsRight := 0;

  ApplyHeaderGroups;
  { 级数由**宿主自己**算 —— 分组是宿主建的,它本来就知道有几级;
    为了一句状态文案去扩控件的公开面是本末倒置。 }
  Status(Format(rsViewSwitchesFmt,
    [BoolToStr(ChkHdrWrap.Checked, rsOn, rsOff),
     BoolToStr(ChkHdrAuto.Checked, rsOn, rsOff), HeaderGroupLevels]));
end;

procedure TMainForm.CbScrollChange(Sender: TObject);
const
  modes: array[0..2] of TTyGridScrollBarMode = (gsbAuto, gsbAlways, gsbNever);
begin
  if CbVScroll.ItemIndex >= 0 then
    GridView.VertScrollBarMode := modes[CbVScroll.ItemIndex];
  if CbHScroll.ItemIndex >= 0 then
    GridView.HorzScrollBarMode := modes[CbHScroll.ItemIndex];
  Status(rsScrollbarNote);
end;

procedure TMainForm.CbBackChange(Sender: TObject);
const
  bmodes: array[0..2] of TTyGridBackgroundMode = (gbmTile, gbmStretch, gbmCenter);
  scopes: array[0..1] of TTyGridBackgroundScope = (gbsWholeGrid, gbsBodyOnly);
begin
  if CbBackMode.ItemIndex >= 0 then
    GridView.BackgroundMode := bmodes[CbBackMode.ItemIndex];
  if CbBackScope.ItemIndex >= 0 then
    GridView.BackgroundScope := scopes[CbBackScope.ItemIndex];
  Status(rsBackScopeNote);
end;

procedure TMainForm.BtnLongCaptionClick(Sender: TObject);
var
  c: TTyColumn;
begin
  c := TTyColumn(GridView.Header.Columns.Items[cNote]);
  { Compare against the resourcestring, not a substring: the old Pos('Word wrap', ...)
    probe never matched the English long title, so the button could not toggle back --
    and any substring probe breaks again the moment the title is translated. }
  if c.Text = rsLongTitle then c.Text := rsColNote
  else c.Text := rsLongTitle;
  GridView.Invalidate;
  Status(rsHdrWrapHint);
end;

function TMainForm.HeaderGroupLevels: Integer;
var
  i, lv: Integer;
begin
  Result := 0;
  for i := 0 to GridView.HeaderGroups.Count - 1 do
  begin
    lv := TTyGridHeaderGroup(GridView.HeaderGroups.Items[i]).Level;
    if lv + 1 > Result then Result := lv + 1;
  end;
end;

{ 一张淡淡的水印图。用代码生成而不是带一个图片文件:
  例子要能直接跑起来,不该依赖外部资源。 }
function TMainForm.MakeWatermark: TBGRABitmap;
var
  i: Integer;
begin
  Result := TBGRABitmap.Create(120, 120, BGRA(0, 0, 0, 0));
  for i := 0 to 119 do
  begin
    Result.SetPixel(i, i, BGRA(120, 160, 220, 40));
    Result.SetPixel(119 - i, i, BGRA(120, 160, 220, 40));
  end;
end;

{ ============ 页 9:数据进出 ============

  统一的分寸:导出走**显示序**(排序/筛选/折叠之后导出的就是屏幕上那些),
  导入默认是替换式,追加是显式选项。 }

procedure TMainForm.SetupIo;
begin
  BuildOrderColumns(GridIo, True, False);
  FillOrders(GridIo, 25, True, False);
  { 五种聚合口径各摆一列 —— 汇总带是**逐列**配的,不是全表一个开关。
    非数值的格一律跳过,所以空日期、空备注不会把统计拉歪。 }
  GridIo.SetColumnAggregate(cOrderNo, gagCount);
  GridIo.SetColumnAggregate(cQty, gagAvg);
  GridIo.SetColumnAggregate(cAmount, gagSum);
  GridIo.SetColumnAggregate(cRate, gagMin);
  GridIo.SetColumnAggregate(cDone, gagMax);
  Status(rsPage9);
end;

procedure TMainForm.ChkIoChange(Sender: TObject);
begin
  if ChkIoFooterHook.Checked then GridIo.OnGetFooterText := @IoGetFooterText
  else GridIo.OnGetFooterText := nil;

  if ChkIoColCalc.Checked then GridIo.OnColumnCalc := @IoColumnCalc
  else GridIo.OnColumnCalc := nil;

  GridIo.Invalidate;
  Status(Format(rsIoSwitchesFmt,
    [BoolToStr(ChkIoFooterHook.Checked, rsOn, rsOff),
     BoolToStr(ChkIoColCalc.Checked, rsOn, rsOff)]));
end;

procedure TMainForm.BtnIoJsonClick(Sender: TObject);
var
  js: string;
begin
  js := GridIo.SaveToJSONText;
  TyShowMessage(rsJsonHead + LineEnding + LineEnding + Copy(js, 1, 800));
  Status(Format(rsJsonExportedFmt, [Length(js)]));
end;

procedure TMainForm.BtnIoHtmlClick(Sender: TObject);
var
  h: string;
begin
  h := GridIo.SaveToHTMLText;
  TyShowMessage(rsHtmlHead + LineEnding + LineEnding + Copy(h, 1, 800));
  Status(Format(rsHtmlExportedFmt, [Length(h)]));
end;

{ 同一个方法,加上行列范围参数就是"只导选区"。 }
procedure TMainForm.BtnIoCsvSelClick(Sender: TObject);
var
  sel: TRect;
  csv: string;
begin
  sel := GridIo.Selection;
  csv := GridIo.SaveToCSVText(',', sel.Top, sel.Bottom - sel.Top + 1,
                                   sel.Left, sel.Right - sel.Left + 1);
  TyShowMessage(rsSelCsvHead + LineEnding + LineEnding + Copy(csv, 1, 800));
  Status(Format(rsSelExportedFmt, [sel.Bottom - sel.Top + 1, sel.Right - sel.Left + 1]));
end;

{ 存进内存流再读回来 —— 证明流接口两头对得上。 }
procedure TMainForm.BtnIoStreamClick(Sender: TObject);
var
  st: TMemoryStream;
  before: Integer;
begin
  before := GridIo.RowCount;
  st := TMemoryStream.Create;
  try
    GridIo.SaveToStream(st);
    st.Position := 0;
    GridIo.LoadFromStream(st);
    Status(Format(rsStreamFmt, [before, st.Size, GridIo.RowCount]));
  finally
    st.Free;
  end;
end;

procedure TMainForm.BtnIoSelTextClick(Sender: TObject);
begin
  TyShowMessage(rsSelTextHead + LineEnding + LineEnding
    + Copy(GridIo.SelectionAsText, 1, 800));
end;

{ 不经过剪贴板直接粘一块进来 —— 这样粘贴钩子在没有外部剪贴板的环境也演示得了。 }
procedure TMainForm.BtnIoPasteTextClick(Sender: TObject);
const
  blk = 'AAA'#9'East China'#9'Product A'#13#10'BBB'#9'North China'#9'Product B';
begin
  GridIo.PasteFromText(blk);
  Status(rsPasted2Lines);
end;

procedure TMainForm.BtnIoClearRowsClick(Sender: TObject);
var
  sel: TRect;
begin
  sel := GridIo.Selection;
  GridIo.ClearRowContents(sel.Top, sel.Bottom - sel.Top + 1);
  Status(Format(rsClearedRowsFmt, [sel.Bottom - sel.Top + 1]));
end;

procedure TMainForm.BtnIoClearColsClick(Sender: TObject);
begin
  GridIo.ClearColContents(GridIo.Col, 1);
  Status(Format(rsClearedColFmt, [GridIo.Col]));
end;

{ 追加 / 最多读几行 / 跳过前几行,三个参数一起演示。 }
procedure TMainForm.BtnIoImportClick(Sender: TObject);
const
  csv = 'Order No.,Region,Product,Qty,Amount' + LineEnding
      + '# This line is a note, not data' + LineEnding
      + 'IMP-001,East China,Product A,10,1285.00' + LineEnding
      + 'IMP-002,North China,Product B,20,2570.00' + LineEnding
      + 'IMP-003,South China,Product C,30,3855.00' + LineEnding
      + 'IMP-004,Southwest,Product D,40,5140.00';
var
  before, maxRows: Integer;
begin
  before := GridIo.RowCount;
  maxRows := SpIoMax.Value;
  if maxRows = 0 then maxRows := -1;      { 0 = 不限 }
  GridIo.LoadFromCSVText(csv, ',', ChkIoAppend.Checked, maxRows, SpIoSkip.Value);
  Status(Format(rsImportFmt,
    [before, GridIo.RowCount,
     BoolToStr(ChkIoAppend.Checked, rsImpAppend, rsImpReplace),
     BoolToStr(maxRows < 0, rsImpAny, IntToStr(maxRows)), SpIoSkip.Value]));
end;

procedure TMainForm.BtnIoRecalcClick(Sender: TObject);
begin
  GridIo.CalcFooter(cAmount);
  GridIo.Invalidate;
  Status(rsRecalcNote);
end;

procedure TMainForm.IoGetFooterText(Sender: TObject; ACol: Integer;
  var AText: string);
begin
  if (ACol = cAmount) and (AText <> '') then AText := Format(rsFooterTotalFmt, [AText]);
end;

{ 宿主接管这一列的汇总。**不进缓存** —— 外部数据变了控件收不到通知,
  缓存住就等于把一个陈旧的数钉在页脚上。 }
procedure TMainForm.IoColumnCalc(Sender: TObject; ACol: Integer;
  var AValue: Double; var AHandled: Boolean);
var
  vals: array of Double;
  pos, dataRow, n: Integer;
  v: Double;
  i, j: Integer;
  t: Double;
begin
  if ACol <> cAmount then Exit;
  SetLength(vals, 0);
  n := 0;
  for pos := 0 to GridIo.DisplayRowCount - 1 do
  begin
    dataRow := GridIo.DisplayToData(pos);
    if dataRow < 0 then Continue;
    if TryStrToFloat(GridIo.Cells[ACol, dataRow], v) then
    begin
      SetLength(vals, n + 1);
      vals[n] := v;
      Inc(n);
    end;
  end;
  if n = 0 then Exit;
  for i := 0 to n - 2 do
    for j := 0 to n - 2 - i do
      if vals[j] > vals[j + 1] then
      begin
        t := vals[j]; vals[j] := vals[j + 1]; vals[j + 1] := t;
      end;
  if n mod 2 = 1 then AValue := vals[n div 2]
  else AValue := (vals[n div 2 - 1] + vals[n div 2]) / 2;
  AHandled := True;
end;

{ ============ 页 6 补齐的钩子 ============

  与本页原有的开关同一个约定:**每个开关对应一个钩子**,勾上再去操作,
  状态栏会说出它介入了什么。 }

procedure TMainForm.ChkEv3Change(Sender: TObject);
var
  c: TTyGridColumn;
begin
  if ChkEvReturn.Checked then
  begin
    GridEvents.OnReturn := @EvReturn;
    GridEvents.OnCtrlReturn := @EvCtrlReturn;
  end
  else
  begin
    GridEvents.OnReturn := nil;
    GridEvents.OnCtrlReturn := nil;
  end;

  if ChkEvScrollHint.Checked then GridEvents.OnScrollHint := @EvScrollHint
  else GridEvents.OnScrollHint := nil;

  if ChkEvCanEdit.Checked then GridEvents.OnCanEditCell := @EvCanEdit
  else GridEvents.OnCanEditCell := nil;

  if ChkEvEditChange.Checked then GridEvents.OnEditChange := @EvEditChange
  else GridEvents.OnEditChange := nil;

  if ChkEvCellEdited.Checked then GridEvents.OnCellEdited := @EvCellEdited
  else GridEvents.OnCellEdited := nil;

  if ChkEvValidate.Checked then
  begin
    GridEvents.OnValidateCell := @EvValidateCell;
    GridEvents.OnInvalidEditExit := @EvInvalidEditExit;
  end
  else
  begin
    GridEvents.OnValidateCell := nil;
    GridEvents.OnInvalidEditExit := nil;
  end;

  if ChkEvRowVeto.Checked then
  begin
    GridEvents.OnCanInsertRow := @EvCanInsertRow;
    GridEvents.OnCanDeleteRow := @EvCanDeleteRow;
  end
  else
  begin
    GridEvents.OnCanInsertRow := nil;
    GridEvents.OnCanDeleteRow := nil;
  end;

  if ChkEvSelectCell.Checked then GridEvents.OnSelectCell := @EvSelectCell
  else GridEvents.OnSelectCell := nil;

  if ChkEvClick.Checked then
  begin
    GridEvents.OnClickCell := @EvClickCell;
    GridEvents.OnDblClickCell := @EvDblClickCell;
  end
  else
  begin
    GridEvents.OnClickCell := nil;
    GridEvents.OnDblClickCell := nil;
  end;

  if ChkEvRating.Checked then GridEvents.OnRatingChange := @EvRatingChange
  else GridEvents.OnRatingChange := nil;

  if ChkEvCanSort.Checked then GridEvents.OnCanSort := @EvCanSort
  else GridEvents.OnCanSort := nil;

  if ChkEvCompare.Checked then GridEvents.OnCompareCells := @EvCompareCells
  else GridEvents.OnCompareCells := nil;

  if ChkEvFilterRow.Checked then GridEvents.OnFilterRow := @EvFilterRow
  else GridEvents.OnFilterRow := nil;

  if ChkEvFilterVals.Checked then
    GridEvents.OnGetFilterValues := @EvGetFilterValues
  else GridEvents.OnGetFilterValues := nil;

  { 动态候选项:挂上事件之后,列上那份静态 PickList 就不再说了算。 }
  c := TTyGridColumn(GridEvents.Header.Columns.Items[cRegion]);
  c.EditorKind := gekPickList;
  if ChkEvPickList.Checked then GridEvents.OnGetPickList := @EvGetPickList
  else GridEvents.OnGetPickList := nil;

  GridEvents.Invalidate;
  Status(rsHooksApplied);
end;

procedure TMainForm.EvReturn(Sender: TObject; ACol, ARow: Integer);
begin
  Status(Format(rsEnterFmt, [ARow]));
end;

procedure TMainForm.EvCtrlReturn(Sender: TObject; ACol, ARow: Integer);
begin
  Status(Format(rsCtrlEnterFmt, [ARow]));
end;

procedure TMainForm.EvScrollHint(Sender: TObject; ARow: Integer;
  var AHint: string);
begin
  AHint := Format(rsScrollHintFmt, [ARow + 1, GridEvents.RowCount]);
end;

{ 与"只读"的区别:被拦下的格子**照样按原来的样子显示**(勾选框还是勾选框),
  只是改不动。做成 gekNone 会把显示也一起改掉。 }
procedure TMainForm.EvCanEdit(Sender: TObject; ACol, ARow: Integer;
  var AAllow: Boolean);
begin
  if ARow = 2 then
  begin
    AAllow := False;
    Status(rsRow2NoEdit);
  end;
end;

procedure TMainForm.EvEditChange(Sender: TObject; ACol, ARow: Integer;
  const AText: string);
begin
  Status(Format(rsTypingFmt, [ACol, ARow, AText]));
end;

procedure TMainForm.EvCellEdited(Sender: TObject; ACol, ARow: Integer;
  const AOldText, ANewText: string; var AAccept: Boolean);
begin
  if Trim(ANewText) = '' then
  begin
    AAccept := False;
    Status(Format(rsCommitVetoFmt, [ACol, ARow, AOldText]));
  end
  else
    Status(Format(rsCellEditedFmt, [ACol, ARow, AOldText, ANewText]));
end;

{ OnValidateCell gates LEAVING the cell, not writing it: answer AValid := False and the
  editor stays where it is until the value is fixed or Esc abandons it. Only the Qty column
  is judged here; every other column passes untouched. Clicking a control OUTSIDE the grid
  counts as abandoning -- the old value comes back. }
procedure TMainForm.EvValidateCell(Sender: TObject; ACol, ARow: Integer;
  const AOldText, ANewText: string; var AValid: Boolean);
var
  n: Integer;
begin
  if ACol <> 3 then Exit;
  AValid := TryStrToInt(Trim(ANewText), n) and (n > 0);
  if AValid then
    Status(Format(rsValidateOkFmt, [ACol, ARow, ANewText]))
  else
    Status(Format(rsValidateRefusedFmt, [ANewText]));
end;

{ Focus left the whole grid with an invalid Qty still pending. Let the person decide: keep
  the editor (they will land back in it by clicking any cell) or throw the value away. A
  modal box from inside a focus-loss notification swallows the click that caused it -- the
  control they clicked does not get its Click -- which is how Excel's validation box behaves
  too; the alternative is deciding without asking. }
procedure TMainForm.EvInvalidEditExit(Sender: TObject; ACol, ARow: Integer;
  const AText: string; var AKeep: Boolean);
begin
  AKeep := TyMessageDlg(Format(rsValidateLeaveFmt, [AText]), mtConfirmation,
    [mbYes, mbNo]) = mrYes;
end;

procedure TMainForm.EvCanInsertRow(Sender: TObject; ARow: Integer;
  var AAllow: Boolean);
begin
  AAllow := False;
  Status(rsInsertVetoed);
end;

procedure TMainForm.EvCanDeleteRow(Sender: TObject; ARow: Integer;
  var AAllow: Boolean);
begin
  AAllow := False;
  Status(rsDeleteVetoed);
end;

procedure TMainForm.EvSelectCell(Sender: TObject; ACol, ARow: Integer;
  var ACanSelect: Boolean);
begin
  if ACol = 0 then
  begin
    ACanSelect := False;
    Status(rsCol0NoCursor);
  end;
end;

procedure TMainForm.EvClickCell(Sender: TObject; ACol, ARow: Integer);
begin
  Status(Format(rsClickFmt, [ACol, ARow]));
end;

procedure TMainForm.EvDblClickCell(Sender: TObject; ACol, ARow: Integer);
begin
  Status(Format(rsDblClickFmt, [ACol, ARow]));
end;

procedure TMainForm.EvRatingChange(Sender: TObject; ACol, ARow: Integer;
  AValue: Integer);
begin
  Status(Format(rsRatingFmt, [AValue, ARow]));
end;

{ 接服务端排序时的必需品:拦下本地排序,自己去请求。 }
procedure TMainForm.EvCanSort(Sender: TObject; ACol: Integer;
  var AAllow: Boolean);
begin
  if ACol = cRegion then
  begin
    AAllow := False;
    Status(rsRegionNoSort);
  end;
end;

{ 按业务顺序排,而不是按字面。 }
procedure TMainForm.EvCompareCells(Sender: TObject; ACol, ARow1, ARow2: Integer;
  var AResult: Integer);
  function Rank(const AText: string): Integer;
  var i: Integer;
  begin
    for i := 0 to cRegionCount - 1 do
      if RegionName(i) = AText then Exit(i);
    Result := cRegionCount;
  end;

begin
  if ACol <> cRegion then Exit;
  AResult := Rank(GridEvents.Cells[ACol, ARow1])
           - Rank(GridEvents.Cells[ACol, ARow2]);
end;

procedure TMainForm.EvFilterRow(Sender: TObject; ARow: Integer;
  var AVisible: Boolean);
var
  v: Double;
begin
  AVisible := TryStrToFloat(GridEvents.Cells[cAmount, ARow], v) and (v < 0);
end;

{ 虚拟表/服务端场景:候选值不该靠遍历全表得来。 }
procedure TMainForm.EvGetFilterValues(Sender: TObject; ACol: Integer;
  AItems: TStrings; var AHandled: Boolean);
begin
  if ACol <> cRegion then Exit;
  AItems.Clear;
  AItems.Add(rsRegionE);
  AItems.Add(rsRegionN);
  AItems.Add(rsFilterValsMore);
  AHandled := True;
end;

procedure TMainForm.EvGetPickList(Sender: TObject; ACol, ARow: Integer;
  AItems: TStrings);
begin
  if ACol <> cRegion then Exit;
  AItems.Clear;
  { 逐格给不同的候选 —— 静态 PickList 做不到这件事。 }
  if ARow mod 2 = 0 then
    AItems.CommaText := rsRegionE + ',' + rsRegionN + ',' + rsRegionS
  else
    AItems.CommaText := rsRegionSW + ',' + rsRegionNE + ',' + rsRegionNW;
end;

{ ============ 页 10:TTyDrawGrid ============

  与前九页的 TTyStringGrid 是两个类:TTyDrawGrid **自己一格数据都不存**,
  每个格子的文字现问 OnGetCellText 要。所以它天生就是虚拟的 ——
  RowCount 写一百万也不占内存,而且没有"先把数据灌进去"这一步。

  页 1 演示的是 TTyStringGrid **挂上**虚拟数据源之后能虚拟化;
  这一页演示的是一个从设计上就不持有数据的网格。 }

procedure TMainForm.SetupDraw;

  function AddCol(const ACaption: string; AWidth: Integer;
    AAlign: TAlignment): TTyGridColumn;
  begin
    Result := GridDraw.Header.Columns.Add as TTyGridColumn;
    Result.Text := ACaption;
    Result.Width := AWidth;
    Result.Alignment := AAlign;
  end;

begin
  GridDraw.Header.Columns.BeginUpdate;
  try
    AddCol(rsColOrderNo, 140, taLeftJustify);
    AddCol(rsColRegion,    120, taLeftJustify);
    AddCol(rsColProduct,   140, taLeftJustify);
    AddCol(rsColAmount,    120, taRightJustify);
  finally
    GridDraw.Header.Columns.EndUpdate;
  end;
  { 一百万行,零次写入。灌数据的那一步在这个类里根本不存在。 }
  GridDraw.RowCount := 1000000;
end;

{ 网格要画哪一格就问哪一格 —— 只有视口里那几十行会走到这里。 }
procedure TMainForm.DrawGridCellText(Sender: TObject; ACol, ARow: Integer;
  var AText: string);
begin
  case ACol of
    0: AText := Format('SO-2026%07d', [ARow + 1]);
    1: AText := RegionName(ARow);
    2: AText := ProductName(ARow);
    3: AText := Format('%.2f', [(1 + (ARow * 7) mod 40) * 128.5]);
  else
    AText := '';
  end;
end;

procedure TMainForm.BtnDrawEndClick(Sender: TObject);
begin
  GridDraw.ScrollIntoView(0, GridDraw.RowCount - 1);
  Status(rsDrawEndNote);
end;

procedure TMainForm.BtnDrawTopClick(Sender: TObject);
begin
  GridDraw.ScrollIntoView(0, 0);
  Status(rsDrawTopNote);
end;

end.
