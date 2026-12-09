# Cerdito Juguetón APK Infantil 3D (Godot)

Versión 3D de la app, hecha con [Godot](https://godotengine.org) 4.7.2 (motor libre, MIT) y el renderizador **GL Compatibility** (OpenGL ES 3), para que funcione también en móviles modestos.

## Qué tiene

- Corral 3D con luz de sol y **sombras reales**, cielo, árboles, flores, arbustos, fardos de paja, granero, mariposa, charco de barro con burbujas y bebedero con agua.
- **Cerdita 3D** modelada con piezas (sin modelos de terceros): cuerpo, barriguita, cabeza, hocico, ojos con brillo, mofletes, orejas caídas que aletean, patitas que caminan y rabito en espiral. Respira, parpadea, olisquea y baja la cabeza para beber.
- Corral grande (12 x 9) con casita con puerta, tobogán, nido, barro, bebedero y una pelota que rueda.
- Día y noche (4 min por día, botón ☀️/🌙): de noche duermen en la casita y en el nido.
- Ovejitas, vaca y caballo con modelos 3D animados CC0 (Quaternius) y pollitos hechos a mano. Ver `CREDITS.md`.
- Mamá cerdita y **3 cerditos bebé** que juegan entre ellos, empujan la pelota y siguen a mamá.
- Animaciones: caminar, revolcarse en el barro, sacudirse, dormir (Zzz), sentarse, bailar, olisquear, comer, beber y panza arriba.
- La comida (manzana, zanahoria, mazorca) es 3D, cae y rebota.
- Toques: en la cerdita → salta y suelta corazones 3D; en el suelo → va hasta ahí. Arrastrar → girar la cámara; pellizcar → zoom.
- Sonidos tiernos (los mismos WAV de `tools/generate_sounds.py`) **posicionales en 3D**.
- Pantalla completa inmersiva y vertical; botones grandes con emoji.

## Estructura

- `main.gd`: mundo 3D (corral, día/noche, cámara, comida, pelota, partículas) y reglas del juego.
- `pig.gd`, `animal.gd`, `chick.gd`: cerditos, animales con modelo (oveja, vaca, caballo) y pollitos.
- `ui.gd`: **toda la interfaz** (independiente). Se comunica con `main.gd` solo por señales (`feed`, `spin`, `balloon`, `toggle_day`, `recenter`) y funciones (`set_stars`, `set_belly`, `set_stats`, `say`, `set_night`, `show_focus`). Se puede rediseñar sin tocar el resto.

## Compilar

En GitHub Actions: workflow `Godot Android` (rama `godot-3d`), sin Gradle; usa la plantilla oficial de Godot.

**Firma fija** (desde 1.1.0): si el repo tiene los secretos `ANDROID_KEYSTORE_B64`, `ANDROID_KEYSTORE_PASSWORD` y `ANDROID_KEY_ALIAS`, el APK se firma siempre con la misma clave del proyecto y cada versión nueva se instala **encima** de la anterior sin desinstalar. El `versionCode` debe subir siempre (1.1.0 = 7). La clave nunca va en el repo; si se pierde, no se podrán publicar actualizaciones. Sin esos secretos el workflow firma con una clave debug temporal.

En local (sin GPU):
```bash
godot --headless --path godot --import
godot --headless --path godot --export-debug "Android" build/cerdito-jugueton-apk-infantil.apk
```

Herramientas de prueba (argumentos tras `--`): `--demo` y `--closeup` (escena fija para capturas con `--shot=ruta.png`), `--selftest` (toca, alimenta, gira, explota un globo y pasa por día, noche y mañana mostrando dónde está cada animal), `--look=x,z,dist`, `--time=0.75` y `--walktest` e `--icon` / `--icon-fg` (genera los iconos).
