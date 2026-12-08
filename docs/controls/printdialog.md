# TTyPrintDialog（打印对话框）

## 1. 概述

`TTyPrintDialog` 是打印前问用户"用哪台打印机、打几份、打哪几页"的对话框，对应 LCL 和 Delphi VCL 的 `TPrintDialog`。属性名、默认值和 `Options` 选项集都和 LCL 的一样，从 LCL 或 VCL 迁过来的程序把类名换掉就能用；不同的是它由库自己绘制，跟着应用的主题和缩放走，标题栏也是库的。

对话框读写的就是 `Printers` 单元的 `Printer`：打开时显示当前选中的打印机和它的状态，用户点"打印"后，把选中的打印机、份数（还有打印到文件时的文件名）写回 `Printer`；点取消，`Printer` 保持原样，即使用户中途切到别的打印机看过也一样。

LCL 的打印机每选中一台就载入这台的默认设置（Windows 上是驱动的 DEVMODE，CUPS 上是打印选项），所以对话框在切换打印机前把这台的设置记下来、选中后再放回去：份数、双面、打印质量、在驱动属性页里改的东西都不会因为在对话框里看了别的打印机而丢掉，点取消时对话框碰过的每台打印机都恢复成打开对话框时的样子。这件事在 Windows（win32 界面库）上做得到；在 CUPS、Qt 和 Cocoa 上 LCL 不给出打印机的这部分设置，对话框只能恢复打印机、纸张、纸盒和方向，其余设置在切换打印机后是这台打印机的默认值。

用户选了一台打不开的打印机（脱机、共享已经不在了），对话框提示"无法使用这台打印机"，并留在原来那台上。

同一个包里还有 [打印机设置对话框 TTyPrinterSetupDialog](printersetupdialog.md) 和 [页面设置对话框 TTyPageSetupDialog](pagesetupdialog.md)。

---

## 2. 包与安装

| 项目 | 值 |
|---|---|
| 运行期包 | `tycontrols_print.lpk`（仓库根目录），依赖 `tycontrols`、`Printer4Lazarus`、`FCL`、`LCL` |
| 单元 | `tyControls.Print.Dialogs`（三个对话框），`tyControls.Print.StrConsts`（界面文字） |
| 组件面板 | `TyControls Dialogs` 页 |

打印对话框单独成包，是因为它要用 Lazarus 自带的打印包 `Printer4Lazarus`（`components/printers`，Lazarus 3.0 起就有），不打印的程序不该带上它。

不用另外安装：设计期包 `tycontrols_dt.lpk` 依赖 `tycontrols_print`，装好设计期包，三个打印对话框就出现在 `TyControls Dialogs` 页上。往窗体上拖一个时，IDE 会把 `tycontrols_print` 加进工程的依赖；不用它们的工程照旧只依赖 `tycontrols`。注意 `Printer4Lazarus` 装进 IDE 后，它自己的 `TPrintDialog` 等三个原生对话框也会出现在 `Dialogs` 页上。

**界面语言。** 对话框里的文字在 `tyControls.Print.StrConsts`，有自己的翻译文件（按钮上的"确定""取消""帮助"用的是主包的）。部署时把 `languages/tycontrols.print.strconsts.<语言>.po` 改名为 `tycontrols_print.<语言>.po`，和主包的翻译放在同一目录，启动时多加一行：

```pascal
TranslateUnitResourceStringsEx('', LangDir, 'tycontrols', 'tyControls.StrConsts');
TranslateUnitResourceStringsEx('', LangDir, 'tycontrols_print', 'tyControls.Print.StrConsts');
```

第三个参数里不能有点，原因和数据感知控件包一样（见 [dbcontrols.md](dbcontrols.md)）。

---

## 3. 用法

```pascal
uses Dialogs, Printers, tyControls.Print.Dialogs;   // Dialogs: TPrintDialogOptions, TPrintRange

procedure TForm1.PrintClick(Sender: TObject);
begin
  TyPrintDialog1.Options := [poPageNums, poSelection, poPrintToFile];
  TyPrintDialog1.MinPage := 1;
  TyPrintDialog1.MaxPage := Doc.PageCount;
  TyPrintDialog1.FromPage := 1;
  TyPrintDialog1.ToPage := Doc.PageCount;
  if not TyPrintDialog1.Execute then Exit;
  // Printer 已经是用户选的那台，份数和输出文件也已写好
  case TyPrintDialog1.PrintRange of
    prAllPages:    Doc.Print(1, Doc.PageCount);
    prPageNums:    Doc.Print(TyPrintDialog1.FromPage, TyPrintDialog1.ToPage);
    prSelection:   Doc.PrintSelection;
    prCurrentPage: Doc.Print(Doc.CurrentPage, Doc.CurrentPage);
  end;
end;
```

没有安装任何打印机时，`Execute` 不弹窗口，直接返回 `False`；`Options` 里有 `poWarning` 的话，先弹一个"没有安装打印机"的提示。

