# TTyListBox — API 参考

## 1. 概述

`TTyListBox` 是 TyControls 库中的主题化列表框控件，继承自 `TTyCustomControl`。典型用途：显示一组文字条目，用户可通过鼠标或键盘选中其中一项。当条目数量超过可见区域时，右侧会自动出现一个内嵌的 `TTyScrollBar`；条目数量足够少时，滚动条自动隐藏。

---

## 2. 单元与 typeKey

| 项目 | 值 |
|------|-----|
| 单元 | `tyControls.ListBox` |
| typeKey（列表框本体） | `TyListBox` |
| typeKey（每一行条目） | `TyListItem` |
| 基类 | `TTyCustomControl`（继承自 `TCustomControl`） |
| 默认尺寸 | 160 × 120（逻辑像素） |

```pascal
uses tyControls.ListBox;
```

---

## 3. 属性表

### published 属性

| 属性 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `Items` | `TStrings` | `''`（空列表） | 条目集合。**类型是抽象的 `TStrings`（对齐 LCL `stdctrls.pp:435`）**，所以 `LB.Items := Memo.Lines` / `:= 任意 TStrings` 这种日常写法能直接编译；以前声明成具体的 `TStringList`，这一句是硬编译错误。底层仍是 `TStringList`（`Sorted` 就骑在它上面），需要 `TStringList` 独有成员（尤其是挂 `OnChange` 钩子）时用只读的 `ItemsList` 拿到同一个对象。通过赋值触发整体替换（`Assign`），同时校正 `TopIndex` 与 `ItemIndex`，自动更新滚动条并重绘。直接调用 `Items.Add` / `Items.Clear` 等方法也有效，但不触发自动夹取——`TopIndex` 会在下次重绘（`Paint` → `UpdateScrollBar`）时自动收敛到合法范围。 |
| `ItemIndex` | `Integer` | `-1` | 当前焦点行（光标行）的从 0 起始的索引；`-1` 表示无焦点。写入等价于调用 `SelectItem`：范围外的值被夹为 `-1`，并触发 `EnsureSelectionVisible`、滚动条更新及 `OnChange`。 |
| `MultiSelect` | `Boolean` | `False` | 是否允许多选。`False` 时为单选模式，行为与旧版相同；`True` 时启用多选，`Selected[]`、`SelCount`、`ClearSelection`、`SelectAll` 等多选方法生效。切换此属性会清空所有选择位。 |
| `ItemHeight` | `Integer` | `24` | 每行条目的逻辑像素高度；写 `0` 回到默认行高（跟随主题的 `--item-height`，和 LCL 一样），负数不接受；写入时触发滚动条更新和重绘。实际像素高度在绘制时按 PPI 缩放。**逐行不同高度**见下面的 `RowHeight`。 |
| `ScrollWidth` | `Integer` | `0` | **（LCL 同名，`stdctrls.pp:676`）** 一行内容的**逻辑像素宽度**。`0` = 行与列表框等宽，不横向滚动；比列表框**宽**时底部出现横向滚动条，可以把行里放不下的那一段滚进来；比列表框窄时无效（行不会比它所在的框还窄）。<br>**这是一个你自己设的数，不是量出来的**：LCL 与本控件都不会去遍历条目找最长的一条，因为字符串是应用的，只有应用知道自己怎么画（带色块或图标的行比它的文字宽）。要自适应就自己量出最宽的一行赋进来。 |
| `TopIndex` | `Integer` | `0` | 当前最顶部可见行的索引，范围 `[0, MaxTopIndex]`，写入时自动夹紧。直接改 `Items` 后 `TopIndex` 会在下次更新时自动收敛。 |
| `ScrollBarAutoHide` | `TTyScrollBarAutoHide` | `sbahDefault` | 内嵌的那一条（或两条）滚动条闲下来之后要不要淡出，转发给它们。默认跟主题走，三个值的含义与主题令牌见 [scrollbar.md](scrollbar.md) §7。`TTyValueListEditor` 从本控件继承，同样有这个属性。 |
| `Sorted` | `Boolean` | `False` | **（API parity 新增）** 为 `True` 时 `Items` 保持升序（不区分大小写）。切换时按**文本**快照当前选择（单选 / 多选均支持），重排后再依文本重新定位选中项——保持同一逻辑选择且**不**触发 `OnChange`。 |
| `OnChange` | `TNotifyEvent` | `nil` | 选中行变化时触发（`SelectItem` 中，仅当 `ItemIndex` 真正变化时触发）。 |
| `OnSelectionChange` | `TTySelectionChangeEvent` | `nil` | **（LCL 同名同形,`stdctrls.pp:668`）** `(Sender; AUser: Boolean)`。与 `OnChange` **并行**触发（不是取代它，已有的监听者不必迁移），多带一个 `AUser`：鼠标 / 键盘引起的为 True，代码写 `ItemIndex` / `Selected[]` 等引起的为 False。双向绑定的处理器靠它区分「用户改的」和「我自己刚写进去的」，不必再在每个调用点挂私有的 updating 布尔。 |
| `ExtendedSelect` | `Boolean` | `True` | **（LCL `stdctrls.pp:642` 同名同默认）** 多选时鼠标遵循哪一套规矩。True = 扩展多选：普通点击**替换**选择，Ctrl 切换单行，Shift 选区间。False = 简单多选：**每次普通点击就切换那一行**，不需要任何修饰键——触摸屏 / kiosk 上唯一能用的一套。只管鼠标；方向键导航两种模式一样。 |
| `TabStop` | `Boolean` | `True` | 是否参与 Tab 键导航（构造时自动置为 `True`）。 |
| `Align` | `TAlign` | — | 父容器内的停靠方式。 |
| `Anchors` | `TAnchors` | — | 锚点布局。 |
| `StyleClass` | `string` | `''` | CSS 变体类名。 |
| `Controller` | `TTyCustomStyleController` | `nil`（全局默认） | 关联的样式控制器。 |

