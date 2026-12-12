# TTyTaskDialog — 任务对话框

`TTyTaskDialog` 对应 VCL 和 LCL 的 `TTaskDialog`，位于 `tyControls.Dialogs.TaskDialog`，组件面板 **TyControls Dialogs** 页。它比消息框（[TTyMessage](dialogs.md)）能表达的多：一行醒目的主说明加一段正文，自己的按钮或命令链接，一组单选项，「不再提示」复选框，可以展开的详细信息，进度条，页脚，正文里的链接。

它和库里其他对话框一样画：主题标题栏、主题按钮栏，跟着程序的主题和密度走，文字多长窗口就多大，中文英文都不会被截断。不是 Windows 自带的对话框，所以 Linux、macOS 上也一样。

```pascal
uses tyControls.Dialogs.TaskDialog;

TaskDialog1.Caption := '备份';
TaskDialog1.Title := '要覆盖已有的备份吗？';
TaskDialog1.Text := '目标文件夹里已经有今天的备份。';
TaskDialog1.CommonButtons := [tcbCancel];
TaskDialog1.Flags := [tfAllowDialogCancellation, tfUseCommandLinks];
with TTyTaskDialogButtonItem(TaskDialog1.Buttons.Add) do
begin
  Caption := '覆盖';
  CommandLinkHint := '旧的备份会被删除。';
  ModalResult := mrYes;
end;
with TTyTaskDialogButtonItem(TaskDialog1.Buttons.Add) do
begin
  Caption := '另存一份';
  CommandLinkHint := '文件名后面加上时间。';
  ModalResult := mrNo;
end;
TaskDialog1.VerificationText := '以后不再询问';
if TaskDialog1.Execute then
  case TaskDialog1.ModalResult of
    mrYes: Overwrite;
    mrNo:  SaveAside;
  end;
if tfVerificationFlagChecked in TaskDialog1.Flags then
  Settings.AskBeforeOverwrite := False;
```

`Buttons` 和 `RadioButtons` 是集合，在对象检查器里点 `...` 就能逐项编辑，和其他属性一起存进窗体文件。

## 从 VCL / LCL 迁移

类型直接用 LCL `Dialogs` 单元里的：`TTaskDialogFlags`、`TTaskDialogCommonButtons`、`TTaskDialogCommonButton`、`TTaskDialogIcon`、`TTaskDlgClickEvent`。所以 `Flags := [tfUseCommandLinks]`、`CommonButtons := [tcbOk, tcbCancel]`、`MainIcon := tdiWarning`、`OnButtonClicked` 的处理过程都不用改，窗体里把 `TTaskDialog` 换成 `TTyTaskDialog`，代码里把 `TTaskDialogButtonItem` 换成 `TTyTaskDialogButtonItem`、`TTaskDialogRadioButtonItem` 换成 `TTyTaskDialogRadioButtonItem` 就行。`OnTimer` 的参数和 VCL 一样，类型叫 `TTyTaskDialogTimerEvent`（LCL 3.0 没有这个类型）。

`MainIcon` 用 LCL 的枚举（`tdiNone`、`tdiWarning`、`tdiError`、`tdiInformation`、`tdiShield`、`tdiQuestion`）。VCL 的 `MainIcon` 是整数常量，名字相同，写名字的代码照样能编。

VCL 的 `CustomMainIcon` / `CustomFooterIcon` 是 `TIcon`；这里和库里其他显示图标的控件一样用图片列表：图标放进 `Images`，用 `CustomMainIconName`（或 `CustomMainIconIndex`）、`CustomFooterIconName`（或 `CustomFooterIconIndex`）选。设了就自动加上 `tfUseHiconMain` / `tfUseHiconFooter`，和 VCL 设 `CustomMainIcon` 时一样；清掉就去掉。

没有的：`HelpContext`、`OnNavigated`、LCL 4 的 `QueryChoices` / `SimpleQuery`（输入框）。

## 属性

