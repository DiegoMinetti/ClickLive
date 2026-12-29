# Validación previa a eventos

## Evidencia local

- Apple Silicon. El motor AVAudioEngine abrió la salida integrada en silencio a 48 kHz. Core Audio enumeró también una salida virtual. No se verificó por escucha.
- Swift XCTest. Renderizado offline a 137 BPM con posiciones calculadas por número de muestra, acentos, ocho compases, cambio de tempo, límite de compás, parada y reinicio. Persistencia JSON y selección detenida.
- Vapor en loopback. Diez sockets, PIN, rechazo de BPM inválido, cambios de estado, canciones y reconexión. Chrome de escritorio emulado a 375 × 812 permitió entrar, cambiar el tempo y compás y guardar una canción.
- Windows x64. Compilación cruzada self-contained. Se ejecutaron en macOS las comprobaciones portables de audio y persistencia de C# con .NET 10 en un proyecto temporal. Falta ejecutar el binario Windows.
- El workflow está preparado. No se ejecutó GitHub Actions desde este repositorio local.

## Control remoto por HTTPS

- En macOS se probó en loopback la conexión WSS con la raíz local, tanto por IP como por nombre con resolución simulada. Se verificó por separado el registro y la resolución de un nombre temporal con Bonjour en lo0.
- En ambos sistemas falta validar desde celulares reales el QR, la confianza en la raíz exportada, el acceso por IP sin mDNS y el cambio de nombre ante conflictos. Con dos placas conectadas, comprobar que el anuncio y el servidor correspondan a la elegida. Cambiar de IP, reiniciar y verificar que la misma raíz siga siendo válida. Comprobar que HTTPS no acepte HTTP y que el modo HTTP siga disponible tras reiniciar.

## Pendiente

Registrar fecha, versión, sistema, interfaz, frecuencia, buffer, canal, conexiones y resultado en cada ensayo.

1. Instalar en máquinas limpias. Abrir, comprobar QR e IP, minimizar, cancelar cierre durante reproducción, salir y abrir de nuevo en reposo. Verificar WPF, WASAPI, SwiftUI e instaladores.
2. Con el monitoreo de sala desconectado, probar salida integrada, auriculares, USB, virtual y Dante Virtual Soundcard si está disponible. Verificar cada canal por separado a bajo volumen, a 44,1 y 48 kHz cuando corresponda. Desconectar durante reproducción y comprobar silencio en todas las demás salidas. Requerir reconexión explícita.
3. Con iPhone, iPad y Android reales probar HTTP y HTTPS confiable, instalación y actualización PWA, bloqueo de pantalla, PIN y revocación. Interrumpir Wi-Fi, confirmar continuidad local y controles remotos inactivos, reconectar sin repetir acciones.
4. Reproducir de forma continua al menos ocho horas por plataforma con una interfaz destinada al evento. Registrar la salida con loopback usando el mismo reloj, marcar el primer pulso y comparar los demás contra las posiciones esperadas a tempo fijo. Controlar cortes, duplicados, deriva, memoria y CPU. Repetir los tramos de cambios de tempo, de compás y de red con varios mandos. Conservar resultados y resolver cualquier fallo antes de declarar aptitud para vivo.

## Actualización 0.2.0

- Seis pruebas XCTest aprobadas. Se verificó la secuencia 4/4 → 3/4 → 6/8 con puntillo manteniendo una sola generación de transporte. A 48 kHz y 120 corcheas/min, el render dio ataques cada 24.000 muestras en corcheas y cada 72.000 muestras con puntillo en 6/8, 9/8 y 12/8.
- Se comprobó en C# offline la transición a puntillo en los tres compases. Se volvió a publicar win-x64 y se verificó la integridad del ZIP.
- Se probó editar una canción distinta mientras la activa conserva reproducción y recuperar la configuración guardada en un archivo temporal. Chrome con pantalla móvil emulada creó y editó una canción contra Vapor. No se cambió la biblioteca del usuario.
- Pendiente comprobar la interacción nativa en ambos sistemas, con salidas físicas, y el apagado y encendido reales.

## Actualización 0.3.0

- Siete pruebas XCTest aprobadas. La suite cubre orden y selección durante reproducción, bloqueo de importación en marcha, recuperación desde copia previa, importación de 60 canciones, rechazo de duplicados y sincronización entre diez clientes.
- Chrome de escritorio en una ventana emulada de 390 × 844 verificó el intercambio de JSON, navegación en escenario y arrastre con puntero. Se contrastó el orden exportado con el esperado. Las capturas usan datos de ejemplo. Se renderizaron las vistas SwiftUI de escritorio y escenario fuera de pantalla.
- En macOS se ejecutó el modelo C# portable con pruebas de reordenamiento, validación e importación. Se publicó Windows x64, se verificó la integridad del ZIP y se compararon los archivos web de cada paquete con la compilación. La firma ad hoc del .app dentro del DMG pasó la verificación estricta.
- Falta probar el arrastre con dedos en iOS y Android, el flujo de archivos y gestos nativos en macOS y Windows, y la matriz de hardware y duración.

