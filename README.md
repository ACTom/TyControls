# TyControls

Lazarus 自绘控件库。222 个控件全部由 BGRABitmap 绘制,外观由 `.tycss` 文本主题统一控制,在 Windows、Linux、macOS 上显示效果完全一致。

> **English:** [README.en.md](README.en.md) · **更新日志:** [CHANGELOG.md](CHANGELOG.md)

![admin 示例:后台管理的分析页](docs/images/admin.png)

### Modern 桌面应用

| | | |
|---|---|---|
| **mail** 文件夹、邮件列表、阅读窗格<br>![邮件](docs/images/modern-mail.png) | **music** 专辑、播放队列、进度和音量<br>![音乐播放器](docs/images/modern-music.png) | **files** 文件夹树、多标签、路径导航、预览<br>![文件管理](docs/images/modern-files.png) |
| **message** 会话列表和聊天窗口<br>![即时通讯](docs/images/modern-message.png) | **calendar** 周视图和日程<br>![日历](docs/images/modern-calendar.png) | **recipes** 按份数换算用料、分步做法<br>![菜谱](docs/images/modern-recipes.png) |

`examples/modern/` 下的 9 个桌面应用都用 Modern 密度(`tdModern`)和自己的样式表,都能切亮暗。每个应用每个视图的亮色、暗色截图都在[图库](docs/gallery.md)里。

### 同一个程序,只换一个主题名

| `classic` | `win11` | `material3` |
|---|---|---|
| ![classic 主题](docs/images/skin-classic.png) | ![win11 主题](docs/images/skin-win11.png) | ![material3 主题](docs/images/skin-material3.png) |

三张图是同一个窗口、同一份代码,只改了主题名。主题不只换配色:`classic` 下按钮是立体边框、方角、渐变标题带。全部内置主题的对照见[图库](docs/gallery.md)。

### 亮 / 暗 / 图片主题

| 亮色 | 暗色 | `green`(图片主题) |
|---|---|---|
| ![亮色](docs/images/demo-light.png) | ![暗色](docs/images/demo-dark.png) | ![绿色图片主题](docs/images/demo-green.png) |

亮暗是同一个主题文件里的两套 `@mode` 取值,可跟随操作系统。`green` 是照片背景加半透明控件的图片主题。

### 几个控件的样子

| | | |
|---|---|---|
| **`TTyStringGrid`** 按列指定编辑器:复选、星级、取色、按钮<br>![数据网格](docs/images/grid.png) | **`TTyTreeView`** 虚拟树、多列、三态复选<br>![虚拟树](docs/images/treeview.png) | **富输入控件** 数值 / 货币 / 掩码 / 滑块 / 计算器<br>![富输入](docs/images/inputs.png) |
| **`TTyChart`** 折线、柱状、饼图、环形图<br>![图表](docs/images/chart.png) | **`TTyRibbon`** 功能区、快速访问栏、Alt 键提示<br>![功能区](docs/images/ribbon.png) | **`TTyCalendar`** 周数、今日高亮、可选日期范围<br>![日历](docs/images/calendar.png) |
| **`TTyDBGrid`** 绑数据集的表格:勾选、查找下拉、格式化金额、多选<br>![数据表格](docs/images/dbgrid.png) | **`TTyPropertyGrid`** 属性表格:点哪个控件就检查哪个,改了直接写回<br>![属性表格](docs/images/propertygrid.png) | **多滑块 TrackBar** 区间、多值、渐变色标<br>![多滑块](docs/images/trackbar.png) |

每个示例每个标签页的亮色、暗色截图都在[图库](docs/gallery.md)里。

---

## 特性

- **222 个控件**:按钮、输入、列表、数据网格、虚拟树、Ribbon、日历、Shell 文件浏览、26 个自绘对话框、24 个数据感知控件,一套配齐
- **数据感知控件**:单独的 `tycontrols_db` 包,24 个控件绑上 `TDataSource` 的字段就能用,其中数据表格 `TTyDBGrid` 的行为照 LCL `TDBGrid`
- **打印对话框**:单独的 `tycontrols_print` 包,打印、打印机设置、页面设置三个对话框跟着主题走,读写 Lazarus 的 `Printer`
- **属性表格**:`TTyPropertyGrid` 在程序运行时列出任意对象的 published 属性,改了直接写回,可多选、按名字过滤、分类显示
- **终端**:`TTyTerminalView` 照 xterm.js 解析输出、编码按键;示例里接上 ConPTY / PTY 就是一个能用的 shell 窗口
- **能派生**:大多数控件分成 `TTyCustomXxx`(实现,不发布属性)和 `TTyXxx`(面板上那个)两层,包装自己的控件时只露想露的属性;派生类自动沿用父类的主题样式,也能登记自己的主题键单独换肤,见 [subclassing.md](docs/subclassing.md)
- **三平台一致**:完全自绘,不包装原生控件,同一份代码在三个平台上渲染出同样的界面
- **主题换肤**:17 个内置主题一个属性切换,支持运行时热切换、跟随系统明暗和强调色;主题是文本文件,改外观不用重编译
- **经典与现代两种风格**:从 Win95 / XP 的立体风到 Win11 / Material 的扁平风都能做,控件密度也可整体切换
- **HiDPI**:矢量绘制,任意缩放比例下清晰;跨屏拖动自动适配新 DPI
- **设计器支持完整**:组件面板拖放、容器控件直接拖入、主题效果设计期可见、File → New 工程模板
- **内置 2022 个矢量图标**(Lucide),按名字取用,不用则不占体积
- **中英文界面**,gettext `.po` 翻译
- **一万多个单元测试**,全套无内存泄漏

## 支持平台

