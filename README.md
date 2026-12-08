# APK Nativa Prueba — Cerdito Juguetón

![version](https://img.shields.io/badge/version-0.4.0-informational)

App Android nativa de prueba en Kotlin (solo framework de Android, sin dependencias externas).

## Que hace

- **Pantalla completa** (modo inmersivo, sin barras del sistema): el corral ocupa toda la pantalla y los botones flotan encima.
- **Corral en 3D visto desde arriba**: perspectiva real dibujada con `Canvas` (sin librerias), con vallas de madera, suelo de tierra con paja, charco de barro, bebedero con agua, pradera con flores y una mariposa volando.
- **La cerdita se mueve sola** por el corral: pasea, olisquea, se revuelca en el barro (se pone marron), va al bebedero a beber y lavarse, parpadea y mueve las orejas y el rabito. Esta hecha de esferas sombreadas con sombra en el suelo.
- **Toques**: tocar la cerdita la hace saltar y oinkear (corazones y estrellas); tocar el suelo la lleva trotando hasta ahi; arrastrar gira la camara alrededor del corral (horizontal) o cambia la inclinacion (vertical).
- **Dame de comer**: manzana, zanahoria y maiz caen desde arriba al corral; la cerdita corre a comerselos, suena el bocado y se llena la pancita (que se vacia poco a poco).
- **Globos** que explotan con «PUM»: la cerdita celebra y se pone un lazo. Boton de dar vueltas con chillido.
- **Sonido estereo**: los ruidos salen por el lado del corral donde esta la cerdita.
- Pensado para una niña de 2 años: botones enormes, sin leer ni menus.

Los sonidos de `app/src/main/res/raw/` (oinks, olisqueo, «uiii», risita, ñam ñam, chapoteo, glu glu y «bup» de globo) se generan con `tools/generate_sounds.py`: voz de cerdito bebe de dibujos, aguda, corta y suave (fuente armonica con vibrato + formantes nasales), sin assets de terceros. Se reproducen con `SoundPool`.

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
- versionName 0.4.0 (versionCode 5)
- Gradle 8.13, Android Gradle Plugin 8.13.2, Kotlin 2.1.21, JDK 17
