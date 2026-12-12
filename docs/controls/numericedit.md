# TTyNumericEdit

## 1. 概述

TTyNumericEdit 是**数值编辑框**,继承自 [TTyCustomEdit](edit.md),复用它的整套文本引擎(选区 / 撤销 / IME / 光标)与 `'TyEdit'` 主题。输入被过滤到数字 / 负号 / 小数点;**聚焦时编辑"原始值"(无千分位),失焦后重新按分组格式化显示**——从而避免"边打边格式化"带来的光标错乱。`Value` 是强类型访问器;`MinValue`/`MaxValue` 在失焦时夹紧。

---

## 2. 单元与 typeKey

| 项目 | 值 |
|------|-----|
| 单元 | `tyControls.NumericEdit` |
| `GetStyleTypeKey` | `'TyEdit'`(**继承**,不覆盖)|

复用 `TTyEdit` 主题规则,无新增 `.tycss`。

```pascal
uses tyControls.NumericEdit;
```

---

## 3. 属性表

| 属性 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `Value` | `Double` | `0` | 强类型数值(读:解析当前文本并夹紧;写:格式化写入)。 |
| `Decimals` | `Integer` | `2` | 小数位数(0 = 整数)。 |
| `UseThousands` | `Boolean` | `True` | 是否用千分位分组显示。 |
| `MinValue` | `Double` | `0` | 下限(仅当 `MaxValue > MinValue` 时启用夹紧)。 |
| `MaxValue` | `Double` | `0` | 上限。 |
| `AcceptExpressions` | `Boolean` | `False` | 允许输入算式:`+ - * /` 和括号，比如 `12*3+4`、`(1+2)/3`。按回车或离开输入框时算出结果，换成数字显示；输入过程中读 `Value` 得到的也是算出来的结果。算不出来(括号不配对、除以零、`2(3)` 这类缺运算符的写法)时保留原来的值，并触发 `OnInvalidExpression` |
| `SmallStep` | `Double` | `0` | 上下方向键和鼠标滚轮每次加减多少。0 表示不响应，这是普通数值框的默认值 |
| `LargeStep` | `Double` | `0` | Page Up / Page Down 每次加减多少。0 表示不响应 |
| `Wrap` | `Boolean` | `False` | 步进到头后绕回：在 `MaxValue` 再往上走回到 `MinValue`，在 `MinValue` 再往下走回到 `MaxValue`。一步会越过端点时先停在端点，下一步才绕回(和 VCL 的 `TNumberBox` 一样)。要有范围(`MaxValue > MinValue`)才起作用 |
| `DisplayFormat` | `string` | 空 | 失去焦点时的显示格式，写法同 `FormatFloat`,比如 `#,##0.00 "kg"`、`0.0%`、`#,##0.00;(#,##0.00)`。获得焦点后显示普通数字供编辑。空表示按 `Decimals`、`UseThousands` 显示。格式里的文字只用来显示,`Value` 始终是显示的那个数 |
| `EmptyAllowed` | `Boolean` | `False` | 为 `True` 时输入框可以留空，表示"没有值":离开时不会补成 0,`IsEmpty` 返回 `True`,`Value` 读到 0 |

另继承 [TTyCustomEdit](edit.md) 的全部已发布属性(`Text` / `Alignment` / `ReadOnly` / `MaxLength` / `OnChange` …)与 `Modified` 脏标记。构造时默认 `Alignment = taRightJustify`(数字右对齐)。

---

## 4. 事件与方法

复用 `TTyEdit` 事件(`OnChange` 等)。见 [../events.md](../events.md)。另外：

| 成员 | 说明 |
|------|------|
| `OnInvalidExpression` | `AcceptExpressions` 打开时，回车或离开输入框而输入的内容算不出数值时触发。此时输入框已经恢复成原来的值 |
| `StepValue(ADelta)` | 像用户操作一样加减 `ADelta`:只读时不动，会把 `Modified` 置为 `True`,`Wrap` 打开时在两端绕回。方向键、滚轮和数字微调框的按钮都走这里 |
| `IsEmpty` | 输入框里没有数字(`EmptyAllowed` 的"没有值")时返回 `True` |