### 继承的通用成员

TTyListBox 继承自 `TTyCustomControl`（`tyControls.Base`）的通用状态机制，参见 [stylecontroller.md](stylecontroller.md)。**基线事件集**（Tier A + Tier B）全部暴露——见 [../events.md](../events.md)。

> **`Columns` 已延后（deferred）：** 多列布局（原生 `TListBox.Columns`）**未实现**，本批次不提供该属性；当前 ListBox 始终为单列垂直布局。

---

## 4. 方法与事件

### public 方法

#### `procedure SelectItem(AIndex: Integer)`

选中指定索引的条目。若索引越界（`< 0` 或 `>= Items.Count`），则 `ItemIndex := -1`。方法内部：

1. 确定新索引（合法则保留，否则 `-1`）；
2. 若新索引与当前相同则退出（无操作）；
3. 更新 `FItemIndex`；
4. 调用 `EnsureSelectionVisible`（自动调整 `TopIndex` 使选中行可见）；
5. 调用 `UpdateScrollBar`；
6. 触发 `Invalidate`；
7. 若 `OnChange` 已绑定则触发。

#### `function VisibleRows: Integer`

返回当前控件高度下可见的完整行数（`Height div ScaledItemHeight`，最小为 1）。使用 `Height`（而非 `ClientHeight`）以便在无句柄的测试环境中也能正确运行。

#### `property Selected[AIndex: Integer]: Boolean`（读写，非 published）

读取或设置第 `AIndex` 行的选中位。

- **多选模式（`MultiSelect = True`）：** 直接读写内部 `FSelected` 位数组；写入时若值有变化则触发 `Invalidate` 和 `OnChange`。
- **单选模式（`MultiSelect = False`）：** 读取返回 `AIndex = ItemIndex`；写入 `True` 等价于 `SelectItem(AIndex)`；写入 `False` 时，**若该行正是当前选中行则取消选中**（`SelectItem(-1)`，对齐 LCL `customlistbox.inc`），否则无操作。早前写 `False` 一律直接返回，于是 `Selected[i] := False` 在大多数列表框实际运行的模式里是个静默空操作。

索引越界时读取返回 `False`，写入无操作。

#### `function SelCount: Integer`

返回当前选中的行数。多选模式下统计 `FSelected` 中为 `True` 的位；单选模式下返回 `0`（无选中）或 `1`（有选中）。

#### `procedure ClearSelection`

清除选择，**两种模式都有效**：多选模式下清掉所有选中位（有位被清除才触发 `Invalidate` 和 `OnChange`）；单选模式下等价于 `SelectItem(-1)`。单选列表框也有"一个选择"，"清除选择"是个有意义的请求；早前它在单选模式下直接返回，于是这个方法**只有恰好开了 `MultiSelect` 时才做事**。

