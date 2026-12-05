# TTyListView

## 1. 概述

`TTyListView` 是 TyControls 的**平铺项视图**——TreeView 的非层级兄弟。它提供报表(带列、排序、拖拽改列宽)、列表、大图标、小图标、平铺共五种视图模式,单选与多选,以及一个**虚拟模式**:控件不拥有任何行对象,数据由回调按需提供。十万个文件的目录因此不会产生十万个对象。

它不继承 `TTyTreeView`,也不与它共享绘制核心 —— TreeView 的 `RenderTo` 是一个绑死节点树的非虚方法,且只会自上而下堆叠整宽行,表达不了图标/平铺模式的流式布局。两者共享的只有**列模型**(`tyControls.Columns`);**主题 token 各归各的**,见下一节。

---

## 2. 单元与 typeKey

报表视图的表头与数据表格共用 `--grid-header-*` 令牌,排序标记用 `--sort-glyph`、`--sort-glyph-size`、`--sort-glyph-color`。见 [tycss 参考 §3.7](../tycss-reference.md)。

| 项目 | 值 |
|------|-----|
| 单元 | `tyControls.ListView`(几何在 `tyControls.ListView.Layout`,列/表头模型在 `tyControls.Columns`) |
| `GetStyleTypeKey` 返回值 | `'TyListView'` |
| 基类 | `TTyCustomControl` |

**本控件自成一套 typeKey,不再借用树的键。** 它画的是图标 / 平铺 / 小图标流式格、可横向滚动的报表列带、网格线、可折叠的分组带和框选橡皮筋 —— 树没有这些部件。此前它整体解析 `TyTreeView`,皮肤既没法让一个资源管理器式的文件列表与大纲树长得不一样,连**列头带**和**分组带**都分不开(两者曾解析同一个 `TyTreeHeader` 字面量)。现在的部件表:

| typeKey | 画什么 |
|---|---|
| `TyListView` | 外框:背景、边框、圆角、内边距、基准字号 |
| `TyListViewItem` | 一行 / 一个流式格,按 `:hover` / `:selected` / `:disabled` 取状态 |
| `TyListViewHeader` | 报表模式的列头**带**(整条) |
| `TyListViewHeaderSection` | 列头带里的**单个**列头格,含 `:hover` / `:selected` |
| `TyListViewGroupHeader` | 可折叠的分组带(与列头带彻底分开) |
| `TyListViewCheckBox` | 行首复选框,勾选态取 `:active` |
| `TyListViewLine` | `GridLines` 的行/列格线 |
| `TyListViewMarquee` | 空白处拖拽的框选橡皮筋 |

> `TyListViewLine` 与 `TyListViewMarquee` 是**可选钩子**:`themes/light.tycss` 有意不定义它们,绘制侧各有一条后备链 —— 格线回落到外框的 `border-color`,橡皮筋回落到 `TyListViewItem:selected` 的背景、再回落到外框边框色。皮肤想改就写一条 `background:`,不写则维持原样。橡皮筋的**色相**来自主题,只有半透明度是固定常数。

**尺寸令牌。** 报表视图的一格里,内容从 `--listview-text-margin`(默认 4px)开始:有图标就是图标,没有就是文字,和列头一样;图标和文字之间隔 `--listview-icon-gap`(默认 2px)。列表读的所有尺寸令牌都可以只给这一个控件改,写进它的 `StyleOverride`,比如 `--listview-text-margin: 8px; --listview-icon-gap: 6px;`;整个应用统一改,就写在主题或控制器的 `StyleOverride` 里,见 [tycss 参考](../tycss-reference.md) §3.4。

```pascal
uses tyControls.ListView, tyControls.ListView.Layout, tyControls.Columns;
```

---

## 3. 两套索引 —— 用之前必须先弄清

控件内部同时存在两种索引,**都是 `0..ItemCount-1` 的整数,编译器不会帮你区分**:

| 名称 | 含义 | 出现在哪 |
|---|---|---|
| **item index** | 稳定标识,与排序无关 | **所有 public / published 成员和所有事件** |
| **display 位置** | 排序后的可见次序 | 仅控件内部(`protected` 及以下) |

规则很简单:**你在外面看到的每一个 `AIndex` 都是 item index。** 排序不改变它。所以:

```pascal
LV.Selected[3] := True;
LV.SortColumn := 1;
LV.Sort;
// Selected[3] 仍然是 True,ItemIndex 仍然是 3 —— 只是它在屏幕上换了位置
```

后代若需要知道"第 N 行显示的是哪个 item",用 protected 的 `DisplayToItem(APos)` / `ItemToDisplay(AIndex)`。

---

## 4. 数据从哪来

取数只有一个入口 —— 四个 protected 虚方法:

```pascal
function GetItemCount: Integer; virtual;
function GetItemText(AIndex, AColumn: Integer): string; virtual;
function GetItemImageIndex(AIndex, AColumn: Integer): Integer; virtual;
function GetItemState(AIndex: Integer): TTyListItemStates; virtual;
```

绘制、命中、排序、首字母定位**全部**只调这四个,控件里没有第二处 `if OwnerData`。它们的默认实现有两种后备:

**① 自带集合(`OwnerData = False`,默认)**

```pascal
with LV.Items.Add do
begin
  Caption := 'report.docx';        // 第 0 列
  SubItems.Add('12 KB');           // 第 1 列
  SubItems.Add('2026-07-10 08:30'); // 第 2 列
  ImageIndex := 2;
end;
```

**② 虚拟模式(`OwnerData = True`)** —— 大目录用这个

```pascal
LV.OwnerData := True;
LV.ItemCount := 100000;            // 零行对象
LV.OnGetItemText := @GetText;

procedure TForm1.GetText(Sender: TObject; AIndex, AColumn: Integer; var AText: string);
begin
  case AColumn of
    0: AText := FFiles[AIndex].Name;
    1: AText := FFiles[AIndex].SizeText;
  end;
end;
```

**③ 后代重写** —— `TTyShellListView` 走的就是这条:override `GetItemCount` + `GetItemText` 即可,不需要接口、不需要事件。

虚拟模式下，改变 `ItemCount` 会通知控件。行数不变而底层数据变动时，调用 `LV.ItemsChanged`，或用 `LV.BeginUpdate` / `LV.EndUpdate` 包住修改。控件会调整内部数组长度、把焦点和锚点限制在有效范围内，并按需重排。虚拟行的选择按索引保存，数据换位后需要应用自行恢复选择。

### 批量更新

同时修改行、列、分组或排序时，用 `LV.BeginUpdate`，在 `finally` 中调用 `LV.EndUpdate`。可以嵌套。最外层结束时，控件统一整理行顺序、调整表头和滚动条，再请求重绘。

```pascal
LV.BeginUpdate;
try
  LV.Columns.Add.Text := '文件名';
  for i := 0 to Files.Count - 1 do
    LV.Items.Add.Caption := Files[i];
  LV.SortColumn := 0;
finally
  LV.EndUpdate;
end;
```

- 只改内置行时，也可用 `LV.Items.BeginUpdate` / `LV.Items.EndUpdate`。增删、移动后，焦点和选择跟随仍在集合中的行。逐行的 `OnInsert` 和 `OnDeletion` 仍立即触发，删除回调中仍能读取 `Items[AIndex].Data`。
- 只改分组时，可以用 `LV.Groups.BeginUpdate` / `LV.Groups.EndUpdate`。批量改列请用控件级的 `LV.BeginUpdate`。单独使用 `LV.Columns.BeginUpdate` 会暂存列位置和宽度设置，表头仍可能多次请求重绘。
- 批量期间主动绘制或做命中测试时，控件会按当前数据提前计算显示顺序和布局。正在编辑的单元格不受影响，编辑框跟着自己的行走；有排序列时，到最外层 `EndUpdate` 才像批量之外的排序一样提交编辑。
- 批量期间读 `Selected[i]`、`ItemIndex` 或用 `GetNextSelected` 遍历选中项，开销和批量之外一样。

---

## 5. 排序

```pascal
LV.SortColumn := 1;                 // -1 = 不排序
LV.SortKind := lskNumber;           // lskText / lskNumber / lskDateTime
LV.SortDirection := sdDescending;
LV.Sort;
```

