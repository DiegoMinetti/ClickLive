# ClickLive · Hoja de ruta

## Lo primero es el click

Mantener la pantalla actual en español. Iniciar, detener, cambiar de canción y entrar a Escenario siguen a un toque. BPM, compás, creación y edición quedan a mano. Elegir repertorio en dos toques y ordenar canciones por arrastre, tanto en la biblioteca como dentro de cada evento. Conservar la canción activa y el audio al reordenar.

El uso individual en computadora sigue sin configuración obligatoria, cuentas ni internet. Una aplicación por plataforma y un frontend compartido. Administración dentro de Configuración, visible según permisos. Avisos mediante un contador discreto en el engranaje, sin interrumpir el ensayo. Evitar menús permanentes nuevos.

## Etapas

### 1. Control de acceso

- [x] Opción global de solo lectura para controles remotos en Mac y Windows. Mantener el control local y la vista Escenario. Desactivada de fábrica.
- [x] Identificar navegadores por credencial y código verificable sobre HTTPS. Autorizar desde la computadora y delegar administración a celulares. Mostrar solicitudes y conexión, retirar acceso y bloquear.
- [x] Perfiles Administrador, Director, Músico y Espectador con validación en ambos servidores. Permisos independientes de edición y orden para el director.
- [ ] Vincular al primer administrador móvil por QR especial con confirmación local. Mantener recuperación permanente desde la computadora.
- [ ] Agregar nombres y última sincronización. Autorizar por sesión, rechazar o expulsar temporalmente. Permitir cerrar el acceso a nuevos equipos.
- [ ] Distinguir al administrador principal para revocar administradores. Proteger el acceso administrativo con PIN y ofrecer biometría en móvil nativo.
- [x] Habilitar propuestas para músicos.
- [ ] Ampliar permisos individuales a transporte, tempo, selección, eliminación, descarga, envío, aprobación, restauración.

### 2. Cambios recuperables

- [x] Historial local de los últimos 50 cambios con fecha, origen y búsqueda. Papelera de canciones y repertorios. Recuperación tras reiniciar.
- [x] Deshacer ediciones, altas, cambios de orden e importaciones completas. Confirmación en pausa y rechazo ante conflictos. Administración desde la computadora o un celular autorizado.
- [x] Copia automática previa al modo En vivo con restauración desde la computadora.
- [x] Guardar la biblioteca previa y deshacer lotes aprobados desde Historial.

### 3. Modo En Vivo

- [x] Proteger la sesión desde la computadora, un administrador o un director autorizado. Bloquear edición, reordenamiento, importación, eliminación, restauración y conexiones sin autorización. Mantener vistas sincronizadas y transporte para operadores habilitados. Control exclusivo opcional desde la computadora.
- [x] Suspender el envío y la aprobación de propuestas durante En vivo.
- [x] Distinguir Escenario (vista personal) de En Vivo (protección de toda la sesión). Ningún cambio de permisos debe interrumpir el click.

### 4. Ensayo personal sin conexión

- [x] Instalar la PWA por HTTPS y organizar canciones y repertorios sin conexión. Escuchar el click con AudioWorklet solo en Personal y detenerlo al conectar al anfitrión nativo.
- [x] Escanear el QR local desde iOS y Android, revisar el destino y mantener la entrada manual.

- [x] Reutilizar la interfaz en iOS y Android. Guardar biblioteca y repertorios personales en el dispositivo. Crear, editar, eliminar y ordenar sin computadora.
- [x] Click nativo en primer plano con reloj de muestras, indicador Personal y copias JSON. Detención al salir de la app o perder la salida.
- [ ] Validar en teléfonos físicos los auriculares, las interrupciones, el bloqueo de pantalla y la pérdida de salida. Verificar la transición al control compartido al integrarlo en móvil.
- [ ] Indicador discreto de conexión y protección. Conservar datos al desconectar. Conectarse por red local sin enviar nada por defecto.

### 5. Propuestas y sincronización

- [x] Conectar la app móvil por HTTPS. Elegir canciones y repertorios, omitir copias idénticas por ID y comparar tempo, compás, figura y sonido. Conservar orden y referencias.
- [x] Revisar lotes completos desde la computadora u otro administrador, revalidar permisos y biblioteca, comunicar el resultado en sesión y conservar el transporte.
- [ ] Resolver versiones divergentes por elemento y sugerir coincidencias entre canciones con identificadores distintos.
- [ ] Aprobar parte de un envío y conservar pendientes y resultados entre reinicios.
- [x] Descargar canciones y repertorios oficiales desde la app con aceptación explícita, conservando versiones personales y evitando duplicados al repetir la descarga.
- [x] Ofrecer un repertorio a celulares autorizados conectados desde la computadora o un administrador remoto. Cada destinatario puede revisar, guardar o descartar la invitación.

## Validación

En cada etapa mantener compatibilidad v1, pruebas compartidas y paridad Mac/Windows. Verificar también que el uso habitual conserve sus pasos y que el celular siga siendo legible. Antes de usar en eventos completar la [matriz de hardware](docs/validacion.md), incluida la sesión de ocho horas.

## Para evaluar más adelante

- Invitaciones QR temporales, límite de dispositivos, comentarios en propuestas, notas privadas y compartidas, favoritos y perfiles de grupo.
- Pistas y backing tracks sincronizados, salidas independientes e indicaciones de voz.
- Subdivisiones avanzadas y patrones de acentos.
- MIDI, pedales, Stream Deck e integración con consolas.
