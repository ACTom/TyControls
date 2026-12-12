# TTyPageScroller

`TTyPageScroller` 对应 VCL 的 `TPageScroller`（Windows 的分页控件），在组件面板的 **TyControls Containers** 页。它给**一个**子控件加上两端的滚动箭头：子控件比滚动器长时，哪一端还有内容，哪一端就出现箭头，按住箭头内容就一步步滚过去。常见用法是把一条按钮很多的工具条放进一个窄窗口。要派生自己的控件，可继承 `TTyCustomPageScroller`。

## 属性

| 属性 | 默认值 | 用途 |
|---|---|---|
| `Control` | `nil` | 被滚动的子控件。赋值时它会成为滚动器的子控件。往空的滚动器里放进第一个控件时，它自动成为 `Control`，和 VCL 一样。 |
| `Orientation` | `psoHorizontal` | 横向还是纵向滚动（`psoVertical`）。 |
| `Position` | `0` | 滚动偏移，设备像素，范围 `0` 到 `MaxPosition`。窗体文件里存的值在加载完成后生效。 |
| `ButtonSize` | `12` | 箭头的粗细，逻辑像素。它读写的是本控件 `StyleOverride` 里的令牌 `--pagescroller-button-size`，自己不存值；读出的是当前生效的值（主题或本控件的覆盖）。 |
| `Margin` | `0` | 子控件四周留出的空白，逻辑像素。 |
| `AutoScroll` | `False` | 为 `True` 时，鼠标停在箭头上就会滚动，不用按下。 |
| `DragScroll` | `True` | 为 `True` 时，拖放操作经过箭头也会滚动，方便把东西拖到还没露出来的位置。 |
| `OnScroll` | — | 每一步滚动之前触发，参数和 VCL 的 `TPageScrollEvent` 相同。`Delta` 是这一步要走的像素数，可以改；改成 0 或负数就不走这一步。 |

只读的辅助成员：`MaxPosition`（还能滚多远，内容放得下时为 0）、`ContentExtent`（子控件沿滚动方向的长度加两侧边距）、`ViewExtent`（滚动器在这个方向上的长度）、`GetButtonState(psbFirst / psbLast)`（返回 `pbsInvisible`、`pbsNormal`、`pbsHot`、`pbsDepressed` 或 `pbsGrayed`，对应 VCL 的 `GetButtonState`）。`ScrollStep(psbFirst / psbLast)` 按箭头的方式走一步，先触发 `OnScroll`。

## 布局与滚动

- 子控件沿滚动方向保持自己的长度，另一个方向被拉伸到滚动器的大小（减去边距）。横向滚动时就是：宽度是它自己的，高度跟着滚动器走。
- 内容放得下时两端都没有箭头。放不下时，开头还有内容就显示前一个箭头，末尾还有内容就显示后一个箭头；滚到头，那一端的箭头就消失。
- 箭头是叠在子控件两端上面的按钮，盖住的正是它指向的那部分内容。
- 按下箭头先走一步，按住不放每 50 毫秒再走一步，松开或滚到头就停。一步的长度是令牌 `--pagescroller-step`（默认 24 逻辑像素），`OnScroll` 可以改。
- 滚轮也能滚：向下滚往后走，向上滚往前走；水平滚轮同样有效。
- 从右往左（`BiDiMode`）的界面里，子控件自己的排布不变，箭头仍在它指向的那一端。
- 设计器里不显示箭头，子控件按当前 `Position` 摆放。

## 主题

| typeKey | 画什么 |
|---|---|
| `TyPageScroller` | 子控件下面的表面：边距，以及子控件比滚动器短时空出来的地方。内置：表面色，无边框。 |

两个箭头是带 `ghost` 类的字形按钮，按 `TyButton.ghost` 绘制（悬停、按下、禁用各有状态），图形是主题的实心三角（滚动一条内容的标记）。相关令牌：

| 令牌 | 默认值 | 用途 |
|---|---|---|
| `--pagescroller-button-size` | `12px` | 箭头的粗细 |
| `--pagescroller-step` | `24px` | 一步滚动的距离 |

## 用法

```pascal
uses Controls, tyControls.PageScroller, tyControls.ToolBar;

var
  Pager: TTyPageScroller;
  Bar: TTyToolBar;
begin
  Pager := TTyPageScroller.Create(Self);
  Pager.Parent := Self;
  Pager.Align := alTop;
  Pager.Height := 32;
  Bar := TTyToolBar.Create(Self);
  Bar.Align := alNone;         // 滚动器负责定位和设置高度
  Bar.Wrapable := False;       // 单行横向滚动
  Bar.Width := 900;             // 工具条自己的长度
  Pager.Control := Bar;         // 成为滚动器的子控件
  Pager.AutoScroll := True;     // 鼠标停在箭头上就滚
end;
```

工具条默认用 `alTop`，会根据按钮调整自身高度。直接交给横向滚动器时，把工具条设为 `alNone`，以免它和滚动器反复修改高度。

如果想让工具条高度随主题变化，可以像[工具栏示例](../../examples/classic/toolbar/)的第二排那样，把一个 `Align = alNone` 的 `TTyPanel` 交给滚动器，在面板里放 `alTop` 的工具条。工具条的 `OnResize` 把新高度同步给滚动器。

## 从 VCL 迁移

- 属性名与 VCL 相同：`Control`、`Orientation`、`ButtonSize`、`AutoScroll`、`DragScroll`、`Margin`、`Position`、`OnScroll`、`GetButtonState`。
- 枚举值加了前缀以免和库里其他单元冲突：`soHorizontal` / `soVertical` 写成 `psoHorizontal` / `psoVertical`；`sbFirst` / `sbLast` 写成 `psbFirst` / `psbLast`；按钮状态 `bsNormal` 等写成 `pbsNormal` 等。代码里用到的地方需要改名。
- `Control` 可以是任何 `TControl`，不限于 `TWinControl`。
- VCL 的 `ButtonSize` 存在窗体里；这里它写进 `StyleOverride`，窗体文件里存的是那一条令牌。
