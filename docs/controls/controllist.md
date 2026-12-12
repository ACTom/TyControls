# TTyControlList 和 TTyControlListButton

单元 `tyControls.ControlList`。从 4.0 起可用，对应 Delphi 的 `TControlList` 和 `TControlListButton`。

列表复用一份条目模板。窗体只保存模板中的控件，数据由应用持有。滚动时只绘制可见条目，不必为每条记录创建控件。

## 设计一个条目

在列表左上角的模板区放一个 `TTyLabel` 和一个 `TTyControlListButton`。可以放入 `TGraphicControl` 的后代，如图片、标签、形状和进度条。有独立窗口的编辑框和普通按钮无法在多个条目之间共享。代码创建的控件用 `List.AddControlToItem(Label1, True)` 放入模板。运行时模板的父控件可通过 `List.ItemControls` 取得。

把 `ItemCount` 设成记录数。给 `OnBeforeDrawItem` 绑定以下方法，按下标读取数据。所有行共用同一个标签，每次绘制都要为它赋值，包括空值。

```pascal
procedure TMainForm.ListBeforeDrawItem(Sender: TObject; ACanvas: TCanvas;
  Index: Integer; ARect: TRect; AState: TOwnerDrawState);
begin
  Label1.Caption := Names[Index];
end;
```

`ARect` 使用条目内的设备像素坐标，左上角为 `(0, 0)`。`OnAfterDrawItem` 可在条目上叠加绘制。`OnBeforeDrawItems` 和 `OnAfterDrawItems` 包围整批条目的绘制。数据变化时调用 `UpdateItem(Index)` 让一行失效，或用 `Invalidate` 让全部缓存失效。默认开启 `RowCache`，命中缓存时不会再触发该行的绘制事件。

## 布局和选择

| 属性或方法 | 用法 |
|---|---|
| `ItemHeight`、`ItemWidth`、`ItemMargins` | 逻辑像素。默认高 70，宽 0 表示占满可用宽度。多列时指定正宽度 |
| `ColumnLayout` | `cltSingle` 单列，`cltMultiTopToBottom` 纵向滚动，`cltMultiLeftToRight` 横向滚动 |
| `ItemIndex`、`HotItemIndex` | 当前条目和指针下的条目，下标从 0 开始，空值为 −1 |
| `MultiSelect` | 开启后用 Ctrl 切换、Shift 连选，用 `Selected[Index]`、`SelectedCount`、`SelectAll` 和 `ClearSelection` 操作选择 |
| `ItemRect`、`ItemAtPos`、`ItemControlAtPos` | 在客户区设备像素坐标和条目、模板控件之间换算 |
| `MakeItemVisible(Index)` | 滚动到指定条目。也可以用滚轮、方向键、Home、End、Page Up 和 Page Down |

`OnChange` 通知当前下标变化。`OnItemClick`、`OnItemDblClick` 处理条目操作。`OnEnableItem` 逐行控制可用性，`MarkDisabledItem` 控制禁用行的淡化效果。`OnGetItemHint` 按条目提供提示。

## 条目内的按钮

在按钮的 `OnClick` 里读 `List.ItemIndex`。只有在同一行的同一控件上按下和松开才会触发点击。要按行隐藏或禁用某个控件，请使用 `OnShowControl` 和 `OnEnableControl`，传入的 `AIndex` 是对应行的下标。

`TTyControlListButton` 支持普通、工具和链接三种 `Style`。通过 `Images` 和 `ImageIndex` 或 `ImageName` 选择图像，用 `Layout` 和 `Spacing` 调整图文。

## TyCSS

`TyControlList`、`TyControlListItem` 和 `TyControlListButton` 分别继承 `TyListBox`、`TyListItem` 和 `TyButton` 的主题样式。行状态有 `:hover`、`:active`、`:focus` 和 `:disabled`。

`ItemColor` 对应 `--controllist-item-color`。`ItemSelectionOptions` 的悬停、选中、焦点属性对应 `--controllist-hot-*`、`--controllist-selected-*`、`--controllist-focused-*`，后缀为 `color`（底色）、`ink`（文字色）和 `alpha`（底色不透明度，0 到 255）。颜色取 `clDefault` 时沿用主题。默认 `UseFontColorForLabels=True`，选中的标签跟随条目文字色。单个列表可在 `StyleOverride` 中输入裸声明，如 `--controllist-selected-alpha: 180;`。
