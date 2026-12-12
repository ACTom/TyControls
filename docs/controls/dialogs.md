# 对话框子系统（Dialogs）

## 1. 概述

TyControls 对话框子系统提供一套**自绘、主题化、模态**的对话框解决方案，单元为 `tyControls.Dialogs`。

核心设计原则：

- **自绘**：对话框继承自 `TTyDialog`（`TTyForm` 的子类），外观完全由 `.tycss` 主题驱动，无系统边框。
- **主题化**：背景色、按钮样式、标题高度等均取自 `TTyStyleController` 令牌，不硬编码任何颜色。
- **模态**：所有对话框以 `ShowModal` 方式调用，返回 `TModalResult`。
- **双层 API**：`Ty`-前缀全局函数是**主要 API**（仿照 LCL `MessageDlg`/`ShowMessage`，一行调用）；`TTyMessage` 非可视组件是**设计期辅助**（在对象检视器中配置后一行 `Execute`）。

---

## 2. 单元与安装

| 项目 | 值 |
|------|-----|
| 单元 | `tyControls.Dialogs` |
| 组件面板页 | **TyControls Dialogs** |
| 组件 | `TTyMessage`（非可视） |

```pascal
uses tyControls.Dialogs;
```

> **注意**：`TyMessage` 全局函数（`TyShowMessage`、`TyMessageDlg` 等）仅需 `uses tyControls.Dialogs`，无需在窗体上放置任何组件。`TTyMessage` 组件是可选的设计期辅助。

### 关于对话框 · `TTyAboutDialog`

在 IDE 中配置 `TTyAboutDialog`，由菜单或按钮调用 `Execute`。运行时也可以引用 `tyControls.Dialogs.About`，用 `TyShowAbout` 直接打开。简版只需要应用名和版本。

```pascal
TyShowAbout('', 'My App', '1.2.0', '', '', '', '');
```

内容较多时，通过 `TTyAboutInfo` 传入。

```pascal
Info := Default(TTyAboutInfo); // Info 的类型为 TTyAboutInfo
Info.AppName := 'My App';
Info.Version := '1.2.0';
Info.Developer := 'My Company';
Info.Homepage := 'https://example.org';
Info.ReleaseNotes := 'Added export presets.';
TyShowAbout('', Info);
```

对话框是一页沿中轴排列的内容。没填的字段不出现，也不留空位：

| 字段 | 位置 |
|---|---|
| `AppIcon` | 顶部的图标。不填时用 `Application.Icon`；两者都没有就不留图标位。 |
| `AppName` | 图标下方的大号名称。不填时用窗口标题。 |
| `Developer` | 名称下方，弱化颜色。 |
| `Version`、`Build` | 一个胶囊标签，例如「版本 1.2.0 · 构建 42」。`Version` 已经以「Version」或「版本」开头时不再重复。胶囊最宽与正文同宽，放不下时末尾显示「…」，鼠标停在上面可以看到完整的版本号。 |
| `Description` | 居中的正文，自动换行。 |
| `Homepage`、`SupportURL`、`IssueURL` | 第一组列表：「官网」「技术支持」「反馈问题」。行尾显示网址，点击后用系统浏览器打开。没写协议的网址（如 `www.example.com`）按 `https://` 打开，邮箱地址（含 `@`、不含 `/`）按 `mailto:` 打开；已写协议的原样打开。 |
| `ReleaseNotes`、`Credits`、`LicenseText` | 第二组列表：「发行说明」「致谢」「许可证」。点击后在同一窗口里打开这段文字。 |
| `License` | 有 `LicenseText` 时显示在「许可证」一行的末尾；没有时接在页脚的版权后面。 |
| `Copyright` | 页脚。 |

- 长文本页面顶部有「‹ 返回」链接和页面标题，下面的文字只读，可以滚动、选中和复制。
- Tab 在各行和「关闭」之间移动，Enter 或空格打开当前行。
- 读屏软件把每一行读作按钮，名称是这一行的标题，行尾的网址或许可证名称作为说明。
- 打开长文本页面后焦点仍在「关闭」上，方向键、Page Up / Page Down 和 Home / End 滚动文字；按 Tab 可以移到「返回」和文字上。
- 在长文本页面里，点「返回」、按 Backspace 或 Alt+← 回到主页，焦点回到刚才那一行。
- Esc 随时关闭对话框。
- 窗口高度跟着内容走。只有内容高过屏幕时正文才滚动，按钮栏始终在滚动区外。
- 对话框继承应用主题。正文用 `--surface` 做底（标题栏保持自己的颜色），按钮栏上方有一条 `--border` 细线，「返回」是 `--accent` 色。主题可以用 `--about-title-size`（名称字号）、`--about-icon-size`（图标边长，默认 64px）和 `--about-width`（内容宽度，默认 420px，窗口两侧另有边距）调整，见 [tycss 参考](../tycss-reference.md) §3.12。

[经典对话框示例](../../examples/classic/dialogs/tydialogs.lpi)展示了简版和带详情的版本。

---

## 3. TTyDialog — 自定义对话框基类

`TTyDialog` 是所有自绘模态对话框的**基类**，本身也可在运行期直接实例化以构建简单的自定义对话框。

### 3.1 特性

- 出生无边框（继承自 `TTyForm`，`BorderStyle = bsNone`）
- 标题栏仅含**关闭按钮**（`BorderIcons = [biSystemMenu]`）
- 不可缩放（`Resizable = False`）
- 居中于主窗体（`Position = poMainFormCenter`）
- 内置 Enter / Esc 键响应：Enter 触发默认按钮，Esc 触发取消按钮

### 3.2 按钮栏

底部有一个 44px 高的透明按钮条（`TTyPanel`，`Align = alBottom`）。调用 `AddButton` 后，按钮从右向左自动排列（索引 0 为最右侧的主按钮）。

