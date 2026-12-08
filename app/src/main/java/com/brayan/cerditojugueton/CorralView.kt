package com.brayan.cerditojugueton

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RadialGradient
import android.graphics.Shader
import android.os.Bundle
import android.util.AttributeSet
import android.view.MotionEvent
import android.view.View
import android.view.ViewConfiguration
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.math.sqrt
import kotlin.random.Random

/**
 * Corral visto desde arriba en 3D (perspectiva real, sin librerias externas).
 *
 * - Mundo: x a la derecha, y hacia arriba, z hacia el fondo. El corral ocupa x en [-HX, HX] y z en [-HZ, HZ].
 * - Camara orbital: arrastrar en horizontal la gira alrededor del corral y en vertical cambia la inclinacion.
 * - El cerdito esta hecho de esferas sombreadas (cuerpo, cabeza, hocico), patas, orejas y rabito en espiral,
 *   y se dibuja todo por orden de profundidad (algoritmo del pintor).
 * - Toques: en el cerdito -> salta y oinkea; en el suelo -> va trotando hasta ahi.
 */
class CorralView @JvmOverloads constructor(
    context: Context,
    attrs: AttributeSet? = null
) : View(context, attrs) {

    enum class Sfx { OINK, SNORT, SQUEAL, MUNCH, SPLASH, HAPPY, POP, DRINK }

    /** Eventos hacia la Activity (sonidos con paneo estereo y textos). */
    interface Listener {
        fun onSound(sfx: Sfx, pan: Float, volume: Float)
        fun onPigTapped()
        fun onFoodEaten(kind: Int)
        fun onMessage(text: String)
    }

    var listener: Listener? = null

    // ---------- Camara ----------
    private var yaw = 0.35f
    private var pitch = 0.86f          // ~49 grados mirando hacia abajo
    private val camDist = 13.5f
    private var focal = 1f
    private var cx = 0f
    private var cy = 0f
    private var cosY = 1f
    private var sinY = 0f
    private var cosP = 1f
    private var sinP = 0f
    private var camY = 0f
    private var camZ = 0f
    private var yawVelocity = 0f

    // Proyeccion reutilizable (evita crear objetos en cada punto)
    private var px = 0f
    private var py = 0f
    private var pd = 1f

    // ---------- Cerdito ----------
    private var pigX = 0f
    private var pigZ = 0f
    private var pigY = 0f
    private var pigVy = 0f
    private var heading = 0f
    private var spinLeft = 0f
    private var walkPhase = 0f
    private var speedNow = 0f
    private var targetX = 0f
    private var targetZ = 0f
    private var hasTarget = false
    private var targetSpeed = 1.2f
    private var idleTimer = 1.5f
    private var snortTimer = 4f
    private var blinkTimer = 2.5f
    private var blinking = 0f
    private var earFlap = 0f
    private var tailWag = 0f
    private var happy = 0f
    var muddy = 0f
        private set
    var hasBow = false
    private var bowPop = 1f
    private var inMud = false
    private var goingToDrink = false
    private var drinkTimer = 0f

    // ---------- Comida, particulas, mariposa ----------
    private class Food(var x: Float, var y: Float, var z: Float, var vy: Float, val emoji: String, val kind: Int) {
        var landed = false
        var age = 0f
    }

    private class Particle(
        var x: Float, var y: Float, var z: Float,
        val vx: Float, var vy: Float, val vz: Float,
        val text: String?, val color: Int, var life: Float, val maxLife: Float, val size: Float
    )

    private val foods = mutableListOf<Food>()
    private val particles = mutableListOf<Particle>()
    private var butterflyT = 0f

    // ---------- Escenario precalculado ----------
    private val rng = Random(7)
    private val grassTufts = FloatArray(160 * 2)
    private val strawBits = FloatArray(90 * 4)
    private val flowers = FloatArray(26 * 2)
    private val flowerColors = intArrayOf(0xFFFFEB3B.toInt(), 0xFFFFFFFF.toInt(), 0xFFF48FB1.toInt(), 0xFFCE93D8.toInt())
    private val mudShape = FloatArray(MUD_POINTS * 2)

    // ---------- Pintura ----------
    private val fill = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.FILL }
    private val stroke = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeCap = Paint.Cap.ROUND
        strokeJoin = Paint.Join.ROUND
    }
    private val textPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { textAlign = Paint.Align.CENTER }
    private val path = Path()

    // Lista de primitivas ordenadas por profundidad
    private class Prim(var depth: Float, val draw: (Canvas) -> Unit)
    private val prims = ArrayList<Prim>(256)

    private var lastFrameNanos = 0L
    private var running = false

    // Gestos
    private var downX = 0f
    private var downY = 0f
    private var lastX = 0f
    private var lastY = 0f
    private var downTime = 0L
    private var dragging = false
    private val touchSlop = ViewConfiguration.get(context).scaledTouchSlop

    init {
        for (i in 0 until 160) {
            var x: Float
            var z: Float
            do {
                x = rng.nextFloat() * 18f - 9f
                z = rng.nextFloat() * 16f - 8f
            } while (abs(x) < HX + 0.3f && abs(z) < HZ + 0.3f)
            grassTufts[i * 2] = x
            grassTufts[i * 2 + 1] = z
        }
        for (i in 0 until 26) {
            var x: Float
            var z: Float
            do {
                x = rng.nextFloat() * 16f - 8f
                z = rng.nextFloat() * 14f - 7f
            } while (abs(x) < HX + 0.4f && abs(z) < HZ + 0.4f)
            flowers[i * 2] = x
            flowers[i * 2 + 1] = z
        }
        for (i in 0 until 90) {
            val x = rng.nextFloat() * (2 * HX - 0.4f) - HX + 0.2f
            val z = rng.nextFloat() * (2 * HZ - 0.4f) - HZ + 0.2f
            val a = rng.nextFloat() * PI.toFloat()
            strawBits[i * 4] = x
            strawBits[i * 4 + 1] = z
            strawBits[i * 4 + 2] = x + cos(a) * 0.22f
            strawBits[i * 4 + 3] = z + sin(a) * 0.22f
        }
        for (i in 0 until MUD_POINTS) {
            val a = i * 2f * PI.toFloat() / MUD_POINTS
            val r = 0.85f + rng.nextFloat() * 0.25f
            mudShape[i * 2] = MUD_X + cos(a) * MUD_RX * r
            mudShape[i * 2 + 1] = MUD_Z + sin(a) * MUD_RZ * r
        }
        pickWanderTarget()
    }

    // =====================================================================
    // Ciclo de vida
    // =====================================================================

    fun resume() {
        running = true
        lastFrameNanos = 0L
        postInvalidateOnAnimation()
    }

    fun pause() {
        running = false
    }

    fun saveState(out: Bundle) {
        out.putFloat("c_yaw", yaw)
        out.putFloat("c_pitch", pitch)
        out.putFloat("c_x", pigX)
        out.putFloat("c_z", pigZ)
        out.putFloat("c_h", heading)
        out.putFloat("c_mud", muddy)
        out.putBoolean("c_bow", hasBow)
    }

    fun restoreState(state: Bundle) {
        yaw = state.getFloat("c_yaw", yaw)
        cameraRestored = true
        pitch = state.getFloat("c_pitch", pitch)
        pigX = state.getFloat("c_x", 0f)
        pigZ = state.getFloat("c_z", 0f)
        heading = state.getFloat("c_h", 0f)
        muddy = state.getFloat("c_mud", 0f)
        hasBow = state.getBoolean("c_bow", false)
    }

    // =====================================================================
    // Acciones publicas
    // =====================================================================

    /** Lanza comida desde arriba a un punto al azar del corral. */
    fun dropFood(emoji: String, kind: Int) {
        var x: Float
        var z: Float
        do {
            x = rng.nextFloat() * (2 * HX - 1.6f) - HX + 0.8f
            z = rng.nextFloat() * (2 * HZ - 1.6f) - HZ + 0.8f
        } while (abs(x - TROUGH_X) < TROUGH_HW + 0.9f && abs(z - TROUGH_Z) < TROUGH_HD + 0.9f)
        foods.add(Food(x, 4.5f, z, 0f, emoji, kind))
        if (foods.size > 6) foods.removeAt(0)
    }

    fun spin() {
        spinLeft = 2f * PI.toFloat()
        jump(2.6f)
        burst(pigX, 1.2f, pigZ, arrayOf("⭐", "🎈", "❤️"), 8)
    }

    fun celebrate() {
        if (!hasBow) {
            hasBow = true
            bowPop = 0f
        }
        jump(3.0f)
        happy = 2.5f
        burst(pigX, 1.3f, pigZ, arrayOf("⭐", "🎈", "💖", "✨"), 10)
    }

    // =====================================================================
    // Bucle de animacion
    // =====================================================================

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        val now = System.nanoTime()
        val dt = if (lastFrameNanos == 0L) 0.016f else ((now - lastFrameNanos) / 1e9f).coerceIn(0f, 0.05f)
        lastFrameNanos = now
        if (running) step(dt)
        render(canvas)
        if (running) postInvalidateOnAnimation()
    }

    private fun step(dt: Float) {
        // Inercia de la camara
        if (!dragging && abs(yawVelocity) > 0.0005f) {
            yaw += yawVelocity * dt
            yawVelocity *= (1f - 3f * dt).coerceAtLeast(0f)
        }

        stepPig(dt)
        stepFood(dt)

        // Particulas
        val it = particles.iterator()
        while (it.hasNext()) {
            val p = it.next()
            p.life -= dt
            if (p.life <= 0f) {
                it.remove()
                continue
            }
            p.x += p.vx * dt
            p.z += p.vz * dt
            if (p.text == null) p.vy -= 7f * dt
            p.y += p.vy * dt
            if (p.y < 0f) p.y = 0f
        }

        butterflyT += dt
        tailWag += dt * (if (happy > 0f) 18f else 6f)
        if (happy > 0f) happy -= dt
        if (bowPop < 1f) bowPop = min(1f, bowPop + dt * 3f)
        if (muddy > 0f && !inMud) muddy = max(0f, muddy - dt * 0.015f)

        blinkTimer -= dt
        if (blinkTimer <= 0f) {
            blinking = 0.14f
            blinkTimer = 2f + rng.nextFloat() * 3f
        }
        if (blinking > 0f) blinking -= dt
    }

    private fun stepPig(dt: Float) {
        // Salto
        if (pigY > 0f || pigVy > 0f) {
            pigVy -= 9.8f * dt
            pigY += pigVy * dt
            if (pigY <= 0f) {
                pigY = 0f
                pigVy = 0f
            }
        }
        if (spinLeft > 0f) {
            val s = min(spinLeft, dt * 9f)
            heading += s
            spinLeft -= s
        }

        // Si hay comida en el suelo, prioridad absoluta
        val food = foods.filter { it.landed }.minByOrNull { hypot(it.x - pigX, it.z - pigZ) }
        if (food != null) {
            if (!hasTarget || targetX != food.x || targetZ != food.z) {
                if (!hasTarget || targetSpeed < 2f) emit(Sfx.OINK, 0.8f)
                targetX = food.x
                targetZ = food.z
                hasTarget = true
                targetSpeed = 2.3f
                goingToDrink = false
            }
        }

        if (drinkTimer > 0f) {
            drinkTimer -= dt
            speedNow = 0f
            earFlap = sin(drinkTimer * 14f) * 0.05f
            if (drinkTimer <= 0f) {
                muddy = 0f
                idleTimer = 1f
            }
            return
        }

        if (hasTarget) {
            val dx = targetX - pigX
            val dz = targetZ - pigZ
            val dist = hypot(dx, dz)
            val want = atan2(dz, dx)
            var diff = want - heading
            while (diff > PI) diff -= (2 * PI).toFloat()
            while (diff < -PI) diff += (2 * PI).toFloat()
            if (spinLeft <= 0f) heading += diff.coerceIn(-5f * dt, 5f * dt)

            val arriveDist = if (food != null) 0.95f else 0.15f
            if (dist < arriveDist) {
                hasTarget = false
                speedNow = 0f
                if (food != null) {
                    eat(food)
                } else if (goingToDrink) {
                    goingToDrink = false
                    drinkTimer = 2.2f
                    heading = (PI / 2).toFloat()
                    emit(Sfx.DRINK, 0.9f)
                    listener?.onMessage(if (muddy > 0.2f) "¡Me lavo en el agua! 💦" else "Glu glu glu… 💧")
                } else {
                    idleTimer = 0.8f + rng.nextFloat() * 2.4f
                }
            } else {
                val facing = abs(diff) < 1.1f
                val goal = if (facing) min(targetSpeed, dist * 2.5f + 0.4f) else 0.25f
                speedNow += (goal - speedNow) * min(1f, dt * 6f)
                pigX += cos(heading) * speedNow * dt
                pigZ += sin(heading) * speedNow * dt
                walkPhase += speedNow * dt * 7.5f
            }
        } else {
            speedNow += (0f - speedNow) * min(1f, dt * 6f)
            idleTimer -= dt
            if (idleTimer <= 0f) pickWanderTarget()
        }

        // Limites del corral y bebedero
        pigX = pigX.coerceIn(-HX + 0.75f, HX - 0.75f)
        pigZ = pigZ.coerceIn(-HZ + 0.75f, HZ - 0.75f)
        pushOutOfTrough()

        // Charco de barro
        val mx = (pigX - MUD_X) / MUD_RX
        val mz = (pigZ - MUD_Z) / MUD_RZ
        val nowInMud = mx * mx + mz * mz < 0.8f
        if (nowInMud && !inMud) {
            emit(Sfx.SPLASH, 1f)
            emit(Sfx.HAPPY, 0.8f)
            happy = 2f
            listener?.onMessage("¡Barro! ¡Qué gustito! 🟤")
            splash(pigX, pigZ)
        }
        if (nowInMud) muddy = min(1f, muddy + dt * 0.5f)
        inMud = nowInMud

        // Orejas y resoplidos
        earFlap = sin(walkPhase * 0.5f) * min(1f, speedNow) * 0.12f + (if (happy > 0f) sin(tailWag) * 0.06f else 0f)
        snortTimer -= dt
        if (snortTimer <= 0f) {
            snortTimer = 5f + rng.nextFloat() * 7f
            if (speedNow < 0.3f) emit(Sfx.SNORT, 0.55f)
        }
    }

    private fun stepFood(dt: Float) {
        for (f in foods) {
            f.age += dt
            if (!f.landed) {
                f.vy -= 9.8f * dt
                f.y += f.vy * dt
                if (f.y <= 0.12f) {
                    f.y = 0.12f
                    if (abs(f.vy) > 2.5f) {
                        f.vy = -f.vy * 0.35f
                    } else {
                        f.vy = 0f
                        f.landed = true
                    }
                }
            }
        }
    }

    private fun eat(food: Food) {
        foods.remove(food)
        emit(Sfx.MUNCH, 1f)
        happy = 1.5f
        for (i in 0 until 6) {
            particles.add(
                Particle(
                    food.x, 0.3f, food.z,
                    rng.nextFloat() * 1.6f - 0.8f, 1.5f + rng.nextFloat() * 1.5f, rng.nextFloat() * 1.6f - 0.8f,
                    null, 0xFFFFE082.toInt(), 0.6f, 0.6f, 0.05f
                )
            )
        }
        burst(pigX, 1.2f, pigZ, arrayOf("❤️", "💖"), 3)
        listener?.onFoodEaten(food.kind)
    }

    private fun pickWanderTarget() {
        val r = rng.nextFloat()
        when {
            r < 0.18f -> { // al barro
                targetX = MUD_X + (rng.nextFloat() - 0.5f) * 0.6f
                targetZ = MUD_Z + (rng.nextFloat() - 0.5f) * 0.4f
                goingToDrink = false
            }
            r < 0.28f || muddy > 0.7f -> { // a beber/lavarse
                targetX = TROUGH_X
                targetZ = TROUGH_Z - TROUGH_HD - 0.75f
                goingToDrink = true
            }
            else -> {
                targetX = rng.nextFloat() * (2 * HX - 2f) - HX + 1f
                targetZ = rng.nextFloat() * (2 * HZ - 2f) - HZ + 1f
                goingToDrink = false
            }
        }
        targetSpeed = 0.9f + rng.nextFloat() * 0.6f
        hasTarget = true
    }

    private fun pushOutOfTrough() {
        val minX = TROUGH_X - TROUGH_HW - 0.55f
        val maxX = TROUGH_X + TROUGH_HW + 0.55f
        val minZ = TROUGH_Z - TROUGH_HD - 0.55f
        val maxZ = TROUGH_Z + TROUGH_HD + 0.55f
        if (pigX in minX..maxX && pigZ in minZ..maxZ) {
            val dl = pigX - minX
            val dr = maxX - pigX
            val db = pigZ - minZ
            val dtp = maxZ - pigZ
            val m = min(min(dl, dr), min(db, dtp))
            when (m) {
                dl -> pigX = minX
                dr -> pigX = maxX
                db -> pigZ = minZ
                else -> pigZ = maxZ
            }
        }
    }

    private fun jump(v: Float) {
        if (pigY <= 0.01f) pigVy = v
    }

    private fun burst(x: Float, y: Float, z: Float, emojis: Array<String>, n: Int) {
        for (i in 0 until n) {
            val life = 1f + rng.nextFloat() * 0.6f
            particles.add(
                Particle(
                    x + rng.nextFloat() * 0.6f - 0.3f, y, z + rng.nextFloat() * 0.6f - 0.3f,
                    rng.nextFloat() * 1.4f - 0.7f, 1.2f + rng.nextFloat() * 1.2f, rng.nextFloat() * 1.4f - 0.7f,
                    emojis[rng.nextInt(emojis.size)], 0, life, life, 0.38f + rng.nextFloat() * 0.2f
                )
            )
        }
    }

    private fun splash(x: Float, z: Float) {
        for (i in 0 until 14) {
            val a = rng.nextFloat() * 2f * PI.toFloat()
            val s = 0.8f + rng.nextFloat() * 1.4f
            particles.add(
                Particle(
                    x, 0.15f, z, cos(a) * s, 2f + rng.nextFloat() * 2f, sin(a) * s,
                    null, 0xFF6D4C41.toInt(), 0.7f, 0.7f, 0.07f
                )
            )
        }
    }

    private fun emit(sfx: Sfx, volume: Float) {
        project(pigX, 0.6f, pigZ)
        val pan = if (width > 0) ((px / width) * 2f - 1f).coerceIn(-1f, 1f) else 0f
        val near = (11f / pd).coerceIn(0.55f, 1f)
        listener?.onSound(sfx, pan * 0.8f, volume * near)
    }

    // =====================================================================
    // Camara y proyeccion
    // =====================================================================

    private var cameraRestored = false

    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) {
        super.onSizeChanged(w, h, oldw, oldh)
        if (w == 0 || h == 0) return
        // En vertical el lado largo del corral va de arriba a abajo para aprovechar la pantalla
        if (!cameraRestored) yaw = if (h > w) 1.82f else 0.35f
        // Encajar el corral (con la valla) en el hueco libre entre la barra de arriba y la de abajo
        val dpx = resources.displayMetrics.density
        val topReserve = 150f * dpx
        val bottomReserve = 190f * dpx
        val availH = max(h - topReserve - bottomReserve, h * 0.45f)
        focal = 1f
        cx = 0f
        cy = 0f
        updateCamera()
        var minX = Float.MAX_VALUE
        var maxX = -Float.MAX_VALUE
        var minY = Float.MAX_VALUE
        var maxY = -Float.MAX_VALUE
        for (x in floatArrayOf(-HX - 0.1f, HX + 0.1f)) for (z in floatArrayOf(-HZ - 0.1f, HZ + 0.1f)) for (y in floatArrayOf(0f, 1f)) {
            project(x, y, z)
            minX = min(minX, px); maxX = max(maxX, px)
            minY = min(minY, py); maxY = max(maxY, py)
        }
        focal = min(w * 0.94f / (maxX - minX), availH / (maxY - minY))
        cx = w / 2f - focal * (minX + maxX) / 2f
        val centerY = topReserve + availH / 2f
        cy = centerY - focal * (minY + maxY) / 2f
    }

    private fun updateCamera() {
        cosY = cos(yaw)
        sinY = sin(yaw)
        cosP = cos(pitch)
        sinP = sin(pitch)
        camY = camDist * sinP
        camZ = -camDist * cosP
    }

    /** Proyecta un punto del mundo; deja el resultado en px, py (pantalla) y pd (profundidad). */
    private fun project(x: Float, y: Float, z: Float) {
        val rx = x * cosY - z * sinY
        val rz = x * sinY + z * cosY
        val dy = y - camY
        val dz = rz - camZ
        val fwd = -dy * sinP + dz * cosP
        val up = dy * cosP + dz * sinP
        pd = max(fwd, 0.1f)
        px = cx + focal * rx / pd
        py = cy - focal * up / pd
    }

    private fun depthOf(x: Float, y: Float, z: Float): Float {
        project(x, y, z)
        return pd
    }

    /** Convierte un toque en pantalla a un punto del suelo (y = 0). Devuelve null si mira al cielo. */
    private fun screenToGround(sx: Float, sy: Float): FloatArray? {
        val dxc = (sx - cx) / focal
        val dyc = -(sy - cy) / focal
        // direccion en el espacio rotado por la guinada
        val dirX = dxc
        val dirY = dyc * cosP - sinP
        val dirZ = dyc * sinP + cosP
        if (dirY >= -0.001f) return null
        val t = -camY / dirY
        val rx = dirX * t
        val rz = camZ + dirZ * t
        // deshacer la guinada
        val x = rx * cosY + rz * sinY
        val z = -rx * sinY + rz * cosY
        return floatArrayOf(x, z)
    }

    // =====================================================================
    // Render
    // =====================================================================

    private fun render(canvas: Canvas) {
        updateCamera()
        drawGround(canvas)
        prims.clear()
        addFence()
        addTrough()
        addPig()
        addFood()
        addParticles()
        addButterfly()
        prims.sortByDescending { it.depth }
        for (p in prims) p.draw(canvas)
    }

    private fun drawGround(canvas: Canvas) {
        // Pradera
        fill.shader = LinearGradient(
            0f, 0f, 0f, height.toFloat(),
            0xFF9CCC65.toInt(), 0xFF689F38.toInt(), Shader.TileMode.CLAMP
        )
        canvas.drawRect(0f, 0f, width.toFloat(), height.toFloat(), fill)
        fill.shader = null

        // Matas de hierba
        stroke.color = 0xFF558B2F.toInt()
        for (i in 0 until grassTufts.size / 2) {
            val x = grassTufts[i * 2]
            val z = grassTufts[i * 2 + 1]
            project(x, 0f, z)
            val bx = px
            val by = py
            val s = focal * 0.09f / pd
            stroke.strokeWidth = max(1f, s * 0.35f)
            canvas.drawLine(bx, by, bx - s * 0.6f, by - s * 1.4f, stroke)
            canvas.drawLine(bx, by, bx, by - s * 1.8f, stroke)
            canvas.drawLine(bx, by, bx + s * 0.6f, by - s * 1.4f, stroke)
        }
        for (i in 0 until flowers.size / 2) {
            project(flowers[i * 2], 0f, flowers[i * 2 + 1])
            val r = focal * 0.06f / pd
            fill.color = flowerColors[i % flowerColors.size]
            canvas.drawCircle(px, py, r, fill)
            fill.color = 0xFFFFA000.toInt()
            canvas.drawCircle(px, py, r * 0.4f, fill)
        }

        // Suelo del corral (tierra con paja)
        path.reset()
        project(-HX, 0f, -HZ); path.moveTo(px, py)
        project(HX, 0f, -HZ); path.lineTo(px, py)
        project(HX, 0f, HZ); path.lineTo(px, py)
        project(-HX, 0f, HZ); path.lineTo(px, py)
        path.close()
        fill.color = 0xFFD7B98E.toInt()
        canvas.drawPath(path, fill)

        stroke.color = 0xFFF2DC9B.toInt()
        for (i in 0 until strawBits.size / 4) {
            project(strawBits[i * 4], 0f, strawBits[i * 4 + 1])
            val x0 = px
            val y0 = py
            stroke.strokeWidth = max(1f, focal * 0.025f / pd)
            project(strawBits[i * 4 + 2], 0f, strawBits[i * 4 + 3])
            canvas.drawLine(x0, y0, px, py, stroke)
        }

        // Charco de barro
        path.reset()
        for (i in 0 until MUD_POINTS) {
            project(mudShape[i * 2], 0f, mudShape[i * 2 + 1])
            if (i == 0) path.moveTo(px, py) else path.lineTo(px, py)
        }
        path.close()
        fill.color = 0xFF6D4C41.toInt()
        canvas.drawPath(path, fill)
        path.reset()
        for (i in 0 until MUD_POINTS) {
            val x = MUD_X + (mudShape[i * 2] - MUD_X) * 0.6f - 0.15f
            val z = MUD_Z + (mudShape[i * 2 + 1] - MUD_Z) * 0.55f + 0.1f
            project(x, 0f, z)
            if (i == 0) path.moveTo(px, py) else path.lineTo(px, py)
        }
        path.close()
        fill.color = 0xFF8D6E63.toInt()
        canvas.drawPath(path, fill)
        // burbujas del barro
        val t = butterflyT
        fill.color = 0x66FFFFFF
        for (i in 0 until 3) {
            val ph = (t * 0.7f + i * 0.33f) % 1f
            project(MUD_X - 0.4f + i * 0.4f, 0f, MUD_Z + 0.15f * sin(i * 2f))
            canvas.drawCircle(px, py, focal * 0.05f * ph / pd, fill)
        }

        // Sombras sobre el suelo
        drawShadow(canvas, pigX, pigZ, heading, 0.95f, 0.55f, 1f / (1f + pigY * 0.6f))
        for (f in foods) drawShadow(canvas, f.x, f.z, 0f, 0.18f, 0.18f, 1f / (1f + f.y * 0.3f))
    }

    private fun drawShadow(canvas: Canvas, x: Float, z: Float, h: Float, ra: Float, rl: Float, k: Float) {
        path.reset()
        val ch = cos(h)
        val sh = sin(h)
        for (i in 0 until 18) {
            val a = i * 2f * PI.toFloat() / 18
            val la = cos(a) * ra * k
            val ll = sin(a) * rl * k
            project(x + la * ch - ll * sh, 0f, z + la * sh + ll * ch)
            if (i == 0) path.moveTo(px, py) else path.lineTo(px, py)
        }
        path.close()
        fill.color = Color.argb((70 * k).toInt(), 40, 25, 10)
        canvas.drawPath(path, fill)
    }

    // ---------- Cajas 3D (vallas, bebedero) ----------

    private val boxPts = FloatArray(8 * 3)
    private val faceIdx = arrayOf(
        intArrayOf(4, 5, 6, 7), // arriba
        intArrayOf(0, 1, 5, 4), // -z
        intArrayOf(2, 3, 7, 6), // +z
        intArrayOf(1, 2, 6, 5), // +x
        intArrayOf(3, 0, 4, 7)  // -x
    )
    private val faceNormals = arrayOf(
        floatArrayOf(0f, 1f, 0f),
        floatArrayOf(0f, 0f, -1f),
        floatArrayOf(0f, 0f, 1f),
        floatArrayOf(1f, 0f, 0f),
        floatArrayOf(-1f, 0f, 0f)
    )

    /** Anade una caja alineada a los ejes como primitiva (caras visibles con luz de Lambert). */
    private fun addBox(
        x0: Float, y0: Float, z0: Float, x1: Float, y1: Float, z1: Float,
        color: Int, topColor: Int = color
    ) {
        val pts = floatArrayOf(
            x0, y0, z0, x1, y0, z0, x1, y0, z1, x0, y0, z1,
            x0, y1, z0, x1, y1, z0, x1, y1, z1, x0, y1, z1
        )
        val ccx = (x0 + x1) / 2
        val ccy = (y0 + y1) / 2
        val ccz = (z0 + z1) / 2
        // Posicion de la camara en el mundo (deshaciendo la guinada)
        val camWX = camZ * sinY
        val camWZ = camZ * cosY
        val screen = FloatArray(16)
        for (i in 0 until 8) {
            project(pts[i * 3], pts[i * 3 + 1], pts[i * 3 + 2])
            screen[i * 2] = px
            screen[i * 2 + 1] = py
        }
        val visible = ArrayList<Pair<IntArray, Int>>(3)
        for (f in faceIdx.indices) {
            val n = faceNormals[f]
            // punto de la cara
            val fx = ccx + n[0] * (x1 - x0) / 2
            val fy = ccy + n[1] * (y1 - y0) / 2
            val fz = ccz + n[2] * (z1 - z0) / 2
            val dot = n[0] * (camWX - fx) + n[1] * (camY - fy) + n[2] * (camWZ - fz)
            if (dot > 0f) {
                val light = 0.55f + 0.45f * max(0f, n[0] * LX + n[1] * LY + n[2] * LZ)
                val base = if (f == 0) topColor else color
                visible.add(faceIdx[f] to shade(base, light))
            }
        }
        val depth = depthOf(ccx, ccy, ccz)
        prims.add(Prim(depth) { c ->
            for ((idx, col) in visible) {
                path.reset()
                path.moveTo(screen[idx[0] * 2], screen[idx[0] * 2 + 1])
                for (k in 1 until 4) path.lineTo(screen[idx[k] * 2], screen[idx[k] * 2 + 1])
                path.close()
                fill.color = col
                c.drawPath(path, fill)
                stroke.color = 0x33000000
                stroke.strokeWidth = 1.2f
                c.drawPath(path, stroke)
            }
        })
    }

    private fun addFence() {
        val wood = 0xFFA1683A.toInt()
        val woodTop = 0xFFC48A55.toInt()
        val post = 0.09f
        val h = 1.0f
        val nx = 6
        val nz = 4
        // postes
        for (i in 0..nx) {
            val x = -HX + i * (2 * HX / nx)
            addBox(x - post, 0f, -HZ - post, x + post, h, -HZ + post, wood, woodTop)
            addBox(x - post, 0f, HZ - post, x + post, h, HZ + post, wood, woodTop)
        }
        for (j in 1 until nz) {
            val z = -HZ + j * (2 * HZ / nz)
            addBox(-HX - post, 0f, z - post, -HX + post, h, z + post, wood, woodTop)
            addBox(HX - post, 0f, z - post, HX + post, h, z + post, wood, woodTop)
        }
        // travesanos
        val t = 0.04f
        for (yr in floatArrayOf(0.4f, 0.78f)) {
            for (i in 0 until nx) {
                val xa = -HX + i * (2 * HX / nx) + post
                val xb = -HX + (i + 1) * (2 * HX / nx) - post
                addBox(xa, yr - 0.07f, -HZ - t, xb, yr + 0.07f, -HZ + t, wood, woodTop)
                addBox(xa, yr - 0.07f, HZ - t, xb, yr + 0.07f, HZ + t, wood, woodTop)
            }
            for (j in 0 until nz) {
                val za = -HZ + j * (2 * HZ / nz) + post
                val zb = -HZ + (j + 1) * (2 * HZ / nz) - post
                addBox(-HX - t, yr - 0.07f, za, -HX + t, yr + 0.07f, zb, wood, woodTop)
                addBox(HX - t, yr - 0.07f, za, HX + t, yr + 0.07f, zb, wood, woodTop)
            }
        }
    }

    private fun addTrough() {
        val x0 = TROUGH_X - TROUGH_HW
        val x1 = TROUGH_X + TROUGH_HW
        val z0 = TROUGH_Z - TROUGH_HD
        val z1 = TROUGH_Z + TROUGH_HD
        val wood = 0xFF8D5A2B.toInt()
        val w = 0.08f
        val hh = 0.42f
        addBox(x0, 0f, z0, x1, hh, z0 + w, wood)
        addBox(x0, 0f, z1 - w, x1, hh, z1, wood)
        addBox(x0, 0f, z0 + w, x0 + w, hh, z1 - w, wood)
        addBox(x1 - w, 0f, z0 + w, x1, hh, z1 - w, wood)
        // agua
        val wy = hh - 0.08f
        val sx = FloatArray(8)
        project(x0 + w, wy, z0 + w); sx[0] = px; sx[1] = py
        project(x1 - w, wy, z0 + w); sx[2] = px; sx[3] = py
        project(x1 - w, wy, z1 - w); sx[4] = px; sx[5] = py
        project(x0 + w, wy, z1 - w); sx[6] = px; sx[7] = py
        val ripple = butterflyT
        project(TROUGH_X + 0.3f * sin(ripple), wy, TROUGH_Z)
        val rx = px
        val ry = py
        val rr = focal * 0.12f * (1f + (ripple * 0.8f) % 1f) / pd
        val d = depthOf(TROUGH_X, 0f, TROUGH_Z) + 0.01f
        prims.add(Prim(d) { c ->
            path.reset()
            path.moveTo(sx[0], sx[1]); path.lineTo(sx[2], sx[3]); path.lineTo(sx[4], sx[5]); path.lineTo(sx[6], sx[7])
            path.close()
            fill.color = 0xFF4FC3F7.toInt()
            c.drawPath(path, fill)
            stroke.color = 0x88FFFFFF.toInt()
            stroke.strokeWidth = 2f
            c.drawOval(rx - rr, ry - rr * 0.5f, rx + rr, ry + rr * 0.5f, stroke)
        })
    }

    // ---------- Cerdito ----------

    private fun localToWorld(a: Float, l: Float, y: Float, out: FloatArray) {
        val ch = cos(heading)
        val sh = sin(heading)
        out[0] = pigX + a * ch - l * sh
        out[1] = pigY + y
        out[2] = pigZ + a * sh + l * ch
    }

    private val tmp = FloatArray(3)

    private fun addSphere(a: Float, l: Float, y: Float, r: Float, color: Int, squashY: Float = 1f) {
        localToWorld(a, l, y, tmp)
        project(tmp[0], tmp[1], tmp[2])
        val sx = px
        val sy = py
        val sr = focal * r / pd
        val depth = pd
        val light = lighten(color, 0.45f)
        val dark = shade(color, 0.62f)
        prims.add(Prim(depth) { c ->
            fill.shader = RadialGradient(
                sx - sr * 0.35f, sy - sr * 0.45f, sr * 1.45f,
                intArrayOf(light, color, dark), floatArrayOf(0f, 0.5f, 1f), Shader.TileMode.CLAMP
            )
            c.drawOval(sx - sr, sy - sr * squashY, sx + sr, sy + sr * squashY, fill)
            fill.shader = null
        })
    }

    private fun addPig() {
        val bob = abs(sin(walkPhase)) * 0.04f * min(1f, speedNow)
        val pink = lerpColor(0xFFF8A5C2.toInt(), 0xFF7B5236.toInt(), muddy * 0.75f)
        val pinkDark = lerpColor(0xFFE57397.toInt(), 0xFF5D3A22.toInt(), muddy * 0.7f)
        val snoutCol = lerpColor(0xFFF06292.toInt(), 0xFF6D4C41.toInt(), muddy * 0.5f)
        val airborne = pigY > 0.02f

        // Patas (detras de todo lo demas en su zona: las ordena su propia profundidad)
        val legs = arrayOf(
            floatArrayOf(0.38f, 0.22f, 0f), floatArrayOf(0.38f, -0.22f, PI.toFloat()),
            floatArrayOf(-0.36f, 0.22f, PI.toFloat()), floatArrayOf(-0.36f, -0.22f, 0f)
        )
        for (leg in legs) {
            val swing = if (airborne) 0.12f * (if (leg[0] > 0) 1f else -1f) else sin(walkPhase + leg[2]) * 0.16f * min(1f, speedNow)
            val lift = if (airborne) 0.12f else max(0f, cos(walkPhase + leg[2])) * 0.08f * min(1f, speedNow)
            localToWorld(leg[0], leg[1], 0.45f + bob, tmp)
            project(tmp[0], tmp[1], tmp[2])
            val hx = px
            val hy = py
            localToWorld(leg[0] + swing, leg[1], lift, tmp)
            project(tmp[0], tmp[1], tmp[2])
            val fx = px
            val fy = py
            val wdt = focal * 0.13f / pd
            val d = pd + 0.02f
            prims.add(Prim(d) { c ->
                stroke.color = pinkDark
                stroke.strokeWidth = wdt
                c.drawLine(hx, hy, fx, fy, stroke)
                fill.color = 0xFF5D4037.toInt()
                c.drawCircle(fx, fy, wdt * 0.5f, fill)
            })
        }

        // Cuerpo: tres esferas solapadas
        addSphere(-0.38f, 0f, 0.62f + bob, 0.44f, pink)
        addSphere(0.0f, 0f, 0.66f + bob, 0.48f, pink)
        addSphere(0.36f, 0f, 0.64f + bob, 0.44f, pink)

        // Cabeza, hocico, ojos, orejas
        val headA = 0.78f
        val headY = 0.8f + bob
        addSphere(headA, 0f, headY, 0.34f, pink)
        addSphere(headA + 0.3f, 0f, headY - 0.06f, 0.15f, snoutCol, 0.85f)
        for (side in floatArrayOf(-1f, 1f)) {
            // fosas nasales
            localToWorld(headA + 0.44f, side * 0.055f, headY - 0.05f, tmp)
            project(tmp[0], tmp[1], tmp[2])
            val nx = px
            val ny = py
            val nr = focal * 0.03f / pd
            prims.add(Prim(pd - 0.01f) { c ->
                fill.color = 0xFF880E4F.toInt()
                c.drawOval(nx - nr, ny - nr * 1.3f, nx + nr, ny + nr * 1.3f, fill)
            })
            // ojos
            localToWorld(headA + 0.24f, side * 0.16f, headY + 0.12f, tmp)
            project(tmp[0], tmp[1], tmp[2])
            val ex = px
            val ey = py
            val er = focal * 0.05f / pd
            val closed = blinking > 0f || happy > 1.2f
            prims.add(Prim(pd - 0.01f) { c ->
                if (closed) {
                    stroke.color = 0xFF3E2723.toInt()
                    stroke.strokeWidth = er * 0.45f
                    c.drawArc(ex - er, ey - er * 0.6f, ex + er, ey + er * 0.6f, 200f, 140f, false, stroke)
                } else {
                    fill.color = 0xFF212121.toInt()
                    c.drawCircle(ex, ey, er, fill)
                    fill.color = Color.WHITE
                    c.drawCircle(ex - er * 0.3f, ey - er * 0.35f, er * 0.35f, fill)
                }
            })
            // orejas (triangulos que aletean)
            val flap = earFlap * (if (side > 0) 1f else -1f) + earFlap
            val e = FloatArray(6)
            localToWorld(headA - 0.02f, side * 0.12f, headY + 0.27f, tmp)
            project(tmp[0], tmp[1], tmp[2]); e[0] = px; e[1] = py
            localToWorld(headA - 0.12f, side * 0.3f, headY + 0.2f, tmp)
            project(tmp[0], tmp[1], tmp[2]); e[2] = px; e[3] = py
            localToWorld(headA + 0.14f, side * 0.34f, headY + 0.36f + flap, tmp)
            project(tmp[0], tmp[1], tmp[2]); e[4] = px; e[5] = py
            prims.add(Prim(pd - 0.02f) { c ->
                path.reset()
                path.moveTo(e[0], e[1]); path.lineTo(e[2], e[3]); path.lineTo(e[4], e[5]); path.close()
                fill.color = pinkDark
                c.drawPath(path, fill)
                stroke.color = shade(pinkDark, 0.8f)
                stroke.strokeWidth = 1.5f
                c.drawPath(path, stroke)
            })
        }

        // Rabito en espiral
        val tail = Path()
        var tailDepth = 0f
        for (i in 0..16) {
            val t = i / 16f
            val ang = t * 4f * PI.toFloat() + tailWag
            localToWorld(-0.8f - 0.12f * t, 0.07f * cos(ang) * (1f - 0.3f * t), 0.72f + bob + 0.07f * sin(ang), tmp)
            project(tmp[0], tmp[1], tmp[2])
            if (i == 0) tail.moveTo(px, py) else tail.lineTo(px, py)
            tailDepth = pd
        }
        val tw = focal * 0.035f / tailDepth
        prims.add(Prim(tailDepth) { c ->
            stroke.color = pinkDark
            stroke.strokeWidth = tw
            c.drawPath(tail, stroke)
        })

        // Lazo en la cabeza
        if (hasBow) {
            val s = bowPop
            val b = FloatArray(10)
            localToWorld(headA - 0.08f, 0f, headY + 0.33f, tmp); project(tmp[0], tmp[1], tmp[2]); b[0] = px; b[1] = py
            val bd = pd - 0.05f
            localToWorld(headA - 0.08f, 0.2f * s, headY + 0.42f * s + 0.33f * (1 - s), tmp); project(tmp[0], tmp[1], tmp[2]); b[2] = px; b[3] = py
            localToWorld(headA - 0.08f, 0.2f * s, headY + 0.24f, tmp); project(tmp[0], tmp[1], tmp[2]); b[4] = px; b[5] = py
            localToWorld(headA - 0.08f, -0.2f * s, headY + 0.42f * s + 0.33f * (1 - s), tmp); project(tmp[0], tmp[1], tmp[2]); b[6] = px; b[7] = py
            localToWorld(headA - 0.08f, -0.2f * s, headY + 0.24f, tmp); project(tmp[0], tmp[1], tmp[2]); b[8] = px; b[9] = py
            val br = focal * 0.05f / bd
            prims.add(Prim(bd) { c ->
                fill.color = 0xFFE91E63.toInt()
                path.reset()
                path.moveTo(b[0], b[1]); path.lineTo(b[2], b[3]); path.lineTo(b[4], b[5]); path.close()
                path.moveTo(b[0], b[1]); path.lineTo(b[6], b[7]); path.lineTo(b[8], b[9]); path.close()
                c.drawPath(path, fill)
                fill.color = 0xFFAD1457.toInt()
                c.drawCircle(b[0], b[1], br, fill)
            })
        }
    }

    private fun addFood() {
        for (f in foods) {
            val bounce = if (f.landed) 0.04f * sin(f.age * 6f) else 0f
            project(f.x, f.y + bounce, f.z)
            val sx = px
            val sy = py
            val size = focal * 0.42f / pd
            prims.add(Prim(pd) { c ->
                textPaint.textSize = size
                textPaint.alpha = 255
                c.drawText(f.emoji, sx, sy + size * 0.35f, textPaint)
            })
        }
    }

    private fun addParticles() {
        for (p in particles) {
            project(p.x, p.y, p.z)
            val sx = px
            val sy = py
            val k = (p.life / p.maxLife).coerceIn(0f, 1f)
            val txt = p.text
            if (txt != null) {
                val size = focal * p.size / pd
                val alpha = (255 * min(1f, k * 2f)).toInt()
                prims.add(Prim(pd) { c ->
                    textPaint.textSize = size
                    textPaint.alpha = alpha
                    c.drawText(txt, sx, sy, textPaint)
                    textPaint.alpha = 255
                })
            } else {
                val r = focal * p.size / pd
                val col = p.color
                prims.add(Prim(pd) { c ->
                    fill.color = col
                    c.drawCircle(sx, sy, r, fill)
                })
            }
        }
    }

    private fun addButterfly() {
        val t = butterflyT * 0.35f
        val bx = 3.2f * sin(t) + 0.8f * sin(t * 2.3f)
        val bz = 2.2f * cos(t * 0.8f)
        val by = 1.6f + 0.35f * sin(t * 5f)
        val flap = abs(sin(butterflyT * 16f))
        // sombra
        project(bx, 0f, bz)
        val shx = px
        val shy = py
        val shr = focal * 0.08f / pd
        project(bx, by, bz)
        val sx = px
        val sy = py
        val s = focal * 0.14f / pd
        val d = pd
        prims.add(Prim(d) { c ->
            fill.color = 0x33000000
            c.drawOval(shx - shr, shy - shr * 0.5f, shx + shr, shy + shr * 0.5f, fill)
            fill.color = 0xFFFFB300.toInt()
            val w = s * (0.25f + 0.75f * flap)
            c.drawOval(sx - w, sy - s * 0.6f, sx, sy + s * 0.3f, fill)
            c.drawOval(sx, sy - s * 0.6f, sx + w, sy + s * 0.3f, fill)
            fill.color = 0xFF4E342E.toInt()
            c.drawOval(sx - s * 0.08f, sy - s * 0.5f, sx + s * 0.08f, sy + s * 0.35f, fill)
        })
    }

    // =====================================================================
    // Gestos
    // =====================================================================

    override fun onTouchEvent(event: MotionEvent): Boolean {
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                parent?.requestDisallowInterceptTouchEvent(true)
                downX = event.x
                downY = event.y
                lastX = event.x
                lastY = event.y
                downTime = event.eventTime
                dragging = false
                yawVelocity = 0f
                return true
            }
            MotionEvent.ACTION_MOVE -> {
                if (!dragging && hypot(event.x - downX, event.y - downY) > touchSlop) dragging = true
                if (dragging) {
                    val dx = event.x - lastX
                    val dy = event.y - lastY
                    yaw += dx * 0.009f
                    yawVelocity = dx * 0.009f * 60f
                    pitch = (pitch + dy * 0.004f).coerceIn(0.6f, 1.25f)
                    lastX = event.x
                    lastY = event.y
                }
                return true
            }
            MotionEvent.ACTION_UP -> {
                parent?.requestDisallowInterceptTouchEvent(false)
                if (!dragging && event.eventTime - downTime < 500) handleTap(event.x, event.y)
                dragging = false
                return true
            }
            MotionEvent.ACTION_CANCEL -> {
                parent?.requestDisallowInterceptTouchEvent(false)
                dragging = false
                return true
            }
        }
        return super.onTouchEvent(event)
    }

    private fun handleTap(sx: Float, sy: Float) {
        updateCamera()
        // ¿Ha tocado al cerdito? (centro del cuerpo o cabeza)
        localToWorld(0f, 0f, 0.66f, tmp)
        project(tmp[0], tmp[1], tmp[2])
        val bodyX = px
        val bodyY = py
        val bodyR = focal * 0.95f / pd
        localToWorld(0.85f, 0f, 0.8f, tmp)
        project(tmp[0], tmp[1], tmp[2])
        val headX = px
        val headY = py
        val headR = focal * 0.55f / pd
        if (hypot(sx - bodyX, sy - bodyY) < bodyR || hypot(sx - headX, sy - headY) < headR) {
            jump(3.4f)
            happy = 1.6f
            emit(if (rng.nextFloat() < 0.2f) Sfx.SQUEAL else Sfx.OINK, 1f)
            burst(pigX, 1.3f, pigZ, arrayOf("❤️", "⭐", "💖"), 7)
            listener?.onPigTapped()
            performClick()
            return
        }
        val g = screenToGround(sx, sy) ?: return
        val gx = g[0]
        val gz = g[1]
        if (abs(gx) < HX && abs(gz) < HZ) {
            targetX = gx.coerceIn(-HX + 0.8f, HX - 0.8f)
            targetZ = gz.coerceIn(-HZ + 0.8f, HZ - 0.8f)
            targetSpeed = 2.0f
            hasTarget = true
            goingToDrink = false
            idleTimer = 0f
            emit(Sfx.SNORT, 0.7f)
            // marca donde se toco
            for (i in 0 until 6) {
                val a = i * PI.toFloat() / 3f
                particles.add(Particle(gx, 0.05f, gz, cos(a) * 0.9f, 0.6f, sin(a) * 0.9f, null, 0xCCFFFFFF.toInt(), 0.4f, 0.4f, 0.04f))
            }
        }
    }

    override fun performClick(): Boolean {
        super.performClick()
        return true
    }

    // =====================================================================
    // Utilidades de color
    // =====================================================================

    private fun shade(c: Int, k: Float): Int = Color.argb(
        Color.alpha(c),
        (Color.red(c) * k).toInt().coerceIn(0, 255),
        (Color.green(c) * k).toInt().coerceIn(0, 255),
        (Color.blue(c) * k).toInt().coerceIn(0, 255)
    )

    private fun lighten(c: Int, k: Float): Int = Color.argb(
        Color.alpha(c),
        (Color.red(c) + (255 - Color.red(c)) * k).toInt(),
        (Color.green(c) + (255 - Color.green(c)) * k).toInt(),
        (Color.blue(c) + (255 - Color.blue(c)) * k).toInt()
    )

    private fun lerpColor(a: Int, b: Int, t: Float): Int {
        val k = t.coerceIn(0f, 1f)
        return Color.argb(
            255,
            (Color.red(a) + (Color.red(b) - Color.red(a)) * k).toInt(),
            (Color.green(a) + (Color.green(b) - Color.green(a)) * k).toInt(),
            (Color.blue(a) + (Color.blue(b) - Color.blue(a)) * k).toInt()
        )
    }

    companion object {
        const val HX = 3.5f
        const val HZ = 2.5f
        const val MUD_X = -1.7f
        const val MUD_Z = 0.9f
        const val MUD_RX = 1.05f
        const val MUD_RZ = 0.75f
        const val MUD_POINTS = 28
        const val TROUGH_X = 2.2f
        const val TROUGH_Z = 1.75f
        const val TROUGH_HW = 0.75f
        const val TROUGH_HD = 0.3f

        // Direccion de la luz (normalizada aprox.): arriba-izquierda-delante
        private const val LX = -0.45f
        private const val LY = 0.8f
        private const val LZ = -0.4f
    }
}