## Actualización 0.4.0

- Se leyó el archivo local existente con el nuevo modelo sin modificarlo. Ocho pruebas XCTest pasaron, incluida la creación de dos eventos con referencias comunes, orden independiente, edición, restauración, persistencia y borrado sin perder canciones.
- Se probaron mensajes de repertorios con diez conexiones locales. En Chrome emulado se importó una lista v1, se creó un evento seleccionado en orden inverso, se usaron las flechas, Mayús + ↑, E y Esc y se comprobó la carga del logo.
- El modelo C# portable pasó las pruebas de referencias, edición, eliminación y restauración de eventos. Pendiente comprobar los atajos y los iconos en las interfaces nativas en ejecución.

## Actualización 0.4.1

- Ocho pruebas XCTest aprobadas. En Chrome móvil emulado se verificaron el acceso a Configuración, la ausencia del panel de atajos y del atajo E táctil, los cambios de sonido, figura y volumen, las copias JSON y la navegación con Volver y Atrás. Sin desbordamiento horizontal a 320 y 390 píxeles.

## Windows 0.4.2

La compilación cruzada valida el XAML y el código de enlace. El comando de pruebas de Windows crea una ventana con datos de ejemplo, sin abrir dispositivos, verifica los controles, la búsqueda y la navegación en escenario y guarda dist/ClickLive-WPF.png para compararla con macOS en el artefacto de CI. El QR de esa captura usa una IP de ejemplo. Falta ejecutar y revisar esa prueba en Windows. Validar también el escalado de pantalla a 100 %, 125 % y 150 %, las listas desplegables y el acceso remoto desde la LAN.

## macOS 0.4.4 · Dante Virtual Soundcard

- ClickLive usa AUHAL con el dispositivo elegido y su frecuencia actual. La prueba automática comprueba que sólo el canal 8 recibe señal en formatos 8×1, 4×2 y 1×8 y que una distribución incompleta queda en silencio.
- La salida integrada abrió a 48 kHz. En la prueba local por consola ni AUHAL ni el motor anterior recibieron callbacks. Quedan pendientes la escucha y la validación con DVS real.
- Fuera del show, aislá la salida del PA, bajá el volumen y verificá la suscripción del transmisor 8 en Dante Controller. Elegí Dante Virtual Soundcard, canal 8, Reconectar y Probar. Comprobá señal sólo en el receptor asignado. Luego iniciá el metrónomo durante diez segundos y verificá que el pulso avance. Si falla, copiá el aviso completo.

## Windows 0.4.5 · ASIO

Prueba offline con ocho búferes nativos simulados. AudioChecks verifica señal exclusiva por TX 8, silencio al inhibir el render y ausencia de asignaciones administradas durante 100 renders por formato. Se probaron Float32LSB, Int16LSB, Int24LSB, Int32LSB e Int32LSB24.

Pendiente en Windows x64 con hardware. Verificar apertura de DVS, frecuencia informada, medidor TX 8 y ausencia de señal en canales vecinos. Probar reinicio de ClickLive, pérdida del controlador, reconexión explícita, cambio de frecuencia, controlador ocupado y selección manual de WASAPI. Verificar que no se inicie la reproducción al reconectar.

### Permisos por dispositivo

- Con gestión apagada, verificar el control habitual con y sin PIN. Encender gestión con HTTPS, guardar y comprobar que una solicitud nueva no reciba canciones antes de ser aprobada.
- Comparar los códigos en dos celulares. Asignar Administrador al primero desde la computadora y Director al segundo desde el primero. Verificar el contador, el acceso desde Configuración y la ausencia de controles administrativos en el segundo celular.
- Con el click activo, quitar Editar, mover canciones y verificar selección y continuidad del audio. Quitar Ordenar y comprobar que desaparezcan las manijas. Cambiar a Músico y luego a Espectador. Verificar que solo el primero tenga Exportar.
- Bloquear durante la reproducción. Comprobar que se retire la lista en todas las pestañas y siga bloqueado al reiniciar. Probar otro navegador y verificar que empiece pendiente. Recuperar el control desde la computadora y probar solo lectura global.

### Historial y papelera

- Editar dos canciones desde equipos distintos y deshacer solo la primera. Verificar el origen, el tempo y que se conserve la segunda edición. Intentar deshacer la misma operación desde dos administradores.
- Borrar una canción que ocupe posiciones distintas en dos repertorios. Reiniciar y recuperarla desde la papelera. Confirmar orden y contenido. Repetir con un repertorio eliminado.
- Deshacer una creación y recuperar el elemento de la papelera. Verificar que una edición posterior incompatible impida restaurar y que una importación se deshaga como una unidad.
- Durante la reproducción, comprobar que se pueda consultar el historial sin restaurar. Confirmar que un director y un dispositivo en solo lectura no puedan usar history ni undo. Verificar que la pantalla principal conserve su distribución.

