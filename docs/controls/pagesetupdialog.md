# TTyPageSetupDialog（页面设置对话框）

## 1. 概述

`TTyPageSetupDialog` 让用户设纸张、方向和页边距，旁边有一个按比例画出的页面预览，对应 LCL 和 VCL 的 `TPageSetupDialog`。属性名、默认值、`Options` 和 `Units` 都和 LCL 的一样（LCL 的又和 VCL 的一样）。它在 `tycontrols_print` 包里，包的安装和界面语言见 [打印对话框](printdialog.md#2-包与安装)。

```pascal
uses Printers, PrintersDlgs, tyControls.Print.Dialogs;

procedure TForm1.PageSetupClick(Sender: TObject);
begin
  TyPageSetupDialog1.Units := pmMillimeters;
  TyPageSetupDialog1.Options := [psoMargins, psoDefaultMinMargins];
  TyPageSetupDialog1.MarginLeft := 2500;    // 25 毫米，单位是百分之一毫米
  if TyPageSetupDialog1.Execute then
    Doc.SetMargins(TyPageSetupDialog1.MarginLeft / 100, TyPageSetupDialog1.MarginTop / 100,
      TyPageSetupDialog1.MarginRight / 100, TyPageSetupDialog1.MarginBottom / 100);
end;
```

`TPageMeasureUnits` 和 `TPageSetupDialogOptions` 是 `Printer4Lazarus` 的 `PrintersDlgs` 单元里的类型（和 LCL 的 `TPageSetupDialog` 共用），代码里用到 `pmMillimeters`、`psoMargins` 这些名字时要把它加进 `uses`。

点"确定"后，纸张和方向写进 `Printer`，页边距和纸张尺寸写回组件；点取消什么都不改。没有打印机时 `Execute` 不弹窗口，直接返回 `False`，`Options` 里有 `psoWarning` 的话先提示一下。

---

## 2. 单位

页边距和纸张尺寸都是整数，单位由 `Units` 定，和 Windows 的 `PageSetupDlg` 一样：

| `Units` | 数值的单位 | 对话框里显示 |
|---|---|---|
| `pmMillimeters` | 百分之一毫米（2540 = 25.4 毫米） | 毫米，一位小数 |
| `pmInches` | 千分之一英寸（1000 = 1 英寸） | 英寸，两位小数 |
| `pmDefault`（默认） | 按系统区域：美国、利比里亚、缅甸用英寸，其他用毫米 | 同上 |

`TyLocaleUsesInchesHook` 可以替换系统区域的判断（测试或程序自己知道用户习惯时用）。用 `pmDefault` 时，点"确定"后 `Units` 会变成实际用的那个（`pmMillimeters` 或 `pmInches`），这和 LCL 在 Windows 上的做法一样，读结果前看一眼 `Units` 就知道数字是什么单位。系统区域在 Windows 上读 `LOCALE_IMEASURE`，其他平台看 `LC_ALL`、`LC_MEASUREMENT`、`LANG` 里的地区。

---

## 3. 对话框里有什么

| 区域 | 内容 |
|---|---|
| 纸张 | 大小、来源，列的是当前打印机的纸张和纸盒 |
| 方向 | 纵向 / 横向；改方向时四个页边距跟着页面转（左边距变成原来的上边距，依此类推），和 LCL 的一样 |
| 页边距 | 左、右、上、下 |
| 预览 | 按比例画出的纸，纸上的细框是页边距，框里是示意的文字行；下面写着纸张尺寸，比如"210 x 297 mm" |
| "打印机..." 按钮 | 打开[打印机设置对话框](printersetupdialog.md)换打印机；换完后纸张列表跟着换，点页面设置的"取消"时连打印机一起恢复 |

页边距最大到页面宽（或高）的 45%，这是 LCL 页面设置的规矩。打印机说不出尺寸的纸（比如卷筒纸、自定义纸），沿用上一次知道的尺寸，和 LCL 的一样；一开始就说不出时，页边距不设上限，原样写回。

预览的颜色来自主题令牌：纸是 `--paper`，文字行和阴影用 `--paper-ink`，纸的边框是 `--border`，页边距的框是 `--accent`。

---

## 4. 属性

| 属性 | 类型 | 默认 | 说明 |
|---|---|---|---|
| `Title` | `TCaption` | `''` | 窗口标题；空就用"页面设置" |
| `MarginLeft`、`MarginTop`、`MarginRight`、`MarginBottom` | `Integer` | `0` | 页边距；有 `psoMargins` 才作为打开时的值，否则从 1 英寸开始；返回用户设的值 |
| `MinMarginLeft` … `MinMarginBottom` | `Integer` | `400` | 有 `psoMinMargins` 时是页边距的下限 |
| `PageWidth`、`PageHeight` | `Integer` | `0` | 返回所选纸张按所选方向的尺寸 |
| `Units` | `TPageMeasureUnits` | `pmDefault` | 见第 2 节 |
| `Options` | `TPageSetupDialogOptions` | `[psoDefaultMinMargins]` | 见下表 |

`Options`：

| 选项 | 效果 |
|---|---|
| `psoMargins` | 用 `MarginXxx` 作为打开时的页边距 |
| `psoMinMargins` | 用 `MinMarginXxx` 作为页边距的下限 |
| `psoDefaultMinMargins` | 打印机印不到的边（纸张的不可打印区）作为下限；和 `psoMinMargins` 同时给时以 `psoMinMargins` 为准；两个都没有时下限是 0 |
| `psoDisableMargins`、`psoDisableOrientation`、`psoDisablePaper`、`psoDisablePrinter` | 页边距、方向、纸张、"打印机..."按钮变灰 |
| `psoDisablePagePainting` | 预览只画空白的纸，不画页边距和文字行（`OnDrawPage` 仍然会触发） |
| `psoShowHelp` | 显示"帮助"按钮，点了触发 `OnHelpClicked` |
| `psoWarning` | 没有打印机时提示一下 |
| `psoNoNetworkButton` | 没有效果（Windows 旧对话框的"网络"按钮，这里没有） |

## 5. 事件和方法

| 成员 | 说明 |
|---|---|
| `OnShow`、`OnClose`、`OnCanClose` | 和库里其他对话框一样 |
| `OnHelpClicked` | "帮助"按钮被点击 |
| `OnDrawPage(Sender, ACanvas, APageRect, AMarginRect)` | 自己画预览里纸上的内容：赋值后，对话框只画纸、纸的边框和阴影，页边距和文字行交给这个事件。`APageRect` 是纸，`AMarginRect` 是页边距以内的区域 |
| `DrawDefaultPage(ACanvas, APageRect, AMarginRect)` | 画对话框默认的页边距和文字行；想在默认内容上再加东西时，在 `OnDrawPage` 里先调用它 |
| `Execute: Boolean` | 显示对话框，点"确定"返回 `True` |
| `GetDefaults: Boolean` | 不显示对话框，按当前打印机和选项算出打开时会有的纸张尺寸和页边距，写进属性（VCL 的同名方法）；没有打印机时返回 `False` |
| `BuildForm: TTyPageSetupForm` | 建好窗体但不显示（调用方负责释放）；窗体的 `WriteTo` 等于点了"确定" |

```pascal
procedure TForm1.TyPageSetupDialog1DrawPage(Sender: TObject; ACanvas: TCanvas;
  const APageRect, AMarginRect: TRect);
begin
  TyPageSetupDialog1.DrawDefaultPage(ACanvas, APageRect, AMarginRect);
  ACanvas.Font.Height := 8;
  ACanvas.TextOut(AMarginRect.Left, AMarginRect.Top - 10, '页眉');
end;
```

VCL 的 `TPageSetupDialog` 把预览分成六个事件（`OnDrawFullPage`、`OnDrawMargin`、`OnDrawGreekText` 等）和一个 `BeforePaint`；这里合成了一个 `OnDrawPage`，迁移时把原来分开画的内容放进同一个处理函数。