| 属性 | 默认值 | 说明 |
|---|---|---|
| `Caption` | 空 | 窗口标题。空时用 `Application.Title` |
| `Title` | 空 | 主说明，正文上面那一行，用主题的标题字号、粗体、强调色 |
| `Text` | 空 | 正文 |
| `ExpandedText` | 空 | 详细信息。非空时多一个「显示详细信息」按钮，点了展开、再点收起 |
| `ExpandButtonCaption` | 空 | 收起时按钮上的字；空时是「显示详细信息」 |
| `CollapseButtonCaption` | 空 | 展开时按钮上的字；空时用 `ExpandButtonCaption`，也空就是「隐藏详细信息」（同 LCL 4） |
| `FooterText` | 空 | 页脚，画在一条分隔线下面 |
| `VerificationText` | 空 | 复选框的文字（「不再提示」之类）。非空时才有复选框；勾没勾在 `Flags` 的 `tfVerificationFlagChecked` 里 |
| `MainIcon` | `tdiInformation` | 主图标：圆底加符号，颜色取主题的状态色（`--info`、`--warning`、`--danger`，盾牌用 `--success`），符号用对应的 `--on-*`。显示自定义图标时不用它 |
| `FooterIcon` | `tdiNone` | 页脚前的小图标，同上 |
| `Images` | 空 | 自定义图标所在的图片列表（`TCustomImageList`：`TImageList`、`TTyVirtualImageList` 都行），主图标和页脚图标共用 |
| `CustomMainIconName` | 空 | 用 `Images` 里哪个图标代替 `MainIcon`，按名字找（列表要有名字，比如 `TTyVirtualImageList`）；列表重新排过序也还是那个图标。名字找不到时退回 `CustomMainIconIndex`。对象检查器里这几个属性都是带图的下拉列表 |
| `CustomMainIconIndex` | `-1` | 同上，按序号；`-1` 是不用。设了名字时写进窗体文件的是名字 |
| `CustomFooterIconName`、`CustomFooterIconIndex` | 空、`-1` | 同上，代替 `FooterIcon` |
| `CommonButtons` | `[tcbOk, tcbCancel]` | 标准按钮。顺序和消息框一样，从右往左是 是、否、确定、重试、取消、关闭 |
| `DefaultButton` | `tcbOk` | 默认按钮（按回车就是它，打开时焦点也在它上面），在 `CommonButtons` 里才算 |
| `Buttons` | 空 | 自己的按钮：`Caption`、`ModalResult`（新加的一项是 100 加序号，避开 `mrNone`..`mrClose`）、`Default`、`Enabled`、`CommandLinkHint`。放在按钮栏最右边，排在标准按钮前面；有 `tfUseCommandLinks` 时变成正文下面的命令链接 |
| `RadioButtons` | 空 | 单选项：`Caption`、`Default`（打开时选中它）、`Enabled`。`ModalResult` 用来区分是哪一项 |
| `ProgressBar` | | `Min`（0）、`Max`（100）、`Position`（0）；`State`（`pbsNormal`）是进度条的状态，`pbsError` 出错（红）、`pbsPaused` 暂停（黄），同 [TTyProgressBar](progressbar.md) 的 `State`；`MarqueeSpeed`（0）是跑马灯每走一步隔多少毫秒，0 就用进度条自己的速度（`MarqueeInterval` 的默认值 10）。`tfShowProgressBar` 或 `tfShowMarqueeProgressBar` 时显示 |
| `Flags` | `[tfAllowDialogCancellation]` | 见下 |

自己的按钮里有一项 `Default` 为 `True` 时，它就是默认按钮，`DefaultButton` 不再管用。一个集合里只能有一项是默认，设了这一项，原来那一项就不是了。

### Flags

| 选项 | 效果 |
|---|---|
| `tfAllowDialogCancellation` | 按 Esc 或点标题栏的关闭按钮等于点「取消」（`ModalResult` 是 `mrCancel`，同样先问 `OnButtonClicked`）。没有这一项、也没有「取消」按钮时，标题栏上没有关闭按钮，Esc 不起作用 |
| `tfUseCommandLinks` | `Buttons` 显示成命令链接：左边一个箭头，标题在上，`CommandLinkHint` 小一号、用提示色写在下面，按需要折行 |
| `tfUseCommandLinksNoIcon` | 同上，不画箭头 |
| `tfEnableHyperlinks` | `Text`、`ExpandedText`、`FooterText` 里的 `<a href="...">...</a>` 显示成链接，点了 `URL` 是那个地址，然后触发 `OnHyperlinkClicked`。不会自动打开网址，要打开就在事件里调 `OpenURL(TaskDialog1.URL)`。没有这一项时，标签按原样显示 |
| `tfExpandedByDefault` | 打开时就展开详细信息 |
| `tfExpandFooterArea` | 详细信息显示在页脚下面，而不是正文下面 |
| `tfVerificationFlagChecked` | 复选框打开时勾上；关闭后表示用户有没有勾 |
| `tfShowProgressBar` | 显示进度条 |
| `tfShowMarqueeProgressBar` | 显示跑马灯进度条（不知道还要多久时用），就是 `Style = pbstMarquee` 的 `TTyProgressBar`，速度看 `ProgressBar.MarqueeSpeed`。和上一项同时有时，以这一项为准 |
| `tfUseHiconMain` | 主图标显示 `Images` 里选的那个（`CustomMainIconName` / `CustomMainIconIndex`）。设这两个属性时自动加上、清掉时自动去掉；自己从 `Flags` 里拿掉，就又显示 `MainIcon` |
| `tfUseHiconFooter` | 同上，页脚图标 |
| `tfCallbackTimer` | 大约每 200 毫秒触发一次 `OnTimer` |
| `tfNoDefaultRadioButton` | 打开时一个单选项都不选 |
| `tfPositionRelativeToWindow` | 在 `TTyTaskDialog` 所在的窗体上居中；没有这一项时在屏幕上居中 |
| `tfCanBeMinimized` | 标题栏上多一个最小化按钮 |
| `tfRtlLayout` | 从右到左排：图标在右，文字靠右 |

