# TTyFileNameEdit

`TTyFileNameEdit` 是选择文件的输入框，对应 Lazarus 的 `TFileNameEdit`，位于组件面板的 **TyControls Edits** 页。点输入框里的按钮弹出文件对话框，选中的文件写回输入框。

它是一个 [TTyEditButton](editbutton.md)：按钮的外观、`ButtonCaption`、`Images` / `ImageName`、`Layout`、`Flat`、`DirectInput` 等属性都照样能用。没有设置图标和文字时，按钮上画一个文件图标，颜色跟着主题和按钮状态走。弹出的对话框是 TyControls 自己的 [TTyOpenDialog / TTySaveDialog](dialogs.md) 及图片版，和程序其他部分的外观一致。

## 属性

| 属性 | 默认值 | 用途 |
|---|---|---|
| `FileName` | 空 | 当前文件名，也就是输入框里的文字。用户在框里输入的内容就是文件名 |
| `HideDirectories` | `False` | 为 `True` 时输入框只显示文件名，`FileName` 仍保留完整路径。这时在框里只输入一个名字，文件仍在原来的文件夹里 |
| `DialogKind` | `dkOpen` | 对话框种类：`dkOpen` 打开、`dkSave` 保存、`dkPictureOpen` 打开图片、`dkPictureSave` 保存图片 |
| `DialogTitle` | 空 | 对话框标题，空时用对话框自己的默认标题 |
| `DialogOptions` | `[ofEnableSizing, ofViewDetail]` | 传给对话框的 `Options`，例如加上 `ofAllowMultiSelect` 可以多选，加上 `ofForceShowHidden` 显示隐藏文件 |
| `InitialDir` | 空 | 对话框打开时所在的文件夹。`FileName` 所在的文件夹存在时，对话框直接打开那个文件夹 |
| `Filter` / `FilterIndex` | 空 / 0 | 文件类型过滤，格式和 LCL 一样（`'文本|*.txt|全部|*.*'`）。用户在对话框里换了过滤器，`FilterIndex` 会跟着更新 |
| `DefaultExt` | 空 | 保存时用户没写扩展名就补上这个 |
| `DialogFiles` | | 只读，公开属性。多选时选中的全部文件，一行一个；保存对话框之后为空 |

## 事件

| 事件 | 说明 |
|---|---|
| `OnAcceptFileName` | 用户在对话框里选定文件后、写回输入框之前触发。可以在里面改 `Value`；把 `Value` 设为空字符串就不写回 |
| `OnFolderChange` | 对话框切换到另一个文件夹时触发，包括刚打开时显示的第一个文件夹 |
| `OnButtonClick` | 点按钮时先触发它，然后才弹对话框 |

和 LCL 一样，按钮的点击依次执行 `OnButtonClick`、弹出对话框、写回结果；`FocusOnButtonClick` 为 `True` 时最后把焦点移到输入框。

## 派生

需要换一种对话框，或者换一种弹出方式，可以继承 `TTyCustomFileNameEdit` 并重写这些虚方法：

| 方法 | 说明 |
|---|---|
| `CreateDialog(AKind)` | 按 `DialogKind` 创建对话框并设置好属性，返回 `TTyCustomFileDialog` |
| `ExecuteDialog(ADialog)` | 显示对话框，返回用户是否确定。默认调用 `ADialog.Execute` |
| `SaveDialogResult(AKind, ADialog)` | 取回结果：经过 `OnAcceptFileName`，写 `FileName`、`DialogFiles`、`FilterIndex` |
| `RunDialog` | 公开方法，按上面三步走一遍，点按钮时调用的就是它 |

## 用法

```pascal
uses tyControls.FileNameEdit;

procedure TForm1.FormCreate(Sender: TObject);
begin
  FileNameEdit1.DialogKind := dkOpen;
  FileNameEdit1.Filter := '文本文件|*.txt|全部文件|*.*';
  FileNameEdit1.DialogOptions := FileNameEdit1.DialogOptions + [ofFileMustExist];
end;

procedure TForm1.FileNameEdit1AcceptFileName(Sender: TObject; var Value: string);
begin
  if ExtractFileExt(Value) = '' then
    Value := Value + '.txt';
end;
```

[inputs 示例](../../examples/classic/inputs/) 里有一个 `TTyFileNameEdit`。

## 从 LCL 的 TFileNameEdit 迁移

把类名 `TFileNameEdit` 改成 `TTyFileNameEdit`，`uses` 里加上 `tyControls.FileNameEdit`。属性名、默认值和含义都和 LCL 一样。

`DialogKind` 的类型是 `TTyDialogKind`，取值和 LCL 的 `TDialogKind` 同名同序（`dkOpen`、`dkSave`、`dkPictureOpen`、`dkPictureSave`），所以窗体文件里的 `DialogKind = dkSave` 照常读入，代码里写 `dkSave` 也不用改。`OnAcceptFileName` 的类型是 `TTyAcceptFileNameEvent`，参数和 LCL 的 `TAcceptFileNameEvent` 一样（`Sender: TObject; var Value: String`），原来的事件处理方法直接能用。这两个类型是 TyControls 自己声明的，没有用 LCL 的 `EditBtn` 单元：那个单元会把 LCL 的日历、计算器和时间弹出窗体一起编进程序。

如果某个单元的 `uses` 里同时还有 `EditBtn`，`dkSave` 这些名字两边都有，编译器按 `uses` 里靠后的那个算，可能报类型不匹配。这时写全名 `tyControls.FileNameEdit.dkSave`，或者把不再需要的 `EditBtn` 从 `uses` 里去掉。

和 LCL 不同的地方：

- **对话框**：弹出的是 TyControls 的主题化对话框，不是系统对话框。`dkPictureSave` 用的是 `TTySavePictureDialog`（LCL 用的是普通保存对话框）。
- **OnAcceptFileName**：LCL 只在打开文件时触发，这里保存时也触发。
- **OnFolderChange**：LCL 发布了这个事件但不会触发，这里对话框换文件夹时会触发。
- **HideDirectories**：LCL 要等下次设置 `FileName` 才生效，这里改了立刻生效，所以窗体文件里属性的先后顺序不影响结果。
- **按钮**：`Glyph`、`NumGlyphs`、`ImageWidth` 没有保留，改用 `Images` 和 `ImageName`。`Button.Enabled`、`Button.Visible` 等用法见 [TTyEditButton](editbutton.md) 的迁移说明。
- **窗体文件**：`NumGlyphs`（每个 LCL 窗体里都有）、`Glyph.Data` 和 `ImageWidth` 读入时直接跳过。`Color`、`ParentColor`、`ParentFont`、`BorderStyle`、`BidiMode`、`ParentBidiMode` 没有对应属性，外观由主题决定；LCL 只在改过它们时才写进窗体，有的话迁移前从 .lfm 里删掉。