| 平台 | Widgetset |
|---|---|
| Windows | Win32 / Win64 |
| Linux | GTK2、Qt5、Qt6;GTK3 部分支持(Wayland 下有[已知问题](docs/known-issues.md)) |
| macOS | Cocoa |

依赖:Lazarus 3.0+、FPC 3.2.2+、BGRABitmap(OPM 包名 `BGRABitmapPack`)。

---

## 快速开始

**1. 安装包**

Lazarus 里打开 `tycontrols_dt.lpk`,点 **Use → Install**,IDE 重新编译并重启。运行期包 `tycontrols.lpk`、数据感知控件包 `tycontrols_db.lpk` 和打印对话框包 `tycontrols_print.lpk` 作为依赖自动安装。

**2. 新建工程**

**File → New… → Project → TyControls 应用程序**

模板生成的主窗体已带自绘标题栏和样式控制器,控件直接放在窗体上。3.x 的窗体把控件放在 `Surface` 里,4.x 照常能用,迁移办法见 [TTyForm 文档](docs/controls/ttyform.md)。给已有工程加窗体用 **File → New… → Form → TyControls 窗体**;要做能嵌进别处的视图,用 **TyControls Frame**(`TTyFrame`,见 [frame.md](docs/controls/frame.md))。

**3. 换主题**

选中窗体上的 `TTyStyleController`,把 `ThemeName` 改成任意内置主题名。设计器里立即生效,运行时改同一个属性即热切换。模板生成的 `.lpr` 已在启动时调用 `TyRegisterBuiltinThemes`;用别的方式建的工程也要加上这一行,否则按名字选的内置主题只在设计器里生效。

完整步骤见 [docs/getting-started.md](docs/getting-started.md)。

---

## 控件清单

222 个控件,分 17 个组件面板分页。每个控件的属性、事件、主题键说明见 **[docs/controls/](docs/controls/)**。

### 核心 · `TyControls`(2)

| 控件 | 说明 |
|---|---|
| `TTyStyleController` | 样式控制器:加载主题、切换密度、跟随系统亮暗 |
| `TTyNativeStyler` | 让原生 / 第三方 LCL 控件跟随当前主题着色 |

### 按钮 · `TyControls Buttons`(8)

| 控件 | 说明 |
|---|---|
| `TTyButton` | 按钮,支持 primary / danger / ghost 变体和数字徽标 |
| `TTyGlyphButton` | 带图标的按钮 |
| `TTyGlyphContainerButton` | 只放图标的方形按钮,常用于工具条 |
| `TTySpeedButton` | 可保持按下态的快捷按钮 |
| `TTyDropDownButton` | 分裂按钮:左半执行、右半展开菜单 |
| `TTyMenuButton` | 整个按钮都是下拉触发器 |
| `TTyColorButton` | 显示并选择颜色的按钮 |
| `TTyButtonGroup` | 分段按钮条,相邻段共边、单选 |

### 标签与标记 · `TyControls Labels`(7)

| 控件 | 说明 |
|---|---|
| `TTyLabel` | 文本标签,支持自动换行(含中日韩逐字断行)和助记符 |
| `TTyHtmlLabel` | 支持行内 HTML 子集(粗体 / 斜体 / 链接 / 颜色)的标签 |
| `TTyLinkLabel` | 超链接文字 |
| `TTyShadowLabel` | 带投影的标签 |
| `TTyGlowLabel` | 带发光描边的标签 |
| `TTyTag` | 可关闭的标签胶囊 |
| `TTyBadge` | 数字 / 圆点角标,可吸附到任意控件 |

### 文本与数值输入 · `TyControls Edits`(23)

| 控件 | 说明 |
|---|---|
| `TTyEdit` | 单行文本框:选区、剪贴板、词级导航 |
| `TTyLabeledEdit` | 带标签的单行文本框，标签可放在上、下、左、右四侧 |
| `TTyMemo` | 多行文本框 |
| `TTyRichEdit` | 富文本编辑：RTF 和纯文本、格式、列表、表格(选中单元格、拖列宽行高、底色、边框、表格属性)、图片、链接和书签，100 MB 的文件也不卡；也能当展示页用——用 `TTyRichBuilder` 在代码里搭首页、帮助页 |
| `TTyRichEditRuler` | 富文本的标尺：缩进和制表位，可以拖动 |
| `TTyTerminalView` | 终端:画程序输出、把按键编码交给宿主,照 xterm.js;可用独立配色方案(读写 Windows Terminal 格式);带内协议钩子与解析器钩子(示例里有 ZModem 收发) |
| `TTySpinEdit` | 整数微调框 |
| `TTyFloatSpinEdit` | 小数微调框,步长可小于 1 |
| `TTyNumericEdit` | 只接受数字的输入框,失焦时千分位格式化 |
| `TTyCurrencyEdit` | 货币输入框 |
| `TTyMaskEdit` | 掩码输入框(电话、身份证、日期等) |
| `TTyURLEdit` | 网址输入框,尾部带打开按钮 |
| `TTyEditButton` | 输入框里带按钮,常见的「…」选择框,按钮可在左侧或右侧,还可以再加一个 |
| `TTyFileNameEdit` | 选择文件的输入框,按钮弹出主题化的打开 / 保存对话框 |
| `TTyDirectoryEdit` | 选择文件夹的输入框,按钮弹出主题化的文件夹选择器 |
| `TTyComboEdit` | 文本框 + 下拉箭头,下拉内容自定义 |
| [`TTySearchBox`](docs/controls/searchbox.md) | 搜索框:回车或点放大镜搜索,可停顿后自动搜索,有文字时显示清除按钮 |
| [`TTyHotKey`](docs/controls/hotkey.md) | 快捷键输入框:按下组合键即设为快捷键,显示随界面语言翻译 |
| `TTyTrackEdit` | 内嵌滑块的数值输入框 |
| `TTyCalcEdit` | 内嵌计算器的输入框 |
| `TTyCalcCurrencyEdit` | 货币版计算器输入框 |
| `TTyCalculator` | 独立计算器面板 |
| `TTyUpDown` | 独立的上下微调按钮,可绑定其他控件 |

