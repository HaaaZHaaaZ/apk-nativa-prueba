package com.brayan.cerditojugueton

import android.animation.ObjectAnimator
import android.animation.ValueAnimator
import android.app.Activity
import android.media.AudioAttributes
import android.media.SoundPool
import android.os.Bundle
import android.view.Gravity
import android.view.View
import android.widget.Button
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.ProgressBar
import android.widget.TextView
import kotlin.random.Random

class MainActivity : Activity() {

    private lateinit var soundPool: SoundPool
    private var oinkSoundIds: List<Int> = emptyList()
    private var squealSoundId: Int = 0
    private var munchSoundId: Int = 0
    private var popSoundId: Int = 0

    private lateinit var pigImage: ImageView
    private lateinit var bowImage: ImageView
    private lateinit var effectLayer: FrameLayout
    private lateinit var statusText: TextView
    private lateinit var statsText: TextView
    private lateinit var starsText: TextView
    private lateinit var bellyProgress: ProgressBar

    private val idleAnimators = mutableListOf<ObjectAnimator>()

    private var oinks = 0
    private var comidas = 0
    private var juegos = 0
    private var stars = 0

    private val happyPhrases = listOf(
        "¡Oink!",
        "¡Hola! 🐷",
        "¡Uiiiii!",
        "¡Qué divertido!",
        "¡Oink oink!"
    )

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_main)

        pigImage = findViewById(R.id.pigImage)
        bowImage = findViewById(R.id.bowImage)
        effectLayer = findViewById(R.id.effectLayer)
        statusText = findViewById(R.id.statusText)
        statsText = findViewById(R.id.statsText)
        starsText = findViewById(R.id.starsText)
        bellyProgress = findViewById(R.id.bellyProgress)

        initSounds()

        if (savedInstanceState != null) {
            oinks = savedInstanceState.getInt(KEY_OINKS, 0)
            comidas = savedInstanceState.getInt(KEY_COMIDAS, 0)
            juegos = savedInstanceState.getInt(KEY_JUEGOS, 0)
            stars = savedInstanceState.getInt(KEY_STARS, 0)
            bellyProgress.progress = savedInstanceState.getInt(KEY_BELLY, 45)
            if (savedInstanceState.getBoolean(KEY_BOW, false)) {
                bowImage.visibility = View.VISIBLE
                bowImage.scaleX = 1f
                bowImage.scaleY = 1f
            }
            updateStats()
        }

        startIdleAnimations()

        pigImage.setOnClickListener {
            oinks++
            addStar()
            playRandomOink()
            bouncePig()
            spawnParticles(listOf("❤️", "⭐", "💖"))
            statusText.text = happyPhrases.random()
            bellyProgress.progress = (bellyProgress.progress - 1).coerceAtLeast(0)
            updateStats()
        }

        findViewById<Button>(R.id.feedAppleButton).setOnClickListener {
            feedPiggy("🍎", "manzana", 20)
        }
        findViewById<Button>(R.id.feedCarrotButton).setOnClickListener {
            feedPiggy("🥕", "zanahoria", 15)
        }
        findViewById<Button>(R.id.feedCornButton).setOnClickListener {
            feedPiggy("🌽", "maíz", 25)
        }

        val balloons = listOf(
            findViewById<TextView>(R.id.balloonPink) to "rosa",
            findViewById<TextView>(R.id.balloonYellow) to "amarillo",
            findViewById<TextView>(R.id.balloonBlue) to "azul"
        )
        balloons.forEach { (view, colorName) ->
            view.setOnClickListener { popBalloon(view, colorName) }
        }

        findViewById<Button>(R.id.playButton).setOnClickListener {
            juegos++
            addStar()
            if (squealSoundId != 0) {
                soundPool.play(squealSoundId, 0.9f, 0.9f, 1, 0, 1.0f)
            }
            spinPig()
            spawnParticles(listOf("🎈", "⭐", "❤️"))
            statusText.text = "¡A dar vueltas! ¡Uiiiii!"
            updateStats()
        }
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putInt(KEY_OINKS, oinks)
        outState.putInt(KEY_COMIDAS, comidas)
        outState.putInt(KEY_JUEGOS, juegos)
        outState.putInt(KEY_STARS, stars)
        outState.putInt(KEY_BELLY, bellyProgress.progress)
        outState.putBoolean(KEY_BOW, bowImage.visibility == View.VISIBLE)
    }

    override fun onDestroy() {
        super.onDestroy()
        idleAnimators.forEach { it.cancel() }
        idleAnimators.clear()
        if (::soundPool.isInitialized) {
            soundPool.release()
        }
    }

    private fun startIdleAnimations() {
        val bob = ObjectAnimator.ofFloat(pigImage, View.TRANSLATION_Y, 0f, -14f)
        bob.duration = 950
        bob.repeatCount = ValueAnimator.INFINITE
        bob.repeatMode = ValueAnimator.REVERSE
        bob.start()
        idleAnimators.add(bob)

        val balloons = listOf(
            findViewById<TextView>(R.id.balloonPink),
            findViewById<TextView>(R.id.balloonYellow),
            findViewById<TextView>(R.id.balloonBlue)
        )
        balloons.forEachIndexed { index, balloon ->
            val bounce = ObjectAnimator.ofFloat(balloon, View.TRANSLATION_Y, 0f, -10f)
            bounce.duration = 650L + index * 130L
            bounce.startDelay = index * 160L
            bounce.repeatCount = ValueAnimator.INFINITE
            bounce.repeatMode = ValueAnimator.REVERSE
            bounce.start()
            idleAnimators.add(bounce)
        }
    }

    private fun initSounds() {
        val attributes = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        soundPool = SoundPool.Builder()
            .setMaxStreams(6)
            .setAudioAttributes(attributes)
            .build()
        oinkSoundIds = listOf(
            soundPool.load(this, R.raw.oink_1, 1),
            soundPool.load(this, R.raw.oink_2, 1)
        )
        squealSoundId = soundPool.load(this, R.raw.squeal, 1)
        munchSoundId = soundPool.load(this, R.raw.munch, 1)
        popSoundId = soundPool.load(this, R.raw.pop, 1)
    }

    private fun playRandomOink() {
        if (oinkSoundIds.isEmpty()) return
        val id = oinkSoundIds.random()
        if (id != 0) {
            soundPool.play(id, 0.95f, 0.95f, 1, 0, 0.95f + Random.nextFloat() * 0.25f)
        }
    }

    private fun feedPiggy(emoji: String, food: String, amount: Int) {
        comidas++
        addStar()
        bellyProgress.progress = (bellyProgress.progress + amount).coerceAtMost(100)
        if (munchSoundId != 0) {
            soundPool.play(munchSoundId, 0.9f, 0.9f, 1, 0, 1.0f)
        }
        bouncePig()
        flyFood(emoji)
        spawnParticles(listOf("❤️", "⭐"))
        statusText.text = when {
            bellyProgress.progress >= 100 -> "¡Estoy llenito! 🐷"
            bellyProgress.progress >= 70 -> "¡Ñam ñam! ¡Qué delicia de $food!"
            else -> "¡Ñam! ¡Me gusta el $food!"
        }
        updateStats()
    }

    private fun popBalloon(balloon: TextView, colorName: String) {
        val popped = balloon.tag as? Boolean ?: false
        if (popped) return
        balloon.tag = true
        juegos++
        addStar()
        if (popSoundId != 0) {
            soundPool.play(popSoundId, 0.95f, 0.95f, 1, 0, 1.0f)
        }
        playRandomOink()
        bouncePig()
        showBow()
        spawnParticles(listOf("⭐", "🎈", "💖"))
        statusText.text = "¡PUM! ¡Globo $colorName!"
        updateStats()
        balloon.animate()
            .scaleX(0.05f)
            .scaleY(0.05f)
            .setDuration(130)
            .withEndAction {
                balloon.visibility = View.INVISIBLE
                balloon.postDelayed({
                    balloon.tag = false
                    balloon.visibility = View.VISIBLE
                    balloon.animate().scaleX(1f).scaleY(1f).setDuration(250).start()
                }, 1800)
            }
            .start()
    }

    private fun showBow() {
        if (bowImage.visibility != View.VISIBLE) {
            bowImage.visibility = View.VISIBLE
            bowImage.scaleX = 0f
            bowImage.scaleY = 0f
            bowImage.animate().scaleX(1f).scaleY(1f).setDuration(350).start()
        }
    }

    private fun addStar() {
        stars++
        starsText.text = "⭐ $stars"
    }

    private fun updateStats() {
        statsText.text = "Oinks: $oinks - Comidas: $comidas - Juegos: $juegos"
        starsText.text = "⭐ $stars"
    }

    private fun bouncePig() {
        pigImage.animate()
            .scaleX(1.15f)
            .scaleY(1.15f)
            .setDuration(110)
            .withEndAction {
                pigImage.animate().scaleX(1f).scaleY(1f).setDuration(160).start()
            }
            .start()
    }

    private fun spinPig() {
        val current = pigImage.rotation
        ObjectAnimator.ofFloat(pigImage, View.ROTATION, current, current + 360f)
            .apply { duration = 650 }
            .start()
        bouncePig()
    }

    private fun spawnParticles(emojis: List<String>, count: Int = 7) {
        repeat(count) {
            val particle = TextView(this).apply {
                text = emojis.random()
                textSize = Random.nextInt(22, 37).toFloat()
                layoutParams = FrameLayout.LayoutParams(
                    FrameLayout.LayoutParams.WRAP_CONTENT,
                    FrameLayout.LayoutParams.WRAP_CONTENT,
                    Gravity.CENTER
                )
            }
            effectLayer.addView(particle)
            particle.translationX = dp(Random.nextInt(-30, 31).toFloat())
            particle.translationY = dp(Random.nextInt(-20, 21).toFloat())
            particle.animate()
                .translationX(dp(Random.nextInt(-110, 111).toFloat()))
                .translationY(dp(Random.nextInt(-150, -39).toFloat()))
                .rotation(Random.nextFloat() * 80f - 40f)
                .alpha(0f)
                .setDuration(Random.nextLong(750, 1150))
                .withEndAction { effectLayer.removeView(particle) }
                .start()
        }
    }

    private fun flyFood(emoji: String) {
        val food = TextView(this).apply {
            text = emoji
            textSize = 40f
            layoutParams = FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.WRAP_CONTENT,
                FrameLayout.LayoutParams.WRAP_CONTENT,
                Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL
            ).apply { bottomMargin = dp(8f).toInt() }
        }
        effectLayer.addView(food)
        food.animate()
            .translationY(-dp(150f))
            .scaleX(0.6f)
            .scaleY(0.6f)
            .alpha(0f)
            .setDuration(650)
            .withEndAction { effectLayer.removeView(food) }
            .start()
    }

    private fun dp(value: Float): Float = value * resources.displayMetrics.density

    companion object {
        private const val KEY_OINKS = "oinks"
        private const val KEY_COMIDAS = "comidas"
        private const val KEY_JUEGOS = "juegos"
        private const val KEY_STARS = "stars"
        private const val KEY_BELLY = "belly"
        private const val KEY_BOW = "bow"
    }
}
