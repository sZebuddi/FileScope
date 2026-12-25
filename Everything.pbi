; ==============================================================================
;  Everything.pbi - PureBasic interface to the voidtools "Everything" SDK
;
;  Author: ZebnClaude
;  License: MIT, see LICENSE.txt. The DLLs are by voidtools (own notice).
;
;  Full documentation: Everything for PureBasic.pdf. Examples: Examples folder.
;
;  Requires the Everything search client to be running (1.4.1 or later), and
;  the DLL matching your program:
;     x86 = Everything32.dll   x64 = Everything64.dll   ARM64 = EverythingARM64.dll
;
;  QUICK START
;
;     XIncludeFile "Everything.pbi"
;     NewList Found.Everything::Result()
;
;     If Everything::Search("ext:pb;pbi dm:thisweek", Found(), 100) >= 0
;       ForEach Found()
;         Debug Found()\FullPath
;       Next
;     Else
;       Debug Everything::ErrorText()
;     EndIf
;
;  EASY FUNCTIONS (these load the DLL by themselves when first used)
;
;     Search(Query, List(), Max, Flags, Sort, Request, Offset)
;                          fill the list; returns the number listed, -1 on error
;     Count(Query, Flags)  total number of matches, nothing fetched; -1 on error
;     FindFirst(Query, Flags, Sort)   full path of the first match, or ""
;     TotalResults()       all matches of the last search, even beyond Max
;     IsRunning()          is the Everything client running?
;     IsReady()            is it running, with its database loaded?
;     Version()            version of the running client, "1.4.1.1024"
;     LastError() / ErrorText()       why the last easy function failed
;
;     QueryAsync(hWnd, ReplyID, Query, ...) and ReadReply(...)
;                          search without blocking, see Examples\11_LiveSearch.pb
;
;     Open(DLL$) / Close() optional: load from a given path / unload
;
;  RAW SDK
;
;     Every Unicode SDK function is also available under its original name, so
;     the voidtools documentation applies as is. Call Open() once first:
;
;        If Everything::Open()
;          Everything::Everything_SetSearchW("test")
;          Everything::Everything_QueryW(#True)
;          Debug PeekS(Everything::Everything_GetResultFileNameW(0))
;        EndIf
;
;     Raw functions returning text return a pointer that can be 0: check it
;     before using PeekS().
;
;  NOTES
;
;   - The DLL is looked for next to your program, then in this SDK's dll folder
;     (its location when you compiled). Ship the DLL next to your .exe.
;   - The DLL has a single global search state. The easy functions are guarded
;     by a mutex (enable "thread safe executable" if you use threads). A blocking
;     Search()/Count()/FindFirst() cancels a QueryAsync() still being waited for.
; ==============================================================================

CompilerIf #PB_Compiler_OS <> #PB_OS_Windows
  CompilerError "Everything.pbi is for Windows only"
CompilerEndIf

DeclareModule Everything

  ;- Options for the easy functions (combine with |)
  EnumerationBinary
    #MatchCase
    #MatchWholeWord
    #MatchPath        ; match against the whole path, not only the name
    #Regex
  EndEnumeration

  #AllResults = -1

  ;- Errors
  #EVERYTHING_OK                     = 0
  #EVERYTHING_ERROR_MEMORY           = 1
  #EVERYTHING_ERROR_IPC              = 2 ; the Everything client is not running
  #EVERYTHING_ERROR_REGISTERCLASSEX  = 3
  #EVERYTHING_ERROR_CREATEWINDOW     = 4
  #EVERYTHING_ERROR_CREATETHREAD     = 5
  #EVERYTHING_ERROR_INVALIDINDEX     = 6
  #EVERYTHING_ERROR_INVALIDCALL      = 7
  #EVERYTHING_ERROR_INVALIDREQUEST   = 8
  #EVERYTHING_ERROR_INVALIDPARAMETER = 9
  #ERROR_LIBRARY                     = 100 ; (this include) DLL missing or unusable

  ;- Sort orders
  #EVERYTHING_SORT_NAME_ASCENDING                   = 1
  #EVERYTHING_SORT_NAME_DESCENDING                  = 2
  #EVERYTHING_SORT_PATH_ASCENDING                   = 3
  #EVERYTHING_SORT_PATH_DESCENDING                  = 4
  #EVERYTHING_SORT_SIZE_ASCENDING                   = 5
  #EVERYTHING_SORT_SIZE_DESCENDING                  = 6
  #EVERYTHING_SORT_EXTENSION_ASCENDING              = 7
  #EVERYTHING_SORT_EXTENSION_DESCENDING             = 8
  #EVERYTHING_SORT_TYPE_NAME_ASCENDING              = 9
  #EVERYTHING_SORT_TYPE_NAME_DESCENDING             = 10
  #EVERYTHING_SORT_DATE_CREATED_ASCENDING           = 11
  #EVERYTHING_SORT_DATE_CREATED_DESCENDING          = 12
  #EVERYTHING_SORT_DATE_MODIFIED_ASCENDING          = 13
  #EVERYTHING_SORT_DATE_MODIFIED_DESCENDING         = 14
  #EVERYTHING_SORT_ATTRIBUTES_ASCENDING             = 15
  #EVERYTHING_SORT_ATTRIBUTES_DESCENDING            = 16
  #EVERYTHING_SORT_FILE_LIST_FILENAME_ASCENDING     = 17
  #EVERYTHING_SORT_FILE_LIST_FILENAME_DESCENDING    = 18
  #EVERYTHING_SORT_RUN_COUNT_ASCENDING              = 19
  #EVERYTHING_SORT_RUN_COUNT_DESCENDING             = 20
  #EVERYTHING_SORT_DATE_RECENTLY_CHANGED_ASCENDING  = 21
  #EVERYTHING_SORT_DATE_RECENTLY_CHANGED_DESCENDING = 22
  #EVERYTHING_SORT_DATE_ACCESSED_ASCENDING          = 23
  #EVERYTHING_SORT_DATE_ACCESSED_DESCENDING         = 24
  #EVERYTHING_SORT_DATE_RUN_ASCENDING               = 25
  #EVERYTHING_SORT_DATE_RUN_DESCENDING              = 26

  ;- Request flags: which information to fetch for each result
  #EVERYTHING_REQUEST_FILE_NAME                           = $00000001
  #EVERYTHING_REQUEST_PATH                                = $00000002
  #EVERYTHING_REQUEST_FULL_PATH_AND_FILE_NAME             = $00000004
  #EVERYTHING_REQUEST_EXTENSION                           = $00000008
  #EVERYTHING_REQUEST_SIZE                                = $00000010
  #EVERYTHING_REQUEST_DATE_CREATED                        = $00000020
  #EVERYTHING_REQUEST_DATE_MODIFIED                       = $00000040
  #EVERYTHING_REQUEST_DATE_ACCESSED                       = $00000080
  #EVERYTHING_REQUEST_ATTRIBUTES                          = $00000100
  #EVERYTHING_REQUEST_FILE_LIST_FILE_NAME                 = $00000200
  #EVERYTHING_REQUEST_RUN_COUNT                           = $00000400
  #EVERYTHING_REQUEST_DATE_RUN                            = $00000800
  #EVERYTHING_REQUEST_DATE_RECENTLY_CHANGED               = $00001000
  #EVERYTHING_REQUEST_HIGHLIGHTED_FILE_NAME               = $00002000
  #EVERYTHING_REQUEST_HIGHLIGHTED_PATH                    = $00004000
  #EVERYTHING_REQUEST_HIGHLIGHTED_FULL_PATH_AND_FILE_NAME = $00008000

  ; What Search() fetches by default. Name and path are always fetched. Other
  ; fields can be slow on many results if Everything does not index them.
  #DefaultRequest = #EVERYTHING_REQUEST_SIZE | #EVERYTHING_REQUEST_DATE_MODIFIED

  ;- For Everything_IsFileInfoIndexed()
  #EVERYTHING_IPC_FILE_INFO_FILE_SIZE     = 1
  #EVERYTHING_IPC_FILE_INFO_FOLDER_SIZE   = 2
  #EVERYTHING_IPC_FILE_INFO_DATE_CREATED  = 3
  #EVERYTHING_IPC_FILE_INFO_DATE_MODIFIED = 4
  #EVERYTHING_IPC_FILE_INFO_DATE_ACCESSED = 5
  #EVERYTHING_IPC_FILE_INFO_ATTRIBUTES    = 6

  ;- For Everything_GetTargetMachine()
  #EVERYTHING_TARGET_MACHINE_X86 = 1
  #EVERYTHING_TARGET_MACHINE_X64 = 2
  #EVERYTHING_TARGET_MACHINE_ARM = 3

  ;- One search result
  ; Dates are PureBasic dates in local time, for FormatDate(); 0 = not known.
  Structure Result
    Name.s            ; "file.txt"
    Path.s            ; "C:\folder" (no ending backslash)
    FullPath.s        ; "C:\folder\file.txt"
    IsFolder.i        ; #True for folders and drives
    Size.q            ; bytes, -1 = not known / not requested
    DateModified.q
    DateCreated.q     ; needs #EVERYTHING_REQUEST_DATE_CREATED
    DateAccessed.q    ; needs #EVERYTHING_REQUEST_DATE_ACCESSED
    Attributes.l      ; needs #EVERYTHING_REQUEST_ATTRIBUTES, -1 = not known
    RunCount.l        ; needs #EVERYTHING_REQUEST_RUN_COUNT
  EndStructure

  ;- Easy functions
  Declare.i Open(DLL.s = "")
  Declare   Close()
  Declare.i IsRunning()
  Declare.i IsReady()
  Declare.s Version()
  Declare.i LastError()
  Declare.s ErrorText()

  Declare.i Search(Query.s, List Results.Result(), Max.l = #AllResults, Flags = 0, Sort = #EVERYTHING_SORT_NAME_ASCENDING, Request = #DefaultRequest, Offset = 0)
  Declare.i Count(Query.s, Flags = 0)
  Declare.s FindFirst(Query.s, Flags = 0, Sort = #EVERYTHING_SORT_NAME_ASCENDING)
  Declare.i TotalResults()

  ; ReplyID: any number except 0. Call ReadReply() from your window callback; it
  ; returns #True (and fills the list) if the message was the awaited reply, in
  ; which case the callback must return #True.
  Declare.i QueryAsync(hWnd.i, ReplyID.l, Query.s, Max.l = #AllResults, Flags = 0, Sort = #EVERYTHING_SORT_NAME_ASCENDING, Request = #DefaultRequest, Offset = 0)
  Declare.i ReadReply(Message, wParam.i, lParam.i, ReplyID.l, List Results.Result())

  ;- Raw SDK functions
  Prototype   ProtoAction()
  Prototype.l ProtoGet()
  Prototype.i ProtoGetPtr()
  Prototype   ProtoSetBool(Enable.l)
  Prototype   ProtoSetValue(Value.l)
  Prototype   ProtoSetText(Text.p-unicode)
  Prototype   ProtoSetWindow(hWnd.i)
  Prototype.l ProtoQuery(Wait.l)
  Prototype.l ProtoIsReply(Message.l, wParam.i, lParam.i, ReplyID.l)
  Prototype.l ProtoIndex(Index.l)
  Prototype.i ProtoIndexText(Index.l)                       ; -> *Unicode text or 0
  Prototype.l ProtoIndexSize(Index.l, *Size.Quad)
  Prototype.l ProtoIndexDate(Index.l, *Date.FILETIME)       ; UTC
  Prototype.l ProtoIndexFullPath(Index.l, *Buffer, BufferChars.l)
  Prototype.l ProtoType(Type.l)
  Prototype.l ProtoFile(FileName.p-unicode)
  Prototype.l ProtoFileCount(FileName.p-unicode, RunCount.l)

  ; Search state
  Global Everything_SetSearchW.ProtoSetText
  Global Everything_SetMatchPath.ProtoSetBool
  Global Everything_SetMatchCase.ProtoSetBool
  Global Everything_SetMatchWholeWord.ProtoSetBool
  Global Everything_SetRegex.ProtoSetBool
  Global Everything_SetMax.ProtoSetValue
  Global Everything_SetOffset.ProtoSetValue
  Global Everything_SetReplyWindow.ProtoSetWindow
  Global Everything_SetReplyID.ProtoSetValue
  Global Everything_SetSort.ProtoSetValue
  Global Everything_SetRequestFlags.ProtoSetValue
  Global Everything_GetSearchW.ProtoGetPtr
  Global Everything_GetMatchPath.ProtoGet
  Global Everything_GetMatchCase.ProtoGet
  Global Everything_GetMatchWholeWord.ProtoGet
  Global Everything_GetRegex.ProtoGet
  Global Everything_GetMax.ProtoGet
  Global Everything_GetOffset.ProtoGet
  Global Everything_GetReplyWindow.ProtoGetPtr
  Global Everything_GetReplyID.ProtoGet
  Global Everything_GetSort.ProtoGet
  Global Everything_GetRequestFlags.ProtoGet
  Global Everything_GetLastError.ProtoGet
  ; Query
  Global Everything_QueryW.ProtoQuery
  Global Everything_IsQueryReply.ProtoIsReply
  Global Everything_SortResultsByPath.ProtoAction
  Global Everything_Reset.ProtoAction
  Global Everything_CleanUp.ProtoAction
  ; Results
  Global Everything_GetNumFileResults.ProtoGet
  Global Everything_GetNumFolderResults.ProtoGet
  Global Everything_GetNumResults.ProtoGet
  Global Everything_GetTotFileResults.ProtoGet
  Global Everything_GetTotFolderResults.ProtoGet
  Global Everything_GetTotResults.ProtoGet
  Global Everything_GetResultListSort.ProtoGet
  Global Everything_GetResultListRequestFlags.ProtoGet
  Global Everything_IsVolumeResult.ProtoIndex
  Global Everything_IsFolderResult.ProtoIndex
  Global Everything_IsFileResult.ProtoIndex
  Global Everything_GetResultFileNameW.ProtoIndexText
  Global Everything_GetResultPathW.ProtoIndexText
  Global Everything_GetResultFullPathNameW.ProtoIndexFullPath
  Global Everything_GetResultExtensionW.ProtoIndexText
  Global Everything_GetResultSize.ProtoIndexSize
  Global Everything_GetResultDateCreated.ProtoIndexDate
  Global Everything_GetResultDateModified.ProtoIndexDate
  Global Everything_GetResultDateAccessed.ProtoIndexDate
  Global Everything_GetResultDateRun.ProtoIndexDate
  Global Everything_GetResultDateRecentlyChanged.ProtoIndexDate
  Global Everything_GetResultAttributes.ProtoIndex
  Global Everything_GetResultRunCount.ProtoIndex
  Global Everything_GetResultFileListFileNameW.ProtoIndexText
  Global Everything_GetResultHighlightedFileNameW.ProtoIndexText
  Global Everything_GetResultHighlightedPathW.ProtoIndexText
  Global Everything_GetResultHighlightedFullPathAndFileNameW.ProtoIndexText
  ; The Everything client
  Global Everything_GetMajorVersion.ProtoGet
  Global Everything_GetMinorVersion.ProtoGet
  Global Everything_GetRevision.ProtoGet
  Global Everything_GetBuildNumber.ProtoGet
  Global Everything_GetTargetMachine.ProtoGet
  Global Everything_IsDBLoaded.ProtoGet
  Global Everything_IsAdmin.ProtoGet
  Global Everything_IsAppData.ProtoGet
  Global Everything_IsFastSort.ProtoType
  Global Everything_IsFileInfoIndexed.ProtoType
  Global Everything_RebuildDB.ProtoGet
  Global Everything_UpdateAllFolderIndexes.ProtoGet
  Global Everything_SaveDB.ProtoGet
  Global Everything_SaveRunHistory.ProtoGet
  Global Everything_DeleteRunHistory.ProtoGet
  Global Everything_Exit.ProtoGet                           ; closes the client!
  Global Everything_GetRunCountFromFileNameW.ProtoFile
  Global Everything_SetRunCountFromFileNameW.ProtoFileCount
  Global Everything_IncRunCountFromFileNameW.ProtoFile

EndDeclareModule

Module Everything
  EnableExplicit

  CompilerSelect #PB_Compiler_Processor
    CompilerCase #PB_Processor_x86
      #DLLName = "Everything32.dll"
    CompilerCase #PB_Processor_x64
      #DLLName = "Everything64.dll"
    CompilerCase #PB_Processor_Arm64
      #DLLName = "EverythingARM64.dll"
    CompilerDefault
      CompilerError "Everything.pbi: unsupported processor"
  CompilerEndSelect

  CompilerIf #PB_Compiler_Debugger      ; only for test runs: a finished program must not contain this path
    #SDKFolder = #PB_Compiler_FilePath + "..\dll\"
  CompilerEndIf
  #PathChars = 32768

  Global Library.i, LastErr.i, Total.i
  Global Lock.i = CreateMutex()

  Macro Quote
    "
  EndMacro

  Macro Load(Function)
    Function = GetFunction(Library, Quote#Function#Quote)
    If Function = 0 : Missing + 1 : EndIf
  EndMacro

  Procedure.i LoadFunctions()
    Protected Missing
    Load(Everything_SetSearchW)
    Load(Everything_SetMatchPath)
    Load(Everything_SetMatchCase)
    Load(Everything_SetMatchWholeWord)
    Load(Everything_SetRegex)
    Load(Everything_SetMax)
    Load(Everything_SetOffset)
    Load(Everything_SetReplyWindow)
    Load(Everything_SetReplyID)
    Load(Everything_SetSort)
    Load(Everything_SetRequestFlags)
    Load(Everything_GetSearchW)
    Load(Everything_GetMatchPath)
    Load(Everything_GetMatchCase)
    Load(Everything_GetMatchWholeWord)
    Load(Everything_GetRegex)
    Load(Everything_GetMax)
    Load(Everything_GetOffset)
    Load(Everything_GetReplyWindow)
    Load(Everything_GetReplyID)
    Load(Everything_GetSort)
    Load(Everything_GetRequestFlags)
    Load(Everything_GetLastError)
    Load(Everything_QueryW)
    Load(Everything_IsQueryReply)
    Load(Everything_SortResultsByPath)
    Load(Everything_Reset)
    Load(Everything_CleanUp)
    Load(Everything_GetNumFileResults)
    Load(Everything_GetNumFolderResults)
    Load(Everything_GetNumResults)
    Load(Everything_GetTotFileResults)
    Load(Everything_GetTotFolderResults)
    Load(Everything_GetTotResults)
    Load(Everything_GetResultListSort)
    Load(Everything_GetResultListRequestFlags)
    Load(Everything_IsVolumeResult)
    Load(Everything_IsFolderResult)
    Load(Everything_IsFileResult)
    Load(Everything_GetResultFileNameW)
    Load(Everything_GetResultPathW)
    Load(Everything_GetResultFullPathNameW)
    Load(Everything_GetResultExtensionW)
    Load(Everything_GetResultSize)
    Load(Everything_GetResultDateCreated)
    Load(Everything_GetResultDateModified)
    Load(Everything_GetResultDateAccessed)
    Load(Everything_GetResultDateRun)
    Load(Everything_GetResultDateRecentlyChanged)
    Load(Everything_GetResultAttributes)
    Load(Everything_GetResultRunCount)
    Load(Everything_GetResultFileListFileNameW)
    Load(Everything_GetResultHighlightedFileNameW)
    Load(Everything_GetResultHighlightedPathW)
    Load(Everything_GetResultHighlightedFullPathAndFileNameW)
    Load(Everything_GetMajorVersion)
    Load(Everything_GetMinorVersion)
    Load(Everything_GetRevision)
    Load(Everything_GetBuildNumber)
    Load(Everything_GetTargetMachine)
    Load(Everything_IsDBLoaded)
    Load(Everything_IsAdmin)
    Load(Everything_IsAppData)
    Load(Everything_IsFastSort)
    Load(Everything_IsFileInfoIndexed)
    Load(Everything_RebuildDB)
    Load(Everything_UpdateAllFolderIndexes)
    Load(Everything_SaveDB)
    Load(Everything_SaveRunHistory)
    Load(Everything_DeleteRunHistory)
    Load(Everything_Exit)
    Load(Everything_GetRunCountFromFileNameW)
    Load(Everything_SetRunCountFromFileNameW)
    Load(Everything_IncRunCountFromFileNameW)
    ProcedureReturn Bool(Missing = 0)
  EndProcedure

  ; Loads the DLL if needed. Returns #True when the functions can be called.
  Procedure.i Open(DLL.s = "")
    Protected Success

    LockMutex(Lock)
    If Library = 0
      If DLL = ""
        ; Full paths only, so that no DLL is picked up from the current directory
        DLL = GetPathPart(ProgramFilename()) + #DLLName
        CompilerIf #PB_Compiler_Debugger
          If FileSize(DLL) < 0
            DLL = #SDKFolder + #DLLName
          EndIf
        CompilerEndIf
      EndIf
      If FileSize(DLL) >= 0
        Library = OpenLibrary(#PB_Any, DLL)
        If Library And LoadFunctions() = #False
          CloseLibrary(Library)
          Library = 0
        EndIf
      EndIf
    EndIf
    Success = Bool(Library <> 0)
    If Success
      LastErr = #EVERYTHING_OK
    Else
      LastErr = #ERROR_LIBRARY
    EndIf
    UnlockMutex(Lock)
    ProcedureReturn Success
  EndProcedure

  Procedure Close()
    LockMutex(Lock)
    If Library
      Everything_CleanUp()
      CloseLibrary(Library)
      Library = 0
    EndIf
    UnlockMutex(Lock)
  EndProcedure

  Procedure.i LastError()
    ProcedureReturn LastErr
  EndProcedure

  Procedure.s ErrorText()
    Select LastErr
      Case #EVERYTHING_OK                     : ProcedureReturn "No error"
      Case #EVERYTHING_ERROR_MEMORY           : ProcedureReturn "Out of memory"
      Case #EVERYTHING_ERROR_IPC              : ProcedureReturn "The Everything search client is not running"
      Case #EVERYTHING_ERROR_REGISTERCLASSEX  : ProcedureReturn "Unable to register the window class"
      Case #EVERYTHING_ERROR_CREATEWINDOW     : ProcedureReturn "Unable to create the listening window"
      Case #EVERYTHING_ERROR_CREATETHREAD     : ProcedureReturn "Unable to create the listening thread"
      Case #EVERYTHING_ERROR_INVALIDINDEX     : ProcedureReturn "Invalid result index"
      Case #EVERYTHING_ERROR_INVALIDCALL      : ProcedureReturn "Invalid call"
      Case #EVERYTHING_ERROR_INVALIDREQUEST   : ProcedureReturn "This information was not requested"
      Case #EVERYTHING_ERROR_INVALIDPARAMETER : ProcedureReturn "Invalid parameter"
      Case #ERROR_LIBRARY                     : ProcedureReturn #DLLName + " could not be loaded"
    EndSelect
    ProcedureReturn "Unknown error " + Str(LastErr)
  EndProcedure

  Procedure.i IsRunning()
    Protected Running
    If Open()
      LockMutex(Lock)
      Running = Bool(Everything_GetMajorVersion() <> 0)
      LastErr = Everything_GetLastError()
      UnlockMutex(Lock)
    EndIf
    ProcedureReturn Running
  EndProcedure

  Procedure.i IsReady()
    Protected Ready
    If Open()
      LockMutex(Lock)
      Ready = Bool(Everything_IsDBLoaded() <> 0)
      LastErr = Everything_GetLastError()
      UnlockMutex(Lock)
    EndIf
    ProcedureReturn Ready
  EndProcedure

  Procedure.s Version()
    Protected Version.s
    If IsRunning()
      Version = Str(Everything_GetMajorVersion()) + "." + Str(Everything_GetMinorVersion()) + "." +
                Str(Everything_GetRevision()) + "." + Str(Everything_GetBuildNumber())
    EndIf
    ProcedureReturn Version
  EndProcedure

  ; UTC FILETIME -> local PureBasic date, 0 if Everything does not know the date
  Procedure.q LocalDate(*Time.FILETIME)
    Protected UTC.SYSTEMTIME, Local.SYSTEMTIME, Time.FILETIME, Ticks.q
    CopyMemory(*Time, @Ticks, 8)
    If Ticks > 0 And FileTimeToSystemTime_(*Time, @UTC)
      If SystemTimeToTzSpecificLocalTime_(0, @UTC, @Local) And SystemTimeToFileTime_(@Local, @Time)
        CopyMemory(@Time, @Ticks, 8)
        ProcedureReturn (Ticks - 116444736000000000) / 10000000
      EndIf
    EndIf
    ProcedureReturn 0
  EndProcedure

  Procedure Prepare(Query.s, Max.l, Flags, Sort, Request, Offset)
    Everything_Reset()
    Everything_SetSearchW(Query)
    Everything_SetMatchCase(Bool(Flags & #MatchCase))
    Everything_SetMatchWholeWord(Bool(Flags & #MatchWholeWord))
    Everything_SetMatchPath(Bool(Flags & #MatchPath))
    Everything_SetRegex(Bool(Flags & #Regex))
    Everything_SetMax(Max)
    Everything_SetOffset(Offset)
    Everything_SetSort(Sort)
    Everything_SetRequestFlags(Request | #EVERYTHING_REQUEST_FILE_NAME | #EVERYTHING_REQUEST_PATH)
  EndProcedure

  ; Copies the results held by the DLL into the list
  Procedure ReadResults(List Results.Result())
    Protected Index, Last = Everything_GetNumResults() - 1
    Protected Available = Everything_GetResultListRequestFlags()
    Protected *Text, *Buffer, Date.FILETIME

    ClearList(Results())
    Total = Everything_GetTotResults()
    *Buffer = AllocateMemory(#PathChars * 2)
    If *Buffer = 0
      LastErr = #EVERYTHING_ERROR_MEMORY
      ProcedureReturn
    EndIf

    For Index = 0 To Last
      If AddElement(Results()) = 0
        LastErr = #EVERYTHING_ERROR_MEMORY
        Break
      EndIf
      With Results()
        *Text = Everything_GetResultFileNameW(Index)
        If *Text : \Name = PeekS(*Text, -1, #PB_Unicode) : EndIf
        *Text = Everything_GetResultPathW(Index)
        If *Text : \Path = PeekS(*Text, -1, #PB_Unicode) : EndIf
        If Everything_GetResultFullPathNameW(Index, *Buffer, #PathChars)
          \FullPath = PeekS(*Buffer, -1, #PB_Unicode)
        EndIf
        \IsFolder = Bool(Everything_IsFileResult(Index) = 0)

        \Size = -1
        If Available & #EVERYTHING_REQUEST_SIZE
          If Everything_GetResultSize(Index, @\Size) = 0 : \Size = -1 : EndIf
        EndIf
        If Available & #EVERYTHING_REQUEST_DATE_MODIFIED And Everything_GetResultDateModified(Index, @Date)
          \DateModified = LocalDate(@Date)
        EndIf
        If Available & #EVERYTHING_REQUEST_DATE_CREATED And Everything_GetResultDateCreated(Index, @Date)
          \DateCreated = LocalDate(@Date)
        EndIf
        If Available & #EVERYTHING_REQUEST_DATE_ACCESSED And Everything_GetResultDateAccessed(Index, @Date)
          \DateAccessed = LocalDate(@Date)
        EndIf
        \Attributes = -1
        If Available & #EVERYTHING_REQUEST_ATTRIBUTES
          \Attributes = Everything_GetResultAttributes(Index)
        EndIf
        If Available & #EVERYTHING_REQUEST_RUN_COUNT
          \RunCount = Everything_GetResultRunCount(Index)
        EndIf
      EndWith
    Next

    FreeMemory(*Buffer)
    ResetList(Results())
  EndProcedure

  Procedure.i Search(Query.s, List Results.Result(), Max.l = #AllResults, Flags = 0, Sort = #EVERYTHING_SORT_NAME_ASCENDING, Request = #DefaultRequest, Offset = 0)
    Protected Found = -1

    ClearList(Results())
    If Open()
      LockMutex(Lock)
      Total = 0
      Prepare(Query, Max, Flags, Sort, Request, Offset)
      If Everything_QueryW(#True)
        ReadResults(Results())
        If LastErr = #EVERYTHING_OK
          Found = ListSize(Results())
        EndIf
      Else
        LastErr = Everything_GetLastError()
      EndIf
      Everything_Reset() ; frees the DLL's copy of the results
      UnlockMutex(Lock)
    EndIf
    ProcedureReturn Found
  EndProcedure

  Procedure.i Count(Query.s, Flags = 0)
    Protected Found = -1
    NewList None.Result()
    If Search(Query, None(), 0, Flags) >= 0
      Found = Total
    EndIf
    ProcedureReturn Found
  EndProcedure

  Procedure.s FindFirst(Query.s, Flags = 0, Sort = #EVERYTHING_SORT_NAME_ASCENDING)
    NewList Found.Result()
    If Search(Query, Found(), 1, Flags, Sort, 0) > 0
      FirstElement(Found())
      ProcedureReturn Found()\FullPath
    EndIf
    ProcedureReturn ""
  EndProcedure

  Procedure.i TotalResults()
    ProcedureReturn Total
  EndProcedure

  ; Everything normally runs at a lower integrity level than an administrator
  ; program: without this its reply would be blocked.
  Prototype.l ProtoFilter(hWnd.i, Message.l, Action.l, *Info)

  Procedure AllowReply(hWnd.i)
    Protected User32 = OpenLibrary(#PB_Any, "user32.dll"), Filter.ProtoFilter
    If User32
      Filter = GetFunction(User32, "ChangeWindowMessageFilterEx")
      If Filter
        Filter(hWnd, #WM_COPYDATA, 1, 0) ; 1 = MSGFLT_ALLOW
      EndIf
      CloseLibrary(User32)
    EndIf
  EndProcedure

  Procedure.i QueryAsync(hWnd.i, ReplyID.l, Query.s, Max.l = #AllResults, Flags = 0, Sort = #EVERYTHING_SORT_NAME_ASCENDING, Request = #DefaultRequest, Offset = 0)
    Protected Success
    If Open()
      LockMutex(Lock)
      AllowReply(hWnd)
      Prepare(Query, Max, Flags, Sort, Request, Offset)
      Everything_SetReplyWindow(hWnd)
      Everything_SetReplyID(ReplyID)
      Success = Bool(Everything_QueryW(#False) <> 0)
      If Success = 0
        LastErr = Everything_GetLastError()
      EndIf
      UnlockMutex(Lock)
    EndIf
    ProcedureReturn Success
  EndProcedure

  Procedure.i ReadReply(Message, wParam.i, lParam.i, ReplyID.l, List Results.Result())
    Protected IsReply
    If Message = #WM_COPYDATA And Library
      LockMutex(Lock)
      If Everything_IsQueryReply(Message, wParam, lParam, ReplyID)
        IsReply = #True
        LastErr = Everything_GetLastError()
        If LastErr = #EVERYTHING_OK
          ; No Everything_Reset() here: another reply may still be on its way
          ReadResults(Results())
        EndIf
      EndIf
      UnlockMutex(Lock)
    EndIf
    ProcedureReturn IsReply
  EndProcedure
EndModule
