# TTyNavigationView

`TTyNavigationView` 是竖向的导航栏：一列带图标和文字的项，点哪一项就切到哪一页。它对应 Delphi 13.2 新增的 `TNavigationView`(`Vcl.NavView`)，位于组件面板的 **TyControls Containers** 页。要派生自己的控件，可继承 `TTyCustomNavigationView`。

## 项

`Items` 是可以在对象检查器里编辑的集合，每一项有:

| 属性 | 默认值 | 用途 |
|---|---|---|
| `Caption` | 空 | 文字 |
| `ImageName` / `ImageIndex` | 空 / -1 | 图标，从导航栏的 `Images` 里取。名字是持久的键，图像列表重排后照样对得上;`ImageIndex` 只在名字表达不了时(LCL 自带的图像列表没有名字)才写进窗体 |
| `Hint` | 空 | 鼠标停在这一项上时的提示(导航栏的 `ShowHint` 打开时才显示)。只显示图标的紧凑模式下，没写提示的项拿文字当提示 |
| `Enabled` | `True` | 关掉后灰显，不能选中 |
| `Visible` | `True` | 关掉后不显示，也不占位置 |
| `Tag` | 0 | 给点击处理用的稳定标识 |
| `Control` | 空 | 这一项对应的页面(任何控件)。选中这一项时显示它，其他项的页面隐藏 —— 不用写代码就能切页 |
| `Data` | — | 只在代码里用的指针，不写进窗体 |

## 选中

| 属性 / 事件 | 用途 |
|---|---|
| `ItemIndex` | 选中的项,-1 表示没有。隐藏的、禁用的、不存在的项不能选中，写进去不起作用 |
| `OnChanging(Sender; ANewIndex; var AllowChange)` | 选中要变之前。`AllowChange := False` 保持原样 |
| `OnChange` | 选中变更后的通知。删除、隐藏或禁用当前选中项会清除选中并触发一次通知。 |
| `ActiveItem` | 选中的那一项 |

选中跟着项走：拖动排序或在代码里挪动项的位置，选中的还是原来那一项;删掉它，选中变成 -1。

## 三种显示模式

| `Mode` | 样子 | 宽度 |
|---|---|---|
| `nvmNormal` | 图标加文字，一行一项 | `ExpandedWidth`(200) |
| `nvmCompact` | 只有图标。没有图标的项显示文字的第一个字 | `CompactWidth`(48) |
| `nvmNarrow` | 图标下面加一行短文字，像窄的导航条 | `NarrowWidth`(72) |

导航栏没有填满所在位置(`Align` 是 `alNone`、`alLeft` 或 `alRight`)、也没有放在可收起侧栏里时，切换模式会把宽度改成那个模式的宽度。宽度都是 96 PPI 下的逻辑像素。

`ShowMenuButton` 在项的上面放一个菜单(汉堡)按钮，点一下收起到 `CollapsedMode`(`nvmCompact` 或 `nvmNarrow`)，再点一下展开回 `nvmNormal`,然后触发 `OnMenuButtonClick`。

## 放进可收起侧栏

把导航栏放进 [TTySplitView](splitview.md)，并设置 `Align = alClient`，让导航栏随侧栏伸缩。`FollowPane` 默认开启，切换规则如下。

- 侧栏收成窄边(`CloseStyle = svcCompact`)时，导航栏变成 `CollapsedMode`;
- 侧栏打开、正在打开或正在收起时是 `nvmNormal`,文字随着侧栏变宽露出来、变窄被裁掉;
- 侧栏整个收起(`svcCollapse`)时模式不变，反正看不见;
- 菜单按钮开合的是侧栏，不再改导航栏自己的模式。

这条联系不依赖具体的类：侧栏实现 `ITyPaneHost`,导航栏实现 `ITyPaneFollower`。不想跟随时把 `FollowPane` 关掉。

## 尺寸和选中样式

| 属性 | 默认值 | 用途 |
|---|---|---|
| `ItemHeight` | 0 | 项高(逻辑像素),0 用主题的 `--navview-item-height`(36)。窄栏模式下至少能放下图标和一行字 |
| `ItemSpacing` | -1 | 项与项之间的距离,-1 用主题的 `--navview-item-spacing`(2) |
| `SelectionStyle` | `nvssDefault` | 选中项的样子:`nvssPill` 圆角底色加一小段竖条(Windows 11 的样子),`nvssBar` 方角底色加整高竖条,`nvssFill` 整块强调色,`nvssDefault` 用主题的 `--navview-selection-style` |

