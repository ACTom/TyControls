# TyControls

A custom-drawn component library for Lazarus. All 222 controls are rendered with BGRABitmap and styled by `.tycss` text themes, so your UI looks exactly the same on Windows, Linux, and macOS.

> **中文:** [README.md](README.md) · **Changelog:** [CHANGELOG.en.md](CHANGELOG.en.md)

![The admin example: an admin panel's analytics page](docs/images/admin.png)

### Modern desktop apps

| | | |
|---|---|---|
| **mail** folders, message list, reading pane<br>![mail](docs/images/modern-mail.png) | **music** albums, play queue, progress and volume<br>![music player](docs/images/modern-music.png) | **files** folder tree, tabs, path bar, preview<br>![file manager](docs/images/modern-files.png) |
| **message** conversations and a chat<br>![messaging](docs/images/modern-message.png) | **calendar** week view with events<br>![calendar](docs/images/modern-calendar.png) | **recipes** servings-scaled ingredients, step-by-step method<br>![recipes](docs/images/modern-recipes.png) |

The nine desktop apps in `examples/modern/` use the Modern density (`tdModern`) and a style sheet of their own, and all switch between light and dark. Every app, every view, in light and dark: see the [gallery](docs/gallery.en.md).

### Same program, different theme name

| `classic` | `win11` | `material3` |
|---|---|---|
| ![classic theme](docs/images/skin-classic.png) | ![win11 theme](docs/images/skin-win11.png) | ![material3 theme](docs/images/skin-material3.png) |

The three are one window and one code base; only the theme name differs. Themes go beyond colors: under `classic`, buttons get 3D bevels, square corners, and a gradient header band. Every built-in theme side by side: see the [gallery](docs/gallery.en.md).

### Light / dark / image themes

| Light | Dark | `green` (image theme) |
|---|---|---|
| ![light](docs/images/demo-light.png) | ![dark](docs/images/demo-dark.png) | ![green image theme](docs/images/demo-green.png) |

Light and dark are two `@mode` value sets in one theme file and can follow the OS. `green` is an image theme: translucent controls over a photo background.

### A few of the controls

| | | |
|---|---|---|
| **`TTyStringGrid`** per-column editors: check box, rating, colour, button<br>![data grid](docs/images/grid.png) | **`TTyTreeView`** virtual tree, multi-column, tri-state checks<br>![virtual tree](docs/images/treeview.png) | **Rich input controls** numeric / currency / mask / slider / calculator<br>![rich input](docs/images/inputs.png) |
| **`TTyChart`** line, bar, pie, donut<br>![chart](docs/images/chart.png) | **`TTyRibbon`** ribbon, quick access toolbar, Alt key tips<br>![ribbon](docs/images/ribbon.png) | **`TTyCalendar`** week numbers, today highlight, selectable range<br>![calendar](docs/images/calendar.png) |
| **`TTyDBGrid`** a grid on a dataset: check boxes, lookup lists, formatted amounts, multiselect<br>![data-aware grid](docs/images/dbgrid.png) | **`TTyPropertyGrid`** inspects whichever control you click and writes edits back<br>![property grid](docs/images/propertygrid.png) | **Multi-thumb track bars** ranges, several values, gradient stops<br>![multi-thumb track bars](docs/images/trackbar.png) |

Every example, every tab page, in light and dark: see the [gallery](docs/gallery.en.md).

---

## Features

- **222 controls**: buttons, inputs, lists, data grid, virtual tree, Ribbon, calendar, shell file browsing, 26 custom-drawn dialogs and 24 data-aware controls
- **Data-aware controls**: a separate package, `tycontrols_db`, with 24 controls you bind to a `TDataSource` field; the data grid `TTyDBGrid` behaves like LCL's `TDBGrid`
- **Print dialogs**: a separate package, `tycontrols_print`, with themed print, printer setup and page setup dialogs that work on Lazarus's `Printer`
- **Property grid**: `TTyPropertyGrid` lists any object's published properties at run time and writes edits straight back, with multiselect, a name filter and categories
- **Terminal**: `TTyTerminalView` parses output and encodes keys after xterm.js; in the example, hooked up to ConPTY / a PTY, it is a working shell window
- **Made to be subclassed**: most controls come in two layers, `TTyCustomXxx` (the implementation, nothing published) and `TTyXxx` (the one on the palette), so a wrapper shows only the properties you choose; a subclass keeps its parent's theme styling and can register a theme key of its own to be styled separately, see [subclassing.en.md](docs/subclassing.en.md)
- **Identical on all three platforms**: fully custom-drawn, no native control wrapping — one code base renders the same UI everywhere
- **Theming**: 17 built-in themes switched by a single property, with runtime hot-swap and OS light/dark and accent-color following; themes are text files, so restyling needs no recompile
- **Classic and modern looks**: from Win95 / XP bevels to Win11 / Material flat design, with a switchable control-density scale
- **HiDPI**: vector drawing stays crisp at any scale; DPI adapts automatically when dragging across monitors
- **Full designer support**: palette drag-and-drop, container controls you drop into directly, live theme preview at design time, File → New project templates
- **2,022 vector icons built in** (Lucide), referenced by name, zero cost if unused
- **English and Chinese UI**, gettext `.po` translations
- **10,000+ unit tests**, whole suite leak-free

## Supported platforms

| Platform | Widgetset |
|---|---|
| Windows | Win32 / Win64 |
| Linux | GTK2, Qt5, Qt6; GTK3 partially supported ([known issues](docs/known-issues.en.md) under Wayland) |
| macOS | Cocoa |

Requires Lazarus 3.0+, FPC 3.2.2+, and BGRABitmap (OPM package `BGRABitmapPack`).

---

## Quick start

**1. Install the package**

Open `tycontrols_dt.lpk` in Lazarus and click **Use → Install**; the IDE rebuilds and restarts. The runtime packages `tycontrols.lpk`, `tycontrols_db.lpk` (the data-aware controls) and `tycontrols_print.lpk` (the print dialogs) install automatically as dependencies.

**2. New project**

**File → New… → Project → TyControls Application**

The template creates a main form with a custom-drawn title bar and a style controller already wired up; put your controls straight on the form. Forms from 3.x keep their controls in a `Surface`; they still work in 4.x, and the [TTyForm docs](docs/controls/ttyform.md) say how to move them off it. To add a form to an existing project, use **File → New… → Form → TyControls Form**; for a view you embed elsewhere, use **TyControls Frame** (`TTyFrame`, see [frame.md](docs/controls/frame.md)).

**3. Switch themes**

Select the `TTyStyleController` on the form and set `ThemeName` to any built-in theme name. The designer updates immediately; change the same property at runtime to hot-swap. The template's `.lpr` already calls `TyRegisterBuiltinThemes` at startup; a project set up another way needs that line too, or a built-in theme picked by name shows only in the designer.

Full walkthrough: [docs/getting-started.en.md](docs/getting-started.en.md).

---

## Control list

222 controls across 17 palette pages. Per-control properties, events, and theme keys: **[docs/controls/](docs/controls/)**.

### Core · `TyControls` (2)

| Control | Description |
|---|---|
| `TTyStyleController` | Style controller: loads themes, switches density, follows OS light/dark |
| `TTyNativeStyler` | Themes native / third-party LCL controls to match |

### Buttons · `TyControls Buttons` (8)

| Control | Description |
|---|---|
| `TTyButton` | Button with primary / danger / ghost variants and a numeric badge |
| `TTyGlyphButton` | Button with an icon |
| `TTyGlyphContainerButton` | Square icon-only button, typical on toolbars |
| `TTySpeedButton` | Shortcut button that can stay pressed |
| `TTyDropDownButton` | Split button: left half acts, right half opens a menu |
| `TTyMenuButton` | The whole button is the dropdown trigger |
| `TTyColorButton` | Button that shows and picks a color |
| `TTyButtonGroup` | Segmented bar; adjacent segments share edges, one selected |

### Labels & marks · `TyControls Labels` (7)

| Control | Description |
|---|---|
| `TTyLabel` | Text label with word wrap (including per-glyph CJK breaking) and mnemonics |
| `TTyHtmlLabel` | Label supporting an inline HTML subset (bold / italic / link / color) |
| `TTyLinkLabel` | Hyperlink text |
| `TTyShadowLabel` | Label with a drop shadow |
| `TTyGlowLabel` | Label with a glow outline |
| `TTyTag` | Closable tag pill |
| `TTyBadge` | Numeric / dot badge that can attach to any control |

### Text & numeric input · `TyControls Edits` (23)

| Control | Description |
|---|---|
| `TTyEdit` | Single-line edit: selection, clipboard, word navigation |
| `TTyLabeledEdit` | Single-line edit with an attached label on any of its four sides |
| `TTyMemo` | Multi-line edit |
| `TTyRichEdit` | Rich text editing: RTF and plain text, formats, lists, tables (cells selected, columns and rows sized by dragging, shading, borders, table properties), pictures, links and bookmarks; 100 MB files without lag. Also a page to show - a home or help page built from code with `TTyRichBuilder` |
| `TTyRichEditRuler` | The rich edit's ruler: indents and tab stops, draggable |
| `TTyTerminalView` | Terminal: draws a program's output and encodes keys for the host, after xterm.js; its own colour scheme if wanted (reads and writes Windows Terminal's format); hooks for in-band protocols and for the parser (ZModem send and receive in the example) |
| `TTySpinEdit` | Integer spinner |
| `TTyFloatSpinEdit` | Decimal spinner; the step can be less than 1 |
| `TTyNumericEdit` | Digits-only field, group-formatted on blur |
| `TTyCurrencyEdit` | Currency field |
| `TTyMaskEdit` | Masked input (phone, ID, date) |
| `TTyURLEdit` | URL field with a trailing open button |
| `TTyEditButton` | Edit with buttons inside it, the usual "…" picker; the button on the left or the right, and an optional second one |
| `TTyFileNameEdit` | File name edit whose button opens the themed open / save dialog |
| `TTyDirectoryEdit` | Folder edit whose button opens the themed folder picker |
| `TTyComboEdit` | Edit plus a dropdown arrow; you decide what drops down |
| [`TTySearchBox`](docs/controls/searchbox.md) | Search field: Enter or the magnifier searches, optionally after a typing pause; a clear button while there is text |
| [`TTyHotKey`](docs/controls/hotkey.md) | Shortcut field: press a key combination to set it; shown in the UI language |
| `TTyTrackEdit` | Numeric field with an inline slider |
| `TTyCalcEdit` | Field with an inline calculator |
| `TTyCalcCurrencyEdit` | Currency calculator field |
| `TTyCalculator` | Standalone calculator panel |
| `TTyUpDown` | Standalone up/down spinner, bindable to another control |