```pascal
function AddButton(
  const ACaption: string;
  AResult: TModalResult;
  ADefault: Boolean = False;
  ACancel:  Boolean = False
): TTyButton;
```

- `ADefault = True`：Enter 键触发此按钮
- `ACancel = True`：Esc 键（或 `CancelDialog`）触发此按钮

### 3.2.1 Tab 顺序与起始焦点

- **按钮条永远排在 Tab 顺序最后。** 不管内容控件是在 `AddButton` 之前、之间还是之后放进对话框的，Tab 都先走内容、再走按钮。用 `TTyDialog` 自己搭对话框时不需要为此做任何事。
- **对话框打开时，焦点落在内容里的第一个 Tab 停靠点**——这是 LCL 对没有指定 `ActiveControl` 的窗体的规则。只有按钮的对话框（消息框、关于、进度）落在默认按钮上。
- **想从别的控件开始，就在显示之前设 `ActiveControl`。** 内置对话框里这样做的有：打开 / 保存（文件名框）、选择文件夹（树）、取色器（十六进制框）、查找 / 替换（查找内容，每次显示都如此，并选中全部文字）。
- 焦点落到 `TTyEdit` 上时它的文字会被选中（`AutoSelect`），所以输入框的默认值可以直接打字覆盖。

> 3.0.4 及更早的版本里，按钮条排在 Tab 顺序的最前面，所有带按钮条的对话框打开时焦点都在第一个按钮上（#243，3.0.5 修复）。

### 3.3 内容区与自动尺寸

```pascal
function ContentRect: TRect;
// 返回内容区矩形（标题栏以下、按钮条以上）

procedure AutoSizeToContent(AContentW, AContentH: Integer);
// 依据内容尺寸自动调整对话框大小，同时保证按钮条能容纳全部按钮
```

**宽度跟着内容走（#248，3.0.5）。** 库里的对话框是手工排版的：数字是 96 PPI 下的设计值，用到的地方过一次 `Px`。其中「里面的字有多长」取决于主题字号和翻译的那些宽度，现在按内容取，设计值只当下限：

| 对话框 | 按内容取宽度的地方 | 设计值（下限） |
|---|---|---|
| 打开 / 保存 | 「文件名」「文件类型」两个标签；视图下拉（按最长的视图名） | 64；120 |
| 查找 / 替换 | 两个标题共用的那一列（按较长的一个） | 96 |
| 颜色 | 通道字母；通道数字框（放得下任意三位数） | 14；56 |
| 字体 | 字号框（放得下任意三位数） | 74 |
| 树节点 / 列表分组 / 级联选项编辑器 | 右侧按钮列（按最宽的按钮） | 120 |

之前这些宽度是写死的，现代密度（`Density = tdModern`，`--font-size-base` 是 14 而不是 9）下文字会被截：「File name:」少了结尾，「Large icons」被省略号截断，颜色通道的 255 显示成 55。经典密度下除颜色对话框宽了 4 px（三位数在 56 px 的框里原本就差 1 px）之外，各对话框一个像素都没动。

派生自己的对话框时用同一套办法（都是 `protected`，返回设备像素，不要再过 `Px`）：

```pascal
function WidthToShow(AControl: TControl; ADesigned: Integer): Integer;
// 标签、按钮、复选框显示自己的文字所需的宽度，不小于设计值 ADesigned（96 PPI 的数）

function WidthForDigits(ABox: TTySpinEdit; ADigits, ADesigned: Integer): Integer;
// 数字框完整显示任意 ADigits 位数所需的宽度，不小于设计值
```

### 3.4 派生自定义对话框

```pascal
type
  TMyConfirmDlg = class(TTyDialog)
  public
    constructor CreateNew(AOwner: TComponent; Num: Integer = 0); override;
  end;

constructor TMyConfirmDlg.CreateNew(AOwner: TComponent; Num: Integer);
var lbl: TTyLabel;
begin
  inherited CreateNew(AOwner, Num);
  Caption := '请确认';
  lbl := TTyLabel.Create(Self);
  lbl.Parent := Self;
  lbl.Caption := '确定要删除所选项目吗？';
  lbl.SetBounds(16, TitleHeight + 12, 240, 24);
  AddButton('删除', mrOK,     True,  False);
  AddButton('取消', mrCancel, False, True);
  AutoSizeToContent(272, 40);
end;

// 调用：
var dlg: TMyConfirmDlg;
dlg := TMyConfirmDlg.CreateNew(Application);
if dlg.ShowModal = mrOK then
  DoDelete;
dlg.Free;
```

### 3.5 IDE 新建项

在 Lazarus IDE 中选择 **文件 > 新建…**，在 TyControls 分类下选择 **TyControls Dialog**，即可得到一个已继承自 `TTyDialog` 的窗体单元模板，标题栏和按钮栏已就绪，直接在内容区设计你的控件与按钮。

---

## 4. TyMessage — 全局函数（主要 API）

这组全局函数是调用消息对话框的**首选方式**，接口与 LCL 的 `MessageDlg`/`ShowMessage` 对齐，因此迁移成本极低。

### 4.1 对话框类型（`TMsgDlgType`）

复用 LCL 的 `TMsgDlgType`（来自 `Dialogs` 单元）：

| 枚举值 | 标题（已翻译） | 图标 |
|--------|--------------|------|
| `mtWarning` | Warning / 警告 | ! 橙色圆 |
| `mtError` | Error / 错误 | × 红色圆 |
| `mtConfirmation` | Confirm / 确认 | ? 蓝色圆 |
| `mtInformation` | Information / 信息 | i 蓝色圆 |
| `mtCustom` | （空，需传 ATitle） | 无图标 |

### 4.2 按钮集合（`TMsgDlgButtons`）

复用 LCL 的 `TMsgDlgButtons`（集合类型）与 `TMsgDlgBtn` 枚举：

