# TTyStackPanel

`TTyStackPanel` 对应 Delphi 的 `TStackPanel`（`Vcl.WinXPanels`），位于组件面板的 **TyControls Containers** 页（4.0 起，#471）。放在上面的控件从上往下（或从左往右）一个挨一个排列；在另一个方向上，每个控件可以单独选靠左、居中、靠右，或者拉满。适合做设置页的一列选项、对话框里的一排按钮、侧边栏。要派生自己的控件，可继承 `TTyCustomStackPanel`。

LCL 没有这个控件，属性名和枚举值都照 VCL：`Orientation`、`HorizontalPositioning`、`VerticalPositioning`、`Spacing`、`ControlCollection`，从 VCL 窗体转过来的设置原样读进来。

> **为什么是单独的控件**：`TTyPanel` 自带的 LCL `ChildSizing` 能把子控件排成一列，但没法给每个子控件单独设对齐方式。逐个子控件的设置要存进窗体文件，就得有一个集合；加在 `TTyPanel` 上，每个面板的窗体文件里都会多出这一项。

## 排列

| 属性 | 默认值 | 用途 |
|---|---|---|
| `Orientation` | `spoVertical` | `spoVertical` 从上往下排，`spoHorizontal` 从左往右排 |
| `HorizontalPositioning` | `sphpLeft` | 竖着排时，控件在横向上的位置：`sphpLeft` 靠左、`sphpCenter` 居中、`sphpRight` 靠右、`sphpFill` 拉满整个宽度。对所有没有单独设置的控件生效 |
| `VerticalPositioning` | `spvpCenter` | 横着排时，控件在纵向上的位置：`spvpTop`、`spvpCenter`、`spvpBottom`、`spvpFill` |
| `Spacing` | `-1` | 相邻控件之间的间距，逻辑像素。读写的是本面板 `StyleOverride` 里的令牌 `--stackpanel-spacing`，自己不存值；`-1` 表示没有设，用主题的值（内置主题是 `2`，和 VCL 的默认值一样） |
| `ControlCollection` | 每个子控件一项 | 排列顺序和每个控件自己的位置设置，见下节 |

`HorizontalPositioning` 只在竖着排时有用，`VerticalPositioning` 只在横着排时有用。默认尺寸 185 × 200，和 VCL 一样。

`AutoSize = True` 的控件自己定大小，不会被拉满：设成拉满的话它放在开头（靠左或靠上），保持自己的大小。否则面板拉宽它、它又缩回自己的大小，两边会没完没了地来回改。

控件排在面板的内边距以内，不会压到边框和圆角上。内边距来自主题（`TyStackPanel` 挂在 `TyPanel` 下面，内置主题是 `--pad-container`，8 像素），单独去掉写 `StyleOverride := 'padding: 0px;'`。控件自己的 `BorderSpacing` 也算在它占的地方里。不可见的控件不占位置（设计器里照样显示）。

## 每个控件单独设置：ControlCollection

`ControlCollection` 每个子控件一项（`TTyStackPanelControlItem`）：

| 属性 | 默认值 | 用途 |
|---|---|---|
| `Control` | | 这一项对应的控件 |
| `HorizontalPositioning` | `sphpDefault` | 这个控件在竖排时的横向位置；`sphpDefault` 用面板的 `HorizontalPositioning` |
| `VerticalPositioning` | `spvpDefault` | 这个控件在横排时的纵向位置；`spvpDefault` 用面板的 `VerticalPositioning` |

代码里也可以用面板的 `ControlHorizontalPositioning[控件]` 和 `ControlVerticalPositioning[控件]` 读写（和 VCL 同名）。

放到面板上的控件加在末尾，它的 `Anchors` 清空（位置由面板决定）。放上去时如果它设了 `Align`，按 VCL 的规则换算成位置设置，然后 `Align` 改成 `alNone`：`alTop`、`alBottom` 横向拉满，`alLeft`、`alRight` 纵向拉满（并靠左、靠右），`alClient` 两个方向都拉满。

改顺序：在 `ControlCollection` 的集合编辑器里上下移动；在设计器里把控件拖到别的控件上面或下面；或者在代码里用 `SetControlIndex(控件, 位置)`。集合编辑器里不能手动加项、删项，列表跟着子控件走。

## 自动尺寸

`AutoSize := True` 时，竖排的面板高度是所有控件的高度加间距，宽度是最宽的那个控件（拉满的控件不算，它们本来就跟着面板）；横排的反过来。

## 主题

| 项目 | 值 |
|---|---|
| typeKey | `TyStackPanel`，在代码里挂到 `TyPanel` 下面：没有写 `TyStackPanel` 规则的主题里，它和面板长得一样；写了就用自己的 |
| 令牌 | `--stackpanel-spacing`：相邻控件之间的间距，内置主题是 `2px`。可以写在主题、控制器的 `StyleOverride` 里管所有堆叠面板，或写在某个面板的 `StyleOverride` 里只管它（也就是 `Spacing` 属性） |

## 用法

```pascal
uses tyControls.StackPanel, tyControls.CheckBox, tyControls.Button;

var
  Stack: TTyStackPanel;
  Ok: TTyButton;
begin
  Stack := TTyStackPanel.Create(Self);
  Stack.Parent := Self;
  Stack.Align := alLeft;
  Stack.HorizontalPositioning := sphpFill;     // 所有选项拉满宽度
  Stack.Spacing := 8;
  // ……放几个 TTyCheckBox ……
  Ok := TTyButton.Create(Self);
  Ok.Caption := '确定';
  Ok.Parent := Stack;
  Stack.ControlHorizontalPositioning[Ok] := sphpRight;   // 只有按钮靠右
end;
```

在窗体文件里：

```
object Stack: TTyStackPanel
  ControlCollection = <
    item
      Control = ChkA
    end
    item
      Control = BtnOK
      HorizontalPositioning = sphpRight
    end>
  HorizontalPositioning = sphpFill
  object ChkA: TTyCheckBox ... end
  object BtnOK: TTyButton ... end
end
```

## 纯函数

`TyStackLayout(AItems, AClient, AOrientation, ASpacing, out AExtent)`：给出每个控件的外框大小和位置设置，返回每个控件的外框；`AExtent` 是排下来占的大小（拉满的控件不算宽度）。面板就是用它排的，可以脱离窗口单独测试。