### Choices & switches · `TyControls Choices` (6)

| Control | Description |
|---|---|
| `TTyCheckBox` | Check box, tri-state capable |
| `TTyRadioButton` | Radio button |
| `TTyToggleSwitch` | Toggle switch |
| `TTyRadioGroup` | Titled radio group |
| `TTyCheckGroup` | Titled check-box group |
| `TTySegmented` | Segmented control |

### Lists & dropdowns · `TyControls Lists` (17)

| Control | Description |
|---|---|
| `TTyComboBox` | Combo box, editable, with prefix autocomplete |
| `TTyControlList` | Virtual list with a single reusable item template |
| `TTyControlListButton` | Button in a virtual list item |
| `TTyListBox` | List box |
| `TTyCheckListBox` | List with a check box per row |
| `TTyMRUComboBox` | Combo box that remembers recent entries |
| `TTyComboBoxEx` | Combo box with a per-item image |
| `TTyOfficeComboBox` | Combo box with group headers |
| `TTyOfficeListBox` | List with group headers |
| `TTyAdvancedComboBox` | Two-line items (title + subtitle + image) |
| `TTyAdvancedListBox` | Rich two-line list |
| `TTyCheckComboBox` | Multi-select combo box |
| `TTyValueListEditor` | Name/value editor: key on the left, value on the right, editor kind per row |
| `TTyPropertyGrid` | Property grid: lists an object's published properties and writes edits straight back |
| `TTyTransfer` | Dual-list transfer |
| `TTyTreeSelect` | Selector whose dropdown is a tree |
| `TTyCascader` | Cascading multi-column selector |

