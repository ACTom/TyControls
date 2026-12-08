# TTyHeaderControl 列头控件

`TTyHeaderControl` 是一个独立的**列头条**(column-header strip):一排有序的
**分节**(section),每节有标题文字、宽度、对齐方式和一个排序状态,还可以带图标和复选框。它常用于给一个自绘的
列表 / 表格提供可点击、可拖拽调宽、可拖动排序的表头,而不必依赖完整的表格控件。对应 VCL 的
`THeaderControl`:分节自绘(`hsOwnerDraw` + `OnDrawSection`)、分节图标、分节复选框和拖动排序都有。

> 4.0 起分节是一个集合(`Sections`),可以在对象查看器里逐节编辑并写进窗体文件,见下文"分节集合"。

控件继承自 `TTyCustomControl`(有窗口句柄,支持鼠标捕获,用于边界拖拽调宽)。

## 外观与主题

`GetStyleTypeKey` 现在返回**自己的** `TyHeaderControl`,不再借树的 `TyTreeHeader`。
原因是同一批 token 对两个消费者含义不同:树把 `TyTreeHeader` 当作**自己框内的一条带**(只铺底色 +
画一条底线,从不描外框),而独立的列头条**本身就是那个框** —— 它走 `DrawFrame`,会用到
`border-radius`、`border` 描边和 `shadow`。同一个 `border-color`,在树里是列分隔线/表头下沿,
在这里是整条的外框线,两者调不开。

| typeKey | 画什么 |
|---|---|
| `TyHeaderControl` | 整条:背景、边框描边、圆角、阴影(`DrawFrame`),以及分隔线取的 `border-color` |
| `TyTreeHeaderSection` | 每一节的标题文字色与字体;`:hover` 的背景用于鼠标所在那一节 |

- 排序时在该节的**阅读末端**画一个排序指示三角:升序朝上、降序朝下,**填充色取该节的文字色**。
  从左到右时在右侧,`BiDiMode` 为右到左时在左侧(见"右到左镜像")。
- 节与节之间画一条分隔线,颜色取整条样式的 `border-color`;它画在每节与**后一节相邻**的那一边。
- 分节复选框(见下文"复选框")不另立键,和 `TTyCheckListBox` 一样用 `TyCheckBox`:勾上时按
  `:active` 解析,控件禁用时按 `:disabled`;大小和它后面的间距是 `--checkbox-size` / `--checkbox-gap`,
  和普通复选框一致。
- 分节图标的边长是 `--headercontrol-icon-size`(默认 16),图标与标题的间距是
  `--headercontrol-icon-gap`(默认 4);控件的 `ImagesWidth` 大于 0 时以它为准。
- 拖动排序时的标记取 `--accent`,主题没有这个令牌时取整条的 `border-color`。

这几个令牌都可以只给一条表头设,写在它的 `StyleOverride` 里(见 `docs/tycss-reference.md` §3.4)。

> **节的 typeKey 仍与树共享,这是"尚未拆分",不是"设计如此"。** `TyTreeHeaderSection` 目前同时被
> 树的列头和本控件使用,改它会同时改到树。本轮只拆了**盒子键**;`TyHeaderControlSection` /
> `TyHeaderControlSortMark` / `TyHeaderControlDivider` 这几个子部件键是**有意推迟**的,
> 现在**并不存在** —— 别在皮肤里写它们,写了也不会被解析。
>
> 顺带一提,本控件是 `TyTreeHeaderSection:hover` 的**唯一**真实消费者:树里那条 hover 分支是死代码。

**并非所有视觉数值都走了主题。** 目前仍写死在绘制代码里的有:节的左右内边距(`P.Scale(6)` —— 解析出的
`secStyle.Padding` 取到了却没用)、排序三角的尺寸(`P.Scale(9)`)与它预留的右侧留白(`sortSize * 2`)、
节间分隔线的固定 1px(不读 `S.BorderWidth`)、以及调宽感应区 `TyHeaderResizeGrip = 4`。要改这些,
现在只能改代码。

## 交互

