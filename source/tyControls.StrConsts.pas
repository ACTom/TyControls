unit tyControls.StrConsts;

{$mode objfpc}{$H+}

interface

uses SysUtils;

{ Central resourcestring table for the tyControls RUNTIME package — every user-facing
  diagnostic (ThemeLint warnings, CSS parser / value / StyleModel errors). English is the
  msgid; translations live in languages/tycontrols.strconsts.<lang>.po. See
  docs/superpowers/specs/2026-06-25-i18n-design.md. Deep CSS-syntax errors keep an English
  msgid (their .po msgstr == msgid) per spec decision 5. }
resourcestring
  // --- Shell list view: file-size units ---
  // Shown in the Size column. Hard-coded English before, so a translated build showed
  // '1.2 KB' among otherwise translated headers.
  rsTyFileSizeBytes = 'B';
  rsTyFileSizeKB    = 'KB';
  rsTyFileSizeMB    = 'MB';
  rsTyFileSizeGB    = 'GB';
  rsTyFileSizeTB    = 'TB';
  // --- Grid ---
  // Group row caption: %s = the group value, %d = how many rows in it.
  // Used to be hard-coded as '%s  (%d)' inside RenderGroupRow: untranslatable
  // and unconfigurable.
  rsGridGroupRow          = '%s  (%d)';
  { 列头筛选下拉(Excel 式:搜索 + 逐值计数 + 确定/取消)。 }
  rsGridFilterSearchHint  = 'Search';
  rsGridFilterSelectAll   = '(Select all)';
  rsGridFilterBlank       = '(Blanks)';
  rsGridFilterOk          = 'OK';
  rsGridFilterCancel      = 'Cancel';

  // --- ThemeLint warnings (all translated) ---
  rsLintUndefinedVar      = 'undefined variable --%s';
  rsLintMissingAsset      = 'missing asset ''%s''';
  rsLintLowContrast       = 'low contrast on ''%s''';
  rsLintImportTooDeep     = 'import nesting too deep (> %d)';
  rsLintEmptyImportPath   = 'empty @import path';
  rsLintMissingImport     = 'missing @import ''%s''';
  rsLintImportCycle       = '@import cycle ''%s''';
  rsLintUnreadableImport  = 'unreadable @import ''%s''';
  rsLintImportParseError  = 'parse error in @import ''%s'': %s';
  rsLintUnknownProperty   = 'unknown property ''%s''';
  rsLintParseError        = 'parse error: %s';

  // --- CSS parser (rsCssErrorFrame + rsCssImportMustPrecedeRules translated; rest English) ---
  rsCssErrorFrame             = '%s at line %d, col %d (got "%s")';
  rsCssUnexpectedToken        = 'Unexpected token';
  rsCssUnknownPseudoClass     = 'Unknown pseudo-class "%s"';
  rsCssUnterminatedRootBlock  = 'Unterminated :root block';
  rsCssExpectedVariableName   = 'Expected --variable name';
  rsCssUnterminatedRuleBlock  = 'Unterminated rule block';
  rsCssImportMustPrecedeRules = 'An @import must precede all style rules';
  rsCssExpectedPathInUrl      = 'Expected a path inside url() for @import';
  rsCssExpectedPathAfterImport= 'Expected a quoted path or url() after @import';
  rsCssExpectedModeName       = 'Expected a mode name after "@mode"';
  rsCssUnterminatedModeBlock  = 'Unterminated @mode block';
  rsCssExpectedRootInMode     = 'Expected "root" after ":" inside @mode';
  rsCssOnlyRootInMode         = 'Only :root blocks are allowed inside @mode';
  rsCssExpectedAtRuleName     = 'Expected an at-rule name after "@"';
  rsCssUnknownAtRule          = 'Unknown at-rule "@%s"';
  rsCssExpectedRootAfterColon = 'Expected "root" after ":"';
  rsCssExpectedSelectorOrRoot = 'Expected selector or :root';

  // --- CSS value eval (Css.Values) — technical, English msgid ---
  rsCssInvalidColorLiteral  = 'Invalid color literal: %s';
  rsCssInvalidColorLength   = 'Invalid color length: %s';
  rsCssInvalidHexInColor    = 'Invalid hex in color: %s';
  rsCssUndefinedVariable    = 'Undefined variable: --%s';
  rsCssEmptyColorExpression = 'Empty color expression';
  rsCssUnknownColorFunction = 'Unknown color function: %s/%d';
  rsCssCannotEvaluateColor  = 'Cannot evaluate color: %s';

  // --- StyleModel declaration errors (technical, English) + @import errors (translated) ---
  rsSmInvalidPadding            = 'Invalid padding: %s';
  rsSmInvalidLinearGradient     = 'Invalid linear-gradient: %s';
  rsSmBackgroundImageNeedsUrl   = 'background-image needs url(): %s';
  rsSmBackgroundImageNeedsSlice = 'background-image needs slice(): %s';
  rsSmSliceNeeds4Values         = 'slice() needs 4 values: %s';
  rsSmInvalidShadow             = 'Invalid shadow: %s';
  rsSmBorderRadiusNeeds1Or4     = 'border-radius needs 1 or 4 values: %s';
  rsSmImportNestingTooDeep      = '@import nesting too deep (> %d)';
  rsSmImportEmptyPath           = '@import has an empty path';
  rsSmImportTargetNotFound      = '@import target not found: "%s"';
  rsSmImportCycleDetected       = '@import cycle detected: "%s"';
  // #14 type key chain registration (translated)
  rsSmTypeKeyInvalidName        = 'Invalid type key name: "%s"';
  rsSmTypeKeyCycle              = 'Type key chain cycle: "%s" -> "%s"';
  rsSmTypeKeyTooDeep            = 'Type key chain too deep (more than %d keys) at "%s"';
  rsSmTypeKeyConflict           = 'Type key "%s" already has parent "%s" (not "%s")';

  // --- Message dialogs (button captions + type titles) — user-facing, translated ---
  rsMsgBtnYes          = 'Yes';
  rsMsgBtnNo           = 'No';
  rsMsgBtnOK           = 'OK';
  rsMsgBtnCancel       = 'Cancel';
  rsMsgBtnAbort        = 'Abort';
  rsMsgBtnRetry        = 'Retry';
  rsMsgBtnIgnore       = 'Ignore';
  rsMsgBtnAll          = 'All';
  rsMsgBtnNoToAll      = 'No to All';
  rsMsgBtnYesToAll     = 'Yes to All';
  rsMsgBtnHelp         = 'Help';
  rsMsgBtnClose        = 'Close';
  { #419: TTyGlyphButton.Kind's captions, with LCL's TBitBtn access keys (lclstrconsts
    rsMb*). Their own strings: the message dialogs above put no '&' in theirs. }
  rsTyKindBtnYes       = '&Yes';
  rsTyKindBtnNo        = '&No';
  rsTyKindBtnOK        = '&OK';
  rsTyKindBtnCancel    = 'Cancel';
  rsTyKindBtnAbort     = 'Abort';
  rsTyKindBtnRetry     = '&Retry';
  rsTyKindBtnIgnore    = '&Ignore';
  rsTyKindBtnAll       = '&All';
  rsTyKindBtnNoToAll   = 'No to all';
  rsTyKindBtnYesToAll  = 'Yes to &All';
  rsTyKindBtnHelp      = '&Help';
  rsTyKindBtnClose     = '&Close';
  rsMsgTypeWarning     = 'Warning';
  rsMsgTypeError       = 'Error';
  rsMsgTypeConfirm     = 'Confirm';
  rsMsgTypeInformation = 'Information';

  // --- Dialog window titles — user-facing, translated ---
  rsDlgAboutTitle      = 'About';
  rsDlgSelectPathTitle = 'Select Folder';
  rsDlgColorTitle      = 'Color';
  { The colour button's dialog title and the colour combo's "more" row while their own
    DialogCaption / MoreCaption are empty. }
  rsColorButtonDialogTitle = 'Select Color';
  rsColorComboMore     = 'More…';
  { The colour palette card's rows and section captions while their own *Caption properties
    are empty, and the names of the theme colours' lighter and darker rows (swatch hints). }
  rsColorPaletteAutomatic = 'Automatic';
  rsColorPaletteNoColor   = 'No Color';
  rsColorPaletteTheme     = 'Theme Colors';
  rsColorPaletteStandard  = 'Standard Colors';
  rsColorPaletteRecent    = 'Recent Colors';
  rsColorPaletteMore      = 'More Colors…';
  rsColorVariantLighter   = 'Lighter %d%%';
  rsColorVariantDarker    = 'Darker %d%%';
  { #439: the colour grid's marks on its picked cells while the background can be picked --
    the foreground's, the background's, and one cell that is both. A cell is small: keep
    them to a character or two. }
  rsColorGridForegroundMark = 'FG';
  rsColorGridBackgroundMark = 'BG';
  rsColorGridBothMark       = 'FB';
  rsDlgFontTitle       = 'Font';
  rsDlgFindTitle       = 'Find';
  rsDlgReplaceTitle    = 'Replace';

  // --- About dialog ---
  rsDlgAboutBuild        = 'Build %s';
  rsDlgAboutWebsite      = 'Website';
  rsDlgAboutSupport      = 'Support';
  rsDlgAboutReportIssue  = 'Report an issue';
  rsDlgAboutDetails      = 'Details';
  rsDlgAboutOverview     = 'Overview';
  rsDlgAboutReleaseNotes = 'Release notes';
  rsDlgAboutCredits      = 'Credits';
  rsDlgAboutLicense      = 'License';
  { #332: the version pill ("Version 3.0.5") and the way back from a page of the About
    dialog. }
  rsDlgAboutVersion      = 'Version %s';
  rsDlgAboutBack         = 'Back';

  // --- Input-family dialogs (S2) — user-facing, translated ---
  rsDlgFolderPath      = 'Folder path (type or paste, then Enter)';
  rsDlgNewFolder       = 'New Folder';
  rsDlgNewFolderPrompt = 'Folder name:';
  rsDlgCreateFolderErr = 'Could not create folder: %s';

  // --- Icon browser dialog — user-facing, translated ---
  rsDlgIconBrowserTitle = 'Icon Browser';
  rsDlgIconSearchHint   = 'Search icons by name';
  rsDlgImgColTitle        = 'Images';
  rsDlgImgColAdd          = 'Add…';
  rsDlgImgColReplace      = 'Replace…';
  rsDlgImgColDelete       = 'Delete';
  rsDlgImgColRename       = 'Rename…';
  rsDlgImgColUp           = 'Move Up';
  rsDlgImgColDown         = 'Move Down';
  rsDlgImgColClear        = 'Clear';
  rsDlgImgColRenamePrompt = 'New name:';
  rsDlgLgeTitle           = 'Groups';
  rsDlgLgeAddGroup        = 'Add Group';
  rsDlgLgeAddItem         = 'Add Item';
  rsDlgLgeDelete          = 'Delete';
  rsDlgLgeUp              = 'Move Up';
  rsDlgLgeDown            = 'Move Down';
  rsDlgLgeAddSeparator    = 'Add Separator';
  { #482: how a row of the list group panel is named in its structure editor's tree. }
  rsDlgLgeSeparator       = '(separator)';
  rsDlgLgeHidden          = '(hidden)';
  rsDlgLgeDisabled        = '(disabled)';
  { The node/option structure editors (TreeView, Cascader) share one button vocabulary. }
  rsDlgNodesTitle         = 'Nodes';
  rsDlgCascTitle          = 'Options';
  rsDlgNodesAddNode       = 'Add Node';
  rsDlgNodesAddChild      = 'Add Child';
  rsDlgNodesDelete        = 'Delete';
  rsDlgNodesUp            = 'Move Up';
  rsDlgNodesDown          = 'Move Down';
  rsDlgIconNoMatches    = 'No icons match';
  rsDlgIconCount        = '%d icons';
  { %s = the glyph name, %d = its ImageIndex in the associated image list. }
  rsDlgIconNameAndIndex = '%s   (ImageIndex %d)';

  // --- Color picker dialog (S3) — section labels, user-facing, translated ---
  rsDlgHex             = 'Hex';
  rsDlgAlpha           = 'Alpha';
  rsDlgPreview         = 'Preview';
  rsDlgBasicColors     = 'Basic colors';
  rsDlgCustomColors    = 'Custom colors';
  rsDlgAddCustomColor  = 'Add to custom colors';

  // --- Font picker dialog (S3) — section labels, user-facing, translated ---
  rsDlgFontFamily      = 'Family';
  rsDlgFontSize        = 'Size';
  rsDlgFontBold        = 'Bold';
  rsDlgFontItalic      = 'Italic';
  rsDlgFontUnderline   = 'Underline';
  rsDlgFontStrike      = 'Strikeout';
  rsDlgFontColor       = 'Color';
  rsDlgFontSample      = 'AaBbYyZz 0123';
  rsDlgFontApply       = 'Apply';

  // --- Find/Replace dialog (S4) — user-facing, translated ---
  rsDlgFindWhat        = 'Find what:';
  rsDlgReplaceWith     = 'Replace with:';
  rsDlgMatchCase       = 'Match case';
  rsDlgWholeWord       = 'Whole word';
  rsDlgSearchUp        = 'Search up';
  rsDlgFindNext        = 'Find Next';
  rsDlgReplace         = 'Replace';
  rsDlgReplaceAll      = 'Replace All';
  rsDlgEntireScope     = 'Entire scope';
  rsDlgPromptOnReplace = 'Prompt on replace';

  // --- File dialogs (TTyOpen/Save[Picture/Preview]Dialog) ---
  rsFdOpenTitle      = 'Open';
  rsFdSaveTitle      = 'Save As';
  rsFdBtnOpen        = 'Open';
  rsFdBtnSave        = 'Save';
  rsFdLookIn         = 'Look in:';
  rsFdFileNameLbl    = 'File name:';
  rsFdFileTypeLbl    = 'File type:';
  rsFdUp             = 'Up';
  rsFdViewDetails    = 'Details';
  rsFdViewList       = 'List';
  rsFdViewSmallIcon  = 'Small icons';
  rsFdViewLargeIcon  = 'Large icons';
  rsFdViewTile       = 'Tiles';
  // --- File dialogs: the file list's column headers and the names of its kinds (#249) ---
  rsFdColName        = 'Name';
  rsFdColSize        = 'Size';
  rsFdColType        = 'Type';
  rsFdColModified    = 'Modified';
  rsFdTypeFolder     = 'Folder';
  rsFdTypeFile       = 'File';
  // %s is the file's extension in capitals: 'TXT File'.
  rsFdTypeFileOf     = '%s File';
  // --- File dialogs: the user's common folders, listed as places (#245) ---
  // The names shown for them, whatever each folder is called on disk.
  rsFdPlaceDesktop   = 'Desktop';
  rsFdPlaceDocuments = 'Documents';
  rsFdPlaceDownloads = 'Downloads';
  rsFdPlacePictures  = 'Pictures';
  rsFdPlaceMusic     = 'Music';
  rsFdPlaceVideos    = 'Videos';
  // --- File dialogs: the places pane (#246) ---
  // The home folder as a place (Linux, macOS), and the headings the places are listed under.
  rsFdPlaceHome      = 'Home';
  rsFdGroupPlaces    = 'Places';
  rsFdGroupDevices   = 'Devices';
  rsFdGroupPinned    = 'Pinned';
  rsFdGroupRecent    = 'Recent';
  rsFdOverwritePrompt = 'The file "%s" already exists.'#10'Do you want to replace it?';
  rsFdMustExist      = 'The file "%s" does not exist.';
  rsFdPathMustExist  = 'The folder "%s" does not exist.';
  rsFdNotWritable    = '"%s" is not writable.';
  rsFdCreatePrompt   = '"%s" does not exist.'#10'Do you want to create it?';
  rsFdAllFilesFilter = 'All Files (*.*)|*.*';
  rsFdPictureFilter  = 'Images (*.png;*.jpg;*.jpeg;*.bmp;*.gif)|' +
                       '*.png;*.jpg;*.jpeg;*.bmp;*.gif|All Files (*.*)|*.*';
  rsFdCommonFilter   = 'Common Formats (*.png;*.jpg;*.jpeg;*.bmp;*.gif;*.txt;*.md;' +
                       '*.json;*.xml;*.csv;*.log;*.ini)|' +
                       '*.png;*.jpg;*.jpeg;*.bmp;*.gif;*.txt;*.md;*.json;*.xml;*.csv;' +
                       '*.log;*.ini|All Files (*.*)|*.*';
  // --- Text file dialogs (#443): the encoding drop-down and its default list ---
  rsFdEncodingLbl    = 'Encoding:';
  rsFdEncUtf8        = 'UTF-8';
  rsFdEncUtf8Bom     = 'UTF-8 with BOM';
  rsFdEncUtf16LE     = 'UTF-16 LE';
  rsFdEncUtf16BE     = 'UTF-16 BE';
  rsFdEncAnsi        = 'ANSI (system code page)';
  // --- Task dialog (#440): the button that shows and hides ExpandedText ---
  rsTdShowDetails    = 'Show details';
  rsTdHideDetails    = 'Hide details';
  // ...and the caption a new item of its Buttons / RadioButtons starts with (the designer)
  rsTdButtonCaption      = 'Button%d';
  rsTdRadioButtonCaption = 'RadioButton%d';
  // --- Preview box ---
  rsPvCannotPreview  = 'Cannot preview this file';

  // --- TTyFormSurface (content host, deprecated) ---
  // The Object Inspector's Purpose value: the class's deprecation message, in the user's language.
  rsTySurfacePurpose = 'TTyFormSurface is no longer needed and will be removed in TyControls 5.0. ' +
    'Move its controls onto the form: "Move controls out of the Surface" on the form''s context ' +
    'menu at design time, or scripts/remove-form-surface.py.';
  rsTySurfaceDeleted =
    'You just deleted the form''s Surface, and with it every control it held.'#10#10 +
    'Press Ctrl+Z to undo. If undo does not restore it, close this form WITHOUT saving and ' +
    'reopen it.'#10#10 +
    'To keep the controls, use "Move controls out of the Surface" on the form''s context menu ' +
    'instead.';
  // A 3.x form names an image collection for an Images property that takes an image list (#308).
  rsTyImagesNeedImageList =
    'Since TyControls 4.0 these properties take an image list, not an image collection, so ' +
    'their references were not loaded:'#10#10'%s'#10#10 +
    'For each collection add a TTyVirtualImageList, set its Collection to that collection and ' +
    'AutoFill to True, and point the property at the list. Then save the form.';
  // Why "Move controls out of the Surface" (TyDissolveFormSurface) leaves a Surface where it is.
  rsTySurfaceMoveInherited = 'The Surface comes from the form this form inherits from. Move ' +
    'the controls out of it in that form.';
  rsTySurfaceMoveNotFilling = 'The Surface does not fill the form exactly (its own Align, ' +
    'BorderSpacing, BorderWidth, Constraints or AutoSize, or the form''s BorderWidth, ' +
    'ChildSizing or scroll range is set), so its controls would move. Make it fill the form first.';
  rsTySurfaceMoveHidden = 'The Surface is hidden or disabled; moving its controls out would ' +
    'show or enable them.';
  rsTySurfaceMoveSeveral = 'The form holds more than one Surface.';
  rsTySurfaceMoveSibling = 'Another control, %s, sits on the form beside the Surface; the ' +
    'controls moved out would be laid out and ordered with it and could move.';
  rsTySurfaceMoveReferenced = '%s names the Surface; that reference would be lost. Clear it ' +
    'first.';
  rsTySurfaceMoveOwnSetting = 'The Surface has its own %s, which its controls inherit or which ' +
    'runs on it; moving them out would lose it. Clear it first.';

  // --- Badge ---
  // What a count past 99 collapses to, shared by TTyButton's built-in badge and the
  // standalone TTyBadge (the only user-visible TEXT the runtime controls draw by
  // themselves). Translatable because the '+' overflow marker is not universal — a
  // locale may want its own affix — but most translations will simply repeat the msgid.
  rsBadgeOverflow = '99+';

  // --- Empty (placeholder) ---
  // TTyEmpty's default message, drawn whenever its Description is left blank. Translatable
  // for the obvious reason: it is a sentence addressed to the user, in their language.
  // The runtime controls draw almost NO text of their own (they draw what the app gives
  // them) — this and rsBadgeOverflow above are the only exceptions, because an empty state
  // has, by definition, no app text to show.
  rsEmptyDescription = 'No data';

  { --- TTyGrid ---------------------------------------------------------------
    网格里唯一会显示给用户的文本:汇总带的聚合前缀、取色对话框标题,
    以及"勾选框认哪些值为真"里的本地化写法(中文表里常见 '是')。 }
  rsGridSumPrefix   = 'Sum ';
  rsGridAvgPrefix   = 'Avg ';
  rsGridMinPrefix   = 'Min ';
  rsGridMaxPrefix   = 'Max ';
  rsGridCountPrefix = 'Count ';
  { #276: gagCountDistinct (how many different values) and gagCountFilled (how many cells
    are not empty). }
  rsGridCountDistinctPrefix = 'Distinct ';
  rsGridCountFilledPrefix   = 'Filled ';
  { #277: the caption of the group of rows whose grouped cell is empty. }
  rsGridGroupBlank  = '(blank)';
  { #345: the grouping panel's hint while nothing is grouped, and the header menu. }
  rsGridGroupPanelHint = 'Drag a column header here to group by that column';
  rsGridMenuGroupBy     = 'Group by this column';
  rsGridMenuUngroup     = 'Ungroup';
  rsGridMenuExpandAll   = 'Expand all groups';
  rsGridMenuCollapseAll = 'Collapse all groups';
  { #354: the heading of a group of one year and of one month, as FormatDateTime patterns of
    the group's first day -- mmmm is the month's name in the user's language. Patterns, not
    Format strings: LazUtils drops a translated Format string whose arguments do not come in
    the same order, and a translation must be free to put the year first. }
  rsGridGroupYear  = 'yyyy';
  rsGridGroupMonth = 'mmmm yyyy';
  rsGridPickColor   = 'Select colour';
  { 勾选框判真时额外认的**本地化**词(中文 .po 里是 '是')。内建的 1/true/yes/y
    永远认,不受它影响。

    英文基线**必须非空**,尽管在英文下它是多余的(yes 本来就在内建表里)。
    从前它是 `''`,理由写着"英文不需要额外的词" —— 运行期这条路其实是通的
    (LazUtils 按标识符查条目,不按 msgid,空 msgid 也找得到),
    **但 Lazarus 的提取器会跳过值为空的字符串**:这一条从来没进过
    languages/tyControls.StrConsts.pot,于是任何译者都看不见它,中文那句 '是'
    压根没地方写。空基线在这里不是"省一个词",是"这个功能翻译不了"。
    由 test.i18n 的 TestEveryStrConstsResourcestringIsInThePot 钉住。 }
  rsGridCheckedWord = 'yes';

  { --- TTyToolBarEx ----------------------------------------------------------
    Tooltip on the overflow chevron that appears when the bar is too narrow for all
    its buttons. It was a hardcoded Chinese literal in library code, so an English
    application showed a Chinese tooltip and no catalogue could reach it. }
  rsToolBarMoreCommands = 'More commands';

  { --- TTyRibbon ---------------------------------------------------------------
    Hint on the overflow button a ribbon page shows when its groups do not fit. It was a
    hardcoded Chinese literal, like the toolbar's above (#68). }
  rsRibbonMoreGroups = 'More groups';

  { --- Text-edit context menu -----------------------------------------------
    The default right-click menu shared by TTyEdit and TTyMemo (tyControls.TextMenu).
    User-facing menu captions, so translated. No '&' mnemonic markers -- the other
    runtime captions here (the message-dialog buttons above) carry none either. }
  rsTextMenuUndo      = 'Undo';
  rsTextMenuRedo      = 'Redo';
  rsTextMenuCut       = 'Cut';
  rsTextMenuCopy      = 'Copy';
  rsTextMenuPaste     = 'Paste';
  rsTextMenuSelectAll = 'Select All';

  { --- TTyRichEdit undo steps -----------------------------------------------
    What an undo step did, for an "Undo <what>" menu item (TTyRichCommand.Description,
    tyControls.RichEdit.Commands). }
  rsRichUndoEdit         = 'Edit';
  rsRichUndoTyping       = 'Typing';
  rsRichUndoInsertText   = 'Insert text';
  rsRichUndoDelete       = 'Delete';
  rsRichUndoCharFormat   = 'Font formatting';
  rsRichUndoParaFormat   = 'Paragraph formatting';
  rsRichUndoInsertObject = 'Insert object';
  rsRichUndoPaste        = 'Paste';
  rsRichUndoReplace      = 'Replace';
  rsRichUndoInsertTable  = 'Insert table';
  rsRichUndoInsertRow    = 'Insert row';
  rsRichUndoDeleteRow    = 'Delete row';
  rsRichUndoInsertColumn = 'Insert column';
  rsRichUndoDeleteColumn = 'Delete column';
  rsRichUndoMergeCells   = 'Merge cells';
  rsRichUndoSplitCell    = 'Split cell';
  rsRichUndoDeleteTable  = 'Delete table';
  rsRichUndoCellProps    = 'Cell properties';
  rsRichUndoRowProps     = 'Row properties';
  rsRichUndoColumnWidth  = 'Column width';
  rsRichUndoRowHeight    = 'Row height';
  rsRichUndoCellBorders  = 'Cell borders';
  rsRichUndoTableProps   = 'Table properties';
  rsRichUndoInsertPicture = 'Insert picture';
  rsRichUndoResizeObject = 'Resize object';
  rsRichUndoSettings     = 'Document settings';
  rsRichUndoInsertContent = 'Insert content';
  rsRichUndoMove         = 'Move';
  rsRichUndoCopy         = 'Copy';
  rsRichUndoInsertLink   = 'Insert link';
  rsRichUndoEditLink     = 'Edit link';
  rsRichUndoRemoveLink   = 'Remove link';
  rsRichUndoAddBookmark  = 'Add bookmark';
  rsRichUndoDeleteBookmark = 'Delete bookmark';
  rsRichUndoRenameBookmark = 'Rename bookmark';

  { --- TTyRichEdit loading and saving -----------------------------------------
    What a refused save or change says (ETyRichEdit). %s is the file. }
  rsRichEditIncomplete    = 'The document was not loaded completely, so it cannot be saved.';
  rsRichEditCannotChange  = 'The document cannot be changed now: it is still loading, incomplete or being saved.';
  rsRichEditCannotReplace = 'The file %s could not be replaced; it was left as it was.';
  rsRichEditCannotWrite   = 'The file %s cannot be written; it was left as it was.';
  rsRichEditBusy          = 'The document cannot be replaced now: it is being loaded or saved.';
  rsRichEditReplaceInEdit = 'The document cannot be replaced between BeginEdit and EndEdit: the block is one undo step, and a new content has no undo.';
  { Why an edit the user asked for (a key, the menu) was not made: what
    TTyCustomRichEdit.EditRefused and OnEditRefused are told, and what the editing methods
    raise. }
  rsRichEditRefusedLoading    = 'The document is still being loaded: it cannot be changed yet.';
  rsRichEditRefusedIncomplete = 'The document holds only a part of its file (the load was cancelled): it cannot be changed.';
  rsRichEditRefusedSaving     = 'The document is being saved: it cannot be changed meanwhile.';
  rsRichEditRefusedFixedRow   = 'This table row holds a nested table and is kept as the file has it: its text cannot be changed.';
  rsRichEditRefusedRange      = 'This part of the document cannot be edited.';
  rsRichEditRefusedCells      = 'This selection across table cells cannot be cut or changed this way (cells selected alone can be cleared or typed over).';
  rsRichEditRefusedLongPara   = 'This paragraph is too long to edit here: what is typed past the part shown would not be seen.';
  rsRichEditRefusedPicture    = 'The picture is too large to go into the document.';
  rsRichEditRefusedPlainPaste = 'A plain text document takes only text: a picture or formatted text cannot be pasted into it.';
  rsRichEditRefusedMemory     = 'There is not enough memory to paste this.';
  rsRichEditRefusedPasteRows  = 'Table rows cannot be pasted over rows of a table: paste them outside the table, or into a cell as its text.';
  { A field's stored result (TTyRichFieldMark): the engine raises it too. }
  rsRichEditRefusedField      = 'This text is a field''s result (a link, a page number, a table of contents). It cannot be changed here; select the whole field to delete it.';
  { A picture inserted from code (TTyCustomRichEdit.InsertPictureFromFile and the other
    insert methods) that cannot go in. %s is the system's message. }
  rsRichEditRefusedPlainPicture = 'A plain text document cannot hold a picture.';
  rsRichEditRefusedMetafile   = 'A metafile (WMF or EMF) cannot be inserted as a picture.';
  rsRichEditRefusedNoPicture  = 'This is not a picture that can be read.';
  rsRichEditRefusedPictureFile = 'The picture file cannot be read: %s';
  rsRichEditRefusedPage       = 'The page''s margins leave no width for the text.';
  { A link the user asked for (TTyCustomRichEdit.InsertLink, SetLink, RemoveLink) that cannot
    be made, changed or removed there. }
  rsRichEditRefusedPlainLink  = 'A plain text document cannot hold a link.';
  rsRichEditRefusedLinkAddress = 'A link needs an address.';
  rsRichEditRefusedLinkParagraphs = 'A link''s text lies within one paragraph: select text inside a paragraph (or a table cell).';
  rsRichEditRefusedLinkAroundField = 'A link cannot be made around a link or another field.';
  rsRichEditRefusedNoLink     = 'There is no link at the caret.';
  { A bookmark the user asked for (TTyCustomRichEdit.AddBookmark, DeleteBookmark,
    RenameBookmark) that cannot be added, deleted or renamed. }
  rsRichEditRefusedPlainBookmark = 'A plain text document cannot hold a bookmark.';
  rsRichEditRefusedBookmarkName = 'A bookmark''s name begins with a letter and holds only letters, digits and "_" - at most 40 of them.';
  rsRichEditRefusedNoBookmark = 'There is no bookmark of that name.';
  rsRichEditRefusedBookmarkExists = 'There is a bookmark of that name already.';
  { A picture of the document handed over as an image (TTyRichPicture.AssignTo) that the
    control itself shows as a placeholder. }
  rsRichPictureNotShown = 'This picture cannot be made an image: it is a metafile that draws more than one bitmap, or of a format the control does not read.';
  { A table action (TTyCustomRichEdit.InsertTable, InsertRow, DeleteColumn and the like, and
    Tab in a table's last cell) that the table or the place does not allow. The first %d
    is the most rows a table can have, the second (and the one of ...TableColumns) the most
    columns. }
  rsRichEditRefusedPlainTable    = 'A plain text document cannot hold a table.';
  rsRichEditRefusedNoTable       = 'The caret is not in a table.';
  rsRichEditRefusedTableInTable  = 'A table cannot be inserted into a table.';
  rsRichEditRefusedMergedCells   = 'This table has merged cells: its rows and columns cannot be inserted or deleted.';
  rsRichEditRefusedNestedTable   = 'This table has a table inside one of its cells: its rows and columns cannot be inserted or deleted.';
  rsRichEditRefusedTableNotWhole = 'This table is too large, or not complete in its file, for its rows and columns to be inserted or deleted.';
  rsRichEditRefusedDeleteNotWhole = 'This table is too large, or not complete in its file, to be deleted as a whole.';
  rsRichEditRefusedSelectNotWhole = 'This table is too large, or not complete in its file, for a whole column or the whole table to be selected.';
  rsRichEditRefusedResizeNotWhole = 'This table is too large, or not complete in its file, for a whole column to be resized.';
  rsRichEditRefusedResizeNested = 'This row holds a table inside one of its cells: its cells'' widths, its height and its look cannot be changed.';
  rsRichEditRefusedTableWidth   = 'A table can be at most %d inches wide: these columns would make it wider.';
  rsRichEditRefusedNotRectangle = 'The selected cells do not form a rectangle: they cannot be merged into one cell.';
  rsRichEditRefusedMergeWhich    = 'Select two or more cells of one table to merge them.';
  rsRichEditRefusedMergeNested   = 'This table has a table inside one of its cells: its cells cannot be merged.';
  rsRichEditRefusedSplitNested   = 'This table has a table inside one of its cells: its cells cannot be split.';
  rsRichEditRefusedSplitNumbers  = 'A cell is split into 1 or more columns and 1 or more rows, two parts at least.';
  rsRichEditRefusedSplitRows     = 'The rows must divide the %d rows the cell covers.';
  rsRichEditRefusedSplitCells    = 'A row has at most %d cells.';
  rsRichEditRefusedSplitTableRows = 'A table has at most %d rows.';
  rsRichEditRefusedSplitWhich    = 'Put the caret in a cell, or select one cell, to split it.';
  rsRichEditRefusedDistributeMerged = 'This table has merged cells: its columns cannot be made equally wide.';
  rsRichEditRefusedFormatNotWhole = 'This table is too large, or not complete in its file, for all of its rows to be changed.';
  rsRichEditPasteCellsDropped = 'Some of the pasted cells did not fit in the table''s columns and were left out.';
  rsRichEditRefusedIrregularRows = 'The rows of this table do not all have the same number of cells: its columns cannot be inserted or deleted.';
  rsRichEditRefusedTableSize     = 'A table can have 1 to %d rows and 1 to %d columns.';
  rsRichEditRefusedTableColumns  = 'This table has as many columns as a table can have (%d).';
  { What the document's engine raises when a command cannot be carried out (an edit made
    from code sees them; the control tells the user its own reasons above). }
  rsRichModelNestedRow        = 'This row holds a nested table and is kept as the file has it: its text cannot be changed';
  rsRichModelPartRefused      = 'Part %d of the command (%s) cannot be carried out';
  { The line under a paragraph too long to lay out whole (more than
    CRichMaxParaLayoutChars characters). %s is how many characters are not shown. }
  rsRichEditParaNotShown  = '%s more characters of this paragraph are not shown.';

  { --- TTyRichEdit's actions (tyControls.RichEdit.Actions) ----------------------
    The captions and hints of the ready-made actions for menus and toolbars. }
  rsRichActBold              = '&Bold';
  rsRichActBoldHint          = 'Bold';
  rsRichActItalic            = '&Italic';
  rsRichActItalicHint        = 'Italic';
  rsRichActUnderline         = '&Underline';
  rsRichActUnderlineHint     = 'Underline';
  rsRichActStrikeOut         = 'Stri&kethrough';
  rsRichActStrikeOutHint     = 'Strikethrough';
  rsRichActSuperscript       = 'Su&perscript';
  rsRichActSuperscriptHint   = 'Superscript';
  rsRichActSubscript         = 'Subs&cript';
  rsRichActSubscriptHint     = 'Subscript';
  rsRichActAlignLeft         = 'Align &Left';
  rsRichActAlignLeftHint     = 'Align left';
  rsRichActAlignCenter       = '&Center';
  rsRichActAlignCenterHint   = 'Center';
  rsRichActAlignRight        = 'Align &Right';
  rsRichActAlignRightHint    = 'Align right';
  rsRichActJustify           = '&Justify';
  rsRichActJustifyHint       = 'Justify';
  rsRichActBullets           = 'B&ullets';
  rsRichActBulletsHint       = 'Bulleted list';
  rsRichActNumbering         = '&Numbering';
  rsRichActNumberingHint     = 'Numbered list';
  rsRichActIndentIncrease    = '&Increase Indent';
  rsRichActIndentIncreaseHint = 'Increase indent';
  rsRichActIndentDecrease    = '&Decrease Indent';
  rsRichActIndentDecreaseHint = 'Decrease indent';
  rsRichActInsertPicture     = '&Picture...';
  rsRichActInsertPictureHint = 'Insert a picture from a file';
  rsRichActInsertTable       = '&Table';
  rsRichActInsertTableHint   = 'Insert a table';
  rsRichActInsertLink        = '&Link...';
  rsRichActInsertLinkHint    = 'Insert a link, or change the link at the caret';
  rsRichActRemoveLink        = 'Remo&ve Link';
  rsRichActRemoveLinkHint    = 'Remove the link at the caret, keeping its text';
  rsRichActFind              = '&Find...';
  rsRichActFindHint          = 'Find';
  rsRichActReplace           = '&Replace...';
  rsRichActReplaceHint       = 'Replace';
  rsRichActUndo              = '&Undo';
  rsRichActUndoHint          = 'Undo';
  rsRichActRedo              = '&Redo';
  rsRichActRedoHint          = 'Redo';
  rsRichActZoomIn            = 'Zoom &In';
  rsRichActZoomInHint        = 'Zoom in';
  rsRichActZoomOut           = 'Zoom &Out';
  rsRichActZoomOutHint       = 'Zoom out';
  rsRichActZoomReset         = '&100%';
  rsRichActZoomResetHint     = 'Zoom to 100%';
  { %s = the text looked for }
  rsRichActNotFound          = 'Cannot find "%s".';
  { The insert picture action's file filter: %s = the file masks of every picture format read }
  rsRichActPictureFiles      = 'Pictures (%s)';
  rsRichActAllFiles          = 'All files';
  rsRichActCut               = '&Cut';
  rsRichActCutHint           = 'Cut';
  rsRichActCopy              = '&Copy';
  rsRichActCopyHint          = 'Copy';
  rsRichActPaste             = '&Paste';
  rsRichActPasteHint         = 'Paste';
  rsRichActSelectAll         = 'Select &All';
  rsRichActSelectAllHint     = 'Select all';
  rsRichActDelete            = '&Delete';
  rsRichActDeleteHint        = 'Delete the selection';
  rsRichActTextColor         = 'Text &Color';
  rsRichActTextColorHint     = 'Text color';
  rsRichActHighlightColor    = '&Highlight';
  rsRichActHighlightColorHint= 'Highlight color';
  rsRichActFontName          = '&Font';
  rsRichActFontNameHint      = 'Font';
  rsRichActFontSize          = 'Font &Size';
  rsRichActFontSizeHint      = 'Font size';
  rsRichActFontGrow          = '&Grow Font';
  rsRichActFontGrowHint      = 'Larger font';
  rsRichActFontShrink        = 'S&hrink Font';
  rsRichActFontShrinkHint    = 'Smaller font';
  rsRichActClearFormat       = 'Clear &Formatting';
  rsRichActClearFormatHint   = 'Clear formatting';
  rsRichActLineSpacing       = 'Line &Spacing';
  rsRichActLineSpacingHint   = 'Line spacing';
  rsRichActParaSpacing       = 'Paragraph S&pacing';
  rsRichActParaSpacingHint   = 'Space before and after the paragraph';
  rsRichActRowAbove          = 'Insert Row &Above';
  rsRichActRowAboveHint      = 'Insert a row above';
  rsRichActRowBelow          = 'Insert Row &Below';
  rsRichActRowBelowHint      = 'Insert a row below';
  rsRichActColumnLeft        = 'Insert Column &Left';
  rsRichActColumnLeftHint    = 'Insert a column on the left';
  rsRichActColumnRight       = 'Insert Column &Right';
  rsRichActColumnRightHint   = 'Insert a column on the right';
  rsRichActDeleteRow         = 'Delete &Row';
  rsRichActDeleteRowHint     = 'Delete the row';
  rsRichActDeleteColumn      = 'Delete &Column';
  rsRichActDeleteColumnHint  = 'Delete the column';
  rsRichActDeleteTable       = 'Delete &Table';
  rsRichActDeleteTableHint   = 'Delete the table';
  rsRichActSelectCell        = 'Select &Cell';
  rsRichActSelectCellHint    = 'Select the cell';
  rsRichActSelectRow         = 'Select &Row';
  rsRichActSelectRowHint     = 'Select the row';
  rsRichActSelectColumn      = 'Select Colu&mn';
  rsRichActSelectColumnHint  = 'Select the column';
  rsRichActSelectTable       = 'Select &Table';
  rsRichActSelectTableHint   = 'Select the whole table';
  rsRichActClearCells        = 'Clear Cell &Contents';
  rsRichActClearCellsHint    = 'Clear the contents of the selected cells';
  rsRichActMergeCells        = '&Merge Cells';
  rsRichActMergeCellsHint    = 'Merge the selected cells into one';
  rsRichActSplitCell         = 'S&plit Cells...';
  rsRichActSplitCellHint     = 'Split the cell into columns and rows';
  rsRichActCellShading = '&Shading';
  rsRichActCellShadingHint = 'Give the selected cells a shading';
  rsRichActCellBorders = '&Borders';
  rsRichActCellBordersHint = 'Set the selected cells'' borders';
  rsRichActCellPadding = 'Cell &Padding';
  rsRichActCellPaddingHint = 'Set the selected cells'' padding';
  rsRichActCellVAlign = 'Cell &Alignment';
  rsRichActCellVAlignHint = 'Set where the selected cells'' content sits';
  rsRichActTableAlign = 'Table A&lignment';
  rsRichActTableAlignHint = 'Align the table';
  rsRichActTableProperties = 'Table P&roperties...';
  rsRichActTablePropertiesHint = 'Change the table''s properties';
  rsRichActAutoFitColumn = 'Fit Column to &Contents';
  rsRichActAutoFitColumnHint = 'Make the column as wide as its contents';
  rsRichActDistributeColumns = 'Distribute &Columns';
  rsRichActDistributeColumnsHint = 'Make the columns equally wide';
  rsRichActDistributeRows = 'Distribute &Rows';
  rsRichActDistributeRowsHint = 'Make the rows equally high';
  rsRichActFitTableToWindow = 'Fit Table to &Window';
  rsRichActFitTableToWindowHint = 'Make the table as wide as the text';

  { --- TTyTerminalView context menu ------------------------------------------
    The terminal's own four-item menu reuses Copy / Paste / Select All above; this is
    its fourth item, which clears the scrollback. }
  rsTerminalMenuClear = 'Clear';

  { --- TTyTerminalColorScheme ---------------------------------------------------
    Reading and writing a Windows Terminal colour scheme (tyControls.Terminal.ColorScheme).
    %s in the name lists = up to 20 names joined with ', '. }
  rsTermSchemeUtf16 = 'UTF-16 text is not supported; save the file as UTF-8';
  { %s = fpjson's message, which carries the line and column }
  rsTermSchemeBadJson = 'Not valid JSON: %s';
  rsTermSchemeNotObject = 'Expected a colour scheme object or a settings file with "schemes"';
  rsTermSchemeSchemesNotArray = '"schemes" is not an array';
  { %s = the name asked for, %s = the complete schemes in the text }
  rsTermSchemeNotFound = 'No colour scheme named "%s". Schemes in the text: %s';
  { %s = the name asked for; the text has no complete scheme to list }
  rsTermSchemeNotFoundNone = 'No colour scheme named "%s", and the text has no complete colour scheme';
  { %s = the name asked for; the text is a single scheme object without a name }
  rsTermSchemeNotFoundUnnamed = 'No colour scheme named "%s"; the scheme in the text has no name';
  { inside rsTermSchemeBadJson; %d = the most levels of brackets and braces allowed }
  rsTermSchemeTooDeep = 'nested more than %d levels deep';
  { %d = the largest file read, in MB }
  rsTermSchemeTooBig = 'The file is larger than %d MB; a colour scheme file is far smaller';
  rsTermSchemeNeedName = 'The text has several colour schemes; choose one: %s';
  rsTermSchemeNoneValid = 'The text has no complete colour scheme (a name and all 16 colours)';
  { %s = the missing keys, as Windows Terminal names them }
  rsTermSchemeMissingKeys = 'Missing colours: %s';
  { %s = the key, %s = the value as written }
  rsTermSchemeBadColor = '"%s" is not a colour (#rgb or #rrggbb): %s';
  rsTermSchemeNoName = 'The colour scheme has no name';

  { --- TTyUpDown -------------------------------------------------------------
    Raised when a second up-down is pointed at a control another one already drives.
    Two steppers writing one field is not a configuration, it is a fight, and the
    silent version of it is unbearable to debug -- so it is refused out loud, the way
    LCL refuses it (customupdown.inc:380-389). %s = the field's name, %s = the name of
    the up-down that already has it. }
  rsTyUpDownAlreadyAssociated =
    '"%s" is already associated with the up-down "%s".';

  { --- TTyVirtualImageList -----------------------------------------------------
    Raised (EInvalidOperation) when Names is assigned in the Object Inspector while AutoFill
    is on: the names are the collection's then, and an edit that silently snapped back would
    look like a bug. }
  rsTyVirtualImageListAutoFillNames =
    'Names follows the Collection while AutoFill is True. Set AutoFill to False to edit Names.';

  // --- Design-time hints (shown in the IDE designer) ---
  rsTyGraphicControlOnForm =
    'The graphic control "%s" was placed directly on the form.'#10 +
    'Windowless (graphic) controls paint onto the form itself and will be HIDDEN behind the '#10 +
    'content area. Move it into the Surface content container so it stays visible.';
  { Drawn inside a TTyToolWindowActions at design time when its window will not use it:
    a second actions area in the same tool window (a paste), or one that is not in a tool
    window at all (undo of a delete re-creates it on the form). Both are hidden at run time.
    Kept to a glance-sized reminder on purpose: the area is sized to fit the note, and a
    side bar is only 240px wide by default. The why belongs in the control docs. }
  rsTyToolWindowActionsExtra =
    'Unused actions area';
  rsTyToolWindowActionsOrphan =
    'Not in a tool window';
  { Drawn by TTyToolWindowBar at design time: in the content area of a bar with no tool
    windows, and in a line reserved at the bottom of the content area when a control that is
    not a tool window got into the bar (a paste). Such a control is hidden at run time. }
  rsTyToolWindowBarEmpty =
    'Add a tool window';
  rsTyToolWindowBarStray =
    'Not a tool window: hidden at run time';
  { Drawn at design time along the top of a TTyToolWindow whose parent is not a tool window
    bar: undo of a delete re-creates it on the form, a paste can drop it anywhere. It stays
    hidden at run time. Right-click it -> "Move Back into Bar" puts it back. }
  rsTyToolWindowOrphan =
    'Not in a tool window bar: hidden at run time';
  { Drawn at design time in a line reserved at the bottom of a bar's content area when
    another bar on the same TTyToolWindowManager has the same Placement. Every such bar is
    left out of cross-bar drags, MoveWindow and layout strings; reordering inside it still
    works. Short on purpose: a side bar is 240px wide by default. }
  rsTyToolWindowBarConflict =
    'Same Placement as another bar';
  { Hints on the bottom bar's tab row (TTyToolWindowBar.HeaderHint): the maximize button
    (its two states), the hide button that collapses the whole bottom bar, and the
    overflow button that lists the tabs that did not fit. }
  rsTyToolWindowMaximize = 'Maximize';
  rsTyToolWindowRestore  = 'Restore';
  rsTyToolWindowCollapse = 'Hide';
  rsTyToolWindowMore     = 'More';
  { Raised (EInvalidOperation) when code moves a tool window straight from a side bar to a
    bottom bar or back at run time (TTyToolWindow.SetParent): the header mode and the layout
    key differ between the two kinds. }
  rsTyToolWindowCrossBarMove =
    'A tool window cannot move between a side bar and a bottom bar';
  { Drawn in the drop zone that stands in for a hidden (empty) side bar while a tool window is
    being dragged: releasing inside it moves the window there and the bar appears. Must fit a
    side bar's default width (240 logical px). }
  rsTyToolWindowDropLeft  = 'Drop here to show the left side bar';
  rsTyToolWindowDropRight = 'Drop here to show the right side bar';

  // --- Title bar: the window menu (right-click, the icon, Alt+Space) ---
  // The same items, order and mnemonics as the Windows system menu.
  rsTyWindowMenuRestore  = '&Restore';
  rsTyWindowMenuMinimize = 'Mi&nimize';
  rsTyWindowMenuMaximize = 'Ma&ximize';
  rsTyWindowMenuClose    = '&Close';

  // --- Value list editor: default column titles ---
  rsTyValueListKeyTitle = 'Key';
  rsTyValueListValueTitle = 'Value';

  // --- Property grid: a value the grid could not write back ---
  // %s = the text the user entered, %s = the property's name.
  rsTyPropGridInvalidValue = '''%s'' is not a valid value for %s';
  // %s = the property's name, then the lowest and highest value it takes.
  rsTyPropGridOutOfRange   = '%s must be between %s and %s';
  // A component-reference row: the "no component" entry, and a name that matches nothing.
  rsTyPropGridNone         = '(none)';
  rsTyPropGridNoComponent  = 'There is no component named ''%s'' to choose';
  // A collection row's value: %d = how many items it has.
  rsTyPropGridItems        = '(%d items)';
  // The TStrings editor: %s = the property's path ('Lines', 'Memo.Lines').
  rsTyPropGridStringsTitle  = 'Edit %s';
  rsTyPropGridStringsPrompt = 'One entry per line:';
  // The menu of a collection row and of its items (the keys are shown beside them).
  rsTyPropGridAddItem    = 'Add Item';
  rsTyPropGridDeleteItem = 'Delete Item';
  rsTyPropGridMoveUp     = 'Move Up';
  rsTyPropGridMoveDown   = 'Move Down';
  // The built-in categories of ShowCategories (the headings; also '@Layout' in ExpandedProperties).
  rsTyPropGridCatLayout     = 'Layout';
  rsTyPropGridCatAppearance = 'Appearance';
  rsTyPropGridCatBehavior   = 'Behavior';
  rsTyPropGridCatEvents     = 'Events';
  rsTyPropGridCatOther      = 'Other';

  // --- Toggle switch: the state text beside the switch (ShowStateCaption, #424) ---
  // The defaults of StateCaptions.CaptionOn / CaptionOff. Short: they sit beside a 44 px switch.
  rsTyToggleSwitchOn  = 'On';
  rsTyToggleSwitchOff = 'Off';

  // --- Search box (#435): the placeholder a fresh one shows, and its clear button's hint ---
  rsTySearchBoxHint  = 'Search';
  rsTySearchBoxClear = 'Clear';
  // --- Hot key (#436): what the field shows while no shortcut is set ---
  rsTyHotKeyNone = 'None';

  { --- Calendar / DateTimePicker: month & weekday names ----------------------
    The names TTyCalendar and TTyDateTimePicker render ('August', 'Sun', ...).
    These are the one place where the runtime controls draw prose the APP never
    supplied, and the app's language and the OS locale can disagree about it: a
    Chinese-locale machine running an app translated to English must say
    'August', and an untranslated app on the same machine must keep saying
    八月. Neither source is right on its own, so the render path resolves them
    through TyDateTimeNames (tyControls.Calendar), with this precedence:

      1. the app's explicit choice   (TyDateTimeNameSource := dnLocale / dnTranslation)
      2. a loaded translation        (these resourcestrings, IF a catalogue is loaded)
      3. the OS locale               (DefaultFormatSettings -- the pre-3.0 source)

    "A catalogue is loaded" is decided by rsTyDateTimeNamesLang below: every
    shipped catalogue -- INCLUDING the English one, whose name entries are
    identical to the msgids -- translates it to its own language code, so the
    value differing from the compile-time '__locale__' means exactly "someone
    loaded a catalogue on purpose" and can neither false-positive (nothing else
    in the process writes resourcestrings) nor miss an English catalogue (its
    sentinel msgstr is 'en', which differs from '__locale__' even though every
    other entry equals its msgid). A catalogue that deliberately does NOT
    translate the sentinel keeps tier 3: that is the documented opt-out for a
    language that prefers the OS's own month names.

    Order and indices are TFormatSettings' (day 1 = Sunday .. 7 = Saturday).
    Keep '__locale__' equal to TyDateTimeNamesUntranslatedMark in
    tyControls.Calendar.pas -- test.calendar pins the two together. }
  rsTyDateTimeNamesLang = '__locale__';
  rsTyLongMonth1  = 'January';
  rsTyLongMonth2  = 'February';
  rsTyLongMonth3  = 'March';
  rsTyLongMonth4  = 'April';
  rsTyLongMonth5  = 'May';
  rsTyLongMonth6  = 'June';
  rsTyLongMonth7  = 'July';
  rsTyLongMonth8  = 'August';
  rsTyLongMonth9  = 'September';
  rsTyLongMonth10 = 'October';
  rsTyLongMonth11 = 'November';
  rsTyLongMonth12 = 'December';
  rsTyShortMonth1  = 'Jan';
  rsTyShortMonth2  = 'Feb';
  rsTyShortMonth3  = 'Mar';
  rsTyShortMonth4  = 'Apr';
  rsTyShortMonth5  = 'May';
  rsTyShortMonth6  = 'Jun';
  rsTyShortMonth7  = 'Jul';
  rsTyShortMonth8  = 'Aug';
  rsTyShortMonth9  = 'Sep';
  rsTyShortMonth10 = 'Oct';
  rsTyShortMonth11 = 'Nov';
  rsTyShortMonth12 = 'Dec';
  rsTyLongDay1 = 'Sunday';
  rsTyLongDay2 = 'Monday';
  rsTyLongDay3 = 'Tuesday';
  rsTyLongDay4 = 'Wednesday';
  rsTyLongDay5 = 'Thursday';
  rsTyLongDay6 = 'Friday';
  rsTyLongDay7 = 'Saturday';
  rsTyShortDay1 = 'Sun';
  rsTyShortDay2 = 'Mon';
  rsTyShortDay3 = 'Tue';
  rsTyShortDay4 = 'Wed';
  rsTyShortDay5 = 'Thu';
  rsTyShortDay6 = 'Fri';
  rsTyShortDay7 = 'Sat';
  // --- Shell controls (#445) ---
  // A drive with its volume label: %0:s is the label, %1:s the drive's name -- 'Data (D:)'.
  rsTyVolumeCaption = '%0:s (%1:s)';

  { --- Tree view: a tree file that does not describe a tree (#416) ---
    TTyTreeView.LoadFromFile / LoadFromStream: one node per line, indented by tabs, each
    line at most one tab deeper than the one before it and the first not at all.
    %d = the line (from 1), %d = its tabs, %d = the most it could have had. }
  rsTyTreeLoadBadLevel = 'Line %d of the tree file is indented by %d tabs, but at most %d are allowed there.';

  { The tooltips of a tab strip's new-tab and all-tabs buttons (ShowAddTabButton,
    ShowTabsMenuButton). }
  rsTyTabNewTabHint = 'New tab';
  rsTyTabAllTabsHint = 'All tabs';

  { How a calendar mark that falls every year (TTyCalendarMark.Annual) names itself in the
    collection editor; %s is its date. }
  rsTyCalendarMarkAnnual = '%s (annual)';

{ ==================== which language the names come from ==================== }

{ MOVED HERE FROM tyControls.Calendar, and the move is the point: a time AXIS
  writes month names too, and the chart units are deliberately free of the LCL.
  Left where it was, either the chart would have dragged Controls and BGRABitmap
  into a pure scale unit, or it would have grown a second name table -- and a
  library whose calendar says 八月 while its chart says Aug is worse than one
  that says Aug twice. The names were always here; now the rule that picks them
  is too. }

type
  { Where the calendar and the date-time picker take their month & weekday names
    from. The two sources can legitimately disagree -- the OS locale is the
    MACHINE's language, a loaded catalogue is the APP's -- and 3.0's bug was
    picking the machine unconditionally: an app translated to English still
    titled its calendar 八月 on a Chinese-locale Windows.

      dnAuto         names follow a loaded translation when one is loaded,
                     the OS locale otherwise (the default; see TyDateTimeNames)
      dnLocale       always DefaultFormatSettings -- the pre-3.0 behaviour
      dnTranslation  always the library resourcestrings (compile-time English
                     until a catalogue patches them)

    An app that wants names NEITHER source has (say, its own abbreviations)
    already holds both pens: write DefaultFormatSettings and force dnLocale, or
    ship a tycontrols catalogue and let dnAuto see it. There is deliberately no
    third name store to keep in sync with those two. }
  TTyDateTimeNameSource = (dnAuto, dnLocale, dnTranslation);

var
  { The app's explicit choice -- tier 1 of the precedence, set once at startup
    (or on a language switch; the controls re-resolve on every paint). A global
    and not a property because the app's language is one fact, not 40 per-form
    facts -- same shape as TyLocaleFirstDayOfWeek and TyFallbackFontName. }
  TyDateTimeNameSource: TTyDateTimeNameSource = dnAuto;

const
  { rsTyDateTimeNamesLang's COMPILE-TIME value, for comparing against its current
    one. The comparison is the whole load-detector, so the two literals must stay
    identical -- test.calendar pins them. Public so tests and diagnostic code name
    the marker instead of repeating the string. }
  TyDateTimeNamesUntranslatedMark = '__locale__';

{ True when TyDateTimeNames will take the names from the resourcestrings rather
  than from DefaultFormatSettings. Under dnAuto this is "has any catalogue been
  loaded": every shipped tycontrols catalogue (including the English one, whose
  name entries equal their msgids) translates the rsTyDateTimeNamesLang sentinel
  to its language code, so the sentinel differing from its compile-time value is
  proof of a deliberate load. It cannot false-positive -- nothing else in the
  process writes resourcestrings -- and a hand-rolled catalogue that omits the
  sentinel keeps OS-locale names, which is the documented opt-out. }
function TyDateTimeNamesTranslated: Boolean;

{ The format settings the calendar and the picker RENDER with: the process
  DefaultFormatSettings, with the month/weekday names replaced from the library
  resourcestrings when TyDateTimeNamesTranslated says so. Everything that is a
  CONVENTION rather than a language -- separators, date order, the short-date
  pattern an empty DateFormat falls back to -- always stays the locale's: a
  Chinese-locale machine forced to English still writes 2026/8/7, it just says
  'August' where a name is asked for. Resolved at call time, never cached, so a
  catalogue loaded (or switched) after startup is honoured by the next paint. }
function TyDateTimeNames: TFormatSettings;


implementation

function TyDateTimeNamesTranslated: Boolean;
begin
  case TyDateTimeNameSource of
    dnLocale:      Result := False;
    dnTranslation: Result := True;
  else // dnAuto
    { Read the resourcestring EVERY time, never a copy taken at unit init:
      catalogues load from the program body, long after this unit initialised,
      and an init-time copy would freeze the English default forever. }
    Result := rsTyDateTimeNamesLang <> TyDateTimeNamesUntranslatedMark;
  end;
end;

{ TyDateTimeNames }

function TyDateTimeNames: TFormatSettings;
begin
  Result := DefaultFormatSettings;
  if not TyDateTimeNamesTranslated then Exit;
  Result.LongMonthNames[1]   := rsTyLongMonth1;
  Result.LongMonthNames[2]   := rsTyLongMonth2;
  Result.LongMonthNames[3]   := rsTyLongMonth3;
  Result.LongMonthNames[4]   := rsTyLongMonth4;
  Result.LongMonthNames[5]   := rsTyLongMonth5;
  Result.LongMonthNames[6]   := rsTyLongMonth6;
  Result.LongMonthNames[7]   := rsTyLongMonth7;
  Result.LongMonthNames[8]   := rsTyLongMonth8;
  Result.LongMonthNames[9]   := rsTyLongMonth9;
  Result.LongMonthNames[10]  := rsTyLongMonth10;
  Result.LongMonthNames[11]  := rsTyLongMonth11;
  Result.LongMonthNames[12]  := rsTyLongMonth12;
  Result.ShortMonthNames[1]  := rsTyShortMonth1;
  Result.ShortMonthNames[2]  := rsTyShortMonth2;
  Result.ShortMonthNames[3]  := rsTyShortMonth3;
  Result.ShortMonthNames[4]  := rsTyShortMonth4;
  Result.ShortMonthNames[5]  := rsTyShortMonth5;
  Result.ShortMonthNames[6]  := rsTyShortMonth6;
  Result.ShortMonthNames[7]  := rsTyShortMonth7;
  Result.ShortMonthNames[8]  := rsTyShortMonth8;
  Result.ShortMonthNames[9]  := rsTyShortMonth9;
  Result.ShortMonthNames[10] := rsTyShortMonth10;
  Result.ShortMonthNames[11] := rsTyShortMonth11;
  Result.ShortMonthNames[12] := rsTyShortMonth12;
  Result.LongDayNames[1]     := rsTyLongDay1;
  Result.LongDayNames[2]     := rsTyLongDay2;
  Result.LongDayNames[3]     := rsTyLongDay3;
  Result.LongDayNames[4]     := rsTyLongDay4;
  Result.LongDayNames[5]     := rsTyLongDay5;
  Result.LongDayNames[6]     := rsTyLongDay6;
  Result.LongDayNames[7]     := rsTyLongDay7;
  Result.ShortDayNames[1]    := rsTyShortDay1;
  Result.ShortDayNames[2]    := rsTyShortDay2;
  Result.ShortDayNames[3]    := rsTyShortDay3;
  Result.ShortDayNames[4]    := rsTyShortDay4;
  Result.ShortDayNames[5]    := rsTyShortDay5;
  Result.ShortDayNames[6]    := rsTyShortDay6;
  Result.ShortDayNames[7]    := rsTyShortDay7;
end;

end.