### Color / font / file pickers · `TyControls Pickers` (12)

| Control | Description |
|---|---|
| `TTyColorBox` | Color dropdown |
| `TTyColorComboBox` | Color dropdown with a trailing More… entry opening the color dialog |
| `TTyColorListBox` | Color list |
| `TTyColorGrid` | Swatch grid palette |
| `TTyColorPalette` | Office-style colour card |
| `TTyLColorPicker` | Lightness bar picker |
| `TTyHSColorPicker` | Hue / saturation picker |
| `TTyFontComboBox` | Font dropdown; each item previews in its own typeface |
| `TTyFontListBox` | Font list |
| `TTyFontSizeComboBox` | Font-size dropdown |
| `TTyFilterComboBox` | File-type filter dropdown |
| `TTyShellComboBox` | Directory dropdown |

### Gauges & indicators · `TyControls Gauges` (12)

| Control | Description |
|---|---|
| `TTyGauge` | Gauge: linear / arc / ring |
| `TTyMeter` | Needle gauge |
| `TTyLevelMeter` | VU meter with lit segments and peak hold |
| `TTyDial` | Rotary knob |
| `TTyGearDial` | Knob with a toothed rim |
| `TTyAnalogClock` | Analog clock |
| `TTyCircularProgress` | Ring progress |
| `TTyActivityIndicator` | Spinning busy ring |
| `TTyActivityBar` | Indeterminate progress bar |
| `TTyGearActivityIndicator` | Gear-shaped busy indicator |
| `TTySparkline` | Mini trend chart |
| `TTyRating` | Star rating |

### Bars · `TyControls Bars` (19)

| Control | Description |
|---|---|
| `TTyTrackBar` | Slider |
| `TTyRangeTrackBar` | Range slider: one or more draggable ranges on one track |
| `TTyMultiTrackBar` | Multi-value slider: each thumb with its own colour, hint and style; the stretches between them can be coloured |
| `TTyGradientTrackBar` | Gradient stop editor: the track shows the gradient; click to add a stop, drag one off to remove it, double-click to change its colour |
| `TTyProgressBar` | Progress bar |
| `TTyScrollBar` | Scroll bar; can fade out when idle, per theme or per control (`AutoHide`) |
| `TTyStatusBar` | Status bar |
| `TTyToolBar` | Toolbar |
| `TTyToolButton` | Toolbar button: six styles (command / toggle / dropdown / grouped / separator, …) |
| `TTyColorToolButton` | Colour tool button: a colour bar under the glyph, a click applies the colour, the arrow drops a colour card |
| `TTyToolSeparator` | Toolbar separator |
| `TTyToolBarEx` | Toolbar that folds overflow into a menu |
| `TTyControlBar` | Container that wraps children into bands |
| `TTyCoolBar` | Draggable band container |
| `TTyAlert` | Inline alert: info / success / warning / error |
| `TTyPagination` | Pager |
| `TTySteps` | Step bar |
| `TTyBreadcrumb` | Breadcrumb trail |
| `TTyHeaderControl` | Standalone column header strip |

### Containers & layout · `TyControls Containers` (29)