| 操作 | 结果 |
| --- | --- |
| 点击某一节的**主体**(非边界) | 循环切换该节排序 none → asc → desc → asc,并触发 `OnSectionClick` |
| 在**节边界**附近按下并拖动 | 调整该边界所属那一节的宽度(正序是边界左侧那一节;镜像后是右侧那一节。使用 `MouseCapture`)。按下发 `OnSectionTrack(tsTrackBegin)`,拖动中每次变宽发 `tsTrackMove`,松手先发 `tsTrackEnd`、再**只发一次** `OnSectionResize` |
| 鼠标移到边界 | 光标变为水平调整光标(`crHSplit`);移开后**还原为调用方自己设的 `Cursor`**,不再被抹成 `crDefault` |
| 点击某一节的**复选框** | 切换它的 `Checked`,触发 `OnSectionCheck`;**不算**点击,不排序 |
| `DragReorder` 打开时,按住某一节的主体拖动超过 4 像素 | 拖动排序:松手时这一节移到所落的那一节的位置(见"拖动排序") |
| 拖动排序中按 `Esc` 或松开另一个鼠标键 | 取消这次拖动,左键松手也不算点击 |
| 按住时鼠标捕获被拿走(弹出模态对话框、切到别的程序) | 拖动排序取消、标记消失;拖分隔线调宽停在已拖到的宽度,照常发 `tsTrackEnd` 和 `OnSectionResize`;之后的松手不算点击 |
| 拖动中分节被增删或挪动(比如定时器加了一列) | 拖动取消,松手不算点击;只改标题之类的属性(哪怕包在 `BeginUpdate` / `EndUpdate` 里)不影响拖动 |
| `←` / `→` | 移到那一侧下一个显示的节(跳过隐藏的节;镜像后 `←` 是下一节),以悬停样式显示 |
| `Home` / `End` | 第一个 / 最后一个显示的节 |
| `Space` | 当前节有复选框时切换它;没有时等同点击当前节:切换排序并触发 `OnSectionClick` |

排序是**单列排序**:某一节开始排序时,会清除其余各节的排序状态。

## 公共 API

```pascal
function AddSection(const AText: string; AWidth: Integer = 100): Integer;  // 追加一节,返回索引
function InsertSection(AIndex: Integer; const AText: string;
  AWidth: Integer = 100): Integer;               // 在 AIndex 前插入,其余右移;越界即追加
procedure DeleteSection(AIndex: Integer);
procedure ClearSections;
procedure ToggleSort(AIndex: Integer);           // 循环该节排序(并清除其它节)
procedure MoveSection(AFromIndex, AToIndex: Integer);   // 把一节挪到 AToIndex,其余顺移;不触发事件
procedure DefaultDrawSection(ACanvas: TCanvas; AIndex: Integer; const ARect: TRect;
  AState: TOwnerDrawState);                      // 把该节的默认样子画进 ARect(自绘处理器里用)
function SectionCheckBoxRect(AIndex: Integer): TRect;   // 该节复选框的客户区矩形;没有复选框时为空

property SectionCount: Integer;
property Sections: TTyHeaderSections;                      // 分节集合(published);Sections[i] 是第 i 节
property SectionFromOriginalIndex[n: Integer]: TTyHeaderSection;   // 按 OriginalIndex 找节
property SectionText[AIndex: Integer]: string;              // 单独读写标题
property SectionWidth[AIndex: Integer]: Integer;           // 你**设**的宽度(逻辑像素),可读写
property EffectiveSectionWidth[AIndex: Integer]: Integer;  // 实际**画**出来的宽度(逻辑像素),只读
property SectionVisible[AIndex: Integer]: Boolean;         // 隐藏/显示某节(不删除)
property SectionMinWidth[AIndex: Integer]: Integer;        // 该节自己的宽度下限(0=用全条下限)
property SectionMaxWidth[AIndex: Integer]: Integer;        // 该节自己的宽度上限(0=不限)
property Sort[AIndex: Integer]: TTyHeaderSortDirection;    // 单独读写排序状态
property SectionCheckBox[AIndex: Integer]: Boolean;        // 该节要不要复选框
property SectionChecked[AIndex: Integer]: Boolean;         // 复选框的勾选状态
property SectionImageIndex[AIndex: Integer]: Integer;      // 图标的序号(名字的一个视图,见"分节图标")
property SectionImageName[AIndex: Integer]: string;        // 图标的名字
property SectionStyle[AIndex: Integer]: TTyHeaderSectionStyle;   // hsText / hsOwnerDraw

// 以下在对象查看器里可设
property Images: TCustomImageList;      // 分节图标的来源
property ImagesWidth: Integer;          // 图标边长,0 = 跟随 --headercontrol-icon-size
property CheckBoxes: Boolean;           // 打开后,CheckBox 为真的节显示复选框(默认 False)
property DragReorder: Boolean;          // 能否拖动排序(默认 False)
```

