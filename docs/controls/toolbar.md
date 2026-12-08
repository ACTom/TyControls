# TTyToolBar + TTyToolButton + TTyToolSeparator

## 1. 概述

`TTyToolBar` 是 TyControls 库中的水平工具条控件，继承自 `TTyCustomControl`。它是一个 `csAcceptsControls` 容器，把作为其子控件（`Parent := ToolBar`）的按钮停靠成一条工具按钮带；默认 `Align := alTop` 紧贴窗体顶部。同单元还提供两个配套控件：

- **`TTyToolButton`**——工具条**自己的**按钮类（对标 LCL 的 `TToolButton`），六种 `Style`、`Down`/`Grouped` 单选组、`DropdownMenu` + 箭头区、`Wrap` 强制断行、`ImageIndex` 按下标取图标（见 [第 3.2 节](#32-ttytoolbutton工具按钮)）。工具条**并不要求**用它——任何 `TTyButton`（乃至编辑框、下拉框）都能当工具项——但只有它才带上面这些工具条语义。
- **`TTyToolSeparator`**——一条独立的分隔竖线控件（见 [第 3.4 节](#34-ttytoolseparator分隔线)）。它与 `TTyToolButton` 的 `tbsDivider` **画的是同一份墨迹**（同一个 typeKey、同一个绘制例程），二选一即可。

典型用途：文档编辑器 / 主窗口顶部的命令按钮栏。

---

## 2. 单元与 typeKey

| 项目 | 值 |
|------|-----|
| 单元 | `tyControls.ToolBar` |
| `GetStyleTypeKey` 返回值（`TTyToolBar`） | `'TyToolBar'` |
| `GetStyleTypeKey` 返回值（`TTyToolButton`） | `'TyButton'`；`Style` 为 `tbsSeparator` / `tbsDivider` 时是 `'TyToolSeparator'`（**随 `Style` 变**，见下） |
| `GetStyleTypeKey` 返回值（`TTyToolSeparator`） | `'TyToolSeparator'`（**自己的键**，不再借工具条的） |
| 基类（`TTyToolBar` / `TTyToolSeparator`） | `TTyCustomToolBar` / `TTyCustomToolSeparator` → `TTyCustomControl`（继承自 `TCustomControl`） |
| 基类（`TTyToolButton`） | `TTyCustomToolButton` → `TTyGlyphButtonBase` → `TTyCustomButton` → `TTyCustomControl` |
| 默认尺寸（`TTyToolBar`） | 300 × 30（逻辑像素） |
| 默认尺寸（`TTyToolButton`） | 23 × 22（= LCL `TToolButton.GetControlClassDefaultSize`；高走密度轴。放上工具条后高度由 `ButtonHeight` 接管，所以这个尺寸只决定**不在**工具条上时的样子） |
| 默认尺寸（`TTyToolSeparator`） | 8 × 24（宽固定 8；高走密度轴 `TyDensityHeight(…, 24)`，现代密度下更高） |

| typeKey | 画什么 |
|---|---|
| `TyToolBar` | 工具条：`background` 铺满整块（图片主题下叠在照片上），`border-color` + `border-width` 画**底部一条 hairline**（无四周边框） |
| `TyToolSeparator` | 分隔线：`background` 用来与工具条底色无缝衔接，`border-color` 是那条 1px 竖线的颜色 |
| `TyButton` | 工具按钮：整套按钮外框/状态/焦点环都从这里来 |

> **`TTyToolButton` 为什么没有自己的 typeKey？** 它**就是**一个按钮，扁平外观由工具条发下来的
> `'ghost'` StyleClass 负责（`Flat = True`，也正是 LCL `TToolBar.Flat` 唯一拉的那根杆），所以皮肤要单独
> 调工具按钮写 `TyButton.ghost` 即可，不必新增一个键、也不必给 15 套内建主题各补一条规则。
> 这一点与 `TTySpeedButton` 不同：速度按钮**会**用在工具条外面，没人给它 `'ghost'`，所以它必须有自己的键。
>
> **但 `tbsSeparator` / `tbsDivider` 例外**：它们画的是分隔线的墨迹，于是解析 `'TyToolSeparator'`——
> 皮肤调暗分隔线时，独立的分隔控件和作为按钮样式的分隔线**一起**变暗，主题作者不用记住两处拼写。
> 这条由 `TToolButtonApiParityTest.TestSpaceHolderBorrowsTheSeparatorKey` 与逐像素的
> `TToolButtonSeparatorPixelTest.TestDividerInkMatchesTheSeparatorControl` 一起钉住。

> **分隔线从"借用"变成了"自有"。** 它画的是工具条不画的墨迹——一条内缩的竖线；借 `TyToolBar` 时，
> 这条竖线**必然**与工具条自己的底部 hairline 同色，主题想做"有边框的工具条 + 更淡的内嵌分隔线"
> 这种经典搭配根本做不到。现在两者可分开配。
> 内建主题里 `TyToolBar, TyToolSeparator` 仍共写一条规则（观感不变），要单独调分隔线请写
> `TyToolSeparator` 选择器——**别去改 `TyToolBar`**，那会连整条工具条的底色和底线一起改。

```pascal
uses tyControls.ToolBar, tyControls.Button;
```

---

## 3. 属性表

### 3.1 TTyToolBar 自有 published 属性

| 属性 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `ButtonHeight` | `Integer` | 跟随密度轴 | 工具条的行高，也是按钮的统一逻辑高度：按钮（`TTyButton` 一族，含 `TTyToolButton`）和 `TTyToolSeparator` 排布时取这个高度；编辑框、下拉框等别的子控件保持自己的高度，在行里垂直居中。哪个工具需要的高度超过它（字号大、图标叠在标题上方、`--toolbar-icon-size` 给了大图标），整行按最高的那个算。3.0.5 以前这个值只决定行距，按钮保持各自的高度（#230）。**未显式赋值时跟随主题的 `--control-height`**（经典 24 / 现代 38），一经写入即固定并写进 `.lfm`。改值触发 `Relayout`。 |
| `ButtonWidth` | `Integer` | 未设 = 无下限 | LCL 语义的**宽度下限**，不是统一宽度：比它窄的**真按钮**（`tbsButton` / `tbsCheck` / `tbsDropDown`——LCL 自己的样式集合，**不含** `tbsButtonDrop`）按此宽度排布，比它宽的保留自己的宽度。`AutoSize` 的按钮、占位样式、非 `TTyToolButton` 子控件一概不碰——四条豁免全是 LCL 的（`toolbar.inc` `CalculatePosition`）。**调低下限会还原各按钮自己的宽度**：工具条记着自己"借"出去的宽度（`FLentImages` 模式的宽度版），所以设计器里试一个值不会把 `.lfm` 里的宽度棘轮掉。与 `ButtonHeight` 同单位、同 `stored` 机制（写过才存）。**与 LCL 的差异**：LCL 未设时是主题化的 ~23px 下限（它的按钮宽度本来就逐次从内容推导）；这里按钮宽度是 `.lfm` 拥有的**设计值**，默认下限会悄悄改宽现存的每一条工具条，故未设 = 完全没有下限（读回 0）。 |
| `ButtonSpacing` | `Integer` | `2` | 相邻工具项之间的水平间距（换行时也用作行间距）。改值触发 `Relayout`。 |
| `DropDownWidth` | `Integer` | `0`（跟随令牌） | 两种下拉样式箭头区的**逻辑宽度**，从按钮边缘量起，右内边距算在里面。`0`（默认）跟随主题令牌 `--toolbar-drop-arrow-width`（缺省 14px）；正值钉住本条所有工具按钮的箭头区。画出来的箭头区、`tbsDropDown` 的命中测试、首选宽度读同一个值，一起动。0 跟令牌、非零钉住，和标签条的 `ImagesWidth` 一样。两种下拉样式读同一个值（LCL 的 `tbsButtonDrop` 也用这个属性）。摆在工具条上的 `TTyDropDownButton` / `TTyMenuButton` 不受影响，它们的箭头跟 `--drop-arrow-width`。负值按 0 处理。见下文「箭头区有多宽？」。 |
| `List` | `Boolean` | `True`（**与 LCL 反向**） | LCL 的列表模式：`True` 图标在标题**旁边**（`glLeft`），`False` 图标叠在标题**上方**（`glTop`）。只下发给 `TTyToolButton`（LCL 的 `List` 也只够得着它的 `FButtons`），走 `AdoptGlyphLayout`——宿主自己写过 `GlyphLayout` 的工具项永远不碰（`AdoptShowCaption` 的同一契约）。**默认值与 LCL 反向，现在仍然保留**：`default` 指令决定省略了这个值的既有 `.lfm` 怎么读回，改掉它等于把现有的工具条全换成叠放。当初反向是因为叠放时没指定大小的图标会占满行高，标题没地方画；这一点 3.0.5 修了（#229）：这样的图标现在取行里除去标题那一行之后剩下的高度，最小 16，行高跟着长，所以 `List := False` 不必再配显式 `GlyphSize`。几种显示方式怎么搭配见 [第 3.1.3 节](#313-显示方式只显示图标图标配文字大图标)。另一处差异顺带记录：LCL 只在列表模式下承认逐按钮的 `ShowCaption=False`（"allow hide caption only in list mode"），这里**两种模式都承认**——既有机制本来就更强。 |
| `Indent` | `Integer` | `4` | 工具条**前缘**（每行第一项之前）的留白，仅此而已。改值触发 `Relayout`。**曾经它还兼任上下内边距**，工具条自动增高时算的是 `Indent*2 + rows`，于是 `Indent := 24`（在 LCL 里是再普通不过的取值，用来给一个 logo 或前置标签让位）会静悄悄地把工具条撑高 48px、把所有工具往下推 24px——那不是任何 LCL 窗体设这个值时想要的。纵向留白现在是它自己的值（主题令牌 `--toolbar-pad-y`，缺省 4 = 原来 `Indent` 的缺省），两个旋钮各走各的。与 LCL 仍有一处不同：`TToolBar.Indent` 的缺省是 1，这里是 4。这一点是**有意保留**的——`default` 指令决定的是所有省略了该值的既有 `.lfm` 怎么被读回，改掉它等于给现存的每一条工具条重新缩进。从 LCL 移植、依赖缺省 1 的窗体请显式写 `Indent := 1`。 |
| `Wrapable` | `Boolean` | `True` | 为 `True` 时，一行放不下的工具项自动折到下一行；`Align in [alTop, alBottom]` 时工具条随行数自动增高。改值触发 `Relayout`。**这只管"宽度不够时自动换行"这一条规则**，与"某一项强制另起一行"是两回事——后者走排布函数的 `ABreakBefore` 参数（见 [第 5.1 节](#51-排布函数-tytoolbarlayout)），且**两种模式下都生效**。 |
| `ShowCaptions` | `Boolean` | `False` | 与 LCL 一致：`False`（默认）让工具项**只显示图标**，`True` 才画标题。它下发到每个**能画图标**的子控件（`TTyGlyphButtonBase` 一族：`TTyGlyphButton` / `TTySpeedButton` / `TTyGlyphContainerButton`），走 `AdoptShowCaption`——对已被宿主自己写过 `ShowCaption` 的工具项是空操作。普通 `TTyButton` 没有图标模型，不受影响；**解析不出图标的工具项保留标题**（否则画出来是个空盒子），所以 `False` 这个默认值不会把现有的纯文字工具条抹白。`AutoSize` 的工具宽度跟着变：只显示图标时是图标加内边距（3.0.5 以前仍按带标题算，#228）。标题没画出来的工具，`Hint` 留空时拿标题当提示（#232）。改值触发 `Relayout`。 |
| `Display` | `TTyToolBarDisplay` | `tbdTheme` | 显示方式：只图标、只文字、图标加文字（并排或上下）。一个属性顶替 `ShowCaptions` 和 `List` 的搭配，也是「只显示文字」唯一的开关。读写的是本工具条 `StyleOverride` 里的令牌 `--toolbar-display`，自己不存值。见 [第 3.1.4 节](#314-display-和-iconsize在对象检查器里定显示方式)。4.0 起。 |
| `IconSize` | `Integer` | `-1` | 条上图标按钮的图标边长（逻辑像素）。读写的是本工具条 `StyleOverride` 里的令牌 `--toolbar-icon-size`，自己不存值。`-1` 是这条没设，主题给了大小就用主题的。见 [第 3.1.4 节](#314-display-和-iconsize在对象检查器里定显示方式)。4.0 起。 |
| `Flat` | `Boolean` | `True` | 为 `True` 时，工具条把子 `TTyButton` 的 `StyleClass` 设为 `'ghost'`（平面外观）——但**只在它还是空串时**；为 `False` 时只把 `'ghost'` 改回 `''`。宿主自己写的 `StyleClass := 'primary'` 会保留下来。改值触发 `Relayout`。 |
| `Images` | `TCustomImageList` | `nil` | 工具项的图标来源，一个**图像列表**（4.0 起，和库里其它控件一样；以前直接接图片集）：通常是 [`TTyVirtualImageList`](imagecollection.md)，也可以是 LCL 的 `TImageList`（只能按序号）。**没有自己 `Images` 的子图标按钮由工具条把这个列表借给它**，于是工具项只需设 `ImageName` 或 `ImageIndex`。已经自带列表的工具项不受影响——工具条只管自己借出去的那一份引用（重新指向或收回）。用 `FreeNotification` 挂钩，列表被释放时连同"借出标记"一起置 `nil`。改值触发 `Relayout`。 |
| `HotImages` | `TCustomImageList` | `nil` | **悬停时的替换图**。工具项有名字、这份列表也有名字时按**名字**取，否则按工具项画的**序号**取（LCL 的做法）。运行时换掉它（或 `DisabledImages`），或者它的内容变了，都会重画每个工具按钮。见下方 [3.1.2 节](#312-hotimages--disabledimages按状态换形状不换颜色)。 |
| `DisabledImages` | `TCustomImageList` | `nil` | **禁用时的替换图**，取法同上，原样画、不再变淡（它本身就是禁用的样子）。两者都到齐时**禁用优先**（LCL 同序：禁用的工具即使指针在上面也不算悬停）。 |
| `Align` | `TAlign` | `alTop` | 停靠方式（**默认 `alTop`**，与原生工具条一致）。 |
| `Anchors` | `TAnchors` | — | 锚点布局（继承）。 |

> **`Images` 是图像列表，和 LCL 的 `TToolBar.Images` 同一个类型。** 按名字取图走的是列表
> （`TTyVirtualImageList.Names`，见 [imagecollection.md](imagecollection.md)），所以工具项上的 `ImageName`
> 在列表重新排序后照样指着同一个图标；放一个 LCL 的 `TImageList` 也能用，只是没有名字、按序号取。
>
> 工具条**借**而不**夺**：`ApplyToolProperties` 只写那些 `Images = nil` 或仍持有工具条上次借出那份集合的
> 工具项，自带集合的工具项永远不动。它在三个时机跑——两个 setter，以及工具项加入工具条时
> （`InsertControl`）——**刻意不放在排布过程里**：排布一次 resize 要跑很多遍，那样反复覆写宿主可见的状态，
> 正是 `Flat` 从前覆写 `StyleClass` 会出事的原因。

### 3.1.1 TTyToolBar 的按钮列表（LCL 的 `Buttons[]`）

| 成员 | 类型 | 说明 |
|------|------|------|
| `ButtonCount` | `Integer`（只读） | 工具条的**工具按钮子控件**（`TTyCustomToolButton` 的后代：`TTyToolButton`，或第三方从 `TTyCustomToolButton` 派生的按钮）个数 |
| `Buttons[Index]` | `TTyCustomToolButton`（只读） | 按子控件顺序的第 `Index` 个工具按钮，原样交出（第三方的按钮不会被说成 `TTyToolButton`）；越界返回 `nil`（不抛异常）。4.0 起类型是 `TTyCustomToolButton`；确知是库里的按钮、又要用 `TTyToolButton` 才有的东西时 `as TTyToolButton` |
| `IndexOfButton(B: TTyCustomToolButton)` | `Integer` | `B` 在 `Buttons[]` 里的下标，不是本工具条的返回 `-1` |

> **只装 `TTyToolButton`，别的都不算。** 这与 LCL 一致：`TToolBar.FButtons` 里只有 `TToolButton`。
> 于是夹在两个单选按钮之间的普通 `TTyButton`、编辑框或 `TTyToolSeparator` **不会把它们的单选组切断**
> ——它们根本不在这个下标空间里。`Grouped` 与 `TTyToolButton.Index` 说的都是这个下标空间。

### 3.1.2 `HotImages` / `DisabledImages`：按状态换**形状**，不换颜色

对标 LCL 的同名成员（`comctrls.pp`）。LCL 那边是并排的几个 `TImageList`，用**同一个 `ImageIndex`** 打到
不同的表上。本库的工具项多半按**名字**取图，所以工具项有名字、备选列表也有名字（`TTyVirtualImageList`）时
按**同一个名字**去备选列表里找——这是"宿主重排了其中一份列表、另一份没重排"之后还成立的取法；工具项没有
名字，或者备选列表没有名字（LCL 的 `TImageList`）时，按工具项画的**序号**去找，和 LCL 一样。

**它们能加什么（这一点被认真质疑过一次）。** 列表里跟宿主颜色走的图（图标字体的字形）会画成**当前状态
解析出的 `TextColor`**，而每套皮肤又可以用 `:hover` / `:disabled` 规则各自定义那个颜色——所以**"按状态换
颜色"根本不需要属性，那是主题的活，以后也是**。这两个属性一点也不碰颜色。它们服务的是剩下那一半：**按状态换形状**——悬停时从描边图标换成实心图标，或者禁用时换一张
"灰一层"表达不了的图（一把锁、一道斜杠）。这件事全库没有第二个地方能表达。

**它是"替换"，绝不是"新增"。** 一个工具项只在下面**全部**成立时才去看这两份集合：

1. 它本来就在画**工具条自己的** `Images`（自带列表的工具项，工具条没有发言权——和"借而不夺"同一条规矩）；
2. 备选列表非 `nil`；
3. 备选列表里**确实有**这一项：按名字找时有这个名字，按序号找时有这么多项。有名字的工具项碰上有名字、
   却没有这个名字的备选列表，**不会**退回按序号——那样画出来的是同一位置上的另一个图标。

否则一律画原图。于是：备选列表只填了一半**不会**让图标在悬停时消失（LCL 那边会）；只设 `HotImages`
不设 `Images` 则**什么也不发生**——本来就没有图可替换，这是诚实的答案；而**量出来的图标槽位不会动**，
因为槽位读的是 published 属性、不是这条按状态的缝（见下）。指针一进来按钮就变宽，会是比这两个属性
所修的问题严重得多的 bug。

**底下的缝。** 走的是 `TTyGlyphButtonBase.GetGlyphSource(AStates)`——一个受保护的虚方法，`DrawContent`
在每次绘制时带着当前状态问它一次，基类**完全无视 `AStates`**、照答 published 的那几个字段（所以加这条缝
没有改变任何现有按钮的渲染，`TGlyphSourceSeamTest.TestBaseIsStateBlind` 钉住）。`TTyToolButton` 重写它来做
上面那三条判断。**自己写子类**的人照样可以用这条缝做别的按状态换图，契约只有一条：**换图片，别换"有没有图"
和"多大"**——那两件事是 published 属性的事，`CanShowGlyph` / `CalculatePreferredSize` 刻意**不**走这条缝。

> **一度被拒，现在做了，原因写在这里免得来回。** 上一轮拒绝的理由是"颜色是主题的活、剩下的形状残余
> 需要一条 `TTyGlyphButtonBase` 上的 glyph 源缝，而那条缝不存在"。前半句到今天仍然成立，后半句是**缺一条缝**，
> 不是一个反对意见。缝建好了，理由就没了。当时另一条顾虑"按名字静默回退 = 一个'有时生效'的表面"，
> 靠**收窄属性的承诺**解决：它们是工具条自己那份图标的**覆盖**，不是一套独立的图像状态模型；这样一来
> "备选集合里没有这个名字"就不是静默失败，而是写明了的答案。钉住的测试见
> `TToolBarStateImagesTest`（其中 `TestHoverReallyDrawsTheHotArt` 从像素里读回换过的图，
> 保证这不是两个"绘制路径根本不看"的属性）与 `TToolBarMembersApiParityTest.TestHotAndDisabledImagesArePublishedAndHonoured`。

### 3.1.3 显示方式：只显示图标、图标配文字、大图标

常见的"工具栏显示方式"在这里由三样东西搭出来：标题显不显示、图标在标题的哪一边、图标多大。

| 要的效果 | 怎么设 |
|---|---|
| 只显示图标（默认） | `ShowCaptions := False` |
| 图标在左、文字在右 | `ShowCaptions := True`，`List := True`（默认） |
| 图标在上、文字在下 | `ShowCaptions := True`，`List := False` |
| 小图标 / 大图标 | 令牌 `--toolbar-icon-size`，比如 `16px` / `24px` / `32px` |
| 只显示文字 | 4.0 起：`Display := tbdTextOnly`，见 [第 3.1.4 节](#314-display-和-iconsize在对象检查器里定显示方式)。3.0 没有这个开关；没有图标的工具本来就只显示标题 |

**图标大小。** `--toolbar-icon-size` 是工具条上图标按钮的图标边长（逻辑像素，3.0.5 新增，#231）。写在主题或控制器的 `StyleOverride` 里管所有工具条，写进某一条工具条自己的 `StyleOverride` 只管这一条：

```pascal
TyDefaultController.StyleOverride := ':root { --toolbar-icon-size: 24px; }';  // 所有工具条
MainBar.StyleOverride := '--toolbar-icon-size: 32px;';                        // 只有这一条
```

工具自己设了 `GlyphSize` 的不受它影响。令牌没设时和以前一样，图标按按钮的高度算。运行时改这个令牌，工具条会让上面的按钮重新量一遍。`TTyToolBarEx` 的溢出箭头不算工具，大小不变；溢出到弹出层里的工具仍用工具条的图标大小。

这个令牌管的是能画图标的按钮：`TTyToolButton`、`TTySpeedButton`、`TTyGlyphButton`，图标来自图标字体、图像集合都一样。不画图标的按钮（`TTyColorButton`、`TTyDropDownButton`、`TTyMenuButton`、普通 `TTyButton`）不读它；它们和别的按钮一样取行高，颜色按钮的色块按按钮的盒子画，所以行变高时色块也跟着变大。

**按钮跟着变。** 行高取 `ButtonHeight` 和各工具所需高度里最大的那个：`--toolbar-icon-size` 给的图标变大，或者图标叠到标题上方，行自己长高，不用再去改 `ButtonHeight`；工具条 `Align` 为 `alTop` / `alBottom` 时条的高度也跟着变。宽度要跟着变，工具得是 `AutoSize := True`：只显示图标时宽度是图标加内边距，显示标题时再加上标题。没开 `AutoSize` 的工具保持你给的宽度，只是不会窄于内容：要画的东西变多（显示标题、图标变大）时工具条把它排宽，变少后回到你给的宽度。

**图标在上、文字在下**时，没指定大小的图标取行里除去标题那一行之后剩下的高度，最小 16。同一条上没画标题的工具（没有标题，或者自己写了 `ShowCaption := False`）也这样算，标题那一行照样留着，所以图标和旁边的一样大、一样高（#238；以前这样的工具图标会占满整个按钮）。想要更大的图标，设 `--toolbar-icon-size`，或者把 `ButtonHeight` 调高。

**个别工具例外。** 工具自己写过的 `ShowCaption` / `GlyphLayout` / `GlyphSize` 优先于工具条。比如整条只显示图标，给其中一个 `ShowCaption := True`，它就带着文字。有一点不同：工具自己的 `GlyphSize` 在图标与标题并排或只显示图标时不撑高按钮，图标放不下就按按钮的盒子缩小（一直如此）；要大图标并让行跟着长，用工具条的令牌。

**提示。** 标题没画出来的图标按钮，`Hint` 留空时拿标题当提示（去掉助记符的 `&`）；写了 `Hint` 的用写的。和别的提示一样，要 `ShowHint` 为 `True` 才显示。

**松紧。** 工具之间的间距是 `ButtonSpacing`，行首留白是 `Indent`，按钮高度是 `ButtonHeight`，条的上下留白是主题令牌 `--toolbar-pad-y`（只认主题和控制器里的值）。`ButtonHeight` 调不到比内容还矮：只显示图标、图标大小又由 `--toolbar-icon-size` 给出时，下限是图标加按钮的上下内边距；其余情况是一行文字加内边距。按钮内部的留白来自按钮规则的 `padding`（内置主题里是 `--pad-button`，所有按钮共用）；只想收紧某一个工具，在它的 `StyleOverride` 里写 `padding: 2px 4px;`。

没设图标大小时，图标按按钮的高度算，所以把 `ButtonHeight` 调高图标也跟着变大。想让按钮高而图标不变，同时设 `--toolbar-icon-size`。

**大图标要有大图。** 图标字体任何尺寸都清楚。位图集合里一个名字只有一张小图的话，放大了会糊，请给它加上对应尺寸的母版（见 [imagecollection.md](imagecollection.md) 的多分辨率母版）。

密度（经典 / 现代）改的是按钮的高度。没设图标大小时图标跟着按钮的高度走，也就跟着密度变；设了 `--toolbar-icon-size` 就不受密度影响。

### 3.1.4 `Display` 和 `IconSize`：在对象检查器里定显示方式

4.0 起，显示方式可以用一个属性定下来，不用再记 `ShowCaptions` 和 `List` 怎么搭配。`TTyToolBar` 和 `TTyToolBarEx` 都有。

| `Display` 的值 | 显示 | 写进 `StyleOverride` 的声明 |
|---|---|---|
| `tbdTheme`（默认） | 这条工具条自己不说，见下面「没设的时候」 | 没有 |
| `tbdIconOnly` | 只有图标 | `--toolbar-display: icon` |
| `tbdTextOnly` | 只有文字 | `--toolbar-display: text` |
| `tbdTextBesideIcon` | 图标加文字，并排 | `--toolbar-display: text-beside-icon` |
| `tbdTextUnderIcon` | 图标加文字，上下 | `--toolbar-display: text-under-icon` |

`IconSize` 是图标边长，逻辑像素，对应令牌 `--toolbar-icon-size`（见上一节）：

| `IconSize` 的值 | 意思 |
|---|---|
| `-1`（默认） | 这条工具条自己不说：主题给了大小就用主题的，没给就按按钮的高度算 |
| `0` | 这条工具条的图标按按钮的高度算，不管主题给了多大 |
| 正数 | 这条工具条的图标就是这么大 |

这两个属性自己不存值，读写的就是本工具条 `StyleOverride` 里对应的那条声明：

```pascal
MainBar.Display := tbdTextUnderIcon;   // StyleOverride 里多了一条 --toolbar-display: text-under-icon;
MainBar.IconSize := 32;                // 又多了一条 --toolbar-icon-size: 32px;
MainBar.Display := tbdTheme;           // --toolbar-display 那条删掉了
```

- 属性和 `StyleOverride` 是同一份数据。在 `StyleOverride` 里手写令牌，属性跟着变；改属性，`StyleOverride` 跟着变，里面的其他内容原样不动。
- 窗体文件里只存 `StyleOverride`，不存这两个属性。
- 属性显示的是这条工具条自己设的值，不是主题的值。主题里写了 `--toolbar-display: text` 而这条没写，`Display` 仍然是 `tbdTheme`。

**全应用一起切换。** 令牌写在主题或控制器的 `StyleOverride` 里，所有工具条一起变；哪条工具条自己设了 `Display`，以它自己的为准：

```pascal
TyDefaultController.StyleOverride := ':root { --toolbar-display: text-beside-icon; }';  // 所有工具条
SideBar.Display := tbdIconOnly;                                                        // 这一条例外
```

做「工具栏显示方式」菜单时，改控制器的这一处就够了；用户选了什么存在哪里，由应用自己定。

**没设的时候。** 哪一层都没写 `--toolbar-display` 时，`ShowCaptions` 和 `List` 照旧起作用，以前做的窗体外观不变。令牌有值时听令牌的，这两个属性保持原值，只是暂时不起作用；把令牌去掉，它们又管事。

**只显示文字。** 工具的图标不画，也不占宽度和高度；从工具条上拿下来的按钮照常画图标。两种工具仍然画图标，因为不画就成了空框：

- 没有标题的工具；
- 自己写了 `ShowCaption := False` 的工具（见下一条）。

`TTyToolBarEx` 的溢出箭头不受影响；溢出到弹出层里的工具和条上的一样，只显示文字。

**个别工具例外。** 和 `ShowCaptions` / `List` 一样，工具自己写过的 `ShowCaption` / `GlyphLayout` / `GlyphSize` 优先于工具条。并排还是上下只下发给 `TTyToolButton`；条上别的图标按钮（`TTySpeedButton`、`TTyGlyphButton`）只跟着显示或隐藏文字和图标，布局用自己的 `GlyphLayout`。这和 `List` 的范围一致。

### 3.2 TTyToolButton（工具按钮）

对标 LCL 的 `TToolButton`（`comctrls.pp:2103`）。它和工具条**放在同一个单元里**，理由和 LCL 一样：
`Grouped`（"我和 bar 上相邻的成组按钮是一组"）、`Wrap`（"bar 的行在我之后断开"）、`Index`（"我在 bar 的按钮表里的位置"）
这三个属性的定义**都以工具条为参照**，放在别的单元里既够不着工具条、工具条也够不着它（循环引用）。

因为继承自 `TTyGlyphButtonBase`，它**白拿**了整套图标机制：`Images` / `ImageName` / `IconFont` / `GlyphName` /
`GlyphSize` / `GlyphColor` / `GlyphLayout` / `Spacing` / `ShowCaption` / `AutoSize`（见 [glyphbuttons.md](glyphbuttons.md)），
工具条现成的"借出 Images / 下发 ShowCaptions"也就直接对它生效，没有一行新代码。

> **`GlyphLayout` 在本类上改了存储方式**（语义不变）：工具条的 `List` 会把布局**下发**给从没被宿主写过
> `GlyphLayout` 的工具按钮（`AdoptGlyphLayout`，`AdoptShowCaption` 的同一契约），所以下发来的布局**不许**
> 写进 `.lfm`——否则重载后经 setter 变成"宿主写过"，`List` 从此再也动不了它。于是本类重声明
> `property GlyphLayout stored FGlyphLayoutExplicit nodefault`：写过才存，且去掉基类的 `default glLeft`
> （不去掉的话，`List=False` 的条上显式写 `glLeft` 恰好等于旧默认、会被 streamer 略过，round-trip 就丢）。
> 与 `ShowCaption` 的安排逐字相同，由 `TestGlyphLayoutStreamsOnlyWhenTheHostWroteIt` 钉住。

#### 3.2.1 `Style`——六种样式

```pascal
TTyToolButtonStyle = (tbsButton, tbsCheck, tbsDropDown, tbsSeparator, tbsDivider, tbsButtonDrop);
```

**成员名与顺序都照抄 LCL**，因为 `.lfm` 里枚举是按**标识符**存的：从 LCL 窗体里复制出来的 `Style = tbsDropDown` 得能原样读回来。
（同样的取舍状态栏早就做过——`TTyStatusPanelStyle` 就是 LCL 的 `psText` / `psOwnerDraw` 原样。）
代价是：**同时 `uses ComCtrls` 和本单元**的窗体里，LCL 的 `TToolButtonStyle` 成员会被这里的遮住，需要时写全名
`tyControls.ToolBar.tbsButton`。

| 成员 | 行为 | 点击 |
|------|------|------|
| `tbsButton` | 普通命令按钮（默认值） | 触发 `OnClick` |
| `tbsCheck` | 开关：点击翻转 `Down`；可用 `Grouped` 组成单选组 | 先翻 `Down`，再触发 `OnClick` |
| `tbsDropDown` | **分裂**：主区 + 右侧箭头区，两个独立命中区，中间一条 1px 分隔线（墨色见 [渲染细节](#渲染细节)——扁平工具条上不能用 `BorderColor`，否则整条线是透明的） | 主区 → `OnClick`；箭头区 → 弹 `DropdownMenu`，**没有菜单时**才触发 `OnArrowClick`，且**永远不**触发主区的 `OnClick` |
| `tbsSeparator` | 占位：占 8 逻辑像素的宽度，**不画任何墨迹** | 吞掉（不是控件表面） |
| `tbsDivider` | 占位 + 一条 1px 竖线，占 5 逻辑像素 | 吞掉 |
| `tbsButtonDrop` | 按钮 + **附着**的箭头：只有一个命中区，没有分隔线 | 任意位置点击都弹 `DropdownMenu`，**并且**照常触发 `OnClick`；`OnArrowClick` 在这个样式上够不着 |

改成 `tbsSeparator` / `tbsDivider` 时按钮会被**重设宽度**为 8 / 5（`TyToolSeparatorWidth` / `TyToolDividerWidth`，
即 LCL 的 `cDefSeparatorWidth` / `cDefDividerWidth`），与 LCL `SetStyle` 一致。

> **流式化期间（`csLoading`）不重设。** `Width` 声明在 `TControl` 上、`Style` 声明在本类上，所以 `.lfm` 里
> **`Width` 写在前、`Style` 写在后**。若无条件重设，设计器里被加宽到 20 的分隔位会在**每一次加载**时被它自己的
> `Style` 行掰回 8，设计值永远存不下来。交互式改 `Style` 照旧会吸附到 8 / 5——那正是这个属性在设计器里好用的原因。
> 由 `TToolButtonTest.TestStreamedWidthOutranksTheStylesDefault` 钉住。

> **箭头区有多宽？** 按钮是主体，箭头是附件，所以箭头区窄。它是按钮**末端**的 W 个逻辑像素，
> 从按钮**边缘**量起（边框盒）：右内边距算在 W 里面，不另加。W 取工具条的 `DropDownWidth`（大于 0 时），
> 否则取主题令牌 `--toolbar-drop-arrow-width`，缺省 14px。单个按钮也能在自己的 `StyleOverride` 里写这个令牌。
>
> 剩下的是主体。主体两侧都保留按钮的内边距，图标、标题、色条排在里面，图标居中在主体里。
> 44px 宽、只有图标的按钮：主体 30px，图标中心在 x = 15；箭头区 14px。箭头居中画在箭头区里，不压到边框。
> `tbsDropDown` 的分隔线就是箭头区的内侧边，它所在那一列就是第一个算箭头的像素；`tbsButtonDrop` 没有分隔线。
>
> 绘制、命中测试（`PointInArrow` 和点击路由）、弹出卡片时箭头区的按下外观、色条参照的主体区域、
> 首选宽度和宽度下限，都读同一个例程（`SplitParts`）。首选宽度 = 内边距 + 内容 + 内边距 + W。
> 从右到左时整个布局镜像一次：箭头区在左端。
>
> 主体装不下时（W 加两侧内边距已占满按钮）不画箭头，也不算命中，整个按钮面归主操作。
>
> `--drop-arrow-width`（缺省 18px）只管 `TTyMenuButton`、`TTyDropDownButton` 和下拉框，不再管工具按钮。
> 钉住这些的测试在 `test.toolbar.arrowwidth.pas`，以及 `TToolBarMembersTest.TestDrawnDividerIsTheFirstHitPixelUnderRealPadding`
> （从真实渲染里读出分隔线所在列，再断言 `PointInArrow` 在那一列为真、在它左边一列为假）。

#### 3.2.2 自有 published 属性

| 属性 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `Style` | `TTyToolButtonStyle` | `tbsButton` | 见上表 |
| `Grouped` | `Boolean` | `False` | **相邻**单选组：与 bar 上**紧挨着**的、同样 `Grouped` 且为 `tbsCheck` 的按钮组成一个互斥组（组内的占位样式 `tbsSeparator` / `tbsDivider` **不切断**这个连续段，其它任何东西都切断）。按下一个会弹起同组其余的。 |
| `AllowAllUp` | `Boolean` | `False` | 允许点击已按下的成员把它弹起，让整组都是弹起状态。它是**组的**属性不是按钮的：LCL 问的是"组里**有没有**成员开了这个"。把它从 `True` 改回 `False` 时，若整组当前都是弹起的，会把**正在配置的这个**按下——否则会留下一个"互斥但没有选中项"的组。 |
| `Wrap` | `Boolean` | `False` | LCL 的**后置**断行：bar 的这一行在本按钮**之后**结束，下一个按钮另起一行。见 [第 3.2.4 节](#324-wrap两处与-lcl-的差异) |
| `ImageIndex` | `Integer` | `-1` | 按**位置**取图标（而不是按名字）。见 [第 3.2.3 节](#323-imageindex是-imagename-的另一种拼法) |
| `DropdownMenu` | `TTyPopupMenu` | `nil` | `tbsDropDown` 箭头区 / `tbsButtonDrop` 整面弹出的主题化菜单；`tbsButton` 挂了它也是整面弹出（与 LCL 相同）。弹出前把菜单的 `PopupComponent` 设成这个按钮，`OnPopup` 里读得到是谁弹的。LCL 写的是 `TPopupMenu`；这里收窄成它的后代 `TTyPopupMenu`（本库另外两个下拉按钮也是这个类型），否则会在自绘工具条中间弹出一个系统原生菜单。`FreeNotification` 跟踪。 |
| `OnArrowClick` | `TNotifyEvent` | — | `tbsDropDown` 箭头区被点击**且没有弹出菜单**时触发（照抄 LCL 的抑制规则：这个事件是菜单的**替代品**，不是菜单**前面**的钩子）。要在菜单弹出**之前**跑代码（比如现场构建菜单），用 `TTyDropDownButton.OnDropDown`。 |
| `Down` | `Boolean` | `False` | 继承自 `TTyCustomButton`。在 `tbsCheck` 上它就是点击翻转的"选中"状态，并由 `Grouped` 维持互斥；其它样式上只是 `:selected` 外观。关联了动作（`Action`）时它跟着动作的 `Checked` 走，见 [第 3.2.8 节](#328-关联动作时的按下状态)。 |
| `Marked` | `Boolean` | `False` | VCL 的 `TToolButton.Marked`：程序给按钮加一块醒目的底色，让用户注意到它。底色是令牌 `--toolbar-marked-background`（默认是主题的选区色 `--selection`），铺在边框以内、图标和文字下面；悬停、按下的样子照样透得出来。禁用的按钮不画。它不改别的：照常点击、成组、下拉。 |
| `Indeterminate` | `Boolean` | `False` | VCL 的 `TToolButton.Indeterminate`：「半选」——比如选中的字有的加粗有的没有，「粗体」按钮既不该按下也不该弹起。设为 `True` 时先把 `Down` 设成 `False`（和 VCL 一样）；之后不管 `Down` 是什么都不画成按下的样子，图标、文字和箭头按令牌 `--toolbar-indeterminate-opacity`（默认是主题的 `--disabled-opacity`）的不透明度画在按钮自己的底上，底色和边框不变。按钮仍然可用：能悬停、能按、能点。点击不会清掉它，由程序来清（和 VCL 一样）。 |
| `TabStop` | `Boolean` | `False` | 工具按钮**不取焦点**——工具条的意义就是点它之后光标还留在编辑器里。与 `TTySpeedButton` 同。 |
| `ShowColorBar` | `Boolean` | `False` | 在图标下面画一条色条，显示这个按钮要应用的颜色(字体颜色、高亮)。见 [第 3.2.6 节](#326-色条showcolorbar--colorbarcolor) |
| `DropdownPopover` | `TTyCustomPopover` | `nil` | 没有 `DropdownMenu` 时,`tbsDropDown` 箭头区 / `tbsButtonDrop` 整面弹出的卡片(`TTyPopover`)。见 [第 3.2.7 节](#327-dropdownpopover弹出卡片当下拉) |
| `ColorBarColor` | `TColor` | `clDefault` | 色条的颜色。`clDefault` 是「自动」,`clNone` 是「无颜色」。见 [第 3.2.6 节](#326-色条showcolorbar--colorbarcolor) |

#### 只读公开成员

| 成员 | 说明 |
|------|------|
| `Index` | 本按钮在宿主工具条 `Buttons[]` 里的下标；不在工具条上时 `-1`（LCL 同名同义） |
| `ToolBar` | 宿主工具条（`TTyCustomToolBar`：`TTyToolBar`、`TTyToolBarEx` 或第三方工具条），或 `nil` |
| `PointInArrow(X, Y)` | LCL 同名同签名：`(X, Y)` 是否落在箭头区内——**只有** `tbsDropDown` 有箭头区 |
| `ArrowClick` | 触发 `OnArrowClick`（`virtual`，与 LCL 同） |
| `CheckMenuDropdown` | 有菜单就弹；返回值 = "**会不会**弹"，所以无窗口的调用方（测试）也能拿到这个决定。**差异**：LCL 还要求 `DropdownMenu.AutoPopup`、并接受用 `MenuItem` 代替；本库不看 `AutoPopup`（另外两个下拉按钮也不看），于是全库一条规则——"挂了菜单就会弹"。 |
| `GetGroupBounds(out AStart, AEnd)` | 本按钮所在单选组在 `Buttons[]` 下标空间里的 `[AStart..AEnd]`；不是"成组的 `tbsCheck` 且在 bar 上"时返回 `False`（`-1/-1`） |
| `GroupAllUpAllowed` | 整组是否可以全部弹起 |
| `RequestedPopup` | 上一次 `CheckMenuDropdown` 是否有菜单可弹（测试缝） |
| `DropDownForTest` | 无 GUI 地跑一遍下拉决定（测试缝，镜像 `TTyDropDownButton.DropDownForTest`） |
| `CheckDropdown` | 弹出箭头该弹的东西:有 `DropdownMenu` 弹菜单,否则弹 `DropdownPopover`。返回「弹没弹」;`False` 时箭头点击交给 `OnArrowClick`。和 `CheckMenuDropdown` 一样,无窗口的调用方也拿得到这个决定 |
| `ColorBarRect` | 色条画在哪(客户区像素);没有色条时是空矩形 |
| `GlyphDrawRect` | 图标画在哪(客户区像素);没有图标时是空矩形。色条和它一样宽、紧贴在它下面 |

#### 3.2.3 `ImageIndex`：是 `ImageName` 的另一种拼法

4.0 起 `ImageIndex` 挪到了所有图标按钮的共同基类（`TTyGlyphButtonBase`），`TTyGlyphButton` /
`TTySpeedButton` / `TTyGlyphContainerButton` 也都有，规则一样，见 [glyphbuttons.md](glyphbuttons.md)。

列表有名字时，按钮上**只有一份**图标状态，就是 `ImageName`：

- **写** `ImageIndex` → 用列表的 `NameOf` 把位置换成名字，存进 `ImageName`；
- **读** `ImageIndex` → 报出当前 `ImageName` 在列表里的位置。

所以两者是**同一件事的两种拼法**，没有"谁优先"这种需要记的规则——最后写的那个赢。写了 `ImageName`
就以名字为准，之前写的序号作废：写 `''` 是不画图标，写一个列表里没有的名字也不画，不会退回旧序号那一项。
`-1` 表示"不按下标取图标"，显式写 `-1` 会清掉图标（与 LCL 同）；**只用过 `ImageName` 的按钮永远不会被它碰**。
列表没有名字（LCL 的 `TImageList`）时，序号本身就是图标，`.lfm` 里存的也是序号；这种列表上写非空的
`ImageName` 解析不出来，按钮不画图标。

**关联 `Action` 时**：Action 只给图标，从不拿走。指定 `Action` 的那一刻，Action 的 `ImageIndex` 是 `0` 或以上才写给按钮，
`-1` 不动按钮自己的图标；读窗体时只给自己什么都不画（没有图像、没有 `GlyphName` / `GlyphKind`）的按钮；之后 Action 的
`ImageIndex` 再变，按钮还显示着 Action 给的那个图标才跟。**与 LCL 的差异：** LCL 的 `TToolButton` 指定 Action 时 `-1` 也照写，
按钮自己的图标就没了；读窗体时只看序号是不是 `-1`，不管按钮画没画着字形。详见 [glyphbuttons.md](glyphbuttons.md#关联-action-时的图标)。

列表还没到位时写的 `ImageIndex`（代码里先设值后设 `Parent`，或者 `.lfm`——读取器是把属性读完**之后**才修复组件引用的）
会被**记住**，并在列表到位的那一刻兑现：按钮的 `Images` 一被赋值（按钮自己的，在 `.lfm` 读完后修复引用时；
或者工具条借给它的）就兑现。在那之前又写了 `ImageName` 的话，以 `ImageName` 为准。

> **与 LCL 的差异（有意）：** LCL 把下标原样存着、到绘制时才查表；这里**名字**才是权威。
> 于是重排列表**不会**悄悄改掉一个已有按钮画的图标，改掉的是它 `ImageIndex` 读回来的值。

#### 3.2.4 `Wrap`：两处与 LCL 的差异

`Wrap` 保持 LCL 的**后置**语义（"行在本按钮**之后**断开"），这样从 LCL 复制来的 `.lfm` 说什么就是什么。
工具条内部再把它换算成排布函数的**前置**标志，换算就是文档里那一行，并且它本身就是一个函数：

```pascal
function TyToolWrapToBreakBefore(const AWrapAfter: array of Boolean): TBooleanDynArray;
// breakBefore[i] := (i > 0) and wrapAfter[i - 1]
```

| | LCL | 本库 |
|---|---|---|
| `Wrapable = True` 时读不读 `Wrap` | **不读**（`toolbar.inc:1003` 只在 `not Wrapable` 时读） | **读**。宿主已经明说要断在哪里，照办不算意外；跟着 LCL 禁掉的话，这个能力在默认工具条上永远够不着（`Wrapable` 缺省是 `True`） |
| 最后一个按钮上的 `Wrap` | 照样把行数加一，于是报出**一行什么都没有**的高度 | **丢弃**。工具条高度是直接按行数算的，那一行会变成看得见的空白 |

另外两点：**不可见**的工具项不参与排布，所以它没有"行"可以结束，它的 `Wrap` 不生效；
`TTyToolBarEx` 在**溢出模式**（`Wrapable = False`）下整份重写了排布、按构造只有一行，`Wrap` 在那条路上无从生效
（它的换行模式原样交回基类，`Wrap` 照常有效）。

#### 3.2.5 有意**没有**做的

| LCL 成员 | 为什么没有 |
|---|---|
| `GroupIndex` | **有意不与 `Grouped` 并存**。见下。 |
| `MenuItem` | 纯粹是范围问题（不是说谎）：它从一个 `TMenuItem` 抄 caption/enabled/image/checked 再弹出它，等于在 `DropdownMenu` 之上再叠一套菜单模型。本库的菜单是 `TTyPopupMenu`，要接得单独设计。 |

> **`Grouped` 与 `GroupIndex`：一个类只能有一种分组模型。**
> LCL 的 `TToolButton` 按**相邻**分组（`Grouped: Boolean`）；本库的 `TTySpeedButton` 按**编号**分组（`GroupIndex: Integer`）。
> 两者回答的是同一个问题，同时 published 会让宿主设下一个"相邻规则根本不看"的 `GroupIndex`——按构造就是个说谎属性。
> 所以：**`TTyToolButton` 取 `Grouped`**（它移植的就是那个 LCL 类），**`TTySpeedButton` 保留 `GroupIndex`**，
> 需要编号分组时就用速度按钮。两者**可以精确互译**：把每一段极大的 `Grouped` 连续段各给一个 `GroupIndex` 即可。
> 这条决定由 `TToolButtonApiParityTest.TestGroupedIsTheOneGroupingModel` 双向钉住（`TTyToolButton` 上没有
> `GroupIndex`，`TTySpeedButton` 上没有 `Grouped`）。

> **`Marked` / `Indeterminate`（4.0 起有了）。** LCL 的 `TToolButton` 上这两个属性存下来就没人读——`Paint` 和
> `GetButtonDrawDetail` 都不看它们，照抄等于把这个缺陷搬过来。所以 4.0 之前本库没有它们；4.0 先把绘制做出来（按 VCL 的意思，
> 见 [第 3.2.2 节](#322-自有-published-属性)），然后才 published。

#### 3.2.6 色条：`ShowColorBar` / `ColorBarColor`

字体颜色、高亮这类按钮,习惯在图标下面用一条色条显示「点一下会应用什么颜色」。`ShowColorBar = True` 就画这条色条:

- **位置**:和图标一样宽,紧贴在图标下面。图标、间距、色条作为一个整体放在原来图标的位置上(图标因此上移半个色条的高度),
  所以不管图标在左、在右、在上、在下、只有图标,还是 `tbsDropDown` 带箭头区,色条都对准图标正中,不会对准整个按钮。
  从右到左时跟着图标走。按钮**没有图标**时,色条画在标题文字下面,和文字一样宽。
- **颜色**:`ColorBarColor` 是普通颜色就照画(系统颜色按当前系统解析);`clDefault`(默认)表示「自动」,用按钮**当前状态**的主题文字色画,
  悬停、按下、禁用时跟图标一起变;`clNone` 表示「无颜色」,画成一个 1px 的空心框。禁用的按钮整体变淡,色条跟着变淡。
- **尺寸**:高度和离图标的距离是主题令牌 `--colorbar-height`(默认 3px)、`--colorbar-gap`(默认 1px),也能写在按钮自己的
  `StyleOverride` 里(`--colorbar-gap: -2px;`)。间距可以是负数,让色条压进图标底部的空白行。按钮的最小高度把色条算进去,
  所以工具条的行会为它变高,不会把色条挤出按钮。
- 不开 `ShowColorBar` 的按钮,绘制和尺寸与没有这个功能时一模一样。
- 图标是**自动大小**(按钮没设 `GlyphSize`、工具条也没设 `IconSize`)时,图标会缩小把位置让给色条,于是比旁边没有色条的按钮的图标小一点;
  给按钮设 `GlyphSize`,或者给工具条设 `IconSize`,图标就保持那个大小,色条放在它下面(按钮的最小高度会为色条长高)。

公开函数 `ColorBarRect` / `GlyphDrawRect` 给出色条和图标在客户区里的位置,宿主要对齐别的东西时可以用。

```pascal
BtnTextColor.Style := tbsDropDown;
BtnTextColor.ShowColorBar := True;
BtnTextColor.ColorBarColor := clRed;      // 「字体颜色:红」
BtnHighlight.ShowColorBar := True;
BtnHighlight.ColorBarColor := clNone;     // 「无高亮」:空心框
```

色条、弹出卡片和颜色卡片已经拼好的一个现成按钮是 [TTyColorToolButton](colortoolbutton.md)。

#### 3.2.7 `DropdownPopover`:弹出卡片当下拉

下拉不一定是菜单。颜色卡片、一小块选项,放进一个 `TTyPopover`(内容是设计器里摆好的面板),赋给 `DropdownPopover`:

- **谁弹**:`tbsDropDown` 点箭头区、`tbsButtonDrop` 点任何位置。`DropdownMenu` 有值时仍然弹菜单;两个都没有才触发 `OnArrowClick`。
  `tbsButton` 不管它。卡片对着这个按钮弹出(`ShowFor`),位置用卡片自己的 `Placement`——`ppBottomLeft` 加 `ShowArrow = False` 看起来就是下拉。
- **再点一下是关**:卡片开着时点按钮,卡片关掉,不会再弹一次。卡片本来会在「点别处」时自己关,而按钮就在卡片外面;
  实际的事件顺序是卡片窗口先失去激活,然后按钮才收到按下、抬起、`Click`。卡片发现按下落在弹出它的按钮上,就先不关,
  等按钮的 `Click` 来关。点在分裂按钮的**主区**上:卡片关掉,主区的 `OnClick` 照常执行。按下后拖出按钮再松开:没有 `Click`,
  这一下就当点击别处,卡片关掉。
- **几个按钮共用一张卡片**:卡片正为 A 开着时点 B,卡片直接移到 B 下面(一次就够);只有点卡片正为它开着的那个按钮才是关。
  卡片为谁开着,读 `TTyPopover.ShownFor`。
- **键盘**:`Alt+↓` 开/关——只在有东西可弹(`DropdownMenu` 或 `DropdownPopover`)的 `tbsDropDown` / `tbsButtonDrop` 上,做的事和鼠标点弹出区一样(`tbsButtonDrop` 也照常触发 `OnClick`);什么都没挂时按键原样交给 `OnKeyDown`;`tbsButtonDrop` 上空格、回车也开/关;`tbsDropDown` 上空格、回车仍是主区的点击。卡片里的 Escape 归卡片。
- **按下外观**:卡片开着时 `tbsButtonDrop` 整个按钮画成按下(`:active`),`tbsDropDown` 只有箭头区画成按下。
- **不归按钮所有**:两边互相 `FreeNotification`,哪个先释放都不会留下悬空引用。卡片的 `OnShow` / `OnHide` 仍归你,按钮用的是卡片的
  `AddObserver`。

```pascal
PopColors.Content := PnlColors;          // 设计器里摆好的面板,平时 Visible = False
PopColors.Placement := ppBottomLeft;
PopColors.ShowArrow := False;
BtnTextColor.Style := tbsDropDown;
BtnTextColor.DropdownPopover := PopColors;
// 卡片里选了颜色:PopColors.Hide; 再应用
```

#### 3.2.8 关联动作时的按下状态

工具按钮关联了 `TAction` 时，动作的 `Checked` 就是按钮的 `Down`，和 LCL、VCL 的 `TToolButtonActionLink` 一样：

> **BREAKING（4.0）：** 以前工具按钮不看动作的 `Checked`；现在关联了动作的按钮一关联就取动作的 `Checked` 作 `Down`，
> 之后动作的 `Checked` 一变，按钮就跟着变，代码里写过的 `Down` 也会被盖掉。已有窗体里关联了动作的工具按钮，按下状态可能和以前不一样。

- 关联的那一刻按钮取动作的 `Checked`；之后动作的 `Checked` 变了，按钮跟着按下、弹起。推过来的状态不会再执行一次动作。
- 除了 `tbsSeparator` / `tbsDivider` 两种占位样式，**每种样式**都跟。`tbsButton` 关联一个 `AutoCheck` 的动作，点一下动作自己翻转 `Checked`，按钮跟着按下；再点一下一起弹起。
- `tbsCheck` 点击时自己先翻转 `Down`，然后动作执行；`AutoCheck` 的动作随后也翻转，两边一致。
- **成组的单选按钮也跟。** 三个 `Grouped` 的 `tbsCheck`（左对齐 / 居中 / 右对齐）各关联一个 `GroupIndex` 相同的动作：代码里把其中一个动作设成 `Checked`，对应的按钮按下，组里原来按下的那个弹起。
- 动作要把一个不允许全部弹起（`AllowAllUp` 都没开）的组里唯一按下的按钮放开时，组不答应，和代码里写 `Down := False` 一样；两边不一致之后，按钮不再跟这个动作，直到两边又一致。

> **和 `TTySpeedButton` 不同：** 速度按钮只在 `GroupIndex <> 0` 且 `AllowAllUp` 时才跟动作的 `Checked`（照 LCL 的
> `TSpeedButtonActionLink`）——不在组里的速度按钮按下后会自己弹起，在不允许全部弹起的组里又弹不起来。工具按钮的 `Down`
> 在每种样式上都能停住，所以照 LCL / VCL 的 `TToolButtonActionLink`，不加这个条件；不然上面那种「三个对齐按钮 + 三个成组动作」
> 的常见用法就跟不上代码里设的 `Checked`。工具按钮没有 `GroupIndex`，动作的 `GroupIndex` 不传给它（`Grouped` 是它的分组方式）。

`TTyToolBarEx` 用的是同一种按钮，上面这些（还有 `Marked` / `Indeterminate`）它都有。

### 3.3 继承的通用成员

`TTyToolBar` 与 `TTyToolSeparator` 均继承自 `TTyCustomControl`（`tyControls.Base`）：

| 属性 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `StyleClass` | `string` | `''` | CSS 类名，对应 `.tycss` 选择器的 `.classname` 部分。 |
| `Controller` | `TTyCustomStyleController` | `nil`（使用全局 `TyDefaultController`） | 指定使用哪个样式控制器。 |

> `TTyToolBar` 未跟踪 `FHover` / `FPressed` 等交互状态字段——它是纯容器，仅绘制背景与底部发丝线，本身不参与 `:hover` / `:active`。私有布局字段（`FButtonHeight` / `FButtonSpacing` / `FIndent` / `FWrapable` / `FShowCaptions` / `FFlat` / `FImages` / `FInLayout`）由上表 published 属性驱动，`FInLayout` 是 `AlignControls` 的重入守卫。

### 3.4 TTyToolSeparator（分隔线）

`TTyToolSeparator` 是一条平凡的竖线控件，把它 `Parent := ToolBar` 即可作为普通工具项参与排布（占据一个 8px 宽的格位，在中央绘制 1px 竖线；高度取所在行的行高，3.0.5 以前保持自己的高度，#230）。它自身**没有专有 published 属性**，仅 published 继承来的三项：

| 属性 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `Align` | `TAlign` | `alNone` | 停靠方式（继承）。 |
| `StyleClass` | `string` | `''` | CSS 类名。 |
| `Controller` | `TTyCustomStyleController` | `nil` | 样式控制器。 |

竖线颜色取 `TyToolSeparator` 样式的 `BorderColor`，竖线上下各内缩 3 逻辑像素（`P.Scale(3)`）；同一样式的 `background` 用于铺底，好让它与所在工具条无缝衔接。

### 3.5 主菜单放在工具条上（VCL 的 `TToolBar.Menu`）

VCL 给 `TToolBar.Menu` 赋一个 `TMainMenu`，工具条就给每个顶层项建一个按钮，点按钮弹出它的子菜单——用来把菜单栏放进
`TCoolBar` 的一栏、或者和别的工具按钮排在一行。本库没有 `TTyToolBar.Menu` 这个属性，用 **`TTyMenuBar`**（见 [menu.md](menu.md)）：
它就是「把主菜单的顶层项排成一排、点一下弹出主题化下拉」的那条栏，Alt+字母、`F10`、下拉打开时左右键切换、悬停切换都有。

- **只要菜单栏：** 用 `TTyMenuBar` 代替 VCL 窗体里那个 `TToolBar`，`Menu` 指向原来的 `TMainMenu`。它是个普通控件，放在哪里都行
  （窗体顶部、`TTyCoolBar` 的一栏、面板里）。
- **菜单和工具按钮排在同一行：** 把 `TTyMenuBar` 放到 `TTyToolBar` 上（`Parent` 是工具条），打开 `AutoSizeWidth`。工具条把它当作
  一个普通工具项排布：宽度就是它那几个顶层格子的宽度，在这一行里垂直居中，后面接着排工具按钮。Alt+字母照样打开它的菜单
  （窗体把 `DialogChar` 经工具条传给它）。
- 顶层项的访问键可以让 `TTyMenuBar.AutoHotkeys` 自动配（VCL 的 `TMainMenu.AutoHotkeys`）。

> **为什么不做 `TTyToolBar.Menu`：** 那会是第二套「菜单变成一排按钮」的实现，和 `TTyMenuBar` 做同样的事——键盘导航、
> 悬停切换、下拉定位、随菜单变化刷新都要再写一遍、再维护一遍。差别只在顶层项画成工具按钮还是菜单格子。
> VCL 里赋 `Menu` 会把工具条上已有的按钮改成菜单按钮（换一个菜单时全部删掉重建），所以那里也做不到「菜单和工具按钮混排」；
> 混排正是上面第二种用法。

---

## 4. 事件

### 4.1 `OnPaintButton`——逐按钮自绘（LCL 同名同义）

```pascal
TTyToolBarOnPaintButton = procedure(Sender: TTyCustomToolButton; AState: Integer) of object;
property OnPaintButton: TTyToolBarOnPaintButton;
```

挂上它之后，本条**每个** `TTyToolButton` 的绘制被处理器**整体替换**——六种样式全部，分隔占位也在内（LCL 就是在样式分派**之前**调用并返回的），设计器里同样触发（LCL 也没有 `csDesigning` 门）。清掉处理器恢复主题默认绘制——所以只"赋一个什么都不画的处理器"会得到一个空白按钮（那正是"整体替换"的证明），而**不赋**它则一个像素都不变。

- **画布**是 `Sender.Canvas`（与 LCL 相同——按钮自己就是绘制表面，所以事件签名不必带画布参数，LCL 手写的处理器原样可用）。回调外层已套 `SaveHandleState` / `RestoreHandleState` 并按按钮裁剪，处理器画出界不会污染邻居。
- **`AState`** 是 LCL 的主题状态整数：`1` 常态 / `2` 悬停 / `3` 按下（指针仍在按钮上）/ `4` 禁用 / `5` 选中（`Down`）/ `6` 选中+悬停。禁用**压过**选中（LCL 先判 `Enabled`）。换算是纯函数 `TyToolButtonPaintState`，无窗口可测。
- **差异（有意）**：LCL 在 `Flat = False` 时把状态 1 / 4 谎报成 2（Win32 "常抬起"渲染补偿，会把禁用按钮说成悬停）；这里 `AState` 永远是真实状态，`Flat` 只管它本来那根杆（ghost `StyleClass`）。由 `TToolBarPaintButtonTest.TestFlatDoesNotDistortTheState` 钉住。
- 它是 **Paint 路径**的钩子（与 LCL 一致）：走 `RenderTo` 的离屏渲染（golden 等）不经过它。

除此之外 `TTyToolBar` 与 `TTyToolSeparator` **无别的自有事件**——工具条不发出 `OnChange` 之类的通知。用户交互（点击）发生在**子按钮**上，请挂接各个子 `TTyButton` 的 `OnClick`（见 [第 6 节](#6-代码示例)）。

> 两个控件都暴露**基线事件集**（Tier A 鼠标 / 通用事件 + Tier B 键盘 / 焦点事件，因二者均为 `TTyCustomControl`）。完整清单见 [../events.md](../events.md)。工具条自身通常无需挂接这些事件；命令响应走子按钮的 `OnClick`。

---

## 5. 状态与主题

### 5.1 排布函数 `TyToolbarLayout`

排布本身是单元级的**纯函数**，不需要窗口句柄，测试直接喂它、直接读结果；控件只是薄壳，在 `AlignControls` 里跑它、再把结果 `SetBounds` 到子控件上。它有两个重载：

```pascal
{ 无强制断行——既有调用方一直用的这个 }
function TyToolbarLayout(const AItemSizes: array of TSize;
  ABarWidth, AIndent, ATopPad, ASpacing, AButtonHeight: Integer;
  AWrapable: Boolean; out ARows: Integer): TTyRectArray; overload;

{ 带强制断行 }
function TyToolbarLayout(const AItemSizes: array of TSize;
  const ABreakBefore: array of Boolean;
  ABarWidth, AIndent, ATopPad, ASpacing, AButtonHeight: Integer;
  AWrapable: Boolean; out ARows: Integer): TTyRectArray; overload;
```

| 参数 | 含义 |
|------|------|
| `AItemSizes` | 各工具项尺寸；`cy` 不参与排布（行高由 `AButtonHeight` 决定），只是让调用方少建一个数组 |
| `ABreakBefore` | **强制断行**，与 `AItemSizes` 平行：第 `i` 项**另起一行**，不管它本来放不放得下 |
| `ABarWidth` | 工具条可用宽度（控件传 `ClientWidth`） |
| `AIndent` | 每行**前缘**留白（横向） |
| `ATopPad` | 第一行**上方**留白（纵向，控件传 `ContentPadY`） |
| `ASpacing` | 项间距，同时用作行间距 |
| `AButtonHeight` | 统一行高 |
| `AWrapable` | 宽度不够时是否自动换行 |
| `ARows` | 出参：占用的行数——**工具条的自动高度就是按它算的** |

`ABreakBefore` 有三条不那么显然的规则：

- **可以短，也可以不给。** 越界的条目读作 `False`。所以只知道前几项标志的调用方传前几项就行，传空数组等于"一处都不断"。这与 `TyCoolBarPack`（`tyControls.CoolBar`）的 `ABreaks` 是同一套形状和同一套容差——两个 packer 并排读起来是一样的。
- **标志是"前置"的**：`ABreakBefore[i]` 表示"第 i 项**开始**新的一行"。LCL 的 `TToolButton.Wrap` 是"**后置**"的——`toolbar.inc` 在"挪到下一个位置"那一步才处理它，所以它推动的是**下一个**控件。两者的换算是

  ```pascal
  breakBefore[i] := (i > 0) and wrapAfter[i - 1];
  ```

  这道位移是最容易差一位的地方，所以它由测试钉死（`TToolBarBreakTest.TestLclWrapAfterMapsOntoBreakBefore`），而不是留给调用方自己重新想一遍。选"前置"还有一个好处：**空行根本表达不出来**。第 0 项没有上一行可以离开，它的断行标志被忽略；而 LCL 那边，最后一个按钮上的 `Wrap` 照样会把 `FRowCount` 加一，于是报出一行什么都没有的高度。
- **不受 `AWrapable` 约束。** `AWrapable = False` 时这正是 LCL 的行为（LCL 也只在这个模式下才读 `Wrap`）；`AWrapable = True` 时我们**额外**允许强制断行与宽度换行叠加，这一点 LCL 不做。宿主已经明说要断在哪里，照办不算意外；反过来，若也跟着 LCL 把它禁掉，这个能力在默认工具条上就永远够不着——`Wrapable` 的缺省值是 `True`。

> **无断行时与从前逐像素相同。** 不带 `ABreakBefore` 的重载是一次**纯转发**，不是第二份循环——只有一份实现，所以"没设断行就跟以前一模一样"是构造上成立的，不靠两份代码互相看齐。

#### 装不下的时候：行往上让，底边那条线不让

`TyToolbarLayout` 只管排布，不知道工具条有多高；把结果按到子控件上去的是 `AlignControls`，行会不会顶出工具条也在那一步决定。

`Align = alTop` / `alBottom` 的工具条**会自己长高**到 `ContentPadY × 2 + 行数 × 行高 + 行间距`，所以内容永远装得下。**其余对齐方式没有这条退路**——`alNone`（放进 `TTyCoolBar` 波段、`TTyControlBar` 行，或手工摆在面板上的工具条都是这个）、`alLeft` / `alRight` / `alClient` 的高度由宿主给定，内容比它高时行就会伸进工具条**底边那条 1px 主题线**所在的那一条像素带。

伸进去的后果不是"画在线上面"，而是**把线擦掉**：工具按钮是**窗口化**子控件，它在父控件之后绘制，并把自己整个矩形擦成表面色。现象是底边线只在按钮之间的缝隙里还看得见。

现在的规则:**整体上移，不压扁**。压扁没用——子控件自己的 `Constraints.MinHeight` 会被 `SetBounds` 原样顶回去。上移的额度以 `ContentPadY` 为上限（第一行不许被推到工具条外面）；内容比工具条高出的部分超过这个额度时（比如 20px 高的工具条里排五行），行仍会碰到底边——那时"内容看得见"优先于"保住一条 1px 的线"。

会自动长高的工具条**一个像素都不动**：钳制读的是这一趟**即将**长到的高度，而不是它进来时的旧高度。

守卫在 `tests/test.toolbar.pas` 的 `TToolBarBottomBorderTest`：一半量绘制（底边那条线确实是最后 `BottomBorderPx` 行，且**只有**那几行），一半量排布（没有任何子控件伸进去）；每一条都先断言自己的前提，免得主题或字体一变就变成"绿的但什么也没测"。`TTyToolBarEx` 在自己的 `AlignControls` 里有同一条规则（守卫在 `test.toolbarex.pas`）。

### 支持的伪类状态

`TTyToolBar` 未重写 `CurrentStates`，且作为容器不跟踪 hover/pressed/focus，实际渲染时始终使用 `CurrentStyle`（`tysNormal` 基础样式）。因此内置主题**未为工具条定义任何伪类规则**（无 `:hover` / `:focus` / `:active` / `:disabled`），其外观仅由基础规则决定。

### light.tycss 内置规则

```css
/* 两个键共写一条规则：解析值完全相同，但现在可以各写各的 */
TyToolBar, TyToolSeparator {
  background: var(--chrome-bar-bg);   /* 缺省 = var(--surface-chrome);皮肤定这一个令牌即可让三条 bar 齐平 */
  border-color: var(--border);
  border-width: var(--input-border-width);
}
```

### 渲染细节

- **工具条背景：** 先铺一层 `FillSharpBackdrop`（图片主题下透出照片，纯色主题为 no-op），再在存在 `background` 令牌时用 `S.Background` 直接填充整块——alpha 背景会叠加在照片之上（毛玻璃效果），与 `TTyPanel` 一致。
- **底部发丝线：** 存在 `border-color` 令牌时，在工具条底部画一条高度为 `Scale(BorderWidth)`（最小 1px）的水平线（`Rect(0, H-bw, W, H)`）；工具条**只有底边一条 hairline**，无四周边框。
- **分隔线：** `TTyToolSeparator` 同样先铺 backdrop、再（若有）填自身样式的 `background` 与工具条无缝衔接，最后在中央画一条 1px 竖线（上下内缩 `Scale(3)`），墨色取自 `TyToolRuleInk`（见下条）。
- **1px 细线（分隔线与 `tbsDropDown` 分割线）的墨色：`TyToolRuleInk`，不是直接的 `BorderColor`。**
  规则是：`BorderColor` 只要有一点不透明度就**原样使用**（所有画真边框的皮肤逐像素不变）；只有当它
  **完全透明**（alpha = 0）时，才回退成**解析出的文字色**按 `--tool-rule-alpha` 调淡。
  > **为什么需要这条回退。** `Flat = True` 是**默认值**，而扁平工具条会给每个工具项打上 `ghost` 变体，
  > `ghost` 的边框按设计就是"占位但不显形"——`light.tycss` 写的是 `alpha(var(--border), 0)`。于是
  > `tbsDropDown` 那条分割线被用**纯透明**画了出来，等于没画：**默认工具条上 `tbsDropDown` 和
  > `tbsButtonDrop` 看起来一模一样，点按钮主体却一个走 `OnClick`、一个弹菜单**。代码里那句注释管这条线
  > 叫"命中测试看得见的那一半"，那就得真的看得见。（真机发现：把 `Flat` 临时改成 `False`，两条分割线立刻出现。）
  >
  > 回退值**派生自主题颜色**（文字色），不是写死的颜色；淡化系数也走主题：`--tool-rule-alpha`（0..255），
  > 设 0 就不画这条线。基础主题和每套内置主题都在 `:root` 中将这个值设为 `50`，也可以通过 `@mode` 分别调整明暗模式。
  > 控件侧的 `TyToolRuleGhostAlpha = 50` 是令牌缺失时的兜底，两者**必须一致**——不一致就等于悄悄改掉了
  > 所有默认扁平工具条的分割线，而这既不经过任何控件代码、也不会动到任何 golden（没有规则引用这个令牌，
  > 解析结果一个都不变）。由 `test.themes.TestToolRuleAlphaTokenMatchesTheControlDefault` 钉住。
  > 这个数不是随手取的：文字色按 50/255 叠在 `light.tycss` 的 `--surface`（`#FFFFFF`）上得到
  > `(211,213,216)`，与 `--border`（`#D1D5DB`）每通道相差不超过 2，也就是"长得像它本该有的那条边框"。
  >
  > **一个值同时管浅色和深色，这是量出来的，不是推的。** 回退墨色取的是**当前模式自己的文字色**，铺的是
  > **当前模式自己的 chrome**，两者随模式一起翻，所以合成后离工具条底色的距离在两个模式下差不多：17 套内置
  > × 两个模式实测，ghost 墨色取 `--on-surface` 的那 12 套，浅色 36~50 luma、深色也是 36~50。
  > 有四套偏薄——**office 29→9、macos 24→12、aero 21→15、ubuntu 25→18**——但根因**不是模式**，而是它们的
  > ghost 墨色是一个中等亮度的**强调色**、深色模式下又没有提亮，墨色于是往深色底上靠。靠"深色模式统一调大
  > alpha"救不了：office 要调到约 161，而同一个值会把 base 主题深色下的发丝线从 40 推到 128，是真边框的
  > 三倍粗重。**正确的补法是这四套各自在 `@mode dark` 里改这个令牌**——把令牌搬进主题层，买到的正是这个。
  > 守卫：`test.modecoherence.TestToolRuleFallbackIsVisibleInBothModes`（下限 6 luma；今天实测最小值是 9 =
  > office/深色。它守的是"令牌被清零 / 写错 / 解析不了"这个**由发布令牌新引入**的失效模式，不是可读性证书）。
  > 钉住的测试：`TestSplitDividerIsVisibleOnADefaultFlatBar`（**默认扁平**配置下，先断言"确实打上了 ghost"
  > 与"ghost 的边框确实全透明"这两个前提，再在分割线那一列与它左边两列上做**边缘**取样，要求前者明显更暗）
  > 与 `TestRuleInkKeepsABorderedSkinExactlyAsItWas`（纯函数两个分支，含 alpha=1 仍算边框）。
- **子按钮 ghost 变体：** 当 `Flat = True`（默认）时，工具条在排布阶段把 `StyleClass` **为空**的子 `TTyButton` 设为 `'ghost'`，使按钮呈平面外观；`Flat = False` 时把 `'ghost'` 改回 `''`。**宿主自己设的 `StyleClass` 会保留**——从前这里是无条件赋值，于是每次排布都抹掉调用方写的 `StyleClass := 'primary'`，而排布随任何一次尺寸变化触发，样式是在一个说不准的时刻消失的。
- **工具项图标：** `Images` + `ShowCaptions` 由 `ApplyToolProperties` 下发给子图标按钮（见 [第 3.1 节](#31-ttytoolbar-自有-published-属性)），**不在排布阶段做**。

---

## 6. 代码示例

```pascal
uses
  tyControls.Controller, tyControls.ToolBar, tyControls.Button;

// 加载主题
TyDefaultController.LoadTheme('themes/light.tycss');

var
  ToolBar: TTyToolBar;
  Btn: TTyButton;
  Sep: TTyToolSeparator;

// 顶部工具条（默认 Align = alTop）
ToolBar := TTyToolBar.Create(Self);
ToolBar.Parent := Self;
ToolBar.Flat := True;          // 子按钮统一改为 ghost 平面变体（默认即 True）
ToolBar.Wrapable := True;      // 宽度不足自动换行，工具条随行数增高
ToolBar.ButtonHeight := 28;    // 统一按钮高度
ToolBar.ButtonSpacing := 4;    // 相邻按钮间距
ToolBar.Indent := 6;           // 首按钮 / 顶边留白

// 添加工具按钮：Parent = 工具条 → 由工具条负责排布与 ghost 变体
Btn := TTyButton.Create(Self);
Btn.Parent := ToolBar;         // 关键：父控件是工具条，而非窗体
Btn.Width := 72;               // 只需设宽度，高度由 ButtonHeight 统一接管
Btn.Caption := '新建';
Btn.OnClick := @ToolClicked;   // 命令响应挂在子按钮上

// 在按钮组之间插入分隔竖线
Sep := TTyToolSeparator.Create(Self);
Sep.Parent := ToolBar;         // 作为普通工具项参与排布

// 事件处理器
procedure TMainForm.ToolClicked(Sender: TObject);
begin
  FStatus.Caption := Format('已触发工具：%s', [(Sender as TTyButton).Caption]);
end;
```

### 6.1 用 `TTyToolButton` 的完整一条：图标 + 单选组 + 下拉 + 断行

```pascal
uses
  tyControls.Controller, tyControls.ToolBar, tyControls.ImageCollection, tyControls.Menu;

var
  Bar: TTyToolBar;
  Pics: TTyImageCollection;
  Icons: TTyVirtualImageList;
  B: TTyToolButton;

Pics := TTyImageCollection.Create(Self);
Pics.AddPicture('new',  PicNew);
Pics.AddPicture('open', PicOpen);
Pics.AddPicture('save', PicSave);
Icons := TTyVirtualImageList.Create(Self);
Icons.Collection := Pics;
Icons.Names.Text := 'new'#10'open'#10'save';   // Names 的顺序 = ImageIndex 的下标空间

Bar := TTyToolBar.Create(Self);
Bar.Parent := Self;
Bar.Images := Icons;                   // 借给每个没有自己 Images 的工具项
Bar.ShowCaptions := False;             // 与 LCL 一致：只显示图标

// 一个普通命令按钮，图标按下标取
B := TTyToolButton.Create(Self);
B.Parent := Bar;
B.Caption := '新建';                    // ShowCaptions=False 时不画，但仍是 Hint / 助记键的来源
B.ImageIndex := 0;                     // 等价于 B.ImageName := 'new'
B.OnClick := @NewClicked;

// 一段互斥的对齐方式：三个相邻的 tbsCheck + Grouped
for I := 0 to 2 do
begin
  B := TTyToolButton.Create(Self);
  B.Parent := Bar;
  B.Style := tbsCheck;
  B.Grouped := True;                   // 与相邻的成组 tbsCheck 组成一组
  B.Caption := AlignNames[I];
  if I = 0 then B.Down := True;        // 预选：SetDown 会弹起同组其余的
end;

// 一条分隔线（用样式，不用单独的控件；两者画的是同一份墨迹）
B := TTyToolButton.Create(Self);
B.Parent := Bar;
B.Style := tbsDivider;                 // 宽度自动变成 5

// 分裂下拉：主区是"保存"，右边箭头弹出"另存为…"菜单
B := TTyToolButton.Create(Self);
B.Parent := Bar;
B.Style := tbsDropDown;
B.Caption := '保存';
B.ImageIndex := 2;
B.OnClick := @SaveClicked;             // 只有主区会触发它
B.DropdownMenu := SaveMenu;            // 箭头区弹这个；有菜单时 OnArrowClick 不触发
B.Wrap := True;                        // 这一行到此为止，后面的工具另起一行
```

### 6.2 从 3.x 迁移

3.x 的 `Images` / `HotImages` / `DisabledImages`（工具条和工具按钮上都是）直接接 `TTyImageCollection`，4.0 起接图像列表。
旧窗体里 `Images = ImageCollection1` 这样的行读进来时会被丢掉（属性留空，工具项的 `ImageName` 保留）。在设计器里打开
窗体时会把这个窗体里的这些引用一一列出：`TTyForm` 弹一条提示，别的窗体（普通 `TForm`、数据模块、框架）写进 IDE 的
"消息"窗口；程序运行时什么都不显示。改法：为每个图片集放一个 `TTyVirtualImageList`，`Collection` 指向它、
`AutoFill` 设为 `True`（或在 `Names` 里列出用到的名字），再把这几个属性指向列表，保存窗体。代码里
`Bar.Images := ImageCollection1` 这样的赋值编译不过，同样换成列表。

关联了 `Action` 的工具按钮，4.0 会接 Action 的 `ImageIndex`（3.x 不接），规则见 3.2.3：只有自己什么都不画的按钮才接，
画着字形或已有图像的不受影响。某个只有标题的工具按钮打开后多了图标，就是 Action 的 `ImageIndex` 给的——把 Action 的
`ImageIndex` 设成 `-1`，或者给按钮另指定图标。

画面上有一处会变：3.x 的工具项**总是**把图片集里的图按标题颜色整片染色，4.0 由列表决定，图片集里的图保持自己的颜色。
单色蒙版式的图标原本靠染色跟着主题走（深色主题下变白），请在列表上打开 `TintImages`，效果和以前一样。

---

## 7. 注意事项

- **子控件即工具项：** 把 `TTyButton`（及 `TTyToolSeparator`）的 `Parent` 设为工具条即完成停靠；工具条是 `csAcceptsControls` 容器，在 `AlignControls` 里按子控件顺序（仅可见者）逐个排布。子按钮**只需设 `Width`**，高度被 `ButtonHeight` 统一覆盖。
- **Flat 只动它自己设过的 StyleClass：** `Flat=True` 把**空** `StyleClass` 设为 `'ghost'`，`Flat=False` 把 `'ghost'` 改回 `''`；子按钮上宿主写的其它变体（`'primary'`、`'danger'`…）**会保留**。
- **命令响应走子按钮：** 工具条自身无 `OnClick` 语义的专有事件；请挂接各子按钮的 `OnClick`（Tier A 基线事件）。
- **Wrapable 自动增高：** 当 `Align in [alTop, alBottom]` 且 `Wrapable=True` 时，一行放不下的工具项换行，工具条高度按 `padY*2 + rows*ButtonHeight + (rows-1)*ButtonSpacing` 自动调整（`padY` = 主题令牌 `--toolbar-pad-y`，缺省 4；**不再是 `Indent`**，横向留白不该参与高度）——不要在代码里硬设一个与之冲突的 `Height`。
- **重入守卫：** `AlignControls` 末尾对 `Height` 的赋值会再次触发 `AlignControls`，`FInLayout` 守卫防止无限递归。
- **强制断行已经接线了：** `TyToolbarLayout` 的 `ABreakBefore`（见 [第 5.1 节](#51-排布函数-tytoolbarlayout)）由 `TTyToolButton.Wrap` 填入——`AlignControls` 把每个**可见**工具项的 `Wrap` 收成一个后置数组，再过一遍 `TyToolWrapToBreakBefore` 换成前置标志。没有任何工具项设 `Wrap` 时结果是全 `False`，排布函数读它与从前的无断行重载**逐像素相同**，所以既有工具条一个像素都不会动。两处与 LCL 的差异见 [第 3.2.4 节](#324-wrap两处与-lcl-的差异)。
- **工具项不必是 `TTyToolButton`：** 工具条照旧排布任何可见子控件（`TTyButton`、`TTyToolSeparator`、编辑框、下拉框……）。只是 `Wrap` / `Grouped` / `Index` / `ImageIndex` / 六种 `Style` 这些**工具条语义**只有 `TTyToolButton` 才有，别的子控件在这些规则里读作"没有标志"——条上的 `ButtonWidth` 下限、`DropDownWidth`、`List` 同理，只够得着工具按钮（`TTyCustomToolButton` 的后代）。`Buttons[]` 里也只有工具按钮。
- **`ButtonWidth` 是可逆的下限：** 调低（或清成 0）会还原各按钮自己的设计宽度——工具条记着它借出的宽度，不会把 `.lfm` 值棘轮掉。但**内容下限仍在**：按钮自己的 `Constraints.MinWidth`（标题 + 内边距 + 箭头区）比 `ButtonWidth` 大时按内容算，这与 LCL"取 preferred 与 ButtonWidth 的较大者"一致。
- **`OnPaintButton` 是整体替换：** 挂上即接管每个工具按钮的全部绘制（含分隔占位），清掉即恢复主题默认。要"在主题绘制**之上**补一笔"用继承来的 `OnPaint`（[../events.md](../events.md)），不要用它。
- **占位样式不吃 `Flat` 的 ghost：** `Flat = True` 时工具条会把空 `StyleClass` 的子 `TTyButton` 设成 `'ghost'`，但 `Style` 为 `tbsSeparator` / `tbsDivider` 的工具按钮**被跳过**——它解析的是 `TyToolSeparator` 键，套上按钮族的变体等于向主题要一条 `TyToolSeparator.ghost`（没有哪套皮肤定义过），还会在宿主从没设过样式的控件上留下一个 `StyleClass`。
- **`TTyToolBarEx` 整份重写了 `AlignControls`：** `Wrapable = True` 时它把活儿原样交回基类（`inherited AlignControls`），于是走的是同一个排布函数、同一套几何；`Wrapable = False` 时它走自己的溢出 chevron 路径，**完全不调用 `TyToolbarLayout`**，那条路上只有一行，也就没有"断行"可言。改基类的排布时这两条路都要一起验——`TToolBarExControlTest.TestWrapableGeometryIsTheBaseSolvers` 就是钉住前者的那颗钉子。
- **代码里建工具，先设 `Parent` 再设 `Width`：** 按钮不会窄于它要画的内容。还没放上工具条时它的 `ShowCaption` 是 `True`，这时设的宽度会先被标题撑宽，放上只显示图标的工具条以后也不会自己缩回去（工具条只记得它排过的宽度）。先 `Parent := ToolBar`、或先 `ShowCaption := False`，再设宽度。`.lfm` 里的工具没有这个问题。
- **ShowCaptions 的默认值是 `False`（与 LCL 一致）：** 它只对**能画图标**的工具项（`TTyGlyphButtonBase` 一族）生效，且只把标题换成图标——**解析不出图标的工具项照旧显示标题**，所以给一条纯文字工具条打开这个默认值不会把它抹白。工具项上一旦有人写过 `ShowCaption`，工具条就不再管它。
- **Images 借给工具项：** 工具条把自己的图像列表借给**没有 `Images` 的**子图标按钮，于是工具项只需设 `ImageName`（或 `ImageIndex`）；自带列表的工具项不受影响。工具项**加入工具条之后**才设 `Images` 也有效（`InsertControl` 里也会下发一次）。
- **无四周边框：** 主题的 `border-color` / `border-width` 只画工具条**底部一条 hairline**，不绘制四周边框；工具条不参与任何伪类状态。
- **分隔线有独立 typeKey：** `TTyToolSeparator.GetStyleTypeKey` 返回 `'TyToolSeparator'`。内建主题让它与 `TyToolBar` 共写一条规则，所以默认观感不变；但要调竖线的颜色/底色，请写 `TyToolSeparator` 选择器，改 `TyToolBar` 会顺带改掉整条工具条。
- **DFM 序列化：** `Align` 声明了 `default alTop`，`ButtonSpacing`/`Indent`/`Wrapable`/`ShowCaptions`/`Flat`/`DropDownWidth`（`default 0`）/`List`（`default True`）均声明了默认值，等于默认值时不写入 `.lfm`/`.dfm`；`ButtonHeight` 与 `ButtonWidth` 走 `stored` 旗（显式写过才存）。工具按钮的 `GlyphLayout` 同样走 `stored` 旗且 `nodefault`（见 [第 3.2 节](#32-ttytoolbutton工具按钮)的存储说明）。
