package com.github.ashutoshgngwr.noice.worker

import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.ServiceInfo
import android.util.Log
import androidx.core.content.edit
import androidx.core.net.toUri
import androidx.hilt.work.HiltWorker
import androidx.media3.database.DatabaseIOException
import androidx.media3.exoplayer.offline.Download
import androidx.media3.exoplayer.offline.DownloadIndex
import androidx.media3.exoplayer.offline.DownloadRequest
import androidx.media3.exoplayer.offline.DownloadService
import androidx.preference.PreferenceManager
import androidx.work.BackoffPolicy
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingWorkPolicy
import androidx.work.ForegroundInfo
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.OutOfQuotaPolicy
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import com.github.ashutoshgngwr.noice.AppDispatchers
import com.github.ashutoshgngwr.noice.engine.media.SoundDownloadNotificationManager
import com.github.ashutoshgngwr.noice.ext.getMutableStringSet
import com.github.ashutoshgngwr.noice.models.Sound
import com.github.ashutoshgngwr.noice.models.SoundDownloadMetadata
import com.github.ashutoshgngwr.noice.repository.Resource
import com.github.ashutoshgngwr.noice.repository.SettingsRepository
import com.github.ashutoshgngwr.noice.repository.SoundRepository
import com.github.ashutoshgngwr.noice.service.SoundDownloadService
import com.google.gson.Gson
import dagger.assisted.Assisted
import dagger.assisted.AssistedInject
import kotlinx.coroutines.flow.lastOrNull
import kotlinx.coroutines.withContext
import java.util.concurrent.TimeUnit

/**
 * A worker that implements a facade to download sounds using ExoPlayer's [DownloadService]. Use
 * [SoundDownloadsRefreshWorker.addSoundDownload] and
 * [SoundDownloadsRefreshWorker.removeSoundDownload] to add and remove sound downloads. Use
 * [SoundDownloadsRefreshWorker.refreshDownloads] to ensure that the local copies of downloaded
 * sounds are in sync with the CDN server.
 *
 * Internally, it maintains a list of ids for downloaded sounds in the default shared preferences.
 * Whenever a sound is added to or removed from downloads, it updates this list. The worker then
 * performs a check on ExoPlayer downloads ensuring that ExoPlayer download list are in sync with
 * its own list.
 */