### Modo En vivo

- Con el click sonando y varias pantallas conectadas, activar y salir desde la computadora y un administrador móvil. Verificar con audio real que no se corte, reinicie ni desplace el pulso. Alternar Escenario de forma independiente.
- Verificar que un director sin En vivo pueda elegir tema y tempo pero no quitar la protección. Otorgar y revocar el permiso durante la sesión. Confirmar que no se puedan guardar ediciones abiertas previamente, reordenar, importar ni restaurar aunque el click esté detenido.
- Reservar el control a la computadora. Confirmar que un administrador remoto pueda seguir el pulso sin iniciar, detener ni salir del modo. Sin gestión individual, conectar una pantalla antes y otra después de entrar. La primera sigue el click y la segunda espera hasta salir.
- En una biblioteca de prueba, activar con un repertorio elegido. Salir, modificar el repertorio y recuperar la copia previa desde el menú de copias. Verificar orden, contenido y repertorio activo. Reiniciar y comprobar que la protección no persista.

### Ensayo personal en iOS y Android

- Con la computadora apagada y el teléfono en modo avión, abrir la app. Confirmar el indicador Personal y la ausencia de solicitudes de red, PIN o micrófono.
- Crear dos canciones y un repertorio, cambiar el orden y cerrar la aplicación. Abrirla, verificar selección, volumen, figura, BPM y orden. El click debe estar detenido.
- Probar los tres sonidos, los cambios de tempo y la figura de negra con puntillo en 6/8, 9/8 y 12/8. Comprobar duración y acento con grabación de referencia en cada dispositivo físico.
- Con volumen bajo, probar altavoz, auriculares por cable o USB y Bluetooth. Desconectar durante el click. Comprobar que se detenga sin continuar por otra salida y que pida selección explícita. Medir la latencia por separado.
- Bloquear la pantalla, recibir una llamada y abrir otra aplicación. Verificar que al volver no se reanude el click. Durante la reproducción en primer plano, verificar que la pantalla se mantenga encendida.
- Exportar JSON desde el teléfono e importarlo en una biblioteca de escritorio de prueba. Comprobar el camino inverso, cancelar una importación y verificar que un archivo inválido no sobrescriba la biblioteca.

## Envío desde la app

- En iOS y Android físicos, conectar por HTTPS a Mac y Windows, con PIN y permisos. Verificar que se detenga el motor personal y que la conexión no envíe canciones. Comprobar rechazo de certificados sin confianza.
- Marcar un tema y dos repertorios con referencias compartidas. Dejar otro tema privado. Revisar desde la computadora y un administrador móvil, rechazar, reenviar, aprobar y deshacer. Verificar orden, referencias, historial y selección.
- Probar pérdida de red, reconexión, bloqueo del remitente, En vivo, solo lectura, autoaprobación y cambio concurrente. Confirmar que no haya envíos automáticos y que volver a Personal no modifique el transporte compartido.
- En Guardar en Personal, descargar dos repertorios con canciones en común y una versión local distinta. Cancelar primero y luego confirmar. Repetir la descarga, reiniciar sin red y verificar las dos versiones, el orden y la ausencia de duplicados.
- Desde PC, Mac y un administrador remoto, invitar a dos celulares y dejar un tercero sin marcar. Comprobar los códigos, descartar en uno y guardar en otro. Repetir con un músico bloqueado, En vivo y solo lectura. Verificar que no se interrumpa la reproducción y que al desconectar desaparezcan los avisos pendientes.

## QR y PWA

- En iOS y Android físicos, permitir y denegar cámara. Cancelar, escanear un código ajeno, probar HTTP y confirmar el QR HTTPS del anfitrión por nombre y por IP. Comprobar que no se comparta la biblioteca al conectar y que la cámara se libere al salir.
- Instalar en Safari y Chrome con certificado de confianza. Abrir el icono con el servidor en línea, comprobar el aviso de disponibilidad en Configuración y cerrar la app. Apagar el servidor, pasar a modo avión, abrir, crear y ordenar temas y repertorios, cerrar y volver a abrir. Verificar que persistan y exportar JSON.
- Reconectar desde Configuración y comprobar que la biblioteca del equipo y la personal permanezcan separadas. Verificar que el click personal se detenga antes de conectar y que el navegador quede en silencio en modo compartido.

- En Personal, sin red y con volumen bajo, probar Inicio, Detener, tempo, acento, figura, tres sonidos y volumen. Verificar pausa al ocultar la app, cambiar de canción o perder una salida. Comprobar por separado qué cambios de ruta informa cada navegador.
- Probar actualización con otra pestaña abierta, luego cerrarla y aplicar desde Configuración. Verificar que se conserven las listas, que se reconecte al recuperar la red en modo compartido y que Personal nunca conecte automáticamente mientras suena.
