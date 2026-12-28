# ClickLive

Metrónomo nativo con control compartido desde el navegador. Versión de prueba. Antes de usar en eventos, completar la [validación de hardware y duración](docs/validacion.md).

## Descargas

[Windows x64 (.exe)](https://github.com/DiegoMinetti/ClickLive/releases/latest/download/ClickLive-Setup.exe) · [macOS 15 o posterior con Apple Silicon (.dmg)](https://github.com/DiegoMinetti/ClickLive/releases/latest/download/ClickLive-macOS-arm64.dmg) · [Todas las versiones](https://github.com/DiegoMinetti/ClickLive/releases)

Los instaladores de prueba pueden generar advertencias de seguridad. La aplicación para Mac tiene firma ad hoc y carece de notarización.

## Uso

1. Abrí ClickLive y elegí una salida y un canal. Bajá el volumen y usá **Probar** para verificar el destino.
2. En **Configuración**, definí un PIN para proteger el control remoto. Un campo vacío lo desactiva. Inicialmente está desactivado.
3. Conectá los celulares a la misma LAN y escaneá el QR o escribí la URL indicada. Con 127.0.0.1 solo hay acceso local. Si cambiaste de red, reiniciá la aplicación.
4. Tocá el número grande para editar BPM, usá los pasos o marcá el tempo. Elegí el compás y pulsá **Iniciar**. En /8 el número grande y Tap cuentan corcheas. En 6/8, 9/8 y 12/8 podés elegir negra con puntillo desde el engranaje de **Configuración** para escuchar un click cada tres corcheas. Los cambios de compás y figura entran al siguiente primer tiempo.
5. Usá **Nueva** para guardar una configuración o el lápiz / **Editar** para cambiar una canción sin cargarla. Al pulsar **Guardar**, se guarda de inmediato. El nombre carga la canción y detiene el click. Los cambios del panel principal persisten como última configuración. Para sobrescribir una canción abrí su editor y guardá los cambios.

Minimizar la aplicación o cerrar los navegadores mantiene el audio. Evitá suspender la computadora. Si perdés la salida, verificá el dispositivo antes de reconectar.

[Captura del control en Chrome emulado](docs/control.png) · [Motor](shared/audio/README.md) · [Protocolo](shared/protocol/README.md)

## Windows · Dante y ASIO

Con Dante Virtual Soundcard en modo ASIO e iniciado, pulsá **Reconectar** y elegí **ASIO · Dante Virtual Soundcard** en Salida. El nombre depende del controlador x64 instalado. Para transmitir por TX 8 elegí **Canal 8**. Bajá el volumen, aislá la salida del PA y usá **Probar**. El estado **Motor activo** confirma pedidos de audio del controlador. Verificá el destino en Dante Controller y el medidor de la consola.

ClickLive usa la frecuencia y el tamaño de búfer preferido del controlador ASIO. Si está ocupado, cerrá la otra aplicación de audio cuando sea seguro y pulsá **Reconectar**. Las salidas WASAPI siguen disponibles. Una salida guardada se conserva hasta que elijas otra. Si el controlador se pierde o cambia de frecuencia, reconectá y reiniciá el click manualmente.

## Escenario y navegación

Activá **Escenario** en cada pantalla que quieras simplificar. Cada dispositivo elige su propia vista. El tempo, la canción y la reproducción siguen sincronizados. Usá **Salir** para volver al panel normal. En computadora también funciona Esc.

**Anterior** y **Siguiente** muestran el nombre de destino. Cargar otra canción detiene el click y deja el nuevo tempo listo para iniciar. Los extremos de la lista no se conectan entre sí. Si todavía no seleccionaste una canción, Siguiente carga la primera.

Arrastrá la manija izquierda de una canción y soltala sobre la fila cuya posición querés ocupar. Se conserva la canción activa aunque esté sonando. La navegación sigue el orden del repertorio activo, incluso al buscar.

[Escenario en macOS](docs/escenario-mac.png) · [Escenario en Chrome emulado](docs/escenario-movil.png)

## Repertorios para eventos

Elegí **Todas las canciones** para ver la biblioteca. Con **+ Repertorio** creá un evento y seleccioná las canciones en el orden deseado. Al guardar, el evento se activa en todos los dispositivos. Podés cambiarlo con el selector sin interrumpir el click. La canción cargada se mantiene hasta que elijas otra. Si no figura en el evento, **Siguiente** carga la primera.

- Cada repertorio guarda referencias a las canciones compartidas. Al editar una canción cambian todos los eventos donde se usa. Una canción nueva se agrega también al evento activo.
- Arrastrar una canción dentro de un evento cambia solo el orden de ese evento. Arrastrarla en **Todas las canciones** cambia el orden de la biblioteca.
- En **Editar repertorio** podés cambiar el nombre, marcar o desmarcar canciones y eliminar el evento sin perder los originales. Eliminar desde el editor de la canción sí la quita de la biblioteca y de todos los eventos.
- Se admiten hasta 32 repertorios y 500 canciones, con una aparición por canción en cada evento.

## Atajos

Funcionan en la ventana activa y en el navegador de escritorio con puntero preciso. En celulares táctiles no se muestran ni se activan los atajos del metrónomo. No se aplican al escribir en campos de texto ni al editar en un diálogo.

| Tecla | Acción |
|---|---|
| Espacio | Iniciar o detener |
| ↑ / ↓ | Subir o bajar 1 BPM |
| Mayús + ↑ / ↓ | Subir o bajar 5 BPM |
| ← / → | Cargar la anterior o siguiente en pausa |
| T | Tap tempo |
| E | Entrar o salir del modo escenario |
| Esc | Salir del modo escenario |

## Copias de canciones

- En **macOS y Windows**, usá el icono de bandeja junto a Nueva. En el **celular** tocá el engranaje de **Configuración** arriba a la derecha. [Ver pantalla](docs/configuracion.png)
- **Exportar** descarga o guarda la biblioteca completa y los repertorios en JSON v2, incluidos nombre, identificador, BPM, compás, figura y sonido. No incluye PIN, claves, preferencias de red ni salidas de audio. Guardá una copia en otro dispositivo si querés protegerte ante la pérdida de la computadora.
- **Importar** requiere detener el click y confirmar el reemplazo de la lista completa. No fusiona canciones. Los archivos v1 solo contienen canciones. Importarlos reemplaza también los repertorios, por lo que conviene exportar primero una copia v2. Para transferir el repertorio entre equipos usá el JSON exportado, no settings.json.
- El anfitrión conserva la última lista no vacía anterior a una modificación en settings.json.songs.json y la anterior a una importación en settings.json.before-import.json, junto a settings.json. Usá el menú de la computadora para restaurar. Cada archivo conserva una versión. No equivalen a un historial permanente.

## Red y privacidad

ClickLive escucha en una dirección IPv4 privada. Windows prioriza las interfaces con puerta de enlace IPv4. El puerto preferido es 8080. Si Windows lo rechaza o está ocupado, ClickLive solicita al sistema uno libre sobre la misma IP y muestra la dirección efectiva en el QR. El puerto alternativo puede cambiar al reiniciar. Si no hay una IP privada, conectá el equipo a la red local y reiniciá la aplicación. Revisá que corresponda a la LAN de los músicos, especialmente con VPN o varias interfaces. Permití conexiones entrantes para ClickLive únicamente desde la subred de confianza en el firewall y habilitá el acceso a la red local en macOS. Desactivá el aislamiento entre clientes del punto de acceso si impide la conexión. No redirijas el puerto del router.

HTTP transmite en claro el PIN y los comandos. Usalo solo en una LAN confiable. En redes compartidas habilitá HTTPS con rutas absolutas a la cadena PEM y a su clave PEM sin contraseña. El certificado debe incluir la IP en SAN y ser confiable en cada celular. Reiniciá tras cambiar puerto o TLS. La PWA y el bloqueo de pantalla dependen del navegador y del contexto seguro. Al actualizar, cerrá todas las pestañas y volvé a abrir. La caché se limita a la interfaz. Sin conexión no hay control remoto.

El PIN se guarda en texto claro en el JSON local del usuario. No reutilices contraseñas ni compartas ese archivo. Revocar cierra las sesiones. Sin PIN los navegadores vuelven a entrar automáticamente. Para excluir a alguien cambiá el PIN.

Las preferencias y canciones se guardan mediante reemplazo atómico en la carpeta ClickLive de Application Support del usuario en macOS o %LOCALAPPDATA% en Windows, archivo settings.json v1. Hacé las copias de seguridad con la aplicación cerrada.

## Compilar desde la raíz

Para desarrollo se necesita Node 24 o superior. La primera descarga de dependencias requiere acceso a los registros. La distribución incluye el frontend y funciona offline.

```sh
npm ci --prefix web
npm run build --prefix web
```

### macOS 15 o posterior

Swift 6 con Xcode en Apple Silicon. Vapor aporta HTTP y WebSocket y usa NIOSSL para TLS. Core Image genera el QR. La sincronización atómica requiere macOS 15.

```sh
(cd macos && swift test)
./macos/package.sh
open dist/ClickLive-0.4.6.dmg
```

Para uso local el script firma ad hoc. Para distribución externa, usá SIGN_IDENTITY con una identidad Developer ID Application, verificá el runtime reforzado y firmá el DMG. Enviá el DMG mediante xcrun notarytool submit con un perfil de llavero configurado y --wait. Tras la aceptación ejecutá xcrun stapler staple y validate sobre el DMG. Verificá Gatekeeper en otro Mac.

### Windows x64

SDK .NET 10 e Inno Setup 6 para generar el instalador. NAudio conecta con ASIO y WASAPI y QRCoder genera el QR localmente. Desde PowerShell en Windows:

```powershell
dotnet publish windows -c Release -r win-x64 --self-contained true -o dist/windows
$p = Start-Process dist/windows/ClickLive.exe -ArgumentList '--test' -Wait -PassThru
if ($p.ExitCode) { throw "Fallaron las pruebas" }
& "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe" windows/setup.iss
dist/windows/ClickLive.exe
```

Las pruebas de integración usan el puerto local 18438 y ws como cliente de prueba para controlar Origin. GitHub Actions compila y prueba Windows y macOS por separado. Los cambios en web o shared activan ambas plataformas. Cada flujo admite ejecución manual y publica su propio paquete. No se requiere Node ni SDK en las computadoras de los músicos.

Cada push a `main` compila y prueba ambas plataformas. Si las dos pasan, GitHub Actions crea la etiqueta y publica los instaladores juntos en Releases. La versión empieza en `v0.4.6` y suma uno por ejecución del flujo de publicación. Si falla una compilación, puede quedar un salto en la numeración. Los enlaces de descarga se mantienen.

El DMG contiene la aplicación firmada. Copiala a Aplicaciones antes de abrirla. El script evita dejar un .app suelto en el repositorio porque las carpetas sincronizadas pueden adjuntar metadatos de Finder que invalidan la verificación estricta.
