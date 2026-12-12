; Compiled from a private staging directory by package.py.
!if /FileExists "${NSISDIR}\Stubs\zlib_solid-amd64-unicode"
    Target amd64-unicode
!endif
Unicode true
RequestExecutionLevel user
ManifestDPIAware true
SetCompressor /SOLID zlib
SetDateSave off
AllowSkipFiles off
CRCCheck force
!include "MUI2.nsh"
!include "x64.nsh"
!include "WordFunc.nsh"

!define TITLE "Junkyard Heat"
!define ROOT "$LOCALAPPDATA\Programs\${TITLE}"
!define GAME "$INSTDIR\game"
!define EXE "${GAME}\${TITLE}.exe"
!define ARP "Software\Microsoft\Windows\CurrentVersion\Uninstall\BAWES-JunkyardHeat"
Name "${TITLE} ${VERSION}"
OutFile "Junkyard-Heat-${VERSION}-Setup.exe"
InstallDir "${ROOT}"
BrandingText "BAWES Universe    /    ${VERSION}"
VIProductVersion "${VERSION}.0"
VIAddVersionKey /LANG=1033 "ProductName" "${TITLE}"
VIAddVersionKey /LANG=1033 "CompanyName" "BAWES Universe"
VIAddVersionKey /LANG=1033 "FileDescription" "${TITLE} Setup"
VIAddVersionKey /LANG=1033 "FileVersion" "${VERSION}.0"
VIAddVersionKey /LANG=1033 "ProductVersion" "${VERSION}"
VIAddVersionKey /LANG=1033 "LegalCopyright" "Junkyard Heat contributors"

!define MUI_ICON "app.ico"
!define MUI_UNICON "app.ico"
!define MUI_WELCOMEFINISHPAGE_BITMAP "wizard.bmp"
!define MUI_WELCOMEPAGE_TITLE "Junkyard Heat   /   ${VERSION}"
!define MUI_WELCOMEPAGE_TEXT "Race across Kuwait, from the night market to the port.$\r$\n$\r$\nClose the game before installing. Setup adds Start menu and desktop shortcuts for your Windows account.$\r$\n$\r$\nInstalling a new version keeps your settings and personal bests."
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_INSTFILES
!define MUI_FINISHPAGE_TITLE "Ready to drive"
!define MUI_FINISHPAGE_TEXT "Connect your controllers and start a match. Choose Play for a local game or Online to meet a friend."
!define MUI_FINISHPAGE_RUN "${EXE}"
!define MUI_FINISHPAGE_RUN_TEXT "Launch Junkyard Heat"
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "English"

Var Pending
Var Previous

; Only touch known package files. Never recurse into the user's directories.
!macro RemoveGame dir
    !include "owned.nsh"
    Delete "${dir}\Uninstall.exe"
    RMDir "${dir}"
!macroend

!macro CheckClosed
    ${If} ${FileExists} "${EXE}"
        ClearErrors
        FileOpen $0 "${EXE}" a
        ${If} ${Errors}
            MessageBox MB_OK|MB_ICONEXCLAMATION "Close Junkyard Heat and try again." /SD IDOK
            Abort
        ${EndIf}
        FileClose $0
    ${EndIf}
!macroend

Function .onInit
    ${IfNot} ${RunningX64}
        MessageBox MB_OK|MB_ICONSTOP "Junkyard Heat needs 64-bit Windows." /SD IDOK
        Abort
    ${EndIf}
    SetShellVarContext current
    ; Do not let a /D override redirect update or cleanup operations.
    StrCpy $INSTDIR "${ROOT}"
    ${If} ${FileExists} "${GAME}\*.*"
    ${AndIfNot} ${FileExists} "${GAME}\Uninstall.exe"
        MessageBox MB_OK|MB_ICONSTOP "An unfamiliar folder already exists at ${GAME}. Move it before installing." /SD IDOK
        Abort
    ${EndIf}
    ReadRegStr $0 HKCU "${ARP}" "DisplayVersion"
    ${If} $0 != ""
        ${VersionCompare} "$0" "${VERSION}" $1
        ${If} $1 == 1
            MessageBox MB_OK|MB_ICONEXCLAMATION "A newer version of Junkyard Heat is already installed." /SD IDOK
            Abort
        ${EndIf}
    ${EndIf}