**`SectionWidth` 不总等于你看到的宽度。** 最后一节会吸收剩余的客户区宽度,好让整条铺满控件
(LCL 的做法是把余量留白)。这是有意的,但它从前是看不见的:你设 100、画出来 250、读回来还是 100,
于是任何拿这个值去排版的代码(表头下方的列表、宽度求和)都在最后一节上、且只在最后一节上悄悄算错。
需要"画出来的那个数"时读 `EffectiveSectionWidth` —— 它走的是绘制用的同一个纯几何函数,
两者不可能对不上。它是布局的**结果**而非输入,因此只读。

### 分节集合(4.0)

`Sections` 是一个可以在对象查看器里编辑的集合,形状照 LCL 的 `THeaderSections` / `THeaderSection`:
在对象查看器里点 `Sections` 旁的 `...`,用标准的集合编辑器增删、排序、逐节设属性,结果写进 `.lfm`。

每一节 `TTyHeaderSection`(`TCollectionItem`)发布这些属性:

| 属性 | 默认 | 说明 |
|---|---|---|
| `Text` | `''` | 标题;集合编辑器里也用它当这一项的名字 |
| `Width` | 100 | 逻辑像素,受下面两个限制夹紧 |
| `MinWidth` / `MaxWidth` | 0 / 0 | 宽度下限 / 上限,见下文 |
| `Alignment` | `taLeftJustify` | 标题对齐 |
| `SortDirection` | `hsdNone` | 排序三角 |
| `Visible` | `True` | 隐藏而不删除 |
| `ImageName` / `ImageIndex` | `''` / -1 | 图标,见"分节图标" |
| `ImageLayout` | `taLeftJustify` | 图标在标题前还是后 |
| `CheckBox` / `Checked` | `False` / `False` | 复选框,见"复选框" |
| `Style` | `hsText` | `hsOwnerDraw` 交给 `OnDrawSection` 画 |

还有只读的 `OriginalIndex`(LCL 同名):这一节如果从没被拖动或挪动过,它的索引应该是几。增删会
让它跟着调整,挪动不会;它不写进窗体文件,读回来时等于 `Index`。控件的
`SectionFromOriginalIndex[n]` 按它找节。

代码里照常用:`Header.Sections[1].Alignment := taRightJustify;`、`Header.Sections.Add`、
`Header.Sections.Insert(0)`;`AddSection` / `InsertSection` / `DeleteSection` / `ClearSections`
和各个 `Section*[i]` 访问器都还在,它们读写的就是集合里的那一项。

从 VCL 迁过来时,`.dfm` 里的 `Sections = < item ... >` 名字对得上的属性(`Text`、`Width`、
`MinWidth`、`MaxWidth`、`Alignment`、`ImageIndex`、`ImageName`、`CheckBox`、`Checked`、`Style`)
可以原样留下;VCL 独有的 `AllowClick`、`AutoSize`、`BiDiMode`、`FixedWidth`、`ParentBiDiMode`
这里没有,要删掉。

> **4.0 不兼容**:`Sections` 以前是按下标读写一整条**值记录**的属性,现在是集合,`Sections[i]` 拿到的是
> 那一节**对象本身**。`s := H.Sections[i]; s.X := ...; H.Sections[i] := s;` 这种写法仍能编译、照样
> 生效;但自己用 `Default(TTyHeaderSection)` 或局部变量拼一条记录再交给 `Sections[i] :=` 的代码要改成
> 直接改那一项的属性(或 `Sections.Add` 新建一项)。`TTyHeaderSectionArray` 已经去掉。

