package com.brayan.cerditojugueton

import android.app.Activity
import android.media.AudioAttributes
import android.media.SoundPool
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.View
import android.view.WindowInsets
import android.view.WindowInsetsController
import android.widget.ProgressBar
import android.widget.TextView
import kotlin.random.Random

class MainActivity : Activity(), CorralView.Listener {

    private lateinit var soundPool: SoundPool
    private val sounds = HashMap<CorralView.Sfx, List<Int>>()

    private lateinit var corral: CorralView
    private lateinit var statusText: TextView
    private lateinit var statsText: TextView
    private lateinit var starsText: TextView
    private lateinit var bellyProgress: ProgressBar

    private val handler = Handler(Looper.getMainLooper())
    private var oinks = 0
    private var comidas = 0
    private var juegos = 0
    private var stars = 0

    private val happyPhrases = listOf("¡Oink!", "¡Hola! 🐷", "¡Uiiiii!", "¡Qué divertido!", "¡Oink oink!")
    private val foodNames = listOf("manzana", "zanahoria", "maíz")

    /** La pancita se va vaciando poco a poco mientras la app esta abierta. */
    private val hungerTick = object : Runnable {
        override fun run() {
            bellyProgress.progress = (bellyProgress.progress - 1).coerceAtLeast(0)
            if (bellyProgress.progress == 20) statusText.text = "¡Tengo hambre! 🍎🥕🌽"
            handler.postDelayed(this, 5000)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_main)

        corral = findViewById(R.id.corral)
        statusText = findViewById(R.id.statusText)
        statsText = findViewById(R.id.statsText)
        starsText = findViewById(R.id.starsText)
        bellyProgress = findViewById(R.id.bellyProgress)
        corral.listener = this
        enterFullscreen()
        keepClearOfNotch(findViewById(R.id.topBar))

        initSounds()

        if (savedInstanceState != null) {
            oinks = savedInstanceState.getInt(KEY_OINKS, 0)
            comidas = savedInstanceState.getInt(KEY_COMIDAS, 0)
            juegos = savedInstanceState.getInt(KEY_JUEGOS, 0)
            stars = savedInstanceState.getInt(KEY_STARS, 0)
            bellyProgress.progress = savedInstanceState.getInt(KEY_BELLY, 45)
            corral.restoreState(savedInstanceState)
        }
        updateStats()

        findViewById<View>(R.id.feedAppleButton).setOnClickListener { throwFood("🍎", 0) }
        findViewById<View>(R.id.feedCarrotButton).setOnClickListener { throwFood("🥕", 1) }
        findViewById<View>(R.id.feedCornButton).setOnClickListener { throwFood("🌽", 2) }

        listOf(
            findViewById<TextView>(R.id.balloonPink) to "rosa",
            findViewById<TextView>(R.id.balloonYellow) to "amarillo",
            findViewById<TextView>(R.id.balloonBlue) to "azul"
        ).forEachIndexed { index, (view, colorName) ->
            view.setOnClickListener { popBalloon(view, colorName) }
            view.animate().translationY(-10f).setDuration(650L + index * 130L).start()
            startBalloonBob(view, 650L + index * 130L)
        }

        findViewById<View>(R.id.playButton).setOnClickListener {
            juegos++
            addStar()
            play(CorralView.Sfx.SQUEAL, 0f, 0.95f)
            corral.spin()
            statusText.text = "¡A dar vueltas! ¡Uiiiii!"
            updateStats()
        }
    }

