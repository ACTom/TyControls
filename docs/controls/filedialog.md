# 文件对话框 —— TTyOpenDialog / TTySaveDialog / TTyOpenPictureDialog / TTySavePictureDialog

## 概述

主题化的自绘文件对话框。四个变体由**一个** `TTyFileDialogForm`(`TTyDialog` 子类)靠两个标志
(`SaveMode` / `PreviewMode`)拼出:把已建的 shell 控件 —— 目录树([TTyShellTreeView](shelltreeview.md))
+ 文件列表([TTyShellListView](shelllistview.md))+ 查找范围([TTyShellComboBox](shellcombobox.md))
+ 类型过滤([TTyFilterComboBox](filtercombobox.md))—— 加文件名框 + 确定/取消组装进对话框。图片变体右侧
多一个 [TTyImage](image.md) 预览窗格。**零新增主题 token**。

三层 API 对齐 LCL 的 `TOpenDialog`/`TSaveDialog`/`TOpenPictureDialog`/`TSavePictureDialog`。

## 用法

**全局函数(最省事)**:
```pascal
uses tyControls.Dialogs.FileDialog;

var fn: string;
begin
  fn := 'C:\Users\Tom\notes.txt';
  if TyOpenDialog(fn, '文本 (*.txt)|*.txt|所有文件 (*.*)|*.*') then
    OpenFile(fn);                         // fn = 选中的文件

  if TySaveDialog(fn, '文本 (*.txt)|*.txt', 'txt') then
    SaveFile(fn);                         // fn 已补默认扩展名、已过覆盖确认

  if TyOpenPictureDialog(fn) then         // 默认图片过滤器 + 右侧预览
    LoadImage(fn);
end;
```

**可流式组件(拖到窗体上)**:
```pascal
Dlg := TTyOpenDialog.Create(Self);
Dlg.Title := '选择文档';
Dlg.Filter := '文本 (*.txt)|*.txt|所有文件 (*.*)|*.*';
Dlg.InitialDir := 'C:\Users\Tom';
Dlg.Options := [fdoFileMustExist, fdoAllowMultiSelect];
if Dlg.Execute then
  for s in Dlg.Files do ...;             // 多选结果;单选时 Dlg.FileName
```

## 属性 / 方法(组件)

| 成员 | 说明 |
|---|---|
| `Execute: Boolean` | 弹模态;确定返回 True。 |
| `FileName: string` | 输入=预填名;输出=选中/解析后的结果。 |
| `Files: TStrings` | 只读;Open 多选的全部结果(单选时含一项)。 |
| `Filter` / `FilterIndex` | LCL 过滤串 / 生效段(1-based)。为空时回落到变体默认过滤器。`Filter` 是 `TTranslateString`,在对象检查器里设的说明文字会随程序一起翻译。 |
| `InitialDir: string` | 起始目录。 |
| `DefaultExt: string` | Save:文件名无扩展名时补它。 |
| `Options: TTyFileDialogOptions` | `fdoOverwritePrompt`(Save 覆盖确认)/ `fdoFileMustExist`(文件必须存在)/ `fdoPathMustExist`(所在文件夹必须存在)/ `fdoAllowMultiSelect`。两个「必须存在」Open 和 Save 都查,多选时每个选中的文件都查,与 LCL 一致。 |
| `Title: string` | 标题栏文字。 |
| `OnShow`/`OnClose`/`OnCanClose` | 转发给内部表单。 |

四个组件类:`TTyOpenDialog`(F/F)、`TTySaveDialog`(T/F)、`TTyOpenPictureDialog`(F/T)、
`TTySavePictureDialog`(T/T),只覆写 `SaveMode`/`PreviewMode`/默认过滤器。

## 关键设计