@HiltWorker
class SoundDownloadsRefreshWorker @AssistedInject constructor(
  @Assisted private val context: Context,
  @Assisted params: WorkerParameters,
  private val soundRepository: SoundRepository,
  private val downloadIndex: DownloadIndex,
  private val gson: Gson,
  private val appDispatchers: AppDispatchers,
  private val notificationManager: SoundDownloadNotificationManager,
) : CoroutineWorker(context, params) {

  override suspend fun doWork(): Result {
    try {
      setForeground(getForegroundInfo())
    } catch (e: Throwable) {
      // since the work is not long running, it is not a fatal error. The intent behind starting the
      // worker in foreground is to update user about app's activity.
      Log.w(LOG_TAG, "doWork: failed to bring worker to the foreground", e)
    }

    val soundIds = PreferenceManager.getDefaultSharedPreferences(context)
      .getStringSet(PREF_DOWNLOADED_SOUND_IDS, emptySet()) ?: return Result.failure()

    val segmentPathsToSoundIds = mutableMapOf<String, String>()
    // Only the low bitrate and free segments are publicly accessible without a subscription.
    val audioBitrate = SettingsRepository.FREE_AUDIO_QUALITY.bitrate
    soundIds.forEach { soundId ->
      try {
        getSound(soundId).segments
          .filter { it.isFree }
          .forEach { segmentPathsToSoundIds[it.path(audioBitrate)] = soundId }
      } catch (e: Throwable) {
        Log.e(LOG_TAG, "doWork: failed to retrieve sound $soundId", e)
        return Result.retry()
      }
    }

    val md5sums: Map<String, String> = try {
      if (soundIds.isEmpty()) emptyMap() else soundRepository.getMd5sums()
    } catch (e: Throwable) {
      Log.e(LOG_TAG, "doWork: failed to get md5sums for CDN resources", e)
      return Result.retry()
    }

    try {
      val downloadCursor = withContext(appDispatchers.io) { downloadIndex.getDownloads() }
      while (downloadCursor.moveToNext()) {
        val request = downloadCursor.download.request
        // check if this item wasn't removed from the download list.
        if (request.id !in segmentPathsToSoundIds) {
          Log.d(LOG_TAG, "doWork: ${request.id} has been removed")
          removeExoPlayerDownload(request.id)
          continue
        }

        // check if this item didn't fail to download.
        if (downloadCursor.download.state == Download.STATE_FAILED) {
          Log.d(LOG_TAG, "doWork: ${request.id} failed to download and will be rescheduled")
          removeExoPlayerDownload(request.id)
          continue
        }

        // check if this item is in sync with the CDN server.
        val metadataJson = request.data.decodeToString()
        val metadata = gson.fromJson(metadataJson, SoundDownloadMetadata::class.java)
        if (metadata.md5sum != md5sums[request.id]) {
          Log.d(LOG_TAG, "doWork: ${request.id} has changed")
          removeExoPlayerDownload(request.id)
          continue
        }

        Log.d(LOG_TAG, "doWork: ${request.id} is unchanged")
        segmentPathsToSoundIds.remove(request.id)
      }

      downloadCursor.close()
    } catch (e: DatabaseIOException) {
      Log.e(LOG_TAG, "doWork: failed to query ExoPlayer's download index", e)
      return Result.retry()
    }

    // schedule remaining downloads
    segmentPathsToSoundIds.forEach { (path, soundId) ->
      Log.d(LOG_TAG, "doWork: adding exoplayer download request for $path")
      addExoPlayerDownload(path, SoundDownloadMetadata(md5sums.getValue(path), soundId))
    }

    return Result.success()
  }

  @SuppressLint("InlinedApi") // foreground service type constant
  override suspend fun getForegroundInfo(): ForegroundInfo {
    return ForegroundInfo(
      0x03,
      notificationManager.refreshWorkerNotification,
      ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC,
    )
  }

  private suspend fun getSound(soundId: String): Sound {
    val resource = soundRepository.get(soundId).lastOrNull()
    if (resource !is Resource.Success || resource.data == null) {
      throw resource?.error ?: Exception("Resource is not Success and error was null")
    }

    return resource.data
  }

  private fun addExoPlayerDownload(segmentPath: String, metadata: SoundDownloadMetadata) {
    DownloadRequest.Builder(segmentPath, "noice://cdn/library/${segmentPath}".toUri())
      .setData(gson.toJson(metadata).encodeToByteArray())
      .build()
      .also { DownloadService.sendAddDownload(context, SoundDownloadService::class.java, it, true) }
  }

  private fun removeExoPlayerDownload(contentId: String) {
    DownloadService.sendRemoveDownload(context, SoundDownloadService::class.java, contentId, true)
  }

  companion object {
    private const val LOG_TAG = "SoundDownloadsRefreshWo"
    private const val PREF_DOWNLOADED_SOUND_IDS = "downloaded_sound_ids"

    /**
     * Adds an expedited request to download the sound with the given [soundId].
     */
    fun addSoundDownload(context: Context, soundId: String) {
      var isAdded = false
      editDownloadedSoundIds(context) { isAdded = it.add(soundId) }
      if (isAdded) {
        refreshDownloads(context, true)
      }
    }

    /**
     * Adds an expedited request to remove the downloads for the sound with the given [soundId].
     */
    fun removeSoundDownload(context: Context, soundId: String) {
      var isRemoved = false
      editDownloadedSoundIds(context) { isRemoved = it.remove(soundId) }
      if (isRemoved) {
        refreshDownloads(context, true)
      }
    }

    /**
     * Adds a request to check if all previously requested sounds have been downloaded and are in
     * sync with the CDN server.
     *
     * @param expedited whether to make the work manager request expedited.
     */
    fun refreshDownloads(context: Context, expedited: Boolean = false) {
      OneTimeWorkRequestBuilder<SoundDownloadsRefreshWorker>()
        .also { if (expedited) it.setExpedited(OutOfQuotaPolicy.RUN_AS_NON_EXPEDITED_WORK_REQUEST) }
        .setBackoffCriteria(BackoffPolicy.EXPONENTIAL, 10, TimeUnit.SECONDS)
        .setConstraints(
          Constraints.Builder()
            .setRequiredNetworkType(NetworkType.CONNECTED)
            .build()
        )
        .build()
        .also {
          WorkManager.getInstance(context)
            .enqueueUniqueWork("SoundDownloadsRefreshWork", ExistingWorkPolicy.REPLACE, it)
        }
    }

    /**
     * Adds an expedited request to remove all sound downloads.
     */
    fun removeAllSoundDownloads(context: Context) {
      var removedCount = 0
      editDownloadedSoundIds(context) { soundIds ->
        removedCount = soundIds.size
        soundIds.clear()
      }

      if (removedCount > 0) {
        refreshDownloads(context, true)
      }
    }

    private inline fun editDownloadedSoundIds(
      context: Context,
      block: (MutableSet<String>) -> Unit,
    ) {
      val prefs = PreferenceManager.getDefaultSharedPreferences(context)
      val soundIds = prefs.getMutableStringSet(PREF_DOWNLOADED_SOUND_IDS)
      block.invoke(soundIds)
      prefs.edit { putStringSet(PREF_DOWNLOADED_SOUND_IDS, soundIds) }
    }
  }
}
