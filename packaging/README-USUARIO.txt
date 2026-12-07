StudyPlanner — guia rapida (Windows)
====================================

QUE ES ESTA CARPETA
-------------------
Esta es una distribucion lista para usar. Incluye el programa y los
recursos de interfaz. No necesitas instalar Haskell, GHC ni Cabal.

La interfaz se muestra en tu navegador web habitual. StudyPlanner arranca
un servidor local solo en tu equipo (127.0.0.1). No es una aplicacion
nativa con ventana propia ni utiliza WebView2.

INICIO
------
Haz doble clic en:

  StudyPlanner.vbs

No abras la terminal. El lanzador inicia el programa en segundo plano
(sin ventana de consola) y abre el navegador en la direccion local.

Si StudyPlanner ya estaba en marcha, el lanzador reutiliza la instancia
existente y vuelve a abrir el navegador (no crea un segundo servidor).

DETENER
-------
Haz doble clic en:

  StopStudyPlanner.vbs

Tambien puedes cerrar StudyPlanner.exe desde el Administrador de tareas.

ACCESO DIRECTO
--------------
1. Abre PowerShell en esta carpeta (release\StudyPlanner).
2. Ejecuta:

     .\CreateDesktopShortcut.ps1

Se creara un acceso directo en tu Escritorio hacia StudyPlanner.vbs.

DATOS (IMPORTANTE)
------------------
Tus materias, actividades y demas informacion se guardan en:

  %LOCALAPPDATA%\StudyPlanner\data

Ejemplo tipico:

  C:\Users\<tu-usuario>\AppData\Local\StudyPlanner\data

No borres esa carpeta si quieres conservar tu informacion.
La carpeta "data" dentro de esta distribucion es solo una semilla vacia
para instalaciones nuevas; no contiene tus datos personales.

ACTUALIZAR SIN PERDER INFORMACION
---------------------------------
1. Cierra StudyPlanner (StopStudyPlanner.vbs).
2. Sustituye la carpeta de la aplicacion (esta carpeta release\StudyPlanner)
   por la nueva version, o copia encima StudyPlanner.exe, static\, y los
   archivos .vbs / README.
3. No toques %LOCALAPPDATA%\StudyPlanner\data.
4. Vuelve a iniciar con StudyPlanner.vbs.

Tus datos permanecen en LOCALAPPDATA y se reutilizan automaticamente.

REQUISITOS
----------
- Windows 10 o Windows 11.
- Navegador web (Microsoft Edge, Google Chrome, Mozilla Firefox, ...).
- Permiso para ejecutar scripts VBS y el ejecutable local.
- No necesitas instalar GHC ni Cabal para usar esta distribucion.

CONTENIDO TIPICO DE ESTA CARPETA
--------------------------------
  StudyPlanner.exe          Programa
  StudyPlanner.vbs          Inicio silencioso + abrir navegador
  StopStudyPlanner.vbs      Cierre
  CreateDesktopShortcut.ps1 Acceso directo al Escritorio
  README-USUARIO.txt        Esta guia
  static\css\style.css      Estilos de la interfaz
  data\                     Semilla vacia (no son tus datos)

SOPORTE
-------
Codigo fuente y documentacion:
https://github.com/alvahercar220901-design/StudyPlanner