排序方向枚举 `TTyHeaderSortDirection = (hsdNone, hsdAscending, hsdDescending)`。

宽度有下限 `TyHeaderMinSectionWidth`(16 逻辑像素),低于它会被夹紧 —— 但**只在该节没有自己的
`MinWidth` 时**。`MinWidth > 0` 就是这一节自己的下限,**高于或低于 16 都算数**:一个 12px 的
复选框列是真实存在的列,把它抬回 16 等于让它无法表达。`MaxWidth = 0` 表示不限(LCL 写作 10000;
VCL 窗体里留着默认值的不会写出来,读进来就是 0,含义一样)。两个限制在**属性写入、`Assign`、
追加 / 插入、以及分隔线实时拖动**四条路径上是同一个函数,不会互相矛盾 —— 一个"设得住、拖不住"的
限制等于没有限制。窗体文件里 `MinWidth` / `MaxWidth` 写在 `Width` 前面,读回来时宽度按它保存时的限制夹紧。

`SectionVisible[i] := False` 隐藏一节而**不删除**它:宽度与排序状态原样保留,以便"选择要显示的列"
菜单把它原样放回。隐藏节仍占着自己的索引位、按零宽度平铺,因此不被命中测试、不被绘制、
它的边界也抓不住;末节被隐藏时,剩余宽度改由**最后一个仍可见**的节吸收(否则刚被隐藏的那一节
会以整条剩余宽度重新出现)。

### 事件

4.0 起第一个参数是 `TTyCustomHeaderControl`（照 LCL 的 `TCustomSectionNotifyEvent`），3.0 写 `AHeader: TTyHeaderControl` 的处理过程要改签名。

```pascal
TTyHeaderTrackState = (tsTrackBegin, tsTrackMove, tsTrackEnd);

property OnSectionClick:  procedure(AHeader: TTyCustomHeaderControl; AIndex: Integer) of object;
property OnSectionResize: procedure(AHeader: TTyCustomHeaderControl; AIndex, AWidth: Integer) of object;
property OnSectionTrack:  procedure(AHeader: TTyCustomHeaderControl; AIndex, AWidth: Integer;
                                    AState: TTyHeaderTrackState) of object;
```

`OnSectionTrack` 是**拖动过程中**的连续事件(用于实时预览),`OnSectionResize` 在**松开鼠标时只发一次**,
带最终宽度。以前两者合一,于是一个做实事的处理器(重新查询、重排下方表格、写配置)在一次拖动里
要跑几百遍。LCL 的 `THeaderControl` 也是这样分的。

`AState` 说明这一次 `OnSectionTrack` 处在拖动的哪个**阶段**:按住分隔线时发一次
`tsTrackBegin`,之后每次宽度变化发一次 `tsTrackMove`,松手时发一次 `tsTrackEnd`。
没有它的时候,一串调用彼此长得一模一样,处理器分不出哪一次是第一次、哪一次是最后一次
——而拖动开始时立起实时预览、拖动结束时撤掉正是连续事件唯一的用途。
松手时的顺序是 `tsTrackEnd` **先于** `OnSectionResize`(与 LCL 一致):
在 `tsTrackEnd` 里撤掉的预览,一定在 `OnSectionResize` 重排版面之前就没了。

三个事件的第一个参数都是**这条表头控件本身**(以前是裸 `TObject`)。LCL 在这里传的是
`THeaderSection` **对象**;这里的事件沿用分节还是记录时的**索引**,对象在一跳之外:
`AHeader.Sections[AIndex]`。

4.0 加的事件(VCL 的 `THeaderControl` 都有对应):

```pascal
property OnSectionCheck:   procedure(AHeader: TTyCustomHeaderControl; AIndex: Integer) of object;
property OnSectionDrag:    procedure(AHeader: TTyCustomHeaderControl; AFromIndex, AToIndex: Integer;
                                     var AAllowDrag: Boolean) of object;
property OnSectionEndDrag: TNotifyEvent;
property OnDrawSection:    procedure(Sender: TObject; ACanvas: TCanvas; Index: Integer;
                                     ARect: TRect; AState: TOwnerDrawState) of object;
property OnCustomDrawSection: procedure(Sender: TObject; ACanvas: TCanvas; Index: Integer;
                                     ARect: TRect; AState: TOwnerDrawState;
                                     var DefaultDraw: Boolean) of object;
```

