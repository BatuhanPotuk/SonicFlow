package com.example.ses

import android.media.audiofx.DynamicsProcessing
import android.os.Build

/**
 * Process-scoped native Android 9+ (API 28+) 10-band graphic equalizer + preamp
 * powered by [DynamicsProcessing] and bound directly to ExoPlayer's active
 * `audioSessionId`.
 *
 * Kept process-scoped (singleton) so Activity recreation or backgrounding never
 * drops the live audio DSP effect while music continues playing in the
 * foreground `audio_service`.
 *
 * On devices below API 28 or ROMs where [DynamicsProcessing] cannot initialize,
 * every method returns `false` cleanly so Dart automatically falls back to
 * `just_audio`'s native `AndroidEqualizer` + `AndroidLoudnessEnhancer`.
 */
object SonicFlowEqualizerBridge {
    private const val BAND_COUNT = 10

    // Upper cutoff frequencies (Hz) placing the 10 bands symmetrically around
    // ISO centers: 31, 62, 125, 250, 500, 1k, 2k, 4k, 8k, 16k Hz.
    private val bandCutoffFrequenciesHz = floatArrayOf(
        44f,
        88f,
        177f,
        354f,
        707f,
        1414f,
        2828f,
        5657f,
        11314f,
        20000f
    )

    private var dynamicsProcessing: DynamicsProcessing? = null
    private var attachedSessionId: Int = -1
    private var lastEnabled: Boolean = false
    private var lastGains: FloatArray = FloatArray(BAND_COUNT) { 0f }
    private var lastPreampDb: Float = 0f

    fun isAvailable(): Boolean = Build.VERSION.SDK_INT >= Build.VERSION_CODES.P

    @Synchronized
    fun attachSession(audioSessionId: Int): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P || audioSessionId <= 0) {
            return false
        }

        if (attachedSessionId == audioSessionId && dynamicsProcessing != null) {
            return applyToNative(lastEnabled, lastGains, lastPreampDb)
        }

        releaseInternal()

        return try {
            val config = DynamicsProcessing.Config.Builder(
                DynamicsProcessing.VARIANT_FAVOR_FREQUENCY_RESOLUTION,
                2, // stereo channels
                true, // preEqInUse
                BAND_COUNT,
                false, // mbcInUse
                0,
                false, // postEqInUse
                0,
                true // limiterInUse to guard against clipping on heavy boosts
            ).build()

            val dp = DynamicsProcessing(0, audioSessionId, config)

            // Configure gentle safety limiter at -0.5 dB ceiling.
            val limiter = DynamicsProcessing.Limiter(
                true, // inUse
                true, // enabled
                0, // linkGroup
                1.0f, // attackTime ms
                60.0f, // releaseTime ms
                10.0f, // ratio
                -0.5f, // threshold dB
                0.0f // postGain dB
            )
            dp.setLimiterAllChannelsTo(limiter)

            dynamicsProcessing = dp
            attachedSessionId = audioSessionId
            applyToNative(lastEnabled, lastGains, lastPreampDb)
        } catch (_: Throwable) {
            releaseInternal()
            false
        }
    }

    @Synchronized
    fun applyParameters(
        enabled: Boolean,
        gains: List<Double>,
        preampDb: Double
    ): Boolean {
        lastEnabled = enabled
        lastPreampDb = preampDb.toFloat().coerceIn(-12f, 12f)
        for (i in 0 until BAND_COUNT) {
            val value = if (i < gains.size) gains[i].toFloat() else 0f
            lastGains[i] = value.coerceIn(-15f, 15f)
        }

        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P) {
            return false
        }
        return applyToNative(lastEnabled, lastGains, lastPreampDb)
    }

    @Synchronized
    fun release() {
        releaseInternal()
    }

    private fun applyToNative(
        enabled: Boolean,
        gains: FloatArray,
        preampDb: Float
    ): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P) return false
        val dp = dynamicsProcessing ?: return false
        return try {
            dp.setInputGainAllChannelsTo(if (enabled) preampDb else 0f)
            val eq = DynamicsProcessing.Eq(true, enabled, BAND_COUNT)
            for (i in 0 until BAND_COUNT) {
                val band = DynamicsProcessing.EqBand(
                    true,
                    bandCutoffFrequenciesHz[i],
                    if (enabled) gains[i] else 0f
                )
                eq.setBand(i, band)
            }
            dp.setPreEqAllChannelsTo(eq)
            dp.enabled = enabled
            true
        } catch (_: Throwable) {
            releaseInternal()
            false
        }
    }

    private fun releaseInternal() {
        try {
            dynamicsProcessing?.release()
        } catch (_: Throwable) {
            // Ignore release errors when audio session already ended.
        } finally {
            dynamicsProcessing = null
            attachedSessionId = -1
        }
    }
}
