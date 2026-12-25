Unicode true
ManifestDPIAware true
RequestExecutionLevel user
SetCompressor /SOLID lzma
SetCompressorDictSize 8
CRCCheck force
SetDatablockOptimize on
SetOverwrite on
XPStyle on

!include "MUI2.nsh"
!include "x64.nsh"
!include "WinVer.nsh"

!define APP "喵光标"
!define VERSION "1.4.4"
!define ENTRY "Software\Microsoft\Windows\CurrentVersion\Uninstall\MiaoCursor"
!define APPDIR "$LOCALAPPDATA\Programs\MiaoCursor"
!define BINARY "MiaoCursor.exe"
; Stable across releases so an active 1.3 install is detected before upgrading.
!define MUTEX "Local\MiaoCursor.App.1.3"

Name "${APP}"
OutFile "${OUTPUT}"
InstallDir "${APPDIR}"
BrandingText "MiaoCursor  ·  ${VERSION}  x64"
VIProductVersion "${VERSION}.0"
VIAddVersionKey /LANG=2052 "ProductName" "${APP}"
VIAddVersionKey /LANG=2052 "ProductVersion" "${VERSION}"
VIAddVersionKey /LANG=2052 "FileVersion" "${VERSION}.0"
VIAddVersionKey /LANG=2052 "FileDescription" "${APP} 安装程序"
VIAddVersionKey /LANG=2052 "LegalCopyright" "MiaoCursor"
VIAddVersionKey /LANG=2052 "OriginalFilename" "MiaoCursor-${VERSION}-Windows-x64-Setup.exe"

!define MUI_ICON "${ICONFILE}"
!define MUI_UNICON "${ICONFILE}"
!ifdef PANEL
  !define MUI_WELCOMEFINISHPAGE_BITMAP "${PANEL}"
!endif
!define MUI_ABORTWARNING
!define MUI_WELCOMEPAGE_TITLE "欢迎安装喵光标"
!define MUI_WELCOMEPAGE_TEXT "让小猫跟着鼠标走。轻点鼠标，它会抬起爪子。快速移动，它会一路小跑。$\r$\n$\r$\n将为当前用户安装到$\r$\n$INSTDIR$\r$\n$\r$\n安装后可从开始菜单打开。不会自动开机启动。"
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_INSTFILES
!define MUI_FINISHPAGE_TITLE "喵光标已安装"
!define MUI_FINISHPAGE_TEXT "在任务栏的通知区域找到猫咪图标，左键打开设置，右键可以退出。图标也可能藏在上箭头里。$\r$\n$\r$\n按 Ctrl + Alt + M 暂停或恢复。"
!define MUI_FINISHPAGE_RUN "$INSTDIR\${BINARY}"
!define MUI_FINISHPAGE_RUN_TEXT "立即启动喵光标"
!define MUI_FINISHPAGE_SHOWREADME ""
!define MUI_FINISHPAGE_SHOWREADME_FUNCTION CreateDesktopLink
!define MUI_FINISHPAGE_SHOWREADME_TEXT "创建桌面快捷方式"
!define MUI_FINISHPAGE_SHOWREADME_NOTCHECKED
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "SimpChinese"

; Neither the installer nor the uninstaller stops a running process.
!macro RequireClosed
  check_running:
  System::Call 'kernel32::OpenMutexW(i 0x100000, i 0, w "${MUTEX}") p.r0 ?e'
  Pop $1
  ${If} $0 != 0
    System::Call 'kernel32::CloseHandle(p r0)'
  ${ElseIf} $1 == 2
    Goto closed
  ${EndIf}
  MessageBox MB_RETRYCANCEL|MB_ICONINFORMATION "喵光标正在运行。请右键点击任务栏通知区域的猫咪，选择退出，然后重试。" /SD IDCANCEL IDRETRY check_running
  SetErrorLevel 2
  Abort
  closed:
!macroend

