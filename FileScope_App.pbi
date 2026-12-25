; ==============================================================================
;  FileScope_App.pbi - what the window shows and what its controls do
;
;  Author: ZebnClaude
;  FileScope.pb calls: App_Start, App_Event, App_Timer and App_End.
; ==============================================================================

#App_TimerID = 1
#App_MaxRows = 1000             ; rows shown in a table; the totals cover everything

Structure App_Row               ; for sorting
  Number.d
  Text.s
  Index.i
EndStructure

Structure App_Sort
  Column.i
  Down.i
EndStructure

Global App_Ready, App_LastPhase, App_NextRefresh.q, App_ScanTime.q, App_CheckTime.q
Global App_Type.s, App_Find.s, App_Show.s = "Everything", App_Bars.s = "Space"
Global App_Min.s = "Any size", App_Windows, App_Query.s
Global App_Group, App_File      ; the selected group and file
Global App_SortT.App_Sort, App_SortG.App_Sort, App_SortF.App_Sort
App_SortT\Column = 2 : App_SortT\Down = #True
App_SortG\Column = 3 : App_SortG\Down = #True

;- Text

Procedure.s App_Size(Bytes.q)
  If Bytes < 1024 : ProcedureReturn Str(Bytes) + " B" : EndIf
  If Bytes < 1048576 : ProcedureReturn FormatNumber(Bytes / 1024.0, 1) + " KB" : EndIf
  If Bytes < 1073741824 : ProcedureReturn FormatNumber(Bytes / 1048576.0, 1) + " MB" : EndIf
  ProcedureReturn FormatNumber(Bytes / 1073741824.0, 2) + " GB"
EndProcedure

Procedure.s App_Num(n.q)
  ProcedureReturn FormatNumber(n, 0)
EndProcedure

Procedure.s App_Letter(Version)           ; equal letter = equal contents
  If Version = 0 : ProcedureReturn "?" : EndIf
  If Version <= 26 : ProcedureReturn Chr(64 + Version) : EndIf
  ProcedureReturn "#" + Str(Version)
EndProcedure

Procedure.s App_GroupText(State)
  Select State
    Case #FS_ToCheck   : ProcedureReturn "Not checked"
    Case #FS_Identical : ProcedureReturn "All identical"
    Case #FS_Mixed     : ProcedureReturn "Some identical"
    Case #FS_Different : ProcedureReturn "Different"
    Case #FS_SameFile  : ProcedureReturn "Hard links"
  EndSelect
  ProcedureReturn "Not all readable"
EndProcedure

Procedure.s App_FileText(State)
  Select State
    Case #FS_ToCheck   : ProcedureReturn "Not checked"
    Case #FS_Identical : ProcedureReturn "Identical"
    Case #FS_Different : ProcedureReturn "Different"
    Case #FS_SameFile  : ProcedureReturn "Hard link"
    Case #FS_Online    : ProcedureReturn "Online only"
    Case #FS_Unsure    : ProcedureReturn "Unsure"
  EndSelect
  ProcedureReturn "Not readable"
EndProcedure

Procedure.s App_Class(State)              ; the colour, see FileScope.js
  Select State
    Case #FS_ToCheck                : ProcedureReturn "wait"
    Case #FS_Identical, #FS_Mixed   : ProcedureReturn "dup"
    Case #FS_Different              : ProcedureReturn "diff"
    Case #FS_SameFile               : ProcedureReturn "link"
  EndSelect
  ProcedureReturn "bad"
EndProcedure

Procedure.s App_Path(Item)
  ProcedureReturn FS_Items(Item)\R\Path + "\" + FS_Items(Item)\R\Name
EndProcedure

;- To the page

Procedure App_Script(Script.s)
  WebViewExecuteScript(giWeb, Script)
EndProcedure

Procedure App_Button(ID.s, Text.s, On)
  App_Script("fsButton(" + sZC_Js(ID) + "," + sZC_Js(Text) + "," + Str(Bool(On)) + ")")
EndProcedure

