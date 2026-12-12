# TTyListGroupPanel — API 参考

## 1. 概述

`TTyListGroupPanel` 是 TyControls 库中的 **Outlook 风格分组可展开列表（手风琴/accordion）** 容器，继承自 `TTyCustomControl`。它把内容组织成一列纵向堆叠的**分组（group）**：

- 每个分组有一段**标题栏（header band）**：内含一个展开/折叠三角形箭头（chevron，复用 `TTyExPanel` 的箭头几何）和分组 `Caption`。点击标题栏即切换该分组的 `Expanded` 状态（并触发 `OnGroupToggle`）。
- 分组**展开时**在其标题栏下方显示该分组的**条目（item）**，每行一个条目 `Caption`（可选 `ImageIndex`）。点击某条目即选中它（`SelectedGroup` / `SelectedItem`），并触发 `OnItemClick`——每次点击都触发，点已经选中的条目也一样。
- 将条目的 `Kind` 设为 `lgikSeparator` 可在组内插入一条水平分隔线。分隔行占用一个条目索引，参与布局和滚动。鼠标、键盘和选中操作会跳过它。

**滚动策略**：当所有分组堆叠后的内容高度超过控件高度时，内容会被**裁剪（clip）到客户区**，并由**鼠标滚轮**平移（`FScrollOffset`）。默认不显示滚动条；把 `ShowScrollBar` 设为 `True`，内容溢出时右边会出现主题化的滚动条（见第 7.6 节）。内容比客户区矮时，偏移固定为 0。

4.0 起它也能当 Delphi VCL 的 `TCategoryButtons` 用（#482）：行和标题可以有各自的提示，条目可以排成一行多个的小图标块，用户可以拖动条目和分组、就地改名，程序可以自己画条目。这些都要设了新属性或新事件才起作用，现有侧边栏的外观和行为不变。详见第 7 节。

典型用途：侧边栏导航、Outlook 式邮件/联系人分组、属性分类列表。

---

## 2. 单元与 typeKey

| 项目 | 值 |
|------|-----|
| 单元 | `tyControls.ListGroupPanel` |
| 外框 typeKey | `TyListGroupPanel`（**自有**：背景+边框+圆角） |
| 分组标题 typeKey | `TyListGroupHeader`（自己的键） |
| 条目行 typeKey | `TyListGroupItem`（自己的键） |
| 分隔线 typeKey | `TyListGroupSeparator`（未指定线色时沿用 `TyToolSeparator`） |
| 基类 | `TTyCustomControl`（→ `TCustomControl`，windowed，可获取焦点/鼠标捕获） |
| 默认尺寸 | 200 × 260（逻辑像素） |
| 默认标题栏高度 | 26 逻辑像素（常量 `TyListGroupDefaultHeaderHeight`；被 `--listgroup-header-height` 覆盖） |
| 默认条目行高 | 24 逻辑像素（常量 `TyListGroupDefaultItemHeight`；被 `--listgroup-item-height` 覆盖） |

```pascal
uses tyControls.ListGroupPanel;
```

外框、分组标题、条目和组内分隔线各有独立的选择器。

| 视觉元素 | typeKey | 用到的状态 |
|----------|---------|-----------|
| 控件外框（背景/边框/圆角，即侧边栏的底） | `TyListGroupPanel` | — |
| 分组标题（可带背景、展开箭头和图标） | `TyListGroupHeader` | `:hover` / `:selected`（**已展开**） / `:disabled` |
| 条目行（选中态画成**内缩圆角药丸**，非满宽色条；可选左侧图标） | `TyListGroupItem` | `:hover` / `:active`（**选中**） / `:disabled` |
| 条目分隔线 | `TyListGroupSeparator` | 常态 / `:disabled` |

**关键设计**：分组标题**不设 `background` = 无底色带**(现代侧边栏的样子,不是默认灰带);选中条目的**内缩量与圆角由主题驱动**——控件负责内缩+抠圆角,`--listgroup-item-inset` 定内缩、`border-radius` 定圆角、`background` 定色。所有颜色/尺寸均主题驱动,控件代码中**无硬编码**。

