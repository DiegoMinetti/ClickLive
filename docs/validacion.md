# Validación previa a eventos

## Evidencia local

- Apple Silicon. El motor AVAudioEngine abrió la salida integrada en silencio a 48 kHz. Core Audio enumeró también una salida virtual. No se verificó por escucha.
- Swift XCTest. Renderizado offline a 137 BPM con posiciones calculadas por número de muestra, acentos, ocho compases, cambio de tempo, límite de compás, parada y reinicio. Persistencia JSON y selección detenida.
- Vapor en loopback. Diez sockets, PIN, rechazo de BPM inválido, cambios de estado, canciones y reconexión. Chrome de escritorio emulado a 375 × 812 permitió entrar, cambiar el tempo y compás y guardar una canción.
- Windows x64. Compilación cruzada self-contained. Se ejecutaron en macOS las comprobaciones portables de audio y persistencia de C# con .NET 10 en un proyecto temporal. Falta ejecutar el binario Windows.
- El workflow está preparado. No se ejecutó GitHub Actions desde este repositorio local.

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