项四周留的边是 `TyNavigationView` 的 `padding`,图标和文字离项边缘的距离是 `TyNavigationViewItem` 的 `padding`,图标大小和图标与文字的间距是 `--navview-icon-size`、`--navview-icon-gap`。这些令牌都可以写在单个导航栏的 `StyleOverride` 里。

Delphi 的 `ItemOptions.ImageMargin` / `TextMargin` / `ItemsMargins` 和 `ItemSelectionOptions` 里的颜色、透明度，在这里都由主题决定(见下面的主题键);某一个导航栏想换颜色，写它的 `StyleOverride`。

## 滚动、拖动、键盘

- 项放不下时，上下两端各出现一个滚动按钮;滚轮一格滚一项(`MouseWheelScroll`,默认打开)。`TopIndex` 是最上面显示的那一项，也可以在代码里设。
- `ItemsDraggable` 打开后，可以按住一项上下拖到别的位置，松开鼠标或失去鼠标捕获时保留已发生的排序，并在顺序改变后触发一次 `OnReorder(Sender, AFromIndex, AToIndex)`。拖动仅在运行时生效。
- 键盘：上 / 左、下 / 右移动键盘所在的项(跳过禁用的)，Home / End 到两端，Enter 或空格选中它。导航栏默认是 Tab 停靠点。

## 自绘

| 事件 / 方法 | 用途 |
|---|---|
| `OnDrawItem(Sender, ACanvas, Index, ARect, AState)` | 整项由处理过程来画，形状和组合框的 `OnDrawItem` 一样。画布已经设好这一项的字体、文字色，底色在 `Brush.Color` 里 |
| `DefaultDrawItem(ACanvas, Index, ARect, AState)` | 在处理过程里先画出默认的项，再往上加东西(比如角标)。`AState` 里没有 `odBackgroundPainted` 时连底色和竖条一起画 |
| `OnDrawItemContent(Sender, ACanvas, Index, ARect, AState, var DefaultDraw)` | 只画内容：底色和竖条已经画好,`ARect` 是项去掉内边距的部分。`DefaultDraw` 保持 `True` 时，导航栏接着在上面画图标和文字 |

`AState` 用 `odSelected`(选中)、`odHotLight`(鼠标悬停)、`odFocused`(键盘所在的项)、`odDisabled`。

## 主题

| typeKey | 画什么 |
|---|---|
| `TyNavigationView` | 外框。内置主题不铺底色，放在侧栏里就是侧栏的颜色 |
| `TyNavigationViewItem` | 项。`:hover`、`:selected`(选中)、`:active`(按下)、`:focus`(键盘所在的项，画 `outline`)、`:disabled`;选中样式是类 `.pill` / `.bar` / `.fill`,窄栏模式再加 `.narrow` |
| `TyNavigationViewIndicator` | 选中项起始一侧的竖条，只读 `background` 和 `border-radius` |
| `TyNavigationViewButton` | 菜单按钮和滚动按钮 |

## 为什么不是 TTyListGroupPanel

[TTyListGroupPanel](listgrouppanel.md) 也能收成一条图标栏(`Collapsed`)，但它是分组的手风琴：组标题可以展开收起，项挂在组下面。导航栏是一列平铺的页，一次选中一项，用来切页;它有三种显示模式、顶部的菜单按钮、带竖条的选中样式、滚动按钮、拖动排序，还能跟着侧栏走。没有图标的项在紧凑模式下显示文字第一个字，这一点沿用了分组面板收起时的做法。

## 用法

```pascal
uses tyControls.NavigationView;

procedure TForm1.FormCreate(Sender: TObject);
begin
  with NavigationView1.Items.Add do
  begin
    Caption := '首页';
    ImageName := 'house';
    Control := HomePage;        // 选中时显示 HomePage
  end;
  with NavigationView1.Items.Add do
  begin
    Caption := '设置';
    ImageName := 'settings';
    Control := SettingsPage;
  end;
  NavigationView1.ItemIndex := 0;
end;
```