和前三个一样,每个事件都有一个受保护的虚方法(`SectionCheck` / `SectionDrag` / `SectionEndDrag`),
派生类可以在不占用应用那个事件槽的情况下接管。

## 分节图标

给控件的 `Images` 挂一个图像列表,再给节设图标:

```pascal
Header.Images := VirtualImageList1;
Header.SectionImageName[0] := 'folder';   // 按名字(推荐)
Header.SectionImageIndex[1] := 3;         // 或按序号
```

- 图标按 4.0 的统一规则走:**名字是存下来的那个**,序号是名字的一个视图。读 `SectionImageIndex` 时,
  列表认得这个名字就返回它现在的位置,否则返回最后写入的序号;写 `SectionImageIndex` 会顺手把该位置的
  名字记下来(列表没有名字时只记序号);写 `SectionImageName` 会清掉序号,所以一个列表里没有的名字
  就是不画图标。列表重排之后,按名字设的图标跟着名字走。
- 图标字体的字形用标题的文字色画;图片集里的图保持原色,除非列表打开了 `TintImages`。控件禁用时图标随之变灰。
- 图标边长:`ImagesWidth`(逻辑像素)大于 0 时用它,否则跟随 `--headercontrol-icon-size`(默认 16)。
  我们的虚拟列表按要的尺寸现画;普通 LCL 图像列表按它自己的分辨率居中画,不拉伸。
- 每节的 `ImageLayout` 决定图标在标题的哪一边:`taLeftJustify`(默认)在前,`taRightJustify` 在后
  (Windows 的 `HDF_BITMAP_ON_RIGHT`)。它和 `Alignment` 一样是**阅读方向**上的前后,镜像后"前"在右边。
- 图标和标题作为**一组**按该节的 `Alignment` 摆放(和 Windows 表头一样):靠左、靠右、居中都是整组移动。
  这一组放不下时从阅读起点排起,标题让位并以省略号截断;连图标都放不下的窄节不画图标。
- 没有图标的节,标题的位置和以前完全一样。

## 复选框

```pascal
Header.CheckBoxes := True;          // 总开关,对应 VCL 的 CheckBoxes
Header.SectionCheckBox[0] := True;  // 这一节显示复选框
Header.SectionChecked[0] := True;
```

- 一节要同时满足 `CheckBoxes` 为真、它自己的 `CheckBox` 为真、并且可见,才显示复选框。框画在节的
  **阅读起点**(镜像后在右),标题和图标排在它后面。
- 点框(以及框前面那一小段留白、框后面半个间距)切换 `Checked`,**不算**一次点击:不排序,不触发
  `OnSectionClick`。在框上按下、到别处松开什么也不发生;在主体上按下、到框上松开也一样。
- 键盘:当前节有复选框时,`Space` 切换它;没有复选框的节 `Space` 照旧是点击。
- `OnSectionCheck` 在 `Checked` **每次真的变化**时触发一次:用户点框、按空格、代码写 `SectionChecked`,
  以及 `Assign` 来的、改了 `Checked` 的一节,都算(VCL 的 `THeaderSection.Checked` 也是这样)。值没变不触发;窗体文件读进来的值也不算一次变化。

## 拖动排序

```pascal
Header.DragReorder := True;
Header.OnSectionDrag := @HeaderSectionDrag;        // 可以拒绝
Header.OnSectionEndDrag := @HeaderSectionEndDrag;  // 挪完之后
```

- 按住一节的**主体**(不是分隔线、不是复选框)拖动超过 4 个逻辑像素,就从点击变成拖动。拖动中,
  被拖的那一节盖一层半透明的强调色,目标位置画一条 2 像素宽的强调色竖条:往阅读起点方向挪时在
  目标节的前沿,往另一头挪时在它的后沿——也就是这一节最后会落的地方。
