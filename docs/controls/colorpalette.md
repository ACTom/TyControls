# TTyColorPalette

## 1. 概述

TTyColorPalette 是一张**颜色卡片**,就是办公软件里字体颜色按钮下拉出来的那种:从上到下依次是

- 「自动」一行(给出 `clDefault`)和「无颜色」一行(给出 `clNone`);
- 主题颜色:一行基础色,每个基础色下面一列自动生成的浅色、深色变体(`VariantRows` 行,默认 5);
- 标准色:一行或几行;
- 最近使用的颜色:经「其他颜色…」选过的颜色,有了才显示;
- 一条分隔线和「其他颜色…」一行。

每一段都能用 `Sections` 关掉,关掉的段不占地方。两套颜色(`ThemeColors`、`StandardColors`)都是集合,在对象检查器里编辑,和默认值不同时存进窗体文件。它是一个自绘控件,可以直接放在窗体上,也可以当弹出卡片的内容。

卡片的外框、底色、文字色来自主题;色块的颜色是**数据**,按字面值绘制,不跟着皮肤变。

---

## 2. 单元与 typeKey

| 项目 | 值 |
|------|-----|
| 单元 | `tyControls.ColorPalette` |
| 基类 | `TTyCustomControl`(窗口化自绘控件)|
| 实现类 | `TTyCustomColorPalette`(`TTyColorPalette` 只发布属性) |
| typeKey | `'TyColorPalette'`,在代码里挂到 `TyPanel` 下面:主题没写它的规则时,外框、底色、文字色和面板一样 |

### 令牌

| 令牌 | 默认 | 含义 |
|------|------|------|
| `--colorpalette-swatch-size` | 16px | 色块边长 |
| `--colorpalette-gap` | 4px | 同一行色块之间、非变体行之间的间距 |
| `--colorpalette-section-gap` | 8px | 两段之间的间距;基础色行和变体之间也是这么宽 |
| `--colorpalette-padding` | 8px | 四周内边距(`BorderWidth` 另加) |
| `--colorpalette-row-height` | 26px | 「自动」「无颜色」「其他颜色」三行和各段标题的行高 |
| `--colorpalette-caption-weight` | 不设 = 卡片自己的字重 | 各段标题(「主题颜色」「标准色」「最近使用的颜色」)的字重,`100`–`900`。想要标题加粗,写 `--colorpalette-caption-weight: 700;`;给 `TyColorPalette` 写 `font-weight` 会让卡片上所有文字一起变粗 |

色块描边用卡片的 `border-color`(透明时退回文字色);选中环用 `--accent`;指针下的文字行用 `--surface-hover` 填底;键盘焦点框用 `--focus-ring`。这些令牌都可以写进单个控件的 `StyleOverride`,只改这一张卡片。

```pascal
uses tyControls.ColorPalette;
```

---

## 3. 属性 / 方法 / 事件

| 成员 | 说明 |
|------|------|
| `Sections: TTyColorPaletteSections` | 显示哪几段:`cpsAutomatic`、`cpsNoColor`、`cpsTheme`、`cpsStandard`、`cpsRecent`、`cpsMoreColors`。默认除 `cpsNoColor` 以外都开。 |
| `ThemeColors: TTyColorItems` | 主题颜色的基础色。默认是 Office 当前主题的十色:`FFFFFF 000000 E8E8E8 0E2841 156082 E97132 196B24 0F9ED5 A02B93 4EA72E`。 |
| `StandardColors: TTyColorItems` | 标准色。默认十色:`C00000 FF0000 FFC000 FFFF00 92D050 00B050 00B0F0 0070C0 002060 7030A0`。 |
| `VariantRows: Integer` | 每个主题色下面几行变体,`0..5`,默认 `5`。 |
| `Columns: Integer` | 每行几个色块,默认 `10`,下限 `1`。也是最近使用的颜色最多留几个。 |
| `SelectedColor: TColor` | 标出来的颜色,默认 `clDefault`(标「自动」)。`clNone` 标「无颜色」;别的颜色标阅读顺序里第一个同色的色块;没有就什么都不标。写它会触发 `OnChange`(读窗体时不触发)。 |
| `AutomaticCaption` 等六个 `…Caption` | 各行、各段的文字;空串用库里的文字(随语言)。 |
| `ShowSwatchHints: Boolean` | 每个色块有自己的提示,默认 `True`。控件本身要能显示提示(`ShowHint`,或从窗体继承)。 |
| `AutoSize` | 默认 `True`:大小正好装下显示的各段。 |
| `PickColor(AColor)` | 像点击一样选色:设 `SelectedColor`(变了才触发 `OnChange`),再触发 `OnColorPicked`。 |
| `ChooseMoreColors` | 像点「其他颜色…」一样:先问 `OnMoreColors`,没处理就打开库里的取色对话框(和 `TTyColorButton` 是同一个)。接受的颜色放到最近使用的颜色最前面,然后被选中。 |
| `AddRecentColor(AColor)` / `ClearRecentColors` / `RecentColorCount` / `RecentColor(i)` | 最近使用的颜色:只在内存里,最新的在前、不重复、最多 `Columns` 个;`clDefault`、`clNone`、系统色不收。应用要保存就自己读出来、下次再加回去。 |
| `EntryCount` / `EntryAt(X, Y)` / `EntryRect(i)` / `EntryColor(i)` / `EntryKind(i)` / `EntryHint(i)` | 卡片上的每一项(文字行和色块,按阅读顺序)。绘制和命中测试用的是同一组矩形。 |
| `SelectedEntry` / `FocusedEntry` / `HotEntry` | 标出来的项、键盘所在的项、指针下的项;没有是 `-1`。 |
| `OnChange` | `SelectedColor` 变了。 |
| `OnColorPicked(Sender, AColor)` | 用户选了一个颜色——选的是已经选中的那个也触发。 |
| `OnMoreColors(Sender, var AColor, var AHandled, var AAccepted)` | 点了「其他颜色…」,在库里的对话框之前。`AColor` 进来是起始颜色;`AHandled := True` 不再打开库里的对话框;`AAccepted := True`(连同 `AColor`)选中这个颜色。 |

