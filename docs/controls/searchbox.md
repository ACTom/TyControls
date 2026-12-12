# TTySearchBox

`TTySearchBox` 是搜索框，对应 VCL 的 `TSearchBox`,位于组件面板的 **TyControls Edits** 页。输入框右边有一个放大镜按钮，点它或者按回车就触发 `OnInvokeSearch`,在这个事件里按 `Text` 去搜索。

它是 [TTyEditButton](editbutton.md) 的派生控件：按钮画在输入框的边框里，主题规则用 `TyEdit` 和 `TyButton`,没有新增主题键。要派生自己的控件，继承 `TTyCustomSearchBox`。

## 属性

| 属性 | 默认值 | 用途 |
|---|---|---|
| `SearchIndicator` | `sbiText` | 按钮上画什么：`sbiText` 是放大镜，表示文字搜索，按回车也会搜索；`sbiAudio` 是麦克风，表示语音搜索，只有点按钮才触发 |
| `SearchDelay` | 0 | 边输入边搜索：用户停止输入这么多毫秒后自动触发一次 `OnInvokeSearch`。0 表示不自动搜索，只在回车和点按钮时搜索。程序给 `Text` 赋值不会触发 |
| `ShowClearButton` | `True` | 输入框里有文字时，在搜索按钮旁边显示一个清除按钮。点它会清空文字、把焦点放到输入框并搜索一次。清空算用户的编辑：触发 `OnChange`,`Modified` 变为 `True`,可以撤销 |
| `TextHint` | 「搜索」 | 输入框为空时显示的提示文字。没改过时显示当前界面语言的「搜索」,不写进窗体文件；改过的才保存，清空后也会保存为空 |
| `Flat` | `True` | 按钮平时不画底色，只在悬停和按下时显示底色。设为 `False` 后按钮平时也有底色 |
| `Images` / `ImageName` / `ImageIndex` | 空 / 空 / -1 | 用图片列表里的图标代替放大镜 |
| `ButtonHint`、`ButtonWidth`、`ButtonCursor`、`Layout`、`Spacing` | | 和 [TTyEditButton](editbutton.md) 的同名属性一样。`Layout` 为 `taRightJustify` 时搜索按钮放在左边 |
| `OnInvokeSearch` | | 通过回车（`sbiText`）、点击搜索或清除按钮，或者 `SearchDelay` 到时发起搜索。未绑定事件时，回车继续交给窗体默认按钮。 |

另外有 `TTyEdit` 的常用属性和事件：`Text`、`ReadOnly`、`MaxLength`、`Alignment`、`CharCase`、`OnChange` 等。

## 行为

- **回车**:`SearchIndicator` 为 `sbiText` 时，回车会触发搜索，并且不会再让窗体的默认按钮响应。应用的 `OnKeyDown` 先运行，把 `Key` 清零就不会搜索。`Shift`、`Ctrl` 等加回车不触发。
- **按钮**:点搜索按钮先触发 `OnButtonClick`(未发布，派生类可用),再触发 `OnInvokeSearch`。`ReadOnly` 或控件禁用时按钮不起作用。
- **边输入边搜索**:每次用户修改文字都会重新计时，停顿满 `SearchDelay` 毫秒才搜索。回车、点按钮或清除按钮会立即搜索，并取消还在等的那一次。计时只在控件有窗口句柄时进行。
- **清除按钮**:只在有文字时显示，出现和消失时文字区随之让出或收回位置。

## 用法

```pascal
uses tyControls.SearchBox;

procedure TForm1.FormCreate(Sender: TObject);
begin
  SearchBox1.SearchDelay := 300;   // 停顿 0.3 秒自动搜索
  SearchBox1.OnInvokeSearch := @SearchBox1InvokeSearch;
end;

procedure TForm1.SearchBox1InvokeSearch(Sender: TObject);
begin
  FilterList(SearchBox1.Text);
end;
```

## 从 VCL 的 TSearchBox 迁移

把类名 `TSearchBox` 改成 `TTySearchBox`,`uses` 里的 `Vcl.WinXCtrls` 换成 `tyControls.SearchBox`。`SearchIndicator`、`ButtonWidth`、`OnInvokeSearch` 的用法相同。不同的地方：

- 多了清除按钮，默认显示；不需要时把 `ShowClearButton` 设为 `False`。
- 按钮默认是平的(`Flat = True`)。
- `TextHint` 默认是「搜索」;VCL 默认为空。
