; ==============================================================================
;  FileScope_Engine.pbi - file types, same-named files and real duplicates
;
;  Author: ZebnClaude
;  Needs: Everything.pbi, thread-safe executable, 64-bit
;
;  HOW A DUPLICATE IS FOUND
;    1. Everything lists the files (no disk access).
;    2. Files with the same name in different folders become a group.
;    3. In a group, only files of the same size can be equal.
;    4. Hard links - several names for ONE file on the disk - waste nothing.
;       They are recognised by their file number and never read twice.
;    5. Big files: the first and last 64 KB first. Most differences show there.
;    6. What is still equal gets a SHA-256 checksum of the whole file.
;  Nothing is ever changed or deleted: files are opened for reading only.
; ==============================================================================

EnableExplicit

CompilerIf #PB_Compiler_Thread = 0
  CompilerError "Switch on 'Create threadsafe executable' in the Compiler Options"
CompilerEndIf
CompilerIf #PB_Compiler_Processor = #PB_Processor_x86
  CompilerError "Compile as 64-bit: Windows shows 32-bit programs other files in System32"
CompilerEndIf

#FS_Threads = 4               ; files checked at the same time
#FS_Block   = 1048576         ; bytes read at a time
#FS_Peek    = 65536           ; bytes of the start and end for the quick check

Enumeration                   ; what is known about a group (and its files)
  #FS_ToCheck                 ; same size somewhere, not compared yet
  #FS_Identical               ; group: all equal          file: has an equal copy
  #FS_Mixed                   ; group: some are equal
  #FS_Different               ; group: none are equal     file: no equal copy
  #FS_SameFile                ; hard links: one file with several names
  #FS_Problem                 ; could not be read, or changed since the scan
  #FS_Online                  ; OneDrive and the like: not on this disk, not read
  #FS_Unsure                  ; no equal found, but a file of this size was not readable
EndEnumeration

Enumeration                   ; what the engine is doing
  #FS_Idle
  #FS_Searching
  #FS_Grouping
  #FS_Checking
EndEnumeration

Structure FS_Type
  Name.s
  Files.q
  Size.q
  SameNamed.q                 ; files that share their name with another file
  Copies.q                    ; surplus copies: 3 equal files = 2 copies
  Wasted.q                    ; bytes in those copies
EndStructure

Structure FS_Item
  *R.Everything::Result
  NextItem.l                  ; next file of the same group, 0 = last
  Version.l                   ; equal files in a group have the same number
  State.l
  Hash.s                      ; SHA-256, if the whole file was read
EndStructure

Structure FS_Group
  Name.s
  *Type.FS_Type
  First.l                     ; index in FS_Items()
  Count.l
  State.l
  Versions.l                  ; how many different contents
  Copies.l
  Links.l
  Problems.l
  Total.q
  Wasted.q
  Candidate.q                 ; bytes in files that need comparing
EndStructure

Structure FS_Totals
  Files.q : Size.q : Groups.q : SameNamed.q
  Copies.q : Wasted.q : Links.q : Problems.q
  ToCheck.q : Checked.q       ; bytes, for the progress
  BytesRead.q
EndStructure

Structure FS_Work             ; one file while its group is being checked
  Item.l
  Size.q
  Volume.l
  FileID.q
  LinkOf.l                    ; item this is another name of
  Key.s                       ; equal key = equal contents
  Full.i                      ; Key covers the whole file
EndStructure

Structure FS_Order
  Key.q
  Index.i
EndStructure

Prototype.l FS_pOpenAlg(*hAlg, Name.p-unicode, Provider.i, Flags.l)
Prototype.l FS_pCreate(hAlg.i, *hHash, *Object, ObjectSize.l, *Secret, SecretSize.l, Flags.l)
Prototype.l FS_pData(hHash.i, *Data, Size.l, Flags.l)
Prototype.l FS_pFinish(hHash.i, *Out, Size.l, Flags.l)
Prototype.l FS_pDestroy(hHash.i)

Global NewList FS_Found.Everything::Result()
Global Dim FS_Items.FS_Item(0)          ; from 1
Global Dim FS_Groups.FS_Group(0)        ; from 1
Global Dim FS_Queue.FS_Order(0)
Global NewMap FS_Types.FS_Type()
Global FS_Sum.FS_Totals, FS_Phase, FS_Stop, FS_Error.s, FS_Thread
Global FS_QueueCount, FS_QueueNext
Global FS_Lock = CreateMutex()          ; protects groups, items, types and totals
Global FS_hAlg.i, FS_Create.FS_pCreate, FS_Data.FS_pData, FS_Finish.FS_pFinish, FS_Destroy.FS_pDestroy

