# TTyDBCtrlGrid

`TTyDBCtrlGrid` 把同一套控件排版用于多条数据记录。它在 `tycontrols_db` 包的 “TyControls Data Controls” 工具栏中，适合显示联系人卡片、带预览图的条目，或者每条记录需要几个编辑器的表单。

1. 把 `TTyDBCtrlGrid` 放到窗体上，设置 `DataSource`。
2. 在设计器里把 `TTyDBEdit`、`TTyDBText` 等 TyControls 放进左上角的第一块面板。给数据感知控件设置 `DataField`。它们可以直接使用网格的 `DataSource`，也可以绑定独立数据源。
3. 用 `RowCount`、`ColCount` 和 `PanelWidth`、`PanelHeight` 设置可见布局。宽高以 96 PPI 为单位。默认是一列三行，每块 200 × 72。

代码创建子控件时，把 `Parent` 设为网格的 `Panel`，通常仍以窗体为 `Owner`。窗体文件只保存这套模板。活动面板随当前记录移动，模板控件可以获得焦点和编辑。其余面板使用同一布局离屏绘制，点击后切换当前记录。需要处理子控件的运行时事件时，将事件绑定在模板控件上。需要给每条记录绘制自定义内容时，使用 `OnPaintPanel`。

默认 `Orientation = cgoVertical`，每行从左到右填满后进入下一行，滚动条在右侧。`cgoHorizontal` 先填满一列，再进入下一列，滚动条在下方。点击、滚轮以及网格取得焦点后的方向键和 Page Up / Page Down 都可切换记录。Home 和 End 跳到首末记录。Insert、Delete 分别受 `AllowInsert`、`AllowDelete` 和数据集的可修改状态限制。双向数据集支持记录面板。

| 外观 | 调整方式 |
|---|---|
| 整个网格 | `TyDBCtrlGrid` |
| 每条记录的面板 | `TyDBCtrlGridPanel`，支持 `:selected`、`:focus` |
| 当前记录底色 | 主题中的 `--dbctrlgrid-selected-bg`，或本控件的 `SelectedColor` |
| 面板边框 | `PanelBorder = cgbSingle` 使用主题边框，`cgbNone` 隐藏边框 |

`SelectedColor` 写入本控件的 `StyleOverride`。设为 `clDefault` 可恢复主题。示例：

```css
TyDBCtrlGridPanel {
  border-color: var(--border);
}
TyDBCtrlGridPanel:selected {
  background: var(--dbctrlgrid-selected-bg);
}
```

`OnPaintPanel` 在背景和边框之后、子控件之前调用。通过参数 `ACanvas` 和 `ARect` 绘制即可。此时字段读取的是正在画的记录，回调中应只读取字段。数据集导航、写入和改变模板控件布局可安排在普通交互事件中。

另见[数据感知控件](dbcontrols.md)和[数据表格](dbgrid.md)。
