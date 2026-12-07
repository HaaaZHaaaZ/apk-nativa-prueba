package com.brayan.cerditojugueton

import android.animation.AnimatorSet
import android.animation.ObjectAnimator
import android.app.Activity
import android.media.AudioAttributes
import android.media.SoundPool
import android.os.Bundle
import android.view.View
import android.widget.Button
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.TextView
import kotlin.random.Random

class MainActivity : Activity() {

    private lateinit var soundPool: SoundPool
    private var oinkSoundIds: List<Int> = emptyList()
    private var squealSoundId: Int = 0
    private var munchSoundId: Int = 0

    private lateinit var pigImage: ImageView
    private lateinit var statusText: TextView
    private lateinit var statsText: TextView
    private lateinit var bellyProgress: ProgressBar
    private lateinit var foodPanel: LinearLayout

    private var oinks = 0
    private var comidas = 0
    private var juegos = 0

    private val happyPhrases = listOf(
        "¡Oink oink! ¡Me encanta jugar contigo!",
        "¡Uii! ¡Soy un cerdito juguetón!",
        "¡Oink! ¡Otra vez, otra vez!",
        "¡Qué bien me lo paso contigo!"
    )

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_main)

        pigImage = findViewById(R.id.pigImage)
        statusText = findViewById(R.id.statusText)
        statsText = findViewById(R.id.statsText)
        bellyProgress = findViewById(R.id.bellyProgress)
        foodPanel = findViewById(R.id.foodPanel)

        initSounds()

        if (savedInstanceState != null) {
            oinks = savedInstanceState.getInt(KEY_OINKS, 0)
            comidas = savedInstanceState.getInt(KEY_COMIDAS, 0)
            juegos = savedInstanceState.getInt(KEY_JUEGOS, 0)
            bellyProgress.progress = savedInstanceState.getInt(KEY_BELLY, 45)
            updateStats()
        }

        pigImage.setOnClickListener {
            oinks++
            playRandomOink()
            bouncePig()
            statusText.text = happyPhrases.random()
            bellyProgress.progress = (bellyProgress.progress - 1).coerceAtLeast(0)
            updateStats()
        }

        findViewById<Button>(R.id.feedToggleButton).setOnClickListener {
            foodPanel.visibility =
                if (foodPanel.visibility == View.VISIBLE) View.GONE else View.VISIBLE
        }

        findViewById<Button>(R.id.feedAppleButton).setOnClickListener {
            feedPiggy("manzana", 20)
        }
        findViewById<Button>(R.id.feedCarrotButton).setOnClickListener {
            feedPiggy("zanahoria", 15)
        }
        findViewById<Button>(R.id.feedCornButton).setOnClickListener {
            feedPiggy("maíz", 25)
        }

        findViewById<Button>(R.id.playButton).setOnClickListener {
            juegos++
            if (squealSoundId != 0) {
                soundPool.play(squealSoundId, 0.9f, 0.9f, 1, 0, 1.0f)
            }
            wigglePig()
            statusText.text = "¡A jugar! ¡El cerdito da vueltas!"
            updateStats()
        }
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putInt(KEY_OINKS, oinks)
        outState.putInt(KEY_COMIDAS, comidas)
        outState.putInt(KEY_JUEGOS, juegos)
        outState.putInt(KEY_BELLY, bellyProgress.progress)
    }

    override fun onDestroy() {
        super.onDestroy()
        if (::soundPool.isInitialized) {
            soundPool.release()
        }
    }

    private fun initSounds() {
        val attributes = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        soundPool = SoundPool.Builder()
            .setMaxStreams(4)
            .setAudioAttributes(attributes)
            .build()
        oinkSoundIds = listOf(
            soundPool.load(this, R.raw.oink_1, 1),
            soundPool.load(this, R.raw.oink_2, 1)
        )
        squealSoundId = soundPool.load(this, R.raw.squeal, 1)
        munchSoundId = soundPool.load(this, R.raw.munch, 1)
    }

    private fun playRandomOink() {
        if (oinkSoundIds.isEmpty()) return
        val id = oinkSoundIds.random()
        if (id != 0) {
            soundPool.play(id, 0.95f, 0.95f, 1, 0, Random.nextFloat().coerceIn(0.9f, 1.1f).let { 0.9f + it * 0.2f })
        }
    }

    private fun feedPiggy(food: String, amount: Int) {
        comidas++
        bellyProgress.progress = (bellyProgress.progress + amount).coerceAtMost(100)
        if (munchSoundId != 0) {
            soundPool.play(munchSoundId, 0.9f, 0.9f, 1, 0, 1.0f)
        }
        bouncePig()
        statusText.text = when {
            bellyProgress.progress >= 100 -> "¡Estoy llenito! ¡Muchas gracias!"
            bellyProgress.progress >= 70 -> "¡Ñam ñam! ¡Qué delicia de $food!"
            else -> "¡Ñam! ¡Me gusta el $food!"
        }
        foodPanel.visibility = View.GONE
        updateStats()
    }

    private fun updateStats() {
        statsText.text = "Oinks: $oinks - Comidas: $comidas - Juegos: $juegos"
    }

    private fun bouncePig() {
        val scaleUpX = ObjectAnimator.ofFloat(pigImage, View.SCALE_X, 1.15f)
        val scaleUpY = ObjectAnimator.ofFloat(pigImage, View.SCALE_Y, 1.15f)
        val moveUp = ObjectAnimator.ofFloat(pigImage, View.TRANSLATION_Y, -24f)
        val scaleDownX = ObjectAnimator.ofFloat(pigImage, View.SCALE_X, 1.0f)
        val scaleDownY = ObjectAnimator.ofFloat(pigImage, View.SCALE_Y, 1.0f)
        val moveDown = ObjectAnimator.ofFloat(pigImage, View.TRANSLATION_Y, 0f)
        val set = AnimatorSet()
        set.playSequentially(
            AnimatorSet().apply {
                playTogether(scaleUpX, scaleUpY, moveUp)
                duration = 110
            },
            AnimatorSet().apply {
                playTogether(scaleDownX, scaleDownY, moveDown)
                duration = 160
            }
        )
        set.start()
    }

    private fun wigglePig() {
        val wiggle = ObjectAnimator.ofFloat(pigImage, View.ROTATION, 0f, -6f, 6f, -4f, 4f, 0f)
        wiggle.duration = 420
        wiggle.start()
        bouncePig()
    }

    companion object {
        private const val KEY_OINKS = "oinks"
        private const val KEY_COMIDAS = "comidas"
        private const val KEY_JUEGOS = "juegos"
        private const val KEY_BELLY = "belly"
    }
}