### 勾选与开关 · `TyControls Choices`(6)

| 控件 | 说明 |
|---|---|
| `TTyCheckBox` | 复选框,支持三态 |
| `TTyRadioButton` | 单选按钮 |
| `TTyToggleSwitch` | 开关 |
| `TTyRadioGroup` | 带标题框的单选组 |
| `TTyCheckGroup` | 带标题框的复选组 |
| `TTySegmented` | 分段控制器 |

### 列表与下拉 · `TyControls Lists`(17)

| 控件 | 说明 |
|---|---|
| `TTyComboBox` | 下拉框,可编辑,支持前缀补全 |
| `TTyControlList` | 用一个条目模板绘制可滚动的虚拟列表 |
| `TTyControlListButton` | 虚拟列表条目内的按钮 |
| `TTyListBox` | 列表框 |
| `TTyCheckListBox` | 每行带复选框的列表 |
| `TTyMRUComboBox` | 记住最近输入的下拉框 |
| `TTyComboBoxEx` | 每项可带图标的下拉框 |
| `TTyOfficeComboBox` | 带分组标题的下拉框 |
| `TTyOfficeListBox` | 带分组标题的列表 |
| `TTyAdvancedComboBox` | 每项两行(标题 + 副标题 + 图标)的下拉框 |
| `TTyAdvancedListBox` | 每项两行的富列表 |
| `TTyCheckComboBox` | 可多选的下拉框 |
| `TTyValueListEditor` | 名/值编辑器:左键右值,每行可指定编辑器 |
| `TTyPropertyGrid` | 属性表格:列出一个对象的 published 属性,改了直接写回 |
| `TTyTransfer` | 双列表穿梭框 |
| `TTyTreeSelect` | 树形下拉选择器 |
| `TTyCascader` | 级联选择器(省 / 市 / 区) |

### 颜色 / 字体 / 文件选择器 · `TyControls Pickers`(12)

| 控件 | 说明 |
|---|---|
| `TTyColorBox` | 颜色下拉框 |
| `TTyColorComboBox` | 颜色下拉框,末尾带「更多…」打开取色对话框 |
| `TTyColorListBox` | 颜色列表 |
| `TTyColorGrid` | 方格调色板 |
| `TTyColorPalette` | 办公软件式的颜色卡片 |
| `TTyLColorPicker` | 亮度条取色器 |
| `TTyHSColorPicker` | 色相 / 饱和度取色器 |
| `TTyFontComboBox` | 字体下拉框,逐项用自身字体预览 |
| `TTyFontListBox` | 字体列表 |
| `TTyFontSizeComboBox` | 字号下拉框 |
| `TTyFilterComboBox` | 文件类型过滤下拉框 |
| `TTyShellComboBox` | 目录下拉框 |

### 仪表与指示器 · `TyControls Gauges`(12)

| 控件 | 说明 |
|---|---|
| `TTyGauge` | 仪表:线性 / 弧形 / 环形 |
| `TTyMeter` | 指针式仪表盘 |
| `TTyLevelMeter` | 电平表,分段点亮 + 峰值保持 |
| `TTyDial` | 旋钮 |
| `TTyGearDial` | 齿轮外圈旋钮 |
| `TTyAnalogClock` | 模拟时钟 |
| `TTyCircularProgress` | 环形进度 |
| `TTyActivityIndicator` | 旋转忙碌指示环 |
| `TTyActivityBar` | 不确定进度条 |
| `TTyGearActivityIndicator` | 齿轮忙碌指示 |
| `TTySparkline` | 迷你趋势图 |
| `TTyRating` | 星级评分 |

### 条状控件 · `TyControls Bars`(19)

| 控件 | 说明 |
|---|---|
| `TTyTrackBar` | 滑块 |
| `TTyRangeTrackBar` | 区间滑块:一条轨道上一个或多个可拖动的区间 |
| `TTyMultiTrackBar` | 多值滑块:每个滑块可单独设颜色、提示和样式,滑块之间可分段着色 |
| `TTyGradientTrackBar` | 渐变色标编辑器:轨道画成渐变,点击加色标、拖出删除、双击改颜色 |
| `TTyProgressBar` | 进度条 |
| `TTyScrollBar` | 滚动条:可随主题或按控件设置闲置时自动淡出(`AutoHide`) |
| `TTyStatusBar` | 状态栏 |
| `TTyToolBar` | 工具条 |
| `TTyToolButton` | 工具条按钮:命令 / 开关 / 下拉 / 分组 / 分隔等六种样式 |
| `TTyColorToolButton` | 颜色工具按钮:图标下有色条,点按钮应用颜色,点箭头弹出颜色卡片 |
| `TTyToolSeparator` | 工具条分隔符 |
| `TTyToolBarEx` | 放不下的按钮自动折进溢出菜单的工具条 |
| `TTyControlBar` | 按宽度自动折行分带的容器 |
| `TTyCoolBar` | 可拖动的带条容器 |
| `TTyAlert` | 内联警告条:信息 / 成功 / 警告 / 错误 |
| `TTyPagination` | 分页器 |
| `TTySteps` | 步骤条 |
| `TTyBreadcrumb` | 面包屑导航 |
| `TTyHeaderControl` | 独立列头条 |