- **一个 form 两个标志 = 四变体**;`FBtnNewFolder` 仅 SaveMode 建,`FPreview` 仅 PreviewMode 建(标志 setter 懒建)。
- **常用文件夹一点就到(#245,3.0.5)**:桌面、文档、下载、图片、音乐、视频列在目录树的顶部(盘符上面)和
  查找范围下拉里(当前路径之后)。对话框只是打开了两个控件的 `ShowPlaces`;位置从哪来见
  [filesystem.md](filesystem.md) 的 `TyFsKnownFolders`。名字走库的翻译,所以中文界面显示「文档」。
  左栏仍然是树;换成「位置」面板、应用固定的文件夹和最近位置是 4.0 的事(#246)。
- **四方联动**(树↔列表↔查找范围)靠一个 `FSyncing` 防回环;查找范围字段是纯显示同步(写 `Directory` 不触发事件)。
  过滤下拉 `OnFilterChange` → `List.Mask`。选中文件 → 填文件名框(**只认选中,不认取消选中** ——
  列表的 `OnSelectItem` 现在也会报告刚被**离开**的那一行,拿它去填名字会写进一个用户已经不在的文件名,
  Save 模式下还会盖掉用户刚敲进去的名字);双击文件(Open)→ 直接接受。
- **OK 在 `CloseQuery` 里校验**(不是按钮 OnClick),校验通过才问 `OnCanClose`(和 Windows 原生对话框的顺序一样),所以 `OnCanClose` 答应了就一定会关:Save 走 `TyFsResolveSaveName` 解析 + `TyMessageDlg` 覆盖确认;
  Open 收集选中集;两种对话框都照 LCL 的 `CheckFile` 先查 `fdoPathMustExist`(文件夹)、再查 `fdoFileMustExist`(文件),
  Open 多选时文件名框里的名字和每个选中的文件都查;不通过就报错并返回 False,把对话框留住。
- **Open 手敲优先**:文件名框非空时以它为准(带路径原样、裸名对当前目录展开),空框才回落到列表选中项。
- **标签和视图下拉的宽度跟着文字走(#248,3.0.5)**:「文件名:」「文件类型:」各按自己标题的宽度排,
  视图下拉按最长的视图名排;原来写死的 64 px 和 120 px 只当下限,所以经典密度下位置不变。
  现代密度下它们之前被截:「File name:」「File type:」「文件类型:」少了结尾,视图下拉里的
  「Large icons」「详细信息」变成省略号。
- **文件列表的列头和类型名走库的翻译(#249,3.0.5)**:名称 / 大小 / 类型 / 修改日期,以及类型一列里的
  「文件夹」「TXT 文件」。之前是写死的英文,见 [shelllistview.md](shelllistview.md)。
- **后退 / 前进 / 向上是三个平的按钮,画同一种导航箭头(#264,3.0.5)**:箭头大小固定,
  由 `--glyph-arrow-size` 定(默认 12,现代密度 14),墨色和下拉 V 一样用 `--glyph-chevron-alpha` 减淡,
  `--glyph-arrow-left` / `-right` / `-up` 可以换成图标字体里的字形(见
  [tycss-reference.md](../tycss-reference.md) 的「导航箭头」)。按钮是 `ghost` 变体:平时没有边框,
  鼠标移上去才出现底色和边框;长什么样由皮肤的 `TySpeedButton.ghost` 规则定(经典皮肤里仍是凸起的按钮)。
  三个按钮一样宽,和旁边的文件夹框一样高。
  之前画的是铺满按钮的箭头——30 px 的按钮里 17 px 长,现代密度 45 px 的按钮里 24 px 长,线宽 2 px、
  用完整的文字色——每个按钮各有一个边框;现代密度下它们比文件夹框高 7 px,压到下面的目录树上;
  刚打开时三个都是 32 px 宽,导航一次后后退和前进变成 30、向上还是 32。
- **打开时焦点在文件名框**(打开和保存都是),可以直接输入文件名。Tab 按排布的顺序走:查找范围、视图、
  目录树、文件列表、文件名、文件类型,最后才是按钮(#243,3.0.5;之前焦点在「打开」按钮上,文件类型排在文件名前面)。
- **Save 存名解析**(`TyFileDialogResolveName` → `TyFsResolveSaveName`):裸名对当前目录展开,无扩展名补 `DefaultExt`,已有扩展名不动。
- **图片预览**:选中图片时 `TTyImage.Picture.LoadFromFile`(`try/except`,读不了清空),`Proportional+Center` 缩放适配;
  跨平台(PNG/JPG/BMP/GIF)。

## 通用预览对话框

`TTyOpenPreviewDialog` / `TTySavePreviewDialog` —— 右侧预览框默认支持**图片 + 文本**,并可经
`OnPreview` 事件自定义:

```pascal
Dlg := TTyOpenPreviewDialog.Create(Self);
Dlg.OnPreview := @MyPreview;
Dlg.Execute;

procedure TForm1.MyPreview(Sender: TObject; const AFileName: string;
  APreview: TTyPreviewBox; var AHandled: Boolean);
begin
  if ExtractFileExt(AFileName) = '.myfmt' then
  begin
    APreview.ShowImage(DecodeMyFormat(AFileName));   // 交出位图
    AHandled := True;                                // 跳过内建分派
  end;
  // 不 handled → 内建:图片→文本→"无法预览"
end;
```

预览框是可复用的 [TTyPreviewBox](previewbox.md);**图片变体也用同一个 box**(`AllowText=False`,图片-only),
全库一套预览机制。自定义 = 交出 bitmap/text(`APreview.ShowImage`/`ShowText`/`ShowMessage`),低层
`APreview.OnPaintPreview` 兜底。

六个组件:普通 `TTyOpenDialog`/`TTySaveDialog`、图片 `TTyOpenPictureDialog`/`TTySavePictureDialog`
(对齐 LCL)、通用预览 `TTyOpenPreviewDialog`/`TTySavePreviewDialog`(加值)。

## 待办 / 后续

- 真机眼验(六变体组装/联动/Save 覆盖流/图片+文本预览/自定义 `OnPreview`)。
- i18n 已完成:全部面向用户的文案(标题/按钮/"查找范围:"/过滤器名/"无法预览"等)走
  `tyControls.StrConsts` 的 `rsFd*` / `rsPv*` 资源串。