- 排序**只置换内部的显示顺序,从不改动 `Items`**。所以一个不可变的数据源(shell 目录)也能排序。
- 平局按 item index 兜底,**排序是稳定的**。
- 点击表头 = 在同一个分区上按下再松开(中间没拖动列)。`AutoSort = True`(默认)且 `Header.Options` 含 `hoHeaderClickAutoSort`(默认含)时点击即排序,并切换升/降序;两者关掉任一个就只触发 `OnColumnClick` 不排序。列的 `Options` 去掉 `coAllowClick` 后点它什么都不触发。
- `hoDrag` + 列的 `coDraggable`(默认都开)时,按住列头拖过 4 像素就是挪列,松开时列移到落点,这一下不算点击。
- `hoHotTrack` 时鼠标下的列头分区按 `TyListViewHeaderSection:hover` 画;按住的分区按 `:selected` 画。
- 列的 `coAutoSpring`:控件变宽 / 变窄时,这些列按各自宽度的比例分掉变化量。
- `lskNumber` / `lskDateTime` 解析不了的单元格**永远排在最后,与升降序无关** —— 按大小降序排文件,你想看到的是最大的文件在顶上,不是一堆空白。
- `lskDateTime` 只认 ISO 格式(`2026-07-10` / `2026-07-10 08:30`),避免排序结果依赖机器 locale。文本更花哨的列请用 `OnCompare`。
- `OnCompare` 已接则完全接管比较,收到的是两个 **item index**。

---

## 6. 属性表

### 视图

