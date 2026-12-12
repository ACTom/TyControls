# TTyActivityIndicator

## 1. 概述

TTyActivityIndicator 是**不确定态忙碌指示器**(spinner),继承自 `TTyGraphicControl`。默认在一个淡色轨道环上,一段 accent 弧持续旋转,表示"正在处理、时长未知"。4.0 起另有 VCL `TActivityIndicator` 的五种动画(转动的圆点、扇区环、辐条、刷新箭头,见 §3.1),速度可调。全部由 BGRABitmap `Canvas2D` 抗锯齿绘制,跨平台像素一致,颜色取自主题。用于加载 / 等待场景(与表示确定进度的 [TTyCircularProgress](circularprogress.md) 相对)。

库里另有两种忙碌动画,各是一个控件:[TTyGearActivityIndicator](gearactivityindicator.md)(转动的齿轮)和 [TTyActivityBar](activitybar.md)(一条横条上来回滑的色块)。

---

## 2. 单元与 typeKey

| 项目 | 值 |
|------|-----|
| 单元 | `tyControls.ActivityIndicator` |
| `GetStyleTypeKey` 返回值 | `'TyActivityIndicator'`(轨道环)|

### 子部件 typeKey

子部件键在代码里由 `GetStyleTypeKey + 'Fill'` 拼出,与盒键绑死、不会各自漂移。

| typeKey | 绘制什么 | 读取的样式属性 |
|---------|----------|----------------|
| `TyActivityIndicator` | 暗的部分:淡色整环、没亮的扇区和辐条 | `background` |
| `TyActivityIndicatorFill` | 亮的部分:旋转的弧、圆点、亮的扇区和辐条、刷新箭头 | `background` |

令牌 `--activity-indicator-color` 不是 `transparent` 时,亮的部分改用它(`IndicatorColor` 属性写的就是它,见 §3)。

本控件**不再复用** `TyGauge` / `TyGaugeFill`。忙碌指示器与数据展示是两类东西:它常被调暗、常画在模态遮罩上需要浅色压深色、扁平风格还常要求 track **完全透明**——轨道被钉死在仪表的 sunk-track token 上时这些都写不出来。

> 主题作者注意:base 层按 typeKey **全有或全无**地回落。只覆盖了 `TyGauge` 的第三方主题**不会**覆盖到 `TyActivityIndicator` / `TyActivityIndicatorFill`;需要在皮肤里补上这两条选择器。
> 子部件以**空状态集**解析,`TyActivityIndicatorFill:hover` / `:disabled` 之类的选择器不会生效;伪类只对盒键有效。
> 本控件不画外框(不走 `DrawFrame`),因此盒键的 `border-*` 目前**不参与绘制**——它只提供 track 环的 `background`。

```pascal
uses tyControls.ActivityIndicator;
```

---

## 3. 属性表

| 属性 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `Active` | `Boolean` | `True` | 是否转动;`False` 时停住(静止显示)。 |
| `IndicatorType` | `TTyActivityIndicatorType` | `aitArc` | 画哪种动画,见 §3.1。 |
| `FrameDelay` | `Word` | `50` | 速度,同 VCL:每帧多少毫秒,越小越快。一圈的时长 = `FrameDelay` × 该动画的帧数(见 §3.1)。最小 1。 |
| `IndicatorSize` | `TTyActivityIndicatorSize` | `aisCustom` | VCL 的预设尺寸:`aisSmall` 24、`aisMedium` 32、`aisLarge` 48、`aisXLarge` 64 像素的正方形,随 DPI 缩放;选了预设,宽高就固定在它上面。`aisCustom` 由 `Width` / `Height` 决定。 |
| `IndicatorColor` | `TColor` | `clDefault` | 亮的部分的颜色。`clDefault` 表示不设,用主题的。系统色按设置那一刻的 RGB 记下。 |
| `Thickness` | `Integer` | `6` | 弧、扇区环的宽度,辐条和刷新箭头的笔宽,圆点的直径(逻辑像素,经 `Painter.Scale` 缩放)。 |
| `Sweep` | `Integer` | `270` | 弧和刷新箭头的长度(度,夹紧到 10..350)。其余几种是整圈或圆点,不读它。 |

继承:`Align` / `Anchors` / `StyleClass` / `StyleOverride` / `Controller`。

只读:`Angle: Double`(弧和刷新箭头当前转到的角度)、`Phase: Double`(一圈里走到哪了,0..1)、`CycleMs: Integer`(一圈多少毫秒)、`CurrentStep`(分步动画当前是第几步)、`IndicatorColorInForce`(亮的部分此刻的颜色)。

