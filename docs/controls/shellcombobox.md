# TTyShellComboBox

## 概述

`TTyShellComboBox` 是一个"查找范围"下拉框(`TTyCustomComboBox` 子类,look-in combo)。展开后显示**当前目录的
面包屑祖先链**(根 → 当前,按深度缩进)加上**其它根**(盘符 / places),用户点任一行即跳到该目录。
字段里显示当前目录的干净标签(叶名 / 根 Display)。

锁 `csDropDownList`。**零新增主题 token**(继承 `TTyCustomComboBox`)。下拉行与字段带**图标**:深度 0 的行(根)用
驱动器字形、更深的面包屑行用文件夹字形;层级用**像素缩进**表达。字形是固定调色板的内容图标(同
[[shelltreeview]]/[[shelllistview]],128px master 降采样,构造时主题未解析),内建于控件,无需图片资源。

## 用法

```pascal
uses tyControls.ShellComboBox;

LookIn := TTyShellComboBox.Create(Self);
LookIn.Parent := Panel1;
LookIn.Directory := 'C:\Users\Tom\Documents';   // 重建下拉,选中当前目录行;不触发事件
LookIn.OnSelectPath := @PlacePicked;             // 用户点了某个 place

procedure TForm1.PlacePicked(Sender: TObject);
begin
  List.LoadDirectory(LookIn.SelectedPath);   // 跳到用户选的目录
end;
```

## 属性 / 方法 / 事件

| 成员 | 说明 |
|---|---|
| `Directory: string` | 当前目录。写它=重建下拉并选中当前目录行;**不触发** `OnSelectPath`。同一路径(含/不含尾分隔符)early-exit,防重入循环。留空时下拉里是各个根(盘符)。下拉的行由它生成,`Items` 不写进 `.lfm`,对象查看器里也不显示。 |
| `SelectedPath: string` | 当前选中行的可导航路径(经 `Objects[]` 取模型),否则 `Directory`。 |
| `ShowPlaces: Boolean` | **public(非 published)**,默认 `False`。打开后,下拉里在当前路径的各级之后、其他根之前,列出用户的常用文件夹(桌面、文档、下载、图片、音乐、视频),用文件夹图标;当前目录正好是其中一个时,字段显示它的名字(「文档」)。文件对话框会打开它。3.0.5 新增。 |
| `SetPlaces(APlaces: TTyFilePlaces)` | **public**。下拉里在当前路径的各级之后列这张位置表(拷一份),取代常用文件夹和各个根;每行用位置自己的名字和图标,当前目录正好是其中一个时字段也显示它的名字和图标。`nil` = 回到原来的列法。文件对话框把自己左栏的那张表交给它。4.0 新增。 |
| `OnSelectPath` | 用户点了某个 place(祖先目录或其它盘符)时触发;宿主据此 `List.LoadDirectory(SelectedPath)`。 |
| `ShowVolumeLabels: Boolean` | 盘符带卷标显示，像资源管理器那样:`Data (D:)`,而不是 `D:`。没有卷标的盘只显示盘名;网络驱动器显示它映射的共享(`\\server\share (Z:)`)。默认 `False`,已有窗体上的下拉不变。仅 Windows,其他平台的挂载卷本来就以名字列出。读卷标要访问那个盘(A:、B: 软驱从来不问),所以只在 `Directory` 变化、下拉重建时读，不是每次重绘都读。4.0 新增。 |
| `UseSystemIcons: Boolean` | 每行用系统自己的图标：盘符按系统画法，常用文件夹是它自己的图标，路径里更深的各级是系统的文件夹图标。默认 `False`。其他平台、以及系统给不出图标的行仍用本库的。4.0 新增。 |

## 纯函数 `TyLookInPlaces`

```pascal
type
  TTyLookInPlace = record Path, Display: string; Depth: Integer; Folder: Boolean; end;
  TTyLookInPlaceArray = array of TTyLookInPlace;
function TyLookInPlaces(const ADir: string): TTyLookInPlaceArray;
function TyLookInPlaces(const ADir: string; const AFolders: TTyFsRootArray): TTyLookInPlaceArray;
```

第二个重载(3.0.5)在链和其他根之间插入 `AFolders`(常用文件夹):每个一行,`Depth = 0`、`Folder = True`、
`Display` 是它的名字。即使某个文件夹已经在链上也照列——位置列表不随当前目录变,同一个位置总在固定的行上。

给定 `ADir`:先 `TyFsBreadcrumb(ADir)` 的每个累积路径(`Depth = 0..N`,`Display` = 匹配的根 Display 否则叶名),
再追加每个 `TyFsRoots` 里 Path 不等于链首的根(`Depth 0`,不重复当前盘符)。`ADir=''` → 只有根。无头可测。

> **根目录保留分隔符(#247,3.0.5)。** `Directory` 存下来时去掉末尾分隔符,但根目录除外:`C:\`、`/` 原样保留。
> 以前一律去掉,`C:\` 变成 `C:`(那是 C 盘的**当前目录**,不是根),当前路径那一行就和任何一个根都对不上,
> 停在盘符根目录时这个盘会在下拉里出现两次。

## 盘的种类和卷标(4.0)

- 可移动盘(U 盘、读卡器)、网络驱动器、光驱各有自己的图标;固定硬盘、内存盘和平台说不清的盘仍是原来的磁盘图标。种类来自 `TyFsDriveTypeOf`(Windows 的 `GetDriveType`,不访问盘)。这一项不受开关控制：固定硬盘的样子没变，只有这三类盘换了图标。
- 卷标见 `ShowVolumeLabels`。只改写显示的还是盘名本身的那几行;位置表(`SetPlaces`)给盘起了别的名字时保持原样。
- 两个都可以在派生类里改：覆写 `DriveTypeOf` / `VolumeLabelOf`(protected virtual)。
## 关键设计

- **锁 `csDropDownList`** + **每行模型索引存 `Objects[]`**(同 [[filtercombobox]] / ColorBox);读侧 `SelectedPath`/`DoSelect`
  与写侧的当前行匹配都经它,Sort-safe。
- **图标**:私有 `TTyImageCollection`(drive/folder 两个 128px 字形)经 `TTyVirtualImageList` 索引寻址;下拉行由
  自定义 popup 列表(`TTyListBox.PaintItemContent`)按 `DepthOfModel` 取深度 → `GlyphForDepth` 选字形 + 像素缩进绘制,
  字段由 `PaintFieldContent` 画当前目录字形 + 标签(不缩进)。模式照搬 `TTyAdvancedComboBox`。
- **`SetDirectory` 同路径 early-exit**:用户点行 → `OnSelectPath` → 宿主导航 → 宿主回写 `Directory :=` 同一路径 →
  early-exit,不二次触发,循环终止。
- **`FUpdating` 守护重建**:重建 Items + 设 `ItemIndex` 期间 `DoSelect` 被挡,不误触发 `OnSelectPath`。
- 字段用 `PaintFieldContent` 画不带缩进的干净标签(下拉行才缩进)。

## 消费者

[文件对话框](filedialog.md)顶部的"查找范围"下拉,和目录树 / 文件列表双向联动。