FunctionEnd

Section
    !insertmacro CheckClosed
    ; Extract alongside the existing game so a failed download or disk error
    ; cannot leave an old executable paired with a new content pack.
    ClearErrors
    SetOutPath "$INSTDIR"
    GetTempFileName $Pending "$INSTDIR"
    IfErrors failure
    Delete "$Pending"
    SetOutPath "$Pending"
    IfErrors failure
    File /r "payload\*"
    WriteUninstaller "$Pending\Uninstall.exe"
    IfErrors failure
    ClearErrors
    SetOutPath "$INSTDIR"
    ${If} ${FileExists} "${GAME}\*.*"
        GetTempFileName $Previous "$INSTDIR"
        IfErrors failure
        Delete "$Previous"
        Rename "${GAME}" "$Previous"
        IfErrors failure
    ${EndIf}
    Rename "$Pending" "${GAME}"
    ${If} ${Errors}
        ${If} $Previous != ""
            Rename "$Previous" "${GAME}"
        ${EndIf}
        Goto failure
    ${EndIf}
    StrCpy $Pending ""
    SetOutPath "${GAME}"
    CreateShortcut "$SMPROGRAMS\${TITLE}.lnk" "${EXE}"
    ${If} $Previous == ""
    ${OrIf} ${FileExists} "$DESKTOP\${TITLE}.lnk"
        CreateShortcut "$DESKTOP\${TITLE}.lnk" "${EXE}"
    ${EndIf}
    WriteRegStr HKCU "${ARP}" "DisplayName" "${TITLE}"
    WriteRegStr HKCU "${ARP}" "Publisher" "BAWES Universe"
    WriteRegStr HKCU "${ARP}" "DisplayVersion" "${VERSION}"
    WriteRegStr HKCU "${ARP}" "InstallLocation" "${GAME}"
    WriteRegStr HKCU "${ARP}" "DisplayIcon" "${EXE}"
    WriteRegStr HKCU "${ARP}" "UninstallString" '"${GAME}\Uninstall.exe"'
    WriteRegStr HKCU "${ARP}" "QuietUninstallString" '"${GAME}\Uninstall.exe" /S'
    WriteRegStr HKCU "${ARP}" "URLUpdateInfo" "https://github.com/BAWES-Universe/carcombat/releases/latest"
    WriteRegDWORD HKCU "${ARP}" "EstimatedSize" ${SIZE_KB}
    WriteRegDWORD HKCU "${ARP}" "NoModify" 1
    WriteRegDWORD HKCU "${ARP}" "NoRepair" 1
    ${If} $Previous != ""
        !insertmacro RemoveGame "$Previous"
    ${EndIf}
    Goto done
failure:
    Abort "Could not install Junkyard Heat. Close the game and check available disk space."
done:
SectionEnd

Function .onInstFailed
    ${If} $Pending != ""
        SetOutPath "$TEMP"
        !insertmacro RemoveGame "$Pending"
    ${EndIf}
FunctionEnd

Section "Uninstall"
    SetShellVarContext current
    StrCpy $INSTDIR "${ROOT}"
    !insertmacro CheckClosed
    SetOutPath "$TEMP"
    !insertmacro RemoveGame "${GAME}"
    Delete "$DESKTOP\${TITLE}.lnk"
    Delete "$SMPROGRAMS\${TITLE}.lnk"
    DeleteRegKey HKCU "${ARP}"
    RMDir "$INSTDIR"
SectionEnd
