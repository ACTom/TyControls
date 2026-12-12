# TTyUpDown

## 1. 概述

TTyUpDown 是**独立的上/下微调按钮对**,继承自 `TTyGraphicControl`。点一下按钮把 `Position` 按 `Increment` 步进;**按住自动连发**(先一段延迟,再快速重复)。竖排(默认)上按钮在上、下按钮在下;横排则下按钮在左、上按钮在右。它自身不含编辑框——通过 `OnChange` 读 `Position`,可绑定到任意控件(编辑框、标签等)。typeKey 是它自己的 `'TyUpDown'`。

> 若要"编辑框 + 内置上下箭头"的一体控件,用 [TTySpinEdit](spinedit.md);TTyUpDown 是**分离**的按钮对。

---

## 2. 单元与 typeKey

| 项目 | 值 |
|------|-----|
| 单元 | `tyControls.UpDown` |
| `GetStyleTypeKey` 返回值 | `'TyUpDown'`(**自有键**:外框 / 背景 / 边框 / 箭头墨色 / 中缝分隔线)|

从前它返回 `'TyButton'`,于是「一个命令按钮」和「一个附在字段旁的微调器」在主题层无法区分:皮肤
给按钮做个 accent 填充的悬停态,微调器就有半边被涂成强调色,而皮肤没有任何选择器能把它们分开。
`themes/light.tycss` 把 `TyUpDown` 并列写进了 `TyButton` 那条规则的选择器列表,所以默认外观与从前
一致;要调它请写 `TyUpDown`,**不要**改 `TyButton` —— 那会改掉全应用的每一个按钮。

```pascal
uses tyControls.UpDown;
```

---

## 3. 属性表

| 属性 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `Min` | `Integer` | `0` | 下限。 |
| `Max` | `Integer` | `100` | 上限。 |
| `Position` | `Integer` | `0` | 当前值(夹紧到 `[Min,Max]`)。 |
| `Increment` | `Integer` | `1` | 每步增量(下限 1)。 |
| `Orientation` | `TTyUpDownOrientation` | `udoVertical` | `udoVertical` / `udoHorizontal`。 |
| `Wrap` | `Boolean` | `False` | 越界时是否回绕到另一端(而非停在边界)。**回绕会带着溢出量继续走,不丢弃**:`Min=0` / `Max=10` / `Increment=4` 时从 9 往上一步得 **2**(9→10→0→1→2),而不是直接跳到 `Min`。早前是直接贴到对端,于是步长大于 1 的回绕微调器悄悄从"加法器"变成了"复位钮"。 |
| `OnChange` | `TNotifyEvent` | — | `Position` 变化时触发。 |
| `OnArrowClick` | `TTyUpDownClickEvent` | — | **(API parity 新增)** 每一"步"触发一次,并告诉你按的是哪半边:`procedure(Sender: TObject; AButton: TTyUpDownButton) of object`,`AButton` 取 `udbPrev`(下 / 减)或 `udbNext`(上 / 加)。 |
| `MinRepeatInterval` | `Byte` | `100` | **(API parity 新增)** 按住不放时连发的间隔下限(毫秒),小于 25 会被抬到 25——与 LCL 的 setter 同一个下限(`customupdown.inc:666-670`),默认值也一致。早前连发速度是写死的常量(60ms),`0..10000` 这种范围快得没法停在想要的值上,无障碍设置想调慢也无从调起。 |
| `OnChanging` | `TTyUpDownChangingEvent` | — | **(API parity 新增)** 否决钩子:`procedure(Sender: TObject; var AAllowChange: Boolean) of object`。在步进**提交之前**询问;把 `AAllowChange` 置 `False` 就拒绝这一步——值不动,`OnChange` 不发,`OnArrowClick` 也不发。早前只能在 `OnChange` 里把值写回去,而那会重入 setter 再发一次 `OnChange`。 |
| `OnChangingEx` | `TTyUpDownChangingEventEx` | — | **(API parity 新增)** 同一个否决,但多告诉你**这一步会落到哪个值**与方向:`procedure(Sender: TObject; var AAllowChange: Boolean; ANewValue: Integer; ADirection: TTyUpDownDirection) of object`。两个钩子依次共用同一个 `AAllowChange`,任一个都能拒绝(LCL `CanChange`,`customupdown.inc:332-341`)。 |
| `Associate` | `TWinControl` | `nil` | **(API parity 新增)** 绑定的伴随字段。见第 6 节。 |
| `AlignButton` | `TTyUpDownAlignButton` | `udaRight` | **(API parity 新增)** 按钮对贴在 `Associate` 的哪一侧:`udaLeft` / `udaRight` / `udaTop` / `udaBottom`。没绑定时不起作用。 |
| `Thousands` | `Boolean` | `True` | **(API parity 新增)** 写进 `Associate` 的数字是否按三位分组(`12,345`)。与 LCL 默认值一致。 |
| `ArrowKeys` | `Boolean` | `True` | **(API parity 新增)** 在 `Associate` **内部**按方向键是否步进。与 LCL 默认值一致。 |
| `Images` / `UpImageName` / `UpImageIndex` / `DownImageName` / `DownImageIndex` | | 空 / 空 / -1 / 空 / -1 | 用图片列表里的图标代替两半的箭头，对应 VCL `TSpinButton` 的 `UpGlyph` / `DownGlyph`。两半共用一个 `Images`;`Up` 是加的那一半(竖排在上，横排在右)。只给一半设了图标时，另一半照常画箭头。图标按半边的大小居中绘制，最大 16 个逻辑像素；图标字体的图标随悬停、按下、禁用变色，彩色图片保持原色，控件禁用时变淡。规则和其他图标控件一样：`ImageName` 是保存在窗体里的名字，换了列表里的顺序也不会错 |

