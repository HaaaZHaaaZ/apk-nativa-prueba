# APK Nativa Prueba — Cerdito Juguetón

![version](https://img.shields.io/badge/version-1.3.1-informational)

App Godot 3D para niños de 2 años (Android). Rama `godot-3d`, versión `godot-v1.3.1`.

**Nota:** desde 1.2.1 la app está firmada con clave fija; futuras versiones se instalan encima sin desinstalar previo.

## Que hace

Los cerditos juegan en un corral 3D visto desde arriba: amanecer, atardecer, luna, estrellas, farolillo, casita con puerta, tobogán, animales, sonido 3D posicional. Tocar el suelo, la cerdita camina allí; tocar a un animal hace que el cerdito corra a comerle. Botones para alimentar (manzana/zanaharra/maíz), tocar la cerdita (saltos y aplausos), cambiar día/noche, dar vueltas, etc.

## Descargar

- **v1.3.1 (firma fija):** https://github.com/HaaaZHaaaZ/apk-nativa-prueba/releases/download/godot-v1.3.1/cerdito-jugueton-apk-infantil.apk
- **v1.3.0 (firma fija):** https://github.com/HaaaZHaaaZ/apk-nativa-prueba/releases/download/godot-v1.3.0/cerdito-jugueton-apk-infantil.apk
- **v1.2.1 (firma fija):** https://github.com/HaaaZHaaaZ/apk-nativa-prueba/releases/download/godot-v1.2.1/cerdito-jugueton-apk-infantil.apk
- **v1.2.0 (debug):** https://github.com/HaaaZHaaaZ/apk-nativa-prueba/releases/download/godot-v1.2.0/cerdito-jugueton-apk-infantil.apk
- **v1.1.0:** https://github.com/HaaaZHaaaZ/apk-nativa-prueba/releases/download/godot-v1.1.0/cerdito-jugueton-apk-infantil.apk
- **v1.0.0:** https://github.com/HaaaZHaaaZ/apk-nativa-prueba/releases/download/godot-v1.0.0/cerdito-jugueton-apk-infantil.apk

> **Importante:** 1.2.0 está firmada con clave debug temporal. Para instalar 1.2.1 hay que desinstalar 1.2.0 primero. A partir de 1.2.1, las actualizaciones se instalan encima.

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
