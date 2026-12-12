# TTyToggleSwitch — API 参考

## 1. 概述

`TTyToggleSwitch` 是 TyControls 库中的主题化开关控件，继承自 `TTyCustomControl`。外观为一个胶囊形（pill）轨道加一个可滑动的圆形旋钮，左侧为 OFF、右侧为 ON。点击或按空格键触发切换（空格键在松开时生效，按住不放也只切换一次）；`Checked` 属性反映当前状态，`OnChange` 在值变化时触发。

---

## 2. 单元与 typeKey

| 项目 | 值 |
|------|-----|
| 单元 | `tyControls.ToggleSwitch` |
| typeKey（轨道） | `TyToggleSwitch` |
| typeKey（旋钮子部件） | `TyToggleKnob` |
| 基类 | `TTyCustomControl`（继承自 `TCustomControl`） |
| 默认尺寸 | 44 × 24（逻辑像素） |

```pascal
uses tyControls.ToggleSwitch;
```

---

## 3. 属性表

### published 属性

| 属性 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `Checked` | `Boolean` | `False` | 当前开关状态。写入时若值变化则触发重绘并调用 `OnChange`（已定义 `default False`，可参与 DFM 差量存储）。挂了 `Action` 时跟着动作的 `Checked` 走；鼠标点击和空格键都会执行动作并触发 `OnClick`。 |
| `Caption` | `string` | `''` | **（API parity 新增）** 开关**右侧**的文字标签，就是控件本身的 `Caption`（所以动作的标题会显示出来）；放到窗体上时不会自动取成控件名。为空（默认）时只渲染裸开关；非空时开关被约束到左侧固定宽度区（按高度推导的 44:24 比例），文字在右侧左对齐、垂直居中绘制。 |
| `ShowStateCaption` | `Boolean` | `False` | （#424，对应 VCL 的同名属性）在开关旁边显示状态文字：开着显示 `StateCaptions.CaptionOn`，关着显示 `CaptionOff`。状态文字紧挨着开关，`Caption`（有的话）排在它后面；状态文字那一格按两句里较宽的那句留宽度，所以拨动开关时后面的标题不会跟着挪。`AutoSize` 和最小宽度都把这一格算进去。默认关（VCL 默认开）：已经放在窗体上的开关不会凭空多出文字。 |
| `StateCaptions` | `TTyToggleSwitchStateCaptions` | `CaptionOn = '开'/'On'`、`CaptionOff = '关'/'Off'` | （#424）两句状态文字。默认值来自资源字符串 `rsTyToggleSwitchOn` / `rsTyToggleSwitchOff`，跟着库的翻译走；只有改过的那句才写进窗体文件，所以英文界面设计的窗体在中文下显示中文。 |
| `Alignment` | `TLeftRight` | `taRightJustify` | （#424，VCL 和复选框都用这个名字和类型）文字在哪一边。`taRightJustify`（默认，和以前一样）：开关在左边，文字在右边；`taLeftJustify`：开关挪到**右边缘**，状态文字紧挨在它左边，`Caption` 从左边缘开始——就是设置页里常见的「Wi-Fi ……… 开 [开关]」那一行。 |
| `ReadOnly` | `Boolean` | `False` | （#424，对应 VCL 的同名属性）用户拨不动：鼠标点击、空格键、快捷键都不起作用，也不触发 `OnChange` / `OnClick`；但外观照常（不是禁用的样子），也照样能获得焦点、在 Tab 顺序里。代码改 `Checked`、调 `Toggle` 和动作照常生效。数据感知的 `TTyDBToggleSwitch` 用自己的 `ReadOnly`（数据链接的只读）。 |
| `OnChange` | `TNotifyEvent` | `nil` | `Checked` 值发生变化时触发（无论是点击、按键还是直接赋值）。 |
| `Align` | `TAlign` | — | 父容器内的停靠方式。 |
| `Anchors` | `TAnchors` | — | 锚点布局。 |
| `StyleClass` | `string` | `''` | CSS 变体类名。 |
| `Controller` | `TTyCustomStyleController` | `nil`（全局默认） | 关联的样式控制器。 |
| `OnClick` | `TNotifyEvent` | `nil` | 点击时触发（在 `Toggle` 完成后由 `inherited Click` 触发）。 |

### 继承的通用成员

TTyToggleSwitch 继承自 `TTyCustomControl`（`tyControls.Base`）的通用状态机制。**构造时自动设置 `TabStop := True`**，支持 Tab 键导航。**基线事件集**（Tier A + Tier B）全部暴露——见 [../events.md](../events.md)。

