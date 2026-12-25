; --------------------------------------------------------------------------------------------
;  FileScope.pb - made with ZC Studio Designer v2.5 Beta (Zeb & Claude) on 25/12/2026 12:45
;  This generated code is yours: use it, change it and share it as you like.
;  Window: FileScope.xml   Page: FileScope.html   (both IncludeBinary'd - keep the three files together)
;  Your code goes in the main loop at the end: one Case for each control that has events.
;  Generating again asks before it writes over this file, so your code is safe.
;
;  Your controls - what PureBasic can do with each:
;    cardFiles (Card / Frame)	ZC_SetValue("cardFiles", "...")
;    cardSize (Card / Frame)	ZC_SetValue("cardSize", "...")
;    cardTypes (Card / Frame)	ZC_SetValue("cardTypes", "...")
;    cardNames (Card / Frame)	ZC_SetValue("cardNames", "...")
;    cardWaste (Card / Frame)	ZC_SetValue("cardWaste", "...")
;    tabMain (Tabs (pages))	ZC_SetValue("tabMain", "1")	; shows the second page
;    lblTitle (Label)	ZC_SetValue("lblTitle", "...")
;    lblNote (Label)	ZC_SetValue("lblNote", "...")
;    txtQuery (Text input)	ZC_SetValue("txtQuery", "")				; empty it
;    cmbMin (Dropdown)	ZC_SetValue("cmbMin", "Two")
;    tglWindows (Toggle switch)	ZC_SetChecked("tglWindows", #False)
;    btnScan (Button)	ZC_SetText("btnScan", "Clicked!")
;    btnCheck (Button)	ZC_SetText("btnCheck", "Clicked!")
;    btnExport (Button)	ZC_SetText("btnExport", "Clicked!")
;    lblFiles (Label)	ZC_SetValue("lblFiles", "...")
;    subFiles (Label)	ZC_SetValue("subFiles", "...")
;    lblSize (Label)	ZC_SetValue("lblSize", "...")
;    subSize (Label)	ZC_SetValue("subSize", "...")
;    lblTypes (Label)	ZC_SetValue("lblTypes", "...")
;    subTypes (Label)	ZC_SetValue("subTypes", "...")
;    lblNames (Label)	ZC_SetValue("lblNames", "...")
;    subNames (Label)	ZC_SetValue("subNames", "...")
;    lblWaste (Label)	ZC_SetValue("lblWaste", "...")
;    subWaste (Label)	ZC_SetValue("subWaste", "...")
;    pieTypes (Pie / donut)	ZC_PieSet("pieTypes", "Rust", 30)
;    barTypes (Bar chart)	ZC_BarSet("barTypes", "Mon", Random(30))
;    segBars (Button group)	ZC_SetValue("segBars", "Space")
;    tblTypes (Table)	ZC_TableAdd("tblTypes", "Apples" + #TAB$ + "12")
;    txtFind (Text input)	ZC_SetValue("txtFind", "")				; empty it
;    cmbShow (Dropdown)	ZC_SetValue("cmbShow", "Two")
;    lblShown (Label)	ZC_SetValue("lblShown", "...")
;    btnAllTypes (Button)	ZC_SetText("btnAllTypes", "Clicked!")
;    btnFolder (Button)	ZC_SetText("btnFolder", "Clicked!")
;    btnCopy (Button)	ZC_SetText("btnCopy", "Clicked!")
;    tblGroups (Table)	ZC_TableAdd("tblGroups", "Apples" + #TAB$ + "12")
;    tblFiles (Table)	ZC_TableAdd("tblFiles", "Apples" + #TAB$ + "12")
;    stsMain (Status bar)	ZC_StatusText("stsMain", 0, "Saved")
; --------------------------------------------------------------------------------------------

EnableExplicit

; FileScope: file types, same names and real duplicates. Author: ZebnClaude
; Compiler Options: "Create threadsafe executable" on, 64-bit. Ship Everything64.dll next to the .exe.
XIncludeFile "Everything.pbi"			; the interface to Everything
XIncludeFile "FileScope_Engine.pbi"		; finds the files and compares them

CompilerIf #PB_Compiler_Version < 610		; the WebViewGadget came with PureBasic 6.10
	CompilerError "This program needs PureBasic 6.10 or later - it uses the WebViewGadget."
CompilerEndIf

#App_Title$		= "FileScope"
#App_Version$	= "1.0"

Global giXml.i, giDialog.i, giWin.i, giContainer.i, giWeb.i

Enumeration #PB_Event_FirstCustomValue
	#ZC_Event_Page				; the page sent events - they wait in gll_PageEvents()
EndEnumeration

Structure ZC_PageEvent			; one event from the page: which control, what happened, its value
	sId.s
	sType.s
	sValue.s
EndStructure

Global NewList gll_PageEvents.ZC_PageEvent()

;-- Helpers

; a PB string as a JSON / JavaScript string - quotes and escapes done by the JSON library
Procedure.s sZC_Js(sText.s)
	Protected iJson.i, sResult.s = #DQUOTE$ + #DQUOTE$

	iJson = CreateJSON(#PB_Any)

	If iJson
		SetJSONString(JSONValue(iJson), sText)
		sResult = ComposeJSON(iJson)
		FreeJSON(iJson)
	EndIf

	ProcedureReturn sResult
EndProcedure

; argument number iIndex of the page's call (they come as a JSON array), as a string
Procedure.s sZC_Param(sJsonParams.s, iIndex.i)
	Protected iJson.i, iArray.i, sResult.s

	iJson = ParseJSON(#PB_Any, sJsonParams)

	If iJson
		iArray = JSONValue(iJson)

		If JSONType(iArray) = #PB_JSON_Array And iIndex < JSONArraySize(iArray) And JSONType(GetJSONElement(iArray, iIndex)) = #PB_JSON_String
			sResult = GetJSONString(GetJSONElement(iArray, iIndex))
		EndIf

		FreeJSON(iJson)
	EndIf

	ProcedureReturn sResult
EndProcedure

;-- PureBasic -> the page

; the text of a label, button or card title / the value of an input, dropdown, slider, progress bar ...
Procedure ZC_SetText(sId.s, sText.s)
	WebViewExecuteScript(giWeb, "zcSet(" + sZC_Js(sId) + ", " + sZC_Js(sText) + ")")
EndProcedure

Procedure ZC_SetValue(sId.s, sValue.s)
	WebViewExecuteScript(giWeb, "zcSet(" + sZC_Js(sId) + ", " + sZC_Js(sValue) + ")")
EndProcedure

; an action on a control: "add" / "clear" (list box, chart ...)
Procedure ZC_Do(sId.s, sAction.s, sValue.s)
	WebViewExecuteScript(giWeb, "zcDo(" + sZC_Js(sId) + ", " + sZC_Js(sAction) + ", " + sZC_Js(sValue) + ")")
EndProcedure

; a row at the end of a table - the cells separated by Tab, e.g. "Apples" + #TAB$ + "12"
Procedure ZC_TableAdd(sId.s, sCells.s)
	Protected iJson.i, iArray.i, iCell.i, iCount.i = CountString(sCells, #TAB$) + 1

	iJson = CreateJSON(#PB_Any)

	If iJson
		iArray = SetJSONArray(JSONValue(iJson))

		For iCell = 1 To iCount
			SetJSONString(AddJSONElement(iArray), StringField(sCells, iCell, #TAB$))
		Next

		WebViewExecuteScript(giWeb, "zcTableAdd(" + sZC_Js(sId) + ", " + ComposeJSON(iJson) + ")")
		FreeJSON(iJson)
	EndIf

EndProcedure

Procedure ZC_TableClear(sId.s)
	WebViewExecuteScript(giWeb, "zcTableClear(" + sZC_Js(sId) + ")")
EndProcedure

; one cell of a table changed - iRow and iColumn count from 0
Procedure ZC_TableSetCell(sId.s, iRow.i, iColumn.i, sText.s)
	WebViewExecuteScript(giWeb, "zcTableSet(" + sZC_Js(sId) + ", " + Str(iRow) + ", " + Str(iColumn) + ", " + sZC_Js(sText) + ")")
EndProcedure

; a row scrolled into view (0 = the first)
Procedure ZC_TableShowRow(sId.s, iRow.i)
	WebViewExecuteScript(giWeb, "zcTableShow(" + sZC_Js(sId) + ", " + Str(iRow) + ")")
EndProcedure

; tick / untick a checkbox or toggle switch
Procedure ZC_SetChecked(sId.s, bOn.b)
	WebViewExecuteScript(giWeb, "zcSet(" + sZC_Js(sId) + ", " + Str(Bool(bOn)) + ")")
EndProcedure

; a bar chart: set (or add) one bar / empty it
Procedure ZC_BarSet(sId.s, sName.s, dValue.d)
	ZC_Do(sId, "set", sName + "|" + StrD(dValue))
EndProcedure

Procedure ZC_BarClear(sId.s)
	ZC_Do(sId, "clear", "")
EndProcedure

; a pie / donut: set (or add) one slice / empty it
Procedure ZC_PieSet(sId.s, sName.s, dValue.d)
	ZC_Do(sId, "set", sName + "|" + StrD(dValue))
EndProcedure

Procedure ZC_PieClear(sId.s)
	ZC_Do(sId, "clear", "")
EndProcedure

; a status bar: a section's text (0 = the first section), the progress bar (0 - 100)
Procedure ZC_StatusText(sId.s, iField.i, sText.s)
	ZC_Do(sId, "field", Str(iField) + "|" + sText)
EndProcedure

Procedure ZC_StatusProgress(sId.s, iPercent.i)
	ZC_Do(sId, "progress", Str(iPercent))
EndProcedure

;-- The page -> PureBasic: every event comes here as zcEvent(id, type, value) - queued for the main loop,
;   where it is handled (a requester or a new window is safe there, not inside the WebView's callback)

Procedure.i iZC_Event(sJsonParams.s)
	LastElement(gll_PageEvents())
	AddElement(gll_PageEvents())
	gll_PageEvents()\sId	= sZC_Param(sJsonParams, 0)
	gll_PageEvents()\sType	= sZC_Param(sJsonParams, 1)
	gll_PageEvents()\sValue	= sZC_Param(sJsonParams, 2)
	PostEvent(#ZC_Event_Page)
	ProcedureReturn 0
EndProcedure

; [ZC-NoDM] a dark title bar from Windows itself - no dark-theme include is needed (DarkMode / ObjectTheme on a
; WebView-only window give grey flashes and resize lag; the page draws its own theme)
Procedure ZC_DarkTitle()

	CompilerIf #PB_Compiler_OS = #PB_OS_Windows
		Protected iLib.i = OpenLibrary(#PB_Any, "dwmapi.dll"), *pSet, lDark.l = 1

		If iLib
			*pSet = GetFunction(iLib, "DwmSetWindowAttribute")
			If *pSet : CallFunctionFast(*pSet, WindowID(giWin), 20, @lDark, 4) : EndIf	; 20 = DWMWA_USE_IMMERSIVE_DARK_MODE
			CloseLibrary(iLib)
		EndIf

	CompilerEndIf

EndProcedure

; [ZC-Fit] live resize: the page fills the window (inside the Dialog's margin) - the size comes from the window itself,
; not from the container, because this runs before the Dialog has resized the container (the page was left too big)
Procedure ZC_OnSize()
	Protected iW.i = WindowWidth(giWin) - 2 * GadgetX(giContainer), iH.i = WindowHeight(giWin) - 2 * GadgetY(giContainer)

	If iW < 1 Or iH < 1
		ProcedureReturn
	EndIf

	ResizeGadget(giContainer, #PB_Ignore, #PB_Ignore, iW, iH)

	If giWeb And IsGadget(giWeb)
		ResizeGadget(giWeb, 0, 0, iW, iH)
	EndIf

EndProcedure

XIncludeFile "FileScope_App.pbi"		; what the window shows and does

;-- Main

Define iEvent.i, sId.s, sType.s, sValue.s

giXml = CatchXML(#PB_Any, ?App_Xml, ?App_XmlEnd - ?App_Xml)

If giXml = 0 Or XMLStatus(giXml) <> #PB_XML_Success
	MessageRequester(#App_Title$, "The window layout (FileScope.xml) could not be read.", #PB_MessageRequester_Error)
	End
EndIf

giDialog = CreateDialog(#PB_Any)

If giDialog = 0 Or OpenXMLDialog(giDialog, giXml, "main") = 0

	If giDialog
		MessageRequester(#App_Title$, "The window could not be opened: " + DialogError(giDialog), #PB_MessageRequester_Error)
		FreeDialog(giDialog)
	EndIf

	FreeXML(giXml)
	End

EndIf

giWin		= DialogWindow(giDialog)
giContainer	= DialogGadget(giDialog, "web")
SetWindowTitle(giWin, #App_Title$ + "  v" + #App_Version$)
SetWindowColor(giWin, RGB(20, 22, 27))								; [ZC-NoDM] the page's colour behind it while it resizes
SetGadgetColor(giContainer, #PB_Gadget_BackColor, RGB(20, 22, 27))	; [ZC-NoDM]
ZC_DarkTitle()												; [ZC-NoDM]

; the page area exactly as designed - the Dialog's margins go on the window, not off the page
If GadgetWidth(giContainer) < 1200 Or GadgetHeight(giContainer) < 790
	ResizeWindow(giWin, #PB_Ignore, #PB_Ignore, WindowWidth(giWin) + 1200 - GadgetWidth(giContainer), WindowHeight(giWin) + 790 - GadgetHeight(giContainer))
	WindowBounds(giWin, WindowWidth(giWin), WindowHeight(giWin), #PB_Ignore, #PB_Ignore)
	ResizeGadget(giContainer, #PB_Ignore, #PB_Ignore, 1200, 790)
EndIf

OpenGadgetList(giContainer)
giWeb = WebViewGadget(#PB_Any, 0, 0, GadgetWidth(giContainer), GadgetHeight(giContainer))
CloseGadgetList()

If giWeb = 0
	MessageRequester(#App_Title$, "The WebView could not start (on Windows it needs the Microsoft Edge WebView2 runtime).", #PB_MessageRequester_Error)
	FreeDialog(giDialog)
	FreeXML(giXml)
	End
EndIf

BindWebViewCallback(giWeb, "zcEvent", @iZC_Event())
BindEvent(#PB_Event_SizeWindow, @ZC_OnSize(), giWin)			; [ZC-NoDM] live resize
SetGadgetItemText(giWeb, #PB_WebView_HtmlCode, PeekS(?App_Html, ?App_HtmlEnd - ?App_Html, #PB_UTF8 | #PB_ByteLength))
HideWindow(giWin, #False)											; [ZC-DarkStart] opened invisible: shown now the title bar and colours are set
App_Start()

Repeat

	iEvent = WaitWindowEvent()

	Select iEvent

		Case #ZC_Event_Page								; the page's events, oldest first

			While FirstElement(gll_PageEvents())
				sId		= gll_PageEvents()\sId
				sType	= gll_PageEvents()\sType
				sValue	= gll_PageEvents()\sValue
				DeleteElement(gll_PageEvents())

				App_Event(sId, sType, sValue)		; FileScope_App.pbi

			Wend

		Case #PB_Event_Timer
			App_Timer()

		Case #PB_Event_SizeWindow							; once more after the Dialog has done its part
			ZC_OnSize()

	EndSelect

Until iEvent = #PB_Event_CloseWindow

; cleanup
App_End()
UnbindEvent(#PB_Event_SizeWindow, @ZC_OnSize(), giWin)			; [ZC-NoDM]
UnbindWebViewCallback(giWeb, "zcEvent")
FreeList(gll_PageEvents())
FreeDialog(giDialog)
FreeXML(giXml)
End

DataSection
	App_Xml:
	IncludeBinary "FileScope.xml"
	App_XmlEnd:

	App_Html:
	IncludeBinary "FileScope.html"
	App_HtmlEnd:
EndDataSection
