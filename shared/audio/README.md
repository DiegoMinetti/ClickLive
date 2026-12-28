# Reloj y sonidos

Cada frame suma BPM a una fase entera. Al cruzar 60 × frecuencia se resta ese umbral una vez, conservando el resto. El pulso k cae en ceil(k × 60 × frecuencia / BPM). Los cambios de tempo conservan la fase y los de longitud se leen en el siguiente primer tiempo. Los indicadores usan la posición y longitud activas que publica el motor en una sola operación atómica. Al pedir otra cantidad de pulsos se indica que está pendiente hasta la próxima barra.

El BPM y Tap cuentan negras en /4 y corcheas en /8. En 6/8, 9/8 y 12/8, elegir negra con puntillo triplica el umbral de fase y divide el número de clicks por tres. Se conserva la duración del compás. Por ejemplo, 120 corcheas por minuto equivalen a 40 negras con puntillo por minuto. Para el click k con puntillo, la posición es ceil(k × 180 × frecuencia / BPM). Las canciones con puntillo guardadas por la primera versión mantienen el número guardado y ahora suenan a un tercio de la cadencia anterior.

Los dos motores sintetizan al abrir la salida seis muestras originales de 62,5 ms con envolvente exponencial. Digital usa una senoide, Woodblock dos parciales y Rimshot ruido determinista y tono. El acento sube frecuencia y amplitud. El volumen cambia mediante rampa. La prueba de sonido dispara una sola muestra en el callback sin arrancar el transporte.

El motor utiliza la frecuencia efectiva de Core Audio o del mezclador WASAPI compartido. Para priorizar 48 kHz configurá el dispositivo a esa frecuencia en el sistema. ClickLive evita modificar el formato global de una interfaz en uso. El canal es mono y se presenta desde 1. La interfaz consulta el pulso publicado por audio unas 30 veces por segundo. La red nunca marca el ritmo.
