# ClickLive

Metrónomo nativo con control compartido desde el navegador. Versión de prueba. Antes de usar en eventos, completar la [validación de hardware y duración](docs/validacion.md).

## Descargas

[Windows x64 (.exe)](https://github.com/DiegoMinetti/ClickLive/releases/latest/download/ClickLive-Setup.exe) · [macOS 15 o posterior con Apple Silicon (.dmg)](https://github.com/DiegoMinetti/ClickLive/releases/latest/download/ClickLive-macOS-arm64.dmg) · [Todas las versiones](https://github.com/DiegoMinetti/ClickLive/releases)

Los instaladores de prueba pueden generar advertencias de seguridad. La aplicación para Mac tiene firma ad hoc y carece de notarización.

## Ensayo personal sin computadora

Las [apps móviles de prueba para iOS y Android](mobile/README.md) incluyen metrónomo nativo, canciones y repertorios sin conexión. **Personal** identifica la biblioteca del teléfono. Para controlar la computadora, abrí **Configuración → Conectar a ClickLive** y tocá **Escanear QR** o ingresá la dirección HTTPS. La biblioteca personal queda separada y el click local se detiene.

Con [permisos por dispositivo](#permisos-por-dispositivo), músicos, directores y administradores pueden abrir **Enviar desde Personal** y elegir canciones y repertorios. Confirmá el envío. En la computadora u otro dispositivo administrador, abrí **Configuración → Propuestas** para revisar y aprobar o rechazar el conjunto. [Detalles y límites](mobile/README.md#enviar-a-la-computadora).

## Uso

1. Abrí ClickLive y elegí una salida y un canal. Bajá el volumen y usá **Probar** para verificar el destino.
2. En **Configuración**, definí un PIN para proteger el control remoto. Un campo vacío lo desactiva. Inicialmente está desactivado.
3. Para entrar por HTTPS, [instalá la raíz local](#https-local) en cada celular. Si tenés varias redes, en **Configuración → Red del control remoto** elegí la interfaz y la IPv4 privada, guardá y reiniciá ClickLive. Conectá los celulares a la misma LAN y escaneá el QR o escribí la URL indicada. Con 127.0.0.1 solo hay acceso local. Si cambiaste de red, reiniciá la aplicación.
4. Tocá el número grande para editar BPM, usá los pasos o marcá el tempo. Elegí el compás y pulsá **Iniciar**. En /8 el número grande y Tap cuentan corcheas. En 6/8, 9/8 y 12/8 podés elegir negra con puntillo desde el engranaje de **Configuración** para escuchar un click cada tres corcheas. Los cambios de compás y figura entran al siguiente primer tiempo.
5. Usá **Nueva** para guardar una configuración o el lápiz / **Editar** para cambiar una canción sin cargarla. Al pulsar **Guardar**, se guarda de inmediato. El nombre carga la canción y detiene el click. Los cambios del panel principal persisten como última configuración. Para sobrescribir una canción abrí su editor y guardá los cambios.

Minimizar la aplicación o cerrar los navegadores mantiene el audio. Evitá suspender la computadora. Si perdés la salida, verificá el dispositivo antes de reconectar.

[Captura del control en Chrome emulado](docs/control.png) · [Motor](shared/audio/README.md) · [Protocolo](shared/protocol/README.md)

## Windows · Dante y ASIO

Con Dante Virtual Soundcard en modo ASIO e iniciado, pulsá **Reconectar** y elegí **ASIO · Dante Virtual Soundcard** en Salida. El nombre depende del controlador x64 instalado. Para transmitir por TX 8 elegí **Canal 8**. Bajá el volumen, aislá la salida del PA y usá **Probar**. El estado **Motor activo** confirma pedidos de audio del controlador. Verificá el destino en Dante Controller y el medidor de la consola.

ClickLive usa la frecuencia y el tamaño de búfer preferido del controlador ASIO. Si está ocupado, cerrá la otra aplicación de audio cuando sea seguro y pulsá **Reconectar**. Las salidas WASAPI siguen disponibles. Una salida guardada se conserva hasta que elijas otra. Si el controlador se pierde o cambia de frecuencia, reconectá y reiniciá el click manualmente.

## Solo lectura para celulares y navegadores

En la computadora, activá **Configuración → Controles remotos en solo lectura** y guardá. Los controles remotos se reconectan y pueden volver a pedir el PIN. Muestran el pulso, el tempo, la canción y la lista activa. Cada pantalla puede entrar y salir de Escenario. Solo la computadora puede controlar el click o modificar la biblioteca.

La opción viene desactivada. Se aplica a todos los navegadores y permite leer la biblioteca completa. Si también activás los permisos individuales, la solo lectura global tiene prioridad incluso para administradores remotos.

Para ensayar sin conexión con canciones de la computadora, elegí [Guardar en Personal](mobile/README.md#guardar-en-personal) en Configuración de la app. Seleccioná el repertorio y confirmá la descarga. Tus versiones anteriores quedan disponibles.

Para invitar a varios músicos, abrí **Configuración → Compartir repertorio** en la computadora o en un control administrador. Elegí el repertorio y marcá los códigos de los celulares conectados. **Enviar invitación** muestra un aviso en el engranaje de cada destinatario. [Cómo recibir una invitación](mobile/README.md#recibir-un-repertorio).

## Permisos por dispositivo

1. En la computadora, configurá [HTTPS local](#https-local). Activá **Configuración → Permisos por dispositivo · HTTPS** y guardá. Si cambiaste el modo de conexión, reiniciá ClickLive. El PIN sigue funcionando si lo configuraste.
2. Abrí el control en el celular. En la computadora volvé a Configuración, buscá el código de diez caracteres que muestra el celular y elegí un rol. Comprobá el código con la persona antes de autorizarla. Los cambios de rol se guardan en el momento, incluso si después cancelás el diálogo.
3. Para administrar desde el celular, asignale **Administrador**. Abrí el engranaje y desplegá **Dispositivos y permisos**. El contador indica solicitudes pendientes. Cada administrador remoto puede gestionar a los demás, nunca su propio permiso. La computadora conserva el control.

| Rol | Acceso |
|---|---|
| Espectador | Sigue el pulso, la canción y la lista activa. Puede usar Escenario. |
| Músico | Puede enviar propuestas desde la app y exportar la biblioteca desde el navegador. |
| Director | Controla el click, elige canciones y repertorios y puede exportar. **Editar** permite crear y modificar canciones. **Ordenar** permite moverlas. Crear o editar repertorios requiere ambos permisos. **En vivo** permite activar y quitar la protección. |
| Administrador | También puede eliminar, importar y administrar accesos. |

**Pendiente** retira la autorización. **Bloqueado** mantiene el bloqueo al reconectar. En ambos casos el navegador deja de recibir la biblioteca y el pulso. Los permisos de los demás equipos y el click siguen igual. El punto lleno indica conexión y el vacío indica desconexión. Cerrar sesiones permite que los navegadores vuelvan a conectarse con su rol anterior.

La identificación corresponde a una instalación de la app o un navegador y una dirección HTTPS, incluido el puerto. Usá siempre la misma URL. Otro navegador, borrar sus datos o cambiar de IP a nombre local puede generar una solicitud nueva. El bloqueo afecta a esa credencial. Un navegador nuevo también necesita aprobación. La biblioteca se envía completa a todos los roles autorizados, aunque el botón Exportar esté oculto.

La gestión individual viene desactivada. **Si la desactivás, dejan de aplicarse los roles y bloqueos** y vuelve a regir el acceso común con PIN opcional y solo lectura global. Las asignaciones quedan guardadas para la próxima activación.

## Modo En vivo

En **Configuración → Activar modo En vivo**, confirmá para proteger la biblioteca de toda la sesión. Un indicador **En vivo** aparece en las pantallas conectadas. Entrar y salir conserva la canción, el tempo y el estado de reproducción. **Escenario** sigue siendo una vista personal que se puede usar con o sin protección.

- Con permisos por dispositivo, la computadora, los administradores y los directores pueden manejar el click, ajustar el tempo y elegir canciones y repertorios. Para que un director también pueda activar o quitar la protección, marcá **En vivo** junto a **Editar** y **Ordenar** en sus permisos. Viene desmarcado. Los dispositivos desconocidos necesitan autorización.
- Para reservar el control a la computadora, activá **Control solo desde esta computadora** al entrar desde Windows o Mac. Las pantallas remotas siguen el pulso y la lista sin controlar la sesión. Solo la computadora puede salir de este modo.
- Sin permisos individuales, el control queda en la computadora. Conectá las pantallas antes de activar En vivo. Las que ya están conectadas siguen en solo lectura y las que se conecten o reconecten después esperan hasta la salida. La opción global de solo lectura sigue teniendo prioridad.

Durante la presentación nadie puede crear, editar, borrar, reordenar, importar ni restaurar canciones o repertorios. Los cambios de tempo se aplican al click sin sobrescribir la canción guardada. Para volver a editar, usá **Configuración → Salir del modo En vivo**. La protección termina también al cerrar la aplicación anfitriona.

Antes de activar se guarda una copia de la biblioteca y los repertorios en `settings.json.before-live.json`. Si falla, En vivo queda desactivado. Cada activación reemplaza la copia anterior. Para recuperarla, salí del modo, detené el click y elegí **Restaurar copia previa al vivo** en el menú de copias de la computadora.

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

## Historial y papelera

Abrí **Configuración → Historial y papelera** en la computadora o en un celular con rol Administrador. En el celular se necesita gestión por dispositivo y la solo lectura global debe estar desactivada.

- **Historial** muestra los últimos 50 cambios guardados, incluidos los que se deshicieron. Buscá por nombre para ver las ediciones de una canción o repertorio. Cada fila indica fecha, hora y origen. Si no se gestionan dispositivos, los navegadores figuran como «Control remoto».
- **Papelera** reúne las canciones y repertorios eliminados que siguen en ese historial. **Restaurar** recupera la canción en la biblioteca y la reinserta en los repertorios que todavía existen, lo más cerca posible de su posición anterior. Para restaurar un repertorio primero recuperá las canciones que le falten.
- Con el click detenido, elegí **Deshacer** o **Restaurar** y confirmá. Deshacer una creación envía el elemento a la papelera. Deshacer una edición conserva los cambios de otras canciones. Si el elemento cambió de nuevo, deshacé primero la edición más reciente. Para revertir el orden debe coincidir la secuencia posterior al cambio. Una importación se revierte completa solo si la biblioteca y el repertorio activo siguen como quedaron al importar.

Los cambios del panel de tempo que no se guardan en una canción quedan fuera del historial. El historial se guarda en la computadora al modificar la biblioteca y se conserva al reiniciar. Las restauraciones también ocupan una entrada. Al salir del historial, una eliminación deja de estar disponible en la papelera. Exportá una copia si necesitás conservar el repertorio a largo plazo. Las copias JSON no incluyen el historial.

## Copias de canciones

- En **macOS y Windows**, usá el icono de bandeja junto a Nueva. En el **celular** tocá el engranaje de **Configuración** arriba a la derecha. [Ver pantalla](docs/configuracion.png)
- **Exportar** descarga o guarda la biblioteca completa y los repertorios en JSON v2, incluidos nombre, identificador, BPM, compás, figura y sonido. No incluye PIN, claves, preferencias de red ni salidas de audio. Guardá una copia en otro dispositivo si querés protegerte ante la pérdida de la computadora.
- **Importar** requiere detener el click y confirmar el reemplazo de la lista completa. No fusiona canciones. Los archivos v1 solo contienen canciones. Importarlos reemplaza también los repertorios, por lo que conviene exportar primero una copia v2. Para transferir el repertorio entre equipos usá el JSON exportado, no settings.json.
- El anfitrión conserva la última lista no vacía anterior a una modificación en settings.json.songs.json y la anterior a una importación en settings.json.before-import.json, junto a settings.json. Usá el menú de la computadora para restaurar. Cada archivo conserva una versión. No equivalen a un historial permanente.

## Red y privacidad

ClickLive escucha en una dirección IPv4 privada. La opción **Automática** conserva la selección inicial. Si elegís una interfaz e IP específicas y al iniciar ya no están disponibles (por ejemplo, por un cambio de IP), el servidor queda inactivo. Elegí una dirección actual o volvé a **Automática**, guardá y reiniciá. Esta opción solo afecta al control remoto, no al audio ni a Dante. En automático, Windows prioriza las interfaces con puerta de enlace IPv4. El puerto preferido es 8080. Si Windows lo rechaza o está ocupado, ClickLive solicita al sistema uno libre sobre la misma IP y muestra la dirección efectiva en el QR. El puerto alternativo puede cambiar al reiniciar. Si no hay una IP privada, conectá el equipo a la red local y reiniciá la aplicación. Revisá que corresponda a la LAN de los músicos, especialmente con VPN o varias interfaces. Permití conexiones entrantes para ClickLive únicamente desde la subred de confianza en el firewall y habilitá el acceso a la red local en macOS. Desactivá el aislamiento entre clientes del punto de acceso si impide la conexión. No redirijas el puerto del router.

### HTTPS local

En la computadora, abrí **Configuración → Conexión**, guardá y reiniciá ClickLive. Elegí un modo por vez. En instalaciones nuevas se usa **HTTPS automático**. Las configuraciones anteriores conservan HTTP o su certificado PEM.

- **HTTPS automático** crea una autoridad local exclusiva de ese usuario y computadora. Al iniciar, emite un certificado de servidor válido hasta 90 días para el nombre y la IP actuales. Reiniciá antes de ese plazo si la aplicación queda abierta de forma continua. La raíz dura 10 años. Si cambia la raíz, volvé a instalarla en los dispositivos.
- **HTTP sin cifrar** permite entrar sin instalar certificados. El PIN y los comandos viajan en claro. Usalo solo en una LAN confiable.
- **HTTPS con PEM** usa las rutas absolutas a la cadena y a la clave PEM sin contraseña. Se accede por IP, que debe estar incluida en el certificado como SAN y ser de confianza en cada celular.

**Primera conexión con HTTPS automático**

1. Tras iniciar HTTPS automático, volvé a **Configuración → Exportar certificado raíz**. Transferí el archivo público `ClickLive-CA.cer` directamente desde la computadora de confianza. Nunca compartas `local-ca.json` ni `local-ca.dpapi`, que contienen la clave de firma.
2. Instalá la raíz solo en dispositivos donde confíes en el administrador de esa computadora. Una raíz permite confiar en otros certificados firmados con su clave. En [iPhone y iPad](https://support.apple.com/es-es/102390), instalá el perfil y activá la confianza plena en Ajustes → General → Información → Ajustes de confianza de certificados. En [Android](https://support.google.com/pixelphone/answer/2844832?hl=es), buscá **Instalar un certificado → Certificado de CA** en Seguridad. Los menús y el soporte dependen del fabricante y del navegador. Eliminá la raíz cuando dejes de usarla.
3. Escaneá el QR o abrí la dirección que muestra ClickLive, por ejemplo `https://clicklive.local:8080`. Si aparece una advertencia, revisá la raíz, el nombre, la fecha y la IP antes de ingresar el PIN.

En automático y HTTP se anuncia el **Nombre local** por mDNS en la interfaz elegida. Si hay varios anfitriones, asignales nombres distintos, por ejemplo `clicklive-2.local`. Si el anuncio falla, el QR usa la IP. Si el celular o la red bloquean mDNS, escribí la URL por IP que aparece junto al QR. El cambio de IP o nombre no requiere reinstalar la misma raíz.

### Instalar la PWA

1. En la computadora elegí **Configuración → Conexión → HTTPS automático**, guardá y reiniciá. Completá la configuración de confianza de la raíz indicada arriba. El acceso HTTP por IP de red local no habilita la instalación sin conexión.
2. Abrí el QR de la computadora con la cámara del teléfono en Safari o Chrome. En Configuración elegí **Instalar ClickLive** si aparece. También podés usar **Compartir → Agregar a la pantalla de inicio** en iPhone o el menú de instalación de Android.
3. Abrí el icono desde la pantalla de inicio con la computadora todavía disponible. Entrá a Configuración y esperá **Personal listo para usar sin conexión**. Ahora podés cerrar el servidor, activar el modo avión y volver a abrir la PWA.
4. En Personal podés crear, editar y ordenar canciones y repertorios, configurar el click e importar y exportar copias JSON. Tocá **Iniciar** para escuchar el click sin red. Usá volumen bajo al probar. **Conectar a ClickLive** detiene el sonido local antes de volver al control de la computadora.

El click de la PWA requiere un navegador con AudioWorklet. Mantener Personal en primer plano evita pausas al bloquear la pantalla o cambiar de aplicación. Si el navegador informa un cambio de salida, se detiene. Elegí la salida en el navegador o el sistema y volvé a iniciar. Los avisos de cambio de dispositivo dependen del navegador. En modo compartido el único motor es el de la computadora.

**Reconexión y actualizaciones**

- Usá la dirección completa que figura junto al QR, con HTTPS y puerto. En el primer inicio la PWA abre Personal. Tras una conexión correcta recuerda el modo compartido. Si al abrir desde el icono el servidor no responde, vuelve a Personal. También podés elegir **Abrir Personal** sin esperar. Una sesión personal nunca cambia de modo por recuperar Wi-Fi.
- Si aparece “Reconectando”, revisá que la computadora esté en la misma red y que el dispositivo confíe en la raíz. Aceptar una advertencia del navegador puede mostrar la página sin habilitar la instalación ni la conexión de control. En Mac verificá el certificado de ClickLive en Acceso a Llaveros y autorizá SSL solo para una raíz de confianza. Cada dispositivo requiere su propia configuración.
- La PWA busca versiones al abrir, recuperar la red o volver al primer plano. Se descarga el conjunto de archivos antes de usarlo. Cerrá todas las ventanas de ClickLive y abrí de nuevo, o elegí **Actualizar ClickLive** en Configuración si hay una versión en espera. El botón está deshabilitado durante la reproducción. No hace falta borrar datos para actualizar.

La biblioteca web se guarda en el almacenamiento local del navegador, separado por dirección y puerto. Usá siempre el mismo nombre local. Borrar datos del sitio o una limpieza de almacenamiento puede eliminarla. Hacé copias periódicas. La caché del servicio incluye la interfaz, los iconos y el motor del click personal. Nunca copia automáticamente la biblioteca compartida, el PIN ni las sesiones.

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

En macOS las pruebas de integración usan los puertos locales 18438 y 18439 y ws como cliente de prueba para controlar Origin. GitHub Actions compila y prueba Windows y macOS por separado. Los cambios en web o shared activan ambas plataformas. Cada flujo admite ejecución manual y publica su propio paquete. No se requiere Node ni SDK en las computadoras de los músicos.

Cada push a `main` compila y prueba ambas plataformas. Si las dos pasan, GitHub Actions crea la etiqueta y publica los instaladores juntos en Releases. La versión empieza en `v0.4.6` y suma uno por ejecución del flujo de publicación. Si falla una compilación, puede quedar un salto en la numeración. Los enlaces de descarga se mantienen. Cada publicación sube los instaladores dos veces: con el número de versión en el nombre y con el nombre fijo que usan esos enlaces.

El DMG contiene la aplicación firmada. Copiala a Aplicaciones antes de abrirla. El script evita dejar un .app suelto en el repositorio porque las carpetas sincronizadas pueden adjuntar metadatos de Finder que invalidan la verificación estricta.
