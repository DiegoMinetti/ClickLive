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
