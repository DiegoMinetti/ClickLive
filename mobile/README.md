# ClickLive personal

La app de iOS y Android abre el panel habitual con el indicador **Personal**. Funciona en modo avión. Usá **Nueva** para guardar una canción, **+ Repertorio** para elegir temas en orden y la manija de cada fila para reordenarlos. Elegir una canción detiene el click. La biblioteca se guarda en el almacenamiento privado de la app. Al volver a abrir se recuperan la selección, los repertorios, el tempo y el volumen, siempre en pausa.

En **Configuración → Copias de seguridad**, exportá un JSON v2 antes de desinstalar o reemplazar la biblioteca. Importar acepta archivos de ClickLive v1 y v2 de hasta 1 MiB, con hasta 500 canciones y 32 repertorios. Reemplaza la biblioteca personal completa previa confirmación. No hay envío automático ni sincronización. El control en red de la computadora sigue disponible desde el navegador.

## Elegir entre la app y la PWA

La app nativa incluye el motor de audio para ensayar sin computadora. El lector de QR procesa los fotogramas en el teléfono y solo devuelve el texto leído. Acepta las direcciones HTTPS de la red privada y nombres locales terminados en .local. No instala certificados ni autoriza dispositivos.

Para instalar la PWA, abrí la dirección HTTPS de la computadora con la cámara del sistema o el navegador y seguí la [guía de instalación](../README.md#instalar-la-pwa). En Personal permite organizar canciones y repertorios y escuchar el click sin conexión con AudioWorklet. Al conectar a la computadora, se detiene el audio local. Cada instalación y dirección tiene su biblioteca personal. Para pasar datos entre la app nativa y la web usá las copias JSON o las funciones de envío y descarga.

## Enviar a la computadora

1. Conectá ambos equipos a la misma red. Configurá [HTTPS local](../README.md#https-local) y **Permisos por dispositivo** en la computadora. Para HTTPS automático, verificá e instalá la raíz de esa computadora siguiendo la guía. En iOS, permití también el acceso a la red local.
2. En **Configuración → Conectar a ClickLive → Escanear QR**, permití el uso de la cámara y apuntá al QR que muestra la computadora. Revisá la dirección y confirmá. Si preferís, escribí la dirección HTTPS. Si el QR es HTTP, activá HTTPS en la computadora y reiniciá ClickLive. Ingresá el PIN si corresponde. La primera vez, pedí autorización con el código que aparece en pantalla. Usá siempre la misma dirección y puerto para conservar tu identidad.
3. Como músico, director o administrador, abrí **Enviar desde Personal**. Marcá canciones o repertorios. La app incluye las canciones de cada repertorio una sola vez y conserva el orden de la lista. Confirmá el total. Conectarse por sí solo nunca comparte tu biblioteca.
4. En **Configuración → Propuestas**, la computadora u otro administrador revisa el detalle. Cada envío se aprueba o rechaza completo. Para separar decisiones, enviá grupos distintos. Los elementos con el mismo identificador se actualizan si cambiaron. Dos canciones con el mismo nombre e identificadores distintos se conservan por separado.
5. Detené el click para aprobar. Si cambió la biblioteca, rechazá el envío y pedí uno actualizado. Podés deshacer la aprobación desde **Historial y papelera** mientras la biblioteca coincida. Durante En vivo y en solo lectura remota, el servidor impide los envíos y las aprobaciones remotas.

Se admite un envío pendiente por dispositivo y ocho por sesión. Los pendientes sobreviven a la desconexión del teléfono mientras siga la sesión del servidor. Se descartan al revocar las sesiones, guardar ajustes de conexión o cerrar el servidor. El resultado llega a los dispositivos conectados. **Volver a Personal** recupera tu biblioteca en pausa sin detener la computadora. Si se corta la red, la app vuelve a Personal sin reenviar datos.

## Guardar en Personal

Conectate a la computadora con permisos por dispositivo y rol de músico, director o administrador. Fuera del modo En vivo y con la solo lectura global desactivada, abrí **Configuración → Guardar en Personal**. Marcá canciones o repertorios compartidos. La app incluye los temas necesarios en el orden del repertorio. Confirmá las incorporaciones y esperá el aviso de guardado. Podés seguir conectado o volver a Personal y ensayar sin red.

La descarga agrega datos en el teléfono. No modifica la computadora, la selección ni el volumen personal. Si el mismo identificador tiene cambios, la app agrega la versión compartida con el sufijo **(copia)** y ajusta las referencias del repertorio descargado. Las copias idénticas se reutilizan. Si la selección supera el límite de 500 canciones o 32 repertorios, no se guarda ninguna parte del lote.

## Recibir un repertorio

Al recibir una invitación, abrí el engranaje y desplegá **Ver canciones**. Elegí **Guardar en Personal** y confirmá, o tocá **Descartar**. Recibir o descartar una invitación no altera tu biblioteca ni el click. Se muestra la versión actual del repertorio y se conservan tus versiones personales al guardar.

Desde la computadora o un dispositivo con rol de administrador, usá **Configuración → Compartir repertorio**, elegí un repertorio, marcá los códigos y tocá **Enviar invitación**. Aparecen las apps conectadas de músicos, directores y otros administradores con permisos por dispositivo. Se necesita la versión actualizada en ambos extremos. No se envían invitaciones durante En vivo ni en solo lectura global.

La invitación dura hasta desconectarse, cambiar de rol o eliminar el repertorio. El aviso de envío no confirma que el destinatario lo haya guardado. Si te desconectaste antes de guardar, podés elegir el repertorio manualmente al volver a conectarte.

## Audio

Empezá con volumen bajo. La app mantiene la pantalla encendida durante el click. Bloquear el teléfono o dejar la app lo detiene. Si se pierde la salida, elegí una nueva y pulsá **Iniciar**. En iOS seleccioná la ruta en el Centro de control y confirmala en ClickLive. En Android elegí el dispositivo en la lista. Comprobá auriculares e interrupciones en el equipo físico antes de usarlo en un ensayo.

El mismo frontend en español se incluye dentro de ambas apps. En modo personal, los comandos modifican el modelo local y cada guardado espera confirmación del anfitrión antes de mostrarse. El anfitrión nativo guarda con reemplazo atómico y controla un único motor. iOS comparte Transport.swift con Mac y usa AVAudioEngine. Android usa AudioTrack con reloj de muestras. El indicador de pulso consulta el motor. Dentro de las apps nativas solo suena el motor nativo. La PWA usa su propio motor exclusivamente en Personal.

## Preparar desde la raíz

Con Node 24 o posterior y JDK 17, ejecutá también las [pruebas de escritorio](../README.md#compilar-desde-la-raíz) antes de distribuir.

```sh
npm ci --prefix web
npm run build --prefix web
node mobile/web.mjs
mobile/check.sh
```

Repetí la compilación web y la preparación de recursos después de modificar el frontend. Los archivos generados quedan en mobile/dist.

## iPhone y iPad

Requiere iOS 18 o posterior y Xcode con el SDK de iOS. Abrí `mobile/ios/ClickLive.xcodeproj`, elegí ClickLive y un simulador. Para un dispositivo físico elegí tu equipo de firma en **Signing & Capabilities**, ajustá el identificador de paquete si fuera necesario y ejecutá desde Xcode. El paquete de simulador no se instala en el teléfono.

```sh
xcodebuild -project mobile/ios/ClickLive.xcodeproj -scheme ClickLive -destination 'generic/platform=iOS Simulator' -configuration Release -derivedDataPath mobile/dist/ios build
```

Para probar guardado, reapertura y reproducción usá **Product → Test** en un simulador de prueba. La prueba agrega datos de ejemplo.

## Android

Requiere Android 9 o posterior con WebView actualizado. Para compilar en Mac o Linux usá JDK 17, zip y el SDK de Android con `platforms;android-35` y `build-tools;35.0.0`. Definí ANDROID_HOME y JAVA_HOME y agregá los binarios del JDK al PATH.

```sh
mobile/android/build.sh
adb install -r mobile/dist/android/ClickLive-test.apk
```

El APK usa un certificado de prueba local en ~/.android/clicklive-test.p12. Conservalo para actualizar esta compilación sin desinstalarla. No es una firma para publicar en tiendas. La app usa el permiso de Internet para la conexión WSS nativa. El WebView mantiene bloqueadas las cargas de red. La compilación descarga nv-websocket-client 2.14 y ZXing Core 3.5.3 de Maven Central y verifica sus SHA-256. No se necesita micrófono.
