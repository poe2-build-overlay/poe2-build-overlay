' Starts the PoE 2 build overlay with no console window.
Set fso = CreateObject("Scripting.FileSystemObject")
dir = fso.GetParentFolderName(WScript.ScriptFullName)
If Not fso.FileExists(dir & "\overlay.ps1") Then
  MsgBox "Please unzip the folder first." & vbCrLf & vbCrLf & "You opened this from inside the zip file, so the overlay can't find its other files." & vbCrLf & vbCrLf & "Right-click the zip file > Extract All > Extract. Then open the new folder and double-click Install.vbs.", 48, "PoE 2 Build Overlay"
  WScript.Quit
End If
CreateObject("WScript.Shell").Run "powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File """ & dir & "\overlay.ps1""", 0, False
