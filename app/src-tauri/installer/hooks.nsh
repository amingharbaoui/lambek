; What the installer of Lambek does besides copying the app: Lambek runs on PowerShell 7.6 or later, so when it is not
; there the installer offers to get it, with the package manager of Windows. Nothing is asked in a silent install

; The title and the line under it start where the page starts, and stand in the middle of their band
!macro ALIGN_HEADER
  System::Call '*(i 0, i 0, i 0, i 3) p .R0'
  System::Call 'user32::MapDialogRect(p $HWNDPARENT, p R0)'
  System::Call '*$R0(i, i, i, i .R1)'
  GetDlgItem $R2 $HWNDPARENT 1018
  System::Call 'user32::GetWindowRect(p R2, p R0)'
  System::Call 'user32::MapWindowPoints(p 0, p $HWNDPARENT, p R0, i 2)'
  System::Call '*$R0(i .R3)'
  ${For} $R4 1037 1038
    GetDlgItem $R2 $HWNDPARENT $R4
    System::Call 'user32::GetWindowRect(p R2, p R0)'
    System::Call 'user32::MapWindowPoints(p 0, p $HWNDPARENT, p R0, i 2)'
    System::Call '*$R0(i, i .R5)'
    IntOp $R5 $R5 + $R1
    ; (0x15: only moved, its size and its place among the others stay)
    System::Call 'user32::SetWindowPos(p R2, p 0, i R3, i R5, i 0, i 0, i 0x15)'
  ${Next}
  System::Free $R0
!macroend

; The picture of the first and last pages, drawn at the exact size it has on this screen: left to itself, the installer
; fits it by dropping whole lines of it, and the letters lose their edges. If this fails, the plain picture is there
!macro DRAW_SIDEBAR
  InitPluginsDir
  File "/oname=$PLUGINSDIR\sidebar.png" "${__FILEDIR__}\sidebar.png"
  System::Call '*(i 0, i 0, i 109, i 193) p .R0'
  System::Call 'user32::MapDialogRect(p $HWNDPARENT, p R0)'
  System::Call '*$R0(i, i, i .R1, i .R2)'
  System::Free $R0
  System::Call '*(i 1, p 0, i 0, i 0) p .R0'
  System::Call 'gdiplus::GdiplusStartup(*p .R3, p R0, p 0) i .R9'
  System::Free $R0
  ${If} $R9 = 0
    System::Call 'gdiplus::GdipCreateBitmapFromFile(w "$PLUGINSDIR\sidebar.png", *p .R4) i .R9'
    ${If} $R9 = 0
      System::Call 'gdiplus::GdipCreateBitmapFromScan0(i R1, i R2, i 0, i 0x21808, p 0, *p .R5) i .R9'
      ${If} $R9 = 0
        System::Call 'gdiplus::GdipGetImageGraphicsContext(p R5, *p .R6)'
        System::Call 'gdiplus::GdipSetInterpolationMode(p R6, i 7)'
        System::Call 'gdiplus::GdipSetPixelOffsetMode(p R6, i 2)'
        ; (one pixel over each edge, where the smoothing would mix in black)
        IntOp $R7 $R1 + 2
        IntOp $R8 $R2 + 2
        System::Call 'gdiplus::GdipDrawImageRectI(p R6, p R4, i -1, i -1, i R7, i R8) i .R9'
        System::Call 'gdiplus::GdipDeleteGraphics(p R6)'
        ${If} $R9 = 0
          System::Call 'gdiplus::GdipSaveImageToFile(p R5, w "$PLUGINSDIR\sidebar.bmp", g "{557CF400-1A04-11D3-9A73-0000F81EF32E}", p 0) i .R9'
        ${EndIf}
        System::Call 'gdiplus::GdipDisposeImage(p R5)'
      ${EndIf}
      System::Call 'gdiplus::GdipDisposeImage(p R4)'
    ${EndIf}
    System::Call 'gdiplus::GdiplusShutdown(p R3)'
  ${EndIf}
  ${If} $R9 = 0
  ${AndIf} ${FileExists} "$PLUGINSDIR\sidebar.bmp"
    Delete "$PLUGINSDIR\modern-wizard.bmp"
    Rename "$PLUGINSDIR\sidebar.bmp" "$PLUGINSDIR\modern-wizard.bmp"
  ${EndIf}
!macroend

!define MUI_CUSTOMFUNCTION_GUIINIT PrepareWindow
Function PrepareWindow
  !insertmacro ALIGN_HEADER
  !insertmacro DRAW_SIDEBAR
FunctionEnd

!define MUI_CUSTOMFUNCTION_UNGUIINIT un.AlignHeader
Function un.AlignHeader
  !insertmacro ALIGN_HEADER
FunctionEnd

!define PWSH_KEY "SOFTWARE\Microsoft\PowerShellCore\InstalledVersions"
!define PWSH_PAGE "https://aka.ms/powershell-release?tag=stable"

; $R0: 1 when a PowerShell 7.6 or later is installed, 0 when there is none
!macro FIND_PWSH
  StrCpy $R0 0
  StrCpy $R1 0
  SetRegView 64
  ${Do}
    ClearErrors
    EnumRegKey $R2 HKLM "${PWSH_KEY}" $R1
    ${If} $R2 == ""
      ${Break}
    ${EndIf}
    ReadRegStr $R3 HKLM "${PWSH_KEY}\$R2" "SemanticVersion"
    ${If} $R3 != ""
      ${VersionCompare} "$R3" "7.6.0" $R4
      ${If} $R4 != 2
        StrCpy $R0 1
        ${Break}
      ${EndIf}
    ${EndIf}
    IntOp $R1 $R1 + 1
  ${Loop}
  ; (the one of the Microsoft Store is not in the registry: its command is)
  ${If} $R0 = 0
  ${AndIf} ${FileExists} "$PROFILE\AppData\Local\Microsoft\WindowsApps\pwsh.exe"
    StrCpy $R0 1
  ${EndIf}
!macroend

!macro NSIS_HOOK_POSTINSTALL
  ${IfNot} ${Silent}
  ${AndIf} $PassiveMode != 1
    !insertmacro FIND_PWSH
    ${If} $R0 = 0
      MessageBox MB_YESNO|MB_ICONQUESTION "Lambek needs PowerShell 7.6 or later, and it is not installed yet.$\n$\nInstall it now?" IDNO pwsh_done
      DetailPrint "Installing PowerShell 7..."
      nsExec::ExecToLog 'winget install --id Microsoft.PowerShell --exact --source winget --silent --accept-package-agreements --accept-source-agreements'
      Pop $R5
      !insertmacro FIND_PWSH
      ${If} $R0 = 0
        MessageBox MB_OKCANCEL|MB_ICONINFORMATION "PowerShell could not be installed from here.$\n$\nPress OK to open its download page, install it, then open Lambek." IDCANCEL pwsh_done
        ExecShell "open" "${PWSH_PAGE}"
      ${EndIf}
      pwsh_done:
    ${EndIf}
  ${EndIf}
!macroend
