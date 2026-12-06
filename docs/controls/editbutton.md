# TTyEditButton

`TTyEditButton` 是带按钮的单行输入框，对应 Lazarus 的 `TEditButton`，位于组件面板的 **TyControls Edits** 页。常见的用法是文字旁边放一个「…」按钮，点它弹出选择对话框，把选好的值写回输入框。

按钮画在输入框的边框里面，是输入框的一部分，不是单独的控件，也不占窗口句柄。它和 [TTyEdit](edit.md) 共用 `TTyCustomEdit` 的输入、选区、撤销和右键菜单，主题规则也一样用 `TyEdit`，所以看上去就是一个输入框。按钮的底色和文字颜色取 `TyButton` 的规则：鼠标移上去用 `:hover`，按下用 `:active`，按钮不可用时用 `:disabled`，和数字框的增减按钮是同一个样子。没有新增主题键。

要派生自己的控件，继承 `TTyCustomEditButton`。[TTyComboEdit](comboedit.md) 就是这样做的：把按钮换成下拉箭头，按下就触发 `OnDropDown`。

## 属性

| 属性 | 默认值 | 用途 |
|---|---|---|
| `ButtonCaption` | 空 | 按钮上的文字 |
| `ButtonWidth` | 0 | 按钮宽度，96 PPI 下的逻辑像素。0 表示自动：主题的 `--field-button-width`(会跟着密度变化);按钮上有图标或文字时，至少是图标或文字的宽度加上两边各一份输入框的左右内边距，和文字在输入框里留的边一样 |
| `ButtonHint` | 空 | 鼠标停在按钮上时显示的提示。停在文字上显示控件自己的 `Hint`。要显示提示，`ShowHint` 得打开 |
| `ButtonCursor` | `crDefault` | 鼠标在按钮上时的光标。`crDefault` 就是箭头 |
| `ButtonOnlyWhenFocused` | `False` | 为 `True` 时只在输入框获得焦点时显示按钮，没有焦点时文字占满整个宽度。设计器里总是显示 |
| `DirectInput` | `True` | 为 `False` 时不能直接输入：打字、粘贴、剪切、删除、撤销和输入法都不起作用，只能通过按钮或代码修改 `Text`。文字仍然可以选中和复制 |
| `FocusOnButtonClick` | `False` | 点按钮时焦点默认留在原处。设为 `True` 后，点完按钮焦点移到输入框，`AutoSelect` 打开时全选文字 |
| `Flat` | `False` | `False` 时按钮平时也有底色（`TyButton` 的普通底色）；在按钮是立体样式的皮肤里（classic，`TyButton` 用 `render-style: bevel3d`），它就画成这种立体按钮，按下时凹下去。`True` 时平时不画底色，只在悬停和按下时显示一块底色 |
| `Layout` | `taLeftJustify` | 和 LCL 的含义一样，表示**文字**在哪一侧：`taLeftJustify` 文字在左、按钮在右；`taRightJustify` 文字在右、按钮在左 |
| `Spacing` | 0 | 文字区和按钮之间额外留出的距离，逻辑像素 |
| `Images` / `ImageName` / `ImageIndex` | 空 / 空 / -1 | 按钮上的图标，规则和图标按钮一样：`ImageName` 是保存在窗体里的名字，换了列表里的顺序也不会错；`ImageIndex` 是按位置取，没有名字的图片列表只能用它 |
| `OnButtonClick` | | 点击按钮时触发 |

按钮上显示什么：设置了图标就显示图标；没有图标但有 `ButtonCaption` 就显示文字；两样都没有时显示省略号。

以下几种情况按钮不起作用，也不会随鼠标变色，按不可用的样子显示：

- `ReadOnly` 为 `True`（和 LCL 一样）
- `Button.Enabled` 为 `False`
- 整个控件被禁用

按钮的点击和普通按钮一样：在按钮上按下、在按钮上松开才算一次点击。按下后拖到别处再松开，什么也不会发生。点按钮不会移动光标，也不会改变选区。

### Button

`Button` 是公开属性（不在对象检查器里），对应 LCL 的 `TEditButton.Button`。它不是一个真的按钮控件，而是把按钮常用的几项放在一起，让 LCL 的代码照常能用：

| 成员 | 说明 |
|---|---|
| `Enabled` | 默认 `True`。设为 `False` 后按钮不起作用 |
| `Visible` | 默认 `True`。设为 `False` 后按钮不显示，文字占满整个宽度 |
| `Caption`、`Hint`、`Width`、`Cursor`、`Flat` | 和 `ButtonCaption`、`ButtonHint`、`ButtonWidth`、`ButtonCursor`、`Flat` 是同一个值，改哪边都一样 |
| `Images`、`ImageIndex`、`ImageName` | 和控件自己的同名属性是同一个值 |
| `Click` | 相当于点一下按钮，按钮不可用时什么也不做 |

