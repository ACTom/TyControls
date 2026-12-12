# TTyControlBar

## 1. 概述

`TTyControlBar` 是 TyControls 库中的**可停靠工具带宿主**（band host），继承自 [`TTyCustomPanel`](panel.md)。它把作为其子控件（`Parent := ControlBar`）的控件——典型是工具条 / 小面板——排布成若干**水平工具带（band，即“行”）**：每个子控件停靠在某条 band 上；一条 band 可并排容纳多个子控件；当当前行放不下时，下一个子控件自动**换行**到下方的新 band。每个子控件前面绘制一个**抓手（gripper）**——由主题色画出的两条竖直点状导轨——按住它就能拖动这个子控件（对应经典 VCL `TControlBar` / Office rebar）；`BandGrippers := False` 时改成每行一个抓手，在这一行第一个子控件前面（3.x 的样子）。

核心排布逻辑抽成一个**纯函数** `TyControlBarPack` / `TyControlBarPackEx`（无窗口句柄，直接被单元测试驱动）；控件本身是一层薄壳，在 `AlignControls` 里跑解算器并对每个子控件 `SetBounds`。**每个子控件所属的 band（band 索引）以子控件为键存储**，跨重排保留，子控件被释放时通过 `Notification` 自动清除。

4.0 起（#477）抓手可以拖动，见 [第 3.4 节](#34-拖动-band477)。

典型用途：文档编辑器 / 主窗口顶部承载多条可换行的工具条带。

---

## 2. 单元与 typeKey

| 项目 | 值 |
|------|-----|
| 单元 | `tyControls.ControlBar` |
| `GetStyleTypeKey` 返回值 | `'TyControlBar'`（**自有 typeKey**） |
| 基类 | `TTyCustomPanel`（继承自 `TTyCustomControl` → `TCustomControl`） |
| 默认尺寸 | 320 × 32（逻辑像素） |

在 `.tycss` 文件中，本控件对应选择器 `TyControlBar`。

它从前返回 `'TyPanel'`，单元头部甚至把这条写成硬性规则（"reuse the 'TyPanel' typeKey — no new .tycss"）——正是那条规则造出了 bug：band 抓手不是面板会画的东西，而借用面板键让主题层既无法单独给工具带上色，也无法给抓手换色 / 加粗 / 隐藏。现在 `TyControlBar` 已作为附加选择器并入主题里 `TyPanel` 的规则块，解析值与从前逐字节相同，**开钩子而不动像素**；第三方主题若只覆盖了 `TyPanel`，需要补上 `TyControlBar`（主题层按 typeKey 全有全无地回落）。

### 子部件 typeKey

**没有。** band 抓手的两条导轨没有自己的键：`DrawGripper` 直接从盒子样式取色（有 `border-color` 用之，否则回落 `color`），线宽 `Scale(1)`、间距 `Scale(3)`、上下内缩 `Scale(3)` 都是代码字面量。子部件键 `TyControlBarGripper` 的扩展已被**刻意推迟**（它会真的移动像素——今天的代码在主题该给色的地方自己发明了一个颜色），该键当前**并不存在**，写进 `.tycss` 解析不到任何东西。

```pascal
uses tyControls.ControlBar;
```

---

## 3. 属性表

### 3.1 TTyControlBar 自有 published 属性

| 属性 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `BandHeight` | `Integer` | `26` | 每条 band（行）的逻辑高度；排布时子控件被拉到所在行的高度。行里有自己决定高度的子控件（`Align` 为 `alTop`/`alBottom`，见第 8 节）而且它更高时，这一行跟着它变高。改值触发重排。 |
| `RowSize` | `Integer` | `26` | `BandHeight` 的 VCL 习惯别名（读写同一字段），二者等价。 |
| `GripperWidth` | `Integer` | `12` | 每个抓手占的逻辑宽度；子控件从它右侧开始排布。改值触发重排。 |
| `BandSpacing` | `Integer` | `3` | 相邻 band 之间（以及一行内相邻子控件之间）的逻辑间距。改值触发重排。 |
| `AutoDrag` | `Boolean` | `True` | 拖着一个 band 离开工具带超过它自己的高度时，结束拖动，改为对这个子控件开始一次普通的拖放（`BeginDrag`），`OnBandDrag` 可以拒绝。不做停靠。VCL 同名同默认值。 |
| `RowSnap` | `Boolean` | `True` | `True`：每个子控件的高度都被设成所在行的高度（`RowSize`，或行里自己决定高度的子控件更高时的那个高度）。`False`：子控件保持自己的高度，一行和它最高的子控件一样高。VCL 同名同默认值。 |
| `BandGrippers` | `Boolean` | `True` | `True`：每个子控件前面都有自己的抓手（VCL 的样子），每个都能单独拖。`False`：每行一个抓手，在这一行第一个子控件前面（3.x 的样子），拖它移动这个子控件。**4.0 不兼容变更：默认值从「每行一个抓手」改成「每个子控件一个抓手」，原有窗体里同一行后面的子控件会各往右挪一个抓手的宽度；要原来的样子，把它设为 `False`。** |
| `OnBeginBandMove` | `TTyBeginBandMoveEvent` | `nil` | 开始拖动前触发，`AllowMove := False` 不让拖。 |
| `OnBandMove` | `TTyBandEvent` | `nil` | 拖动中某个 band 换了位置（换了顺序或换了行）之后触发。 |
| `OnEndBandMove` | `TTyBandEvent` | `nil` | 拖动结束（松开鼠标、失去鼠标捕获、或被 `AutoDrag` 交给拖放）时触发。 |
| `OnBandDrag` | `TTyBandDragEvent` | `nil` | `AutoDrag` 要把 band 交给拖放之前触发，`Drag := False` 取消。 |