**图标**:`AddGroup(caption, AImageIndex)` / `AddItem(gi, caption, AImageIndex)` 带图标索引,`Images: TCustomImageList` 供图(同 `TTyComboBoxEx`)。索引 < 0 或未设 `Images` = 纯文字。

**层级缩进**分为组标题和子项两级。标题从 `TyListGroupHeader` 的左内边距开始。子项的起点是 `TyListGroupItem` 的左内边距加上两项尺寸。

| TyCSS 变量 | 默认值 | 作用 |
|---|---|---|
| `--listgroup-item-indent` | 16px | 子项和分隔线左端的额外缩进，保持选中背景和右端不动 |
| `--listgroup-item-inset` | 6px | 选中背景和子项内容两侧的内缩，包括分隔线两端 |

默认密度 `tdClassic` 下，标题和子项的左右内边距都是 14px，所以标题从 14px 开始，子项从 36px 开始。以下设置把子项起点改为 28px，标题和选中背景保持原位。

```css
:root { --listgroup-item-indent: 8px; }
```

**只改一个面板**时，在对象查看器里选中该面板，打开它的 `StyleOverride`，直接填写声明。

```css
--listgroup-item-indent: 0px;
```

等效的代码是 `Panel.StyleOverride := '--listgroup-item-indent: 0px;';`。控件的 `StyleOverride` 不接受选择器或花括号。写在主题或控制器的 `StyleOverride` 中时，把变量放在 `:root` 下。写在 `TyListGroupPanel { … }` 中的变量不会参与缩进计算。

在默认设置下，缩进为零时子项和分隔线仍从 20px 开始。要与 14px 处的组标题对齐，可再加一行 `--listgroup-item-inset: 0px;`，这也会取消选中背景两侧的内缩。内置主题用 `--pad-group-header` 设置两级共用的内边距。要分别调整，可设置 `TyListGroupHeader` 和 `TyListGroupItem` 的 `padding`。

`v3.0.4` 只从控制器读取这两个缩进变量。若主题生效而单个面板不生效，说明控件包还是 3.0.5 之前（3.0 线）或 4.0 之前（4.0 线）的版本：升级后重新编译控件包和项目。

选择 `tdModern` 时，`--pad-group-header` 为 `4px 20px`，`--listgroup-item-inset` 为 4px，`--listgroup-item-indent` 为 22px。此时标题从 20px 开始，子项和分隔线从 46px 开始。Ant Design 也随密度调整内边距。若要保留之前固定的 14px，可在控制器的 `StyleOverride` 中写 `:root { --pad-group-header: 0px 14px; }`。

**其他尺寸**均为逻辑像素。展开标记的槽宽由 `--listgroup-chevron-size` 控制，默认 14，标记大小取 `--glyph-chevron-size`。图标大小 `--listgroup-icon-size` 默认 16，图标与文字的间距 `--listgroup-icon-gap` 默认 6。行高优先读取 `StyleOverride`，其次是显式设置的 `HeaderHeight` 或 `ItemHeight`，再取主题中的 `--listgroup-header-height` 或 `--listgroup-item-height`。

分隔行的高度由 `--listgroup-separator-height` 控制，默认 8 逻辑像素。横线在行内垂直居中，左端与同级条目的图标槽对齐，无图标时与文字起点对齐，右端与条目内容区的右边缘对齐。两端都计入 `--listgroup-item-inset` 和 `TyListGroupItem` 的左右内边距，左端还计入 `--listgroup-item-indent`。折叠成图标栏时，横线与居中的图标槽等宽。

`TyListGroupSeparator` 只影响组内分隔线。线色和粗细可以分别设置，也可以用 `TyListGroupSeparator.nav` 限定到 `StyleClass = 'nav'` 的列表。

```css
TyListGroupSeparator { border-color: var(--accent); border-width: 2px; }
```

- 未设置 `border-color` 时，沿用 `TyToolSeparator` 的边框色。工具栏边框透明时，沿用其文字色和 `--tool-rule-alpha`。
- 未设置 `border-width` 时，线宽始终为 1 个设备像素。显式设置的宽度随 DPI 缩放，最大不超过分隔行高度。
- 将 `border-color` 设为 `transparent`、`border-width` 设为 `0` 或 `border-style` 设为 `none` 可隐藏横线并保留行高。