`Enabled` 和 `Visible` 只在 `Button` 上有，不保存到窗体文件里，这一点也和 LCL 一样。

### 方法

| 方法 | 说明 |
|---|---|
| `ClickButton` | 按钮可用时，执行一次点击：触发 `OnButtonClick`，`FocusOnButtonClick` 为 `True` 时再把焦点移到输入框。和 LCL 一样，没有对应的快捷键 |

派生类可以重写这几个受保护的虚方法：

| 方法 | 说明 |
|---|---|
| `ButtonClick` | 按钮被点击时调用，默认触发 `OnButtonClick` |
| `PaintButtonContent` | 画按钮上的内容（图标、文字或省略号） |
| `ThemeButtonWidth` | `ButtonWidth` 为 0 时用的宽度，默认读 `--field-button-width` |
| `ButtonClicksOnPress` | 默认 `False`，松开时触发；返回 `True` 则按下就触发，适合下拉类按钮 |

## 从右到左

和 `TTyComboEdit`、`TTySpinEdit` 一样，输入框家族不做镜像：`BiDiMode` 为从右到左时按钮不会换边，按钮在哪一侧只由 `Layout` 决定。

## 用法：点按钮打开对话框

```pascal
uses tyControls.EditButton, tyControls.Dialogs.FileDialog;

procedure TForm1.FormCreate(Sender: TObject);
begin
  EditButton1.ButtonHint := '选择文件';
  EditButton1.OnButtonClick := @EditButton1ButtonClick;
end;

procedure TForm1.EditButton1ButtonClick(Sender: TObject);
var
  Dlg: TTyOpenDialog;
begin
  Dlg := TTyOpenDialog.Create(nil);
  try
    Dlg.FileName := EditButton1.Text;
    if Dlg.Execute then
      EditButton1.Text := Dlg.FileName;
  finally
    Dlg.Free;
  end;
end;
```

想让用户只能通过对话框选择、不能直接打字，把 `DirectInput` 设为 `False`。

[inputs 示例](../../examples/classic/inputs/) 里有一个 `TTyEditButton`，点它的按钮会弹出颜色对话框，选好的颜色以 `#RRGGBB` 写回输入框。

## 从 LCL 的 TEditButton 迁移

大部分情况下只要把类名 `TEditButton` 改成 `TTyEditButton`，`uses` 里的 `EditBtn` 换成 `tyControls.EditButton`。属性名、默认值和含义都和 LCL 一样，包括 `Layout` 表示文字所在的一侧。

需要注意的地方：

- **图标**：LCL 的 `Glyph` 和 `NumGlyphs` 没有保留。改用 `Images` 加 `ImageName`（或 `ImageIndex`），和其他图标按钮一样，给按钮指定图片列表。
- **窗体文件**：LCL 写进窗体的 `NumGlyphs`（它没有默认值，每个窗体里都有）、`Glyph.Data` 和 `ImageWidth` 读入时直接跳过，窗体照常打开。`Color`、`ParentColor`、`ParentFont`、`BorderStyle`、`BiDiMode`、`ParentBiDiMode` 没有对应属性（外观由主题决定），LCL 只在改过它们时才写进窗体；窗体里有这几行的话，迁移前从 .lfm 里删掉，否则打开时会报找不到属性。
- **Button**：`Button.Enabled`、`Button.Visible`、`Button.Caption`、`Button.Hint`、`Button.Width`、`Button.Cursor`、`Button.Flat` 和 `Button.Click` 的用法和 LCL 一样。因为按钮不是单独的控件，以下用法无法沿用：`Button.Glyph`、`Button.Parent`、`Button.SetBounds`、`Button.Font`、`Button.Color`。
- **Edit**：LCL 的公开属性 `Edit`（内部的 `TEdit`）没有对应项。`TTyEditButton` 自己就是输入框，`Text`、`SelStart`、`SelText`、`ReadOnly` 等直接在控件上用。
- **Spacing**：LCL 里 `Spacing` 默认 4，是输入框和外面按钮之间的空隙。这里按钮在边框里面，默认 0，窗体里没写 `Spacing` 时按钮紧贴文字区的内边距。
- **ButtonWidth**：LCL 的窗体通常写着 `ButtonWidth = 23`，迁移后按 23 个逻辑像素显示。删掉这一行就改用主题的宽度。
- **ImageWidth**：没有保留，图标按按钮大小绘制，最大 16 个逻辑像素。
