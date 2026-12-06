# TTyDirectoryEdit

`TTyDirectoryEdit` 是选择文件夹的输入框，对应 Lazarus 的 `TDirectoryEdit`，位于组件面板的 **TyControls Edits** 页。点输入框里的按钮弹出选择文件夹的对话框，选中的文件夹写回输入框。

它是一个 [TTyEditButton](editbutton.md)：按钮的外观、`ButtonCaption`、`Images` / `ImageName`、`Layout`、`Flat`、`DirectInput` 等属性都照样能用。没有设置图标和文字时，按钮上画一个文件夹图标，颜色跟着主题和按钮状态走。弹出的是 TyControls 自己的 [TTySelectPathDialog](dialogs.md)。

## 属性

| 属性 | 默认值 | 用途 |
|---|---|---|
| `Directory` | 空 | 当前文件夹，也就是输入框里的文字 |
| `RootDir` | 空 | `Directory` 不是一个存在的文件夹时，对话框从这里开始。它只决定起点，不会把对话框限制在这个文件夹里 |
| `DialogTitle` | 空 | 对话框标题，空时显示「选择文件夹」 |
| `DialogOptions` | `[ofEnableSizing, ofViewDetail]` | 传给对话框的 `Options`，例如 `ofPathMustExist`、`ofCreatePrompt` |
| `ShowHidden` | `False` | 对话框里是否列出隐藏的文件夹。`DialogOptions` 里有 `ofForceShowHidden` 时也会列出 |

## 事件

| 事件 | 说明 |
|---|---|
| `OnAcceptDirectory` | 用户在对话框里选定文件夹、对话框关闭之后触发，在写回输入框之前。可以在里面改 `Value`；把 `Value` 设为空字符串就不写回 |
| `OnButtonClick` | 点按钮时先触发它，然后才弹对话框 |

## 派生

继承 `TTyCustomDirectoryEdit`，重写这些虚方法：

| 方法 | 说明 |
|---|---|
| `CreateDialog` | 创建并设置好对话框，返回 `TTySelectPathDialog` |
| `ExecuteDialog(ADialog)` | 显示对话框，返回用户是否确定。默认调用 `ADialog.Execute` |
| `GetDialogResult(ADialog)` | 从对话框取出选中的文件夹 |
| `RunDialog` | 公开方法，按上面几步走一遍，点按钮时调用的就是它 |

## 用法

```pascal
uses tyControls.DirectoryEdit;

procedure TForm1.FormCreate(Sender: TObject);
begin
  DirectoryEdit1.RootDir := GetUserDir;
  DirectoryEdit1.DialogTitle := '选择输出文件夹';
end;

procedure TForm1.DirectoryEdit1AcceptDirectory(Sender: TObject; var Value: string);
begin
  if not DirectoryIsWritable(Value) then
    Value := '';   // 不写回
end;
```

[inputs 示例](../../examples/classic/inputs/) 里有一个 `TTyDirectoryEdit`。

## 从 LCL 的 TDirectoryEdit 迁移

把类名 `TDirectoryEdit` 改成 `TTyDirectoryEdit`，`uses` 里加上 `tyControls.DirectoryEdit`。属性名、默认值和含义都和 LCL 一样。`OnAcceptDirectory` 的类型是 `TTyAcceptFileNameEvent`，参数和 LCL 的 `TAcceptFileNameEvent` 一样（`Sender: TObject; var Value: String`），原来的事件处理方法直接能用；它是 TyControls 自己声明的，不需要 LCL 的 `EditBtn` 单元。

和 LCL 不同的地方：

- **对话框**：弹出的是 TyControls 的主题化选择文件夹对话框，不是系统对话框。
- **ShowHidden**：LCL 发布了这个属性但不起作用，这里它决定对话框是否列出隐藏的文件夹。
- **按钮**：`Glyph`、`NumGlyphs`、`ImageWidth` 没有保留，改用 `Images` 和 `ImageName`。`Button.Enabled`、`Button.Visible` 等用法见 [TTyEditButton](editbutton.md) 的迁移说明。
- **窗体文件**：`NumGlyphs`（每个 LCL 窗体里都有）、`Glyph.Data` 和 `ImageWidth` 读入时直接跳过。`Color`、`ParentColor`、`ParentFont`、`BorderStyle`、`BidiMode`、`ParentBidiMode` 没有对应属性，外观由主题决定；LCL 只在改过它们时才写进窗体，有的话迁移前从 .lfm 里删掉。