各套内置主题都为 `TyListGroupPanel`、`TyListGroupHeader`、`TyListGroupItem` 和 `TyListGroupSeparator` 定义了规则。第三方主题如果只改了 `TyPanel`，还需单独设置列表外框 `TyListGroupPanel`。要让侧边栏贴边平铺，可写 `TyListGroupPanel { border-radius: 0px; border-width: 0px; }`。

```css
/* base(light.tycss)给的中性外观,每个主题继承: */
TyListGroupHeader          { color: var(--muted); font-weight: var(--font-weight-bold); padding: 0px 10px; }
TyListGroupHeader:hover    { color: var(--on-surface); }
TyListGroupHeader:selected { color: var(--accent); }   /* 分组已展开 */
TyListGroupItem          { color: var(--on-surface); border-radius: var(--radius); padding: 0px 8px; }
TyListGroupItem:hover    { background: var(--surface-hover); }
TyListGroupItem:active   { background: var(--selection); color: var(--accent); }   /* 选中:淡强调色药丸 */
```

---

## 3. 公共 API

### 3.1 模型操作

| 成员 | 说明 |
|------|------|
| `procedure BeginUpdate` / `procedure EndUpdate` | 批量修改分组、条目、展开状态或选中时合并刷新。调用可嵌套，最外层 `EndUpdate` 钳制滚动偏移并请求一次重绘。请用 `try…finally` 配对 |
| `function AddGroup(const ACaption: string): Integer` | 新增一个分组（默认折叠），返回其索引 |
| `function AddItem(AGroupIndex: Integer; const ACaption: string; AImageIndex: Integer = -1): Integer` | 向指定分组追加条目，返回条目索引；分组索引非法时返回 `-1` |
| `procedure Clear` | 清空所有分组、选中与滚动偏移 |
| `function GroupCount: Integer` | 分组数 |
| `function ItemCount(AGroupIndex: Integer): Integer` | 指定分组的条目数（非法索引返回 0） |
| `function ItemCaption(AGroupIndex, AItemIndex: Integer): string` | 条目文字 |
| `function ItemImageIndex(AGroupIndex, AItemIndex: Integer): Integer` | 条目图标索引（无则 `-1`） |

批量修改期间，模型和选中状态立即生效，`OnGroupToggle` 和 `OnItemClick` 仍按原有条件同步触发。滚动偏移在批量刷新时按最终内容高度重新钳制。

### 3.2 展开 / 选中

| 成员 | 说明 |
|------|------|
| `procedure ToggleGroup(AGroupIndex: Integer)` | 切换可见且已启用的分组的展开状态，触发 `OnGroupToggle` |
| `procedure SelectItem(AGroupIndex, AItemIndex: Integer)` | 选中条目，选中变化时触发 `OnItemClick`。传入非法索引会清空选择。传入隐藏行、禁用行或分隔行的索引会保留当前选择 |
| `property Expanded[AGroup: Integer]: Boolean` | 读/写某分组的展开状态（写入并触发 `OnGroupToggle`） |
| `property GroupCaption[AGroup: Integer]: string` | 读/写分组标题 |
| `property SelectedGroup: Integer` | 当前选中条目所属分组（无选中为 `-1`） |
| `property SelectedItem: Integer` | 当前选中条目索引（无选中为 `-1`）。增删分组或条目后，选中跟着原来那个条目走；那个条目被删了就清空 |
| `property ScrollOffset: Integer` | 只读，当前纵向滚动偏移（设备像素，`0..MaxScrollOffset`） |

### 3.3 published 属性与事件