---

## 4. 方法与事件

### public 方法

#### `procedure Toggle`

将 `Checked` 切换为相反值（等价于 `SetChecked(not FChecked)`）。`Click` 内部调用此方法，空格键松开时也经 `Click` 走到这里。

### 交互

| 操作 | 行为 |
|------|------|
| 鼠标左键点击 | 调用 `Toggle`，然后触发 `OnClick` |
| 空格键（`VK_SPACE`） | 按下时消费按键（`Key := 0`）并等着；松开时走 `Click`：切换并触发 `OnClick`，和点击一样。按住不放（键盘自动重复）也只切换一次；按着键时焦点移走就不切换 |
| `Enter` | 不处理，交给窗体的默认按钮，和原生复选框一样 |

---

## 5. 状态与主题

### 状态

`TTyToggleSwitch` 的 `CurrentStates` 已重写：**`Checked = True` 时额外添加 `tysActive` 状态**，即 ON 状态通过 `:active` 伪类在主题中表达。

| 状态 | 触发条件 |
|------|----------|
| `:hover` | 鼠标悬停 |
| `:focus` | 获得键盘焦点 |
| `:active` | 鼠标左键按下，**或** `Checked = True`（ON 状态） |
| `:disabled` | `Enabled = False` |

> **主题写法要点：** 若要区分"按下中"和"已选中 ON"，目前两者共用 `:active`，无法在 CSS 层面区分。通常 ON 状态与按下状态使用相同的强调色视觉即可。

### 渲染细节

- **轨道：** 使用 `TyToggleSwitch` 样式规则绘制背景与边框；若主题未声明 `border-radius`，引擎自动使用控件高度的一半（胶囊形）。支持 `:hover`（Batch ④，悬停时轨道略深）、`:active`（ON 或按下）、`:focus`、`:disabled`。
- **旋钮：是独立子部件 typeKey `TyToggleKnob`（Batch ④，tier-a 着色面）。** 旋钮的填充色取 `TyToggleKnob` 的 `background`（默认 `#FFFFFF`），圆角取其 `border-radius`（默认 `12px`），不再借用 `TyToggleSwitch` 的 `color`。旋钮在 OFF 时位于轨道左侧，ON 时位于右侧；边距为 3 逻辑像素（DPI 缩放）。
- **旋钮圆角钳制：** `TyToggleKnob.border-radius` 经 `TyClampRadius` 钳到旋钮逻辑半径（`旋钮边长/2`）。默认 44×24 开关下旋钮半径约 9px，`Min(12, 9) = 9` → 仍是完整圆。把 token 调小即可得到圆角方块旋钮，超大值不会让旋钮越出自身轮廓。

### light.tycss 示例规则

```css
TyToggleSwitch {
  background: darken(--surface, 18%);  /* OFF 时轨道颜色 */
  color: #FFFFFF;                      /* （tier-b 字形墨色；本控件旋钮已改走 TyToggleKnob） */
  border-radius: 12px;                 /* 可省略，默认取高度/2 */
}
TyToggleSwitch:active {
  background: var(--accent);          /* ON 时轨道变蓝（含"按下中"） */
}
TyToggleSwitch:hover {
  background: darken(--surface, 22%); /* 悬停时轨道略深（Batch ④） */
}
TyToggleSwitch:focus    { outline: 2px var(--focus-ring); }
TyToggleSwitch:disabled { opacity: 0.5; }

/* 旋钮由独立子部件 typeKey 着色（tier-a 着色面） */
TyToggleKnob { background: #FFFFFF; border-radius: 12px; }
```

---

## 6. 代码示例

```pascal
uses
  tyControls.Controller, tyControls.ToggleSwitch;

// 加载主题
TyDefaultController.LoadTheme('themes/light.tycss');

// 创建开关
var SW: TTyToggleSwitch;
SW := TTyToggleSwitch.Create(Self);
SW.Parent := Self;
SW.SetBounds(24, 24, 44, 24);
SW.Checked := False;
SW.OnChange := @OnSwitchChanged;

procedure TMainForm.OnSwitchChanged(Sender: TObject);
begin
  if (Sender as TTyToggleSwitch).Checked then
    ShowMessage('已开启')
  else
    ShowMessage('已关闭');
end;

// 代码直接切换
SW.Toggle;         // 等价于 SW.Checked := not SW.Checked
SW.Checked := True; // 直接设为 ON
```