继承:`Align` / `Anchors` / `StyleClass` / `Controller`。

---

## 3.1 绑定伴随字段(`Associate`)

这是大家往窗体上放一个上下按钮对的**头号理由**:"把它粘到 `Edit1` 上"。绑上之后:

```pascal
uses tyControls.UpDown, tyControls.Edit;

Ed := TTyEdit.Create(Self);   Ed.Parent := Self;  Ed.SetBounds(20, 20, 80, 24);
Ud := TTyUpDown.Create(Self); Ud.Parent := Self;
Ud.Min := 0; Ud.Max := 1000; Ud.Position := 5;
Ud.Associate := Ed;           // 自己贴到 Ed 右边,并把 5 写进去
```

| 绑定之后会发生什么 | 说明 |
|---|---|
| **写入** | 每次步进(点击 / 连发 / 方向键 / 滚轮)、以及代码写 `Position`,都会改写字段文字。 |
| **读回** | 读 `Position` 会**先去解析字段的文字**。用户在框里敲 42 再点向上 → 得 43,而不是"按钮上次写进去的值 + 1"。文字读不成整数(空串、只有一个 `-`、一串字母)时**保留当前值** —— 半截输入不会把值重置。 |
| **位置** | 按 `AlignButton` 贴到字段一侧;字段移动 / 改大小时跟着走。 |
| **状态** | 字段的 `Enabled` / `Visible` 变化会同步过来。 |
| **键盘 / 滚轮** | `ArrowKeys` 开时,在**字段里**按 ↑/↓(横排时 ←/→)步进;在字段上滚滚轮也步进。 |

**它认字段的哪个属性:** 优先写字段 published 的 `Text`(`TTyEdit`、`TTyMemo`、LCL 的 `TEdit`),
没有才退回 `Caption`。LCL 只写 `Caption` —— 它家的编辑框都把 `Caption` 经 `RealSetText` 路由到
同一根字符串上。3.0 的 `TTyEdit` 画的是自己的 `FText`,`Caption` 指向句柄那份看不见的原生文字,
照抄 LCL 会一个字都不动,所以才先找 `Text`。4.0 起本库的编辑框、多行编辑框、组合框也像 LCL 那样
让 `Caption` 就是 `Text`,所以从 `TTyCustomEdit` 派生、没有发布 `Text` 的编辑框,一样能被驱动。

