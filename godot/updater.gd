class_name Updater
extends Node
## Actualización automática y silenciosa.
##
## Al abrir la app (y al volver a ella) mira si hay una versión nueva publicada en GitHub. Si la hay,
## descarga el contenido del juego, comprueba la firma del autor y lo deja listo: se usa la próxima
## vez que se abra. Sin conexión no pasa nada. Solo descarga: no envía ningún dato del niño ni del móvil.
##
## update.json = {"payload": "<json>", "sig": "<firma RSA-SHA256 en base64>"}
## payload = {build, version, shell, url, sha256, size}. `shell` es el APK mínimo que necesita:
## si es mayor que el instalado (cambio de motor o permisos) solo se avisa a los mayores.

signal ready_to_apply          # descargada: se usará al reabrir
signal needs_apk(url: String)  # esta sí necesita instalar un APK

const URL := "https://github.com/HaaaZHaaaZ/apk-nativa-prueba/releases/latest/download/update.json"
const APK := "https://github.com/HaaaZHaaaZ/apk-nativa-prueba/releases/latest/download/cerdito-jugueton-apk-infantil.apk"
const TRUSTED := "https://github.com/HaaaZHaaaZ/apk-nativa-prueba/releases/"
const DIR := "user://update/"
const STATE := DIR + "state.cfg"
const MAX_SIZE := 80 * 1024 * 1024
const EVERY := 30 * 60          # segundos entre comprobaciones
const KEY := """-----BEGIN PUBLIC KEY-----
MIICIjANBgkqhkiG9w0BAQEFAAOCAg8AMIICCgKCAgEAybMotm5cId9fGW4+qwq2
ag3/sxFND8xIvU2Qxvmr8g8X5J3R6JzY2makVlRnoAQrgEqgtdvs1KCr2G3SbFvh
HLVLIKje8V/qZu+qCo3BbjfPZyjHkPWleVnmWww8Rp/Iwgq4YSbwAavIooly8OX2
hEThNWDhIDOhZXAzOTvSMaDM/4noBSUt1xOEAgORZQhZJXNQqcEP1OiXiHZO5T/O
+QdtEE3QMQ7a0N1UHg/0wt5siaV25bxSSX5SJ1YfSddBod3cdOayZvtcWPXho3JB
A6gomDPy/2FhN8ASF1fgPcwwCZJDjaDbSDSF0xKJtHjDPHF0u1rfBGrTUMinzZlj
YETY/plGWRP87vKVikldt49sWLGTCw09WbBvrR8aCnXJXhq0IXDvNZgFf3BYVcR8
qTQAqUNIr+7PChCGwNYP4AqtgRyJeHDFUVFne+r5k/en0ogcQtVfCV2KEKqD1tUk
Q4Yl28Td5nA4VpZ7SqVFAR8iyC7T5kh9dCz/MzhzBJhj+6Odf+Z9blSTWWGUbXDx
D2Jo2Zzuio5v+Wg4Qorc/FMf5Ba+5Jxo4kJfJ+Xumq/XKZ9Q/lMgkFLoOwXTX8jD
HwRKHkz850JqxoYAx18w8uNr7wL0U/DwCW6S7xTcpZlWEYosT+VotncAQG3RpQ7t
zVQV6bM4SIllITJjPlICMF8CAwEAAQ==
-----END PUBLIC KEY-----
"""

var url := URL
var trusted := TRUSTED
var key := KEY
var http: HTTPRequest
var busy := false
var last := -1.0e9
var status := ""               # para las pruebas


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	http = HTTPRequest.new()
	http.use_threads = true
	http.timeout = 180.0
	add_child(http)
	if OS.is_debug_build() and OS.has_feature("editor"):     # pruebas en el servidor
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--update-url="):
				url = a.trim_prefix("--update-url=")
				trusted = url.get_base_dir()
			elif a.begins_with("--update-key="):
				key = FileAccess.get_file_as_string(a.trim_prefix("--update-key="))
	DirAccess.make_dir_recursive_absolute(DIR)
	get_tree().create_timer(4.0).timeout.connect(_confirm)
	get_tree().create_timer(2.0).timeout.connect(check)


