# TTyRelativePanel — API 参考

## 1. 概述

`TTyRelativePanel` 是 TyControls 库中的**相对布局容器**，继承自 [`TTyCustomPanel`](panel.md)，对应 VCL 的 `TRelativePanel`（也就是 WinUI 的 `RelativePanel`、Android 的 `RelativeLayout`）。每个子控件用一组**规则**说明自己靠着谁放：在某个兄弟的右边、和另一个兄弟上沿对齐、贴着面板右边……面板按规则算出每个子控件的位置；同一轴的两条边都用 `Align…` 对齐时，子控件可以**拉伸**到两条边之间。

规则写在面板的 `ControlCollection` 里，**在对象检查器里设，存进窗体文件**（4.0 起，#473）。往面板上放一个控件，`ControlCollection` 里就多一项；选中这一项，对象检查器里列出它的全部规则。将 VCL 窗体中的 `TRelativePanel` 换成 `TTyRelativePanel` 后，可以保留同名的布局规则。

它是**真正的 LCL 容器**（有窗口句柄，`csAcceptsControls`），子控件直接以其为 `Parent`。外观、边框、圆角、内边距全部沿用 `TyPanel` 主题——它自己一个像素都不画，因此**刻意不设独立 typeKey**（理由见第 2 节）。

> **4.0 以前**：规则只能用 `SetRules` 在代码里设，不进窗体文件；一个子控件只能参照一个兄弟；只算位置，不拉伸。这些代码接口照样能用，写的就是 `ControlCollection` 里的同一项（见第 5 节）。

---

## 2. 单元与 typeKey

| 项目 | 值 |
|------|-----|
| 单元 | `tyControls.RelativePanel` |
| `GetStyleTypeKey` 返回值 | `'TyPanel'`（**刻意借用**，见下） |
| 基类 | `TTyCustomPanel`（继承自 `TTyCustomControl` → `TCustomControl`） |
| 默认尺寸 | 240 × 160（逻辑像素） |

```pascal
uses tyControls.RelativePanel;
```

> **为什么这个借用是对的：** 2026-07 的 typeKey 审计把 51 个借别人键的控件改成了各自持有自己的键，`TTyRelativePanel` 是**明确判定为不该改**的三个之一。它**一个像素都不自己画**——整个单元里没有 `Paint`、没有 `RenderTo`，全部输出来自 `TTyPanel.RenderTo`。它**就是一个面板**：同样的框、同样的可选标题、同样的内边距，差别只在**布局策略**——而布局策略不是皮肤需要区分的视觉身份。
>
> 因此：在 `.tycss` 中给 `TyPanel` 写的规则（`background` / `border` / `radius` / `padding` …）都会作用到它，这是预期行为。子控件的定位以「内容区」（本体扣除主题 `padding` 和 `BorderWidth` 后的内部矩形）为准。
>
> **子部件 typeKey：没有。** 本控件不绘制任何子部件。

---

## 3. 规则

`ControlCollection` 的每一项（`TTyRelativePanelControlItem`）对应一个子控件（`Control`），名字和 VCL 一样：

### 3.1 参照兄弟

每条规则各填一个兄弟控件（同一面板上的另一个子控件），留空就是没有这条规则。

| 规则 | 含义 |
|------|------|
| `RightOf` | 放在这个兄弟右边：左边 = 兄弟右边 + `Spacing` |
| `LeftOf` | 放在这个兄弟左边：右边 = 兄弟左边 − `Spacing` |
| `Below` | 放在这个兄弟下面：上边 = 兄弟下边 + `Spacing` |
| `Above` | 放在这个兄弟上面：下边 = 兄弟上边 − `Spacing` |
| `AlignLeftWith` | 左边和兄弟左边对齐 |
| `AlignRightWith` | 右边和兄弟右边对齐 |
| `AlignTopWith` | 上边和兄弟上边对齐 |
| `AlignBottomWith` | 下边和兄弟下边对齐 |
| `AlignHorizontalCenterWith` | 和兄弟水平居中对齐 |
| `AlignVerticalCenterWith` | 和兄弟垂直居中对齐 |

### 3.2 参照面板

| 规则（`Boolean`） | 含义 |
|------|------|
| `AlignLeftWithPanel` / `AlignRightWithPanel` | 贴内容区左边 / 右边 |
| `AlignTopWithPanel` / `AlignBottomWithPanel` | 贴内容区上边 / 下边 |
| `AlignHorizontalCenterWithPanel` / `AlignVerticalCenterWithPanel` | 在内容区里水平 / 垂直居中 |

### 3.3 一条轴怎么定