#### `procedure SelectAll`

选中所有行（仅多选模式有效；单选模式下直接返回——单选框装不下"全部"）。若有任何位被设置则触发 `Invalidate` 和 `OnChange`。

#### 控件级列表方法（API parity 新增）

每个 LCL 列表控件都有、而本控件从前没有的一组控件级方法——移植代码光是方法名就编译不过。

| 方法 | 说明 |
|------|------|
| `procedure Clear` | 清空 `Items` 并刷新滚动条。`Items.Clear` 触发的 `ItemsChanged` 已经负责重整 `FSelected` 位图、把越界的 `ItemIndex` 夹回 `-1`、拉回 `TopIndex`，所以这里买到的主要是**名字**。**不**触发 `OnChange`（LCL 的 `Clear` 同样不报告选择变化）。 |
| `procedure AddItem(const AItem: string; AnObject: TObject)` | 追加一行及其关联对象，转发 `Items.AddObject`。 |
| `function Count: Integer` | 行数，转发 `Items.Count`。 |
| `function ItemRect(AIndex: Integer): TRect` | 第 `AIndex` 行**实际绘制**所在的设备像素矩形（相对客户区，含滚动偏移）。索引越界返回空矩形 `(0,0,0,0)`；**滚出视野的行返回的是客户区之外的坐标（可能为负），不是空矩形**——要判断是否可见请自行与 `ClientRect` 相交。与绘制共用同一套 `ScaledItemHeight` / `ContentTopOffset`，因此在行上叠编辑器或弹层不会与实际行错位。 |
| `function GetIndexAtY(AY: Integer): Integer` | `ItemRect` 的逆运算：设备 y 坐标 → 行索引（转发命中测试用的同一个 `RowAtY`）；落到任何行之外返回 `-1`。 |
| `function DeleteSelected: Integer` | 删除所有选中行并返回删除条数。多选模式下**从后往前**删（否则删掉第一行后后面的索引全部错位）；单选模式下删当前 `ItemIndex` 行。删过就把 `ItemIndex` 置 `-1`、更新滚动条并触发 `OnChange`；滚动位置尽量保持，不会跳回顶部。 |
| `procedure LockSelectionChange` / `UnlockSelectionChange` | **（LCL `stdctrls.pp:625/631`)** 把一段批量的程序化改动括起来，其中每一次 `OnSelectionChange` 都报 `AUser = False`，不论改动实际由什么产生。注意它**降级标志、不吞事件**（LCL `customlistbox.inc:360` 就是这么做的）：只关心用户编辑的处理器因此保持正确，而镜像整个选择的处理器仍能看到每一次变化。引用计数，成对使用。 |
| `property ItemsList: TStringList` | `Items` 背后的那个 `TStringList` 本体（同一个对象，别 Free、别换掉）。`Items` 为对齐 LCL 声明成 `TStrings`，而 `TStringList` 有一个成员是别人真正需要的：`OnChange`——想知道「列表本身变了」只能从这里挂。 |
| `procedure SelectRange(ALow, AHigh: Integer; ASelected: Boolean)` | 把闭区间 `[ALow..AHigh]` 整体设为选中 / 未选中（顺序颠倒会自动交换，端点自动夹紧）。**非多选模式下为空操作**——单选框装不下一个区间，而"悄悄只选一端"比什么都不做更糟。有位变化才触发 `Invalidate` 和 `OnChange`。 |
| `function GetSelectedText: string` | 选中行的文本，按行序以换行连接（单选模式返回当前行文本，无选中则空串）——"复制选区"这类命令要的就是它。 |

---

## 5. 键盘与交互

### 单选模式（`MultiSelect = False`）

| 按键 | 行为 |
|------|------|
| `↑`（Up） | 选中前一条目（到达第 0 项后停在第 0 项） |
| `↓`（Down） | 选中后一条目（到达末项后停在末项） |
| `PageUp`（`VK_PRIOR`） | 向上翻一页（`ItemIndex -= VisibleRows`，夹至 0） |
| `PageDown`（`VK_NEXT`） | 向下翻一页（`ItemIndex += VisibleRows`，夹至末项） |
| `Home` | 选中第 0 项 |
| `End` | 选中最后一项 |