| Control | Description |
|---|---|
| `TTyPanel` | Panel |
| `TTyGroupBox` | Group box |
| `TTyCard` | Card: title / content / actions |
| `TTyExPanel` | Collapsible panel |
| `TTyExPanelActions` | Action area in a collapsible panel's header, for that section's own buttons |
| `TTyPageScroller` | Scroll arrows at the ends of one child, shown only while it does not fit |
| `TTyAccordion` | Stacks collapsible panels as the sections of a side bar: height shared by weight, draggable boundaries, savable layout |
| `TTyScrollBox` | Scrollable container |
| `TTyScrollPanel` | Container that auto-scrolls near its edges |
| `TTyGridPanel` | Designer grid container; drop controls straight into its cells; cells span columns and rows, tracks can fit their content |
| `TTyRelativePanel` | Layout by relative rules, set in the Object Inspector: several siblings per control, stretching between two edges |
| `TTyFlowPanel` | Flow panel: controls follow each other and wrap when a line is full, like `TFlowPanel` |
| `TTyStackPanel` | Stack panel: controls one after another, each placed at the start, centre or end or stretched, like VCL's `TStackPanel` |
| `TTyPageControl` | Page container; drop controls straight onto its pages |
| `TTyTabSheet` | One page of a `TTyPageControl` |
| `TTyTabSet` | Pure tab strip, hosts no pages |
| `TTySplitter` | Splitter |
| `TTyBevel` | Decorative bevel |
| `TTyDivider` | Divider line, optionally captioned |
| `TTyPaintPanel` | Panel that hands you its canvas |
| `TTySizeBox` | Bottom-right size grip |
| `TTyToolGroupPanel` | Tool group container |
| `TTyListGroupPanel` | List container with group headers |
| `TTySplitView` | Collapsible side pane: docked beside the content or floating over it, closed away or to a narrow strip, animated |
| `TTyNavigationView` | Vertical navigation list: icon and caption, icon only, or icon over a short caption; a menu button collapses it, and in a split view it follows the pane |
| `TTyTitleBar` | Custom-drawn title bar, pairs with `TTyForm` |
| `TTyEmpty` | Empty state: illustration + text + action button |
| `TTyToolWindowBar` | IDE-style side or bottom bar; tool windows move between sides and the layout can be saved |
| `TTyToolWindowManager` | Links the bars: dragging windows across, saving and restoring the layout |

### Data views · `TyControls Data Views` (11)

| Control | Description |
|---|---|
| `TTyStringGrid` | Data grid: freezing, virtualization, editing, filtering, grouping, undo/redo |
| `TTyDrawGrid` | Owner-drawn grid |
| `TTyTreeView` | Virtual tree, million-node capable; multi-column, tri-state checks, inline edit, drag-drop |
| `TTyListView` | List view: report / icon / tile and more, grouping, virtual mode |
| [`TTyShellChangeNotifier`](docs/controls/shellchangenotifier.md) | Notify the application of changes in a directory |
| `TTyShellTreeView` | File-system directory tree |
| `TTyShellListView` | File-system file list |
| `TTyCalendar` | Calendar with day / month / year drill-down |
| `TTyDateTimePicker` | Date-time picker with null-date support |
| `TTyImageView` | Image viewer: pan, zoom, filters |
| `TTyPreviewBox` | File preview pane |

### Data-aware · `TyControls Data Controls` (24)

A separate package, `tycontrols_db`: bind a field of a `TDataSource` and go; the look follows the theme. See [docs/controls/dbcontrols.md](docs/controls/dbcontrols.md), and [docs/controls/dbgrid.md](docs/controls/dbgrid.md) for the grid (both in Chinese).

| Control | Description |
|---|---|
| `TTyDBNavigator` | Record navigator: first / prior / next / last, insert, delete, edit, post, cancel, refresh |
| `TTyDBText` | Label showing a field's value |
| `TTyDBEdit` | Single-line edit bound to a field |
| `TTyDBMaskEdit` | Masked edit; takes the field's `EditMask` by default |
| `TTyDBNumericEdit` | Number edit that reads and writes the field as a number |
| `TTyDBCurrencyEdit` | Currency edit that reads and writes the field as a number |
| `TTyDBSpinEdit` | Integer spin edit |
| `TTyDBFloatSpinEdit` | Decimal spin edit |
| `TTyDBMemo` | Multi-line edit bound to a memo field |
| `TTyDBCheckBox` | Check box; `ValueChecked` / `ValueUnchecked` map the field, NULL shows grayed |
| `TTyDBToggleSwitch` | Switch, mapped like the check box |
| `TTyDBRadioGroup` | Radio group; `Values` map the field |
| `TTyDBSegmented` | Segmented control; `Values` map the field |
| `TTyDBRating` | Star rating bound to a number field |
| `TTyDBComboBox` | Combo box: pick or type the field's value |
| `TTyDBLookupComboBox` | Lookup combo: lists another table's rows, writes the key |
| `TTyDBListBox` | List box; the selected item is the field's value |
| `TTyDBLookupListBox` | Lookup list |
| `TTyDBImage` | Picture bound to a blob field; reads and writes LCL `TDBImage`'s format |
| `TTyDBDateTimePicker` | Date-time picker with null-date support |
| `TTyDBCalendar` | Calendar whose picked day is written back to the field |
| [`TTyDBRichEdit`](docs/controls/dbcontrols.md) | Edit formatted or plain text in a field |
| [`TTyDBCtrlGrid`](docs/controls/dbctrlgrid.md) | Repeat one panel of data-aware controls for each record |
| `TTyDBGrid` | Data grid: a row per record, in-place editing, insert, delete, multiselect; behaves like LCL's `TDBGrid` |