完整可运行示例参见 `examples/classic/toggleswitch/umain.pas`。

---

## 7. 状态过渡动画 (v1.10)

`TTyToggleSwitch` 支持旋钮在 关/开 之间平滑滑动的过渡动画，由 `tyControls.Animation` 单元的 `TTyAnimator` 驱动。

### 开关属性

| 属性 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `AnimationsEnabled` | `Boolean` | `True` | 是否启用旋钮滑动动画。**public 属性，不 published**（不写入 `.lfm`），需在代码中设置。 |

> 这是唯一的动画开关。**没有**单独的时长 / 缓动曲线属性可供配置——时长与缓动在控件内部固定（见下）。

> **默认值变更（batch⑤+⑥）：** `AnimationsEnabled` 的默认值由早前的 `False` 改为 **`True`**——开箱即有旋钮滑动手感。需要完全静态的外观时在代码中显式置 `False` 即可。注意无窗口（headless）下无论开关与否旋钮都会**瞬间吸附到终位**（见「行为」），因此既有的逐像素测试不受默认值翻转影响。

### 行为

- **启用（`True`，默认）且控件已分配窗口句柄（`HandleAllocated`）时：** 切换 `Checked` 会让旋钮从当前位置平滑滑向新位置，而不是瞬间跳变。
- **关闭（`False`）：** 切换 `Checked` 时旋钮**瞬间吸附**到目标位置（关→左、开→右）。逐像素绘制结果与状态严格对应。
- 控件尚无窗口句柄（headless / 设计器）时，无论开关如何都按"瞬间吸附"处理（**headless-snap**），保证测试确定性。

### 实现细节

- **驱动方式：** 启用动画后，控件按需创建一个内部 `TTimer`（`Interval = 16`，约 60fps），在 `OnTimer` 中按经过的毫秒数推进动画；动画走完（旋钮抵达目标）后定时器自动停止。`TTyAnimator` 本身不持有时钟，只接受显式的毫秒步进，因此动画逻辑可在测试中确定性地驱动。
- **时长：** 一次完整的 关↔开 滑动约 **120ms**。
- **缓动曲线：** `teEaseOutCubic`（先快后慢的减速曲线 `1 - (1 - t)³`），旋钮接近终点时减速，手感更自然。
- 旋钮几何位置由纯函数 `TyToggleKnobX` 在 关位（OffX）与 开位（OnX）之间按动画的缓动进度（`Eased`）线性插值得到。

```pascal
var SW: TTyToggleSwitch;
SW := TTyToggleSwitch.Create(Self);
SW.Parent := Self;
// AnimationsEnabled 默认即为 True（旋钮滑动动画，需在有窗口句柄时生效）；
// 如需静态外观可显式关闭：SW.AnimationsEnabled := False;
SW.Checked := True;             // 旋钮平滑滑到右侧（约 120ms）
```

---

## 8. 注意事项

1. **ON 状态映射 `:active`：** `CurrentStates` 重写会在 `Checked = True` 时加入 `tysActive`，因此主题中 `TyToggleSwitch:active { }` 规则同时覆盖"鼠标按下"和"已选中 ON"两种情形。需要在主题中区分时，建议通过 `StyleClass` 变体实现（如 `.on`），但需在代码中手动同步 `StyleClass`。
2. **旋钮颜色来自子部件 typeKey `TyToggleKnob`（Batch ④）：** 旋钮的填充色与圆角取 `TyToggleKnob` 的 `background` / `border-radius`（默认白色、`12px`），不再借用 `TyToggleSwitch` 的 `color`。常见配置为 `TyToggleKnob { background: #FFFFFF; }`（白色旋钮）以在彩色轨道上提供对比。默认值与早前借用 `color` 渲染时一致，老主题升级后旋钮外观不变。
3. **OnChange 在直接赋值时也触发：** 无论通过 `Toggle()`、点击、按键还是直接 `Checked := Value`，只要值变化，`OnChange` 就会被调用。这些路径都经过受保护的虚方法 `ChangeChecked`，子类覆盖它可以在翻转之前拦下（不调 inherited 就不变、不发事件），或者在之后做事；`TTyDBToggleSwitch` 就是在这里写字段的。
4. **DFM 序列化：** `Checked` 声明了 `default False`，值为 `False` 时不写入 `.lfm`；值为 `True` 时写入。
5. **默认尺寸偏小：** 默认宽 44、高 24 是最小可用尺寸；在高分屏或需要触控操作的场景下，建议放大到 56 × 28 或更大。