| 成员 | 默认 | 说明 |
|------|------|------|
| `HeaderHeight: Integer` | 26 | 组标题逻辑高度，未显式设置时取主题的 `--listgroup-header-height` |
| `ItemHeight: Integer` | 24 | 条目行逻辑高度，未显式设置时取主题的 `--listgroup-item-height` |
| `Images: TCustomImageList` | `nil` | 分组/条目图标源（按 `ImageIndex` 取；`nil` = 纯文字） |
| `OnGroupToggle: TTyListGroupToggleEvent` | — | `procedure(Sender; AGroupIndex)`，分组展开状态真变化时触发 |
| `OnItemClick: TTyListGroupItemEvent` | — | `procedure(Sender; AGroupIndex, AItemIndex)`。每次鼠标点击条目都触发（已选中的也触发，双击的第二下除外）；键盘或代码改变选中时也触发 |
| `OnItemDblClick: TTyListGroupItemEvent` | — | 双击条目行时触发（第一击已按 `OnItemClick` 发过；标题栏双击仍是两次切换,不触发本事件） |
| `Align` / `Anchors` / `StyleClass` / `Controller` / `TabStop` | — | 继承自基类的常规属性 |

---

## 4. 纯几何函数（headless 直接测试）

布局在**内容坐标系**中计算（y 从第一个标题栏顶部的 0 向下增长；控件在绘制/命中测试时再叠加滚动偏移）。全部以**设备像素**表达（调用方自行缩放 `HeaderHeight` / `ItemHeight`）。

```pascal
{ 每个分组的形状：是否展开 + 条目数量。 }
TTyListGroupShape = record Expanded: Boolean; ItemCount: Integer; end;
TTyListGroupShapes = array of TTyListGroupShape;

{ 一条布局项，可以是标题栏、普通条目或分隔行。ItemIndex 对标题栏为 -1。 }
TTyListGroupPartKind = (lgpHeader, lgpItem, lgpSeparator);
TTyListGroupPart = record
  Kind: TTyListGroupPartKind;
  GroupIndex: Integer;
  ItemIndex: Integer;
  Rect: TRect;
end;
TTyListGroupParts = array of TTyListGroupPart;

{ 命中结果。 }
TTyListGroupHit = record
  Hit: Boolean; Kind: TTyListGroupPartKind; GroupIndex, ItemIndex: Integer;
end;
```

| 函数 | 说明 |
|------|------|
| `TyListGroupLayout(const AGroups; AHeaderH, AItemHeight, AClientW): TTyListGroupParts` | 自上而下堆叠：每个分组产出 1 个标题栏项；仅**展开**的分组再产出其条目项。空的展开分组只产出标题栏。所有矩形宽度为 `[0..AClientW]`，y 从 0 开始（不含滚动偏移），按视觉顺序返回。 |
| `TyListGroupContentHeight(const AParts): Integer` | 布局总高 = 最后一项底边（无分组时为 0）。 |
| `TyListGroupHitTest(const AParts; const APt): TTyListGroupHit` | 对**内容坐标**的点做命中测试（调用方需先把滚动偏移加回去），返回首个包含该点的可交互布局项。落在分隔行或内容以外时返回 `Hit=False`。 |

**已覆盖的测试场景**：全部折叠（仅标题栏）、部分展开（仅展开分组贡献条目）、条目矩形只属于展开分组、空分组仅标题栏、内容高度堆叠、标题栏 vs 条目命中、内容下方未命中、矩形满宽。

---

## 5. 交互与滚动

- **鼠标点击**：`MouseDown` 用 `TyListGroupHitTest`（把 `FScrollOffset` 加回点坐标）路由——命中标题栏 → `ToggleGroup`；命中条目 → `SelectItem`。
- **鼠标悬停**：`MouseMove` 更新悬停项，驱动标题栏/条目的 `:hover` 态；`MouseLeave` 清除。
- **键盘**：`↑`/`↓` 逐行移动（标题栏和展开分组里的条目），`Home`/`End` 到首尾；移到条目上即选中它，和点击一样触发 `OnItemClick`。`←` 从条目回到它的标题栏、在展开的标题栏上收起分组；`→` 展开收起的标题栏、在展开的标题栏上进入第一个条目；`Space` 展开或收起当前标题栏。键盘所在的标题栏以悬停样式显示，移动时会滚动到可见。
- **滚轮**：内容溢出时，滚轮每格平移 `3 × ItemHeight`；内容适配时不滚动。折叠某分组导致内容变矮时，`ScrollOffset` 会**重新钳制**回合法范围。

### 设计期分组集合 Groups

