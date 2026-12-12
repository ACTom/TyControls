# 图标命令按钮 (TTyGlyphButton / TTyGlyphContainerButton / TTySpeedButton)

## 1. 概述

这三个控件把 [[TTyIconFont]] 的**图标字体字形**和按钮标题配对，全部继承自 [[TTyCustomButton]]（经 `TTyGlyphButtonBase`），共享同一套框架、悬停背景淡入、状态、焦点环与数字角标（主题令牌见 §2，三者**并不共用一个键**）：

| 控件 | 布局 | 典型用途 | 默认尺寸 |
|------|------|----------|----------|
| `TTyGlyphButton` | 图标在**左**、标题在右 | 紧凑的命令按钮（图标 + 文字并排） | ~96 × 30 |
| `TTyGlyphContainerButton` | 大图标在**上**、标题在下 | Ribbon 风格的大按钮 | ~72 × 64（默认字形更大） |
| `TTySpeedButton` | 图标在左（扁平/工具栏） | 可分组的工具栏切换按钮 | ~32 × 32 |

它们共用一个基类 **`TTyGlyphButtonBase`**（本身不注册到组件面板），基类只做三件事：加上图标字体接线、按 `GlyphLayout` 放置字形、然后把标题交给继承的 `DrawContent` 画在剩余矩形里。字形的光栅化完全委托给 `TTyIconFont.RenderGlyph`（与 [[TTyCharImage]] 完全一致，返回调用方拥有的透明 BGRA 位图，用完释放）。

> 三者的框架、`:hover`/`:active`/`:focus`/`:disabled`/`:selected` 状态、悬停背景渐变和角标都由 [[TTyButton]] 的绘制路径**免费**提供；字形默认与标题同色（取解析后的 `TextColor`）。但**主题令牌不是同一个**——见下节。

---

## 2. 单元与 typeKey

| 项目 | 值 |
|------|-----|
| 单元 | `tyControls.GlyphButtons` |

| 控件 | `GetStyleTypeKey` 返回值 |
|------|-----|
| `TTyGlyphButton` | `'TyButton'`（**继承未重写** —— 它就是一个带图标的普通按钮，框、内边距、各状态与 [[TTyButton]] 完全同义，唯一区别是内容区被切成"字形 + 标题"两块，这个借用是对的） |
| `TTyGlyphContainerButton` | `'TyGlyphContainerButton'`（自己的键） |
| `TTySpeedButton` | `'TySpeedButton'`（自己的键） |

后两者各自成键的原因：

- **`TTyGlyphContainerButton` 是 ribbon 的一块**瓷砖**（`glTop`、字形 24、72×64，`examples/classic/ribbon` 就是把它丢进 `TyRibbonGroup`），不是一个按压按钮。**借 `TyButton` 时，瓷砖的背景/边框/圆角/内边距与对话框上那个"确定"按钮出自同一条规则**——主题想给瓷砖那种"常态无框透明、悬停才上色"的常规观感，就必须把全库按钮一起压平。`TyRibbon` 与 `TyRibbonGroup` 早就各有其键，这是那条命令带缺的第三个键。
- **`TTySpeedButton` 是扁平的工具栏切换钮**：它常态无框，而按压按钮常态有框，**这该由主题决定，不该由应用代码决定**。借 `TyButton` 时只剩一个杠杆——给每个 speed button 挂一个 `'ghost'`/`'toolbar'` 的 `StyleClass`；这把样式决策推给了每个应用,而工具栏**之外**用的 speed button 则拿到完整的按压按钮外框,主题无从干预。有了自己的键,皮肤只需声明一次"speed button 常态扁平",到处生效。

内建主题把 `TyButton, TySpeedButton, TyGlyphContainerButton, TyRibbonAppMenu, TyButtonGroup, TyUpDown` 写在同一组规则里(含 `.primary` / `.danger` / `.ghost` 变体与全部伪类),所以**解析值一个没变**;变的是你现在能只改其中一个。

```pascal
uses tyControls.IconFont, tyControls.GlyphButtons;
```

---

## 3. 属性表

### 3.1 共有（`TTyGlyphButtonBase` 新增，三者都有）