水平、垂直两条轴分开计算。每条轴按以下顺序应用规则，后一步可以改变前一步的位置：

1. 先对齐面板的两边或一边，再应用面板居中规则。
2. 应用与兄弟的边对齐规则。两边分别与兄弟或面板对齐时，子控件拉伸，尺寸受 `Constraints` 限制。如果两边重合或交错，子控件保留原尺寸并贴起始边。`AutoSize = True` 的子控件也保留自己的尺寸。
3. 应用 `LeftOf` 或 `RightOf`（垂直轴为 `Above` 或 `Below`），按 `Spacing` 平移子控件。两条规则同时存在时，`LeftOf` 或 `Above` 优先。
4. 最后应用与兄弟居中的规则。

没有规则的轴保留子控件原来的位置。参照的兄弟可以没有自己的规则；它当前的边界仍参与计算。

---

## 4. 属性表

### 自有 published 属性

| 属性 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `ControlCollection` | `TTyRelativePanelControlCollection` | 每个子控件一项 | 每个子控件的规则，见第 3 节。项随子控件增减：放上一个控件多一项，释放一个控件少一项；控件挪到别的容器，它那一项**留着**（不起作用），挪回来规则又生效。集合编辑器里不能手动加项、删项，可以调顺序（顺序只影响依赖环里谁让步，见第 6 节）。 |
| `Spacing` | `Integer` | 跟随主题（`8`） | `RightOf` / `LeftOf` / `Below` / `Above` 在兄弟之间留的间距（逻辑像素）。**对齐规则不加间距。** 没有赋值时跟随主题的 `--spacing`，一经写入即固定并写进 `.lfm`。 |

### 声明在父类、由 TTyRelativePanel 发布的成员

| 属性 | 类型 | 说明 |
|------|------|------|
| `Align` | `TAlign` | 父容器内停靠方式；常设 `alClient`。 |
| `Anchors` | `TAnchors` | 锚点布局。 |
| `StyleClass` | `string` | CSS 类名，对应 `.tycss` 中 `TyPanel.classname` 选择器。 |
| `Controller` | `TTyCustomStyleController` | 指定样式控制器（`nil` = 全局 `TyDefaultController`）。 |

---

## 5. 方法

| 方法 | 说明 |
|------|------|
| `procedure PerformLayout` | 按规则重新摆放所有子控件。面板改变大小、子控件增减或改变大小、规则变化时都会自动调用，一般不用手动调。 |
| `function GetControlIndex(AControl: TControl): Integer` / `procedure SetControlIndex(AControl: TControl; AIndex: Integer)` | 子控件那一项在 `ControlCollection` 里的位置。 |
| `procedure SetRules(AControl: TControl; ARules: TTyRelativeRules; AAnchor: TControl = nil)` | 4.0 以前的代码接口，照样能用：给 `AControl` **换上**一组规则，集合里的兄弟类规则都指向 `AAnchor`。对应关系：`trRightOf` → `RightOf`，`trLeftOf` → `LeftOf`，`trBelow` → `Below`，`trAbove` → `Above`，`traAlignLeftOf` / `RightOf` / `TopOf` / `BottomOf` → `AlignLeftWith` / `AlignRightWith` / `AlignTopWith` / `AlignBottomWith`，`traAlignParentLeft` 等 → `Align…WithPanel`，`traCenterHorizontal` / `traCenterVertical` → 两个面板居中，`traCenterInParent` → 两个都设。空规则集等于 `ClearRules`。 |
| `function GetRules(AControl: TControl): TTyRelativeRules` | 从那一项读回规则集。两个面板居中都设了读回 `traCenterInParent`；参照兄弟的居中（`AlignHorizontalCenterWith` 等）没有对应的旧规则，不出现在结果里。参照的兄弟被释放后，那条规则不再起作用，但仍然读得回来（和以前一样）。 |
| `function GetAnchor(AControl: TControl): TControl` | 参照的兄弟。参照了几个时，按 `RightOf`、`LeftOf`、`Below`、`Above`、四个对齐、两个居中的顺序取第一个。 |
| `procedure ClearRules(AControl: TControl)` | 清掉 `AControl` 的全部规则（此后它保持自身位置）。 |
| `function RuledChildCount: Integer` | 带规则的子控件数量。 |

---

## 6. 求解机制

