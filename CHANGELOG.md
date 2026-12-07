# Changelog

## 0.2.1 - 2026-12-07

- Correccion de compilacion: el margen inferior del emoji de comida en vuelo era Float y la API espera Int (`.toInt()`).

## 0.2.0 - 2026-12-07

- Rediseño como juego interactivo para una niña de 2 años: botones enormes siempre visibles, sin menus desplegables.
- Animacion continua de la cerdita (balanceo) y de los globos.
- Particulas de corazones/estrellas y comida que vuela hacia la cerdita al tocarla/alimentarla.
- Globos de colores que explotan con sonido «PUM» sintetizado; al explotar el primero, la cerdita se pone un lazo.
- Boton para dar vueltas (giro de 360 grados con chillido) y contador de estrellas en pantalla.

## 0.1.0 - 2026-12-07

- Primera version: app nativa minima «Cerdito Jugueton».
- Cerdito vectorial tocable: al pulsarlo salta, dice una frase y suena un oink sintetizado.
- Opciones para alimentar al cerdito: manzana, zanahoria y maiz, con barra de tripa, sonido de bocados y contador de comidas.
- Boton de jugar con balanceo y chillido alegre.
- Compilacion en GitHub Actions (`ubuntu-latest`, tope 20 min) con artefactos APK debug + AAB sin firmar durante 7 dias.
