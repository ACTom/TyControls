# TTySplitView

`TTySplitView` 是一块可以收起的侧栏，对应 VCL 的 `TSplitView`(`Vcl.WinXCtrls`)，位于组件面板的 **TyControls Containers** 页。它是容器：拖进去的控件(通常是一个 [TTyNavigationView](navigationview.md))跟着它开合。要派生自己的控件，可继承 `TTyCustomSplitView`。

## 开和关

| 属性 / 方法 | 默认值 | 用途 |
|---|---|---|
| `Opened` | `True` | 是否打开。写它等于调 `Open` / `Close`;动画进行中读到的是 `False`(只有完全打开才算打开，和 VCL 一样) |
| `Open` / `Close` / `Toggle` | — | 打开、收起、切换。动画进行中调反方向的，会从当前位置掉头 |
| `State` | `svsOpened` | 只读:`svsOpened`、`svsOpening`、`svsClosed`、`svsClosing` |
| `OpenedWidth` | 200 | 打开时的宽度。打开状态下改 `Width`(比如在设计器里拖边)就是改它 |
| `CloseStyle` | `svcCollapse` | 收起后的样子:`svcCollapse` 完全隐藏,`svcCompact` 留一条 `CompactWidth` 宽的窄边 |
| `CompactWidth` | 50 | 窄边的宽度 |
| `Placement` | `svpLeft` | 靠左还是靠右 |

宽度都是 96 PPI 下的逻辑像素，跟着窗体的 DPI 缩放。`Align` 和 `Anchors` 不发布:`Placement` 和 `DisplayMode` 决定它们，和 VCL 的 `TSplitView` 一样。

## 停靠与覆盖

`DisplayMode` 决定打开的侧栏怎么对待旁边的内容:

- `svmDocked`(默认):侧栏靠边停靠(`alLeft` / `alRight`)，打开时把内容挤窄;
- `svmOverlay`:侧栏浮在内容上面。它只从内容那里占走收起时的宽度 —— 一个看不见的占位控件(`OverlaySlot`)停靠在侧栏原来的位置，宽度等于收起后的宽度，侧栏打开时盖在占位和一部分内容上面，内容不动。

两种显示方式和两种收起样式组合起来，就是 UWP 的四种：停靠、覆盖、停靠 + 窄边(CompactInline)、覆盖 + 窄边(CompactOverlay)。

覆盖模式下侧栏打开时，按 Esc 就会收起 —— 前提是键盘焦点在侧栏或侧栏里的控件上;焦点在别处时 Esc 交给别的控件(对话框的取消、下拉框)。`OnClosing` 拒绝收起时,Esc 照常传给控件。

## 动画

| 属性 | 默认值 | 用途 |
|---|---|---|
| `UseAnimation` | `True` | 开合时宽度渐变 |
| `AnimationDuration` | -1 | 从收起到打开走完一次的毫秒数。-1 用主题的 `--splitview-animation-duration`(默认 200),0 表示不要动画 |

半路掉头时，时间按剩下的距离折算。设计期和读窗体时不播动画，直接到位。

VCL 的 `AnimationDelay` / `AnimationStep`(每隔多少毫秒挪多少像素)在这里换成了一个总时长，曲线是先快后慢的缓动。迁移时按 `OpenedWidth / AnimationStep * AnimationDelay` 估算一个毫秒数填进 `AnimationDuration` 就行。

## 事件

| 事件 | 时机 |
|---|---|
| `OnOpening(Sender; var AllowChange)` | 开始打开之前。`AllowChange := False` 就不打开 |
| `OnOpened` | 完全打开之后 |
| `OnClosing(Sender; var AllowChange)` | 开始收起之前，可以拒绝 |
| `OnClosed` | 完全收起之后 |

VCL 的 `OnOpening` / `OnClosing` 是普通通知，只在有动画时触发;这里每次真正要开、要关都会触发，而且可以拒绝。迁移时给处理过程加上 `var AllowChange: Boolean` 参数。

## 主题

`TySplitView` 是侧栏的底面:`background`、`color`、字体。边框只是靠内容一侧的一条线(`border-color` 是线色,`border-width` 是粗细)，另外三边不画。覆盖模式下侧栏解析为 `TySplitView.overlay`,内置主题给它一个阴影;阴影画在侧栏外侧一条窄带上。子窗口透不出下面的东西，所以这条窄带铺的是它下面那个内容控件的底色(主题里的纯色背景，或者它的 `Color`)，内容控件上的文字和子控件不会出现在窄带里;窄带只有十来个像素宽，内容区一般留有边距，看不出来。颜色令牌是 `--splitview-bg`、`--splitview-edge-color`、`--splitview-shadow-color`。

## 和导航栏、工具窗口的关系

- 放进侧栏的 [TTyNavigationView](navigationview.md) 会自己跟着侧栏走：侧栏收成窄边时它只显示图标，打开时显示图标加文字;它的汉堡按钮开合的是侧栏。这条联系走 `ITyPaneHost` / `ITyPaneFollower` 两个接口，别的容器也可以实现。
- [TTyToolWindowBar](toolwindows.md) 是 IDE 式的工作台：一条图标栏，多个工具窗口并排、可以拖到另一侧、布局可以保存。`TTySplitView` 只是一块能开合的侧栏，不管里面放什么。

## 用法

```pascal
uses tyControls.SplitView, tyControls.NavigationView;

procedure TForm1.FormCreate(Sender: TObject);
begin
  SplitView1.DisplayMode := svmOverlay;
  SplitView1.CloseStyle := svcCompact;
  SplitView1.CompactWidth := 48;
  SplitView1.Close;              // 启动时只留一条图标栏
end;

procedure TForm1.SplitView1Closing(Sender: TObject; var AllowChange: Boolean);
begin
  AllowChange := not Editing;   // 编辑没保存时不收起
end;
```
