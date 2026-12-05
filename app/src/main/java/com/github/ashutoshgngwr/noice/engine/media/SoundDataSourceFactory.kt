package com.github.ashutoshgngwr.noice.engine.media

import android.content.Context
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.cache.Cache
import androidx.media3.datasource.cache.CacheDataSource
import com.trynoice.api.client.NoiceApiClient

/**
 * An ExoPlayer factory that uses a [BundledSoundDataSource.Factory] for streaming. Bundled segments
 * are read from the app's assets and the rest fall back to the CDN. When [enableDownloadedSounds]
 * is `true`, a [CacheDataSource.Factory] is used with the bundling factory as its upstream.
 */
class SoundDataSourceFactory(
  context: Context,
  apiClient: NoiceApiClient,
  downloadCache: Cache,
) : DataSource.Factory {

  var enableDownloadedSounds: Boolean = false

  private val cdnDataSourceFactory: DataSource.Factory = BundledSoundDataSource.Factory(
    context,
    CdnSoundDataSource.Factory(apiClient),
  )

  private val offlineDataSourceFactory: DataSource.Factory = CacheDataSource.Factory()
    .setCache(downloadCache)
    .setUpstreamDataSourceFactory(cdnDataSourceFactory)
    .setCacheWriteDataSinkFactory(null)

  override fun createDataSource(): DataSource {
    return if (enableDownloadedSounds) {
      offlineDataSourceFactory.createDataSource()
    } else {
      cdnDataSourceFactory.createDataSource()
    }
  }
}
