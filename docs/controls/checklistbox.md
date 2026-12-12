# TTyCheckListBox

## 1. 概述

TTyCheckListBox 是**每行带勾选框的列表框**。继承自 [TTyCustomListBox](listbox.md),覆写 `PaintItemContent` 在每行左侧画一个勾选框 + 文字。**勾选状态存在 `Items.Objects[i]`(0/1)**,与条目天然对齐(排序 / 删除都跟着走,不会错位)。点击勾选框列、或在选中行按**空格**即可切换;其余选择行为同 `TTyListBox`。勾选框外观取自 `'TyCheckBox'` 主题。

---

## 2. 单元与 typeKey

| 项目 | 值 |
|------|-----|
| 单元 | `tyControls.CheckListBox` |
| typeKey | `'TyListBox'` / `'TyListItem'`(行)+ `'TyCheckBox'`(勾选框)+ `'TyCheckListHeader'`(标题行)|

标题行的样子由两个令牌决定,见 §3.2。

```pascal
uses tyControls.CheckListBox;
```

---

## 3. 属性 / 方法 / 事件

| 成员 | 说明 |
|------|------|
| `Checked[AIndex]: Boolean` | 读 / 写第 i 行的勾选状态。**读的时候 `cbGrayed` 算「已勾选」**(即「不是全关」,对齐 LCL `checklst.pas:279-282`);写 True/False 直接落到 `cbChecked` / `cbUnchecked`。 |
| `State[AIndex]: TCheckBoxState` | 完整三态:`cbUnchecked` / `cbChecked` / `cbGrayed`。**「部分选中」的行**(子项不一致的父行)以前根本没法表达。 |
| `ItemEnabled[AIndex]: Boolean` | 单独禁用某一行:按主题的 disabled 行样式渲染,点击和空格都切不动它。选项表里有些选项不可用(授权限制、互斥)时,不必再删行或在事件里跟控件较劲。 |
| `AllowGrayed: Boolean` | **published**,默认 False。用户切换时是否经过 `cbGrayed`。与 `TTyCheckBox` 同名同默认。 |
| `Toggle(AIndex)` | 按状态环推进一格:关→开→关;`AllowGrayed` 打开时 关→灰→开→关(LCL `NextStateMap`)。**禁用行不动**。 |
| `CheckAll(AState, aAllowGrayed=True, aAllowDisabled=True)` | 把所有行置为 `AState`;两个开关分别用于跳过已是 `cbGrayed` 的行、跳过被 `ItemEnabled` 关掉的行。 |
| `Items.BeginUpdate` / `Items.EndUpdate` | 连续写入 `Checked[]`、`State[]` 或 `ItemEnabled[]` 时，状态立即生效，重绘请求合并到最外层 `Items.EndUpdate`。请在 `finally` 中结束更新。`CheckAll` 自带批量更新。 |
| `CheckedCount: Integer` | 已勾选的行数(`cbGrayed` 计入)。 |
| `OnClickCheck: TNotifyEvent` | 用户点复选框或按空格切换了某行时触发；代码里调 `Toggle` / 写 `Checked[]` 不触发，和 LCL 一样。 |
| `Header[AIndex]: Boolean` | **(LCL / VCL 同名)** 把一行设成**标题行**:它是下面几行的分组标题,不是条目。画成一条底带,没有勾选框;不能勾选(点击、空格、`Toggle`、`CheckAll`、写 `State[]` 都不动它,`State[]` 读出来总是 `cbUnchecked`);也不能选中,方向键会跳过它,`ItemIndex` 指向它时落到它后面的第一个条目。一行变成标题行时,原来的勾选和选中都会去掉。 |
| `HeaderColor` / `HeaderBackgroundColor: TColor` | **published**,默认 `clDefault`(跟主题)。这个列表标题行的文字色和底色。它们是 `StyleOverride` 里两个令牌的视图(见 §3.2),所以 `.lfm` 里存的是 `StyleOverride`,这两个属性本身不存。写 `clDefault` 交还给主题。 |

另继承 `TTyCustomListBox` 的 `Items` / `ItemIndex` / `OnChange` / 多选 等,以及 `Style` / `OnDrawItem` / `OnMeasureItem`(自绘)、`Columns`(多列)、`TabWidth`(制表位),见 [listbox.md](listbox.md) §9、§11、§12。

**自绘时勾选框仍由控件画。** `OnDrawItem` 拿到的矩形是勾选框右边的文字区(LCL 和 VCL 也是把矩形移过勾选框再交给处理器)。原因:切换勾选的点击是按控件画的那个方块来判定的,要是让处理器把勾选框画到别处,看上去能点的地方其实点不动。标题行没有勾选框,处理器拿到整行,底带已经画好。

**没有虚拟模式。** 勾选状态和行一起存在 `Items` 里,虚拟的行没有地方放它:在这里设 `lbVirtual` 等于 `lbStandard`,`lbVirtualOwnerDraw` 等于 `lbOwnerDrawFixed`。

### 3.1 逐行状态存在哪

三样东西打包在同一个 `Items.Objects[i]` 里:

| 位 | 含义 |
|----|------|
| 0-1 | `Ord(State)` |
| 2 | 禁用位(**0 表示启用**) |

这样 `nil`(没碰过的行)天然等于「启用 + 未勾选」,而且历史上只写 0/1 的列表原样读得对。

**标题行标记不在 `Objects[]` 里**,而是控件自己在每行旁边存的一个字(基类的 `RowTag`),插入、删除、`Exchange`、`Move`、排序时都跟着行走;`Clear` 之后、`Add` / `Insert` / 整体赋值进来的行都不是标题行。所以应用在 `Objects[]` 里放的小整数编号(比如 9、12)不会把一行变成标题行。

> **已知的老问题:** 勾选状态和禁用位仍在 `Objects[]` 的低三位里。应用在 `Objects[]` 里存 1 到 7 这样的小整数时,会被读成勾选、灰色或禁用(8 及以上、以及真正的对象指针都不受影响)。

### 3.2 标题行的样子

```css
:root {
  --checklist-header-color:      var(--on-surface);
  --checklist-header-background: alpha(var(--on-surface), 0.08);
}
TyCheckListHeader { background: var(--checklist-header-background); color: var(--checklist-header-color);
                    font-weight: var(--font-weight-bold); padding: var(--pad-control); }
TyCheckListHeader:disabled { color: var(--muted); }
```

底带是文字色的一层淡色,浅色、深色列表上都看得出是一条带子。规则在基础主题里,所以每个内置皮肤都用各自的颜色画出来。改所有列表:在主题里改两个令牌(或整条 `TyCheckListHeader` 规则);改一个列表:设它的 `HeaderColor` / `HeaderBackgroundColor`,或在它的 `StyleOverride` 里写这两个令牌。VCL 默认用提示框的颜色(`clInfoText` / `clInfoBk`),这里改成跟主题走。

> **应用自己的对象放进 `Items.Objects[]` 时**:凡是落在上述位以外的值都不认作状态,该行按「启用 + 未勾选」读,
> 下一次写会**整槽覆盖**而不是就地改低位。以前是「非 0 就算勾上」,于是每个挂了应用对象的行一出场就是勾选的。

---

## 4. 交互

- **点击勾选框列**(行左侧约一个行高宽的区域)→ 选中该行 + 切换勾选。
- **空格键**(选中行)→ 切换勾选。禁用行上空格**仍被吃掉**(该行就是当前行,放行会触发窗体的默认按钮)。
- 点击文字区 → 只选择(不切换)。
- 被 `ItemEnabled[i] := False` 关掉的行:点击、空格、`Toggle` 都不动它,并按 disabled 样式渲染(行文字用 `TyListItem:disabled` 的禁用色,勾选框用 `TyCheckBox:disabled`)。
- 标题行:点它既不选中也不切换,鼠标移上去也不高亮;方向键跳过它。
- 多列(`Columns > 0`)时每一格都有自己的勾选框,点哪一格的框切换哪一行。

---

## 5. 代码示例

```pascal
uses tyControls.Controller, tyControls.CheckListBox;

var CL: TTyCheckListBox;
CL := TTyCheckListBox.Create(Self);
CL.Parent := Self;
CL.SetBounds(20, 20, 180, 200);
CL.Items.Add('选项 A');
CL.Items.Add('选项 B');
CL.Checked[0] := True;
// if CL.CheckedCount > 0 then ...
```

---

## 6. 注意事项

- **Objects 被占用:** 勾选状态存在 `Items.Objects[i]`——所以**别再用 `Objects` 存自己的数据**(这是刻意的:并行数组会在排序时错位,见 [colorbox.md](colorbox.md) 的同一教训)。
- **交互是真机验证项:** 纯状态逻辑(`Checked` / `CheckedCount` / 排序不错位)已 headless 单测;鼠标 / 空格切换需真机验证。

---

## RTL 镜像（`BiDiMode = bdRightToLeft`）

勾选框搬到行的**尾端**（镜像时是右边），文字排在它左侧并贴右读。

关键不在于框搬了，而在于**框和"点哪儿会切换"是同一份算术**：`TyCheckBoxSlotRect(ARowRect, APad, ARightToLeft)` 是本控件里唯一一处决定方块在哪的代码，`PaintItemContent` 拿它画、`CheckZoneRect` 拿它算命中列（点击时用 `CheckZoneRectOf`，按被点那一行自己的矩形算——逐行高度和多列时每行的方块不在同一处）。在这之前那是两份：绘制用 `ARowRect.Left + pad + sz`，命中用 `Padding.Left + pad + sz + pad` 这个从 x=0 起算的**宽度**——两者相等纯粹因为都从 0 起算。镜像一来，行的前导边缘要动两次（滚动条换边、勾选列跟着换），"都从 0 起算"就不再成立了。

守卫：`tests/test.rtl.pas` 里三条，分别钉几何（框与列一起动、并且**松开**了旧那一列）、像素（画出来的方块落在会切换的那一列里）、行为（点画出来的地方会切、点它原来的地方不会）。少翻任何一半都会红。