**一个字段只能被一个按钮对驱动。** 绑第二个会抛异常(LCL 同样如此)——两个微调器抢一个框,
症状是"点一下加二",不出声的话根本没法查。

**与 LCL 的两处有意差异:**

1. **不因为父控件不同而拒绝绑定。** LCL 要求 `Associate.Parent = Self.Parent`,不满足就**默默**
   不绑 —— 而 `.lfm` 流式化时这会**悄悄丢掉**那条属性。这里改成:绑定照常成立,只有**自动贴位**
   跳过(别人家坐标系里的 `Left`/`Top` 贴过来只会落到莫名其妙的地方)。
2. **`Thousands` 的 setter 会立刻重画字段。** LCL 那个 setter 只是赋值,于是改完之后
   屏幕上还是旧写法,要等下一次步进才换过来。

**事件怎么算(与本族"状态 vs 意图"的规矩一致):**

| | 会不会发生 | 为什么 |
|---|---|---|
| 代码写 `Position := N` → 改写字段 | **会** | 字段是这个数字的**第二个视图**。视图跟不上值,那就是在显示假的。 |
| 代码写 `Position := N` → 问 `OnChanging` / `OnChangingEx` | **不会** | 否决钩子问的是**意图**("用户可以这么做吗"),而赋值是命令,不是提案。 |
| 代码写 `Position := N` → 发 `OnChange` | **会** | `OnChange` 是**状态**事件:值确实变了。 |
| 在字段里按方向键 → 问 `OnChanging` / 发 `OnArrowClick` | **会** | 在绑定字段里按方向键**就是**在按那个箭头,和点鼠标走同一条手势路径。LCL 也一样(`AssociateKeyDown` → `AdjustPos` → 按钮的 `Click` → `CanChange`)。 |
| 读回同步(用户敲了字)→ 发 `OnChange` | **会** | 同上:值真的变了,而且是用户改的。 |

---

## 4. 事件

| 事件 | 说明 |
|------|------|
| `OnChange` | `Position` 改变(点击 / 连发 / 代码设值)后触发。 |
| `OnArrowClick` | **每一步**触发一次(含按住时的每一次连发 tick,与 LCL `TUpDown.OnClick` 一致),并带上方向 `udbPrev` / `udbNext`。与 `OnChange` 不同,**值没动也照发**(已经顶到 `Min` 或 `Max` 时),所以"用户按了但没反应"是可观测的;反过来,代码直接写 `Position` 没有"按下"可言,不触发它。 |
| — | **触发顺序(API parity 修正)**:`OnChanging` / `OnChangingEx` → （获准后）`Position` 移动 → `OnChange` → `OnArrowClick`。`OnArrowClick` 现在在值**落定之后**发,所以处理函数里读 `Position` 拿到的是这一按产生的值。早前它先发,于是每一个这样的处理函数读到的都是**自己这次事件之前**的值——错一步,而且只会表现为下游控件的数据迟一拍。LCL 的顺序相同(`customupdown.inc:371-374`)。 |

> **为什么另起一个名字,而不是用 `OnClick`:** TTyUpDown 从基类继承来的 `OnClick` 是普通的
> `TNotifyEvent`,而 LCL 的 `TUpDown` 把**同一个名字**给了 `(Sender; Button: TUDBtnType)` 事件。
> 从 Lazarus 移植过来的代码能编译、能把那个"以为会收到方向"的处理器挂上去,然后什么方向也收不到
> ——两边都合法,没有任何诊断。改继承来的那个不在选项内,于是带方向的事件用自己的名字。

---

## 5. 状态与主题

### 解析的主题键

| typeKey | 画什么 |
|---------|--------|
| `TyUpDown` | 整个控件的普通态:`DrawFrame` 的背景 + 边框 + 圆角、两个箭头字形的墨色(取 `color`),以及两半之间那条中缝分隔线(取 `border-color`,厚度 = `border-width`)。 |
| `TyButton` | **仅**悬停 / 按下那一半的背景叠加色。见下方提醒。 |

