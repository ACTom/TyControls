# TTyImageCollection / TTyVirtualImageList

## 1. 概述

本库的图标分三层,每层只做一件事:

| 层 | 类 | 做什么 |
|----|----|--------|
| 存储 | `TTyImageCollection`、[[TTyIconFont]](及内置图标包) | 存图:位图放集合,单色矢量字形放图标字体。控件的 `Images` 从不直接指向它们 |
| 列表 | `TTyVirtualImageList`(及 `TTyLucideImageList`) | 在存储之上排一个有序的名字列表。它是真正的 `TCustomImageList`,控件的 `Images` 只指向它(普通 LCL `TImageList` 也行,但只能按序号用) |
| 控件 | 所有带 `Images` 的控件 | 用 `Images` + `ImageIndex` / `ImageName` 选图标 |

最常见的用法是:窗体上放一个集合,放一个 `Collection` 指向它、`AutoFill = True` 的列表,控件的 `Images` 指向这个列表。往集合里加图、改名、换图,列表和显示它的控件都会马上跟着变,不用写代码。

- **TTyImageCollection** —— DPI 感知的**命名位图集合**。你用 `TBGRABitmap` 或 `TPicture` 按名字添加图像,集合为每个名字保留一张或多张 master 位图。消费方按**目标像素尺寸**索取某个名字,得到一张缩放到该尺寸的新位图(保持宽高比、居中于透明方块)。一张 master 即可服务所有 DPI,调用方无需自行维护多套分辨率的图集;而当一个名字下**授权了多张分辨率**时,渲染前会先挑最合适的那张再缩放(见 §3.6)。母版存在 published 的 `Images` 集合里,**因而进 `.lfm`**——设计期加载的图会被保存、运行期能拿回来(见 §3.5)。
- **TTyVirtualImageList** —— 引用一个集合和/或一个图标字体的**有序图像列表**。按名字暴露其中的图,并可在消费方的目标像素尺寸上**按需**渲染 / 绘制任意一项。`AutoFill` 打开时,集合里的每张图都按集合里的顺序进列表;`TintImages` 打开时,集合里的图当作单色蒙版,和字形一样跟着文字色画。