### 容器与布局 · `TyControls Containers`(29)

| 控件 | 说明 |
|---|---|
| `TTyPanel` | 面板 |
| `TTyGroupBox` | 分组框 |
| `TTyCard` | 卡片:标题 / 内容 / 操作 |
| `TTyExPanel` | 可折叠面板 |
| `TTyExPanelActions` | 可折叠面板标题栏里的操作区,放这一节自己的按钮 |
| `TTyPageScroller` | 给一个子控件加两端滚动箭头，内容放不下时才出现 |
| `TTyAccordion` | 把可折叠面板上下堆叠成侧栏的各节,按权重分高度,边界可拖动,布局可保存 |
| `TTyScrollBox` | 滚动容器 |
| `TTyScrollPanel` | 拖到边缘自动滚动的容器 |
| [`TTyGridPanel`](docs/controls/gridpanel.md) | 设计器网格容器,格子可直接拖入控件,可跨列跨行,行列可按内容定长 |
| [`TTyRelativePanel`](docs/controls/relativepanel.md) | 按相对关系布局的容器,规则在对象检查器里设,可参照多个兄弟、两边拉伸 |
| [`TTyFlowPanel`](docs/controls/flowpanel.md) | 流式面板:控件依次排开,放不下自动换行,对应 `TFlowPanel` |
| [`TTyStackPanel`](docs/controls/stackpanel.md) | 堆叠面板:控件一个挨一个排,每个可单独靠左、居中、靠右或拉满,对应 VCL 的 `TStackPanel` |
| `TTyPageControl` | 多页容器,页面可直接拖入控件 |
| `TTyTabSheet` | `TTyPageControl` 的页 |
| `TTyTabSet` | 纯页签条,不承载页面 |
| `TTySplitter` | 分隔条 |
| `TTyBevel` | 凹凸装饰线 |
| `TTyDivider` | 分隔线,可带标题 |
| `TTyPaintPanel` | 自绘面板 |
| `TTySizeBox` | 右下角尺寸手柄 |
| `TTyToolGroupPanel` | 工具分组容器 |
| `TTyListGroupPanel` | 带分组标题的列表容器 |
| `TTySplitView` | 可收起的侧栏:靠边停靠挤开内容,或浮在内容上;收起后整个隐藏或留一条窄边,开合有动画 |
| `TTyNavigationView` | 竖向导航栏:图标加文字、只留图标、图标下加短字三种样式,汉堡按钮收展,放进可收起侧栏时跟着侧栏收展 |
| `TTyTitleBar` | 自绘标题栏,配合 `TTyForm` |
| `TTyEmpty` | 空状态:插画 + 文案 + 操作按钮 |
| `TTyToolWindowBar` | IDE 式侧栏 / 底栏,工具窗口可拖到另一侧、布局可保存 |
| `TTyToolWindowManager` | 工具窗口的跨侧拖动和布局保存 |

### 数据视图 · `TyControls Data Views`(11)

| 控件 | 说明 |
|---|---|
| `TTyStringGrid` | 数据网格:冻结、虚拟化、编辑、筛选、分组、撤销重做 |
| `TTyDrawGrid` | 内容自绘的网格 |
| `TTyTreeView` | 虚拟树,可承载百万节点;多列、三态复选、内联编辑、拖放 |
| `TTyListView` | 列表视图:报表 / 图标 / 平铺等五种视图 + 分组 + 虚拟模式 |
| [`TTyShellChangeNotifier`](docs/controls/shellchangenotifier.md) | 监视目录内的文件更改并通知应用 |
| `TTyShellTreeView` | 文件系统目录树 |
| `TTyShellListView` | 文件系统文件列表 |
| `TTyCalendar` | 日历:日 / 月 / 年下钻 |
| `TTyDateTimePicker` | 日期时间选择器,支持空值 |
| `TTyImageView` | 图片查看器:平移、缩放、滤镜 |
| `TTyPreviewBox` | 文件预览框 |

### 数据感知 · `TyControls Data Controls`(24)

单独的包 `tycontrols_db`,绑 `TDataSource` 的字段即用,外观跟随主题。说明见 [docs/controls/dbcontrols.md](docs/controls/dbcontrols.md),数据表格见 [docs/controls/dbgrid.md](docs/controls/dbgrid.md)。

| 控件 | 说明 |
|---|---|
| `TTyDBNavigator` | 记录导航条:首 / 上 / 下 / 末、插入、删除、编辑、保存、取消、刷新 |
| `TTyDBText` | 显示字段值的标签 |
| `TTyDBEdit` | 绑字段的单行编辑框 |
| `TTyDBMaskEdit` | 带掩码的编辑框,默认用字段的 `EditMask` |
| `TTyDBNumericEdit` | 数值编辑框,按数值读写字段 |
| `TTyDBCurrencyEdit` | 货币编辑框,按数值读写字段 |
| `TTyDBSpinEdit` | 整数微调框 |
| `TTyDBFloatSpinEdit` | 小数微调框 |
| `TTyDBMemo` | 绑备注字段的多行编辑框 |
| `TTyDBCheckBox` | 复选框,`ValueChecked` / `ValueUnchecked` 对应字段值,空值显示灰态 |
| `TTyDBToggleSwitch` | 开关,对应规则同复选框 |
| `TTyDBRadioGroup` | 单选组,`Values` 对应字段值 |
| `TTyDBSegmented` | 分段控制器,`Values` 对应字段值 |
| `TTyDBRating` | 星级评分,绑数值字段 |
| `TTyDBComboBox` | 下拉框,选择或输入字段值 |
| `TTyDBLookupComboBox` | 查找下拉:列另一张表的行,写回键值 |
| `TTyDBListBox` | 列表框,选中项即字段值 |
| `TTyDBLookupListBox` | 查找列表 |
| `TTyDBImage` | 绑 blob 字段的图片,与 LCL `TDBImage` 的存储格式互通 |
| `TTyDBDateTimePicker` | 日期时间选择器,支持空值 |
| `TTyDBCalendar` | 日历,选中的日期能写回字段 |
| [`TTyDBRichEdit`](docs/controls/dbcontrols.md) | 编辑字段中的富文本或纯文本 |
| [`TTyDBCtrlGrid`](docs/controls/dbctrlgrid.md) | 为每条记录重复显示一组数据感知控件 |
| `TTyDBGrid` | 数据表格:一行一条记录,就地编辑、插入、删除、多选,行为照 LCL `TDBGrid` |

