' Detiene el proceso StudyPlanner.exe y limpia archivos de runtime.
Option Explicit

Dim shell, fso, localApp, runtimeDir
Set shell = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")

On Error Resume Next
shell.Run "taskkill /IM StudyPlanner.exe /F", 0, True
On Error GoTo 0

localApp = shell.ExpandEnvironmentStrings("%LOCALAPPDATA%")
runtimeDir = localApp & "\StudyPlanner\runtime"
If fso.FolderExists(runtimeDir) Then
  On Error Resume Next
  If fso.FileExists(runtimeDir & "\port.txt") Then fso.DeleteFile runtimeDir & "\port.txt", True
  If fso.FileExists(runtimeDir & "\instance.lock") Then fso.DeleteFile runtimeDir & "\instance.lock", True
  If fso.FileExists(runtimeDir & "\error.txt") Then fso.DeleteFile runtimeDir & "\error.txt", True
  On Error GoTo 0
End If

MsgBox "StudyPlanner detenido (si estaba en ejecucion).", vbInformation, "StudyPlanner"
