class_name Quality
extends Node
## Calidad de imagen. Automática: empieza arriba y baja sola si el móvil no llega. Las demás son
## fijas: se respeta lo que elijan los mayores. Funciona con los dos modos gráficos:
##   Vulkan («mobile»): además hay resplandor, color con más cuerpo y desenfoque en los planos de cine.
##   OpenGL («gl_compatibility»): APK antiguo o móvil sin Vulkan; mismos niveles, sin esos efectos.

signal changed

enum { AUTO, LOW, MEDIUM, HIGH, ULTRA }
const NAMES := ["Automática", "Baja", "Media", "Alta", "Ultra"]
const NOTES := ["Se adapta a tu móvil", "Ahorra batería", "Equilibrada", "Sombras nítidas", "Todos los efectos"]
# escala 3D, suavizado de bordes, mapa de sombras, filtro de sombra, dos tramos, efectos
const LEVELS := {
	LOW: [0.62, Viewport.MSAA_DISABLED, 2048, RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, false, false],
	MEDIUM: [0.80, Viewport.MSAA_2X, 2048, RenderingServer.SHADOW_QUALITY_SOFT_LOW, true, false],
	HIGH: [1.0, Viewport.MSAA_4X, 4096, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, true, false],
	ULTRA: [1.0, Viewport.MSAA_4X, 4096, RenderingServer.SHADOW_QUALITY_SOFT_HIGH, true, true],
}

var main
var mode := AUTO
var level := HIGH              # lo que se está usando ahora mismo
var vulkan := false
var frozen := false            # pruebas y capturas: no baja sola
var _ft := 0.0
var _fn := 0
var _slow := 0
var _dof := 0.0


func _ready() -> void:
	vulkan = RenderingServer.get_current_rendering_method() != "gl_compatibility"
	set_mode(mode)


## Lo mejor que puede dar este modo gráfico.
func top() -> int:
	return ULTRA if vulkan else HIGH


func set_mode(m: int) -> void:
	mode = clampi(m, AUTO, ULTRA)
	_apply(top() if mode == AUTO else mode)


func _apply(l: int) -> void:
	level = l
	_ft = 0.0
	_fn = 0
	_slow = 0
	var q: Array = LEVELS[l]
	var vp := get_viewport()
	vp.scaling_3d_scale = q[0]
	vp.msaa_3d = q[1]
	vp.use_debanding = vulkan and l >= HIGH      # cielos sin franjas
	RenderingServer.directional_shadow_atlas_set_size(q[2], true)
	RenderingServer.directional_soft_shadow_filter_set_quality(q[3])
	var sun: DirectionalLight3D = main.world.sun
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if q[4] else DirectionalLight3D.SHADOW_ORTHOGONAL
	var fancy: bool = q[5] and vulkan
	var env: Environment = main.world.env
	env.glow_enabled = fancy
	env.glow_intensity = 0.55
	env.glow_strength = 0.9
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 0.95
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	# OpenGL suma las luces ya convertidas a pantalla y salen más vivas; Vulkan las suma como en la
	# realidad. Con este calibrado los dos modos dan los mismos colores.
	if vulkan:
		var v: PackedStringArray = main.opts.get("vs", "1.8,0.55,1.5,1.10" if Toy.xmas else "1.7,0.60,1.22,1.06").split(",")
		main.world.sun_k = float(v[0])
		main.world.amb_k = float(v[1])
		main.world.ground_mat.set_shader_parameter("snow_tint", Vector3(0.96, 1.08, 1.20))
		main.world.ground_mat.set_shader_parameter("mud_k", 0.5)
		env.adjustment_enabled = true
		env.adjustment_saturation = float(v[2])
		env.adjustment_contrast = float(v[3])
	if fancy and main.camera.attributes == null:
		main.camera.attributes = CameraAttributesPractical.new()
	elif not fancy:
		main.camera.attributes = null
	changed.emit()


func _process(dt: float) -> void:
	_focus(dt)
	if frozen or mode != AUTO:
		return
	# mide de 2,5 en 2,5 s; hacen falta dos medidas lentas seguidas para bajar
	_ft += dt
	_fn += 1
	if _ft < 2.5:
		return
	var fps := _fn / _ft
	_ft = 0.0
	_fn = 0
	_slow = _slow + 1 if fps < 42.0 else 0
	if _slow < 2:
		return
	_slow = 0
	if level > LOW:
		_apply(level - 1)
	elif get_viewport().scaling_3d_scale > 0.5:
		get_viewport().scaling_3d_scale = 0.5
	elif fps < 28.0:
		main.world.sun.shadow_enabled = false


## En los planos de cine el fondo se desenfoca un poco: la vista va al protagonista.
func _focus(dt: float) -> void:
	var a := main.camera.attributes as CameraAttributesPractical
	if a == null:
		return
	_dof = move_toward(_dof, 1.0 if main.cine_on and main.cs.d < 22.0 * main.cine_far else 0.0, dt * 0.8)
	a.dof_blur_far_enabled = _dof > 0.01
	a.dof_blur_amount = 0.05 * _dof
	a.dof_blur_far_distance = main.cs.d * 1.45
	a.dof_blur_far_transition = main.cs.d * 1.3