**没有子部件键。** 上下两半没有各自的 typeKey——形如 `TyUpDownButton` 的键**并不存在**(子部件拆键
属于本轮有意推迟的扩展,别往主题里写)。箭头也不走图标字体覆盖:本控件直接调 `P.DrawGlyph`,因此
`--glyph-arrow-up` / `--glyph-arrow-down` 这类令牌(`TTySpinEdit` 认)在这里**不生效**,箭头笔画粗细
也是代码字面量 `3`。

> **状态背景仍读 `TyButton`(现状,非设计):** `Paint` 中给悬停 / 按下的那一半叠背景时,代码写的是
> `ResolveStyle('TyButton', StyleClass, states)` —— 唯一一处没有跟着换成自有键的地方。也就是说
> `TyUpDown:hover` / `TyUpDown:active` 的 `background` **画不出来**,那半边的高亮色仍由
> `TyButton:hover` / `TyButton:active` 决定。除背景外的一切(外框、边框、中缝、箭头墨色)都已走
> `TyUpDown`。要改半边高亮色,眼下只能改 `TyButton` 的状态背景(会波及全应用按钮)。

---

## 6. 代码示例(绑定到一个编辑框)

```pascal
uses tyControls.Controller, tyControls.UpDown, tyControls.Edit;

var Ud: TTyUpDown; Ed: TTyEdit;
Ed := TTyEdit.Create(Self); Ed.Parent := Self; Ed.SetBounds(20, 20, 60, 26);
Ud := TTyUpDown.Create(Self); Ud.Parent := Self;
Ud.Min := 0; Ud.Max := 20; Ud.Position := 5;
Ud.Associate := Ed;   // 贴到 Ed 右侧,双向同步,方向键与滚轮都能用
```

要**手动**驱动别的东西(不是编辑框、或者要自己决定格式),不绑 `Associate`,照旧读 `Position`:

```pascal
Ud.OnChange := @UpDownChanged;   // 在处理器里:Lbl.Caption := Format('%d 件', [Ud.Position]);
```

---

## 7. 注意事项

- **分离 vs 一体:** 一体式数值框用 [TTySpinEdit](spinedit.md);需要把上下按钮贴到别处(如自定义布局)时用 TTyUpDown。绑了 `Associate` 的 TTyUpDown + TTyEdit 与 TTySpinEdit 很接近,两者的输入框都是完整的编辑框(选区、剪贴板、撤销、IME 都在);区别是按钮能不能放到别处。
- **自动连发:** 按住某一半会先延迟 ~0.4s 再以 `MinRepeatInterval`(默认 100ms)的间隔连续步进,松开 / 移出即停。连发的每一 tick 都会发 `OnArrowClick`。
- **按钮对自己仍然不能被 Tab 选中。** 它是 `TTyGraphicControl`,没有窗口句柄,拿不到焦点 —— `ArrowKeys` 解决的是**在被绑定字段里**按方向键,那个键是送到字段(有句柄、能聚焦)上的。想要一个能 Tab 进去的数值框,用 [TTySpinEdit](spinedit.md)。
- **`Wrap` 带进位:** 回绕不丢溢出量(见第 3 节 `Wrap`);`Wrap=False` 时仍是贴到边界停住。
- **纯逻辑可测:** 半区命中 `TyUpDownHit`、半区矩形 `TyUpDownButtonRect`、夹紧 / 回绕 `TyUpDownClamp` 都是纯函数,已单元测试(`test.updown`)。
- **主题驱动:** 颜色取自 `TyUpDown`,不硬编码;唯一例外是悬停 / 按下半边的背景仍解析 `TyButton`(见第 5 节)。
- **`:disabled` 在随库主题下不变淡:** `light` / `dark` / `auto` 的 `:disabled` 选择器列表里没有 `TyUpDown`,而主题一旦定义过某 typeKey,内置基础层对该键就整体不再兜底,所以禁用时不会降透明度。需要就在自己的主题里补一条 `TyUpDown:disabled { opacity: var(--disabled-opacity); }`(`green.tycss` 与 `aero` / `bootstrap` / `office` / `xp` 四套 builtin 已有)。