- 松手时,这一节挪到它所落的那一节的位置(VCL 的 `FromSection.Index := ToSection.Index`),其余
  顺移。挪之前先问 `OnSectionDrag(AHeader, 原索引, 目标索引, AAllowDrag)`,把 `AAllowDrag` 设为
  `False` 就不挪;挪了之后触发 `OnSectionEndDrag`。落回自己身上什么也不发生。拖出整条之外松手,
  落到那一头的第一节或最后一节。
- 拖动不是点击:松手不排序,不触发 `OnSectionClick`。拖动中按 `Esc`,或者松开另一个鼠标键,都是取消,
  随后左键的松手也不算点击。
- 挪的是那一节对象本身:宽度、排序、勾选、图标都不丢,`OriginalIndex` 记着它原来的位置;键盘当前节也跟着它挪。**索引会变**——如果你的
  数据按节的索引对应,在 `OnSectionDrag` 里同步挪动,或者在 `OnSectionEndDrag` 里重新对应,或者按每节的 `OriginalIndex` 对应(它不随拖动变)。
- 代码里直接挪用 `MoveSection(原索引, 目标索引)`,它不触发任何事件。
- 不打开 `DragReorder` 时,按住一节拖到另一节上松手还是和以前一样:算在松手那一节上的一次点击。

## 自绘

和库里其它列表类控件一样,画布作为参数传进来,矩形是控件画布坐标。

**整节自绘** —— 把某一节的 `Style` 设为 `hsOwnerDraw`,并挂上 `OnDrawSection`:

```pascal
Header.SectionStyle[2] := hsOwnerDraw;
Header.OnDrawSection := @HeaderDrawSection;

procedure TForm1.HeaderDrawSection(Sender: TObject; ACanvas: TCanvas; Index: Integer;
  ARect: TRect; AState: TOwnerDrawState);
begin
  Header.DefaultDrawSection(ACanvas, Index, ARect, AState);   // 先画默认的样子(可省)
  ACanvas.Brush.Color := clRed;                                // 再加点自己的东西
  ACanvas.Ellipse(ARect.Right - 12, ARect.Top + 8, ARect.Right - 4, ARect.Top + 16);
end;
```

- 这一节里的东西(背景、复选框、图标、标题、排序三角)**全部**交给处理器;分隔线和拖动标记仍由控件
  画在最上面。处理器只在自己的格子里画得出来(画布已裁剪)。
- `DefaultDrawSection(ACanvas, Index, ARect, AState)` 把该节的默认样子画进给定的矩形,处理器想要
  "默认的再加一点"时调用;`AState` 里有 `odHotLight` 或 `odFocused` 时按悬停样子画。
- 节设成 `hsOwnerDraw` 却没有挂处理器时,照默认方式画,不会留一块空白。
- 一节有复选框又是自绘时,复选框的点击区仍然有效;要显示它,就调用 `DefaultDrawSection` 或自己画。

`AState` 的含义:

| 标志 | 什么时候有 |
|---|---|
| `odHotLight` | 鼠标在这一节上 |
| `odFocused` | 控件有焦点,并且这是键盘当前节 |
| `odSelected` | 鼠标正按在这一节的主体上(VCL 的 `Pressed`) |
| `odChecked` | 这一节显示复选框并且已勾选 |
| `odDisabled` | 控件被禁用 |

**画在默认内容下面** —— `OnCustomDrawSection` 对每一个不是整节自绘的节触发,时机在该节的背景
画完之后、内容(复选框、图标、标题、排序三角)画上去之前。比如给排序列换个底色:

```pascal
procedure TForm1.HeaderCustomDrawSection(Sender: TObject; ACanvas: TCanvas; Index: Integer;
  ARect: TRect; AState: TOwnerDrawState; var DefaultDraw: Boolean);
begin
  if Header.Sort[Index] <> hsdNone then
  begin
    ACanvas.Brush.Color := $00F0E6DC;
    ACanvas.FillRect(ARect);
  end;
  // DefaultDraw 保持 True:控件接着把标题、三角画在上面
end;
```

把 `DefaultDraw` 设为 `False`,这一节就只剩背景和处理器画的东西。挂了一个什么也不做的处理器,
画出来和没挂一样。

## 纯几何函数(可脱离窗口直接测试)

所有布局/命中判定都抽成**单元级纯函数**,单位均为**设备像素**;控件只是薄壳,
绘制与命中都调用它们,因此绘制像素与命中区域天然一致。