派生类可以重写受保护的虚方法 `EvaluateExpression`(换成自己的算式求值，比如支持函数或单位)和 `WheelSteps`(滚轮什么时候步进，默认只在输入框有焦点时，免得滚动窗体时误改数值)。

---

## 5. 行为与主题

- **输入过滤**(`UTF8KeyPress`):只放行 `0-9` / `-` / 小数分隔符(且仅当 `Decimals>0`);其余可打印字符与多字节输入一律吞掉。
- **聚焦**(`DoEnter`):去掉千分位,显示原始数字,方便编辑。
- **失焦**(`DoExit`):解析当前文本 → 夹紧到 `[MinValue,MaxValue]` → 重新分组格式化。
- **重新格式化不清 `Modified`:** 上面这三种重排(失焦分组、聚焦去分组、改 `Decimals`/`UseThousands`/`MinValue`/`MaxValue` 触发的重排)都只是控件按**同一个值**重新推导显示,不是程序覆盖用户的输入,因此 `Modified` 原样保留(原来是 `True` 就还是 `True`,原来是 `False` 也不会被凭空置脏)。只有程序写 `Value` / `Text` 才把它清成 `False`。跟 [TTySpinEdit](spinedit.md) 提交时的处理一致——同一个库里两个"数值输入框"必须对"用户碰过没有"给同一个答案。
- **步进**(`KeyDown` / `DoMouseWheel`):上下方向键按 `SmallStep`、Page Up / Page Down 按 `LargeStep` 加减；应用的 `OnKeyDown` 先运行，把 `Key` 清零就不会步进。滚轮只在输入框有焦点时按 `SmallStep` 步进，没有焦点或步长为 0 时把滚轮留给外层的滚动容器。
- **显示格式**(`DisplayFormat`):控件记住失焦时显示的文字和它代表的值，所以 `(1,234.50)`、`1.2E+03` 这类读回来不是原数的文字，`Value` 仍然是原来的数。
- 视觉全部来自 `'TyEdit'`。

---

## 6. 代码示例

```pascal
uses tyControls.Controller, tyControls.NumericEdit;

TyDefaultController.LoadTheme('themes/light.tycss');

var Price: TTyNumericEdit;
Price := TTyNumericEdit.Create(Self);
Price.Parent := Self;
Price.SetBounds(20, 20, 160, 28);
Price.Decimals := 2;            // 1,234.50 样式
Price.Value := 1234.5;
// Price.Value 读回 1234.5
```

---

## 7. 注意事项

- **不边打边格式化:** 分组只在失焦时应用,编辑时是原始数字——这是刻意的(避免光标在动态插入的千分位里跳)。
- **纯逻辑可测:** `TyFormatNumber`(定点 + 分组,本地化安全)与 `TyParseNumber`(去分组 + 归一化小数点)都是纯函数,已单元测试(`test.numericedit`)。
- **粘贴:** 粘贴的非数字文本不走输入过滤,但会在失焦解析时被清理 / 归零。
- **`Modified` 用于"启用保存":** Tab 离开一个刚填好的数值框**不会**把它重新标成"未改动";要重置脏标记请显式写 `Modified := False`(保存成功之后)。
- **货币 / 掩码:** 需要货币符号用后续 `TTyCurrencyEdit`;需要输入掩码(日期 / 电话)用 `TTyMaskEdit`。
- **要步进按钮:** 用派生的 [`TTyFloatSpinEdit`](floatspinedit.md)(LCL `TFloatSpinEdit` 对标)。它只加一对上下按钮和一个 `Double` 的 `Increment`,其余全部继承本控件——**但把 `UseThousands` 的默认值翻成 `False`**,因为 LCL 的小数微调框不做千分位分组。