LCL 的这几项在这里没有作用：`tfForceNonNative`、`tfEmulateClassicStyle`（它本来就不是系统对话框，也总是跟着主题）；LCL 4 才有的 `tfNoSetForeGround`、`tfSizeToContent`（窗口总是按内容定大小）、`tfQuery` 一类（没有输入框）。

## 运行时

| 成员 | 说明 |
|---|---|
| `Execute: Boolean` | 显示并等用户关掉。对话框显示过就返回 `True`，按哪个按钮关的看 `ModalResult`。和 LCL、VCL 一样，点「取消」也返回 `True` |
| `ModalResult` | 关掉对话框的按钮的结果；Esc 和标题栏关闭按钮是 `mrCancel` |
| `Button` | 关掉对话框的那个自己的按钮；标准按钮是 `nil` |
| `RadioButton` | 选中的单选项，没有选中的是 `nil` |
| `Expanded` | 详细信息是否展开 |
| `URL` | 最后点的链接地址 |
| `Form`、`Handle` | 对话框打开期间的窗体和窗口句柄，其余时候是 `nil` 和 0 |
| `BuildForm` | 只建窗体不显示，调用方负责释放；`OnDialogConstructed` 这时已经触发 |

对话框开着的时候改 `Title`、`Text`、`ExpandedText`、`FooterText`、`ProgressBar.Position`（以及 `Min`、`Max`、`State`、`MarqueeSpeed`），或者某一项的 `Caption`、`Enabled`，窗口马上跟着变，高度不够会自己长高。开着时换自定义图标（或清掉、或图片列表变了），已经显示的图标马上换。

## 事件

| 事件 | 时机 |
|---|---|
| `OnButtonClicked(Sender, ModalResult, var CanClose)` | 点了任何一个按钮（包括命令链接，以及 Esc 和标题栏关闭按钮所代表的「取消」）。触发时 `ModalResult`、`Button` 已经是这次的值。把 `CanClose` 设为 `False`，对话框就不关 |
| `OnRadioButtonClicked` | 选中了另一个单选项，`RadioButton` 已经是新的那项 |
| `OnVerificationClicked` | 复选框勾上或去掉，`Flags` 里的 `tfVerificationFlagChecked` 已经是新的状态 |
| `OnExpanded` | 详细信息展开或收起之后，看 `Expanded` |
| `OnHyperlinkClicked` | 点了链接（`tfEnableHyperlinks`），看 `URL` |
| `OnTimer(Sender, TickCount, var Reset)` | `tfCallbackTimer` 时大约每 200 毫秒一次。`TickCount` 是从对话框显示（或上次 `Reset`）起的毫秒数；在这里设 `ProgressBar.Position` 进度条就会跟着走。设 `Reset := True` 从零重新计 |
| `OnDialogConstructed` | 窗体和里面的控件建好、还没显示 |
| `OnDialogCreated` | 窗口已经建好、马上显示（这时 `Handle` 可用） |
| `OnDialogDestroyed` | 显示过的对话框窗体释放时（`Execute` 关掉对话框后；自己用 `BuildForm` 显示的，释放窗体时）。和 `OnDialogCreated` 成对，没显示过的窗体两个都不触发 |

```pascal
// 进度对话框：每 200 毫秒推进一次，做完自己关
procedure TForm1.TaskDialog1Timer(Sender: TObject; TickCount: Cardinal; var Reset: Boolean);
begin
  TaskDialog1.ProgressBar.Position := Worker.PercentDone;
  if Worker.Done then
    TaskDialog1.Form.ClickButton(mrOK, nil);
end;
```

`Form.ClickButton` 和点一下那个按钮一样：先问 `OnButtonClicked`，再关。

## 外观

- 主说明用 `color: var(--accent); font-size: var(--font-size-title); font-weight: var(--font-weight-bold)`，皮肤改这几个令牌就能改它。
- 图标的底色和符号色用状态色令牌（`--info`/`--on-info`、`--warning`/`--on-warning`、`--danger`/`--on-danger`、`--success`/`--on-success`），和 [TTyAlert](alert.md) 一样。
- 自定义图标不加底色：图片保持原来的颜色；图标字体里的字形用正文的文字颜色画。
- 「显示详细信息」按钮是平的按钮，文字前面一个箭头，收起时朝下，展开时朝上。
- 进度条出错、暂停时的颜色是进度条的令牌 `--progress-error`、`--progress-paused`（主题没写就用 `--danger`、`--warning`），见 [TTyProgressBar](progressbar.md)。
- 命令链接是平的按钮（`TyButton` 的 `ghost` 样式），鼠标移上去才有底色；说明文字用 `TyTextHint` 的颜色。
- 按钮栏、单选项、复选框、进度条、分隔线都是库里现成的控件，跟着各自的主题规则。

任务对话框自己没有新增主题键和令牌。
