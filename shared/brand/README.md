# Identidad de ClickLive

La C abierta en verde menta envuelve un pulso blanco. El logo horizontal está preparado para fondos oscuros. Los SVG contienen trazados y no necesitan fuentes instaladas.

- icon.svg y logo.svg son los originales vectoriales. Los PNG se incluyen para aplicaciones que necesitan mapas de bits.
- ClickLive.icns se incorpora en el paquete de macOS. ClickLive.ico se usa en Windows y en el instalador.
- web/public contiene la versión para navegadores y los iconos de la PWA.

Los archivos generados están incluidos en el repositorio. Para regenerar la marca desde build.sh en macOS se necesitan Node con @resvg/resvg-js disponible, Helvetica Neue, ImageMagick e iconutil. Esas herramientas no son necesarias para compilar ni usar ClickLive.
