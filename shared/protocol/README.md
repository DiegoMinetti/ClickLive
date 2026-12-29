# WebSocket v1

Conectar a /ws en el mismo origen. Enviar texto JSON con v entero 1 y type. Hasta 2048 bytes antes de autorizar y 1 MiB por mensaje autorizado. Al abrir o reconectar, enviar {"v":1,"type":"state"}. Si llega auth, enviar auth con pin de tipo string. La sesión dura hasta cerrar o revocar el socket. Cinco intentos fallidos por IP bloquean nuevos intentos hasta que salga el más antiguo de la ventana de 60 segundos.

| type | Campos adicionales |
|---|---|
| start, stop, state, ping | Ninguno |
| bpm | value entero 20…300 |
| step | value ±1 o ±5 |
| meter | meter según test-fixtures/meters.json y dotted booleano |
| sound | value 0 digital, 1 woodblock, 2 rimshot |
| volume | value entero 0…100 |
| select, delete | id |
| save | id vacío para crear o existente para reemplazar, name de hasta 160 bytes UTF-8. Guarda la configuración actual. Hasta 500 canciones |
| reorder | id de origen y target con el id cuya posición ocupará. Conserva la selección y la reproducción |
| saveSet | id vacío para crear o existente para editar, name e ids ordenados de canciones compartidas. Activa el repertorio |
| chooseSet | id de repertorio o cadena vacía para mostrar toda la biblioteca |
| deleteSet | id del repertorio que se elimina. Conserva las canciones |
| import | archive con version 1 (solo songs) o 2 (songs, sets y active). Reemplaza la biblioteca solo en reposo y tras validar hasta 500 canciones con UUID únicos |
| move | id y value ±1 |

El anfitrión responde state con current, songs, playing, ready, beat y volume. Cada canción lleva id, name, bpm, meter, dotted y sound. Los cambios aceptados se difunden en orden. beat lleva beat desde 1, con 0 en reposo. error lleva message. ping recibe pong. No se conservan comandos al reconectar.

La respuesta state y los eventos beat pueden incluir activeBeats con la cantidad de clicks por compás que aplica el motor. El campo song opcional en save lleva una configuración completa cuyo id debe coincidir con el del comando. La edición de otra canción conserva la selección y la reproducción actuales. El tempo en /8 se expresa en corcheas por minuto incluso con dotted activo.

El protocolo WebSocket sigue en v1. Los campos opcionales sets y active en state contienen la lista de repertorios y el identificador del activo. Cada repertorio tiene id, name e ids, hasta 32 repertorios con referencias únicas y válidas a songs. move y reorder operan sobre el orden activo. Las copias v2 incluyen esos mismos campos. Las preferencias sin estos campos abren en la biblioteca completa.

En state, readOnly es un booleano opcional (ausente equivale a false). Si está activo, tras autenticar solo se permiten state y ping. El servidor rechaza cualquier otro comando remoto con error «Solo lectura». El ajuste se guarda en la computadora, se aplica a todas las sesiones remotas y no limita los controles locales. La biblioteca completa sigue incluida en state.

## Permisos individuales opcionales

Con gestión desactivada se conserva el flujo anterior. Con gestión activa se requiere HTTPS. El navegador genera 32 bytes aleatorios y conserva su credencial por origen. Envía token (64 caracteres hexadecimales en minúscula) en state inicial y auth si corresponde. El servidor aplica el PIN antes de registrar la sesión. El id público es el SHA-256 hexadecimal del texto UTF-8 de token. Solo el id se guarda en la computadora. Nunca registrar token ni PIN.

- access informa id, role, edit y order al conectar y al cambiar permisos. pending y blocked quedan fuera de las difusiones. Los demás reciben state a continuación. El cliente descarta el estado previo al recibir access.
- devices contiene devices con id, role, online, edit y order. Solo se envía a administradores con escritura. La lista se actualiza al conectar, desconectar o reasignar.
- assign recibe id público completo de otro dispositivo conocido y role. Admite pending, blocked, viewer, musician, director y admin. Los booleanos opcionales edit y order se aplican al director y por defecto valen true. La asignación se persiste antes de aplicarse a todas las sesiones de ese id. pending elimina la asignación persistente.
- viewer y musician pueden consultar state y mantener la conexión. La exportación local usa los datos ya recibidos. director agrega start, stop, bpm, step, meter, sound, volume, select y chooseSet. save exige edit, move y reorder exigen order y saveSet exige ambos. Solo admin puede borrar, importar y asignar. La solo lectura global prevalece sobre todos los roles.

