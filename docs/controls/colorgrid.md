# TTyColorGrid

## 1. 概述

TTyColorGrid 是一个**颜色色块网格**:把一组颜色平铺成 `Columns` 列的方格,**点击某个方格即可选中该颜色**。颜色是 published 的集合 `Items`,可以在对象检查器里编辑;构造时填入经典 16 色 VGA 调色板,和这 16 色不同时才存进窗体文件。`AddColor`、`ClearColors`、`ColorAt`、`SetColorAt` 操作的是同一份颜色。

网格底色、每格 1px 描边、以及选中格的高亮框全部来自主题(typeKey `'TyColorGrid'`,本控件自有的键)。点击选中会触发 `OnChange`;用代码写 `Selected` 只重绘、不触发事件。色块本身的 RGB 是**数据**,按字面值绘制。

和 VCL 的 `TColorGrid` 一样，可以分别选**前景色**和**背景色**(#439):左键选前景色(也就是原来的选中，`Selected` 就是它的颜色),右键选背景色。背景色默认不能选(`BackgroundEnabled = False`),打开后两个选中格上会标出"FG""BG"(同一格两者都是时标"FB")。键盘可以操作：方向键移动焦点格，空格或 `F` 选前景色,Ctrl(macOS 上是 Cmd)加空格或 `B` 选背景色;回车留给窗体(默认按钮)。

---

## 2. 单元与 typeKey

| 项目 | 值 |
|------|-----|
| 单元 | `tyControls.ColorGrid` |
| 基类 | `TTyCustomControl`(窗口化自绘控件)|
| typeKey | `'TyColorGrid'`(**自有 typeKey** → 背景 / 边框 / 文字色)|

它从前返回 `'TyPanel'`:色板矩阵、每格描边、选中环都不是面板会画的东西,而借用面板键让主题层根本够不着它——想让色板的网格线变淡,就得改动全应用的面板边框。现在 `TyColorGrid` 已作为附加选择器并入主题里 `TyPanel` 的规则块,解析值与从前逐字节相同,**开钩子而不动像素**;第三方主题若只覆盖了 `TyPanel`,需要补上 `TyColorGrid`(主题层按 typeKey 全有全无地回落)。

### 子部件 typeKey

**没有。** 单个色格不是可寻址的子部件:描边宽度写死为 1px、圆角写死为 0(所以主题目前无法把色块变圆)、选中环宽度是 `max(2, Scale(2))`,颜色都从盒子样式派生。子部件键 `TyColorGridCell`(连同它的 `:selected` 状态)的扩展已被**刻意推迟**,该键当前**并不存在**,写进 `.tycss` 解析不到任何东西。

```pascal
uses tyControls.ColorGrid;
```

---

## 3. 属性 / 方法 / 事件

| 成员 | 说明 |
|------|------|
| `Columns: Integer` | 列数,默认 `8`,写入时下限夹到 `1`。 |
| `Items: TTyColorItems` | 网格的颜色,每项有 `Color` 和 `Hint`。默认是 16 色 VGA 调色板,不改就不写进窗体文件;改了(加一色、删一色、换一色、给某项写了 `Hint`)整份写进去。窗体文件里它排在 `Selected` 前面,所以读回来时选中的是新颜色里的那一格。`TTyColorPalette` 的两套颜色用的是同一个集合类型。 |
| `CellHint(AIndex): string` | 第 `AIndex` 格的提示:该项的 `Hint`;没写 `Hint` 或越界返回空串,这时显示控件自己的 `Hint`。鼠标停在格子上时显示的就是它(控件要能显示提示,即 `ShowHint`)。没有一项写了 `Hint` 时,整个网格只显示控件自己的 `Hint`,和以前一样。 |
| `Selected: TColor` | 当前选中的颜色，即前景色。**读**返回选中色;**写**仅存值 + 重绘(不触发 `OnChange`),选中的是第一个这种颜色的格子。窗体文件里记录选中的仍然是它。 |
| `ForegroundIndex: Integer` | 前景色所在的格子，默认 `-1`(没有)。代码写入只重绘、不触发 `OnChange`;越界当作 `-1`。只有当 `Selected` 说不清是哪一格时才写进窗体文件：前面还有同色的格子;或者什么都没选、而网格里有 `clNone`("无颜色")格——这时 `Selected` 写的是 `clNone`,读回来会选中那一格，所以要另记一个 `-1`。 |
| `BackgroundIndex: Integer` | 背景色所在的格子，默认 `-1`。`BackgroundEnabled` 为 `False` 时照样可以由代码读写、照样存进窗体文件，只是用户选不了、格子上也不标。 |
| `ForegroundEnabled: Boolean` | 用户能否选前景色(左键、空格、`F`),以及前景色所在格是否标出。默认 `True`。设为 `False` 后这些操作都不起作用，代码仍可设置。 |
| `BackgroundEnabled: Boolean` | 用户能否选背景色(右键、Ctrl+空格、`B`),以及背景色所在格是否标出。默认 `False`(VCL 是 `True`),这样只选一种颜色的网格不会开始响应右键。打开后，两个选中格都画高亮框并标"FG"/"BG";同一格既是前景又是背景时标"FB"。只有前景色时只画高亮框，和以前一样。 |
| `ForegroundColor` / `BackgroundColor: TColor` | 只读。前景色(同 `Selected`)和背景色;没有选中时为 `clNone`。 |
| `FocusIndex: Integer` | 键盘所在的格子(运行时属性，不存进窗体文件),`-1` 表示还没有。写入时夹到网格范围内。点击某格也会把焦点格移到那里。 |
| `AddColor(AColor: TColor)` | 追加一个颜色格并重绘。 |
| `ClearColors` | 清空所有颜色格(构造时填的 VGA 调色板也清掉)并取消选中。要一套完全自己的色板时先调它。 |
| `ColorAt(AIndex): TColor` | 第 `AIndex` 格的颜色,越界返回 `clNone`。 |
| `SetColorAt(AIndex, AColor)` | 把第 `AIndex` 格改成 `AColor` 并重绘(越界忽略,不触发 `OnChange`);选中的格子仍是这一格。 |
| `ColorCount: Integer` | 当前颜色格数量。 |
| `CellAt(AX, AY): Integer` | 设备坐标点 `(AX, AY)` 处的格子索引;点在任何格子之外(空网格、或最后一行右侧空位)返回 `-1`。 |
| `OnChange: TNotifyEvent` | **用户选中**某格时触发：前景色或背景色，鼠标或键盘都算，选中的格子没变就不触发。代码写 `Selected` / `ForegroundIndex` / `BackgroundIndex` 不触发。在事件里读 `ForegroundIndex` / `BackgroundIndex` 就知道现在选的是什么。 |

另继承 `TTyCustomControl` 的 `Align` / `Anchors` / `StyleClass` / `Controller` / `Font` 等。

---

## 4. 交互

- **左键点击某个色块** → 选中该格颜色(前景色),画出高亮框,并触发 `OnChange`。
- **右键点击某个色块** → `BackgroundEnabled` 为 `True` 时选为背景色并触发 `OnChange`;否则不选。控件设了 `PopupMenu` 的话，右键菜单照常弹出。
- 两种点击都会把键盘焦点格移到被点的格子。
- 空网格、或点在最后一行未填满的空位上 → 不选中(`CellAt` 返回 `-1`)。

### 键盘(#439)

网格获得焦点时，焦点格画一圈焦点框(外圈取主题的 `--focus-ring`,内圈用与色块反差大的颜色，所以在任何颜色的格子上都看得见)。第一次获得焦点时焦点格落在前景色所在格，没有前景色就落在第一格。

| 按键 | 行为 |
|------|------|
| `←` / `→` | 前一格 / 后一格，按阅读顺序跨行;到头就停 |
| `↑` / `↓` | 上一行 / 下一行的同一列;最后一行不满、下面没有格子时不动 |
| `Home` / `End` | 本行第一格 / 最后一格 |
| `Ctrl+Home` / `Ctrl+End` | 整个网格的第一格 / 最后一格 |
| `空格` / `F` | 把焦点格选为前景色 |
| `Ctrl+空格`(macOS:`Cmd+空格`)/ `B` | 把焦点格选为背景色 |

`F` / `B` 是 VCL `TColorGrid` 的按键;带 `Ctrl`、`Alt`、`Cmd` 时不算(那是窗体的快捷键,比如 `Ctrl+F`),带 `Shift` 照样算。**回车不归网格**:和 VCL 的网格一样交给窗体，在对话框里就是默认按钮——颜色对话框里选好色块按回车即关闭。方向键在边上也会被网格吃掉，焦点不会跑到旁边的控件上。对应的选色被禁用时(`ForegroundEnabled` / `BackgroundEnabled` 为 `False`),它的按键不被吃掉，照常交给窗体。用空格选背景色时加 Ctrl,是因为它对应"另一个"选择，和右键对应左键一样;很多系统把 Ctrl+空格 留给输入法切换(中文 Windows、macOS),这时它到不了网格，请用 `B`。中文输入法开着时字母键会被输入法拿走，这时用空格和 Ctrl+空格。

---

## 5. 代码示例

```pascal
uses tyControls.Controller, tyControls.ColorGrid;

var CG: TTyColorGrid;
CG := TTyColorGrid.Create(Self);
CG.Parent := Self;
CG.SetBounds(20, 20, 200, 120);
CG.Columns := 8;               // 8 列
CG.AddColor(clSkyBlue);        // 追加一格
CG.Items[0].Hint := '黑色';     // 第一格的提示
CG.Items.AssignColors([clRed, clGreen, clBlue]);   // 换成自己的一套(也可以在对象检查器里编辑 Items)
CG.Selected := clRed;          // 代码选中(不触发 OnChange)
CG.OnChange := @ColorPicked;   // 用户点击选中时回调

// 前景色 + 背景色(VCL TColorGrid 的用法)
CG.BackgroundEnabled := True;  // 右键选背景色，格子上标 FG / BG
CG.BackgroundIndex := 15;      // 代码设背景格(不触发 OnChange)

procedure TForm1.ColorPicked(Sender: TObject);
begin
  Pen.Color := CG.ForegroundColor;
  Brush.Color := CG.BackgroundColor;
end;
```

---

## 6. 注意事项

- **主题驱动的描边:** 格子描边 / 高亮框取 `CurrentStyle.BorderColor`(即 `TyColorGrid` 的 `border-color`);当主题把边框设成透明时回退到 `TextColor`,保证浅色块和高亮框始终可见(仍是主题 token,不是硬编码颜色)。调网格线请写 `TyColorGrid` 规则,别去动 `TyPanel`。
- **色块 RGB 是数据:** 每格的实际颜色是调色板数据,按字面值绘制(不走主题),这与 [colorbox.md](colorbox.md) 的色块一致。
- **交互是真机验证项:** 纯数据 / 状态逻辑(`ColorCount` / `Columns` 夹取 / `Selected` 读写)已 headless 单测;鼠标点击选中(`CellAt` + `OnChange`)需真机验证。
- **标记文字可翻译:** "FG" / "BG" / "FB" 来自资源字符串(`rsColorGridForegroundMark` / `rsColorGridBackgroundMark` / `rsColorGridBothMark`),中文分别是"前""背""前背"。字号、字重取主题的文字样式，颜色取主题文字色和 `--surface` 中与该色块反差更大的一个。格子很小时文字会被裁掉。
- **从 VCL 迁移:** `GridOrdering`(固定 16 色的 4 种排法)对应 `Columns`;`ClickEnablesColor` 没有;`Selection`(焦点格)对应运行时的 `FocusIndex`。VCL 的 `BackgroundEnabled` 默认是 `True`,迁移过来的窗体如果要右键选背景色，需要把它设为 `True`。VCL 的 `ForegroundIndex` 默认是 `0`(黑色),这里默认没有选中。
