# Delphi rules

## Visual components go in the DFM, never created in code
- Every visual component on a form (TFlexiButton, TPageControl, TTabSheet,
  TPanel, TStringGrid, TLabel, TEdit, check boxes, combo boxes, image lists …)
  must be placed in the .dfm, so it can be seen and moved in the form designer.
- Do not create them at run time (TXxx.Create, setting Parent/Left/Top/Align
  in code), and do not move or resize them from code unless I ask for it.
- Code may only set run-time values: Caption, Visible, Enabled, items, data.
- If code needs a new control, add it to the .dfm (and its field to the
  form class) instead, then wire its events in the DFM too.
- When writing .dfm by hand, keep the IDE's own format: colours as clXxx or
  decimal numbers (never $hex), the file's existing encoding and CRLF.
- If a rule here would make something impossible, ask me first.