| 属性 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `IconFont` | `TTyCustomIconFont` | `nil` | 字形来源。用 `FreeNotification`/`Notification` 挂钩：所指字体被释放时自动置 `nil`，不留悬垂引用。 |
| `GlyphName` | `string` | `''` | 要绘制的字形名（对应 IconFont 的 `Glyphs` 映射，如 `save`）。为空或未映射 → 不画字形，标题占满内容区（退化为普通按钮）。 |
| `GlyphSize` | `Integer` | `0` | 字形边长（**逻辑像素**，随 PPI 经 `TTyPainter.Scale` 缩放）。`0` = 自动：按钮在 `TTyToolBar` 上、工具条又设了 `--toolbar-icon-size` 时用那个值（3.0.5，见 [toolbar.md](toolbar.md#313-显示方式只显示图标图标配文字大图标)）；否则按内容区算——并排布局（`glLeft` / `glRight`）取内容区高度，堆叠布局（`glTop` / `glBottom`）取内容区短边，画着标题时先让出标题那一行和间隔，最小 16（3.0.5 以前不让，标题没地方画）。 |
| `GlyphColor` | `TTyColor` | `TyGlyphButtonColorDefault` | 按钮的墨色。默认哨兵值 `TyGlyphButtonColorDefault`（即全透明 `$00000000`，表示“**用主题**”）→ 取当前状态的 `TextColor`，与标题同色；设为其他值则各状态都用这个颜色。按钮自己画的 `IconFont` + `GlyphName`、`GlyphKind` 全按它画。`Images` 里的图只有列表说"这一项用宿主的墨色"时才用它：列表的图标字体字形，或列表开了 `TintImages` 时图片集里的图。列表自己的 `GlyphColor` 设了颜色的话，以列表的为准。没开 `TintImages` 的图片集图、LCL `TImageList` 里的图保持自己的颜色，不理会这个属性。 |
| `Images` | `TCustomImageList` | `nil` | 图标取自的**图像列表**，和库里其它控件一样（4.0 起；以前直接接图片集）：通常是一个 [`TTyVirtualImageList`](imagecollection.md)，背后挂图片集或图标字体，任何像素尺寸都按矢量/母版现画；也可以是 LCL 的 `TImageList`（只能按序号，它没有名字）。放在 `TTyToolBar` 上、自己没设 `Images` 的按钮会借用工具条的列表。用 `FreeNotification` 置 `nil`；列表的内容一变（加名字、换顺序、换图），按钮自己重画、重新量尺寸。 |
| `ImageName` | `string` | `''` | 要画的图标在列表里的**名字**（`TTyVirtualImageList.Names`）。这是按钮真正记住的状态：列表重新排序，按钮显示的还是同一个图标。写了名字就以名字为准：之前写过的 `ImageIndex` 作废，所以写 `''` 就是不画图像，写一个列表里没有的名字也不画图像（回落到 `IconFont` 的字形，有的话），不会退回到旧序号指的那一项。没有名字的列表（LCL `TImageList`）解析不了名字：在那上面写非空的 `ImageName` 也是不画图像；这种列表请用 `ImageIndex`，`ImageName` 留空。 |
| `ImageIndex` | `Integer` | `-1` | 同一个图标的**序号**写法。列表有名字时，写序号就是查出那个位置的名字存进 `ImageName`，读回来是名字现在的位置；列表没有名字（LCL `TImageList`）时序号本身就是图标。还没有列表时写下的序号会先记着，等列表到了（按钮自己的，或工具条借来的）再兑现；列表在了但还没有这个位置的名字（比如 `AutoFill` 的列表，它的图片集在窗体里排在后面，读到序号时列表还是空的），也先按序号画，列表一有名字就换成名字，再保存窗体写的就是名字。`-1` 清掉图标。只有名字装不下这个选择时才写进 `.lfm`。关联的 `Action` 的 `ImageIndex` 会传过来，规则和 LCL 的 `TToolButton` 有出入（见下文）。 |
| `GlyphLayout` | `TTyGlyphLayout` | `glLeft` | 字形相对标题的朝向（见下表）。**以前是 protected**——想要非默认朝向必须继承一个子类；现在设计器里直接选。`TTyGlyphContainerButton` 重新声明为 `default glTop`（与它构造函数一致，免得每个 `.lfm` 都写一行）。 |
| `Spacing` | `Integer` | `-1` | 字形与标题之间的间距，单位**逻辑像素**。`-1`（默认）= 交给主题令牌 `--glyph-button-gap`；`>= 0` = 本控件用这个字面像素值。 |
| `HotImageName` / `HotImageIndex` | `string` / `Integer` | `''` / `-1` | 4.0 起。鼠标停在按钮上时画的图（`Images` 里的一项）。名字、序号的规则和 `ImageName` / `ImageIndex` 一样：名字是真正记住的状态，序号是它的另一种写法，没有列表时写下的序号先记着。LCL `TBitBtn` / `TSpeedButton`、VCL 都叫这个名字。见[按状态换图](#按状态换图40-起)。 |
| `PressedImageName` / `PressedImageIndex` | `string` / `Integer` | `''` / `-1` | 4.0 起。按住按钮时画的图。 |
| `DisabledImageName` / `DisabledImageIndex` | `string` / `Integer` | `''` / `-1` | 4.0 起。按钮禁用时画的图，原样画，不再变淡、变灰。 |
| `SelectedImageName` / `SelectedImageIndex` | `string` / `Integer` | `''` / `-1` | 4.0 起。按钮 `Down`（按下不弹起，`:selected` 状态）时画的图，和 LCL 的 `TSpeedButton` 一样。VCL 的 `TButton` 是在获得焦点时画它，这里不是。 |
| `ShowCaption` | `Boolean` | `True` | `False` 让按钮**只显示图标**：字形在整个内容盒里两轴居中，完全不画标题。**解析不出字形的按钮（列表里没有它的图像，也没有 `IconFont`+`GlyphName`）不受影响，照旧显示标题**——没有东西能顶替标题的位置，藏掉它只会画出一个空盒子。`ShowCaption` 只做"拿图标换标题"这一件事。 |

> **`ShowCaption` 与工具条的关系。** [`TTyToolBar.ShowCaptions`](toolbar.md#31-ttytoolbar-自有-published-属性) 通过
> `AdoptShowCaption` 把自己的值当作**容器默认值**下发给每个工具项；**一旦宿主自己写过这个按钮的
> `ShowCaption`，容器就不再动它**（哪怕写进去的值恰好和容器的一样）。容器在工具项加入、以及它自己的
> 标志变化时都会重下发一遍，无条件覆盖会静默抹掉逐按钮的选择——这正是 `Flat` 从前覆写 `StyleClass`
> 踩过的坑。
>
> 属性声明上**刻意不写 `default True`**，改用 `stored`：显式写下的 `ShowCaption := True` 必须能过一趟
> `.lfm` 往返，而 `default True` 恰好会把这一种情况省掉不写——按钮重新加载后就成了"没人写过"，容器
> 会拿自己的值盖上去。

**`TTyGlyphLayout` 的四个值**（对应 LCL `TButtonLayout`，`buttons.pp:42-48`）：

| 值 | 字形位置 | 典型用途 |
|------|----------|----------|
| `glLeft` | 图标在标题**左**侧 | 默认；紧凑命令按钮、工具栏 |
| `glTop` | 图标在标题**上**方 | ribbon 瓷砖（`TTyGlyphContainerButton` 的默认值） |
| `glRight` | 图标在标题**右**侧 | 'more ▾' / 展开箭头那种尾随图标 |
| `glBottom` | 图标在标题**下**方 | 标题在上、图标在下的瓷砖 |

> `glRight` / `glBottom` 是**追加**在枚举末尾的，`glLeft` / `glTop` 的序数没变——已有的 `.lfm` 读回来仍是原来那个成员。

> **`Spacing` 与 LCL 的分歧。** LCL 的 `TCustomSpeedButton.Spacing`（`buttons.pp:433`，`default 4`）把 `-1`
> 解释为"把图标 + 标题整体居中"，这里 `-1` 解释为"**主题说了算**"（`--glyph-button-gap`）。移植过来的按钮
> 若 `Spacing` 是 `4` 这类具体值，得到的就是字面 4 逻辑像素，行为一致。

**共有 public 方法：**

| 方法 | 返回 | 说明 |
|------|------|------|
| `CanShowGlyph` | `Boolean` | 这个按钮此刻是否真的会画图标（列表里真有它的图像，或 `IconFont` + `GlyphName`，或 `GlyphKind`）。以前叫 `HasGlyphSource` 且是 protected，外部布局代码（决定工具条行高、对齐一列标题）够不着。对应 LCL 的 `TCustomBitBtn.CanShowGlyph`（`buttons.pp:214`，public）。**LCL 的签名带一个 `AWithShowMode` 参数，服务于它的 `Application.ShowButtonGlyphs` 机制；本库没有那套机制，所以参数是省略掉的，而不是收下再忽略。** 4.0 起，按钮放在只显示文字的工具条上（`--toolbar-display: text`）、标题又画得出来时，它也答 `False`：图标不画，也不占位置。 |

#### 按状态换图(4.0 起)

按钮在不同状态下可以画不同的图：

| 状态 | 用哪一对属性 | 怎么画 |
|------|-------------|--------|
| 禁用 | `DisabledImageName` / `DisabledImageIndex` | 原样画。这就是禁用态的图，不再按列表的 `DisabledOpacity` / `DisabledGrayscale` 处理 |
| 按住 | `PressedImageName` / `PressedImageIndex` | 和平常的图一样画 |
| `Down` | `SelectedImageName` / `SelectedImageIndex` | 同上 |
| 鼠标停在上面 | `HotImageName` / `HotImageIndex` | 同上 |

- 同时处在几个状态时，按表里的顺序取第一个有图的：禁用最优先，按住比 `Down` 优先，`Down` 比悬停优先。
- 某个状态没给图，或者给的名字、序号列表里没有，就画平常那张图（禁用时照旧按列表的设置变淡）。
- 这些图都来自按钮自己的 `Images`（工具条借给按钮的列表也算）。
- 状态图只**换掉**按钮本来就有的图，不会让一个没有图标的按钮在悬停时冒出图标来：按钮要先有 `ImageName` / `ImageIndex`、`GlyphName`、`GlyphKind` 或 `Kind` 的图标，图标的位置和大小不随鼠标变。

```pascal
SaveBtn.Images := VirtualImageList1;
SaveBtn.ImageName := 'save';
SaveBtn.HotImageName := 'save-filled';
SaveBtn.DisabledImageName := 'save-off';
```

#### `Kind`(4.0 起,只在 `TTyGlyphButton` 上)

`TTyGlyphButton` 对应 `TBitBtn`，所以有 `Kind`。类型就是 LCL 的 `TBitBtnKind`（`Buttons` 单元），代码里写 `Btn.Kind := bkOK` 要在 `uses` 里有 `Buttons`。

| 属性 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `Kind` | `TBitBtnKind` | `bkCustom` | 一次设好标题、图标、`ModalResult`、`Default`、`Cancel`，见下表。设完以后这几个属性照样能改。`bkCustom` 什么都不动。 |
| `DefaultCaption` | `Boolean` | `False` | 标题是 `Kind` 给的时候为 `True`：这时 `Caption` 不写进 `.lfm`，载入窗体时按程序当前的语言重新填。自己改了标题就变成 `False`；设回 `True` 会把 `Kind` 的标题放回去。和 LCL 的同名属性一样。`bkCustom` 的按钮没有可放回的标题，这时标题照常写进 `.lfm`。 |

| `Kind` | 标题（英文 / 中文） | `ModalResult` | `Default` | `Cancel` | 图标 |
|--------|------|---------------|-----------|----------|------|
| `bkOK` | `&OK` / 确定(&O) | `mrOK` | ✓ | | 对勾 |
| `bkCancel` | `Cancel` / 取消(&C) | `mrCancel` | | ✓ | 叉 |
| `bkHelp` | `&Help` / 帮助(&H) | 无 | | | 圆圈里一个问号 |
| `bkYes` | `&Yes` / 是(&Y) | `mrYes` | ✓ | | 对勾 |
| `bkNo` | `&No` / 否(&N) | `mrNo` | | ✓ | 圆圈加一道斜线 |
| `bkClose` | `&Close` / 关闭(&C) | `mrClose` | | | 叉 |
| `bkAbort` | `Abort` / 中止(&A) | `mrAbort` | | | 圆圈里一个叉 |
| `bkRetry` | `&Retry` / 重试(&R) | `mrRetry` | | | 顺时针的箭头 |
| `bkIgnore` | `&Ignore` / 忽略(&I) | `mrIgnore` | | | 向右的箭头 |
| `bkAll` | `&All` / 全部(&A) | `mrAll` | | | 两个对勾 |
| `bkNoToAll` | `No to all` / 全部否(&T) | `mrNoToAll` | | | 圆圈加一道斜线 |
| `bkYesToAll` | `Yes to &All` / 全部是(&A) | `mrYesToAll` | | | 两个对勾 |

- 标题是 `Kind` 自己的一组字符串（`rsTyKindBtn*`），带和 LCL `TBitBtn` 一样的访问键（`&Yes`、`&OK`……，按 Alt+字母触发），跟着程序的语言走；中文照 LCL 中文翻译的写法，在后面加 `(&Y)`。消息对话框的按钮仍用不带访问键的那组。
- `ModalResult` 用的是 LCL 的 `BitBtnModalResults`，和 `TBitBtn` 一样。
- 图标是库里自带的矢量图，用按钮的墨色画（`GlyphColor`，没设就用文字色），跟着主题、悬停、禁用变色。按钮自己有图（`ImageName` / `ImageIndex`、`GlyphName`、`GlyphKind`）时画自己的，`Kind` 的图标让位。想换成别的样子，给按钮设图就行，或者在子类里重写 `DrawKindGlyph`。
- `bkClose` 点下去关闭按钮所在的窗体，不触发 `OnClick`（`ModalResult` 是 `mrNone`，或者是 `mrClose` 而窗体不是模态的时候；和 LCL 一样）。
- `bkHelp` 没有 `OnClick`、也没挂 `Action` 时，点下去显示帮助（按钮的 `HelpContext` / `HelpKeyword`，没有就找父控件的，即 `TControl.ShowHelp`），这是 VCL 的做法；有 `OnClick` 时照常触发 `OnClick`，这是 LCL 的做法。
- 从窗体载入时，`Kind` 只记下来，不改窗体里写着的 `Caption`、`ModalResult`、`Default`、`Cancel`。

#### 换行和命令链接(4.0 起,只在 `TTyGlyphButton` 上)

`TTyGlyphButton` 和 `TTyButton` 一样有 `WordWrap`、`Style`、`CommandLinkHint`，用法见 [button.md 第 10 节](button.md#10-自动换行与命令链接按钮40)。带图标时：

- `WordWrap`：标题在图标旁边（`glLeft` / `glRight`）或下面（`glTop` / `glBottom`）剩下的地方折行；`AutoSize` 的高度把图标算进去。没设 `GlyphSize` 的图标不再撑满按钮高度：并排时一行字高，上下排时 16 像素。
- `Style = bsCommandLink`：左边画按钮自己的图（`ImageName`、`GlyphName`、`GlyphKind` 或 `Kind` 的图标），没有图才画箭头；设了 `GlyphSize` 就按它的大小，否则按 `--commandlink-glyph-size`。

### 3.2 `TTySpeedButton` 额外新增

| 属性 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `GroupIndex` | `Integer` | `0` | `0` = 普通按钮（`Click` 仅触发 `OnClick`）。`>0` 时表现为**单选**：按下自己并抬起**同 Parent、同 GroupIndex** 的其它 `TTySpeedButton`。**代码里写 `Down := True` 与用户点击等效**——互斥逻辑在 `SetDown` 里，不是只在 `Click` 里（与 LCL 的 `SetDown → UpdateExclusive` 一致），所以"恢复上次保存的工具模式"这类代码不会留下一组全按下的按钮。挂了 `Action` 时 `GroupIndex` 跟着动作走；动作的 `Checked` 驱动 `Down`，但与 LCL 一样只在 `GroupIndex <> 0` 且 `AllowAllUp` 时联动（按下后抬不起来的按钮不跟）。 |
| `AllowAllUp` | `Boolean` | `False` | `True` 时，点击**已按下**的按钮会把它切回抬起（整组可全部抬起）；`False`（默认）时已按下的按钮再点保持按下（严格单选），代码写 `Down := False` 同样被拒绝——只有分组自己的换选能放开它。**把它从 `True` 改回 `False` 会当场重建约束**：若此时整组无人按下，就按下正在配置的这一个（否则会留下一个"什么都没选"的单选组，直到用户碰巧点一下）。 |
| `ShowColorBar` | `Boolean` | `False` | 在图标下面画一条色条,显示按钮要应用的颜色。色条和图标一样宽、紧贴在图标下面;没有图标时画在标题文字下面。高度和间距是主题令牌 `--colorbar-height`(3px)、`--colorbar-gap`(1px,可为负),按钮的最小高度把它算进去。自动大小的图标(没设 `GlyphSize`)会缩小给色条让位,比旁边没有色条的按钮的图标小;设了 `GlyphSize`(或工具条的 `IconSize`)图标就保持原大,色条放在它下面。和 `TTyToolButton` 上的同名属性是同一套,详见 [工具条文档 3.2.6 节](toolbar.md#326-色条showcolorbar--colorbarcolor)。 |
| `ColorBarColor` | `TColor` | `clDefault` | 色条的颜色。`clDefault` = 「自动」,用按钮当前状态的主题文字色;`clNone` = 「无颜色」,画成空心框;其它颜色照画。 |

**`TTySpeedButton` public 方法：**

| 方法 | 返回 | 说明 |
|------|------|------|
| `FindDownButton` | `TTyCustomSpeedButton` | 本按钮所在分组当前被按下的那一个；全部弹起时返回 `nil`，`GroupIndex = 0`（未分组）也返回 `nil`。以前只有"释放兄弟"的写侧、没有读侧，每个 app 都得自己写一遍带类型判断的 `Parent.Controls` 扫描。**作用域分歧要说清楚**：本实现只扫**直接父容器**，与 `UnpressSiblings`、与 LCL 的 `UpdateExclusive`（`include/speedbutton.inc:479-491`，`Parent.Broadcast`）一致；LCL 自己的 `FindDownButton` 却扫整个窗体（`include/speedbutton.inc:81-111`），因而可能返回一个它自己的分组逻辑根本不管的按钮。 |

### 3.3 继承自 [[TTyCustomButton]] 的常用成员

`Caption`、`Down`（`:selected` 常驻选中态）、`Default`、`Cancel`、`ModalResult`、`ShowBadge`/`BadgeValue`/`BadgePosition`/`OnBadgeDisplay`（数字角标）、`AnimationsEnabled`（悬停背景渐变）、`Enabled`、`Font`、`Align`、`Anchors`、`StyleClass`、`Controller`、`OnClick` 等——细节见 [button.md](button.md)。

---

## 4. 绘制机制（DrawContent + 字形）

三者都**只重写** `DrawContent`（`TTySpeedButton` 另重写 `Click` / `SetDown`，各自重写 `Create` 设默认值），不触碰框架/状态/角标绘制路径：

1. 基类 `RenderTo`（继承自 TTyCustomButton）先画框架、算内边距，再把已内缩的内容矩形交给 `DrawContent`。
2. `TTyGlyphButtonBase.DrawContent`：
   - 若 `IconFont = nil`、`GlyphName` 为空或内容区退化 → 直接 `inherited DrawContent`（居中标题，即普通按钮）。**这几条提前返回在 `ShowCaption` 之前，正是"没有图标的按钮永远不会被藏掉标题"的实现所在。**
   - 否则算出字形像素大小（显式 `GlyphSize` 优先，否则按布局自动适配），再按 `ShowCaption` 分两路切内容矩形：
     - `True`（默认）→ 纯函数 **`TyGlyphButtonSplit`** 切成 **字形矩形 + 标题矩形**（中间的间隔：`Spacing >= 0` 时用它，否则用主题令牌 `--glyph-button-gap`）；
     - `False` → 纯函数 **`TyGlyphButtonIconOnlyRect`** 给出两轴居中的字形矩形，标题矩形为空。
   - 取图：`GlyphKind` 设了就画画笔自带的矢量字形；否则列表里有这个按钮的图像（`Images` + `ImageName`/`ImageIndex`）就画图像，走和列表类控件同一条路（`tyControls.ImageDraw`，按图层的设备像素现画）；再否则 `IconFont.RenderGlyph(GlyphName, px, color)`。位图居中合成进字形矩形后释放。
   - 图像的颜色由**列表**说了算，按钮不再自作主张：图片集里的图保持自己的颜色，图标字体的字形（以及列表说要跟宿主颜色走的项）用"墨色"画——`GlyphColor` 设了就是它，否则是当前状态的 `TextColor`。按钮禁用时，图像按列表类控件画禁用行的办法变淡（`TyGhostedAlpha`）；用墨色画的字形不再变淡，因为禁用状态的 `TextColor` 已经是淡的。
   - 最后 `inherited DrawContent(APainter, 标题矩形, AStyle)` 在剩余矩形里画标题（`ShowCaption = False`、空标题或无空间时跳过）。

### 纯函数 `TyGlyphButtonSplit`（可无头单测）

```pascal
procedure TyGlyphButtonSplit(const AContentRect: TRect; AGlyphPx, AGapPx: Integer;
  ALayout: TTyGlyphLayout; out AGlyphRect, ACaptionRect: TRect);
```

- `glLeft`：字形是靠左、垂直居中的 `AGlyphPx` 见方正方形；标题取其右侧（跨过 `AGapPx`）到内容区右边。
- `glRight`：镜像——字形靠右、垂直居中；标题取其左侧（跨过 `AGapPx`）到内容区左边。
- `glTop`：字形是靠上、水平居中的正方形；标题取其下方（跨过 `AGapPx`）到内容区底边。
- `glBottom`：镜像——字形靠下、水平居中；标题取其上方（跨过 `AGapPx`）到内容区顶边。
- `AGlyphPx <= 0`（无字形）→ 字形矩形为空，标题保留整个内容矩形。
- 字形被**钳制**在内容盒内，超大字形绝不会把标题挤成负宽/负高矩形。

例（内容区 100×40、字形 20px、间隔 6px、glyph-left）：字形 `(0,10)-(20,30)`，标题 `(26,0)-(100,40)`。

### 纯函数 `TyGlyphButtonIconOnlyRect`（可无头单测）

```pascal
function TyGlyphButtonIconOnlyRect(const AContentRect: TRect; AGlyphPx: Integer): TRect;
```

`ShowCaption = False` 时的字形矩形：内容区里**两轴居中**的 `AGlyphPx` 见方正方形，并钳制到内容盒的短边，
超大字形绝不会探出盒外。`AGlyphPx <= 0` 或内容区退化 → 返回内容区原点处的空矩形（绝不返回负矩形）。

> **它不是"标题矩形为空的 `TyGlyphButtonSplit`"。** `TyGlyphButtonSplit` 把字形**贴边**放
> （`glLeft` 靠左、`glTop` 靠上），正是因为后面跟着标题；标题一旦没有了，这个贴边就让图标歪在一侧、
> 原先放文字的地方空出一片，一排只显示图标的工具项看上去参差不齐。

---

## 5. 状态与主题

伪类状态与 [[TTyButton]] 完全一致：`:hover` / `:focus` / `:active` / `:disabled` / `:selected`（由 `Down` 驱动，`TTySpeedButton` 分组用它做单选高亮）。

内建主题让三者与 `TyButton` 共写规则，所以**默认外观就是一个普通按钮**。要改扁平/瓷砖观感，有两条路：

**① 写各自的 typeKey（推荐，一次配置到处生效）** —— 这正是它们各自成键的意义：

```css
/* 全库的 speed button 常态扁平,只在悬停/选中时显底 */
TySpeedButton           { background: alpha(--surface, 0); border-color: alpha(--border, 0); }
TySpeedButton:hover     { background: var(--surface-hover); }
TySpeedButton:selected  { background: var(--surface-active); }
/* ribbon 瓷砖同理,与对话框按钮互不相干 */
TyGlyphContainerButton  { background: alpha(--surface, 0); border-color: alpha(--border, 0); }
```

**② 挂 `StyleClass`（逐实例）** —— 内置的 `ghost` 变体对三个键都有定义：

```css
TyButton.ghost, TySpeedButton.ghost, TyGlyphContainerButton.ghost { background: alpha(--surface, 0); border-color: alpha(--border, 0); }
```

> ⚠️ 放在 [`TTyToolBar`](toolbar.md) 里的 speed button：工具条的 `Flat` 只在 `StyleClass` **为空**时写入
> `'ghost'`，所以宿主自己设的变体现在能保留下来。但 [`TTyToolBarEx`](toolbarex.md) 仍然整体覆写——
> 在溢出工具条上请走第 ① 条。
>
> 另外，`TTyGlyphButton` 没有自己的键（它解析 `TyButton`），所以改它的外观 = 改 `TyButton` = 改全库按钮。

---

## 6. 代码示例

```pascal
uses
  tyControls.Controller, tyControls.Types,
  tyControls.IconFont, tyControls.GlyphButtons;

TyDefaultController.LoadTheme('themes/light.tycss');

// 1) 一个共享的图标字体源
var Icons: TTyIconFont;
Icons := TTyIconFont.Create(Self);
Icons.FontFile := 'assets/fontawesome.ttf';   // Windows 进程私有加载
Icons.FontFamily := 'Font Awesome 6 Free';
Icons.MapGlyph('save', $F0C7);
Icons.MapGlyph('open', $F07C);

// 2) 紧凑命令按钮:图标 + 文字并排
var Cmd: TTyGlyphButton;
Cmd := TTyGlyphButton.Create(Self);
Cmd.Parent := Self;
Cmd.SetBounds(24, 24, 96, 30);
Cmd.IconFont := Icons;
Cmd.GlyphName := 'save';
Cmd.Caption := '保存';
// Cmd.GlyphColor := TyRGB(40, 120, 220);   // 可选:覆盖字形色(默认与标题同色)

// 3) Ribbon 风格大按钮:大图标在上,文字在下
var Ribbon: TTyGlyphContainerButton;
Ribbon := TTyGlyphContainerButton.Create(Self);
Ribbon.Parent := Self;
Ribbon.SetBounds(140, 24, 72, 64);
Ribbon.IconFont := Icons;
Ribbon.GlyphName := 'open';
Ribbon.Caption := '打开';
Ribbon.GlyphSize := 28;   // 更大的字形(默认 24)

// 4) 工具栏分组切换(单选,像 TSpeedButton)
var i: Integer; Names: array[0..2] of string = ('save', 'open', 'save');
for i := 0 to 2 do
begin
  var Sp: TTySpeedButton;
  Sp := TTySpeedButton.Create(Self);
  Sp.Parent := Self;
  Sp.SetBounds(24 + i * 36, 108, 32, 32);
  Sp.IconFont := Icons;
  Sp.GlyphName := Names[i];
  Sp.StyleClass := 'ghost';   // 扁平观感
  Sp.GroupIndex := 1;         // 同组单选
end;
// 点击其中一个 -> 它 Down、同组其它抬起。设 AllowAllUp := True 可再点抬起。

// 5) 图像列表里的图标(跨平台,各系统一致)
var Pics: TTyImageCollection; List: TTyVirtualImageList; Img: TTyGlyphButton;
    Bmp: TBGRABitmap;
Pics := TTyImageCollection.Create(Self);
Bmp := TBGRABitmap.Create('icons/save.png');
try Pics.AddBitmap('save', Bmp); finally Bmp.Free; end;
List := TTyVirtualImageList.Create(Self);
List.Collection := Pics;
List.Names.Add('save');
Img := TTyGlyphButton.Create(Self);
Img.Parent := Self;
Img.SetBounds(24, 150, 96, 30);
Img.Images := List;
Img.ImageName := 'save';   // 或 Img.ImageIndex := 0
Img.Caption := '保存';
```

### 关联 Action 时的图标

一条总规矩：**Action 只给图标，从不拿走图标**。

- 给按钮指定 `Action` 的那一刻，Action 的 `ImageIndex` 是 `0` 或以上，才写进按钮的 `ImageIndex`；是 `-1`（Action 没有图标）就什么都不动，按钮自己的 `ImageName` / `ImageIndex` 原样保留。
- 读窗体时，只有**自己什么都不画**的按钮才接 Action 的序号：没有图像（`ImageName` / `ImageIndex`），也没有 `GlyphName`、`GlyphKind`。所以 3.x 的窗体里，一个画着字体字形、又关联了带菜单 `ImageIndex` 的 Action 的按钮，打开后还是那个字形。
- 之后 Action 的 `ImageIndex` 再变，只要按钮显示的还是 Action 给的那个图标，就跟着变（变成 `-1` 也跟着清掉，那本来就是 Action 的图标）。按钮换了别的图标之后就不再跟。

和 LCL 的 `TToolButton` 的区别：LCL 指定 Action 时把 Action 的序号原样写给按钮，`-1` 也照写，按钮自己的图标就没了；读窗体时 LCL 只看按钮的序号是不是 `-1`，不管它画没画着别的东西。这里 `-1` 不写，读窗体时画着字形的按钮也不接。

序号在哪个列表里查？按钮自己的 `Images`，没有的话是工具条借给它的那个——**`ActionList.Images` 不参与**，LCL 的工具条也不看它。

### 从 3.x 迁移

3.x 的 `Images` 直接接一个 `TTyImageCollection`，4.0 起接的是图像列表。旧窗体里 `Images = ImageCollection1` 这一行读进来时会被丢掉（属性留空，`ImageName` 保留）。在设计器里打开窗体时会说一声，列出这个窗体里所有这样的引用：`TTyForm` 弹一条提示，别的窗体（普通 `TForm`、数据模块、框架）写进 IDE 的"消息"窗口。程序运行时什么都不显示。改法：

1. 放一个 `TTyVirtualImageList`，`Collection` 指向原来那个图片集，`AutoFill` 设为 `True`（或者在 `Names` 里列出用到的名字）；
2. 把按钮的 `Images` 指向这个列表，保存窗体。`ImageName` 不用动。

按钮关联了 `Action` 的，留意上面"关联 Action 时的图标"：4.0 的按钮会接 Action 的 `ImageIndex`（3.x 不接）。只有自己什么都不画的按钮才接，画着字形或已有图像的按钮不受影响；如果某个只有标题的按钮打开后多了一个图标，那是 Action 的 `ImageIndex` 给的——把 Action 的 `ImageIndex` 设成 `-1`，或者给按钮另指定图标。

有一处画面会变：3.x 的按钮**总是**把图片集里的图按标题颜色整片染色，4.0 由列表决定——图片集里的图保持自己的颜色。如果你的图标是单色蒙版、原本靠染色跟着主题（深色主题下变白），请在那个列表上打开 `TintImages`，图片集里的图就当蒙版用、按按钮的墨色（`GlyphColor`，或标题颜色）画，和以前一样。

---

## 7. 注意事项

- **字形像素需要真实的图标字体（真机）：** 渲染出的字形依赖已加载/安装的图标字体。请通过 [[TTyIconFont]] 的 `FontFile`（Windows 进程私有加载）或在系统安装对应字体族，并把 `FontFamily` 设为该族名。**无头/单元测试环境下没有字体，`RenderGlyph` 返回空透明位图——逻辑正确但画不出可见字形**，属预期；此时按钮仍正常显示标题与框架。
- **无字形即普通按钮：** `IconFont = nil` 或 `GlyphName` 未映射时，`DrawContent` 干净退化为居中标题的普通 [[TTyButton]]，绝不崩溃。
- **`GlyphColor` 哨兵：** 默认 `TyGlyphButtonColorDefault`（全透明 `$00000000`）表示“用主题 `TextColor`”，与标题同色；设为任意其它 `TTyColor`（`$AARRGGBB`）即覆盖。
- **尺寸随 PPI 缩放：** `GlyphSize` 与字形-标题间隔（`Spacing`，或它为 `-1` 时的主题令牌 `--glyph-button-gap`）都是逻辑像素，渲染时经 `TTyPainter.Scale` 按目标 DPI 缩放。
- **`TTySpeedButton` 分组：** 单选/互斥在 `SetDown` 里实现（同 Parent 扫描同 `GroupIndex` 的兄弟），因此**代码写 `Down := True`、直接调用 `Click`、用户点击**三条路都会触发分组逻辑；`Enabled = False` 时 `Click` 为空操作（不按下、不影响兄弟）。选中高亮复用 `Down` 的 `:selected` 状态。
- **`ShowCaption` 不会画出空按钮：** 无字形源时它不生效（标题照画）；这条规则让 `TTyToolBar.ShowCaptions` 那个与 LCL 对齐的 `False` 默认值不至于把现有应用里的纯文字工具条全部抹白。
- **基类不注册面板：** `TTyGlyphButtonBase` 仅作共享父类，不出现在组件面板;面板上注册的是三个具体类。

---

## 相关

- [[TTyCustomButton]] —— 基类，提供框架、状态、悬停渐变、角标、Default/Cancel/ModalResult。
- [[TTyIconFont]] —— 图标字体源，`RenderGlyph` 光栅化字形。
- [[TTyCharImage]] —— 只显示单个字形的叶子图形控件（同样的字形合成机制）。
- **右到左镜像：** `GlyphLayout` 的左右一对会翻转（`glLeft` ↔ `glRight`），上下一对不动（`glTop`/`glBottom` 没有阅读方向）。这与 LCL 给 `TBitBtn` 备的 `BidiAdjustButtonLayout`（`buttons.pp:700`）是同一张表，所以 ty 图标按钮和 `TBitBtn` 在同一个右到左窗体上会把图标放在同一侧。尺寸不变，只是三段的顺序变了。
