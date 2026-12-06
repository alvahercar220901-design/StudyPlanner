' StudyPlanner.vbs
' Lanzador silencioso para Windows (sin ventana de consola).
' Debe vivir junto a StudyPlanner.exe y la carpeta static\.

Option Explicit

Dim fso, shell, base, exePath, portFile, errorFile
Dim port, url, started, i, line, ts, exe

Set fso = CreateObject("Scripting.FileSystemObject")
Set shell = CreateObject("WScript.Shell")

base = fso.GetParentFolderName(WScript.ScriptFullName)
exePath = base & "\StudyPlanner.exe"

If Not fso.FileExists(exePath) Then
  MsgBox "No se encontro StudyPlanner.exe en:" & vbCrLf & base, vbCritical, "StudyPlanner"
  WScript.Quit 1
End If

If Not fso.FolderExists(base & "\static") Then
  MsgBox "Falta la carpeta static\ junto al ejecutable.", vbCritical, "StudyPlanner"
  WScript.Quit 1
End If

' Runtime bajo LOCALAPPDATA
Dim localApp, runtimeDir
localApp = shell.ExpandEnvironmentStrings("%LOCALAPPDATA%")
runtimeDir = localApp & "\StudyPlanner\runtime"
If Not fso.FolderExists(localApp & "\StudyPlanner") Then
  fso.CreateFolder localApp & "\StudyPlanner"
End If
If Not fso.FolderExists(runtimeDir) Then
  fso.CreateFolder runtimeDir
End If

portFile = runtimeDir & "\port.txt"
errorFile = runtimeDir & "\error.txt"

' Limpiar error previo
If fso.FileExists(errorFile) Then
  On Error Resume Next
  fso.DeleteFile errorFile, True
  On Error GoTo 0
End If

' Iniciar el ejecutable oculto (ventana 0 = hidden)
' Working directory = carpeta de distribucion
shell.CurrentDirectory = base
shell.Run """" & exePath & """", 0, False

' Esperar port.txt (hasta ~30 s)
started = False
port = ""
For i = 1 To 60
  WScript.Sleep 500
  If fso.FileExists(errorFile) Then
    MsgBox "StudyPlanner no pudo arrancar. Codigo: " & ReadFirstLine(errorFile) & vbCrLf & _
           "Consulta el mensaje de error o vuelve a instalar la carpeta de distribucion.", _
           vbCritical, "StudyPlanner"
    WScript.Quit 1
  End If
  If fso.FileExists(portFile) Then
    port = Trim(ReadFirstLine(portFile))
    If port <> "" Then
      started = True
      Exit For
    End If
  End If
Next

If Not started Then
  MsgBox "Se agoto el tiempo de espera arrancando StudyPlanner." & vbCrLf & _
         "Comprueba que el antivirus no bloquee StudyPlanner.exe.", vbCritical, "StudyPlanner"
  WScript.Quit 1
End If

url = "http://127.0.0.1:" & port
shell.Run url, 1, False
WScript.Quit 0

Function ReadFirstLine(path)
  Dim ts, line
  Set ts = fso.OpenTextFile(path, 1)
  If Not ts.AtEndOfStream Then
    line = ts.ReadLine
  Else
    line = ""
  End If
  ts.Close
  ReadFirstLine = line
End Function