;- Checksums (SHA-256 from Windows itself: it uses the processor's SHA instructions)

Procedure FS_Init()
  Protected Lib = OpenLibrary(#PB_Any, "bcrypt.dll"), OpenAlg.FS_pOpenAlg
  ; run from the IDE, the program is in a temporary folder: use the DLL next to the source.
  ; Only with the debugger on: a finished program loads the DLL from its own folder and nowhere else
  CompilerIf #PB_Compiler_Debugger
    If FileSize(GetPathPart(ProgramFilename()) + "Everything64.dll") < 0
      Everything::Open(#PB_Compiler_FilePath + "Everything64.dll")
    EndIf
  CompilerEndIf
  If Lib
    OpenAlg    = GetFunction(Lib, "BCryptOpenAlgorithmProvider")
    FS_Create  = GetFunction(Lib, "BCryptCreateHash")
    FS_Data    = GetFunction(Lib, "BCryptHashData")
    FS_Finish  = GetFunction(Lib, "BCryptFinishHash")
    FS_Destroy = GetFunction(Lib, "BCryptDestroyHash")
    If OpenAlg And FS_Create And FS_Data And FS_Finish And FS_Destroy
      ProcedureReturn Bool(OpenAlg(@FS_hAlg, "SHA256", 0, 0) = 0)
    EndIf
  EndIf
EndProcedure

; Long paths need \\?\ in front
Procedure.i FS_OpenFile(Path.s)
  If Left(Path, 2) = "\\"
    Path = "\\?\UNC\" + Mid(Path, 3)
  Else
    Path = "\\?\" + Path
  EndIf
  ProcedureReturn CreateFile_(@Path, #GENERIC_READ, #FILE_SHARE_READ | #FILE_SHARE_WRITE | #FILE_SHARE_DELETE, 0, #OPEN_EXISTING, #FILE_FLAG_SEQUENTIAL_SCAN, 0)
EndProcedure

; Whole = 0: only the start and the end. Returns "" if the file could not be
; read completely, or when stopped.
Procedure.s FS_Checksum(Path.s, Size.q, Whole, *Buffer)
  Protected hFile = FS_OpenFile(Path), hHash.i, Left.q = Size, Want.l, Got.l, i, Result.s, Ok, Pos.q
  Protected Dim Sum.a(31)

  If hFile = #INVALID_HANDLE_VALUE : ProcedureReturn "" : EndIf

  If FS_Create(FS_hAlg, @hHash, 0, 0, 0, 0, 0) = 0
    Ok = #True
    If Whole = 0 : Left = 2 * #FS_Peek : EndIf
    While Left > 0 And Ok
      Want = #FS_Block
      If Whole = 0
        Want = #FS_Peek
        If Left = #FS_Peek                       ; second half: jump to the end
          Pos = Size - #FS_Peek
          If SetFilePointerEx_(hFile, Pos, 0, #FILE_BEGIN) = 0 : Ok = #False : Break : EndIf
        EndIf
      ElseIf Left < Want
        Want = Left
      EndIf
      If FS_Stop Or ReadFile_(hFile, *Buffer, Want, @Got, 0) = 0 Or Got <> Want
        Ok = #False
      Else
        FS_Data(hHash, *Buffer, Got, 0)
        Left - Got
        LockMutex(FS_Lock) : FS_Sum\BytesRead + Got : UnlockMutex(FS_Lock)
      EndIf
    Wend
    If Ok And FS_Finish(hHash, @Sum(0), 32, 0) = 0
      For i = 0 To 31 : Result + RSet(Hex(Sum(i)), 2, "0") : Next
    EndIf
    FS_Destroy(hHash)
  EndIf

  CloseHandle_(hFile)
  ProcedureReturn LCase(Result)
EndProcedure

;- Scan

Procedure.s FS_Extension(Name.s)
  Protected Ext.s = LCase(GetExtensionPart(Name))
  If Ext = "" : ProcedureReturn "(none)" : EndIf
  ProcedureReturn Ext
EndProcedure

Procedure FS_Clear()
  ClearList(FS_Found())
  ClearMap(FS_Types())
  Dim FS_Items.FS_Item(0)
  Dim FS_Groups.FS_Group(0)
  ClearStructure(@FS_Sum, FS_Totals)
EndProcedure

; Bytes in files that have the same size as another file of the group. 0 = no
; comparing needed. Same = 1 if there are equal sizes at all (also empty files).
Procedure.q FS_Candidate(*G.FS_Group, *Same.Integer)
  Protected NewMap Sizes.l(), i = *G\First, Sum.q, Size.q
  While i
    Sizes(Str(FS_Items(i)\R\Size)) + 1
    i = FS_Items(i)\NextItem
  Wend
  ForEach Sizes()
    If Sizes() > 1
      Size = Val(MapKey(Sizes()))
      *Same\i = #True
      If Size > 0 : Sum + Size * Sizes() : EndIf
    EndIf
  Next
  ProcedureReturn Sum
EndProcedure

Procedure FS_ScanThread(*Query)
  Protected Query.s = PeekS(*Query), n, i, g, Groups, Same, *R.Everything::Result, *T.FS_Type, Key.s
  FreeMemory(*Query)

  LockMutex(FS_Lock) : FS_Clear() : UnlockMutex(FS_Lock)

  Protected Request = Everything::#EVERYTHING_REQUEST_SIZE | Everything::#EVERYTHING_REQUEST_DATE_MODIFIED | Everything::#EVERYTHING_REQUEST_ATTRIBUTES
  n = Everything::Search(Query, FS_Found(), Everything::#AllResults, 0, Everything::#EVERYTHING_SORT_PATH_ASCENDING, Request)
  If n < 0
    FS_Error = Everything::ErrorText()
    FS_Phase = #FS_Idle
    ProcedureReturn
  EndIf

  FS_Phase = #FS_Grouping
  LockMutex(FS_Lock)
  Dim FS_Items.FS_Item(n)
  NewMap FirstOf.l(n + 1)                 ; name -> last file seen with it
  Dim GroupOf.l(n)                        ; file -> its group
  Dim FS_Groups.FS_Group(n / 2 + 1)

  i = 0
  ForEach FS_Found()
    i + 1
    *R = @FS_Found()
    *R\FullPath = ""                      ; Path + Name is enough: saves memory
    If *R\Size < 0 : *R\Size = 0 : EndIf
    FS_Items(i)\R = *R

    Key = FS_Extension(*R\Name)
    *T = FindMapElement(FS_Types(), Key)
    If *T = 0 : *T = AddMapElement(FS_Types(), Key) : *T\Name = Key : EndIf
    *T\Files + 1 : *T\Size + *R\Size
    FS_Sum\Files + 1 : FS_Sum\Size + *R\Size

    Key = LCase(*R\Name)
    If FindMapElement(FirstOf(), Key)
      Same = FirstOf()
      g = GroupOf(Same)
      If g = 0
        Groups + 1 : g = Groups
        FS_Groups(g)\Name = *R\Name : FS_Groups(g)\Type = *T
        FS_Groups(g)\First = Same : FS_Groups(g)\Count = 1 : FS_Groups(g)\Total = FS_Items(Same)\R\Size
        GroupOf(Same) = g
        *T\SameNamed + 1 : FS_Sum\SameNamed + 1
      EndIf
      FS_Items(Same)\NextItem = i
      FS_Groups(g)\Count + 1 : FS_Groups(g)\Total + *R\Size
      GroupOf(i) = g
      *T\SameNamed + 1 : FS_Sum\SameNamed + 1
      FirstOf() = i
    Else
      FirstOf(Key) = i
    EndIf
  Next
  ReDim FS_Groups.FS_Group(Groups)
  FS_Sum\Groups = Groups

  ; Files of different sizes cannot be equal: those groups are done already
  For g = 1 To Groups
    Same = #False
    FS_Groups(g)\Candidate = FS_Candidate(@FS_Groups(g), @Same)
    If Same = #False
      FS_Groups(g)\State = #FS_Different
      FS_Groups(g)\Versions = FS_Groups(g)\Count
      n = 0 : i = FS_Groups(g)\First
      While i
        n + 1 : FS_Items(i)\Version = n : FS_Items(i)\State = #FS_Different
        i = FS_Items(i)\NextItem
      Wend
    EndIf
  Next
  UnlockMutex(FS_Lock)
  FS_Phase = #FS_Idle
EndProcedure

Procedure FS_StartScan(Query.s)
  Protected *Query = AllocateMemory(StringByteLength(Query) + SizeOf(Character))
  If FS_Phase <> #FS_Idle Or *Query = 0 : ProcedureReturn #False : EndIf
  PokeS(*Query, Query)
  FS_Stop = #False : FS_Error = "" : FS_Phase = #FS_Searching
  FS_Thread = CreateThread(@FS_ScanThread(), *Query)
  ProcedureReturn #True
EndProcedure

;- Check one group

Procedure FS_CheckGroup(*G.FS_Group, *Buffer)
  Protected NewList W.FS_Work(), NewMap Sizes.l(), NewMap Keys.l(), NewMap Version.l(), NewMap Real.l()
  Protected i, hFile, Info.BY_HANDLE_FILE_INFORMATION, *W.FS_Work, *A.FS_Work, Path.s, Key.s, Real.q
  Protected Versions, Copies, Links, Problems, Wasted.q, Size.q, Unsure

  i = *G\First
  While i
    AddElement(W()) : W()\Item = i : W()\Size = FS_Items(i)\R\Size
    Sizes(Str(W()\Size)) + 1
    i = FS_Items(i)\NextItem
  Wend

  ; Which files are really separate files? (Everything is read-only here)
  Protected Dim State.l(ListSize(W()))
  ForEach W()
    *W = @W() : i = ListIndex(W())
    If Sizes(Str(*W\Size)) < 2
      *W\Key = "unique " + Str(*W\Item)
    ElseIf *W\Size = 0
      *W\Key = "empty" : *W\Full = #True
    ElseIf FS_Items(*W\Item)\R\Attributes <> -1 And FS_Items(*W\Item)\R\Attributes & $441000      ; offline, recall on open / data access
      State(i) = #FS_Online
    Else
      hFile = FS_OpenFile(FS_Items(*W\Item)\R\Path + "\" + FS_Items(*W\Item)\R\Name)
      If hFile = #INVALID_HANDLE_VALUE
        State(i) = #FS_Problem
      Else
        If GetFileInformationByHandle_(hFile, @Info) = 0
          State(i) = #FS_Problem
        Else
          Real = (Info\nFileSizeHigh << 32) | (Info\nFileSizeLow & $FFFFFFFF)
          If Real <> *W\Size
            State(i) = #FS_Problem                      ; changed since the scan
          ElseIf Info\nNumberOfLinks > 1
            *W\Volume = Info\dwVolumeSerialNumber
            *W\FileID = (Info\nFileIndexHigh << 32) | (Info\nFileIndexLow & $FFFFFFFF)
            Key = Str(*W\Volume) + ":" + Str(*W\FileID)
            If FindMapElement(Real(), Key)
              *W\LinkOf = Real()
            Else
              Real(Key) = *W\Item
            EndIf
          EndIf
        EndIf
        CloseHandle_(hFile)
      EndIf
    EndIf
    If FS_Stop : ProcedureReturn #False : EndIf
  Next

  ; Quick check of big files, then the checksum of the whole file. Files that
  ; are alone in their size or quick check need no further reading.
  Protected Whole
  For Whole = 0 To 1
    ClearMap(Keys())
    ForEach W()
      If State(ListIndex(W())) = 0 And W()\LinkOf = 0 And W()\Size > 0 And Left(W()\Key, 6) <> "unique"
        Keys(Str(W()\Size) + W()\Key) + 1
      EndIf
    Next
    ForEach W()
      *W = @W() : i = ListIndex(W())
      If State(i) = 0 And *W\LinkOf = 0 And *W\Size > 0 And Left(*W\Key, 6) <> "unique" And Keys(Str(*W\Size) + *W\Key) > 1
        If Whole Or *W\Size > 4 * #FS_Peek
          Key = FS_Checksum(FS_Items(*W\Item)\R\Path + "\" + FS_Items(*W\Item)\R\Name, *W\Size, Whole, *Buffer)
          If FS_Stop : ProcedureReturn #False : EndIf
          If Key = ""
            State(i) = #FS_Problem
          Else
            *W\Key = Key : *W\Full = Whole
          EndIf
        EndIf
      EndIf
    Next
  Next

  ; Files that turned out alone may have a quick-check key, or none at all
  ForEach W()
    If State(ListIndex(W())) = 0 And W()\LinkOf = 0 And W()\Full = 0
      W()\Key = "unique " + Str(W()\Item)
    EndIf
  Next

  ; Number the contents and count the surplus copies
  LockMutex(FS_Lock)
  ClearMap(Keys())
  ForEach W()
    If State(ListIndex(W())) = 0 And W()\LinkOf = 0
      Key = Str(W()\Size) + W()\Key
      If FindMapElement(Version(), Key) = 0
        Versions + 1 : Version(Key) = Versions
      Else
        Copies + 1 : Wasted + W()\Size
      EndIf
      Keys(Key) + 1
      FS_Items(W()\Item)\Version = Version(Key)
      If W()\Full And W()\Size > 0 : FS_Items(W()\Item)\Hash = W()\Key : EndIf
    EndIf
  Next
  ForEach W()
    i = ListIndex(W())
    If State(i)
      FS_Items(W()\Item)\State = State(i) : Problems + 1
    ElseIf W()\LinkOf
      Links + 1
      FS_Items(W()\Item)\Version = FS_Items(W()\LinkOf)\Version
      FS_Items(W()\Item)\Hash    = FS_Items(W()\LinkOf)\Hash
      FS_Items(W()\Item)\State   = #FS_SameFile
    ElseIf Keys(Str(W()\Size) + W()\Key) > 1
      FS_Items(W()\Item)\State = #FS_Identical
    Else
      FS_Items(W()\Item)\State = #FS_Different
      Size = W()\Size
      PushListPosition(W())
      ForEach W()
        If State(ListIndex(W())) And W()\Size = Size : Unsure = #True : Break : EndIf
      Next
      PopListPosition(W())
      If Unsure : FS_Items(W()\Item)\State = #FS_Unsure : Unsure = #False : EndIf
    EndIf
  Next
  ; the first name of a linked file is as much a link as the others
  ForEach W()
    If W()\LinkOf And FS_Items(W()\LinkOf)\State = #FS_Different : FS_Items(W()\LinkOf)\State = #FS_SameFile : EndIf
  Next

  *G\Versions = Versions : *G\Copies = Copies : *G\Links = Links : *G\Problems = Problems : *G\Wasted = Wasted
  If Copies
    If Versions = 1 And Problems = 0 : *G\State = #FS_Identical : Else : *G\State = #FS_Mixed : EndIf
  ElseIf Problems
    *G\State = #FS_Problem
  ElseIf Links
    *G\State = #FS_SameFile
  Else
    *G\State = #FS_Different
  EndIf
  *G\Type\Copies + Copies : *G\Type\Wasted + Wasted
  FS_Sum\Copies + Copies : FS_Sum\Wasted + Wasted : FS_Sum\Links + Links : FS_Sum\Problems + Problems
  FS_Sum\Checked + *G\Candidate
  UnlockMutex(FS_Lock)
  ProcedureReturn #True
EndProcedure

;- Check all groups, the ones with the most to gain first

Procedure FS_Worker(Dummy)
  Protected *Buffer = AllocateMemory(#FS_Block, #PB_Memory_NoClear), n
  If *Buffer = 0 : ProcedureReturn : EndIf
  While FS_Stop = 0
    LockMutex(FS_Lock)
    n = FS_QueueNext : FS_QueueNext + 1
    UnlockMutex(FS_Lock)
    If n >= FS_QueueCount : Break : EndIf
    FS_CheckGroup(@FS_Groups(FS_Queue(n)\Index), *Buffer)
  Wend
  FreeMemory(*Buffer)
EndProcedure

Procedure FS_CheckThread(Dummy)
  Protected i, Dim T.i(#FS_Threads)
  For i = 1 To #FS_Threads : T(i) = CreateThread(@FS_Worker(), 0) : Next
  For i = 1 To #FS_Threads
    If T(i) : WaitThread(T(i)) : EndIf
  Next
  FS_Phase = #FS_Idle
EndProcedure

; TypeName = "" checks every type. Returns the number of groups to check.
Procedure FS_StartCheck(TypeName.s = "")
  Protected g, n
  If FS_Phase <> #FS_Idle : ProcedureReturn 0 : EndIf
  LockMutex(FS_Lock)
  Dim FS_Queue.FS_Order(ArraySize(FS_Groups()))
  FS_Sum\ToCheck = 0 : FS_Sum\Checked = 0 : FS_Sum\BytesRead = 0
  For g = 1 To ArraySize(FS_Groups())
    If FS_Groups(g)\State = #FS_ToCheck And (TypeName = "" Or FS_Groups(g)\Type\Name = TypeName)
      FS_Queue(n)\Index = g : FS_Queue(n)\Key = FS_Groups(g)\Candidate
      FS_Sum\ToCheck + FS_Groups(g)\Candidate
      n + 1
    EndIf
  Next
  If n > 1 : SortStructuredArray(FS_Queue(), #PB_Sort_Descending, OffsetOf(FS_Order\Key), TypeOf(FS_Order\Key), 0, n - 1) : EndIf
  FS_QueueCount = n : FS_QueueNext = 0
  UnlockMutex(FS_Lock)
  If n
    FS_Stop = #False : FS_Phase = #FS_Checking
    FS_Thread = CreateThread(@FS_CheckThread(), 0)
  EndIf
  ProcedureReturn n
EndProcedure