```pascal
property Groups: TTyListGroups;          // published 嵌套集合,OI 可编辑、进 .lfm
// 每个 TTyListGroup:
//   Caption / ImageIndex / Tag / Visible / Enabled
//   Expanded                            — 设计器默认展开,AddGroup 门面保持历史默认收起
//   Items: TTyListGroupItems            — 该组自己的条目集合
//     每条 TTyListGroupItem 有 Caption / ImageIndex / Tag / Kind / Visible / Enabled / Hint
//   分组也有 Hint
```

`Tag`(分组和条目各有)是点击路由的稳定键:增删分组后索引会漂移,`Tag` 不会——`OnItemClick` 里按 `Groups[g].Items[i].Tag` 分发,比按索引分发经得起改版。

普通条目的 `Kind` 默认为 `lgikItem`。在结构编辑器里选中一个条目，再到 Object Inspector 把 `Kind` 改为 `lgikSeparator`，即可显示分隔线。改成分隔行时会清除该条目的选中状态。

侧边栏现在可以完全在设计器里搭:双击控件(或右键「编辑分组...」)打开专用的**结构编辑器**——一棵树看全所有分组和条目,右侧「加分组 / 加条目 / 加分隔线 / 删除 / 上移 / 下移」原地增删排序(分隔线和条目一样落在选中的位置);树里的分隔行写作「（分隔线）」,隐藏或禁用的行后面注明「（隐藏）」「（禁用）」;加条目落在当前选中的分组里(选中条目时插在它下面)。树里选中任何分组或条目,Object Inspector 直接显示它的属性,当场改,随 `.lfm` 存盘。窗口是非模态的,可以一直开着边搭边调;IDE 的组件树(OI 上方)同样递归列出 Groups→Items,两边都能选。代码 API(`AddGroup`/`AddItem`/`ItemCaption`/`Expanded[]` 等)全部保留,底层同一个集合。

### 隐藏和禁用

分组、条目和分隔行都有 `Visible`、`Enabled` 属性，默认均为 `True`。在结构编辑器中选中组或项后，可在对象查看器里修改。旧版 `.lfm` 无需改动。

```pascal
Panel.Groups[0].Items[1].Visible := False;  // 隐藏一个条目
Panel.Groups[1].Enabled := False;           // 禁用整组
```

- 隐藏的行不占高度。隐藏分组时，标题和所有子项一起隐藏。集合数量、索引和 `Tag` 不变，事件仍传入原集合索引。
- 禁用的行保留位置并使用 `:disabled` 样式。鼠标和键盘跳过这些行。禁用分组也会禁用组内所有条目。即使分组隐藏或禁用，仍可通过 `Groups[g].Expanded` 设置下次显示时的展开状态。
- 更改分组的状态不会改写子项的属性或分组的展开状态。隐藏或禁用当前选中项或其分组，会立即清除选择，不触发点击事件。恢复显示或启用后不会自动选回。批量操作期间也遵循此规则。

所有内置主题都显式定义了 `TyListGroupHeader:disabled` 和 `TyListGroupItem:disabled`。分隔行也可用 `TyListGroupSeparator:disabled` 单独设置线色和粗细。

### 整栏收缩（侧边栏折叠）

```pascal
property Collapsed: Boolean;              // True = 收成图标轨道；运行时可随时切换
property ShowCollapseTrigger: Boolean;    // 底部触发带（默认 False，现有界面不变）
property CollapsedWidth: Integer;         // 轨道宽的逻辑 px 回落值（默认 48）
property OnCollapsedChange: TNotifyEvent; // 每次真实切换触发一次
```

