# TTyLabeledEdit

`TTyLabeledEdit` 对应 Lazarus 的 `TLabeledEdit`，位于组件面板的 **TyControls Edits** 页。它和 [TTyEdit](edit.md) 共用 `TTyCustomEdit` 的输入、选区、撤销和事件处理。要派生自己的控件，可继承 `TTyCustomLabeledEdit`。

## 标签与布局

| 属性 | 默认值 | 用途 |
|---|---|---|
| `EditLabel` | 自动创建的 `TTyBoundLabel` | 在对象检查器中展开，设置 `Caption`、`Font`、`Alignment`、`WordWrap` 或 `StyleClass` 等属性 |
| `LabelPosition` | `lpAbove` | 使用 `ExtCtrls.TLabelPosition`，可选 `lpAbove`、`lpBelow`、`lpLeft`、`lpRight` |
| `LabelSpacing` | 3 | 标签与输入框之间的距离，单位为 96 PPI 下的逻辑像素 |

标签在输入框边界外，与输入框共用父容器。布局时要在对应的一侧留出空间。上下放置时标签与输入框同宽，左右放置时自动按文字宽度排版。需要统一表单标签列宽时，设置 `EditLabel.AutoSize := False`，再指定 `EditLabel.Width`。

点击标签或使用标题中的助记键可将焦点移到输入框。标签跟随输入框的可见状态、启用状态和主题控制器。输入框使用 `TyEdit` 主题规则，标签使用 `TyLabel`，也可单独设置 `EditLabel.StyleOverride`。

设计器中，标签初始文字跟随控件名。设置自己的标题后，再重命名输入框会保留该标题。标签属性以 `EditLabel.Caption` 等形式随输入框写入 `.lfm`。标签由输入框管理，无需单独创建或释放。

## 用法

```pascal
uses ExtCtrls, tyControls.LabeledEdit;

var
  Field: TTyLabeledEdit;
begin
  Field := TTyLabeledEdit.Create(Self);
  Field.Parent := Self;
  Field.SetBounds(120, 40, 200, Field.Height);
  Field.LabelPosition := lpLeft;
  Field.LabelSpacing := 6;
  Field.EditLabel.Caption := '姓名(&N)';
  Field.Text := 'Ada';
end;
```

[Edit 示例](../../examples/classic/edit/) 的第一个输入框在 `.lfm` 中配置了左侧标签，输入内容会通过 `OnChange` 显示在状态栏。