---

## 4. 对话框里有什么

| 区域 | 内容 |
|---|---|
| 打印机 | 打印机下拉（列出 `Printer.Printers`）、"属性..."按钮、状态（就绪 / 正在打印 / 已暂停，不接受打印任务时另外注明）、类型（本地 / 网络） |
| 打印到文件 | `poPrintToFile` 时出现：一个勾选框和文件名框（带"浏览"按钮，弹库里的保存对话框）；勾上后文件名必填，不填点"打印"不会关窗口。Qt 和 Cocoa 上不出现：那两个平台的 LCL 打印机不读 `Printer.FileName`，勾了也会印到纸上 |
| 页面范围 | 全部 / 当前页 / 所选内容 / 页码（从……到……） |
| 份数 | 份数（1–9999）和"逐份打印"；只打一份时"逐份打印"是灰的 |

"属性..."：在 Windows（win32 界面库）上打开打印机驱动自己的属性页，改动在属性页关闭时直接写进打印机；其他平台打开本包的[打印机设置对话框](printersetupdialog.md)（打印机固定为当前这台），在那里改的纸张、来源、方向在点"打印"时一起写回。

在页码框里输入数字会自动选中"页码"，和 Windows 的打印对话框一样。

---

## 5. 属性

| 属性 | 类型 | 默认 | 说明 |
|---|---|---|---|
| `Title` | `TCaption` | `''` | 窗口标题；空就用"打印" |
| `Options` | `TPrintDialogOptions` | `[]` | 见下表 |
| `PrintRange` | `TPrintRange` | `prAllPages` | 打开时选中的范围；返回用户选的。选项没开放的范围（比如没有 `poSelection` 时的 `prSelection`）打开时退回"全部" |
| `FromPage`、`ToPage` | `Integer` | `0` | 页码范围；`FromPage` 小于第一页时从第一页开始，`ToPage` 小于 `FromPage` 时等于 `FromPage`；用户填反了，返回时会调成从小到大 |
| `MinPage`、`MaxPage` | `Integer` | `0` | 文档有哪些页，页码框不能超出；`MinPage` 为 0 时从 1 开始，`MaxPage` 为 0 时不限 |
| `Copies` | `Integer` | `1` | 份数；返回时同时写进 `Printer.Copies` |
| `Collate` | `Boolean` | `False` | 逐份打印；只打一份时返回 `False`。Windows 上同时写进打印机（DEVMODE 的 `dmCollate`，和 LCL 自己的打印对话框一样）；其他平台 LCL 的 `TPrinter` 没有逐份的设置，对话框只返回这个值，由程序自己按份排序 |
| `PrintToFile` | `Boolean` | `False` | 打印到文件；没有 `poPrintToFile`，或在不支持打印到文件的平台（Qt、Cocoa）上，总返回 `False` |
| `FileName` | `string` | `''` | 打印到哪个文件 |

`Options`（LCL 的 `TPrintDialogOptions`）：

| 选项 | 效果 |
|---|---|
| `poPageNums` | 可以选"页码"和"当前页"（LCL 自己的对话框也是让当前页跟着页码走） |
| `poSelection` | 可以选"所选内容" |
| `poPrintToFile` | 显示"打印到文件" |
| `poDisablePrintToFile` | "打印到文件"显示但是灰的 |
| `poHelp` | 显示"帮助"按钮，点了触发 `OnHelpClicked` |
| `poWarning` | 没有打印机时提示一下 |
| `poBeforeBeginDoc` | 没有效果。（LCL 在 Cocoa 上用它在对话框关闭时直接运行系统的打印任务；这个对话框只返回用户的选择，打印由程序自己做。） |

**打印到文件写在哪。** 只有显示了"打印到文件"（`poPrintToFile`）的对话框才管 `Printer.FileName`：勾上，写成用户填的文件名；没勾，清空。没开这个选项时，程序自己设的 `Printer.FileName` 原样保留。

## 6. 事件

| 事件 | 说明 |
|---|---|
| `OnShow`、`OnClose`、`OnCanClose` | 和库里其他对话框一样，`Sender` 是这个组件 |
| `OnHelpClicked` | "帮助"按钮被点击 |

## 7. 方法

| 方法 | 说明 |
|---|---|
| `Execute: Boolean` | 显示对话框，用户点"打印"返回 `True` |
| `BuildForm: TTyPrintForm` | 建好对话框窗体但不显示（调用方负责释放），用于测试或嵌入自己的流程；`WriteTo` 等于点了"打印" |

## 8. 和 LCL / VCL 的不同

- VCL 的 `Copies` 默认是 0，这里照 LCL 是 1。
- VCL 没有"当前页"（`prCurrentPage`），LCL 有，这里也有。
- 多了 `FileName`：LCL 和 VCL 都只告诉你"用户要打印到文件"，文件名由程序自己处理；这里对话框直接问，并写进 `Printer.FileName`（Windows 和 CUPS 的 `TPrinter` 都认它）。
