# TTyComboEdit

## 1. 概述

TTyComboEdit 是**带下拉按钮的编辑框**。它是一个[编辑按钮](editbutton.md)(继承 `TTyCustomEditButton`),按钮上画的是下拉箭头:点击按钮(或调用 `DropDown`)触发 `OnDropDown`,由调用方在事件里弹出**任意 popup**(颜色格 / 计算器 / 日期选择器 …)并把选择写回 `Text`。它是各种"组合式编辑框"的**基座**。文本部分复用 TTyCustomEdit 的文本引擎和 `'TyEdit'` 主题。

---

## 2. 单元与 typeKey

| 项目 | 值 |
|------|-----|
| 单元 | `tyControls.ComboEdit` |
| `GetStyleTypeKey` | `'TyEdit'`(继承)|

无新增 `.tycss`。箭头平时画在输入框的底色上;鼠标移上去、按下时，按钮区用 `TyButton` 的 `:hover` / `:active` 底色，和 [TTyEditButton](editbutton.md)、数字框的增减按钮一样。

```pascal
uses tyControls.ComboEdit;
```

---

## 3. 属性 / 方法 / 事件

继承 [TTyCustomEdit](edit.md) 的全部已发布属性。`TTyEditButton` 的按钮属性(`ButtonCaption`、`Layout`、`Flat` 等)在这里不发布，箭头总在右侧。

| 成员 | 类型 | 说明 |
|------|------|------|
| `OnDropDown` | `TNotifyEvent` | 点击下拉按钮 / 调 `DropDown` 时触发;在这里弹你的 popup。 |
| `DropDown` | `procedure` | 手动触发 `OnDropDown`。 |
| `ClickButton` | `procedure` | 相当于点一下箭头;只读或禁用时什么也不做。 |

---

## 4. 行为

在箭头上**按下**就触发 `DropDown` → `OnDropDown`(下拉框的习惯，不等松开)。控件自身**不带任何 popup**,弹什么、怎么写回 `Text` 完全由 `OnDropDown` 决定。`ReadOnly` 时箭头不起作用，按不可用的样子显示。点箭头不会把焦点移到输入框。

箭头区宽度是主题的下拉区宽度(`--field-button-width` 加两边的 `--field-drop-pad`),和 `TTyComboBox` 对齐。箭头区两边自带留白，所以文字一直排到箭头区，不再另留一个内距(#369);[TTyEditButton](editbutton.md) 的按钮旁仍留一个内距。

---

## 5. 代码示例

```pascal
uses tyControls.Controller, tyControls.ComboEdit;

var C: TTyComboEdit;
C := TTyComboEdit.Create(Self);
C.Parent := Self;
C.SetBounds(20, 20, 200, 28);
C.OnDropDown := @MyDrop;   // 在 MyDrop 里弹颜色格 / 计算器,选完 C.Text := 结果;
```

---

## 6. 注意事项

- **基座控件:** `TTyColorComboBox` / `TTyCalcEdit` 等会在此之上内置具体 popup;直接用它时自己接 `OnDropDown`。
- **派生:** 想换箭头以外的按钮内容，重写 `TTyCustomEditButton` 的 `PaintButtonContent`;想要松开时才触发，重写 `ButtonClicksOnPress` 返回 `False`。
- **箭头上的光标:** 鼠标在箭头上时显示箭头光标，离开后恢复控件自己的 `Cursor`;正在拖选文字时保持 I 形光标直到松开。