以上键通过 `SelectItem` 实现，自动触发 `EnsureSelectionVisible` 与 `OnChange`。

键盘（包括下面的按字母查找）改变了选中时还会触发 `OnClick`，和 LCL 的列表框一样；没改变选中的按键不触发。

| 按键 | 行为（两种模式都一样） |
|------|------|
| 字母 / 数字 | 按字母查找：选中下一个以键入内容开头的条目（不分大小写）；连续键入会缩小范围，停顿约 600 ms 后重新开始 |
| `←` / `→` | 有横向滚动条时左右滚动；没有时不处理 |

### 多选模式（`MultiSelect = True`）

多选模式下引入"锚点（anchor）"概念：锚点是最后一次普通点击或不带 Shift 的键盘移动时确定的行索引，`Shift+方向键/翻页键` 从锚点到当前行构成选中区间。

| 按键 | 行为 |
|------|------|
| `↑` / `↓` / `PageUp` / `PageDown` / `Home` / `End` | 移动焦点行，**清除所有选中位**，仅选中新焦点行，并将锚点设为新焦点行 |
| `Shift+↑/↓/PageUp/PageDown/Home/End` | 移动焦点行，**选中从锚点到新焦点行的连续区间**（区间外清除） |
| `Space` | 切换焦点行的选中位（不移动焦点，不影响其他行）；将锚点设为当前焦点行 |

多选模式下，控件有焦点时焦点行（`ItemIndex`）画一圈边框，颜色取列表框的焦点环颜色（主题没有焦点环时取该行文字色）——`ExtendedSelect = False` 时方向键只移动这个焦点行，不改选中。

### 鼠标交互

| 操作 | 单选模式 | 多选模式 |
|------|----------|----------|
| 普通左键点击 | 选中该行 | 清除所有选中，选中该行；锚点 = 该行 |
| `Ctrl+左键点击` | — | 切换该行选中位；焦点 = 锚点 = 该行 |
| `Shift+左键点击` | — | 选中从锚点到该行的连续区间；焦点 = 该行 |
| 按住左键拖动 | 选中跟着指针走 | `ExtendedSelect = True`：从锚点到指针所在行的区间；`False`：不拖选 |
| 鼠标左键点击（通用） | 点击后尝试获取键盘焦点 | 同左 |
| 滚轮上 | `TopIndex -= 3`（不改变 `ItemIndex`） | 同左 |
| 滚轮下 | `TopIndex += 3` | 同左 |
| 横向滚轮（倾斜滚轮）/ `Shift+滚轮` | 有横向滚动条时左右滚动 | 同左 |

---

## 6. 状态与主题

### 列表框本体：typeKey `TyListBox`

| 状态 | 触发条件 |
|------|----------|
| `:hover` | 鼠标悬停在控件上 |
| `:focus` | 控件拥有键盘焦点 |
| `:active` | 鼠标左键按下 |
| `:disabled` | `Enabled = False` |

### 条目子部件：typeKey `TyListItem`

每一行条目使用独立 typeKey `TyListItem` 解析样式，支持两个状态：

| 状态 | 含义 |
|------|------|
| `:hover` | 鼠标当前悬停在该行（非选中行） |
| `:active` | 该行为当前选中行（`ItemIndex` 等于该行索引） |

普通行使用 `TyListItem` 基础规则（无伪类）。

### light.tycss 示例规则

```css
TyListBox {
  background: var(--surface);
  border-color: var(--border);
  border-width: 1px;
  border-radius: var(--radius);
  padding: 2px;
}
TyListBox:hover    { border-color: darken(--border, 10%); }
TyListBox:focus    { border-color: var(--accent); outline: 2px var(--focus-ring); }
TyListBox:disabled { opacity: 0.5; }

TyListItem {
  background: alpha(#000000, 0);   /* 普通行透明 */
  color: var(--on-surface);
  border-radius: var(--radius);    /* 圆角行（Batch ④） */
  padding: 4px;                    /* 行内缩，使圆角行背景不贴满边缘 */
}
TyListItem:hover  { background: darken(--surface, 5%); }
TyListItem:active { background: var(--accent); color: #FFFFFF; }
TyListItem:disabled { color: var(--muted); }   /* 被 ItemEnabled 关掉的单行(勾选列表、富行列表) */
```

