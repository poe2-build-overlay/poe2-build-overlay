' Puts a "PoE 2 Build Overlay" shortcut on your desktop, then starts the overlay.
Set fso = CreateObject("Scripting.FileSystemObject")
Set sh = CreateObject("WScript.Shell")
dir = fso.GetParentFolderName(WScript.ScriptFullName)
If Not fso.FileExists(dir & "\overlay.ps1") Then
  MsgBox "Please unzip the folder first." & vbCrLf & vbCrLf & "Right-click the zip file > Extract All > Extract. Then open the new folder and double-click Install.vbs again.", 48, "PoE 2 Build Overlay"
  WScript.Quit
End If
Set lnk = sh.CreateShortcut(sh.SpecialFolders("Desktop") & "\PoE 2 Build Overlay.lnk")
lnk.TargetPath = sh.ExpandEnvironmentStrings("%WINDIR%") & "\System32\wscript.exe"
lnk.Arguments = """" & dir & "\Start Overlay.vbs"""
lnk.WorkingDirectory = dir
lnk.Save
sh.Run """" & dir & "\Start Overlay.vbs""", 0, False
MsgBox "Done. The overlay is starting, and there's a shortcut on your desktop." & vbCrLf & vbCrLf & "The first time, it asks two quick questions and helps you get a build guide." & vbCrLf & vbCrLf & "Alt+F6 hides or shows it in game. Play PoE 2 in Windowed Fullscreen." & vbCrLf & vbCrLf & "If nothing shows up: right-click the zip you downloaded > Properties > tick Unblock > OK, then extract it again.", 64, "PoE 2 Build Overlay"