### 3.2 声明在父类、由 TTyControlBar 发布的成员

`TTyControlBar` 发布的、声明在 [`TTyCustomPanel`](panel.md) 及其上层的成员：

| 属性 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `Caption` | `string` | `''` | 面板标题文本（继承自 `TTyCustomPanel`；band 宿主一般留空）。放到窗体上时不会自动取成控件名（`TTyCoolBar` 同）。 |
| `Alignment` | `TAlignment` | `taCenter` | `Caption` 的水平对齐（继承）。 |
| `Align` | `TAlign` | `alNone` | 停靠方式；设为 `alTop` / `alBottom` 时控件随 band 行数**自动增高**（见 [第 7 节](#7-注意事项)）。 |
| `Anchors` | `TAnchors` | — | 锚点布局（继承）。 |
| `StyleClass` | `string` | `''` | CSS 类名，对应 `.tycss` 选择器的 `.classname` 部分。 |
| `Controller` | `TTyCustomStyleController` | `nil`（用全局 `TyDefaultController`） | 指定样式控制器。 |

### 3.4 拖动 band（#477）

按住抓手拖动：

- **沿一行**：指针越过相邻子控件的中线，就排到它后面（从右往左时方向相反）。顺序就是子控件在 `Controls[]` 里的顺序，拖动用 `SetControlIndex` 改它。
- **到另一行**：指针移到哪一行就进哪一行，同样按中线决定位置；排到一行最前面时，它就从这里开始这一行。
- **到最后一行下面**：放到最后，单独占一行。
- 单独占一行、或从一行开头开始的 band 带有一个**换行标记**（`BandBreak` / `SetBandBreak`），所以即使上一行放得下它也留在这一行；其他行仍按宽度自动换行，窗口变宽时照常合并。
- 窗体文件记的是子控件的位置，和 VCL 一样。加载时，一个放得下却在下一行开头的子控件会拿回它的换行标记；只是因为放不下才换行的不会。4.0 以前保存的窗体因此和原来一样排。
- 指针移动不到 4 逻辑像素不算拖动。
- `TTyCoolBar` 有自己的拖动（带的夹具），不用这一套。

```pascal
ControlBar1.BandGrippers := False;  // 3.x 的样子：每行一个抓手
ControlBar1.OnBandMove := @BandMoved;
```

### 3.3 公有查询方法

| 方法 | 返回 | 说明 |
|------|------|------|
| `BandIndexOf(AControl: TControl): Integer` | band 索引（从 0 起） | 返回某子控件当前所在的 band 索引；控件不是本 band 宿主的子控件、或尚未排布时返回 `-1`。这是排布结果的只读视图。 |

---

## 4. 纯排布函数 `TyControlBarPack`

```pascal
function TyControlBarPack(const AChildSizes: array of TSize;
  AAvail, ABandHeight, AGripperW, ASpacing: Integer): TTyRectArray;
```

把 `AChildSizes` 中的每个子控件（设备像素宽/高）从左到右装入高度为 `ABandHeight` 的水平 band，每条 band 左侧内缩 `AGripperW` 的抓手，行内子控件之间及 band 之间留 `ASpacing` 间距；当下一个子控件会溢出 `AAvail` 时换行到新 band。返回每个子控件的矩形（设备像素，`(0,0)` 局部坐标），**每个矩形高度恒为 `ABandHeight`**（子控件自身的 `cy` 仅供将来居中用，不影响 band 高度）。

行为要点（均有单元测试覆盖）：

- **零子控件** → 返回空数组。
- **单条 band** → 多个能放下的子控件共用同一 `Top`。
- **抓手内缩** → 每条 band 首个子控件的 `Left = AGripperW`。
- **换行** → 越过一行可用宽度（`AAvail - AGripperW`）的子控件换到下一条 band，`Top` 递增 `ABandHeight + ASpacing`，并从抓手内缩处重新开始。
- **超宽子控件** → 比一行可用宽度还宽的子控件被**钳制**到可用宽度并独占其 band（不会死循环），其后子控件换到下一条 band。
- **退化 avail** → `AAvail <= AGripperW` 时可用宽度钳为 0，子控件被钉在抓手边缘、宽度为 0。

该函数是控件排布的唯一真值来源；控件只是把子控件列表喂给它、再套用返回的矩形。

`TyControlBarPackEx` 多一个重载，带 `AOwnHeights`（和 `AChildSizes` 一一对应）：正数表示这个子控件自己决定了高度，`ARowSnap` 时它保留这个高度，所在行取 `ABandHeight` 和这些高度里最大的，行里其他子控件拉到行高；行与行照样隔 `ASpacing`。全为 0 或空数组时与不带它的重载逐像素相同。`TyBandRowsOf` 从排好的矩形读回每行的上沿和高度，`TyBandRowAt` 按这些行算某个 y 落在第几行（行高都等于 `RowSize` 时就是除法）。

---

## 5. 事件

`TTyControlBar` **无自有专有事件**——它只 published 布局属性，不发出 `OnChange` 之类通知。命令响应发生在**子控件（工具条 / 按钮）**上，请挂接各子控件自身的事件。

> 本控件暴露 `TTyCustomControl` 的**基线事件集**（Tier A 鼠标 / 通用事件 + Tier B 键盘 / 焦点事件）。完整清单见 [../events.md](../events.md)。band 宿主自身通常无需挂接。

---

## 6. 状态与主题

### 支持的伪类状态

作为容器，`TTyControlBar` 不跟踪 hover / pressed / focus，渲染时始终使用 `CurrentStyle`（`tysNormal` 基础样式），因此内置主题**未为它定义任何伪类规则**。

### 内置规则

内置主题把 `TyControlBar` 与 `TyPanel` 等键写在同一条规则里（取值相同，名字各自独立）：

```css
TyPanel, TyControlBar, /* ... */ {
  background: var(--surface);
  border-color: var(--border);
  border-radius: var(--radius);
  /* ... */
}
```

要单独给工具带换一套外观（例如比面板更暗、无圆角、无边框），另写一条 `TyControlBar { ... }` 即可，**不要**去改 `TyPanel`——那会重涂全应用的面板。

### 渲染细节

- **面板框架：** `Paint` 先调用 `inherited Paint`（`TTyCustomPanel` 的框架绘制，走 `CurrentStyle`，解析的是本控件自己的 `TyControlBar` 键），画出主题化背景 / 边框。
- **band 抓手：** 随后在每个子控件前面的抓手列内绘制两条竖直导轨（`BandGrippers = False` 时只画每条**已占用** band 的第一个）；颜色取当前样式的 `border-color`（缺省时回落 `text-color`），上下各内缩若干像素。band 行数由存储的子控件分配推导。
- 抓手颜色**由盒子样式令牌派生**，控件代码不硬编码颜色（遵循库的主题可定制原则）；但导轨的粗细、间距与内缩是代码里的 `Scale(1)`/`Scale(3)`/`Scale(3)`，且抓手没有自己的键，因此"只改抓手不改工具带底色"目前做不到（见 2 节）。

---

## 7. 代码示例

```pascal
uses
  tyControls.Controller, tyControls.ControlBar, tyControls.ToolBar, tyControls.Button;

// 加载主题
TyDefaultController.LoadTheme('themes/light.tycss');

var
  Bar: TTyControlBar;
  TB1, TB2, TB3: TTyToolBar;

// 顶部可停靠工具带宿主
Bar := TTyControlBar.Create(Self);
Bar.Parent := Self;
Bar.Align := alTop;          // 随 band 行数自动增高
Bar.BandHeight := 28;        // 每条 band 高度
Bar.GripperWidth := 14;      // 抓手宽度
Bar.BandSpacing := 4;        // band / 行内间距

// 把三条工具条作为子控件放入 band 宿主，放不下时自动换到下一条 band
TB1 := TTyToolBar.Create(Self); TB1.Parent := Bar; TB1.Align := alNone; TB1.Width := 160;
TB2 := TTyToolBar.Create(Self); TB2.Parent := Bar; TB2.Align := alNone; TB2.Width := 120;
TB3 := TTyToolBar.Create(Self); TB3.Parent := Bar; TB3.Align := alNone; TB3.Width := 200;

// 查询某条工具条落在第几条 band
ShowMessage(Format('TB3 在第 %d 条 band', [Bar.BandIndexOf(TB3)]));
```

> 示例里把工具条设成 `alNone`，它就由宿主拉到行高；保留默认的 `alTop`，工具条自己定高度（比如 `ShowCaptions` 时更高），这一行跟着变高，见第 8 节。

---

## 8. 注意事项

- **子控件即 band 项：** 把控件的 `Parent` 设为 band 宿主即完成停靠；宿主是 `csAcceptsControls` 容器（继承自 `TTyCustomPanel`），在 `AlignControls` 里按子控件顺序（仅可见者）逐个装带。子控件被拉到所在行的高度，只需设 `Width`。
- **自己决定高度的子控件：** `Align` 为 `alTop` / `alBottom` 的子控件（`TTyToolBar` 默认就是 `alTop`）自己定高度——工具条长到按钮行那么高。宿主保留这个高度，所在行跟着变高，同一行别的子控件拉到行高，下一行从它下面开始。4.0 之前宿主硬把它压回 `BandHeight`，工具条又改回去，窗体显示时 LCL 报 “ChangeBounds loop detected”（3.0 也是这样）。
- **Align 自动增高：** 当 `Align in [alTop, alBottom]` 时，宿主高度按 band 行数自动调整（`bands*BandHeight + (bands-1)*BandSpacing + 2*BandSpacing + 两条边框描边`）——不要在代码里硬设与之冲突的 `Height`。
- **band 排在 `BandContentRect` 里，不是 `ClientRect` 里：** `TTyPanel` 的 `DrawFrame` 把 `border-width` 描在客户区**内侧**，而 band 是窗口化子控件——它在父控件之后绘制，并且会把自己的矩形整个擦成表面色。所以一条排在 `(0,0)` 的 band 不是"盖住"边框，是**抹掉**它（表现为 rebar 顶边只剩圆角那一小段）。排布、夹具绘制、自动增高三处都读同一个 `BandContentRect`，内缩宽度取自同一个 `border-width` 主题令牌，边框更粗的皮肤会自动一起让位。**注意 LCL 的 `ClientRect` 不含 `AdjustClientRect` 的内缩**，自己 `SetBounds` 子控件的容器必须自己算这一圈。
- **重入守卫：** `AlignControls` 末尾对 `Height` 的赋值会再次触发 `AlignControls`，`FInLayout` 守卫防止无限递归。
- **band 分配以子控件为键：** 每个子控件所属 band 索引存于以子控件为键的并行数组，跨重排保留；子控件被释放时经 `Notification(opRemove)` 从数组中剔除并压实，不会留下悬挂键。
- **超宽子控件：** 比一行可用宽度还宽的子控件被钳制到可用宽度并独占其 band（不会死循环）；如需完整显示，请增大宿主宽度或减小 `GripperWidth`。
- **自有 typeKey：** 本控件 `GetStyleTypeKey` 返回 `'TyControlBar'`；抓手 / band 分隔色取该键的 `border-color`。改工具带外观请写 `TyControlBar` 规则，改 `TyPanel` 会波及全应用的面板。
- **实时拖拽换带：** band 间拖拽换带属于真机交互，当前版本的排布是纯几何的（`TyControlBarPack`）；`BandIndexOf` 提供只读的 band 归属查询，供拖拽逻辑将来更新分配。
- **DFM 序列化：** `BandHeight`/`RowSize`/`GripperWidth`/`BandSpacing` 均声明了默认值，等于默认值时不写入 `.lfm`/`.dfm`。
- **右到左镜像（`BiDiMode := bdRightToLeft`）：** 抓手列移到每条 band 的**右**端，子控件从抓手左侧起往左排，放不下时照样换到下一条 band——换行判据一并翻转（“越过右端”变成“越过左端”）。实现方式是把左到右的排布结果整体沿垂直中线反射（LCL 的 `BidiFlipRect`），因此**反射一条无缝的行仍然无缝**：手写 `contentRight - x - w` 正是差一像素的缝隙的来源。`TyControlBarPack` 新增可选参数 `ARightToLeft`，缺省 `False`，左到右的输出逐字节不变。
- **改 `BiDiMode` 会立即重排：** LCL 自带的 `CM_BIDIMODECHANGED` 只 Invalidate + AdjustSize，两者都不会重跑一次用 `SetBounds` 做的排布，所以本控件自己接了这个消息并直接跑打包（走 `Realign` 的话经 `AdjustSize`，对尚未显示的窗体会被 LCL 延迟，抓手换了边而子控件原地不动）。**band 内子控件自身的 `Align`/`Anchors` 不镜像**，理由同 [`TTyPanel`](panel.md)。见 [rtl.md](../rtl.md)。
