# TTyFlowPanel

`TTyFlowPanel` 对应 Lazarus 和 Delphi 的 `TFlowPanel`，位于组件面板的 **TyControls Containers** 页（4.0 起，#470）。放在上面的控件一个接一个排开，一行放不下就换到下一行，像文字一样流动：一排标签、一组按钮、一串可多可少的筛选条件，都不用手算坐标，面板变窄时自动折行。要派生自己的控件，可继承 `TTyCustomFlowPanel`。

属性名和 LCL 的 `TFlowPanel` 一样：`FlowStyle`、`AutoWrap`、`FlowLayout`、`ControlList`，`FlowStyle` 和 `WrapAfter` 直接用 LCL 的 `ExtCtrls.TFlowStyle`、`ExtCtrls.TWrapAfter`，所以 `TFlowPanel` 存下的窗体文件可以原样读进来。

## 排列

| 属性 | 默认值 | 用途 |
|---|---|---|
| `FlowStyle` | `fsLeftRightTopBottom` | 先写控件排开的方向，再写行接着排的方向：`fsLeftRightTopBottom` 是从左往右排、行从上往下接；`fsRightLeftTopBottom` 从右往左；`fsLeftRightBottomTop` 第一行在最下面；`fsTopBottomLeftRight` 竖着从上往下排、满了换到右边一列……八种组合都有 |
| `AutoWrap` | `True` | 下一个控件放不下时换行。关掉以后所有控件排在一行里（可以超出面板），只在 `WrapAfter = waForce` 的控件后面换行 |
| `FlowLayout` | `tlTop` | 一行里控件高矮不一时，矮的放在这一行的上沿（`tlTop`）、中间（`tlCenter`）还是下沿（`tlBottom`）。竖着排时对应左、中、右 |
| `Spacing` | `-1` | 相邻控件之间、行与行之间的间距，逻辑像素。读写的是本面板 `StyleOverride` 里的令牌 `--flowpanel-spacing`，自己不存值；`-1` 表示没有设，用主题的值（内置主题是 `0`，和 LCL、VCL 一样） |

恰好排到边上的控件不换行。比一整行还宽的控件单独占一行，超出面板的部分被裁掉。

控件自己的 `BorderSpacing` 照样起作用：`BorderSpacing.Around := 4` 就在它四周各留 4 像素，和 LCL 的 `TFlowPanel` 一样。整个面板统一留间距用 `Spacing` 更方便。

控件排在面板的内边距以内，不会压到边框和圆角上。内边距来自主题（`TyFlowPanel` 挂在 `TyPanel` 下面，内置主题是 `--pad-container`，8 像素），单独去掉写 `StyleOverride := 'padding: 0px;'`。

不可见的控件不占位置（设计器里照样显示）。放到面板上的控件，`Align` 会被设成 `alNone`、`Anchors` 清空，和 LCL 的 `TFlowPanel` 一样——位置由面板决定。

## 顺序与换行：ControlList

`ControlList` 是排列顺序：每个子控件一项，`Control` 是那个控件，`WrapAfter` 决定它后面能不能换行。

| `WrapAfter` | 含义 |
|---|---|
| `waAuto`（默认） | 下一个放不下时换行 |
| `waForce` | 它后面总是换行，`AutoWrap` 关掉也一样 |
| `waAvoid` | 尽量不在它后面换行：它和后面的控件连在一起，放不下就一起换到下一行；连在一起的一串比一整行还长时，才在它后面断开 |
| `waForbid` | 它后面绝不换行，宁可超出面板 |

放到面板上的控件加在 `ControlList` 末尾；释放或移出面板的控件从列表里去掉。改顺序有三种办法：

- 在对象检查器里打开 `ControlList` 的集合编辑器，上下移动；
- 在设计器里把控件拖到别的控件前面或后面——放下时离它最近的控件决定它排在前面还是后面；
- 代码里用 `SetControlIndex(控件, 位置)`，`GetControlIndex(控件)` 读回位置。

集合编辑器里不能手动加项、删项，列表跟着子控件走。

从 VCL 窗体转过来的 `TFlowPanel` 没有 `ControlList`（VCL 按子控件的先后排），读进来后按子控件的先后建列表，排列结果一样。

## 自动尺寸

`AutoSize := True` 时面板按内容改变大小，和 LCL 的 `TFlowPanel` 一样：横着排时，宽度只要能放下最宽的那个控件（`AutoWrap` 关掉时是整行的长度），高度是按现在的宽度排下来所有行的高度。一般把面板 `Align` 设成 `alTop`，宽度跟着窗体，高度随内容长短。

## 主题

| 项目 | 值 |
|---|---|
| typeKey | `TyFlowPanel`，在代码里挂到 `TyPanel` 下面：没有写 `TyFlowPanel` 规则的主题里，它和面板长得一样；写了就用自己的 |
| 令牌 | `--flowpanel-spacing`：相邻控件和行之间的间距，内置主题是 `0px`。可以写在主题、控制器的 `StyleOverride` 里管所有流式面板，或写在某个面板的 `StyleOverride` 里只管它（也就是 `Spacing` 属性） |

## 用法

```pascal
uses ExtCtrls, tyControls.FlowPanel, tyControls.Button;

var
  Flow: TTyFlowPanel;
  i: Integer;
  b: TTyButton;
begin
  Flow := TTyFlowPanel.Create(Self);
  Flow.Parent := Self;
  Flow.Align := alTop;
  Flow.AutoSize := True;
  Flow.Spacing := 6;
  for i := 1 to 8 do
  begin
    b := TTyButton.Create(Self);
    b.Caption := '标签 ' + IntToStr(i);
    b.Parent := Flow;
  end;
  Flow.ControlList[3].WrapAfter := waForce;   // 第 4 个按钮后面换行
end;
```

在窗体文件里：

```
object Flow: TTyFlowPanel
  Align = alTop
  AutoSize = True
  ControlList = <
    item
      Control = BtnA
    end
    item
      Control = BtnB
      WrapAfter = waForce
    end
    item
      Control = BtnC
    end>
  FlowStyle = fsLeftRightTopBottom
  StyleOverride = '--flowpanel-spacing: 6px;'
  object BtnA: TTyButton ... end
  object BtnB: TTyButton ... end
  object BtnC: TTyButton ... end
end
```

## 纯函数

`TyFlowLayout(AItems, AClient, AStyle, AAutoWrap, ALayout, ASpacing, out AExtent)`：给出每个控件的外框大小（含 `BorderSpacing`）和 `WrapAfter`，返回每个控件外框的左上角；`AExtent` 是所有行占的大小。面板就是用它排的，可以脱离窗口单独测试。