`mbYes`、`mbNo`、`mbOK`、`mbCancel`、`mbAbort`、`mbRetry`、`mbIgnore`、`mbAll`、`mbNoToAll`、`mbYesToAll`、`mbHelp`、`mbClose`

按钮在对话框中按照固定顺序从右至左排列（Yes > YesToAll > No > NoToAll > All > OK > Retry > Ignore > Abort > Cancel > Close > Help）；传入空集合时自动退化为 `[mbOK]`。

默认按钮（按回车就是按它，对话框打开时焦点也在它上面）是最右边的那个，也就是上面顺序里排第一的。要换一个，用带 `ADefaultButton` 参数的重载，或 `TTyMessage.DefaultButton`（4.0，同 LCL / VCL `MessageDlg` 的 `DefaultButton`）。指定的按钮不在集合里就不管它，仍是最右边那个。按钮的位置不变，只是默认和焦点换了。

### 4.3 API

```pascal
// 纯提示：一个 OK 按钮，mtInformation 类型，不返回值
procedure TyShowMessage(const AMsg: string);

// 标准消息对话框，返回 TModalResult（mrYes / mrNo / mrOK / mrCancel / …）
function TyMessageDlg(
  const AMsg:   string;
  ADlgType:     TMsgDlgType;
  AButtons:     TMsgDlgButtons;
  AHelpCtx:     Longint = 0
): TModalResult;

// 同上，ADefaultButton 指定默认按钮（4.0）
function TyMessageDlg(
  const AMsg:     string;
  ADlgType:       TMsgDlgType;
  AButtons:       TMsgDlgButtons;
  AHelpCtx:       Longint;
  ADefaultButton: TMsgDlgBtn
): TModalResult;

// 同上，但指定弹出位置（左上角坐标）；也有带 ADefaultButton 的重载
function TyMessageDlgPos(
  const AMsg:   string;
  ADlgType:     TMsgDlgType;
  AButtons:     TMsgDlgButtons;
  AHelpCtx:     Longint;
  X, Y:         Integer
): TModalResult;
```

`TyBuildMessageDialog` 也有带 `ADefaultButton` 的重载，只建不显示。

### 4.4 代码示例

```pascal
uses tyControls.Dialogs;

// 简单提示
TyShowMessage('保存成功。');

// 确认删除
if TyMessageDlg('确定要删除所选文件吗？', mtConfirmation, [mbYes, mbNo]) = mrYes then
  DeleteFile(FileName);

// 错误提示
TyMessageDlg('无法连接到服务器。', mtError, [mbOK]);

// 警告（含帮助上下文）
TyMessageDlg('磁盘空间不足。', mtWarning, [mbOK], 1001);

// 指定位置
TyMessageDlgPos('操作已完成。', mtInformation, [mbOK], 0, 200, 150);

// 危险操作：默认按钮放在「否」上，误按回车不会删
if TyMessageDlg('确定要删除整个文件夹吗？', mtWarning, [mbYes, mbNo], 0, mbNo) = mrYes then
  DeleteFolder;
```

---

## 5. TTyMessage — 设计期组件

`TTyMessage` 是一个**非可视组件**（`TComponent` 后裔），在设计器组件面板的 **TyControls Dialogs** 页可以找到它。它将 `TyMessageDlg` 的常用参数封装为 published 属性，便于在对象检视器中配置、在代码中一行调用。

### 5.1 Published 属性

| 属性 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `Title` | `string` | `''` | 对话框标题；非空时覆盖类型自动标题 |
| `Msg` | `TCaption` | `''` | 消息正文 |
| `DlgType` | `TMsgDlgType` | `mtInformation` | 对话框语义类型（影响标题和图标） |
| `Buttons` | `TMsgDlgButtons` | `[mbOK]` | 按钮集合 |
| `DefaultButton` | `TMsgDlgBtn` | 随 `Buttons` | 默认按钮，对话框打开时焦点也在它上面（4.0）。没设过时，读出来的是对话框自己会选的那个（最右边的按钮），跟着 `Buttons` 变，也不写进窗体文件；设过以后才写。设的按钮不在 `Buttons` 里就不管它。 |

### 5.2 方法

```pascal
function Execute: TModalResult;
function BuildForm: TTyDialog;
```

`Execute` 构建并模态显示对话框，返回 `TModalResult`。对话框显示后自动释放。`Buttons` 为空时退化为 `[mbOK]`。`BuildForm` 只建不显示（4.0），调用方负责释放。

### 5.3 使用示例

在窗体上放置一个 `TTyMessage`，在对象检视器中设置：

```
DlgType = mtConfirmation
Buttons = [mbYes, mbNo]
Msg     = 确定要退出吗？
```

在代码中：

```pascal
if MsgConfirmExit.Execute = mrYes then
  Close;
```

---

## 6. 国际化（i18n）

消息对话框的**按钮标题**（"确定"/"取消"/"是"/"否" 等）和**对话框类型标题**（"警告"/"错误"/"确认"/"信息"）均为 `resourcestring`，位于 `tyControls.StrConsts` 单元，对应 zh_CN 词条在 `languages/tycontrols.strconsts.zh_CN.po`。

切换语言后（如通过 `LCLTranslator.SetDefaultLang('zh_CN')`），按钮文字自动随之更新，无需修改控件代码。

---

## 7. 注意事项

- 对话框本身不含 `TTyStyleController`；当其 `Controller` 未设置时，自动回退到库全局的默认控制器 `TyDefaultController`（`tyControls.Controller` 中惰性创建的全局单例）获取主题，从而与应用其余部分保持一致的视觉风格。
- 内容区控件**直接放在窗体上**（`Parent := <对话框>`，如 §3.4 示例中的 `lbl.Parent := Self`），位于标题栏之下、底部按钮条之上——可用区域由 `ContentRect` 给出。通过 IDE 模板创建时会自动落在这一区域内。
- 消息图标颜色（错误/警告/信息）在 S1 版本中使用语义固定色；后续版本将引入 `--error`/`--warning`/`--info` 主题令牌以实现完全主题驱动的图标色。
- S1 消息对话框使用固定内容尺寸（消息标签约 260×40，`AutoSizeToContent(320, 56)`），过长或多行的消息文本可能被裁剪；自动文字量度与动态尺寸调整将在 S2 版本中跟进。