; Cells: separated by Tab
Procedure App_AddRow(Rows, Key.s, Class.s, Cells.s)
  Protected Row = SetJSONArray(AddJSONElement(Rows)), i, n = CountString(Cells, #TAB$) + 1
  SetJSONString(AddJSONElement(Row), Key)
  SetJSONString(AddJSONElement(Row), Class)
  For i = 1 To n
    SetJSONString(AddJSONElement(Row), StringField(Cells, i, #TAB$))
  Next
EndProcedure

Procedure App_SendTable(ID.s, Json, Align.s, *Sort.App_Sort, Selected.s)
  App_Script("fsTable(" + sZC_Js(ID) + "," + ComposeJSON(Json) + ",'" + Align + "'," + Str(*Sort\Column) + "," + Str(*Sort\Down) + "," + sZC_Js(Selected) + ")")
  FreeJSON(Json)
EndProcedure

Procedure App_SortRows(Array Rows.App_Row(1), n, *Sort.App_Sort, ByText)
  Protected Order = #PB_Sort_Ascending
  If *Sort\Down : Order = #PB_Sort_Descending : EndIf
  If n > 1
    If ByText
      SortStructuredArray(Rows(), Order | #PB_Sort_NoCase, OffsetOf(App_Row\Text), TypeOf(App_Row\Text), 0, n - 1)
    Else
      SortStructuredArray(Rows(), Order, OffsetOf(App_Row\Number), TypeOf(App_Row\Number), 0, n - 1)
    EndIf
  EndIf
EndProcedure

;- The three tables

Procedure App_ShowTypes()
  Protected n, i, Json = CreateJSON(#PB_Any), Rows = SetJSONArray(JSONValue(Json)), *T.FS_Type
  LockMutex(FS_Lock)
  Protected Dim R.App_Row(MapSize(FS_Types()))
  ForEach FS_Types()
    *T = @FS_Types() : R(n)\Index = *T : R(n)\Text = *T\Name
    Select App_SortT\Column
      Case 1 : R(n)\Number = *T\Files
      Case 2, 3 : R(n)\Number = *T\Size
      Case 4 : R(n)\Number = *T\SameNamed
      Case 5 : R(n)\Number = *T\Copies
      Case 6 : R(n)\Number = *T\Wasted
    EndSelect
    n + 1
  Next
  App_SortRows(R(), n, @App_SortT, Bool(App_SortT\Column = 0))
  For i = 0 To n - 1
    If i = #App_MaxRows : Break : EndIf
    *T = R(i)\Index
    App_AddRow(Rows, *T\Name, "", *T\Name + #TAB$ + App_Num(*T\Files) + #TAB$ + App_Size(*T\Size) + #TAB$ + StrD(100.0 * *T\Size / (FS_Sum\Size + Bool(FS_Sum\Size = 0)), 1) + " %" + #TAB$ + App_Num(*T\SameNamed) + #TAB$ + App_Num(*T\Copies) + #TAB$ + App_Size(*T\Wasted))
  Next
  UnlockMutex(FS_Lock)
  App_SendTable("tblTypes", Json, "lrrrrrr", @App_SortT, App_Type)
EndProcedure

Procedure App_ShowFiles()
  Protected n, i, Item, Json = CreateJSON(#PB_Any), Rows = SetJSONArray(JSONValue(Json)), *R.Everything::Result, Changed.s
  LockMutex(FS_Lock)
  If App_Group
    Protected Dim R.App_Row(FS_Groups(App_Group)\Count)
    Item = FS_Groups(App_Group)\First
    While Item
      R(n)\Index = Item
      Select App_SortF\Column
        Case 0 : R(n)\Number = FS_Items(Item)\Version : If R(n)\Number = 0 : R(n)\Number = 1e9 : EndIf
        Case 1 : R(n)\Text = FS_Items(Item)\R\Path
        Case 2 : R(n)\Number = FS_Items(Item)\R\Size
        Case 3 : R(n)\Number = FS_Items(Item)\R\DateModified
        Case 4 : R(n)\Text = App_FileText(FS_Items(Item)\State)
      EndSelect
      n + 1
      Item = FS_Items(Item)\NextItem
    Wend
    App_SortRows(R(), n, @App_SortF, Bool(App_SortF\Column = 1 Or App_SortF\Column = 4))
    For i = 0 To n - 1
      If i = #App_MaxRows : Break : EndIf
      Item = R(i)\Index : *R = FS_Items(Item)\R
      Changed = "" : If *R\DateModified : Changed = FormatDate("%yyyy-%mm-%dd %hh:%ii", *R\DateModified) : EndIf
      App_AddRow(Rows, Str(Item), App_Class(FS_Items(Item)\State), App_Letter(FS_Items(Item)\Version) + #TAB$ + *R\Path + #TAB$ + App_Size(*R\Size) + #TAB$ + Changed + #TAB$ + App_FileText(FS_Items(Item)\State))
    Next
  EndIf
  UnlockMutex(FS_Lock)
  App_SendTable("tblFiles", Json, "llrll", @App_SortF, Str(App_File))
EndProcedure

Procedure App_Wanted(*G.FS_Group)         ; does the group pass the filters?
  If App_Type And *G\Type\Name <> App_Type : ProcedureReturn #False : EndIf
  If App_Find And FindString(*G\Name, App_Find, 1, #PB_String_NoCase) = 0 : ProcedureReturn #False : EndIf
  Select App_Show
    Case "Duplicates"         : ProcedureReturn Bool(*G\Copies > 0)
    Case "Different contents" : ProcedureReturn Bool(*G\State = #FS_Different)
    Case "Hard links"         : ProcedureReturn Bool(*G\Links > 0)
    Case "Not checked"        : ProcedureReturn Bool(*G\State = #FS_ToCheck)
    Case "Problems"           : ProcedureReturn Bool(*G\Problems > 0)
  EndSelect
  ProcedureReturn #True
EndProcedure

Procedure App_ShowGroups()
  Protected n, i, g, Json = CreateJSON(#PB_Any), Rows = SetJSONArray(JSONValue(Json)), *G.FS_Group, Wasted.q, Text.s
  LockMutex(FS_Lock)
  Protected Dim R.App_Row(ArraySize(FS_Groups()))
  For g = 1 To ArraySize(FS_Groups())
    *G = @FS_Groups(g)
    If App_Wanted(*G)
      R(n)\Index = g : Wasted + *G\Wasted
      Select App_SortG\Column
        Case 0 : R(n)\Text = *G\Name
        Case 1 : R(n)\Number = *G\Count
        Case 2 : R(n)\Number = *G\Total
        Case 3 : R(n)\Number = *G\Wasted + *G\Total * 1e-13    ; equal waste: the biggest first
        Case 4 : R(n)\Text = App_GroupText(*G\State)
      EndSelect
      n + 1
    EndIf
  Next
  App_SortRows(R(), n, @App_SortG, Bool(App_SortG\Column = 0 Or App_SortG\Column = 4))
  For i = 0 To n - 1
    If i = #App_MaxRows : Break : EndIf
    *G = @FS_Groups(R(i)\Index)
    App_AddRow(Rows, Str(R(i)\Index), App_Class(*G\State), *G\Name + #TAB$ + App_Num(*G\Count) + #TAB$ + App_Size(*G\Total) + #TAB$ + App_Size(*G\Wasted) + #TAB$ + App_GroupText(*G\State))
  Next
  UnlockMutex(FS_Lock)
  Text = App_Num(n) + " names"
  If App_Type : Text = "Type " + App_Type + ": " + Text : EndIf
  If n > #App_MaxRows : Text + " (first " + App_Num(#App_MaxRows) + " shown)" : EndIf
  ZC_SetText("lblShown", Text + ", " + App_Size(Wasted) + " wasted")
  App_SendTable("tblGroups", Json, "lrrrl", @App_SortG, Str(App_Group))
EndProcedure

;- Graphs and numbers

Procedure.s App_Clean(Name.s)             ; "," and "|" separate the chart's data
  ProcedureReturn Left(ReplaceString(ReplaceString(Name, ",", "_"), "|", "_"), 12)
EndProcedure

Procedure App_ShowCharts()
  Protected n, i, Data1.s, Other.d, *T.FS_Type, Divide.d = 1, Unit.s, Title.s, Down.App_Sort, Value.d
  Down\Down = #True
  LockMutex(FS_Lock)
  Protected Dim R.App_Row(MapSize(FS_Types()))
  ForEach FS_Types()
    R(n)\Index = @FS_Types() : R(n)\Number = FS_Types()\Size : n + 1
  Next
  App_SortRows(R(), n, @Down, #False)
  For i = 0 To n - 1                      ; the donut: 7 types and the rest
    *T = R(i)\Index
    If i < 7 : Data1 + App_Clean(*T\Name) + "|" + Str(*T\Size) + "," : Else : Other + *T\Size : EndIf
  Next
  If Other > 0 : Data1 + "all others|" + StrD(Other, 0) : EndIf
  App_Script("fsChart('pieTypes','Space by file type'," + sZC_Js(Data1) + ")")

  Data1 = ""
  For i = 0 To n - 1
    *T = R(i)\Index
    Select App_Bars
      Case "Space"  : R(i)\Number = *T\Size
      Case "Files"  : R(i)\Number = *T\Files
      Case "Wasted" : R(i)\Number = *T\Wasted
    EndSelect
  Next
  App_SortRows(R(), n, @Down, #False)
  UnlockMutex(FS_Lock)
  If App_Bars = "Files"
    Title = "Top 10 by number of files"
  Else
    Unit = "MB" : Divide = 1048576
    If n And R(0)\Number >= 10737418240 : Unit = "GB" : Divide = 1073741824 : EndIf
    Title = "Top 10 by space (" + Unit + ")"
    If App_Bars = "Wasted" : Title = "Top 10 by wasted space (" + Unit + ")" : EndIf
  EndIf
  For i = 0 To n - 1
    If i = 10 Or R(i)\Number <= 0 : Break : EndIf
    Value = R(i)\Number / Divide : *T = R(i)\Index
    If App_Bars = "Files" Or Value >= 100
      Data1 + App_Clean(*T\Name) + "|" + StrD(Value, 0) + ","
    Else
      Data1 + App_Clean(*T\Name) + "|" + StrD(Value, 1) + ","
    EndIf
  Next
  App_Script("fsChart('barTypes'," + sZC_Js(Title) + "," + sZC_Js(Data1) + ")")
EndProcedure

Procedure App_ShowNumbers()
  Protected T.FS_Totals, Types, g, Open.q, OpenGroups
  LockMutex(FS_Lock)
  CopyStructure(@FS_Sum, @T, FS_Totals)
  Types = MapSize(FS_Types())
  For g = 1 To ArraySize(FS_Groups())
    If FS_Groups(g)\State = #FS_ToCheck : OpenGroups + 1 : Open + FS_Groups(g)\Candidate : EndIf
  Next
  UnlockMutex(FS_Lock)
  ZC_SetText("lblFiles", App_Num(T\Files))   : ZC_SetText("subFiles", "listed in " + App_Num(App_ScanTime) + " ms")
  ZC_SetText("lblSize", App_Size(T\Size))    : ZC_SetText("subSize", "hard links counted each time")
  ZC_SetText("lblTypes", App_Num(Types))     : ZC_SetText("subTypes", "different extensions")
  ZC_SetText("lblNames", App_Num(T\Groups))  : ZC_SetText("subNames", App_Num(T\SameNamed) + " files in different folders")
  ZC_SetText("lblWaste", App_Size(T\Wasted))
  If OpenGroups
    ZC_SetText("subWaste", "still to compare: " + App_Size(Open))
  Else
    ZC_SetText("subWaste", App_Num(T\Copies) + " copies, " + App_Num(T\Links) + " hard links")
  EndIf
EndProcedure

Procedure App_ShowButtons()
  Protected g, Open, Text.s = "Check duplicates"
  If App_Type : Text = "Check " + Left(App_Type, 12) : EndIf
  If FS_Phase = #FS_Idle
    For g = 1 To ArraySize(FS_Groups())
      If FS_Groups(g)\State = #FS_ToCheck And (App_Type = "" Or FS_Groups(g)\Type\Name = App_Type) : Open + 1 : EndIf
    Next
    If Open = 0 And FS_Sum\Files : Text = "All checked" : EndIf
    App_Button("btnCheck", Text, Open)
  ElseIf FS_Phase = #FS_Checking
    App_Button("btnCheck", "Stop", #True)
  Else
    App_Button("btnCheck", Text, #False)
  EndIf
  App_Button("btnScan", "Scan", Bool(FS_Phase = #FS_Idle))
  App_Button("btnExport", "Export CSV", Bool(FS_Phase = #FS_Idle And FS_Sum\Files))
  App_Button("btnAllTypes", "All types", Bool(App_Type <> ""))
  App_Button("btnFolder", "Show in folder", App_File)
  App_Button("btnCopy", "Copy path", App_File)
EndProcedure

Procedure App_ShowAll()
  App_ShowNumbers() : App_ShowCharts() : App_ShowTypes() : App_ShowGroups() : App_ShowFiles() : App_ShowButtons()
EndProcedure

;- Actions

Procedure.s App_BuildQuery(Where.s)
  Protected Query.s = "file: ", Windows.s = RTrim(GetEnvironmentVariable("windir"), "\")
  Select App_Min
    Case "Over 1 KB"   : Query + "size:>1kb "
    Case "Over 100 KB" : Query + "size:>100kb "
    Case "Over 1 MB"   : Query + "size:>1mb "
    Case "Over 10 MB"  : Query + "size:>10mb "
  EndSelect
  ; left out, unless switched on or asked for by name
  If App_Windows = 0 And FindString(Where + "\", Windows + "\", 1, #PB_String_NoCase) = 0
    Query + "!" + #DQUOTE$ + Windows + "\" + #DQUOTE$ + " "
  EndIf
  Where = Trim(Where)
  If Where
    If FileSize(Trim(Where, #DQUOTE$)) = -2                     ; an existing folder
      Query + #DQUOTE$ + RTrim(Trim(Where, #DQUOTE$), "\") + "\" + #DQUOTE$
    Else
      Query + "<" + Where + ">"                                 ; any Everything search
    EndIf
  EndIf
  ProcedureReturn Query
EndProcedure

Procedure App_Scan(Where.s)
  If FS_Phase <> #FS_Idle : ProcedureReturn : EndIf
  App_Group = 0 : App_File = 0 : App_Type = ""
  App_ScanTime = ElapsedMilliseconds()
  If FS_StartScan(App_BuildQuery(Where))
    App_LastPhase = FS_Phase
    ZC_StatusText("stsMain", 0, "Asking Everything for the files...")
    ZC_StatusProgress("stsMain", 0)
    App_ShowButtons()
  EndIf
EndProcedure

Procedure App_Check()
  If FS_Phase = #FS_Checking
    FS_Stop = #True
    ZC_StatusText("stsMain", 0, "Stopping...")
  ElseIf FS_StartCheck(App_Type)
    App_LastPhase = #FS_Checking
    App_CheckTime = ElapsedMilliseconds() : App_NextRefresh = App_CheckTime + 2000
    App_Bars = "Wasted" : ZC_SetValue("segBars", "Wasted")
    App_ShowButtons()
  EndIf
EndProcedure

Procedure.s App_CSV(Text.s)
  ProcedureReturn #DQUOTE$ + ReplaceString(Text, #DQUOTE$, #DQUOTE$ + #DQUOTE$) + #DQUOTE$
EndProcedure

; Two files: every same-named file with its result, and the numbers for each type
Procedure App_ExportTo(File.s)
  Protected g, i, f, Ok, TypesFile.s
  f = CreateFile(#PB_Any, File)
  If f
    WriteStringFormat(f, #PB_UTF8)
    WriteStringN(f, "Name,Folder,Bytes,Changed,Result,Contents,SHA-256,Group,Group result,Group wasted bytes", #PB_UTF8)
    For g = 1 To ArraySize(FS_Groups())
      i = FS_Groups(g)\First
      While i
        WriteStringN(f, App_CSV(FS_Items(i)\R\Name) + "," + App_CSV(FS_Items(i)\R\Path) + "," + Str(FS_Items(i)\R\Size) + "," + FormatDate("%yyyy-%mm-%dd %hh:%ii:%ss", FS_Items(i)\R\DateModified) + "," + App_FileText(FS_Items(i)\State) + "," + App_Letter(FS_Items(i)\Version) + "," + FS_Items(i)\Hash + "," + Str(g) + "," + App_GroupText(FS_Groups(g)\State) + "," + Str(FS_Groups(g)\Wasted), #PB_UTF8)
        i = FS_Items(i)\NextItem
      Wend
    Next
    CloseFile(f)
    TypesFile = GetPathPart(File) + GetFilePart(File, #PB_FileSystem_NoExtension) + "-types.csv"
    f = CreateFile(#PB_Any, TypesFile)
    If f
      WriteStringFormat(f, #PB_UTF8)
      WriteStringN(f, "Type,Files,Bytes,Same-named files,Surplus copies,Wasted bytes", #PB_UTF8)
      ForEach FS_Types()
        WriteStringN(f, App_CSV(FS_Types()\Name) + "," + Str(FS_Types()\Files) + "," + Str(FS_Types()\Size) + "," + Str(FS_Types()\SameNamed) + "," + Str(FS_Types()\Copies) + "," + Str(FS_Types()\Wasted), #PB_UTF8)
      Next
      CloseFile(f) : Ok = #True
    EndIf
  EndIf
  ProcedureReturn Ok
EndProcedure

Procedure App_Export()
  Protected File.s = SaveFileRequester("Export the results", GetUserDirectory(#PB_Directory_Documents) + "FileScope.csv", "CSV file|*.csv", 0)
  If File = "" : ProcedureReturn : EndIf
  If LCase(GetExtensionPart(File)) <> "csv" : File + ".csv" : EndIf
  If FileSize(File) >= 0
    If MessageRequester(#App_Title$, GetFilePart(File) + " exists already. Replace it?", #PB_MessageRequester_YesNo | #PB_MessageRequester_Warning) <> #PB_MessageRequester_Yes
      ProcedureReturn
    EndIf
  EndIf
  If App_ExportTo(File)
    ZC_StatusText("stsMain", 0, "Exported to " + File + " and " + GetFilePart(File, #PB_FileSystem_NoExtension) + "-types.csv")
  Else
    MessageRequester(#App_Title$, "The file could not be written: " + File, #PB_MessageRequester_Error)
  EndIf
EndProcedure

; A click on a column: sort by it, a second click turns the order round
Procedure App_SetSort(*Sort.App_Sort, Column, DownFirst)
  If *Sort\Column = Column : *Sort\Down = Bool(*Sort\Down = 0) : Else : *Sort\Column = Column : *Sort\Down = DownFirst : EndIf
EndProcedure

Procedure App_ShowFolder(Item)
  RunProgram("explorer.exe", "/select," + #DQUOTE$ + App_Path(Item) + #DQUOTE$, "")
EndProcedure

;- Called by FileScope.pb

Global App_Where.s

Procedure App_Event(ID.s, Type.s, Value.s)
  Protected Column = Val(Value)

  If ID = "app" And Type = "ready"
    If App_Ready = 0
      App_Ready = #True
      AddWindowTimer(giWin, #App_TimerID, 300)              ; slower from now on
      App_ShowButtons()
      ZC_StatusText("stsMain", 0, "Choose where to look and press Scan")
    EndIf
    ProcedureReturn
  EndIf

  Select ID
    Case "txtQuery"
      App_Where = Value
      If Type = "enter" : App_Scan(App_Where) : EndIf
    Case "cmbMin"      : App_Min = Value
    Case "tglWindows"  : App_Windows = Val(Value)
    Case "btnScan"     : App_Scan(App_Where)
    Case "btnCheck"    : App_Check()
    Case "btnExport"   : If FS_Phase = #FS_Idle And FS_Sum\Files : App_Export() : EndIf
  EndSelect

  If FS_Phase = #FS_Searching Or FS_Phase = #FS_Grouping    ; the lists are being made
    ProcedureReturn
  EndIf

  Select ID
    Case "segBars"
      App_Bars = Value : App_ShowCharts()

    Case "tblTypes"
      Select Type
        Case "sort"
          App_SetSort(@App_SortT, Column, Bool(Column > 0)) : App_ShowTypes()
        Case "key"                                          ; show this type's names
          App_Type = Value : App_Group = 0 : App_File = 0
          ZC_SetValue("tabMain", "1")
          App_ShowTypes() : App_ShowGroups() : App_ShowFiles() : App_ShowButtons()
          App_Script("fsTop('tblGroups')")
      EndSelect

    Case "tblGroups"
      Select Type
        Case "sort"
          App_SetSort(@App_SortG, Column, Bool(Column > 0 And Column < 4)) : App_ShowGroups()
          App_Script("fsTop('tblGroups')")
        Case "key"
          If Column >= 1 And Column <= ArraySize(FS_Groups())
            App_Group = Column : App_File = 0 : App_ShowFiles() : App_ShowButtons()
          EndIf
      EndSelect

    Case "tblFiles"
      Select Type
        Case "sort"
          App_SetSort(@App_SortF, Column, Bool(Column = 2 Or Column = 3)) : App_ShowFiles()
        Case "key", "open"
          If Column >= 1 And Column <= ArraySize(FS_Items())
            App_File = Column : App_ShowButtons()
            If Type = "open" : App_ShowFolder(App_File) : EndIf
          EndIf
      EndSelect

    Case "txtFind"
      If Value <> App_Find : App_Find = Value : App_ShowGroups() : EndIf
    Case "cmbShow"
      App_Show = Value : App_ShowGroups()
    Case "btnAllTypes"
      App_Type = "" : App_ShowTypes() : App_ShowGroups() : App_ShowButtons()
    Case "btnFolder"
      If App_File : App_ShowFolder(App_File) : EndIf
    Case "btnCopy"
      If App_File
        SetClipboardText(App_Path(App_File))
        ZC_StatusText("stsMain", 0, "Copied: " + App_Path(App_File))
      EndIf
  EndSelect
EndProcedure

Procedure App_Timer()
  Protected Phase = FS_Phase, T.FS_Totals, Text.s, Percent

  If App_Ready = 0                                          ; is the page there yet?
    App_Script(PeekS(?App_Js, ?App_JsEnd - ?App_Js, #PB_UTF8 | #PB_ByteLength))
    ProcedureReturn
  EndIf

  If Phase = #FS_Checking
    LockMutex(FS_Lock) : CopyStructure(@FS_Sum, @T, FS_Totals) : UnlockMutex(FS_Lock)
    If T\ToCheck : Percent = 100 * T\Checked / T\ToCheck : EndIf
    ZC_StatusProgress("stsMain", Percent)
    If FS_Stop = 0
      ZC_StatusText("stsMain", 0, "Comparing, biggest first: " + App_Size(T\Checked) + " of " + App_Size(T\ToCheck) + " done, " + App_Size(T\BytesRead) + " read")
    EndIf
    ZC_SetText("lblWaste", App_Size(T\Wasted))
    If ElapsedMilliseconds() >= App_NextRefresh
      App_ShowNumbers() : App_ShowCharts() : App_ShowTypes() : App_ShowGroups()
      If App_Group : App_ShowFiles() : EndIf
      App_NextRefresh = ElapsedMilliseconds() + 2000
    EndIf
  ElseIf Phase = #FS_Idle And App_LastPhase <> #FS_Idle     ; just finished
    If App_LastPhase = #FS_Checking
      If FS_Stop
        Text = "Stopped. Press Check to go on with the rest"
      Else
        Text = "Finished in " + FormatNumber((ElapsedMilliseconds() - App_CheckTime) / 1000.0, 1) + " s, " + App_Size(FS_Sum\BytesRead) + " read"
        If FS_Sum\Problems : Text + ". " + App_Num(FS_Sum\Problems) + " files could not be compared" : EndIf
        ZC_StatusProgress("stsMain", 100)
      EndIf
    ElseIf FS_Error
      Text = FS_Error
    Else
      App_ScanTime = ElapsedMilliseconds() - App_ScanTime
      App_Bars = "Space" : ZC_SetValue("segBars", "Space")
      Text = "Click a file type to see its same-named files, or press Check duplicates"
      If FS_Sum\Files = 0 : Text = "No files found. Check the search text" : EndIf
    EndIf
    App_LastPhase = #FS_Idle
    App_ShowAll()
    ZC_StatusText("stsMain", 0, Text)
  EndIf
EndProcedure

Procedure App_Start()
  If FS_Init() = 0
    MessageRequester(#App_Title$, "Windows' checksum library (bcrypt.dll) could not be loaded.", #PB_MessageRequester_Error)
    End
  EndIf
  AddWindowTimer(giWin, #App_TimerID, 100)
EndProcedure

Procedure App_End()
  FS_Stop = #True
  RemoveWindowTimer(giWin, #App_TimerID)
  If IsThread(FS_Thread) : WaitThread(FS_Thread, 10000) : EndIf
EndProcedure

DataSection
  App_Js:
  IncludeBinary "FileScope.js"
  App_JsEnd:
EndDataSection