    override fun onResume() {
        super.onResume()
        corral.resume()
        handler.postDelayed(hungerTick, 5000)
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) enterFullscreen()
    }

    /** Pantalla completa inmersiva: barras del sistema ocultas (se ven deslizando desde el borde). */
    private fun enterFullscreen() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            @Suppress("DEPRECATION")
            window.setDecorFitsSystemWindows(false)
            window.insetsController?.let {
                it.hide(WindowInsets.Type.systemBars())
                it.systemBarsBehavior = WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
            }
        } else {
            @Suppress("DEPRECATION")
            window.decorView.systemUiVisibility = (View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
                or View.SYSTEM_UI_FLAG_FULLSCREEN
                or View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                or View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                or View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
                or View.SYSTEM_UI_FLAG_LAYOUT_STABLE)
        }
    }

    /** Si el movil tiene muesca/camara en pantalla, baja la barra de arriba para que no quede tapada. */
    private fun keepClearOfNotch(topBar: View) {
        val pad = topBar.paddingTop
        topBar.setOnApplyWindowInsetsListener { v, insets ->
            val cut = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) insets.displayCutout?.safeInsetTop ?: 0 else 0
            v.setPadding(v.paddingLeft, pad + cut, v.paddingRight, v.paddingBottom)
            insets
        }
    }

    override fun onPause() {
        super.onPause()
        corral.pause()
        handler.removeCallbacks(hungerTick)
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putInt(KEY_OINKS, oinks)
        outState.putInt(KEY_COMIDAS, comidas)
        outState.putInt(KEY_JUEGOS, juegos)
        outState.putInt(KEY_STARS, stars)
        outState.putInt(KEY_BELLY, bellyProgress.progress)
        corral.saveState(outState)
    }

    override fun onDestroy() {
        super.onDestroy()
        handler.removeCallbacksAndMessages(null)
        if (::soundPool.isInitialized) soundPool.release()
    }

    // ---------- CorralView.Listener ----------

    override fun onSound(sfx: CorralView.Sfx, pan: Float, volume: Float) = play(sfx, pan, volume)

    override fun onPigTapped() {
        oinks++
        addStar()
        statusText.text = happyPhrases.random()
        updateStats()
    }

    override fun onFoodEaten(kind: Int) {
        comidas++
        addStar()
        bellyProgress.progress = (bellyProgress.progress + FOOD_VALUES[kind]).coerceAtMost(100)
        val food = foodNames[kind]
        statusText.text = when {
            bellyProgress.progress >= 100 -> "¡Estoy llenito! 🐷"
            bellyProgress.progress >= 70 -> "¡Ñam ñam! ¡Qué delicia de $food!"
            else -> "¡Ñam! ¡Me gusta el $food!"
        }
        if (bellyProgress.progress >= 100) {
            handler.postDelayed({ play(CorralView.Sfx.HAPPY, 0f, 0.9f) }, 700)
        }
        updateStats()
    }

    override fun onMessage(text: String) {
        statusText.text = text
    }

    // ---------- Acciones ----------

    private fun throwFood(emoji: String, kind: Int) {
        corral.dropFood(emoji, kind)
        statusText.text = "¡Ahí va ${foodNames[kind]}! $emoji"
    }

    private fun popBalloon(balloon: TextView, colorName: String) {
        if (balloon.tag as? Boolean == true) return
        balloon.tag = true
        juegos++
        addStar()
        play(CorralView.Sfx.POP, 0f, 1f)
        handler.postDelayed({ play(CorralView.Sfx.HAPPY, 0f, 0.9f) }, 180)
        corral.celebrate()
        statusText.text = "¡PUM! ¡Globo $colorName!"
        updateStats()
        balloon.animate().scaleX(0.05f).scaleY(0.05f).setDuration(130).withEndAction {
            balloon.visibility = View.INVISIBLE
            balloon.postDelayed({
                balloon.tag = false
                balloon.visibility = View.VISIBLE
                balloon.animate().scaleX(1f).scaleY(1f).setDuration(250).start()
            }, 1800)
        }.start()
    }

    private fun startBalloonBob(view: View, period: Long) {
        val up = Runnable {
            if (!isFinishing) {
                view.animate().translationY(if (view.translationY < -5f) 0f else -10f).setDuration(period).start()
            }
        }
        val loop = object : Runnable {
            override fun run() {
                up.run()
                handler.postDelayed(this, period)
            }
        }
        handler.postDelayed(loop, period)
    }

    // ---------- Sonido ----------

    private fun initSounds() {
        val attributes = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_GAME)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        soundPool = SoundPool.Builder().setMaxStreams(8).setAudioAttributes(attributes).build()
        fun load(vararg ids: Int) = ids.map { soundPool.load(this, it, 1) }
        sounds[CorralView.Sfx.OINK] = load(R.raw.oink_1, R.raw.oink_2, R.raw.oink_3)
        sounds[CorralView.Sfx.SNORT] = load(R.raw.snort)
        sounds[CorralView.Sfx.SQUEAL] = load(R.raw.squeal)
        sounds[CorralView.Sfx.MUNCH] = load(R.raw.munch)
        sounds[CorralView.Sfx.SPLASH] = load(R.raw.splash)
        sounds[CorralView.Sfx.HAPPY] = load(R.raw.happy)
        sounds[CorralView.Sfx.POP] = load(R.raw.pop)
        sounds[CorralView.Sfx.DRINK] = load(R.raw.drink)
    }

    /** pan en [-1, 1]: el sonido sale por el lado del corral donde esta el cerdito. */
    private fun play(sfx: CorralView.Sfx, pan: Float, volume: Float) {
        val id = sounds[sfx]?.randomOrNull() ?: return
        if (id == 0) return
        val left = volume * (1f - pan.coerceAtLeast(0f))
        val right = volume * (1f + pan.coerceAtMost(0f))
        val rate = if (sfx == CorralView.Sfx.OINK || sfx == CorralView.Sfx.SNORT) 0.92f + Random.nextFloat() * 0.2f else 1f
        soundPool.play(id, left, right, 1, 0, rate)
    }

    private fun addStar() {
        stars++
        starsText.text = "⭐ $stars"
    }

    private fun updateStats() {
        statsText.text = "Oinks: $oinks - Comidas: $comidas - Juegos: $juegos"
        starsText.text = "⭐ $stars"
    }

    companion object {
        private val FOOD_VALUES = intArrayOf(20, 15, 25)
        private const val KEY_OINKS = "oinks"
        private const val KEY_COMIDAS = "comidas"
        private const val KEY_JUEGOS = "juegos"
        private const val KEY_STARS = "stars"
        private const val KEY_BELLY = "belly"
    }
}