> **圆角行（Batch ④）：** `TyListItem` 现内置 `border-radius: var(--radius)` 与 `padding: 4px`，使悬停 / 选中行呈现圆角胶囊外观（而非贴满整行宽度的直角条）。`padding` 让行背景沿四周内缩留白，与 `TyListBox` 自身的圆角风格一致。要回到旧版直角满宽行，把 `TyListItem { border-radius: 0; padding: 2px 4px; }` 即可。

### 内嵌滚动条

当 `Items.Count > VisibleRows` 时，右侧自动出现一个宽度为 12 逻辑像素（DPI 缩放后为物理像素）的 `TTyScrollBar`；条目减少到可见行内后自动隐藏。滚动条与列表框共用同一 `Controller`，样式由 `TyScrollBar` 规则决定。

`ScrollWidth` 超过列表框宽度时，底部再出现一条同样厚度的横向滚动条（`Align = alBottom`）。**两条条是一起结算的**：各自占掉的槽都要从对方的可视区里扣（横条吃掉一行的高度，竖条吃掉一行的宽度），所以判定跑两遍——一遍只能拿到对方还没让出槽时的尺寸。两条同时出现时，横条占满整宽、竖条让出右下角（LCL 的对齐引擎先排 `alBottom` 后排 `alRight`），这也是各平台列表框的排法。

横向滚动的三件事，缺一不可：

| 责任 | 落在哪 |
|---|---|
| 槽从**另一根轴**的可视区里扣 | `ViewportHeight`（横条的带子不算进行数），`RowContentBounds`（竖条的槽不算进行宽） |
| 行沿滚动轴**延伸到内容宽度** | `RowContentBounds` 把行右端推到 `ScrollWidth`；只裁到可视宽的话根本没有可滚的东西 |
| 原点**跟着偏移走** | `RowContentBounds` 把行的**前导**边按偏移平移；绘制时的硬裁剪负责把溢出的部分挡在框外 |

**RTL 下前导边是右边**：内容从右端起、向右滑，所以偏移加在 `Right` 上。两边都按左端算的话，镜像列表会往反方向滚——用户要行首，给的是行尾。

**滚动手势**：拖条、点箭头（一次一个字号，取自主题的 `font-size`，不是 1 像素）、点轨道翻一页，以及 **Shift + 滚轮**横向滚。普通滚轮仍是纵向。

---

## 7. 代码示例

```pascal
uses
  tyControls.Controller, tyControls.ListBox;

// 加载主题
TyDefaultController.LoadTheme('themes/light.tycss');

// 创建列表框
var LB: TTyListBox;
LB := TTyListBox.Create(Self);
LB.Parent := Self;
LB.SetBounds(24, 24, 200, 120);
LB.ItemHeight := 24;
LB.Items.Add('苹果');
LB.Items.Add('香蕉');
LB.Items.Add('芒果');
LB.Items.Add('草莓');
LB.Items.Add('蓝莓');
LB.ItemIndex := 0;           // 默认选中第一项
LB.OnChange := @OnListChange;

procedure TMainForm.OnListChange(Sender: TObject);
begin
  with Sender as TTyListBox do
    ShowMessage('选中：' + Items[ItemIndex]);
end;
```

完整可运行示例参见 `examples/classic/listbox/umain.pas`。

---

## 8. 注意事项

