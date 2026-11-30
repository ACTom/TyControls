# TTyColorToolButton

## 1. 概述

TTyColorToolButton 是文字颜色、高亮、填充这类**颜色工具按钮**:

- 图标下面有一条色条,显示点下去会用的颜色(`SelectedColor`);
- 点按钮,应用这个颜色;
- 点右边的箭头,按钮下方弹出一张颜色卡片(`Palette`,一个 `TTyColorPalette`),和按钮左边对齐;
- 在卡片里选了颜色,它就成为 `SelectedColor`,色条跟着变,卡片关上,并立刻应用。

「应用」做三件事,按这个顺序:按钮的 `Action` 有 published 的 `Color` 属性时(富文本的颜色动作就有),先把 `SelectedColor` 写进去;再触发 `OnApplyColor`;最后是普通的点击(`OnClick`,或者执行动作)。所以绑定了这类动作的颜色按钮不用写代码。

卡片的设置(显示哪几段、用哪些颜色、各段文字)是按钮的子属性:在对象检查器里展开 `Palette` 编辑,存进窗体文件里按钮的那一段。什么都没改的卡片不写任何东西。

它是 `TTyToolButton` 一族:放在 `TTyToolBar` 上和工具栏里别的按钮一样排列,放在别的容器上也能用。

---

## 2. 单元与 typeKey

| 项目 | 值 |
|------|-----|
| 单元 | `tyControls.ColorToolButton` |
| 基类 | `TTyCustomToolButton` |
| 实现类 | `TTyCustomColorToolButton`(`TTyColorToolButton` 只发布属性) |
| typeKey | `'TyButton'`,和工具按钮一样;卡片是 `TyPopover` 里的 `TyColorPalette` |

没有自己的令牌。色条的高度和离图标的距离是 `--colorbar-height` / `--colorbar-gap`(见[工具栏](toolbar.md)),卡片的尺寸是 `--colorpalette-*`(见[颜色卡片](colorpalette.md))。卡片的外框、底色是颜色卡片自己的(`TyColorPalette`);外面那层弹出窗口去掉了内边距和边框,只剩窗口的圆角形状(`TyPopover` 的 `border-radius`)。

```pascal
uses tyControls.ColorToolButton;
```

---

## 3. 属性 / 方法 / 事件

| 成员 | 说明 |
|------|------|
| `SelectedColor: TColor` | 点按钮应用的颜色,也是色条的颜色,默认 `clDefault`。`clDefault` 是「自动」:色条用文字色画,卡片标「自动」一行;`clNone` 是「无颜色」:色条画成空心框,卡片标「无颜色」一行。两个值原样交给 `OnApplyColor` 和动作。写它会更新色条和卡片里的标记,变了触发 `OnChange`(读窗体时不触发);**不会**写动作的 `Color`,只有应用才写。 |
| `Palette: TTyColorPalette` | 卡片。属性见 [TTyColorPalette](colorpalette.md)。它的 `SelectedColor` 跟着按钮走,不存;位置、大小、Tab 顺序归弹出卡片管,也不存。在代码里改 `Palette.SelectedColor`,按钮的 `SelectedColor` 跟着变。 |
| `Style` | `tbsDropDown`(默认:点按钮应用,点箭头弹卡片)或 `tbsButtonDrop`(点哪里都弹卡片,在卡片里选色才应用)。设成别的样式按 `tbsDropDown` 处理。 |
| `ShowColorBar` | 默认 `True`。色条的颜色就是 `SelectedColor`,所以这里不发布 `ColorBarColor`。 |
| `ApplyColor` | 像点按钮一样应用 `SelectedColor`:写动作的 `Color`、`OnApplyColor`、`OnClick` / 执行动作。按钮禁用时什么都不做。 |
| `DropDown` / `CloseUp` / `DroppedDown` | 弹出卡片 / 关上卡片 / 卡片是否开着。 |
| `OnApplyColor(Sender, AColor)` | 应用了一个颜色:点了按钮,或在卡片里选了颜色。这时动作的 `Color` 已经写好,`OnClick` 和动作还没执行。 |
| `OnChange` | `SelectedColor` 变了。 |

不发布 `DropdownMenu`、`DropdownPopover`、`OnArrowClick`:箭头弹的是自己的卡片。`Grouped`、`AllowAllUp`、`Down` 只对 `tbsCheck` 有意义,也不发布。

### 和动作怎么配

- 动作的 `Color` 要是 published、整数类型(`TColor` 就是)。按钮用 RTTI 写它,不依赖富文本单元,别的动作类只要有这样一个属性也一样。
- 按钮**不会**在绑定动作或读窗体时改动作的颜色,也不会从动作读颜色。两边开始时各是各的值:要一致,就在窗体里把两个都设好(比如按钮 `SelectedColor = clRed`、动作 `Color = clRed`)。用户点过一次按钮或在卡片里选过一次颜色之后,按钮的 `SelectedColor` 就是准的,动作的 `Color` 每次应用前都会被它覆盖。
- 动作没有 `Color` 属性时,应用就是普通地执行动作。

---

## 4. 交互

- **点按钮的主体**:应用。卡片开着时,先关上卡片再应用。
- **点箭头**:卡片开着就关上,关着就打开。关卡片的那一下不会又把它打开。
- **`Alt+↓`**:按钮有焦点时打开 / 关上卡片(工具按钮默认 `TabStop = False`,平时不拿焦点);从键盘打开时卡片拿到焦点,可以用方向键选色(见颜色卡片的键盘操作)。`Esc` 关上卡片。
- **卡片的位置**:按钮正下方,左边和按钮左边对齐,没有箭头;下面放不下就翻到上面。弹出卡片本身不会按从右到左镜像,所以 `BiDiMode = bdRightToLeft` 的按钮改用右边对齐(`ppBottomRight`),卡片也跟着镜像。
- **其他颜色…**:先关上卡片,再打开取色对话框;选好的颜色成为 `SelectedColor` 并应用。

---

## 5. 代码示例

全在窗体文件里:

```
object BtnTextColor: TTyColorToolButton
  Action = ActTextColor
  IconFont = LucideFont
  GlyphName = 'baseline'
  ShowCaption = False
  SelectedColor = clRed
end
object BtnHighlight: TTyColorToolButton
  Action = ActHighlight
  IconFont = LucideFont
  GlyphName = 'highlighter'
  ShowCaption = False
  SelectedColor = clYellow
  Palette.Sections = [cpsNoColor, cpsTheme, cpsStandard, cpsRecent, cpsMoreColors]
end
```

不绑动作时,在 `OnApplyColor` 里用颜色:

```pascal
procedure TForm1.BtnFillApplyColor(Sender: TObject; AColor: TColor);
begin
  if AColor = clNone then
    Shape1.StyleOverride := ''
  else
    Shape1.StyleOverride := 'background: ' + TyColorToHex(TyColorFromLCL(AColor), False) + ';';
end;
```

---

## 6. 注意事项

- **`clDefault` 和 `clNone` 不是颜色**:`OnApplyColor` 里先判断这两个值。富文本的颜色动作自己认识它们。
- **卡片只在弹出时有父控件**:关着的时候 `Palette.Parent` 是 `nil`,没有窗口句柄;要在代码里量它,用 `GetPreferredSize`。
- **最近使用的颜色**是卡片的,在内存里,不进窗体文件(见颜色卡片)。