### Menus · `TyControls Menus` (4)

| Control | Description |
|---|---|
| `TTyMenuBar` | Main menu bar |
| `TTyPopupMenu` | Context menu |
| `TTyImagesMenu` | Context menu with an icon column fed by an image list |
| `TTyMenuEx` | Enhanced context menu: section headers and a side banner on top of the icon column |

### Ribbon · `TyControls Ribbon` (7)

| Control | Description |
|---|---|
| `TTyRibbon` | The ribbon itself |
| `TTyRibbonPage` | Ribbon page |
| `TTyRibbonGroup` | Group within a page |
| `TTyRibbonAppMenu` | Application (File) button |
| `TTyRibbonQuickAccess` | Quick access toolbar |
| `TTyRibbonGallery` | Gallery that expands into a popup grid |
| `TTyRibbonBackstage` | Full-window backstage view |

### Images & hints · `TyControls Images` (11)

| Control | Description |
|---|---|
| `TTyIconFont` | Icon font: vector icons by codepoint or name, themed |
| `TTyLucideIconFont` | The bundled Lucide icon font, ready to use |
| `TTyCharImage` | Uses one icon-font glyph as an image |
| `TTyImage` | Image control |
| `TTyGlyphImageList` | Image list driven by an icon font (deprecated in 4.0: use `TTyVirtualImageList` with `IconFont`) |
| `TTyImageCollection` | Multi-resolution image set, picked per DPI |
| `TTyLucideImageList` | Image list of the bundled Lucide icons, picked by name |
| `TTyVirtualImageList` | Renders any size on demand; it is a standard `TCustomImageList`, assignable to any control, addressable by image name; can list every image of its collection and follows edits to it |
| `TTyHint` | Themed tooltip |
| `TTyBalloonHint` | Balloon tooltip with a pointer |
| `TTyPopover` | Popover that hosts controls |

**Built-in icons (Lucide)**: one `uses tyControls.Icons.Lucide` gives you 2,022 vector icons, referenced by name:

```pascal
CharImage1.IconFont  := TyLucideFont;
CharImage1.GlyphName := 'house';
```

The font is embedded in the unit — nothing to ship or install, and it costs nothing if you don't use it. `TTyLucideImageList` on the palette works as a drop-in image list. Licensed ISC / MIT with no attribution required at runtime; just ship [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md) with your release.

### Shapes & charts · `TyControls Shapes & Charts` (4)

| Control | Description |
|---|---|
| `TTyShape` | Vector shape: 15 kinds (rectangle / circle / triangle / diamond / star, …) plus custom polygons |
| `TTyStarShape` | Star with a configurable point count |
| `TTyArrow` | Directional arrow |
| `TTyChart` | Chart: line / bar / pie |