- `Collapsed := True` 把整个面板收窄成图标轨道：条目和分组头只画居中图标,选中胶囊保留;展开时恢复收缩前的宽度。面板通常 `Align = alLeft`,宽度变化会带动整窗重排——这就是"给内容让位"。
- 轨道上的层级区分：每个分组（第一个除外）上方画一条内缩的短分隔线,把轨道切成段——段首就是分组头。无图标的行画标题**首字**（正确按 UTF-8 取整个字,中文标题显示首汉字）,不再留成空白格。分隔线用主题的边框色,无边框主题回落到低透明度文字色。
- `ShowCollapseTrigger` 在底部加一条整宽触发带,点击即切换;箭头方向指向边缘将要移动的方向(右停靠的面板自动镜像)。触发带的高度计入滚动视口(行不会画到带子底下,末行仍能完整滚入)。
- 主题令牌:`--listgroup-collapsed-width`、`--listgroup-trigger-height`(令牌优先于属性回落值);触发带借用 `TyListGroupHeader` 的常态样式着色。
- 从 `.lfm` 以 `Collapsed = True` 加载时保留流化的宽度;首次运行时展开由宿主自定宽度,此后收/展按捕获值往返。
- 示例:examples/modern/admin 的侧边导航已开 `ShowCollapseTrigger`。

---

## 6. 用法示例

```pascal
uses tyControls.ListGroupPanel;

var
  Panel: TTyListGroupPanel;
  g: Integer;
begin
  Panel := TTyListGroupPanel.Create(Self);
  Panel.Parent := Self;
  Panel.Align := alLeft;
  Panel.Width := 220;

  Panel.BeginUpdate;
  try
    g := Panel.AddGroup('联系人');
    Panel.AddItem(g, 'Alice');
    Panel.Groups[g].Items.Add.Kind := lgikSeparator;
    Panel.AddItem(g, 'Bob');
    Panel.Expanded[g] := True;      // 初始展开这一组

    g := Panel.AddGroup('任务');
    Panel.AddItem(g, '写报告');
    Panel.AddItem(g, '发布版本');
  finally
    Panel.EndUpdate;
  end;

  Panel.OnItemClick := @HandleItemClick;
  Panel.OnGroupToggle := @HandleGroupToggle;
end;
```

---

## 7. 当 VCL 的 TCategoryButtons 用（4.0）

下面这些都是新增的属性和事件，默认值保持原来的样子。

### 7.1 逐行提示

条目和分组各有 `Hint`。控件的 `ShowHint` 打开后，鼠标停在哪一行就显示那一行的提示；那一行没写提示时显示控件自己的 `Hint`。标题没有画出来的时候（`ShowCaptions = False`，或收成图标栏），没写提示的行用标题当提示。每一行的禁用（`Enabled`）以前就有，见上文「隐藏和禁用」。

### 7.2 一行多个：`ItemWidth`、`ShowCaptions`

| 属性 | 默认 | 说明 |
|---|---|---|
| `ItemWidth` | `0` | 逻辑像素。`0` = 一个条目占一整行（原来的样子）。大于 0 时条目变成这么宽的小块，从层级缩进处开始从左到右排，一行放不下就换行。分隔行单独占一整行，后面的条目另起一行。 |
| `ShowCaptions` | `True` | `False` 时条目只画图标。小块里只有图标时，图标居中。 |

小块的选中底色四周各内缩 `--listgroup-item-inset` 的一半，相邻两块之间的间距和整行条目离边的距离一样。收成图标栏时（`Collapsed`）忽略 `ItemWidth`，照旧一行一个。

键盘：小块之间 `←`/`→` 走到同组的上一块、下一块，第一块再按 `←` 回到分组标题；`↑`/`↓` 走到上一行、下一行里水平位置最近的那一块。

### 7.3 拖动排序：`AllowReorder`

`AllowReorder` 默认 `False`。打开后：

- 拖动条目可以在组内换位置，也可以拖进别的分组：落在条目的上半（小块是左半）就插在它前面，下半（右半）插在它后面；落在展开的分组标题上插到这一组最前面，落在收起的分组标题上加到这一组最后；拖到所有内容下面加到最后一组的末尾。隐藏或禁用的分组不接收。
- 拖动分组标题可以给分组排序：落在标题上半插在那一组前面，其他位置插在后面。
- 拖动时落点处有一条 `--accent` 颜色、`--listgroup-insert-width` 粗的标记线。按 `Esc` 取消。
- 松手后触发 `OnReorderItem(Sender; AItem; AOldGroup, AOldIndex, ANewGroup, ANewIndex)` 或 `OnReorderGroup(Sender; AOldIndex, ANewIndex)`。选中的条目跟着走（拖进别的分组也一样）。
- 打开 `AllowReorder` 后，分组标题在**松开**鼠标时才展开或收起，因为按下可能是要拖动它。条目仍是按下就选中。

