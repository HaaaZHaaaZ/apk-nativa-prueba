extends Node
## Arranque (escena principal). Vive en el APK y no se actualiza: debe ser mínimo y no puede
## nombrar ningún otro script del juego, para no cargarlos antes que la actualización.
##
## Si hay una actualización descargada y válida (user://update/), la monta encima del juego.
## Si una actualización falla al arrancar tres veces seguidas, se descarta y vuelve la versión del APK.

const DIR := "user://update/"
const STATE := DIR + "state.cfg"


func _ready() -> void:
	var build := int(ProjectSettings.get_setting("application/config/build", 0))
	var version := str(ProjectSettings.get_setting("application/config/version", ""))
	Engine.set_meta("shell_build", build)
	var st := ConfigFile.new()
	if st.load(STATE) == OK and st.get_value("pack", "build", 0) > 0:
		var pack: String = DIR + str(st.get_value("pack", "file", ""))
		var pb: int = st.get_value("pack", "build", 0)
		var tries: int = st.get_value("pack", "tries", 0)
		var good: bool = st.get_value("pack", "ok", false)
		if pb <= build:
			_drop(st, pack)                      # el APK instalado ya es igual o más nuevo
		elif tries >= 3 and not good:
			st.set_value("bad", "build", pb)     # no arrancó bien: no se vuelve a intentar
			_drop(st, pack)
			print("BOOT actualización %d descartada" % pb)
		elif FileAccess.get_sha256(pack) != st.get_value("pack", "sha256", "-"):
			_drop(st, pack)
		else:
			st.set_value("pack", "tries", tries + 1)
			st.save(STATE)
			if ProjectSettings.load_resource_pack(pack, true):
				build = pb
				version = str(st.get_value("pack", "version", ""))
			else:
				_drop(st, pack)
	Engine.set_meta("build", build)
	Engine.set_meta("version", version)
	print("BOOT versión %s (%d)" % [version, build])
	get_tree().change_scene_to_file.call_deferred("res://main.tscn")


func _drop(st: ConfigFile, pack: String) -> void:
	DirAccess.remove_absolute(pack)
	if st.has_section("pack"):
		st.erase_section("pack")
	st.save(STATE)
