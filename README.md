# APK Nativa Prueba — Cerdito Juguetón

![version](https://img.shields.io/badge/version-0.2.1-informational)

App Android nativa de prueba en Kotlin (solo framework de Android, sin dependencias externas).

## Que hace

- Juego interactivo pensado para una niña de 2 años: botones enormes, colores pastel y respuesta inmediata a cada toque, sin leer ni menus.
- La cerdita se mueve sola (balanceo continuo); al tocarla salta, suelta corazones/estrellas y suena un oink sintetizado.
- **Dame de comer** siempre visible: manzana, zanahoria y maiz en botones grandes; la comida vuela hacia la cerdita, suena el bocado y se llena la pancita.
- **Globos de colores** (rosa, amarillo y azul) que se mecen solos: al explotarlos suenan un «PUM» sintetizado, la cerdita oinkea y se pone un lazo.
- Boton de dar vueltas: la cerdita gira 360 grados con un chillido alegre.
- Contador de estrellas grande en pantalla; oinks, comidas y juegos se guardan al girar la pantalla.

Los sonidos de `app/src/main/res/raw/` se generan con `tools/generate_sounds.py` (sinteticos, sin assets de terceros) y se reproducen con `SoundPool`.

## Compilar

Requisitos: JDK 17 y Android SDK con `platforms;android-36` y `build-tools;36.0.0`.

```bash
./gradlew :app:assembleDebug   # APK de prueba (firmado con clave debug)
./gradlew :app:bundleRelease   # AAB para Play Store (sin firmar en esta version)
```

La compilacion en este repo la hace GitHub Actions (workflow `Android`, runner estandar `ubuntu-latest`, tope de 20 minutos): al ser un repo publico no consume minutos de la cuota incluida ni genera cargos. El APK/AAB quedan como artefactos de cada corrida durante 7 dias.

## Datos de la app

- applicationId: `com.brayan.cerditojugueton`
- minSdk 26, targetSdk/compileSdk 36
- versionName 0.2.1 (versionCode 3)
- Gradle 8.13, Android Gradle Plugin 8.13.2, Kotlin 2.1.21, JDK 17