代码里移动用 `MoveItem(AFromGroup, AFromItem, AToGroup, AToItem)` 和 `MoveGroup(AFromIndex, AToIndex)`，效果和拖动相同，但不触发上面两个事件。

### 7.4 就地改名：`ReadOnly`

`ReadOnly` 默认 `True`，和 `TTyListView` 一样，改名要主动打开。设为 `False` 后，按 `F2` 改键盘所在的那一行（条目或分组标题），也可以在代码里调用 `BeginEdit(AGroupIndex, AItemIndex)`（`AItemIndex = -1` 表示分组标题）。

- 编辑框盖在标题的位置上。`Enter` 确认，`Esc` 取消，焦点离开或点到别处也算确认。
- `OnEditing(Sender; AGroupIndex, AItemIndex; var AAllow)` 在开始前触发，把 `AAllow` 设为 `False` 就不改。
- `OnEdited(Sender; AGroupIndex, AItemIndex; var AText)` 在写回前触发，可以改写 `AText`；`AText` 为空时放弃这次改名。
- 隐藏、禁用、分隔行不能改；收成图标栏时也不能改。改名过程中那一行被删除或隐藏，编辑结束，什么也不写。
- `EndEdit(ACommit)` 结束编辑，`IsEditing` 查询是否在编辑，`InlineEditor` 是编辑框本身（第一次改名时才创建）。

### 7.5 自绘

五个事件的参数相同：`(Sender; ACanvas: TCanvas; AItem: TTyListGroupItem; ARect: TRect; AState: TTyButtonDrawState)`。`AItem.Group` 是它所在的分组。`ACanvas` 是控件的画布，已经裁到 `ARect` 和内容区。设计期不调用。分组标题和分隔线始终由控件自己画。

| 事件 | 时机 | `ARect` |
|---|---|---|
| `OnDrawItem` | 设了它，每个条目都由它来画（包括选中底色） | 整行（小块时是整块） |
| `OnBeforeDrawItem` | 选中底色画完之后、图标和标题之前 | 整行 |
| `OnDrawItemIcon` | 代替图标；设了它，每个条目都留出图标位 | 图标位 |
| `OnDrawItemText` | 代替标题 | 标题的位置 |
| `OnAfterDrawItem` | 条目全部画完之后 | 整行 |

`AState` 和按钮组用的是同一套标志：`bdsSelected`、`bdsHot`、`bdsFocused`（控件有焦点时键盘所在的条目）、`bdsDisabled`、`bdsDragged`、`bdsInsertTop` / `bdsInsertBottom`（小块时是 `bdsInsertLeft` / `bdsInsertRight`）。要在默认样子上加东西，在 `OnDrawItem` 里先调用 `DrawDefaultItem(ACanvas, AItem, ARect, AState)`。

```pascal
procedure TMainForm.NavDrawItemText(Sender: TObject; ACanvas: TCanvas;
  AItem: TTyListGroupItem; ARect: TRect; AState: TTyButtonDrawState);
begin
  ACanvas.Font.Style := [fsItalic];
  ACanvas.TextRect(ARect, ARect.Left, ARect.Top + 4, AItem.Caption);
end;
```

### 7.6 滚动条：`ShowScrollBar`

`ShowScrollBar` 默认 `False`：和原来一样只用滚轮和键盘滚动。设为 `True` 后，内容比控件高时右边出现主题化的滚动条，行的宽度让出滚动条的位置；底部的收起触发带仍在滚动条下方。`ScrollBarAutoHide` 和列表框的同名属性一样，决定滚动条是否在鼠标离开时隐藏。

### 7.7 其他公共方法

| 成员 | 说明 |
|---|---|
| `RowAt(X, Y; out AGroup, AItem): Boolean` | 客户区坐标处是哪一行（分组标题时 `AItem = -1`）。 |
| `RowRect(AGroup, AItem): TRect` | 某一行此刻（含滚动）在客户区里的矩形，隐藏时为空。 |

令牌见 [tycss-reference §3.13](../tycss-reference.md)。