`IndicatorColor` 不单独存进窗体文件:它是控件自己 `StyleOverride` 里的 `--activity-indicator-color`,和 `TTyRichEdit.PaperColor` 一样。

### 3.1 动画种类

| `IndicatorType` | 画什么 | 帧数(一圈) | 默认一圈 |
|---|---|---|---|
| `aitArc` | 淡色整环上转一段弧(一直以来的样子) | 22 | 1.1 秒 |
| `aitMomentumDots` | 五个圆点绕圈跑,顶上慢、底下快,跑完一圈在顶上聚齐再出发(Windows 8 / 10 的样子) | 40 | 2 秒 |
| `aitRotatingSector` | 八个扇区组成的环,亮的一格往前走,后面跟着两格渐暗 | 16 | 0.8 秒 |
| `aitSectorRing` | 扇区一格一格亮起,亮满后再一格一格暗下去 | 32 | 1.6 秒 |
| `aitRotatingLines` | 十二根辐条,最亮的一根往前走,后面的逐根变淡 | 24 | 1.2 秒 |
| `aitRefresh` | 一个刷新箭头(长 `Sweep` 的弧加箭头)在转 | 22 | 1.1 秒 |

后五种是 VCL 13 的 `TActivityIndicator` 的全部种类。VCL 用的是黑、白两套位图帧,这里是矢量,颜色跟主题走,任何大小、任何 DPI 都清晰。扇区和辐条按步跳(八格、十二根),和 VCL 一样;其余几种平滑转动。

---

## 4. 事件

暴露 `TTyGraphicControl` 基线事件集(无自有事件)。见 [../events.md](../events.md)。

---

## 5. 状态与主题

暗的部分来自 `TyActivityIndicator`,亮的部分来自 `TyActivityIndicatorFill`(或 `--activity-indicator-color`)。弧和刷新箭头从 `Angle` 起画;`Angle` 等由内部 `TTimer` 推进。

**转动条件:** 只有 `Active` **且**控件看得见、正在绘制(父窗口有句柄)、不在窗体设计器里时才转;**无句柄(headless / 渲染测试)时静止**——保证像素测试稳定。藏起来以后计时器在下一拍自己停,再显示时由绘制重新启动。

**刷新频率:** 平滑的几种每 16 毫秒左右重画一次;分步的几种一步重画一次(默认 100 毫秒),不白画一样的画面。

---

## 6. 代码示例

```pascal
uses tyControls.Controller, tyControls.ActivityIndicator;

var Spin: TTyActivityIndicator;
Spin := TTyActivityIndicator.Create(Self);
Spin.Parent := Self;
Spin.IndicatorType := aitMomentumDots;
Spin.IndicatorSize := aisLarge;         // 48 × 48
Spin.FrameDelay := 35;                  // 快一些
Spin.IndicatorColor := clWhite;         // 画在深色遮罩上
// 忙碌时转,空闲时停
Spin.Active := Working;
```

从 VCL 移植:`Animate` 对应这里的 `Active`(注意默认值不同:VCL 默认不转,这里默认转);`IndicatorColor` 的 `aicBlack` / `aicWhite` / `aicCustom` 加 `IndicatorCustomColor`,这里是一个 `TColor`,不设就跟主题。

---

## 7. 注意事项

- **确定 vs 不确定:** 已知进度用 [TTyCircularProgress](circularprogress.md);未知时长用本控件。
- **纯逻辑可测:** 角度推进 `TyActivityAdvance(cur, ms, periodMs)`、圆点位置 `TyActivityMomentumDots(phase, …)`、扇区和辐条的亮度 `TyActivityPartLevel(type, index, count, step)` 都是纯函数,已单元测试(`test.activityindicator`、`test.activityindicator.types`)。
- **停转即省电:** `Active := False` 会停掉内部计时器。
- **预设尺寸不存宽高之外的东西:** 选了 `aisLarge` 之类,宽高仍照常写进窗体文件;控件在任何 DPI 下都按预设重新算,不会因为换显示器被缩放两次。
- **主题驱动:** 颜色取自 `TyActivityIndicator` / `TyActivityIndicatorFill` 和 `--activity-indicator-color`,不硬编码。改本控件外观请改这些——**不要**去改 `TyGauge`,那会连带改掉仪表 / 时钟 / 评分等一整族控件。