```pascal
// 把各节宽度从左到右平铺到 AClient;最后一节吸收剩余宽度(当各节宽度之和
// 不足以填满 AClient 时),否则保持自身宽度(允许溢出,不收缩)。
// ARightToLeft=True 时把铺好的结果整体沿 AClient 的垂直中线**反射**:
// 第 0 节贴右边缘,整条向左延伸。
function TyHeaderSectionRects(const AWidths: array of Integer;
  const AClient: TRect; ARightToLeft: Boolean = False): TTyHeaderRectArray;

// 返回设备 X 落在哪一节(-1 表示越界)。各节区间是半开的 [Left, Right),
// 因此每个内部边界恰好归属一节;唯一特殊处理的是整条自己的外边缘,
// 它归属贴着它的那一节(正序是最后一节,镜像后是第 0 节)。
function TyHeaderSectionAtX(const AWidths: array of Integer;
  const AClient: TRect; X: Integer; ARightToLeft: Boolean = False): Integer;

// 当鼠标落在某个内部边界 AGrip 设备像素范围内时,返回被调宽的那一节的索引;
// 否则 -1。所谓内部边界是第 0..n-2 节与**后一节相邻**的那条边 —— 正序是它的
// 右边,镜像后是它的左边。整条的外边缘是控件边缘,不可调宽。重叠时取最近的。
function TyHeaderResizeEdgeAtX(const AWidths: array of Integer;
  const AClient: TRect; X, AGrip: Integer; ARightToLeft: Boolean = False): Integer;

// 排序三角形的三个顶点(位于单元格**阅读末端**的小方形区域内),升序朝上、
// 降序朝下。ARightToLeft 只反射三角形的中心 x,上下朝向不变 ——
// 排序方向是次序的方向,不是阅读的方向。
function TyHeaderSortTriangle(const ACellRect: TRect;
  ADir: TTyHeaderSortDirection; ASizeDev: Integer;
  ARightToLeft: Boolean = False): TTyHeaderTriangle;
```

## 右到左镜像(RTL)

把控件(或它的父窗体)的 `BiDiMode` 设为 `bdRightToLeft`,整条列头就镜像:
第 0 节贴右边缘、整条向左延伸,标题文字靠右,排序三角与分隔线换到每节的另一侧,
拖分隔线时**向左**拖是变宽。命中判定跟着一起动 —— 点在最左边的格子上,排序的是
**最后**一节,而不是第 0 节。

`BiDiMode` 目前**没有 published**(不在对象查看器里),要用请在代码里赋值;
原因见 `docs/rtl.md`:整库尚未全部镜像,提前 published 会给出一个在网格、
树、列表上无效的属性。

> **实现上只有一处算 x。** `TyHeaderSectionRects` 是唯一的平铺来源,绘制(`RenderTo`)、
> 两个命中函数、以及 `EffectiveSectionWidth` 全都从它取矩形,自己不算坐标;镜像也只是把
> 铺好的结果**反射**一次(走 LCL 的 `BidiFlipRect`),不是倒着再铺一遍。
> 这条性质是有意维持的:它让"画在这边、点在那边"这类 bug 在结构上不可能发生。
> 改这个文件时请保持它 —— 任何在 `TyHeaderSectionRects` 之外新算出来的 x,
> 都是一条会和另一条走散的第二路径。

不镜像的东西:节的**索引次序**不变(第 0 节仍是第 0 节,只是画在右边);
`SectionWidth` / `EffectiveSectionWidth` 的数值不变(反射不改变宽度);
排序三角的上下朝向不变。

## 用法示例

```pascal
var
  Header: TTyHeaderControl;
begin
  Header := TTyHeaderControl.Create(Self);
  Header.Parent := Self;
  Header.Align := alTop;
  Header.AddSection('名称', 160);
  Header.AddSection('大小', 80);
  Header.AddSection('修改日期', 140);
  Header.OnSectionClick := @HeaderSectionClick;   // 在这里对你的数据重新排序
  Header.OnSectionResize := @HeaderSectionResize; // 在这里同步下方列表的列宽
end;
```