1. **直接修改 Items 后的 TopIndex 收敛：** 直接调用 `Items.Add` / `Items.Delete` / `Items.Clear`（不经过 `SetItems`）时，不会立即夹取 `TopIndex`；夹取在下次 `Paint`（→ `UpdateScrollBar`）时发生。若需立即同步，可在修改后手动赋值 `LB.Items := LB.Items`（等价于 `SetItems`）或直接设置 `LB.TopIndex := LB.TopIndex`。
2. **ItemIndex 越界不报错：** 赋值越界值会被静默转换为 `-1`（无选中），不引发异常。
3. **VisibleRows 使用 Height 而非 ClientHeight：** 在无原生句柄的测试或离屏渲染环境中，`ClientHeight` 可能滞后；`VisibleRows` 始终使用 `Height`，两者在运行时 `BorderStyle = bsNone` 的控件上相等。
4. **滚动条宽度影响条目宽度：** 条目绘制区域会减去滚动条宽度（12 逻辑像素），确保文字不被遮盖。
5. **MultiSelect 切换重置选择：** 将 `MultiSelect` 从 `True` 改回 `False`（或反之）会清空所有 `FSelected` 位，但不重置 `ItemIndex`。
6. **SelectAll / SelectRange 仅在多选模式有效：** 单选模式下这两个方法直接返回不做任何操作。`ClearSelection` **两种模式都有效**（单选模式下等价于 `ItemIndex := -1`）。
7. **Selected[] 非 published：** `Selected` 属性数组为 `public`，不可在 `.lfm` 中序列化；需在运行时代码中访问。
8. **OnChange 在多选操作时亦触发：** 鼠标 Ctrl/Shift 点击、键盘 Shift 扩展选区、Space 切换、`ClearSelection`、`SelectAll`、`SelectRange`、`DeleteSelected` 均在选择实际变化时触发 `OnChange`。控件级的 `Clear` 是例外——它不报告选择变化。

---

## RTL 镜像（`BiDiMode = bdRightToLeft`）

| 动的 | 怎么动 |
|---|---|
| 滚动条 | `Align` 改为 `alLeft`，停靠到**左**边缘 |
| 行矩形 | 让出的槽从右端换到左端（`RowContentBounds`），行宽不变 |
| 行文字 | 贴右端；`padding-left` 作为**前导**内距，物理上换到右边 |
| 内嵌行内容（勾选框、色块） | 见 `checklistbox.md` / `colorlistbox.md` |

滚动条的 `Align` 在**每次** `UpdateScrollBar` 都重写一遍，而不是创建时写一次：`BiDiMode` 运行时可改，而 LCL 的 `CMBiDiModeChanged` 只是重绘、通知子控件、`AdjustSize`，没有一样会重跑一个手写的 `Align`。控件因此覆写了 `CMBiDiModeChanged` 回到 `UpdateScrollBar`——不然就是"行换了边、条没换"。

**LCL 的对齐引擎不认 BiDi**，`alRight` 在镜像窗体上仍然是右边缘，所以哪一边是显式选的，`RowContentBounds` 按同一个选择内缩行矩形。绘制与命中读的是同一个函数，这是勾选列能安全镜像的前提。

---

## 逐行不同高度：`RowHeight`

```pascal
function RowHeight(AIndex: Integer): Integer; virtual;   // protected，逻辑像素
```

行循环在 `TTyListBox.RenderTo` 里，`ItemRect` / `RowAtY` / `VisibleRows` / `MaxTopIndex` / 滚动条量程**全部**改从这一个方法取行高。所以要做"一行一行文字、另一行两行文字"的列表，**只需覆写这一个方法**——绘制与命中测试会一起跟上，不存在画对了点错行的中间状态。

- 默认实现返回 `ItemHeight`，所以不覆写它的类与以前**逐字节相同**。
- 返回值 `< 1` 会被夹到 1。高度为 0 的行不是行，是走不动的行遍历。
- **`AIndex` 可能越界**：行遍历会故意数过列表末尾（空列表也要能回答"这个框装得下几行"，`VisibleRows` 一直是这个语义，`MaxTopIndex` 拿它去减 `Items.Count`）。覆写时不要假设 `Items[AIndex]` 存在。
- `MaxTopIndex` 是**从最后一行往回**数出来的，不再是 `Count - VisibleRows`：决定列表能翻到多深的是**末尾那几行**的高度，而它们不必和光标底下那几行一样高。行高一致时两者等值。

组合框家族通过它把 `OnMeasureItem` 接了进来（`csOwnerDrawVariable`，见 `combobox.md` §8.1.1）。

---

### 后代的边界

`RtlRowLayout` 是**按类**回答的（`protected virtual`，默认 `IsRightToLeft`）：本控件有十五个后代，各自在 `PaintItemContent` 里切自己的槽位。凡是自己**再算一遍 x**（而不是从传进来的行矩形里切）的后代，必须覆写它返回 `False`，否则基类翻了行、它的命中没翻。`TTyValueListEditor` 就是这样一个，已经覆写；组合框家族的弹出列表没有 x 命中，只是内部槽位还没镜像——那是外观问题，不会点错。详见 `docs/rtl.md`。
