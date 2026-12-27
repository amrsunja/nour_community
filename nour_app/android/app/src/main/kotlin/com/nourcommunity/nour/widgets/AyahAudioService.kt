package com.nourcommunity.nour.widgets

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import androidx.annotation.OptIn
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.session.MediaSession
import androidx.media3.session.MediaStyleNotificationHelper
import com.nourcommunity.nour.R

/** State of the play button. */
enum class AyahAudioState { IDLE, PLAYING, UNAVAILABLE }

/**
 * Recitation started from the ayah widget (§5.6), without Flutter. Each start is one press of the
 * button: it plays, or stops what is playing. No ajr, and the verse isn't marked as read.
 */
@OptIn(UnstableApi::class)
class AyahAudioService : Service() {
  private val handler = Handler(Looper.getMainLooper())
  private val giveUp = Runnable { finish(failed = true) }
  private var player: ExoPlayer? = null
  private var session: MediaSession? = null

  override fun onBind(intent: Intent?): IBinder? = null

  override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
    if (player != null) {
      finish()
      return START_NOT_STICKY
    }
    val now = System.currentTimeMillis()
    val snapshot = openSnapshot(this, now)
    val ayah = WidgetContent.todaysAyah(snapshot, now)
    val url = url(ayah?.audioUrl)
    // The system requires a notification for every foreground start, even one that stops at once.
    play(WidgetTexts(this, snapshot).ayahTitle, ayah?.reference.orEmpty(), url)
    if (url == null) finish()
    return START_NOT_STICKY
  }

  private fun play(title: String, reference: String, url: Uri?) {
    val player =
        ExoPlayer.Builder(this)
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(C.USAGE_MEDIA)
                    .setContentType(C.AUDIO_CONTENT_TYPE_SPEECH)
                    .build(),
                /* handleAudioFocus= */ true,
            )
            .setHandleAudioBecomingNoisy(true)
            .build()
    // Its own id: the app's player has a session too.
    val session = MediaSession.Builder(this, player).setId("nour_widget_ayah").build()
    this.player = player
    this.session = session
    ServiceCompat.startForeground(
        this,
        NOTIFICATION_ID,
        notification(session, title, reference),
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q)
            ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK
        else 0,
    )
    if (url == null) return

    onStart?.invoke()
    player.addListener(
        object : Player.Listener {
          override fun onIsPlayingChanged(isPlaying: Boolean) {
            if (!isPlaying) return
            handler.removeCallbacks(giveUp)
            val left = if (player.duration == C.TIME_UNSET) 180_000 else player.duration
            // Also comes back to "play" if the process dies.
            show(AyahAudioState.PLAYING, System.currentTimeMillis() + left + 2_000)
          }

          override fun onPlaybackStateChanged(state: Int) {
            if (state == Player.STATE_ENDED) finish()
          }

          override fun onPlayerError(error: PlaybackException) = finish(failed = true)

          // A call, another app, headphones unplugged, or pause in the notification.
          override fun onPlayWhenReadyChanged(playWhenReady: Boolean, reason: Int) {
            if (!playWhenReady && reason != Player.PLAY_WHEN_READY_CHANGE_REASON_END_OF_MEDIA_ITEM) finish()
          }

          override fun onPlaybackSuppressionReasonChanged(reason: Int) {
            if (reason != Player.PLAYBACK_SUPPRESSION_REASON_NONE) finish()
          }
        }
    )
    player.setMediaItem(
        MediaItem.Builder()
            .setUri(url)
            .setMediaMetadata(MediaMetadata.Builder().setTitle(reference).setArtist(title).build())
            .build()
    )
    player.prepare()
    player.play()
    // Offline or server down: no sound after 12 s.
    handler.postDelayed(giveUp, 12_000)
  }

  private fun finish(failed: Boolean = false) {
    if (player == null) return
    release()
    if (failed) show(AyahAudioState.UNAVAILABLE, System.currentTimeMillis() + 60_000)
    else show(AyahAudioState.IDLE, 0)
    ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
    stopSelf()
  }

  private fun release() {
    handler.removeCallbacks(giveUp)
    session?.release()
    session = null
    val player = player
    this.player = null
    player?.release()
  }

  override fun onTaskRemoved(rootIntent: Intent?) = Unit

  override fun onDestroy() {
    if (player != null) {
      release()
      show(AyahAudioState.IDLE, 0)
    }
    super.onDestroy()
  }

  private fun show(state: AyahAudioState, until: Long) {
    Companion.state = state
    Companion.until = until
    redraw(this, AyahLargeWidgetReceiver::class.java)
    if (state == AyahAudioState.IDLE) return
    // Both states end by themselves.
    val ids =
        AppWidgetManager.getInstance(this)
            .getAppWidgetIds(ComponentName(this, AyahLargeWidgetReceiver::class.java))
    getSystemService(AlarmManager::class.java)
        .set(
            AlarmManager.RTC,
            until,
            PendingIntent.getBroadcast(
                this,
                NOTIFICATION_ID,
                updateIntent(this, AyahLargeWidgetReceiver::class.java, ids),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            ),
        )
  }

  private fun notification(session: MediaSession, title: String, reference: String): Notification {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
      getSystemService(NotificationManager::class.java)
          .createNotificationChannel(
              NotificationChannel(CHANNEL, title, NotificationManager.IMPORTANCE_LOW))
    }
    return NotificationCompat.Builder(this, CHANNEL)
        .setSmallIcon(R.drawable.widget_moon)
        .setContentTitle(reference)
        .setContentText(title)
        .setContentIntent(
            PendingIntent.getActivity(
                this, NOTIFICATION_ID, openIntent(this, WidgetLinks.AYAH), PendingIntent.FLAG_IMMUTABLE)
        )
        .setStyle(MediaStyleNotificationHelper.MediaStyle(session))
        .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
        .build()
  }

  companion object {
    private const val CHANNEL = "nour_widget_ayah"
    private const val NOTIFICATION_ID = 94_006

    /** Set by [WidgetsBridge]: pauses the app's player. */
    var onStart: (() -> Unit)? = null

    // In memory: when the process dies, nothing plays.
    private var state = AyahAudioState.IDLE
    private var until = 0L

    fun state(now: Long): AyahAudioState = if (now < until) state else AyahAudioState.IDLE

    fun stop(context: Context) {
      context.stopService(Intent(context, AyahAudioService::class.java))
    }

    /** Only the recitations of the app: `https` and the CDN of `QuranTool.getVerseAudioUrl`. */
    fun url(text: String?): Uri? =
        text?.takeIf { isAllowed(it) }?.let(Uri::parse)

    fun isAllowed(text: String): Boolean =
        try {
          val uri = java.net.URI(text)
          uri.scheme == "https" && uri.host == "cdn.islamic.network" && uri.userInfo == null
        } catch (e: java.net.URISyntaxException) {
          false
        }
  }
}