1. **依赖顺序：** 被参照的兄弟总是先摆好，再摆参照它的子控件——和集合里的顺序无关。水平、垂直两条轴各排各的：标签在输入框左边、又和输入框垂直居中（输入框横向参照标签，标签纵向参照输入框）不算互相依赖。
2. **依赖环：** 同一条轴上 A 参照 B、B 又参照 A，排不出先后。这时环里排在集合**最前面**的那个子控件放弃它在这条轴上的兄弟规则（面板规则仍然有效），环就断开了，其余的照常跟着它摆。永不死循环。
3. **无效的参照：** 参照了不在本面板上的控件，或者参照自己，都当没有这条规则。
4. **跟着变：** 子控件改变大小（比如自动尺寸的标签换了文字），参照它的兄弟马上跟着挪；面板改变大小，贴边的、拉伸的子控件跟着变。

---

## 7. 纯函数（单元级，可 headless 测试）

```pascal
function TyRelativeLayout(const ANodes: TTyRelativeNodes; const APanel: TRect;
  ASpacing: Integer): TTyRelativeBoxes;
```

面板用的求解器。每个节点给出当前位置和大小（`Left/Top/Width/Height`）、十条兄弟规则各自参照的节点下标（`Siblings[rsRightOf]` 等，`-1` 为没有）、面板规则集合（`PanelAlign`）；返回每个节点的新矩形。规则见第 3.3 节。

`TyRelativeSolve`（4.0 以前的求解器，一个子控件一个兄弟、只算位置，没有参照的轴回到内容区原点）保留着，给直接调用它的代码用；面板本身不再用它。

---

## 8. 示例

### 8.1 在窗体文件里（设计器）

把三个控件放到面板上，在 `ControlCollection` 里给每一项设规则：

```
object Rel: TTyRelativePanel
  Align = alClient
  ControlCollection = <
    item
      Control = LblName
      AlignLeftWithPanel = True
      AlignTopWithPanel = True
    end
    item
      Control = EdtName
      RightOf = LblName
      AlignTopWith = LblName
    end
    item
      Control = BtnOK
      Below = EdtName
      AlignRightWithPanel = True
    end>
  object LblName: TTyLabel ... end
  object EdtName: TTyEdit ... end
  object BtnOK: TTyButton ... end
end
```

`EdtName` 放在标签右边并保持宽度；`BtnOK` 在它下面、靠右。需要拉伸输入框时，可以用 `AlignLeftWith` 对齐一个起始边，再用 `AlignRightWithPanel` 对齐面板右边。

### 8.2 在代码里

```pascal
var it: TTyRelativePanelControlItem;
begin
  it := Rel.ControlCollection.ItemOf(EdtName);
  it.RightOf := LblName;
  it.AlignTopWith := LblName;

  // 4.0 以前的写法照样可以：
  Rel.SetRules(BtnCancel, [traAlignParentRight, traAlignParentBottom]);
  Rel.SetRules(BtnOK, [trLeftOf, traAlignTopOf], BtnCancel);
end;
```

---

## 9. 注意事项

- **对象检查器里的兄弟列表**：`RightOf` 等属性列出窗体上的所有控件，选了不在本面板上的控件不起作用。
- **规则说了算**：有规则的那条轴，位置由面板定，手动挪动会被摆回去；要换位置就改规则。
- **从 VCL 窗体转换**：`ControlCollection` 使用同名规则。TyControls 以主题内容区为基准，并用 `Spacing` 控制兄弟之间的间距。循环依赖按第 6 节处理。
- **刻意借用 `TyPanel` 主题：** 改 `TyPanel` 样式会同时影响普通面板与相对布局面板，需要区分时用 `StyleClass` 加类选择器（如 `TyPanel.form { … }`）。

### 9.1 从 TyControls 3.x 升级

以下行为变化同样适用于 `SetRules`：

| 旧规则或操作 | 3.x | 4.0 |
|------|------|------|
| `traAlignParentLeft` + `traAlignParentRight` | 按原宽度贴右边 | 拉伸到内容区左右两边，受尺寸约束 |
| `trRightOf` 指向无规则的兄弟 | 不采用该兄弟的位置 | 按该兄弟的实际右边摆放 |
| `trBelow` + `traAlignParentBottom` | 按原高度放在兄弟下方 | 同样按原高度放在兄弟下方 |
| `trRightOf` + `traAlignParentRight` | 按原宽度放在兄弟右侧 | 同样按原宽度放在兄弟右侧 |
| `trLeftOf` + `traAlignLeftOf` 指向同一兄弟 | 按原宽度放在兄弟左侧 | 同样按原宽度放在兄弟左侧 |
| 单轴规则 | 无规则的轴回到内容区原点 | 无规则的轴保留原位置 |
| 规则与手动坐标冲突 | 重新调用布局时应用规则 | 每次自动重新布局都应用规则 |

子控件运行时加入面板时，面板清空其 `Anchors` 并按相对布局规则定位。重新保存窗体时，布局规则可以写入 `ControlCollection`。