### 菜单 · `TyControls Menus`(4)

| 控件 | 说明 |
|---|---|
| `TTyMenuBar` | 主菜单栏 |
| `TTyPopupMenu` | 右键菜单 |
| `TTyImagesMenu` | 带图标列的右键菜单,图标取自图像列表 |
| `TTyMenuEx` | 增强右键菜单:在图标列之外加分节标题和侧边横幅 |

### Ribbon · `TyControls Ribbon`(7)

| 控件 | 说明 |
|---|---|
| `TTyRibbon` | Ribbon 主体 |
| `TTyRibbonPage` | Ribbon 页 |
| `TTyRibbonGroup` | 页内功能组 |
| `TTyRibbonAppMenu` | 应用菜单(File)按钮 |
| `TTyRibbonQuickAccess` | 快速访问工具栏 |
| `TTyRibbonGallery` | 图库,可展开成弹出网格 |
| `TTyRibbonBackstage` | 全窗口后台视图 |

### 图像与提示 · `TyControls Images`(11)

| 控件 | 说明 |
|---|---|
| `TTyIconFont` | 图标字体:按码点或名字取矢量图标,随主题着色 |
| `TTyLucideIconFont` | 内置的 Lucide 图标字体,放上就能用 |
| `TTyCharImage` | 把一个图标字形当图片用 |
| `TTyImage` | 图片控件 |
| `TTyGlyphImageList` | 图标字体驱动的图像列表(4.0 起废弃,改用 `TTyVirtualImageList` 的 `IconFont`) |
| `TTyImageCollection` | 多分辨率图像集,按 DPI 取图 |
| `TTyLucideImageList` | 内置 Lucide 图标的图像列表,按名字选图 |
| `TTyVirtualImageList` | 按需生成任意尺寸的图像列表;本身是标准 `TCustomImageList`,可赋给任何控件,支持按名字取图;可自动列出集合里的全部图,集合改了马上跟着变 |
| `TTyHint` | 主题化提示气泡 |
| `TTyBalloonHint` | 带箭头的气球提示 |
| `TTyPopover` | 可承载控件的气泡浮层 |

**内置图标(Lucide)**:加一行 `uses tyControls.Icons.Lucide` 就有 2022 个矢量图标,按名字取用:

```pascal
CharImage1.IconFont  := TyLucideFont;
CharImage1.GlyphName := 'house';
```

字体内嵌在单元里,不用随程序分发文件;不 `uses` 就不进最终程序。组件面板上的 `TTyLucideImageList` 可以直接当图像列表拖放使用。许可为 ISC / MIT,商用无需署名,随发布带上 [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md) 即可。

### 图形与图表 · `TyControls Shapes & Charts`(4)

| 控件 | 说明 |
|---|---|
| `TTyShape` | 矢量形状:矩形 / 圆 / 三角 / 菱形 / 星形等 15 种,支持自定义多边形 |
| `TTyStarShape` | 星形,角数可调 |
| `TTyArrow` | 方向箭头 |
| `TTyChart` | 图表:折线 / 柱状 / 饼图 |