## El juego lleva unos segundos funcionando: esta versión es buena.
func _confirm() -> void:
	var st := ConfigFile.new()
	if st.load(STATE) == OK and st.get_value("pack", "build", 0) == Engine.get_meta("build", 0) and not st.get_value("pack", "ok", false):
		st.set_value("pack", "ok", true)
		st.save(STATE)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED and is_inside_tree():
		check()


func check() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if busy or now - last < EVERY or (OS.has_feature("editor") and url == URL):
		return
	last = now
	busy = true
	status = await _run()
	busy = false
	print("ACTUALIZACIÓN: ", status)


func _run() -> String:
	http.download_file = ""
	http.body_size_limit = 16384
	if http.request(url + "?t=%d" % int(Time.get_unix_time_from_system() / 600.0)) != OK:
		return "sin red"
	var r: Array = await http.request_completed
	if r[0] != HTTPRequest.RESULT_SUCCESS or r[1] != 200:
		last = -1.0e9 + EVERY       # sin conexión: se reintenta al volver a la app
		return "sin respuesta"
	var info := verify(r[3].get_string_from_utf8(), key)
	if info.is_empty():
		return "firma no válida"
	var build := int(info.get("build", 0))
	var st := ConfigFile.new()
	st.load(STATE)
	if build <= int(Engine.get_meta("build", 0)):
		return "al día"
	if build == int(st.get_value("bad", "build", -1)):
		return "descartada antes"
	if int(info.get("shell", 0)) > int(Engine.get_meta("shell_build", 0)):
		needs_apk.emit(APK)
		return "necesita APK"
	if int(st.get_value("pack", "build", 0)) == build:
		ready_to_apply.emit()
		return "ya descargada"
	var from := str(info.get("url", ""))
	if not from.begins_with(trusted) or int(info.get("size", 0)) > MAX_SIZE:
		return "origen no válido"
	# se baja a un archivo nuevo: el que se está usando no se toca
	var file := "juego-%d.zip" % build
	http.body_size_limit = MAX_SIZE
	http.download_file = DIR + file + ".part"
	if http.request(from) != OK:
		return "sin red"
	r = await http.request_completed
	http.download_file = ""
	if r[0] != HTTPRequest.RESULT_SUCCESS or r[1] != 200 or FileAccess.get_sha256(DIR + file + ".part") != str(info.get("sha256", "-")):
		DirAccess.remove_absolute(DIR + file + ".part")
		last = -1.0e9 + EVERY
		return "descarga incompleta"
	DirAccess.rename_absolute(DIR + file + ".part", DIR + file)
	var using := "juego-%d.zip" % int(Engine.get_meta("build", 0))
	for f in DirAccess.get_files_at(DIR):
		if f.begins_with("juego-") and f != file and f != using:
			DirAccess.remove_absolute(DIR + f)
	for k in [["build", build], ["version", str(info.get("version", ""))], ["file", file], ["sha256", str(info.sha256)], ["tries", 0], ["ok", false]]:
		st.set_value("pack", k[0], k[1])
	st.save(STATE)
	ready_to_apply.emit()
	return "descargada %s" % info.version


## Devuelve los datos solo si los firmó el autor del juego.
static func verify(text: String, pem: String) -> Dictionary:
	var j = JSON.parse_string(text)
	if not (j is Dictionary) or not (j.get("payload") is String) or not (j.get("sig") is String):
		return {}
	var k := CryptoKey.new()
	if k.load_from_string(pem, true) != OK:
		return {}
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(j.payload.to_utf8_buffer())
	if not Crypto.new().verify(HashingContext.HASH_SHA256, h.finish(), Marshalls.base64_to_raw(j.sig), k):
		return {}
	var p = JSON.parse_string(j.payload)
	return p if p is Dictionary else {}