## Historial y papelera

Solo se admiten estos comandos remotos con gestión individual, rol admin y sin solo lectura global. Se mantienen v1 y el formato de las copias v2.

- history devuelve un mensaje history con entries en orden descendente, hasta 50 filas. Cada fila contiene id de operación, time en segundos Unix, author, title, trash y done. La papelera filtra trash verdadero y done falso. Los datos para revertir se conservan únicamente en el anfitrión.
- undo requiere id de operación. Se usa tanto para deshacer como para restaurar, con el transporte detenido. El servidor verifica permisos, estado posterior del elemento y validez de la biblioteca resultante antes de guardar. Ante conflicto, operación consumida o fallo de escritura responde error. Si acepta, difunde state. Al recibir state con el historial abierto, el administrador vuelve a pedir history.

El registro se guarda junto a la biblioteca en settings.json. No se envía en state ni en las copias exportadas. El origen lo determina el anfitrión usando el código público de la sesión gestionada, «Control remoto» o «Computadora».

## Modo En vivo

- state añade live y hostOnly, booleanos opcionales que se interpretan como false si faltan. live protege la biblioteca para todos. hostOnly reserva los comandos a la computadora durante la sesión. Ambos se reinician al abrir la aplicación anfitriona.
- live recibe value entero 1 para activar o 0 para salir. Solo se admite con gestión individual desde admin o director con canLive. Este permiso de director se incluye en access, devices y assign, con valor inicial false. El control exclusivo se elige únicamente desde la computadora. No se admite cambiar de modo por duplicado ni quitar el control exclusivo a distancia.
- La activación requiere escribir la copia v2 previa. Se difunde state sin reconfigurar el transporte. Durante la protección se rechazan save, delete, saveSet, deleteSet, move, reorder, import y undo. Los operadores conservan los controles de reproducción, select y chooseSet salvo en control exclusivo o solo lectura.
- Sin gestión individual, las sesiones abiertas reciben state y beat en solo lectura. Los intentos nuevos reciben liveLocked sin biblioteca. El frontend vuelve a pedir state cada cuatro segundos hasta que vuelve a estar disponible la autenticación habitual. Con gestión individual sigue siendo necesaria la autorización de cada dispositivo.

### Propuestas v1

Con HTTPS y permisos administrados, musician, director y admin pueden enviar `propose` con `archive` v2 sin selección activa. Las referencias deben resolverse dentro del envío. El servidor valida los límites del archivo y de la biblioteca resultante, conserva el orden y omite coincidencias exactas por ID. Guarda en memoria hasta ocho lotes por sesión y uno por origen autorizado. Cada lote contiene la biblioteca previa y la combinación calculada por el anfitrión.

Solo admin recibe `inbox` con `proposals` de forma `{id,author,lines}`. El autor se identifica con el código público abreviado. El comando `review` toma el id del lote y value 0 para rechazar o 1 para aprobar. El servidor ignora cualquier archivo adjunto al comando de revisión. Para aprobar exige pausa, otro administrador o la computadora, permiso vigente del remitente y biblioteca previa intacta. En vivo bloquea ambas operaciones y la solo lectura global bloquea las escrituras remotas. El remitente conectado recibe `proposalResult` con status pending, approved o rejected. Los pendientes se eliminan al revocar sesiones o reiniciar el servidor.

### Invitaciones de repertorio v1

La app incluye `mobile: true` en el primer state y en auth. Esta marca solo declara compatibilidad y no concede permisos. En devices, mobile indica que hay al menos una sesión de la app conectada para ese código. El administrador envía `invite` con id del repertorio e ids de dispositivos distintos al propio. El servidor exige gestión por dispositivo, permisos de escritura globales, modo En vivo desactivado, repertorio vigente y destinatarios móviles conectados con rol musician, director o admin. Valida toda la selección antes de enviar.

Cada app seleccionada recibe `invitation` con id y muestra el repertorio del estado compartido actual. El emisor recibe `invited` al encolar las invitaciones. No hay confirmación de lectura ni almacenamiento en el servidor. La aceptación aplica las reglas de descarga personal y no envía comandos de edición.
