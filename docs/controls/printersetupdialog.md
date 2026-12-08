# TTyPrinterSetupDialog（打印机设置对话框）

## 1. 概述

`TTyPrinterSetupDialog` 让用户选打印机，并设好这台打印机用的纸张大小、纸张来源（纸盒）和方向，对应 LCL 和 VCL 的 `TPrinterSetupDialog`。它在 `tycontrols_print` 包里，包的安装和界面语言见 [打印对话框](printdialog.md#2-包与安装)。

对话框读写 `Printers` 单元的 `Printer`：打开时显示当前打印机的设置，点"确定"把选中的打印机、纸张、来源、方向写回去；点取消，`Printer` 保持原样。

```pascal
uses Printers, tyControls.Print.Dialogs;

if TyPrinterSetupDialog1.Execute then
  StatusBar1.SimpleText := Printer.PrinterName + ', ' + Printer.PaperSize.PaperName;
```

没有安装打印机时 `Execute` 直接返回 `False`，不弹窗口（和 LCL 的一样）。

---

## 2. 对话框里有什么

| 区域 | 内容 |
|---|---|
| 打印机 | 打印机下拉、状态、类型；在 Windows（win32 界面库）上还有"属性..."按钮，打开打印机驱动自己的属性页 |
| 纸张 | 大小（这台打印机支持的纸张）、来源（它的纸盒；没有纸盒的打印机这一项是灰的） |
| 方向 | 纵向 / 横向 |

**换打印机。** 列出的纸张和纸盒是当前选中那台打印机的；换一台，纸张列表跟着换。原来选的纸张新打印机也有，就保留；没有，换成新打印机自己当前的纸张。纸盒每台都不一样，总是新打印机自己的。方向是用户选的，不跟打印机走。（LCL 的 `TPrinter` 只能回答选中那台打印机的纸张，所以换打印机时对话框会真的选中它。选中会让 LCL 载入这台打印机的默认设置，对话框在 Windows 上把设置先记下再放回去，点取消时碰过的每台打印机都恢复原样；CUPS、Qt 和 Cocoa 上只能恢复打印机、纸张、纸盒和方向，详见[打印对话框](printdialog.md#1-概述)。选了一台打不开的打印机时，对话框提示一下，留在原来那台上。）

**反向。** 打印机原来是"反向横向"（`poReverseLandscape`）或"反向纵向"时，对话框显示成横向或纵向；用户不改这一边，写回去的还是原来的反向。

**属性页。** 驱动的属性页是打印机自己的窗口，不归主题管；它在关闭时直接改打印机，之后对话框重新读一遍纸张、来源和方向。点取消时，属性页里改的设置（包括打印质量这类对话框里没有的）也会撤销：对话框在打开时记下了打印机的 DEVMODE，取消时整份放回去。

---

## 3. 属性、事件、方法

| 成员 | 说明 |
|---|---|
| `Title` | 窗口标题；空就用"打印机设置" |
| `OnShow`、`OnClose`、`OnCanClose` | 和库里其他对话框一样 |
| `Execute: Boolean` | 显示对话框，点"确定"返回 `True` |
| `BuildForm: TTyPrinterSetupForm` | 建好窗体但不显示（调用方负责释放）；窗体的 `WriteTo` 等于点了"确定" |

不需要对话框也能读写同样的东西：`TyReadPrintSetup(Printer)` 返回当前的打印机、纸张、纸盒、方向，`TyApplyPrintSetup(Printer, Setup)` 写回（打印机不支持的纸张或纸盒保持不动）。