高级图表在独立项目 [TyAdvanceChart](https://github.com/ACTom/TyAdvanceChart) 里。

### 对话框 · `TyControls Dialogs`(26)

| 控件 | 说明 |
|---|---|
| `TTyMessage` | 消息框 |
| `TTyInputDialog` | 文本输入对话框 |
| `TTyPasswordDialog` | 密码输入对话框 |
| `TTyTextDialog` | 多行文本对话框 |
| `TTySelectValueDialog` | 列表单选对话框 |
| `TTySelectPathDialog` | 文件夹选择对话框 |
| `TTyColorDialog` | 取色对话框:HSV / RGB / CMYK / Alpha |
| `TTyFontDialog` | 字体对话框,带实时预览 |
| `TTyFindDialog` | 查找对话框 |
| `TTyReplaceDialog` | 查找替换对话框 |
| `TTyProgressDialog` | 进度对话框 |
| `TTyAboutDialog` | 关于对话框 |
| `TTyOpenDialog` | 打开文件对话框，支持通过 `AutoRefresh` 自动刷新当前文件夹（默认关闭）。[用法](docs/controls/filedialog.md#自动刷新) |
| `TTySaveDialog` | 保存文件对话框，支持通过 `AutoRefresh` 自动刷新当前文件夹（默认关闭）。[用法](docs/controls/filedialog.md#自动刷新) |
| `TTyOpenPictureDialog` | 打开图片对话框,带缩略图 |
| `TTySavePictureDialog` | 保存图片对话框 |
| `TTyOpenPreviewDialog` | 打开对话框 + 自定义预览 |
| `TTySavePreviewDialog` | 保存对话框 + 自定义预览 |
| [`TTyOpenTextFileDialog`](docs/controls/filedialog.md) | 打开文本文件并选择编码 |
| [`TTySaveTextFileDialog`](docs/controls/filedialog.md) | 保存文本文件并选择编码 |
| [`TTyTaskDialog`](docs/controls/taskdialog.md) | 显示命令链接、单选项、详细信息和进度 |
| `TTyNotification` | 角落通知,自动消失 |
| `TTyIconBrowserDialog` | 图标浏览器 |
| `TTyPrintDialog` | 打印对话框(`tycontrols_print` 包),见 [printdialog.md](docs/controls/printdialog.md) |
| `TTyPrinterSetupDialog` | 打印机设置对话框(`tycontrols_print` 包),见 [printersetupdialog.md](docs/controls/printersetupdialog.md) |
| `TTyPageSetupDialog` | 页面设置对话框,带页面预览(`tycontrols_print` 包),见 [pagesetupdialog.md](docs/controls/pagesetupdialog.md) |

几个大控件的完整能力见各自文档:[grid.md](docs/controls/grid.md)(`TTyStringGrid`)· [treeview.md](docs/controls/treeview.md)(`TTyTreeView`)· [ttyform.md](docs/controls/ttyform.md)(`TTyForm`)· [dbgrid.md](docs/controls/dbgrid.md)(`TTyDBGrid`)· [propertygrid.md](docs/controls/propertygrid.md)(`TTyPropertyGrid`)· [terminal.md](docs/controls/terminal.md)(`TTyTerminalView`)· [multitrackbar.md](docs/controls/multitrackbar.md)(多滑块)。

---

## 主题

内置主题编译进二进制,程序不用带 `themes/` 文件夹就能按名切换:

| 主题 | 说明 |
|---|---|
| `default` | 中性基底,亮暗同文件 |
| `system` | 跟随操作系统亮暗和强调色 |
| `win11` `win10` `xp` `classic` `aero` | Windows 各代风格 |
| `macos` `adwaita` `breeze` `ubuntu` | macOS 与 Linux 桌面风格 |
| `material3` `fluent` `antdesign` `bootstrap` | 常见设计体系 |
| `office` | Office 风格 |
| `showcase` | 展示主题 |

另有图片主题 `green`(以文件提供)和 `themes/palettes/` 调色板。所有主题共用同一套语义变量,`--accent` 可在运行时覆盖成任意品牌色。

写自己的主题见 [docs/themes.md](docs/themes.md),`.tycss` 语言参考见 [docs/tycss-reference.md](docs/tycss-reference.md)。

写主题可以用仓库里的主题编辑器 `tools/themebuilder`:边写边看预览,也可以接大模型用一句话起草或修改。用法见 [docs/themebuilder.md](docs/themebuilder.md)。

---

## 示例

62 个示例均可用 `lazbuild examples/<分组>/<名称>/<工程>.lpi` 独立构建。`examples/classic/` 下有 53 个经典示例，`examples/modern/` 下有 9 个使用 Modern 密度（`tdModern`）的桌面应用。界面跟随系统语言显示中文或英文。经典示例可以在标题栏切换主题和亮暗模式，Modern 示例各有自己的样式表，也能切换亮暗模式。

**Modern 桌面应用**(`examples/modern/`)

| 示例 | 内容 |
|---|---|
| [admin](examples/modern/admin/) | 后台管理:分组侧边导航(分析、系统管理、日志、监控、工作流等),用户和角色表格、分页、图表,编辑记录和停用确认的对话框,强调色;分步填写的新建申请(树形选择、级联选择、穿梭框),带审批进度、标签和评分的我的申请,告警中心(警告条、弹出通知、气泡确认、通知铃铛角标) |
| [board](examples/modern/board/) | 项目看板:待办、进行中、审核中、已完成四列任务,按标签筛选、搜索,编辑任务和清单 |
| [calendar](examples/modern/calendar/) | 日历:月视图和周视图,勾选要显示的日历,新建、编辑、删除日程(全天、起止时间、地点、备注) |
| [chat](examples/modern/chat/) | 聊天与联系人:会话列表、分组联系人、表情菜单、设置窗口,可选 Enter 或 Ctrl+Enter 发送 |
| [files](examples/modern/files/) | 文件管理:文件夹树、多标签、路径导航条、详细信息和图标两种视图,右侧预览图片和文本;自带一套示例文件夹 |
| [mail](examples/modern/mail/) | 邮件:文件夹、邮件列表、阅读窗格,星标、已读未读、归档、删除和恢复,写信和回复(只在本地"发送") |
| [message](examples/modern/message/) | 即时通讯:聊天、通讯录、收藏、发现四页,加好友、联系人备注和权限,图片和 PDF 附件的预览与另存 |
| [music](examples/modern/music/) | 音乐播放器:专辑和全部曲目、搜索、播放队列、进度和音量;在 Windows 上播放自带的 WAV 曲目,也能打开本地 WAV 文件 |
| [recipes](examples/modern/recipes/) | 菜谱:卡片式菜谱列表、搜索和分类筛选、按份数换算用料、分步做法、购物清单 |

**综合示例**

| 示例 | 内容 |
|---|---|
| [dbcontrols](examples/classic/dbcontrols/) | 在同一张内存表上浏览和编辑字段、查找、照片、重复记录卡片（`TTyDBCtrlGrid`）和富文本（`TTyDBRichEdit`） |
| [dbgrid](examples/classic/dbgrid/) | 数据表格:一千条订单,设计期列(勾选、查找、备注、金额格式),标题点击排序,多选删除,只读开关 |
| [demo](examples/classic/demo/) | 综合演示:五十多种常用控件放在一个窗口里,工具栏切主题、亮暗、强调色、密度,可监视主题文件改动 |
| [dialogs](examples/classic/dialogs/) | 消息、输入、取色、字体、查找替换、进度、关于、图标浏览器，以及带命令链接和详情的任务对话框 |
| [grid](examples/classic/grid/) | 数据网格:冻结 / 百万行 / 排序筛选分组 / 15 种编辑器 / 撤销重做 |
| [listview](examples/classic/listview/) | 五种视图、分组、十万行虚拟模式，以及用 `TTyControlList` 的单个行模板显示可交互的列表 |
| [propertygrid](examples/classic/propertygrid/) | 属性表格:点哪个控件就检查哪个,Ctrl+点击多选,改了直接写回;按名字过滤、分类、只看可写的、显示事件,给字符串表格增删列 |
| [ribbon](examples/classic/ribbon/) | 用 Ribbon 搭的文本编辑器:功能区、应用菜单、快速访问栏、上下文页、Alt 键提示 |
| [rtl](examples/classic/rtl/) | 从右往左镜像与双向文本 |
| [terminal](examples/classic/terminal/) | 终端:asciicast 回放、真 shell(ConPTY / PTY / 管道)、ZModem 收发、换肤、配色方案、键码面板 |
| [theming](examples/classic/theming/) | 主题系统:自定义主题文件、强调色、跟随系统、密度、热重载、叠加样式层 |
| [toolwindows](examples/classic/toolwindows/) | IDE 式工作台:左右侧栏 + 底栏、跨侧拖动、保存 / 恢复布局 |
| [transitions](examples/classic/transitions/) | 滑入 / 淡入过渡 |
| [treeview](examples/classic/treeview/) | 虚拟树:百万节点 / 多列 / 复选 / 内联编辑 / 拖放 |

**按控件和用途分类的示例**

| 示例 | 内容 |
|---|---|
| [button](examples/classic/button/) | `TTyButton`:主按钮 / 危险 / 幽灵变体、默认与取消键、数字徽标、AutoSize |
| [buttons](examples/classic/buttons/) | 其他按钮:图标按钮、分组切换、分裂按钮与菜单按钮、取色按钮、分段按钮条 |
| [calendar](examples/classic/calendar/) | `TTyCalendar`:周数、只读、可选日期范围 |
| [chart](examples/classic/chart/) | `TTyChart`:折线、柱状、饼图、环形图,图例、数值标签、悬停提示、点击命中 |
| [checkbox](examples/classic/checkbox/) | `TTyCheckBox`:三态、禁用、`OnClick` 与 `OnChange` 的区别、助记符 |
| [chromeoverlay](examples/classic/chromeoverlay/) | 容器外框保持在子控件上面:卡片、面板、分组框、滚动框、可折叠面板、分页控件;开关前后对比,测重画耗时 |
| [combobox](examples/classic/combobox/) | `TTyComboBox`:只读下拉、可编辑前缀补全、程序控制展开收起 |
| [containers](examples/classic/containers/) | 布局与导航，包括流式和堆叠布局、网格跨行列、相对布局、可收起侧栏和导航视图，以及分隔线、分组面板和 CoolBar |
| [datetimepicker](examples/classic/datetimepicker/) | 日期、时间、可空、只读、范围、系统格式和按 15 分钟步进的 12 小时时间滚轮 |
| [edit](examples/classic/edit/) | 带标签的输入框、密码、选区与撤销、搜索筛选、快捷键录入、双按钮输入框和数值表达式 |
| [filedialog](examples/classic/filedialog/) | 文件和图片对话框、自定义预览、自动刷新，以及按选定编码打开和保存文本 |
| [gauge](examples/classic/gauge/) | 仪表一族:弧形 / 环形 / 线性仪表、指针表、电平表、旋钮、时钟、迷你趋势图、星级、忙碌指示 |
| [groupbox](examples/classic/groupbox/) | `TTyGroupBox`:标题对齐、无标题样式、助记符 |
| [hint](examples/classic/hint/) | 主题化提示与气球提示:四种图标、自动消失、常驻、贴屏幕边缘时翻转 |
| [htmllabel](examples/classic/htmllabel/) | `TTyHtmlLabel`:行内标记与链接、换行、AutoSize |
| [icons](examples/classic/icons/) | 图标与图片:图标字体、内置 Lucide 图标、图像列表、`TTyImage` 的缩放方式 |
| [imageview](examples/classic/imageview/) | `TTyImageView`:平移缩放、适应窗口、无损滤镜 |
| [inputs](examples/classic/inputs/) | 富输入控件:数值、货币、掩码、网址、带按钮的输入框、选择文件和文件夹、滑块输入、颜色字体选择、各种下拉和列表、名值编辑器 |
| [label](examples/classic/label/) | `TTyLabel`:对齐、透明、AutoSize、自动换行、垂直位置、助记符 |
| [labels](examples/classic/labels/) | 链接标签、投影标签、发光标签 |
| [listbox](examples/classic/listbox/) | `TTyListBox`:多选、排序、行高、程序选择与滚动 |
| [memo](examples/classic/memo/) | `TTyMemo`:换行、只读、撤销重做、剪贴板、Tab 与回车键处理、长度上限、滚动条 |
| [richedit](examples/classic/richedit/) | `TTyRichEdit`:一个小写字板——动作做的菜单和工具栏、标尺、状态栏、打开保存 RTF 和纯文本、链接和书签、表格工具("表格"菜单、工具栏上的边框和底色、"表格属性"窗体)、示例文档，还有一个用代码搭的页面，分别当帮助页和首页显示 |
| [menu](examples/classic/menu/) | 菜单栏、增强右键菜单、普通主题菜单,以及双击标题栏卷起窗口 |
| [panel](examples/classic/panel/) | `TTyPanel`:嵌套、标题对齐、`StyleOverride`、提示与点击 |
| [printdialogs](examples/classic/printdialogs/) | 打印、打印机设置和页面设置对话框。依赖可选的 `tycontrols_print` 包，示例不会发送打印任务 |
| [progressbar](examples/classic/progressbar/) | `TTyProgressBar`:动画、竖向、任意范围、点击定位、禁用 |
| [radiobutton](examples/classic/radiobutton/) | `TTyRadioButton`:分组、`GroupIndex`、助记符、`StyleOverride` |
| [scrollbar](examples/classic/scrollbar/) | `TTyScrollBar`:各种滚动手势、`OnScroll` 改写目标值、滑块动画、闲置自动隐藏 |
| [shapes](examples/classic/shapes/) | 形状控件 + `StyleOverride` |
| [shell](examples/classic/shell/) | 目录树、文件列表、位置栏、类型过滤、自动刷新，以及在独立的临时目录试用 `TTyShellChangeNotifier` |
| [spinedit](examples/classic/spinedit/) | 整数与小数微调框:范围、步长、对齐、只读、超范围时的处理 |
| [splitter](examples/classic/splitter/) | `TTySplitter`:左右上下分隔、限制窗格尺寸、松开鼠标才落位 |
| [statusbar](examples/classic/statusbar/) | `TTyStatusBar`:多面板、尺寸手柄、简单模式、运行时增删面板 |
| [tabcontrol](examples/classic/tabcontrol/) | `TTyPageControl`:增删页、关闭按钮、隐藏页签条 |
| [tabset](examples/classic/tabset/) | `TTyTabSet`:拖动排序、关闭、禁选某页、溢出滚动、助记符 |
| [toggleswitch](examples/classic/toggleswitch/) | `TTyToggleSwitch`:禁用、`OnChange` 与 `OnClick`、关闭动画、键盘操作 |
| [toolbar](examples/classic/toolbar/) | 自动折行、扁平与立体、六种工具按钮、下拉菜单、自绘按钮，以及用 `TTyPageScroller` 滚动较宽的工具条 |
| [trackbar](examples/classic/trackbar/) | 滑块:单滑块的刻度、数值和键盘操作,以及区间滑块、多值滑块、渐变色标编辑器 |

---

## 文档

| 文档 | 内容 |
|---|---|
| [getting-started.md](docs/getting-started.md) | 安装、第一个窗体、主题、HiDPI |
| [controls/](docs/controls/) | 逐控件 API 说明 |
| [themes.md](docs/themes.md) | 写自己的主题 |
| [tycss-reference.md](docs/tycss-reference.md) | `.tycss` 语言参考 |
| [themebuilder.md](docs/themebuilder.md) | 主题编辑器的用法 |
| [events.md](docs/events.md) | 通用事件约定 |
| [subclassing.md](docs/subclassing.md) | 从 `TTyCustomXxx` 派生自己的控件；从 3.0 升级 |
| [rtl.md](docs/rtl.md) | 双向文本与右到左布局 |
| [vcl-migration.md](docs/vcl-migration.md) | 从 Delphi VCL 迁移窗体，用文档页签替换 MDI 子窗口 |
| [lcl-differences.md](docs/lcl-differences.md) | 与 LCL 的有意差异(移植时留意) |
| [known-issues.md](docs/known-issues.md) | 已知问题 |
| [CHANGELOG.md](CHANGELOG.md) | 更新日志 |
| [CONTRIBUTING.md](CONTRIBUTING.md) | 报告问题、功能建议、提交代码、路线图 |

---

## 界面语言

库自带中英文界面。LCL 的 `SetDefaultLang` 只加载应用自己的 `.po`,库的翻译要多加一行:

```pascal
uses ..., LCLTranslator;

SetDefaultLang('', LangDir);                                                        // 应用
TranslateUnitResourceStringsEx('', LangDir, 'tycontrols', 'tyControls.StrConsts');  // 控件库
```

部署时把 `languages/tycontrols.<语言>.po` 与应用自己的 `.po` 放在同一个 `languages/` 目录。注意几点:

- 部署文件名是 `tycontrols.<语言>.po`,由源码里的 `tycontrols.strconsts.<语言>.po` 改名而来。第三个参数必须传 `'tycontrols'`(不能带点,LCL 会把点号后面当扩展名剥掉),第四个参数传真实单元名 `tyControls.StrConsts`。
- 英文部署也要带 `tycontrols.en.po`,它是日历和日期框的月份、星期名跟随应用语言的开关。
- 用了数据感知控件(`tycontrols_db`)的,再加一行 `TranslateUnitResourceStringsEx('', LangDir, 'tycontrols_db', 'tyControls.DB.StrConsts')`,部署 `tycontrols.db.strconsts.<语言>.po` 改名后的 `tycontrols_db.<语言>.po`。
- 用了打印对话框(`tycontrols_print`)的,同样再加一行 `TranslateUnitResourceStringsEx('', LangDir, 'tycontrols_print', 'tyControls.Print.StrConsts')`,部署 `tycontrols.print.strconsts.<语言>.po` 改名后的 `tycontrols_print.<语言>.po`。

完整示例见 [examples/classic/demo](examples/classic/demo/)。

---

## 许可

修改版 LGPL,与 FPC RTL / LCL / BGRABitmap 相同:可以静态链接进闭源商业软件分发;修改库本身的源码时,修改部分需以同样许可开放。

完整条款见 [COPYING.modifiedLGPL.txt](COPYING.modifiedLGPL.txt) 与 [COPYING.LGPL.txt](COPYING.LGPL.txt)。