| 属性 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `ViewStyle` | `TTyListViewStyle` | `lvsReport` | `lvsIcon` / `lvsSmallIcon` / `lvsList` / `lvsReport` / `lvsTile`,运行时可切 |
| `RowHeight` | `Integer` | `22` | 报表模式行高(逻辑像素,自动按 DPI 缩放) |
| `Header` | `TTyHeader` | — | 列模型子对象,`Header.Columns` 是列集合 |
| `Columns` | `TTyColumns` | — | **public(不 published)**,就是 `Header.Columns` 那个对象。`LV.Columns[0].Width := 120` 是所有移植过来的列代码的写法(LCL `comctrls.pp:1582`),以前必须多绕一层 `Header`。不 published 是故意的:`Header` 已经在流式化这个集合,再开一条 published 路径会把它写进 .lfm 两次 |
| `Column[AIndex]` | `TTyColumn` | — | **public**,第 i 列;越界返回 `nil`(不抛异常,与本控件其它 index-first 接口一致) |
| `ColumnCount` | `Integer` | — | **public**,列数(LCL `comctrls.pp:1665`) |
| `ShowColumnHeaders` | `Boolean` | `True` | 报表模式是否画表头带 |
| `GridLines` | `Boolean` | `False` | 报表模式行/列网格线 |
| `RowSelect` | `Boolean` | `True` | 整行高亮,而非仅第 0 列 |
| `HotTrack` | `Boolean` | `False` | 鼠标悬停高亮(分组视图下也高亮指针下面那一项) |
| `LargeImages` | `TCustomImageList` | `nil` | `lvsIcon` / `lvsTile` 用 |
| `SmallImages` | `TCustomImageList` | `nil` | 其余模式用；表头列图标在 `Header.Images` 为空时也取它。列表是 `TTyVirtualImageList` / `TTyLucideImageList` 时，其中的字形图标跟着该项的文字色画（选中、禁用时也跟着变），图片不染色，见 [imagecollection.md](imagecollection.md#字形图标的颜色40-起)；`LargeImages`、`Header.Images` 同理 |
| `Header.Images` | `TCustomImageList` | `nil` | **列头图标**的图像源，按 `TTyColumn.ImageIndex` 取图；为空时回退到 `SmallImages` |
| `ScrollBarAutoHide` | `TTyScrollBarAutoHide` | `sbahDefault` | 内嵌滚动条闲下来之后要不要淡出,转发给它们。默认跟主题走,三个值的含义与主题令牌见 [scrollbar.md](scrollbar.md) §7 |

#### 列头图标

给某一列设 `ImageIndex`(>= 0),该列的表头就会在标题**左边**画出对应图标,标题相应右移让位:

```pascal
LV.SmallImages := ImgList;                                        // 或 LV.Header.Images := HdrImgList;
(LV.Header.Columns.Items[0] as TTyColumn).ImageIndex := 0;
```

图标取自 `Header.Images`;它为 `nil` 时改取 `SmallImages`——Delphi / LCL 的
`TListColumn.ImageIndex` 本来就是按列表控件的 `SmallImages` 解析的(`TListView` 根本没有
单独的表头图像列表),所以这个回退就是移植过来的代码所期望的行为;`Header.Images` 是给
表头想用自己那一套图时的**覆盖**。一旦设了 `Header.Images`,它就说了算,不会再回退。

图标槽宽与图标到标题的间距走主题令牌 `--listview-header-icon-size` /
`--listview-header-icon-gap`(默认与小图标边长、文字内距一致,所以没有图标的表头分毫未变)。

### 数据

| 属性 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `Items` | `TTyListItems` | — | 自带集合(`OwnerData = False` 时生效) |
| `OwnerData` | `Boolean` | `False` | 虚拟模式开关 |
| `ItemCount` | `Integer` | `0` | 虚拟模式下的行数 |

### 分组视图

| 属性 / 事件 | 说明 |
|---|---|
| `GroupView: Boolean` | 打开后按 `Groups` 把项分成可折叠的组;`lvsList`(列优先)不支持分组,会忽略此开关 |
| `Groups: TTyListGroups` | 组集合,每组有 `Caption` 和 `Collapsed` |
| `TTyListItem.GroupIndex` | 项属于哪个组(item index → 组序号);无效值归入末尾的**隐式桶**(无组头) |
| `OnGetItemGroup` | 虚拟模式取组:`(Sender; AIndex; var AGroup)` |
| `OnGroupCollapsed` | **点击组头**折叠 / 展开后触发(程序性 `Collapsed :=` 不触发) |
| `GroupHeaderCaption(AGroup)` | protected 虚方法:组头上写什么,默认是「标题 (项数)」。后代可以覆写(文件对话框的位置面板只写标题)。4.0 新增。 |

> **折叠一个组,里面的选中和勾选不丢。** 展开回来还在。因为选中态按 **item index** 存,而"可见顺序"
> 只是折叠时把该组的项从显示序里抽走 —— 和排序不动数据是同一套机制。`SelectAll` 选中**全部**项(含
> 折叠组里的);`ScrollIntoView` 一个折叠组里的项是 no-op(不自动展开)。

### 复选框 / 重命名

| 属性 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `Checkboxes` | `Boolean` | `False` | 每行左侧画一个复选框(自己的 `TyListViewCheckBox` token,与树的复选框可分开配色) |
| `ReadOnly` | `Boolean` | `True` | **默认禁止改名**。这与 LCL `TListView.ReadOnly = False` 相反,是有意的:文件对话框的文件面板不该因为误按 F2 就进入改名。设 `False` 才能 F2 重命名 |

| 成员 | 说明 |
|---|---|
| `Checked[AIndex]: Boolean` | 勾选态(item index)。读 = `lisChecked in GetItemState(i)` |
| `BeginEdit(AIndex)` / `EndEdit(ACommit)` / `Editing` | 行内重命名 |
| `OnItemChecked` | 勾选变化,收 item index |
| `OnEditing(Sender; AIndex; var AAllow)` | `AAllow := False` 否决改名 |
| `OnEdited(Sender; AIndex; var AText)` | 提交前触发;可改写 `AText`;**置 `''` 视为放弃**(用户自己清空也一样) |

### 结构通知(内置集合模式)

| 事件 | 说明 |
|---|---|
| `OnInsert(Sender; AIndex)` | 一行**刚刚**加入内置集合之后触发(LCL `comctrls.pp:1613`) |
| `OnDeletion(Sender; AIndex)` | 一行**即将**离开内置集合之前触发(LCL `comctrls.pp:1610`)。`Items.Clear` 和控件析构时**逐行**触发 |

> **`OnDeletion` 是 `Data` 里那个「归你所有」的对象唯一的释放时机**——它触发时行还在、索引还有效、`Items[AIndex].Data` 还读得到。
> 在此之前 `TTyListItems` 是个 `TCollection`,`Notify` 是 protected 且已被控件自己消费掉,应用除了派生集合类之外**没有任何**钩子,于是每一个这样的载荷都漏掉了。
>
> 控件析构时也会逐行触发,所以析构顺序已相应调整:**先放 `Items`(通知期间控件仍然完整,处理器可以回调),再放 `Header`**。
>
> `OwnerData` 模式下两者都不触发:那里没有集合生命周期可报告,存储本来就是应用自己的。

> **勾选态和选中态一样,按 item index 存,跨排序稳定。**
>
> ⚠️ **`OwnerData` 模式下控件不缓存勾选态。** 点击和 `Space` 算的是 `not Checked[i]`,而 `Checked[i]`
> 读的是你的 `OnGetItemState`。所以你**必须**在 `OnItemChecked` 里改自己的存储 —— 否则
> `GetItemState` 永远返回旧值,勾选框看起来点不动。这是"控件不拥有数据"的必然代价,和
> `OnEdited` 必须自己写回标题是同一回事。

### 排序 / 选择

| 属性 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `SortColumn` | `Integer` | `-1` | `-1` = 不排序 |
| `SortDirection` | `TTySortDirection` | `sdAscending` | |
| `SortKind` | `TTyListSortKind` | `lskText` | 内建比较器用哪种 |
| `AutoSort` | `Boolean` | `True` | 点表头排序 |
| `MultiSelect` | `Boolean` | `False` | |

### 选择相关的 public 成员

| 成员 | 说明 |
|---|---|
| `ItemIndex: Integer` | 焦点项(item index),`-1` = 无。**赋值即独占选中**(focus-selects,同 `TTyTreeView.SetFocusedNode`);赋一个不存在的索引一律变成 `-1`,不会钳到最近的行 |
| `Selected[AIndex]: Boolean` | 选中态(item index)。**置位不移动焦点** —— 它是"选中",不是"聚焦" |
| `SelCount: Integer` | |
| `SelectAll` / `ClearSelection` | |
| `GetNextSelected(var AIndex): Boolean` | 传 `-1` 取第一个,按 item index 升序遍历 |
| `GetItemAt(X, Y): Integer` | 命中测试 → item index,未命中 `-1` |
| `GetHitPart(X, Y): TTyListHitPart` | 命中到哪个部件(表头 / 分隔线 / 标签 / 无) |
| `ScrollIntoView(AIndex)` | |
| `AutoFitColumn(AColumn)` | 把列宽调整到刚好容纳表头标题与单元格文字。**双击列右侧的分隔线**触发同一逻辑 |

> `MultiSelect := False` 折叠选择集时的**确定顺序**:① 焦点项在范围内 → 留它;② 否则若有选中位 → 取**第一个选中位**作为焦点(因为 `Selected[i] := True` 不移动焦点,可能出现"有选中、无焦点",此时静默清空是错的);③ 否则空。

### 事件

| 事件 | 说明 |
|---|---|
| `OnGetItemText` / `OnGetItemImage` / `OnGetItemState` | 虚拟模式取数 |
| `OnCompare` | 自定义比较,收两个 item index |
| `OnColumnClick` | 点击表头分区(松开时触发,拖动列不算;需要列的 `coAllowClick`) |
| `OnSelectItem(Sender; AIndex: Integer; ASelected: Boolean)` | 某一项的选中状态**翻转**了:被选上 → `ASelected = True`,被放开 → `False`。**一次操作会为每一个翻转的项各触发一次** |
| `OnChanging(Sender; AIndex; AChange: TTyItemChange; var AAllowChange: Boolean)` | 选择变化**之前**触发,置 `AAllowChange := False` 即否决——控件不动选择位,后续的 `OnChange` / `OnSelectItem` 也都不发 |
| `OnChange(Sender; AIndex: Integer; AChange: TTyItemChange)` | 变化**之后**触发,说明是哪一项、变的是什么 |
| `OnItemActivate` | 双击 / Enter(没挂这个事件时,Enter 交给窗体的默认按钮) |

`TTyItemChange = (ctText, ctImage, ctState)`——与 LCL 的 `TItemChange` 逐值对应,所以从 `TListView`
处理器里搬过来的 `case AChange of` 不用改就能编译。`ctImage` 是为这份对齐而声明的,**内建数据路径
从不发它**:本控件没有逐项的图像可改(图像是数据源对 `GetItemImageIndex` 的回答),自带图像存储的
后代可以通过 protected 的 `DoChange` 发出来。

`AIndex = -1` 表示**一次没有单一主语的批量变化**(全选、清空选择、框选一片、`MultiSelect` 关闭时的
选择集折叠),对应 LCL 的 `Item = nil`。

> **三个事件槽永远属于应用。** 库内部的行为挂在 protected 虚方法 `DoChange` / `CanChange` /
> `DoSelectItem` 上,不占用 published 的事件——否则应用赋值上去的处理器会静默地什么也不做。
>
> **`OnSelectItem` 现在是状态增量**:重复选中一个已选中的行**不再**触发它(这是 LCL 的行为)。
> 从前它只在"选上"时发,应用**分辨不出"第 3 行被选中了"和"第 3 行被放开了"**——后者根本收不到事件。
> 改选一行现在会收到两次:旧行 `False`、新行 `True`。
>
> **重命名与勾选框有各自的否决口**(`OnEditing` / `OnItemChecked`),不走 `OnChanging`,不会被否决两次。

---

## 7. 交互

- **鼠标**:单击选中;`Ctrl` 加选;`Shift` 区间选;空白处拖拽框选(marquee);双击触发 `OnItemActivate`;拖拽表头分隔线改列宽;点击表头分区排序;滚轮沿当前视图的滚动轴滚动。
  鼠标移到表头分隔线上时光标变为 `crHSplit`,判据与 `MouseDown` 完全相同(都走 `GetHitPart`),所以"光标暗示能拖"和"按下去真能拖"不可能不一致。移开后**恢复应用自己设的 `Cursor`**,而不是粗暴地置为 `crDefault`。
  **双击分隔线** = `AutoFitColumn(该列)`,把列宽调到刚好容纳内容。

> **自适应宽度只采样前 500 行。** 资源管理器会量遍所有行,但 BGRA 的文字测量对一个 10 万行的虚拟列表来说太慢了。普通列表(行数不超过 500)因此是**精确**贴合;超出的部分按前 500 个显示行估算。宽度里还预留了排序箭头的位置(不管当前是否按该列排序),所以点击表头排序时列宽不会跳。
- **键盘**:方向键二维网格导航(图标模式下 ↑↓ 跨行、←→ 跨列;列表模式相反);`Home` / `End`;`PageUp` / `PageDown`;`Ctrl+A` 全选;`Space` 切换选中;`Enter` 触发 `OnItemActivate`(没挂时交给窗体的默认按钮);直接敲字母做**首字母定位**(按屏幕上看到的顺序查找,重复敲同一字母循环到下一个匹配)。报表模式下 `←` / `→` 和横向滚轮(倾斜滚轮)左右滚动。
- **右键**:指针下的项没选中时,先把选中移到它上面(右键菜单针对的就是它);已经选中的项保持原来的选中。
- **多选时按在已选中的行上**(#253,3.0.5):选中不止一行时,不带 `Ctrl` / `Shift` 按在其中一行上,选择不变,这一行成为焦点行(`ItemIndex`);在原地松开,它才变成唯一选中的行,`OnChanging` / `OnChange` / `OnSelectItem` 也在松开时才触发。所以从这次按下开始的拖动,带走的是整组选中的行——宿主在 `OnMouseMove` 里自己发起拖动时读到的也是整组。按在没选中的行上,或者只选中了这一行,仍然是按下就选中。
  下面这些情况松开时不再变成单选,选择保持当时的样子:按住后移动了 `Mouse.DragThreshold` 那么远(控件把它当成拖动,不管拖动是谁发起的);`BeginDrag` 开始了 LCL 拖动;这期间选择被别的途径改了(键盘、`SelectAll`、`ClearSelection`、`Selected[]`、`ItemIndex`,或者行数变了);按了 `Esc`、别的鼠标键,转了滚轮;鼠标捕获被拿走(切到别的窗口、弹出模态框);松开时指针不在按下的那一行上。
- **项状态**:`lisCut` 的图标画成半透明(和资源管理器里剪切的文件一样);`lisDisabled` 的项按 `TyListViewItem:disabled` 样式画,点它不选中、不勾选。

---

## 8. 自定义绘制

```pascal
protected
  procedure RenderItem(P: TTyPainter; AIndex: Integer; const ACell: TRect;
    const AStyle: TTyStyleSet; AStates: TTyStateSet); virtual;
```

后代重写它即可接管单项的绘制。`ACell` 是客户区坐标,`AStyle` 是已按 `AStates` 解析好的 `TyListViewItem` 样式。这是 `TTyTreeView` 一直没有的 per-item 接缝(它的 `RenderTo` 非虚且绑死节点)。

---

## 9. 设计取舍

- **单元格尺寸恒定。** 这是 O(1) 闭式虚拟化窗口(`TyListVisibleRange` 不遍历任何项)的前提。因此**不支持可变行高与单元格自动换行** —— 需要那些就得引入 TreeView 那套位置缓存。
- **几何全在纯函数里。** 布局、命中、网格导航、框选、首字母定位、排序比较器都在 `tyControls.ListView.Layout`,无窗口、无 painter、可无头单元测试。`TyListItemRect` 是绘制与命中**唯一**的几何来源,`TyListItemAt` 内部回调它做 `PtInRect` 校验 —— 两者不可能漂移。
- **列的横轴同理。** report 模式下列的屏幕跨度只出自 `TyColumnSpan`(`tyControls.Columns.pas`):
  报表行、表头格、网格竖线三处绘制,以及 `ColumnFromPosition` / `DetermineSplitterIndex`
  两个命中函数,都从它取 `Left`/`Right`,自己不算坐标。它取的是**原点**而不是滚动量 ——
  正因如此,本控件的 `FOffsetX >= 0`(传 `-FOffsetX`)与 `TTyTreeView` 的 `FOffsetX <= 0`
  (传 `+FOffsetX`)才能共用同一个公式,而不必各写一遍符号。
- **而且只有一个坐标空间:设备像素。** 两个命中函数收的 `(AX, AOriginX, APPI)` 就是绘制端
  交给 `Span()` 的同一组参数,所以命中回答的边界**就是**画出来的那条边界。它们曾经先把
  设备坐标折算成逻辑像素再比较,同一条边界因此被取整两次:实测 PPI 120/144/168/192 ×
  列宽 100..109 共 50 组里有 22 组,某一列的最后一个设备像素会被命中成下一列。
  `DetermineSplitterIndex` 的 ±3/5 容差是个**逻辑**量(它描述的是手感,不是像素),
  在函数内部按 APPI 放大,所以高分屏上抓手的物理宽度不变。
- **富缩略图网格不属于这里。** 图标/平铺只做定尺流式格。

---

## 10. 右到左布局(RTL)

`BiDiMode := bdRightToLeft` 时本控件整体镜像。`BiDiMode` **不 published**(全库统一,见
[`docs/rtl.md`](../rtl.md)),从代码或从窗体继承设置。

**会动的:**

| 部位 | 镜像后 |
|---|---|
| report 列轴 | 第 0 列贴视口**右**缘,其余向左排;表头格、报表行、格线、拖列浮标同源 |
| 列分隔线 / 拖宽抓手 | 是一列的**左**缘;向左拖是**变宽** |
| 表头 | 标题靠右,排序三角与列图标换到单元格的阅读起点(右侧) |
| 行内容 | 复选框、图标在主列的**右**端,文字向左让开它们 |
| 图标 / 小图标 / 平铺 / 列表 四种流式布局 | 单元格从右往左铺;`lvsList` 的第一条竖列贴右缘 |
| 分组布局 | 与平铺同一次反射 —— 两份算术,一个反射点 |
| 框选 | 跟着单元格走 |
| `←`/`→` | 跟着眼睛:`→` 走到物理右边那一格,也就是**前一项**。`Home`/`End`/`PageUp`/`PageDown` 是逻辑首尾,不翻 |

**不动的,而且是有意的:**

- **竖滚动条仍在右缘。** 反射轴是**视口** `[0, ViewportW)`,滚动条槽在视口之外;把它挪到
  左边就要移动这条轴,于是本文件里每一处满宽表达式前面都要加同一个非零常量。
  `plans/2026-08-04-rtl-mirroring-scope.md` §5 第 7 条把"条在错的一边"排为**最显眼、
  因而最安全**的漏项。由 `tests/test.rtl.pas` 的 `TRtlExclusionTest` 钉住:
  滚动条的边与反射轴必须一起改。
- 容器不镜像子控件的 `Align`/`Anchors` 布局(全库规则,见 `docs/rtl.md`)。

**后代**:`TTyShellListView` 不覆写 `RtlLayout` —— 它只换了五个数据访问器和列宽分配,
一个 x 也没有自己算。加后代时先问这句话:**它自己算 x 吗?** 算,就覆写成 `False`
(与 `TTyListBox.RtlRowLayout` 同一条约定)。

守卫在 `tests/test.rtl.pas` 的 `TRtlListViewTest`:列命中逐像素扫过整条表头,
流式命中逐像素扫过整行,两者都与**渲染出来的像素**(格线、选中填充)对齐,
不是与它自己的几何函数对齐。

---

## 11. 示例

见 [examples/classic/listview](../../examples/classic/listview/)。