Function .onInit
  ${IfNot} ${AtLeastWin10}
  ${OrIfNot} ${IsNativeAMD64}
    MessageBox MB_OK|MB_ICONSTOP "此版本适用于 Windows 10 或 11 的 x64 电脑。" /SD IDOK
    SetErrorLevel 3
    Abort
  ${EndIf}
  SetShellVarContext current
  SetRegView 64
  ; Always use the per-user location, even if a /D switch was supplied.
  StrCpy $INSTDIR "${APPDIR}"
  ReadRegStr $0 HKCU "${ENTRY}" "InstallLocation"
  ${If} $0 != $INSTDIR
    ${If} ${FileExists} "$INSTDIR\${BINARY}"
    ${OrIf} ${FileExists} "$INSTDIR\Credits.txt"
    ${OrIf} ${FileExists} "$INSTDIR\Uninstall.exe"
      MessageBox MB_OK|MB_ICONSTOP "目标文件夹中已有同名文件。为避免覆盖，安装已停止。$\r$\n$INSTDIR" /SD IDOK
      SetErrorLevel 4
      Abort
    ${EndIf}
  ${EndIf}
FunctionEnd

Function CreateDesktopLink
  IfFileExists "$DESKTOP\${APP}.lnk" done
  ClearErrors
  CreateShortcut "$DESKTOP\${APP}.lnk" "$INSTDIR\${BINARY}"
  IfErrors done
  WriteRegDWORD HKCU "${ENTRY}" "DesktopLink" 1
  done:
FunctionEnd

Section "喵光标" SEC_MAIN
  !insertmacro RequireClosed
  SetOutPath "$INSTDIR"
  File "/oname=${BINARY}" "${PAYLOAD}"
  File "/oname=Credits.txt" "${CREDITS}"
  ClearErrors
  WriteUninstaller "$INSTDIR\Uninstall.exe"
  IfErrors failed
  WriteRegStr HKCU "${ENTRY}" "DisplayName" "${APP}"
  WriteRegStr HKCU "${ENTRY}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKCU "${ENTRY}" "DisplayIcon" '"$INSTDIR\${BINARY}",0'
  WriteRegStr HKCU "${ENTRY}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "${ENTRY}" "UninstallString" '"$INSTDIR\Uninstall.exe"'
  WriteRegStr HKCU "${ENTRY}" "QuietUninstallString" '"$INSTDIR\Uninstall.exe" /S'
  WriteRegDWORD HKCU "${ENTRY}" "NoModify" 1
  WriteRegDWORD HKCU "${ENTRY}" "NoRepair" 1
  SectionGetSize ${SEC_MAIN} $0
  WriteRegDWORD HKCU "${ENTRY}" "EstimatedSize" $0
  IfErrors failed
  IfFileExists "$SMPROGRAMS\${APP}.lnk" done
  CreateShortcut "$SMPROGRAMS\${APP}.lnk" "$INSTDIR\${BINARY}"
  IfErrors done
  WriteRegDWORD HKCU "${ENTRY}" "StartLink" 1
  Goto done
  failed:
  SetErrorLevel 5
  Abort "无法写入卸载程序或当前用户的应用列表，请检查写入权限。"
  done:
SectionEnd

Function un.onInit
  SetShellVarContext current
  SetRegView 64
  ReadRegStr $0 HKCU "${ENTRY}" "InstallLocation"
  ${If} $INSTDIR != "${APPDIR}"
  ${OrIf} $INSTDIR != $0
    MessageBox MB_OK|MB_ICONSTOP "找不到当前用户的安装记录。未删除文件。" /SD IDOK
    SetErrorLevel 4
    Abort
  ${EndIf}
FunctionEnd

Section "Uninstall"
  !insertmacro RequireClosed
  ClearErrors
  Delete "$INSTDIR\${BINARY}"
  IfErrors 0 +3
  SetErrorLevel 5
  Abort "无法移除喵光标。请关闭正在使用它的程序后再试。"
  ReadRegDWORD $0 HKCU "${ENTRY}" "DesktopLink"
  ${If} $0 = 1
    Delete "$DESKTOP\${APP}.lnk"
  ${EndIf}
  ReadRegDWORD $0 HKCU "${ENTRY}" "StartLink"
  ${If} $0 = 1
    Delete "$SMPROGRAMS\${APP}.lnk"
  ${EndIf}
  Delete "$INSTDIR\Credits.txt"
  Delete "$INSTDIR\Uninstall.exe"
  DeleteRegKey HKCU "${ENTRY}"
  RMDir "$INSTDIR"
SectionEnd
