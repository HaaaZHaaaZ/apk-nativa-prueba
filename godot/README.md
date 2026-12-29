# Cerdito Juguetón 2 (Godot 4.7.2)

Granja de juguete en 3D para niños de 2 años. Renderizador GL Compatibility (OpenGL ES 3), sin anuncios y sin recoger datos. Funciona sin conexión; internet solo se usa para buscar actualizaciones.

## Estructura

- `splash.gd` (escena `main.tscn`): pantalla de inicio con la versión y elección del tema por fecha (`--xmas=0/1` para forzarlo en pruebas). Carga `game.tscn` → `main.gd`.
- `main.gd`: dedos (multitáctil), cámara, física, comida, regalos y reglas.
- `critter.gd`: un animal (tareas, modos, acciones y postura con muelles). `director.gd`: escenas entre animales y horario.
- `world.gd`: decorado y juguetes (casita, tobogán, estanque, granero, tractor, lluvia, día/noche).
- `ui.gd`: interfaz. Señal `pressed(nombre)`; funciones `set_food`, `set_progress`, `set_night`, `set_muted`, `set_home`, `name_card`, `ripple`, `open`.
- `fx.gd`, `sfx.gd`, `toy.gd`: efectos, sonido y carga de modelos. `shaders/`: juguete, hierba, suelo, agua, burbujas, arcoíris, botones.
- `models/*.glb` salen de `python3 tools/sculpt.py` (numpy + scikit-image); los sonidos, de `tools/generate_audio.py`.
- `dev/` (no va en el APK): `selftest.gd`, galería de modelos e iconos.

## Actualización automática

- `boot.gd` (arranque, vive en el APK) monta `user://update/juego-N.zip` si es más nueva que el APK. Tras 3 arranques fallidos la descarta.
- `updater.gd` lee `releases/latest/download/update.json`, comprueba la firma RSA y el SHA-256, y descarga `juego.zip`.
- Para publicar: subir `config/version` y `config/build` en `project.godot` y lo mismo en `export_presets.cfg`. El CI genera el APK, `juego.zip` y `update.json`; **los tres van en la Release** `godot-v<versión>`, que debe quedar como «latest».
- **`config/min_shell`**: igualarlo a `config/build` solo si cambian el motor, los permisos, el icono, `boot.gd` o ajustes de `project.godot`. En ese caso la app avisa de que hace falta instalar el APK.

## Pruebas

```bash
godot --headless --path godot --resolution 720x1280 --fixed-fps 25 -- --test=dedos   # arrastre | juguetes | noche | libre
godot --path godot -- --shot=/ruta/captura.png --at=2 --do=music,hats [--night | --cover]
```

## Compilar

En GitHub Actions: workflow `Godot Android` (rama `godot-3d`), sin Gradle; usa la plantilla oficial de Godot.

**Firma fija** (desde 1.1.0): si el repo tiene los secretos `ANDROID_KEYSTORE_B64`, `ANDROID_KEYSTORE_PASSWORD` y `ANDROID_KEY_ALIAS`, el APK se firma siempre con la misma clave del proyecto y cada versión nueva se instala **encima** de la anterior sin desinstalar. El `versionCode` debe subir siempre (1.1.0 = 7). La clave nunca va en el repo; si se pierde, no se podrán publicar actualizaciones. Sin esos secretos el workflow firma con una clave debug temporal.

En local (sin GPU):
```bash
godot --headless --path godot --import
godot --headless --path godot --export-debug "Android" build/cerdito-jugueton-apk-infantil.apk
```

