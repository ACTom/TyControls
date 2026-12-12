# Porting Delphi VCL forms to TyControls 4.0

[中文](vcl-migration.md) · [Deliberate differences from LCL](lcl-differences.en.md)

Start with one form that exercises a complete workflow. Convert the Delphi unit and `.dfm` into a Lazarus unit and `.lfm`. Keep the event handlers and data modules. Check the component classes, enum names, event signatures and defaults as you replace each group. Reopen the form and try keyboard navigation, saving and cancelling.

## Replace MDI child windows with document tabs

Set the main and document forms to `FormStyle = fsNormal`. Put a `TTyPageControl` named `Documents` on the main form, set `Align = alClient` and `TabsClosable = True`, and connect `OnTabClose` to the handler below. Remove the document form from the project's auto-create list. Create a separate instance each time you open a document.

Use `Controls`, `tyControls.Form`, `tyControls.PageControl` and `tyControls.TabSheet`. Here `TDocumentForm` is your document form derived from `TTyForm`. Declare the following methods on `TMainForm`. Put the save, discard and cancel decision in the document's `OnCloseQuery` and set `CanClose := False` if the user cancels.

```pascal
procedure TMainForm.OpenDocument(const ATitle: string);
var
  Page: TTyTabSheet;
  Doc: TDocumentForm;
begin
  Page := Documents.AddPage(ATitle);
  try
    Doc := TDocumentForm.Create(Page);
    Doc.Parent := Page;
    Doc.Align := alClient;
    Documents.ActivePage := Page;
    Doc.Show;
  except
    Page.Free;
    raise;
  end;
end;

function TMainForm.CanClosePage(Page: TTyCustomTabSheet): Boolean;
var
  I: Integer;
begin
  for I := 0 to Page.ControlCount - 1 do
    if Page.Controls[I] is TDocumentForm then
      Exit(TDocumentForm(Page.Controls[I]).CloseQuery);
  Result := True;
end;

procedure TMainForm.DocumentsTabClose(Sender: TObject; AIndex: Integer;
  var AllowClose: Boolean);
begin
  AllowClose := CanClosePage(Documents.Pages[AIndex]);
end;

procedure TMainForm.CloseCurrent;
var
  I: Integer;
begin
  I := Documents.ActivePageIndex;
  if I < 0 then Exit;
  if CanClosePage(Documents.Pages[I]) then Documents.RemovePage(I);
end;
```

- The page is both the document's owner and its visual parent. Set the parent before showing the form to avoid a flash of a separate window. Freeing the page frees its document. Put cleanup in the destructor or `OnDestroy`. Freeing a page directly bypasses the document's `OnClose`.
- The tab's close button calls `OnTabClose` and removes the page if allowed. Only set the decision in that handler. Route menu commands and shortcuts through `CloseCurrent`, since `RemovePage` bypasses the event. In the main form's `OnCloseQuery`, call `CanClosePage` for each page. Stop at the first veto and keep the pages alive until all documents agree to close.
- Look up the current document through `Documents.ActivePage` and update menus and toolbars on `Documents.OnChange`. A close request can target an inactive tab, so use the index passed to the event. Reordering changes indices. Store persistent identity in the document. Tabs show one document at a time. Redesign any workflows that depend on native MDI tiling, cascading or automatic menu merging.
- Use a [TTyFrame](controls/frame.md) for a reusable view. See [embedding a form](controls/ttyform.md) for focus, shortcuts and window behaviour, and the [tab example](../examples/classic/tabcontrol/) for adding and removing pages at run time.

## Common porting decisions

| Scenario | Approach |
|---|---|
| A navigation pane needs its own theme | Set the `Controller` of the `TTySplitView`. Leave the property empty on its children to inherit the nearest controller through the visual parent chain. An explicit assignment takes priority. |
| A fixed-width caption or narrow card clips text | `TTyLabel.AutoSize` defaults to `False`. Let short labels size to fit, reserve height for wrapping text, let cards wrap in a `TTyFlowPanel` and provide scrolling for overflow. Check the longest translation at high DPI. |
| A layout panel or image needs a plain background | Set `StyleOverride` on `TTyPanel` or `TTyImage` to `border-width: 0; background: transparent;`. Use `TTyImage.Transparent = True` if the graphic should also use its own transparent colour or mask. |
| A copied form fails to read an enum value | In the `.lfm`, replace `bsTopLine`, `dowSunday` and `vsReport` with `tbsTopLine`, `wdSunday` and `lvsReport` respectively. Pascal code can use the calendar unit's `dowSunday` constant. Form files use the enum name. |
| Row zero used to hold column titles | Set up `TTyStringGrid.Header.Columns` and include `hoVisible` in `Header.Options`. For titles alone, set `FixedRows = 0` and put data in row zero. A frozen data row remains selectable. |
| Lists and trees | `TTyListBox.Count` is a property. A tree's `Selected` is a node handle. In item mode, check for a selection before calling `Tree.NodeItem[Tree.Selected]`. Use `ScrollIntoView` to reach a node in an expanded branch. |
| Text and files | `TTyMemo` preserves the actual final line ending. Set a specific file terminator explicitly on export if required. File dialogs watch the current directory while open when you opt in with `AutoRefresh`. |
| Data binding and printing | Add `tycontrols_db` for data-aware controls. The print, printer setup and page setup dialogs use the optional `tycontrols_print` package and `Printer4Lazarus`. The application submits the print job after the user accepts the settings. |

When upgrading older TyControls forms, review these changes too. `TTyHeaderControl.Sections` is a collection. Call `Sections.Add` and set properties on the returned item. `TTyLinkLabel` and `TTyDBImage` are now windowed controls. Check type casts, focus and tab order. Set `TTyControlBar.BandGrippers` to `False` to keep the previous appearance.

Open [Containers](../examples/classic/containers/) for layouts and navigation, [ListView](../examples/classic/listview/) for virtual item templates, [DB controls](../examples/classic/dbcontrols/) for record cards, and [Shell](../examples/classic/shell/) for file watching. The [printing example](../examples/classic/printdialogs/) opens all three settings dialogs without sending a print job.