`TTyVirtualImageList` 是 `TCustomImageList` 的后代。ty-controls 的自绘控件按需渲染;LCL 原生控件读它预先画好的位图,见 [批量添加](#批量添加)。**headless 安全,无计时器。**

> 以前用来放字形的 `TTyGlyphImageList` 在 4.0 废弃,见 [TTyGlyphImageList](glyphimagelist.md)。

```pascal
uses tyControls.ImageCollection;
```

---

## 2. 单元

| 项目 | 值 |
|------|-----|
| 单元 | `tyControls.ImageCollection` |
| 类 | `TTyImageCollection`、`TTyVirtualImageList`、`TTyImageItems` / `TTyImageItem`(母版集合) |
| typeKey / 主题 | 无(非可视组件,不解析 `.tycss`,不绘制自身背景) |
| 依赖 | `BGRABitmap`、`Graphics`(`TPicture` / `TBitmap` / `TCanvas`)、`base64`(`.lfm` 载荷编解码) |

---

## 3. TTyImageCollection API

### 添加与清空

| 方法 | 说明 |
|------|------|
| `procedure AddBitmap(const AName: string; ABmp: TBGRABitmap)` | 以 `AName` 添加(或**替换**)一张图像。会替换该名字下的**每一张**母版,所以这样加进来的名字是单分辨率的——这是老契约,也是常见情形。取 `ABmp` 的副本(编码成 PNG),调用方保留自己那份的所有权。`AName` 为空或 `ABmp` 为 `nil` 时为空操作。替换已有的名字时，这个名字在集合里的位置不变（`AutoFill` 列表的序号不会挪，只认序号的控件还是原来那张图）；新名字排到最后。`AddMasterBitmap`、`AddPicture` 也一样。 |
| `procedure AddMasterBitmap(const AName: string; ABmp: TBGRABitmap)` | **2.99.0 新增。** 给 `AName` **追加**一张母版,保留已有的——一个名字因而可以带多个分辨率。加入顺序无所谓:挑选看尺寸不看位置。若已有同尺寸母版则**替换**它(同尺寸的第二张永远挑不中,留着只白占 `.lfm`)。 |
| `procedure AddPicture(const AName: string; APicture: TPicture)` | 从 `APicture` 当前图形构建 master(任意 LCL 图形——PNG/BMP/JPG)。调用方保留 `APicture` 所有权。空名 / 空图形时为空操作。语义同 `AddBitmap`(替换整个名字)。 |
| `procedure Clear` | 清空所有图像。 |

### 查询

| 方法 | 返回 | 说明 |
|------|------|------|
| `function Count: Integer` | `Integer` | 已存**图像(名字)**数。注意与 `Images.Count`(**母版**数)的区别:一个名字带 3 个分辨率时,`Count` 是 1,`Images.Count` 是 3。 |
| `function NameOf(AIndex: Integer): string` | `string` | `AIndex` 处的名字(去重后,首次出现顺序);越界返回 `''`。 |
| `function IndexOf(const AName: string): Integer` | `Integer` | 名字索引(大小写敏感);不存在返回 `-1`。 |
| `function Contains(const AName: string): Boolean` | `Boolean` | 名字是否存在。 |
| `function MasterCount(const AName: string): Integer` | `Integer` | **2.99.0 新增。** `AName` 名下有几张母版;名字不存在时为 0。 |
| `function PickedMasterSize(const AName: string; ASizePx: Integer): Integer` | `Integer` | **2.99.0 新增。** 请求 `ASizePx` 时**实际会被缩放的那张母版**的边长(`Max(W,H)`);没得画时为 0。这是从外部观察挑选结果的**唯一**途径——渲染出来的方块无论如何都是 `ASizePx`,挑错了母版从画面上看不出来。 |

### 渲染

| 方法 | 说明 |
|------|------|
| `function GetBitmap(const AName: string; ASizePx: Integer): TBGRABitmap` | 返回一张**新的、调用方拥有**的位图:`AName` 的 master 缩放到适配 `ASizePx` 见方(保持宽高比、居中于透明背景)。名字缺失时返回同尺寸的**空透明方块**(**永不为 `nil`、永不抛异常**);`ASizePx <= 0` 夹紧为 1px。**调用方负责 `Free`。** 缩放结果取自渲染缓存,因此重复调用只有一次分配 + 拷贝,不再重新 `Resample`。**正因为是副本,就地改像素(如 `TyTintBitmapAlpha` 着色)是安全的**,不会污染缓存。 |
| `function GetCachedBitmap(const AName: string; ASizePx: Integer): TBGRABitmap` | 返回缓存中 `(AName, ASizePx)` 的渲染结果——一个**借用引用**,归集合所有。**不要 `Free`、不要改它的像素**,也不要跨下一次调用继续持有。名字缺失时返回 `nil`(即"没什么可画的")。命中缓存时**零分配**:绘制代码 blit 图标应当走这条路径。`ASizePx <= 0` 夹紧为 1px。 |

### 渲染缓存

缩放结果按 `(名字, 像素尺寸)` 缓存,**LRU 淘汰**,并在集合发生任何变更时整体失效。

| 成员 | 说明 |
|------|------|
| `property ChangeStamp: Cardinal` | 每次变更自增——`AddBitmap` / `AddMasterBitmap` / `AddPicture` / `Clear`,**以及任何直接改动 `Images` 的路径**(对象查看器、`.lfm` 读入、`Images[i].PngBase64 := ...`)。外部若缓存了由本集合派生的数据,可比较它来检测过期。2^32 次变更后回绕。**2.99.0 起由 `Version` 更名**——`Version` 现在是所有组件共有的只读库版本号。 |
| `property CacheCapacity: Integer` | 缓存条数上限(默认 `TyImageCacheDefaultCapacity` = 64),超出按最近最少使用淘汰。**调小时立即淘汰**。小于 1 夹紧为 1(上限为 0 会把 `GetCachedBitmap` 正要返回的那一条也淘汰掉)。 |
| `function CacheCount: Integer` | 当前缓存的渲染条数。诊断 / 测试用。 |
| `function IsCached(const AName: string; ASizePx: Integer): Boolean` | `(AName, ASizePx)` 当前是否在缓存里。**纯查询**:与 `GetCachedBitmap` 不同,它不计一次"使用",不会打乱 LRU 次序。诊断 / 测试用。 |

> 缓存非线程安全 —— 与消费它的控件一样,假定运行在 LCL 主线程。

### 变更通知(4.0 起)

集合里的图一有变化就通知订阅者:加图、删图、改名、换像素、`Clear`,不管是代码改的、对象查看器改的还是集合编辑器提交的。`TTyVirtualImageList` 就是靠这个跟着集合走的,一般不用自己订阅。

| 成员 | 说明 |
|------|------|
| `procedure AddHandlerOnChange(const AHandler: TNotifyEvent; AsFirst: Boolean = False)` | 订阅变更。订阅者如果是组件,再对集合调一次 `FreeNotification`,自己被释放时就会被自动移出;否则在析构里调 `RemoveHandlerOnChange`。 |
| `procedure RemoveHandlerOnChange(const AHandler: TNotifyEvent)` | 取消订阅。 |
| `procedure BeginUpdate` / `procedure EndUpdate` | 把一批修改包起来,最外层 `EndUpdate` 时只通知一次。`AddBitmap`、`AddMasterBitmap`、`AddPicture`、`Clear`、`Images.Assign` 自己已经包好了。 |

从 `.lfm` 读入时不逐项通知,读完(`Loaded`)后通知一次。

---

## 3.5 设计期存储:`Images` 与 `.lfm`(2.99.0 新增)

**2.99.0 之前,像素根本不进 `.lfm`。** master 只活在一个私有 `TStringList` 里,组件不流式化任何东西——在设计器里放一个集合、加载几张图、保存,再打开时一张都不剩,而且没有任何报错解释。图像只能由运行期代码添加。

现在 master 存在 **published 集合 `Images`** 里,它**就是**存储本身(不是一份镜像):

| 成员 | 说明 |
|------|------|
| `property Images: TTyImageItems` | 全部母版。**published**,因而进 `.lfm`。 |
| `TTyImageItem.ImageName: string` | 图像键。**不唯一**:同名多项 = 同一图像的多个分辨率(见 §3.6)。大小写敏感。 |
| `TTyImageItem.PngBase64: string` | 该母版的像素:一张 PNG,base64 编码。**这是唯一事实来源**——`Master` 是从它解码出来的缓存,不是反过来。 |
| `TTyImageItem.Master: TBGRABitmap` | 解码后的母版,**借用引用**(归该项所有,不要 `Free`)。载荷为空或解不开时为 `nil`。 |
| `TTyImageItem.IsDecodable: Boolean` | 纯查询:载荷非空**且**能解出可用位图。它对"空"和"坏"都是 `False`,单独用分不清两者;**配合 `PngBase64` 才分得清**:`PngBase64 <> ''` 而 `IsDecodable` 为 `False` = **载荷坏了**。`Master` 两种情况都返回 `nil`,做不到这件事。 |
| `TTyImageItem.MasterSize: Integer` | 母版边长 `Max(W,H)`;没有可用母版时为 0。 |
| `TTyImageItem.SetBitmap(ABmp)` | 用 `ABmp` 换掉本项像素(编码成 PNG 副本,调用方保留自己那份)。 |

设计期加载图片:在对象查看器里展开 `Images`(标准集合编辑器),给一项点 `PngBase64` 的 **`...` 按钮**,选一个图片文件即可。该项 `ImageName` 为空时会自动取文件主名(放进 `save.png` 就得到 `save`)。载荷本身在网格里显示为摘要(`PNG 32x32`),不可直接键入——没人手打四千字节 base64,而尝试手打正是载荷被截断、图标从此静默解不出来的由来。

### 为什么是可读的 base64 文本,而不是 LCL 那种二进制块

LCL 的 `TCustomImageList` 用 `DefineProperties`(`imglist.pp:314`)把像素写成不透明的 `Bitmap`/`Data` 十六进制块。**本库刻意不这么做**,理由与 `TTyTreeView.Items` 相同(commit `a8d98b7`):

> 伪属性**对 IDE 不可见**。Lazarus 的 LFM 检查器按类的 published RTTI 逐个解析 `.lfm` 里的标识符,而 `DefineProperties` 不产生任何 RTTI——于是 IDE 会以 `identifier Data not found in class ...` 拒绝**整个窗体**,并提示你把它删掉。

这件事本库已经吃过一次:`examples/classic/demo/mainform.pas` 里那棵**原生 LCL** 树是用代码建的,注释里写的就是这个原因——流式化的窗体在 IDE 里打不开。

因此本单元流式化路径上的每一个属性都是**带真实 RTTI 的 published 属性**,全单元不调用 `DefineProperties`。

**代价是体积**:base64 是 PNG 的 4/3,而一套图标不是三个树节点。**换来的是**:窗体能打开;`git diff` 能看出**哪一个**图标变了(逐项,而不是一整坨十六进制);标准集合编辑器不用写一行代码就能用。

---

## 3.6 多分辨率母版(2.99.0 新增)

**2.99.0 之前,一个名字只有一张母版**,HiDPI 下只能把它缩放,不能换用为该尺寸绘制的那一张。

现在**一个名字可以出现在多个项上**,每项是一个分辨率的母版。格式不因此改变——一个名字带一张还是五张母版,`.lfm` 的形状完全一样,所以后来增加分辨率不会改动已存盘的文件。

挑选规则(`GetBitmap` / `GetCachedBitmap` 渲染前):

> 取**仍然覆盖请求尺寸的最小那张**母版;都不够大时取**最大**的那张。

```pascal
Coll.AddBitmap('ico', Bmp16);          // 名字 'ico',一张 16px 母版
Coll.AddMasterBitmap('ico', Bmp64);    // 追加 64px
Coll.AddMasterBitmap('ico', Bmp32);    // 追加 32px(顺序无所谓)

Coll.PickedMasterSize('ico', 24);      // -> 32:24 要放大 16(糊),64 是多余的降采样
Coll.PickedMasterSize('ico', 16);      // -> 16:正好覆盖
Coll.PickedMasterSize('ico', 33);      // -> 64
Coll.PickedMasterSize('ico', 128);     // -> 64:没有够大的,用最大的
Coll.Count;                            // -> 1(一个名字)
Coll.Images.Count;                     // -> 3(三张母版)
```

挑选**只在同名母版之间**进行——另一个图标的大母版不会被借用。

> 载荷坏了(比如手改 `.lfm` 把 base64 改断)时:该项 `IsDecodable` 为 `False`、`Master` 为 `nil`,渲染退化成**空白透明方块**,**不抛异常**。窗体照常打开——一个打不开的窗体比一个空白图标糟得多。

---

## 4. TTyVirtualImageList API

### 属性(published)

| 属性 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `Collection` | `TTyCustomImageCollection` | `nil` | 光栅图像源。赋值时注册 `FreeNotification`,集合被先释放时引用自动置 `nil`。列表会订阅集合的变更,见[跟着集合走](#跟着集合走40-起)。 |
| `AutoFill` | `Boolean` | `False` | 把 `Collection` 里的每张图按集合的顺序放进列表,`Names` 由列表自己维护、不写进 `.lfm`。见 [AutoFill](#autofill40-起)。 |
| `IconFont` | `TTyCustomIconFont` | `nil` | 第二个来源:图标字体。`Names` 里的名字先在 `Collection` 里找,找不到再按字形名到字体里找,所以一个列表可以图片和字形混用。改了字体的字形映射、字体族或字体文件,列表马上重画。 |
| `Names` | `TStrings` | 空 | 要暴露的图像**名字**(有序,每行一个)——`Collection` 中的键,或 `IconFont` 里的字形名。`AutoFill` 打开时由列表填写。 |
| `GlyphColor` | `TTyColor` | `TyGlyphColorDefault` | 字形的颜色。默认值表示不指定颜色,跟着画它的那一行的文字色走;设成别的值就固定用这个颜色。只管字形和 `TintImages` 下的图片,其他图片自带颜色。见[字形图标的颜色](#字形图标的颜色40-起)。 |
| `TintImages` | `Boolean` | `False` | 把 `Collection` 里的图当作单色蒙版,用字形的颜色规则来画。见 [TintImages](#tintimages40-起)。 |
| `DisabledGrayscale` | `Boolean` | `False` | 禁用的控件画这个列表的图时,除了变淡再变成灰度,彩色图标一看就是"不可用"。对应 VCL `TVirtualImageList.DisabledGrayscale`。见[禁用态的图](#禁用态的图40-起)。 |
| `DisabledOpacity` | `Byte` | `96` | 禁用的控件画这个列表的图时保留多少 alpha(0–255)。默认 96 就是库里一直用的变淡程度(`TyGhostedAlpha`);VCL 的默认是 125。`255` 不变淡。 |
| `DisabledSuffix` | `string` | `''` | 成对的禁用图。设成比如 `_Disabled` 后,禁用的控件画 `save` 这一项时,集合(或图标字体)里有 `save_Disabled` 就画它,原样画,不再变淡变灰。默认空,不配对。 |
| `DefaultSize` | `Integer` | `16` | 默认项边长(**逻辑**像素),供不传尺寸的消费方使用。 |
| `MultiResolution` | `Boolean` | `True` | 除基础尺寸外,再预先画 1.5x、2x、3x 三个尺寸给 LCL 原生控件用。见 [批量添加](#批量添加)。 |

### 方法

| 方法 | 说明 |
|------|------|
| `property Count: Integer` | 继承自 `TCustomImageList`:预先画好的项数,画完后等于 `Names.Count`。要数名字就直接用 `Names.Count`。 |
| `function NameOf(AIndex: Integer): string` | `AIndex` 处的名字;越界返回 `''`。 |
| `function IndexOf(const AName: string): Integer` | 名字索引;不存在返回 `-1`。 |
| `function RenderIndex(AIndex, ASizePx: Integer; AInk: TTyColor = TyGlyphColorDefault): TBGRABitmap` | 从 `Collection` 渲染第 `AIndex` 项到 `ASizePx` 见方。**调用方拥有**返回位图。`Collection` 未设 / 索引越界 / 名字缺失时返回空透明方块(**永不为 `nil`**);`ASizePx <= 0` 夹紧为 1px。`AInk` 是旁边文字的颜色,见[字形图标的颜色](#字形图标的颜色40-起)。 |
| `function CachedIndex(AIndex, ASizePx: Integer; AInk: TTyColor = TyGlyphColorDefault): TBGRABitmap` | 第 `AIndex` 项在渲染缓存中的结果——**借用引用**:**不要 `Free`、不要改像素**,也不要跨下一次调用继续持有。没什么可画时(`Collection` 未设 / 索引越界 / 名字缺失)返回 `nil`。这是绘制代码的**零分配**路径;需要拥有或修改位图时才用 `RenderIndex`。`ASizePx <= 0` 夹紧为 1px。 |
| `function TakesHostInk(AIndex: Integer): Boolean` | 这一项是不是跟着文字色画:它是字形(或开了 `TintImages` 的图片),而且 `GlyphColor` 还是默认值。没开 `TintImages` 的图片、设了 `GlyphColor` 的列表、越界的序号都返回 `False`。 |
| `function DisabledNameOf(AIndex: Integer): string` | 第 `AIndex` 项的成对禁用图的名字(名字加 `DisabledSuffix`),集合或图标字体里真有这张图才返回;没有、`DisabledSuffix` 为空、序号越界时返回 `''`。成对的图不必在 `Names` 里。 |
| `function RenderDisabledIndex(AIndex, ASizePx: Integer; AInk: TTyColor = TyGlyphColorDefault): TBGRABitmap` | 禁用的控件看到的第 `AIndex` 项,`ASizePx` 见方,**调用方拥有**;没什么可画时返回 `nil`。见[禁用态的图](#禁用态的图40-起)。 |
| `procedure Draw(ACanvas: TCanvas; AX, AY, AIndex: Integer; AEnabled: Boolean = True)` | **LCL 签名**(`imglist.pp:356`,逐参数一致)。按 `DefaultSize` 绘制第 `AIndex` 项到 `(AX, AY)`。`AEnabled = False` 画**变淡**的一版(见下)。守护所有边界情况(`nil` 画布 / 集合、坏索引),**永不抛异常**。 |
| `procedure DrawIndex(ACanvas: TCanvas; AIndex, AX, AY, ASizePx: Integer; AGhosted: Boolean = False; AInk: TTyColor = TyGlyphColorDefault)` | 带**显式像素尺寸**的一版——本库的绘制代码需要它(尺寸随 DPI 与行高变化),而 LCL 的 `Draw` 没地方放。走 `CachedIndex`,常规绘制无临时位图;`AGhosted = True` 时画 `RenderDisabledIndex` 给的禁用图,多一次分配。注意 `AGhosted` 是 `Draw` 里 `AEnabled` 的**反义**。 |

> ### ⚠ 3.0 破坏性变更:`Draw` 的参数顺序
>
> 从前是 `Draw(ACanvas, AIndex, AX, AY, ASizePx)`——顶着 LCL 的**方法名**,却把序号和坐标**对调**、
> 还多一个尺寸。所有参数都是 `Integer`,所以把 `Images.Draw(C, X, Y, Idx)` 移植过来最自然的改法
> 就是补上尺寸,写成 `Draw(C, X, Y, Idx, 16)`——**编译通过**,然后把第 X 号图画到了 `(Y, Idx)`。
>
> 现在 `Draw` 就是 LCL 那个签名,带尺寸的那版改名 `DrawIndex`。**四个 `Integer` 的 `Draw` 已不存在**,
> 所以旧调用点会**编译失败**而不是悄悄对调。**迁移**:`Draw(C, i, x, y, sz)` → `DrawIndex(C, i, x, y, sz)`。
>
> 同理,末位的旗标是 **`AEnabled` 而不是 `Ghosted`**:两者互为反义且都是 `Boolean`,写反了照样编译,
> 结果是每个图标都画成禁用态——这个 bug 在本库里已经出过一次。

### 变淡(ghosted)绘制

| 成员 | 说明 |
|------|------|
| `const TyGhostedAlpha = 96` | 变淡后保留的 alpha 比例(`96/255`)。淡到读得出"不可用",又浓到字形仍认得出——认不出的图标传达的是"坏了"而不是"禁用"。 |
| `procedure TyFadeBitmapAlpha(ABmp: TBGRABitmap; AFactor: Byte)` | 把每个像素的 alpha 按 `AFactor/255` 缩放(**就地修改**),连抗锯齿边缘一起均匀变淡。单元级导出,因为这是全库唯一的"不可用"观感,别的绘制代码也应当用它。 |

| `procedure TyDisableBitmap(ABmp: TBGRABitmap; AOpacity: Byte; AGrayscale: Boolean)` | 4.0 起。禁用态的观感,就地修改:alpha 按 `AOpacity/255` 缩放(`255` 不变),`AGrayscale` 时颜色换成亮度(VCL 的权重 0.299 R + 0.587 G + 0.114 B)。`RenderDisabledIndex` 用列表的 `DisabledOpacity`、`DisabledGrayscale` 调它。 |

默认只改 alpha、不改颜色:图标保留自己的配色而失去存在感,这才是"不可用"该有的样子——换色说的是"另一个东西",不是"淡出"。要灰度、要别的透明度、要成对的禁用图,在列表上设(见下一节)。`DrawIndex` 内部会先复制再淡化:缓存位图是**共享**的,就地淡化会让这个图标从此在所有地方(包括别的控件里)都变淡。

### 禁用态的图(4.0 起)

下面这些控件为"不可用"画这个列表的图时,问列表要禁用图(`RenderDisabledIndex`,经由 `tyControls.ImageDraw` 的几个绘制函数),所以列表上设一次,它们都一样:图标按钮一族(`TTyGlyphButton`、`TTySpeedButton`、`TTyGlyphContainerButton`,还有工具条的按钮)、`TTyEditButton` 和文件名、文件夹编辑框、`TTyListView` 的剪切项、`TTyTreeView` 里由 `OnGetImageIndex` 标成变淡的节点、`TTyAdvancedListBox` 和 `TTyListGroupPanel` 的禁用项、数据导航器的禁用按钮。**还没有接上的**:菜单的禁用项、`TTyTabStrip`(和页控件)的禁用页签、`TTyComboBoxEx` 的禁用项,它们暂时还是自己的画法,不理会这三个属性。顺序是:

1. **成对的禁用图。** `DisabledSuffix` 不为空、集合或图标字体里有"名字 + 后缀"这张图时,画它,原样画,不再变淡、不变灰——它本身就是禁用态的美术稿。这张图不必在 `Names` 里。开了 `TintImages` 的列表里,它和别的图一样当蒙版、跟着文字色画。
2. **跟着文字色画的图**(字形、`TintImages` 下的图片):按控件传进来的禁用文字色画,不再变淡变灰——禁用行的文字色已经是禁用的颜色。
3. **其他图**:alpha 降到 `DisabledOpacity`;开了 `DisabledGrayscale` 再变成灰度。

```pascal
VirtualImageList1.DisabledGrayscale := True;   // 禁用的彩色图标画成灰色
VirtualImageList1.DisabledOpacity := 160;      // 比默认的 96 实一些
VirtualImageList1.DisabledSuffix := '_Disabled';
// 集合里有 'save' 和 'save_Disabled':禁用的按钮画 'save_Disabled',原样
```

和 VCL 的区别:VCL 的 `DisabledSuffix` 默认是 `_Disabled`,用来给列表**自己生成的**禁用副本起名(`AddDisabled`);这里它的意思是"去集合里找画好的那张",默认空,所以一个碰巧有 `xxx_Disabled` 这种名字的集合不会自己变了样。`DisabledOpacity` 的默认值是 96 而不是 VCL 的 125,因为 96 是本库一直以来的禁用观感。LCL 原生控件画这个列表时用的是预先画好的正常图加 LCL 自己的禁用效果,这三个属性对它们不起作用。

### 字形图标的颜色(4.0 起)

适用于 `TTyVirtualImageList` 和 `TTyLucideImageList`。

来自 `IconFont` 的字形本身没有颜色,画成什么颜色看 `GlyphColor`:

- **`TyGlyphColorDefault`(默认)**:跟着画它的那一行走。Ty 控件画图标时会把旁边文字的颜色一起传进来,图标就和文字同色:普通行是普通文字色,选中行是选中行的文字色,禁用行是禁用色。换主题、切深色模式都不用再管图标。
- **其他值**:固定用这个颜色。不管放进哪个控件、行处于什么状态,都是它。
- 来自 `Collection` 的**图片**自带颜色,不染色。一棵用彩色文件类型图标的树还是彩色的。只有列表开了 `TintImages`,图片才和字形一样上色。

没有人传文字色的地方,默认值画成不透明黑色:LCL 原生控件(`TToolBar`、`TMainMenu` 等)画的是预先画好的位图,拿不到所在行的颜色;自己写的绘制代码没传颜色时也一样。

会传文字色的控件:

| 控件 | 用的颜色 |
|------|------|
| `TTyTreeView` | 节点行的文字色(`TyTreeNode`)。选中时只有开了 `toFullRowSelect` 才用选中色,否则高亮只盖住标题,图标还在普通底色上。列头图标用列头的文字色 |
| `TTyListView` | 项的文字色(`TyListViewItem`),列头图标用列头的文字色 |
| `TTyAdvancedListBox`、`TTyAdvancedComboBox` | 行的文字色(`TyListItem`),下拉框的输入区用输入区的文字色 |
| `TTyComboBoxEx` | 同上,叠加图标也一样 |
| 网格(`TTyStringGrid` 等) | 列头图标用列头文字色,图片单元格用该单元格的文字色 |
| `TTyListGroupPanel` | 分组行、项各用自己的文字色 |
| 菜单(`TTyMenuBar`、`TTyPopupMenu` 等) | 菜单项的文字色。把本库的列表赋给 LCL 菜单自己的 `Images` 时也一样 |
| `TTyTabSet`、`TTyPageControl` 等标签页 | 标签的文字色 |
| `TTyValueListEditor` | 值那一列的文字色 |
| `TTyDBNavigator` | 按钮图形的颜色 |
| `TTyImage` | 控件自己的文字色(和 `TTyCharImage` 一样) |
| `TTyToolWindowBar` | 图标条每一格的颜色(这个控件一直如此) |

**变淡。** 跟着文字色画的字形不再叠加变淡:禁用行的文字色本身就是禁用色,再淡一次就看不清了。图片和指定了颜色的字形照旧变淡。剪切的列表项(`lisCut`)和 `OnGetImageIndex` 里设了 `Ghosted` 的树节点,文字不变,图标变淡,这时字形和图片一样淡。

**自己画图标**时把文字色作为最后一个参数传进去:

```pascal
Icons.DrawIndex(Canvas, Index, X, Y, 16, False, TextColor);   // 直接画
Bmp := Icons.CachedIndex(Index, 16, TextColor);               // 借用位图,自己合成
```

`tyControls.ImageDraw` 里的 `TyDrawImage`、`TyBlitImageScaled` 等也多了同样的参数。不传就和以前一样。行被画成变淡、而文字没有变淡时(比如剪切的项),传 `TyGhostInk(TextColor)`。

同一个字形按(名字、尺寸、颜色)缓存,最多 `TyGlyphCacheCapacity`(64)份,所以一屏里几种行状态各用各的颜色,不会每行都重新渲染字体。

> **从 3.x 升级。** `GlyphColor` 的默认值从不透明黑色(`$FF000000`)改成了 `TyGlyphColorDefault`。没设过 `GlyphColor` 的列表,放在 Ty 控件里的字形图标会从黑色变成跟随文字色。想保持黑色就把 `GlyphColor` 设成 `$FF000000`。`.lfm` 里已经写了 `GlyphColor` 的不受影响。以前为了适配深色主题、在换主题时改 `GlyphColor` 的代码可以删掉;留着也行,设了具体颜色就一直用那个颜色,只是选中行和禁用行不会跟着变。

### 跟着集合走(4.0 起)

列表订阅了 `Collection` 和 `IconFont` 的变更。集合里加了图、删了图、改了名、换了像素,或者字体的字形映射变了,列表马上重画受影响的项,再通过 LCL 的 `TChangeLink` 通知所有显示它的控件重画。设计期在集合编辑器里加一张图,窗体上的控件立刻就能看到。

- 只有列表**用到的**名字变了才重画。往集合里加一张列表没列出的图,列表什么也不做。
- 控件通知只发一次,而且是在列表重画完之后发:收到通知时每一项都已经是新的。
- **3.x 的行为**:集合改了以后,列表要等下次改 `Names`(或手动调 `Refill`)才更新。从 3.x 升级的代码里为此写的 `Refill` 可以删掉,留着也无害。

### AutoFill(4.0 起)

对应 Delphi `TVirtualImageList.AutoFill`。打开后,列表的 `Names` 就是 `Collection` 里的全部图名,顺序和集合一致(一个名字有多张分辨率时只算一项)。之后集合里加图、改名、删图,`Names` 跟着变;末尾加的图只画新的那一张。

```pascal
Icons.Collection := ImageCollection1;
Icons.AutoFill := True;          // Names = ImageCollection1 里的全部图名
ToolBar1.Images := Icons;
```

- **`Names` 归集合管。** 打开 `AutoFill` 时,代码里改 `Names`(`Names.Add`、`Names.Text := ...`、给 `Names` 赋值)不报错,但不生效,`Names` 保持集合的样子。在对象查看器里改了 `Names` 再按确定会弹出提示:先把 `AutoFill` 设为 `False`(没改直接按确定不会)。从列表的图标浏览器里挑图标也一样:打开前就提示，不改任何东西。
- **集合被删掉时**,列表跟着变空(名字和画好的图都清掉),用它的控件重画一次;整个窗体关闭时不做这一步。
- **不写进 `.lfm`。** 窗体里只记 `AutoFill = True`,名字的来源就是集合;载入时按集合重新填一遍。
- **关掉 `AutoFill`** 时,已经填好的名字留下,从此是列表自己的,会写进 `.lfm`,集合再变也不再跟着变。
- **图标字体不参与自动填充。** 内置图标包有几千个字形,全部画出来给 LCL 控件用要好几秒。字形一律写进 `Names`(这要求 `AutoFill` 为 `False`);`AutoFill` 打开而只有 `IconFont` 没有 `Collection` 的列表是空的。
- **序号跟着集合的顺序。** 在集合里调整图片顺序,列表里的序号也会变。用 `ImageName` 选图标的控件不受影响,只记了 `ImageIndex` 的控件会换成另一张图。

### TintImages(4.0 起)

一套单色图标(比如从设计稿导出的黑色 PNG)放在集合里,想让它们像字形一样跟着主题、选中行、禁用行变色,就打开 `TintImages`。打开后,集合里的每张图只保留 alpha,颜色按字形的规则来:

- 设了 `GlyphColor` 就用 `GlyphColor`;
- 否则用画它的控件传进来的文字色;
- 没人传颜色的地方(LCL 原生控件画的预渲染位图)用不透明黑色。

`TakesHostInk` 对这些图返回 `True`,所以它们和字形一样:跟着文字色画时不再额外变淡。传进来的颜色本身是半透明的(比如 `TyGhostInk` 给的),图也按这个透明度变淡。

默认关闭,集合里的图保持自己的颜色,彩色图标不受影响。字形不管开不开都跟着文字色画。

> **从 3.x 升级。** 3.x 的 `TTyGlyphButton`、`TTyToolBar` 直接引用集合,集合里的图在按钮上总是被整片染成文字色。4.0 起按钮也通过列表取图;要保留以前的样子,给列表开 `TintImages`。

### 批量添加

适用于 `TTyVirtualImageList` 和 `TTyLucideImageList`。

每个新名字都要画图,默认画 4 个尺寸。先设好属性,再用 `BeginUpdate` / `EndUpdate` 包住循环:

```pascal
Icons := TTyLucideImageList.Create(Self);
Icons.DefaultSize := 20;

Icons.Names.BeginUpdate;
try
  for IconName in IconNames do
    Icons.Names.Add(IconName);
finally
  Icons.Names.EndUpdate;
end;
```

已经有字符串列表时,一次写入:

```pascal
Icons.Names.Assign(IconNames);      // 替换全部
Icons.Names.AddStrings(MoreNames);  // 追加
Icons.Names.Text := TyIconHouse + LineEnding + TyIconSearch;
```

光栅图同样处理,先把图片加进集合,再写 `Names`。`AddBitmap` 和 `AddPicture` 只存图,耗时在列表画图这一步。

| 操作 | 会画哪些图标 |
|------|------|
| 在 `Names` 末尾添加 | 只画新增的 |
| `AutoFill` 下往集合末尾加图 | 只画新增的 |
| 在 `Names` 里插入、删除、改名 | 全部 |
| 集合里某个已在列表中的名字换了图、改了名或被删除 | 马上画全部 |
| 集合里加了一张列表没用到的图 | 不画 |
| 改了 `IconFont` 的字形映射、字体族或字体文件 | 马上画全部 |
| 设 `DefaultSize`、`MultiResolution`、`Collection`、`IconFont`、`GlyphColor`、`TintImages` | 马上画全部 |

所以这些属性要在填名字之前设好,否则整个列表会多画一遍。往集合里成批加图、改图时,用集合的 `BeginUpdate` / `EndUpdate` 包起来,列表只更新一次。

只给 Ty 控件用时,可以在填名字之前设 `MultiResolution := False`,只画基础尺寸,快很多。Ty 控件绘制时按需渲染,用不到另外 3 个尺寸。列表要给 LCL 原生控件用时保持默认,否则高 DPI 下图标会被拉伸。

**3.0.4 及更早版本:** 每次改 `Names` 都会重画全部图标,循环 `Names.Add` 的耗时随图标数量平方增长,100 个 Lucide 图标要接近一分钟。在这些版本上一定要用上面的写法。

### 在对象查看器里选图标(4.0 起)

控件的 `ImageName` 在对象查看器里是个下拉框,列出它所用列表里的名字,每个名字前面带着图标。`ImageIndex` 的下拉列出 -1 和列表的每个序号,同样带图标;列表是 `TTyVirtualImageList` 时序号后面还写着名字。两个框都能直接输入,还没进列表的名字也可以先写上。

"它所用的列表",就是控件按名字找图标的那一份:

- 控件自己的 `Images`(`TTyImage`、各种按钮)。按钮自己没设、放在工具栏上时,用工具栏的。
- 标签页用分页控件的;工具窗口用所在栏的,栏没设就用 manager 的。
- 集合里的项用拥有这个集合的控件的:`TTyComboBoxEx` 的行、`TTyTreeView` 的节点、表头的列、工具窗口栏的命令、`TTyListGroupPanel` 的项。`TTyListView` 的项先看 `LargeImages`,没有再看 `SmallImages`。

只有 `TTyVirtualImageList`(包括 `TTyLucideImageList`)有名字。接的是 LCL 的 `TImageList` 时,`ImageName` 的下拉是空的,用 `ImageIndex` 按序号选即可。在 `ImageIndex` 里选了序号,有 `ImageName` 的控件会把对应的名字记进 `ImageName`,窗体文件里存的是名字。

---

## 5. 内存所有权

- **`AddBitmap` 取副本** —— 传入的 `TBGRABitmap` 被 `Duplicate`;调用方之后可自由释放 / 复用自己那份。
- **集合拥有 master** —— 每张 master 由集合持有,`Clear` / 析构时全部释放,无泄漏。
- **`GetBitmap` / `RenderIndex` 返回值归调用方** —— 用完必须 `Free`(见示例)。它们返回的是缓存渲染的**副本**,可以随意就地修改。
- **`GetCachedBitmap` / `CachedIndex` 返回值是借用的** —— 归集合的渲染缓存所有(字形归列表自己的缓存):**不要 `Free`、不要改像素**,blit 完即弃,别跨下一次调用继续持有(可能已被 LRU 淘汰或因变更失效)。绘制路径用它可以做到每个图标零分配、零重采样。
- **`Draw` / `DrawIndex` 自行管理** —— 走借用路径直接绘制,调用方无需理会;淡化时内部自建并释放一份副本,缓存不受污染。

---

## 6. 代码示例

```pascal
uses Graphics, BGRABitmap, BGRABitmapTypes, tyControls.ImageCollection;

var
  Coll: TTyImageCollection;
  VList: TTyVirtualImageList;
  Src, Bmp: TBGRABitmap;
begin
  Coll := TTyImageCollection.Create(Self);

  // 从 TBGRABitmap 添加(集合取副本,调用方可释放自己那份)
  Src := TBGRABitmap.Create(64, 64, BGRAWhite);
  try
    Coll.AddBitmap('logo', Src);
  finally
    Src.Free;
  end;

  // 从 TPicture 添加(PNG/BMP/JPG 均可)
  // Coll.AddPicture('avatar', SomePicture);

  // 按目标像素尺寸取图 —— 返回值归调用方
  Bmp := Coll.GetBitmap('logo', 24);   // 24x24,居中于透明方块
  try
    Bmp.Draw(Canvas, 8, 8, False);
  finally
    Bmp.Free;
  end;

  // 虚拟列表:引用集合,按名字暴露有序子集
  VList := TTyVirtualImageList.Create(Self);
  VList.Collection := Coll;
  VList.DefaultSize := 20;
  VList.Names.Add('logo');
  VList.Names.Add('avatar');

  // LCL 签名:(画布, X, Y, 序号)——按 DefaultSize 绘制第 0 项到 (40, 8)
  VList.Draw(Canvas, 40, 8, 0);

  // 同一项的"不可用"观感(剪切 / 禁用):只淡 alpha,不改颜色。注意是 Enabled=False
  VList.Draw(Canvas, 80, 8, 0, False);

  // 需要指定像素尺寸时用 DrawIndex:(画布, 序号, X, Y, 尺寸)
  VList.DrawIndex(Canvas, 0, 120, 8, 32);
end;
```

---

## 7. 注意事项

- **矢量 vs 光栅:** 单色、需任意缩放的图标放 [[TTyIconFont]](矢量按需光栅化),照片 / 真彩位图放集合(保留 master、按 DPI 缩放);两种都通过 `TTyVirtualImageList` 交给控件。要把一张图当**可视控件**摆到界面上,用 [[TTyImage]]。
- **DPI 感知:** `GetBitmap` / `GetCachedBitmap` / `RenderIndex` / `CachedIndex` 的 `ASizePx` 是**设备(物理)像素**;`TTyVirtualImageList.DefaultSize` 是**逻辑**像素,消费方应自行乘以缩放因子后再传给渲染方法。
- **宽高比:** 缩放采用 **contain**(整图适配方块,不裁剪),多余区域为透明——非方形 master 会有透明留白带。
- **永不为 nil / 永不抛异常:** 缺失名字、坏索引、`ASizePx <= 0`、未设 `Collection` 等均安全返回空透明位图(`Draw` 直接安全空操作),消费方可无条件 blit。
- **headless 安全:** 纯逻辑 + BGRA 光栅操作,无窗口句柄、无计时器依赖,可在无 GUI 的 fpcunit 中完整测试。
- **`Count` 不是 `Images.Count`:** 前者数**名字**,后者数**母版**。多分辨率下两者必然不等,`for i := 0 to Coll.Count - 1 do Coll.Images[i]` 是错的——要遍历名字用 `NameOf(i)`,要遍历母版用 `Images[i]`。
- **`.lfm` 会变大:** 像素以 base64 PNG 存进窗体文件(每张母版一段)。这是为了让窗体能在 IDE 里打开、让 diff 看得出改了哪个图标而付的代价(见 §3.5)。图标多、分辨率多时 `.lfm` 相应变大;真正巨大的图集仍应在运行期从外部资源加载。
- **同名 = 同一图像的不同分辨率:** 名字**不是**唯一键(`Images` 里可以有多项同名)。`AddBitmap` 会替换该名字下的**全部**母版,只想加一个分辨率要用 `AddMasterBitmap`。
