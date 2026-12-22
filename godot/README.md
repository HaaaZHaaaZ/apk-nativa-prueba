# Cerdito Juguetón 2 (Godot 4.7.2)

Granja de juguete en 3D para niños de 2 años. Renderizador GL Compatibility (OpenGL ES 3), sin conexión, sin anuncios y sin recoger datos.

## Estructura

- `main.gd`: dedos (multitáctil), cámara, física, comida, regalos y reglas.
- `critter.gd`: un animal (tareas, modos, acciones y postura con muelles). `director.gd`: escenas entre animales y horario.
- `world.gd`: decorado y juguetes (casita, tobogán, estanque, granero, tractor, lluvia, día/noche).
- `ui.gd`: interfaz. Señal `pressed(nombre)`; funciones `set_food`, `set_progress`, `set_night`, `set_muted`, `set_home`, `name_card`, `ripple`, `open`.
- `fx.gd`, `sfx.gd`, `toy.gd`: efectos, sonido y carga de modelos. `shaders/`: juguete, hierba, suelo, agua, burbujas, arcoíris, botones.
- `models/*.glb` salen de `python3 tools/sculpt.py` (numpy + scikit-image); los sonidos, de `tools/generate_audio.py`.
- `dev/` (no va en el APK): `selftest.gd`, galería de modelos e iconos.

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

