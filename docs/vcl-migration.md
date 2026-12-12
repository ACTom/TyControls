# 从 Delphi VCL 迁移到 TyControls 4.0

[English](vcl-migration.en.md) · [与 LCL 的有意差异](lcl-differences.md)

先挑一张能走通业务流程的窗体，把 Delphi 的 `.dfm` 和单元转换成 Lazarus 的 `.lfm` 和 Pascal 单元。保留事件处理器和数据模块，逐个核对控件类、枚举、事件签名和默认值。每换一组就重新打开表单，试一次键盘导航、数据提交和取消。

## 把 MDI 子窗口改为文档页签

把主窗体和文档窗体的 `FormStyle` 改为 `fsNormal`。在主窗体放一个 `TTyPageControl`，命名为 `Documents`，设 `Align = alClient`、`TabsClosable = True`，把 `OnTabClose` 接到下列方法。从项目的自动创建列表移除文档窗体。每次打开文档都创建一个独立实例。

下例用到 `Controls`、`tyControls.Form`、`tyControls.PageControl` 和 `tyControls.TabSheet`。`TDocumentForm` 是项目中继承 `TTyForm` 的文档窗体。在 `TMainForm` 声明下列方法。把保存、放弃和取消的判断放进文档的 `OnCloseQuery`，取消时置 `CanClose := False`。

```pascal
procedure TMainForm.OpenDocument(const ATitle: string);
var
  Page: TTyTabSheet;
  Doc: TDocumentForm;
begin
  Page := Documents.AddPage(ATitle);
  try
    Doc := TDocumentForm.Create(Page);
    Doc.Parent := Page;
    Doc.Align := alClient;
    Documents.ActivePage := Page;
    Doc.Show;
  except
    Page.Free;
    raise;
  end;
end;

function TMainForm.CanClosePage(Page: TTyCustomTabSheet): Boolean;
var
  I: Integer;
begin
  for I := 0 to Page.ControlCount - 1 do
    if Page.Controls[I] is TDocumentForm then
      Exit(TDocumentForm(Page.Controls[I]).CloseQuery);
  Result := True;
end;

procedure TMainForm.DocumentsTabClose(Sender: TObject; AIndex: Integer;
  var AllowClose: Boolean);
begin
  AllowClose := CanClosePage(Documents.Pages[AIndex]);
end;

procedure TMainForm.CloseCurrent;
var
  I: Integer;
begin
  I := Documents.ActivePageIndex;
  if I < 0 then Exit;
  if CanClosePage(Documents.Pages[I]) then Documents.RemovePage(I);
end;
```

- 页签既是文档的 `Owner`，也是它的 `Parent`。先设父级再显示，避免闪出独立窗口。页签释放时文档随之释放。清理代码放进析构函数或 `OnDestroy`，直接释放页签不会调用文档的 `OnClose`。
- 页签上的关闭按钮会先触发 `OnTabClose`，允许后控件自行删除该页。事件里只决定是否允许。菜单和快捷键调用 `CloseCurrent`，因为直接调用 `RemovePage` 会跳过这次询问。主窗体关闭前也应在自己的 `OnCloseQuery` 中逐页调用 `CanClosePage`，遇到取消就停止，所有文档同意后再释放整个窗口。
- 用 `Documents.ActivePage` 找到当前文档，用 `Documents.OnChange` 更新菜单和工具栏。在关闭非活动页时使用事件传来的索引。拖动换序后索引会变，持久标识应保存在文档里。页签模型一次显示一个文档，原生 MDI 的平铺、层叠和自动菜单合并需要重新设计。
- 只要复用一块界面时可用 [TTyFrame](controls/frame.md)。已有文档窗体的焦点、快捷键和窗口行为见 [TTyForm 的嵌入说明](controls/ttyform.md)。[页签示例](../examples/classic/tabcontrol/)演示动态增删页面。

## 迁移窗体时常见的差异

| 场景 | 做法 |
|---|---|
| 导航区单独切换主题 | 给 `TTySplitView` 指定 `Controller`，让子控件的属性留空。它们按视觉父级继承最近的主题。显式指定的控制器优先。 |
| Delphi 固定宽度标签或窄窗口卡片截字 | `TTyLabel.AutoSize` 默认为 `False`。让短标题自适应，长文本预留换行高度，用 `TTyFlowPanel` 换行并为溢出内容提供滚动区域。用最长译文和高 DPI 检查。 |
| 原面板没有边框，图片也没有底板 | 给 `TTyPanel` 或 `TTyImage` 的 `StyleOverride` 填入 `border-width: 0; background: transparent;`。若还要启用图片自身的透明色或掩码，可以直接设 `TTyImage.Transparent = True`。 |
| 复制表单后读取枚举值出错 | 在 `.lfm` 中将 `bsTopLine`、`dowSunday`、`vsReport` 分别写成 `tbsTopLine`、`wdSunday`、`lvsReport`。Pascal 代码可以用日历单元的 `dowSunday` 常量，窗体文件用枚举本名。 |
| 把第一行当列标题 | 在 `TTyStringGrid.Header.Columns` 中设置列标题，在 `Header.Options` 加入 `hoVisible`。只有列标题时设 `FixedRows = 0`，从数据行 0 开始填。`FixedRows` 冻结的数据行仍可选中。 |
| 列表和树 | `TTyListBox.Count` 是属性。树的 `Selected` 是节点句柄，条目模式可用 `Tree.NodeItem[Tree.Selected]` 取得条目，先判断是否选中。用 `ScrollIntoView` 定位已展开分支中的节点。 |
| 文本与文件 | `TTyMemo` 保留文本实际的末尾换行。需要固定行尾时，导出前显式处理。文件对话框的 `AutoRefresh` 默认关闭，打开后在对话框显示期间监听当前目录。 |
| 数据感知和打印 | 数据控件使用 `tycontrols_db`。打印、打印机设置和页面设置对话框使用可选的 `tycontrols_print` 和 `Printer4Lazarus`。确认设置后，由应用提交打印任务。 |

升级旧 TyControls 窗体还要检查几处代码。`TTyHeaderControl.Sections` 是集合，使用 `Sections.Add` 创建条目，再给属性赋值。`TTyLinkLabel` 和 `TTyDBImage` 现在是窗口控件，检查类型转换、焦点与 Tab 顺序。`TTyControlBar.BandGrippers` 默认开启，要保持原来的外观可显式关闭。

[容器示例](../examples/classic/containers/)展示布局和导航，[列表视图示例](../examples/classic/listview/)展示虚拟列表模板，[数据控件示例](../examples/classic/dbcontrols/)展示记录卡片，[Shell 示例](../examples/classic/shell/)展示文件监听。[打印示例](../examples/classic/printdialogs/)可在不发送打印任务的情况下查看三种设置窗口。
