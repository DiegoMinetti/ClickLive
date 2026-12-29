# ClickLive

- Mantené una aplicación por plataforma y un único frontend en español.
- El anfitrión serializa los comandos y controla el único transporte. En el navegador solo generá audio en modo Personal de la PWA. Detenelo antes de conectar al anfitrión.
- En el callback usá el reloj de muestras. Evitá bloqueos, asignaciones, archivos, red y cambios de dispositivo.
- Ante pérdida de salida, detené el transporte y pedí selección explícita. Nunca uses la salida predeterminada como sustituto.
- Mantené la paridad de ambos servidores, mensajes v1 y pruebas de shared/. No registres PIN ni claves.
- Antes de empaquetar, compilá web y corré las pruebas del README. Separá resultados offline de verificaciones con hardware.
- No agregues funciones del ROADMAP ni dependencias sin una necesidad concreta.
- Si el sandbox de la sesión bloquea un comando (compilar Swift, `hdiutil`, `xcodebuild`, escribir en `.git` o `.vscode`), ejecutalo en Terminal.app con Computer Use: redirigí la salida a un archivo en `/tmp` y leelo con las herramientas de archivo. Si Computer Use no está disponible, prepará una tarjeta de terminal para que lo corra el usuario.