`TTyColorItem` 有 `Color`(默认 `clBlack`)和 `Hint`(空串就显示 `#RRGGBB`);`TTyColorItems` 有 `Add(AColor, AHint)`、`IndexOfColor`、`AssignColors([...])`、`SameColors([...])`。`TTyColorGrid` 用的是同一个集合。

### 变体怎么算

`tyControls.ColorMath` 里的 `TyColorVariant(ABase, ARow)` 和 `TyColorVariantName(ABase, ARow)`。按基础色的 HSL 亮度 L 分五种:

| 基础色 | 第 1..5 行 |
|---|---|
| 黑(L = 0) | 较浅 50、35、25、15、5 |
| 很深(L < 0.2) | 较浅 90、75、50、25、10 |
| 中间(0.2 ≤ L ≤ 0.8) | 较浅 80、60、40;较深 25、50 |
| 很浅(L > 0.8) | 较深 10、25、50、75、90 |
| 白(L = 1) | 较深 5、15、25、35、50 |

「较浅 p%」保持色相和饱和度,L 变成 `L + (1 − L)·p`;「较深 p%」变成 `L·(1 − p)`。`clDefault`、`clNone`、系统色原样返回。

---

## 4. 交互

- **点击**一项(在同一项上按下又松开):文字行给出 `clDefault` / `clNone`,色块给出它的颜色,「其他颜色…」走 `ChooseMoreColors`。
- **键盘**:整张卡片是一个 Tab 停靠点。方向键在各项之间移动焦点框(左右按阅读顺序,从右到左时对调;上下到上一行、下一行的同一列),`Home` / `End` 到本行第一个 / 最后一个,`Ctrl+Home` / `Ctrl+End` 到第一项 / 最后一项,`Enter` / 空格选中。焦点框只在控件有焦点时画。
- **提示**:色块的提示是它那一项的 `Hint`,空就是 `#RRGGBB`;变体说的是它从哪个基础色来:基础色的 `Hint`(或基础色的 `#RRGGBB`)加上「较浅 40%」这样的名字,比如「#156082, 较浅 80%」。集合里的 `clDefault` / `clNone` 叫「自动」/「无颜色」。文字行和色块之间的空隙没有自己的提示,显示控件的 `Hint`。
- **从右到左**:`BiDiMode = bdRightToLeft` 时整张卡片镜像,第一个色块在最右边。

---

## 5. 代码示例

```pascal
uses tyControls.ColorPalette;

var Pal: TTyColorPalette;
Pal := TTyColorPalette.Create(Self);
Pal.Parent := Self;
Pal.Sections := Pal.Sections + [cpsNoColor];   // 加上「无颜色」
Pal.SelectedColor := clDefault;                 // 标「自动」
Pal.OnColorPicked := @ColorPicked;              // procedure ColorPicked(Sender: TObject; AColor: TColor);

// 自己的一套主题颜色
Pal.ThemeColors.AssignColors([clWhite, clBlack, $00C08000, $000080FF]);
Pal.ThemeColors[2].Hint := 'Brand blue';
```

---

## 6. 注意事项

- **`clDefault` 和 `clNone` 不是黑色**:`SelectedColor = clDefault` 时卡片里关掉了「自动」,就什么都不标,不会去标黑色那一格;`clNone` 同理。处理 `OnColorPicked` 时也要先判断这两个值。
- **颜色是数据**:两套颜色不随皮肤变;暗色主题下色块照样是原来的颜色,只有外框、底色、文字跟着主题走。
- **最近使用的颜色不进窗体文件**:它是运行时的状态。
- **没有弹出功能**:卡片本身不弹出;要做下拉,把它放进 `TTyPopover`。