The advanced chart is in a separate project, [TyAdvanceChart](https://github.com/ACTom/TyAdvanceChart).

### Dialogs · `TyControls Dialogs` (26)

| Control | Description |
|---|---|
| `TTyMessage` | Message box |
| `TTyInputDialog` | Text input dialog |
| `TTyPasswordDialog` | Password dialog |
| `TTyTextDialog` | Multi-line text dialog |
| `TTySelectValueDialog` | Pick-from-a-list dialog |
| `TTySelectPathDialog` | Folder picker |
| `TTyColorDialog` | Color picker: HSV / RGB / CMYK / alpha |
| `TTyFontDialog` | Font dialog with live preview |
| `TTyFindDialog` | Find dialog |
| `TTyReplaceDialog` | Find-and-replace dialog |
| `TTyProgressDialog` | Progress dialog |
| `TTyAboutDialog` | About box |
| `TTyOpenDialog` | Open-file dialog with opt-in `AutoRefresh` for the current folder. [Usage](docs/controls/filedialog.md#自动刷新) |
| `TTySaveDialog` | Save-file dialog with opt-in `AutoRefresh` for the current folder. [Usage](docs/controls/filedialog.md#自动刷新) |
| `TTyOpenPictureDialog` | Open-picture dialog with thumbnails |
| `TTySavePictureDialog` | Save-picture dialog |
| `TTyOpenPreviewDialog` | Open dialog with a custom preview pane |
| `TTySavePreviewDialog` | Save dialog with a custom preview pane |
| [`TTyOpenTextFileDialog`](docs/controls/filedialog.md) | Open a text file and choose its encoding |
| [`TTySaveTextFileDialog`](docs/controls/filedialog.md) | Save a text file with the chosen encoding |
| [`TTyTaskDialog`](docs/controls/taskdialog.md) | Prompt with command links, choices, expandable details and progress |
| `TTyNotification` | Corner toast |
| `TTyIconBrowserDialog` | Icon browser |
| `TTyPrintDialog` | Print dialog (`tycontrols_print` package), see [printdialog.md](docs/controls/printdialog.md) |
| `TTyPrinterSetupDialog` | Printer setup dialog (`tycontrols_print` package), see [printersetupdialog.md](docs/controls/printersetupdialog.md) |
| `TTyPageSetupDialog` | Page setup dialog with a page preview (`tycontrols_print` package), see [pagesetupdialog.md](docs/controls/pagesetupdialog.md) |

The bigger controls have docs of their own (in Chinese): [grid.md](docs/controls/grid.md) (`TTyStringGrid`) · [treeview.md](docs/controls/treeview.md) (`TTyTreeView`) · [ttyform.md](docs/controls/ttyform.md) (`TTyForm`) · [dbgrid.md](docs/controls/dbgrid.md) (`TTyDBGrid`) · [propertygrid.md](docs/controls/propertygrid.md) (`TTyPropertyGrid`) · [terminal.md](docs/controls/terminal.md) (`TTyTerminalView`) · [multitrackbar.md](docs/controls/multitrackbar.md) (the multi-thumb track bars).

---

## Themes

Built-in themes are compiled into the binary, so apps switch by name without shipping a `themes/` folder:

| Theme | Description |
|---|---|
| `default` | Neutral base, light and dark in one file |
| `system` | Follows the OS light/dark and accent color |
| `win11` `win10` `xp` `classic` `aero` | Windows generations |
| `macos` `adwaita` `breeze` `ubuntu` | macOS and Linux desktops |
| `material3` `fluent` `antdesign` `bootstrap` | Common design systems |
| `office` | Office style |
| `showcase` | Showcase theme |

Also the image theme `green` (shipped as a file) and curated palettes under `themes/palettes/`. All themes share one set of semantic variables, and `--accent` can be overridden at runtime with any brand color.

Writing your own theme: [docs/themes.en.md](docs/themes.en.md). The `.tycss` language reference: [docs/tycss-reference.en.md](docs/tycss-reference.en.md).

The repository also has a theme editor, `tools/themebuilder`: the preview follows as you type, and a language model can draft or change a theme from a sentence. See [docs/themebuilder.en.md](docs/themebuilder.en.md).

---

## Examples

Build any of the 62 examples with `lazbuild examples/<group>/<name>/<project>.lpi`. There are 53 classic examples under `examples/classic/` and nine desktop apps using the Modern density (`tdModern`) under `examples/modern/`. They show English or Chinese text to match the OS. Each classic example has a theme picker and a dark mode switch in its title bar. The modern apps have their own stylesheets and also support dark mode.

**Modern desktop apps** (`examples/modern/`)

| Example | Contents |
|---|---|
| [admin](examples/modern/admin/) | Admin console: grouped side navigation (analytics, system management, logs, monitoring, workflow and more), user and role tables, paging, charts, record and deactivation dialogs, accent colours; a step-by-step new request form (tree select, cascader, transfer), my requests with approval progress, tags and ratings, and an alerts page (alert bars, pop-up notifications, popover confirmations, a notification bell with a badge) |
| [board](examples/modern/board/) | Project board: to do, in progress, in review and done columns; filter by tag, search, edit a task and its checklist |
| [calendar](examples/modern/calendar/) | Calendar: month and week views, calendars shown or hidden by check box; create, edit and delete events (all day, start and end, location, notes) |
| [chat](examples/modern/chat/) | Chat and contacts: conversation list, grouped contacts, an emoji menu, a settings window; send with Enter or Ctrl+Enter |
| [files](examples/modern/files/) | File manager: folder tree, tabs, a breadcrumb path, details and icon views, image and text preview on the right; ships a sample folder |
| [mail](examples/modern/mail/) | Mail: folders, message list, reading pane; star, read and unread, archive, delete and restore; compose and reply ("sent" locally only) |
| [message](examples/modern/message/) | Messaging: chats, contacts, favourites and discover pages; add friends, contact notes and permissions, preview and save photo and PDF attachments |
| [music](examples/modern/music/) | Music player: albums and all tracks, search, play queue, progress and volume; plays its bundled WAV tracks on Windows and opens local WAV files |
| [recipes](examples/modern/recipes/) | Recipes: recipe cards, search and category filters, ingredients scaled to the servings, step-by-step method, shopping list |

**Showcases**

| Example | Contents |
|---|---|
| [dbcontrols](examples/classic/dbcontrols/) | Browse and edit fields, lookups, photos, repeating record cards (`TTyDBCtrlGrid`) and rich text (`TTyDBRichEdit`) on one in-memory table |
| [dbgrid](examples/classic/dbgrid/) | Data grid: a thousand orders, design-time columns (check box, lookup, memo, formatted amount), sorting by title click, deleting a multiselection, a read-only switch |
| [demo](examples/classic/demo/) | Overview: fifty-odd everyday controls in one window; the toolbar switches theme, light/dark, accent colour and density, and can watch the theme file for changes |
| [dialogs](examples/classic/dialogs/) | Messages, input, colour, font, find and replace, progress, About, icon browser and a task dialog with command links and expandable details |
| [grid](examples/classic/grid/) | Data grid: freezing / million rows / sort-filter-group / 15 editors / undo-redo |
| [listview](examples/classic/listview/) | Five views, groups, 100,000 virtual rows and an interactive `TTyControlList` with one reusable row template |
| [propertygrid](examples/classic/propertygrid/) | Property grid: click a control to inspect it (Ctrl+click for several) and edit it in place; a name filter, categories, writable-only and show-events switches, adding and deleting a string grid's columns |
| [ribbon](examples/classic/ribbon/) | A text editor built on the Ribbon: tabs, the application menu, the quick access toolbar, a contextual tab, Alt key tips |
| [rtl](examples/classic/rtl/) | Right-to-left mirroring and bidirectional text |
| [terminal](examples/classic/terminal/) | Terminal: asciicast replay, a real shell (ConPTY / PTY / pipes), ZModem send and receive, skins, colour schemes, a key-code panel |
| [theming](examples/classic/theming/) | The theme system: a custom theme file, accent colour, following the OS, density, hot reload, an overlay style layer |
| [toolwindows](examples/classic/toolwindows/) | IDE-style workbench: side bars and a bottom panel, drag windows across, save and restore the layout |
| [transitions](examples/classic/transitions/) | Slide / fade transitions |
| [treeview](examples/classic/treeview/) | Virtual tree: million nodes / multi-column / checks / inline edit / drag-drop |

**Examples by control and task**

| Example | Contents |
|---|---|
| [button](examples/classic/button/) | `TTyButton`: primary / danger / ghost variants, default and cancel keys, a numeric badge, AutoSize |
| [buttons](examples/classic/buttons/) | The other buttons: icon buttons, group toggles, split and menu buttons, the colour button, the segmented bar |
| [calendar](examples/classic/calendar/) | `TTyCalendar`: week numbers, read-only, a selectable date range |
| [chart](examples/classic/chart/) | `TTyChart`: line, bar, pie, donut; legend, value labels, hover tooltip, click hit-testing |
| [checkbox](examples/classic/checkbox/) | `TTyCheckBox`: tri-state, disabled, `OnClick` versus `OnChange`, mnemonics |
| [chromeoverlay](examples/classic/chromeoverlay/) | A container's frame stays on top of its children: cards, panels, group boxes, scroll boxes, expandable panels, page controls; before/after switch and redraw timing |
| [combobox](examples/classic/combobox/) | `TTyComboBox`: read-only list, editable with prefix autocomplete, opening and closing from code |
| [containers](examples/classic/containers/) | Containers and navigation, including flow, stack, grid spans, relative sizing, a collapsible split view, navigation items, dividers, grouped panels and bands |
| [datetimepicker](examples/classic/datetimepicker/) | Date, time, nullable and read-only modes, range limits, system formatting and a 12-hour time wheel with 15-minute steps |
| [edit](examples/classic/edit/) | Bound labels, passwords, selection, undo, filtering with `TTySearchBox`, shortcut capture, two edit buttons and numeric expressions |
| [filedialog](examples/classic/filedialog/) | Open and save files and pictures, use custom previews, watch the folder and round-trip text in a chosen encoding |
| [gauge](examples/classic/gauge/) | The gauge family: arc / ring / linear gauges, needle meter, level meter, knobs, clock, sparkline, rating, busy indicators |
| [groupbox](examples/classic/groupbox/) | `TTyGroupBox`: caption alignment, the untitled style, mnemonics |
| [hint](examples/classic/hint/) | Themed and balloon hints: four icons, fading out, a sticky popover, flipping at the screen edge |
| [htmllabel](examples/classic/htmllabel/) | `TTyHtmlLabel`: inline markup and links, word wrap, AutoSize |
| [icons](examples/classic/icons/) | Icons and images: icon fonts, the bundled Lucide icons, image lists, `TTyImage` scaling modes |
| [imageview](examples/classic/imageview/) | `TTyImageView`: pan and zoom, fit to window, non-destructive filters |
| [inputs](examples/classic/inputs/) | Rich inputs: numeric, currency, masked, URL, edit with a button, file and folder name, slider field, colour and font pickers, assorted dropdowns and lists, a value list editor |
| [label](examples/classic/label/) | `TTyLabel`: alignment, transparency, AutoSize, word wrap, vertical layout, mnemonics |
| [labels](examples/classic/labels/) | Link, shadow and glow labels |
| [listbox](examples/classic/listbox/) | `TTyListBox`: multiselect, sorting, row height, selecting and scrolling from code |
| [memo](examples/classic/memo/) | `TTyMemo`: word wrap, read-only, undo/redo, clipboard, Tab and Enter handling, a length cap, scroll bars |
| [richedit](examples/classic/richedit/) | `TTyRichEdit`: a small word processor - menus and a toolbar made of its actions, the ruler, a status bar, RTF and text files, links and bookmarks, table tools (a Table menu, borders and shading on the toolbar, a Table Properties form), sample documents, and a page built from code shown as a help page and as a home page |
| [menu](examples/classic/menu/) | Menu bar, enhanced context menu, plain themed menu, and rolling the window up by double-clicking the title bar |
| [panel](examples/classic/panel/) | `TTyPanel`: nesting, caption alignment, `StyleOverride`, hints and clicks |
| [printdialogs](examples/classic/printdialogs/) | Print, printer setup and page setup dialogs using the optional `tycontrols_print` package. The example sends no print job |
| [progressbar](examples/classic/progressbar/) | `TTyProgressBar`: animation, vertical, any range, click to seek, disabled |
| [radiobutton](examples/classic/radiobutton/) | `TTyRadioButton`: grouping, `GroupIndex`, mnemonics, `StyleOverride` |
| [scrollbar](examples/classic/scrollbar/) | `TTyScrollBar`: every scrolling gesture, `OnScroll` overruling the target, thumb animation, fading out when idle |
| [shapes](examples/classic/shapes/) | Shape controls + `StyleOverride` |
| [shell](examples/classic/shell/) | Directory tree, file list, location bar, filtering, automatic refresh and `TTyShellChangeNotifier` in a private temporary folder |
| [spinedit](examples/classic/spinedit/) | Integer and decimal spin edits: range, step, alignment, read-only, what happens out of range |
| [splitter](examples/classic/splitter/) | `TTySplitter`: splits in four directions, capping a pane's size, resizing only on mouse-up |
| [statusbar](examples/classic/statusbar/) | `TTyStatusBar`: several panels, size grip, simple mode, adding and removing panels at run time |
| [tabcontrol](examples/classic/tabcontrol/) | `TTyPageControl`: adding and removing pages, close buttons, hiding the tab strip |
| [tabset](examples/classic/tabset/) | `TTyTabSet`: drag to reorder, closing, a tab that refuses selection, overflow scrolling, mnemonics |
| [toggleswitch](examples/classic/toggleswitch/) | `TTyToggleSwitch`: disabled, `OnChange` versus `OnClick`, no animation, keyboard use |
| [toolbar](examples/classic/toolbar/) | Wrapping, flat and framed bars, six button styles, dropdown menus, owner drawing and a wide toolbar inside `TTyPageScroller` |
| [trackbar](examples/classic/trackbar/) | Sliders: ticks, value display and keyboard use on the single slider, then the range slider, multi-value slider and gradient stop editor |

---

## Documentation

| Doc | Contents |
|---|---|
| [getting-started.en.md](docs/getting-started.en.md) | Install, first form, themes, HiDPI |
| [controls/](docs/controls/) | Per-control API reference (Chinese) |
| [themes.en.md](docs/themes.en.md) | Built-in themes and writing your own |
| [tycss-reference.en.md](docs/tycss-reference.en.md) | The `.tycss` language reference |
| [themebuilder.en.md](docs/themebuilder.en.md) | Using the theme editor |
| [events.en.md](docs/events.en.md) | Common event conventions |
| [subclassing.en.md](docs/subclassing.en.md) | Deriving your own controls from `TTyCustomXxx`; upgrading from 3.0 |
| [rtl.md](docs/rtl.md) | Bidirectional text and right-to-left layout (Chinese) |
| [vcl-migration.en.md](docs/vcl-migration.en.md) | Port Delphi VCL forms and replace MDI child windows with document tabs |
| [lcl-differences.en.md](docs/lcl-differences.en.md) | Deliberate differences from LCL (worth a look when porting) |
| [known-issues.en.md](docs/known-issues.en.md) | Known issues |
| [CHANGELOG.en.md](CHANGELOG.en.md) | Changelog |
| [CONTRIBUTING.en.md](CONTRIBUTING.en.md) | Bug reports, feature requests, pull requests, roadmap |

---

## UI language

The library ships with English and Chinese UI strings. LCL's `SetDefaultLang` only loads your app's `.po`, so add one line for the library:

```pascal
uses ..., LCLTranslator;

SetDefaultLang('', LangDir);                                                        // your app
TranslateUnitResourceStringsEx('', LangDir, 'tycontrols', 'tyControls.StrConsts');  // the library
```

Deploy `languages/tycontrols.<lang>.po` next to your own `.po` files. A few notes:

- The deployed file name is `tycontrols.<lang>.po`, renamed from the source's `tycontrols.strconsts.<lang>.po`. The third argument must be `'tycontrols'` (no dot — LCL strips everything after a dot as an extension); the real unit name `tyControls.StrConsts` goes in the fourth.
- English deployments should ship `tycontrols.en.po` too; it is the switch that makes the calendar's and date picker's month and weekday names follow the app language.
- If you use the data-aware controls (`tycontrols_db`), add `TranslateUnitResourceStringsEx('', LangDir, 'tycontrols_db', 'tyControls.DB.StrConsts')` and deploy `tycontrols.db.strconsts.<lang>.po` renamed to `tycontrols_db.<lang>.po`.
- If you use the print dialogs (`tycontrols_print`), add `TranslateUnitResourceStringsEx('', LangDir, 'tycontrols_print', 'tyControls.Print.StrConsts')` and deploy `tycontrols.print.strconsts.<lang>.po` renamed to `tycontrols_print.<lang>.po`.

Full example: [examples/classic/demo](examples/classic/demo/).

---

## License

Modified LGPL, the same license as the FPC RTL, LCL, and BGRABitmap: you may statically link the library into closed-source commercial applications; modifications to the library's own source must be released under the same license.

Full terms: [COPYING.modifiedLGPL.txt](COPYING.modifiedLGPL.txt) and [COPYING.LGPL.txt](COPYING.LGPL.txt).