---

## 8. 输入类对话框（S2）

S2 阶段新增一组**输入类**对话框，均位于 `tyControls.Dialogs` 单元（文件夹选择器另在 `tyControls.Dialogs.SelectPath`）。每个对话框都有对应的全局函数（主要 API）和非可视设计期组件（位于 **TyControls Dialogs** 组件面板页）。

### 8.1 TyInputDialog — 单行文本输入

`TTyInputDialog` / 全局函数 `TyInputQuery` 与 `TyInputBox`：弹出一个带单行文本框的模态对话框，用于获取用户输入的单行字符串。

```pascal
uses tyControls.Dialogs;

// 方式一：query 风格，in-place 修改 value，返回是否点击"确定"
var s: string;
s := '初始值';
if TyInputQuery('重命名', '请输入新名称：', s) then
  Rename(OldName, s);

// 方式二：box 风格，直接返回输入值（取消时返回 default）
var name: string;
name := TyInputBox('新建项目', '项目名称：', 'Untitled');
```

设计期：在窗体上放置 `TTyInputDialog`，在对象检视器中设置 `Caption`、`Prompt`、`Value`，代码中调用 `Execute: Boolean`。

### 8.2 TyPasswordDialog — 掩码密码输入

`TTyPasswordDialog` / 全局函数 `TyPasswordBox` 与 `TyPasswordQuery`：带掩码字符（默认 `●`）的密码输入对话框，输入内容不可见。

```pascal
uses tyControls.Dialogs;

// 方式一：返回输入的密码字符串（取消时返回空字符串）
var pwd: string;
pwd := TyPasswordBox('登录', '请输入密码：');
if pwd <> '' then
  Login(User, pwd);

// 方式二：query 风格，返回是否点击"确定"
var pwd: string;
pwd := '';
if TyPasswordQuery('修改密码', '请输入新密码：', pwd) then
  ChangePassword(pwd);
```

### 8.3 TyTextDialog — 多行文本输入（可缩放）

`TTyTextDialog` / 全局函数 `TyTextQuery`：可缩放的多行文本输入对话框（基于 `TTyMemo`），适用于备注、描述等较长文本。

> **注意：返回值末尾携带一个换行符**（`LineEnding`）——这与 `TTyMemo.Text` / `TStrings.Text` 的 LCL 语义一致；往返读取结果稳定，不会累积叠加。如果调用方需要去掉末尾换行，自行 `TrimRight` 一次即可。

```pascal
uses tyControls.Dialogs;

var note: string;
note := '';
if TyTextQuery('编辑备注', '请输入备注内容：', note) then
begin
  // note 末尾含一个 LineEnding，按需裁剪：
  note := TrimRight(note);
  SaveNote(note);
end;
```

### 8.4 TySelectValueDialog — 列表单选

`TTySelectValueDialog` / 全局函数 `TySelectValue`：从 `TStrings` 列表中单选一项，双击直接确认。返回所选条目的索引（`items[index]` 即选中值）。

```pascal
uses tyControls.Dialogs;

var
  items: TStringList;
  idx: Integer;
begin
  items := TStringList.Create;
  try
    items.Add('选项 A');
    items.Add('选项 B');
    items.Add('选项 C');
    idx := 0; // 初始选中
    if TySelectValue('请选择', '选择一个选项：', items, idx) then
      ShowMessage('你选择了：' + items[idx]);
  finally
    items.Free;
  end;
end;
```

### 8.5 TySelectPathDialog — 文件夹选择器（可缩放）

`TTySelectPathDialog` / 全局函数 `TySelectDirectory`（位于 `tyControls.Dialogs.SelectPath`）：懒加载目录树，仅显示目录、支持"新建文件夹"按钮，对话框可拖拽边框缩放。
盘在树里显示成 `C:`，和文件对话框的目录树一样（#250，3.0.5；之前显示的是整个路径 `C:\`）；选中它得到的路径仍然是 `C:\`。

```pascal
uses tyControls.Dialogs.SelectPath;

var dir: string;
dir := '';
if TySelectDirectory('选择输出目录', 'C:\Users', dir) then
  OutputDir := dir;
```

没有指定 `Root` 时,树的顶层先是用户的常用文件夹(桌面、文档、下载、图片、音乐、视频;Linux 和 macOS 上前面多一个「主目录」),
然后才是各个盘 —— 和文件对话框用同样的名字、同样的图标(4.0;之前只有盘符)。常用文件夹里面的文件夹显示在它下面,
而不是盘符底下那条长路径上。窗体的 `TopPlaces` 是虚方法,后代可以换成自己的位置。

**组件 `TTySelectPathDialog`**:`Caption`、`Root`、`Directory`(进出两用:先设好就预选,确定后是选中的文件夹),外加和 LCL `TSelectDirectoryDialog` 一样的 `Options: TOpenOptions`(默认 `[]`)和 `OnHelpClicked`。`ShowHidden`(默认 `True`,4.0 新增)决定目录树列不列出隐藏的文件夹;设为 `False` 就不列,[TTyDirectoryEdit](directoryedit.md) 的 `ShowHidden` 用的就是它。`BuildForm` 返回 `Execute` 要显示的窗体(不显示,调用方释放)。

`Options` 里 LCL 的 25 个选项:

| 类别 | 选项 | 效果 / 原因 |
|---|---|---|
| 起作用 | `ofPathMustExist` | 路径框里输入的文件夹,上一级不存在就报错、不关。 |
| | `ofFileMustExist` | 输入的文件夹本身不存在就报错、不关(LCL 选文件夹时也是这么理解的)。 |
| | `ofCreatePrompt` | 输入的文件夹不存在,问要不要创建;选「是」就建好并返回它。 |
| | `ofNoReadOnlyReturn` | 选中的文件夹不可写就报错、不关。 |
| | `ofShowHelp` | 按钮栏多一个「帮助」,点了触发 `OnHelpClicked`。 |
| | `ofNoResolveLinks` | 没有它时,确定后 `Directory` 里的符号链接换成实际路径(同 LCL;只在 Linux / macOS 上有区别)。 |
| | `ofForceShowHidden` | 列出隐藏的文件夹,`ShowHidden` 为 `False` 时也列。 |
| | `ofAllowMultiSelect` | 目录树可以选多个文件夹(Ctrl / Shift + 点击),确定后都在 `Files` 里(4.0)。 |
| 不起作用 | `ofEnableSizing`、`ofViewDetail` | 总能缩放;没有别的视图。 |
| | `ofReadOnly`、`ofHideReadOnly`、`ofNoValidate`、`ofShareAware`、`ofNoTestFileCreate`、`ofNoNetworkButton`、`ofNoLongNames`、`ofOldStyleDialog`、`ofNoDereferenceLinks`、`ofDontAddToRecent` | Windows 文件对话框的遗留,见 [文件对话框](filedialog.md#options)。 |
| 不适用 | `ofNoChangeDir` | 这个对话框没有 `InitialDir`,`Directory` 本来就是进出两用。 |
| | `ofOverwritePrompt` | 选文件夹不会覆盖什么。 |
| | `ofExtensionDifferent` | 文件夹没有扩展名。 |
| | `ofAutoPreview` | 没有预览窗格。 |
| | `ofEnableIncludeNotify` | LCL 自己也没用。 |

**选多个文件夹(4.0)**:`Options` 带 `ofAllowMultiSelect` 时,确定后 `Files: TStrings`(只读)按树里的顺序列出选中的
每个文件夹,和 LCL `TSelectDirectoryDialog.Files` 一样;只选了一个(或不带这个选项)时 `Files` 里就是 `Directory`
那一个。`Directory` 仍是焦点所在的那个文件夹。`ofNoReadOnlyReturn` 对每个都查,链接也都按 `ofNoResolveLinks` 处理。
对应 VCL `TFileOpenDialog` 的 `fdoPickFolders` 加多选。窗体上同样有 `Files`,自己用 `BuildForm` 显示窗体的,
确定后调组件的 `TakeResult(窗体)` 取结果。

没有 `ofPathMustExist` / `ofFileMustExist` / `ofCreatePrompt` 时,路径框里输入一个不存在的文件夹再点确定,返回的仍是树上选中的文件夹,和 3.0 一样。判断由纯函数 `TySelectPathCheck` 做。这些检查都在 `OnCanClose` 之前:没通过就不问 `OnCanClose`,通过了才问,它答应了对话框就一定关,和文件对话框一样。

路径框里输入的相对路径(比如只输一个名字 `新项目`,或 `..\其它`)按**树上选中的文件夹**展开,和 Windows 的选文件夹对话框一样:路径框本来显示的就是选中文件夹的完整路径,在它上面输入一个名字,意思就是「在这里面」。不会按程序的当前目录展开——带 `ofCreatePrompt` 时文件夹也就建在选中的文件夹里,不会建到程序运行的目录。树上什么都没选时相对路径无从展开:带上面三个选项之一时报错、不关;都不带时照旧返回树上的选择(也就是空)。

**从 3.0 升级:** 在 Linux / macOS 上,`Execute` 返回的 `Directory` 里的符号链接现在换成了实际路径(照 LCL `TSelectDirectoryDialog`,`Options` 不带 `ofNoResolveLinks` 时就这么做,而 `Options` 默认是空的)。3.0 原样返回用户选的路径:用户选了 `~/proj`,而它是指向 `/data/proj` 的链接,3.0 给 `~/proj`,4.0 给 `/data/proj`。程序要保留链接本身(比如把路径存进配置、下次还按链接打开),给 `Options` 加上 `ofNoResolveLinks`。Windows 上没有区别。只影响组件 `TTySelectPathDialog`;全局函数 `TySelectDirectory` 不解析,和 3.0 一样。

### 8.6 非可视设计期组件

以下 5 个非可视组件位于 **TyControls Dialogs** 组件面板页，每个组件均封装了对应对话框的 published 属性，代码中一行 `Execute` 即可显示：

| 组件 | 对应全局函数 | `Execute` 返回值 |
|------|------------|----------------|
| `TTyInputDialog` | `TyInputQuery` | `Boolean`（`True` = 确定） |
| `TTyPasswordDialog` | `TyPasswordQuery` | `Boolean` |
| `TTyTextDialog` | `TyTextQuery` | `Boolean` |
| `TTySelectValueDialog` | `TySelectValue` | `Boolean` |
| `TTySelectPathDialog` | `TySelectDirectory` | `Boolean` |

```pascal
// 示例：设计器中放置 TTyInputDialog，命名为 DlgRename
DlgRename.Caption := '重命名';
DlgRename.Prompt  := '请输入新名称：';
DlgRename.Value   := CurrentName;
if DlgRename.Execute then
  Rename(CurrentName, DlgRename.Value);
```

---

## 9. 拾取器对话框（S3）

S3 阶段新增**取色器**与**字体对话框**两个拾取器，取色器位于 `tyControls.Dialogs.Color`，字体对话框位于 `tyControls.Dialogs.Font`（设计期组件在 **TyControls Dialogs** 面板页）。

### 9.1 TyColorDialog — 取色器

弹出 HSV 色彩选择对话框，含色相条 + HSV 方块 + 常用色速取网格（[TTyColorGrid](colorgrid.md)，两行 32 色：16 色 VGA 基础色 + 常用色调 + 灰阶）+ RGB / CMYK / Hex 输入框 + Alpha 滑块，所有通道全双向同步：点色块与拖色相条一样，走同一条提交路径。

色相与饱和度是**取色器自己的状态**，不是每次都从 RGB 反推的：黑色与灰色本身没有色相（RGB→HSV 会按惯例给 0＝红），只有当颜色来自取色器**之外**（Hex / RGB / CMYK 输入框、色块、`Execute` 预置值）且反推出的值确实有意义时才回填。所以把明度拖到底再拖回来，色相不会跳成红色。

**全局函数**（主要 API）：

```pascal
// 原生 TTyColor（含 alpha），返回是否点击"确定"
function TySelectColor(const ACaption: string; var AColor: TTyColor): Boolean;

// LCL TColor + 独立 Alpha 字节，返回是否点击"确定"
function TySelectColor(const ACaption: string; var AColor: TColor; var AAlpha: Byte): Boolean;
```

```pascal
uses tyControls.Dialogs.Color;

// 原生 TTyColor 用法
var c: TTyColor;
c := TyRGBA(255, 128, 0, 255);
if TySelectColor('选择颜色', c) then
  MyControl.Color := c;

// LCL TColor + Alpha 用法
var col: TColor;
    alpha: Byte;
col   := clBlue;
alpha := 200;
if TySelectColor('选择颜色', col, alpha) then
begin
  MyControl.Color := col;
  MyControl.Alpha := alpha;
end;
```

**设计期组件 `TTyColorDialog`**：`Color: TTyColor`（原生）/ `LCLColor: TColor` / `Alpha: Byte` 三者互为视图；调用 `Execute: Boolean` 显示对话框。

```pascal
// 在窗体上放置 TTyColorDialog，命名为 DlgColor
DlgColor.Color := MyShape.FillColor;
if DlgColor.Execute then
  MyShape.FillColor := DlgColor.Color;
```

和 LCL `TColorDialog` 一样还有 `Options: TColorDialogOptions`（默认 `[cdFullOpen]`）和 `CustomColors: TStrings`；`BuildForm` 返回 `Execute` 要显示的窗体（不显示，调用方释放）。

| 选项 | 类别 | 效果 / 原因 |
|---|---|---|
| `cdPreventFullOpen` | 起作用 | 不许自己调颜色：HSV 方块、色相条、Hex / RGB / CMYK / Alpha 输入框和「添加到自定义颜色」都禁用，只能点色块。 |
| `cdFullOpen` | 不起作用 | 这个取色器没有收起的状态，总是展开的。 |
| `cdSolidColor`、`cdAnyColor` | 不起作用 | Windows 256 色模式下怎么显示基本色。 |
| `cdShowHelp` | 不起作用 | LCL 的 `TColorDialog` 没有帮助事件，帮助按钮没事可做。 |

**`CustomColors`** 的格式和 LCL 一样，一行一个 `ColorA=FFFFFF` … `ColorP=…`，值是十六进制的 `TColor`（`FF0000` 是蓝色）。默认是空的，空着时对话框和以前一模一样；有条目时，在基本颜色和预览之间多一行 16 格的「自定义颜色」（没给的格子是白色）和一个「添加到自定义颜色」按钮，按钮把当前颜色放进下一格。点确定后，给过的格子和新加的格子写回 `CustomColors`（`Values['ColorX']`），其余条目不动；`ColorQ` 之后的条目（LCL 默认列表里有）不显示，也原样保留。要让用户从一排空格子开始存自己的颜色，给它 16 条 `ColorA=FFFFFF` … `ColorP=FFFFFF`。

```pascal
// 记住用户自己调的颜色，下次再用
DlgColor.CustomColors.Assign(FSavedCustomColors);
if DlgColor.Execute then
  FSavedCustomColors.Assign(DlgColor.CustomColors);
```

### 9.2 TyFontDialog — 字体对话框

弹出字体选择对话框，可设置字体族、字号、粗体/斜体/下划线/删除线、颜色（内嵌取色器），并实时预览效果；对话框可拖拽边框缩放。

**全局函数**（主要 API）：

```pascal
// 就地修改 AFont；用户点击"确定"返回 True，"取消"返回 False（AFont 保持不变）
function TyFontDialog(AFont: TFont): Boolean;
```

```pascal
uses tyControls.Dialogs.Font;

if TyFontDialog(MyEdit.Font) then
  MyEdit.Invalidate; // 字体已就地更新，刷新控件即可
```

**设计期组件 `TTyFontDialog`**：`Font: TFont` 属性保存当前字体；调用 `Execute: Boolean` 显示对话框（`True` = 确定，字体已修改）。

```pascal
// 在窗体上放置 TTyFontDialog，命名为 DlgFont
DlgFont.Font.Assign(Memo1.Font);
if DlgFont.Execute then
  Memo1.Font.Assign(DlgFont.Font);
```

和 LCL `TFontDialog` 一样还有：

| 属性 | 说明 |
|---|---|
| `Options: TFontDialogOptions` | 默认 `[fdEffects]`，见下表。 |
| `MinFontSize`、`MaxFontSize` | 带 `fdLimitSize` 时的字号范围，0 表示这一头不限。 |
| `PreviewText` | 预览条里的文字，空着用内置的示例。 |
| `OnApplyClicked` | 点了「应用」（`fdApplyButton`）。触发时 `Font` 已经是对话框里当前的选择。 |
| `BuildForm` | 返回 `Execute` 要显示的窗体（不显示，调用方释放）。 |

| 选项 | 类别 | 效果 / 原因 |
|---|---|---|
| `fdEffects` | 起作用 | 有它才显示下划线、删除线和颜色按钮；没有时三者隐藏，确定后字体原来的下划线、删除线、颜色不变。 |
| `fdFixedPitchOnly` | 起作用 | 只列等宽字体，判断方法和字体框的 `FixedPitchOnly` 一样（读系统的等宽标志，见 [TTyFontComboBox](fontcombobox.md#只列等宽字体)）。 |
| `fdScalableOnly` | 起作用 | 不列点阵字体。只有 Windows 会把字体报成点阵（`Fixedsys`、`Terminal` 等）；GTK、Qt、Cocoa 下 LCL 不报点阵字体，列表不变。 |
| `fdLimitSize` | 起作用 | 字号只能在 `MinFontSize`..`MaxFontSize` 里选；原字号超出范围时显示并返回范围内最近的值。原字号是 0（用默认字号）时字号框显示 9：9 在范围内，用户不动就仍返回 0；9 不在范围内，就显示并返回范围内最近的值，不会返回范围外的 0。 |
| `fdNoFaceSel` | 起作用 | 打开时不选中字体族；用户不选就不改 `Font.Name`。 |
| `fdNoSizeSel` | 起作用 | 打开时字号框空着；用户不填就不改 `Font.Size`。 |
| `fdNoStyleSel` | 起作用 | 粗体、斜体复选框打开时是灰的（不确定）；用户不点就保留原样式。 |
| `fdApplyButton` | 起作用 | 按钮栏多一个「应用」：把当前选择写进 `Font`、触发 `OnApplyClicked`，对话框不关。 |
| `fdAnsiOnly`、`fdNoOEMFonts` | 不起作用 | Windows `ChooseFont` 的字符集过滤。 |
| `fdTrueTypeOnly` | 不起作用 | TrueType 是 Windows 的字体技术分类；GTK、Qt 下 LCL 报不出来，照做会把列表滤空。 |
| `fdNoSimulations`、`fdNoVectorFonts`、`fdWysiwyg` | 不起作用 | Windows GDI 的合成粗斜体、矢量字体、打印机字体。 |
| `fdShowHelp` | 不起作用 | LCL 的 `TFontDialog` 没有帮助事件。 |
| `fdForceFontExist` | 不适用 | 只能从列表里选字体族，没有手输字体名的框，选中的一定存在。 |

字体族列表和 [TTyFontComboBox](fontcombobox.md#6-注意事项) 一样不含 `@` 开头的竖排字体(Windows 自己的字体对话框也不列)。**从 3.0 升级:** 3.0 的字体对话框列出这些 `@` 字体,4.0 起不列;传进来的 `Font.Name` 是 `@` 字体时,列表不选中任何项,用户不选别的就原样返回。

> **注意**：两个组件均在 **TyControls Dialogs** 组件面板页可以找到。字体对话框的颜色选择器复用 `TTyColorDialog` 内核，保证视觉一致性。

---

## 10. 非模态对话框 — 查找 / 替换 / 进度（S4）

和上面的模态对话框不同，这几个是**非模态**的：用 `Show` 显示，显示后一直开着，工作靠事件推动。每个都是一个非可视组件，自己持有并反复使用同一个窗口。

### 查找 / 替换

```pascal
uses tyControls.Dialogs.Find;

// 只做一次，比如在 FormCreate 里：
FindDlg := TTyFindDialog.Create(Self);
FindDlg.OnFind := @DoFind;

procedure TForm1.DoFind(Sender: TObject);
var d: TTyFindDialog;
begin
  d := Sender as TTyFindDialog;
  // 按 d.Options（frMatchCase、frWholeWord、frDown……）在 Memo1 里找 d.FindText
end;

// 打开它（非模态，立即返回）：
FindDlg.Execute;
```

`TTyReplaceDialog` 多了 `ReplaceText` 和 `OnReplace`。**「替换」和「全部替换」都触发 `OnReplace`**，用 `frReplaceAll in d.Options` 区分。`Options` 默认 `[frDown]`（向下找）；`TTyReplaceDialog` 默认再加上 `frReplace`、`frReplaceAll`、`frHidePromptOnReplace`。

**`Options` 的 18 个选项**和 LCL 的 `TFindDialog` / `TReplaceDialog` 用法一样（`TFindOptions`）。窗口开着时改 `Options`，窗口跟着变（勾选、隐藏、禁用），已经输入的查找文字不动。

| 选项 | 效果 |
|---|---|
| `frDown` | 向下找；对话框里是「向上查找」复选框，勾上就去掉 `frDown`。 |
| `frMatchCase`、`frWholeWord` | 两个复选框的勾选状态，读回 `Options`。 |
| `frEntireScope` | 「整个范围」复选框的勾选状态，读回 `Options`。 |
| `frPromptOnReplace` | 替换对话框「替换前提示」复选框的勾选状态，读回 `Options`。 |
| `frFindNext`、`frReplace`、`frReplaceAll` | 输出：点的是哪个按钮（见上）。 |
| `frHideMatchCase`、`frHideWholeWord`、`frHideUpDown`、`frHideEntireScope`、`frHidePromptOnReplace` | 隐藏对应的复选框，下面的往上挪。 |
| `frDisableMatchCase`、`frDisableWholeWord`、`frDisableUpDown` | 对应的复选框变灰，不能改。 |
| `frShowHelp` | 按钮栏多一个「帮助」，点了触发 `OnHelpClicked`（`Sender` 是对话框组件）。 |
| `frButtonsAtBottom` | 不起作用：按钮本来就在底部的按钮栏。 |

「整个范围」和「替换前提示」跟 LCL 一样只是复选框：按范围搜、每次替换前问用户，由程序在 `OnFind` / `OnReplace` 里看这两位自己做。

#### 从 3.0 升级须知：查找 / 替换对话框会多出复选框

**凡是 3.0 窗体里放过的查找、替换对话框，升级后打开都会多出复选框**，窗体不用重新保存也一样：

- **「整个范围」**：查找、替换对话框都多这一个。它是 LCL 的 `frEntireScope`，不带 `frHideEntireScope` 就显示；3.0 没有这个复选框，也就没有哪个 3.0 窗体会带着 `frHideEntireScope`。
- **「替换前提示」**：替换对话框多这一个。4.0 的 `TTyReplaceDialog` 构造时照 LCL 带上 `frHidePromptOnReplace`，所以新放的不显示；但 3.0 的构造初值（`[frDown, frReplace, frReplaceAll]`）和声明的默认值（`[frDown]`）不同，设计器里放过的替换对话框都把 `Options` 整行写进了窗体，读窗体时这一行整个盖掉构造函数的初值，`frHidePromptOnReplace` 就没了。

这是照 LCL 的语义，代码不替旧窗体改。两个复选框都只是勾选状态（见上），程序不处理 `frEntireScope` / `frPromptOnReplace` 的话，把它们藏起来就是 3.0 的样子。在 `.lfm` 里给 `Options` 补上：

```
object FindDlg: TTyFindDialog
  Options = [frDown, frHideEntireScope]
end
object ReplaceDlg: TTyReplaceDialog
  Options = [frDown, frReplace, frReplaceAll, frHideEntireScope, frHidePromptOnReplace]
end
```

或在代码里（比如 `FormCreate`）：

```pascal
FindDlg.Options := FindDlg.Options + [frHideEntireScope];
ReplaceDlg.Options := ReplaceDlg.Options + [frHideEntireScope, frHidePromptOnReplace];
```

代码里新建的替换对话框本来就带 `frHidePromptOnReplace`，只多「整个范围」。另外，3.0.0 收下这 12 个选项却不理会（3.0 的后续修复版已经照 LCL 处理三个隐藏、三个禁用和 `frShowHelp`）；3.0 窗体里设过这些选项的，现在照选项生效。

> **注意**：这里的 `Position` 是 LCL 的 `TPosition` 摆放**策略**（`poScreenCenter`、`poDesigned`……），**不是** LCL `TFindDialog.Position` 那个 `TPoint` 窗口坐标。Ty 的非模态对话框按策略摆放自己，所以 LCL 查找 / 替换代码里 `Position := Point(x, y)` 这样的赋值要改。

### 进度

```pascal
uses tyControls.Dialogs.Progress;

Prog := TTyProgressDialog.Create(Self);
Prog.Caption := '处理中…';
Prog.Min := 0; Prog.Max := N; Prog.Cancelable := True;
Prog.OnCancel := @HandleCancel;   // 这里绝不能 Free Prog——只设个标志或调 Close
Prog.Show;
try
  for i := 0 to N - 1 do
  begin
    if Prog.Cancelled then Break;
    DoWork(i);
    Prog.SetProgress(i + 1, Format('第 %d 项，共 %d 项', [i + 1, N]));  // 重画并处理消息
  end;
finally
  Prog.Close;
end;
```

`SetProgress` 会处理消息循环，进度条才能重画、「取消」的点击才收得到。只有确定进度（没有来回滚动的不定进度条）。

---

## 11. 图标浏览器 — `TTyIconBrowserDialog` (S5)

一个内嵌图标包有两千来个字形,而对象查看器里的 `GlyphName` 下拉框会把它们**全部**列出来 ——
完整,但没人会在两千条字符串里滚动着找"保存"那个图标。这个对话框是拿来**看**的:
带搜索框的网格。

它**不绑定任何具体图标包**:它向 `TTyIconFont` 要 `GlyphNames`,所以手工映射的字体、内嵌包、
或者同时两个包,它都能浏览。

### 全局函数

```pascal
uses tyControls.Dialogs.IconBrowser;

var nm: string;
begin
  nm := CharImage1.GlyphName;               // 传入 = 预选(会滚动到可见位置)
  if TyBrowseIcons('', LucideIconFont1, nm) then
    CharImage1.GlyphName := nm;             // 传出 = 用户选中的
end;
```

`TyBrowseIcons` 取消时**不改动** `AGlyphName`,与 LCL 的 var 参数惯例一致。

### 显示 ImageIndex

多数控件是按 `ImageIndex` 而不是按名字引用图标的。把浏览器关联到一个
`TTyVirtualImageList`,列表里已有的图标就会在角上显示它的 `ImageIndex`,状态行也会写明:

```pascal
d := TyBuildIconBrowserDialogFor('', LucideIconFont1, VirtualImageList1);
```

> 显示的是**在列表里的位置**,不是在网格里的位置。网格是过滤过的 —— 用网格位置的话,
> 用户一敲搜索框那个数字就变了。列表里没有的图标不显示任何数字。

### 设计期

| 入口 | 在哪 | 做什么 |
|---|---|---|
| 右键「图标浏览器…」 | `TTyIconFont` / 内嵌图标包 | 选中的名字进剪贴板 |
| 右键「图标浏览器…」 | `TTyVirtualImageList` | 选中的名字追加进 `Names`,并显示各项 `ImageIndex` |
| `...` 按钮 | 任意 `GlyphName` 属性 | 挑完直接写回该属性 |

### 组件

| 属性 | 说明 |
|---|---|
| `Caption` | 窗口标题;空则用默认 |
| `IconFont` | 要浏览的图标字体。未设置时对话框会说明,而不是开一个空网格 |
| `GlyphName` | `Execute` 前作为预选传入,用户确定后写回 |
| `OnShow` / `OnClose` / `OnCanClose` | 与其他对话框组件一致 |

```pascal
IconBrowserDialog1.IconFont := LucideIconFont1;
if IconBrowserDialog1.Execute then
  Button1.GlyphName := IconBrowserDialog1.GlyphName;
```
